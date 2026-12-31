#!/usr/bin/env bash
# tests/review/test_mutation_plan_mutation.sh -- paired mutations for WP-S9 (tooling part): every mutant of
# scripts/review/mutation_plan.py must make tests/review/test_mutation_plan.sh FAIL; the unmutated copy must
# PASS (control). Mutants are applied to a scratch copy; the repository file is never touched.
# Revision 1 | Created 2026-12-31 | Last modified 2026-12-31T00:00:00Z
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
mut "unclassified accepted"          'if row is None or row[2] != "entry":' 'if False:'
mut "unmapped not listed"            '            unmapped.append(p)' '            pass'
mut "plan hash not checked"          'if sha(canon(body)) != plan["plan_sha256"]:' 'if False:'
mut "run refuses no unclassified"    '    if plan["unclassified"]:' '    if False:'
mut "empty selection passes"         '    if not sel:' '    if False:'
mut "failure exit dropped"           'return 1 if bad else 0' 'return 0'
mut "unit timeout not enforced"      'rc = p.wait(timeout=timeout)' 'rc = p.wait()'
mut "timed-out group not killed"     'os.killpg(p.pid, signal.SIGKILL)' 'pass'
mut "--unit-timeout ignored"         'timer = max(a.unit_timeout, timers.get(u, 0))' 'timer = 900'
mut "running record not written first" '    save()
    for i, u in enumerate(sel, 1):' '    for i, u in enumerate(sel, 1):'
mut "running status read as done"    'if rec["status"] != "complete":' 'if False:'
mut "record hash not checked"        'if h != rec["deterministic_sha256"]:' 'if False:'
mut "verdict left out of hash"       '"verdict": rec["verdict"]}' '}'
mut "landing claim made"             '"landing_claim": "none"' '"landing_claim": "ok"'
mut "coverage always full"           '"partial" if (plan["unmapped"] or not_run) else "all-listed-units"' '"all-listed-units"'
mut "empty change set accepted"      '    if not ps:' '    if False:'
mut "empty table accepted"           '    if not rows:' '    if False:'
mut "duplicate manifest row accepted" '        if c[0] in man:' '        if False:'
mut "bad timeout seconds accepted"   'int(c[1]) <= 0:' 'int(c[1]) <= -1:'
# Measured equivalent, deliberately not listed: replacing `sorted(set(ps))` by `ps` changes nothing observable, because
# every output field is sorted or de-duplicated again later (covers, unmapped, units).
mut "units not sorted"               '    for u in sorted(units):' '    for u in units:'
mut "long not left out of smoke run" 'sel = (plan["smoke"] if a.set == "smoke" else plan["long"] if a.set == "long"' 'sel = (plan["smoke"] + plan["long"] if a.set == "smoke" else plan["long"] if a.set == "long"'
mut "not_run list dropped"           '        not_run = [{"path": e["path"], "reason": "outside --set %s" % a.set} for e in other]' '        not_run = []'
mut "git env not scrubbed"           'env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}' 'env = dict(os.environ)'
mut "EMPTY check exit 0"             '{"FAIL": 1, "BLIND": 2, "EMPTY": 3}[rec["verdict"]]' '0'
echo "RESULT: mutation failures=$fails"
[ "$fails" -eq 0 ]
