#!/usr/bin/env bash
# cm_agent_extension_surface_complete.sh — CM-AGENT-EXTENSION-SURFACE-COMPLETE gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Enforces ONE invariant over the host's Pi extension surface, in the words the
#   operator gave it: EVERY entry in the Pi extension directory is EITHER a
#   registry row the installer manages OR explicitly declared external with a
#   reason — an UNEXPLAINED entry is a FAIL — and the same discipline is applied
#   to the other two surfaces that decide what a Pi agent can actually load: the
#   registered PACKAGES (`~/.pi/agent/settings.json` `packages`) and the
#   capability × platform reachability matrix.
#
#   It is the seam for three defects that were measured and previously
#   unobservable (§11.4.225 / §11.4.273 forensic pattern: the surface that is not
#   inventoried is the surface that drifts):
#     * installed-but-unmanaged extensions — `rtk.ts` (a REAL FILE written by the
#       rtk CLI) and `pi-model-customize.json` (a package's config data) sat in
#       the directory with no declaration anywhere;
#     * competing implementations — `pi-subagents` AND `@tintinweb/pi-subagents`
#       both registered and loaded (audit SC-11);
#     * per-platform capability divergence — Lumen/CodeGraph/Jev each reachable
#       from a different subset of platforms (audit SC-07), a matrix nothing
#       re-verified.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_agent_extension_surface_complete.sh [OPTIONS]
#     --root DIR                constitution root (default: this script's ../..)
#     --home DIR                home every `~` path resolves under (default $HOME;
#                               a FIXTURE home can never touch the real one)
#     --extensions-dir DIR      Pi extension directory
#                               (default <home>/.pi/agent/extensions)
#     --settings FILE           Pi settings file (default <home>/.pi/agent/settings.json)
#     --extensions-file FILE    registry declaration (default <root>/scripts/agent_extensions/extensions.tsv)
#     --host-extensions-file F  host entry classification (default .../host_pi_extensions.tsv)
#     --host-packages-file F    package inventory (default .../host_pi_packages.tsv)
#     --capabilities-file F     capability matrix (default .../capabilities.tsv)
#     --quiet                   suppress PASS/INFO lines (FAIL/WARN/PENDING always print)
#     -h|--help                 this usage
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The five DATA files above + the live host state they describe. Nothing else:
#   no hardcoded platform list, no guess about an entry (§11.4.6).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One line per finding on stdout, prefix-tagged:
#     PASS <invariant> <detail>      the invariant holds
#     FAIL <invariant> <detail>      the invariant is VIOLATED (exit 1)
#     WARN <invariant> <detail>      present-but-not-clean, does NOT fail the gate
#                                    (a stale declaration, an unwired row)
#     PENDING <invariant> <detail>   a RECORDED, tracked debt with an operator
#                                    action outstanding (exit 3 — NEVER a pass)
#     GAP <capability/platform> <evidence>   an enumerated honest gap (§11.4.280)
#     INFO ...                       context, never a verdict
#   Then one `VERDICT:<PASS|FAIL|PENDING|BLIND>` line.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  PASS    — every entry classified, every managed entry a verified symlink,
#                every registered package declared, no unrecorded duplicate, every
#                REACHABLE capability cell resolves.
#   1  FAIL    — at least one invariant is violated (see the FAIL lines).
#   2  usage error, or a data file that is missing/unreadable/malformed.
#   5  PENDING — no invariant is violated, but a recorded, tracked debt still has
#                an operator action outstanding (a superseded package still
#                registered). A consuming seam MUST NOT read this as a pass.
#                (5, not 3: the §11.4.164 pull seam already reads 3 as SKIP
#                "nothing inspected", and a PENDING surface WAS inspected — the
#                two must not be reported as the same state.)
#   4  BLIND   — there is no Pi surface to inspect under --home (no extensions
#                directory and no settings file): nothing was checked, and an
#                un-inspected surface is never reported clean (§11.4.201(4)).
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   NONE. Read-only: it stats/reads the host paths and the five data files. It
#   never writes, never creates a directory, never touches the network.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash >= 4.2, coreutils (readlink, realpath, basename), python3 for JSON reads
#   (absent => the two JSON-dependent sections are BLIND-by-name, never silently
#   skipped). Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.228(A)(4) (per-platform compatibility declaration + catalogue) ·
#   §11.4.280 (honest per-platform gap, never an invented mechanism) ·
#   §11.4.227 (extend, never duplicate an implementation) ·
#   §11.4.201 (a guard asserts the real condition; a false refusal is a FAIL-bluff
#   too, which is why "declared but absent" is a WARN and not a FAIL) ·
#   §11.4.273 (control needle: an empty read is BLIND, never clean) ·
#   §11.4.289 (real filesystem state, no stubs) · §1.1 (paired mutation:
#   cm_agent_extension_surface_complete_mutation_test.sh).
#   Docs: docs/scripts/cm_agent_extension_surface_complete.md,
#         docs/extensions/EXTENSIONS_CATALOG.md
#   Tests: tests/extensions/test_agent_extension_surface.sh
# Classification: universal (§11.4.17) — consumer-owned DATA per §11.4.35.
# Last verified: 2026-12-05
set -uo pipefail

