#!/usr/bin/env bash
# cm_extension_declaration_complete.sh — CM-EXTENSION-DECLARATION-COMPLETE gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   A DECLARATION nobody checks is documentation, not a contract. This gate makes
#   the extension declaration ENFORCEABLE by refusing to report a clean surface
#   while the three sources that decide what a Pi host actually carries disagree:
#
#     (a) DECLARED   — the rows of scripts/agent_extensions/*.tsv
#     (b) INSTALLED  — what is physically present under ~/.pi/agent/npm/node_modules
#     (c) REGISTERED — the `packages` array of ~/.pi/agent/settings.json
#
#   It asserts three directions, and the SECOND is the one a prior audit found
#   missing (§11.4.6 — the direction an existing check does not read is the
#   direction that stays invisible):
#     I1 DECLARED  → INSTALLED   a declared required package that is not installed
#                                is a capability the host believes it has.
#     I2 INSTALLED → DECLARED    a physically installed package with no
#                                declaration row at all. This is how
#                                `lumen-pi-extension` and `@juicesharp/rpiv-todo`
#                                stayed invisible: they were installed, loadable
#                                and recorded nowhere.
#     I3 IN-TREE   → WIRED       an in-tree custom extension source (for example
#                                scripts/agent_extensions/pi-msub/) that the Pi
#                                host loads from nowhere. Shipping a custom
#                                extension without wiring it is §11.4.108
#                                source-present-runtime-absent.
#
#   The declaration schema this reads is the files' own (DATA, §11.4.35):
#     requirement  required | optional | alternate
#                    optional is the declaration's explicit de-escalation of a
#                    package whose installable FORM is still landing, so it is
#                    tolerated absent and its group is not counted missing.
#                    It does NOT excuse an in-tree SOURCE that is already present
#                    and loaded nowhere: there, "still landing" is no longer true
#                    — the source IS the form (see the note above invariant I3).
#     source       `npm:<name>`, or a package directory written repo-relative and
#                    resolved against --root. A path whose directory is not in this
#                    checkout is a SKIP with reason `source-absent`: the declaration
#                    is COMPLETE before the source lands (§11.4.3).
#
#   Why this is NOT a duplicate of the sibling gate (§11.4.227 extend, never
#   restate): CM-AGENT-EXTENSION-SURFACE-COMPLETE
#   (cm_agent_extension_surface_complete.sh) asserts REGISTERED → DECLARED, the
#   extension DIRECTORY classification, and the capability matrix. It never reads
#   node_modules, so a package installed but registered nowhere (rpiv-todo,
#   lumen-pi-extension) is invisible to it. This gate reads the INSTALLED surface
#   and the IN-TREE sources; the two gates are complementary, and neither
#   subsumes the other.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_extension_declaration_complete.sh [OPTIONS]
#     --root DIR              constitution root (default: this script's ../..)
#     --home DIR              home every `~` path resolves under (default $HOME;
#                             a FIXTURE home can never touch the real one)
#     --settings FILE         Pi settings (default <home>/.pi/agent/settings.json)
#     --npm-manifest FILE     Pi npm manifest (default <home>/.pi/agent/npm/package.json)
#     --node-modules DIR      installed tree (default: the manifest's directory +
#                             /node_modules)
#     --extensions-dir DIR    Pi extension directory, the accepted alternate wiring
#                             surface (default <home>/.pi/agent/extensions)
#     --required-file FILE    required-package declaration
#                             (default <root>/scripts/agent_extensions/pi_required_packages.tsv)
#     --packages-file FILE    package inventory declaration
#                             (default <root>/scripts/agent_extensions/host_pi_packages.tsv)
#     --in-tree-dir DIR       directory holding in-tree extension sources
#                             (default <root>/scripts/agent_extensions)
#     --quiet                 suppress PASS/INFO/NEEDLE lines (FAIL/WARN always print)
#     -h|--help               this usage
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The two DATA files (TAB separated, `#` = comment; a consumer overrides them,
#   never the engine — §11.4.35), the live npm install tree, the live settings
#   file, and the in-tree source directories. No hardcoded package name, no
#   hardcoded platform, no guess about an entry (§11.4.6).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One line per finding on stdout, prefix-tagged:
#     PASS <invariant> <detail>     the invariant holds
#     FAIL <invariant> <detail>     the invariant is VIOLATED (exit 1)
#     WARN <invariant> <detail>     present-but-not-clean, does NOT fail the gate
#     INFO ...                      context, never a verdict
#     NEEDLE <reader> <detail>      control-needle proof that a reader can SEE
#                                   (§11.4.273 (7)(b)) — every absence reported
#                                   below is backed by one
#   Then one `VERDICT:<PASS|FAIL|BLIND|SKIP>` line.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  PASS    — DECLARED, INSTALLED and REGISTERED agree in every direction and
#                every in-tree extension source is wired.
#   1  FAIL    — at least one direction is violated (see the FAIL lines).
#   2  BLIND   — a source could not be read, or the control needle did not fire:
#                NOTHING was verified and an un-inspected surface is never
#                reported clean (§11.4.201(4)). A usage error also exits 2.
#   3  SKIP    — this host has no Pi install at all (no settings file and no npm
#                manifest): the binding is LATENT (§11.4.96), and a SKIP is never
#                a pass (§11.4.3).
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   NONE on the host. Read-only over the DATA files and the host paths. It writes
#   one throwaway directory under $TMPDIR for the discovery control needle and
#   removes it on exit (a trap fires on every exit path).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash >= 4.2, coreutils (basename, find, sort), python3 for the two JSON reads
#   (absent ⇒ BLIND, never a silently skipped section). Parses clean under
#   `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   docs/multi_subscription/EXTENSION_OWNERSHIP.md (the ownership mandate this
#   gate enforces) · cm_agent_extension_surface_complete.sh (the REGISTERED →
#   DECLARED direction and the extension-directory classification — complementary,
#   never duplicated) · §11.4.28 (the Constitution is the single authority; a
#   consumer supplies DATA only) · §11.4.108 (a source that is present but absent
#   at runtime is not delivered) · §11.4.201 (a guard asserts the REAL condition:
#   a false refusal is a FAIL-bluff too, which is why a reasoned exemption and an
#   extensions-dir wiring are accepted rather than refused) · §11.4.273 (a zero
#   result without a control needle is a FALSE-NULL) · §11.4.289 (real filesystem
#   state, no stubs) · §11.4.96 (latent binding) · §1.1 (paired mutation test:
#   cm_extension_declaration_complete_mutation_test.sh).
#   Docs: docs/scripts/cm_extension_declaration_complete.md
# Classification: universal (§11.4.17) — consumer-owned DATA per §11.4.35.
set -uo pipefail

GATE="CM-EXTENSION-DECLARATION-COMPLETE"
SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2

DATA_DIR="$ROOT/scripts/agent_extensions"
REQUIRED_FILE="$DATA_DIR/pi_required_packages.tsv"
HOST_PKG_FILE="$DATA_DIR/host_pi_packages.tsv"
IN_TREE_DIR="$DATA_DIR"

HOME_DIR=${HOME:-}
SETTINGS=""
NPM_MANIFEST=""
NODE_MODULES=""
EXT_DIR=""
QUIET=0

usage() { sed -n '2,110p' "$0" | sed 's/^# \{0,1\}//'; }
die_usage() { printf 'cm_extension_declaration_complete: %s\n' "$*" >&2; exit 2; }

while [ $# -gt 0 ]; do
    case "$1" in
        --root)             ROOT=${2:-}; shift 2 ;;
        --home)             HOME_DIR=${2:-}; shift 2 ;;
        --settings)         SETTINGS=${2:-}; shift 2 ;;
        --npm-manifest)     NPM_MANIFEST=${2:-}; shift 2 ;;
        --node-modules)     NODE_MODULES=${2:-}; shift 2 ;;
        --extensions-dir)   EXT_DIR=${2:-}; shift 2 ;;
        --required-file)    REQUIRED_FILE=${2:-}; shift 2 ;;
        --packages-file)    HOST_PKG_FILE=${2:-}; shift 2 ;;
        --in-tree-dir)      IN_TREE_DIR=${2:-}; shift 2 ;;
        --quiet)            QUIET=1; shift ;;
        -h|--help)          usage; exit 0 ;;
        *)                  die_usage "unknown argument: $1" ;;
    esac
