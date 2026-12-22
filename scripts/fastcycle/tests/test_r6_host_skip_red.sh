#!/usr/bin/env bash
# test_r6_host_skip_red.sh -- regression + paired mutations for r6_host_skip.py (the r6 runner's host-skip classifier
# and its glue). Golden-true: a REAL survivor (a cell ran and passed, a failing/timed-out oracle, an open reason code, a
# baseline that differs, an uncovered cell) is SURVIVED. Golden-false: a mutant whose oracle cell printed its own
# closed-reason SKIP, with the unmutated replica skipping the same cell and no cell of that name run, is SKIPPED.
# Also: combined/glob cell tags, controls, the glue's messages, the exit-code decision, and a static check that the
# runner calls the glue. Needs python3 only; no host topology. docs/scripts/r6_host_skip.md.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HERE/r6_host_skip.py"
RUNNER="$HERE/test_fastcycle_r6_mutations.sh"
W="$(mktemp -d)"; trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "ok $*"; }
bad() { FAIL=$((FAIL+1)); echo "NOT ok $*"; }

cat > "$W/cases.py" <<'PYEOF'
import sys, importlib.util
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("m", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
W = "NOT ok [R8MATRIX] ok x closed-out"
T = "[reason=topology_unsupported]"
SK = "SKIP [R8MATRIX] ok x closed-out: env reopens fds " + T
SKH = "SKIP [R8MATRIX] ok x closed-out: x [reason=hardware_not_present]"
base = lambda out, rc=0: (lambda: (rc, out))
B = base(SK + "\n")
FL = "NOT ok [R12WALK-flink]"
cases = [
 # name, rc, out, want, baseline_fn, expected kind
 ("caught",            1, W + " detail\n", W, B, "CAUGHT"),
 ("caught-rc2",        2, W + " detail\n", W, B, "CAUGHT"),
 ("caught-timeout",    "TIMEOUT", W + " detail\n", W, B, "CAUGHT"),
 ("host-skip",         0, SK + "\nok other\n", W, B, "SKIPPED"),
 ("host-skip-hw",      0, SKH + "\n", W, base(SKH + "\n"), "SKIPPED"),
 ("real-survivor",     0, "ok [R8MATRIX] ok x closed-out\n", W, B, "SURVIVED"),
 ("hit-rc0",           0, W + "\n" + SK + "\n", W, B, "SURVIVED"),
 ("skip-no-reason",    0, "SKIP [R8MATRIX] ok x closed-out: x\n", W, base("SKIP [R8MATRIX] ok x closed-out: x\n"), "SURVIVED"),
 ("skip-open-reason",  0, "SKIP [R8MATRIX] ok x closed-out [reason=lazy]\n", W, base("SKIP [R8MATRIX] ok x closed-out [reason=lazy]\n"), "SURVIVED"),
 ("reason-credentials",0, "SKIP [R8MATRIX] ok x closed-out [reason=credentials_absent]\n", W, base("SKIP [R8MATRIX] ok x closed-out [reason=credentials_absent]\n"), "SURVIVED"),
 ("reason-geo",        0, "SKIP [R8MATRIX] ok x closed-out [reason=geo_restricted]\n", W, base("SKIP [R8MATRIX] ok x closed-out [reason=geo_restricted]\n"), "SURVIVED"),
 ("reason-trailing",   0, "SKIP [R8MATRIX] ok x closed-out: x [reason=topology_unsupported] more\n", W, base("SKIP [R8MATRIX] ok x closed-out: x [reason=topology_unsupported] more\n"), "SURVIVED"),
 ("skip-other-cell",   0, "SKIP [R8MATRIX] ok x closed-err " + T + "\n", W, base("SKIP [R8MATRIX] ok x closed-err " + T + "\n"), "SURVIVED"),
 ("cell-in-other-text",0, "SKIP [OTHER] mentions [R8MATRIX] ok x closed-out " + T + "\n", W, base("SKIP [OTHER] mentions [R8MATRIX] ok x closed-out " + T + "\n"), "SURVIVED"),
 ("skip-not-line-start",0, "x " + SK + "\n", W, base("x " + SK + "\n"), "SURVIVED"),
 ("lower-skip",        0, "skip [R8MATRIX] ok x closed-out " + T + "\n", W, base("skip [R8MATRIX] ok x closed-out " + T + "\n"), "SURVIVED"),
 ("SKIPPED-word",      0, "SKIPPED [R8MATRIX] ok x closed-out " + T + "\n", W, base("SKIPPED [R8MATRIX] ok x closed-out " + T + "\n"), "SURVIVED"),
 ("ran-and-skipped",   0, "ok [R8MATRIX] ok x closed-out: ran\n" + SK + "\n", W, B, "SURVIVED"),          # F2: a ran cell wins
 ("generic-want-ran",  0, "ok [R8MATRIX] a x b\nSKIP [R8MATRIX] c x d " + T + "\n", "NOT ok [R8MATRIX]", base("SKIP [R8MATRIX] c x d " + T + "\n"), "SURVIVED"),
 ("rc1-no-hit",        1, SK + "\n", W, B, "SURVIVED"),                                               # F6: other failure
 ("timeout-skip",      "TIMEOUT", SK + "\n", W, B, "SURVIVED"),                                       # F6
 ("no-baseline",       0, SK + "\n", W, None, "SURVIVED"),
 ("baseline-nonskip",  0, SK + "\n", W, base("ok [R8MATRIX] ok x closed-out\n"), "SURVIVED"),          # mutant caused its own skip
 ("baseline-differs",  0, SK + "\n", W, base("SKIP [R8MATRIX] ok x closed-err " + T + "\n"), "SURVIVED"),
 ("baseline-extra",    0, SK + "\n", W, base(SK + "\nSKIP [R8MATRIX] ok x closed-out: y " + T.replace("topology_unsupported", "hardware_not_present") + "\n"), "SURVIVED"),
 ("baseline-rc",       0, SK + "\n", W, base(SK + "\n", 1), "SURVIVED"),
 ("want-not-NOT-ok",   0, SK + "\n", "ok [R8MATRIX] ok x closed-out", B, "SURVIVED"),
 ("want-no-form",      0, "SKIP [X] y " + T + "\n", "plain", base("SKIP [X] y " + T + "\n"), "SURVIVED"),
 # combined / glob tags (F3)
 ("combined-slash",    0, "SKIP [R12WALK-f755/-f1777/-fmid] no uid " + T + "\n", "NOT ok [R12WALK-f1777]", base("SKIP [R12WALK-f755/-f1777/-fmid] no uid " + T + "\n"), "SKIPPED"),
 ("combined-first",    0, "SKIP [R12WALK-f755/-f1777/-fmid] no uid " + T + "\n", "NOT ok [R12WALK-f755]", base("SKIP [R12WALK-f755/-f1777/-fmid] no uid " + T + "\n"), "SKIPPED"),
 ("combined-spaced",   0, "SKIP [R14LOCK-preplant / R14LOCK-nohome] x " + T + "\n", "NOT ok [R14LOCK-nohome]", base("SKIP [R14LOCK-preplant / R14LOCK-nohome] x " + T + "\n"), "SKIPPED"),
 ("glob",              0, "SKIP [R14ACL-*] acl " + T + "\n", "NOT ok [R14ACL-deny]", base("SKIP [R14ACL-*] acl " + T + "\n"), "SKIPPED"),
 ("glob-miss",         0, "SKIP [R14ACL-*] acl " + T + "\n", "NOT ok [R14LOCK-deny]", base("SKIP [R14ACL-*] acl " + T + "\n"), "SURVIVED"),
 ("combined-miss",     0, "SKIP [R12WALK-f755/-f1777/-fmid] no uid " + T + "\n", "NOT ok [R12WALK-flink]", base("SKIP [R12WALK-f755/-f1777/-fmid] no uid " + T + "\n"), "SURVIVED"),
 ("flink",             0, "SKIP [R12WALK-flink] no subordinate uid -- not counted " + T + "\n", FL, base("SKIP [R12WALK-flink] no subordinate uid -- not counted " + T + "\n"), "SKIPPED"),
]
bads = []
for n, rc, out, want, bf, exp in cases:
    r = m.classify(rc, out, want, bf)
    if r[0] != exp: bads.append(n)
    if exp == "CAUGHT" and not (isinstance(r[1], str) and r[1].startswith(want)): bads.append(n + ":detail")
    if exp == "SKIPPED" and r[1] not in ("topology_unsupported", "hardware_not_present"): bads.append(n + ":reason")
    if exp == "SKIPPED" and n == "host-skip-hw" and r[1] != "hardware_not_present": bads.append(n + ":hw")
    if exp == "SKIPPED" and n == "host-skip" and r[1] != "topology_unsupported": bads.append(n + ":tu")
# controls
cc = [
 ("c-ok", 0, "ok [R8FDS] a\n", "ok [R8FDS]", "OK"),
 ("c-rc", 1, "ok [R8FDS] a\n", "ok [R8FDS]", "FAIL"),
 ("c-skip", 0, "SKIP [R12WALK-f755/-fmid] x " + T + "\n", "ok [R12WALK-fmid]", "SKIPPED"),
 ("c-skip-rc1", 1, "SKIP [R12WALK-f755/-fmid] x " + T + "\n", "ok [R12WALK-fmid]", "FAIL"),
 ("c-skip-open", 0, "SKIP [R14ACL-*] x [reason=lazy]\n", "ok [R14ACL-a]", "FAIL"),
 ("c-ran-other-line", 0, "NOT ok [R14ACL-a] x\nSKIP [R14ACL-*] x " + T + "\n", "ok [R14ACL-a]", "FAIL"),
 ("c-nothing", 0, "", "ok [R8FDS]", "FAIL"),
 ("c-pass-want", 0, "PASS: golden-bad-fp-mismatch\n", "PASS: golden-bad-fp-mismatch", "OK"),
]
for n, rc, out, want, exp in cc:
    if m.classify_control(rc, out, want) != exp: bads.append(n)
# glue
k, okv, msg = m.mutant_outcome("M1", "t.sh", W, 1, W + " d\n", B)
if not (k == "CAUGHT" and okv is True and msg.startswith("M1 CAUGHT by t.sh: ")): bads.append("glue-caught")
k, okv, msg = m.mutant_outcome("M1", "t.sh", W, 0, SK + "\n", B)
if not (k == "SKIPPED" and okv is None and msg.startswith("SKIPPED(host-topology: topology_unsupported) M1:") and "rc=0" in msg): bads.append("glue-skipped")
k, okv, msg = m.mutant_outcome("M1", "t.sh", W, 7, "x\n", B)
if not (k == "SURVIVED" and okv is False and "M1 SURVIVED t.sh (rc=7" in msg): bads.append("glue-survived")
k, okv, msg = m.control_outcome("c1", "t.sh", "ok [A]", 0, "SKIP [A] " + T + "\n")
if not (k == "SKIPPED" and okv is None and msg.startswith("SKIPPED(host-topology) c1:")): bads.append("glue-control-skip")
k, okv, msg = m.control_outcome("c1", "t.sh", "ok [A]", 0, "ok [A]\n")
if not (k == "OK" and okv is True): bads.append("glue-control-ok")
for args, exp in (((3, 0, 0), 0), ((3, 0, 2), 0), ((0, 0, 2), 77), ((0, 0, 0), 0), ((3, 1, 2), 1), ((0, 1, 5), 1)):
    if m.exit_code(*args) != exp: bads.append("exit%r" % (args,))
print("BADS=" + ",".join(bads))
PYEOF

run() { python3 -I "$W/cases.py" "$1" 2>&1 | sed -n 's/^BADS=//p;/Traceback/,$p' | head -5; }

if python3 -I "$HERE/r6_host_skip.py" | grep -q "closed reasons: topology_unsupported hardware_not_present"; then ok "[HS-load] the module loads and names the closed reason set"; else bad "[HS-load] module did not load"; fi
b="$(run "$SRC")"
[ -z "$b" ] && ok "[HS-golden] all classifier, control, glue and exit-code cases behave as specified" || bad "[HS-golden] misbehaved: $b"

# the runner really calls the glue (static: a runner that stopped using it would read as green here otherwise)
if python3 -I - "$RUNNER" <<'PYEOF'
import re, sys
s = open(sys.argv[1]).read()
need = ["from r6_host_skip import mutant_outcome as _mutant_outcome, control_outcome as _control_outcome, exit_code as _exit_code",
        "_mutant_outcome(mid, test, want, rc, out, _baseline)", "_control_outcome(cid, test, want, rc, out)",
        "_exit_code(passed, failed, host_skipped)", "sys.dont_write_bytecode = True", 'SUMMARY pass=%d fail=%d skip=%d']
miss = [n for n in need if n not in s]
sys.exit(1 if miss else 0)
PYEOF
then ok "[HS-glue] the runner imports and calls the classifier glue, exit decision, skip count in SUMMARY, no bytecode"; else bad "[HS-glue] runner does not call the glue"; fi

mut() { # id, python-regex-free sed expr, expected failing marker (substring of BADS)
  sed "$2" "$SRC" > "$W/m_$1.py"
  if cmp -s "$SRC" "$W/m_$1.py"; then bad "[HS-$1] mutation did not change the source"; return; fi
  local r; r="$(run "$W/m_$1.py")"
  case "$r" in *"$3"*) ok "[HS-$1] mutant caught ($3)";; *) bad "[HS-$1] SURVIVED (BADS='$r', wanted '$3')";; esac
}
mut M1  's/HOST_REASONS = ("topology_unsupported", "hardware_not_present")/HOST_REASONS = ("topology_unsupported", "hardware_not_present", "credentials_absent")/' "reason-credentials"
mut M2  's/HOST_REASONS = ("topology_unsupported", "hardware_not_present")/HOST_REASONS = ("topology_unsupported",)/' "host-skip-hw"
mut M3  's/\\s\*\$")/")/' "reason-trailing"
mut M4  's/if rc != 0 and hit:/if hit:/' "hit-rc0"
mut M5  's/    if rc != 0 or hit or baseline_fn is None:/    if hit or baseline_fn is None:/' "rc1-no-hit"
mut M6  's/ or baseline_fn is None:/:/' "Traceback"
mut M7  's/if brc != 0 or _skips(bout.splitlines(), wc) != sk:/if False:/' "baseline-nonskip"
mut M8  's/ or _skips(bout.splitlines(), wc) != sk:/:/' "baseline-differs"
mut M9  's/if not wc or _ran(lines, wc):/if not wc:/' "ran-and-skipped"
mut M10 's/    return "SKIPPED", sorted(x\[2\] for x in sk)\[0\]/    return "SKIPPED", "topology_unsupported"/' "host-skip-hw"
mut M11 's/if not l.startswith("SKIP "):/if "SKIP " not in l:/;s/parse_cell(l\[5:\])/parse_cell(l[l.index("SKIP ") + 5:])/' "skip-not-line-start"
mut M12 's/if not l.startswith("SKIP "):/if not l.upper().startswith("SKIP"):/' "lower-skip"
mut M13 's/        return "CAUGHT", hit\[0\]/        return "CAUGHT", None/' "Traceback"
mut M14 's/    if wrest and rest != wrest:/    if False:/' "skip-other-cell"
mut M15 's/    return any(fnmatch.fnmatchcase(w, n) for w in wnames for n in names)/    return True/' "glob-miss"
mut M16 's/parts\[0\].split("-", 1)\[0\] if/parts[0] if/' "combined-slash"
mut M17 's/        if p.startswith("-") and base:/        if False:/' "combined-slash"
mut M18 's/    return 77 if passed == 0 and skipped else 0/    return 0/' "exit"
mut M19 's/    if rc == 0 and wc and not _ran(lines, wc) and _skips(lines, wc):/    if wc and _skips(lines, wc):/' "c-skip-rc1"
mut M20 's/    return verdict, False, "%s SURVIVED/    return verdict, True, "%s SURVIVED/' "glue-survived"

mut M21 's/if rc != 0 and hit:/if rc == 1 and hit:/' "caught-rc2"
echo "SUMMARY pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
