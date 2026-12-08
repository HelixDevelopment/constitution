#!/usr/bin/env bash
# evidence_counts.sh - print the summary lines of evidence files verbatim, so commit messages quote counts that a
#   script read from the committed evidence (never typed by hand).
# Usage: bash scripts/testing/evidence_counts.sh <evidence file>...
# Outputs: "<file>: <every line starting RESULT, cases=, or a TSV row of rc columns>" per file. Exit 2 if a file is
#   missing or has no summary line (blind), else 0.
# Side-effects: none. Dependencies: bash, grep.
# Cross-references: docs/qa/claude_live/evidence/.
set -u
rc=0
for f in "$@"; do
    [ -r "$f" ] || { echo "BLIND: $f not readable" >&2; rc=2; continue; }
    if [ "${f##*.}" = tsv ]; then
        echo "${f##*/}:"; sed 's/^/  /' "$f"; continue
    fi
    s=$(grep -E '^(RESULT|cases=)' "$f" | tr '\n' ' ')
    [ -n "$s" ] || { echo "BLIND: no summary line in $f" >&2; rc=2; continue; }
    printf '%s: %s\n' "${f##*/}" "$s"
done
exit "$rc"
