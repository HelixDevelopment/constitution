#!/usr/bin/env bash
# export_docs_formats.sh -- the ONE §11.4.60 exporter: every documentation class
# Markdown -> .html + .pdf sibling.
#
# Purpose
# -------
# §11.4.60 requires the eight documentation classes to exist as `.md` + `.html` +
# `.pdf` and to be IN SYNC. Two things were missing in this repository, measured
# on 2026-12-04:
#   1. `ls docs/*.html docs/*.pdf` -> 0 files. The formats switch shipped OFF
#      (`config/formats_export.conf` `formats_export=false`, operator order
#      2026-10-26), so nothing was ever exported and nothing demanded it.
#   2. Even with the switch ON, the engine's own exporter
#      (`workable-items export --formats`) covers ONLY the four tracker docs
#      (Issues / Issues_Summary / Fixed / Fixed_Summary). Classes 5-8
#      (CONTINUATION.md, README.md, every Status.md, every Status_Summary.md)
#      had NO exporter at all.
# This script closes (2) by exporting EVERY class instance, and it makes (1)
# an explicit, machine-visible decision instead of a silent absence: the one
# formats switch is resolved through scripts/formats_export_lib.sh (never
# re-parsed here) and a disabled switch prints an announced SKIP.
#
# Usage
# -----
#   scripts/testing/export_docs_formats.sh [--check] [--only-stale]
#                                         [--root <dir>] [--quiet] [-h|--help]
#
#   --check        read-only: report every missing/stale sibling, write NOTHING.
#                  Exit 1 when any instance is missing or stale.
#   --only-stale   export only instances whose .html or .pdf is missing or older
#                  than its .md (default: export every instance).
#   --root <dir>   project root (default: git toplevel, else the directory two
#                  levels above this script).
#   --quiet        suppress per-file progress lines (the verdict lines still print).
#
# Inputs
#   * the eight §11.4.60 class instances under <root> (enumerated by
#     scripts/lib/doc_class_set.sh -- the single owner of that list).
#   * scripts/formats_export_lib.sh (the ONE formats-export switch).
#   * pandoc + weasyprint on PATH.
#
# Outputs
#   <doc>.html and <doc>.pdf beside every class instance. Each output is
#   written to a temp file and renamed into place (never a half-written sibling)
#   and is VERIFIED non-degenerate before the rename: HTML must end in `</html>`
#   and exceed 1 KiB, PDF must start with the `%PDF-` header and exceed 1 KiB.
#   A sibling that would fail verification is NOT installed and the run FAILs --
#   no placeholder or empty file is ever left behind (§11.4.222/§11.4.6).
#   Before the PDF leg, the generated HTML passes through
#   scripts/testing/escape_unknown_html_tags.py, which escapes NON-HTML
#   placeholder tags (`<pid>`, `<N>`, `<real uid>`, ...) that the source
#   Markdown legitimately contains as literal text and that pandoc would
#   otherwise emit as raw, unpaired elements (measured 2026-12-04: 9 such
#   defects in Fixed.html, 2 in README.html). Real HTML the authors wrote is
#   preserved; that step also ASSERTS the sanitizer is stable (a second pass
#   must be byte-identical) and that no uppercase (non-HTML) element name
#   survives, so a silent regression in either direction FAILs the export.
#
# Side-effects
#   Writes the .html/.pdf siblings above (never `--check`). Never touches a
#   `.md`, never touches the database, never commits, never pushes.
#
# Dependencies
#   bash, pandoc (>= 2.x), weasyprint, find, sed. Optional: git (to locate root).
#
# Cross-references
#   Constitution.md §11.4.60 (mandate), §11.4.12, §11.4.44, §11.4.53, §11.4.56,
#   §11.4.59, §12.10; scripts/lib/doc_class_set.sh (class enumeration);
#   scripts/formats_export_lib.sh (the switch); scripts/testing/sync_issues_docs.sh
#   (the wrapper that calls this as its formats stage);
#   scripts/gates/cm_docs_composite_sync.sh (mtime-parity gate);
#   docs/scripts/export_docs_formats.md (operator guide);
#   docs/notes/export-toolchain.md (measured toolchain availability);
#   tests/test_export_docs_formats.sh (paired test).
#
# Exit codes
#   0  every class instance has fresh, verified siblings (or --check found none
#      stale).
#   1  --check found at least one missing/stale sibling.
#   2  usage / environment error (root or sibling library missing).
#   3  formats switch is OFF -- UNVERIFIED, deliberately NOT 0: a disabled switch
#      is not compliance (§11.4.201(1) false-pass guard, §11.4.106(E) announced
#      skip). Enable via DOCS_EXPORT=1 or `enabled=1` in
#      <root>/docs/context/doc_export.policy.
#   4  toolchain absent (pandoc and/or weasyprint not on PATH) -- nothing faked.
#   5  an export failed, or a produced sibling failed its non-degeneracy check.
#   6  the HTML sanitizer is missing or behaved inconsistently (a fail-closed
#      guard: an HTML export that mangles source placeholders is not shipped).
#
# Last verified: 2026-12-04

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
CONST_DIR="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"

