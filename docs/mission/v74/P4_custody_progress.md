# P4 — Status-Custody Baseline: the measured contract, one real completion, and the structural verdict

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2027-01-02T01:54:46Z |
| Status | active |

> **SUPERSEDED IN PART (2027-01-02, custody batch B7, operator decision D4).** The "structural verdict on the remaining 61 rows" of section 4 (Blockers A, B and C) and the forecast of section 4.4 describe the state of 2026-12-06 and no longer hold. Since then the recorder gained the `runtime` evidence class and a live-target probe (`scripts/custody/probes/live_artifact_probe.sh`), per-item guard and origin declarations, and 31 guards were recorded through `scripts/custody/record_custody_pairs.sh` with harness-written RED/GREEN pairs (batch B7). Measured on 2027-01-02 with `python3 scripts/custody/custody_sweep.py --config config/custody.conf`: done=127, complete=81, evidence_only=1, incomplete=45, ratchet=45 (it was 65), new=0. Sections 1 to 3 (the contract, the CON-260 completion and the writer defect) remain accurate. Read `docs/scripts/record_custody_pairs.md` and `docs/scripts/custody_sweep.md` for the current mechanism.

## Table of contents

- [1. The contract, quoted (not inferred)](#1-the-contract-quoted-not-inferred)
  - [1.1 Registry row — `guard_registry` (`scripts/custody/custody_schema.sql:65-79`)](#11-registry-row-guard_registry-scriptscustodycustody_schemasql65-79)
  - [1.2 Verdict row — `verdicts` (`custody_schema.sql:85-118`)](#12-verdict-row-verdicts-custody_schemasql85-118)
  - [1.3 Verdict *pair* — `v_custody_verdict_pair` (`custody_schema.sql:127-160`)](#13-verdict-pair-v_custody_verdict_pair-custody_schemasql127-160)
  - [1.4 What actually gates "complete" — `chain_status()` (`custody_sweep.py:551-684`)](#14-what-actually-gates-complete-chain_status-custody_sweeppy551-684)
- [2. What was attempted — `CON-260`, end to end](#2-what-was-attempted-con-260-end-to-end)
  - [Before / after, from the gate itself](#before-after-from-the-gate-itself)
- [3. A real defect found in the writer, and fixed](#3-a-real-defect-found-in-the-writer-and-fixed)
- [4. The structural verdict on the remaining 61 rows](#4-the-structural-verdict-on-the-remaining-61-rows)
  - [4.1 Blocker A (hard, design-level): 26 rows need `runtime`-class evidence and the only writer emits `source`](#41-blocker-a-hard-design-level-26-rows-need-runtime-class-evidence-and-the-only-writer-emits-source)
  - [4.2 Blocker B (per item): there is no guard mapping and no RED origin for most rows](#42-blocker-b-per-item-there-is-no-guard-mapping-and-no-red-origin-for-most-rows)
  - [4.3 Blocker C (per item): the sandbox recipe excludes most guards, and 221 guards are not executable](#43-blocker-c-per-item-the-sandbox-recipe-excludes-most-guards-and-221-guards-are-not-executable)
  - [4.4 Honest forecast](#44-honest-forecast)
- [5. Files touched this session](#5-files-touched-this-session)
- [6. Provenance note — a concurrent session committed these changes, not this one](#6-provenance-note-a-concurrent-session-committed-these-changes-not-this-one)
- [7. Recommended next actions](#7-recommended-next-actions)

Scope: `CM-STATUS-CUSTODY-SWEEP` (§11.4.146(D3) Seam B), the engine
`scripts/custody/custody_sweep.py`, the schema `scripts/custody/custody_schema.sql`, the
only writer `scripts/custody/record_custody_pairs.sh`, and the 65 done-claiming items in
`docs/workable_items.db`.

Task given: get real completions, or prove the baseline is unfixable as designed. No
fabricated pair is acceptable; a quoted blocker with 0 completions is acceptable.

Result in one line: **the starting count in the task brief was stale — the baseline was
not 0/65. It was 3/65. One more item (`CON-260`) was completed end-to-end through the real
harness (4/65), one genuine defect in that harness was found and fixed, and a code-level
structural blocker was identified that makes 26 of the remaining 61 rows unachievable
without a design change.**

---

## 1. The contract, quoted (not inferred)

Read from the schema and the engine's own reader code before any row was touched. A
previous worker guessed this shape and produced a false result; nothing below is a guess —
each line cites its source file and line.

### 1.1 Registry row — `guard_registry` (`scripts/custody/custody_schema.sql:65-79`)

```sql
CREATE TABLE IF NOT EXISTS guard_registry (
    guard_id        TEXT PRIMARY KEY,
    item_id         TEXT NOT NULL CHECK (length(trim(item_id)) > 0),
    guard_path      TEXT NOT NULL CHECK (length(trim(guard_path)) > 0),
    feature_class   TEXT NOT NULL DEFAULT 'runtime'
                    CHECK (feature_class IN ('runtime', 'artifact', 'source')),
    registered_at   TEXT NOT NULL DEFAULT (datetime('now')),
    registered_by   TEXT NOT NULL DEFAULT 'unknown'
);
```

Required in practice: `guard_id` (unique), `item_id` = the item's **exact** stable id,
`guard_path` = repo-relative path of an **executable** file. The engine's L2/L3 links
(`custody_sweep.py:495-520`, `573-592`) select these three columns and then:

```python
guard_file = (root / guard["guard_path"]) ...
if not guard_file.exists():        gaps.append((F_L3_NOT_EXECUTABLE, "guard_path does not exist: …"))
elif not os.access(guard_file, os.X_OK):
                                   gaps.append((F_L3_NOT_EXECUTABLE, "guard_path is not executable: …"))
```

### 1.2 Verdict row — `verdicts` (`custody_schema.sql:85-118`)

Required columns, each with its CHECK: `guard_id` (FK to the registry), `item_id`,
`polarity ∈ {RED,GREEN}`, `exit_code`, `artifact_fingerprint` (non-empty), `evidence_class
∈ {runtime,artifact,source}`, `evidence_path` (non-empty), `iterations ≥ 1`,
`written_by = 'harness'` (the ONLY legal value), plus the row-level agreement:

```sql
CHECK ((polarity = 'RED' AND exit_code <> 0)
    OR (polarity = 'GREEN' AND exit_code = 0))
```

### 1.3 Verdict *pair* — `v_custody_verdict_pair` (`custody_schema.sql:127-160`)

A pair is defined once, in SQL, and the engine consumes the view, never a weaker notion:

```sql
JOIN verdicts n
  ON  n.guard_id = r.guard_id
 AND  r.polarity = 'RED'   AND r.exit_code <> 0
 AND  n.polarity = 'GREEN' AND n.exit_code  = 0
 AND  n.artifact_fingerprint <> r.artifact_fingerprint;
```

`pair_evidence_class` is the pair's **weakest** link (`source` beats `artifact` beats
`runtime` downwards).

### 1.4 What actually gates "complete" — `chain_status()` (`custody_sweep.py:551-684`)

Five evaluated links, and **all** must hold for at least one of the item's guards:

| link | requirement (engine code) |
| --- | --- |
| L2 | `chain.get(item_id)` — exact-id registry row |
| L3 | `guard_path` exists **and** `os.access(..., os.X_OK)` |
| L4 | a row in `v_custody_verdict_pair` (distinct fingerprints) |
| L4b | `green_iterations >= green_iterations_floor` (declared **3**, §11.4.50) |
| L5 | `pair_evidence_class` ≥ `evidence_floor(type)`, **and both** `red_evidence` / `green_evidence` files exist via `ev.is_file()` |

The floors are consumer DATA (`config/custody.conf`):

```
evidence_floor.Bug = runtime
evidence_floor.Feature = runtime
evidence_floor.Task = source
default_evidence_floor = runtime
```

---

## 2. What was attempted — `CON-260`, end to end

Item: `CON-260` — *"dispatch stamp: reviewer mutant DSM-B (policy precedence swapped)
survives all five suites (review R2-F6)"*, Status `Completed (→ Fixed.md)`, Type `Task`
(source floor). It was in the ratchet, i.e. accepted brownfield debt.

1. **Guard identified:** `scripts/fastcycle/tokens/test_dispatch_stamp_class.sh`
   (executable, 775). It is self-contained: it pins the item grammar with
   `FC_DISPATCH_ITEM_ID_RE='ATM-[0-9]+'` and resolves only `$HERE/dispatch_stamp.sh`, so it
   runs in a two-file sandbox with no canon/git/full-tree dependence.
2. **RED origin identified:** the catalogued reviewer mutant the item names — case **M8 =
   DSM-B** is defined verbatim in the guard itself
   (`test_dispatch_stamp_class.sh:150-161`). The mutation swaps the policy-precedence
   branches of `scripts/fastcycle/tokens/dispatch_stamp.sh`.
3. **Polarity observed, not asserted.** Manual sandbox before declaring anything:
   mutated artifact → guard `rc=1`, `35 passed, 2 failed`, the failing assertions being
   `FAIL policy precedence (rc=2, want 0: env must win)` and the knock-on
   `FAIL mutant M9 / DSM-H SURVIVED`. Same sandbox shape, current artifact → `rc=0`,
   `37 passed, 0 failed`.
4. **Declared in the harness DATA** (`scripts/custody/record_custody_pairs.sh`): one entry in
   each of `ITEM_SUBJECT`, `ITEM_GUARD`, `ITEM_ORIGIN`
   (`mutant:DSM-B-policy-precedence-swapped`), `DECLARED`, plus the `prepare` /
   `sandbox_run` / `sandbox_subject` case arms. The mutant is applied by an inline,
   anchor-counted script (`src.count(OLD) != 1` aborts) — never a silent no-op.
5. **Harness `--check` (writes nothing):**
   `PAIR: CON-260 OK red_rc=1 ctl_rc=0 green_rc=0x3 red_fp=4506ad060443482d green_fp=ed8c72362de58187`.
   The control needle (§11.4.201(7)(b)) is what makes this honest: the same guard in the
   same sandbox shape on the **current** artifact exits 0 and fingerprints identically to
   the GREEN, so the RED is caused by the artifact, not by the sandbox.
6. **Harness run (writes):** `PAIR: CON-260 OK …`, `VERDICT: PASS 1 item(s) now hold a
   complete custody chain`. Evidence: `docs/qa/custody/CON-260/red.txt` (123 lines) and
   `green.txt` (72 lines) — 3 GREEN iterations with an **identical** verdict signature
   `bde294368bfed77c…` **and** identical raw output hash
   `2aefcbc827545dd3…` (fully deterministic, §11.4.50), `RESULT: 37 passed, 0 failed`.

### Before / after, from the gate itself

```
BEFORE  NEEDLE: N1-rows item_rows=616 ok / N2-classifier done_ready_statuses=5 ok / N3-store guards_registered=3 ok
        CUSTODY: done=65 complete=3 incomplete=62 ratchet=62 new=0
        VERDICT: PASS

AFTER   CUSTODY: done=65 complete=4 incomplete=61 ratchet=61 new=0
        CUSTODY-INFO[SHRINKABLE]: CON-220 | CON-236 | CON-256 | CON-260 now hold a complete chain
        VERDICT: PASS
```

The gate stayed PASS because the ratchet absorbed the other 61; the snapshot was **not**
widened and the harness wrote only `CON-260`'s own chain (idempotent per `guard_id`).

---

## 3. A real defect found in the writer, and fixed

The first real run printed:

```
scripts/custody/record_custody_pairs.sh: line 227: $1: unbound variable
scripts/custody/record_custody_pairs.sh: line 505: output_sha256: command not found
```

Root cause (not guessed — reproduced and traced): the GREEN evidence heredoc is **unquoted**
(`cat <<EOF`, line 505), and two of its prose lines contained **backticks**:

```
## sample). `verdict_signature` hashes the exit code …
## line; `output_sha256` is the raw output …
```

Inside an unquoted heredoc backticks are **command substitution**, so bash executed them:
`verdict_signature` (a real function, called with no arguments → `local rc="$1"` under
`set -u` → line 227 "unbound variable") and `output_sha256` (no such command → line 505
"command not found"). Both words were then replaced by empty strings in the evidence file.
This is **pre-existing** — `docs/qa/custody/CON-220/green.txt:20-21` carried the same
blanked words from the earlier run.

Fix: escape the backticks in the heredoc body. Then **all four** declared items were
re-recorded, which both proves the fix and proves the instrument's determinism — the three
pre-existing items reproduced **identical** fingerprints
(`555bae7f… / 9265fac3… / 8b41761c…` RED; `4cc5885… / 480290e… / c318d1f…` GREEN), and
`docs/qa/custody/CON-260/green.txt:20-21` now reads `` `verdict_signature` `` /
`` `output_sha256` `` as intended. No data field was ever corrupted — only two prose lines —
so no recorded verdict was invalidated.

---

## 4. The structural verdict on the remaining 61 rows

Three independent constraints, each measured, not assumed.

### 4.1 Blocker A (hard, design-level): 26 rows need `runtime`-class evidence and the only writer emits `source`

The done-claiming population is 39 `Task`, 23 `Bug`, 3 `Feature`. The declared floors make
`Bug`/`Feature` require **`runtime`** evidence. The only writer in the repository passes a
literal:

```bash
python3 -I - "$CUSTODY_DB" "$guard_id" "$item" "$guard" "source" \
```

and writes `evidence_class = 'source'` into **both** verdict rows
(`record_custody_pairs.sh:542` and the `INSERT` it feeds). Its recorded fields are a git ref
plus a source-file content hash — which §11.4.226(2) defines as **source** class
(`runtime ⇒ target fingerprint read FROM the target + a runtime observable`). Therefore:

> **Any pair this harness can write for a `Bug` or `Feature` yields
> `pair_evidence_class = 'source' < floor 'runtime'` → `F_L5_CLASS_BELOW_FLOOR`.**

So the **26 Bug/Feature rows (43 %) are structurally unachievable today**, and the only way
to "close" them would be to declare `evidence_class = 'runtime'` on source-class evidence —
i.e. a fabricated verdict pair, the single worst output this task forbids. This is a design
gap (no runtime instrument exists for a repository whose artifact is scripts, not a deployed
target), **not** a shortage of effort. Closing it needs a decision: either a genuine
runtime-class instrument (a target + a runtime observable) or a recorded, justified floor
change for this project — both are operator/design decisions, not worker decisions.

A concrete instance of how sharp this is: `CON-514` (a `Bug`) already has a named guard
(`tests/release/test_render_release_entry.sh`, `pass=172 fail=0`) **and** a recorded
reproduction signature, and is *still* un-closable under Blocker A.

### 4.2 Blocker B (per item): there is no guard mapping and no RED origin for most rows

`guard_registry` is empty for these items and **nothing records which test is an item's
guard**. Measured: for the 35 source-floor (`Task`) candidates, commit messages name a
plausible guard for only **13** (grep over all history for a commit naming both
`CON-<id>` and a `tests/…` path). The remaining 22 have no candidate at all in history, and
for several of them (`CON-258`, `CON-259`, `CON-260` before this run, …) the **newest commit
that mentions the item id is a bulk docs/tracker-sync commit** (`ce8e78cd`, `4b3479e7`,
`d0dc0885`, `858e3265`) that touched only `docs/Issues.md`, `docs/Fixed.md` and
`docs/workable_items.db` — so the status was written by a migration, not by the fix, and the
true fix commit has to be re-discovered per item.

Each row therefore needs genuine archaeology: *which test is the guard → is a pre-fix origin
materialisable (a catalogued mutant, or the fix commit's parent) → does that guard fail on
that artifact → is the guard self-contained enough for the sandbox+CTL recipe.* Measured
cost on `CON-260`: ~40 minutes end-to-end once the pattern was known.

### 4.3 Blocker C (per item): the sandbox recipe excludes most guards, and 221 guards are not executable

The writer's anti-bluff recipe runs RED and the CTL **in a mktemp sandbox** and refuses
unless the CTL exits 0 in that same sandbox. A guard that depends on the real tree,
on a git checkout, or on `CANON=$HERE/../../..` cannot satisfy CTL in a partial sandbox —
`CON-224` was rejected for exactly this reason during this session: its guard
(`scripts/fastcycle/tests/test_consumer_required_helper.sh`) is a valid guard whose *baseline*
leg runs the real suites (`Part 4`), so CTL in any sandbox fails; the harness correctly
refuses to write rather than mislabel the failure as an artifact RED. Worked example of the
opposite: `CON-260`'s guard was self-contained by construction.

Separately, L3 requires `os.X_OK`: of 688 test scripts under `tests/` and `scripts/*/tests/`,
**221 (32 %) are not executable**, so registering one as a guard needs a mode change first.

### 4.4 Honest forecast

| class | rows | achievable with today's mechanism |
| --- | --- | --- |
| Bug / Feature (runtime floor) | 26 | **0** — Blocker A is a hard design gap |
| Task (source floor), plausible guard named in history | 13 | **13 at most**, each needing Blocker B + C verification |
| Task (source floor), no guard candidate in history | 22 | 0 until a guard mapping is produced per item by hand |

**Verdict: the 65-row baseline is achievably bounded, not achievable as-is.** A design change
is required before a 65/65 state is even representable: (1) a `runtime`-class instrument (or
a recorded, justified per-project floor decision for `Bug`/`Feature`), and (2) a guard-subject
mapping recorded for each done-claiming item, so the sweep's L2 link has something to join to.
Without (1) the maximum reachable is 39/65; without (2) it is whatever the archaeology yields
one item at a time.

---

## 5. Files touched this session

| file | change |
| --- | --- |
| `scripts/custody/record_custody_pairs.sh` | 3 declared-item tables + 3 case arms for `CON-260`; escaped the two backticked heredoc prose lines (defect fix). Parses clean under `bash -n` (§11.4.67). |
| `docs/qa/custody/CON-260/red.txt`, `green.txt` | new evidence, harness-written |
| `docs/qa/custody/CON-220|CON-236|CON-256/{red,green}.txt` | regenerated by the fixed writer (identical fingerprints) |
| `docs/custody.db` | one registry row (`CG-CON-260-1`) + one RED + one GREEN verdict |
| `docs/mission/v74/P4_custody_progress.md` | this document |

Not touched: `config/custody_ratchet.tsv` (the snapshot was **not** widened; the four
now-complete items are reported `SHRINKABLE` for a later `--write-baseline`), the schema,
the engine (its contract was honoured, not changed), and `docs/workable_items.db`.

## 6. Provenance note — a concurrent session committed these changes, not this one

While this work was in progress a **parallel session in the same checkout** created commit
`d25087e9` (*docs(mission): 27 of 29 submodules are orphaned copies…*) and that commit
swept up this session's working-tree changes: the `record_custody_pairs.sh` edit (CON-260
declarations + the backtick fix — verified present at `HEAD:scripts/custody/record_custody_pairs.sh:525`),
the four items' evidence files, and the four rows in `docs/custody.db` (verified:
`HEAD:docs/custody.db` holds `CG-CON-220-1 … CG-CON-260-1` as four valid pairs). The
content is byte-for-byte what this session's harness produced — it is not a rewrite — but
the work is **not attributable by commit message**, and a later `commit_all.sh`-style
`git add -A` by a parallel agent is the mechanism (§11.4.58 / §11.4.88 hazard). This
document was left **untracked** deliberately: committing it here would collide with the
concurrent writer, so the commit is the orchestrator's to make.

The two PDFs that show as modified (`CLAUDE.pdf`, `Constitution.pdf`) are that other
session's export pipeline, not this one's work.

## 7. Recommended next actions

1. Decide Blocker A (runtime instrument vs recorded floor decision for `Bug`/`Feature`) —
   it gates 26 rows and cannot be resolved at the worker level.
2. Record a guard-subject mapping per done-claiming item (Blocker B) — that is real,
   bounded work, and the sweep's L2 link has nothing to join to without it.
3. For the 13 Task candidates with a named guard, run the per-item recipe proven on
   `CON-260`: identify the guard → find the catalogued mutant or `prefix_ref` → `--check`
   → write. Expect some (like `CON-224`) to be refused on CTL for Blocker C reasons and to
   need a self-contained guard or a sandbox that is a faithful tree.
4. `chmod +x` a guard only when adopting it as a registered guard — 221 test scripts are
   currently non-executable and L3 refuses them.
5. Lower the snapshot with `--write-baseline` once the four `SHRINKABLE` items are confirmed
   (shrink-only, §11.4.135(5)).
