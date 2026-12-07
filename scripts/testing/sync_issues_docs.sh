#!/usr/bin/env bash
# sync_issues_docs.sh -- the single doc-sync entry point for the workable-items
# document set: trackers -> summaries -> (gated) HTML/PDF siblings.
#
# Purpose
# -------
# §11.4.22 / §11.4.60 require ONE command that brings the workable-items
# document set back into sync from the SQLite single source of truth, so no
# human has to remember stage order. Until now there was no such scripts/
# entry point (a `scripts/testing/sync_issues_docs.sh` was expected but absent),
# which is how the committed summaries drifted 581/12 against a database
# holding 569/24 open/closed items.
#
# Stages, in this exact order (each stage's failure stops the run):
#   1. BADGES      -- scripts/testing/update_readme_badges.sh rewrites README.md's
#                     badge row from scripts/badges/compute_badges.sh, then proves the
#                     rewrite converged. The row is the project's first claim about
#                     itself and its Readiness badge is the production-release signal
#                     (§11.4.259/§11.4.260), so it is refreshed HERE and never typed
#                     by hand. Under --check it verifies without writing. It runs
#                     BEFORE the formats export so the exported README twins carry the
#                     same row. A tree without scripts/badges/ reports SKIPPED, never
#                     a silent pass.
#   2. TRACKERS    -- `workable-items sync db-to-md` regenerates docs/Issues.md
#                     and docs/Fixed.md from the database.
#   3. SUMMARIES   -- scripts/testing/generate_summaries.sh regenerates
#                     docs/Issues_Summary.md and docs/Fixed_Summary.md.
#   4. DOC LINKS   -- scripts/testing/update_readme_doc_links.sh rewrites the
#                     §11.4.57 `Tracked-Items + Status Documents` table in README.md from
#                     each document's own §11.4.44 header. §11.4.57 requires this
#                     generator to be invoked FROM this wrapper; measured 2026-12-08 it
#                     was invoked only from scripts/release/release_all.sh, so README's
#                     two generated sections had TWO writer paths and only one of them
#                     was the sync wrapper (efficiency audit v77 acceptance condition 3).
#                     It runs AFTER the summaries (which BUMP those headers — before them
#                     the table is one revision stale on every run) and BEFORE the formats
#                     export, so the exported README twins carry the final table. A tree
#                     without the generator reports SKIPPED, never a silent pass; a
#                     document with no §11.4.44 header is reported and fails the stage
#                     (exit 9), never filled with a guess.
#   5. FORMATS     -- every §11.4.60 documentation class exported to .html + .pdf
#                     by scripts/testing/export_docs_formats.sh (the ONE exporter
#                     for all eight classes -- the engine's own `export` covers
#                     only the four tracker docs). That exporter owns the ONE
#                     formats-export switch and never fakes a sibling: switch OFF
#                     => exit 3 (UNVERIFIED), tools absent => exit 4. THIS stage
#                     reports exactly what happened: EXPORTED <n> (it wrote
#                     files), CHECK PASS <n>, or SKIPPED with a reason. It never
#                     prints SKIPPED for a run that produced siblings.
#
# Usage
# -----
#   scripts/testing/sync_issues_docs.sh [--check] [--skip-trackers]
#                                       [--skip-formats] [--db <path>]
#                                       [--docs-dir <path>] [--quiet]
#
#   --check          pass the staleness check through (writes nothing; exit 1
#                    when any summary OR any HTML/PDF sibling is stale, exit 7
#                    when the formats legs cannot be verified). Implies
#                    --skip-trackers because a check must not mutate anything.
#   --skip-trackers  do not run stage 1 (leaves docs/Issues.md, docs/Fixed.md
#                    untouched -- use when another owner is mid-write).
#   --skip-formats   do not run stage 3 (explicit operator opt-out).
#   --db, --docs-dir, --quiet   forwarded to the stages.
#   -h|--help        this text.
#
# Inputs
#   * docs/workable_items.db (the only source of truth).
#   * the workable-items binary ($WORKABLE_ITEMS_BIN | scripts/workable-items/
#     bin/workable-items | PATH).
#
# Outputs
#   README.md (stage 0, its badge row), docs/{Issues,Fixed}.md (stage 1),
#   docs/{Issues,Fixed}_Summary.md (stage 2), and their siblings (stage 3, gated).
#   --check writes nothing.
#
# Side-effects
#   Rewrites the documents listed above. Never touches the database, never
#   commits, never pushes.
#
# Dependencies
#   bash, python3, the workable-items binary; optionally pandoc + weasyprint
#   for stage 3 (absence is reported, never faked).
#
# Cross-references
#   Constitution.md §11.4.12, §11.4.22, §11.4.53, §11.4.60, §11.4.65, §11.4.6.
#   scripts/testing/generate_summaries.sh, scripts/formats_export_lib.sh,
#   scripts/workable-items/cmd/workable-items/export.go,
#   docs/scripts/sync_issues_docs.md.
#
# Exit codes
#   0 success (including an honest formats SKIP)   1 stale (--check only)
#   2 usage / missing binary   3 stage 2 (trackers) failed   4 stage 3 (summaries) failed
#   5 missing input   6 stage 5 (formats) failed
#   7 formats UNVERIFIED (--check only: the switch is OFF or the exporter's
#     toolchain is absent, so the .html/.pdf legs were NOT verified -- a run that
#     cannot verify must not report the compliance the unverified stage implied)
#   8 badge stage failed (stage 1: the README badge row could not be refreshed
#     into agreement with compute_badges.sh, or --check found it stale)
#   9 doc-link stage failed (stage 4: the README doc-link table is stale, could not
#     be verified, or a document carries no §11.4.44 header to read a row from)
#
# Last verified: 2026-12-04

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT_DIR="$(cd -- "${SCRIPT_DIR}/../.." && pwd -P)"

