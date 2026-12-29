#!/usr/bin/env bash
# tests/context/test_install_context_hooks.sh -- behaviour suite of scripts/context/install_context_hooks.sh and of the tracked
# project .claude/settings.json (context-efficiency WP10). RED-first: written before the installer existed.
# Purpose : drive the REAL installer through --check/--prepare/--apply/--undo in mktemp sandbox repositories under a fake HOME.
# Usage   : bash tests/context/test_install_context_hooks.sh        (about 40 s; one test at a time, nice -n 15)
# Output  : one ok/FAIL line per case, a final "N passed, M failed"; exit 0 only when M is 0.
# Side-effects: only inside a mktemp -d directory under CTX_WP10_SCRATCH (default /mnt/DATA1TB/claude-tmp-work/wp10, else TMPDIR),
#           removed at the end. Never touches the real HOME, the real checkout's .claude or any operator setting.
set -uo pipefail
REAL="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
INST="$REAL/scripts/context/install_context_hooks.sh"
BASE="${CTX_WP10_SCRATCH:-/mnt/DATA1TB/claude-tmp-work/wp10}"; [ -d "$BASE" ] || BASE="${TMPDIR:-/tmp}"
T="$(mktemp -d "$BASE/t.XXXXXX")"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
FH="$T/fakehome"; mkdir -p "$FH"
real_before="$(sha256sum "$REAL/.claude/settings.json" | cut -d' ' -f1)"
pass=0; fail=0
ok() { pass=$((pass+1)); printf 'ok   %s\n' "$1"; }
no() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '     %s\n' "$2"; }
chk() { # name cmd...
  local n="$1"; shift; if "$@" >"$T/chk.out" 2>&1; then ok "$n"; else no "$n" "$(tail -3 "$T/chk.out" | tr '\n' '|')"; fi; }
G() { git -c user.name=t -c user.email=t@t -c core.hooksPath=/dev/null "$@"; }
run() { env HOME="$FH" bash "$INST" "$@"; }
# sandbox: main without settings.json, branch up with the tracked file
mksb() { local d="${T:?}/${1:?}"; mkdir -p "$d"; ( cd "$d" && G init -q -b main && cp "$REAL/.gitignore" . && printf 'x\n' > a.txt && G add -A && G commit -qm base \
  && G checkout -qb up && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/settings.json && G add -f .claude/settings.json && G commit -qm tracked && G checkout -q main ); echo "$d"; }
OPER='{"env":{"FOO":"bar"},"permissions":{"allow":["Bash(ls:*)"]},"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"bash /home/x/label_sync.sh","timeout":5}]}],"Stop":[{"hooks":[{"type":"command","command":"echo stop"}]}]}}'
leaves() { python3 -I - "$@" <<'PY'
import json,sys
def walk(v,p=()):
    if isinstance(v,dict):
        for k,x in v.items(): yield from walk(x,p+(k,))
    elif isinstance(v,list):
        for x in v: yield from walk(x,p+("[]",))
    else: yield p+(json.dumps(v),)
have=set()
for f in sys.argv[2:]:
    try: have|=set(walk(json.load(open(f))))
    except FileNotFoundError: pass
want=set(walk(json.load(open(sys.argv[1]))))
miss=sorted(want-have)
for m in miss: print("LOST",m)
sys.exit(1 if miss else 0)
PY
}
hookcmd() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["hooks"][sys.argv[2]][0]["hooks"][0]["command"])' "$REAL/.claude/settings.json" "$1"; }

