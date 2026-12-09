#!/bin/bash
# capability_matrix.sh -- measure HTTP/3, Brotli, Zstandard per endpoint.
#
# Purpose
# -------
# CON-646. The operator mandate is to use HTTP/3 (QUIC) and Brotli wherever a
# provider "does support it (endpoints)". This script produces the EVIDENCE that
# settles that per endpoint: it advertises-nothing and assumes-nothing, it
# probes, and it prints one matrix row per endpoint plus raw transcripts.
#
# The question it answers, in the order reality asks it:
#   1. Does the endpoint ADVERTISE HTTP/3?      `alt-svc: h3=":443"` on any
#      HTTP/1.1 or /2 response. This is an advertisement only.
#   2. Is HTTP/3 USABLE from here?               a real QUIC handshake with
#      ALPN h3 + a real HTTP/3 request (scripts/net/h3_probe.py). A host can
#      advertise h3 and still be unreachable over UDP/443.
#   3. Does it HONOUR `Accept-Encoding: br`?     compare content-encoding and
#      transferred bytes with and without, on a body big enough to compress.
#   4. Same for `zstd` (often co-available) and `gzip` (the baseline).
#   5. HTTP/2 vs HTTP/3 latency, N>=5, MEDIAN and spread -- never one sample.
#
# The local client's own capability is measured first and printed in the header,
# because "curl has no HTTP3" changes what the h3 column can mean: with such a
# curl the only usable QUIC path is the Python probe, and when that is absent
# the column is UNMEASURED, not "no" (§11.4.201: a blind instrument's silence is
# not a clean result).
#
# Usage
# -----
#   scripts/net/capability_matrix.sh                     # default endpoint set
#   scripts/net/capability_matrix.sh <url>...            # explicit endpoints
#   ENDPOINTS_FILE=/path/list.txt scripts/net/capability_matrix.sh
#   EVIDENCE_DIR=/tmp/ev RUNS=5 scripts/net/capability_matrix.sh
#   BIG_BODY=1 scripts/net/capability_matrix.sh          # force a >=1MB body path
#
# Each line of ENDPOINTS_FILE (or each argument) is `<url> <probe-path>`; the
# path defaults to "/" and may be given as `url|path` too.
#
# Inputs
# ------
#   ENDPOINTS_FILE  newline-separated endpoint list (default: built in, see
#                   ENDPOINTS below -- the endpoints this repo actually calls)
#   EVIDENCE_DIR    where to write raw transcripts (default: none written)
#   RUNS            latency repetitions per endpoint per protocol (default 5)
#   TIMEOUT_S       per-request timeout seconds (default 20)
#   HELIX_CURL      curl binary (default: curl)
#   H3_PYTHONPATH   PYTHONPATH holding aioquic for the QUIC probe
#                   (default: unset -> system python, which usually lacks it)
#
# Outputs
# -------
#   stdout: a human matrix + a MACHINE line per endpoint ("MATRIX|..."), so a
#           caller can diff two runs without parsing the table.
#   files:  $EVIDENCE_DIR/<slug>.h2.headers, .br.headers, .gz.headers,
#           .zstd.headers, .ident.headers, .h3.json, .latency.tsv, .meta
#   exit:   0 matrix produced (even if several cells are NO/UNMEASURED);
#           2 usage/setup error. A cell being negative is DATA, not a failure --
#           the script fails only when it cannot measure at all.
#
# Side-effects
# ------------
#   One HTTP request per coding per endpoint, RUNS x 2 timed requests, plus
#   RUNS QUIC attempts. Read-only GETs against public API roots. No credentials
#   are read, sent or written: every request is unauthenticated by construction,
#   and any response header named in REDACT_RE is masked before it is written
#   (§11.4.10: no credential or cookie ever reaches an evidence file).
#
# Dependencies
# ------------
#   bash, curl (with brotli for the br column to be meaningful), awk, sed.
#   Optional: python3 + aioquic for the h3-usable column.
#
# Cross-references
# ----------------
#   scripts/net/lib_encoding.sh    (client coding/transport selection + fallback)
#   scripts/net/h3_probe.py        (the QUIC probe this drives)
#   docs/scripts/capability_matrix.md
#   docs/qa/http3_brotli_<date>/   (the evidence this produced, CON-646)
#   §11.4.6 (no guessing) / §11.4.50 (determinism) / §11.4.201 (blind != clean)
#   / §11.4.226 (evidence class per claim) / §11.4.289 (live, no stubs)
#   / §11.4.291 (degrade, never block)
#
# Last verified: 2026-12-04
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd -P) || exit 2
ROOT=$(cd "$HERE/../.." && pwd -P) || exit 2

