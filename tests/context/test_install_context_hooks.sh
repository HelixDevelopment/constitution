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
OPER='{"env":{"FOO":"bar","HELIX_CONSTITUTION_MODE":"progressive"},"permissions":{"allow":["Bash(ls:*)"]},"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"bash /home/x/label_sync.sh","timeout":5}]}],"Stop":[{"hooks":[{"type":"command","command":"echo stop"}]}]}}'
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
chk "PreToolUse matcher is * and onFailure is block (no narrowing a deny hook could be skipped by)" python3 -I -c '
import json,sys
d=json.load(open(sys.argv[1]))["hooks"]["PreToolUse"]
assert len(d)==1 and d[0]["matcher"]=="*" and d[0]["hooks"][0]["onFailure"]=="block"
assert "permissionDecision" not in json.dumps(d)' "$REAL/.claude/settings.json"
# F-3: commit messages that mention a risky command are blocked by the current hook (accepted cost, documented)
printf '%s' '{"session_id":"s-f3","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git commit -F - <<EOF\nnote: do not git push or rm -rf here\nEOF"}}' > "$T/f3.json"
env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$REAL" HELIX_CONTEXT_STATE_DIR="$T/st3" HELIX_CONSTITUTION_MODE=progressive bash "$REAL/scripts/context/context_hook.sh" PreToolUse < "$T/f3.json" > "$T/f3.out" 2>&1; rc=$?
[ "$rc" = 2 ] && ok "F-3: a heredoc commit message that mentions git push / rm -rf is blocked in progressive mode (documented cost)" || no "F-3 blocked" "rc=$rc"
env -i HOME="$FH" PATH="$PATH" CLAUDE_PROJECT_DIR="$REAL" HELIX_CONTEXT_STATE_DIR="$T/st4" HELIX_CONSTITUTION_MODE=dual bash "$REAL/scripts/context/context_hook.sh" PreToolUse < "$T/f3.json" > "$T/f3d.out" 2>&1; rc=$?
[ "$rc" = 0 ] && ok "F-3: the same payload in dual mode (the registered mode) is not blocked" || no "F-3 dual not blocked" "rc=$rc"
# 7 nothing real was touched
[ "$(sha256sum "$REAL/.claude/settings.json" | cut -d' ' -f1)" = "$real_before" ] && ok "the real checkout's .claude/settings.json is unchanged" || no "real settings.json unchanged"
[ -z "$(ls -A "$FH")" ] && ok "fake HOME stayed empty" || no "fake HOME stayed empty" "$(ls -A "$FH")"
printf '%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
