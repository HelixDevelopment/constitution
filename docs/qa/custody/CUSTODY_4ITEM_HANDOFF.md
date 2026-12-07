# Custody runtime-class closure — 4-item handoff (measured, not closed)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:10:00Z |
| Status | active |

## Table of contents

- [Baseline (measured)](#baseline-measured)
- [What was verified for each candidate](#what-was-verified-for-each-candidate)
  - [CON-038 — READY TO CLOSE (prefix_ref determined)](#con-038-ready-to-close-prefix_ref-determined)
  - [CON-044 — NOT REPRODUCIBLE, MUST NOT BE CLOSED BY GUARD](#con-044-not-reproducible-must-not-be-closed-by-guard)
  - [CON-035, CON-037, CON-438 — prefix_ref NOT yet determinable](#con-035-con-037-con-438-prefix_ref-not-yet-determinable)
- [Why nothing was written to `live_items.tsv`](#why-nothing-was-written-to-live_itemstsv)
- [Recommended next steps](#recommended-next-steps)

Status: **OPEN — no item closed in this session.** This document exists so the
next worker starts from measured facts instead of re-deriving them. Nothing here
claims a pair, a guard or a closure that does not exist.

## Baseline (measured)

```text
$ python3 scripts/custody/custody_sweep.py --config config/custody.conf
CUSTODY: done=104 complete=22 evidence_only=0 incomplete=82 ratchet=52 new=30
VERDICT: FAIL            (exit 1)
```
The 30 `new` (unguarded, non-ratcheted) ids from the sweep output. **14 are
`Type=Bug`**, read from `docs/workable_items.db` (`items.atm_id/type/status`):

| id | status | one-line (truncated) |
| --- | --- | --- |
| CON-100 | Fixed (→ Fixed.md) | test_host_attribute_red.sh fails btrfs_binary_unavailable when the tool is absent (reported, not reproduced) |
| CON-411 | Fixed (→ Fixed.md) | full-suite manifest lacked rows for the 3 sonarqube registry-login tests |
| CON-313 | Fixed (→ Fixed.md) | workable-items engine: close/sync md-to-db rewrite items.created_at |
| CON-037 | Fixed (→ Fixed.md) | replica_for lacks a symlink-write guard |
| CON-038 | Fixed (→ Fixed.md) | ownership wave 1 M1: rollback preflight does not check the ledger dir is writable |
| CON-035 | Fixed (→ Fixed.md) | env-census BASH misses: line continuation after a builtin, quote-spliced name, string-literal false positives |
| CON-054 | Fixed (→ Fixed.md) | five default-tier multitrack guard tests build RED from `git show HEAD:` and fail on main |
| CON-096 | Fixed (→ Fixed.md) | two multitrack RED tests pinned to history fail when their dependency is present |
| CON-044 | Fixed (→ Fixed.md) | the `# basis:` line is not enforced by cm_oracle_strategy_named_and_independent.sh |
| CON-252 | Fixed (→ Fixed.md) | SPECKIT004 diagrams: mmd-08 and mmd-09 images missing on main |
| CON-170 | Fixed (→ Fixed.md) | fk_index_patch.py fkidx1 counts LIST_RE matches, not list openers |
| CON-436 | Fixed (→ Fixed.md) | history_secret_scan.sh: a ref two remotes both name under refs/fetched/r1/ is overwritten by the second forced fetch |
| CON-438 | Fixed (→ Fixed.md) | history_secret_scan.sh: caller global/system git config is not neutralised |
| CON-171 | Fixed (→ Fixed.md) | fk_index_patch.py REUSED path removes `<dst>.partial` without a lock |

## What was verified for each candidate

### CON-038 — READY TO CLOSE (prefix_ref determined)

```text
$ git log -S '_need_writable_dir' --oneline -- scripts/constitution_ext/wiring_ledger.py
96574e36 feat(ownership): wave 2 - ... rollback preflight hardening, C01/C02 evidence
$ git show 96574e36^:scripts/constitution_ext/wiring_ledger.py | grep -c '_need_writable_dir'
0
$ grep -c '_need_writable_dir' scripts/constitution_ext/wiring_ledger.py
3
```
Subject `scripts/constitution_ext/wiring_ledger.py`, `prefix_ref=96574e36`,
`target_root=/tmp/constitution-custody-live/CON-038`. The pre-fix artifact
provably lacks the writability preflight the fix added, so
`git:96574e36^:<subject>` is a genuine RED artifact and the current tree is a
genuine GREEN one — the same shape as the 19 existing rows in
`scripts/custody/probes/live_items.tsv`. Remaining work: a guard that deploys the
artifact and drives the real restore/rollback preflight against an **unwritable**
ledger directory (assert refusal, non-zero) — pre-fix it proceeds, post-fix it
refuses. Note `wiring_ledger.py` exposes no `rollback`/`restore-plan` argparse
subparser (grep found none), so the guard must reach the preflight through the
module's real entry point, not a guessed CLI name.

### CON-044 — NOT REPRODUCIBLE, MUST NOT BE CLOSED BY GUARD

`scripts/gates/cm_oracle_strategy_named_and_independent.sh:189-210` records that
the `# basis:` line is **deliberately NOT enforced**, with the measurement behind
the decision: 414 corpus annotations carry the parenthetical form and zero carry
a mandatory basis line, so enforcing it would fail 414 annotations today. The
item closed as *documented-not-a-defect*. A guard here would have to invent the
defect it "detects" — a fabricated reproduction. Recommend closing CON-044
through the non-guard path (`evidence-only`/`Obsolete`) or leaving it open, and
NOT adding it to `live_items.tsv`.

### CON-035, CON-037, CON-438 — prefix_ref NOT yet determinable

`git log -S` on the distinctive construct of each fix does not isolate the fix
commit, because each landed inside a large squashed commit that rewrote much of
the file:

- CON-035 `git log -S 'spliced word' -- scripts/gates/lib/gate_env_census.py`
  → `d4e3c783 fix(mutation): repair the stale anchor ...`, which is a
  comment/mutation-anchor edit, not the census fix; the census fix is inside
  `bd0c13d6`/`a3898ada`. Using `d4e3c783^` would test an artifact from a
  different era of the file, and a RED that fails for era reasons rather than
  for the defect is a fake RED (the CTL needle cannot catch that class for me).
- CON-037 `replica_for` appears in `scripts/fastcycle/tests/*.sh` only (no lib
  file), and `git log` on `test_replica_for_symlink_guard.sh` returns
  `eee625ce`, unrelated. The fix's retention point is not identified.
- CON-438 `git log -S 'GIT_ATTR_SOURCE' -- scripts/security/history_secret_scan.sh`
  returns `4989c322` (the CON-453 fix) — CON-438 is a **follow-up on top of**
  that fix, so `4989c322^` is not CON-438's pre-fix state.

For each, the fix must first be located (e.g. by reading the `Fixed.md` entry or
the evidence bundle for the id) and only then can a `prefix_ref` be declared.

## Why nothing was written to `live_items.tsv`

Declaring a row before its guard exists would put an item into
`ITEM_GUARD`/`ITEM_ORIGIN`/`ITEM_RUNTIME_ONLY` with no executable guard behind
it — the exact "declare what is not wired" defect §11.4.227(A) forbids, and it
would make the next sweep report a custody chain that does not exist. No row was
added, no pair was recorded, and no item was marked complete.

## Recommended next steps

1. Close **CON-038** first: it is the only candidate whose pre-fix artifact is
   provably the defect's own bytes. Add the guard, one `live_items.tsv` row,
   then:
   `bash scripts/custody/record_custody_pairs.sh --item CON-038 --evidence-class runtime --runtime-probe "env CUSTODY_LIVE_ITEM=CON-038 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"`
2. Then locate the fix commits for CON-035 / CON-037 / CON-438 (three more Bug
   rows), which is a bounded investigation: each needs one `git log -S` on the
   construct the fix introduced, validated by showing the `prefix_ref^` blob
   genuinely lacks it.
3. Do **not** target CON-044 with a guard.
4. Heavier subjects (CON-313 needs the Go workable-items engine built; CON-170 /
   CON-171 / CON-436 are viable but each needs its own live rig) are one item
   each, not batchable.
