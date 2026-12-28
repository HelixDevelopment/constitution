#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_live_ab_harness.sh — CM-LIVE-AB-HARNESS-GUARDED (context-efficiency plan, WP8 harness).
#
# Purpose : the named gate site of the WP8 live-comparison HARNESS guards. It starts no live run. It checks that
#           scripts/context/live_ab.py plans exactly 246 runs under a hard cap of at most 260, that the limits file
#           records the operator-confirmed numbers, the subscription-only alias class, no fable tier and no payg
#           variable as the credential variable, no haiku tier, a cost_rank table with sonnet cheaper than opus, the code
#           floor of the pay-as-you-go guard, no abbreviated flags, that the probe corpus and task set match their frozen hashes (the
#           engine's own plan step does that), that the engine still carries the code ceiling of 260, and that no
#           file under tests/ passes the live flag (any shell form, quoted or not, any abbreviation, comment lines skipped), that
#           per_run_timeout_s is a positive finite number of at most 3600 seconds and the engine keeps that ceiling.
#           Seen: the flag as a plain word, with split or doubled quotes, with backslashes, joined by a plus (with or without
#           spaces), by adjacent literals (also over lines), by a backslash-newline (the continuation is tried joined and as a space). Refused conservatively (a file that names live_ab is refused
#           when it contains one): a dash-dash literal that stops at `--`, `--l`, `--li` or `--liv`, a join over a list holding
#           a bare `-` or `--` literal, and `--` followed by a format or variable placeholder.
#           Stated limits (NOT seen): a flag assembled by a call (chr, bytes, base64, a computed list, printf with a variable
#           that holds the whole word), by an environment variable, or in a file outside tests/; a test that passes another
#           tool's own --live flag gets a false refusal (rename the argument); the sonnet tier and the 1..10 consecutive-run
#           bounds are checked. Verdicts:
#             0 PASS   1 FAIL (a guard value is wrong)   2 BLIND (an input or the engine is unreadable, python3 missing)
# Usage   : cm_live_ab_harness.sh [PROJECT_ROOT]        (default: the repository root)
# Env     : CM_LIVE_AB_ENGINE overrides the engine path ONLY under HELIX_TEST_MODE=1 and only for a path under the temp root (cm_gate_env_set
#           seam row in scripts/lib/gate_env_override.sh); otherwise it is ignored with a note and the tree's own engine is checked.
# Output  : one finding per line, then `VERDICT<TAB><word>`.
# Side-effects: the engine's dry plan writes only inside a mktemp -d directory removed at the end.
# See also: docs/scripts/cm_live_ab_harness.md, cm_live_ab_harness_mutation_test.sh, scripts/context/live_ab.py
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${1:-$(cd "$G/../.." && pwd)}"
_ge_lib="$G/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set ENGINE CM_LIVE_AB_ENGINE "$ROOT/scripts/context/live_ab.py" path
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
if not re.match(r"^[A-Z][A-Z0-9_]*$", var) or var in (L.get("payg_key_vars") or []) or "API_KEY" in var: bad.append("credential variable is not a subscription variable name")
if var in ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN"): bad.append("credential variable is a pay-as-you-go variable")
tiers = L.get("tiers_cheapest_first", [])
if not tiers: bad.append("no tier listed")
for t in tiers:
    if re.search("fable|haiku", json.dumps(t), re.I): bad.append("a fable or haiku tier is listed")
ranks = [t.get("cost_rank") for t in tiers]
if any(not isinstance(r, int) or isinstance(r, bool) for r in ranks) or len(set(ranks)) != len(ranks): bad.append("tiers lack unique integer cost_rank values")
else:
    byname = {}
    for t in tiers:
        m = re.search(r"claude-(sonnet|opus)-", str(t.get("model", "")))
        if not m: bad.append("tier %r is not a pinned sonnet or opus model id" % t.get("name"))
        else: byname[m.group(1)] = t["cost_rank"]
    if "sonnet" in byname and "opus" in byname and byname["sonnet"] >= byname["opus"]: bad.append("sonnet is not ranked cheaper than opus")
