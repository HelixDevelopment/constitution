#!/usr/bin/env bash
# cm_item_type_tracking.sh — CM-ITEM-TYPE-TRACKING gate (§11.4.16).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.16 mandates that every active item in the project's Issues file carries
# a `**Type:**` line within eight non-blank lines of its heading, drawn from the
# CLOSED set `{Bug, Feature, Task}`, and that the Issues_Summary carries the Type
# column. The anchor names this gate verbatim:
#
#   "Pre-build gates `CM-ITEM-TYPE-TRACKING` (scans Issues file for `**Type:**`
#    presence within the audit window) …".
#
# Checks:
#   C0 control needle — a synthetic two-item tracker (one typed, one not) is run
#      through the SAME extractor before any real verdict is believed; if the
#      extractor cannot see the planted omission, the gate is BLIND (exit 2) and
#      claims nothing (§11.4.201(7)(b)).
#   C1 the Issues file exists (absent ⇒ SKIP, exit 3 — never PASS).
#   C2 the extractor yields at least one item; zero items is BLIND, never clean
#      (§11.4.201(6) — an instrument that sees nothing and a tracker with no
#      items are indistinguishable from a clean tree).
#   C3 every item carries `**Type:**` inside the audit window.
#   C4 every Type value is in the closed set. `INFORMATIONAL` is the anchor's
#      own escape (an item that genuinely does not fit is re-classified and
#      EXCLUDED from the active set); such an item is counted and reported, not
#      silently ignored.
#   C5 when an Issues_Summary exists, its item table header carries the `Type`
#      column the anchor requires.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves PRESENCE + VOCABULARY only. It does not prove the chosen Type
# is the correct classification (that is review territory, §11.4.194), and it
# does not read the SQLite SSoT — CM-WORKABLE-ITEMS-DB-PRESENT owns the database
# and §11.4.294/§11.4.146 own the DB↔document agreement.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_type_tracking.sh [--root DIR] [--issues RELPATH] [--summary RELPATH]
#                            [--window N] [--quiet]
#     --root DIR        project root (default: this script's repository)
#     --issues RELPATH  tracker path relative to the root (default docs/Issues.md)
#     --summary RELPATH summary path relative to the root
#                       (default docs/Issues_Summary.md)
#     --window N        non-blank lines scanned after each heading (default 8 —
#                       the window §11.4.16 states)
#     --quiet           suppress PASS lines (FAIL/BLIND/SKIP lines always print)
#     -h|--help         print this header
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   The tracker Markdown and (optionally) its summary. The extractor is
#   scripts/gates/lib/issues_item_blocks.py, in this same tree. No environment
#   variable affects the verdict.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, the item/offender counts, then a summary
#   line. A FAIL lists up to five offenders as `<file>:<line> <id>`.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Read-only over the project; the needle tracker lives in a `mktemp -d`,
#   removed on exit. No file in the project is written (§11.4.84).
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, python3, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.16 (the anchor), §11.4.15 (status — the same audit window),
#   §11.4.33 (the closure vocabulary this Type feeds — CM-CLOSURE-VOCAB-TYPE-
#   AWARE), §11.4.17 (universal), §11.4.54 (ticket ids), §11.4.201(6)/(7)(b),
#   §11.4.227 (one extractor, not three), §1.1 (paired mutation:
#   cm_item_type_tracking_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_item_type_tracking.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (an instrument could not be certified or saw no
#   items — never a pass) · 3 SKIP (no tracker in this project) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-ITEM-TYPE-TRACKING"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
ISSUES="docs/Issues.md"
SUMMARY="docs/Issues_Summary.md"
WINDOW=8
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --issues) [ $# -ge 2 ] || { echo "${GATE}: --issues needs a value" >&2; exit 64; }; ISSUES="$2"; shift 2 ;;
        --summary) [ $# -ge 2 ] || { echo "${GATE}: --summary needs a value" >&2; exit 64; }; SUMMARY="$2"; shift 2 ;;
        --window) [ $# -ge 2 ] || { echo "${GATE}: --window needs a value" >&2; exit 64; }; WINDOW="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,90p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
case "$WINDOW" in ''|*[!0-9]*) echo "${GATE}: --window must be a positive integer" >&2; exit 64 ;; esac
[ "$WINDOW" -ge 1 ] || { echo "${GATE}: --window must be >= 1" >&2; exit 64; }