DO_CHECK=0
ONLY_STALE=0
QUIET=0
ROOT=""
EXTRA_MDS=()   # --extra-md: documents OUTSIDE the §11.4.60 class set (the root governance twins)

usage() { sed -n '2,88p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; }

err() { printf 'export_docs_formats: %s\n' "$*" >&2; }
say() { [ "$QUIET" -eq 1 ] || printf 'export_docs_formats: %s\n' "$*"; }
die() { local c="$1"; shift; err "$*"; exit "$c"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --check) DO_CHECK=1 ;;
        --only-stale) ONLY_STALE=1 ;;
        --quiet) QUIET=1 ;;
        --root) [ $# -ge 2 ] || die 2 "--root needs a value"; ROOT="$2"; shift ;;
        --extra-md) [ $# -ge 2 ] || die 2 "--extra-md needs a path"; EXTRA_MDS+=("$2"); shift ;;
        -h | --help) usage; exit 0 ;;
        *) die 2 "unknown argument: $1 (try --help)" ;;
    esac
    shift
done

if [ -z "$ROOT" ]; then
    ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
    [ -n "$ROOT" ] || ROOT="$CONST_DIR"
fi
[ -d "$ROOT" ] || die 2 "root not found: $ROOT"

CLASS_LIB="${SCRIPT_DIR}/../lib/doc_class_set.sh"
[ -r "$CLASS_LIB" ] || die 2 "class-set library missing: $CLASS_LIB"
# shellcheck source=/dev/null
. "$CLASS_LIB"

SWITCH_LIB="${SCRIPT_DIR}/../formats_export_lib.sh"
[ -r "$SWITCH_LIB" ] || die 2 "formats-export switch library missing: $SWITCH_LIB"
# shellcheck source=/dev/null
. "$SWITCH_LIB"

# The HTML sanitizer (escapes non-HTML placeholder tags). Absent => fail closed
# (exit 6): an export that mangles source placeholders is not shipped.
SANITIZER="${SCRIPT_DIR}/escape_unknown_html_tags.py"
[ -r "$SANITIZER" ] || die 6 "html sanitizer missing: $SANITIZER (refusing to export: pandoc would emit source placeholders as bogus HTML elements)"
REBASER="${SCRIPT_DIR}/../render/rebase_pdf_links.py"
[ -r "$REBASER" ] || die 6 "pdf link rebaser missing: $REBASER (refusing to export PDFs that would carry file:// link targets)"

# --- the ONE switch: resolved, announced, never re-parsed here -----------------
switch_answer="$(formats_export_resolve "$ROOT")"
switch_state="${switch_answer%% *}"
switch_source="${switch_answer#* }"
[ -n "$switch_state" ] || switch_state="0"

