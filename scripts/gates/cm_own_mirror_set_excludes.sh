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
#      the host of every TARGET api-base read with the API-BASE grammar (curl
#      consumes it; see below), an EMPTY api-base resolved to the platform's
#      default (`codeberg` -> codeberg.org, as the engine does; a codecommit
#      row whose api-base is the engine's own marker `aws` has no URL host), and
#      every name in every PUSH_REMOTES assignment. A missing file, a missing
#      PUSH_REMOTES or an empty one is a FAIL: the engine then pushes to, or
#      derives targets from, EVERY git remote, which the gate cannot see;
#   C3 `scripts/security/forge_branch_protect.sh --list` (if present): the name
#      and API host of every BUILT-IN target (API-base grammar);
#   C4 `docs/forges_and_mirrors.md` names every excluded host and states
#      "has NO <name> mirror" for each, <name> being the remote name the
#      installer gives that host (the decision is documented, not only enforced).
#
# ── Host matching (review r2 NEW-1, r1 F-4; follow-ups review r1 R1-1) ──────
# Every URL first has to match an ALLOWLIST URL grammar (strict_url_host,
# below): git, curl and ssh, which actually connect, read '#', '?', '%',
# backslashes, blanks, non-ASCII hosts, several '@', brackets and numeric hosts
# differently from a lexical parser, so such a URL is a FAIL before any host is
# judged. The host the grammar reads must also equal the host install_upstreams.sh's
# OWN `url_host` reads (its definition is extracted from the installer and
# loaded, never copied); the remote name comes from its OWN
# `base_name_for_host` + `normalise_token`. A URL is EXCLUDED when its host,
# with one trailing dot removed, equals an EXCLUDED_HOST or ends in
# ".<EXCLUDED_HOST>", or when the installer would name its remote after an
# EXCLUDED_REMOTE (for example a host `codeberg.<anything>` becomes `codeberg`).
# A remote or target NAME is excluded when it equals an EXCLUDED_REMOTE without
# case, or is the installer's collision form `<EXCLUDED_REMOTE>_<suffix>`.
# WHO CONSUMES a URL is part of the grammar (follow-ups review r2, R2-1): a
# recipe URL is read by git (scp form allowed), an api-base (C2, C3) is read by
# curl, which reads a scheme-less `a:b@host/...` as userinfo `a:b` and host
# `host`. So an api-base must be `http(s)://host[:port][/path]` with no '@'
# anywhere and no scheme-less form (strict_api_host).
#
# ── Control needles (§11.4.201(6)/(7)(b), §11.4.273) ─────────────────────────
# Before any verdict the loaded host extractor is certified on known inputs (an
# ssh:// URL, an scp-style URL, an https URL with a path, an '@' in the path and
# an '@' in the userinfo); the URL grammar must read six known-good URLs with
# their host and refuse one member of every refused class, and the api-base
# grammar three known-good bases and seven refused ones; every EXCLUDED_HOST
# MUST be matched, also with a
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
# installer would name its remote `codeberg`; that is deliberate. Host NAMES
# are judged, not what they resolve to: a DNS alias of codeberg.org, an
# `insteadOf` rule or an ssh `Host` alias in a user's configuration is not
# seen (IP literals and single-label hosts are refused for that reason).
# The class census docs/qa/no_codeberg_own_mirror_2026-12-09/url_host_census.py
# checks both grammars against what really connects: git and ssh for a recipe
# URL, curl for an api-base (its TARGET column), and reports a DIVERGE row when
# the gate's reading differs from the program's for either use. A codecommit
# TARGET is published through the aws CLI, which never contacts the api-base;
# a codecommit row naming an excluded host is still a FAIL, because the gate
# judges what the configuration DECLARES.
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

# is_ex_remote NAME -> 0 when NAME, compared without case, is an EXCLUDED_REMOTE
# or one of the installer's collision forms of it (`<remote>_<suffix>`, for
# example codeberg_helixdevelopment or codeberg_org; install_upstreams.sh, the
# L1-L5 naming levels).
is_ex_remote(){ local r n="${1,,}"; for r in "${EX_REMOTES[@]}"; do r="${r,,}"; [ "$n" = "$r" ] && return 0; [[ "$n" == "$r"_* ]] && return 0; done; return 1; }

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

