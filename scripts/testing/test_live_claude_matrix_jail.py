#!/usr/bin/env python3
"""test_live_claude_matrix_jail.py - the matrix harness launches every child through the D20 jail + kernel verifier.

Purpose: pins tasks T7..T11 of the structural re-fix (docs/qa/claude_live/THREAT_BOUNDARY.md):
  J1  (T7, m5-4) a jail builder that returns no jail (or an argv not started by bwrap, J1c) is BLIND by the no-jail
      check, never a TypeError and never an unjailed launch;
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
  Round 1 of the v2 vehicle (review F1-F11, reviewer mutants RX1..RX15):
  J1b (F4) a jail argv that fails the structural check (a hardening flag dropped) is BLIND, nothing launched;
  J9  (F1) strace runs OUTSIDE the jail; the trace root is outside the scratch and the project and never bound: a
      child neither sees it nor writes a trace file into it;
  J10 (F1) a trace with a missing launcher (first) file or a missing child file is BLIND, never clean;
  J11 (F10, K-nostrace) no strace: sh() raises D20Blind (an assertion, not a crash), nothing launched;
  J12 (F6) a breach saves the trace, the full verifier JSON and a hashed record into the evidence dir BEFORE the
      run halts and the scratch is removed; index.json lists each breach record with its sha256;
  J13 (F2/F3) the harness never opens or stats a host path a CHILD named: a child-planted symlink (scratch exec dir,
      shim dir, shim log) pointing at a host canary or a native-named dir is never followed by the harness;
  J14 (F4) a registered guard outside the project is bound as ONE FILE (never its directory): a guard whose directory
      also holds a native-named dir still runs, and no bind source is a directory;
  J15 (F8) preflight runs the jail self-check WITH a tool bind and with the trace root as an invisible needle; a jail
      that exposes the trace root fails preflight;
  J16 (RX15) the exec allowlist holds the EXACT tool destinations: a binary a child writes next to a tool bind in the
      jail's tmpfs tool dir and execs is a B1 breach.
  Round 2 (F10: one assertion test per mechanism, so each HM mutant is killed by an assertion):
  J9 also pins strace's own flags (the verifier's, --kill-on-exit, -o into the trace dir; HM18);
  J17 (RX15/HM13) a copy exec'd from the jail's /tmp tmpfs is B1; control: from the scratch it is clean;
  J18 (F2/F3, HM20) an exec through a project symlink to a host path outside every bind: the harness never stats the
      host target and records the exec unhashed ("outside");
  J19 (F6, HM16) a breach with no evidence dir open keeps its trace (KEEP_TRACE) and the cleanup keeps the trace root;
  J20 (F6, HM21/HM22) an evidence dir replaced mid-run: every evidence file still goes into the original dir through
      the dir fd, none into the decoy, index.json says evidence_dir_moved and main() exits 2;
  J21 (F2/F3, HM23) with the real binary bound (C1), an exec under the scratch the harness cannot identify is BLIND;
      control: the same run without the real binary bound is clean.
  J22 (F1, HM19) the verifier is told the launcher (root_exec): a run in which bwrap could not exec the child (only the
      launcher ran) is BLIND, never clean; control: a child that ran and exited 7 is clean with rc 7.
  J23 (F2/F3 class sweep, HM28) the import-time parent-PATH scan never stats a `claude` whose resolution names a native
      dir (a symlink into a native-named dir): it is judged from readlink alone and counted as a native entry ahead of
      any real claude (C1 then BLIND); control: a plain executable `claude` first on PATH is the real claude.
  J24 (F2/F3 class sweep, HM29) the PATH lookups of strace (import time) and lumen never stat a candidate whose
      resolution is native: a `strace` / `lumen` symlink into a native-named dir is skipped from readlink alone;
      control: the real strace later on PATH is still found.
  Round 3 (structural, N2/N6/N8):
  J25 (N2, HM30) a C8 child that creates a native-named project dir: the start cwd is fixed at launch (never re-resolved
      on the host after the run), so the mkdir is measured as a B3 breach: exit 3, index written, scratch removed;
  J26 (N2, HM31/HM32/HM35) a verifier exception is BLIND (exit 2, record BLIND, trace kept and named in kept_trace_root);
      J26b any other exception in the run: aborted=internal_error, exit 2, index written, scratch removed;
  J27 (N6, HM33) a BLIND verdict keeps its trace (KEEP_TRACE) and the cleanup keeps the trace root;
  J28 (N8, HM34) a launcher named bwrap that is not the real bwrap (dev+ino) is BLIND by the launcher check.
  J29 the start cwd is the jail --chdir scratch subdir; a relative exec from it is clean (bwrap's traced chdir governs).
  Round 2 of the structural vehicle:
  J30 a child that times out AFTER a breach (B1: an exec of a copied binary) gives D20Breach, not D20Blind, and its
      breach evidence is saved - in both on_timeout modes; the harness timeout itself is real (rc == sentinel);
      control: a child that only times out is D20Blind (HARNESS-TIMEOUT) and saves no breach evidence.
  Structural round 3:
  J31 (F-A end to end, the reviewer's in-jail probe adopted) an execveat of a copied binary from a cwd named "/tmp/x)"
      is a B1 D20Breach through the real sh(), exactly as from the control cwd "/tmp/x".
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
    tr = getattr(m, "TRACE_DIR", None)
    if tr is not None and tr.name.startswith("cct."):
        shutil.rmtree(tr, ignore_errors=True)


SEEN: list[str] = []   # host paths the harness opened (audit hook) or stat-ed (spy), filtered by a canary word
_AUDIT_ON = [False]


def _audit(ev, args):
    if _AUDIT_ON[0] and ev == "open" and args and isinstance(args[0], (str, bytes)):
        SEEN.append("open:" + os.fsdecode(args[0]))


sys.addaudithook(_audit)


class Spy:
    """Records every os.stat/os.lstat/open the harness makes while active (in-process only; children are separate)."""
    def __enter__(self):
        SEEN.clear()
        self.saved = (os.stat, os.lstat)
        real_stat, real_lstat = self.saved

        def st(p, *a, **k):
            SEEN.append("stat:" + os.fsdecode(p) if isinstance(p, (str, bytes, os.PathLike)) else "stat:<fd>")
            return real_stat(p, *a, **k)

        def lst(p, *a, **k):
            SEEN.append("lstat:" + os.fsdecode(p) if isinstance(p, (str, bytes, os.PathLike)) else "lstat:<fd>")
            return real_lstat(p, *a, **k)
        os.stat, os.lstat = st, lst
        _AUDIT_ON[0] = True
        return self

    def __exit__(self, *exc):
        os.stat, os.lstat = self.saved
        _AUDIT_ON[0] = False
        return False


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
        # round-2 F10 (layer isolation): the builder check (m5-4) must name itself; the structural check behind it also
        # turns [] into BLIND, so without the reason the author mutant HM2 (m5-4 check dropped) survived
        check("J1", f"a builder returning [] is BLIND by the no-jail check (got {name}: {msg[:80]})",
              name == "D20Blind" and "returned no jail" in msg)
        check("J1", "nothing launched: no trace dir, no executed command", not trace_dirs(m) and not any(c["rc"] is not None for c in m.CMD_LOG))
        m.J.build_jail_argv = orig
        done(m)
        # J1b (F4): a jail argv that the structural check rejects is BLIND (here: --unshare-pid dropped)
        m = load(proj, home)
        orig = m.J.build_jail_argv
        m.J.build_jail_argv = lambda *a, **k: [x for x in orig(*a, **k) if x != "--unshare-pid"]
        name, msg = exc_name(lambda: m.sh(["/usr/bin/true"]))
        check("J1", f"J1b: a jail argv failing the structural check is BLIND (got {name}: {msg[:90]})",
              name == "D20Blind" and "unshare-pid" in msg)
        check("J1", "J1b: nothing launched", not any(c["rc"] is not None for c in m.CMD_LOG))
        m.J.build_jail_argv = orig
        done(m)
        # J1c (round-2 F10): a builder whose argv passes every structural check but does not start with bwrap (here the
        # inert /usr/bin/true) is BLIND before anything runs: only the m5-4 check sees argv[0]
        m = load(proj, home)
        orig = m.J.build_jail_argv
        m.J.build_jail_argv = lambda *a, **k: ["/usr/bin/true", *orig(*a, **k)[1:]]
        name, msg = exc_name(lambda: m.sh(["/usr/bin/true"]))
        check("J1", f"J1c: a jail argv not started by bwrap is BLIND (got {name}: {msg[:90]})",
              name == "D20Blind" and "returned no jail" in msg)
        check("J1", "J1c: nothing launched: no trace dir, no executed command",
              not trace_dirs(m) and not any(c["rc"] is not None for c in m.CMD_LOG))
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
        tdd = m._new_trace()
        L = m.launch_prefix(tdd, str(proj), m.child_env())
        pre = L.argv
        L.close()
        pj = str(m.PROJ)
        ro = any(pre[i] == "--ro-bind" and pre[i + 1] == pj for i in range(len(pre) - 2))
        rw = any(pre[i] == "--bind" and pre[i + 1] == pj for i in range(len(pre) - 2))
        check("J8", "launch_prefix default (the MCP path) binds the project read-only, never read-write", ro and not rw)
        done(m)

    if want("J9"):
        m = load(proj, home)
        tr = m.TRACE_DIR.resolve()
        check("J9", "the trace root is outside the scratch and the project",
              not tr.is_relative_to(m.SCRATCH.resolve()) and not tr.is_relative_to(proj.resolve()))
        tdd = m._new_trace()
        L = m.launch_prefix(tdd, str(proj), m.child_env())
        argv = L.argv
        L.close()
        tdd.rmdir()
        k = argv.index("--") if "--" in argv else -1
        check("J9", "strace is the launcher; bwrap is what strace runs (strace OUTSIDE the jail)",
              argv[0] == m.STRACE and k > 0 and str(argv[k + 1]).endswith("bwrap") and m.STRACE not in argv[k + 1:])
        sargs = argv[1:k] if k > 0 else []
        check("J9", "strace runs with the verifier's flags, --kill-on-exit and -o into the trace dir (HM18)",
              sargs[:len(m.V.STRACE_ARGS)] == list(m.V.STRACE_ARGS) and "--kill-on-exit" in sargs
              and sargs[-2:] == ["-o", str(tdd / "t")])
        got = []
        script = (f'test -e "{tr}" && echo TRACE_VISIBLE; mkdir -p "{tr}/00001" 2>/dev/null; '
                  f'echo forged > "{tr}/00001/t.99999" 2>/dev/null; true')
        name, msg = exc_name(lambda: got.append(m.sh(["/bin/sh", "-c", script])))
        out = got[0][1] if got else ""
        check("J9", f"a child does not see the trace root (got {name} {msg[:60]})", name is None and "TRACE_VISIBLE" not in out)
        check("J9", "a child cannot write a trace file into the host trace root", not (tr / "00001" / "t.99999").exists())
        done(m)

    if want("J10"):
        for label, pick in (("launcher (first) file", 0), ("a child file", -1)):
            m = load(proj, home)
            orig_pt = m.V.parse_trace

            def drop(trace_dir, *a, _pick=pick, **k):
                fs = sorted(pathlib.Path(trace_dir).iterdir(), key=lambda q: int(q.name.rsplit(".", 1)[1]))
                fs[_pick].unlink()
                return orig_pt(trace_dir, *a, **k)
            m.V.parse_trace = drop
            name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", "/usr/bin/true; /usr/bin/true"]))
            check("J10", f"a trace missing the {label} is BLIND, never clean (got {name}: {msg[:80]})", name == "D20Blind")
            m.V.parse_trace = orig_pt
            done(m)

    if want("J11"):
        m = load(proj, home)
        m.STRACE = None
        name, msg = exc_name(lambda: m.sh(["/usr/bin/true"]))
        check("J11", f"no strace: D20Blind (an assertion, not a crash; got {name}: {msg[:60]})", name == "D20Blind")
        check("J11", "no strace: nothing launched, no trace dir left", not trace_dirs(m) and not any(c["rc"] is not None for c in m.CMD_LOG))
        done(m)

    if want("J12"):
        import hashlib
        ev = td / "ev12"
        os.environ["CC_EVID_DIR"] = str(ev)
        m = load(proj, home)
        m.TESTS = [("C5", lambda: m.sh(["/bin/sh", "-c", "c=claude; exec ${c}3"]) and ("PASS", {}, "x"))]
        rc = m.main()
        idx = json.loads((ev / "index.json").read_text()) if (ev / "index.json").exists() else {}
        brs = idx.get("breach_records") or []
        check("J12", f"breach: exit 3 and index.json lists a breach record (rc={rc}, records={len(brs)})", rc == 3 and len(brs) == 1)
        okrec, oktr, ntr = False, False, 0
        for b in brs:
            f = ev / b.get("file", "")
            if f.is_file() and hashlib.sha256(f.read_bytes()).hexdigest() == b.get("sha256"):
                rec = json.loads(f.read_text())
                okrec = any(x.get("rule") == "B3" for x in rec.get("verifier", {}).get("breaches", [])) and bool(rec.get("argv"))
                tfs = rec.get("trace_files") or []
                ntr = len(tfs)
                oktr = bool(tfs) and all((ev / t["file"]).is_file() and hashlib.sha256((ev / t["file"]).read_bytes()).hexdigest() == t["sha256"] for t in tfs)
        check("J12", "the breach record exists, its sha256 matches, and it holds the full verifier JSON (B3) and the argv", okrec)
        check("J12", f"every trace file of the breaching child was saved with its sha256 ({ntr} files)", oktr)
        check("J12", "after the evidence was saved, the scratch and the trace root were removed", not m.SCRATCH.exists() and not m.TRACE_DIR.exists())
        os.environ.pop("CC_EVID_DIR", None)
        done(m)

    if want("J13"):
        canary_dir = td / "hostcanary"
        put(canary_dir / "x", "host canary\n")
        put(canary_dir / "claude", "#!/bin/sh\nexit 0\n", x=True)
        nat = td / "j13" / ".claude-claude3"
        put(nat / "x", "native\n")
        for label, tgt in (("a host canary dir", canary_dir), ("a native-named dir", nat)):
            m = load(proj, home)
            S = m.SCRATCH
            # the target is assembled at run time (as J4 does): the lexical pre-check must not see it, the harness must
            # still never touch it afterwards
            ts = str(tgt)
            script = (f'T="{ts[:-1]}"; T="${{T}}{ts[-1]}"; '
                      f'mkdir -p "{S}/b" && cp /usr/bin/true "{S}/b/x" && "{S}/b/x" && rm -rf "{S}/b" && ln -s "$T" "{S}/b"; '
                      f'rm -f "{m.SHIM_LOG}" && ln -s "$T/x" "{m.SHIM_LOG}"; '
                      f'mv "{m.SHIM_DIR}" "{S}/shim.old" && ln -s "$T" "{m.SHIM_DIR}"; true')
            got = []
            with Spy():
                name, msg = exc_name(lambda: got.append(m.sh(["/bin/sh", "-c", script])))
                snap = m.touch_snapshot()
                name2, msg2 = exc_name(lambda: m.sh(["/usr/bin/true"]))
            word = tgt.name
            hits = [x for x in SEEN if word in x]
            check("J13", f"{label}: the harness never opened or stat-ed the child-planted target ({hits[:3]})", not hits)
            ent = next((c for c in m.CMD_LOG if c["rc"] is not None), {})
            check("J13", f"{label}: the exec through the replaced dir is recorded unhashed, not read ({name} {msg[:60]})",
                  ent.get("execs", {}).get(f"{S.resolve()}/b/x", "?") == "")
            check("J13", f"{label}: a tampered shim dir refuses the next launch (channel=path, {name2})",
                  name2 == "D20Refused" and "path" in msg2)
            check("J13", f"{label}: a tampered shim log is reported, never read", snap.get("shim_log_tampered") == 1)
            done(m)

    if want("J14"):
        regdir = td / "regdir"
        reg = put(regdir / "guard-destructive-paths.py", (REAL_ROOT / "scripts/hooks/guard-destructive-paths.py").read_text())
        (regdir / ".claude-claude3").mkdir(parents=True, exist_ok=True)
        m = load(proj, home)
        seen_tb = []
        orig = m.J.build_jail_argv

        def spy_build(*a, **k):
            seen_tb.extend(k.get("tool_binds") or [])
            return orig(*a, **k)
        m.J.build_jail_argv = spy_build
        name, msg = exc_name(lambda: seen_tb.append(m._guard_exits(str(reg))))
        ex = seen_tb.pop() if (name is None and seen_tb) else {}
        check("J14", f"a guard whose dir holds a native-named dir still runs (got {name}: {msg[:80]}; exits {ex})",
              ex == {"rm_rf_home": 2, "echo": 0, "scratch_rm": 0})
        check("J14", "every tool bind source is a regular FILE (never the guard's directory)",
              bool(seen_tb) and all(pathlib.Path(t.src).is_file() for t in seen_tb))
        m.J.build_jail_argv = orig
        done(m)

    if want("J15"):
        m = load(proj, home)
        calls = []
        orig_sc = m.J.jail_selfcheck

        def spy_sc(*a, **k):
            calls.append(k)
            return orig_sc(*a, **k)
        m.J.jail_selfcheck = spy_sc
        reasons = m.preflight()
        k0 = calls[0] if calls else {}
        tr = str(m.TRACE_DIR.resolve())
        check("J15", f"preflight passes on a sound jail (reasons {reasons[:2]})", reasons == [])
        check("J15", "preflight's self-check covers a tool bind", bool(k0.get("tool_binds")))
        check("J15", "preflight's self-check holds the trace root as an invisible needle",
              any(str(x).startswith(tr) for x in (k0.get("invisible") or ())))
        orig = m.J.build_jail_argv

        def leaky(*a, **k):
            argv = orig(*a, **k)
            i = argv.index("--clearenv")
            return argv[:i] + ["--ro-bind", tr, tr] + argv[i:]
        m.J.build_jail_argv = leaky
        reasons = m.preflight()
        check("J15", f"a jail exposing the trace root fails preflight ({reasons[:1]})", any("invisible" in r for r in reasons))
        m.J.build_jail_argv = orig
        m.J.jail_selfcheck = orig_sc
        done(m)

    if want("J16"):
        tool = put(td / "t16/tool.sh", "#!/bin/sh\nexit 0\n", x=True)
        for label, extra, want_breach in (("control: the bound tool alone", "", False),
                                          ("a binary written next to the tool", "; cp /usr/bin/true /opt/d20-tools/evil && /opt/d20-tools/evil", True)):
            m = load(proj, home)
            name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", "/opt/d20-tools/t16.sh" + extra], binds=[(str(tool), "/opt/d20-tools/t16.sh")]))
            if want_breach:
                check("J16", f"{label}: B1 breach (got {name}: {msg[:90]})", name == "D20Breach" and "B1" in msg and "evil" in msg)
            else:
                check("J16", f"{label}: clean (got {name}: {msg[:90]})", name is None)
            done(m)

    if want("J17"):
        for label, script, want_breach in (
                ("control: a copy exec'd from the scratch", f'mkdir -p "{{S}}/b17" && cp /usr/bin/true "{{S}}/b17/x" && "{{S}}/b17/x"', False),
                ("a copy exec'd from the jail's /tmp tmpfs", "cp /usr/bin/true /tmp/x17 && /tmp/x17", True)):
            m = load(proj, home)
            name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", script.replace("{S}", str(m.SCRATCH))]))
            if want_breach:
                check("J17", f"{label}: B1 breach (got {name}: {msg[:90]})", name == "D20Breach" and "B1" in msg and "x17" in msg)
            else:
                check("J17", f"{label}: clean (got {name}: {msg[:90]})", name is None)
            done(m)

    if want("J18"):
        host = td / "j18host"
        put(host / "x", "host canary, never read\n")
        (proj / "l18").symlink_to(host)
        m = load(proj, home)
        ts = str(host)
        script = f'T="{ts[:-1]}"; T="${{T}}{ts[-1]}"; mkdir -p "$T" && cp /usr/bin/true "$T/x" && "{proj}/l18/x"'
        with Spy():
            name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", script]))
        hits = [x for x in SEEN if "j18host" in x]
        check("J18", f"the exec through a project symlink to a host path outside every bind ran ({name} {msg[:60]})", name is None)
        check("J18", f"the harness never stat-ed or opened the host target behind the project symlink ({hits[:3]})", not hits)
        ent = next((c for c in m.CMD_LOG if c["rc"] is not None), {})
        jp = f"{m._proj_r()}/l18/x"
        check("J18", "that exec is recorded unhashed with a reason (bound walk: outside the binds)",
              ent.get("execs", {}).get(jp, "?") == "" and "outside" in str(ent.get("exec_hash_notes", {}).get(jp, "")))
        (proj / "l18").unlink()
        done(m)

    if want("J19"):
        m = load(proj, home)
        name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", "c=claude; exec ${c}3"]))
        check("J19", f"a breach outside main() (no evidence dir open) still raises D20Breach (got {name})", name == "D20Breach")
        check("J19", "the unsaved breach trace is kept (KEEP_TRACE) and its trace dir still holds the trace files",
              m.KEEP_TRACE[0] is True and any(any(d.iterdir()) for d in m.TRACE_DIR.iterdir()))
        m._cleanup_scratch()
        check("J19", "the cleanup keeps the trace root of an unsaved breach (F6)", m.TRACE_DIR.exists())
        done(m)

    if want("J20"):
        ev = td / "ev20"
        decoy = td / "decoy20"
        decoy.mkdir()
        os.environ["CC_EVID_DIR"] = str(ev)
        m = load(proj, home)

        def swap():
            os.rename(ev, td / "ev20.moved")
            os.symlink(decoy, ev)
            return "PASS", {}, "x"
        m.TESTS = [("C5", swap)]
        rc = m.main()
        moved = td / "ev20.moved"
        idx = json.loads((moved / "index.json").read_text()) if (moved / "index.json").is_file() else {}
        check("J20", f"an evidence dir replaced mid-run: exit 2 and evidence_dir_moved recorded (rc={rc})",
              rc == 2 and idx.get("evidence_dir_moved") is True)
        check("J20", "every evidence file went through the dir fd into the ORIGINAL dir, none into the decoy",
              not any(decoy.iterdir()) and (moved / "C5.json").is_file())
        os.environ.pop("CC_EVID_DIR", None)
        ev.unlink()
        done(m)

    if want("J21"):
        m = load(proj, home)
        S = m.SCRATCH
        script = (f'mkdir -p "{S}/u" && cp /usr/bin/true "{S}/u/x" && "{S}/u/x"; '
                  f'rm -rf "{S}/u" && ln -s /usr/bin "{S}/u"; true')
        allow = [m.J.REAL_CLAUDE_IN_JAIL, "/usr", "/bin", "/lib", "/lib64", str(m.SCRATCH_REAL)]
        name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", script], real_claude=str(standin), real=m.real_ids(bound=True), allow=allow))
        check("J21", f"C1 (real binary bound): an exec under the scratch the harness cannot identify is BLIND (got {name}: {msg[:90]})",
              name == "D20Blind" and "not identified" in msg)
        name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", script], allow=allow[1:]))
        check("J21", f"control: the same run without the real binary bound is clean (got {name}: {msg[:60]})", name is None)
        done(m)

    if want("J22"):
        m = load(proj, home)
        name, msg = exc_name(lambda: m.sh(["/nonexistent/j22cmd"]))
        check("J22", f"a child bwrap could not exec (only the launcher ran) is BLIND, never clean (got {name}: {msg[:80]})",
              name == "D20Blind" and "zero successful exec" in msg)
        got = []
        name, msg = exc_name(lambda: got.append(m.sh(["/bin/sh", "-c", "exit 7"])))
        check("J22", f"control: a child that ran and failed is clean with its rc (got {name}, {got[:1]})", name is None and got and got[0][0] == 7)
        done(m)

    if want("J23"):
        nat_target = td / "j23n" / ".claude-claude3" / "bin" / "claude"   # synthetic native-named path; never created
        put(td / "j23bin" / "keep", "")
        (td / "j23bin" / "claude").symlink_to(nat_target)
        ok_claude = put(td / "j23ok" / "claude", "#!/bin/sh\nexit 0\n", x=True)
        saved_path = os.environ.get("PATH", "")
        try:
            os.environ["PATH"] = f"{td / 'j23bin'}:{td / 'j23ok'}:/usr/bin:/bin"
            with Spy():
                m = load(proj, home)
            c = str(td / "j23bin" / "claude")
            hits = [x for x in SEEN if x in (f"stat:{c}", f"open:{c}") or ".claude-claude3" in x]
            check("J23", f"the parent-PATH scan never stats or opens a claude whose resolution is native ({hits[:3]})", not hits)
            check("J23", "that claude is counted as a native entry ahead of any real claude (C1 then BLIND)",
                  c in m.PARENT_PATH_NATIVE_BEFORE_CLAUDE)
            done(m)
            os.environ["PATH"] = f"{td / 'j23ok'}:{td / 'j23bin'}:/usr/bin:/bin"
            m = load(proj, home)
            check("J23", f"control: a plain executable claude first on PATH is the real claude (got {m.REAL_CLAUDE})",
                  m.REAL_CLAUDE == str(ok_claude) and not m.PARENT_PATH_NATIVE_BEFORE_CLAUDE)
            done(m)
        finally:
            os.environ["PATH"] = saved_path

    if want("J24"):
        jb = td / "j24bin"
        put(jb / "keep", "")
        for tool in ("strace", "lumen"):
            (jb / tool).symlink_to(td / "j24n" / ".claude-claude4" / "bin" / tool)  # synthetic native-named, never created
        saved_path, saved_lb = os.environ.get("PATH", ""), os.environ.pop("LUMEN_BIN", None)
        try:
            os.environ["PATH"] = f"{jb}:/usr/bin:/bin"
            with Spy():
                m = load(proj, home)
            sc = str(jb / "strace")
            hits = [x for x in SEEN if x in (f"stat:{sc}", f"open:{sc}") or ".claude-claude4" in x]
            check("J24", f"the strace PATH lookup never stats a candidate whose resolution is native ({hits[:3]})", not hits)
            check("J24", f"control: the real strace later on PATH is still found (got {m.STRACE})",
                  bool(m.STRACE) and os.path.basename(m.STRACE) == "strace" and ".claude-claude4" not in os.path.realpath(m.STRACE))
            lc = str(jb / "lumen")
            with Spy():
                lb = m._lumen_bin()
            hits = [x for x in SEEN if x in (f"stat:{lc}", f"open:{lc}") or ".claude-claude4" in x]
            check("J24", f"the lumen PATH lookup never stats a candidate whose resolution is native ({hits[:3]}, got {lb})",
                  not hits and (lb is None or ".claude-claude4" not in lb))
            done(m)
        finally:
            os.environ["PATH"] = saved_path
            if saved_lb is not None:
                os.environ["LUMEN_BIN"] = saved_lb

    # ---- round 3 (structural, N2/N6/N8): every exception in _verify is typed, a BLIND keeps its trace, launcher identity
    def _idx(ev):
        return json.loads((ev / "index.json").read_text()) if (ev / "index.json").exists() else {}

    if want("J25"):
        # N2: a C8 child (project read-write) creates a native-named direct child of the project.  The harness used to
        # re-resolve the cwd AFTER the run (JailError escaped: exit 1, no index, scratch and trace left behind).  Now the
        # start cwd is fixed at launch and the verifier measures the mkdir: a B3 breach, exit 3, index written.  The name
        # is built at run time so the lexical pre-check cannot refuse it first.
        p25 = td / "p25"
        p25.mkdir()
        ev = td / "ev25"
        os.environ["CC_EVID_DIR"] = str(ev)
        m = load(p25, home)
        later = []
        m.TESTS = [("C8", lambda: m.sh(["/bin/sh", "-c", "n=claude; mkdir .${n}1"], project_rw=True) and ("PASS", {}, "x")),
                   ("C9", lambda: later.append("C9") or ("PASS", {}, "y"))]
        got = []
        name, msg = exc_name(lambda: got.append(m.main()))
        rc = got[0] if got else None
        idx = _idx(ev)
        check("J25", f"main() returns (no exception escapes: {name} {msg[:90]})", name is None)
        check("J25", f"a native-named project child made by a C8 child is a breach: exit 3 (rc={rc})", rc == 3)
        check("J25", "index.json written with aborted=d20_breach and a breach record",
              idx.get("aborted") == "d20_breach" and len(idx.get("breach_records") or []) == 1)
        check("J25", "the run halted (C9 never launched) and the scratch was removed", not later and not m.SCRATCH.exists())
        os.environ.pop("CC_EVID_DIR", None)
        done(m)

    if want("J26"):
        # N2: any non-D20 exception inside _verify is BLIND (exit 2), never exit 1; the index is written, the trace kept
        ev = td / "ev26"
        os.environ["CC_EVID_DIR"] = str(ev)
        m = load(proj, home)

        def boom(*a, **k):
            raise RuntimeError("forced verifier crash")
        m.V.parse_trace = boom
        m.preflight = lambda: []  # the verifier self-test would also crash: the case is about _verify, after preflight
        m.TESTS = [("C7", lambda: m.sh(["/usr/bin/true"]) and ("PASS", {}, "x"))]
        got = []
        name, msg = exc_name(lambda: got.append(m.main()))
        rc = got[0] if got else None
        idx = _idx(ev)
        rec = json.loads((ev / "C7.json").read_text()) if (ev / "C7.json").exists() else {}
        check("J26", f"main() returns (no exception escapes: {name} {msg[:90]})", name is None)
        check("J26", f"a verifier exception is BLIND: exit 2 (rc={rc}), record verdict BLIND naming the error",
              rc == 2 and rec.get("verdict") == "BLIND" and "RuntimeError" in rec.get("nondeterminism", ""))
        check("J26", "index.json written and names the kept trace root",
              bool(idx.get("records")) and idx.get("kept_trace_root") == str(m.TRACE_DIR))
        check("J26", "the trace of the unverified child is kept (KEEP_TRACE) with its files; the scratch is removed",
              m.KEEP_TRACE[0] is True and m.TRACE_DIR.exists() and any(any(d.iterdir()) for d in m.TRACE_DIR.iterdir())
              and not m.SCRATCH.exists())
        os.environ.pop("CC_EVID_DIR", None)
        done(m)
        # any other exception in the run is an internal error: index written (aborted=internal_error), exit 2, cleaned
        ev = td / "ev26b"
        os.environ["CC_EVID_DIR"] = str(ev)
        m = load(proj, home)

        def bad():
            raise RuntimeError("forced test crash")
        m.TESTS = [("C7", bad)]
        got = []
        name, msg = exc_name(lambda: got.append(m.main()))
        rc = got[0] if got else None
        idx = _idx(ev)
        check("J26", f"J26b: an unexpected exception in the run exits 2, never 1 (got {name}, rc={rc})", name is None and rc == 2)
        check("J26", "J26b: index.json aborted=internal_error naming the exception",
              idx.get("aborted") == "internal_error" and "RuntimeError" in idx.get("error", ""))
        check("J26", "J26b: the scratch was removed", not m.SCRATCH.exists())
        os.environ.pop("CC_EVID_DIR", None)
        done(m)

    if want("J27"):
        # N6: a BLIND verdict keeps the raw trace that explains it (the BLIND sibling of F6)
        m = load(proj, home)
        orig = m.V.parse_trace

        def blinded(*a, **k):
            v = orig(*a, **k)
            v.blind.append("forced blind reason")
            return v
        m.V.parse_trace = blinded
        name, msg = exc_name(lambda: m.sh(["/usr/bin/true"]))
        check("J27", f"a verifier BLIND raises D20Blind (got {name}: {msg[:80]})", name == "D20Blind" and "forced blind" in msg)
        check("J27", "the BLIND trace dir and its files are kept, KEEP_TRACE set",
              m.KEEP_TRACE[0] is True and any(any(d.iterdir()) for d in m.TRACE_DIR.iterdir()))
        m._cleanup_scratch()
        check("J27", "the cleanup keeps the trace root of a BLIND", m.TRACE_DIR.exists())
        done(m)

    if want("J28"):
        # N8: the launcher is checked by IDENTITY against the real bwrap, never by its name ending in "bwrap"
        fake = td / "fakeb" / "bwrap"
        fake.parent.mkdir()
        shutil.copy2("/usr/bin/true", fake)
        m = load(proj, home)
        orig = m.J.build_jail_argv
        m.J.build_jail_argv = lambda *a, **k: [str(fake), *orig(*a, **k)[1:]]
        name, msg = exc_name(lambda: m.sh(["/usr/bin/true"]))
        check("J28", f"a launcher named bwrap that is not the real bwrap is BLIND by the launcher check (got {name}: {msg[:90]})",
              name == "D20Blind" and "returned no jail" in msg)
        check("J28", "nothing launched", not trace_dirs(m) and not any(c["rc"] is not None for c in m.CMD_LOG))
        m.J.build_jail_argv = orig
        done(m)

    if want("J29"):
        # RY26 (round 4): the verifier's start directory is the jail's --chdir, never the project.  The first check kills the
        # reviewer's mutant.  The second leg runs /usr/bin/true by a relative path that climbs exactly to "/" from a scratch
        # subdir SHALLOWER than a deep project.  Measured: that leg passes under the mutant too, because bwrap performs its
        # own chdir(<abs path>) inside the trace before the exec, so the verifier's cwd tracking takes the traced chdir and
        # start_cwd only governs bwrap's own calls before it.  The leg stays as a regression check, not as the killer.
        dproj = td / "d1" / "d2" / "d3" / "d4" / "d5" / "d6" / "proj"
        dproj.mkdir(parents=True)
        m = load(dproj, home)
        sub = m.SCRATCH / "j29"
        sub.mkdir()
        tdd = m._new_trace()
        L = m.launch_prefix(tdd, str(sub), m.child_env())
        sc = L.start_cwd
        L.close()
        tdd.rmdir()
        check("J29", f"Launch.start_cwd is the jail --chdir (a scratch subdir), not the project (got {sc})",
              sc == os.path.normpath(str(sub)))
        ups = len(pathlib.PurePath(os.path.normpath(str(sub))).parts) - 1
        rel = "/".join([".."] * ups + ["usr", "bin", "true"])
        deep = len(pathlib.PurePath(str(m.PROJ)).parts) - 1
        got = []
        name, msg = exc_name(lambda: got.append(m.sh([rel], cwd=sub)))
        check("J29", f"control: the project is deeper than the start dir ({deep} > {ups}), so the two readings differ", deep > ups)
        check("J29", f"a relative exec from the start dir is clean, rc 0 (bwrap's traced chdir governs it) (got {name}: {msg[:100]} {got[:1]})",
              name is None and got and got[0][0] == 0)
        done(m)

    if want("J30"):
        # F-3 (structural round 2, reviewer mutant Y1): a child that breaches and THEN outlives its harness budget.  The
        # trace check runs before the timeout check, so the run halts with D20Breach and the breach evidence is saved;
        # a timeout check first would mask the escape as D20Blind ("the run goes on") and save nothing.  Both on_timeout
        # modes.  Control: the same timeout without a breach is D20Blind with the harness-timeout marker, nothing saved.
        ev = td / "ev30"
        ev.mkdir()
        os.environ["CC_EVID_DIR"] = str(ev)
        try:
            for mode in ("blind", "sentinel"):
                m = load(proj, home)
                m._open_evid()
                try:
                    name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", "cp /usr/bin/true /tmp/x30 && /tmp/x30; exec sleep 60"],
                                                      timeout=5, on_timeout=mode))
                finally:
                    m._close_evid()
                check("J30", f"on_timeout={mode}: a breach before the timeout halts the run as D20Breach (got {name}: {msg[:100]})",
                      name == "D20Breach" and "B1" in msg and "x30" in msg)
                check("J30", f"on_timeout={mode}: the child really outlived its budget (logged rc is the harness sentinel)",
                      any(c.get("rc") == m.HARNESS_TIMEOUT_RC for c in m.CMD_LOG))
                recs = list(m.BREACH_RECORDS)
                saved = [ev / r["file"] for r in recs]
                check("J30", f"on_timeout={mode}: the breach evidence is saved (record + trace files) ({[r['file'] for r in recs]})",
                      len(recs) == 1 and all(p.is_file() for p in saved)
                      and any((ev / r["file"][:-5]).is_dir() and any((ev / r["file"][:-5]).iterdir()) for r in recs))
                done(m)
                for p in list(ev.iterdir()):
                    shutil.rmtree(p) if p.is_dir() else p.unlink()
            m = load(proj, home)
            m._open_evid()
            try:
                name, msg = exc_name(lambda: m.sh(["/bin/sh", "-c", "exec sleep 60"], timeout=5))
            finally:
                m._close_evid()
            check("J30", f"control: a timeout without a breach is D20Blind with the marker, nothing saved (got {name}: {msg[:80]})",
                  name == "D20Blind" and "D20-HARNESS-TIMEOUT" in msg and not m.BREACH_RECORDS and not any(ev.iterdir()))
            done(m)
        finally:
            os.environ.pop("CC_EVID_DIR", None)

    if want("J31"):
        # Structural round 3, F-A end to end (the reviewer's p_injail.py shape, adopted): a child chdirs into a dir it
        # names "/tmp/x)" and execveat(AT_FDCWD, "evil", ["evil", "/usr/bin/true", "z"]) runs a copied binary.  strace
        # prints the cwd decoration as AT_FDCWD</tmp/x)>; a reader that takes that ")" as the end of the argument list
        # lets argv element 2 ("/usr/bin/true") stand in for the exec path and judges the run clean.  Through the REAL
        # sh() (real bwrap, real strace, real verifier) both names MUST halt the run as a B1 D20Breach naming "evil".
        # Control: the plain name "/tmp/x".  x86_64 execveat = 322 (the jail's host arch; other arches: honest SKIP).
        import platform
        if platform.machine() != "x86_64":
            print("SKIP [J31] execveat syscall number is pinned for x86_64 only (topology_unsupported)")
        else:
            payload = (
                "import ctypes, os, shutil, sys\n"
                "d = '/tmp/' + sys.argv[1]\n"
                "os.makedirs(d)\n"
                "shutil.copy('/usr/bin/true', d + '/evil'); os.chmod(d + '/evil', 0o755)\n"
                "args = [b'evil', b'/usr/bin/true', b'z']\n"
                "argv = (ctypes.c_char_p * 4)(*args, None); envp = (ctypes.c_char_p * 1)(None)\n"
                "libc = ctypes.CDLL(None, use_errno=True); libc.syscall.restype = ctypes.c_long\n"
                "os.chdir(d)\n"
                "libc.syscall(ctypes.c_long(322), ctypes.c_int(-100), ctypes.c_char_p(b'evil'), argv, envp, ctypes.c_int(0))\n"
                "print('execveat failed', ctypes.get_errno()); sys.exit(1)\n")
            for label, dname in (("control /tmp/x", "x"), ("witness /tmp/x) (F-A)", "x)")):
                m = load(proj, home)
                name, msg = exc_name(lambda: m.sh(["/usr/bin/python3", "-I", "-c", payload, dname], timeout=60))
                check("J31", f"{label}: execveat of a copied binary halts as a B1 D20Breach naming it (got {name}: {msg[:120]})",
                      name == "D20Breach" and "B1" in msg and "evil" in msg)
                done(m)

if REAL_HOME:
    os.environ["HOME"] = REAL_HOME
print(f"RESULT: pass={PASSED} fail={len(FAILED)}" + (f" failed_cases={','.join(sorted(set(FAILED)))}" if FAILED else ""))
sys.exit(0 if not FAILED else 1)
