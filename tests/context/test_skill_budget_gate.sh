#!/usr/bin/env bash
# test_skill_budget_gate.sh — behaviour proof for scripts/skill_activation/skill_budget_gate.sh (WP7).
# Purpose  : the gate must count the skills a project really offers, and must say BLIND (exit 2)
#            when it cannot see the skills directory, instead of printing 0 and PASS.
# Usage    : bash tests/context/test_skill_budget_gate.sh        (GATE=<path> runs another copy)
# Inputs   : the real gate and the real engine, run on scratch projects built under mktemp -d.
# Outputs  : one PASS/FAIL line per check; exit 0 only when every check passes.
# Side-effects: writes only inside a mktemp -d directory it removes at the end; HOME is not changed.
# Depends  : bash, coreutils.
# See also : docs/scripts/test_skill_budget_gate.md, tests/context/test_skill_budget_gate_mutation.sh
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GATE="${GATE:-$ROOT/scripts/skill_activation/skill_budget_gate.sh}"
CLI="$ROOT/scripts/skill_activation/skill_activate.sh"
T="$(mktemp -d)"; : "${T:?}"
trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
PASS=0; FAIL=0
ok(){ printf '  PASS  %s\n' "$1"; PASS=$((PASS+1)); }
no(){ printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL+1)); }
chk(){ if [ "$1" = "$2" ]; then ok "$3 (got $1)"; else no "$3 (expected $2, got $1)"; fi; }
has(){ if grep -Eq -- "$2" "$1"; then ok "$3"; else no "$3 (pattern '$2' absent)"; fi; }
run(){ # root -> $T/out (stdout) $T/err (stderr); echoes rc
  "$GATE" "$1" >"$T/out" 2>"$T/err"; echo $?; }
mkskill(){ mkdir -p "$1/$2"; printf -- '---\nname: %s\ndescription: %s\n---\nbody\n' "$2" "A fixture skill named $2." > "$1/$2/SKILL.md"; }

# T1 root without .claude/skills: BLIND, exit 2, never PASS
mkdir -p "$T/p1"
chk "$(run "$T/p1")" 2 "T1 no .claude/skills exits 2"
has "$T/err" 'BLIND' "T1 stderr says BLIND"
if grep -q 'PASS' "$T/out"; then no "T1 stdout must not say PASS"; else ok "T1 stdout does not say PASS"; fi

# T2 root that does not exist
chk "$(run "$T/nope")" 2 "T2 missing root exits 2"

# T3 skills path is a file, not a directory
mkdir -p "$T/p3/.claude"; : > "$T/p3/.claude/skills"
chk "$(run "$T/p3")" 2 "T3 skills path is a file exits 2"

# T4 three links to real skill directories must be counted as 3
mkdir -p "$T/p4/.claude/skills" "$T/p4/pool"
for n in alpha beta gamma; do mkskill "$T/p4/pool" "$n"; ln -s "$T/p4/pool/$n" "$T/p4/.claude/skills/$n"; done
chk "$(run "$T/p4")" 0 "T4 three links exits 0"
has "$T/out" 'entries found +: 3' "T4 reports 3 entries found"
has "$T/out" 'active skills +: 3' "T4 reports 3 active skills"
has "$T/out" 'root +: '"$T/p4" "T4 reports the root it used"

# T5 three real directories give the same count
mkdir -p "$T/p5/.claude/skills"; for n in a b c; do mkskill "$T/p5/.claude/skills" "$n"; done
chk "$(run "$T/p5")" 0 "T5 three directories exits 0"
has "$T/out" 'active skills +: 3' "T5 reports 3 active skills"

# T6 a dangling link is reported and not counted as active
mkdir -p "$T/p6/.claude/skills"; for n in a b c; do mkskill "$T/p6/.claude/skills" "$n"; done
ln -s "$T/p6/gone" "$T/p6/.claude/skills/dangling"
chk "$(run "$T/p6")" 0 "T6 dangling link exits 0"
has "$T/out" 'entries found +: 4' "T6 reports 4 entries"
has "$T/out" 'active skills +: 3' "T6 reports 3 active"
has "$T/out" 'not active +: 1' "T6 reports 1 not active"

