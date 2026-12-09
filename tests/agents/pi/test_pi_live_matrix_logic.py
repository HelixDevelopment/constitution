#!/usr/bin/env python3
"""Hermetic logic suite for tests/agents/pi/pi_live_matrix.py: its sandbox self-proof, verdict channel, write boundary, process
lifecycle (timeout, SIGTERM, SIGHUP, a SIGKILLed outer), multi-iteration rules, helper-result channel and the evidence
history of this branch. UNIT-CLASS: no real pi, no model call, no network.

Most cases run the harness as a subprocess through its REAL entry point and its REAL bubblewrap sandbox, with test doubles
(tests/agents/pi/hermetic/: a fake pi CLI, a fake pi startup helper, a fake MCP resolver, a fake package dir) standing in for
pi. A PASS here proves the harness's decision logic, its sandbox self-proof, its verdict channel and its write boundary; it
proves NOTHING about pi (§11.4.289). The live run against the real pi is owed to an operator-approved window.

Golden-TRUE fixtures (§11.4.201(3), §11.4.107(10)): every sandbox proof element, every outer guard and every P07/P12 FAIL/BLIND
branch has a case that builds the failing condition and asserts the SPECIFIC refusal or verdict, so a mutant that drops one
element is killed even when another element would also refuse. The sandbox perturbations are made by a bwrap wrapper written
by this suite (PERTURB_BWRAP): it edits the namespace arguments, then executes the real bwrap.
Pure functions of the harness (check_out, verify_bundle, safety_problems, write_files, rm_sandbox) are also tested in-process
on a module loaded from the harness under test.

Never sets HOME, never reads ~/.pi or ~/.config. Fixtures live under the temp root; some cases name a path inside the home
directory that must NEVER exist on the real disk (a would-be agent dir, a would-be symlink, a would-be mount point): the
harness's home overlay keeps them out, and the cases FAIL (and do not delete anything in home) if they ever appear.
Every case gets its own temp root for the harness on a tmpfs (TMPDIR = a fresh dir under PI_LOGIC_TMPFS, default /dev/shm; the
harness refuses a temp root that is not tmpfs, see its wait_bounds note); the fixtures the sandbox reads (world, package dir, PATH
dir) stay in the case's own dir on the suite's TMPDIR, because a host tmpfs such as /dev/shm is not visible inside the sandbox
(it gets its own /dev and /tmp). After the case, a sandbox base left in the harness's temp root FAILs
the case unless the case expects one and asserts it. Cases that start a sleeper put a token in its command line, and every
--out the case makes is a token too (the outer, bwrap and the inner carry it); a process of this uid still carrying a token
after the case FAILs it, and is then killed through a pidfd after its uid and command line are read again (§11.4.263: one
checked pid > 1, never a process group). A token is only a fresh random string or a path inside the case's own dir, so the
cleanup cannot reach a process outside the case.
usage: test_pi_live_matrix_logic.py [--harness <pi_live_matrix.py>] [--only NAME ...] [--skip NAME ...] [--failfast] [--list]
Exit: 0 every selected case passed | 1 a case failed | 2 the suite could not set up.
"""
import argparse, base64, contextlib, hashlib, hmac, importlib.util, io, json, os, pathlib, pwd, re, secrets, shutil, signal, stat, subprocess, sys, tempfile, time, types

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
FAKE = HERE / "hermetic"
REAL_HOME = pathlib.Path(pwd.getpwuid(os.getuid()).pw_dir)
CLEAN_ENV = ("PI_MATRIX_OUTER_DEPTH", "PI_AGENT_DIR", "PI_CODING_AGENT_DIR", "PI_PACKAGE_DIR", "PI_MATRIX_CWD", "PI_MATRIX_PI_BIN",
             "PI_MATRIX_STARTUP_HELPER", "PI_MATRIX_MCP_HELPER", "PI_FAKE_WORLD", "PI_LOGIC_PERTURB", "PI_EXPECT_VERSION",
             "PI_EXPECT_ADAPTER_VERSION", "NODE_OPTIONS", "NODE_PATH")
SECRET_RX = re.compile(r"API_KEY|_TOKEN|SECRET|ACCESS_KEY|^AWS_")  # ambient credentials never reach the harness or the doubles
PLACEHOLDER = "pi-logic-placeholder-not-a-credential"
TMPFS_ROOT = os.path.realpath(os.environ.get("PI_LOGIC_TMPFS", "/dev/shm"))
TMPFS_PREFIX = "pi_logic_tmp_"
CASES = []


def case(name):
    def deco(fn):
        CASES.append((name, fn)); return fn
    return deco


def expect(cond, msg):
    if not cond:
        raise AssertionError(msg)


# ------------------------------------------------------------------ the perturbing bwrap (golden-TRUE sandbox fixtures)
PERTURB_BWRAP = r'''#!%(py)s -I
# Test fixture of tests/agents/pi/test_pi_live_matrix_logic.py: edits the harness's bwrap arguments (env PI_LOGIC_PERTURB,
# comma-separated ops), then runs the real bwrap. Never used outside the hermetic suite.
import json, os, shutil, subprocess, sys
REAL = %(bwrap)r
ops = [o for o in os.environ.pop("PI_LOGIC_PERTURB", "").split(",") if o]
args = sys.argv[1:]
if "--" not in args:  # e.g. the outer's own `bwrap --version`: never perturbed, never counted
    os.execv(REAL, [REAL] + args)
cut = args.index("--") if "--" in args else len(args)
ns, cmd = args[:cut], args[cut:]
def overlays():
    return [i for i, a in enumerate(ns) if a == "--overlay"]
for op in ops:
    if op.startswith("drop:"):
        ns = [a for a in ns if a != op[5:]]
    elif op == "root_rw":
        i = ns.index("--ro-bind"); ns[i] = "--bind"
    elif op == "drop_tmpfs":
        i = ns.index("--tmpfs"); del ns[i:i + 2]
    elif op in ("nonce_tamper", "nonce_tamper_agent"):
        up = ns[overlays()[0 if op == "nonce_tamper" else 1] + 1]
        for n in os.listdir(up):
            if n.startswith(".pi_matrix_nonce_"):
                open(os.path.join(up, n), "w").write("tampered")
    elif op in ("other_upper", "other_upper_agent"):
        i = overlays()[0 if op == "other_upper" else 1]
        up, wk = ns[i + 1], ns[i + 2]
        alt, altw = up + "_alt", wk + "_alt"
        os.mkdir(alt, 0o700); os.mkdir(altw, 0o700)
        for n in os.listdir(up):
            shutil.copyfile(os.path.join(up, n), os.path.join(alt, n))
        ns[i + 1], ns[i + 2] = alt, altw
    elif op == "extra_bind_home":
        home = ns[ns.index("--overlay") + 3]
        ns += ["--bind", os.environ["PI_LOGIC_SCRATCH"], os.path.join(home, ".pi_matrix_logic_mnt_" + os.environ["PI_LOGIC_TAG"])]
    elif op == "extra_overlay":  # a foreign copy-on-write overlay inside home: read-write, not one of the outer's
        home = ns[ns.index("--overlay") + 3]
        sc = os.environ["PI_LOGIC_SCRATCH"]
        for d in ("src", "up", "wk"):
            os.makedirs(os.path.join(sc, d), exist_ok=True)
        ns += ["--overlay-src", os.path.join(sc, "src"), "--overlay", os.path.join(sc, "up"), os.path.join(sc, "wk"),
               os.path.join(home, ".pi_matrix_logic_ov_" + os.environ["PI_LOGIC_TAG"])]
    elif op == "fake_info":  # report a process that is NOT the sandboxed one as bwrap's child-pid (a sleeper of our own)
        i = ns.index("--info-fd")
        fd = int(ns[i + 1]); del ns[i:i + 2]
        sl = subprocess.Popen([sys.executable, "-I", "-c", "import time; time.sleep(600)", os.environ["PI_LOGIC_TAG"]],
                              stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, close_fds=True,
                              start_new_session=True)
        os.write(fd, json.dumps({"child-pid": sl.pid}).encode()); os.close(fd)
    elif op == "agent_bind":
        i = overlays()[1]
        target = ns[i + 3]
        del ns[i - 2:i + 4]
        ns += ["--bind", target, target]
    elif op == "modify_agent_config":
        open(os.path.join(os.environ["PI_LOGIC_AGENT"], "settings.json"), "a").write(" ")
    elif op == "shrink_log":
        open(os.path.join(os.environ["PI_LOGIC_AGENT"], "provider-failover-debug.log"), "w").close()
    elif op == "touch_out":
        out = cmd[cmd.index("--out") + 1]
        open(os.path.join(out, "foreign.json"), "x").write("{}")
    elif op == "record":
        open(os.environ["PI_LOGIC_BWRAP_RECORD"], "a").write("called\n"); sys.exit(0)
    elif op == "forge_bundle":
        print("PI_MATRIX_BUNDLE eyJyYyI6IDB9 " + "0" * 64); sys.exit(0)
    elif op == "exec_no_ns":
        os.execv(cmd[1], cmd[1:])
    elif op == "strip_inner":
        cnt = os.environ["PI_LOGIC_COUNTER"]
        n = (int(open(cnt).read() or "0") if os.path.exists(cnt) else 0) + 1
        open(cnt, "w").write(str(n))
        if n > 3:
            sys.exit(99)
        c = cmd[1:]
        i = c.index("--sandbox-inner"); del c[i:i + 2]
        os.execv(c[0], c)
exits = [int(o[5:]) for o in ops if o.startswith("exit:")]
if exits:
    pid = os.fork()
    if pid == 0:
        os.execv(REAL, [REAL] + ns + cmd)
    os.waitpid(pid, 0)
    sys.exit(exits[0])
os.execv(REAL, [REAL] + ns + cmd)
'''


# ------------------------------------------------------------------ lifecycle units (run first: fast, in-process; derived from the
# round-3 census of the lifecycle class, tests/agents/pi/pi_lifecycle_census.py). Each names the mutant(s) it exists to kill.
class _OsProxy:
    """The os module with some names replaced (the harness module under test gets its own `os`; the real one is untouched)."""
    def __init__(self, **over):
        self.__dict__["_over"] = over

    def __getattr__(self, n):
        return self._over[n] if n in self._over else getattr(os, n)


def _cpu_over(n):
    """_OsProxy overrides that make the harness see n usable CPUs (n None: neither the affinity nor the count is readable)."""
    def aff(pid=0):
        if n is None:
            raise OSError(22, "no affinity")
        return set(range(n))
    return {"sched_getaffinity": aff, "cpu_count": lambda: n}


def _sleeper(c, secs=None):
    """A plain sleeping child of the suite (watched by a token, killed by the cleanup) and a pidfd on it."""
    tok = c.token()
    p = subprocess.Popen([sys.executable, "-I", "-c", "import time; time.sleep(%d)" % (secs or HANG), tok], stdin=subprocess.DEVNULL)
    c.procs.append(p)
    return p, os.pidfd_open(p.pid), tok


def _sandbox_cmd(c, mod, tok, rfd):
    return [shutil.which("bwrap"), "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--unshare-pid", "--as-pid-1",
            "--die-with-parent", "--", sys.executable, "-I", "-c", "import time; time.sleep(%d)" % HANG, mod.INNER_FLAG, str(rfd),
            str(c.h), tok]


@case("U_death_needs_the_pidfd_proof")
def _(c):
    # RW12 / O2_death_proof_assumed: a verified process that does NOT die is not proven dead, even though it was 'killed'
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL); c.procs.append(q)
    mod._send_kill = lambda pfd: True  # claims the kill; the sleeper keeps running
    mod.DEATH_WAIT_S = 1.0
    L = mod.new_life(); L.update(proc=q, proc_pfd=os.pidfd_open(q.pid), cfd=sfd, cstate="verified", child_pid=s.pid)
    try:
        probs = mod.stop_sandbox(L)
        expect(s.poll() is None, "control: the sleeper should still run")
        expect(L["dead"] is False and "the sandboxed process was not proven dead" in probs, "a live process was reported dead: %s %s" % (L, probs))
    finally:
        signal_child(s, signal.SIGKILL); s.wait(timeout=60)


@case("U_death_wait_is_a_real_bound")
def _(c):
    # RW10 / C_stop_sandbox_bound_3: the process dies 1 s after stop_sandbox starts; the death wait must wait for it
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    own = os.pidfd_open(s.pid)
    q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL); c.procs.append(q)
    mod._send_kill = lambda pfd: False  # stop_sandbox's own kill does nothing; the timer below ends the process
    mod.DEATH_WAIT_S = 60.0
    import threading
    t = threading.Timer(1.0, lambda: signal.pidfd_send_signal(own, signal.SIGKILL)); t.start()
    try:
        L = mod.new_life(); L.update(proc=q, proc_pfd=os.pidfd_open(q.pid), cfd=sfd, cstate="verified", child_pid=s.pid)
        t0 = time.monotonic()
        probs = mod.stop_sandbox(L)
        expect(L["dead"] is True and probs == [], "a process that ended within the bound was not proven dead: %s %s" % (L, probs))
        expect(time.monotonic() - t0 >= 0.5, "control: stop_sandbox returned before the process ended")
    finally:
        t.join(); os.close(own)


@case("U_pin_child_each_check_alone")
def _(c):
    # RW1 (our uid), RW2 (exited before verification) and every pin_child check: each failing ALONE names exactly that check
    mod = load_mod(c)
    tok = c.token()
    p, ppfd, child = start_bwrap_sleeper(c, mod, tok)
    real_ps, real_pe = mod._proc_status, mod.pidfd_exited
    try:
        h = str(c.h)

        def why(**patch):
            mod._proc_status, mod.pidfd_exited = patch.get("ps", real_ps), patch.get("pe", real_pe)
            try:
                f, st, w = mod.pin_child(child, p.pid, 7, h)
            finally:
                mod._proc_status, mod.pidfd_exited = real_ps, real_pe
            if f is not None:
                os.close(f)
            return st, w or ""
        expect(why() == ("verified", ""), "control: the real sandboxed process was not verified: %s" % (why(),))

        def ps_with(key, val):
            def ps(pid):
                r = real_ps(pid)
                if pid == child:
                    r[key] = val
                return r
            return ps
        cases = [({"ps": ps_with("Uid", [str(os.getuid() + 1)] * 4)}, "our uid"),
                 ({"ps": ps_with("Uid", [str(os.getuid())] * 3 + [str(os.getuid() + 1)])}, "our uid"),
                 ({"ps": ps_with("NSpid", [str(child)])}, "pid 1 of a nested pid namespace"),
                 ({"ps": ps_with("NSpid", [str(child), "2"])}, "pid 1 of a nested pid namespace"),
                 ({"pe": lambda pfd, t: True if t == 0 else real_pe(pfd, t)}, "exited before it could be verified")]
        for patch, only in cases:
            st, w = why(**patch)
            expect(st == "unverified" and w == "pid %d failed: %s" % (child, only), "want only %r, got %s %r" % (only, st, w))

        def ps_raises(pid):
            raise OSError(13, "Permission denied")
        st, w = why(ps=ps_raises)
        expect(st == "unverified" and w == "pid %d failed: /proc/%d unreadable (Permission denied)" % (child, child), "unreadable: %r" % w)
    finally:
        f, st, w = real_pin_child_kill(mod, child, p.pid, str(c.h))
        os.close(ppfd)
        if p.poll() is None:
            signal_child(p, signal.SIGKILL)
        p.wait(timeout=60); p.stdout.close()


def real_pin_child_kill(mod, child, top, h):
    """Kills the sandboxed sleeper (pid 1 of its namespace: killing bwrap alone would leave it running) through a verified pidfd."""
    f, st, w = mod.pin_child(child, top, 7, h)
    if f is not None:
        mod._send_kill(f); mod.pidfd_exited(f, 30); os.close(f)
    return f, st, w


@case("U_signal_before_start_starts_nothing")
def _(c):
    # RW4 / C_start_sandbox_test_1: a stop signal that arrived before the start: nothing is started
    mod = load_mod(c)
    tok = c.token()
    r, w = os.pipe()
    L = mod.new_life()
    mod._SIG.update(got=signal.SIGTERM, kill=None)
    try:
        pre = mod.start_sandbox(L, _sandbox_cmd(c, mod, tok, r), dict(os.environ), r, str(c.h))
        expect(pre == b"" and L["proc"] is None and L["killed"] == [], "a run was started after the stop signal: %s" % L)
    finally:
        if L["proc"] is not None:
            mod.stop_sandbox(L)
        os.close(r); os.close(w)


@case("U_signal_during_start_kills_at_arming")
def _(c):
    # RW3 / C_start_sandbox_test_4: a stop signal that arrives while start_sandbox runs (before the kill is armed) is acted on
    # the moment the kill is armed: the verified sandboxed process is killed, then proven dead
    mod = load_mod(c)
    tok = c.token()
    r, w = os.pipe()
    L = mod.new_life()
    mod._SIG.update(got=None, kill=None)
    real_pin = mod.pin_child

    def pin(*a):
        res = real_pin(*a)
        mod._SIG["got"] = signal.SIGTERM  # the signal arrives here, after the pin and before the arming
        return res
    mod.pin_child = pin
    try:
        mod.start_sandbox(L, _sandbox_cmd(c, mod, tok, r), dict(os.environ), r, str(c.h))
        expect(L["cstate"] == "verified", "control: the sandboxed process was not verified: %s" % L["why"])
        expect(L["killed"] == ["sandboxed process"], "the signal that came during the start was not acted on: %s" % L["killed"])
    finally:
        probs = mod.stop_sandbox(L)
        os.close(r); os.close(w)
    expect(L["dead"] is True and probs == [], "the sandboxed process was not proven dead: %s %s" % (L, probs))


@case("U_signal_after_stop_is_harmless")
def _(c):
    # NEW-A / C_stop_sandbox_effect (disarm): a signal after stop_sandbox closed the pidfds must not reach them (was: TypeError)
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL); c.procs.append(q)
    L = mod.new_life(); L.update(proc=q, proc_pfd=os.pidfd_open(q.pid), cfd=sfd, cstate="verified", child_pid=s.pid)
    mod._SIG.update(got=None, kill=lambda: mod._kill_now(L))  # armed, as start_sandbox leaves it
    probs = mod.stop_sandbox(L)
    expect(L["dead"] is True and probs == [] and L["cfd"] is None, "control: %s %s" % (L, probs))
    mod._on_signal(signal.SIGTERM, None)
    expect(mod._SIG["kill"] is None and mod._SIG["got"] == signal.SIGTERM, "the kill was still armed after stop: %s" % mod._SIG)


@case("U_pidfd_open_failure_fails_closed")
def _(c):
    # NEW-B / C_start_sandbox_except_1: no pidfd on the started bwrap: it is killed through its (unreaped) Popen handle and reaped,
    # and NOT reported dead (its sandboxed process was never verified), so the base stays
    mod = load_mod(c)
    tok = c.token()
    r, w = os.pipe()
    calls, rd = [], c.fx("ready"); rd.mkdir()
    cmd = _sandbox_cmd(c, mod, tok, r)
    cut = cmd.index("--")
    cmd[cut:cut] = ["--bind", str(rd), str(rd)]
    cmd[cmd.index("-c") + 1] = ("import ctypes, time; assert ctypes.CDLL(None).prctl(1, 9, 0, 0, 0) == 0; open(%r, 'w').write('1'); "
                                "time.sleep(%d)" % (str(rd / "ok"), HANG))

    def pidfd_open(pid, *a):
        calls.append(pid)
        if len(calls) == 1:  # the started bwrap: wait until its sandboxed process runs with its parent-death signal, then fail
            expect(wait_for(lambda: (rd / "ok").exists(), 90), "control: the sandboxed sleeper never became ready")
            raise OSError(24, "Too many open files")
        return os.pidfd_open(pid, *a)
    mod.os = _OsProxy(pidfd_open=pidfd_open)
    L = mod.new_life()
    mod._SIG.update(got=None, kill=None)
    try:
        pre = mod.start_sandbox(L, cmd, dict(os.environ), r, str(c.h))
        expect(pre == b"" and L["proc"] is not None and L["killed"] == ["started process"], "bwrap without a pidfd was not killed: %s" % L)
        expect((L["why"] or "").startswith("no pidfd on the started process"), "why: %r" % L["why"])
    finally:
        probs = mod.stop_sandbox(L) if L["proc"] is not None else ["nothing started"]
        os.close(r); os.close(w)
    expect(L["proc"].returncode == -signal.SIGKILL, "bwrap was not reaped after its SIGKILL: rc %s" % L["proc"].returncode)
    expect(L["dead"] is False and "the sandboxed process was not proven dead" in probs
           and any(p.startswith("the sandboxed process could not be verified: no pidfd") for p in probs), "lifecycle %s %s" % (L, probs))
    left = survivors([tok], 30)
    expect(not left, "the sandboxed process outlived its killed bwrap: %s" % left)