GATE="CM-AGENT-EXTENSION-SURFACE-COMPLETE"
SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2

DATA_DIR="$ROOT/scripts/agent_extensions"
EXT_FILE="$DATA_DIR/extensions.tsv"
HOST_EXT_FILE="$DATA_DIR/host_pi_extensions.tsv"
HOST_PKG_FILE="$DATA_DIR/host_pi_packages.tsv"
CAP_FILE="$DATA_DIR/capabilities.tsv"

HOME_DIR=${HOME:-}
EXT_DIR=""
SETTINGS=""
QUIET=0

usage() { sed -n '2,80p' "$0" | sed 's/^# \{0,1\}//'; }
die_usage() { printf 'cm_agent_extension_surface_complete: %s\n' "$*" >&2; exit 2; }

while [ $# -gt 0 ]; do
    case "$1" in
        --root)                ROOT=${2:-}; shift 2 ;;
        --home)                HOME_DIR=${2:-}; shift 2 ;;
        --extensions-dir)      EXT_DIR=${2:-}; shift 2 ;;
        --settings)            SETTINGS=${2:-}; shift 2 ;;
        --extensions-file)     EXT_FILE=${2:-}; shift 2 ;;
        --host-extensions-file) HOST_EXT_FILE=${2:-}; shift 2 ;;
        --host-packages-file)  HOST_PKG_FILE=${2:-}; shift 2 ;;
        --capabilities-file)   CAP_FILE=${2:-}; shift 2 ;;
        --quiet)               QUIET=1; shift ;;
        -h|--help)             usage; exit 0 ;;
        *)                     die_usage "unknown argument: $1" ;;
    esac
done

[ -n "$ROOT" ]      || die_usage "--root is empty"
[ -d "$ROOT" ]      || die_usage "root is not a directory: $ROOT"
[ -n "$HOME_DIR" ]  || die_usage "cannot determine the home directory (\$HOME is empty; pass --home DIR)"
[ -d "$HOME_DIR" ]  || die_usage "home is not a directory: $HOME_DIR"
HOME_DIR=$(cd -- "$HOME_DIR" && pwd -P) || die_usage "cannot resolve home: $HOME_DIR"
for f in "$EXT_FILE" "$HOST_EXT_FILE" "$HOST_PKG_FILE" "$CAP_FILE"; do
    [ -r "$f" ] || die_usage "data file not readable: $f"
done
[ -n "$EXT_DIR" ]  || EXT_DIR="$HOME_DIR/.pi/agent/extensions"
[ -n "$SETTINGS" ] || SETTINGS="$HOME_DIR/.pi/agent/settings.json"

# ── results ─────────────────────────────────────────────────────────────────
FAILED=0
PENDING=0
INSPECTED=0
FAIL_LINES=()
TAB=$(printf '\t')
# status/detail are TAB separated in every machine-readable line; ${TAB} is a real
# tab because $'\t' inside double quotes does NOT expand (a literal $'\t' in a
# machine line would make every consumer mis-parse it).

