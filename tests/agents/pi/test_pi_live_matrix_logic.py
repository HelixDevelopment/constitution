#!/usr/bin/env python3
"""Hermetic logic suite for tests/agents/pi/pi_live_matrix.py (review r5 findings A-J). UNIT-CLASS: no real pi, no model call.

Every case runs the harness as a subprocess through its REAL entry point and its REAL bubblewrap sandbox, with test doubles
(tests/agents/pi/hermetic/: a fake pi CLI, a fake pi startup helper, a fake package dir) standing in for pi. A PASS here proves
the harness's decision logic and its write boundary; it proves NOTHING about pi (§11.4.289). The live run against the real pi
is owed to an operator-approved window.

Never sets HOME, never reads ~/.pi or ~/.config: the agent dir, cwd and package dir are fixtures under the temp root.
usage: test_pi_live_matrix_logic.py [--harness <pi_live_matrix.py>] [--old] [--only NAME ...]
  --old  run only the cases that are safe against an older harness (used to measure RED on the pre-fix tree).
Exit: 0 every selected case passed | 1 a case failed | 2 the suite could not set up.
"""
import argparse, json, os, pathlib, pwd, secrets, shutil, stat, subprocess, sys, tempfile, importlib.util

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
FAKE = HERE / "hermetic"
REAL_HOME = pathlib.Path(pwd.getpwuid(os.getuid()).pw_dir)
CLEAN_ENV = ("PI_MATRIX_SANDBOX_UPPER", "PI_MATRIX_SANDBOX_NONCE", "PI_MATRIX_SANDBOX_NONCE_FILE", "PI_MATRIX_OUTER_DEPTH",
             "PI_AGENT_DIR", "PI_CODING_AGENT_DIR", "PI_PACKAGE_DIR", "PI_MATRIX_CWD", "PI_MATRIX_PI_BIN", "PI_MATRIX_STARTUP_HELPER", "PI_FAKE_WORLD")
CASES = []


def case(name, old_safe=False):
    def deco(fn):
        CASES.append((name, fn, old_safe)); return fn
    return deco


class Ctx:
    def __init__(self, harness, base):
        self.h, self.base = harness, base
        self.agent = base / "agent"; self.agent.mkdir()
        self.cwd = base / "cwd"; self.cwd.mkdir()
        self.n = 0

    def pkg(self, version="1.8.0"):
        k = self.base / ("pkg_%s_%d" % (version, self.n)); (k / "dist/core").mkdir(parents=True)
        (k / "package.json").write_text(json.dumps({"name": "@earendil-works/pi-coding-agent", "version": version}))
        shutil.copy(FAKE / "fake_auth_storage.mjs", k / "dist/core/auth-storage.js")
        return k

    def world(self, **w):
        w.setdefault("pi_version", "1.8.0"); w.setdefault("real_agent", str(self.agent))
        self.n += 1
        p = self.base / ("world_%d.json" % self.n); p.write_text(json.dumps(w)); return p

    def bin_dir(self, bwrap=None):
        """A PATH dir holding node, git and python3 (links to the real tools) and, optionally, a bwrap of our own."""
        self.n += 1
        d = self.base / ("bin_%d" % self.n); d.mkdir()
        for t in ("node", "git", "python3"):
            (d / t).symlink_to(shutil.which(t))
        if bwrap:
            (d / "bwrap").write_text(bwrap); (d / "bwrap").chmod(0o755)
        return d

    def run(self, args, world, version="1.8.0", path=None, env_extra=None, out=None):
        self.n += 1
        out = out or (self.base / ("out_%d" % self.n))
        env = {k: v for k, v in os.environ.items() if k not in CLEAN_ENV}
        env.update(PI_MATRIX_PI_BIN=str(FAKE / "fake_pi.py"), PI_PACKAGE_DIR=str(self.pkg(version)), PI_AGENT_DIR=str(self.agent),
                   PI_MATRIX_CWD=str(self.cwd), PI_MATRIX_STARTUP_HELPER=str(FAKE / "fake_pi_startup.mjs"), PI_FAKE_WORLD=str(world))
        if path is not None:
            env["PATH"] = str(path)
        env.update(env_extra or {})
        p = subprocess.run([sys.executable, "-I", str(self.h), "--out", str(out), "--iterations", "1", "--spacing", "0", *args],
                           capture_output=True, text=True, env=env, timeout=600)
        summ = None
        try:
            summ = json.loads((out / "summary.json").read_text())
        except Exception:
            pass
        return p.returncode, summ, out, p.stdout + p.stderr

    def verdict(self, tid, world, **kw):
        rc, s, out, log = self.run(["--only", tid], world, **kw)
        rec = None
        try:
            rec = json.loads((out / "iter_1" / (tid + ".json")).read_text())
        except Exception:
            pass
        return rc, s, rec, log