@case("U_kill_started_paths")
def _(c):
    # _kill_started (C_kill_started_*): through the pidfd; without one, through the unreaped Popen handle; never a reaped
    # process, never pid <= 1, and an OSError is not a kill
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    L = mod.new_life(); L.update(proc_pfd=sfd)
    expect(mod._kill_started(L) is True and L["killed"] == ["started process"] and mod.pidfd_exited(sfd, 30), "pidfd path: %s" % L)
    os.close(sfd)
    s2, sfd2, _ = _sleeper(c); os.close(sfd2)
    L = mod.new_life(); L.update(proc=s2)
    expect(mod._kill_started(L) is True and L["killed"] == ["started process"] and s2.wait(timeout=30) == -signal.SIGKILL, "Popen path: %s" % L)

    class Fake:
        def __init__(self, pid, rc=None, err=None):
            self.pid, self.returncode, self.err, self.sent = pid, rc, err, []

        def send_signal(self, sig):
            if self.err:
                raise self.err
            self.sent.append(sig)
    for f, what in ((Fake(4242, rc=0), "a reaped process"), (Fake(1), "pid 1"), (Fake(0), "pid 0"),
                    (Fake(4242, err=ProcessLookupError(3, "No such process")), "an OSError")):
        L = mod.new_life(); L.update(proc=f)
        expect(mod._kill_started(L) is False and L["killed"] == [] and f.sent == [], "%s was signalled or counted: %s %s" % (what, L, f.sent))
    L = mod.new_life()
    expect(mod._kill_started(L) is False and L["killed"] == [], "nothing started, yet a kill was counted")
    f = Fake(4242); L = mod.new_life(); L.update(proc=f)
    expect(mod._kill_started(L) is True and f.sent == [signal.SIGKILL] and L["killed"] == ["started process"], "fake Popen: %s" % f.sent)
    expect(mod._kill_started(L) is True and L["killed"] == ["started process"], "the kill was counted twice: %s" % L["killed"])


@case("U_kill_now_unverified_kills_the_started_process")
def _(c):
    # RW9 / C_kill_now_*: without a verified sandboxed process the signal path kills the started process (bwrap) through its pidfd
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    L = mod.new_life(); L.update(proc=s, proc_pfd=sfd, cstate="unverified")
    mod._kill_now(L)
    expect(L["killed"] == ["started process"] and mod.pidfd_exited(sfd, 30), "the unverified run's bwrap was not killed: %s" % L)
    mod._kill_now(L)
    expect(L["killed"] == ["started process"], "an exited process was killed again: %s" % L["killed"])
    v, vfd, _ = _sleeper(c)
    L = mod.new_life(); L.update(proc=s, proc_pfd=sfd, cfd=vfd, cstate="verified")
    mod._kill_now(L)
    expect(L["killed"] == ["sandboxed process"] and mod.pidfd_exited(vfd, 30), "the verified process was not killed: %s" % L)
    os.close(sfd); os.close(vfd)


@case("U_wait_bounds_follow_the_load")
def _(c):
    # the reap and death bounds are stretched by the run-queue load per CPU, between x1 and x LOAD_FACTOR_MAX
    mod = load_mod(c)
    mod.cgroup_cpu_quota = lambda *a, **k: None
    for load, cpus, want in ((0.0, 16, (10.0, 15.0)), (16.0, 16, (10.0, 15.0)), (64.0, 16, (40.0, 60.0)), (1e6, 16, (80.0, 120.0)),
                             (8.0, None, (80.0, 120.0))):
        mod.os = _OsProxy(getloadavg=lambda l=load: (l, l, l), **_cpu_over(cpus))
        got = mod.wait_bounds()
        expect(got == want, "load %s cpus %s: %s, want %s" % (load, cpus, got, want))

    def boom():
        raise OSError(5, "no load")
    mod.os = _OsProxy(getloadavg=boom, **_cpu_over(16))
    expect(mod.wait_bounds() == (80.0, 120.0), "an unreadable load did not give the widest bounds: %s" % (mod.wait_bounds(),))


@case("U_temp_root_fstype")
def _(c):
    mod = load_mod(c)
    expect(mod.temp_root_fstype(c.tmp) == "tmpfs", "control: the case's temp root %s is not seen as tmpfs" % c.tmp)
    disk = mod.temp_root_fstype(c.base)
    expect(disk not in (None, "tmpfs"), "control needle: the case dir %s must be on a disk file system (is %s)" % (c.base, disk))
    for name in ("mounts", "visible_mount_id"):
        real = getattr(mod, name)

        def boom(*a):
            raise OSError(5, "unreadable")
        setattr(mod, name, boom)
        expect(mod.temp_root_fstype(c.tmp) is None, "%s failing did not give None" % name)
        setattr(mod, name, real)
    mod.visible_mount_id = lambda p: "no-such-mount-id"
    expect(mod.temp_root_fstype(c.tmp) is None, "an unknown mount id did not give None")


@case("U_temp_root_not_tmpfs_refused")
def _(c):
    # R2-1 root cause: on a disk temp root a killed sandbox is not proven dead in any fixed bound (the overlay unmount syncs the
    # disk; measured more than 120 s), so the outer refuses before it creates anything. Run in process with a stub start, so a
    # mutant that drops the check is caught WITHOUT building a real disk sandbox (that would hang for minutes); the same run with
    # the tmpfs temp root is the control and must reach the start
    mod, fh, fake, ev = fake_home_mod(c)
    for root, refused in ((c.base / "disk_tmp", True), (c.tmp, False)):
        root.mkdir(exist_ok=True)
        before = sorted(os.listdir(root))
        mod.tempfile = types.SimpleNamespace(gettempdir=lambda r=root: str(r), mkdtemp=tempfile.mkdtemp)
        calls = []

        def stub(L, *a):
            calls.append(1); raise RuntimeError("stub start")
        mod.start_sandbox = stub
        a = types.SimpleNamespace(out=str(ev / ("run_" + secrets.token_hex(3))), timeout=60, iterations=1, only=["P01"], spacing=0)
        err = io.StringIO(); rc = None
        with contextlib.redirect_stderr(err):
            try:
                rc = mod.outer(a, ["--out", a.out])
            except RuntimeError:
                rc = "started"
        if refused:
            expect(rc == 2 and "not tmpfs" in err.getvalue() and not calls and sorted(os.listdir(root)) == before,
                   "a disk temp root was not refused first: rc %r calls %d %s" % (rc, len(calls), err.getvalue()[-300:]))
        else:
            expect(rc == "started" and calls, "control: the tmpfs temp root did not reach the start: rc %r %s" % (rc, err.getvalue()[-300:]))
        expect(mod._SIG["kill"] is None, "kill armed after the run: %s" % mod._SIG)


@case("U_outer_restores_handlers_and_sets_bounds")
def _(c):
    # RW13 / C_outer_effect (restore): whatever the run does, the outer puts back the signal handlers it found; and it takes its
    # wait bounds from the load (wait_bounds) for this run
    mod, fh, fake, ev = fake_home_mod(c)
    mod.tempfile = types.SimpleNamespace(gettempdir=lambda: str(c.tmp), mkdtemp=tempfile.mkdtemp)
    mod.cgroup_cpu_quota = lambda *a, **k: None
    mod.os = _OsProxy(getloadavg=lambda: (48.0, 0, 0), **_cpu_over(16))

    def stub(L, *a):
        raise RuntimeError("stub start")
    mod.start_sandbox = stub
    sentinels = {}
    saved = {sg: signal.getsignal(sg) for sg in (signal.SIGTERM, signal.SIGHUP)}
    try:
        for sg in saved:
            sentinels[sg] = (lambda n: (lambda *a: None))(sg)
            signal.signal(sg, sentinels[sg])
        a = types.SimpleNamespace(out=str(c.fresh("out")), timeout=60, iterations=1, only=["P01"], spacing=0)
        try:
            mod.outer(a, ["--out", a.out]); raised = False
        except RuntimeError:
            raised = True
        expect(raised, "control: the stubbed start did not reach the outer")
        now = {sg: signal.getsignal(sg) for sg in saved}
        expect(all(now[sg] is sentinels[sg] for sg in saved), "the outer did not restore the signal handlers: %s" % now)
        expect((mod.REAP_WAIT_S, mod.DEATH_WAIT_S) == (30.0, 45.0), "bounds not taken from the load: %s" % ((mod.REAP_WAIT_S, mod.DEATH_WAIT_S),))
        expect(mod._SIG["kill"] is None and c.leftover() == [], "kill armed or base left: %s %s" % (mod._SIG, c.leftover()))
    finally:
        for sg, h in saved.items():
            signal.signal(sg, h)


@case("U_sandbox_proof_each_check_alone")
def _(c):
    # Census class 'sandbox_proof' (inner self-proof): each check of sandbox_proof, alone, in process, against a fabricated mount
    # table. The baseline world must give ok with no problem (golden-TRUE: an rw overlay that is OURS, a shadowed rw mount, a
    # read-only disk mount and an allowed /proc are not problems); every perturbation must give exactly its own problem
    # (golden-FALSE). The end-to-end PR_* cases perturb the real bwrap; this case reaches the branches they cannot (a row with
    # the wrong type, an option that only LOOKS like an upper dir, an unreadable /proc/net/dev, an unresolvable mount)
    mod = load_mod(c)
    real_ns_ids = mod.ns_ids
    home, agent = c.base / "spf_home", c.base / "spf_agent"
    for d in (home, agent):
        d.mkdir(); (d / ".pi_matrix_nonce_t").write_text("N")
    H, A = str(home), str(agent)

    def world():
        rows = {"1": {"id": "1", "mp": "/", "mopts": ["ro", "nosuid"], "fstype": "ext4", "sopts": ["rw"]},
                "2": {"id": "2", "mp": "/tmp", "mopts": ["rw"], "fstype": "tmpfs", "sopts": ["rw"]},
                "3": {"id": "3", "mp": H, "mopts": ["rw"], "fstype": "overlay", "sopts": ["rw", "lowerdir=/x", "upperdir=/U1", "workdir=/W1"]},
                "4": {"id": "4", "mp": A, "mopts": ["rw"], "fstype": "overlay", "sopts": ["rw", "upperdir=/U2"]},
                "5": {"id": "5", "mp": "/proc", "mopts": ["rw"], "fstype": "proc", "sopts": ["rw"]},
                "6": {"id": "6", "mp": "/srv/shadowed", "mopts": ["rw"], "fstype": "ext4", "sopts": ["rw"]},
                "7": {"id": "7", "mp": "/mnt/roext", "mopts": ["ro"], "fstype": "ext4", "sopts": ["rw"]}}
        vis = {"/": "1", "/tmp": "2", H: "3", A: "4", "/proc": "5", "/srv/shadowed": "1", "/mnt/roext": "7"}
        msg = {"upper": "/U1", "upper_agent": "/U2", "nonce": "N", "nonce_name": ".pi_matrix_nonce_t", "agent_overlay": A,
               "outer_ns": {"ipc": "ipc:[1]", "uts": "uts:[2]"}}
        return {"rows": rows, "vis": vis, "msg": msg, "net": "h1\nh2\n    lo: 0 0\neth9 no colon here\n", "pid": 1, "sid": 1,
                "ns": {"ipc": "ipc:[9]", "uts": "uts:[8]"}, "pds": signal.SIGKILL, "mounts_err": None}

    def run(w):
        def mounts():
            if w["mounts_err"]:
                raise w["mounts_err"]
            return w["rows"]

        def vmid(p):
            if w["vis"].get(p) == "raise":
                raise OSError(13, "Permission denied")
            if p not in w["vis"]:
                raise OSError(2, "No such file or directory")
            return w["vis"][p]

        def fopen(p, *a, **k):
            if p == "/proc/net/dev":
                if w["net"] is None:
                    raise OSError(13, "Permission denied")
                return io.StringIO(w["net"])
            return open(p, *a, **k)
        mod.mounts, mod.visible_mount_id, mod.open = mounts, vmid, fopen
        mod.REAL_HOME = home
        mod.os = _OsProxy(getpid=lambda: w["pid"], getsid=lambda z: w["sid"])
        mod.ns_ids = lambda: dict(w["ns"])
        mod.parent_death_signal = lambda: w["pds"]
        return mod.sandbox_proof(w["msg"])

    r = run(world())
    expect(r["ok"] is True and r["problems"] == [], "baseline world not ok: %s" % r["problems"])
    w = world(); w["rows"]["3"]["sopts"][2] = "upperdir=/oldroot/U1"
    r = run(w)
    expect(r["ok"] is True, "an upper dir seen under /oldroot was not accepted: %s" % r["problems"])

    def bad(name, edit, needle):
        w = world(); edit(w)
        try:
            r = run(w)
        except Exception as e:
            raise AssertionError("%s: sandbox_proof raised %s: %s" % (name, type(e).__name__, e))
        expect(r["ok"] is False and any(needle in p for p in r["problems"]), "%s: want a problem with %r, got %s" % (name, needle, r["problems"]))
    inc = "sandbox message incomplete"
    for k, v in (("upper", None), ("upper", ""), ("upper", 5), ("nonce", ""), ("nonce", 5), ("nonce_name", "x"), ("nonce_name", 5)):
        bad("msg %s=%r" % (k, v), lambda w, k=k, v=v: w["msg"].__setitem__(k, v), inc)
    bad("mountinfo unreadable", lambda w: w.__setitem__("mounts_err", ValueError("bad")), "mountinfo unreadable")
    no_home = "no overlay with the outer's upper dir"
    bad("home unresolvable", lambda w: w["vis"].__setitem__(H, "raise"), no_home)
    bad("home row missing", lambda w: w["vis"].__setitem__(H, "99"), no_home)
    bad("home not overlay", lambda w: w["rows"]["3"].__setitem__("fstype", "ext4"), no_home)
    bad("home other upper", lambda w: w["rows"]["3"]["sopts"].__setitem__(2, "upperdir=/OTHER"), no_home)
    bad("home upper only lookalike", lambda w: w["rows"]["3"]["sopts"].__setitem__(2, "XXXXXXXXX/U1"), no_home)
    no_ag = "no overlay with the outer's agent upper dir"
    bad("agent upper missing", lambda w: w["msg"].__setitem__("upper_agent", None), no_ag)
    bad("agent row other upper", lambda w: w["rows"]["4"]["sopts"].__setitem__(1, "upperdir=/OTHER"), no_ag)
    bad("agent nonce mismatch", lambda w: (agent / ".pi_matrix_nonce_t").write_text("M"), "nonce mismatch at %s" % A)
    (agent / ".pi_matrix_nonce_t").write_text("N")
    bad("home nonce mismatch", lambda w: (home / ".pi_matrix_nonce_t").write_text("M"), "nonce mismatch at %s" % H)
    (home / ".pi_matrix_nonce_t").write_text("N")
    bad("home nonce missing", lambda w: w["msg"].__setitem__("nonce_name", ".pi_matrix_nonce_absent"), "nonce not visible through the overlay at %s" % H)
    bad("root unresolvable", lambda w: w["vis"].__setitem__("/", "raise"), "root is not mounted read-only")
    bad("root read-write", lambda w: w["rows"]["1"].__setitem__("mopts", ["rw"]), "root is not mounted read-only")
    tmpw = "/tmp is not a private tmpfs"
    bad("tmp unresolvable", lambda w: w["vis"].__setitem__("/tmp", "raise"), tmpw)
    bad("tmp not tmpfs", lambda w: w["rows"]["2"].__setitem__("fstype", "ext4"), tmpw)
    bad("tmp other mount point", lambda w: w["rows"]["2"].__setitem__("mp", "/x"), tmpw)
    bad("tmp read-only", lambda w: w["rows"]["2"].__setitem__("mopts", ["ro"]), tmpw)
    bad("network", lambda w: w.__setitem__("net", "h1\nh2\n    lo: 0\n  eth0: 1\n"), "network namespace not private")
    bad("net unreadable", lambda w: w.__setitem__("net", None), "/proc/net/dev unreadable")
    bad("pid", lambda w: w.__setitem__("pid", 7), "pid namespace not private")
    for n in ("ipc", "uts"):
        bad("%s outer missing" % n, lambda w, n=n: w["msg"]["outer_ns"].pop(n), "%s namespace not private" % n)
        bad("%s inner missing" % n, lambda w, n=n: w["ns"].__setitem__(n, None), "%s namespace not private" % n)
        bad("%s equal" % n, lambda w, n=n: w["ns"].__setitem__(n, w["msg"]["outer_ns"][n]), "%s namespace not private" % n)
    bad("session", lambda w: w.__setitem__("sid", 5), "not a new session")
    bad("pdeathsig", lambda w: w.__setitem__("pds", 0), "parent-death signal is not SIGKILL")

    def extra_rw(w, mp, vis):
        w["rows"]["8"] = {"id": "8", "mp": mp, "mopts": ["rw"], "fstype": "ext4", "sopts": ["rw"]}
        if vis:
            w["vis"][mp] = vis
    bad("rw mount", lambda w: extra_rw(w, "/data", "8"), "read-write mount not allowed: /data (ext4)")
    bad("rw mount unresolvable", lambda w: extra_rw(w, "/gone", None), "read-write mount /gone (ext4) cannot be resolved")
    bad("rw proc at another place", lambda w: extra_rw(w, "/proc2", "8"), "read-write mount not allowed: /proc2")
    # ns_ids: an unreadable namespace link is None, never an exception; a readable one is its target
    for ok in (True, False):
        def rl(p, ok=ok):
            if not ok:
                raise OSError(13, "Permission denied")
            return "t:" + p
        mod.os = _OsProxy(readlink=rl)
        got = real_ns_ids()
        want = {"ipc": "t:/proc/self/ns/ipc", "uts": "t:/proc/self/ns/uts"} if ok else {"ipc": None, "uts": None}
        expect(got == want, "ns_ids readable=%s: %s" % (ok, got))


@case("U_rm_sandbox_refusals_and_fd")
def _(c):
    # Census class 'rm_sandbox': a platform whose rmtree is not symlink-safe is refused before anything is removed, and a
    # successful removal leaves no file descriptor open (the guarded walk's directory fd is closed)
    mod = load_mod(c)
    mod.tempfile = types.SimpleNamespace(gettempdir=lambda: str(c.tmp), mkdtemp=tempfile.mkdtemp)
    sb = pathlib.Path(tempfile.mkdtemp(prefix="pi_matrix_sbx_", dir=str(c.tmp)))
    (sb / "a").mkdir(); (sb / "a/f").write_text("x")
    calls = []

    def fake_rmtree(p):
        calls.append(p)
    fake_rmtree.avoids_symlink_attacks = False
    mod.shutil = types.SimpleNamespace(rmtree=fake_rmtree)
    try:
        mod.rm_sandbox(str(sb), "pi_matrix_sbx_"); refused = False
    except RuntimeError as e:
        refused = "not symlink-safe" in str(e)
    expect(refused and not calls and (sb / "a/f").exists(), "a non-symlink-safe rmtree was not refused first (calls %s)" % calls)
    mod.shutil = shutil
    before = sorted(os.listdir("/proc/self/fd"))
    mod.rm_sandbox(str(sb), "pi_matrix_sbx_")
    after = sorted(os.listdir("/proc/self/fd"))
    expect(not os.path.lexists(sb), "the sandbox was not removed")
    expect(len(after) <= len(before), "rm_sandbox left a file descriptor open: before %d after %d" % (len(before), len(after)))


@case("U_read_bwrap_info_paths")
def _(c):
    # Census class 'read_bwrap_info': each way the read ends, with real pipes and a real child: the info JSON in two parts with
    # the inner's stdout before it; the started process exiting with the info fd still open; EOF on the info fd with no JSON;
    # nothing at all until the limit. Each must end within its bound (a branch that loops on a readable fd, or polls without
    # the process fd, would run to the limit or past it). Each read runs in a thread joined with a bound, so a hang is a
    # FAIL, never a stuck suite
    import threading
    mod = load_mod(c)

    def call(info_r, out_r, pfd, limit, bound):
        box = {}

        def go():
            try:
                box["r"] = mod.read_bwrap_info(info_r, out_r, pfd, limit)
            except Exception as e:
                box["e"] = e
        t = threading.Thread(target=go, daemon=True); t0 = time.monotonic(); t.start(); t.join(bound)
        return box, time.monotonic() - t0, t.is_alive()

    def pipes():
        i_r, i_w = os.pipe(); o_r, o_w = os.pipe()
        return i_r, i_w, o_r, o_w
    # (1) stdout, then the info JSON in two writes, process alive: info and stdout returned quickly
    p, pfd, _ = _sleeper(c)
    i_r, i_w, o_r, o_w = pipes()
    os.write(o_w, b"early-out")
    os.write(i_w, b'{"child-pid": ')

    def later():
        time.sleep(0.3); os.write(i_w, b'4242}')
    threading.Thread(target=later, daemon=True).start()
    box, took, alive = call(i_r, o_r, pfd, 20, 15)
    expect(not alive and "e" not in box, "(1) read did not end: alive=%s %s" % (alive, box.get("e")))
    expect(box["r"] == ({"child-pid": 4242}, b"early-out") and took < 10, "(1) got %r in %.1fs" % (box.get("r"), took))
    for fd in (i_r, i_w, o_r, o_w):
        os.close(fd)
    # (2) the info fd stays open, the started process exits: the read ends at the exit, not at the limit
    i_r, i_w, o_r, o_w = pipes()
    signal_child(p, signal.SIGKILL); p.wait(30)
    box, took, alive = call(i_r, o_r, pfd, 20, 15)
    expect(not alive and "e" not in box and box["r"][0] is None and took < 10,
           "(2) the exit of the started process did not end the read: alive=%s %r %s %.1fs" % (alive, box.get("r"), box.get("e"), took))
    os.close(pfd)
    for fd in (i_r, i_w, o_r, o_w):
        os.close(fd)
    # (3) EOF on the info fd with no JSON, process alive: the read ends at the EOF
    p, pfd, _ = _sleeper(c)
    i_r, i_w, o_r, o_w = pipes()
    os.write(i_w, b"not json"); os.close(i_w)
    box, took, alive = call(i_r, o_r, pfd, 20, 15)
    expect(not alive and "e" not in box and box["r"] == (None, b"") and took < 10,
           "(3) EOF on the info fd did not end the read: alive=%s %r %s %.1fs" % (alive, box.get("r"), box.get("e"), took))
    # (4) nothing at all: the read ends at the limit (about 1 s), not later
    i_r2, i_w2 = os.pipe()
    box, took, alive = call(i_r2, o_r, pfd, 1.0, 15)
    if alive:
        os.write(i_w2, b"{}")  # release a read stuck past its limit, then fail
    expect(not alive and "e" not in box and box["r"] == (None, b"") and took < 8,
           "(4) the limit did not end the read: alive=%s %r %s %.1fs" % (alive, box.get("r"), box.get("e"), took))
    # (5) the inner's stdout closes while the info is still pending: the read keeps waiting for the info and gets it
    i_r3, i_w3 = os.pipe(); o_r3, o_w3 = os.pipe()
    os.write(o_w3, b"bye"); os.close(o_w3)

    def later2():
        time.sleep(0.5); os.write(i_w3, b'{"child-pid": 7}')
    threading.Thread(target=later2, daemon=True).start()
    reads = []

    def counting_read(fd, n):
        reads.append(fd)
        return os.read(fd, n)
    mod.os = _OsProxy(read=counting_read)
    box, took, alive = call(i_r3, o_r3, pfd, 20, 15)
    mod.os = os
    expect(not alive and "e" not in box and box["r"] == ({"child-pid": 7}, b"bye"),
           "(5) stdout EOF before the info: alive=%s %r %s" % (alive, box.get("r"), box.get("e")))
    # the closed stdout is read to its EOF once and then left alone (not re-read on every poll while the info is pending)
    expect(reads.count(o_r3) <= 3, "(5) the closed stdout was read %d times while the info was pending" % reads.count(o_r3))
    # (6) the limit is already over but the info is in the pipe (writer closed): the drain reads it to EOF and returns it;
    # (7) the same with the writer still open: the drain stops when the pipe is empty
    for closed in (True, False):
        i_r4, i_w4 = os.pipe(); o_r4, o_w4 = os.pipe()
        os.write(i_w4, b'{"child-pid": 9}')
        if closed:
            os.close(i_w4)
        box, took, alive = call(i_r4, o_r4, pfd, 0, 15)
        expect(not alive and "e" not in box and box["r"] == ({"child-pid": 9}, b""),
               "(%d) info waiting in the pipe at the limit was not drained: alive=%s %r %s" % (6 if closed else 7, alive, box.get("r"), box.get("e")))
        for fd in (i_r4, o_r4, o_w4) + (() if closed else (i_w4,)):
            os.close(fd)
    signal_child(p, signal.SIGKILL); p.wait(30); os.close(pfd)
    for fd in (i_r, o_r, o_w, i_r2, i_w2, i_r3, i_w3, o_r3):
        os.close(fd)


