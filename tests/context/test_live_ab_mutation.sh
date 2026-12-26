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
  if [ -n "${MUT_ONLY:-}" ] && ! case " $MUT_ONLY " in *" $name "*) true ;; *) false ;; esac; then return; fi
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
mut start-cap-ignored '            if len(rows) >= cap:' '            if False:'
mut start-cap-drops-code-ceiling 'min(limits["hard_cap"], HARD_CAP_MAX))
    rec = {' 'limits["hard_cap"])
    rec = {'
mut start-ledger-not-write-ahead '    seq = ledger.starts.reserve(run["run_id"], ledger.out, min(limits["hard_cap"], HARD_CAP_MAX))' '    seq = 0'
mut start-ledger-no-fsync '                os.write(fd, (json.dumps(row, sort_keys=True) + "\n").encode())
                os.fsync(fd)' '                os.write(fd, (json.dumps(row, sort_keys=True) + "\n").encode())'
mut start-ledger-no-lock '            fcntl.flock(lk, fcntl.LOCK_EX)' '            pass'
mut start-ledger-deleted-rows-ok '            if h["seq"] > n:' '            if False:'
mut start-ledger-chain-unchecked '                        or row.get("hash") != self._row_hash(row)):' '                        or False):'
mut start-ledger-partial-row-ok '            if lines[-1] != b"":' '            if False:'
mut start-ledger-corrupt-skipped '                    raise Refused("start ledger row %d is corrupt" % (i + 1))' '                    continue'
mut start-ledger-under-out-dir 'self.starts = StartLedger(state_dir or default_state_dir())' 'self.starts = StartLedger(state_dir or out)'
mut start-ledger-not-private '        os.makedirs(self.dir, mode=0o700, exist_ok=True)
        try:
            os.chmod(self.dir, 0o700)' '        os.makedirs(self.dir, mode=0o755, exist_ok=True)
        try:
            os.chmod(self.dir, 0o755)'
mut start-ledger-count-not-checked '    ledger.starts.count()                      # an unreadable start ledger refuses before anything starts' '    pass'
mut runner-exception-not-counted '    except Exception as e:                                   # the process may have started: the row above stands' '    except KeyError as e:'
mut payg-key-accepted '    if set_payg:' '    if False:'
mut payg-var-list-ignored 'set_payg = [v for v in sorted(set(PAYG_FLOOR_VARS) | set(limits.get("payg_key_vars", []))) if env.get(v)]' 'set_payg = []'
mut payg-floor-vars-emptied 'PAYG_FLOOR_VARS = ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN")' 'PAYG_FLOOR_VARS = ()'
mut floor-prefix-list-unchecked '        if PAYG_FLOOR_PREFIX.startswith(x) or x.startswith(PAYG_FLOOR_PREFIX):' '        if False:'
mut floor-var-name-unchecked '    if var in PAYG_FLOOR_VARS or var in (limits.get("payg_key_vars") or []) or "API_KEY" in var:' '    if False:'
mut fable-haiku-tier-accepted 'FORBIDDEN_MODEL_RE = re.compile(r"fable|haiku", re.I)' 'FORBIDDEN_MODEL_RE = re.compile(r"zzzzzz", re.I)'
mut haiku-only-fable-refused 'FORBIDDEN_MODEL_RE = re.compile(r"fable|haiku", re.I)' 'FORBIDDEN_MODEL_RE = re.compile(r"fable", re.I)'
mut model-id-pin-unchecked '        if not ALLOWED_MODEL_RE.match(str(t.get("model", ""))):' '        if False:'
mut tier-by-list-order-not-rank '    for t in sorted(tiers, key=lambda x: x["cost_rank"]):' '    for t in tiers:'
mut tier-rank-descending '    for t in sorted(tiers, key=lambda x: x["cost_rank"]):' '    for t in sorted(tiers, key=lambda x: -x["cost_rank"]):'
mut tier-rank-not-integer '        if not isinstance(cr, int) or isinstance(cr, bool):' '        if False:'
mut tier-rank-duplicates-ok '    if len(set(ranks)) != len(ranks):' '    if False:'
mut unconfirmed-window-accepted 'if isinstance(w, int) and not isinstance(w, bool) and isinstance(need, int) and w >= need:' 'if True:'
mut proxy-as-truth 'rec.update({"status": "invalid", "why": "no usable provider usage: %s" % e})   # never zero, never proxy' 'rec.update({"status": "done", "usage": {"turns": 1, "input": rec["proxy"]["est_tokens"], "cache_creation": 0, "cache_read": 0, "output": 0, "first_turn": {"input": rec["proxy"]["est_tokens"], "cache_creation": 0, "cache_read": 0}}, "model": ctx["model"]})'
mut subscription-prefix-unchecked 'if tok.startswith(PAYG_FLOOR_PREFIX) or not tok.startswith(pref):' 'if False:'
mut missing-token-not-skip '    if not tok:
        raise Skip' '    if False:
        raise Skip'
mut planned-mismatch-ignored 'if limits.get("planned_runs") != planned_total:' 'if False:'
mut non-subscription-alias-ok 'if limits.get("alias_class") != "subscription":' 'if False:'
mut confirmation-not-required 'if not conf.get("by") or not conf.get("ref"):' 'if False:'
mut effort-not-required-live '        raise Refused("cli_identity (binary_name, sha256, version_contains) is not declared; records would be unverified-binary")' '        pass'
mut fixture-counted-as-live 'getattr(runner, "evidence_class", EVIDENCE_FIXTURE)' 'EVIDENCE_LIVE'
mut binary-identity-unchecked '        if not cli_identity_ok(ident, limits.get("cli_identity")):
            ec = EVIDENCE_UNVERIFIED' '        if False:
            ec = EVIDENCE_UNVERIFIED'
mut identity-sha-unchecked 'return os.path.basename(path) == declared["binary_name"] and h == declared["sha256"] and declared["version_contains"] in v' 'return os.path.basename(path) == declared["binary_name"] and declared["version_contains"] in v'
mut identity-version-unchecked 'and h == declared["sha256"] and declared["version_contains"] in v' 'and h == declared["sha256"]'
mut report-counts-fixtures '        if r.get("evidence_class") != EVIDENCE_LIVE:' '        if False:'
mut report-mixes-models '    elif len(models) != 1 or len(clis) != 1:' '    elif False:'
mut report-mixes-binaries '        if len(shas) != 1:' '        if False:'
mut report-mixes-arm-contents '            if len(fps) > 1:' '            if False:'
mut report-mixes-efforts '        if len(efforts) != 1:' '        if False:'
mut failed-run-retried 'TERMINAL = ("done", "failed", "invalid")' 'TERMINAL = ("done",)'
mut rate-limited-made-terminal 'TERMINAL = ("done", "failed", "invalid")' 'TERMINAL = ("done", "failed", "invalid", "rate_limited")'
mut skipped-made-terminal 'TERMINAL = ("done", "failed", "invalid")' 'TERMINAL = ("done", "failed", "invalid", "skipped")'
mut corrupt-record-not-terminal '            return "invalid"
' '            return None
'
mut rate-limit-continues '        if rec["status"] == "rate_limited":
            incomplete, stop' '        if False:
            incomplete, stop'
mut rate-limit-bare-429-ignored '            if 429 in st:
                return "structured 429 status field"' '            if False:
                return "structured 429 status field"'
mut rate-limit-zero-usage-ignored '    if zero and not real:' '    if False:'
mut rate-limit-stderr-ignored '    if not zero and not real and RATE_LIMIT_RE.search' '    if False and RATE_LIMIT_RE.search'
mut consecutive-invalid-unbounded '        if consec >= max_inv:' '        if False:'
mut per-invocation-bound-ignored 'if ran >= limits["max_runs_per_invocation"] or time.time() - t0 > limits["max_total_wall_s"]:' 'if False:'
mut wall-bound-dropped ' or time.time() - t0 > limits["max_total_wall_s"]:' ':'
mut child-env-leaks-environment 'return {"HOME": fake_home,' 'return {**env, "HOME": fake_home,'
mut real-runner-passes-full-env 'r = subprocess.run(argv, cwd=ctx["cwd"], env=child_env(self.limits, self.env, home)' 'r = subprocess.run(argv, cwd=ctx["cwd"], env=dict(self.env)'
mut real-runner-drops-model '"--model", ctx["model"], "--no-session-persistence"]' '"--no-session-persistence"]'
mut real-runner-shared-home 'home = tempfile.mkdtemp(prefix="live_ab_home.")        # a fresh HOME for every run' 'home = self.home'
mut rm-tree-guard-dropped 'not os.path.basename(p).startswith(("live_ab_home.", "live_ab_sbx."))' 'False'
mut sandbox-copy-dropped '            base, cwd = _fresh_copy(cwd)' '            pass'
mut live-by-default 'action="store_true", help="execute for real' 'action="store_false", help="execute for real'
mut abbreviations-allowed-sub 'p = sub.add_parser(name, allow_abbrev=False)' 'p = sub.add_parser(name)'
mut abbreviations-allowed-report 'p = sub.add_parser("report", allow_abbrev=False)' 'p = sub.add_parser("report")'
mut token-redaction-exact-dropped '    for sv in secrets:
        if not sv:
            continue' '    for sv in []:
        if not sv:
            continue'
mut token-redaction-json-form-dropped '        for form in {sv, json.dumps(sv)[1:-1]}:' '        for form in {sv}:'
mut token-redaction-prefix-dropped '    for pf in prefixes:' '    for pf in []:'
mut token-redaction-generic-dropped '    raw, k = SECRET_RE.subn(REDACTED, raw)' '    k = 0'
mut token-value-in-refusal 'is not recognised as a subscription token (prefix test)" % var' 'is not recognised as a subscription token (prefix test)" % tok'
mut no-provider-id-still-live '    elif ec == EVIDENCE_LIVE and not (mids or rids):' '    elif False:'
mut sensitivity-runs-dropped '        if p["kind"] == "l0-rule":' '        if False:'
mut judge-ignores-patterns '            if re.search(rx, c["text"]):' '            if False:'
mut corpus-freeze-ignored 'if su.corpus_hash(corpus) != frozen:' 'if False:'
mut tasks-freeze-ignored 'if tasks_hash(tasks) != th:' 'if False:'
mut same-arm-root-allowed 'if os.path.realpath(arm_roots["full"]) == os.path.realpath(arm_roots["thin"]):' 'if False:'
mut static-label-dropped '"STATIC PROOF, not a live measurement: file size of the carrier "' '"file size of the carrier "'
mut model-mismatch-accepted 'if FORBIDDEN_MODEL_RE.search(u["model"]) or u["model"] != ctx["model"]:' 'if False:'
mut timeout-counted-done '        rec.update({"status": "failed", "why": "per-run timeout"})' '        rec.update({"status": "done", "why": "per-run timeout"})'
mut report-counts-failed-runs '        if r.get("status") != "done" or "usage" not in r:' '        if "usage" not in r:'
mut md-claims-saving-when-no-records '**No live measurement exists. No saving is claimed.**' 'A saving of 80% was measured.'
mut saving-sign-hidden '"saving_mean": round(m, 4)' '"saving_mean": round(abs(m), 4)'
mut unstable-limit-raised 'len(unstable) > 4' 'len(unstable) > 400'
mut record-ledger-line-blank '            os.write(fd, (json.dumps(line, sort_keys=True) + "\n").encode())' '            os.write(fd, b"\n")'
mut session-label-dropped '        rec["session_mode"] = SESSION_MODE' '        pass'
mut zero-baseline-as-zero '"saving_status": "baseline zero - saving undefined"' '"saving_status": "ok"'
mut transcript-not-private 'fd = os.open(tpath, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(raw)
    os.chmod(tpath, 0o600)' 'fd = os.open(tpath, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
    with os.fdopen(fd, "wb") as f:
        f.write(raw)'
# Equivalent mutants considered and NOT listed (each is subsumed by a second defence, so no test can tell them apart):
#  - dropping only the PAYG_FLOOR_PREFIX test in preflight (check_floor already refuses any subscription prefix that could match an API-shaped token);
#  - dropping only the first (isApiErrorMessage + 429) branch of rate_limit_signal (the bare 429 branch returns the same stop);
#  - allowing abbreviations on the root parser only (the root takes no options of its own);
#  - not redacting stderr (stderr is never stored; it is only read for the rate-limit text).
echo "SUMMARY killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