def expect(cond, msg):
    if not cond:
        raise AssertionError(msg)


# ------------------------------------------------------------------ sandbox (finding A, B)
RECORDING_BWRAP = "#!/bin/sh\necho called >> \"$PI_LOGIC_BWRAP_RECORD\"\nexit 0\n"
EXEC_FAKE_BWRAP = "#!/bin/sh\nwhile [ \"$#\" -gt 0 ] && [ \"$1\" != \"--\" ]; do shift; done\nshift\nexec \"$@\"\n"


@case("SX_ok_real_bwrap_proof", old_safe=True)
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world())
    expect(rc == 0, "rc %s: %s" % (rc, log[-400:]))
    expect(s and s.get("sandbox_proof", {}).get("ok") is True and s.get("sandbox", {}).get("inner_proof_ok") is True, "no passing inner sandbox proof in the summary")


def _refused(c, target, check_absent=None):
    rec = c.base / ("bwrap_rec_%d" % (c.n + 1))
    rc, s, out, log = c.run(["--only", "P01"], c.world(), path=str(c.bin_dir(RECORDING_BWRAP)) + ":" + os.environ["PATH"],
                            env_extra={"PI_LOGIC_BWRAP_RECORD": str(rec)}, out=pathlib.Path(target))
    expect(rc == 64, "rc %s (want 64) for --out %s" % (rc, target))
    expect(not rec.exists(), "bwrap was started for a refused --out %s" % target)
    if check_absent:
        expect(not pathlib.Path(check_absent).exists(), "refused --out %s was created" % check_absent)


@case("SX1a_out_home", old_safe=True)
def _(c):
    _refused(c, REAL_HOME)


@case("SX1b_out_home_parent", old_safe=True)
def _(c):
    _refused(c, REAL_HOME.parent)


@case("SX1c_out_root", old_safe=True)
def _(c):
    _refused(c, "/")


@case("SX1d_out_home_subdir_not_created")
def _(c):
    t = REAL_HOME / ("pi_matrix_logic_must_not_exist_" + secrets.token_hex(4))
    _refused(c, t, check_absent=t)


@case("SX1e_out_symlink_to_home", old_safe=True)
def _(c):
    link = c.base / "link_home"; link.symlink_to(REAL_HOME)
    _refused(c, link)


@case("SX1f_out_dotdot_to_root", old_safe=True)
def _(c):
    _refused(c, str(c.base) + "/.." * (len(c.base.parts) + 1))


@case("SX1g_out_pi_and_config")
def _(c):
    _refused(c, REAL_HOME / ".pi" / ("x_" + secrets.token_hex(4)))
    _refused(c, REAL_HOME / ".config" / ("x_" + secrets.token_hex(4)))


@case("SX1h_out_repo_root", old_safe=True)
def _(c):
    _refused(c, REPO)


@case("SX1i_out_agent_dir", old_safe=True)
def _(c):
    _refused(c, c.agent)


@case("SX2_external_sandbox_env_fails_closed", old_safe=True)
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(), env_extra={"PI_MATRIX_SANDBOX_UPPER": str(c.base / "fake_upper")})
    expect(rc == 2, "rc %s (want 2): an externally set sandbox variable skipped the sandbox" % rc)
    expect(s is None, "tests ran without a sandbox proof")


