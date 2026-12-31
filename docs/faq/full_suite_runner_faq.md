# Full-Suite Runner FAQ — what exit 8/9/10/11 mean, why a test is not in the census, and why a SKIP is not a failure

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-31T14:47:11Z (revision 4: census-line FAQ sentence fix); 2026-12-24T14:00:00Z (revision 3: recording against the committed map, rc 13); 2026-12-24T11:05:00Z (revision 2: exit 13 PASS-FULL-WITH-TOPOLOGY-GAPS); 2026-12-04T20:59:06Z |
| Status | active. Answers derived from the runner's own contract (`scripts/run_full_suite.sh` |

## Table of contents

- [Interpreting a run](#interpreting-a-run)
  - [The run exited 5 with `PARTIAL-DEFAULT-SET`. Is that a pass?](#the-run-exited-5-with-partial-default-set-is-that-a-pass)
  - [Exit 6 `PARTIAL-SKIPS` — nothing failed, so why is this not green?](#exit-6-partial-skips-nothing-failed-so-why-is-this-not-green)
  - [Exit 13 `PASS-FULL-WITH-TOPOLOGY-GAPS` — is that a full pass?](#exit-13-pass-full-with-topology-gaps-is-that-a-full-pass)
  - [Exit 8 vs exit 9 — both are about submodules.](#exit-8-vs-exit-9-both-are-about-submodules)
  - [Exit 10 `PARTIAL-DIRTY-TREE` — my working tree only has untracked scratch files.](#exit-10-partial-dirty-tree-my-working-tree-only-has-untracked-scratch-files)
  - [Exit 11 `PARTIAL-EXCLUSIONS-UNACCEPTED` — I did not touch the exclusions.](#exit-11-partial-exclusions-unaccepted-i-did-not-touch-the-exclusions)
  - [A unit printed `SKIP reason=hardware_not_present` and exited 77. Did we cheat?](#a-unit-printed-skip-reasonhardware_not_present-and-exited-77-did-we-cheat)
- [Census and manifest](#census-and-manifest)
  - [My new test exists but the runner does not see it.](#my-new-test-exists-but-the-runner-does-not-see-it)
  - [A test I wrote is scheduled as `excluded`. Who decided that?](#a-test-i-wrote-is-scheduled-as-excluded-who-decided-that)
  - [My member is not counted as covered by its entry.](#my-member-is-not-counted-as-covered-by-its-entry)
  - [My member's failure would be swallowed, and the runner seems to know that.](#my-members-failure-would-be-swallowed-and-the-runner-seems-to-know-that)
- [Verdicts and determinism](#verdicts-and-determinism)
  - [A unit exited 0 but the runner calls it FAIL.](#a-unit-exited-0-but-the-runner-calls-it-fail)
  - [The unit exited 0, printed nothing useful, and the runner says PASS. How much is that worth?](#the-unit-exited-0-printed-nothing-useful-and-the-runner-says-pass-how-much-is-that-worth)
  - [Why did a re-run not turn a FAIL into a PASS?](#why-did-a-re-run-not-turn-a-fail-into-a-pass)
  - [`TIMEOUT` vs `ERROR` — the unit was killed by a signal.](#timeout-vs-error-the-unit-was-killed-by-a-signal)
  - [An output over the log cap became `ERROR log_overflow`.](#an-output-over-the-log-cap-became-error-log_overflow)
- [Environment and isolation](#environment-and-isolation)
  - [The unit passes when I run it by hand and fails under the runner.](#the-unit-passes-when-i-run-it-by-hand-and-fails-under-the-runner)
  - [Where do the results and logs go?](#where-do-the-results-and-logs-go)
  - [Can I trust the chain as tamper evidence?](#can-i-trust-the-chain-as-tamper-evidence)
  - [`--check-known-open` exited 2. What is missing?](#--check-known-open-exited-2-what-is-missing)
  - [A known-failure row says `reason:<code>+tracked` and the unit still FAILs.](#a-known-failure-row-says-reasoncodetracked-and-the-unit-still-fails)
- [Regenerating documentation and manifests](#regenerating-documentation-and-manifests)
  - [`--sync-guide` refuses with exit 3 and writes nothing.](#--sync-guide-refuses-with-exit-3-and-writes-nothing)
  - [Do I have to hand-edit the census line in the guide?](#do-i-have-to-hand-edit-the-census-line-in-the-guide)
  - [Who may accept an excluded-set change, and can I emulate them?](#who-may-accept-an-excluded-set-change-and-can-i-emulate-them)

header and `scripts/full_suite/run_full_suite.py`) and from the operational guide. Full contract:
[the manual](../manuals/full_suite_runner_manual.md). Operations:
[the guide](../guides/full_suite_runner_guide.md).

---

## Interpreting a run

### The run exited 5 with `PARTIAL-DEFAULT-SET`. Is that a pass?

No. It means the default set was clean but the **heavy** units never ran. §11.4.40 requires a
complete retest, so only **exit 0 of a run with `--include-heavy`** is a full retest. The runner
prints the phrase "-- not a section 11.4.40 full retest" on every partial exit precisely so a
partial run cannot be quoted as one.

Useful part: exit 5 tells you the non-heavy surface is green, which is often enough to start a
manual QA build. It is never enough to cut a release tag.

### Exit 6 `PARTIAL-SKIPS` — nothing failed, so why is this not green?

Because a SKIP is not a PASS (§11.4.3 / §11.4.69). Nothing failed, and at least one unit did not
verify anything. The skipped units are listed in `summary.txt`; read them. If every skip is a
genuinely absent topology with a closed-set reason code, that is honest and you should say so in the
report. If a skip is hiding a real failure, the unit's own self-check is broken — that is the failure
to fix.

### Exit 13 `PASS-FULL-WITH-TOPOLOGY-GAPS` — is that a full pass?

No. It is a retest in which every SKIP is an enumerated, reviewed gap: a member that tests a consumer layout (tracker database, device tree, `specs/`) that this host does not have, listed in `config/full_suite_topology_skips.tsv` with a closed §11.4.69 reason and a tracked item. The gaps are printed as `TOPOLOGY-SKIP` lines and the release changelog must list them (the tagging gate compares the listed set with the recorded gap list). `release_all.sh --record-retest-evidence` accepts the verdict only for a log made against the COMMITTED map (map hash, one map line, no unmapped unit, every gap a committed row) and records the real exit code 13. It is not a waiver (no expiry, no authoriser: it states a fact about the host). A skip that is not on the map, or that reports another reason, keeps the run at exit 6 `PARTIAL-SKIPS`. A `STALE topology row` line means a mapped member ran and did not skip on this host: remove or re-verify the row.

### Exit 8 vs exit 9 — both are about submodules.

- **Exit 9 `REFUSED-TOPOLOGY`**: there is a submodule gap and you did **not** pass
  `--allow-topology-gaps`. **Nothing ran.** This is the safe default: a suite run against a checkout
  whose submodule pointers do not match what the code expects proves little.
- **Exit 8 `PARTIAL-TOPOLOGY`**: you passed the flag, it ran, and the gap is recorded.

A gap is any of: an uninitialised, conflicted, drifted (`+`) or missing-commit submodule; an unknown
flag in the status output; an unparseable status line; a failing `git submodule status`; a path
containing a newline; a path named by two status lines.

### Exit 10 `PARTIAL-DIRTY-TREE` — my working tree only has untracked scratch files.

Untracked counts. The identity line is `head=<sha12> subs=<hash> dirty=<clean|hash|unknown>` and a
non-empty `git status` — root **or any submodule**, untracked included — ends the run
`PARTIAL-DIRTY-TREE`. The reason is worth stating plainly: "the suite passed" must refer to a
specific commit, otherwise the result describes a tree nobody can reconstruct.

Commit or stash, or move the scratch outside the repository, then re-run.

### Exit 11 `PARTIAL-EXCLUSIONS-UNACCEPTED` — I did not touch the exclusions.

Then the excluded set was last accepted by an id that is not on the **committed roster**
(`config/full_suite_operators.roster`, which must be tracked and equal to HEAD). This is the runner
refusing to call a run green while the reviewed-exclusion bookkeeping is unattributable. Fix by
re-accepting with a rostered id:

```
bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change "<operator-id>"
```

### A unit printed `SKIP reason=hardware_not_present` and exited 77. Did we cheat?

Not necessarily — exit 77 with a closed-set reason code is the **only** legitimate way to be a skip,
and it exists so a green full suite is possible on a host without that hardware. What makes it honest
is the unit's own self-check proving the skip path cannot swallow a real failure.

The test to apply: run that unit on a host **with** the hardware. If it then fails, the skip was
hiding something. That is the §11.4.201 discipline — a guard must be able to fire.

## Census and manifest

### My new test exists but the runner does not see it.

Either it is not census-detectable, or it has no manifest row.

```bash
bash scripts/run_full_suite.sh --list | grep -i my_new_test
bash scripts/run_full_suite.sh --verify-manifest
```

`--verify-manifest` names the mismatch. Regenerate:

```bash
bash scripts/run_full_suite.sh --generate-manifest --write
bash scripts/run_full_suite.sh --sync-guide
```

Note the asymmetry: `--generate-manifest` never silently omits a census file. When the census has a
problem (a NEL in a filename, say) it names it, prints `RESULT: MANIFEST-NOT-GENERATED` and exits 3
without writing.

### A test I wrote is scheduled as `excluded`. Who decided that?

`--generate-manifest` puts a new helper-like file in as `UNREVIEWED` **excluded** row; a human must
replace that with a real reason. An excluded row's note is `reason: <category>: <why>` where the
category is one of `helper`, `library`, `oracle`, `fake`, `gate`, `tool`, `data`. A file whose name
matches a test pattern can only be excluded with an `override:` note — that asymmetry exists so a
test-named file cannot be quietly walked out of the suite.

`helper` is special: the note must read `sourced by <path>` and the shell model must confirm that
`<path>` actually sources it. "It's a helper" is not a reason.

### My member is not counted as covered by its entry.

Because the shell model did not see the entry **invoke** it in executable code. A name in a comment,
in an `echo`/`printf` string, or in a here-document body is not an invocation — that is the whole
point of the model. Common real causes: the invocation is built by `eval` or an indirect expansion
(the model's honest limit), or the member is invoked from a function that the entry only defines and
never calls.

### My member's failure would be swallowed, and the runner seems to know that.

It does. The model tracks whether each invocation's exit status reaches a decision, and a member
whose status is thrown away (`|| true`, `|| :`, a following unrelated command, a loop body, a
background `&`, a pipeline left side without `pipefail`, an `if` whose every branch is `true`/`:`/
`echo`/`printf`, a status only printed or stored unused) is **also run as its own unit** so its
verdict counts. That is why a summary can show more units than manifest rows.

## Verdicts and determinism

### A unit exited 0 but the runner calls it FAIL.

`specific`: the rc-0 parser read the unit's display output and found a fail signal — TAP `not ok`, a
headed failure line, or a summary with `failed>0` / `NOT ok N>0` / a FAIL word. The runner does not
trust exit codes alone when the output contradicts them, because "prints failures but exits 0" is a
common shape.

Look at the unit's log in the run's output directory; the runner records which class it matched.

### The unit exited 0, printed nothing useful, and the runner says PASS. How much is that worth?

Look for `verdict_source=exit-code-only`. It is counted and named, and it means the runner had no
summary to parse and trusted the exit status. That is legitimate, but it is the weakest evidence
shape in the suite, and it is reported rather than hidden so you can decide whether to make the unit
print a summary.

### Why did a re-run not turn a FAIL into a PASS?

Because a resume **never upgrades**. Two records of the same reuse key with disagreeing verdicts are
labelled `NONDETERMINISTIC` and the worst verdict counts. This is §11.4.50 made mechanical: a flaky
unit cannot be laundered into a PASS by re-running it until it goes green.

If a unit really is flaky, that is the finding — fix the unit (§11.4.248 quarantine + root cause),
not the result log.

### `TIMEOUT` vs `ERROR` — the unit was killed by a signal.

`TIMEOUT` comes only from the runner's own timer. A 124/137 or signal death is `ERROR`. If you see
`ERROR` where you expected a timeout, the unit died on its own — usually memory or a `set -e` abort —
and the log will say how.

### An output over the log cap became `ERROR log_overflow`.

The default cap is `--log-cap-mb 64`; the stream is capped and the last 1 MiB is kept. A unit that
prints more than that is not analysable, so it fails rather than being silently truncated into a
maybe-PASS.

## Environment and isolation

### The unit passes when I run it by hand and fails under the runner.

Expected, and usually correct behaviour. Each unit gets: `nice -n 15 ionice -c3`, its own session,
stdin `/dev/null`, a **clean** environment (only `PATH LANG LC_ALL LC_CTYPE TERM USER LOGNAME TZ`,
plus any `--env-extra NAMEs`), and fresh `HOME`/`TMPDIR`/`XDG_*`. A test that depends on your shell's
ambient variables, on your real `HOME`, or on a TTY was passing for the wrong reason.

Fix the test; do not widen the environment unless the variable is genuinely required — and if it is,
declare it with `--env-extra`.

### Where do the results and logs go?

Default `<out>` is `${XDG_CACHE_HOME:-$HOME/.cache}/full_suite_runner/<repo>-<sha12>-<tree12>`; an
`--out` **inside** the repository is refused (evidence must not dirty the tree it is describing).
Inside that directory: `results.jsonl` (schema `fsr/4`, hash-chained, sequence-numbered), one log per
record, `summary.txt`, and a `.lock`.

### Can I trust the chain as tamper evidence?

Partly, and the runner says which part: the chain detects edits and reordering within itself, but it
has **no external anchor**, so a forged record with a recomputed chain is not detected
(§11.4.268(C)). A run state you cannot trust is a reason to re-run, not to argue with the log.

### `--check-known-open` exited 2. What is missing?

Exit 2 means the workable-items DB is absent or empty (default `docs/workable_items.db`; override
with `--db`). Exit 1 is the interesting one: it names a known-failure row whose tracked item is
closed or unknown — a known failure whose excuse expired. That is a real finding: either fix the
failure or mint a new tracked item.

### A known-failure row says `reason:<code>+tracked` and the unit still FAILs.

The `+tracked` signature additionally requires every `[tracked <id>]` token in the unit's log to name
that row's own id, at least one of them. A log with no tracked token, or one naming a different id,
does not match — by design, so a generic "it's tracked somewhere" cannot excuse a failure.

## Regenerating documentation and manifests

### `--sync-guide` refuses with exit 3 and writes nothing.

Two usual causes, both deliberate: the guide is a **symbolic link** (the rewrite would replace the
link with a regular file), or a marker was turned into a **near-marker** — a line that is not exactly
`<!-- census:begin -->` but becomes it once white space, format characters, Default_Ignorable code
points or U+FFFD are removed. `--sync-guide` and `--verify-manifest` both stop at exit 3 and name the
offending line, because guessing which line was meant is how a generated block silently moves.

To quote a marker in prose, put it inside other text (backticks work); such a line is text, not a
marker.

### Do I have to hand-edit the census line in the guide?

No, and you should not. It is generated; `--sync-guide` rewrites only the lines between the markers
and copies every other byte unchanged. The block holds a fixed line and no numbers, so a manifest change never makes it stale; a hand edit of it is
refused at once by `--verify-manifest`. The census numbers are computed and printed by `--verify-manifest`.

### Who may accept an excluded-set change, and can I emulate them?

Only an id on the committed roster. `--accept-excluded-change <id>` checks the id, not who typed it —
the runner states this limit itself: on a single-uid host the roster and the chain stop a careless or
self-named acceptance and make every edit visible in git history, but they do not prove a human ran
it. Do not treat "the command succeeded" as "the change was authorised"; treat it as "an authorised id
is now on the record", which is what a reviewer will check.
