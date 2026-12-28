# scripts/upstream_forks — third-party fork register component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/upstream_forks/` renders and checks the third-party upstream register for §11.4.305 (fork, fix,
contribute, return). Two files are involved: the register document `docs/third_party/upstream_fork_register.md`
and the machine fork register `docs/dependencies/upstream_forks.tsv`. The renderer fills the document's four
generated blocks from tracked data; the checker verifies the document and the TSV against their sources.

## Entry points

| File | Role |
| --- | --- |
| `render_register.py` | renders the blocks `register-table`, `bindings`, `tp05-patches`, `id-mapping` ([guide](render_register.md)) |
| `check_upstream_fork_register.py` | integrity and schema check ([guide](check_upstream_fork_register.md)) |

## Usage

```bash
python3 scripts/upstream_forks/render_register.py [--repo DIR] [--db SQLITE] (--print | --write)
python3 scripts/upstream_forks/check_upstream_fork_register.py [--repo DIR] [--db SQLITE] [--anchor CONSTITUTION_MD] \
    [--offline] [--timeout SECONDS] [--print-manifest]
```

## Inputs and outputs

- The renderer reads `docs/third_party/{candidates,id_mapping,codegraph_patches,sources}.tsv`,
  `docs/dependencies/upstream_forks.tsv` and `docs/workable_items.db` (read-only). `--print` writes the blocks
  to stdout; `--write` rewrites only the blocks in the register. Exit 0 rendered, 1 a source was refused (the
  reason names file and row), 2 an uncaught internal error (the traceback is redacted first), 64 usage. Rendering is a pure function of the data.
- The checker compares the generated blocks byte for byte, checks character set, tables, markup, item ids and
  claim shapes with closed grammars, verifies cited files against `SHA256SUMS`, and checks the fork TSV against
  clause (F) of §11.4.305 read from `--anchor`. Without `--offline` it probes each distinct GitHub repository
  with an anonymous `git ls-remote --heads`. Its exit codes include 3 for PASS-OFFLINE, which is never a pass,
  and 64 for usage; read the script header for the full list.

## Tests

Under `scripts/upstream_forks/tests/`: `test_render_register.py`, `test_check_upstream_fork_register.sh` (an entry) with its `.py` twin (a manifest `member` run by the
shell entry, not an entry of its own), `test_real_upstream_fork_register.sh` (runs the checker with `--offline` on this repository's real
register) and `test_real_row_judged.sh`. All are default-tier entries in the full-suite manifest.

## Honest limits

- An offline run proves the register's internal consistency only; it does not prove any upstream state.
- Probes are anonymous, so a private or unreachable repository reads as not found or timed out.
- Fork-transition checks live elsewhere ([upstream_fork_transitions_check](upstream_fork_transitions_check.md)).

## Related guides

- [render_register](render_register.md), [check_upstream_fork_register](check_upstream_fork_register.md),
  [test_render_register](test_render_register.md), [test_check_upstream_fork_register](test_check_upstream_fork_register.md),
  [test_real_upstream_fork_register](test_real_upstream_fork_register.md), [Script guides index](README.md)
