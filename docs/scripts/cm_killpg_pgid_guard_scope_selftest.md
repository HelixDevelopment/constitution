# cm_killpg_pgid_guard_scope_selftest.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [What it proves](#what-it-proves)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The **scope** test and paired mutation for `CM-KILLPG-PGID-GUARD` (**§11.4.263**), separate from the gate's own
signal-detection logic.

### What it proves
The gate prunes third-party code from its scan. A prune rule that is too broad silently narrows the scan, and a
narrowed scan that reports nothing looks exactly like a clean tree — the §11.4.201(6) false null. This harness
proves the prune rule is **exactly** as narrow as claimed.

**The only prune rule** (`scripts/lib/third_party_prune.sh`) is:

> an exact, unambiguous **recorded gitlink** that the **index copy** of a tracked `helix-deps.yaml` marks
> `third_party: true`.

Custody is the **index entry**: worktree bytes whose hash equals the stage-0 mode-`100644` index sha; the object
store is never read; **any** byte / mode / type difference is refused; git runs under `env -i`.

**No URL / own-org rule exists.** Every unmarked submodule is scanned — whatever organisation its URL names and
whatever declaration files a repository carries. `--include-third-party` opts back in.

This is round 5's structural replacement of an earlier design that inferred prunes from URLs and organisation
names; the harness asserts the retired `--own-orgs` flag is now an **unknown argument (exit 2)**, never silently
accepted.

## Prerequisites
- `bash`, `git`.
- `scripts/lib/third_party_prune.sh` and `scripts/gates/cm_killpg_pgid_guard.sh` in the tree.
- Builds its own fixture repositories in a private `mktemp -d` (trap-cleaned). Read-only on the real repo; all
  fixtures are inert.

## Usage examples
```bash
# run the whole scope proof
bash scripts/gates/cm_killpg_pgid_guard_scope_selftest.sh
```
**No flags.** The script takes no arguments; it drives the gate itself against fixture trees it creates.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every scope assertion holds. |
| `1` | At least one assertion FAILed — printed as `FAIL: <detail>`. |
| `2` | The private `mktemp -d` could not be created. |

Each fixture case prints `OK:` or `FAIL:` and sets `rc=1` on failure, so the exit code is the conjunction of the
whole table. There is no BLIND code and no PASS/skip ambiguity: every case either observed the expected verdict
or it did not. A **fixture build failure is a hard FAIL** (not a skip) — a broken fixture would otherwise make
its assertion vacuous.

## Edge cases
- **Fixtures are real git repositories**, built with `GIT_CONFIG_GLOBAL=/dev/null`, `core.hooksPath=/dev/null`
  and `protocol.file.allow=always`, so a host's git config cannot change the outcome.
- **`TMP` is made absolute** (`cd "$TMP" && pwd -P`). A **relative `TMPDIR` made every `file://` submodule add
  fail** (review F9) — that is a measured fix, not a precaution.
- **Nested-submodule and manifest-mismatch cases are covered**, along with a manifest marked
  `third_party: true` for a *different* path (must not prune), an unmarked submodule under an own-org URL (must
  be scanned), and a repo carrying no declaration file at all (must be scanned).
- **The `--own-orgs` case is a regression guard.** It asserts the retired flag exits 2 rather than being
  silently accepted, so the old broad-prune behaviour cannot creep back in as a tolerated argument.
- **Honest scope (§11.4.6).** This harness proves the **scope rule** is narrow. It says nothing about the gate's
  detection accuracy for a given language — that is the gate's own mutation test.

## Internal behaviour
Unsets the caller's repository-locating `GIT_*` variables, creates and absolutises `TMP`, sets a trap. Helper
functions `mkrepo`, `addsub`, `manifest`, `commitall` build each fixture; each case then invokes the gate against
the fixture and compares the exit code and output to the expected scope verdict via `ok` / `bad`. `rc` is 1 if
any case failed; exit 0 only when the whole table held. Real-repo access is read-only.

## Related scripts
- `scripts/gates/cm_killpg_pgid_guard.sh` — the gate whose scope this proves (documented as `cm_killpg_pgid_guard`).
- `scripts/lib/third_party_prune.sh` — the single, exact prune rule under test.
- `scripts/gates/cm_killpg_pgid_guard_mutation_test.sh` — the gate's own §1.1 mutation test.
- `scripts/validation/git_env_class_census.py` — checks the `GIT_*` scrub list this harness depends on.

## Last verified
2026-12-04 — the prune rule, the custody-by-index-entry design, the retired `--own-orgs` regression guard, the
fixture discipline and exit contract read from `scripts/gates/cm_killpg_pgid_guard_scope_selftest.sh` (1240
lines) in this worktree.
