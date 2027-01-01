# ldc_sandbox — guide

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-21 |
| Last modified | 2027-01-01T17:00:00Z |
| Status | active |

## Revision history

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

The expected `/home` layout is computed from the paths the sandbox binds, and the object dirs of C's alternates chain are among them, so the layout check alone cannot notice an alternate that itself points at real home content (the entry would be "expected"). Therefore every object dir is refused unless it is shaped like a git object directory (`ldc_sb_objdir_check`): absolute and normalised, named `objects`, a real directory (not a symlink), holding only 2-hex dirs, `pack`, `info` (which may hold only `alternates`, `packs`, `commit-graph`, `commit-graphs`), `incoming-*` and `tmp_*`; it must not equal or contain a home directory of the uid (`$HOME` raw and resolved, the passwd entry), the candidate clone or the staging dir. The check runs in `ldc_sb_build_gitdir` and again, with a resolved-path equality test, in `ldc_sb_launch` immediately before every launch (`ldc_sb_objdirs_recheck`), so a swap to a symlink or foreign content between init and launch is refused. A swap in the few microseconds between that re-check and bubblewrap's own bind is NOT detected (bwrap binds by path, not by descriptor); the candidate clone is created privately by the judge, so this needs write access to it, and it is the remaining stated race. Tests: `tests/release/test_ldc_sandbox_home.sh` cases O (shape check), A (alternates through the real chain, including the swap cases) and R (an extra bind under `/home` must make the real probe BLIND). Callers pass canonical paths (`pwd -P`); a path that is not normalised is refused, never rewritten (review F8).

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

2027-01-01 (`tests/release/test_ldc_sandbox_home.sh` 51 cases: the /home check, alternates-chain refusals, swap-after-init, extra-bind through the real chain, probe script on the host; earlier: `tests/release/test_con446_structural.sh`, 33 cases, host-only gate-logic evidence).