DB_PATH="${ROOT_DIR}/docs/workable_items.db"
DOCS_DIR="${ROOT_DIR}/docs"
DO_CHECK=0
SKIP_TRACKERS=0
SKIP_FORMATS=0
QUIET=0

usage() {
    sed -n '2,60p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

die() {
    local code="$1"
    shift
    printf 'sync_issues_docs: %s\n' "$*" >&2
    exit "$code"
}

log() {
    [ "$QUIET" -eq 1 ] || printf 'sync_issues_docs: %s\n' "$*"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --check)
            DO_CHECK=1
            SKIP_TRACKERS=1
            ;;
        --skip-trackers) SKIP_TRACKERS=1 ;;
        --skip-formats) SKIP_FORMATS=1 ;;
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

[ -f "$DB_PATH" ] || die 5 "database not found: $DB_PATH"
[ -d "$DOCS_DIR" ] || die 5 "docs directory not found: $DOCS_DIR"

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

ENGINE="$(resolve_engine)"

# --- stage 1: README badges -------------------------------------------------
# The README badge row is the first visual claim this project makes about itself,
# and its Readiness badge is the PRODUCTION-RELEASE SIGNAL (§11.4.259/§11.4.260).
# The row is DERIVED from scripts/badges/compute_badges.sh, so the docs-sync path
# is where it is kept derived: refresh from the computer, then prove the refresh
# converged. Without this stage the row is only ever edited at release time and
# drifts in between — measured (CON-707, 2026-12-05) thirteen derived badges all
# GREEN while the computer computed five otherwise, README asserting
# "readiness ready" against the machine's "blocked". This stage writes nothing
# under --check; it never fabricates a row and never blanks one.
#
# A consumer tree without the badge tooling gets an honest SKIPPED line, never a
# silent pass: absence of the tool is not evidence the row is correct (§11.4.201(6)).
BADGES_UPD="${ROOT_DIR}/scripts/testing/update_readme_badges.sh"
BADGES_COMPUTE="${ROOT_DIR}/scripts/badges/compute_badges.sh"
if [ ! -f "$BADGES_UPD" ] || [ ! -f "$BADGES_COMPUTE" ]; then
    log "stage 1/5 badges: SKIPPED (no scripts/badges tooling in this tree) -- the README badge row was NOT verified"
elif [ "$DO_CHECK" -eq 1 ]; then
    log "stage 1/5 badges: --check (writes nothing)"
    if bash "$BADGES_UPD" --root "$ROOT_DIR" --check >/dev/null 2>&1; then
        log "stage 1/5 badges: CHECK PASS -- the README badge row IS the computed row"
    else
        die 8 "stage 0: the README badge row is STALE versus compute_badges.sh (re-run without --check to regenerate, then regenerate the README twins in the same commit)"
    fi
