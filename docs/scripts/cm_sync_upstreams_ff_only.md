# cm_sync_upstreams_ff_only.sh — the fast-forward-only sync engine cannot push, force or rewrite

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A static-plus-oracle gate over `scripts/sync/sync_all_upstreams.py`. It asserts
that the engine **can start a process at exactly one place**, that this place puts
every argument list through `check_git_args` and the safe configuration, that it
**can send a signal at exactly one place** (guarded), and that the argument shapes
it accepts can never push, force, rewrite or delete.

Check families:

1. **STATIC (Python AST; the file is never imported for this part)**
   - import allow-list — only `argparse, concurrent.futures, datetime, errno,
     fcntl, hashlib, json, os, re, select, shutil, signal, stat, subprocess, sys,
     tempfile, threading, time`; no `from` import, no alias, no import below module
     level (one exact two-statement git-env scrub exception);
   - attribute allow-list — every use of an imported module is one exact dotted
     name from a fixed list; a bare module name is refused, so `os.system`,
     `subprocess.call`, `sys.modules` cannot appear in any spelling;
   - one spawn point, one signal point — `subprocess.Popen` / `DEVNULL` / `PIPE` /
     `TimeoutExpired` only inside `proc_run_git`; `os.killpg` / `os.getpgid` /
     `signal.SIGKILL` / `os.waitid` only inside `proc_kill_group`.
2. **CALL-SITE ORACLE** — a `SITES` table of every git call site with its literal
   allow-listed argv and its bounded answer statuses; the live tree must match it
   exactly (count, argv, `ok=` sets). An injected `exit 128` must be handled as the
   table declares at that site: `blind` when 128 is not declared, `failed` only
   when it is.
3. **CONTROL NEEDLE** — accepted shapes must still be accepted, so the refusals
   above are not proof by over-restriction.

## Prerequisites

- `python3` (BLIND if absent: `exit 2`).
- The engine file and its call-site oracle readable (BLIND if unreadable).

## Usage examples

```bash
bash scripts/gates/cm_sync_upstreams_ff_only.sh

# print the call-site oracle as TSV and exit 0, checking nothing
bash scripts/gates/cm_sync_upstreams_ff_only.sh --print-sites
```

`--print-sites` is informational: it checks nothing and its `0` is **not** a PASS
(§11.4.1). `tests/sync/test_faults.sh` uses it to know what an injected `exit 128`
must become at each call.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS — engine matches the AST allow-lists, the call-site oracle, and the needle |
| `1` | FAIL — a forbidden shape, a drifted call site, or a failed needle |
| `2` | BLIND — `python3` missing, engine/oracle unreadable, bad `--root`, unknown argument, or no call sites found |

`exit 128` appears in this gate's *text* only as the modelled git answer status
and as a fixture value — it is **not** an exit code of this gate. A grep-based
inventory that reports `128` here has matched prose, not behaviour (§11.4.273).

## What a FAIL means, and the top three causes

1. **A new spawn or signal point appeared.** Someone added `subprocess.run`
   outside `proc_run_git`, or a `os.killpg` outside `proc_kill_group`. Fix: route
   through the allowed helpers.
2. **A call site drifted from the oracle.** New argv, a widened `ok=` set (for
   example accepting `128` as a clean answer at a write guard), or a dropped
   `want=`. Fix the site, then update the oracle in the same reviewed commit —
   never update the oracle alone.
3. **The needle failed.** Every accepted shape is now refused, which means the
   allow-lists are over-broad and the "0 forbidden shapes" verdict was achieved by
   forbidding everything.

## How §1.1 proves it is not decoration

The `REFUSE` / `ACCEPT` tables are the mutation set: `%d/%d forbidden shapes
refused` and `%d/%d accepted` are printed on every run, so a table entry that
stops being exercised is visible in the counts. To prove a specific guard bites,
drop one `want=` from the oracle and re-run: the call-site comparison must fail.

## Control-needle aspect (§11.4.201(7)(b))

The needle is the accepted-shape table: without it, "no forbidden shape found" is
indistinguishable from "the scanner sees nothing". The final summary line prints
`control needle %d/%d accepted` — read those two numbers, not just the verdict.
If they are `0/0`, every refusal in the run is unproven.

## Internal behaviour

Runs one embedded Python program that parses the engine with `ast`, applies the
allow-lists, verifies the single-spawn/single-signal scoping by nearest enclosing
`def`, then evaluates the `SITES` oracle against the parsed call graph, evaluates
`REFUSE`/`ACCEPT`, and prints the summary line.

## Related scripts

- `scripts/sync/sync_all_upstreams.py` — the engine under test.
- `scripts/sync/push_all_upstreams.sh`, `scripts/sync/verify_upstream_parity.sh`
  — the §11.4.299 runtime tools this gate protects.
- `cm_installer_no_push_no_force.sh` — the installer-script sibling.

## Last verified date

2026-12-04 (read against `scripts/gates/cm_sync_upstreams_ff_only.sh`, 912 lines).