pv = L.get("payg_key_vars") or []
if not any(re.search(r"claude-sonnet-", str(t.get("model", ""))) for t in tiers): bad.append("no claude-sonnet tier (the cheapest tier is missing)")
pt = L.get("per_run_timeout_s")
if not isinstance(pt, (int, float)) or isinstance(pt, bool) or not (0 < pt <= 3600): bad.append("per_run_timeout_s %r is not a positive number of at most 3600" % (pt,))
if not re.search(r"^MAX_TIMEOUT_S = 3600\b", src, re.M): bad.append("engine lost its per-run timeout ceiling of 3600")
for k in ("max_consecutive_invalid", "max_consecutive_failed"):
    v = L.get(k)
    if not isinstance(v, int) or isinstance(v, bool) or v < 1 or v > 10: bad.append("%s %r outside 1..10" % (k, v))
for need in ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN"):
    if need not in pv: bad.append("payg variable list lacks %s" % need)
for x in L.get("subscription_token_prefixes", []) or []:
    if not isinstance(x, str) or not x or "sk-ant-api".startswith(x) or x.startswith("sk-ant-api"): bad.append("subscription token prefix %r is empty or API-key shaped" % (x,))
if not L.get("subscription_token_prefixes"): bad.append("no subscription token prefix declared")
if not re.search(r"^PAYG_FLOOR_VARS = \(.*ANTHROPIC_API_KEY.*\)", src, re.M) or not re.search(r'^PAYG_FLOOR_PREFIX = "sk-ant-api"', src, re.M): bad.append("engine lost its code floor of the pay-as-you-go guard")
if not re.search(r"FORBIDDEN_MODEL_RE = re\.compile\(r\"[^\"]*haiku", src): bad.append("engine no longer refuses haiku tiers")
if len(re.findall(r"allow_abbrev=False", src)) < 3: bad.append("engine accepts abbreviated flags")
FLAG = re.compile(r"(?<![\w-])--liv(e)?(?![\w-])")
NORM = re.compile(r"[\x27\"\\+]")  # quotes, backslashes, plus signs removed: --li''ve and "--"+"live" are seen
JOIN = re.compile(r"[\x27\"]\s*\+?\s*[\x27\"]")  # adjacent literals, with or without a plus and spaces, also over lines
CONT = re.compile(r"\\\n[ \t]*")  # backslash-newline continuation
FRAG = [re.compile(r"[\x27\"`]-{2}(?:l|li|liv)?[\x27\"`]"),                      # a literal that stops inside the flag
        re.compile(r"-{2}(?:\{|%s|%\(|\$\{?\w|\$\()"),                           # a dash-dash followed by a placeholder
        re.compile(r"\.join\(\s*[\[\(][^\]\)]*[\x27\"]-{1,2}(?:l|li|liv|live)?[\x27\"]"), re.compile(r"[\x27\"]-{1,2}[\x27\"]\s*\.join")]
tests_root = os.path.join(root, "tests")
for dp, dn, fn in os.walk(tests_root):
    for f in sorted(fn):
        fp = os.path.join(dp, f)
        try:
            if os.path.getsize(fp) > 2000000: continue
            txt = open(fp, encoding="utf-8", errors="replace").read()
        except OSError:
            bad.append("unreadable test file %s" % os.path.relpath(fp, root)); continue
        rel = os.path.relpath(fp, root)
        body = "\n".join("" if l.lstrip().startswith("#") else l for l in txt.splitlines())
        t1 = CONT.sub("", body)
        variants = (t1, CONT.sub(" ", body))  # continuation joined, continuation as a space (the next line stays a separate word)
        if any(FLAG.search(JOIN.sub("", v)) or FLAG.search(NORM.sub("", v)) for v in variants): bad.append("%s passes the live flag in an assembled form" % rel); continue
        if "live_ab" in t1 and any(rx.search(t1) for rx in FRAG): bad.append("%s assembles an argument from a dash-dash fragment (refused conservatively)" % rel)
for b in bad: print("FAIL " + b)
sys.exit(1 if bad else 0)
PY
rc=$?
case "$rc" in
  0) printf 'VERDICT\tPASS\n'; exit 0 ;;
  1) printf 'VERDICT\tFAIL\n'; exit 1 ;;
  *) printf 'VERDICT\tBLIND\n'; exit 2 ;;
esac
