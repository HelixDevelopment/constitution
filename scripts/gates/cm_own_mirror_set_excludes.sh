#!/usr/bin/env bash
# cm_own_mirror_set_excludes.sh — CM-OWN-MIRROR-SET-EXCLUDES gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Operator decision 2026-12-09 (CRITICAL): the Constitution project itself has
# NO Codeberg mirror; projects that incorporate the Constitution keep full
# Codeberg support. The project's own mirror policy is DATA in
# `config/own_mirror_policy.conf` (EXCLUDED_HOST / EXCLUDED_REMOTE rows). This
# gate asserts that none of the places where this repository DECLARES its own
# mirror set names an excluded host or remote:
#   C1 `upstreams/*.sh` recipes (the set install_upstreams.sh installs): the host
#      of every declared UPSTREAMABLE_REPOSITORY URL;
#   C2 `config/release.conf` (if present): the host of every TARGET api-base and
#      every name in PUSH_REMOTES;
#   C3 `scripts/security/forge_branch_protect.sh --list` (if present): the name
#      and API host of every BUILT-IN target;
#   C4 `docs/forges_and_mirrors.md` names every excluded host (the decision is
#      documented, not only enforced).
#
# ── Control needles (§11.4.201(6)/(7)(b), §11.4.273) ─────────────────────────
# Before any verdict the host extractor is certified on known inputs: it MUST
# return `codeberg.org` for an ssh:// URL, `github.com` for an scp-style URL and
# `api.gitflic.ru` for an https URL with a path; a fabricated host MUST NOT be
# reported as excluded. Each checked source must also yield at least one row:
# a recipe directory, release config or target list that parses to zero rows is
# BLIND (exit 2), never a clean pass.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves the DECLARED own mirror set excludes the policy's hosts. It does
# not inspect a developer's local `git remote` configuration (a checkout made
# before the change can still carry an old remote; remove it with
# `git remote remove codeberg`), does not contact any forge, and does not
# restrict consumer projects (no policy file there ⇒ SKIP).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_own_mirror_set_excludes.sh [--root <repo-root>] [--quiet]
#     --root DIR   repository root (default: this script's repository)
#     --quiet      suppress PASS lines
#     -h|--help    print this header
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (instrument cannot see) · 3 SKIP (no policy file)
#   64 usage error. 2 and 3 are never a pass.
set -uo pipefail

ROOT=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "usage: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d'; exit 0 ;;
        *) echo "usage: unknown argument: $1" >&2; exit 64 ;;
    esac
done
if [ -z "$ROOT" ]; then
    ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fi
[ -d "$ROOT" ] || { echo "usage: --root $ROOT is not a directory" >&2; exit 64; }

fails=0
pass(){ [ "$QUIET" = 1 ] || echo "✅ PASS $*"; }
fail(){ echo "❌ FAIL $*"; fails=$((fails+1)); }
blind(){ echo "BLIND $*"; echo "RESULT: BLIND"; exit 2; }

# host_of URL -> lower-cased host ('' when none can be read)
host_of(){
    local u="$1" h
    h="${u#*://}"                 # drop scheme
    h="${h#*@}"                   # drop user info
    h="${h%%[:/]*}"               # host ends at ':' or '/'
    printf '%s' "${h,,}"
}

POLICY="$ROOT/config/own_mirror_policy.conf"
if [ ! -f "$POLICY" ]; then
    echo "SKIP no own mirror policy at config/own_mirror_policy.conf (a consumer project: nothing to judge)"
    echo "RESULT: SKIP"
    exit 3
fi
declare -a EX_HOSTS=() EX_REMOTES=()
while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"; line="${line%"${line##*[![:space:]]}"}"
    [ -n "$line" ] || continue
    case "$line" in
        EXCLUDED_HOST=*)   v="${line#EXCLUDED_HOST=}";   [ -n "$v" ] && EX_HOSTS+=("${v,,}") ;;
        EXCLUDED_REMOTE=*) v="${line#EXCLUDED_REMOTE=}"; [ -n "$v" ] && EX_REMOTES+=("$v") ;;
        *) echo "usage: unknown policy line: $line" >&2; exit 64 ;;
    esac
done < "$POLICY"
[ "${#EX_HOSTS[@]}" -gt 0 ] || blind "policy file declares no EXCLUDED_HOST"

is_ex_host(){ local h; for h in "${EX_HOSTS[@]}"; do [ "$1" = "$h" ] && return 0; done; return 1; }
is_ex_remote(){ local r; for r in "${EX_REMOTES[@]}"; do [ "$1" = "$r" ] && return 0; done; return 1; }

