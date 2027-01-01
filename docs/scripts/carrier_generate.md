# scripts/context/carrier_generate.py — generate the thin carrier form (WP5b)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-26 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Generates the four governance carriers in the form declared for them: `full` (the root file is the full text, kept at `carriers/full/<STEM>.full.md`, which is a link back to the root), `core` (header + L0 core + L1 index) or `cards` (core + every L2 card). The thin text is deterministic (no dates, no paths).

Modes (exactly one, each at most once, anything else is exit 64): `--write` switches the declaration and the root files of ALL selected carriers; `--check` verifies the tree already equals what `--write` would produce and writes nothing; `--emit DIR` writes the thin text to DIR and touches nothing else; `--abandon-journal [--root DIR]` (its own mode, takes only `--root`) sets an unresolvable journal aside. `--accept-full-change` accepts a deliberate change of a full text (otherwise a full text that differs from the sha256 recorded by the last write is refused). `--accept-root-change` (`--write` only) accepts that a thin root file (core or cards) holds content this tool did not write: without it such a file (an operator note, a hand edit, or stale text in a clone that has no record of its own last write) is refused with exit 1 and the file named; with it the file is replaced after a copy was kept in `<git-dir>/helix-carrier-backups/<time>-<pid>-replaced/`, which is never pruned. A stale generated root of this clone (its last write is recorded) is regenerated without the flag.

## Prerequisites

`bash`, `python3`, `git`, Linux with `renameat2` for the exchange (otherwise the fallback of item 4); the tree must carry `config/carrier_forms.tsv`, `progressive/` and `scripts/gates/lib/carrier_body.sh` (context-efficiency WP1, WP2, WP5a).

## Usage examples

```bash
python3 scripts/context/carrier_generate.py --form cards --carrier all --check
python3 scripts/context/carrier_generate.py --form cards --carrier all --emit /path/to/dir
python3 scripts/context/carrier_generate.py --form full --carrier all --write   # roll back to full
```

## Data safety (--write)

The invariant of the write path: **no byte of a carrier, a full text or the declaration is replaced unless the file's current content is a state the journal knows (compare-and-swap), checked as late as possible and on the file that was actually displaced.**

