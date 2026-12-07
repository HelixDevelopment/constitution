# t_scope_fixture — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:53:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why real submodules, not directories](#why-real-submodules-not-directories)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/t_scope_fixture.py` (138 lines).
Used by: [`t_scope_cases`](t_scope_cases.md), [`t_scope_mutations`](t_scope_mutations.md).

## Overview

Builds the fixture **git super-repo** used by the scope tests: "a faithful miniature of a real
multi-submodule project: REAL git submodules (local bare remotes, cloned and initialised recursively
…)" — the header's own description.

## Prerequisites

- `python3`, `git`.
- Write access to a temp directory only.

## Usage

Called by the scope suites; it takes an output directory and builds the fixture in it.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | fixture built |
| non-zero | the fixture could not be built — the dependent suite must FAIL, not skip |

A skipped fixture that turns into a skipped suite is the class of failure where a green run means
nothing ran.

## Why real submodules, not directories

The scope guard's third-party classification is derived by **walking `.gitmodules` recursively and
matching the remote-URL organisation** against the project's own-org list. That decision needs:

- real `.gitmodules` entries with real remote URLs;
- real gitlinks (so a "checked out" versus "declared" distinction can be tested);
- local bare remotes, so clone/init is exercised without network.

A hand-made tree of directories cannot produce any of those inputs, so a test built on one would pass
while the guard's actual input path stayed untested.

## Edge cases

- **No network.** The bare remotes are local files; cloning them exercises the same code path as a
  real clone without a remote dependency.
- **Recursive initialisation** is part of the fixture, because an own-org submodule that is declared
  but not checked out is a distinct scope state (`own_org_empty`) that must be testable.
- Fixture paths must not leak into assertions: a temp path in an expected `RESULT` line breaks
  determinism (§11.4.50).
- The fixture is rebuilt per run in `$TMPDIR`; a cached copy would let a stale `.gitmodules` be tested
  long after the real one changed.

## Internal behaviour

Create the super-repo → create local bare remotes → add own-org and third-party submodules with the
right URLs → commit → initialise recursively → emit the fixture root.

## Related scripts

- [`t_scope_cases`](t_scope_cases.md) — behaviour cases over this fixture.
- [`t_scope_mutations`](t_scope_mutations.md) — mutation cases over the same fixture.
- §11.4.28(C) — the dependency-layout rule the classification derives from.

## Last verified date

2026-12-05 — the whole file's header and purpose read at this revision. Not executed.
