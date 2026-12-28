#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_live_ab_harness_mutation_test.sh — §1.1 paired mutation test for cm_live_ab_harness.sh.
# Purpose : prove the gate PASSes the real tree and FAILs / goes BLIND on each broken guard value, and that each
#           branch can FAIL (wrapper mutants). Scratch roots are private copies; nothing live is started.
# Usage   : bash scripts/gates/cm_live_ab_harness_mutation_test.sh
# Output  : one ok/FAIL line per case, one KILLED/SURVIVED line per mutant; exit 0 only when all pass.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL="$(cd "$G/../.." && pwd)"
GATE="$G/cm_live_ab_harness.sh"
export TMPDIR="${TMPDIR:-/mnt/DATA7TB/claude-tmp}"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
want() { local n="$1" w="$2" g="$3" r="$4"; shift 4
  env "$@" bash "$g" "$r" >"$T/o" 2>&1; local rc=$?
  if [ "$rc" = "$w" ]; then pass=$((pass+1)); printf 'ok   %-46s rc=%s | %s\n' "$n" "$rc" "$(tail -1 "$T/o")"; else fail=$((fail+1)); printf 'FAIL %-46s rc=%s want=%s | %s\n' "$n" "$rc" "$w" "$(tail -2 "$T/o" | tr '\n' ' ')"; fi; }
mkroot() { local d="$T/$1"; mkdir -p "$d/scripts/context" "$d/tests/context"
  cp -r "$REAL/config" "$d/config" 2>/dev/null || { mkdir -p "$d/config"; cp -r "$REAL/config/context" "$d/config/context"; }
  cp "$REAL/scripts/context/live_ab.py" "$REAL/scripts/context/session_usage.py" "$d/scripts/context/"
  mkdir -p "$d/tests/context/fixtures"; cp "$REAL/tests/context/test_live_ab.sh" "$d/tests/context/"; cp "$REAL/tests/context/fixtures/live_ab_cases.py" "$d/tests/context/fixtures/"; }
