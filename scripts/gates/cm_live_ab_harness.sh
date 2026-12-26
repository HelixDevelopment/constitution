#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_live_ab_harness.sh — CM-LIVE-AB-HARNESS-GUARDED (context-efficiency plan, WP8 harness).
#
# Purpose : the named gate site of the WP8 live-comparison HARNESS guards. It starts no live run. It checks that
#           scripts/context/live_ab.py plans exactly 246 runs under a hard cap of at most 260, that the limits file
#           records the operator-confirmed numbers, the subscription-only alias class, no fable tier and no payg
#           variable as the credential variable, that the probe corpus and task set match their frozen hashes (the
#           engine's own plan step does that), that the engine still carries the code ceiling of 260, and that no
#           test passes the live flag. Verdicts:
#             0 PASS   1 FAIL (a guard value is wrong)   2 BLIND (an input or the engine is unreadable, python3 missing)
# Usage   : cm_live_ab_harness.sh [PROJECT_ROOT]        (default: the repository root)
# Env     : CM_LIVE_AB_ENGINE overrides the engine path (the paired test uses it).
# Output  : one finding per line, then `VERDICT<TAB><word>`.
# Side-effects: the engine's dry plan writes only inside a mktemp -d directory removed at the end.
# See also: docs/scripts/cm_live_ab_harness.md, cm_live_ab_harness_mutation_test.sh, scripts/context/live_ab.py
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${1:-$(cd "$G/../.." && pwd)}"
ENGINE="${CM_LIVE_AB_ENGINE:-$ROOT/scripts/context/live_ab.py}"
blind() { echo "CM-LIVE-AB-HARNESS-GUARDED: $1" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
command -v python3 >/dev/null 2>&1 || blind "python3 not found"
for f in "$ENGINE" "$ROOT/config/context/live_run_limits.json" "$ROOT/config/context/live_ab_tasks.json" "$ROOT/config/context/probe_corpus.json"; do
  [ -r "$f" ] || blind "not readable: $f"
done
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
env -i HOME="$T" PATH="$PATH" nice -n 15 python3 -I "$ENGINE" plan --out "$T/plan" \
  --limits "$ROOT/config/context/live_run_limits.json" --corpus "$ROOT/config/context/probe_corpus.json" \
  --tasks "$ROOT/config/context/live_ab_tasks.json" >"$T/plan.out" 2>&1; prc=$?
[ "$prc" -eq 0 ] || { echo "engine plan step exit $prc: $(tail -1 "$T/plan.out")"; printf 'VERDICT\tFAIL\n'; exit 1; }
python3 -I - "$ROOT" "$ENGINE" "$T/plan/plan.json" <<'PY'
import json, os, re, sys
root, engine, planp = sys.argv[1:4]
bad = []
try:
    L = json.load(open(os.path.join(root, "config/context/live_run_limits.json")))
    P = json.load(open(planp))
    src = open(engine).read()
except (OSError, ValueError):
    print("unreadable input"); sys.exit(3)
if P.get("total") != 246: bad.append("plan total is %r, not 246" % P.get("total"))
if L.get("planned_runs") != 246: bad.append("limits planned_runs is %r" % L.get("planned_runs"))
hc = L.get("hard_cap")
if not isinstance(hc, int) or isinstance(hc, bool) or hc > 260 or hc < 246: bad.append("hard_cap %r outside 246..260" % (hc,))
if not re.search(r"^HARD_CAP_MAX = 260\b", src, re.M): bad.append("engine lost its code ceiling of 260")
if L.get("alias_class") != "subscription": bad.append("alias_class is not subscription")
conf = L.get("confirmation") or {}
if not conf.get("by") or not conf.get("ref"): bad.append("no recorded operator confirmation")
var = str(L.get("subscription_token_var", ""))
if not re.match(r"^[A-Z][A-Z0-9_]*$", var) or var in L.get("payg_key_vars", []) or "API_KEY" in var: bad.append("credential variable is not a subscription variable name")
for t in L.get("tiers_cheapest_first", []):
    if re.search("fable", json.dumps(t), re.I): bad.append("a fable tier is listed")
if not L.get("tiers_cheapest_first"): bad.append("no tier listed")
if len(L.get("payg_key_vars", [])) < 3: bad.append("payg variable list is too short to be a guard")
for sub in ("tests/context", "tests/context/fixtures"):
    tdir = os.path.join(root, sub)
    for f in sorted(os.listdir(tdir)) if os.path.isdir(tdir) else []:
        if f.startswith(("test_live_ab", "live_ab_cases")) and os.path.isfile(os.path.join(tdir, f)):
            if re.search(r"""['"]--live['"]""", open(os.path.join(tdir, f)).read()): bad.append("%s passes the live flag" % f)
for b in bad: print("FAIL " + b)
sys.exit(1 if bad else 0)
PY
rc=$?
case "$rc" in
  0) printf 'VERDICT\tPASS\n'; exit 0 ;;
  1) printf 'VERDICT\tFAIL\n'; exit 1 ;;
  *) printf 'VERDICT\tBLIND\n'; exit 2 ;;
esac
