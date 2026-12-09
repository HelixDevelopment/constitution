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
Every case gets its own temp root for the harness (TMPDIR = <case dir>/tmp): after the case, a sandbox base left there FAILs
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


class Ctx:
    def __init__(self, harness, base):
        self.h, self.base = harness, base
        self.tmp = base / "tmp"; self.tmp.mkdir()  # the harness's temp root for this case (TMPDIR): its sandbox base goes here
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

    def leftover(self):
        return sorted(n for n in os.listdir(self.tmp) if n.startswith("pi_matrix_sbx_"))

    def token(self, needle=None):
        """A command-line token watched after the case: any process of this uid still carrying it FAILs the case and is killed.
        Only a fresh random token or a path inside this case's own base dir is accepted, so a cleanup can never match a process
        of another case or of the host (an --out of '/' or of the home directory is a test INPUT, never a token)."""
        t = needle or "pi_logic_tok_" + secrets.token_hex(8)
        if not (re.fullmatch(r"pi_logic_tok_[0-9a-f]{16}", t) or t.startswith(str(self.base) + os.sep)):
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
        k = self.fresh("pkg_" + version); (k / "dist/core").mkdir(parents=True)
        (k / "package.json").write_text(json.dumps({"name": "@earendil-works/pi-coding-agent", "version": version}))
        shutil.copy(FAKE / "fake_auth_storage.mjs", k / "dist/core/auth-storage.js")
        return k

    def world(self, **w):
        w.setdefault("pi_version", "1.8.0"); w.setdefault("real_agent", str(self.agent))
        p = self.fresh("world").with_suffix(".json"); p.write_text(json.dumps(w)); return p

    def bin_dir(self, bwrap_src=None):
        """A PATH dir holding node, git and python3 (links to the real tools) and, optionally, a bwrap of our own."""
        d = self.fresh("bin"); d.mkdir()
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
    a = types.SimpleNamespace(out=str(c.fresh("out")), timeout=60, iterations=1, only=["P01"], spacing=0)
    rc = mod.outer(a, ["--out", a.out])
    expect(rc == 2, "rc %s (want 2): a temp root inside the home directory was not refused first" % rc)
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
            "p = m.sandbox_proof({'upper': '/nonexistent_pi_logic_u', 'nonce': 'n', 'nonce_name': '.pi_matrix_nonce_x', 'upper_agent': None,"
            " 'agent_overlay': None, 'outer_ns': m.ns_ids()})\n"
            "print(json.dumps({'pdeathsig': m.parent_death_signal(), 'problems': p['problems']}))\n")
    need, got = "parent-death signal is not SIGKILL", {}
    for mode in ("set", "unset"):
        r = subprocess.run([sys.executable, "-I", "-c", code, str(c.h), mode], capture_output=True, text=True, timeout=120, env=c.env(c.world()))
        expect(r.returncode == 0, "probe %s rc %s: %s" % (mode, r.returncode, r.stderr[-300:]))
        got[mode] = json.loads(r.stdout.strip().splitlines()[-1])
    expect(got["set"]["pdeathsig"] == signal.SIGKILL and not any(need in p for p in got["set"]["problems"]), "set: %s" % got["set"])
    expect(got["unset"]["pdeathsig"] == 0 and any(need in p for p in got["unset"]["problems"]), "unset: %s" % got["unset"])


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


def after_case(c):
    """What a case leaves behind FAILs it: a sandbox base it did not assert (base_kept) or a process still carrying one of its tokens."""
    left = c.leftover()
    expect(not left or c.allow_left, "sandbox base(s) left in the temp root: %s" % left)
    alive = survivors(c.tokens, 10)
    expect(not alive, "processes of the case still run: %s" % alive)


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
                fn(c)
                after_case(c)
            except Exception as e:
                err = e
        finally:
            try:
                if c is not None:
                    c.cleanup()
            except Exception as e:
                err = err or e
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
