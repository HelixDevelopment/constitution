# Evidence: third-party upstream fork register (CON-2012, rounds 1 to 5 and the structural replacement)

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T16:00:00Z |
| Status | active |

## Table of contents

- [What this directory holds](#what-this-directory-holds)
- [Item numbers](#item-numbers)
- [How each file was made](#how-each-file-was-made)
- [Files](#files)
- [Integrity](#integrity)
- [Limits](#limits)

## What this directory holds

The captured outputs behind every claim of the candidate register
[`docs/third_party/upstream_fork_register.md`](../../third_party/upstream_fork_register.md) (rows TP-01 to
TP-09, items CON-2002 to CON-2010), the round-1 RED of the reviewer's fabricated-row check, the round-2
runs, and the round-3 RED, GREEN and mutation runs of `scripts/upstream_forks/check_upstream_fork_register.py`
and its tests, the round-4 runs in `runs_round4/`, the round-5 runs in `runs_round5/`, and the runs of the structural
replacement (allow-list checker and renderer) in `runs_structural/`, and its round-6 fix (review round 5 of the structural replacement, findings R5-1 to R5-10) in `runs_structural2/`, and its round-7 fix (review round 6 of the structural replacement, findings R6-1 to R6-9) in `runs_structural3/`. Every upstream read was read-only (`gh api`, `git ls-remote`, `npm view`); no fork, issue,
pull request or comment was created on any platform. The account that ran `gh` appears only as `<viewer>`.

## Item numbers

Round 3 re-minted the items of this work from CON-679..CON-694 to CON-2002..CON-2017 (floor CON-2001; the
mapping table and the reason are in section 8 of the register). Files written before the re-mint
(`commands.txt`, `runs/`, and the round-1 captures) keep the old numbers; they are history and are not
edited. Read them with the register's table.

## How each file was made

[`commands.txt`](commands.txt) holds, for each round-1 file, the shell command that last wrote it,
recovered from the producing session's transcript and redacted (viewer login, home directory, worktree and
scratch paths). The scripts under [`tools/`](tools/) are the probes those commands ran. Each file in
`runs_round3/` starts with the command that wrote it, except the copies noted in the table.

## Files

| File | What it shows |
| --- | --- |
| `started_at.txt` | start time of the round-1 investigation |
| `checker_red_old_register_reviewer_check.txt` | RED: the reviewer's check run on the round-1 register (VERDICT FAIL, 6 unresolved tokens) |
| `checker_test_mutations.txt` | round-3 paired mutation run of `tools/checker_mutations.py`: all 33 checker mutants caught by the test, unmutated test 52/52 |
| `cloudflare_docs_probe.txt`, `cloudflare_docs_probe_rerun.txt` | HTTP status of the Cloudflare docs MCP endpoints (TP-06) |
| `opencode_cloudflare_docs_entry.txt`, `opencode_mcp_list.txt`, `opencode_upstream.txt` | opencode configuration entry (keys only), MCP list from an empty directory, installed and latest release (TP-06) |
| `codegraph_patch_probe_1.6.4.txt`, `codegraph_patch_probe_1.6.7.txt`, `codegraph_anchor_counts.txt` | per-patch applicability of the runner patches on CodeGraph 1.6.4 and 1.6.7 (TP-05) |
| `codegraph_prior_report_search.txt` | upstream issue search for prior reports of the TP-05 defects |
| `fork_codegraph.json`, `fork_codegraph_branches.txt`, `fork_codegraph_compare.txt` | the existing fork of the CodeGraph repository under the account `gh` is logged in as (`<viewer>`): metadata, branches, distance from upstream |
| `issue_1567.json`, `issue_1567_comments.json`, `pr_1568.json` | upstream issue 1567 and pull request 1568 (TP-05) |
| `upstream_codegraph_releases.json`, `upstream_codegraph_repo.json` | upstream CodeGraph releases and repository metadata |
| `lumen_stdio_eof_repro.txt`, `lumen_stdio_eof_repro_rerun.txt` | live reproduction of the Lumen stdio EOF exit (TP-03) |
| `ory_lumen_upstream.txt`, `ory_lumen_source_lines.txt` | upstream ory/lumen state (19 open pull requests) and the source lines cited for TP-03 |
| `pi_multi_account_upstream.txt`, `upstream_dup_search_and_contributing.txt` | upstream pi-multi-account source lines, duplicate search and CONTRIBUTING lines (TP-01, TP-02) |
| `pi_default_model.txt` | Pi default model check with controls (TP-08, refuted) |
| `kimi_code_upstream.txt` | Kimi CLI and Kimi Code repository state (TP-09) |
| `npm_package_meta.txt` | npm version, licence and repository of four packages (TP-04, TP-07) |
| `upstream_licences.tsv` | licences read from each upstream's LICENSE file |
| `commands.txt` | the producing command of each round-1 file (see above) |
| `runs/` | round-2 outputs (old item numbers), with their own `SHA256SUMS`; see `runs/anchors_used.txt` |
| `runs_round3/red_new_test_round2_checker.txt` | RED: the round-3 test (52 cases) run against the round-2 checker (commit 23bd2059): 22 cases fail. Two scratch paths the round-2 checker printed are redacted to `<scratch>` (printing them was one of the defects fixed) |
| `runs_round3/green_test.txt` | GREEN: the same test against the round-3 checker, 52 passed |
| `runs_round3/reviewer_data_mutants.txt` | the round-2 reviewer's data mutants D1-D12, run on a git copy of the real register with the round-3 checker: all caught. A copy of a scratch run; the copy's checker, register, manifest, TSV and database have the same sha256 as this commit's |
| `runs_round3/checker_real_register_main_anchor.txt` | the checker on the real register with this repository's `Constitution.md`: BLIND only because section 11.4.305 is not on `main`; every other check passed |
| `runs_round3/checker_real_register_vehicle_anchor.txt`, `runs_round3/anchors_used.txt` | the same with the anchor vehicle's text: PASS-OFFLINE; the note names the anchor's commit and sha256 (a copy of a scratch run, re-run with identical output) |
| `runs_round3/mutations_attempt1.txt`, `runs_round3/mutations_attempt2.txt` | the two earlier round-3 mutation runs: 10 survivors (the test matched needles on `ok` lines, which print the same text), then 1 survivor (no case for a TSV item bound to no register row, case C4b added). Kept as history |
| `runs_round3/real_register_test.txt` | `scripts/upstream_forks/tests/test_real_upstream_fork_register.sh` (a full-suite manifest row) |
| `runs_round3/remint_plan.json`, `remint_map.tsv`, `remint_steps.jsonl`, `remint_apply.log`, `remint_verify.log` | the re-mint: plan, old-to-new map, engine calls, apply and verify logs (copies of the scratch files) |
| `runs_round3/gate_verify_manifest.txt`, `gate_readme_doc_entrypoint.txt`, `gate_script_docs_ratchet.txt` | three repository gates; see Limits |
| `runs_round5/red_hermetic_test_vs_round4_checker.txt` | RED: the round-5 test (147 cases) against the round-4 checker (commit 043bacd7): 39 cases fail |
| `runs_round5/red_reviewer_code_mutants_vs_round4_checker.txt` | for each round-4 reviewer code mutant CM1-CM15, the round-5 case that kills it on the round-4 checker |
| `runs_round5/green_hermetic_test.txt` | GREEN: the round-5 test against the round-5 checker, 147 passed |
| `runs_round5/red_round4_reproduced.txt` | the round-4 RED reproduced: the round-4 test (commit 043bacd7) against the round-3 checker (commit 63ee41f7), 62 passed and 31 failed |
| `runs_round5/checker_mutations.txt` | the checker mutation run of the round-5 `tools/checker_mutations.py` on the round-5 checker; the output of its first attempt (test with 140 cases, 4 survivors, adopted as 7 cases before the final run) was not kept |
| `runs_round5/row_mutations.txt`, `runs_round5/row_mutations_vs_round4_judged_test.txt` | the row mutants (RM and the reviewer's RN1-RN7) against the round-5 and round-4 judged tests |
| `runs_round5/register_data_mutations.txt`, `runs_round5/register_data_mutations_vs_round4_checker.txt` | the reviewer's register data mutants P1-P14 and A1-A6 on a git copy, with the round-5 and round-4 checkers |
| `runs_round5/green_row_judged.txt`, `runs_round5/real_register_row.txt` | the row's judged test and the real register row (SKIP 77 while section 11.4.305 is not on `main`) |
| `runs_round5/checker_real_register_main_anchor.txt`, `runs_round5/checker_real_register_vehicle_anchor.txt` | the checker on the real register, offline: BLIND with this repository's `Constitution.md`, PASS-OFFLINE with the anchor vehicle's |
| `runs_round5/gate_verify_manifest.txt`, `gate_readme_doc_entrypoint.txt`, `gate_script_docs_ratchet.txt` | the same three repository gates as round 4, with the same results; see Limits |
| `runs_structural/` | the structural replacement: renderer RED and GREEN (`t1t2_*`), the migration RED (`t15_migration_red.txt`), the suite's RED against the round-5 checker (`suite_red_vs_4b9cd97f.txt`) and against the first structural commit (`suite_red_vs_dc4904f5.txt`), the GREEN suite and judged-row runs, the reviewer's N1-N14 data mutants and P1-P14 closure mutants against the structural checker, and the paired mutation runs of the rewritten `tools/checker_mutations.py`: `checker_mutations_attempt1.txt` (suite of 99 results, 36 of 47 caught; the 11 survivors were closed by 20 new results (9 end-to-end cases and 11 unit cases), and one survivor, a case-insensitive TP pattern, was an equivalent mutant and was replaced by a non-equivalent one) and `checker_mutations.txt` (suite of 119 results, 47 of 47 caught, unmutated control 119/0); its own `SHA256SUMS` |
| `runs_structural/r2_*.txt` | review round 2 of the structural replacement: RED of the new tests against tip `70047fb3` (`r2_red_*`), GREEN (`r2_green_*`), the reviewer code, data and P-port harnesses re-run (`r2_reviewer_*`), the three repository gates (`r2_gate_*`) and the real register check (`r2_real_checker_offline.txt`) |
| `runs_structural/r3_*.txt` | review round 3 of the structural replacement (fix of review round 2, findings R2-1 to R2-11): RED of the round-3 checker suite against tip `25b9f59c` (`r3_red_checker_vs_25b9f59c.txt`), GREEN checker suite (`r3_green_checker_1..3.txt`) and renderer test (`r3_green_renderer_1..3.txt`) three times each, the judged-row test RED before its fixture fix (`r3_judged_row_red_before_fix.txt`) and GREEN three times (`r3_judged_row_1..3.txt`), the paired mutation run of `tools/checker_mutations.py` (`r3_checker_mutations.txt`; its first attempt, with one survivor, is `r3_checker_mutations_attempt1.txt`, and the RED and GREEN of the suite before the case T5i gained its needle are `r3_red_checker_vs_25b9f59c_pre_t5i.txt` and `r3_green_checker_pre_t5i.txt`), the row mutation run (`r3_row_mutations.txt`), the reviewer's round-2 harnesses re-run unchanged (`r3_reviewer_code_mutants.txt`, `r3_reviewer_attack.txt`), the reviewer's 19-input correct corpus before and after (`r3_falserefuse_before_25b9f59c.txt`, `r3_falserefuse_after.txt`), the three repository gates (`r3_gate_*`) and the real register check (`r3_real_checker_offline.txt`, `r3_real_checker_anchor_vehicles.txt`) |
| `runs_structural/r5_*.txt` | review round 5 of the structural replacement (fix of review round 4, findings F1 to F8): RED of the round-4 reviewer's ten surviving mutants against the base checker and suite (`r5_red_reviewer_r4_survivors.txt`; an earlier attempt with a stale SHA256SUMS is kept as `r5_red_attempt1_invalid_stale_sums.txt` and is not evidence), the first whole-suite run on the round-5 code with 4 failures (`r5_suite_checker_attempt1.txt`), the checker suite, renderer test and judged-row test three times each (`r5_suite_checker_run1..3.txt`, `r5_suite_renderer_run1..3.txt`, `r5_real_row_judged_run1..3.txt`), the paired mutation run (`r5_checker_mutations.txt`) and the real register check against the default anchor and two anchor copies (`r5_real_checker_anchors.txt`) |
| `runs_structural2/s2_*.txt` | round 6 of the structural replacement (fix of review round 5, findings R5-1 to R5-10): RED of the round-6 suite against the checker of tip `8e09c468` (`s2_red_suite_vs_8e09c468_kQ.txt`, the new Q group only; `s2_red_suite_vs_8e09c468_whole.txt`, the whole suite), the checker suite, renderer test and judged-row test three times each (`s2_suite_checker_run1..3.txt`, `s2_suite_renderer_run1..3.txt`, `s2_real_row_judged_run1..3.txt`), the paired mutation run (`s2_checker_mutations.txt`) and the real register check against the default anchor and the anchor copies of `4a941797`, `45550003` and `1674ec54` (`s2_real_checker_*.txt`); each file carries labelled UTC start and end lines, the exact command and the checker and suite sha256; its own `SHA256SUMS` |
| `runs_structural3/r7_*.txt` | round 7 of the structural replacement (fix of review round 6, findings R6-1 to R6-9): RED of the round-7 cases (`-k R7`) against the checker of tip `e4789b95` (`r7_red_suite_vs_f7edcf6b_kR7.txt`), RED of the golden-FALSE cases R7g25 and R7g26 against an intermediate round-7 checker (`r7_red_g25_g26_g10_vs_intermediate.txt`), RED and GREEN of the lower-case look-alike rule (`r7_red_lower_lookalike_vs_pre_fix.txt`, `r7_green_lower_lookalike.txt`; these two were made with a copy of the suite that prints only FAIL lines), the checker suite twice (`r7_suite_checker_run1.txt`, `r7_suite_checker_run2.txt`), the renderer test and the judged-row test twice each (`r7_suite_renderer_run1..2.txt`, `r7_real_row_judged_run1..2.txt`), the paired mutation run (`r7_checker_mutations.txt`), the real register check against the default anchor and the anchor copies of `4a941797`, `45550003` and `1674ec54` (`r7_real_checker_*.txt`), and one checker-suite attempt that failed only on the load-sensitive case T10c (`r7_suite_checker_attempt_load_T10c.txt`, not evidence); each run file carries labelled UTC start and end lines, the masked command and the checker and suite sha256; its own `SHA256SUMS` |
| database backups | before the review-finding F7 correction (round 5): `<tmp>/tpreg_r5/wi_backup_pre_f7.db`, sha256 `4ef3f46b167f92f6a3bbb01f3fea27b258cde4254aff146a1c2aeabbb04ae643`; before the round-6 CON-2012 landing-constraint note (R5-6): `<tmp>/tpreg_structural2/wi_backup_pre_con2012_note.db`, sha256 `6db5dfdc9293cb00b1cebcc21cf6aca0fff2c7d6c637a2079822c02dace14a14` (equal to the database before that edit); before the round-2 CON-2012 positive-control note (R6-7): `<tmp>/tpreg_structural3/wi_backup_pre_con2012_note2.db`, sha256 `3acf033a949ea9f6f8f3acd1d0284f56378158b8f979595be5953808aed9744e`. `<tmp>` is the host's scratch directory (its absolute path is not recorded here); all three are outside the repository, so their presence is not guaranteed after this host is cleaned |
| `runs_round3/gate_account_name_free.txt`, `runs_round3/binary_account_scan.txt` | CM-PR-DELIVERY-ACCOUNT-NAME-FREE on this change: BLIND only on `README.pdf` (it holds NUL bytes); the raw scan of the binary exports finds 0 hits in `README.pdf` and the known CON-574 hit in `docs/Issues.pdf` and `docs/Issues.docx` (base content, CON-2016). That scan covers the `config/delivery.conf` accounts only: the `gh` viewer login needs the network or `~/.config`, both out of bounds for round 3 |

## Integrity

- [`SHA256SUMS`](SHA256SUMS) lists the sha256 of every file of this directory and of `tools/`, except
  `SHA256SUMS` itself, `runs/`, `runs_round3/`, `runs_round4/`, `runs_round5/`, `runs_structural/`, `runs_structural2/` and
  `runs_structural3/`, which have their own `SHA256SUMS`.
  Verify with `sha256sum -c SHA256SUMS` from each directory.
- [`docs/third_party/upstream_fork_register.sha256`](../../third_party/upstream_fork_register.sha256) is the
  citation manifest: one sha256 per file or line range the register cites (Evidence items, glob members,
  licence sources, paths cited in prose, and TSV evidence paths). The checker recomputes every one,
  refuses a cited file without an entry and an entry nothing cites. Every tracked `SHA256SUMS` in an
  ancestor directory of a cited file is verified by running `sha256sum --check --strict --quiet` in its
  directory (exit 0 required); each of its lines must have the form `<sha256> <space or *><name>`, and
  each name is mapped to a file by `realpath` (as the operating system opens it), never by rewriting the
  name; an escaped or absolute name, or one that resolves outside its directory, is refused. A cited file
  that has a `SHA256SUMS` above it must be listed by at least one of them. The hermetic test (case T11d)
  runs the same `SHA256SUMS` shapes through both the GNU and the uutils `sha256sum`, each identified by
  behaviour (its message for an unknown option, never its name), and requires one result from both.
- What this proves, and what it does not: a cited file covered by a `SHA256SUMS` cannot be changed by
  regenerating the manifest alone, because the checker never rewrites a `SHA256SUMS`. A cited file outside
  every `SHA256SUMS` (for example under `docs/findings/` or `docs/jev/`) can be changed together with its
  manifest line and still pass; for those files the manifest diff in review is the only guard. The
  PASS-OFFLINE verdict line states this.

## Limits

- The probes show what the upstream repositories and the installed tools answered at the recorded times;
  a later read can differ.
- `commands.txt` is a recovery from the transcript, not a replay; where a file was written more than once
  the last write is the one kept.
- Evidence class: the TP-03 reproduction is a live run on this host; every other file is a read of an
  upstream or a local configuration, not a test of a fix. The checker and mutation runs are gate-logic
  evidence (section 11.4.289): they prove the checker's own decisions, not the upstream facts.
- The citation manifest proves a cited file has not changed since the manifest was written; it does not
  prove the file's content is true.
- `runs/binary_account_scan.txt` is an independent raw scan of the pdf and docx exports, which
  CM-PR-DELIVERY-ACCOUNT-NAME-FREE cannot read. Its one hit in `docs/Issues.pdf` and `docs/Issues.docx`
  is the text of item CON-574, present at the base commit bdc162a4 too; it is tracked as CON-2016 and is
  not edited here.
- The three repository gates end in failures that exist without this change (measured on the round-2
  fix of the structural replacement, outputs in `runs_structural/`): `bash scripts/run_full_suite.sh
  --verify-manifest` reports 4 census files without manifest rows, the same 4 as the base (CON-2013); the
  3 test files this change adds have their own rows (`test_render_register.py` is an entry, so the
  renderer suite runs in the full suite; `checker_test_entry.py` moved to `tests/fixtures/`). `bash
  scripts/gates/cm_readme_doc_entrypoint_complete.sh` reports 51 unreachable documents against a
  baseline of 18 (CON-2017), none added or changed here. `bash scripts/gates/cm_script_docs_ratchet.sh`
  reports a debt of 158 against 19 (CON-2014); the three scripts of this change each have a guide and an
  in-source block, so none of the 158 is theirs.
- The tracker pdf exports (`docs/Issues.pdf`, `docs/Fixed.pdf` and their summaries) and the html and docx
  siblings are kept at the base commit's content: the pdf generator truncates text after a `$` (CON-2018),
  so a re-export would ship truncated files. They lag the md files until that is fixed. Round 6 again
  regenerated only `docs/Issues.md` (the two lines of the CON-2012 note); the stale `.html`, `.pdf` and
  `.docx` siblings are tracked by CON-2016, CON-2018 and CON-2019 (review finding R5-10), and the
  regenerated md's revision header is not bumped (CON-2019).
- Review round 2 of the structural replacement (gate-logic evidence, section 11.4.289(C)(2)): the new tests
  fail against tip `70047fb3` (checker suite 141 passed, 50 failed; renderer test 57 passed, 5 failed) and
  pass on the fix (191/0 and 62/0). The reviewer's round-1 harnesses, re-run unchanged on the fix: code
  mutants MC1-MC6 and MR1-MR6 12 of 12 caught; data mutants 23 of 23 caught with the unmutated control
  passing; P10p and P11r caught (the harness exits before P12p, which case TS10 covers). In the `r2_*`
  files the host scratch and checkout prefixes were replaced by `<tmp>` and `<vehicle>` after capture.
- Round-5 results (all gate-logic evidence, section 11.4.289(C)(2); the online cases of the hermetic test use a `git` double and prove the checker's decisions, never any network behaviour): the round-5 test has 147 cases (round 4: 93), 108 pass against the round-4 checker and 147 against the round-5 checker; the checker mutation run catches 117 of 117 mutants (the 15 reviewer mutants CM1-CM15 among them) with the unmutated control at 147/0; the judged-row test has 17 cases (round 4: 8) and `tools/row_mutations.py` catches 19 of 19 row mutants (10 of them survive the round-4 judged test, `runs_round5/row_mutations_vs_round4_judged_test.txt`); `tools/register_data_mutations.py` catches 21 of 21 fabricated-data mutants on the real register (P1-P14 and A1-A6), of which 17 pass the round-4 checker (an earlier version of this line said 22 and 18: the count included the file's RESULT line). In `runs_round5/red_reviewer_code_mutants_vs_round4_checker.txt` the mutant CM3 reads SURVIVED only because its case (`CM3 golden-FALSE ...`) already fails on the round-4 checker, so the tool's baseline-difference method cannot attribute it; the case fails there as the first line of the RED and passes on the round-5 checker, and the mutant itself is caught in `checker_mutations.txt` (`CM3_sums_line_by_basename`). The round-5 online cases and the round-4 RED reproduced (62 passed, 31 failed, `runs_round5/red_round4_reproduced.txt`) replace the round-4 recorded RED of 62/27, which was taken against an earlier revision of the test (reviewer finding H).
- Round-2 evidence times and masking (review finding R2-10): `r2_gate_verify_manifest.txt`, `r2_reviewer_code_mutants.txt`, `r2_reviewer_data_mutants.txt` and `r2_reviewer_pport.txt` carry no UTC time; the commit that added them, `25b9f59c` (committer time 2026-12-08T20:20:28Z), is their upper bound. The command that masked the `r2_*` files was not recorded. Every `r3_*` file records, for each run it holds, the UTC start time, host, working directory, environment and command before the output and the exit status and UTC end time after it (`r3_real_checker_anchor_vehicles.txt` holds two runs after three note lines naming the two anchors), and was masked after capture by this command, run with the six variables set to the host's scratch directory, the reviewer's copy of tip `25b9f59c`, the reviewer's harness directory, this checkout, the home directory and the account name (their values are not recorded):

  ```bash
  sed -e "s#${SCRATCH:?}#<tmp>#g" -e "s#${REVIEWER_TIP:?}#<reviewer-tip-copy>#g" \
      -e "s#${HARNESS:?}#<reviewer-harness>#g" -e "s#${CHECKOUT:?}#<vehicle>#g" \
      -e "s#${HOME:?}#<HOME>#g" -e "s#${USER:?}#<acct>#g" RAW > MASKED
  ```

- Round-3 results (gate-logic evidence, section 11.4.289(C)(2)): every `r3_*` run used the checker with sha256 `9b26da53429b82031f01457b9245e1d2eed4e4ed091c52d3c14620501b418ce5`, the same as this commit's. RED: the round-3 checker suite (295 cases) against the checker of tip `25b9f59c` gives 187 passed and 108 failed; that count overstates the discrimination, because the golden copy itself fails on the tip checker (it has no rule for the new `docs/third_party/tp_mentions.tsv`, reported as a missing manifest entry), so a refusal case without a needle passes there for the wrong reason; the discriminating evidence is the mutation runs. Mutation run of `tools/checker_mutations.py`: caught 87 of 87 applied mutants (47 earlier author mutants, 22 new round-3 author mutants, the reviewer's MD1-MD18 verbatim, and 7 ports); the 7 reviewer mutants whose text no longer exists (MD3, MD4, MD6, MD7, MD9, MD10, MD11) are reported needle-absent and each is ported to the code that replaced it; the unmutated suite (295 passed) and renderer test (62 passed) pass. Each mutant is judged by the targeted cases its hint names (`-k`), not by the whole suite. The first attempt (`r3_checker_mutations_attempt1.txt`) caught 86 of 87: the case T5i had no needle and the prose word grammar also refuses the stray backtick, so the mutant `unmatched_backtick_ok` survived; T5i now requires the unmatched-run report. The reviewer's round-2 code mutants re-run unchanged (`r3_reviewer_code_mutants.txt`): the 11 that apply are caught and the other 7 find no text to mutate (ported above). The reviewer's attack set: 50 caught; the 3 survivors besides the control are the named limits L1 (Z57), L2 (Z45b) and L3 (Z4b). The reviewer's 19-input correct corpus: refused 15 of 19 at `25b9f59c`, 2 of 19 now (F15 and F16, named limits L5 and L5b, refused by design). Row mutations: every mutant caught, control 20 passed. The judged-row test failed 3 of 20 clean cases before its fixture constitution gained the headings of the other sections the register names (`r3_judged_row_red_before_fix.txt`); the GREEN counts are in each GREEN file's SUMMARY line. The GREEN runs, the gates and the real register check ran on the tree of this commit before their own output files and their lines in `runs_structural/SHA256SUMS` were added.
- Round-6 results (gate-logic evidence, section 11.4.289(C)(2); fix of review round 5 of the structural replacement): every `s2_*` GREEN run used the checker with sha256 `f7edcf6baeaef47556518419f13d381f3e1c152afce6732ea229ed3b6f11ce3e` and the suite with sha256 `fc7824b639c14b1fa9f87fd7a576b3656ea0c852d8b82b2580e7837ad61b4974`. RED: the round-6 suite against the checker of tip `8e09c468` gives 369 passed and 24 failed (whole suite) and 18 passed and 23 failed (the Q group); the Q witnesses of the round-5 reviewer's code mutants already pass on the base checker, so they are kills for the mutants, not RED cases, and the discriminating evidence is the mutation run. GREEN: the checker suite gives 393 passed, 0 failed, the renderer test 62 passed, 0 failed, 0 skipped, and the judged-row test 20 passed, 0 failed, each three times (the three checker runs are identical once their timing and header lines are removed). The paired mutation run (`s2_checker_mutations.txt`) catches 189 of 189 applied mutants, among them the round-5 reviewer's CM1-CM12, CM15 and CM16 verbatim and the 8 author round-6 mutants; 11 reviewer mutants whose text no longer exists are NEEDLE-ABSENT and each has a caught port (the repeated-mark port RM5p is caught by Q20); one author mutant, `spans_are_literals`, was STALE because round 6 changed the line it targets; it was re-pointed at the new line and caught in a separate targeted run (`s2_checker_mutations_spans_are_literals_repointed.txt`, unmutated controls 393/0 and 62/0). The full mutation run was not repeated after that re-pointing. The real register check: the default anchor is BLIND (section 11.4.305 is not in `Constitution.md`); the anchor copies of `45550003` and `1674ec54` are PASS-OFFLINE; the anchor copy of `4a941797` FAILs only on the 'fix commits' mapping (the landing constraint recorded in CON-2012, R5-6). A first batch of these runs is not evidence and is not kept: the pack's own SHA256SUMS was stale after this round's edits to this README and `tools/checker_mutations.py`, so every golden copy failed. The runs ran on the tree of this commit before this paragraph, their own output files and the SHA256SUMS lines of this README and `runs_structural2/` were written.
- Round-7 results (gate-logic evidence, section 11.4.289(C)(2); fix of review round 6 of the structural replacement, findings R6-1 to R6-9): every `r7_*` GREEN run used the checker with sha256 `1a83588f13ac63b506b8230c0575502da4da9e52f62349dd72d09727a1d98cae` and the suite with sha256 `d85ae72c091fe983c117ddf02fbc1447074ab44fa5cbc13cfce0c6452f1fefa3`, inside bwrap with the network unshared, the environment cleared, a read-only root and `docs/` as a throw-away overlay (the database is in WAL mode, so a read-only `docs/` makes it unreadable; the overlay leaves the tree unchanged). Structural changes: any word that introduces an anchor-shaped number (section, sections, sec., the bare number) starts a section claim whose clause runs are read whole, lists joined by ',', '-', 'and' or 'or' included, and a tail that cannot be read fails; whatever follows an id up to the next blank is either a declared trailer (a possessive, closing punctuation) or the id fails; a code-span token that starts with a tracked file name fails unless it is a path; a lower-case look-alike fails only when its separator holds no blank (in a code span only '-' and '_'), which ends the R6-6 false refusals (`con: 2`, `con, 2`, `con.2`, `tp[0]`, `con = 2`, `tp(1)` in code). One older case is reversed on purpose: A21 (`con.424242` in a code span fails) contradicts the reviewer's FR8 (`con.2` in a code span is code) and is now the golden-FALSE case R7g27; prose `con.424242` (A20) still fails. RED: the round-7 cases against the checker of tip `e4789b95` give 37 passed and 92 failed; R7g25 and R7g26 fail on an intermediate round-7 checker; A20, R7x1 and R7x2 fail on the checker before the lower-case rule. GREEN: the checker suite gives 722 passed, 0 failed (run 1) and 722 passed, 0 failed (run 2; the two runs are identical once their timing and tree lines are removed), the renderer test 62 passed, 0 failed, 0 skipped, and the judged-row test 20 passed, 0 failed, each twice. The paired mutation run catches 213 of 213 applied mutants (unmutated controls 722/0 and 62/0), among them the round-6 reviewer's M8 and M9 verbatim and the 12 author round-7 mutants; 25 reviewer mutants whose text no longer exists are NEEDLE-ABSENT and each has a caught port (M1, M2, M3, M4, M5, M6, M7, M10 and M11 among them); stale 0. The real register check: the default anchor is BLIND (section 11.4.305 is not in `Constitution.md`); the anchor copies of `45550003` and `1674ec54` are PASS-OFFLINE with the line `ok TSV column fix_commits maps to clause (F) phrase 'fix commits'`; the anchor copy of `4a941797` FAILs only on that mapping (R6-7 positive control, recorded in CON-2012). `docs/Issues.md`, `docs/Issues_Summary.md` and `docs/Fixed_Summary.md` were regenerated from the database by `workable-items export` (R6-8); the export drops the hand-added revision lines of the two summaries. Limits that stay: a line number written in words, a prefix spelled with hyphens between its letters, and a list continued across a line break after its connector are not read as citations; T10c (a 1-second probe timeout) can fail under host load, as the kept attempt shows. The runs ran on the tree of this commit before this paragraph, their own output files and the SHA256SUMS lines of this README and `runs_structural3/` were written, except checker-suite run 2, which ran after them and before its result, its output file and the SHA256SUMS lines that cover them were written.
- Round-5 results (gate-logic evidence, section 11.4.289(C)(2)): every `r5_suite_*`, `r5_real_row_judged_*` and `r5_real_checker_anchors.txt` run used the checker with sha256 `9fdc8becf9af330a06ec7a7ec3f0e1d56fa21cd3de6d3449338103c90a1b5154`, the same as this commit's. RED: the round-4 reviewer's mutants RM2-RM5, RM7, RM9, RM10, RM12-RM14 all survive the base checker and suite (295 passed each). GREEN: the checker suite gives 352 passed, 0 failed, the renderer test 62 passed and the judged-row test 20 passed, each three times with byte-identical output. The paired mutation run catches 165 of 165 applied mutants (author, round-2 reviewer, ports, round-3 author, the round-4 reviewer's ten verbatim, 13 round-5 author mutants and 55 generated mutants, one per entry of each closed list the tokenizer and the prose grammar are built from); 11 reviewer mutants whose text no longer exists are NEEDLE-ABSENT and each has a caught port; the unmutated controls pass. The real register check: the default anchor is BLIND (section 11.4.305 is not in `Constitution.md`), the anchor copy from `45550003` is PASS-OFFLINE, and the anchor copy from `4a941797` is FAIL, because that anchor's clause (F) has no phrase 'fix commits' for the new TSV column `fix_commits` (fail-closed by design; see the open items of the round-5 report). The GREEN runs and the real check ran on the tree of this commit before their own output files and their lines in `runs_structural/SHA256SUMS` were added.
