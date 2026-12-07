# cm_setup_prompt_latest_present.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [(2) One shared extractor, deliberately](#2-one-shared-extractor-deliberately)
  - [(3) Citation resolution](#3-citation-resolution)
  - [(4) The `legacy` marker](#4-the-legacy-marker)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
  - [The control needle, and why FAIL wins](#the-control-needle-and-why-fail-wins)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-SETUP-PROMPT-LATEST-PRESENT`.

The constitution ships a **setup prompt set** that the installer consumes:
`scripts/install_constitution.sh` reads the **first fenced block under the `## PROMPT` heading** of
`docs/prompts/setup/latest.md`. This gate asserts that set is present, **usable by the installer**, and **not
stale**.

| Id | Asserts |
| --- | --- |
| (1) | `docs/prompts/setup/latest.md` exists, is a **regular file**, and is non-empty |
| (2) | it has a `## PROMPT` heading followed by a **closed fenced block** with at least one non-blank line |
| (3) | **every script the prompt cites exists in this repository** (see below) |
| (4) | **no stale default path** — no unmarked `./constitution` / `constitution/` reference |
| (5) | the numbered history `NN_name.md` is **gap-free (1..N)**, unique, and canonically numbered |

### (2) One shared extractor, deliberately
The block is judged by the **one shared extractor** `scripts/lib/setup_prompt_extract.sh`, using **installer
semantics**: backtick or tilde fences, and **a fence under a LATER `## ` heading is not the prompt**. The gate adds
exactly **one** deliberate extra rule — *"at least one non-blank line"* — because the installer accepts a
whitespace-only block and the gate does not. Sharing the extractor is what stops the gate and the installer
disagreeing about what the prompt is.

### (3) Citation resolution
Every `submodules/constitution/<path>.sh|.py` and every bare `scripts/<path>.sh|.py` token, plus every raw-URL
`main/scripts/<path>` / `file=scripts/<path>` token, must resolve to `<root>/<path>`. **A citation containing `..`
is refused.**

**Flags:** on a line that names a cited script, every `--flag` token written after the script's name must occur
literally in that script's source. This is a **textual** check — it proves the script *mentions* the flag, not that
it *parses* it.

### (4) The `legacy` marker
The standard layout is `submodules/constitution`. Any line with a `./constitution` or `constitution/` path token
(`submodules/constitution/` excluded), or with the bare word `constitution` as the path operand of
`git submodule add`, `cd` or `git -C`, or assigned (`X=constitution`), or tested (`[ -d constitution ]`), must
carry the **whole word `legacy`** on that same line, case-insensitive. `legacy_tool.sh` and `illegacy` do **not**
count — the marker must be the whole word.

## Prerequisites
- `bash`, `grep`, `find`.
- `scripts/lib/setup_prompt_extract.sh` — next to this gate by default. **Missing → BLIND.**
- The setup prompt tree at `--root` (default `docs/prompts/setup/`).

## Usage examples
```bash
# the pre-build invocation
bash scripts/gates/cm_setup_prompt_latest_present.sh

# explicit root
bash scripts/gates/cm_setup_prompt_latest_present.sh --root /path/to/constitution
```
Flag: `--root <dir>` (must be given a value, else exit 64); `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | `VERDICT: PASS` — all five checks hold. |
| `1` | `${GATE}: verdict-fail` — at least one check FAILed. |
| `2` | `VERDICT: BLIND` — the setup directory is unreadable/absent, the shared extractor is missing, or the citation extractor found **zero** citations. |
| `64` | Usage error — `--root` without a value. |

**The last stdout line is always `VERDICT: PASS|FAIL|BLIND`** — parse that rather than the exit code alone.

### The control needle, and why FAIL wins
Check (3) carries a control needle (§11.4.201(7)(b), §11.4.273): the **citation extractor must find at least one
citation**, otherwise that part is **BLIND, never PASS** — a zero from a blind instrument is not evidence. The
other checks still run, and **any FAIL wins over BLIND** (`if [ "$fails" -eq 0 ] && [ "$blind" -eq 1 ]` → BLIND;
`if [ "$fails" -eq 0 ]` → PASS). So a genuine defect is never masked by a blindness elsewhere, and blindness is
never laundered into a pass.

## Edge cases
- **A whitespace-only fenced block is a FAIL, not a pass**, even though the installer would accept it. The gate's
  one extra rule is deliberate: an empty prompt installs nothing.
- **A fence under a later `## ` heading is not the prompt.** A doc that gains a second `## ` heading above the
  fenced block silently stops being a valid prompt — which is why the extractor is shared rather than
  re-implemented.
- **`..` in a citation is refused**, not resolved.
- **The flag check is textual.** Do not read a PASS on the flags leg as "the script parses this flag".
- **`legacy` must be the whole word.** `submodules/constitution` never needs it, because that is the standard
  layout.
- **Honest scope (§11.4.6).** A PASS proves the prompt file is present, extractable by the installer's own
  semantics, cites only scripts that exist, mentions the flags it names, and carries no unmarked legacy path. It
  does **not** prove the prompt text gives good instructions, nor that a cited script runs correctly.

## Internal behaviour
Parses `--root` (exit 64 without a value), resolves the setup directory and the shared extractor (BLIND 2 on
either), and guards (1). It runs the extractor to obtain the prompt block (BLIND 2 if it yields nothing usable) and
applies the non-blank-line rule (2). It then extracts every script citation and every `--flag` token on cited-script
lines, resolving each path under `<root>` and grepping each flag in its script (3), setting `blind=1` if zero
citations were found. It scans for unmarked `constitution` path references (4) and validates the numbered history
(5). The verdict precedence is FAIL-over-BLIND, and the final line is `VERDICT: …`.

## Related scripts
- `scripts/lib/setup_prompt_extract.sh` — the shared extractor defining "the prompt" for both the gate and the
  installer.
- `scripts/install_constitution.sh` — the consumer whose semantics the extractor encodes.
- `scripts/gates/cm_setup_prompt_latest_present_mutation_test.sh` — the paired §1.1 mutation test; it stales a
  citation, drops the `legacy` marker and empties the prompt block, and proves each flips the verdict to FAIL.
- `scripts/gates/cm_installer_snippets_consistent.sh` — the sibling asserting the install snippets match their
  oracle.

## Last verified
2026-12-04 — the five checks, the shared-extractor rule, the citation and flag semantics, the `legacy` marker, the
FAIL-over-BLIND precedence, flags and exit contract read from `scripts/gates/cm_setup_prompt_latest_present.sh`
(245 lines) in this worktree.
