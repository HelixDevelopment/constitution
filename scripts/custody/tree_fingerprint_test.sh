#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# scripts/custody/tree_fingerprint_test.sh
#
# Purpose : prove scripts/custody/tree_fingerprint.py, the directory fingerprint
#           that lets a custody item whose subject is a DIRECTORY (CON-252, the
#           image directory docs/optimization/.mermaid_assets) carry a
#           §11.4.115(F) artifact fingerprint. Cases F1..F15 assert the
#           properties a fingerprint must have (content-, name- and
#           presence-sensitive; order-, mtime- and mode-independent; refuses an
#           empty tree and symlinks), each against REAL directories built in a
#           mktemp station.
# Usage   : tree_fingerprint_test.sh
#           TF_MODULE=<path>  test a different copy of the module (used by
#                             tree_fingerprint_mutation_test.sh to run the suite
#                             against a mutant).
# Inputs  : $TF_MODULE (default: tree_fingerprint.py beside this script).
# Outputs : one PASS/FAIL line per case and a final `VERDICT: PASS|FAIL`.
# Exit    : 0 every case passed | 1 a case failed | 2 the instrument cannot run.
# Side-effects: one mktemp station, removed through safe_rm_rf (§11.4.287).
# Deps    : bash, python3, touch, chmod, ln; scripts/lib/safe_rm.sh.
# Cross-refs: docs/scripts/tree_fingerprint_test.md (§11.4.18 guide),
#           tree_fingerprint_mutation_test.sh, §11.4.50, §11.4.107(10), §11.4.273.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
MOD="${TF_MODULE:-${HERE}/tree_fingerprint.py}"
# shellcheck source=/dev/null
. "${HERE}/../lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load safe_rm.sh"; exit 2; }
[ -f "$MOD" ] || { echo "VERDICT: FAIL the module under test is absent: $MOD"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "VERDICT: FAIL python3 is missing"; exit 2; }

ST="$(mktemp -d "${TMPDIR:-/tmp}/treefp.XXXXXX")" || { echo "VERDICT: FAIL no station"; exit 2; }
trap 'safe_rm_rf "${ST:?}" >/dev/null 2>&1' EXIT
pass=0; fail=0
ok()  { echo "PASS $1"; pass=$((pass + 1)); }
bad() { echo "FAIL $1 | $2"; fail=$((fail + 1)); }
fp()  { python3 -I "$MOD" "$1" 2>/dev/null; }

mk() { # $1 dir: a tree with nested, hidden and look-alike names
    mkdir -p "$1/sub/deep" || return 1
    printf 'alpha\n' >"$1/a" && printf 'beta\n' >"$1/a.b" && printf 'gamma\n' >"$1/a-b" \
        && printf 'delta\n' >"$1/sub/d" && printf 'eps\n' >"$1/sub/deep/e" && printf 'hid\n' >"$1/.hidden"
}

mk "${ST}/t1" || { echo "VERDICT: FAIL cannot build fixtures"; exit 2; }
F1="$(fp "${ST}/t1")"
printf '%s' "$F1" | grep -Eqx '[0-9a-f]{64}' && ok "F1 fingerprint is a 64-hex sha256" || bad F1 "got '$F1'"

# F2: same bytes built in a DIFFERENT creation order with different mtimes -> identical
mkdir -p "${ST}/t2/sub/deep"
printf 'hid\n' >"${ST}/t2/.hidden"; printf 'eps\n' >"${ST}/t2/sub/deep/e"; printf 'delta\n' >"${ST}/t2/sub/d"
printf 'gamma\n' >"${ST}/t2/a-b"; printf 'beta\n' >"${ST}/t2/a.b"; printf 'alpha\n' >"${ST}/t2/a"
touch -d '2001-02-03 04:05:06' "${ST}/t2/a" "${ST}/t2/sub/d"
[ "$(fp "${ST}/t2")" = "$F1" ] && ok "F2 creation order and mtimes do not matter" || bad F2 "differs"

# F3: one changed byte of content
cp -R "${ST}/t1" "${ST}/t3"; printf 'alphA\n' >"${ST}/t3/a"
[ "$(fp "${ST}/t3")" != "$F1" ] && [ -n "$(fp "${ST}/t3")" ] && ok "F3 content change changes the fingerprint" || bad F3 "unchanged"

# F4: same contents, one file renamed
cp -R "${ST}/t1" "${ST}/t4"; mv "${ST}/t4/a" "${ST}/t4/z"
[ "$(fp "${ST}/t4")" != "$F1" ] && [ -n "$(fp "${ST}/t4")" ] && ok "F4 a rename changes the fingerprint" || bad F4 "unchanged"

# F5: one file added / one removed
cp -R "${ST}/t1" "${ST}/t5"; printf 'x\n' >"${ST}/t5/extra"
[ "$(fp "${ST}/t5")" != "$F1" ] && [ -n "$(fp "${ST}/t5")" ] && ok "F5 an added file changes the fingerprint" || bad F5 "unchanged"
cp -R "${ST}/t1" "${ST}/t5b"; rm -f "${ST}/t5b/sub/d"
[ "$(fp "${ST}/t5b")" != "$F1" ] && [ -n "$(fp "${ST}/t5b")" ] && ok "F5b a removed file changes the fingerprint" || bad F5b "unchanged"

