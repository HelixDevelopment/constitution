#!/usr/bin/env bash
# setup_dependencies.sh — ONE shared check for the host tools a constitution pull/setup needs.
#
# Revision: 3 | Created: 2026-12-18 | Status: active | Roadmap-Item: named by the Roadmap-Item trailer of the commit that added this file
#
# Why: poppler's `pdftotext` is a SETUP DEPENDENCY (operator decision 2026-12-18: hard setup dependency, error on pull). The document-export
# validation (§11.4.168, scripts/gates/cm_exported_doc_visually_validated.sh) reads PDF twins with it.
# Before this library each site probed it on its own (the gate only, late, as a per-file "UNVERIFIED"
# FAIL), so a pull on a host without poppler ran the whole post-update hook and only then reported
# an unreadable PDF arm. Now post_update_hook.sh and setup.sh ask THIS library first and stop with an
# actionable message BEFORE any write; the gate asks it for the same usability probe (sd_pdftotext_usable) and words its own result itself.
#
# Contract (sourced; never exits the caller):
#   sd_have_tool <name>            exit 0 when <name> resolves, through PATH, to an executable REGULAR FILE. A shell
#                                  function, an alias, a directory, a dangling link and a non-executable file do not count.
#                                  Presence alone is NOT the dependency: see sd_pdftotext_usable.
#   sd_install_hint <tool>         prints the per-distro install line(s) for the package that ships <tool>.
#   sd_pdftotext_usable            exit 0 only when pdftotext EXTRACTS a per-run random token from a tiny embedded PDF
#                                  within SD_PROBE_TIMEOUT seconds (default 10). A stub that prints nothing, exits non-zero,
#                                  crashes, hangs or only answers -v is absent. The block is byte-identical in the hook, setup.sh
#                                  and install_constitution.sh (they run before this library exists); a test compares sha256.
#   sd_require_pdftotext           exit 0 usable; exit 3 absent (message on stderr naming the package for
#                                  Debian/Ubuntu, Fedora/RHEL, Arch, openSUSE, Alpine, macOS and how to install).
# Only the tool asked about is blamed: an unrelated missing tool never changes the verdict (§11.4.201).
# No side effects: nothing is written, installed or created (§11.4.289: no fallback, no stand-in).