# 1 ignore rule
S="$(mksb ig)"; ( cd "$S" && mkdir -p .claude/sub && : > .claude/other.json && : > .claude/settings.local.json && : > .claude/sub/y )
for f in .claude/other.json .claude/settings.local.json .claude/sub/y; do chk "gitignore: $f stays ignored" bash -c "cd '$S' && git check-ignore -q $f"; done
chk "gitignore: .claude/settings.json is not ignored" bash -c "cd '$S' && ! git check-ignore -q .claude/settings.json"
# 2 the collision the installer exists for
S="$(mksb p1)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json )
cp "$S/.claude/settings.json" "$T/p1.orig"
chk "RED fact: a plain merge is refused by the untracked file" bash -c "cd '$S' && ! git -c user.name=t -c user.email=t@t merge --no-edit up"
run --check --root "$S" --from up > "$T/c1.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'state=conflict' "$T/c1.out" && ok "check: conflict reported, rc 1" || no "check: conflict reported" "rc=$rc $(cat "$T/c1.out")"
run --prepare --root "$S" --from up > "$T/p1.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "prepare rc 0" || no "prepare rc 0" "rc=$rc $(cat "$T/p1.out")"
B="$(sed -n 's/^backup=//p' "$T/p1.out" | head -1)"
[ -n "$B" ] && cmp -s "$B/settings.json" "$T/p1.orig" && ok "prepare: backup is byte-identical" || no "prepare: backup byte-identical" "B=$B"
[ -n "$B" ] && ( cd "$B" && sha256sum -c manifest.sha256 >/dev/null 2>&1 ) && ok "prepare: backup manifest verifies" || no "prepare: backup manifest verifies"
[ ! -e "$S/.claude/settings.json" ] && ok "prepare: collided file moved away" || no "prepare: collided file moved away"
chk "prepare: the pull now succeeds" bash -c "cd '$S' && git -c user.name=t -c user.email=t@t merge --no-edit up"
chk "prepare: no key lost (tracked + local cover every original leaf)" leaves "$T/p1.orig" "$S/.claude/settings.json" "$S/.claude/settings.local.json"
chk "prepare: label hook, permissions and Stop hook are in settings.local.json" bash -c "grep -q label_sync '$S/.claude/settings.local.json' && grep -q 'Bash(ls:\*)' '$S/.claude/settings.local.json' && grep -q 'echo stop' '$S/.claude/settings.local.json'"
chk "prepare: tracked file untouched (equals upstream bytes)" bash -c "cd '$S' && git diff --quiet up -- .claude/settings.json"
chk "prepare: settings.local.json stays ignored" bash -c "cd '$S' && git check-ignore -q .claude/settings.local.json"
chk "after merge: --check is ok" bash -c "env HOME='$FH' bash '$INST' --check --root '$S' --from up"
chk "apply: verifies the tracked file after the pull" bash -c "env HOME='$FH' bash '$INST' --apply --root '$S' --from up"
# undo
run --undo --root "$S" --backup "$B" > "$T/u1.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "undo rc 0" || no "undo rc 0" "rc=$rc $(cat "$T/u1.out")"
[ "$(sha256sum "$S/.claude/settings.json" | cut -d' ' -f1)" = "$(sha256sum "$T/p1.orig" | cut -d' ' -f1)" ] && ok "undo: original bytes restored (sha256)" || no "undo: original bytes restored"
[ ! -e "$S/.claude/settings.local.json" ] && ok "undo: settings.local.json that did not exist is removed" || no "undo: local removed"
# 3 existing local file: merged, backed up, restored
S="$(mksb p2)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json && printf '{"env":{"KEEP":"1"},"permissions":{"deny":["Bash(rm:*)"]}}\n' > .claude/settings.local.json )
cp "$S/.claude/settings.json" "$T/p2.s"; cp "$S/.claude/settings.local.json" "$T/p2.l"
run --prepare --root "$S" --from up > "$T/p2.out" 2>&1; rc=$?; B2="$(sed -n 's/^backup=//p' "$T/p2.out" | head -1)"
[ "$rc" = 0 ] && ok "prepare with an existing local file rc 0" || no "prepare with an existing local file" "rc=$rc $(cat "$T/p2.out")"
chk "existing local keys survive" leaves "$T/p2.l" "$S/.claude/settings.local.json"
chk "settings keys survive" leaves "$T/p2.s" "$S/.claude/settings.json" "$S/.claude/settings.local.json"
run --undo --root "$S" --backup "$B2" >/dev/null 2>&1
cmp -s "$S/.claude/settings.json" "$T/p2.s" && cmp -s "$S/.claude/settings.local.json" "$T/p2.l" && ok "undo restores both files byte-identically" || no "undo restores both files"
# 4 undo refusals
S="$(mksb p3)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json )
run --prepare --root "$S" --from up > "$T/p3.out" 2>&1; B3="$(sed -n 's/^backup=//p' "$T/p3.out" | head -1)"
printf '{"changed":1}\n' > "$S/.claude/settings.local.json"
run --undo --root "$S" --backup "$B3" > "$T/u3.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'changed after prepare' "$T/u3.out" && ok "undo refuses when settings.local.json changed after prepare" || no "undo refuses on changed local" "rc=$rc $(cat "$T/u3.out")"
run --undo --root "$S" --backup "$T/nobackup" >/dev/null 2>&1; [ "$?" = 2 ] && ok "undo without a backup: rc 2" || no "undo without a backup"
printf 'tamper\n' >> "$B3/settings.json"; rm -f "$S/.claude/settings.local.json"
run --undo --root "$S" --backup "$B3" > "$T/u3b.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'backup does not verify' "$T/u3b.out" && ok "undo refuses a tampered backup" || no "undo refuses a tampered backup" "rc=$rc $(cat "$T/u3b.out")"
# 5 prepare and apply edge cases
S="$(mksb p4)"
run --prepare --root "$S" --from up >/dev/null 2>&1; [ "$?" = 0 ] && ok "prepare with no collided file: no-op rc 0" || no "prepare no-op"
run --apply --root "$S" --from up > "$T/a4.out" 2>&1; rc=$?
[ "$rc" = 0 ] && [ -f "$S/.claude/settings.json" ] && ok "apply on a checkout that has not pulled: materialises the tracked file" || no "apply materialises" "rc=$rc $(cat "$T/a4.out")"
S="$(mksb p5)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json )
run --apply --root "$S" --from up > "$T/a5.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q -- '--prepare' "$T/a5.out" && cmp -s "$S/.claude/settings.json" <(printf '%s\n' "$OPER") && ok "apply refuses a differing file and leaves it untouched" || no "apply refuses a differing file" "rc=$rc"
run --prepare --root "$HOME" --from up >/dev/null 2>&1; [ "$?" = 2 ] && ok "refuses HOME as root" || no "refuses HOME as root"
run --prepare --root "$FH" --from up >/dev/null 2>&1; [ "$?" = 2 ] && ok "refuses the fake HOME as root" || no "refuses fake HOME as root"
run --bogus >/dev/null 2>&1; [ "$?" = 2 ] && ok "unknown argument: rc 2" || no "unknown argument"
# 6 the tracked file and the real hook
chk "tracked settings.json: gate passes on the real tree" bash "$REAL/scripts/gates/cm_context_hooks_registered.sh" "$REAL"
printf '{"session_id":"s-wp10","hook_event_name":"SessionStart","source":"startup"}' > "$T/ss.json"
hookcmd SessionStart > "$T/hc_ss.sh"; hookcmd PreToolUse > "$T/hc_pt.sh"
env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$REAL" HELIX_CONTEXT_STATE_DIR="$T/st" HELIX_CONSTITUTION_MODE=dual bash "$T/hc_ss.sh" < "$T/ss.json" > "$T/ss.out" 2>&1; rc=$?
grep -q 'HELIX-CTX DUAL' "$T/ss.out" && [ "$rc" = 0 ] && ok "registered SessionStart command runs and prints the HELIX-CTX DUAL line (hook run by hand, not a live session)" || no "registered command prints DUAL" "rc=$rc $(head -c 300 "$T/ss.out")"
printf '{"session_id":"s-wp10","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls -la"}}' > "$T/pt.json"
env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$REAL" HELIX_CONTEXT_STATE_DIR="$T/st" HELIX_CONSTITUTION_MODE=dual bash "$T/hc_pt.sh" < "$T/pt.json" > "$T/pt.out" 2>&1; rc=$?
if [ "$rc" = 0 ] && ! grep -q 'permissionDecision' "$T/pt.out"; then ok "router-safe command: hook exits 0 and never emits a permissionDecision (cannot skip a deny hook)"; else no "safe verdict emits no permission decision" "rc=$rc $(head -c 300 "$T/pt.out")"; fi
chk "PreToolUse matcher is * and NO hook carries onFailure (a failing hook can never block the operator)" python3 -I -c '
import json,sys
doc=json.load(open(sys.argv[1])); d=doc["hooks"]["PreToolUse"]
assert len(d)==1 and d[0]["matcher"]=="*" and "onFailure" not in d[0]["hooks"][0]
assert "onFailure" not in json.dumps(doc) and "permissionDecision" not in json.dumps(d)' "$REAL/.claude/settings.json"
# F-3 (corrected): only a risky word or path in the text blocks in progressive mode; plain `grep -r` is allowed
for c in 'grep -r foo .' 'grep -r password .'; do
  printf '{"session_id":"s-f9","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s"}}' "$c" > "$T/f9.json"
  env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$REAL" HELIX_CONTEXT_STATE_DIR="$T/st9" HELIX_CONSTITUTION_MODE=progressive bash "$REAL/scripts/context/context_hook.sh" PreToolUse < "$T/f9.json" > "$T/f9.out" 2>&1; rc=$?
  [ "$rc" = 0 ] && ok "F-3: '$c' is not blocked in progressive mode" || no "F-3 plain grep -r allowed ($c)" "rc=$rc"