# F6: an empty directory has NO fingerprint (refused, exit 2), and neither has a tree of only empty dirs
mkdir -p "${ST}/empty" "${ST}/onlydirs/x/y"
python3 -I "$MOD" "${ST}/empty" >/dev/null 2>&1; r1=$?
python3 -I "$MOD" "${ST}/onlydirs" >/dev/null 2>&1; r2=$?
[ "$r1" -eq 2 ] && [ "$r2" -eq 2 ] && ok "F6 an empty tree is refused (exit 2)" || bad F6 "exit ${r1}/${r2}"

# F7: a symlink inside is refused, never skipped or followed
cp -R "${ST}/t1" "${ST}/t7"; ln -s a "${ST}/t7/link"
python3 -I "$MOD" "${ST}/t7" >/dev/null 2>&1; r=$?
[ "$r" -eq 2 ] && ok "F7 a symlink inside is refused (exit 2)" || bad F7 "exit ${r}"

# F8: touching mtimes / changing modes does not change the fingerprint
cp -R "${ST}/t1" "${ST}/t8"; touch -d '1999-01-01' "${ST}/t8/a" "${ST}/t8/sub"; chmod 600 "${ST}/t8/a.b"; chmod 755 "${ST}/t8/a-b"
[ "$(fp "${ST}/t8")" = "$F1" ] && ok "F8 mtime and mode changes are invisible" || bad F8 "changed"

# F9: the hidden file counts (.hidden removed -> different)
cp -R "${ST}/t1" "${ST}/t9"; rm -f "${ST}/t9/.hidden"
[ "$(fp "${ST}/t9")" != "$F1" ] && [ -n "$(fp "${ST}/t9")" ] && ok "F9 hidden files are part of the fingerprint" || bad F9 "unchanged"

# F10: contents swapped between two names (same multiset of contents, same names) -> different
cp -R "${ST}/t1" "${ST}/t10"; cp "${ST}/t1/a" "${ST}/t10/a.b.tmp"; cp "${ST}/t1/a.b" "${ST}/t10/a"; mv "${ST}/t10/a.b.tmp" "${ST}/t10/a.b"
[ "$(fp "${ST}/t10")" != "$F1" ] && [ -n "$(fp "${ST}/t10")" ] && ok "F10 swapped contents between names is detected" || bad F10 "unchanged"

# F11: the library entry point is order-independent (entries given in two orders)
python3 -I - "$MOD" <<'PY' && ok "F11 fingerprint_entries ignores the order entries are given in" || bad F11 "order-dependent"
import importlib.util, sys
spec = importlib.util.spec_from_file_location("tf", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
e = [("b", "1" * 64), ("a", "2" * 64), ("c/d", "3" * 64)]
sys.exit(0 if m.fingerprint_entries(e) == m.fingerprint_entries(list(reversed(e))) else 1)
PY

# F12: a non-directory argument and a missing path are refused
python3 -I "$MOD" "${ST}/t1/a" >/dev/null 2>&1; r1=$?
python3 -I "$MOD" "${ST}/nope" >/dev/null 2>&1; r2=$?
[ "$r1" -eq 2 ] && [ "$r2" -eq 2 ] && ok "F12 a file or a missing path is refused" || bad F12 "exit ${r1}/${r2}"

# F13: the SAME file name and bytes moved to a different directory -> different (the relative path counts, not the basename)
cp -R "${ST}/t1" "${ST}/t13"; mv "${ST}/t13/sub/d" "${ST}/t13/sub/deep/d"
[ "$(fp "${ST}/t13")" != "$F1" ] && [ -n "$(fp "${ST}/t13")" ] && ok "F13 moving a file between directories changes the fingerprint" || bad F13 "unchanged"

# F14: an unreadable sub-directory is REFUSED (exit 2), never a silently partial fingerprint (skipped when root ignores modes)
cp -R "${ST}/t1" "${ST}/t14"; chmod 000 "${ST}/t14/sub"
if [ -r "${ST}/t14/sub" ]; then ok "F14 skipped: this user can read a mode-000 directory (root), nothing to prove"
else
    python3 -I "$MOD" "${ST}/t14" >/dev/null 2>&1; r=$?
    [ "$r" -eq 2 ] && ok "F14 an unreadable sub-directory is refused (exit 2)" || bad F14 "exit ${r}"
fi
chmod 755 "${ST}/t14/sub"

# F15: a file name that is not valid UTF-8 is REFUSED with the documented exit 2, not a traceback (exit 1)
cp -R "${ST}/t1" "${ST}/t15"; python3 -I -c 'import os,sys; open(os.path.join(os.fsencode(sys.argv[1]), b"bad-\xff-name"), "w").write("x")' "${ST}/t15" 2>/dev/null
python3 -I "$MOD" "${ST}/t15" >/dev/null 2>&1; r=$?
[ "$r" -eq 2 ] && ok "F15 a non-UTF-8 file name is refused (exit 2)" || bad F15 "exit ${r}"

echo ""
if [ "$fail" -eq 0 ]; then echo "VERDICT: PASS (${pass} cases)"; exit 0; fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) cases failed)"; exit 1
