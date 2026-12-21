# history_secret_scan.md — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T11:05:00Z (structural replacement note); 2026-12-20T20:00:00Z (revision 2: scanner cluster round 2, F2/F3/F6; PROVISIONAL, fake-scanner evidence only); 2026-12-04T21:39:40Z |
| Status | active |

> **Structural replacement (2026-12-21, PROVISIONAL):** this script is now a thin caller of `scripts/security/lib/scan_engine.py`; the description below of the old per-script internals (branch-list dump, fake-scanner legs, `$GITLEAKS_*` shims) is superseded where it differs. Behaviour changes D1/D3/D4/D14/D15, finding classes, exit codes and the scope-out list are in `docs/scripts/scan_engine.md`.

## Table of contents

- [Status](#status)
- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/security/history_secret_scan.sh` (a CLI in `scripts/security/`).

## Status

PROVISIONAL (per the file's own banner). Tested only with a fake `gitleaks`; a run with the real binary is a
separate LIVE-class check and is owed.

## Overview

A read-only full-history secret scan of ONE repository across ALL of its remotes, with control needles planted
INSIDE the scanned mirror. It builds a bare mirror (`git clone --mirror` of the first URL, then `git fetch` of every
other URL into `refs/fetched/r<n>/*`), plants needles in that same object store so they cross the same path, options
and ref set as the real history, runs ONE `gitleaks git` pass over it, reads the needle results out of the same
report, and writes a value-free TSV of the findings for human classification.

Seven needles, each proving one option is really applied:

| Needle | Proves |
| --- | --- |
| `pos` — a github-pat-shaped token added in one commit, deleted in the next (history only) | the scan reads history, not the working tree |
| `merge` — a token present ONLY in a merge commit's diff ("evil merge") | `-m` is applied (without it `git log -p` prints no diff for merges) |
| `neg` — a plain text file | the scanner does not hallucinate findings |
| `attr` — a token in a path the mirror's `info/attributes` marks `-diff` | `--text` is applied |
| `tconv` — a token in a path whose diff driver has a textconv printing nothing | `--no-textconv` is applied |
| `msgc` — a token in a commit message | commit messages are scanned (F3) |
| `msgt` — a token in an annotated-tag message | tag messages are scanned (F3) |

Any needle failing makes the run BLIND (exit 3), never a pass. Needle values are random per run and never printed.

## Prerequisites

- `SCRATCH` set to an ABSOLUTE directory that exists (the mirror is built inside it).
- `gitleaks` from `$GITLEAKS` or `PATH` — a pinned, pre-installed v8 binary. Nothing is downloaded; absence is exit 4.
  `--exact-only` skips the scanner entirely.
- `git`, `jq`, `python3` and `scripts/lib/safe_rm.sh`.
- Optional `--keys-file F` (mode 600 or stricter) for the exact-match pass; `--exact-only` requires it.
- Optional `OUT=/path/report.tsv` (default `$SCRATCH/history_secret_scan_<date>.tsv`).

## Usage examples

```sh
SCRATCH=/var/tmp/scan bash history_secret_scan.sh https://forge/org/repo.git
SCRATCH=/var/tmp/scan bash history_secret_scan.sh --keys-file ~/.creds git@forge:a/b.git git@mirror:a/b.git
SCRATCH=/var/tmp/scan bash history_secret_scan.sh --keys-file ~/.creds --exact-only git@forge:a/b.git
bash history_secret_scan.sh --help          # prints the header comment block
```

| Argument | Meaning |
| --- | --- |
| `URL…` | one or more remote URLs; the first is cloned as a mirror, the rest are fetched into it. At least one is required |
| `--keys-file F` | enables the exact-match pass over every blob using the file's variables |
| `--exact-only` | skip the scanner pass and its needle checks; needs `--keys-file` |
| `-h` / `--help` | print the `#`-comment header and exit 0 |

Measured:

```text
$ bash history_secret_scan.sh
usage: need at least one remote URL
→ exit 2

$ bash history_secret_scan.sh --help | head -1
# history_secret_scan.sh -- read-only full-history secret scan of one repository
```

## Outputs

| Path | Content |
| --- | --- |
| `$OUT` | value-free TSV: rule, `file:line`, commit, entropy — for hand classification |
| `$OUT.keys.tsv` | with `--keys-file`: variable NAMES and blob counts only (never values) |
| `$OUT.noncommit.tsv` | refs that point straight at a blob or a tree (ref, object id, type — ids only); they are wrapped in synthetic commits so the scan reads them |
| `$OUT.replace.tsv` | any `refs/replace/*` found in the mirror or a fetched remote (ref, object id, type — ids only) |
| `$WORK/…` | the scanner's own console output (file paths, commits, rule ids), kept inside the scratch workspace |

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | no finding |
| 1 | findings to classify: scanner findings, exact-match hits, or replace refs |
| 2 | usage error (no URL, no/relative `SCRATCH`, `--exact-only` without `--keys-file`, a URL carrying credentials) |
| 3 | BLIND — a control needle failed (or the mirror is shallow) |
| 4 | no scanner (`$GITLEAKS`/`PATH` absent) and not `--exact-only` |
| 5 | missing prerequisite (`git`, `jq`, `python3`, `safe_rm.sh`) |
| 6 | SCANNER-ERROR: exit not 0/1, report missing, unparseable, or inconsistent with the exit code |
| 7 | git or internal error (a ref colliding with the reserved `refs/fetched/noncommit/` or `refs/fetched/messages/` names; including a `--exact-only` blob read that returns a missing/malformed reply) |

## Edge cases — what a reader gets wrong

- **Exit 1 is a real result, exit 3 is "could not look".** Collapsing 3 into "clean" (or into "fail") is the mistake
  this design exists to prevent.
- **URLs carrying credentials are refused outright** (`https://user:pass@host/…`, `scheme://user@host`), and the URL
  is not printed when refused.
- **A shallow remote makes the mirror shallow → BLIND (exit 3)**, not a partial pass: older history cannot be scanned.
- **A replace ref (or any ref) that points at a blob or a tree is READ, not skipped (round 2, F2).** `git log --all`
  walks commits only, so such an object used to be invisible. It is wrapped in a synthetic commit under
  `refs/fetched/noncommit/*` before the scan. Replace refs are still listed and counted as findings.
- **Commit and tag objects are scanned raw (F3, round 3).** Every commit object (all headers incl. author, `mergetag`, unknown
  headers; message) and every annotated-tag object is read with `git cat-file --batch`, with object-count and empty-stderr
  checks; a tag chain deeper than 1000 is BLIND (exit 3). Needles `msgc`, `msgt` and a header needle prove it. They are written as text files of a synthetic commit; real gitleaks
  behaviour on messages is UNCONFIRMED, which is why the scripts scan them themselves and prove it with the `msgc` and
  `msgt` needles.
- **No ambient setting selects the rules or the output (F6).** Every `GITLEAKS_*` variable is removed and `--config`
  is explicit; `GIT_DIFF_OPTS`, `GIT_EXTERNAL_DIFF` and `GIT_PAGER` are unset, and `--no-color --no-ext-diff` are
  forced.
- **`refs/replace/*` is a finding in its own right.** Replace refs can hide a secret blob behind a clean one, so the
  script exports `GIT_NO_REPLACE_OBJECTS=1` for every git call it makes (and for the scanner, which inherits the
  environment) and still LISTS every replace ref it finds, counting them as findings (exit 1).
- **Git attributes are neutralised explicitly** (`-m --text --no-textconv` in one `--log-opts`): a caller's
  `core.attributesFile`, `$XDG_CONFIG_HOME/git/attributes`, `GIT_CONFIG_PARAMETERS` or `GIT_ATTR_SOURCE` reached an
  earlier version and produced exit 0 with the secret missed (measured with gitleaks 8.30.1 / git 2.53.0).
- **`--exact-only` needs no gitleaks binary**, and reports `nf` as 0 — but then only the exact-match controls guard
  the result.
- **Values shorter than 12 characters are never searched**, and those variables are listed BY NAME with their count on
  every run (0 included) so the skip is never silent. A placeholder value is likewise not searched.
- **The exact-match pass pipes values through a file, not a pipe, to `git cat-file --batch`** — an earlier version
  deadlocked with a few thousand blobs (both pipes full).
- **`--redact` is passed to gitleaks**, so the scanner's own output is already redacted; only ids and paths appear.
- **The mirror is removed with `safe_rm_rf`** at the end; a refusal there is reported rather than forced.

## Side effects

Clones and fetches into `$SCRATCH` (network read-only against every remote), writes the mirror, the needles, the
output TSVs and the scanner log, then removes the mirror. It never writes to any remote.

## Internal behaviour

Clear the caller's git env vars → export `GIT_NO_REPLACE_OBJECTS=1` → parse args and validate `SCRATCH`/URLs →
`git clone --mirror` the first URL, `git fetch` the others into `refs/fetched/r<n>/*` → build the needle commits
(blob → tree → commit, including a real two-parent merge) under `refs/fetched/needle/*` → one `gitleaks git
--redact --config <toml> --log-opts="--all -m --text --no-textconv --no-color --no-ext-diff"` pass → read the needles out of the report and fail BLIND when
any is missing → strip needle findings and write `$OUT` → optional exact-match pass → list replace refs → cleanup.

## Related scripts

| File | Relation |
| --- | --- |
| [gitleaks_run_scan](gitleaks_run_scan.md) | Scans ONE repository's local history with the same attribute-proof options; this script adds all remotes |
| [forge_branch_protect](forge_branch_protect.md) | The other PROVISIONAL security script |
| [credscan](credscan.md) | Counts credential shapes in local transcripts — a different scope entirely |

## Last verified

2026-12-04 (source read in full; the no-argument and `--help` paths executed — both outputs above are real, with
their exit codes. No scan was run: it needs `SCRATCH`, real remotes and the gitleaks binary, none of which are
configured here).
