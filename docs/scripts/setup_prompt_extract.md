# setup_prompt_extract.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes / return values](#exit-codes-return-values)
- [The exact extraction rules](#the-exact-extraction-rules)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a library. It is `source`d, never executed.** Mode `rw-rw-r--`.

`scripts/lib/setup_prompt_extract.sh` is the **one PROMPT-block extractor** shared by the setup-prompt
validators:

- `scripts/gates/cm_setup_prompt_latest_present.sh` — the gate that asks "is the latest setup prompt present?"
- `scripts/prompts/rotate_setup_prompt.sh` — the rotator.

Its semantics are a **byte-for-byte copy** of the installer's `hi_extract_prompt` in
`scripts/install_constitution.sh`. That duplication is deliberate and documented: the installer is one
self-contained file and cannot source a library, so the awk program is carried in both places and
`tests/prompts/test_setup_prompt_extract_equivalence.sh` runs both over a fixture matrix and fails on **any**
difference. Without that test the two would drift and the gate would validate a prompt the installer does not
extract.

It defines **functions only** and changes no shell option.

## Prerequisites

- `awk` (POSIX). No network, no writes.
- Sourced by a caller that already knows which file to inspect.

## Usage examples

```bash
. scripts/lib/setup_prompt_extract.sh

# print the prompt body (the installer's exact semantics)
spx_extract_prompt docs/SETUP_PROMPT.md || echo "no closed prompt block"

# the VALIDATOR form: also requires at least one non-whitespace character
if spx_has_prompt_block docs/SETUP_PROMPT.md; then echo "usable prompt"; fi
```

## Exit codes / return values

| Function | Returns | Output |
| --- | --- | --- |
| `spx_extract_prompt FILE` | `0` | the body of the **first** fenced block under the `## PROMPT` heading, on stdout |
| | `1` | nothing |
| `spx_has_prompt_block FILE` | `0` | the block extracted **and** holds at least one non-whitespace character |
| | `1` | otherwise |

`spx_has_prompt_block` is the one place this library is deliberately **stricter** than the installer: a
whitespace-only prompt is useless to an agent. Every other outcome is identical to the installer's.

## The exact extraction rules

1. The heading line is `## PROMPT` optionally followed by whitespace. **A trailing CR counts as whitespace**, so
   CRLF files work.
2. A later `##` heading **before** the opening fence **ends the search** (`rc 1`): a fence under a *later*
   heading is **not** the prompt.
3. An opening fence is a line starting with **3+ backticks or 3+ tildes**. An info string such as ` ```bash ` is
   allowed.
4. The block closes on a line of the **same fence character**, **at least as long** as the opener, with **nothing
   else** on the line except trailing whitespace. Leading whitespace makes it **content**, not a closer.
5. Shorter inner fences, and fences of the other character, are kept as content.
6. `rc 0` only when the block was **closed** and had **at least one line**. A block of blank or whitespace-only
   lines counts as non-empty **here** — exactly as in the installer; the `spx_has_prompt_block` wrapper is what
   adds the non-whitespace requirement.

## Edge cases

- **No `## PROMPT` heading** — `rc 1`, no output.
- **A heading but no fence** — `rc 1`; the search reaches EOF without entering the block state.
- **An unclosed fence** — `rc 1`, even though content was collected: `END` exits on `got && n > 0`, and `got` is
  only set by the closer.
- **An empty fenced block** (closer immediately after opener) — `rc 1` because no content line was printed
  (`n` is 0). Under the installer's semantics an empty block is *not* a prompt.
- **A block of whitespace-only lines** — `spx_extract_prompt` succeeds (it follows the installer), but
  `spx_has_prompt_block` **fails** on the regex `[^[:space:]]`.
- **A later `##` heading before the fence** — the search stops and fails, so a `## PROMPT` section that contains
  no fence is not silently satisfied by a fence in the next section.
- **Indented fences** — an opening fence must start at column 0 (`/^(```+|~~~+)/`); an indented fence is not an
  opener. An indented "closer" is content.
- **CRLF input** — handled: the heading regex allows the trailing CR, and the closer strips trailing whitespace
  before testing.
- **`FILE` empty or missing** — `awk` produces nothing and the function returns 1; `spx_has_prompt_block` guards
  with `${1:?file}` so a missing argument is a shell error rather than a silent pass.

## Internal behaviour

`spx_extract_prompt` runs a single awk program driven by a small state machine:

- `st == 0` — looking for `^## PROMPT[[:space:]]*$`; on a match it moves to `st = 1`.
- `st == 1` — looking for the opener. It first checks `^##` (a later heading) and `exit`s. It then matches
  `/^(```+|~~~+)/`, records the fence character (`fch`) and length (`flen`), and moves to `st = 2`.
- `st == 2` — collecting content. It copies the line, strips trailing whitespace, and if the stripped line is at
  least `flen` long and starts with `fch`, removes all fence characters and treats an empty remainder as the
  closer (`got = 1; exit`). Otherwise it prints the line and increments `n`.
- `END` — exits 0 only when `got && n > 0`.

`spx_has_prompt_block` captures that output and tests it against `[^[:space:]]`.

## Related scripts

- `scripts/install_constitution.sh` — carries the inline copy of the same awk program (`hi_extract_prompt`) and
  cannot source this library.
- `scripts/gates/cm_setup_prompt_latest_present.sh` — validator consumer (uses the `spx_has_prompt_block` form).
- `scripts/prompts/rotate_setup_prompt.sh` — rotator consumer (uses the `spx_extract_prompt` form).
- `tests/prompts/test_setup_prompt_extract_equivalence.sh` — the equivalence test that keeps the two copies
  honest.

## Last verified

2026-12-04 — `bash -n scripts/lib/setup_prompt_extract.sh` → exit 0 (a library: sourced, not executed).

Behaviour a reader can repeat with a throwaway fixture:

```bash
f=$(mktemp); printf '## PROMPT\n\n```text\nhello\n```\n' > "$f"; \
bash -c '. scripts/lib/setup_prompt_extract.sh; spx_extract_prompt "$1"; echo "rc=$?"; \
  spx_has_prompt_block "$1" && echo block-ok' _ "$f"; rm -f "$f"
```

Expected: `hello`, then `rc=0`, then `block-ok`.
