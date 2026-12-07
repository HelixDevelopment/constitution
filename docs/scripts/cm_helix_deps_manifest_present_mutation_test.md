# cm_helix_deps_manifest_present_mutation_test.sh — the §1.1 proof that every own-org manifest class is classified, and that the engine's own defects are catchable

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:17:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Part 1 — fixture classification](#part-1-fixture-classification)
  - [Part 2 — engine mutants](#part-2-engine-mutants)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_helix_deps_manifest_present.sh` (`CM-HELIX-DEPS-MANIFEST-PRESENT`,
§11.4.31). The gate asserts every own-org repository carries a tracked `helix-deps.yaml` in the
§11.4.31 schema.

Two parts, and the second is the part most gates in this directory lack.

### Part 1 — fixture classification

Throwaway git trees only; the real repository is never touched.

| Expected | Fixtures |
| --- | --- |
| PASS | `CLEAN` (root + own-org leaf with manifests; a third-party leaf **without** one is golden-FALSE) · `HUB-CLEAN` (`constitution/submodules/x` own-org with a manifest) · `SYMLINK-LEAF` (an own-org leaf that is a symlink to a real checkout) |
| FAIL | `MISSING-LEAF` · `MISSING-ROOT` · `MALFORMED` (an https `ssh_url`) · `UNTRACKED` · `UNDECLARED` · `NESTED-OWNORG` · `HUB-LEAF-MISSING` · `HUBNAME-NESTED` (someone else's `constitution.git` nested in a leaf) · `CONFLICT-RES` (`conflict_resolution` other than `operator-required`) · `REL-NESTED-OWN` (a leaf nests `../Containers.git`, resolving to its own organisation) |
| BLIND | `UNINIT` (own-org leaf declared but not checked out) · `ENGINE-MISSING` · `EMPTY-GITDIR` (a leaf directory holding only an empty `.git` — not a checkout) · `REL-ROOT-UNRES` (a root-level relative URL with no root remote to resolve it against) |

`EMPTY-GITDIR` is the trap: a directory that *looks* initialised and is not. `REL-NESTED-OWN` is the
§11.4.28(C) nesting rule caught through a **relative** URL, which a naive string comparison misses.

### Part 2 — engine mutants

The engine is copied to a scratch dir, one defect injected per mutant, and the gate is pointed at it
through `HELIX_DEPS_ENGINE`. Each mutant MUST change at least one fixture verdict (be KILLED); a
surviving mutant means the gate cannot see that defect class. Seventeen mutants (`M14`–`M17` among
them: unchecked `conflict_resolution`; `is-checkout` without the `toplevel` comparison; without
`realpath`; relative URLs never unresolved).

This is the structural answer to "who tests the tester": the gate's own engine is the subject, not
just the fixtures.

## Prerequisites

`bash`, `git`, `python3` with PyYAML, `sed`, and a writable `${TMPDIR:-/tmp}`. Clears the caller's
repository-locating git variables first (`CL_GIT_SCRUB_VARS`).

## Usage examples

```bash
bash scripts/gates/cm_helix_deps_manifest_present_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS` — every fixture classified as expected and every mutant killed |
| `1` | `META FAIL` — a misclassification, or a `mutant … SURVIVED` |
| `2` | environment error |

House convention including `2`.

## What a FAIL means, and the top three causes

1. **`M15`–`M17` survived** — `is-checkout` accepts a directory that is not the checkout of that
   repository, or relative URLs are never unresolved. Both admit a manifest for a repository that is
   not there.
2. **`EMPTY-GITDIR` classified PASS or FAIL instead of BLIND** — an empty `.git` is being read as a
   checkout, so the gate asserts about content it never saw.
3. **`REL-NESTED-OWN` passed** — a relative nested URL resolving to our own organisation escapes the
   nesting rule, which is the §11.4.28(C) defect that made the rule necessary.

## Related scripts

- `scripts/gates/cm_helix_deps_manifest_present.sh` — the gate.
- `scripts/deps_manifest/helix_deps_manifest.py` — the engine under mutation.
- `scripts/gates/cm_helix_deps_ref_matches_gitlink_mutation_test.sh`, `cm_hub_engine_no_ownorg_nesting_mutation_test.sh` — the sibling §11.4.31/§11.4.28(C) pairs.
- `Constitution.md` §1.1, §11.4.31, §11.4.28(C), §11.4.233(G).

## Last verified

2026-12-05T04:17:00Z — read directly from
`scripts/gates/cm_helix_deps_manifest_present_mutation_test.sh` (lines 1–30 and the mutant tail). Not executed here.
