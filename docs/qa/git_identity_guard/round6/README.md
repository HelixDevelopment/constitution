# Git identity guard, round 6 — structural fix report

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-11-13 |
| Last modified | 2026-11-13T14:03:58Z |
| Status | PROVISIONAL (awaiting the independent round-6 review) |
| Status summary | Round 6 of the git identity guard vehicle (`Roadmap-Item: CON-PENDING-IDGUARD`), made by a fresh structural fixer after the round-5 NO-GO review. The commit-capability model is generated from real git, programs git runs are analysed, the python3-missing fallback decodes JSON escapes, and a class inventory found and closed class P (programs named by options and config keys, and git's `ext::` transport). |
| Issues | the items under "UNCONFIRMED" and "Out of scope" below |
| Fixed | F1 to F13 of the round-5 review (section 3) |

## Table of contents

- [1. Basis for a sixth round](#1-basis-for-a-sixth-round)
- [2. What changed structurally](#2-what-changed-structurally)
- [3. Round-5 findings](#3-round-5-findings)
- [4. Class inventory](#4-class-inventory)
- [5. RED before GREEN](#5-red-before-green)
- [6. Measured results](#6-measured-results)
- [7. Out of scope (documented limits)](#7-out-of-scope-documented-limits)
- [8. UNCONFIRMED](#8-unconfirmed)
- [9. Evidence files](#9-evidence-files)

## 1. Basis for a sixth round

The round budget of §11.4.276 is `R_max` = 5. Round 5 ended NO-GO. A standing operator decision (2026-11-11) says review rounds past `R_max` continue until GO, each with a fresh structural fixer and a fresh reviewer. That decision is the §11.4.276(E)(3) recorded operator decision at the ceiling, so this round runs under it. This round was made by a fresh fixer instance, which re-derived the ground truth from real git (clause (B)), enumerated the classes over the whole scope (clause (C)), and replaced the hand-coded model instead of layering onto it (clause (E)).

## 2. What changed structurally

1. **Generated commit-capability table, fail closed.** Which git commands write commit or tag objects, and which identity roles those objects take from the environment, is no longer coded by hand. `scripts/hooks/git_capability_table.py` runs 273 cases with real git 2.53.0 in sandbox repositories and writes the table embedded in the guard (`GIT_CAPS`, 111 subcommands). A subcommand or mode without a row is commit-class for both roles, or refused when the subcommand has a `refuse` row. At run time the guard compares the hook's `git version` with the version both tables were generated from; on a mismatch it warns once on stderr and checks every non-refusing mode of every subcommand that can write a commit for both roles.
2. **Programs git runs are analysed.** Editor, pager, filter, helper and driver values from the command's environment assignments, from `-c`, from the hook's environment and from the config files (when the command commits); the commands of `rebase --exec`, `bisect run` and `submodule foreach`; and (class P, section 4) the options and config keys that name a program, and git's `ext::` transport. A program whose text runs a commit-class git command is refused; a program value from an expansion is refused; any other program that is not inert makes a committing command need both roles.
3. **python3-missing fallback decodes the JSON escapes** of the single `"command"` value before matching, refuses a raw `\u` escape of an ASCII character, `git` with a commit-class word, `git` with `ext::` or `ALLOW_PROTOCOL`, and a `git` word left after removing a short list of plain read-only forms. A diff harness (`test_guard_git_identity_gt.py` and the suite's fallback corpus property) checks that the fallback never allows what the python3 path refuses.

## 3. Round-5 findings

| Finding | What was done |
|---|---|
| F1 `notes prune` exempt | The exemption list is gone; `notes` modes come from the table. `notes prune` (and `-v`) is commit-class, `prune -n` / `--dry-run` is not (ground-truth cases). Tests and mutants pin both. |
| F2 editor/exec channels | Program values are read from every channel listed in section 2.2 and analysed as their own command (`GIT_SEQUENCE_EDITOR="sed -i '1i exec git commit ...'"` is refused). |
| F3 fallback `\t` / `\n` escapes | The fallback decodes the escapes before matching; each escape shape has a test. |
| F4 autostash, `rebase --root` | Read from the table: a `merge`, `pull` or `rebase` with autostash (option or `*.autoStash`) and `rebase --root` need author and committer. |
| F5 carried author | Documented in guide §5 ("Who"): a carried author is checked only by the git hooks. |
| F6 `hash-object -w`, `mktag` | The table has `refuse` rows for them (the new object's identity comes from the input); guide §8 says no git hook checks a tagger. |
| F7 guide `pull` row | The row was corrected to what the code does and the ground truth shows; `pull.rebase` not being read is listed as a conservative refusal. |
| F8 evidence not in the repository | The ground truth (`ground_truth.jsonl`, `ground_truth_run2.jsonl`) and its generator ship in the repository; the suite runs `--check`. |
| F9 conservative refusals | Listed in guide §8. |
| F10 run-time version compare | Done for both tables (section 2.1). |
| F11 `rebase --continue` | Refused cases for `rebase --continue`, `am --continue`, `am --skip`; RV5 adopted. |
| F12 `tag -s` | Refused cases for `tag -s` and `tag --sign`; RV8 adopted. |
| F13 fallback word list | One fallback case per word of the list, plus the escape cases; RV16 adopted. |

## 4. Class inventory

| Class | Members | How enumerated | Result |
|---|---|---|---|
| C1 (subcommand, mode) writes a commit or tag | 111 subcommands with a row, 273 cases | `git --list-cmds=builtins,main,others` (146 builtins, 169 main and others), ground-truth runs | Table generated; every member without a row is commit-class (below) |
| C2 programs named by variables and config keys | 12 variables, the program keys of `git help --config` | `git help --config` (`out/git_config_keys.txt` in the work tree), class-P ground truth | All read; config keys only when the command commits |
| C3 exec texts | `rebase --exec`, `bisect run`, `submodule foreach` | option table plus the subcommand docs | Analysed recursively |
| P options that name a program, and `ext::` | `fetch`/`pull`/`clone -u` `--upload-pack`, `ls-remote --upload-pack`/`--exec`, `push`/`send-pack` `--receive-pack`/`--exec`, `archive --exec`, `grep -O`, `difftool -x`; `remote.*.uploadpack`/`receivepack`, `trailer.*.cmd`, ...; `ext::`, `protocol(.ext).allow`, `GIT_ALLOW_PROTOCOL` | `--git-completion-helper-all` of all 126 subcommands with a completion helper (`class_p_enumerate.txt`: positive control 1, negative control 0) | Found open: every case made a commit as `xx <x@x>` with real git (`class_p_ground_truth.txt`; the plain-fetch control made none) while the guard allowed it. Closed in this round. |
| F the fallback's word list and safe forms | every word of the commit-class list, every safe form | the guard's own lists | One test per word; `fetch`, `push`, `clone`, `grep` removed from the safe forms (they take a program option) |
| V version drift | the two embedded tables | `GIT_OPT_VERSION`, `GIT_CAP_VERSION` vs `git version` | Run-time compare |

Commands without a row (commit-class, a conservative choice; no ground truth case exercises them):

- 36 builtins: `backfill`, `checkout--worker`, `config`, `credential`, `credential-cache`, `credential-cache--daemon`, `credential-store`, `diff-pairs`, `difftool`, `fetch-pack`, `for-each-repo`, `fsmonitor--daemon`, `get-tar-commit-id`, `hook`, `index-pack`, `last-modified`, `merge-index`, `merge-ours`, `merge-recursive`, `merge-recursive-ours`, `merge-recursive-theirs`, `merge-subtree`, `pack-objects`, `pack-redundant`, `pickaxe`, `receive-pack`, `refs`, `remote-ext`, `remote-fd`, `repo`, `send-pack`, `submodule--helper`, `unpack-objects`, `upload-archive`, `upload-archive--writer`, `upload-pack`
- 22 non-builtin commands: `daemon`, `difftool--helper`, `filter-branch`, `http-backend`, `http-fetch`, `http-push`, `imap-send`, `instaweb`, `merge-octopus`, `merge-one-file`, `merge-resolve`, `mergetool`, `quiltimport`, `remote-ftp`, `remote-ftps`, `remote-http`, `remote-https`, `request-pull`, `sh-i18n--envsubst`, `shell`, `subtree`, `web--browse`

## 5. RED before GREEN

Every behaviour change of this round was preceded by a test that failed on the guard before the change.

- Round-5 head `e7bf4d41` against the first round-6 tests (F1 to F13, the ground-truth replay, the fallback corpus): 56 of 577 checks fail (`red_suite_e7bf4d41.txt`).
- The round-6 guard before class P against the class-P tests (P1 to P33, the fallback safe-form cases): 28 of 609 fail (`red_suite_class_p.txt`).
- The final suite against the guard before class P and before the prefilter and fallback-expansion fixes (`red_suite_final_vs_pre_class_p.txt`): 44 of 660 fail (the class-P tests, the fallback's program-option and expansion cases, the unresolved-word cases of D7).
- GREEN: the same suite against the final guard, 662 of 662 (two runs).

## 6. Measured results

All runs hermetic (`env -i`, a fake `HOME`, refusal stubs for forge and model tools on `PATH`, a private `TMPDIR`), inside `systemd-run --user --scope -p TasksMax=3000`, `nice -n 10`, git 2.53.0, 2026-11-13.

| Check | Result |
|---|---|
| `bash scripts/hooks/test_guard_git_identity.sh`, run 1 / run 2 | 662 passed, 0 failed / 662 passed, 0 failed (two runs of the final suite; two earlier runs of the suite before tests D9 and the replay-call rewrite gave 659 of 659 each) |
| `test_guard_git_identity_probes.py`, run 1 / run 2 | 58 passed, 0 failed / 58 passed, 0 failed |
| `test_guard_git_identity_gt.py GUARD ground_truth.jsonl` | 273 cases, 546 payloads, 84 fallback checks, 0 failed |
| `git_capability_table.py --check` | the table matches the evidence (git version 2.53.0) |
| `git_option_table.py --check` | the table matches git version 2.53.0 |
| `shellcheck -x` (guard, suite, the two class-P scripts) | rc 0, no findings |
| `scripts/run_full_suite.sh --verify-manifest` | MANIFEST-OK (after a member row for `test_guard_git_identity_gt.py` and `--sync-guide`) |
| full mutation run, `-j 2`, all 225 | PENDING: still running at hand-back (32 of 225 done at 2026-11-13T14:03Z; the inputs it runs on have the same sha256 as the committed guard, suite and mutation files). The result is NOT claimed here. |
| targeted mutation runs (the 72 new and re-expressed mutants; then every new mutant and every earlier survivor; then G36 alone) | control passes; after tests D1 to D9, every mutant in these runs is killed (run 2: 32 of 33 killed, G36 survived; run 3: G36 killed) |

### 6.1 What the mutation runs found before the full run

A targeted run of the new and re-expressed mutants against the first round-6 tests left 11 survivors: S41, RV8, RV16, G3, G9, G10, G12, G20, G21, G22, G25. In each case another layer masked the mechanism the test was meant to pin. For example, `git tag -s -m m v1` is annotated by `-m` anyway, `git notes` in the fallback is also caught by the left-over git-word scan, and an unreadable config upgrades a committing command through two independent paths. Discriminating tests D1 to D9 and new fallback cases were added, one per mechanism.

Writing those tests found three real gaps, now closed with RED first:

1. The inspection prefilter listed 11 of the 16 commit-class words. A text that names `replay`, `fast-import`, `hash-object`, `mktag` or `replace` without a `git` word (`"$G" mktag`) was not inspected at all. `PREFILTER` is now built from `COMMIT_WORDS`. Mutant G41 covers the regression.
2. The python3-missing fallback allowed an expansion followed by a commit-class word (`"$G" hash-object -w -t commit f`), which the python3 path refuses. It now refuses that shape (`GIG_E`, mutant G42). The diff-harness property caught the disagreement.
3. A committer-only command with a non-`!` `submodule.*.update` value had no test pinning that the value is not a program (mutant G36). Test D9 now pins it.

A second targeted run, of every new mutant and every earlier survivor, killed all but G36, which D9 then killed.

### 6.2 Mutant counts

- 225 mutants: 166 standing (groups A, R, C, O, N, S, V, W, F, L; 27 re-expressed against round-6 code), the reviewer's 17 (X, RV1 to RV17), and 42 of this round's own (G1 to G42).
- 4 standing mutants were re-anchored after the class-P change (F6, RV9, RV16, G11), because their original text became non-unique or was rewritten. A mutant that does not apply counts as a failure, so every one of them was checked to apply before the run.
- No mutant is classed as equivalent.

## 7. Out of scope (documented limits)

Each is stated in guide §8; the reference-transaction hook is the backstop where it applies.

- Repository hooks (`post-checkout`, `pre-push`, ...) and `clone --template`.
- Programs from the config files or the hook's environment that a non-committing command runs (`core.pager` of `git log`, `remote.*.uploadpack` of `git fetch`).
- `url.*.insteadOf` leading to `ext::` with the transport enabled in a config file.
- A program option whose whole word is an expansion (`git push origin "$X"`).
- `grep -O` with no value (the default pager, from the config).
- A program run by an editor, filter or exec text may set its own identity.

## 8. UNCONFIRMED

- UNCONFIRMED: the autostash conflict path that keeps the stash in `refs/stash` (round-5 F4) was not reproduced; the table treats autostash as needing both roles either way.
- UNCONFIRMED: `git tag -s` with a real signing key; the sandbox has none, so the case is pinned by tests only, not by ground truth.
- UNCONFIRMED: behaviour with any git other than 2.53.0; the run-time compare makes it conservative, not verified.
- UNCONFIRMED: the 36 builtins and 22 commands without a row are commit-class by default; whether any of them writes a commit was not measured.
- PENDING: the full 225-mutant run had not finished at hand-back. Only the targeted runs above are measured. The about 150 standing mutants not in the targeted runs were killed in round 5, but against round-5 code and tests; against the round-6 code they are unmeasured.
- No independent review of round 6 yet; this report is the author's.

## 9. Evidence files

All under `docs/qa/git_identity_guard/round6/` (sha256 at the time of writing):

| File | What | sha256 |
|---|---|---|
| `ground_truth.jsonl`, `ground_truth_run2.jsonl` | two runs of the 273 capability cases, byte-identical | `01aebf4b0a46f0bd9f8a1bd7d4acb1f817a24afda88983b5a1adc7c18cfbf448` |
| `class_p_enumerate.sh` / `.txt` | enumeration of program options over 126 subcommands, with controls | `bd512d72...` / `d728d603...` |
| `class_p_ground_truth.sh` / `.txt` | real-git proof that each class-P channel commits with a placeholder identity | `577f25db...` / `08dcfbd4...` |
| `red_suite_e7bf4d41.txt` | RED of the round-5 head | see the file |
| `red_suite_class_p.txt` | RED of the class-P tests | see the file |
| `red_suite_final_vs_pre_class_p.txt` | RED of the final suite against the guard before class P | see the file |
