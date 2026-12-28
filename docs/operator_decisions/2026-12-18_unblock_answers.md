# Relayed operator decisions, 2026-12-18: guards, live-test consumers, Firebase, Codeberg

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active; **relayed, not verbatim**; written retroactively from the sources below |

## Table of contents

- [Morning and afternoon answers](#morning-and-afternoon-answers)
- [Live-testing consumers and release scope (late 2026-12-18)](#live-testing-consumers-and-release-scope-late-2026-12-18)
- [Evening orders (20:29 to 21:05)](#evening-orders-2029-to-2105)

**Sources:** the conductor's auto-memory decision notes of that day (outside the repository). Every entry is a decision the operator gave interactively and the conductor relayed; the operator's own
wording is not in this repository except where an entry says **verbatim**. Anything not provable from those sources is marked
`UNCONFIRMED:`. No credential, host login or account name is recorded here (§11.4.10, §11.4.303). This record was backfilled
on 2026-12-27 under Roadmap-Item `CON-PENDING-AUDIT-DOCS` because the decisions had lived only in auto-memory
(audit gap W3-03, §11.4.215, §11.4.66). Binding force is the operator's original answer, not this file.

## Morning and afternoon answers

- Commit guard in the project toolkit: minimal rebuild. Eight test helpers move into `fixtures/` (the excluded ratchet is not raised).
- The two leftover `cm_tsa` entries in the operator Pi settings were backed up and removed. The mask token stays `USER`.
- g1/g6 README gate overlap: keep fast `CM-DOC-REACHABILITY` in the default sweep, move slow `CM-README-DOC-ENTRYPOINT-COMPLETE` out.
- g3 `sync_upstreams` oracle: review the engine change first, no oracle rows yet. g3 control-needle gates point at a real function in `scripts/lib/critical_blocker_gate.sh`.
- Minor findings: apply GO-with-follow-ups strictly (minor and nit findings off data-safety, security, host-safety and proof-of-batch surfaces become tracked follow-ups and the item lands; important still blocks).
- Missing poppler is a setup dependency (hard error on pull, no partial-skip class). The shared user-scope `CLAUDE.md` fix stays for all five aliases with no duplicate import. The LIVE harness class stays fixture.
- Evening: allocator treats prunable-with-absent-path as BLIND with a fresh 5-round budget; needle gates retarget to `cbg_validate_waiver`; symlink-gate meta test and 37 manifest-less files are separate PRs BEFORE g3 and the manifest gate; round-5 NO-GO keeps automatic structural replacement (REVERSED 2026-12-24); allocator fails closed on any doubt.

## Live-testing consumers and release scope (late 2026-12-18)

- All full LIVE testing against a project that incorporates the Constitution uses the existing LLM Catalog project (`/mnt/DATA1TB/projects/llm_catalog`; data directory `/mnt/DATA7TB/llm_catalog`, read-only). An external macOS host may also be used. Credentials were typed in chat and are NOT recorded; the operator provides them through an environment variable or key file when a run needs them.
- A second consumer, Helix Terminator (`/mnt/DATA7TB/projects/helix_terminator`), also gets a full install and update of the Constitution submodule and exhaustive live deterministic validation after the release (part of Phase 7).
- Live-test consumers are FOUR: this repository, Naked But (`/mnt/DATA1TB/projects/naked_but`), LLM Catalog and Helix Terminator. All live work is planned in advance. Audit: no plan exists for Helix Terminator or Naked But (W3-08, W3-10).
- Firebase release scope (LLM Catalog, Helix Terminator, Naked But): debug and production variants, configuration and signing material in two new PRIVATE repositories per consumer nested as submodules, invitations to the five operator-listed accounts, after the V74 tag; read visibility back before and after every push. Audit: no tracked item (W3-11).
- Hosts without bubblewrap: SKIP `topology_unsupported` (exit 77), never PASS.
- Real-provider live legs allowed that night with minimal calls and a bounded budget, real `claude`, Kimi, Pi and OpenCode only inside the approved window.
- `pdftotext` is a setup-only dependency; the exported-document gate is not registered in the sweep before V74 (follow-up filed).
- Manifest class laundering (12 fixture-with-override files): if a reviewer calls it laundering, class them `excluded` and raise the ratchet ceiling by 12 with a recorded decision.

## Evening orders (20:29 to 21:05)

- LLM Catalog AND Helix Terminator must both be finished and released to production with the Constitution as the core of everything. Constitution fixing and polishing is continuous until no issues, gaps or shortcomings remain; exhaustive planning and web-research rounds; do not stop.
- CON-641 redefined as an HLBA-2 control (rootless podman build on a separate account, key-signed provenance, independent second-account rebuild and digest compare); release wording "local build, provenance signed, independently rebuilt: match yes/no", never "SLSA L2". Needs a Constitution amendment via PR. Superseded 2026-12-20.
- Manifest rows wait for the id allocator, then real ids; the operator runs the acceptance command.
- Consumers use PR mode; the operator authorised CREATING missing repositories; PRIVATE versus PUBLIC decided per repository (sensitive data, configuration and key submodules are PRIVATE per §11.4.303).
- Canonical Constitution repository for repointing LLM Catalog's submodule: the organisation's `constitution` repository. Firebase configurations: two new PRIVATE repositories per consumer under the operator's organisation. Codeberg removed everywhere (consumer push URL and `upstreams/codeberg.sh`) via PR.
