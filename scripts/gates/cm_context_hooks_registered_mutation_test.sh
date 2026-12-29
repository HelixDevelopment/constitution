#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_hooks_registered_mutation_test.sh -- paired §1.1 mutation test of CM-CONTEXT-HOOKS-REGISTERED and of the installer backup.
# Purpose : prove the gate and the installer are load-bearing: each mutant breaks exactly one invariant in a sandbox git copy and
#           the gate (or the backup check) MUST then FAIL; a mutant that still passes is SURVIVED and fails this test.
#           M1 drop one hook | M2 add onFailure block to a hook | M3 wrong command path | M4 track a second file under .claude/ |
#           M5 mutate the ignore rule | M6 installer overwrites the local file without a backup | M7 (own) env mode row changed |
#           M8 (own) a disableAllHooks key is added | M9 (own) the nested-directory ignore rule is the old un-anchored form.
#           Review round 1 of PR 166 adopted the ten reviewer mutants: installer R1 leaf-coverage proof off, R2 .claude symlink refusal
#           off, R3 settings-file symlink refusal off, R4 HOME-ancestor refusal off, R5 union conflict silently keeps the local value,
#           R6 backup mode 0644; gate R7 timeout check off, R8 extra-hook check off, R9 path-exists check off, R10 not-tracked check off;
#           plus own mutants O1 gate equality check off, O2 undo post-prepare-edit check off, O3 dual mask removed from the wrapper,
#           O4 dual mask removed from the table commands, O5 nested-ignore probes removed. A defensive check that cannot fire on
#           correct code (R1) is mutated TOGETHER with an injected fault that makes it necessary.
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
elif op=="add_onfailure": d["hooks"]["PreToolUse"][0]["hooks"][0]["onFailure"]="block"
elif op=="disable_all": d["disableAllHooks"]=True
elif op=="wrong_path": d["hooks"]["SubagentStart"][0]["hooks"][0]["command"]=d["hooks"]["SubagentStart"][0]["hooks"][0]["command"].replace("context_hook.sh","nope.sh")
elif op=="env_mode": d["env"]["HELIX_CONSTITUTION_MODE"]="progressive"
json.dump(d,open(f,"w"),indent=2); open(f,"a").write("\n")
PY
}
pass=0; fail=0
kill_() { pass=$((pass+1)); printf 'killed   %s\n' "$1"; }
surv() { fail=$((fail+1)); printf 'SURVIVED %s\n' "$1"; }
B="$(mk base)"; if gate "$B"; then printf 'baseline gate PASS\n'; else printf 'FAIL baseline gate is not PASS: %s\n' "$(tail -3 "$T/g.out")"; exit 1; fi
for m in "M1 drop one hook:drop_hook" "M2 add onFailure block:add_onfailure" "M3 wrong command path:wrong_path" "M7 env mode row changed (own):env_mode" "M8 disableAllHooks added (own):disable_all"; do
  n="${m%%:*}"; op="${m##*:}"; d="$(mk "m_$op")"; cp "$d/.claude/settings.json" "$T/orig.json"; pyedit "$d/.claude/settings.json" "$op"
  if cmp -s "$T/orig.json" "$d/.claude/settings.json"; then surv "$n (no-op mutant)"; continue; fi
  if gate "$d"; then surv "$n"; else grep -q 'VERDICT.FAIL' "$T/g.out" && kill_ "$n" || surv "$n (not a FAIL verdict: $(tail -1 "$T/g.out"))"; fi
done
d="$(mk m4)"; echo '{}' > "$d/.claude/extra.json"; ( cd "$d" && G add -f .claude/extra.json )
if gate "$d"; then surv "M4 track a second file"; else grep -q 'second tracked file' "$T/g.out" && kill_ "M4 track a second file" || surv "M4 (wrong finding)"; fi
d="$(mk m5)"; python3 -I - "$d/.gitignore" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); s2=s.replace("**/.claude/*\n!/.claude/settings.json\n", ".claude/\n"); assert s!=s2; open(p,"w").write(s2)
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

