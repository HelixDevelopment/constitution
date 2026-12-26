# WP11 evidence (operator_trims)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T00:00:00Z |
| Status | active |

- `red_run.txt` — the suite run before the tool existed (RED).
- `green_run.txt` — the final suite run (113 cases, 0 failed).
- `mutation_run.txt` — mutation runs: first run 19 killed, 4 survived (a refusal was masked by a second guard or a traceback); the suite was then strengthened (reason-message assertions, a fresh backup for the manifest test) and the 4 survivors were re-run: 4 killed. The other 19 were not re-run on the final suite.
- `real_plan.txt` — `plan` against the operator's real files, read-only (alias names omitted).
