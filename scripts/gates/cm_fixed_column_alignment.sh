#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_fixed_column_alignment.sh — CM-FIXED-COLUMN-ALIGNMENT gate (§11.4.19).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.19 requires the CLOSED tracker to mirror the OPEN tracker along the same
# lifecycle axes, and names five invariants for this gate:
#
#   "(1) every `### ` / `#### ` heading in `Fixed.md` carries `**Status:**` ...
#    and `**Type:**` within 8 non-blank lines of the heading; (2) the companion
#    summary carries the column structure `# | Level | Status | Type | ...`
#    matching the open summary exactly; (3) both formats (`.md`, `.html`,
#    `.pdf`) stay in sync via the same single-shot wrapper; (4) a generator
#    script is present; (5) the sync wrapper invokes it."
#
# Checks:
#   C0 control needle — synthetic closed tracker + summary fixtures: one item
#      missing `**Status:**`, one missing `**Type:**`, and a summary header
#      without the `Type` column. If the checker does not see ALL THREE, the
#      gate is BLIND (exit 2): a clean reading would then prove nothing
#      (§11.4.201(6)-(7)).
#   C1 closed tracker absent ⇒ SKIP 3 (absent subject, never PASS).
#   C2 every item heading carries `**Status:**` within the window, and the value
#      is a §11.4.33 terminal value.
#   C3 every item heading carries `**Type:**` within the window, and the value
#      is a member of the §11.4.16 closed set.
#   C4 the summary's table header carries every declared column.
#   C5 every declared export format exists for the tracker AND the summary, and
#      is at least as new as its Markdown (§11.4.60 mtime parity).
#   C6 a generator script exists AND the sync wrapper names the summary and
#      invokes a generator (§11.4.19(4)(5)).
#
# ── Out-of-the-box (no project literals) ────────────────────────────────────
#   CM_FCA_ROOT        project root (default: git top-level of $PWD, else the
#                      tree above this script)
#   CM_FCA_FIXED       closed tracker          (default docs/Fixed.md)
#   CM_FCA_SUMMARY     companion summary       (default docs/Fixed_Summary.md)
#   CM_FCA_STATUS_SET  terminal Status values, `|`-separated
#   CM_FCA_TYPE_SET    Type values, `|`-separated
#   CM_FCA_COLUMNS     summary columns that MUST be present (default "Status Type")
#   CM_FCA_FORMATS     export formats        (default "html pdf")
#   CM_FCA_GENERATOR   comma-separated candidates, first existing wins
#                      (default scripts/testing/generate_summaries.sh,
#                       scripts/testing/generate_fixed_summary.sh,
#                       scripts/testing/generate_summaries.py)
#   CM_FCA_SYNC_WRAPPER sync wrapper (default scripts/testing/sync_issues_docs.sh)
#   CM_FCA_WINDOW      non-blank lines after a heading (default 8)
#   CM_FCA_REQUIRE_WIRING  1 = C6 binds (default 1); 0 = C6 reported as a gap
#   CM_FCA_REQUIRE_EXPORTS 1 = C5 binds (default 1); 0 = C5 reported as a gap
# A consumer that names its files differently overrides the paths; nothing in
# this gate knows any project's name.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# Proves SHAPE (columns, presence, freshness) and WIRING (a generator exists and
# a wrapper invokes one). It does not prove the summary's ROWS equal the
# tracker's items (§11.4.53 parity gates own that), nor that a rendered PDF is
# legible (§11.4.168 owns that).
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_fixed_column_alignment.sh [--root DIR] [--fixed RELPATH]
#                                [--summary RELPATH] [--window N] [--quiet]
#     -h|--help  print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The tracker, the summary, their exports, the generator and the wrapper; the
#   environment variables above.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, one line per violation, a summary line.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only; the needle fixtures live in a `mktemp -d` removed on exit.
#   bash, python3, grep, stat, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.19 (anchor), §11.4.33 / §11.4.16 (closed Status + Type sets),
#   §11.4.53 / §11.4.12 / §11.4.60 (parity + export sync),
#   §11.4.201(1)/(6)/(7), §1.1 (paired mutation:
#   cm_fixed_column_alignment_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_fixed_column_alignment.md), §11.4.177 (paths are DATA).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no closed tracker) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-FIXED-COLUMN-ALIGNMENT"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ a temp path for
# the root); anything else is IGNORED and the real default used (fail closed). The root/tracker pair decides WHAT is scanned,
# the two vocabularies + required columns decide what counts as a violation, and REQUIRE_WIRING/REQUIRE_EXPORTS can only
# LOOSEN the check — a stray variable could otherwise turn a rejecting gate into a passing one.
_ge_lib="$HERE/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

