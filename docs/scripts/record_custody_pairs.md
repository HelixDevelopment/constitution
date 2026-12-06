# record_custody_pairs.sh
**Revision:** 1
**Last modified:** 2026-12-06T10:48:16Z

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
- `config/custody.conf` — the consumer DATA; only `custody_db` is read (the
  store path), so no path is hard-coded.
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
```

## Edge cases

- **A wrong polarity** (RED exits 0, or GREEN non-zero) → the item FAILs and
  nothing is written for it; the other items still run.
- **An absent control needle**, or a CTL fingerprint that differs from GREEN →
  FAIL. Without it the RED could not be attributed to the artifact.
- **Identical RED and GREEN fingerprints** → FAIL: the fix was never deployed to
  the artifact under test (§11.4.115(F)).
- **A non-deterministic GREEN** across iterations → FAIL (§11.4.50).
- **A store write that did not land** → FAIL, never a silent success.
- **No `python3`, no `safe_rm` helper, unreadable config** → exit 2
  (instrument could not run), never 0 (§11.4.201(6)).

## Internal behaviour

1. Read `custody_db` from `config/custody.conf`; refuse if unreadable.
2. Build one disposable sandbox per declared item under `mktemp -d`.
3. Run RED / CTL / GREEN in that sandbox, capturing exit codes, artifact
   fingerprints (sha256 over `<logical subject path>\t<sha256 of its bytes>`)
   and the verdict signature.
4. Refuse the item unless the polarity, the control needle, the fingerprint
   distinctness and the GREEN determinism all hold.
5. Write `docs/qa/custody/<ID>/red.txt` and `green.txt`, then one
   `guard_registry` row plus one RED and one GREEN verdict into the store.
   Re-running replaces the rows, so the script is idempotent.
6. Remove every sandbox through `safe_rm_rf`.

It never edits the repository tree, never runs a git write command, and never
touches another item's rows.

### Declared items (this repository's DATA)

| Item | Subject | Guard |
| --- | --- | --- |
| `CON-220` | `enumerate_decision_mutants.py` | `enumerate_decision_mutants_r2_regression.sh` |
| `CON-236` | `tests/test_run_full_suite_mutations.sh` | `tests/test_run_full_suite_mutations_table.sh` |
| `CON-256` | `scripts/fastcycle/review/review_record.py` | `test_review_record_store_tier_all_entries_regression.sh` |
| `CON-260` | `scripts/fastcycle/tokens/dispatch_stamp.sh` | `scripts/fastcycle/tokens/test_dispatch_stamp_class.sh` |

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every declared (or selected) item's pair was observed with the required polarity and written (`--check`: observed only) |
| 1 | at least one item failed — wrong polarity, absent control needle, identical fingerprints, non-deterministic GREEN, or a store write that did not land |
| 2 | the instrument could not run — never 0 |

## Related scripts

- `scripts/custody/custody_sweep.py` — the Seam B sweep these chains satisfy.
- `scripts/custody/custody_schema.sql` — the schema written.
- `scripts/gates/cm_status_custody_sweep.sh` — the gate path.
- `docs/scripts/custody_sweep.md`, `docs/scripts/custody_schema.md` — adjacent guides.
- `docs/mission/v74/P4_custody_progress.md` — the measured result.

Cross-references: §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.50,
§11.4.201(7)(b), §11.4.273, §11.4.287, §11.4.18, §11.4.274.
