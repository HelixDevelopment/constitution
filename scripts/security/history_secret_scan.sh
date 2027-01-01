#!/usr/bin/env bash
# history_secret_scan.sh -- read-only full-history secret scan of one repository across ALL its remotes.
#
# Purpose      : Thin front end H of scripts/security/lib/scan_engine.py (design rev 3, 4.12). Remote #1 is cloned as a
#                mirror, every other remote is fetched into refs/fetched/r<n>/{heads,tags,replace}/* of the SAME mirror,
#                and the engine scans that mirror (every ref, orphaned and wrapped objects, commit/tag metadata) with
#                planted control needles. Nothing is ever written to a remote. A refs/replace/* entry and a ref that
#                points straight at a blob or a tree are findings (exit 1).
# Usage        : SCRATCH=/abs/dir [OUT=/abs/file.tsv] history_secret_scan.sh [--keys-file F [--exact-only]] URL [URL...]
# Inputs (env) : SCRATCH (required, absolute dir) · OUT (TSV; default $SCRATCH/history_secret_scan_<date>.tsv) ·
#                SCAN_ENGINE_GITLEAKS (scanner binary; sha256 must be the pinned one)
# Outputs      : stdout VERDICT/REASON lines · $OUT value-free TSV (rule, file:line, commit, entropy) ·
#                $OUT.keys.tsv (names and counts only) with --keys-file. A URL that carries credentials is refused.
#                --keys-file F (mode 600 or stricter): every variable the file defines with a value of 12+ characters that
#                is not a placeholder is searched exactly in every blob of the mirror; the two controls must behave or the
#                run is BLIND; unsearched variables are named (names only) on stderr. --exact-only skips the scanner.
# Exit codes   : 0 clean · 1 finding · 2 usage/config · 3 INCONCLUSIVE (shallow source, budget, unreadable entry) ·
#                4 scanner missing · 5 prerequisite missing · 6 scanner/needle/report error · 7 git or internal error.
#                Status: PROVISIONAL for network URLs (only paths and file:// are exercised by the tests, §11.4.289).
# Dependencies : bash, python3, git, the pinned gitleaks (not needed with --exact-only)
# Cross-ref    : §11.4.201(7)(b) · §11.4.273 · §11.4.10 · CON-425/436/437/438/453
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _t in git python3 mktemp; do command -v "$_t" >/dev/null 2>&1 || { echo "missing prerequisite: $_t" >&2; exit 5; }; done
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
case "${1:-}" in -h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d'; exit 0 ;; esac
exec python3 -I "${HERE}/lib/scan_engine.py" history --front H "$@"
