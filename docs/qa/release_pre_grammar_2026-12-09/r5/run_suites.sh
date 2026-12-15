#!/usr/bin/env bash
# Runs the six release suites twice each, one at a time, hermetically.
# Usage: run_suites.sh SCRATCH_ROOT WORKTREE
set -u
SCR="${1:?scratch root}"
WT="${2:?worktree}"
cd "$WT" || exit 2
RAW="$SCR/raw"
mkdir -p "$RAW"
printf 'name\trun\tstart_utc\tend_utc\trc\tload_at_start\n' > "$SCR/runs.tsv"

wait_for_load() {
  local l _i
  for _i in $(seq 1 90); do
    l=$(cut -d' ' -f1 /proc/loadavg)
    if awk -v l="$l" 'BEGIN { exit !(l < 12) }'; then return 0; fi
    sleep 10
  done
  return 0
}

run() {
  local name="$1"; shift
  local i t start end rc load
  for i in 1 2; do
    wait_for_load
    load=$(cut -d' ' -f1-3 /proc/loadavg)
    t=$(mktemp -d "$SCR/tmp.XXXXXX")
    start=$(date -u +%FT%TZ)
    nice -n 10 bwrap --dev-bind / / --unshare-net env -i PATH="$PATH" TMPDIR="$t" "$@" \
      > "$RAW/${name}_${i}.txt" 2>&1
    rc=$?
    end=$(date -u +%FT%TZ)
    echo "rc=$rc" >> "$RAW/${name}_${i}.txt"
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$i" "$start" "$end" "$rc" "$load" >> "$SCR/runs.tsv"
  done
}

run pre_grammar            bash tests/release/test_release_pre_grammar.sh
run vectors                bash tests/release/test_version_grammar_vectors.sh
run carry_gate             bash scripts/gates/cm_release_tag_carry_mutation_test.sh
run changelog              bash tests/release/test_release_changelog.sh
run constitution_version   bash tests/release/test_constitution_version_tags.sh
run release_all_regression bash tests/release/test_release_all.sh
echo DONE >> "$SCR/runs.tsv"