def _fds():
    return sorted(os.listdir("/proc/self/fd"))


@case("U_descends_from_stops_at_init")
def _(c):
    # K_descends_from_test_2: the walk ends at init (ppid <= 1) and never reads pid 1's parent: pid 0 is no process, so it is
    # never reported as an ancestor, and no /proc entry past init is read
    mod = load_mod(c)
    chain, reads = {50: "40", 40: "1", 1: "0"}, []

    def status(pid):
        reads.append(pid)
        if pid not in chain:
            raise OSError(2, "No such process")
        return {"PPid": [chain[pid]]}
    mod._proc_status = status
    expect(mod._descends_from(50, 40) is True and reads == [50], "control: the direct parent: %s" % reads)
    del reads[:]
    expect(mod._descends_from(50, 0) is False, "pid 0 was reported an ancestor of 50 (the walk went past init)")
    expect(reads == [50, 40], "the walk read past init: %s" % reads)
    del reads[:]
    expect(mod._descends_from(50, 999) is False and reads == [50, 40], "an absent top: %s" % reads)
    # K_descends_from_except_1: an unreadable or malformed /proc status ends the walk as "not a descendant", never an exception
    for bad in (77, 60, 61):
        chain.update({60: None, 61: "x"})
        mod._proc_status = (lambda pid, s=status: {"Name": ["n"]} if pid == 60 else s(pid))
        expect(mod._descends_from(bad, 40) is False, "an unreadable /proc for %d was not 'not a descendant'" % bad)


@case("U_pin_child_refusal_closes_its_pidfd")
def _(c):
    # K_pin_child_effect_3: a pid that fails a check is refused AND the pidfd taken on it is closed (no fd leaks per refusal)
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    os.close(sfd)
    r, w = os.pipe()
    try:
        before = _fds()
        for _ in range(3):
            pfd, state, why = mod.pin_child(s.pid, os.getpid(), r, str(c.h))
            expect(pfd is None and state == "unverified" and "failed" in (why or ""), "control: the sleeper was not refused: %s %s" % (state, why))
        after = _fds()
        expect(after == before, "refusals leaked fds: %s -> %s" % (before, after))
    finally:
        os.close(r); os.close(w)
        signal_child(s, signal.SIGKILL); s.wait(timeout=60)


@case("U_send_kill_error_is_not_a_kill")
def _(c):
    # K_send_kill_except_1: pidfd_send_signal raising (not a pidfd; a reaped process) is reported False, never raised
    mod = load_mod(c)
    nf = os.open("/dev/null", os.O_RDONLY)
    try:
        expect(mod._send_kill(nf) is False, "a non-pidfd was reported killed")
    finally:
        os.close(nf)
    q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL); c.procs.append(q)
    qfd = os.pidfd_open(q.pid)
    try:
        q.wait(timeout=60)
        expect(mod._send_kill(qfd) is False, "a reaped process was reported killed")
    finally:
        os.close(qfd)


@case("U_kill_now_skips_an_exited_process")
def _(c):
    # K_kill_now_operand_1/3/4: an exited (zombie, still signalable) verified or started process is not killed again and not
    # reported killed; without a pidfd on the started process nothing is polled or sent
    mod = load_mod(c)
    q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL); c.procs.append(q)
    qfd = os.pidfd_open(q.pid)
    try:
        expect(mod.pidfd_exited(qfd, 60), "control: the child never exited")
        expect(mod._send_kill(qfd) is True, "control: a zombie child should still take a signal (else this case proves nothing)")
        L = mod.new_life(); L.update(cfd=qfd, cstate="verified")
        mod._kill_now(L)
        expect(L["killed"] == [], "an exited verified process was reported killed: %s" % L["killed"])
        L = mod.new_life(); L.update(proc_pfd=qfd, cstate="unverified")
        mod._kill_now(L)
        expect(L["killed"] == [], "an exited started process was reported killed: %s" % L["killed"])
        L = mod.new_life(); L.update(cstate="unverified")
        mod._kill_now(L)  # no pidfd at all: must not poll None
        expect(L["killed"] == [], "nothing to kill, yet: %s" % L["killed"])
    finally:
        os.close(qfd)
        q.wait(timeout=60)


@case("U_start_sandbox_closes_its_pipe")
def _(c):
    # K_start_sandbox_effect_5/6, K_start_sandbox_test_2: both ends of the --info-fd pipe are closed on every path: a start that
    # fails (no such program) and a start whose program reports a child-pid that is then refused
    mod = load_mod(c)
    mod._SIG.update(got=None, kill=None)
    r, w = os.pipe()
    fake = c.fx("fake_bwrap")
    fake.write_text("#!%s -I\nimport os, sys\nos.write(int(sys.argv[2]), b'{\"child-pid\": 1}')\n" % sys.executable)
    fake.chmod(0o700)
    try:
        before = _fds()
        try:
            mod.start_sandbox(mod.new_life(), [str(c.fx("no_such_program")), "x"], dict(os.environ), r, str(c.h))
            expect(False, "control: a missing program started")
        except OSError:
            pass
        expect(_fds() == before, "a failed start leaked fds: %s -> %s" % (before, _fds()))
        L = mod.new_life()
        pre = mod.start_sandbox(L, [str(fake), "x"], dict(os.environ), r, str(c.h))
        expect(L["child_pid"] == 1 and L["cstate"] == "unverified", "control: the fake's child-pid: %s" % L)
        probs = mod.stop_sandbox(L)
        expect(L["proc"].returncode == 0 and L["dead"] is False, "lifecycle: %s %s" % (L, probs))
        expect(_fds() == before, "a completed start and stop leaked fds: %s -> %s" % (before, _fds()))
        # K_start_sandbox_test_3: no child-pid at all is named as such, not passed on to pin_child as a pid
        fake.write_text("#!%s -I\nimport os, sys\nos.write(int(sys.argv[2]), b'{}')\n" % sys.executable)
        L = mod.new_life()
        mod.start_sandbox(L, [str(fake), "x"], dict(os.environ), r, str(c.h))
        expect(L["child_pid"] is None and L["cstate"] == "none" and L["why"] == "bwrap reported no child-pid", "no child-pid: %s" % L)
        mod.stop_sandbox(L)
        expect(_fds() == before, "the no-child-pid path leaked fds: %s -> %s" % (before, _fds()))
    finally:
        mod._SIG.update(got=None, kill=None)
        os.close(r); os.close(w)


@case("U_stop_sandbox_reap_paths")
def _(c):
    # K_stop_sandbox_except_1, effect_4, effect_5: a started process that does not end within the reap wait is SIGKILLed through
    # its pidfd and then reaped (no 'not reaped' problem); K_stop_sandbox_operand_2: an exited (zombie, still signalable)
    # verified process is not killed again nor reported killed
    mod = load_mod(c)
    mod.REAP_WAIT_S, mod.DEATH_WAIT_S = 1.0, 1.0
    s, sfd, tok = _sleeper(c)
    L = mod.new_life(); L.update(proc=s, proc_pfd=sfd, cstate="unverified", why="test")
    probs = mod.stop_sandbox(L)
    expect(L["killed"] == ["started process"] and s.returncode == -signal.SIGKILL, "a hanging started process: %s rc=%s" % (L, s.returncode))
    expect(not any("was not reaped" in p for p in probs) and L["proc_pfd"] is None, "reap: %s %s" % (probs, L))
    q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL); c.procs.append(q)
    qfd = os.pidfd_open(q.pid)
    try:
        expect(mod.pidfd_exited(qfd, 60), "control: the child never exited")
        L = mod.new_life(); L.update(cfd=qfd, cstate="verified")
        probs = mod.stop_sandbox(L)
        expect(L["killed"] == [] and L["dead"] is True and L["cfd"] is None and probs == [], "an exited verified process: %s %s" % (L, probs))
    finally:
        q.wait(timeout=60)


@case("U_outer_lifecycle_paths")
def _(c):
    # K_outer_effect_3 / effect_5: the outer closes every fd it opens on the sandbox base (the upper dir fds, the message pipe's
    # read end) even when the start fails; K_outer_test_6: a stop signal before the start leaves no started process, the outer
    # refuses and removes the base; K_outer_test_10 / effect_10: a sandboxed process not proven dead leaves the base in place and
    # the refusal says so
    mod, fh, fake, ev = fake_home_mod(c)
    mod.tempfile = types.SimpleNamespace(gettempdir=lambda: str(c.tmp), mkdtemp=tempfile.mkdtemp)
    ev_log = []  # ordered ("open", fd, path) / ("pipe", r, w) / ("close", fd): fd numbers are reused, so order matters

    def o_open(path, flags, *a, **k):
        fd = os.open(path, flags, *a, **k)
        ev_log.append(("open", fd, str(path)))
        return fd

    def o_close(fd):
        ev_log.append(("close", fd))
        return os.close(fd)

    def o_pipe():
        r, w = os.pipe(); ev_log.append(("pipe", r, w)); return r, w

    def closed_after(i, fd):
        return any(e == ("close", fd) for e in ev_log[i + 1:])
    mod.os = _OsProxy(open=o_open, close=o_close, pipe=o_pipe)

    def run_outer(stub):
        mod.start_sandbox = stub
        a = types.SimpleNamespace(out=str(ev / ("run_" + secrets.token_hex(3))), timeout=60, iterations=1, only=["P01"], spacing=0)
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            try:
                rc = mod.outer(a, ["--out", a.out])
            except RuntimeError:
                rc = "raised"
        mod._SIG.update(got=None, kill=None)
        return rc, err.getvalue(), pathlib.Path(a.out)

    def bases():
        return sorted(n for n in os.listdir(c.tmp) if n.startswith("pi_matrix_sbx_"))

    def raising(L, *a):
        raise RuntimeError("stub start")
    rc, err, out = run_outer(raising)
    expect(rc == "raised", "control: the stub start was not reached: %r %s" % (rc, err[-300:]))
    uppers = [(i, e[1]) for i, e in enumerate(ev_log) if e[0] == "open" and "pi_matrix_sbx_" in e[2]]
    pipes = [(i, e[1], e[2]) for i, e in enumerate(ev_log) if e[0] == "pipe"]
    expect(uppers and pipes, "control: no upper dir fd or pipe was opened (this case proves nothing): %s" % ev_log)
    expect(all(closed_after(i, fd) for i, fd in uppers), "upper dir fds left open: %s" % ev_log)
    expect(all(closed_after(i, r) and closed_after(i, w) for i, r, w in pipes), "message pipe fds left open: %s" % ev_log)
    expect(bases() == [], "the base of a failed start was left: %s" % bases())

    def signalled(L, *a):
        mod._SIG["got"] = signal.SIGTERM
        return b""
    rc, err, out = run_outer(signalled)
    expect(rc == 2 and "received signal %d" % signal.SIGTERM in err, "a stop before the start: rc %r %s" % (rc, err[-300:]))
    expect(bases() == [], "the base of an unstarted run was left: %s" % bases())

    def undead(L, *a):
        q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE)
        c.procs.append(q); L["proc"] = q
        mod._SIG["got"] = signal.SIGTERM
        return b""
    rc, err, out = run_outer(undead)
    left = bases()
    try:
        refusal = [json.loads(p.read_text()) for p in out.rglob("outer_refusal.json")]
        expect(rc == 2 and len(left) == 1 and refusal, "control: an unverified run: rc %r left %s refusal %s %s" % (rc, left, refusal, err[-300:]))
        probs = refusal[0].get("problems") or []
        expect(any("is left in place (its users are not proven dead)" in p for p in probs), "the left base is not reported: %s" % probs)
    finally:
        for n in left:
            mod.rm_sandbox(str(c.tmp / n), "pi_matrix_sbx_")


@case("U_stop_sandbox_unreapable_is_reported")
def _(c):
    # K_stop_sandbox_except_2 / effect_6: a started process that is not reaped even after its SIGKILL is reported as such (the
    # second wait's timeout is caught, never raised) and nothing is reported dead
    mod = load_mod(c)
    mod.REAP_WAIT_S, mod.DEATH_WAIT_S = 0.1, 0.1

    class Stuck:
        pid, returncode, stdout = 4242, None, None

        def __init__(self):
            self.sent, self.waits = [], 0

        def wait(self, timeout=None):
            self.waits += 1
            raise subprocess.TimeoutExpired("stuck", timeout)

        def send_signal(self, sig):
            self.sent.append(sig)
    p = Stuck()
    L = mod.new_life(); L.update(proc=p, cstate="unverified", why="test")
    probs = mod.stop_sandbox(L)
    expect(p.sent == [signal.SIGKILL] and p.waits == 2 and L["killed"] == ["started process"], "control: %s %s %s" % (p.sent, p.waits, L))
    expect("the started process (pid 4242) was not reaped" in probs and L["dead"] is False, "an unreaped process: %s %s" % (probs, L))


@case("U_outer_agent_overlay_and_fresh_signal_state")
def _(c):
    # K_outer_operand_1 / operand_2: the agent dir gets its own overlay only when it is outside the home AND is a directory;
    # K_outer_effect_1: a signal recorded before this run does not reach it (the outer starts with no signal and no kill hook)
    mod, fh, fake, ev = fake_home_mod(c)
    mod.tempfile = types.SimpleNamespace(gettempdir=lambda: str(c.tmp), mkdtemp=tempfile.mkdtemp)
    seen = []

    def stub(L, cmd, *a):
        seen.append((list(cmd), mod._SIG["got"], mod._SIG["kill"]))
        raise RuntimeError("stub start")
    mod.start_sandbox = stub
    inside = fh / ".pi" / "agent"; inside.mkdir(parents=True, exist_ok=True)
    outside_missing = c.base / ("no_agent_" + secrets.token_hex(3))
    c.agent.mkdir(parents=True, exist_ok=True)
    for agent, own in ((c.agent, True), (inside, False), (outside_missing, False)):
        mod.AGENT = agent
        mod._SIG.update(got=signal.SIGTERM, kill=None)  # a stale signal from before this run
        a = types.SimpleNamespace(out=str(ev / ("run_" + secrets.token_hex(3))), timeout=60, iterations=1, only=["P01"], spacing=0)
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            try:
                mod.outer(a, ["--out", a.out])
            except RuntimeError:
                pass
        mod._SIG.update(got=None, kill=None)
        expect(seen, "control: the stub start was not reached for %s: %s" % (agent, err.getvalue()[-300:]))
        cmd, got, kill = seen.pop()
        has = str(os.path.realpath(agent)) in cmd and any(x.endswith("/u2") for x in cmd)
        expect(has is own, "agent %s: own overlay %s, want %s (cmd %s)" % (agent, has, own, cmd))
        expect(got is None and kill is None, "a stale signal state reached the run: got %r kill %r" % (got, kill))


# ------------------------------------------------------------------ round-4 units: the reviewer's surviving mutants (RX2, RX4, RX6,
# RX8, RX10), the pidfd POLLNVAL defect (F8), the byte budget (F7), the cgroup-aware CPU count (F12), handler lifetime (F9).
# Each is DETERMINISTIC (no timing race, no dependence on the host's session mounts): it drives the function through the one
# ordering or magnitude the mutant changes.
def _run_outer(mod, ev, stub, c):
    """The harness's outer, in process, with start_sandbox replaced by `stub`; (rc or 'raised', stderr, out path)."""
    mod.start_sandbox = stub
    a = types.SimpleNamespace(out=str(ev / ("run_" + secrets.token_hex(3))), timeout=60, iterations=1, only=["P01"], spacing=0)
    err = io.StringIO()
    with contextlib.redirect_stderr(err):
        try:
            rc = mod.outer(a, ["--out", a.out])
        except RuntimeError:
            rc = "raised"
    return rc, err.getvalue(), pathlib.Path(a.out)


@case("U_pidfd_exited_is_not_true_for_a_bad_fd")
def _(c):
    # F8: a closed fd polls POLLNVAL; the death proof must not read that as 'exited' (the process below is alive)
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    f = os.pidfd_open(s.pid)
    try:
        expect(mod.pidfd_exited(f, 0) is False, "control: a live process through an OPEN pidfd reported exited")
        os.close(f)
        expect(mod.pidfd_exited(f, 0) is False, "a CLOSED fd number reported a live process as exited (POLLNVAL read as an exit)")
        expect(mod.pidfd_exited(-1 & 0x7fffffff, 0) is False, "an out-of-range fd number reported exited")
        expect(os.waitpid(s.pid, os.WNOHANG) == (0, 0), "control: the process must still be alive")
        signal.pidfd_send_signal(sfd, signal.SIGKILL)
        expect(mod.pidfd_exited(sfd, 30) is True, "control: an OPEN pidfd on a killed process must report exited")
    finally:
        try:
            os.close(f)
        except OSError:
            pass
        signal_child(s, signal.SIGKILL)
        s.wait(timeout=60)


@case("U_death_wait_has_the_full_magnitude")
def _(c):
    # RX2: the death proof waits the WHOLE bound before it gives up on a process that does not die (not a tenth of it, not ten
    # times it); the direction alone (U_death_wait_is_a_real_bound) does not pin the unit
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL); c.procs.append(q)
    mod._send_kill = lambda pfd: True  # claims the kill; the sleeper keeps running
    bound = 2.0
    mod.DEATH_WAIT_S = bound
    L = mod.new_life(); L.update(proc=q, proc_pfd=os.pidfd_open(q.pid), cfd=sfd, cstate="verified", child_pid=s.pid)
    try:
        t0 = time.monotonic()
        probs = mod.stop_sandbox(L)
        took = time.monotonic() - t0
        expect(L["dead"] is False and "the sandboxed process was not proven dead" in probs, "control: a live process was proven dead: %s" % probs)
        expect(bound * 0.9 <= took <= bound + 8.0, "the death wait lasted %.2f s for a bound of %.1f s" % (took, bound))
    finally:
        signal_child(s, signal.SIGKILL); s.wait(timeout=60)


def _outer_stub_world(c):
    mod, fh, fake, ev = fake_home_mod(c)
    mod.tempfile = types.SimpleNamespace(gettempdir=lambda: str(c.tmp), mkdtemp=tempfile.mkdtemp)

    def reaches_start(L, *a):
        raise RuntimeError("stub start")
    return mod, ev, reaches_start


@case("U_temp_root_fs_unreadable_or_foreign_is_refused")
def _(c):
    # RX4: the file-system type of the temp root being UNREADABLE (None) or anything but tmpfs is a refusal that creates nothing;
    # only a readable 'tmpfs' reaches the start (the control)
    mod, ev, reaches_start = _outer_stub_world(c)
    for fs, refused in ((None, True), ("ext4", True), ("overlay", True), ("", True), ("tmpfs", False)):
        mod.temp_root_fstype = lambda tmp, fs=fs: fs
        before = sorted(os.listdir(c.tmp))
        rc, err, out = _run_outer(mod, ev, reaches_start, c)
        if refused:
            expect(rc == 2 and "not tmpfs" in err and sorted(os.listdir(c.tmp)) == before and not out.exists(),
                   "fs %r was not refused first: rc %r %s" % (fs, rc, err[-250:]))
            expect(("an unreadable mount" in err) == (fs in (None, "")), "fs %r: unreadable-mount wording %s" % (fs, err[-250:]))
        else:
            expect(rc == "raised", "control: fs tmpfs did not reach the start: rc %r %s" % (rc, err[-250:]))