say()  { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }
pass() { say "PASS $*"; }
warn() { printf 'WARN %s\n' "$*"; }
info() { say "INFO $*"; }
gap()  { say "GAP $*"; }
fail() { FAILED=1; FAIL_LINES+=("$*"); printf 'FAIL %s\n' "$*"; }
pend() { PENDING=1; printf 'PENDING %s\n' "$*"; }

# expand_home <path> — a leading `~` (or `~/…`) resolves under HOME_DIR.
expand_home() {
    case "$1" in
        '~')   printf '%s' "$HOME_DIR" ;;
        '~/'*) printf '%s/%s' "$HOME_DIR" "${1#\~/}" ;;
        *)     printf '%s' "$1" ;;
    esac
}

# validate_tsv <file> <ncols> — refuses a row whose field count is wrong.
# A silently mangled row would drop a real entry from the inventory, so a
# malformed declaration is a config error (exit 2), never a skipped row
# (§11.4.201 fail-closed). Runs BEFORE any read loop, so a bad file never
# half-populates an array.
validate_tsv() {
    local file=$1 n=$2 line nf lineno=0
    while IFS= read -r line || [ -n "$line" ]; do
        lineno=$((lineno + 1))
        case "$line" in ''|'#'*) continue ;; esac
        nf=$(printf '%s' "$line" | awk -F'\t' '{print NF}')
        if [ "$nf" -ne "$n" ]; then
            printf 'cm_agent_extension_surface_complete: MALFORMED %s:%s has %s fields, expected %s\n' "$file" "$lineno" "$nf" "$n" >&2
            exit 2
        fi
    done < "$file"
}

# ── invariant A0: the two registry declarations are non-empty ───────────────
# A declared-NOTHING surface would make every entry below "unexplained" or, worse,
# make the scan vacuously clean. An empty read is BLIND, never PASS.
REG_IDS=(); REG_SRC=(); REG_KIND=()
validate_tsv "$EXT_FILE" 5
while IFS=${TAB} read -r _id _kind _src _probe _decl; do
    case "$_id" in ''|'#'*) continue ;; esac
    REG_IDS+=("$_id"); REG_KIND+=("$_kind"); REG_SRC+=("$_src")
done < "$EXT_FILE"
if [ "${#REG_IDS[@]}" -eq 0 ]; then
    printf 'FAIL A0 %s has no extension rows — nothing can be classified\n' "$EXT_FILE"
    printf 'VERDICT:FAIL\n'
    exit 1
fi
pass "A0 registry declaration carries ${#REG_IDS[@]} rows"

# ── load the host entry classification ──────────────────────────────────────
HE_ENTRY=(); HE_CLASS=(); HE_REF=(); HE_REASON=()
validate_tsv "$HOST_EXT_FILE" 4
while IFS=${TAB} read -r _e _c _r _why; do
    case "$_e" in ''|'#'*) continue ;; esac
    HE_ENTRY+=("$_e"); HE_CLASS+=("$_c"); HE_REF+=("$_r"); HE_REASON+=("$_why")
done < "$HOST_EXT_FILE"
if [ "${#HE_ENTRY[@]}" -eq 0 ]; then
    printf 'FAIL A0 %s declares no host entries — an undeclared surface cannot be classified\n' "$HOST_EXT_FILE"
    printf 'VERDICT:FAIL\n'
    exit 1
fi

# declared_class <entry> — echoes the class, or nothing when undeclared.
declared_class() {
    local want=$1 i
    for i in "${!HE_ENTRY[@]}"; do
        [ "${HE_ENTRY[$i]}" = "$want" ] && { printf '%s' "${HE_CLASS[$i]}"; return 0; }
    done
    return 1
}
declared_ref() {
    local want=$1 i
    for i in "${!HE_ENTRY[@]}"; do
        [ "${HE_ENTRY[$i]}" = "$want" ] && { printf '%s' "${HE_REF[$i]}"; return 0; }
    done
    return 1
}

