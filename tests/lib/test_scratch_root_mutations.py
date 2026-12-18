#!/usr/bin/env python3
"""Paired mutations for scripts/lib/scratch_root.sh and scratch_root.py (reviews R3-3, R3-1..R3-8).

Each mutant applies EXACTLY ONE textual replacement to its OWN fixture copy of the library (never the real files): the helper
refuses a replacement whose old text does not occur exactly once and a mutant equal to the original. A mutant is KILLED when
tests/lib/test_scratch_root.sh or tests/lib/test_scratch_root_py.py (run with SR_LIB_DIR = the mutant copy) fails. The unmutated
copy runs first as the control needle and must pass. A fake HOME is passed to every child; nothing runs against the real home.
Usage: test_scratch_root_mutations.py [--only ID,ID] [--list]    Exit: 0 all killed | 1 a mutant survived | 2 BLIND (control fails)
"""
import os, pathlib, shutil, subprocess, sys

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
LIB = HERE.parents[1] / "scripts" / "lib"
sys.path.insert(0, str(LIB))
import scratch_root

SH, PY = "scratch_root.sh", "scratch_root.py"
# (id, file, old, new, what it guards)
# NOT a mutant, on purpose: widening the descendant walk to every process of the uid would make a surviving-or-killed run signal
# the operator's own session; the 'unrelated process is left alone' case guards that instead.
MUTANTS = [
    ("M3_budget_off_by_one", SH, 'if [ "$need" -gt $(( free - floor )) ]', 'if [ "$need" -ge $(( free - floor )) ]', "budget boundary"),
    ("M3b_budget_plus_one", SH, 'if [ "$need" -gt $(( free - floor )) ]', 'if [ "$(( need + 1 ))" -gt $(( free - floor )) ]', "budget boundary"),
    ("M5_repo_check_dropped", SH, '  under "$p" "$repo" && { echo "scratch_root: refused $p: inside the repository checkout" >&2; return 1; }\n', '', "repo location check"),
    ("M6_home_check_dropped", SH, '  under "$p" "$pwh" && { echo "scratch_root: refused $p: under the passwd home" >&2; return 1; }\n', '', "home location check (the R3-1 bug)"),
    ("M7_symlink_not_resolved", SH, 'p="$(realpath -m -- "$r")" || return 1', 'p="$r"', "symlink resolution"),
    ("M8_budget_check_removed", SH, 'if [ "$need" -gt $(( free - floor )) ]; then', 'if false; then', "budget check"),
    ("M9_tmp_not_refused", SH, '  under "$p" /tmp && { echo "scratch_root: refused $p: under /tmp" >&2; return 1; }\n', '', "/tmp refusal"),
    ("M10_declared_exemption_removed", SH, '  [ "$declared" = 1 ] && return 0\n', '', "declared work location exemption"),
    ("M11_copy_uses_tmpdir", SH, 'if [ "$mode" = scratch ]; then\n  t=', 'if true; then\n  t=', "copy mode never uses TMPDIR"),
    ("M12_conf_overrides_env", SH, 'if [ -z "${STORAGE_FLOOR_MIN_BYTES:-}" ] && [ -z "${STORAGE_FLOOR_PCT:-}" ]; then', 'if true; then', "environment floor wins"),
    ("M13_relative_root_accepted", SH, '    case "$r" in /*) ;; *) continue;; esac\n', '', "relative declared root refused"),
    ("M14_pct_ignored", SH, '[ -n "$fp" ] && export STORAGE_FLOOR_PCT="$fp"', ':', "config percentage"),
    ("M15_invented_default_floor", SH, 'floor="$(storage_floor_bytes "$base")"; frc=$?', 'floor="$(STORAGE_FLOOR_MIN_BYTES=${STORAGE_FLOOR_MIN_BYTES:-21474836480} storage_floor_bytes "$base")"; frc=$?', "no invented floor"),
    ("M16_volumes_ignored", SH, '  for r in ${roots[@]+"${roots[@]}"}; do', '  for r in ${roots[0]:-}; do', "HELIX_WORK_VOLUMES / FILE"),
    ("P1_signal_handlers_removed", PY, '            signal.signal(s, _on_signal)', '            pass', "signal cleanup"),
    ("P2_atexit_removed", PY, '        atexit.register(_cleanup_all)\n', '', "atexit cleanup"),
    ("P3_ownership_check_removed", PY, ' or r not in _made:', ':', "removal ownership guard"),
    ("P4_children_not_stopped", PY, 'def _cleanup_all():\n    _stop_descendants()\n', 'def _cleanup_all():\n', "descendants stopped"),
    ("P5_blind_mapped_to_1", PY, 'print("BLIND " + str(e), file=sys.stderr)\n        sys.exit(2)', 'print("BLIND " + str(e), file=sys.stderr)\n        sys.exit(1)', "BLIND exit code"),
    ("P6_copy_flag_dropped", PY, 'return _make(["--copy"], prefix, need_bytes)', 'return _make([], prefix, need_bytes)', "copy base"),
    ("P8_symlink_followed", PY, 'if os.path.islink(path) or not os.path.isdir(r)', 'if not os.path.isdir(r)', "removal does not follow links"),
]


def mutate(src, old, new):
    if src.count(old) != 1:
        raise SystemExit("mutation helper: old text occurs %d times (need exactly 1): %r" % (src.count(old), old[:70]))
    out = src.replace(old, new)
    if out == src:
        raise SystemExit("mutation helper: the mutant equals the original: %r" % old[:70])
    return out


def run_tests(libdir, env):
    rc = []
    for cmd in (["bash", str(HERE / "test_scratch_root.sh")], [sys.executable, "-I", str(HERE / "test_scratch_root_py.py")]):
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=600, env=dict(env, SR_LIB_DIR=str(libdir)))
        rc.append((p.returncode, [l for l in p.stdout.splitlines() if l.startswith("FAIL")][:2]))
    return rc


def main(argv):
    if "--list" in argv:
        print("\n".join(m[0] for m in MUTANTS)); return 0
    only = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
    base = scratch_root.make_or_exit("srmut_", 1 << 26)
    fake = pathlib.Path(base, "fakehome"); fake.mkdir()
    env = dict(os.environ, HOME=str(fake), TMPDIR=base)
    try:
        ctl = pathlib.Path(base, "control"); ctl.mkdir()
        for n in (SH, PY, "storage_budget.sh"):
            shutil.copy2(LIB / n, ctl / n)
        res = run_tests(ctl, env)
        print("CONTROL  shell rc=%d  python rc=%d" % (res[0][0], res[1][0]))
        if any(r[0] != 0 for r in res):
            print("BLIND: the unmutated copy fails; mutation results would mean nothing", res); return 2
        surv = []
        for mid, f, old, new, why in MUTANTS:
            if only and mid not in only:
                continue
            d = pathlib.Path(base, mid); d.mkdir()
            for n in (SH, PY, "storage_budget.sh"):
                shutil.copy2(LIB / n, d / n)
            (d / f).write_text(mutate((d / f).read_text(), old, new))
            res = run_tests(d, env)
            killed = any(r[0] != 0 for r in res)
            print("%-9s %s  (%s)" % ("KILLED" if killed else "SURVIVED", mid, why), flush=True)
            if not killed:
                surv.append(mid)
        print("survived=%d %s" % (len(surv), surv))
        return 1 if surv else 0
    finally:
        scratch_root.remove(base)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
