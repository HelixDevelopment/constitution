# CON-046 — independent reproduction of the pin-downgrade mechanism (2026-12-06)

**Revision:** 1
**Last modified:** 2026-12-06T14:31:35Z

**Class (§11.4.226 / §11.4.289(C)):** gate-logic / mechanism reproduction — **PROVISIONAL**. This pack proves the
*mechanism* and the *guard's polarity*. It does **not** prove anything about the unidentified auto-commit tool, and
it does not close CON-046: the tool that produced the real `Auto-commit <ms>` commits is still **UNIDENTIFIED**
(`UNCONFIRMED`), and the pin gate's own header states the same.

## What was reported (CON-046)

Commit `724d818f` ("Auto-commit 1793873414905", 2026-11-05) moved `submodules/containers` from `5ea870a` back to
`22b4970`, **an ancestor**; `84084a2` restored it. Nothing in this repository produces an `Auto-commit <ms>` message
(`grep -rn 'Auto-commit' scripts/ .claude/ config/` finds only the gate's own comment referring to it), so the tool
was not identifiable in this checkout; the reproduction below therefore targets the **mechanism** every such tool
has in common — a snapshot-style commit (`git add -A`) recording the **worktree** HEAD of each submodule instead of
the pin the superproject recorded.

## The mechanism, reproduced live

`repro.sh` builds a throwaway superproject that pins `submodules/containers` at `C2`, checks the worktree **back** to
`C1` (the stale checkout), and runs `git add -A`. The index then holds `C1` where the base commit holds `C2` — a
strict ancestor, exactly the `5ea870a -> 22b4970` shape. See `transcript.txt` (`SETUP base_pin=… staged_pin=… c1=…
c2=…`, where `staged_pin == c1`, an ancestor of `base_pin == c2`).

## The guard, polarity-proven on that reproduction

| Run | Case | Expected | Measured |
| --- | --- | --- | --- |
| R1 | downgrade staged by `git add -A` over a stale checkout, **no waiver** | `FAIL` rc 1 | `FAIL` rc 1 — *"staged pin … is an ANCESTOR of the base pin …"* |
| R2 | same command with the checkout **at** the pin (negative control, §11.4.201(1)) | `PASS` rc 0 | `PASS` rc 0 — no false refusal |
| R3 | the same downgrade with an **explicit, valid waiver row** (authoriser, unexpired date, tracked `CON-046`, parent SHA) | `WAIVED` rc 0 | `WAIVED`/`PASS` rc 0 |
| R3a | waiver expiry beyond the gate's `max_waiver_days` (30) | `FAIL` rc 1 | `FAIL` rc 1 — horizon named |
| R3b | waiver naming a tracked item that is not `CON-NNN` | `FAIL` rc 1 | `FAIL` rc 1 — item form named |

So the guard **refuses to change a pin without an explicit opt-in**, the opt-in is bounded (date horizon, authoriser,
tracked item, bound to one parent commit), and it does not refuse the clean case. Determinism (§11.4.50): three
consecutive runs produced **identical `RESULT` vectors** (`md5 5c5f3cfa519a40f31338d6e8fa9da18f`); the SHAs inside a
run differ because each run mints fresh repositories, so the invariant is the verdict vector, not the bytes.

## Why this does not close CON-046

1. The real tool is still unidentified — the fix cannot be applied *to it*.
2. The pre-commit hook (`scripts/hooks/pre-commit-submodule-pin-not-downgraded`) is shipped but **not installed**
   (`core.hooksPath` unset, no `.git/hooks/pre-commit`), so today the guard protects this checkout from **nothing**.
   Installation is gated by the recorded operator decision of 2026-11-11 (decision 6: after the item has its GO and
   has landed). It is therefore reported, not installed.
3. The existing regression coverage already exercises this identical shape
   (`scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh`: the `SNAP` / `WT` / `KV19STALEFIRST` cases and
   the hook replay at its "R2-I1 replay through the hook" section), so this pack **adds evidence, not a duplicate
   test** (§11.4.227 extend-don't-restate).

## Replay

```bash
bash docs/qa/con046_repro_2026_12_06/repro.sh          # 5 RESULT lines, all "OK"; writes nothing outside mktemp
sha256sum -c docs/qa/con046_repro_2026_12_06/SHA256SUMS
```

## Live corroboration in this very repository (2026-12-06T15:26:30+01:00)

While this pack was being written, a **sync/auto-commit-class sweep** ran in this checkout: commit `949ea761`
(*"chore(sync): restore MANIFEST-OK and badge parity after the wave-13 agents' edits"*, 7 files) swept an **in-flight,
uncommitted change belonging to another worker** (this item's `test_host_attribute_red.sh` edit, +85 lines) into
`main` under an unrelated message. That is the same snapshot class that captured a stale gitlink in `724d818`: a
`git add -A`-style commit records **whatever happens to be in the tree**, not what the message says it records.

Scope of this observation, honestly (§11.4.6): it corroborates the **class** — a snapshot sweep taking state it did
not intend to take — and shows the class is live in this repository's tooling today. It is **not** a second pin
downgrade: the swept changes were plain source files, and no gitlink was moved. The pin-specific consequence is
already shown by R1 above.
