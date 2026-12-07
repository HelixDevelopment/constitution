# ext_engine.py — implementation of the constitution extension engine

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:50:00Z |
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

The implementation behind `constitution_ext.sh`. It is **invoked only through that script** — the
user-facing documentation lives there — and is standard library only, so an install works on a host
with no `PyYAML`, no `yq` and no package manager.

Its security posture is a numbered invariant list, each with a test under `tests/extensions/` and a
paired mutation in `test_mutations.sh`: no extension code is ever executed (copy only, `git checkout`
with hooks disabled); every manifest path and tree entry is contained (no `..`, no absolute paths, no
symlinks, no special files, no setuid, size/count/depth limits); a strict schema rejects unknown and
duplicate keys; pins are enforced; consent is recorded with the capability list and hooks/MCP stay
disabled until `enable`; no secret-shaped value is ever echoed; installs are staged with a journal and
rolled back; recursive deletes go through `safe_rm_rf`; catalog revocations are honoured; and the
wiring file, the journal and the state files are all treated as untrusted input.

## Prerequisites

Python 3 standard library, `git`, and a POSIX filesystem with `flock`. Every mutation requires one
exclusive lock on the project directory and the root's `extensions/` directory.

## Usage examples

Not a CLI of its own: use `constitution_ext.sh`. Two seams exist for tests and are inert outside a
proven sandbox — the kill points (to exercise rollback) and the version override.

## Edge cases

**Symlinks are refused in both directions.** A symlink blob inside a git source is refused, and the
state files are never written or read through a symlink (`O_NOFOLLOW` + `lstat`). The reason is that a
symlink is the cheapest way to make a "contained" path point outside the tree.

**A wiring entry can only authorise a delete when it is proven ours.** Either the local HMAC-signed
wiring record contains it, or the file itself carries the engine's managed-by marker for that id and
command. An unbound entry makes `wire`/`unwire`/`remove`/`disable` refuse rather than delete.

**The journal is untrusted.** Recovery accepts only a `final` equal to `_installed/<id>` and an `aux`
matching `_installed/.trash-<pid>-<hex>`; anything else is reported and ignored, and recovery never
deletes a tree the lock still holds.

**git runs in a scrubbed environment.** No inherited `GIT_*`, no system or global config, hooks off,
symlinks off, and filters/text conversion disabled via `info/attributes`, with a protocol allow-list.
Credentials in a source URL (userinfo) or secret-shaped text are refused.

**An interrupted install rolls back, it does not resume.** A half-installed tree is a state nothing
downstream expects, so recovery returns to the pre-install state.

## Internal behaviour

`validate_manifest()` and `check_tree()` enforce the schema and containment rules; `file_hashes()`,
`digest_of_hashes()`, `checksums_text()`, `parse_checksums()` and `tree_digest()` implement the content
digest that the lock, `verify` and the install fact all agree on; `capabilities_of()` derives the consent
surface a manifest asks for; `version_satisfies()` implements the constraint grammar. `main()` dispatches
the subcommand, holds the lock, and maps every refusal onto the documented exit codes (`0` ok, `1`
internal, `2` usage, `3` precondition, `4` refused, `5` wiring/pin mismatch), with `130` on interrupt and
a silenced clean interpreter exit so no traceback or absolute path escapes.

## Related scripts

`constitution_ext.sh` (the only sanctioned entry point) · `ext_yaml.py` (the manifest parser) ·
`wiring_ledger.py` (ownership) · `scripts/lib/safe_rm.sh` (deletes) · `README.md` in the same directory
(design notes).

## Last verified

2026-11-20.