EXTRACTOR="$ROOT/scripts/gates/lib/issues_item_blocks.py"
[ -f "$EXTRACTOR" ] || EXTRACTOR="$HERE/lib/issues_item_blocks.py"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v python3 >/dev/null 2>&1 || blind "python3 is required to read the tracker"
[ -f "$EXTRACTOR" ] || blind "item-block extractor missing at scripts/gates/lib/issues_item_blocks.py"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_item_type.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# extract <file> : the item JSON for one tracker, written to a FILE (never
# passed through argv — measured 2026-12-06: a 549-item tracker exceeds ARG_MAX,
# so an argv-passing helper died and its empty output read as "no violation",
# a §11.4.201(1) false pass this gate must never reproduce).
extract() {
    python3 "$EXTRACTOR" --file "$1" --window "$WINDOW" 2>/dev/null > "$2"
    [ -s "$2" ]
}

# report_field <json-file> <field> : `<line>\t<id>` for items missing the field
report_field() {
    python3 - "$1" "$2" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as fh:
    items = json.load(fh)
field = sys.argv[2]
for item in items:
    if field not in item["fields"]:
        print(f"{item['line']}\t{item['id']}")
PY
}

# field_values <json-file> <field> : `<line>\t<id>\t<value>` for items carrying it
field_values() {
    python3 - "$1" "$2" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as fh:
    items = json.load(fh)
field = sys.argv[2]
for item in items:
    if field in item["fields"]:
        print(f"{item['line']}\t{item['id']}\t{item['fields'][field]}")
PY
}

# count_items <json-file>
count_items() {
    python3 - "$1" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as fh:
    print(len(json.load(fh)))
PY
}

# ── C0: certify the window instrument on a synthetic two-item tracker ────────
NEEDLE="$WORK/needle_issues.md"
{
    echo '# Issues'
    echo
    echo '## NEED-001 — typed item'
    echo
    echo '**Status:** Queued'
    echo '**Type:** Task'
    echo
    echo '## NEED-002 — untyped item'
    echo
    echo '**Status:** Queued'
    echo '**Severity:** Low'
} > "$NEEDLE"
needle_json="$WORK/needle_items.json"
extract "$NEEDLE" "$needle_json" || blind "the extractor returned nothing for a tracker carrying two well-formed items"
needle_missing="$(report_field "$needle_json" Type | cut -f2 | tr '\n' ' ')"
case "$(printf '%s' "$needle_missing" | tr -d '[:space:]')" in
    NEED-002) pass "C0 control needle: the extractor sees the planted missing Type (NEED-002) and only it" ;;
    '') blind "the extractor did not report the planted missing Type — a null on the real tracker would be blindness, not compliance" ;;
    *)  blind "the extractor reported '$needle_missing' for a sample missing exactly NEED-002 — the instrument is not measuring what this gate claims" ;;
esac

# ── C1: the tracker exists ──────────────────────────────────────────────────
TRACKER="$ROOT/$ISSUES"
if [ ! -f "$TRACKER" ]; then
    skip "no $ISSUES in this project — the §11.4.16 mandate binds the project's Issues file, which this tree does not have"
fi
pass "C1 tracker present at ${ISSUES}"

# ── C2: the extractor sees items ────────────────────────────────────────────
ITEMS_JSON="$WORK/items.json"
extract "$TRACKER" "$ITEMS_JSON" || blind "the extractor returned nothing for ${ISSUES} — zero extracted items is BLIND, never a clean tracker"
ITEM_N="$(count_items "$ITEMS_JSON")" || blind "cannot count the extracted items in ${ISSUES}"
[ "$ITEM_N" -ge 1 ] || blind "the extractor found zero items in ${ISSUES}"
pass "C2 the extractor sees ${ITEM_N} item heading(s) in ${ISSUES}"

