# scripts/testing/sync_readme_export.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T14:04:20Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why this exists](#why-this-exists)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Testing](#testing)

## Overview

`scripts/testing/sync_readme_export.sh` regenerates the `.html` and `.pdf` exports of the project
`README.md`, and can answer — without writing anything — whether those exports are current.

It is a **thin wrapper**, not an exporter. The markdown→HTML→PDF pipeline already belongs to
`scripts/testing/export_docs_formats.sh`, which owns the §11.4.60 documentation class list; `README.md` is
class 7 of that list. This script calls that exporter for the whole project root and then **verifies the
README siblings it was asked for**. Adding a second exporter would have meant two pipelines drifting apart,
which §11.4.227 (extend, don't duplicate) forbids.

```bash
scripts/testing/sync_readme_export.sh [--root DIR] [--check] [--quiet]
```

| Mode | Effect | Exit |
| --- | --- | --- |
| (no flag) | regenerate `README.html` + `README.pdf` from `README.md` | `0` on success, `1` if the exporter fails or the result does not verify, `2` on a usage/precondition error |
| `--check` | report only; writes nothing | `0` iff both siblings are no older than `README.md` (and exist), else `1` |
| `--quiet` | suppress the progress line; problems still go to stderr | as above |
| `--help` | print the in-source usage block | `0` |

## Why this exists

§11.4.59 names this exact path as the mechanism that keeps `README.md` and its exports in sync, and the file
did not exist. Measured on 2026-12-04:

```console
$ ls scripts/testing/sync_readme_export.sh
ls: cannot access 'scripts/testing/sync_readme_export.sh': No such file or directory
$ grep -c 'sync_readme_export.sh' Constitution.md
3
```

The anchor named a regenerator three times with no implementer behind it — the "documented but unimplemented"
shape §11.4.205 and §11.4.227 exist to catch. This script is that implementer, built as a wrapper precisely
so the anchor gains a seam without gaining a second pipeline.

## Prerequisites

- `bash`.
- A `README.md` at the root being operated on — otherwise the script exits `2` **before** doing anything.
- `scripts/testing/export_docs_formats.sh` under the same root, with its own dependencies: `pandoc` (≥ 2.x)
  and `weasyprint` on `PATH`. When the toolchain is absent the exporter exits `4` and this wrapper reports
  the exporter failure; it never fakes an export.

The wrapper itself needs none of these. `--check` is a pure `mtime` question and does not invoke the exporter
at all.

## Usage examples

```bash
# Regenerate the README exports (the normal case)
scripts/testing/sync_readme_export.sh

# Operate on another checkout
scripts/testing/sync_readme_export.sh --root /path/to/project

# CI / pre-build gate: fail if the exports have gone stale
scripts/testing/sync_readme_export.sh --check && echo "documentation chain current"

# Same, quiet, from a wrapper that prints its own banner
scripts/testing/sync_readme_export.sh --root "$ROOT" --check --quiet
```

## Edge cases

| Situation | Behaviour |
| --- | --- |
| `README.html` absent | `--check` names the missing file and exits `1` |
| `README.html` older than `README.md` | `--check` reports staleness (not "missing") and exits `1` |
| `README.pdf` equally stale | both siblings are reported in one pass — the check does not stop at the first |
| Siblings exactly as old as `README.md` | not current: parity requires strictly newer, per the `-nt` test |
| Exporter exits non-zero | wrapper exits `1`, message names `export_docs_formats.sh` as the failure |
| Exporter exits `0` having produced nothing | wrapper exits `1` ("was not produced") — an exit code is a claim, not evidence |
| Export smaller than 1000 bytes | rejected as degenerate; a truncated or blank render cannot pass |
| Export exists but is older than `README.md` | rejected (the exporter's own mtime sets the reference) |
| `README.md` missing | exit `2`, nothing attempted |
| Unknown flag | exit `2` |

## Internal behaviour

1. Resolve `ROOT` from the script's own location (`--root` overrides), parse `--check` / `--quiet`.
2. Precondition: `README.md` and `scripts/testing/export_docs_formats.sh` must exist, else exit `2`. The
   second precondition is deliberate — a wrapper whose dependency is absent must say so rather than silently
   do nothing.
3. `--check`: compare `README.md` against each of `README.html` / `README.pdf` with `-nt`, count problems,
   exit `0`/`1`. No write, no exporter invocation.
4. Write mode: call the exporter once for `$ROOT`, and if it fails, exit `1`.
5. **Verify the contract instead of assuming it.** For each of `html` and `pdf`: the file must exist, must be
   newer than `README.md`, and must be larger than 1000 bytes. Any failure exits `1` with a message naming the
   artefact and the reason.

Step 5 is the load-bearing difference between this script and a one-line `exec` of the exporter. Step 4 alone
would answer "did my dependency say yes?"; step 5 answers "did the thing I was asked to produce actually
appear, and is it a real document?". A dependency that exits `0` while producing nothing is the classic
silently-green wrapper, and `tests/testing/test_sync_readme_export.sh` case 6 pins exactly that.

## Related scripts

| Script | Relationship |
| --- | --- |
| `scripts/testing/export_docs_formats.sh` | The exporter this wraps; owner of the pipeline and of the §11.4.60 class list. Invoked once per write-mode run. |
| `scripts/testing/update_readme_badges.sh` | Also edits `README.md` content (the §11.4.259 badge row). Run it **before** this script: changing `README.md` makes the exports stale. |
| `scripts/testing/sync_issues_docs.sh` | The §11.4.22 doc-sync wrapper, which is documented as invoking this script so one doc-sync run refreshes Issues / Fixed / summaries / CONTINUATION / README together with their exports. |

## Testing

`bash tests/testing/test_sync_readme_export.sh` — hermetic (`mktemp -d`, trap cleanup, no network), with the
exporter replaced by a controlled stub so the wrapper's own logic is what is exercised.

Last verified: 2026-12-04, `total: PASS=35 FAIL=0`, `RESULT: PASS`. The same suite mutates a copy of the
wrapper twice (blank the `--check` gate; delete the verify-after-export block) and both mutants are caught
(2 and 5 failing assertions respectively), so the suite constrains the script rather than describing it.
