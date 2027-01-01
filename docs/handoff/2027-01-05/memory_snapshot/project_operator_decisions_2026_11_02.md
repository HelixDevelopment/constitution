# Memory snapshot: project_operator_decisions_2026_11_02

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-11-02
description: "Operator answers (AskUserQuestion, 2026-11-02) unblocking extension-engine redesign, hook registration, v73.2 gating, env tests, oracle debt, anchor re-mint"
metadata:
  node_type: memory
  type: project
  originSessionId: 013b6b97-2330-9750-4ee5-95de77324e46
  modified: 2026-11-02T21:31:24.617Z
```

Genuine AskUserQuestion answers 2026-11-02 (constitution repo):
- Round-5 NO-GO (F1 ambient override class): fix narrowly as one class, new Opus review limited to that class, F2-F7 follow-ups.
- Ownership redesign: D1 tracked ledger (.constitution/wiring.json + untracked signed local file); D2 Claude plugin/marketplace to project scope; D3 retire <project>/skills seam + Codex <project>/prompts wiring; D4 adopt .agents/skills; D5 per-root reference file; D6 non-interactive adopts nothing pre-existing.
- Register the destructive-path guard (guard-destructive-paths.py) as user-level PreToolUse hook: YES, show exact settings diff, reversible.
- wave-dpctf / video-quality-mcp: keep scanned, ask upstream for licence.
- v73.2: release as pre-release, labelled provisional (§11.4.290); generator atomic fix lands in v73.2 only if v2 passes re-review.
- Env tests (label-sync latency, speckit .specify, fk test_53): honest SKIP-with-reason + tracked items.
- Anchor 140/141 collision: re-mint later mandate under next free number (separate reviewed item).
- fastcycle S5/S6: create a real tracker DB in a fixture project via engine.
- Oracle debt (322): continuous background burn-down, lower baseline each cycle.
- After v73.2: continuous release train (§11.4.230(F)).

**Why:** unblocks all operator-owned items. **How to apply:** execute these as tracked work; D1-D6 change shipped behaviour so migration + rollback per docs/design/extension_engine_ownership_redesign.md.

Later answers 2026-11-02 (ownership-redesign open questions):
- Locking/key: flock on shared _installed/<id>.refs; reuse the engine's per-checkout signing key.
- Skills dirs: wire both .claude/skills and .agents/skills; verify live on opencode, adjust if duplicates.
- actions/generated/codex: keep generated set for now (only retire dead wiring).
- Qwen: mark UNTESTED/SKIP, no wiring claim (CONFIG-ONLY shims).
- Anchor 140/141: no new number; fix stale citations + dated "resolved 2026-08-18" note (supersedes re-mint line above).
- gate env: systematic allowlist replacement (fresh fixer, narrow Opus review).

Later answers 2026-11-03 (env-class review rounds):
- After first env-review NO-GO: one bounded fix round for F1-F4.
- After second NO-GO: fix N1-N3, declare the census best-effort tripwire (undetected forms listed, like 11.4.287). Final review GO-with-follow-ups (F1-F9 minor, v73.3).
- v73.2 released 2026-11-03 as provisional pre-release (tag helixconstitution-v73.2, commit 92a9ecf) on all remotes + GitHub/GitLab/Gitea releases.
- OPEN, asked of operator: atm1220_r9 (HELD snapshot, 546 conflicts) merge/carry/leave; may atm1217-r3..r6 be deleted unarchived.

Answers 2026-11-03 14:3x (blocker round):
- atm1220_r9: carry real work only (cherry-pick b61583e + V4 rounds after review, drop HELD snapshot 4b13814), retire after merge confirmed.
- atm1217_r9 + agentlabel_r1: independent review of both now; merge each only on GO.
- Retire the 17 contained refs only; keep atm1217-r3..r6 for now.
- killpg gate: prune third-party, triage own-org llmctl findings.
- Release train: continuous provisional releases; full retest in background, promote first that passes.
- Guard hook refresh: show diff first, do nothing until approved.
- wave-dpctf/video-quality-mcp licence: open issues upstream (agent opens them).
- Ownership redesign: start wave by wave in v73.3. Trust-lock flake: guarded test hook. Oracle debt: burn down in waves via submodule commits + pointer bumps. ~/.claude/CLAUDE.md wording fix (diff first) + real speckit fixture for bridge LIVE branch.

Answers 2026-11-03 (later): killpg own-org submodule defects: fix in submodules (test-first on its main, review, push there first, then bump pointer here same wave). atm1217_r9 NO-GO -> structural replacement with fresh review budget; r9 stays unmerged as reference. Replacement design (2026-11-03 20:3x): parser = mvdan/sh pinned third-party submodule + Go helper; unit = outermost top-level statement; ATM-1041/1125 base commits (c67292d, 013514e) ride in the same review scope; if replacement also runs out of rounds without GO: abandon baseline-delta, keep whole-file.
