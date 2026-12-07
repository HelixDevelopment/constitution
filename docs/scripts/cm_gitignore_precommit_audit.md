# cm_gitignore_precommit_audit.sh — CM-GITIGNORE-PRECOMMIT-AUDIT gate user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Environment variables](#environment-variables)
  - [Why `*.log` and `dist/` are NOT in the default class list](#why-log-and-dist-are-not-in-the-default-class-list)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

§11.4.30 requires every module, submodule, service and application to ship a
proper `.gitignore`, and states the load-bearing invariant verbatim: *"ignore-line
alone is not enough — no file matching forbidden patterns may be tracked."*

`CM-GITIGNORE-PRECOMMIT-AUDIT` checks both halves:

* the ignore file exists, is non-empty, and carries the declared secret rules;
* the git INDEX is scanned: no tracked path may match a declared forbidden class.

It works out of the box: the root, the ignore filename and the class list are all
consumer DATA with defaults, and nothing knows a project's name or layout.

## Prerequisites

* `bash` 4.2+, `git`, `python3`, `mktemp`.
* The project must be a git work tree. A non-repository is a `SKIP 3`, never a
  PASS.

## Usage examples

```bash
# default: <git top-level>/.gitignore
scripts/gates/cm_gitignore_precommit_audit.sh

# explicit root and ignore file
scripts/gates/cm_gitignore_precommit_audit.sh --root /path/to/module --ignore .gitignore

# a project that also bans captured logs from the index
CM_GITIGNORE_CLASSES='(^|/)\.env(\.[A-Za-z0-9_-]+)?$;\.log$;(^|/)dist/' \
CM_GITIGNORE_IGNORE_EXCEPTIONS='(^|/)\.env\.example$;(^|/)tests/evidence/.*\.log$' \
  scripts/gates/cm_gitignore_precommit_audit.sh

# quiet mode for CI
scripts/gates/cm_gitignore_precommit_audit.sh --quiet
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Environment variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_GITIGNORE_ROOT` | git top-level of `$PWD`, else the tree above the script | project root |
| `CM_GITIGNORE_FILE` | `.gitignore` | ignore file to read |
| `CM_GITIGNORE_CLASSES` | sensitive data (`.env`, SSH/cert keys), caches (`node_modules/`, `__pycache__/`), compiled artefacts (`*.pyc|*.class|*.so|*.exe|*.o`), temp files (`*.tmp|*.swp`), OS state (`.DS_Store`), coverage output — `;`-separated EREs | forbidden-TRACKED classes |
| `CM_GITIGNORE_IGNORE_EXCEPTIONS` | `(^|/)\.env\.example$` | allowed paths inside those classes |
| `CM_GITIGNORE_REQUIRED_RULES` | `.env` | literals that MUST appear in the ignore file |
| `CM_GITIGNORE_QUIET` | `0` | `1` suppresses PASS lines |

### Why `*.log` and `dist/` are NOT in the default class list

§11.4.30 lists generated logs and build output among the forbidden classes, but a
captured evidence log (§11.4.5 / §11.4.69) and a test fixture's `dist/` tree are
legitimate TRACKED content. A blanket default refused 1454 real, intentional paths
in this repository while catching nothing harmful — the exact §11.4.201(1)
false-positive failure. A consumer that bans them sets `CM_GITIGNORE_CLASSES`
explicitly (see the third usage example), usually together with an exception for
its evidence directories.

## Edge cases

* **Not a git work tree** ⇒ `SKIP 3`. There is no index to audit; a PASS would be
  a claim about nothing.
* **Empty index** (`git init` with nothing added) ⇒ `BLIND 2`. A zero-path scan
  and a clean index read identically (§11.4.201(6)).
* **Control needle** — before the real scan a synthetic path list containing a
  planted `.env` and a planted `node_modules/` path is run through the SAME
  detector. If it does not return exactly those two hits, the gate exits
  `BLIND 2` rather than reporting a clean index.
* **Missing ignore file** ⇒ `FAIL` on C1 even when the index is clean: the anchor
  requires the file itself, not only the outcome.
* **Ignore file without the declared rule** ⇒ `FAIL` on C3 (default: the `.env`
  secret rule). This is a rule-PRESENCE check; C2 is the invariant that binds.
* **Already tracked violation** — the remedy is to un-stage the path, add the
  ignore rule, and scrub it if it already reached history. The gate is read-only:
  it never un-stages or rewrites anything.
* **Path-only instrument** — C2 sees tracked PATHS, not contents, so a secret
  committed under an innocuous filename is out of its reach. Content scanning is
  §11.4.10 / §11.4.303 territory.

## Internal behaviour

1. Parse arguments and environment; discover the root.
2. Confirm the root is a git work tree (`git -C <root> rev-parse
   --is-inside-work-tree`); otherwise `SKIP 3`.
3. Run the needle list through `detector` (C0).
4. Check the ignore file exists and has at least one rule line (C1).
5. Enumerate `git -C <root> ls-files`; zero paths ⇒ `BLIND 2` (C4).
6. Run the tracked list through `detector` (C2) and print one FAIL per hit.
7. Check each required rule literal is present in the ignore file (C3).
8. Exit `1` if any violation, else `0`.

`detector` is a `python3` filter: it applies the exception EREs first (a match
short-circuits and the path is allowed), then any class ERE.

## Related scripts

* `scripts/gates/cm_gitignore_precommit_audit_mutation_test.sh` — the paired §1.1
  mutation test. It builds real throw-away git repositories under `mktemp` and
  genuinely ADDS a `.env` and an `id_rsa` to their indexes, plus the
  no-ignore-file, no-rule, non-repo and empty-index cases.
* `scripts/gates/credential_scan_lib`-based scans and §11.4.303 tooling — the
  CONTENT half of credential hygiene this gate does not claim.
* `scripts/verify-all-constitution-rules.sh` — the §11.4.32 sweep that runs the
  declared check set, including this gate's row.

## Last verified date

2026-12-07 — run against this repository: `13583 tracked path(s), 0 violation(s)`;
paired mutation test `8/8` cases behaved as required.
