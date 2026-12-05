#!/usr/bin/env bash
# generate_status_summary.sh -- the section 11.4.56 two-audience Status_Summary generator.
#
# Purpose
# -------
# Section 11.4.56 requires EVERY `docs/<domain>/<integration>/Status.md` to have a
# `Status_Summary.md` companion in a TWO-AUDIENCE format: page 1 for the domain team in plain
# language (no section-sign references, no gate names, no commit hashes, no repository paths), page 2
# for software engineers (all of those, plus the per-section inventory and the derivation
# provenance). The two pages must be GENUINELY DIFFERENT DOCUMENTS, not one document with two
# headings.
#
# Before this landed the mandated path did not exist: `docs/qa/mandated_artefact_audit_2026-12-05/
# AUDIT.md` (F1, row 11.4.56) recorded it as a SILENT GAP, one hand-made partial pair existed
# (`docs/codegraph/Status_Summary.md`, undated, generic, and stale against its source), and the
# composite parity gate `CM-DOCS-COMPOSITE-SYNC` carried a WARN saying a stale summary could not be
# regenerated "with no in-tree §11.4.56 generator". This file is that generator; the gate's WARN
# became a FAIL in the same change, exactly as its own header promised.
#
# This wrapper is DELIBERATELY thin: the derivation lives in
# `scripts/testing/generate_status_summary.py`. A second implementation here would be a
# byte-identical fork that drifts (section 11.4.251), so this file only locates python3 and forwards
# argv verbatim.
#
# Usage
# -----
#   scripts/testing/generate_status_summary.sh <Status.md path> [--write | --check]
#                                               [--export | --no-export]
#                                               [--audience NAME] [--root DIR] [--quiet]
#
#   <Status.md path>  the source document. Required, and it must be NAMED Status.md: the generator
#                     refuses to mint a summary from any other document, because the companion is
#                     defined as the summary OF a Status.md.
#   --write           (default) write `Status_Summary.md` beside the source; the section 11.4.44
#                     `**Revision:**` / `**Last modified:**` header is bumped only on a real content
#                     change (the header is never re-stamped on a no-op run).
#   --check           write nothing; exit 1 when the committed summary is absent or stale.
#                     This is the mode a gate or a commit hook calls.
#   --export          also regenerate the `.html` + `.pdf` siblings through
#                     `scripts/testing/export_docs_formats.sh` (the ONE exporter, never a second
#                     pandoc invocation). Default: export when the formats switch is ON.
#   --no-export       skip the format legs (Markdown only).
#   --audience NAME   the page 1 audience label (default: derived from the document's directory,
#                     e.g. `docs/codegraph/Status.md` -> "Codegraph"; override for a nicer label).
#   --root DIR        project root (default: two levels above the source's directory).
#   --quiet           suppress the per-run action line (the verdict line still prints).
#
# Inputs
#   The source `Status.md` (H1, header table, `## ` sections, markdown tables, dated event headings),
#   an optional hand-curated `## Plain-language summary` section (used VERBATIM on page 1 so curation
#   is preserved, never overwritten), and for the format legs the exporter + pandoc + weasyprint.
#
# Outputs
#   `Status_Summary.md` beside the source, plus `.html` + `.pdf` when exporting. One
#   `generate_status_summary: <VERDICT> -- <detail>` line on stdout.
#
# Side-effects
#   Writes the summary and (when exporting) its two siblings. Never edits `Status.md`, never
#   commits, never touches the database.
#
# Dependencies
#   bash >= 4, python3 >= 3.9; pandoc + weasyprint only for the format legs.
#
# Cross-references
#   Constitution.md section 11.4.56 (mandate), 11.4.45 (Status.md), 11.4.44 (revision header),
#   11.4.12 / 11.4.53 (sibling-summary discipline), 11.4.60 (composite parity gate), 11.4.106 (docs
#   chain), 11.4.6 / 11.4.222 (a degenerate export is refused, never installed), 1.1 (paired
#   mutation); scripts/testing/generate_status_summary.py (the engine), scripts/testing/
#   export_docs_formats.sh (the ONE exporter), scripts/gates/cm_docs_composite_sync.sh (the gate),
#   docs/scripts/generate_status_summary.md (the guide),
#   tests/testing/test_generate_status_summary.sh (the paired test).
#
# Exit codes
#   0  the summary is written / already current (and the exports are current when requested).
#   1  --check found the summary absent or stale.
#   2  usage or environment error.
#   3  EXPORT SKIPPED (UNVERIFIED): the formats switch is OFF, the exporter is missing, or it exited
#      0 without a non-degenerate pair. Deliberately NOT 0 -- a skipped export is not a PASS
#      (section 11.4.201(1)); the Markdown summary itself is still written.
#   4  internal refusal (for example page 1 still carries engineering vocabulary).
#   Otherwise the exporter's own non-zero status is propagated.
set -uo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)" || exit 2
ENGINE="$HERE/generate_status_summary.py"

case "${1:-}" in
    -h | --help)
        sed -n '2,80p' "${BASH_SOURCE[0]:-$0}"
        exit 0
        ;;
esac

if [ ! -f "$ENGINE" ]; then
    printf 'generate_status_summary: FATAL -- engine missing: %s\n' "$ENGINE" >&2
    exit 4
fi
if ! command -v python3 >/dev/null 2>&1; then
    printf 'generate_status_summary: FATAL -- python3 not on PATH (the engine needs >= 3.9)\n' >&2
    exit 2
fi

# -I: isolated (no PYTHON* env, no user site-packages, no CWD on sys.path).
# -B: never write __pycache__ into a documentation tree.
exec python3 -I -B "$ENGINE" "$@"