cm_gate_env_set ROOT CM_FCA_ROOT "" path
# the tracker/summary/wrapper names are ROOT-RELATIVE ($ROOT/$FIXED): guarded as values, never resolved to absolute paths
cm_gate_env_set FIXED CM_FCA_FIXED "docs/Fixed.md" value
cm_gate_env_set SUMMARY CM_FCA_SUMMARY "docs/Fixed_Summary.md" value
cm_gate_env_set STATUS_SET CM_FCA_STATUS_SET "Fixed (→ Fixed.md)|Implemented (→ Fixed.md)|Completed (→ Fixed.md)|Obsolete (→ Fixed.md)" value
cm_gate_env_set TYPE_SET CM_FCA_TYPE_SET "Bug|Feature|Task" value
cm_gate_env_set COLUMNS CM_FCA_COLUMNS "Status Type" value
cm_gate_env_set FORMATS CM_FCA_FORMATS "html pdf" value
cm_gate_env_set GENERATOR CM_FCA_GENERATOR "scripts/testing/generate_summaries.sh,scripts/testing/generate_fixed_summary.sh,scripts/testing/generate_summaries.py" value
cm_gate_env_set SYNC_WRAPPER CM_FCA_SYNC_WRAPPER "scripts/testing/sync_issues_docs.sh" value
cm_gate_env_set WINDOW CM_FCA_WINDOW "8" value
cm_gate_env_set REQUIRE_WIRING CM_FCA_REQUIRE_WIRING "1" value
cm_gate_env_set REQUIRE_EXPORTS CM_FCA_REQUIRE_EXPORTS "1" value
cm_gate_env_set QUIET CM_FCA_QUIET "0" value

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --fixed)   [ $# -ge 2 ] || { echo "${GATE}: --fixed needs a value" >&2; exit 64; }; FIXED="$2"; shift 2 ;;
        --summary) [ $# -ge 2 ] || { echo "${GATE}: --summary needs a value" >&2; exit 64; }; SUMMARY="$2"; shift 2 ;;
        --window)  [ $# -ge 2 ] || { echo "${GATE}: --window needs a value" >&2; exit 64; }; WINDOW="$2"; shift 2 ;;
        --quiet)   QUIET=1; shift ;;
        -h|--help) sed -n '1,110p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

[ -n "$ROOT" ] || ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

case "$WINDOW" in ''|*[!0-9]*) echo "${GATE}: --window must be a positive integer" >&2; exit 64 ;; esac
[ "$WINDOW" -ge 1 ] || { echo "${GATE}: --window must be >= 1" >&2; exit 64; }

