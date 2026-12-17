#!/usr/bin/env bash
# Purpose:  Verify that every badge IMAGE in README.md is something a browser can actually render — the check
#           no other badge tool performs. `compute_badges.sh --check` compares the badge ROW as text; nothing
#           opened the URL it renders, so a badge pointing at a non-image went unnoticed until the operator saw
#           a broken picture.
#
#           Why it exists (measured 2026-12-04): the README carried
#               [![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/HelixDevelopment/constitution)
#           `curl https://deepwiki.com/badge.svg` answers `HTTP 429  content-type: text/html` and serves a
#           bot-protection page (obfuscated JS with mouse-motion probes). It is NOT an image endpoint, so
#           GitHub rendered a broken image. The control needle that proved this: the shields.io badges in the
#           SAME row answer `200 image/svg+xml`.
#
#           Two layers, deliberately:
#             1. OFFLINE and DETERMINISTIC (always enforced): a badge image must be served by a host this
#                repository has DECLARED as image-capable (config/badge_image_hosts.list, shipped with
#                img.shields.io) or be a vendored asset that really exists on disk. This catches the DeepWiki
#                defect with no network at all, which is why it can gate a release.
#             2. ONLINE (skipped honestly under --offline or when the network is absent): the URL must return
#                2xx with an image content-type AND real image bytes (SVG/PNG/GIF/JPEG magic), never a bare 200
#                that is really an HTML error page.
#
# Usage:    verify_readme_badge_images.sh [--root DIR] [--offline] [--quiet]
#             --root DIR   repository to check (default: this script's repository)
#             --offline    layer 1 only; layer 2 is reported as SKIP-not-checked, never as a PASS
#             --quiet      only print problems
#           exit 0 PASS · 1 FAIL · 2 usage/root error
#
# Inputs:   README.md; config/badge_image_hosts.list (optional, DATA)
# Outputs:  one line per badge on stdout; problems on stderr
# Side-effects: none — read-only, no network write, nothing is modified
# Dependencies: bash, python3 (parsing), curl (layer 2 only)
# Cross-references: docs/scripts/verify_readme_badge_images.md, §11.4.259, §11.4.262, §11.4.273, §11.4.6, §1.1
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OFFLINE=0
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) shift; ROOT="${1:?--root needs a value}" ;;
        --offline) OFFLINE=1 ;;
        --quiet) QUIET=1 ;;
        -h | --help) sed -n '2,36p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'verify_readme_badge_images: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
err() { printf 'verify_readme_badge_images: %s\n' "$*" >&2; }

[ -d "$ROOT" ] || { err "root not found: $ROOT"; exit 2; }
README="$ROOT/README.md"
[ -f "$README" ] || { err "README.md not found under $ROOT"; exit 2; }

# Declared image-capable hosts (DATA). A host absent from this list is refused by name, so adding a legitimate
# host is a reviewed data change rather than a silent widening of what may render.
HOSTS_FILE="$ROOT/config/badge_image_hosts.list"
ALLOWED_HOSTS="img.shields.io"
if [ -f "$HOSTS_FILE" ]; then
    extra="$(grep -v '^[[:space:]]*#' "$HOSTS_FILE" 2>/dev/null | grep -v '^[[:space:]]*$' | tr '\n' ' ')"
    [ -z "$extra" ] || ALLOWED_HOSTS="$ALLOWED_HOSTS $extra"
fi

# Every image reference in the README (both ![alt](url) and [![alt](url)](target)).
mapfile -t URLS < <(python3 - "$README" <<'PY'
import re, sys
text = open(sys.argv[1], encoding='utf-8', errors='replace').read()
# ![alt](url "title") -- capture the URL only
for m in re.finditer(r'!\[[^\]]*\]\(\s*([^)\s]+)', text):
    print(m.group(1).strip())
PY
)
if [ "${#URLS[@]}" -eq 0 ]; then
    say "no badge images in README.md — nothing to verify"
    exit 0
fi