1. Lock: `--write` takes the exclusive lock (flock, exit 75 when busy) BEFORE it reads anything and holds it for the whole span plan, journal, write, retire. `--abandon-journal` takes the same lock.
2. Plan: reads the declaration and, per carrier, the root file and the full text; the sha256 (or link target) of everything it read is its SNAPSHOT. Refusals here (a thin root declared `full`, an empty or thin full text, a changed full text, lockstep, free space) change nothing.
3. Journal: every file is read AGAIN and must equal the snapshot; a difference (an edit made between plan and journal) is refused, exit 1, "nothing was changed, your edit is intact", and the half-written journal is dropped. Then a byte copy of every root carrier, real full-text file and the declaration is written under the git directory (`helix-carrier-journal/`) with `journal.json` (sha256, size, mode); the copies are read back.
4. Replace: before every replace the file must be in a state the journal knows (old or new sha256, expected link), for ALL covered files, not only the one being replaced. The replace itself is `renameat2(RENAME_EXCHANGE)` (or `RENAME_NOREPLACE` where the file is absent): the new file and the old one swap places in one step, and the DISPLACED file is compared again; if it is not a journalled state (an edit made in the microseconds after the check), the exchange is undone and the edit is intact. The temp name then holds the displaced file: it is deleted only after its bytes were proven to be a journalled state, after an undo it must hold our own new text, otherwise it is KEPT and the error names it (the next `--write` copies it to a `leftover` directory). SIGINT, SIGTERM and SIGHUP are held back from just before the exchange until that proof is done. Limits that remain, because user space cannot close them: where `renameat2` is not available (old kernel or libc, a file system without it, `HELIX_CARRIER_GENERATE_NO_EXCHANGE=1`) the tool prints a NOTE once and falls back to a plain atomic rename, and an edit made within microseconds between the last check and the rename can be lost; and on every system a writer that already held the old file open (an editor or process appending through an open file handle) writes into the displaced file, and those bytes are not seen. Owner, ACLs and extended attributes of a replaced file are not preserved (the mode is). Without `git` on the PATH the lock, state and journal live in `<root>/.helix-carrier/` instead of the git directory.
5. Order: the four full-text files are created and read back FIRST, then the root carriers, then the links (form full), then the declaration, then the `carrier_body.sh --check` post-check and a read-back of everything; only then the sha256 record is updated and the journal retired. All writes are exclusive temporary files (O_EXCL, O_NOFOLLOW, random names) in the target directory, fsynced; a symbolic-link target is refused.
6. A refusal after the run replaced something says exactly that: the message lists the files this run had already replaced (their previous bytes are in the journal) and the file(s) it did not touch. "Nothing was overwritten by this run" is printed only when that is true. An interrupt (SIGINT, SIGTERM, SIGHUP) rolls back from the journal; if the rollback cannot finish, the journal is kept and the message says so.
7. Rollback and recovery: every copy is verified against its sha256 before use and every restored file after; each restore is itself a compare-and-swap against the journalled states. Anything else (a later edit, a `git checkout`, newer canon text committed) is refused: exit 2, the file named, the journal kept. The files a rollback replaces are first copied to `<git-dir>/helix-carrier-backups/<journal time>-<pid>-rollback/`; one directory per journal, so a rollback that keeps failing does not add directories. To resolve a refusal put the named file back in a journalled state, or run `--abandon-journal`.
8. `--abandon-journal` moves the journal to `<git-dir>/helix-carrier-backups/<time>-<pid>-abandoned/` with ONE rename, restores and deletes nothing, and prints where the full texts are (`<NAME>.fulltext`). That directory is NEVER pruned by this tool. Later refusals that mention a full text point at it.
9. Retention: a run that ended well retires its journal by ONE rename into `<git-dir>/helix-carrier-backups/` (`done`, `undone`, `rollback` directories; only these kinds are pruned, the newest 3 of each kind kept). `abandoned`, `leftover` and `replaced` directories are never pruned. When the backups area is on another file system the copies are copied and verified there and only then is the journal dropped. A journal directory without `journal.json` (a kill while copies were made) is removed by the next `--write`.
10. Temp files: a run killed between creating a temporary file and the rename leaves `.<name>.cg-<16 hex>` next to the target. The next `--write` copies each one whose bytes the journal does not know to a never-pruned leftover directory and then removes it (`--check` only reports them on stderr). A temp whose bytes are a journalled state is just removed; one with other bytes (a partial write, or bytes displaced by an edit) is first copied to `<git-dir>/helix-carrier-backups/<time>-<pid>-leftover/` (never pruned).
11. After SIGKILL or power loss the journal remains; `--write` rolls back and continues, `--check` reports it (exit 2; `--emit` does not read the journal). A journal that cannot be verified is never used and never deleted.
12. `--emit DIR` writes the thin text to DIR. It refuses a DIR that is, or resolves to, the repository root or `carriers/full`; a DIR that is a git work tree or has this tool's layout (`config/carrier_forms.tsv`, `carriers/full`: another checkout or a submodule); links and directories. An existing target is overwritten ONLY when its bytes are exactly a thin text this checkout generates (core or cards): a generated file with an operator note appended, a stale one, one from another checkout and anything else is refused, and the replace is a compare-and-swap against the bytes that were checked.
13. A tree with no recorded sha256 (a fresh clone) prints a NOTE on stderr: a truncated full text cannot be detected there until a write has recorded the sha256. This is a WP9 precondition.

Not covered: another process that edits a file while holding no lock is only detected at the checks above; a file system without `renameat2` keeps the microsecond window of item 4, and a writer holding the old file open is not seen at all (item 4); the tool never reads or merges an edit, it refuses and keeps it.

## Exit codes

`0` done or equal; `1` drift (`--check`) or a refusal (lockstep, size limit, free space, recorded-sha mismatch, a precondition above); `2` an unreadable or inconsistent input, an interrupted-run journal found by `--check`, or a write that failed and was undone; `64` usage; `75` busy. Errors print one line, never a traceback (`HELIX_CARRIER_GENERATE_DEBUG=1` for a traceback).

## Edge cases

A partly-full declaration is refused (§11.4.157 lockstep). Stale `progressive/` layers are refused unless `--skip-layer-check`. Test hooks (never set in production): `HELIX_CARRIER_GENERATE_FAIL_AFTER=N`, `_FAIL_AFTER_FULL=1`, `_KILL_AFTER=N`, `_PAUSE_FILE=PATH`, `_PAUSE_AT=POINT[,POINT]` with `_PAUSE_DIR=DIR` (stops at `plan-done`, `journal-start`, `journal-mid`, `before-links`, `before-declaration`, `replace:<file>`, `link:<file>` until `<DIR>/<point>.go` exists; `/` and `:` in the point become `_`), `_NO_EXCHANGE=1` (plain rename instead of renameat2), `_FAIL_ROLLBACK=1`, `_CORRUPT_ROLLBACK=1`. A rollback that cannot finish (for example no space) leaves the journal and says so. The real repository carriers are not flipped by WP5b.

## Related scripts

`scripts/context/context_mode.sh`, `scripts/gates/lib/carrier_body.sh`, `scripts/context/build_layers.py`, `tests/context/test_carrier_generate.sh`, `tests/context/test_carrier_generate_interrupt.sh`, `tests/context/test_carrier_generate_mutation.sh`.

## Last verified

2026-12-26: see `docs/qa/ctx_wp5b/` for the recorded runs; the real carriers of the repository are NOT flipped by this work item (that is WP9).
