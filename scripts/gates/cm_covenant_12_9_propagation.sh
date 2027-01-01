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
#   Anchor numbers are matched WHOLE — `§12.9` is not found inside `§12.90` or `§12.9zzz`, and
#   `§12.6` is not found inside `§12.61` (§11.4.227(B): a sub-anchor never prefix-matches its parent).
#   A substring match reports propagation that does not exist AND refuses a carrier that names only
#   §12.61/§12.111/§12.121; both directions are measured by the paired mutation test.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_covenant_12_9_propagation.sh [--root DIR] [--quiet]
#   exit 0 PASS · 1 FAIL · 2 configuration error (the gate could not run: no readable
#   Constitution.md, or a carrier that exists but cannot be read)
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
        -h | --help) sed -n '2,41p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'cm_covenant_12_9_propagation: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
FAILED=0
CONFIG=0
fail() { printf 'FAIL  %s\n' "$*" >&2; FAILED=1; }
config_error() { printf 'CONFIGURATION  %s\n' "$*" >&2; CONFIG=1; }

CANON="$ROOT/Constitution.md"
# A file the gate cannot open is not a file with zero matches: exit 2 is "the gate could not run",
# and a fabricated "$n x duplicated" diagnosis from an unreadable canon is a §11.4.6 bluff.
[ -e "$CANON" ] || { printf 'cm_covenant_12_9_propagation: no Constitution.md under %s\n' "$ROOT" >&2; exit 2; }
[ -r "$CANON" ] || { printf 'cm_covenant_12_9_propagation: CONFIGURATION — Constitution.md under %s exists but cannot be read\n' "$ROOT" >&2; exit 2; }

# The anchor numbers are matched WHOLE. `([^[:alnum:]]|$)` is the boundary: §12.9 must be followed
# by a non-ALPHANUMERIC character or end-of-line, so §12.90 is a different anchor, §12.9zzz is not
# this anchor at all, and §12.61 is not §12.6 (a non-digit-only boundary would still swallow
# §12.9zzz — measured 2026-12-04).
BLOCK_RE='^###[[:space:]]+§12\.9([^[:alnum:]]|$)'
RE_6='§12\.6([^[:alnum:]]|$)'
RE_11='§12\.11([^[:alnum:]]|$)'
RE_12='§12\.12([^[:alnum:]]|$)'
RE_9='§12\.9([^[:alnum:]]|$)'

# _axis_state FILE REGEX -> prints match | nomatch | unreadable
# `grep -q` alone folds "cannot read" (exit 2) into "no match" (exit 1) — a carrier the gate could
# not read would then be reported as a carrier that omits the axis, and an unreadable carrier is
# indistinguishable from one without §12.9. The three states are kept apart on purpose.
_axis_state() {
    local p="$1" re="$2" rc
    grep -Eq -- "$re" "$p" 2>/dev/null
    rc=$?
    case "$rc" in
        0) printf 'match\n' ;;
        1) printf 'nomatch\n' ;;
        *) printf 'unreadable\n' ;;
    esac
}

n_block="$(grep -cE -- "$BLOCK_RE" "$CANON" 2>/dev/null)"; grep_rc=$?
case "$grep_rc" in
    0) : ;;
    1) n_block=0 ;;                                      # grep -c: exit 1 == zero matches, a measurement
    *) printf 'cm_covenant_12_9_propagation: CONFIGURATION — grep could not read %s (exit %s): the §12.9 block-start count is UNKNOWN, not zero\n' "$CANON" "$grep_rc" >&2
       exit 2 ;;
esac
case "$n_block" in
    1) say "canon: §12.9 block-start present exactly once" ;;
    0) fail "canon: §12.9 has no normative block — the anchor other documents cite does not exist" ;;
    ''|*[!0-9]*) fail "canon: §12.9 block-start count is not a number ([$n_block]) — the count itself is broken" ;;
    *) fail "canon: §12.9 block-start occurs ${n_block}x — duplicated anchor text" ;;
esac

carriers=0; skips=0
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/lib/carrier_body.sh"
for f in AGENTS.md CLAUDE.md QWEN.md GEMINI.md; do
    p="$(carrier_body "$ROOT" "$f")" || { config_error "carrier $f full text cannot be resolved"; continue; }
    [ -e "$p" ] || { say "skip (absent): $f"; continue; }
    if [ ! -r "$p" ]; then
        config_error "carrier $f exists but cannot be read — its axis list is UNKNOWN, not empty"
        continue
    fi
    st_6="$(_axis_state "$p" "$RE_6")"
    st_11="$(_axis_state "$p" "$RE_11")"
    st_12="$(_axis_state "$p" "$RE_12")"
    st_9="$(_axis_state "$p" "$RE_9")"
    case "$st_6$st_11$st_12$st_9" in
        *unreadable*)
            config_error "carrier $f could not be scanned (grep failed on it) — its axis list is UNKNOWN, not empty"
            continue ;;
    esac
    if [ "$st_6" = match ] && [ "$st_11" = match ] && [ "$st_12" = match ]; then
        carriers=$((carriers + 1))
        if [ "$st_9" = match ]; then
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
# A configuration error outranks both: if the gate could not read its input, no verdict about propagation
# is a measurement (§11.4.201(6) — a null from a blind instrument is not evidence).
if [ "$CONFIG" -ne 0 ]; then
    printf 'CM-COVENANT-12-9-PROPAGATION: FAIL (configuration) — the gate could not read its inputs; see the CONFIGURATION lines above.\n'
    exit 2
fi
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
