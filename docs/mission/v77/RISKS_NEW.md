# RISKS_NEW — Phase 1 discovery: unnamed risk in the code that runs on every commit, release and gate execution

**Revision:** 3
**Last modified:** 2026-12-07T12:41:45Z

Companion table: [`RISKS_NEW.tsv`](RISKS_NEW.tsv) (14 rows, schema `severity · file · line · class · failure_mode · blast_radius · caught_by`).

## Scope and method

Deliberately **not** a re-read of the existing risk audit. The hunt targeted code that executes on *every* commit, release, or gate run, where a single defect has fleet-wide blast radius and no gate above it to catch it:

| Hunted | What was read |
| --- | --- |
| Gate helpers | `scripts/gates/lib/*.sh` (13 files, 3.4 kLOC) — engine, control-needle, mutation harness, verdict register |
| Suite runner | `scripts/full_suite/run_full_suite.py` (199 KB) + `scripts/run_full_suite.sh` |
| Release | `scripts/release/release_all.sh`, `land_vehicle.sh`, `lib/landing_drift_checks.sh` |
| Data safety / hooks | `scripts/lib/safe_rm.sh`, `scripts/hooks/guard-forbidden-commands.sh`, `guard-evidence-store-write.sh`, `pre-commit-submodule-pin-not-downgraded` |
| Evidence integrity | `scripts/custody/custody_sweep.py`, `scripts/gates/lib/execution_record.sh` |
| Verdict-by-string / count / exit code | `run_full_suite.py` classifier, `verify-all-constitution-rules.sh` `verdict_of`, `dependency_register.sh`, `cn_verdict_of` |
| Swallowed failures | `\|\| true`, `2>/dev/null`, `set +e`, `grep -q` and `head` pipelines in the above |
| Ambient-verdict steering | `scripts/lib/gate_env_override.sh`, `scripts/post_update_hook.sh`, `config/constitution_rules_sweep.tsv` |

Every row cites a `file:line` I read in this session. Where a claim is a *measurement*, the command that produced it is recorded below. Nothing here is inferred from naming or from documentation alone.

### Measurements performed

```text
git status --porcelain=v1 --untracked-files=all | grep -c '^??'      -> 1
git status --porcelain=v1 --untracked-files=all | grep cursor        -> ?? config/full_suite_mutation_cursor.json
git check-ignore -v config/full_suite_mutation_cursor.json           -> (no match)
ls -la config/full_suite_mutation_cursor.json                        -> 664 B file, 28 B content

grep -vcE '^#|^$' config/constitution_rules_sweep.tsv                -> 122 rows
grep -cE 'scripts/gates/' config/constitution_rules_sweep.tsv        -> 118
ls scripts/gates/cm_*.sh | grep -v _mutation_test | wc -l            -> 350
LC_ALL=C comm -13 <registry gate basenames> <all gate basenames>     -> 235 undeclared
grep -c 'cm_unreferenced_gate_bound_or_retired|wiring_sweep' config/constitution_rules_sweep.tsv -> 0

bash scripts/gates/cm_unreferenced_gate_bound_or_retired.sh --no-write ; echo $?
  -> REFUSE: store_UNREADABLE — declared seam file(s) unreadable: device/rockchip/rk3588/tests/pre_build_verification.sh
     scripts/commit_all.sh scripts/git_hooks/pre-commit scripts/git_hooks/commit-msg scripts/git_hooks/pre-push
     scripts/git_hooks/post-commit constitution/scripts/hooks/post-merge constitution/scripts/post_update_hook.sh
     scripts/testing/release_tag.sh scripts/deploy_release.sh ...   ; RC=2

for f in scripts/commit_all.sh scripts/git_hooks/pre-commit scripts/deploy_release.sh scripts/testing/release_tag.sh \
         scripts/hooks/post-merge scripts/post_update_hook.sh device/rockchip/rk3588/tests/pre_build_verification.sh; do
  [ -e "$f" ] && echo PRESENT $f || echo ABSENT $f; done
  -> ABSENT  scripts/commit_all.sh ; ABSENT scripts/git_hooks/pre-commit ; ABSENT scripts/deploy_release.sh
     ABSENT  scripts/testing/release_tag.sh ; PRESENT scripts/hooks/post-merge ; PRESENT scripts/post_update_hook.sh
     ABSENT  device/rockchip/rk3588/tests/pre_build_verification.sh

grep -rn 'unset HELIX_TEST_MODE|env -u HELIX_TEST_MODE' scripts/     -> (nothing)
grep -rl 'CM_GATE_OVERRIDES_HONOURED' --include='*.sh' scripts/ | wc -l -> 5
grep -n 'HELIX_TEST_MODE' config/gate_env_allowlist.tsv               -> allowlisted as "guard-barrier"
```text

