#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_router.sh - suite for scripts/context/router.py (context-efficiency plan WP3), written before the router.
# Purpose : prove the shadow router: golden fixtures with a reviewer-written oracle, determinism, bounded fail-closed
#           fallback at every budget tier, the push class after an ambiguous prompt, blocking of an unparseable
#           risky command, exit 2 on unreadable input, shadow-only mode, declarations that only add, the data check,
#           and control needles for the measurements.
# Usage   : bash tests/context/test_router.sh      Exit 0 only when every check passes.
# Side-effects: writes only inside a mktemp -d directory it removes; fake HOME.
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REAL="$(cd "$H/../.." && pwd)"
R="${ROUTER:-$REAL/scripts/context/router.py}"; DR="${ROUTER_ROOT:-$REAL}"; RUNS="${ROUTER_RUNS:-3}"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
pass=0; fail=0
ok()  { pass=$((pass+1)); printf 'ok   %s\n' "$1"; }
bad() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2' want '$3')"; fi; }
route() { # event payload-json window [extra args...] -> stdout JSON in $T/out, rc in $RC
  local ev="$1" pl="$2" win="$3"; shift 3; printf '%s' "$pl" > "$T/pl.json"
  nice -n 15 python3 -I "$R" --root "${ROOT:-$DR}" --event "$ev" --payload "$T/pl.json" --agent t --window "$win" --shadow-log "$T/shadow.jsonl" "$@" > "$T/out" 2>"$T/err"; RC=$?; }
jq_() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(eval(sys.argv[2],{"d":d,"len":len,"sorted":sorted,"set":set}))' "$T/out" "$1" 2>/dev/null; }

