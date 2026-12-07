# `__init__.py` — the package initialisers the ratchet credits to this guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The one that does something: the runner-patch registry](#the-one-that-does-something-the-runner-patch-registry)
- [Scope, and the by-basename lookup](#scope-and-the-by-basename-lookup)
- [Caller contract](#caller-contract)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

Four `__init__.py` files exist under `scripts/`, and because the §11.4.18 ratchet matches a script to its
guide by **basename** (`<name>.md`), this one file is credited with all four. It therefore documents all
four, honestly, rather than pretending to cover one of them.

| File | What it is |
| --- | --- |
| `scripts/issue_sync/__init__.py` | docstring only — the workable-items Issues mirror package root (§11.4.300) |
| `scripts/issue_sync/adapters/__init__.py` | docstring only — the provider-adapter sub-package |
| `scripts/anchors/__init__.py` | docstring only — the constitution anchor toolchain package |
| `scripts/codegraph/runner_patches/__init__.py` | a REAL module: the CodeGraph runner-patch registry |

The first three export nothing at all. Importing them opens no database, reads no config, imports no sibling
module and touches no network; importing `issue_sync` deliberately does **not** import the adapters, so an
unused provider costs nothing.

## The one that does something: the runner-patch registry

`scripts/codegraph/runner_patches/__init__.py` is the registry of composable, individually fail-closed
CodeGraph runner patches. Its contract:

- **Adding a patch** means adding one module exposing `PATCH_ID`, `SUMMARY` and `plan(view)` and appending its
  module name to `REGISTRY`. Order matters: patches are planned and applied in `REGISTRY` order on a shared
  `FileView`, so a later patch sees earlier edits.
- **The runner key** is `"<version>-" + "-".join(applied ids)`, and ids reporting `NOT_NEEDED` are omitted.
- **`load(ids=None)`** returns the selected modules, or raises `Refuse` for an unknown id, and refuses to
  combine an `EXCLUSIVE` patch with any other (an exclusive patch defines a runner of a different KIND — the
  read-only MCP server — so `"<ver>-mcpro1"` identifies that runner exactly).
- **`OPT_IN`** patches are registered and selectable by name but are NEVER in the default set, and
  **`UNTESTED`** patches (`lockfix1`, `datafrag1`) are likewise opt-in by name only, because a writer patch
  with no behavioural test of its own must not end up in the default bulk-writer runner by omission. The
  default is `fkidx1, resolve1, resolve2`.

## Scope, and the by-basename lookup

The basename rule is the reason this guide has a table instead of a single paragraph. It also means a guide
named `__init__.md` is credited to any FUTURE `__init__.py` added anywhere under `scripts/`. That is a known
property of the census, stated here so a reader who finds this guide attached to a new package is not misled:
if a new `__init__.py` carries real behaviour, this guide must be extended in the same commit that adds it.

The same caution applies to any basename shared by several scripts — `base.md`, `test_adapters.md`,
`test_config.md` and others in this directory carry an explicit scope note for exactly this reason.

## Caller contract

For the three docstring-only files there is none: they export nothing, take no arguments, and nothing calls
them — Python's import machinery loads them. For the registry, the caller contract is `load(ids=None)` ->
`list[module]`, as described above.

## BLIND vs PASS

Nothing here can report either. An import failure raises; it cannot silently read as success.

## Related documents

`docs/scripts/issue_sync.md`, `docs/scripts/base.md`, `docs/scripts/anchor_lib.md`,
`docs/manuals/issue_sync_manual.md`, `Constitution.md` §11.4.300, §11.4.78.
