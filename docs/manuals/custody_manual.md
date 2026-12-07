# Custody Manual — `scripts/custody/` (§11.4.146(D3) Seam B status-custody sweep)

**Revision:** 2
**Last modified:** 2026-12-07T17:42:50Z

## What this component is for

`scripts/custody/` is **Seam B** of the three-seam §11.4.146(D3) status-custody binding. It answers
one question on every build: *does every workable item that claims it is done actually hold the
machine evidence that entitles it to say so?*

§11.4.146(D3) binds a done-claiming status write to a **four-link machine chain**, enforced at three
seams:

| Seam | Enforced where | What it does |
| --- | --- | --- |
| **A** | the tracker engine | Refuses a done/ready status **transition** while the item's chain is incomplete. Consumer-owned engine work. |
| **B** | **this component** | A **full-table sweep**: on every build, *every* done/ready item must hold a complete chain, so an out-of-band raw-DB write that bypassed Seam A is caught at the next sweep rather than never. |
| **C** | the release seam | Blocks release on verdict coverage (§11.4.135(2)). |

It is deliberately a **full-table** sweep and not a diff check. `(D3)(3)` says so explicitly, because
the failure mode it exists to catch — a status written *around* the sanctioned path — produces no diff
to scope to.

### The chain, link by link

| Link | Requirement |
| --- | --- |
| L1 | item status ∈ the consumer-declared done/ready set |
| L2 | a `guard_registry` row keyed by the item's **exact** stable id |
| L3 | that guard's `guard_path` exists and is **executable** |
| L4 | a **valid RED+GREEN verdict pair** (`v_custody_verdict_pair`): RED exit ≠ 0, GREEN exit == 0, on **distinct** artifact fingerprints (§11.4.115(F)(2)) |
| L5 | the pair's evidence **class meets the item's defect-layer floor** (§11.4.226(1)) and **both** evidence files exist on disk (§11.4.226(2): unreadable evidence is BLIND, never accepted) |

### The second closure shape — `closure_kind`

Not every done-claiming item changed executable behaviour. An item whose whole content was prose (a
README cell, an FAQ line, a documented known limit) or bookkeeping has **no executable subject**, so
forcing an executable guard onto it would force the author to write a script that greps the prose just
written — a text tautology, i.e. exactly the bluff class this chain exists to remove.

`evidence_closures` is that shape, with `closure_kind` from the **closed set `{behaviour, evidence-only}`**:

- a `behaviour` record **declares** the item changed executable behaviour and is a *bare declaration* —
  it satisfies nothing, and the five links above still decide;
- an `evidence-only` record is a real alternative closure, admitted only when L1′–L5′ all hold (kind
  re-derived, `reason_code` in the declared set, `justification` ≥ floor, artifact exists / hashes to
  `evidence_sha256` / is **not degenerate**, and `subject_paths` equals the path set re-read from
  `git show` on `commit_ref` with that commit naming the item id and touching only non-executable paths).

**Why a behaviour item cannot use it — structurally, not by policy.** The admissible kind is *not* read
from the record. `Bug` and `Feature` derive `behaviour` unconditionally; an item whose evidence floor is
above `source` derives `behaviour`; any item holding a `guard_registry` row derives `behaviour`; only an
**exact-membership** `Task`-with-no-guard can derive `evidence-only`. That exact membership matters: an
adversarial round on 2026-12-06 found that deriving from *"not a `Bug` and not a `Feature`"* handed the
cheapest closure shape to every **misspelling** of `Bug` — `bug`, `Bug ` (padded) and the empty string
all passed as clean evidence-only closures. An unclassified Type now takes the conservative default
(§11.4.201(4)), never the cheapest oracle.

## Prerequisites

- `python3` (stdlib only: `sqlite3`, `argparse`, `subprocess`, `json`, `pathlib`, `hashlib`)
- A **custody config** — consumer data (§11.4.35). In this repository: `config/custody.conf`
  (required unless `CUSTODY_CONFIG` is set in the environment)
