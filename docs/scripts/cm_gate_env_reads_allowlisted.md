# cm_gate_env_reads_allowlisted.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:56:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts that **no gate verdict can be changed by an ambient environment variable**. Every environment variable
read by a verdict-bearing gate (`scripts/gates/cm_*.sh`, excluding `*_mutation_test.sh` and `*_selftest.sh`) — and
by every library those gates source — must be either

1. routed through `scripts/lib/gate_env_override.sh` (`cm_gate_env_set`, honoured only under `HELIX_TEST_MODE=1`,
   a path under the temp root, or a trusted production path), **or**
2. listed in `config/gate_env_allowlist.tsv` with a kind from a closed set and a written justification.

Anchors: **§11.4.201(6)–(8)**, **§11.4.273** (a measurement is not evidence until the instrument is proven), and
**§11.4.276 round 8**. A gate whose verdict an unrelated exported variable can flip is not a gate; it is a
configuration surface wearing a verdict.

## Prerequisites
- `bash`, `python3`, `grep`, `awk`.
- `scripts/gates/lib/gate_env_census.py` — the static census instrument.
- `scripts/gates/fixtures/gate_env_census/needle/scripts/gates/needle_gate.sh` — the **control-needle** file.
- `config/gate_env_allowlist.tsv` — the reviewed allowlist (`--allowlist` overrides).
- A tree to census (`--root`).
- No network, no privileges. Read-only.

## Usage examples
```bash
# census the repository this gate lives in, using its default allowlist
bash scripts/gates/cm_gate_env_reads_allowlisted.sh

# census a different checkout, and name the allowlist explicitly
bash scripts/gates/cm_gate_env_reads_allowlisted.sh --root /path/to/repo \
  --allowlist /path/to/repo/config/gate_env_allowlist.tsv

# print the header
bash scripts/gates/cm_gate_env_reads_allowlisted.sh -h
```
**There is no `--quiet` flag.** Passing one is rejected as `unknown argument: --quiet` and reported as BLIND
(exit `2`) — verified, not assumed.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every environment read is guarded or allowlisted, and no allowlist row is stale. |
| `1` | FAIL — an uncovered read, or a stale allowlist row (a row for a variable no gate reads any more). |
| `2` | BLIND / configuration error — a blind control needle, zero census rows over the real gates, an unreadable allowlist, or a bad argument. |

Every run prints exactly one machine-readable line: `VERDICT: <PASS|FAIL|BLIND> CM-GATE-ENV-READS-ALLOWLISTED: ...`.

## Edge cases
- **Blind needle** (the control needle's expected rows are not all found) → BLIND, never PASS. The instrument is
  proven able to see before its census of the real gates is believed (§11.4.273).
- **Zero census rows over the real gates** → BLIND. Silence from a broken census is not a clean bill of health.
- **Unreadable allowlist** → BLIND (`§11.4.252` fail-closed).
- **A stale allowlist row** → FAIL, named, so the allowlist cannot quietly accumulate permissions for variables
  nothing reads.
- **Nested gate directories are NOT enumerated**: `scripts/gates/*/cm_*.sh` is out of scope. This is a stated
  tripwire boundary, not an oversight.
- **BEST-EFFORT TRIPWIRE, NOT A PROOF.** The header lists documented residual gaps: `declare -n` namerefs,
  `declare | grep` dumps beyond the listed forms, `bash -c '...$X'` strings, `python getattr(os,"environ")`,
  `posix.environ`, `ruby ENV[]`, child-process inheritance, `PATH`/`HOME` (exempt), and `JEV_GATE_TIMEOUT=0`
  (which disables a timeout). `[ -v X ]`, `test -v X` and `printenv "$n"` **are** detected.

## Internal behaviour
1. Runs the census instrument over the control-needle fixture. Every expected needle row must appear (positive
   control) and the assigned-then-read names and the fabricated names must NOT appear (negative controls).
2. Runs the same instrument over the real gate set plus the libraries they source.
3. Classifies each read: routed through `gate_env_override.sh`, allowlisted, exempt (`PATH`/`HOME`), or uncovered.
4. Cross-checks the allowlist for rows whose variable no gate reads any more (stale).
5. Prints one `UNCOVERED`/`STALE` line per finding, then the single `VERDICT:` line.

## Paired mutation
`scripts/gates/cm_gate_env_reads_allowlisted_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It introduces an unguarded read in a fixture gate and removes a needle row to prove the
gate FAILs on the first and goes BLIND on the second — i.e. that neither the census nor the needle is decorative.

## Related scripts
- `scripts/gates/lib/gate_env_census.py` — the static instrument; its header is the authoritative list of forms
  detected and forms missed.
- `scripts/lib/gate_env_override.sh` — `cm_gate_env_set`: the sanctioned override path.
- `config/gate_env_allowlist.tsv` — the reviewed, closed-vocabulary allowlist.
- `scripts/gates/fixtures/gate_env_census/needle/scripts/gates/needle_gate.sh` — the control needle.
- `scripts/gates/cm_control_needle_required.sh` — the general "a null needs a control needle" rule.
- `Constitution.md` §11.4.201, §11.4.273, §11.4.276 — the anchors.

## Last verified
2026-12-04T18:56:30Z — `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` → exit `1` on this checkout, with
two genuine uncovered reads in a gate file:

```text
CM-GATE-ENV-READS-ALLOWLISTED: UNCOVERED scripts/gates/cm_script_docs_ratchet.sh:456 measured_on (read-before-assign): route it through cm_gate_env_set or add an allowlist row
VERDICT: FAIL CM-GATE-ENV-READS-ALLOWLISTED: gates=207 reads=183 guarded=56 allowlisted=125 uncovered=2 stale=0 needle=ok
```

That FAIL is a finding about `cm_script_docs_ratchet.sh`, not about this gate: the needle proves the instrument
works, so the two uncovered reads are real.