done

[ -n "$ROOT" ]      || die_usage "--root is empty"
[ -d "$ROOT" ]      || die_usage "root is not a directory: $ROOT"
[ -n "$HOME_DIR" ]  || die_usage "cannot determine the home directory (\$HOME is empty; pass --home DIR)"
[ -d "$HOME_DIR" ]  || die_usage "home is not a directory: $HOME_DIR"
HOME_DIR=$(cd -- "$HOME_DIR" && pwd -P) || die_usage "cannot resolve home: $HOME_DIR"

[ -n "$SETTINGS" ]     || SETTINGS="$HOME_DIR/.pi/agent/settings.json"
[ -n "$NPM_MANIFEST" ] || NPM_MANIFEST="$HOME_DIR/.pi/agent/npm/package.json"
[ -n "$NODE_MODULES" ] || NODE_MODULES="$(dirname -- "$NPM_MANIFEST")/node_modules"
[ -n "$EXT_DIR" ]      || EXT_DIR="$HOME_DIR/.pi/agent/extensions"

for f in "$REQUIRED_FILE" "$HOST_PKG_FILE"; do
    [ -r "$f" ] || die_usage "declaration file not readable: $f"
done
[ -d "$IN_TREE_DIR" ] || die_usage "in-tree extension directory is not a directory: $IN_TREE_DIR"

# ── results ─────────────────────────────────────────────────────────────────
FAILED=0
TAB=$(printf '\t')
# Every machine-readable line keeps a real TAB: $'\t' inside double quotes does
# NOT expand, and a literal $'\t' in a machine line mis-parses for every consumer.
say()  { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }
pass() { say "PASS $*"; }
info() { say "INFO $*"; }
needle() { say "NEEDLE $*"; }
warn() { printf 'WARN %s\n' "$*"; }
fail() { FAILED=1; printf 'FAIL %s\n' "$*"; }

# blind <reader> <detail> — a source that could not be read. NOTHING was verified
# for it, so the run stops here: an un-inspected surface reported clean is the
# exact bluff this gate exists to prevent (§11.4.201(4)).
blind() {
    printf 'FAIL B%d NEEDLE-OR-SOURCE-BLIND%s%s\n' "$1" "$TAB" "$2"
    printf 'VERDICT:BLIND\n'
    exit 2
}