fail=0
checked=0
for url in "${URLS[@]}"; do
    [ -n "$url" ] || continue
    checked=$((checked + 1))
    case "$url" in
        http://* | https://*)
            host="$(printf '%s' "$url" | sed -E 's#^https?://##; s#[/?].*$##')"
            allowed=0
            for h in $ALLOWED_HOSTS; do [ "$host" = "$h" ] && { allowed=1; break; }; done
            if [ "$allowed" -eq 0 ]; then
                err "NOT AN IMAGE HOST — $url"
                err "    host '$host' is not declared in config/badge_image_hosts.list; a badge may only render from a"
                err "    host that serves images. This is the exact defect that broke the README: deepwiki.com/badge.svg"
                err "    answers HTTP 429 text/html (a bot-protection page), so GitHub shows a broken image."
                fail=1
                continue
            fi
            if [ "$OFFLINE" -eq 1 ]; then
                say "ok (declared host, online probe skipped): $url"
                continue
            fi
            # Layer 2: the URL must return real image bytes, not an error page that happens to answer 200.
            code="$(curl -sS -o /tmp/verify_badge.$$ -w '%{http_code}' -L --max-time 25 -A 'Mozilla/5.0' \
                -H 'Accept: image/avif,image/webp,image/svg+xml,image/*,*/*' "$url" 2>/dev/null || echo 000)"
            ctype="$(file -b --mime-type /tmp/verify_badge.$$ 2>/dev/null || echo unknown)"
            size="$(stat -c%s /tmp/verify_badge.$$ 2>/dev/null || echo 0)"
            magic="$(head -c 5 /tmp/verify_badge.$$ 2>/dev/null | tr -d '\n')"
            rm -f /tmp/verify_badge.$$
            if [ "$code" = "000" ]; then
                err "UNREACHABLE — $url (network absent; this is NOT a pass, re-run when the network is up)"
                fail=1
                continue
            fi
            case "$code" in
                2*) : ;;
                *) err "HTTP $code — $url"; fail=1; continue ;;
            esac
            case "$ctype" in
                image/*) : ;;
                *) err "NOT AN IMAGE — $url answered $ctype (HTTP $code); a badged page must serve image bytes"
                   fail=1; continue ;;
            esac
            # A 2xx with an image content-type must still carry a decodable header.
            case "$magic" in
                '<svg ' | '<svg' | '<?xml') : ;;
                'GIF8'* | $'\x89PNG'*) : ;;
                *) if [ "$size" -lt 200 ]; then err "DEGENERATE — $url (${size} bytes)"; fail=1; continue; fi ;;
            esac
            say "ok (HTTP $code, $ctype, ${size} B): $url"
            ;;
        /*)
            err "ABSOLUTE PATH — $url (a badge asset must be repository-relative)"; fail=1 ;;
        *)
            # vendored asset, resolved against the repository root
            asset="$ROOT/$url"
            if [ ! -f "$asset" ]; then
                err "MISSING ASSET — $url (no such file: $asset)"; fail=1; continue
            fi
            if [ ! -s "$asset" ]; then
                err "EMPTY ASSET — $url ($asset is 0 bytes)"; fail=1; continue
            fi
            case "$url" in
                *.svg | *.png | *.jpg | *.jpeg | *.gif | *.webp) : ;;
                *) err "NOT AN IMAGE FILE — $url (unsupported extension)"; fail=1; continue ;;
            esac
            say "ok (vendored asset, $(stat -c%s "$asset") B): $url"
            ;;
    esac
done

if [ "$fail" -ne 0 ]; then
    err "FAIL — $checked badge image(s) checked; at least one cannot render. A badge that does not render is a"
    err "broken picture on the front page, not a cosmetic issue."
    exit 1
fi
if [ "$OFFLINE" -eq 1 ]; then
    say "PASS (offline) — $checked badge image(s) are all served by a declared host or an existing vendored asset;"
    say "                  online liveness was NOT checked (reason=offline_requested, §11.4.69)"
else
    say "PASS — $checked badge image(s) all render (declared host, real image bytes)"
fi
exit 0
