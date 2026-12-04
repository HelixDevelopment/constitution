#!/usr/bin/env bash
# cm_covenant_12_9_propagation.sh — CM-COVENANT-12-9-PROPAGATION gate (§12.9).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §12.9 is the DISK axis of §12. A carrier that enumerates the §12 exhaustion axes (§12.6 memory,
# §12.11 build parallelism, §12.12 threads) but omits §12.9 is propagating an INCOMPLETE axis list —
# an agent reading only that carrier would check memory, threads and parallelism and never check disk,
# which is exactly how the 2026-12-03 host filled its root filesystem. This gate enforces that the axis
# list travels whole.
#
#   It is deliberately NOT part of the 11.4 propagation-wrapper family: that generator hardcodes an
#   `11.4.` anchor prefix and would emit a malformed `cm_covenant_114_12.9_propagation.sh` (measured
#   2026-12-04). §12 is a different section, so this gate states its own (small) rule.
#
# ── What it checks ──────────────────────────────────────────────────────────
#   For every governance carrier (AGENTS.md, CLAUDE.md, QWEN.md, GEMINI.md):
#     * if the carrier enumerates §12.6 AND §12.11 AND §12.12, it MUST also mention §12.9
#     * a carrier that does not enumerate the axes is not a carrier for this rule (honest SKIP, never
#       a failure — §11.4.201(1): a guard must not refuse work the rule does not reach)
#   Plus: the §12.9 normative block exists exactly once in Constitution.md.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_covenant_12_9_propagation.sh [--root DIR] [--quiet]
#   exit 0 PASS · 1 FAIL · 2 configuration error
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, grep. Parses under bash -n.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   Constitution.md §12.9; docs/scripts/cm_covenant_12_9_propagation.md;
#   scripts/gates/cm_covenant_12_9_propagation_mutation_test.sh (§1.1);
#   §11.4.227(B) (block-start integrity), §11.4.157 (lockstep carriers), §11.4.201.
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) shift; ROOT="${1:?--root needs a value}" ;;
        --quiet) QUIET=1 ;;
        -h | --help) sed -n '2,32p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'cm_covenant_12_9_propagation: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
FAILED=0
fail() { printf 'FAIL  %s\n' "$*" >&2; FAILED=1; }

CANON="$ROOT/Constitution.md"
[ -f "$CANON" ] || { printf 'cm_covenant_12_9_propagation: no Constitution.md under %s\n' "$ROOT" >&2; exit 2; }

n_block="$(grep -c '^### §12\.9 ' "$CANON" 2>/dev/null || true)"
case "$n_block" in
    1) say "canon: §12.9 block-start present exactly once" ;;
    0) fail "canon: §12.9 has no normative block — the anchor other documents cite does not exist" ;;
    *) fail "canon: §12.9 block-start occurs ${n_block}x — duplicated anchor text" ;;
esac

carriers=0; skips=0
for f in AGENTS.md CLAUDE.md QWEN.md GEMINI.md; do
    p="$ROOT/$f"
    [ -f "$p" ] || { say "skip (absent): $f"; continue; }
    has_6=0; has_11=0; has_12=0; has_9=0
    grep -q '§12\.6' "$p" 2>/dev/null && has_6=1
    grep -q '§12\.11' "$p" 2>/dev/null && has_11=1
    grep -q '§12\.12' "$p" 2>/dev/null && has_12=1
    grep -q '§12\.9' "$p" 2>/dev/null && has_9=1
    if [ "$has_6" = 1 ] && [ "$has_11" = 1 ] && [ "$has_12" = 1 ]; then
        carriers=$((carriers + 1))
        if [ "$has_9" = 1 ]; then
            say "carrier propagates §12.9: $f"
        else
            fail "carrier $f enumerates §12.6/§12.11/§12.12 but NEVER mentions §12.9 — the DISK axis is missing from it"
        fi
    else
        skips=$((skips + 1))
        say "not a carrier for this rule (does not enumerate all three axes): $f"
    fi
done

# A canon failure decides the verdict REGARDLESS of how many carriers exist: the "nothing to reach" shortcut
# below once ran BEFORE this check and reported PASS on a tree with no §12.9 block at all. The paired mutation
# test caught it (two mutations survived) — which is the point of pairing a gate with one.
if [ "$FAILED" -ne 0 ]; then
    printf 'CM-COVENANT-12-9-PROPAGATION: FAIL — see the FAIL lines above.\n'
    exit 1
fi
if [ "$carriers" -eq 0 ]; then
    printf 'CM-COVENANT-12-9-PROPAGATION: PASS (canon ok; no carrier enumerates the §12 axes — nothing for this rule to reach, %s skipped)\n' "$skips"
    exit 0
fi
printf 'CM-COVENANT-12-9-PROPAGATION: PASS — %s carrier(s) propagate the §12.9 axis (%s not applicable).\n' "$carriers" "$skips"
exit 0
