#!/usr/bin/env python3
"""Paired mutations for the mutation RUNNER tests/lib/test_scratch_root_mutations.py and for the suite's tagged_pids() (review hdr_s4 F1, F2, F14).

The runner contains the host-safety containment of the whole mutation run (the injected os.kill/os.killpg guard, the exact tag match, the guard
wiring, the verdict logic). A fault there would not show in the library results, so this script mutates the RUNNER itself: each mutant applies ONE
textual replacement to a copy of the runner inside a private MIRROR of the tree (tests/lib, scripts/lib, the doc, the pi caller; the real files are
never touched) and runs the runner's own selftests on it. A mutant is KILLED when at least one selftest (or --check-doc) fails. Two mutants are
full-run mutants: they change which copy is tested and are killed only by a real (single-mutant) run ending in BLIND exit 3. One mutant changes the
suite's tagged_pids() and is killed when tests/lib/test_scratch_root_py.py fails against the real library.
Usage: test_scratch_root_runner_mutants.py [--only ID,ID] [--list] [--skip-full]      Exit: 0 all killed | 1 a mutant survived | 3 invalid mutant
Judged equivalent or not pinned, stated and never hidden (see docs/scripts/scratch_root.md): G5, G6, G17 (equivalent for a non-root runner),
G19 (the adoption check of selftest_subreaper cannot be made to differ without a kernel that does not adopt), G10 (shows only in a real run as a
storage-budget survivor).
"""
import os, pathlib, shutil, subprocess, sys, tempfile

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "scripts" / "lib"))
import scratch_root

R = "tests/lib/test_scratch_root_mutations.py"
T = "tests/lib/test_scratch_root_py.py"
SELFTESTS = ("--selftest-serial", "--selftest-tmpclean", "--selftest-subreaper", "--selftest-sigkill", "--selftest-guardtag",
             "--selftest-guardwiring", "--selftest-verdicts", "--check-doc")
# (id, file, old, new, kind) kind: selftest | pytest | fullrun
M = [
    ("G1_tagged_always_true", R, '            return ("SR_TAG=" + tag).encode() in _p.Path("/proc/%d/environ" % pid).read_bytes().split(b"\\0")', '            return True', "selftest"),
    ("G2_tag_substring_match", R, '.read_bytes().split(b"\\0")\n        except OSError:\n            return False\n\n    def rec', '.read_bytes()\n        except OSError:\n            return False\n\n    def rec', "selftest"),
    ("G3_sigterm_passes_guard", R, '        if int(sig) == 0:\n            return real_kill(pid, sig)', '        if int(sig) in (0, 15):\n            return real_kill(pid, sig)', "selftest"),
    ("G4_refused_not_recorded", R, '        rec("refused", pid, sig)\n', '        pass\n', "selftest"),
    ("G7_one_copy_unguarded", R, '            prepare_copy(d)  # R3-1', '            for n in (SH, PY, SB):\n                shutil.copy2(LIB / n, d / n)  # R3-1', "fullrun"),
    ("G8_control_unguarded", R, '        prepare_copy(ctl)  # the control', '        for n in (SH, PY, SB):\n            shutil.copy2(LIB / n, ctl / n)  # the control', "fullrun"),
    ("G9_serial_without_rp5", R, 'SERIAL = {"RP5_walk_parent_tree", "D3_self_not_excluded", "N51_py_k_gt_0"}', 'SERIAL = {"D3_self_not_excluded", "N51_py_k_gt_0"}', "selftest"),
    ("G9b_check_serial_blind", R, '    need |= {"RP5_walk_parent_tree", "D3_self_not_excluded", "N51_py_k_gt_0"}\n', '', "selftest"),
    ("G11_negctl_check_disabled", R, '    if o_alive2:\n        return False, "negative control', '    if False:\n        return False, "negative control', "selftest"),
    ("G12_vacuity_check_disabled", R, '    if not refused:\n        return False, "guarded scenario is vacuous', '    if False:\n        return False, "guarded scenario is vacuous', "selftest"),
    ("G13_leftovers_ignored", R, '    return 3 if (invalid or left) else (1 if surv else 0)', '    return 3 if invalid else (1 if surv else 0)', "selftest"),
    ("G16_blind_check_disabled", R, '    return any(r[0] != 0 for r in res)', '    return False', "selftest"),
    ("G18_outsider_untagged_check_dropped", R, '    if not o_alive:\n        return False, "guarded scenario: the outsider was signalled"', '    if False:\n        return False, "guarded scenario: the outsider was signalled"', "selftest"),
    ("G20_run_tests_guard_check_dropped", R, '    require_guard(libdir)  # F1\n', '', "selftest"),
    ("G21_prepare_copy_without_guard", R, '    (d / PY).write_text(with_guard((d / PY).read_text()))  # appended before any mutation', '    pass  # appended before any mutation', "selftest"),
    ("G22_guardtag_negctl_dropped", R, '    if ok2:\n        return False, "negative control: a substring-matching guard', '    if False:\n        return False, "negative control: a substring-matching guard', "selftest"),
    ("G14_suite_tagged_pids_substring", T, 'if needle in pathlib.Path("/proc/%s/environ" % n).read_bytes().split(b"\\0"):', 'if needle in pathlib.Path("/proc/%s/environ" % n).read_bytes():', "pytest"),
]


