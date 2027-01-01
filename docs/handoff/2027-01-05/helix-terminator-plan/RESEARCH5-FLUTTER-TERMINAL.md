# RESEARCH5 — Flutter terminal clients for Helix Terminator (Android, iOS, desktop, web)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Access date for every claim: 2026-12-31 (web fetch/search, summarised by a fetch model; exact dates absent on pub.dev pages are marked "relative only"). Claims with no primary source are UNCONFIRMED. No repo scans, builds or tests were run. No secrets.

## 1. Per-option facts

### xterm (xterm.dart) — terminal emulator widget
- pub.dev/packages/xterm: v4.0.0, MIT, verified publisher terminal.studio, platforms Android/iOS/Linux/macOS/web/Windows, 242 likes / 140 pts / 325k downloads, needs Flutter >=3.0 (https://pub.dev/packages/xterm).
- Changelog: 4.0.0 dated 2024-02-27 (Flutter 3.19 update), previous 3.6.1-pre 2023-04-28 (https://pub.dev/packages/xterm/changelog).
- GitHub API: last push 2025-06-19, 112 open issues, 659 stars, MIT, not archived (https://api.github.com/repos/TerminalStudio/xterm.dart). The pub release is ~10 months behind master HEAD. Maintenance: slow; community PRs filed 2026-04..08 (#224, #226, #240, #242) — whether merged is UNCONFIRMED.
- Open issues relevant to us (https://api.github.com/search/issues, queried 2026-12-31): #164 Korean IME broken; #201 Backspace fails on AOSP keyboards; #212 view shifted by MediaQuery padding on Android/iOS; #217 no selection handles/context menu on mobile; #239 selection fails in full-screen programs; #224/#226 Windows/macOS IME fixes (PRs).
- Performance: only a third-party vendor benchmark (ghostty_dart_flutter comparison page) ranks xterm 4.0.0 faster than fork xterm2 5.4.0; units unstated, vendor-authored — treat as UNCONFIRMED. Forks exist (xterm2, xterm3, xterm_plus with glyph atlas) — their quality/maintenance UNCONFIRMED.
- Accessibility (TalkBack/VoiceOver): no evidence found either way → UNCONFIRMED; assume none until tested.

### dartssh2 — pure-Dart SSH/SFTP client
- v4.6.0 (published "2 days ago" relative), MIT, verified publisher victorcarreras.dev, Android/iOS/Linux/macOS/web/Windows, 148 likes/150 pts/~138k downloads (https://pub.dev/packages/dartssh2).
- GitHub: pushed 2026-12-29, 0 open issues, 266 stars, MIT (https://api.github.com/repos/TerminalStudio/dartssh2). Actively maintained.
- Features: password, keys, OpenSSH user certs, external identities (Secure Enclave/YubiKey), keyboard-interactive, known_hosts (hashed, revoked, @cert-authority), local/remote/SOCKS5/unix-socket forwarding, jump hosts, SFTPv3, ML-KEM-768 hybrid KEX, ChaCha20-Poly1305/AES-GCM; heavy crypto in isolates on VM. Agent forwarding not mentioned (UNCONFIRMED). Client only (no server).
- Web: works with a caller-supplied transport (e.g. WebSocket bridge); `SSHSocket.connect()`, chacha20-poly1305, port-listening forwards, `downloadToRandomAccess` unavailable on web. Omitting `onVerifyHostKey` accepts every key — we must always supply it.

### flutter_pty — local PTY (FFI)
- v0.4.2, MIT, terminal.studio, "experimental"; README table lists Linux/macOS/Windows/Android; pub tags also show iOS (https://pub.dev/packages/flutter_pty). Last push 2025-01-06, 19 open issues, 32 stars (https://api.github.com/repos/TerminalStudio/flutter_pty). Stale. A local PTY is not needed for an SSH client; only for a "local shell" feature on desktop/Android. iOS cannot spawn arbitrary local shells (platform policy; claim from general knowledge → UNCONFIRMED here).

### xterm.js via WebView / web
- xterm.js 6.0.0 released 2025-12-22, MIT, 21.5k stars, pushed 2026-12-07, 452 open issues (https://api.github.com/repos/xtermjs/xterm.js, .../releases/latest). WebGL, fit, attach (WebSocket) addons; "screen reader mode" and min-contrast switches; supports CJK/emoji/IME; README lists desktop browsers only, no mobile statement (https://raw.githubusercontent.com/xtermjs/xterm.js/master/README.md).
- webview_flutter 4.14.1 (flutter.dev, BSD-3): Android SDK24+, iOS 13+, macOS 10.15+; no web/Windows/Linux listed (https://pub.dev/packages/webview_flutter). Hence xterm.js-in-WebView would cover mobile+macOS only; on Flutter web the same engine would be reached via JS interop/HtmlElementView (not researched in detail → UNCONFIRMED feasibility details).
- Browser SSH gateways (all need a server hop): WebSSH2 (ssh2+socket.io+xterm.js, MIT per a mirror only), Apache Guacamole (Apache-2.0, remote-desktop gateway), ttyd (licence UNCONFIRMED). websockify / WASM SSH: not found → UNCONFIRMED.

### Mosh
- Mosh 1.4.0 (2022-10-31) is the latest release; SSH bootstrap then UDP 60000–61000, SSP state sync, AES-128-OCB3, survives roaming; scrollback incomplete (use tmux/screen); GPLv3+ with App Store exception noted (https://mosh.org/). Port/agent-forwarding limits not stated on page (UNCONFIRMED).
- dart_mosh 0.1.0 (Apache-2.0, unverified uploader, "22 days" relative; pure-Dart OCB, fragmentation, protobuf, acks, resize, basic rehoming, pluggable UDP channel; no SSP/prediction/terminal UI stated, does not open SSH) (https://pub.dev/packages/dart_mosh, https://github.com/gwitko/dart_mosh). Very young; full SSP state-sync + prediction would be our work.
- Pure-Go mosh client library exists (mosh-go, https://pkg.go.dev/github.com/unixshells/mosh-go) — usable only in a gateway/FFI, not Flutter-direct.
- Browsers cannot send UDP → Mosh is impossible on web without a gateway that speaks Mosh server-side.

## 2. Platform limits (primary sources)
- iOS: a suspended process runs no code and its sockets may be reclaimed; Apple DTS says arbitrary long-lived TCP connections can't be held in background; only short `beginBackgroundTask` windows or specific modes (audio/VoIP, App Review risk) (https://developer.apple.com/library/prerelease/mac/technotes/tn2277/_index.html, https://developer.apple.com/forums/thread/863104). The ~30 s figure was not confirmed → UNCONFIRMED. Consequence: SSH over TCP dies on suspend; Mosh (UDP, roaming) or tmux + fast reconnect are the real answers.
- Android: Android 15 caps dataSync foreground services at 6 h per 24 h, `onTimeout` then `stopSelf()` within seconds (https://developer.android.com/develop/background-work/services/fgs/timeout). Android 14 FGS type declarations not fetched → UNCONFIRMED. Doze/OEM killers not researched.
- Web: no raw TCP/UDP; dartssh2 needs a WebSocket (or similar) bridge; hence a gateway (trust, auth, host-key handling) is mandatory.

## 3. Recommended architecture (proposal, not decided)
| Platform | Emulator | Transport | Notes |
|---|---|---|---|
| Android | xterm.dart (pin master/commit or maintained fork) | dartssh2 direct; optional dart_mosh later | Foreground service for active sessions; reconnect + tmux attach |
| iOS | xterm.dart | dartssh2 direct; Mosh-style roaming as stretch | No background keepalive; fast auto-reconnect, session persistence via tmux/Mosh; no local shell |
| Desktop (Linux/macOS/Win) | xterm.dart | dartssh2 direct; flutter_pty only for optional local shell | Fewest limits |
| Web | xterm.dart (web-supported) first; xterm.js via HtmlElementView as fallback if perf/a11y fails tests | dartssh2 over WebSocket to Helix gateway (WebSocket↔TCP:22 proxy, authenticated, host-key pinned client-side) | No Mosh, no port-listen forwards, no chacha20 on web |
Single Dart code path (xterm.dart + dartssh2) keeps parity; xterm.js is the escape hatch, not the baseline.

## 4. Risks
1. xterm.dart upstream slow; unresolved IME (Korean), AOSP backspace, mobile selection, safe-area bugs → we likely fork/vendor and own fixes (MIT permits).
2. No known screen-reader support (UNCONFIRMED) — accessibility may require work beyond the package or xterm.js fallback.
3. Performance is unmeasured by primary sources; must benchmark.
4. iOS/Android background kills sessions; Mosh in Dart is immature (dart_mosh 0.1.0, unverified uploader).
5. Web gateway is a security-critical component (credential handling, open-proxy abuse).
6. Fork-proliferation (xterm2/3/plus) makes provenance/dependency vetting (existence ≠ fitness) necessary.
7. dartssh2 host-key default accepts all — must be enforced in our wrapper.

## 5. Measurable acceptance tests (each: live, real server, machine evidence, N>=3 identical runs)
- A1 Throughput: `yes | head -c 50MB` / `cat` large file in xterm widget on a reference phone, a desktop and web: no dropped frames >X% (X set by operator), no crash; record frame timings.
- A2 Correctness: run vttest + `htop`, `vim`, `tmux`, 256-colour/truecolor script, UTF-8/CJK/emoji; screenshot diff vs golden per platform.
- A3 IME: Korean/Japanese/Chinese composition and Gboard/AOSP backspace on Android, iOS keyboard, desktop IME: typed text equals expected bytes seen by remote `cat -v`.
- A4 SSH: ed25519, RSA, cert, keyboard-interactive/2FA, jump host, known_hosts mismatch refuses; connection to latest OpenSSH and a legacy server.
- A5 Resilience: toggle network / background app 10 s, 60 s, 5 min on iOS+Android; measure reconnect-to-prompt time and tmux session intact; web gateway drop → reconnect.
- A6 Accessibility: TalkBack/VoiceOver/browser screen reader read the last output line and cursor line; pass/fail recorded.
- A7 Web: gateway rejects unauthenticated, rate-limits, enforces host-key pinning; round-trip latency overhead measured.
- A8 Mosh (if pursued): roam Wi-Fi→LTE with session alive; interop with stock mosh-server 1.4.0.
- A9 Supply chain: pinned versions/commits, licence scan, existence verdict register rows (§11.4.270).

## 6. Operator decisions needed
1. Accept xterm.dart as baseline and permit vendoring/forking it (upstream cadence is slow)?
2. Is accessibility (screen readers) a release requirement for v1, and on which platforms? (decides xterm.js fallback)
3. Is Mosh in scope for v1, or tmux+reconnect only? Willing to fund a Dart SSP implementation (dart_mosh is only the packet layer)?
4. Web: host a Helix gateway (who operates it, auth model), or desktop/mobile only for v1?
5. Local shell feature (flutter_pty) on desktop/Android in scope?
6. Performance and reconnect-time thresholds (A1, A5) and the reference device set.
7. Target OS floors (webview/Android SDK 24, iOS 13 as per webview_flutter) acceptable?