done
# F-3: commit messages that mention a risky command are blocked by the current hook (accepted cost, documented)
printf '%s' '{"session_id":"s-f3","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git commit -F - <<EOF\nnote: do not git push or rm -rf here\nEOF"}}' > "$T/f3.json"
env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$REAL" HELIX_CONTEXT_STATE_DIR="$T/st3" HELIX_CONSTITUTION_MODE=progressive bash "$REAL/scripts/context/context_hook.sh" PreToolUse < "$T/f3.json" > "$T/f3.out" 2>&1; rc=$?
[ "$rc" = 2 ] && ok "F-3: a heredoc commit message that mentions git push / rm -rf is blocked in progressive mode (documented cost)" || no "F-3 blocked" "rc=$rc"
env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$REAL" HELIX_CONTEXT_STATE_DIR="$T/st4" HELIX_CONSTITUTION_MODE=dual bash "$REAL/scripts/context/context_hook.sh" PreToolUse < "$T/f3.json" > "$T/f3d.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "F-3: the same payload in dual mode (the registered mode) is not blocked" || no "F-3 dual not blocked" "rc=$rc"
# ---- review round 1 (PR 166): F3 nested ignore, F4 undo safety, F6 mode override, F7 modified tracked file, F9-F13 minors
S="$(mksb ig2)"; ( cd "$S" && mkdir -p sub/.claude tests/a/.claude scripts/x/.claude/projects && : > sub/.claude/settings.json && : > tests/a/.claude/.credentials.json && : > scripts/x/.claude/projects/s.jsonl && : > sub/.claude/settings.local.json )
for f in sub/.claude/settings.json tests/a/.claude/.credentials.json scripts/x/.claude/projects/s.jsonl sub/.claude/settings.local.json; do chk "F3: nested $f stays ignored" bash -c "cd '$S' && git check-ignore -q $f"; done
# F4a: an edit made after prepare is never overwritten by undo
S="$(mksb u1)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json )
run --prepare --root "$S" --from up > "$T/u1p.out" 2>&1; BU="$(sed -n 's/^backup=//p' "$T/u1p.out" | head -1)"
printf '{"edited":"after prepare"}\n' > "$S/.claude/settings.json"
run --undo --root "$S" --backup "$BU" > "$T/u1u.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'settings.json changed after prepare' "$T/u1u.out" && [ "$(cat "$S/.claude/settings.json")" = '{"edited":"after prepare"}' ] && ok "F4a: undo refuses and keeps a settings.json edited after prepare" || no "F4a undo keeps a post-prepare edit" "rc=$rc $(cat "$T/u1u.out")"
# F4b: an empty manifest or a tampered backup is refused BEFORE the live file is written
S="$(mksb u2)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json )
run --prepare --root "$S" --from up > "$T/u2p.out" 2>&1; BU="$(sed -n 's/^backup=//p' "$T/u2p.out" | head -1)"
printf 'LIVE\n' > "$S/.claude/settings.json"; : > "$BU/manifest.sha256"; printf 'TAMPER\n' > "$BU/settings.json"
run --undo --root "$S" --backup "$BU" > "$T/u2u.out" 2>&1; rc=$?
[ "$rc" = 1 ] && [ "$(cat "$S/.claude/settings.json")" = LIVE ] && ok "F4b: empty manifest + tampered backup refused, live file untouched" || no "F4b empty manifest refused before writing" "rc=$rc live=$(cat "$S/.claude/settings.json") $(cat "$T/u2u.out")"
S="$(mksb u3)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json )
run --prepare --root "$S" --from up > "$T/u3p.out" 2>&1; BU="$(sed -n 's/^backup=//p' "$T/u3p.out" | head -1)"
printf '../x  settings.json\n' > "$BU/manifest.sha256"
run --undo --root "$S" --backup "$BU" > "$T/u3u.out" 2>&1; rc=$?
[ "$rc" = 1 ] && ok "F4b: a manifest naming a path outside the backup is refused" || no "F4b manifest path refused" "rc=$rc"
# F6: a local mode override is refused at prepare and reported at apply
S="$(mksb m1)"; ( cd "$S" && mkdir -p .claude && printf '{"env":{"HELIX_CONSTITUTION_MODE":"progressive"}}\n' > .claude/settings.json )
cp "$S/.claude/settings.json" "$T/m1.orig"
run --prepare --root "$S" --from up > "$T/m1.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'overriding the registered context mode' "$T/m1.out" && cmp -s "$S/.claude/settings.json" "$T/m1.orig" && [ ! -e "$S/.claude/settings.local.json" ] && ok "F6: prepare refuses to carry a local progressive mode; nothing changed" || no "F6 prepare refuses a mode override" "rc=$rc $(cat "$T/m1.out")"
S="$(mksb m2)"; ( cd "$S" && mkdir -p .claude && printf '{"env":{"HELIX_CONSTITUTION_MODE":"progressive"}}\n' > .claude/settings.local.json )
run --apply --root "$S" --from up > "$T/m2.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'overrides the tracked value' "$T/m2.out" && ok "F6: apply returns 1 when settings.local.json overrides the mode" || no "F6 apply flags the override" "rc=$rc $(cat "$T/m2.out")"
S="$(mksb m3)"; ( cd "$S" && mkdir -p .claude && printf '{"env":{"HELIX_CONSTITUTION_MODE":"dual","K":"v"}}\n' > .claude/settings.json )
run --prepare --root "$S" --from up > "$T/m3.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "F6 false-positive guard: a local mode equal to the registered one is carried (rc 0)" || no "F6 same mode is allowed" "rc=$rc $(cat "$T/m3.out")"
# F7: a locally modified TRACKED file: the pull must work afterwards and the old context hooks are not copied
S="$T/t7"; mkdir -p "$S"
OLD="$(python3 -I - "$REAL/.claude/settings.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
for ev,es in d["hooks"].items():
    for e in es:
        for h in e["hooks"]:
            h["command"]='bash "$CLAUDE_PROJECT_DIR/scripts/context/context_hook.sh" '+ev
            if ev=="PreToolUse": h["onFailure"]="block"
