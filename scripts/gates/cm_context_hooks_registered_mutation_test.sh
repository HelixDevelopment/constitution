#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_hooks_registered_mutation_test.sh -- paired §1.1 mutation test of CM-CONTEXT-HOOKS-REGISTERED and of the installer backup.
# Purpose : prove the gate and the installer are load-bearing: each mutant breaks exactly one invariant in a sandbox git copy and
#           the gate (or the backup check) MUST then FAIL; a mutant that still passes is SURVIVED and fails this test.
#           M1 drop one hook | M2 drop onFailure | M3 wrong command path | M4 track a second file under .claude/ |
#           M5 mutate the ignore rule | M6 installer overwrites the local file without a backup | M7 (own) env mode row changed.
#           Anti-tautology: the mutant differs from the original (cmp) and the baseline gate PASSES first.
# Usage   : bash scripts/gates/cm_context_hooks_registered_mutation_test.sh        Exit 0 all killed | 1 a mutant survived.
# Side-effects: only inside one mktemp -d sandbox under CTX_WP10_SCRATCH (default /mnt/DATA1TB/claude-tmp-work/wp10), removed on exit.
# See also: docs/scripts/cm_context_hooks_registered_mutation_test.md
set -uo pipefail
REAL="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BASE="${CTX_WP10_SCRATCH:-/mnt/DATA1TB/claude-tmp-work/wp10}"; [ -d "$BASE" ] || BASE="${TMPDIR:-/tmp}"
T="$(mktemp -d "$BASE/m.XXXXXX")"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
FH="$T/fakehome"; mkdir -p "$FH"
G() { git -c user.name=t -c user.email=t@t -c core.hooksPath=/dev/null "$@"; }
mk() { local d="${T:?}/${1:?}"; mkdir -p "$d/config" "$d/scripts/context" "$d/scripts/gates" "$d/.claude"
  cp "$REAL/config/ctx_hook_commands.tsv" "$d/config/"; cp "$REAL/.gitignore" "$d/"; cp "$REAL/scripts/context/context_hook.sh" "$d/scripts/context/"
  cp "$REAL/scripts/context/install_context_hooks.sh" "$REAL/scripts/context/install_context_hooks.py" "$d/scripts/context/"
  cp "$REAL/scripts/gates/cm_context_hooks_registered.sh" "$d/scripts/gates/"; cp "$REAL/.claude/settings.json" "$d/.claude/"
  ( cd "$d" && G init -q -b main && G add -A && G add -f .claude/settings.json && G commit -qm base ); echo "$d"; }
gate() { env HOME="$FH" bash "$1/scripts/gates/cm_context_hooks_registered.sh" "$1" >"$T/g.out" 2>&1; }
pyedit() { python3 -I - "$@" <<'PY'
import json,sys
f,op=sys.argv[1],sys.argv[2]
d=json.load(open(f))
if op=="drop_hook": del d["hooks"]["PostCompact"]
elif op=="drop_onfailure": d["hooks"]["PreToolUse"][0]["hooks"][0].pop("onFailure")
elif op=="wrong_path": d["hooks"]["SubagentStart"][0]["hooks"][0]["command"]=d["hooks"]["SubagentStart"][0]["hooks"][0]["command"].replace("context_hook.sh","nope.sh")
elif op=="env_mode": d["env"]["HELIX_CONSTITUTION_MODE"]="progressive"
json.dump(d,open(f,"w"),indent=2); open(f,"a").write("\n")
PY
}
pass=0; fail=0
kill_() { pass=$((pass+1)); printf 'killed   %s\n' "$1"; }
surv() { fail=$((fail+1)); printf 'SURVIVED %s\n' "$1"; }
B="$(mk base)"; if gate "$B"; then printf 'baseline gate PASS\n'; else printf 'FAIL baseline gate is not PASS: %s\n' "$(tail -3 "$T/g.out")"; exit 1; fi
for m in "M1 drop one hook:drop_hook" "M2 drop onFailure:drop_onfailure" "M3 wrong command path:wrong_path" "M7 env mode row changed (own):env_mode"; do
  n="${m%%:*}"; op="${m##*:}"; d="$(mk "m_$op")"; cp "$d/.claude/settings.json" "$T/orig.json"; pyedit "$d/.claude/settings.json" "$op"
  if cmp -s "$T/orig.json" "$d/.claude/settings.json"; then surv "$n (no-op mutant)"; continue; fi
  if gate "$d"; then surv "$n"; else grep -q 'VERDICT.FAIL' "$T/g.out" && kill_ "$n" || surv "$n (not a FAIL verdict: $(tail -1 "$T/g.out"))"; fi