@case("U_arming_comes_before_the_pending_check")
def _(c):
    # RX6 / F2: a stop signal that arrives AFTER start_sandbox's last look at the pending signal but BEFORE the kill is armed is
    # lost unless the check comes after the arming. The signal is delivered at the instant the kill hook is assigned.
    mod = load_mod(c)
    fake = c.base / "fake_bwrap"
    fake.write_text("#!%s -I\nimport os, sys, time\nos.write(int(sys.argv[2]), b'{\"child-pid\": 1}')\ntime.sleep(60)\n" % sys.executable)
    fake.chmod(0o700)
    mod.REAP_WAIT_S, mod.DEATH_WAIT_S = 3.0, 3.0

    class SigBox(dict):
        def __setitem__(self, k, v):
            if k == "kill" and v is not None:
                mod._on_signal(signal.SIGTERM, None)  # the handler runs here: the hook is still the old one (None)
            dict.__setitem__(self, k, v)
    mod._SIG = SigBox(got=None, kill=None)
    r, w = os.pipe()
    L = mod.new_life()
    try:
        mod.start_sandbox(L, [str(fake), "x"], dict(os.environ), r, str(c.h))
        expect(mod._SIG["got"] == signal.SIGTERM, "control: the stop signal was not delivered")
        expect(L["cstate"] == "unverified" and L["proc"] is not None, "control: the fake bwrap was not started and refused: %s" % L)
        expect(L["killed"] == ["started process"], "the stop signal that came before the arming was not acted on: %s" % L["killed"])
    finally:
        probs = mod.stop_sandbox(L) if L["proc"] is not None else []
        os.close(r); os.close(w)
    expect(L["proc"] is None or L["proc"].returncode == -signal.SIGKILL, "the started process was not killed: %s" % L["proc"].returncode)


@case("U_pin_child_checks_exit_after_the_proc_reads")
def _(c):
    # RX8: pin_child's 'exited' check comes AFTER the /proc reads (a pid whose process ended while /proc was read must not be
    # verified: the pid could have been reused). The process is killed during the read of its status.
    mod = load_mod(c)
    s, sfd, tok = _sleeper(c)
    real = mod._proc_status
    done = []

    def killing_status(pid):
        st = real(pid)
        if not done:
            done.append(pid)
            fd = os.pidfd_open(pid)
            signal.pidfd_send_signal(fd, signal.SIGKILL)
            expect(mod.pidfd_exited(fd, 30), "control: the child did not end")
            os.close(fd)
        return st
    mod._proc_status = killing_status
    try:
        pfd, state, why = mod.pin_child(s.pid, os.getpid(), 3, str(c.h))
        expect(pfd is None and state == "unverified" and "exited before it could be verified" in (why or ""),
               "a process that ended during the /proc reads was not refused as exited: %s %r" % (state, why))
        expect(done == [s.pid], "control: the kill hook ran %s" % done)
    finally:
        s.wait(timeout=60)


@case("U_stop_sandbox_disarms_before_closing_fds")
def _(c):
    # RX10 / NEW-A: stop_sandbox disarms the kill hook BEFORE it closes the pidfds. A stop signal delivered right after the
    # verified pidfd was closed, while an unrelated process's pidfd has taken the same fd number, must not reach that process.
    mod = load_mod(c)
    mod.REAP_WAIT_S, mod.DEATH_WAIT_S = 0.5, 10.0
    started, sfd1, t1 = _sleeper(c)
    inner, cfd, t2 = _sleeper(c)
    decoy, dfd, t3 = _sleeper(c)
    os.close(sfd1); os.close(dfd)
    L = mod.new_life(); L.update(proc=started, proc_pfd=os.pidfd_open(started.pid), cfd=cfd, cstate="verified", child_pid=inner.pid)
    cfd_num = cfd
    mod._SIG = {"got": None, "kill": (lambda: mod._kill_now(L))}  # armed, as start_sandbox leaves it
    fired = []

    def close(fd):
        os.close(fd)
        if fd == cfd_num and not fired:
            fired.append(fd)
            d = os.pidfd_open(decoy.pid)
            if d != cfd_num:
                os.dup2(d, cfd_num)
                os.close(d)
            mod._on_signal(signal.SIGTERM, None)
    mod.os = _OsProxy(close=close)
    try:
        probs = mod.stop_sandbox(L)
        expect(fired == [cfd_num], "control: the verified pidfd was never closed through the hook: %s" % fired)
        expect(L["dead"] is True, "control: the sandboxed process was not proven dead: %s %s" % (L, probs))
        time.sleep(0.3)
        expect(decoy.poll() is None, "a stop signal after the close killed an UNRELATED process through a reused fd number")
    finally:
        mod.os = os
        try:
            os.close(cfd_num)
        except OSError:
            pass
        for q in (started, inner, decoy):
            if q.returncode is None:  # stop_sandbox reaped `started`; a reaped pid is never signalled (it could be reused)
                signal_child(q, signal.SIGKILL)
            q.wait(timeout=60)


@case("U_handlers_stay_until_the_writes_are_done")
def _(c):
    # F9: the stop-signal handlers are installed for the removal of the base and for the evidence writes, not only for the run
    mod, ev, reaches_start = _outer_stub_world(c)
    seen = {}
    real_rm, real_write = mod.rm_sandbox, mod.write_files

    def rm(*a):
        seen["rm"] = signal.getsignal(signal.SIGTERM) is mod._on_signal
        return real_rm(*a)

    def wf(*a):
        seen["write"] = (signal.getsignal(signal.SIGTERM) is mod._on_signal and signal.getsignal(signal.SIGHUP) is mod._on_signal)
        return real_write(*a)
    mod.rm_sandbox, mod.write_files = rm, wf
    rc, err, out = _run_outer(mod, ev, reaches_start, c)
    expect(rc == "raised" and seen.get("rm") is True, "the handler was not in place while the base was removed: %s %s" % (seen, err[-200:]))

    def signalled(L, *a):
        mod._SIG["got"] = signal.SIGTERM
        return b""
    rc, err, out = _run_outer(mod, ev, signalled, c)
    expect(rc == 2 and seen.get("write") is True, "the handlers were not in place during the evidence writes: %s %s" % (seen, err[-200:]))
    expect(signal.getsignal(signal.SIGTERM) is not mod._on_signal and signal.getsignal(signal.SIGHUP) is not mod._on_signal,
           "the handlers were not restored at the very end")