d["env"]["OLDONLY"]="1"
print(json.dumps(d,indent=2))
PY
)"
( cd "$S" && G init -q -b main && cp "$REAL/.gitignore" . && mkdir -p .claude && printf '%s\n' "$OLD" > .claude/settings.json && G add -A && G add -f .claude/settings.json && G commit -qm old \
  && G checkout -qb up && cp "$REAL/.claude/settings.json" .claude/settings.json && G commit -qam new && G checkout -q main \
  && python3 -I -c 'import json;d=json.load(open(".claude/settings.json"));d["permissions"]={"allow":["Bash(ls:*)"]};json.dump(d,open(".claude/settings.json","w"),indent=2)' )
run --prepare --root "$S" --from up > "$T/t7.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "F7: prepare of a locally modified tracked file rc 0" || no "F7 prepare rc 0" "rc=$rc $(cat "$T/t7.out")"
chk "F7: the old context hooks were not copied into settings.local.json" bash -c "! grep -q context_hook '$S/.claude/settings.local.json'"
chk "F7: the local permission survived in settings.local.json" bash -c "grep -q 'Bash(ls:\*)' '$S/.claude/settings.local.json'"
chk "F7: the tracked file is clean again (no local change left)" bash -c "cd '$S' && git diff --quiet HEAD -- .claude/settings.json"
chk "F7: the pull now succeeds" bash -c "cd '$S' && git -c user.name=t -c user.email=t@t merge --no-edit up"
# F11: a symlinked backups directory is refused
S="$(mksb sl)"; ( cd "$S" && mkdir -p .claude "$T/elsewhere" && printf '%s\n' "$OPER" > .claude/settings.json && ln -s "$T/elsewhere" .claude/backups )
run --prepare --root "$S" --from up > "$T/sl.out" 2>&1; rc=$?
[ "$rc" = 1 ] && [ -z "$(ls -A "$T/elsewhere")" ] && ok "F11: a symlinked .claude/backups is refused, nothing written outside" || no "F11 symlinked backups" "rc=$rc $(cat "$T/sl.out")"
# F12: HOME unset still refuses via the passwd entry; GIT_* variables are ignored
HD="$(env -u HOME python3 -I -c 'import sys;sys.path.insert(0,sys.argv[1]);import install_context_hooks as m;print("|".join(sorted(m.homes())))' "$REAL/scripts/context")"
[ -n "$HD" ] && ok "F12: with HOME unset the home directory still comes from the passwd entry" || no "F12 HOME unset" "homes=$HD"
S="$(mksb gv)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json )
env HOME="$FH" GIT_DIR=/nonexistent GIT_INDEX_FILE=/nonexistent GIT_WORK_TREE=/nonexistent bash "$INST" --prepare --root "$S" --from up > "$T/gv.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "F12: inherited GIT_DIR / GIT_INDEX_FILE / GIT_WORK_TREE do not redirect the installer" || no "F12 GIT_* ignored" "rc=$rc $(cat "$T/gv.out")"
# F13: undo restores the original file mode
S="$(mksb md)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json && chmod 0640 .claude/settings.json )
run --prepare --root "$S" --from up > "$T/md.out" 2>&1; BM="$(sed -n 's/^backup=//p' "$T/md.out" | head -1)"
run --undo --root "$S" --backup "$BM" >/dev/null 2>&1
[ "$(stat -c %a "$S/.claude/settings.json")" = 640 ] && ok "F13: undo restores the original mode 0640" || no "F13 mode restored" "mode=$(stat -c %a "$S/.claude/settings.json")"
[ "$(stat -c %a "$BM/settings.json")" = 600 ] && ok "backup files are mode 0600" || no "backup file mode 0600"

