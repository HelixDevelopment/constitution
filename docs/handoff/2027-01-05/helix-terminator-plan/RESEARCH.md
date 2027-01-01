# RESEARCH (web, 2026-12-31; searches standard-mode, results thin => mostly UNCONFIRMED)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Product class actually = SSH access platform + clients, not a terminal emulator. Terminal-emulator-specific research (rendering/GPU/IME) is therefore only relevant to the Flutter terminal widget and was not retrievable.
- SSH hardening: OWASP SSH Security Cheat Sheet https://cheatsheetseries.owasp.org/cheatsheets/SSH_Security_Cheat_Sheet.html — strict host-key checking, disable agent forwarding by default (prefer ProxyJump), prioritise post-quantum KEX. (Neutral source; MEDIUM.)
- Certificates/bastion/recording (vendor sources, Teleport/Tailscale/Hoop; LOW-MED, vendor bias): separate host/user CAs with expiry, no private keys on bastion, recording needs deliberate feature. https://goteleport.com/blog/how-to-ssh-properly/ ; https://tailscale.com/learn/ssh-security-best-practices-protecting-your-remote-access-infrastructure
- JWT: RFC 8725 BCP 225 https://rfc-editor.org/rfc/rfc8725.html — token confusion must be mitigated (supports HEL-001 fix: explicit typ/tokenType check, separate keys/audiences for refresh vs access). Successor draft-ietf-oauth-rfc8725bis in IETF process (status UNCONFIRMED) https://datatracker.ietf.org/doc/draft-ietf-oauth-rfc8725bis/
- Web SSH architecture (xterm.js attach addon over WebSocket, webssh2) https://github.com/billchurch/webssh2 — confirms bridge pattern; credential handling/hardening not covered (UNCONFIRMED). Competitors: Termius, Termix https://github.com/Termix-SSH/Termix
- NOT retrieved (UNCONFIRMED, follow-up needed): OWASP ASVS 5.0, SLSA L2 spec, Flutter terminal widget options (xterm.dart), App Store/Play/MSIX/notarization packaging, WCAG for terminal widgets, SSH CA/KRL implementations, PCI/SOC2 session-recording requirements.
