#!/usr/bin/env bash
# scripts/release/redact_cut.sh — the ONE place where output of an external command (git stderr,
# curl stderr, a publisher's stderr, sqlite3 stderr) is made printable by the release scripts
# (CON-234 n-4 class, §11.4.10, §11.4.276(E)(3) round 4: closed by construction, not by pattern tweaks).
#
# Sourced, never executed: `. "$(dirname ...)/redact_cut.sh"`.
#   rc_redact_cut N [mark]   stdin -> stdout. Every line is redacted (rules below), THEN at most N bytes
#                            of the redacted text are printed. With "mark", a cut output ends with the
#                            line "(truncated: K more bytes not shown)". N must be a decimal number.
#
# Threat model (docs/qa/con227_234_2026_11_11/round4/threat_model.md): a credential can reach the output
# of git or curl as (1) URL userinfo of ANY scheme (https, http, ssh, git, ftp, svn+ssh, ...), with ANY
# byte in the password (raw "/", "@", "?", "#", quote, space, percent-encodings, invalid UTF-8);
# (2) a scheme-less "user:password@host" form; (3) the value of a query, fragment or form parameter whose
# name is a credential name (access_token, token, private_token, key, password, secret, sig, auth, ...);
# (4) an HTTP header line (Authorization, Proxy-Authorization, PRIVATE-TOKEN, X-*-Token, X-Api-Key,
# Cookie) as printed by GIT_TRACE_CURL or curl -v, or a bare "Bearer <token>"; (5) a well-known token
# shape (ghp_, gho_, ghu_, ghs_, ghr_, github_pat_, glpat-).
#
# Rules, applied to each line in this order (the whole line is the unit, so no delimiter inside a
# password can end a match early):
#   R1 header: a field name ending in authorization, token, secret, password, passwd, api-key, apikey,
#      api_key, cookie or credential, followed by ":" -> everything after the ":" is <redacted>;
#   R2 "Bearer <word>" -> "Bearer <redacted>";
#   R3 URL userinfo: from the FIRST "://" of the line to the LAST "@" of the line -> "://<redacted>@"
#      (over-redaction of a later path "@" or of a second URL's host is accepted: an error line loses
#      detail, never a secret);
#   R4 scheme-less userinfo: a word (no "://", delimited by blanks, quotes, <, >, parentheses) that holds a
#      ":" before its last "@" -> "<redacted>@host...";
#   R5 parameters: NAME=VALUE where NAME ends in token, secret, password, passwd, pwd, pass, key, sig,
#      signature, auth, credential, session or jwt (any case) -> NAME=<redacted>; VALUE ends at & # ;
#      blank, quote, < or >;
#   R6 token shapes: gh[pousr]_..., github_pat_..., glpat-... (20+ characters) -> <redacted>.
# The helper sets LC_ALL=C itself (bytes, whatever the caller's locale) and drops NUL bytes. R2, R4, R5
# and R6 look at the first N+4096 bytes of a line (enough for any printed byte: nothing beyond N is
# printed); R1 and R3 look at the whole line. Honest limits: a parameter VALUE holding a raw blank or one
# of the end characters above prints its tail after that character; a scheme-less userinfo longer than
# 4096 bytes is not seen by R4; a credential split over two lines (a raw newline inside it) is not seen;
# a secret printed with none of the shapes above (for example a bare word) is not recognised.
rc_redact_cut() {
  local n="${1:?rc_redact_cut needs a byte count}" mark="${2:-}"
  case "$n" in ''|*[!0-9]*) printf 'rc_redact_cut: byte count must be a number\n' >&2; return 2 ;; esac
  LC_ALL=C tr -d '\000' | LC_ALL=C awk -v max="$n" -v mark="$mark" '
    function put(r) {             # replace line[S..S+L-1] by r in both the text and its lower-case copy
      line = substr(line, 1, S - 1) r substr(line, S + L); low = substr(low, 1, S - 1) tolower(r) substr(low, S + L)
      lim += length(r) - L          # the scanned window moves with the text
    }
    function each(re, kind,   pos, rest, a, b, pre, w, k, c) {   # apply rule kind at every match of re
      pos = 1
      while (pos <= lim) {
        rest = substr(low, pos, lim - pos + 1)
        if (!match(rest, re)) break
        S = pos + RSTART - 1; L = RLENGTH; w = substr(line, S, L)
        if (kind == "bearer") { put(substr(w, 1, 6) " <redacted>"); pos = S + 17; continue }
        if (kind == "param") { k = index(w, "="); S = S + k; L = L - k; put("<redacted>"); pos = S + 10; continue }
        if (kind == "shape") { put("<redacted>"); pos = S + 10; continue }
        if (kind == "word") {
          if (index(w, "://") == 0 && match(w, /@[^@]*$/)) {
            a = RSTART; pre = substr(w, 1, a - 1)
            if (index(pre, ":") > 0 && pre != "<redacted>") { L = a - 1; put("<redacted>"); pos = S + 11; continue }
          }
          pos = S + L; continue
        }
      }
    }
    {
      line = $0; low = tolower(line)
      # R1 header lines: the rest of the line after the field name is dropped
      if (match(low, /(^|[^a-z0-9_-])[a-z0-9_-]*(authorization|token|secret|password|passwd|api-key|apikey|api_key|cookie|credential)[ \t]*:/)) {
        line = substr(line, 1, RSTART + RLENGTH - 1) " <redacted>"; low = tolower(line)
      }
      # R3 URL userinfo, whole line: first "://" to last "@"
      if ((i = index(low, "://")) > 0 && match(substr(low, i + 3), /@[^@]*$/)) {
        line = substr(line, 1, i + 2) "<redacted>" substr(line, i + 2 + RSTART); low = tolower(line)
      }
      lim = length(line); if (lim > max + 4096) lim = max + 4096
      each("bearer[ \t]+[^ \t\"'\''<>]+", "bearer")
      each("[^ \t\"'\''<>()]+", "word")
      each("[a-z0-9_.-]*(token|secret|password|passwd|pwd|pass|key|sig|signature|auth|credential|session|jwt)=[^&#; \t\"'\''<>]*", "param")
      each("(gh[pousr]_[a-z0-9]{20,}|github_pat_[a-z0-9_]{20,}|glpat-[a-z0-9_-]{20,})", "shape")
      out = line "\n"
      if (used >= max) { dropped += length(out); next }
      if (used + length(out) <= max) { printf "%s", out; used += length(out); next }
      printf "%s", substr(out, 1, max - used); dropped += length(out) - (max - used); used = max
    }
    END { if (dropped > 0 && mark != "") printf "\n(truncated: %d more bytes not shown)\n", dropped }'
}
