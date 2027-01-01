# Full-Suite Runner Manual — `scripts/run_full_suite.sh` + `scripts/full_suite/` (classes, verdicts, exit codes, resume)

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T16:00:00Z (revision 5: the "not a full retest" phrase list corrected to the exits that print it); 2026-12-24T14:00:00Z (revision 4: exit 13 recording note, F10 order); 2026-12-24T11:05:00Z (revision 3: exit 13 PASS-FULL-WITH-TOPOLOGY-GAPS and the topology map); 2026-12-23T13:43:51Z |
| Status | active. Reference manual for the §11.4.40 full-suite retest runner. Task-shaped: |

## Table of contents

- [1. What the runner is for, and the one thing it proves](#1-what-the-runner-is-for-and-the-one-thing-it-proves)
- [2. Pieces](#2-pieces)
- [3. Coverage model](#3-coverage-model)
  - [3.1 The census](#31-the-census)
  - [3.2 Census problems (all exit 3, nothing runs)](#32-census-problems-all-exit-3-nothing-runs)
  - [3.3 The manifest](#33-the-manifest)
  - [3.4 Membership is proved by structure, never by a name in a comment](#34-membership-is-proved-by-structure-never-by-a-name-in-a-comment)
  - [3.5 Tier](#35-tier)
  - [3.6 `run_all.sh` modes](#36-run_allsh-modes)
- [4. The excluded lock and the operator roster](#4-the-excluded-lock-and-the-operator-roster)
- [5. Topology](#5-topology)
- [6. Identity](#6-identity)
- [7. Verdicts](#7-verdicts)
  - [7.1 The rc-0 verdict parser](#71-the-rc-0-verdict-parser)
  - [7.2 Go units](#72-go-units)
- [8. Isolation](#8-isolation)
- [9. Results, resume, determinism](#9-results-resume-determinism)
- [10. Exit codes and RESULT lines](#10-exit-codes-and-result-lines)
- [11. Usage](#11-usage)
- [12. Known failures table](#12-known-failures-table)
- [13. Regenerating the manifest after adding a test](#13-regenerating-the-manifest-after-adding-a-test)
- [14. Related documents](#14-related-documents)

[the full-suite guide](../guides/full_suite_runner_guide.md) — that guide is the authoritative
operational document and carries the generated census block. Recurring questions:
[the full-suite FAQ](../faq/full_suite_runner_faq.md).

Authority: §11.4.40 (full-suite retest before a tag), §11.4.50 (determinism),
§11.4.69 (SKIP reasons), §11.4.108 (artifact/runtime layers), §11.4.201 (guards assert the real
condition), §11.4.268 (evidence chain), §11.4.287 (destructive-path safety).

---

## 1. What the runner is for, and the one thing it proves

§11.4.40 forbids cutting a release tag until **every** existing test has run on a clean baseline. The
runner is the instrument: it enumerates the test entry points, refuses to run at all if its own
enumeration is inconsistent, executes each unit in isolation, parses each unit's verdict from its
output, and records everything in a hash-chained result log.

The sentence that matters most: **only exit 0 of a run with `--include-heavy` is a §11.4.40 full
retest.** Every other green-ish exit is explicitly "not a §11.4.40 full retest" and the runner prints
that phrase itself.

## 2. Pieces

| Path | Role |
| --- | --- |
| `scripts/run_full_suite.sh` | The entry point. A thin wrapper: clears caller git env vars, then `exec python3 -I -B scripts/full_suite/run_full_suite.py "$@"`. |
| `scripts/full_suite/run_full_suite.py` | The engine, one file. Contains the shell model, the census, the manifest checks, the plan, execution, the verdict parser, and the results chain. |
| `config/full_suite_manifest.tsv` | Every census file, one row: class + `covered_by` + optional `override:` note. |
| `config/full_suite_excluded.lock` | The **reviewed** exclusion set, pinned by note hash and an `accepted` chain. |
| `config/full_suite_operators.roster` | Who may accept an exclusion change: `id<TAB>who`, must be tracked and equal to HEAD. |
| `config/full_suite_known_failures.tsv` | Exact path + signature for failures that are known and tracked. |
| `tests/test_run_full_suite.sh` | The runner's own self-test. |
| `tests/test_run_full_suite_mutations.sh` | The paired §1.1 mutations for that self-test. |

## 3. Coverage model

### 3.1 The census

Every tracked, or untracked-not-ignored, file outside submodule paths that is either

- named `test_*.sh`, `*_test.sh`, `*selftest*.sh`, `run_all.sh`, `test_*.py`, `*_test.py`,
  `*_test.go`, `test_*.js`, `*.test.js`, `*_test.js`, `*.spec.js` (also `.mjs`/`.cjs`) or `*.bats`; or
- a script (`.sh`, `.bash`, `.py`, any letter case) under a `tests/` or `test/` directory, or whose
  name contains `test`, `mutant`, `mutation`, `smoke` or `selftest` (any case); or
- a `.js` under a test directory with one of those words; or
- an extension-less file with a shell or python shebang under a test directory (or with one of those
  words in its name).

A Go test file counts toward its **nearest `go.mod` module**, which runs as `go test -count=1 ./...`.

Submodule contents are **not** covered: each submodule owns its own suite.

### 3.2 Census problems (all exit 3, nothing runs)

A file name containing a TAB, or any character that could end, overwrite or split a line in a reader
(any C0 control but TAB — so LF and CR included; DEL; any C1 control including NEL; U+2028, U+2029);
a non-UTF-8 file name; a file name starting with `#` (a manifest comment); a dangling symlink outside
`fixtures/`. Each is reported by its own code point, for example `U+000D (CR)`.

Two self-checks guard the census itself: a failed **needle** (a built-in fixture with one known file
per rule plus decoys, which must return exactly the expected set) and a **blind census** (an empty
`git ls-files`). Either one stops the run at exit 3. A census that finds nothing and a census whose
instrument is broken produce the same quiet zero otherwise — this is the §11.4.273 control-needle
discipline applied to the runner's own enumeration.

### 3.3 The manifest

Every census file needs **exactly one** row. A file without a row, a stale row, or a row breaking a
rule ⇒ exit 3 with `RESULT: MANIFEST-MISMATCH` and nothing runs.

| Class | Meaning |
| --- | --- |
| `entry` | run as its own unit (runner `bash`, `sh`, `python3`, `node`, `bats`, `go-test`, or one of the `run_all` modes) |
| `member` | run through its `covered_by` entry; **also** run alone when that entry throws its exit status away |
| `fixture` | a file under `fixtures/` that matches a rule but is not a test; never run |
| `excluded` | not a test; never run; note is `reason: <category>: <why>` |

Excluded categories are a closed list: `helper` (must read `sourced by <path>`, and the shell model
must confirm the sourcing), `library`, `oracle`, `fake`, `gate`, `tool`, `data`. A file whose **name**
matches a test pattern can only be excluded with an `override:` note.

### 3.4 Membership is proved by structure, never by a name in a comment

A member counts as covered only when the entry's **executable code** invokes it, as decided by a
shell model: a lexer, a parser and an abstract interpreter that follow literal values, variables,
arrays, `for` lists, `case` arms, functions, `$(...)`, `source`, and `bash`/`sh`/`python3`
invocations, with `nice`/`ionice`/`timeout`/`env`/`exec`/`command`/`time`/`setsid` prefixes and
`NAME=value` prefixes stripped. A name that appears only in a comment, an `echo`/`printf` string or a
here-document body is **not** an invocation.

The same model records whether each invocation's exit status reaches a decision (the script's own
status, an `if`/`while` condition, a reacting `&&`/`||`, a `$?`/`PIPESTATUS` that is used, `set -e`,
`pipefail`). A member whose status is thrown away — `|| true`, `|| :`, `|| echo …`, a following
unrelated command, a loop body, a background `&`, a non-assignment `$(...)`, a pipeline left side
without `pipefail`, `! cmd` outside a condition, an `if` whose every branch is only
`true`/`:`/`echo`/`printf`, or a status only printed or stored unused — is **also planned as its own
unit**, so its verdict is counted instead of swallowed.

Honest limit: dynamic names the model cannot follow (`eval`, indirect expansion, names read from
files) yield unknown paths and are not counted as invocations. Unparsable shell raises a parse error
and the caller fails closed.

### 3.5 Tier

A heavy-looking name (`mutation`, `mutant`, `mutate`, `chaos`, `stress`, `perf`, `meta_test`,
`smoke`) is tier `heavy` unless the row carries an `override:` note; a member of a heavy entry is
heavy. Heavy units run only with `--include-heavy`; without it they are listed `SKIPPED-heavy` with a
reason and the run cannot be PASS-FULL.

### 3.6 `run_all.sh` modes

| Mode | Default | Full (`--include-heavy`) |
| --- | --- | --- |
| `runall-whole` | run once | run once |
| `runall-quick` | `run_all.sh --quick` | `run_all.sh` |
| `runall-members` | `run_all` not run; its default members run alone | `run_all` once |

`runall-quick` is only accepted when the model, re-run with `--quick`, shows every heavy member is
dropped. Each dropped member appears as `SKIPPED-heavy` with the reason
`heavy_excluded (dropped by --quick of <run_all>)`.

## 4. The excluded lock and the operator roster

The reviewed exclusion set is pinned by `config/full_suite_excluded.lock`: one line per excluded path
with the sha256 (16 hex) of its note, under `# accepted <time> accepted_by=<operator> set=<hash>
rows=<n> chain=<hash>` lines. `chain` is the sha256 (16 hex) of the previous chained line's chain,
the time, the operator, the set hash and the row count; a rewritten, reordered or deleted acceptance
line breaks the chain (exit 3). Once a chained line exists, every later line must be chained; older
lines without `chain=` read as unchained history.

Acceptance:

```
bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change "<operator-id>"
```

It **appends**, never replaces; it is refused while any other manifest problem exists; the id must be
on the committed, tracked, non-symlinked roster; and a symlinked lock is refused by
`--verify-manifest`.

A run whose excluded set was last accepted by an id that is not on the committed roster ends
`PARTIAL-EXCLUSIONS-UNACCEPTED` (exit 11) — never green.

Honest limit, stated by the runner itself: on a single-uid host the roster and the chain stop a
careless or self-named acceptance and make every edit visible in git history; they do **not** prove a
human typed the command. Anyone who can run the command can type a rostered id, and anyone who can
edit the lock can recompute the chain.

## 5. Topology

`git submodule status --recursive` is read **first**. Any of these is a gap: an uninitialised,
conflicted, drifted (`+`) or missing-commit submodule; an unknown flag; an unparseable status line; a
failing status command; a path containing a newline; a path named by two status lines.

A gap ⇒ exit **9** `REFUSED-TOPOLOGY`, nothing runs, unless `--allow-topology-gaps`, in which case
the run proceeds and ends `PARTIAL-TOPOLOGY` (exit 8).

## 6. Identity

Every run prints, stores in every record, and puts in every RESULT line:
`head=<sha12> subs=<hash> dirty=<clean|hash|unknown>`. A non-empty `git status` (root or any
submodule, untracked included) ends the run `PARTIAL-DIRTY-TREE` (exit 10), never PASS-FULL. The
identity is re-checked **before every unit** and at the end; any change stops the run and ends FAIL.

## 7. Verdicts

| Verdict | Meaning |
| --- | --- |
| `PASS` | the unit's own output agrees it passed |
| `FAIL` | a real failure |
| `SKIP(reason)` | the unit printed `SKIP reason=<code>` as its last non-empty line and exited 77 |
| `TIMEOUT` | the runner's own timer fired |
| `ERROR` | a 124/137/signal death, an unparsable result, an over-cap log, or an inconsistent summary |
| `SKIPPED-heavy` | tier `heavy` and `--include-heavy` absent (or dropped by a `--quick` runner) |
| `NOT-RUN` | planned but not executed (`--only`, interruption) |

`rc 77` is the **only** way to be a SKIP. Any other non-zero status is FAIL. The runner does not
police the reason code — the unit validates it against the closed §11.4.69 set and must carry its own
self-check proving a skip never hides a real failure.

Topology-absent units report SKIP with a code from the closed set `geo_restricted`,
`operator_attended`, `hardware_not_present`, `topology_unsupported`, `network_unreachable_external`,
`feature_disabled_by_config`, `artifact_not_yet_built` — never FAIL. A FAIL there would make a green
full suite impossible on a clean host and would train people to ignore red.

### 7.1 The rc-0 verdict parser

`specific`: for a unit that exits 0, the runner parses the last 12 non-empty **display** lines (CR
overwrites, ANSI CSI/OSC and control bytes removed) and classifies each by grammar — summary (a whole
line covered by counter items, status words, filler, a label, a trailing comment), TAP `not ok`,
headed failure (`RESULT|VERDICT|SUMMARY|STATUS|OVERALL|RUN_ALL|TOTAL` with a fail word), fail signal
(any other fail word), description.

Then: TAP or headed failure ⇒ FAIL. Otherwise the **last** summary decides: `failed>0`, `NOT ok N>0`
or a FAIL word ⇒ FAIL. A disagreeing earlier summary, or a fail signal after the last summary ⇒
ERROR. Zero tests, or inconsistent counts ⇒ ERROR. Only skips ⇒ SKIP. No summary and no fail signal ⇒
PASS with `verdict_source=exit-code-only` (counted and named, so you can see how much of your suite is
trusting the exit status alone).

Crash text (`AssertionError`, `Segmentation fault`, `command not found`, `core dumped`, `Permission
denied`, `Killed`) is a fail signal, including when a CR progress update painted over it. A fail word
never yields PASS.

### 7.2 Go units

A `go-test` unit **always** runs. A FAIL whose complete output is inside the closed "needs network"
grammar (`go: downloading`, `module lookup disabled by GOPROXY=off`, `[setup failed]`, `ok`, `no test
files`), with no `vendor/` and the runner's `GOPROXY=off GOFLAGS=-mod=readonly`, is SKIP
`network_unreachable_external` with `verdict_source go-test-output`. Any other line — a test failure,
a missing `go.sum` entry, `go.mod requires go >=` — keeps it FAIL.

## 8. Isolation

Each unit runs under `nice -n 15 ionice -c3`, in its **own session**, with stdin `/dev/null`, a clean
environment (only `PATH LANG LC_ALL LC_CTYPE TERM USER LOGNAME TZ`, plus `--env-extra NAMEs`), a fresh
`HOME`/`TMPDIR`/`XDG_*` per unit and a per-unit token. Leaked token-holding processes are killed and
counted. Process-group signals assert `pgid > 1` (§11.4.263). Per-unit directories are removed with
`safe_rm_rf` (§11.4.287).

## 9. Results, resume, determinism

`<out>/results.jsonl`, schema `fsr/4`, hash-chained and sequence-numbered; one log per record; an
exclusive lock on `<out>/.lock`. A chain break is exit 2; a torn last line is dropped with a WARN.

The reuse key is: the unit's structure path + args, the HEAD sha, the tree hash (status, diff,
untracked, submodule status+diff recursive, ignored files of the root except `__pycache__`, `*.pyc`,
`.pytest_cache`, `qa-results/`), the runner hash, and the context hash (manifest + known table +
excluded lock bytes).

Two records of one key that disagree ⇒ `NONDETERMINISTIC`, worst verdict counts, and **a resume never
upgrades** a verdict. This is the §11.4.50 determinism rule expressed in the runner: a flaky unit
cannot be laundered into a PASS by re-running it.

Honest limit, stated in the wrapper: the chain has no external anchor, so a forged record with a
recomputed chain is not detected (§11.4.268(C)).

## 10. Exit codes and RESULT lines

| Exit | RESULT | Meaning |
| --- | --- | --- |
| 0 | `PASS-FULL` | every unit run, none skipped, nothing unexplained, no known failure |
| 1 | `FAIL` | unexplained FAIL/TIMEOUT/ERROR/NONDETERMINISTIC, or tree/identity changed |
| 2 | — | usage, configuration, results-integrity or lock error |
| 3 | `MANIFEST-MISMATCH` | census/manifest/rule/excluded-lock problem, blind census, failed needle |
| 4 | `PARTIAL-NOT-RUN` | some units not run (`--only`, interrupted) |
| 5 | `PARTIAL-DEFAULT-SET` | default set clean, heavy units not run |
| 6 | `PARTIAL-SKIPS` | nothing failed but at least one unit SKIPPED |
| 7 | `PASS-FULL-WITH-KNOWN` | every unit run, no skips, every failure matched a known row |
| 8 | `PARTIAL-TOPOLOGY` | ran with submodule gaps (`--allow-topology-gaps`) |
| 9 | `REFUSED-TOPOLOGY` | submodule gaps, no flag; nothing ran |
| 10 | `PARTIAL-DIRTY-TREE` | tree differs from HEAD / recorded submodule commits |
| 11 | `PARTIAL-EXCLUSIONS-UNACCEPTED` | excluded set last accepted by a non-rostered id |
| 13 | `PASS-FULL-WITH-TOPOLOGY-GAPS` (recorded by `release_all.sh` as rc 13, only against the committed map) | every unit run; every SKIP unit is a member on `config/full_suite_topology_skips.tsv` with its reported reason (rows: path, closed §11.4.69 reason, evidence, tracked id); gaps printed as `TOPOLOGY-SKIP` lines and listed in the release changelog; any unmapped SKIP stays exit 6 |

Exits 4, 5, 6, 8, 10 and 11 end with the runner's own phrase "-- not a section 11.4.40 full retest". Treat
that phrase as part of the contract: it is printed so that a partial run cannot be quoted as a full
retest.

## 11. Usage

```
run_full_suite.sh [--root DIR] [--out DIR] [--timeout SEC] [--include-heavy]
                  [--known FILE] [--manifest FILE] [--rerun-nonpass] [--only REGEX]
                  [--log-cap-mb N] [--env-extra NAME]... [--list] [--allow-topology-gaps]
                  [--verify-manifest [--accept-excluded-change WHO]] [--sync-guide]
                  [--generate-manifest [--write]] [--check-known-open [--known FILE] [--db FILE]]
```

`--timeout` is a positive integer number of seconds per unit (default 900; `run_all` and Go units get
2×). `config/full_suite_unit_timeouts.tsv` may raise (never lower) the timer of named entry units; see the guide section "Unit timeouts". Output defaults to `${XDG_CACHE_HOME:-$HOME/.cache}/full_suite_runner/<repo>-<sha12>-<tree12>`;
an `--out` **inside** the repository is refused. Scratch for per-unit homes is `$FULL_SUITE_TMPDIR`,
else `$TMPDIR`, else `/tmp`.

`--check-known-open [--db FILE]` exits 1 naming a known-failure row whose tracked item is closed or
unknown in the workable-items DB (default `docs/workable_items.db`), and 2 when that DB is absent or
empty.

## 12. Known failures table

`config/full_suite_known_failures.tsv`: exact path + signature, recomputed at every report from the
current table and the log (sha256 checked). The signature `reason:<code>+tracked` additionally
requires every `[tracked <id>]` token in the log to name the row's own id, at least one of them.

## 13. Regenerating the manifest after adding a test

```
bash scripts/run_full_suite.sh --generate-manifest --write
bash scripts/run_full_suite.sh --sync-guide
git diff config/full_suite_manifest.tsv docs/guides/full_suite_runner_guide.md
```

Existing rows are kept; a new helper-like file gets an `UNREVIEWED` excluded row that a human must
give a reason to. When the census has a problem the command names it, prints
`RESULT: MANIFEST-NOT-GENERATED` and exits 3 **without** writing — a manifest never silently leaves a
census file out.

## 14. Related documents

| Document | Why |
| --- | --- |
| [Full-suite guide](../guides/full_suite_runner_guide.md) | the operational document: census block, exclusion notes, topology preparation |
| [Full-suite FAQ](../faq/full_suite_runner_faq.md) | exit 8/9/10/11 meaning, "why is my test not in the census", SKIP vs FAIL |
| [`docs/scripts/run_full_suite.md`](../scripts/run_full_suite.md) | per-script companion guide (§11.4.18) |
| `Constitution.md` §11.4.40 | the mandate |
