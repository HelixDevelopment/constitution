# CATALOGUE-DRAFT — Helix Terminator closed screen-and-flow catalogue (§11.4.278(B))

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Date: 2026-12-31. Status: DRAFT, documentation only. Placeholder ids `CON-PENDING-T-CAT-*` (never CON ids). No secrets.
Sources: PLAN.md, REQ-TERMIUS-PARITY.md (J1-J10, M1-M10), REQ-QA-MEDIA.md, GAPS.md, STATE.md, OPEN-QUESTIONS.md. The repo was NOT scanned (host I/O-saturated), so no real screen/route inventory exists yet.

## 0. Honesty rules for this draft
- Every screen/flow marked **[PLAN]** is named in a plan file. Everything marked **[UNCONFIRMED]** is inferred by the author because the plan is silent; the real catalogue MUST be cross-checked against the build's route/view inventory (§11.4.278(B), gate `CM-UI-CATALOGUE-MATCHES-BUILD-INVENTORY`, deferred) before any entry is trusted. No product fact (labels, fields, copy) is invented: expected-content specs below are STUBS.
- Client list is UNCONFIRMED until OPEN-QUESTIONS #2 is answered. Platforms: Flutter Android, iOS, desktop (OS list UNKNOWN), web (plan). A server-side admin/CLI surface is UNKNOWN (REQ-QA-MEDIA open decision 5).
- Whether the Flutter client implements each flow is UNKNOWN until T-001 re-measure. Many backend routes are 501 today (GAPS G05); a 501-backed flow is catalogued with state `not_implemented` and must be honestly marked, never designed-as-real (§11.4.219).
- Un-drivable entries use only the closed non-PASS set: `topology_unsupported`, `operator_attended`, `structurally_impossible`, `waived`, `not_validated` (§11.4.278(G)).

## 1. Clients (media subjects; one client never stands for another)
| id | client | source | notes |
|---|---|---|---|
| CL-AND | Android (Flutter) | PLAN P4, STATE | real device from test/devicematrix/topology.yaml (content UNKNOWN) |
| CL-IOS | iOS (Flutter) | PLAN P4 | device/emulation availability UNKNOWN; simulator never stands in for a real-device claim |
| CL-DSK | desktop (Flutter) | PLAN P4 | OS set (mac/win/linux) UNCONFIRMED |
| CL-WEB | web (Flutter web, responsive §11.4.190) | PLAN P4 | browser x breakpoint matrix UNCONFIRMED |
| CL-ADM | admin/ops surface | UNCONFIRMED | only if a UI exists; else CLI/API, out of this catalogue |

