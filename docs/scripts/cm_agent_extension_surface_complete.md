# cm_agent_extension_surface_complete.sh — every Pi extension surface entry classified, or the gate FAILs

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:08:34Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Output and exit codes](#output-and-exit-codes)
- [What it checks (the invariants)](#what-it-checks-the-invariants)
- [Edge cases (each is a case in the test suite)](#edge-cases-each-is-a-case-in-the-test-suite)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview

`scripts/gates/cm_agent_extension_surface_complete.sh` (gate token
`CM-AGENT-EXTENSION-SURFACE-COMPLETE`) enforces the operator invariant in one
sentence:

> Every entry in `~/.pi/agent/extensions/` is **either a registry row the
> installer manages, or explicitly declared external with a reason**. An
> unexplained entry is a FAIL.

The same discipline is applied to the two other surfaces that decide what a Pi
agent can load — the registered **packages** (`~/.pi/agent/settings.json`
`packages`) and the **capability × platform reachability matrix**.

It exists because those surfaces had no owner: `rtk.ts` (a real file written by
the `rtk` CLI) and `pi-model-customize.json` (a package's config data) sat in the
extension directory with no declaration anywhere; two subagent packages were
loaded at once (audit SC-11); and the Lumen/CodeGraph/Jev matrix was never
re-verified after it was first measured (audit SC-07).

## Prerequisites

`bash` ≥ 4.2, `coreutils` (`readlink`, `realpath`, `basename`), `find`.
`python3` is required for the two JSON-dependent sections (registered packages,
capability checks); if it is absent those sections are reported **NOT checked**
and are never silently treated as clean.

## Usage

```bash
# the live host, from the canonical checkout (the shape the pull seam uses)
bash scripts/gates/cm_agent_extension_surface_complete.sh

# a fixture home: no path under the real ~ is ever consulted
bash scripts/gates/cm_agent_extension_surface_complete.sh --home /tmp/fixture/home

# point the canonical-source resolution at another checkout (e.g. a worktree)
bash scripts/gates/cm_agent_extension_surface_complete.sh --root ~/Projects/constitution

# override one data file (what the functional test does)
bash scripts/gates/cm_agent_extension_surface_complete.sh \
  --host-extensions-file /tmp/fx/host_pi_extensions.tsv
```

Options: `--root DIR`, `--home DIR`, `--extensions-dir DIR`, `--settings FILE`,
`--extensions-file F`, `--host-extensions-file F`, `--host-packages-file F`,
`--capabilities-file F`, `--quiet`, `-h|--help`.

## Output and exit codes

Every line is prefix-tagged: `PASS`, `FAIL`, `WARN`, `PENDING`, `GAP`, `INFO`,
then a final `VERDICT:<PASS|FAIL|PENDING|BLIND>`.

| Exit | Meaning |
| --- | --- |
| 0 | PASS — every invariant holds |
| 1 | FAIL — at least one invariant is violated |
| 2 | usage error, or a data file missing / unreadable / malformed |
| 5 | PENDING — no violation, but a **recorded, tracked** debt has an operator action outstanding. Never a pass |
| 4 | BLIND — no Pi surface under `--home`; nothing inspected, never a pass |

`5` and not `3` on purpose: the §11.4.164 pull seam already reads `3` as *SKIP —
nothing inspected*, and a PENDING surface **was** inspected. Collapsing the two
would report a measured defect as an absent one.

## What it checks (the invariants)

| Id | Invariant | Violation means |
| --- | --- | --- |
| A0 | the registry and host declarations are non-empty | a declared-nothing surface would make every scan vacuously clean |
| A1 | every extension-directory entry is declared | an installed-but-unmanaged extension (the `rtk.ts` class) |
| A2 | a `managed-symlink` entry is a symlink resolving to its canonical source | copy-vs-symlink DRIFT, or a hijacked/dangling link |
| A3 | an `external-*` entry is a regular file naming its owner and a reason | a mis-classification (a link means a manager owns it) |
| A4 | every registered package is declared | an installed package this repository does not know about |
| A5 | one capability has at most one **live** implementation | two competing implementations (audit SC-11 class) |
| A6 | every `REACHABLE` capability cell's mechanism resolves on this host | an over-claimed capability matrix |

Non-`REACHABLE` capability cells are printed as `GAP` lines — enumerated honest
gaps, never failures (§11.4.280). A **declared but absent** managed entry is a
`WARN`, not a FAIL: wiring is the installer's job, and refusing a host that has
simply not run it yet would be the §11.4.201(1) false-positive refusal.

## Edge cases (each is a case in the test suite)

- A host with **no** Pi surface → `4 BLIND`; never a silent PASS.
- A malformed declaration row → `2`; the row is never silently skipped.
- A management class or capability status outside its closed set → FAIL.
- An empty extension directory → `WARN` (nothing installed), not BLIND.
- Three consecutive runs produce byte-identical output (§11.4.50).

## Internal behaviour

Two data-driven passes. The declaration pass loads
`extensions.tsv` (canonical sources), `host_pi_extensions.tsv` (management
classes), `host_pi_packages.tsv` (package inventory) and `capabilities.tsv`
(reachability matrix) — every field count is validated **before** any read loop,
so a malformed file is a config error rather than a partial inventory. The
verification pass stats the live paths and, for capability cells, re-reads the
config file the platform actually loads (`json-key` / `json-arr` / `pkg` / `ext` /
`file` checks). Nothing is written anywhere; the gate is read-only.

## Related

- `scripts/agent_extensions/install_agent_extensions.sh` — the seam that WRITES
  the managed symlinks this gate verifies.
- `scripts/agent_extensions/host_pi_extensions.tsv`, `host_pi_packages.tsv`,
  `capabilities.tsv` — the declarations.
- `docs/extensions/EXTENSIONS_CATALOG.md` — the human matrix and the honest gaps.
- `docs/manuals/agent_extensions_manual.md`, `docs/faq/agent_extensions_faq.md`.
- Paired §1.1 mutation: `scripts/gates/cm_agent_extension_surface_complete_mutation_test.sh`
  (7 mutants, one per invariant, every one killed).
- Functional test: `tests/extensions/test_agent_extension_surface.sh` (42 assertions).
- Seam: `scripts/post_update_hook.sh` invokes the gate on every constitution pull
  and treats exit `5` as PENDING (reported, never a pass).

## Last verified

2026-12-05 — against the live host: `A1..A6` PASS, `A5` PENDING (the recorded
SC-11 duplicate), exit `5`; 42/42 functional assertions; 7/7 mutants killed.
