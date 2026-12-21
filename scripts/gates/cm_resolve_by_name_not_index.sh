#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_resolve_by_name_not_index.sh — CM-RESOLVE-BY-NAME-NOT-INDEX gate
# (§11.4.111).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.111 requires that a target is resolved by its STABLE NAME (serial,
# UUID, stable id) and never by its position in an enumeration. The operative
# failure it names: a tool that cannot address a specific target
# "AUTO-SELECTED a device from the bus" by position and silently wrote to the
# wrong target while every downstream test validated a board that had never
# received the artifact (§11.4.200's own forensic anchor, same shape). An
# enumeration ordinal is not an identity: attaching a second device, or a
# device dropping off the bus, renumbers every later position.
#
# This gate decides ONE decidable slice of that rule: no script may select a
# target by POSITION from a target-enumeration command. The closed pattern set
# is: an enumeration command (`adb devices`, `fastboot devices`,
# `hdc list targets`, `idevice_id -l`) whose output is piped on the SAME line
# into a positional selector (`head -1` / `head -n 1` / `head -n1`,
# `sed -n '2p'` / `sed -n 2p`, `awk … NR==2`, `tail -n +2 | head -1`).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This is a LINE scanner over a closed pattern set, and it says so:
#   * it does not see an ordinal carried across lines or through a variable
#     (`d=$(adb devices | sed -n 2p)` on one line and a later `-s "$d"`), which
#     stays a §11.4.142 review obligation;
#   * it does not see a non-shell implementation (Python/Go device selection);
#   * it flags the SELECTION, not the presence of an enumeration command: the
#     corpus legitimately lists devices in 21 places, and listing them is not
#     the defect — choosing one by its position is.
# A tree with zero hits PASSES and says how many files it scanned, so a clean
# result is never confused with an unread tree.
#
# ── Checks ──────────────────────────────────────────────────────────────────
#   C0 control needle — a scratch tree with one positional selection and three
#      lawful forms (resolve by serial, list-only, `grep`-filtered selection)
#      is scanned first; the detector must flag exactly the positional one,
#      else the gate is BLIND (exit 2, §11.4.201(6)).
#   C1 a non-empty file set was scanned (zero files ⇒ BLIND).
#   C2 no in-scope file selects a target by enumeration position.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_resolve_by_name_not_index.sh [--root DIR] [--quiet]
#     --root DIR  project root to scan (default: this gate's repository root);
#                 tracked files via `git ls-files`, otherwise `find` (the
#                 mutation harness builds scratch trees that are not repos).
#     --quiet     suppress PASS lines
#     -h|--help   print this header
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   Tracked `*.sh` / `*.bash` / `*.py` files under the root. No environment
#   variable affects the verdict.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` lines, one FAIL per offending `file:line`, then a
#   summary.
#
# ── Side-effects / Dependencies ─────────────────────────────────────────────
#   Read-only over the scanned tree; the needle tree lives in a `mktemp -d`
#   removed on exit. Needs bash, python3, git (optional), mktemp. Parses clean
#   under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.111 (stable-name resolution), §11.4.200 (the flash-target forensic
#   anchor this defect class produced), §11.4.119 (single-resource-owner),
#   §11.4.201(6), §1.1 (paired mutation:
#   cm_resolve_by_name_not_index_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_resolve_by_name_not_index.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-RESOLVE-BY-NAME-NOT-INDEX"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,100p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "${GATE}: BLIND -- python3 is required" >&2; exit 2; }

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_resolve_name.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# detector <root> <relpath>...
detector() {
    local root="$1"
    shift
    python3 - "$root" "$@" <<'PY'
import re, sys, os

ENUM = re.compile(r"(?:\badb\s+devices\b|\bfastboot\s+devices\b|\bhdc\s+list\s+targets\b|\bidevice_id\s+-l\b|['\"]adb['\"]\s*,\s*['\"]devices['\"]|['\"]fastboot['\"]\s*,\s*['\"]devices['\"])")
SELECTOR = re.compile(
    r"(?:\bhead\s+-n?\s*1\b"
    r"|\bsed\s+-n\s*'?2p'?"
    r"|\bawk\s+[^|]*NR\s*==\s*2"
    r"|\btail\s+-n\s*\+2\s*\|\s*head\b)"
)

# A python ordinal: a bracket INDEX applied to a call/expression, e.g.
# `...splitlines()[1:2]` or `devices()[0]`. A slice/index applied to a value
# that came from an enumeration command is the same defect: a position, not an
# identity. A pure comprehension filter (`if SERIAL in d`) is NOT an ordinal.
PY_ORDINAL = re.compile(r"\)\s*\[\s*-?\d")


def lines_of(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return list(fh)
    except OSError:
        return []


root = sys.argv[1]
for rel in sys.argv[2:]:
    lines = lines_of(os.path.join(root, rel))
    for n, line in enumerate(lines, 1):
        m = ENUM.search(line)
        if m and SELECTOR.search(line[m.end():]):
            print("\t".join((rel, str(n), line.strip()[:160])))
            continue
        if rel.endswith(".py"):
            # the enumeration and the ordinal may sit on adjacent lines
            window = line if m else (lines[n - 2] if n >= 2 else "")
            if ENUM.search(window) and PY_ORDINAL.search(line):
                print("\t".join((rel, str(n), line.strip()[:160])))
PY
}

list_files() {
    local root="$1"
    if git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        git -C "$root" ls-files '*.sh' '*.bash' '*.py' 2>/dev/null
    else
        ( cd "$root" && find . -type f \( -name '*.sh' -o -name '*.bash' -o -name '*.py' \) -print 2>/dev/null | sed 's|^\./||' )
    fi
}

# ── C0: certify the detector on a synthetic tree ───────────────────────────
NEEDLE="$WORK/needle"
mkdir -p "$NEEDLE"
cat > "$NEEDLE/bad_index.sh" <<'SH'
#!/usr/bin/env bash
serial="$(adb devices | tail -n +2 | head -1 | cut -f1)"
SH
cat > "$NEEDLE/good_name.sh" <<'SH'
#!/usr/bin/env bash
adb devices
serial="$(adb devices | grep -w "$EXPECTED_SERIAL" | cut -f1)"
SH
needle_files=(bad_index.sh good_name.sh)
needle_hits="$(detector "$NEEDLE" "${needle_files[@]}" | cut -f1 | sort -u | tr '\n' ' ')"
case "$(printf '%s' "$needle_hits" | tr -d '[:space:]')" in
    bad_index.sh) pass "C0 control needle: the detector flags the positional selection (bad_index.sh) and accepts the serial/grep-resolved and list-only forms (good_name.sh)" ;;
    '') blind "the detector did not flag a planted positional device selection — a null on the real tree would be blindness, not compliance" ;;
    *)  blind "the detector flagged '${needle_hits}' for a sample whose only offender is bad_index.sh — the instrument is not measuring what this gate claims" ;;
