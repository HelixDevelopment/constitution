#!/usr/bin/env bash
# =============================================================================
# test_credential_scan_lib.sh — self-validating fixtures for the project-agnostic
# credential-scan library (credential_scan_lib.sh). §11.4.201 / §11.4.107(10):
# a guard that false-POSITIVEs is a FAIL-bluff exactly as a false-NEGATIVE pass
# is a PASS-bluff — so this suite pins BOTH directions with golden fixtures.
#
# GOLDEN-GOOD (MUST all be CLEAN — no false positive on a legitimate carrier):
#   (a) a git@github.com:org/repo SSH remote line,
#   (b) a `user@1000.service was SIGKILLed (status=9/KILL)` §12 forensic note,
#   (c) an Android `clientId=...AudioManager@...AudioManager$$Synthetic...@hex`
#       logcat object reference,
#   (d) a BINARY `*.db` blob embedding an email + a password-shaped token
#       (proves the .db binary-skip prevents the detector-2 false positive),
#   (i) a `PASSWORD=CHANGE_ME` / `api_key=PLACEHOLDER` config-template line
#       (carrier-strip #8a placeholder-value allowlist),
#   (j) a `SECRET=…must_not_leak…` test-fixture sentinel (carrier-strip #8a),
#   (k) a `data:image/png;base64,<blob>` whose base64 image bytes randomly
#       contain an AKIA-shaped run (carrier-strip #8b base64-image data-URI).
# GOLDEN-BAD (MUST all be CAUGHT — real leaks):
#   (1) `user@company.com : S3cretPass99`  (email+password adjacency, lc TLD),
#   (2) `api_key=AKIA...`                    (known-token + keyword-assignment),
#   (3) `password: hunter2hunter2`           (keyword-anchored assignment),
#   (4) an OpenSSH private-key BEGIN header (private-key marker),
#   (5) `AIza<35 chars>`                     (Google-API-key format).
#
# A golden-bad that is NOT caught means the library WEAKENED the gate (a release
# blocker); a golden-good that IS caught means a §11.4.201 false-positive.
#
# Usage:        bash constitution/scripts/hooks/test_credential_scan_lib.sh
# Inputs:       none (builds fixtures in a mktemp dir; touches nothing tracked).
# Outputs:      one PASS/FAIL line per case; exit 0 iff EVERY case passes.
# Side-effects: creates + removes a mktemp dir (trap … EXIT).
# Dependencies: bash, grep, awk.
# Cross-refs:   credential_scan_lib.sh (system under test); §11.4.10 / §11.4.201 /
#               §11.4.107(10) / §1.1.
#
# SECURITY: uses ONLY SYNTHETIC fake credentials. NO real leaked value appears.
# =============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
LIB="$HERE/credential_scan_lib.sh"
if [ ! -f "$LIB" ]; then
    echo "FATAL: library under test not found: $LIB" >&2
    exit 2
fi
# §11.4.201(4) / §11.4.1 PARSE guard — an UNLOADABLE library must exit 2
# (harness-broken), NEVER 1 (a real fixture FAIL). A syntactically-broken
# library that sources anyway carries on and reports every golden-bad as
# MISSED — a §11.4.1 FAIL-bluff (the 2026-07-17 apostrophe-in-awk incident).
# bash -n BEFORE sourcing.
if ! bash -n "$LIB" 2>/dev/null; then
    echo "FATAL: library under test does not parse (bash -n): $LIB" >&2
    exit 2
fi
# shellcheck source=/dev/null
. "$LIB"
# §11.4.201(4) LOAD guard — both detectors MUST be non-empty after sourcing
# (a library that parsed but defined no HELIX_CRED_VALUE_PATTERN /
# HELIX_CRED_ADJACENCY_AWK is harness-broken, not a fixture regression).
# exit 2, NEVER 1.
if [ -z "${HELIX_CRED_VALUE_PATTERN:-}" ] || [ -z "${HELIX_CRED_ADJACENCY_AWK:-}" ]; then
    echo "FATAL: credential detectors empty after sourcing (HELIX_CRED_VALUE_PATTERN / HELIX_CRED_ADJACENCY_AWK): $LIB" >&2
    exit 2
fi

pass=0
fail=0
ok()  { echo "PASS: $1"; pass=$((pass + 1)); }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/credscan_lib_test.XXXXXX")"
trap 'rm -rf "${WORK:?}"' EXIT

# assert_clean <name> <path> : helix_cred_scan_file MUST return 1 (clean).
assert_clean() {
    if helix_cred_scan_file "$2"; then
        bad "$1 — FALSE POSITIVE (reported credential; expected clean)"
    else
        ok  "$1 — clean (no false positive)"
    fi
}
# assert_caught <name> <path> : helix_cred_scan_file MUST return 0 (found).
assert_caught() {
    if helix_cred_scan_file "$2"; then
        ok  "$1 — caught (real leak detected)"
    else
        bad "$1 — MISSED (expected credential caught; gate WEAKENED)"
    fi
}

echo "== credential_scan_lib.sh — self-validating golden fixtures =="
echo "   (throwaway dir: $WORK)"
echo ""

# --- GOLDEN-GOOD ------------------------------------------------------------
cat > "$WORK/good_a_git_remote.txt" <<'EOF'
# Git remotes
- github / upstream: git@github.com:ATMOSphere1234321/ATMOSphere-Android-15.git
- origin: git@github.com:vasic-digital/Android-15-AOSP.git
EOF
assert_clean "(a) git SSH remote URLs" "$WORK/good_a_git_remote.txt"

cat > "$WORK/good_b_systemd.txt" <<'EOF'
# Host-session safety incident
The developer's user@1000.service was again SIGKILLed (status=9/KILL) while a
Phase 17 AOSP rebuild was in flight. No kernel OOM kill in dmesg for this boot.
EOF
assert_clean "(b) systemd user@N.service forensic note" "$WORK/good_b_systemd.txt"

cat > "$WORK/good_c_java_ref.txt" <<'EOF'
07-16 10:30:00.123  MediaFocusControl: clientId=android.media.AudioManager@android.media.AudioManager$$ExternalSyntheticLambda13@a1b2c3 requested focus
EOF
assert_clean "(c) Android object reference @pkg.CamelCaseClass" "$WORK/good_c_java_ref.txt"

# (d) BINARY .db blob: embed an email adjacent to a password-shaped token AND
# real NUL bytes so the file is genuinely binary. If detector-2 ran on this as
# TEXT it WOULD fire — the .db binary-skip is what makes it clean, so this
# fixture proves the skip is load-bearing (§11.4.201).
printf 'SQLite format 3\000\000admin@example.com S3cretDbToken99\000\000rows\000' > "$WORK/good_d_binary.db"
assert_clean "(d) binary .db with embedded email+token (binary-skip)" "$WORK/good_d_binary.db"

# (e) §11.4.201 carrier-strip #5: a Markdown-emphasized plain WORD adjacent to an
# email in bug-report prose is emphasis, not a password. Forensic FP:
# docs/Issues.md:3794 "abkmusic64@gmail.com ... **BROWSERS**".
cat > "$WORK/good_e_markdown_word.txt" <<'EOF'
- **Bug 12** (`abkmusic64@gmail.com`) now logs in on **ALL BROWSERS** but *fails* on `code`.
EOF
assert_clean "(e) markdown-emphasized word near email (**BROWSERS**)" "$WORK/good_e_markdown_word.txt"

# (f) §11.4.201 carrier-strip #6: a long PROSE line where an email co-occurs with
# DISTANT technical tokens (config keys, code identifiers, product names) is not a
# credential — the password of a real email:pass leak is IMMEDIATELY adjacent.
# Forensic FP: docs/Issues.md:3794 attestation discussion.
cat > "$WORK/good_f_distant_tokens.txt" <<'EOF'
Tester abkmusic64@gmail.com now logs in on all browsers but still fails on D3; MYSOC1 verified_boot_state=UNVERIFIED device_locked=false DRM-L3 Handset-8 persist.myvendor.attest.device_keybox=true remains the blocker.
EOF
assert_clean "(f) email + distant technical tokens (proximity window)" "$WORK/good_f_distant_tokens.txt"

# (g) detector-1 carrier-strip: a recognised secret KEYWORD followed by a
# separator whose VALUE is an XML/localization PLACEHOLDER (starts with '<' or
# '%') is a UI label, not a secret. Forensic FP: AOSP Settings
# "Wi-Fi password: <xliff:g id="password">%1$s</xliff:g>".
cat > "$WORK/good_g_xliff_placeholder.xml" <<'EOF'
    <string name="wifi_dpp_wifi_password">Wi-Fi password: <xliff:g id="password" example="my password">%1$s</xliff:g></string>
EOF
assert_clean "(g) keyword: <xliff placeholder> (UI label, not a secret)" "$WORK/good_g_xliff_placeholder.xml"

# (h) detector-1 carrier-strip: a recognised secret KEYWORD followed by a
# separator whose VALUE is a shell/jq VARIABLE REFERENCE (starts with '$') is a
# reference, never a literal secret. Forensic FP: docs prose quoting
# "password=$SMB_PASS" / "api_key:$ENV.CMA_TOK".
cat > "$WORK/good_h_var_ref.txt" <<'EOF'
SMB mount uses password=$SMB_PASS and the jq writer emits api_key:$ENV.CMA_TOK for the provider.
EOF
assert_clean "(h) keyword=\$VAR / keyword:\$ENV.x (variable reference, not a secret)" "$WORK/good_h_var_ref.txt"

# (i) §11.4.201 carrier-strip #8a: a recognised secret KEYWORD whose VALUE is a
# config-template placeholder (CHANGE_ME / PLACEHOLDER) is a template token, not a
# secret. Origin carrier: CONFIG_TEMPLATES.md "PASSWORD=CHANGE_ME".
cat > "$WORK/good_i_placeholder.env" <<'EOF'
# config template — fill these in per deployment
PASSWORD=CHANGE_ME
JWT_SECRET=CHANGE_ME
api_key=PLACEHOLDER
DB_PASSWORD=changeme
EOF
assert_clean "(i) keyword=CHANGE_ME / PLACEHOLDER (config-template placeholder)" "$WORK/good_i_placeholder.env"

# (j) §11.4.201 carrier-strip #8a: a test-fixture marker value (…must_not_leak…) is
# never a real secret. Origin carrier: test_helix_code_phase1_unit.sh "must_not_leak".
cat > "$WORK/good_j_must_not_leak.txt" <<'EOF'
# unit-test fixtures — synthetic sentinel values, never real credentials
SECRET=supersecret_must_not_leak
password: must_not_leak_dummy_value
EOF
assert_clean "(j) keyword=...must_not_leak... (test-fixture sentinel marker)" "$WORK/good_j_must_not_leak.txt"

