#!/bin/sh
# lib_encoding.sh -- transport power features (Brotli/Zstandard/HTTP-3) that
# DEGRADE, never fail.
#
# Purpose
# -------
# CON-646. The operator mandate is to use Toon-over-JSON, HTTP/3 (QUIC/Cronet)
# and Brotli wherever "provider and API do support it (endpoints)". This library
# is the client half of that: it decides WHICH compression codings to advertise
# and WHETHER an HTTP/3 attempt is legal on this host, and it provides a fetch
# that falls back so a missing optimisation can never break a request
# (§11.4.291 degrade-not-block; §11.4.289 real targets only).
#
# The load-bearing rule: an optimisation we cannot honour is NEVER emitted.
# A curl without HTTP/3 must not receive `--http3-only` (that is a hard error,
# measured: "the installed libcurl version does not support this"), and a coding
# the local curl cannot DECODE must not be advertised (a client that advertises
# br and cannot inflate it turns a working request into a corrupt body).
#
# Measured capability is read from the real client, never assumed (§11.4.6):
#   curl -V | grep '^Features'  ->  alt-svc brotli HTTP2 ... zstd ...
# The Features line is the only authoritative statement of what THIS curl can
# speak; a `libcurl/... brotli/1.2.0` string in the version banner means the
# library was linked, `brotli` in Features means the transfer path can use it.
#
# Usage (sourced)
# ---------------
#   . scripts/net/lib_encoding.sh
#   helix_curl_features                 # one per line, lowercased
#   helix_curl_has brotli               # 0 yes / 1 no
#   helix_accept_encoding               # "br, zstd, gzip" when all are usable
#   helix_h3_available                  # 0 curl can speak HTTP/3 / 1 it cannot
#   helix_h3_flags                      # "--http3" or "" (NEVER an illegal flag)
#   helix_fetch <url> [curl args...]    # degrade-to-working fetch
#
# Inputs
# ------
#   HELIX_CURL          curl binary to interrogate (default: curl on PATH)
#   HELIX_ENC_DISABLE   space-separated codings to suppress, e.g. "br zstd"
#   HELIX_H3_MODE       auto (default) | off | force
#                         auto  -> use HTTP/3 only when curl supports it
#                         off   -> never attempt HTTP/3
#                         force -> attempt HTTP/3 and FAIL if unsupported
#                                  (probe/measurement use only, never production)
#
# Outputs
# -------
#   stdout: the requested value
#   exit:   0 success; 1 not available / not supported; 2 usage error
#
# Side-effects
# ------------
#   None. Pure computation plus, in helix_fetch, one network request.
#
# Dependencies
# ------------
#   POSIX sh, curl. No jq, no python.
#
# Cross-references
# ----------------
#   scripts/net/capability_matrix.sh   (measures the server side)
#   scripts/net/h3_probe.py            (HTTP/3 usable probe; needs aioquic)
#   tests/net/test_lib_encoding.sh     (unit tests, N=3 determinism)
#   docs/scripts/lib_encoding.md       (user guide)
#   docs/qa/http3_brotli_<date>/       (measured evidence)
#   §11.4.6 (no guessing) / §11.4.289 (live evidence, no stubs) /
#   §11.4.291 (degrade, never block) / §11.4.201 (guard asserts real condition)
#
# Last verified: 2026-12-04

# --- capability interrogation ------------------------------------------------

# helix_curl_bin -- the curl under interrogation.
helix_curl_bin() {
    printf '%s\n' "${HELIX_CURL:-curl}"
}

# helix_curl_features -- the Features line of `curl -V`, lowercased, one per
# line. Empty output means curl is absent or printed no Features line; callers
# MUST treat empty as "nothing is known" (§11.4.201 blind, not "all supported").
helix_curl_features() {
    _cb=$(helix_curl_bin)
    command -v "$_cb" >/dev/null 2>&1 || return 1
    _line=$("$_cb" -V 2>/dev/null | sed -n 's/^Features:[[:space:]]*//p' | head -1)
    [ -n "$_line" ] || return 1
    printf '%s\n' "$_line" | tr ' ' '\n' | tr '[:upper:]' '[:lower:]' | sed '/^$/d'
}

# helix_curl_has <feature> -- 0 when the Features line lists it, else 1.
# Case-insensitive on the feature name. Announces NOTHING on stdout.
helix_curl_has() {
    [ $# -eq 1 ] || return 2
    _want=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    _feats=$(helix_curl_features) || return 1
    printf '%s\n' "$_feats" | grep -qx -- "$_want"
}

# helix_h3_available -- 0 when this curl can speak HTTP/3 (Features has HTTP3),
# 1 otherwise. The Features line is authoritative; the presence of a quic
# library name in the version banner is NOT (measured: a curl can link
# brotli/zstd and still have no QUIC stack at all).
helix_h3_available() {
    helix_curl_has http3
}

# helix_h3_flags -- the curl flags for an HTTP/3 attempt, or empty.
# NEVER emits --http3/--http3-only on a curl that lacks HTTP3, because that is a
# hard usage error (curl exits before the request) and would convert a working
# request into a failure caused solely by an optimisation (§11.4.291).
# HELIX_H3_MODE=force is the exception, for MEASUREMENT only: it deliberately
# surfaces the unsupported-flag error so a probe records UNMEASURED rather than
# silently measuring HTTP/2 and calling it HTTP/3 (§11.4.226 evidence class).
helix_h3_flags() {
    case "${HELIX_H3_MODE:-auto}" in
        off)
            return 0
            ;;
        force)
            printf '%s\n' "--http3"
            return 0
            ;;
        auto|'')
            if helix_h3_available; then
                # --http3 negotiates h3 when alt-svc advertises it and falls
                # back to h2/h1.1 otherwise; that is the safe production form.
                # --http3-only would FAIL on an endpoint that does not speak h3.
                printf '%s\n' "--http3"
            fi
            return 0
            ;;
        *)
            printf 'helix_h3_flags: unknown HELIX_H3_MODE=%s\n' "$HELIX_H3_MODE" >&2
            return 2
            ;;
    esac
}