edit() { python3 -I - "$@" <<'PY'
import sys, json
p, key, val = sys.argv[1:4]
d = json.load(open(p))
d[key] = json.loads(val)
json.dump(d, open(p, "w"), indent=1)
PY
}
for r in good cap261 plan245 fable payg credvar noceil livetest nolimits noengine cap261s fables garbage haiku opusfirst apiprefix paygshort nofloor noabbrev norank apiprefixs unquoted otherfile abbrev commentok evidenceok splitq concat onlyopus inv9999 nomaxfail spaced adjacent joinlist fstring contline fragment tmonull tmohuge fragok notmoceil contindent; do mkroot "$r"; done
L() { echo "$T/$1/config/context/live_run_limits.json"; }
edit "$(L cap261)" hard_cap 261
edit "$(L plan245)" planned_runs 245
edit "$(L fable)" tiers_cheapest_first '[{"name":"fable","model":"claude-fable-5-2","window_tokens":1000000}]'
edit "$(L payg)" alias_class '"payg"'
edit "$(L credvar)" subscription_token_var '"ANTHROPIC_API_KEY"'
sed -i 's/^HARD_CAP_MAX = 260/HARD_CAP_MAX = 999/' "$T/noceil/scripts/context/live_ab.py"
sed -i 's/^MAX_TIMEOUT_S = 3600/MAX_TIMEOUT_S = 99999/' "$T/notmoceil/scripts/context/live_ab.py"
printf 'x --live y\n' > /dev/null; printf 'run --out "$O" "--live"\n' >> "$T/livetest/tests/context/test_live_ab.sh"
edit "$(L haiku)" tiers_cheapest_first '[{"name":"haiku","model":"claude-haiku-5-5","cost_rank":1,"window_tokens":1000000}]'
edit "$(L opusfirst)" tiers_cheapest_first '[{"name":"opus","model":"claude-opus-5-6","cost_rank":1,"window_tokens":1000000},{"name":"sonnet","model":"claude-sonnet-5-6","cost_rank":2,"window_tokens":1000000}]'
edit "$(L apiprefix)" subscription_token_prefixes '["sk-ant-"]'
edit "$(L norank)" tiers_cheapest_first '[{"name":"sonnet","model":"claude-sonnet-5-6","cost_rank":"x","window_tokens":1000000}]'
edit "$(L apiprefixs)" subscription_token_prefixes '["sk-ant-api"]'
edit "$(L paygshort)" payg_key_vars '["A","B","C"]'
sed -i 's/^PAYG_FLOOR_VARS = .*/PAYG_FLOOR_VARS = ()/' "$T/nofloor/scripts/context/live_ab.py"
sed -i 's/, allow_abbrev=False//; s/(name, allow_abbrev=False)/(name)/' "$T/noabbrev/scripts/context/live_ab.py"
printf 'python3 live_ab.py run --out x --live --arm-root a\n' >> "$T/unquoted/tests/context/test_live_ab.sh"
printf 'python3 live_ab.py run "--live"\n' > "$T/otherfile/tests/context/test_other.sh"
printf 'python3 live_ab.py run --liv\n' > "$T/abbrev/tests/context/test_other.sh"
printf '# the flag is never passed: --live\nrun --live-evidence x\n' > "$T/commentok/tests/context/test_other.sh"
printf "python3 live_ab.py run --li''ve\\n" > "$T/splitq/tests/context/test_other.sh"
printf 'python3 live_ab.py run "--"+"live"\n' > "$T/concat/tests/context/test_other.sh"
edit "$(L onlyopus)" tiers_cheapest_first '[{"name":"opus","model":"claude-opus-5-6","cost_rank":1,"window_tokens":1000000}]'
edit "$(L inv9999)" max_consecutive_invalid 9999
edit "$(L nomaxfail)" max_consecutive_failed 0
printf 'run --live-evidence x\n' > "$T/evidenceok/tests/context/test_other.sh"
# assembled forms of the live flag (round 4): spaces around a plus, adjacent literals, a join, a format string, a backslash-newline, a fragment
printf 'python3 harness.py run "--" + "live"\n' > "$T/spaced/tests/context/test_other.sh"
printf 'args = ["harness.py", "run", "--" "live"]\n' > "$T/adjacent/tests/context/test_other.sh"
printf 'args = " ".join(["live_ab.py", "--", "live"])\n' > "$T/joinlist/tests/context/test_other.sh"
printf 'args = ["live_ab.py", f"--{flag}"]\n' > "$T/fstring/tests/context/test_other.sh"
printf 'python3 live_ab.py run --li\\\nve\n' > "$T/contline/tests/context/test_other.sh"
printf 'python3 live_ab.py run\\\n    --live --out x\n' > "$T/contindent/tests/context/test_other.sh"
printf 'args = ["live_ab.py", "--liv" + tail]\n' > "$T/fragment/tests/context/test_other.sh"
printf 'args = ["other_tool.py", "--" + name]\nsubprocess.run(["git", "--", "x"])\n' > "$T/fragok/tests/context/test_other.sh"
edit "$(L tmonull)" per_run_timeout_s null
edit "$(L tmohuge)" per_run_timeout_s 1000000000
# a stub engine (gate-logic fixture) that always "plans" 246 runs, so the gate's OWN checks are what decide
cat > "$T/stub_engine.py" <<'STUB'
# HARD_CAP_MAX = 260 is carried here so the gate's ceiling check sees it
import sys, os, json
HARD_CAP_MAX = 260
MAX_TIMEOUT_S = 3600
PAYG_FLOOR_VARS = ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN")
PAYG_FLOOR_PREFIX = "sk-ant-api"
import re
FORBIDDEN_MODEL_RE = re.compile(r"fable|haiku", re.I)
FLAGS = ["allow_abbrev=False", "allow_abbrev=False", "allow_abbrev=False"]
out = sys.argv[sys.argv.index("--out") + 1]
os.makedirs(out, exist_ok=True)
open(os.path.join(out, "plan.json"), "w").write('{"total": 246}')
STUB
sed 's/{"total": 246}/not json/' "$T/stub_engine.py" > "$T/stub_engine_bad.py"
edit "$(L cap261s)" hard_cap 261
edit "$(L fables)" tiers_cheapest_first '[{"name":"fable","model":"claude-sonnet-5-6","cost_rank":1,"window_tokens":1000000}]'
rm "$T/nolimits/config/context/live_run_limits.json"; rm "$T/noengine/scripts/context/live_ab.py"
want "untouched tree -> PASS" 0 "$GATE" "$T/good" X=1
want "hard_cap 261 -> FAIL" 1 "$GATE" "$T/cap261" X=1
want "planned_runs 245 -> FAIL" 1 "$GATE" "$T/plan245" X=1
want "fable tier listed -> FAIL" 1 "$GATE" "$T/fable" X=1
want "alias class payg -> FAIL" 1 "$GATE" "$T/payg" X=1
want "api-key credential variable -> FAIL" 1 "$GATE" "$T/credvar" X=1
want "engine code ceiling removed -> FAIL" 1 "$GATE" "$T/noceil" X=1
want "a test passes the live flag -> FAIL" 1 "$GATE" "$T/livetest" X=1
want "haiku tier listed -> FAIL" 1 "$GATE" "$T/haiku" X=1
want "opus ranked before sonnet -> FAIL" 1 "$GATE" "$T/opusfirst" X=1
want "api-key shaped token prefix -> FAIL" 1 "$GATE" "$T/apiprefix" X=1
want "payg list without the anthropic variables -> FAIL" 1 "$GATE" "$T/paygshort" X=1
want "engine code floor removed -> FAIL" 1 "$GATE" "$T/nofloor" X=1
want "engine accepts abbreviations -> FAIL" 1 "$GATE" "$T/noabbrev" X=1
want "unquoted live flag in test_live_ab.sh -> FAIL" 1 "$GATE" "$T/unquoted" X=1
want "quoted live flag in another test file -> FAIL" 1 "$GATE" "$T/otherfile" X=1
want "abbreviated live flag -> FAIL" 1 "$GATE" "$T/abbrev" X=1
want "comment mention + --live-evidence elsewhere -> PASS" 0 "$GATE" "$T/commentok" X=1
want "--live-evidence in another test -> PASS" 0 "$GATE" "$T/evidenceok" X=1
want "gate-level: hard_cap 261 (stub engine) -> FAIL" 1 "$GATE" "$T/cap261s" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "gate-level: fable tier (stub engine) -> FAIL" 1 "$GATE" "$T/fables" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "gate-level: tiers without cost_rank (stub engine) -> FAIL" 1 "$GATE" "$T/norank" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "gate-level: API-shaped prefix (stub engine) -> FAIL" 1 "$GATE" "$T/apiprefixs" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "split-quote live flag -> FAIL" 1 "$GATE" "$T/splitq" X=1
want "concatenated live flag -> FAIL" 1 "$GATE" "$T/concat" X=1
want "spaced plus live flag -> FAIL" 1 "$GATE" "$T/spaced" X=1
want "adjacent literals live flag -> FAIL" 1 "$GATE" "$T/adjacent" X=1
want "joined list live flag -> FAIL" 1 "$GATE" "$T/joinlist" X=1
want "format-string live flag -> FAIL" 1 "$GATE" "$T/fstring" X=1
want "backslash-newline live flag -> FAIL" 1 "$GATE" "$T/contline" X=1
want "backslash-newline indented live flag (no space before the backslash) -> FAIL" 1 "$GATE" "$T/contindent" X=1
want "dash-dash fragment in a harness test -> FAIL" 1 "$GATE" "$T/fragment" X=1
want "dash-dash literal in a file that does not name the harness -> PASS" 0 "$GATE" "$T/fragok" X=1
want "engine timeout ceiling removed -> FAIL" 1 "$GATE" "$T/notmoceil" X=1
want "per-run timeout null -> FAIL" 1 "$GATE" "$T/tmonull" X=1
want "per-run timeout 1000000000 -> FAIL" 1 "$GATE" "$T/tmohuge" X=1
want "gate-level: per-run timeout 1000000000 (stub engine) -> FAIL" 1 "$GATE" "$T/tmohuge" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "limits without the sonnet tier -> FAIL" 1 "$GATE" "$T/onlyopus" X=1
want "consecutive-invalid bound 9999 -> FAIL" 1 "$GATE" "$T/inv9999" X=1
want "consecutive-failed bound 0 -> FAIL" 1 "$GATE" "$T/nomaxfail" X=1
want "gate-level: consecutive bound 9999 (stub engine) -> FAIL" 1 "$GATE" "$T/inv9999" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "gate-level: no sonnet tier (stub engine) -> FAIL" 1 "$GATE" "$T/onlyopus" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py"
want "unreadable plan record -> BLIND" 2 "$GATE" "$T/good" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine_bad.py"
want "ambient engine override, no test mode, broken tree -> still FAIL" 1 "$GATE" "$T/noceil" CM_LIVE_AB_ENGINE="$T/good/scripts/context/live_ab.py"
want "ambient engine override, test mode on, path outside the temp root, broken tree -> still FAIL" 1 "$GATE" "$T/noceil" TMPDIR="$T" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$REAL/scripts/context/live_ab.py"
want "ambient engine override, test mode on, broken tree, plan of a good engine under the temp root -> honoured (the declared seam)" 0 "$GATE" "$T/noceil" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/good/scripts/context/live_ab.py"
want "limits file missing -> BLIND" 2 "$GATE" "$T/nolimits" X=1
want "engine missing -> BLIND" 2 "$GATE" "$T/noengine" X=1
# The gate recognises itself (and so the engine-override seam) only by a path matching */scripts/gates/*, so every copy lives at
# $T/m/<name>/scripts/gates/ with the shared library at $T/m/<name>/scripts/lib. TMPDIR="$T" on the test-mode checks keeps the
# temp-root rule satisfied when the checkout itself is under TMPDIR.
# check_copy GATE_COPY: sets bad=1 when ANY expectation of the real gate is not met by that copy.
check_copy() { local g="$1" rc; bad=0
  bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1
  bash "$g" "$T/cap261" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/noceil" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/livetest" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/fable" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  bash "$g" "$T/noengine" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  for r in haiku opusfirst apiprefix paygshort nofloor noabbrev norank apiprefixs unquoted otherfile abbrev splitq concat onlyopus inv9999 nomaxfail spaced adjacent joinlist fstring contline contindent fragment tmonull tmohuge notmoceil; do bash "$g" "$T/$r" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1; done
  for r in commentok evidenceok fragok; do bash "$g" "$T/$r" >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] || bad=1; done
  HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/cap261s" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/fables" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/norank" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/apiprefixs" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/inv9999" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/onlyopus" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine.py" bash "$g" "$T/tmohuge" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$T/stub_engine_bad.py" bash "$g" "$T/good" >/dev/null 2>&1; rc=$?; [ "$rc" = 2 ] || bad=1
  CM_LIVE_AB_ENGINE="$T/good/scripts/context/live_ab.py" bash "$g" "$T/noceil" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
  TMPDIR="$T" HELIX_TEST_MODE=1 CM_LIVE_AB_ENGINE="$REAL/scripts/context/live_ab.py" bash "$g" "$T/noceil" >/dev/null 2>&1; rc=$?; [ "$rc" = 1 ] || bad=1
}
# mutant NAME OLD NEW: MEXPECT=survive marks a no-op control that must NOT be killed.
mutant() { local n="$1" d="$T/m/$1/scripts"; mkdir -p "$d/gates"; cp -r "$REAL/scripts/lib" "$d/lib"; cp "$GATE" "$d/gates/cm_live_ab_harness.sh"
  python3 -I - "$d/gates/cm_live_ab_harness.sh" "$2" "$3" <<'PY' || { echo "BROKEN   $n"; fail=$((fail+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(3)
open(p,"w").write(s.replace(o,n))
PY
  local bad=0; check_copy "$d/gates/cm_live_ab_harness.sh"
  if [ "${MEXPECT:-kill}" = survive ]; then
    if [ "$bad" = 0 ]; then echo "SURVIVED(expected, control) $n"; else echo "KILLED   $n  <- control must survive"; fail=$((fail+1)); fi
  elif [ "$bad" = 1 ]; then echo "KILLED   $n"; else echo "SURVIVED $n"; fail=$((fail+1)); fi; }
# permanent controls: an unmutated copy and a whitespace-only mutant must satisfy every expectation (they must survive)
MEXPECT=survive mutant control-unmutated-copy "set -uo pipefail" "set -uo pipefail"
MEXPECT=survive mutant control-noop-extra-space "1) printf 'VERDICT\\tFAIL\\n'; exit 1 ;;" "1) printf 'VERDICT\\tFAIL\\n';  exit 1 ;;"
mutant fail-mapped-to-pass "1) printf 'VERDICT\\tFAIL\\n'; exit 1 ;;" "1) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant blind-mapped-to-pass "*) printf 'VERDICT\\tBLIND\\n'; exit 2 ;;" "*) printf 'VERDICT\\tPASS\\n'; exit 0 ;;"
mutant ceiling-check-dropped 'if not re.search(r"^HARD_CAP_MAX = 260\b", src, re.M): bad.append' 'if False: bad.append'
mutant cap-range-widened 'hc > 260 or hc < 246' 'hc > 9999 or hc < 0'
mutant fable-check-dropped 'if re.search("fable|haiku", json.dumps(t), re.I): bad.append' 'if False: bad.append'
mutant live-flag-check-dropped 'if any(FLAG.search(JOIN.sub("", v)) or FLAG.search(NORM.sub("", v)) for v in variants): bad.append' 'if False: bad.append'
mutant live-flag-spaced-variant-dropped 'variants = (t1, CONT.sub(" ", body))' 'variants = (t1,)'
mutant live-flag-joined-variant-dropped 'variants = (t1, CONT.sub(" ", body))' 'variants = (CONT.sub(" ", body),)'
mutant live-flag-normalisation-dropped 'or FLAG.search(NORM.sub("", v)) for v in variants' ' for v in variants'
mutant sonnet-tier-required-dropped 'if not any(re.search(r"claude-sonnet-", str(t.get("model", ""))) for t in tiers): bad.append' 'if False: bad.append'
mutant consecutive-bounds-check-dropped 'if not isinstance(v, int) or isinstance(v, bool) or v < 1 or v > 10: bad.append' 'if False: bad.append'
mutant live-flag-comment-skip-dropped 'body = "\n".join("" if l.lstrip().startswith("#") else l for l in txt.splitlines())' 'body = txt'
mutant live-flag-only-quoted 'FLAG = re.compile(r"(?<![\w-])--liv(e)?(?![\w-])")' 'FLAG = re.compile(r"[\x27\"]--live[\x27\"]")'
mutant live-flag-evidence-flagged 'FLAG = re.compile(r"(?<![\w-])--liv(e)?(?![\w-])")' 'FLAG = re.compile(r"--liv")'
mutant tests-walk-not-recursive 'for dp, dn, fn in os.walk(tests_root):' 'for dp, dn, fn in [next(os.walk(tests_root))]:'
mutant rank-check-dropped 'if any(not isinstance(r, int) or isinstance(r, bool) for r in ranks) or len(set(ranks)) != len(ranks): bad.append' 'if False: bad.append'
mutant sonnet-opus-order-dropped 'byname["sonnet"] >= byname["opus"]: bad.append' 'False: bad.append'
mutant payg-list-check-dropped '    if need not in pv: bad.append' '    if False: bad.append'
mutant prefix-shape-check-dropped '"sk-ant-api".startswith(x) or x.startswith("sk-ant-api"): bad.append' 'False: bad.append'
mutant floor-check-dropped 'if not re.search(r"^PAYG_FLOOR_VARS' 'if False and not re.search(r"^PAYG_FLOOR_VARS'
mutant abbrev-check-dropped 'if len(re.findall(r"allow_abbrev=False", src)) < 3: bad.append' 'if False: bad.append'
mutant engine-check-dropped '[ -r "$f" ] || blind' 'false || blind'
mutant live-flag-join-stage-dropped 'FLAG.search(JOIN.sub("", v)) or ' ''
mutant live-flag-continuation-stage-dropped '        t1 = CONT.sub("", body)' '        t1 = body'
mutant live-flag-fragment-check-dropped '        if "live_ab" in t1 and any(rx.search(t1) for rx in FRAG): bad.append' '        if False: bad.append'
mutant live-flag-fragment-check-everywhere '        if "live_ab" in t1 and any(rx.search(t1) for rx in FRAG): bad.append' '        if any(rx.search(t1) for rx in FRAG): bad.append'
mutant timeout-bound-dropped 'if not isinstance(pt, (int, float)) or isinstance(pt, bool) or not (0 < pt <= 3600): bad.append' 'if False: bad.append'
mutant timeout-ceiling-check-dropped 'if not re.search(r"^MAX_TIMEOUT_S = 3600\b", src, re.M): bad.append' 'if False: bad.append'
mutant plan-step-ignored '[ "$prc" -eq 0 ] ||' 'true ||'
mutant engine-override-read-raw 'cm_gate_env_set ENGINE CM_LIVE_AB_ENGINE "$ROOT/scripts/context/live_ab.py" path' 'ENGINE="${CM_LIVE_AB_ENGINE:-$ROOT/scripts/context/live_ab.py}"'
printf '\n%s passed/killed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