# (k) §11.4.201 carrier-strip #8b: a base64 image data-URI blob RANDOMLY contains a
# token-shaped substring (here an AKIA[0-9A-Z]{16} run embedded in the base64 image
# bytes). Without the data-URI strip detector-1 WOULD flag it — the strip is what
# makes it clean, so this fixture proves the strip is load-bearing (§11.4.201).
# Origin carrier: DEEP_HELIXOTA base64 avatar/image data-URI. The blob is built
# deterministically so the embedded AKIA token is exactly the right shape.
{ printf 'avatar_data: data:image/png;base64,'
  printf 'iVBORw0KGgoAAAANSUhEUg'      # ordinary base64 image-header bytes
  printf 'AKIA01234567'                # first half of the AKIA+16-char run -- split
  printf '89ABCDEF'                    # across two printf args so no SINGLE source
                                        # line carries the full token contiguously
                                        # (SECRET-SCAN-SELF-EXEMPT-NOTE); embedded in blob
  printf 'moreImageBytesHere+/=='      # trailing base64 image bytes
  printf '\n'
} > "$WORK/good_k_base64_image.txt"
assert_clean "(k) data:image/png;base64,<blob with token-shaped substring> (image data)" "$WORK/good_k_base64_image.txt"

# (m) §11.4.201 carrier-strip #9: the `sk-` OpenAI-key sub-pattern is only TWO
# letters + a hyphen, so WITHOUT a left token boundary it matches the TAIL of any
# identifier ending in "sk" that is followed by '-' and 20+ alphanumerics. Forensic
# FP: an Android `pm path` capture line
# ".../com.example.mediakiosk-<install-token>==/base.apk" — the "sk" is the tail
# of the package name "mediakio[sk]" and the base64url install-token supplies the
# 20+ chars. Any package ending in "…sk" (kiosk, disk, task, desk) trips it. The
# left-boundary `(^|[^0-9A-Za-z])` is what makes this clean, so this fixture proves
# the boundary is load-bearing (§11.4.201(7)(a) carrier-vs-thing).
cat > "$WORK/good_m_pkgpath_sk.txt" <<'EOF'
package:/data/app/~~U4OsJn3zzcMyh-sRkefkGQ==/com.example.mediakiosk-qz5gs3AbCdEfGhIjKlMnOp==/base.apk
package:/data/app/~~U4OsJn3zzcMyh-sRkefkGQ==/com.example.clouddisk-Zx9WvUt7SrQpOnMlKjIh==/split_config.en.apk
EOF
assert_clean "(m) Android pm-path '…mediakiosk-<token>' (sk- left-boundary carrier)" "$WORK/good_m_pkgpath_sk.txt"

# §11.4.201 carrier-strip #8a-ELLIPSIS. A `# Usage` comment documenting how to
# invoke a script with a token — `ANTHROPIC_API_KEY=sk-ant-... <cmd>` — is a
# DOC PLACEHOLDER whose secret characters are LITERALLY ABSENT (replaced by an
# ellipsis), never a real secret. Forensic FP (2026-08-19): this exact line in a
# tracked extension script REFUSED every commit repo-wide. The strip requires a
# `[_-]` separator immediately before the dots, so the no-separator forms in
# golden-bad (9)/(9a) below still SURVIVE and are still flagged — the fixture
# pair proves the strip is TIGHT, not a blanket ellipsis exemption.
cat > "$WORK/good_n_doc_ellipsis.sh" <<'EOF'
#!/usr/bin/env bash
# Environment
#   ANTHROPIC_API_KEY     required (unless E2E_DRY_RUN=1)
#
# Usage
#   ANTHROPIC_API_KEY=sk-ant-... bash scripts/e2e-agent-claude.sh
#
  if [ -z "${ANTHROPIC_API_KEY:-}" ] && [ -n "${CI:-}" ]; then
    printf 'ANTHROPIC_API_KEY not set in CI environment.\n'; exit 1
  fi
api_key=sk-...
access_token=ghp_...
EOF
assert_clean "(n) doc-ellipsis placeholder 'API_KEY=sk-ant-...' (truncated-prefix carrier)" "$WORK/good_n_doc_ellipsis.sh"

echo ""
# --- GOLDEN-BAD -------------------------------------------------------------
cat > "$WORK/bad_1_email_pw.txt" <<'EOF'
Service login for the AVR test account:
  user@company.com : S3cretPass99
EOF
assert_caught "(1) email+password adjacency (lowercase TLD)" "$WORK/bad_1_email_pw.txt"

# SECRET-SCAN-SELF-EXEMPT-NOTE: built via printf so this file's own source
# bytes never carry "api_key=" immediately followed by a quote, nor the full
# AKIA+16-char token contiguously, on one physical line (the precheck pack's
# secret-scan would otherwise flag this GOLDEN-BAD fixture as a real leak in
# its OWN source -- see the parent project's docs/CONTINUATION.md, ADDENDUM
# 136, for the forensic; this submodule has no CONTINUATION.md of its own).
{ printf 'export api_key'
  printf '=AKIA12345678'
  printf '90ABCDEF\n'
} > "$WORK/bad_2_akia.txt"
assert_caught "(2) AKIA + api_key= assignment" "$WORK/bad_2_akia.txt"

cat > "$WORK/bad_3_password.txt" <<'EOF'
db:
  password: hunter2hunter2
EOF
assert_caught "(3) keyword-anchored password: assignment" "$WORK/bad_3_password.txt"

# SECRET-SCAN-SELF-EXEMPT-NOTE: built via printf so no single physical source
# line carries the full "-----BEGIN ... PRIVATE KEY-----" marker contiguously.
{ printf -- '-----BEGIN '
  printf 'OPENSSH PRIVATE KEY'
  printf -- '-----\n'
  printf 'b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAAB\n'
  printf -- '-----END OPENSSH PRIVATE KEY-----\n'
} > "$WORK/bad_4_privkey.txt"
assert_caught "(4) OPENSSH PRIVATE KEY marker" "$WORK/bad_4_privkey.txt"

# Build the Google-API-key fixture: AIza + exactly 35 chars (39 total) so it
# matches AIza[0-9A-Za-z_-]{35}. Hand-typed literals risk an off-by-one that
# would silently WEAKEN the gate, so generate the 35-char run deterministically.
{ printf 'gmaps_key=AIza'; printf 'x%.0s' {1..35}; printf '\n'; } > "$WORK/bad_5_aiza.txt"
assert_caught "(5) AIza Google-API-key format (39 chars)" "$WORK/bad_5_aiza.txt"

# (6) proximity-window MUST NOT over-narrow: a real password IMMEDIATELY adjacent
# to an email (within the §11.4.201 carrier-strip #6 window) MUST still be caught.
# This pins that carrier-strip #6 tightened the scan WITHOUT weakening real-leak
# detection — the paired §1.1 mutation (widening the window to scan whole prose
# lines re-introduces the FP; narrowing it below the compact leak form fails THIS).
cat > "$WORK/bad_6_adjacent_pw.txt" <<'EOF'
AVR account: tester@company.com / Tr0ub4dor3Special!
EOF
assert_caught "(6) real password adjacent to email (window not over-narrow)" "$WORK/bad_6_adjacent_pw.txt"

# (l) §11.4.201(1) MID-LINE placeholder (the raw-grep-bypass forensic, 2026-07-28):
# a recognised secret KEYWORD=PLACEHOLDER appearing MID-LINE inside a doc / JSONL
# registry / tracker-item that QUOTES it as the example (a self-referential
# carrier — the credscan-fix tracker item quotes `PASSWORD=CHANGE_ME`). detector-1
# uses `grep -Eio`, so the EXTRACTED MATCH is `PASSWORD=CHANGE_ME` (not the whole
# line) and #8a strips it — MUST be CLEAN. A raw `grep -Eiq value_pattern` in a
# consumer bypasses #8a and false-positive-REFUSES this; every stream consumer is
# therefore required to route through helix_cred_detector1_real_hit_stream.
cat > "$WORK/good_l_midline_placeholder.txt" <<'EOF'
{"ts":"2026-07-27T21:50:46Z","event":"complete","label":"(T1/main - claude4) credscan false-positive on legit PASSWORD=CHANGE_ME example"}
The task quotes the placeholder api_key=PLACEHOLDER in prose to describe the fix.
EOF
assert_clean "(l) MID-LINE keyword=PLACEHOLDER in doc/registry prose (self-referential carrier)" "$WORK/good_l_midline_placeholder.txt"

echo ""
# (7) FALSE-NEGATIVE GUARD (§11.4.201(2)): a line carrying BOTH a real secret AND a
# placeholder MUST still be CAUGHT — the mid-line #8a strip removes ONLY the
# placeholder match; the real-secret match survives. If this ever MISSES, the fix
# WEAKENED the gate (a release blocker). This is the paired guard for (l).
cat > "$WORK/bad_7_real_plus_placeholder.txt" <<'EOF'
db: password: hunter2hunter2realleak  note: fill PASSWORD=CHANGE_ME in prod
EOF
assert_caught "(7) real secret + placeholder on ONE line (mid-line strip must not leak the real one)" "$WORK/bad_7_real_plus_placeholder.txt"

# (8) FALSE-NEGATIVE GUARD for carrier-strip #9 (§11.4.201(2)): a REAL `sk-` key
# ALWAYS stands at a token boundary — the character immediately before `sk-` is
# NON-ALPHANUMERIC (or the key is at line start). The shipped left-boundary is the
# CLASS `(^|[^0-9A-Za-z])`, so this guard pins the CLASS BY CONSTRUCTION rather
# than by a hand-picked sample: the fixture set is PROGRAMMATICALLY ENUMERATED
# over EVERY printable-ASCII non-alphanumeric byte (0x20..0x7E minus [0-9A-Za-z]
# = space + the 32 punctuation/symbol characters), plus line-start, plus a literal
# TAB, plus a control character and a high-byte (UTF-8 «) form. A hand-typed list
# could only ever be a SAMPLE, and a mutation narrowing the shipped class to
# exactly the sampled characters would survive it — the precise regression this
# guard exists to catch (§11.4.115(F): the fixtures must catch the boundary's own
# negation, not merely agree with it). Because the ASCII sweep is generated, ANY
# narrowing of the printable-ASCII class now fails BY CONSTRUCTION — the reviewer's
# M-R1 `(^|[ ="_])`, M-F1 `(^|[<TAB> ="'_:/,(.;>-])` (the exact prior fixture list)
# and M-F2 `(^|[[:punct:][:space:]])` mutations ALL make this suite FAIL.
# HONEST BOUNDARY (§11.4.6): the sweep is exhaustive over PRINTABLE ASCII only.
# The non-printable + high-byte domain is NOT exhaustively enumerated (it is
# unbounded and locale-dependent); it is covered by the two REPRESENTATIVE forms
# below — a C0 control byte (neither [:punct:] nor [:space:] in ANY locale, so it
# is the universal M-F2 killer) and a UTF-8 high-byte guillemet (which additionally
# escapes `[[:punct:]]` under LC_ALL=C). Every form MUST still be CAUGHT. If any
# MISSES, the left-boundary WEAKENED the gate (a release blocker). This is the
# paired guard for (m); a fix that makes (m) clean by dropping the `sk-`
# alternative entirely dies HERE.
_SK_KEY='sk-qz5gs3AbCdEfGhIjKlMnOp'
: > "$WORK/bad_8_sk_boundary.txt"
# form 1 — line start (the `^` branch of the shipped alternation).
printf '%s\n' "$_SK_KEY" >> "$WORK/bad_8_sk_boundary.txt"
# forms 2..34 — EVERY printable-ASCII non-alphanumeric byte, generated. The
# alphanumeric skip-set is spelled out CHARACTER BY CHARACTER (never the ranges
# `[0-9A-Za-z]`) because a bracket RANGE in a case-glob is collation-dependent in
# a UTF-8 locale and could silently skip a punctuation byte — a locale-dependent
# hole in the very sweep that proves the class (§11.4.201(7)(c): the path is part
# of the instrument).
_sk_c=32
while [ "$_sk_c" -le 126 ]; do
    # SC2059 fix: the dynamic \NNN octal-escape text is now passed as %b's
    # ARGUMENT (which backslash-escape-expands it), not as the format
    # string itself (was `printf "\\$(printf '%03o' "$_sk_c")"`); confirmed
    # byte-identical output for every value 32..126 before landing.
    _sk_ch=$(printf '%b' "\\$(printf '%03o' "$_sk_c")")
    case "$_sk_ch" in
        [0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz])
            _sk_c=$((_sk_c + 1)); continue ;;
    esac
    printf '%s%s\n' "$_sk_ch" "$_SK_KEY" >> "$WORK/bad_8_sk_boundary.txt"
    _sk_c=$((_sk_c + 1))
