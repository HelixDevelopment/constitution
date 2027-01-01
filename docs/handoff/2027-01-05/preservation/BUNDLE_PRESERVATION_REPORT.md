# Bundle preservation report (2027-01-01)

**Revision:** 1
**Last modified:** 2027-01-01T20:15:24Z

Copied verbatim from the conductor host (one sentence masking a contact address; nothing else changed). Derived heads lists are not copied.
Scratch clone: /home/milosvasic/.cache/helix-work/preserve-bundles/repo (remote `github`). Bundles were NOT deleted or modified.

## Method
- 1441 `*.bundle` files (74ce2b36 317, ea8542ec 373, s_227234861411 434, 3d238ae2 317) plus 818 bare-repo bundles (3d238ae2/bare). Each was `git bundle verify`d and fetched into `refs/bundles/<set>/<n>/*`.
- Fetched OK: 1228 (incl. all 818 bare). Not fetchable (missing prerequisite commits, 345 distinct prerequisites not in any reachable local repo): 485. UNKNOWN: 1441 + 818 = 2259 bundles were listed, 1228 fetched + 485 unfetchable = 1713, so 546 bundles (non-bare) are not accounted for by this report; they are neither counted as fetched nor as unfetchable. Re-run the fetch loop to classify them.
- Unreachable = head not an ancestor of any github/* ref (branches, tags, PR refs, preserve/*). 3690 unreachable heads; constitution-descended (shares history with github/main): 12.
- Scan of the 45 unique commits of the 10 candidate heads: gitleaks 8.30.1 (no leaks; planted-fake control reported a leak), regex scan for AWS/GitHub/GitLab/Slack/OpenAI/Google/JWT/private-key/assignment shapes, emails, phones. Hits are test canaries (ZZT1/ZZT3 style fake tokens, *.invalid/example addresses). One operator contact address appears (masked here); it is already present on main. No finding blocked a push.

## Pushed (new refs, no force, read back with ls-remote; PR-less)
| bundle (set/file) | head | subject | unique commits | ref |
|---|---|---|---|---|
| 74ce2b36/0008 vehicle/fix227-r13 | 4adcc6b04 | docs(qa): round 13 of CON-234 ... | 27 (contains r11, r12) | preserve/bundle-74ce2b36-4adcc6b04 |
| 74ce2b36/0006 vehicle/fix227-r12 | dd095a3fb | fix(release): round 12 of CON-234 | 25 | preserve/bundle-74ce2b36-dd095a3fb |
| 74ce2b36/0006 vehicle/fix227-r11 | fed933c09 | fix(release): round 11 of CON-234 | 24 | preserve/bundle-74ce2b36-fed933c09 |
| 74ce2b36/0277 r6 | c7b8f6995 | test(hooks): git identity guard round 6 | 11 | preserve/bundle-74ce2b36-c7b8f6995 |
| 74ce2b36/0277 r5 | e7bf4d413 | git identity guard round 5 | 8 | preserve/bundle-74ce2b36-e7bf4d413 |
| 74ce2b36/0055 vehicle/git-identity-guard | 9a9e77a07 | feat(hooks): git identity guard | 1 | preserve/bundle-74ce2b36-9a9e77a07 |
| 74ce2b36/0041 vehicle/guard-pe-g1-r3 | 225bd2568 | fix(guard): PE-1/PE-5 alternative states + G1 | 5 | preserve/bundle-74ce2b36-225bd2568 |
| 74ce2b36/0278 review | 241b5d2fc | test(guard): timed bypass checks (guard round 3) | 4 (ancestor of 225bd2568) | preserve/bundle-74ce2b36-241b5d2fc |
| 74ce2b36/0041 vehicle/guard-pe-g1 | 37269925d | WIP pe-g1 (pre-rebase snapshot) | 3 | preserve/bundle-74ce2b36-37269925d |
| 74ce2b36/0039 vehicle/guard-case-alt | 3466086e6 | fix(guard): case-pattern alternation is not a pipe | 1 (ancestor of 37269925d) | preserve/bundle-74ce2b36-3466086e6 |

`git cherry github/main` marks every commit of every pushed head `+` (no patch-equivalent on main) except 5 of 4adcc6b04's 27, which are patch-equivalent; none were declared superseded.

## Superseded with evidence
- 3d238ae2bare/b0252 refs/pull/48/merge (de1422878) and pull/49/merge (f6520e563): GitHub-generated PR merge-preview commits; both parents are on github (main + task branches). Not pushed.

## Not constitution (not pushed, not analysed further)
- 3678 unreachable heads in sets 3d238ae2 (project "vasic", incl. 818 bare mirrors), ea8542ec, s_227234861411 and the rest of 74ce2b36 share no history with github constitution (other repos / submodules). Pushing them to this public repo would be wrong; they stay only in the local bundles. Heads are listed in heads.tsv / unr2.txt in this directory.

## Blocked
- 485 bundles lack prerequisite commits (345 distinct) that exist in no reachable local repo (74ce2b36: 0037 manifest-sonarqube-r2, 0279 review_engine r3, 0326/0373/0400 rev_sync probes; ea8542ec 24; s_227234861411 260; 3d238ae2 196). List: pending.txt. Not reconstructable from the bundles alone.
- 74ce2b36/0011.fullrepo.tar.gz (3 commits of fix227_r9, broken alternates) was not opened in this task.
