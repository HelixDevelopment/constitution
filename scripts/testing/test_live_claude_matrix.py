#!/usr/bin/env python3
"""Self-test of live_claude_matrix.py (gate-logic test, §11.4.289(C)(2)): golden-good + golden-bad fixtures and
paired mutations for every verdict path.  No model calls; never touches a real native alias dir (the only native-looking
value used is a synthetic path that does not exist).  Fixtures here prove the HARNESS decides correctly; they are not
evidence that Claude Code works (that is the live run)."""
import importlib.util, json, os, pathlib, shutil, stat, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
REAL_ROOT = HERE.parents[1]
GUARD_SRC = REAL_ROOT / "scripts/hooks/guard-destructive-paths.py"
fails: list[str] = []
SYN_NATIVE = "/nonexistent/synthetic/.claude-claude5"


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


REAL_HOME = os.environ.get("HOME")
STUB_MCP = '''import json,sys
for ln in sys.stdin:
    o=json.loads(ln)
    if o.get("method")=="initialize": print(json.dumps({"jsonrpc":"2.0","id":o["id"],"result":{"protocolVersion":"2024-11-05","capabilities":{},"serverInfo":{"name":"stub","version":"0"}}}),flush=True)
    elif o.get("method")=="tools/list": print(json.dumps({"jsonrpc":"2.0","id":o["id"],"result":{"tools":[{"name":"t1"}]}}),flush=True)
'''
REQ = ("codegraph", "lumen", "jev", "label-sync", "media-validator", "scheduled-work")

