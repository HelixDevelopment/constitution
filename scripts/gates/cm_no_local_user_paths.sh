#!/usr/bin/env bash
# cm_no_local_user_paths.sh — CM-NO-LOCAL-USER-PATHS gate (§11.4.10, §11.4.303, CON-584).
#
# Purpose:   fails when the local operator account name occurs in any tracked
#            blob or tracked path, in any view the scanner declares (see the
#            header of ../security/local_user_path_scan.py), unless a pinned
#            exclusion row explains exactly that occurrence.
# Usage:     cm_no_local_user_paths.sh [--root R] [--rev REV] [--exclusions TSV]
#                                      [--json OUT]
#            default: the git INDEX of this repository and
#            docs/security/local_path_mask_exclusions.tsv.
# Inputs:    HELIX_LOCAL_USER (test seam; default: the running OS account).
# Outputs:   HIT / OWED / STALE lines (paths and counts only), a SUMMARY line
#            and a final `VERDICT:` line. The name is never printed.
# Exit:      0 PASS · 1 FAIL · 2 BLIND (never a pass) · 64 usage.
# Side effects: read-only; private temporary files for PDF and SQLite blobs.
# Dependencies: bash, git, python3 >= 3.14, pdftotext.
# Test:      cm_no_local_user_paths_mutation_test.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SCANNER="$HERE/../security/local_user_path_scan.py"
EXCL="" JSON="" REV=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="${2:?--root needs a value}"; shift 2 ;;
    --rev) REV="${2:?--rev needs a value}"; shift 2 ;;
    --exclusions) EXCL="${2:?--exclusions needs a value}"; shift 2 ;;
    --json) JSON="${2:?--json needs a value}"; shift 2 ;;
    -h|--help) awk 'NR == 1 { next } /^#/ { print; next } { exit }' "$0"; exit 0 ;;
    *) echo "usage: cm_no_local_user_paths.sh [--root R] [--rev REV] [--exclusions TSV] [--json OUT]" >&2; exit 64 ;;
  esac
done
verdict() { printf 'VERDICT: %s\n' "$1"; exit "$2"; }
[ -n "$EXCL" ] || { [ -f "$ROOT/docs/security/local_path_mask_exclusions.tsv" ] && EXCL="$ROOT/docs/security/local_path_mask_exclusions.tsv"; }
args=(scan --root "$ROOT")
[ -z "$REV" ] || args+=(--rev "$REV")
[ -z "$EXCL" ] || args+=(--exclusions "$EXCL")
[ -z "$JSON" ] || args+=(--json "$JSON")
[ -f "$SCANNER" ] || verdict BLIND 2
python3 -I "$SCANNER" "${args[@]}"
rc=$?
case "$rc" in
  0) verdict PASS 0 ;;
  1) verdict FAIL 1 ;;
  *) verdict BLIND 2 ;;
esac