else
    log "stage 1/5 badges: refresh the README badge row from compute_badges.sh"
    if ! bash "$BADGES_UPD" --root "$ROOT_DIR" >/dev/null 2>&1; then
        die 8 "stage 1: update_readme_badges.sh failed; the badge row was NOT refreshed"
    fi
    if bash "$BADGES_UPD" --root "$ROOT_DIR" --check >/dev/null 2>&1; then
        log "stage 1/5 badges: REFRESHED and verified -- the row IS the computed row"
    else
        die 8 "stage 1: the refresh did not converge -- the README badge row still differs from compute_badges.sh"
    fi
fi

# --- stage 2: trackers ------------------------------------------------------
if [ "$SKIP_TRACKERS" -eq 0 ]; then
    log "stage 2/5 trackers: sync db-to-md"
    if ! out="$("$ENGINE" sync db-to-md --db "$DB_PATH" \
            --out-issues "$DOCS_DIR/Issues.md" --out-fixed "$DOCS_DIR/Fixed.md" 2>&1)"; then
        printf '%s\n' "$out" >&2
        die 3 "stage 2 (sync db-to-md) failed"
    fi
    [ "$QUIET" -eq 1 ] || printf '%s\n' "$out" | sed 's/^/sync_issues_docs:   /'
else
    log "stage 2/5 trackers: SKIPPED (--skip-trackers/--check)"
fi

# --- stage 3: summaries -----------------------------------------------------
if [ "$DO_CHECK" -eq 1 ]; then
    log "stage 3/5 summaries: --check (writes nothing)"
    stage2_args=(--check --db "$DB_PATH" --docs-dir "$DOCS_DIR")
else
    log "stage 3/5 summaries: generate_summaries.sh --write"
    stage2_args=(--write --db "$DB_PATH" --docs-dir "$DOCS_DIR")
fi
[ "$QUIET" -eq 1 ] && stage2_args+=(--quiet)

set +e
"${SCRIPT_DIR}/generate_summaries.sh" "${stage2_args[@]}"
stage2_rc=$?
set -e
case "$stage2_rc" in
    0) ;;
    1) die 1 "stage 3: summaries are STALE versus the database" ;;
    *) die 4 "stage 3 (generate_summaries.sh) failed (rc=$stage2_rc)" ;;
esac

# --- stage 4: README doc links (§11.4.57's other generated section) ---------
# README.md carries TWO derived sections: the badge row (stage 1) and the
# `Tracked-Items + Status Documents` table. §11.4.57 requires this generator to be
# invoked FROM this wrapper. Measured 2026-12-08 it was invoked only from
# scripts/release/release_all.sh, so the table had a second writer path outside the
# doc-sync wrapper — which is exactly the "generated artefact committed outside the
# sync wrapper" churn the efficiency audit v77 measured (acceptance condition 3).
# Both sections now have ONE writer path: this wrapper. A tree without the generator
# reports SKIPPED (absence of the tool is not evidence the table is correct,
# §11.4.201(6)); a document with no §11.4.44 header makes the generator exit 3, which
# this stage reports and fails on rather than filling a cell with a guess.
#
# ORDER IS LOAD-BEARING: the table reads each document's own §11.4.44 header, and the
# summaries stage BUMPS those headers (it wrote "Issues_Summary.md: update (Revision
# 1 -> 2)"). Run BEFORE the summaries, as the first draft of this stage did, every
# single run leaves the table one revision behind — a permanent, self-inflicted staleness
# that CM-README-DOC-LINK-FRESHNESS would then fail forever. It therefore sits AFTER the
# summaries and BEFORE the formats export, so the exported README twins carry the final
# table.
LINKS_UPD="${SCRIPT_DIR}/update_readme_doc_links.sh"
if [ ! -f "$LINKS_UPD" ]; then
    log "stage 4/5 doc links: SKIPPED (no ${LINKS_UPD} in this tree) -- the README doc-link table was NOT verified"
elif [ "$DO_CHECK" -eq 1 ]; then
    log "stage 4/5 doc links: --check (writes nothing)"
    set +e
    bash "$LINKS_UPD" --check --quiet
    links_rc=$?
    set -e
    case "$links_rc" in
        0) log "stage 4/5 doc links: CHECK PASS -- the README doc-link table is current" ;;
        1) die 9 "stage 4: the README doc-link table is STALE versus the documents' own headers (re-run without --check to regenerate, then regenerate the README twins in the same commit)" ;;
        *) die 9 "stage 4: update_readme_doc_links.sh could not verify the table (rc=$links_rc)" ;;
    esac
