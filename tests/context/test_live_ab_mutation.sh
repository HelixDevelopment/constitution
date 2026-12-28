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
out=src.replace(old,new)
try:
    compile(out, sys.argv[2], "exec")           # a mutant that does not parse would be killed for the wrong reason
except SyntaxError as e:
    sys.stderr.write("mutant does not parse: %s\n" % e); sys.exit(4)
open(sys.argv[2],"w").write(out)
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
  if ! apply "$@"; then echo "BROKEN $name (mutation anchor missing or mutant does not parse)"; survived=$((survived+1)); return; fi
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
mut payg-var-list-ignored 'set_payg = [v for v in sorted(set(PAYG_FLOOR_VARS) | set(payg_vars(limits))) if env.get(v)]' 'set_payg = []'
mut payg-floor-vars-emptied 'PAYG_FLOOR_VARS = ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN")' 'PAYG_FLOOR_VARS = ()'
mut floor-prefix-list-unchecked '        if PAYG_FLOOR_PREFIX.startswith(x) or x.startswith(PAYG_FLOOR_PREFIX):' '        if False:'
mut floor-var-name-unchecked '    if var in PAYG_FLOOR_VARS or var in payg_vars(limits) or "API_KEY" in var:' '    if False:'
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
            # The binary is not the declared one' '        if False:
            # The binary is not the declared one'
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
mut child-env-leaks-environment 'e = {"HOME": fake_home, "PATH": env.get("PATH"' 'e = {**env, "HOME": fake_home, "PATH": env.get("PATH"'
mut real-runner-passes-full-env 'proc = subprocess.Popen(argv, cwd=ctx["cwd"], env=child_env(self.limits, self.env, home, run_id)' 'proc = subprocess.Popen(argv, cwd=ctx["cwd"], env=dict(self.env)'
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
mut token-redaction-json-form-dropped '        for form in sorted({sv, json.dumps(sv)[1:-1]}, key=len, reverse=True):' '        for form in sorted({sv}, key=len, reverse=True):'
mut token-redaction-prefix-dropped '    for pf in prefixes:' '    for pf in []:'
mut token-redaction-generic-dropped '    raw, k = _subn_keys(raw)' '    k = 0'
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
# ---- round 3 mutants (reviewer mutants N2, N3, N7, N13, N15, N16 adopted verbatim in spirit; S1 to S6, M2, M5, M6)
mut loop-passes-no-secrets '"secrets": secrets,' '"secrets": [],'
mut start-ledger-prev-link-unchecked ' or row.get("prev") != prev' ''
mut start-ledger-head-hash-unchecked '            if h["seq"] >= 1 and h.get("hash") != rows[h["seq"] - 1]["hash"]:' '            if False:'
mut start-ledger-missing-head-accepted '        elif n:
            raise Refused("start ledger has %d rows but no head file' '        elif False:
            raise Refused("start ledger has %d rows but no head file'
mut start-ledger-head-far-behind-accepted '            if n - h["seq"] > 1:' '            if False:'
mut start-ledger-head-zero-with-rows-accepted '            if h["seq"] < 1 and n:' '            if False:'
mut invalid-counter-never-reset 'consec = consec + 1 if rec["status"] == "invalid" else 0' 'consec = consec + 1 if rec["status"] == "invalid" else consec'
mut failed-counter-never-reset 'consec_fail = consec_fail + 1 if rec["status"] == "failed" else 0' 'consec_fail = consec_fail + 1 if rec["status"] == "failed" else consec_fail'
mut consecutive-failed-unbounded '        if consec_fail >= max_fail:' '        if False:'
mut consecutive-bound-unvalidated '    if not isinstance(v, int) or isinstance(v, bool) or not 1 <= v <= MAX_CONSEC_BOUND:' '    if False:'
mut not-counted-reason-hidden '"status": r.get("status"), "why": r.get("why")})' '"status": r.get("status"), "why": None})'
mut sensitivity-any-baseline '        elif not t or t.count("PASS") != len(t):' '        elif False:'
mut redaction-lookbehind-back 'SECRET_RE = re.compile(rb"(?:sk-ant-|sk-or-|sk-proj-)[A-Za-z0-9_\-]{4,}|sk-[A-Za-z0-9_\-]{20,}")' 'SECRET_RE = re.compile(rb"(?<![A-Za-z0-9])(?:sk-ant-|sk-or-|sk-proj-)[A-Za-z0-9_\-]{4,}|(?<![A-Za-z0-9])sk-[A-Za-z0-9_\-]{20,}")'
mut redaction-bare-sk-too-short 'sk-[A-Za-z0-9_\-]{20,}")' 'sk-[A-Za-z0-9_\-]{2,}")'
mut redaction-own-runs-dropped '        raw, k = _redact_own_runs(raw, sv)' '        k = 0'
mut redaction-own-run-minimum-raised 'OWN_PREFIX_MIN = 8 ' 'OWN_PREFIX_MIN = 30'
mut redaction-configured-prefix-lookbehind 'rx = re.compile(re.escape(pf.encode()) + rb"[A-Za-z0-9_\-]{4,}")' 'rx = re.compile(rb"(?<![A-Za-z0-9])" + re.escape(pf.encode()) + rb"[A-Za-z0-9_\-]{4,}")'
mut write-json-not-redacted '    body, _ = redact(canon(obj).encode("utf-8"), sorted(STORED_SECRETS), ())' '    body = canon(obj).encode("utf-8")'
mut stored-secrets-not-registered '    STORED_SECRETS.update(s_ for s_ in ctx.get("secrets", []) if s_)' '    pass'
mut version-probe-with-token-env 'env=scrubbed_env(self.env, self.home), capture_output=True, text=True,' 'env=child_env(self.limits, self.env, self.home), capture_output=True, text=True,'
mut version-probe-before-hash-match '        if (isinstance(decl, dict) and isinstance(decl.get("binary_name"), str) and decl.get("sha256") == h' '        if (True or isinstance(decl, dict) and isinstance(decl.get("binary_name"), str) and decl.get("sha256") == h'
mut version-probe-name-unchecked '                and os.path.basename(real) == decl["binary_name"]):' '                and True):'
mut identity-not-rechecked-at-start '        if not cli_identity_ok(ident, self.limits.get("cli_identity")):
            raise BinaryChanged("the claude binary changed or does not match' '        if False:
            raise BinaryChanged("the claude binary changed or does not match'
mut path-entry-executed-not-resolved-path 'argv = [ident["path"], "-p"' 'argv = [self.bin, "-p"'
mut unverified-binary-still-started '        if not cli_identity_ok(ident, limits.get("cli_identity")):
            # The binary is not' '        if False:
            # The binary is not'
mut binary-changed-after-check-recorded-failed '    if out.get("runner_error") == "BinaryChanged":' '    if False:'
mut loop-continues-after-refused-binary '        if rec["status"] == "refused":' '        if False:'
mut child-not-in-its-own-session 'start_new_session=True, preexec_fn' 'start_new_session=False, preexec_fn'
mut group-kill-without-pid-guards '    if not isinstance(pid, int) or isinstance(pid, bool) or pid <= 1:
        return
    try:
        pgid = os.getpgid(pid)
    except OSError:
        pgid = pid
    if isinstance(pgid, int) and pgid > 1 and pgid == pid:' '    pgid = pid
    if True:'
mut state-dir-override-always-allowed '        if os.environ.get("LIVE_AB_ALLOW_STATE_DIR") != "1":' '        if False:'
mut state-dir-follows-home '        home = pwd.getpwuid(os.getuid()).pw_dir' '        home = os.path.expanduser("~")'
mut payg-list-not-validated '    if not isinstance(v, list) or any(not isinstance(x, str) for x in v):' '    if False:'
mut payg-list-null-crashes '    if v is None:
        return []
    if not isinstance(v, list) or any(not isinstance(x, str) for x in v):' '    if any(not isinstance(x, str) for x in v):'
mut redaction-own-run-trailing-chars-kept '        while j < len(raw) and (raw[j:j + 1].isalnum() or raw[j:j + 1] in (b"_", b"-")):
            j += 1                          # a different key that shares the head: consume its remaining token characters
' ''
# ---- round 4: survivors of round 3 and the process-cleanup, signal, timeout and ledger features
mut group-kill-uses-sigterm '            os.killpg(pgid, signal.SIGKILL)' '            os.killpg(pgid, signal.SIGTERM)'  # killpg-gate:allow mutant text only, no signal is sent
mut timeout-output-dropped '                return {"rc": None, "stdout": so or b"", "stderr": se or b"", "timed_out": True,' '                return {"rc": None, "stdout": b"", "stderr": se or b"", "timed_out": True,'
mut redaction-own-run-only-first-run '        pos, n = j, n + 1' '        pos, n = j, n + 1
        break'
mut redaction-own-run-tail-loses-underscore-and-hyphen 'raw[j:j + 1] in (b"_", b"-")):' 'raw[j:j + 1] in ()):'
mut redaction-sk-or-prefix-dropped '(?:sk-ant-|sk-or-|sk-proj-)' '(?:sk-ant-|sk-proj-)'
mut state-dir-subdirectory-accepted '    if ov and os.path.abspath(ov) != fixed_state_dir():' '    if ov and not os.path.abspath(ov).startswith(fixed_state_dir()):'
mut token-var-api-key-name-accepted ' or "API_KEY" in var:' ':'
mut payg-refusal-prints-the-key-value '", ".join(set_payg))' '", ".join(env[v] for v in set_payg))'
mut start-ledger-head-every-second-row '            os.replace(htmp, self.head)' '            os.replace(htmp, self.head) if row["seq"] % 2 else None'
mut version-probe-through-the-path-entry 'subprocess.run([real, "--version"]' 'subprocess.run([self.bin, "--version"]'
mut run-reap-scan-dropped '                reap_run(run_id, home, snap)                   # descendants that left the group, and a normal end' '                pass'
mut parent-death-signal-dropped 'prctl(1, int(signal.SIGKILL), 0, 0, 0)' 'prctl(1, 0, 0, 0, 0)'
mut atexit-cleanup-dropped 'atexit.register(cleanup_all)' 'pass'
mut run-marker-and-home-scan-dropped '    return (RUN_ID_VAR.encode() + b"=" + run_id.encode()) in items or (b"HOME=" + home.encode()) in items' '    return False'
mut signal-handlers-not-installed-by-cmd-run '    old_handlers = install_signal_handlers()' '    old_handlers = {}'
mut timeout-ceiling-dropped ' and math.isfinite(v) and 0 < v <= MAX_TIMEOUT_S' ' and math.isfinite(v) and 0 < v'
mut timeout-not-checked-in-preflight '    timeout_of(limits)' '    pass'
mut combined-bad-run-streak-dropped '        if bad_run >= max(max_inv, max_fail):' '        if False:'
mut empty-ledger-without-head-accepted '        elif os.path.exists(self.path):' '        elif False:'
mut unreadable-binary-not-unusable '            raise Unusable("the claude binary cannot be read (%s)" % e.__class__.__name__)' '            raise'
mut hanging-version-not-unusable '                raise Unusable("claude --version failed to run (%s)" % e.__class__.__name__)' '                raise'
mut pid-guard-in-is-ours-dropped '    if not isinstance(pid, int) or isinstance(pid, bool) or pid <= 1 or pid == os.getpid():
        return False
    try:
        return os.stat' '    try:
        return os.stat'
# ---- round 5 (extra final round): U1 to U9 and the reviewer mutants RA to RI of round 4 (adopted)
mut reap-one-empty-scan-only '    for i in range(EMPTY_SCANS):' '    for i in range(1):'
mut reap-empty-scan-count-lowered 'EMPTY_SCANS = 6 ' 'EMPTY_SCANS = 1 '
mut reap-scan-gap-skipped '            time.sleep(EMPTY_SCAN_GAP_S)' '            return []'
mut environ-empty-not-read-again '        if env != b"":
            break' '        if True:
            break'
mut word-exemption-after-escape '                and not _ESCAPE_END.search(raw[max(0, m.start() - 8):m.start()]) and not _uuidlike(g)):' '                and not _uuidlike(g)):'
mut word-exemption-for-uuid-like '                and not _ESCAPE_END.search(raw[max(0, m.start() - 8):m.start()]) and not _uuidlike(g)):' '                and not _ESCAPE_END.search(raw[max(0, m.start() - 8):m.start()])):'
mut timeout-snapshot-not-taken '                snap = snapshot_tree(proc.pid)                 # BEFORE the kill' '                snap = None                                    # BEFORE the kill'
mut sighup-ignored-still-taken-over '        if sg == signal.SIGHUP and signal.getsignal(sg) == signal.SIG_IGN:' '        if False:'
mut sigquit-not-handled 'signal.SIGHUP, signal.SIGQUIT):' 'signal.SIGHUP):'
mut timeout-overflow-not-caught '    except OverflowError:' '    except KeyError:'
mut ra-own-user-check-dropped 'st_uid == os.getuid()' 'st_uid >= 0'
mut rb-start-time-check-dropped 'if _start_time(p) == st}' 'if True}'
mut rc-sigkill-stage-dropped '((signal.SIGTERM, grace), (signal.SIGKILL, 0.0))' '((signal.SIGTERM, grace),)'
mut rd-marker-matched-as-prefix '(RUN_ID_VAR.encode() + b"=" + run_id.encode()) in items or' 'any(i.startswith(RUN_ID_VAR.encode() + b"=" + run_id.encode()) for i in items) or'
mut rd-home-matched-as-prefix 'or (b"HOME=" + home.encode()) in items' 'or any(i.startswith(b"HOME=" + home.encode()) for i in items)'
mut re-snapshot-always-empty '    for p in _descendants(root_pid):' '    for p in []:'
mut rh-version-timeout-raised 'VERSION_TIMEOUT_S = 30 ' 'VERSION_TIMEOUT_S = 3000 '
mut ri-private-home-match-dropped 'or (b"HOME=" + home.encode()) in items' 'or False'
mut self-pid-not-excluded-from-ours 'pid <= 1 or pid == os.getpid():' 'pid <= 1:'
# ---- structural replacement (WP8S): reviewer mutants of round 5 (V1/RF, V2/RG, V3, V4, V5, V7, V8) adopted, each with a case
mut combined-streak-uses-min '        if bad_run >= max(max_inv, max_fail):' '        if bad_run >= min(max_inv, max_fail):'
mut word-exemption-from-two-segments '(?:-[a-z0-9]+){2,}' '(?:-[a-z0-9]+){1,}'
mut cleanup-all-takes-no-snapshot '            snap = snapshot_tree(proc.pid)
            _kill_group(proc)
        reap_run' '            _kill_group(proc)
        reap_run'
mut finally-snapshot-replaces-the-timeout-snapshot 'snap = {**snapshot_tree(proc.pid), **(snap or {})}' 'snap = snapshot_tree(proc.pid)'
mut percent-escape-dropped-from-escape-end '|%[0-9a-fA-F]{2})$' '|%ZZ)$'
mut scan-gap-zero 'EMPTY_SCAN_GAP_S = 0.02 ' 'EMPTY_SCAN_GAP_S = 0.0 '
mut every-ignored-signal-stays-ignored '        if sg == signal.SIGHUP and signal.getsignal' '        if signal.getsignal'
# ---- PR review round 1 (B3): reviewer mutant X1 adopted, with a two-level setsid descendant case
mut descendants-direct-children-only '                found.add(c)
                todo.append(c)' '                found.add(c)'
mut real-run-inherits-the-harness-stdin '                                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,' '                                    stdout=subprocess.PIPE, stderr=subprocess.PIPE,'
mut one-repeat-counts-as-a-regression 'len(f) >= 3 and "FAIL" in t' 'len(f) >= 1 and "FAIL" in t'
# Equivalent (not listed): running the own-run pass before the whole-token patterns gives the same bytes, because the own-run pass now consumes the trailing token characters itself; the order is kept for clarity.
# Equivalent mutants considered and NOT listed (each is subsumed by a second defence, so no test can tell them apart):
#  - dropping the group kill in the `finally` of a run (the marker and tree-snapshot scan of reap_run ends the child and its descendants; measured: survived the suite, 2026-12-27);
#  - a signal handler that does not call cleanup_all before raising SystemExit (the unwinding `finally` and the atexit hook do the same; measured: survived);
#  - dropping only the PAYG_FLOOR_PREFIX test in preflight (check_floor already refuses any subscription prefix that could match an API-shaped token);
#  - timeout-kills-only-the-direct-child (round 5): the tree snapshot is now taken BEFORE the kill on a timeout and reap_run ends every descendant of it, so the group kill is a second defence for every descendant the snapshot or the marker can see; measured: survived;
#  - dropping only the `math.isfinite` test of timeout_of (round 5: `0 < v <= MAX_TIMEOUT_S` is already False for nan and inf);
#  - dropping only the first (isApiErrorMessage + 429) branch of rate_limit_signal (the bare 429 branch returns the same stop);
#  - allowing abbreviations on the root parser only (the root takes no options of its own);
#  - not redacting stderr (stderr is never stored; it is only read for the rate-limit text);
#  - dropping only one of the two process-group guards of _kill_group (each alone blocks every value the cases pass; the combined mutant is listed);
echo "SUMMARY killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