## 2. Screens (S-*), IA nodes [UNCONFIRMED unless stated]
State set per screen (closed): `loading`, `empty`, `populated`, `error`, `not_implemented` (501), `offline`, `permission_denied`. Media class: **SS** = screenshot light+dark per state; **VID** = included in the flow's full-length video.
| id | screen | basis | clients | key component x state (stubs) |
|---|---|---|---|---|
| S01 | Splash / first launch / onboarding | J1 [PLAN], §6 guided onboarding | all | logo, step indicator x loading/populated |
| S02 | Sign-up / register | auth-service [PLAN, STATE] | all | form fields x empty/error/valid |
| S03 | Login (password) | [PLAN] auth | all | credentials form, submit button x idle/loading/error/locked |
| S04 | MFA challenge (TOTP/FIDO2/biometric) | FIDO2/biometric in parity matrix; MFA type UNKNOWN | all | code input, method switcher x idle/error/expired |
| S05 | Session expired / re-auth | refresh-token flow HEL-001 [PLAN] | all | dialog x shown |
| S06 | Home / host list (groups, search) | J1, J2 [PLAN] | all | list rows, group header, search x empty/populated/loading/error |
| S07 | Add/Edit host | J2 | all | form (address, port, user, auth method, key pick) x empty/validation-error/saved |
| S08 | OpenSSH config import | J3 | all | file picker, preview list, conflicts x empty/populated/error |
| S09 | Host detail / connection options | host connect T-022 [PLAN] | all | proxy/jump/agent-forwarding toggles (off by default, per parity row) x states [UNCONFIRMED] |
| S10 | Terminal session | terminal WS T-023 [PLAN] | all | terminal pane, tab bar, toolbar, extra-keys (mobile) x connecting/connected/disconnected/error/host-key-prompt |
| S11 | Host-key trust prompt | SSH semantics [UNCONFIRMED] | all | fingerprint display x first-seen/changed |
| S12 | Vault (list of items) | vault items [PLAN T-021] | all | item rows x empty/populated/locked/error |
| S13 | Vault item create/edit (key, password, note) | vault items | all | form, secret reveal toggle x masked/revealed |
| S14 | Key generator / keychain | parity row (keychain+generator) [UNCONFIRMED] | all | algorithm picker, result x idle/generated |
| S15 | Vault share dialog / team members | vault share [PLAN T-021] | all | member picker, permission selector x empty/populated/denied |
| S16 | SFTP browser (dual pane) | J4 [PLAN-implied; SFTP service exists STATE] | all (desktop richest) | file lists, transfer queue x empty/populated/transferring/error |
| S17 | Transfer progress / queue | J4 | all | progress rows x active/paused/failed/done |
| S18 | Port forwarding list + create | J6 | all | rule rows, local/remote/dynamic form x empty/populated/active/error |
| S19 | Snippets library + run on hosts | J5 | all | snippet list, multi-host picker, run output x idle/running/partial-fail |
| S20 | Sync status / history / restore | J7, J8 [PLAN-implied; sync UNKNOWN] | all | version list, conflict dialog, restore confirm x in-sync/conflict/offline/restored |
| S21 | Session share (live co-session) | session share T-025 [PLAN] | all | share link, participant list, typist indicator x idle/active/ended |
| S22 | Session recording list + playback | recording-service [STATE] | all | list, player, seek bar x empty/populated/playing/error |
| S23 | Audit log view | audit/logs [UNCONFIRMED; parity "session logs/audit" UNKNOWN] | all (admin role) | filterable table x empty/populated/filtered/denied |
| S24 | Team / org management (members, roles, invites) | team vault, RBAC [UNCONFIRMED] | web, desktop | member table, role dropdown, invite form x states |
| S25 | Admin console (tenants, policies, certs/pki) | pki-service, admin role [UNCONFIRMED] | web | tenant list, policy forms x states |
| S26 | Billing / plan / subscription | billing-service [PLAN, STATE]; Stripe test keys operator-blocked (G13) | web, desktop | plan cards, payment form (test mode) x populated/error/not_implemented |
| S27 | Settings (account, security, appearance light/dark, shortcuts, notifications) | §11.4.162 light/dark [PLAN], shortcuts M9 | all | toggles, theme switch x each |
| S28 | Profile / users/me | users/me T-020 [PLAN] | all | avatar, fields x loading/populated/501 |
| S29 | Licence/subscription lapse notice (data still accessible) | J10 | all | banner x lapsed (core data readable) |
| S30 | AI command assist | ai-service [STATE]; scope open (D6) | all | prompt box, suggestion x idle/loading/error; marked UNCONFIRMED/may be out of scope |
| S31 | Error / offline / maintenance pages | M6 error-recovery 100% [PLAN] | all | message + action x each error class |
| S32 | About / version / licences | [UNCONFIRMED] | all | version text read from build (fingerprint evidence) |

