# Context efficiency WP4: captured runs

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-26 |
| Last modified | 2026-12-27T12:00:00Z |
| Status | active |

Evidence of the delivery hook, ledger, blocking table and gate `CM-CONTEXT-DELIVERY`. PROVISIONAL: stacked on PR 161; independent review owed.

| File | What it shows |
| --- | --- |
| `red_run.txt` | The behaviour suite against a no-op stub hook (always exit 0, no output): 8 passed, 36 failed. Taken after the implementation was written, not before it. |
| `red_round1.txt` | Round-1 RED: the 66-case suite against the pre-fix scripts: 58 passed, 8 failed. |
| `green_run.txt` | The suite against the real hook: 66 passed, 0 failed (round-1 fixes, 2026-12-28; the RED run above is the original 45-case stub run). `red_round1.txt`: the 66-case suite against the pre-fix scripts, 58 passed, 8 failed. |
| `mutation_run.txt` | 55 mutants of the hook, ledger, wrapper and tables (26 added in round 1, 13 of them the reviewer's): 55 killed, 0 survived (2026-12-28). Gate: 66 cases x 3 runs, paired test 11/11. Router 62/0. |
| `gate_run.txt` | The gate: PASS (check-data, 3 byte-identical runs, two control needles). |
| `gate_mutation_run.txt` | The gate's paired test: cases and wrapper mutants. |

Honest limits: no live Claude Code session has run the hook; payloads are synthetic from the documented shapes; `updatedInput` in auto mode, the hook timeout with `onFailure: block` and a forced child compaction were not exercised live.
