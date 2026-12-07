# wiring_ledger.py — ownership ledger with per-root reference files, inventory, adopt, backup and rollback

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:46:00Z |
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

Wave 1 of the extension-engine ownership redesign: the tested foundation that later waves call. It
answers one question safely — **"may we replace or delete this file?"** — and refuses everything it
cannot prove.

The ownership rule is three conditions, all required: a tracked row in `.constitution/wiring.json`; a
locally HMAC-signed row in `.constitution/extensions.state/wiring.local.json` whose
`constitution_root` equals the current root's realpath; and an on-disk fingerprint equal to the row's.
Anything else is **never** replaced or deleted. The local key is 0600 and never committed, so a cloned
repository cannot inherit someone else's ownership claims.

## Prerequisites

Python 3 standard library (including `fcntl` for the lock). No network, no git writes. A project
directory and the constitution root it was wired from.

## Usage examples

```bash
python3 -I scripts/constitution_ext/wiring_ledger.py --project DIR --root DIR record \
    --id myext --producer installer --agent claude --path .claude/commands/x.md --kind file
python3 -I scripts/constitution_ext/wiring_ledger.py --project DIR --root DIR classify --path .claude/commands/x.md
python3 -I scripts/constitution_ext/wiring_ledger.py --project DIR --root DIR status
python3 -I scripts/constitution_ext/wiring_ledger.py --project DIR --root DIR inventory
python3 -I scripts/constitution_ext/wiring_ledger.py --project DIR --root DIR backup --path .claude/commands/x.md
python3 -I scripts/constitution_ext/wiring_ledger.py --project DIR --root DIR rollback --backup .constitution-install-backup/<UTC>-wiring
```

Exit codes: `0` ok · `2` usage · `3` refused, nothing changed.

## Edge cases

**`adopt` adopts NOTHING by default.** `--adopt none|all-matching` defaults to `none`, and `--only REL`
narrows it further. Recording ownership of files the engine did not create is the highest-consequence
mistake this file can make, so it takes an explicit choice.

**Three fingerprints, not one.** A symlink fingerprints as its **link text** (moving the target must
not change ownership), a file as its sha256, and a JSON entry as the canonical-JSON sha256 of that one
entry. `rebind` re-fingerprints only after the engine's **own** replacement, and the old fingerprint
must still match.

**`--project` and `--root` are separate on purpose.** The ledger lives in the project; the root it was
wired from is what the local row is checked against. A project wired from a different checkout
classifies as `other-checkout`, never as ours.

**Time is deterministic when asked.** `SOURCE_DATE_EPOCH` sets the created and backup stamps; a value
that is not a plain integer number of seconds, or is out of range, is refused with `3` rather than
silently ignored.

**Deletes are single-path unlinks.** No recursive delete appears anywhere in this file.

## Internal behaviour

`read_nofollow()` and `atomic_write()` open with `O_NOFOLLOW` and `lstat`, so a symlink in the path is
never followed for a read or a write. `fingerprint()` produces the per-kind digest. `classify()` walks
the three ownership conditions and returns `absent` / `consumer-owned` / `other-checkout` / `diverged` /
`ours` plus `replace_ok`. `backup()` copies items and the ledger with a signed manifest; `rollback()`
restores byte-for-byte, removes rows created after the backup, and unlinks only links it can prove are
ours. The `refs` subcommands maintain the per-root reference file
`extensions/_installed/<id>.refs` used for reference counting.

## Related scripts

`ext_engine.py` (the engine that later waves wire to this ledger) ·
`scripts/lib/safe_rm.sh` (the only sanctioned recursive delete in the tree; deliberately unused here) ·
`docs/design/extension_engine_ownership_redesign.md` §5.1–§5.3, §9.

## Last verified

2026-11-20.