# ---- F1: registration never locks the operator out in dual mode (the REAL registered commands, every failure mode)
SB="$T/hooksb"; mkdir -p "$SB"; ( cd "$REAL" && cp -a scripts config progressive Constitution.md "$SB/" 2>/dev/null ); rm -rf "${SB:?}/scripts/gates" 2>/dev/null
PUSH='{"session_id":"s-f1","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git push origin main"}}'
EDIT='{"session_id":"s-f1","hook_event_name":"PreToolUse","tool_name":"Edit","tool_input":{"file_path":"Constitution.md","old_string":"a","new_string":"b"}}'
LSP='{"session_id":"s-f1","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"}}'
dualrc() { # name project_dir payload [extra env assignments...] ; runs the REAL registered PreToolUse command
  local n="$1" pd="$2" pl="$3"; shift 3
  printf '%s' "$pl" > "$T/f1.in"
  env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$pd" HELIX_CONTEXT_STATE_DIR="$T/f1st" HELIX_CONSTITUTION_MODE=dual "$@" bash "$T/hc_pt.sh" < "$T/f1.in" > "$T/f1.out" 2>&1; local rc=$?
  [ "$rc" = 0 ] && ok "F1 dual: $n -> exit 0" || no "F1 dual: $n must exit 0" "rc=$rc $(head -c 200 "$T/f1.out")"; }
dualrc "healthy risky push" "$SB" "$PUSH"
dualrc "TMPDIR unusable (mktemp fails)" "$SB" "$LSP" TMPDIR=/nonexistent/dir
dualrc "TMPDIR unusable, risky push" "$SB" "$PUSH" TMPDIR=/nonexistent/dir
: > "$T/notadir"; dualrc "state dir is a file (unwritable), push" "$SB" "$PUSH" HELIX_CONTEXT_STATE_DIR="$T/notadir"
dualrc "state dir is a file, governance edit" "$SB" "$EDIT" HELIX_CONTEXT_STATE_DIR="$T/notadir"
mkdir -p "$T/nopy"; for b in bash nice head mktemp rm dirname cat; do ln -sf "$(command -v $b)" "$T/nopy/$b"; done
printf '%s' "$PUSH" > "$T/f1.in"; env -i HOME="$FH" PATH="$T/nopy" CLAUDE_PROJECT_DIR="$SB" HELIX_CONTEXT_STATE_DIR="$T/f1st" HELIX_CONSTITUTION_MODE=dual "$T/nopy/bash" "$T/hc_pt.sh" < "$T/f1.in" > "$T/f1.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "F1 dual: python3 missing -> exit 0" || no "F1 dual: python3 missing" "rc=$rc $(head -c 200 "$T/f1.out")"
SC="$T/hooksb_conf"; rm -rf "${SC:?}"; cp -a "$SB" "$SC"; f="$(ls "$SC"/config/context/*.json | head -1)"; printf '<<<<<<< HEAD\n{}\n=======\n{}\n>>>>>>> x\n' > "$f"
dualrc "conflict markers in a context table, push" "$SC" "$PUSH"
dualrc "conflict markers in a context table, governance edit" "$SC" "$EDIT"
SC="$T/hooksb_syn"; rm -rf "${SC:?}"; cp -a "$SB" "$SC"; printf '<<<<<<< HEAD\nif then fi (\n' >> "$SC/scripts/context/context_hook.sh"
dualrc "syntax error / conflict marker in context_hook.sh, push" "$SC" "$PUSH"
dualrc "syntax error in context_hook.sh, ls" "$SC" "$LSP"
dualrc "wrapper script missing" "$T/nowhere" "$PUSH"
dualrc "CLAUDE_PROJECT_DIR empty" "" "$PUSH"
dualrc "no session_id, risky push" "$SB" '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git push origin main"}}'
dualrc "unusual agent_id, risky push" "$SB" '{"session_id":"s","agent_id":"bad id!!","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git push origin main"}}'
dualrc "payload is not JSON, push text" "$SB" 'git push origin main {{{'
python3 -I -c 'import sys;sys.stdout.write("{\"session_id\":\"s\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git push\"},\"pad\":\""+"x"*(9*1024*1024)+"\"}")' > "$T/big.json"
env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$SB" HELIX_CONTEXT_STATE_DIR="$T/f1st" HELIX_CONSTITUTION_MODE=dual bash "$T/hc_pt.sh" < "$T/big.json" > "$T/f1.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "F1 dual: input over 8 MiB -> exit 0" || no "F1 dual: oversize input" "rc=$rc"
# the python entry itself never returns 2 in dual (also without the shell mask)
printf '%s' "$PUSH" > "$T/f1.in"; env -i HOME="$FH" PATH="$PATH" HELIX_CONTEXT_STATE_DIR="$T/notadir" HELIX_CONSTITUTION_MODE=dual python3 -I "$SB/scripts/context/context_hook.py" PreToolUse --root "$SB" < "$T/f1.in" >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && ok "F1 dual: context_hook.py alone returns 0 even when its state dir is unusable" || no "F1 dual: python alone" "rc=$rc"
# the same failures still block in progressive mode (the mask is dual-only; WP9 keeps the fail-closed behaviour)
printf '%s' "$PUSH" > "$T/f1.in"; env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$SB" HELIX_CONTEXT_STATE_DIR="$T/notadir" HELIX_CONSTITUTION_MODE=progressive bash "$T/hc_pt.sh" < "$T/f1.in" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok "F1 guard: the same unwritable state dir still blocks a push in progressive mode (fail-closed kept)" || no "F1 progressive still fails closed" "rc=$rc"
# bounded ledger cost: 45,000 rows, 16 parallel PreToolUse calls, well under the 15 s hook timeout
python3 -I - "$SB/scripts/context" "$T/f1led" <<'PY'
import sys, os, json
sys.path.insert(0, sys.argv[1]); import delivery_log as d
os.makedirs(sys.argv[2], mode=0o700, exist_ok=True)
p = d.ledger_path(sys.argv[2], "s-perf"); prev = ""
with open(p, "w") as f:
    for n in range(1, 45001):
        r = {"agent": "main", "ev": "PreToolUse", "kind": "shadow", "must": [], "should": [], "blocked": False, "catalog": "x", "seq": n}
        r["h"] = d._chain(prev, {k: v for k, v in r.items() if k != "h"}); prev = r["h"]
        f.write(json.dumps(r, sort_keys=True, separators=(",", ":"), ensure_ascii=True) + "\n")
