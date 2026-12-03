#!/usr/bin/env bash
# generate_summaries.sh -- regenerate docs/Issues_Summary.md + docs/Fixed_Summary.md
# from the workable-items SQLite single source of truth, deterministically, with
# a staleness mode that writes nothing.
#
# Purpose
# -------
# §11.4.12 / §11.4.53 / §11.4.60 require the two short-form summaries to be
# REGENERATED from the database whenever the trackers change, never hand-edited.
# §11.4.54 / §11.4.55 pin their column contract (ATM-ID-leftmost/open columns;
# the closed archive keeps `# | Level | Status | Type | Fixed-In Tag(s) |
# One-line description`). §11.4.44 requires a monotonic revision header on both.
#
# This script is the missing `scripts/` entry point for that pipeline. It does
# NOT re-implement the renderer: the ONE canonical renderer is the engine
# (`workable-items export`, scripts/workable-items/cmd/workable-items/export.go).
# A second renderer here would be a byte-identical fork that drifts (§11.4.251),
# so this script DRIVES the engine and adds only what the engine does not do:
#   * a guarded temp render (the committed trackers Issues.md / Fixed.md are
#     never touched by this script -- only the two summaries are copied out);
#   * the §11.4.44 revision header, via scripts/testing/generate_summaries.py
#     (the same never-regress / bump-only-on-real-change rule export_revision.go
#     applies to the trackers);
#   * `--check`: exit 1 when a committed summary is stale versus the database,
#     writing nothing (usable as a pre-build / pre-commit gate).
#
# Usage
# -----
#   scripts/testing/generate_summaries.sh [--write] [--check]
#                                        [--db <path>] [--docs-dir <path>]
#                                        [--quiet]
#
#   --write      (default) regenerate both summaries in place.
#   --check      write nothing; exit 1 if either summary is missing or stale.
#   --db         workable-items DB (default <root>/docs/workable_items.db).
#   --docs-dir   output directory   (default <root>/docs).
#   --quiet      suppress the per-document action lines (errors still print).
#   -h|--help    this text.
#
# Inputs
#   * the SQLite DB (the ONLY source of truth -- the Markdown is never parsed).
#   * the workable-items binary: $WORKABLE_ITEMS_BIN, else
#     <root>/scripts/workable-items/bin/workable-items, else `workable-items`
#     on PATH.
#
# Outputs
#   --write: docs/Issues_Summary.md and docs/Fixed_Summary.md (with §11.4.44
#            header). --check: a verdict on stdout/stderr only.
#
# Side-effects
#   Creates and removes one guarded temp directory under ${TMPDIR:-/tmp}
#   (requires TMPDIR to be absolute and at least 3 components deep, §11.4.287).
#   Never writes the trackers, never touches the DB, never commits.
#
# Dependencies
#   bash, mktemp, python3, sqlite3 (via the engine), the workable-items binary.
#   Optional: scripts/lib/safe_rm.sh (used for the guarded cleanup when present).
#
# Cross-references
#   Constitution.md §11.4.12, §11.4.44, §11.4.53, §11.4.54, §11.4.55,
#   §11.4.60, §11.4.93, §11.4.251, §11.4.287, §11.4.6.
#   scripts/testing/generate_summaries.py, scripts/testing/sync_issues_docs.sh,
#   scripts/workable-items/cmd/workable-items/export.go,
#   docs/scripts/generate_summaries.md.
#
# Exit codes
#   0 success / up to date   1 stale (--check only)   2 usage or missing binary
#   3 engine (export) failed 4 header reconciliation failed   5 missing input
#
# Last verified: 2026-12-03

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT_DIR="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"

DB_PATH="${ROOT_DIR}/docs/workable_items.db"
DOCS_DIR="${ROOT_DIR}/docs"
MODE="write"
QUIET=0