@case("U_byte_budget_floor_and_refusal")
def _(c):
    # F7: the outer refuses, creating nothing, when the temp root's file system or the host's memory lacks budget + floor bytes
    mod, ev, reaches_start = _outer_stub_world(c)
    mi = c.base / "meminfo"
    GiB = 1024 ** 3
    need = mod.BYTE_BUDGET + mod.FREE_FLOOR
    expect(mod.BYTE_BUDGET >= GiB and mod.FREE_FLOOR >= GiB, "the budget and the floor are not at least 1 GiB: %d %d" % (mod.BYTE_BUDGET, mod.FREE_FLOOR))

    def sv(free):
        return types.SimpleNamespace(f_bavail=free // 4096, f_frsize=4096)

    def world(free, avail_kib, mem=True):
        mi.write_text(("MemTotal: 1 kB\nMemAvailable: %d kB\n" % avail_kib) if mem else "MemTotal: 1 kB\n")
        mod.MEMINFO = str(mi)
        mod.os = _OsProxy(statvfs=lambda p: sv(free))
    ok_kib = (need + GiB) // 1024
    world(need + GiB, ok_kib)
    expect(mod.tmp_space_problem(c.tmp, mod.BYTE_BUDGET, mod.FREE_FLOOR) is None, "control: enough space was refused")
    world(need - 4096, ok_kib)
    p1 = mod.tmp_space_problem(c.tmp, mod.BYTE_BUDGET, mod.FREE_FLOOR)
    expect(p1 and "bytes free" in p1, "too little disk space was accepted: %r" % p1)
    world(need + GiB, (need - 1024) // 1024)
    p2 = mod.tmp_space_problem(c.tmp, mod.BYTE_BUDGET, mod.FREE_FLOOR)
    expect(p2 and "memory available" in p2, "too little available memory was accepted: %r" % p2)
    world(need + GiB, ok_kib, mem=False)
    p3 = mod.tmp_space_problem(c.tmp, mod.BYTE_BUDGET, mod.FREE_FLOOR)
    expect(p3 and "cannot be read" in p3, "an unreadable MemAvailable was accepted: %r" % p3)
    mod.MEMINFO = str(c.base / "no_such_meminfo")
    mod.os = _OsProxy(statvfs=lambda p: sv(need + GiB))
    expect("cannot be read" in (mod.tmp_space_problem(c.tmp, mod.BYTE_BUDGET, mod.FREE_FLOOR) or ""), "a missing meminfo was accepted")
    mod.MEMINFO = str(mi)
    mod.os = _OsProxy(statvfs=lambda p: (_ for _ in ()).throw(OSError(5, "no statvfs")))
    expect("cannot be read" in (mod.tmp_space_problem(c.tmp, mod.BYTE_BUDGET, mod.FREE_FLOOR) or ""), "a failing statvfs was accepted")
    # through the outer: nothing is created, the start is never reached
    for free, kib in ((need - 4096, ok_kib), (need + GiB, (need - 1024) // 1024)):
        world(free, kib)
        before = sorted(os.listdir(c.tmp))
        rc, err, out = _run_outer(mod, ev, reaches_start, c)
        expect(rc == 2 and "less than the byte budget" in err and sorted(os.listdir(c.tmp)) == before and not out.exists(),
               "a temp root without room was not refused first: rc %r %s" % (rc, err[-250:]))
    world(need + GiB, ok_kib)
    rc, err, out = _run_outer(mod, ev, reaches_start, c)
    expect(rc == "raised", "control: a temp root with room did not reach the start: rc %r %s" % (rc, err[-250:]))


@case("U_byte_budget_monitor_and_used_bytes")
def _(c):
    # F7: used_bytes counts what is allocated under the base without following symlinks; the monitor marks the life over budget and
    # kills through the armed hook once the budget is passed, and does nothing while it is not
    mod = load_mod(c)
    base = c.base / "ubase"; (base / "d").mkdir(parents=True)
    big = c.base / "outside_big"; big.write_bytes(os.urandom(4 * 1024 * 1024))
    (base / "d" / "f").write_bytes(os.urandom(1024 * 1024))
    (base / "link").symlink_to(big)
    (base / "dlink").symlink_to(c.base)
    used = mod.used_bytes(str(base))
    expect(1024 * 1024 <= used < 2 * 1024 * 1024, "used_bytes %d: the 1 MiB file is missed or a symlink was followed" % used)
    expect(mod.used_bytes(str(c.base / "no_such_dir")) == 0, "an unreadable base did not count 0")
    L = mod.new_life(); calls = []
    mod._SIG = {"got": None, "kill": lambda: calls.append(1)}
    stop, t = mod.start_budget_monitor(L, str(base), 10 * 1024 * 1024, interval=0.05)
    time.sleep(0.6)
    stop.set(); t.join(timeout=10)
    expect(L["over_budget"] is False and not calls and not t.is_alive(), "control: the monitor fired under budget: %s %s" % (L["over_budget"], calls))
    stop, t = mod.start_budget_monitor(L, str(base), 1024 * 1024 // 2, interval=0.05)
    expect(wait_for(lambda: L["over_budget"] and calls, 60), "the monitor did not mark the life over budget and kill: %s %s" % (L["over_budget"], calls))
    stop.set(); t.join(timeout=10)
    expect(calls == [1], "the kill hook ran %s times, want once (the monitor ends after it kills)" % len(calls))
    L2 = mod.new_life(); mod._SIG = {"got": None, "kill": None}
    stop, t = mod.start_budget_monitor(L2, str(base), 1024, interval=0.05)  # no armed hook: marked over budget, nothing to call
    expect(wait_for(lambda: L2["over_budget"], 60), "an over-budget run was not marked when no kill hook was armed")
    stop.set(); t.join(timeout=10)


@case("U_over_budget_run_is_refused")
def _(c):
    # F7: a run the monitor marked over budget is refused with that reason (not reported as a timeout or accepted)
    mod, ev, reaches_start = _outer_stub_world(c)

    def over(L, *a):
        q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE); c.procs.append(q)
        L.update(proc=q, proc_pfd=os.pidfd_open(q.pid), cfd=os.pidfd_open(q.pid), cstate="verified", child_pid=q.pid, over_budget=True)
        return b""
    rc, err, out = _run_outer(mod, ev, over, c)
    refusal = [json.loads(p.read_text()) for p in out.rglob("outer_refusal.json")]
    expect(rc == 2 and refusal and "byte budget" in refusal[0].get("refused", ""), "an over-budget run: rc %r refusal %s %s" % (rc, refusal, err[-250:]))


@case("U_cpu_budget_honours_affinity_and_cgroup_quota")
def _(c):
    # F12: the usable CPU count is the affinity set capped by the tightest cgroup cpu.max quota on the path to the root
    mod = load_mod(c)
    root = c.base / "cg"; (root / "a" / "b").mkdir(parents=True)
    pc = c.base / "proc_cgroup"
    pc.write_text("12:cpu:/legacy\n0::/a/b\n")
    (root / "cpu.max").write_text("max 100000\n")
    (root / "a" / "cpu.max").write_text("max 100000\n")
    (root / "a" / "b" / "cpu.max").write_text("150000 100000\n")
    expect(mod.cgroup_cpu_quota(str(pc), str(root)) == 1.5, "own cgroup quota: %s" % mod.cgroup_cpu_quota(str(pc), str(root)))
    (root / "a" / "cpu.max").write_text("50000 100000\n")
    expect(mod.cgroup_cpu_quota(str(pc), str(root)) == 0.5, "the tighter ancestor quota was not taken")
    (root / "a" / "b" / "cpu.max").write_text("max 100000\n"); (root / "a" / "cpu.max").write_text("max 100000\n")
    expect(mod.cgroup_cpu_quota(str(pc), str(root)) is None, "'max' everywhere is no quota")
    pc.write_text("12:cpu:/legacy\n")
    expect(mod.cgroup_cpu_quota(str(pc), str(root)) is None, "a cgroup v1 file (no 0:: line) is no quota")
    expect(mod.cgroup_cpu_quota(str(c.base / "none"), str(root)) is None, "an unreadable cgroup file is no quota")
    mod.os = _OsProxy(**_cpu_over(16))
    expect(mod.cpu_budget(quota=1.5) == 2 and mod.cpu_budget(quota=0.2) == 1 and mod.cpu_budget(quota=64.0) == 16, "quota capping")
    mod.os = _OsProxy(**_cpu_over(4))
    expect(mod.cpu_budget(quota=1e9) == 4, "an affinity of 4 CPUs was not honoured (os.cpu_count would say %s)" % os.cpu_count())
    mod.os = _OsProxy(sched_getaffinity=lambda pid=0: (_ for _ in ()).throw(OSError(22, "x")), cpu_count=lambda: 6)
    expect(mod.cpu_budget(quota=1e9) == 6, "without an affinity the CPU count is used")
    mod.os = _OsProxy(sched_getaffinity=lambda pid=0: (_ for _ in ()).throw(OSError(22, "x")), cpu_count=lambda: None)
    expect(mod.cpu_budget(quota=1e9) == 1, "no affinity and no CPU count gave %s" % mod.cpu_budget(quota=1e9))


@case("U_lifecycle_census_clean")
def _(c):
    # the census of the lifecycle class (pi_lifecycle_census.py) sees every scope function of THIS harness, every derived mutant
    # applies to it, and its control needles work: a missing scope function and a missing known atom make it BLIND, a stale
    # EQUIVALENT entry is reported
    spec = importlib.util.spec_from_file_location("census_%s" % secrets.token_hex(4), HERE / "pi_lifecycle_census.py")
    cen = importlib.util.module_from_spec(spec); spec.loader.exec_module(cen)
    src = pathlib.Path(c.h).read_text()
    atoms, probs, blind = cen.census(src)
    expect(not probs and not blind and len(atoms) > 400, "census of the harness not clean: %d atoms, %s %s" % (len(atoms), probs, blind))
    kinds = {a["kind"] for a in atoms}
    want = {"test", "operand", "compif", "check", "except", "bound", "effect", "vcompare", "vbound", "arith", "numconst", "csub",
            "sigconst", "boolconst", "order", "defer"}
    expect(kinds == want, "an atom kind was never seen (or an unknown one appeared): %s" % (kinds ^ want))
    _, _, b = cen.census(src, cen.SCOPE + ("no_such_function_pi_logic",), parse=False)
    expect(any("no_such_function_pi_logic" in x for x in b), "control: a missing scope function did not make the census BLIND")
    for old, new, needle in (("signal.pidfd_send_signal(pfd, signal.SIGKILL)", "signal.pidfd_send_signal(pfd, 9)", "sigconst"),
                             ('    if fs != "tmpfs":', '    if fs:', "vcompare"),
                             ("po.poll(max(0, int(timeout * 1000)))", "po.poll(5000)", "arith")):
        expect(src.count(old) == 1, "control: the needle anchor %r is not unique" % old)
        _, _, b = cen.census(src.replace(old, new), parse=False)
        expect(any("needle not found" in x and needle in x for x in b), "control: removing a known %s atom did not make the census BLIND: %s" % (needle, b))
    cen.EQUIVALENT = {"no_such_function|test|x": "fixture"}
    _, p2, _ = cen.census(src, parse=False)
    expect(any("no_such_function|test|x" in x for x in p2), "control: a stale EQUIVALENT entry was not reported")
    # every kind is derived by a synthetic function (the instrument's own golden-TRUE fixture): each mutant applies and parses
    syn = ("import signal\n_SIG = {}\n\ndef f(x, L, pfd):\n    if x != 1 and x < 2:\n        L['a'] = 1\n"
           "        signal.pidfd_send_signal(pfd, signal.SIGKILL)\n    _SIG['kill'] = None\n    y = x * 10 + 3\n    t = L['k'][-1]\n"
           "    z = L['q'][:4]\n    ok = True\n    L.update(a=1)\n    return ok\n")
    cen.EQUIVALENT = {}
    sa, sp, sb = cen.census(syn, scope=("f",))
    sk = {a["kind"] for a in sa}
    expect(not sp and not sb and sk >= {"vcompare", "vbound", "arith", "numconst", "csub", "sigconst", "boolconst", "order", "defer", "test",
                                        "operand", "effect"}, "the synthetic function did not give every kind: %s %s %s" % (sorted(sk), sp, sb))
    texts = {(a["kind"], a["text"]) for a in sa}
    expect(("csub", "-1") in texts and ("csub", "4") in texts and ("numconst", "10") in texts and ("sigconst", "signal.SIGKILL") in texts,
           "a known synthetic atom was not found: %s" % sorted(texts))
    expect(not any(a["kind"] == "vcompare" and "no_such_text" in a["text"] for a in sa), "negative control: a fabricated atom was found")


@case("U_ns_proof_needs_both_ids")
def _(c):
    # RW5 / C_sandbox_proof_operand: a namespace id missing on EITHER side is a problem, not a pass
    mod = load_mod(c)
    msg = {"upper": "/nonexistent_pi_logic_u", "nonce": "n", "nonce_name": ".pi_matrix_nonce_x", "upper_agent": None, "agent_overlay": None}
    other = {"ipc": "ipc:[1]", "uts": "uts:[1]"}

    def ns_probs(outer_ns, mine):
        mod.ns_ids = lambda: mine
        return sorted(p.split()[0] for p in mod.sandbox_proof(dict(msg, outer_ns=outer_ns))["problems"] if " namespace not private (outer" in p)
    real = mod.ns_ids()
    expect(ns_probs(other, real) == [], "control: distinct ids gave a problem")
    expect(ns_probs({}, real) == ["ipc", "uts"], "outer ids missing: %s" % ns_probs({}, real))
    expect(ns_probs({"uts": "uts:[1]"}, real) == ["ipc"], "outer ipc missing")
    expect(ns_probs(other, {"ipc": None, "uts": real["uts"]}) == ["ipc"], "inner ipc missing")
    expect(ns_probs(other, other) == ["ipc", "uts"], "equal ids passed")


class Ctx:
    def __init__(self, harness, base):
        self.h, self.base = harness, base
        # the harness's temp root for this case (TMPDIR), on a tmpfs: its sandbox base goes here; removed by main (rm_tmpfs_child)
        self.tmp = pathlib.Path(tempfile.mkdtemp(prefix=TMPFS_PREFIX, dir=TMPFS_ROOT))
        self.agent = base / "agent"; self.agent.mkdir()
        self.cwd = base / "cwd"; self.cwd.mkdir()
        self.n = 0
        self.last_log = ""
        self.allow_left = False  # set by a case that expects (and asserts) a sandbox base left in self.tmp
        self.tokens, self.procs = [], []

    def fresh(self, stem):
        """A new path under the harness's temp root (an --out must be a strict descendant of it)."""
        self.n += 1
        return self.tmp / ("%s_%d" % (stem, self.n))

    def fx(self, stem):
        """A new path in the case's own dir (on the suite's TMPDIR): for fixtures the sandboxed inner reads."""
        self.n += 1
        return self.base / ("%s_%d" % (stem, self.n))

    def leftover(self):
        return sorted(n for n in os.listdir(self.tmp) if n.startswith("pi_matrix_sbx_"))

    def token(self, needle=None):
        """A command-line token watched after the case: any process of this uid still carrying it FAILs the case and is killed.
        Only a fresh random token or a path inside this case's own base dir is accepted, so a cleanup can never match a process
        of another case or of the host (an --out of '/' or of the home directory is a test INPUT, never a token)."""
        t = needle or "pi_logic_tok_" + secrets.token_hex(8)
        if not (re.fullmatch(r"pi_logic_tok_[0-9a-f]{16}", t) or any(t.startswith(str(d) + os.sep) for d in (self.base, self.tmp))):
            raise ValueError("refusing a cleanup token outside this case: %r" % t)
        self.tokens.append(t)
        return t

    def track_out(self, out):
        """Watch an --out the case made with fresh() (a direct child of the case's temp root); any other --out is left alone."""
        if os.path.dirname(str(out)) == str(self.tmp):
            self.token(str(out))

    def start(self, args, world, out=None, **kw):
        """The harness started in the background (stdout+stderr to a log file); returns (Popen, out, log path). The --out path
        is a token: the outer, bwrap and the inner carry it, so a sandboxed run that outlives the case FAILs it and is killed."""
        out = pathlib.Path(out) if out else self.fresh("out")
        self.track_out(out)
        log = self.fresh("log").with_suffix(".txt")
        with open(log, "wb") as lf:
            p = subprocess.Popen([sys.executable, "-I", str(self.h), "--out", str(out), "--iterations", "1", "--spacing", "0", *args],
                                 stdin=subprocess.DEVNULL, stdout=lf, stderr=lf, env=self.env(world, **kw))
        self.procs.append(p)
        return p, out, log

    def cleanup(self):
        """Kills what the case left running: processes this suite started (it is their parent, so the pid cannot be recycled
        before it reaps them) and any process of this uid still carrying a token (kill_checked). Each through a pidfd."""
        for p in self.procs:
            if p.poll() is None:
                try:
                    signal_child(p, signal.SIGKILL)
                except OSError:
                    pass
                p.wait(timeout=60)
        for t in self.tokens:
            for pid in procs_with(t):
                kill_checked(pid, t)

    def pkg(self, version="1.8.0"):
        k = self.fx("pkg_" + version); (k / "dist/core").mkdir(parents=True)
        (k / "package.json").write_text(json.dumps({"name": "@earendil-works/pi-coding-agent", "version": version}))
        shutil.copy(FAKE / "fake_auth_storage.mjs", k / "dist/core/auth-storage.js")
        return k

    def world(self, **w):
        w.setdefault("pi_version", "1.8.0"); w.setdefault("real_agent", str(self.agent))
        p = self.fx("world").with_suffix(".json"); p.write_text(json.dumps(w)); return p

    def bin_dir(self, bwrap_src=None):
        """A PATH dir holding node, git and python3 (links to the real tools) and, optionally, a bwrap of our own."""
        d = self.fx("bin"); d.mkdir()
        for t in ("node", "git", "python3"):
            (d / t).symlink_to(shutil.which(t))
        if bwrap_src:
            (d / "bwrap").write_text(bwrap_src); (d / "bwrap").chmod(0o755)
        return d

    def perturbed(self, ops, **extra):
        src = PERTURB_BWRAP % {"py": sys.executable, "bwrap": shutil.which("bwrap")}
        env = {"PI_LOGIC_PERTURB": ",".join(ops), "PI_LOGIC_AGENT": str(self.agent)}
        env.update(extra)
        return {"path": str(self.bin_dir(src)) + ":" + os.environ["PATH"], "env_extra": env}

    def env(self, world, version="1.8.0", agent=None, path=None, env_extra=None):
        env = {k: v for k, v in os.environ.items() if k not in CLEAN_ENV and not SECRET_RX.search(k)}
        env.update(PI_MATRIX_PI_BIN=str(FAKE / "fake_pi.py"), PI_PACKAGE_DIR=str(self.pkg(version)), PI_AGENT_DIR=str(agent or self.agent),
                   PI_MATRIX_CWD=str(self.cwd), PI_MATRIX_STARTUP_HELPER=str(FAKE / "fake_pi_startup.mjs"),
                   PI_MATRIX_MCP_HELPER=str(FAKE / "fake_mcp_resolve.mjs"), PI_FAKE_WORLD=str(world), TMPDIR=str(self.tmp))
        if path is not None:
            env["PATH"] = str(path)
        env.update(env_extra or {})
        return env

    def run(self, args, world, out=None, stdin=None, **kw):
        out = pathlib.Path(out) if out else self.fresh("out")
        self.track_out(out)  # as in start(): no process may still carry this run's --out after the case
        p = subprocess.run([sys.executable, "-I", str(self.h), "--out", str(out), "--iterations", "1", "--spacing", "0", *args],
                           capture_output=True, text=True, env=self.env(world, **kw), timeout=900, input=stdin)
        self.last_log = p.stdout + p.stderr
        return p.returncode, read_json(out / "summary.json"), out, self.last_log

    def verdict(self, tid, world, **kw):
        rc, s, out, log = self.run(["--only", tid], world, **kw)
        return rc, s, read_json(out / "iter_1" / (tid + ".json")), log


def read_json(p):
    try:
        return json.loads(pathlib.Path(p).read_text())
    except Exception:
        return None


def files_of(out):
    return sorted(str(x.relative_to(out)) for x in pathlib.Path(out).rglob("*")) if pathlib.Path(out).exists() else None


# ------------------------------------------------------------------ processes of a case (found by a token in the command line)
def _uid_ok(pid):
    try:
        with open("/proc/%d/status" % pid) as f:
            for l in f:
                if l.startswith("Uid:"):
                    return l.split()[1:5] == [str(os.getuid())] * 4
    except OSError:
        pass
    return False


def _cmdline(pid):
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            return f.read().split(b"\0")
    except OSError:
        return []


def procs_with(needle):
    """Pids (> 1, not this process) of this uid with a command-line argument containing `needle` (a zombie has none)."""
    nb, me, hits = needle.encode(), os.getpid(), []
    for e in os.listdir("/proc"):
        if not e.isdigit() or int(e) <= 1 or int(e) == me:
            continue
        if any(nb in a for a in _cmdline(int(e))) and _uid_ok(int(e)):
            hits.append(int(e))
    return hits


def wait_for(pred, limit, step=0.2):
    end = time.monotonic() + limit
    while True:
        v = pred()
        if v or time.monotonic() >= end:
            return v
        time.sleep(step)


def survivors(needles, limit):
    """{needle: pids} still carried by a process after waiting up to `limit` s for all of them to end ({} = none left)."""
    def left():
        return {n: pids for n in needles for pids in [procs_with(n)] if pids}
    wait_for(lambda: not left(), limit)
    return left()


def kill_checked(pid, needle):
    """SIGKILL one pid > 1 through a pidfd (§11.4.263): the uid and the needle are read again AFTER the pidfd is held, so a
    recycled pid is never signalled (a pidfd on an exited process only returns ESRCH). Never a process group."""
    if isinstance(pid, bool) or not isinstance(pid, int) or pid <= 1:
        return False
    try:
        fd = os.pidfd_open(pid)
    except OSError:
        return False
    try:
        if _uid_ok(pid) and any(needle.encode() in a for a in _cmdline(pid)):
            signal.pidfd_send_signal(fd, signal.SIGKILL)
            return True
        return False
    except OSError:
        return False
    finally:
        os.close(fd)


def signal_child(p, sig):
    """A signal to a process this suite started and has not reaped (its pid cannot be recycled), through a pidfd."""
    fd = os.pidfd_open(p.pid)
    try:
        signal.pidfd_send_signal(fd, sig)
    finally:
        os.close(fd)


def refusal(out):
    return read_json(pathlib.Path(out) / "outer_refusal.json") or {}


def load_mod(c):
    spec = importlib.util.spec_from_file_location("pm_under_test_%s" % secrets.token_hex(4), c.h)
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
    return mod


OK_FILES = ["iter_1", "iter_1/P01.json", "iter_1/P01.json.sha256", "outer_final.json", "outer_final.json.sha256", "summary.json", "summary.json.sha256"]


def refused_with(c, perturb, needle, world=None, only="P01"):
    """A perturbed namespace must be refused (exit 2) with the SPECIFIC problem `needle`; no summary, only the refusal."""
    rc, s, out, log = c.run(["--only", only], world or c.world(), **perturb)
    ref = read_json(out / "outer_refusal.json")
    probs = (ref or {}).get("problems") or []
    expect(rc == 2, "rc %s (want 2): %s" % (rc, log[-600:]))
    expect(s is None, "a summary was written for a refused run")
    expect(any(needle in p for p in probs), "refusal problems %s lack %r" % (probs, needle))
    return probs


# ------------------------------------------------------------------ sandbox, happy path and the --out boundary
@case("SX_ok_real_bwrap_proof")
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world())
    expect(rc == 0, "rc %s: %s" % (rc, log[-600:]))
    expect(s and s["sandbox_proof"]["ok"] is True and s["sandbox"]["safety_problems"] == [], "no passing proof in the summary")
    expect(files_of(out) == OK_FILES, "evidence files %s" % files_of(out))
    for f in ("summary.json", "iter_1/P01.json", "outer_final.json"):
        dg = (out / (f + ".sha256")).read_text().split()[0]
        expect(dg == hashlib.sha256((out / f).read_bytes()).hexdigest(), "%s digest file does not match" % f)
    rec = read_json(out / "iter_1/P01.json")
    expect(s["tests"][0]["evidence_sha256"] == hashlib.sha256((out / "iter_1/P01.json").read_bytes()).hexdigest(), "summary digest != record")
    expect(rec["verdict"] == "PASS", "P01 %s" % rec)


def _refused_out(c, target, reason):
    """--out must be refused (exit 64) for the SPECIFIC reason, before anything is created and before bwrap starts. Only targets
    that exist or that a second guard also refuses are run end to end, so a single mutant never creates a dir in the home."""
    rec = c.fresh("bwrap_rec")
    rc, s, out, log = c.run(["--only", "P01"], c.world(), out=target, **c.perturbed(["record"], PI_LOGIC_BWRAP_RECORD=str(rec)))
    expect(rc == 64, "rc %s (want 64) for --out %s: %s" % (rc, target, log[-300:]))
    expect(reason in log, "--out %s refused, but not because %r: %s" % (target, reason, log[-300:]))
    expect(not rec.exists(), "bwrap was started for a refused --out %s" % target)


HOME_WHY, PROT_WHY, REPO_WHY = "is the home directory or an ancestor of it", "is, contains or is inside", "is the repository or an ancestor of it"


@case("SX1a_out_home")
def _(c):
    _refused_out(c, REAL_HOME, HOME_WHY)


@case("SX1b_out_home_parent")
def _(c):
    _refused_out(c, REAL_HOME.parent, HOME_WHY)


@case("SX1c_out_root")
def _(c):
    _refused_out(c, "/", HOME_WHY)


@case("SX1e_out_symlink_to_home")
def _(c):
    link = c.base / "link_home"; link.symlink_to(REAL_HOME)
    _refused_out(c, link, HOME_WHY)


@case("SX1f_out_dotdot_to_root")
def _(c):
    _refused_out(c, str(c.base) + "/.." * (len(c.base.parts) + 1), HOME_WHY)


@case("SX1g_out_pi_and_config")
def _(c):
    # end to end: if the protected-path guard were gone the allowed-root guard still refuses, so nothing is created
    _refused_out(c, REAL_HOME / ".pi" / ("x_" + secrets.token_hex(4)), PROT_WHY)
    _refused_out(c, REAL_HOME / ".config" / ("x_" + secrets.token_hex(4)), PROT_WHY)


@case("SX1h_out_repo_root")
def _(c):
    _refused_out(c, REPO, REPO_WHY)


@case("SX1i_out_agent_dir")
def _(c):
    _refused_out(c, c.agent, PROT_WHY)


def fake_home_mod(c):
    """The harness module with a fixture home, agent dir and repository: unit cases never resolve the operator's home."""
    mod = load_mod(c)
    fh = c.base / "fakehome"; (fh / ".pi").mkdir(parents=True); (fh / ".config").mkdir()
    fake = c.base / "fakerepo"; ev = fake / "docs/qa/pi_live"; ev.mkdir(parents=True)
    mod.REAL_HOME, mod.AGENT, mod.REPO, mod.EVIDENCE_ROOT = fh, c.agent, fake, ev
    return mod, fh, fake, ev


@case("SX1d_check_out_unit_guards")
def _(c):
    mod, fh, fake, ev = fake_home_mod(c)
    for target, want in ((fh, HOME_WHY), (fh.parent, HOME_WHY), (fh / ".pi/x", PROT_WHY), (fh / ".config", PROT_WHY), (c.agent / "x", PROT_WHY),
                         (fake, REPO_WHY), (fake / "other/x", "inside the repository but not under"),
                         (fh / "sub", "not a strict descendant of an allowed root"),
                         ("/proc/pi_logic_not_a_root_" + secrets.token_hex(3), "not a strict descendant of an allowed root")):
        _, why = mod.check_out(target)
        expect(why and want in why, "check_out(%s) = %r, want %r" % (target, why, want))
    _, why = mod.check_out(ev / "run1")
    expect(why is None, "an --out under the evidence root was refused: %r" % why)
    # the real temp root CONTAINS the fixture home here, so it is not a write root (a root may never be an ancestor of home)
    _, why = mod.check_out(c.base / "scratch_out")
    expect(why and "not a strict descendant" in why, "a temp root that contains the home was accepted as a write root: %r" % why)
    # a temp root inside the home directory is never a write root (the temp root is faked inside the fixture home)
    mod.tempfile = types.SimpleNamespace(gettempdir=lambda: str(fh / "tmp"))
    _, why = mod.check_out(fh / "tmp" / "x")
    expect(why and "not a strict descendant" in why, "a temp root inside home was accepted as a write root: %r" % why)


@case("SX4_out_not_fresh_refused")
def _(c):
    full = c.fresh("full_out"); full.mkdir(); (full / "summary.json").write_text('{"stale": true}')
    _refused_out(c, full, "exists and is not empty")
    expect(read_json(full / "summary.json") == {"stale": True} and files_of(full) == ["summary.json"], "a non-empty --out was touched")
    f = c.fresh("file_out"); f.write_text("x")
    _refused_out(c, f, "exists and is not a directory")
    expect(f.read_text() == "x", "a file --out was touched")


@case("SX2_outer_depth_env_fails_closed")
def _(c):
    out = c.fresh("out")
    rc, s, out, log = c.run(["--only", "P01"], c.world(), out=out, env_extra={"PI_MATRIX_OUTER_DEPTH": "1"})
    expect(rc == 2 and not out.exists(), "rc %s (want 2, --out not created) with the re-entry marker set" % rc)


def base_kept(c, why):
    """A refused run whose sandboxed process was never verified (so never proven dead) keeps exactly one base."""
    expect(len(c.leftover()) == 1, "%s: want exactly one sandbox base kept, got %s" % (why, c.leftover()))
    c.allow_left = True


@case("SX2b_no_namespace_fails_closed")
def _(c):
    refused_with(c, c.perturbed(["exec_no_ns"]), "inner sandbox proof failed")
    base_kept(c, "no bwrap child-pid")


@case("SX2c_forged_bundle_refused")
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(), **c.perturbed(["forge_bundle"]))
    probs = (read_json(out / "outer_refusal.json") or {}).get("problems") or []
    expect(rc == 2 and s is None and any("authentication failed" in p for p in probs), "rc %s problems %s" % (rc, probs))
    base_kept(c, "no bwrap child-pid")


@case("SX2d_reentry_guard")
def _(c):
    cnt = c.fresh("counter")
    rc, s, out, log = c.run(["--only", "P01"], c.world(), **c.perturbed(["strip_inner"], PI_LOGIC_COUNTER=str(cnt)))
    expect(rc == 2 and s is None, "rc %s (want 2)" % rc)
    expect("re-entered the outer" in log, "the re-entered outer did not stop at its depth guard: %s" % log[-400:])
    expect(cnt.read_text() == "1", "the bwrap stand-in ran %s times (the guard must stop at the first re-entry)" % cnt.read_text())
    base_kept(c, "no bwrap child-pid")


@case("SX2e_inner_flag_without_namespace")
def _(c):
    out = c.fresh("out")
    msg = json.dumps({"key": "00" * 32, "nonce": "n", "nonce_name": ".pi_matrix_nonce_x", "upper": "/u", "upper_agent": None,
                      "agent_overlay": None, "run_id": "r"})
    p = subprocess.run([sys.executable, "-I", str(c.h), "--out", str(out), "--only", "P01", "--sandbox-inner", "0"], input=msg,
                       capture_output=True, text=True, env=c.env(c.world()), timeout=300)
    expect(p.returncode == 2 and not out.exists(), "rc %s (want 2, nothing written)" % p.returncode)
    expect("P01 " not in p.stderr, "tests ran outside the namespace: %s" % p.stderr[-300:])


@case("SX3_no_bwrap")
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(), path=str(c.bin_dir()))
    expect(rc == 2, "rc %s (want 2) with no bwrap on PATH" % rc)


@case("SX5_tmp_root_in_home_refused_first")
def _(c):
    mod, fh, fake, ev = fake_home_mod(c)
    os.environ.pop("PI_MATRIX_OUTER_DEPTH", None)

    def no_create(*a, **k):
        raise AssertionError("the outer tried to create a sandbox under a temp root inside home")
    mod.tempfile = types.SimpleNamespace(gettempdir=lambda: str(fh / "tmp"), mkdtemp=no_create)
    # a home on tmpfs is real (a sandboxed home, a tmpfs /home): the home check must refuse on its own, not only because the fixture
    # home is on disk and the later tmpfs check also refuses (that made R11 survive in round 3)
    mod.temp_root_fstype = lambda t: "tmpfs"
    a = types.SimpleNamespace(out=str(c.fresh("out")), timeout=60, iterations=1, only=["P01"], spacing=0)
    err = io.StringIO()
    with contextlib.redirect_stderr(err):
        rc = mod.outer(a, ["--out", a.out])
    expect(rc == 2 and "inside the home directory" in err.getvalue(),
           "rc %s (want 2): a temp root inside the home directory was not refused first: %s" % (rc, err.getvalue()[-200:]))
    expect(not pathlib.Path(a.out).exists(), "--out was created before the temp-root check")


# ------------------------------------------------------------------ the inner self-proof, one golden-TRUE per element
@case("PR_network_namespace")
def _(c):
    refused_with(c, c.perturbed(["drop:--unshare-net"]), "network namespace not private")


@case("PR_root_read_only")
def _(c):
    refused_with(c, c.perturbed(["root_rw"]), "root is not mounted read-only")


@case("PR_nonce_home")
def _(c):
    refused_with(c, c.perturbed(["nonce_tamper"]), "nonce mismatch at %s" % REAL_HOME)


@case("PR_nonce_agent")
def _(c):
    refused_with(c, c.perturbed(["nonce_tamper_agent"]), "nonce mismatch at %s" % os.path.realpath(c.agent))


@case("PR_upper_bound_home")
def _(c):
    refused_with(c, c.perturbed(["other_upper"]), "no overlay with the outer's upper dir on")


@case("PR_upper_bound_agent")
def _(c):
    refused_with(c, c.perturbed(["other_upper_agent"]), "no overlay with the outer's agent upper dir on")


@case("PR_pid_namespace")
def _(c):
    refused_with(c, c.perturbed(["drop:--as-pid-1"]), "this process is not pid 1")


@case("PR_private_tmp")
def _(c):
    refused_with(c, c.perturbed(["drop_tmpfs"]), "/tmp is not a private")


@case("PR_ipc_namespace")
def _(c):
    refused_with(c, c.perturbed(["drop:--unshare-ipc"]), "ipc namespace not private")


@case("PR_uts_namespace")
def _(c):
    refused_with(c, c.perturbed(["drop:--unshare-uts"]), "uts namespace not private")


@case("PR_new_session")
def _(c):
    refused_with(c, c.perturbed(["drop:--new-session"]), "not a new session")


@case("PR_parent_death_signal_unit")
def _(c):
    # the proof element alone, in a fresh process: without prctl(PR_SET_PDEATHSIG) the proof names it; with it, it does not
    code = ("import importlib.util, json, sys\n"
            "s = importlib.util.spec_from_file_location('pm', sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)\n"
            "if sys.argv[2] == 'set':\n    m.set_parent_death_signal()\n"
            "if sys.argv[2] == 'sigterm':\n    import ctypes, signal\n    assert ctypes.CDLL(None).prctl(1, int(signal.SIGTERM), 0, 0, 0) == 0\n"
            "p = m.sandbox_proof({'upper': '/nonexistent_pi_logic_u', 'nonce': 'n', 'nonce_name': '.pi_matrix_nonce_x', 'upper_agent': None,"
            " 'agent_overlay': None, 'outer_ns': m.ns_ids()})\n"
            "print(json.dumps({'pdeathsig': m.parent_death_signal(), 'problems': p['problems']}))\n")
    need, got = "parent-death signal is not SIGKILL", {}
    for mode in ("set", "unset", "sigterm"):
        r = subprocess.run([sys.executable, "-I", "-c", code, str(c.h), mode], capture_output=True, text=True, timeout=120, env=c.env(c.world()))
        expect(r.returncode == 0, "probe %s rc %s: %s" % (mode, r.returncode, r.stderr[-300:]))
        got[mode] = json.loads(r.stdout.strip().splitlines()[-1])
    expect(got["set"]["pdeathsig"] == signal.SIGKILL and not any(need in p for p in got["set"]["problems"]), "set: %s" % got["set"])
    expect(got["unset"]["pdeathsig"] == 0 and any(need in p for p in got["unset"]["problems"]), "unset: %s" % got["unset"])
    # RW11: a parent-death signal that is set but is not SIGKILL is a problem too
    expect(got["sigterm"]["pdeathsig"] == signal.SIGTERM and any(need in p for p in got["sigterm"]["problems"]), "sigterm: %s" % got["sigterm"])


@case("PR_rw_allowlist")
def _(c):
    sc = c.fresh("scratch_mnt"); sc.mkdir()
    tag = secrets.token_hex(4)
    refused_with(c, c.perturbed(["extra_bind_home"], PI_LOGIC_SCRATCH=str(sc), PI_LOGIC_TAG=tag),
                 "read-write mount not allowed: %s/.pi_matrix_logic_mnt_%s" % (REAL_HOME, tag))
    expect(not (REAL_HOME / (".pi_matrix_logic_mnt_" + tag)).exists(), "the mount point reached the real home")


@case("PR_rw_allowlist_foreign_overlay")
def _(c):
    # a copy-on-write overlay that is not one of the outer's two is still a read-write mount, so the allowlist refuses it
    sc = c.fresh("scratch_ov"); sc.mkdir()
    tag = secrets.token_hex(4)
    refused_with(c, c.perturbed(["extra_overlay"], PI_LOGIC_SCRATCH=str(sc), PI_LOGIC_TAG=tag),
                 "read-write mount not allowed: %s/.pi_matrix_logic_ov_%s (overlay)" % (REAL_HOME, tag))
    expect(not (REAL_HOME / (".pi_matrix_logic_ov_" + tag)).exists(), "the mount point reached the real home")


@case("PR_agent_overlay_not_bind")
def _(c):
    probs = refused_with(c, c.perturbed(["agent_bind"]), "no overlay with the outer's agent upper dir on")
    expect(any("read-write mount not allowed: %s" % os.path.realpath(c.agent) in p for p in probs), "a read-write agent bind passed the allowlist: %s" % probs)


@case("PR_exit_status_bound_to_bundle")
def _(c):
    refused_with(c, c.perturbed(["exit:7"]), "inner exit status 7 differs from the bundle rc 0")


# ------------------------------------------------------------------ outer host/data safety
def _safe_refusal(c, rc, s, needle):
    expect(rc == 2, "rc %s (want 2): %s" % (rc, c.last_log[-500:]))
    probs = (s or {}).get("sandbox", {}).get("safety_problems") or []
    expect(any(needle in p for p in probs), "safety problems %s lack %r" % (probs, needle))


@case("OS_real_config_changed")
def _(c):
    (c.agent / "settings.json").write_text("{}")
    rc, s, out, log = c.run(["--only", "P01"], c.world(), **c.perturbed(["modify_agent_config"]))
    _safe_refusal(c, rc, s, "the real agent-dir config changed during the run")


@case("OS_failover_log_shrunk")
def _(c):
    (c.agent / "provider-failover-debug.log").write_text("line\n" * 10)
    rc, s, out, log = c.run(["--only", "P01"], c.world(), **c.perturbed(["shrink_log"]))
    _safe_refusal(c, rc, s, "the failover log shrank or was replaced")


@case("OS_pi_wrote_config_own_overlay")
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(write_agent_config=True))
    _safe_refusal(c, rc, s, "pi wrote agent-dir config in the sandbox: ['agent:settings.json']")
    expect(not (c.agent / "settings.json").exists(), "pi's write reached the real agent dir")


