# Convergence assessment and structural round: §11.4.298(H), hosted static files

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-01 |
| Last modified | 2026-12-05T22:40:22Z |
| Status | active |

## Table of contents

- [1. The two earlier rounds, in summary](#1-the-two-earlier-rounds-in-summary)
- [2. Classification (§11.4.276(E)(1))](#2-classification-114276e1)
- [3. What was replaced](#3-what-was-replaced)
- [4. Class enumerations](#4-class-enumerations)
  - [(i) Routes by which excluded things enter](#i-routes-by-which-excluded-things-enter)
  - [(ii) Routes by which a test or verdict leaves](#ii-routes-by-which-a-test-or-verdict-leaves)
  - [(iii) States and events](#iii-states-and-events)
  - [(iv) Statements about other text](#iv-statements-about-other-text)
  - [(v) Derived texts](#v-derived-texts)
- [5. New defects found in this round](#5-new-defects-found-in-this-round)
- [6. Costs and open limits](#6-costs-and-open-limits)
- [Addendum: rounds 3 and 4, and the deferral id](#addendum-rounds-3-and-4-and-the-deferral-id)

Required by §11.4.276(E)(1) at review round 3. Author: a fresh fixer that wrote none of rounds 1 and 2.
Item: RELEASE-GATE-HOSTED-STATIC-2026-12-01. Round budget: 5 (§11.4.276(G.1), no declared extension).
Declared boundary of this item: the wording of clause (H), its notes, mirrors, anchor-level gate and paired
mutation test. The item-level gate (`OWED-GATE-193`) is not part of it.

## 1. The two earlier rounds, in summary

Round 1, NO-GO:

| Id | Finding |
| --- | --- |
| B1 | Excluded content hidden inside allowed files |
| B2 | Provider-dashboard logic, a hosted back end, and data feeds for installed apps passed the class |
| B3 | Uploaded but unserved files escaped the manifest |
| B4 | The live run could be empty, or hollowed by classing tests as destructive |
| B5 | A dropped test vanished from the comparison |
| B6 | Admission did not require the other pre-deployment records |
| B7 | A candidate not passed or not proven could stay in production; unbounded deadline; repeatable restore |
| B8 | A forced restoration republished a removed leak |
| B9 | "Qualifies clause (G) at these points and no other" was false |

Round 2, NO-GO, all accepted:

| Id | Finding |
| --- | --- |
| R1 | The B1 fix excluded every client-side script: a browser is an installed program |
| R2 | B9 open: "that run only" although two runs use the exception |
| R3 | The not-served class made a false claim about §11.4.289 and let tree-reading tests leave the live run |
| R4 | B5 open: delete a failing test and the fresh baseline run omits it too |
| R5 | Withdrawal made a "first tree", so a standing record reset the suite |
| R6 | Mandatory withdrawal conflicted with §11.4.122 |
| R7 | The carrier sentence was looser than the canon |
| n1-n5 | "Such a removal" unclear; the clause's own tools caught by the reader rule; custom-domain file not excepted everywhere; "provider state" too wide; "production target" undefined |

## 2. Classification (§11.4.276(E)(1))

| Finding | Kind | Defect class |
| --- | --- | --- |
| B1, B2, B3 | new class, then same class | (i) something excluded gets in |
| B4, B5 | new class | (ii) a test or verdict leaves silently |
| B6, B7, B8 | new class | (iii) state with no single bounded outcome |
| B9 | new class | (iv) false statement about other text |
| R1 | regression introduced by the B1 fix | (i) |
| R2 | reappeared after reported fixed | (iv) |
| R3 | regression introduced by the B4 fix | (ii), (iv) |
| R4 | reappeared after reported fixed | (ii) |
| R5 | regression introduced by the B4 and B7 fixes | (ii), (iii) |
| R6 | regression introduced by the B7 fix | (iii), (iv) |
| R7 | new class | (v) a derived text differs from the canon |
| n1, n5 | same class | (iii), (i) |
| n2 | regression introduced by the B2 fix | (i) |
| n3, n4 | same class | (v), (ii) |
| new: the array parser (section 5, N1) | wrong-layer evidence | (vi) a proof that does not run the real path |

Every (E)(1) trigger holds (shared classes with blocking findings, reappearances, wrong-layer evidence),
so this round replaces constructions instead of adding sentences.

## 3. What was replaced

1. "The previous suite stays as absent" and "first tree" prose: one append-only per-product TEST LEDGER. It is
   the minimum of what the comparison holds. It reuses the §11.4.293 reason code `baseline-pass-lost`.
2. "Baseline" derived from whatever production serves: a status that exists only after an acceptance, with a
   closed list of ways to lose it; every new acceptance after a loss needs its own record.
3. The restoration, withdrawal and deadline prose: a closed table of how an OPEN UPLOAD can end, plus a
   closed list of the three uploads that exist, plus "at most one admission or open upload".
4. "That run only", "two runs": one defined term, QUALIFICATION RUNS.
5. The review clause on moving a test out of the non-destructive class: the ledger refuses the move.

## 4. Class enumerations

Method: clause (H) was read sentence by sentence against each class. This is a manual enumeration by one
reader, not a mechanical instrument; it has no control needle, so no class is claimed closed beyond the rows
listed (§11.4.276(C)). Ground truth for class (iv) is the text of the named anchors in `Constitution.md`.
Statements about how an operating system treats a script file outside a browser were not probed on any
system (UNCONFIRMED); the wording does not depend on the answer.

### (i) Routes by which excluded things enter

| Route | What stops it |
| --- | --- |
| Server code, functions, templates, jobs, project interfaces | (H3)(2) |
| Machines the project runs, including mirrors and origins | (H3)(1), PRODUCTION TARGET |
| An undeclared mirror or old hostname | PRODUCTION TARGET: each declared, all rules apply |
| Provider settings, rewrite or header files | (H3)(2); an unserved config file also breaks (H4) |
| Logic or data store written at a provider | (H3)(2) |
| Pages loading project code or data from outside the tree (new) | (H3)(2) last item |
| Provider build or injection | (H3)(2), (H4), parity (H7)(b) |
| Packages, images, binaries, WebAssembly, archives | closed list in (H3)(3) |
| Appended, embedded, encoded or dual-format payloads | (H3)(3) |
| Text formats an operating system or installed program treats as instructions | (H3)(3), browser sandbox excepted (R1) |
| A script served for use outside a browser | (H3)(3) second sentence on scripts |
| PDF script, launch action (new), attachment | (H3)(3) |
| Installable web app by markup, manifest, service worker or response header (new) | (H3)(3) |
| Feeds and data read by installed software of the project or on its behalf | (H3)(4); own tools and browsers excepted (n2) |
| Splitting, renaming or moving a part | (H3)(4) |
| Files outside the manifest; a second build | (H4) |
| A host that cannot unpublish without an upload (new) | (H3)(1): excluded, since (H9) must be executable |

### (ii) Routes by which a test or verdict leaves

| Route | What stops it |
| --- | --- |
| Delete or rename, so both fresh runs omit it | ledger (i) and (ii) (R4) |
| Quarantine, topology exemption, waiver, deferral, provisional label | (H10) |
| Skip, blind, error, inconclusive | (H7)(c); ledger (ii) |
| Drop a browser engine, device profile or parameter set (new) | test id includes the configuration |
| Hollow the test, narrow its input, add expected-failure or retry, also in the harness (new) | counts as absent; judged by the independent review |
| Fails on both fresh runs after it once passed (new) | ledger (ii) |
| Reclassify as destructive or not-served | ledger (i); definitions by behaviour, not name (new) |
| Disk, file-address or injected-content test called not-served | (H7)(c) definition (R3) |
| Provider state widened to access logs | excluded (n4) |
| No class; class changed after the first run; empty run; no real engine | (H7)(c) |
| Re-run until green: qualification run (new), parts of (H7) (new), restoration | (H5), (H7), (H9) |
| Live tests on an unverified deployment (new) | (c) only after (a) and (b), §11.4.200(4) |
| Reset by withdrawal, new host, new name, new machine, leaving the class | ledger never lowered (R5) |
| Reset by a standing first-baseline record | one record per loss, made after it (R5) |
| Tests never taken into the ledger | clause (B) still forbids dropping them; not mechanised (see section 6) |

### (iii) States and events

Product states: no baseline; baseline; admitted; open upload (candidate, first-baseline, restoring,
withdrawing). Closes: released, unchanged, restored, withdrawn.

| State | Event | Outcome |
| --- | --- | --- |
| no baseline | candidate checked | no admission, `BLOCKED-NO-BASELINE` |
| no baseline | first-baseline record, tree already served | accepted after a complete (H5) run |
| no baseline | first-baseline record that orders an upload | open first-baseline upload (N2) |
| baseline | first-baseline record | does not apply (N3) |
| baseline | complete admission records | admitted; a second admission is refused (N6) |
| baseline | reading shows the tree is not served, or withdrawal | baseline lost |
| baseline | reading undetermined | no admission (H11); baseline not lost |
| baseline | new target that does not serve the tree | baseline lost |
| baseline | later failing observation after release | tracked issue; ordinary candidate or operator withdrawal; no restoration |
| admitted | listed input changes, or project will not upload (new) | lapses |
| open | all of (H7) by the deadline | released, or accepted for a first baseline |
| open | error, non-pass, class or admission condition shown false, deadline | failed for good |
| failed | old tree intact and new-only paths absent, nothing pending | closed unchanged (N5) |
| failed | restoration possible and permitted | one restoration, or withdrawal if so decided |
| failed | restoration forbidden or impossible, or no baseline | withdrawal |
| restoring | (a) and (b) pass | (c) run and recorded, closed restored |
| restoring | any other result | withdrawal |
| restoring | parity of the failed candidate's own new paths (N4) | previous manifest is the failed candidate's |
| any | recorded operator order to withdraw (new) | withdrawal |
| withdrawing | shown done | closed withdrawn, baseline lost |
| withdrawing | not shown done | stays open, operator told, no upload |
| after release | upload the same or an older tree again | new candidate |
| after release | attach to a release, manual QA, tag | needs `RELEASABLE` |
| after a mismatch or `FAIL` | same tree again | only with a new admission naming the cause, fixed outside the tree |

### (iv) Statements about other text

| Statement | Check | Result |
| --- | --- | --- |
| §11.4.289 amended once | candidate run, baseline run and first-baseline run all use the file server | one term, qualification runs (R2) |
| NOT-SERVED tests "are not LIVE under §11.4.289" | that anchor defines unit class by a double | removed (R3) |
| §11.4.271, §11.4.248 "keep full text" | (H10) stops their allowances at these seams | stated as a changed reading, with §11.4.236(4), §11.4.234(D), §11.4.135(4), §11.4.290 |
| §11.4.236(1) | pre-deployment `PASS` | restoration exception stated; first-baseline upload has no comparison verdict |
| §11.4.200(4) | validation needs a verified deployment | (c) follows (a) and (b) |
| §11.4.122 | withdrawal is a removal | only under a recorded decision (R6) |
| §11.4.293 "every regression rule unchanged" | the ledger adds to the baseline's passes | now "kept", plus the addition, also in the note |
| clause (G) last sentence | claims proof of connected hardware | (H2) says it does not hold for this class |
| clauses (C), (D) own target hardware | none exists for this class | named in (H1) |
| `CM-RELEASE-GATE-PER-PRODUCT` contract (outside (A) to (G)) | would fire on the admitted upload | (H14) states how it reads |
| (H11) "written by hand is not met" | operator decisions are not machine-written | excepted: shown by the §11.4.66 record (N7) |
| (H8) "only uploads" | contradicted clause (D)'s open first-baseline route | three uploads listed (N2) |

§11.4.50, §11.4.151, §11.4.185, §11.4.264, §11.4.267: no changed reading found.

### (v) Derived texts

Four carriers: one identical block, now with the failure rule, withdrawal condition and ledger (R7).
Notes in §11.4.289 and §11.4.293 follow the new wording. Deferral row, owed-gate entry and `CHANGELOG.md`
follow (H14). Generated index, groups and progressive files come from the generators. The carriers are a
summary: (H) governs where they are shorter.

## 5. New defects found in this round

| Id | Defect |
| --- | --- |
| N1 | The gate's marker array held a comment line. The paired mutation test splits the array with `shlex.split`, which keeps comments, so the comment's words became "markers" (reproduced by parsing the array at head `ccbbb590`). Those cases cannot name the expected failed check. The comment now sits above the array. |
| N2 | A product with nothing admitted in production could never publish: no baseline, so no admission, and (H8) allowed no other upload, although clause (D) leaves the way to a first baseline to an operator record. Now one bounded upload, only if that record orders it. |
| N3 | Without a limit, such a record could upload without comparison while a baseline existed. It now applies only without a baseline. |
| N4 | After a restoration the parity reading did not ask whether the failed candidate's own new files were gone. |
| N5 | "Failed but production unchanged" had no outcome, and a check of the old files alone would have left new files served. |
| N6 | Two admissions could exist at once. |
| N7 | (H11) rejected hand-written records, the operator's decisions included. |

## 6. Costs and open limits

- A ledger entry cannot be removed, reclassified or weakened without a further amendment; this includes tests
  of pages that are deliberately removed.
- A once-passed test that stops passing for any reason (a browser update, a new machine) blocks releases.
- Each part of (H7) is performed once. A harness, network or provider fault after upload ends in restoration.
- A tree that failed with a mismatch or `FAIL` needs a named cause fixed outside the tree to be admitted
  again. A tree of an unreleased candidate can never be a first baseline; after a withdrawal caused by a
  provider fault, a reproducible build of the same sources cannot be used as one.
- A failed first-baseline upload ends in withdrawal even if an earlier, never admitted site was online.
- A new production target that does not already serve the baseline loses the baseline.
- A withdrawal that cannot be shown done (for example a name that cannot be read at all) leaves the upload
  open and blocks every further upload.
- The operator's class decision must permit withdrawal in advance for the forced cases.
- Not mechanised: judging a weakened test or a hidden payload; tests that no released or accepted run took
  into the ledger; every item-level condition (`OWED-GATE-193`). The ledger knows nothing before the first
  acceptance.
- The paired mutation tests were not run by this fixer. The anchor gate was run: it fails on the tree of
  head `ccbbb590` with the new markers and pins and passes on the new tree. Whether the wording is right is
  for the independent review.

## Addendum: rounds 3 and 4, and the deferral id

- Round 3 (head `c91bca59`, NO-GO). B-1: the first-baseline upload did not require the (H5) results to pass, so a tree with failed or unrun tests could reach users; fixed by requiring every test `PASS` (one reviewed provider exception, which must then pass live) and by disclosing the upload as a relaxation outside the request. B-2: the same tree could be admitted again after a non-`FAIL` non-pass until the live run passed (the repeat-run row above missed this route); fixed by requiring a named, established cause fixed outside the tree after any failed upload. Non-blocking 1, 2, 3 and 5 applied; 4 (live checks when an already served tree is accepted) not applied and left to the operator.
- Round 4 (head `dcb2ea2a`, GO on the wording). Five non-blocking items were left unapplied and are listed in the pull request: a trivially changed tree is a new candidate; the provider exception has no count limit; the carrier summary of the first upload is shorter than the clause; a `FAIL` kept from a stopped run is permanent and is not listed among the costs; this record had stopped at round 2.
- After round 4: the deferral id was changed to `OWED-GATE-193`, because two other open pull requests of this repository already use 189 to 192. No other wording changed.