# ── invariant A1: every entry in the extensions directory is classified ─────
EXT_PRESENT=0
if [ -d "$EXT_DIR" ]; then
    INSPECTED=1
    A1_N=0
    while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        A1_N=$((A1_N + 1))
        if ! cls=$(declared_class "$entry"); then
            fail "A1${TAB}unexplained entry '$entry' in $EXT_DIR — declare it in $HOST_EXT_FILE (managed-symlink when it is a registry row, external-file/external-config-data with its owner and a reason when it is not)"
        fi
    done < <(find "$EXT_DIR" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | sort)
    EXT_PRESENT=$A1_N
    if [ "$A1_N" -eq 0 ]; then
        # An empty directory is a real state (nothing installed); it is NOT blind:
        # the surface exists and was read. Say so instead of implying coverage.
        warn "A1 $EXT_DIR exists but holds no entries — nothing installed for Pi to load"
    else
        pass "A1 all $A1_N entries of $EXT_DIR are declared (managed or external)"
    fi
fi

# ── invariant A2/A3: the declared class MATCHES the filesystem shape ────────
A2_OK=0
A2_OTHER_CHECKOUT=0   # assigned, not inherited: a counter read from the environment would let a caller move the tally
for i in "${!HE_ENTRY[@]}"; do
    entry=${HE_ENTRY[$i]}; cls=${HE_CLASS[$i]}; ref=${HE_REF[$i]}; why=${HE_REASON[$i]}
    target="$EXT_DIR/$entry"
    case "$cls" in
        managed-symlink)
            if [ ! -e "$target" ] && [ ! -L "$target" ]; then
                warn "A2 $entry declared managed-symlink but absent — run scripts/agent_extensions/install_agent_extensions.sh --scope user --non-interactive"
                continue
            fi
            if [ ! -L "$target" ]; then
                fail "A2${TAB}copy-vs-symlink DRIFT: $target is not a symlink; a managed entry must be a link to its canonical source (delete it and re-run the installer)"
                continue
            fi
            # canonical source from the registry row the entry names
            expect=""; expect_rel=""
            for j in "${!REG_IDS[@]}"; do
                if [ "${REG_IDS[$j]}" = "$ref" ]; then expect="$ROOT/${REG_SRC[$j]}"; expect_rel=${REG_SRC[$j]}; break; fi
            done
            if [ -z "$expect" ]; then
                fail "A2${TAB}$entry declares ref '$ref' which is not a pi-extension row of $EXT_FILE"
                continue
            fi
            if [ "$(basename -- "$expect")" != "$entry" ]; then
                fail "A2${TAB}$entry does not match the installer's link name basename($expect_rel) — the declaration and the registry disagree"
                continue
            fi
            got=$(readlink -- "$target" 2>/dev/null || true)
            got_real=$(readlink -f -- "$target" 2>/dev/null || true)
            exp_real=$(readlink -f -- "$expect" 2>/dev/null || true)
            if [ -z "$got_real" ]; then
                fail "A2${TAB}$entry resolves to '${got:-?}' but that target does not exist (dangling link)"
                continue
            fi
            if [ "$got_real" != "$exp_real" ]; then
                # CONSUMER-AWARE: a host installs ONE extension set, and a consuming project
                # sees its own submodules/constitution copy. The installed symlink therefore
                # legitimately points at a DIFFERENT checkout of the SAME file. Compare
                # CONTENT, not path: identical sha256 means the same canonical source, while
                # a different file (hijacked, stale, or someone else's extension) still fails.
                # Loosening to "any path" would accept a hijack; requiring one exact path
                # would fail every consumer. Content identity is the honest middle.
                got_sha=$(sha256sum -- "$got_real" 2>/dev/null | cut -d" " -f1)
                exp_sha=$(sha256sum -- "$exp_real" 2>/dev/null | cut -d" " -f1)
                if [ -z "$got_sha" ] || [ -z "$exp_sha" ] || [ "$got_sha" != "$exp_sha" ]; then
                    fail "A2${TAB}$entry resolves to '${got:-?}' whose CONTENT differs from the canonical source '$expect' (hijacked, stale or a different extension)"
                    continue
                fi
                A2_OTHER_CHECKOUT=$(( A2_OTHER_CHECKOUT + 1 ))
            fi
            A2_OK=$((A2_OK + 1))
            ;;
        external-file|external-config-data)
            if [ -z "$ref" ] || [ -z "$why" ]; then
                fail "A3${TAB}external row $entry must name its owner (ref) and a reason"
                continue
            fi
            if [ ! -e "$target" ] && [ ! -L "$target" ]; then
                warn "A3 $entry declared $cls but absent — the declaration is stale (remove the row, or the owner re-installs it)"
                continue
            fi
            if [ -L "$target" ]; then
                fail "A3${TAB}$entry is declared $cls but is a SYMLINK — a link means a manager owns it; either declare it managed-symlink or remove the link"
                continue
            fi
            if [ "$cls" = external-config-data ] && [ ! -f "$target" ]; then
                fail "A3${TAB}$entry declared external-config-data but is not a regular file"
                continue
            fi
            A2_OK=$((A2_OK + 1))
            ;;
        *)
            fail "A3${TAB}$entry carries class '$cls' outside the closed set {managed-symlink|external-file|external-config-data}"
            ;;
    esac