os.chmod(p, 0o600)
PY
printf '%s' '{"session_id":"s-perf","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls -la"}}' > "$T/perf.in"
t0=$(date +%s.%N); pids=""
for i in $(seq 16); do env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$SB" HELIX_CONTEXT_STATE_DIR="$T/f1led" HELIX_CONSTITUTION_MODE=dual bash "$T/hc_pt.sh" < "$T/perf.in" > "$T/perf.$i.out" 2>&1 & pids="$pids $!"; done
bad=0; for p in $pids; do wait "$p" || bad=$((bad+1)); done; t1=$(date +%s.%N)
el="$(python3 -I -c 'import sys;print("%.1f"%(float(sys.argv[2])-float(sys.argv[1])))' "$t0" "$t1")"
python3 -I -c 'import sys;sys.exit(0 if float(sys.argv[1])<8.0 else 1)' "$el" && [ "$bad" = 0 ] && ok "F1 perf: 16 parallel calls on a 45,000-row ledger took ${el} s (< 8 s, hook timeout 15 s), all exit 0" || no "F1 perf" "elapsed=$el failures=$bad"
python3 -I -c 'import sys;sys.path.insert(0,sys.argv[1]);import delivery_log as d;r=d.read_rows(d.ledger_path(sys.argv[2],"s-perf"));assert len(r)==45016,len(r)' "$SB/scripts/context" "$T/f1led" 2>"$T/perf.err" && ok "F1 perf: the ledger is still a valid chain of 45,016 rows after the parallel appends" || no "F1 perf chain" "$(tail -2 "$T/perf.err")"

# ---- review round 2 (PR 166): N1 progressive crash is not a block, N2 edited context hook, N3 check/apply local file, N4 wording, N6 adopted mutants
# N1: a broken delivery_log.py (conflict marker) must not turn into rc 2 for harmless events in progressive mode; a push stays blocked
SC="$T/hooksb_dl"; rm -rf "${SC:?}"; cp -a "$SB" "$SC"; printf '<<<<<<< HEAD\nx = (\n' >> "$SC/scripts/context/delivery_log.py"
n1() { # name mode payload expected_rc
  printf '%s' "$3" > "$T/n1.in"
  env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$SC" HELIX_CONTEXT_STATE_DIR="$T/n1st" HELIX_CONSTITUTION_MODE="$2" bash "$T/hc_pt.sh" < "$T/n1.in" > "$T/n1.out" 2>&1; local rc=$?
  [ "$rc" = "$4" ] && ok "N1: $1 -> exit $4" || no "N1: $1 expected exit $4" "rc=$rc $(head -c 200 "$T/n1.out")"; }