## 3. Flows (F-*)
J1-J10 are from REQ-TERMIUS-PARITY §6 [PLAN]; F-extra are implied by plan/STATE services [UNCONFIRMED where noted]. Each flow = one full-length VID per client plus SS per step.
| id | flow | screens | clients | edge cases (E-*, section 4) |
|---|---|---|---|---|
| J1 | first launch -> first successful SSH session | S01,S02/S03,S06,S07,S10 | all | E01,E02,E15 |
| J2 | add host + key, connect | S06,S07,S13/S14,S10,S11 | all | E03,E04,E05 |
| J3 | import OpenSSH config | S08,S06 | desktop,web (mobile UNCONFIRMED) | E06 |
| J4 | SFTP 1 GiB upload/download + 1000 small files | S16,S17 | all | E07,E08 |
| J5 | create snippet, run on 5 hosts | S19,S10 | all | E09 |
| J6 | port-forward create/start/verify | S18 | all | E10 |
| J7 | sync: edit on device A visible on B | S20 + two clients | cross-client pairs | E11 |
| J8 | sync conflict + restore from history | S20 | cross-client | E11,E12 |
| J9 | share vault with teammate | S12,S15,S24 | all | E13 |
| J10 | recover after subscription/licence lapse | S29,S12,S06 | all | E14 |
| F11 | login with MFA (enrol + challenge + recovery) | S03,S04,S27 | all | E16,E17 |
| F12 | logout / token refresh / expired session (HEL-001 behaviour: refresh token never usable as access) | S05,S03 | all | E18 |
| F13 | host CRUD: create, edit, move group, duplicate, delete (confirm) | S06,S07,S09 | all | E03,E19 |
| F14 | vault CRUD: create, reveal, edit, delete, lock/unlock | S12,S13 | all | E20 |
| F15 | SFTP ops: rename, delete, chmod, mkdir, drag-drop, resume | S16,S17 | desktop,web | E07,E21 |
| F16 | session share: invite, join, hand-over typing, end | S21,S10 | all | E22 |
| F17 | session recording: record -> list -> playback -> delete | S10,S22 | all | E23 |
| F18 | audit view: filter, export | S23 | web,desktop | E24 |
| F19 | admin: invite user, assign role, revoke, rotate cert | S24,S25 | web | E25,E13 |
| F20 | billing: pick plan, pay (test mode), cancel | S26 | web,desktop | E26 (Stripe operator-blocked G13 -> `operator_attended`/SKIP) |
| F21 | theme switch light/dark + shortcut discovery | S27 | all | E27 |
| F22 | account recovery / password change / delete account | S27,S28 | all | E16 [UNCONFIRMED] |
| F23 | AI assist command suggestion | S30,S10 | all | scope UNKNOWN; maybe waived |

## 4. Edge cases (E-*) — closed list, each is a test-bank row
E01 offline at first launch; E02 server unreachable / TLS error; E03 invalid host/port/duplicate alias; E04 wrong credentials / key passphrase wrong; E05 host unreachable / timeout / auth fail on target; E06 malformed OpenSSH config; E07 network drop mid-transfer, resume; E08 disk full / permission denied; E09 partial failure across 5 hosts; E10 port already in use; E11 partition/kill mid-sync (chaos, zero data loss, M4); E12 restore older version while newer exists; E13 sharing with non-existent/unauthorised user, cross-tenant attempt (open authz bug T-010) must be denied; E14 expired subscription: core data still readable; E15 slow RTT; E16 wrong/expired MFA code, lost device; E17 clock skew; E18 refresh token presented as access -> rejected (HEL-001); E19 delete host with active session; E20 vault locked/timeout; E21 symlinks, huge dirs; E22 shared session disconnect; E23 recording of long/idle session; E24 empty/very large audit result; E25 revoke user mid-session; E26 payment declined; E27 system theme change while running; E28 screen-reader navigation (TalkBack/VoiceOver, M5); E29 small/large screens, rotation, foldable, web breakpoints; E30 501-backed endpoint (honest not_implemented state); E31 unicode/RTL/emoji terminal content [UNCONFIRMED]; E32 background/kill/restore app (workspace restore).