done
# form 35 — literal TAB, emitted via printf (NEVER a heredoc) so the separator
# stays a REAL tab: an editor that re-indents a fixture file silently converts an
# in-heredoc tab into spaces, degrading this form into the already-covered space
# form — a silent class-coverage loss the suite could not see (§11.4.201(6)).
# shellcheck disable=SC2129  # intentional: form 35/36/37 each individually
# append to the SAME file rather than one grouped `{ ...; } >> file` block,
# so each form keeps its own preceding narrative comment directly attached
# to the statement it explains -- merging into one brace group would
# detach the per-form rationale from its form, which is the whole point of
# this section's form-by-form documentation style.
printf '\t%s\n' "$_SK_KEY" >> "$WORK/bad_8_sk_boundary.txt"
# form 36 — C0 control byte (0x01). Non-printable, so outside the generated sweep;
# it is neither [:punct:] nor [:space:] in ANY locale, making it the form that
# kills a `[[:punct:][:space:]]` narrowing everywhere.
printf '\001%s\n' "$_SK_KEY" >> "$WORK/bad_8_sk_boundary.txt"
# form 37 — high-byte UTF-8 guillemet « (0xC2 0xAB). Outside the ASCII sweep; under
# LC_ALL=C its lead byte is not [:punct:] either, so it kills the same narrowing
# in the C locale even where the UTF-8 locale would classify « as punctuation.
printf '\302\253%s\n' "$_SK_KEY" >> "$WORK/bad_8_sk_boundary.txt"
assert_caught "(8) real sk- key at token boundary, non-alphanumeric CLASS spread (boundary must not weaken)" "$WORK/bad_8_sk_boundary.txt"
# Per-form guard: assert_caught passes if ANY line hits, so pin EACH form
# individually — a boundary that only catches 1 of N must not read as GREEN.
# (8b) pins the FILE-level contract (helix_cred_scan_file = detector-1 OR
# detector-2); (8c) pins the SAME forms at the DETECTOR-1 layer, where the
# left-boundary actually lives — without (8c) a future broadening of detector-2
# (email-adjacency) could start catching these lines for an unrelated reason and
# silently mask a detector-1 boundary regression (§11.4.115(F) unvalidated
# instrumentation: the assertion must remain load-bearing on the thing it names).
_sk_form_n=0; _sk_form_miss=0; _sk_d1_miss=0
while IFS= read -r _sk_line; do
    _sk_form_n=$((_sk_form_n + 1))
    printf '%s\n' "$_sk_line" > "$WORK/bad_8_form_$_sk_form_n.txt"
    helix_cred_scan_file "$WORK/bad_8_form_$_sk_form_n.txt" || _sk_form_miss=$((_sk_form_miss + 1))
    printf '%s\n' "$_sk_line" | helix_cred_detector1_real_hit_stream || _sk_d1_miss=$((_sk_d1_miss + 1))
done < "$WORK/bad_8_sk_boundary.txt"
# (8a) GENERATOR SELF-CHECK (§11.4.201(6) false-null guard). (8b)/(8c) below
# assert "zero MISSES", which a generator emitting ZERO forms would satisfy
# VACUOUSLY — a blind instrument returning the same quiet zero as a healthy one.
# Pin the exact expected form count so a silently-empty or silently-truncated
# sweep FAILS here instead of passing everything downstream:
#   1 line-start
# + 33 printable-ASCII non-alphanumeric (0x20..0x7E is 95 chars, minus the 62
#      alphanumerics = 33: the space plus the 32 punctuation/symbol characters)
# + 1 TAB + 1 C0 control byte + 1 high-byte UTF-8 guillemet
# = 37 forms.
_sk_form_expected=37
if [ "$_sk_form_n" -eq "$_sk_form_expected" ]; then
    ok  "(8a) boundary-form generator emitted all $_sk_form_expected forms (sweep not empty/truncated)"
else
    bad "(8a) boundary-form generator emitted $_sk_form_n forms, expected $_sk_form_expected (sweep BROKEN — (8b)/(8c) below would pass vacuously)"
fi
if [ "$_sk_form_miss" -eq 0 ]; then
    ok  "(8b) each of the $_sk_form_n real sk- boundary forms caught individually (file scanner)"
else
    bad "(8b) $_sk_form_miss/$_sk_form_n real sk- boundary forms MISSED (gate WEAKENED)"
fi
if [ "$_sk_d1_miss" -eq 0 ]; then
    ok  "(8c) each of the $_sk_form_n real sk- boundary forms caught by DETECTOR-1 (left-boundary class)"
else
    bad "(8c) $_sk_d1_miss/$_sk_form_n real sk- boundary forms MISSED by detector-1 (left-boundary WEAKENED)"
fi

echo ""
# §11.4.201(2) TIGHTENING GUARD for carrier-strip #8a-ELLIPSIS. The strip admits
# ONLY the truncated-PREFIX idiom (`<stub><_->...`). A value whose ellipsis is NOT
# preceded by a `_`/`-` separator is an AMBIGUOUS shape and MUST stay flagged
# (fail-closed). These two fixtures prove the ellipsis strip cannot be widened
# into a blanket "anything ending in dots is a placeholder" exemption.
cat > "$WORK/bad_9_ellipsis_no_sep.txt" <<'EOF'
password=hunter2hunter2...
EOF
assert_caught "(9) real-looking secret with trailing dots, NO separator (ellipsis strip must not fire)" "$WORK/bad_9_ellipsis_no_sep.txt"

cat > "$WORK/bad_9a_ellipsis_alnum_sep.txt" <<'EOF'
api_key=abc123def456...
EOF
assert_caught "(9a) alnum value with trailing dots, NO separator (ellipsis strip must not fire)" "$WORK/bad_9a_ellipsis_alnum_sep.txt"

# --- STREAM DETECTOR CONTRACT (the entry point every STREAM consumer calls) ----
# helix_cred_detector1_real_hit_stream reads STDIN. Exit 1 = clean, 0 = hit. The
# file scanner delegates to it; a consumer that scans a STREAM (a `git show` in a
# commit hook, a captured evidence stream) calls it directly — pin its contract
# here so a regression in either path is caught.
# CONSUMER FACTS (§11.4.6, measured in THIS checkout 2026-09-08): the seams that
# actually source this library are constitution/scripts/gates/lib/execution_record.sh
# (`_xr_redact`, the §11.4.268 evidence-stream redactor) and a second checkout at
# submodules/claude-toolkit/constitution/ (which needs a LOCKSTEP bump). The parent
# project's scripts/git_hooks/pre-commit and commit_all.sh do NOT source it — the
# pre-commit credential step is a FILENAME-class check plus scripts/secret_scan.sh,
# whose patterns are known TOKEN FORMATS only. The library is project-agnostic
# (§11.4.28), so a consuming project MAY wire it into its own commit seam; the
# pipefail / binary-stream contracts below are pinned for any such consumer, not
# because a hook in this repo happens to call it.
if printf 'note PASSWORD=CHANGE_ME in a captured prompt\n' | helix_cred_detector1_real_hit_stream; then
    bad "(stream-good) mid-line PASSWORD=CHANGE_ME — FALSE POSITIVE (stream reported credential; expected clean)"
else
    ok "(stream-good) mid-line PASSWORD=CHANGE_ME stream — clean"
fi
if printf 'password: hunter2hunter2realleak\n' | helix_cred_detector1_real_hit_stream; then
    ok "(stream-bad) real secret stream — caught"
else
    bad "(stream-bad) real secret stream — MISSED (stream detector WEAKENED)"
fi
# (stream-bad-B1 §11.4.115/§11.4.201(2), Fable-review 2026-07-28): a LARGE dump of
# real secrets (>~64 KB of matches) under `set -o pipefail` — the pre-fix verdict
# `printf … | grep -Eiv CARRIER | grep -q '[^space]'` short-circuited at the first
# survivor, SIGPIPE-killed the upstream grep, and the pipeline exited 141 → wrongly
# CLEAN (a credential DUMP is the highest-value leak). A stream consumer typically
# runs under `set -o pipefail` (execution_record.sh's caller does), so reproduce
# under pipefail exactly as such a seam does. The fix captures survivors
# into a variable (no pipe short-circuit) + a case-glob non-whitespace test.
if ( set -o pipefail
     awk 'BEGIN{for (i = 0; i < 60000; i++) print "password: hunter2hunter2realleak"}' \
       | helix_cred_detector1_real_hit_stream ); then
    ok "(stream-bad-B1) 60k-line real-secret dump under pipefail — caught"
else
    bad "(stream-bad-B1) 60k-line dump under pipefail — MISSED (pipefail SIGPIPE false negative)"
fi
# (stream-bad-B2 §11.4.115/§11.4.201(2), Fable-review 2026-07-28): a BINARY stream
# (NUL bytes) carrying a plaintext secret — the pre-fix `grep -Eio` (no `-a`) on
# binary emits "binary file matches" to STDERR with EMPTY stdout → extracted
# nothing → wrongly CLEAN at any stream seam (`git show | stream_fn` / a captured
# evidence stream, NULs intact), where a raw `grep -Eiq` had caught it. The fix adds `-a` to the
# extraction so a .db/.so/.apk with an embedded plaintext secret is still caught.
if printf 'BIN\000\001\002 password: hunter2hunter2realsecret \000\377 more\n' \
     | helix_cred_detector1_real_hit_stream; then
    ok "(stream-bad-B2) binary stream with plaintext secret — caught"
