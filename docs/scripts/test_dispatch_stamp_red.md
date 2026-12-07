# test_dispatch_stamp_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T036 RED baseline for `tokens/dispatch_stamp.sh`. It originally proved the tool absent and printed a derived
contract; **since T036 landed it executes that contract against the real tool**.

The most important content in this file is a **self-correction**, and it is the reason to trust the rest of it. The
header originally claimed that "NONE of T015–T026 reference `dispatch_stamp.sh`". That claim was **FALSE**, disproven
by direct grep: T020's own RED test, `test_token_attribution_red.sh` — part of the same batch, landed **before** this
file was authored — explicitly guards `dispatch_stamp.sh`, sets `DISPATCH_STAMP="$FC/tokens/dispatch_stamp.sh"`, and
devotes its entire "PART A" to this tool's `item=<ATM-nnnn>` enforcement gap, including a captured real dispatch
proving no dispatch carried the tag. `tasks.md:102` literally names `item=<ATM-nnnn>`.

The header names the mechanism of the failure precisely: the original author's **control-needle discipline**
(§11.4.273) verified two *narrower* claims — about the sibling guard hooks and the registry writer — but never
verified the actual, broader "T015–T026 corpus" claim the header asserted. The correction is recorded rather than
deleted, with the standard applied to it: "a disprovable 'verified directly' claim shipped in a file's own header is
PASS-bluff-severity … regardless of whether the file's operative CONCLUSIONS below … remain correct."

The contract itself is derived, not invented, from three real inputs: `plan.md:182`'s location; the **existing
sibling PreToolUse hooks** on the same `Agent|Task|TaskCreate` matcher — `guard-track-branch-label.sh` (the §11.4.182
label) and `guard-work-track-binding.sh` — read in full, which share ONE contract: **stdin carries the tool invocation
as JSON, exit 0 = allow, exit 2 = BLOCK with stderr explaining the fix, every other `tool_name` passes through
untouched**; and `tasks.md:120`'s requirement that the id be handed to the registry writer.

## Prerequisites

- `bash`, `python3`, `mktemp`.
- The real tool at `tokens/dispatch_stamp.sh`, executable — the suite exits `1` immediately if it is not.
- No network, no agent platform: the hook contract is exercised by piping JSON on stdin, which is exactly how Claude
  Code invokes it.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_dispatch_stamp_red.sh
```

```bash
# the allow/block shape the suite asserts, by hand
printf '%s' '{"tool_name":"Task","tool_input":{"description":"(T1/main - claude4 - opus - high) item=ATM-1234 do X"}}' \
  | scripts/fastcycle/tokens/dispatch_stamp.sh ; echo "rc=$?"   # 0 = allow
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every contract assertion held. |
| `1` | Any `notok`, **or** the tool is missing/non-executable (immediate `exit 1`). |

The valuable part is the **tool's** contract, which this suite asserts:

- **`0` = allow.** A description carrying `item=<ATM-nnnn>` alongside the §11.4.182 label passes.
- **`2` = BLOCK**, with an explanatory stderr message. A `Task` description **without** the tag is blocked at `2` —
  the file asserts exactly `want 2`, so a `1` would fail.
- **Malformed stdin passes through as `|0` with empty stdout and empty stderr** — asserted for four shapes: empty
  string, `null`, truncated JSON `{"tool_name":`, and the bare number `42`. That is the fail-open-on-junk rule a
  PreToolUse hook needs: an unparseable payload cannot be a reason to block all work, but it must also not emit
  noise.
- **`--extract-item-id`** exits `0` and prints `<id>|0` for each fixture, i.e. the extraction subcommand is machine
  parseable and its status is part of the wire format.

## Internal behaviour

- Each fixture drives the real hook with a JSON payload on stdin and captures **stdout, stderr and rc separately**;
  the assertions quote all three, so a hook that blocks with the right code but the wrong message fails.
- The harness's own counters are per-case helpers: `okm` for message-level assertions and `notok` for failures, with
  `fail` accumulating and the tail doing `exit $fail` (safe here because `fail=1` is assigned literally).
- A `WORK_ERR` file captures stderr per invocation, and the malformed-input cases assert it is **empty** — a hook that
  logs a traceback to stderr on junk input would fail even with the right exit code.
- The suite is a *contract walk*, not a fuzz: one fixture per clause of the derived contract (allow, block, pass
  through other tools, extract, malformed), each naming the clause in its message.

## Edge cases

- **The "every OTHER `tool_name` passes through untouched" clause** is derived from the sibling hooks' shared
  contract; the suite asserts it, so a future hook that filters on tool name beyond the three-matcher list fails.
- **The claimed design is derived, not specified.** The header marks its own choices binding on the implementer
  unless an evidenced deviation is recorded, exactly as this family's other RED tests do.
- **Not covered:** T037's wiring into `.claude/settings.json` — this file tests the hook's behaviour, not its
  registration, so a correctly-behaving but unregistered hook passes here and still protects nothing.
- The registry-writer hand-off is asserted only as "the id is handed over", not as a durable registry row; the
  registry itself is another task's subject.
- The `git-env` prelude is absent from this file (no git use), which is fine but makes it non-uniform with its
  siblings.

## Related scripts

- `test_token_attribution_red.sh` — T020's guard for the same tool, which the header's correction names as the
  pre-existing coverage that disproved the original gap claim.
- `.claude/settings.json`'s sibling hooks `guard-track-branch-label.sh` (the §11.4.182 label) and
  `guard-work-track-binding.sh` — the shared stdin-JSON / 0-allow / 2-block contract this file derives from.
- `scripts/fastcycle/tokens/dispatch_stamp.sh` — the tool under guard.
