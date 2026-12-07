# cm_label_sync_render.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [(1) Structural — always, fixture-mutation-tested](#1-structural-always-fixture-mutation-tested)
  - [(2) Runtime](#2-runtime)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-LABEL-SYNC-RENDER` for the label-sync **renderers** (`scripts/label-sync/render/`, §11.4.182 real-time label
display).

The renderers paint the current work-stream label into a status line, a terminal title, a tmux status bar and a
prompt hook. The gate asserts they are present, documented, parse-clean and genuinely working.

### (1) Structural — always, fixture-mutation-tested

| Id | Asserts |
| --- | --- |
| (a) | `lib.sh`, `statusline.sh`, `title.sh`, `shell-hook.sh`, `tmux-status.sh`, `labelrun`, `watch-labels.sh`, `shell-integration.{bash,zsh,fish}`, `prove_mutations.sh` and `tests/test_render.sh` all exist |
| (b) | every executable renderer is `+x` and carries a §11.4.18 header (Purpose / Usage / Exit) |
| (c) | every bash renderer passes `bash -n` — §11.4.67 parse-cleanliness, which is **necessary, NOT sufficient**: behaviour is (2) |
| (d) | `shell-hook.sh` states the **ARGV0-ONLY** secret policy, and `shell-integration.bash` never passes `$BASH_COMMAND` as an argument nor pipes command text to the helper |
| (e) | `docs/label-sync/RENDERERS.md` exists and names the load-bearing tokens: `statusLine`, `OSC`, `labelrun`, `PROMPT_COMMAND`, `status-right`, `UNCONFIRMED` |

### (2) Runtime
`tests/test_render.sh` exits 0 — statusline / title / shell integration / labelrun / watch / tmux-status
behaviour against a temp state dir and a live `label-busd`; latency and prompt-overhead bounds are asserted
inside the suite.

Skipped **only** with an explicit `--structural-only`, and then reported as **`PASS (STRUCTURAL ONLY — runtime
behaviour NOT verified)`**, never as a full pass.

## Prerequisites
- `bash`, `grep`, `jq`, `go`, `python3` (the runtime suite needs them; `label-busd` is started by the suite).
- `CONSTITUTION_ROOT` env override for `--root` (the argument wins).

## Usage examples
```bash
# the full invocation
bash scripts/gates/cm_label_sync_render.sh

# structural only — skips the suite entirely
bash scripts/gates/cm_label_sync_render.sh --structural-only

# explicit root
bash scripts/gates/cm_label_sync_render.sh --root /path/to/constitution
```
Flags: `--root <dir>`, `--structural-only`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Everything passed. With `--structural-only`, explicitly labelled STRUCTURAL ONLY. |
| `1` | At least one check FAILed. |
| `2` | **CANNOT DETERMINE** — bad usage, root not found, `jq`/`go`/`python3` absent, or the render suite itself exited 2 (environment). |

The `2` branch is deliberate and named: **when the runtime tools are absent the gate exits 2 CANNOT DETERMINE,
never 0** (§11.4.3 / §11.4.201). So a host without `go` cannot accidentally produce a green verdict that reads
as "rendering works". The only way to get exit 0 with the suite unrun is to ask for it explicitly with
`--structural-only`, and the banner then says so.

## Edge cases
- **`bash -n` is necessary, not sufficient.** Check (c) proves the file parses; only (2) proves the renderer
  renders. The gate's own header states this distinction explicitly — do not upgrade a parse-clean result into
  a behavioural claim.
- **The ARGV0-ONLY policy is a secret-handling assertion (§11.4.10).** Piping `$BASH_COMMAND` to the helper would
  hand every typed command — including anything pasted into the shell — to a label process.
- **Latency and prompt-overhead bounds live inside the suite.** A renderer slow enough to be noticeable in every
  prompt is a usability defect the suite catches; the gate only reads the suite's exit code.
- **`UNCONFIRMED` is a required doc token.** The docs must be honest about whichever renderer surfaces nobody has
  verified on a real terminal, rather than implying all of them are confirmed.
- **Honest scope (§11.4.6).** A full PASS proves the renderers against a temp state dir and a live `label-busd`.
  It does not prove rendering inside every real terminal/emulator combination — which is exactly what the
  `UNCONFIRMED` token exists to record.

## Internal behaviour
Parses the three flags, guards `root` (exit 2), then runs structural checks (a)–(e) by file inspection, `bash -n`
and token greps. Unless `--structural-only`, it guards `jq`/`go`/`python3` (absence → `undet=1`), runs
`tests/test_render.sh` capturing its log, and treats suite exit 2 as `undet=1` (environment) rather than a FAIL.
Exit precedence: `fail` → 1, `undet` → 2, `structural` → 0 with the labelled banner, else 0.

## Related scripts
- `scripts/label-sync/render/tests/test_render.sh` — the behavioural suite.
- `scripts/label-sync/render/shell-hook.sh` and `shell-integration.bash` — the ARGV0 policy carriers.
- `docs/label-sync/RENDERERS.md` — the documentation asserted by (e).
- `scripts/gates/cm_label_sync_render_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/gates/cm_label_sync_adapters.sh`, `cm_label_sync_hooks.sh`, `cm_label_sync_mcp.sh` — the sibling
  label-sync gates.

## Last verified
2026-12-04 — the structural/runtime split, the CANNOT-DETERMINE rule, the parse-clean-is-not-enough note, flags
and exit contract read from `scripts/gates/cm_label_sync_render.sh` (123 lines) in this worktree.