# ── control needles ─────────────────────────────────────────────────────────
[ "$(host_of 'ssh://git@codeberg.org/HelixDevelopment/constitution.git')" = codeberg.org ] || blind "host extractor: ssh:// needle"
[ "$(host_of 'git@github.com:HelixDevelopment/HelixConstitution.git')" = github.com ] || blind "host extractor: scp-style needle"
[ "$(host_of 'https://api.gitflic.ru/project/x')" = api.gitflic.ru ] || blind "host extractor: https needle"
is_ex_host "no-such-host.invalid" && blind "matcher reports a fabricated host as excluded"

# ── C1 upstream recipes ─────────────────────────────────────────────────────
f0=$fails
UPD="$ROOT/upstreams"; [ -d "$UPD" ] || UPD="$ROOT/Upstreams"
if [ -d "$UPD" ]; then
    n=0
    shopt -s nullglob
    for f in "$UPD"/*.sh; do
        url="$(sed -n -E 's/^[[:space:]]*(export[[:space:]]+)?UPSTREAMABLE_REPOSITORY=["'\'']?([^"'\'' ]+)["'\'']?.*$/\2/p' "$f" | head -n1)"
        [ -n "$url" ] || { fail "C1 $(basename "$f") declares no UPSTREAMABLE_REPOSITORY"; continue; }
        n=$((n+1))
        h="$(host_of "$url")"
        if is_ex_host "$h"; then fail "C1 upstream recipe $(basename "$f") declares excluded host $h"; fi
    done
    shopt -u nullglob
    [ "$n" -gt 0 ] || blind "C1 recipe directory $UPD parsed to zero declared URLs"
    [ "$fails" -gt "$f0" ] || pass "C1 $n upstream recipe(s), none on an excluded host"
else
    pass "C1 no upstreams/ directory (nothing declared)"
fi

# ── C2 release configuration ────────────────────────────────────────────────
f0=$fails
RC="$ROOT/config/release.conf"
if [ -f "$RC" ]; then
    t=0
    while IFS= read -r line; do
        case "$line" in
            TARGET=*)
                t=$((t+1))
                row="${line#TARGET=}"; plat="${row%%|*}"; rest="${row#*|}"; base="${rest%%|*}"
                h="$(host_of "$base")"
                is_ex_host "$h" && fail "C2 release.conf TARGET $plat on excluded host $h"
                ;;
            PUSH_REMOTES=*)
                for r in ${line#PUSH_REMOTES=}; do
                    is_ex_remote "$r" && fail "C2 release.conf PUSH_REMOTES names excluded remote $r"
                done
                ;;
        esac
    done < "$RC"
    [ "$t" -gt 0 ] || blind "C2 config/release.conf parsed to zero TARGET rows"
    [ "$fails" -gt "$f0" ] || pass "C2 release.conf: $t target(s) checked, none excluded"
else
    pass "C2 no config/release.conf"
fi

# ── C3 branch-protection built-in targets ───────────────────────────────────
f0=$fails
FBP="$ROOT/scripts/security/forge_branch_protect.sh"
if [ -f "$FBP" ]; then
    out="$(env -i PATH=/usr/bin:/bin HOME=/nonexistent KEYS_FILE=/dev/null bash "$FBP" --list 2>/dev/null)"
    t=0
    while IFS='|' read -r name _prov base _o _r _tok; do
        [ -n "$name" ] || continue
        t=$((t+1))
        h="$(host_of "$base")"
        is_ex_host "$h" && fail "C3 forge_branch_protect built-in target $name on excluded host $h"
        is_ex_remote "$name" && fail "C3 forge_branch_protect built-in target named $name"
    done <<< "$out"
    [ "$t" -gt 0 ] || blind "C3 forge_branch_protect.sh --list printed zero targets"
    [ "$fails" -gt "$f0" ] || pass "C3 forge_branch_protect: $t built-in target(s) checked, none excluded"
else
    pass "C3 no forge_branch_protect.sh"
fi

# ── C4 documented ───────────────────────────────────────────────────────────
f0=$fails
DOC="$ROOT/docs/forges_and_mirrors.md"
if [ -f "$DOC" ]; then
    for h in "${EX_HOSTS[@]}"; do
        grep -qiF "$h" "$DOC" || fail "C4 docs/forges_and_mirrors.md does not name excluded host $h"
    done
    grep -q 'has NO Codeberg mirror' "$DOC" || fail "C4 docs/forges_and_mirrors.md lacks the statement 'has NO Codeberg mirror'"
    [ "$fails" -gt "$f0" ] || pass "C4 policy documented in docs/forges_and_mirrors.md"
else
    fail "C4 docs/forges_and_mirrors.md is missing"
fi

if [ "$fails" -gt 0 ]; then echo "RESULT: FAIL ($fails)"; exit 1; fi
echo "RESULT: PASS"
exit 0
