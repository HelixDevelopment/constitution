#!/bin/bash
# census_pair.sh <wt> <tag> - run the round-6 scanner (from a3020a78) and the worktree scanner over the same tree,
# then census_diff. Writes census/old_<tag>.tsv/.summary, census/new_<tag>.tsv/.summary, census/diff_<tag>.txt.
set -u
wt="${1:?wt}"; tag="${2:?tag}"; d="$(cd "$(dirname "$0")/.." && pwd)"
echo "# census_pair $tag start $(date -u +%FT%TZ) head $(git -C "$wt" rev-parse --short HEAD) dirty=$(git -C "$wt" status --porcelain | wc -l) load $(cut -d' ' -f1-3 /proc/loadavg)"
nice -n 10 python3 "$d/dev/scan_r6_a3020a78.py" --root "$wt" --tsv "$d/census/old_$tag.tsv" --summary > "$d/census/old_$tag.summary" 2>&1; echo "old rc=$?"
( cd "$wt" && nice -n 10 python3 scripts/host_limits/scan_host_literals.py --root . --tsv "$d/census/new_$tag.tsv" --summary ) > "$d/census/new_$tag.summary" 2>&1; echo "new rc=$?"
python3 "$d/tools/census_diff.py" "$d/census/old_$tag.tsv" "$d/census/new_$tag.tsv" > "$d/census/diff_$tag.txt" 2>&1; echo "diff rc=$?"
head -n 2 "$d/census/old_$tag.summary" "$d/census/new_$tag.summary"; head -n 1 "$d/census/diff_$tag.txt"
cmp -s "$d/census/new_$tag.tsv" "$wt/docs/host_limits/enumeration.tsv" && echo "enumeration.tsv identical to new_$tag.tsv" || echo "enumeration.tsv DIFFERS from new_$tag.tsv"
echo "# census_pair $tag end $(date -u +%FT%TZ) load $(cut -d' ' -f1-3 /proc/loadavg)"
