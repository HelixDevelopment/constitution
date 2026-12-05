#!/usr/bin/env bash
# tests/extensions/test_relinked_counter_mutation.sh — paired §1.1 mutation test
# for the installer's `relinked=` metric (audit SC-08).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Proves tests/extensions/test_relinked_counter.sh is load-bearing: the mutant
#   below restores the EXACT pre-fix defect (a `relinked` result counted as an
#   install and the relinked counter never touched) in a temp copy of the
#   installer, and the counter suite must then FAIL. This is the mutant that
#   would have caught SC-08 on the day it landed.
#
# ── Method (§11.4.289) ──────────────────────────────────────────────────────
#   The REAL installer file is copied, mutated by an exact-string edit, and
#   driven through the REAL counter suite via INSTALLER_UNDER_TEST. Two
#   anti-tautology checks: the mutant MUST differ from the original, and MUST
#   still parse (`bash -n`) — a syntax break is not a kill.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/extensions/test_relinked_counter_mutation.sh [--quiet]
#   Exit 0 = the mutant was killed · 1 = it survived (the suite is not load-bearing).
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   One `mktemp -d` sandbox, removed by the EXIT trap. The real tree is never
#   mutated (§11.4.84).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 · §11.4.201(8) · §11.4.115(F) · §11.4.84 ·
#   subject: scripts/agent_extensions/install_agent_extensions.sh ·
#   suite: tests/extensions/test_relinked_counter.sh
# Classification: universal (§11.4.17).
# Last verified: 2026-12-05
set -uo pipefail
SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
INSTALLER="$REPO/scripts/agent_extensions/install_agent_extensions.sh"
SUITE="$SELF_DIR/test_relinked_counter.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"
[ -f "$INSTALLER" ] || { printf 'installer not found: %s\n' "$INSTALLER" >&2; exit 2; }
[ -f "$SUITE" ]     || { printf 'suite not found: %s\n' "$SUITE" >&2; exit 2; }

SB="$(mktemp -d "${TMPDIR:-/tmp}/relink-mut.XXXXXX")" || exit 2
SB="$(realpath -e "$SB")" || exit 2
export SAFE_RM_ALLOWED_ROOTS="$SB"
cleanup() { [ -d "$SB" ] && { chmod -R u+w "$SB" 2>/dev/null || true; safe_rm_rf "$SB"; }; }
trap cleanup EXIT

MUT="$SB/install_mut.sh"
FROM='        relinked)         N_RELINKED=$((N_RELINKED + 1)) ;;'
TO='        relinked)         N_INSTALLED=$((N_INSTALLED + 1)) ;;'

python3 - "$INSTALLER" "$MUT" "$FROM" "$TO" <<'PY' || { printf 'BROKEN: the mutation anchor is not unique in the installer\n'; exit 1; }
import sys
src, dst, frm, to = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(frm) != 1:
    print("anchor count=%d" % s.count(frm), file=sys.stderr)
    raise SystemExit(3)
open(dst, "w", encoding="utf-8").write(s.replace(frm, to))
PY
cmp -s "$INSTALLER" "$MUT" && { printf 'BROKEN: the mutant is byte-identical (a no-op proves nothing)\n'; exit 1; }
bash -n "$MUT" 2>/dev/null || { printf 'BROKEN: the mutant does not parse — a syntax break is not a kill\n'; exit 1; }

out=$(INSTALLER_UNDER_TEST="$MUT" bash "$SUITE" 2>&1); rc=$?
if [ "$rc" -ne 0 ]; then
    # ATTRIBUTION (§11.4.201(7)): the mutant is a copy OUTSIDE its tree, so
    # path-derived cases may also trip on that alone. A kill only counts when the
    # COUNTER's own case failed — otherwise a path artefact would be read as a
    # kill and the mutation test would prove nothing about the metric.
    if printf '%s\n' "$out" | grep -qE '^  FAIL C1 the relinked counter MOVED|^  FAIL C4 the deterministic summary counts the relink'; then
        [ "$QUIET" -eq 1 ] || printf '%s\n' "$out" | grep -E '^  FAIL' | head -4 | sed 's/^/  killed by: /'
        printf 'test_relinked_counter_mutation: mut=M1(pre-fix relinked mapping) KILLED by the counter case — the metric is load-bearing\n'
        printf 'RESULT: PASS\n'
        exit 0
    fi
    printf 'test_relinked_counter_mutation: INCONCLUSIVE — the suite failed, but NOT on a counter case; the kill is not attributable to the metric\n'
    printf '%s\n' "$out" | grep -E '^  FAIL' | head -6 | sed 's/^/  /'
    printf 'RESULT: FAIL\n'
    exit 1
fi
printf 'test_relinked_counter_mutation: mut=M1(pre-fix relinked mapping) SURVIVED — the suite passed with the defect restored\n'
printf 'RESULT: FAIL\n'
exit 1
