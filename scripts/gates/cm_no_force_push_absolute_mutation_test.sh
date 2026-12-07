#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_no_force_push_absolute_mutation_test.sh — paired §1.1 test for CM-NO-FORCE-PUSH-ABSOLUTE
# (§11.4.113).
#
# D43: each case mutates the CONDITION — the intercept's coverage of the force-push
# spellings, and the absence of a force-push in routine-path code — inside a SCRATCH TREE.
#
#   G0  golden-FALSE: the REAL repo                                  -> PASS (0)
#   M1  a routine-path script gains `git push --force origin main`    -> FAIL (1)
#   M2  a routine-path script gains `git push --mirror origin`         -> FAIL (1)
#   M3  a routine-path script gains `git push origin +refs/heads/x`    -> FAIL (1)
#   M4  the intercept loses its `--mirror` clause                      -> FAIL (1)
#   M5  the intercept loses its operator-authorization sentence        -> FAIL (1)
#   M6  the intercept is not executable                                -> FAIL (1)
#   M7  gate mutant: the code-line scan is disabled                     -> the mutant PASSes M1,
#                                                                         while the REAL gate FAILs it
#   M8  a COMMENT carrying a force-push is NOT an offence (carrier)     -> PASS (0)
#   M9  --help                                                         -> exit 0
#
# Usage: bash scripts/gates/cm_no_force_push_absolute_mutation_test.sh
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_no_force_push_absolute.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/nfp_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
cleanup() {
    [ -n "${tmp:-}" ] && [ -d "$tmp" ] || return 0
    rm -f -- "$tmp/guard.sh" "$tmp/mut.sh" "$tmp/mut2.sh" "$tmp/tree/scripts/util/push.sh" "$tmp/tree/scripts/util/push_comment.sh" 2>/dev/null
    rmdir -- "$tmp/tree/scripts/util" "$tmp/tree/scripts" "$tmp/tree" 2>/dev/null
    rmdir -- "$tmp" 2>/dev/null
}
trap cleanup EXIT
mkdir -p "$tmp/tree/scripts/util" || { echo "mkdir failed" >&2; exit 1; }
git init -q "$tmp/tree" || { echo "git init failed" >&2; exit 1; }
real_guard="$repo/scripts/hooks/guard-forbidden-commands.sh"
run() { bash "$gate" --repo "$1" --guard "$2" --quiet >/dev/null 2>&1; echo $?; }
# A scratch tree whose only tracked files are the planted ones: the scan reads .git
# index-free file lists, so the fixture supplies them via a git init + add.
mk_tree() {
    printf '%s\n' "$@" >"$tmp/tree/scripts/util/push.sh"
    ( cd "$tmp/tree" && git add -A >/dev/null 2>&1 )
}

[ "$(run "$repo" "$real_guard")" -eq 0 ] \
    && ok "G0 golden-FALSE: the real repo PASSes (intercept complete, 0 routine-path force-pushes)" \
    || bad "G0 the real repo did not PASS"

mk_tree '#!/usr/bin/env bash' 'git push --force origin main'
[ "$(run "$tmp/tree" "$real_guard")" -eq 1 ] \
    && ok "M1 a planted 'git push --force' FAILs (rc=1)" || bad "M1 gave rc=$(run "$tmp/tree" "$real_guard"), want 1"

mk_tree '#!/usr/bin/env bash' 'git push --mirror origin'
[ "$(run "$tmp/tree" "$real_guard")" -eq 1 ] \
    && ok "M2 a planted 'git push --mirror' FAILs (rc=1)" || bad "M2 gave rc=$(run "$tmp/tree" "$real_guard"), want 1"

mk_tree '#!/usr/bin/env bash' 'git push origin +refs/heads/main:refs/heads/main'
[ "$(run "$tmp/tree" "$real_guard")" -eq 1 ] \
    && ok "M3 a planted '+refs' force-refspec FAILs (rc=1)" || bad "M3 gave rc=$(run "$tmp/tree" "$real_guard"), want 1"