FAILN=0
say()   { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass()  { say "✅ PASS  $1"; }
fail()  { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
gap()   { say "ℹ️  INFO  $1"; }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v python3 >/dev/null 2>&1 || blind "python3 is required to read the tracker"
command -v stat >/dev/null 2>&1 || blind "stat is required"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_fca.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# field_checker <tracker> <status-set> <type-set> <window>
#   prints one line per violation: <line><TAB><state><TAB><heading>
#   state ∈ missing-status | missing-type | bad-status | bad-type
field_checker() {
    python3 - "$1" "$2" "$3" "$4" <<'PY'
import re, sys
tracker, status_set, type_set, window = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
statuses = set(status_set.split('|'))
types = set(type_set.split('|'))
lines = open(tracker, encoding='utf-8', errors='replace').read().splitlines()
heads = [i for i, l in enumerate(lines) if re.match(r'^#{2,4} ', l)]
for i in heads:
    status = type_ = None
    seen = 0
    for j in range(i + 1, len(lines)):
        if not lines[j].strip():
            continue
        if re.match(r'^#{2,4} ', lines[j]) or seen >= window:
            break
        seen += 1
        m = re.match(r'^\*\*Status:\*\*[ \t]*(.*?)[ \t]*$', lines[j])
        if m and status is None:
            status = m.group(1)
        m = re.match(r'^\*\*Type:\*\*[ \t]*(.*?)[ \t]*$', lines[j])
        if m and type_ is None:
            type_ = m.group(1)
    if status is None:
        print('%d\tmissing-status\t%s' % (i + 1, lines[i]))
    elif status not in statuses:
        print('%d\tbad-status\t%s' % (i + 1, lines[i]))
    if type_ is None:
        print('%d\tmissing-type\t%s' % (i + 1, lines[i]))
    elif type_ not in types:
        print('%d\tbad-type\t%s' % (i + 1, lines[i]))
PY
}

# summary_checker <summary.md> <columns>  -> prints each MISSING column
summary_checker() {
    python3 - "$1" "$2" <<'PY'
import sys
path, columns = sys.argv[1], sys.argv[2].split()
for line in open(path, encoding='utf-8', errors='replace'):
    if line.startswith('|'):
        for col in columns:
            if col not in line:
                print(col)
        break
PY
}

# ── C0 control needle ──────────────────────────────────────────────────────
cat > "$WORK/needle_fixed.md" <<'NEEDLE'
## §0.1. [NDL-001] needle item WITH both fields

**Status:** Fixed (→ Fixed.md)
**Type:** Bug

## §0.2. [NDL-002] needle item WITHOUT a Status

**Type:** Task

## §0.3. [NDL-003] needle item WITHOUT a Type

**Status:** Fixed (→ Fixed.md)
NEEDLE
cat > "$WORK/needle_summary.md" <<'NEEDLE'
# Needle Summary

| # | Level | Status | One-line description |
|---|---|---|---|
| 1 | §0.1 | Fixed (→ Fixed.md) | needle |
NEEDLE
needle_fields=$(field_checker "$WORK/needle_fixed.md" "$STATUS_SET" "$TYPE_SET" "$WINDOW")
nf=$(printf '%s\n' "$needle_fields" | grep -c '^[0-9]' || true)
needle_cols=$(summary_checker "$WORK/needle_summary.md" "$COLUMNS")
nc=$(printf '%s\n' "$needle_cols" | grep -c '.' || true)
needle_ok=1
[ "$nf" -eq 2 ] || needle_ok=0
[ "$nc" -ge 1 ] || needle_ok=0
if [ "$needle_ok" -eq 0 ]; then
    blind "control needle not seen (field violations ${nf}/2, missing summary columns ${nc}/>=1) — the checkers are blind, so a clean reading proves nothing (§11.4.201(6))"
fi
pass "C0 control needle: the checker sees a missing Status, a missing Type and a missing summary column"

# ── C1 subject presence ────────────────────────────────────────────────────
FIXED_ABS="$ROOT/$FIXED"
[ -f "$FIXED_ABS" ] || skip "closed tracker absent ($FIXED) — absent subject, never PASS"

# ── C2/C3 field alignment ──────────────────────────────────────────────────
items=$(grep -cE '^#{2,4} ' "$FIXED_ABS" || true)
viol=$(field_checker "$FIXED_ABS" "$STATUS_SET" "$TYPE_SET" "$WINDOW")
n=$(printf '%s\n' "$viol" | grep -c '^[0-9]' || true)
if [ "$n" -eq 0 ]; then
    pass "C2/C3 $FIXED: $items item headings, every one carries **Status:** (terminal) + **Type:** (closed set) within ${WINDOW} lines"
else
    while IFS=$'\t' read -r line state heading; do
        case "$state" in
            missing-status) fail "C2 $FIXED:$line ${heading#\#\# } — no **Status:** within ${WINDOW} non-blank lines" ;;
            missing-type)   fail "C3 $FIXED:$line ${heading#\#\# } — no **Type:** within ${WINDOW} non-blank lines" ;;
            bad-status)     fail "C2 $FIXED:$line ${heading#\#\# } — **Status:** value is not a §11.4.33 terminal value" ;;
            bad-type)       fail "C3 $FIXED:$line ${heading#\#\# } — **Type:** value is not in the §11.4.16 closed set" ;;
            *)              fail "$FIXED:$line — unclassified violation '$state'" ;;
        esac
    done <<< "$viol"
