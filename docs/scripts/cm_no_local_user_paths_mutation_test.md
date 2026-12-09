# gates / cm_no_local_user_paths_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T22:00:00Z |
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
- Round-4 cases: the context and label never print a 5-character piece of the name
  (`ctx_two_prefix`, `ctx_edge`, `label_prefix`); the separator normaliser (`home_dslash`,
  `home_dot`) and the `tmp_dir` middle segment with a prefix or the full name (`tmp_private_p5`,
  `tmp_private_full`); a path split across two PDF text lines (`pdf_joined`); a non-ASCII path
  (`nonascii_name`); a submodule gitlink (`gitlink`, must not be BLIND); an ambient
  `HELIX_LOCAL_USER` the gate must ignore (`ambient_env`); a gate run that must leave `TMPDIR` empty
  (`gate_tmp_clean`); an exclusion row whose file holds no hit (`excluded_clean_row`, STALE); an empty
  file list and a missing listed path (`s_scan_empty`, `s_scan_missing`, both BLIND); `mask-files` with
  a hard link to a backup (the backup must keep its bytes), with mode 0640 (kept), with an excluded
  file passed as `x`, `./x` and an absolute path (all SKIP-EXCLUDED), and with an ASCII PDF
  (SKIP-BINARY); `mask-db` with SQLite's upstream default `secure_delete=0` forced on the connection
  (the raw file must hold no old text afterwards) and with a hard link to a backup (refused); and
  two `ctl_*` faults that drop the plain or the joined PDF text-layer hits from the positive control.

Round 5 cases: `mask-db` with a hardlinked `-wal`, `-shm` or `-journal` sidecar, a symlinked sidecar and
a symlinked database (all refused, the backup keeps its bytes), and the control where every link is broken
the way the refusal advice says (masked, backup unchanged); `scan` with a listed path outside the root
(BLIND); `mask-files` with a NUL-byte file and with a FIFO (both SKIPPED, a control file still masked); a
long systemd tmp segment, a hit far from a form start, a stray piece of the name in a window, a stale
glob and a table name that hold the name (never printed), a usage error and two gate BLIND refusals under
a path that holds the name (never printed), and the doubled-separator JSON, URL, HTML, Windows and
shell forms. The reviewer mutants RR1-RR8 and the mutants R5a-R5o are in the table. The default job
count is 1 when the host load is at or above half the CPUs or CPU pressure avg10 is 20 or more.

A BLIND or usage outcome must also carry its declared reason (`~why`; a different reason gives
`~other`). Any output line that contains the synthetic name, or any piece of it of 5 or more
characters (case-insensitive), gains `+leak`, which never matches an expected outcome. A line that is
a verbatim line of the gate or scanner source (the help text) is the tools' own text and is skipped.
The leak check has its own control needles at start (a 5-character piece must be found, a clean line
must not, a help line is a carrier); if they misbehave the harness exits 2. The harness unsets
`HELIX_LOCAL_USER` at start, so an ambient value cannot steer any case.

## Mutants

The mutant table (`MUTANTS`, `@@`-separated) holds the authored mutants M1–M12, the reviewer mutants
RA–RG of the round-2 review verbatim, the class mutants N1–N32, the round-3 reviewer mutants RV2–RV5
and RV7–RV10 (rebuilt from the review's one-line descriptions, because the review did not keep their
source strings), and the round-4 class mutants R4a–R4q. RV6 (O_NOFOLLOW off) is declared redundant:
the symlink check runs first, so only a check-to-use race tells the two apart. Also not run: dropping
the `fsync` calls (a crash cannot be reproduced in a test), the `secure_delete` read-back (SQLite
always honours the pragma, so the BLIND branch is unreachable) and the not-owner check (a test cannot
make a file owned by another user). A mutant whose edit does not apply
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

2026-12-09, CON-584 round 4, in the vehicle worktree with no network (`bwrap --unshare-net`, `env -i`):
105 of 105 cases in two runs, 76 of 76 mutants killed, the gate `VERDICT: PASS` over 14679 files (see
`docs/findings/con584_round4_convergence.md`). Not an independent-review verdict.
