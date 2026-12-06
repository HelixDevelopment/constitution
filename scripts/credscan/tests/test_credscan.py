#!/usr/bin/env python3
# Purpose     : exercise credscan.py and credscan_hook.py through their REAL CLI
#               invocation path, so a regression in either binary fails this suite
#               instead of passing against a stub.
# Usage       : test_credscan.py            (exit 0 = all cases pass, 1 = a case failed)
# Inputs      : the two tools alongside; synthetic credential-shaped values assembled at run time.
# Outputs     : one line per case plus the verdict; no credential value is ever printed.
# Side-effects: writes only under a mktemp directory.
# Cross-refs  : §11.4.289 (live invocation, no doubles), §11.4.10 (no secret is logged).
"""Test-first suite for credscan.py / credscan_hook.py (real CLI invocation path).
Synthetic credential-shaped values are assembled at runtime from pieces so this
file itself never contains a scannable token (and prints none)."""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():    # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)
import atexit
import json
import os
import random
import shutil
import string
import subprocess
import sys
import tempfile
import unittest

_SESSION = tempfile.mkdtemp(prefix="credscan_suite.")
tempfile.tempdir = _SESSION
def _onerr(fn, path, exc):
    try:
        os.chmod(os.path.dirname(path), 0o700)
        os.chmod(path, 0o700)
        fn(path)
    except OSError:
        pass
atexit.register(lambda: shutil.rmtree(_SESSION, onerror=_onerr))
HERE = os.path.dirname(os.path.abspath(__file__))
SCAN = os.path.join(HERE, "..", "credscan.py")
HOOK = os.path.join(HERE, "..", "credscan_hook.py")
R = random.Random(7)
def read_text(path):
    """Whole-file read through a context manager: the suite opens hundreds of fixtures and a leaked descriptor
    is a real fault in a test that also chmods and renames its own files."""
    with open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    """Whole-file write through a context manager (mode "w")."""
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def append(path, text):
    """Append through a context manager (mode "a")."""
    with open(path, "a", encoding="utf-8") as f:
        f.write(text)


def write_bytes(path, data):
    """Whole-file binary write through a context manager (mode "wb")."""
    with open(path, "wb") as f:
        f.write(data)


def load_json(path):
    """JSON load through a context manager."""
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def dump_json(obj, path):
    """JSON dump through a context manager."""
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f)


def rnd(n, alpha=string.ascii_letters + string.digits):
    return "".join(R.choice(alpha) for _ in range(n))
def fake(kind):
    if kind == "github":
        return "gh" + "p_" + rnd(36)
    if kind == "github_pat":
        return "github" + "_pat_" + rnd(82, string.ascii_letters + string.digits + "_")
    if kind == "gitlab":
        return "gl" + "pat-" + rnd(20, string.ascii_letters + string.digits + "_-")
    if kind == "sk":
        return "s" + "k-" + rnd(48)
    if kind == "jev":
        return "ab" + "c_" + rnd(100, string.ascii_letters + string.digits + "_-")
    if kind == "bearer":
        return "Bear" + "er " + rnd(40)
    if kind == "aws":
        return "AK" + "IA" + rnd(16, string.ascii_uppercase + string.digits)
    raise KeyError(kind)
def run(*a, stdin=None, env=None):
    e = dict(os.environ)
    e.update(env or {})
    return subprocess.run([sys.executable, "-I", *a], input=stdin, capture_output=True, text=True, env=e, check=False)

