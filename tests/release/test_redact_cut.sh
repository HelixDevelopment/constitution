#!/usr/bin/env bash
# tests/release/test_redact_cut.sh — unit test of the one redact-then-cut helper,
# scripts/release/redact_cut.sh (CON-234 n-4 class, round 4 structural rewrite).
#
# Class (§11.4.289(C)): unit test of a pure text filter; the inputs are fixed strings shaped like the
# messages real git and curl print (the end-to-end proof with the real git binary and the real
# tag_and_release.sh is case C25 of test_tag_and_release.sh). Every secret is a ZZ... needle that
# appears nowhere else, so "the needle is absent from the output" is a decidable oracle; every case
# that expects redaction also checks the positive needle "<redacted>" (an empty output would otherwise
# pass) and the control cases check that text without a credential is printed unchanged.
#
# Usage: bash tests/release/test_redact_cut.sh     (RC_LIB=<path> tests another copy of the helper)
# Exit 0 when every case passes, 1 otherwise. Prints "RESULT: pass=N fail=M".
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
L="${RC_LIB:-$ROOT/scripts/release/redact_cut.sh}"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
# shellcheck source=scripts/release/redact_cut.sh
. "$L" || { echo "FAIL cannot source $L"; echo "RESULT: pass=0 fail=1"; exit 1; }
rc() { printf '%s' "$2" | rc_redact_cut "${3:-4000}"; }
# gone NAME INPUT NEEDLE...  : every needle is absent and "<redacted>" is present
gone() { local n="$1" in="$2" out; shift 2; out="$(rc x "$in")"
  local leak=""; for z in "$@"; do case "$out" in *"$z"*) leak="$leak $z" ;; esac; done
  if [ -n "$leak" ]; then bad "$n (leaked:$leak; output: $out)"
  elif case "$out" in *'<redacted>'*) false ;; *) true ;; esac; then bad "$n (no <redacted> marker; output: $out)"
  else ok "$n"; fi; }

# --- controls: text without a credential is untouched (negative needles) ---
chk "K1 plain text untouched" "$(rc x 'no url here ZZNEG')" 'no url here ZZNEG'
chk "K2 URL without userinfo or credential parameter untouched" "$(rc x "fatal: unable to access 'https://host.invalid/r/': Could not resolve host: host.invalid")" "fatal: unable to access 'https://host.invalid/r/': Could not resolve host: host.invalid"
chk "K3 scp-style git@host:path untouched" "$(rc x 'git@github.com:org/repo.git')" 'git@github.com:org/repo.git'
chk "K4 mail address untouched" "$(rc x 'mail user@host now')" 'mail user@host now'
chk "K5 non-credential query parameter untouched" "$(rc x 'https://h/r?page=2&sort=asc')" 'https://h/r?page=2&sort=asc'

# --- URL userinfo, any scheme, any byte in the password (H1, Q1, Q2, Q11) ---
gone "U1 basic userinfo" "fatal: 'https://u:ZZU1@h/r'" ZZU1
gone "U2 raw '/' in the password (git 2.53 prints it verbatim)" "fatal: unable to access 'https://u:ab/ZZU2@host.invalid/r/': URL rejected: Port number was not a decimal number" ZZU2
gone "U3 raw '@' in the password" "https://u:pa@ZZU3@h/r" ZZU3 pa@
gone "U4 raw space in the password" "fatal: 'https://u:ab ZZU4@h/r'" ZZU4
gone "U5 raw '?' and '#' in the password" "https://u:a?ZZU5a#ZZU5b@h/r" ZZU5a ZZU5b
gone "U6 raw quote in the password" "fatal: 'https://u:a'ZZU6@h/r'" ZZU6
gone "U7 percent-encoded password" "https://u:a%2FZZU7%40x@h/r" ZZU7
gone "U8 two URLs on one line" "a https://x:ZZU8a@h1/r b https://y:ZZU8b@h2/r" ZZU8a ZZU8b
gone "U9 colon in the user part" "https://ZZU9user:ZZU9pw@h/r" ZZU9user ZZU9pw
LONG="$(printf 'L%.0s' $(seq 1 300))"
gone "U10 userinfo longer than 64 bytes (300)" "https://u:ZZU10${LONG}@h/r" ZZU10 LLLLLLLLLL
gone "U11 ssh:// scheme" "ssh://u:ZZU11@host:22/r" ZZU11
gone "U12 git:// scheme" "git://u:ZZU12@host/r" ZZU12
gone "U13 ftp:// scheme" "ftp://u:ZZU13@host/r" ZZU13
gone "U14 svn+ssh:// scheme" "svn+ssh://u:ZZU14@host/r" ZZU14
gone "U15 http:// scheme" "http://u:ZZU15@127.0.0.1:9/none.git/" ZZU15
gone "U16 upper-case scheme" "HTTPS://u:ZZU16@h/r" ZZU16
gone "U17 user only, no password" "https://ZZU17@h/r" ZZU17
gone "U18 scheme-less user:password@host:path" "fatal: 'u:ZZU18@host:path'" ZZU18
chk "U19 the host part is kept" "$(rc x "x https://u:p@host.example/r y")" "x https://<redacted>@host.example/r y"
chk "U20 a path '@' after :// is over-redacted (by design: detail lost, never a secret)" "$(rc x 'see https://host/p@q')" 'see https://<redacted>@q'

