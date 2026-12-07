---
name: tiered-code-retrieval
description: Use whenever you are about to search or read code in this repository — "where is X", "who calls Y", "how does Z work", "find the code that does W", or before any grep/read on source. Enforces the mandated tier order CodeGraph (structural) → Lumen (semantic) → native read (last resort), and tells you how to report a tier that is unreachable instead of silently downgrading.
---

# Tiered code retrieval (CodeGraph → Lumen → native read)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T02:19:55Z |
| Status | active |

## Table of contents

- [Decide the tier BEFORE you search](#decide-the-tier-before-you-search)
- [Procedure](#procedure)
- [Limits you must state, not paper over](#limits-you-must-state-not-paper-over)
- [When a tier is unreachable](#when-a-tier-is-unreachable)

Normative source: `docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md`.
Governing anchors: §11.4.78 (CodeGraph mandate), §11.4.275 (Lumen + universal accessibility),
§11.4.141 (token efficiency), §11.4.201 (a measurement you did not make is not evidence).
Gate: `scripts/gates/cm_code_retrieval_policy.sh`.

## Decide the tier BEFORE you search

| If the question is… | Use | Tools |
| --- | --- | --- |
| **TIER 1** structural ("where is X defined", "who calls Y", "what breaks if Z changes", "list this file/package") | **CodeGraph** | `codegraph_search`, `codegraph_node`, `codegraph_callers`, `codegraph_callees`, `codegraph_impact`, `codegraph_files`, `codegraph_explore`, `codegraph_status` |
| **TIER 2** semantic / intent ("how does X work", "where is the logic that does Y", "which code enforces Z") | **Lumen** | `semantic_search`, `index_status`, `health_check` |
| **TIER 3** you already know the file and the line range | **native read** | `read`, `grep`, `find` |

`grep` + `read` for a question the indexes can answer is a policy violation, not a style
choice. It costs more tokens and more tool calls, and it builds a shallower model of the code.

## Procedure

1. **Structural** → call `codegraph_search` (small payload) first; escalate to
   `codegraph_explore` only when you need several files at once (it returns verbatim source
   grouped by file, 4–30 KB per call — one call instead of many reads).
2. **Semantic** → call `semantic_search`. Read the top-k *file paths* before reading bodies.
3. **Before claiming a symbol does not exist** → call `codegraph_status`; the answer must come
   from the index, never from a failed grep (an empty grep is "could not look", §11.4.273).
4. **Native read** → use it for the body you were pointed at, for exact-line verification, and
   for every file class the indexes cannot see (see “Limits”).
5. **After you changed code** → the indexes are stale until resynced; say so rather than
   presenting a stale hit as current.

## Limits you must state, not paper over

* **Shell (`.sh`) and Kotlin (`.kt`) are NOT indexed by either engine.** Measured on this
  repository: 726 CodeGraph-indexed files, zero of 1,670 tracked `.sh` files; Lumen's chunker
  skips the same extensions. → For shell questions the correct route is **Tier 3 native read**,
  and a "no results" from Tier 1/2 on a `.sh` file is not a search failure.

* **Tier 1 covers `.py .go .ts .js .yaml`-class source only.**
* **Lumen's latency is dominated by the local embedder** (16.6 s per query measured under host
  load 29; <0.2 s on an idle host). If `semantic_search` is slow, report the measured latency —
  do not silently fall back to grep and call the tier "unavailable".

* **The indexes are readers.** Never run `codegraph index` / `lumen index` from an agent turn:
  `scripts/codegraph/codegraph_safe.sh` and the operator own the write path (§11.4.80(5)).

## When a tier is unreachable

Say so explicitly, in this shape:

> Tier 1 (CodeGraph) unreachable: `<the exact error>`. Falling back to Tier 3 (native read).

Then report it as a defect. A silent downgrade is what makes the whole policy decorative.
