# Terminal-class product: dedicated web research (access date 2026-12-31)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Method: WebSearch snippets only (no page fetches). Source quality: A = spec/vendor/NVD, B = project docs/blog by maintainer, C = aggregator/forum/secondary. Items marked UNCONFIRMED are weak or from snippets I could not verify. Search results were thin for 2025-2026-specific items; where a topic had no hits I say so instead of inventing.

## 1. Conformance testing (vttest, esctest, terminal-wg)
- esctest: Python unit-test suite for terminal emulation, reference is "xterm without bugs"; runs against expected-terminal profiles. https://github.com/migueldeicaza/esctest (mirror of freedesktop terminal-wg). Q: B. No 2026 release found; UNCONFIRMED whether upstream is active.
- vttest is interactive/menu driven (VT100 display+keyboard); esctest was written because vttest needs a human. https://www.invisible-island.net/vttest/ Q: A/B.
- termless runs one test suite across 12 backends and notes keyboard-protocol encoding differs between terminals. https://raw.githubusercontent.com/beorn/termless/3a632b070628c1c068deef9bbc857f6986e1bd29/README.md Q: C.
- Implication: use esctest (automated) as the gate, vttest only for manual exploratory; publish a pass/fail matrix per test id.

## 2. Keyboard protocol
- Kitty keyboard protocol: opt-in progressive enhancement, backward compatible; implemented by Alacritty, WezTerm, xterm.js per its docs. https://sw.kovidgoyal.net/kitty/keyboard-protocol/ Q: A (spec author).
- Encoding differs between terminals (termless README above). Q: C.
- Detection must be by query with timeout, not env sniffing (inferred from graphics-library behaviour, see 5). UNCONFIRMED for keyboard specifically.
- blessed has a test file for the protocol (https://sources.debian.org/src/python-blessed/1.25-1/tests/test_kitty_protocol.py), usable as an external oracle. Q: B.

## 3. Shell integration / OSC 133 / OSC 8
- OSC 133 marks prompt (A), command start (B), output start (C), end with exit code (D); originated in iTerm2; supported by Windows Terminal, Ghostty, WezTerm, kitty, VS Code; Zellij since 0.45.0. https://learn.microsoft.com/en-us/windows/terminal/tutorials/shell-integration ; https://zellij.dev/documentation/shell-integration.html Q: A/B.
- A freedesktop semantic-prompts proposal exists (linked from a GitHub issue; not fetched). UNCONFIRMED status.
- OSC 8 hyperlinks: no search hit; known risk class (link text/target mismatch) shown by CVE below. Spec reading UNCONFIRMED this session.
- OSC 52: see section 8.

## 4. Unicode width and grapheme clusters
- Mode 2027 (DEC private mode for grapheme clustering) proposed by Contour author; support listed for Ghostty, Foot, Contour; iTerm2 always clusters; support still rare. https://mitchellh.com/writing/grapheme-clusters-in-terminals Q: B (2023, may be dated).
- Apps probe with DECRQM `CSI ? 2027 $ p`; non-supporting terminals may not reply. https://cljdoc.org/d/de.timokramer/charm.clj/0.1.67/doc/adr-006-grapheme-cluster-width-via-jline-4-mode-2027 Q: C.
- Microsoft Terminal PR for it was work in progress. https://www.github.com/microsoft/terminal/pull/16916 Q: B.
- Python wcwidth presumes the mode is on where supported. https://pypi.org/project/wcwidth Q: B.
- Takeaway: width must be a tested, versioned Unicode table plus grapheme logic; cursor-column desync with apps is the failure mode.

## 5. Graphics protocols (kitty, sixel)
- kitty declines Sixel and uses its own protocol; Ghostty supports kitty graphics but (per source) not Sixel; Sixel supported by about 5 of 14 backends in one matrix. https://sw.kovidgoyal.net/kitty/graphics-protocol/ ; https://terminfo-dev.pages.dev/extensions/sixel-graphics ; https://github.com/ghostty-org/ghostty/discussions/2496 Q: A/C.
- Multiplexer layer is a separate support split (tmux/Zellij sixel only, per one discussion; UNCONFIRMED).
- Detection by query with short deadline then env fallback (go-termimg style). https://pkg.go.dev/github.com/danielgatis/go-termimg Q: C.
- No sources found on memory limits/security of image protocols; treat as an owned requirement (cap decoded bytes and image count).

## 6. Performance and latency benchmarking
- vtebench measures PTY read throughput only, not frame rate or latency. https://github.com/jwilm/vtebench Q: A.
- Typometer measures key-to-pixel latency by screen capture. https://danluu.com/term-latency/ ; https://dev.to/lkhrs/measuring-terminal-latency-26m7 Q: B/C.
- VTE adds ~20 ms input latency issue (historic). https://gitlab.gnome.org/GNOME/vte/-/issues/334 Q: B.
- 2026 numbers (Ghostty ~2 ms, Alacritty ~3 ms; Alacritty 16.7 ms elsewhere) are unsourced and contradictory: UNCONFIRMED. Stanford "Tern" write-up compares Ghostty 1.4.0 / Alacritty 0.17.0 but I could not read columns. https://web.stanford.edu/~kaicui/projects/tern
- Takeaway: run both tools on the same machine, font, size; report p50/p95/p99, never single numbers.

## 7. Scrollback and memory
- Ghostty stores content in PageList (linked list of pages); byte-based limit; changelog aggregator claims default raised 10 MB to 50 MB in 1.4.0 and idle compression saving 70-90% (UNCONFIRMED, aggregator). https://mitchellh.com/writing/ghostty-memory-leak-fix ; https://github.com/ghostty-org/ghostty/discussions/8593 Q: B/C.
- Page-reuse bug left non-standard pages mapped, a real leak class (fixed in 1.3 per one report). https://mitchellh.com/writing/ghostty-memory-leak-fix Q: B.
- Unlimited/on-disk scrollback requires architecture work (maintainer). Same discussion link. Q: B.
- Takeaway: byte-budgeted scrollback plus long-soak RSS test; test the eviction path specifically.

## 8. Security: escape-sequence injection, clipboard, title
- Kitty 0.43.0-0.51.0 choose-files preview injected raw file names (OSC 52/OSC 8/title), CVSS 4.8. https://www.suse.com/security/cve/CVE-2026-134823/ ; https://www.vulncheck.com/advisories/kitty-0.43.0-before-0.51.0-terminal-escape-injection-via-choose-files-preview Q: A (CVE ids from snippets; verify on NVD).
- Claude HUD built OSC 8 links from unfiltered cwd/branch (CVE-2026-47090). https://www.vulncheck.com/advisories/claude-hud-terminal-injection-via-osc-8-hyperlinks Q: A/C. Directly relevant to an agent terminal.
- Ghostty CVE-2024-56803: title change plus title reporting re-inserted into command line. https://nvd.nist.gov/vuln/detail/CVE-2024-56803 ; https://dgl.cx/2024/12/ghostty-terminal-title Q: A/B. Most terminals disable title reporting by default.
- Soft Serve CVE-2025-64494 unsanitized ANSI in user input; Oh My Posh unsanitized prompt segments. CWE-150 is the class. Q: C.
- Takeaway: default-deny OSC 52 read, title report, and sanitize all data the product itself prints.

## 9. PTY and process-group handling
- Controlling terminal comes from session leader; last master close sends SIGHUP to session leader and foreground group. https://nazquadri.dev/blog/the-layer-below/sessions-and-groups ; https://www.win.tue.nl/~aeb/linux/lk/lk-10.html Q: B.
- setsid() fails for a process group leader, so fork first; then TIOCSCTTY on the slave. https://www.greenend.org.uk/rjk/tech/daemonize.txt Q: B.
- Nothing found on zombie reaping or forkpty internals: use project constitution rule 11.4.263 (never signal pgid <= 1; validate int > 1) as the requirement source. Q: internal.
- Takeaway: test hangup, kill-whole-group, and reaping with a real PTY, never a mock pid.

## 10. Accessibility
- Windows Terminal exposes a UI Automation implementation; a spec proposes a VT sequence to pause/resume screen-reader announcements. https://github.com/microsoft/terminal/blob/60d368590d7a6b59a70de42b09877da2b145dfa1/doc/specs/%2313666%20-%20VT%20Sequence%20for%20Screen%20Reader%20Control.md?plain=1 Q: B.
- Linux relies on VTE AT-SPI; Ptyxis has a screen reader toggle. https://blogs.gnome.org/chergert/2024/02/ Q: B. Newton (Wayland a11y) project exists. https://blogs.gnome.org/a11y/ Q: B.
- GitHub CLI team describes screen readers inferring structure from the character matrix. https://github.blog/engineering/user-experience/building-a-more-accessible-github-cli/ Q: B.
- Ghostty/macOS accessibility: no data found, UNCONFIRMED.

## 11. Packaging, signing, notarization
- macOS: only Developer ID signed software can be notarized; stapling enables offline validation; early-2026 forum reports of error 7000 and stuck submissions (anecdotal). https://developer.apple.com/tutorials/data/documentation/security/resolving-common-notarization-issues.md ; https://developer.apple.com/forums/tags/notarization Q: A/C.
- A forum thread reports a Developer ID signature becoming invalid over time on macOS 26.6.2 (UNCONFIRMED). https://developer.apple.com/forums/thread/849002
- Flathub, AppImage, MSI/MSIX, deb/rpm signing: searches returned nothing; claims UNCONFIRMED, must be researched from primary docs before implementation.

## 12. Auto-update
- Sparkle requires EdDSA signatures; CVE-2025-0509 bypassed signature checks, fixed in 2.6.x; 2026 path-traversal/symlink CVEs listed (verify on NVD). https://sparkle-project.org/documentation/security-and-reliability/ ; https://tenable.com/cve/CVE-2025-0509 Q: A.
- TUF is designed to prevent rollback; guide recommends storing highest installed version, expiring signed metadata, separate keys for code signing / update metadata / TLS. https://theupdateframework.io/specification ; https://nhimg.org/desktop-auto-update-security-guide Q: A/C.
- ENISA advisory on update mechanisms (Nov 2026) cites TUF/Uptane. https://www.enisa.europa.eu/sites/default/files/2026-11/ENISA%20Technical%20Advisory%20-%20Update%20Mechanisms%20-%20v1.pdf Q: A (unread).

## 13. Telemetry, privacy, crash reporting
- Convention: honor DO_NOT_TRACK plus own variable; env beats config; separate crash-report toggle (Unity); Sonar says DO_NOT_TRACK disables both. https://docs.github.com/en/github-cli/github-cli/github-cli-telemetry ; https://docs.unity.com/en-us/unity-cli/data-collection-privacy-controls/turn-off-data-collection ; https://docs.sonarsource.com/sonarqube-cli/administration/telemetry-and-privacy Q: A/B.
- GitHub CLI default-on opt-out (Apr 2026) drew press criticism. https://www.theregister.com/2026/04/22/github_opts_all_cli_users/ Q: C. Argues for opt-in.
- Opt-out does not erase past data (Amplitude guidance). Q: C. Exclude paths/file contents.
- Sentry-specific consent guidance not found: UNCONFIRMED.

## 14. Fuzzing and parser testing
- honggfuzz ships a terminal-emulator harness that feeds fuzz bytes and reads back terminal replies (echo-back vectors), 300k-700k exec/s on a 2016 CPU. https://pigweed.googlesource.com/third_party/github/google/honggfuzz/+/HEAD/examples/terminal-emulators/terminal-test.c ; https://openwall.com/lists/oss-security/2017/05/03/6 Q: B.
- vte crate = Paul Williams state machine; libtsm has an OSS-Fuzz harness. https://docs.rs/vte/latest/src/vte/lib.rs.html Q: B. No evidence found of Ghostty/Alacritty OSS-Fuzz enrollment: UNCONFIRMED.
- Differential fuzzing against another emulator is an unchecked TODO in other projects (panasyn FUZZING.md): idea only.

## 15. Rendering/GPU/text shaping and IME
- No usable search results gathered this session (only latency material above). All claims in this area UNCONFIRMED; must be researched from primary docs (HarfBuzz, CoreText, DirectWrite, Wayland text-input-v3, macOS NSTextInputClient) before design lock.

# Prioritized production requirements (25), each with machine oracle

P0 (security / data safety)
1. Untrusted-output sanitizer: every product-printed value (paths, branch, file names, agent output) strips C0/C1/OSC/CSI. Oracle: corpus of injection strings (OSC 52, OSC 8, OSC 0, CSI) run through all print paths; byte-diff of PTY output shows zero ESC bytes; fails on any.
2. OSC 52 clipboard: write requires policy (default ask/deny), read default deny. Oracle: scripted PTY test emits OSC 52 set/get; clipboard stub unchanged and no reply bytes in default config.
3. Title reporting (CSI 21 t) and title set cannot inject into input stream. Oracle: emit title with newline/command text then query; assert reply empty or sanitized and shell input buffer unchanged.
4. OSC 8 links show true target before open; disallowed schemes blocked. Oracle: parse test + UI-automation read of tooltip; javascript:/file: rejected.
5. Process-group signal guard: never signal pgid <= 1. Oracle: unit test with pid 0/1/-1 and MagicMock-style objects asserts no kill syscall (strace/seccomp-recorded) and refusal error.
6. PTY lifecycle: closing a pane kills the whole session group, no zombies, no leaked fds. Oracle: spawn tree, close, assert via /proc that no descendant remains and fd count returns to baseline.
7. Hangup semantics: SIGHUP delivered to foreground group on master close; setsid+TIOCSCTTY order correct. Oracle: child writes received-signal log; assert exactly once.
8. Image protocol limits: decoded image bytes and count capped. Oracle: send oversized kitty/sixel payloads; RSS stays under cap and a defined error is returned.

P1 (correctness / conformance)
9. esctest run in CI with per-test result table; zero regressions vs. committed baseline. Oracle: esctest JSON/exit report diffed against baseline file.
10. vttest scripted subset (screen/cursor/scroll-region menus) screenshot-compared to golden grid dumps. Oracle: grid text dump equality.
11. Kitty keyboard protocol: query, push/pop flags, all report modes encoded per spec. Oracle: table-driven key->bytes tests plus cross-check vs blessed tests.
12. DECRQM answers for every supported mode and no reply for unsupported per spec. Oracle: query matrix test against documented list.
13. OSC 133 A/B/C/D parsed, exit code retained, prompt navigation works. Oracle: scripted shell session; API returns zone ranges equal to expected offsets.
14. Grapheme clusters with mode 2027: cursor column equals reference after ZWJ, flag, VS16, combining sequences. Oracle: Unicode GraphemeBreakTest.txt driven test; column positions asserted.
15. Unicode data pinned and updated per Unicode release with a diff report. Oracle: CI checks table version string and regenerated-table diff.
16. Parser fuzzing: continuous fuzz of the VT parser with sanitizer builds, no crashes, plus reply-echo check. Oracle: fuzzer run N hours, zero crashes, corpus committed; OSS-Fuzz or equivalent status.
17. Differential test: random valid sequences produce identical grids in our emulator and a reference (xterm/libvterm) within a documented allowlist. Oracle: grid diff count equals allowlist.

P1 (performance / resources)
18. Throughput budget with vtebench; regression gate at declared % vs baseline. Oracle: vtebench numbers compared against stored baseline on pinned hardware.
19. Input latency budget: key-to-photon p95 under declared ms using Typometer or high-speed capture. Oracle: tool output with percentile report; fails above budget.
20. Scrollback byte budget and 24 h soak: RSS growth bounded; eviction path leak-free. Oracle: soak harness logs RSS; slope under threshold; heap profile shows no pages retained after eviction.

P2 (accessibility, input)
21. Screen reader exposure per platform (UIA, AT-SPI, NSAccessibility): text of visible buffer and cursor position readable. Oracle: platform a11y API dump (Accessibility Insights / accerciser / Accessibility Inspector) equals buffer text.
22. IME composition (preedit, commit, candidate window position) works for CJK. Oracle: platform IME test driver injects composition; committed bytes and caret rect asserted. UNCONFIRMED tooling; research needed.

P2 (release engineering)
23. Signed, reproducible artifacts for every channel; macOS Developer ID notarized and stapled; Windows signed; Linux packages signed. Oracle: spctl --assess / stapler validate, signtool verify, gpg/rpm --checksig, and rebuild bit-compare.
24. Auto-update verifies signature, rejects downgrade, expired metadata and tampered payload; separate keys for code signing and update metadata. Oracle: negative-test suite (bad sig, old version, expired, path traversal archive) all rejected; update client has TUF/EdDSA verification test log.
25. Telemetry/crash reporting is opt-in, honors DO_NOT_TRACK and a product variable, scrubs paths and file contents, separate crash toggle. Oracle: network-capture test shows zero requests before consent and with DO_NOT_TRACK=1; payload schema test finds no path or content fields.

# Gaps to research next (not covered here)
GPU rendering and shaping, IME specifics, Flathub/AppImage/MSIX/deb/rpm rules, OSC 8 and OSC 52 spec text, Sentry consent guidance, zombie reaping, terminal-wg current status.
