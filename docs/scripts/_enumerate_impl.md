# _enumerate_impl.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:22:00Z |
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

`_enumerate_impl.py` is the **real implementation behind `consumers/enumerate.sh`**: it discovers the set of
projects that consume the constitution, from three independent sources, and emits the project set that
`audit.py` then examines.

It is not a cosmetic indirection. The shell wrapper exists so operators have a `$FC`-shaped entry point and a
shell-shaped exit contract; this module holds the probes, the cross-check and the needles.

Contract: `consumer-audit-and-migration.md` CA-001..CA-005. Guard: `tests/test_consumer_enumerate_red.sh`
(T166).

## Prerequisites

- `python3`.
- `gh` for the GitHub probe, `glab` for the GitLab probe (most configured orgs are GitHub-only, so a missing
  GitLab namespace is normal, not an error).
- A `consumers.json` declaring `github_orgs`, `gitlab_orgs`, `local_clone_roots`, `known_consumer` and
  `known_non_consumer`.

## Usage examples

```bash
sh scripts/fastcycle/consumers/enumerate.sh \
  --config fastcycle.yaml --consumers consumers.json --out consumers_set.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Enumeration complete; every configured source answered. |
| `1` | A determinism mismatch between two runs of the same enumeration. |
| `2` | Usage error: missing/unparseable config or consumers file, missing required keys. |
| `3` | A **needle failure** — `known_consumer` absent from, or `known_non_consumer` present in, the final set. |
| `4` | `BLIND` — no honest project set is possible. |
| `5` | **Degraded** — some orgs/repos could not be enumerated. |

Exit `5` is the row a caller must not collapse: it is not "fewer consumers exist", it is "the enumeration
itself has holes". `audit.py summary` turns a `5` into a refused, untrusted summary
(`coverage_trusted=false`, exit `1`) — that propagation is deliberate.

## Internal behaviour

- **Three independent sources, cross-checked** (CA-001/CA-002): (1) the authoritative GitHub contents probe —
  `gh api repos/<org>/<repo>/contents/constitution`, looking for a root-path entry whose `type` is
  `submodule`; (2) the same probe via `glab` over configured GitLab groups; (3) a depth-1 local filesystem
  scan of `local_clone_roots` that distinguishes `submodule` (a `constitution` gitlink at HEAD) from
  `text-only-inheritance` (a `CLAUDE.md` carrying the inheritance-pointer heading with no gitlink).
  Every project records which sources hit it (`source_agreement`), so a project found by one source only is
  visible as such rather than presented as equally certain.
- **GitHub code search is never used as a source** (CA-002). T166 records that as a required *failed*
  needle: the tool must not quietly acquire a fourth source.
- **Redirects are applied before keying** (CA-003): a renamed repo is one `project_id`, not two.
- **A `gh`/`glab` call that cannot answer degrades to `status: "org-not-found"` and exit `5`** (§11.4.201(6))
  rather than folding "we could not ask" into "there is nothing there".

## Edge cases

- **An org that exists but has only empty repos** must not make every run exit `5`; the degradation is scoped
  to the org that failed, and the run reports it.
- **A configured GitLab group that does not exist** is normal (GitHub-only orgs) and reported as no hits —
  not a crash and not exit `5`.
- **`known_consumer` missing from the set** is exit `3` regardless of how plausible the rest of the set
  looks; that needle is what proves the probes can see at all.
- **Two runs disagreeing** on the same inputs is exit `1` — the enumeration is treated as a measurement, and
  a non-deterministic measurement is refused.

## Related scripts

- `enumerate.sh` — the shell entry point and the operator-facing contract.
- `audit.py` — consumes this set and reacts to exit `5`.
- `_layout.py` — the shared constitution-path resolver and git-env scrubber the consumer tools use.