mk_tree '#!/usr/bin/env bash' 'true'
# M4: the intercept loses its --mirror clause (a python rewrite: the POSIX class inside the
# pattern is dialect-sensitive for sed, and a brittle sed here would test sed, not the gate).
python3 - "$real_guard" "$tmp/guard.sh" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace('--mirror([^[:alnum:]_-]|$)', '--mirror-DISABLED([^[:alnum:]_-]|$)', 1)
open(dst, "w", encoding='utf-8').write(t)
PY
[ "$(run "$tmp/tree" "$tmp/guard.sh")" -eq 1 ] \
    && ok "M4 an intercept that lost its --mirror clause FAILs (rc=1)" || bad "M4 gave rc=$(run "$tmp/tree" "$tmp/guard.sh"), want 1"

python3 - "$real_guard" "$tmp/guard.sh" <<'PY'
import sys, re
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace('requires explicit, in-conversation operator approval', 'handles', 1)
open(dst, "w", encoding='utf-8').write(t)
PY
[ "$(run "$tmp/tree" "$tmp/guard.sh")" -eq 1 ] \
    && ok "M5 an intercept that stopped naming the operator-authorization requirement FAILs (rc=1)" \
    || bad "M5 gave rc=$(run "$tmp/tree" "$tmp/guard.sh"), want 1"

cp "$real_guard" "$tmp/guard.sh"; chmod -x "$tmp/guard.sh"
[ "$(run "$tmp/tree" "$tmp/guard.sh")" -eq 1 ] \
    && ok "M6 a non-executable intercept FAILs (rc=1)" || bad "M6 gave rc=$(run "$tmp/tree" "$tmp/guard.sh"), want 1"

mk_tree '#!/usr/bin/env bash' 'git push --force origin main'
sed 's|    hits = scan_code_lines(root, files)|    hits = []|' "$gate" >"$tmp/mut.sh"
if grep -q 'hits = \[\]' "$tmp/mut.sh"; then
    # A single-site mutant cannot go silently green: the control needle plants its own
    # force-push, so disabling the scan also blinds the needle and the mutant reports
    # BLIND (2). M7c removes BOTH and then PASSes — which is what proves the scan itself
    # is load-bearing.
    m="$(bash "$tmp/mut.sh" --repo "$tmp/tree" --guard "$real_guard" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 2 ] && ok "M7 the scan-disabled MUTANT is caught by the needle → BLIND (rc=2), never PASS" \
                   || bad "M7 the single-site mutant gave rc=$m, want 2"
    python3 - "$gate" "$tmp/mut2.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace('    hits = scan_code_lines(root, files)', '    hits = []', 1)
t = t.replace('verdict_blind NEEDLE "the comparator did NOT flag', ': "needle disabled" #', 1)
open(dst, 'w', encoding='utf-8').write(t)
PY2
    m="$(bash "$tmp/mut2.sh" --repo "$tmp/tree" --guard "$real_guard" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M7c with BOTH the scan and the needle removed the mutant PASSes M1's fixture, so the scan is load-bearing" \
                   || bad "M7c the two-site mutant gave rc=$m, want 0"
    [ "$(run "$tmp/tree" "$real_guard")" -eq 1 ] \
        && ok "M7b the REAL gate FAILs that same fixture" || bad "M7b the real gate did not FAIL M1's fixture"
else
    bad "M7 the scan mutation site was not found (the gate changed shape)"
fi

mk_tree '#!/usr/bin/env bash' '# never run: git push --force origin main'
[ "$(run "$tmp/tree" "$real_guard")" -eq 0 ] \
    && ok "M8 a COMMENTED force-push is a carrier, not an offence (PASS) — no false-positive refusal (§11.4.201(1))" \
    || bad "M8 a commented force-push gave rc=$(run "$tmp/tree" "$real_guard"), want 0"

bash "$gate" --help >/dev/null 2>&1 && ok "M9 --help exits 0" || bad "M9 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1
