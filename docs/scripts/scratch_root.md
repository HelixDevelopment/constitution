# scratch_root.sh / scratch_root.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 10 |
| Created | 2026-12-18 |
| Last modified | 2026-12-21T01:00:00Z (revision 10: round mainfix: `CM-KILLPG-PGID-GUARD` fails 0 of the 23 former sites in `tests/lib/test_scratch_root_mutations.py`, `tests/lib/test_scratch_root_runner_mutants.py` and `tests/deps/test_pdftotext_setup_dependency.sh`; prose moved into real comments, shim and guard texts moved into one-line constants each carrying a `killpg-gate:allow` marker with its reason, and the group-1 probe now uses signal 0; revision 9: round hdr_v2_r2: ONE kill recorder (`KILL_SHIM`) on every kill entry point of the guard scenarios, signal x pid-form tables from one definition, zombie-aware liveness in both subreaper contexts, `SR_KILLREC` checked where it is used, decoy precondition, reviewer mutants adopted; revision 8: round hdr_v2_r1: group forms of the guard pinned (mixed group, every call form, forms at or below 1 through a recorder), SR_KILLREC value pinned, control record file helper, FULL_ORACLE decoy control; revision 7: structural replacement round: one containment scenario per guarded call path (`os.kill` and `os.killpg`, derived from the guard text), kill-record wiring pinned and a control run without a record is BLIND, specific full-run oracles, control needles for every runner-mutant kind, 2 new library mutants for the percentage pre-check noise; revision 6: structural round 5: exact tag match, guard wiring and verdict logic pinned by selftests, runner mutants, exact percentage overflow bound, strict Python need_bytes; revision 5: structural round 4: one validated numeric parser in storage_budget.sh, signal guard in the mutation run; revision 4: structural round 3: leading-zero percentage and sizes are decimal, subreaper containment of the mutation run, S2 follow-ups; revision 3: structural round 1: numeric inputs validated, strict arguments, private created directories, never-raising cleanup, unreadable `HELIX_WORK_DIR_FILE` is a configuration error) |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [The location rule](#the-location-rule)
- [Arguments and environment](#arguments-and-environment)
- [Exit-code contract](#exit-code-contract)
- [Cleanup and the descendant stop](#cleanup-and-the-descendant-stop)
- [Edge cases](#edge-cases)
- [Tests](#tests)
- [Related scripts](#related-scripts)

## Overview

`scripts/lib/scratch_root.sh [--copy] [--skip-undeclared] PREFIX NEED_BYTES` prints a fresh private directory for a test and
`scripts/lib/scratch_root.py` is its Python front end (`make_base`, `make_copy_base`, `make_or_exit`). It is the ONE authority that
decides where a test puts its scratch data (§12.9: free-space floor, byte budget, no clone in scratch). Nothing is created while the
location is being chosen (no probing `mkdir`), and no host path is hard-coded: the work-data location and the floor are declared data.

## Usage examples

```bash
# scratch: small temp data; the operator's TMPDIR is kept when the location rule accepts it
d="$(HELIX_WORK_DIR=/data/work bash scripts/lib/scratch_root.sh mytest_ 268435456)" || exit $?
# copy: an isolated checkout copy (a shared clone, a worktree); goes only to <work>/copies, never to TMPDIR
c="$(HELIX_WORK_DIR=/data/work bash scripts/lib/scratch_root.sh --copy mycopy_ 1073741824)" || exit $?
```

```python
import scratch_root
base = scratch_root.make_or_exit("mytest_", 1 << 28, skip_undeclared=True)   # exit 1 refused, 2 BLIND, 77 SKIP
```

## The location rule

A candidate location is resolved with `realpath -m` (symlinks followed, relative paths anchored) and is REFUSED, without a fallback
to a different location of the same class, when it lies under `/tmp` (a sandbox puts a tmpfs there), under the PASSWD home (the
`getent` home of the effective uid, resolved the same way; never `$HOME`), or inside this repository checkout. The prefix test is by
path component: `/home/a2` is not under `/home/a`. A location the caller DECLARED as the work-data location (`HELIX_WORK_DIR`, the
first line of `HELIX_WORK_DIR_FILE`, the colon list `HELIX_WORK_VOLUMES`) is exempt from the home and checkout checks, with two limits:
`/tmp` stays refused, and a declared root inside the checkout is accepted only as the gitignored `.helix/work` area (R4-3). A relative
declared root is ignored. A first line of `HELIX_WORK_DIR_FILE` that is empty or only blanks declares nothing (the SKIP applies); a first line with blanks before a path is a declaration, relative and therefore ignored (exit 2, never SKIP). Scratch mode tries TMPDIR first (anchored, resolved, validated), then `<root>/tmp` of each declared root in
order; copy mode never uses TMPDIR and uses `<root>/copies`.

## Arguments and environment

| Name | Meaning |
| --- | --- |
| `--copy` | isolated checkout copy: only `<declared root>/copies` |
| `--skip-undeclared` | only when NOTHING is declared (no `HELIX_WORK_DIR`, no usable first line of `HELIX_WORK_DIR_FILE`, no `HELIX_WORK_VOLUMES`) and TMPDIR is not usable: print `SKIP reason=work_dir_undeclared` and exit 77 instead of 2 (units judged by the full-suite runner). A declared location that is refused or unusable stays exit 2, and so does a `HELIX_WORK_DIR_FILE` that is set but cannot be read (missing, a directory, no permission): a declaration that was made and cannot be read is a configuration error, never "nothing declared" |
| `PREFIX` | non-empty, no slash, not starting with a dash |
| `NEED_BYTES` | non-negative decimal integer byte budget that must fit above the floor, at most 18 significant digits (leading zeros do not count and never mean octal); a longer number is exit 2 |
| (anything else) | exactly `[--copy] [--skip-undeclared] PREFIX NEED_BYTES`: an extra or misplaced argument (`PREFIX 1024 --copy`) is exit 2, it is never ignored |
| `HELIX_WORK_DIR`, `HELIX_WORK_DIR_FILE`, `HELIX_WORK_VOLUMES` | the declared work-data location(s), tried in that order |
| `STORAGE_FLOOR_MIN_BYTES`, `STORAGE_FLOOR_PCT` | the declared floor; the environment wins over `config/scratch_work.conf` (the first line of a duplicated key wins); none declared means exit 2 (no invented default). Both must be plain integers of at most 18 digits (exit 2 otherwise, from the environment and from the config file alike); the measured free space is checked the same way, and with a percentage floor the volume size must not exceed 2^63/99 (the product would wrap). A leading zero is decimal everywhere (`STORAGE_FLOOR_PCT=050` is 50 percent, `08` is 8, `099` is 99; a zero-padded volume size likewise): `storage_budget.sh` reads every number in arithmetic with `10#` (review S2-1, S2-13). A PREFIX may not start with two dots (S2-9); the leaf is set to mode 0700 whatever the umask (S2-10) |

## Exit-code contract

| Code | Meaning |
| --- | --- |
| 0 | a directory was printed |
| 1 | refused: the free-space floor is not met or the budget does not fit above it |
| 2 | BLIND: usage error (including an unexpected argument), a number that is not a usable integer (too many digits), no acceptable location, no passwd home, no declared floor, a failing space measurement, or a declared root whose nearest existing ancestor is not a writable directory |
| 77 | only with `--skip-undeclared`: no work-data location is declared (SKIP, reason `work_dir_undeclared`) |

## Created directories

A base or declared root that has to be CREATED (`mkdir -p`, with its missing parents, `tmp/` or `copies/`) is made under `umask 077`, so it is
mode 0700 even when the caller's umask is 000; the leaf from `mktemp -d` is 0700 as well. A directory that already exists keeps its mode.

## Cleanup and the descendant stop

The caller owns removal. `scratch_root.py` removes every directory it made at normal exit and on SIGTERM, SIGINT and SIGHUP (exit
128+n). Before removing, it stops the process's descendants: it walks the parent chain recursively from `/proc` (zombies skipped, own
uid only), sends SIGTERM to each pid, waits up to 15 s for them to finish their own cleanup, then sends SIGKILL to what is left.
It signals single pids only, never a process group (§11.4.263). Limits: a process that was reparented earlier (a double fork)
cannot be reached, and SIGKILL of the process itself leaves its directories in the work-data area (never in the checkout).

The cleanup never raises: every OS call of the removal is guarded, each base is handled on its own (one that cannot be removed does not stop the
next), stopping descendants happens at exit even when no base is left, a failing step cannot change the exit status of a signal (always 128+n, in
`finally`), and `remove()` of a base made by another process (a forked child) does nothing. A base made from a worker thread is registered and
removed at exit (signal handlers can only be installed from the main thread; a later call from the main thread installs them).

## Edge cases

Each of these is pinned by a behavioural case; the table of decisions, the case that proves each and the mutants that case kills is
[`../findings/scratch_root_decision_inventory_2026-12-18.md`](../findings/scratch_root_decision_inventory_2026-12-18.md).

- A symlink that lies OUTSIDE the checkout but leads INTO it (as `TMPDIR` or as a declared root) is judged by its target: refused, nothing is
  created inside the checkout. A declared root that is a symlink to `.helix/work` is accepted and the printed path is the resolved one.
- A symlinked passwd home is compared resolved; a symlink leading into `/tmp` is refused; `TMPDIR` equal to the home, the checkout or `/tmp`
  itself is refused; a name that only shares a prefix (`/home/a2` against `/home/a`) is accepted.
- A passwd home of `/` contains every path: every undeclared location is refused (exit 2), a declared work location still works.
- A missing passwd entry (exit 2), a failing `df` (exit 2), a declared root whose nearest existing ancestor is a file, is not writable or
  is not searchable (exit 2, reason `not a writable directory`), a base that cannot be created although its ancestor is writable (a
  300-byte name component: exit 2, empty output) and a prefix too long for `mktemp` (exit 2, empty output). The library never exits 0
  with an empty or missing directory, and a shell caller must still refuse an empty path itself (`tests/agents/pi/test_pi_live_matrix_logic.sh` does).
- The directory is fresh (two calls give two names, the second is empty), private (mode 0700, owned by the caller, also under `umask 000`)
  and named `PREFIX` plus 8 random characters.
- `scratch_root.py`: only the process that made a base removes it (a forked child that exits does not touch the parent's bases, and its
  own bases go at its own exit); `remove()` takes exactly a base it made (not its parent, a sibling, a same-prefix name, a subdirectory,
  an empty string, `/`, or a link to one) and judges the resolved path; cleanup never follows a symlink, never changes the mode of what a
  link points to, makes an unreadable base and unreadable subdirectories removable, and never raises.

## Tests

`tests/lib/test_scratch_root.sh` (location rule, floor, budget, exit codes), `tests/lib/test_scratch_root_py.py` (cleanup, signals,
descendant stop: recursion, single pids, grace, SIGKILL pass) and `tests/lib/test_scratch_root_mutations.py` (hand-written reviewer
mutants plus mechanically derived single-point mutants of every exit code, return code and comparison; a survivor that is not listed as
equivalent with a reason fails the run). The runner applies each mutant to a private copy, refuses a mutant that does not parse (INVALID,
exit 3, never counted as a kill) and takes `--jobs N` for parallel mutants, `--count` and `--check-doc`. The caller wrapper of the pi logic
suite is mutated as well. The count below is checked by `python3 tests/lib/test_scratch_root_mutations.py --check-doc`:

Mutants: 282 (217 hand-written, 65 derived mechanically, 11 judged equivalent)

Containment of the mutation run (review S2-3 and R3-1, section 11.4.263 effect class): two layers, and only the second is structural. (1) The runner marks itself a child subreaper (`prctl(PR_SET_CHILD_SUBREAPER)`) and proves it with a real orphan before the first mutant (`SUBREAPER OK: ...`; `--selftest-subreaper`), so a process orphaned by a test is adopted by the runner while the runner lives. Measured truth: when the runner itself is SIGKILLed, an orphaned test is adopted by `systemd --user` (or init), so the subreaper does NOT protect that case. (2) Every mutated and control copy of `scratch_root.py` gets an injected guard prologue that replaces `os.kill` and `os.killpg`: a real signal goes only to a process whose `/proc/PID/environ` holds the entry `SR_TAG=<this run's tag>` as a WHOLE NUL-separated entry (never a prefix or a substring: a tag that only starts with this run's tag, another variable name that ends in `SR_TAG` and a value that quotes the text are all refused); any other target is appended to the `SR_KILLREC` record as refused and is never signalled, whatever mutant (RP5, D3, N51) walks outside the tree. The runner itself sets `SR_KILLREC` to one record file per tag (in its own `srmut_` base) and `test_scratch_root_py.py` passes it on to its probes, so a real run records every signal the guarded probes send (the runner prints `KILLREC lines recorded by the guard: real=N refused=M`); the shell test starts no signalling code and has no record. The wiring is pinned (review hdr_r5 N3): `--selftest-verdicts` asserts that the per-tag environment sets `SR_TAG` and `SR_KILLREC` and that a record without a `real` line, or no record file at all (`control_killrec_blind`, RVR7), is BLIND, and the python suite asserts the VALUE of the `SR_KILLREC` it hands to its probes, not only its presence (RVR4), and a real run whose control copy produced no `real` line stops with `BLIND: no kill record from the control run` (exit 2). `--selftest-sigkill` proves it with a stand-in runner SIGKILLed mid-RP5 (the outsider stays untouched; with the guard off it is signalled), `--selftest-guardtag` runs one scenario per guarded call path, the list being derived from the guard text (`os.kill`: the exact tag match; `os.killpg`: four single-member groups, one exactly tagged and three near misses, and group 1 refused whole) with a negative control for each (a substring guard, a killpg that signals members without the tag check, a killpg that does not refuse group 1) and fails when a guarded call has no scenario (review hdr_r5 N2); since review hdr_v2_r1 F1 it also runs the GROUP forms (`guardgroup_run`): a real mixed process group of our own (`sh -c "env -u SR_TAG sleep & exec sleep"`: a tagged leader and an untagged member) where `kill(untagged)`, `kill(tagged)`, `kill(-L)` and `killpg(L)` must leave the untagged member alive and recorded refused, and, through a RECORDER that replaces `os.kill` before the guard captures it (never a real signal, section 11.4.263), `kill(0)`, `kill(-1)`, `killpg(0)` and `killpg(1)`, which must deliver nothing and, for the two `killpg` forms, leave exactly one `refused-pg` line and no line after it; the faulty guards RVR2 (`tagged(abs(pid))`), RVR3 (no `return` after `refused-pg`) and RVR3c (a tagged leader signals the whole group) must fail it, `--selftest-guardwiring` pins that `run_tests` refuses (BLIND, exit 3) a control or mutant copy that does not end with the guard, so a runner that stops guarding the real copies cannot run (review hdr_s4 F1, F2), `--selftest-verdicts` pins the exit codes, the BLIND decision and the checks of `--selftest-sigkill` by fault injection, `--selftest-serial` pins the walk-root set (RP5, D3 and N51 each) that runs alone after the parallel pool, and `--selftest-tmpclean` pins the sweep of `/tmp/sr_t.<tag>`. A SIGTERM, SIGINT or SIGHUP to the runner also removes its own `srmut_` base (S2-4). After a hard kill of the runner (SIGKILL) tagged leftovers can remain for a while (a writer process survived 120 s in 2 of 2 reviewed driver runs, cause UNCONFIRMED) and `/tmp/sr_t.<tag>` stays: find them by the tag (`SR_TAG=<tag>` as a whole entry of `/proc/PID/environ`), never by a name pattern (review hdr_s4 F13). The runner's own mutants are pinned by `tests/lib/test_scratch_root_runner_mutants.py` (G1-G22 except the judged equivalent or unpinned ones G5, G6, G10, G17, G19, plus RV3, RV3b, RV10, RV10b, RV10c, RV10F and RV11 of review hdr_r5, and RVR2, RVR3, RVR3c, RVR4 and RVR7 of review hdr_v2_r1; 29 mutants). RVR10 (`pid <= 1` changed to `pid == 1` in the guard's `tagged()`) is judged EQUIVALENT and has no mutant: for pid 0 and every negative pid the guard then reads `/proc/<pid>/environ`, which does not exist (`Path('/proc/0/environ')` and `Path('/proc/-1/environ')` raise `OSError`, so `tagged()` still returns False), and pid 1 is refused in both forms; the only difference is a failed read instead of an early return (measured on this host in review hdr_v2_r1, probe `group_form_probe.py`: identical deliveries and records). The oracle of the full-run mutants is itself controlled: a decoy runner mutant that ends rc 3 for a reason other than `GuardMissing` must be judged SURVIVED (a rc-only oracle would call it KILLED; reviewer mutant RVR9).

A mutation run starts many test processes. The runner gives every mutant its own `TMPDIR` and `SR_TAG`, reaps (SIGKILL, single pids) every process that carries the tag after each test file, on SIGTERM, SIGINT, SIGHUP and at exit, and ends with `LEFTOVER processes tagged by this run: 0` (exit 3 otherwise); `test_scratch_root_py.py` asserts the same for its own processes. A hard kill (SIGKILL) of the runner AND of its test can still leave a tagged process (the reviewer saw a writer survive about 120 s in 2 of 2 direct-driver runs; the cause is UNCONFIRMED) and `/tmp/sr_t.<tag>`: find it by the tag in `/proc/<pid>/environ` (`SR_TAG=srmut_...`) and stop that single pid; nothing else is cleaned for you.

The runner is itself mutated by `tests/lib/test_scratch_root_runner_mutants.py` (review hdr_s4 F14): 47 mutants of the runner and of the suite's `tagged_pids()` (guard always true, substring tag match, SIGTERM passing the guard, unrecorded refusals, an unguarded control or mutant copy, a dropped wiring or verdict check and so on) on a private mirror of the tree; each must be killed by a runner selftest, by a single-mutant real run ending in BLIND with the exit code and text pinned per mutant (a bare BLIND line is no oracle: every run prints one in its VERDICTS line), or by the Python suite. Every kind has an unmutated control that runs first (the selftests, the Python suite, a single-mutant real run). `--check-census` asserts that the generated census block of `docs/guides/full_suite_runner_guide.md` equals the manifest (exit 0 or 1); a change of a manifest row of this item is followed by `bash scripts/run_full_suite.sh --sync-guide` and this check (review hdr_r5 N1). It is a manual convenience check with NO automatic caller; a stale census is caught automatically by `CM-FULL-SUITE-MANIFEST-COMPLETE` and by `bash scripts/run_full_suite.sh --verify-manifest` (review hdr_v2_r1 F5). Stated, not hidden: G5, G6 and G17 are equivalent for a non-root runner, G19 (the adoption check inside `--selftest-subreaper`) cannot be made to differ without a kernel that does not adopt, and G10 (the storage-budget test run against the checkout library) shows only in a real run as a storage-budget survivor.

Kill recorder (review hdr_v2_r2, class: a real signal syscall reachable from test code, and kill-recording checks that cover one signal, pid form, entry point or context only). Every child process of `--selftest-guardtag` installs `KILL_SHIM` BEFORE the guard prologue: it replaces all four entry points (`os.kill`, `posix.kill`, `os.killpg`, `posix.killpg`) and blocks `signal.pidfd_send_signal`. The shim never delivers a signal to a pid or pgid of 1 or less (0, 1, -1, and every group form at or below 1), never to a process that is not a descendant of the harness, and never at all in record-only mode; a harmless `kill(self, 0)` through each entry point is logged first and the child aborts when the four probe lines are not there, so a guard that captures `posix.kill` (RM6) or a faulty guard that lets a form through (RM2, RM3, RM8, RM9, RVR3) reaches only the recorder. `selftest_recorder` pins the shim on its own (entry point x signal x pid form, three modes). The scenarios are crossed with every signal the library sends (`SIGS` = SIGTERM, SIGKILL) and every form (`PID_FORMS`) from one table each; the group scenario runs with the runner as a child subreaper and without (`CONTEXTS`), and a member counts as signalled when it is gone, a zombie or dead (state Z or X) or out of its group, because a killed member stays a zombie in a subreaper context (RM1; with the recorder a silent group signal is also seen as an extra forwarded call, so the zombie rule is defence in depth, pinned directly by `selftest_verdicts` on a real zombie, RS7). The harness itself signals only through `harness_kill`, which refuses a pid that is not an int above 1. `SR_KILLREC` is checked where it is used: every probe start of the suite (RMK1) and `run_tests` for the tag it is given (RMK2); a mutant that survived every test file must have a kill record with real lines, at least half the control's (`killrec_problem`; measured run-to-run variance of the control's count: 22 against 23). RM5 (member scan by session id) is judged equivalent by reasoning: the scan only chooses which pids are looked at and every member still passes the exact-tag check, and the scenario's `setsid` makes session id equal pgid; RM6 is equivalent under the recorder. The decoy control (rc 3 with the TMPCLEAN text) asserts its own precondition (N5). Not claimed: a shim mutant combined with a faulty guard is deliberately NOT a runner mutant (it could reach a real syscall); the per-mutant record check in the full run (`killrec_problem`) has a unit pin but no runner mutant of its call site.

The structural replacement round did NOT repeat the full run of the 282 mutants; it ran the runner selftests, the runner mutants and the three library suites (146, 199 and 99 checks). Last recorded runs (structural round 4, `--jobs 3`, fake HOME, `TMPDIR` and `HELIX_WORK_DIR` outside the checkout): one full run of the 270 mutants on the round-4 tree: killed 257, equivalent 10, survived 3 (`SBP4`, `SBP5`, `NM11`), leftover processes 0. The three were handled afterwards (`SBP4` judged equivalent with a proof, a test added for `SBP5` and for `NM11`) and the affected mutants re-run on the final tree: killed 8 of 9 selected, `SBP4` equivalent, survived 0; the final 270 were NOT re-run as one single full run after those last test additions. The mutation runner now also runs `tests/lib/test_storage_budget.sh` against each mutant copy that the first two test files did not already kill (the floor library's own suite kills the floor-library mutants). Details: `docs/findings/scratch_root_decision_inventory_2026-12-18.md`.

Round mainfix (kill-gate cleanliness, 2026-12-21): `CM-KILLPG-PGID-GUARD` had failed on 23 sites in the test files of this item since 2026-12-19. They are resolved by restructuring, never by building strings from fragments and never by a gate change: (a) prose that spelled a group kill (three docstrings, one failure message) became real comments or plain words; (b) the guard text `GUARD_PROLOGUE` and the shim text `KILL_SHIM` are now assembled from raw-string parts around single-line constants (`_GP_KILLPG_DEF`, `_KS_INSTALL`, `_KS_PROBE`, `_KILLPG1_PROBE`, `_GROUP_A_CALLS`) that each carry the audited `killpg-gate:allow <reason>` marker, so the gate prints every one as `ALLOWED`; the assembled texts are byte-identical to the earlier ones (same sha256 measured before and after), and the two mutants that edited the old text (`RVR3c` in both runners) now edit the new constant line; (c) table rows that name an entry point (`"killpg"`, `"os.killpg"`) carry the same marker on their own line; (d) the one probe that executes a group-1 call in a child now sends signal 0, because the guard refuses a group of 1 or less before it looks at a member whatever the signal, so the refusal check keeps its meaning (the record `refused-pg pid=1 sig=0` is asserted) while a leak of that call, a guard defect and a shim defect together, could only deliver a null signal. The faulty guard that stops refusing group 1 (`GUARD_NEG`) and `RVR3` still fail `--selftest-guardtag`. The gate run over the three files reports 17 `ALLOWED` lines and 0 findings.

The judged-equivalent mutants and their reasons are listed in the `EQUIV` table of that file and, with the evidence, in the inventory.

## Related scripts

[`storage_budget.md`](storage_budget.md), [`helix_work_dir.md`](helix_work_dir.md),
[`../guides/work_data_and_storage_guide.md`](../guides/work_data_and_storage_guide.md), [`../faq/work_data_and_storage_faq.md`](../faq/work_data_and_storage_faq.md).