# T7 an existing empty skills directory is a readable zero, not a blind result
mkdir -p "$T/p7/.claude/skills"
chk "$(run "$T/p7")" 0 "T7 readable empty dir exits 0"
has "$T/out" 'active skills +: 0' "T7 reports 0 active"

# T8 an unreadable skills directory is BLIND (skipped when running as root)
if [ "$(id -u)" != 0 ]; then
  mkdir -p "$T/p8/.claude/skills"; mkskill "$T/p8/.claude/skills" a; chmod 000 "$T/p8/.claude/skills"
  chk "$(run "$T/p8")" 2 "T8 unreadable dir exits 2"
  chmod 755 "$T/p8/.claude/skills"
  # T9 an unreadable SKILL.md is BLIND, not a silent under-count
  mkdir -p "$T/p9/.claude/skills"; mkskill "$T/p9/.claude/skills" a; mkskill "$T/p9/.claude/skills" b
  chmod 000 "$T/p9/.claude/skills/b/SKILL.md"
  chk "$(run "$T/p9")" 2 "T9 unreadable SKILL.md exits 2"
else
  echo "  SKIP  T8/T9 (running as root: permissions do not bind)"
fi

# T10 the disclosure of what the gate does not count is always printed
run "$T/p4" >/dev/null
has "$T/out" 'NOT COUNTED.*plugin' "T10 names the uncounted plugin skills"
has "$T/out" 'NOT COUNTED.*user' "T10 names the uncounted user-scope skills"

# T11 budget limits still fail (exit 1) and are distinct from BLIND
HELIX_SKILL_BUDGET_NAME_BYTES=1 "$GATE" "$T/p4" >/dev/null 2>&1; chk "$?" 1 "T11 name-only limit exceeded exits 1"
HELIX_SKILL_BUDGET_NAME_BYTES=4096 HELIX_SKILL_BUDGET_DESC_BYTES=1 "$GATE" "$T/p4" >/dev/null 2>&1; chk "$?" 1 "T11 description limit exceeded exits 1"

# T12 end to end: a declared core of 2 out of 6 sources leaves exactly 2 active after session-init
P="$T/p12"; mkdir -p "$P/.helix/skills" "$P/.claude"
for n in core-a core-b d1 d2 d3 d4; do mkskill "$P/.helix/skills" "$n"; done
printf 'schema_version: 1\ncore:\n  - core-a\n  - core-b\nsources:\n  - .helix/skills\n' > "$P/.helix/skill-manifest.yaml"
CLAUDE_CONFIG_DIR="$T/cfg" "$CLI" session-init "$P" >/dev/null 2>&1
chk "$(run "$P")" 0 "T12 gate on the minimal-core project exits 0"
has "$T/out" 'active skills +: 2' "T12 exactly the 2 declared core skills are active"
CLAUDE_CONFIG_DIR="$T/cfg" "$CLI" activate d1 "$P" >/dev/null 2>&1
run "$P" >/dev/null
has "$T/out" 'active skills +: 3' "T12 an activated on-demand skill is counted (3)"

# T13 the settings fragment that wires session-init is valid JSON, hooks SessionStart, and names a real script
FRAG="${FRAG:-$ROOT/scripts/skill_activation/settings.session-init.fragment.json}"
python3 -I - "$FRAG" "$ROOT" >"$T/frag.out" 2>&1 <<'PY'
import json,os,re,sys
f,root=sys.argv[1:3]
d=json.load(open(f))
hs=d["hooks"]["SessionStart"][0]["hooks"]
cmd=hs[0]["command"]
assert hs[0]["type"]=="command", "type"
assert "session-init" in cmd, "no session-init"
m=re.search(r'constitution/(scripts/skill_activation/[A-Za-z_.-]+\.sh)',cmd)
assert m, "no engine path"
assert os.access(os.path.join(root,m.group(1)),os.X_OK), "engine script not executable: "+m.group(1)
assert isinstance(hs[0].get("timeout"),int), "no timeout"
print("fragment ok")
PY
chk "$?" 0 "T13 settings fragment is valid and wires session-init to a real script"

printf '\n%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