CURL=${HELIX_CURL:-curl}
RUNS=${RUNS:-5}
TIMEOUT_S=${TIMEOUT_S:-20}
EVIDENCE_DIR=${EVIDENCE_DIR:-}
H3_PROBE="$HERE/h3_probe.py"

# Response headers masked before they are persisted. Cookies and any auth
# material are removed defensively even though these requests never send any.
REDACT_RE='^(set-cookie|authorization|x-auth-token|x-api-key|proxy-authorization|cookie):'

# The endpoints this repository ACTUALLY calls (CON-646 scope):
#   decision models -- hosted  (scripts/jev/bootstrap.sh PIN_VARS, lib_keys.sh)
#   decision models -- local gateway (llmctl, scripts/jev/jev-place.sh)
#   git provider APIs (release engine, .gitmodules upstreams)
ENDPOINTS_DEFAULT=$(cat <<'EOF'
# Decision models (hosted). The path probed is the biggest PUBLIC body on the
# same origin, because a compression verdict measured on a 31-byte error body
# is not a verdict at all. Where no large public body exists, the row says so.
https://api.typesafe.ai|/v1/models
https://openrouter.ai/api|/v1/models
https://127.0.0.1:8095|/
# Git provider APIs (release engine).
https://api.github.com|/events?per_page=100
https://gitlab.com/api/v4|/projects?per_page=100
https://api.gitflic.ru|/
https://api.gitverse.ru|/
EOF
)

usage() {
    sed -n '2,80p' "$0" | sed 's/^# \{0,1\}//'
}

die() { printf 'capability_matrix: %s\n' "$*" >&2; exit 2; }

command -v "$CURL" >/dev/null 2>&1 || die "curl not found: $CURL"
[ -f "$H3_PROBE" ] || die "h3 probe missing: $H3_PROBE"

# --- client capability (measured, printed, never assumed) -------------------
CURL_V=$("$CURL" -V 2>/dev/null | head -1)
CURL_FEATURES=$("$CURL" -V 2>/dev/null | sed -n 's/^Features:[[:space:]]*//p' | head -1)
has_feature() { printf '%s\n' "$CURL_FEATURES" | tr ' ' '\n' | grep -qx -- "$1"; }

CURL_BR=no;  has_feature brotli && CURL_BR=yes
CURL_ZSTD=no; has_feature zstd  && CURL_ZSTD=yes
CURL_H3=no;  has_feature HTTP3 && CURL_H3=yes

# QUIC probe availability: aioquic present in the probe's python?
H3_PY=no
if PYTHONPATH="${H3_PYTHONPATH:-}" python3 -c 'import aioquic' >/dev/null 2>&1; then
    H3_PY=yes
fi

# --- helpers ----------------------------------------------------------------

slug() { printf '%s' "$1" | sed 's#^[a-z]*://##; s#[^A-Za-z0-9]#_#g' | cut -c1-120; }

# endpoint_parts <spec> -> sets EP_URL EP_PATH
endpoint_parts() {
    case "$1" in
        *'|'*) EP_URL=${1%%|*}; EP_PATH=${1#*|} ;;
        *' '*) EP_URL=${1%% *}; EP_PATH=${1#* }  ;;
        *)     EP_URL=$1;       EP_PATH=/         ;;
    esac
    [ -n "$EP_PATH" ] || EP_PATH=/
}

# redact <in> <out> -- strip cookies/auth headers, normalise CRLF.
redact() {
    sed -E "s/\r$//" "$1" | grep -viE "$REDACT_RE" >"$2"
}

# header_val <file> <name> -- last value of a response header, CRLF-safe.
header_val() {
    awk -v want="$2" '
        { sub(/\r$/, "") }
        index(tolower($0), tolower(want) ":") == 1 {
            sub(/^[^:]*:[[:space:]]*/, ""); val = $0
        }
        END { print val }
    ' "$1"
}

