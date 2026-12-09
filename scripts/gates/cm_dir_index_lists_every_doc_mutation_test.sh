#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_dir_index_lists_every_doc_mutation_test.sh — §1.1 paired mutation test for
# cm_dir_index_lists_every_doc.sh (§11.4.212). Every case builds a scratch tree
# (mktemp -d, removed with a guarded path) and mutates the CONDITION (the doc
# tree), never the gate or a baseline:
#   M1 clean index          -> PASS (exit 0)
#   M2 add an unlinked doc  -> FAIL (exit 1) naming it
#   M3 link it again        -> PASS (golden-FALSE: the gate goes quiet)
#   M4 index without claim  -> SKIP (exit 3), an unlinked doc is not charged
#   M5 index linking nothing-> BLIND (exit 2), never a clean pass
# Usage: bash scripts/gates/cm_dir_index_lists_every_doc_mutation_test.sh
# Exit: 0 all cases behaved, 1 a case did not.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="$here/cm_dir_index_lists_every_doc.sh"
[ -x "$gate" ] || { echo "BLIND: gate missing"; exit 2; }
t="$(mktemp -d)" || exit 2
[ -n "${t:-}" ] && [ -d "$t" ] || exit 2
trap 'rm -rf "${t:?}"' EXIT
fail=0
chk(){ local name="$1" want="$2"; shift 2; "$gate" --root "$t" "$@" >"$t/out" 2>&1; local rc=$?
  if [ "$rc" = "$want" ]; then echo "PASS $name (rc=$rc)"; else echo "FAIL $name want=$want got=$rc"; cat "$t/out"; fail=1; fi; }
mkdir -p "$t/docs/x"
printf '# X\n\nIndex of every Markdown document under `docs/x/`.\n\n- [A](a.md)\n- [B](b.md)\n' > "$t/docs/x/README.md"
printf '# A\n' > "$t/docs/x/a.md"; printf '# B\n' > "$t/docs/x/b.md"
chk "M1 clean" 0
printf '# C\n' > "$t/docs/x/c.md"
chk "M2 orphan added" 1
grep -q 'DIRINDEX-ORPHAN.*c.md' "$t/out" || { echo "FAIL M2 orphan not named"; fail=1; }
printf -- '- [C](c.md)\n' >> "$t/docs/x/README.md"
chk "M3 relinked" 0
printf '# X\n\nNo claim here.\n' > "$t/docs/x/README.md"
chk "M4 no claim" 3
printf '# X\n\nIndex of every Markdown document under `docs/x/`.\n' > "$t/docs/x/README.md"
chk "M5 links nothing -> BLIND" 2
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
