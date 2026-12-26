#!/usr/bin/env bash
# test_live_ab_mutation.sh - paired mutations for scripts/context/live_ab.py.
# Purpose  : prove test_live_ab.sh can FAIL: each mutant of the harness must make it fail.
# Usage    : bash tests/context/test_live_ab_mutation.sh
# Inputs   : the real tool; the real test (run against a mutated copy via LIVE_AB).
# Outputs  : one KILLED/SURVIVED line per mutant; exit 0 only if the clean copy passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_live_ab_mutation.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
TOOL="$ROOT/scripts/context/live_ab.py"
export TMPDIR="${TMPDIR:-/mnt/DATA7TB/claude-tmp}"
T="$(mktemp -d)"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
survived=0; killed=0
ln -s "$ROOT/config" "$T/config"
mkdir -p "$T/scripts/context"
cp "$ROOT/scripts/context/session_usage.py" "$T/scripts/context/session_usage.py"

apply() { # name old new -> $T/<name>/scripts/context/live_ab.py ; fails when old is not found exactly once
  mkdir -p "$T/$1/scripts/context"; ln -sfn "$ROOT/config" "$T/$1/config"
  cp "$ROOT/scripts/context/session_usage.py" "$T/$1/scripts/context/session_usage.py"
  python3 -I - "$TOOL" "$T/$1/scripts/context/live_ab.py" "$2" "$3" <<'PY'
import sys
src=open(sys.argv[1]).read(); old,new=sys.argv[3],sys.argv[4]
if src.count(old)!=1:
    sys.stderr.write("mutation anchor found %d times\n"%src.count(old)); sys.exit(3)
open(sys.argv[2],"w").write(src.replace(old,new))
PY
}
cp "$TOOL" "$T/scripts/context/live_ab.py"
if LIVE_AB="$T/scripts/context/live_ab.py" nice -n 15 bash "$HERE/test_live_ab.sh" >"$T/clean.out" 2>&1; then
  echo "CONTROL clean copy passes"
else
  echo "CONTROL FAILED: clean copy does not pass"; tail -3 "$T/clean.out"; exit 1
fi
mut() {
  local name="$1"
  if ! apply "$@"; then echo "BROKEN $name (mutation anchor missing)"; survived=$((survived+1)); return; fi
  if LIVE_AB="$T/$name/scripts/context/live_ab.py" nice -n 15 bash "$HERE/test_live_ab.sh" >"$T/$name.out" 2>&1; then
    echo "SURVIVED $name"; survived=$((survived+1))
  else
    echo "KILLED   $name"; killed=$((killed+1))
  fi
}
mut cap-off-by-one '    if total > cap:' '    if total >= cap:'
mut cap-ceiling-removed '    if cap > HARD_CAP_MAX:' '    if False:'
mut cap-accepts-bool-or-zero 'if not isinstance(cap, int) or isinstance(cap, bool) or cap <= 0:' 'if False:'
mut payg-key-accepted '    if set_payg:' '    if False:'
mut payg-var-list-ignored 'set_payg = [v for v in limits.get("payg_key_vars", []) if env.get(v)]' 'set_payg = []'
mut fable-tier-accepted 'FORBIDDEN_MODEL_RE = re.compile(r"fable", re.I)' 'FORBIDDEN_MODEL_RE = re.compile(r"zzzzzz", re.I)'
mut tier-most-expensive-first 'for t in limits.get("tiers_cheapest_first", []):
        w = t.get("window_tokens")' 'for t in reversed(limits.get("tiers_cheapest_first", [])):
        w = t.get("window_tokens")'
mut unconfirmed-window-accepted 'if isinstance(w, int) and not isinstance(w, bool) and isinstance(need, int) and w >= need:' 'if True:'
mut proxy-as-truth 'rec.update({"status": "invalid", "why": "no usable provider usage: %s" % e})   # never zero, never proxy' 'rec.update({"status": "done", "usage": {"turns": 1, "input": rec["proxy"]["est_tokens"], "cache_creation": 0, "cache_read": 0, "output": 0, "first_turn": {"input": rec["proxy"]["est_tokens"], "cache_creation": 0, "cache_read": 0}}, "model": ctx["model"]})'
mut subscription-prefix-unchecked 'if not pref or not tok.startswith(pref):' 'if False:'
mut missing-token-not-skip '    if not tok:
        raise Skip' '    if False:
        raise Skip'
mut planned-mismatch-ignored 'if limits.get("planned_runs") != planned_total:' 'if False:'
mut non-subscription-alias-ok 'if limits.get("alias_class") != "subscription":' 'if False:'
mut confirmation-not-required 'if not conf.get("by") or not conf.get("ref"):' 'if False:'
mut fixture-counted-as-live 'getattr(runner, "evidence_class", EVIDENCE_FIXTURE)' 'EVIDENCE_LIVE'
mut report-counts-fixtures '        if r.get("evidence_class") != EVIDENCE_LIVE:' '        if False:'
mut report-mixes-models '    elif len(models) != 1 or len(clis) != 1:' '    elif False:'
mut failed-run-retried 'TERMINAL = ("done", "failed", "invalid")' 'TERMINAL = ("done",)'
mut ledger-cap-ignored 'if ledger.executed_live() + ran >= min(limits["hard_cap"], HARD_CAP_MAX):' 'if False:'
mut rate-limit-continues 'if rec["status"] == "rate_limited" and limits.get("stop_on_rate_limit"):' 'if False:'
mut per-invocation-bound-ignored 'if ran >= limits["max_runs_per_invocation"] or time.time() - t0 > limits["max_total_wall_s"]:' 'if False:'
mut child-env-leaks-environment 'return {"HOME": fake_home,' 'return {**env, "HOME": fake_home,'
mut live-by-default 'action="store_true", help="execute for real' 'action="store_false", help="execute for real'
mut sensitivity-runs-dropped '        if p["kind"] == "l0-rule":' '        if False:'
mut judge-ignores-patterns '            if re.search(rx, c["text"]):' '            if False:'
mut corpus-freeze-ignored 'if su.corpus_hash(corpus) != frozen:' 'if False:'
mut tasks-freeze-ignored 'if tasks_hash(tasks) != th:' 'if False:'
mut same-arm-root-allowed 'if os.path.realpath(arm_roots["full"]) == os.path.realpath(arm_roots["thin"]):' 'if False:'
mut static-label-dropped '"STATIC PROOF, not a live measurement: file size of the carrier "' '"file size of the carrier "'
mut model-mismatch-accepted 'if FORBIDDEN_MODEL_RE.search(u["model"]) or u["model"] != ctx["model"]:' 'if False:'
mut timeout-counted-done '        rec.update({"status": "failed", "why": "per-run timeout"})' '        rec.update({"status": "done", "why": "per-run timeout"})'
mut report-counts-failed-runs '        if r.get("status") != "done" or "usage" not in r:' '        if "usage" not in r:'
echo "SUMMARY killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