else
    log "stage 4/5 doc links: rewrite the README doc-link table from the documents' headers"
    set +e
    bash "$LINKS_UPD" ${QUIET:+--quiet}
    links_rc=$?
    set -e
    case "$links_rc" in
        0) log "stage 4/5 doc links: REFRESHED -- the table reads each document's own §11.4.44 header" ;;
        3) die 9 "stage 4: at least one document carries no §11.4.44 revision header, so its row cannot be truthful (the generator reported which; fix the header, never the table)" ;;
        *) die 9 "stage 4: update_readme_doc_links.sh failed (rc=$links_rc)" ;;
    esac
fi

# --- stage 5: formats export (all eight §11.4.60 classes) --------------------
EXPORTER="${SCRIPT_DIR}/export_docs_formats.sh"

if [ "$SKIP_FORMATS" -eq 1 ]; then
    log "stage 5/5 formats: SKIPPED (--skip-formats) -- no .html/.pdf sibling was produced or checked by this run."
    exit 0
fi

if [ ! -x "$EXPORTER" ]; then
    log "stage 5/5 formats: SKIPPED (exporter missing: ${EXPORTER}) -- no .html/.pdf sibling was produced or checked."
    [ "$DO_CHECK" -eq 1 ] && die 7 "stage 3: formats UNVERIFIED (exporter missing)"
    exit 0
fi

if [ "$DO_CHECK" -eq 1 ]; then
    # --check is read-only: the exporter compares mtimes and writes nothing.
    log "stage 5/5 formats: --check (read-only parity check, writes nothing)"
    set +e
    if [ "$QUIET" -eq 1 ]; then
        "$EXPORTER" --check --root "$ROOT_DIR" --quiet
    else
        "$EXPORTER" --check --root "$ROOT_DIR"
    fi
    stage3_rc=$?
    set -e
    case "$stage3_rc" in
        0) log "stage 5/5 formats: CHECK PASS -- every class instance has fresh .html + .pdf siblings" ;;
        1) die 1 "stage 3: HTML/PDF siblings are MISSING or STALE versus their .md (run without --check to regenerate)" ;;
        3) die 7 "stage 3: formats UNVERIFIED -- the formats-export switch is OFF, so the .html/.pdf legs were NOT checked (this is not a PASS)" ;;
        4) die 7 "stage 3: formats UNVERIFIED -- pandoc/weasyprint absent, so the .html/.pdf legs were NOT checked" ;;
        *) die 6 "stage 3 (formats check) failed (rc=$stage3_rc)" ;;
    esac
    exit 0
fi

log "stage 5/5 formats: exporting every §11.4.60 class to .html + .pdf"
set +e
if [ "$QUIET" -eq 1 ]; then
    stage3_out="$("$EXPORTER" --root "$ROOT_DIR" --quiet 2>&1)"
else
    stage3_out="$("$EXPORTER" --root "$ROOT_DIR" 2>&1)"
fi
stage3_rc=$?
set -e
[ "$QUIET" -eq 1 ] || printf '%s\n' "$stage3_out" | sed 's/^/sync_issues_docs:   /'
case "$stage3_rc" in
    0)
        # Report what actually happened: the exporter's own PASS line carries the
        # exported count, so this stage never claims SKIPPED after writing files.
        written_line="$(printf '%s\n' "$stage3_out" | grep -E 'export_docs_formats: PASS' | tail -n 1)"
        log "stage 5/5 formats: EXPORTED (${written_line:-see exporter output above})"
        ;;
    3) log "stage 5/5 formats: SKIPPED (UNVERIFIED) -- formats-export switch is OFF; no .html/.pdf was produced, and none was faked."
       log "  Enable with DOCS_EXPORT=1 or a line 'enabled=1' in docs/context/doc_export.policy." ;;
    4) log "stage 5/5 formats: SKIPPED (UNVERIFIED) -- pandoc and/or weasyprint are not on PATH; no .html/.pdf was produced, and none was faked." ;;
    *) printf '%s\n' "$stage3_out" >&2
       die 6 "stage 3 (formats export) failed (rc=$stage3_rc)" ;;
esac

exit 0