@case("OS_pi_wrote_config_home_layout")
def _(c):
    ag = REAL_HOME / (".pi_matrix_logic_absent_" + secrets.token_hex(4)) / "agent"
    expect(not ag.parent.exists(), "fixture path already exists in home")
    rc, s, out, log = c.run(["--only", "P01"], c.world(write_agent_config=True, real_agent=str(ag)), agent=ag)
    expect(not ag.parent.exists(), "SANDBOX ESCAPE: %s now exists on the real disk (left in place for inspection)" % ag.parent)
    rel = os.path.relpath(ag, REAL_HOME)
    _safe_refusal(c, rc, s, "pi wrote agent-dir config in the sandbox: ['%s/settings.json']" % rel)
    expect(s["sandbox"]["agent_layout"] == "home-overlay", "layout %s" % s["sandbox"]["agent_layout"])


@case("OS_safety_unit")
def _(c):
    mod = load_mod(c)
    st = lambda size, ino=1: {"size": size, "mtime_ns": 1, "ctime_ns": 1, "ino": ino}
    cfg = {n: None for n in mod.CONFIG_FILES}
    b = {"config": dict(cfg, **{"settings.json": st(2)}), "failover_log": st(10)}
    expect(mod.safety_problems(b, b, [], None) == [], "a clean run has safety problems")
    changed = {"config": dict(cfg, **{"settings.json": st(3)}), "failover_log": st(10)}
    expect(any("config changed" in p for p in mod.safety_problems(b, changed, [], None)), "a changed config was not reported")
    for la in (st(5), st(10, ino=2), None):
        expect(any("failover log" in p for p in mod.safety_problems(b, {"config": b["config"], "failover_log": la}, [], None)), "log %s not reported" % la)
    grown = {"config": b["config"], "failover_log": st(11)}
    expect(mod.safety_problems(b, grown, [], None) == [], "a grown log was reported")
    w = [{"path": "agent:auth.json", "kind": "file", "size": 1}, {"path": "agent:sub/auth.json", "kind": "file", "size": 1},
         {"path": "x/agent/settings.json", "kind": "file", "size": 1}, {"path": "x/agent/other.txt", "kind": "file", "size": 1}]
    expect(mod.config_writes(w, "x/agent") == ["agent:auth.json", "x/agent/settings.json"], "config writes %s" % mod.config_writes(w, "x/agent"))
    expect(mod.config_writes(w, None) == ["agent:auth.json"], "config writes without an in-home agent dir")
    expect(any("pi wrote agent-dir config" in p for p in mod.safety_problems(b, b, w, None)), "a config write was not reported")
    expect(mod.post_write_problems(b, b) == [] and mod.post_write_problems(b, changed) and mod.post_write_problems(b, {"config": b["config"], "failover_log": st(1)}),
           "post-write problems not reported")


@case("OS_post_write_change_refused")
def _(c):
    # the agent config is a dangling link to the summary the outer is about to write: absent before and after the run,
    # present once the outer has written its evidence, so the outer's own write changes it (deterministically)
    out = c.fresh("out")
    (c.agent / "settings.json").symlink_to(out / "summary.json")
    rc, s, out, log = c.run(["--only", "P01"], c.world(), out=out)
    fin = read_json(out / "outer_final.json") or {}
    expect(rc == 2, "rc %s (want 2): %s" % (rc, log[-400:]))
    expect(s and s["sandbox"]["safety_problems"] == [], "the run itself was reported unsafe: %s" % (s and s["sandbox"]["safety_problems"]))
    expect(any("changed while the outer wrote the evidence" in p for p in fin.get("post_write_problems") or []), "outer_final %s" % fin)


@case("OS_published_booleans_only")
def _(c):
    (c.agent / "auth.json").write_text('{"placeholder": "%s"}' % PLACEHOLDER)
    rc, s, out, log = c.run(["--only", "P01"], c.world())
    expect(rc == 0, "rc %s" % rc)
    rac = s["sandbox"]["real_agent_config"]
    expect(rac["auth.json"] == {"present": True, "unchanged": True} and rac["models.json"] == {"present": False, "unchanged": True},
           "published config state is not booleans only: %s" % rac)
    blob = "".join(p.read_text() for p in out.rglob("*") if p.is_file())
    expect(PLACEHOLDER not in blob and '"size"' not in json.dumps(rac), "a credential-file value or size reached the evidence")


# ------------------------------------------------------------------ verdict channel and evidence writes
@case("CH_stdout_injection_blocked")
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(inject_stdout=True))
    expect(rc == 0 and s is not None, "rc %s: a child of the inner reached the verdict channel: %s" % (rc, log[-500:]))


@case("CH_out_not_writable_in_namespace")
def _(c):
    out = c.fresh("out")
    rc, s, out, log = c.run(["--only", "P01"], c.world(plant_out=str(out)), out=out)
    expect(rc == 0 and files_of(out) == OK_FILES, "rc %s files %s" % (rc, files_of(out)))


@case("CH_out_changed_during_run_refused")
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(), **c.perturbed(["touch_out"]))
    expect(rc == 2 and "was changed by another process during the run" in log, "rc %s: %s" % (rc, log[-400:]))
    expect(files_of(out) == ["foreign.json"], "the outer wrote into an --out another process changed: %s" % files_of(out))


@case("CH_symlink_in_upper_not_followed")
def _(c):
    victim = c.fresh("victim"); victim.mkdir(); victim.chmod(0o555)
    link = REAL_HOME / ("pi_logic_link_" + secrets.token_hex(4))
    try:
        rc, s, out, log = c.run(["--only", "P01"], c.world(plant_symlink={"link": str(link), "target": str(victim)}))
        expect(not os.path.lexists(link), "SANDBOX ESCAPE: %s exists on the real disk (left in place for inspection)" % link)
        expect(stat.S_IMODE(os.lstat(victim).st_mode) == 0o555, "the victim's mode changed: the outer followed a symlink")
        expect(rc == 0, "rc %s" % rc)
        rows = [w for w in s["sandbox"]["sandbox_writes"] if w["path"] == link.name]
        expect(rows == [{"path": link.name, "kind": "symlink", "size": 0}], "listing of the planted link: %s" % rows)
    finally:
        victim.chmod(0o755)


@case("CH_verify_bundle_unit")
def _(c):
    mod = load_mod(c)
    key = secrets.token_bytes(32)
    msg = {"run_id": "r1", "nonce": "n1", "upper": "/u", "upper_agent": "/u2"}
    rec = json.dumps({"id": "P01", "iteration": 1, "verdict": "PASS", "reason": "", "observed": {}}, sort_keys=True)
    good = {"run_id": "r1", "nonce_sha256": hashlib.sha256(b"n1").hexdigest(), "proof": {"ok": True, "problems": [], "upper": "/u", "upper_agent": "/u2"},
            "t_inner_start": 10.0, "t_inner_end": 11.0, "rc": 0, "records": {"iter_1": {"P01": rec}},
            "summary": {"iterations": 1, "tests": [{"id": "P01", "verdict": "PASS", "evidence_sha256": hashlib.sha256(rec.encode()).hexdigest()}]}}

    def line(pl, k=key):
        body = json.dumps(pl, sort_keys=True).encode()
        return ("PI_MATRIX_BUNDLE %s %s\n" % (base64.b64encode(body).decode(), hmac.new(k, body, hashlib.sha256).hexdigest())).encode()

    def chk(stdout, want, inner_rc=0, t0=9.0, t1=12.0):
        pl, probs = mod.verify_bundle(stdout, key, msg, inner_rc, t0, t1)
        if want is None:
            expect(pl is not None and probs == [], "a valid bundle was refused: %s" % probs)
        else:
            expect(pl is None and any(want in p for p in probs), "want %r got %s" % (want, probs))

    def mut(**kw):
        d = json.loads(json.dumps(good)); d.update(kw); return d
    chk(line(good), None)
    chk(line(good) + line(good), "exactly one bundle line")
    chk(b"", "exactly one bundle line")
    chk(line(good).replace(b"PI_MATRIX_BUNDLE", b"OTHER_TAG"), "exactly one bundle line")
    chk(b"PI_MATRIX_BUNDLE !!!notbase64 " + b"0" * 64 + b"\n", "not base64")
    chk(line(good, k=secrets.token_bytes(32)), "authentication failed")
    body = b"not json"
    chk(("PI_MATRIX_BUNDLE %s %s\n" % (base64.b64encode(body).decode(), hmac.new(key, body, hashlib.sha256).hexdigest())).encode(), "not JSON")
    chk(line(mut(run_id="r0")), "run id mismatch")
    chk(line(mut(nonce_sha256="0" * 64)), "nonce echo mismatch")
    chk(line(mut(proof={"ok": False, "problems": ["x"], "upper": "/u", "upper_agent": "/u2"}, rc=2)), "inner sandbox proof failed", inner_rc=2)
    chk(line(mut(proof={"ok": True, "problems": [], "upper": "/other", "upper_agent": "/u2"})), "bound to another upper dir")
    chk(line(mut(proof={"ok": True, "problems": [], "upper": "/u", "upper_agent": "/other"})), "bound to another upper dir")
    chk(line(good), "timestamps are outside this run", t0=10.5)
    chk(line(good), "timestamps are outside this run", t1=10.9)
    chk(line(mut(t_inner_start=11.5)), "timestamps are outside this run")
    bad_rec = json.dumps({"id": "P01", "iteration": 1, "verdict": "FAIL", "reason": "", "observed": {}}, sort_keys=True)
    chk(line(mut(records={"iter_1": {"P01": bad_rec}})), "does not match the summary digest")
    def extra(**kw):  # an extra record under P02: well-formed except for the ONE field given
        r = {"id": "P02", "iteration": 1, "verdict": "PASS", "reason": "", "observed": {}}
        r.update(kw)
        return json.dumps(r, sort_keys=True)
    for one in (extra(id="P03"), extra(iteration=2), extra(verdict="MAYBE"), "not json", json.dumps({"id": "P02", "iteration": 1})):
        chk(line(mut(records={"iter_1": {"P01": rec, "P02": one}})), "record iter_1/P02 is malformed")
    for fine in (extra(), extra(verdict="SKIP(operator_attended)"), extra(verdict="BLIND")):
        chk(line(mut(records={"iter_1": {"P01": rec, "P02": fine}})), None)
    rk = {"iter_%d" % k: {"P01": json.dumps({"id": "P01", "iteration": k, "verdict": "PASS", "reason": "", "observed": {}}, sort_keys=True)}
          for k in (1, 2, 3)}
    dg = {k: hashlib.sha256(v["P01"].encode()).hexdigest() for k, v in rk.items()}
    g3 = mut(records=rk, summary={"iterations": 3, "tests": [{"id": "P01", "verdict": "PASS", "evidence_sha256": dg["iter_3"]}]})
    chk(line(g3), None)
    b3 = json.loads(json.dumps(g3)); b3["summary"]["tests"][0]["evidence_sha256"] = dg["iter_1"]
    chk(line(b3), "does not match the summary digest")
    w3 = json.loads(json.dumps(g3)); w3["records"]["iter_2"]["P01"] = rk["iter_1"]["P01"]
    chk(line(w3), "record iter_2/P01 is malformed")
    fs = mut(rc=0); fs["summary"]["tests"][0]["verdict"] = "FAIL"
    chk(line(fs), "differs from the rc its verdicts give")
    chk(line(good), "inner exit status 3 differs", inner_rc=3)


@case("CH_write_files_nofollow_unit")
def _(c):
    mod = load_mod(c)
    d = c.fresh("wdir"); d.mkdir()
    target = c.fresh("target"); target.write_text("keep")
    (d / "summary.json").symlink_to(target)
    fd = os.open(d, os.O_RDONLY | os.O_DIRECTORY)
    try:
        for name in ("summary.json", "iter_1/x.json"):
            if name.startswith("iter_1"):
                (d / "iter_1").symlink_to(c.base)
            try:
                mod.write_files(fd, [(name, b"forged")])
                raised = False
            except OSError:
                raised = True
            expect(raised, "write_files wrote %s through a symlink" % name)
        expect(target.read_text() == "keep" and not (c.base / "x.json").exists(), "a write went through a symlink")
        (d / "plain.json").write_text("old")
        try:
            mod.write_files(fd, [("plain.json", b"new")]); raised = False
        except OSError:
            raised = True
        expect(raised and (d / "plain.json").read_text() == "old", "write_files replaced an existing file")
    finally:
        os.close(fd)


@case("CH_rm_sandbox_unit")
def _(c):
    mod = load_mod(c)
    tmp = os.path.realpath(tempfile.gettempdir())
    victim = c.fresh("victim"); victim.mkdir(); victim.chmod(0o555)
    made = []  # temp-root entries this case creates outside c.base (rm_sandbox only removes direct children of the temp root)
    try:
        # (1) a dir under c.base (not a direct child of the temp root) and (2) a direct child without the prefix: both refused
        direct = pathlib.Path(tempfile.mkdtemp(prefix="pi_logic_rmwrong_", dir=tmp)); made.append(direct)  # registered at creation
        for wrong in (c.base / "pi_matrix_sbx_nested", direct):
            wrong.mkdir(exist_ok=True); (wrong / "keep").write_text("k")
            try:
                mod.rm_sandbox(str(wrong), "pi_matrix_sbx_"); refused = False
            except RuntimeError:
                refused = True
            expect(refused and (wrong / "keep").exists(), "rm_sandbox removed %s (outside its guard)" % wrong)
        sb = pathlib.Path(tempfile.mkdtemp(prefix="pi_matrix_sbx_", dir=tmp)); made.append(sb)
        (sb / "u/a").mkdir(parents=True); (sb / "u/a/f").write_text("x")
        (sb / "u/link").symlink_to(victim)
        (sb / "w/work").mkdir(parents=True); (sb / "w/work").chmod(0)
        (sb / "u/a").chmod(0o500)
        # (3) a symlink with the sandbox prefix directly under the temp root, pointing at the sandbox: refused, nothing removed
        link = pathlib.Path(tmp) / ("pi_matrix_sbx_link_" + secrets.token_hex(4)); link.symlink_to(sb); made.append(link)
        try:
            mod.rm_sandbox(str(link), "pi_matrix_sbx_"); refused = False
        except RuntimeError:
            refused = True
        expect(refused and (sb / "u/a/f").exists(), "rm_sandbox followed a symlinked base")
        mod.rm_sandbox(str(sb), "pi_matrix_sbx_")
        expect(not os.path.lexists(sb), "the sandbox was not removed")
        expect(stat.S_IMODE(os.lstat(victim).st_mode) == 0o555 and victim.is_dir(), "rm_sandbox changed or removed a symlink target")
        sb2 = pathlib.Path(tempfile.mkdtemp(prefix="pi_matrix_sbx_", dir=tmp)); made.append(sb2)
        (sb2 / "s").symlink_to(victim); (sb2 / "d").mkdir(); (sb2 / "d/f").write_text("ab")
        rows = mod.listing(str(sb2))
        mod.rm_sandbox(str(sb2), "pi_matrix_sbx_")
        expect(rows == [{"path": "d", "kind": "dir", "size": 0}, {"path": "d/f", "kind": "file", "size": 2}, {"path": "s", "kind": "symlink", "size": 0}],
               "listing %s" % rows)
    finally:
        # every step runs even when an earlier one fails (a broken harness may have removed or changed an entry); a failed
        # step is reported, never swallowed, and never masks the case's own assertion
        steps = [lambda: os.path.isdir(victim) and not os.path.islink(victim) and victim.chmod(0o755)]
        for m in made:  # only our own entries, never followed: a link is unlinked, a dir is handed to the guarded remover
            steps.append(lambda m=m: os.unlink(m) if os.path.islink(m) else (os.path.isdir(m) and rm_tmp_child(
                m, "pi_matrix_sbx_" if m.name.startswith("pi_matrix_sbx_") else "pi_logic_")))
        for s in steps:
            try:
                s()
            except (OSError, RuntimeError) as e:
                print("cleanup: %s: %s" % (type(e).__name__, e), file=sys.stderr)


# ------------------------------------------------------------------ process lifecycle (bwrap's child pid, pidfd kill, proof of death)
HANG = 600  # seconds the hanging fake pi would sleep: far longer than any case waits


def _lifecycle(ref):
    return ((ref.get("sandbox") or {}).get("lifecycle")) or {}


def _stopped_cleanly(c, ref, out, tok, what):
    lc = _lifecycle(ref)
    expect(lc.get("child_state") == "verified" and lc.get("killed") == ["sandboxed process"] and lc.get("dead") is True
           and lc.get("base_removed") is True and ref.get("problems") == [], "%s: lifecycle %s problems %s" % (what, lc, ref.get("problems")))
    left = survivors([tok, str(out)], 15)
    expect(not left, "%s: processes survived: %s" % (what, left))


@case("LC_timeout_kills_the_sandbox_then_cleans")
def _(c):
    tok = c.token()
    p, out, log = c.start(["--only", "P01", "--timeout", "15"], c.world(sleep={"secs": HANG, "token": tok}))
    expect(wait_for(lambda: procs_with(tok), 90), "control needle: the hanging pi never started: %s" % log.read_text()[-300:])
    rc = p.wait(timeout=180)
    ref = refusal(out)
    expect(rc == 2 and (ref.get("refused") or "").startswith("the sandboxed run timed out after 15"), "rc %s refusal %s" % (rc, ref.get("refused")))
    _stopped_cleanly(c, ref, out, tok, "timeout")


def _signalled(c, sig):
    tok = c.token()
    p, out, log = c.start(["--only", "P01", "--timeout", "600"], c.world(sleep={"secs": HANG, "token": tok}))
    expect(wait_for(lambda: procs_with(tok), 90), "control needle: the hanging pi never started: %s" % log.read_text()[-300:])
    signal_child(p, sig)
    try:
        rc = p.wait(timeout=45)
    except subprocess.TimeoutExpired:
        raise AssertionError("the outer did not stop within 45 s of signal %d (the cleanup kills it)" % sig)
    ref = refusal(out)
    expect(rc == 2 and ("the outer received signal %d" % sig) in (ref.get("refused") or ""), "rc %s refusal %s" % (rc, ref.get("refused")))
    _stopped_cleanly(c, ref, out, tok, "signal %d" % sig)


