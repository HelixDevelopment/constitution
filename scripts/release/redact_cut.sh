#!/usr/bin/env bash
# scripts/release/redact_cut.sh — the ONE place where output of an external command (git stderr,
# curl stderr, a publisher's stderr, sqlite3 stderr) is made printable by the release scripts
# (round-3 G1/G2, CON-234 n-4, §11.4.10, §11.4.276(C) class: "external-command output printed to
# the operator or logs is credential-redacted, THEN truncated").
#
# Sourced, never executed: `. "$(dirname ...)/redact_cut.sh"`.
#   rc_redact_cut N        stdin -> stdout: userinfo of every URL is replaced by <redacted>, then at
#                          most N bytes are kept. Redaction runs BEFORE the cut, so a secret that
#                          straddles byte N can never be printed as a prefix.
# Pattern: after "://" every character that is not "/" or whitespace, up to the LAST "@" before the
# next "/" or whitespace (greedy), so a password holding a raw "@" is redacted in full (G2). Text
# without "://" (for example "user@host") is untouched. Honest limit: a password holding a raw "/"
# or whitespace ends the match early and its tail would be printed; no known git or curl message
# prints a userinfo like that (URLs are percent-encoded), and this is recorded, not hidden.
rc_redact_cut() {
  sed -E 's#(://)[^/[:space:]]*@#\1<redacted>@#g' | head -c "${1:?rc_redact_cut needs a byte count}"
}
