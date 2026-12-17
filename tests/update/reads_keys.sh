#!/usr/bin/env bash
# reads_keys.sh FILE → "function<TAB>capture" for every git-read capture ($(g …) / <(g …)) in the script, one per line.
# Used by tests/update (sc_reads_census) and to regenerate the keys in READS.md.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
awk '/^[a-z_0-9]+\(\) *\{/{fn=$1; sub(/\(\).*/,"",fn)}
  {l=$0; if (l ~ /^[ \t]*#/) next
   while (match(l,/(\$|<)\(g "[^"]*" [^)]{0,38}/)) {printf "%s\t%s\n", fn, substr(l,RSTART,RLENGTH); l=substr(l,RSTART+RLENGTH)}}' "$1"
