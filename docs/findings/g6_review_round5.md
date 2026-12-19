# Triage group 6 — review round 5 findings and the review-protocol-v2 fix round

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T09:00:00Z |
| Status | active |
| Branch | `task/triage-g6-ledger-v2` (local, unpushed), from `cfc75871`; backup ref `backup/g6-s5-pre` |
| Round | One class-based round under review protocol v2, fresh budget (replaces a round 6 of the old approach) |

## Table of contents

- [Dispositions](#dispositions)
- [Classes closed](#classes-closed)
- [Follow-ups (not fixed here)](#follow-ups-not-fixed-here)
- [Trailer restatement (R5-14)](#trailer-restatement-r5-14)

## Dispositions

| Id | Disposition |
| --- | --- |
| G6S-R5-1 | A failure to make the extractor-output file is an unmeasured PDF arm routed through `decide()`: a proven defect stays a FAIL (disclosed), a defect-free tree is BLIND. The post-loop "walk ended early" arm takes the same route. Pinned by probe `scratchdefect` and mutant V1. |
| G6S-R5-2 | The twin is compared with its own title: an HTML twin must have an `<h1>` element whose normalised text equals the source H1 (any `<h1>`, because pandoc emits a title-metadata `<h1>` first); a PDF twin must contain a run of whole lines equal to it. The normaliser keeps non-ASCII letters (UTF-8 punctuation folded). Pinned by probes `otherdoc`, `pandoctitle`, `nonascii`, `pdfsub` and mutants N1, N2, N3, N6. |
| G6S-R5-3 | All 19 reviewer mutants are replayable files in `scripts/gates/cm_exported_doc_visually_validated_mutants/`, each with a probe, replayed by `cm_exported_doc_visually_validated_reviewer_mutants_test.sh`; six mutants of this round's changes are added. |
| G6S-R5-5 | See [Follow-ups](#follow-ups-not-fixed-here). |
| G6S-R5-6 | The creating child ignores HUP, INT and TERM; mutant N5, probe `groupterm`. |
| G6S-R5-7 | The H1 of a source is read as `# `, `#<TAB>`, up to three leading spaces, or setext, outside YAML front matter and fenced code. |
| G6S-R5-8 | `--root` or `--min-bytes` as the last argument is BLIND USAGE; mutant N4, probe `shift`. |
| G6S-R5-11 | Revision header dates bumped. |
| G6S-R5-16 | Guide states the scope of the visited-count check. |
| G6S-R5-17 | The printed fence list and the applied list are one list in the same order, equality pinned by the new test. |
| G6S-R5-18 | The RED replay is reported as behavioural failures and build failures separately (see the hand-back). |

## Classes closed

- Every exit that can follow a recorded defect goes through `decide()`. The usage, walk-start and scratch-directory blinds are raised before any pair is measured, so no defect can exist; the control-needle blind runs only after `decide()` said PASS.
- Every verdict branch has a probe (index in the mutants directory).

## Follow-ups (not fixed here)

No tracked ids are minted here (the id allocator is not landed, §11.4.302(B) owed): R5-4 (TRP1 is not an equivalent; kill it by signal injection), R5-5 (an equivalence is reported without a cell having run), R5-9 (PDF DEGENERATE line when the source has no H1), R5-10 (stem containment in `cm_gate_reconciled_not_fake_passed.sh`), R5-12 (follow-ups carry no tracked id), R5-13 (UQ1 timing; a barrier is needed), R5-15 (full `en_US.UTF-8` run record).

## Trailer restatement (R5-14)

History is not rewritten. Commits `180d87a2`, `854da404`, `137cc111`, `942f2af2` carry `Roadmap-Item: UNFILED - owed (triage group 6)` and `6709f823`, `6092c458` carry no `Roadmap-Item` trailer; all six belong to `Roadmap-Item: CON-PENDING-TRIAGE-G6`, restated here and in the trailer of this round's commits.