# --- query / form parameters with a credential name, any case (H1, own mutants) ---
for p in access_token token private_token private-token key api_key apikey password passwd pwd secret client_secret sig signature auth X-Amz-Signature X-Amz-Credential X-Amz-Security-Token refresh_token id_token session jwt; do
  gone "Q-$p query value" "fatal: 'https://host.invalid/r?x=1&${p}=ZZQV$p&y=2'" "ZZQV$p"
done
gone "Q-upper Access_Token" "https://h/r?Access_Token=ZZQUP" ZZQUP
gone "Q-first parameter" "https://h/r?token=ZZQF" ZZQF
gone "Q-form outside a URL" "error: password=ZZQFORM rejected" ZZQFORM
gone "Q-fragment value" "https://h/r#access_token=ZZQFRAG" ZZQFRAG
chk "Q-other parameters kept" "$(rc x 'https://h/r?a=1&token=ZZX&b=2')" 'https://h/r?a=1&token=<redacted>&b=2'
gone "Q-two credential parameters on one line" "https://h/r?token=ZZQT1&x=1&secret=ZZQT2" ZZQT1 ZZQT2
gone "Q-two URLs each with a credential parameter" "a https://h1/r?token=ZZQU1 b https://h2/q?sig=ZZQU2" ZZQU1 ZZQU2

# --- header lines and bearer tokens (I-2: GIT_TRACE_CURL / curl -v shapes) ---
gone "A1 Authorization: Basic" "=> Send header: Authorization: Basic ZZA1" ZZA1
gone "A2 Authorization: Bearer" "> Authorization: Bearer ZZA2" ZZA2
gone "A3 authorization lower case" "authorization: token ZZA3" ZZA3
gone "A4 PRIVATE-TOKEN header" "> PRIVATE-TOKEN: ZZA4" ZZA4
gone "A5 X-Gitlab-Token header" "X-Gitlab-Token: ZZA5" ZZA5
gone "A6 X-Api-Key header" "X-Api-Key: ZZA6" ZZA6
gone "A7 Cookie header" "> Cookie: session=ZZA7" ZZA7
gone "A8 Proxy-Authorization header" "Proxy-Authorization: Basic ZZA8" ZZA8
gone "A9 bare Bearer token in prose" "server said: use Bearer ZZA9 next time" ZZA9

# --- well-known token shapes anywhere ---
gone "T1 GitHub classic token" "x ghp_ZZT1aaaaaaaaaaaaaaaaaaaaaaaaaaaa y" ZZT1
gone "T2 GitHub fine-grained token" "x github_pat_ZZT2aaaaaaaaaaaaaaaaaaaaaa y" ZZT2
gone "T3 GitLab token" "x glpat-ZZT3aaaaaaaaaaaaaaaaaa y" ZZT3

