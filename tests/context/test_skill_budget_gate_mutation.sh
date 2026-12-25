#!/usr/bin/env bash
# test_skill_budget_gate_mutation.sh — paired mutations for scripts/skill_activation/skill_budget_gate.sh (WP7).
# Purpose  : prove test_skill_budget_gate.sh can FAIL: each mutant of the gate must make it fail.
# Usage    : bash tests/context/test_skill_budget_gate_mutation.sh
# Inputs   : the real gate and its sibling library (copied to a scratch dir and edited there).
# Outputs  : one KILLED/SURVIVED/BROKEN line per mutant; exit 0 only if the clean copy passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes at the end; the gate itself is never edited.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_skill_budget_gate_mutation.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SRC="$ROOT/scripts/skill_activation"
T="$(mktemp -d)"; : "${T:?}"
trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
killed=0; survived=0
mkcopy() { mkdir -p "$T/$1"; cp "$SRC/skill_budget_gate.sh" "$SRC/skill_activation_lib.sh" "$T/$1/"; }
runtest() { GATE="$T/$1/skill_budget_gate.sh" nice -n 15 bash "$HERE/test_skill_budget_gate.sh" >"$T/$1.out" 2>&1; }
mkcopy clean
if runtest clean; then echo "CONTROL clean copy passes"; else echo "CONTROL FAILED: clean copy does not pass"; tail -3 "$T/clean.out"; exit 1; fi
mut() { # name old new [old new ...]   (several pairs: a guard that has two layers needs both removed)
  local n="$1"; shift; mkcopy "$n"
  if ! python3 -I - "$T/$n/skill_budget_gate.sh" "$@" <<'PY'
import sys
p=sys.argv[1]; a=sys.argv[2:]; s=open(p).read()
for old,new in zip(a[0::2],a[1::2]):
    if s.count(old)!=1:
        sys.stderr.write("mutation anchor found %d times\n"%s.count(old)); sys.exit(3)
    s=s.replace(old,new)
open(p,"w").write(s)
PY
  then echo "BROKEN   $n (anchor missing)"; survived=$((survived+1)); return; fi
  if runtest "$n"; then echo "SURVIVED $n"; survived=$((survived+1)); else echo "KILLED   $n"; killed=$((killed+1)); fi
}
# the three mutations the plan names
mut missing-dir-returns-zero '[ -d "$adir" ] || blind "no skills directory at $adir (nothing is wired, or the path is not a directory)"' '[ -d "$adir" ] || { echo "  PASS"; exit 0; }'
mut count-only-regular-files '    [ -e "$e" ] || [ -L "$e" ] || continue' '    [ -e "$e" ] || [ -L "$e" ] || continue
    [ -L "$e" ] && continue'
mut hide-uncounted-disclosure 'echo "  NOT COUNTED              : plugin skills, user-scope skills (~/.claude/skills) and built-in skills; a session lists those too"' ':'
# guards the new code added
# EQUIVALENT (documented, not counted): with the root check removed a missing root still ends BLIND at the
# missing skills directory, so that guard is a second layer whose removal no behaviour can show.
mut unreadable-dir-ignored '[ -r "$adir" ] && [ -x "$adir" ] || blind "cannot read the skills directory $adir"' ':'
mut unreadable-skillmd-ignored '    [ -r "$p" ] || return 2' '    :' '"$p" 2>/dev/null)" || return 2' '"$p" 2>/dev/null)" || true'
mut dangling-counted-active '    if [ ! -f "$p" ]; then C_NOTACTIVE=$((C_NOTACTIVE+1)); continue; fi' '    if [ ! -f "$p" ]; then C_NOTACTIVE=$((C_NOTACTIVE+1)); C_ACTIVE=$((C_ACTIVE+1)); continue; fi'
mut file-as-dir-accepted '[ -d "$adir" ] ||' '[ -e "$adir" ] ||' '[ -r "$adir" ] && [ -x "$adir" ] || blind' ':'
mut desc-limit-ignored 'if [ "$b_desc" -gt "$LIM_DESC" ]; then' 'if false; then'
mut name-limit-ignored 'if [ "$b_name" -gt "$LIM_NAME" ]; then' 'if false; then'
# control needle: a counter broken ONLY for linked skills must be caught by the needle on a project of real
# directories (where the counter's own answer would still be right), and must go unnoticed without it.
mkdir -p "$T/real/.claude/skills"
for n in a b c; do mkdir -p "$T/real/.claude/skills/$n"; printf -- '---\nname: %s\ndescription: d\n---\n' "$n" > "$T/real/.claude/skills/$n/SKILL.md"; done
mut needle-catches-link-blind-counter '    [ -e "$e" ] || [ -L "$e" ] || continue' '    [ -e "$e" ] || [ -L "$e" ] || continue
    [ -L "$e" ] && continue'
"$T/needle-catches-link-blind-counter/skill_budget_gate.sh" "$T/real" >/dev/null 2>&1; rc=$?
if [ "$rc" = 2 ]; then echo "KILLED   needle-fires-on-real-dirs (rc=2 BLIND)"; killed=$((killed+1)); else echo "SURVIVED needle-fires-on-real-dirs (rc=$rc)"; survived=$((survived+1)); fi
mut control-needle-removed '[ "$_pos" = "2" ] && [ "$_pn" = "15" ] && [ "$_pd" = "38" ] && [ "$_neg" = "0" ] && [ "$_nn" = "0" ] && [ "$_nd" = "0" ] \' ': \' '    [ -e "$e" ] || [ -L "$e" ] || continue' '    [ -e "$e" ] || [ -L "$e" ] || continue
    [ -L "$e" ] && continue'