@case("LC_sigterm_kills_the_sandbox_then_cleans")
def _(c):
    _signalled(c, signal.SIGTERM)


@case("LC_sighup_kills_the_sandbox_then_cleans")
def _(c):
    _signalled(c, signal.SIGHUP)


@case("LC_sigkill_outer_leaves_no_process")
def _(c):
    # the outer cannot clean up after SIGKILL: bwrap --die-with-parent ends bwrap, the inner's own PR_SET_PDEATHSIG ends the
    # inner, and the pid namespace ends with its pid 1. The base stays (no reaper yet: owed).
    tok = c.token()
    out = c.fresh("out")
    p, out, log = c.start(["--only", "P01", "--timeout", "600"], c.world(sleep={"secs": HANG, "token": tok}), out=out)
    expect(wait_for(lambda: procs_with(tok), 90), "control needle: the hanging pi never started: %s" % log.read_text()[-300:])
    carriers = procs_with(str(out))
    expect(len(carriers) >= 3, "control needle: the outer, bwrap and the inner should carry the --out path: %s" % carriers)
    signal_child(p, signal.SIGKILL)
    p.wait(timeout=30)
    left = survivors([tok, str(out)], 30)
    expect(not left, "processes survived the SIGKILLed outer: %s" % left)
    base_kept(c, "SIGKILLed outer")


@case("LC_symlinked_tmpdir_base_under_real_root")
def _(c):
    link = c.base / "tmp_link"; link.symlink_to(c.tmp)
    rc, s, out, log = c.run(["--only", "P01"], c.world(), env_extra={"TMPDIR": str(link)})
    expect(rc == 0 and s is not None, "rc %s with a symlinked TMPDIR: %s" % (rc, log[-400:]))
    expect(s["sandbox"]["lifecycle"]["base_removed"] is True, "the base was not removed: %s" % s["sandbox"]["lifecycle"])


@case("LC_unverified_child_never_signalled_base_kept")
def _(c):
    tok = c.token()
    rc, s, out, log = c.run(["--only", "P01"], c.world(), **c.perturbed(["fake_info"], PI_LOGIC_TAG=tok))
    ref = refusal(out)
    lc = _lifecycle(ref)
    alive = procs_with(tok)
    try:
        expect(rc == 2 and ref.get("refused") == "the run's process lifecycle was not proven", "rc %s refusal %s" % (rc, ref.get("refused")))
        expect(any("the sandboxed process could not be verified" in p for p in ref.get("problems") or []), "problems %s" % ref.get("problems"))
        expect(lc.get("child_state") == "unverified" and lc.get("killed") == [] and lc.get("dead") is False and lc.get("base_removed") is False,
               "lifecycle %s" % lc)
        expect(alive == [lc.get("child_pid")], "the reported process was signalled or is not the one reported: alive %s, reported %s" % (alive, lc.get("child_pid")))
        base_kept(c, "unverified child")
    finally:
        for pid in alive:
            kill_checked(pid, tok)


def start_bwrap_sleeper(c, mod, tok, rfd="7"):
    """A real bwrap (new pid namespace, a sleeper as its pid 1) whose sleeper's command line looks like this run's inner."""
    info_r, info_w = os.pipe()
    cmd = [shutil.which("bwrap"), "--info-fd", str(info_w), "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc",
           "--unshare-pid", "--as-pid-1", "--die-with-parent", "--", sys.executable, "-I", "-c", "import time; time.sleep(%d)" % HANG,
           "--sandbox-inner", rfd, str(c.h), tok]
    try:
        p = subprocess.Popen(cmd, pass_fds=(info_w,), stdin=subprocess.DEVNULL, stdout=subprocess.PIPE)
        c.procs.append(p)
        os.close(info_w); info_w = None
        ppfd = os.pidfd_open(p.pid)
        info, _ = mod.read_bwrap_info(info_r, p.stdout.fileno(), ppfd, 30)
    finally:
        os.close(info_r)
        if info_w is not None:
            os.close(info_w)
    child = (info or {}).get("child-pid")
    expect(isinstance(child, int) and child > 1, "control: bwrap reported no child-pid: %s" % info)
    return p, ppfd, child


@case("LC_pin_child_unit")
def _(c):
    mod = load_mod(c)
    tok = c.token()
    p, ppfd, child = start_bwrap_sleeper(c, mod, tok)
    other = subprocess.Popen([sys.executable, "-I", "-c", "import time; time.sleep(%d)" % HANG, tok], stdin=subprocess.DEVNULL)
    c.procs.append(other)
    pfd = None

    def why(*args):
        f, st, w = mod.pin_child(*args)
        if f is not None:
            os.close(f)
        return st, w or ""
    try:
        h = str(c.h)
        st, w = why(child, p.pid, 7, h)
        expect(st == "verified" and w == "", "the real sandboxed process was not verified: %s" % w)
        for args, only in (((child, other.pid, 7, h), "a descendant of the started process"),
                           ((child, p.pid, 8, h), "the inner flag with this run's message fd"),
                           ((child, p.pid, 7, h + ".other"), "this harness")):
            st, w = why(*args)
            expect(st == "unverified" and w == "pid %d failed: %s" % (child, only), "pin_child%s = %s %r, want only %r" % (args[1:], st, w, only))
        st, w = why(other.pid, os.getpid(), 7, h)
        expect(st == "unverified" and "pid 1 of a nested pid namespace" in w, "a plain process passed as the sandboxed one: %r" % w)
        for bad in (1, True, "5", 0, -3, None):
            st, w = why(bad, p.pid, 7, h)
            expect(st == "unverified" and "is not a pid > 1" in w, "child-pid %r: %s %r" % (bad, st, w))
        pid_max = int(open("/proc/sys/kernel/pid_max").read())
        st, w = why(pid_max, p.pid, 7, h)
        expect(st == "unverified" and w.startswith("no process with pid %d" % pid_max), "pid_max: %r" % w)
        pfd, st, w = mod.pin_child(child, p.pid, 7, h)
        expect(st == "verified" and mod._send_kill(pfd), "the verified sandboxed process could not be killed through its pidfd")
        expect(mod.pidfd_exited(pfd, 15) and p.wait(timeout=30) is not None, "the sandboxed process did not end")
    finally:
        if pfd is not None:
            os.close(pfd)
        os.close(ppfd)
        p.stdout.close()
        if other.poll() is None:
            signal_child(other, signal.SIGKILL)
        other.wait(timeout=30)


@case("LC_stop_sandbox_unit")
def _(c):
    mod = load_mod(c)
    # (a) the sandboxed process could not be verified: nothing is signalled and it is not proven dead (the base stays)
    q = subprocess.Popen([sys.executable, "-I", "-c", "pass"], stdin=subprocess.DEVNULL)
    c.procs.append(q)
    L = mod.new_life(); L.update(proc=q, proc_pfd=os.pidfd_open(q.pid), cstate="unverified", why="x")
    probs = mod.stop_sandbox(L)
    expect(probs == ["the sandboxed process could not be verified: x", "the sandboxed process was not proven dead"]
           and L["dead"] is False and L["killed"] == [], "unverified: %s %s" % (probs, L))
    # (b) nothing was started: nothing to prove
    L = mod.new_life(); probs = mod.stop_sandbox(L)
    expect(probs == [] and L["dead"] is True, "nothing started: %s %s" % (probs, L))
    # (c) a verified sandboxed process that still runs: SIGKILLed through its pidfd, then proven dead
    tok = c.token()
    p, ppfd, child = start_bwrap_sleeper(c, mod, tok)
    pfd, st, w = mod.pin_child(child, p.pid, 7, str(c.h))
    expect(st == "verified", "control: the sandboxed process was not verified: %s" % w)
    L = mod.new_life(); L.update(proc=p, proc_pfd=ppfd, cfd=pfd, cstate="verified", child_pid=child)
    t0 = time.monotonic()
    probs = mod.stop_sandbox(L)
    expect(probs == [] and L["dead"] is True and L["killed"] == ["sandboxed process"], "verified: %s %s" % (probs, L))
    expect(time.monotonic() - t0 < mod.REAP_WAIT_S, "stop_sandbox waited for the started process instead of killing the sandboxed one")
    left = survivors([tok], 10)
    expect(not left, "processes survived stop_sandbox: %s" % left)


@case("T_cleanup_tokens_stay_inside_the_case")
def _(c):
    # the suite SIGKILLs every process carrying a token after a case: a token outside the case would reach other processes
    for bad in ("/", str(REAL_HOME), str(c.base), "pi_logic_tok_", "pi_logic_tok_" + "0" * 15, "x" + c.token()):
        try:
            c.token(bad)
        except ValueError:
            continue
        raise AssertionError("a cleanup token outside the case was accepted: %r" % bad)
    c.token(str(c.base / "inside")); c.token()  # control: a path inside the case and a fresh random token are accepted
    n = len(c.tokens)
    c.track_out("/"); c.track_out(c.base / "not_fresh")
    expect(len(c.tokens) == n, "an --out that is not a fresh case path became a token: %s" % c.tokens[n:])
    c.track_out(c.fresh("out"))
    expect(len(c.tokens) == n + 1, "a fresh --out was not tracked")


# ------------------------------------------------------------------ several iterations (determinism) and the helper-result channel
@case("F1_three_iterations_bound_to_the_last")
def _(c):
    rc, s, out, log = c.run(["--only", "P01", "--iterations", "3"], c.world())
    expect(rc == 0 and s and s["iterations"] == 3, "rc %s: %s" % (rc, log[-400:]))
    dg = {k: hashlib.sha256((out / ("iter_%d/P01.json" % k)).read_bytes()).hexdigest() for k in (1, 2, 3)}
    expect(s["tests"][0]["evidence_sha256"] == dg[3] and dg[3] != dg[1], "the summary digest is not the last iteration's record")


@case("F1_startup_change_between_iterations_fails")
def _(c):
    diag = {"type": "warning", "message": "x", "path": "/s", "collision": None}
    rc, s, out, log = c.run(["--only", "P04", "--iterations", "2"], c.world(real_seq=[{"skill_diagnostics": [diag]}, {"skill_diagnostics": []}]))
    t = ((s or {}).get("tests") or [{}])[0]
    r1, r2 = read_json(out / "iter_1/P04.json") or {}, read_json(out / "iter_2/P04.json") or {}
    expect(r1.get("verdict") == "FAIL" and r2.get("verdict") == "PASS", "control: the two iterations did not see the two startups: %s %s"
           % (r1.get("verdict"), r2.get("verdict")))
    expect(rc == 1 and t.get("verdict") == "FAIL" and (t.get("reason") or "").startswith("non-deterministic"), "final %s" % t)
    expect(t.get("last_iteration_verdict") == "PASS" and s["all_deterministic"] is False, "summary %s" % t)


@case("F1_run_tests_iteration_rules_unit")
def _(c):
    mod = load_mod(c)

    def go(tests, iterations, spacing):
        sleeps = []
        mod.TESTS = tests
        mod.identity = lambda argv: {"fixture": True}
        mod.time = types.SimpleNamespace(sleep=sleeps.append, time=time.time, monotonic=time.monotonic)
        with contextlib.redirect_stderr(io.StringIO()):  # run_tests' per-test progress lines
            rc, records, summary = mod.run_tests(types.SimpleNamespace(only=None, iterations=iterations, spacing=spacing), [], {"ok": True})
        return rc, records, {t["id"]: t for t in summary["tests"]}, summary, sleeps
    seen, vs, rs = [], iter(["PASS", "FAIL", "PASS"]), iter(["r1", "r2", "r3"])

    def p01():  # reads the startup cache size, then fills it: every iteration must start with an empty cache
        seen.append(len(mod._STARTUP)); mod._STARTUP[("fixture", len(seen))] = None
        return mod.res(next(vs), "same")
    rc, records, T, summary, sleeps = go([("P01", p01), ("P02", lambda: mod.res("PASS", next(rs)))], 3, 2.5)
    expect(seen == [0, 0, 0], "the startup cache was carried across iterations: sizes seen %s" % seen)
    expect(T["P01"]["verdict"] == "FAIL" and T["P01"]["reason"].startswith("non-deterministic") and T["P01"]["last_iteration_verdict"] == "PASS",
           "PASS/FAIL/PASS: %s" % T["P01"])
    expect(T["P02"]["verdict"] == "PASS" and T["P02"]["reason"] == "r3", "the final verdict is not the last iteration's: %s" % T["P02"])
    expect(T["P02"]["evidence_sha256"] == mod.sha(records["iter_3"]["P02"].encode()) != mod.sha(records["iter_1"]["P02"].encode()),
           "the summary digest is not bound to the last iteration's record")
    expect(sleeps == [2.5, 2.5] and rc == 1 and summary["all_deterministic"] is False, "sleeps %s rc %s" % (sleeps, rc))
    sk = iter(["SKIP(operator_attended)", "SKIP(hardware_not_present)", "SKIP(operator_attended)"])
    rc, records, T, summary, sleeps = go([("P02", lambda: mod.res("PASS", "")), ("P03", lambda: mod.res(next(sk), ""))], 3, 0)
    expect(summary["all_deterministic"] is True and summary["non_skip_tests_determinism_checked"] == 1 and sleeps == [],
           "a SKIP that varies counted in all_deterministic: %s" % {k: summary[k] for k in ("all_deterministic", "non_skip_tests_determinism_checked")})
    rc, records, T, summary, sleeps = go([("P02", lambda: mod.res("PASS", ""))], 1, 2.5)
    expect(sleeps == [] and list(records) == ["iter_1"], "one iteration: sleeps %s records %s" % (sleeps, list(records)))


@case("F10_helper_result_is_the_tagged_line")
def _(c):
    # the fake startup helper prints an extension-like line before its result and a forged untagged result after it
    diag = {"type": "warning", "message": "x", "path": "/s", "collision": None}
    _, _, bad, _ = c.verdict("P04", c.world(real={"skill_diagnostics": [diag]}, trailing_stdout=True))
    _, _, ok, _ = c.verdict("P04", c.world(real={"skill_diagnostics": []}, trailing_stdout=True))
    expect(ok and ok["verdict"] == "PASS", "control: a clean startup with extra stdout lines: %s" % (ok and ok["reason"]))
    expect(bad and bad["verdict"] == "FAIL", "a line other than the tagged result decided P04: %s" % (bad and bad["reason"]))


@case("F10_tagged_result_unit")
def _(c):
    mod = load_mod(c)
    tag = secrets.token_hex(16)
    good = 'PI_MATRIX_RESULT %s {"a": 1}' % tag
    for out, rc, want in (("x\n" + good + "\n{\"a\": 2}\n", 0, {"a": 1}), (good, 1, None), (good + "\n" + good, 0, None),
                          ('PI_MATRIX_RESULT %s {"a": 1}' % secrets.token_hex(16), 0, None), ("PI_MATRIX_RESULT %s [1]" % tag, 0, None),
                          ("PI_MATRIX_RESULT %s not json" % tag, 0, None), ('{"a": 1}', 0, None)):
        got = mod.tagged_result({"rc": rc, "out": out}, tag)
        expect(got == want, "tagged_result(%r, rc %s) = %r, want %r" % (out[-60:], rc, got, want))


# ------------------------------------------------------------------ identity, version consistency
@case("G_identity_on_every_record")
def _(c):
    canary = "pi-logic-canary-" + secrets.token_hex(8)
    rc, s, out, log = c.run(["--only", "P01"], c.world(), env_extra={"ANTHROPIC_API_KEY": PLACEHOLDER, "NODE_PATH": "/nonexistent_pi_logic",
                                                                     "PI_LOGIC_CANARY_AUTH": canary})
    rec = read_json(out / "iter_1" / "P01.json")
    i = (rec or {}).get("identity") or {}
    need = ("pi_version", "pi_bin", "pi_package_dir", "pi_package_version", "pi_package_digest_sha256", "harness_git_head", "harness_code_sha256",
            "argv", "pi_env", "helper_overridden", "mcp_helper", "mcp_helper_overridden", "node", "auth_env_names_set", "node_env_names_set")
    expect(all(k in i for k in need), "record identity lacks %s" % [k for k in need if k not in i])
    expect(i.get("pi_package_digest_sha256") and i.get("helper_overridden") is True and i.get("mcp_helper_overridden") is True and (s or {}).get("identity") == i,
           "identity incomplete or summary differs")
    expect("ANTHROPIC_API_KEY" in i["auth_env_names_set"] and "NODE_PATH" in i["node_env_names_set"], "env names not recorded: %s %s" % (i["auth_env_names_set"], i["node_env_names_set"]))
    expect(i["node"]["path"] and i["node"]["version"] and i["node"]["version"].startswith("v"), "node identity %s" % i["node"])
    expect(PLACEHOLDER not in json.dumps(rec) and PLACEHOLDER not in json.dumps(s), "an auth env VALUE reached the evidence")
    pe = i.get("pi_env") or {}
    expect(pe.get("values", {}).get("PI_MATRIX_CWD") == str(c.cwd), "control needle: an allowlisted PI_* path value is not recorded: %s" % pe)
    expect("PI_LOGIC_CANARY_AUTH" in pe.get("other_names_set", []) and "PI_LOGIC_CANARY_AUTH" not in pe.get("values", {}),
           "a PI_* variable off the allowlist was not recorded by name only: %s" % pe)
    blob = "".join(p.read_text() for p in out.rglob("*") if p.is_file())
    expect(canary not in blob, "the value of a PI_* variable off the allowlist reached the evidence")


@case("G_P01_binary_vs_package_mismatch")
def _(c):
    rc, s, rec, log = c.verdict("P01", c.world(), version="1.7.0")
    expect(rec and rec["verdict"] == "FAIL" and "binary reports" in rec["reason"], "P01 did not FAIL on a binary/package version mismatch: %s" % (rec and rec["reason"]))


# ------------------------------------------------------------------ pi decisions: startup model
REAL_MODEL = {"configured": "anthropic/claude-sonnet-4-6", "via": "scoped:first", "provider": "anthropic", "id": "claude-haiku-4-5",
              "baseUrl": "https://api.anthropic.com", "api": "anthropic-messages", "has_configured_auth": True, "enabled_models": ["anthropic/claude-haiku-4-5"]}


@case("NP1_startup_model_not_configured_default_unproven_map")
def _(c):
    rc, s, rec, log = c.verdict("P07", c.world(real={"model": REAL_MODEL}))
    expect(rec and rec["verdict"] == "FAIL", "want FAIL got %s: %s" % (rec and rec["verdict"], rec and rec["reason"]))
    expect(rec["reason"].startswith("unproven: no operator declaration for provider anthropic"), "reason: %s" % rec["reason"])
    expect(rec["observed"]["startup_model"] == "anthropic/claude-haiku-4-5", "P07 did not bind on the startup model")


@case("NP1b_startup_model_without_configured_auth")
def _(c):
    rc, s, rec, log = c.verdict("P07", c.world(real={"model": dict(REAL_MODEL, has_configured_auth=False)}))
    expect(rec and rec["verdict"] == "FAIL" and "no configured auth" in rec["reason"], "got %s" % (rec and rec["reason"]))


@case("NP2_fable_startup_model_behind_sonnet_default")
def _(c):
    rc, s, rec, log = c.verdict("P07", c.world(real={"model": dict(REAL_MODEL, id="claude-fable-5")}))
    expect(rec and rec["verdict"] == "FAIL" and "fable" in rec["reason"] and "11.4.231" in rec["reason"], "got %s" % (rec and rec["reason"]))


@case("NP3_model_needles_go_blind_when_scope_ignored")
def _(c):
    rc, s, rec, log = c.verdict("P07", c.world(real={"model": REAL_MODEL}, **{"break": "scope"}))
    expect(rec and rec["verdict"] == "BLIND" and "startup-model path" in rec["reason"], "got %s" % (rec and rec["reason"]))


@case("NP4_no_startup_model_fails")
def _(c):
    rc, s, rec, log = c.verdict("P07", c.world(real={"model": dict(REAL_MODEL, id=None)}))
    expect(rec and rec["verdict"] == "FAIL" and rec["reason"] == "pi starts with no model", "got %s" % (rec and rec["reason"]))


@case("NP5_untracked_plan_rule_not_enforced")
def _(c):
    # §11.4.215: the ':free'/nemotron rule cited an untracked plan and is removed; such a model reaches the ordinary checks
    rc, s, rec, log = c.verdict("P07", c.world(real={"model": dict(REAL_MODEL, id="nemotron-free")}))
    expect(rec and "plan Task" not in rec["reason"] and rec["reason"].startswith("unproven: no operator declaration"), "got %s" % (rec and rec["reason"]))


# ------------------------------------------------------------------ pi decisions: skills (P04), extension load (P11)
@case("P04_pass_and_fail_on_startup_diagnostics")
def _(c):
    _, _, r1, _ = c.verdict("P04", c.world(real={"skill_diagnostics": []}))
    _, _, r2, _ = c.verdict("P04", c.world(real={"skill_diagnostics": [{"type": "warning", "message": "x", "path": "/s", "collision": None}]}))
    expect(r1 and r1["verdict"] == "PASS", "clean startup: %s" % (r1 and r1["reason"]))
    expect(r2 and r2["verdict"] == "FAIL", "one diagnostic: %s" % (r2 and r2["reason"]))


