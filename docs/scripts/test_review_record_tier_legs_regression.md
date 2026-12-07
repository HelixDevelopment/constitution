# test_review_record_tier_legs_regression.sh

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

In-process unit cases for the tier decision **legs** of `review/review_record.py` that no other suite pinned:
CON-033 review findings R5-F4, R5-F5, R5-F6 (reviewer mutants RV5-C, RV5-D, RV5-A, adopted verbatim in
`test_review_record_gate_authority_mutations.sh`).

The three legs are `_has_acl` on every `listxattr` failure errno, `_subid_ranges` on every nsswitch `subid:`
shape, and `_owner_only_error` on the sticky-directory entry allowance.

This is explicitly a **UNIT-class** suite (§11.4.289(C)(1)): the functions are driven directly with the
failing syscall **injected**, because there is no real-system equivalent for "`listxattr` fails with `EIO`".
That is the one class of test where a double is legal — and the file says so.

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`.
- `RR_TOOL_UNDER_TEST` may override the module path (that is how the paired mutation runner points this
  suite at a mutant); otherwise the sibling `../review/review_record.py` is used.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_tier_legs_regression.sh
```

```bash
RR_TOOL_UNDER_TEST=/tmp/mirror/review/review_record.py \
  bash scripts/fastcycle/tests/test_review_record_tier_legs_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every injected-syscall case matched its expected value. |
| `1` | Any case mismatched. |
| `2` | Setup error: the tool is missing, `mktemp -d` failed, or the embedded Python driver itself failed (`setup: python driver failed rc=…`). |

Because the last statement is `[ "$FAIL" -eq 0 ]`, the suite's own status is that expression's. It emits no
`77` and no `4`; there is no SKIP path, since nothing here needs an external facility.

## Internal behaviour

- A single heredoc-fed `python3` driver imports the module via `importlib.util.spec_from_file_location`, so no
  package installation is assumed. Results come back as tab-separated `PASS/FAIL\tname\tgot\twant` rows which
  the shell loop prints through `ok`/`bad`.
- `_has_acl`: for each of `EACCES`, `EIO`, `ENOENT`, `EPERM`, `ESTALE`, `EINVAL`, `ENOMEM`, `ELOOP`,
  `ENAMETOOLONG` the answer must be **True** ("counts as carrying an ACL" — the conservative reading); for
  `ENOTSUP`/`EOPNOTSUPP` it must be **False** ("no xattrs on this filesystem"). Listing cases:
  `[]` → False, `["system.posix_acl_access"]` → True, `["user.x"]` → False, `["user.x", "system.posix_acl_access"]`
  → True, `["system.posix_acl_default"]` → False.
- `_subid_ranges`: every nsswitch `subid:` shape is exercised, including the `files` / `sss` / missing-module
  forms.
- `_owner_only_error`: the sticky-directory entry allowance is pinned, which is the leg that decides whether a
  sticky `--records` directory is still `instance` on its own entries.

## Edge cases

- The injected errno model is the suite's own assumption about which errors mean "unknown ACL state". A real
  kernel returning an errno this list does not contain would fall outside every case — the behaviour there is
  UNCONFIRMED.
- `system.posix_acl_default` → False is the pinned answer; on a filesystem that reports a default ACL through
  a different attribute name the leg would answer the same way for the wrong reason.
- Because the driver imports by file path, a module with import-time side effects runs them once per suite
  invocation; nothing here guards against that.

## Related scripts

- `test_review_record_gate_authority_mutations.sh` — adopts RV5-A/C/D verbatim; this suite is what kills them.
- `test_review_record_store_tier_all_entries_regression.sh` — the integration-level sibling for the same
  `_store_tier` decisions.
- `test_review_record_resolution_ground_truth.sh` — the kernel-oracle suite for the path primitive underneath.