"$T/control-needle-removed/skill_budget_gate.sh" "$T/real" >/dev/null 2>&1; rc=$?
if [ "$rc" = 0 ]; then echo "CONFIRMED needle-is-the-catching-layer (rc=0 without it)"; else echo "SURVIVED needle-is-the-catching-layer (rc=$rc)"; survived=$((survived+1)); fi
# round-2 mutants (review F2/F3): each of these survived or was unguarded in round 1
mut name-bytes-not-summed '    C_BNAME=$((C_BNAME + ${#nm} + 3))' '    C_BNAME=$((${#nm} + 3))'
mut desc-length-dropped '    C_BDESC=$((C_BDESC + ${#nm} + ${#dsc} + 5))' '    C_BDESC=$((C_BDESC + ${#nm} + 5))'
mut wrong-key-read "/^description:/ && !seen" "/^descriptio:/ && !seen"
mut default-desc-limit-x10 'LIM_DESC="${HELIX_SKILL_BUDGET_DESC_BYTES:-24576}"' 'LIM_DESC="${HELIX_SKILL_BUDGET_DESC_BYTES:-245760}"'
mut default-name-limit-x10 'LIM_NAME="${HELIX_SKILL_BUDGET_NAME_BYTES:-4096}"' 'LIM_NAME="${HELIX_SKILL_BUDGET_NAME_BYTES:-40960}"'
mut count-capped-at-3 '    C_ACTIVE=$((C_ACTIVE+1))' '    [ $C_ACTIVE -lt 3 ] && C_ACTIVE=$((C_ACTIVE+1))'
mut nonnumeric-desc-limit-accepted "case \"\$LIM_DESC\" in ''|*[!0-9]*)" "case \"\$LIM_DESC\" in ''|ZZZZ)"
mut nonnumeric-name-limit-accepted "case \"\$LIM_NAME\" in ''|*[!0-9]*)" "case \"\$LIM_NAME\" in ''|ZZZZ)"
mut block-scalar-unread 'if (v ~ /^[>|][-+0-9]*[ \t]*$/) {' 'if (0) {'
mut unsearchable-subdir-ignored '    if [ -d "$e" ] && { [ ! -r "$e" ] || [ ! -x "$e" ]; }; then return 2; fi' '    :'
mut bytes-become-characters '  local LC_ALL=C   # ${#x} then counts BYTES, which is what the report says' '  :'
# the needle's byte checks (round 2): a counter that is off by one in the name bytes, or that leaves residue in the
# description bytes of an empty directory, must be caught by the needle on a project whose own answer would pass.
mut needle-catches-name-bytes-off-by-one '    C_BNAME=$((C_BNAME + ${#nm} + 3))' '    C_BNAME=$((C_BNAME + ${#nm} + 2))'
"$T/needle-catches-name-bytes-off-by-one/skill_budget_gate.sh" "$T/real" >/dev/null 2>&1; rc=$?
if [ "$rc" = 2 ]; then echo "KILLED   needle-fires-on-name-byte-error (rc=2 BLIND)"; killed=$((killed+1)); else echo "SURVIVED needle-fires-on-name-byte-error (rc=$rc)"; survived=$((survived+1)); fi
mut needle-catches-residue-in-empty-dir '  C_FOUND=0; C_ACTIVE=0; C_NOTACTIVE=0; C_BNAME=0; C_BDESC=0;' '  C_FOUND=0; C_ACTIVE=0; C_NOTACTIVE=0; C_BNAME=0; C_BDESC=0; [ -z "$(ls -A "$d" 2>/dev/null)" ] && C_BDESC=7;'
"$T/needle-catches-residue-in-empty-dir/skill_budget_gate.sh" "$T/real" >/dev/null 2>&1; rc=$?
if [ "$rc" = 2 ]; then echo "KILLED   needle-fires-on-empty-dir-residue (rc=2 BLIND)"; killed=$((killed+1)); else echo "SURVIVED needle-fires-on-empty-dir-residue (rc=$rc)"; survived=$((survived+1)); fi
# fragment matcher removed
sed '/"matcher": "startup",/d' "$SRC/settings.session-init.fragment.json" > "$T/fragment-no-matcher.json"
if FRAG="$T/fragment-no-matcher.json" GATE="$T/clean/skill_budget_gate.sh" nice -n 15 bash "$HERE/test_skill_budget_gate.sh" >"$T/fnm.out" 2>&1; then echo "SURVIVED fragment-no-matcher"; survived=$((survived+1)); else echo "KILLED   fragment-no-matcher"; killed=$((killed+1)); fi
# settings fragment mutants (the test reads FRAG)
for m in 'session-init:session-start' 'SessionStart:PreToolUse' 'skill_activate.sh:skill_activat.sh' ; do
  old="${m%%:*}"; new="${m#*:}"; nm="fragment-${old}-to-${new}"
  sed "s/$old/$new/g" "$SRC/settings.session-init.fragment.json" > "$T/$nm.json"
  if FRAG="$T/$nm.json" GATE="$T/clean/skill_budget_gate.sh" nice -n 15 bash "$HERE/test_skill_budget_gate.sh" >"$T/$nm.out" 2>&1; then echo "SURVIVED $nm"; survived=$((survived+1)); else echo "KILLED   $nm"; killed=$((killed+1)); fi
done
printf '{ not json' > "$T/fragment-broken.json"
if FRAG="$T/fragment-broken.json" GATE="$T/clean/skill_budget_gate.sh" nice -n 15 bash "$HERE/test_skill_budget_gate.sh" >"$T/fb.out" 2>&1; then echo "SURVIVED fragment-broken-json"; survived=$((survived+1)); else echo "KILLED   fragment-broken-json"; killed=$((killed+1)); fi
echo "RESULT killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
