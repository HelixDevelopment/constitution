# test_escape_classify_malformed_red.sh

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

T103 round-1 review remediation test for `closure/escape_classify.py` — SpecKit-004 US3, finding **R1-M3**. At 52
lines it is the most surgical file in this group, and it exists for one reason:

> Malformed analyst input — a non-mapping `entries` element, an unhashable `item_id`, or a non-string evidence path —
> previously crashed `escape_classify.py` with an **uncaught Python traceback whose exit status (1) is the SAME code
> as `EXIT_FINDING`**, so a tool crash was indistinguishable from a genuine, named refusal (§11.4.1 / §11.4.201).

That is a genuine anti-bluff collision, not a style complaint: a caller cannot tell "the input was refused for a
named reason" from "the tool fell over". After the fix each case must be a **clean, NAMED refusal**: **exit `1`, no
`Traceback` on stderr, and the offending entry named.**

It is the *malformed-input* companion to `test_escape_classify_red.sh`: same tool, same window semantics, same real
fixture row, different question.

## Prerequisites

- `bash`, `python3`, `mktemp`.
- **The consumer config** `config/fastcycle/fastcycle.yaml`. Per CON-093, every case passes the consumer config
  because "without it the tool stops at config load (exit 2) before it reaches the malformed input, so no case can
  run on canon alone". On canon alone it is an honest **SKIP** naming that effective path.
- The real reopen row for **ATM-953, 2026-07-28**, reused exactly as the sibling golden fixture does — so the window
  and config are identical between the two files and the only variable is the malformation.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_escape_classify_malformed_red.sh
```

The whole suite exits `0` per its own usage line: "exit 0 = all cases hold". No flags; the only environment input is
the consumer layout that `fc_require_consumer` inspects.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All cases hold — prints `SUMMARY: all cases hold`. |
| `1` | Any case wrong — prints `SUMMARY: FAILURES present`; also the generic `fail` value is a literal `1`. |
| `77` | Implicit **SKIP** path via `fc_require_consumer "$CONFIG"` when the consumer config is absent (canon alone), naming the effective path it looked for. |

The codes that matter here are the **tool's**, and the finding is about their ambiguity:

- **`1` is `EXIT_FINDING`** — a legitimate, named refusal. The suite asserts the exit code **is** `1` for every
  malformed case, so the fix deliberately keeps the code and removes the ambiguity by other means.
- **The disambiguation is stderr, not the code.** `no "Traceback" on stderr` plus the offending entry being named is
  what makes the `1` trustworthy. A caller that inspects only the status still cannot tell a crash from a refusal —
  the fix narrows the gap rather than closing it. That is worth flagging: the C-001 table has no "tool crashed" code,
  which is the structural reason this collision existed at all.
- **`2`** is the config-load refusal, which is exactly why CON-093 requires the consumer config — otherwise every case
  would exit `2` and the malformed input would never be reached.

## Internal behaviour

- `case_run <name> <yaml-body> <needle>` writes one fixture YAML per malformation, runs the real tool, and asserts
  three things together: exit `1`, **no `Traceback`** in stderr, and the **needle** (the offending entry) named in the
  output.
- Three malformation classes, one per case: a **non-mapping `entries` element**, an **unhashable `item_id`**, and a
  **non-string evidence path** (fixtured as `path: 12345` with a well-formed `content_address`).
- The window/config are reused verbatim from the sibling golden fixture, so a failure cannot be attributed to a
  different window — the isolation is the point of a 52-line file.
- `chk <desc> <0|1>` prints `ok`/`NOT ok` and sets `fail=1`; the fixed-alignment fixture bodies are heredocs, which
  is why the file reads as a table.

## Edge cases

- **`no Traceback on stderr` is a string match**, not a structured assertion: a fix that reports an error *containing*
  the word `Traceback` in prose would fail, and a crash re-raised with `raise ... from None` under a different
  heading would pass. The suite's real guarantee is narrower than "the tool cannot crash".
- **The unhashable `item_id` case depends on Python's hashing**, so a future implementation that stores ids in a list
  makes the class unreachable and the case would pass for the wrong reason.
- **Not covered:** any malformation in `--out`, `--config` or `--as-of`; only the analyst-supplied `entries` structure
  is exercised.
- The suite never asserts a document is or is not written on refusal — whether a partial `--out` survives a malformed
  run is `UNCONFIRMED:` here.

## Related scripts

- `test_escape_classify_red.sh` — the main RED test for the same tool (EC-001..EC-003, E1..E9); this file is its
  malformed-input companion.
- `closure/escape_classify.py` — the tool under test, whose `EXIT_FINDING` is the code under discussion.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — `fc_require_consumer`, the CON-093 gate that makes this a
  `77` skip on canon alone rather than three spurious `2`s.