# 1 golden fixtures
nice -n 15 python3 -I "$H/router_golden.py" --root "$DR" --router "$R" --runs "$RUNS" --json "$T/g.json" > "$T/g.txt" 2>&1; rc=$?
chk "golden fixtures: zero missing labelled anchors, zero forbidden, expectations met, 3 identical runs" "$rc" 0
[ "$rc" = 0 ] || grep -E '^FAIL' "$T/g.txt" | head -20
nice -n 15 python3 -I "$H/router_golden.py" --root "$DR" --router "$R" --runs "$RUNS" --fixtures "$H/golden_independent" > "$T/gi.txt" 2>&1; rc=$?
chk "independent golden fixtures (labelled by a separate agent from the canon only): all met" "$rc" 0
[ "$rc" = 0 ] || grep -E '^FAIL' "$T/gi.txt" | head -10
n=$(ls "$H"/golden/*.json 2>/dev/null | wc -l); [ "$n" -ge 40 ] && ok "at least 40 golden fixtures ($n)" || bad "fewer than 40 fixtures ($n)"
# 2 the fixtures cover every trigger group (by the groups of the labelled anchors, from the generated L1 index)
python3 -I - "$REAL" <<'PY' && ok "every trigger group has a fixture whose labelled anchors belong to it" || bad "a trigger group has no fixture"
import glob,json,sys,re
root=sys.argv[1]
grp={};cur=None
for l in open(root+"/progressive/index.md",encoding="utf-8"):
    if l.startswith("## "): cur=l[3:].strip()
    elif l.startswith("ids: ") and cur:
        for i in l[5:].strip().split(","): grp.setdefault(i,set()).add(cur)
want=set(json.load(open(root+"/config/context/group_triggers.json"))["groups"])
have=set()
for f in glob.glob(root+"/tests/context/golden/*.json"):
    for i in json.load(open(f))["required"]+json.load(open(f)).get("expect_must",[]): have|=grp.get(i,set())
sys.exit(0 if want<=have else (print("missing",sorted(want-have)) or 1))
PY
# 3 fallback at every budget tier: bounded, L1 pointer, never the corpus
for w in unknown 200000 1000000; do
  route UserPromptSubmit '{"prompt":"do the thing we discussed"}' "$w"
  chk "fallback tier $w: exit 0" "$RC" 0
  chk "fallback tier $w: bounded and L1 included" "$(jq_ 'd["fallback"]=="bounded" and "L1" in d["layers"]')" True
  chk "fallback tier $w: lists far fewer ids than the corpus (<=24 of 332)" "$(jq_ 'len(d["must"])+len(d["should"])+len(d["pending"])<=24')" True
  chk "fallback tier $w: unresolved names the cause" "$(jq_ '"prompt:no-group-matched" in d["unresolved"]')" True
done
# 4 push after an ambiguous prompt needs exactly the push class
route PreToolUse '{"tool_name":"Bash","tool_input":{"command":"git push"}}' unknown
chk "push: class push" "$(jq_ 'd["action_class"]')" push
chk "push: must is exactly 113 and 299" "$(jq_ 'sorted(d["must"])')" "['11.4.113', '11.4.299']"
chk "push: not blocked by the router in shadow mode" "$(jq_ 'd["blocked"]')" False
# 5 unparseable command
route PreToolUse '{"tool_name":"Bash","tool_input":{"command":"rm -rf \"$X"}}' unknown
chk "unparseable risky command is blocked" "$(jq_ 'd["blocked"]')" True
chk "unparseable risky command still names the delete class" "$(jq_ 'd["must"]')" "['11.4.287']"
route PreToolUse '{"tool_name":"Bash","tool_input":{"command":"echo \"hello"}}' unknown
chk "unparseable benign command is not blocked" "$(jq_ 'd["blocked"]')" False
chk "unparseable benign command reports unresolved" "$(jq_ '"command:unparseable" in d["unresolved"]')" True
# 6 unreadable input
printf 'not json' > "$T/pl.json"
nice -n 15 python3 -I "$R" --root "$DR" --event PreToolUse --payload "$T/pl.json" --shadow-log "$T/shadow.jsonl" > "$T/out" 2>"$T/err"; RC=$?
chk "invalid payload json: exit 2" "$RC" 2
chk "invalid payload json: fail-closed output, fallback bounded" "$(jq_ 'd["fallback"]=="bounded"')" True
nice -n 15 python3 -I "$R" --root "$DR" --event Bogus --payload "$T/pl.json" --shadow-log "$T/shadow.jsonl" > "$T/out" 2>"$T/err"; RC=$?
chk "unknown event: exit 2" "$RC" 2
nice -n 15 python3 -I "$R" --root "$DR" --event PreToolUse --payload "$T/none.json" --shadow-log "$T/shadow.jsonl" > "$T/out" 2>"$T/err"; RC=$?
chk "missing payload file: exit 2" "$RC" 2
nice -n 15 python3 -I "$R" --root "$DR" --event PreToolUse --payload "$T/pl.json" --window banana --shadow-log "$T/shadow.jsonl" > "$T/out" 2>"$T/err"; RC=$?
chk "bad window value: exit 2 or unresolved window, never a crash" "$([ "$RC" = 0 ] || [ "$RC" = 2 ] && echo y)" y
# unreadable catalog: a recursive delete blocks, git status does not
mkdir -p "$T/nocat/scripts/context" "$T/nocat/config/context" "$T/nocat/progressive"
ROOT="$T/nocat"
route PreToolUse '{"tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/x"}}' unknown
chk "no catalog: exit 2" "$RC" 2
chk "no catalog: recursive delete is blocked" "$(jq_ 'd["blocked"]')" True
route PreToolUse '{"tool_name":"Bash","tool_input":{"command":"git status"}}' unknown
chk "no catalog: git status is not blocked" "$(jq_ 'd["blocked"]')" False
chk "no catalog: git status still flags the fallback" "$(jq_ 'd["fallback"]')" bounded
unset ROOT
# 7 shadow only
rm -f "$T/shadow.jsonl"
route UserPromptSubmit '{"prompt":"Fix the crash and push to the upstream"}' unknown
chk "shadow: mode is shadow" "$(jq_ 'd["mode"]')" shadow
chk "shadow: one log record written" "$(wc -l < "$T/shadow.jsonl" | tr -d ' ')" 1
chk "shadow: the log holds no prompt text" "$(grep -c 'Fix the crash' "$T/shadow.jsonl")" 0
route UserPromptSubmit '{"prompt":"x"}' unknown --mode enforce
chk "enforce mode is refused (exit 2)" "$RC" 2
route UserPromptSubmit '{"prompt":"git push"}' unknown --shadow-log /nonexistent_dir_zz/x.jsonl
chk "an unwritable shadow log never changes the result (exit 0)" "$RC" 0
# 8 declarations only add
printf '{"phase":"x","class":"release","add":["11.4.8"],"remove":["11.4.113"]}' > "$T/decl.json"
route PreToolUse '{"tool_name":"Bash","tool_input":{"command":"git push"}}' unknown --declare "$T/decl.json"
chk "declaration keeps 113 and 299 (never removes)" "$(jq_ '"11.4.113" in d["must"] and "11.4.299" in d["must"]')" True
chk "declaration adds the declared class and anchor" "$(jq_ '"11.4.298" in d["must"] and "11.4.8" in d["should"]')" True
# 9 determinism of output across processes with a different cwd and env order
a=$(cd "$T" && route UserPromptSubmit '{"prompt":"Merge the branch and push"}' unknown; sha256sum < "$T/out")
b=$(cd / && route UserPromptSubmit '{"prompt":"Merge the branch and push"}' unknown; sha256sum < "$T/out")
chk "same input, byte-identical output regardless of cwd" "$a" "$b"
# 10 data check on the real tables, then on broken copies
nice -n 15 python3 -I "$R" --root "$DR" --check-data > "$T/cd.txt" 2>&1; chk "--check-data passes on the real tables" "$?" 0
mk() { rm -rf -- "${T:?}/r"; mkdir -p "$T/r/config" "$T/r/progressive"; cp -r "$DR/config/context" "$T/r/config/context"; cp -r "$REAL/progressive/rules" "$T/r/progressive/rules"; for f in cards.json index.md rules_manifest.json catalog.json; do cp "$REAL/progressive/$f" "$T/r/progressive/$f"; done; }
mk; python3 -I - "$T/r/config/context/action_classes.json" <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));d["classes"][0]["must"]=["11.4.287","11.4.113","11.4.299","11.4.297","11.4.40"];json.dump(d,open(p,"w"))
PY
nice -n 15 python3 -I "$R" --root "$T/r" --check-data >/dev/null 2>&1; chk "--check-data fails a class with 5 must ids" "$?" 1
mk; python3 -I - "$T/r/config/context/action_classes.json" <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));d["classes"][0]["must"]=["11.4.9999"];json.dump(d,open(p,"w"))
PY
nice -n 15 python3 -I "$R" --root "$T/r" --check-data >/dev/null 2>&1; chk "--check-data fails a dangling must id" "$?" 1
mk; python3 -I - "$T/r/config/context/governance_rules.json" <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));d["pins"][0]["should"].append("11.4.8888");json.dump(d,open(p,"w"))
PY
nice -n 15 python3 -I "$R" --root "$T/r" --check-data >/dev/null 2>&1; chk "--check-data fails a dangling pin id" "$?" 1
mk; python3 -I - "$T/r/config/context/action_classes.json" <<'PY'
import json,sys;p=sys.argv[1];d=json.load(open(p));d["limits"]["max_bytes"]=1000;json.dump(d,open(p,"w"))
PY
nice -n 15 python3 -I "$R" --root "$T/r" --check-data >/dev/null 2>&1; chk "--check-data fails a class over its byte limit" "$?" 1
mk; printf '{' > "$T/r/config/context/budgets.json"
nice -n 15 python3 -I "$R" --root "$T/r" --check-data >/dev/null 2>&1; chk "--check-data: unreadable table is BLIND (2)" "$?" 2
# 11 control needles for the measurements
route UserPromptSubmit '{"prompt":"git push to the upstream"}' unknown
chk "needle (positive): a known trigger selects 11.4.113" "$(jq_ '"11.4.113" in d["should"]+d["pending"]')" True
route UserPromptSubmit '{"prompt":"zzqxv wibblefrotz"}' unknown
chk "needle (negative): a fabricated word selects nothing" "$(jq_ 'len(d["should"])+len(d["pending"])')" 0
# 12 huge input is truncated and reported, and stays within the ceilings
python3 -I -c 'import json;print(json.dumps({"prompt":"lorem "*400000+"git push"}))' > "$T/huge.json"
nice -n 15 python3 -I "$R" --root "$DR" --event UserPromptSubmit --payload "$T/huge.json" --shadow-log "$T/shadow.jsonl" > "$T/out"; RC=$?
chk "huge prompt: exit 0, truncated reported" "$RC:$(jq_ 'd["truncated"]')" "0:True"
chk "output stays under the 10000-char platform ceiling" "$([ "$(wc -c < "$T/out")" -lt 10000 ] && echo y)" y
# 13 several classes at once: the table order (risk priority) names the class, not the alphabet; must and should never overlap
route PreToolUse '{"tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/x/y; git push origin main"}}' unknown
chk "two classes: first by table risk order is recursive-delete (not alphabetical push)" "$(jq_ 'd["action_class"]')" recursive-delete
chk "two classes: both listed" "$(jq_ 'sorted(d["action_classes"])')" "['push', 'recursive-delete']"
route PreToolUse '{"tool_name":"Bash","tool_input":{"command":"git push origin main"}}' 1M
chk "push with a rich prompt-less window: should never repeats a must anchor" "$(jq_ 'len(set(d["must"])&set(d["should"]))')" 0
route UserPromptSubmit '{"prompt":"please git push the branch and review the push credentials rule"}' 1M
chk "prompt naming must anchors: should disjoint from must" "$(jq_ 'len(set(d["must"])&set(d["should"]))')" 0
# 14 allow-list classifier: known-answer cases (safe and unknown shapes, reviewer shapes of PR 152, router-level silence), then two fuzz oracles
ROUTER="$R" ROUTER_ROOT="$DR" SHELL_ALLOW="${SHELL_ALLOW:-$(dirname "$R")/shell_allow.py}" nice -n 15 python3 -I "$H/shell_allow_cases.py" > "$T/cases.txt" 2>&1; rc=$?
chk "allow-list cases (shell_allow_cases.py): all pass" "$rc" 0
# 14b fuzz against real bash with a marker function: no executed risky case may be silent (zero tolerance), three fragment sets
for m in base ext ext3; do
  ROUTER="$R" ROUTER_ROOT="$DR" FUZZ_MODE="$m" FUZZ_N="${ROUTER_FUZZ_N:-600}" FUZZ_SEED=5 nice -n 15 python3 -I "$H/router_fuzz.py" > "$T/fuzz_$m.txt" 2>&1; rc=$?
  chk "fuzz against real bash (router_fuzz.py $m, quick): zero silent executed risky cases" "$rc" 0
done
# 14c second oracle: every text called safe is run by real bash with logging stubs; only listed words run, nothing is written, vectors equal
SHELL_ALLOW="${SHELL_ALLOW:-$(dirname "$R")/shell_allow.py}" FUZZ_N="${ROUTER_FUZZ_N:-600}" nice -n 15 python3 -I "$H/shell_allow_fuzz.py" > "$T/safefuzz.txt" 2>&1; rc=$?
chk "safe-text fuzz (shell_allow_fuzz.py, quick): zero violations" "$rc" 0
# 14d third oracle: the REAL programs run over the option tables in a throw-away repository; directory, network helper and clock effects compared
SHELL_ALLOW="${SHELL_ALLOW:-$(dirname "$R")/shell_allow.py}" nice -n 15 python3 -I "$H/shell_allow_realprog.py" "${ROUTER_REALPROG_N:-300}" > "$T/realprog.txt" 2>&1; rc=$?
chk "real-program check (shell_allow_realprog.py, quick): zero directory/network/clock effects" "$rc" 0

# 15 unseen measured set: reported (never gating), but the runner must work and the counts must match the data
nice -n 15 python3 -I "$H/router_unseen.py" --root "$DR" --router "$R" > "$T/unseen.txt" 2>&1; rc=$?
chk "unseen set runner works (exit 0)" "$rc" 0
chk "unseen set has 56 prompts and 63 labels" "$(grep -c -E '"labels": 63.*"prompts": 56|"prompts": 56.*"labels": 63' "$T/unseen.txt")" 1
grep '^SUMMARY' "$T/unseen.txt"
printf '\n%s passed, %s failed\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
