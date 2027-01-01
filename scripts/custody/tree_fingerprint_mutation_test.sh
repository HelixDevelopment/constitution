#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# scripts/custody/tree_fingerprint_mutation_test.sh
#
# Purpose : the paired §1.1 mutation test of tree_fingerprint_test.sh. It copies
#           tree_fingerprint.py into a mktemp station, applies ONE catalogued
#           defect at a time (each anchored on exactly one occurrence, so a
#           renamed line fails loudly instead of "surviving"), runs the suite
#           against the mutant through $TF_MODULE and demands it FAIL. A control
#           run on the unmutated copy must PASS (§11.4.273: a mutation harness
#           that cannot see a passing baseline proves nothing).
#           Mutants: M1 contents ignored | M2 order-dependent | M3 empty tree
#           valid | M4 mtime folded in | M5 symlink silently skipped | M6 names
#           ignored | M7 hidden files skipped | M8 basename instead of relative path (reviewer H4) |
#           M9 walk errors swallowed | M10 non-UTF-8 name not refused.
# Usage   : tree_fingerprint_mutation_test.sh
# Inputs  : tree_fingerprint.py and tree_fingerprint_test.sh beside this script.
# Outputs : one `KILLED|SURVIVED Mn` line per mutant, the control line, and a
#           final `VERDICT: PASS|FAIL`.
# Exit    : 0 control passes and every mutant is killed | 1 a mutant survived or
#           the control failed | 2 the instrument cannot run (anchor count != 1).
# Side-effects: one mktemp station, removed through safe_rm_rf (§11.4.287).
# Deps    : bash, python3; scripts/lib/safe_rm.sh.
# Cross-refs: tree_fingerprint_test.sh, docs/scripts/tree_fingerprint_mutation_test.md
#           (§11.4.18 guide), §1.1, §11.4.273.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=/dev/null
. "${HERE}/../lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load safe_rm.sh"; exit 2; }
SRC="${HERE}/tree_fingerprint.py"
[ -f "$SRC" ] && [ -f "${HERE}/tree_fingerprint_test.sh" ] || { echo "VERDICT: FAIL module or suite absent"; exit 2; }
ST="$(mktemp -d "${TMPDIR:-/tmp}/treefpmut.XXXXXX")" || { echo "VERDICT: FAIL no station"; exit 2; }
trap 'safe_rm_rf "${ST:?}" >/dev/null 2>&1' EXIT

mutate() { # $1 id, $2 old, $3 new -> writes ${ST}/$1.py; exit 2 on anchor count != 1
    python3 -I - "$SRC" "${ST}/$1.py" "$2" "$3" <<'PY' || { echo "VERDICT: FAIL mutant $1 anchor count != 1"; exit 2; }
import sys
src = open(sys.argv[1], encoding="utf-8").read()
old, new = sys.argv[3], sys.argv[4]
if src.count(old) != 1:
    sys.exit("anchor count %d" % src.count(old))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, new, 1))
PY
}

cp "$SRC" "${ST}/M0.py"
mutate M1 'entries.append((rel, _sha256_file(full)))' 'entries.append((rel, "0" * 64))'
mutate M2 '        rows = sorted(
            ((rel.encode("utf-8"), sha) for rel, sha in entries), key=lambda r: r[0]
        )' '        rows = [(rel.encode("utf-8"), sha) for rel, sha in entries]'
mutate M3 '    if not rows:' '    if False:'
mutate M4 'entries.append((rel, _sha256_file(full)))' 'entries.append((rel, _sha256_file(full) + str(os.stat(full).st_mtime_ns)))'
mutate M5 '                raise TreeRefused("symlink inside the tree: %s" % os.path.join(dirpath, name))' '                continue'
mutate M6 '((rel.encode("utf-8"), sha) for rel, sha in entries)' '((b"", sha) for rel, sha in entries)'
mutate M7 '        for name in filenames:
            full = os.path.join(dirpath, name)
            if not os.path.isfile(full):' '        for name in [n for n in filenames if not n.startswith(".")]:
            full = os.path.join(dirpath, name)
            if not os.path.isfile(full):'
mutate M8 'rel = os.path.relpath(full, root).replace(os.sep, "/")' 'rel = name'
mutate M9 'os.walk(root, followlinks=False, onerror=_walk_failed)' 'os.walk(root, followlinks=False)'
mutate M10 'except UnicodeEncodeError as exc:' 'except ZeroDivisionError as exc:'

rc=0
if TF_MODULE="${ST}/M0.py" bash "${HERE}/tree_fingerprint_test.sh" >/dev/null 2>&1; then
    echo "PASS control: the unmutated copy passes the suite"
else
    echo "FAIL control: the unmutated copy does not pass the suite (the harness is blind)"; rc=1
fi
for m in M1 M2 M3 M4 M5 M6 M7 M8 M9 M10; do
    if TF_MODULE="${ST}/${m}.py" bash "${HERE}/tree_fingerprint_test.sh" >/dev/null 2>&1; then
        echo "SURVIVED ${m}"; rc=1
    else
        echo "KILLED ${m}"
    fi
done
echo ""
[ "$rc" -eq 0 ] && echo "VERDICT: PASS (control green, 10 of 10 mutants killed)" || echo "VERDICT: FAIL"
exit "$rc"
