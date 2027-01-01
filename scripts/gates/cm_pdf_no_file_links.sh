#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_pdf_no_file_links.sh -- gate: a generated governance PDF carries no file:// link target.
# Purpose:  WeasyPrint turned every relative markdown link into file://<render dir>/...; the PDFs then leaked
#           the rendering machine's path and the links were dead (CON-PENDING-PDF-FILE-LINKS, measured
#           2026-12-31: 1636 such targets in 7 PDFs).  This gate lists them.
# Usage:    cm_pdf_no_file_links.sh [FILE.pdf ...]     (default: the seven root governance PDFs; a default PDF
#           that is missing is reported and is BLIND -- 1 of 7 present never passes)
# Exit:     0 PASS (every PDF readable, none has a file: target) | 1 FAIL (offenders listed, first 5 per PDF)
#           | 2 BLIND (no PDF to inspect, a default PDF is missing, or a PDF is unreadable: header-only,
#           truncated, encrypted, no page object, an undecodable or unsupported-filter stream, /Launch /GoToR
#           /JavaScript /JS /XFA /Base or an indirect /URI -- never a pass; rules in docs/scripts/pdf_link_targets.md)
# Reader:   scripts/render/pdf_link_targets.py (decompresses object streams; a raw byte search sees nothing).
# Cross-references: §11.4.65, §11.4.201, scripts/render/rebase_pdf_links.py, tests/test_pdf_no_file_links.sh
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
READER="$ROOT/scripts/render/pdf_link_targets.py"
if [ $# -eq 0 ]; then
    set --
    missing=0
    for d in Constitution CLAUDE AGENTS QWEN GEMINI README CHANGELOG; do
        if [ -f "$ROOT/$d.pdf" ]; then set -- "$@" "$ROOT/$d.pdf"; else echo "BLIND: default governance PDF missing: $ROOT/$d.pdf"; missing=1; fi
    done
fi
[ $# -gt 0 ] || { echo "BLIND: no PDF to inspect"; exit 2; }
fail=0; blind="${missing:-0}"
for p in "$@"; do
    out="$(python3 -I "$READER" --scheme file "$p" 2>&1)"; rc=$?
    if [ "$rc" -ne 0 ]; then echo "BLIND: $p unreadable: $out"; blind=1; continue; fi
    if [ -n "$out" ]; then
        echo "FAIL: $p carries $(printf '%s\n' "$out" | wc -l) file: link target(s), e.g.:"
        printf '%s\n' "$out" | head -5 | sed 's/^/    /'
        fail=1
    else
        echo "ok:   $p"
    fi
done
[ "$fail" -eq 1 ] && exit 1
[ "$blind" -eq 1 ] && exit 2
echo "PASS: no file: link target in $# PDF(s)"; exit 0
