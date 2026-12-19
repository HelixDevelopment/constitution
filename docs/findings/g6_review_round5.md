# Triage group 6 — review round 5 findings and the review-protocol-v2 fix round

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T17:00:00Z |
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
| G6S-R5-2 | The twin is compared with its own title: an HTML twin must have an `<h1>` element whose normalised text equals the source H1 (any `<h1>`, because pandoc emits a title-metadata `<h1>` first); a PDF twin must have a run of whole lines equal to it that STARTS within the first 4 non-empty lines of its text (round 6 fix round 1, G6V2-R1-2; before that the run was accepted anywhere, so 21 of 182 cross pairs of the real PDFs passed). The normaliser keeps non-ASCII letters (UTF-8 punctuation folded). Pinned by probes `otherdoc`, `pandoctitle`, `nonascii`, `pdfsub` and mutants N1, N2, N3, N6. |
| G6S-R5-3 | All 19 reviewer mutants are replayable files in `scripts/gates/cm_exported_doc_visually_validated_mutants/`, each with a probe, replayed by `cm_exported_doc_visually_validated_reviewer_mutants_test.sh`; 27 mutants of the round-6 changes are in the index (the 19 plus 8 more), and fix round 1 adds 18 (see [Fix round 1](#fix-round-1-review-g6v2-r1)). |
| G6S-R5-4 | TRP1 is killed by signal injection (probe `termtrap`); the false equivalence claim was removed. |
| G6S-R5-5 | An equivalence is reported only when a cell really ran (`XC_RAN`). |
| G6S-R5-6 | The creating child ignores HUP, INT and TERM; mutant N5, probe `groupterm`. |
| G6S-R5-7 | The H1 of a source is read as `# `, `#<TAB>`, up to three leading spaces, or setext, outside YAML front matter and fenced code. |
| G6S-R5-8 | `--root` or `--min-bytes` as the last argument is BLIND USAGE; mutant N4, probe `shift`. |
| G6S-R5-11 | Revision header dates bumped. |
| G6S-R5-16 | Guide states the scope of the visited-count check. |
| G6S-R5-17 | The printed fence list and the applied list are one list in the same order, equality pinned by the new test. |
| G6S-R5-18 | The RED replay is reported as behavioural failures and build failures separately (the replay test prints build failures and survivals as separate lines: `scripts/gates/cm_exported_doc_visually_validated_reviewer_mutants_test.sh`, "could not be built" versus "SURVIVED"). |

## Classes closed

- Every exit that can follow a recorded defect goes through `decide()`. The usage, walk-start and scratch-directory blinds are raised before any pair is measured, so no defect can exist; the control-needle blind runs only after `decide()` said PASS.
- Every verdict branch of the H1, HTML-identity and PDF-identity code has a probe and a mutant file (index in the mutants directory); fix round 1 added the ones review G6V2-R1 found missing.

## Follow-ups (not fixed here)

No tracked ids are minted here (the id allocator is not landed, §11.4.302(B) owed): R5-9 (PDF DEGENERATE line when the source has no H1), R5-10 (stem containment in `cm_gate_reconciled_not_fake_passed.sh`: a gate accepts a paired test that belongs to another gate, a false PASS on a gate-verdict surface, so CRITICAL class; own item `CON-PENDING-G6-R5-10-STEM-CONTAINMENT`, placeholder name, no id minted), R5-12 (follow-ups carry no tracked id), R5-13 (UQ1 timing; a barrier is needed), R5-15 (closed by review G6V2-R1: 229/229 under `en_US.UTF-8`).

## Fix round 1 (review G6V2-R1)

Review of `3cb92e11` gave NO-GO (backup ref `backup/g6-r1-pre`). Class fixes:

| Id | Disposition |
| --- | --- |
| G6V2-R1-1 | An early-exiting reader (`grep -q`) in a condition under `pipefail` gave SIGPIPE 141 and a false, unstable H1-ABSENT with many `<h1>`. Every such stage in the gate is now `grep ... >/dev/null` (HTML identity, control probe) and the PDF awk no longer needs `head`. Probe `sigpipe` (1200 extra `<h1>`, 20 runs, all PASS) and mutant S1. |
| G6V2-R1-2 | The PDF run must start within the first 4 non-empty lines (`PDF_LEAD_LINES`). The replay test runs a cross-pair matrix over the real 14 documents through the real gate (14 self pairs PASS, 182 cross pairs FAIL, 0 accepted). Probe `p_pdflead`, mutant A1. |
| G6V2-R1-3 | All 14 reviewer mutants X01-X14 are replayable files with a fixture each (setext, front matter `---` and `...`, fence, `#<TAB>`, indentation, `--min-bytes` last, `<H1>`, numeric entity, second `# ` heading, wrapped and second-line PDF titles). X13 was a mutant that makes the gate a false PASS; its probe `f_second` kills it. |
| G6V2-R1-5 | A trailing CR is stripped in `h1_of` (setext and front matter in CRLF sources). Probe `f_crlf`, mutant C1. |
| G6V2-R1-6 | A fence closes only on the same character with at least the opening length. Probe `f_fencemix`, mutant F1. |
| G6V2-R1-9 | Docs corrected (PDF rule, R5-4 and R5-5 fixed, mutant counts, R5-18 evidence, real modification time). |
| G6V2-R1-11 | The "nothing further was measured" wording removed from the scratch disclosure. |
| G6V2-R1-12 | The replay test has a row in `config/full_suite_manifest.tsv` and a row in `config/constitution_rules_sweep.tsv`. |
| G6V2-R1-14 | The second `UM1` is renamed `UM7`. |

Not fixed here (follow-ups, placeholder names, no ids minted): R1-4 (PDF join and position are now pinned by fixtures `p_pdfwrap` and `p_pdftitle2`, so only the live-tree dependence note remains: closed), R1-7 (a link or image in the H1: `CON-PENDING-G6-R1-7-LINK-IN-H1`), R1-8 (`<h1>` inside an HTML comment: `CON-PENDING-G6-R1-8-HTML-COMMENT`), R1-10 (header definition of NO-H1 and the "must appear in the rendered bytes" message text: `CON-PENDING-G6-R1-10-GATE-WORDING`), R1-13 (replay probes compare exit code and token only: `CON-PENDING-G6-R1-13-PROBE-TEXT`). Known limit: the PDF lead window of 4 lines is a measured choice (all 14 real PDFs start within 2), not a proof for every renderer.

## Trailer restatement (R5-14)

History is not rewritten. Commits `180d87a2`, `854da404`, `137cc111`, `942f2af2` carry `Roadmap-Item: UNFILED - owed (triage group 6)` and `6709f823`, `6092c458` carry no `Roadmap-Item` trailer; all six belong to `Roadmap-Item: CON-PENDING-TRIAGE-G6`, restated here and in the trailer of this round's commits.