- A readable tracker SSoT and custody store (both named by the config)
- The ratchet snapshot: `config/custody_ratchet.tsv`

## Usage

```
custody_sweep.py --config <custody.conf> [--root PATH] [--json]
                 [--write-baseline] [--seam a] [--print-example-config]
```

| Flag | Effect |
| --- | --- |
| `--config PATH` | Consumer data. Required unless `CUSTODY_CONFIG` is set. |
| `--root PATH` | Repository root for relative paths. Default: the directory holding the config, walked up to the git root. |
| `--json` | Emit one machine-readable JSON document on stdout **in addition to** the verdict lines. |
| `--write-baseline` | **SHRINK** the ratchet snapshot to the current live unguarded set. Refuses any growth. This is a **mutation** and is never performed by the gate path. |
| `--seam a` | Report Seam-A wiring status only. |
| `--print-example-config` | Print a documented example configuration. |

### Example 1 — the real sweep on this checkout

```bash
python3 scripts/custody/custody_sweep.py --config config/custody.conf --root .
```

Executed on this checkout, exit code **1**, stdout:

```
VERDICT: FAIL
CUSTODY: done=121 complete=50 evidence_only=0 incomplete=71 ratchet=45 new=26
```

Read it as: **121** items claim done/ready; **50** hold a complete chain; **0** closed via an
`evidence-only` closure; **71** are incomplete; **45** of those are accepted as *pre-existing* debt via
the ratchet (`RATCHETED` — never a pass, never a FAIL); and **26** are `RATCHET-GROWTH`, which is the
hard FAIL this run is reporting. The repository genuinely does not pass its own custody sweep today,
and the sweep says so rather than rounding it up.

`--json` adds the machine document and changes nothing about the verdict:

```bash
python3 scripts/custody/custody_sweep.py --config config/custody.conf --json > /tmp/custody.json
rc=$?   # 1 — capture the status BEFORE any other command overwrites it (§11.4.273(g))
```

Executed: exit code **1**, and the trailing verdict lines are byte-identical to Example 1.

### Example 2 — Seam-A wiring status

```bash
python3 scripts/custody/custody_sweep.py --config config/custody.conf --seam a
```

Executed on this checkout, exit code **0**:

```
SEAM-A: UNWIRED no `seam_a_marker` declared in config
```

This is the honest-debt report: Seam A (the write-time refusal) is **not** wired for this consumer, so
today the chain is only enforced at build time by Seam B. The debt is *visible*, which is the point —
it is not assumed to be handled.

## Outputs — always exactly two verdict lines

Machine-readable lines on stdout, always exactly these two:

```
VERDICT: PASS | FAIL | BLIND | SKIP
CUSTODY: done=<n> complete=<n> evidence_only=<n> incomplete=<n> ratchet=<n> new=<n>
```

Plus one `CUSTODY-FINDING[<class>]: <item> <detail>` line per finding, and `CUSTODY-INFO[...]` lines for
the ratcheted / evidence-only / needle / shrinkable sets.

