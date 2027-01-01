# Memory snapshot: project_operator_decisions_2026_12_18

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: project-operator-decisions-2026-12-18
description: "Operator answers 2026-12-18 - commit guard, fixtures move, pi settings cleanup, mask token, README gate overlap, g3 decisions, minor-finding policy"
metadata:
  node_type: memory
  type: project
  originSessionId: 96231663-6f2e-40d5-a405-208fc8e5bcb6
  modified: 2026-12-18T07:20:30.659Z
```

Operator answers (AskUserQuestion, 2026-12-18):
- Commit guard in project_toolkit: minimal rebuild.
- 8 test helpers move into `fixtures/` (do not raise the excluded ratchet).
- `~/.pi/agent/settings.json`: back up then remove the two leftover `cm_tsa` entries (done).
- Mask token stays `USER`.
- g1/g6 README gate overlap: keep fast `CM-DOC-REACHABILITY` in the default sweep, move slow `CM-README-DOC-ENTRYPOINT-COMPLETE` out (needs another running seam so the unreferenced census does not report it UNBOUND).
- g3 `sync_upstreams` oracle: review the engine change first, no oracle rows yet.
- g3 control-needle gates: point them at a real function in `scripts/lib/critical_blocker_gate.sh`.
- Minor findings: apply GO-with-follow-ups strictly (minor/nit outside data-safety, security, host-safety, proof-of-batch become tracked follow-ups and the item lands; important still blocks).

**Why:** speed up landing toward v74 production.
**How to apply:** after current round-3 reviews of g6 and g3, send those decisions to their fixers; treat minor findings as follow-ups.

## Later 2026-12-18 answers
- STEP 5e missing poppler: make poppler a setup dependency (hard error on pull), no partial-skip class.
- Remove tracked docs/workable_items.db.bak-con678 via PR, mask the hosting-account handle in tracker cell and docs/Issues.md, drop its local-paths gate pin.
- Shared CLAUDE.md fix stays for all 5 aliases; no duplicate @~/.claude/CLAUDE.md import.
- LIVE harness class stays fixture; the ~/.pi changes were the intended mandatory extension install.

## Evening 2026-12-18
- Allocator R5-1: treat prunable-with-absent-path as BLIND (option a), fresh 5-round budget.
- Needle gates A5: retarget to cbg_validate_waiver with class-matched needle, fix fixture, add golden-TRUE and carrier cases.
- Symlink-gate meta test RED (A3/A4 on post_update_hook.sh, pre-existing) and 37 main files without manifest rows: separate fix items in their own reviewed PRs BEFORE g3 and the manifest gate land.
- Round-5 NO-GO: keep automatic structural replacement with fresh budget (no more asking).

- 2026-12-18 late: allocator after round-1 NO-GO: fail closed on any doubt (any ambiguity -> BLIND with advice, never hand out an id unless every source is clearly readable).

- 2026-12-18 late: all full LIVE testing against a project that incorporates the Constitution uses the existing LLM Catalog project (/mnt/DATA7TB/projects/llm_catalog) on this host. External macOS host mistborn.local may also be used for testing. Credentials were given in chat; NOT stored (variable names only, §11.4.10/§11.4.303); operator to provide them via env/key file when a run needs them.

- 2026-12-18 late: full LIVE exhaustive testing also covers a second consumer, Helix Terminator at /mnt/DATA7TB/projects/helix_terminator (cloned recursively): after release, do a full install and update of the Constitution submodule on BOTH LLM Catalog and Helix Terminator, with exhaustive live, deterministic validation and verification (no bluff). Part of Phase 7.

- 2026-12-18 late: live-testing consumers are FOUR: this parent project plus Naked But (path UNKNOWN, asked operator), LLM Catalog (/mnt/DATA7TB/projects/llm_catalog), Helix Terminator (/mnt/DATA7TB/projects/helix_terminator). Plan all live-test work in advance; every project fully wired and live-tested for the production release.

- 2026-12-18 late: Naked But path = /mnt/DATA1TB/projects/naked_but. Firebase release scope = LLM Catalog + Helix Terminator + Naked But (debug+production variants, configs/secrets in PRIVATE submodule, invites to the 5 operator-listed emails), after the v74 tag. No-bwrap hosts: SKIP topology_unsupported (exit 77), never PASS.

## Answers 2026-12-18 evening (blockers question)
- LLM Catalog repo = /mnt/DATA1TB/projects/llm_catalog (data dir /mnt/DATA7TB/llm_catalog, confirm read-only).
- Live legs with real providers/network: allowed tonight with minimal calls and a bounded budget set in the plan (real claude/kimi/pi/opencode only inside that approved window; credentials by variable name).
- pdftotext: setup-only dependency; do not register exported-doc gate in the sweep before v74; file follow-up.
- Manifest class laundering (12 fixture-with-override files): if reviewer calls it laundering, class them 'excluded' and raise ratchet ceiling by 12 with recorded decision.

## 2026-12-18 20:29 (mid-turn order)
- LLM Catalog AND Helix Terminator MUST both be finished fully and released to production with the Constitution as the core of everything.
- Constitution fixing/polishing is continuous until no issues, gaps or shortcomings remain; do exhaustive planning and web-research rounds with code and other analysis; do not stop.

## 2026-12-18 20:45 answers
- CON-641: redefine as HLBA-2 control (rootless podman build on separate account, key-signed provenance, independent second-account rebuild + digest compare); release wording "local build, provenance signed, independently rebuilt: match yes/no", never "SLSA L2". Needs a Constitution amendment via PR.
- Manifest rows: wait for the id allocator to land, then real ids; operator runs the acceptance command (or explicitly authorises).
- Consumers (LLM Catalog, Helix Terminator): PR mode; operator authorised CREATING any missing repos to push to; must decide PRIVATE vs PUBLIC per repo (sensitive data/config/keys submodules = PRIVATE per 11.4.303; read visibility back from the platform before and after any push). Third-party forks only via the milosvasic GitHub account under vasic-digital.

## 2026-12-18 ~21:05 answers (AskUserQuestion)
- Canonical constitution repo for repointing LLM Catalog's submodule: HelixDevelopment/constitution.
- Firebase debug/production configs, FCM service account, signing material: two new PRIVATE repos per consumer under vasic-digital (e.g. <project>-firebase-debug / -production), nested as submodules; read visibility back before and after every push.
- Codeberg: remove everywhere (llm_catalog origin push URL and upstreams/codeberg.sh) via PR.
