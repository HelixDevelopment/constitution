# test_dispatch_stamp.sh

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

`test_dispatch_stamp.sh` is the hermetic, automated regression test for T036 (SpecKit-004
"fast-dev-cycles", User Story 1) `tokens/dispatch_stamp.sh` — the `Agent|Task|TaskCreate` PreToolUse hook
that enforces §11.4.182 labels and `item=` attribution.

It was written because a review found the hook's *functional* logic correct (every fixture and adversarial
case reviewed by hand, shellcheck and `bash -n` clean) yet **BLOCKING**: no automated, fixture-driven test
invoked it, unlike its two named siblings on the same PreToolUse matcher
(`guard-track-branch-label.sh` + `test_guard_track_branch_label.sh`, `guard-work-track-binding.sh` +
`test_guard_work_track_binding.sh`). The three static fixtures under `tests/fixtures/dispatch_stamp/` had
existed only as README-documented "run this by hand" data.

## Prerequisites

- `bash`, `python3` for payload synthesis, and `jq` **or** a PATH with `awk`+`cat` only (the jq-absent
  fallback is itself tested and its availability is recorded in `NOJQ_AVAILABLE`).
- `dispatch_stamp.sh` in the same directory.
- `mktemp -d`. `tests/lib/triple_harness.sh` was investigated and **ruled out** as a drop-in: it invokes its
  tool via `"$tool" "$1"` (a fixture PATH as CLI arg) and hardcodes golden-bad at exit `1`, whereas this
  hook is stdin-JSON with exit 0 = allow / exit 2 = block.

## Usage examples

```bash
bash scripts/fastcycle/tokens/test_dispatch_stamp.sh
```

```bash
# allow (exit 0)
echo '{"tool_name":"Agent","tool_input":{"description":"(T1/main - a - sonnet - low) item=ATM-1","prompt":"x"}}' \
  | bash scripts/fastcycle/tokens/dispatch_stamp.sh; echo "rc=$?"

# block (exit 2): no item= token
echo '{"tool_name":"Agent","tool_input":{"description":"(T1/main - a - sonnet - low)","prompt":"x"}}' \
  | bash scripts/fastcycle/tokens/dispatch_stamp.sh; echo "rc=$?"
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `RESULT: PASS (all $PASS cases)` — every case matched its expected verdict. |
| `1` | `RESULT: FAIL` — at least one case diverged (`[ "$FAIL" -gt 0 ]`). |

Only `0` and `1` are emitted; there is no `BLIND` row and no self-test-failed row, so the C-001 table does
not apply to this harness. Note that the hook **under test** uses a different vocabulary (`0` allow,
`2` block, fail-closed) — do not confuse the two.

## Internal behaviour

- **Sections A–Q are a written history of the review rounds**, each pinned to the finding that forced it:
  A base golden-good/golden-bad/negative-control; B the honest `item=?` form accepted unconditionally;
  C token-boundary adversarial cases; D the `.tool_input.subagent` fallback when `description` is absent;
  E tool-name coverage (Task/TaskCreate gated, non-agent tools untouched); F EXTRACTION mode's always-exit-0
  robustness on malformed/truncated payloads; G the jq-absent pure-AWK `json_field()` branch at the same case
  matrix; H prefix configuration and tag right boundary; I `'_'` ends no tag; J–Q rounds 9–11.
- **Token-boundary discipline is the recurring defect class.** A fused `prefixitem=ATM-99` is **not** a
  standalone `item=` token and must not satisfy the requirement (header, line 274) — so the matcher is
  proven to be a boundary-aware parse, not a substring search.
- **Fail-closed is asserted, not assumed.** Section P pins the clean-environment re-execution path: when the
  re-execution cannot be performed cleanly, the hook must `exit 2 # FAIL CLOSED: no clean re-execution`,
  never allow.
- **Section M is a complexity assertion:** the reader's time is near-linear in payload size, so the suite
  protects against a quadratic rewrite as well as a semantic regression.
- **Section O** covers `\r` (CR) being JSON whitespace, a shape a naive line splitter gets wrong.
- **Section L vs L2 draws an explicit line**: an *extra prefix* is DATA, never a regex, while the
  full-pattern `FC_DISPATCH_ITEM_ID_RE` override stays a regex (`OWED-TI-2`).

## Edge cases

- **Empty or whitespace-only stdin is allowed** (exit 0); a non-empty payload that is not valid JSON is
  refused (exit 2). Both are contract rows, not accidents.
- **Non-agent tool names pass through untouched** (exit 0) — this hook never breaks non-agent tools.
- **No `jq` on PATH** switches the whole suite to the AWK path rather than skipping those cases.
- **UNCONFIRMED:** the suite drives the hook by direct `bash dispatch_stamp.sh`, not through a real
  PreToolUse harness, so hook-registration errors are outside its coverage.

## Related scripts

- `test_dispatch_stamp_class.sh` — the narrower tier-class slice that reuses Section G's
  `FC_DISPATCH_ITEM_ID_RE` pinning rationale.
- `test_dispatch_stamp_r4_regression.sh` / `test_dispatch_stamp_r5_regression.sh` — the R3-M1 WIT-fallback and
  `release_prefix.sh` cwd guards; Section G deliberately bypasses the code they cover.
- `test_dispatch_stamp_r7_matrix.sh` — the generated failure-path and jq/awk parity matrix that replaced
  hand-picked mutants in round 3.
