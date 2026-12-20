#!/usr/bin/env python3
"""Hermetic logic suite for tests/agents/pi/fixtures/pi_live_matrix.py (review pi2 r1 findings RC1-RC10, H). UNIT-CLASS: no real pi,
no model call, no network.

Most cases run the harness as a subprocess through its REAL entry point and its REAL bubblewrap sandbox, with test doubles
(tests/agents/pi/hermetic/ and fixtures/fake_pi.py: a fake pi CLI, a fake pi startup helper, a fake MCP resolver, a fake package dir) standing in for
pi. A PASS here proves the harness's decision logic, its sandbox self-proof, its verdict channel and its write boundary; it
proves NOTHING about pi (§11.4.289). The live run against the real pi is owed to an operator-approved window.

Golden-TRUE fixtures (§11.4.201(3), §11.4.107(10)): every sandbox proof element, every outer guard and every P07/P12 FAIL/BLIND
branch has a case that builds the failing condition and asserts the SPECIFIC refusal or verdict, so a mutant that drops one
element is killed even when another element would also refuse. The sandbox perturbations are made by a bwrap wrapper written
by this suite (PERTURB_BWRAP): it edits the namespace arguments, then executes the real bwrap.
Pure functions of the harness (check_out, verify_bundle, safety_problems, write_files, rm_sandbox) are also tested in-process
on a module loaded from the harness under test.

Never sets HOME, never reads ~/.pi or ~/.config. Fixtures live under the temp root; two cases name a path inside the home
directory that must NEVER exist on the real disk (a would-be agent dir, a would-be symlink): the harness's home overlay keeps
them out, and the cases FAIL (and do not delete anything in home) if they ever appear.
usage: test_pi_live_matrix_logic.py [--harness <fixtures/pi_live_matrix.py>] [--only NAME ...] [--skip NAME ...] [--failfast] [--list]
Exit: 0 every selected case passed | 1 a case failed | 2 the suite could not set up.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import argparse, base64, hashlib, hmac, importlib.util, json, os, pathlib, pwd, re, secrets, shutil, stat, subprocess, sys, tempfile, time, types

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
import os, shutil, sys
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
        self.agent = base / "agent"; self.agent.mkdir()
        self.cwd = base / "cwd"; self.cwd.mkdir()
        self.n = 0
        self.last_log = ""

    def fresh(self, stem):
        self.n += 1
        return self.base / ("%s_%d" % (stem, self.n))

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
        env.update(PI_MATRIX_PI_BIN=str(HERE / "fixtures" / "fake_pi.py"), PI_PACKAGE_DIR=str(self.pkg(version)), PI_AGENT_DIR=str(agent or self.agent),
                   PI_MATRIX_CWD=str(self.cwd), PI_MATRIX_STARTUP_HELPER=str(FAKE / "fake_pi_startup.mjs"),
                   PI_MATRIX_MCP_HELPER=str(FAKE / "fake_mcp_resolve.mjs"), PI_FAKE_WORLD=str(world))
        if path is not None:
            env["PATH"] = str(path)
        env.update(env_extra or {})
        return env

    def run(self, args, world, out=None, stdin=None, **kw):
        out = pathlib.Path(out) if out else self.fresh("out")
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


# ------------------------------------------------------------------ sandbox, happy path and the --out boundary (A, B, RC1)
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
    # P2: a temp root inside the home directory is never a write root (the temp root is faked inside the fixture home)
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


@case("SX2b_no_namespace_fails_closed")
def _(c):
    refused_with(c, c.perturbed(["exec_no_ns"]), "inner sandbox proof failed")


@case("SX2c_forged_bundle_refused")
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(), **c.perturbed(["forge_bundle"]))
    probs = (read_json(out / "outer_refusal.json") or {}).get("problems") or []
    expect(rc == 2 and s is None and any("authentication failed" in p for p in probs), "rc %s problems %s" % (rc, probs))


@case("SX2d_reentry_guard")
def _(c):
    cnt = c.fresh("counter")
    rc, s, out, log = c.run(["--only", "P01"], c.world(), **c.perturbed(["strip_inner"], PI_LOGIC_COUNTER=str(cnt)))
    expect(rc == 2 and s is None, "rc %s (want 2)" % rc)
    expect("re-entered the outer" in log, "the re-entered outer did not stop at its depth guard: %s" % log[-400:])
    expect(cnt.read_text() == "1", "the bwrap stand-in ran %s times (the guard must stop at the first re-entry)" % cnt.read_text())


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


# ------------------------------------------------------------------ the inner self-proof, one golden-TRUE per element (RC2, R1-R3, R12)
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


@case("PR_rw_allowlist")
def _(c):
    sc = c.fresh("scratch_mnt"); sc.mkdir()
    tag = secrets.token_hex(4)
    refused_with(c, c.perturbed(["extra_bind_home"], PI_LOGIC_SCRATCH=str(sc), PI_LOGIC_TAG=tag),
                 "read-write mount not allowed: %s/.pi_matrix_logic_mnt_%s" % (REAL_HOME, tag))
    expect(not (REAL_HOME / (".pi_matrix_logic_mnt_" + tag)).exists(), "the mount point reached the real home")


@case("PR_agent_overlay_not_bind")
def _(c):
    probs = refused_with(c, c.perturbed(["agent_bind"]), "no overlay with the outer's agent upper dir on")
    expect(any("read-write mount not allowed: %s" % os.path.realpath(c.agent) in p for p in probs), "a read-write agent bind passed the allowlist: %s" % probs)


@case("PR_exit_status_bound_to_bundle")
def _(c):
    refused_with(c, c.perturbed(["exit:7"]), "inner exit status 7 differs from the bundle rc 0")


# ------------------------------------------------------------------ outer host/data safety (R4-R6, P3)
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


# ------------------------------------------------------------------ verdict channel and evidence writes (RC3, RC4, RC6)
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
    odd = json.dumps({"id": "P01", "iteration": 1, "verdict": "MAYBE"}, sort_keys=True)
    chk(line(mut(records={"iter_1": {"P01": rec, "P02": odd}})), "record iter_1/P02 is malformed")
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
        for wrong in (c.fresh("pi_matrix_sbx_nested"), direct):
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


# ------------------------------------------------------------------ identity (G, RC7), version consistency
@case("G_identity_on_every_record")
def _(c):
    rc, s, rec, log = c.verdict("P01", c.world(), env_extra={"ANTHROPIC_API_KEY": PLACEHOLDER, "NODE_PATH": "/nonexistent_pi_logic"})
    i = (rec or {}).get("identity") or {}
    need = ("pi_version", "pi_bin", "pi_package_dir", "pi_package_version", "pi_package_digest_sha256", "harness_git_head", "harness_code_sha256",
            "argv", "pi_env", "helper_overridden", "mcp_helper", "mcp_helper_overridden", "node", "auth_env_names_set", "node_env_names_set")
    expect(all(k in i for k in need), "record identity lacks %s" % [k for k in need if k not in i])
    expect(i.get("pi_package_digest_sha256") and i.get("helper_overridden") is True and i.get("mcp_helper_overridden") is True and (s or {}).get("identity") == i,
           "identity incomplete or summary differs")
    expect("ANTHROPIC_API_KEY" in i["auth_env_names_set"] and "NODE_PATH" in i["node_env_names_set"], "env names not recorded: %s %s" % (i["auth_env_names_set"], i["node_env_names_set"]))
    expect(i["node"]["path"] and i["node"]["version"] and i["node"]["version"].startswith("v"), "node identity %s" % i["node"])
    expect(PLACEHOLDER not in json.dumps(rec) and PLACEHOLDER not in json.dumps(s), "an auth env VALUE reached the evidence")


@case("G_P01_binary_vs_package_mismatch")
def _(c):
    rc, s, rec, log = c.verdict("P01", c.world(), version="1.7.0")
    expect(rec and rec["verdict"] == "FAIL" and "binary reports" in rec["reason"], "P01 did not FAIL on a binary/package version mismatch: %s" % (rec and rec["reason"]))


# ------------------------------------------------------------------ class P: startup model (C, R13, R14, R16)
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
    # P4 / §11.4.215: the ':free'/nemotron rule cited an untracked plan and is removed; such a model reaches the ordinary checks
    rc, s, rec, log = c.verdict("P07", c.world(real={"model": dict(REAL_MODEL, id="nemotron-free")}))
    expect(rec and "plan Task" not in rec["reason"] and rec["reason"].startswith("unproven: no operator declaration"), "got %s" % (rec and rec["reason"]))


# ------------------------------------------------------------------ class P: skills (P04), extension load (P11)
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


# ------------------------------------------------------------------ class P: MCP adapter (P12, D, F, RC8, R15)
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


# ------------------------------------------------------------------ class P: spinner remedy (P13, D)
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


# ------------------------------------------------------------------ process-doc (E, J), census (P, RC8), evidence history (H)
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
    expect(not (HERE / "helpers/pi_trust.mjs").exists(), "the second trust source helpers/pi_trust.mjs is still present (RC8)")


@case("P_census_zero_undocumented_members")
def _(c):
    r = subprocess.run([sys.executable, "-I", str(HERE / "fixtures" / "pi_decision_census.py"), str(pathlib.Path(c.h).parent.parent)], capture_output=True, text=True)
    expect(r.returncode == 0, "census rc %s: %s" % (r.returncode, r.stdout[-600:]))


def _git(*a, cwd, env=None):
    return subprocess.run(["git", "-C", str(cwd), *a], capture_output=True, text=True, env=env)


@case("H_no_auth_hash_evidence_in_branch")
def _(c):
    needle = "pi_config_" + "sha256"  # assembled so this file is not itself a carrier of the needle (§11.4.201(7)(a))
    gone = "docs/qa/pi_live/20261207T205059Z"
    # control needle on a throw-away repo built here (H-test): the SAME git grep / git log calls must see a planted needle
    tr = c.base / "hrepo"
    genv = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_OPTIONAL_LOCKS="0")
    for k in [k for k in genv if k.startswith("GIT_") and k not in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_NOSYSTEM", "GIT_OPTIONAL_LOCKS")]:
        del genv[k]
    _git("init", "-q", str(tr), cwd=c.base, env=genv)
    (tr / gone).mkdir(parents=True); (tr / gone / "summary.json").write_text('{"%s_before": {"x": "0"}}' % needle)
    _git("add", "-A", cwd=tr, env=genv)
    _git("-c", "user.name=pi-logic", "-c", "user.email=pi-logic@invalid", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "plant", cwd=tr, env=genv)
    ctl_grep = _git("grep", "-l", needle, "HEAD", "--", "docs/qa/pi_live", cwd=tr, env=genv)
    ctl_log = _git("log", "--format=%H", "HEAD", "--", gone, cwd=tr, env=genv)
    expect(ctl_grep.returncode == 0 and ctl_grep.stdout.strip() and ctl_log.stdout.strip(), "control needle: the instrument cannot see a planted needle")
    renv = dict(os.environ, GIT_OPTIONAL_LOCKS="0")
    ls = _git("ls-files", "--", "docs/qa/pi_live", cwd=REPO, env=renv)
    gg = _git("grep", "--cached", "-l", needle, cwd=REPO, env=renv)
    lg = _git("log", "--format=%H", "HEAD", "--", gone, cwd=REPO, env=renv)
    expect(ls.returncode == 0 and not [l for l in ls.stdout.splitlines() if "20261207T205059Z" in l], "the auth-hash evidence directory is tracked")
    expect(gg.returncode == 1 and not gg.stdout.strip(), "the needle is in the index: %s" % gg.stdout.strip())
    expect(lg.returncode == 0 and not lg.stdout.strip(), "a commit of this branch carries %s: %s" % (gone, lg.stdout.split()[:3]))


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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--harness", default=str(HERE / "fixtures" / "pi_live_matrix.py"))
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
        try:
            fn(Ctx(pathlib.Path(a.harness).resolve(), base)); print("PASS  %s" % name, flush=True)
        except Exception as e:
            fails += 1; print("FAIL  %s  %s: %s" % (name, type(e).__name__, str(e)[:400]), flush=True)
        finally:
            rm_tmp_child(base)
        if fails and a.failfast:
            break
    print("total=%d passed=%d failed=%d secs=%.0f harness=%s" % (len(sel), len(sel) - fails, fails, time.time() - t0, a.harness))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
