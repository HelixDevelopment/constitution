# Memory snapshot: project_llc_rescan_requirement_2026_12_31

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: LLM Catalog rescan requirement 2026-12-31
description: CRITICAL operator requirement: every scan re-checks all catalog items for existence, marks missing, detects moves across/within SMB shares
type: project
```

2026-12-31 20:21 CET, BACKGROUND :: CRITICAL: for LLM Catalog, on every scan all existing items are checked for existence and marked if gone; rescan must detect moves between SMB shares/hosts or within a share so links stay current. Must be tested with all 10+ test types, deterministic machine evidence.

**Why:** operator wants rock-solid, live-verified catalog integrity.
**How to apply:** full spec and test matrix in ~/.cache/helix-work/llm-catalog-plan/REQ-RESCAN.md; unreachable share = inconclusive, never missing; no deletion, only marking; real SMB hosts read-only, no stubs; open decisions listed there (throwaway SMB share, identity strategy). Placeholder ids CON-PENDING-LC-RESCAN-*.
