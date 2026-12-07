# cm_canonical_root_clarity.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The `CM-CANONICAL-ROOT-CLARITY` gate for **§11.4.35**. That anchor fixes the *direction* of inheritance: the
constitution submodule's three files (`Constitution.md` / `CLAUDE.md` / `AGENTS.md`) **are** the canonical root
— they are the source of inheritance and are never themselves consumers — while the consuming project's
repo-root `CLAUDE.md` is the **consumer** and must open with an inheritance pointer back to that root.

The anchor names this gate and states its contract verbatim. The script implements exactly those three
invariants and invents nothing the anchor does not state:

| Id | Asserts |
| --- | --- |
| (a) | The consumer's `CLAUDE.md` opens with the inheritance pointer — either an `@import` or a `## INHERITED FROM <path>` heading. |
| (b) | The constitution submodule's three files are present at the expected path. |
| (c) | No `## INHERITED FROM` block appears inside the constitution submodule's own files (those are the source of truth, not consumers). |

The pointer may name either checkout layout — the standard `submodules/constitution/CLAUDE.md` or the legacy
`constitution/CLAUDE.md` — but in the consumer, (a) requires the pointer to name **that** consumer's real path.
A legacy consumer pointing at `submodules/constitution/CLAUDE.md`, or the reverse, is refused. A heading may
carry trailing text after whitespace; an import may name the same file by either spelling.

## Prerequisites
- `bash`, `grep`.
- The constitution submodule checkout (default: two levels above the gate).
- For (a): a consumer root with a `CLAUDE.md`.

## Usage examples
```bash
# the pre-build invocation: gate lives in the submodule, consumer root is the parent repo
bash scripts/gates/cm_canonical_root_clarity.sh --consumer-root /path/to/consumer

# audit the constitution checkout only (asserts (b) and (c))
bash scripts/gates/cm_canonical_root_clarity.sh --const-dir /path/to/constitution

# declare that this checkout IS the canon, so (a) is not applicable
bash scripts/gates/cm_canonical_root_clarity.sh --standalone-canon

# run the embedded golden-good / golden-bad / blind control-needle selftest
bash scripts/gates/cm_canonical_root_clarity.sh --selftest
```
Flags: `--const-dir <dir>`, `--consumer-root <dir>`, `--head-lines <n>`, `--quiet`, `--selftest`,
`--standalone-canon`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Invariants (a), (b), (c) all hold. |
| `1` | At least one invariant is **violated**. |
| `2` | **BLIND / environment error** — a required directory or file cannot be read (including "cannot create scratch dir"). |
| `3` | **SKIP** — (b) and (c) hold, but (a) is not applicable because the invocation *declared* it (`--standalone-canon`). |

The three-way split is the point of this gate and the thing users get wrong:

- **1 = we looked and the tree is wrong.**
- **2 = we could not look; the answer is unknown, not clean.** A required file being unreadable is BLIND, so the
  gate refuses rather than reporting "pointer absent" from a possibly-blind read.
- **3 = (a) does not apply, declared explicitly.** The gate takes this SKIP **only** from the `--standalone-canon`
  flag. An ambient environment variable is deliberately **not** honoured, because it would turn a real consumer
  FAIL into a SKIP. Absent the declaration, the consumer audit runs fail-closed.

## Edge cases
- **Line-fence blindness is caught.** A needle that "sees nothing" because the head-lines window missed the
  pointer yields exit 2 (BLIND), never a reported absence — and the selftest carries a blind case that asserts
  exactly this.
- **A match-everything needle is caught too.** The selftest includes a fence-blind fixture that must **pass**,
  so an instrument that refuses everything cannot pass the suite (§11.4.201(1) — a false-positive refusal is
  as serious as a false pass).
- **Trailing text after the heading is allowed.** `## INHERITED FROM constitution/CLAUDE.md (HelixConstitution
  submodule)` is a valid pointer; the check is on the named path, not on line equality.
- **`--head-lines` widens or narrows the window the pointer must appear in.** Narrowing it moves the pointer
  out of scope; the gate then reports BLIND rather than absence.
- **Honest scope (§11.4.6).** The gate proves the pointer is *present and names the right file*. It cannot
  prove the consumer honours the inherited rules — that is §11.4.142 review and the behaviour anchors.

## Internal behaviour
Argument parse → resolve `const_dir` (default two levels above the gate) and `consumer_root` → for each
invariant, run a check that distinguishes violation from blindness → per-check PASS/FAIL/BLIND/SKIP line →
exit code by precedence: any FAIL is 1, blindness is 2, declared SKIP is 3, otherwise 0. `--selftest` runs a
table of fixture cases through `st_expect_exit` (description, exact expected exit code, gate args) and reports
`SELFCHECK OK` per case. Read-only; scratch work lives in `mktemp -d`.

## Related scripts
- `scripts/gates/cm_canonical_root_clarity_mutation_test.sh` — the paired §1.1 mutation test. It removes or
  misdirects the pointer and proves the gate flips to exit 1.
- `scripts/hooks/post_update_hook.sh` — the §11.4.164 pull-time seam that runs the governance sweep.

## Last verified
2026-12-04 — invariants, both-layout rule, flags and the four-value exit contract read from
`scripts/gates/cm_canonical_root_clarity.sh` (583 lines) in this worktree.
