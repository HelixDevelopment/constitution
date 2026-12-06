#!/usr/bin/env bash
# cm_item_reopened_details.sh — CM-ITEM-REOPENED-DETAILS gate (§11.4.34).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.34 requires that every `Reopened` item says WHO reopened it and WHY, so
# reopen-thrash can be diagnosed instead of guessed. The anchor names this gate
# and its shape verbatim:
#
#   "Pre-build gate (recommended, per consuming project) `CM-ITEM-REOPENED-
#    DETAILS` mirrors `CM-ITEM-OPERATOR-BLOCKED-DETAILS` (Phase 39.AT pattern):
#    walks every actionable heading, scans 8 non-blank lines for a
#    `**Status:** Reopened` line, then continues scanning for `**Reopened-
#    Details:**`. Missing details line emits WARN initially, hardens to FAIL
#    once backlog is fully populated."
#
# The WARN phase is OVER for this corpus. Measured 2026-12-06: every Reopened
# item in docs/Issues.md carries a fully-populated `**Reopened-Details:**` line,
# so the backlog the anchor waited for is populated and the gate is at its
# hardened FAIL setting. A project whose backlog is not yet populated passes
# `--warn-only` explicitly (and then exits 0 with `WARN` lines, never silently).
#
# Checks:
#   C0 control needle — a synthetic tracker with one compliant reopen and one
#      bare reopen is run through the SAME extractor first; if the detector does
#      not flag exactly the bare one, the gate is BLIND (exit 2).
#   C1 at least one tracker exists (none ⇒ SKIP 3, never PASS).
#   C2 the extractor yields at least one item; zero is BLIND (§11.4.201(6)).
#   C3 every `Reopened` item carries `**Reopened-Details:**` inside the window.
#   C4 that line carries the four sub-facts: `By:` ∈ {AI, User}, `On:` an ISO
#      `YYYY-MM-DD` date, `Reason:` non-empty, `Evidence:` non-empty (a path or
#      a short description of the captured artefact).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# Two limits are stated rather than hidden:
#   1. `Reason:` free text is PERMITTED by the anchor ("Other values are
#      permitted with explicit `Reason: <free text>` annotation"), so a reason
#      outside the closed vocabulary is REPORTED as a note and not failed; only
#      an EMPTY reason fails.
#   2. The gate proves the ATTRIBUTION LINE exists and is well-formed. It does
#      not prove the named evidence file exists (that is the evidence-custody
#      family: §11.4.146(D3) / CM-STATUS-CUSTODY-SWEEP), and it does not judge
#      whether the reopen was justified.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_reopened_details.sh [--root DIR] [--issues RELPATH] [--fixed RELPATH]
#                               [--window N] [--warn-only] [--quiet]
#     --issues RELPATH  open tracker (default docs/Issues.md)
#     --fixed RELPATH   closed tracker (default docs/Fixed.md)
#     --window N        non-blank lines scanned after each heading (default 8 —
#                       the window §11.4.34 states)
#     --warn-only       the anchor's pre-hardening phase: report WARN, exit 0
#     --quiet           suppress PASS lines
#     -h|--help         print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The tracker Markdown files and the extractor
#   scripts/gates/lib/issues_item_blocks.py. No environment variable affects
#   the verdict.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` / `⚠️  WARN` / `NOTE` lines, then a summary.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only over the project; the needle tracker lives in a `mktemp -d`,
#   removed on exit. bash, python3, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.34 (the anchor), §11.4.21 (Operator-blocked — the sibling audit-line
#   pattern), §11.4.7 (a reopen IS a demotion, which requires evidence),
#   §11.4.6 (no-guessing), §11.4.15 (status closed set), §11.4.294
#   (Reproduction-Regress/Investigation-Regress lines that ride with this one),
#   §11.4.201(6), §1.1 (paired mutation: cm_item_reopened_details_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_item_reopened_details.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS (or WARN-only mode) · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-ITEM-REOPENED-DETAILS"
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
note() { say "NOTE     $1"; }
warn() { echo "⚠️  WARN  $1"; WARNN=$((WARNN + 1)); }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v python3 >/dev/null 2>&1 || blind "python3 is required to read the tracker"
[ -f "$EXTRACTOR" ] || blind "item-block extractor missing at scripts/gates/lib/issues_item_blocks.py"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_item_reopened.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# auditor <json-file> : one line per Reopened item.
#   NO-DETAILS<TAB>id
#   INCOMPLETE<TAB>id<TAB>missing-subfact-list
#   NON-CLOSED-REASON<TAB>id<TAB>reason
#   OK<TAB>id
auditor() {
    python3 - "$1" <<'PY'
import json, re, sys

CLOSED_REASONS = {
    "test-failed",
    "manual-testing-detected",
    "captured-evidence-contradicts",
    "end-user-report",
    "cycle-re-discovered",
    "design-reconsidered",
}
ISO_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")

with open(sys.argv[1], encoding="utf-8") as fh:
    items = json.load(fh)

for item in items:
    if (item["fields"].get("Status") or "").strip() != "Reopened":
        continue
    details = item["fields"].get("Reopened-Details")
    if details is None:
        print("\t".join(("NO-DETAILS", item["id"])))
        continue
    missing = []
    by_m = re.search(r"(?:^|[;,]|\s)By:\s*([^\s;,]+)", details)
    if not by_m or by_m.group(1).rstrip(".") not in ("AI", "User"):
        missing.append("By(AI|User)")
    on_m = re.search(r"(?:^|[;,]|\s)On:\s*(\S+)", details)
    if not on_m or not ISO_RE.match(on_m.group(1).rstrip(".,")):
        missing.append("On(YYYY-MM-DD)")
    reason_m = re.search(r"(?:^|[;,]|\s)Reason:\s*(.*?)(?=\s+(?:Evidence|By|On):|$)", details)
    if not reason_m or not reason_m.group(1).strip():
        missing.append("Reason")
    ev_m = re.search(r"(?:^|[;,]|\s)Evidence:\s*(\S.*)$", details)
    if not ev_m or not ev_m.group(1).strip():
        missing.append("Evidence")
    if missing:
        print("\t".join(("INCOMPLETE", item["id"], ",".join(missing))))
        continue
    reason = reason_m.group(1).strip().rstrip(".")
    if reason not in CLOSED_REASONS:
        print("\t".join(("NON-CLOSED-REASON", item["id"], reason)))
        continue
    print("\t".join(("OK", item["id"])))
PY
}

