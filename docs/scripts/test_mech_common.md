# mechanical/tests/test_mech_common.sh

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
- [Cases it asserts](#cases-it-asserts)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The test suite for `scripts/mechanical/lib/mech_common.sh`. Two of its cases exist because both defects they guard
were **real** and were caught on 2026-09-08 while building the library:

1. GNU sed 4.9 **did not** interpret `\x1b`, so the ANSI strip was a silent no-op.
2. Under a UTF-8 locale the `[@-~]` bracket range did not match what it looks like it matches, so the strip
   under-removed.

Both left every downstream parse running against coloured text. The **positive** needle proves the strip removes a
known-present escape; the **negative** needle proves the parser does not invent counts from text that has none.

11 test cases, 17 assertions.

## Prerequisites
- `bash`, `sed`, `grep`, `md5sum`, `mktemp`.
- Nothing else: the suite is hermetic, and it exercises the library by **sourcing** it (this is a library, so there is
  no CLI to drive).

## Usage examples
```bash
bash scripts/mechanical/tests/test_mech_common.sh
bash scripts/mechanical/tests/run_all.sh
```

No arguments. Note that this suite is also the mechanical library's smoke test for `mech_parse_summary`: it asserts
the parser against summary text shaped exactly like the suites' own output.

## Cases it asserts
- **Positive control:** ANSI escapes are actually removed (the regression test for defect 1 above).
- **Positive control:** a success summary parses to the right counts.
- **The field-ORDER trap:** a failing summary swaps the labels (`3 failed, 55 passed`), and the parse must not
  transpose them.
- **Negative control:** fabricated counts are **not** produced from text that has none.
- **Negative control:** a *half*-summary (a passed count with no failed count, or vice versa) is not enough — the
  parser must refuse rather than guess.
- **The LAST qualifying line wins**, so a prose mention of "0 failed" early in a log does not shadow the real
  summary at the end.
- `mech_parse_summary` on a missing file is `CANNOT_RUN`.
- `mech_summary_line` shows what was parsed, **with colour removed** — so the audit trail is readable.
- The tree fingerprint is **stable**, and **moves when content moves** (both directions; a fingerprint that never
  moves is worthless).
- Fingerprinting a missing directory is `CANNOT_RUN`.
- The exit-code vocabulary is defined **and distinct** (§11.4.201): `0`, `1`, `2`, `3` are four different facts.

## Output and exit codes
`[PASS]`/`[FAIL]` per assertion, then `17 passed, 0 failed` → exit `0`; any failure → exit `1` with a `Failures:`
block.

## Edge cases
- **A green here does not mean ANSI stripping is correct on every host.** The `LC_ALL=C` pin and the `printf`-built
  ESC/BEL bytes are the fix, and this suite is what would catch their loss on a host whose sed or locale behaves like
  the one measured on 2026-09-08. Measured 2026-12-05: deleting `LC_ALL=C` from the sed invocation in
  `lib/mech_common.sh` makes **2** of these assertions fail — the regression guard is live, not documentary.
- **`mech_parse_summary`'s "last qualifying line wins" is a deliberate design choice**, and this suite pins it. A log
  that quotes a previous run's summary before printing its own still parses to its own.
- **The fingerprint cases assert stability across two calls**, so a fingerprint that embeds a timestamp or an
  unsorted enumeration would fail here rather than in a consumer.
- Counted by the §11.4.18 ratchet under the guide name `test_mech_common`.

## Internal behaviour
1. Sources `lib/assert.sh` and `../lib/mech_common.sh`.
2. Builds throwaway files under `mktemp -d` containing (a) real summary lines in both field orders, (b) text with
   genuine CSI escapes, (c) text with no counts at all.
3. Asserts by piping through the library function and comparing with `assert_eq` / `assert_contains` /
   `assert_not_contains`, and by comparing exit codes with `assert_rc`.
4. `summary` provides the exit status.

## Related scripts
- `scripts/mechanical/lib/mech_common.sh` — the library under test (see `docs/scripts/mech_common.md`).
- `scripts/mechanical/tests/lib/assert.sh` — the assertion helpers.
- `scripts/mechanical/mutation_harness.sh` — the tool that consumes `mech_parse_summary` and
  `mech_fingerprint_tree`.
- `Constitution.md` §11.4.201, §11.4.273.

## Last verified
2026-12-05T09:00:00Z — `17 passed, 0 failed`, exit `0`, via
`bash scripts/mechanical/tests/run_all.sh`. Live regression evidence from the same pass:
`mutation_harness.sh --file lib/mech_common.sh --from 'LC_ALL=C sed' --to 'sed'` →
`MUTATION ANSI: EXPECTED-FAIL got 2 failed / 15 passed [OK]`.
