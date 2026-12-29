#!/bin/sh
# precheck.sh -- mechanical pre-review check, WP-S3 of the review-speed plan (11.4.276 follow-up).
#
# Purpose   Run the mechanical checks that a reviewer should never have to find by eye, for one head,
#           and write a RECEIPT bound to that head. The delivery engine (scripts/pr/pr_deliver.sh review)
#           refuses to record a review for a head without a green receipt (precheck_required=on).
# Usage     precheck.sh run    --base REV [--head REV] [--repo DIR] [--protocol old|v3]
#                       [--class-inventory PATH --scope-manifest PATH] [--size-target N]
#                       [--pack auto|off|require] [--out-dir DIR] [--config FILE]
#           precheck.sh verify --receipt FILE --head SHA
# Exit      0 GREEN / receipt valid; 1 RED / receipt refused; 2 usage error or BLIND (missing instrument).
# Checks    trailers, revision headers, stated counts, README reachability of new docs, shared rows
#           (config/precheck_shared_rows.tsv), size, class inventory + scope manifest (protocol v3), and
#           the lint pack of scripts/fastcycle/review/precheck_pack_build.sh.
# Honest boundary  A receipt is not a review and not a signature; it proves only that these checks were
#           green for this head when it was written. A reviewer dispatch without a receipt is stopped only
#           by the (unregistered) dispatch hook, see docs/guides/precheck_receipt_guide.md.
# Companion docs/scripts/precheck.md   Classification: universal (11.4.17)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
case "${1:-}" in
  -h|--help) sed -n '2,/^# Companion/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  run|verify) ;;
  *) echo "precheck.sh: usage: precheck.sh run|verify ... (see --help)" >&2; exit 2 ;;
esac
command -v python3 >/dev/null 2>&1 || { echo "precheck.sh: python3 not found (BLIND)" >&2; exit 2; }
exec python3 -I "$HERE/lib/precheck_run.py" "$@"
