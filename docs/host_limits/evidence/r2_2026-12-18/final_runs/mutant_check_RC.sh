#!/usr/bin/env bash
# usage: dynlim_r4_mut.sh <worktree> <mutidx...>
WT="$1"; shift
MUT=/mnt/DATA7TB/claude-tmp/reviews/dynlim_r3/tools/rv_cg_muts.py
for i in "$@"; do
  T="$(mktemp -d /mnt/DATA7TB/claude-tmp/r4mut.XXXXXX)"
  mkdir -p "$T/scripts"; cp -r "$WT/scripts/codegraph" "$T/scripts/codegraph"; cp -r "$WT/scripts/lib" "$T/scripts/lib"
  if ! python3 -I "$MUT" apply "$i" "$T/scripts/codegraph/codegraph_safe.sh"; then echo "RC$((i+1)) BROKEN-ANCHOR"; rm -rf "${T:?}"; continue; fi
  out="$(cd "$T/scripts/codegraph/tests" && CG_DIR="$T/scripts/codegraph" ONLY=U88,U89 bash test_unit_safe.sh 2>&1 | grep -E '^RESULT|^SUMMARY' | cut -c1-60 | tr '\n' ' ')"
  echo "idx=$i $out"
  rm -rf "${T:?}"
done