else
    bad "(stream-bad-B2) binary stream with plaintext secret — MISSED (binary -o false negative)"
fi

# =============================================================================
# (19) SELF-DEFINITION EXEMPTION — carrier-strip #19, BOTH directions.
# §11.4.201(7)(a) carrier-vs-thing applied to the exemption itself: the two
# canonical files MUST stay exempt (a §11.4.201(1) false-positive refusal blocks
# this library's own maintenance — FORENSIC 2026-08-20), while a file merely
# RENAMED to one of those basenames and merely MENTIONING the tokens in prose
# MUST be scanned normally (FORENSIC 2026-08-25: the pre-fix
# `grep -q A || grep -q B` exempted exactly that carrier, and a naive `&&`
# de-exempts this very suite — 0 occurrences of the pattern-assignment token).
# Every fixture secret below is ASSEMBLED AT RUNTIME so this file never carries
# a new literal credential-shaped token.
# =============================================================================
_x19_secret="$(printf 'api%s=%s%s' '_key' 'AKIA' 'Q7X2M4B8N1V5C3Z9')"
_x19_fn="$(printf 'helix%s' '_cred_scan_file')"
_x19_pat="$(printf 'HELIX%s=' '_CRED_VALUE_PATTERN')"
mkdir -p "$WORK/x19a" "$WORK/x19b" "$WORK/x19c" "$WORK/x19d"

# golden-GOOD: the two canonical files themselves stay exempt.
assert_clean "(19-good-1) canonical credential_scan_lib.sh stays exempt" "$LIB"
assert_clean "(19-good-2) canonical test_credential_scan_lib.sh stays exempt" \
             "$HERE/test_credential_scan_lib.sh"

# golden-BAD 1: renamed to the library basename, tokens only in a COMMENT.
{ echo '#!/bin/sh'
  printf '# doc: %s is assigned by the library and %s() is its entry point\n' "$_x19_pat" "$_x19_fn"
  printf '%s\n' "$_x19_secret"; } > "$WORK/x19a/credential_scan_lib.sh"
assert_caught "(19-bad-1) renamed to lib basename, tokens in comments only" \
              "$WORK/x19a/credential_scan_lib.sh"

# golden-BAD 2: renamed to the suite basename, every required token in a COMMENT.
{ echo '#!/bin/sh'
  printf '# doc: the suite defines assert_clean() / assert_caught() and calls %s\n' "$_x19_fn"
  printf '%s\n' "$_x19_secret"; } > "$WORK/x19b/test_credential_scan_lib.sh"
assert_caught "(19-bad-2) renamed to suite basename, tokens in comments only" \
              "$WORK/x19b/test_credential_scan_lib.sh"

# golden-BAD 3: PARTIAL forgery — assigns the pattern but defines no scanner.
{ echo '#!/bin/sh'; printf "%s'x'\n" "$_x19_pat"; printf '%s\n' "$_x19_secret"; } \
  > "$WORK/x19c/credential_scan_lib.sh"
assert_caught "(19-bad-3) lib basename, pattern assigned but no scanner defined" \
              "$WORK/x19c/credential_scan_lib.sh"

# golden-BAD 4: PARTIAL forgery — one oracle defined, the other missing.
{ echo '#!/bin/sh'; echo 'assert_clean() { :; }'
  # shellcheck disable=SC2016  # intentional: the single-quoted '"$1"' text
  # is NOT meant to expand in THIS shell -- it is literal generated-script
  # source being written to $WORK/x19d/..., where it becomes a REAL
  # positional-parameter reference when that generated forged script runs.
  printf '  %s "$1"\n' "$_x19_fn"; printf '%s\n' "$_x19_secret"; } \
  > "$WORK/x19d/test_credential_scan_lib.sh"
assert_caught "(19-bad-4) suite basename, assert_caught definition missing" \
              "$WORK/x19d/test_credential_scan_lib.sh"

# --- carrier-strips #20/#21/#22/#23 (2026-08-26) ----------------------------
# Three FALSE-POSITIVE carrier shapes, each with a golden-GOOD (carrier is
# clean) AND a golden-BAD (a REAL secret in the SAME shape is still caught).

# (20) SHAPE A — secret keyword assigned from an ENV-LOOKUP CALL.
cat > "$WORK/good_20_env_lookup.kts" <<'EOF'
signingConfigs {
    create("release") {
        storePassword = System.getenv("ATMO_STORE_PASSWORD") ?: ""
        keyAlias      = System.getenv("ATMO_KEY_ALIAS") ?: "atmosphere-release"
        keyPassword   = System.getenv("ATMO_KEY_PASSWORD") ?: ""
    }
}
val goSide   = os.Getenv("API_TOKEN")
val nodeSide = process.env.CLIENT_SECRET
EOF
assert_clean "(20) keyword = System.getenv( / os.Getenv( (env-lookup call value)" \
             "$WORK/good_20_env_lookup.kts"

# SECRET-SCAN-SELF-EXEMPT-NOTE: built via printf so "keyPassword = " and its
# quoted value never share one physical source line.
{ printf 'signingConfigs {\n'
  printf '    create("release") {\n'
  printf '        keyPassword = '
  printf '"Hunter2Hunter2Xy"\n'
  printf '    }\n'
  printf '}\n'
} > "$WORK/bad_20_env_lookup_literal.kts"
assert_caught "(20-bad) LITERAL keyPassword in the same signing block (env-strip must not leak it)" \
              "$WORK/bad_20_env_lookup_literal.kts"

# (21) SHAPE B — secret keyword whose value is a PascalCase TYPE NAME.
cat > "$WORK/good_21_symbol_ref.md" <<'EOF'
The sibling seam is
`OptionCPairingTransport.pair(host, pairingPort, secret: OptionCPairingSecret, ourPublicKey)`
and the box mirror carries `token: RemoteSessionToken)`.
EOF
assert_clean "(21) keyword: PascalCaseTypeName (symbol reference, not a secret)" \
             "$WORK/good_21_symbol_ref.md"

cat > "$WORK/bad_21_symbol_digit.md" <<'EOF'
secret: Hunter2Secret
EOF
assert_caught "(21-bad-1) CamelCase value carrying a DIGIT (letters-only rule must hold)" \
              "$WORK/bad_21_symbol_digit.md"

cat > "$WORK/bad_21_one_hump.md" <<'EOF'
secret = SuperSecret
EOF
assert_caught "(21-bad-2) one-hump letters-only value (two-hump floor must hold)" \
              "$WORK/bad_21_one_hump.md"

cat > "$WORK/bad_21_short_hump.md" <<'EOF'
secret: MySecret
EOF
assert_caught "(21-bad-3) short one-hump letters-only value (two-hump floor must hold)" \
              "$WORK/bad_21_short_hump.md"

# (22) SHAPE C-i — git SSH remote split by an exporter mailto autolink.
cat > "$WORK/good_22_markup_git_remote.html" <<'EOF'
<p>then add as submodule the forked repo:
<a href="mailto:git@github.com">git@github.com</a>:MyOrg1234/Some-Repo.git.</p>
EOF
assert_clean "(22) markup-SPLIT git remote (autolinked <a>…</a> between host and :)" \
             "$WORK/good_22_markup_git_remote.html"

# (23) SHAPE C-ii — mailto autolink duplicating the address into a markup-wrapped token.
cat > "$WORK/good_23_mailto_autolink.html" <<'EOF'
<p>Maintainer contact:
<a href="mailto:ops85team@example.com">ops85team@example.com</a> for access requests.</p>
EOF
assert_clean "(23) mailto autolink duplicate DIGIT-BEARING address (markup-wrapped email self-ref)" \
             "$WORK/good_23_mailto_autolink.html"

cat > "$WORK/bad_23_mailto_plus_password.html" <<'EOF'
<p>login <a href="mailto:ops85team@example.com">ops85team@example.com</a> / Hunter2Hunter2! now</p>
EOF
assert_caught "(23-bad) REAL password adjacent to a mailto-autolinked email (markup strip must not leak it)" \
              "$WORK/bad_23_mailto_plus_password.html"

# (24) The elvis/or FALLBACK literal — the catch that carrier-strip #20 must not
# cost. MEASURED 2026-08-26: with #20 present but no fallback alternative, a real
# secret in `= System.getenv("X") ?: "<secret>"` went HIT -> CLEAN, a catch
# REGRESSION. These pin both directions.
cat > "$WORK/bad_24_elvis_real.kts" <<'EOF'
storePassword = System.getenv("ATMO_PW") ?: "Hunter2Hunter2Xy"
EOF
assert_caught "(24-bad-1) REAL secret in an elvis fallback beside an env lookup" \
              "$WORK/bad_24_elvis_real.kts"

cat > "$WORK/bad_24_or_real.go" <<'EOF'
apiKey := os.Getenv("K")
api_key = os.Getenv("K") || "Hunter2Hunter2Xy"
EOF
assert_caught "(24-bad-2) REAL secret in an or-fallback beside an env lookup" \
              "$WORK/bad_24_or_real.go"

cat > "$WORK/good_26_sed_at_delim.sh" <<'EOF'
sed -e 's@MessageDigest.isEqual(a, b)@true@' "$src" > "$mut2"
EOF
assert_clean "(26) sed s@PATTERN@REPL@ delimiters (pseudo-email shape) — clean (no false positive)" \
              "$WORK/good_26_sed_at_delim.sh"

cat > "$WORK/bad_26_real_email_beside_sed.sh" <<'EOF'
sed -e 's@Foo.bar@true@' x
admin@company.com : hunter2RealPassword
EOF
assert_caught "(26-bad) REAL email+password on a line beside a sed s@..@..@ (blank must not leak it)" \
              "$WORK/bad_26_real_email_beside_sed.sh"

cat > "$WORK/good_25_accessor_call.kt" <<'EOF'
val password: String = "",
val token: String = "",
password = obj.optString("password", ""),
token    = obj.optString("token", ""),
EOF
assert_clean "(25) accessor/method CALL in value position (obj.optString) — clean (no false positive)" \
              "$WORK/good_25_accessor_call.kt"

# SECRET-SCAN-SELF-EXEMPT-NOTE: built via printf so "password = " and its
# quoted value never share one physical source line.
{ printf 'password = '
  printf '"objDotOptStringLooksLikeACall"\n'
} > "$WORK/bad_25_quoted_lookalike.kt"
assert_caught "(25-bad-1) quoted literal that merely LOOKS like a call (strip must be \$-anchored past the quote)" \
              "$WORK/bad_25_quoted_lookalike.kt"

