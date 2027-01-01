# Memory snapshot: project_operator_decisions_2026_11_17_late

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project_operator_decisions_2026_11_17_late
description: "Operator answers 2026-11-17 afternoon: F6 allowlist, CON-402 trailers, scratch 0700, child ids, glyphs, provisional jobs, baseline N/A, owner checklist, m3w tag-only, key scan names, account name mask"
metadata:
  node_type: memory
  type: project
```

Decisions (2026-11-17 afternoon, interactive):
- CON-516 F6: strict allowlist (ssh://, git@host:path, https:// without query/leading dash); local absolute paths and query URLs refused; tests rewritten.
- CON-402 round-1 commits keep `Roadmap-Item: CON-402`; accept, note it; no rebuild.
- pid 2143807 old partial retest: operator said "Do 1 BY YOU" -> I send SIGINT (done once at ~15:15; verify it ended). Scratch and tmp chmod 0700 (done).
- CON-456: no sub-task child ids (flat PREFIX-NNN only).
- CON-046 blank glyphs: strict ASCII allowlist, no extra denylist.
- 29 provisional items: ship PROVISIONAL, list overdue, no scheduler (v73.5).
- First baseline: per-product live gate recorded N/A (no flashing product), release stays labelled pre-release.
- Owner-only actions: names-only checklist in final report.
- m3w release: tag only over SSH, release SKIPPED/UNCONFIRMED until HTTPS base URL given.
- Key scan: add ACME_API_KEY, ApiKey_Google_Vertex_AI, DEEPSEEK_USE_LOCAL (check per name), VERTEX_API_KEY to the declared list (follow-up item).
- Account name in 9 tracked files: mask in a separate reviewed follow-up commit after v73.4.

**How to apply:** pass to fixers/lander; see [[project_operator_decisions_2026_11_17]].
