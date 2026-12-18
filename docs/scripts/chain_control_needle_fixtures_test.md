# chain_control_needle_fixtures_test.sh — the permanent fixture driver of the carrier lexer and seam scope

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means](#what-a-fail-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Drives `scripts/gates/lib/chain_control_needle.sh` over every fixture in `scripts/gates/fixtures/needle_a5/` (shell and Go, now 50 shell and 16 Go fixtures plus the oracle LEX/GLOB/AWK/NEEDLE rows, extension `.fx` so repository gates do not treat them as scripts) and over the API contracts the review of round 3 found broken: invalid-regex BLIND, a partially unreadable target set is BLIND, selection flags never reach the count pass, `CN_LANG` and `CN_SCOPE_FUNC` are not read from the environment, scope guards, and the stripper's BLIND marker for every unmodelled construct. Each row prints `ok <name>` or `BAD <name>` and the run ends with `FIXTURES-SUMMARY ok=N bad=M`. The shell manifest carries the oracle verdict per fixture; `s07` and `s16` are marked `DOCUMENTED-BOUNDARY` (the oracle says FAIL, the lexer says PASS; recorded, not hidden).

## Usage examples

```sh
bash scripts/gates/chain_control_needle_fixtures_test.sh
bash scripts/gates/chain_control_needle_fixtures_test.sh --lib /path/to/mutated_lib.sh
```

## Exit-code contract

0 when every row is ok, 1 when any row is BAD, 2 on a harness error. Read the `FIXTURES-SUMMARY` line, not only the exit code.

## What a FAIL means

A `BAD` row is a lexer or API regression against a reviewer-found fixture. Read the row name, then the fixture under `scripts/gates/fixtures/needle_a5/`. Never edit the manifest to make a row pass.

## Related scripts

- `scripts/gates/lib/chain_control_needle.sh` — the library under test (`docs/scripts/chain_control_needle.md`).
- `scripts/gates/chain_control_needle_mutation_test.sh` — proves these rows are load-bearing.

## Last verified

2026-12-18 — executed: `FIXTURES-SUMMARY ok=360 bad=0 (round 5, SIGTERM leaves no cn_fx.* directory)`.
