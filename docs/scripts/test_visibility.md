# `test_visibility.py` — unit tests of the routing and visibility rule

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [Exit codes](#exit-codes)
- [What it pins](#what-it-pins)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/issue_sync/tests/test_visibility.py` pins the rule that keeps a private item off a public tracker.
It is the cheapest place to get `canonical_repo` and `allowed_target` right, so it is tested exhaustively
here rather than discovered in production.

## Caller contract

```
cd scripts && python3 -W ignore -m unittest discover -s issue_sync/tests -p 'test_visibility.py'
```

No options, no arguments, no fixtures: pure functions with inline inputs.

## Exit codes

`unittest`'s own: `0` all pass, `1` otherwise.

## What it pins

- `canonical_repo` parses scp-like (`git@host:org/repo.git`), `https://`, `ssh://` and `git://` forms, lower-cases
  the result and strips `.git`.
- A GitLab issue web path (`group/proj/-/issues`) names the project, not the issue.
- A GitLab nested group keeps the whole group path; on a flat namespace an extra path segment means it is
  **not** a repo (`org/repo/issues` is not a repository called `issues`) and yields `None`.
- A failing probe is `undetermined`, never a guess; a probe returning a non-dict, or a `private` that is not
  a boolean, is `undetermined` too.
- `allowed_target` refuses `visibility-undetermined`, `not-owning-repo` and `private-to-public`, and allows
  only the owning repository's own trackers on any host.

## BLIND vs PASS

`undetermined` is a distinct answer from `public` and from `private`, and the routing rule treats it as a
block. A parse that returns `None` blocks rather than matching something by accident — which is why the
tests assert `None` for the malformed shapes and not merely "no exception".

## Related documents

`docs/scripts/visibility.md`, `docs/scripts/issue_sync.md`, `Constitution.md` §11.4.300(D).
