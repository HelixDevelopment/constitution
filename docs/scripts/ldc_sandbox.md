# ldc_sandbox — guide

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-21 |
| Last modified | 2027-01-01T19:00:00Z |
| Status | active |

## Revision history

- 6 (2027-01-01): `pack/loose-<hash>.{pack,idx,rev,...}` (written and kept by the `loose-objects` task of `maintenance.strategy=incremental`, i.e. what `git maintenance start` sets up) and `pack/.tmp-<pid>-pack-<hash>.promisor` are accepted; the object dir listing is retried up to 3 times before it refuses (a directory that vanishes during a concurrent gc); the derivation claim is corrected (below); `objects/schedule.lock` stays refused (PR 206 round 4, R3-1..R3-5).
- 5 (2027-01-01): object dirs are content-checked at every depth against the names git itself writes (locks, temp files, quarantine dirs included), a failed listing and a missing `find` refuse (fail closed), measured TOCTOU window, measured case counts (PR 206 round 2).
- 4 (2027-01-01): alternates object dirs shape-checked and re-checked at launch, `/home/sandbox` asserted empty tmpfs, stated TOCTOU remainder (PR 206 round 1).
- 3 (2027-01-01): `/home` stub layout check (CON-PENDING-V74-LDC-SANDBOX-HOME-BLIND).
- 2 and earlier: see git history.

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Dependencies](#dependencies)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/lib/ldc_sandbox.sh`.

## Overview

Trusted library, sourced by the first block of `ldc_judge.sh`'s `main()`. It runs every process that can execute candidate-influenced code (INV-2 of the structural
replacement of the landing-check judge). Chain, outermost first: `env -i ... systemd-run --user --scope -p MemoryMax -p MemorySwapMax=0 -p TasksMax -p OOMPolicy=continue`
(fallback `prlimit`) -> `timeout -s KILL` -> `python3 -I -S` closing every fd above 3 (fd 3 is kept for bwrap's `--json-status-fd`) -> `bwrap --unshare-all --die-with-parent --new-session`
with `/usr` and `/etc` bound read-only, size-bounded tmpfs `/tmp` and `/home` (empty, 16 MiB), the candidate clone read-only, a purpose-built git dir (`G`: C's HEAD, a minimal config, an
index copy, no refs) mounted read-only over `C/.git`, C's object dirs (and the alternates chain) bound read-only at their own paths, the staged closure read-only, `--clearenv` and a safe
`GIT_CONFIG_COUNT` set. Limits are host-adaptive (memory = MemAvailable/4/(live judges+1) within 256 MiB..8 GiB; tasks 128..4096; tmp = mem/4, at most 1 GiB). The log drain keeps the first
256 KiB, counts the rest and keeps draining so the real exit status survives. Out-of-memory and task-limit kills are read host-side from the cgroup counters and give `FAIL-resource-limit`
(never acceptable); a bwrap setup failure or a child that never started is BLIND.

Before use `ldc_sb_probe` runs a property probe through the real chain: NoNewPrivs, only fds 0-2, a non-identity uid map, only `lo`, a refused connect to a judge-side listener, a private pid
namespace, read-only C/S/C-git, `C/.git/config` equal to G's, `/home` a tmpfs holding only `sandbox` (itself an empty tmpfs dir) and, when C, an object dir or S lives under `/home`, the empty ancestor directory stubs bwrap creates on the way to those paths (CON-PENDING-V74-LDC-SANDBOX-HOME-BLIND: the probe lists `/home` and every stub from inside and compares with the layout computed from the bound paths; host home content, a non-tmpfs stub or a file in a stub still fails; this covers content that is NOT bound by an object dir of the alternates chain, see below), tmp size, cwd = / (review F3), a small environment, and the cgroup limits read host-side. Any failed property is BLIND.

### Object dirs and the alternates chain (review round 1, F1)

The expected `/home` layout is computed from the paths the sandbox binds, and the object dirs of C's alternates chain are among them, so the layout check alone cannot notice an alternate that itself points at real home content (the entry would be "expected"). Therefore every object dir is checked by `ldc_sb_objdir_check`: absolute and normalised, named `objects`, a real directory (not a symlink), not equal to or containing a home directory of the uid (`$HOME` raw and resolved, the passwd entry), the candidate clone or the staging dir, and every entry at every depth must be a name git itself writes (below). The check runs in `ldc_sb_build_gitdir` and again, with a resolved-path equality test, in `ldc_sb_launch` immediately before every launch (`ldc_sb_objdirs_recheck`, every object dir of the chain), so a swap to a symlink or foreign content between init and launch is refused.

**What is accepted (the class inventory of files git writes in an object dir, round 2 R2-1 / R2-4).** Derived from a strace (`-f`, openat, mkdir, rename, unlink) of git 2.53.0 running commit, `add` with `core.fsyncMethod=batch`, `gc`, `maintenance run` (gc, commit-graph, loose-objects, incremental-repack), `commit-graph write` (split and not), `repack -adb`, `--cruft`, `--geometric --write-midx`, `multi-pack-index write` (`--bitmap`, `--incremental`), `update-server-info`, a push to a bare repository (quarantine dir) and `index-pack --rev-index`, plus the name templates compiled into the git binary (`strings`). Regular files and the listed directories only; symlinks, fifos, sockets and every dotfile other than the pack temporaries are refused; a quarantine dir is held to the same set. XXXXXX = mkstemp's 6 characters `[A-Za-z0-9]`, H = 40 or 64 hex:

| Where | Accepted names | Source |
| --- | --- | --- |
| `objects/` | `<2 hex>/`, `pack/`, `info/`, `maintenance.lock` (held for the whole run of `git maintenance run`, observed `openat O_CREAT\|O_EXCL` then `unlink`), `tmp_obj_XXXXXX`, `bulk_fsync_XXXXXX`, `bitmap-ref-tips_XXXXXX`, `loose-object-idx`, `loose-object-idx.lock`, `tmp_objdir-<name>-XXXXXX/` (`incoming`, `bulk-fsync`), `incoming-XXXXXX/` | strace (all but the two `loose-object-idx` names) and `strings` (`loose-object-idx`, not produced by the battery) |
| `<2 hex>/` | 38 hex (62 for sha256), `tmp_obj_XXXXXX` | strace |
| `info/` | `alternates`, `packs`, `commit-graph`, each also with `.lock`; `packs_XXXXXX`; `commit-graphs/` | strace |
| `info/commit-graphs/` | `commit-graph-chain`, `commit-graph-chain.lock`, `graph-H.graph`, `tmp_graph_XXXXXX` | strace (chain, graph), `strings` (`tmp_graph_XXXXXX`; the `.lock` is git's lockfile API name) |
| `pack/` | `pack-H.{pack,idx,rev,bitmap,keep,promisor,mtimes}`, `loose-H.{pack,idx,rev,bitmap,keep,promisor,mtimes}`, `tmp_{pack,idx,rev,bitmap,mtimes}_XXXXXX`, `.tmp-<pid>-pack-H.{pack,idx,rev,bitmap,mtimes,promisor}`, `multi-pack-index`, `multi-pack-index.lock`, `multi-pack-index-H.{bitmap,rev}`, `multi-pack-index.d/` | strace (pack, idx, rev, bitmap, `.tmp-`, midx, midx lock), `strings` (keep, promisor, mtimes names, `tmp_*`), a REAL run, not the strace (`loose-H.*` and `.tmp-<pid>-pack-H.promisor`, see the correction below) |
| `pack/multi-pack-index.d/` | `multi-pack-index-chain`, `multi-pack-index-chain.lock`, `multi-pack-index-H.{midx,bitmap,rev}`, `tmp_midx_XXXXXX` | strace (chain), `strings` (the rest) |

**Correction of the derivation claim (round 4, R3-5).** The strace battery above did NOT contain `pack/loose-<hash>.*`. Those names were found by a real run: two `git maintenance run --schedule=daily` under `maintenance.strategy=incremental` (git 2.53.0) write `pack/loose-<hash>.{pack,idx,rev}` and keep them; the library refused them in rounds 2 and 3 (a legitimate repository that had run maintenance was refused, fail closed: an availability problem, not a hole). `pack/.tmp-<pid>-pack-<hash>.promisor` was added as a reviewer-observed name, not from the first strace. `objects/schedule.lock` was looked for (strace of daily, hourly and weekly runs, twice each, openat/rename/unlink) and git did not open it, so it is NOT accepted. Tests: `P R3-1` (a real incremental maintenance, the source dir and the `--shared` clone through `ldc_sb_build_gitdir`), `loose-pack-family`, `tmp-promisor`, and the refusals (`loose-x.pack`, short hash, foreign extension, a directory or a symlink named `loose-<hash>.pack`, `.tmp-<pid>-loose-`, `schedule.lock`).

**Listing retry (round 4, R3-3).** A concurrent `git gc` can remove a directory between `find`'s readdir and its descent (1 of 234 samples in the round-3 review), which made `find` fail once and the check refuse. The listing is now tried up to 3 times; a listing that fails all 3 times (an unreadable directory, a missing `find`) still refuses, and a bad entry is still refused on a successful attempt (`-ignore_readdir_race` is not used). Tests `P R3-3`.

Why this list exists: the judge's candidate clone is made by `pr_landing_check.sh` with `git clone --shared`, so the source repository's `.git/objects` is an alternate of the clone and is bound into the sandbox. An earlier shape check (round 1) accepted only top-level `incoming-*`, `tmp_*`, 2-hex dirs, `pack`, `info`, and in `info/` only `alternates packs commit-graph commit-graphs`, and so refused (judge BLIND, a false refusal) while git itself held `objects/maintenance.lock` or `info/commit-graph.lock`, including during a real `git maintenance run --auto --task=gc` (test `A14`). The contents are now checked too: a foreign file in `ab/`, `pack/`, `info/commit-graphs/` or a quarantine dir is refused (R2-4). The listing is one `find ... -printf '%y%P\0'` of the whole tree filtered by `grep -zvE` against the allowed set; the exit status of every stage of that pipeline is read, so an unlistable directory (mode 0311), a failing `grep` or a missing `find` refuses instead of passing (R2-3); `find`, `tr`, `grep`, `cut` and `getent` are in the tools list of `ldc_sb_tools`.

**Limits, stated honestly.** The layout check does not protect real home content that is reachable by other means: it constrains what the bound object dirs hold and what `/home` holds inside the sandbox, nothing else (a file a check is allowed to read through a path that is bound for another reason, or real content placed into a directory that legitimately has a git object dir's shape, is out of its reach). A swap after the re-check and before bubblewrap's own bind is NOT detected (bwrap binds by path, not by descriptor). Measured upper bound of that window (round 2, 8 runs, host load about 46): 38.6, 40.2, 40.5, 40.7, 43.0, 43.2, 44.2 and 40.5 ms from the end of `ldc_sb_objdirs_recheck` to the first instruction of a sandboxed python child (all binds are done by then), so the window is a few tens of milliseconds, not microseconds (the round-2 reviewer measured 57 to 70 ms under heavier load); the method is `EPOCHREALTIME` after the re-check against `time.time()` printed by the child, one launch per run, with fd 3 open (without fd 3 bwrap does not start; a `strace -f` of bwrap hung in the user namespace and was abandoned). The candidate clone is created privately by the judge, so this needs write access to it or to an alternate it points at. The `tr '\n' '\001'` step in the listing is defensive: GNU grep 3.x with `-z` anchors per record, measured, so that mutant is equivalent on this host. Tests: `tests/release/test_ldc_sandbox_home.sh` cases `O` (shape check), `P` (every class above accepted, including a real git repository after the whole battery, and every refusal), `A` (alternates through the real chain, including the `--shared` clone with locks, a real running maintenance and the swap cases) and `R` (an extra bind under `/home` must make the real probe BLIND). Callers pass canonical paths (`pwd -P`); a path that is not normalised is refused, never rewritten (review F8).

## Usage

Sourced only by `ldc_judge.sh`: `ldc_sb_init <C> <L> <G>`, `ldc_sb_probe <S0> <work dir>`, `ldc_sb_run <S> <script> <log> <timeout> <cap> <args...>`, `ldc_sb_release`.

## Exit codes / failure contract

A bwrap setup failure prints `child-pid` first and then exits 1 with no `"exit-code"` line in the status file (measured, bwrap 0.11.1); that shape, like a missing `child-pid`, means the child never started: `ldc_sb_run` returns 2 and the judge is BLIND. `memory.max` is rounded down to a page by the kernel, so the requested value is page-aligned before the probe reads it back; `sandbox_probe.txt` records `scope_fallback_reason` (why the scope mode was not used, or `none`). A signal kill (rc 137/143) is `FAIL-resource-limit`, never `FAIL-check-changed`.

`ldc_sb_run` returns 0 when the child started (its status is in `SB_RC`, with `SB_CAPPED`, `SB_RESLIMIT`) and 2 when it never started. `ldc_sb_init` and `ldc_sb_probe` return non-zero with `SB_WHY` set.

## Dependencies

bubblewrap 0.11.1 (VERIFIED on this host, unprivileged), systemd-run 259 with a user manager (VERIFIED), `prlimit` from util-linux 2.41.3 (present). The prlimit fallback bounds memory per process, not in total, so it is REFUSED (the judge is BLIND) unless `LDC_SB_PRLIMIT_DECISION` names a recorded operator decision; none is recorded (UNCONFIRMED: whether the operator wants one). `sandbox_probe.txt` carries `scope_mode` and `fallback_decision`.
Missing bubblewrap means BLIND; there is no weaker mode.

## Related scripts

[`ldc_judge`](ldc_judge.md), [`landing_drift_checks`](landing_drift_checks.md).

## Last verified date

2027-01-01 (`tests/release/test_ldc_sandbox_home.sh` 128 passing cases (measured, `RESULT: pass=128 fail=0`): the /home check, alternates-chain refusals, swap-after-init, extra-bind through the real chain, probe script on the host; earlier: `tests/release/test_con446_structural.sh`, 33 cases, host-only gate-logic evidence).
