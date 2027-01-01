# REQ-TERMIUS-PARITY — "Helix Termius" vs Termius (research + parity plan)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Date: 2026-12-31. Status: DRAFT, documentation only (no code, no builds). Placeholder ids only (never CON ids).

## 1. Requirement (verbatim, typos kept)
BACKGROUND :: CRITICAL, 2026-12-31 20:23 CET: "The Helix Termius MUST BE fully delivered to production ready and UX quality state better than the Termius project (seek for it on the web) !!!!"

## 2. Interpretation — UNCONFIRMED
"Helix Termius" = the Helix Terminator SSH platform (repo /mnt/DATA7TB/projects/helix_terminator, plan in this directory). "Termius" = the commercial Termius SSH client (termius.com). Not confirmed by the operator (see D1).

## 3. Termius facts (access date 2026-12-31 for every URL)
| # | Claim | Source | Verdict |
|---|-------|--------|---------|
| 1 | Plans: Starter free (local vault, SSH, SFTP, AI autocomplete, port forwarding); Pro $10/mo (cloud vault, sync mobile+desktop, session logs, snippet automation); Team $20/seat/mo (shared team vault, realtime collaboration, shared session logs); Business $30/seat/mo (multiple team vaults, granular access, SAML SSO add-on); Enterprise custom (SAML SSO, SOC 2 Type II report, priority support) | https://termius.com/pricing | CONFIRMED (page read) |
| 2 | Platforms: Mac, Windows, Linux, iPhone, iPad, Android | https://termius.com/ , pricing page | CONFIRMED |
| 3 | Headline features: IDE-style autocomplete, one-click connections, workspace restore, encrypted vault sync, terminal multiplayer (one types at a time), session logs, keychain + key generator, FIDO2 + biometric auth, direct connections without cloud relay | https://termius.com/ | CONFIRMED |
| 4 | Security: client-side key derived from password, E2E encrypted vault and sync, TLS 1.2 in transit, encrypted at rest, SOC 2 (report on request), not a proxy, offline-first. Page does not say "zero-knowledge", client key storage, or biometrics | https://termius.com/security | CONFIRMED as stated; gaps STILL-UNCONFIRMED |
| 5 | Changelog: 10.4.1 (2026-11-09) fixes CVE-2024-57061; 10.1.0 (2026-09-21) Proxy, Agent Forwarding, Host chains, Serial now free; 10.0.6 Electron 43 (not backward compatible, older install resets local storage); MultiKey sunset 2026-10-15 | https://docs.termius.com/changelog | CONFIRMED |
| 6 | AI: Autocomplete Helium text-to-command (9.9.0, 2024-12); AI snippet generation free (8.10.4); Helium suggests snippets/paths (2025) | same | CONFIRMED |
| 7 | SFTP free since 7.44.0; repeated SFTP fixes 2026 (connection issues, unresponsive tab, symlinks) | same | CONFIRMED |
| 8 | Team vault 8.0.0 (2023); vault filter, permissions (9.x); History sync, cloud sync (AWS/DO/Azure) | same | CONFIRMED |
| 9 | Snippets on multiple hosts free (9.25.0, 2025-07); SSH certificates free (9.34.8, 2025-12); SSH.id device-bound biometric keys (9.34.3), FIDO2 (9.38.1) | same | CONFIRMED |
| 10 | CLI, Mosh, SFTP-vs-tier details not on fetched pages | — | STILL-UNCONFIRMED |

## 4. Documented complaints (opportunity list)
Source: aggregated search (G2, Capterra, App Store, Trustpilot, complaintsboard, justuseapp; via web search 2026-12-31; individual anecdotes, small samples, not confirmed by Termius; page bodies not individually fetched = STILL-UNCONFIRMED per review): https://www.g2.com/products/termius , https://www.capterra.com/p/234457/Termius/reviews , https://ca.trustpilot.com/review/termius.com , https://justuseapp.com/en/app/549039908/termius-terminal-ssh-client/reviews
- C1 price / features gated behind subscription (most common).
- C2 sync data loss reports (hosts + keychain lost); subscription expiry affecting saved connections.
- C3 SFTP slow, missing shortcuts.
- C4 login problems, steep learning curve, slow support.
- C5 (from changelog) update that resets local storage when downgrading (10.0.6); repeated SFTP/sync stability fixes.
Opportunities: free core never gated or lost on expiry; non-destructive sync with versioned history and restore; fast SFTP with keyboard parity; guided onboarding; first-class support SLA.