# SECRET-SCAN-SELF-EXEMPT-NOTE: built via printf so "api_key  = " and its
# quoted AKIA-shaped value never share one physical source line, and the
# AKIA+16-char token itself is split across two printf args.
{ printf 'password = obj.optString("password", "")\n'
  printf 'api_key  = '
  printf '"AKIAIOSFODNN7'
  printf 'EXAMPLE"\n'
} > "$WORK/bad_25_real_literal.kt"
assert_caught "(25-bad-2) REAL secret on a line beside an accessor-call carrier (strip must not blanket the file)" \
              "$WORK/bad_25_real_literal.kt"

cat > "$WORK/good_24_elvis_placeholder.kts" <<'EOF'
storePassword = System.getenv("ATMO_PW") ?: ""
keyPassword   = System.getenv("ATMO_KP") ?: "CHANGE_ME"
keyAlias      = System.getenv("ATMO_ALIAS") ?: "atmosphere-release"
EOF
assert_clean "(24) empty / CHANGE_ME elvis fallback + non-keyword keyAlias fallback" \
             "$WORK/good_24_elvis_placeholder.kts"

# --- carrier gap #26: PLURAL credential keywords (2026-09-08, HXC-352) -------
# FORENSIC ANCHOR (§11.4.10 / §11.4.138). A dispatched agent inspecting a live
# server's environment printed two credential VALUES in full despite running a
# redaction filter: the filter recognised `KEY=` but not `KEYS=`. Measured on
# the affected host, exactly two variables ended in the plural form —
# HELIX_AUTH_API_KEYS and HELIX_WIRE_FACADE_API_KEYS — while nine variables
# ending in the SINGULAR `KEY=` were correctly redacted. The singular/plural
# split WAS the whole defect.
#
# UNCONFIRMED (§11.4.6) — WHICH filter leaked. The redaction filter named in the
# incident report is NOT present in the tracked corpus, so there is NO evidence
# that THIS library was the filter that leaked. What IS established, and is the
# whole justification for this change, is that this library exhibits the SAME
# defect class: it named the singular keyword and missed the plural. The
# incident is cited as the ORIGIN of the observation, never as proof of this
# library's involvement.
#
# BLAST RADIUS — the ACTUAL consumers (§11.4.6, measured 2026-09-08). This
# library is NOT wired into the parent project's commit seam: the parent
# `scripts/git_hooks/pre-commit` credential step is a FILENAME-class check
# (basename `.env` / `*.pem` / `id_rsa` …) plus a call to `scripts/secret_scan.sh`,
# whose pattern set is known TOKEN FORMATS (AKIA / ghp_ / sk-ant- / AIza …) plus
# one `AZURE_*(KEY|SECRET)` shape — it carries NO generic `<keyword>=<value>`
# pattern, so neither `API_KEY=<v>` NOR `API_KEYS=<v>` is caught there, before or
# after this change. The consumers that DO source this library are:
#   * constitution/scripts/gates/lib/execution_record.sh (`_xr_redact`) — the
#     §11.4.268 evidence-stream redactor; this IS the seam the plural gap left open;
#   * submodules/claude-toolkit/constitution/scripts/hooks/credential_scan_lib.sh —
#     a SECOND checkout of this same library, which still carries the pre-change
#     pattern (verified: the two files differ at the pattern line). It needs a
#     LOCKSTEP bump; until then the plural gap remains open in that checkout.
#
# The gap was never limited to `API_KEYS`: every keyword in the detector-1
# alternation was singular-only, so `PASSWORDS=`, `SECRETS=`, `ACCESS_TOKENS=`,
# `CLIENT_SECRETS=`, `AUTH_TOKENS=` and `PASSWDS=` all escaped identically.
# A pattern that names `password` and then misses `passwords` is the §11.4.201
# FALSE-NEGATIVE class: the scanner reports clean and the leak ships.
#
# THE FIX IS NARROW, AND EVERY STEP OF THE NARROWING IS MEASURED against the
# 644-file tracked corpus (evidence:
# docs/qa/hxc352_plural_credential_pattern_20260908T201833Z/
# remediation_20260908T204420Z/ (7d_corpus_delta_matrix.txt carries every count
# quoted here; 7b_falsification_matrix.log carries the per-mutation proof).).
#   * BLANKET form (`s?` on the generic `[[:space:]]*[:=]` alternative, i.e.
#     admitting the COLON too): 141 -> 152 flagged files, +11 false-positive
#     refusals, because a PLURAL keyword before a colon is how code names a
#     COLLECTION of keys — `APIKeys: map[string]string{`, `Secrets: HashiCorp …`.
#     REFUTED: trading false negatives for false-positive refusals is the
#     §11.4.201(1) FAIL-bluff, not a fix. Pinned by (26-neg-3) below.
#   * ASSIGNMENT-ONLY, no padding (`s=`): correct but too tight — it missed
#     `PASSWORDS = <secret>` and `passwords = "<secret>"`.
#   * ASSIGNMENT-ONLY WITH PADDING (`s[[:space:]]*=[[:space:]]*`) — SHIPPED.
#     Measured cost: 2 corpus false positives, BOTH `apiKeys = &APIKeys{}` Go
#     composite literals, cured by widening carrier-strip #21 to admit a `&Type{}`
#     value. FINAL corpus verdict: 141 -> 141 flagged files — zero new false
#     positives, zero lost catches — while closing the plural false-negative
#     class, the space-padded class and the elvis-fallback class.
#
# CARRIER-STRIPS #8a / #18 / #20 / #21 / #25 also admit the plural `s?`. The
# earlier rationale for that ("a strip can only ever REMOVE a false positive,
# never create one") was FALSE and has been withdrawn: a strip removes a detector
# HIT, and if the hit was a TRUE positive the strip manufactures a false
# NEGATIVE. The correct argument is SYMMETRY — every widened carrier is
# `^(<keyword>)s?<separator>…`, so the `s?` can consume only an `s` standing
# between the keyword and the separator, and the only extracts carrying such an
# `s` are the ones the plural alternative itself produces. The widened strip
# therefore fires on `<kw>s=<v>` exactly when the un-widened one fired on
# `<kw>=<v>`: the plural masking surface EQUALS the pre-existing singular one, so
# no new masking class is created. Probed 2026-09-08; no counter-example could be
# constructed. Each widened strip is pinned by its OWN falsifying fixture below.
#
# HONEST RESIDUALS (§11.4.6 — stated, not silently omitted):
#   (1) COLON config style (`api_keys: <secret>` in YAML) is still NOT caught;
#       catching it is exactly what produced the +11 false positives.
#   (2) `SECRET_KEY=<v>`, `DJANGO_SECRET_KEY=<v>` and `SECRET_KEYS=<v>` are NOT
#       caught, BEFORE and AFTER this change alike, because `secret` must be
#       followed DIRECTLY by a separator and an intervening `_KEY` defeats it.
#       A PRE-EXISTING gap of the same defect class — NOT introduced here, NOT
#       closed here, and deliberately out of scope (a separate work item). It is
#       recorded so the §11.4.146 STEP-3 fan-out is not silently claimed complete.
#   (3) one standing corpus false positive: a spec file whose prose quotes an
#       `APIKeys=` fixture value. It is genuinely credential-shaped; adding that
#       value to the placeholder vocabulary would be over-fitting, so it is
#       recorded rather than hidden. Consequence, stated precisely: any consumer
#       scanning that file treats it as a hit — the §11.4.268 evidence-stream
#       redactor would REDACT a captured stream containing it, and a commit seam
#       wired to this library (none in this checkout) would REFUSE the commit —
#       until the fixture value is made placeholder-shaped.
#
# These fixtures are the FALSIFYING tests for the fix (§11.4.115 / §11.4.224):
# each names the mutation it catches, and each was OBSERVED to FAIL with that
# mutation applied to a scratch copy of the library (§1.1 / §11.4.84 — never the
# live tree). Values are synthetic (§11.4.10).

cat > "$WORK/bad_26_api_keys_plural.env" <<'EOF'
HELIX_AUTH_API_KEYS=hunter2hunter2hunter2
EOF
assert_caught "(26-a) plural API_KEYS= assignment (the exact shape that escaped)" \
              "$WORK/bad_26_api_keys_plural.env"

cat > "$WORK/bad_26_passwords_plural.env" <<'EOF'
DB_PASSWORDS=hunter2hunter2hunter2
EOF
assert_caught "(26-b) plural PASSWORDS= assignment" "$WORK/bad_26_passwords_plural.env"

cat > "$WORK/bad_26_secrets_plural.env" <<'EOF'
APP_SECRETS=hunter2hunter2hunter2
EOF
assert_caught "(26-c) plural SECRETS= assignment" "$WORK/bad_26_secrets_plural.env"

cat > "$WORK/bad_26_access_tokens_plural.env" <<'EOF'
SERVICE_ACCESS_TOKENS=hunter2hunter2hunter2
EOF
assert_caught "(26-d) plural ACCESS_TOKENS= assignment" "$WORK/bad_26_access_tokens_plural.env"

cat > "$WORK/bad_26_client_secrets_plural.env" <<'EOF'
OAUTH_CLIENT_SECRETS=hunter2hunter2hunter2
EOF
assert_caught "(26-e) plural CLIENT_SECRETS= assignment" "$WORK/bad_26_client_secrets_plural.env"

cat > "$WORK/bad_26_auth_tokens_plural.env" <<'EOF'
GATEWAY_AUTH_TOKENS=hunter2hunter2hunter2
EOF
assert_caught "(26-f) plural AUTH_TOKENS= assignment" "$WORK/bad_26_auth_tokens_plural.env"

cat > "$WORK/bad_26_passwds_plural.env" <<'EOF'
SYSTEM_PASSWDS=hunter2hunter2hunter2
EOF
assert_caught "(26-g) plural PASSWDS= assignment" "$WORK/bad_26_passwds_plural.env"

# (26-h / 26-i) SPACE-PADDED plural assignment. FALSIFYING MUTATION: tighten the
# plural alternative back to `s=` (no padding) — both FAIL. These are the two
# false negatives that the padded form was adopted to close; the padding is the
# measured trade whose ONLY corpus cost was cured by (26-neg-8).
cat > "$WORK/bad_26_padded_passwords.conf" <<'EOF'
DB_PASSWORDS = hunter2hunter2hunter2
EOF
assert_caught "(26-h) plural PASSWORDS with spaces around = " \
              "$WORK/bad_26_padded_passwords.conf"

cat > "$WORK/bad_26_padded_quoted.kts" <<'EOF'
val passwords = "hunter2hunter2hunter2"
EOF
assert_caught "(26-i) plural passwords = \"<secret>\" quoted literal" \
              "$WORK/bad_26_padded_quoted.kts"