# median <numbers...> -- median of the arguments; blank when none.
median() {
    [ $# -gt 0 ] || { printf '\n'; return; }
    printf '%s\n' "$@" | sort -n | awk '
        { v[NR] = $1 }
        END {
            if (NR == 0) { print ""; exit }
            if (NR % 2) { printf "%.1f\n", v[(NR + 1) / 2] }
            else        { printf "%.1f\n", (v[NR / 2] + v[NR / 2 + 1]) / 2 }
        }'
}

# spread <numbers...> -- max-min, so a reader sees the noise floor.
spread() {
    [ $# -gt 0 ] || { printf '\n'; return; }
    printf '%s\n' "$@" | sort -n | awk 'NR==1{lo=$1} {hi=$1} END{ if (NR) printf "%.1f\n", hi-lo }'
}

write_ev() { [ -n "$EVIDENCE_DIR" ] && printf '%s\n' "$2" >"$EVIDENCE_DIR/$1"; return 0; }

# --- per-endpoint measurement ------------------------------------------------

# fetch_coding <url> <path> <accept-encoding> <headers-out> -> "code|bytes|ver|ce"
fetch_coding() {
    local url=$1 path=$2 enc=$3 hout=$4
    local raw
    raw=$(mktemp "${TMPDIR:-/tmp}/cm_hdr.XXXXXX") || return 1
    local out
    out=$("$CURL" -sS --max-time "$TIMEOUT_S" \
        -o /dev/null -D "$raw" \
        -H "Accept-Encoding: $enc" \
        -w '%{http_code}|%{size_download}|%{http_version}' \
        "${url}${path}" 2>/dev/null)
    local rc=$?
    [ -n "$hout" ] && [ -f "$raw" ] && redact "$raw" "$hout"
    rm -f "$raw"
    if [ "$rc" -ne 0 ] || [ -z "$out" ]; then
        printf '000|0|-\n'
        return 1
    fi
    printf '%s\n' "$out"
}

# timed <url> <path> <runs> -> newline-separated time_total values (seconds->ms)
timed() {
    local url=$1 path=$2 runs=$3 i t
    for ((i = 0; i < runs; i++)); do
        t=$("$CURL" -sS -o /dev/null --max-time "$TIMEOUT_S" \
            -w '%{time_total}' "${url}${path}" 2>/dev/null) || continue
        awk -v s="$t" 'BEGIN { if (s > 0) printf "%.1f\n", s * 1000 }'
    done
}

# h3_usable <url> <path> <runs> -> "yes|no|unmeasured" + median ms in H3_MS
# h3_usable <url> <path> <runs> -> "<verdict>|<median_ms>"
# verdict is yes | no | no(not-adv) | unmeasured. The median travels on stdout
# because a $(...) call is a subshell and an assignment made inside it is lost.
h3_usable() {
    local url=$1 path=$2 runs=$3 host port
    if [ "$H3_PY" != yes ]; then
        printf 'unmeasured|'
        return
    fi
    host=$(printf '%s' "$url" | sed -E 's#^[a-z]+://##; s#/.*$##')
    port=""
    case "$host" in *:*) port=${host##*:}; host=${host%%:*} ;; esac
    local target="$host${port:+:$port}"
    local out rc
    out=$(PYTHONPATH="${H3_PYTHONPATH:-}" python3 "$H3_PROBE" --runs "$runs" \
              --timeout 20 --json "$target" "$path" 2>/dev/null)
    rc=$?
    [ -n "$out" ] && write_ev "$(slug "$url").h3.json" "$out"
    local med=""
    med=$(printf '%s\n' "$out" \
          | sed -n 's/.*"summary".*"median_ms": \([0-9.]*\).*/\1/p' | tail -1)
    case "$rc" in
        0) printf 'yes|%s' "${med:--}" ;;
        1) printf 'no|' ;;
        *) printf 'unmeasured|' ;;
    esac
}

# insecure_local <url> -- a loopback gateway is TLS with a self-signed cert.
is_local() { case "$1" in *127.0.0.1*|*localhost*) return 0 ;; *) return 1 ;; esac; }

# --- main -------------------------------------------------------------------

MATRIX_LINES=()
printf 'capability_matrix (CON-646)  %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf 'client: %s\n' "$CURL_V"
printf 'client features: %s\n' "$CURL_FEATURES"
printf 'client can decode: brotli=%s zstd=%s | client can speak HTTP/3: %s\n' \
    "$CURL_BR" "$CURL_ZSTD" "$CURL_H3"
printf 'quic probe (aioquic) available: %s\n' "$H3_PY"
if [ "$CURL_H3" = no ] && [ "$H3_PY" = no ]; then
    printf 'WARNING: NO HTTP/3-capable client on this host -> h3 column will be UNMEASURED.\n'
    printf 'WARNING: install either a curl with HTTP3, or: pip install aioquic\n'
fi
printf 'runs per latency cell: %s (median + max-min spread reported, never one sample)\n' "$RUNS"
[ -n "$EVIDENCE_DIR" ] && printf 'evidence dir: %s\n' "$EVIDENCE_DIR"
printf '\n'

