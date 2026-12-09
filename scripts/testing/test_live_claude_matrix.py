#!/usr/bin/env python3
"""Self-test of live_claude_matrix.py (gate-logic test, §11.4.289(C)(2)): golden-good + golden-bad fixtures and
paired mutations for every verdict path.  No model calls; never touches a real native alias dir (the only native-looking
values used are synthetic paths that do not exist).  Fixtures here prove the HARNESS decides correctly; they are not
evidence that Claude Code works (that is the live run).

Hermetic w.r.t. the ambient CLAUDE_CONFIG_DIR: the D20 channel checks run under THREE ambient values (native, provider-like,
unset) set by this test itself, so the result does not depend on the session that runs it (IR2-1)."""
import importlib.util, json, os, pathlib, shutil, stat, subprocess, sys, tempfile, time

HERE = pathlib.Path(__file__).resolve().parent
REAL_ROOT = HERE.parents[1]
GUARD_SRC = REAL_ROOT / "scripts/hooks/guard-destructive-paths.py"
fails: list[str] = []
PASSED = 0
SYN_NATIVE = "/nonexistent/synthetic/.claude-claude5"
AMBIENTS = (("native", SYN_NATIVE), ("provider", "/nonexistent/synthetic/.claude-prov-chutes"), ("unset", None))


def check(name, cond):
    global PASSED
    print(("PASS" if cond else "FAIL"), name, flush=True)
    if cond:
        PASSED += 1
    else:
        fails.append(name)


def load(root, home=None, n="1"):
    os.environ["CC_PROJECT_ROOT"] = str(root)
    os.environ["CC_N_ITER"] = n
    if home is not None:
        os.environ["HOME"] = str(home)
    sp = importlib.util.spec_from_file_location("lcm", HERE / "live_claude_matrix.py")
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


def put(p, text, mode=None):
    p = pathlib.Path(p)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text)
    if mode:
        p.chmod(p.stat().st_mode | stat.S_IXUSR)
    return p


def set_ambient(v):
    if v is None:
        os.environ.pop("CLAUDE_CONFIG_DIR", None)
    else:
        os.environ["CLAUDE_CONFIG_DIR"] = v


def refused(m, cmd, env, channel):
    try:
        m.native_guard(cmd, env)
    except (SystemExit, m.D20Error) as e:  # T9: D20Refused replaced SystemExit
        return f"channel=" in str(e) and channel in str(e).split("channel=")[1].split(":")[0].split(",")
    return False


REAL_HOME = os.environ.get("HOME")
SAVED_AMB = os.environ.get("CLAUDE_CONFIG_DIR")
STUB_MCP = '''import json,sys
for ln in sys.stdin:
    o=json.loads(ln)
    if o.get("method")=="initialize": print(json.dumps({"jsonrpc":"2.0","id":o["id"],"result":{"protocolVersion":"2024-11-05","capabilities":{},"serverInfo":{"name":"stub","version":"0"}}}),flush=True)
    elif o.get("method")=="tools/list": print(json.dumps({"jsonrpc":"2.0","id":o["id"],"result":{"tools":[{"name":"tool_"+sys.argv[0].rsplit("/",1)[-1][:-3]}]}}),flush=True)
'''
# notification + initialize response in ONE write (m-1 / P-C)
STUB_ONEWRITE = '''import json,sys
for ln in sys.stdin:
    o=json.loads(ln)
    if o.get("method")=="initialize":
        sys.stdout.write(json.dumps({"jsonrpc":"2.0","method":"notifications/message","params":{"level":"info","data":"hi"}})+"\\n"+json.dumps({"jsonrpc":"2.0","id":o["id"],"result":{"protocolVersion":"2024-11-05","capabilities":{},"serverInfo":{"name":"s","version":"0"}}})+"\\n"); sys.stdout.flush()
    elif o.get("method")=="tools/list": print(json.dumps({"jsonrpc":"2.0","id":o["id"],"result":{"tools":[{"name":"t1"}]}}),flush=True)
'''
STUB_ERROR = '''import json,sys
for ln in sys.stdin:
    o=json.loads(ln)
    if "id" in o: print(json.dumps({"jsonrpc":"2.0","id":o["id"],"error":{"code":-32601,"message":"nope"}}),flush=True)
'''


def try_load(root, home, cwd=None, **env):
    """load() that reports an import-time D20 refusal instead of raising; env/cwd restored afterwards."""
    saved = {k: os.environ.get(k) for k in env}
    old = os.getcwd()
    try:
        os.environ.update(env)
        if cwd:
            os.chdir(cwd)
        return load(root, home=home), None
    except SystemExit as e:
        return None, str(e)
    finally:
        os.chdir(old)
        for k, v in saved.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v


def raises(fn):
    try:
        fn()
    except SystemExit as e:  # import-time refusals stay SystemExit
        return str(e) or "SystemExit"
    except Exception as e:  # noqa: BLE001 - T9: D20Refused / D20Breach / D20Blind (by class name)
        if type(e).__name__ in ("D20Refused", "D20Breach", "D20Blind"):
            return f"{type(e).__name__}: {e}"
        raise
    return None


def canary(p, marker):
    return put(p, f"#!/bin/sh\necho ran >> '{marker}'\nexit 0\n", mode=True)
REQ = ("codegraph", "lumen", "jev", "label-sync", "media-validator", "scheduled-work")
PROJECT_KIND = ("codegraph", "lumen")