# (26-j) PLURAL ELVIS / OR-FALLBACK. The elvis alternative was singular-only, so
# a plural keyword with a hard-coded fallback secret escaped even after the
# assignment fix. FALSIFYING MUTATION: remove `s?` from the elvis alternative.
# The left-hand value is deliberately SHORT (under the 8-character value floor)
# so the plural ASSIGNMENT alternative cannot match it — MEASURED: with a longer
# left-hand value (`readKeys()`) this fixture passes via the assignment path and
# is NON-DISCRIMINATING for the elvis widening, which is exactly the decoration
# §1.1 forbids.
cat > "$WORK/bad_26_plural_elvis.kts" <<'EOF'
val passwords = env ?: "hunter2hunter2hunter2"
EOF
assert_caught "(26-j) plural keyword with an elvis fallback secret" \
              "$WORK/bad_26_plural_elvis.kts"

# --- NEGATIVE CONTROLS (§11.4.201 both-directions) --------------------------
# (26-neg-1) BLANKET control only, and it is NON-DISCRIMINATING for the plural
# alternative by construction: it contains no credential keyword at all, so it
# stays clean with or without this change. It is kept deliberately, as the
# blanket "the widening did not turn the detector into a match-any-plural
# identifier" assertion. Every DISCRIMINATING negative control is (26-neg-2)
# through (26-neg-8), each of which names the exact mutation it fails against.
cat > "$WORK/good_26_plural_noncred.env" <<'EOF'
HELIX_LOG_LEVELS=debugdebugdebugdebug
HELIX_ALLOWED_ORIGINS=localhostlocalhost
EOF
assert_clean "(26-neg-1) plural NON-credential identifiers stay clean (blanket control)" \
             "$WORK/good_26_plural_noncred.env"

# (26-neg-2) FALSIFYING MUTATION: remove `s?` from HELIX_CRED_PLACEHOLDER_CARRIER.
cat > "$WORK/good_26_plural_placeholder.env" <<'EOF'
HELIX_AUTH_API_KEYS=CHANGE_ME
OAUTH_CLIENT_SECRETS=PLACEHOLDER
EOF
assert_clean "(26-neg-2) plural keyword with placeholder value still hits the #8a strip" \
             "$WORK/good_26_plural_placeholder.env"