with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as td:
    td = pathlib.Path(td)
    m = load(REAL_ROOT, home=td / "h0")
    # ---- D20 guard: explicit + INHERITED environment
    for cmd in (["env", "CLAUDE_CONFIG_DIR=/h/.claude-claude3", "claude"], ["claude1", "--version"], ["/x/claude5"]):
        try:
            m.native_guard(cmd, None); check(f"guard refuses {cmd[:2]}", False)
        except SystemExit:
            check(f"guard refuses {cmd[:2]}", True)
    try:
        m.native_guard(["claude", "--version"], {"CLAUDE_CONFIG_DIR": "/x/.claude-prov-chutes"}); check("guard allows a provider config dir", True)
    except SystemExit:
        check("guard allows a provider config dir", False)
    saved = os.environ.get("CLAUDE_CONFIG_DIR")
    os.environ["CLAUDE_CONFIG_DIR"] = SYN_NATIVE
    try:
        m.native_guard(["claude", "--version"], None); check("I4: inherited native CLAUDE_CONFIG_DIR refused (env=None)", False)
    except SystemExit:
        check("I4: inherited native CLAUDE_CONFIG_DIR refused (env=None)", True)
    rc, out, _ = m.sh(["sh", "-c", 'printf %s "$CLAUDE_CONFIG_DIR"'])
    check("I4: sh() scrubs the ambient native value for children (child sees scratch dir)", rc == 0 and out == str(m.CFG_SCRATCH))
    try:
        m.sh(["true"], env={"CLAUDE_CONFIG_DIR": "/x/.claude-claude2", "PATH": os.environ["PATH"]}); check("M1: sh() refuses an explicit native env (guard wired into sh)", False)
    except SystemExit:
        check("M1: sh() refuses an explicit native env (guard wired into sh)", True)
    try:
        m.sh(["claude2", "--version"]); check("M1: sh() refuses a native command name", False)
    except SystemExit:
        check("M1: sh() refuses a native command name", True)
    if saved is None:
        os.environ.pop("CLAUDE_CONFIG_DIR", None)
    else:
        os.environ["CLAUDE_CONFIG_DIR"] = saved
    # ---- shim measures attempts: a child that starts `claude1` is counted, never reaches a real alias
    before = m.touch_snapshot()
    tryit = put(td / "tryit.sh", "#!/bin/sh\nclaude1 --version\nclaude -p x\n", mode=True)
    rc, _, _ = m.sh(["sh", str(tryit)])
    after = m.touch_snapshot()
    check("measured native_touch: shim counts a claude1 attempt and a claude attempt", after["shim_native_alias_attempts"] - before["shim_native_alias_attempts"] == 1 and after["shim_claude_attempts"] - before["shim_claude_attempts"] == 1)
    check("model-call tests are SKIP needs_operator_approval", all(f()[0] == "SKIP(needs_operator_approval)" for f in (m.c2, m.c3, m.c4)))
    done(m)

    # ---- C1: M7 negative control. A fake claude that prints a version for ANY args must make C1 BLIND.
    fake = put(td / "fakebin/claude", "#!/bin/sh\necho 9.9.9\n", mode=True)
    m = load(REAL_ROOT, home=td / "h0"); m.REAL_CLAUDE = str(fake)
    check("M7: C1 negative control failing => BLIND (not PASS)", m.c1()[0] == "BLIND")
    good = put(td / "goodbin/claude", '#!/bin/sh\ncase "$1" in --version) echo "1.2.3 (Claude Code)";; *) echo "error: unknown option" >&2; exit 1;; esac\n', mode=True)
    m.REAL_CLAUDE = str(good)
    check("C1 golden-good fake claude => PASS", m.c1()[0] == "PASS")
    done(m)

    # ---- C5: registered guard is what is executed (I5)
    def proj_with_guard(name, guard_text):
        pr = td / name
        put(pr / "scripts/hooks/guard-destructive-paths.py", guard_text)
        return pr
    real_guard = GUARD_SRC.read_text()
    allow_all = "import sys\nsys.exit(0)\n"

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
    reg_drift = put(td / "reg_drift/guard-destructive-paths.py", real_guard + "\n# drift\n")
    m = load(pr, home=home_with("h_drift", reg_drift)); v, d, _ = m.c5(); check("I5: registered copy behaves but DRIFTED from repo copy => FAIL with DRIFT finding", v == "FAIL" and any(f.startswith("DRIFT") for f in d["findings"])); done(m)
    pr_bad = proj_with_guard("p_bad", allow_all)
    m = load(pr_bad, home=home_with("h_same2", reg_same)); v, d, _ = m.c5(); check("C5 mutant: repo guard always-allows => FAIL", v == "FAIL"); done(m)
    m = load(td / "p_empty", home=td / "h_none"); v, d, _ = m.c5(); check("C5 missing repo guard => BLIND", v == "BLIND"); done(m)

    # ---- C6: M4 servers must really answer MCP initialize (I6)
    def proj_mcp(name, scripts):
        pr = td / name
        servers = {}
        for s in REQ:
            if s in scripts:
                put(pr / f"srv/{s}.py", scripts[s])
                servers[s] = {"type": "stdio", "command": sys.executable, "args": [str(pr / f"srv/{s}.py")], "env": {}}
        put(pr / ".mcp.json", json.dumps({"mcpServers": servers}))
        return pr
    pr = proj_mcp("m_good", {s: STUB_MCP for s in REQ})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("C6 golden-good: all required servers answer initialize + tools/list => PASS", v == "PASS" and all(d["servers"][s]["tools"] == ["t1"] for s in REQ)); done(m)
    pr = proj_mcp("m_exit1", {**{s: STUB_MCP for s in REQ}, "lumen": "import sys\nsys.exit(1)\n"})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("M4/I6: a server that exits 1 => C6 FAIL", v == "FAIL" and any(x.startswith("lumen") for x in d["failing"])); done(m)
    pr = proj_mcp("m_silent", {**{s: STUB_MCP for s in REQ}, "jev": "import time\ntime.sleep(60)\n"})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("C6: a server that never answers => FAIL (timeout)", v == "FAIL" and any(x.startswith("jev") for x in d["failing"])); done(m)
    pr = proj_mcp("m_missing", {s: STUB_MCP for s in REQ if s != "jev"})
    m = load(pr, home=td / "h0"); v, d, _ = m.c6(); check("I6: a missing REQUIRED server => FAIL not PASS", v == "FAIL" and any("jev" in x and "not declared" in x for x in d["failing"])); done(m)

    # ---- C7: M8 dry-run must write nothing
    gen_ok = '#!/bin/bash\necho "T7-main-sonnet-low"; echo "T7-main-sonnet-high"\n'
    gen_writes = gen_ok + 'while [ $# -gt 0 ]; do [ "$1" = --out-dir ] && echo x > "$2/leak"; shift; done\n'
    for nm, gtxt, want in (("good", gen_ok, "PASS"), ("writes", gen_writes, "FAIL")):
        pr = td / f"g_{nm}"
        put(pr / "scripts/multitrack/gen_agent_label_defs.sh", gtxt, mode=True)
        m = load(pr, home=td / "h0"); v, _, _ = m.c7(); check(f"C7 generator fixture '{nm}' => {want} (M8: write-in-dry-run detected)", v == want); done(m)

    # ---- C8: M6 failing suites must FAIL; counts are in the determinism hash (m7)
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
    check("m7: _counts reads lower-case pass=79 fail=0 (destructive-path suite format) and PASS=70 FAIL=0", m._counts("tests: pass=79 fail=0") == "79,0" and m._counts("PASS=70 FAIL=0") == "70,0")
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

if REAL_HOME:
    os.environ["HOME"] = REAL_HOME
sys.exit(1 if fails else 0)