# ── path helpers ────────────────────────────────────────────────────────────
NEEDLE_TMP=""
cleanup() { [ -n "$NEEDLE_TMP" ] && [ -d "$NEEDLE_TMP" ] && rm -rf -- "$NEEDLE_TMP"; return 0; }
trap cleanup EXIT

# norm_key <value> — the identity used to compare the three sources. The
# declarations and the settings file write `npm:<name>`; the npm manifest writes
# the bare `<name>`. One spelling per concept (§11.4.29 discipline applied to
# identity), so a trailing `/` and the `npm:` routing prefix are stripped and
# nothing else is touched: npm names are compared case-sensitively because they
# ARE case-sensitive, and lowercasing would invent an identity (§11.4.6).
norm_key() {
    local s=$1
    s=${s#"${s%%[![:space:]]*}"}
    s=${s%"${s##*[![:space:]]}"}
    case "$s" in npm:*) s=${s#npm:} ;; esac
    while [ "${s%/}" != "$s" ]; do s=${s%/}; done
    printf '%s' "$s"
}

# phys_present <name> — physically installed: the module directory exists in the
# npm tree. This is the physical read; it never trusts the manifest alone.
phys_present() {
    [ -n "$1" ] || return 1
    [ -d "$NODE_MODULES/$1" ]
}

# ── declaration readers ─────────────────────────────────────────────────────
# Two files, two schemas, one identity space:
#   pi_required_packages.tsv : source  requirement  satisfies  defect_ref  reason
#   host_pi_packages.tsv     : source  capability   role       ticket      reason
# A row whose field count is wrong would silently drop a real entry from the
# declaration, so a malformed declaration is fail-closed (exit 2), never a
# skipped row (§11.4.201).
validate_tsv() {
    local file=$1 n=$2 line nf lineno=0
    while IFS= read -r line || [ -n "$line" ]; do
        lineno=$((lineno + 1))
        case "$line" in ''|'#'*) continue ;; esac
        nf=$(printf '%s\n' "$line" | awk -F'\t' '{print NF}')
        if [ "$nf" -ne "$n" ]; then
            printf 'FAIL B0 DECLARATION-MALFORMED%s%s:%s has %s fields, expected %s\n' \
                "$TAB" "$file" "$lineno" "$nf" "$n"
            printf 'VERDICT:BLIND\n'
            exit 2
        fi
    done < "$file"
}

validate_tsv "$REQUIRED_FILE" 5
validate_tsv "$HOST_PKG_FILE" 5

D_KEY=(); D_CLASS=(); D_GROUP=(); D_REASON=(); D_ORIGIN=(); D_RAW=(); D_PATH=()
# D_CLASS is the CLOSED set {required|optional|alternate|external|superseded}:
#   required   — the host MUST carry it
#   optional   — declared, and installed when the installable form exists; an
#                UNSATISFIED optional group is NOT counted missing, because the
#                class exists for a package that must ship with the Constitution
#                while its installable form is still landing. Counting it
#                required before that would be a §11.4.201(1) FALSE REFUSAL.
#   alternate  — never independently required; counts as a satisfier of D_GROUP
#   external   — consumer/operator-owned: absence is excused, but ONLY by a
#                non-empty reason on the row (an unearned exemption FAILs, I5)
#   superseded — a recorded, tracked replacement in flight (removal_ticket)
# D_PATH records the SOURCE SHAPE, orthogonally to the class: an entry written
# `npm:<name>` names an npm package, and anything else is a package DIRECTORY
# written repo-relative and resolved against $ROOT (§11.4.35 — the declaration
# never carries one host's absolute path). A path whose directory is not in this
# checkout is a SKIP with reason `source-absent`: the declaration is COMPLETE
# before the source lands (§11.4.3), never a missing-package failure.
while IFS=${TAB} read -r _src _req _grp _ref _why; do
    case "$_src" in ''|'#'*) continue ;; esac
    _k=$(norm_key "$_src")
    case "$_req" in
        required|optional|alternate) _c=$_req ;;
        *) printf 'FAIL I4 UNKNOWN-CLASS%s%s declares requirement "%s" outside {required|optional|alternate}\n' \
               "$TAB" "$REQUIRED_FILE" "$_req"; FAILED=1; _c=required ;;
    esac
    _p=1; case "$_src" in npm:*) _p=0 ;; esac
    D_KEY+=("$_k"); D_CLASS+=("$_c"); D_GROUP+=("$_grp"); D_REASON+=("$_why")
    D_ORIGIN+=("$REQUIRED_FILE"); D_RAW+=("$_src"); D_PATH+=("$_p")
done < "$REQUIRED_FILE"

while IFS=${TAB} read -r _src _cap _role _tick _why; do
    case "$_src" in ''|'#'*) continue ;; esac
    _k=$(norm_key "$_src")
    case "$_role" in
        authoritative)          _c=required ;;
        external)               _c=external ;;
        superseded-by:*)        _c=superseded ;;
        *)
            printf 'FAIL I4 UNKNOWN-CLASS%s%s declares role "%s" outside {authoritative|external|superseded-by:<pkg>}\n' \
                "$TAB" "$HOST_PKG_FILE" "$_role"
            FAILED=1
            _c=required
            ;;
    esac
    _p=1; case "$_src" in npm:*) _p=0 ;; esac
    D_KEY+=("$_k"); D_CLASS+=("$_c"); D_GROUP+=("$_cap"); D_REASON+=("$_why")
    D_ORIGIN+=("$HOST_PKG_FILE"); D_RAW+=("$_src"); D_PATH+=("$_p")
