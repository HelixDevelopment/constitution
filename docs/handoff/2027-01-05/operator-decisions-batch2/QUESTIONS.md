# Operator decisions, batch 2 (deduplicated, from the plan files, 2026-12-31)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Source: llm-catalog-plan/{RESEARCH2,REQ-RESCAN,RESEARCH3-SMB-IDENTITY}.md, helix-terminator-plan/{RESEARCH2,REQ-TERMIUS-PARITY,RESEARCH3-SSH-LANDSCAPE}.md (REQ-QA-MEDIA.md does not exist), constitution-polish/RESEARCH2.md, reviews/operator_checklist.md.
Documentation only. No secrets. "Default" = recommended. **None of these blocks the V74 tag** unless marked.
Priority: P1 = blocks the next phase of that product; P2 = shapes design; P3 = can wait.

## Conflicts between agents' recommendations (decide first)
- **X1 SLSA L2.** LLM Catalog agent offers "designate `boba` as L2 builder OR declare L1 honestly". Constitution §11.4.246 sets L2 as the fleet MINIMUM, and the polish agent (CP-6) reads "hosted platform" differently. L1 would breach the minimum. Resolved by LC-7 / CP-6 together (one answer).
- **X2 TMDB.** LC research says a commercial licence is needed and asks if it must cover LLM use; TMDB's terms (per research) restrict AI use, while the product is named "LLM Catalog". Possible naming/positioning clash. Resolved by LC-1 (UNCONFIRMED until the terms are re-read with counsel).
- **X3 Platforms.** HT-2 (Termius parity) and HT-8 (SSH landscape) both ask target platforms; answer once.
- **X4 Licence/pricing.** HT-4 and HT-9 overlap; answer once.
- **X5 "10x faster" vs "stop after V74 tag"** (checklist E): see CP-10.

## LLM Catalog
- **LC-1 (P1) TMDB commercial licence.** Open it before any public/paid release?
  A) Yes, ask sales now, ask them to cover LLM/AI use (default: licence gates release, work continues privately). B) Personal use only, never release. C) Drop TMDB, other providers only.
  Blocks: any public release. Not V74.
- **LC-2 (P1) Providers in the commercial build.** A) TMDB only (default, simplest legally). B) TMDB + Simkl. C) + Fanart.tv/Trakt (terms unread; owner contact needed). OMDb dropped unless written permission.
- **LC-3 (P2) Cache policy.** A) Accept the 6-month TMDB cache cap and purge-on-termination (default). B) Store nothing from TMDB.
- **LC-4 (P1) Release class.** A) Personal/private first (default). B) Commercial/public. (LC-Q2)
- **LC-5 (P1) UI.** A) Web (default). B) Flutter. C) Web then Flutter. D) API/CLI only.
- **LC-6 (P2) Firebase scope.** A) Telemetry only (Remote Config + opt-in Crashlytics) (default). B) Plus Auth (US-only processing). C) None.
- **LC-7 (P2) SLSA for LC.** A) `boba` as L2 builder (default, matches the L2 minimum). B) Declare L1 with a tracked upgrade item (needs a constitution waiver). See X1.
- **LC-8 (P3) cosign.** A) Key-based, key encrypted in the private submodule (default). B) Keyless (needs network/OIDC).
- **LC-9 (P2) Telemetry default.** A) Opt-in (default, GDPR). B) Opt-out.
- **LC-10 (P3) Counsel review** of EU data law and metadata copyright. A) Yes before public release (default). B) Skip.
- **LC-11 (P1) Rotation of TMDB credentials found in git history.** A) You rotate now at the provider (default, security-urgent). B) Agent prepares steps, you execute.
- **LC-12 (P2) Is LLM Catalog the movie catalog** (/mnt/DATA1TB/projects/llm_catalog) or a model registry? Default: movie catalog.
- **LC-13 (P2) Repos/visibility.** Create missing repos and the private config submodule? Default: yes, private.
- **LC-14 (P1) Phase 2 start.** A) Start on v74-pre-2 now (default). B) Wait for the V74 tag.
- **Rescan / move detection**
- **LC-15 (P1) Throwaway real SMB share** the test controls (create/move/delete, never on real hosts), one per backend (ext4, btrfs, ZFS, NTFS). A) Approve; you supply host + variable names (default). B) No: move/missing cannot be tested live (rescan item stays PROVISIONAL, honest SKIP).
- **LC-16 (P2) SMB client.** A) go-smb2 (hirochachacha), verified per host (default). B) Other.
- **LC-17 (P2) Identity strategy.** A) Layered: file id, then sampled hash, then full hash on demand (default). B) Full hash at ingest for everything (slow, bandwidth-heavy). C) Path+size+mtime only (weak).
- **LC-18 (P2) Auto-update links on `moved`?** A) Auto for same-host moves, confirm for cross-host (default). B) Always confirm. C) Always auto.
- **LC-19 (P3) Extra state `moved-ambiguous`.** A) Yes (default). B) Candidates list only.
- **LC-20 (P2) Missing grace.** A) 3 consecutive failed checks, then flag for review after 14 days (default). B) 1 check. C) You pick numbers.
- **LC-21 (P3) Scan scope.** A) All items every scan (default). B) Throttled with a max age per item.
- **LC-22 (P3) Changed VolumeId with stable FileIds** → A) treat ids untrusted, hash match only (default). B) trust ids.
- **LC-23 (P3) `changed` state** (content differs at same path). A) New state (default). B) Reported separately.
- **LC-24 (P3) Change notify.** A) Defer entirely (default). B) Later as a hint.
- **LC-25 (P3) Scan bandwidth cap and off-peak window.** Default: 20 MB/s cap, night window; you confirm.
- **LC-26 (P3) History/report retention and alert channel for newly missing items.** Default: 12 months, in-app + email.

