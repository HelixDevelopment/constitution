# Triage group 6 — review round 5 findings and the review-protocol-v2 fix round

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-19 |
| Last modified | 2026-12-20T16:00:00Z |
| Status | active |
| Branch | `task/triage-g6-ledger-v2` (local, unpushed), from `cfc75871`; backup ref `backup/g6-s5-pre` |
| Round | One class-based round under review protocol v2, fresh budget (replaces a round 6 of the old approach) |

## Table of contents

- [Dispositions](#dispositions)
- [Classes closed](#classes-closed)
- [Follow-ups (not fixed here)](#follow-ups-not-fixed-here)
- [Trailer restatement (R5-14)](#trailer-restatement-r5-14)
- [Round 6 (structural replacement, review G6V2-E)](#round-6-structural-replacement-review-g6v2-e)

## Dispositions

| Id | Disposition |
| --- | --- |
| G6S-R5-1 | A failure to make the extractor-output file is an unmeasured PDF arm routed through `decide()`: a proven defect stays a FAIL (disclosed), a defect-free tree is BLIND. The post-loop "walk ended early" arm takes the same route. Pinned by probe `scratchdefect` and mutant V1. |
| G6S-R5-2 | The twin is compared with its own title: an HTML twin must have an `<h1>` element whose normalised text equals the source H1 (any `<h1>`, because pandoc emits a title-metadata `<h1>` first); a PDF twin must have a layout block (`pdftotext -bbox-layout`, first 2 pages) equal to it, set in the largest type (fix round 2, G6V2-B; fix round 1 used a lead window of 4 text lines, which failed correct twins with front matter; before that the run was accepted anywhere, so 21 of 182 cross pairs of the real PDFs passed). The normaliser keeps non-ASCII letters (UTF-8 punctuation folded). Pinned by probes `otherdoc`, `pandoctitle`, `nonascii`, `pdfsub` and mutants N1, N2, N3, N6. |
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

Not fixed here (follow-ups, placeholder names, no ids minted): R1-4 (PDF join and position are now pinned by fixtures `p_pdfwrap` and `p_pdftitle2`, so only the live-tree dependence note remains: closed), R1-7 (a link or image in the H1: `CON-PENDING-G6-R1-7-LINK-IN-H1`), R1-8 (`<h1>` inside an HTML comment: `CON-PENDING-G6-R1-8-HTML-COMMENT`), R1-10 (header definition of NO-H1 and the "must appear in the rendered bytes" message text: `CON-PENDING-G6-R1-10-GATE-WORDING`), R1-13 (replay probes compare exit code and token only: `CON-PENDING-G6-R1-13-PROBE-TEXT`). The lead window of 4 lines named in G6V2-R1-2 was replaced in fix round 2.

## Trailer restatement (R5-14)

History is not rewritten. Commits `180d87a2`, `854da404`, `137cc111`, `942f2af2` carry `Roadmap-Item: UNFILED - owed (triage group 6)` and `6709f823`, `6092c458` carry no `Roadmap-Item` trailer; all six belong to `Roadmap-Item: CON-PENDING-TRIAGE-G6`, restated here and in the trailer of this round's commits.

## Fix round 2 (review G6V2-B, second independent reviewer, NO-GO on `ca7f2625`)

Class: PDF identity was decided by line counts and containment, and the file-name title counted as identity. Fixed by class, not by instance: the PDF identity is now structural.

| Id | Finding and fix |
| --- | --- |
| G6V2-B-1 | Regression: the 4-line lead window failed correct twins (YAML front matter, a three-line notice above the H1; the exporter reads `-f markdown-yaml_metadata_block`, so the front matter is rendered as text). The window is deleted. A PDF twin is read through `pdftotext -bbox-layout`; its H1 must equal a whole layout block. |
| G6V2-B-2 | False PASS: pandoc's `<h1 class="title">` (built from the file name) and the first PDF block (the same stem) counted as identity, so two documents with one file name (the §11.4.153 Status files) passed as each other's twin. Both are excluded from identity; round 4 (G6V2-C-1, C-2) corrected the first claim that this made the twin case impossible: the stem block now counts in the largest-type measurement, so a document with no larger heading on pages 1-2 FAILs, but a document whose first largest-type block is its own H1 still has to match. |
| G6V2-B-3 | False PASS: a whole line that is a prefix of a longer wrapped title was accepted. Equality with a whole block replaces line runs; a wrapped title is one block. |
| G6V2-B-5 | The first 20 s extraction limit bit on long documents: only the first 2 pages are extracted (`-l 2`). |
| G6V2-B-6 | Lead and branch fixtures pinned by exporter-rendered documents `e_ok`, `e_fm`, `e_notice`, `e_long`, `e_wrapsib`, `e_samename_html`, `e_samename_pdf`, `e_bodyblock` and the plain fixtures `f_fenceind`, `f_fmanywhere`. |
| G6V2-B-7 | Guide claims corrected in `docs/scripts/cm_exported_doc_visually_validated.md`. |
| own | The first version of the block rule accepted 12 of 182 cross pairs of the real documents (a body block reading `Fixed` or `Issues` equals the H1 of the documents with that name). Found by the cross-pair matrix; closed by requiring the matching block to be set in the largest type of the first 2 pages (mutant P6, probe `e_bodyblock`). |

Reviewer mutants: RB04, RB08 and RB10 are adopted and killed (RB04-pdf-blockprefix, RB08-fence-unindent, RB10-fm-anywhere). RB01 and RB02 (lead window 5 and 2) target a constant that no longer exists; P4 (a lead window of 2 blocks) takes their place. New mutants P2, P3, P5, P6. Obsolete and deleted: X07, X08, A1; N6 re-pointed.

Follow-ups, placeholder names, no ids minted (allocator not landed): B-4 inline Markdown in the H1 joins `CON-PENDING-G6-R1-7-LINK-IN-H1`; B-8 (follow-ups carry no real id, owner or deadline: R5-12); nits: a setext H1 over a multi-line paragraph, a BOM at the start of a source, CJK wrap joining, no runtime negative control of the PDF matcher (`CON-PENDING-G6-V2-PDF-MATCHER-NEEDLE`), `$root` unquoted in the `${md#$root/}` pattern.

## Round 4 (review G6V2-C, operator-authorised 2026-12-19)

| Id | Finding and fix |
| --- | --- |
| G6V2-C-1 | The PDF largest type was measured without block 1 and the HTML arm compared every `<h1>`, so a later H1 or a multi-H1 document passed as a twin. Now: largest type over all blocks, identity = first remaining largest-type block, HTML compares only the first non-title `<h1>` (`sed -n 1p`). The pandoctitle fixture that asserted a multi-H1 PASS is reverted; N2-first-h1 is replaced by N2-any-h1 and S1-sigpipe-q by S1-sigpipe-head. |
| G6V2-C-2 | Same-named documents with no H1 on pages 1-2 (h2 only, paragraph only, late H1) passed. The title block now counts in the measurement; fixtures e_h2only, e_paronly, e_lateh1 FAIL (from round 5 all three are indexed and run). The guide sentence and the line 74 claim are corrected. |
| G6V2-C-3 | Reviewer mutants RM01..RM12 adopted: RM01-RM03, RM05-RM07, RM09-RM12 killed by the replay test; RM04 is a documented equivalent in the mutation test; RM08 is obsolete (identity is the first largest-type block). The matrix now copies each PDF to its own stem so the stem rule is exercised; e_ok and e_fm run from index.tsv. Replay: 61 mutant files. |
| C-5 | Stale counts fixed (README, replay guide timing, manifest row). |

Follow-ups, placeholder names, no ids minted: C-4 `CON-PENDING-G6-R4-NEEDS-PER-FIXTURE` (partly fixed: e_* fixtures check their tools); C-6 stem local (fixed); C-7 `CON-PENDING-G6-R4-C7`; C-8 `CON-PENDING-G6-R4-C8`; C-9 `CON-PENDING-G6-R4-C9`.

## Round 5 (review G6V2-D, operator-authorised 2026-12-19, two fixes only)

| Id | Finding and fix |
| --- | --- |
| G6V2-D-1 | Four built fixtures (`e_laterh1_pdf`, `e_paronly`, `e_lateh1`, `pandoctitle`) had no `index.tsv` row and never ran; RV5, RV1 and RV2 survived. `pandoctitle` is removed (its mutant N2-first-h1 is gone). The replay test now FAILs for every built `mkfx_` fixture that no row names (the shared root `one` is the one documented exemption). RV1 (probe `e_cjkstem`, a CJK stem), RV2 (`e_multistem`, a two-word stem), RV5 (`e_laterh1_pdf`) are adopted from the review; D1-paronly-top, D1-lateh1-pages9 and D1-pdfsub-anywhere bind `e_paronly`, `e_lateh1` and `pdfsub`. The mutation test gains a three-block PDF cell (`mb_check`, `mkpdf3`) and the RV5 mutant, so the multi-block matcher is reachable there. |
| G6V2-D-2 | An `<h1>` inside an HTML comment became the HTML identity. `html_titles` now cuts `<!-- ... -->` first (an unterminated comment runs to the end). Fixtures `v_ok_comment_h1` (PASS) and `v_comment_other` (FAIL) with mutants D2-comment-strip and D2-comment-strip-other. |

Follow-ups stay placeholders: D-3..D-5 `CON-PENDING-G6-R5-D3`, `-D4`, `-D5`; D-6 the one-line guide text is fixed, the README nit stays `CON-PENDING-G6-R5-D6`.

## Round 6 (structural replacement, review G6V2-E)

Review G6V2-E returned NO-GO on `d5087203`: E-1 the hand-written comment stripping in `html_titles` is not browser parsing (the same class as the five instances closed before it), E-2 surviving reviewer mutants. By the operator rule that is an automatic structural replacement. The design note is `/mnt/DATA7TB/claude-tmp/plans/g6_html_parser_structural_design.md` (rev 2, after the Opus design review DN-1..DN-13, E-3, E-4). Backup ref `backup/g6-v2-r6-pre` (`d5087203`).

| Id | Fix and where |
| --- | --- |
| E-1 | The HTML identity is no longer read by awk. `scripts/gates/lib/html_first_h1.py` (run `python3 -I`) parses the file with tinyhtml5 (the WHATWG tokenizer and tree builder, scripting off) and prints the text of the first `h1` that is not inside `template` and has no `title` class token. The awk reader, the comment cut and `sed -n 1p` are deleted. The twin side is folded by `norm_text` only (no tag strip, no entity fold: the parser already did both); the source side keeps `norm`. |
| E-2 | The surviving mutants are killed by the new oracle: 99 rows (`cm_exported_doc_visually_validated_html_expect.tsv`, built by `lib/html_identity_fixtures.py`) that the oracle test runs through the real gate and compares verdict by verdict. Mutants of the old reader are deleted (X09, P3, S1, N1, N2, RM02, RM12, D2 x2); five new gate-glue mutants H1..H5 replace them. |
| E-3 | The reviewer-mutant test now checks both ways that every index probe has an `expect()` and a built fixture (the G6V2-D-1 class). |
| Arm state | The HTML arm state (ok / blind / absent) is decided once before the pair loop. A missing or unusable python, a missing tinyhtml5, no `timeout`, or a failed helper self-check makes the arm BLIND (exit 2), or FAIL when a defect is proven. `CMXDVV_HTML_PYTHON` unusable does not fall through to another interpreter. |

Kept / fixed / changed statements for the earlier non-blocking items: D-3, D-4, D-5, D-6 and C7, C8, C9 are unchanged by this round and stay follow-ups below; nothing in them was touched.

Measured (2026-12-20, host load about 25, one suite at a time under `nice -n 15 ionice -c3`):

| Suite | Result | Real time |
| --- | --- | --- |
| helper test (`..._html_helper_test.py`) | 37 checks, 0 failed, 19 of 19 mutants killed | 665 s |
| oracle test (`..._html_oracle_test.sh`) | rows 99, mismatches 0 (against the old gate d5087203 the same test is RED: 33 mismatches, 18 false PASS and 15 false FAIL) | 35 s |
| reviewer-mutant replay (`..._reviewer_mutants_test.sh`) | 172 passed, 0 failed, 0 skipped; matrix 14 self PASS, 0 of 182 cross accepted | 278 s |
| mutation test (`..._mutation_test.sh`) | 231 of 231 cases green, 0 skipped: 157 mutants killed, 3 confirmed equivalent | 2426 s |

Run 1 of the mutation test (2568 s) ended 226 passed, 5 failed, all five test-side: N2 (its expectation was the old "exit 0, one notice"; a missing `timeout` now makes the HTML arm BLIND, exit 2, one notice per arm) and four mutants whose replaced text no longer exists after the rewrite (PO5, PO8, LKX12 and HG1). They were restated against the new call site and the run was repeated (row above).

Chromium 159.0.8154.58 read the same 97 non-deep rows: 4 differ from the oracle, each explained (`n_ent_nbsp`: the JS probe's `\s` collapses NBSP; `n_select`: Blink keeps an `h1` inside `select`, tinyhtml5 drops it; `n_utf16le` and `n_meta1251`: the probe page decoded the bytes as UTF-8). A second independent walker (html5lib) disagreed on none of the rows. The conformance claim is dated: tinyhtml5 2.0.0 / 2.1.0. Record: `docs/findings/g6_html_oracle_chromium_159.tsv`.

Not done (owed, stated honestly):

- The tracked kill map keyed on gate, cell-list and mutant sha256 with a `--full` regeneration (design E-4) and the pinned equivalent-mutant proofs are not built; the 450 s target is dropped; the mutation test is not split into timed phases.
- The Markdown source side is still read by the gate's own sed/awk (`CON-PENDING-G6-SOURCE-H1-VIA-PANDOC`).
- Vendoring tinyhtml5 was decided against: the gate needs python3 and tinyhtml5 on the host and is BLIND without them.

Follow-ups stay placeholders: `CON-PENDING-G6-SOURCE-H1-VIA-PANDOC`, `CON-PENDING-G6-R6-E3`, `CON-PENDING-G6-R6-E4` (kill map), D-3..D-6 `CON-PENDING-G6-R5-D3`..`-D6`, C7..C9 `CON-PENDING-G6-R5-C7`..`-C9`.

## Round 7 (review G6V2-F of `cd192aa0`, NO-GO, fix round 2)

Review G6V2-F (`/mnt/DATA7TB/claude-tmp/reviews/g6_r6/report.md`) found the parser replacement itself fine and returned NO-GO on the glue around it. Merge of `main` (PR #76) into the branch: commit `94e2474b`, a merge, not a rebase. All 8 gate hunks, 5 mutation-test hunks and the README hunks were resolved to the branch's version; **main's PR #73 wiring in the gate is dropped**: the `setup_dependencies.sh` sourcing, the `DEPENDENCY-LIB` and `PDF-TOOL` blind exits (BLIND before FAIL) and the shared probe `sd_pdftotext_usable`; the branch keeps its own control probe `pdf_state` and the FAIL-over-BLIND precedence with a DISCLOSURE (this closes R3-C), and main's mutation-test mutants M3 and M4 and its G5c case (library missing) went with it. Follow-up: `CON-PENDING-G6-SHARED-PDF-PROBE` (decide whether the gate should share the library's probe).

| Id | Fix and where |
| --- | --- |
| F1 | `CMXDVV_HTML_PYTHON` is routed through `scripts/lib/gate_env_override.sh` (seam row `cm_exported_doc_visually_validated.sh CMXDVV_HTML_PYTHON`): honoured only under `HELIX_TEST_MODE=1` with a path under the temp root, otherwise ignored with a note; an honoured override is named on the evidence line and at the end of the verdict line. RED: the reviewer's R06b shim against the pre-fix gate gave `PASS` rc 0 on a twin whose H1 differs; the fixed gate gives FAIL. `html_state` and `needle_dir` are initialised before first use. The census gate lists the three limit variables (`strictness-only`) and the two test-side reads (`data-config`, `strictness-only`) in `config/gate_env_allowlist.tsv`. |
| F2 | The oracle test reads UNMEASURED as a mismatch (see the identity guide). |
| F3 | Nine new replay rows (R01..R05, F1, F10, D7 import, D7 minor), the helper test pins the default byte cap and adds mutant M20. |
| F5 | The unmeasured reason counts the twins, names the first, and carries the helper's stderr text. |
| F6, F7 | `n_select` `vis` is `alpha report`; the builder header lists the rows that were not written before a parser ran. |
| F9 | Guide and gate header: `readlink -f`, the 3 GiB default recorded as a margin with the measurement, the no-`timeout` BLIND text. |
| F10 | The gate also requires the helper's `selfcheck ok …` stdout line. |
| F12 | Not done: the evidence line still reports the helper's `source=` as the helper states it. |

Follow-ups stay placeholders; none new except `CON-PENDING-G6-SHARED-PDF-PROBE`.