done < "$HOST_PKG_FILE"

if [ "${#D_KEY[@]}" -eq 0 ]; then
    fail "I4 DECLARATION-EMPTY${TAB}neither $REQUIRED_FILE nor $HOST_PKG_FILE carries a package row — a declaration of nothing cannot be checked against anything"
fi

# declared_index <key> — the index of the declaration row for a package key, or
# nothing. The SAME function answers the control needle and every query, so the
# needle certifies the reader the gate actually uses (§11.4.273 (7)(b)).
declared_index() {
    local want=$1 i
    for i in "${!D_KEY[@]}"; do
        [ "${D_KEY[$i]}" = "$want" ] && { printf '%s' "$i"; return 0; }
    done
    # a path-shaped source is matched by its basename as well, so a package
    # installed from a filesystem path is still recognisably declared.
    for i in "${!D_PATH[@]}"; do
        [ "${D_PATH[$i]}" = 1 ] || continue
        [ "$(basename -- "${D_KEY[$i]}")" = "$(basename -- "$want")" ] && { printf '%s' "$i"; return 0; }
    done
    return 1
}

# ── the unique declared keys, in declaration order ──────────────────────────
# A package may be declared in BOTH files (the requirement set and the inventory).
# It is then ONE obligation, judged once: judging it per row reported the same
# drift twice and, worse, let one row's class override the other's silently.
U_KEYS=()
for _i in "${!D_KEY[@]}"; do
    _dup=0
    for _u in "${U_KEYS[@]:-}"; do [ "$_u" = "${D_KEY[$_i]}" ] && { _dup=1; break; }; done
    [ "$_dup" -eq 0 ] && U_KEYS+=("${D_KEY[$_i]}")
done

# eff_of <key> — the EFFECTIVE obligation of a key declared by one or more rows.
# Sets EFF_CLASS, EFF_REASON, EFF_GROUP, EFF_RAW, EFF_PATH.
# Precedence is obligation-carrying and deliberate: `optional` WINS over anything
# else, because it is the declaration's explicit de-escalation of a package whose
# installable form is still landing — letting another row's `authoritative`
# override it would re-create the false refusal the class exists to prevent.
# Among the rest, the strongest obligation wins (required > external > superseded
# > alternate).
eff_of() {
    local key=$1 i has_opt=0 has_req=0 has_ext=0 has_sup=0 has_alt=0
    EFF_CLASS=""; EFF_REASON=""; EFF_GROUP=""; EFF_RAW=""; EFF_PATH=0
    for i in "${!D_KEY[@]}"; do
        [ "${D_KEY[$i]}" = "$key" ] || continue
        [ "${D_PATH[$i]}" -eq 1 ] && { EFF_PATH=1; EFF_RAW=${D_RAW[$i]}; }
        [ -n "$EFF_GROUP" ] || EFF_GROUP=${D_GROUP[$i]}
        [ -n "$EFF_RAW" ] || EFF_RAW=${D_RAW[$i]}
        case "${D_CLASS[$i]}" in
            optional)   has_opt=1; [ -n "$EFF_REASON" ] || EFF_REASON=${D_REASON[$i]} ;;
            required)   has_req=1 ;;
            external)   has_ext=1; [ -n "$EFF_REASON" ] || EFF_REASON=${D_REASON[$i]} ;;
            superseded) has_sup=1; [ -n "$EFF_REASON" ] || EFF_REASON=${D_REASON[$i]} ;;
            alternate)  has_alt=1 ;;
        esac
    done
    if   [ "$has_opt" -eq 1 ]; then EFF_CLASS=optional
    elif [ "$has_req" -eq 1 ]; then EFF_CLASS=required
    elif [ "$has_ext" -eq 1 ]; then EFF_CLASS=external
    elif [ "$has_sup" -eq 1 ]; then EFF_CLASS=superseded
    elif [ "$has_alt" -eq 1 ]; then EFF_CLASS=alternate
    fi
    [ "$EFF_GROUP" = "-" ] && EFF_GROUP=""
    return 0
}

# ── control needles, run BEFORE any absence is reported ─────────────────────
# An instrument that cannot see a value known to be present will report every
# other value as absent and look exactly like a clean surface (§11.4.273 (7)(b)).
NEEDLE_READERS=0

# (1) declared reader — a key read out of the declaration must be found again by
# the query path, and a fabricated key must NOT be found (over-broad matching).
if [ "${#D_KEY[@]}" -gt 0 ]; then
    _needle_key=${D_KEY[0]}
    if ! declared_index "$_needle_key" >/dev/null; then
        blind 1 "the declared reader cannot find '$_needle_key', a key it just read — every absence below would be a FALSE-NULL"
    fi
    _needle_absent="__cm-needle-absent-$$-not-a-package"
    if declared_index "$_needle_absent" >/dev/null; then
        blind 1 "the declared reader matches the fabricated key '$_needle_absent' — over-broad matching, so a declaration lookup proves nothing"
    fi
    needle "declared-reader sees '$_needle_key' and refuses '$_needle_absent'"
    NEEDLE_READERS=$((NEEDLE_READERS + 1))