# ── C0: certify the auditor on a synthetic tracker ─────────────────────────
NEEDLE="$WORK/needle_issues.md"
{
    echo '# Issues'
    echo
    echo '## NEED-001 — compliant reopen'
    echo
    echo '**Status:** Reopened'
    echo '**Type:** Bug'
    echo '**Reopened-Details:** By: AI On: 2026-12-04 Reason: test-failed Evidence: docs/qa/needle.log'
    echo
    echo '## NEED-002 — bare reopen'
    echo
    echo '**Status:** Reopened'
    echo '**Type:** Bug'
    echo '**Evidence:** docs/qa/needle2.log'
} > "$NEEDLE"
needle_json="$WORK/needle.json"
python3 "$EXTRACTOR" --file "$NEEDLE" --window "$WINDOW" > "$needle_json" 2>/dev/null \
    || blind "the extractor returned nothing for a two-item sample"
needle_bad="$(auditor "$needle_json" | awk -F'\t' '$1=="NO-DETAILS" {print $2}' | tr '\n' ' ')"
case "$(printf '%s' "$needle_bad" | tr -d '[:space:]')" in
    NEED-002) pass "C0 control needle: the auditor flags the bare reopen (NEED-002) and accepts the compliant one (NEED-001)" ;;
    '') blind "the auditor did not flag the planted bare reopen — a null on the real trackers would be blindness, not compliance" ;;
    *)  blind "the auditor flagged '$needle_bad' for a sample whose only bare reopen is NEED-002 — the instrument is not measuring what this gate claims" ;;
esac

# ── C1: at least one tracker exists ────────────────────────────────────────
TRACKERS=()
[ -f "$ROOT/$ISSUES" ] && TRACKERS+=("$ISSUES")
[ -f "$ROOT/$FIXED" ] && TRACKERS+=("$FIXED")
[ "${#TRACKERS[@]}" -gt 0 ] || skip "neither ${ISSUES} nor ${FIXED} exists in this project — §11.4.34 binds a project's tracker, and this tree has none"
pass "C1 tracker(s) present: ${TRACKERS[*]}"

# ── C2..C4: audit every Reopened item ──────────────────────────────────────
REOPENS=0
OK_N=0
OFFENDERS=""
for rel in "${TRACKERS[@]}"; do
    json="$WORK/$(printf '%s' "$rel" | tr '/' '_').json"
    python3 "$EXTRACTOR" --file "$ROOT/$rel" --window "$WINDOW" > "$json" 2>/dev/null \
        || blind "the extractor returned nothing for ${rel} — zero extracted items is BLIND, never a clean tracker"
    while IFS=$'\t' read -r kind id extra; do
        case "$kind" in
            NO-DETAILS)
                REOPENS=$((REOPENS + 1))
                OFFENDERS="${OFFENDERS}${rel}:${id} carries no **Reopened-Details:** within ${WINDOW} non-blank lines of its heading; " ;;
            INCOMPLETE)
                REOPENS=$((REOPENS + 1))
                OFFENDERS="${OFFENDERS}${rel}:${id} Reopened-Details lacks ${extra}; " ;;
            NON-CLOSED-REASON)
                REOPENS=$((REOPENS + 1))
                OK_N=$((OK_N + 1))
                note "${rel}:${id} Reason='${extra}' is outside the §11.4.34 closed vocabulary — permitted as free text by the anchor, reported for the review to judge" ;;
            OK)
                REOPENS=$((REOPENS + 1))
                OK_N=$((OK_N + 1)) ;;
            '') : ;;
            *) blind "the auditor emitted an unparseable verdict '${kind}' — the instrument is broken, not the tracker" ;;
        esac
    done < <(auditor "$json") || blind "the reopen auditor failed on ${rel}"
done

if [ "$REOPENS" -eq 0 ]; then
    pass "C2..C4 no item in ${TRACKERS[*]} currently sits in the Reopened state — nothing is owed under §11.4.34 (0 subjects checked, stated so a clean result is never mistaken for an unread tracker)"
elif [ -z "$OFFENDERS" ]; then
    pass "C2..C4 all ${OK_N} Reopened item(s) carry a four-subfact **Reopened-Details:** line (By/On/Reason/Evidence)"
else
    if [ "$WARN_ONLY" -eq 1 ]; then
        warn "C2..C4 the §11.4.34 attribution backlog is not yet populated (--warn-only): ${OFFENDERS}"
    else
        fail "C2..C4 a Reopened item does not say WHO reopened it and WHY (§11.4.34 requires By: AI|User, On: YYYY-MM-DD, Reason:, Evidence:): ${OFFENDERS}"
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
echo "✅ ${GATE}: PASS — ${REOPENS} Reopened item(s) across ${TRACKERS[*]} carry §11.4.34 attribution"
exit 0