# --- locale, bytes, lines ---
out="$(printf 'https://u:\xe9ZZL1@h/r' | LC_ALL=C.UTF-8 rc_redact_cut 400)"
case "$out" in *ZZL1*) bad "L1 invalid UTF-8 byte under a UTF-8 caller locale (leaked: $out)" ;; *'<redacted>'*) ok "L1 invalid UTF-8 byte under a UTF-8 caller locale" ;; *) bad "L1 no marker ($out)" ;; esac
out="$(printf 'https://u:ZZ\000L2@h/r' | rc_redact_cut 400)"
case "$out" in *L2*) bad "L2 NUL byte in the password (leaked: $out)" ;; *'<redacted>'*) ok "L2 NUL byte in the password" ;; *) bad "L2 no marker ($out)" ;; esac
chk "L3 several lines each redacted" "$(printf 'a https://u:ZZ1@h/r\nb https://v:ZZ2@g/q\n' | rc_redact_cut 400 | tr '\n' '|')" "a https://<redacted>@h/r|b https://<redacted>@g/q|"
gone "L4 CRLF line end" "$(printf 'https://u:ZZL4@h/r\r')" ZZL4

# --- cut: redaction runs first, the byte budget holds, nothing past the budget is printed ---
chk "C1 redact first, then cut" "$(rc x 'https://SECRETUSER:SECRETPW@h/r' 12)" 'https://<red'
chk "C2 budget is exact" "$(printf 'y%.0s' $(seq 1 500) | rc_redact_cut 400 | wc -c | tr -d ' ')" 400
for off in 1990 1995 1998 2000 2003; do
  pad="$(printf 'p%.0s' $(seq 1 "$off"))"
  out="$(printf '%s https://u:ZZCUT%s@h/r' "$pad" "$off" | rc_redact_cut 2000)"
  case "$out" in *ZZCUT*|*ZZCU*|*ZZC*) bad "C3 '@' near the cut at offset $off (leaked)" ;; *) ok "C3 '@' near the cut at offset $off" ;; esac
done
big="$(printf 'q%.0s' $(seq 1 100000))"
out="$(printf '%s https://u:ZZBIG@h/r' "$big" | timeout 20 bash -c '. "$1"; rc_redact_cut 2000' _ "$L")"; brc=$?
[ "$brc" = 0 ] && ok "C4 a 100000-byte line is processed within 20 s" || bad "C4 a 100000-byte line timed out or failed (rc $brc)"
case "$out" in *ZZBIG*) bad "C5 secret at the end of a 100000-byte line (leaked)" ;; *) ok "C5 secret at the end of a 100000-byte line" ;; esac
chk "C6 a truncated flush says so" "$( { printf 'z%.0s' $(seq 1 50); printf '\n'; } | rc_redact_cut 10 mark | tail -n 1)" '(truncated: 41 more bytes not shown)'
chk "C7 an untruncated flush has no marker" "$(printf 'short\n' | rc_redact_cut 100 mark)" 'short'
chk "C8 empty input prints nothing" "$(printf '' | rc_redact_cut 100 mark | wc -c | tr -d ' ')" 0
printf 'abc' | rc_redact_cut 2>/dev/null >/dev/null; [ $? -ne 0 ] && ok "C9 a missing byte count is refused" || bad "C9 a missing byte count is refused"
printf 'abc' | rc_redact_cut 1x >/dev/null 2>&1; [ $? -ne 0 ] && ok "C10 a non-numeric byte count is refused" || bad "C10 a non-numeric byte count is refused"

# C11: the budget is in BYTES whatever the caller's locale (kills a helper that drops its own LC_ALL=C:
# under a UTF-8 locale gawk counts characters, so 400 two-byte characters would print 800 bytes)
if locale -a 2>/dev/null | grep -qiE '^c\.utf-?8$'; then
  n="$(printf '\303\251%.0s' $(seq 1 500) | LC_ALL=C.UTF-8 rc_redact_cut 400 | wc -c | tr -d ' ')"
  chk "C11 the byte budget holds under a UTF-8 caller locale" "$n" 400
else echo "SKIP C11 no C.UTF-8 locale on this host"; fi
# C12: no NUL byte reaches the output (kills a helper that keeps NUL bytes)
n="$(printf 'a\000b https://u:p\000q@h/r\n' | rc_redact_cut 400 | tr -dc '\000' | wc -c | tr -d ' ')"
chk "C12 NUL bytes are dropped from the output" "$n" 0

echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
