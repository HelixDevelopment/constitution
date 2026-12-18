# Triage group 6 — review round 2 follow-ups and options

**Revision:** 2
**Last modified:** 2026-12-18T12:00:00Z

Branch `task/triage-g6-ledger`. The round-2 review report lived outside the repository (scratch path, not citable here, §11.4.215); every fact this document relies on is restated in it or in [`g6_review_round3.md`](g6_review_round3.md).

## G6-R2-6 — two checks for one condition (OPTIONS, NOT DECIDED)

`CM-DOC-REACHABILITY` (branch g1; zero tolerance, about 1 s) and `CM-README-DOC-ENTRYPOINT-COMPLETE` (this branch; baseline 0, 320 s to 6m24s on a loaded host) both check §11.4.212 (every document reachable from the README). The merged default sweep would pay the slow one on every consumer pull (§11.4.227: one mechanism).

1. **Keep both in the default sweep.** Simple, no information lost; costs minutes per pull and re-measures the same property.
2. **Keep the fast one in the default sweep, move the slow one out** (back to `config/constitution_rules_sweep_unregistered.tsv` with reason `too-slow-for-sweep`, or into a release-tag/full-suite seam). Then the slow gate needs another running seam, otherwise the unreferenced-gate census reports it UNBOUND again (the round-1 F1 defect).
3. **Retire the slow gate** (a §11.4.122 removal: needs an operator decision and its mutation test would be retired too) if the fast one is shown to cover everything it measures (UNCONFIRMED: scope and exemption lists were not compared).

Decision owner: conductor/operator. **DECIDED 2026-12-18 (operator): option 2.** The fast `CM-DOC-REACHABILITY` stays in the default sweep; the slow `CM-README-DOC-ENTRYPOINT-COMPLETE` moved to the on-demand registry `config/constitution_rules_sweep_ondemand.tsv` (a registry the sweep runner reads with `--registry`, so the gate keeps a running seam). See [`g6_review_round3.md`](g6_review_round3.md).

## G6-R2-7 — follow-up (owed, UNFILED)

No green gate catches a regression of the round-1 F1 fix (restoring the old sweep files leaves reconciliation PASS and the census exit status unchanged; only its count 65 to 67 shows it). Follow-up: give `cm_unreferenced_gate_bound_or_retired.sh` a baseline ratchet, or have the reconciliation gate assert that every retired gate is BOUND. UNFILED - owed.

## G6-R2-1 — BLIND instead of FAIL

`cm_exported_doc_visually_validated.sh` now returns BLIND (exit 2) when a PDF twin exists and `pdftotext` is absent. `scripts/post_update_hook.sh` STEP 5e maps BLIND (like FAIL) to an ERROR ("an undecidable sweep is never a pass"), so a consumer pull on a host without poppler-utils still reports an error: whether to declare poppler a setup dependency, or to give the sweep a partial-skip (exit 4, WARNING) class for a missing optional tool, is an operator decision (§11.4.66) that is PENDING (not decided) and the hook was not changed; see [`g6_review_round3.md`](g6_review_round3.md) for the pending question.
