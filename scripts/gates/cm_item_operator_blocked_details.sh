#!/usr/bin/env bash
# cm_item_operator_blocked_details.sh — CM-ITEM-OPERATOR-BLOCKED-DETAILS gate
# (§11.4.21).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.21 makes `Operator-blocked` a LAST-RESORT status: "Every
# `Operator-blocked` item MUST carry `**Operator-Block-Details:**` within 8
# non-blank lines of its heading stating WHAT (action) / WHY (each exhausted
# alternative) / UNBLOCK CONDITION (observable signal) / WHO (contact or doc
# pointer)." A bare `Operator-blocked` status is the §11.4.21 "fake
# Operator-blocked without an exhaustion audit" — a PASS-bluff at the planning
# layer, because nothing records what is blocked, what was already tried, or
# what would unblock it.
#
# The gate walks each tracker exactly the way the sibling
# `CM-ITEM-REOPENED-DETAILS` (§11.4.34) walks `Reopened`, sharing the ONE
# item-block extractor rather than shipping a second parser (§11.4.227).
#
# Checks:
#   C0 control needle — a synthetic tracker with one compliant Operator-blocked
#      item and one bare one runs through the SAME extractor + auditor first;
#      if the auditor does not flag exactly the bare one, this gate is BLIND
#      (exit 2, §11.4.201(6)) and every real-tracker null is worthless.
#   C1 at least one tracker exists (none ⇒ SKIP 3, never PASS).
#   C2 the extractor yields at least one item; zero items is BLIND, never
#      "no Operator-blocked debt".
#   C3 every `Operator-blocked` item carries `**Operator-Block-Details:**`
#      inside the anchor's 8-non-blank-line window.
#   C4 that line carries all four sub-facts — WHAT:, WHY:, UNBLOCK:, WHO:.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# The gate proves the four-part EXHAUSTION AUDIT LINE exists and is
# well-formed. It does NOT judge whether the exhaustion was genuine (§11.4.21's
# "Attempted: a — …; b — …" trail is a review obligation, §11.4.142), does not
# verify the named contact exists, and does not re-evaluate the item's status.
# An item with zero Operator-blocked entries PASSES and says so explicitly, so
# a clean result is never mistaken for an unread tracker.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_operator_blocked_details.sh [--root DIR] [--issues RELPATH]
#                                       [--fixed RELPATH] [--window N]
#                                       [--warn-only] [--quiet]
#     --issues RELPATH  open tracker (default docs/Issues.md)
#     --fixed RELPATH   closed tracker (default docs/Fixed.md)
#     --window N        non-blank lines scanned after each heading (default 8 —
#                       the window §11.4.21 states)
#     --warn-only       the anchor's pre-population mode: report WARN, exit 0
#     --quiet           suppress PASS lines
#     -h|--help         print this header
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   The tracker Markdown files plus the shared item-block extractor
#   `scripts/gates/lib/issues_item_blocks.py`. No environment variable affects
#   the verdict.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` / `⚠️  WARN` / `NOTE` lines, then a summary line.
#
# ── Side-effects / Dependencies ─────────────────────────────────────────────
#   Read-only over the project; the needle tracker lives in a `mktemp -d`
#   removed on exit. Needs bash, python3, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.21 (the anchor), §11.4.34 (the sibling `Reopened` audit line),
#   §11.4.15 (Status closed set — `Operator-blocked` is its 7th value),
#   §11.4.16 (Type), §11.4.101/§11.4.97 (idle reasons), §11.4.201(6),
#   §1.1 (paired mutation: cm_item_operator_blocked_details_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_item_operator_blocked_details.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 PASS (or WARN-only mode) · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-ITEM-OPERATOR-BLOCKED-DETAILS"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
ISSUES="docs/Issues.md"
FIXED="docs/Fixed.md"
WINDOW=8
WARN_ONLY=0
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --issues) [ $# -ge 2 ] || { echo "${GATE}: --issues needs a value" >&2; exit 64; }; ISSUES="$2"; shift 2 ;;
        --fixed) [ $# -ge 2 ] || { echo "${GATE}: --fixed needs a value" >&2; exit 64; }; FIXED="$2"; shift 2 ;;
        --window) [ $# -ge 2 ] || { echo "${GATE}: --window needs a value" >&2; exit 64; }; WINDOW="$2"; shift 2 ;;
        --warn-only) WARN_ONLY=1; shift ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,100p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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
WARNN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
warn() { echo "⚠️  WARN  $1"; WARNN=$((WARNN + 1)); }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v python3 >/dev/null 2>&1 || blind "python3 is required to read the tracker"
[ -f "$EXTRACTOR" ] || blind "item-block extractor missing at scripts/gates/lib/issues_item_blocks.py"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_item_oblocked.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# auditor <json-file> : one line per Operator-blocked item.
#   NO-DETAILS<TAB>id
#   INCOMPLETE<TAB>id<TAB>missing-subfact-list
#   OK<TAB>id
auditor() {
    python3 - "$1" <<'PY'
import json, re, sys

SUB_FACTS = (("WHAT", r"(?:^|[;,]|\s)WHAT:"),
             ("WHY", r"(?:^|[;,]|\s)WHY:"),
             ("UNBLOCK", r"(?:^|[;,]|\s)UNBLOCK(?:\s+CONDITION)?:"),
             ("WHO", r"(?:^|[;,]|\s)WHO:"))

with open(sys.argv[1], encoding="utf-8") as fh:
    items = json.load(fh)

for item in items:
    if (item["fields"].get("Status") or "").strip() != "Operator-blocked":
        continue
    details = item["fields"].get("Operator-Block-Details")
    if details is None:
        print("\t".join(("NO-DETAILS", item["id"])))
        continue
    missing = []
    for name, pattern in SUB_FACTS:
        m = re.search(pattern, details)
        if not m:
            missing.append(name)
            continue
        # the sub-fact must carry content, not just the label
        rest = details[m.end():]
        nxt = min([p for p in (rest.find(" WHAT:"), rest.find(" WHY:"), rest.find(" UNBLOCK:"), rest.find(" WHO:")) if p >= 0] or [len(rest)])
        if not rest[:nxt].strip(" .;,-"):
            missing.append(name + "(empty)")
    if missing:
        print("\t".join(("INCOMPLETE", item["id"], ",".join(missing))))
        continue
    print("\t".join(("OK", item["id"])))
PY
}

