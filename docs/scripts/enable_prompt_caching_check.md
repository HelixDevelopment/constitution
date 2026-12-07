# enable_prompt_caching_check.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Flags](#flags)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

§11.4.141 **Measure M1** warm-cache confirmation helper.

It confirms the governance-prefix prompt cache is **WARM** — i.e. `cache_read_input_tokens > 0` on the
governance-bearing turns of a transcript — and reports the cache-read ratio.

Run it when: you want the captured evidence that M1 actually engaged. A **warm** cache is that evidence; a **collapsed
(~0)** cache-read is the signature of a **silent invalidator** (a per-turn timestamp, UUID, or unsorted JSON placed
ahead of the cache breakpoint) and this check **FAILs**.

It is the human-runnable confirmation step referenced by `enable_prompt_caching.md`, and it is also the building block
for the §1.1 paired mutation: inject a pre-breakpoint volatile and this check must FAIL.

**Design:** a thin, transparent wrapper over `token_accounting.sh aggregate` (the authoritative Anthropic `usage`-object
reader), adding the warm/ratio verdict on top of the cost aggregation. It **never** trusts `tiktoken` or the
client-side `total_cost_usd` (§11.4.141).

## Prerequisites

- `bash`, **`jq`**. Absent → exit `2`.
- `scripts/token_accounting.sh` in the **same directory**. Absent → exit `2`.
- A transcript file (JSONL or JSON) containing `usage` objects, in either accepted shape:
  - **JSONL** — one object per line carrying a `usage` object (Anthropic API style), or a top-level result with
    `.usage` (Claude Code `--output-format stream-json` style);
  - **JSON** — a single Claude Code `--output-format json` result object with `.usage`, or an array of such objects.
- No env vars are read.
- Permissions: read access to the transcript. **No writes, no network, no device mutation, no commit.**

## Usage examples

```bash
# Basic check
bash scripts/enable_prompt_caching_check.sh --transcript ~/.claude/transcripts/session.jsonl

# Strict steady-state check: require at least 50% cache-read
bash scripts/enable_prompt_caching_check.sh \
  --transcript session.jsonl --min-ratio 0.5

# An explicit model (only used to resolve a price row — cost is incidental here)
bash scripts/enable_prompt_caching_check.sh --transcript session.jsonl --model claude-sonnet-4

# JSON only, no human summary on stderr (for a script)
bash scripts/enable_prompt_caching_check.sh --transcript session.jsonl --quiet

# Help
bash scripts/enable_prompt_caching_check.sh --help
```

What you should see: one **JSON line on stdout** plus a human summary on stderr (unless `--quiet`).

