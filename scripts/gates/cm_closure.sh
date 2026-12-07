#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_closure.sh — CM-CLOSURE gate (§11.4.15 closure-status vocabulary).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.15 closes the tracker Status vocabulary to seven open values and four
# terminal values, and §11.4.19 requires closure to be ATOMIC: a resolved item
# migrates Issues.md -> Fixed.md in the same commit, so a terminal Status must
# never survive on the OPEN tracker.
#
# The anchor names this gate (added verbatim into Constitution.md §11.4.15):
#
#   "Pre-build gate `CM-CLOSURE` walks the open tracker and the closed tracker,
#    asserts every `**Status:**` value is a member of the §11.4.15 closed set
#    for THAT tracker (the seven open values on the open tracker, the four
#    terminal values on the closed tracker), and asserts no terminal Status
#    survives on the open tracker (§11.4.19 atomic closure). Paired §1.1
#    mutation plants an out-of-set Status in a scratch tree -> gate FAILs."
#
# Checks:
#   C0 control needle — a synthetic two-item tracker pair (one in-set value,
#      one out-of-set value) is run through the SAME checker first. If the
#      checker does not see the planted mis-vocabulary, the gate is BLIND
#      (exit 2), because a zero-violation reading then proves nothing
#      (§11.4.201(6)-(7)).
#   C1 both trackers absent ⇒ SKIP 3 (absent subject, never PASS).
#      One tracker absent ⇒ the present one is checked and the absent one is
#      reported as an honest gap, not a PASS.
#   C2 the extractor yields at least one item; zero is BLIND (§11.4.201(6)).
#   C3 every Status value is in THAT tracker's closed set.
#   C4 no terminal Status on the open tracker (§11.4.19 atomic closure).
#   C5 an item heading with NO Status in the window is FAIL: §11.4.15 requires
#      a Status on every item (a missing one is un-classifiable, not compliant).
#
# ── Out-of-the-box (no project literals) ────────────────────────────────────
# Every path and every vocabulary value is consumer DATA with a default; no
# consumer project name, path or id is compiled in:
#   CM_CLOSURE_ROOT        project root                 (default: git top-level of
#                                                        $PWD, else the tree above
#                                                        this script)
#   CM_CLOSURE_ISSUES      open tracker   (default docs/Issues.md)
#   CM_CLOSURE_FIXED       closed tracker (default docs/Fixed.md)
#   CM_CLOSURE_OPEN_SET    space-separated, single-word values (for example
#                          Operator-blocked) OR `Value With Spaces` quoted groups
#   CM_CLOSURE_CLOSED_SET  same encoding, terminal values
#   CM_CLOSURE_WINDOW      non-blank lines scanned after a heading (default 8)
# A consumer that renamed its trackers overrides the two path variables; a
# consumer whose Status vocabulary differs (permitted by §11.4.15 project
# extensions) overrides the two set variables. Nothing else needs touching.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves VOCABULARY membership and placement. It does not prove the
# closure was correct (§11.4.115(F) verdicts + §11.4.146 custody own that), it
# does not judge the Type/Status agreement (§11.4.33 — its own gate,
# CM-CLOSURE-VOCAB-TYPE-AWARE), and it does not police Reopens history
# (§11.4.34). A Status line outside the scan window reads as MISSING, which is
# a FAIL by design (C5) rather than a silent pass.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_closure.sh [--root DIR] [--issues RELPATH] [--fixed RELPATH]
#                 [--window N] [--quiet]
#     -h|--help   print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The two tracker files and the environment variables documented above.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, per-tracker Status counts, one line per
#   violation (`<tracker>:<line>: <heading> — Status '<v>' <reason>`), a summary.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only over the project; the needle trackers live in a `mktemp -d`
#   removed on exit. bash, awk, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.15 (anchor + closed set), §11.4.19 (atomic closure), §11.4.33
#   (CM-CLOSURE-VOCAB-TYPE-AWARE), §11.4.16 (CM-ITEM-TYPE-TRACKING), §11.4.34,
#   §11.4.201(1)/(6)/(7), §1.1 (paired mutation:
#   cm_closure_mutation_test.sh), §11.4.18 (guide: docs/scripts/cm_closure.md),
#   §11.4.177 (tooling project-decoupling — every path here is DATA).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (neither tracker present) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-CLOSURE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ a temp path for
# the root); anything else is IGNORED, the real default used (fail closed). $CM_CLOSURE_ROOT/$CM_CLOSURE_ISSUES/$CM_CLOSURE_FIXED
# point at a tree/state the gate scans, and the two state sets + window decide what counts as a violation.
_ge_lib="$HERE/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

