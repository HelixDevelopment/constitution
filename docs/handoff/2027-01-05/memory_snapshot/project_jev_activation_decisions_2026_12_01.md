# Memory snapshot: project_jev_activation_decisions_2026_12_01

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: jev-activation-decisions-2026-12-01
description: "Operator decisions + root causes for making the Jev decision layer actually active (TypeSafe primary), 2026-12-01"
metadata:
  node_type: memory
  type: project
  originSessionId: ea8542ec-c6e8-4bfe-9216-923c01b45c43
  modified: 2026-12-01T21:25:45.603Z
```

Root causes found 2026-12-01 (live evidence): OpenRouter out of credits (402, total_usage 20.20 of 20) hidden as generic endpoint_error; endpoint ranking static with TypeSafe LAST (prio 40) so dead OpenRouter always won; calibration impossible (gate rows lack state_text, 203041/203041 skipped, no timer); no periodic status reporting; local decide-nli running on 8096 but not detected.

**Operator decisions (2026-12-01, interactive):**
- TypeSafe.ai (key in the operator's key file, name in the private list) is the MAIN Jev provider and MUST work (verified live HTTP 200).
- Hosted stays shadow-only at the gate (keep §11.4.279 clamp); hosted used for jev_ask routing/token savings.
- OpenRouter: classify 402 as out_of_credits, cooldown + auto-recover.
- Multi-model: cascade by rank (TypeSafe 5 > OpenRouter 8 > local 10 > LAN 20).
- Status: session-start banner + periodic in-session line + alerts on change + daily written report (all four).
- Calibration labeler: main LLM alias, lightest capable; schedule: daily timer + weekly + sample-size trigger + manual (all four).
- Delivery: hotfix PR first (ranking+402+failover), then full bundle; PROVISIONAL pre-release, agent merges PRs after independent Opus-xhigh GO + green tests; ff-only push to all upstreams.

**Why:** operator wants active decision-model use to cut tokens. **How to apply:** continue from hotfix PR in submodules/claude_toolkit (prio change already edited on main working tree, uncommitted at time of writing).

**Order 2026-12-01 22:56 (BACKGROUND, IMPORTANT):** build scripts/update.sh (recursive fetch + rebase, no push) then scripts/setup.sh (curl installer; install.sh forwards to it; creates/extends AGENTS/CLAUDE/QWEN/GEMINI inheritance; codegraph init + lumen index only after verified success); both PR-merged after exhaustive review; then ONE final Constitution release covering all queued work. Scripts partly existed (setup.sh, install_constitution.sh, update_constitution.sh, sync/*): extend, don't replace. Builders work in worktrees feat/update-sh and feat/setup-sh under ~/.cache/claude-tmp.