if [ "$switch_state" != "1" ]; then
    # Announced skip with a distinct exit code: a disabled switch is UNVERIFIED,
    # not a PASS. This is the defect that made §11.4.60 unenforced (§11.4.106(E)).
    printf 'export_docs_formats: SKIPPED (UNVERIFIED, exit 3) -- formats switch is OFF (source: %s).\n' "$switch_source"
    printf 'export_docs_formats: no .html/.pdf sibling was produced and none was faked; the .md files stay the source of truth.\n'
    printf 'export_docs_formats: enable with DOCS_EXPORT=1, or a line "enabled=1" in %s/docs/context/doc_export.policy.\n' "$ROOT"
    exit 3
fi

# --- toolchain: measured, never assumed ---------------------------------------
missing=""
for tool in pandoc weasyprint; do
    command -v "$tool" >/dev/null 2>&1 || missing="${missing}${missing:+, }${tool}"
done
if [ -n "$missing" ]; then
    printf 'export_docs_formats: TOOLCHAIN ABSENT (exit 4) -- not on PATH: %s.\n' "$missing"
    printf 'export_docs_formats: nothing was exported and nothing was faked; install the tools and re-run.\n'
    exit 4
fi

# --- per-instance work ---------------------------------------------------------
stale_count=0
missing_count=0
written=0
failed=0
checked=0

is_stale() { # <md> <html> <pdf>  -- rc 0 when a sibling is absent or older than the md
    local md="$1" html="$2" pdf="$3"
    [ -f "$html" ] || return 0
    [ -f "$pdf" ] || return 0
    [ ! "$html" -ot "$md" ] || return 0
    [ ! "$pdf" -ot "$md" ] || return 0
    return 1
}

verify_html() { # <path> -- rc 0 when a real, non-degenerate HTML document
    [ -s "$1" ] || return 1
    [ "$(wc -c <"$1" | tr -d ' ')" -gt 1024 ] || return 1
    tail -c 64 "$1" | grep -qi '</html>' || return 1
    return 0
}

verify_pdf() { # <path> -- rc 0 when a real PDF (magic header + size floor)
    [ -s "$1" ] || return 1
    [ "$(wc -c <"$1" | tr -d ' ')" -gt 1024 ] || return 1
    [ "$(head -c 5 "$1" 2>/dev/null)" = "%PDF-" ] || return 1
    return 0
}

