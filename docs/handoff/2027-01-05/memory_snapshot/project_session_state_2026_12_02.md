# Memory snapshot: project_session_state_2026_12_02

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: session-state-2026-12-02
description: Resume point 2026-12-02 — Jev/update/setup/J-15 release program; read docs/CONTINUATION.md rev 5 on "continue"
metadata:
  type: project
```

Operator program: release #1 (PROVISIONAL: Jev bundle + J-09b hotfix + tmp-leak fix, no update/setup), then update.sh/setup.sh to GO, J-15 (codegraph+lumen sync, user-space installs with pinned sha256, Linux+macOS), live acceptance on /mnt/DATA1TB/projects/naked_but (use a cp -a COPY with an older pin; its pin currently equals main tip), then FINAL release. Fetch+pull all upstreams before release (D12).

**Why:** operator wants TypeSafe as main Jev provider, deterministic evidence, no bluff. **How to apply:** on "continue" read docs/CONTINUATION.md (rev 5), docs/jev/{DECISIONS(D1-D16),MASTER_TODO,WORK_LOG}.md; old-session agents are dead, transcripts under ~/.cache/claude-tmp/.../74ce2b36-.../tasks/. Nothing committed/merged/released as of 13:50. Reviews: J-09b round1 NO-GO (fix done, verification in /tmp/j09b_final3.log), tmp-leak round1 NO-GO, bundle review result unknown. Operator must run the --accept-excluded-change step for fix/base-gates (agent must not impersonate, §11.4.240). Weekly quota unknown (agent cannot read /usage; operator must). Passwords given in chat are never stored.

**Quota 2026-12-02:** weekly all-models 80% used, resets Dec 8 05:59 Europe/Belgrade; wrap-up decided, no new agent dispatches; resume order in docs/CONTINUATION.md.
