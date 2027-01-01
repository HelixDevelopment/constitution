# STATE — Helix Terminator (read-only inventory, 2026-12-31)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Identification: CONFIRMED-by-memory (operator note 2026-12-18 names "Helix Terminator at /mnt/DATA7TB/projects/helix_terminator"; repo origin git@github.com:HelixDevelopment/terminator.git). NOT a terminal emulator: an SSH/infrastructure-access SaaS (Termius-class): 25 Go microservices (gateway, auth, terminal, ssh-proxy, sftp, vault, pki, billing, ai, recording, collaboration, ...), Flutter client, Helm/K8s/Terraform infra, open-design submodule. Other candidates seen: ~/Projects/tmx (vasic-digital tmux fork; unrelated), "Thready" (constitution design proving project; not found as repo).
Repo facts (read-only commands on the real checkout; nothing written there):
- Branch main, HEAD 19fe5a7 (2026-11-13); 210 commits; 78 remote branches (many feat/fix/stream/*, dependabot, pr-6) — §11.4.288 violation candidates (unique commits unknown: UNCONFIRMED).
- Working tree dirty: submodules/open-design modified; CONTINUATION (rev 20, 2026-07-26) says open-design has an unpushed commit b3fffafb3 to third-party nexu-io (permission denied) — operator decision pending (§11.4.305 fork route fits).
- Constitution pin 25cd3fd (2026-07-25) vs canon main 41de729ff -> ~5 months stale (anchors up to 11.4.305 missing).
- Tags: helix_terminator-0.1.0 only. No release evidence. VERSION file absent.
- Trackers: docs/workable_items.db = 13 items, all Queued (HEL-001 JWT tokenType not enforced fleet-wide, High, etc.); CON-323/324 (Dependabot/Actions disable verification, placeholder trailer CON-PENDING-TERMINATOR-DEPENDABOT) tracked in constitution.
- Tests: 267 *_test.go, 1161 test funcs (COVERAGE_LEDGER rev2, 2026-07-26); stress/chaos files per service; test/{helixqa,challenges,chaos,performance,devicematrix}. Coverage floor (§11.4.224 85%) measured: NONE.
- Spec: specs/helix-terminator-completion (59 open / 50 done tasks of ~109). Completion report 2026-07-25 lists gateway 501 routes, empty runbooks, placeholder protos, infra gaps.
- CI workflows renamed *.disabled-local-only (§11.4.156 ok). Dependabot disabled by commit.
- go build gateway-service: no error seen in captured output but result UNCONFIRMED (timeout/background, downloads only). No go.work present (completion report claims roster in go.work: contradiction).
- SECURITY_REVIEW/CODE_SCAFFOLD_REVIEW are dated 2026-07-05 (scaffold scores 52/42) — likely stale; re-measure.
