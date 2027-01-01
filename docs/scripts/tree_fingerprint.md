# tree_fingerprint.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T16:11:27Z (revision 2: unreadable sub-directory and non-UTF-8 name refusals); 2027-01-01T15:19:41Z |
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

The one deterministic content fingerprint of a DIRECTORY, so a custody item whose fixed subject is a directory (CON-252: `docs/optimization/.mermaid_assets`, the added image directory) can carry a §11.4.115(F) artifact fingerprint like a single-file subject. It hashes sorted relative paths plus file contents and nothing else: never mtimes, modes, traversal order or empty sub-directories.

## Prerequisites

- `python3` (3.9+, stdlib only).

## Usage examples

```bash
python3 -I scripts/custody/tree_fingerprint.py docs/optimization/.mermaid_assets   # prints 64 hex chars, exit 0
python3 -I scripts/custody/tree_fingerprint.py /an/empty/dir                              # refused, exit 2
```

## Edge cases

- An **empty** directory (or one holding only empty directories) is refused with exit 2, never given a valid empty fingerprint.
- A **symlink** or special file anywhere inside is refused with exit 2, never skipped or followed.
- A file or missing path is refused with exit 2.
- An unreadable sub-directory and a file name that is not valid UTF-8 are refused with exit 2 (never a partial fingerprint, never a traceback).
- Hidden files count. mtimes, modes and the order files were created in do not.

## Internal behaviour

The digest is `sha256("tree-v1\n<N>\n" + for each regular file sorted by the UTF-8 bytes of its `/`-separated relative path: "<relpath>\0<sha256 of content>\n")`. `fingerprint_entries()` takes `(relpath, content_sha256)` pairs and sorts them itself, so the result is independent of the order a caller supplies them. It is the single implementation used by `scripts/custody/record_custody_pairs.sh` (`fingerprint()`) and by `scripts/custody/probes/live_artifact_target.py` (the live target reads its own deployed tree with it).

## Related scripts

- `tree_fingerprint_test.sh` and `tree_fingerprint_mutation_test.sh` — its suite and paired mutants.
- `record_custody_pairs.sh`, `probes/live_artifact_target.py` — its consumers.

## Last verified

2027-01-01 — `tree_fingerprint_test.sh` 13/13 cases and `tree_fingerprint_mutation_test.sh` control green with 7 of 7 mutants killed.