n1 "progressive, broken delivery_log.py, ls" progressive "$LSP" 0
n1 "progressive, broken delivery_log.py, Read of the broken file" progressive '{"session_id":"s-n1","hook_event_name":"PreToolUse","tool_name":"Read","tool_input":{"file_path":"scripts/context/delivery_log.py"}}' 0
n1 "progressive, broken delivery_log.py, git push stays blocked" progressive "$PUSH" 2
n1 "dual, broken delivery_log.py, git push" dual "$PUSH" 0
# the python entry alone: an internal crash is rc 1 (not 2) in progressive
printf '%s' "$LSP" > "$T/n1.in"; env -i HOME="$FH" PATH="$PATH" HELIX_CONTEXT_STATE_DIR="$T/n1st" HELIX_CONSTITUTION_MODE=progressive python3 -I "$SC/scripts/context/context_hook.py" PreToolUse --root "$SC" < "$T/n1.in" >/dev/null 2>&1; rc=$?
[ "$rc" = 1 ] && ok "N1: context_hook.py alone returns 1 (an internal error, not a block) in progressive" || no "N1 python alone rc 1" "rc=$rc"
# N4: the dual degraded text must not claim anything is blocked
SC="$T/hooksb_conf2"; rm -rf "${SC:?}"; cp -a "$SB" "$SC"; f="$(ls "$SC"/config/context/*.json | head -1)"; printf '<<<<<<< HEAD\n{}\n=======\n{}\n>>>>>>> x\n' > "$f"
printf '%s' "$PUSH" > "$T/n4.in"; env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$SC" HELIX_CONTEXT_STATE_DIR="$T/n4st" HELIX_CONSTITUTION_MODE=dual bash "$T/hc_pt.sh" < "$T/n4.in" > "$T/n4.out" 2>&1; rc=$?
[ "$rc" = 0 ] && grep -q 'DEGRADED' "$T/n4.out" && ! grep -qiE 'are blocked|was blocked|blocked until' "$T/n4.out" && ok "N4: dual degraded notice says nothing is blocked (and nothing is)" || no "N4 dual degraded wording" "rc=$rc $(head -c 300 "$T/n4.out")"
# N6a: a ledger lock held by another process delays a dual call by at most the bounded wait (3 s), never 300 s
python3 -I - "$SB/scripts/context" "$T/n6st" <<'PY'
import sys, os, json
sys.path.insert(0, sys.argv[1]); import delivery_log as d
os.makedirs(sys.argv[2], mode=0o700, exist_ok=True)
p = d.ledger_path(sys.argv[2], "s-n6lock")
r = {"agent": "main", "ev": "PreToolUse", "kind": "shadow", "must": [], "should": [], "blocked": False, "catalog": "x", "seq": 1}
r["h"] = d._chain("", {k: v for k, v in r.items() if k != "h"})
open(p, "w").write(json.dumps(r, sort_keys=True, separators=(",", ":"), ensure_ascii=True) + "\n"); os.chmod(p, 0o600)
PY
LEDG="$(python3 -I -c 'import sys;sys.path.insert(0,sys.argv[1]);import delivery_log as d;print(d.ledger_path(sys.argv[2],"s-n6lock"))' "$SB/scripts/context" "$T/n6st")"
python3 -I -c 'import fcntl,sys,time;f=open(sys.argv[1],"ab");fcntl.flock(f.fileno(),fcntl.LOCK_EX);time.sleep(25)' "$LEDG" & HOLD=$!
sleep 1; printf '%s' '{"session_id":"s-n6lock","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"}}' > "$T/n6.in"
t0=$(date +%s.%N); env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$SB" HELIX_CONTEXT_STATE_DIR="$T/n6st" HELIX_CONSTITUTION_MODE=dual bash "$T/hc_pt.sh" < "$T/n6.in" > "$T/n6.out" 2>&1; rc=$?; t1=$(date +%s.%N)
kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null
el="$(python3 -I -c 'import sys;print("%.1f"%(float(sys.argv[2])-float(sys.argv[1])))' "$t0" "$t1")"
python3 -I -c 'import sys;sys.exit(0 if float(sys.argv[1])<8.0 else 1)' "$el" && [ "$rc" = 0 ] && ok "N6: a held ledger lock delays a dual call ${el} s (< 8 s), exit 0" || no "N6 lock wait bounded" "elapsed=$el rc=$rc"
# N6b: a last ledger row that is complete JSON but has no newline is not appended to (the file is left as it is)
python3 -I - "$SB/scripts/context" "$T/n6st" <<'PY'
import sys, os, json
sys.path.insert(0, sys.argv[1]); import delivery_log as d
p = d.ledger_path(sys.argv[2], "s-n6inc")
r = {"agent": "main", "ev": "PreToolUse", "kind": "shadow", "must": [], "should": [], "blocked": False, "catalog": "x", "seq": 1}
r["h"] = d._chain("", {k: v for k, v in r.items() if k != "h"})
open(p, "w").write(json.dumps(r, sort_keys=True, separators=(",", ":"), ensure_ascii=True) + " "); os.chmod(p, 0o600)   # complete JSON, no newline (one trailing space: dropping the last char still parses)
PY
LEDI="$(python3 -I -c 'import sys;sys.path.insert(0,sys.argv[1]);import delivery_log as d;print(d.ledger_path(sys.argv[2],"s-n6inc"))' "$SB/scripts/context" "$T/n6st")"
s0="$(stat -c %s "$LEDI")"; printf '%s' '{"session_id":"s-n6inc","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"}}' > "$T/n6.in"
env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$SB" HELIX_CONTEXT_STATE_DIR="$T/n6st" HELIX_CONSTITUTION_MODE=dual bash "$T/hc_pt.sh" < "$T/n6.in" > "$T/n6.out" 2>&1; rc=$?
[ "$rc" = 0 ] && [ "$(stat -c %s "$LEDI")" = "$s0" ] && ok "N6: an incomplete last ledger row is not appended to (exit 0, file unchanged)" || no "N6 incomplete last row" "rc=$rc size=$(stat -c %s "$LEDI") was $s0"
# N6c: a staged change to the tracked file is refused by prepare, nothing changed
S="$T/t7s"; rm -rf "${S:?}"; mkdir -p "$S"
( cd "$S" && G init -q -b main && cp "$REAL/.gitignore" . && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/settings.json && G add -A && G add -f .claude/settings.json && G commit -qm tracked \
  && python3 -I -c 'import json;d=json.load(open(".claude/settings.json"));d["permissions"]={"allow":["Bash(ls:*)"]};json.dump(d,open(".claude/settings.json","w"),indent=2)' && G add -f .claude/settings.json )