done
if [ "${#HE_ENTRY[@]}" -gt 0 ]; then
    pass "A2/A3 $A2_OK/${#HE_ENTRY[@]} declared host entries match their class on disk"
fi

# ── invariant A4/A5: registered packages are declared, and none duplicates ──
LIVE_PKGS=()
if [ -f "$SETTINGS" ]; then
    if ! command -v python3 >/dev/null 2>&1; then
        warn "A4 python3 absent — the registered-package section is NOT checked (never reported clean)"
    else
        INSPECTED=1
        _pkg_out=$(python3 -I - "$SETTINGS" <<'PY' 2>/dev/null
import json,sys
try: d=json.load(open(sys.argv[1]))
except Exception as e: print("PARSE-ERROR:",e); raise SystemExit(3)
pk=d.get("packages")
if not isinstance(pk,list): print("NO-PACKAGES"); raise SystemExit(0)
for p in pk:
    print("PKG\t%s"%p)
PY
        ) || { fail "A4${TAB}$SETTINGS is not readable JSON — the registered surface cannot be inspected"; _pkg_out=""; }
        while IFS=${TAB} read -r tag val; do
            [ -n "${tag:-}" ] || continue
            case "$tag" in
                PKG) LIVE_PKGS+=("$val") ;;
                NO-PACKAGES) warn "A4 $SETTINGS declares no packages array — nothing registered (inventory rows will read stale)" ;;
                PARSE-ERROR:*) fail "A4${TAB}$SETTINGS: $val" ;;
            esac
        done <<<"$_pkg_out"
    fi
else
    info "A4 no Pi settings at $SETTINGS — the package surface does not exist on this host"
fi

PK_SRC=(); PK_CAP=(); PK_ROLE=(); PK_TICKET=()
validate_tsv "$HOST_PKG_FILE" 5
while IFS=${TAB} read -r _s _cap _role _tick _why; do
    case "$_s" in ''|'#'*) continue ;; esac
    PK_SRC+=("$_s"); PK_CAP+=("$_cap"); PK_ROLE+=("$_role"); PK_TICKET+=("$_tick")
done < "$HOST_PKG_FILE"

