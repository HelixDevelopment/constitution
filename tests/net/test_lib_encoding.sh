#!/bin/sh
# tests/net/test_lib_encoding.sh -- unit tests for scripts/net/lib_encoding.sh
# (CON-646: HTTP/3 + Brotli transport power features).
#
# What this proves, and why each case exists
# ------------------------------------------
# The library's whole job is to decide what to ADVERTISE and what FLAG to emit.
# Both decisions are security/correctness-relevant, not cosmetic:
#   * advertising a coding the local client cannot DECODE corrupts the body
#     (a 200 that the caller cannot read is worse than no compression);
#   * emitting --http3 on a curl without HTTP3 is a hard usage error that turns
#     a working request into a failure caused only by an optimisation.
# So the cases below drive the functions with REAL `curl -V` output captured
# from this host and with synthetic Features lines, and assert the exact value.
#
#   L1  helix_curl_features parses the real Features line            -> non-empty
#   L2  helix_curl_has brotli on the real curl (measured: yes)        -> 0
#   L3  helix_curl_has http3 on the real curl (measured: NO)          -> 1
#   L4  helix_h3_available mirrors the real curl                      -> 1 here
#   L5  helix_h3_flags auto on a curl WITHOUT http3 emits NOTHING     -> empty
#       (the load-bearing degradation rule: never an illegal flag)
#   L6  helix_h3_flags off always emits nothing, even with http3      -> empty
#   L7  helix_h3_flags force emits --http3 regardless (measure only)  -> --http3
#   L8  helix_encoding_usable br follows Features, not the banner     -> 0/1
#   L9  helix_accept_encoding omits an undecodable coding             -> no "br"
#   L10 helix_accept_encoding with everything suppressed              -> identity
#   L11 HELIX_ENC_DISABLE suppresses exactly one coding               -> br gone
#   L12 helix_accept_encoding prefers br, then zstd, then gzip        -> ordered
#   L13 an unknown HELIX_H3_MODE is a usage error, not a silent pass  -> 2
#   L14 helix_encoding_usable ignores case                            -> 0
#   L15 a curl with HTTP3 in Features DOES get --http3                -> --http3
#   L16 stream order is stable across 3 runs (determinism, §11.4.50)  -> identical
#
# Cases 7, 9, 10, 11, 15 use a FAKE curl whose `-V` prints a chosen Features
# line, so the assertions do not depend on what this host happens to ship.
# That is a fixture INPUT to the real library, not a mocked library (§11.4.289
# C3): the code under test is the unmodified shipped file.
#
# Usage: sh tests/net/test_lib_encoding.sh [<lib>]
# Exit:  0 all passed; 1 a case failed; 2 setup error.
#
# Cross-references: scripts/net/lib_encoding.sh, docs/scripts/lib_encoding.md,
#                   §11.4.50 (determinism N=3), §11.4.6, §11.4.289, §11.4.291.
# Last verified: 2026-12-04
set -u

HERE=$(cd "$(dirname "$0")" && pwd -P) || exit 2
ROOT=$(cd "$HERE/../.." && pwd -P) || exit 2
LIB=${1:-$ROOT/scripts/net/lib_encoding.sh}
[ -f "$LIB" ] || { echo "FATAL: library not found: $LIB" >&2; exit 2; }
command -v curl >/dev/null 2>&1 || { echo "FATAL: curl not on PATH" >&2; exit 2; }

W=$(mktemp -d "${TMPDIR:-/tmp}/enc_test.XXXXXX") || { echo "FATAL: mktemp" >&2; exit 2; }
[ -n "$W" ] && [ -d "$W" ] || { echo "FATAL: mktemp gave no directory" >&2; exit 2; }
trap 'rm -rf -- "$W"' EXIT INT TERM

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "ok $*"; }
bad() { FAIL=$((FAIL + 1)); echo "NOT ok $*"; }

# Assertion helper: eq <label> <expected> <actual>
eq() {
    if [ "$2" = "$3" ]; then ok "$1 == [$2]"; else bad "$1 expected [$2] got [$3]"; fi
}

# --- fixture: a curl whose -V prints a chosen Features line ------------------
# make_fake_curl <name> <features-line>
make_fake_curl() {
    _p="$W/$1"
    cat >"$_p" <<EOF
#!/bin/sh
# fixture curl for tests/net/test_lib_encoding.sh -- prints a Features line and
# nothing else; never performs a request.
for a in "\$@"; do
    case "\$a" in
        -V|--version) printf 'curl 0.0.0 (fixture)\\nProtocols: http https\\nFeatures: %s\\n' '$2'; exit 0 ;;
    esac
done
exit 0
EOF
    chmod +x "$_p"
    printf '%s\n' "$_p"
}

