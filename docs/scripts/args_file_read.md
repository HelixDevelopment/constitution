# args_file_read.py — safe one-shot reader for `constitution_cmd.sh --args-file`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:20:00Z |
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

Reads the argument file an agent wrote for `constitution_cmd.sh --args-file`, prints its text on stdout,
and **deletes the file**. Written as a separate Python process so that every check happens against real
file descriptors rather than against a shell path string, which is the only way to make the identity
checks meaningful.

The accepted path shape is checked **lexically first**, before anything is resolved: the file must be
`<DIR>/constitution_args_<id>.txt` where `DIR` is either `/tmp` or `$TMPDIR` (absolute, canonical — no
`..`, `.` or empty segment, and `realpath(TMPDIR) == TMPDIR` so no symlink hides in it), and
`<id>` is `[a-z0-9]{8,64}`. No other `/` may appear after `DIR` and `..` is rejected outright.

## Prerequisites

Python 3 standard library. No network, no dependencies.

## Usage examples

```bash
python3 scripts/constitution_cmd/args_file_read.py /tmp/constitution_args_ab12cd34ef56.txt
```

Exit `0` on success; exit `2` when the path is rejected, with the reason on stderr.

## Edge cases

**Five identity checks, all requiring agreement.** `realpath(DIR)` must be a real directory; the file is
opened **relative to a directory fd** with `O_NOFOLLOW | O_NONBLOCK`; the opened descriptor must be a
regular file with `st_nlink == 1`, owned by the effective uid, at most `MAX_BYTES` (8001); and the
directory entry (`lstat` via the dir fd) must be the very same inode as the open descriptor. Only then is
it read, and it is unlinked **through the dir fd**.

**The rename-swap race is narrowed, not closed — and the docstring says so.** A rename between the
identity check and the unlink can only remove a file named `constitution_args_<id>.txt` inside the
allowed temp dir, never anything else. Recording the limit is part of the contract; claiming closure
would be the bluff.

**A symlink leaf or a symlinked middle component is refused**, because the open is relative to a dir fd
with `O_NOFOLLOW`. A checked path that is later replaced by a symlink cannot be followed.

**`MAX_BYTES` is 8001, one byte more than the dispatcher's 8000-character limit.** The reader must be
able to deliver an over-length file so the caller can produce the specific "too long" refusal instead of
a truncated argument list.

**Nothing but the verified file is read or deleted.** An early rejection exits before any read.

## Internal behaviour

`ID_RE` is the single lexical grammar. `main()` canonicalises the temp-directory candidate, opens the
dir fd, runs the five checks in order and refuses at the first disagreement with a specific reason,
reads the bytes, unlinks through the dir fd, and writes the text to stdout. Refusals exit `2` — the
distinct code the dispatcher maps onto its own usage error.

## Related scripts

`constitution_cmd.sh` (the only caller; it also enforces the 8000-character and control-character
rules) · the destructive-path safeguard family the `O_NOFOLLOW` discipline comes from.

## Last verified

2026-11-24.
