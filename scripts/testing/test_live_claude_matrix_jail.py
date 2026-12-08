#!/usr/bin/env python3
"""test_live_claude_matrix_jail.py - the matrix harness launches every child through the D20 jail + kernel verifier.

Purpose: pins tasks T7..T11 of the structural re-fix (docs/qa/claude_live/THREAT_BOUNDARY.md):
  J1  (T7, m5-4) a jail builder that returns no jail is BLIND, never a TypeError and never an unjailed launch;
  J2  (T7, T10) a child runs inside the jail: cwd = project, the real HOME is invisible, HOME and CLAUDE_CONFIG_DIR
      point into the harness scratch, an ambient ANTHROPIC_* / native CLAUDE_CONFIG_DIR value never reaches the child,
      and the verifier read back at least one exec;
  J3  (T8) preflight fails closed: bwrap missing, strace missing, jail self-check failing, verifier self-test failing
      -> main() exits 2, index.json says aborted=preflight_blind, no test record, no trace dir;
  J4  (T9) a verifier breach halts the run: main() exits 3, index.json aborted=d20_breach, no later test launches;
      control: a lexical refusal (D20Refused) is a per-test FAIL and the run goes on (OD-5, current behaviour);
  J5  (T11) C1 is NOT_RUN unless CC_ALLOW_REAL_CLAUDE_VERSION is exactly "1"; nothing is launched otherwise;
  J6  (T11) with the opt-in, C1 runs a STAND-IN bound alone at the jail's real-claude path with a fixed argv -> PASS;
  J7  (RV5-4 / RP4) a byte-identical copy of a versioned sibling of the real binary, executed under another name in
      an allowed dir, is a B2 breach (the harness collects the sha of every file in the versions dir);
  J8  (R-2) the project is bound read-only for every child except C8's suites (project_rw=True).
  The "real claude" in every case is a stand-in shell script in a temp dir: this test never runs claude or claude1..5.
Usage: python3 -I scripts/testing/test_live_claude_matrix_jail.py
       LCM_HARNESS=<path> ...   test another copy of live_claude_matrix.py (mutation runs);
       LCM_CASES=J1,J4 ...      run only these cases (mutation runs).
Outputs: PASS/FAIL lines and "RESULT: pass=N fail=M"; a FAIL line names its case id. Exit 0 only when fail=0,
  2 when bwrap or strace is missing on the host (BLIND, nothing to test).
Side-effects: temp dirs under $TMPDIR (removed). Sets/unsets ANTHROPIC_API_KEY to a non-secret canary in-process.
Dependencies: python3, bwrap, strace.
Cross-references: scripts/testing/live_claude_matrix.py, d20_jail.py, d20_verifier.py, test_live_claude_matrix.py.
"""
import importlib.util, json, os, pathlib, shutil, stat, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
REAL_ROOT = HERE.parents[1]
HARNESS = pathlib.Path(os.environ.get("LCM_HARNESS") or HERE / "live_claude_matrix.py")
CASES = {c for c in os.environ.get("LCM_CASES", "").split(",") if c}
PASSED, FAILED = 0, []


def want(case):
    return not CASES or case in CASES


def check(case, name, cond):
    global PASSED
    print(("PASS" if cond else "FAIL"), f"[{case}]", name, flush=True)
    if cond:
        PASSED += 1
    else:
        FAILED.append(case)


def load(root, home):
    os.environ["CC_PROJECT_ROOT"] = str(root)
    os.environ["CC_N_ITER"] = "1"
    os.environ["HOME"] = str(home)
    sp = importlib.util.spec_from_file_location("lcm_j", HARNESS)
    m = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(m)
    m.install_shims()
    return m


def done(m):
    if m.SCRATCH.name.startswith("ccm."):
        shutil.rmtree(m.SCRATCH, ignore_errors=True)


def put(p, text, x=False):
    p = pathlib.Path(p)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text)
    if x:
        p.chmod(p.stat().st_mode | stat.S_IXUSR)
    return p


def exc_name(fn):
    try:
        fn()
    except BaseException as e:  # noqa: BLE001 - the class name is the assertion
        return type(e).__name__, str(e)
    return None, ""


def trace_dirs(m):
    return sorted(p.name for p in m.TRACE_DIR.iterdir()) if m.TRACE_DIR.exists() else []


if not (shutil.which("bwrap") and shutil.which("strace")):
    print("BLIND: bwrap or strace missing on this host; nothing tested")
    sys.exit(2)