fi

# (2) discovery reader — the in-tree predicate is exercised on a directory this
# run creates, so a zero-extension result can never be a blind zero.
dir_is_extension_source() {
    local p=$1 b
    b=$(basename -- "$p")
    [ -f "$p/package.json" ] && return 0
    [ -f "$p/index.ts" ] && return 0
    [ -f "$p/extension.ts" ] && return 0
    [ -f "$p/$b.ts" ] && return 0
    return 1
}
NEEDLE_TMP=$(mktemp -d 2>/dev/null) || blind 2 "cannot create the throwaway directory the discovery needle needs (mktemp -d failed)"
mkdir -p -- "$NEEDLE_TMP/needle-pos" "$NEEDLE_TMP/needle-neg" || blind 2 "cannot populate the discovery-needle fixture"
: > "$NEEDLE_TMP/needle-pos/package.json" || blind 2 "cannot write the discovery-needle positive fixture"
if ! dir_is_extension_source "$NEEDLE_TMP/needle-pos"; then
    blind 2 "the discovery predicate does not recognise a directory carrying package.json — a zero-extension result would be a FALSE-NULL"
fi
if dir_is_extension_source "$NEEDLE_TMP/needle-neg"; then
    blind 2 "the discovery predicate recognises a directory carrying no extension marker — over-broad discovery"
fi
needle "discovery-reader sees a marked source and refuses an unmarked directory"
NEEDLE_READERS=$((NEEDLE_READERS + 1))
cleanup; NEEDLE_TMP=""

# ── source availability ─────────────────────────────────────────────────────
HAS_SETTINGS=0; [ -f "$SETTINGS" ] && HAS_SETTINGS=1
HAS_NPM=0;      [ -f "$NPM_MANIFEST" ] && HAS_NPM=1

if [ "$HAS_SETTINGS" -eq 0 ] && [ "$HAS_NPM" -eq 0 ]; then
    # No Pi install on this host at all: the binding is LATENT (§11.4.96). Said
    # plainly, and it is NEVER a pass (§11.4.3).
    info "no Pi install under $HOME_DIR (no settings file, no npm manifest) — the extension declaration binds nothing here"
    printf 'VERDICT:SKIP\n'
    exit 3
fi
if [ ! -d "$NODE_MODULES" ]; then
    # A settings file with no npm install tree: packages may come from another
    # installer (a global npm tree), so installation is NOT determinable with
    # this instrument. Blind, never a false refusal (§11.4.201(1)).
    blind 2 "no Pi npm install tree at $NODE_MODULES — installation cannot be verified on this host"
fi
command -v python3 >/dev/null 2>&1 \
    || blind 2 "python3 is absent, so $NPM_MANIFEST and $SETTINGS cannot be read — no section was verified"
if [ "$HAS_NPM" -eq 0 ]; then
    blind 2 "no npm manifest at $NPM_MANIFEST while $NODE_MODULES exists — the direct-dependency set cannot be enumerated"
fi

# ── INSTALLED (source b) ────────────────────────────────────────────────────
DEP_NAMES=()
_dep_out=$(python3 -I - "$NPM_MANIFEST" <<'PY' 2>&1
import json,sys
try:
    d=json.load(open(sys.argv[1]))
except Exception as e:
    print("PARSE-ERROR\t%s"%e); raise SystemExit(3)
deps=d.get("dependencies")
if not isinstance(deps,dict):
    print("NO-DEPS"); raise SystemExit(0)
for k in deps: print("DEP\t%s"%k)
PY
) || blind 2 "$NPM_MANIFEST is not readable JSON — the installed surface cannot be enumerated"
while IFS=${TAB} read -r _tag _val; do
    [ -n "${_tag:-}" ] || continue
    case "$_tag" in
        DEP) DEP_NAMES+=("$_val") ;;
        NO-DEPS) info "I0 $NPM_MANIFEST declares no dependencies — nothing is installed through the Pi npm tree" ;;
        PARSE-ERROR) blind 2 "$NPM_MANIFEST: $_val" ;;
    esac
done <<<"$_dep_out"

# ── REGISTERED (source c) ───────────────────────────────────────────────────
REG_ENTRIES=()
if [ "$HAS_SETTINGS" -eq 1 ]; then
    _reg_out=$(python3 -I - "$SETTINGS" <<'PY' 2>&1
import json,sys
try:
    d=json.load(open(sys.argv[1]))
except Exception as e:
    print("PARSE-ERROR\t%s"%e); raise SystemExit(3)
pk=d.get("packages")
if not isinstance(pk,list):
    print("NO-PACKAGES"); raise SystemExit(0)
for p in pk: print("PKG\t%s"%p)
PY
    ) || blind 2 "$SETTINGS is not readable JSON — the registered surface cannot be enumerated"
    while IFS=${TAB} read -r _tag _val; do
        [ -n "${_tag:-}" ] || continue
        case "$_tag" in
            PKG) REG_ENTRIES+=("$_val") ;;
            NO-PACKAGES) info "I0 $SETTINGS declares no packages array — nothing is registered" ;;
            PARSE-ERROR) blind 2 "$SETTINGS: $_val" ;;
        esac
    done <<<"$_reg_out"
else
    info "I0 no Pi settings at $SETTINGS — the registered surface does not exist on this host"
fi

