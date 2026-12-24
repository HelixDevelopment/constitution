#!/usr/bin/env bash
# cm_submodule_pin_not_downgraded_shard_lib.sh -- sourced library: which shard of cm_submodule_pin_not_downgraded_mutation_test.sh
# runs a given mutant or equivalence proof (CON-PENDING-TRIAGE-B5).
#
# Purpose   The pin mutation proof classifies about 576 mutants (about 200 gate runs each) and does not finish inside the
#           runner's 14400 s maximum in one process. MUT_SHARD=k/N splits the run into N processes. A mutant belongs to the
#           shard pin_shard_of(root(name), N), where root(name) is the lexicographically smallest name of the CONNECTED
#           GROUP the name belongs to: names that the guard inventory names together in one row (mutants and proofs), and a
#           generated member with the proof that claims it equivalent, always share a root, so every cross-mutant check of
#           the test (a row's union of fail directions, a proof that must pass for a member) is decided inside one shard.
# Usage     . cm_submodule_pin_not_downgraded_shard_lib.sh ; pin_shard_hash <string> ; pin_shard_of <root> <N>  ; pin_default_jobs  (hc_jobs already sourced by the caller; default MUT_JOBS as "<jobs>|<reason>": hc_jobs capped at 8; rc 3 gives 1; rc 2 returns 2)
# Inputs    arguments only. Output: one decimal integer on stdout. No side effects, no files, no environment.
# Exit      0 for valid arguments; 2 for a non-decimal N or an empty string.
# Dependencies  bash >= 4 (printf -v, arithmetic). The python twin pin_shard_hash() in cm_submodule_pin_not_downgraded_shards.py
#           MUST compute the same values (checked name by name by `shards.py check`).
# See       docs/scripts/cm_submodule_pin_not_downgraded_shard_lib.md, docs/scripts/cm_submodule_pin_not_downgraded_shards.md
# Hash      h = 5381; for each byte c: h = (h * 33 + c) mod 2147483647 (djb2, bytes of the string under LC_ALL=C).
pin_shard_hash() {
  local s="${1-}" h=5381 i c LC_ALL=C
  [ -n "$s" ] || return 2
  for ((i = 0; i < ${#s}; i++)); do printf -v c '%d' "'${s:i:1}"; h=$(( (h * 33 + c) % 2147483647 )); done
  printf '%s\n' "$h"
}
# pin_shard_of <root> <N>: the 1-based shard number of a group root.
pin_shard_of() {
  local r="${1-}" n="${2-}" h
  [[ "$n" =~ ^[1-9][0-9]*$ ]] || return 2
  h="$(pin_shard_hash "$r")" || return 2
  printf '%s\n' "$(( h % n + 1 ))"
}
# pin_default_jobs: prints "<jobs>|<reason>" (the test's default MUT_JOBS), jobs capped at 8 (a job is process-creation bound;
# more jobs thrash a loaded host). The CALLER sources scripts/lib/host_capacity.sh first (so the source statement is resolvable by
# the env-read closure gate); this function only calls hc_jobs 131072 16. rc 0 gives its count; rc 3 (not even one job fits the
# memory, thread or pids bound; the library prints 1) gives 1; rc 2 (memory unmeasurable, refused, fail closed) returns 2 and prints
# nothing; hc_jobs undefined (library missing) or an unparsable answer gives 1 as well (never more jobs when the host cannot be
# measured). The library's own notice is left on stderr.
pin_default_jobs() {
  local cap=8 out rc   # host-limit: constant upper bound on parallel classify jobs; the count itself is derived by hc_jobs
  declare -F hc_jobs >/dev/null || { printf '1|host capacity library missing, 1 job\n'; return 0; }   # host-limit: constant 1 job when the capacity library is missing (the safe floor, never more jobs on an unmeasured host)
  out="$(hc_jobs 131072 16)"; rc=$?
  [ "$rc" -ne 2 ] || return 2
  if [ "$rc" -eq 0 ] && [[ "$out" =~ ^[1-9][0-9]*$ ]]; then
    [ "$out" -le "$cap" ] || out="$cap"; printf '%s|hc_jobs, capped at %s\n' "$out" "$cap"; return 0
  fi
  printf '1|hc_jobs rc %s (not even one job fits, or no usable answer), 1 job\n' "$rc"
}
