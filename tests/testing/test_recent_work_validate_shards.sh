#!/usr/bin/env bash
# Purpose:  Prove that scripts/testing/recent_work_validate.py selects ALL sibling shards of one runner together
#           (CON-313, PR 102 review F1): the four created_at_r2_mutation_shard_<i>of4.sh wrappers are one test
#           split for time, so when one is selected for an item the other three are selected too and the four
#           count as ONE test against --max-tests; ordinary tests keep the default cap semantics.
# Usage:    bash tests/testing/test_recent_work_validate_shards.sh [engine.py]
#           (optional argument: an alternative engine file, used to show the RED result on an older engine)
# Inputs:   scripts/testing/recent_work_validate.py (resolve_tests), the four shard wrappers, python3.
# Outputs:  one PASS/FAIL line per assertion, `RESULT: PASS|FAIL`; exit 0 iff every assertion passed.
# Side-effects: none (read only; resolve_tests runs no test).
# Dependencies: bash, python3.
# Cross-references: docs/scripts/recent_work_validate.md, 11.4.46, 11.4.201(6), 11.4.224(A).
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done
REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)" || exit 3
ENGINE="${1:-$REPO/scripts/testing/recent_work_validate.py}"
python3 -I - "$ENGINE" "$REPO" <<'PY'
import importlib.util, sys
engine, repo = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("rwv", engine)
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
D = "scripts/workable-items/mutation/"
SH = [f"{D}created_at_r2_mutation_shard_{i}of4.sh" for i in range(4)]
fail = 0
def check(ok, what):
    global fail
    print(("PASS " if ok else "FAIL ") + what)
    fail += 0 if ok else 1
def item(*cmds):
    return {"fields": {"Regression-Test": "\n".join(cmds)}}
# real mapping shape of the item: three earlier tests take three slots, the shard comes last (default cap 4)
three = ["bash tests/workable_items/test_created_at_r2_shards_partition.sh",
         "bash tests/testing/test_recent_work_validate.sh",
         "bash tests/testing/test_recent_work_validate_shards.sh"]
r = m.resolve_tests(repo, item(*three, f"bash {SH[0]}"), [], 4)
paths = [t["path"] for t in r["tests"]]
for s in SH:
    check(s in paths, f"selected with the default cap of 4 (3 other tests + shard 0): {s.rsplit('/',1)[1]}")
check(all(t["runnable"] for t in r["tests"] if t["path"] in SH), "every sibling shard is runnable")
check(len(paths) == len(set(paths)), "no test is selected twice")
check(r["capped"] is True, "the cap is still reported as reached (4 slots used)")
# whichever shard is the one mapped, all four come
r2 = m.resolve_tests(repo, item(f"bash {SH[2]}"), [], 4)
check(all(s in [t["path"] for t in r2["tests"]] for s in SH), "mapping shard 2 alone also selects shards 0, 1, 3")
check(len(r2["tests"]) == 4, "exactly four tests selected for one mapped shard (none dropped, none invented)")
# default cap semantics for ordinary tests are unchanged
r3 = m.resolve_tests(repo, item(*three, "bash scripts/testing/recent_work_validate.sh"), [], 4)
check(len(r3["tests"]) == 4 and r3["capped"], "ordinary tests: 4 tests at cap 4, the fifth is not taken")
r4 = m.resolve_tests(repo, item(*three[:1], f"bash {SH[0]}", *three[1:]), [], 2)
check(len([t for t in r4["tests"] if t["path"] in SH]) == 4 and len(r4["tests"]) == 5, "cap 2: one ordinary test + the four shards (one slot) -- shards never split")
# control needle: a non-shard file gets no siblings
r5 = m.resolve_tests(repo, item("bash tests/testing/test_recent_work_validate.sh"), [], 4)
check(len(r5["tests"]) == 1, "control: a non-shard test selects only itself")
print("RESULT: " + ("PASS" if fail == 0 else "FAIL"))
sys.exit(0 if fail == 0 else 1)
PY
