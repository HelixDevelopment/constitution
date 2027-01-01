# LLM Catalog — Research round 2 (commercial / legal / UI / Firebase / supply chain)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Accessed 2026-12-31. Web-research only; nothing run or built. No secrets. Not legal advice. Each fact cites a URL read that day; `UNCONFIRMED` = no primary source obtained (several sites returned 403 to the fetcher). PLAN.md defines only CON-PENDING-LC-01 (rotate TMDB creds); the other items below are **proposed** ids `LC-R2-n` for the operator to renumber.

## 1. Metadata providers — commercial terms

### TMDB
- Licence "does not permit any commercial use of TMDB, the TMDB APIs, or TMDB Content" (§2.A); commercial use needs a separate written agreement that may involve fees. Charging users for an app that integrates TMDB content is listed as commercial. https://www.themoviedb.org/api-terms-of-use (last updated 2023-10-20 per page).
- Commercial = "primary purpose is to create revenue for the benefit of the owner"; process: email [EMAIL], subject "Commercial API Use", include country; sales page themoviedb.org/api-for-business. https://developer.themoviedb.org/docs/faq. Pricing: no published sheet found (UNCONFIRMED; secondhand $149/month claim unverified).
- Attribution: approved TMDB logo, less prominent than own logo; notice "This product uses the TMDB API but is not endorsed or certified by TMDB"; place in About/Credits (FAQ above; terms §3).
- Caching: may not "Cache, for longer than 6 months" any TMDB info (§1.C); on termination purge all TMDB content incl. caches (§1.D). Terms page.
- AI/ML: terms prohibit use including for training an ML/AI-based application (§1.C) and list training/validating AI incl. LLMs/chatbots as commercial use (§2.A). Terms page. **The product is named "LLM Catalog": any LLM feature that ingests TMDB content needs explicit licence coverage.**
- Rate limits: legacy 40 req/10 s removed 2019-12-16; upper limits "roughly 40 requests per second", changeable; honour HTTP 429. https://developer.themoviedb.org/docs/rate-limiting
- Terms may change at any time (§10.H).