## Findings

### R1 — CRITICAL — the full-suite runner dirties the tree it is judging (`run_full_suite.py:4908`)

`apply_heavy_rotation` writes `config/full_suite_mutation_cursor.json` into `ROOT` **before** `tree_ident(root)` runs (`:4908` write, `:4942-4943` snapshot). `tree_ident` builds `dirty` from `git status --porcelain=v1 --untracked-files=all` (`:3183-3188`) and `:5344` converts *any* dirty path into `RESULT: PARTIAL-DIRTY-TREE` (exit 10, flagged "not a section 11.4.40 full retest"). The file is untracked and not ignored — measured above, it is the **only** untracked path in this checkout.

Three consequences from one root cause:

1. A clean default run cannot report `PASS-FULL`; its best outcome is exit 10.
2. Once the file exists, even `--include-heavy` — the invocation `release_all.sh:1513` accepts as the §11.4.40 retest — reads dirty, so the release retest path is blocked by a runner artifact until someone manually deletes it. Deleting it does not help: the next default run recreates it before the snapshot.
3. `tree_state` (`:4456-4468`) hashes untracked *content*, and the cursor's content changes every run, so `tree` differs each run: `rec_matches` (`:3640-3649`) requires exact `tree` equality, so **resume is dead**, and the default outdir `<repo>-<sha12>-<tree12>` (`:4962`) is a new directory every run — one cache tree accumulated per invocation.

Caught by: nothing. No gate reads the cursor; `.gitignore` does not cover it.

**Measurement timestamps (honest state, §11.4.6).** The observations above were captured at 2026-12-07T12:39Z: the file was present on disk (664 B inode, 28 B content), untracked, and not ignored. At 2026-12-07T12:43Z the same `ls` reports it **absent**; this session ran no `rm` and no command of mine touches `config/` (the only scripts executed were `cm_unreferenced_gate_bound_or_retired.sh --no-write`, `git status`, `git check-ignore`, `doc_revision_bump.sh` and `cm_doc_revision_header_present.sh`). The cause is UNCONFIRMED — a concurrent session in this shared checkout is the plausible source, which I cannot prove from here. This does not weaken the finding: the defect is in the *code path* (write at `:4908` then snapshot at `:4942-4943`), so the next default run recreates the condition before `tree_ident` regardless of today's file state. It does mean the *state* above must be re-measured, not quoted, when the fix is written.

### R2 — CRITICAL — the instrument that answers "is every gate wired?" refuses, and nothing consumes the refusal (`cm_unreferenced_gate_bound_or_retired.sh`, `wiring_sweep_result.tsv:9`)

Measured above: the gate exits 2 with `REFUSE: store_UNREADABLE` naming 11+ declared seam files. Five of the checked seam paths are simply absent from this repository and two more are declared with a `constitution/` prefix that cannot resolve from the constitution root itself — the seam registry (`scripts/gates/wiring_seam_files.tsv`) is written for a *consumer* layout and cannot work in the source-of-truth layout.

