# Validation Harness Manual — `scripts/validation/` (verification run, paired mutation, PVL checker)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:51:21Z |
| Status | active |

## Table of contents

- [1. Purpose](#1-purpose)
- [2. Pieces](#2-pieces)
- [3. `run_verification.sh`](#3-run_verificationsh)
- [4. `meta_test_verification.sh`](#4-meta_test_verificationsh)
- [5. `check_provisional_verification_lines.py`](#5-check_provisional_verification_linespy)
- [6. Configuration](#6-configuration)
- [7. Honest boundary](#7-honest-boundary)

Reference documentation for `scripts/validation/`. Task-shaped walkthroughs are in
[`../guides/validation_guide.md`](../guides/validation_guide.md); recurring confusion is in
[`../faq/validation_faq.md`](../faq/validation_faq.md).

## 1. Purpose

This directory holds the deterministic **validation and verification** instruments: the harness that runs the
repository's V&V submodules, the paired mutation that proves that harness is not a bluff gate, and the readers that
check workable-item claims against real evidence. They implement §11.4.2 (recorded evidence) and §1.1 (mutation-paired
gates).

None of these tools decides whether a feature works; they decide whether the **verification machinery reports the
truth**.

## 2. Pieces

| File | Kind | Role |
| --- | --- | --- |
| `run_verification.sh` | harness | runs every required V&V submodule + framework check; global PASS/FAIL |
| `meta_test_verification.sh` | paired mutation | proves `run_verification.sh` fails when it should and passes when it should |
| `check_provisional_verification_lines.py` | checker | every PROVISIONAL-DONE item names a real, scheduled verification job in a closed grammar (§11.4.290) |
| `pvl_reading_table.py` | library | the character-reading table the PVL checker uses, derived from ICU (UTS #39 skeletons, NFKD, case folding, Default_Ignorable_Code_Point) rather than a hand-kept list |
| `enumerate_decision_mutants.py` | tool | enumerates decision mutants for the equivalent-mutant census |
| `decision_mutants_equivalent.tsv` | data | the recorded equivalent-mutant set the enumerator compares against |
| `git_env_class_census.py` | tool | classifies git environment inputs for the census |
| `run_verification.sh` / `meta_test_verification.sh` regression tests | tests | `test_meta_test_verification_r1_regression.sh`, `test_enumerate_decision_mutants*.sh` |

## 3. `run_verification.sh`

**Usage:** `bash scripts/validation/run_verification.sh` — no flags.

**Resolution:** derives `CONSTITUTION_ROOT` from its own location (`../..` from `scripts/validation`) and looks for
submodules in `${CONSTITUTION_ROOT}/submodules`.

**Two phases:**

1. **Required-submodule gate.** A hard-coded `REQUIRED_SUBMODULES` array (`verification`, `verify`, `repo-qa`,
   `repo-proof`, `donespec`, `agentic-validation`, `skill-doctor`, `verfix`, `MVT`, `wave-dpctf`,
   `mcp-audio-tweaker`, `video-quality-mcp`, `polyscreen-mcp`, `claude-video`, `watch-skill`, `anti_bluff`). Each must
   be a directory under `submodules/`. Any missing one is recorded as a failure and the script **exits 1 immediately** —
   it does not continue to the framework checks.
2. **Framework checks.** One `run_check` per submodule, each a presence contract (for example `README.md` exists, or
   `Cargo.toml` / `package.json` for the Rust and Node tools), executed with the submodule directory as `cwd`.

**Exit codes:** `0` when the failure list is empty (`ALL VERIFICATIONS PASSED`); `1` when any required submodule is
missing (early exit) or any framework check failed (`VERIFICATION FAILED`).

**Output contract:** a running `✓ PASS` / `✗ FAIL (exit code: N)` line per check, then a `=== SUMMARY ===` block
listing passed, failed and skipped names. `SKIPPED` is declared in the script but nothing currently adds to it —
a check is either run or it does not exist; absence of a check is never reported as a pass.

## 4. `meta_test_verification.sh`

**Usage:** `bash scripts/validation/meta_test_verification.sh` — no flags. **Exit 0** when both mutations behave as
required; **1** otherwise. The **last line** is the summary line (`=== meta-test verification: pass=N fail=M ===`).

**Method (CON-158):** the checked tree is **never** changed. Each mutation runs on a scratch root under `$TMPDIR`
(`mktemp -d`) holding a **copy** of `run_verification.sh` plus one symlink per real submodule.

| Step | Expectation | What it proves |
| --- | --- | --- |
| Mutation 1 | the real gate on a root **lacking** the `verification` submodule must **FAIL** | the gate catches the missing prerequisite |
| Mutation 2 | a copy with the `verification` requirement and check **removed** (a weakened gate that still parses) must **PASS** on the same root | the failure in mutation 1 came from that check and nothing else |
| Control | the real gate on the real tree (read-only) must **PASS** | the gate is not simply always-red |

**Known gap, stated in-source:** the scratch root is removed by an `EXIT` trap (TERM, INT and HUP also run it and are
ignored while it runs), but `SIGKILL` cannot run a trap, so after a KILL the scratch root stays under `$TMPDIR`. It
holds only symlinks to real submodules plus a copy of the gate, so `rm -rf` removes the links and leaves their targets
alone — but a tool that **follows** links (`find -L`, `cp -rL`, `chmod -R` with `-L`) would reach the checked tree.

## 5. `check_provisional_verification_lines.py`

**Usage:**
```
python3 -I scripts/validation/check_provisional_verification_lines.py \
        [--root DIR] [--targets FILE] [--today YYYY-MM-DD] [--due-window-days N] [DB]
```

**Defaults:** DB `docs/workable_items.db`; `--root` the current directory; `--targets`
`config/verification_targets.tsv` under the root; `--today` the UTC date; due window 60 days.

**Contract (§11.4.290):** an item counts as PROVISIONAL-DONE while its Status is `Ready for testing` or `In testing`,
and it must carry a verification line naming a real, scheduled verification job in a closed grammar. A provisional
claim with no scheduled job, or with a job the grammar cannot parse, is a finding.

## 6. Configuration

- **Submodule locations**: `constitution/submodules/<name>` — the REQUIRED list is source, not configuration; adding a
  required submodule is a code change with its own evidence.
- **Verification targets**: `config/verification_targets.tsv` under the root (override with `--targets`).
- **Workable-items DB**: `docs/workable_items.db` by default (override by positional argument).

## 7. Honest boundary

`run_verification.sh` proves the repository's V&V **tooling is present and loadable**, not that any feature works —
that stays with the gates, the runtime evidence and manual QA. A green harness with a missing behavioural check is a
green harness; the framework checks are presence contracts. `meta_test_verification.sh` proves the harness can fail,
not that it fails for every possible defect.
