#!/usr/bin/env python3
"""Self-test of live_claude_matrix.py (gate-logic test, §11.4.289(C)(2)): golden-good + golden-bad fixtures and
paired mutations for every verdict path.  No model calls; never touches a real native alias dir (the only native-looking
values used are synthetic paths that do not exist).  Fixtures here prove the HARNESS decides correctly; they are not
evidence that Claude Code works (that is the live run).

Hermetic w.r.t. the ambient CLAUDE_CONFIG_DIR: the D20 channel checks run under THREE ambient values (native, provider-like,
unset) set by this test itself, so the result does not depend on the session that runs it (IR2-1)."""
import importlib.util, json, os, pathlib, shutil, stat, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
REAL_ROOT = HERE.parents[1]
GUARD_SRC = REAL_ROOT / "scripts/hooks/guard-destructive-paths.py"
fails: list[str] = []
SYN_NATIVE = "/nonexistent/synthetic/.claude-claude5"
AMBIENTS = (("native", SYN_NATIVE), ("provider", "/nonexistent/synthetic/.claude-prov-chutes"), ("unset", None))


def check(name, cond):
    print(("PASS" if cond else "FAIL"), name)
    if not cond:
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
    except SystemExit as e:
        return f"channel=" in str(e) and channel in str(e).split("channel=")[1].split(":")[0].split(",")
    return False


REAL_HOME = os.environ.get("HOME")
SAVED_AMB = os.environ.get("CLAUDE_CONFIG_DIR")
STUB_MCP = '''import json,sys
for ln in sys.stdin:
    o=json.loads(ln)
    if o.get("method")=="initialize": print(json.dumps({"jsonrpc":"2.0","id":o["id"],"result":{"protocolVersion":"2024-11-05","capabilities":{},"serverInfo":{"name":"stub","version":"0"}}}),flush=True)
    elif o.get("method")=="tools/list": print(json.dumps({"jsonrpc":"2.0","id":o["id"],"result":{"tools":[{"name":"t1"}]}}),flush=True)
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
        except SystemExit:
            check(f"{t} sh() refuses an explicit native env", True)
        try:
            m.sh(["claude2", "--version"]); check(f"{t} sh() refuses a native command name", False)
        except SystemExit:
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
        rc, out, _ = m2.sh(["sh", "-c", "env"])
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
    except SystemExit as e:
        check("IR2-3: sh() with the shim NOT first on PATH is refused (channel=path)", "path" in str(e).split("channel=")[1].split(":")[0].split(","))
    realish = put(td / "realbin/claude", "#!/bin/sh\necho 1.2.3\n", mode=True)
    try:
        m.sh(["true"], env={**m.child_env(), "PATH": f"{td / 'realbin'}:{m.child_env()['PATH']}"}); check("IR2-3: a real `claude` ahead of the shim on PATH is refused", False)
    except SystemExit:
        check("IR2-3: a real `claude` ahead of the shim on PATH is refused", True)

    # ---- shim measures attempts; refusals are measured (m-5); the real-claude counter measures (RM11)
    before = m.touch_snapshot()
    tryit = put(td / "tryit.sh", "#!/bin/sh\nclaude1 --version\nclaude -p x\n", mode=True)
    rc, _, _ = m.sh(["sh", str(tryit)])
    after = m.touch_snapshot()
    check("measured native_touch: shim counts a claude1 attempt and a claude attempt", after["shim_native_alias_attempts"] - before["shim_native_alias_attempts"] == 1 and after["shim_claude_attempts"] - before["shim_claude_attempts"] == 1)
    b0 = m.touch_snapshot()
    try:
        m.sh(["claude3", "--version"])
    except SystemExit:
        pass
    b1 = m.touch_snapshot()
    check("m-5: a refused native command is MEASURED (cmds_naming_native +1, executed_naming_native +0, refused +1)",
          b1["cmds_naming_native"] - b0["cmds_naming_native"] == 1 and b1["executed_naming_native"] == b0["executed_naming_native"] and b1["refused_attempts"] - b0["refused_attempts"] == 1)
    check("model-call tests are SKIP needs_operator_approval", all(f()[0] == "SKIP(needs_operator_approval)" for f in (m.c2, m.c3, m.c4)))
    done(m)

    # ---- C1 + real-claude counter.  A fake claude is the "real" one; --version runs, any other argv is refused (model_call)
    fake = put(td / "fakebin/claude", "#!/bin/sh\necho 9.9.9\n", mode=True)
    m = load(REAL_ROOT, home=td / "h0"); m.REAL_CLAUDE = str(fake)
    check("M7: C1 negative control failing => BLIND (not PASS)", m.c1()[0] == "BLIND")
    good = put(td / "goodbin/claude", '#!/bin/sh\ncase "$1" in --version) echo "1.2.3 (Claude Code)";; *) echo "error: unknown option" >&2; exit 1;; esac\n', mode=True)
    m.REAL_CLAUDE = str(good)
    s0 = m.touch_snapshot()
    check("C1 golden-good fake claude => PASS", m.c1()[0] == "PASS")
    s1 = m.touch_snapshot()
    check("RM11: real-claude executions are MEASURED (C1 ran it twice, none beyond --version)", s1["real_claude_runs"] - s0["real_claude_runs"] == 2 and s1["real_claude_runs_beyond_version"] == 0)
    try:
        m.sh([str(good), "-p", "x"]); check("D20/model-call: the real claude with -p is refused", False)
    except SystemExit as e:
        check("D20/model-call: the real claude with -p is refused", "model_call" in str(e))
    s2 = m.touch_snapshot()
    check("model_call refusal is measured and never executed", s2["refused_channel_model_call"] == 1 and s2["real_claude_runs"] == s1["real_claude_runs"])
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
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("C6 golden-good: all required servers declared + answer initialize + tools/list => PASS", v == "PASS" and all(d["servers"][s]["tools"] == ["t1"] for s in REQ)); done(m)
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
    check("lumen: LUMEN_BIN resolved from a NON-native dir (newest of .claude/.claude-shared/.claude-prov-x), never the native one", lb is not None and ".claude-claude5" not in lb and lb.endswith("1.10.0/bin/lumen-linux-amd64"))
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
sys.exit(1 if fails else 0)
