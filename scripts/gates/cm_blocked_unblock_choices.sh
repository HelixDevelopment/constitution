#!/usr/bin/env bash
# cm_blocked_unblock_choices.sh — CM-BLOCKED-UNBLOCK-CHOICES gate (§11.4.21 —
# `Operator-blocked` is a LAST-RESORT status: every item carrying it MUST state
# WHAT is blocked, WHY each alternative was exhausted, WHO can unblock it, and an
# UNBLOCK CONDITION that names at least TWO concrete choices, so the operator is
# asked a decidable question instead of being handed a dead end).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.21's failure mode is an item parked as `Operator-blocked` with no
# actionable path: the operator cannot answer it, so it sits forever while the
# tracker believes the work is honestly parked. The anchor already requires the
# four sub-facts in `**Operator-Block-Details:**`; nothing checked them, so a
# detail line with a WHAT and a WHY but no choices passed as complete.
#
# This gate asserts, for every `**Status:** Operator-blocked` item in
# docs/Issues.md:
#   1. an `**Operator-Block-Details:**` line exists within 8 non-blank lines of
#      the heading (the anchor's own proximity rule);
#   2. that line carries all four sub-facts: WHAT:, WHY:, UNBLOCK:, WHO:;
#   3. the UNBLOCK field names at least TWO distinct enumerated choices
#      (`[A]` … `[B]` …), so the operator has a decision to make rather than a
#      condition to invent (a single choice or none is a dead end);
#   4. WHO names an actor (non-empty after the `WHO:` label).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_blocked_unblock_choices.sh [--root <dir>]
#     --root <dir>   project root to inspect (default: two levels above this file)
#     -h|--help      print this header
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS banner with the blocked-item count and the minimum choice count seen; on
#   FAIL the offending item heading with the unmet sub-fact.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, awk. Parses clean under `bash -n`.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS — every blocked item carries a complete, decidable unblock offer.
#   1 FAIL — at least one blocked item is a dead end.
#   2 BLIND — docs/Issues.md is unreadable, or the control needle (a known-present
#              `**Status:**` line) was not seen (never PASS).
#   3 SKIP — docs/Issues.md is absent, or it carries no `Operator-blocked` item
#              (latent binding, §11.4.96 — never PASS).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.21 (this gate's mandate: operator-blocked status + self-resolution
#   exhaustion + the four sub-facts), §11.4.15 (status vocabulary), §11.4.34
#   (the sibling `Reopened-Details` attribution rule), §11.4.66 (asking the
#   operator a decidable question), §11.4.101 (autonomous decision when asking is
#   impossible), §11.4.201(7)(b) (control needle), §1.1 (paired mutation test
#   cm_blocked_unblock_choices_mutation_test.sh).
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-BLOCKED-UNBLOCK-CHOICES"
ANCHOR="11.4.21"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        -h|--help) sed -n '1,55p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

issues="${root}/docs/Issues.md"
if [ ! -f "$issues" ]; then
    echo "${GATE}: SKIP — no docs/Issues.md; this project declares no open-work tracker (§${ANCHOR} latent binding, never PASS)"
    exit 3
fi
[ -r "$issues" ] || { echo "${GATE}: BLIND — ${issues} is unreadable" >&2; exit 2; }

# ---- control needle (§11.4.201(7)(b)): the reader must SEE a known-present
# status line before a "no blocked item" verdict is believed.
if ! grep -qE '^\*\*Status:\*\*' "$issues"; then
    echo "${GATE}: BLIND — control needle found no '**Status:**' line in docs/Issues.md; an empty verdict would be a FALSE-NULL (§11.4.201(6))" >&2
    exit 2
fi
if grep -qF 'Operator-blocked-ZZ-NEEDLE' "$issues"; then
    echo "${GATE}: BLIND — negative control 'Operator-blocked-ZZ-NEEDLE' matched; the reader is too broad to certify anything" >&2
    exit 2
fi

blocked_lines="$(grep -nE '^\*\*Status:\*\*[[:space:]]*Operator-blocked' "$issues" | cut -d: -f1)"
if [ -z "$blocked_lines" ]; then
    echo "${GATE}: SKIP — docs/Issues.md carries no Operator-blocked item; nothing to check (§${ANCHOR})"
    exit 3
fi

total=0
fails=0
min_choices=99

for ln in $blocked_lines; do
    total=$((total + 1))
    # heading = nearest preceding '## ' line
    heading="$(awk -v n="$ln" 'NR<=n && /^## /{h=$0} END{print h}' "$issues")"
    [ -n "$heading" ] || heading="(heading above line ${ln})"

    # window: the next 8 NON-BLANK lines after the status line
    details="$(awk -v n="$ln" 'NR>n { if ($0 ~ /^[[:space:]]*$/) next; c++; if (c>8) exit; print }' "$issues" | grep -m1 'Operator-Block-Details:' || true)"

    if [ -z "$details" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL — ${heading}: no **Operator-Block-Details:** within 8 non-blank lines of the status; §${ANCHOR} requires WHAT / WHY / UNBLOCK / WHO on the item itself"
        continue
    fi

    missing=""
    for field in 'WHAT:' 'WHY:' 'UNBLOCK:' 'WHO:'; do
        case "$details" in
            *"$field"*) : ;;
            *) missing="${missing} ${field}" ;;
        esac
    done
    if [ -n "$missing" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL — ${heading}: Operator-Block-Details lacks${missing}; an unblock offer missing a sub-fact is not a decidable question (§${ANCHOR})"
        continue
    fi

    # at least two enumerated choices
    choices="$(printf '%s' "$details" | grep -oE '\[[A-Z]\]' | sort -u | tr -d '[]' | tr -d '\n')"
    n_choices=$(printf '%s' "$choices" | sed 's/./& /g' | wc -w)
    if [ "$n_choices" -lt 2 ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL — ${heading}: the UNBLOCK field names ${n_choices} enumerated choice(s); §${ANCHOR} requires at least TWO concrete choices ([A] … [B] …), else the operator is asked to invent the options"
        continue
    fi
    [ "$n_choices" -lt "$min_choices" ] && min_choices=$n_choices

    who="$(printf '%s' "$details" | sed 's/.*WHO:[[:space:]]*//' | cut -c1-40)"
    case "$who" in ''|' ') fails=$((fails + 1)); echo "${GATE}: FAIL — ${heading}: WHO is empty; the block has no owner to ask (§${ANCHOR})" ;; esac
done

echo "${GATE}: blocked items — ${total} Operator-blocked item(s) examined"
if [ "$fails" -ne 0 ]; then
    echo "${GATE}: FAIL — ${fails} of ${total} blocked item(s) hand the operator a dead end; §${ANCHOR} makes Operator-blocked the LAST resort, so every one must offer a decidable choice" >&2
    exit 1
fi

echo "${GATE}: PASS — all ${total} Operator-blocked item(s) carry WHAT / WHY / UNBLOCK / WHO and name at least ${min_choices} concrete choices, so each is a decidable operator question (§${ANCHOR})"
exit 0
