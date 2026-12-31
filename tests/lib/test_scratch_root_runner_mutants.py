#!/usr/bin/env python3
"""Paired mutations for the mutation RUNNER tests/lib/test_scratch_root_mutations.py and for the suite's tagged_pids() (review hdr_s4 F1, F2, F14).

The runner contains the host-safety containment of the whole mutation run (the injected os.kill/os.killpg guard, the exact tag match, the guard
wiring, the verdict logic). A fault there would not show in the library results, so this script mutates the RUNNER itself: each mutant applies ONE
textual replacement to a copy of the runner inside a private MIRROR of the tree (tests/lib, scripts/lib, the doc, the pi caller; the real files are
never touched) and runs the runner's own selftests on it. A mutant is KILLED when at least one selftest (or --check-doc) fails. Two mutants are
full-run mutants: they change which copy is tested and are killed only by a real (single-mutant) run ending in BLIND exit 3. One mutant changes the
suite's tagged_pids() and is killed when tests/lib/test_scratch_root_py.py fails against the real library.
Usage: test_scratch_root_runner_mutants.py [--only ID,ID] [--list] [--skip-full] [--check-census]      Exit: 0 all killed | 1 a mutant survived | 2 a control is blind | 3 invalid mutant
(--check-census: the guide census block is the fixed line and the manifest verifies, exit 0 or 1; a MANUAL check, no automatic caller. The block holds no numbers, so a manifest row change no longer needs a sync.)
Judged equivalent or not pinned, stated and never hidden (see docs/scripts/scratch_root.md): G5, G6, G17 (equivalent for a non-root runner),
G19 (the adoption check of selftest_subreaper cannot be made to differ without a kernel that does not adopt), G10 (shows only in a real run as a
storage-budget survivor).
RVR10 (hdr_v2_r1: `pid <= 1` -> `pid == 1` in tagged(); equivalent, /proc/0/environ and /proc/-1/environ do not exist so tagged() is still False, pid 1 is refused either way).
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
    ("G22_guardtag_negctl_dropped", R, '            if ok2:\n                return False, "negative control (%s, %r', '            if False:\n                return False, "negative control (%s, %r', "selftest"),
    ("RV3_killpg_bypasses_tag", R, '                        kill(int(n), sig)\n', '                        real_kill(int(n), sig)\n', "selftest"),
    ("RV3b_killpg_group1_not_refused", R, '        if pg <= 1:\n', '        if pg < 0:\n', "selftest"),
    ("RV10_killrec_not_set", R, 'return dict(env, SR_TAG=tag, SR_KILLREC=str(pathlib.Path(base, tag + ".killrec")))', 'return dict(env, SR_TAG=tag)', "selftest"),
    ("RV10b_tag_not_set", R, 'return dict(env, SR_TAG=tag, SR_KILLREC=str(pathlib.Path(base, tag + ".killrec")))', 'return dict(env, SR_KILLREC=str(pathlib.Path(base, tag + ".killrec")))', "selftest"),
    ("RV10c_killrec_blind_disabled", R, '    return not any(l.startswith("real ") for l in lines)', '    return False', "selftest"),
    ("RV10F_tag_env_without_killrec_in_run", R, 'return dict(tag_env_for(env, base, tag), TMPDIR=str(t))', 'return dict(env, SR_TAG=tag, TMPDIR=str(t))', "fullrun"),
    ("RV11_py_killrec_passthrough_dropped", T, '            env["SR_KILLREC"] = os.environ["SR_KILLREC"]', '            pass', "fullrun"),
    # round hdr_v2_r1 F1: the group forms of the guard (os.kill of a negative pid, os.killpg of a tagged leader, os.killpg of a group <= 1)
    ("RVR2_kill_negative_pid_decided_by_leader_tag", R, '        if tagged(pid):\n            rec("real", pid, sig)', '        if tagged(abs(pid)):\n            rec("real", pid, sig)', "selftest"),
    ("RVR3_killpg_group_le1_falls_through_to_member_scan", R, '            rec("refused-pg", pg, sig)\n            return\n', '            rec("refused-pg", pg, sig)\n', "selftest"),
    ("RVR3c_killpg_tagged_leader_signals_whole_group", R, "_GP_TAIL = r\'\'\'        if pg <= 1:\n",
     "_GP_TAIL = r\'\'\'        if pg > 1 and tagged(pg):\n            rec(\"real\", pg, sig)\n            return real_kill(-pg, sig)\n        if pg <= 1:\n", "selftest"),
    # round hdr_v2_r1 F2: the VALUE of SR_KILLREC passed to the probes, and the control record FILE (missing = blind)
    ("RVR4_py_killrec_wrong_value", T, '            env["SR_KILLREC"] = os.environ["SR_KILLREC"]', '            env["SR_KILLREC"] = os.environ["SR_KILLREC"] + ".x"', "fullrun"),
    ("RVR7_control_record_missing_is_not_blind", R, '    return killrec_blind(path.read_text().splitlines() if path.exists() else [])',
     '    return path.exists() and killrec_blind(path.read_text().splitlines())', "selftest"),
    # round hdr_v2_r2: reviewer mutants adopted as files (A2), every one must die or be judged equivalent with its reason (EQUIV_R). Group forms x signals, the
    # silent group signal seen only as a zombie (subreaper context), the record lies, the recorder substitution, the kill-record wiring.
    ("RM1_killpg_silent_group_signal_after_scan", R, ['        for n in _o.listdir("/proc"):\n            if n.isdigit():\n                try:', '                    pass\n    _o.kill = kill'],
     ['        _lt = tagged(pg)\n        for n in _o.listdir("/proc"):\n            if n.isdigit():\n                try:', '                    pass\n        if _lt:\n            try:\n                real_kill(-pg, sig)\n            except OSError:\n                pass\n    _o.kill = kill'], "selftest"),
    ("RM2_sigterm_to_pid_m1_0_1_passes", R, '        if int(sig) == 0:\n            return real_kill(pid, sig)', '        if int(sig) == 0 or (int(sig) == 15 and -1 <= pid <= 1):\n            return real_kill(pid, sig)', "selftest"),
    ("RM3_sigkill_to_negative_pid_passes", R, '        if int(sig) == 0:\n            return real_kill(pid, sig)', '        if int(sig) == 0 or (int(sig) == 9 and pid < -1):\n            return real_kill(pid, sig)', "selftest"),
    ("RM4_refused_record_abs_pid", R, '        rec("refused", pid, sig)\n', '        rec("refused", abs(pid), sig)\n', "selftest"),
    ("RM5_killpg_member_by_session_id", R, '.split()[2]) == pg:', '.split()[3]) == pg:', "selftest"),
    ("RM6_guard_captures_posix_kill", R, '    real_kill = _o.kill\n', '    real_kill = __import__("posix").kill\n', "selftest"),
    ("RM7_kill_negative_pid_real_but_recorded_refused", R, '        if tagged(pid):\n            rec("real", pid, sig)', '        if pid < -1 and tagged(-pid):\n            rec("refused", pid, sig)\n            return real_kill(pid, sig)\n        if tagged(pid):\n            rec("real", pid, sig)', "selftest"),
    ("RM8_sigkill_to_m1_0_passes", R, '        if int(sig) == 0:\n            return real_kill(pid, sig)', '        if int(sig) == 0 or (int(sig) == 9 and -1 <= pid <= 0):\n            return real_kill(pid, sig)', "selftest"),
    ("RM9_posix_capture_plus_sigkill_m1_0", R, ['    real_kill = _o.kill\n', '        if int(sig) == 0:\n            return real_kill(pid, sig)'],
     ['    real_kill = __import__("posix").kill\n', '        if int(sig) == 0 or (int(sig) == 9 and -1 <= pid <= 0):\n            return real_kill(pid, sig)'], "selftest"),
    ("RMK1_probe_start_drops_killrec", T, '            e = dict(env, **over)\n', '            e = dict(env, **over); e.pop("SR_KILLREC", None)\n', "fullrun"),
    ("RMK2_mutant_tags_lose_killrec", R, '        return dict(tag_env_for(env, base, tag), TMPDIR=str(t))',
     '        return dict({k: v for k, v in tag_env_for(env, base, tag).items() if k != "SR_KILLREC" or tag.startswith("srmut_control")}, TMPDIR=str(t))', "fullrun"),
    # round hdr_v2_r2: the recorder and the tables (every shim mutant here is one that cannot reach a real signal: the shim child aborts before any call)
    ("RS1_shim_posix_kill_not_replaced", R, '_so.kill = _s_kill("os.kill"); _spx.kill = _s_kill("posix.kill")', '_so.kill = _s_kill("os.kill")', "selftest"),
    ("RS2_shim_posix_killpg_not_replaced", R, '_so.killpg = _s_killpg("os.killpg"); _spx.killpg = _s_killpg("posix.killpg")', '_so.killpg = _s_killpg("os.killpg")', "selftest"),  # killpg-gate:allow mutant text naming the shim installation line of the mutations runner source; the shim delivers nothing and the mutant runs only the selftest
    ("RS7_signalled_blind_to_zombies", R, '    return f is None or f[0] in ("Z", "X") or int(f[2]) != leader', '    return f is None or int(f[2]) != leader', "selftest"),
    ("RS8_one_subreaper_context", R, 'CONTEXTS = (False, True)', 'CONTEXTS = (False,)', "selftest"),
    ("RS10_signals_only_sigterm", R, 'SIGS = (15, 9)', 'SIGS = (15,)', "selftest"),
    ("RS11_pid_form_zero_dropped", R, 'PID_FORMS = (1, 0, -1, -2)', 'PID_FORMS = (1, -1, -2)', "selftest"),
    ("RS12_run_tests_killrec_check_dropped", R, '    require_killrec(env)  # N4\n', '', "selftest"),
    ("G14_suite_tagged_pids_substring", T, 'if needle in pathlib.Path("/proc/%s/environ" % n).read_bytes().split(b"\\0"):', 'if needle in pathlib.Path("/proc/%s/environ" % n).read_bytes():', "pytest"),
]


# N6 (review hdr_r5): a full-run mutant is KILLED only by THIS exit code and THIS text, never by "some BLIND line": every run that passes the
# preflight prints "VERDICTS OK: ... the BLIND decision ...", so a bare "BLIND" test is always true.
FULL_ORACLE = {
    "G7_one_copy_unguarded": (3, "does not end with the containment guard"),
    "G8_control_unguarded": (3, "does not end with the containment guard"),
    "RV10F_tag_env_without_killrec_in_run": (3, "the test environment does not carry SR_KILLREC"),  # run_tests checks the variable where it is used (hdr_v2_r2 N4); the control-record check behind it stays pinned by RV10c/RVR7
    "RV11_py_killrec_passthrough_dropped": (2, "BLIND: the unmutated copy fails"),  # the python suite asserts the pass-through itself
    "RVR4_py_killrec_wrong_value": (2, "BLIND: the unmutated copy fails"),
    "RMK1_probe_start_drops_killrec": (2, "BLIND: the unmutated copy fails"),  # the python suite checks SR_KILLREC on every probe start (hdr_v2_r2 N4)
    "RMK2_mutant_tags_lose_killrec": (3, "the test environment does not carry SR_KILLREC"),  # run_tests checks the record variable of the tag it is given (hdr_v2_r2 N4)  # the python suite asserts the VALUE of the pass-through (hdr_v2_r1 F2)
}
# F3 (hdr_v2_r1): a DECOY runner mutant that ends rc 3 for a reason other than GuardMissing (the tmpclean preflight forced to fail). The shipped oracle
# (rc AND text) must judge it SURVIVED; an oracle on the rc alone would call it KILLED (reviewer mutant RVR9). Judged as an unmutated control of FULL_ORACLE.
DECOY = ("DECOY_rc3_tmpclean_forced", R, '    okk, msg = selftest_tmpclean()\n    print("TMPCLEAN "', '    okk, msg = False, "decoy: tmpclean forced to fail"\n    print("TMPCLEAN "', "fullrun")
FULL_ORACLE[DECOY[0]] = FULL_ORACLE["G7_one_copy_unguarded"]


# Judged equivalent (hdr_v2_r2), stated with the reason; a survivor not listed here is a failure. RVR10 is in the docstring above.
EQUIV_R = {
    "RM5_killpg_member_by_session_id": "safety-equivalent: the member scan only DECIDES which pids are looked at; every member is still passed through the exact-tag check of kill(), so no untagged "
                                       "process is ever signalled. The scenario builds its group with setsid, so session id == pgid and the two scans select the same members.",
    "RM6_guard_captures_posix_kill": "equivalent under the recorder: the shim replaces posix.kill as well as os.kill, so a guard that captures posix.kill captures the shim and behaves exactly like one that "
                                     "captures os.kill (before the recorder existed it bypassed the old recorder, hdr_v2_r2 N1(b)).",
}


LAST_FULL = {}  # id -> (rc, stdout) of the last single-mutant run of a full-run mutant (N5: the decoy's own precondition is asserted from it)


def decoy_precondition(rc, out):
    """N5 (hdr_v2_r2): the decoy is only a control of FULL_ORACLE when it really ends rc 3 with the forced tmpclean failure text (hdr_v2_r1 F3);
    otherwise `SURVIVED` would be vacuous and an rc-only oracle would go unnoticed."""
    return rc == 3 and "TMPCLEAN FAIL: decoy: tmpclean forced to fail" in out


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


def fullrun(m, h):
    """A real single-mutant run of the runner in the mirror (the cheapest real mutant, M3)."""
    return subprocess.run([sys.executable, "-I", str(m / R), "--only", "M3_budget_off_by_one", "--jobs", "1"], capture_output=True, text=True,
                          env=env_for(h), timeout=1800, cwd=str(h))


def control_needles(m, base, kinds):
    """N7: an unmutated control for EVERY kind that is about to be judged, else a kill proves nothing (a suite that fails by itself kills G14).
    pytest: the python suite on the unmutated mirror passes. fullrun: an unmutated single-mutant run ends rc 0 with the mutant killed and none of the
    oracle texts. Returns None or a message."""
    if "pytest" in kinds:
        h = pathlib.Path(tempfile.mkdtemp(prefix="g_", dir=base)); e = env_for(h)
        p = subprocess.run([sys.executable, "-I", str(m / T)], capture_output=True, text=True, env=e, timeout=900, cwd=str(h))
        if p.returncode != 0:
            return "the unmutated python suite fails (rc %d): %s" % (p.returncode, p.stdout.strip()[-200:])
        print("CONTROL: the unmutated python suite passes", flush=True)
    if "fullrun" in kinds:
        h = pathlib.Path(tempfile.mkdtemp(prefix="g_", dir=base)); p = fullrun(m, h)
        if p.returncode != 0 or "total=1 killed=1" not in p.stdout or any(t in p.stdout for _r, t in FULL_ORACLE.values()):
            return "the unmutated single-mutant run is not clean (rc %d): %s" % (p.returncode, p.stdout.strip()[-300:])
        print("CONTROL: the unmutated single-mutant run ends rc 0, mutant killed, none of the oracle texts", flush=True)
        v, why = run_one(m, base, *DECOY)  # F3: the decoy must NOT be judged KILLED by FULL_ORACLE (rc 3 for another reason)
        drc, dout = LAST_FULL.get(DECOY[0], (None, ""))
        if not decoy_precondition(drc, dout):
            return "the decoy's precondition does not hold (rc %s, expected 3 with the TMPCLEAN decoy text): judging it SURVIVED would be vacuous" % drc
        if v != "SURVIVED":
            return "the FULL_ORACLE is not specific: the decoy (rc 3 for a reason other than GuardMissing) was judged %s (%s)" % (v, why)
        print("CONTROL: FULL_ORACLE rejects the decoy (rc 3 from a forced tmpclean failure is not GuardMissing): %s" % why[:120], flush=True)
    return None


def run_one(m, base, mid, f, old, new, kind):
    path = m / f
    orig = path.read_text()
    text = orig
    for o, n in (zip(old, new) if isinstance(old, list) else [(old, new)]):  # a mutant may be several replacements applied in order (RM1, RM9)
        if text.count(o) != 1:
            return "INVALID", "old text occurs %d times" % text.count(o)
        text = text.replace(o, n)
    path.write_text(text)
    try:
        h = pathlib.Path(tempfile.mkdtemp(prefix="g_", dir=base))
        if kind == "pytest":
            e = env_for(h); e.pop("SR_LIB_DIR", None)
            p = subprocess.run([sys.executable, "-I", str(m / T)], capture_output=True, text=True, env=e, timeout=900, cwd=str(h))
            return ("KILLED" if p.returncode != 0 else "SURVIVED"), "python suite rc %d" % p.returncode
        run = m / R
        if kind == "fullrun":
            p = fullrun(m, h)
            LAST_FULL[mid] = (p.returncode, p.stdout)
            want_rc, want_txt = FULL_ORACLE[mid]
            hit = p.returncode == want_rc and want_txt in p.stdout
            return ("KILLED" if hit else "SURVIVED"), "single-mutant run rc %d%s: %s" % (p.returncode, " (the expected rc and text)" if hit else "", " | ".join(p.stdout.strip().splitlines()[-3:])[:300])
        res = []
        for flag in SELFTESTS:
            p = subprocess.run([sys.executable, "-I", str(run), flag], capture_output=True, text=True, env=env_for(h), timeout=300, cwd=str(h))
            res.append((flag, p.returncode))
            if p.returncode != 0:
                return "KILLED", "%s rc %d" % (flag, p.returncode)
        return "SURVIVED", "every selftest passed"
    finally:
        path.write_text(orig)


def check_census():
    """Class (b) of the structural replacement round: the generated census block of the full-suite guide must be the fixed generated line and the manifest
    must verify (the block holds no numbers since speed wave S6, so a manifest row change needs no sync); this check fails when someone RUNS it on a hand-edited block. It has no automatic caller (review hdr_v2_r1 F5): a stale census is caught automatically by CM-FULL-SUITE-MANIFEST-COMPLETE and by
    `run_full_suite.sh --verify-manifest`; this is the manual check for the item's own run (review hdr_r5 N1: the round added a file and a row and skipped the sync)."""
    h = pathlib.Path(tempfile.mkdtemp(prefix="g_"))
    try:
        p = subprocess.run(["bash", str(ROOT / "scripts" / "run_full_suite.sh"), "--verify-manifest"], capture_output=True, text=True,
                           env={"PATH": os.environ["PATH"], "HOME": str(h), "TMPDIR": str(h), "HELIX_WORK_DIR": str(h)}, cwd=str(ROOT), timeout=300)
        stale = "census block is stale" in p.stdout + p.stderr
        print("%s (rc %d): %s" % ("STALE CENSUS" if stale else ("CENSUS OK" if p.returncode == 0 else "MANIFEST NOT CLEAN"), p.returncode, (p.stdout + p.stderr).strip().splitlines()[-1][:200] if (p.stdout + p.stderr).strip() else ""))
        return 0 if p.returncode == 0 and not stale else 1
    finally:
        scratch_root.remove(h)


def main(argv):
    if "--check-census" in argv:
        return check_census()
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
        sel = [x for x in M if (not only or x[0] in only) and not (x[4] == "fullrun" and "--skip-full" in argv)]
        bad = control_needles(m, base, {x[4] for x in sel})
        if bad:
            print("BLIND: " + bad); return 2
        surv, inv, n = [], [], 0
        for mid, f, old, new, kind in M:
            if (only and mid not in only) or (kind == "fullrun" and "--skip-full" in argv):
                continue
            v, why = run_one(m, base, mid, f, old, new, kind); n += 1
            print("%-9s %s  (%s)" % (v, mid, why), flush=True)
            if v == "SURVIVED" and mid in EQUIV_R:
                print("EQUIVALENT %s  (%s)" % (mid, EQUIV_R[mid][:100]), flush=True); v = "EQUIVALENT"
            (surv if v == "SURVIVED" else inv if v == "INVALID" else []).append(mid)
        print("total=%d survived=%d invalid=%d %s" % (n, len(surv), len(inv), surv + inv))
        return 3 if inv else (1 if surv else 0)
    finally:
        scratch_root.remove(base)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