```text
stdout: {"warm_cache":true,"cache_read_ratio":0.83,"sum_cache_read_input_tokens":412000,"sum_input_tokens":84700,"min_ratio":0,"verdict":"WARM"}
stderr: enable_prompt_caching_check: WARM (cache_read_ratio=0.83, min=0) — session.jsonl
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **WARM** — `cache_read_ratio >= min_ratio` **and** `cache_read > 0` |
| `1` | **COLD** — the cache collapsed, or the ratio is below `--min-ratio`. A silent invalidator is suspected |
| `2` | Environment error — `jq` or `token_accounting.sh` missing, transcript not found, no `usage` objects, empty aggregator report, unknown argument, `--transcript` omitted |

The use of `1` for COLD is deliberate: it is the same code a test failure returns, so a caching regression fails a
build.

## Flags

| Flag | Meaning |
| --- | --- |
| `--transcript FILE` | **Required.** JSONL/JSON with `usage` objects |
| `--model ID` | Model id (default `claude-opus-4-8`). Only used so the aggregator can resolve a price row — cost is incidental, the warm/ratio fields are what matter |
| `--min-ratio R` | Minimum acceptable `cache_read_ratio` in `0..1` (default `0` — any positive cache-read counts as warm). Raise for a stricter steady-state check, e.g. `0.5` |
| `--quiet` | Suppress the stderr summary |
| `-h`, `--help` | Print the header (through line 40) and exit `0` |

## Edge cases

- **No `usage` objects in the transcript.** The aggregator fails and this script exits `2` with
  `token_accounting.sh aggregate failed (no usage objects in transcript? — that is itself a §11.4.1 FAIL-bluff, not a
  cold cache.)`. This is an important distinction: an *unmeasurable* run is not a *cold* run, and reporting `2` keeps
  them apart.
- **An empty aggregator report** → exit `2` (`empty report from aggregator.`).
- **`min_ratio` is passed to `jq` as `--argjson`**, so it must be valid JSON — `--min-ratio 0.5` works, `--min-ratio
  abc` is a `jq` error surfacing as a non-zero result.
- **`--transcript` pointing at a directory** → `[ -f … ]` fails → exit `2` (`transcript not found`).
- **A missing option value** (e.g. a trailing `--model` with nothing after it) shifts onto an empty string and falls
  through to the next iteration — the flag's value becomes whatever followed, or the run ends with the previous value
  intact. There is no explicit "option needs a value" check; an unparseable tail yields the default.
- **An unknown argument** → exit `2` with `unknown arg '<arg>'`.
- **`--help` output is slightly mangled.** The help is produced by `sed -n '1,40p' "$0" | sed 's/^# \{0,1\}//'`, which
  also strips the `#` from the shebang, so the first line prints as `!/usr/bin/env bash`. Cosmetic only — same
  behaviour in `subagent_tier.sh`. Reported, not fixed (out of this pass's file scope).
- **`warm_cache` is reported separately from the verdict.** `warm_cache` comes from the aggregator; the verdict applies
  your `--min-ratio` on top. A transcript can be `warm_cache: true` and still `COLD` if the ratio is below a raised
  threshold — read both fields.

## Internal behaviour

1. Resolve `SCRIPT_DIR` (from `BASH_SOURCE`/`$0`) and `TOKACC="$SCRIPT_DIR/token_accounting.sh"`.
2. `_die` helper: message to stderr, exit `2`.
3. Require `jq`; require `token_accounting.sh` to exist (either executable or merely present).
4. Parse the flags; `--help` prints lines 1–40 with the leading `#` stripped.
5. Require `--transcript` and that the file exists.
6. Run `bash "$TOKACC" aggregate --transcript "$transcript" --model "$model"` and capture its JSON report; a failure or
   an empty report is exit `2`.
7. Pipe the report through `jq -c --argjson minr "$min_ratio"` to project
   `{warm_cache, cache_read_ratio, sum_cache_read_input_tokens, sum_input_tokens, min_ratio, verdict}` where
   `verdict = (warm_cache and cache_read_ratio >= minr) ? "WARM" : "COLD"`.
8. Print the JSON line to stdout; unless `--quiet`, print the human summary to stderr.
9. Exit `0` on `WARM`, `1` on `COLD`.

## Related scripts

- `scripts/token_accounting.sh` — **the authoritative aggregator** this wraps (`aggregate`, `verdict`, `prices`).
  `docs/scripts/token_accounting.md`.
- `docs/guides/enable_prompt_caching.md` — the M1 feature this check verifies.
- `scripts/subagent_tier.sh` — Measure **M2** of the same §11.4.141 mandate (model tiering).
  `docs/scripts/subagent_tier.md`.
- §11.4.141 (M1 — prompt-cache the governance prefix), §11.4.6 (measured proof), §11.4.69 (captured evidence,
  `feature_class: token_efficiency`), §1.1 (the silent-invalidator paired mutation), §11.4.67 (parse-clean).

## Last verified

2026-12-04 — `bash -n` clean, and the exit-`2` environment path executed for real:

```bash
$ bash -n scripts/enable_prompt_caching_check.sh && echo PARSE-OK
PARSE-OK

$ bash scripts/enable_prompt_caching_check.sh; echo "RC=$?"
enable_prompt_caching_check: --transcript required
RC=2
```

`--help` also runs (read-only, exit `0`). A WARM/COLD verdict needs a real Claude Code transcript with `usage`
objects, which this checkout does not carry; the reader can reproduce one on their own host:

```bash
bash scripts/enable_prompt_caching_check.sh --transcript ~/.claude/transcripts/<session>.jsonl; echo "RC=$?"
# expect RC=0 (WARM) on a cache-engaged session, 1 (COLD) if the cache collapsed, 2 if unmeasurable
```
