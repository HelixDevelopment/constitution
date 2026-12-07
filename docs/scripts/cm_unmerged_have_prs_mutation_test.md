# scripts/gates/cm_unmerged_have_prs_mutation_test.sh — §1.1 paired mutation suite for `verify_unmerged_have_prs.sh`

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:40:22Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [The 21 cases, and what each one kills](#the-21-cases-and-what-each-one-kills)
- [Edge cases this suite pins](#edge-cases-this-suite-pins)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

The §1.1 proof that `scripts/sync/verify_unmerged_have_prs.sh` (the §11.4.302(E) verifier) is a
genuine instrument rather than decoration. A tool that only ever sees a clean tree proves
nothing: it must FAIL on the state the anchor forbids, and it must PASS on every legitimately
clean state. This suite plants both halves and requires the exact verdict each time.

It builds throwaway local repositories under `mktemp` — a bare "remote" (`git init --bare -b
main`) and a work clone — so the real repository is never touched and no network is used.
`protocol.file.allow=always` is injected through `GIT_CONFIG_*` so `ls-remote`/`push` against the
local bare remote work without changing any global config.

The tool's own logic is what is under test. The anchor also asks for a live run against the real
remotes; that is a separate act, and this suite does not stand in for it.

## Prerequisites

- `bash`, `git` (`command -v git` is checked; a missing `git` is exit 2, never a pass).
- The sibling tool `scripts/sync/verify_unmerged_have_prs.sh` must be readable (else exit 2 — a
  mutation suite for a missing tool is blind, not green).
- No network, no credentials, no device. Everything is local and disposable.

## Usage examples

```bash
# The whole proof
bash scripts/gates/cm_unmerged_have_prs_mutation_test.sh

# Read the paired tool it exercises
bash scripts/sync/verify_unmerged_have_prs.sh --help
```

Expected tail on a healthy tree:

```text
RESULT: pass=21 fail=0 (expected 21)
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all 21 cases matched their expected exit code — the verifier is load-bearing |
| `1` | at least one case differed, or the count was not 21 |
| `2` | environment failure: the tool is missing, `git` is missing, or `mktemp` failed |

Exit `2` deliberately shares a number with the verifier's own "cannot determine" code; here it
means *this suite* could not run. It is never `0`.

## The 21 cases, and what each one kills

**Clean states must be `0`** (the §11.4.201(1) false-positive guard — a verifier that refuses
everything is a FAIL-bluff of equal severity to one that passes everything):

| Case | State planted | Expected |
| --- | --- | --- |
| U1 | only `main` | 0 |
| U2 | a branch contained in `main` | 0 |
| U4 | a branch outside `main` with an open PR | 0 |
| U5 | exempt branch with a non-empty reason | 0 |
| U7 | *(see below — this row is the exception)* | 2 |
| U15 | glob exemption `wip/preserve-*` | 0 |
| U20 | two branches, both with PRs | 0 |
| U21 | PR list with a `#` comment, blank line and trailing spaces | 0 |

**Findings must be `1`**: U3 (branch outside `main`, no PR), U6 (empty-reason exemption row on a
`NO-PR` branch — the finding outranks the undecidable row), U10 (`NO-PR` branch plus an unknown
tip), U12 (PR list missing, a `NO-PR` branch present), U14 (`feature` and `feature-x2` must not
cover `feature-x` — exact whole-line match), U19 (two branches, one without a PR).

**Undecidable must be `2`, never `0`**: U7 (empty-reason exemption where the branch already has a
PR), U8 (exemption row without a TAB), U9 (branch tip not in the local object store), U11
(unreachable remote), U13 (PR list missing, only `main`), U16 (no base branch on the remote), U17
(no `--prs-file`/`--gh` at all — a usage error), U18 (`--branch trunk` absent on the remote).

## Edge cases this suite pins

- **U14 is the substring trap.** PR heads `feature` and `feature-x2` must both fail to cover
  branch `feature-x`. Any `grep -q` / prefix match regression turns this case red.
- **U6 vs U7 pin the precedence rule.** The same malformed exemption row yields `1` when a real
  finding exists and `2` when it does not — `1` outranks `2` outranks `0`.
- **U9 pins "not fetched" ≠ "merged".** A branch pushed from a *different* clone is unknown
  locally; reporting it `MERGED` would be the exact silent-clear the anchor forbids.
- **U21 pins input tolerance without relaxing matching.** Formatting noise in the PR list is
  absorbed; branch identity is still exact.

## Internal behaviour

`expect <name> <want> <got>` increments `PASS`/`FAIL` and prints one line per case; `run` invokes
the verifier with `--repo "$W" --quiet` and discards output before capturing `$?`; `mk` recreates
a fresh bare remote plus a two-commit work clone and empty PR/exemption files; `side <branch>
[base]` creates one commit outside `main`, pushes it as `<branch>`, and returns the checkout to
`main`. The suite prints `RESULT: pass=$PASS fail=$FAIL (expected 21)` and exits `0` only when
`FAIL=0` AND `PASS=21` — a suite that silently ran fewer cases is a failure, not a pass.

## Related scripts

- `scripts/sync/verify_unmerged_have_prs.sh` — the tool under test.
- `docs/scripts/verify_unmerged_have_prs.md` — its user guide, which documents the exit contract
  and the classification this suite exercises.
- `scripts/sync/verify_upstream_parity.sh` — the sibling §11.4.299 read-back verifier.
- `Constitution.md` §1.1, §11.4.302, §11.4.297, §11.4.299, §11.4.107(10), §11.4.201(1).

## Last verified date

2026-12-05 — the suite was executed on this tree: `RESULT: pass=21 fail=0 (expected 21)`, exit 0.
Every case name, plant and expectation in the tables above is read from the script itself
(`scripts/gates/cm_unmerged_have_prs_mutation_test.sh`), not inferred from the result.
