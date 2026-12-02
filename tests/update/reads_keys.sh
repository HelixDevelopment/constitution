#!/usr/bin/env bash
# reads_keys.sh FILE → "function<TAB>capture" for every git-read capture ($(g …) / <(g …)) in the script, one per line.
# Used by tests/update (sc_reads_census) and to regenerate the keys in READS.md.
awk '/^[a-z_0-9]+\(\) *\{/{fn=$1; sub(/\(\).*/,"",fn)}
  {l=$0; if (l ~ /^[ \t]*#/) next
   while (match(l,/(\$|<)\(g "[^"]*" [^)]{0,38}/)) {printf "%s\t%s\n", fn, substr(l,RSTART,RLENGTH); l=substr(l,RSTART+RLENGTH)}}' "$1"