OPEN_SET_DEFAULT='Queued|In progress|Ready for testing|In testing|Reopened|Operator-blocked'
CLOSED_SET_DEFAULT='Fixed (→ Fixed.md)|Implemented (→ Fixed.md)|Completed (→ Fixed.md)|Obsolete (→ Fixed.md)'

cm_gate_env_set ROOT CM_CLOSURE_ROOT "" path
# ISSUES/FIXED are ROOT-RELATIVE names ($ROOT/$ISSUES): guarded as values, never resolved to an absolute path
cm_gate_env_set ISSUES CM_CLOSURE_ISSUES "docs/Issues.md" value
cm_gate_env_set FIXED CM_CLOSURE_FIXED "docs/Fixed.md" value
cm_gate_env_set OPEN_SET CM_CLOSURE_OPEN_SET "$OPEN_SET_DEFAULT" value
cm_gate_env_set CLOSED_SET CM_CLOSURE_CLOSED_SET "$CLOSED_SET_DEFAULT" value
cm_gate_env_set WINDOW CM_CLOSURE_WINDOW "8" value
cm_gate_env_set QUIET CM_CLOSURE_QUIET "0" value

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --issues)  [ $# -ge 2 ] || { echo "${GATE}: --issues needs a value" >&2; exit 64; }; ISSUES="$2"; shift 2 ;;
        --fixed)   [ $# -ge 2 ] || { echo "${GATE}: --fixed needs a value" >&2; exit 64; }; FIXED="$2"; shift 2 ;;
        --window)  [ $# -ge 2 ] || { echo "${GATE}: --window needs a value" >&2; exit 64; }; WINDOW="$2"; shift 2 ;;
        --quiet)   QUIET=1; shift ;;
        -h|--help) sed -n '1,110p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

if [ -z "$ROOT" ]; then
    ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
fi
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

case "$WINDOW" in ''|*[!0-9]*) echo "${GATE}: --window must be a positive integer" >&2; exit 64 ;; esac
[ "$WINDOW" -ge 1 ] || { echo "${GATE}: --window must be >= 1" >&2; exit 64; }

