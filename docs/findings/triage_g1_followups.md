# Triage group 1 (sweep registry) — follow-up findings

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T07:00:00Z |
| Status | open follow-ups |
| Source | independent review of `6b2129cb` (`/mnt/DATA7TB/claude-tmp/reviews/g1_r1/report.md`) |
| Tracked item | UNFILED - owed (every row below; no ids minted by hand) |

## Table of contents

- [Open follow-ups](#open-follow-ups)
- [Closed in the same branch](#closed-in-the-same-branch)

## Open follow-ups

All minor-class. Each needs a tracked item; interim id `UNFILED - owed`.

| Ref | Finding | Where | Next step |
| --- | --- | --- | --- |
| F3 | `--tracked-exports` reaches BLIND by accident: the `tr` pipeline status hides a failed `git ls-files`; an empty list hits `is_tracked[""]`, a `bad array subscript` abort; explicit files are silently ignored in this mode; FILES order follows array iteration | `scripts/gates/cm_no_nested_markdown_fence_leak.sh` | `set -o pipefail` around the listing, skip empty lines, refuse the mixed mode, sort FILES, assert the reason text (not only rc 2) in the mutation test |
| F4 | detector alternatives untested: bare `pie`, `pie showData`, `gantt title`, `gantt dateFormat`, `timeline title` on one line (reviewer mutant R5 survives) | `scripts/gates/cm_no_nested_markdown_fence_leak_mutation_test.sh` | one golden-bad fixture per alternative |
| F5 | the 300 s selftest timeout is hard-coded so no case reaches the timeout path (reviewer mutant R6 survives) | `scripts/gates/cm_zero_findings_sweep_selftest.sh` | make the timeout configurable, add a sleeping stand-in sweep that must give BLIND |
| F9 | newly exposed reds have no tracked item: CON-SHELL-EXEC-REDIRECTION-SCOPED and CON-RESOLVE-BY-NAME-NOT-INDEX (carrier self-match), CM-STATUS-SUMMARY-REVISION-HEADER, CM-EXTRACTED-TOOL-DOCUMENTED-AND-TESTED, CM-DOC-COLOR-GROUPING-DISCIPLINE (environment dependence UNCONFIRMED), CM-LUMEN-SCOPED-FRESH (cause UNCONFIRMED), CM-DEPENDENCY-POINTER-PREFLIGHT (uninitialised submodules in a clone) and CM-TRACKER-SYNC-IDEMPOTENT (BLIND until the binary is built) | `config/constitution_rules_sweep.tsv` | file one item per red (§11.4.302); owners are triage groups 3, 7, 8 and 9 |
| F7b | `cm_waiver_rostered_expiry_tracked` stays unregistered as `fails-on-current-tree`: no waiver-register binding although W-v73.4-01 is active (expiry 2026-12-18) | `config/constitution_rules_sweep_unregistered.tsv` | bind the register, then register the gate |
| F10 | nits: the CON-SHELL-EXEC and CON-RESOLVE-BY-NAME notes still say "0 hits" although both now fail on their own files; three docs carry a placeholder `Last modified` time; two runners are registered twice and both execute (CON-ITEM-OPERATOR-BLOCKED-DETAILS / CM-ITEM-OPERATOR-BLOCKED-DETAILS, S11-4-260-B-2-crash-free / CM-CRASH-FREE-RELEASE-GATE); the A20 floor could be a ratchet at the measured value | registry, docs | clean up with the owning groups |

## Closed in the same branch

F1 (`args_accepted` escapes tokens, ignores comment lines, refuses globs, limit documented in the registry header), F2 (reviewer mutants as cases A29 to A35 that run the real sweep), F6 (docs index regenerated, count 228, `--check` PASS), F7 (waiver gate kept as `fails-on-current-tree`), F8 (comment wording corrected).