So the single mechanism that decides whether a gate is bound, deferred, or orphaned has produced no verdict in this repository, and its last recorded verdict is stale: `wiring_sweep_result.tsv:9` = `sweep-verdict REFUSE 2026-08-23T09:46:13Z unbound=30`, `:10` = `gates=196` against **350** gate files today.

Two aggravators, both verified:

- The gate is **not in the §11.4.32 sweep registry** (`grep -c` = 0), so the sweep never runs it.
- `wiring_sweep_precondition.sh` (`:74-115`) returns 0 when the fingerprint *matches* and never reads the `sweep-verdict` row, so a fresh-but-`REFUSE` result satisfies the documented precondition ("Has the wiring sweep produced a result FOR THE CURRENT TREE STATE?"). It answers freshness, not verdict — and the consuming adoption gate is documented as a different stream's deliverable, i.e. it does not exist.

### R3 — HIGH — 235 of 350 gates are outside the §11.4.32 sweep (`constitution_rules_sweep.tsv`)

Measured: 116 gate paths declared, 350 gate files present, 235 undeclared (including `cm_anchor_seam_coverage.sh`, `cm_badge_self_validated.sh`, `cm_agent_type_label.sh`, and R2's gate). `probe_registry` (`verify-all-constitution-rules.sh:195-210`) validates only "non-empty" and "kind ∈ {gate,builtin}"; nothing asserts the registry is a superset of the gate files. A newly added gate is green by absence — the exact §11.4.227(A) hole, one layer up from where it is normally hunted.

### R4 — HIGH — forbidden-command guard fails open, with no control needle (`guard-forbidden-commands.sh:119`)

`COMMAND="$(json_field .tool_input.command)"`; the jq path is `| jq -r "$path // empty" 2>/dev/null || true` (`:64-67`); then `if [[ -z "$COMMAND" ]]; then exit 0`. A malformed payload, a jq failure, or a harness renaming `tool_input.command` makes `COMMAND` empty and the guard **allows**, silently, for the rest of the session. There is no needle proving the extractor can see a known-present command, so "extractor blind" and "nothing to inspect" are the same quiet empty (§11.4.201(7)(b)).

The sibling `guard-destructive-paths.py` gets this right — unparsable text is class X and blocks. Two guards, same payload contract, opposite failure direction.

### R5 — HIGH — evidence-store write guard fails open at the producer≠verifier seam (`guard-evidence-store-write.sh:116,137`)

Two unconditional allows sit above the block: `[ -n "$TARGET" ] || exit 0` (extraction failure or an extractor blind to `file_path`/`notebook_path`) and `[ -n "$SESSION" ] || exit 0` (`:137`). Either lets a writer into `docs/requests/critical_blockers.jsonl` without any producer check — the capability boundary of §11.4.240, enforced at its only write seam. The file states a compensating reader-side check (`:133-140`); that is a mitigation, not the boundary.

### R6 — HIGH — one environment variable switches off the enforcement engine, and the hook still exits green (`post_update_hook.sh:1521`)

`CONSTITUTION_RULES_SWEEP=off` is read from the ambient environment, records `WARNINGS+=("§11.4.32 sweep: disabled … HEAD unvalidated")` and `return 0`. `report_summary` fails the hook only on `ERRORS` (`:1612-1632`); `WARNINGS` are printed (`:1596-1603`) and never touch the exit code. The hook then prints "Post-update hook completed successfully" with the constitution HEAD unvalidated. `rules-only` behaves the same way (`:1548-1550`).

Note the asymmetry that makes this a finding rather than a design choice: the full-suite runner encodes PARTIAL as a distinct non-zero exit; this seam encodes "not validated" as a warning.

### R7 — HIGH — `HELIX_TEST_MODE` re-arms every guarded override, and the sweep neither scrubs nor surfaces it (`gate_env_override.sh:63`, `verify-all-constitution-rules.sh:171`)

`gate_env_override.sh:63-70`: under `HELIX_TEST_MODE=1`, every `kind=value` override is honoured unconditionally — baselines, exclude lists, scan roots, thresholds — for all 124 files that read the variable. Measured: **nothing** in `scripts/` unsets it; the sweep runs each check as `timeout … bash "$target" $args` inheriting the caller's environment; the sweep's output filter recognises only `^(PASS|FAIL|BLIND|SKIP|RUNNER-ABSENT)` (`:271`) and greps only `AUDIT|NOT-CHECKED|FAIL:` (`:287`), so `CM_GATE_OVERRIDES_HONOURED` is invisible, and only 5 gate files print it at all.

The library documents boundary (a) for a single gate. What is unnamed is the fleet consequence: the *sweep* is the §11.4.32 engine for 118 checks and it does not neutralise the variable the way the full-suite runner does (the runner scrubs per-unit env — documented in `scripts/run_full_suite.sh` ISOLATION).

### R8 — HIGH — a release can print COMPLETE over an incomplete handover (`release_all.sh:1708-1714` vs `:1727`)

```text
1706  git add "$PROJECT_ROOT/$CHANGELOG_REL" "$REPORT" 2>/dev/null \
1707      || git add -A 2>/dev/null || true
1708  git commit -q -m "docs(release): $TAG evidence + open the $NEXT2 cycle" 2>/dev/null \
1709      || say "nothing to commit for the handover"
1711  bash .../push_all_upstreams.sh ... --apply \
1713      >"$RUN_TMP"/push2.log 2>&1 && say "handover pushed to every upstream" \
1714      || say "WARNING: handover push incomplete — see "$RUN_TMP"/push2.log"
```text

Any real commit failure is reported as the benign "nothing to commit"; the reason is discarded by `2>/dev/null`. The handover push failure does not set `PUSH_INCOMPLETE`, yet `RELEASE COMPLETE` is gated on `PUSH_INCOMPLETE -eq 0` (`:1727`). The last write of the release pipeline is the one that proves the release, and it is the one that fails soft — including the §11.4.299 upstream-parity obligation.

### R9 — MEDIUM — tag-push failure recorded without cause (`release_all.sh:1612`)

`git push --tags >/dev/null 2>&1 || { say "FAILED: the tag was created but NOT pushed"; PUSH_INCOMPLETE=1; }`. The verdict is right; the evidence is discarded, so the one artifact that must reach every upstream fails undiagnosably.

### R10 — MEDIUM — `execution_record.sh` violates its own documented contract at both call sites (`:178-179`)

The library states rc 3 from `_xr_redact` is "could not scan … reported, never silently folded into clean" (`:105-111`). The only call sites are `_xr_redact "$_xr_dir/stdout"; [ $? -eq 0 ] && _xr_red=true` — rc 1 and rc 3 are indistinguishable and neither is reported. A captured stream can still contain a credential, recorded as `stream_redacted:false`, with no warning (§11.4.10 leak into evidence; the file's own claim is false).

### R11 — MEDIUM — custody sweep reads a blind instrument as clean (`custody_sweep.py:1918`, `:580-609`, `:2016`)

`committed_ids` returns `None` on `rc != 0`, on `subprocess.TimeoutExpired` (timeout=30) or `OSError`. The anti-widening check is `if committed is not None:` — so a transient git failure silently disables "the snapshot may only shrink", `VERDICT: PASS` remains reachable, and the sweep prints `CUSTODY-INFO[RATCHET-BASELINE-ESTABLISHING]: no committed snapshot at HEAD; this run establishes it` — a false statement when the file *is* committed and git merely could not tell.

### R12 — MEDIUM — dependency register: the SIGPIPE class that was fixed elsewhere, plus an unescaped ERE (`dependency_register.sh:204,231,199,255`)

`cand_row=$(grep -E "^${NAME}\t" -- "$CAND" 2>/dev/null | head -n 1)` is the `grep | head` pipeline the propagation engine documents as forbidden and fixed at `covenant_propagation_engine.sh:384-403`; under `pipefail` the assignment can return 141, and under `set -e` the gate dies mid-verdict. Independently, `NAME` (`:199`, `:204`) and `gm` (`:255`) are interpolated into an ERE unescaped, so a dependency name containing `.`, `+` or `(` mis-counts the name axis and can shift a verdict between `AMBIGUOUS` and `VERIFIED` — exactly the two outcomes FR-015 exists to keep apart. The existing mutation pair targets the description axis, not the name axis.

### R13 — MEDIUM — "bound by its own mutation test" counts as wired (`wiring_sweep_result.tsv:11`)

The sweep's closed disposition set accepts `BOUND-PAIRED-MUTATION` for a *gate*, i.e. a gate whose only reference is its own `*_mutation_test.sh` is reported bound. Recorded summary shows `paired=52`. Combined with heavy rotation (`run_full_suite.py:3424-3425`, default `rotate_heavy=20` over a pool of 358 rows, selection `:3459-3491`), such a gate executes roughly once per 18 default runs and never on the release path. That is the "a gate file nobody invokes is not enforcement" failure the sweep exists to refuse — legitimised one layer below itself.

### R14 — LOW — mutation-harness hygiene and a always-zero runner (`gate_mutation_harness.sh:61,93`)

`trap "rm -rf '$GM_TMP'" EXIT INT TERM` deletes recursively through a variable rather than §11.4.287(C)(1)'s `safe_rm_rf` / `"${VAR:?}"` form. `_gm_run` (`:93`) executes every gate under POSIX `sh` and returns 0 unconditionally, so a bash-only gate's crash is visible only through its missing verdict text, never through an exit status.

## What was checked and found sound (stated so the negatives are auditable)

- `covenant_propagation_engine.sh` — control needle with a negative-control companion (`:222-236`), BLIND on partial discovery (`:340-352`), the SIGPIPE fix written as a pure-bash `case` with the measured refutation recorded (`:355-408`), fail-closed carrier-list validation (`:270-306`), exclusion classes refused outside a closed set.
- `run_full_suite.py` verdict classifier — `judge`/`judge_exit0`/`summary_verdict` (`:3960-4090`) treat non-zero rc as FAIL, keep 124/137/126/127/signal as ERROR, and never let a fail word become PASS; SKIP requires a documented rc 77 or an all-skipped summary.
- `verify-all-constitution-rules.sh:180-193` `verdict_of` — explicit mapping, 124 and any unknown status become FAIL.
- `chain_control_needle.sh:298-315` `cn_verdict_of` — `ABSENT_ID`/`AMBIGUOUS`, never an empty string that a caller could read as clean.
- `config/full_suite_known_failures.tsv` — both rows are `reason:rc_3+tracked` pinned to CON-047, and `test_gate_env_census_closure.sh:114-115` exits 1 on a real failure and 3 only for known-open cases, so the exemption does not swallow regressions.
- `cm_covenant_114_268_propagation.sh` wrappers and `gate_mutation_harness` callers — `gm_report` return status is propagated (`exit $?`).
- `safe_rm.sh` — validated config, atomic multi-argument validation, lexical + resolved checks (its residual gaps are already documented in §11.4.287).
- `pre-commit-submodule-pin-not-downgraded` — the only fail-open is a missing gate, and it announces "NOT GUARDED" loudly.

## Honest boundaries of this report

- Discovery only. No gate, hook, test or runner was modified; the two files written are this report and its TSV.
- Severities are blast-radius judgements, not exploitability claims. R1–R2 are CRITICAL because they make an entire evidence class unreachable, not because they corrupt data.
- R5 and R6 name behaviours that their own file comments defend. Where the comment is right about the trade-off, the finding is that the *consequence* is not machine-detectable — not that the author was wrong about the intent.
- No claim is made about which of these already appear in the v74–v76 risk audits; that comparison was out of scope for this phase.
- Nothing here asserts a fix. Each item needs the normal pipeline: reproduce (§11.4.292), root cause (§11.4.102), RED test, fix, paired §1.1 mutation, then the affected sweep.