FAILN=0
say()   { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass()  { say "✅ PASS  $1"; }
fail()  { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v awk >/dev/null 2>&1 || blind "awk is required"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_closure.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# checker <tracker> <open-set> <closed-set> <window> <tracker-kind open|closed>
#   prints one line per violation:
#     V<TAB><line><TAB><state><TAB><heading><TAB><value-or-EMPTY>
#   where state is `out-of-set` | `terminal-on-open` | `missing-status`.
#   A compliant tracker prints nothing (and the caller's needle proves that
#   silence is a real zero, not a blind instrument).
checker() {
    awk -v OS="$2" -v CS="$3" -v W="$4" -v KIND="$5" '
        function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
        BEGIN { no = split(OS, aos, "|"); nc = split(CS, acs, "|")
                for (i = 1; i <= no; i++) open_[aos[i]] = 1
                for (i = 1; i <= nc; i++) closed_[acs[i]] = 1 }
        /^#{2,4} / {
            if (heading != "" && !seen) print "V\t" hline "\t" "missing-status" "\t" heading "\t" "EMPTY"
            heading = $0; hline = NR; seen = 0; left = W; next
        }
        heading != "" && left > 0 && NF > 0 {
            left--
            if ($0 ~ /^\*\*Status:\*\*/) {
                v = $0; sub(/^\*\*Status:\*\*[ \t]*/, "", v); v = trim(v)
                seen = 1
                if (KIND == "closed") {
                    if (!(v in closed_))
                        print "V\t" NR "\t" "out-of-set" "\t" heading "\t" v
                } else {
                    if (v in closed_)
                        print "V\t" NR "\t" "terminal-on-open" "\t" heading "\t" v
                    else if (!(v in open_))
                        print "V\t" NR "\t" "out-of-set" "\t" heading "\t" v
                }
            }
        }
        END { if (heading != "" && !seen) print "V\t" hline "\t" "missing-status" "\t" heading "\t" "EMPTY" }
    ' "$1"
}

# ── C0 control needle (§11.4.201(6)/(7)) ───────────────────────────────────
NEEDLE_ISSUES="$WORK/needle_issues.md"
NEEDLE_FIXED="$WORK/needle_fixed.md"
cat > "$NEEDLE_ISSUES" <<'NEEDLE'
## §0.1. [NDL-001] needle compliant open item

**Status:** Queued
**Type:** Task

## §0.2. [NDL-002] needle out-of-set open item

**Status:** Shipped-and-forgotten
**Type:** Task

## §0.3. [NDL-003] needle terminal value on the open tracker

**Status:** Fixed (→ Fixed.md)
**Type:** Bug
NEEDLE
cat > "$NEEDLE_FIXED" <<'NEEDLE'
## §0.2. [NDL-002] needle compliant closed item

**Status:** Fixed (→ Fixed.md)
**Type:** Bug

## §0.3. [NDL-003] needle out-of-set closed item

**Status:** Queued
**Type:** Task
NEEDLE
# The needle issues tracker deliberately carries (a) one compliant open value,
# (b) one out-of-set value and (c) one terminal value on the OPEN tracker.
NEEDLE_OPEN="$(checker "$NEEDLE_ISSUES" "$OPEN_SET" "$CLOSED_SET" "$WINDOW" open)"
NEEDLE_CLOSED="$(checker "$NEEDLE_FIXED" "$OPEN_SET" "$CLOSED_SET" "$WINDOW" closed)"
needle_open_n=$(printf '%s\n' "$NEEDLE_OPEN" | grep -c '^V' || true)
needle_closed_n=$(printf '%s\n' "$NEEDLE_CLOSED" | grep -c '^V' || true)
needle_ok=1
[ "$needle_open_n" -eq 2 ] || needle_ok=0   # out-of-set + terminal-on-open
[ "$needle_closed_n" -eq 1 ] || needle_ok=0 # out-of-set
if [ "$needle_ok" -eq 0 ]; then
    blind "control needle not seen (open=${needle_open_n}/2, closed=${needle_closed_n}/1) — the checker is blind, so a clean reading proves nothing (§11.4.201(6))"
fi
pass "C0 control needle: the checker sees a planted out-of-set Status and a terminal-on-open Status"

# ── C1 subject presence ────────────────────────────────────────────────────
[ -d "$ROOT" ] || blind "root unreadable: $ROOT"
ISSUES_ABS="$ROOT/$ISSUES"
FIXED_ABS="$ROOT/$FIXED"
have_issues=0; have_fixed=0
[ -f "$ISSUES_ABS" ] && have_issues=1
[ -f "$FIXED_ABS" ] && have_fixed=1
if [ "$have_issues" -eq 0 ] && [ "$have_fixed" -eq 0 ]; then
    skip "neither tracker present (${ISSUES}, ${FIXED}) — absent subject, never PASS"
fi
[ "$have_issues" -eq 1 ] && pass "C1 open tracker present: $ISSUES"
[ "$have_issues" -eq 0 ] && say "ℹ️  INFO  open tracker absent ($ISSUES) — checked the closed tracker only (honest gap, not a PASS)"
[ "$have_fixed" -eq 1 ] && pass "C1 closed tracker present: $FIXED"
[ "$have_fixed" -eq 0 ] && say "ℹ️  INFO  closed tracker absent ($FIXED) — checked the open tracker only (honest gap, not a PASS)"

status_items_total=0

check_tracker() { # check_tracker <abs> <rel> <kind> <set-label>
    local abs="$1" rel="$2" kind="$3" label="$4" out n items
    items=$(grep -cE '^#{2,4} ' "$abs" || true)
    status_items_total=$((status_items_total + items))
    out="$(checker "$abs" "$OPEN_SET" "$CLOSED_SET" "$WINDOW" "$kind")"
    n=$(printf '%s\n' "$out" | grep -c '^V' || true)
    if [ "$n" -eq 0 ]; then
        pass "C3/C4 $rel: $items item headings, every **Status:** in the §11.4.15 $label set"
        return 0
    fi
    while IFS=$'\t' read -r tag line state heading value; do
        [ "$tag" = "V" ] || continue
        case "$state" in
            out-of-set)        fail "C3 $rel:$line ${heading#\#\# } — Status '${value}' is not in the §11.4.15 $label set" ;;
            terminal-on-open)  fail "C4 $rel:$line ${heading#\#\# } — terminal Status '${value}' survives on the OPEN tracker (§11.4.19 atomic closure)" ;;
            missing-status)    fail "C5 $rel:$line ${heading#\#\# } — no **Status:** within ${WINDOW} non-blank lines (missing is un-classifiable, not compliant)" ;;
            *)                 fail "C3 $rel:$line — unclassified violation '$state'" ;;
        esac
    done <<< "$out"
    return 0
}

[ "$have_issues" -eq 1 ] && check_tracker "$ISSUES_ABS" "$ISSUES" open "open"
[ "$have_fixed" -eq 1 ] && check_tracker "$FIXED_ABS" "$FIXED" closed "TERMINAL"

# ── C2 non-empty extraction ────────────────────────────────────────────────
if [ "$status_items_total" -eq 0 ]; then
    blind "the trackers parse to zero item headings — an empty extraction is BLIND, never PASS (§11.4.201(6))"
fi

echo "── ${GATE}: ${status_items_total} item headings across the checked trackers, ${FAILN} violation(s)"
[ "$FAILN" -eq 0 ] || exit 1
say "✅ ${GATE}: PASS"
exit 0