fi
if [ "$items" -eq 0 ]; then
    blind "$FIXED parses to zero item headings — empty extraction is BLIND, never PASS (§11.4.201(6))"
fi

# ── C4 summary column structure ────────────────────────────────────────────
SUMMARY_ABS="$ROOT/$SUMMARY"
if [ ! -f "$SUMMARY_ABS" ]; then
    fail "C4 companion summary absent ($SUMMARY) — §11.4.19(2) requires it"
else
    miss="$(summary_checker "$SUMMARY_ABS" "$COLUMNS")"
    if [ -z "$miss" ]; then
        pass "C4 $SUMMARY: table header carries every declared column (${COLUMNS})"
    else
        while IFS= read -r col; do
            [ -n "$col" ] && fail "C4 $SUMMARY — table header is missing the '$col' column (§11.4.19(2))"
        done <<< "$miss"
    fi
fi

# ── C5 export presence + freshness ─────────────────────────────────────────
if [ "$REQUIRE_EXPORTS" = "1" ]; then
    for base in "$FIXED" "$SUMMARY"; do
        abs="$ROOT/$base"
        [ -f "$abs" ] || continue
        for fmt in $FORMATS; do
            exp="${abs%.md}.$fmt"
            if [ ! -f "$exp" ]; then
                fail "C5 ${base%.md}.$fmt absent — §11.4.19(3) requires every declared format"
            elif [ "$exp" -ot "$abs" ]; then
                fail "C5 ${base%.md}.$fmt is OLDER than $base (stale export, §11.4.60 mtime parity)"
            else
                pass "C5 ${base%.md}.$fmt present and at least as new as $base"
            fi
        done
    done
else
    gap "C5 export presence/freshness not enforced (CM_FCA_REQUIRE_EXPORTS=0)"
fi

# ── C6 generator + wrapper wiring ──────────────────────────────────────────
gen_found=""
IFS=',' read -r -a gen_candidates <<< "$GENERATOR"
for cand in "${gen_candidates[@]}"; do
    cand="${cand# }"; cand="${cand% }"
    [ -n "$cand" ] || continue
    if [ -f "$ROOT/$cand" ]; then gen_found="$cand"; break; fi
done
wrapper_abs="$ROOT/$SYNC_WRAPPER"
if [ "$REQUIRE_WIRING" = "1" ]; then
    if [ -z "$gen_found" ]; then
        fail "C6 no generator script found among: ${GENERATOR} (§11.4.19(4))"
    else
        pass "C6 generator present: $gen_found"
    fi
    if [ ! -f "$wrapper_abs" ]; then
        fail "C6 sync wrapper absent ($SYNC_WRAPPER) — §11.4.19(3)(5) requires one wrapper to drive every format"
    else
        base_summary="$(basename "${SUMMARY%.md}")"
        if ! grep -qF -- "$base_summary" "$wrapper_abs"; then
            fail "C6 $SYNC_WRAPPER does not name $base_summary — the summary is outside the single-shot wrapper (§11.4.19(3))"
        elif [ -n "$gen_found" ] && ! grep -qF -- "$(basename "$gen_found")" "$wrapper_abs"; then
            fail "C6 $SYNC_WRAPPER does not invoke the generator $(basename "$gen_found") (§11.4.19(5))"
        else
            pass "C6 $SYNC_WRAPPER names $base_summary and invokes $(basename "${gen_found:-the generator}")"
        fi
    fi
else
    gap "C6 generator/wrapper wiring not enforced (CM_FCA_REQUIRE_WIRING=0)"
fi

echo "── ${GATE}: ${items} closed items, ${FAILN} violation(s)"
[ "$FAILN" -eq 0 ] || exit 1
say "✅ ${GATE}: PASS"
exit 0
