# Evidence — context-efficiency WP7 (skill surface gate)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T21:29:34Z |
| Status | active |

Roadmap-Item CON-PENDING-CTXOPT-WP7. Guides: [skill_budget_gate](../../scripts/skill_budget_gate.md),
[cm_skill_surface_budget](../../scripts/cm_skill_surface_budget.md),
[test_skill_budget_gate](../../scripts/test_skill_budget_gate.md),
[test_skill_budget_gate_mutation](../../scripts/test_skill_budget_gate_mutation.md).

| File | What it is |
| --- | --- |
| `red_run_r2.txt` | round 2 (review of PR #140): the extended test against the round-1 gate: 10 of the new checks FAIL (non-numeric limit, block scalars, unsearchable subdirectory, byte units, fragment matcher); the exact-byte and boundary checks already passed on the round-1 counter. |
| `green_run_r2.txt` | the same test after the round-2 change: 49 passed, 0 failed. |
| `mutation_run_r2.txt` | round 2: 32 mutants killed, 0 survived, plus 1 confirmation. |
| `gate_wrapper_mutation_run_r2.txt` | round 2: 7 cases, 5 wrapper mutants killed. |
| `red_run.txt` | `tests/context/test_skill_budget_gate.sh` against the gate before the change: 13 passed, 13 failed (a root without `.claude/skills` exited 0 and printed PASS). |
| `green_run.txt` | the same test after the change (27 checks, with the settings-fragment check added). |
| `mutation_run.txt` | 16 mutants killed, 0 survived, plus 1 confirmation that the control needle is the layer that catches a counter bug. |
| `gate_wrapper_mutation_run.txt` | `scripts/gates/cm_skill_surface_budget_mutation_test.sh`: 6 cases, 4 mutants killed. |
| `sweep_after.txt` | the whole sweep (`verify-all-constitution-rules.sh`) run on this branch before the new gate was tracked: 131 PASS, 18 FAIL, 18 BLIND, 9 SKIP. The gate-coverage row failed because the new gate file was still untracked (the audit reads tracked files). |
| `gate_coverage_after.txt` | the gate-coverage check alone, after the new gate was tracked: PASS (385 gate scripts). |

## Not verified

- Round 2: the README badge row was regenerated after the gate counts changed (review F1); the full sweep and the full suite were NOT re-run after round 2.
- The plan's change to `skill-manifest.default.yaml` was NOT made by this PR.
- No running seam calls the gate yet (it needs a consumer project with a wired `.claude/skills`); filed as owed under the placeholder `CON-PENDING-CTXOPT-WP7-SEAM` in `docs/owed_gate_implementations.md` (R28 section). Nothing applies the session-init settings fragment.
- Sizes are bytes under `LC_ALL=C`. Plain multi-line (continued) and quoted description scalars are not parsed; the raw first line is measured.
- The other 17 FAIL and 18 BLIND rows of `sweep_after.txt` were NOT compared with a sweep of `main`; they were not
  examined and are not claimed to be unrelated. Only the gate-coverage row was investigated and re-run.
- The counted list was not compared with the list a real session reports. That needs a session's own list; this work made
  no model call and started no session. The gate does not count plugin, user-scope or built-in skills, and prints that.
  The number of plugin skills a session adds is UNKNOWN here.
- Whether the platform renders the skill list name-only or with descriptions, today, was not measured here.
- `settings.session-init.fragment.json` is tested for form and for naming a real script. It was not loaded by a live
  session, and nothing applies it. The WP4 settings fragment does not exist on main yet; WP4 takes this entry.
