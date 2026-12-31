#!/usr/bin/env bash
# tests/review/test_mutation_plan_mutation.sh -- paired mutations for WP-S9 (tooling part): every mutant of
# scripts/review/mutation_plan.py must make tests/review/test_mutation_plan.sh FAIL; the unmutated copy must
# PASS (control). Mutants are applied to a scratch copy; the repository file is never touched.
# Revision 6 | Created 2026-12-31 | Last modified 2026-12-31T23:30:00Z
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SRC="$ROOT/scripts/review/mutation_plan.py"
# shellcheck source=/dev/null
. "$ROOT/scripts/lib/safe_rm.sh"
SCR_BASE="${MUTPLAN_SCRATCH:-${TMPDIR:-/tmp}/mutplan}"
mkdir -p "${SCR_BASE:?}"
W="$(mktemp -d "${SCR_BASE:?}/m.XXXXXX")" || exit 2
case "$W" in "${SCR_BASE:?}"/m.*) ;; *) echo "bad scratch"; exit 2;; esac
trap 'safe_rm_rf "${W:?}"' EXIT
for _v in $(env | sed -n 's/^\(GIT_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$_v"; done
fails=0
run() { MUTATION_PLAN="$1" bash "$HERE/test_mutation_plan.sh" >"$W/out.txt" 2>&1; }
cp "$SRC" "$W/control.py"
if run "$W/control.py"; then echo "PASS: control (unmutated copy passes)"; else echo "FAIL: control fails"; fails=$((fails+1)); fi
mut() { # name, exact old text, new text
  python3 -I - "$SRC" "$W/m.py" "$2" "$3" <<'PY'
import sys
s = open(sys.argv[1]).read(); old, new = sys.argv[3], sys.argv[4]
if s.count(old) != 1:
    sys.exit("mutation anchor not unique: %r (%d)" % (old, s.count(old)))
open(sys.argv[2], "w").write(s.replace(old, new))
PY
  [ $? -eq 0 ] || { echo "FAIL: $1 (cannot apply)"; fails=$((fails+1)); return; }
  if run "$W/m.py"; then echo "FAIL: mutant survived: $1"; fails=$((fails+1)); else echo "PASS: mutant killed: $1"; fi
}
mut "M1 dropped"                     '    if is_unit(p):
        out.append(p)  # M1' '    if False:
        out.append(p)  # M1'
mut "M2 dropped"                     '        if d == "scripts/gates":' '        if False:'
mut "M3 dropped"                     '        if pm:' '        if False:'
mut "M4 dropped"                     '        if d.startswith("tests/") and' '        if False and'
mut "M5 dropped"                     '        out.append("%s/test_%s_mutation.sh" % (d, s) if d else "test_%s_mutation.sh" % s)  # M5' '        pass  # M5'
mut "long/smoke classes swapped"     '        if u in tmo:
            ent["timer_s"] = tmo[u]' '        if u not in tmo:
            ent["timer_s"] = tmo.get(u, 0)'
mut "unmapped not listed"            '            unmapped.append(p)' '            pass'
mut "plan hash not checked"          'good = sha(canon(body)) == plan["plan_sha256"]' 'good = True'
mut "run refuses no unclassified"    '    if plan["unclassified"]:' '    if False:'
mut "empty selection passes"         '    if not sel:' '    if False:'
mut "failure exit dropped"           'return 1 if bad else 0' 'return 0'
mut "unit timeout not enforced"      'rc = p.wait(timeout=timeout)' 'rc = p.wait()'
mut "--unit-timeout ignored"         'timer = max(a.unit_timeout, timers.get(u, 0))' 'timer = 900'
mut "running record not written first" '    try:
        save()
        for i, u in enumerate(sel, 1):' '    try:
        for i, u in enumerate(sel, 1):'
mut "running status read as done"    'if rec["status"] != "complete":' 'if False:'
mut "record hash not checked"        'if h != rec["deterministic_sha256"]:' 'if False:'
mut "verdict left out of hash"       '"status": rec["status"], "verdict": rec["verdict"]}' '"status": rec["status"]}'
mut "landing claim made"             '"landing_claim": "none"' '"landing_claim": "ok"'
mut "empty change set accepted"      '    if not ps:' '    if False:'
mut "empty table accepted"           '    if not rows:' '    if False:'
mut "duplicate manifest row accepted" '        if c[0] in man:' '        if False:'
mut "bad timeout seconds accepted"   'int(c[1]) <= 0:' 'int(c[1]) <= -1:'
# Measured equivalent, deliberately not listed: replacing `sorted(set(ps))` by `ps` changes nothing observable, because
# every output field is sorted or de-duplicated again later (covers, unmapped, units). Likewise the
# `UnicodeDecodeError` members of the read except clauses and the SHA_RE re-check in resolve(): the catch-all in main()
# and git's own failure on a bad ref give the same observable result (exit 2 and a "mutation_plan: " message).
mut "units not sorted"               '    for u in sorted(units):' '    for u in units:'
mut "long not left out of smoke run" 'sel = (plan["smoke"] if a.set == "smoke" else plan["long"] if a.set == "long"' 'sel = (plan["smoke"] + plan["long"] if a.set == "smoke" else plan["long"] if a.set == "long"'
mut "not_run list dropped"           '        not_run = [{"path": e["path"], "reason": "outside --set %s" % a.set} for e in other]' '        not_run = []'
mut "git env not scrubbed"           'return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}' 'return dict(os.environ)'
# ---- reviewer mutants R1-R15 of the round-1 review (same intent as the reviewer's rmut.py, anchors adapted to this code)
mut "R1 kill the leader only, not the group" 'os.killpg(pid, signal.SIGKILL)' 'os.kill(pid, signal.SIGKILL)'
mut "R2 pgid > 1 guard removed"      'return isinstance(pid, int) and not isinstance(pid, bool) and pid > 1' 'return True'
mut "R3 long unit raised timer ignored" 'timer = max(a.unit_timeout, timers.get(u, 0))' 'timer = a.unit_timeout'
mut "R4 record write not atomic"     'os.replace(tmp, path)' 'open(path, "w", encoding="utf-8").write(text)'
mut "R5 coverage ignores not_run"    '"coverage": "partial" if (plan["unmapped"] or not_run) else "all-listed-units"' '"coverage": "partial" if (plan["unmapped"]) else "all-listed-units"'
mut "R6 member row accepted as runnable" 'if row is None or row[2] != "entry":' 'if row is None:'
mut "R7 three-dot diff -> two-dot"   'base_sha + "..." + head_sha' 'base_sha + ".." + head_sha'
mut "R8 recorded BLIND checks as 0"  '        print("BLIND %s" % info)
        return 2' '        print("BLIND %s" % info)
        return 0'
mut "R9 missing planned unit not detected" 'if not os.path.isfile(os.path.join(repo, u)):' 'if False:'
mut "R10 non-positive unit-timeout accepted" 'if a.unit_timeout <= 0:' 'if False:'
mut "R11 results left out of the record hash" '"results": [{"path": r["path"], "verdict": r["verdict"], "rc": r["rc"]} for r in rec["results"]],' ''
mut "R12 --head ignored"             'base_sha, head_sha = resolve(repo, a.base), resolve(repo, a.head)' 'base_sha, head_sha = resolve(repo, a.base), resolve(repo, "HEAD")'
mut "R13 record not saved after each unit" '                die("after unit %s: %s" % (u, prob))
            save()' '                die("after unit %s: %s" % (u, prob))'
mut "R14 runner stops at the first failure" '                die("after unit %s: %s" % (u, prob))
            save()' '                die("after unit %s: %s" % (u, prob))
            save()
            if r["verdict"] != "PASS":
                break'
mut "R15 unmapped left out of the record hash" '"unmapped": rec["unmapped"], "coverage"' '"coverage"'
# ---- round-2 behaviours
mut "plan code identity not hashed"  'body = {"schema": 1, "code": code, ' 'body = {"schema": 1, '
mut "stale head accepted"            'if cur != code["head"]:' 'if False:'
mut "head tree not compared"         'if git(repo, "rev-parse", "HEAD^{tree}").strip() != code["head_tree"]:' 'if False:'
mut "dirty tree accepted"            '    if tree_dirty(repo):' '    if False:'
mut "code identity left out of the record hash" '"schema": rec["schema"], "plan_sha256": rec["plan_sha256"], "code": rec["code"], ' '"schema": rec["schema"], "plan_sha256": rec["plan_sha256"], '
mut "old record kept on a refused rerun" '    invalidate(a.out_dir)
' ''
mut "landing_claim not validated"    'if rec["landing_claim"] != "none":' 'if False:'
mut "coverage not re-derived"        'if rec["coverage"] not in COVERAGES or rec["coverage"] != derived:' 'if False:'
mut "verdict whitelist dropped"      '    if v not in VERDICTS:' '    if False:'
mut "PASS with empty results accepted" 'allpass = bool(res) and all(' 'allpass = all('
mut "PASS with a failing row accepted" '    if not allpass:' '    if False:'
mut "FAIL without a failing row accepted" '        if not res or allpass:' '        if False:'
mut "EMPTY with results accepted"    '        if res:
            die("record says EMPTY but has results")' '        if False:
            die("record says EMPTY but has results")'
mut "TERM/INT handler not installed" '        signal.signal(sg, on_signal)' '        pass'
mut "leftover group not killed after the unit" '            kill_group(p.pid)  # the unit' '            pass  # the unit'
mut "repo top level not checked"     '    if top != repo:' '    if False:'
mut "plan entries not validated"     '    valid_entries(plan, "smoke")' '    pass'
# ---- round-3 behaviours (review round 2: N2/N3 catch-all, N7-N9, N14-N17, N19, N20 adopted; F1 per-unit identity, F4, F5, F7)
mut "N2 catch-all returns 0"         '        die("internal error (%s): %s" % (type(e).__name__, e))' '        rc = 0'
mut "N3 catch-all removed (traceback)" '    except Exception as e:  # fail closed' '    except ZeroDivisionError as e:  # fail closed'
mut "N7 plan dirty flag always False" '"dirty": tree_dirty(repo)}' '"dirty": False}'
mut "N8 check ignores rc"            'r["verdict"] == "PASS" and r["rc"] == 0 for' 'r["verdict"] == "PASS" for'
mut "N9 plan code validation dropped" '        die("plan has no valid code identity (head, head_tree, dirty, base)")' '        pass'
mut "N14 not_run out of record hash" '"not_run": rec["not_run"], "unmapped": rec["unmapped"], "coverage"' '"unmapped": rec["unmapped"], "coverage"'
mut "N15 set out of record hash"     '"code": rec["code"], "set": rec["set"],' '"code": rec["code"],'
mut "N16 status out of record hash"  '"status": rec["status"], "verdict": rec["verdict"]}' '"verdict": rec["verdict"]}'
mut "N17 plan_sha256 out of record hash" '{"schema": rec["schema"], "plan_sha256": rec["plan_sha256"],' '{"schema": rec["schema"],'
mut "N19 SMOKE-PASS on a non-smoke set accepted" 'if (v == "SMOKE-PASS") != (rec["set"] == "smoke"):' 'if v == "PASS" and rec["set"] == "smoke":'
mut "N20 staged-only change not dirty" 'return bool(git(repo, "status", "--porcelain", "--untracked-files=normal").strip())' 'return bool([l for l in git(repo, "status", "--porcelain", "--untracked-files=normal").split("\n") if l[:2] in (" M", "??")])'
mut "F1 identity not re-checked after a unit" '            try:
                prob = identity_problem(repo, code)
            except SystemExit:' '            try:
                prob = None
            except SystemExit:'
mut "F1 re-check only before the first unit" '            if prob:  # a unit moved HEAD' '            if False:  # a unit moved HEAD'
mut "F4 dirty plan accepted by run"  '    if code["dirty"]:' '    if False:'
mut "F5 check ignores the code identity" '    if not code_shape_ok(rec["code"]) or rec["code"]["dirty"]:' '    if False:'
mut "F5 check ignores the schema"    '    if rec["schema"] != 1 or isinstance(rec["schema"], bool):' '    if False:'
mut "F5 check ignores plan_sha256 shape" '    if not re.fullmatch(r"[0-9a-f]{64}", rec["plan_sha256"]):' '    if False:'
mut "F5 check does not print head"   'rec["coverage"], len(rec["unmapped"]), len(rec["not_run"]), rec["landing_claim"], rec["code"]["head"])' 'rec["coverage"], len(rec["unmapped"]), len(rec["not_run"]), rec["landing_claim"], "-")'
mut "F7 HUP not handled"             'for sg in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):' 'for sg in (signal.SIGTERM, signal.SIGINT):'
# ---- round-4 mutants (bounded fix round: reviewer mutants X01-X03, X07, X08 adopted; R3-1 inherited-ignored HUP)
mut "X01 re-check skipped when the unit failed" '                prob = identity_problem(repo, code)
            except SystemExit:' "                prob = identity_problem(repo, code) if r['verdict'] == 'PASS' else None
            except SystemExit:"
mut "X02 git error in the re-check ignored" '                prob = "identity re-check failed (git error)"' '                prob = None'
mut "X03 re-check skipped after the last unit" '                prob = identity_problem(repo, code)
            except SystemExit:' '                prob = identity_problem(repo, code) if i < len(sel) else None
            except SystemExit:'
mut "X07 plan head_tree shape unchecked" '            and isinstance(code.get("head_tree"), str) and bool(SHA_RE.fullmatch(code["head_tree"]))
' ''
mut "X08 plan base shape unchecked" '            and (code.get("base") is None or (isinstance(code["base"], str) and bool(SHA_RE.fullmatch(code["base"])))))' '            )'
mut "R3-1 inherited-ignored HUP overridden" 'if sg == signal.SIGHUP and signal.getsignal(sg) == signal.SIG_IGN:' 'if False:'
# ---- round-5 mutants (reviewer mutants Y2 to Y4 adopted; R4-1 units must see the default HUP)
mut "Y2 nohup-style run installs no handlers at all" '    for sg in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        if sg == signal.SIGHUP and signal.getsignal(sg) == signal.SIG_IGN:' '    for sg in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        if signal.getsignal(signal.SIGHUP) == signal.SIG_IGN:'
mut "Y3 inherited-ignored HUP reset to default in the runner" '            signal.signal(sg, lambda *_: None)
            continue' '            signal.signal(sg, signal.SIG_DFL)
            continue'
mut "Y4 first save outside the try" '    try:
        save()
        for i, u in enumerate(sel, 1):' '    save()
    try:
        for i, u in enumerate(sel, 1):'
mut "R4-1 inherited-ignored HUP left ignored (units inherit it)" '            signal.signal(sg, lambda *_: None)
            continue' '            continue'
# ---- round-6 mutant (R5-1: the tool's git calls run in their own session)
mut "R5-1 git re-check runs in the runner's process group" 'capture_output=True, env=git_env(), start_new_session=True)' 'capture_output=True, env=git_env())'
echo "RESULT: mutation failures=$fails"
[ "$fails" -eq 0 ]
