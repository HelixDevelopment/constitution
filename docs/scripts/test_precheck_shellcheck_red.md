# test_precheck_shellcheck_red.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-23T18:15:21Z |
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

TDD RED-first suite (§11.4.224) for the shellcheck check of `review/precheck_pack.sh` /
`lib/precheck_pack_run.py`, under the **whole-file strict + severity floor** contract (T048 structural
simplification, §11.4.250 + §11.4.276(E); operator decisions 2026-10-09 *"Simplify: whole-file strict"* and
*"Strict, with severity floor"*).

The rule, quoted from the header: *"touch a file, own its shellcheck findings"*. Every shell script the
batch touches — by extension, by shebang (including versioned shells and busybox/toybox), or as a shell
`BASE` blob — is linted **whole** with:

```text
shellcheck --norc -e SC1090,SC1091   (on stdin, empty cwd, scrubbed environment)
```

and only inside a **hard cgroup memory cap** (`systemd-run --user --scope MemoryMax`), after a **size cap**.

## Prerequisites

- `sh`, `python3`, `shellcheck` (the suite also fabricates fake `shellcheck` binaries with controlled JSON
  output — see Internal behaviour).
- A user-level systemd session for the `systemd-run --scope MemoryMax` path.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_precheck_shellcheck_red.sh
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Every check and every mutant kill held — `[ "$FAIL" -eq 0 ]`. |
| `1` | suite | Any FAIL. |
| `2` | **the check**, asserted | A bound run refuses any exceptions path but the canonical one (case L15: `'../lax.tsv'` ⇒ exit `2`). |

The `exit 0` occurrences at line 56 and inside the `printf` fixtures (lines 483–521) are **fixture text** —
they belong to the fake `shellcheck` stubs and to emitted scripts, not to the suite's verdict. A reader
grepping for `exit 0` in this file will hit those first.

The `shellcheck disable=SC2015,SC2016` at the top is justified inline rather than blanket: `A && ok || bad`
is the house test idiom (`ok` never fails), and the `printf` fixtures are **literal shell text by design**,
so `$` must not expand.

## Internal behaviour

- **Closed severity policy.** `error`/`warning` findings and the closed `info` set `SC2086 SC2030 SC2031
  SC2162 SC2059` **FAIL**; every other finding is **advisory** — listed, never failing. A floor, not a
  whitelist: a new `error`-level code still fails without being enumerated.
- **Directives are recognised in three layers** (round 6 F1): *every* candidate directive is listed;
  canonical forms — including those appearing after `;`, `&`, `|`, `(`/`)` and a backtick — are policed; and
  a **parity re-lint** fails a file whose non-canonical directive word shellcheck honoured anyway. That
  third layer is what stops a directive written in a form the regex missed from silently disabling checks.
- **Policed directives:** `disable=all`, disable ranges, `extended-analysis!=true` and unknown keys **FAIL**;
  the rest of the policy is enumerated in the file.
- **Fake `shellcheck` stubs.** Several cases install purpose-built `shellcheck` executables that answer
  `--version` with `9.9.9` and emit crafted JSON — including an empty `comments` array and a `style`/`SC2006`
  finding — so the check's parsing of real shellcheck output is exercised deterministically.
- Mutants (`MD6`, `m_x15`, `mx15c`, …) re-run selected cases with the classification weakened and assert the
  expected findings change.

## Edge cases

- **`SC1090`/`SC1091` excluded** by `-e` — un-followable `source` is not a finding here.
- **Memory-capped and size-capped.** A huge script is not linted; the size cap is a refusal, and a run that
  exceeds the cgroup cap must not be reported as a clean lint.
- **`systemd-run` unavailable.** The bound run cannot be established; the L15 case expects the non-canonical
  exceptions path to be refused with `2` regardless.
- **Advisory findings are still listed.** "Not failing" never means "not reported"; a review reader sees
  them.

## Related scripts

- `docs/scripts/precheck_pack_run.md` — the runner containing the shellcheck check.
- `docs/scripts/test_precheck_pack_build_red.sh` — the pack builder's guards, where the shellcheck check was
  scoped to the batch's own changed files.
- `docs/scripts/precheck_common.md` — shared precheck conventions.

## Revision note (2026-12-23)

The M13 and MD5 mutation needles were re-anchored to the current `precheck_pack_run.py` text (`"SC{}".format(...)` and `data.removeprefix(_BOM)`); each mutant was observed to flip its verdict.

## Honest SKIP without a memory cap (triage B10)

When `systemd-run --user --scope` cannot give a hard memory cap (no user bus in a stripped unit environment), `precheck_pack.sh` is BLIND by design. The probe `fixtures/memory_cap_probe.sh` makes this test end in an honest SKIP (exit `77`, `reason=topology_unsupported`) for the legs that need the capped linter, instead of a FAIL; see [test_environment_skips_b10_red](test_environment_skips_b10_red.md).
