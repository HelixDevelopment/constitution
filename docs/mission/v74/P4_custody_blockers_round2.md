# P4 custody — round 2: what closed, and the MEASURED blockers on the rest

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [1. What this round closed (three genuine pairs)](#1-what-this-round-closed-three-genuine-pairs)
- [2. Measured sweep progression](#2-measured-sweep-progression)
- [3. The blocker classes, each measured](#3-the-blocker-classes-each-measured)
- [4. Per-item blocker ledger](#4-per-item-blocker-ledger)
- [5. Honest boundary](#5-honest-boundary)

## 1. What this round closed (three genuine pairs)

Each pair was produced by `scripts/custody/record_custody_pairs.sh` at
`--evidence-class runtime`, driving `scripts/custody/probes/live_artifact_probe.sh`
against a live deployment target. The RED leg deploys `git show <prefix_ref>^:<subject>`;
the CTL leg deploys the working tree; GREEN runs the same guard three times.

| Item | Subject | `prefix_ref` | Guard | RED | GREEN |
| --- | --- | --- | --- | --- | --- |
| **CON-235** | `scripts/full_suite/run_full_suite.py` | `480f335c` | `con235_excl_lock_symlink_live.sh` | `red_rc=1`, fp `runtime:ebeb4dc3` | `green_rc=0x3`, fp `runtime:f1962fd9` |
| **CON-015** | `scripts/gates/lib/gate_env_census.py` | `e37aa4bd` | `con015_census_jq_indirection_live.sh` | `red_rc=1`, fp `runtime:16524bb0` | `green_rc=0x3`, fp `runtime:7bf3734c` |
| **CON-043** | `scripts/gates/cm_oracle_strategy_named_and_independent.sh` | `f8a45dba` | `con043_oracle_exclusions_nonregular_live.sh` | `red_rc=1`, fp `runtime:200a7929` | `green_rc=0x3`, fp `runtime:f94dc704` |

Each guard is two-sided by construction (§11.4.201(1)) — a control needle that
must pass in BOTH polarities sits beside the discriminating assertion, so a
broken harness cannot manufacture the RED:

- CON-235 — `C1` (a regular lock file is accepted and gains its `# accepted`
  line) passes pre-fix and post-fix; `L1`/`L2` (a symlinked and a dangling-symlink
  lock are refused, link and target untouched) fail pre-fix.
- CON-015 — `N0` (a plain jq program is reported) and `Q1`/`Q5`/`Q6` (a
  `python3 -c`, a `bash -c` and a generated non-jq script stay quiet) pass in both
  polarities; all eleven indirection shapes (`A1`…`A6`) are QUIET pre-fix and
  FIRE post-fix — measured directly: 10 of 15 observations failed on
  `e37aa4bd^`, 0 of 15 on the working tree.
- CON-043 — `N0` (a genuinely malformed list is still `BLIND`, rc 2) passes in
  both polarities; `L1` (`--exclusions /dev/null`) and `L2` (a directory) went
  `BLIND`/rc 2 pre-fix and are `SKIP`/rc 0 post-fix.

Guides (§11.4.18): `docs/scripts/con235_excl_lock_symlink_live.md`,
`docs/scripts/con015_census_jq_indirection_live.md`,
`docs/scripts/con043_oracle_exclusions_nonregular_live.md`. The §11.4.18 ratchet
did not grow: `CM-SCRIPT-DOCS-RATCHET` measured `current=72` before the three
guides and `current=70` after (the gate itself stays RED for pre-existing debt,
`baseline=19`).

## 2. Measured sweep progression

```text
before: CUSTODY: done=104 complete=43 evidence_only=0 incomplete=61 ratchet=50 new=11
after:  CUSTODY: done=104 complete=46 evidence_only=0 incomplete=58 ratchet=47 new=11
```

`new=11` is unchanged: the eleven un-ratcheted claims are untouched, so the
ratchet was not widened (§11.4.135(5)). The three closed items are reported
`SHRINKABLE` by the sweep and are **not** yet removed from
`config/custody_ratchet.tsv` — lowering the snapshot is a separate
`--write-baseline` act the orchestrator owns.

## 3. The blocker classes, each measured

Four classes account for every item this round did not close. Each was measured;
none is a guess.

### 3.1 Test-only fix, no behavioural difference (the dominant class)

For an item whose fix adds ROWS to a regression suite, the pre-fix artifact
passes on the fixed code, so a behavioural pair does not exist. The only honest
pair is a mutant-kill pair — and it needs the mutant applied to code from the
SAME revision as the deployed test. Measured on CON-218 (the cleanest specimen):

```text
current test + current census        -> rc=0  pass=7 fail=0      (26 s)
pre-fix test + current census        -> rc=1  pass=2 fail=2      (9 s)
   NOT ok mutant M3_stale_any_verdict: edit did not apply (blind)
   AssertionError: pattern count 0
```

The pre-fix test goes red because the census's classifier line changed in the
same commit (`CON-220`), **not** because the CON-218 case is load-bearing. A pair
built on it would be a RED for the wrong reason (§11.4.199 / §11.4.115(G)).
Expressing a self-consistent same-revision station is a **harness/schema gap**:
the deployment model deploys ONE subject and mirrors the CURRENT support tree.

### 3.2 The subject needs a real git work tree or a built artifact

- **CON-023** — measured: the subject builds its matrix fixture with
  `git ls-files` of `$src`. In a station that is not a repository both polarities
  report the same result (`53 passed, 32 failed`, the failures being
  `could not build the raw-… mutant … No such file`), i.e. the instrument is blind
  to the defect in this deployment model.
- **CON-313** — the guard is a Go test at mode `644`; the custody schema's L3
  requires an executable guard path, and running the engine's own suite means a
  Go module build (877 checks). Needs a built binary / an executable wrapper.
- **CON-171 / CON-637** — the codegraph patch machinery refuses the REUSED path
  unless a valid receipt from a real patched runner exists, and the anchors are
  verified against the real upstream bundle (`26624f73`: "the WRITER runner could
  not be built at all" before the re-derivation). Needs the built runner.
- **CON-636** — its own title names the requirement: a prepared DB/index.

### 3.3 Doc-only or config-only closure

Measured with `git show --name-only` on every commit whose message names the id:
the change set contains only `docs/`, `config/`, `*.md`, `*.html`, `*.pdf` or the
tracker DB — e.g. CON-631 (`ddd8ffaf`), CON-269 (`48c29a83` only), CON-271 and
CON-270 (no code commit names them), CON-399 (no commit names it at all).
There is no behaviour to grade, so a “guard” would grade prose — decoration.

### 3.4 No attributable fix commit (vehicle re-minting)

`git log --all --grep=<id>` returns only batch-landing merges (`d98a1794`,
`32a85e9a`) that touch dozens of unrelated subjects, so no single `prefix_ref`
can be attributed without guessing which merge member carried the fix — measured
for CON-096, CON-176, CON-009, CON-171, CON-252, CON-399, CON-008. CON-096 has a
second, independent blocker: its own reproduction record says the pre-fix shape
fails “1 of 4 runs”, i.e. a probabilistic RED, which §11.4.50 forbids in a guard.

### 3.5 Host-precondition blindness

**CON-211** — measured on this host:

```text
$ bash scripts/codegraph/codegraph_safe.sh --project <tmp> --patches default index
...
threads_used=635
min_thread_headroom=1024
codegraph_safe: host preflight FAILED — bulk index refused (§12.6 / §12.12)   (rc 6)
```

The host preflight refuses before `resolve_runner`, so the forwarded `--patches`
argument — the observable that carries the single-source-of-truth fix — cannot be
reached here, and the shim that would record it is never called. The only
reachable assertion is the argument grammar (`--patches default` accepted), which
would also pass on a pure doc change: decoration.

## 4. Per-item blocker ledger

| Item | Type | Class (§3) | Measured evidence |
| --- | --- | --- | --- |
| CON-016 | Task | 3.1 | Y1/Y2/Y3/Y4/D1 FIRE and D2 quiet on BOTH `e37aa4bd^` and HEAD; the fix is test-only (mutant rows E1/E5) |
| CON-218 | Task | 3.1 | pre-fix test on the current census: `pass=2 fail=2`, `M3_stale_any_verdict: edit did not apply (blind)` |
| CON-219, CON-222, CON-223, CON-224, CON-183, CON-184 | Task | 3.1 | fix commits touch only `test_consumer_required_*` / wording tests (`git show --name-only`) |
| CON-023 | Bug | 3.2 | `53 passed, 32 failed` in BOTH polarities, failures are fixture-build blindness |
| CON-313 | Bug | 3.2 | guard is a Go test at mode 644; suite needs a Go build |
| CON-171, CON-637 | Bug | 3.2 | REUSED path needs a valid runner receipt / real upstream bundle |
| CON-636 | Bug | 3.2 | needs a prepared codegraph DB/index (its own title) |
| CON-211 | Task | 3.5 | `host preflight FAILED` (rc 6) before `resolve_runner` |
| CON-631, CON-269, CON-271, CON-270, CON-399, CON-633, CON-213, CON-612, CON-613 | Task | 3.3 | every id-naming commit's file list is docs/config/DB only |
| CON-599, CON-630 | Task | 3.3 | id-naming commits change tests/docs only |
| CON-096 | Bug | 3.4 | only `32a85e9a` (docs) names it; its own record says the RED is “1 of 4 runs” |
| CON-176, CON-009 | Task | 3.4 | only batch landings name them |
| CON-252, CON-399, CON-008 | Bug/Task | 3.4 | `git log --all --grep` finds no commit |
| CON-615 | Task | 3.3/3.2 | the gates it names were CREATED in `3aeb5f80` — no pre-fix blob exists |

## 5. Found while working: the recorder's own meta-test is RED at HEAD

`scripts/custody/record_custody_pairs_evidence_class_test.sh` measures
`META RESULT: pass=30 fail=18` / `META: FAIL`. The 18 failures are ONE pre-existing
defect, and it is **not** caused by this round's edits (the test file and
`custody_schema.sql` are unmodified: `git status --porcelain` on both is empty):

```text
$ sqlite3 <fresh.db> < scripts/custody/custody_schema.sql
$ sqlite3 <fresh.db> "PRAGMA table_info(verdicts);"
verdict_id guard_id item_id polarity exit_code artifact_fingerprint
evidence_class evidence_path iterations precondition_provenance
target_identity written_by at                     # <- no evidence_sha256
```

but the recorder writes that column (`git show HEAD:scripts/custody/record_custody_pairs.sh`
contains it 5 times), so every fixture built from the schema fails with
`sqlite3.OperationalError: table verdicts has no column named evidence_sha256`.
The real `docs/custody.db` works only because `apply_custody_schema.sh` upgraded it
in place. Measured, reported, **not fixed here** — it is a schema/insert drift whose
repair needs its own RED-first change and paired mutation, and widening this round's
scope to it would break the pair discipline that makes the three closures above
worth anything.

## 6. Honest boundary

- Three items closed, three measured pairs, three control needles; no item was
  moved to `complete` on anything weaker than a RED≠GREEN pair on distinct
  fingerprints with a CTL that passes.
- Nothing above is a claim that these items are unfixable or ungradeable in
  principle: §3.1–§3.5 are limits of THIS harness and THIS host, stated as gaps
  so the next round can address them (a same-revision station for §3.1, a git
  work tree in the deploy root for §3.2, a thread-headroom reservation for §3.5).
- The parallel sessions in this checkout changed unrelated files while this round
  ran (`scripts/testing/recent_work_validate.py`, the §11.4.18 docs index);
  those edits are not this round's work and are not claimed here.