d="$(mk m9)"; python3 -I - "$d/.gitignore" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); s2=s.replace("**/.claude/*\n!/.claude/settings.json\n", ".claude/*\n!.claude/settings.json\n"); assert s!=s2; open(p,"w").write(s2)
PY
if gate "$d"; then surv "M9 nested .claude un-ignored (own)"; else grep -q 'ignore rule' "$T/g.out" && kill_ "M9 nested .claude un-ignored (own)" || surv "M9 (wrong finding)"; fi

# ---- review round 1 mutants. Gate mutants: the checker source is mutated, a scenario the removed check must catch is run, the finding text must appear.
scen() { # scenario dir
  local sc="$1" d="$2"
  case "$sc" in
    timeout) python3 -I -c 'import json,sys;f=sys.argv[1];d=json.load(open(f));d["hooks"]["PostCompact"][0]["hooks"][0]["timeout"]=99;json.dump(d,open(f,"w"),indent=2)' "$d/.claude/settings.json" ;;
    extrahook) python3 -I -c 'import json,sys;f=sys.argv[1];d=json.load(open(f));d["hooks"]["PostCompact"][0]["hooks"].append({"type":"command","command":"echo extra"});json.dump(d,open(f,"w"),indent=2)' "$d/.claude/settings.json" ;;
    nopath) python3 -I -c 'import os,sys;os.unlink(sys.argv[1])' "$d/scripts/context/context_hook.sh" ;;
    untracked) ( cd "$d" && G rm -q --cached .claude/settings.json ) ;;
    equality) pyedit "$d/.claude/settings.json" disable_all ;;
    nested) python3 -I - "$d/.gitignore" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); open(p,"w").write(s.replace("**/.claude/*\n!/.claude/settings.json\n", ".claude/*\n!.claude/settings.json\n"))
PY
    ;;
  esac
}
gmut() { # name old new scenario expected_text
  local n="$1" old="$2" new="$3" sc="$4" want="$5" d; d="$(mk "g_${sc}")"
  python3 -I - "$d/scripts/gates/cm_context_hooks_registered.sh" "$old" "$new" <<'PY'
import sys; p,o,n=sys.argv[1:4]; s=open(p).read(); assert s.count(o)==1,(o,s.count(o)); open(p,"w").write(s.replace(o,n))
PY
  [ "$?" = 0 ] || { surv "$n (mutation did not apply)"; return; }
  scen "$sc" "$d"
  gate "$d"; if grep -q "$want" "$T/g.out"; then surv "$n"; else kill_ "$n"; fi
}
# anti-tautology: the ORIGINAL gate reports each scenario with the expected text
for sc in "timeout:wrong timeout" "extrahook:extra hook" "nopath:command path does not exist" "untracked:not tracked" "equality:differs from the document generated" "nested:ignore rule"; do
  d="$(mk "ref_${sc%%:*}")"; scen "${sc%%:*}" "$d"; gate "$d"
  grep -q "${sc#*:}" "$T/g.out" || { printf 'FAIL reference gate does not report "%s" for scenario %s: %s\n' "${sc#*:}" "${sc%%:*}" "$(tail -3 "$T/g.out")"; exit 1; }
