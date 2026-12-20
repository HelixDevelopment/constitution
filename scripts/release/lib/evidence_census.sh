#!/usr/bin/env bash
# scripts/release/lib/evidence_census.sh - the evidence mention census (design note rev 5, section 1).
#
# Prints one TSV row per statement of the scanned release scripts that mentions an evidence token in executable text:
#   <file> <function> <class: call|allow|FAIL> <tokens> <sha256 of the normalised statement>
# It first runs every control needle of tests/release/fixtures/evidence_census/evidence_census_needle.{sh,py} and REFUSES to print (exit 2) when one
# is missed, a negative needle is flagged, a declared token is carried by no positive needle, a declared exclusion or the file
# set is missing, or the census is empty.
#
# Usage: evidence_census.sh [--root DIR] [--needles DIR] [--allowlist FILE] [--mode census|needles|counts|check]
#   census (default)  print the census, allowlisted FAIL rows shown as class allow
#   needles           run the control needles only
#   counts            print "<file><TAB><n>" = the git add -A class statements per scanned file (design note 3.1)
#   check             validate the allowlist against the census (exit 1 on any inconsistency)
# Exit codes: 0 ok, 1 allowlist inconsistent (check), 2 blind or broken, 64 usage.
#
# The lexer, the closed token lists (variable, path, module-API, tag-read), the declared exclusions of the scanned set
# (each with a reason) and the allowlist vocabulary live in evidence_census.py (stdlib only, python3 -I). Scanned set =
# tracked files of scripts/release/ (git ls-files) minus that exclusion list. Guide: docs/guides/ (see the design note).
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 -I "$here/evidence_census.py" "$@"