sd_have_tool() {
    local p
    p="$(type -P -- "${1:-}" 2>/dev/null)" || return 1
    [ -n "$p" ] && [ -f "$p" ] && [ -x "$p" ]
}
# >>> SD_PDFTOTEXT_PROBE v2 (byte-identical in every copy: scripts/lib/setup_dependencies.sh, scripts/post_update_hook.sh,
# scripts/setup.sh, scripts/install_constitution.sh; tests/deps/test_pdftotext_setup_dependency.sh compares their sha256)
# sd_pdftotext_usable: exit 0 only when `pdftotext` is an executable regular file on PATH that EXTRACTS a per-run random
# token from a tiny embedded PDF within SD_PROBE_TIMEOUT seconds (positive number, default 10). Nothing else counts: a stub
# that prints nothing, prints another text, exits non-zero, crashes, hangs, or only answers `-v` is absent (§11.4.201(11),
# §11.4.289). Exit 1 = the tool is absent/unusable; exit 2 = the CHECK could not run (invalid SD_PROBE_TIMEOUT, no usable
# temporary directory; the cause is in SD_PROBE_WHY), which is a problem of the host environment, never of the tool.
# Only its own temporary directory is written (and removed on every path). A timeout kills the probe's own child and, on the
# no-`timeout` branch, the child's whole process group (never a group id <= 1).
sd_pdftotext_usable() {
    local pt tmp tok body pdf o rc=0 t="${SD_PROBE_TIMEOUT:-10}" tm lim pid w
    SD_PROBE_WHY=""
    pt="$(type -P -- pdftotext 2>/dev/null)" || return 1
    { [ -n "$pt" ] && [ -f "$pt" ] && [ -x "$pt" ]; } || return 1
    case "$t" in ''|*[!0-9.]*|*.*.*|.|*.) lim="" ;; *) lim="$(awk -v t="$t" 'BEGIN { if (t + 0 > 0) printf "%d", t * 5 + 0.999 }' 2>/dev/null)" ;; esac
    if [ -z "$lim" ] || [ "$lim" -lt 1 ] 2>/dev/null; then
        SD_PROBE_WHY="SD_PROBE_TIMEOUT='$t' is not a positive number of seconds (0 would disable the time bound)"; return 2
    fi
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/sdprobe.XXXXXX" 2>/dev/null)" && [ -d "$tmp" ] \
        || { SD_PROBE_WHY="cannot create a temporary directory under '${TMPDIR:-/tmp}' (TMPDIR missing or not writable)"; return 2; }
    tok="HLX${RANDOM}${RANDOM}${RANDOM}X$$"
    body="BT /F1 12 Tf 72 700 Td ($tok) Tj ET"
    pdf="$tmp/p.pdf"; o="$tmp/o.txt"
    printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 612 792]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj\n4 0 obj<</Length %d>>stream\n%s\nendstream\nendobj\n5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R/Size 6>>\n%%%%EOF\n' "${#body}" "$body" > "$pdf" 2>/dev/null \
        || { SD_PROBE_WHY="cannot write the test PDF under '$tmp'"; rm -f -- "${pdf:?}" 2>/dev/null; rmdir -- "${tmp:?}" 2>/dev/null; return 2; }
    if [ "$rc" = 0 ]; then
        tm="$(type -P -- timeout 2>/dev/null)" || tm="$(type -P -- gtimeout 2>/dev/null)" || tm=""
        if [ -n "$tm" ]; then
            { "$tm" -k 1 "$t" "$pt" -q "$pdf" - >"$o" 2>/dev/null </dev/null; } 2>/dev/null || rc=$?
        else
            # no timeout/gtimeout: poll in a job-control subshell so the child leads its own process group
            ( set -m; "$pt" -q "$pdf" - >"$o" 2>/dev/null </dev/null & pid=$!
              w=0; while kill -0 "$pid" 2>/dev/null && [ "$w" -lt "$lim" ]; do sleep 0.2; w=$((w + 1)); done
              if kill -0 "$pid" 2>/dev/null; then
                  if [ "$pid" -gt 1 ]; then kill -9 -- "-$pid" 2>/dev/null || kill -9 "$pid" 2>/dev/null; fi
                  wait "$pid" 2>/dev/null; exit 124
              fi
              wait "$pid"; w=$?; exit "$w" ) 2>/dev/null || rc=$?
        fi
    fi
    if [ "$rc" = 0 ]; then grep -qF -- "$tok" "$o" 2>/dev/null || rc=1; fi
    rm -f -- "${pdf:?}" "${o:?}" 2>/dev/null; rmdir -- "${tmp:?}" 2>/dev/null
    [ "$rc" = 0 ]
}
# <<< SD_PDFTOTEXT_PROBE v2

sd_install_hint() {
    case "$1" in
        pdftotext)
            printf '%s\n' \
                '  Debian / Ubuntu : sudo apt-get install poppler-utils' \
                '  Fedora / RHEL   : sudo dnf install poppler-utils' \
                '  Arch            : sudo pacman -S poppler' \
                '  openSUSE        : sudo zypper install poppler-tools' \
                '  Alpine          : sudo apk add poppler-utils' \
                '  macOS (Homebrew): brew install poppler'
            ;;
        *) printf '  no install hint is recorded for %s\n' "$1" ;;
    esac
}

sd_require_pdftotext() {
    local prc=0
    sd_pdftotext_usable || prc=$?
    [ "$prc" = 0 ] && return 0
    if [ "$prc" = 2 ]; then
        {
            echo "ERROR: the setup dependency check for 'pdftotext' (poppler) could not run: ${SD_PROBE_WHY:-unknown cause}."
            echo "  This is a problem of this host's environment, not of the tool: fix it and re-run. Nothing was written."
        } >&2
        return 3
    fi
    {
        echo "ERROR: 'pdftotext' (poppler) is a setup dependency of the constitution and was not found on PATH, or it did not extract text from a test PDF."
        echo "  The document-export validation (§11.4.168) reads PDF exports with it; nothing was written."
        echo "  Install the package that provides it, then re-run:"
        sd_install_hint pdftotext
    } >&2
    return 3
}
