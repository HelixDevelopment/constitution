# v76 — Exhaustive Risk Audit: weak spots, danger zones, and gaps no gate catches

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T12:00:00Z |
| Status | active |
| Machine index | [`risk.tsv`](risk.tsv) (severity · file · line · class · issue · fix) |

## Table of contents

- [0. What this audit is, and what it is not](#0-what-this-audit-is-and-what-it-is-not)
- [1. Method and instruments (with their honest limits)](#1-method-and-instruments-with-their-honest-limits)
- [2. Finding taxonomy](#2-finding-taxonomy)
- [3. Findings, ranked by severity](#3-findings-ranked-by-severity)
  - [R-01 CRITICAL — the default full-suite run executes the mutation proof for 1 of 353 gates](#r-01-critical--the-default-full-suite-run-executes-the-mutation-proof-for-1-of-353-gates)
  - [R-02 CRITICAL — the known-failures table matches on a bare substring](#r-02-critical--the-known-failures-table-matches-on-a-bare-substring)
  - [R-03 HIGH — the gate-wiring check is permanently blind in this tree](#r-03-high--the-gate-wiring-check-is-permanently-blind-in-this-tree)
  - [R-04 HIGH — the named-gate ratchet buckets 302 of 420 deferrals onto two ids](#r-04-high--the-named-gate-ratchet-buckets-302-of-420-deferrals-onto-two-ids)
  - [R-05 HIGH — the excluded set accepts itself and only grows](#r-05-high--the-excluded-set-accepts-itself-and-only-grows)
  - [R-06 HIGH — one ambient variable unlocks verdict-affecting overrides in 103 gates](#r-06-high--one-ambient-variable-unlocks-verdict-affecting-overrides-in-103-gates)
  - [R-07 MEDIUM — the §11.4.40 heavy retest is opt-in and the default tag path skips it](#r-07-medium--the-11440-heavy-retest-is-opt-in-and-the-default-tag-path-skips-it)
  - [R-08 MEDIUM — mtime is a proxy for content in 17 freshness gates](#r-08-medium--mtime-is-a-proxy-for-content-in-17-freshness-gates)
  - [R-09 MEDIUM — shellcheck lints touched files only, so 643 findings are unmeasured](#r-09-medium--shellcheck-lints-touched-files-only-so-643-findings-are-unmeasured)
  - [R-10 MEDIUM — §11.4.287(B)'s safe_rm_rf mandate is unenforced](#r-10-medium--114287bs-safe_rm_rf-mandate-is-unenforced)
  - [R-11 MEDIUM — `$?` read inside a condition (SC2319, 110 sites)](#r-11-medium--read-inside-a-condition-sc2319-110-sites)
  - [R-12 MEDIUM — the same status defect inside the temp-dir harness itself](#r-12-medium--the-same-status-defect-inside-the-temp-dir-harness-itself)
  - [R-13 LOW — 132 allowlist rows authorise ambient reads with no ratchet](#r-13-low--132-allowlist-rows-authorise-ambient-reads-with-no-ratchet)
  - [R-14 LOW — the mtime needle cannot be built on a coarse-granularity filesystem](#r-14-low--the-mtime-needle-cannot-be-built-on-a-coarse-granularity-filesystem)
- [4. Axes measured and found CLEAN (negative results, with the instrument)](#4-axes-measured-and-found-clean-negative-results-with-the-instrument)
- [5. The systemic pattern](#5-the-systemic-pattern)
- [6. Remediation order](#6-remediation-order)
- [7. Reproduction](#7-reproduction)

## 0. What this audit is, and what it is not

An adversarial read of the corpus at `HEAD a1aaee5e`: thinking like an attacker (what is the cheapest
artefact I can edit to turn a red gate green?) and like a tired maintainer (what will silently rot
first?). The deliverable is **findings only**. Nothing here was fixed; no production file outside this
document and its TSV was touched.

The priority, as commissioned, is **what no gate currently catches**. Each finding therefore carries a
`GATE STATUS` line: `caught` (an existing gate refuses it), `partial` (a gate refuses part of it), or
**`NOT CAUGHT`** — the real gaps. Findings that a gate already catches are kept only where the catch is
itself weak, and are labelled as such.

## 1. Method and instruments (with their honest limits)

| Axis | Instrument used | Honest limit |
| --- | --- | --- |
| Shell anti-patterns | `shellcheck --norc -e SC1090,SC1091 -f gcc -S warning` over every `scripts/**/*.sh` (1502 files) + `-S info` over `scripts/lib` + `scripts/gates` | shellcheck is a linter, not a flow analyser; it cannot see a command assembled at run time |
| Destructive deletes | `grep` census of `rm -rf`/`rm -fr`, then a scripted intersection with unguarded `mktemp -d` assignments | a text census; it cannot see a path built by a helper function |
| Verdict surrender | `grep` census of `\|\| true`, `set +e`, `$?`-in-condition (SC2319), plus reading the runner's verdict table | density is not defect: every hit was read before being reported, and hits that proved benign were dropped |
| Artefact-manipulable PASS | reading every committed registry/baseline/acceptance file under `config/` and `scripts/gates/*.tsv`, then running the gate that owns it | a registry can hide a real decision; the audit can only show the *channel*, not every use |
| Circular checks | reading every gate that offers a `--write`/`--fix`/`--accept` mode | did not exhaustively trace every read/write pair |
| Locks and races | reading `scripts/lib/heavy_suite_slot.sh`, `scripts/lib/tmp_run_dir.sh`, the lock/stale-reap gates; census of age-based reaping | no live contention test was run |
| Credentials | `grep` for credential-shaped values reaching `echo`/`printf`/`set -x`; grepped for existing credential-hygiene gates | text-level only |
| Time-based flake | census of `sleep`-then-assert shapes in gates (8) and tests (282) | no repeat-run flake measurement |

Two instrument-honesty notes, in the spirit of §11.4.273:

1. Every "0 found" negative result in §4 was produced by the **same** instrument that produced the
   positive results in §3 (e.g. the `rm -rf` census found 1147 sites, so it demonstrably sees `rm -rf`
   text before its zero on unquoted-variable deletes is believed).
2. Two candidate findings were **dropped** after reading the code rather than reported:
   `eval "$CFG_ENV"` in `scripts/feature/schedule_feature_research.sh:215` (its value is built by the
   script itself with `shlex.quote`, so the eval is of quoted data) and `eval "$cmd"` in
   `scripts/extensions/probe_bridge_layers.sh:127` (the commands are script literals, not external
   input). Reporting either as injection would have been a finding-shaped bluff.

## 2. Finding taxonomy

- `coverage-by-artifact` — the *set of things that run* is decided by a committed table, so editing the
  table shrinks the run without any gate noticing.
- `pass-by-artifact` — a PASS/known/waived verdict is decided by committed data whose selector is too
  weak to be specific.
- `blind-instrument` — the check exists and always refuses/degenerates, so it has never actually
  measured anything in this tree.
- `ratchet-bucket` — a monotone-ratchet obligation is satisfied by bulk-appending to a catch-all id.
- `self-accept-growth` — a pin that the producer can re-accept for itself, which only grows.
- `ambient-unlock` — one environment variable re-opens many guarded decisions at once.
- `opt-in-proof` — the deepest proof is a flag, and its absence degrades a label rather than refusing.
- `proxy-metric` — the measured quantity is not the condition claimed (§11.4.201(9)).
- `scope-gap` — the check's coverage is narrower than the property it is believed to prove.
- `unenforced-mandate` — an anchor mandates a control whose enforcing gate is explicitly owed.
- `swallowed-status` — a status read that does not carry the command's status.

## 3. Findings, ranked by severity

### R-01 CRITICAL — the default full-suite run executes the mutation proof for 1 of 353 gates

**Positions.** `config/full_suite_manifest.tsv:9` (tier semantics, documented at
`scripts/full_suite/run_full_suite.py:1769`); `scripts/full_suite/run_full_suite.py:5232-5236` (the
PARTIAL-DEFAULT-SET verdict); the growth evidence is commit `741277cb`.

**Pattern.** The manifest's `tier` column decides what the default run executes: `heavy` rows run
**only** with `--include-heavy`. Measured at HEAD:

| Row class | Count |
| --- | --- |
| `entry` + `heavy` | 433 |
| `member` + `heavy` | 75 |
| `entry` + `default` | 293 |
| `member` + `default` | 370 |
| `excluded` | 100 |
| `fixture` | 148 |

(1419 rows total; 508 units are `heavy`, i.e. absent from the default run.)

For every `scripts/gates/*` row the manifest holds (377 rows, of which 353 are the `*_mutation_test.sh`
files that are the §1.1 paired evidence for a gate and 24 are non-mutation gate rows):

| Class + tier | Rows |
| --- | --- |
| `entry` + `heavy` | 344 |
| `entry` + `default` | 11 |
| `member` + `heavy` | 8 |
| `excluded` | 13 |
| `fixture` | 1 |

Measured on the mutation files themselves: **352 of the 353 gate mutation tests are `heavy`; exactly 1
is `default`.** So a default run executes the *mutation proof* for **1 gate out of 353** — the §1.1
paired evidence for 352 gates is not run at all. (Only 19 of the 367 non-mutation gate scripts have a
manifest row of their own; a gate is exercised *through* its mutation test, which is exactly why the
tier of the mutation rows decides whether a gate is exercised.) The heavy tier grew
**394 → 507** in a single commit (`741277cb`, "+124 unregistered tests"), i.e. the most recent large
manifest change moved roughly a quarter of the suite out of the default run.

**Why it is dangerous.** This is the "proof surface that is not run" failure mode at the largest scale
in the corpus: a maintainer who needs a red mutation test to stop blocking a build has a legitimate,
unremarkable edit available — add it to the `heavy` tier (the most recent commit on the manifest is
exactly that operation, justified by a measured 413 s). Nothing notices. `grep -rn 'include-heavy'
scripts/gates/*.sh` returns **nothing**: no gate references the flag, so no gate can require its use.

**GATE STATUS: NOT CAUGHT.** `CM-FULL-SUITE-MANIFEST-COMPLETE` (`scripts/gates/cm_full_suite_manifest_complete.sh`)
validates that every census file has exactly one row, that excluded rows are reasoned and pinned, and
that the excluded lock is accepted — it says nothing about the tier distribution and nothing about
`--include-heavy`.

**Fix.**
1. Add a tier ratchet: the `heavy` count may not increase without a per-row `tier_decision:` field
   naming a measured cost (the current commit's 413 s measurement is the right *form*) and a tracked
   item; the count is monotone non-increasing per wave.
2. Require any release/tag claim to cite a `PASS-FULL` (exit 0) artefact produced by a `--include-heavy`
   run — see R-07, which is the same gap seen from the release side.
3. Make the §1.1 mutation-proof tier exempt from demotion: a mutation test may not be `heavy` unless
   its measured cost exceeds a declared ceiling.

### R-02 CRITICAL — the known-failures table matches on a bare substring

**Positions.** `scripts/full_suite/run_full_suite.py:4496-4519` (`match_known`), specifically
`4515: elif sig in logtext:`; table `config/full_suite_known_failures.tsv` (2 rows today).

**Pattern.** A `FAIL`/`TIMEOUT`/`ERROR` unit becomes **KNOWN** — and therefore does not make the exit
status non-zero (verdict `PASS-FULL-WITH-KNOWN`, exit 7) — when the row's path equals the unit's path
**exactly** and either the row's signature is `reason:<code>` or

```python
elif sig in logtext:          # run_full_suite.py:4515
    return tid
```

a **bare substring** of the unit's log. There is no minimum length, no character class and no entropy
requirement. A row whose signature is `e` makes every failure of that path KNOWN.

**Why it is dangerous.** The unit's own log is text the unit produces: any failure message contains
common letters, so the selector is satisfiable by accident as well as on purpose. The `reason:` forms
are well designed (the `reason:rc_3+tracked` variant even pins the tracked id); the substring form is
the hole. The table is the *only* sanctioned way the corpus lets a red unit not fail a run, which makes
it the highest-value artefact to weaken.

**GATE STATUS: NOT CAUGHT.** `grep -rln 'full_suite_known_failures' scripts/` returns only
`scripts/run_full_suite.sh`, the runner and its `.pyc`; **no gate reads this table.** The runner checks
only that the four columns are non-empty.

**Fix.**
1. Require signatures of ≥ 12 non-blank characters from a restricted alphabet, containing at least one
   digit or a path-like token, and reject a signature that is a prefix of another row's signature for
   the same path.
2. Prefer, and for new rows require, `reason:<code>[+tracked]` — the machine-comparable form.
3. Add the missing gate: every row's tracked id resolves in the workable-items DB, is still open
   (`--check-known-open` exists in the runner and should be a gate), and each row carries an expiry.

### R-03 HIGH — the gate-wiring check is permanently blind in this tree

**Positions.** `scripts/gates/wiring_seam_files.tsv:1` (registry), consumed at
`scripts/gates/cm_unreferenced_gate_bound_or_retired.sh:194`; reproduced by running the gate.

**Pattern.** The gate proves that every gate file is reachable from a **seam that can refuse** — a
runner, a commit hook, a pre-build sweep. Its seam registry is declared as consumer DATA
(`<seam-id>\t<path-relative-to-consumer-root>`) and lists, among others,
`device/rockchip/rk3588/tests/pre_build_verification.sh`, `scripts/commit_all.sh`,
`scripts/git_hooks/pre-commit`, `constitution/scripts/post_update_hook.sh`. **None of those paths exist
in this repository.** Running the gate at HEAD:

```
REFUSE: store_UNREADABLE — declared seam file(s) unreadable: device/rockchip/rk3588/tests/pre_build_verification.sh
scripts/commit_all.sh scripts/git_hooks/pre-commit ... — a seam that cannot be read cannot be shown to
reference anything, and treating that as 'no reference' would convert an instrument failure into findings
against every gate
```

The refusal is the **correct** fail-closed behaviour (§11.4.201(4)) — and it is also why the property has
never been measured here: in the repository that owns the check, every invocation ends at
`store_UNREADABLE`. The registry's own header records the other half of the problem: *"Exactly ONE gate
is referenced from a non-comment line of any file below: cm_multitrack_engine_in_constitution.sh."*

**Why it is dangerous.** A blind instrument is indistinguishable from a clean one at the dashboard
level, and `PARTIAL`/`BLIND` verdicts are exactly what §11.4.135 says must enter the release decision.
Here, the check that would prove "no gate is orphaned" is itself orphaned.

**GATE STATUS: partial — it refuses (fail-closed) but has never validated anything in this tree.**
No gate ratchets the number of permanently-BLIND gates.

**Fix.**
1. Ship this repository's own `wiring_seam_files.tsv` naming its real executable seams
   (`scripts/run_full_suite.sh`, `scripts/post_update_hook.sh`, `scripts/verify-all-constitution-rules.sh`,
   `scripts/hooks/*`), keeping the consumer file as a separate DATA file.
2. Make BLIND a first-class, counted verdict in the sweep artefact, and add a ratchet on the count of
   gates whose latest verdict is BLIND/UNREADABLE, so a permanently blind gate is itself a finding.

### R-04 HIGH — the named-gate ratchet buckets 302 of 420 deferrals onto two ids

**Positions.** `scripts/gates/gate_ledger_deferrals.tsv` (801 lines), `docs/owed_gate_implementations.md:96-97`
and `:1362`, gate `scripts/gates/cm_gate_ledger_ratchet.sh`.

**Pattern.** Running the ratchet at HEAD (read-only):

```
CM-GATE-LEDGER-RATCHET: corpus read ... unimplemented=18 baseline=0 fails=1
LEDGER-FAIL: ratchet violated — unimplemented=18 exceeds checked-in baseline=0
```

and the disposition census: **322 IMPLEMENTED, 420 DEFERRED**, of which

| Deferral id | Gates deferred to it |
| --- | --- |
| `OWED-GATE-192` ("named gates with no executable seam") | 175 |
| `OWED-GATE-191` ("§11.4.* propagation gates with no generated wrapper") | 127 |
| every other id | 1 each (118 rows) |

**Why it is dangerous.** §11.4.227(A)'s ratchet has exactly one brake: a named gate must be
*implemented* or carry a *registered deferral against a tracked item*. Two tracked items absorb 72 % of
the deferrals, so the brake is a formality — a new gate name is silenced by appending one line pointing
at a bucket. The owed doc says so itself: *"deliberately NOT piled onto OWED-GATE-191/OWED-GATE-192,
which already carry 402 of the 584 rows."* The corpus is **currently non-compliant**: 18 gate names have
neither an implementation nor a deferral.

**GATE STATUS: caught, and currently red** — `CM-GATE-LEDGER-RATCHET` fails. The *structural* weakness
(bucketing) is caught by no gate.

**Fix.**
1. Enforce one deferral row per gate name with its own tracked item; refuse a bucket id for a *new*
   name (grandfather the existing rows into the ratchet baseline).
2. Take the live 18 to zero (they are the ratchet's own reason for being).
3. Ratchet per bucket: `OWED-GATE-191`/`192` counts may only fall, with the fall recorded in the wave
   note the doc already keeps.

### R-05 HIGH — the excluded set accepts itself and only grows

**Positions.** `config/full_suite_excluded.lock:4` (first acceptance), writer
`scripts/full_suite/run_full_suite.py:2723` (accept-line regex) and `:2905` (append), reader `:5183`.

**Pattern.** The manifest's `excluded` rows (100 today) are "pinned" by acceptance lines the producer
appends when it runs `--verify-manifest --accept-excluded-change WHO`:

```
# accepted 2026-11-04T10:49:41Z accepted_by=fsr-r4-author (pending independent review) set=d5134c8195764ed3 rows=44
```

`WHO` is free text (`accepted_by=(\S+)`); the first line in the file records an author accepting its own
change *"pending independent review"*. Seventeen acceptances took the excluded set from **44 rows to 66
rows in ten days** (the lock also records `rows=52, 53, 55, 58, 62, 66`).

**Why it is dangerous.** Removing a test from the run and re-accepting the pin is a two-command
operation available to the same agent that wrote the change; the only gate in the way
(`CM-FULL-SUITE-MANIFEST-COMPLETE`) checks that the set *is accepted*, not that it *should be accepted*
or that it is not growing.

**GATE STATUS: partial** — an unrostered id ends the run `PARTIAL-EXCLUSIONS-UNACCEPTED` (exit 11); the
roster check is identity-only, and nothing bounds the count.

**Fix.**
1. Ratchet the excluded count: it may not increase without a tracked item per new row and a written
   reason that a reviewer can falsify (the manifest already demands `reason: <category>: <why>`).
2. Drop the free-text field: the acceptance line should carry the rostered identity **and** a
   reference to the tracked item; refuse a parenthetical qualifier.
3. Surface the excluded count in the release artefact next to the PASS verdict (it is listed in
   `summary.txt`; the release entry should state the number).

### R-06 HIGH — one ambient variable unlocks verdict-affecting overrides in 103 gates

**Positions.** `scripts/lib/gate_env_override.sh:25-30` (documented boundary (a)), the helper body
`cm_gate_env_set`; usage census: 103 gate scripts source it, 122 files reference `HELIX_TEST_MODE`.

**Pattern.** The helper is genuinely well built: a stray `FOO_EXCLUDE=` cannot change a verdict, because
every verdict-affecting variable goes through `cm_gate_env_set`. But the escape it documents is a single
global:

> `(a) HELIX_TEST_MODE=1 is the ONLY real barrier. It is itself an ambient variable: a shell that
> exports HELIX_TEST_MODE=1 re-opens every guarded override (value kind entirely, path kind for
> temp/test-root paths).`

Under `HELIX_TEST_MODE=1`, a `kind=value` override is honoured unconditionally and a `kind=path` override
is honoured for anything under `$TMPDIR`. Overrides are announced on **stderr** and collected in
`CM_GATE_OVERRIDES_HONOURED`, which a gate *may* print.

**Why it is dangerous.** The threat model is stated honestly — "an actor who sets the test switch on
purpose" is out of scope — but a tired maintainer is not an actor in that sense: one `export
HELIX_TEST_MODE=1` left in an interactive shell, a CI environment, a `.envrc`, or a wrapper script run
later turns 103 gates permissive at once, and the only trace is a stderr line in a multi-thousand-line
log. `grep -rn 'HELIX_TEST_MODE' scripts/gates/*.sh` shows the switch only in **comments** — no gate
asserts it is unset.

**GATE STATUS: NOT CAUGHT** (the switch itself is documented; nothing refuses its use).

**Fix.**
1. Add a verdict-level assertion: a gate that honoured an override should not emit a plain `PASS`; it
   should emit `PASS-UNDER-OVERRIDE` (distinct word, distinct exit code) so a run summary cannot read it
   as a clean pass. The runner already knows how to render a distinct word (§11.4.236's vocabulary).
2. Have the release seam refuse a retest artefact that contains any honoured override.
3. Add the check that refuses a pre-build/release invocation when `HELIX_TEST_MODE=1` is set without an
   explicit `--test-mode` flag.

### R-07 MEDIUM — the §11.4.40 heavy retest is opt-in and the default tag path skips it

**Positions.** `scripts/release/release_all.sh:18-31` (the flag contract), `:400`
(`record_retest_pass` — *"called ONLY after run_full_suite.sh --include-heavy exited 0"*).

**Pattern.** `--with-retest` runs the heavy retest and records
`docs/qa/release-evidence/retest-latest.json`; `--production` (a CLAIM label) refuses without that
record **and** a human manual-QA record. But `--prerelease` is the **default**, and the header states the
prerelease label is *"the honest label whenever the retest or the manual QA is not recorded"*. So the
default path tags a tree whose heaviest suites (508 units, R-01) have never run, and the consequence is
a label, not a refusal.

**Why it is dangerous.** It is the same gap as R-01 from the release side: the corpus's deepest proof is
reachable only when someone remembers to opt in, and forgetting is a labelling event rather than a
blocking one. A tag is the artefact downstream consumers trust.

**GATE STATUS: partial** — the retest record is *required* for `--production`; no gate requires a retest
record for a tag of any class.

**Fix.** Refuse a tag of any class without a retest record naming the tagged commit, or make
`--prerelease` a non-tagging mode that produces an artefact without a version tag. If the intent is that
prereleases may ship unretested, state that in the anchor and make the changelog carry the heavy-unit
count that did not run.

### R-08 MEDIUM — mtime is a proxy for content in 17 freshness gates

**Positions.** `scripts/gates/cm_readme_export_sync.sh:16` (`each export's mtime is ≥ the Markdown's
mtime`), plus 16 further gates using `stat -c %Y`/`stat -f %m`.

**Pattern.** Freshness of a derived document (`.html`, `.pdf`, `Issues_Summary.md`, `Fixed_Summary.md`,
`README` exports, doc-link tables) is decided by comparing mtimes. On a fresh clone every file carries
the checkout's mtime, so `mtime(export) >= mtime(source)` is satisfied by ties in whichever order the
checkout wrote the tree — while the export bytes can be arbitrarily stale. The gate's own needle
(`needle.a`/`needle.b`) proves only that the *reader* can distinguish two distinct mtimes; it cannot
prove that the pair under test is distinguishable.

**Why it is dangerous.** This is the §11.4.201(9) field-identity class: an occupancy/ordering proxy
standing in for the claimed property ("the export reflects the source"). It fails open in the direction
that matters — a stale export that was touched after its source reads fresh — and it fails closed on a
coarse-granularity filesystem (R-14).

**GATE STATUS: NOT CAUGHT** (the family is anchor-mandated — §11.4.59 literally specifies mtime parity —
so the fix is additive, not a contradiction of the anchor).

**Fix.** Add a content assertion beside the mtime check: re-render into a temp file and compare bytes
(the renderers exist in `scripts/testing/` and `scripts/render/`), or store a digest of the last render
in the artefact and compare hashes. Keep mtime as the fast pre-check.

### R-09 MEDIUM — shellcheck lints touched files only, so 643 findings are unmeasured

**Positions.** `scripts/fastcycle/review/precheck_pack.sh:19-23` (scope), `:52-66` (exception contract).

**Pattern.** *"The shellcheck check is WHOLE-FILE STRICT with a SEVERITY FLOOR ('touch a file, own its
shellcheck findings'): every shell script the batch touches …"*. The exception machinery around it is
excellent (canonical path only in a bound run, monotone ratchet on pins, parity oracle against
directive-smuggling, residual list R1-R8). What no gate measures is the **untouched corpus**. A full
sweep at HEAD produced **643 findings at `-S warning`** across `scripts/**/*.sh`:

| Code | Count | Nature |
| --- | --- | --- |
| SC2034 | 193 | unused variable |
| SC1007 | 112 | empty assignment (`VAR= cmd`) |
| SC2319 | 110 | `$?` referenced inside a condition (see R-11) |
| SC2128 | 103 | array expanded without an index |
| SC2154 | 21 | variable referenced but not assigned |
| SC2010 | 14 | `ls \| grep` |
| others | 90 | mixed |

**Why it is dangerous.** Not a bluff — the residual is stated in the tool's own header. It is a
*coverage* risk: the corpus cannot claim "our shell is lint-clean" and, more importantly, a defect
introduced into a file nobody touches again is never looked at by any instrument.

**Fix.** A scheduled corpus-wide sweep with a monotone ratchet baseline (the pattern already used by
`config/custody_ratchet.tsv` and `config/oracle_ratchet_baseline.txt`), so the count can only fall and a
new finding in an old file is visible.

### R-10 MEDIUM — §11.4.287(B)'s safe_rm_rf mandate is unenforced

**Positions.** `Constitution.md:12745` (§11.4.287(B): *"Scripts that delete recursively MUST call
`safe_rm_rf` from `scripts/lib/safe_rm.sh` instead of a bare recursive delete"*); the anchor's own
closing note lists the lint as **owed**.

**Measured at HEAD:**

| Quantity | Count |
| --- | --- |
| `rm -rf`/`rm -fr` occurrences under `scripts/` | 1147 |
| files containing a recursive delete | 686 |
| files that reference `safe_rm_rf` | 80 |
| `rm -rf "$VAR"` sites without a `:?` guard | 504 |
| `rm -rf $VAR` (unquoted target) | **0** |
| `rm -rf $(…)` (command substitution target) | **0** |

**Why it is dangerous.** The dangerous *shape* the anchor was written for — an empty variable becoming a
root-relative path — has 504 live instances of the "unguarded variable" half. The `/`-suffixed half is
absent today (scripted intersection of unguarded `mktemp -d` with `rm -rf "$VAR/sub"`: **0**), so the
incident's exact shape is not present, but the mandate's control is unimplemented: nothing stops the
next script from writing `rm -rf "$T/../$x"`.

**GATE STATUS: NOT CAUGHT** — `safe_rm.sh` (with its 267-assertion test suite) and the guard hook exist;
the lint over shipped scripts is owed.

**Fix.** Implement the owed lint as a sweep check: a recursive delete whose target is a variable must
either route through `safe_rm_rf` or the variable must be expanded as `${VAR:?}`; allow a documented
literal-target exemption list (the 1147 sites are mostly `rm -rf "$TMP/sub"` in tests). Introduce it with
a ratchet baseline so adoption cannot stall at day one, and pair it with a §1.1 mutation.

### R-11 MEDIUM — `$?` read inside a condition (SC2319, 110 sites)

**Positions.** `scripts/gates/cm_label_sync_hooks.sh:116` (a gate); `scripts/lib/test_tmp_run_dir.sh:318,
321, 324, 358, 361, 385, 412, 418`; `scripts/hooks/test_label_sync_hooks.sh:680, 682, 765, 819`; 110
instances corpus-wide.

**Pattern.** `[ … ]; rc=$?` style reads where `$?` is the status of the *test*, not of the command whose
status was meant, or a `$?` consumed after an intervening expansion:

```
116:5: warning: This $? refers to a condition, not a command. Assign to a variable to avoid it being
overwritten. [SC2319]
```

**Why it is dangerous.** This is the exact class the corpus calls out in §11.4.273(5) and §11.4.201(12):
a status that is believed to carry a command's outcome but does not. In the two files above it sits
inside *verification* code (a gate and the temp-dir harness whose own exit status gates cleanup
correctness), which is the worst place for it.

**GATE STATUS: NOT CAUGHT** (shellcheck sees it only for touched files — R-09).

**Fix.** Assign `rc=$?` on its own line immediately after the command, then branch on `rc`; apply across
the 110 flagged sites, gate first, then the harnesses.

### R-12 MEDIUM — the same status defect inside the temp-dir harness itself

**Positions.** `scripts/lib/tmp_run_dir.sh:133, 156, 167`; `scripts/lib/test_tmp_run_dir.sh:318-418`.

**Pattern.** `set +e` plus `$?` reads in the exit-trap path of the one harness that guarantees temp
directory removal for the whole suite. The harness is carefully constructed (it registers, re-arms and
restores the caller's trap), which is precisely why a mis-read status in it is expensive: it decides
whether cleanup happened, and the cleanup is what protects the host workspace.

**GATE STATUS: partial** — the harness has its own 35 KB test file with S-cases; the SC2319 findings are
not among the asserted cases.

**Fix.** Capture the incoming status once (`rc=$?` first statement of the handler), pass it explicitly
through the flush function, and add the S-case that a non-zero incoming status survives cleanup
unchanged.

### R-13 LOW — 132 allowlist rows authorise ambient reads with no ratchet

**Positions.** `config/gate_env_allowlist.tsv` (147 lines, 132 data rows), consumed by
`scripts/gates/cm_gate_env_reads_allowlisted.sh` with the census in `scripts/gates/lib/gate_env_census.py`.

**Pattern.** Any ambient environment read by a gate that does not go through `cm_gate_env_set` must be
listed with a kind and a justification. The census is a static, text-level instrument (stated), and the
gate's job is completeness. Nothing bounds the list: adding a row is the way to make the census pass.

**Why it is dangerous.** Low on its own — each row is visible in review — but it is the same *channel*
as R-05 and R-04: the compliance artefact can be extended to satisfy the check.

**Fix.** Require a tracked item id and a ratchet on the row count, so the list can only shrink without a
reviewed justification.

### R-14 LOW — the mtime needle cannot be built on a coarse-granularity filesystem

**Positions.** `scripts/gates/cm_issues_summary_sync.sh:121`, `scripts/gates/cm_fixed_summary_sync.sh:115`,
`scripts/gates/cm_readme_export_sync.sh:98-118`.

**Pattern.** The needle writes `m1`, `sleep 1`, writes `m2`, then requires `mtime(m2) > mtime(m1)`; if it
cannot, the gate exits 2 BLIND. On a filesystem with 1 s or 2 s timestamp granularity (or an overlay
whose timestamps are set by the upper layer), the needle is unsatisfiable and the whole freshness family
degenerates to BLIND — fail-closed, but permanently unmeasured.

**GATE STATUS: partial** — it fails closed; the degeneracy itself is counted by no ratchet.

**Fix.** Build the needle with explicit timestamps (`touch -d @<t>` / `os.utime`) so distinct mtimes are
guaranteed regardless of granularity, or move the family to content parity (R-08).

## 4. Axes measured and found CLEAN (negative results, with the instrument)

Reported because a "clean" axis is evidence too, and because a future reader should not re-run these
blind.

| Axis | Result | Instrument |
| --- | --- | --- |
| Unquoted variables in destructive positions | **0** `rm -rf $X` sites; **0** `rm -rf $(…)` sites | the same census that found 1147 `rm -rf` occurrences — it demonstrably sees the shape before its zero is believed |
| Unquoted-variable lint density | **22** SC2086 across `scripts/lib` + `scripts/gates` at `-S info` | `shellcheck -S info` over 786 files |
| `mktemp -d` failure turning into a root path | **0** intersections of an unguarded `mktemp -d` with `rm -rf "$VAR/sub"` | scripted cross-file intersection (Python, 1502 files scanned) |
| Hardcoded absolute paths | **2**, both inside explanatory comments (`scripts/fastcycle/timing/fc_timer.sh:150`, `fc_timer_selftest.sh:30`) | `grep -rn '/home/\|/Users/'` over `scripts/` |
| Credentials reaching output | **no finding**; the corpus carries a purpose-built check (mutation case M17 in `scripts/gates/cm_upstream_parity_mutation_test.sh` asserts no credential appears in output) | `grep` for credential-shaped expansions into `echo`/`printf`, plus a census of credential-hygiene gates |
| Age-only lock reaping (§11.4.180 violation) | **no finding**; the three hits are comments describing the *fixed* behaviour (`scripts/codegraph/codegraph_safe.sh:19`, `codegraph_mcp.sh:14`, `setup.sh:47`); 108 `kill -0` liveness checks | `grep` for `find … -mmin`/age phrasing over lock code |
| `eval` of external input | **no finding** — the two suspicious sites eval script-local literals or `shlex.quote`d data (§1, instrument-honesty note 2) | reading both sites |
| Orphan gates (written, never invoked) | covered by a real gate — but see R-03: the covering instrument is blind in this tree | running `cm_unreferenced_gate_bound_or_retired.sh` |
| Gate → seam binding for `|| true` density | **271** `|| true` in non-mutation gates were sampled and read; no instance was found that converts a FAIL into a PASS. Recorded as a **review queue of 271 sites**, not as a finding | `grep` census + reading the samples that touched a verdict |

## 5. The systemic pattern

Four of the six highest findings share one shape: **the corpus's compliance artefacts are extensible by
the party they constrain.**

- `full_suite_manifest.tsv` — move a row to `heavy` or `excluded` (R-01).
- `full_suite_excluded.lock` — accept your own change (R-05).
- `full_suite_known_failures.tsv` — pick a short signature (R-02).
- `gate_ledger_deferrals.tsv` — append to `OWED-GATE-191/192` (R-04).
- `gate_env_allowlist.tsv` — add a row (R-13).
- `HELIX_TEST_MODE=1` — one export (R-06).

Where the corpus has solved this problem, it has solved it with a **ratchet plus a reviewed identity**
(`config/custody_ratchet.tsv`, `config/oracle_ratchet_baseline.txt`, `cm_full_suite_manifest_complete.sh`'s
excluded pin, `precheck_pack.sh`'s monotone exception ratchet). The gap is not a missing idea — it is
that the ratchet pattern was applied to some registries and not to the six above. That is the single
highest-leverage remediation: extend the existing pattern, do not invent a new one.

The second pattern is **instrument blindness presented as coverage** (R-03, R-09, R-14, and the SC2319
family R-11/R-12): a check that cannot see, or has never run, is indistinguishable from a check that
passed unless the sweep counts BLIND/degenerate verdicts as their own class.

## 6. Remediation order

1. **R-06** and **R-03** first: both are cheap, both are pure additions, and both stop an
   instrument-level false signal (an ambient unlock and a permanently blind gate).
2. **R-02** and **R-05**: the two artefact selectors that convert red into green; each is a
   few-line hardening in the runner plus one gate.
3. **R-01**/**R-07** as one change: a tier ratchet plus a retest-record requirement for any tag. This is
   the largest real coverage gap and the largest change.
4. **R-04**: pay the live 18 to zero first (the ratchet is red now), then cap bucketing.
5. **R-08**, **R-10**, **R-09**, **R-11**/**R-12**, **R-13**, **R-14**: content parity, the owed
   `safe_rm_rf` lint, the corpus shellcheck sweep, the SC2319 cleanup, the allowlist ratchet, the needle.

Every item needs its paired §1.1 mutation (§11.4.4(b)); nothing in this list is satisfied by a gate that
has not been observed refusing.

## 7. Reproduction

```bash
cd /home/milosvasic/Projects/constitution      # HEAD a1aaee5e

# R-01 — tier distribution and the gate-mutation split
awk -F'\t' '!/^#/ && NF>=6 {print $3"|"$4}' config/full_suite_manifest.tsv | sort | uniq -c
awk -F'\t' '$1 ~ /^scripts\/gates\// {print $3"|"$4}' config/full_suite_manifest.tsv | sort | uniq -c
grep -rln 'include-heavy' scripts/gates/*.sh | grep -v mutation     # -> no output
git log --format=%h -12 -- config/full_suite_manifest.tsv           # 741277cb is the +113 heavy commit

# R-02 — the substring selector and the absent gate
grep -n 'elif sig in logtext' scripts/full_suite/run_full_suite.py
grep -rln 'full_suite_known_failures' scripts/ | grep -v pycache

# R-03 — the wiring check is blind here
bash scripts/gates/cm_unreferenced_gate_bound_or_retired.sh; echo "rc=$?"   # store_UNREADABLE
cat scripts/gates/wiring_seam_files.tsv | head -20

# R-04 — the ledger ratchet (read-only) and the bucket census
bash scripts/gates/cm_gate_ledger_ratchet.sh 2>&1 | tail -3
bash scripts/gates/cm_gate_ledger_ratchet.sh 2>&1 | grep DEFERRED | awk -F'\t' '{print $3}' | sort | uniq -c | sort -rn | head

# R-05 — self-acceptance and growth
grep -c '^# accepted' config/full_suite_excluded.lock
head -8 config/full_suite_excluded.lock

# R-06 — the ambient unlock
sed -n '25,30p' scripts/lib/gate_env_override.sh
grep -rl 'gate_env_override.sh' scripts/ --include=*.sh | wc -l

# R-08 / R-14 — the mtime family
grep -rln 'stat -c\|%Y' scripts/gates/*.sh | grep -v mutation | wc -l
sed -n '110,124p' scripts/gates/cm_issues_summary_sync.sh

# R-09 / R-11 — the shellcheck census
find scripts -name '*.sh' -print0 | xargs -0 -P 8 -n 20 shellcheck --norc -e SC1090,SC1091 \
  -f gcc -S warning > /tmp/sc.txt 2>/dev/null; wc -l < /tmp/sc.txt
grep -o 'SC[0-9]\+' /tmp/sc.txt | sort | uniq -c | sort -rn | head

# R-10 — the safe_rm_rf census
grep -rn 'rm -rf\|rm -fr' --include=*.sh scripts/ | wc -l
grep -rl 'rm -rf' --include=*.sh scripts/ | wc -l
grep -rl 'safe_rm_rf' --include=*.sh scripts/ | wc -l
grep -rnE 'rm -(rf|fr) +"\$' --include=*.sh scripts/ | grep -v ':?' | wc -l

# R-13 — the allowlist
grep -cvE '^\s*(#|$)' config/gate_env_allowlist.tsv
```

**Instrument note for a future run.** The `shellcheck` invocation must use `-f gcc`; `-f gnu` is not a
supported format in 0.11.0 and returns no findings, which reads identically to a clean tree. That trap
was hit during this audit and is recorded so the next runner does not mistake it for a green result.
