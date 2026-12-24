# test_token_attribution_red.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-23T18:15:21Z |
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

T020 RED test for token-attribution-per-item (plan T-A06; FR-013, FR-001, SC-005, SC-001). It guards two
**not-yet-built** tools — T036/T037's `tokens/dispatch_stamp.sh` and T038's `tokens/transcript_ingest.py` —
plus the real **current** behaviour of the already-existing `scripts/hooks/agent_registry_writer.sh`.

At authoring time `constitution/scripts/fastcycle/tokens/` contained only a `.gitkeep`, so properties (b)–(e)
below were observed to FAIL for real (§11.4.224 RED-first). Property (a) is different in kind: it is a real,
CAPTURED behavioural fact about the current, unmodified `agent_registry_writer.sh` — never mocked, never
guessed (§11.4.6). Confirming that fact accurately is itself a PASS of the investigation; the corresponding
*desired future* invariant (a dispatch lacking `item=<ATM-nnnn>` is mechanically flagged) is the actual RED
signal and FAILs.

Producer ≠ verifier (§11.4.240): this file writes only the failing test and fixtures. It never creates the
tools it tests and never edits `agent_registry_writer.sh` (owned by T037) — it only invokes the real copy via
the `HELIX_AGENT_REGISTRY_FILE` override that file already documents, so the real registry under
`docs/requests/` is never touched.

## Prerequisites

- `bash`, `python3`, `grep`, and a writable temp dir.
- The real `scripts/hooks/agent_registry_writer.sh` for property (a); its documented
  `HELIX_AGENT_REGISTRY_FILE` override is the only reason this suite is safe to run.
- `tests/fixtures/` copies of realistic transcripts: a cache-hit transcript, a no-usage-block transcript, a
  rate-limited-turn-shaped all-zero transcript, and a `parent_session.jsonl` plus `subagents/` tree.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_token_attribution_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every property held (ends with `[ "$FAIL" -eq 0 ]`). |
| `1` | Any property failed — which, in the RED state, is the expected result. |
| `2` | Setup failure: `mktemp -d` could not create the work dir. |

The suite emits `77` (honest SKIP, `reason=topology_unsupported`) when `sqlite3` is not on `PATH` (triage B10; the whole file needs it as the producer-independent oracle, PARTs B, C, D, E, F and H), and no `4`. Its `SUMMARY` line also prints `derived_default_prefix=<…>` and
`derived_default_prefix_blind=<…>` — the prefix derivation and whether it went BLIND this run are reported in
the line a human re-reads, not only in an early banner.

## Internal behaviour

The five properties, verbatim from tasks.md T020 / plan.md T-A06:

| Property | Content |
| --- | --- |
| **(a)** | a dispatch without `item=<ATM-nnnn>` is accepted today (observed FACT about the real writer), paired with the RED gap that nothing yet requires, flags or extracts that tag |
| **(b)** | ingest: a transcript with cache hits is **counted**, not dropped |
| **(c)** | ingest: a transcript with no usage block is reported missing (`UNMEASURED` / `missing_instrument`), never silently coerced to 0 — proven decidable via a negative-control fixture (usage present, all counts explicitly 0 = a genuine capture, modelled on a REAL rate-limited-turn shape) |
| **(d)** | ingest: a subagent transcript is attributed to its parent item (session → agent → item keying) |
| **(e)** | a planted secret-shaped string in message content must not leak into the emitted attribution |

Property (c)'s pair is the sharpest part of the design: "missing usage block" and "usage block with honest
zeros" look identical if you coerce, and the negative-control fixture is what makes the distinction decidable
rather than a matter of opinion.

Property (a)'s second half also runs the hook as registered in `settings.json` (PreToolUse on
`Agent|Task|TaskCreate`), asserting it blocks an untagged dispatch (`2`) and allows `item=?` (`0`) — only that
one command is run, because other hooks on the same matcher make a broader assertion unsafe.

## Edge cases

- The secret-leak check (e) is a pattern probe, not a credential scanner: it plants one secret-shaped string.
  A leak in a different shape is UNCONFIRMED.
- Because the file is huge (~4,400 lines), most of the volume is the embedded fixture/eval harness; the
  behavioural assertions are comparatively few, which makes a failure's location hard to spot from the
  `SUMMARY` line alone.
- The suite assumes `item=?` is an acceptable dispatch value. If the design later requires a real id, the
  hook half of (a) changes meaning.

## Related scripts

- `test_token_stability_red.sh` — the double-run ±10 % stability suite for the same measurement pipeline.
- `test_shipped_workable_items_us3_red.sh` — the other suite that pins a shipped-artifact (not source)
  behaviour of the workable-items tooling.

## Revision note (2026-12-23)

The G1 and G2 mutation anchors were re-anchored to the current text of `transcript_ingest.py` (its `.format` and f-string forms). The G1 mutant now lives in a scratch tree five directories deep, because the module reads `Path(__file__).resolve().parents[4]` at import; a flat copy used to die with `IndexError` before reaching the mutated line, and the old "non-zero exit" needle counted that as the crash it was meant to prove.