done
d="$(mk m4)"; echo '{}' > "$d/.claude/extra.json"; ( cd "$d" && G add -f .claude/extra.json )
if gate "$d"; then surv "M4 track a second file"; else grep -q 'second tracked file' "$T/g.out" && kill_ "M4 track a second file" || surv "M4 (wrong finding)"; fi
d="$(mk m5)"; python3 -I - "$d/.gitignore" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); s2=s.replace(".claude/*\n!.claude/settings.json\n", ".claude/\n"); assert s!=s2; open(p,"w").write(s2)
PY
if gate "$d"; then surv "M5 ignore rule mutated"; else grep -q 'ignore rule' "$T/g.out" && kill_ "M5 ignore rule mutated" || surv "M5 (wrong finding)"; fi
# M6: installer without backup. Sandbox: main without the file, local untracked settings.json, branch up has the tracked one.
mk6() { local d="${T:?}/${1:?}"; mkdir -p "$d"; ( cd "$d" && G init -q -b main && cp "$REAL/.gitignore" . && printf x > a && G add -A && G commit -qm b && G checkout -qb up \
  && mkdir -p .claude config scripts/context scripts/gates && cp "$REAL/.claude/settings.json" .claude/ && cp "$REAL/config/ctx_hook_commands.tsv" config/ \
  && cp "$REAL/scripts/context/context_hook.sh" scripts/context/ && cp "$REAL/scripts/gates/cm_context_hooks_registered.sh" scripts/gates/ \
  && G add -f -A && G commit -qm tr && G checkout -q main && rm -rf .claude config scripts && mkdir .claude \
  && printf '{"env":{"FOO":"bar"}}\n' > .claude/settings.json ); cp "$REAL/scripts/context/install_context_hooks."* "$d/" 2>/dev/null; echo "$d"; }
run6() { local d="$1" py="$2"; env HOME="$FH" python3 -I "$py" --prepare --root "$d" --from up >"$T/p.out" 2>&1; }
d="$(mk6 m6ok)"; run6 "$d" "$REAL/scripts/context/install_context_hooks.py"; b="$(sed -n 's/^backup=//p' "$T/p.out" | head -1)"
if [ -n "$b" ] && printf '{"env":{"FOO":"bar"}}\n' | cmp -s - "$b/settings.json"; then printf 'baseline installer keeps a byte-identical backup\n'; else printf 'FAIL baseline installer backup missing: %s\n' "$(cat "$T/p.out")"; exit 1; fi
d="$(mk6 m6)"; python3 -I - "$REAL/scripts/context/install_context_hooks.py" "$T/mut.py" <<'PY'
import sys; s=open(sys.argv[1]).read()
a=s.index("    os.makedirs(bdir, mode=0o700)"); b=s.index("    new_loc_b = None")
s2=s[:a]+'    out("backup=" + bdir)\n'+s[b:]
assert s2!=s; open(sys.argv[2],"w").write(s2)
PY
cmp -s "$REAL/scripts/context/install_context_hooks.py" "$T/mut.py" && { surv "M6 (no-op mutant)"; } || {
  run6 "$d" "$T/mut.py"; b="$(sed -n 's/^backup=//p' "$T/p.out" | head -1)"
  if [ -n "$b" ] && [ -f "$b/settings.json" ] && printf '{"env":{"FOO":"bar"}}\n' | cmp -s - "$b/settings.json"; then surv "M6 installer without backup"; else kill_ "M6 installer without backup (backup check fails)"; fi; }
printf '%d killed, %d survived\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