_pkg_identity() { # _pkg_identity <source> -> a stable identity, so a SPELLING never decides a verdict
    # `pi install` records a path EXACTLY as handed to it, so one package can appear as
    # 'scripts/agent_extensions/pi-msub', '../../Projects/.../pi-msub', or an absolute path.
    # Exact-string matching therefore reddens A4 on a spelling rather than on an identity, and it
    # reddens again after any re-install from a different CWD — on any host, for any extension.
    # §11.4.201(6): a check that fails on how a thing is WRITTEN is a false-positive generator.
    local s=$1
    case "$s" in
        npm:*) printf 'npm:%s' "${s#npm:}" ;;
        *)
            if [ -d "$s" ]; then
                ( cd "$s" 2>/dev/null && pwd -P ) || printf 'base:%s' "$(basename -- "$s")"
            else
                printf 'base:%s' "$(basename -- "$s")"
            fi
            ;;
    esac
}
declared_pkg() { # declared_pkg <source> -> prints the inventory index, or nothing
    local want=$1 i wid
    wid="$(_pkg_identity "$want")"
    for i in "${!PK_SRC[@]}"; do
        [ "$(_pkg_identity "${PK_SRC[$i]}")" = "$wid" ] && { printf '%s' "$i"; return 0; }
    done
    return 1
}
is_live() { # is_live <source> -> 0 when the source is REGISTERED in the live settings
    local want=$1 p wid
    wid="$(_pkg_identity "$want")"
    for p in "${LIVE_PKGS[@]:-}"; do [ "$(_pkg_identity "$p")" = "$wid" ] && return 0; done
    return 1
}

if [ "${#LIVE_PKGS[@]}" -gt 0 ]; then
    UNDECLARED=0
    for p in "${LIVE_PKGS[@]}"; do
        if ! declared_pkg "$p" >/dev/null; then
            UNDECLARED=$((UNDECLARED + 1))
            fail "A4${TAB}undeclared package '$p' is registered in $SETTINGS — add a row to $HOST_PKG_FILE (<source>\\t<capability|-|\\t<external|authoritative|superseded-by:X>\\t<ticket|->\\t<reason>)"
        fi
    done
    [ "$UNDECLARED" -eq 0 ] && pass "A4 all ${#LIVE_PKGS[@]} registered packages are declared"
fi

# A5: no TWO implementations of one capability may be live at once.
if [ "${#LIVE_PKGS[@]}" -gt 0 ]; then
    CAPS_SEEN=()
    for i in "${!PK_CAP[@]}"; do
        cap=${PK_CAP[$i]}
        [ "$cap" = "-" ] && continue
        case " ${CAPS_SEEN[*]:-} " in *" $cap "*) continue ;; esac
        CAPS_SEEN+=("$cap")
        LIVE_FOR=(); AUTH=""; SUPERSEDED_TICKET=""
        for j in "${!PK_SRC[@]}"; do
            [ "${PK_CAP[$j]}" = "$cap" ] || continue
            is_live "${PK_SRC[$j]}" || continue
            LIVE_FOR+=("${PK_SRC[$j]}")
            case "${PK_ROLE[$j]}" in
                authoritative) [ -n "$AUTH" ] && AUTH="$AUTH,${PK_SRC[$j]}" || AUTH=${PK_SRC[$j]} ;;
                superseded-by:*) SUPERSEDED_TICKET=${PK_TICKET[$j]} ;;
            esac
        done
        if [ "${#LIVE_FOR[@]}" -le 1 ]; then
            pass "A5 capability '$cap' has ${#LIVE_FOR[@]} live implementation(s)${AUTH:+ (authoritative: $AUTH)}"
            continue
        fi
        case "$AUTH" in
            *,*) fail "A5${TAB}capability '$cap' has TWO authoritative implementations live: $AUTH — exactly one may be authoritative" ;;
        esac
        if [ -z "$AUTH" ]; then
            fail "A5${TAB}capability '$cap' has ${#LIVE_FOR[@]} live implementations (${LIVE_FOR[*]}) and NO recorded authoritative choice — decide one, declare the rest superseded-by:<source>"
            continue
        fi
        if [ -n "$SUPERSEDED_TICKET" ] && [ "$SUPERSEDED_TICKET" != "-" ]; then
            pend "A5${TAB}capability '$cap': ${LIVE_FOR[*]} are both live; authoritative is '$AUTH', the rest is declared superseded with ticket $SUPERSEDED_TICKET and its removal is OWED by the operator (never read as clean)"
        else
            fail "A5${TAB}capability '$cap': ${LIVE_FOR[*]} are both live and the superseded row carries no removal ticket — the debt is unrecorded"
        fi
    done
fi

