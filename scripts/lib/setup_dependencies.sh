#!/usr/bin/env bash
# setup_dependencies.sh — ONE shared check for the host tools a constitution pull/setup needs.
#
# Revision: 2 | Created: 2026-12-18 | Status: active | Roadmap-Item: CON-PENDING-POPPLER-SETUP-DEP
#
# Why: poppler's `pdftotext` is a SETUP DEPENDENCY (operator decision 2026-12-18). The document-export
# validation (§11.4.168, scripts/gates/cm_exported_doc_visually_validated.sh) reads PDF twins with it.
# Before this library each site probed it on its own (the gate only, late, as a per-file "UNVERIFIED"
# FAIL), so a pull on a host without poppler ran the whole post-update hook and only then reported
# an unreadable PDF arm. Now post_update_hook.sh and setup.sh ask THIS library first and stop with an
# actionable message BEFORE any write; the gate asks it for the same probe and the same message.
#
# Contract (sourced; never exits the caller):
#   sd_have_tool <name>            exit 0 when <name> resolves, through PATH, to an executable REGULAR FILE. A shell
#                                  function, an alias, a directory, a dangling link and a non-executable file do not count.
#                                  sd_require_pdftotext additionally RUNS `pdftotext -v`: exit 126/127 (a broken shim) is absent.
#   sd_install_hint <tool>         prints the per-distro install line(s) for the package that ships <tool>.
#   sd_require_pdftotext           exit 0 present; exit 3 absent (message on stderr naming the package for
#                                  Debian/Ubuntu, Fedora/RHEL, Arch, openSUSE, Alpine, macOS and how to install).
# Only the tool asked about is blamed: an unrelated missing tool never changes the verdict (§11.4.201).
# No side effects: nothing is written, installed or created (§11.4.289: no fallback, no stand-in).

sd_have_tool() {
    local p
    p="$(type -P -- "${1:-}" 2>/dev/null)" || return 1
    [ -n "$p" ] && [ -f "$p" ] && [ -x "$p" ]
}
# sd_runs <tool>: the tool resolves AND starts (a shim that exits 126/127 is a broken install, not a present tool).
sd_runs() {
    local rc=0
    sd_have_tool "${1:-}" || return 1
    "$1" -v >/dev/null 2>&1 </dev/null || rc=$?
    [ "$rc" -ne 126 ] && [ "$rc" -ne 127 ]
}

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
    if sd_runs pdftotext; then return 0; fi
    {
        echo "ERROR: 'pdftotext' (poppler) is a setup dependency of the constitution and was not found on PATH."
        echo "  The document-export validation (§11.4.168) reads PDF exports with it; nothing was written."
        echo "  Install the package that provides it, then re-run:"
        sd_install_hint pdftotext
    } >&2
    return 3
}