export_one() { # <md> -- export html+pdf atomically and verify both
    local md="$1" html pdf tmpd title rc=0
    local sib
    sib="$(doc_sibling_paths "$md")"
    html="${sib%%$'\t'*}"
    pdf="${sib##*$'\t'}"
    tmpd="$(mktemp -d "${TMPDIR:-/tmp}/docfmt.XXXXXX")" || { err "mktemp failed"; return 1; }
    # shellcheck disable=SC2064
    trap "rm -rf '${tmpd}'" RETURN
    title="$(basename "${md%.md}")"
    if ! pandoc --standalone -f markdown-yaml_metadata_block -t html5 \
            --metadata "title=$title" -o "${tmpd}/raw.html" "$md" 2>"${tmpd}/pandoc.err"; then
        err "pandoc failed for $md: $(tr '\n' ' ' <"${tmpd}/pandoc.err" | cut -c1-300)"
        rm -rf "${tmpd:?must be non-empty}"; return 1
    fi
    # Sanitize: escape NON-HTML placeholder tags the source Markdown contains as
    # literal text (<pid>, <N>, <real uid>, <CANONICAL_PATCH_OPTS>, ...), which
    # pandoc would otherwise emit as raw unpaired elements (measured 2026-12-04:
    # 9 such defects in Fixed.html, 2 in README.html). Real HTML is preserved.
    if ! python3 "${SANITIZER}" "${tmpd}/raw.html" >"${tmpd}/out.html" 2>"${tmpd}/san.err"; then
        err "html sanitizer failed for $md: $(tr '\n' ' ' <"${tmpd}/san.err" | cut -c1-300)"
        rm -rf "$tmpd"; return 1
    fi
    # Stability assertion: the sanitizer must be IDEMPOTENT (a second pass byte
    # identical) -- a drifting filter would silently rewrite content on every run.
    if ! python3 "${SANITIZER}" "${tmpd}/out.html" >"${tmpd}/out2.html" 2>/dev/null \
            || ! cmp -s "${tmpd}/out.html" "${tmpd}/out2.html"; then
        err "html sanitizer is not idempotent for $md (refusing to ship a drifting export)"
        rm -rf "$tmpd"; return 1
    fi
    # Residual check: no UPPERCASE (therefore non-HTML) element name may survive.
    if grep -oE '<[A-Z][A-Za-z0-9_]*' "${tmpd}/out.html" | grep -qv '<!DOCTYPE'; then
        err "html still carries an uppercase placeholder tag for $md: $(grep -oE '<[A-Z][A-Za-z0-9_]*' "${tmpd}/out.html" | head -3 | tr '\n' ' ')"
        rm -rf "$tmpd"; return 1
    fi
    if ! verify_html "${tmpd}/out.html"; then
        err "html verification FAILED for $md (empty or not a complete document)"
        rm -rf "$tmpd"; return 1
    fi
    # PDF-only copy: relative links become repository URLs (or lose their href), so the PDF never carries a
    # file://<render dir> target (CON-PENDING-PDF-FILE-LINKS). The .html sibling keeps its relative links.
    mdrel="$(realpath --relative-to="$ROOT" "$(dirname "$md")" 2>/dev/null)" || mdrel=".."
    if ! python3 -I "${REBASER}" --dir "$mdrel" --root "$ROOT" "${tmpd}/out.html" >"${tmpd}/pdf_in.html" 2>"${tmpd}/rebase.err"; then
        err "link rebasing failed for $md: $(tr '\n' ' ' <"${tmpd}/rebase.err" | cut -c1-300)"
        rm -rf "$tmpd"; return 1
    fi
    if ! weasyprint "${tmpd}/pdf_in.html" "${tmpd}/out.pdf" 2>"${tmpd}/weasy.err"; then
        err "weasyprint failed for $md: $(tr '\n' ' ' <"${tmpd}/weasy.err" | cut -c1-300)"
        rm -rf "$tmpd"; return 1
    fi
    # fail closed: read the PDF back; a file: link target, or a PDF the reader cannot read, refuses the export
    if ! fl="$(python3 -I "${SCRIPT_DIR}/../render/pdf_link_targets.py" --scheme file "${tmpd}/out.pdf" 2>&1)" || [ -n "$fl" ]; then
        err "pdf link check FAILED for $md (file: link target or unreadable PDF): $(printf '%s' "$fl" | head -2 | tr '\n' ' ' | cut -c1-300)"
        rm -rf "$tmpd"; return 1
    fi
    if ! verify_pdf "${tmpd}/out.pdf"; then
        err "pdf verification FAILED for $md (no %PDF- header or too small)"
        rm -rf "$tmpd"; return 1
    fi
    # install: write-temp-then-rename, so a reader never sees a partial sibling
    if ! cp "${tmpd}/out.html" "${html}.tmp.$$" || ! mv -f "${html}.tmp.$$" "$html"; then
        err "could not install $html"; rm -rf "$tmpd"; return 1
    fi
    if ! cp "${tmpd}/out.pdf" "${pdf}.tmp.$$" || ! mv -f "${pdf}.tmp.$$" "$pdf"; then
        err "could not install $pdf"; rm -rf "$tmpd"; return 1
    fi
    rm -rf "$tmpd"
    say "wrote $(realpath --relative-to="$ROOT" "$html" 2>/dev/null || printf '%s' "$html") ($(wc -c <"$html" | tr -d ' ') B) + .pdf ($(wc -c <"$pdf" | tr -d ' ') B)"
    return "$rc"
}