@case("SX2b_exec_fake_bwrap_fails_closed", old_safe=True)
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(), path=str(c.bin_dir(EXEC_FAKE_BWRAP)) + ":" + os.environ["PATH"])
    expect(rc == 2, "rc %s (want 2): a bwrap that builds no namespace was accepted" % rc)


FORGING_BWRAP = ("#!/bin/sh\nwhile [ \"$#\" -gt 0 ] && [ \"$1\" != \"--out\" ]; do shift; done\n"
                 "mkdir -p \"$2\" && printf '{\"tests\": []}' > \"$2/summary.json\"\nexit 0\n")


@case("SX2c_forged_summary_without_proof_refused", old_safe=True)
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(), path=str(c.bin_dir(FORGING_BWRAP)) + ":" + os.environ["PATH"])
    expect(rc == 2, "rc %s (want 2): the outer accepted a summary that carries no inner sandbox proof" % rc)


@case("SX3_no_bwrap", old_safe=True)
def _(c):
    rc, s, out, log = c.run(["--only", "P01"], c.world(), path=str(c.bin_dir()))
    expect(rc == 2, "rc %s (want 2) with no bwrap on PATH" % rc)


# ------------------------------------------------------------------ identity (G), version consistency
@case("G_identity_on_every_record", old_safe=True)
def _(c):
    rc, s, rec, log = c.verdict("P01", c.world())
    i = (rec or {}).get("identity") or {}
    need = ("pi_version", "pi_bin", "pi_package_dir", "pi_package_version", "pi_package_digest_sha256", "harness_git_head", "harness_code_sha256", "argv", "pi_env", "helper_overridden")
    expect(all(k in i for k in need), "record identity lacks %s" % [k for k in need if k not in i])
    expect(i.get("pi_package_digest_sha256") and i.get("helper_overridden") is True and (s or {}).get("identity") == i, "identity incomplete or summary differs")


@case("G_P01_binary_vs_package_mismatch", old_safe=True)
def _(c):
    rc, s, rec, log = c.verdict("P01", c.world(), version="1.7.0")
    expect(rec and rec["verdict"] == "FAIL" and "binary reports" in rec["reason"], "P01 did not FAIL on a binary/package version mismatch: %s" % (rec and rec["reason"]))


# ------------------------------------------------------------------ class P: startup model (C)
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
    expect(rec and rec["verdict"] == "FAIL" and "fable" in rec["reason"], "got %s" % (rec and rec["reason"]))


@case("NP3_model_needles_go_blind_when_scope_ignored")
def _(c):
    rc, s, rec, log = c.verdict("P07", c.world(real={"model": REAL_MODEL}, **{"break": "scope"}))
    expect(rec and rec["verdict"] == "BLIND" and "startup-model path" in rec["reason"], "got %s" % (rec and rec["reason"]))


# ------------------------------------------------------------------ class P: skills (P04)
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


# ------------------------------------------------------------------ class P: extension load (P11)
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


# ------------------------------------------------------------------ class P: MCP adapter (P12, D, F)
@case("NL_P12_load_error_builtin_only_flag")
def _(c):
    _, _, a, _ = c.verdict("P12", c.world(real={"extension_errors": [{"path": "/x/node_modules/pi-mcp-adapter/dist/index.js", "error": "boom"}]}))
    _, _, b, _ = c.verdict("P12", c.world(real={}))
    _, _, f, _ = c.verdict("P12", c.world(real={}, mcp_flag=None))
    _, _, n, _ = c.verdict("P12", c.world(real={}, builtins=[]))
    expect(a and a["verdict"] == "FAIL" and "failed to load" in a["reason"], "adapter load error: %s" % (a and a["reason"]))
    expect(b and b["verdict"] == "BLIND" and "loaded no pi-mcp-adapter" in b["reason"], "builtin only: %s" % (b and b["reason"]))
    expect(f and f["verdict"] == "BLIND" and "MCP-enable flag" in f["reason"], "flag unreadable: %s" % (f and f["reason"]))
    expect(n and n["verdict"] == "BLIND", "no builtin mcp: %s" % (n and n["reason"]))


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