REAL_HOME = os.environ.get("HOME", "")
with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as td:
    td = pathlib.Path(td)
    proj = td / "proj"
    proj.mkdir()
    home = td / "h"
    home.mkdir()
    marker = home / "HOME_MARKER"
    marker.write_text("x")

    if want("J1"):
        m = load(proj, home)
        orig = m.J.build_jail_argv
        m.J.build_jail_argv = lambda *a, **k: []
        name, msg = exc_name(lambda: m.sh(["/usr/bin/true"]))
        check("J1", f"a builder returning [] is BLIND (got {name}: {msg[:80]})", name == "D20Blind")
        check("J1", "nothing launched: no trace dir, no executed command", not trace_dirs(m) and not any(c["rc"] is not None for c in m.CMD_LOG))
        m.J.build_jail_argv = orig
        done(m)

    if want("J2"):
        os.environ["ANTHROPIC_API_KEY"] = "canary-not-a-secret"
        os.environ["CLAUDE_CONFIG_DIR"] = "/nonexistent/synthetic/.claude-claude5"
        m = load(proj, home)
        script = f'pwd; test -e "{marker}" && echo HOME_VISIBLE; echo "H=$HOME"; echo "C=$CLAUDE_CONFIG_DIR"; env | grep -c ANTHROPIC || true'
        got = []
        name, msg = exc_name(lambda: got.append(m.sh(["/bin/sh", "-c", script])))
        rc, out, _ = got[0] if got else (None, "", "")
        lines = out.splitlines()
        check("J2", f"the child ran (no exception: {name} {msg[:80]})", name is None and rc == 0)
        check("J2", "child cwd = project root", bool(lines) and lines[0] == str(proj.resolve()))
        check("J2", "the real HOME is invisible inside the jail", "HOME_VISIBLE" not in lines)
        check("J2", "HOME points into the harness scratch", any(x.startswith(f"H={m.SCRATCH.resolve()}/") for x in lines))
        check("J2", "CLAUDE_CONFIG_DIR = scratch cfg (ambient native value not inherited)", f"C={m.CFG_SCRATCH.resolve()}" in lines or f"C={m.CFG_SCRATCH}" in lines)
        check("J2", "no ANTHROPIC_* variable reaches the child", bool(lines) and lines[-1] == "0")
        ent = m.CMD_LOG[-1] if m.CMD_LOG else {}
        check("J2", "the verifier read back at least one exec and recorded its version", bool(ent.get("execs")) and ent.get("verifier_version") == m.V.VERIFIER_VERSION)
        check("J2", "the record carries the jail argv sha256", len(str(ent.get("jail_argv_sha256", ""))) == 64)
        os.environ.pop("ANTHROPIC_API_KEY", None)
        os.environ.pop("CLAUDE_CONFIG_DIR", None)
        done(m)

    if want("J3"):
        for label, patch in (("bwrap missing", lambda m: setattr(m.J, "bwrap_path", lambda: None)),
                             ("strace missing", lambda m: setattr(m, "STRACE", None)),
                             ("jail self-check fails", lambda m: setattr(m.J, "jail_selfcheck", lambda *a, **k: m.J.JailCheck(ok=False, reasons=["forced"]))),
                             ("verifier self-test fails", lambda m: setattr(m.V, "selftest", lambda: (False, ["golden bad not flagged (forced)"])))):
            ev = td / ("ev3_" + label.replace(" ", "_"))
            os.environ["CC_EVID_DIR"] = str(ev)
            m = load(proj, home)
            patch(m)
            launched = []
            m.TESTS = [("C7", lambda: launched.append(1) or ("PASS", {}, "x"))]
            rc = m.main()
            idx = json.loads((ev / "index.json").read_text()) if (ev / "index.json").exists() else {}
            check("J3", f"{label}: main() exits 2", rc == 2)
            check("J3", f"{label}: index.json aborted=preflight_blind and names a reason", idx.get("aborted") == "preflight_blind" and bool(idx.get("reasons")))
            check("J3", f"{label}: no test launched, no record written", not launched and not (ev / "C7.json").exists())
            os.environ.pop("CC_EVID_DIR", None)
            done(m)

    if want("J4"):
        ev = td / "ev4"
        os.environ["CC_EVID_DIR"] = str(ev)
        m = load(proj, home)
        later = []
        # the alias name is built at run time, so the lexical pre-check cannot see it; the kernel verifier must (B3)
        m.TESTS = [("C5", lambda: m.sh(["/bin/sh", "-c", "c=claude; exec ${c}3"]) and ("PASS", {}, "x")),
                   ("C6", lambda: later.append("C6") or m.sh(["/usr/bin/true"]) and ("PASS", {}, "y")),
                   ("C7", lambda: later.append("C7") or ("PASS", {}, "z"))]
        n_before = len(trace_dirs(m))
        rc = m.main()
        idx = json.loads((ev / "index.json").read_text()) if (ev / "index.json").exists() else {}
        check("J4", f"a breach in C5 exits 3 (got {rc})", rc == 3)
        check("J4", "index.json aborted=d20_breach", idx.get("aborted") == "d20_breach")
        check("J4", "C6 and C7 never launched after the breach", not later and not (ev / "C6.json").exists())
        os.environ.pop("CC_EVID_DIR", None)
        done(m)
        # control: a lexical refusal is a per-test FAIL and the run goes on
        ev = td / "ev4c"
        os.environ["CC_EVID_DIR"] = str(ev)
        m = load(proj, home)
        later = []
        m.TESTS = [("C5", lambda: m.sh(["/usr/bin/true", "/h/.claude-claude3/x"]) and ("PASS", {}, "x")),
                   ("C7", lambda: later.append("C7") or ("PASS", {}, "z"))]
        rc = m.main()
        rec = json.loads((ev / "C5.json").read_text()) if (ev / "C5.json").exists() else {}
        check("J4", "control: a D20Refused in C5 is a per-test FAIL", rec.get("verdict") == "FAIL" and "refused" in rec.get("nondeterminism", ""))
        check("J4", "control: the run goes on (C7 launched), exit 1", later == ["C7"] and rc == 1)
        os.environ.pop("CC_EVID_DIR", None)
        done(m)

    standin = put(td / "rc/versions/9.9.9", '#!/bin/sh\ncase "$1" in --version) echo "9.9.9 (Claude Code)"; exit 0;;'
                  ' *) echo "error: unknown option" >&2; exit 1;; esac\n', x=True)
    sibling = put(td / "rc/versions/9.9.8", standin.read_text() + "# older\n", x=True)

    if want("J5"):
        for val in (None, "", "0", "01", "true", "yes", " 1"):
            if val is None:
                os.environ.pop("CC_ALLOW_REAL_CLAUDE_VERSION", None)
            else:
                os.environ["CC_ALLOW_REAL_CLAUDE_VERSION"] = val
            m = load(proj, home)
            m.REAL_CLAUDE = str(standin)
            v, d, _ = m.c1()
            check("J5", f"opt-in {val!r}: C1 NOT_RUN and nothing launched", v.startswith("NOT_RUN") and not m.CMD_LOG)
            done(m)
        os.environ.pop("CC_ALLOW_REAL_CLAUDE_VERSION", None)

    if want("J6"):
        os.environ["CC_ALLOW_REAL_CLAUDE_VERSION"] = "1"
        m = load(proj, home)
        m.REAL_CLAUDE, m.PARENT_PATH_NATIVE_BEFORE_CLAUDE = str(standin), []
        name, msg = exc_name(lambda: m.c1())
        v = m.c1()[0] if name is None else None
        check("J6", f"C1 with the stand-in bound alone and a fixed argv: PASS (got {v} {name} {msg[:100]})", v == "PASS")
        argvs = [c["argv"] for c in m.CMD_LOG if c["rc"] is not None]
        check("J6", "C1 exec'd exactly the jail real-claude path with the fixed argvs", bool(argvs) and all(a[0] == m.J.REAL_CLAUDE_IN_JAIL and len(a) == 2 for a in argvs))
        os.environ.pop("CC_ALLOW_REAL_CLAUDE_VERSION", None)
        done(m)

    if want("J7"):
        m = load(proj, home)
        m.REAL_CLAUDE = str(standin)
        cp = m.SCRATCH / "allowed" / "cc2"
        cp.parent.mkdir()
        shutil.copy2(sibling, cp)
        name, msg = exc_name(lambda: m.sh([str(cp), "-p", "hi"]))
        check("J7", f"a byte-identical copy of a versioned sibling run with -p is a B2 breach (got {name}: {msg[:100]})", name == "D20Breach" and "B2" in msg)
        done(m)

    if want("J8"):
        m = load(proj, home)
        got = []
        e1 = exc_name(lambda: got.append(m.sh(["/bin/sh", "-c", "echo x > ro_probe"])))[0]
        check("J8", "the project is bound read-only by default: a child cannot write into it", e1 is None and got and got[0][0] != 0 and not (proj / "ro_probe").exists())
        got = []
        e2 = exc_name(lambda: got.append(m.sh(["/bin/sh", "-c", "echo x > rw_probe"], project_rw=True)))[0]
        check("J8", "project_rw=True (C8 only, R-2) lets the suite write into the project", e2 is None and (proj / "rw_probe").exists())
        # the MCP handshake calls launch_prefix with its default: that default itself must be read-only (HM11)
        td = m._new_trace()
        pre, _tb = m.launch_prefix(td, str(proj), m.child_env())
        pj = str(m.PROJ)
        ro = any(pre[i] == "--ro-bind" and pre[i + 1] == pj for i in range(len(pre) - 2))
        rw = any(pre[i] == "--bind" and pre[i + 1] == pj for i in range(len(pre) - 2))
        check("J8", "launch_prefix default (the MCP path) binds the project read-only, never read-write", ro and not rw)
        done(m)

if REAL_HOME:
    os.environ["HOME"] = REAL_HOME
print(f"RESULT: pass={PASSED} fail={len(FAILED)}" + (f" failed_cases={','.join(sorted(set(FAILED)))}" if FAILED else ""))
sys.exit(0 if not FAILED else 1)