# registered_has <entry> — exact membership, the SAME reader the wiring check uses.
registered_has() {
    local want=$1 e
    for e in "${REG_ENTRIES[@]:-}"; do
        [ -n "$e" ] && [ "$e" = "$want" ] && return 0
    done
    return 1
}

# ── control needle (3): the registered reader ───────────────────────────────
if [ "${#REG_ENTRIES[@]}" -gt 0 ]; then
    _needle_reg=${REG_ENTRIES[0]}
    registered_has "$_needle_reg" \
        || blind 1 "the registered reader cannot find '$_needle_reg', an entry it just read — every absence below would be a FALSE-NULL"
    registered_has "__cm-needle-absent-$$-not-a-package" \
        && blind 1 "the registered reader matches a fabricated entry — over-broad matching"
    needle "registered-reader sees '$_needle_reg' and refuses a fabricated entry"
    NEEDLE_READERS=$((NEEDLE_READERS + 1))
fi

# ── control needle (4): the installed reader ────────────────────────────────
# A known-present package must read as present through the SAME function that
# reports absence. With no known-present package at all there is no needle, so an
# absence cannot be distinguished from a blind instrument: BLIND, never a PASS.
NEEDLE_INSTALLED=""
for _d in "${DEP_NAMES[@]:-}"; do
    [ -n "$_d" ] || continue
    if phys_present "$_d"; then NEEDLE_INSTALLED=$_d; break; fi