# ------------------------------------------------------------------ process-doc (E, J), census (P), evidence (H)
@case("E_provider_map_malformed_is_blind_not_exception", old_safe=True)
def _(c):
    spec = importlib.util.spec_from_file_location("pm_under_test", c.h)
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
    expect(hasattr(mod, "load_provider_map"), "the harness has no provider-map loader that reports malformed maps")
    fake = c.base / "maprepo"; (fake / "tests/agents/pi").mkdir(parents=True)
    mod.REPO, mod.tracked_clean = fake, (lambda rel: True)
    for body, want in (({"map": []}, "malformed"), ([], "malformed"), ("not json", "malformed"), ({"map": {"anthropic": "anth"}}, None)):
        (fake / mod.PROVIDER_MAP).write_text(body if isinstance(body, str) else json.dumps(body))
        m, err = mod.load_provider_map()
        expect((err or "").startswith(want) if want else (err is None and m == {"anthropic": "anth"}), "map %r -> %r %r" % (body, m, err))


@case("J_dead_code_removed", old_safe=True)
def _(c):
    src = pathlib.Path(c.h).read_text()
    expect("def t_p05d" in src, "control needle: harness source not readable")
    expect("def count_skill_warnings" not in src and "EXPECTED_CASES =" not in src, "dead code still present")


@case("P_census_zero_undocumented_members", old_safe=True)
def _(c):
    r = subprocess.run([sys.executable, "-I", str(HERE / "pi_decision_census.py"), str(pathlib.Path(c.h).parent)], capture_output=True, text=True)
    expect(r.returncode == 0, "census rc %s: %s" % (r.returncode, r.stdout[-600:]))


@case("H_no_auth_hash_evidence_in_tree")
def _(c):
    needle = "pi_config_" + "sha256"  # assembled so this file is not itself a carrier of the needle (§11.4.201(7)(a))
    ls = subprocess.run(["git", "-C", str(REPO), "ls-files", "--", "docs/qa/pi_live"], capture_output=True, text=True)
    gg = subprocess.run(["git", "-C", str(REPO), "grep", "--cached", "-l", needle], capture_output=True, text=True)
    ctl = subprocess.run(["git", "-C", str(REPO), "grep", "-l", needle, "78c15b1f", "--", "docs/qa/pi_live"], capture_output=True, text=True)
    expect(ctl.returncode == 0 and ctl.stdout.strip(), "control needle: the old tip's auth-hash evidence not visible (instrument blind)")
    expect(not [l for l in ls.stdout.splitlines() if "20261207T205059Z" in l], "the auth-hash evidence directory is still tracked")
    expect(gg.returncode == 1 and not gg.stdout.strip(), "the needle is still in the index: %s" % gg.stdout.strip())


def rm_base(base):
    base = os.path.realpath(base); tmp = os.path.realpath(tempfile.gettempdir())
    if os.path.dirname(base) != tmp or not os.path.basename(base).startswith("pi_logic_"):
        raise RuntimeError("refusing to remove %r" % base)
    shutil.rmtree(base)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--harness", default=str(HERE / "pi_live_matrix.py"))
    ap.add_argument("--old", action="store_true")
    ap.add_argument("--only", action="append")
    a = ap.parse_args()
    if not shutil.which("bwrap") or not shutil.which("node"):
        print("setup: bwrap and node are required"); return 2
    sel = [x for x in CASES if (not a.old or x[2]) and (not a.only or x[0] in a.only)]
    fails = 0
    for name, fn, _ in sel:
        base = pathlib.Path(tempfile.mkdtemp(prefix="pi_logic_"))
        try:
            fn(Ctx(pathlib.Path(a.harness).resolve(), base)); print("PASS  %s" % name)
        except Exception as e:
            fails += 1; print("FAIL  %s  %s: %s" % (name, type(e).__name__, str(e)[:300]))
        finally:
            rm_base(base)
    print("total=%d passed=%d failed=%d harness=%s" % (len(sel), len(sel) - fails, fails, a.harness))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
