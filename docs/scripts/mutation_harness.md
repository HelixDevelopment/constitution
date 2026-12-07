# mechanical/mutation_harness.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Applies **one** named mutation to a **scratch copy** of a source tree, runs **one** test suite against it, reports
the pass/fail counts, restores, and proves the source tree is still byte-identical.

This is the §1.1 paired-mutation loop written down once: copy the tree → apply a one-line edit → run a suite → read
the summary → restore → verify the restore → compare counts. Every step is deterministic and decision-free, and the
loop was being executed by hand roughly thirty-five times in a single session, one tool call per step, with a fresh
chance of a transcription error at each one.

It does **not** decide whether a mutation is a *good* mutation, whether a gate is *genuine*, or whether coverage is
adequate (§11.4.274(d)). It reports what happened when a named edit met a named suite; reading that as evidence for
or against a claim is the agent's job, and this tool must never be cited as a verdict.

## Prerequisites
- `bash`, `md5sum`, `sed`, `find`, `sort`, `xargs`, `comm`, `timeout`, `mktemp`.
- A tree, and a **suite path relative to that tree**.
- Disk headroom for one full copy of the tree (`--tree .` on this repository copies the whole checkout).

## Usage examples
```bash
# BASELINE: no mutation, expect the suite green
bash scripts/mechanical/mutation_harness.sh --tree scripts/mechanical \
  --suite tests/test_mech_common.sh --name BASE

# MUTATION: delete the LC_ALL=C locale pin, expect the suite to go RED
bash scripts/mechanical/mutation_harness.sh --tree scripts/mechanical \
  --suite tests/test_mech_common.sh --name ANSI \
  --file lib/mech_common.sh --from 'LC_ALL=C sed' --to 'sed'

# keep the scratch dir for post-mortem, and strip credentials from the suite env
bash scripts/mechanical/mutation_harness.sh --tree scripts/mechanical \
  --suite tests/test_await_condition.sh --file await_condition.sh \
  --from '--timeout SECS' --to '--deadline SECS' \
  --unset API_TOKEN --keep --scratch /tmp/mut.XXXXXX
```

Flags: `--tree DIR`, `--suite REL`, `--name NAME`, `--file REL` + `--from LITERAL` + `--to LITERAL` (omit all three
for a baseline run), `--expect pass|fail`, `--env-knob NAME`, `--unset VAR`… (repeatable), `--timeout SECS`
(default `600`), `--scratch DIR`, `--keep`.

`--expect` defaults to `pass` for a baseline run and `fail` for a mutation run — because **a mutation that leaves a
suite green is the finding §1.1 hunts**.

## Output
```text
MUTATION <name>: EXPECTED-<PASS|FAIL> got <f> failed / <p> passed [OK|VIOLATION]
  suite=<rel> mode=<scratch-copy|env-knob> replacements=<n> suite_rc=<n>
  parsed_line=<the raw summary line the counts came from>
  tree_fingerprint_unchanged=<hash>
```

`parsed_line` is printed so the counts are auditable rather than asserted; `replacements=<n>` is always printed so a
mutation that applied more (or fewer) times than intended is visible.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | ran; outcome matched `--expect` |
| `1` | ran; outcome **violated** `--expect` (a finding) |
| `2` | **could not run** — bad arguments, missing tree/file/suite, mutation text not found, unparseable summary, suite timed out, or the original tree changed |

Any of these is a fact about the **run**, never a judgment about the code.

## Edge cases
- **`--from` text not present → exit 2, never "suite still green".** Measured 2026-12-05: `--from 'NO-SUCH-TEXT-ZZZ'`
  → exit `2`, `ERROR: mutation 'unnamed' did not apply: --from text not found in lib/mech_common.sh (a result from an
  unapplied mutation would be meaningless)`. Reporting an unapplied mutation as a green suite is the bluff the tool
  refuses.
- **The silent-green trap — `--env-knob` is guarded for exactly this reason.** Suites differ in which environment
  variable redirects them at another tree. Setting the **wrong** name does not error: the suite ignores it, falls back
  to its own location, and tests the **real** tree, returning a confident green that describes code the mutation never
  touched. So by default the harness runs the suite **from the scratch copy** (path-derived redirection, no env var,
  nothing to miss), and when `--env-knob NAME` is used it first asserts `NAME` literally appears in the suite source
  and exits `2` if it does not.
- **`--env-knob` writes into the ORIGINAL tree.** The knob's premise is that the suite stays where it lives and is
  *pointed* elsewhere, so the suite process runs inside `--tree`. A suite that writes an artefact beside itself — a
  regenerated proof file, a fixture, a cache — therefore writes into the **original** tree, not the copy. Measured
  2026-09-08: an env-knob run rewrote a tracked proof file in a repository under independent review. The harness warns
  before the run and detects the change after, refusing to report a result.
- **Running it on the repository root can fail with a restore mismatch.** Measured 2026-12-05:
  `--tree . --suite scripts/mechanical/tests/test_mech_common.sh --name BASE` → exit `2`,
  `ERROR: scratch restore was not byte-identical to the pristine copy`. The smaller, intended form works:
  `--tree scripts/mechanical --suite tests/test_mech_common.sh` → exit `0`. Point `--tree` at the subsystem under
  test, not at the whole checkout.
- **A suite with no parseable summary is exit 2, not a pass.** A suite that exceeded `--timeout` is exit 2, not a
  fail — the two are different facts and the harness keeps them apart.
- **The original tree is fingerprinted before and after.** If it changed, the run is exit 2 and loud; `"we only
  touched a scratch copy"` is asserted from a before/after comparison, never from intent.

## Internal behaviour
1. Fingerprint the pristine `--tree` (`mech_fingerprint_tree`).
2. Copy the tree to `--scratch` (or a `mktemp -d`), preserving what the suite needs.
3. Apply `--from` → `--to` **as a literal** (not a regex) in `<scratch>/<--file>`; count replacements; abort 2 if
   zero.
4. Run the suite (`bash <scratch>/<--suite>`) with `--unset` applied and under `--timeout`, capture the log.
5. Strip ANSI and parse counts with `mech_parse_summary` — label-anchored, so the **field-order flip** between
   `58 passed, 0 failed` and `3 failed, 55 passed` cannot be mis-read positionally.
6. Restore, re-fingerprint the original tree, and assert byte-identity of the restore. Any drift → exit 2.
7. Compare the observed outcome with `--expect`, print the verdict line, clean the scratch dir unless `--keep`.

## Related scripts
- `scripts/mechanical/lib/mech_common.sh` — fingerprinting, ANSI strip, summary parse, exit vocabulary.
- `scripts/mechanical/tests/test_mutation_harness.sh` — 40 assertions, organised around the failure paths (a
  mutation that did not apply, an unparseable suite, a timeout, an unread env knob) because those are where a
  mutation loop bluffs.
- `scripts/mechanical/README.md` § "mutation_harness.sh" — the prose companion, including the two traps.
- `Constitution.md` §1.1, §11.4.50, §11.4.201, §11.4.274 — the anchors.

## Last verified
2026-12-05T09:00:00Z — three runs, live. Baseline on `scripts/mechanical` → exit `0`,
`MUTATION BASE: EXPECTED-PASS got 0 failed / 17 passed [OK]`. Real mutation removing `LC_ALL=C` from
`mech_common.sh`'s sed → exit `0`, `MUTATION ANSI: EXPECTED-FAIL got 2 failed / 15 passed [OK]`, with
`tree_fingerprint_unchanged=8e93fb6cf8ae981692201cc498bc96f3` identical in both runs (the source tree was not
touched). Absent `--from` → exit `2` as documented.