# --- content-coding negotiation ---------------------------------------------

# helix_encoding_usable <coding> -- 0 when local curl can DECODE it.
#   gzip / deflate -> libz
#   br             -> brotli
#   zstd           -> zstd
helix_encoding_usable() {
    _coding=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    case "$_coding" in
        br)              helix_curl_has brotli ;;
        zstd)            helix_curl_has zstd ;;
        gzip)            helix_curl_has libz || helix_curl_has brotli ;;
        deflate)         helix_curl_has libz ;;
        identity|'')     return 0 ;;
        *)               return 1 ;;
    esac
}

# helix_encoding_suppressed <coding> -- 0 when HELIX_ENC_DISABLE lists it.
helix_encoding_suppressed() {
    _c=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    for _s in ${HELIX_ENC_DISABLE:-}; do
        [ "$(printf '%s' "$_s" | tr '[:upper:]' '[:lower:]')" = "$_c" ] && return 0
    done
    return 1
}

# helix_accept_encoding -- the Accept-Encoding value to send.
# Preference order mirrors payload-reality, not fashion: for the JSON API bodies
# this repo exchanges, measured Brotli-vs-gzip is a wash (GitLab: gzip 13875 B
# vs br 14004 B for the same 130973 B body), so br is advertised because it is
# free when the server picks it, not because it is expected to win.
# Codings the local curl cannot decode are OMITTED; when nothing is usable the
# result is "identity" so the server never sends a body we cannot inflate.
helix_accept_encoding() {
    _out=""
    for _c in br zstd gzip; do
        helix_encoding_usable "$_c" || continue
        helix_encoding_suppressed "$_c" && continue
        _out="${_out:+$_out, }$_c"
    done
    if [ -z "$_out" ]; then
        printf '%s\n' "identity"
    else
        printf '%s\n' "$_out"
    fi
}

# --- degrading fetch --------------------------------------------------------

# helix_fetch <url> [extra curl args...]
# Fetch <url> with the strongest available transport and coding, falling back so
# that an absent optimisation never becomes a failed request.
#
# Attempt ladder (each step only runs when the previous one failed for a
# TRANSPORT reason, never for an HTTP status the server chose to return):
#   1. HTTP/3 (only when helix_h3_flags says this curl may) + Accept-Encoding
#   2. HTTP/2-or-lower, same headers  (the always-available form)
# A 4xx/5xx from step 1 is NOT a transport failure: the request reached a real
# server that answered, so step 1's result is returned as-is (retrying a POST
# that was already processed would be a duplicate side effect, §11.4.253).
#
# Exit: curl's exit code from the attempt that produced an answer; 2 usage.
helix_fetch() {
    [ $# -ge 1 ] || return 2
    _url=$1
    shift
    _ae=$(helix_accept_encoding)
    _h3=$(helix_h3_flags) || return 2

    # Step 1: HTTP/3 attempt, only with a curl that can speak it.
    if [ -n "$_h3" ]; then
        _body=$("$(helix_curl_bin)" -sS $_h3 \
                    -H "Accept-Encoding: $_ae" \
                    -w '\n__HELIX_CODE__%{http_code}' \
                    "$@" "$_url" 2>/dev/null)
        _rc=$?
        _code=${_body##*__HELIX_CODE__}
        _body=${_body%__HELIX_CODE__*}
        # Transport success OR a real server answer -> done.
        if [ "$_rc" -eq 0 ] || [ "${_code:-000}" != "000" ]; then
            printf '%s' "$_body"
            return "$_rc"
        fi
        # QUIC/transport failure (blocked UDP, silent drop, handshake timeout):
        # fall through to the always-available transport.
    fi

    # Step 2: HTTP/2-or-lower. This never depends on an optimisation.
    "$(helix_curl_bin)" -sS \
        -H "Accept-Encoding: $_ae" \
        "$@" "$_url"
}

# helix_fetch_report <url> -- human-readable one-liner of what was negotiated.
# Measurement/debug only; not on any production path.
helix_fetch_report() {
    [ $# -ge 1 ] || return 2
    _url=$1
    shift
    _ae=$(helix_accept_encoding)
    _h3=$(helix_h3_flags) || return 2
    _f=""
    [ -n "$_h3" ] && _f="$_h3"
    "$(helix_curl_bin)" -sS -o /dev/null $_f \
        -H "Accept-Encoding: $_ae" \
        -w 'url=%{url_effective} http=%{http_version} code=%{http_code} sent=%{size_upload} got=%{size_download} ip=%{remote_ip}\n' \
        "$@" "$_url"
}