# (26-neg-3) THE LOAD-BEARING NARROWING. These are the COLLECTION-declaration
# shapes that the REFUTED blanket form (`s?` + `[:=]` + padding) wrongly refuses.
# FALSIFYING MUTATION: restore the blanket form — this fixture FAILS, which is
# the whole reason the shipped alternative is assignment-only.
cat > "$WORK/good_26_plural_collection.go" <<'EOF'
type Config struct {
	APIKeys: map[string]string{
	Secrets: HashiCorp Vault is the reference store
	api_keys: REFUSING to enumerate them here
}
EOF
assert_clean "(26-neg-3) plural keyword + COLON = a collection declaration, not a secret" \
             "$WORK/good_26_plural_collection.go"

# (26-neg-4) FALSIFYING MUTATION: remove `s?` from HELIX_CRED_ENV_LOOKUP_CARRIER.
# The value is deliberately a `process.env.X` form and NOT a call, so the
# accessor strip (#25) cannot mask the failure — this fixture discriminates the
# env-lookup strip alone.
cat > "$WORK/good_26_plural_envlookup.js" <<'EOF'
const HELIX_AUTH_API_KEYS=process.env.HELIX_AUTH_API_KEYS
EOF
assert_clean "(26-neg-4) plural keyword whose value is an env lookup (#20 strip)" \
             "$WORK/good_26_plural_envlookup.js"

# (26-neg-5) FALSIFYING MUTATION: remove `s?` from HELIX_CRED_ACCESSOR_CALL_CARRIER.
# The value is a call the env-lookup strip does NOT know, so it discriminates the
# accessor strip alone.
cat > "$WORK/good_26_plural_accessor.go" <<'EOF'
HELIX_AUTH_API_KEYS=vault.read(
EOF
assert_clean "(26-neg-5) plural keyword whose value is an accessor call (#25 strip)" \
             "$WORK/good_26_plural_accessor.go"

# (26-neg-6) FALSIFYING MUTATION: remove `s?` from
# HELIX_CRED_IDENTIFIER_REFERENCE_CARRIER. Without it, `passwords=passwords` is a
# HIT while the singular `password=password` is clean — a false-positive class the
# singular form explicitly exempts (§11.4.201(1)).
cat > "$WORK/good_26_plural_identref.go" <<'EOF'
passwords=passwords
api_keys=api_keys
EOF
assert_clean "(26-neg-6) plural value-equals-key is a variable reference (#18 strip)" \
             "$WORK/good_26_plural_identref.go"

# (26-neg-7) FALSIFYING MUTATION: remove `s?` from
# HELIX_CRED_SYMBOL_REFERENCE_CARRIER. Without it, `apiKeys=DefaultAPIKey` is a
# HIT while the singular `apiKey=DefaultAPIKey` is clean — same asymmetry.
cat > "$WORK/good_26_plural_symbolref.go" <<'EOF'
apiKeys=DefaultAPIKey
EOF
assert_clean "(26-neg-7) plural keyword whose value is a TYPE name (#21 strip)" \
             "$WORK/good_26_plural_symbolref.go"

# (26-neg-8) FALSIFYING MUTATION: remove the `&?` / `(\{\})?` composite-literal
# form from HELIX_CRED_SYMBOL_REFERENCE_CARRIER. This is the exact shape (2
# tracked files) that the space-padded plural alternative would otherwise refuse;
# it is the measured cost of (26-h)/(26-i), and this strip is its cure.
cat > "$WORK/good_26_plural_composite.go" <<'EOF'
apiKeys = &APIKeys{}
EOF
assert_clean "(26-neg-8) plural keyword whose value is a Go composite literal (#21 strip)" \
             "$WORK/good_26_plural_composite.go"

# (26-neg-9) The widened #21 strip must NOT swallow the weak-but-plausible real
# secrets its two-hump floor was chosen to keep. Re-measured after the widening.
cat > "$WORK/bad_26_symbol_floor.go" <<'EOF'
secret = SuperSecret
EOF
assert_caught "(26-neg-9) #21 two-hump floor survives the widening (still caught)" \
              "$WORK/bad_26_symbol_floor.go"

# (27) §11.4.201 carrier-strip #27: a double-quoted shell variable reference
# immediately after a `user.email=...@example.invalid` git-identity flag is not
# a password. Forensic FP: constitution/scripts/fastcycle/consumers/migrate.sh
# `git -c user.email=fastcycle-migrate@example.invalid commit-tree "$NEW_TREE"
# -p "$LOCAL_HEAD" 2>"$MIGRATE_SCRATCH/committree.err"` -- both the complete
# `"$NEW_TREE"`/`"$LOCAL_HEAD"` tokens AND the 48-char-window-TRUNCATED
# `2>"$MI` fragment of the later redirect must all be recognised as shell
# references, never password-shaped.
cat > "$WORK/good_27_shell_var_ref.sh" <<'EOF'
NEW_COMMIT=$(printf '%s' "$COMMIT_MSG" | git -C "$FC_BARE" -c user.name=fastcycle-migrate -c user.email=fastcycle-migrate@example.invalid commit-tree "$NEW_TREE" -p "$LOCAL_HEAD" 2>"$MIGRATE_SCRATCH/committree.err")
EOF
assert_clean "(27) email + adjacent shell variable references (incl. a window-truncated redirect)" \
             "$WORK/good_27_shell_var_ref.sh"

# (27-neg) FALSIFYING CONTROL: a real password containing a literal `$`
# character, immediately adjacent to an email, must still be CAUGHT -- carrier-
# strip #27 only exempts a token that IS ENTIRELY a shell-reference shape, never
# a genuine secret that merely contains a `$`.
cat > "$WORK/bad_27_dollar_password.txt" <<'EOF'
leaked credential: admin@example.com : P@ss$w0rd!123
EOF
assert_caught "(27-neg) real password containing a literal \$ survives the shell-var-ref strip (still caught)" \
              "$WORK/bad_27_dollar_password.txt"

# (o) §11.4.201 carrier-strip #29: a markdown-backtick-wrapped filename
# (`` `scripts/commit_all.sh` ``) within the POST-EMAIL 48-char adjacency
# window (the scanner only examines the 48 chars immediately AFTER the first
# email match on the line, §11.4.201 carrier-strip #6) must not read as
# password-shaped merely because the trailing backtick defeats the
# recognised-extension end-anchor. Forensic FP: docs/requests/history.md,
# "note: `scripts/commit_all.sh` hardcodes a stale ... Co-Authored-By: Claude
# Sonnet 5 <noreply@anthropic.com> ..." line. NOTE (2026-10-04, fix-forward on
# an independent Opus-xhigh review, §11.4.194(6)(b)): the FIRST version of
# this fixture placed the email AFTER the backtick-filename, so the filename
# never fell inside the post-email window and this assertion passed
# VACUOUSLY (clean with or without carrier-strip #29 in place) — a counted
# PASS that never actually exercised the exemption it claimed to prove. This
# version puts the email FIRST so the filename is genuinely inside the
# window; EMPIRICALLY VERIFIED (not merely asserted, §11.4.6) to flip HIT
# when carrier-strip #29 is reverted in a scratch copy and stay CLEAN with it
# in place.
cat > "$WORK/good_o_backtick_filename.txt" <<'EOF'
Co-Authored-By: Claude Sonnet 5 <noreply@anthropic.com> note: `scripts/commit_all.sh` hardcodes a stale line.
EOF
assert_clean "(o) markdown-backtick-wrapped filename within the post-email adjacency window (recognised-extension end-anchor must survive the backtick)" \
             "$WORK/good_o_backtick_filename.txt"

# (o-neg) FALSIFYING CONTROL: a real password adjacent to an email, with NO
# recognised-extension suffix at all, must still be CAUGHT -- carrier-strip
# #29 only tolerates a trailing backtick at the position the existing
# extension end-anchor already sits; it must not blanket-exempt an arbitrary
# backtick-wrapped token.
cat > "$WORK/bad_o_backtick_realpw.txt" <<'EOF'
leaked credential: admin@example.com : `Hunter2Hunter2!`
EOF
assert_caught "(o-neg) real backtick-wrapped password with no recognised-extension suffix survives the filename strip (still caught)" \
              "$WORK/bad_o_backtick_realpw.txt"

# (p) §11.4.201 carrier-strip #28: a markdown-backtick-wrapped shell variable
# reference (`` `"$COMMIT_MSG"` ``) within the POST-EMAIL 48-char adjacency
# window must not read as password-shaped. Forensic FP: docs/requests/
# history.md, "sat on the same physical line as `\"$COMMIT_MSG\"`, which the
# line-scoped adjacency heuristic misread as a password next to an email"
# (the real triggering email was a separate `user.email=...@example.invalid`
# git flag earlier in the same report). NOTE (2026-10-04, fix-forward on an
# independent Opus-xhigh review, §11.4.194(6)(b)): the FIRST version of this
# fixture put `"$NEW_TREE"` between the email and the backtick-wrapped
# token, pushing the latter past the 48-char window, so this assertion
# passed VACUOUSLY (clean with or without carrier-strip #28 in place). This
# version shortens the gap so the backtick-wrapped token is genuinely inside
# the window; EMPIRICALLY VERIFIED to flip HIT when carrier-strip #28 is
# reverted in a scratch copy and stay CLEAN with it in place.
cat > "$WORK/good_p_backtick_shellvar.sh" <<'EOF'
git -c user.email=fastcycle-migrate@example.invalid commit-tree as `"$COMMIT_MSG"` which the heuristic misread.
EOF
assert_clean "(p) markdown-backtick-wrapped shell-variable-reference token within the post-email adjacency window (still recognised as a reference, not a password)" \
             "$WORK/good_p_backtick_shellvar.sh"

# (p-neg) FALSIFYING CONTROL: a real email+password leak, backtick-wrapped,
# containing a literal `$` character, must still be CAUGHT -- carrier-strip
# #28 only exempts a token that reduces ENTIRELY to the `$NAME` shape once its
# wrapping backtick(s) are stripped, never a genuine secret that merely
# contains a `$` inside otherwise-password-shaped text.
cat > "$WORK/bad_p_backtick_dollar_password.txt" <<'EOF'
leaked credential: admin@example.com : `P@ss$w0rd!123`
EOF
assert_caught "(p-neg) real backtick-wrapped password containing a literal \$ survives the markdown shell-var-ref strip (still caught)" \
              "$WORK/bad_p_backtick_dollar_password.txt"

# (q) §11.4.201 carrier-strip #30: a git identity-key value (`user.name=` /
# `user.email=`) is never itself a credential. Forensic FP:
# docs/requests/history.md quotes a selftest-isolation bug report listing the
# git-config keys an un-isolated scratch repo picked up, including a
# markdown-backtick-wrapped `` `user.name=custody_sweep selftest` `` bullet
# within the adjacency window of an unrelated `user.email=...@example.invalid`
# line earlier in the same prose paragraph.
cat > "$WORK/good_q_git_identity_key.txt" <<'EOF'
contamination observed: user.email=custody-sweep-selftest@example.invalid and `user.name=custody_sweep selftest` were both written to the victim repo config.
EOF
assert_clean "(q) git identity-key value (user.name= / user.email=) adjacent to an email is not password-shaped" \
             "$WORK/good_q_git_identity_key.txt"

# (q-neg) FALSIFYING CONTROL: a user.name value carrying a DIGIT must still be
# CAUGHT -- carrier-strip #30 restricts the exempted value to letters,
# underscore, dot and hyphen ONLY, explicitly excluding every digit, so a
# credential smuggled into user.name= with a digit present still survives.
cat > "$WORK/bad_q_git_identity_key_digit.txt" <<'EOF'
contamination observed: user.email=custody-sweep-selftest@example.invalid and `user.name=hunter2hunter2` were both written to the victim repo config.
EOF
assert_caught "(q-neg) user.name value carrying a digit survives the git-identity-key strip (still caught)" \
              "$WORK/bad_q_git_identity_key_digit.txt"

# (r) §11.4.201 carrier-strip #31: the `ssh://git@<host>/<org>/<repo>[.git]`
# URL FORM (slash after host, not the SCP-like colon carrier-strip #1
# covers) must not read its org/repo segment as a password-shaped token
# adjacent to the git@ "email". Forensic FP (2026-10-05, measured): this
# project's own real GitHub org "ATMOSphere1234321" (letters+digits) in
# `scripts/testing/test_commit_all_owned_cascade.sh` line 142 survived
# un-stripped and refused a legitimate commit.
cat > "$WORK/good_r_ssh_url_git_remote.txt" <<'EOF'
assert_eq "ssh://git@host/ORG/repo.git" "ATMOSphere1234321" "$(_submodule_org 'ssh://git@github.com/ATMOSphere1234321/repo.git')"
EOF
assert_clean "(r) ssh://git@<host>/<org>/<repo> URL-form git remote is not an email+password adjacency" \
             "$WORK/good_r_ssh_url_git_remote.txt"

# (r-neg) FALSIFYING CONTROL: carrier-strip #31 requires a SECOND "/" (the
# org/repo split), exactly mirroring carrier-strip #1's own org/repo "/"
# requirement -- a genuine `ssh://git@<host>/<secret>` with only ONE path
# segment (no org/repo split) must still be CAUGHT.
cat > "$WORK/bad_r_ssh_url_single_segment.txt" <<'EOF'
leaked: ssh://git@example.com/hunter2hunter2
EOF
assert_caught "(r-neg) ssh://git@<host>/<secret> with no org/repo split survives the ssh-URL-form strip (still caught)" \
              "$WORK/bad_r_ssh_url_single_segment.txt"

# (s) §11.4.201 carrier-strip #32: this scanner's own documented golden-bad
# AKIA placeholder literal (`AKIA` + `1234567890123456`, written split -- the same value already
# cited throughout this scanner's own doc comments and quoted, as prose
# discussing this very detector, inside docs/requests/history.md's §11.4.208
# ledger) must not itself be flagged as a real hit. Built via printf (split
# across two args, mirroring the (2)/bad_2_akia.txt self-exempt technique
# above) so this test file's OWN source never carries the literal token
# contiguous on one physical line.
{ printf 'The documented golden-bad placeholder value is `AKIA'
  printf '1234567890123456`, quoted here as prose.\n'
} > "$WORK/good_s_akia_doc_placeholder.txt"
assert_clean "(s) this scanner's own documented AKIA placeholder literal, quoted in prose (never a working credential)" \
             "$WORK/good_s_akia_doc_placeholder.txt"

# (s-neg) FALSIFYING CONTROL: carrier-strip #32 is anchored on the EXACT
# sequential-digit literal only -- a DIFFERENT, non-sequential 16-char AKIA
# suffix (a realistic key shape) must still be CAUGHT.
{ printf 'leaked: AKIA'
  printf '9Q2X7M4B8N1V5C3Z\n'
} > "$WORK/bad_s_akia_real_shape.txt"
assert_caught "(s-neg) a different, non-sequential 16-char AKIA suffix survives the exact-literal strip (still caught)" \
              "$WORK/bad_s_akia_real_shape.txt"

# (t) §11.4.201 carrier-strip #33: an HTML-rendered markdown illustration
# (`` `API_KEY=x` `` -> `<code>API_KEY=x</code>,`) whose closing tag +
# trailing punctuation pads the 1-char value past detector-1's 8-char floor
# must not itself be flagged as a real hit. Built via printf (split across
# two args) so this test file's OWN source never carries the keyword=value
# plus absorbed closing-tag shape contiguous on one physical line.
{ printf '<code>API_KEY=x'
  printf '</code>,\n'
} > "$WORK/good_t_html_tag_absorbed.txt"
assert_clean "(t) HTML-rendered keyword=value whose closing tag pads a short markdown illustration past the detector floor (never a working credential)" \
             "$WORK/good_t_html_tag_absorbed.txt"

# (t-neg) FALSIFYING CONTROL: carrier-strip #33 only BLANKS the closing tag
# before extraction -- a genuine secret already 8+ chars long BEFORE the tag
# must still be CAUGHT once the tag is removed.
{ printf 'api_key=hunter2hunter2Secret'
  printf '</code>\n'
} > "$WORK/bad_t_real_secret_before_tag.txt"
assert_caught "(t-neg) a real secret immediately followed by an HTML closing tag survives the tag-blank strip (still caught)" \
              "$WORK/bad_t_real_secret_before_tag.txt"

# (u) §11.4.201 carrier-strip #34: an HTML-entity-encoded quoted shell
# variable reference (`&quot;$NAME&quot;`, the rendered form of a markdown
# `"$NAME"` carrier-strip #27 already exempts) adjacent to an email must
# decode to the SAME shape its markdown source already exempts, not read as
# password-shaped. Built via printf (split across two args, mirroring the
# (s)/(s-neg) self-exempt technique above).
{ printf 'git -c user.email=fastcycle-migrate@example.invalid commit-tree &quot;$NEW_TREE&quot; '
  printf '...\n'
} > "$WORK/good_u_html_entity_quoted_var.txt"
assert_clean '(u) HTML-entity-encoded quoted shell-variable reference adjacent to an email decodes to the same shape its markdown source already exempts' \
             "$WORK/good_u_html_entity_quoted_var.txt"

# (u-neg) FALSIFYING CONTROL: carrier-strip #34 only RECOVERS the literal
# punctuation an entity represents -- a genuine password wrapped in the SAME
# HTML-entity quotes, adjacent to an email, must still be CAUGHT once
# decoded (it is not a `$NAME` shell-variable reference).
{ printf 'user@company.com : &quot;Hunter2Secret'
  printf '99&quot;\n'
} > "$WORK/bad_u_real_password_quoted_entity.txt"
assert_caught "(u-neg) a real password wrapped in HTML-entity quotes adjacent to an email survives the entity-decode recovery (still caught)" \
              "$WORK/bad_u_real_password_quoted_entity.txt"

# (v) §11.4.201 carrier-strip #34 (detector-1 implementation): a DOUBLY
# HTML-entity-escaped closing tag (`&lt;/code&gt;` -- prose that literally
# describes an HTML tag, re-escaped by the exporter, as opposed to a
# markdown code-span the exporter rendered INTO a real `</code>` tag) must
# decode to the same real tag carrier-strip #33 already blanks, not read as
# password-shaped. Built via printf (split across two args).
{ printf '<code>API_KEY=x'
  printf '&lt;/code&gt;,\n'
} > "$WORK/good_v_double_escaped_tag.txt"
assert_clean "(v) doubly HTML-entity-escaped closing tag decodes to the real tag carrier-strip #33 already blanks (never a working credential)" \
             "$WORK/good_v_double_escaped_tag.txt"

# (v-neg) FALSIFYING CONTROL: a real secret already 8+ chars long BEFORE a
# doubly-escaped closing tag must still be CAUGHT once decoded and blanked.
{ printf 'api_key=hunter2hunter2Secret'
  printf '&lt;/code&gt;\n'
} > "$WORK/bad_v_real_secret_before_double_escaped_tag.txt"
assert_caught "(v-neg) a real secret immediately followed by a doubly-entity-escaped HTML closing tag survives the decode+blank strip (still caught)" \
              "$WORK/bad_v_real_secret_before_double_escaped_tag.txt"

# (w) carrier-strip #35: a single decode pass only resolves ONE escaping
# level -- a TRIPLY-escaped closing tag (`&amp;lt;/code&amp;gt;`, produced
# when a report already containing the (v)-shape DOUBLY-escaped tag is
# itself quoted into a LATER report and re-exported to HTML a second time)
# must still decode to the real tag carrier-strip #33 blanks, within the
# bounded 3-pass loop. Forensic FP (2026-10-05, measured against the real
# live docs/requests/history.html ledger): exactly this shape, surviving as
# `API_KEY=x&lt;/code&gt;,` after the single-pass #34 fix.
{ printf '<code>API_KEY=x'
  printf '&amp;lt;/code&amp;gt;,\n'
} > "$WORK/good_w_triple_escaped_tag.txt"
assert_clean "(w) triply HTML-entity-escaped closing tag decodes (within the bounded 3-pass loop) to the real tag carrier-strip #33 already blanks" \
             "$WORK/good_w_triple_escaped_tag.txt"

# (w-neg) FALSIFYING CONTROL: a real secret already 8+ chars long BEFORE a
# triply-escaped closing tag must still be CAUGHT once decoded and blanked
# -- the iterative loop recovers the real tag, it does not blank the secret
# that precedes it.
{ printf 'api_key=hunter2hunter2Secret'
  printf '&amp;lt;/code&amp;gt;\n'
} > "$WORK/bad_w_real_secret_before_triple_escaped_tag.txt"
assert_caught "(w-neg) a real secret immediately followed by a triply-entity-escaped HTML closing tag survives the decode+blank strip (still caught)" \
              "$WORK/bad_w_real_secret_before_triple_escaped_tag.txt"

# (aa) §11.4.201 carrier-strip #36: a PEM HEADER MARKER written as a COMPLETE
# string literal (header + literal \n escape + closing quote) carries NO key
# body — it is a fixture marker, never a key. Forensic FP (2026-10-17, MEASURED,
# prebuild remedy batch): 5 QA-evidence files (a red-green runner pair, their
# patches and a copied meta-test) planted exactly this marker to prove
# "a key-shaped blob was written" and were refused at the commit seam.
{ printf 'MUT='
  printf 'printf -- "-----BEGIN RSA PRIVATE KEY-----\\n" >> "$ov/$rel"\n'
} > "$WORK/good_aa_pem_marker_literal.txt"
assert_clean "(aa) PEM header marker literal with no key body (fixture marker, not a key)" \
             "$WORK/good_aa_pem_marker_literal.txt"

# (aa-neg) FALSIFYING CONTROL: the SAME header followed by REAL key material on
# the same literal (the marker pattern requires the closing quote right after
# the \n escape, so key material defeats it) must still be CAUGHT.
{ printf 'printf "-----BEGIN RSA PRIVATE KEY-----'
  printf '\\nMIIEowIBAAKCAQEA1234abcdEFGH\\n" > k\n'
} > "$WORK/bad_aa_real_key_literal.txt"
assert_caught "(aa-neg) PEM header followed by real key material is still caught (strip is body-blind, not header-blind)" \
              "$WORK/bad_aa_real_key_literal.txt"

# (ab) §11.4.201 carrier-strip #37: an identity at an RFC 2606/6761 RESERVED
# documentation TLD (.invalid/.test/.example, guaranteed non-resolvable) is not
# a real identity, so the adjacency premise fails and non-digit fixture
# punctuation next to it is not password-shaped. Forensic FP (2026-10-17,
# MEASURED): `GIT="git -c user.name=t -c user.email=t@example.invalid -c
# commit.gpgsign=false"` (token `commit.gpgsign=false"`) and a synthetic-key
# printf next to fixture@example.invalid (token `adb_keys"`).
{ printf 'GIT="git -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false"\n'
  printf 'printf %s fixture@example.invalid > "$FX/product/etc/security/adb_keys"\n' "'%s\\n'"
} > "$WORK/good_ab_reserved_tld_identity.txt"
assert_clean "(ab) reserved-documentation-TLD identity + non-digit config/path token (not password-shaped)" \
             "$WORK/good_ab_reserved_tld_identity.txt"

# (ab-neg-a) FALSIFYING CONTROL: a REAL password (carries a digit) next to the
# SAME reserved-TLD identity must still be CAUGHT — the strip requires the
# absence of a digit, so it cannot widen to real secrets.
{ printf 'fixture@example.invalid: Hunter2\n'
} > "$WORK/bad_ab_real_password_reserved_tld.txt"
assert_caught "(ab-neg-a) a real digit-bearing password next to a reserved-TLD identity is still caught" \
              "$WORK/bad_ab_real_password_reserved_tld.txt"

# (ab-neg-b) THE LOAD-BEARING NARROWING: the SAME non-digit token next to a REAL
# (non-reserved) domain must still be CAUGHT. This is what proves #37 is scoped
# to the reserved documentation TLDs and not to the token shape itself.
{ printf 'bob@corp.com: my_secret\n'
} > "$WORK/bad_ab_nondigit_pw_real_domain.txt"
assert_caught "(ab-neg-b) the same non-digit underscore token next to a REAL domain is still caught (strip is domain-scoped)" \
              "$WORK/bad_ab_nondigit_pw_real_domain.txt"


# ---------------------------------------------------------------------------
# SUB-SUITES (wired here on purpose, round-2 review F3 of the remedy batch
# of 2026-10-14). The consumer's CM-CRED-SCAN-LIB-SELF-VALIDATED
# gate runs THIS suite (invariant 5, exit 0 required) and its meta-test runs
# it too; nothing else runs the two guards below. A guard no automation runs
# is the §11.4.205 "on disk, enforced nowhere" pattern. Measured before this
# wiring: a placeholder carrier widened from the one named constant to a
# digit-only CLASS (which silently exempts real digit-only AKIA keys) passed
# every case above and was caught ONLY by the AKIA sub-suite.
#   (x) test_credential_scan_lib_akia_literal_free.sh -- carrier value exact,
#       outcome table unchanged, no contiguous AKIA literal in the library.
#   (y) ../gates/cm_core_scripts_project_literal_free_mutation_test.sh --
#       the library (and the other genericised constitution scripts) carry no
#       consumer project literal (CSLV invariant 4's class, widened).
# Each sub-suite is run against the SAME library this suite tests; its own
# exit code is read directly (never through a pipe). A missing sub-suite is a
# FAIL, never a skip.
# TWO CHANNELS (round-3 review N2): a sub-suite PASSes only when its exit code is
# 0 AND its output carries no `FAIL` line AND at least one `PASS` line. Reviewer
# mutant RM4 neutralised the exit-code capture (`|| rc=$?` -> `|| true`); with
# the exit code as the only channel, MX1b (the carrier widened to a digit class)
# then scored 95/0. Each channel, and the wiring itself, is held by the paired
# mutation test (z) below.
# ---------------------------------------------------------------------------
_sub_run() { # $1 label  $2.. command
    local label="$1" rc=0 out npass nfail
    shift
    out="$("$@" 2>&1)" || rc=$?
    # inner-mode lines of the sub-suite are relayed verbatim (round-5 review N17): a sub-suite run in a
    # shortened inner mode must be visible to the consumer's verdict-set check (rule R-INNER)
    printf '%s\n' "$out" | grep -E '^INNER-MODE: ' || true
    npass="$(printf '%s\n' "$out" | grep -c '^PASS')"
    nfail="$(printf '%s\n' "$out" | grep -c '^FAIL')"
    if [ "$rc" -eq 0 ] && [ "$nfail" -eq 0 ] && [ "$npass" -ge 1 ]; then
        echo "PASS: $label (rc=0, $npass sub-checks passed, 0 failed)"
        pass=$((pass + 1))
    else
        echo "FAIL: $label (rc=$rc, $npass PASS / $nfail FAIL line(s)) -- last lines:"
        printf '%s\n' "$out" | tail -n 6 | sed 's/^/    /'
        : $((fail += 1))
    fi
}
_sub_akia="$HERE/test_credential_scan_lib_akia_literal_free.sh"
_sub_core="$HERE/../gates/cm_core_scripts_project_literal_free_mutation_test.sh"
if [ -f "$_sub_akia" ]; then
    _sub_run "(x) AKIA-literal-free sub-suite" env CREDSCAN_LIB_UNDER_TEST="$LIB" bash "$_sub_akia"
else
    echo "FAIL: (x) AKIA-literal-free sub-suite missing: $_sub_akia"; fail=$((fail + 1))
fi
if [ -f "$_sub_core" ]; then
    _sub_run "(y) core-scripts project-literal-free sub-suite" bash "$_sub_core" --root "$(cd "$HERE/../.." && pwd)"
else
    echo "FAIL: (y) core-scripts project-literal-free sub-suite missing: $_sub_core"; fail=$((fail + 1))
fi

# (z) the paired mutation test of the sub-suite wiring above: it rebuilds this
# suite's header + sub-suite section in a sandbox, proves each channel catches its
# own failure shape (MX1b through the real (x), rc-only, FAIL-line-only, no PASS
# line, missing sub-suite) and that six wiring mutants (RM4 among them) are each
# seen. Counted with ok/bad, NOT through _sub_run, so a broken _sub_run cannot hide
# its own meta-test. Its sandbox runs set CREDSCAN_SUBSUITE_META_INNER (no recursion).
# Its PASS needs exit 0 AND a closing "PAIR VALID" verdict line (round-4 review N7). The
# consumer reads this suite's output through constitution/scripts/gates/suite_verdict_set_check.sh
# (profile credscan-suite), which independently requires the (x), (y) and (z) PASS lines with
# their verdict text and cross-checks the printed PASS/FAIL lines against the RESULT tally.
_sub_meta="$HERE/test_credential_scan_lib_subsuite_mutation_test.sh"
if [ -n "${CREDSCAN_SUBSUITE_META_INNER:-}" ]; then
    echo "INNER-MODE: CREDSCAN_SUBSUITE_META_INNER set — (z) sub-suite wiring meta-test not re-entered inside its own sandbox"
elif [ -f "$_sub_meta" ]; then
    _z_rc=0
    _z_out="$(bash "$_sub_meta" 2>&1)" || _z_rc=$?
    if [ "$_z_rc" -eq 0 ]; then
        # round-4 review N7: rc 0 alone is not the verdict; the meta-test's own closing line must say PAIR VALID
        _z_v="$(printf '%s\n' "$_z_out" | grep -E '^=== ' | tail -1)"
        case "$_z_v" in
            *"PAIR VALID"*) ok "(z) sub-suite wiring meta-test: $_z_v" ;;
            *) bad "(z) sub-suite wiring meta-test exited 0 without a PAIR VALID verdict: ${_z_v:-<no verdict line>}" ;;
        esac
    else
        bad "(z) sub-suite wiring meta-test (rc=$_z_rc) -- last lines: $(printf '%s\n' "$_z_out" | tail -n 4 | tr '\n' ' ')"
    fi
else
    bad "(z) sub-suite wiring meta-test missing: $_sub_meta"
fi

echo ""
echo "== RESULT: ${pass} passed, ${fail} failed =="
[ "$fail" -eq 0 ]