usage() {
    sed -n '2,70p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

die() {
    local code="$1"
    shift
    printf 'generate_summaries: %s\n' "$*" >&2
    exit "$code"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --write) MODE="write" ;;
        --check) MODE="check" ;;
        --quiet) QUIET=1 ;;
        --db)
            [ $# -ge 2 ] || die 2 "--db needs a value"
            DB_PATH="$2"
            shift
            ;;
        --docs-dir)
            [ $# -ge 2 ] || die 2 "--docs-dir needs a value"
            DOCS_DIR="$2"
            shift
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            die 2 "unknown argument: $1 (try --help)"
            ;;
    esac
    shift
done

# --- resolve the canonical engine (never a private renderer) -----------------
resolve_engine() {
    local candidate
    if [ -n "${WORKABLE_ITEMS_BIN:-}" ]; then
        candidate="${WORKABLE_ITEMS_BIN}"
        [ -x "$candidate" ] || die 2 "WORKABLE_ITEMS_BIN is not executable: $candidate"
        printf '%s\n' "$candidate"
        return 0
    fi
    candidate="${ROOT_DIR}/scripts/workable-items/bin/workable-items"
    if [ -x "$candidate" ]; then
        printf '%s\n' "$candidate"
        return 0
    fi
    candidate="$(command -v workable-items 2>/dev/null || true)"
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then
        printf '%s\n' "$candidate"
        return 0
    fi
    die 2 "workable-items engine not found (set WORKABLE_ITEMS_BIN, or build scripts/workable-items/bin/workable-items)"
}

[ -f "$DB_PATH" ] || die 5 "database not found: $DB_PATH"
[ -d "$DOCS_DIR" ] || die 5 "docs directory not found: $DOCS_DIR"
command -v python3 >/dev/null 2>&1 || die 2 "python3 not found on PATH"

ENGINE="$(resolve_engine)"
HEADER_HELPER="${SCRIPT_DIR}/generate_summaries.py"
[ -f "$HEADER_HELPER" ] || die 5 "header helper not found: $HEADER_HELPER"

# --- guarded temp directory (§11.4.287: absolute, >= 3 components) -----------
# D17 (operator decision 2026-12-03): when TMPDIR is NOT set, do not default to
# / — resolve the project's work-data root through scripts/lib/helix_work_dir.sh
# (which prefers a large volume and refuses relative/unwritable roots). An explicit
# TMPDIR is always honoured verbatim, so existing behaviour and tests are unchanged.
if [ -z "${TMPDIR:-}" ]; then
    _HWDLIB="${SCRIPT_DIR}/../lib/helix_work_dir.sh"
    if [ -r "$_HWDLIB" ]; then
        # shellcheck source=../lib/helix_work_dir.sh
        . "$_HWDLIB"
        TMPDIR="$( helix_work_subdir tmp )" || die 5 "helix_work_subdir tmp failed"
        export TMPDIR
    fi
fi
TMP_BASE="${TMPDIR:-/tmp}"
case "$TMP_BASE" in
    /*) ;;
    *) die 2 "TMPDIR must be an absolute path (got: $TMP_BASE)" ;;
esac
case "$TMP_BASE" in
    /?*/?*) ;;
    *) die 2 "TMPDIR is too shallow (need >= 3 components): $TMP_BASE" ;;
esac
[ -d "$TMP_BASE" ] || die 5 "TMPDIR does not exist: $TMP_BASE"

RENDER_DIR="$(mktemp -d "${TMP_BASE}/generate-summaries.XXXXXXXX")"
[ -n "$RENDER_DIR" ] && [ -d "$RENDER_DIR" ] || die 4 "mktemp failed"

cleanup() {
    if [ -n "${RENDER_DIR:-}" ] && [ -d "$RENDER_DIR" ]; then
        if [ -f "${ROOT_DIR}/scripts/lib/safe_rm.sh" ]; then
            # shellcheck source=/dev/null
            if . "${ROOT_DIR}/scripts/lib/safe_rm.sh" 2>/dev/null; then
                safe_rm_rf "$RENDER_DIR" >/dev/null 2>&1 || true
            else
                rm -rf -- "${RENDER_DIR:?}" 2>/dev/null || true
            fi
        else
            rm -rf -- "${RENDER_DIR:?}" 2>/dev/null || true
        fi
    fi
}
trap cleanup EXIT INT TERM

# --- render both summaries through the engine -------------------------------
# The engine writes all four documents into the temp directory; only the two
# summaries are ever copied out, so the committed trackers cannot be clobbered.
# In --check mode nothing is copied out at all: the temp render is compared with
# the committed files and discarded, so its "wrote ..." lines are not echoed
# (they would read as if the real documents had been rewritten).
ENGINE_ARGS=(export --db "$DB_PATH" --out-dir "$RENDER_DIR" --no-formats)
if ! engine_out="$("$ENGINE" "${ENGINE_ARGS[@]}" 2>&1)"; then
    printf '%s\n' "$engine_out" >&2
    die 3 "engine export failed (no summary written)"
fi
if [ "$MODE" = "write" ] && [ "$QUIET" -eq 0 ]; then
    printf '%s\n' "$engine_out" | sed 's/^/generate_summaries: engine: /'
fi
if [ "$MODE" = "check" ] && [ "$QUIET" -eq 0 ]; then
    echo "generate_summaries: rendered to a guarded temp dir; comparing, writing nothing"
fi

status=0
for pair in "Issues_Summary.md:open" "Fixed_Summary.md:closed"; do
    name="${pair%%:*}"
    rendered="${RENDER_DIR}/${name}"
    target="${DOCS_DIR}/${name}"
    [ -f "$rendered" ] || die 3 "engine did not produce $rendered"

    helper_args=(--rendered "$rendered" --target "$target" --label "$name")
    if [ "$MODE" = "check" ]; then
        helper_args+=(--check)
    else
        helper_args+=(--write)
    fi
    [ "$QUIET" -eq 1 ] && helper_args+=(--quiet)

    set +e
    python3 "$HEADER_HELPER" "${helper_args[@]}"
    rc=$?
    set -e
    case "$rc" in
        0) ;;
        1) status=1 ;;
        *) die 4 "header reconciliation failed for $name (rc=$rc)" ;;
    esac
done

if [ "$MODE" = "check" ]; then
    if [ "$status" -eq 0 ]; then
        [ "$QUIET" -eq 0 ] && echo "generate_summaries: both summaries are up to date with the database"
        exit 0
    fi
    die 1 "one or more summaries are STALE versus the database (run without --check to regenerate)"
fi

exit 0
