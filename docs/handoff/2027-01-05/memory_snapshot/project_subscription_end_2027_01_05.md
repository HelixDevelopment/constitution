# Memory snapshot: project_subscription_end_2027_01_05

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: subscription-end-2027-01-05
description: "Claude subscription ends 2027-01-05; all work must be done or preserved on remote upstreams so a clean clone + \"continue\" resumes"
metadata:
  node_type: memory
  type: project
  originSessionId: e6360c57-1676-4907-adef-c06e287136dc
  modified: 2027-01-01T15:25:31.940Z
```

Operator (2027-01-01 16:25 CET, CRITICAL): the Claude subscription is canceled on 2027-01-05. Until then all work MUST be either done or fully preserved on the remote upstreams, so a clean full clone of the repo plus a simple "continue" prompt resumes everything.

**Why:** after the cancellation this host's agent state (~/.cache/helix-work, local clones, local branches, memory) may be unreachable; only upstream repos survive.

**How to apply:** push every local-only branch/commit (custody batch branches B1-B6, wip vehicles, PR branches) fast-forward to all upstreams; commit non-secret handoff state (decisions, follow-up register, plans, REQ docs, PR table, resume procedure, operator-only items) into the repo via docs PR and update docs/CONTINUATION.md; never include secrets or env values. Prioritise preservation over new speed/phase-2 work. See [[project_session_state_2026_12_31]].