## 5. Per-entry expected-content spec STUB (written BEFORE the run, §11.4.278(F))
Template (one JSON/YAML per entry; values filled by the product owner or derived from the build, never invented):
```
entry: <S##|F##|J##>-<client>-<state>-<theme>
spec_written_at: <UTC, must precede run start>
screen_identity: <title/route id from accessibility tree or DOM>   # oracle order: a11y tree/DOM > OCR > validated Vision
must_contain: [ <exact strings/regex read from i18n resources or a11y tree> ]
must_not_contain: [ placeholder text, "TODO", stack traces, any secret pattern ]
components: [ {role, name, state} ... ]
data_consistency: <backend value cross-check, e.g. host count == API count>
health: no clipping, no overlap, non-blank, contrast >= AA
verdict_cites: frame sha256 + vision record id + llmctl validation id
```
All `must_contain` values are UNKNOWN today. Gap: no i18n/resource inventory read. Item: CON-PENDING-T-CAT-3.

## 6. Media matrix (per REQ-QA-MEDIA R1/R2)
| entry kind | screenshots | video | notes |
|---|---|---|---|
| screen x state x theme x client | SS: light AND dark each (states list per screen) | no | web also x breakpoint matrix (UNCONFIRMED set) |
| flow J1-J10, F11-F23 | step screenshots from the same run | one full-length uncut, window-scoped VID per flow per client (§11.4.154/.159) | cross-client flows J7/J8: two synchronised VIDs |
| edge case E-* | SS of the error/edge state, both themes | VID only for E11, E07, E22, E32 (time-dependent) | chaos entries carry fault-injection log |
| `not_implemented` (501) | SS proving the honest state | no | counts as covered only as that state |
| Un-drivable | none; record non-PASS reason | none | listed as gap, never silent |
Real device required for the artifact claim (§11.4.289); emulator/simulator media labelled `emulated` and never stands in. Estimated count (UNCONFIRMED arithmetic): 32 screens x ~3 average states x 2 themes x up to 4 clients, plus 33 flows x up to 4 clients videos; real number from the inventory.

## 7. File naming (§11.4.155, §11.4.29), deterministic
- Screenshot: `helix_terminator-<client>-<flowid|screen>-<screenid>-<state>-<theme>-<build>.png`
- Video: `helix_terminator-<client>-<flowid>-<build>-<runN>.mp4` (window-scoped; one per run)
- Manifest rows (REQ-QA-MEDIA §4): path, sha256, size, client, flow, screen, state, theme, build fingerprint read from target, device id, verdict ref, capture time, redaction flag.
- Tokens: client in {android, ios, desktop-linux, desktop-macos, desktop-windows, web-chromium, web-firefox, web-webkit} (subset UNCONFIRMED); theme in {light, dark}; lowercase, hyphen between fields, snake inside fields.
- Redaction/typing: credentials, tokens, hosts, keys never visible; every input is seen-then-verified (§11.4.193); store privacy per §11.4.303.

## 8. Placeholder items
- CON-PENDING-T-CAT-1 confirm client list and platform matrix (OPEN-QUESTIONS #2, D2).
- -2 derive real route/view inventory from the Flutter app (read-only scan once host I/O frees) and reconcile this draft (screens marked UNCONFIRMED).
- -3 per-entry expected-content specs (section 5) from i18n resources/a11y tree.
- -4 edge-case matrix to HelixQA bank rows with §1.1 mutations.
- -5 media matrix, capture procedure, naming (with QAMEDIA-1/-2/-3).
- -6 catalogue coverage ledger: 100% of non-waived entries read-verified; gate `CM-UI-CATALOGUE-COVERAGE-100` (deferred).
- -7 501/not_implemented screen states agreed with backend completion (T-020..T-025).
- -8 closed reason-code assignment for un-drivable entries (iOS/real-device/Stripe).
- -9 decisions: AI assist scope (S30, F23), billing in scope (S26, F20), admin console (S25), CL-ADM.

## 9. Open decisions (operator)
Client/platform list; real-device matrix; whether S24-S26, S30 exist in the product; billing test credentials via PRIVATE submodule; Termius comparison journeys use the same J1-J10 (D3/D5); retention and storage of media (REQ-QA-MEDIA).