# ── allowlist URL grammar (review r1 of the follow-ups, R1-1) ───────────────
# The installer's url_host is a lexical reader; git, curl and ssh are what
# connect. They disagree on '#', '?', percent-encoding, backslashes, blanks,
# non-ASCII hosts, several '@', brackets, numeric hosts and single-label hosts
# (aliases). So every declared URL must first match this grammar, and a URL
# that does not is a FAIL (never a PASS, never BLIND):
#   scheme://[user@]host[:port][/path]   scheme in ssh, git+ssh, ssh+git, git,
#                                         http, https (any case)
#   [user@]host:path                      scp form, path not starting with ':'
#   /absolute/path                        a local path (no host)
# where the whole URL is printable ASCII with no blank, has no '#', '?', '%',
# '\' or '::', has at most one '@' and does not start with '-'; user is
# [A-Za-z0-9._~-]+; host is two or more labels [a-z0-9]([a-z0-9-]*[a-z0-9])?
# joined by '.', any case, one optional trailing '.'; a host whose every label
# is decimal digits or 0x-hex (an IP literal in any notation) is refused, as is
# a port that is not 1-5 digits. strict_url_host prints the host (lower-cased,
# trailing dot kept) and returns 0, or prints the reason and returns 1.
strict_url_host(){
    local u="$1" t s auth h port
    [ -n "$u" ] || { printf 'empty URL'; return 1; }
    t="$(printf '%s' "$u" | LC_ALL=C tr -d '\041-\176')"
    [ -z "$t" ] || { printf 'contains a blank, a control byte or a non-ASCII byte'; return 1; }
    case "$u" in
        *'#'*) printf "contains '#'"; return 1 ;;
        *'?'*) printf "contains '?'"; return 1 ;;
        *'%'*) printf "contains '%%' (percent-encoding)"; return 1 ;;
        *'\'*) printf "contains a backslash"; return 1 ;;
        *'::'*) printf "contains '::' (a git transport helper)"; return 1 ;;
        -*) printf "starts with '-'"; return 1 ;;
    esac
    t="${u//[^@]/}"; [ "${#t}" -le 1 ] || { printf "contains more than one '@'"; return 1; }
    if [[ "$u" =~ ^([A-Za-z][A-Za-z0-9+.-]*)://([^/]*)(/.*)?$ ]]; then
        s="${BASH_REMATCH[1],,}"; auth="${BASH_REMATCH[2]}"
        case "$s" in ssh|git+ssh|ssh+git|git|http|https) ;; *) printf "scheme %s is not allowed" "$s"; return 1 ;; esac
        [[ "$auth" =~ ^([A-Za-z0-9._~-]+@)?([^@:]+)(:([0-9]{1,5}))?$ ]] || { printf 'authority %s is not [user@]host[:port]' "$auth"; return 1; }
        h="${BASH_REMATCH[2]}"; port="${BASH_REMATCH[4]}"
    elif [[ "$u" =~ ^/ ]]; then
        printf ''; return 0
    elif [[ "$u" =~ ^([A-Za-z0-9._~-]+@)?([^@:/]+):(.*)$ ]]; then
        h="${BASH_REMATCH[2]}"
    else
        printf 'not an allowed URL shape (scheme://, scp-style or /absolute)'; return 1
    fi
    : "${port:=}"
    check_host "${h,,}"
}
# check_host HOST (lower-cased) -> prints HOST and returns 0 when it is two or
# more DNS labels and not an IP literal in any notation; otherwise prints the
# reason and returns 1. Shared by the recipe grammar and the api-base grammar.
check_host(){
    local h="$1" lab allnum=1
    [[ "$h" =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?)(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+\.?$ ]] \
        || { printf 'host %s is not two or more DNS labels' "$h"; return 1; }
    for lab in ${h//./ }; do [[ "$lab" =~ ^([0-9]+|0x[0-9a-f]*)$ ]] || allnum=0; done
    [ "$allnum" = 0 ] || { printf 'host %s is an IP literal (the excluded-host check cannot judge it)' "$h"; return 1; }
    printf '%s' "$h"; return 0
}
# ── api-base grammar (follow-ups review r2, R2-1) ───────────────────────────
# A release.conf TARGET api-base and a forge_branch_protect target api-base are
# read by curl, not by git: curl reads a scheme-less `a:b@host/...` as userinfo
# `a:b` and host `host`, where the git grammar above reads the scp host `a`. So
# which program consumes a URL is part of the grammar. An api-base must be
#   http(s)://host[:port][/path]          (scheme in any case)
# with no userinfo (no '@' anywhere), no scheme-less or scp form, and the same
# character rules and host rules as above. strict_api_host prints the host
# (lower-cased, trailing dot kept) and returns 0, or prints the reason and
# returns 1.
strict_api_host(){
    local u="$1" t h
    [ -n "$u" ] || { printf 'empty api-base'; return 1; }
    t="$(printf '%s' "$u" | LC_ALL=C tr -d '\041-\176')"
    [ -z "$t" ] || { printf 'contains a blank, a control byte or a non-ASCII byte'; return 1; }
    case "$u" in
        *'#'*) printf "contains '#'"; return 1 ;;
        *'?'*) printf "contains '?'"; return 1 ;;
        *'%'*) printf "contains '%%' (percent-encoding)"; return 1 ;;
        *'\'*) printf "contains a backslash"; return 1 ;;
        *'@'*) printf "contains '@' (curl would read a userinfo and connect to the host after it)"; return 1 ;;
        *'::'*) printf "contains '::'"; return 1 ;;
    esac
    [[ "$u" =~ ^[Hh][Tt][Tt][Pp][Ss]?://([^/:]+)(:[0-9]{1,5})?(/.*)?$ ]] \
        || { printf 'not http(s)://host[:port][/path] (curl guesses a scheme for anything else)'; return 1; }
    h="${BASH_REMATCH[1]}"
    check_host "${h,,}"
}
# api_checked_host BASE -> prints the host and returns 0 when BASE matches the
# api-base grammar; otherwise prints the reason and returns 1.
api_checked_host(){
    local h
    h="$(strict_api_host "$1")" || { printf 'refused by the api-base grammar: %s' "$h"; return 1; }
    printf '%s' "$h"; return 0
}
# url_checked_host URL -> prints the host and returns 0 when the URL matches the
# grammar AND the installer's url_host reads the same host; otherwise prints the
# reason and returns 1. The excluded-host decision is made by the caller.
url_checked_host(){
    local u="$1" h ih
    h="$(strict_url_host "$u")" || { printf 'refused by the URL grammar: %s' "$h"; return 1; }
    ih="$(url_host_of "$u")"
    [ "$ih" = "$h" ] || { printf 'the installer reads host %s, the URL grammar reads %s' "$ih" "$h"; return 1; }
    printf '%s' "$h"; return 0
}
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
# The URL grammar: known-good shapes are read with their host, and one member
# of every refused class is refused (a grammar that accepts everything, or
# refuses everything, is blind).
for ng in 'ssh://git@codeberg.org/n/r.git|codeberg.org' 'git@github.com:a/b.git|github.com' \
          'https://api.gitflic.ru/project/x|api.gitflic.ru' 'ssh://git@git.m3w.org:2222/a/b.git|git.m3w.org' \
          'SSH://git@CodeBerg.ORG./a|codeberg.org.' '/srv/git/r.git|'; do
    got="$(strict_url_host "${ng%|*}")" && [ "$got" = "${ng##*|}" ] || blind "URL grammar needle: ${ng%|*} read as '$got', want '${ng##*|}'"
done
for ng in 'https://codeberg.org#@github.com/a' 'https://codeberg.org?@github.com/a' 'https://codeberg%2eorg/a' \
          'https://github.com\@codeberg.org/a' 'https://codeberg.org /a' $'https://codeberg\xe3\x80\x82org/a' \
          'ssh://a@b@codeberg.org/a' 'ssh://git@217.197.91.145/a' 'https://0xd9c55b91/a' 'git@cb:a/b.git' \
          'ssh://git@[codeberg.org]/a' 'foo::https://codeberg.org/a' 'ftp://codeberg.org/a' '-oProxyCommand=x:a'; do
    strict_url_host "$ng" >/dev/null && blind "URL grammar needle: $ng was accepted"
done
# The api-base grammar (curl reads these): known-good bases with their host,
# and one member of every refused class refused.
for ng in 'https://api.github.com|api.github.com' 'https://git.m3w.org/api/v1|git.m3w.org' \
          'HTTPS://GitLab.com:443/api/v4|gitlab.com'; do
    got="$(strict_api_host "${ng%|*}")" && [ "$got" = "${ng##*|}" ] || blind "api-base grammar needle: ${ng%|*} read as '$got', want '${ng##*|}'"
done
for ng in 'git.m3w.org:x@codeberg.org' 'codeberg.org' 'https://a@codeberg.org' 'ssh://git@github.com/x' \
          '/srv/api' 'https://0xd9.0xc55b91' 'https://codeberg.org#x'; do
    strict_api_host "$ng" >/dev/null && blind "api-base grammar needle: $ng was accepted"
done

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
        h="$(url_checked_host "$url")" || { fail "C1 upstream recipe $(basename "$f"): $h"; continue; }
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
                # CodeCommit: the engine's own marker `aws` (an AWS region endpoint
                # through the aws CLI, no URL host). Only that exact value is
                # skipped; any other api-base on a codecommit row is judged.
                [ "$plat" = codecommit ] && [ "$base" = aws ] && continue
                # An api-base is consumed by curl: the api-base grammar, not the git one.
                h="$(api_checked_host "$base")" || { fail "C2 release.conf TARGET $plat api-base: $h"; continue; }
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
    out="$(env -i PATH=/usr/bin:/bin HOME=/nonexistent KEYS_FILE=/dev/null bash "$FBP" --list 2>/dev/null)"; lrc=$?
    [ "$lrc" -eq 0 ] || blind "C3 forge_branch_protect.sh --list exits $lrc (its own target checks refused a built-in target; run it to see why)"
    t=0
    while IFS='|' read -r name _prov base _o _r _tok; do
        [ -n "$name" ] || continue
        t=$((t+1))
        h="$(api_checked_host "$base")" || { fail "C3 forge_branch_protect built-in target $name api-base: $h"; continue; }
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