## 5. Feature-parity matrix (Helix Terminator status from plan files: PLAN.md, GAPS.md; deeper status UNKNOWN until T-001 re-measure)
| Termius feature | Helix Terminator plan status |
|---|---|
| Hosts/groups, one-click connect | PLAN T-020..T-025 (host connect, terminal WS): planned, unverified |
| Encrypted vault + client-side key | vault items/share planned; E2E design UNKNOWN |
| Cloud sync desktop+mobile | UNKNOWN |
| Team vault, granular access | vault share planned; granular ACL UNKNOWN; cross-tenant authz bug open (PLAN T-010) |
| SFTP | UNKNOWN |
| Snippets (multi-host) | UNKNOWN |
| Port forwarding | UNKNOWN |
| SSH certificates / pki-service | planned (RESEARCH_SSH_PLATFORM §1.8) |
| Host chains/jump, proxy, agent forwarding (off by default) | proxy planned (ssh-proxy); chains UNKNOWN |
| Serial, Mosh | UNKNOWN |
| FIDO2/biometric, SSH.id-like device keys | UNKNOWN |
| Terminal multiplayer / session share | session share planned (T-020..) |
| Session logs / audit | UNKNOWN |
| AI autocomplete / text-to-command | UNKNOWN (no plan line) |
| SAML SSO / SOC 2 | compliance scope open (OPEN-QUESTIONS 8) |
| Platforms mac/win/linux/iOS/Android | Flutter clients (Android/iOS/desktop/web) planned |

## 6. "Better UX" — measurable criteria (proposal; no subjective claims)
Method: same journeys executed on Termius (latest release, free + paid tier as licensed by operator) and Helix on identical devices; HelixQA Vision recordings (§11.4.278, validated llmctl vision per §11.4.277), ≥3 deterministic runs (§11.4.50), machine verdicts and sha256 evidence; Helix wins only if no-worse on every metric and strictly better on a declared majority.
Journeys: J1 first launch to first successful SSH session; J2 add host+key and connect; J3 import from OpenSSH config; J4 SFTP upload/download of a 1 GiB file and a 1000-small-file directory; J5 create and run snippet on 5 hosts; J6 port-forward create/start/verify; J7 sync: edit on device A visible on device B; J8 sync conflict and restore from history (no data loss); J9 share vault with teammate; J10 recover after subscription/licence lapse (data still accessible).
Metrics: M1 steps (taps/keystrokes) and time per journey (vision-measured); M2 time-to-first-byte of terminal and keystroke echo latency p50/p95 on defined RTTs; M3 SFTP throughput and UI responsiveness (frame time during transfer); M4 sync convergence time and zero data loss in chaos tests (kill/partition mid-sync); M5 accessibility: WCAG AA automated + screen-reader journey pass (TalkBack/VoiceOver), contrast ratios measured; M6 error recovery: every failure state has actionable message (catalogue coverage 100% via §11.4.219); M7 cold-start time and memory; M8 crash-free sessions; M9 localisation/keyboard shortcut coverage vs Termius list; M10 light/dark parity with visual regression.
Honest boundary: measured on a declared device/network matrix only; Termius behaviour measured on the version available at test time; licensing for testing Termius is operator-owned.

## 7. Proposed placeholder items (not minted)
- CON-PENDING-T-TERMIUS-1 confirm interpretation, scope, platforms.
- -2 Termius baseline capture (journeys J1-J10 recorded, versioned).
- -3 parity gap analysis from T-001 baseline into this matrix (replace UNKNOWN).
- -4 vault E2E + versioned sync with restore design (answers C2).
- -5 SFTP engine performance work (C3) with M3 gate.
- -6 snippets/multi-host exec, port forwarding, host chains, certificates parity.
- -7 AI command assist (optional, privacy stance first).
- -8 onboarding/OpenSSH import UX (J1, J3).
- -9 accessibility + visual regression suite (M5, M10).
- -10 UX comparison harness with HelixQA Vision and release gate (§11.4.298/.293).
- -11 licensing/pricing stance doc (never gate core data access on payment).

## 8. Open operator decisions
D1 Confirm "Helix Termius" = Helix Terminator and "Termius" = termius.com client.
D2 Target platforms (mobile, desktop, web) and priority order.
D3 Parity scope: full Termius list vs journeys J1-J10 first.
D4 Pricing/licensing stance (free core, paid team/cloud?) and whether Termius licences may be bought for comparison testing.
D5 Is Termius's free-tier/paid-tier split the comparison target, or paid Pro only?
D6 AI features in scope (privacy implications).
D7 Define "better": accept metrics M1-M10 and the no-worse/majority-better rule.