done
if [ -z "$NEEDLE_INSTALLED" ]; then
    for _e in "${REG_ENTRIES[@]:-}"; do
        _k=$(norm_key "$_e")
        case "$_k" in ''|/*|./*|../*) continue ;; esac
        if phys_present "$_k"; then NEEDLE_INSTALLED=$_k; break; fi
    done
fi
if [ -z "$NEEDLE_INSTALLED" ]; then
    blind 1 "no physically installed package is known to be present, so the installed reader cannot be needle-proved — an empty node_modules and a blind reader return the identical zero"
fi
phys_present "$NEEDLE_INSTALLED" \
    || blind 1 "the installed reader cannot see '$NEEDLE_INSTALLED' in $NODE_MODULES — every absence below would be a FALSE-NULL"
phys_present "__cm-needle-absent-$$-not-a-package" \
    && blind 1 "the installed reader reports a fabricated package as installed — over-broad matching"
needle "installed-reader sees '$NEEDLE_INSTALLED' in $NODE_MODULES and refuses a fabricated name"
NEEDLE_READERS=$((NEEDLE_READERS + 1))

pass "B1 $NEEDLE_READERS readers are needle-proven before any absence is reported"

# ── I1: DECLARED → INSTALLED ────────────────────────────────────────────────
# One obligation per declared key. A required package that is not installed is a
# capability the host believes it has; an `alternate` counts only as a satisfier
# of its group; an `optional` is declared-and-tolerated while its installable form
# lands; an `external`/`superseded` absence needs a reason to be excused.
GROUP_SEEN=(); GROUP_SAT=(); GROUP_COUNTED=(); I1_N=0; I1_OK=0
DECLARED_IN_TREE=(); ABSENT_IN_TREE=()
for key in "${U_KEYS[@]:-}"; do
    [ -n "$key" ] || continue
    eff_of "$key"
    cls=$EFF_CLASS; why=$EFF_REASON; grp=$EFF_GROUP
    I1_N=$((I1_N + 1))
    present=0
    if [ "$EFF_PATH" -eq 1 ]; then
        # a repo-relative source directory: presence is the directory itself
        [ -n "$EFF_RAW" ] && [ -d "$ROOT/${EFF_RAW%/}" ] && present=1
    else
        phys_present "$key" && present=1
    fi
    # a group is satisfied by ANY present member (the duplicate rule, §11.4.228);
    # only a group with at least one NON-optional, NON-source-absent member is
    # COUNTED, so neither an optional-only group nor a group whose only member is
    # a declared source that has not landed yet ever fails (the declaration is
    # COMPLETE before the source lands — §11.4.3).
    absent_source=0
    [ "$EFF_PATH" -eq 1 ] && [ "$present" -eq 0 ] && absent_source=1
    if [ -n "$grp" ]; then
        gj=-1
        for j in "${!GROUP_SEEN[@]}"; do
            [ "${GROUP_SEEN[$j]}" = "$grp" ] && { gj=$j; break; }
        done
        if [ "$gj" -lt 0 ]; then
            GROUP_SEEN+=("$grp"); GROUP_SAT+=(0); GROUP_COUNTED+=(0)
            gj=$(( ${#GROUP_SEEN[@]} - 1 ))
        fi
        [ "$present" -eq 1 ] && GROUP_SAT[$gj]=1
        [ "$cls" != optional ] && [ "$absent_source" -eq 0 ] && GROUP_COUNTED[$gj]=1
    fi
    if [ "$present" -eq 1 ]; then
        I1_OK=$((I1_OK + 1))
        [ "$EFF_PATH" -eq 1 ] && DECLARED_IN_TREE+=("$key")
        continue
    fi
    case "$cls" in
        required)
            if [ "$EFF_PATH" -eq 1 ]; then
                # Declared required, source not in this checkout: SKIP(source-absent),
                # a §11.4.3 honest skip — the declaration is COMPLETE before the
                # source lands, and failing here would block the declaration itself.
                info "I1 '$key' is declared required but its source directory $ROOT/${EFF_RAW%/} is not present in this checkout — SKIP(source-absent), recorded and not counted missing"
                ABSENT_IN_TREE+=("$key")
                I1_OK=$((I1_OK + 1))
            else
                fail "I1 DECLARED-NOT-INSTALLED${TAB}'$key' is declared required but is not installed under $NODE_MODULES — the capability the declaration promises is absent (remediation: pi install ${EFF_RAW})"
            fi
            ;;
        optional)
            if [ "$EFF_PATH" -eq 1 ]; then
                info "I1 '$key' is declared optional and its source directory $ROOT/${EFF_RAW%/} is not present in this checkout — SKIP(source-absent), not counted missing"
                ABSENT_IN_TREE+=("$key")
            else
                info "I1 '$key' is declared optional and is not installed — declared and tolerated while its installable form lands (not counted missing)"
            fi
            I1_OK=$((I1_OK + 1))
            ;;
        external|superseded)
            if [ -z "$why" ]; then
                # An exemption must be EARNED: a consumer-owned or replacement row
                # with no reason is an unexplained absence, not an excused one.
                fail "I5 UNEARNED-EXEMPTION${TAB}'$key' is declared ${cls} and is absent, but the row carries no reason — an exemption without a reason is not an exemption"
            else
                info "I1 '$key' is declared ${cls} and is absent — excused by its declared reason (${cls})"
                I1_OK=$((I1_OK + 1))
            fi
            ;;
        alternate)
            info "I1 '$key' is declared alternate and is absent — permitted, its group '${grp:-<none>}' decides"
            I1_OK=$((I1_OK + 1))
            ;;
    esac
done
for j in "${!GROUP_SEEN[@]}"; do
    [ "${GROUP_COUNTED[$j]}" -eq 1 ] || continue
    [ "${GROUP_SAT[$j]}" -eq 1 ] || \
        fail "I1 GROUP-UNSATISFIED${TAB}no installed package satisfies the declared group '${GROUP_SEEN[$j]}' — the group carries a non-optional member, so at least one member must be present"
done
[ "$I1_N" -gt 0 ] && pass "I1 $I1_OK/$I1_N declared entries resolve to the installed surface (or are excused with a reason, or are SKIP(source-absent))"

# ── I2: INSTALLED → DECLARED ────────────────────────────────────────────────
# The direction the prior audit found missing: a package that is physically
# installed and recorded in NO declaration row is invisible to every reader that
# starts from the declaration. This is how `lumen-pi-extension` and
# `@juicesharp/rpiv-todo` stayed invisible.
INSTALLED_KEYS=(); INSTALLED_VIA=()
for _d in "${DEP_NAMES[@]:-}"; do
    [ -n "$_d" ] || continue
    phys_present "$_d" || { warn "I2 '$_d' is a declared npm dependency but is not present under $NODE_MODULES — the install is incomplete (declared to npm, absent on disk)"; continue; }
    INSTALLED_KEYS+=("$_d"); INSTALLED_VIA+=("npm-manifest")
done
for _e in "${REG_ENTRIES[@]:-}"; do
    [ -n "$_e" ] || continue
    _k=$(norm_key "$_e")
    case "$_k" in ''|/*|./*|../*) continue ;; esac
    _dup=0
    for _x in "${INSTALLED_KEYS[@]:-}"; do [ "$_x" = "$_k" ] && { _dup=1; break; }; done
    [ "$_dup" -eq 1 ] && continue
    if phys_present "$_k"; then
        INSTALLED_KEYS+=("$_k"); INSTALLED_VIA+=("settings-package")
    else
        warn "I2 '$_k' is registered in $SETTINGS but is not physically installed — Pi cannot load it, and the registered inventory is stale (remediation: pi install $_e)"
    fi
done

I2_N=${#INSTALLED_KEYS[@]}; I2_OK=0
if [ "$I2_N" -eq 0 ]; then
    warn "I2 no physically installed package was enumerated — the installed direction is vacuous on this host"
else
    for i in "${!INSTALLED_KEYS[@]}"; do
        key=${INSTALLED_KEYS[$i]}
        if declared_index "$key" >/dev/null; then
            I2_OK=$((I2_OK + 1))
        else
            fail "I2 INSTALLED-NOT-DECLARED${TAB}'$key' is physically installed (via ${INSTALLED_VIA[$i]}) but has NO declaration row — add a row to $HOST_PKG_FILE (<source>${TAB}<capability|->${TAB}<authoritative|external|superseded-by:<pkg>>${TAB}<ticket|->${TAB}<reason>)"
        fi
    done
    pass "I2 $I2_OK/$I2_N physically installed packages are declared"
fi

# ── I3: IN-TREE SOURCE → WIRED ──────────────────────────────────────────────
# A custom extension whose SOURCE ships in the Constitution but which the Pi host
# loads from nowhere is §11.4.108 source-present-runtime-absent: delivered on
# paper, absent in use. Two wiring forms are accepted, because both genuinely
# load an extension — a `packages` entry in settings.json (the declared contract)
# and an entry in the Pi extensions directory (this project's own managed-symlink
# practice, host_pi_extensions.tsv). Refusing the second form would be a FALSE
# REFUSAL (§11.4.201(1)); the WARN below keeps the declared contract visible.
in_tree_wired() {
    local name=$1 e k
    for e in "${REG_ENTRIES[@]:-}"; do
        [ -n "$e" ] || continue
        k=$(norm_key "$e")
        [ "$k" = "$name" ] && { printf 'settings-package:%s' "$e"; return 0; }
        case "/$k/" in */"$name"/*) printf 'settings-package:%s' "$e"; return 0 ;; esac
    done
    if [ -e "$EXT_DIR/$name" ] || [ -L "$EXT_DIR/$name" ]; then
        printf 'extensions-dir:%s' "$EXT_DIR/$name"; return 0
    fi
    return 1
}

IN_TREE_NAMES=(); IN_TREE_RAW=(); IN_TREE_KIND=()
add_it() {   # add_it <name> <raw path> <kind:discovered|declared>
    local n=$1 r=$2 k=$3 x dup=0
    for x in "${IN_TREE_NAMES[@]:-}"; do [ "$x" = "$n" ] && { dup=1; break; }; done
    [ "$dup" -eq 1 ] && return 0
    IN_TREE_NAMES+=("$n"); IN_TREE_RAW+=("$r"); IN_TREE_KIND+=("$k")
}
# (i) DISCOVERED sources: a directory under the in-tree root that carries an
# extension marker. Verified as an instrument by the discovery control needle.
if [ -d "$IN_TREE_DIR" ]; then
    while IFS= read -r _d; do
        [ -n "$_d" ] || continue
        case "$_d" in .*|__pycache__|node_modules) continue ;; esac
        dir_is_extension_source "$IN_TREE_DIR/$_d" && add_it "$_d" "$IN_TREE_DIR/$_d" discovered
    done < <(find "$IN_TREE_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort)
fi
# (ii) DECLARED sources present in this checkout (collected by I1): a path
# declaration is itself a statement that the host must load that directory, so it
# is wired-or-FAIL even before anyone runs a discovery scan over it.
for _p in "${DECLARED_IN_TREE[@]:-}"; do
    [ -n "$_p" ] || continue
    add_it "$(basename -- "$_p")" "$ROOT/${_p%/}" declared
done
# WHY THE WIRING VERDICT DOES NOT HONOUR THE `optional` CLASS (and must not):
# the class is documented as covering a package whose INSTALLABLE FORM is still
# landing, which is why an unsatisfied optional GROUP is not counted missing in I1.
# It says nothing about a custom extension SOURCE that is already in the tree: once
# the source exists, "the installable form is still landing" is no longer true —
# the source IS the form — so an unwired present source is the §11.4.108
# source-present-runtime-absent state the ownership mandate forbids. Downgrading it
# to a warning is exactly the drift-as-discovery the operator ruled out.
if [ "${#IN_TREE_NAMES[@]}" -eq 0 ]; then
    # A real state, proved by the discovery needle above, and NOT a pass: no
    # in-tree extension source exists in this checkout, so nothing is owed at this
    # moment (the binding activates the instant a source directory lands).
    info "I3 no in-tree extension source under $IN_TREE_DIR — nothing to wire (discovery needle-proven)"
else
    I3_OK=0
    for i in "${!IN_TREE_NAMES[@]}"; do
        name=${IN_TREE_NAMES[$i]}; src=${IN_TREE_RAW[$i]}; kind=${IN_TREE_KIND[$i]}
        declared_here=0
        # "declared" means ANY declaration row claims this source — an npm row or a
        # path row, matched by exact key or by basename (declared_index). A source
        # that no row claims is only warned about: no declaration, no obligation yet.
        declared_index "$name" >/dev/null && declared_here=1
        if how=$(in_tree_wired "$name"); then
            I3_OK=$((I3_OK + 1))
            case "$how" in
                settings-package:*)
                    pass "I3 $kind extension source '$name' is wired as a Pi package (${how#settings-package:})"
                    ;;
                extensions-dir:*)
                    warn "I3 $kind extension source '$name' is loaded from the extensions directory (${how#extensions-dir:}) but has no \`packages\` entry in $SETTINGS — the directory wiring is accepted as a genuine load path, not as the declared contract"
                    ;;
            esac
        elif [ "$declared_here" -eq 1 ]; then
            fail "I3 IN-TREE-EXTENSION-NOT-WIRED${TAB}'$name' is declared as a package source and its directory $src exists, but the Pi host loads it from nowhere — it is wired neither as a \`packages\` entry in $SETTINGS nor as an entry in $EXT_DIR (remediation: pi install $src)"
        else
            # An UNDECLARED source directory: no row claims it, so no obligation to
            # wire it yet — reported loudly, never silently (the inventory gate
            # owns the unexplained-entry direction; this one does not double-FAIL it).
            warn "I3 undeclared $kind extension source '$name' at $src is wired nowhere and claimed by no declaration row — declare it (pi_required_packages.tsv or host_pi_packages.tsv) or it ships unaccounted for"
        fi
    done
    [ "$I3_OK" -gt 0 ] && pass "I3 $I3_OK/${#IN_TREE_NAMES[@]} declared-or-discovered extension sources are wired"
fi

# ── verdict ─────────────────────────────────────────────────────────────────
if [ "$FAILED" -ne 0 ]; then
    printf 'VERDICT:FAIL\n'
    exit 1
fi
printf 'VERDICT:PASS\n'
exit 0
