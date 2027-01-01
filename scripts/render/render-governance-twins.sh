#!/usr/bin/env bash
# render-governance-twins.sh — §11.4.65 export-sync: deterministically regenerate the
# governance Markdown → {.html,.docx,.pdf} "twins" so the rendered siblings never drift
# from the canonical .md (the drift that left §11.4.237 absent from the renders).
#
# Reproducible + governed pipeline (reverse-engineered + verified against the operator's
# historical renders 2026-08-07; the operator's exact <head>/OpenDesign styling is
# reproduced byte-for-byte via assets/governance-template.html5 — HEAD diff = 0 for all
# five docs). Body uses the gfm reader (matches heading-IDs, suppresses colgroup widths,
# smart off — all verified by round-trip). One documented deviation from the pre-2026-08-07
# historical renders: those passed the HTML body through a non-standard post-step that
# escaped literal `"`→`&quot;`; this pipeline emits standard pandoc output (renders
# identically). See _tests/evidence/render58/ANALYSIS.md for the full forensic proof.
#
# Determinism: SOURCE_DATE_EPOCH pins docx/pdf timestamps. Pin weasyprint==69.0 to match
# the historical PDF Producer exactly (this host has 66.0 → Producer differs, content same).
set -euo pipefail

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
# Operator order 2026-10-26 ("stop exporting Markdown docs into other formats"): the constitution's ONE formats-export
# switch (config/formats_export.conf, default false) gates this exporter. OFF => announced skip, no twin is produced.
# shellcheck source=../formats_export_lib.sh
. "$ROOT/scripts/formats_export_lib.sh"
formats_export_gate render-governance-twins "${FORMATS_EXPORT_ROOT:-$ROOT}" || exit 0
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1785674948}"   # 2026-08-02T12:49:08Z (from historical docx core.xml)
PANDOC="${PANDOC:-pandoc}"                                    # pandoc 3.10 (3.10.1 is output-equivalent for this corpus)
TMPL="$ROOT/scripts/render/assets/governance-template.html5"  # operator head + OpenDesign styles, title/body parameterized
DOCS="${DOCS:-Constitution AGENTS CLAUDE GEMINI QWEN}"

command -v "$PANDOC" >/dev/null || { echo "FATAL: pandoc not found" >&2; exit 1; }
[ -f "$TMPL" ] || { echo "FATAL: template missing: $TMPL" >&2; exit 1; }

. "$ROOT/scripts/gates/lib/carrier_body.sh"
for d in $DOCS; do
  # WP5b: a carrier's twins render its FULL text (carrier_body); a thin root file is never the source.
  src="$(carrier_body "$ROOT" "$d.md")" || { echo "FATAL: full text of $d.md cannot be resolved" >&2; exit 1; }
  [ -f "$src" ] || { echo "skip (no source): $d.md" >&2; continue; }
  echo "[twins] $d → html/docx/pdf"
  "$PANDOC" "$src" -f gfm -t html5 -s \
    -M lang=en -M title="$d" -M pagetitle="$d" \
    -V pandoc-version=3.10 \
    --template="$TMPL" --wrap=auto \
    -o "$d.html"
  "$PANDOC" "$src" -f gfm -t docx -M lang=en -o "$d.docx"
  if command -v weasyprint >/dev/null 2>&1; then
    # PDF-only copy with repository-URL links (CON-PENDING-PDF-FILE-LINKS); $d.html keeps its relative links.
    # Relative links were resolved against the repo root (the html's directory); -u keeps that resource base.
    pdfsrc="$(mktemp "${TMPDIR:-/tmp}/twins-pdfsrc.XXXXXX")" || { echo "FATAL: mktemp failed" >&2; exit 1; }
    pdfout="$d.pdf.partial"
    if ! python3 -I "$ROOT/scripts/render/rebase_pdf_links.py" --dir . --root "$ROOT" "$d.html" >"$pdfsrc"; then
      echo "FATAL: rebase_pdf_links.py failed for $d; $d.pdf not installed" >&2
      rm -f "${pdfsrc:?}"; exit 1
    elif weasyprint -u "$ROOT/" "$pdfsrc" "$pdfout" 2>/dev/null; then
      # fail closed: the rendered PDF is read back; a file: target (or an unreadable PDF) refuses the install
      if fl="$(python3 -I "$ROOT/scripts/render/pdf_link_targets.py" --scheme file "$pdfout" 2>&1)" && [ -z "$fl" ]; then
        mv -f "$pdfout" "$d.pdf"
      else
        echo "FATAL: $d.pdf would carry file: link targets or is unreadable; not installed: $(printf '%s' "$fl" | head -2)" >&2
        rm -f "${pdfout:?}" "${pdfsrc:?}"; exit 1
      fi
    else echo "[twins] weasyprint failed for $d (pdf skipped)" >&2; rm -f "${pdfout:?}"; fi
    rm -f "${pdfsrc:?}"
  else
    echo "[twins] weasyprint absent — $d.pdf not regenerated" >&2
  fi
done
echo "[twins] done: $DOCS"
