#!/usr/bin/env bash
# Purpose:  THE SEAM that stops a broken findings sweep from being believed.
#
#           Runs `scripts/audit/zero_findings_sweep.sh --selftest` and fails if the
#           sweep cannot tell a clean tree from a dirty one.
#
#           ROOT CAUSE this exists (measured 2026-12-06,
#           docs/research/root_cause_mistake_pattern.md addendum 2): an agent
#           rewrote the sweep's danger_zone detector. The result was
#           syntactically valid (`bash -n` passed), exited 2 with ZERO findings
#           and an 'Is a directory' runtime error, and after a partial restore
#           ran but FAILED its own --selftest ("negative_control expected 0
#           findings, got 9"). Nothing caught it: the selftest existed, was
#           correct, and NO SEAM RAN IT.
#
#           Every number in this project — CODE_TOTAL, gap, weak_spot,
#           danger_zone, the monotone ratchet, the release readout — is computed
#           by that one script. A broken sweep does not fail loudly; it reports a
#           SMALLER number, which reads as progress. Zero findings is the most
#           dangerous output it can produce, because it looks like success. That
#           is the §11.4.240 producer=verifier collapse at the measurement layer:
#           the instrument measuring the project was editable by the process it
#           measures, with no integrity gate on the edit.
#
# Usage:    scripts/gates/cm_zero_findings_sweep_selftest.sh [--root DIR] [--sweep PATH]
# Inputs:   --root DIR    project root (default: repo root of this script)
#           --sweep PATH  the findings sweep to test (default: <root>/scripts/audit/
#                         zero_findings_sweep.sh)
#           SWEEP_PATH    environment form of --sweep
#
#           UNIVERSALITY (§11.4.17): this gate ships in the constitution submodule
#           and is inherited BY REFERENCE, so it must work out of the box for EVERY
#           consuming project. The sweep path is therefore CONSUMER DATA, never a
#           hardcoded literal: a consumer whose sweep lives elsewhere sets
#           SWEEP_PATH (or passes --sweep) and the gate works unchanged. The
#           default is the conventional path, which the constitution's own layout
#           uses; it is a default, not an assumption.
# Outputs:  VERDICT: PASS | FAIL | BLIND on stdout; reasons on stderr.
# Exit:     0 PASS — the sweep distinguishes clean from dirty.
#           1 FAIL — the sweep is broken; do NOT trust any number it prints.
#           2 BLIND — the sweep or the selftest could not be resolved/run.
# Side-effects: none (the sweep's --selftest uses its own temp dirs).
# Dependencies: bash 4+, the sweep script.
# Cross-references: §11.4.240, §11.4.201(6), §11.4.107(10), §11.4.205,
#           §11.4.32, docs/research/root_cause_mistake_pattern.md
# Last verified: 2026-12-06
set -uo pipefail

GATE="CM-ZERO-FINDINGS-SWEEP-SELFTEST"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SWEEP=""

while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="${2:?--root needs a value}"; shift 2 ;;
    --sweep) SWEEP_ARG="${2:?--sweep needs a value}"; shift 2 ;;
    -h|--help) sed -n '2,40p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf '%s: unknown argument %q\n' "$GATE" "$1" >&2; exit 2 ;;
  esac
done

SWEEP="${SWEEP_ARG:-${SWEEP_PATH:-$ROOT/scripts/audit/zero_findings_sweep.sh}}"

# BLIND is not PASS: an absent sweep means the measurement surface is gone,
# which is strictly worse than a failing one.
if [ ! -f "$SWEEP" ]; then
  printf '%s: BLIND — sweep not found at %s\n' "$GATE" "$SWEEP" >&2
  printf 'VERDICT: BLIND\n'
  exit 2
fi
if ! bash -n "$SWEEP" 2>/dev/null; then
  printf '%s: FAIL — the sweep is not even syntactically valid\n' "$GATE" >&2
  bash -n "$SWEEP" 2>&1 | head -3 | sed 's/^/    /' >&2
  printf 'VERDICT: FAIL\n'
  exit 1
fi

# Capture the selftest's own output so a failure can quote WHY, not just that
# it failed. A bare non-zero exit is not diagnosable (§11.4.6).
out="$(timeout 300 bash "$SWEEP" --selftest 2>&1)"; rc=$?

if [ "$rc" -eq 124 ]; then
  printf '%s: BLIND — the sweep selftest did not finish within 300s\n' "$GATE" >&2
  printf 'VERDICT: BLIND\n'
  exit 2
fi

if [ "$rc" -ne 0 ]; then
  printf '%s: FAIL — the sweep cannot distinguish clean from dirty; every number it prints is untrustworthy\n' "$GATE" >&2
  printf '%s\n' "$out" | grep -iE 'selftest|FAIL|expected|golden' | head -8 | sed 's/^/    /' >&2
  printf 'VERDICT: FAIL\n'
  exit 1
fi

# A selftest that "passes" while emitting no recognisable verdict is indistinguishable
# from a broken one that exits 0 — refuse to read silence as success (§11.4.201(6)).
if ! printf '%s' "$out" | grep -qiE 'selftest|golden|OK|PASS'; then
  printf '%s: BLIND — selftest exited 0 but printed no recognisable verdict (silence is not success)\n' "$GATE" >&2
  printf 'VERDICT: BLIND\n'
  exit 2
fi

printf '%s: the sweep distinguishes clean from dirty (golden-good, golden-bad, negative control all behaved)\n' "$GATE"
printf 'VERDICT: PASS\n'
exit 0