esac

# ── C1: enumerate the scanned set ──────────────────────────────────────────
# The gate and its paired mutation test QUOTE the forbidden pattern as their
# control needle and fixtures: they are carriers that mention the defect, not
# scripts that select a target (§11.4.201(7)(a)). Exactly those two files are
# set aside (matched by path tail, see is_carrier); every other file, including any copy of the pattern elsewhere,
# is still scanned, and C0 still proves the detector sees the pattern.
# A carrier is matched by its path tail scripts/gates/<file>, so the same two files are set aside
# when the constitution is vendored under a consumer root (constitution/scripts/gates/...) or the
# scan lists paths with any other leading directory (review r2 of vehicle/gates-main F7). A file
# that only shares the file name, outside a scripts/gates/ directory, is still scanned (G10).
is_carrier() {
    case "$1" in
        scripts/gates/cm_resolve_by_name_not_index.sh|*/scripts/gates/cm_resolve_by_name_not_index.sh) return 0 ;;
        scripts/gates/cm_resolve_by_name_not_index_mutation_test.sh|*/scripts/gates/cm_resolve_by_name_not_index_mutation_test.sh) return 0 ;;
    esac
    return 1
}
FILES=()
CARRIED=0
while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    if is_carrier "$rel"; then CARRIED=$((CARRIED + 1)); continue; fi
    case "$rel" in *.sh|*.bash|*.py) FILES+=("$rel") ;; esac
done < <(list_files "$ROOT")
[ "${#FILES[@]}" -gt 0 ] || blind "no shell/python file was enumerated under ${ROOT} — zero scanned files is BLIND, never a clean tree"
pass "C1 enumerated ${#FILES[@]} shell/python file(s) under ${ROOT} (${CARRIED} carrier file(s) of this gate set aside)"

# ── C2: scan them ──────────────────────────────────────────────────────────
HITS="$(detector "$ROOT" "${FILES[@]}")"
if [ -z "$HITS" ]; then
    pass "C2 no script selects a target by enumeration position (§11.4.111: targets are resolved by stable name)"
else
    while IFS=$'\t' read -r rel lineno text; do
        [ -n "$rel" ] || continue
        fail "C2 ${rel}:${lineno} selects a target by its position in an enumeration — resolve it by stable name (serial / UUID / id) instead (§11.4.111): ${text}"
    done <<< "$HITS"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — ${#FILES[@]} file(s) scanned, 0 positional target selections"
exit 0
