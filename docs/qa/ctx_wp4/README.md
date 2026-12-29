# Context efficiency WP4: captured runs

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-26 |
| Last modified | 2026-12-29T12:00:00Z |
| Status | active |

Evidence of the delivery hook, ledger, blocking table and gate `CM-CONTEXT-DELIVERY`. PROVISIONAL: stacked on PR 161; independent review owed.

| File | What it shows |
| --- | --- |
| `red_run.txt` | The behaviour suite against a no-op stub hook (always exit 0, no output): 8 passed, 36 failed. Taken after the implementation was written, not before it. |
| `red_round1.txt` | Round-1 RED: the 66-case suite against the pre-fix (round-1) scripts: 58 passed, 8 failed. |
| `green_run.txt` | The suite against the real hook: 67 passed, 0 failed (round-2 fixes, 2026-12-29; the RED run above is the original 45-case stub run). `red_round1.txt`: the 66-case suite against the pre-fix (round-1) scripts, 58 passed, 8 failed. |
| `mutation_run.txt` | 57 mutants of the hook, ledger, wrapper and tables (the reviewer's round-1 and round-2 mutants included; n3 and n4 are documented equivalents): 57 killed, 0 survived (2026-12-29). Gate: 67 cases x 3 runs. |
| `gate_run.txt` | The gate: PASS (check-data, 3 byte-identical runs, two control needles). |
| `gate_mutation_run.txt` | The gate's paired test: cases and wrapper mutants. |

Honest limits: no live Claude Code session has run the hook; payloads are synthetic from the documented shapes; `updatedInput` in auto mode, the hook timeout with `onFailure: block` and a forced child compaction were not exercised live.
