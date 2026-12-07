# Tiered code-retrieval policy (CodeGraph → Lumen → native read)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:30:00Z |
| Status | active |

## Table of contents

- [1. The order](#1-the-order)
- [2. What each tier actually returns](#2-what-each-tier-actually-returns)
- [3. Reachability (what "reachable" means, per platform)](#3-reachability-what-reachable-means-per-platform)
- [4. Honest limits (measured, not assumed)](#4-honest-limits-measured-not-assumed)
- [5. Enforcement](#5-enforcement)

This document is the **normative retrieval policy** for every agent working in this
repository (Claude Code, Pi, OpenCode, Codex, and any dispatched subagent). It converts
§11.4.78 (CodeGraph), §11.4.275 (Lumen) and their wiring into an **enforced, testable
order** instead of an advisory hope.

Gate: `scripts/gates/cm_code_retrieval_policy.sh` (§11.4.108 runtime signature).
Skill: `skills/tiered-code-retrieval/SKILL.md` (agent-facing, loaded by both Claude Code
and Pi from `skills/`).

---

## 1. The order

| Tier | Question shape | Mechanism | MCP tools |
| --- | --- | --- | --- |
| **TIER 1 — structural** | "where is X defined", "who calls Y", "what breaks if I change Z", "what is in this file / this package", "does symbol S exist" | **CodeGraph** (structural index over `.codegraph/codegraph.db`) | `codegraph_search`, `codegraph_node`, `codegraph_callers`, `codegraph_callees`, `codegraph_impact`, `codegraph_files`, `codegraph_explore`, `codegraph_status` |
| **TIER 2 — semantic / intent** | "how does X work", "where is the logic that does Y", "which code enforces Z", "find the implementation of this concept" | **Lumen** (embedding index; natural-language search) | `semantic_search`, `index_status`, `health_check` |
| **TIER 3 — native read** | only after 1 and 2 returned nothing usable, OR when you already know the exact file+line range | `read` / `grep` / `find` | — |

**Hard rules.**

1. A Tier-1 question answered by `grep` + `read` when CodeGraph is reachable is a
   **policy violation**, not a style choice (§11.4.78 mandate wording: "MANDATORY CHOICE").
2. A Tier-2 question answered by `grep` when Lumen is reachable is a policy violation.
3. Native reads are **correct and required** for: reading the body you were already
   pointed at, verifying a specific line, reading a file that CodeGraph/Lumen cannot
   index (see §4), and reading non-code artefacts (docs, YAML, shell — see §4).
4. When a tier is **unreachable**, that is an incident to report — never a silent
   downgrade to Tier 3. The gate fails loudly; the agent states the tier it fell back to
   and why.

## 2. What each tier actually returns

* **CodeGraph** returns *structure*: symbol records, signatures, file paths, edge lists
  (callers/callees/impact), and verbatim source grouped by file for `codegraph_explore`.
  It is precise and cheap per call, but its payload is dense (see §4) — prefer
  `codegraph_search`/`codegraph_node` (small) over `codegraph_explore` (large) when you
  only need a location.
* **Lumen** returns *candidates*: top-k distinct files with a similarity score and
  (without `--summary`) code snippets. It is the only tier that answers by meaning, and
  it is the only tier whose answer quality depends on the embedding model.

## 3. Reachability (what "reachable" means, per platform)

| Platform | Registration file | Verification command |
| --- | --- | --- |
| Claude Code | `.mcp.json` (committed) | `claude mcp list` → `codegraph` + `lumen` **project** entries connected, and **no user-scope shadow** |
| Pi | `.pi/mcp.json` (committed) | `pi mcp list` in a trusted project → both connected. `pi mcp list` prints an explicit warning when the project is not trusted and the file is therefore ignored |
| OpenCode | `opencode.json` (committed, `mcp` block) | `opencode mcp list` → `✓ codegraph` + `✓ lumen` |
| Codex / other | no project MCP config standard | honest gap: Tier 1/2 unavailable → say so and use Tier 3 |

**A user-scope registration of the same name SHADOWS the project one** (measured: Claude
Code reported the user-scope `codegraph serve --mcp` — the *stock, unpatched, write-capable*
binary — while the project wrapper was silently ignored). That is a second code path and
therefore a defect (§11.4.28): the operator must remove the user-scope entry. The exact
commands are in `docs/qa/codegraph_lumen_2026-12-05/APPLY.md`.

## 4. Honest limits (measured, not assumed)

1. **Lumen does not index shell or Kotlin.** Its chunker covers a fixed extension list;
   `.sh`/`.kt` files are invisible to Tier 2. Consequence: **for shell questions Tier 2 is
   not merely weak, it is absent** — those questions go Tier 1 (CodeGraph does not index
   shell either, so `bash` symbols are absent there too) → **Tier 3 native read is the
   correct and only route for shell code.** Do not report a Lumen miss on a `.sh` file as
   a search failure.
2. **CodeGraph does not index shell either** (measured on this repo: 726 indexed files =
   every tracked `.py`/`.go`/`.ts`/`.js`/`.yaml`, and **zero** of 1,670 tracked `.sh`).
   Tier 1 covers Python/Go/JS/TS/YAML only.
3. **CodeGraph's payload is dense.** `codegraph_explore` returns verbatim source grouped by
   file: measured 4–30 KB per call. It replaces *many* read calls with *one* call, so it
   wins on call count and on total bytes for multi-file questions, and loses on bytes for
   single-symbol lookups. Use the narrow tools (`codegraph_search`, `codegraph_node`) when
   you need one location.
4. **Lumen's cost is dominated by the embedder, not by the index.** Every query embeds the
   query string (measured 16.6 s under host load 29, where a healthy idle host is <0.2 s),
   and `lumen search` runs an incremental freshness pass first. On a cold or changed
   corpus that pass can exceed a minute. The wrapper refuses to serve while a live
   `lumen index` writer targets the same collection, because a query during a bulk index
   sees a partial corpus and reports a false "absent".
5. **Neither tier replaces reading the code you are about to change.** A hit is a
   *pointer*; §11.4.199/§11.4.292 require the exact reproduction and the exact source.

## 5. Enforcement

`scripts/gates/cm_code_retrieval_policy.sh` asserts, from real round trips:

* every declared platform config registers **both** servers, and each live server answers
  `initialize` → `tools/list` with the expected tool names (an **unforgeable challenge**:
  a file-reading agent cannot fabricate `codegraph_status`);
* the policy markers exist in this document and in the skill;
* no duplicate/competing registration shadows the sanctioned one **within the files this
  repository owns** (user-scope shadowing is reported as an operator action, since the
  repository cannot and must not edit `~/.claude` or `~/.pi`).

Paired §1.1 mutation: `scripts/gates/cm_code_retrieval_policy_mutation_test.sh` removes a
server from a config copy and deletes a policy marker, and the gate MUST fail on each.
