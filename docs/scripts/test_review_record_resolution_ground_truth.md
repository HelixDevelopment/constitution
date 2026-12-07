# test_review_record_resolution_ground_truth.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

CON-033 round 4 — the **STRUCTURAL** round for the path-resolution class (review R2-F2, R3-F1, R3-F2;
§11.4.276(B)/(C)/(E), §11.4.245). The capability tier of `review/review_record.py` stands on
`_resolution_chain`, a component-by-component walk that must see **exactly the inodes the kernel uses** when
it opens the path.

Round 3 proved that walk only against cases a fixer wrote; one mutant listed as "equivalent" (G-T-DOT#1) and
one reviewer mutant (RVR3b) gave an unsound `capability`. This suite therefore takes its ground truth **from
the kernel itself**, not from a reading of the code. That is the whole design: the oracle is
`os.stat`/`openat`, so a resolver bug cannot be argued away by re-reading the resolver.

## Prerequisites

- `bash`, `python3`, and a **non-root uid** — the script exits `2` immediately if run as root, because the
  tier's ownership semantics become meaningless.
- A writable temp base (otherwise `2`).
- Symlink creation must be permitted in the temp base; the grid is built from it.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_resolution_ground_truth.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every kernel-oracle case held. |
| `1` | A case failed, **or** the ground-truth harness ended with an unexpected status (timeout or crash — reported as `FAIL: the ground-truth harness ended with rc N`). |
| `2` | Setup failure: missing tool, running as root, or no writable temp base. |
| `77` | The harness itself reported SKIP (proof legs unavailable on this host); propagated unchanged. |

The last `case "$rc" in 0\|77) exit "$rc" ;; 1) exit 1 ;; *) … exit 1` block is deliberate: a crash and a
genuine FAIL are both `1`, but a crash prints its own diagnostic first so the two are distinguishable in the
log even though not in the status.

## Internal behaviour

| Case | Oracle |
| --- | --- |
| **K0** | An empty path raises (kernel: `ENOENT`), and never names the cwd. |
| **T0** | `_path_tier` names an empty or absent path `missing` before any walk. |
| **K1** | LEAF ORACLE: over a generated grid (components `.`, `..`, plain names, relative/absolute/dot-laden/chained symlinks, links to files with a trailing `/`, a trailing `/` on the path, up to three components) the leaf `_resolution_chain` returns must be the inode `os.stat()` returns, and it must raise exactly when `os.stat()` raises. |
| **K2** | CHAIN ORACLE: `dirs` and `edges` must equal those of an independent walk in which the KERNEL performs every lookup and every `..` (`openat(dirfd, name, O_PATH\|O_NOFOLLOW)` / `fstatat` / `readlinkat`), compared as multisets of `(st_dev, st_ino)`. Only the splicing of a link target into the remaining components is shared knowledge. |
| **K3** | PATH STRINGS: every directory path and the leaf path are real names of the inodes recorded for them (`os.lstat` of the string gives the same inode), because `_owner_only_error` reads ACLs through them. |
| **N** | NEEDLES (§11.4.273): the grid contains paths on which a LEXICAL resolver (`os.path.abspath`, the round-3 code) lands on another inode than the kernel, paths through `X/./..`, and paths with a trailing slash on a file — otherwise K1/K2 would prove nothing. |
| **T1/T1r** | A link `X/./../tgt` whose real target is group-writable, next to an owner-only `X/tgt`, is `instance`; the same link with no `X/tgt` and an owner-only `tgt` is `capability` (the false-refusal direction). |
| **T2/T2r** | A symlink in the MIDDLE of the path followed by `..`: `.../safe/link/../f` where `link` → a directory inside `./evil` opens `evil/f`; a group-writable `evil/f` is `instance` even when `safe/f` is owner-only — and the reverse case is `capability`. |

## Edge cases

- The grid stops at three components; a path with four or more chained symlinks is not enumerated. The
  resolver's behaviour there is UNCONFIRMED by this suite.
- Filesystems that do not support `O_PATH` or `readlinkat` on directories make K2 unrunnable; the suite has
  no documented SKIP for that, so it would surface as a FAIL.
- Running under `umask` that strips read access on the temp base changes which tier cases are meaningful;
  the file relies on `chmod`-set modes being authoritative.

## Related scripts

- `test_review_record_gate_authority_r4_regression.sh` — the tier round whose `_path_tier` /
  `_store_tier` semantics these cases validate.
- `test_review_record_gate_authority_mutations.sh` — the `RF-chain-*` structural mutants, killed here and
  not by the `gate_authority_*` suites.
- `test_review_record_store_tier_all_entries_regression.sh` — the sibling tier suite needing neither
  `podman` nor root ownership.
