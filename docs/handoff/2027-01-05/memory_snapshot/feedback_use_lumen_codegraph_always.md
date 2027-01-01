# Memory snapshot: feedback_use_lumen_codegraph_always

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: use-lumen-codegraph-always
description: Operator mandate: all agents and development must fully use Lumen semantic search and CodeGraph; Lumen bulk index may keep running
metadata:
  type: feedback
```

Operator (2026-12-02): Lumen is actively used and its long CPU-bound bulk index (ollama embeddings, ~8 cores) is expected: keep it running, do not throttle. All active development and ALL agents/subagents MUST fully use Lumen semantic search and CodeGraph (before grep/find/read).

**Why:** token reduction and better code discovery are explicit goals.
**How to apply:** put "use Lumen (mcp semantic_search) and CodeGraph first" in every agent brief; do not kill/throttle the ollama or lumen index processes. See [[project-jev-activation-decisions-2026-12-01]].
