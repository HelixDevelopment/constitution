# RESEARCH3 — SSH client / access-platform landscape (excl. Termius)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Access date for all URLs: 2026-12-31. Method: page fetch summarised by a small model; anything the page did not state is marked UNCONFIRMED (not guessed). Web-research only; no secrets. Author cannot read its own effort level.

## 1. Per-product facts

### Tabby — https://github.com/Eugeny/tabby
- MIT licence. SSH/Telnet client with connection manager, serial terminal, split panes, remembered tabs, themes, configurable shortcuts.
- SSH extras: X11 + port forwarding, automatic jump hosts, agent forwarding, login scripts; Zmodem; encrypted container (vault) for SSH secrets/config; plugin system; web app (tabby.sh/app, self-hostable via tabby-web) offering SSH/SFTP/Telnet.
- Sync only via third-party plugin (sync-config, Gist/Gitee) — per README.
- Pain points (open issues sorted by reactions, URL: github.com/Eugeny/tabby/issues): sudo not working on Linux (#960), Linux transparency (#832), SSH auth regression in 1.0.222 (#10347), keyword highlighting (#632), Mosh request (#593), slow SFTP download (#8972), Wayland hotkey (#5207), double paste (#11706/#11710), broken auto-update (#3707), 100% CPU (#7909), Pageant error (#10348). Reaction counts as displayed; sort order may not equal thumbs-up.
- Teams/RBAC, session recording, SSH certificates, MFA: UNCONFIRMED (not on page).

### WindTerm — https://github.com/kingToolbox/WindTerm
- Free for commercial and non-commercial use; released source Apache-2.0 except thirdparty; "partial open source".
- SSH v2 with password/pubkey/keyboard-interactive/GSSAPI, ProxyJump/ProxyCommand, ControlMaster, agent + forwarding, X11. Integrated SFTP/SCP. Local/remote/dynamic port forwarding. Session tree/dialog, duplicate/rename, restore sessions+layouts, session logging, tmux integration, serial/Telnet/ZMODEM.
- No vault or sync mentioned. Snippets, in-session search, Mosh, scripting listed as postponed/planned. Latest stable version UNCONFIRMED (roadmap shows 2.7.0 prerelease 3, 2025-02-10).

### Warp — https://www.warp.dev/pricing , https://www.warp.dev/terminal
- Agent-centric terminal (Mac/Windows/Linux). Plans: Free $0 (limited cloud agents, up to 10 team members); Build $18/mo annual ($20 monthly); Max $180/mo annual; Business from $45/user/mo (page table also shows $50), up to 25 seats, SAML SSO; Enterprise custom. "Factories" tier separate (Start $0+usage, Scale $250/team/mo).
- Enterprise controls: SSO, RBAC, secret redaction, BYOLLM, 1Password/LastPass integration. Agent CLI usable "over SSH" on macOS/Linux, requires Warp account sign-in.
- Whether the terminal itself requires login: UNCONFIRMED. Blocks/command palette/Warp Drive not mentioned on fetched pages (UNCONFIRMED here).
- Not an SSH-host-management product (no host vault/SFTP/port-forward UI on fetched pages).

### Blink Shell — https://blink.sh/ , https://docs.blink.sh/
- iOS/iPadOS; Mosh + SSH; Ed25519/ECDSA/RSA, agent, PKI; SFTP & Files.app; scp/sftp commands; remappable external keyboard (e.g., Caps→Esc); open source; "Sync your devices" (no detail). Price: 2-week trial then $19.99/year (home page).
- Gestures (docs): two-finger tap new shell, side swipes switch shells, pinch resizes, tap-and-drag selects, double-tap Home Bar / double CMD shows context bar, hold CMD shows shortcut list. Hosts configured via `config`/CMD+,; keys generated in Settings. Secure Enclave, port forwarding, SFTP details: UNCONFIRMED on fetched pages.

### Royal TS / Royal TSX — https://www.royalapps.com/ts/mac/features
- Multi-protocol (RDP, VNC, SSH/Telnet, file transfer FTP/SFTP/SCP/S3, web, VMware, Hyper-V, PowerShell). SSH terminal is iTerm2-based on Mac.
- Credentials assignable/reusable/linked, inherited from parent folder; encrypted + password-protectable. Built-in Secure Gateway via SSH tunnels (server side in Royal Server). Shared documents keep personal credentials private, synced via network share/cloud, no SQL backend needed. External credential sources: 1Password, LastPass, KeePass. Documents interchange across Mac/Windows/iOS(TSi)/Android(TSD).
- Licensing: Free edition (1 document, 2 open connections); Single User from €65, subscription or perpetual. RBAC: page does not describe (UNCONFIRMED).

### MobaXterm — https://mobaxterm.mobatek.net/features.html , /download.html
- Windows. SSH with gateway/jump host, X11 forwarding, embedded X server, auto SFTP browser side-bar with drag-drop and embedded editor, graphical tunnel manager, macros (record/replay), session manager auto-saving every started session (SSH, Telnet, Rlogin, RDP, VNC, XDMCP, FTP, SFTP, Serial, Mosh).
- Home (free): 12 sessions, 2 SSH tunnels, 4 macros, master password. Professional: $69 / €49 per user, unlimited, customiser, hardened security settings, 12 months updates, lifetime right to use.

### Secure ShellFish — https://secureshellfish.app/
- iPhone/iPad/Mac. Server dirs appear in Files app/Finder; filename detection in terminal output for preview/share; Shortcuts actions for file ops; security keys, short-lived SSH certificates from a CA, Secure Enclave keys; post-quantum KEX/host keys (ML-KEM, ML-DSA) on recent OpenSSH; configs sync via iCloud Keychain, snippets via iCloud; Multi-Touch (drag cursor → arrow keys).
- Price: free trial; $29.99 one-time or $2.99/mo. (Note: shellfish.app domain redirects to a domain-for-sale page; official site is secureshellfish.app.)

### Prompt (Panic) — https://panic.com/prompt/
- macOS/iPhone/iPad/visionOS; SSH, Mosh, Eternal Terminal, local; Clips (snippets, synced); Panic Sync of servers/keys/passwords; YubiKey support; Face ID/Touch ID + Secure Enclave encryption of favorites; configurable iOS keyboard; one purchase covers all four platforms (price not listed on page: UNCONFIRMED). Gestures not described.

### Teleport — https://goteleport.com/docs/ , /pricing/
- Infrastructure identity platform: SSH, apps, DBs, K8s, desktops; passwordless, device trust, session recording; JIT access requests, IdP group sync, lock compromised identities; v18.11 highlights listed. Docs index names SSH certificate access, session recording modes, MFA per session, audit log, RBAC, editions/licensing — but fetched pages gave NO detail (UNCONFIRMED beyond naming). Pricing "pay for active users and protected resources"; edition/licence limits UNCONFIRMED (see goteleport.com/pricing/guide/).

### HashiCorp Boundary — https://developer.hashicorp.com/boundary/docs
- Least-privilege access to critical systems; allow-only RBAC; TLS in transit; Vault credential integration; credential injection documented for RDP (compat matrix). SSH specifics, session recording, community-vs-enterprise split, licence: UNCONFIRMED (page silent; /concepts/overview URL returned 404).

### Apache Guacamole — https://guacamole.apache.org/
- Clientless HTML5 gateway for VNC/RDP/SSH; Apache-2.0. MFA, session recording, SFTP, RBAC, sharing: UNCONFIRMED from fetched page.

### Termix — https://github.com/Termix-SSH/Termix
- Self-hosted (Docker), Apache-2.0; clients web/Win/Linux/macOS/iOS/Android. Core: hosts, credentials, users, sharing, sessions; share hosts/credentials/folders to users or roles at four levels (connect/view/edit/manage). Plugins: SSH terminal (tabs, split, history, macros), file manager (SFTP/FTP/WebDAV/SMB), tunnels (auto-reconnect, WireGuard gateways), OIDC SSO (incl. GitHub/Google), TOTP 2FA + backup codes, passkeys. Caveat: many features are plugins living in separate repos; some only in `-full` images; issue reporting needs GitHub account.

## 2. Comparison matrix (✔ = stated in cited source; ? = UNCONFIRMED)

| Capability | Tabby | WindTerm | Warp | Blink | Royal TS | MobaXterm | ShellFish | Prompt | Teleport | Termix |
|---|---|---|---|---|---|---|---|---|---|---|
| Host organisation | ✔ manager | ✔ tree | ? | ✔ hosts | ✔ folders+inherit | ✔ auto-saved list | ✔ | ✔ favorites | ✔ (resources) | ✔ folders |
| Vault/secrets | ✔ encrypted | ? | ? | keys | ✔ + 1P/LP/KeePass | master pw | Keychain/SE | Sync+SE | ✔ short-lived certs (named) | ✔ creds |
| SFTP | ✔ web | ✔ | – | ✔ Files.app | ✔ | ✔ sidebar | ✔ Files.app | ? | ? | ✔ |
| Port-forward UI | ✔ | ✔ | – | ? | ✔ gateway | ✔ GUI (2 on free) | ? | ? | ? | ✔ auto-reconnect |
| Snippets | plugin? ? | postponed | workflows | ? | ? | macros | ✔ synced | ✔ Clips | – | macros |
| Sync | 3rd-party plugin | ? | account | ✔ (Blink+Build) | doc via share/cloud | ? | iCloud | Panic Sync | server-side | server-side |
| Teams/RBAC | ? | – | ✔ biz | – | sharing (RBAC ?) | – | – | – | ✔ | ✔ 4 levels |
| Session recording/audit | logging? ? | local logging | ? | – | ? | – | – | – | ✔ (named) | ? |
| SSH certificates | ? | ? | – | PKI | ? | – | ✔ | ? | ✔ (named) | ? |
| MFA | – | – | SSO | – | ? | – | security keys | YubiKey | ✔ (named) | TOTP/passkey |
| Offline | ✔ local | ✔ | ? | ✔ | ✔ | ✔ | ✔ | ✔ | needs cluster | needs server |
| Mobile | web only | – | – | ✔ iOS | iOS/Android | – | ✔ iOS | ✔ iOS | – | iOS/Android |

## 3. Pattern catalogue (best-in-class patterns worth matching/beating)

P1 Sidebar auto-SFTP on SSH login with drag-drop and embedded editor (MobaXterm).
P2 Remote filesystem exposed to OS file picker/Files app, in-place edit (ShellFish, Blink Files.app).
P3 Filename detection in terminal output → preview/share (ShellFish).
P4 Credential inheritance via folder hierarchy; shared doc with private per-user creds (Royal TS).
P5 External secret-manager references instead of copies (Royal TS: 1Password/LastPass/KeePass).
P6 Short-lived SSH certificates + Secure Enclave/security-key auth + PQ KEX (ShellFish, Teleport).
P7 Four-level share granularity connect/view/edit/manage on hosts+creds+folders (Termix).
P8 Context-bar + gesture set: two-finger new shell, swipe switch, pinch size, hold-CMD cheat sheet (Blink).
P9 Mosh/ET for roaming and local echo (Blink, Prompt).
P10 Biometric-gated favorites (Prompt Face/Touch ID + SE).
P11 Session tree restore of layouts on restart (WindTerm), remembered tabs (Tabby).
P12 Plugin architecture with web + self-host (Tabby, Termix) — but see pain points on plugin fragmentation.
P13 Auto-reconnecting tunnels (Termix).
P14 Free tier with explicit, visible caps (MobaXterm 12 sessions/2 tunnels) — pain pattern, not to copy.
P15 Per-session MFA + recording + access requests (Teleport named) — enterprise audit pattern.

## 4. Documented pain points to avoid (from sources above)
- Auth regressions after update (Tabby #10347), broken auto-update, 100% CPU, slow SFTP, double paste, Wayland hotkeys.
- Feature fragmentation across plugins/repos/image tags (Termix).
- Artificial free-tier limits (MobaXterm Home).
- Account requirement/AI-first focus for a terminal (Warp) — whether login is mandatory UNCONFIRMED.
- Partial-open-source licensing (WindTerm).
- Sync that is third-party or vendor-locked (Tabby plugin; iCloud/Panic-only).

## 5. Security-model lessons
1. Prefer short-lived certificates over long-lived keys; bind keys to hardware (Secure Enclave/FIDO) where available.
2. Do not copy secrets: reference external managers; inherit by folder, override per user.
3. Sharing needs graded permissions (connect ≠ view ≠ edit ≠ manage); connect-only without secret reveal is the key design point (implied by Termix levels; reveal semantics UNCONFIRMED).
4. Audit/recording and MFA-per-session belong to the control plane (Teleport/Boundary class); a client-only product should at least emit a local tamper-evident session log.
5. Allow-only RBAC (Boundary) is simpler to reason about than allow+deny.
6. Biometric/keychain unlock is expected on mobile; vault must be encrypted at rest with user-held secret.
7. Update path itself is a security surface (auto-update failures noted for Tabby).

## 6. Candidate measurable UX criteria (proposals, thresholds are DEFAULTS to adjust)
C1 Time from install to first connected session ≤ 60 s (import ~/.ssh/config offered).
C2 Time from launch to interactive prompt on a saved host ≤ 3 s warm.
C3 Quick-connect/palette reaches any host in ≤ 3 keystrokes after open.
C4 SFTP panel auto-attaches on connect; drag-drop upload of a file works with progress and cancel; 1 GB transfer throughput within 10% of `scp` baseline on same link.
C5 Port forward create-to-active ≤ 3 interactions; auto-reconnect after network drop ≤ 10 s.
C6 Network roam/sleep-resume keeps session or reconnects ≤ 5 s without losing scrollback.
C7 Shared host with connect-only role: user can connect, cannot read secret (verified by test).
C8 Idle CPU ≤ 1% with 10 open sessions; memory budget stated and tested.
C9 Mobile: all primary actions reachable by gesture or one-tap; documented gesture set incl. cheat-sheet; extra-key row configurable.
C10 Accessibility: WCAG 2.2 AA on non-terminal UI, screen-reader labels, keyboard-only operation of every function, high-contrast and reduced-motion support.
C11 No feature gated by artificial session/tunnel caps in the free tier (or caps documented).
C12 Update does not regress auth: canary connect test against reference servers gates every release.
C13 Clipboard: paste exactly once across platforms (regression test).
C14 Offline: all local functions and vault unlock work with no network.

## 7. Operator decisions needed
D1 Offline-first client only, or also a server/control plane (teams, RBAC, recording)? Determines scope vs Teleport/Termix class.
D2 Licence and pricing model (OSS core + paid sync/teams like Tabby/Termix/Blink, or perpetual like ShellFish/Prompt/MobaXterm, or free)?
D3 Which platforms are in the production bar (desktop OS list, iOS, Android, web)?
D4 Mosh/ET support in scope?
D5 SSH certificate / CA integration and hardware-key support in v1?
D6 Sync mechanism (self-hosted server, E2E-encrypted cloud, BYO git/cloud)?
D7 Plugin system in v1 (Tabby/Termix style) or monolithic?
D8 Session recording/audit: local-only log or tamper-evident exportable?
D9 Accept proposed C1–C14 thresholds or supply stricter ones.
D10 Gaps to be filled by another read-through: Teleport/Boundary/Guacamole details (cert issuance, recording modes, licence) were not obtainable from fetched pages; approve a follow-up deep dive if control-plane features are in scope.