# --- run the library in a subshell -----------------------------------------
# run_lib '<shell-command>'
#
# The command is ONE quoted string, so nothing in it can be word-split by this
# harness; any environment the case needs is set INSIDE the string, e.g.
#   run_lib 'HELIX_H3_MODE=off; export HELIX_H3_MODE; helix_h3_flags'
# An earlier version threaded env assignments through `env $vars`, and a value
# containing spaces (HELIX_ENC_DISABLE='br zstd gzip') was split into bare words
# so `env` exec'd a command named `zstd` and the case compared binary noise --
# a HARNESS bug indistinguishable from a library bug in a shell-quoting-blind
# report. One string removes the class.
run_lib() {
    [ $# -eq 1 ] || return 2
    sh -c '. "$1" || exit 2; shift; eval "$@"' _lib "$LIB" "$1" 2>/dev/null
}

echo "# lib_encoding unit tests"
echo "# lib=$LIB"
echo "# curl=$(curl -V 2>/dev/null | head -1)"

# --- L1..L4: real curl ------------------------------------------------------
feats=$(run_lib 'helix_curl_features')
if [ -n "$feats" ]; then ok "L1 real Features line is non-empty"; else bad "L1 no Features line parsed"; fi

run_lib 'helix_curl_has brotli'; rc=$?
eq "L2 real curl has brotli (0=yes)" "0" "$rc"

run_lib 'helix_curl_has http3'; rc=$?
eq "L3 real curl has http3 (1=no, this host has none)" "1" "$rc"

run_lib 'helix_h3_available'; rc=$?
eq "L4 helix_h3_available mirrors curl (1=no)" "1" "$rc"

# --- L5/L6/L7: the degradation rule ----------------------------------------
c_nohttp3=$(make_fake_curl nohttp3 'alt-svc brotli HTTP2 libz zstd')
c_http3=$(make_fake_curl withhttp3 'alt-svc brotli HTTP2 HTTP3 libz zstd')

out=$(run_lib "HELIX_CURL='$c_nohttp3'; export HELIX_CURL; helix_h3_flags")
eq "L5 auto mode on a curl WITHOUT http3 emits no flag" "" "$out"

out=$(run_lib "HELIX_CURL='$c_http3'; export HELIX_CURL; HELIX_H3_MODE=off; export HELIX_H3_MODE; helix_h3_flags")
eq "L6 off mode emits no flag even when http3 exists" "" "$out"

out=$(run_lib "HELIX_CURL='$c_http3'; export HELIX_CURL; HELIX_H3_MODE=force; export HELIX_H3_MODE; helix_h3_flags")
eq "L7 force mode emits --http3 (measurement only)" "--http3" "$out"

out=$(run_lib "HELIX_CURL='$c_nohttp3'; export HELIX_CURL; HELIX_H3_MODE=force; export HELIX_H3_MODE; helix_h3_flags")
eq "L7b force mode still emits the flag on a bare curl (surfaces the error)" "--http3" "$out"

out=$(run_lib 'HELIX_H3_MODE=bogus; export HELIX_H3_MODE; helix_h3_flags')
rc=$?
eq "L13 unknown HELIX_H3_MODE is a usage error" "2" "$rc"

# --- L8..L12, L14: coding negotiation --------------------------------------
c_nobrotli=$(make_fake_curl nobrotli 'alt-svc HTTP2 libz zstd')

run_lib "HELIX_CURL='$c_nobrotli'; export HELIX_CURL; helix_encoding_usable br"; rc=$?
eq "L8 br unusable when Features lacks brotli (1=no)" "1" "$rc"

run_lib 'helix_encoding_usable BR'; rc=$?
eq "L14 helix_encoding_usable ignores case" "0" "$rc"

out=$(run_lib "HELIX_CURL='$c_nobrotli'; export HELIX_CURL; helix_accept_encoding")
case "$out" in
    *br*) bad "L9 undecodable br was advertised: [$out]" ;;
    *)    ok  "L9 undecodable br omitted from Accept-Encoding: [$out]" ;;
esac

out=$(run_lib "HELIX_ENC_DISABLE='br zstd gzip'; export HELIX_ENC_DISABLE; helix_accept_encoding")
# With all three suppressed but all three decodable, helix_accept_encoding
# must not emit a coding we were told to suppress.
case "$out" in
    identity) ok  "L10 all suppressed yields identity" ;;
    *)        bad "L10 all suppressed but got [$out]" ;;
esac

out=$(run_lib "HELIX_ENC_DISABLE=br; export HELIX_ENC_DISABLE; helix_accept_encoding")
case "$out" in
    br*|*', br'*) bad "L11 HELIX_ENC_DISABLE=br did not suppress br: [$out]" ;;
    *)            ok  "L11 HELIX_ENC_DISABLE=br suppressed br: [$out]" ;;
esac

out=$(run_lib 'helix_accept_encoding')
eq "L12 preference order is br, zstd, gzip" "br, zstd, gzip" "$out"

# --- L15: a genuinely http3-capable curl gets the flag ---------------------
out=$(run_lib "HELIX_CURL='$c_http3'; export HELIX_CURL; helix_h3_flags")
eq "L15 http3-capable curl in auto mode gets --http3" "--http3" "$out"

# --- L16: determinism, N=3 identical -------------------------------------
a=$(run_lib 'helix_accept_encoding')
b=$(run_lib 'helix_accept_encoding')
c=$(run_lib 'helix_accept_encoding')
if [ "$a" = "$b" ] && [ "$b" = "$c" ]; then
    ok "L16 determinism N=3 identical Accept-Encoding [$a]"
else
    bad "L16 determinism N=3 divergent [$a] [$b] [$c]"
fi

echo "# ----------------------------------------------------------------"
echo "# PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
