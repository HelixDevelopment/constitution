# cm_gitlink_on_remote_mutation_test.sh — the §1.1 proof that an unpublished gitlink is caught, and that "cannot prove" is BLIND

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:53:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_gitlink_on_remote.sh`: a submodule gitlink must point at a commit the
remote actually has. This is the defence against a parent repo that records a commit existing only
on the author's machine — a fresh clone then fails to check it out (§11.4.28, §11.4.113, §11.4.233(G)).

The fixture is fully local (a bare "remote" plus a parent repo with one real submodule cloned over
`file://`), so **no network is used** but every case is a real git relationship.

| Case | Fixture | Gate verdict expected |
| --- | --- | --- |
| `0` | control: the gitlink is a commit the remote has | `0` PASS |
| `1` | **the mutation**: the nested checkout moves ahead by a LOCAL commit and the parent records it | `1` UNPUBLISHED |
| `2` | the nested repository and its gitdir are gone | `2` BLIND |
| `3` | a **shallow** nested clone holding an unpublished local commit — absence is unprovable | `2` BLIND |
| `4` | an index with no gitlink — the instrument sees nothing | `2` BLIND |
| `5` | `--online`: the recorded commit is a tip on the remote the nested repo never fetched | `0` PASS — and the same state **without** `--online` is not a PASS |
| `6` | no remote refs fetched at all | `2` BLIND |
| `8` | a local, never-pushed **tag** and a local branch `local/x` on an unpushed commit | `1` UNPUBLISHED |
| `9` | a foreign remote `backup` (other URL) whose `refs/remotes/backup/main` holds the unpushed commit | `1` UNPUBLISHED |
| `10` | HEAD records the unpushed commit while the index was restored to a published pin | default (index) run passes; `--rev HEAD` → `1` |
| `11` | `--online` on an unpublished commit whose remote tips are all fetched locally | `1` (never upgraded) |
| `12`, `7` | **self-checks**: mutants of the gate (containment test neutered; `--online` upgrading on any `ls-remote` output; local branches counted as published; `--contains` disabled) must each pass the bad pin that the real gate refuses | detected |

Case `5`/`11` together are the interesting pair: `--online` is a real upgrade of evidence, and the
test requires it to be an upgrade **and** not to become a blanket pass. Cases `2`/`3`/`4`/`6` are
the BLIND half — an unprovable absence must never read as "published".

## Prerequisites

`bash`, `git` (`protocol.file.allow=always` is set on the fixture git), `mktemp -d`. Clears the
caller's repository-locating git variables first (`CL_GIT_SCRUB_VARS`). Fixtures live under
`$TMPDIR` and are removed on `EXIT`.

## Usage examples

```bash
bash scripts/gates/cm_gitlink_on_remote_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every expectation held |
| `1` | an expectation was violated |
| `2` | the gate is missing |

House convention including `2`. Note that `2` here means **gate missing**, while the gate's own `2`
means BLIND — the fixture cases `2`/`3`/`4`/`6` *expect* the gate to return `2`, so the two
meanings collide in a single log. Read the `ok / FAIL - want rc=N got rc=M` lines.

## What a FAIL means, and the top three causes

1. **Case `1` passed** — a locally-only commit is accepted as published. Every fresh clone then
   fails on that submodule, and the defect surfaces only at the worst moment.
2. **Case `3` or `6` passed** — an unprovable state is reported as published. Shallow clones and
   unfetched remotes cannot prove absence; they must be BLIND (§11.4.201(4)).
3. **A self-check (case `7`/`12`) was not detected** — a mutant of the gate passed the bad pin.
   The assertion is then pinned by nothing, and the gate's GREEN stops meaning anything.

## Related scripts

- `scripts/gates/cm_gitlink_on_remote.sh` — the gate.
- `scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh`, `cm_helix_deps_ref_matches_gitlink_mutation_test.sh` — the sibling submodule-pin pairs.
- `Constitution.md` §1.1, §11.4.28, §11.4.113, §11.4.233(G).

## Last verified

2026-12-05T03:53:00Z — read directly from `scripts/gates/cm_gitlink_on_remote_mutation_test.sh`
(lines 1–45). Not executed here.
