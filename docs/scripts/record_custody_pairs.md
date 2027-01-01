# record_custody_pairs.sh

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-06 |
| Last modified | 2027-01-01T16:11:27Z (revision 6: directory subject: audit fingerprint refuses on failure; sandbox path documented as file-only); 2027-01-01T15:19:41Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Evidence classes (§11.4.226(1)/(2), §11.4.289(D))](#evidence-classes-11422612-114289d)
  - [The `--runtime-probe` contract](#the---runtime-probe-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Declared items (this repository's DATA)](#declared-items-this-repositorys-data)
  - [Refusals this harness performs](#refusals-this-harness-performs)
  - [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview

The **harness** that writes real §11.4.146(D3) custody chains for a small,
declared set of items — a `guard_registry` row plus a harness-written RED+GREEN
verdict pair observed on **distinct** artifact fingerprints.

`scripts/custody/custody_sweep.py` (Seam B) refuses to call a done-claiming item
`complete` unless it holds the four-link chain of §11.4.146(D3)(1): exact-id
guard-registry row → executable guard → §11.4.115(F) machine-written RED+GREEN
pair on distinct fingerprints → class-matched evidence. The pre-existing backlog
is covered by a shrink-only ratchet and no item had ever moved from `ratchet` to
`complete`, because writing that pair by hand is exactly what
§11.4.115(F)(1) forbids: a hand-authored verdict is detectable, since the
fingerprint and target identity must re-verify against the artifacts it cites.
This script is the instrument that RUNS both polarities, records the exit codes
and fingerprints it observed, and refuses to write anything unless the
observation has the required polarity.

What makes a pair genuine here (§11.4.115(F)(3)) is that **three** runs are
produced per item, never one:

- **RED** — the guard against the item's PRE-FIX artifact (the git blob before
  the fix commit, or the catalogued §1.1 mutant). MUST exit non-zero.
- **CTL** — the SAME guard, same sandbox shape, against the CURRENT unmutated
  subject. MUST exit 0 and its fingerprint MUST equal the GREEN fingerprint.
  This is the control needle (§11.4.201(7)(b)): it proves the RED failure is
  caused by the artifact and not by the harness.
- **GREEN** — the guard against the fixed subject, iterated (§11.4.50) so a
  non-deterministic verdict is refused rather than averaged away.

## Prerequisites

- `bash`, `python3` (stdlib `sqlite3`, `hashlib`), and read-only `git`.
- `config/custody.conf` — the consumer DATA: `custody_db` (the store path) and
  the optional `evidence_dir` (the evidence root, default `docs/qa/custody`), so
  no path is hard-coded.
- `scripts/lib/safe_rm.sh` — the sandbox cleanup helper (§11.4.287).
- The guards and subjects of the declared items.

## Usage examples

```bash
# Every declared item (the default)
bash scripts/custody/record_custody_pairs.sh

# Observe and print verdicts, write NOTHING (no evidence file, no store row)
bash scripts/custody/record_custody_pairs.sh --check

# One item, or several (the flag is repeatable)
bash scripts/custody/record_custody_pairs.sh --item CON-220
bash scripts/custody/record_custody_pairs.sh --item CON-220 --item CON-236

# Runtime-class evidence: the LIVE target is observed at run time, and the
# guard is run through the command that observation returns
bash scripts/custody/record_custody_pairs.sh --item CON-260 \
  --evidence-class runtime --runtime-probe 'bash scripts/qa/observe-target.sh'

# Artifact-class evidence: a real built artifact, opened and content-hashed
bash scripts/custody/record_custody_pairs.sh --item CON-260 \
  --evidence-class artifact --artifact build/app-image.bin
```

## Evidence classes (§11.4.226(1)/(2), §11.4.289(D))

The store's `evidence_class` column is a closed, ranked set —
`source < artifact < runtime` — and `scripts/custody/custody_sweep.py` refuses a
pair whose class is below its item type's declared floor
(`evidence_floor.<Type>` in `config/custody.conf`; `Bug` and `Feature` are
`runtime`, `Task` is `source`). §11.4.226(2) requires the class to be proven by
**machine fields, never a label**, so this harness DERIVES the class it writes
from what the run observed:

| Class | What the run must have observed |
| --- | --- |
| `source` | the guard ran against the working tree only; the fingerprint is the sha256 of the subject files as they sit in the repository, and the target identity is the repo `HEAD` |
| `artifact` | the same, plus one or more real built artifacts that the harness OPENED and content-hashed at run time (`--artifact`); their manifest hash is folded into the recorded fingerprint |
| `runtime` | a LIVE target was observed at run time by `--runtime-probe`, the fingerprint was READ FROM THAT TARGET, and the guard was executed through the target-directing command the observation returned |

Evidence can **raise** the stored class above the declared one (an undeclared
run that does supply a live probe IS runtime-class). Evidence can never
**lower** it: `--evidence-class runtime` without a usable probe is REFUSED with
`CUSTODY-PAIR-REFUSED:` and exit 2. A silent downgrade to `source` would hide
exactly the gap the caller needs to see (§11.4.1 FAIL-bluff).

The derivation is written into both evidence files as
`evidence_class_derivation: declared=… observed=… stored=…`, so the claim is
auditable rather than asserted (§11.4.273).

### The `--runtime-probe` contract

The harness EXECUTES the probe **three times**, once per observation phase, as
`<command> red`, `<command> ctl`, `<command> green`. Each invocation must exit 0
and print three `key=value` lines on stdout:

```
target=<live target identity, read at run time>
fingerprint=<artifact fingerprint, READ FROM the target>
guard_cmd=<command that runs the guard against that target>
```

The harness then executes `guard_cmd` itself and records what happened. A probe
that omits any of the three is refused (per item, exit 1); a placeholder
identity such as `target=unknown` is refused. The CTL and GREEN observations
must report the **same** target, and the RED and GREEN observations must report
**different** on-target fingerprints — otherwise the fixed build was never
deployed on the target and no real RED exists.

**Honest boundary (§11.4.6).** The runtime derivation proves that a live target
identity and an on-target artifact fingerprint were read at run time by the
harness, that the target reported different fingerprints for RED and GREEN, and
that the guard failed then passed through commands the live observation
supplied. The probe is consumer DATA: like the guard itself, a probe that
fabricates its observations is a forged instrument, which no harness can
distinguish from a lying guard (§11.4.273, §11.4.201).

## Edge cases

- **A wrong polarity** (RED exits 0, or GREEN non-zero) → the item FAILs and
  nothing is written for it; the other items still run.
- **An absent control needle**, or a CTL fingerprint that differs from GREEN →
  FAIL. Without it the RED could not be attributed to the artifact.
- **Identical RED and GREEN fingerprints** → FAIL: the fix was never deployed to
  the artifact under test (§11.4.115(F)). In runtime class the message names the
  target's own two fingerprints, so the operator sees that the fixed BUILD was
  never deployed.
- **A non-deterministic GREEN** across iterations → FAIL (§11.4.50).
- **A store write that did not land** → FAIL, never a silent success.
- **`--evidence-class runtime` with no `--runtime-probe`** → REFUSED (exit 2,
  `CUSTODY-PAIR-REFUSED:`), never downgraded to `source`.
- **`--evidence-class artifact` with no `--artifact`**, or an `--artifact` that
  is not a readable regular file → REFUSED (exit 2).
- **A probe that omits `target=` / `fingerprint=` / `guard_cmd=`, exits
  non-zero, reports a placeholder identity, or reports the same on-target
  fingerprint for RED and GREEN** → the item FAILs (exit 1) naming the cause.
- **No `python3`, no `safe_rm` helper, unreadable config** → exit 2
  (instrument could not run), never 0 (§11.4.201(6)).

## Internal behaviour

1. Read `custody_db` and the optional `evidence_dir` from
   `config/custody.conf`; refuse if unreadable.
2. Derive the evidence class from what the invocation can observe (see above)
   and REFUSE any declaration the observation cannot support.
3. Observe the artifact(s) (`--artifact`, content-hashed at run time) and/or the
   live target (`--runtime-probe`, executed per phase).
4. Build one disposable sandbox per declared item under `mktemp -d` (source and
   artifact classes only — runtime class needs no sandbox).
5. Run RED / CTL / GREEN, capturing exit codes, artifact fingerprints (sha256
   over `<logical subject path>\t<sha256 of its bytes>`, salted with the artifact
   manifest in artifact class) and the verdict signature.
6. Refuse the item unless the polarity, the control needle, the fingerprint
   distinctness and the GREEN determinism all hold.
7. Write `<evidence_dir>/<ID>/red.txt` and `green.txt` (default
   `docs/qa/custody`), then one `guard_registry` row plus one RED and one GREEN
   verdict into the store. Re-running replaces the rows, so the script is
   idempotent.
8. Remove every sandbox through `safe_rm_rf`.

It never edits the repository tree, never runs a git write command, and never
touches another item's rows.

### Declared items (this repository's DATA)

| Item | Type | Subject | Guard | Evidence class |
| --- | --- | --- | --- | --- |
| `CON-020` | Bug | `scripts/label-sync/adapters/generic/label-agent-run.sh` | `scripts/label-sync/adapters/tests/test_pretrap_window_live.sh` | `runtime` (live-target probe) |
| `CON-128` | Bug | `scripts/multitrack/multitrack_supervisor.sh` | `scripts/custody/guards/con128_supervisor_watch_orphan_live.sh` | `runtime` (live-target probe) |
| `CON-071` | Bug | `scripts/multitrack/multitrack_sessions.sh` | `scripts/custody/guards/con071_sessions_dash_noargs_live.sh` | `runtime` (live-target probe) |
| `CON-116` | Bug | `scripts/fastcycle/tests/lib/review_record_genuine.sh` | `scripts/custody/guards/con116_review_record_genuine_dash_live.sh` | `runtime` (live-target probe) |
| `CON-220` | Task | `enumerate_decision_mutants.py` | `enumerate_decision_mutants_r2_regression.sh` | `source` (default batch) |
| `CON-236` | Task | `tests/test_run_full_suite_mutations.sh` | `tests/test_run_full_suite_mutations_table.sh` | `source` (default batch) |
| `CON-256` | Task | `scripts/fastcycle/review/review_record.py` | `test_review_record_store_tier_all_entries_regression.sh` | `source` (default batch) |
| `CON-260` | Task | `scripts/fastcycle/tokens/dispatch_stamp.sh` | `scripts/fastcycle/tokens/test_dispatch_stamp_class.sh` | `source` (default batch) |

`CON-220`/`CON-236`/`CON-256`/`CON-260` form the **default batch** (`DEFAULT_DECLARED`):
invoking the script with no `--item` records exactly those four at `source` class,
byte-for-byte as before CON-020 was declared.

`CON-020` is declared but **deliberately not in the default batch**. Its defect is a
real signal reaching a real process, so its `Bug` floor (`runtime`, per
`config/custody.conf`) cannot be satisfied by a source-class run — a source-class
default would either be refused or leave the item below its own floor. Record it
explicitly:

```bash
bash scripts/custody/record_custody_pairs.sh --item CON-020 \
     --evidence-class runtime \
     --runtime-probe "bash $PWD/scripts/custody/probes/con020_pretrap_window_probe.sh"
```

The probe drives a live deployment target
(`scripts/custody/probes/con020_live_target.py`) that reports its own identity, the
fingerprint of the artifact it holds, and the guard command; the harness then runs
that command itself. See `docs/scripts/con020_pretrap_window_probe.md`.

`CON-128`, `CON-071` and `CON-116` are the second runtime batch, declared the same way
and for the same reason: each is a `Bug` whose defect is a real signal or a real
execution outcome reaching a real process, so each can only close on `runtime`
evidence. Unlike `CON-020` they share **one** generic live target and **one** probe,
driven by the DATA row in `scripts/custody/probes/live_items.tsv` (§11.4.251: the
variation between items is data, never three near-identical copies of the probe):

```bash
bash scripts/custody/record_custody_pairs.sh --item CON-128 \
     --evidence-class runtime \
     --runtime-probe "env CUSTODY_LIVE_ITEM=CON-128 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

`CUSTODY_LIVE_ITEM` names the row; it is required, and the probe refuses (exit 2)
rather than guess. See `docs/scripts/live_artifact_probe.md` and the three guard
guides.

### Refusals this harness performs

| Invocation | Result |
| --- | --- |
| `--evidence-class runtime` with no `--runtime-probe` | REFUSED, exit 2 — never a silent downgrade to `source` |
| `--evidence-class runtime --runtime-probe <probe that prints no target=>` | FAIL, exit 1, nothing written — the class is derived from a live target identity, so a probe that captures none cannot support it |
| `--evidence-class runtime --runtime-probe <probe reporting target=none>` | FAIL, exit 1, nothing written — a placeholder is not a live target identity |
| `--evidence-class runtime --runtime-probe <probe reporting the same fingerprint for RED and GREEN>` | FAIL, exit 1 — the fixed build was never deployed on the target |
| `--item <a runtime-only item>` with no `--evidence-class runtime` | FAIL, exit 1, nothing written — the item is declared in `ITEM_RUNTIME_ONLY`, and a source/artifact run would record evidence that does not reach its defect at all (§11.4.226(1)) |

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every declared (or selected) item's pair was observed with the required polarity and written (`--check`: observed only) |
| 1 | at least one item failed — wrong polarity, absent control needle, identical fingerprints, non-deterministic GREEN, a probe that could not observe, or a store write that did not land |
| 2 | the instrument could not run, OR an `--evidence-class` declaration is not supported by the evidence the invocation can collect — REFUSED with `CUSTODY-PAIR-REFUSED:`, never 0 and never silently downgraded |

## Directory subjects (CON-252)

A declared item's subject may be a DIRECTORY (CON-252: `docs/optimization/.mermaid_assets`, the added image directory). `fingerprint()` then folds `<subject>\ttree:<hex>` (instead of `sha256:<hex>`) into the recorded fingerprint, where `<hex>` comes from `scripts/custody/tree_fingerprint.py` (sorted paths plus file contents; never mtimes or modes). A directory that cannot honestly be fingerprinted (empty, or holding a symlink) yields no fingerprint and the item is refused, never recorded; this includes the audit-only `subject_working_tree_fingerprint` of runtime class, which is now computed before the write (and printed as `subject_fp=` on the `--check` line) so a failure refuses the pair instead of leaving the field empty. The source and artifact sandbox path does not support a directory subject (`sandbox_subject` requires a regular file); CON-252 is runtime-only and never takes that path. CON-252 is a Bug, so it is runtime-only: observe it with
`--check --item CON-252 --evidence-class runtime --runtime-probe "env CUSTODY_LIVE_ITEM=CON-252 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"`
(the live target deploys the directory; see `live_artifact_target.md`). End-to-end proof: `record_custody_pairs_tree_subject_test.sh`.

## Related scripts

- `scripts/custody/custody_sweep.py` — the Seam B sweep these chains satisfy.
- `scripts/custody/custody_schema.sql` — the schema written.
- `scripts/custody/record_custody_pairs_evidence_class_test.sh` — the paired
  end-to-end test for the evidence-class derivation
  (`docs/scripts/record_custody_pairs_evidence_class_test.md`).
- `scripts/gates/cm_status_custody_sweep.sh` — the gate path.
- `docs/scripts/custody_sweep.md`, `docs/scripts/custody_schema.md` — adjacent guides.
- `docs/mission/v74/P4_custody_progress.md` — the measured result.

Cross-references: §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.50,
§11.4.201(7)(b), §11.4.273, §11.4.287, §11.4.18, §11.4.274.
