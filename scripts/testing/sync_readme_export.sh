#!/usr/bin/env bash
# Purpose:  Regenerate README.md's `.html` + `.pdf` exports — the script §11.4.59 NAMES as the README
#           regenerator. It did not exist (measured 2026-12-04: `ls scripts/testing/sync_readme_export.sh` →
#           No such file, while Constitution.md names it three times), which made the anchor a promise with no
#           implementer. This is that implementer.
#
#           It is deliberately a THIN wrapper, not a second exporter: `scripts/testing/export_docs_formats.sh`
#           already owns the markdown→HTML→PDF pipeline and the §11.4.60 class list (README is class 7). A
#           second implementation would drift (§11.4.227 extend-don't-duplicate).
#
# Usage:    sync_readme_export.sh [--root DIR] [--check] [--quiet]
#             (no flags)  regenerate README.html + README.pdf from README.md
#             --check     exit 0 iff both siblings are no older than README.md (writes nothing)
#             --quiet     only print problems
#
# Inputs:   README.md; scripts/testing/export_docs_formats.sh
# Outputs:  README.html, README.pdf (regenerated), or an exit status in --check mode
# Side-effects: rewrites README.html / README.pdf; --check writes nothing
# Dependencies: bash; whatever export_docs_formats.sh needs (pandoc, weasyprint)
# Cross-references: docs/scripts/sync_readme_export.md, §11.4.59, §11.4.60, §11.4.6, §11.4.18, §1.1
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MODE="write"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) shift; ROOT="${1:?--root needs a value}" ;;
        --check) MODE="check" ;;
        --quiet) QUIET=1 ;;
        -h|--help) sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'sync_readme_export: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
err() { printf 'sync_readme_export: %s\n' "$*" >&2; }

[ -f "$ROOT/README.md" ] || { err "README.md not found under $ROOT"; exit 2; }
EXPORT="$ROOT/scripts/testing/export_docs_formats.sh"
[ -f "$EXPORT" ] || { err "missing $EXPORT — it owns the export pipeline; this script does not reimplement it"; exit 2; }

if [ "$MODE" = "check" ]; then
    # Parity is a mtime question and needs no write, so it is answered here directly rather than by
    # running the exporter with --check and parsing its whole class report.
    md="$ROOT/README.md"
    bad=0
    for ext in html pdf; do
        out="$ROOT/README.$ext"
        if [ ! -f "$out" ]; then err "README.$ext is missing"; bad=1
        elif [ "$md" -nt "$out" ]; then err "README.$ext is older than README.md"; bad=1
        fi
    done
    [ "$bad" -eq 0 ] && { say "README exports current (README.html, README.pdf)"; exit 0; }
    exit 1
fi

bash "$EXPORT" --root "$ROOT" >/dev/null 2>&1 || { err "export_docs_formats.sh failed — run it directly to see why"; exit 1; }

# Verify the wrapper actually achieved its contract instead of assuming the exporter covered README.
md="$ROOT/README.md"
for ext in html pdf; do
    out="$ROOT/README.$ext"
    [ -f "$out" ] || { err "README.$ext was not produced"; exit 1; }
    [ "$out" -nt "$md" ] || [ "$out" -nt "$EXPORT" ] || { err "README.$ext is still older than README.md"; exit 1; }
    [ "$(stat -c%s "$out")" -gt 1000 ] || { err "README.$ext looks degenerate ($(stat -c%s "$out") bytes)"; exit 1; }
done
say "README exports regenerated (README.html, README.pdf)"
exit 0
