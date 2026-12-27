# Context efficiency WP4: captured runs

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-26 |
| Last modified | 2026-12-27T12:00:00Z |
| Status | active |

Evidence of the delivery hook, ledger, blocking table and gate `CM-CONTEXT-DELIVERY`. PROVISIONAL: stacked on PR 147; independent review owed.

| File | What it shows |
| --- | --- |
| `red_run.txt` | The behaviour suite against a no-op stub hook (always exit 0, no output): 8 passed, 36 failed. Taken after the implementation was written, not before it. |
| `green_run.txt` | The suite against the real hook: 47 passed, 0 failed (2026-12-27 re-run; the RED run above is the original 45-case stub run). |
| `mutation_run.txt` | 29 mutants of the hook, ledger, wrapper and tables: 29 killed, 0 survived (re-run after the round-5 router merge and the permission fix, 2026-12-27). |
| `gate_run.txt` | The gate: PASS (check-data, 3 byte-identical runs, two control needles). |
| `gate_mutation_run.txt` | The gate's paired test: cases and wrapper mutants. |

Honest limits: no live Claude Code session has run the hook; payloads are synthetic from the documented shapes; `updatedInput` in auto mode, the hook timeout with `onFailure: block` and a forced child compaction were not exercised live.
