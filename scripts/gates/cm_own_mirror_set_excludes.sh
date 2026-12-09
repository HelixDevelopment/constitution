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
#      of the UPSTREAMABLE_REPOSITORY value each recipe leaves behind. Each recipe
#      is SOURCED as install_upstreams.sh sources it (a subshell under
#      `set -uo pipefail`, the final value captured by an EXIT trap), so a second
#      assignment or a computed host is judged as the installer would use it.
#      Unlike the installer, the gate also clears the environment (`env -i` with
#      a minimal PATH), so a recipe is judged as it behaves with no caller
#      variables; recipes are this repository's own data files;
#   C2 `config/release.conf`: parsed with the release engine's own rules
#      (scripts/release/release_all.sh: `#` comment, trimmed line, key with every
#      blank removed, trimmed value, so `  TARGET=` and `PUSH_REMOTES = ` count);
#      the host of every TARGET api-base, an EMPTY api-base resolved to the
#      platform's default (`codeberg` -> codeberg.org, as the engine does), and
#      every name in every PUSH_REMOTES assignment. A missing file, a missing
#      PUSH_REMOTES or an empty one is a FAIL: the engine then pushes to, or
#      derives targets from, EVERY git remote, which the gate cannot see;
#   C3 `scripts/security/forge_branch_protect.sh --list` (if present): the name
#      and API host of every BUILT-IN target;
#   C4 `docs/forges_and_mirrors.md` names every excluded host and states
#      "has NO <name> mirror" for each, <name> being the remote name the
#      installer gives that host (the decision is documented, not only enforced).
#
# ── Host matching (review r2 NEW-1, r1 F-4) ─────────────────────────────────
# The host of a URL is read with install_upstreams.sh's OWN `url_host` and the
# remote name with its OWN `base_name_for_host` + `normalise_token`: their
# definitions are extracted from install_upstreams.sh and loaded, never copied,
# so the gate cannot drift from how the installer reads a URL (the last '@' of
# the authority, the port dropped, lower-cased). A URL is EXCLUDED when its host,
# with one trailing dot removed, equals an EXCLUDED_HOST or ends in
# ".<EXCLUDED_HOST>", or when the installer would name its remote after an
# EXCLUDED_REMOTE (for example a host `codeberg.<anything>` becomes `codeberg`).
#
# ── Control needles (§11.4.201(6)/(7)(b), §11.4.273) ─────────────────────────
# Before any verdict the loaded host extractor is certified on known inputs (an
# ssh:// URL, an scp-style URL, an https URL with a path, an '@' in the path and
# an '@' in the userinfo); every EXCLUDED_HOST MUST be matched, also with a
# trailing dot and as a subdomain, and a fabricated host MUST NOT be. The recipe
# runner is certified on a needle recipe before any real recipe is judged, so a
# runner that cannot start is BLIND, never a FAIL blamed on a recipe. Each
# checked source must also yield at least one row: a recipe directory, release
# config or target list that parses to zero rows is BLIND (exit 2), never a
# clean pass. A missing install_upstreams.sh, an unknown policy line or a policy
# without EXCLUDED_HOST is BLIND too.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves the DECLARED own mirror set excludes the policy's hosts. It does
# not inspect a developer's local `git remote` configuration (a checkout made
# before the change can still carry an old remote; remove it with
# `git remote remove codeberg` and drop its URL from origin's push URLs), does
# not contact any forge, and does not restrict consumer projects (no policy
# file there ⇒ SKIP). A recipe is sourced with an empty environment; a recipe
# that chooses its URL from the caller's environment is judged as it behaves
# with none. A host such as `codeberg.example.net` is matched because the
# installer would name its remote `codeberg`; that is deliberate.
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
        *) blind "unknown line in config/own_mirror_policy.conf: $line" ;;
    esac
done < "$POLICY"
[ "${#EX_HOSTS[@]}" -gt 0 ] || blind "policy file declares no EXCLUDED_HOST"

is_ex_remote(){ local r; for r in "${EX_REMOTES[@]}"; do [ "$1" = "$r" ] && return 0; done; return 1; }

