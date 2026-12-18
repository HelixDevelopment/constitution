#!/usr/bin/env bash
# recent_work_validate.sh -- the section 11.4.46 RECENT-WORK validation entry point.
#
# Purpose
# -------
# Section 11.4.46 makes one precondition binding before any post-flash or full-suite run: the
# RECENT work must have been re-validated first, and the full suite must refuse to start without
# the artefact this script writes. The audit at
# `docs/qa/mandated_artefact_audit_2026-12-05/AUDIT.md` (F1, row 11.4.46) recorded this path as a
# SILENT GAP: the anchor named `scripts/testing/recent_work_validate.sh`, the file did not exist,
# and no deferral row registered the debt. A rule nothing enforces while the corpus reports it in
# force is exactly the state section 11.4.227 forbids.
#
# WHAT "RECENT" MEANS is the anchor's own definition, not this script's taste:
#   * `docs/Issues.md`         items whose Status is `In progress`, `Ready for testing` or `Reopened`;
#   * `docs/Fixed.md`          items closed inside the last --window-days days (default 7);
#   * `docs/CONTINUATION.md`   the ACTIVE-WORK section (the numbered section 3, or the heading this
#                              repository uses for it) and the item ids it names.
# Each item is mapped to TARGETED tests (declared evidence commands first, then its file-scope
# manifest against config/full_suite_manifest.tsv), the tests run, and ONE artefact records the
# outcome bound to this tree's fingerprint (HEAD sha + working-tree status hash).
#
# This wrapper is DELIBERATELY thin: the campaign itself is `scripts/testing/recent_work_validate.py`.
# A second implementation in bash would be a byte-identical fork that drifts (section 11.4.251), so
# every decision lives in the engine and this file only locates python3 and forwards argv verbatim.
#
# Usage
# -----
#   scripts/testing/recent_work_validate.sh [--check | --write | --list]
#                                           [--root DIR] [--artifact FILE]
#                                           [--window-days N] [--ttl-hours N]
#                                           [--max-items N] [--max-tests N] [--timeout SEC]
#                                           [--allow-failures] [--strict] [--quiet]
#
#   --check   (DEFAULT) read-only: exit 0 iff a FRESH artefact exists for THIS tree.
#             This is the mode scripts/run_full_suite.sh calls before it runs anything.
#   --write   select the recent items, run their mapped tests, write the artefact.
#   --list    print the inventory (items, RED signal, mapped test) and write nothing.
#   --root    project root (default: two levels above this script).
#   --artifact marker path. Default is OUT OF TREE (an in-repo marker dirties the working tree, and
#             section 11.4.40's runner refuses a dirty tree -- a marker that invalidates itself):
#               ${XDG_CACHE_HOME:-$HOME/.cache}/helix/recent_work/<repo>-<head12>/recent_work_validated.json
#             `docs/qa/mandated_artefact_audit_2026-12-05/` names the anchor's device path
#             `/data/local/tmp/.recent_work_validated`; this is its repo-local equivalent.
#   --window-days  Fixed.md look-back window (default 7 -- the anchor's "last 7 days").
#   --ttl-hours    maximum artefact age in hours (default 24; 0 disables the age leg).
#   --max-items    cap on validated items (default 60; the cap is REPORTED, never silent).
#   --max-tests    cap on tests per item (default 4; an over-cap item is REPORTED as capped).
#   --timeout      per-test timeout seconds (default 300).
#   --allow-failures  --check accepts an artefact whose own verdict is FAIL (recorded, not hidden).
#   --strict       --write exits 1 when any recent item has no runnable mapped test or no RED signal
#                  (section 11.4.43). Off by default: the backlog is brownfield and a hard floor on
#                  day one would be the section 11.4.201(1) false refusal this whole corpus forbids.
#   --quiet        suppress per-item progress lines (verdict lines still print).
#
# Inputs
#   The three tracker documents above, `config/full_suite_manifest.tsv` (optional), `git`, and
#   python3 (>= 3.9). No network, no database binary, no third-party module.
#
# Outputs
#   `--write`: the artefact (JSON, schema `recent-work-validation/1`, temp-then-rename + fsync).
#   Every mode prints exactly one `RECENT-WORK: <VERDICT> ...` line on stdout, so a caller can read
#   the verdict without parsing prose.
#
# Side-effects
#   `--write` executes the mapped repository test commands (bash/sh/python3 on a file inside the
#   root) with a per-test timeout. Nothing is committed, deleted, exported or fetched; the only file
#   written is the artefact, at an out-of-tree path.
#
# Dependencies
#   bash >= 4, python3, git. Documented in full on the engine's header.
#
# Cross-references
#   Constitution.md section 11.4.46 (mandate), 11.4.43 (RED-then-GREEN per fix), 11.4.50, 11.4.201,
#   11.4.273, 11.4.15, 11.4.54, 11.4.40 (the suite that refuses), 11.4.227 (the gap this closes),
#   12.10, 1.1 (paired mutation);
#   scripts/testing/recent_work_validate.py (the engine), scripts/run_full_suite.sh (the consumer
#   that refuses without the artefact), docs/scripts/recent_work_validate.md (the guide),
#   tests/testing/test_recent_work_validate.sh (the paired test).
#
# Exit codes
#    0  PASS   --check: a fresh artefact covers this tree. --write: validation ran and PASSed.
#    1  REFUSED--check: missing / stale (HEAD or tree moved) / expired / unreadable / verdict FAIL.
#               --write: the artefact was written with verdict FAIL (or --strict tripped).
#    2  usage or environment error.
#    4  internal error (a required sibling module is missing).
#    5  BLIND   --write: a tracker document HAS item headings but the parser matched none (a blind
#               parser, not an empty selection; sections 11.4.201(6)-(7) / 11.4.273).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

# git-env-hermetic: a caller's GIT_* variables must not retarget the repository the engine inspects.
for _rw_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
    GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE \
    GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH; do
    unset "$_rw_v"
done
unset _rw_v

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)" || exit 2
ENGINE="$HERE/recent_work_validate.py"

case "${1:-}" in
    -h | --help)
        sed -n '2,95p' "${BASH_SOURCE[0]:-$0}"
        exit 0
        ;;
esac

if [ ! -f "$ENGINE" ]; then
    printf 'recent_work_validate: FATAL -- engine missing: %s\n' "$ENGINE" >&2
    exit 4
fi
if ! command -v python3 >/dev/null 2>&1; then
    printf 'recent_work_validate: FATAL -- python3 not on PATH (the engine needs >= 3.9)\n' >&2
    exit 2
fi

# -I: isolated (no PYTHON* env, no user site-packages, no CWD on sys.path).
# -B: never write __pycache__ into the tree this run is about to certify.
exec python3 -I -B "$ENGINE" "$@"