cp "$S/.claude/settings.json" "$T/t7s.orig"
run --prepare --root "$S" --from HEAD > "$T/t7s.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'staged change' "$T/t7s.out" && cmp -s "$S/.claude/settings.json" "$T/t7s.orig" && [ ! -e "$S/.claude/settings.local.json" ] && ok "N6: prepare refuses a staged change to the tracked file, nothing changed" || no "N6 staged change refused" "rc=$rc $(cat "$T/t7s.out")"
# N6d: a manifest that names a local file the backup never had is refused before the live file is written
S="$(mksb u4)"; ( cd "$S" && mkdir -p .claude && printf '%s\n' "$OPER" > .claude/settings.json )
run --prepare --root "$S" --from up > "$T/u4p.out" 2>&1; BU="$(sed -n 's/^backup=//p' "$T/u4p.out" | head -1)"
printf '{}\n' > "$BU/settings.local.json"; printf '%s  settings.local.json\n' "$(sha256sum "$BU/settings.local.json" | cut -d' ' -f1)" >> "$BU/manifest.sha256"   # a known name that this backup never had (had_local is false)
run --undo --root "$S" --backup "$BU" > "$T/u4u.out" 2>&1; rc=$?
[ "$rc" = 1 ] && [ ! -e "$S/.claude/settings.json" ] && ok "N6: a manifest naming a local file the backup never had is refused, nothing written" || no "N6 manifest name set" "rc=$rc $(cat "$T/u4u.out")"
# N2: an operator-edited context hook is not copied into settings.local.json (it would run twice); own non-context hooks are kept
S="$T/t2"; rm -rf "${S:?}"; mkdir -p "$S"
EDITED="$(python3 -I - "$REAL/.claude/settings.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
d["hooks"]["PostToolUse"][0]["hooks"][0]["timeout"]=30
d["hooks"]["Stop"]=[{"hooks":[{"type":"command","command":"echo stop"}]}]
print(json.dumps(d,indent=2))
PY
)"
( cd "$S" && G init -q -b main && cp "$REAL/.gitignore" . && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/settings.json && G add -A && G add -f .claude/settings.json && G commit -qm tracked && printf '%s\n' "$EDITED" > .claude/settings.json )
run --prepare --root "$S" --from HEAD > "$T/t2.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "N2: prepare with an edited context hook rc 0" || no "N2 prepare rc 0" "rc=$rc $(cat "$T/t2.out")"
chk "N2: no context hook was copied into settings.local.json" bash -c "! grep -q context_hook '$S/.claude/settings.local.json'"
chk "N2: the operator's own Stop hook was kept in settings.local.json" bash -c "grep -q 'echo stop' '$S/.claude/settings.local.json'"
chk "N2: the edited context hook is warned about and kept in the backup" bash -c "grep -q 'context hook(s)' '$T/t2.out' && grep -rq '\"timeout\": 30' \"\$(sed -n 's/^backup=//p' '$T/t2.out' | head -1)/settings.json\""
# N3: --check reports a local mode override and an invalid local file; --apply refuses an invalid local file
S="$(mksb c1)"; ( cd "$S" && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/settings.json && printf '{"env":{"HELIX_CONSTITUTION_MODE":"progressive"}}\n' > .claude/settings.local.json )
run --check --root "$S" --from up > "$T/c1.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'state=mode-override' "$T/c1.out" && ok "N3: --check reports a local progressive override (rc 1, not state=ok)" || no "N3 check mode override" "rc=$rc $(cat "$T/c1.out")"
S="$(mksb c2)"; ( cd "$S" && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/settings.json && printf '{not json\n' > .claude/settings.local.json )
run --check --root "$S" --from up > "$T/c2.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'state=local-invalid' "$T/c2.out" && ok "N3: --check reports an invalid settings.local.json (rc 1)" || no "N3 check invalid local" "rc=$rc $(cat "$T/c2.out")"
run --apply --root "$S" --from up > "$T/c2a.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'not a valid JSON object' "$T/c2a.out" && ok "N3: --apply refuses an invalid settings.local.json (rc 1)" || no "N3 apply invalid local" "rc=$rc $(cat "$T/c2a.out")"
S="$(mksb c3)"; ( cd "$S" && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/settings.json )
run --check --root "$S" --from up > "$T/c3.out" 2>&1; rc=$?
[ "$rc" = 0 ] && grep -q 'state=ok' "$T/c3.out" && ok "N3 false-positive guard: --check without a local file stays state=ok rc 0" || no "N3 check ok" "rc=$rc $(cat "$T/c3.out")"

S="$(mksb c3)"; ( cd "$S" && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/settings.json && printf '[1]\n' > .claude/settings.local.json )
run --check --root "$S" --from up > "$T/c4.out" 2>&1; rc=$?
[ "$rc" = 1 ] && grep -q 'state=local-invalid' "$T/c4.out" && ok "P4: --check reports a settings.local.json that is valid JSON but not an object (rc 1)" || no "P4 check non-object local" "rc=$rc $(cat "$T/c4.out")"
# P1 (review round 3): operator hooks next to / named like ours are kept; only our own single hook is dropped
p1case() { # name mode(same|own)
  S="$T/$1"; rm -rf "${S:?}"; mkdir -p "$S"
  EDP1="$(python3 -I - "$REAL/.claude/settings.json" "$2" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); mode=sys.argv[2]
if mode=="same":   d["hooks"]["PreToolUse"][0]["hooks"].append({"type":"command","command":"bash /op/jev-gate.sh"})
else:              d["hooks"]["PreToolUse"].append({"hooks":[{"type":"command","command":"/home/op/my_context_hook_logger.sh"}]})
print(json.dumps(d,indent=2))
PY
)"
  ( cd "$S" && G init -q -b main && cp "$REAL/.gitignore" . && mkdir -p .claude && cp "$REAL/.claude/settings.json" .claude/settings.json && G add -A && G add -f .claude/settings.json && G commit -qm tracked && printf '%s\n' "$EDP1" > .claude/settings.json )
  run --prepare --root "$S" --from HEAD > "$T/$1.out" 2>&1; rc=$?
}
p1case p1a same
[ "$rc" = 0 ] && ok "P1a: prepare rc 0 (operator hook in the same group as ours)" || no "P1a rc" "rc=$rc $(cat "$T/p1a.out")"
chk "P1a: the operator hook in our group is kept in settings.local.json" bash -c "grep -q 'jev-gate.sh' '$S/.claude/settings.local.json'"
chk "P1a: our own hook is not copied to settings.local.json" bash -c "! grep -q '/scripts/context/context_hook.sh' '$S/.claude/settings.local.json'"
p1case p1b own
[ "$rc" = 0 ] && ok "P1b: prepare rc 0 (operator hook named *context_hook* in its own group)" || no "P1b rc" "rc=$rc $(cat "$T/p1b.out")"
chk "P1b: the operator hook with context_hook in its file name is kept" bash -c "grep -q 'my_context_hook_logger.sh' '$S/.claude/settings.local.json'"
chk "P1b: our own hook is not copied to settings.local.json" bash -c "! grep -q '/scripts/context/context_hook.sh' '$S/.claude/settings.local.json'"
# 7 nothing real was touched
[ "$(sha256sum "$REAL/.claude/settings.json" | cut -d' ' -f1)" = "$real_before" ] && ok "the real checkout's .claude/settings.json is unchanged" || no "real settings.json unchanged"
[ -z "$(ls -A "$FH")" ] && ok "fake HOME stayed empty" || no "fake HOME stayed empty" "$(ls -A "$FH")"
printf '%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
