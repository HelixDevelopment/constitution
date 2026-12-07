#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_git_hooks_install_script_mutation_test.sh — paired §1.1 test for
# CM-GIT-HOOKS-INSTALL-SCRIPT (§11.4.164).
#
# D43: each case mutates the CONDITION — the seam wiring and the refusal/backup/idempotency
# paths — inside a SCRATCH TREE built from the real files.
#
#   G0  golden-FALSE: the REAL tree                                   -> PASS (0)
#   M1  a seam stops sourcing the installer                            -> FAIL (1)
#   M2  a SECOND chi_install_hook() definition appears (a fork)        -> FAIL (1)
#   M3  the installer loses its refusal path                           -> FAIL (1)
#   M4  the installer loses the backup call reached before overwrite   -> FAIL (1)
#   M5  the installer loses its "already installed, unchanged" branch   -> FAIL (1)
#   M6  gate mutant: the fork check is deleted                          -> the mutant PASSes M2,
#                                                                         the REAL gate FAILs it
#   M7  --help                                                          -> exit 0
#
# Usage: bash scripts/gates/cm_git_hooks_install_script_mutation_test.sh
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/cm_git_hooks_install_script.sh"
repo="$(cd "$here/../.." && pwd)"
pass=0; fail=0
ok()  { echo "ok      — $*"; pass=$((pass + 1)); }
bad() { echo "NOT ok  — $*"; fail=$((fail + 1)); }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ghs_mut.XXXXXX")" || { echo "mktemp failed" >&2; exit 1; }
cleanup() {
    [ -n "${tmp:-}" ] && [ -d "$tmp" ] || return 0
    rm -f -- "$tmp/tree/scripts/lib/hook_install.sh" "$tmp/tree/scripts/setup.sh" \
             "$tmp/tree/scripts/post_update_hook.sh" "$tmp/tree/scripts/fork.sh" "$tmp/mut.sh" "$tmp/mut2.sh" 2>/dev/null
    rmdir -- "$tmp/tree/scripts/lib" "$tmp/tree/scripts" "$tmp/tree" 2>/dev/null
    rmdir -- "$tmp" 2>/dev/null
}
trap cleanup EXIT
mkdir -p "$tmp/tree/scripts/lib" || { echo "mkdir failed" >&2; exit 1; }
git init -q "$tmp/tree" || { echo "git init failed" >&2; exit 1; }
run() { bash "$gate" --repo "$tmp/tree" --quiet >/dev/null 2>&1; echo $?; }
# seed: copy the three real files into the scratch tree and track them
seed() {
    cp "$repo/scripts/lib/hook_install.sh"        "$tmp/tree/scripts/lib/hook_install.sh"
    cp "$repo/scripts/setup.sh"                   "$tmp/tree/scripts/setup.sh"
    cp "$repo/scripts/post_update_hook.sh"        "$tmp/tree/scripts/post_update_hook.sh"
    rm -f -- "$tmp/tree/scripts/fork.sh" 2>/dev/null
    ( cd "$tmp/tree" && git add -A >/dev/null 2>&1 )
}

seed
[ "$(run)" -eq 0 ] && ok "G0 golden-FALSE: the real installer + both real seams PASS" || bad "G0 the real tree did not PASS (rc=$(run))"

seed
python3 - "$tmp/tree/scripts/setup.sh" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
t = t.replace('. "$SCRIPT_DIR/lib/hook_install.sh"', ': "installer no longer sourced"', 1)
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run)" -eq 1 ] && ok "M1 a seam that stopped sourcing the installer FAILs (rc=1)" || bad "M1 gave rc=$(run), want 1"

seed
printf '%s\n' '#!/usr/bin/env bash' 'chi_install_hook() { cp "$1" "$2"; }' >"$tmp/tree/scripts/fork.sh"
( cd "$tmp/tree" && git add -A >/dev/null 2>&1 )
[ "$(run)" -eq 1 ] && ok "M2 a SECOND chi_install_hook() definition FAILs (rc=1)" || bad "M2 gave rc=$(run), want 1"

seed
python3 - "$tmp/tree/scripts/lib/hook_install.sh" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
# replace every spelling the gate's refusal probe looks for; a `_RENAMED` suffix would
# still CONTAIN the needle and the mutation would test nothing (a §11.4.273 instrument error)
t = t.replace("CHI_WHY", "CH_Z").replace("Refused", "Handled").replace("REFUS", "HANDLED")
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run)" -eq 1 ] && ok "M3 an installer with no refusal path FAILs (rc=1)" || bad "M3 gave rc=$(run), want 1"

seed
python3 - "$tmp/tree/scripts/lib/hook_install.sh" <<'PY'
import sys, re
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
t = re.sub(r'chi_backup_hook\b', 'chi_backup_hook_UNUSED', t)
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run)" -eq 1 ] && ok "M4 an installer that never reaches a backup call FAILs (rc=1)" || bad "M4 gave rc=$(run), want 1"

seed
python3 - "$tmp/tree/scripts/lib/hook_install.sh" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
t = t.replace("unchanged", "replaced").replace("Identical", "Different")
open(p, 'w', encoding='utf-8').write(t)
PY
[ "$(run)" -eq 1 ] && ok "M5 an installer with no idempotent 'unchanged' branch FAILs (rc=1)" || bad "M5 gave rc=$(run), want 1"

seed
printf '%s\n' '#!/usr/bin/env bash' 'chi_install_hook() { cp "$1" "$2"; }' >"$tmp/tree/scripts/fork.sh"
( cd "$tmp/tree" && git add -A >/dev/null 2>&1 )
sed 's|    for d in defs:|    for d in []:|' "$gate" >"$tmp/mut.sh"
if grep -q 'for d in \[\]' "$tmp/mut.sh"; then
    m="$(bash "$tmp/mut.sh" --repo "$tmp/tree" --quiet >/dev/null 2>&1; echo $?)"
    # Single-site mutant can only go BLIND: the needle plants its own fork and the same
    # comparator decides it, so the check's removal blinds the needle too (rc=2). M6c
    # removes both and then PASSes, which is what proves the check is load-bearing.
    [ "$m" -eq 2 ] && ok "M6 the fork-check-deleted MUTANT is caught by the needle → BLIND (rc=2), never PASS" \
                   || bad "M6 the single-site mutant gave rc=$m, want 2"
    python3 - "$gate" "$tmp/mut2.sh" <<'PY2'
import sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding='utf-8').read()
t = t.replace('    for d in defs:', '    for d in []:', 1)
t = t.replace('verdict_blind NEEDLE "the comparator did NOT flag', ': "needle disabled" #', 1)
open(dst, 'w', encoding='utf-8').write(t)
PY2
    m="$(bash "$tmp/mut2.sh" --repo "$tmp/tree" --quiet >/dev/null 2>&1; echo $?)"
    [ "$m" -eq 0 ] && ok "M6c with BOTH the fork check and the needle removed the mutant PASSes M2's fixture" \
                   || bad "M6c the two-site mutant gave rc=$m, want 0"
    [ "$(run)" -eq 1 ] && ok "M6b the REAL gate FAILs that same fixture" || bad "M6b the real gate did not FAIL M2's fixture"
else
    bad "M6 the fork-check mutation site was not found (the gate changed shape)"
fi

bash "$gate" --help >/dev/null 2>&1 && ok "M7 --help exits 0" || bad "M7 --help did not exit 0"

echo; echo "SUMMARY passed=$pass failed=$fail"
[ "$fail" -eq 0 ] && { echo "MUTATION-TEST: PASS"; exit 0; }
echo "MUTATION-TEST: FAIL"; exit 1