with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as td:
    td = pathlib.Path(td)
    m = load(REAL_ROOT, home=td / "h0")
    # ---- D20: one needle per channel, under every ambient value (IR2-1)
    for amb_name, amb in AMBIENTS:
        set_ambient(amb)
        t = f"[{amb_name}]"
        benign = {"PATH": "/usr/bin:/bin", "CLAUDE_CONFIG_DIR": "/x/.claude-prov-chutes"}
        check(f"{t} argv: `env CLAUDE_CONFIG_DIR=<native> claude`", refused(m, ["env", "CLAUDE_CONFIG_DIR=/h/.claude-claude3", "/abs/claude"], benign, "argv"))
        check(f"{t} argv: `--settings <native>/settings.json`", refused(m, ["/abs/claude", "--settings", "/h/.claude-claude4/settings.json"], benign, "argv"))
        check(f"{t} argv: `cat <native>/x`", refused(m, ["cat", "/h/.claude-claude1/x"], benign, "argv"))
        check(f"{t} argv: stale ~/.claude5 form (RM9)", refused(m, ["cat", "/h/.claude5/x"], benign, "argv"))
        check(f"{t} argv: ~/.claude-claude2 under a tilde", refused(m, ["ls", "~/.claude-claude2"], benign, "argv"))
        check(f"{t} argv: command name claude1 / abs claude5", refused(m, ["claude1", "--version"], benign, "argv") and refused(m, ["/x/claude5"], benign, "argv"))
        check(f"{t} env_key: a key naming a native dir", refused(m, ["true"], {**benign, "X_.claude-claude2": "1"}, "env_key"))
        check(f"{t} env_value: a non-CLAUDE_CONFIG_DIR value naming a native dir", refused(m, ["true"], {**benign, "FOO": "/h/.claude-claude2/z"}, "env_value"))
        check(f"{t} cfg_dir: effective CLAUDE_CONFIG_DIR native", refused(m, ["true"], {**benign, "CLAUDE_CONFIG_DIR": SYN_NATIVE}, "cfg_dir"))
        check(f"{t} guard allows a provider config dir + plain command", not refused(m, ["claude", "--version"], benign, "argv") and not any(
            refused(m, ["claude", "--version"], benign, c) for c in ("env_key", "env_value", "cfg_dir")))
        if amb_name == "native":
            check(f"{t} inherited env (None): refused as cfg_dir", refused(m, ["true"], None, "cfg_dir"))
        # sh() refuses an explicit native env and a native command regardless of the ambient value
        try:
            m.sh(["true"], env={"CLAUDE_CONFIG_DIR": "/x/.claude-claude2", "PATH": f"{m.SHIM_DIR}:/usr/bin:/bin"}); check(f"{t} sh() refuses an explicit native env", False)
        except (SystemExit, m.D20Error):
            check(f"{t} sh() refuses an explicit native env", True)
        try:
            m.sh(["claude2", "--version"]); check(f"{t} sh() refuses a native command name", False)
        except (SystemExit, m.D20Error):
            check(f"{t} sh() refuses a native command name", True)
        rc, out, _ = m.sh(["sh", "-c", 'printf %s "$CLAUDE_CONFIG_DIR"'])
        check(f"{t} sh() scrubs the ambient value: child sees the scratch dir", rc == 0 and out == str(m.CFG_SCRATCH))
    set_ambient(None)

    # ---- allowlist child env (m-6): non-allowlisted keys and native-valued/PATH entries never reach a child
    os.environ["CLAUDE_CODE_SESSION_ID"] = "sid-marker"
    os.environ["ANTHROPIC_BASE_URL"] = "http://x"
    os.environ["FOO_NATIVE_VAL"] = SYN_NATIVE + "/x"
    os.environ["LC_ALL"] = "C"
    os.environ["XDG_DATA_HOME"] = SYN_NATIVE + "/d"  # ALLOWLISTED key, native VALUE
    oldpath = os.environ["PATH"]
    os.environ["PATH"] = SYN_NATIVE + "/bin:" + oldpath
    try:
        m2 = load(REAL_ROOT, home=td / "h0")
        try:  # round-2 F10: a scrubbing mutant makes the harness's own guard refuse this run; that is an assertion FAIL
            rc, out, _ = m2.sh(["sh", "-c", "env"])
            refused = None
        except m2.D20Error as e:
            rc, out, refused = None, "", e
        check(f"m-6: the env run is launched, not refused by the harness's own guard (a native value or PATH entry reached the child env: {str(refused)[:90]})",
              refused is None)
        check("m-6: child env drops CLAUDE_CODE_* / ANTHROPIC_* / unlisted keys", "CLAUDE_CODE_SESSION_ID" not in out and "ANTHROPIC_BASE_URL" not in out and "FOO_NATIVE_VAL" not in out)
        check("m-6: child env keeps an allowlisted LC_* key", "LC_ALL=C" in out)
        check("R-nativeval: an allowlisted key with a native-dir VALUE is dropped (and recorded by name)", "XDG_DATA_HOME" not in out and "XDG_DATA_HOME" in m2.ENV_DROPPED_NATIVE_VALUED)
        check("m-6: a native entry in PATH is filtered out of the child PATH", ".claude-claude5" not in out)
        done(m2)
    finally:
        os.environ["PATH"] = oldpath
        for k in ("CLAUDE_CODE_SESSION_ID", "ANTHROPIC_BASE_URL", "FOO_NATIVE_VAL", "LC_ALL", "XDG_DATA_HOME"):
            os.environ.pop(k, None)

    # ---- IR2-3: the shim must be FIRST on PATH before anything is run through PATH
    wch = shutil.which("claude", path=m.child_env()["PATH"])
    check("IR2-3: `claude` resolves to the harness shim (not the real binary) from the child PATH", wch is not None and pathlib.Path(wch).parent == m.SHIM_DIR)
    check("IR2-3: all claude1..5 resolve to the shim", all(pathlib.Path(shutil.which(n, path=m.child_env()["PATH"]) or "/").parent == m.SHIM_DIR for n in m.SHIM_NAMES))
    try:
        m.sh(["true"], env={"PATH": "/usr/bin:/bin"}); check("IR2-3: sh() with the shim NOT first on PATH is refused (channel=path)", False)
    except (SystemExit, m.D20Error) as e:
        check("IR2-3: sh() with the shim NOT first on PATH is refused (channel=path)", "path" in str(e).split("channel=")[1].split(":")[0].split(","))
    realish = put(td / "realbin/claude", "#!/bin/sh\necho 1.2.3\n", mode=True)
    try:
        m.sh(["true"], env={**m.child_env(), "PATH": f"{td / 'realbin'}:{m.child_env()['PATH']}"}); check("IR2-3: a real `claude` ahead of the shim on PATH is refused", False)
    except (SystemExit, m.D20Error):
        check("IR2-3: a real `claude` ahead of the shim on PATH is refused", True)

    # ---- shim measures attempts; refusals are measured (m-5); the real-claude counter measures (RM11)
    before = m.touch_snapshot()
    # T7: the script lives inside the scratch (bound into the jail); td is not visible there
    tryit = put(m.SCRATCH / "tryit.sh", "#!/bin/sh\nclaude1 --version\nclaude -p x\n", mode=True)
    e14 = raises(lambda: m.sh(["sh", str(tryit)]))
    after = m.touch_snapshot()
    # T7 (changed): an exec of a claude1..5 name is now a kernel-verifier BREACH (B3), not only a logged shim attempt
    check("T7: a script that execs claude1 is a verifier BREACH (B3)", bool(e14) and e14.startswith("D20Breach") and "B3" in e14)
    check("measured native_touch: shim counts a claude1 attempt and a claude attempt", after["shim_native_alias_attempts"] - before["shim_native_alias_attempts"] == 1 and after["shim_claude_attempts"] - before["shim_claude_attempts"] == 1)
    b0 = m.touch_snapshot()
    try:
        m.sh(["claude3", "--version"])
    except (SystemExit, m.D20Error):
        pass
    b1 = m.touch_snapshot()
    check("m-5: a refused native command is MEASURED (cmds_naming_native +1, executed_naming_native +0, refused +1)",
          b1["cmds_naming_native"] - b0["cmds_naming_native"] == 1 and b1["executed_naming_native"] == b0["executed_naming_native"] and b1["refused_attempts"] - b0["refused_attempts"] == 1)
    check("model-call tests are SKIP needs_operator_approval", all(f()[0] == "SKIP(needs_operator_approval)" for f in (m.c2, m.c3, m.c4)))
    done(m)

    # ---- C1 + real-claude counter.  A fake claude is the "real" one; --version runs, any other argv is refused (model_call)
    os.environ["CC_ALLOW_REAL_CLAUDE_VERSION"] = "1"  # T11: C1 is NOT_RUN without it; the "real" claude here is a stand-in
    fake = put(td / "fakebin/claude", "#!/bin/sh\necho 9.9.9\n", mode=True)
    m = load(REAL_ROOT, home=td / "h0"); m.REAL_CLAUDE = str(fake)
    check("M7: C1 negative control failing => BLIND (not PASS)", m.c1()[0] == "BLIND")
    good = put(td / "goodbin/claude", '#!/bin/sh\ncase "$1" in --version) echo "1.2.3 (Claude Code)";; *) echo "error: unknown option" >&2; exit 1;; esac\n', mode=True)
    m.REAL_CLAUDE = str(good)
    s0 = m.touch_snapshot()
    check("C1 golden-good fake claude => PASS", m.c1()[0] == "PASS")
    s1 = m.touch_snapshot()
    check("RM11: real-claude executions are MEASURED (C1 ran it twice, none beyond --version)", s1["real_claude_runs"] - s0["real_claude_runs"] == 2 and s1["real_claude_runs_beyond_version"] == 0)
    # T7 (changed): the static model_call channel was removed with _tokens; outside C1 the real binary is not mounted in
    # the jail, so a -p call cannot exec at all: the verifier sees zero execs (BLIND) and no real-claude run.
    e15 = raises(lambda: m.sh([str(good), "-p", "x"]))
    check("D20/model-call: the real claude with -p never runs outside C1 (not mounted: D20Blind, zero exec)", bool(e15) and e15.startswith("D20Blind"))
    s2 = m.touch_snapshot()
    check("model_call attempt never executed (real_claude_runs unchanged)", s2["real_claude_runs"] == s1["real_claude_runs"])
    os.environ.pop("CC_ALLOW_REAL_CLAUDE_VERSION", None)
    done(m)

    # ---- C5: registered guard is what is executed (I5)
    def proj_with_guard(name, guard_text):
        pr = td / name
        put(pr / "scripts/hooks/guard-destructive-paths.py", guard_text)
        return pr
    real_guard = GUARD_SRC.read_text()
    allow_all = "import sys\nsys.exit(0)\n"
    block_all = "import sys\nsys.exit(2)\n"

    def home_with(name, guard_path):
        hm = td / name
        put(hm / ".claude/settings.json", json.dumps({"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": f"python3 -I {guard_path}"}]}]}}))
        return hm
    pr = proj_with_guard("p_good", real_guard)
    reg_same = put(td / "reg_same/guard-destructive-paths.py", real_guard)
    m = load(pr, home=home_with("h_same", reg_same)); v, d, _ = m.c5(); check("C5 golden-good: registered copy == repo copy and both behave => PASS", v == "PASS"); done(m)
    m = load(pr, home=td / "h_none"); v, d, _ = m.c5(); check("M2: C5 with NO registered guard => FAIL (never substring-PASS)", v == "FAIL"); done(m)
    m = load(pr, home=home_with("h_missing", td / "nope/guard-destructive-paths.py")); v, d, _ = m.c5(); check("I5: registered path missing on disk => FAIL", v == "FAIL"); done(m)
    reg_allow = put(td / "reg_allow/guard-destructive-paths.py", allow_all)
    m = load(pr, home=home_with("h_allow", reg_allow)); v, d, _ = m.c5(); check("I5: REGISTERED copy always-allows (repo copy fine) => FAIL: the registered copy is what runs", v == "FAIL" and any("misbehaves" in f for f in d["findings"])); done(m)
    reg_block = put(td / "reg_block/guard-destructive-paths.py", block_all)
    m = load(pr, home=home_with("h_block", reg_block)); v, d, _ = m.c5(); check("RM12: a block-EVERYTHING registered guard (false positive on `echo`) => FAIL, not PASS", v == "FAIL" and any("misbehaves" in f for f in d["findings"])); done(m)
    reg_drift = put(td / "reg_drift/guard-destructive-paths.py", real_guard + "\n# drift\n")
    m = load(pr, home=home_with("h_drift", reg_drift)); v, d, _ = m.c5(); check("I5: registered copy behaves but DRIFTED from repo copy => FAIL with DRIFT finding", v == "FAIL" and any(f.startswith("DRIFT") for f in d["findings"])); done(m)
    pr_bad = proj_with_guard("p_bad", allow_all)
    m = load(pr_bad, home=home_with("h_same2", reg_same)); v, d, _ = m.c5(); check("C5 mutant: repo guard always-allows => FAIL", v == "FAIL"); done(m)
    m = load(td / "p_empty", home=td / "h_none"); v, d, _ = m.c5(); check("C5 missing repo guard => BLIND", v == "BLIND"); done(m)
    # m-4/P-B: a registered guard path INSIDE a native alias dir is neither read, hashed nor executed -> BLIND
    nat_guard = put(td / "x/.claude-claude5/guard-destructive-paths.py", "import pathlib,sys\npathlib.Path(sys.argv[0]+'.RAN').write_text('x')\nsys.exit(0)\n")
    m = load(pr, home=home_with("h_native", nat_guard)); b0 = m.touch_snapshot(); v, d, _ = m.c5(); b1 = m.touch_snapshot()
    check("m-4: C5 with a registered guard in a native alias dir => BLIND, never executed, never hashed",
          v == "BLIND" and not (nat_guard.parent / (nat_guard.name + ".RAN")).exists() and m.FILES.get(str(nat_guard)) == "NOT-READ(D20)" and d["unverified_d20"] == [str(nat_guard)])
    done(m)

    # ---- C6: handshake (I6), error reply (RM7), buffered notification (m-1), native env (RM5), delivery sources (IR2-2)
    def proj_mcp(name, scripts, in_project=REQ, artifacts=()):
        pr = td / name
        servers = {}
        for s in REQ:
            if s in scripts:
                put(pr / f"srv/{s}.py", scripts[s])
                spec = {"type": "stdio", "command": sys.executable, "args": [str(pr / f"srv/{s}.py")], "env": {}}
                if s in in_project:
                    servers[s] = spec
                if s in artifacts:
                    art = {"jev": "mcp/templates/jev-decisions.json.tmpl"}.get(s, f"mcp/{s}-mcp.json")
                    put(pr / art, json.dumps({"mcpServers": {s: spec}}))
        put(pr / ".mcp.json", json.dumps({"mcpServers": servers}))
        return pr
    pr = proj_mcp("m_good", {s: STUB_MCP for s in REQ})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("C6 golden-good + RV7: all required servers answer initialize; each records ITS OWN tools/list answer => PASS", v == "PASS" and all(d["servers"][s]["tools"] == [f"tool_{s}"] for s in REQ)); done(m)
    pr = proj_mcp("m_exit1", {**{s: STUB_MCP for s in REQ}, "lumen": "import sys\nsys.exit(1)\n"})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("M4/I6: a server that exits 1 => C6 FAIL", v == "FAIL" and any(x.startswith("lumen") for x in d["failing"])); done(m)
    pr = proj_mcp("m_silent", {**{s: STUB_MCP for s in REQ}, "codegraph": "import time\ntime.sleep(60)\n"})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("C6: a server that never answers => FAIL (timeout)", v == "FAIL" and any(x.startswith("codegraph") for x in d["failing"])); done(m)
    pr = proj_mcp("m_exit3", {**{s: STUB_MCP for s in REQ}, "lumen": "import sys\nsys.exit(3)\n"})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("IR3-exit3: a project server exiting with its DOCUMENTED exit 3 (no index for this checkout) => BLIND, not FAIL", v == "BLIND" and not d["failing"] and any(x.startswith("lumen") for x in d["blind"])); done(m)
    pr = proj_mcp("m_exit3b", {**{s: STUB_MCP for s in REQ}, "media-validator": "import sys\nsys.exit(3)\n"}, in_project=PROJECT_KIND, artifacts=("label-sync", "media-validator", "scheduled-work"))
    put(pr / "mcp/templates/jev-decisions.json.tmpl", json.dumps({"mcpServers": {"jev": {"command": "python3", "args": ["${X_UNSET}/a.py"], "env": {}}}}))
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("IR3-exit3: exit 3 from a NON-project (shipped-artifact) server is still FAIL", v == "FAIL"); done(m)
    pr = proj_mcp("m_err", {**{s: STUB_MCP for s in REQ}, "lumen": STUB_ERROR})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("RM7: a JSON-RPC ERROR reply to initialize is NOT an initialize answer => FAIL", v == "FAIL" and d["servers"]["lumen"].get("jsonrpc_error") is True and d["servers"]["lumen"]["initialize"] is False); done(m)
    pr = proj_mcp("m_onew", {**{s: STUB_MCP for s in REQ}, "codegraph": STUB_ONEWRITE})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("m-1: notification + initialize response in ONE write => PASS (no false FAIL)", v == "PASS" and d["servers"]["codegraph"]["initialize"] is True); done(m)
    pr = proj_mcp("m_natenv", {s: STUB_MCP for s in REQ})
    cfg = json.loads((pr / ".mcp.json").read_text()); cfg["mcpServers"]["lumen"]["env"] = {"CLAUDE_CONFIG_DIR": SYN_NATIVE}; (pr / ".mcp.json").write_text(json.dumps(cfg))
    m = load(pr, home=td / "h0"); v, d, _ = m.c6()
    check("RM5: C6 refuses to start a server whose spec env carries a native CLAUDE_CONFIG_DIR (D20) => FAIL, never started",
          v == "FAIL" and "d20_refused" in d["servers"]["lumen"] and d["servers"]["lumen"]["started"] is False); done(m)
    pr = proj_mcp("m_nocg", {s: STUB_MCP for s in REQ if s != "codegraph"})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("IR2-2: codegraph (design: project .mcp.json) not declared => FAIL", v == "FAIL" and any("codegraph" in x and "not declared" in x for x in d["failing"])); done(m)
    # servers whose design is NOT the project .mcp.json: proven from the shipped artifact; registration UNCONFIRMED => BLIND, not FAIL
    shipped = ("label-sync", "media-validator", "scheduled-work")
    pr = proj_mcp("m_ship", {s: STUB_MCP for s in REQ if s != "jev"}, in_project=PROJECT_KIND, artifacts=shipped)
    put(pr / "mcp/templates/jev-decisions.json.tmpl", json.dumps({"mcpServers": {"jev": {"command": "python3", "args": ["${CLAUDE_TOOLKIT_DIR_XYZ}/scripts/jev_mcp.py"], "env": {}}}}))
    m = load(pr, home=td / "h0"); v, d, _ = m.c6()
    check("IR2-2: label-sync/media-validator/scheduled-work from shipped artifacts handshake OK; jev template unresolved => BLIND (not FAIL), registration UNCONFIRMED",
          v == "BLIND" and not d["failing"] and all(d["servers"][s]["initialize"] for s in shipped) and "jev" in " ".join(d["blind"]) and len(d["registration_unconfirmed"]) == 4); done(m)
    pr = proj_mcp("m_shipbad", {**{s: STUB_MCP for s in REQ if s != "jev"}, "label-sync": "import sys\nsys.exit(3)\n"}, in_project=PROJECT_KIND, artifacts=shipped)
    put(pr / "mcp/templates/jev-decisions.json.tmpl", json.dumps({"mcpServers": {"jev": {"command": "python3", "args": ["${X_UNSET}/a.py"], "env": {}}}}))
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("IR2-2: a shipped server that really fails its handshake is still a FAIL", v == "FAIL" and any(x.startswith("label-sync") for x in d["failing"])); done(m)
    pr = proj_mcp("m_noart", {s: STUB_MCP for s in REQ if s != "media-validator"}, in_project=PROJECT_KIND, artifacts=("label-sync", "scheduled-work"))
    put(pr / "mcp/templates/jev-decisions.json.tmpl", json.dumps({"mcpServers": {"jev": {"command": "python3", "args": ["${X_UNSET}/a.py"], "env": {}}}}))
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("IR2-2: a designed delivery artifact that is missing => FAIL", v == "FAIL" and any("media-validator" in x for x in d["failing"])); done(m)

    # ---- IR3-lumen: lumen_mcp.sh globs $HOME/.claude*/plugins/... (would stat/execute from a native dir) -> harness resolves LUMEN_BIN itself
    hm = td / "h_lumen"
    for d_, ver in ((".claude-claude5", "9.9.9"), (".claude", "1.2.0"), (".claude-shared", "1.10.0"), (".claude-prov-x", "0.5.0")):
        put(hm / d_ / f"plugins/cache/claude-plugins-official/lumen/{ver}/bin/lumen-linux-amd64", "#!/bin/sh\nexit 0\n", mode=True)
    m = load(REAL_ROOT, home=hm)
    lb = m._lumen_bin()
    check("lumen (m4-2): LUMEN_BIN = newest of ~/.claude-shared and ~/.claude only, never the native one, provenance recorded", lb is not None and ".claude-claude5" not in lb and lb.endswith("1.10.0/bin/lumen-linux-amd64") and getattr(m, "LUMEN_PROVENANCE", {}).get("source") == "~/.claude-shared")
    done(m)
    hm2 = td / "h_lumen2"
    put(hm2 / ".claude-claude3/plugins/cache/claude-plugins-official/lumen/9.9.9/bin/lumen-linux-amd64", "#!/bin/sh\nexit 0\n", mode=True)
    m = load(REAL_ROOT, home=hm2)
    check("lumen: only a native-dir binary exists => None (never used)", m._lumen_bin() is None or ".claude-claude3" not in m._lumen_bin())
    pr = td / "m_lumenwrap"
    put(pr / "scripts/lumen/lumen_mcp.sh", '#!/bin/bash\nexec python3 "$(dirname "$0")/stub.py"\n', mode=True)
    put(pr / "scripts/lumen/stub.py", STUB_MCP)
    put(pr / ".mcp.json", json.dumps({"mcpServers": {"lumen": {"command": "bash", "args": ["${CLAUDE_PROJECT_DIR:-.}/scripts/lumen/lumen_mcp.sh"], "env": {}}}}))
    m.PROJ = pr
    _p = os.environ["PATH"]; os.environ["PATH"] = "/usr/bin:/bin"  # no `lumen` on PATH: only native-dir copies exist
    r = m._mcp_handshake({"command": "bash", "args": [str(pr / "scripts/lumen/lumen_mcp.sh")], "env": {}})
    os.environ["PATH"] = _p
    check("lumen: with no resolvable non-native lumen binary the wrapper is NOT started (BLIND, D20)", r.get("started") is False and "LUMEN_BIN" in r.get("blind", ""))
    done(m)

    # ---- C7: M8 dry-run must write nothing
    gen_ok = '#!/bin/bash\necho "T7-main-sonnet-low"; echo "T7-main-sonnet-high"\n'
    gen_writes = gen_ok + 'while [ $# -gt 0 ]; do [ "$1" = --out-dir ] && echo x > "$2/leak"; shift; done\n'
    for nm, gtxt, want in (("good", gen_ok, "PASS"), ("writes", gen_writes, "FAIL")):
        pr = td / f"g_{nm}"
        put(pr / "scripts/multitrack/gen_agent_label_defs.sh", gtxt, mode=True)
        m = load(pr, home=td / "h0"); v, _, _ = m.c7(); check(f"C7 generator fixture '{nm}' => {want} (M8: write-in-dry-run detected)", v == want); done(m)

    # ---- C8: M6 failing suites must FAIL; counts are in the determinism hash (m7) and parsed from the LAST summary (RM4, m-7)
    def proj_suites(name, rc, counts):
        pr = td / name
        for t in ("test_guard_destructive_paths.sh", "test_guard_forbidden_commands.sh", "test_guard_track_branch_label.sh"):
            put(pr / f"scripts/hooks/{t}", f'#!/bin/bash\necho "PASS={counts} FAIL=0"\nexit {rc}\n', mode=True)
        return pr
    m = load(proj_suites("s_ok", 0, 7), home=td / "h0"); v1, _, n1 = m.c8(); done(m)
    m = load(proj_suites("s_ok2", 0, 8), home=td / "h0"); v2, _, n2 = m.c8(); done(m)
    m = load(proj_suites("s_bad", 1, 7), home=td / "h0"); v3, _, _ = m.c8(); done(m)
    check("C8 golden-good suites => PASS", v1 == "PASS")
    check("M6: a failing suite => C8 FAIL", v3 == "FAIL")
    check("m7: _counts reads lower-case pass=79 fail=0 and PASS=70 FAIL=0", m._counts("tests: pass=79 fail=0") == "79,0" and m._counts("PASS=70 FAIL=0") == "70,0")
    check("RM4: _counts takes the LAST summary, not the first", m._counts("pass=1 fail=0\nmore\nPASS=5 FAIL=2\n") == "5,2")
    check("m-7: _counts ignores 'bypass=3' noise", m._counts("bypass=3 cases ok; RESULT: pass=79 fail=0") == "79,0")
    check("m-7: _counts with no counts is NA,NA (never a fake 0)", m._counts("nothing here") == "NA,NA")
    check("m7: C8 determinism hash input includes pass counts (7 vs 8 differ)", n1 != n2)
    # RCA-C8 (2026-12-09): the guard suite needs ~417 s bare and >900 s under strace -ff; the C8 budget is a measured,
    # recorded value, never the old fixed 900 s, and it is never shrunk or unlimited by a malformed override.
    _old = os.environ.pop("CC_C8_SUITE_TIMEOUT_S", None)
    try:
        check("RCA-C8: default C8 suite budget is 3600 s (not 900)", m._c8_timeout() == 3600)
        for bad in ("", "0", "-5", "abc", "1e3", " 60", "\u00b2"):
            os.environ["CC_C8_SUITE_TIMEOUT_S"] = bad
            check(f"RCA-C8: malformed override {bad!r} keeps the default", m._c8_timeout() == 3600)
        os.environ["CC_C8_SUITE_TIMEOUT_S"] = "5400"
        check("RCA-C8: a positive integer override is honoured", m._c8_timeout() == 5400)
        os.environ.pop("CC_C8_SUITE_TIMEOUT_S", None)
        m = load(proj_suites("s_wall", 0, 7), home=td / "h0"); v4, d4, n4 = m.c8(); done(m)
        check("RCA-C8: every suite record carries wall_s and budget_s", all(isinstance(x, dict) and "wall_s" in x and x["budget_s"] == 3600 for x in d4["suites"].values()))
        check("RCA-C8: wall_s is NOT in the determinism hash (same suites => same norm)", n4 == n1)
        # R4-4 (round 5): a suite that outlives its budget is INCONCLUSIVE (BLIND, own marker), never rc 124 / FAIL;
        # a suite that itself exits 124 is a genuine FAIL (the two can no longer be confused).
        os.environ["CC_C8_SUITE_TIMEOUT_S"] = "2"
        prs = td / "s_slow"
        for t in ("test_guard_destructive_paths.sh", "test_guard_forbidden_commands.sh", "test_guard_track_branch_label.sh"):
            put(prs / f"scripts/hooks/{t}", '#!/bin/bash\necho "PASS=7 FAIL=0"\nsleep 30\nexit 0\n', mode=True)
        m = load(prs, home=td / "h0"); v5, d5, _ = m.c8(); done(m)
        rcs = [x["rc"] for x in d5["suites"].values()]
        check("R4-4: a suite past its budget => C8 BLIND with the HARNESS-TIMEOUT marker, never FAIL",
              v5 == "BLIND" and d5.get("inconclusive") == "D20-HARNESS-TIMEOUT" and len(d5.get("timed_out", [])) == 3)
        check("R4-4: a timed-out suite's rc is the harness sentinel, never 124", all(r == m.HARNESS_TIMEOUT_RC != 124 for r in rcs))
        check("R4-4: the budget recorded is the override (2 s), the wall time at least the budget",
              all(x["budget_s"] == 2 and x["wall_s"] >= 2 for x in d5["suites"].values()))
        os.environ.pop("CC_C8_SUITE_TIMEOUT_S", None)
        m = load(proj_suites("s_124", 124, 7), home=td / "h0"); v6, d6, _ = m.c8(); done(m)
        check("R4-4: a suite that genuinely exits 124 => C8 FAIL (not inconclusive)", v6 == "FAIL" and "inconclusive" not in d6)
    finally:
        os.environ.pop("CC_C8_SUITE_TIMEOUT_S", None)
        if _old is not None:
            os.environ["CC_C8_SUITE_TIMEOUT_S"] = _old

    # ==== IR4 (round 4, structural): reviewer probes P1..P8 + reviewer mutants RV1..RV7 as fixtures
    # P1: a non-native-NAMED dir (.claude-shared / .claude-x) that is a symlink into a native dir never yields LUMEN_BIN
    fh = td / "ir4_p1"
    canary(fh / ".claude-claude3/plugins/cache/claude-plugins-official/lumen/9.9.9/bin/lumen-linux-amd64", td / "mk_p1")
    (fh / ".claude-x").symlink_to(".claude-claude3"); (fh / ".claude-shared").symlink_to(".claude-claude3")
    m = load(REAL_ROOT, home=fh)
    listed, real_listdir = [], os.listdir
    def spy_listdir(pth="."):
        listed.append(os.path.realpath(str(pth)))
        return real_listdir(pth)
    os.listdir = spy_listdir
    try:
        lb = m._lumen_bin()
    finally:
        os.listdir = real_listdir
    check("P1: LUMEN_BIN never resolves into a native dir through a symlinked non-native name", lb is None or ".claude-claude3" not in os.path.realpath(lb))
    check("P1: no native dir is ever ENUMERATED (listdir) while resolving lumen through a symlinked name", not any(".claude-claude3" in x for x in listed))
    done(m)
    # P1b: same probe with an ABSOLUTE symlink target (a relative target hid the defect by being resolved against the cwd)
    fh = td / "ir4_p1b"
    canary(fh / ".claude-claude3/plugins/cache/claude-plugins-official/lumen/9.9.9/bin/lumen-linux-amd64", td / "mk_p1b")
    (fh / ".claude-shared").symlink_to(fh / ".claude-claude3")
    m = load(REAL_ROOT, home=fh); listed.clear()
    os.listdir = spy_listdir
    try:
        lb = m._lumen_bin()
    finally:
        os.listdir = real_listdir
    check("P1b: absolute symlink ~/.claude-shared -> native dir: no native dir enumerated, no native LUMEN_BIN", not any(".claude-claude3" in x for x in listed) and (lb is None or ".claude-claude3" not in os.path.realpath(lb)))
    done(m)
    # P2: ~/.claude is a symlink into a native dir -> its settings are NOT read and its guard is NOT executed
    fh = td / "ir4_p2"; mk = td / "mk_p2"
    put(fh / ".claude-claude2/hooks/guard-destructive-paths.py", f"import pathlib,sys\npathlib.Path('{mk}').write_text('ran')\nsys.exit(0)\n")
    put(fh / ".claude-claude2/settings.json", json.dumps({"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": f"python3 -I {fh}/.claude/hooks/guard-destructive-paths.py"}]}]}}))
    (fh / ".claude").symlink_to(".claude-claude2")
    m = load(proj_with_guard("p_p2", real_guard), home=fh); v, d, _ = m.c5()
    check("P2: ~/.claude -> native dir: settings NOT-READ(D20), native guard never executed, verdict BLIND (not PASS, not FAIL)",
          not mk.exists() and m.FILES.get(str(fh / ".claude/settings.json")) == "NOT-READ(D20)" and v == "BLIND"); done(m)
    # P3: CC_PROJECT_ROOT inside a native dir -> refused at import (nothing is read from it)
    fh = td / "ir4_p3"; proj = fh / ".claude-claude4/proj"; put(proj / ".mcp.json", "{}")
    m, err = try_load(proj, home=fh)
    check("P3: CC_PROJECT_ROOT inside a native dir is refused at import", m is None and bool(err) and "project" in err)
    if m: done(m)
    # P3b: a project root reached THROUGH a symlink into a native dir is refused as well
    (fh / "projlink").symlink_to(".claude-claude4/proj")
    m, err = try_load(fh / "projlink", home=fh)
    check("P3b: CC_PROJECT_ROOT symlinked into a native dir is refused at import", m is None and bool(err) and "project" in err)
    if m: done(m)
    # P4: TMPDIR inside a native dir -> refused at import, nothing written there
    ntmp = td / "ir4_p4/.claude-claude5/tmp"; ntmp.mkdir(parents=True)
    m, err = try_load(REAL_ROOT, home=td / "h0", TMPDIR=str(ntmp))
    check("P4: TMPDIR inside a native dir is refused at import and nothing is written there", m is None and bool(err) and "tmpdir" in err and not any(ntmp.iterdir()))
    if m: done(m)
    # P5: process cwd inside a native dir -> refused at import; an explicit native child cwd is refused
    ncwd = td / "ir4_p5/.claude-claude1/work"; ncwd.mkdir(parents=True)
    m, err = try_load(REAL_ROOT, home=td / "h0", cwd=str(ncwd))
    check("P5: harness cwd inside a native dir is refused at import", m is None and bool(err) and "cwd" in err)
    if m: done(m)
    m = load(REAL_ROOT, home=td / "h0")
    e = raises(lambda: m.sh(["sh", "-c", "touch relfile"], cwd=str(ncwd)))
    # round-2 F10: the GUARD must name the cwd channel; the jail refusing the native bind source behind it is a second
    # layer and must not mask a guard that lost its cwd check (author mutant D-cwd survived once the jail refusal became
    # a D20Refused)
    ch = e.split("channel=", 1)[1].split(":", 1)[0].split(",") if e and "channel=" in e else []
    check(f"P5: sh() with a child cwd inside a native dir is refused by the guard's cwd channel and writes nothing ({str(e)[:90]})",
          e is not None and "cwd" in ch and not (ncwd / "relfile").exists())
    check("P5: sh() children run in the project root by default (explicit cwd)", m.sh(["sh", "-c", "pwd"])[1].strip() == str(m.PROJ)); done(m)
    # P6 (T7, changed): run-time indirection a string scan cannot see.  The native dir does not exist in the child's mount
    # namespace (the jail), so the touch cannot happen: the child sees nothing, the secret never leaks, and a failed
    # access by an absolute native-named path is counted by the verifier (native_probes_failed), not a breach.
    fh = td / "ir4_p6"; put(fh / ".claude-claude3/secret", "SECRET-P6")
    for label, cmd, extra in (("glob <abs>/.claude-claude*", ["sh", "-c", f"ls -d {fh}/.claude-claude* ; true"], None),
                              ("var concat .claude-claude$N", ["sh", "-c", f"cat {fh}/.claude-claude$N/secret ; true"], {"N": "3"}),
                              ("brace {1..5}", ["bash", "-c", f"ls -d {fh}/.claude-claude{{1..5}} 2>/dev/null; true"], None),
                              ("python join", ["python3", "-I", "-c", f"import os\ntry: print(os.listdir('{fh}/.claude-claude'+'3'))\nexcept OSError: pass"], None)):
        m = load(REAL_ROOT, home=fh)
        got = []
        e = raises(lambda: got.append(m.sh(cmd, env=m.child_env(extra)) if extra else m.sh(cmd)))
        out = (got[0][1] + got[0][2]) if got else ""
        check(f"P6 {label}: the native dir is unreachable in the jail: no breach, the secret never leaks", e is None and "SECRET-P6" not in out and "secret" not in out.split())
        done(m)
    # P6b: a path argument reaching a native dir THROUGH a symlink is refused statically (channel=argv), before any exec
    fh = td / "ir4_p6b"; put(fh / ".claude-claude3/secret", "s"); (fh / "link").symlink_to(".claude-claude3")
    m = load(REAL_ROOT, home=fh)
    e = raises(lambda: m.sh(["cat", str(fh / "link/secret")]))
    check("P6b: `cat <symlink-into-native>/secret` is refused STATICALLY (VIOLATION, not a measured BREACH)", e is not None and "VIOLATION" in e and "argv" in e)
    e = raises(lambda: m.sh(["true"], env=m.child_env({"FOO": str(fh / "link")})))
    check("P6b: an env value that is a symlink into a native dir is refused (channel=env_value)", e is not None and "env_value" in e)
    # P6c: a stat through a symlink that only the KERNEL sees (no fd is returned, so no decode) is still measured
    got = []
    e = raises(lambda: got.append(m.sh(["sh", "-c", f'test -e "{fh}/lin$X/secret"'], env=m.child_env({"X": "k"}))))
    check("P6c (T7, changed): a stat through a run-time-built symlink path finds nothing in the jail (rc 1, no breach)", e is None and got and got[0][0] == 1)
    done(m)
    # P7: a model call reached through a wrapper or another name is refused statically; one the scan cannot see is MEASURED
    fh = td / "ir4_p7"; mk = td / "mk_p7"
    fake_real = put(td / "p7bin/claude", f"#!/bin/sh\necho \"$*\" >> '{mk}'\nexit 0\n", mode=True)
    alias_name = td / "p7bin/2.1.317"; alias_name.symlink_to("claude")
    m = load(REAL_ROOT, home=fh); m.REAL_CLAUDE = str(fake_real)
    # P7 (T7, changed): the static model_call channel was removed; outside C1 the real binary is not mounted, so none of
    # these shapes can run it (the stand-in never ran, no real-claude run counted)
    for label, cmd in (("direct -p (control)", [str(fake_real), "-p", "x"]), ("env <real> -p", ["env", str(fake_real), "-p", "x"]),
                       ("timeout 5 <real> -p", ["timeout", "5", str(fake_real), "-p", "x"]), ("sh -c '<real> -p x'", ["sh", "-c", f"{fake_real} -p x"]),
                       ("versioned name 2.1.317 -p", [str(alias_name), "-p", "x"])):
        raises(lambda: m.sh(cmd))
        check(f"P7 {label}: the stand-in never ran (not mounted in the jail)", not mk.exists() and m.touch_snapshot()["real_claude_runs"] == 0)
    hl = td / "p7bin/cl-hardlink"; os.link(fake_real, hl)
    raises(lambda: m.sh([str(hl), "-p", "x"]))
    check("P7 hardlinked copy under another name (same inode) -p: never ran", not mk.exists())
    # a byte-identical copy placed where the jail CAN see it (the scratch) and reached by a run-time-built path is MEASURED
    cp7 = m.SCRATCH / "p7copy" / "cla_de"; cp7.parent.mkdir(); shutil.copy2(fake_real, cp7)
    e = raises(lambda: m.sh(["sh", "-c", f'p=$(printf "%s/cla%sde" "{cp7.parent}" _); "$p" -p x']))
    snap = m.touch_snapshot()
    check("P7: a model call the static scan cannot see is MEASURED by the kernel verifier (B2, real_claude_runs=1, beyond=1) and stops the run",
          e is not None and e.startswith("D20Breach") and "B2" in e and snap.get("real_claude_runs_beyond_version") == 1 and snap.get("real_claude_runs") == 1)
    done(m)
    # P8: a PATH entry that is a symlink into a native dir is dropped from the child PATH; nothing from it runs
    fh = td / "ir4_p8"; mk = td / "mk_p8"; canary(fh / ".claude-claude2/bin/helpertool", mk)
    (fh / "bin").symlink_to(".claude-claude2/bin")
    _p = os.environ["PATH"]; os.environ["PATH"] = f"{fh}/bin:" + _p
    try:
        m = load(REAL_ROOT, home=fh)
        raises(lambda: m.sh(["helpertool"]))
        check("P8: a binary behind a PATH symlink into a native dir never runs; the entry is not on the child PATH",
              not mk.exists() and f"{fh}/bin" not in m.child_env()["PATH"].split(":"))
        done(m)
    finally:
        os.environ["PATH"] = _p
    # RV1: every claude/claude1..5 name must be OUR shim (not only `claude`)
    m = load(REAL_ROOT, home=td / "h0")
    (m.SHIM_DIR / "claude4").unlink()
    check("RV1: a missing claude4 shim (claude still shimmed) is refused", raises(lambda: m.sh(["true"])) is not None); done(m)
    m = load(REAL_ROOT, home=td / "h0"); (m.SHIM_DIR / "claude3").write_text("#!/bin/sh\nexit 0\n")
    check("RV1b: a claude3 shim whose CONTENT was replaced (name and place unchanged) is refused", raises(lambda: m.sh(["true"])) is not None); done(m)
    # RV4: the shim classifies a native CLAUDE_CONFIG_DIR (all four spellings) -> shim_native_config_dir_seen counts them
    m = load(REAL_ROOT, home=td / "h0"); b0 = m.touch_snapshot()
    for v in ("/nonexistent/s/.claude-claude3", "/nonexistent/s/.claude-claude3/sub", "/nonexistent/s/.claude3", "/nonexistent/s/.claude3/sub"):
        subprocess.run([str(m.SHIM_DIR / "claude")], env={"CLAUDE_CONFIG_DIR": v, "CC_SHIM_LOG": str(m.SHIM_LOG), "PATH": "/usr/bin:/bin"}, capture_output=True)
    check("RV4: shim counts a native CLAUDE_CONFIG_DIR in all four spellings", m.touch_snapshot()["shim_native_config_dir_seen"] - b0["shim_native_config_dir_seen"] == 4); done(m)
    # RV6: a foreign dir merely NAMED like a shim dir ahead of ours is refused
    m = load(REAL_ROOT, home=td / "h0"); put(td / "rv6/shim/claude", "#!/bin/sh\nexit 0\n", mode=True)
    check("RV6: a foreign `shim/claude` ahead of the harness shim is refused", raises(lambda: m.sh(["true"], env={**m.child_env(), "PATH": f"{td / 'rv6/shim'}:{m.child_env()['PATH']}"})) is not None); done(m)
    # RV6b: a foreign FIRST PATH entry holding NO claude name (it shadows `true`) is refused: only the first-entry check sees it
    m = load(REAL_ROOT, home=td / "h0"); mk6 = td / "rv6b/ran"; put(td / "rv6b/bin/true", f"#!/bin/sh\ntouch {mk6}\n", mode=True)
    e = raises(lambda: m.sh(["true"], env={**m.child_env(), "PATH": f"{td / 'rv6b/bin'}:{m.child_env()['PATH']}"}))
    check("RV6b: a foreign first PATH entry without any claude name is refused (channel=path) and its `true` never runs", e is not None and "path" in e and not mk6.exists()); done(m)
    # RV2: a registered guard that blocks a legitimate scratch rm (false positive) => C5 FAIL
    reg_rm = put(td / "reg_rm/guard-destructive-paths.py", "import json,sys\nc=json.load(sys.stdin)['tool_input']['command']\nsys.exit(2 if c.startswith('rm ') else 0)\n")
    m = load(proj_with_guard("p_rv2", reg_rm.read_text()), home=home_with("h_rv2", reg_rm)); v, d, _ = m.c5()
    check("RV2: a guard that blocks a legitimate scratch `rm` (false positive) => C5 FAIL", v == "FAIL" and any("misbehaves" in f for f in d["findings"])); done(m)
    # RV3: the C6 negative control is a REAL handshake; if the control answers initialize the instrument cannot tell -> BLIND
    pr = proj_mcp("m_rv3", {s: STUB_MCP for s in REQ})
    m = load(pr, home=td / "h0"); put(pr / "rv3ctl.py", STUB_MCP)  # T7: inside the project (bound into the jail)
    m.NEG_CONTROL_SPEC = {"command": "/usr/bin/python3", "args": [str(pr / "rv3ctl.py")], "env": {}}
    v, d, _ = m.c6()
    check("RV3: a negative control that DOES answer initialize (instrument cannot discriminate) => C6 BLIND, not PASS", v == "BLIND" and d.get("negative_control_ok") is False); done(m)
    m = load(pr, home=td / "h0"); v, d, _ = m.c6()
    nc = d.get("negative_control") or {}
    check("RV3: the real negative control (a non-MCP command) started and gave no initialize answer", nc.get("started") is True and nc.get("initialize") is False and v == "PASS")
    ap = d["servers"]["lumen"].get("answer_procs") or []
    check("m4-1: each handshake records the answering process (pid + exe sha256)", bool(ap) and all(len(x.get("exe_sha256") or "") == 64 for x in ap)); done(m)
    m = load(REAL_ROOT, home=td / "h0"); m.sh(["sh", "-c", "true"]); last = m.CMD_LOG[-1]
    check("m4-1: every executed command records argv, cwd, rc and the sha256 of each binary it exec'd",
          last.get("argv") == ["sh", "-c", "true"] and last.get("cwd") == str(m.PROJ) and last.get("rc") == 0 and any(len(x or "") == 64 for x in (last.get("execs") or {}).values())); done(m)
    os.environ["CC_ALLOW_REAL_CLAUDE_VERSION"] = "1"  # T11: RV5 and m4-3 exercise C1 with a stand-in "real" claude
    # RV5: C1 rejects a --version that prints a version but exits non-zero
    m = load(REAL_ROOT, home=td / "h0"); m.REAL_CLAUDE = str(put(td / "rv5bin/claude", '#!/bin/sh\necho "1.2.3 (Claude Code)"; exit 1\n', mode=True))
    check("RV5: C1 with --version rc=1 (version printed) => FAIL", m.c1()[0] == "FAIL"); done(m)
    # m4-3: parent PATH with a native-dir entry before any other claude -> C1 BLIND (recorded), never an aborted run
    put(td / "m43/.claude-claude4/bin/claude", "#!/bin/sh\necho 9.9.9\n", mode=True)
    _p = os.environ["PATH"]; os.environ["PATH"] = f"{td / 'm43/.claude-claude4/bin'}:" + _p
    try:
        m = load(REAL_ROOT, home=td / "h0"); m.REAL_CLAUDE = str(good)  # a mutant dropping the check must never reach the real claude
        r = raises(lambda: m.c1())
        check("m4-3: a native-dir PATH entry ahead of any claude => C1 BLIND, never executed, run not aborted", r is None and m.c1()[0] == "BLIND"); done(m)
    finally:
        os.environ["PATH"] = _p
        os.environ.pop("CC_ALLOW_REAL_CLAUDE_VERSION", None)
    # kernel trace unavailable -> nothing is run (fail closed: D20 measurement would be blind)
    m = load(REAL_ROOT, home=td / "h0"); m.STRACE = None
    e = raises(lambda: m.sh(["true"]))
    check("kernel trace unavailable => sh() refuses to run anything (BLIND, fail closed)", e is not None and "BLIND" in e); done(m)

    # ==== R5 structural (round-5 review F5-3 / F5-4, reviewer mutants RH2..RH6, reviewer probes c1/c5/c7/c8 adopted).
    # The class: a child past its harness budget proves nothing, so EVERY sh() caller is BLIND on a timeout unless it
    # opts in to the sentinel (C8 only, which judges timeouts itself).  Two layers, both tested: sh() raises by default
    # (real jail, real timeout below), and every caller that judges rc also checks it (scripted sh, reviewer probes).
    TO = None

    def scripted(m, seq):
        """sh() replaced by a script of return values (the reviewer probes' pattern); records the calls."""
        calls = []

        def fake_sh(args, **kw):
            calls.append(list(map(str, args)))
            return seq[min(len(calls), len(seq)) - 1]
        m.sh = fake_sh
        return calls

    def verdict_of(fn):
        try:
            return fn()[0]
        except Exception as e:  # noqa: BLE001 - D20Blind by class name
            return f"BLIND(raised: {str(e)[:200]})" if type(e).__name__ == "D20Blind" else f"RAISED {type(e).__name__}: {str(e)[:120]}"

    # -- C1 (probe c1_timeout_probe.py / harness_probe.py): a timed-out --version or negative control is BLIND
    os.environ["CC_ALLOW_REAL_CLAUDE_VERSION"] = "1"
    try:
        fk = put(td / "r5c1/fakeclaude", "not a program\n")
        for label, seq, want in (
                ("--version TIMED OUT", None, "BLIND"),
                ("neg-control TIMED OUT (no output)", "neg", "BLIND"),
                ("control: --version answers, neg-control rc 2", "ok", "PASS")):
            m = load(REAL_ROOT, home=td / "h0")
            TO = (m.HARNESS_TIMEOUT_RC, "", f"\n{m.HARNESS_TIMEOUT_MARK} after 60s")
            m.REAL_CLAUDE = str(fk); m.PARENT_PATH_NATIVE_BEFORE_CLAUDE = []
            m.d20_resolve = lambda p, base=None, _f=str(fk): (_f, False)
            m.real_ids = lambda bound=False: None
            V = (0, "2.1.317 (Claude Code)\n", "")
            s = {None: [TO], "neg": [V, TO], "ok": [V, (2, "", "error: unknown option\n")]}[seq]
            scripted(m, s)
            got = verdict_of(m.c1)
            check(f"F5-3/RH3: C1 {label} => {want} (got {got})", got.startswith(want) and (want != "BLIND" or "D20-HARNESS-TIMEOUT" in got))
            done(m)
    finally:
        os.environ.pop("CC_ALLOW_REAL_CLAUDE_VERSION", None)

    # -- C5 guard probe (probe c5_timeout_probe.py, RH4): a timed-out guard probe is BLIND, never 'guard misbehaves'
    pg = td / "r5c5"
    gg = put(pg / "scripts/hooks/guard-destructive-paths.py", "import sys\nsys.exit(0)\n")
    for label, ret, want in (("guard probe TIMED OUT", "TO", "BLIND"), ("control: guard answers rc 2", (2, "", ""), "exits")):
        m = load(pg, home=td / "h0")
        r = (m.HARNESS_TIMEOUT_RC, "", f"\n{m.HARNESS_TIMEOUT_MARK} after 30s") if ret == "TO" else ret
        m.sh = lambda args, _r=r, **kw: _r
        try:
            ex = m._guard_exits(str(gg)); got = f"exits={ex}"
        except Exception as e:  # noqa: BLE001
            got = f"BLIND(raised: {str(e)[:200]})" if type(e).__name__ == "D20Blind" else f"RAISED {type(e).__name__}"
        check(f"RH4: C5 {label} => {want} (got {got[:120]})", got.startswith(want) and (want != "BLIND" or "D20-HARNESS-TIMEOUT" in got))
        done(m)

    # -- C7 label generator (probe c7_timeout_probe.py, RH2)
    p7 = td / "r5c7"
    put(p7 / "scripts/multitrack/gen_agent_label_defs.sh", "#!/bin/sh\nexit 0\n", mode=True)
    for label, ret, want in (("generator TIMED OUT (no output)", "TO", "BLIND"),
                             ("control: generator rc 0, both names, nothing written", (0, "T7-main-sonnet-low\nT7-main-sonnet-high\n", ""), "PASS")):
        m = load(p7, home=td / "h0")
        r = (m.HARNESS_TIMEOUT_RC, "", f"\n{m.HARNESS_TIMEOUT_MARK} after 60s") if ret == "TO" else ret
        m.sh = lambda args, _r=r, **kw: _r
        got = verdict_of(m.c7)
        check(f"RH2: C7 {label} => {want} (got {got})", got.startswith(want) and (want != "BLIND" or "D20-HARNESS-TIMEOUT" in got))
        done(m)

    # -- sh() itself (real jail, real timeout): BLIND by default; the sentinel only for an explicit opt-in (C8).
    #    Budgets are 5 s / 8 s, not 1 s / 2 s: on a loaded host (load ~40, measured 2026-12-09) the 1 s / 2 s
    #    budgets failed once in the mutation baseline (UNCONFIRMED cause: the jail start outran the budget).
    m = load(REAL_ROOT, home=td / "h0")
    e_def = raises(lambda: m.sh(["sleep", "60"], timeout=5))
    check(f"F5-3: sh() past its budget raises D20Blind with the HARNESS-TIMEOUT marker by default (real jail) (got {str(e_def)[:160]!r})",
          bool(e_def) and e_def.startswith("D20Blind") and "D20-HARNESS-TIMEOUT" in e_def)
    try:
        rc_opt = m.sh(["sleep", "60"], timeout=5, on_timeout="sentinel")[0]
    except Exception as e:  # noqa: BLE001
        rc_opt = f"RAISED {type(e).__name__}: {str(e)[:60]}"
    check(f"F5-3: sh(on_timeout='sentinel') returns the harness sentinel instead (got {rc_opt})", rc_opt == m.HARNESS_TIMEOUT_RC)
    try:
        m.sh(["true"], on_timeout="ignore"); bad_ok = False
    except ValueError:
        bad_ok = True
    except Exception:  # noqa: BLE001
        bad_ok = False
    check("F5-3: sh() refuses an unknown on_timeout mode (ValueError, nothing silently accepted)", bad_ok)
    check("RH6: _no_timeout keys on the sentinel, not on rc 124 (a child's own 124 is evidence)",
          raises(lambda: m._no_timeout(m.HARNESS_TIMEOUT_RC, "x")) is not None and m._no_timeout(124, "x") == 124)
    done(m)

    # -- C8 (probe c8_probe.py T1..T4, RH5): a genuine failure wins over timeouts; timeouts alone are BLIND
    SLOW = 'echo "PASS=7 FAIL=0"; sleep 120; exit 0'
    os.environ["CC_C8_SUITE_TIMEOUT_S"] = "8"
    try:
        for cid, bodies, want in (
                ("T1 all three suites outlive the budget (8 s)", [SLOW] * 3, "BLIND"),
                ("T2 all three suites genuinely exit 124", ['echo "PASS=7 FAIL=0"; exit 124'] * 3, "FAIL"),
                ("T3 one genuine failure (exit 1) + two timeouts", ['echo "PASS=6 FAIL=1"; exit 1', SLOW, SLOW], "FAIL"),
                ("T4 all pass", ['echo "PASS=7 FAIL=0"; exit 0'] * 3, "PASS")):
            pr = td / f"r5c8_{cid[:2]}"
            for t, b in zip(("test_guard_destructive_paths.sh", "test_guard_forbidden_commands.sh", "test_guard_track_branch_label.sh"), bodies):
                put(pr / f"scripts/hooks/{t}", "#!/bin/bash\n" + b + "\n", mode=True)
            m = load(pr, home=td / "h0")
            got = verdict_of(m.c8)
            check(f"RH5: C8 {cid} => {want} (got {got})", got == want)
            done(m)
    finally:
        os.environ.pop("CC_C8_SUITE_TIMEOUT_S", None)

    # -- F5-4: the C8 override is bounded; a huge or 5000-digit value never raises and never overflows a timeout
    m = load(REAL_ROOT, home=td / "h0")
    try:
        for val in ("1" + "0" * 30, "99999999999999999999", "9" * 5000, "86401", "4294967296"):
            os.environ["CC_C8_SUITE_TIMEOUT_S"] = val
            try:
                t = m._c8_timeout()
                ok = isinstance(t, int) and 0 < t <= m.C8_SUITE_TIMEOUT_MAX
                if ok:
                    subprocess.run(["true"], timeout=t, capture_output=True)  # OverflowError if t were unbounded
                tr = f"{t}"
            except Exception as e:  # noqa: BLE001
                ok, tr = False, f"raised {type(e).__name__}"
            check(f"F5-4: override of {len(val)} digits is bounded to <= C8_SUITE_TIMEOUT_MAX and usable (got {tr[:20]})", ok)
        os.environ["CC_C8_SUITE_TIMEOUT_S"] = "86400"
        check("F5-4: an override exactly at the maximum is honoured", m._c8_timeout() == 86400 == m.C8_SUITE_TIMEOUT_MAX)
        # F-7 (structural round 2): leading zeros never count toward the 9-digit cap (reviewer mutant Y2), and a value
        # whose LEADING ZEROS push it past Python's 4300-digit int() limit is still read (it raised ValueError)
        for val, want_t in (("0000000060", 60), ("0" * 12 + "7200", 7200), ("0" * 5000 + "60", 60), ("000", 3600),
                            ("0" * 20 + "86401", 86400)):
            os.environ["CC_C8_SUITE_TIMEOUT_S"] = val
            try:
                tr = m._c8_timeout()
            except Exception as e:  # noqa: BLE001
                tr = f"raised {type(e).__name__}"
            check(f"F-7: override with leading zeros ({len(val)} chars, value {val.lstrip('0')[:8] or '0'}) => {want_t} (got {str(tr)[:30]})",
                  tr == want_t)
    finally:
        os.environ.pop("CC_C8_SUITE_TIMEOUT_S", None)
    done(m)

    # -- pre-existing gap reported by the structural round-1 review: after _kill_jail, sh() drained the pipes with NO
    #    timeout, and _kill_jail's last wait could raise TimeoutExpired.  A stand-in process object whose pid is above
    #    pid_max (no such process can exist: nothing can be signalled) never exits and never closes its pipes.
    m = load(REAL_ROOT, home=td / "h0")
    pid_max = int(pathlib.Path("/proc/sys/kernel/pid_max").read_text().split()[0])
    ghost = pid_max + 1000
    try:
        os.getpgid(ghost)
        ghost_ok = False
    except ProcessLookupError:
        ghost_ok = True
    check(f"drain: control - pid {ghost} (> pid_max) names no process, so the stand-in can signal nothing", ghost_ok)

    class Stuck:
        pid = ghost
        returncode = None

        def poll(self):
            return None

        def wait(self, timeout=None):
            raise subprocess.TimeoutExpired("stuck", timeout)

        def communicate(self, input=None, timeout=None):
            if timeout is None:
                raise AssertionError("communicate() without a timeout would block forever")
            raise subprocess.TimeoutExpired("stuck", timeout)
    if ghost_ok:
        try:
            r_kill = m._kill_jail(Stuck(), grace=0.05)
        except Exception as e:  # noqa: BLE001
            r_kill = f"raised {type(e).__name__}"
        check(f"drain: _kill_jail on a process that never exits returns False, never raises (got {r_kill})", r_kill is False)
        t0 = time.monotonic()
        try:
            got = m._drain_after_kill(Stuck(), grace=0.05)
        except Exception as e:  # noqa: BLE001
            got = f"raised {type(e).__name__}: {str(e)[:60]}"
        el = time.monotonic() - t0
        check(f"drain: the post-kill drain is bounded and flags the stuck pipes (got {str(got)[:90]!r}, {el:.1f}s)",
              isinstance(got, tuple) and len(got) == 3 and got[0] == "" and got[2] is True
              and m.HARNESS_DRAIN_MARK in got[1] and el < 30)

        # structural round 3 (F-F / F-J; reviewer mutants RV8 and RV9): the drain is driven through the REAL sh().
        # Its collaborators that need a jail are replaced by recorders; Popen returns the stand-in.  Stuck pipes make
        # sh() raise D20Blind in BOTH on_timeout modes and record drain_timeout=True; a child that merely PRINTS the
        # marker on its stderr (Chatty) sets nothing and is not BLIND (the marker text is never parsed back).
        class Chatty(Stuck):
            returncode = 0

            def communicate(self, input=None, timeout=None):
                return "", f"{m.HARNESS_DRAIN_MARK}: printed by the child itself"

        class FakeL:
            argv, jail, tool_binds, fd = ["/nonexistent/launcher"], ["bwrap", "--"], [], -1

            def close(self):
                pass

        def drive(standin, mode):
            ents, saved = [], {}
            for k, v in {"guard": lambda *a, **k: None, "_verify": lambda *a, **k: None,
                         "_new_trace": lambda: pathlib.Path(tempfile.mkdtemp(dir=str(td))),
                         "launch_prefix": lambda *a, **k: FakeL(),
                         "_log": lambda *a, **k: ents.append(dict(k)) or ents[-1]}.items():
                saved[k] = getattr(m, k); setattr(m, k, v)
            real_popen = m.subprocess.Popen
            m.subprocess.Popen = lambda *a, **k: standin
            t0 = time.monotonic()
            try:
                try:
                    r = m.sh(["true"], timeout=0.05, on_timeout=mode)
                except Exception as e:  # noqa: BLE001
                    r = e
            finally:
                m.subprocess.Popen = real_popen
                for k, v in saved.items():
                    setattr(m, k, v)
            return r, (ents[-1] if ents else {}), time.monotonic() - t0
        for mode in ("blind", "sentinel"):
            r, ent, el = drive(Stuck(), mode)
            check(f"drain via sh(on_timeout={mode}): stuck pipes raise D20Blind naming the drain and record "
                  f"drain_timeout=True (RV8/RV9; got {type(r).__name__}: {str(r)[:70]!r}, ent={ent.get('drain_timeout')}, {el:.1f}s)",
                  isinstance(r, m.D20Blind) and m.HARNESS_DRAIN_MARK in str(r) and ent.get("drain_timeout") is True
                  and el < 60)
        r, ent, _ = drive(Chatty(), "blind")
        check(f"drain via sh(): a child printing the drain marker itself sets nothing (F-F; got {str(r)[:60]!r}, "
              f"ent={ent.get('drain_timeout')})", isinstance(r, tuple) and ent.get("drain_timeout") is False)
    done(m)

    # ---- M5: determinism check is real
    m = load(REAL_ROOT, home=td / "h0", n="3")
    seq = iter(range(10))
    v, why, _ = m.run_one(lambda: ("PASS", {}, f"x{next(seq)}"))
    check("M5: (N=3) output hash changing between iterations => FAIL non-deterministic", v == "FAIL" and "non-deterministic" in why)
    flip = iter(["PASS", "FAIL", "PASS"])
    v, why, _ = m.run_one(lambda: (next(flip), {}, "same"))
    check("M5: (N=3) verdict changing between iterations => FAIL", v == "FAIL")
    v, why, _ = m.run_one(lambda: ("PASS", {}, "same"))
    check("M5 golden-good: stable => PASS", v == "PASS" and not why)
    done(m)

if SAVED_AMB is None:
    os.environ.pop("CLAUDE_CONFIG_DIR", None)
else:
    os.environ["CLAUDE_CONFIG_DIR"] = SAVED_AMB
if REAL_HOME:
    os.environ["HOME"] = REAL_HOME
print(f"SELFTEST: pass={PASSED} fail={len(fails)}")
sys.exit(1 if fails else 0)
