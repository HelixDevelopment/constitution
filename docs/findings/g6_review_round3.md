# Triage group 6 — review round 3 findings, structural round 4 and pending questions

| Field | Value |
| --- | --- |
| Revision | 10 |
| Created | 2026-12-18 |
| Last modified | 2026-12-21T09:00:00Z |
| Status | active |
| Branch | `task/triage-g6-ledger` (local, unpushed) |
| Round | The doc records rounds 4 and 5 (§11.4.276; round 4 a STRUCTURAL round, §11.4.276(E)) and the structural replacement that opened after the round-5 NO-GO: round 1 of a fresh 5-round budget (standing operator decision of 2026-12-09, reported to the operator afterwards) |

## Table of contents

- [Convergence assessment](#convergence-assessment)
- [G6-R3-1 — what the review measured, and the rule that replaced it](#g6-r3-1--what-the-review-measured-and-the-rule-that-replaced-it)
- [Operator decision recorded: STEP 5e and poppler](#operator-decision-recorded-step-5e-and-poppler)
- [Operator decision recorded: the two §11.4.212 gates](#operator-decision-recorded-the-two-114212-gates)
- [Pre-existing items seen by the reviewer (UNFILED - owed)](#pre-existing-items-seen-by-the-reviewer-unfiled---owed)
- [Structural replacement after round 5: the verdict matrix](#structural-replacement-after-round-5-the-verdict-matrix)
- [Review G6S-R1 of the structural replacement and its fix](#review-g6s-r1-of-the-structural-replacement-and-its-fix)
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

## Operator decision recorded: STEP 5e and poppler

DECIDED (operator, 2026-12-18 evening, §11.4.66): poppler-utils is a setup-only dependency, and the exported-document gate is NOT registered in the default sweep before v74 (quote: "do not register exported-doc gate in the sweep before v74"). The rows `CM-EXPORTED-DOC-VISUALLY-VALIDATED` and `CM-EXPORTED-DOC-VISUALLY-VALIDATED-REPLAY` therefore live in `config/constitution_rules_sweep_ondemand.tsv` (run with `--registry`), not in `config/constitution_rules_sweep.tsv`; the gate keeps a running seam through that registry (round-9 delta review D1). The earlier text of this section ("PENDING, NOT DECIDED") is superseded. `scripts/post_update_hook.sh` STEP 5e still maps a sweep BLIND to an ERROR; with the gate off the default sweep a pull no longer reaches that case. Registering it in the default sweep is a v74 question.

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
5. **Timeout.** The extractor runs under `timeout -k 2 N pdftotext` (N from `CMXDVV_PDFTOTEXT_TIMEOUT`, default 20). `timeout` signals only the process group it makes for the child, so no group id of the gate is signalled and none can be 0 or 1 (§11.4.263; the signalling is done by coreutils, not by this gate, and was not independently audited here). A hang on the probe is BROKEN (table state `timeout`); a hang on one file after a good probe is `PDF-UNREADABLE ... timed out` (case C6). Without a `timeout` binary the run is unbounded and the gate prints one notice saying so right after the PDF-scope line (G6S-R1-2 corrected the earlier "census line" wording; see also the kill-after limit under G6S-R1 below).
6. **Follow-ups closed:** G6-R5-3 (header wording for `PDF-UNREADABLE`, the single-probe limit disclosed in the gate's honest-boundaries block and in the operator guide), G6-R5-4 (test comment and skip lines), G6-R5-5 (this doc's Round field and the G6-R3-6 wording), the missing operator guide (`docs/scripts/cm_exported_doc_visually_validated.md`, plus the mutation-test guide, both linked from `docs/scripts/README.md`), and the PASS message that claimed a PDF twin was checked when none existed (it now prints `PDF-CHECKED=<n>`, the count of PDF twins actually opened and compared).

Not done and still owed: the pdftotext hang on a host without `timeout(1)`; the single control probe (an extractor that passes it and then misreads a file); pair discovery for a PDF-only export.

## Review G6S-R1 of the structural replacement and its fix

The independent review of the structural replacement (head `6709f823`, NO-GO, report `/mnt/DATA7TB/claude-tmp/reviews/g6s_r1/report.md`) found one blocking finding and follow-ups. Counting: of the "42 mutants killed" of the replacement, 31 are table-derived (12 verdict flips, PRC1 to PRC3, PRS1, PB1 to PB9, UM1 to UM6) and 11 are named M-block mutants; the earlier "42 derived from the table" overstated that.

1. **G6S-R1-1 (blocking, closed).** The matrix had no pair-order dimension: its two-pair cells always varied `docs/doc.md` and kept `docs2/b.md` clean, and the gate sorted with the caller's locale, so under `en_US.UTF-8` the varied pair was always last and a leak into LATER pairs (the reviewer's R1b, R27, R1f) survived. The fix is at class level: (a) the gate walks files in `LC_ALL=C sort` order and every cell puts each pair in its own slot directory `s1`, `s2`, `s3`; (b) the matrix has a layout dimension: 1 pair; 2 pairs with the varied pair first and last; 3 pairs with the varied pair in the middle and a clean companion before and a defective-PDF companion after it, and the reverse (328 cells); (c) every cell now also checks the machine line (BLIND names its subclass), the "census N pairs" line, the "D defect(s) across N pairs" count, `PDF-CHECKED=<k>` and the name of the FIRST unmeasured PDF; (d) the table's RULES are executed against every row (closes G6S-R1-4); (e) 19 cross-pair state-leak mutants (7 generic "reset or poison one per-pair variable at the top of every pair", the reviewer's R1b/R1c/R27/R1f and LK5 to LK12) must each be killed by a CELL, in both `LC_ALL=C` and `LC_ALL=en_US.UTF-8`; (f) a locale cell asserts `docs/` is reported before `docs2/` under a locale whose own sort reverses them.
2. **G6S-R1-2 (closed or documented).** `CMXDVV_PDFTOTEXT_TIMEOUT` of `0` and any value with a leading zero are refused as BLIND USAGE (0 would have switched the limit off). The kill-after limit stays as a documented limit, not a fix: measured here on uutils coreutils 0.10.0, `-k` and `-s KILL` both reach only the direct child, so a grandchild that ignores TERM can outlive the limit; signalling a group ourselves was rejected (§11.4.263: no group id of ours is signalled). A TERM-ignoring DIRECT child is pinned (case C7: bounded by the kill-after, status 137 reported as "timed out"), the no-`timeout` notice is pinned (N2), `timeout` is in the Dependencies list, and the header now says the notice is printed after the PDF-scope line.
3. **G6S-R1-3 (closed).** Pinned by tests and mutants: R11/R11b (the first unmeasured PDF is named, in walk order), R19b and R19 (`--no-pdf`, case NP), R20 (`--decide` digits), R5 (every fenced tree, case FN, one mutant per tree), R5b (0-byte HTML twin is DEGENERATE, case Z), R6b (the machine BLIND line names its subclass), R9 (a blind extractor must reach BLIND, case ND), R3, R4, R15, R23.
4. **G6S-R1-5 (closed).** The gate's file order no longer depends on the locale.
5. **G6S-R1-6 (closed except one).** The G5 skip text now names the cases that exercise the PDF arm, and skipped-with-reason cases are printed and tallied separately, never as passes; the test header no longer states a count of table-derived mutants; the unused `v_exit` is gone and `case "$v_tok"` has a default arm that refuses an unknown token as BLIND (mutant R10). Still owed: the duplicated A21 to A23 labels in the sweep runner test appear only after the merge with g1 (G6-R4-7, UNFILED - owed; the label fix belongs to whichever branch lands second).

## Review G6S-R2 and its fix (round 2 of the structural budget)

Review G6S-R2 (head `6092c458`, NO-GO, `/mnt/DATA7TB/claude-tmp/reviews/g6s_r2/report.md`): one blocking finding, three follow-ups. The shipped gate was correct on every tree; the hole was in its proof.

1. **G6S-R2-1 (blocking, closed by a class inventory).** The pair-order and leak dimension covered the matrix vocabulary only (varied pair never in slot 3; one class carried a defect after another pair). Fixed by property: layouts `3:first` and `3:last` (+128 matrix cells, 456 in all); a class x position table of the eight per-pair FAIL classes (24 cells at slot 1, 2, 3; 8 cells with two members of one class in slots 1 and 3; 56 cross-class cells, every ordered pair of two classes), each checking the exact ordered FAIL lines and the `not rendered from <rel>` text; the reviewer's 23 mutants (PO1 to PO10, LKX1 to LKX12, UV1) adopted and required to die in a CELL.
2. **G6S-R2-2 (closed as documented, not fixed).** The gate itself blocks for a TERM-ignoring grandchild's whole life; the header, guide and a new case (C8) say so. Writing the output to a file was not done: every extractor stand-in of the test prints to stdout.
3. **G6S-R2-3 (closed).** `Roadmap-Item` is now a real git trailer of the fix commit (the two earlier commits and four older ones are still owed to the conductor before any push, G6-R4-5).
4. **G6S-R2-4 (closed).** G5 uses a hand-written zero-text PDF (no skip); the test pins `LC_ALL=C` (`CMXDVV_TEST_LOCALE` selects another); case ORD (twelve sibling directories in a scrambled creation order) makes PO7 (sort removed) die on any volume.

## Follow-ups (UNFILED - owed)

- G6-R2-7: a regression of the round-1 F1 fix is caught by no green gate; give the census a baseline ratchet or have the reconciliation gate assert every retired gate is BOUND.
- G6-R3-6 (partly done here): the reconciliation gate refuses an identical duplicate check id (also across the two registries), a paired test whose stem is neither contained in the runner's stem nor contains it (a test of another gate whose stem is contained in the runner's stem passes: R2b below), and a scope-narrowing argument from a fixed token list (`--no-*`, `--skip*`, `--only*`, `--quick`, `--shallow`, `--fast*`) whose notes lack a NON-EMPTY `ARGS-SCOPE-REASON:` (the empty-reason case was closed in round 5, G6-R4-2 R1e). These are token and substring rules, narrower than the class. Still owed (G6-R4-2, UNFILED - owed): R1b a narrowing argument off the denylist (`--min-bytes 0`) passes; R1c `--root` pointing at another tree passes; R2b a paired test of another gate whose stem is contained in the runner's stem passes (prefer an exact stem match plus a declared-alias list); R2c a paired test equal to the runner script passes; R3b a duplicate runner under a new check id passes (needs a baseline, duplicates already exist on `main`).
- The Roadmap-Item trailer value `UNFILED - owed (triage group 6)` is NOT a valid id and does NOT match the placeholder grammar of `scripts/release/land_vehicle.sh` (`^(<KEY>-050|<KEY>-PENDING-[A-Za-z0-9._-]*|<TO-BE-MINTED[^>]*>)$`, default key `CON`). It is not an allowed interim form; the four earlier commits of this branch carry it and must be re-stated with an accepted placeholder (for example `CON-PENDING-TRIAGE-G6`) or a real id before any push (G6-R4-5, owed to the conductor).
- G6-R4-4 (UNFILED - owed): the PDF `DEGENERATE` record (RV3), the HTML "could not be read" FAIL arm (RV4) and the `... and N more` line (RV9) are not pinned by the mutation test (RV3 and RV4 predate this branch). The disclosure reason (RV5) is pinned since round 5.
- G6-R4-7 (UNFILED - owed): the on-demand registry has no automatic trigger (run it before a release tag); the `pdftotext` timeout part is closed in the structural replacement above; after a merge with g1 the runner test has two sets of cases labelled A21 to A23, whichever branch lands second should renumber.

## Review G6S-R3 and its fix (structural round 4, branch `task/triage-g6-ledger-r4`)

| Finding | Disposition |
| --- | --- |
| R3-1 stdin leak from the pair loop (blocking) | Closed by property: array walk, `</dev/null` on every external call, `n_seen == total` assertion. |
| R3-2 test reach (blocking) | Closed: WALK tree of 14 classes x 3 orders, long/spaced/mixed-case names, RL/NL/TERM cells, TMPDIR-leak check, 19 reviewer mutants + K1-K3 + 6 new, each killed by a named cell. |
| R3-3 timeout in cells | Closed: every cell pins 20 s except the explicit timeout cells. |
| R3-4 symlinked root | Closed: `find -H`, RL cell. |
| R3-5 (R2-2 re-judged) | Honest re-judgement: the earlier "documented, not fixed" disposition was wrong; the extractor now writes to a file, so the gate no longer blocks for the grandchild's life (C8). |
| R3-6 symlinked twin size | Closed: `stat -L`. |
| R3-7 trap before mktemp | Closed: trap first, one scratch dir, TERM cell. |
| R3-8 newline in directory name | Closed: NUL-delimited walk, NL cell. |
| R3-9 `--quiet` header | Closed. |
| R3-10 unreadable source reported NO-H1 | Closed: UNVERIFIED. |
| R3-11 no-pdftotext SKIP wording nit | NOT done. |
| R3-12 trailers | New commits carry `Roadmap-Item: CON-PENDING-TRIAGE-G6` directly above `Co-Authored-By`. Old commits not rewritten; trailers to restate before any push: `180d87a2`, `854da404`, `137cc111`, `942f2af2` (`UNFILED - owed (triage group 6)`), `6709f823`, `6092c458` (`Roadmap-Item` in the body, not a trailer). |

CORRECTION (round 5, G6S-R4-1/R4-2): EQ1 and EQ2 were claimed equivalent here and are NOT: the control-probe extraction runs outside the loop, so the loop's `done </dev/null` never protected it, and an HTML twin that is a symlink to /dev/stdin reads the caller's stdin. They are now killed by the stdin-state cell; see `g6_review_round4.md`.

## Round-9 delta review (2026-12-20): D1, D2 and follow-ups

- D1 (important) fixed: the two exported-document rows moved from the default sweep to `config/constitution_rules_sweep_ondemand.tsv`, per the operator decision above.
- D2 (minor) fixed: the oracle test and the reviewer-mutants test are declared `too-slow-for-sweep` in `config/constitution_rules_sweep_unregistered.tsv`, so `CM-GATE-COVERAGE-CLASSIFIED` is back to main's single pre-existing defect.
- Follow-ups, each a placeholder id until minted (§11.4.293(A)): `CON-PENDING-G6-N6` (allowlist text describes only the smaller direction of the 3 limit variables), `CON-PENDING-G6-N7` (`gate_env_override.sh:236` prints "has no CM_GATE_TM_SEAMS row" for every refusal), `CON-PENDING-G6-N8` (the placeholder trailer on this branch needs a real id before landing), `CON-PENDING-G6-N9-F12`, `CON-PENDING-G6-SHARED-PDF-PROBE`, `CON-PENDING-G6-GATE-ENV-TEST-MODE-CHECKER` (`cm_gate_env_test_mode_scoped.sh` does not exist).
- Main-level issues spotted, reported under §11.4.302 and NOT fixed here: `CON-PENDING-MAIN-M1` (`CM-GATE-COVERAGE-CLASSIFIED` FAIL, `print_compact_excerpts.sh` unclassified, makes A20 fail), `CON-PENDING-MAIN-M2` (`CM-UNREFERENCED-GATE-BOUND-OR-RETIRED` REFUSE with 67 UNBOUND gates; `CM-GATE-RECONCILED-NOT-FAKE-PASSED` BLIND), `CON-PENDING-MAIN-M3` (`cm_unreferenced_gate_bound_or_retired.sh` rewrites the tracked `scripts/gates/wiring_sweep_result.tsv`; intended or not is UNCONFIRMED).

## Landing-time follow-ups (2026-12-21)

- N-2 fixed: the two sentences that still placed the exported-doc gate in the default sweep (`scripts/gates/gate_ledger_deferrals.tsv` header, `docs/owed_gate_implementations.md` section R22) now say both slow gates are registered in `config/constitution_rules_sweep_ondemand.tsv` (operator decision 2026-12-18).
- N-1 fixed: the reviewer-mutants replay's `timeout` calls now pass `-k 5`.
- `CON-PENDING-TRIAGE-G6-N3` and `CON-PENDING-TRIAGE-G6-N4`: review follow-ups N-3 and N-4 of `/mnt/DATA7TB/claude-tmp/reviews/g6_delta2/report.md`, recorded as placeholders; no tracker ids exist and none are hand-minted.