# ── the installer's own URL parsing ─────────────────────────────────────────
# Extract url_host, base_name_for_host and normalise_token from
# install_upstreams.sh (each from its `name() {` line to the first line that is
# exactly `}`) and load them. Only the function definitions are evaluated; the
# installer itself is never run.
INSTALLER="$ROOT/install_upstreams.sh"
[ -f "$INSTALLER" ] || blind "install_upstreams.sh not found: the installer's host parsing cannot be reused"
for fn in url_host base_name_for_host normalise_token; do
    def="$(awk -v f="$fn" '$0 ~ "^"f"\\(\\) \\{" {c=1} c {print} c && /^}$/ {exit}' "$INSTALLER")"
    [ -n "$def" ] || blind "function $fn() not found in install_upstreams.sh"
    eval "$def"
    declare -F "$fn" >/dev/null || blind "function $fn() did not load from install_upstreams.sh"
done
# remote_base_for_host HOST -> the remote base name the installer gives HOST
remote_base_for_host(){ normalise_token "$(base_name_for_host "$1")"; }
# url_host_of URL -> the host as the installer reads it
url_host_of(){ url_host "$1"; }
# is_ex_url_host RAWHOST -> 0 when the host (as url_host returns it) is excluded
is_ex_url_host(){
    local raw="$1" h x
    h="${raw%.}"
    for x in "${EX_HOSTS[@]}"; do
        [ "$h" = "$x" ] && return 0
        [[ "$h" == *".$x" ]] && return 0
    done
    is_ex_remote "$(remote_base_for_host "$raw")" && return 0
    return 1
}
# is_ex_url URL -> 0 when the URL points at an excluded host
is_ex_url(){ is_ex_url_host "$(url_host_of "$1")"; }

# ── control needles ─────────────────────────────────────────────────────────
[ "$(url_host_of 'ssh://git@codeberg.org/HelixDevelopment/constitution.git')" = codeberg.org ] || blind "host extractor: ssh:// needle"
[ "$(url_host_of 'git@github.com:HelixDevelopment/HelixConstitution.git')" = github.com ] || blind "host extractor: scp-style needle"
[ "$(url_host_of 'https://api.gitflic.ru/project/x')" = api.gitflic.ru ] || blind "host extractor: https needle"
[ "$(url_host_of 'https://h.example/a@b.git')" = h.example ] || blind "host extractor: '@' in the path needle"
[ "$(url_host_of 'ssh://u@v@h.example/a.git')" = h.example ] || blind "host extractor: '@' in the userinfo needle"
for x in "${EX_HOSTS[@]}"; do
    is_ex_url "ssh://git@$x/n/r.git"     || blind "matcher misses the excluded host $x itself"
    is_ex_url "ssh://git@$x./n/r.git"    || blind "matcher misses $x with a trailing dot"
    is_ex_url "ssh://git@www.$x/n/r.git" || blind "matcher misses a subdomain of $x"
done
is_ex_url "git@no-such-host.invalid:a/b.git" && blind "matcher reports a fabricated host as excluded"

# ── C1 upstream recipes ─────────────────────────────────────────────────────
# recipe_url FILE -> the UPSTREAMABLE_REPOSITORY the recipe leaves behind, read
# the way install_upstreams.sh reads it (sourced in a subshell, EXIT-trap
# capture). Returns the recipe's own exit status.
RECIPE_PATH=/usr/bin:/bin
recipe_url(){
    env -i PATH="$RECIPE_PATH" HOME=/nonexistent bash -c \
        'set -uo pipefail; unset UPSTREAMABLE_REPOSITORY; trap '\''printf "%s" "${UPSTREAMABLE_REPOSITORY:-}"'\'' EXIT; . "$1" >/dev/null 2>&1' \
        recipe "$1"
}
f0=$fails
UPD="$ROOT/upstreams"; [ -d "$UPD" ] || UPD="$ROOT/Upstreams"
if [ -d "$UPD" ]; then
    # Control needle for the runner: a known recipe must come back intact.
    NEEDLE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/cm_own_mirror_needle.XXXXXX")" || blind "recipe runner: cannot create a needle directory"
    trap 'rm -rf -- "${NEEDLE_DIR:?}"' EXIT
    printf 'export UPSTREAMABLE_REPOSITORY="ssh://git@needle.invalid/n/r.git"\n' > "$NEEDLE_DIR/needle.sh"
    nurl="$(recipe_url "$NEEDLE_DIR/needle.sh")"; nrc=$?
    [ "$nrc" -eq 0 ] && [ "$nurl" = "ssh://git@needle.invalid/n/r.git" ] \
        || blind "recipe runner cannot source a known needle recipe (rc $nrc; is bash on PATH=$RECIPE_PATH?)"
    n=0
    shopt -s nullglob
    for f in "$UPD"/*.sh; do
        url="$(recipe_url "$f")"; rrc=$?
        [ "$rrc" -eq 0 ] || { fail "C1 $(basename "$f") exits $rrc when sourced (install_upstreams.sh refuses it)"; continue; }
        [ -n "$url" ] || { fail "C1 $(basename "$f") declares no UPSTREAMABLE_REPOSITORY"; continue; }
        n=$((n+1))
        h="$(url_host_of "$url")"
        if is_ex_url_host "$h"; then fail "C1 upstream recipe $(basename "$f") declares excluded host $h (installer remote name: $(remote_base_for_host "$h"))"; fi
    done
    shopt -u nullglob
    [ "$n" -gt 0 ] || blind "C1 recipe directory $UPD parsed to zero declared URLs"
    [ "$fails" -gt "$f0" ] || pass "C1 $n upstream recipe(s), none on an excluded host"
else
    pass "C1 no upstreams/ directory (nothing declared)"
fi

# ── C2 release configuration ────────────────────────────────────────────────
# The release engine's own line rules (release_all.sh, configuration section).
trim(){ local v="$1"; v="${v#"${v%%[![:space:]]*}"}"; v="${v%"${v##*[![:space:]]}"}"; printf '%s' "$v"; }
# Where the engine sends a TARGET whose api-base is empty: its derive table.
default_base(){
    case "$1" in
        github) echo https://api.github.com ;; gitlab) echo https://gitlab.com ;;
        codeberg) echo https://codeberg.org ;; m3w) echo https://git.m3w.org ;;
        gitflic) echo https://api.gitflic.ru ;; gitverse) echo https://api.gitverse.ru ;;
        bitbucket) echo https://api.bitbucket.org/2.0 ;; gitee) echo https://gitee.com/api/v5 ;;
        azuredevops) echo https://dev.azure.com ;; codecommit) echo aws ;;
        *) return 1 ;;
    esac
}
f0=$fails
RC="$ROOT/config/release.conf"
if [ -f "$RC" ]; then
    t=0; push_set=0; push_val=""
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%%#*}"; line="$(trim "$line")"
        [ -n "$line" ] || continue
        key="${line%%=*}"; val="${line#*=}"
        key="${key//[[:space:]]/}"; val="$(trim "$val")"
        case "$key" in
            TARGET)
                t=$((t+1))
                IFS='|' read -r plat base _slot _var <<< "$val"
                if [ -z "$base" ]; then
                    base="$(default_base "$plat")" || { fail "C2 release.conf TARGET $plat has an empty api-base and no known default host"; continue; }
                fi
                h="$(url_host_of "$base")"
                is_ex_url_host "$h" && fail "C2 release.conf TARGET $plat on excluded host $h"
                ;;
            PUSH_REMOTES)
                push_set=1; push_val="$val"
                for r in $val; do
                    is_ex_remote "$r" && fail "C2 release.conf PUSH_REMOTES names excluded remote $r"
                done
                ;;
        esac
    done < "$RC"
    [ "$t" -gt 0 ] || blind "C2 config/release.conf parsed to zero TARGET rows"
    if [ "$push_set" = 0 ]; then
        fail "C2 release.conf has no PUSH_REMOTES (the release engine then pushes to every git remote)"
    elif [ -z "$push_val" ]; then
        fail "C2 release.conf PUSH_REMOTES is empty (the release engine then pushes to every git remote)"
    fi
    [ "$fails" -gt "$f0" ] || pass "C2 release.conf: $t target(s) checked, none excluded; PUSH_REMOTES declared"
else
    fail "C2 config/release.conf is missing (the release engine then derives targets and push remotes from every git remote)"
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
        h="$(url_host_of "$base")"
        is_ex_url_host "$h" && fail "C3 forge_branch_protect built-in target $name on excluded host $h"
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
        nm="$(remote_base_for_host "$h")"
        grep -qiF -- "has NO $nm mirror" "$DOC" || fail "C4 docs/forges_and_mirrors.md lacks the statement 'has NO $nm mirror'"
    done
    [ "$fails" -gt "$f0" ] || pass "C4 policy documented in docs/forges_and_mirrors.md"
else
    fail "C4 docs/forges_and_mirrors.md is missing"
fi

if [ "$fails" -gt 0 ]; then echo "RESULT: FAIL ($fails)"; exit 1; fi
echo "RESULT: PASS"
exit 0