# ── invariant A6: every REACHABLE capability cell resolves on this host ─────
check_one() { # check_one <check-spec> -> 0 when it resolves
    local spec=$1 kind rest path dotted want val
    kind=${spec%%:*}; rest=${spec#*:}
    case "$kind" in
        file)
            path=$(expand_home "$rest")
            [ -e "$path" ]
            ;;
        ext)
            [ -e "$EXT_DIR/$rest" ] || [ -L "$EXT_DIR/$rest" ]
            ;;
        pkg)
            # `pkg:npm:x` -> rest starts with npm: which contains a colon; match verbatim
            local i
            for i in "${!LIVE_PKGS[@]}"; do [ "${LIVE_PKGS[$i]}" = "$rest" ] && return 0; done
            return 1
            ;;
        json-key|json-arr)
            path=$(expand_home "${rest%%:*}")
            dotted=${rest#*:}
            if [ "$kind" = json-arr ]; then want=${dotted##*=}; dotted=${dotted%=*}; else want=""; fi
            command -v python3 >/dev/null 2>&1 || return 2
            python3 -I - "$path" "$dotted" "$want" <<'PY' >/dev/null 2>&1
import json,os,sys
path, dotted, want = sys.argv[1], sys.argv[2], sys.argv[3]
try: cur=json.load(open(path))
except Exception: raise SystemExit(2)
for k in dotted.split('.'):
    if isinstance(cur,dict) and k in cur: cur=cur[k]
    else: raise SystemExit(1)
if want:
    if not isinstance(cur,list) or want not in cur: raise SystemExit(1)
raise SystemExit(0)
PY
            ;;
        *) return 2 ;;   # unknown check kind: fail-closed, an unparsed check never passes
    esac
}

CAP_ROWS=0
validate_tsv "$CAP_FILE" 5
while IFS=${TAB} read -r _cap _plat _status _checks _ev; do
    case "$_cap" in ''|'#'*) continue ;; esac
    CAP_ROWS=$((CAP_ROWS + 1))
    INSPECTED=1
    case "$_status" in
        REACHABLE)
            IFS=',' read -r -a _cl <<<"$_checks"
            bad=""
            for c in "${_cl[@]}"; do
                [ -n "$c" ] || continue
                check_one "$c"
                case "$?" in
                    0) ;;
                    2) bad="$bad $c(UNCHECKED)" ;;
                    *) bad="$bad $c(absent)" ;;
                esac
            done
            if [ -n "$bad" ]; then
                fail "A6${TAB}$_cap on $_plat claims REACHABLE but:$bad — the declared mechanism does not resolve (over-claim); fix the mechanism or record the cell honestly as UNREACHABLE/UNKNOWN with its evidence"
            else
                pass "A6 $_cap on $_plat: every declared mechanism resolves (${_checks//,/ + })"
            fi
            ;;
        UNREACHABLE|UNKNOWN)
            gap "$_cap/$_plat ($_status) ${_ev:-no evidence recorded}"
            ;;
        *)
            fail "A6${TAB}$_cap on $_plat carries status '$_status' outside the closed set {REACHABLE|UNREACHABLE|UNKNOWN}"
            ;;
    esac
done < "$CAP_FILE"
[ "$CAP_ROWS" -eq 0 ] && warn "A6 $CAP_FILE declares no capability rows — the matrix is not being checked"

# ── verdict ─────────────────────────────────────────────────────────────────
if [ "$INSPECTED" -eq 0 ]; then
    printf 'BLIND %s no Pi surface under %s (no extensions dir, no registered packages): nothing checked, never a pass\n' "$GATE" "$HOME_DIR"
    printf 'VERDICT:BLIND\n'
    exit 4
fi
if [ "$FAILED" -eq 1 ]; then
    printf 'VERDICT:FAIL (%d invariant violation(s))\n' "${#FAIL_LINES[@]}"
    exit 1
fi
if [ "$PENDING" -eq 1 ]; then
    printf 'VERDICT:PENDING (recorded, tracked debt with an operator action outstanding — never a pass)\n'
    exit 5
fi
printf 'VERDICT:PASS\n'
exit 0