say "root=$ROOT  switch=ON (source: $switch_source)  $(doc_fleet_summary "$ROOT")"

# A fixed class that is absent is REPORTED, never silently excluded from the
# count (§11.4.201(6): an absent instance and a clean instance must not look
# the same).
while IFS= read -r absent; do
    [ -n "$absent" ] || continue
    missing_count=$((missing_count + 1))
    printf 'export_docs_formats: CLASS ABSENT -- %s (a §11.4.60 fixed class instance does not exist in this repository)\n' \
        "${absent#"$ROOT"/}"
done < <(doc_class_missing_fixed "$ROOT")

# process_one <md> -- the per-instance work, shared by §11.4.60 class instances AND --extra-md documents
# so a governance twin is exported by the SAME sanitizer and verified by the SAME checks (§11.4.227).
process_one() {
    local md="$1" sib html pdf
    checked=$((checked + 1))
    sib="$(doc_sibling_paths "$md")"
    html="${sib%%$'\t'*}"
    pdf="${sib##*$'\t'}"
    if is_stale "$md" "$html" "$pdf"; then
        stale_count=$((stale_count + 1))
        if [ "$DO_CHECK" -eq 1 ]; then
            if [ ! -f "$html" ] || [ ! -f "$pdf" ]; then
                printf 'export_docs_formats: MISSING -- %s (html=%s pdf=%s)\n' \
                    "${md#"$ROOT"/}" \
                    "$([ -f "$html" ] && echo present || echo ABSENT)" \
                    "$([ -f "$pdf" ] && echo present || echo ABSENT)"
            else
                printf 'export_docs_formats: STALE -- %s (sibling older than the .md)\n' "${md#"$ROOT"/}"
            fi
            return 0   # in check mode one report per document is enough; never `continue` from a function
        fi
        if export_one "$md"; then
            written=$((written + 1))
        else
            failed=$((failed + 1))
        fi
    elif [ "$ONLY_STALE" -eq 0 ] && [ "$DO_CHECK" -eq 0 ]; then
        if export_one "$md"; then
            written=$((written + 1))
        else
            failed=$((failed + 1))
        fi
    else
        say "fresh -- ${md#"$ROOT"/}"
    fi
}

while IFS= read -r md; do
    [ -n "$md" ] || continue
    process_one "$md"
done < <(doc_class_instances "$ROOT")

# Governance twins: documents the Twins badge (§11.4.59) demands siblings for but which the §11.4.60 class
# set does not contain. Measured 2026-12-04: only README had siblings, so the badge read 1/7 RED because
# nothing ever produced the other six and nothing reported their absence.
for md in "${EXTRA_MDS[@]+"${EXTRA_MDS[@]}"}"; do
    [ -n "$md" ] || continue
    case "$md" in /*) : ;; *) md="$ROOT/$md" ;; esac
    if [ ! -f "$md" ]; then
        # an ABSENT document is reported by name, never silently skipped (§11.4.201(6))
        printf 'export_docs_formats: EXTRA ABSENT -- %s (named by --extra-md but not present; nothing exported for it)\n' "${md#"$ROOT"/}"
        continue
    fi
    process_one "$md"
done

if [ "$failed" -gt 0 ]; then
    printf 'export_docs_formats: FAIL -- %s export(s) failed; see the errors above. Nothing fake was installed.\n' "$failed"
    exit 5
fi

if [ "$DO_CHECK" -eq 1 ]; then
    if [ "$stale_count" -gt 0 ]; then
        printf 'export_docs_formats: FAIL -- %s of %s class instance(s) missing or stale; run without --check to regenerate.\n' \
            "$stale_count" "$checked"
        exit 1
    fi
    printf 'export_docs_formats: PASS -- %s class instance(s) all have fresh .html + .pdf siblings.\n' "$checked"
    exit 0
fi

printf 'export_docs_formats: PASS -- %s class instance(s) checked, %s exported, 0 failed.\n' "$checked" "$written"
exit 0