def mirror(base):
    """A private copy of the files the runner reads, with the same relative layout; returns its root."""
    m = pathlib.Path(base, "mirror"); m.mkdir()
    for rel in ("tests/lib", "scripts/lib", "docs/scripts"):
        shutil.copytree(ROOT / rel, m / rel, ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
    (m / "tests/agents/pi").mkdir(parents=True)
    shutil.copy2(ROOT / "tests/agents/pi/test_pi_live_matrix_logic.sh", m / "tests/agents/pi/test_pi_live_matrix_logic.sh")
    return m


def env_for(h):
    return {"PATH": os.environ["PATH"], "HOME": str(h), "TMPDIR": str(h), "HELIX_WORK_DIR": str(h), "STORAGE_FLOOR_MIN_BYTES": "1024"}


def run_one(m, base, mid, f, old, new, kind):
    path = m / f
    orig = path.read_text()
    if orig.count(old) != 1:
        return "INVALID", "old text occurs %d times" % orig.count(old)
    path.write_text(orig.replace(old, new))
    try:
        h = pathlib.Path(tempfile.mkdtemp(prefix="g_", dir=base))
        if kind == "pytest":
            e = env_for(h); e.pop("SR_LIB_DIR", None)
            p = subprocess.run([sys.executable, "-I", str(m / T)], capture_output=True, text=True, env=e, timeout=900, cwd=str(h))
            return ("KILLED" if p.returncode != 0 else "SURVIVED"), "python suite rc %d" % p.returncode
        run = m / R
        if kind == "fullrun":
            p = subprocess.run([sys.executable, "-I", str(run), "--only", "M3_budget_off_by_one", "--jobs", "1"], capture_output=True, text=True,
                               env=env_for(h), timeout=1800, cwd=str(h))
            blind = p.returncode == 3 and "BLIND" in p.stdout
            return ("KILLED" if blind else "SURVIVED"), "single-mutant run rc %d%s: %s" % (p.returncode, " BLIND" if blind else "", " | ".join(p.stdout.strip().splitlines()[-3:])[:300])
        res = []
        for flag in SELFTESTS:
            p = subprocess.run([sys.executable, "-I", str(run), flag], capture_output=True, text=True, env=env_for(h), timeout=300, cwd=str(h))
            res.append((flag, p.returncode))
            if p.returncode != 0:
                return "KILLED", "%s rc %d" % (flag, p.returncode)
        return "SURVIVED", "every selftest passed"
    finally:
        path.write_text(orig)


def main(argv):
    if "--list" in argv:
        print("\n".join(x[0] for x in M)); return 0
    only = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
    base = scratch_root.make_or_exit("srrm_", 1 << 27)
    try:
        m = mirror(base)
        # control needle: the unmutated runner copy passes every selftest, else the kills below would mean nothing
        h = pathlib.Path(tempfile.mkdtemp(prefix="g_", dir=base))
        for flag in SELFTESTS:
            p = subprocess.run([sys.executable, "-I", str(m / R), flag], capture_output=True, text=True, env=env_for(h), timeout=300, cwd=str(h))
            if p.returncode != 0:
                print("BLIND: the unmutated runner fails %s (rc %d): %s" % (flag, p.returncode, p.stdout.strip()[-200:])); return 2
        print("CONTROL: the unmutated runner passes %d selftests" % len(SELFTESTS), flush=True)
        surv, inv, n = [], [], 0
        for mid, f, old, new, kind in M:
            if (only and mid not in only) or (kind == "fullrun" and "--skip-full" in argv):
                continue
            v, why = run_one(m, base, mid, f, old, new, kind); n += 1
            print("%-9s %s  (%s)" % (v, mid, why), flush=True)
            (surv if v == "SURVIVED" else inv if v == "INVALID" else []).append(mid)
        print("total=%d survived=%d invalid=%d %s" % (n, len(surv), len(inv), surv + inv))
        return 3 if inv else (1 if surv else 0)
    finally:
        scratch_root.remove(base)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
