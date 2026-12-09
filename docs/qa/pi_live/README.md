# Pi live matrix evidence

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09 |
| Status | no live evidence (owed to an operator-approved live window) |

## What lives here

A run of `tests/agents/pi/pi_live_matrix.py --out docs/qa/pi_live/<UTC stamp>` needs a fresh `--out` (absent or an
empty directory; a non-empty one is refused, so an old result is never re-used). Only the outer process writes it,
through a directory descriptor it opened before the run, with exclusive no-follow creates.

An accepted run writes `iter_<k>/<test id>.json`, `summary.json` and `outer_final.json`, each with a `.sha256`.
Every record and the summary carry an identity block: pi version, pi package digest, harness commit and code digests,
argv, the node binary and version, and the NAMES (never the values) of auth and `NODE_*` environment variables. Of the
`PI_*` variables, only the path and mode variables on the harness's allowlist (`PI_ENV_VALUE_ALLOWLIST`) are recorded
with their value; every other `PI_*` variable is recorded by name only.
The summary also carries the inner sandbox proof and the outer sandbox block (layout, bwrap identity, safety problems,
the agent config state as booleans only, and the list of files written inside the sandbox).

A refused run writes only `outer_refusal.json` (with its `.sha256`), naming why the inner result was not accepted.
It also carries the run's process lifecycle: the sandboxed process's pid as bwrap reported it, whether that process
was verified, what was killed, whether its death was proven, and whether the sandbox base was removed (a base is
removed only after the death is proven).

## Removed evidence (2026-12-08)

Four earlier runs are not in this branch. Their records contained a sha256 of the operator's pi configuration files,
including `auth.json`. A hash of a credential file is credential-derived data and must not be published (§11.4.10).

| Run directory | Added by commit |
| --- | --- |
| `20261207T192547Z` | `3acaa71f` |
| `20261207T195201Z` | `9701002d` |
| `20261207T201815Z` | `843803d3` |
| `20261207T205059Z` | `b684e53c` |

The harness no longer hashes those files and publishes nothing about them except two booleans per file (`present`,
`unchanged`), compared by file metadata, never by content.

This branch (`vehicle/pi-live-matrix3`) was rebuilt from `main` at `bdc162a4` with fresh commits, so none of its
commits carries those files. The hermetic suite's case `H_no_auth_hash_evidence_in_branch` checks this on every run:
for each of the four directories it checks that no commit of the branch touches it and that the commit that added it
is not an ancestor, and it searches the index and the branch history for the key name and for the shape of a digest
keyed by `auth.json` (never for a digest value). A throw-away repository with a planted copy proves each of those
checks can see what it looks for. The four runs remain in the history of the two older vehicle branches,
`vehicle/pi-live-matrix` and `vehicle/pi-live-matrix2`, which were never pushed and are left untouched. Whether to
delete them is an operator decision; they must not be merged or pushed.

No replacement evidence is committed yet. A new run needs the real pi and is owed to an operator-approved live
window. The hermetic logic suite (`tests/agents/pi/test_pi_live_matrix_logic.py`) is unit-class: it proves the
harness's decision logic, its sandbox self-proof and its write boundary with test doubles, and is never evidence
about pi (§11.4.289). The pi startup helper (`helpers/pi_startup.mjs`) has not been run against the real pi, so the
closures that rest on it are PROVISIONAL (§11.4.290).

## Temp root must be tmpfs (process lifecycle bounds)

The outer refuses to run (exit 2, nothing created) when its temp root (`TMPDIR`, default `/tmp`) is not a tmpfs. Set
`TMPDIR=/dev/shm` on a host whose `/tmp` is on disk.

Why, measured on the development host (16 CPUs, 1-minute load 68 to 98) with `tests/agents/pi/pi_kill_death_probe.py`, which
builds the harness's sandbox shape, writes one file through the home overlay, SIGKILLs the sandbox's pid 1 and times the end:

| Overlay upper and work dirs on | Runs | Pid 1 gone after the kill | bwrap reaped after the kill |
| --- | --- | --- | --- |
| tmpfs (`/dev/shm`) | 20 | at most 0.011 s | at most 0.016 s |
| a busy ext4 disk | 1 | not within 120 s | not within 240 s |

