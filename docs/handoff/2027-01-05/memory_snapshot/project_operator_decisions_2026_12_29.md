# Memory snapshot: project_operator_decisions_2026_12_29

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-12-29
description: "Operator answers 2026-12-28/29: speed plan, T0/T2 rules, PR dispositions, stop-after-V74-tag, Jev calibration CRITICAL, 10x-faster reminder, landings, open items"
metadata:
  type: project
```

Operator answers 2026-12-28/29:
- Speed plan: Full package. T0 docs review runs on Sonnet. A structural replacement inherits the rounds already used.
- T2 landing with mutation families in background: yes for landing, no for tags. S5 dropped. S3 redesigned: config key plus per-PR recorded exception for the size limit.
- #147 and #148 closed as superseded; #100 regenerate from main; #135 small structural fix (later superseded by merged #165). WP10 staging approved.
- After the V74 tag: STOP, no speed waves after the tag.
- #164 one narrow confirmation round. #166 one narrow fix round (round-3 P1: installer dropped operator hooks sharing a group; fixed, merged 27642917861f).
- CRITICAL (12-29 14:36, reminder 18:26): never break use or real-time calibration of the TypeSafe.ai Jev model and other decision models.
- Reminder 18:27: development process must be at least 10x faster.

Landings (merge shas): #161 b3317acce, #159 a90f447d5, #162 b65df15a7, #150 6fcf88882, #164 5d433d683, #165 ab7f7d49b, #167 e6c466735, #166 27642917861f.

Autonomous decisions awaiting operator confirmation: Jev labeler failed run keeps retained thresholds only when the inputs fingerprint is unchanged (else existing demotion applies); lander agents may `gh pr ready` positively reviewed drafts. Jev audit: live calibration is dead (labeler alias login expired: operator runs `claude auth login` for it or sets MAIN_LLM_ALIAS in ~/.config/jev/env; live timers run from a stale checkout at an old commit, operator must update it).

Open: #168 (final review), #169 (fix round); WP9/WP8/WP11 need operator go-ahead. The 10x-faster order conflicts with Stop-after-tag and Drop-S5; user has not replied.

**Why:** records genuine operator direction and pending conflicts so later sessions do not re-ask or contradict it.
**How to apply:** honour the Jev CRITICAL in every change touching decision models; do not start speed waves after the V74 tag; ask the operator to resolve the 10x-vs-stop conflict and confirm the autonomous decisions.
