#!/usr/bin/env bash
# cm_submodule_pin_not_downgraded_mutation_shard_5of6.sh -- shard 5 of 6 of the CM-SUBMODULE-PIN-NOT-DOWNGRADED paired-mutation proof (CON-PENDING-TRIAGE-B5).
#
# Purpose   Run one sixth of the mutants and equivalence proofs of cm_submodule_pin_not_downgraded_mutation_test.sh
#           (MUT_SHARD=5/6), so that each full-suite row fits the runner's 14400 s maximum. The un-sharded run
#           (one process, about 576 classifies of about 200 gate runs each) did not finish in 14400 s. Together the six
#           shards classify every mutant and proof exactly once (cm_submodule_pin_not_downgraded_shards.py check 6,
#           tests/gates/test_pin_mutation_shards.sh); every shard also runs Part 1 (fixtures, real vector, static lints)
#           and Part 3 (hook end to end) in full.
# Usage     bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_shard_5of6.sh      (no arguments; MUT_JOBS overrides the host-derived job count)
# Inputs    the committed files next to it; env MUT_JOBS only. MUT_ONLY is refused together with a shard.
# Outputs   the test's own lines on stdout; exit 0 = every mutant of this shard killed or proved equivalent and every
#           lint of the rows this shard owns clean, 1 = a survivor, a misclassification or a lint finding, 2 = environment.
# Side-effects  none in the checkout; a mktemp scratch tree under ${TMPDIR:-/tmp}, removed by the test's trap.
# Dependencies  bash >= 4, python3, git, GNU date (see the test).
# See       docs/scripts/cm_submodule_pin_not_downgraded_mutation_shard_5of6.md, docs/scripts/cm_submodule_pin_not_downgraded_mutation_test.md
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
MUT_SHARD=5/6 exec bash "$HERE/cm_submodule_pin_not_downgraded_mutation_test.sh"
