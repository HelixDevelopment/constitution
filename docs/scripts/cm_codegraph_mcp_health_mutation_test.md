# cm_codegraph_mcp_health_mutation_test.sh — the §1.1 proof for `CM-CODEGRAPH-MCP-HEALTH`, and the verdict taxonomy the gate uses

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:27:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Part 1 — the verdict taxonomy (every verdict asserted)](#part-1-the-verdict-taxonomy-every-verdict-asserted)
  - [Part 2 — mutants](#part-2-mutants)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_codegraph_mcp_health.sh` and its health tool. This one is worth
reading before you trust a green CodeGraph MCP badge, because it is the most ambitious §1.1 proof
in the directory: it builds a **real, tiny CodeGraph fixture index** with the *stock* writer
(exactly as `tests/test_mcp_readonly.sh` does) in a scratch directory, then classifies it.

Hermetic by construction: the real project, its index, and the operator's `~/.claude.json` are
never touched — `HOME` and `CLAUDE_CONFIG_DIR` are scratch.

### Part 1 — the verdict taxonomy (every verdict asserted)

| Verdict | Code | Cases |
| --- | --- | --- |
| PASS | `0` | `HEALTHY` (real wrapper + probe symbol with controls), `STALE-LOCK-DEAD` (a dead holder is WARN only — golden-FALSE), `LOCK-LIVE-NON-CODEGRAPH` (a live **non**-codegraph pid in the lock is stale, not a holder) |
| FAIL | `1` | `ANCHOR-DRIFT` (the runner patch no longer matches → wrapper exit 5 + empty stdout: *the incident*), `MISSING-WRAPPER`, `VERSION-PIN-MISMATCH`, `SERVER-EXITS-EARLY`, `SERVER-HANGS-AFTER-INIT`, `SERVER-EMPTY-TOOLS`, `SEARCH-MATCHES-ANYTHING`, `WRAPPER-WRITES-DAEMON-FILE` |
| BLIND | `2` | `TOOL-EXITS-0-WITHOUT-ROUNDTRIP` (a stub tool with no `H8` line), and the gate refusing `--heal` / `--no-roundtrip` |
| SKIP | `3` | `NOTHING-DECLARED` (no `.mcp.json`, no index), `BUSY` (tool rc 4: a live writer — never PASS, never FAIL) |

The four-code contract (`0`/`1`/`2`/`3`) is the important part and it is **correct here**: a busy
index is neither healthy nor broken, and a tool that answers without doing a round trip is blind,
not passing. Compare the covenant-propagation family, which uses `0`/`1`/`2`; the tree is not
uniform, so always read the gate you are calling.

Tool-level cases are asserted separately: `WAL-OVERSIZE` (H5 FAIL, with a healthy copy proving H5
PASS), `HEAL-REAPS-DEAD-LOCK`, `HEAL-REAPS-PID-REUSE`, `HEAL-KEEPS-LIVE-CODEGRAPH-HOLDER`,
`HEAL-CHECKPOINT`, `HEAL-CHECKPOINT-SKIPPED-WITH-HOLDER`, and `HEAL-NEVER-FAKES` (anchor drift
plus `--heal` stays FAIL and reports `NEEDS-PATCH-UPDATE`).

### Part 2 — mutants

The tool and gate are copied and **one defect injected per mutant**; the cases that mutant targets
are then re-classified. Each mutant must flip at least one verdict (be KILLED). A survivor means a
defect class is invisible to the fixtures — which is a defect in the *fixture set*, not in the tool.

## Prerequisites

`bash`, `python3`, `git`, `sed`, `cmp`, and a **stock codegraph 1.6.x install** (resolved through
`fk_index_patch.default_src()` unless `STOCK_SRC` is set). `HELIX_CODEGRAPH_SRC` and
`HELIX_CODEGRAPH_RUNNER_DIR` are exported into scratch paths.

## Usage examples

```bash
bash scripts/gates/cm_codegraph_mcp_health_mutation_test.sh
STOCK_SRC=/path/to/stock/codegraph bash scripts/gates/cm_codegraph_mcp_health_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | proof holds — every expected verdict reproduced and every mutant killed |
| `1` | misclassified verdict, or a mutant SURVIVED |
| `2` | environment error (BLIND) — e.g. no stock codegraph install |

## What a FAIL means, and the top three causes

1. **`ANCHOR-DRIFT` did not FAIL** — the runner patch stopped matching and the wrapper silently
   exited 5 with empty stdout. That is the incident this gate was written for; a green result here
   means the gate is looking at the wrong wrapper.
2. **A mutant SURVIVED** — a defect class has no fixture. Add the fixture class; do not "fix" the
   tool to match.
3. **A `BUSY` case FAILed instead of SKIPping** — a live writer is being judged. Nothing about a
   busy index is known, so PASS and FAIL are both wrong.

## Related scripts

- `scripts/gates/cm_codegraph_mcp_health.sh` — the gate; `scripts/codegraph/` — the wrapper, probe and `codegraph_mcp_probe`.
- `scripts/codegraph/fk_index_patch.py` — supplies the stock source the fixture index is built from.
- `tests/test_mcp_readonly.sh` — the writer recipe the fixture mirrors.
- `Constitution.md` §1.1, §11.4.78, §11.4.275, §11.4.201(6).

## Last verified

2026-12-05T03:27:00Z — read directly from `scripts/gates/cm_codegraph_mcp_health_mutation_test.sh`
(lines 1–20). Not executed here.