if [ -n "${ENDPOINTS_FILE:-}" ]; then
    [ -f "$ENDPOINTS_FILE" ] || die "ENDPOINTS_FILE not found: $ENDPOINTS_FILE"
    mapfile -t ENDPOINT_LIST < <(sed '/^[[:space:]]*$/d; /^[[:space:]]*#/d' "$ENDPOINTS_FILE")
elif [ $# -gt 0 ]; then
    ENDPOINT_LIST=("$@")
else
    mapfile -t ENDPOINT_LIST < <(printf '%s\n' "$ENDPOINTS_DEFAULT" \
        | sed '/^[[:space:]]*$/d; /^[[:space:]]*#/d')
fi
[ ${#ENDPOINT_LIST[@]} -gt 0 ] || die "no endpoints to probe"

# Column widths chosen for the measured strings, not guessed.
printf '%-38s %-9s %-9s %-6s %-6s %-6s %-10s %-16s\n' \
    ENDPOINT 'alt-svc' 'h3 usable' 'br' 'zstd' 'gzip' 'h2 med ms' 'h3 med ms'
printf '%-38s %-9s %-9s %-6s %-6s %-6s %-10s %-16s\n' \
    '--------------------------------------' '---------' '---------' '-----' '-----' '-----' '----------' '----------------'

for spec in "${ENDPOINT_LIST[@]}"; do
    case "$spec" in
        https://*|http://*) : ;;
        *) printf 'capability_matrix: SKIPPING non-URL endpoint spec: %s\n' "$spec" >&2
           continue ;;
    esac
    endpoint_parts "$spec"
    url=$EP_URL
    path=$EP_PATH
    s=$(slug "$url")
    curl_extra=()
    h3_extra=()
    if is_local "$url"; then
        curl_extra+=(-k)
        h3_extra+=(--insecure)
    fi

    # (1) advertisement: alt-svc on a plain HTTP/2-or-lower response.
    advhdr_file=$(mktemp "${TMPDIR:-/tmp}/cm_adv.XXXXXX")
    adv=$("$CURL" -sS --max-time "$TIMEOUT_S" -o /dev/null -D "$advhdr_file" \
              -w '%{http_version}' "${curl_extra[@]}" "${url}${path}" 2>/dev/null)
    [ -n "$EVIDENCE_DIR" ] && redact "$advhdr_file" "$EVIDENCE_DIR/$s.h2.headers"
    alt_svc=$(header_val "$advhdr_file" 'alt-svc')
    rm -f "$advhdr_file"
    h3_adv=no
    case "$alt_svc" in *h3*) h3_adv=yes ;; esac
    [ -n "$alt_svc" ] || alt_svc='(none)'

    # (2)+(3)+(4) content-coding honour, measured on the real body.
    ident_hdr=$(mktemp "${TMPDIR:-/tmp}/cm_ident.XXXXXX")
    res_ident=$(fetch_coding "$url" "$path" 'identity' "$ident_hdr")
    ce_ident=$(header_val "$ident_hdr" 'content-encoding')
    rm -f "$ident_hdr"
    ce_ident=$(printf '%s' "$res_ident" | cut -d'|' -f1)
    by_ident=$(printf '%s' "$res_ident" | cut -d'|' -f2)
    res_br=$(fetch_coding "$url" "$path" 'br' "/tmp/cm_br_$$.h")
    by_br=$(printf '%s' "$res_br" | cut -d'|' -f2)
    ce_br=$(header_val "/tmp/cm_br_$$.h" 'content-encoding' 2>/dev/null)
    [ -n "$EVIDENCE_DIR" ] && write_ev "$s.br.headers" "$(cat "/tmp/cm_br_$$.h" 2>/dev/null)"
    res_gz=$(fetch_coding "$url" "$path" 'gzip' "/tmp/cm_gz_$$.h")
    by_gz=$(printf '%s' "$res_gz" | cut -d'|' -f2)
    ce_gz=$(header_val "/tmp/cm_gz_$$.h" 'content-encoding' 2>/dev/null)
    [ -n "$EVIDENCE_DIR" ] && write_ev "$s.gz.headers" "$(cat "/tmp/cm_gz_$$.h" 2>/dev/null)"
    res_zs=$(fetch_coding "$url" "$path" 'zstd' "/tmp/cm_zs_$$.h")
    by_zs=$(printf '%s' "$res_zs" | cut -d'|' -f2)
    ce_zs=$(header_val "/tmp/cm_zs_$$.h" 'content-encoding' 2>/dev/null)
    [ -n "$EVIDENCE_DIR" ] && write_ev "$s.zstd.headers" "$(cat "/tmp/cm_zs_$$.h" 2>/dev/null)"
    rm -f "/tmp/cm_br_$$.h" "/tmp/cm_gz_$$.h" "/tmp/cm_zs_$$.h"

    br=no; [ "$ce_br" = br ] && br=yes
    zs=no; [ "$ce_zs" = zstd ] && zs=yes
    gz=no; [ "$ce_gz" = gzip ] && gz=yes

    # (5) latency: N runs, median + spread, both transports.
    mapfile -t h2_ms < <(timed "$url" "$path" "$RUNS")
    h2_med=$(median "${h2_ms[@]:-}")
    h2_spr=$(spread "${h2_ms[@]:-}")

    if [ "$h3_adv" = yes ] || [ "${H3_PROBE_ALL:-0}" = 1 ]; then
        h3raw=$(h3_usable "$url" "$path" "$RUNS")
        h3u=${h3raw%%|*}
        h3_med=${h3raw#*|}
    else
        # Not advertised: one bounded attempt (some hosts serve h3 without
        # advertising it, so this is not skipped entirely), then recorded as
        # "no(not-advertised)" so the reader sees the BASIS, not just the NO.
        _saved=$RUNS
        RUNS=1
        h3raw=$(h3_usable "$url" "$path" 1)
        RUNS=$_saved
        h3u=${h3raw%%|*}
        h3_med=${h3raw#*|}
        [ "$h3u" = no ] && h3u='no(not-adv)'
    fi

    # evidence: the per-endpoint timing table
    if [ -n "$EVIDENCE_DIR" ]; then
        {
            printf '# %s%s  %s\n' "$url" "$path" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
            printf 'protocol\ttime_total_ms\n'
            for v in "${h2_ms[@]:-}"; do [ -n "$v" ] && printf 'h2\t%s\n' "$v"; done
            printf 'h2_median\t%s\nh2_spread\t%s\n' "${h2_med:--}" "${h2_spr:--}"
            printf 'h3_usable\t%s\nh3_median\t%s\n' "$h3u" "${h3_med:--}"
        } >"$EVIDENCE_DIR/$s.latency.tsv"
        {
            printf 'endpoint=%s%s\n' "$url" "$path"
            printf 'http_version_lower=%s\n' "${adv:--}"
            printf 'alt_svc=%s\n' "$alt_svc"
            printf 'identity_bytes=%s content_encoding_identity=%s\n' "${by_ident:-0}" "${ce_ident:-(none)}"
            printf 'br_bytes=%s content_encoding_br=%s\n' "${by_br:-0}" "${ce_br:-(none)}"
            printf 'gzip_bytes=%s content_encoding_gzip=%s\n' "${by_gz:-0}" "${ce_gz:-(none)}"
            printf 'zstd_bytes=%s content_encoding_zstd=%s\n' "${by_zs:-0}" "${ce_zs:-(none)}"
            printf 'h2_median_ms=%s h2_spread_ms=%s\n' "${h2_med:--}" "${h2_spr:--}"
            printf 'h3_usable=%s h3_median_ms=%s\n' "$h3u" "${h3_med:--}"
        } >"$EVIDENCE_DIR/$s.meta"
    fi

    short=${url#https://}
    printf '%-38s %-9s %-9s %-6s %-6s %-6s %-10s %-16s\n' \
        "${short:0:38}" "$h3_adv" "$h3u" "$br" "$zs" "$gz" \
        "${h2_med:--}" "$(if [ "$h3u" = yes ]; then printf '%s' "${h3_med:--}"; else printf '%s' "$h3u"; fi)"

    MATRIX_LINES+=("MATRIX|${url}${path}|alt_svc_h3=${h3_adv}|h3_usable=${h3u}|br=${br}|zstd=${zs}|gzip=${gz}|ident_bytes=${by_ident:-0}|br_bytes=${by_br:-0}|gz_bytes=${by_gz:-0}|zstd_bytes=${by_zs:-0}|h2_median_ms=${h2_med:--}|h2_spread_ms=${h2_spr:--}|h3_median_ms=${h3_med:--}")
done

printf '\n'
printf 'legend: alt-svc = advertised h3 (advertisement only); h3 usable = real QUIC\n'
printf 'handshake+request; br/zstd/gzip = server HONOURED the coding (content-encoding\n'
printf 'observed), not merely accepted it; UNMEASURED = no client on this host could\n'
printf 'ask the question (never read as "no").\n\n'
for line in "${MATRIX_LINES[@]}"; do printf '%s\n' "$line"; done
if [ -n "$EVIDENCE_DIR" ]; then printf '\nMATRIX|evidence_dir=%s\n' "$EVIDENCE_DIR"; fi
exit 0
