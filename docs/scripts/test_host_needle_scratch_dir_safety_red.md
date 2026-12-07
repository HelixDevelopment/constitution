# test_host_needle_scratch_dir_safety_red.sh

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

RED test (SpecKit-004 "fast-dev-cycles", User Story 6, **T153 Round-1 NO-GO finding B2**) for the
needle-scratch-directory safety guard in `scripts/fastcycle/host/host_report.py`.

The forensic fact this suite exists for is worth stating plainly, because it is a data-loss bug, not a
verdict bug: `needle_scratch_dir: ""` (and, equivalently, `.`) resolved through `_resolve()`'s plain
`os.path.join(REPO_ROOT, path)` to **the repository root itself**, which was then passed to
`shutil.rmtree()` — and the tool exited `0`. An empty configuration value deleted the working tree and
reported success.

## Prerequisites

- `bash`, `python3`.
- The tool at `scripts/fastcycle/host/host_report.py`, plus whatever sibling library it imports (copied
  into the sandbox).
- No device, no btrfs, no network.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_host_needle_scratch_dir_safety_red.sh
```

```bash
# the guard function directly, no filesystem side effects
python3 - <<'PY'
import sys; sys.path.insert(0, "scripts/fastcycle/host")
import host_report
print(host_report._refuse_dangerous_delete_target(""))   # expects a refusal
PY
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Every assertion passed (`[ "$FAIL" -eq 0 ]`). |
| `1` | suite | `host_report.py` absent, or any assertion failed. |
| `2` | **the tool**, asserted here | The dangerous `needle_scratch_dir` values (empty, `.`) must be refused with a **usage** exit `2` *before* any needle work runs. |

The `2` here is load-bearing and matches C-001 row 2 (usage/config error) rather than being a generic
failure: the suite asserts `rc -eq 2` **and** `sandbox-dir-present=yes` **and** `canary-present=yes`
simultaneously. A refusal that happens *after* the scratch directory was created — or that returns some
other non-zero code — fails.

The **negative control inverts the polarity on purpose**: for a safe relative value the assertion is
`[ "$rc_safe" -ne 2 ]`, i.e. pass if the run was *not* refused as a usage error. A safe run that fails for
an unrelated reason (no btrfs, say) therefore also satisfies that one check. That is deliberate — the file
comments that such a failure "must never be exit 2/usage" — but it means this half proves *"not wrongly
refused"*, not *"completed successfully"*.

## Internal behaviour

Two independent halves, by design:

1. **Direct import.** The pure guard function `_refuse_dangerous_delete_target()` is called against the
   dangerous-value table plus a safe-value negative control. This half performs no filesystem operations at
   all — it never touches a real path, so it can run anywhere.
2. **End-to-end, sandboxed.** A throwaway fake "repo" is built under `mktemp -d` by copying
   `host_report.py` and its `lib` sibling into it, so the tool's `REPO_ROOT` resolves *inside* the sandbox
   and never to the real repository. `attribute` is then invoked with a dangerous `needle_scratch_dir`, and
   the suite asserts the CLI-level refusal fires before any needle work plus that a CANARY file at the fake
   repo root is still byte-identical afterwards.

The canary is the real oracle: the suite does **not** trust the tool's own reported exit code as proof the
tree survived (§11.4.240 — producer ≠ verifier). The header records that this sandbox, canary and the
assertions are built independently of `host_report.py`'s logic.

The fix under test is two-part — `_refuse_dangerous_delete_target()` for the refusal, and `run_needle()`
rebuilt on `tempfile.mkdtemp()` — and the suite additionally checks for **no leftover fixed-name scratch
artefact** directly in the configured parent, which is what distinguishes an `mkdtemp` implementation from
one that still uses a predictable path.

## Edge cases

- **Empty string and `.` both dangerous.** They are the same path after joining, which is exactly why the
  guard must normalise rather than string-compare.
- **Safe value that fails for an unrelated reason.** Passes the "not wrongly refused" assertion (see Exit
  codes). Do not read that as end-to-end success.
- **Residual fixed-name artefact.** Asserted absent at
  `qa-results/fastcycle/_needle_safety_t153_safe/unshared.bin`; a `mkdtemp` implementation leaves nothing
  there, a fixed-path implementation does.
- **Not covered.** The guard's behaviour for a symlinked scratch directory that *points at* the repo root
  is not asserted — only the literal empty and `.` values are in the dangerous-value table.

## Related scripts

- `docs/scripts/host_report.md` — the tool under test (`_refuse_dangerous_delete_target`, `run_needle`).
- `docs/scripts/test_host_cleanup_refusal_red.md` — T143, the sibling destructive-operation refusal suite
  (HR-003/HR-004); same "prove the refusal, not the action" shape.
- `docs/scripts/safe_rm.md` — the runtime helper that refuses protected delete targets.
