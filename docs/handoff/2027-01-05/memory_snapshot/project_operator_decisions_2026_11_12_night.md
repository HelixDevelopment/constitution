# Memory snapshot: project_operator_decisions_2026_11_12_night

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-11-12-night
description: "Operator answers 2026-11-12 23:30 to the blocker/decision sweep: idguard strict, CON-046 rerun same day + restore text, security apply after GO, Jev prefer typesafe, reap orphans, prune caches, secrets report-only"
metadata:
  node_type: memory
  type: project
```

Genuine operator answers (AskUserQuestion, 2026-11-12 ~23:30 CET):
- Identity guard r4: accept the strict stated-identity model (58% more refusals documented; agents state identity in every commit command).
- CON-046: let screen 3 finish, rerun all three screens on one calendar day (it crosses midnight); restore the full CON-046 description via the engine (main's cut to title was not intended).
- Security scripts: apply after independent review GO, with read-back (authorised scope only; Codeberg force-block UNCONFIRMED; no force test leg).
- Jev endpoint: operator exports CMA_JEV_PREFER=jev-typesafe until toolkit failover fix lands.
- Orphans: agents authorised to reap the 12 jev_server.py (ppid 6709) after verifying each pid by cmdline+parent, then llmctl daemon-reload.
- Disk: agents may free space incl. own scratchpad (safe_rm_rf) AND container/build cache prunes (reversible).
- Secrets in other repos: report only (paths + key kinds, no values); operator rotates; two huge Android repos stay skipped, recorded.

**Why:** unblocks release path. **How to apply:** see [[operator-decisions-2026-11-12-evening]].

**Reminder 2026-11-13 00:34 (genuine):** regularly fetch/pull latest main from all upstreams (features/fixes from other projects incorporating the Constitution). Check via a scratch clone, never the live checkout. First check found origin/main moved 02c10935 -> bd0036bd (6 sonarqube registry-login commits by operator, 2026-11-12 23:28). All vehicles (base 02c10935) must merge latest main before landing; expect manifest/census/anchor-regeneration conflicts; re-run --verify-manifest after merge.
- Jev live probe default (recorded 2026-11-13 from standing orders, relayed not verbatim): keep CMA_JEV_LIVE on when key+credit exist; Jev decision model always used if key+credit exist. Toolkit r3 review: GO-with-follow-ups (F1 MCP max-attempts 0 -> 1 vs gate 3; F2 one-sided default tests; F3 changelog over-claim; F4 decision record cite; N1 uppercase HTTPS:// scheme in jev-gate.sh -> separate item).

## Operator answers 2026-11-13 14:5x (interactive questions, genuine)
- CON-243 and CON-262 = ONE defect (link as duplicates of one canonical head; CON-308 may then close as duplicate of that head).
- Guard G1 (§11.4.287 class U false positive): FIX it, keep fail-closed, class P stays non-overridable; RED test + mutants + independent review.
- llmctl capacity verdict `undetermined`: BLOCK local start (use hosted Jev if key present, else recorded reasoned absence).
- Terminator Dependabot PRs #1/#3/#4: agent reviews each, merges only clean ones, reports the rest.
- (14:5x batch 2) Jev toolkit: land on claude_toolkit main ff-only to all upstreams + bump constitution pin same wave (authorised). CMA_JEV_LIVE=1 default (key+credit) CONFIRMED. N1 uppercase HTTPS:// = separate item, fix next round. v73.4 PROVISIONAL cut as soon as the GO vehicles are landed, no fixed hour.