`complete` and `evidence_only` are **separate counters on purpose**: an `evidence-only` closure never
inflates `complete`, so a reader can tell a chain-guarded item from a prose-closed one at a glance
(§11.4.242's report-two-numbers discipline applied to closure shapes).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **PASS** — every done/ready item holds a complete chain, or is ratcheted |
| `1` | **FAIL** — at least one finding: the disease is spreading, or a chain is structurally broken outside the ratchet |
| `2` | **BLIND** — the instrument could not see: config error, unreadable SSoT, unreadable custody store, zero-row SSoT, dead classifier |
| `3` | **SKIP** — custody enforcement is not adopted for this consumer (`feature_disabled_by_config`, §11.4.3) — **never a PASS shape** |

> **Callers MUST parse `VERDICT:` and MUST NOT infer a verdict from the exit code alone.** Exit `3` is
> the house SKIP code (the §11.4.32 sweep set maps it to SKIP for every kind) precisely so a SKIP can
> never be read as a PASS — but a naive `if rc == 0` wrapper that treats non-zero as "catastrophe" will
> also mislabel a legitimate SKIP.

## Failure modes

1. **`VERDICT: SKIP` with `CUSTODY: NOT-ADOPTED` — you forgot `--config`.** Observed:

   ```bash
   python3 scripts/custody/custody_sweep.py --seam a   # no --config, no CUSTODY_CONFIG
   # VERDICT: SKIP
   # CUSTODY: NOT-ADOPTED (no --config and no CUSTODY_CONFIG) — no counts exist;
   #          this is NOT a tree with zero findings
   # exit 3
   ```

   Note the message explicitly: *no counts exist, and this is NOT a tree with zero findings*. That
   wording is the §11.4.201(6) false-null guard — an instrument that could not see must never report
   the same shape as a clean tree.

   **Documented-behaviour gap, measured:** the in-source usage block says `--seam a` *"report Seam-A
   wiring status only (exits 0)"*, but without a config it exits **3**, not 0. Pass the config
   (Example 2) to get the exit-0 report. This manual records the discrepancy rather than asserting the
   doc's claim.

2. **`RATCHET-GROWTH` on a new done-claim** — a hard FAIL by design. A newly done-claimed item that
   holds no chain and is not in the committed snapshot cannot join the backlog. Fix the chain; do not
   extend the ratchet. The snapshot may only **shrink**: `--write-baseline` refuses any new set that is
   not a **subset** of the current file, and an uncommitted growth edit is caught by comparing against
   the git `HEAD` blob.

3. **`EXITED-RE-ENTRY`** — an item that once **held** custody and then lost it. A hard FAIL, never
   ratchet-eligible again (§11.4.135(5): every reopened or re-touched item exits the ratchet
   permanently).

4. **`EVK-KIND-REFUSED`** — a `closure_kind` declaration contradicted by the re-derived admissible kind.
   Emitted whether or not the item also holds a chain, because a wrong record is a wrong record.

5. **`--write-baseline` is the only mutation.** Everything else is read-only over the scanned tree: no
   network, no git mutation, no commit. The baseline write is `write-temp-then-rename` and shrink-only.
   Never call it from a gate path.

6. **BLIND (exit 2) is not FAIL.** A config error or unreadable store means the instrument could not
   see; it does **not** mean the chain is broken. Distinguish before acting — one is a repo defect, the
   other is a broken instrument.

## What this manual does not cover

- **Seam A** implementation (the write-time refusal inside the tracker engine) — consumer-owned engine
  work. This manual documents only how to *observe* that it is unwired.
- **Seam C** (release verdict coverage) — see §11.4.135 and the release-seam tooling.
- The **schema** in detail: `scripts/custody/custody_schema.sql` is the authoritative definition of
  `guard_registry`, `evidence_closures` and `v_custody_verdict_pair`.
- **Writing** custody pairs. `scripts/custody/record_custody_pairs.sh` is the harness that *runs* both
  polarities and records the fingerprints it observed; it refuses to write unless the observation has
  the required polarity, because a hand-authored verdict is exactly what §11.4.115(F)(1) forbids.

## Related

- `scripts/custody/custody_sweep.py` — the sweep (`--help` prints the full in-source contract)
- `scripts/custody/custody_schema.sql` — the chain's authoritative schema
- `scripts/custody/apply_custody_schema.sh` — applies that schema to a custody store
- `scripts/custody/record_custody_pairs.sh` — the pair-writing harness (runs RED+GREEN, records reality)
- `scripts/custody/custody_sweep_mutation_test.sh` — the paired §1.1 mutation suite
- `config/custody.conf`, `config/custody_ratchet.tsv`, `config/custody_ratchet_adoptions.log` — consumer data
- `scripts/gates/cm_status_custody_sweep.sh` — the gate wrapper
- `docs/manuals/workable_items_manual.md` — the tracker whose statuses this sweep audits
