# cm_no_active_ci.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Implements the `CM-NO-ACTIVE-CI` gate named by §11.4.156. It answers one
question, mechanically: **is any active CI/CD provider config tracked at the
root of this repository?** A push to a repository that answers "yes" starts a
remote runner, which §11.4.156 forbids absolutely — enforcement is the LOCAL
git-hook ritual (§11.4.75) plus the pre-tag sweep (§11.4.40), never a provider.

The audit runs over `git ls-files`, i.e. over what a push would actually
deliver, not over what the working tree merely contains (§11.4.200: verify the
delivered artifact).

Verdicts: `0` PASS · `1` FAIL · `2` BLIND · `64` usage.

## Prerequisites

`bash`, `git` (the audited directory must be a git repository), `awk`, `grep`,
`mktemp`. Nothing is written; nothing leaves the host.

## Usage examples

```bash
# audit this repository
scripts/gates/cm_no_active_ci.sh

# audit another checkout (quiet: PASS lines suppressed, FAIL/BLIND always shown)
scripts/gates/cm_no_active_ci.sh --root /path/to/consumer --quiet

# the §11.4.156(E) pre-push one-liner this gate generalises
git ls-files | grep -E '^\.github/workflows/.*\.ya?ml$|^\.gitlab-ci\.yml$'
```

A FAIL names the offending path, its provider and the canonical fix:

```
❌ FAIL  C2 ACTIVE CI config tracked: .github/workflows/ci.yml (provider: GitHub Actions)
         — §11.4.156(A) forbids it at the repository root; canonical fix: delete it,
         or rename it to '<file>.disabled-local-only' so no push triggers a run
```

## Edge cases

* **A renamed workflow is not a violation.** §11.4.156(B) accepts deleting the
  config OR renaming it to a non-active name (the §11.4.75
  `.disabled` / `.disabled-local-only` convention), because a provider triggers
  only on its exact filename. The matcher therefore skips a path whose final
  component carries either suffix.
* **Vendored trees are out of scope by construction.** §11.4.156(C): a
  third-party tree that carries its own `.github/workflows` BELOW the root is
  inert (a provider never executes a non-root config) and must never be
  mass-edited. Every pattern is root-anchored, so `vendor/x/.github/workflows/ci.yml`
  is not a hit — and the control needle asserts that negative explicitly.
* **A live `on:` trigger behind `if: false` jobs is still a violation.** The
  gate decides on the FILENAME, exactly as §11.4.156(A)/(B) define activeness; it
  never reads content to excuse an actively-named file.
* **Empty index = BLIND, never PASS.** On a non-repository or a repository with
  no tracked files every forbidden-pattern audit passes vacuously; the gate
  refuses that reading (§11.4.201(6)).
* **Provider server settings are not reachable from here.** Org-default required
  workflows, branch-protection required checks and provider-side scheduled
  exports cannot be disabled by a file. §11.4.156's own honest boundary says the
  agent documents what it cannot reach rather than claim completeness; this gate
  is a file-level fact nothing more.

## Internal behaviour

1. **Control needle first.** One synthetic path list carries two planted
   positives (`.github/workflows/ci.yml`, `.gitlab-ci.yml`) and three negatives
   (a `.disabled-local-only`-renamed workflow, a vendored nested workflow, and
   `githubXworkflows/ci.yml` — which matches only if the registry lost its `\.`
   escapes on the way into the matcher). The matcher must report exactly two
   hits, one per provider, and no negative; otherwise the gate is BLIND.
   The registry is handed to `awk` through a FILE, never `awk -v`, because `-v`
   performs escape processing and silently degrades `\.` to a wildcard `.`
   (measured: `awk: warning: escape sequence '\.' treated as plain '.'`).
2. **C1 index** — `git ls-files` must succeed and be non-empty.
3. **C3 provider registry** — the root-anchored provider set must be non-empty,
   checked BEFORE C2 so C2 cannot pass by matching nothing.
4. **C2** — no tracked path matches an active provider pattern. Providers
   covered: GitHub Actions, GitLab CI + `.gitlab/` includes, Jenkins, CircleCI,
   Travis CI, Drone, Woodpecker, Bitbucket Pipelines, Azure Pipelines, AppVeyor,
   Buildkite, TeamCity, Codefresh, Semaphore.

## Related scripts

* `scripts/gates/cm_no_active_ci_mutation_test.sh` — the paired §1.1 mutation
  test (8 golden cases + an identity control + 4 one-place mutants, all RUN).
* `scripts/gates/cm_gitignore_precommit_audit` family and the §11.4.30
  repository-hygiene audit — a different forbidden-class matrix (what may be
  VERSIONED), not this one (what may TRIGGER).
* `scripts/hooks/` — the local §11.4.75 hook ritual that replaces the remote
  runner §11.4.156 disables.

## Last verified

2026-12-06 — real tree: PASS (13173 tracked paths, 15 provider patterns, 0 active
configs). Mutation harness: `SUMMARY pass=13 fail=0`, `MUTATION PAIR VALID`
(G1 clean 0 · G2 GitHub Actions 1 · G3 GitLab CI 1 · G4 disabled-form .yml 0 ·
G5 vendored nested 0 · G6 Jenkinsfile 1 · G7 non-repo 2 BLIND ·
G8 Jenkinsfile.disabled-local-only 0).