## Helix Terminator
- **HT-1 (P1) Confirm** "Helix Termius" = Helix Terminator and "Termius" = termius.com client. Default: yes.
- **HT-2 (P1) Target platforms and order.** A) Desktop (Linux/macOS/Windows) then mobile then web (default). B) Mobile first. C) All at once.
- **HT-3 (P1) Parity scope.** A) Journeys J1-J10 first, full list later (default). B) Full Termius list.
- **HT-4 (P2) Licence/pricing.** A) OSS core + paid sync/teams (default). B) Free. C) Perpetual paid. Also: may Termius licences be bought for comparison tests? Default: yes, one Pro seat.
- **HT-5 (P2) Comparison target.** A) Paid Pro (default, hardest bar). B) Free tier.
- **HT-6 (P2) AI features** in scope? A) Not in v1 (default, privacy). B) Opt-in local-only. C) Cloud AI opt-in.
- **HT-7 (P2) "Better" definition.** Accept metrics M1-M10 and the no-worse/majority-better rule? Default: accept.
- **HT-8 (P2) Scope.** A) Offline-first client only (default). B) Plus server/control plane (teams, RBAC, recording); needs a Teleport/Boundary deep dive (HT-14).
- **HT-9 (P3) Mosh/ET.** A) Mosh in v1 (default). B) Later.
- **HT-10 (P3) SSH certificates/CA and hardware keys in v1.** A) Hardware keys yes, CA later (default). B) Both. C) Neither.
- **HT-11 (P2) Sync.** A) E2E-encrypted cloud + BYO git option (default). B) Self-hosted only. C) None in v1.
- **HT-12 (P3) Plugin system in v1.** A) Monolithic (default). B) Plugins.
- **HT-13 (P3) Session recording/audit.** A) Local log (default). B) Tamper-evident exportable.
- **HT-14 (P3) Accept thresholds C1-C14** or give stricter. Default: accept. Approve a control-plane deep dive? Default: only if HT-8 = B.

## Constitution polish
- **CP-1 (P3) OWASP names from secondary sources OK?** A) Yes, marked UNCONFIRMED (default). B) Re-source from primary.
- **CP-2 (P3) Gap rows as tracked items?** A) Yes (default). B) Notes only.
- **CP-3 (P2) Sandbox approach.** A) Landlock-first (default, no root). B) bwrap-first.
- **CP-4 (P2) May the experiment alter host AppArmor/sysctl?** A) No, container/test host only (default). B) Yes, with backup.
- **CP-5 (P3) Sandbox scope.** A) Agent scripts only (default). B) All tool runs.
- **CP-6 (P2) SLSA "hosted platform" reading** for §11.4.246. A) Our own `boba` build host counts as hosted/tamper-resistant (default). B) Requires third-party hosted builder. Same answer as LC-7.
- **CP-7 (P3) SBOM format.** A) CycloneDX (default). B) SPDX.
- **CP-8 (P2) Signing approach for V74.** A) Key-based signing, key in private submodule (default). B) Keyless. C) Unsigned with honest label.
- **CP-9 (P3) Gate-name counting rules** (D9/D10). Default: count distinct names with an implementation or registered deferral.
- **CP-10 (P1) "10x faster" (2026-12-28) vs "stop after V74 tag".** A) Stop at the tag (default, current stop-after-V74 memory). B) Continue the speed waves past the tag; PRs #181-#189 stay held until then.

## Carried over from the V74 checklist (already open, listed so nothing is lost)
Jev: alias login or MAIN_LLM_ALIAS; real path of the live checkout for fast-forward; platform tokens by variable name; CON-574 rotation; CON-645 hook; cut authorisation; 36 unguarded done-claims handling; footprint.py pin; script-docs baseline; TMPDIR on NVMe. None added here.
