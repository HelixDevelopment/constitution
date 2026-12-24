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
# Usage     . cm_submodule_pin_not_downgraded_shard_lib.sh ; pin_shard_hash <string> ; pin_shard_of <root> <N>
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
