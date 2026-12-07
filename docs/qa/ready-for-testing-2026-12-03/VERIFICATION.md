# Verification evidence — two "Ready for testing" items verified on the current tree

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-04T01:00:00Z |
| Status | active |
| Items | CON-023, CON-144 |
| Tree | `main` after `ddd8ffaf` |
| Method | run the exact artefact each item names, on the current tree |

## Table of contents

- [CON-023 — `test_gate_env_overrides_guarded.sh` reported 116 passed / 1 failed](#con-023-test_gate_env_overrides_guardedsh-reported-116-passed-1-failed)
- [CON-144 — `CM-GATE-ENV-READS-ALLOWLISTED` failed on main with "BLK read-before-assign"](#con-144-cm-gate-env-reads-allowlisted-failed-on-main-with-blk-read-before-assign)
- [Honest limits](#honest-limits)


## CON-023 — `test_gate_env_overrides_guarded.sh` reported 116 passed / 1 failed

```
$ bash tests/gates/test_gate_env_overrides_guarded.sh
…
PASS cm_gate_env_set with --test-root as the last argument returns promptly with the default (no infinite loop)
PASS cm_gate_env_set with --trusted as the last argument returns promptly with the default (no infinite loop)
== 117 passed, 0 failed ==
rc=0
```

The failure the item recorded is gone and the suite has one more check than before (117 vs 116+1), so this is a
real pass rather than the failing case having been deleted. Verified directly; no code change in this cycle.

## CON-144 — `CM-GATE-ENV-READS-ALLOWLISTED` failed on main with "BLK read-before-assign"

```
$ bash scripts/gates/cm_gate_env_reads_allowlisted.sh
VERDICT: PASS CM-GATE-ENV-READS-ALLOWLISTED: gates=203 reads=177 guarded=56 allowlisted=121
        uncovered=0 stale=0 needle=ok
$ bash scripts/gates/cm_gate_env_reads_allowlisted.sh | grep -iE 'BLK|read-before-assign'
   (no output)
```

Resolved by this cycle's CON-631 work (the two remaining uncovered reads were dispositioned — one code fix onto
`cm_gate_env_set`, one reasoned allowlist row). The gate now passes with no `BLK` findings of any kind, and the
control needle is `ok`, so the zero is a measurement rather than a blind reading.

## Honest limits

- CON-023's pass is a single run; the item did not claim flakiness, and §11.4.50's N-iteration rule applies to
  verdicts used as release evidence. Both of these are inputs to a release, not the release decision itself, and
  the §11.4.40 retest re-runs them.
- CON-144's closure rests on the gate's own output; the `BLK` class is reported by the same instrument, so a
  defect in that instrument would hide a defect in what it checks. The gate ships golden fixtures and a paired
  mutation test, which is the mitigation available.
