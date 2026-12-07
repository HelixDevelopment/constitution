# sync_governance_twins.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [The badge consequence worth knowing](#the-badge-consequence-worth-knowing)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Regenerates the `.html` + `.pdf` **twins** of the six root governance documents:

`Constitution` · `CLAUDE` · `AGENTS` · `QWEN` · `GEMINI` · `CHANGELOG`

Why it exists (measured 2026-12-04): the README Twins badge read **`1/7 current` RED**. Only `README` had
siblings, because `README` is a §11.4.60 class instance and `export_docs_formats.sh`'s class set stops at the
eight fixed classes. The root governance documents are **not** class instances, so nothing ever produced their
twins — and nothing reported their absence either. The badge was the only thing that noticed, and the badge
alone would have gone green on a 1-byte file.

This script is the missing producer. It is deliberately a **thin wrapper**, not a second exporter:
`export_docs_formats.sh` owns the markdown→HTML→PDF pipeline, the HTML sanitizer, and the artifact verification,
and now accepts `--extra-md` for documents outside its class set. A second pipeline would drift
(§11.4.227 extend-don't-duplicate).

## Prerequisites

- `pandoc` and `weasyprint` on `PATH` (the exporter's own toolchain; absent → exit 4, nothing faked).
- The export switch enabled for this repository: `docs/context/doc_export.policy` containing `enabled=1`.
  With the switch off, the exporter SKIPs and produces nothing — this wrapper reports that honestly rather
  than inventing a twin.

## Usage examples

```bash
# regenerate every governance twin
bash scripts/testing/sync_governance_twins.sh

# release gate: are the twins current? (writes nothing)
bash scripts/testing/sync_governance_twins.sh --check

# check a different checkout
bash scripts/testing/sync_governance_twins.sh --root /path/to/repo --check
```

Exit codes: `0` success / twins current, `1` a twin is missing or stale (check mode) or the export failed,
`2` usage error or no governance document found.

## Edge cases

- **A governance document that is not present** is reported by name and skipped — an absent source is not an
  error, but it is never silently dropped (§11.4.201(6): an absent instance and a clean instance must not look
  the same).
- **`--check` before any generation** fails: a missing twin is never "current".
- **A document edited after its twins** fails `--check` until the twins are regenerated.
- **A degenerate output** (≤ 1024 bytes, unclosed HTML, or no `%PDF-` header) fails the post-export
  verification even if the exporter exited 0 — presence is never mistaken for correctness (§11.4.38).
- **The exporter is resolved beside this script**, not under `--root`: it is tooling, not data in the checked
  root. Resolving it from `--root` made the wrapper unusable against any root other than the repository itself
  (caught by the fixture test).

## Internal behaviour

1. Determines which governance documents exist under `--root`.
2. In write mode: invokes `export_docs_formats.sh --extra-md <doc>` for each, which reuses the shared
   `process_one` path — the same sanitizer and the same checks the class instances get.
3. Verifies every produced twin itself (size floor, closed `</html>`, `%PDF-` magic) and fails if any check
   does not hold, rather than trusting the exporter's exit status.
4. In `--check` mode: compares mtimes only, writes nothing.

## The badge consequence worth knowing

`compute_badges.sh` judges twins by **git commit time**, not filesystem mtime. Generating the twins is not
enough to turn the badge green: they must be **committed**, in a commit at least as new as the last commit
touching the corresponding `.md`. A regenerated-but-uncommitted twin still reads as stale — which is the
correct behaviour (an uncommitted twin is not delivered to anyone reading the repository).

## Related scripts

- `scripts/testing/export_docs_formats.sh` — the exporter this wraps (`--extra-md` is the seam).
- `scripts/testing/sync_readme_export.sh` — the same thin-wrapper pattern for `README`.
- `scripts/testing/sync_issues_docs.sh` — the Issues/Fixed/summary doc-set sync (§11.4.22).
- `scripts/badges/compute_badges.sh` — computes the Twins badge from git commit times.
- `tests/testing/test_sync_governance_twins.sh` — 8 cases incl. a paired mutation proving `--extra-md` is
  load-bearing.

## Last verified

2026-12-04 — `bash tests/testing/test_sync_governance_twins.sh` → `total: PASS=8 FAIL=0`; a real run produced
twins for all six documents (`Constitution` 2.5 MB html / 2.8 MB pdf, `CLAUDE` 750 KB / 848 KB, and so on).