On the disk, the dying process sat in uninterruptible sleep in `wb_wait_for_completion`: when the last process of the mount
namespace exits, the overlay's unmount syncs the whole upper file system, and on a busy disk that waits for the disk's
write-back. The pid-1 wait in the kernel then holds bwrap too. This is the cause of the earlier timeouts of the lifecycle cases
and of the pid-namespace case that seemed to depend on its context: they depended on the disk's write-back load. tmpfs has no
write-back, so the same kill ends in milliseconds.

The waits after a kill (`REAP_WAIT_S` 10 s and `DEATH_WAIT_S` 15 s) are bounds with a margin of about a thousand times the
measured tmpfs time, not expected durations. Each run stretches them by the run-queue load per CPU (`wait_bounds`: the 1-minute
load average divided by the CPU count, at least 1, at most 8), so a run on a loaded host waits longer before it reports a
process as not reaped or not proven dead. An unproven death keeps the sandbox base in place and refuses the run.

## Hermetic suite: lifecycle census and mutants

The hermetic suite (`tests/agents/pi/test_pi_live_matrix_logic.py`) gives each case a harness temp root on a tmpfs
(`PI_LOGIC_TMPFS`, default `/dev/shm`); its fixtures stay on the suite's own `TMPDIR`, which must not be under `/tmp` or `/dev`,
because the sandbox gets its own `/tmp` and `/dev` and would not see them.

`tests/agents/pi/pi_lifecycle_census.py` enumerates every branch atom of the process lifecycle and the sandbox self-proof (tests,
and/or operands, comprehension filters, the pin checks, except handlers, wait bounds and effect statements) and derives one
mutant per atom. The mutation driver (`tests/agents/pi/test_pi_live_matrix_mutations.py`) runs every derived mutant (group `K`)
with the hand-written ones through the whole suite; a census that is not clean makes the driver report BLIND.

- An atom that no case can tell apart is listed in the census's `EQUIVALENT` table with the reason. There are five:
  - `K_read_bwrap_info_effect_3`: its unregister runs only after the loop condition has already become false.
  - `K_pin_child_operand_1`: a bool is 0 or 1, so the `child <= 1` check refuses it with the same result and message.
  - `K_stop_sandbox_operand_5`: closing an already-closed file object does nothing.
  - `K_outer_effect_7`: `stop_sandbox` always runs after the start and clears the kill hook first; the outer's clear is a second one.
  - `K_outer_operand_3`: `L["dead"]` becomes true only in `stop_sandbox`, which runs only once the base exists.
- A mutant killed only by chance (for example by a `/proc` entry that vanished during a walk) is not counted as covered: in the
  round-3 final runs `K_descends_from_except_1` was killed in one run and survived the next, so it got its own case.
- Fd hygiene is checked by order: a case records the opens, pipes and closes in order, because a freed fd number is reused at
  once and a plain "was this number closed" test passes a leak.
- The suite case `U_lifecycle_census_clean` checks the census itself against the tracked harness. It fails on any text change
  to an atom, so the driver skips it in mutant runs. A mutant must be killed by a case that runs the code path, not by its text.
- Each case has a time bound (`CASE_BOUND_BASE_S` x the load factor, 60 s to 480 s). A case that runs past it fails with
  `CaseTimeout` and its cleanup still runs. So a mutant that hangs fails its case instead of stalling the run.
  - Measured on 2026-12-09: the slowest case took 15 s and the whole suite 85 to 157 s, at a load of 66 to 98 on 16 CPUs.
  - The driver counts its own 3600 s timeout as SURVIVED, never as a kill.

## Roadmap item of this work (owed)

This work has no tracker id yet. It is pull request #57 (Pi live matrix). The sibling live matrices are v74 Phase 2 Tasks 2.2 to 2.4. No plan task number for Pi was found in the repository, so none is claimed here.

Filing a tracker item waits for the id allocator. The operator decision of 2026-12-09 is to build the allocator first, then mint new ids above the highest id seen. Until that item exists, every commit of this work carries `Roadmap-Item: UNFILED - owed`. That trailer is an honest placeholder, not an item id.

Correction record. Commit `e25190dc` has the malformed key `Roadmap item:` (not `Roadmap-Item:`). That commit is already on the published `main`, so it is not rewritten (§11.4.113). This paragraph is the forward correction: read its key as `Roadmap-Item: UNFILED - owed`.

When the item is filed, its id replaces the placeholder in new commits only.
