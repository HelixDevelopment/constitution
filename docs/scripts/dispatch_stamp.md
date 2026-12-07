# dispatch_stamp.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The environment rule, and why it is one rule rather than a list](#the-environment-rule-and-why-it-is-one-rule-rather-than-a-list)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
  - [The honest `item=?` form](#the-honest-item-form)
  - [Tier caps](#tier-caps)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`dispatch_stamp.sh` is a **stdin filter that guards agent dispatches**: it reads a tool-call payload on
stdin and either allows the dispatch or refuses it, based on whether the dispatch carries a well-formed
§11.4.182 label (`T<N>/<branch> - <alias> - <model> - <effort>`).

It is a hook, not a tool a human runs. It never *breaks* a non-agent tool: an empty or whitespace-only
payload passes straight through with exit `0`.

Two modes:

| Mode | Invocation | Behaviour |
| --- | --- | --- |
| **GUARD** (default) | `printf '%s' "$json" \| bash dispatch_stamp.sh` | Allow or refuse the dispatch. |
| **EXTRACTION** | `printf '%s' "$json" \| bash dispatch_stamp.sh --extract-item-id` | Prints the item id only; **silent** on failure. |

### The environment rule, and why it is one rule rather than a list

The verdict must not depend on what else the caller exports. This was measured, not theorised
(T048 restart round 11, RV11-2 / RV11-5):

- `jq` 1.8.1 auto-loads `~/.jq`, so a `~/.jq` redefining `objects` made the guard **ALLOW** an untagged
  dispatch;
- a `~/.jq` with a syntax error refused **every** dispatch;
- `POSIXLY_CORRECT` put `gawk` into POSIX mode, the awk probe failed, and every dispatch was refused with
  the wrong message.

The fix is a single rule: the first lines re-execute the script with `exec -c` (**an empty environment**)
and export back only a fixed allowlist. It additionally runs `jq` with `HOME=/dev/null/fc-no-home` — a
path that cannot exist — so no `~/.jq` can load at all.

## Prerequisites

- `bash` (the shebang is `#!/usr/bin/env bash`); it uses `shopt`, arrays and `BASH_SOURCE`.
- `jq` and `awk` on `PATH`.
- `scripts/release/release_prefix.sh`-style prefix resolution (reached via `HELIX_RELEASE_PREFIX`).
- A JSON payload on **stdin**.

The re-execution allowlist — the only environment variables this tool (or the prefix resolver it calls)
reads:

| Variable | Role |
| --- | --- |
| `PATH` | Tool lookup. |
| `HOME` | Home resolution for the child process. |
| `FC_DISPATCH_ITEM_ID_RE` | Overrides the item-id pattern. |
| `FC_DISPATCH_EXTRA_ITEM_PREFIXES` | Additional accepted item-id prefixes. |
| `HELIX_RELEASE_PREFIX` | The release prefix used in the expected label. |
| `HELIX_PROJECT_ROOT` | Project root resolution. |
| `FC_DISPATCH_TIER_POLICY` | Tier-cap policy data read by `_fc_tier_check`. |
| `CLAUDE_PROJECT_DIR` | Project directory as the harness reports it. |

Anything else you export is **dropped** before the verdict is computed. `LC_ALL=C` is forced.

## Usage examples

```bash
# GUARD: allow or refuse a dispatch
printf '%s' "$payload" | bash scripts/fastcycle/tokens/dispatch_stamp.sh

# EXTRACTION: pull just the item id (silent on failure)
id=$(printf '%s' "$payload" | bash scripts/fastcycle/tokens/dispatch_stamp.sh --extract-item-id)

# an untagged dispatch for a non-agent tool passes through untouched
printf '%s' '{}' | bash scripts/fastcycle/tokens/dispatch_stamp.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **ALLOWED** — empty or whitespace-only stdin, or exactly ONE well-formed tagged payload. |
| `2` | **REFUSED** — a non-empty payload that is not valid JSON, is untagged, carries more than one payload, or whose model tier exceeds its class's caps. Also **FAIL CLOSED** when the clean re-execution itself could not happen. |

In **EXTRACTION** mode a failed clean re-execution exits `0` and prints nothing, so the filter stays
silent rather than emitting a bogus id.

### The honest `item=?` form

A dispatch that genuinely cannot know its item id may say `item=?`. That form is **always accepted**
(exit `0`). The guard refuses a *missing* item token, not an honestly unknown one — inventing an id to
satisfy a gate would be worse than admitting the gap.

### Tier caps

The label's model tier (read from the payload's `.tool_input.model` where present) must not exceed its
class's caps, else the dispatch is **BLOCKED** (exit `2`). Caps are **data**
(`FC_DISPATCH_TIER_POLICY`), not literals baked into the script (§11.4.231).

## Edge cases

- **Empty or whitespace-only stdin.** Allowed (`0`) — this is how a non-agent tool is left alone.
- **A payload with no label.** Refused (`2`), which is the guard's whole purpose.
- **`item=?`.** Allowed (`0`).
- **Two payloads in one stream.** Refused — a dispatch hook judges one dispatch.
- **A caller-exported `~/.jq` or `POSIXLY_CORRECT`.** Neutralised by the empty-environment re-exec; the
  verdict is unchanged. That immunity is the point of the re-exec, and it is asserted by the test's own
  section P.
- **No clean re-execution possible.** GUARD refuses (`2`, fail closed); EXTRACTION stays silent (`0`).
- **Non-agent tools.** Untouched — a guard that blocked unrelated tool calls would be removed by its own
  users within a day.

## Internal behaviour

1. Disables `xtrace`/`verbose` and unsets `GIT_*` repository-locating variables (git-env-hermetic).
2. Unless already re-executed with `--fc-clean-env`, collects the allowlist values and re-executes itself
   under `exec -c` with only those. Failure → `2` (GUARD) or silent `0` (EXTRACTION).
3. Reads the whole payload from stdin.
4. Empty/whitespace → allow.
5. Otherwise parses exactly one JSON object and extracts the dispatch label, item id and model tier.
6. Validates the label shape, the item token, and the tier caps (caps from `FC_DISPATCH_TIER_POLICY`).
7. GUARD prints the allow/refuse outcome and exits `0` or `2`; EXTRACTION prints only the item id.

## Related scripts

**Invoked from** the agent-dispatch hook path (the label-discipline seams).

**Calls** the release-prefix resolver via `HELIX_RELEASE_PREFIX` (the same prefix source
`scripts/release/release_prefix.sh` uses).

**Guarded by** `scripts/fastcycle/tokens/test_dispatch_stamp.sh` and the round-4 through round-7
regression/mutation suites (`test_dispatch_stamp_r4_regression.sh`, `..._r5_regression.sh`,
`..._r6_mutations.sh`, `..._r7_matrix.sh`, `test_dispatch_stamp_class.sh`).

Anchors: §11.4.182 (label discipline), §11.4.231 (model/effort tiering), §11.4.196 (alias priority).

See also `docs/scripts/track_branch_label.md` (the labeler that produces the labels this guard checks) and
`docs/scripts/transcript_ingest.py.md`.

## Last verified

2026-12-04 — `bash -n scripts/fastcycle/tokens/dispatch_stamp.sh` → exit `0`. `printf '%s' '' | bash
scripts/fastcycle/tokens/dispatch_stamp.sh` → exit `0` (empty stdin is allowed by design).