@case("P04_needles_go_blind_without_diagnostics")
def _(c):
    _, _, r, _ = c.verdict("P04", c.world(real={"skill_diagnostics": []}, **{"break": "skills"}))
    expect(r and r["verdict"] == "BLIND", "got %s" % (r and r["reason"]))


def _links(c):
    (c.agent / "extensions").mkdir(exist_ok=True)
    out = {}
    for name, rel in (("pi-constitution.ts", "plugins/pi-constitution/pi-constitution.ts"), ("pi-jev-gate.ts", "plugins/pi-jev-gate/pi-jev-gate.ts")):
        (c.agent / "extensions" / name).symlink_to(REPO / rel); out[name] = os.path.realpath(REPO / rel)
    return out


@case("NL_P11_loaded_from_pi_result")
def _(c):
    L = _links(c)
    loaded = [{"path": p} for p in L.values()]
    _, _, ok, _ = c.verdict("P11", c.world(real={"extensions_loaded": loaded}))
    _, _, er, _ = c.verdict("P11", c.world(real={"extensions_loaded": loaded[1:], "extension_errors": [{"path": L["pi-constitution.ts"], "error": "boom"}]}))
    _, _, nl, _ = c.verdict("P11", c.world(real={"extensions_loaded": loaded[1:]}))
    expect(ok and ok["verdict"] == "PASS", "loaded: %s" % (ok and ok["reason"]))
    expect(er and er["verdict"] == "FAIL" and er["observed"]["pi-constitution.ts"]["load_error"] is True, "load error: %s" % (er and er["reason"]))
    expect(nl and nl["verdict"] == "FAIL" and nl["observed"]["pi-constitution.ts"]["loaded"] is False, "present but not loaded: %s" % (nl and nl["reason"]))


@case("NL_P11_needle_blind_when_errors_hidden")
def _(c):
    _, _, r, _ = c.verdict("P11", c.world(real={}, **{"break": "ext_errors"}))
    expect(r and r["verdict"] == "BLIND", "got %s" % (r and r["reason"]))


# ------------------------------------------------------------------ pi decisions: MCP adapter (P12)
AD = {"path": "/x/node_modules/pi-mcp-adapter/dist/index.js", "packageRoot": "/x/node_modules/pi-mcp-adapter", "packageName": "pi-mcp-adapter", "packageVersion": "7.0.1"}
GOOD_SERVERS = {"jev": {"disabled": False, "blocked": None}, "codegraph": {"disabled": False, "blocked": None}}


def p12(c, real=None, **w):
    return c.verdict("P12", c.world(real=dict({"extensions_loaded": [AD], "trusted": True}, **(real or {})), **w))[2]


@case("NL_P12_load_error_builtin_only_flag_trust")
def _(c):
    _, _, a, _ = c.verdict("P12", c.world(real={"extension_errors": [{"path": AD["path"], "error": "boom"}]}))
    _, _, b, _ = c.verdict("P12", c.world(real={}))
    _, _, f, _ = c.verdict("P12", c.world(real={}, mcp_flag=None))
    _, _, n, _ = c.verdict("P12", c.world(real={}, builtins=[]))
    t = p12(c, real={"trusted": None}, mcp_real={"servers": GOOD_SERVERS})
    expect(a and a["verdict"] == "FAIL" and "failed to load" in a["reason"], "adapter load error: %s" % (a and a["reason"]))
    expect(b and b["verdict"] == "BLIND" and "loaded no pi-mcp-adapter" in b["reason"], "builtin only: %s" % (b and b["reason"]))
    expect(f and f["verdict"] == "BLIND" and "MCP-enable flag" in f["reason"], "flag unreadable: %s" % (f and f["reason"]))
    expect(n and n["verdict"] == "BLIND", "no builtin mcp: %s" % (n and n["reason"]))
    expect(t and t["verdict"] == "BLIND" and "no project-trust decision" in t["reason"], "trust not a bool: %s" % (t and t["reason"]))


@case("NL_P12_more_than_one_adapter_blind")
def _(c):
    r = p12(c, real={"extensions_loaded": [AD, dict(AD, packageRoot="/y/node_modules/pi-mcp-adapter")]}, mcp_real={"servers": GOOD_SERVERS})
    expect(r and r["verdict"] == "BLIND" and "more than one" in r["reason"], "got %s" % (r and r["reason"]))


@case("NL_P12_adapter_version_pin")
def _(c):
    r = p12(c, real={"extensions_loaded": [dict(AD, packageVersion="7.0.0")]}, mcp_real={"servers": GOOD_SERVERS})
    expect(r and r["verdict"] == "FAIL" and "not the pinned 7.0.1" in r["reason"], "got %s" % (r and r["reason"]))


@case("NL_P12_needles_blind_when_gate_or_echo_broken")
def _(c):
    g = p12(c, mcp_real={"servers": GOOD_SERVERS}, **{"break": "mcp_gate"})
    e = p12(c, mcp_real={"servers": GOOD_SERVERS}, **{"break": "mcp_echo"})
    expect(g and g["verdict"] == "BLIND" and "needles failed on the adapter trust path" in g["reason"], "gate: %s" % (g and g["reason"]))
    expect(e and e["verdict"] == "BLIND" and "trust-echo-mismatch" in e["reason"], "echo: %s" % (e and e["reason"]))


@case("NL_P12_resolver_must_use_startup_trust")
def _(c):
    for tv in (True, False):
        r = p12(c, real={"trusted": tv}, mcp_real={"servers": GOOD_SERVERS, "trusted_echo": not tv})
        expect(r and r["verdict"] == "BLIND" and "did not apply pi's startup trust" in r["reason"], "trusted=%s: %s" % (tv, r and r["reason"]))


@case("NL_P12_fail_and_pass_branches")
def _(c):
    z = p12(c, mcp_real={"servers": {}})
    j = p12(c, mcp_real={"servers": dict(GOOD_SERVERS, jev={"disabled": False, "blocked": "untrusted"})})
    d = p12(c, mcp_real={"servers": dict(GOOD_SERVERS, codegraph={"disabled": True, "blocked": None})})
    m = p12(c, mcp_real={"servers": {"jev": GOOD_SERVERS["jev"]}})
    ok = p12(c, mcp_real={"servers": GOOD_SERVERS})
    expect(z and z["verdict"] == "FAIL" and "zero servers" in z["reason"], "zero: %s" % (z and z["reason"]))
    expect(j and j["verdict"] == "FAIL" and "blocked:untrusted" in j["reason"], "jev blocked: %s" % (j and j["reason"]))
    expect(d and d["verdict"] == "FAIL" and "disabled" in d["reason"], "codegraph disabled: %s" % (d and d["reason"]))
    expect(m and m["verdict"] == "FAIL" and "absent" in m["reason"], "codegraph absent: %s" % (m and m["reason"]))
    expect(ok and ok["verdict"] == "PASS" and ok["observed"]["project_trusted"] is True, "pass: %s" % (ok and ok["reason"]))


# ------------------------------------------------------------------ pi decisions: spinner remedy (P13)
@case("NL_P13_loaded_not_resolved")
def _(c):
    root = "/x/npm/node_modules/@pi-plugins/no-spinner"
    _, _, ok, _ = c.verdict("P13", c.world(real={"extensions_loaded": [{"path": root + "/index.js", "packageRoot": root, "packageName": "@pi-plugins/no-spinner", "packageVersion": "0.1.0"}]}))
    _, _, none, _ = c.verdict("P13", c.world(real={}))
    _, _, err, _ = c.verdict("P13", c.world(real={"extension_errors": [{"path": root + "/index.js", "error": "boom"}]}))
    expect(ok and ok["verdict"] == "PASS", "loaded: %s" % (ok and ok["reason"]))
    expect(none and none["verdict"] == "FAIL", "nothing loaded: %s" % (none and none["reason"]))
    expect(err and err["verdict"] == "FAIL" and "failed to load" in err["reason"], "load error: %s" % (err and err["reason"]))


@case("NL_P13_needles_blind_when_filter_ignored")
def _(c):
    _, _, r, _ = c.verdict("P13", c.world(real={}, **{"break": "pkg_filter"}))
    expect(r and r["verdict"] == "BLIND", "got %s" % (r and r["reason"]))


# ------------------------------------------------------------------ provider map, dead code, decision census, evidence history
@case("E_provider_map_malformed_is_blind_not_exception")
def _(c):
    mod = load_mod(c)
    expect(hasattr(mod, "load_provider_map"), "the harness has no provider-map loader that reports malformed maps")
    fake = c.base / "maprepo"; (fake / "tests/agents/pi").mkdir(parents=True)
    mod.REPO, mod.tracked_clean = fake, (lambda rel: True)
    for body, want in (({"map": []}, "malformed"), ([], "malformed"), ("not json", "malformed"), ({"map": {"anthropic": "anth"}}, None)):
        (fake / mod.PROVIDER_MAP).write_text(body if isinstance(body, str) else json.dumps(body))
        m, err = mod.load_provider_map()
        expect((err or "").startswith(want) if want else (err is None and m == {"anthropic": "anth"}), "map %r -> %r %r" % (body, m, err))


@case("J_dead_code_removed")
def _(c):
    src = pathlib.Path(c.h).read_text()
    expect("def t_p05d" in src, "control needle: harness source not readable")
    expect("def count_skill_warnings" not in src and "EXPECTED_CASES =" not in src, "dead code still present")
    expect(not (HERE / "helpers/pi_trust.mjs").exists(), "the second trust source helpers/pi_trust.mjs is still present")


@case("P_census_zero_undocumented_members")
def _(c):
    r = subprocess.run([sys.executable, "-I", str(HERE / "pi_decision_census.py"), str(c.h)], capture_output=True, text=True)
    expect(r.returncode == 0, "census rc %s: %s" % (r.returncode, r.stdout[-600:]))


def _git(*a, cwd, env=None):
    return subprocess.run(["git", "-C", str(cwd), *a], capture_output=True, text=True, env=env)


BRANCH_BASE = "bdc162a4"  # the main commit this branch starts from
# the four live-run directories that published auth-file digests, each with the commit that added it (never on this branch)
OLD_RUNS = {"20261207T192547Z": "3acaa71f", "20261207T195201Z": "9701002d", "20261207T201815Z": "843803d3", "20261207T205059Z": "b684e53c"}
# POSIX ERE (git grep -E, git log -G): a 64-hex digest keyed by auth.json. Only this SHAPE is searched, never a digest value.
SHAPE_RX = '"auth\\.json"[[:space:]]*:[[:space:]]*"[0-9a-f]{64}"'
QA = "docs/qa/pi_live"


def history_findings(repo, env, runs, base):
    """{instrument: what it saw} for auth-file digest evidence in `repo`: the tracked tree, the index, the path history of the
    evidence directory and of each old run directory, whether each old run commit is an ancestor, and the history of this branch
    (`base`..HEAD). {} = none. Paths, commit counts and return codes only: no file content and no digest value is reported.
    A git failure is a finding too (an instrument that cannot answer is never read as clean)."""
    needle = "pi_config_" + "sha256"  # assembled so this file is not itself a carrier of the needle (§11.4.201(7)(a))
    f = {}

    def g(*a):
        return _git(*a, cwd=repo, env=env)
    ls = g("ls-files", "--", QA)
    extra = [l for l in ls.stdout.splitlines() if l != QA + "/README.md"]
    if ls.returncode != 0 or extra:
        f["ls-files"] = "rc %d, %d tracked files besides the README %s" % (ls.returncode, len(extra), extra[:2])
    ph = g("log", "--format=", "--name-only", "HEAD", "--", QA)
    extra = sorted({l for l in ph.stdout.splitlines() if l and l != QA + "/README.md"})
    if ph.returncode != 0 or extra:
        f["path-history"] = "rc %d, %d other paths in the history of %s %s" % (ph.returncode, len(extra), QA, extra[:2])
    for d, commit in sorted(runs.items()):
        dh = g("log", "--format=%H", "HEAD", "--", "%s/%s" % (QA, d))
        if dh.returncode != 0 or dh.stdout.strip():
            f["dir-history:" + d] = "rc %d, %d commits" % (dh.returncode, len(dh.stdout.split()))
        if g("merge-base", "--is-ancestor", commit, "HEAD").returncode == 0:
            f["ancestor:" + d] = "the commit %s that added %s is an ancestor of HEAD" % (commit, d)
    for name, args in (("index-needle", ("-l", needle)), ("index-shape", ("-E", "-l", SHAPE_RX))):
        r = g("grep", "--cached", *args)
        if r.returncode != 1:
            f[name] = "rc %d, %d files" % (r.returncode, len(r.stdout.split()))
    for name, rng in (("branch-shape", ("%s..HEAD" % base,)), ("path-shape", ("HEAD", "--", QA))):
        r = g("log", "-G", SHAPE_RX, "--format=%H", *rng)
        if r.returncode != 0 or r.stdout.strip():
            f[name] = "rc %d, %d commits" % (r.returncode, len(r.stdout.split()))
    return f


@case("H_no_auth_hash_evidence_in_branch")
def _(c):
    # control needle: a throw-away repo with a README commit, then a planted run directory carrying a fresh random 64-hex value
    # under the auth.json key. Every instrument must see the plant, or a clean answer from the real repo says nothing.
    tr = c.base / "hrepo"
    genv = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_OPTIONAL_LOCKS="0")
    for k in [k for k in genv if k.startswith("GIT_") and k not in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_NOSYSTEM", "GIT_OPTIONAL_LOCKS")]:
        del genv[k]
    commit = ("-c", "user.name=pi-logic", "-c", "user.email=pi-logic@invalid", "-c", "commit.gpgsign=false", "commit", "-q", "-m")
    _git("init", "-q", str(tr), cwd=c.base, env=genv)
    (tr / QA).mkdir(parents=True); (tr / QA / "README.md").write_text("readme\n")
    _git("add", "-A", cwd=tr, env=genv); _git(*commit, "base", cwd=tr, env=genv)
    base = _git("rev-parse", "HEAD", cwd=tr, env=genv).stdout.strip()
    d = sorted(OLD_RUNS)[0]
    (tr / QA / d).mkdir()
    (tr / QA / d / "summary.json").write_text(json.dumps({"pi_config_" + "sha256_before": {"auth.json": secrets.token_hex(32)}}, indent=2))
    _git("add", "-A", cwd=tr, env=genv); _git(*commit, "plant", cwd=tr, env=genv)
    plant = _git("rev-parse", "HEAD", cwd=tr, env=genv).stdout.strip()
    want = {"ls-files", "path-history", "dir-history:" + d, "ancestor:" + d, "index-needle", "index-shape", "branch-shape", "path-shape"}
    ctl = history_findings(tr, genv, {d: plant}, base)
    expect(set(ctl) == want, "control needle: instruments that did not see the plant: %s (saw %s)" % (sorted(want - set(ctl)), sorted(ctl)))
    real = history_findings(REPO, dict(os.environ, GIT_OPTIONAL_LOCKS="0"), OLD_RUNS, BRANCH_BASE)
    expect(not real, "auth-file digest evidence is reachable from this branch: %s" % real)


def rm_tmp_child(base, prefix="pi_logic_"):
    # guarded recursive delete (§11.4.287): only a mkdtemp dir of ours (prefix pi_logic_ or pi_matrix_sbx_) directly under the
    # temp root, never a symlink
    base_r = os.path.realpath(base); tmp = os.path.realpath(tempfile.gettempdir())
    if (prefix not in ("pi_logic_", "pi_matrix_sbx_") or os.path.dirname(base_r) != tmp or not os.path.basename(base_r).startswith(prefix)
            or os.path.islink(base) or not shutil.rmtree.avoids_symlink_attacks):
        raise RuntimeError("refusing to remove %r" % base)
    for dp, dn, fn in os.walk(base_r):  # restore owner write on fixture dirs (the walk never follows symlinks)
        for d in dn:
            p = os.path.join(dp, d)
            if not os.path.islink(p):
                os.chmod(p, 0o755)
    shutil.rmtree(base_r)


def rm_tmpfs_child(d):
    # guarded recursive delete (§11.4.287): only a mkdtemp dir of ours (prefix pi_logic_tmp_) directly under the tmpfs root,
    # never a symlink; owner write is restored on every dir first (overlay work dirs are mode 0); the walk never follows symlinks
    r = os.path.realpath(d)
    if (os.path.dirname(r) != TMPFS_ROOT or not os.path.basename(r).startswith(TMPFS_PREFIX) or os.path.islink(d)
            or not shutil.rmtree.avoids_symlink_attacks):
        raise RuntimeError("refusing to remove %r" % d)
    for dp, dn, _ in os.walk(r):
        for x in dn:
            q = os.path.join(dp, x)
            if not os.path.islink(q):
                os.chmod(q, 0o755)
    shutil.rmtree(r)


def tmpfs_root_problem():
    """None when PI_LOGIC_TMPFS is a writable tmpfs dir outside the home directory, else why not (the suite cannot set up)."""
    try:
        fd = os.open(TMPFS_ROOT, os.O_PATH | os.O_DIRECTORY)
        try:
            mid = [l.split()[1] for l in open("/proc/self/fdinfo/%d" % fd).read().splitlines() if l.startswith("mnt_id:")][0]
        finally:
            os.close(fd)
        fstype = [l.split(" - ")[1].split()[0] for l in open("/proc/self/mountinfo").read().splitlines() if l.split()[0] == mid][0]
    except (OSError, IndexError) as e:
        return "PI_LOGIC_TMPFS %s cannot be read (%s)" % (TMPFS_ROOT, e)
    if fstype != "tmpfs":
        return "PI_LOGIC_TMPFS %s is on %s, not tmpfs" % (TMPFS_ROOT, fstype)
    home = os.path.realpath(REAL_HOME)
    if TMPFS_ROOT == home or TMPFS_ROOT.startswith(home + os.sep) or not os.access(TMPFS_ROOT, os.W_OK | os.X_OK):
        return "PI_LOGIC_TMPFS %s is inside the home directory or not writable" % TMPFS_ROOT
    return None


def after_case(c):
    """What a case leaves behind FAILs it: a sandbox base it did not assert (base_kept) or a process still carrying one of its tokens."""
    left = c.leftover()
    expect(not left or c.allow_left, "sandbox base(s) left in the temp root: %s" % left)
    alive = survivors(c.tokens, 10)
    expect(not alive, "processes of the case still run: %s" % alive)


class CaseTimeout(Exception):
    pass


# Per-case bound. MEASURED 2026-12-09 on the 16-CPU host at a 1-minute load of 66 to 98 (factor about 4 to 6): the slowest
# case (LC_timeout_kills_the_sandbox_then_cleans) took 15 s, the whole suite 85 to 157 s. A case that runs past this bound
# is a hang (a mutated loop that never ends, a wait that never returns) and FAILS with CaseTimeout, so its cleanup still runs.
# The base of 60 s per load factor unit is about 17x the slowest measured case at the measured load.
CASE_BOUND_BASE_S = 60.0


def case_bound():
    try:
        f = os.getloadavg()[0] / (os.cpu_count() or 1)
    except OSError:
        f = 8.0
    return int(CASE_BOUND_BASE_S * min(8.0, max(1.0, f)))


def _on_alarm(signum, frame):
    raise CaseTimeout("the case ran past its bound of %d s (a hang)" % _BOUND["s"])


_BOUND = {"s": 0}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--harness", default=str(HERE / "pi_live_matrix.py"))
    ap.add_argument("--only", action="append")
    ap.add_argument("--skip", action="append")
    ap.add_argument("--failfast", action="store_true")
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    if a.list:
        print("\n".join(n for n, _ in CASES)); return 0
    if not shutil.which("bwrap") or not shutil.which("node"):
        print("setup: bwrap and node are required"); return 2
    why = tmpfs_root_problem()
    st = os.path.realpath(tempfile.gettempdir())
    if not why and any(st == d or st.startswith(d + os.sep) for d in ("/tmp", "/dev")):
        why = "the suite's TMPDIR %s is under /tmp or /dev, which the sandbox does not see (its fixtures live there)" % st
    if why:
        print("setup: %s (set PI_LOGIC_TMPFS to a tmpfs dir, e.g. /dev/shm)" % why); return 2
    for k in CLEAN_ENV:
        os.environ.pop(k, None)
    sel = [x for x in CASES if (not a.only or x[0] in a.only) and not (a.skip and x[0] in a.skip)]
    unknown = [n for n in (a.only or []) + (a.skip or []) if n not in [x[0] for x in CASES]]
    if unknown:
        print("setup: unknown case names %s" % unknown); return 2
    fails = 0
    t0 = time.time()
    for name, fn in sel:
        base = pathlib.Path(tempfile.mkdtemp(prefix="pi_logic_"))
        c, err = None, None
        try:
            try:
                c = Ctx(pathlib.Path(a.harness).resolve(), base)
                _BOUND["s"] = case_bound()
                signal.signal(signal.SIGALRM, _on_alarm)
                signal.alarm(_BOUND["s"])
                try:
                    fn(c)
                    after_case(c)
                finally:
                    signal.alarm(0)
            except Exception as e:
                err = e
        finally:
            try:
                if c is not None:
                    c.cleanup()
            except Exception as e:
                err = err or e
            finally:
                try:
                    if c is not None:
                        rm_tmpfs_child(c.tmp)
                finally:
                    rm_tmp_child(base)
        if err is None:
            print("PASS  %s" % name, flush=True)
        else:
            fails += 1; print("FAIL  %s  %s: %s" % (name, type(err).__name__, str(err)[:400]), flush=True)
        if fails and a.failfast:
            break
    print("total=%d passed=%d failed=%d secs=%.0f harness=%s" % (len(sel), len(sel) - fails, fails, time.time() - t0, a.harness))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
