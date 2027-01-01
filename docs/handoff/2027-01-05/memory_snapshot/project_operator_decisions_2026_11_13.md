# Memory snapshot: project_operator_decisions_2026_11_13

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-11-13
description: "Operator answers 2026-11-13 evening (interactive): G1, created_at, round budget, netgate scope, guard PE items, v73.4 scope, installer flake"
metadata:
  node_type: memory
  type: project
  originSessionId: 74ce2b36-bc1b-48fc-b31c-c523fed7b15e
  modified: 2026-11-13T19:55:56.767Z
```

Answers given via AskUserQuestion on 2026-11-13 (~20:55 CET):
- G1 (guard eval false positive, class U): CONTINUE with a fresh agent, merged with PE-1..5 into vehicle `vehicle/guard-pe-g1` (trailer CON-PENDING-GUARD-PE-G1). Class P stays non-overridable; if a safety classifier stops it, stop and report.
- created_at of CON-243/CON-308: add an engine `restore-created-at` path NOW (vehicle `vehicle/engine-created-at`, trailer CON-PENDING-ENGINE-CREATEDAT, also root-cause CON-339). Lander applies the restore plan when landing; never hand-edit the DB.
- Round budget: fresh structural fixer + fresh reviewer rounds continue until GO for CON-234 (fix227) and tracker intake too (no cap).
- fix227 netgate end state: pinned allow-list of the 128 real command lines + runtime layer, limits disclosed honestly (not claimed as proof of default-deny).
- Guard PE-1..5 (pre-existing class P silent allows): fix now in a new structural vehicle (merged with G1).
- v73.4 PROVISIONAL: cut with the GO vehicles, carry the rest to v73.5.
- Installer fix: reviewer decides on test_round8 / uutils timeout process-group causality; track both as separate items, do not hold the SIGPIPE fix.

**Why:** operator unblocking order BACKGROUND :: CRITICAL 2026-11-13 20:51.
**How to apply:** cite these when launching fixers/reviewers; relayed, not verbatim. See [[project-operator-decisions-2026-11-12-night]].