done
gmut "R7 timeout check off" 'if found.get("timeout") != int(timeout):' 'if False:' timeout "wrong timeout"
gmut "R8 extra-hook check off" 'if not isinstance(h, dict) or h.get("command") not in want_cmds:' 'if False:' extrahook "extra hook"
gmut "R9 path-exists check off" 'elif root_for_paths and not os.path.isfile(os.path.join(root_for_paths, rel)):' 'elif False:' nopath "command path does not exist"
gmut "R10 not-tracked check off" 'if git("ls-files", "--error-unmatch", ".claude/settings.json").returncode != 0:' 'if False:' untracked "not tracked"
gmut "O1 equality check off (own)" 'if doc != exp:' 'if False:' equality "differs from the document generated"
# O5: every nested-directory ignore probe removed from the gate, old un-anchored rule in the tree
d="$(mk g_nonested)"; python3 -I - "$d/scripts/gates/cm_context_hooks_registered.sh" <<'PY'
import re,sys; p=sys.argv[1]; s=open(p).read(); s2=re.sub(r'\("zz/[^"]*", True\), ','',s); assert s!=s2; open(p,"w").write(s2)
PY
scen nested "$d"; gate "$d"
if grep -q 'ignore rule' "$T/g.out"; then surv "O5 nested-ignore probes removed (own)"; else kill_ "O5 nested-ignore probes removed (own)"; fi
# O4 dual mask removed from the table commands (table and settings changed together): the gate must be BLIND, not PASS
d="$(mk o4)"; python3 -I - "$d/config/ctx_hook_commands.tsv" "$d/.claude/settings.json" <<'PY'
import sys
for p in sys.argv[1:]:
    s=open(p).read(); o=' [ "$HELIX_CONSTITUTION_MODE" = dual ] && exit 0;'; t=o.replace('"','\\"') if p.endswith(".json") else o
    assert t in s,(p); open(p,"w").write(s.replace(t,""))
PY
gate "$d"; rc=$?; if [ "$rc" = 2 ] && grep -q 'VERDICT.BLIND' "$T/g.out"; then kill_ "O4 dual mask removed from table and settings (BLIND)"; else surv "O4 dual mask removed (rc=$rc)"; fi

# ---- installer mutants (engine source mutated, scenario run through the mutated engine)
inst() { env HOME="$FH" python3 -I "$@"; }
mksb() { local d="${T:?}/${1:?}"; mkdir -p "$d"; ( cd "$d" && G init -q -b main && cp "$REAL/.gitignore" . && printf x > a && G add -A && G commit -qm b && G checkout -qb up \
  && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/ && G add -f -A && G commit -qm tr && G checkout -q main ); echo "$d"; }