class Scan(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_t.")
        self.vals = []
    def w(self, name, lines):
        p = os.path.join(self.t, name)
        with open(p, "w") as f:
            f.write("\n".join(lines) + "\n")
        return p
    def scan(self, *extra):
        return run(SCAN, "scan", "--root", self.t, "--json", *extra)
    def assertNoValue(self, r):
        for v in self.vals:
            self.assertNotIn(v, r.stdout + r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_golden_good_each_class_counted(self):
        for kind, cls in [("github","github"),("github_pat","github"),("gitlab","gitlab"),("sk","sk"),("jev","jev_gateway"),("bearer","bearer"),("aws","aws")]:
            with self.subTest(kind=kind):
                v = fake(kind)
                self.vals.append(v)
                self.w(f"a_{kind}.jsonl", [f'{{"text": "out: {v} done"}}'])
                r = self.scan()
                self.assertEqual(r.returncode, 0, r.stderr)
                d = json.loads(r.stdout)
                total = sum(f["counts"].get(cls, 0) for f in d["files"] if f["path"].endswith(f"a_{kind}.jsonl"))
                self.assertEqual(total, 1, (kind, d))
                self.assertNoValue(r)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_golden_bad_placeholders_not_counted(self):
        self.w("ph.txt", ["token=gh" + "p_" + "x" * 36, "key=s" + "k-" + "x" * 40, "s" + "k-ant-your-key-here", "Bear" + "er " + "<token>", "gl" + "pat-" + "XXXXXXXXXXXXXXXXXXXX", "Bear" + "er " + "$TOKEN_VALUE_FROM_ENV_VAR_X"])
        d = json.loads(self.scan().stdout)
        self.assertEqual(sum(sum(f["counts"].values()) for f in d["files"]), 0, d)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_placeholder_word_inside_high_entropy_token_rejected(self):
        self.w("pw.txt", ["gh" + "p_" + rnd(20) + "example" + rnd(9)])
        self.assertEqual(json.loads(self.scan().stdout)["total"], 0)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_negative_control_clean_tree_zero(self):
        self.w("clean.txt", ["hello world", "ordinary text " + rnd(30)])
        d = json.loads(self.scan().stdout)
        self.assertEqual(d["total"], 0)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_control_needle_reported_and_failing_when_blind(self):
        self.w("c.txt", ["x"])
        d = json.loads(self.scan().stdout)
        self.assertTrue(d["control"]["positive_seen"] and d["control"]["negative_clean"])
        r = run(SCAN, "scan", "--root", self.t, "--json", env={"CREDSCAN_FAULT_BLIND": "1"})
        self.assertEqual(r.returncode, 3, "blind instrument must exit 3 (BLIND), not report clean")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_symlinked_dir_followed(self):
        real = tempfile.mkdtemp(prefix="credscan_real.")
        v = fake("github")
        self.vals.append(v)
        write(os.path.join(real, "s.jsonl"), v + "\n")
        os.symlink(real, os.path.join(self.t, "lnk"))
        d = json.loads(self.scan().stdout)
        self.assertEqual(d["total"], 1, d)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_output_never_contains_value_even_on_text_format(self):
        v = fake("sk")
        self.vals.append(v)
        self.w("t.txt", ["a " + v + " b"])
        r = run(SCAN, "scan", "--root", self.t)
        self.assertNoValue(r)
        self.assertIn("sk", r.stdout)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_mutation_probe_dedup_overlap(self):
        v = fake("github_pat")
        self.vals.append(v)
        self.w("o.txt", [v])
        d = json.loads(self.scan().stdout)
        self.assertEqual(d["total"], 1, "one token must not be double counted by overlapping classes")

class Ratchet(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_r.")
        self.b = os.path.join(self.t, "base.json")
        self.f = os.path.join(self.t, "x.txt")
    def put(self, n):
        write(self.f, "\n".join(fake("github") for _ in range(n)) + "\n")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_ratchet_pass_equal_fail_increase_pass_decrease_and_baseline_counts_only(self):
        self.put(2)
        self.assertEqual(run(SCAN, "baseline", "--root", self.t, "--baseline", self.b).returncode, 0)
        raw = read_text(self.b)
        for v in [item.strip() for item in read_text(self.f).splitlines()]:
            self.assertNotIn(v, raw)
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", self.b).returncode, 0)
        self.put(3)
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", self.b).returncode, 1)
        self.put(1)
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", self.b).returncode, 0)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_new_file_with_hits_fails_and_missing_baseline_is_error(self):
        self.put(1)
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", self.b).returncode, 2)
        run(SCAN, "baseline", "--root", self.t, "--baseline", self.b)
        write(os.path.join(self.t, "y.txt"), fake("sk") + "\n")
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", self.b).returncode, 1)

class Hook(unittest.TestCase):
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_userprompt_blocks_high_confidence(self):
        v = fake("github")
        r = run(HOOK, stdin=json.dumps({"hook_event_name": "UserPromptSubmit", "prompt": "use " + v}))
        self.assertEqual(r.returncode, 0)
        self.assertNotIn(v, r.stdout + r.stderr)
        self.assertEqual(json.loads(r.stdout)["decision"], "block")
    # oracle: SPECIFIED (a UserPromptSubmit payload with the plain prompt 'hello' (no credential-shaped text); the specified outcome is exit 0 and empty stdout)
    def test_userprompt_clean_silent(self):
        r = run(HOOK, stdin=json.dumps({"hook_event_name": "UserPromptSubmit", "prompt": "hello"}))
        self.assertEqual((r.returncode, r.stdout.strip()), (0, ""))
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_posttool_warns_with_counts_only(self):
        v = fake("gitlab")
        r = run(HOOK, stdin=json.dumps({"hook_event_name": "PostToolUse", "tool_name": "Bash", "tool_response": {"stdout": v}}))
        self.assertNotIn(v, r.stdout + r.stderr)
        o = json.loads(r.stdout)["hookSpecificOutput"]
        self.assertEqual(o["hookEventName"], "PostToolUse")
        self.assertIn("gitlab", o["additionalContext"])
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_warn_mode_never_blocks_prompt(self):
        v = fake("github")
        r = run(HOOK, stdin=json.dumps({"hook_event_name": "UserPromptSubmit", "prompt": v}), env={"CREDSCAN_HOOK_MODE": "warn"})
        self.assertNotEqual(json.loads(r.stdout).get("decision"), "block")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_malformed_input_fails_open_exit0(self):
        r = run(HOOK, stdin="not json")
        self.assertEqual(r.returncode, 0)


class Honesty(unittest.TestCase):
    """A zero must mean "looked and found nothing", never "could not look" (section 11.4.273)."""
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_h.")
    # oracle: SPECIFIED (a root path that does not exist; the specified outcome is exit 2 and the message 'does not exist'; no credential-shaped input is involved)
    def test_missing_root_is_a_usage_error_not_a_clean_zero(self):
        r = run(SCAN, "scan", "--root", os.path.join(self.t, "does-not-exist"))
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("does not exist", r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_check_with_missing_root_is_error_even_with_a_valid_baseline(self):
        b = os.path.join(self.t, "b.json")
        self.assertEqual(run(SCAN, "baseline", "--root", self.t, "--baseline", b).returncode, 0)
        r = run(SCAN, "check", "--root", os.path.join(self.t, "gone"), "--baseline", b)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_files_that_could_not_be_scanned_are_counted_and_reported(self):
        write_bytes(os.path.join(self.t, "bin.dat"), b"\0\1\2" + b"x" * 100)
        big = os.path.join(self.t, "big.txt")
        write(big, "y" * 5000)
        unreadable = os.path.join(self.t, "locked.txt")
        write(unreadable, "z\n")
        os.chmod(unreadable, 0)
        try:
            r = run(SCAN, "scan", "--root", self.t, "--json", env={"CREDSCAN_MAX_BYTES": "1000"})
        finally:
            os.chmod(unreadable, 0o600)
        self.assertEqual(r.returncode, 0, r.stderr)
        sk = json.loads(r.stdout)["skipped"]
        self.assertEqual((sk["binary"], sk["oversize"], sk["unreadable"]), (1, 1, 1), sk)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_text_output_and_check_mention_skipped(self):
        write_bytes(os.path.join(self.t, "bin.dat"), b"\0" * 10)
        self.assertIn("SKIPPED\t", run(SCAN, "scan", "--root", self.t).stdout)
        b = os.path.join(self.t, "b.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", b)
        self.assertIn("skipped", run(SCAN, "check", "--root", self.t, "--baseline", b).stdout)

class StatusFile(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_s.")
        self.b = os.path.join(self.t, "base.json")
        self.st = os.path.join(self.t, "status.json")
        self.f = os.path.join(self.t, "x.txt")
    def read(self):
        return load_json(self.st)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_check_writes_counts_only_status_0600_ok_and_violation(self):
        v = fake("github")
        write(self.f, v + "\n")
        run(SCAN, "baseline", "--root", self.t, "--baseline", self.b)
        r = run(SCAN, "check", "--root", self.t, "--baseline", self.b, "--status-file", self.st)
        self.assertEqual(r.returncode, 0)
        d = self.read()
        self.assertEqual((d["exit"], d["violations"], d["state"]), (0, 0, "ok"))
        self.assertEqual(oct(os.stat(self.st).st_mode & 0o777), "0o600")
        append(self.f, fake("github") + "\n")
        r = run(SCAN, "check", "--root", self.t, "--baseline", self.b, "--status-file", self.st)
        self.assertEqual(r.returncode, 1)
        d = self.read()
        self.assertEqual((d["exit"], d["violations"], d["state"]), (1, 1, "ratchet_violated"))
        self.assertNotIn(v, read_text(self.st))
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_status_records_missing_baseline_and_blind(self):
        write(self.f, "hello\n")
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", self.b, "--status-file", self.st).returncode, 2)
        self.assertEqual(self.read()["state"], "baseline_missing")
        run(SCAN, "baseline", "--root", self.t, "--baseline", self.b)
        r = run(SCAN, "check", "--root", self.t, "--baseline", self.b, "--status-file", self.st, env={"CREDSCAN_FAULT_BLIND": "1"})
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.read()["state"], "blind")

class TimerWrapper(unittest.TestCase):
    """The unit's ExecStart: lock + env + check. Real invocation path, real files."""
    WRAP = os.path.join(HERE, "..", "credscan_check_timer.sh")
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_w.")
        self.state = os.path.join(self.t, "state")
        self.root = os.path.join(self.t, "root")
        os.mkdir(self.root)
        write(os.path.join(self.root, "a.txt"), "nothing\n")
        self.env = {"CREDSCAN_STATE_DIR": self.state, "CREDSCAN_ROOTS": self.root}
    def wrap(self, **extra):
        e = dict(os.environ)
        e.update(self.env)
        e.update(extra)
        return subprocess.run(["bash", self.WRAP], capture_output=True, text=True, env=e, check=False)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_refuses_without_baseline_and_never_creates_one(self):
        r = self.wrap()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.state, "baseline.json")), "an unattended run must not silently accept the current exposure")
        self.assertEqual(load_json(os.path.join(self.state, "status.json"))["state"], "baseline_missing")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_ok_then_violation_exit_codes_and_status(self):
        os.makedirs(self.state, mode=0o700)
        self.assertEqual(run(SCAN, "baseline", "--root", self.root, "--baseline", os.path.join(self.state, "baseline.json")).returncode, 0)
        self.assertEqual(self.wrap().returncode, 0)
        v = fake("sk")
        write(os.path.join(self.root, "leak.txt"), v + "\n")
        r = self.wrap()
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertNotIn(v, r.stdout + r.stderr + read_text(os.path.join(self.state, "status.json")))
        self.assertEqual(load_json(os.path.join(self.state, "status.json"))["state"], "ratchet_violated")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_overlapping_run_is_skipped_not_failed(self):
        import fcntl
        os.makedirs(self.state, mode=0o700)
        run(SCAN, "baseline", "--root", self.root, "--baseline", os.path.join(self.state, "baseline.json"))
        fh = open(os.path.join(self.state, "lock"), "w")  # noqa: SIM115 - the handle holds the flock across self.wrap() and is closed in the finally
        fcntl.flock(fh, fcntl.LOCK_EX)
        try:
            r = self.wrap()
        finally:
            fh.close()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("already running", r.stdout + r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_state_dir_is_0700(self):
        self.wrap()
        self.assertEqual(oct(os.stat(self.state).st_mode & 0o777), "0o700")

class Units(unittest.TestCase):
    D = os.path.join(HERE, "..", "systemd")
    def read(self, n):
        return read_text(os.path.join(self.D, n))
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_service_is_low_priority_and_bounded(self):
        s = self.read("credscan-check.service")
        for need in ("Nice=19", "IOSchedulingClass=idle", "CPUSchedulingPolicy=idle", "MemoryMax=", "TimeoutStartSec=", "Type=oneshot", "ExecStart="):
            self.assertIn(need, s)
        self.assertNotIn("settings.json", s)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_timer_is_thirty_minutes(self):
        t = self.read("credscan-check.timer")
        self.assertIn("OnUnitActiveSec=30min", t)
        self.assertIn("OnBootSec=", t)
        self.assertIn("WantedBy=timers.target", t)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_installer_dry_run_prints_plan_and_changes_nothing(self):
        home = tempfile.mkdtemp(prefix="credscan_home.")
        r = subprocess.run(["bash", os.path.join(HERE, "..", "install_timer.sh"), "--dry-run"], capture_output=True, text=True, env=dict(os.environ, HOME=home), check=False)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("credscan-check.timer", r.stdout)
        self.assertEqual(os.listdir(home), [], "dry-run must not write anything")

class Round2(unittest.TestCase):
    """Findings of independent review round 1."""
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_r2.")
        self.b = os.path.join(self.t, "b.json")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_B1_unreadable_directory_is_counted_not_silent(self):
        root = os.path.join(self.t, "root")
        os.makedirs(os.path.join(root, "locked"))
        write(os.path.join(root, "locked", "x.txt"), fake("github") + "\n")
        os.chmod(os.path.join(root, "locked"), 0)
        try:
            r = run(SCAN, "scan", "--root", root, "--json")
        finally:
            os.chmod(os.path.join(root, "locked"), 0o700)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertGreaterEqual(json.loads(r.stdout)["skipped"]["unreadable"], 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_B1_unreadable_root_is_counted(self):
        root = os.path.join(self.t, "root")
        os.makedirs(root)
        os.chmod(root, 0)
        try:
            r = run(SCAN, "scan", "--root", root, "--json")
        finally:
            os.chmod(root, 0o700)
        self.assertGreaterEqual(json.loads(r.stdout)["skipped"]["unreadable"], 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_B2_crash_is_not_exit_1_and_status_is_not_stale(self):
        root = os.path.join(self.t, "root")
        os.makedirs(root)
        write(os.path.join(root, "a.txt"), fake("sk") + "\n")
        st = os.path.join(self.t, "st.json")
        dump_json({"state": "ok", "exit": 0}, st)
        dump_json({"schema": 1, "files": []}, self.b)   # wrong shape: list
        r = run(SCAN, "check", "--root", root, "--baseline", self.b, "--status-file", st)
        self.assertNotEqual(r.returncode, 1, r.stderr)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(load_json(st)["state"], "baseline_invalid")
    # oracle: SPECIFIED (an empty temp root plus the CREDSCAN_FAULT_CRASH test hook; the specified exit code 4 and status-file state 'error' are hand-stated, no credential-shaped input is involved)
    def test_B2_unexpected_exception_exits_4_and_writes_error_status(self):
        root = os.path.join(self.t, "root")
        os.makedirs(root)
        st = os.path.join(self.t, "st.json")
        dump_json({"state": "ok"}, st)
        run(SCAN, "baseline", "--root", root, "--baseline", self.b)
        r = run(SCAN, "check", "--root", root, "--baseline", self.b, "--status-file", st, env={"CREDSCAN_FAULT_CRASH": "1"})
        self.assertEqual(r.returncode, 4)
        self.assertEqual(load_json(st)["state"], "error")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I1_control_needle_covers_every_class_and_the_file_path(self):
        for cls in ("github", "gitlab", "sk", "aws", "pem", "jev_gateway", "bearer", "file_path"):
            r = run(SCAN, "scan", "--root", self.t, env={"CREDSCAN_FAULT_BLIND_CLASS": cls})
            self.assertEqual(r.returncode, 3, (cls, r.stdout, r.stderr))
        self.assertEqual(run(SCAN, "scan", "--root", self.t).returncode, 0)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I1_pem_header_is_counted(self):
        f = os.path.join(self.t, "k.txt")
        write(f, "-----BEGIN " + "RSA PRIVATE KEY-----\n")
        self.assertEqual(json.loads(run(SCAN, "scan", "--root", f, "--json").stdout)["total"], 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I2_fifo_does_not_hang_and_is_counted(self):
        root = os.path.join(self.t, "root")
        os.makedirs(root)
        os.mkfifo(os.path.join(root, "pipe"))
        try:
            r = subprocess.run([sys.executable, "-I", SCAN, "scan", "--root", root, "--json"], capture_output=True, text=True, timeout=20, check=False)
        except subprocess.TimeoutExpired:
            self.fail("scan hung on a FIFO")
        self.assertEqual(json.loads(r.stdout)["skipped"]["special"], 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I5_baseline_mode_0600(self):
        run(SCAN, "baseline", "--root", self.t, "--baseline", self.b)
        self.assertEqual(oct(os.stat(self.b).st_mode & 0o777), "0o600")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I5_symlink_loop_terminates_and_counts_once(self):
        root = os.path.join(self.t, "root")
        os.makedirs(root)
        write(os.path.join(root, "a.txt"), fake("github") + "\n")
        os.symlink(root, os.path.join(root, "loop"))
        r = subprocess.run([sys.executable, "-I", SCAN, "scan", "--root", root, "--json"], capture_output=True, text=True, timeout=20, check=False)
        self.assertEqual(json.loads(r.stdout)["total"], 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I5_status_contains_skipped(self):
        st = os.path.join(self.t, "st.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", self.b)
        run(SCAN, "check", "--root", self.t, "--baseline", self.b, "--status-file", st)
        self.assertIn("skipped", load_json(st))
    # oracle: SPECIFIED (hand-stated: with CREDSCAN_MAX_BYTES=1 the real file-reading path cannot see the control needle, so exit 3 BLIND and no clean zero is required; unconstrained run exits 0)
    def test_I5_blind_needle_is_real_not_only_injected(self):
        # A REAL blind instrument (no fault-injection env): a 1-byte ceiling makes scan_file skip the
        # control needle file as oversize, so the same-path control cannot see its positive.
        write(os.path.join(self.t, "a.txt"), "clean line\n")
        blind = run(SCAN, "scan", "--root", self.t, "--json", env={"CREDSCAN_MAX_BYTES": "1"})
        self.assertEqual(blind.returncode, 3, "blind instrument must exit 3 (BLIND), never a clean zero: " + blind.stderr)
        self.assertIn("BLIND", blind.stderr)
        self.assertNotIn('"total": 0', blind.stdout)
        # golden-FALSE: unconstrained instrument sees its needle and reports normally
        ok = run(SCAN, "scan", "--root", self.t, "--json")
        self.assertEqual(ok.returncode, 0, ok.stderr)
        d = json.loads(ok.stdout)
        self.assertTrue(d["control"]["positive_seen"] and d["control"]["file_path_seen"])
        self.assertEqual(d["total"], 0)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I6_baseline_creates_missing_parent_dir_0700(self):
        b = os.path.join(self.t, "newdir", "sub", "b.json")
        r = run(SCAN, "baseline", "--root", self.t, "--baseline", b)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(oct(os.stat(os.path.dirname(b)).st_mode & 0o777), "0o700")

class WrapperRound2(unittest.TestCase):
    WRAP = os.path.join(HERE, "..", "credscan_check_timer.sh")
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_w2.")
        self.state = os.path.join(self.t, "state")
        self.root = os.path.join(self.t, "root")
        os.mkdir(self.root)
        write(os.path.join(self.root, "a"), "x\n")
    def wrap(self, env=None, drop=()):
        e = dict(os.environ)
        e.update({"CREDSCAN_STATE_DIR": self.state, "CREDSCAN_ROOTS": self.root})
        e.update(env or {})
        for k in drop:
            e.pop(k, None)
        return subprocess.run(["bash", self.WRAP], capture_output=True, text=True, env=e, check=False)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I3_missing_flock_is_error_not_skip(self):
        bindir = os.path.join(self.t, "bin")
        os.mkdir(bindir)
        for tool in ("bash", "python3", "dirname", "mkdir", "chmod", "timeout", "nice", "ionice", "mv", "printf", "date"):
            src = subprocess.run(["bash", "-c", "command -v " + tool], capture_output=True, text=True, check=False).stdout.strip()
            if src:
                os.symlink(src, os.path.join(bindir, tool))
        r = self.wrap(env={"PATH": bindir})
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertNotIn("already running", r.stdout + r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I7_unset_home_without_state_dir_is_exit_2(self):
        r = self.wrap(drop=("HOME", "CREDSCAN_STATE_DIR"))
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_B2_wrapper_marks_running_before_scan(self):
        # a stale "ok" must not survive a killed run: the wrapper writes state=running first
        os.makedirs(self.state, mode=0o700)
        dump_json({"state": "ok", "exit": 0}, os.path.join(self.state, "status.json"))
        self.wrap()   # no baseline -> scan refuses; status must be replaced either way
        self.assertNotEqual(load_json(os.path.join(self.state, "status.json"))["state"], "ok")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_minor_timeout_status_has_time(self):
        os.makedirs(self.state, mode=0o700)
        run(SCAN, "baseline", "--root", self.root, "--baseline", os.path.join(self.state, "baseline.json"))
        bindir = os.path.join(self.t, "slow")
        os.makedirs(bindir)
        write(os.path.join(bindir, "python3"), "#!/bin/sh\nexec sleep 30\n")
        os.chmod(os.path.join(bindir, "python3"), 0o755)
        self.wrap(env={"CREDSCAN_TIMEOUT": "1", "PATH": bindir + ":" + os.environ["PATH"]})
        d = load_json(os.path.join(self.state, "status.json"))
        self.assertEqual(d["state"], "timeout")
        self.assertIn("time", d)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_minor_seed_baseline_is_validated(self):
        home = tempfile.mkdtemp(prefix="credscan_h2.")
        bad = os.path.join(home, "bad.json")
        write(bad, "{}")
        r = subprocess.run(["bash", os.path.join(HERE, "..", "install_timer.sh"), "--seed-baseline", bad],
                           capture_output=True, text=True,
                           env=dict(os.environ, HOME=home, CREDSCAN_STATE_DIR=os.path.join(home, "st")), check=False)
        self.assertNotEqual(r.returncode, 0)
        self.assertFalse(os.path.exists(os.path.join(home, "st", "baseline.json")))
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_I4_no_consumer_path_in_hub_units(self):
        for n in ("credscan-check.service", "credscan-check.timer"):
            t = read_text(os.path.join(HERE, "..", "systemd", n))
            self.assertNotIn("catalogizer", t)
            self.assertNotIn("Persistent=", t)

class Round3(unittest.TestCase):
    """Findings of independent review round 2."""
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_r3.")
        self.b = os.path.join(self.t, "b.json")
        self.st = os.path.join(self.t, "st.json")
        self.root = os.path.join(self.t, "root")
        os.makedirs(self.root)
        write(os.path.join(self.root, "a"), "x\n")
        run(SCAN, "baseline", "--root", self.root, "--baseline", self.b)
    def state(self):
        return load_json(self.st)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_B1_unreadable_root_is_partial_not_ok(self):
        os.chmod(self.root, 0)
        try:
            r = run(SCAN, "check", "--root", self.root, "--baseline", self.b, "--status-file", self.st)
        finally:
            os.chmod(self.root, 0o700)
        self.assertEqual(r.returncode, 5, r.stdout + r.stderr)
        self.assertEqual(self.state()["state"], "partial")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_B1_unreadable_subdir_is_partial(self):
        d = os.path.join(self.root, "locked")
        os.makedirs(d)
        os.chmod(d, 0)
        try:
            r = run(SCAN, "check", "--root", self.root, "--baseline", self.b, "--status-file", self.st)
        finally:
            os.chmod(d, 0o700)
        self.assertEqual(r.returncode, 5)
        self.assertEqual(self.state()["state"], "partial")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_B1_dangling_symlink_is_not_a_false_refusal(self):
        os.symlink(os.path.join(self.t, "nonexistent"), os.path.join(self.root, "dangling"))
        r = run(SCAN, "check", "--root", self.root, "--baseline", self.b, "--status-file", self.st)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.state()["state"], "ok")
        self.assertEqual(self.state()["skipped"]["dangling"], 1)
        self.assertEqual(self.state()["skipped"]["unreadable"], 0)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_minor_status_file_equals_form_on_crash(self):
        dump_json({"state": "ok", "exit": 0}, self.st)
        r = run(SCAN, "check", "--root", self.root, "--baseline", self.b, "--status-file=" + self.st, env={"CREDSCAN_FAULT_CRASH": "1"})
        self.assertEqual(r.returncode, 4)
        self.assertEqual(self.state()["state"], "error")
    # oracle: INVARIANT (worst-case buffer product stays under the stated memory bound)
    def test_I1_streaming_buffers_bounded_by_unit_memory(self):
        out = subprocess.run([sys.executable, "-I", "-c", "import sys;sys.path.insert(0,{!r});import credscan;print(credscan.CHUNK, credscan.MAX_UNBROKEN)".format(os.path.join(HERE, ".."))],
                             capture_output=True, text=True, check=False).stdout.split()
        chunk, unbroken = int(out[0]), int(out[1])
        # worst-case working set ~ (carry + chunk) * a few copies must stay far below MemoryMax=1G
        self.assertLessEqual((chunk + unbroken) * 5, 512 * 1024 * 1024)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_minor_baseline_mode_0600_under_any_umask(self):
        e = dict(os.environ)
        p = os.path.join(self.t, "nb.json")
        subprocess.run(["bash", "-c", "umask 000; exec \"$0\" -I \"$1\" baseline --root \"$2\" --baseline \"$3\"", sys.executable, SCAN, self.root, p], env=e, capture_output=True, check=False)
        self.assertEqual(os.stat(p).st_mode & 0o777, 0o600)

class WrapperRound3(unittest.TestCase):
    WRAP = WrapperRound2.WRAP
    wrap = WrapperRound2.wrap
    def fake_python(self, body):
        bindir = os.path.join(self.t, "fbin")
        os.makedirs(bindir, exist_ok=True)
        p = os.path.join(bindir, "python3")
        write(p, "#!/bin/sh\n" + body + "\n")
        os.chmod(p, 0o755)
        return bindir
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_w3.")
        self.state = os.path.join(self.t, "state")
        os.makedirs(self.state, mode=0o700)
        self.root = os.path.join(self.t, "root")
        os.mkdir(self.root)
        write(os.path.join(self.root, "a"), "x\n")
        run(SCAN, "baseline", "--root", self.root, "--baseline", os.path.join(self.state, "baseline.json"))
    def status(self):
        return load_json(os.path.join(self.state, "status.json"))
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_killed_run_is_not_left_running(self):
        fb = self.fake_python("kill -9 $$")
        r = self.wrap(env={"PATH": fb + ":" + os.environ["PATH"]})
        self.assertEqual(r.returncode, 137, r.stdout + r.stderr)
        self.assertEqual(self.status()["state"], "killed")
        self.assertEqual(self.status()["exit"], 137)
    # oracle: SPECIFIED (a fake python on PATH that exits 1 stands in for an engine import failure; the specified outcome is a status file with state 'error' instead of a stale 'running'; no credential-shaped input is involved)
    def test_engine_import_failure_exit1_is_not_left_running(self):
        fb = self.fake_python("exit 1")
        self.wrap(env={"PATH": fb + ":" + os.environ["PATH"]})
        self.assertEqual(self.status()["state"], "error")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_running_marker_is_written_before_the_scan(self):
        fb = self.fake_python('cat "$CREDSCAN_STATE_DIR/status.json" > "$CREDSCAN_STATE_DIR/seen.json"; exit 0')
        self.wrap(env={"PATH": fb + ":" + os.environ["PATH"]})
        self.assertEqual(load_json(os.path.join(self.state, "seen.json"))["state"], "running")

class Round4(unittest.TestCase):
    """Throughput/oversize/cache findings of review round 3."""
    def setUp(self):
        self.t = tempfile.mkdtemp(prefix="credscan_r4.")
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_big_file_is_streamed_not_skipped_and_boundary_token_found(self):
        v1, v2 = fake("github"), fake("sk")
        p = os.path.join(self.t, "big.jsonl")
        with open(p, "w") as f:
            line = "x" * 1023 + "\n"
            f.writelines(line for i in range(8 * 1024 - 1))          # ~8 MiB, then an odd-length line so the chunk cut falls mid-line
            f.write("y" * 500 + " pre " + v1 + " post\n")
            f.writelines(line for i in range(12 * 1024))
            f.write(v2)              # last line has NO trailing newline
        r = run(SCAN, "scan", "--root", self.t, "--json")
        d = json.loads(r.stdout)
        self.assertEqual(d["total"], 2, d.get("skipped"))
        self.assertEqual(d["skipped"]["oversize"], 0)
        for v in (v1, v2):
            self.assertNotIn(v, r.stdout + r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_oversize_above_ceiling_makes_check_partial(self):
        with open(os.path.join(self.t, "f.txt"), "w") as f:
            f.write("x" * 4096 + "\n")
        base = os.path.join(self.t, "b.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", base)
        r = run(SCAN, "check", "--root", self.t, "--baseline", base, env={"CREDSCAN_MAX_BYTES": "100"})
        self.assertEqual(r.returncode, 5, r.stdout + r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_baseline_warns_when_partial(self):
        with open(os.path.join(self.t, "f.txt"), "w") as f:
            f.write("x" * 4096 + "\n")
        r = run(SCAN, "baseline", "--root", self.t, "--baseline", os.path.join(self.t, "b.json"), env={"CREDSCAN_MAX_BYTES": "100"})
        self.assertIn("WARNING", r.stderr)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_cache_skips_unchanged_and_rescans_changed(self):
        v = fake("github")
        p = os.path.join(self.t, "a.txt")
        write(p, "nothing\n")
        cache = os.path.join(tempfile.mkdtemp(prefix="credscan_c."), "cache.json")
        base = os.path.join(self.t, "b.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", base)
        r1 = run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache)
        self.assertEqual(r1.returncode, 0, r1.stderr)
        self.assertEqual(oct(os.stat(cache).st_mode & 0o777), "0o600")
        c = load_json(cache)
        self.assertTrue(c["counts_only"])
        self.assertNotIn(v, read_text(cache))
        # poison the cache entry: a cache hit must trust it (proves the file was NOT re-read)
        key = next(k for k in c["files"] if k.endswith("a.txt"))
        c["files"][key][5] = {"sk": 1}
        dump_json(c, cache)
        r2 = run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache)
        self.assertEqual(r2.returncode, 1, "cache hit must not re-read an unchanged file")
        # change the file: size/mtime differ -> rescanned, poison gone, token found
        write(p, "now " + v + "\n")
        r3 = run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache)
        self.assertEqual(r3.returncode, 1)
        self.assertNotIn(v, r3.stdout + r3.stderr)
        d = json.loads(run(SCAN, "scan", "--root", self.t, "--json", "--cache", cache).stdout)
        self.assertEqual(d["total"], 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_cache_rescans_when_size_changes_even_if_mtime_same(self):
        p = os.path.join(self.t, "a.txt")
        write(p, "nothing\n")
        st = os.stat(p)
        cache = os.path.join(self.t, "c.json")
        base = os.path.join(self.t, "b.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", base)
        run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache)
        write(p, "now " + fake("github") + "\n")
        os.utime(p, ns=(st.st_atime_ns, st.st_mtime_ns))
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache).returncode, 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_cache_misses_when_content_replaced_with_same_size_and_mtime(self):
        p = os.path.join(self.t, "a.txt")
        v = fake("github")
        write(p, "n" * len(v) + "\n")
        st = os.stat(p)
        cache = os.path.join(self.t, "c.json")
        base = os.path.join(self.t, "b.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", base)
        run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache)
        q = p + ".new"    # new inode, same size+mtime
        write(q, v + "\n")
        os.utime(q, ns=(st.st_atime_ns, st.st_mtime_ns))
        os.replace(q, p)
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache).returncode, 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_cache_invalid_when_source_logic_changes(self):
        outs = []
        for extra in ("", "\n# changed logic\n"):
            d = tempfile.mkdtemp(prefix="credscan_v.")
            src = read_text(SCAN) + extra
            write(os.path.join(d, "credscan.py"), src)
            outs.append(subprocess.run([sys.executable, "-I", "-c", f"import sys;sys.path.insert(0,{d!r});import credscan;print(credscan._version())"], capture_output=True, text=True, check=False).stdout)
        self.assertNotEqual(outs[0], outs[1])
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_malformed_cache_entry_is_a_miss_not_an_error(self):
        write(os.path.join(self.t, "a.txt"), "nothing\n")
        cache = os.path.join(self.t, "c.json")
        base = os.path.join(self.t, "b.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", base)
        run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache)
        c = load_json(cache)
        k = next(x for x in c["files"] if x.endswith("a.txt"))
        c["files"][k] = [1, 2, 3, 4, 5, "bad", None]
        dump_json(c, cache)
        self.assertEqual(run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache).returncode, 0)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_sigterm_checkpoints_cache_progress(self):
        import signal
        import time
        for i in range(50):
            write(os.path.join(self.t, f"f{i}.txt"), "x\n")
        cache = os.path.join(self.t, "c.json")
        slow = tempfile.mkdtemp(prefix="credscan_s.")
        d = os.path.join(slow, "credscan.py")
        src = read_text(SCAN).replace("def scan_file(path):", "def scan_file(path):\n    import time; time.sleep(0.2)", 1)
        self.assertIn("time.sleep(0.2)", src)
        write(d, src)
        pr = subprocess.Popen([sys.executable, "-I", d, "scan", "--root", self.t, "--cache", cache], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(2.5)
        pr.send_signal(signal.SIGTERM)
        rc = pr.wait(10)
        self.assertEqual(rc, 143)
        files = load_json(cache)["files"]
        self.assertTrue(0 < len(files) < 50, len(files))
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_corrupt_or_foreign_cache_is_ignored(self):
        write(os.path.join(self.t, "a.txt"), "nothing\n")
        cache = os.path.join(self.t, "c.json")
        write(cache, "{not json")
        base = os.path.join(self.t, "b.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", base)
        r = run(SCAN, "check", "--root", self.t, "--baseline", base, "--cache", cache)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(load_json(cache)["schema"], 1)
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_wrapper_nonzero_when_error_recorded_after_python_exit0(self):
        state = tempfile.mkdtemp(prefix="credscan_w.")
        bindir = tempfile.mkdtemp(prefix="credscan_fb.")
        write(os.path.join(bindir, "python3"), "#!/bin/sh\nexit 0\n")
        os.chmod(os.path.join(bindir, "python3"), 0o755)
        os.makedirs(os.path.join(state), exist_ok=True)
        run_env = dict(os.environ, CREDSCAN_STATE_DIR=state, CREDSCAN_ROOTS=self.t, PATH=bindir + ":" + os.environ["PATH"])
        base = os.path.join(state, "baseline.json")
        run(SCAN, "baseline", "--root", self.t, "--baseline", base)
        os.chmod(base, 0o600)
        r = subprocess.run(["bash", os.path.join(HERE, "..", "credscan_check_timer.sh")], env=run_env, capture_output=True, text=True,
                           check=False)
        self.assertNotEqual(r.returncode, 0, r.stdout + r.stderr)

class Selftest(unittest.TestCase):
    # oracle: SPECIFIED (synthetic credential-shaped inputs built from fragments with hand-stated expected counts and exit codes)
    def test_selftest_passes(self):
        r = run(SCAN, "selftest")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
if __name__ == "__main__":
    unittest.main()