### OMDb
- §4.2.5 "You may not build a business utilizing the Contributions"; §10 site for personal use only, no commercial endeavours; derivative works and indexes need written permission (§4.2.6, §4.2.4). https://www.omdbapi.com/legal.htm
- Implication: **not usable in a commercial release without written permission** (the page is the site's legal text; whether API keys have a separate commercial plan: UNCONFIRMED).

### Fanart.tv
- Own terms page returned 403 (UNCONFIRMED). Secondary sources: personal key vs project key, project-key-only delay 7 days, personal 2 days, VIP real-time (third-party client README, secondary). https://medium.com/fanart-tv/what-are-fanart-tv-personal-api-keys-472f60222856 (title only seen). No primary statement on commercial use found → must ask fanart.tv.

### Trakt
- Official terms returned 403 (UNCONFIRMED). Found: some endpoints are VIP-only (HTTP 426), and a *draft* Fair Use Policy exists. https://forums.trakt.tv/t/draft-trakt-fair-use-policy-feedback-welcome/100842 . Commercial-use clause: UNCONFIRMED.

### Simkl
- Free for non-commercial and commercial < $150/month; ≥ $150/month needs commercial licence (contact via Discord); visible Simkl naming/link per item; trending section title must include "Simkl"; 10 GET/s and 1 POST/s per client_id and per user token; suspension "without warning, no appeal"; catalog use without Simkl login+sync requires contacting Simkl first; for raw metadata they point to TVDB/TMDB. https://api.simkl.org/api-rules

### Implications
- LC-R2-1 Licence matrix doc per provider (what/where/attribution/cache/AI) as a tracked, reviewed file.
- LC-R2-2 Attribution surfaces in UI About/Credits + CLI `--version`/`about`; gate: UI QA frame must show TMDB notice+logo.
- LC-R2-3 Cache TTL ≤ 6 months for TMDB-derived rows (store fetched_at, purge job, test with injected clock = unit only; live check on real DB). Release termination → purge procedure.
- LC-R2-4 Provider feature flags: OMDb/Fanart/Trakt disabled in commercial build until written terms exist (fail closed, not silent).
- LC-R2-5 LLM/AI feature isolation: no TMDB content to LLMs/embeddings unless licence says so.

## 2. GDPR / metadata licensing for a service touching users' libraries
- Primary text fetch failed (EUR-Lex returned empty) → article references below are UNCONFIRMED against a fetched primary copy; verify at https://eur-lex.europa.eu/eli/reg/2016/679/oj : Art. 5(1)(c) minimisation, 6 lawful basis, 13 information, 25 by-design, 28 processors, 44–46 transfers.
- Fact-based: file names/paths from SMB shares and watch history can identify people (judgement, not sourced). If the catalog stays local (user's own host), the vendor may not process personal data at all; any cloud telemetry (Firebase) makes the vendor a controller of that data. Firebase side confirmed in §4.
- Metadata licences: TMDB data is licensed by TMDB (above); the film metadata facts themselves have separate copyright/database-right questions: UNCONFIRMED, needs counsel.
- Items: LC-R2-6 data-flow map (what leaves the user's host: only provider API queries with titles/years? telemetry?), LC-R2-7 privacy notice + DPA/records, LC-R2-8 offline-first default, telemetry opt-in.

## 3. UI choice
- Flutter supported targets (3.50 doc): Windows 10/11, macOS, Debian/Ubuntu Linux, web (Chrome/Firefox/Safari/Edge), Android API 24+, iOS 15+. https://docs.flutter.dev/reference/supported-platforms
- Firebase for Flutter: iOS/macOS/Android/web; Windows "only for local development, not production"; Linux not mentioned; Crashlytics/Remote Config on macOS "Beta". https://firebase.google.com/docs/flutter/setup
- Crashlytics platforms: Apple, Android, Web, Flutter, Unity; desktop not mentioned; web lacks custom keys/logs/breadcrumbs. https://firebase.google.com/docs/crashlytics/customize-crash-reports
- Existing REST/OpenAPI (from plan) fits any client; OpenDesign (§11.4.162/.190) targets web/desktop/mobile/TUI. Light/dark tokens (§11.4.216) are CSS-variable based: **natural fit for a web UI**; Flutter needs a token-codegen bridge (§11.4.216 says to codegen, not hand-copy).
- Options: (A) responsive web UI served by the Go service (smallest, best for HelixQA vision: browser DOM/a11y oracle, desktop+mobile via browser, SEO not needed); (B) Flutter (Android/iOS/desktop/web, one code base, but Firebase desktop gaps, codegen needed); (C) web now, Flutter later. My recommendation: A first (UNCONFIRMED effort estimates; judgement).
- Items: LC-R2-9 UI decision + OpenDesign token source; LC-R2-10 HelixQA bank + screen catalogue (§11.4.278).

## 4. Firebase
- Roles: Google generally processor, customer controller; processing terms are Firebase Data Processing and Security Terms; transfers cite Data Privacy Framework certification (no SCC mention on page). https://firebase.google.com/support/privacy
- Auth: stores email/phone/password, user agent, IP (IP kept a few weeks); runs **only from US data centers**; deletion within 180 days. Crashlytics: installation UUID/Firebase installation ID, stack traces (90 days). Remote Config: installation IDs, 180 days. App Distribution: tester names/emails/UDIDs/Android IDs, 180 days. Same page.
- Crashlytics collects automatically by default; opt-in reporting available; user identifiers supported. Customize page above. Consent requirement for GDPR: not stated there → must set opt-in default.
- App Distribution: Android (APK/AAB) and iOS (IPA) only; desktop/Linux not mentioned → a Go-binary/desktop release cannot use it. https://firebase.google.com/docs/app-distribution
- Does the product need user auth at all? A local utility needs none; adding Firebase Auth creates US-only processing of EU users' emails. Decision for operator.
- The Firebase MCP server failed to connect in this session; nothing was read from a Firebase project.
- Items: LC-R2-11 Firebase scope minimal (Remote Config + Crashlytics opt-in; Auth only if accounts needed); LC-R2-12 consent UI; LC-R2-13 release gate per platform (§11.4.298) incl. App Distribution only for mobile builds.

## 5. SLSA L2 / SBOM / cosign without CI/CD
- **Key finding:** SLSA v1.0 Build L2 requires a *hosted* build platform that signs provenance; "not an individual's workstation". A local script run on a workstation can claim at most L1 (provenance exists, may be unsigned) or L0. https://slsa.dev/spec/v1.0/levels , https://slsa.dev/spec/v1.0/requirements
- The constitution's §11.4.246 sets L2 as the fleet minimum and notes the `boba` build host as satisfying ancillary properties; whether `boba` qualifies as a hosted, separately-controlled builder where the signing key is unreachable by the build steps is UNCONFIRMED → decision. No CI/CD is allowed (§11.4.156), so L2 requires a dedicated build host (not the developer workstation) that holds the provenance-signing key.
- cosign: `cosign sign-blob --key cosign.key --bundle bundle.sigstore.json FILE` (key-based, password prompt); keyless uses OIDC + transparency log. https://docs.sigstore.dev/cosign/signing/signing_with_blobs/ . Offline behaviour of key-based verify and keyless network needs: not on that page (UNCONFIRMED; an earlier search summary claimed offline key-based verify with the public key and a bundle, not primary-checked).
- Syft: outputs CycloneDX and SPDX, Apache-2.0; Go-binary cataloguing detail not on the page (UNCONFIRMED). https://github.com/anchore/syft
- Items: LC-R2-14 reproducible Go build flags + local script producing artifact, SBOM (syft), cosign bundle, SLSA-provenance JSON, sha256 list; LC-R2-15 honest SLSA level statement in docs/security/SLSA_LEVEL.md (L1 until dedicated builder proven).

## Decisions the operator must make
1. TMDB: open the commercial licence (email [EMAIL]) before any paid/public release? Until signed, no commercial release (terms §2.A). Does the licence need to cover LLM use?
2. Providers in the commercial build: TMDB only, or also Simkl (< $150/month free, otherwise licence), Fanart.tv, Trakt (terms unread)? OMDb to be dropped unless written permission?
3. Cache policy: accept the 6-month TMDB cache cap and purge-on-termination?
4. UI: web (A), Flutter (B) or web-then-Flutter (C)?
5. Firebase scope: telemetry-only (Remote Config + Crashlytics opt-in), or Auth too (US-only processing)? App Distribution only for mobile builds?
6. Telemetry default: opt-in (recommended for GDPR) or opt-out?
7. SLSA: designate `boba` (or another host) as the L2 builder, or declare L1 honestly for V1 with an upgrade item?
8. cosign: key-based (key held in the private submodule, encrypted) or keyless (needs network/OIDC identity)?
9. Counsel review: EU data-law and metadata-copyright questions marked UNCONFIRMED.
10. Contact owners for Fanart.tv and Trakt commercial terms (their terms pages blocked automated reading).
