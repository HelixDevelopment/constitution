# GAPS (ranked) — vs constitution production release

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

P0 blockers
1 G01 HEL-001 fleet JWT tokenType=="access" not enforced (refresh usable as access) — security, RFC 8725 token confusion. Branches fix/hel001-jwt-tokentype exist; unmerged state UNCONFIRMED.
2 G02 §11.4.298 gate: no live run on connected target hardware/baseline for any product; product definition (which "builds": server images, Flutter apps per OS) undeclared -> BLOCKED-NO-BASELINE. Needs operator decision on first-baseline acceptance.
3 G03 Constitution pin 5 months stale; consumer lacks §11.4.288..305 wiring, PR-mode config (§11.4.297), release gate record.
4 G04 78 remote branches / unmerged work (§11.4.288, §11.4.302(E) verify_unmerged_have_prs.sh).
5 G05 Gateway 501 routes + unimplemented endpoints (users/me, vault items/share, host connect, terminal WS, session share) — tasks T011-T015+ open (59 open tasks).
6 G06 open-design submodule unpushed commit to third-party -> fork route §11.4.305; blocks clean state/§11.4.233(G) UNFETCHABLE pointer.
P1
[REDACTED: line removed by secret scan; see original in operator cache]
8 G08 Runbooks empty (cert rotation, IR, key rotation, failover, PITR) §11.4.257/.260.
9 G09 Supply chain §11.4.246: SLSA L2 provenance doc/evidence absent (docs/security/SLSA_LEVEL.md), reproducible builds, dep verdict register §11.4.270.
10 G10 Test breadth §11.4.27/.169/.224: coverage unmeasured; HelixQA UI QA §11.4.278 for Flutter (mobile/desktop/web) absent evidence; no real-device matrix runs; integration "Podman-backed" claims unverified live.
11 G11 Docs §11.4.257/.258/.259: user manuals/guides/FAQ per service, 4 diagram classes, README badge row; production-readiness tracker docs/PRODUCTION_READINESS.md absent (§11.4.260).
12 G12 Workable-items: only 13 items vs 59+ open tasks — requirement loss risk (§11.4.197/.210); id key per §11.4.54 extension; placeholder CON-PENDING-TERMINATOR-DEPENDABOT.
13 G13 Billing: Stripe TEST keys/real provider flows operator-blocked; secrets must live in PRIVATE submodule (§11.4.303) — private repo not yet declared/read back.
14 G14 UI/website §11.4.162/.190/.216-.223 design package: open-design design system exists; token codegen, light/dark, a11y, export wave unverified. Firebase release scope (debug+prod variants, invites to 5 operator-listed emails) pending post-v74.
15 G15 Observability + boot invariants + capability matrix (§11.4.254, §11.4.260(B)(2)) correlation id, crash-free gate.
16 G16 Idempotency/DB uniqueness for billing/webhooks (§11.4.253); fail-closed dangerous combos in ssh-proxy/container-bridge (§11.4.252); killpg guard §11.4.263 in process-handling code.
17 G17 Stale reviews/ledger: reconcile CODE_SCAFFOLD_REVIEW, SECURITY_REVIEW with current state (§11.4.261 zero-findings ledger absent).