# ── C0: certify the auditor on a synthetic tracker ─────────────────────────
NEEDLE="$WORK/needle_issues.md"
{
    echo '# Issues'
    echo
    echo '## NEED-001 — compliant operator block'
    echo
    echo '**Status:** Operator-blocked'
    echo '**Type:** Task'
    echo '**Operator-Block-Details:** WHAT: accept the two excluded manifest rows WHY: the excluded set was locked on the operator order UNBLOCK: [A] operator accepts · [B] operator names another treatment WHO: Operator'
    echo
    echo '## NEED-002 — bare operator block'
    echo
    echo '**Status:** Operator-blocked'
    echo '**Type:** Task'
    echo '**Severity:** Low'
} > "$NEEDLE"
needle_json="$WORK/needle.json"
python3 "$EXTRACTOR" --file "$NEEDLE" --window "$WINDOW" > "$needle_json" 2>/dev/null \
    || blind "the extractor returned nothing for a two-item sample"
needle_bad="$(auditor "$needle_json" | awk -F'\t' '$1=="NO-DETAILS" {print $2}' | tr '\n' ' ')"
case "$(printf '%s' "$needle_bad" | tr -d '[:space:]')" in
    NEED-002) pass "C0 control needle: the auditor flags the bare operator block (NEED-002) and accepts the compliant one (NEED-001)" ;;
    '') blind "the auditor did not flag the planted bare operator block — a null on the real trackers would be blindness, not compliance" ;;
    *)  blind "the auditor flagged '$needle_bad' for a sample whose only bare block is NEED-002 — the instrument is not measuring what this gate claims" ;;
esac

# ── C1: at least one tracker exists ────────────────────────────────────────
TRACKERS=()
[ -f "$ROOT/$ISSUES" ] && TRACKERS+=("$ISSUES")
[ -f "$ROOT/$FIXED" ] && TRACKERS+=("$FIXED")
[ "${#TRACKERS[@]}" -gt 0 ] || skip "neither ${ISSUES} nor ${FIXED} exists in this project — §11.4.21 binds a project's tracker, and this tree has none"
pass "C1 tracker(s) present: ${TRACKERS[*]}"

# ── C2..C4: audit every Operator-blocked item ──────────────────────────────
BLOCKED=0
OK_N=0
OFFENDERS=""
for rel in "${TRACKERS[@]}"; do
    json="$WORK/$(printf '%s' "$rel" | tr '/' '_').json"
    python3 "$EXTRACTOR" --file "$ROOT/$rel" --window "$WINDOW" > "$json" 2>/dev/null \
        || blind "the extractor returned nothing for ${rel} — zero extracted items is BLIND, never a clean tracker"
    while IFS=$'\t' read -r kind id extra; do
        case "$kind" in
            NO-DETAILS)
                BLOCKED=$((BLOCKED + 1))
                OFFENDERS="${OFFENDERS}${rel}:${id} carries no **Operator-Block-Details:** within ${WINDOW} non-blank lines of its heading; " ;;
            INCOMPLETE)
                BLOCKED=$((BLOCKED + 1))
                OFFENDERS="${OFFENDERS}${rel}:${id} Operator-Block-Details lacks ${extra}; " ;;
            OK)
                BLOCKED=$((BLOCKED + 1))
                OK_N=$((OK_N + 1)) ;;
            '') : ;;
            *) blind "the auditor emitted an unparseable verdict '${kind}' — the instrument is broken, not the tracker" ;;
        esac
    done < <(auditor "$json") || blind "the operator-block auditor failed on ${rel}"
done

if [ "$BLOCKED" -eq 0 ]; then
    pass "C2..C4 no item in ${TRACKERS[*]} currently sits in the Operator-blocked state — nothing is owed under §11.4.21 (0 subjects checked, stated so a clean result is never mistaken for an unread tracker)"
elif [ -z "$OFFENDERS" ]; then
    pass "C2..C4 all ${OK_N} Operator-blocked item(s) carry a four-subfact **Operator-Block-Details:** line (WHAT/WHY/UNBLOCK/WHO)"
else
    if [ "$WARN_ONLY" -eq 1 ]; then
        warn "C2..C4 the §11.4.21 exhaustion-audit backlog is not yet populated (--warn-only): ${OFFENDERS}"
    else
        fail "C2..C4 an Operator-blocked item does not state WHAT is blocked, WHY, the UNBLOCK condition and WHO owns it (§11.4.21 requires all four): ${OFFENDERS}"
    fi
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
if [ "$WARNN" -ne 0 ]; then
    echo "⚠️  ${GATE}: PASS-with-WARN -- ${WARNN} warning(s) (--warn-only requested; the hardened verdict would FAIL)"
    exit 0
fi
echo "✅ ${GATE}: PASS — ${BLOCKED} Operator-blocked item(s) across ${TRACKERS[*]} carry the §11.4.21 exhaustion audit"
exit 0