imut() { # name old new  -> $T/imut.py
  python3 -I - "$REAL/scripts/context/install_context_hooks.py" "$T/imut.py" "$2" "$3" <<'PY'
import sys; s=open(sys.argv[1]).read(); o,n=sys.argv[3],sys.argv[4]; assert s.count(o)==1,(o,s.count(o)); open(sys.argv[2],"w").write(s.replace(o,n))
PY
}
ENG="$REAL/scripts/context/install_context_hooks.py"
OPER='{"env":{"FOO":"bar"},"permissions":{"allow":["Bash(ls:*)"]},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo stop"}]}]}}'
# R1 leaf-coverage proof off, TOGETHER with an injected fault (the remainder drops every key the tracked file lacks): the correct engine refuses, the mutant loses keys
python3 -I - "$ENG" "$T/r1fault.py" "$T/r1both.py" <<'PY'
import sys; s=open(sys.argv[1]).read()
o="            if k not in trk: r[k] = v\n"; assert s.count(o)==1
f=s.replace(o,"            if k not in trk: continue\n"); open(sys.argv[2],"w").write(f)
q="    if lost: out("; assert f.count(q)==1; open(sys.argv[3],"w").write(f.replace(q,"    if False: out("))
PY
d="$(mksb r1a)"; ( cd "$d" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json ); inst "$T/r1fault.py" --prepare --root "$d" --from up > "$T/r1.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && grep -q 'would be lost' "$T/r1.out"; then printf 'fault-injected engine with the proof ON refuses (anti-tautology)\n'; else printf 'FAIL R1 reference: rc=%s %s\n' "$rc" "$(cat "$T/r1.out")"; exit 1; fi
d="$(mksb r1b)"; ( cd "$d" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json ); inst "$T/r1both.py" --prepare --root "$d" --from up > "$T/r1.out" 2>&1; rc=$?
if [ "$rc" = 1 ] && grep -q 'would be lost' "$T/r1.out"; then surv "R1 leaf-coverage proof off"; else kill_ "R1 leaf-coverage proof off (with an injected fault the keys are lost silently)"; fi
# R2 .claude symlink refusal off
imut R2 'if os.path.islink(cdir): die(1, ".claude is a symbolic link")' 'pass'
d="$(mksb r2)"; mkdir -p "$T/r2real"; ( cd "$d" && ln -s "$T/r2real" .claude )
inst "$T/imut.py" --check --root "$d" --from up > "$T/r.out" 2>&1; inst "$ENG" --check --root "$d" --from up > "$T/r0.out" 2>&1; rc0=$?
if [ "$rc0" = 1 ] && grep -q 'symbolic link' "$T/r0.out" && ! grep -q 'symbolic link' "$T/r.out"; then kill_ "R2 .claude symlink refusal off"; else surv "R2 .claude symlink refusal off (ref rc=$rc0)"; fi
# R3 settings file symlink refusal off
imut R3 'if os.path.islink(S) or os.path.islink(L): die(1, "a settings file is a symbolic link")' 'pass'
d="$(mksb r3)"; ( cd "$d" && mkdir -p .claude && printf '{}\n' > "$T/r3target.json" && ln -s "$T/r3target.json" .claude/settings.local.json )
inst "$T/imut.py" --check --root "$d" --from up > "$T/r.out" 2>&1; inst "$ENG" --check --root "$d" --from up > "$T/r0.out" 2>&1; rc0=$?
if [ "$rc0" = 1 ] && grep -q 'symbolic link' "$T/r0.out" && ! grep -q 'symbolic link' "$T/r.out"; then kill_ "R3 settings-file symlink refusal off"; else surv "R3 settings-file symlink refusal off (ref rc=$rc0)"; fi
# R4 HOME-ancestor refusal off (the fake HOME lives inside the git work tree that is the root)
imut R4 'if root == "/" or any(root == h or h.startswith(root + os.sep) for h in hs):' 'if False:'
d="$(mksb r4)"; mkdir -p "$d/home"; env HOME="$d/home" python3 -I "$ENG" --check --root "$d" --from up > "$T/r0.out" 2>&1; rc0=$?
env HOME="$d/home" python3 -I "$T/imut.py" --check --root "$d" --from up > "$T/r.out" 2>&1; rc=$?
if [ "$rc0" = 2 ] && [ "$rc" != 2 ]; then kill_ "R4 HOME-ancestor refusal off"; else surv "R4 HOME-ancestor refusal off (ref rc=$rc0 mut rc=$rc)"; fi
# R5 union conflict silently keeps the local value (the message names the conflict; the leaf proof alone would also refuse, with another message)
imut R5 '    return a if a == b else _CONFLICT' '    return a'
d="$(mksb r5)"; ( cd "$d" && mkdir -p .claude && printf '{"env":{"FOO":"1"}}\n' > .claude/settings.json && printf '{"env":{"FOO":"2"}}\n' > .claude/settings.local.json )
inst "$ENG" --prepare --root "$d" --from up > "$T/r0.out" 2>&1; rc0=$?
d="$(mksb r5m)"; ( cd "$d" && mkdir -p .claude && printf '{"env":{"FOO":"1"}}\n' > .claude/settings.json && printf '{"env":{"FOO":"2"}}\n' > .claude/settings.local.json )
inst "$T/imut.py" --prepare --root "$d" --from up > "$T/r.out" 2>&1
if [ "$rc0" = 1 ] && grep -q 'differs between' "$T/r0.out" && ! grep -q 'differs between' "$T/r.out"; then kill_ "R5 union conflict silently keeps the local value"; else surv "R5 union conflict (ref rc=$rc0)"; fi
# R6 backup mode 0644
imut R6 'atomic_write(os.path.join(bdir, "settings.json"), cur, 0o600)' 'atomic_write(os.path.join(bdir, "settings.json"), cur, 0o644)'
d="$(mksb r6)"; ( cd "$d" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json ); inst "$T/imut.py" --prepare --root "$d" --from up > "$T/r.out" 2>&1; b="$(sed -n 's/^backup=//p' "$T/r.out" | head -1)"
if [ -n "$b" ] && [ "$(stat -c %a "$b/settings.json")" != 600 ]; then kill_ "R6 backup mode 0644"; else surv "R6 backup mode 0644"; fi
# O2 undo no longer checks a settings.json edited after prepare
imut O2 'if (sha(cur_s) if cur_s is not None else None) not in ok_s | {meta["orig_sha256"]}:' 'if False:'
d="$(mksb o2)"; ( cd "$d" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json ); inst "$ENG" --prepare --root "$d" --from up > "$T/r.out" 2>&1; b="$(sed -n 's/^backup=//p' "$T/r.out" | head -1)"
printf 'EDITED\n' > "$d/.claude/settings.json"; inst "$T/imut.py" --undo --root "$d" --backup "$b" > "$T/r.out" 2>&1
if [ "$(cat "$d/.claude/settings.json")" = EDITED ]; then surv "O2 undo post-prepare-edit check off (the edit survived: not detected)"; else kill_ "O2 undo post-prepare-edit check off (the edit was overwritten by the mutant)"; fi
# O3 the wrapper alone: dual mask removed -> an unusable TMPDIR blocks a push
d="$(mk o3)"; cp "$REAL/scripts/context/context_hook.py" "$REAL/scripts/context/delivery_log.py" "$d/scripts/context/"
printf '%s' '{"session_id":"s","tool_name":"Bash","tool_input":{"command":"git push"}}' > "$T/o3.in"
env -i HOME="$FH" PATH="$PATH" TMPDIR=/nonexistent/x HELIX_CONSTITUTION_MODE=dual bash "$d/scripts/context/context_hook.sh" PreToolUse < "$T/o3.in" >/dev/null 2>&1; rc0=$?
python3 -I - "$d/scripts/context/context_hook.sh" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); o='blockrc() { [ "$DUAL" = 1 ] && exit 0; '; assert s.count(o)==1; open(p,"w").write(s.replace(o,"blockrc() { "))
PY
env -i HOME="$FH" PATH="$PATH" TMPDIR=/nonexistent/x HELIX_CONSTITUTION_MODE=dual bash "$d/scripts/context/context_hook.sh" PreToolUse < "$T/o3.in" >/dev/null 2>&1; rc=$?
if [ "$rc0" = 0 ] && [ "$rc" = 2 ]; then kill_ "O3 dual mask removed from the wrapper"; else surv "O3 dual mask removed from the wrapper (ref rc=$rc0 mut rc=$rc)"; fi
# ---- review round 2 of PR 166: mutants of the hook and installer that only the installer suite can kill (each runs the whole suite in a copy)
# N1 an internal crash is rc 2 again; L lock wait 3 s -> 300 s; I incomplete last ledger row accepted; S staged-change refusal off;
# M manifest name-set check off; C context hooks copied to the local file again; K --check ignores a local mode override;
# W dual degraded text claims a block. Each must make test_install_context_hooks.sh report at least one failure.
smut() { # name relative_file old new
  local n="$1" f="$2" o="$3" w="$4" sd="$T/s_${1// /_}"; rm -rf "${sd:?}"; mkdir -p "$sd/tests/context" "$sd/.claude"
  cp -a "$REAL/scripts" "$REAL/config" "$REAL/progressive" "$REAL/Constitution.md" "$REAL/.gitignore" "$sd/" 2>/dev/null; cp "$REAL/.claude/settings.json" "$sd/.claude/"
  cp "$REAL/tests/context/test_install_context_hooks.sh" "$sd/tests/context/"
  python3 -I - "$sd/$f" "$o" "$w" <<'PY'
import sys; p,o,n=sys.argv[1:4]; s=open(p).read(); assert s.count(o)==1,(o,s.count(o)); open(p,"w").write(s.replace(o,n))
PY
  [ "$?" = 0 ] || { surv "$n (mutation did not apply)"; return; }
  ( cd "$sd" && CTX_WP10_SCRATCH="$T" nice -n 15 bash tests/context/test_install_context_hooks.sh > "$T/s.out" 2>&1 )
  if grep -q ' 0 failed' "$T/s.out"; then surv "$n"; else kill_ "$n ($(tail -1 "$T/s.out"))"; fi
  rm -rf "${sd:?}"
}
# anti-tautology: the UNMUTATED copy must pass the whole suite, otherwise every "kill" below would be an artefact of the copy
sd="$T/s_base"; rm -rf "${sd:?}"; mkdir -p "$sd/tests/context" "$sd/.claude"
cp -a "$REAL/scripts" "$REAL/config" "$REAL/progressive" "$REAL/Constitution.md" "$REAL/.gitignore" "$sd/" 2>/dev/null; cp "$REAL/.claude/settings.json" "$sd/.claude/"; cp "$REAL/tests/context/test_install_context_hooks.sh" "$sd/tests/context/"
( cd "$sd" && CTX_WP10_SCRATCH="$T" nice -n 15 bash tests/context/test_install_context_hooks.sh > "$T/s.out" 2>&1 ); rm -rf "${sd:?}"
grep -q ' 0 failed' "$T/s.out" || { printf 'FAIL the unmutated suite copy does not pass: %s\n' "$(grep -E '^FAIL' "$T/s.out" | head -3 | tr '\n' '|')"; exit 1; }
smut "N1 internal crash is rc 2" scripts/context/context_hook.py '        rc = 1       # not 2' '        rc = 2       # not 2'
smut "N6 lock wait 300 s" scripts/context/delivery_log.py 'LOCK_WAIT_SECONDS = 3.0' 'LOCK_WAIT_SECONDS = 300.0'
smut "N6 incomplete last row accepted" scripts/context/delivery_log.py '    if not data.endswith(b"\n"):' '    if False:'
smut "N6 staged-change refusal off" scripts/context/install_context_hooks.py 'if git(root, "diff", "--cached", "--quiet", "HEAD", "--", ".claude/settings.json")[0] != 0:' 'if False:'
smut "N6 manifest name-set check off" scripts/context/install_context_hooks.py 'if set(man) != want_names: raise ValueError("manifest names")' 'pass'
smut "N2 context hooks copied to local file" scripts/context/install_context_hooks.py 'cur_doc, dropped_ctx = strip_ctx(cur_doc)' 'dropped_ctx = 0'
smut "P1 strip_ctx drops operator hooks again (any hook naming context_hook, whole group)" scripts/context/install_context_hooks.py 'CTX_CMD = "/scripts/context/context_hook.sh"' 'CTX_CMD = "context_hook"'
smut "P1 strip_ctx matches a loose substring only in a kept group (filter off)" scripts/context/install_context_hooks.py 'hs = [h for h in g["hooks"] if not (isinstance(h, dict) and CTX_CMD in str(h.get("command", "")))]' 'hs = [] if any(isinstance(h, dict) and CTX_CMD in str(h.get("command", "")) for h in g["hooks"]) else list(g["hooks"])'
smut "P4 local file that is JSON but not an object is ok" scripts/context/install_context_hooks.py '    if not isinstance(ld, dict): return "invalid", None' '    pass'
smut "N3 --check ignores a local mode override" scripts/context/install_context_hooks.py 'if lk == "mode": out("state=mode-override' 'if False: out("state=mode-override'
smut "N4 dual degraded text claims a block" scripts/context/context_hook.py 'DEGRADED (dual mode, nothing is blocked)' 'DEGRADED (high-risk actions are blocked until fixed)'
printf '%d killed, %d survived\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
