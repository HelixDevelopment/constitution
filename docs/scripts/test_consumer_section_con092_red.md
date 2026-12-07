# test_consumer_section_con092_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

The CON-092 / CON-093 RED test for `fc_consumer_section` and `fc_consumer_exit` in
`tests/lib/consumer_section.sh`. At 71 lines it is the shortest suite in this group, and it pins a narrow but
easily-lost property: **a consumer-data section is skipped ALONE** — one `SKIP-SECTION` line with
`reason=topology_unsupported` — while the canon-runnable sections keep running; the test then **exits `77` when
it passed but skipped**, keeps its own non-zero status when it **failed**, and exits `0` only when nothing was
skipped.

That three-way ending is the whole point. The failure it forbids is a test that had one un-runnable section and
therefore reports a cheerful `0`; the failure it also forbids (C3) is the opposite — turning a real **FAIL**
into a `77` SKIP, which would let a broken product hide behind a topology excuse.

The oracle is stated explicitly in the header: **SPECIFIED** (§11.4.245) by the helper's own header contract —
there is no reference implementation and no golden file, only the documented behaviour.

## Prerequisites

- `/bin/sh` **and** `bash`: every case runs the probe under both, and asserts the *same* code from each. The
  header notes `sh` is `dash` on Debian-family hosts, which is where the `BASH_SOURCE`-empty class of bug lives.
- A `mktemp` root laid out as `<consumer>/<canon>/scripts/fastcycle/tests/<probe>.sh`, with the library copied
  to `<canon>/scripts/fastcycle/tests/lib/consumer_section.sh` — the probe sources it by `dirname "$0"`, never by
  an absolute path.
- `tests/lib/consumer_section.sh` itself, resolvable as `${FC_CONSUMER_LIB_UNDER_TEST:-$here/lib/...}`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_consumer_section_con092_red.sh
```

```bash
# point the suite at a mutant copy of the library
FC_CONSUMER_LIB_UNDER_TEST=/tmp/mut/consumer_section.sh \
  sh scripts/fastcycle/tests/test_consumer_section_con092_red.sh
```

`FC_CONSUMER_LIB_UNDER_TEST` and `FC_TEST_FAILFAST` (stop at the first failure, used by mutation sweeps) are the
only environment variables. No flags.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All assertions held — every case, under both shells. |
| `1` | A case failed, **or** the library was missing (`NOT ok helper library missing`). |
| `2` | The scratch root could not be created (`mktemp -d` failing) — usage/config row of C-001, though it is really an infrastructure fault. |

The asserted codes are the *probe's*, not the suite's, and they are the interesting part:

- **`77`** — the probe passed but at least one section skipped. This is the same `77` convention as
  `test_consumer_required_helper.sh`, and it is **not in C-001**; a caller that understands only `0..4` will
  misread it.
- **`1`** — the probe's own verdict failed; the helper must propagate it unchanged, never convert it to `77`.
- **`0`** — nothing skipped and the verdict passed.
- **`2`** — a non-numeric verdict argument (`fc_consumer_exit abc`) is a usage error, never a PASS (case C9).

The suite itself has **no `exit 0` on the success path other than the explicit one**:
`[ "$fail" -eq 0 ] && { echo "…: all ok"; exit 0; }` then `exit 1` — precise, unlike its sibling mutation file.

## Internal behaviour

- `probe <name> <verdict_rc> <path>` writes a probe script with three sections: A (canon, always runs and
  prints `SECTION-A ran`), B (the consumer-data-gated section, `fc_consumer_section "section B" <path>`), C
  (canon again), ending with `fc_consumer_exit <verdict_rc>`.
- `runp` executes the probe under `sh` **and** `bash`, capturing both codes into one string
  (`sh:77 bash:77`), so a shell-dependent divergence fails a case instead of hiding in the untested shell.
- **C1** is the strongest assertion: absent path + verdict `0` ⇒ both shells exit `77`, `SECTION-A`/`SECTION-C`
  ran, `SECTION-B` did not, and the emitted line is matched *exactly* against
  `^SKIP-SECTION: section B: consumer-project files absent under <root>: <path> reason=topology_unsupported$` —
  root, path and reason code in one line.
- **C2** path present ⇒ `SECTION-B` runs, exit `0`, **no** SKIP line.
- **C3** absent path **but the test failed** (`rc 1`) ⇒ exit `1`, never `77`.
- **C9** a non-numeric verdict is a usage error (`2`).
- `failx` sets `fail=1` and, only when `FC_TEST_FAILFAST` is non-empty, exits immediately — so a normal run
  collects every failure.
- `shellcheck disable=SC2015` is applied at line level with a reason: the `<cond> && echo ok || { echo NOT ok;
  failx; }` idiom is deliberate, not an accidental ternary.

## Edge cases

- **The suite never tests a *partial* skip of two sections**, nor a consumer root containing a space — the
  `mkpath`-with-space case lives in `test_consumer_required_helper.sh` (Part 1) instead.
- **Host-dependence is minimal** (no `sqlite3`, no network, no `dash`-absence skip), which makes this one of the
  few suites in the group that can go green on a bare host — and also means a `bash`-only host silently exercises
  the same shell twice.
- **C1's exact-line match is brittle by design**: any reword of the `SKIP-SECTION` message fails it, including a
  harmless improvement. The header treats the message as the contract, which is consistent with the reason code
  having to appear literally.
- **Not covered:** what `fc_consumer_section` does with a *relative* path when the consumer root itself is
  missing, and whether `FC_CONSUMER_SECTIONS_SKIPPED` is exported to child processes.
- Producer ≠ verifier: the fixtures are built under a temp root and the checked tree is never touched.

## Related scripts

- `test_consumer_section_con092_mutations.sh` — the paired §1.1 mutation set for the same two functions; it
  drives **this** file via `FC_CONSUMER_LIB_UNDER_TEST`.
- `tests/lib/consumer_section.sh` — the library under test; its header is the SPECIFIED oracle.
- `test_consumer_required_helper.sh` — the sibling SKIP-contract suite; the same `77` convention, a much larger
  fixture matrix.
- `docs/scripts/fc_common.md` — the C-001 table whose `2` this file uses and whose `77` it does not.
