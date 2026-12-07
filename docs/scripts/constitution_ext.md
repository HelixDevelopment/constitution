# constitution_ext.sh — the constitution extension engine (install, verify, wire)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:48:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The single entry point for managing Helix Constitution extensions: bundled ones shipped in
`<root>/extensions/<id>/` and user-installed ones in `<root>/extensions/_installed/<id>/`, kept out of
git through the constitution checkout's `info/exclude` so a submodule stays clean.

Consumer-project state lives in `<project>/.constitution/`: `extensions.lock.yml` (tracked — id,
version, source, git sha, content sha256, enabled, consent, waiver), `extensions.wiring.yml` (the
shims this engine created), `extensions.catalog.json` (imported catalog), `extensions.audit.log`, and
the **local, git-ignored** `extensions.state/` holding an HMAC-signed copy of each lock entry. `verify`
cross-checks the two, which is what makes a hand-edited lock detectable.

## Prerequisites

`bash`, `python3` ≥ 3.8 and `git`. A project root holding, or explicitly naming, an inherited
constitution. An interactive terminal for the operations that record consent or attestation.

## Usage examples

```bash
bash scripts/constitution_ext/constitution_ext.sh --root . validate ./extensions/mye
bash scripts/constitution_ext/constitution_ext.sh --project-root . list
bash scripts/constitution_ext/constitution_ext.sh --project-root . add ./extensions/mye --sha256 <hex>
bash scripts/constitution_ext/constitution_ext.sh --project-root . add git@host:org/ext.git --sha <40-hex> --sha256 <hex>
bash scripts/constitution_ext/constitution_ext.sh --project-root . verify
bash scripts/constitution_ext/constitution_ext.sh --project-root . doctor
bash scripts/constitution_ext/constitution_ext.sh --project-root . lock
```

Global flags: `--root`, `--project-root`, `--json`, `--dry-run`.

## Edge cases

**An unpinned install needs a recorded waiver.** A git source needs a 40-hex sha, a local source a
sha256, unless `--waiver-id` is given — and the waiver id is refused if it is token-shaped, and is
recorded in the lock. `--dev` is the local-development shape, and the test-only version override is
refused outside a proven test sandbox.

**`remove` needs this checkout's signed install fact.** It unwires and deletes an installed extension —
never a bundled one — and only when the signed fact written by `add` (or by `adopt-install`) is
present. `adopt-install` is the attestation path for installs that predate install facts: it requires
an operator at a terminal, the id typed at a `/dev/tty` prompt, `--yes` refused, and agreement between
the lock entry, the local state record and the tree digest. It is never implicit.

**`lock` refuses to launder a changed tree.** It writes/refreshes bundled hashes only and never
refreshes a changed installed tree; an enabled bundled extension whose consent list changed is **not**
refreshed — the command exits `3` and asks for `enable <id>`.

**`catalog` keeps revocations.** Importing a new catalog preserves the previous catalog's revocations
unless `--replace` is given, and `--replace` warns. An unreadable previous catalog refuses the import
unless `--replace` is passed.

**`enable` records consent; `hooks` and `MCP` stay disabled until it does.** Registering an extension
and consenting to its capabilities are two separate acts.

## Internal behaviour

The shell entry point validates the interpreter, resolves the engine directory, and delegates every
subcommand to `ext_engine.py` (standard library only), passing a usage hint through
`CONSTITUTION_EXT_USAGE`. Manifests are parsed by `ext_yaml.py` (the strict YAML subset), never by
PyYAML. Every mutation runs under one exclusive `flock` on the project directory and the root's
`extensions/`, is staged with a journal and rolled back on failure, and is verified after the write.
Wiring entries are treated as untrusted input and re-derived before any file is deleted or overwritten.

## Related scripts

`ext_engine.py` (the implementation) · `ext_yaml.py` (the manifest parser) · `wiring_ledger.py` (the
ownership ledger) · `scripts/lib/safe_rm.sh` (the only sanctioned recursive delete).

## Last verified

2026-11-20.