# ── C3: every item carries **Type:** inside the window ─────────────────────
MISSING="$(report_field "$ITEMS_JSON" Type)" || blind "the missing-Type instrument failed on ${ISSUES} — an empty result from a dead instrument is not compliance"
if [ -z "$MISSING" ]; then
    pass "C3 every one of the ${ITEM_N} item(s) carries **Type:** within ${WINDOW} non-blank lines of its heading"
else
    MISSING_N="$(printf '%s\n' "$MISSING" | grep -c . || true)"
    fail "C3 ${MISSING_N} item(s) carry no **Type:** within ${WINDOW} non-blank lines of the heading — §11.4.16 requires one on every active item; first five: $(printf '%s\n' "$MISSING" | head -5 | awk -F'\t' '{printf "%s:%s %s; ", "docs/Issues.md", $1, $2}')"
fi

# ── C4: the Type value is in the closed set ─────────────────────────────────
TYPE_ROWS="$(field_values "$ITEMS_JSON" Type)" || blind "the Type-value instrument failed on ${ISSUES} — an empty result from a dead instrument is not compliance"
BAD_TYPE=""
EXCLUDED_N=0
while IFS=$'\t' read -r ln id val; do
    [ -n "${id:-}" ] || continue
    case "$val" in
        Bug|Feature|Task) : ;;
        INFORMATIONAL) EXCLUDED_N=$((EXCLUDED_N + 1)) ;;
        *) BAD_TYPE="${BAD_TYPE}${ln}:${id}=${val}; " ;;
    esac
done <<< "$TYPE_ROWS"
EXCL_NOTE=""
if [ "$EXCLUDED_N" -gt 0 ]; then
    EXCL_NOTE=" (${EXCLUDED_N} INFORMATIONAL item(s) excluded from the active set per the anchor's escape)"
fi
if [ -z "$BAD_TYPE" ]; then
    pass "C4 every **Type:** value is in the closed set {Bug, Feature, Task}${EXCL_NOTE}"
else
    fail "C4 a **Type:** value is outside the closed set {Bug, Feature, Task} — §11.4.16 has no fourth value; offenders: ${BAD_TYPE}"
fi

# ── C5: the summary carries the Type column ────────────────────────────────
SUMMARY_PATH="$ROOT/$SUMMARY"
if [ ! -f "$SUMMARY_PATH" ]; then
    pass "C5 no ${SUMMARY} in this project — the Type-column half of §11.4.16 is not owed here"
else
    # A header row is the row IMMEDIATELY BEFORE a `|---|` delimiter row; a
    # data cell that happens to read "Type" is a CARRIER, not a column
    # (§11.4.201(7)(a) — measured 2026-12-06: a whole-file grep for 'Type'
    # passed a summary whose only 'Type' was a data-cell value).
    if python3 - "$SUMMARY_PATH" <<'PY'
import re, sys

delim = re.compile(r"^[ \t]*\|[ \t:|-]+\|[ \t]*$")
lines = open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines()
for i, line in enumerate(lines):
    if not delim.match(line) or i == 0:
        continue
    cells = [c.strip() for c in lines[i - 1].split("|")]
    if "Type" in cells:
        sys.exit(0)
sys.exit(1)
PY
    then
        pass "C5 ${SUMMARY} carries a table whose header row includes a 'Type' column"
    else
        fail "C5 ${SUMMARY} has no table whose header row includes a 'Type' column — §11.4.16 requires the Type column on every active item"
    fi
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — ${ITEM_N} item(s) in ${ISSUES} carry a closed-set **Type:** inside the ${WINDOW}-line audit window${EXCL_NOTE}"
exit 0
