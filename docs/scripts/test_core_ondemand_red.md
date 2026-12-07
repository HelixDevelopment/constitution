# test_core_ondemand_red.sh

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

The T105 RED test for T113's **core-vs-on-demand governance restructuring** — SpecKit-004, User Story 4 /
Phase E, plan T-E02, FR-013 / FR-022 / SC-005. The restructuring is structural only: what the CLI *auto-loads*
becomes a small CORE, and anchor BODIES move to on-demand documents loaded by reference. **Substance must be
unchanged** (FR-022), mirrors stay in lockstep (§11.4.157) and block integrity holds (§11.4.227(B)) — and this
file is what proves all three.

The incident it reproduces exactly is the recorded **P-20 / RC-06** dispatch failure, quoted verbatim from
`docs/requests/agent_registry.jsonl:2583`:

> `{"ts": "2026-09-26T14:08:33Z", "event": "crashed", … "note": "haiku dispatch failed: Prompt too long (~421k tokens vs 200k limit; project preamble exceeds haiku context, req_011CfSBXm7Kn6enyUT1UEaWd). Respawn on sonnet. Lesson: never dispatch haiku in this repo."}`

The same incident is cited by §11.4.231(D.1). Its measured payload is the two real files that make up "the chain
every Claude Code agent loads" — the project `CLAUDE.md` (337,329 B, `@`-importing `constitution/CLAUDE.md` at
`CLAUDE.md:20`) plus `constitution/CLAUDE.md` (834,628 B) = **1,184,825 B ≈ 296k tokens** against a 200,000-token
/ 800,000-byte threshold. The test uses the SAME payload and the SAME threshold as the incident, per §11.4.199 —
never a hand-rolled approximation.

## Prerequisites

- `bash`, `python3`, `mktemp`, `wc`.
- The ten declared carrier files the test governs: `constitution/{CLAUDE,AGENTS,QWEN,GEMINI}.md`, the
  project-layer `{CLAUDE,AGENTS,QWEN,GEMINI}.md`, `constitution/CLAUDE_ANCHORS_FULL.md` and
  `docs/PROJECT_GOVERNANCE_ANCHORS.md`. `Constitution.md` itself is deliberately **excluded** — it already is
  the full-text reference the carriers point at, and is not auto-loaded.
- `constitution/scripts/anchors/anchor_lib.py` (imported live) and the block-integrity / lockstep gates.
- A live session transcript `docs/requests/agent_registry.jsonl` whose record 2583 is re-confirmed at run time.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_core_ondemand_red.sh
```

No flags and no documented environment variables. `est tok` throughout means **bytes/4**, always labelled an
estimate per `research.md:20` — never a tokenizer count. The real green acceptance for T119 reads recorded
`usage`, not bytes/4.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held: `SUMMARY pass=N fail=0`. |
| `1` | Any check failed — including the golden-bad case, where **one dropped line must FAIL** the substance check. |
| `2` | The scratch root could not be created (`cannot create temp dir (TMPDIR unusable)`). |
| `130` | Interrupted by `INT`; the trap reaps children and removes the temp dir first. |
| `143` | Terminated by `TERM`; same reap-and-clean sequence. |

Caller-relevant points:

- `130` / `143` are signal-derived codes emitted from **traps**, not verdicts. A runner that records them as
  "test failed" loses the distinction between a cancelled run and a red one.
- The final status is `[ "$FAIL" -eq 0 ] && exit 0 || exit 1` — explicit both ways, so the `SUMMARY pass=… fail=…
  total=…` line is not the only account but it is the only place `total` appears.
- The file never emits `3` or `4`, and there is **no `77`**, so a partial acceptance is impossible: this suite is
  red or green.

## Internal behaviour

- **Substance check (FR-022):** the sorted **multiset of anchor-body lines before == after**. "Anchor-body
  lines" is deliberately defined simply and robustly: every line of a declared file from its **first
  anchor-opener-shaped line** (any of `### §`, `**§`, `- §` — the three forms `anchor_lib.py` and
  `covenant_propagation_engine.sh` both recognise) through EOF. The header records that this simpler definition
  was cross-checked once, 2026-09-29, against a sum of `extract_anchors()`'s own per-anchor body line counts for
  the 7/10 files it parses cleanly — identical line sets, computed a cheaper way.
- **Golden-bad:** dropping exactly **one** anchor-body line must FAIL the substance check. Without it the
  multiset comparison could be vacuously satisfied by a restructuring that deleted content.
- **Block integrity (§11.4.227(B)) and lockstep (§11.4.157)** gates run as part of the suite, so a restructuring
  that renumbers or desynchronises mirrors fails here as well as in its own gate.
- `reap_children` plus `rm -rf "$TMP"` on `INT`/`TERM` — this is the only suite in the group that reaps children
  on signals rather than only on `EXIT`.
- The P-20 record is **re-confirmed live** rather than only quoted: a stale `agent_registry.jsonl` fails the
  check instead of quietly reproducing a memory of the incident.

## Edge cases

- **A documented, honest discrepancy is carried rather than reconciled (§11.4.6):** live `wc -c` of the same two
  files on 2026-09-29 gives `1,171,957 B`, i.e. 12,868 B (~1.1%) **below** R2's recorded `1,184,825 B`, while the
  individual file sizes match R2 character-for-character. The most plausible explanation recorded is harness
  wrapper text around each injected file (`Contents of <path> (project instructions, checked into the
  codebase):`), explicitly marked `UNCONFIRMED` — and immaterial, because neither figure is close to the 800,000
  B threshold.
- **A genuine pre-existing defect in three declared files is documented and explicitly OUT OF SCOPE:**
  `anchor_lib.extract_anchors()` raises `MalformedHeadingError` on the project-layer `AGENTS.md`, `QWEN.md` and
  `GEMINI.md` at `**§11.4.1 extension (Phase 33, 2026-05-05) — FAIL-bluffs equally`, because the closing `**` sits
  on the next physical line. This is why the suite computes its own line set instead of calling
  `extract_anchors()` per anchor.
- **`bytes/4` is an estimate.** A future re-pricing of "est tok" changes the recorded headline number without
  changing the verdict.
- **Not covered:** whether the *on-demand* documents are actually reachable by an agent after the restructuring —
  this file proves substance preservation, not load-path correctness.

## Related scripts

- `test_escape_classify_red.sh`, `test_2nd_display_triage_red.sh` — cited in the header as the precedent for a RED
  test that pins an unspecified implementation detail before the implementation exists.
- `scripts/anchors/anchor_lib.py` — `extract_anchors()`; imported live and the source of the documented
  `MalformedHeadingError`.
- `scripts/gates/lib/covenant_propagation_engine.sh` — the block-integrity engine whose three anchor-opener forms
  the line-set definition mirrors.
- `docs/requests/agent_registry.jsonl:2583` — the recorded P-20 incident, re-confirmed at run time.
