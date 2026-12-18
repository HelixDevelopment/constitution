# Triage group 6 — review round 3 findings, structural round 4 and pending questions

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T09:48:31Z |
| Status | active |
| Branch | `task/triage-g6-ledger` (local, unpushed) |
| Round | The doc records rounds 4 and 5 (§11.4.276; round 4 a STRUCTURAL round, §11.4.276(E)) and the structural replacement that opened after the round-5 NO-GO: round 1 of a fresh 5-round budget (standing operator decision of 2026-12-09, reported to the operator afterwards) |

## Table of contents

- [Convergence assessment](#convergence-assessment)
- [G6-R3-1 — what the review measured, and the rule that replaced it](#g6-r3-1--what-the-review-measured-and-the-rule-that-replaced-it)
- [Pending operator question: STEP 5e and poppler](#pending-operator-question-step-5e-and-poppler)
- [Operator decision recorded: the two §11.4.212 gates](#operator-decision-recorded-the-two-114212-gates)
- [Pre-existing items seen by the reviewer (UNFILED - owed)](#pre-existing-items-seen-by-the-reviewer-unfiled---owed)
- [Structural replacement after round 5: the verdict matrix](#structural-replacement-after-round-5-the-verdict-matrix)
- [Follow-ups (UNFILED - owed)](#follow-ups-unfiled---owed)

## Convergence assessment

Round 3 returned NO-GO with one important source-defect (G6-R3-1) in the same class as round 2's G6-R2-1 (how the exported-document gate reports a PDF arm it cannot measure), so the §11.4.276(E)(2) trigger holds, as does the reappearing trailer finding (G6-R3-4). Round 4 was therefore run as a structural round: a fresh fixer re-derived the verdict rule from the sweep runner's own rule (a defect proven by an arm that could run is a FAIL even when another arm could not run; `scripts/verify-all-constitution-rules.sh` gives FAIL precedence over BLIND), enumerated the class over the whole gate (absent tool, broken tool, per-file failure, mixed defect) and replaced the single "return 2" code instead of layering another branch on it.

## G6-R3-1 — what the review measured, and the rule that replaced it

Facts copied from the round-3 review (the report itself lived outside the repository, so they are restated here, §11.4.215). All fixtures were hand-made, `--quiet` where stated, exit read from the gate at `137cc111`:

| Case | Setup | Round-2 gate | `main` | Correct |
| --- | --- | --- | --- | --- |
| A | HTML H1-ABSENT defect, a PDF twin, pdftotext hidden from PATH | 2 BLIND (defect not printed with `--quiet`) | 1 FAIL | 1 FAIL, PDF arm disclosed as unmeasured |
| B | corrupt PDF (3000 bytes), pdftotext present | 2 BLIND "pdftotext is absent" | 1 FAIL | 1 FAIL, never "absent" |
| C | pdftotext succeeds once, then exits 139 | 2 BLIND "absent" | — | failure on that file, never "absent" |
| C2 | pdftotext present but broken (exit 127) | 2 BLIND "absent" | — | BLIND "broken", proven by a control probe |
| D / E | HTML defect + valid PDF / golden-good real PDF | 1 / 0 | 1 / 0 | 1 / 0 |

New rule, implemented in `scripts/gates/cm_exported_doc_visually_validated.sh` and pinned (the round-4/5 state, superseded by the matrix below) by cases A, B, C, C2, C3, C4, P1, P2 and twelve mutants (M1 to M7, RMB, RMC, RV1b, RV8, RV2b) in its mutation test:

1. The extractor state is decided ONCE, with a control probe (a hand-written PDF whose text is known): `absent` (`command -v` fails), `broken` (present but the probe does not return its text) or `ok`.
2. Only an `ok` extractor may judge a file. A failure of an `ok` extractor on one file is that file's defect: FAIL `PDF-UNREADABLE`. A PDF with no text is FAIL `PDF-EMPTY`.
3. FAIL has precedence over BLIND. A proven defect is printed (also with `--quiet`) and the FAIL line discloses that the PDF arm was not measured. A defect-free tree whose PDF arm cannot run is BLIND (exit 2) with the true reason (absent or broken).
4. The header and code now agree (round 5, G6-R4-3): an unreadable HTML twin is a FAIL line whose token is `UNVERIFIED`; a tree with zero exported pairs is a SKIP (exit 3, never a PASS; chosen because a SKIP fails closed for the sweep and the SKIP line says a wrong `--root` is indistinguishable), not a BLIND; the dead PDF `*)` arm is the reachable `PDF-UNREADABLE` arm, and its message prints the extractor's exit status and does not guess a cause.

## Pending operator question: STEP 5e and poppler

PENDING, NOT DECIDED (§11.4.66). `scripts/post_update_hook.sh` STEP 5e maps a sweep BLIND to an ERROR. After this change a consumer pull on a host WITHOUT poppler-utils ends the exported-document row in BLIND (exit 2) when no other defect is found, so STEP 5e reports an ERROR there. Options: (1) declare poppler-utils a setup dependency (it is not declared anywhere in setup today); (2) give the sweep a partial-skip class (exit 4, WARNING) for a missing optional tool; (3) leave it. The hook was not changed and no option is chosen here. Evidence in this repository: the gate's BLIND message and its mutation test case G5b (pdftotext hidden by a PATH shim, exit 2).

## Operator decision recorded: the two §11.4.212 gates

Recorded 2026-12-18 (operator, relayed by the conductor): the fast `CM-DOC-REACHABILITY` (triage group 1) stays in the default sweep; the slow `CM-README-DOC-ENTRYPOINT-COMPLETE` leaves the default sweep and is run on demand. Implemented as follows:

- New registry `config/constitution_rules_sweep_ondemand.tsv`, same seven-field layout, run with `bash scripts/verify-all-constitution-rules.sh --registry config/constitution_rules_sweep_ondemand.tsv`.
- The census (`CM-UNREFERENCED-GATE-BOUND-OR-RETIRED`) binds a gate by a literal in a seam file or by a data-dispatch rule; the "unregistered, too-slow-for-sweep" file is NOT a seam, so moving the gate there would leave it UNBOUND. A new data-dispatch row in `scripts/gates/wiring_data_dispatch.tsv` declares the on-demand registry as read by the (seam-literal) sweep runner, so the gate keeps a running seam.
- The coverage audit (`gate_coverage`) and the reconciliation gate (`CM-GATE-RECONCILED-NOT-FAKE-PASSED`, new `--ondemand`) read the on-demand registry too; a check id may be in only one registry.
- A trial merge with triage group 1 (`task/triage-g1-sweep-registry`) is expected to conflict textually only in `config/constitution_rules_sweep.tsv`; resolve as a union.

## Pre-existing items seen by the reviewer (UNFILED - owed)

Each needs its own tracked item once the id allocator lands (§11.4.302); until then they are listed here, not filed:

1. The ledger ratchet exits 1 on `main` (12 fails).
2. `CM-GATE-COVERAGE-CLASSIFIED` FAILs on `main` (`print_compact_excerpts.sh`); triage group 1 fixes it.
3. The reopens gate (sweep row 318) FAILs on CON-651 (reopen history, no `Reopens.md`), so the default sweep on `main` is already red.
4. `CM-LUMEN-SCOPED-FRESH` depends on host state.
5. `docs/scripts/cm_exported_doc_visually_validated.md` and `..._mutation_test.md` (cross-referenced by the gate and its test) did not exist: both are CREATED in the structural replacement below. The README gate still has no `docs/scripts` guide (§11.4.18, UNFILED - owed).
6. poppler-utils is not declared as a dependency in setup.
7. The R21 ToC entry of `docs/owed_gate_implementations.md` uses a single hyphen where its slug needs two.
8. On the review host Ghostscript cannot open its temp file, so `ps2pdf` writes nothing; the old PDF-EMPTY case skipped (now covered by a hand-written PDF).
9. A stale "(266 gates)" heading.

## Structural replacement after round 5: the verdict matrix

Round 5 returned NO-GO (G6-R5-1, important; G6-R5-2 on the proof-of-batch surface). Rounds 2 to 5 each found one new member of one class: the exported-document PDF-measurability decision. The standing operator decision of 2026-12-09 opens a structural replacement with a fresh 5-round budget; this is its round 1. The fixer did not add a case; it replaced point-fixing with a table:

1. **One precedence function.** The gate's verdict now comes only from `decide()`, over three facts (pairs found, defects proven, PDF arm unmeasured): zero pairs SKIP (3), a defect FAIL (1), an unmeasured arm without a defect BLIND (2), else PASS (0). `--decide P F U` prints it without measuring. FAIL-beats-BLIND is this function's order and nothing else.
2. **One expected-verdict table**, `scripts/gates/cm_exported_doc_visually_validated_matrix.tsv`: every cell of extractor state (ok, absent, broken-127, broken-garbage, broken-failrc, exit0-empty, probe-partial, timeout) x HTML outcome (clean, defect) x PDF outcome (valid, defective, missing, unreadable) x pair count (0, 1, 2) with its expected exit code, header token, and the text that must and must not appear (disclosure wording included). The rules are written in the table's own header, independent of the code. The paired test checks the table is the complete cross product, that `decide()` equals its fact columns, and runs every cell by behaviour as a real fixture.
3. **Mutants derived from the table**: each verdict of `decide()` flipped to each other verdict, each precedence condition dropped or swapped, each half of the probe decision removed or weakened (the reviewer mutants N1, N1b, N2, N3, N4, N5, N5e, N6, RV1b, RV8, RV2b are among them), the time limit removed, the disclosure dropped or limited to an absent tool. Each must be killed by a deviating cell or a `decide()` row. One mutant is an EQUIVALENT: swapping FAIL before SKIP changes no reachable verdict (zero pairs cannot carry a defect); it is not run and not counted as killed.
4. **G6-R5-1** closed: a broken, garbage or fail-rc extractor with an HTML defect gives exit 1 `H1-ABSENT` with a disclosure containing `BROKEN` (table rows `broken-*.defect.*`). **G6-R5-2** closed: a shim printing a strict prefix of the probe phrase gives exit 2 BROKEN (row `probe-partial.clean.*`), and the partial-phrase mutants die on it.
5. **Timeout.** The extractor runs under `timeout -k 2 N pdftotext` (N from `CMXDVV_PDFTOTEXT_TIMEOUT`, default 20). `timeout` signals only the process group it makes for the child, so no group id of the gate is signalled and none can be 0 or 1 (§11.4.263; the signalling is done by coreutils, not by this gate, and was not independently audited here). A hang on the probe is BROKEN (table state `timeout`); a hang on one file after a good probe is `PDF-UNREADABLE ... timed out` (case C6). Without a `timeout` binary the run is unbounded and the census line says so.
6. **Follow-ups closed:** G6-R5-3 (header wording for `PDF-UNREADABLE`, the single-probe limit disclosed in the gate's honest-boundaries block and in the operator guide), G6-R5-4 (test comment and skip lines), G6-R5-5 (this doc's Round field and the G6-R3-6 wording), the missing operator guide (`docs/scripts/cm_exported_doc_visually_validated.md`, plus the mutation-test guide, both linked from `docs/scripts/README.md`), and the PASS message that claimed a PDF twin was checked when none existed (it now prints `PDF-CHECKED=<n>`, the count of PDF twins actually opened and compared).

Not done and still owed: the pdftotext hang on a host without `timeout(1)`; the single control probe (an extractor that passes it and then misreads a file); pair discovery for a PDF-only export.

## Follow-ups (UNFILED - owed)

- G6-R2-7: a regression of the round-1 F1 fix is caught by no green gate; give the census a baseline ratchet or have the reconciliation gate assert every retired gate is BOUND.
- G6-R3-6 (partly done here): the reconciliation gate refuses an identical duplicate check id (also across the two registries), a paired test whose stem is neither contained in the runner's stem nor contains it (a test of another gate whose stem is contained in the runner's stem passes: R2b below), and a scope-narrowing argument from a fixed token list (`--no-*`, `--skip*`, `--only*`, `--quick`, `--shallow`, `--fast*`) whose notes lack a NON-EMPTY `ARGS-SCOPE-REASON:` (the empty-reason case was closed in round 5, G6-R4-2 R1e). These are token and substring rules, narrower than the class. Still owed (G6-R4-2, UNFILED - owed): R1b a narrowing argument off the denylist (`--min-bytes 0`) passes; R1c `--root` pointing at another tree passes; R2b a paired test of another gate whose stem is contained in the runner's stem passes (prefer an exact stem match plus a declared-alias list); R2c a paired test equal to the runner script passes; R3b a duplicate runner under a new check id passes (needs a baseline, duplicates already exist on `main`).
- The Roadmap-Item trailer value `UNFILED - owed (triage group 6)` is NOT a valid id and does NOT match the placeholder grammar of `scripts/release/land_vehicle.sh` (`^(<KEY>-050|<KEY>-PENDING-[A-Za-z0-9._-]*|<TO-BE-MINTED[^>]*>)$`, default key `CON`). It is not an allowed interim form; the four earlier commits of this branch carry it and must be re-stated with an accepted placeholder (for example `CON-PENDING-TRIAGE-G6`) or a real id before any push (G6-R4-5, owed to the conductor).
- G6-R4-4 (UNFILED - owed): the PDF `DEGENERATE` record (RV3), the HTML "could not be read" FAIL arm (RV4) and the `... and N more` line (RV9) are not pinned by the mutation test (RV3 and RV4 predate this branch). The disclosure reason (RV5) is pinned since round 5.
- G6-R4-7 (UNFILED - owed): the on-demand registry has no automatic trigger (run it before a release tag); the `pdftotext` timeout part is closed in the structural replacement above; after a merge with g1 the runner test has two sets of cases labelled A21 to A23, whichever branch lands second should renumber.
