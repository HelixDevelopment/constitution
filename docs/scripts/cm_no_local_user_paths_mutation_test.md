# gates / cm_no_local_user_paths_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T16:28:04Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases](#cases)
- [Mutants](#mutants)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/cm_no_local_user_paths_mutation_test.sh` is the paired §1.1 test of
`CM-NO-LOCAL-USER-PATHS`. It drives the real gate and the real scanner through their real invocation
path, case by case, in scratch git repositories, with a SYNTHETIC account name (`fixtureacct`) passed
as `--local-user`, so the real account name is never written or printed. It then proves each guarded
behaviour is load-bearing: every mutant (one exact edit of a copy of the gate or the scanner) must be
killed by at least one case.

## Prerequisites

`bash` >= 4.3 (`wait -n`), `git`, `python3` >= 3.14, `pdftotext`, `sha256sum`, `nproc`.

## Usage examples

```sh
bash scripts/gates/cm_no_local_user_paths_mutation_test.sh              # cases, then mutants
bash scripts/gates/cm_no_local_user_paths_mutation_test.sh --cases-only # cases only
bash scripts/gates/cm_no_local_user_paths_mutation_test.sh --jobs 4     # parallel jobs (default: CPUs/4, 2..6)
```

The file can be sourced: it then only defines its functions, so another harness can run the same
cases against a different gate by redefining `gate_cmd`.

## Cases

Each case has a declared expected outcome (an exit code, or a composite such as `m0s0l0` for the
masking cases).

- Gate cases: one per declared form, per byte layer (UTF-16/32 in both byte orders, base64 at three
  alignments, hex in both cases, line wrap), per container (docx, zip member name, gzip, xz, bzip2
  level 9 and level 1, zstd, SQLite, PDF text, PDF Flate stream), the path layer, golden-FALSE text,
  the exclusion rules (accepted, no reason, bad item id, stale row, a leak beside an excluded file, a
  leaking file name inside an excluded directory), an unopenable 7z container, a corrupt zip, an
  unreadable file, and symlinks (a link whose target text holds the name, a clean link, an excluded
  link, and a link in a tree without `.git`, where the gate lists files with `find`).
- `ctl_*` cases: fault injection. A copy of the scanner is patched to lie (exit 0 on the positive
  control, a broken or incomplete positive JSON, a name it ignores, a golden-FALSE hit, an exit code
  that contradicts its JSON, a positive JSON without the symlink-layer hit). Every one must turn the
  gate BLIND, never PASS or FAIL.
- `s_*` cases: the scanner on its own (usage errors, a crash, masking two occurrences in one file,
  `mask-db` on a plain and on an engine-owned database, help output, and `mask-files` on a symlink and
  through a linked parent directory: the file outside the tree must stay byte-identical).

A BLIND or usage outcome must also carry its declared reason (`~why`; a different reason gives
`~other`). Any output that contains the synthetic name gains `+leak`, which never matches an expected
outcome.

## Mutants

The mutant table (`MUTANTS`, `@@`-separated) holds the authored mutants M1–M12, the reviewer mutants
RA–RG of the round-2 review verbatim, and the class mutants N1–N32. A mutant whose edit does not apply
exactly once reports `APPLY-FAILED`, which counts as not killed. Dropping the URL-safe base64 variant is
declared equivalent and not run: for a name in `[A-Za-z0-9._-]` the base64 of `home/<name>` never holds
`+` or `/`.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every case as expected and every mutant killed |
| 1 | a case mismatched, or a mutant survived or did not apply |
| 2 | the harness could not run (git, python3 or pdftotext missing, or the fixture writer failed) |
| 64 | usage error |

## Edge cases

- The `unreadable` cases stage the file before `chmod 000`, because git cannot index a file it cannot
  read.
- All scratch work lives under one mktemp directory that is removed on exit; deletes use `${VAR:?}`
  guards.

## Honest boundary (§11.4.6)

A killed mutant proves the guarded behaviour is load-bearing for these cases; it does not prove the
form list complete. The cases use the synthetic name only, so they say nothing about names outside
`[A-Za-z0-9._-]`.

## Related scripts

- [`cm_no_local_user_paths`](cm_no_local_user_paths.md): the gate under test.
- [`local_user_path_scan`](local_user_path_scan.md): the scanner under test.

## Last verified

2026-12-09, CON-584 round 3, from a git-archive copy with no network (see the CON-584 round-3
convergence assessment in `docs/findings/`).
