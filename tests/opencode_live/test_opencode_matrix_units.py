#!/usr/bin/env python3
"""Hermetic unit tests for scripts/testing/opencode_live_matrix.py (structural re-scope, finding classes A/B/C).

Run: python3 -I tests/opencode_live/test_opencode_matrix_units.py [DRIVER]   (DRIVER defaults to the in-tree driver; OCM_DRV overrides)
Prints one PASS/FAIL line per check and `passed=N failed=M`; exit 0 only when failed == 0.

Zero model calls, zero network, the real opencode binary is NEVER executed (it is only read as bytes when present).
Class A: every input that redirects the binary's target (HOME, XDG_*_HOME, binary-honoured OPENCODE_*, project config
         reachable from the working directory, OC_* target knobs) makes live_evidence false and is named.
Class B: protocol responses are parsed (JSON / SSE event stream read event by event), never substring-matched or read once.
Class C: every spawned process carries a per-iteration token; cleanup finds survivors by that token (a double-forked
         child included), re-checks start time before every signal, never signals pid <= 1 or itself.
Processes spawned here are our own short `sleep` / python children; the cleanup under test only signals processes
that carry the random token this file generated.
"""
from __future__ import annotations
import importlib.util, io, json, os, pathlib, pwd, signal, subprocess, sys, tempfile, time

HERE = pathlib.Path(__file__).resolve().parent
DRV = pathlib.Path(os.environ.get("OCM_DRV") or (sys.argv[1] if len(sys.argv) > 1 else HERE.parents[1] / "scripts/testing/opencode_live_matrix.py"))
RESULTS: list = []


def check(name, cond):
    RESULTS.append((name, bool(cond)))
    print(("PASS " if cond else "FAIL ") + name)


def guarded(name, fn):
    """A crash or a missing function is a FAIL of that check (so a RED run reports per-check, never one traceback)."""
    try:
        check(name, fn())
    except Exception as e:                                   # noqa: BLE001 - every exception is a failed check
        check(f"{name} [{type(e).__name__}: {str(e)[:80]}]", False)


FIXHOME = tempfile.mkdtemp(prefix="ocu-home.")              # every load points the driver at an EMPTY fixture home: the operator's
                                                             # ~/.config is never read by these tests


def load(env: dict | None = None):
    for k in [k for k in os.environ if k.startswith("OC_")]:
        del os.environ[k]
    os.environ.update({"OC_HOME": FIXHOME, **(env or {})})
    spec = importlib.util.spec_from_file_location("ocm_driver", DRV)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


REAL_HOME = pwd.getpwuid(os.getuid()).pw_dir
D = load()
HONOURED = {"OPENCODE_CONFIG", "OPENCODE_CONFIG_CONTENT", "OPENCODE_CONFIG_DIR", "OPENCODE_DB", "OPENCODE_SIMULATE", "OPENCODE_TEST_HOME",
            "OPENCODE_MODELS_URL", "OPENCODE_DISABLE_PROJECT_CONFIG", "OPENCODE_PASSWORD"}
BASE_ENV = {"HOME": REAL_HOME, "PATH": "/usr/bin:/bin"}

# ======================= class A: target redirects =======================
guarded("A_clean_env_no_redirect", lambda: D.target_redirects_env(dict(BASE_ENV), REAL_HOME, HONOURED) == [])
guarded("A_home_redirect", lambda: D.target_redirects_env(dict(BASE_ENV, HOME="/tmp/fakehome"), REAL_HOME, HONOURED) == ["HOME"])
guarded("A_home_unset_redirect", lambda: D.target_redirects_env({"PATH": "/bin"}, REAL_HOME, HONOURED) == ["HOME"])
guarded("A_home_trailing_slash_same", lambda: D.target_redirects_env(dict(BASE_ENV, HOME=REAL_HOME + "/"), REAL_HOME, HONOURED) == [])
for x, d in (("XDG_CONFIG_HOME", ".config"), ("XDG_DATA_HOME", ".local/share"), ("XDG_CACHE_HOME", ".cache"), ("XDG_STATE_HOME", ".local/state")):
    guarded(f"A_{x}_custom_redirect", lambda x=x: D.target_redirects_env(dict(BASE_ENV, **{x: "/tmp/xdg"}), REAL_HOME, HONOURED) == [x])
    guarded(f"A_{x}_default_not_redirect", lambda x=x, d=d: D.target_redirects_env(dict(BASE_ENV, **{x: os.path.join(REAL_HOME, d)}), REAL_HOME, HONOURED) == [])
for n in sorted(HONOURED):                                     # one check per honoured member (the R5-I1 class, all members)
    guarded(f"A_member_{n}_redirect", lambda n=n: D.target_redirects_env(dict(BASE_ENV, **{n: "x"}), REAL_HOME, HONOURED) == [n])
guarded("A_unhonoured_opencode_var_not_redirect", lambda: D.target_redirects_env(dict(BASE_ENV, OPENCODE_AGENT_SKILLS_X="1"), REAL_HOME, HONOURED) == [])
guarded("A_empty_honoured_set_is_failclosed", lambda: D.target_redirects_env(dict(BASE_ENV, OPENCODE_ANYTHING="1"), REAL_HOME, None) == ["OPENCODE_ANYTHING"])


def _enum_fixture():
    with tempfile.TemporaryDirectory(prefix="ocu.") as d:
        good = pathlib.Path(d) / "good"; good.write_bytes(b"\0junk OPENCODE_CONFIG\0OPENCODE_DB=\0process.env.OPENCODE_SIMULATE\0OPENCODE_\0")
        bad = pathlib.Path(d) / "bad"; bad.write_bytes(b"\0#!/bin/sh\necho stub\n")
        g, b = D.honoured_env_names(good), D.honoured_env_names(bad)
        return g == {"OPENCODE_CONFIG", "OPENCODE_DB", "OPENCODE_SIMULATE"} and b is None
guarded("A_enumeration_from_bytes_with_needles", _enum_fixture)
real_bin = pathlib.Path(REAL_HOME) / ".opencode/bin/opencode"
if real_bin.exists():                                          # read-only bytes scan of the installed binary, never executed
    guarded("A_real_binary_enumeration_contains_config_family",
            lambda: {"OPENCODE_CONFIG", "OPENCODE_CONFIG_CONTENT", "OPENCODE_CONFIG_DIR"} <= (D.honoured_env_names(real_bin) or set()))
else:
    print("SKIP A_real_binary_enumeration (binary absent: hardware_not_present-class, no PASS recorded)")


def _cwd_configs():
    with tempfile.TemporaryDirectory(prefix="ocu.") as d:
        p = pathlib.Path(d)
        (p / "a/b/c").mkdir(parents=True)
        none = D.cwd_project_configs(p / "a/b/c")
        (p / "a/opencode.json").write_text("{}")
        one = D.cwd_project_configs(p / "a/b/c")
        (p / "a/b/.opencode").mkdir()
        two = D.cwd_project_configs(p / "a/b/c")
        (p / "a/b/c/opencode.jsonc").write_text("{}")
        three = D.cwd_project_configs(p / "a/b/c")
        return none == [] and one == [str(p / "a/opencode.json")] and len(two) == 2 and str(p / "a/b/.opencode") in two and len(three) == 3
guarded("A_cwd_project_config_ancestors", _cwd_configs)


def _ctx_home():
    m = load()
    c = m.run_context(environ=dict(os.environ, HOME="/tmp/ocu-fake-home"))   # a constructed dict: no environment is changed
    return c["live_evidence"] is False and "HOME" in c["target_redirects"]
guarded("A_run_context_home_not_live", _ctx_home)


def _ctx_opencode_config():
    m = load()
    c = m.run_context(honoured=HONOURED, environ=dict(os.environ, OPENCODE_CONFIG="/tmp/ocu.json"))
    return c["live_evidence"] is False and "OPENCODE_CONFIG" in c["target_redirects"] and "/tmp/ocu.json" not in json.dumps(c)
guarded("A_run_context_opencode_config_not_live_value_not_recorded", _ctx_opencode_config)


def _ctx_cwd():
    with tempfile.TemporaryDirectory(prefix="ocu.") as d:
        (pathlib.Path(d) / "opencode.json").write_text("{}")
        m = load()
        c = m.run_context(honoured=HONOURED, work_dir=pathlib.Path(d))
        return c["live_evidence"] is False and "CWD_PROJECT_CONFIG" in c["target_redirects"] and c["cwd_project_configs"]
guarded("A_run_context_cwd_config_not_live", _ctx_cwd)


def _ctx_live_default():
    with tempfile.TemporaryDirectory(prefix="ocu.") as d:
        m = load()
        env = {k: v for k, v in os.environ.items() if not k.startswith(("OC_", "OPENCODE_", "XDG_"))}
        env["HOME"] = REAL_HOME
        c = m.run_context(honoured=HONOURED, environ=env, work_dir=pathlib.Path(d))
        return c["live_evidence"] is True and c["target_redirects"] == []
guarded("A_run_context_default_target_is_live", _ctx_live_default)


def _ctx_oc_knob():
    m = load()
    c = m.run_context(honoured=HONOURED)
    return c["live_evidence"] is False and "OC_HOME" in c["target_redirects"]
guarded("A_run_context_oc_knob_still_redirect", _ctx_oc_knob)


def _ctx_enum_blind():
    m = load()
    c = m.run_context(honoured=None)
    return c["live_evidence"] is False and "ENV_ENUMERATION_BLIND" in c["target_redirects"]
guarded("A_run_context_enumeration_blind_not_live", _ctx_enum_blind)


def _cmdline_creds():
    cfg = {"mcp": {"pg": {"type": "local", "command": ["npx", "server-postgres", "postgresql://u:SECRETVALUE@h:5432/db"]},
                   "ok": {"type": "local", "command": ["python3", "x.py"]},
                   "pw": {"type": "local", "command": ["tool", "--password", "SECRETVALUE"]},
                   "env": {"type": "local", "command": ["tool"], "environment": {"PGPASSWORD": "SECRETVALUE"}},
                   "rem": {"type": "remote", "url": "https://h/sse"}}}
    names = D.cmdline_credential_servers(cfg)
    return names == ["pg", "pw"] and "SECRETVALUE" not in json.dumps(names)
guarded("A_cmdline_credential_servers_names_only", _cmdline_creds)

# ======================= class B: protocol responses parsed, not substring-matched =======================
INIT = {"jsonrpc": "2.0", "id": 1, "result": {"protocolVersion": "2025-06-18", "capabilities": {}}}


def sse(*events):
    return io.BytesIO("".join(events).encode())


guarded("B_json_body_result_pass", lambda: D.initialize_message("application/json", io.BytesIO(json.dumps(INIT).encode()), time.time() + 5)[0] is not None)
guarded("B_json_error_with_words_fail", lambda: D.initialize_message(
    "application/json", io.BytesIO(b'{"jsonrpc":"2.0","id":1,"error":{"code":-1,"message":"no \\"result\\" with \\"protocolVersion\\""}}'), time.time() + 5)[0] is None)
guarded("B_json_result_without_protocolversion_fail", lambda: D.initialize_message(
    "application/json", io.BytesIO(b'{"jsonrpc":"2.0","id":1,"result":{}}'), time.time() + 5)[0] is None)
guarded("B_json_wrong_id_fail", lambda: D.initialize_message(
    "application/json", io.BytesIO(json.dumps(dict(INIT, id=2)).encode()), time.time() + 5)[0] is None)
guarded("B_sse_priming_then_result_pass", lambda: D.initialize_message(
    "text/event-stream", sse("id: 0\ndata:\n\n", f"id: 1\nevent: message\ndata: {json.dumps(INIT)}\n\n"), time.time() + 5)[0] is not None)
guarded("B_sse_notification_then_result_pass", lambda: D.initialize_message(
    "text/event-stream", sse('data: {"jsonrpc":"2.0","method":"notifications/message","params":{}}\n\n', f"data: {json.dumps(INIT)}\n\n"), time.time() + 5)[0] is not None)
guarded("B_sse_multiline_data_pass", lambda: D.initialize_message(
    "text/event-stream", sse('data: {"jsonrpc":"2.0","id":1,\ndata: "result":{"protocolVersion":"x"}}\n\n'), time.time() + 5)[0] is not None)
guarded("B_sse_only_priming_fail", lambda: D.initialize_message("text/event-stream", sse("id: 0\ndata:\n\n"), time.time() + 5)[0] is None)


class _StallAfter:
    """A response body that yields its bytes, then blocks like an open socket: every further read raises TimeoutError."""
    def __init__(self, data: bytes):
        self.b = io.BytesIO(data)

    def readline(self, *a):
        line = self.b.readline(*a)
        if not line:
            raise TimeoutError("timed out")
        return line

    def read(self, *a):
        raise TimeoutError("timed out")


def _stall_is_a_finding(ctype, body):
    """The server ANSWERED (headers, maybe a priming event) and then held the body: no exception escapes, the result is None
    and the stats record the read timeout (so the caller reports FAIL 'no initialize result', never 'no http response')."""
    msg, st = D.initialize_message(ctype, _StallAfter(body), time.time() + 5)
    return msg is None and st.get("read_timeout") is True


guarded("B_sse_stall_after_priming_no_exception", lambda: _stall_is_a_finding("text/event-stream", b"id: 0\ndata:\n\n"))
guarded("B_json_stall_no_exception", lambda: _stall_is_a_finding("application/json", b""))
guarded("B_sse_error_fail", lambda: D.initialize_message(
    "text/event-stream", sse('data: {"jsonrpc":"2.0","id":1,"error":{"code":1,"message":"\\"result\\""}}\n\n'), time.time() + 5)[0] is None)
guarded("B_classify_streamable_needs_message", lambda: D.classify_streamable(200, "application/json", None)[0] == D.FAIL
        and D.classify_streamable(200, "application/json", INIT)[0] == D.PASS and D.classify_streamable(200, "text/html", INIT)[0] == D.FAIL
        and D.classify_streamable(500, "application/json", INIT)[0] == D.FAIL)
guarded("B_media_type", lambda: D.media_type("Text/Event-Stream; charset=utf-8") == "text/event-stream" and D.media_type(None) == "")
# a media type that merely CONTAINS "json" is not JSON (m5-1 class: no substring decisions); +json suffix types are
guarded("B_json_media_exact", lambda: D.is_json_media("application/json; charset=utf-8") and D.is_json_media("application/problem+json")
        and not D.is_json_media("text/x-not-json") and not D.is_json_media("application/jsonlines") and not D.is_json_media("text/html"))
guarded("B_sse_ctype_exact", lambda: D.classify_sse(200, "text/event-stream")[0] == D.PASS and D.classify_sse(200, "text/plain; x=text/event-stream")[0] == D.FAIL)
guarded("B_api_parsed_json", lambda: D.classify_api(401, "application/json", '{"_tag":"UnauthorizedError"}')
        and not D.classify_api(401, "application/json", '<html>"_tag"</html>') and not D.classify_api(401, "application/json", '{"x":"\\"_tag\\""}')
        and not D.classify_api(401, "text/html", '{"_tag":"U"}'))
guarded("B_acp_result_not_dict_no_crash", lambda: D.parse_acp('{"id":1,"result":"x"}\n{"id":1,"result":{"protocolVersion":1,"agentInfo":{"name":"OpenCode"}}}') is True
        and D.parse_acp('{"id":1,"result":[1]}') is False)

# ======================= OC-02 stability key carries server names (m5-7) =======================
guarded("S_state_key_flapping_pair_differs", lambda: D.state_key("✓ a connected\n✗ b failed") != D.state_key("✗ a failed\n✓ b connected"))

# ======================= class C: process lifetime by token =======================
DOUBLE_FORK = r"""
import os, sys, time
if os.fork() == 0:
    os.setsid()
    if os.fork() == 0:
        time.sleep(60); os._exit(0)
    os._exit(0)
time.sleep(60)
"""


def _alive(pid, st):
    t = D.proc_table(pathlib.Path("/proc"))
    return pid in t and t[pid][1] == st


def _double_fork():
    tok = D.new_run_token()
    p = subprocess.Popen([sys.executable, "-I", "-c", DOUBLE_FORK], env=D.child_env(), start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1.0)
    seen = D.token_procs(tok)                                   # the leader and the detached grandchild both carry the token
    D.kill_own(p)
    after_group = D.token_procs(tok)                            # the detached grandchild escaped the group kill
    res = D.sweep(tok)
    left = D.token_procs(tok)
    return len(seen) >= 2 and p.pid in seen and len(after_group) >= 1 and res["remaining"] == 0 and res["found"] >= 1 and left == {}
guarded("C_double_fork_found_by_token_and_reaped", _double_fork)


def _token_positive_and_negative():
    tok = D.new_run_token()
    p = subprocess.Popen(["sleep", "30"], env=D.child_env(), start_new_session=True)
    q = subprocess.Popen(["sleep", "30"], env=dict(os.environ), start_new_session=True)   # no token: must never be found or signalled
    try:
        time.sleep(0.3)
        found = D.token_procs(tok)
        D.sweep(tok)
        q_alive = q.poll() is None
        return p.pid in found and q.pid not in found and q_alive and p.wait(5) is not None
    finally:
        for c in (p, q):
            if c.poll() is None:
                c.kill(); c.wait(5)
guarded("C_token_scan_positive_and_negative_control", _token_positive_and_negative)


def _starttime_guard():
    tok = D.new_run_token()
    sent = []
    fake = {12345: "999"}
    r = D.sweep(tok, scan=lambda t: dict(fake), starttime=lambda pid: "1000", kill=lambda pid, sig: sent.append((pid, sig)), settle=0)
    r2 = D.sweep(tok, scan=lambda t: {1: "5", os.getpid(): "5"}, starttime=lambda pid: "5", kill=lambda pid, sig: sent.append((pid, sig)), settle=0)
    return sent == [] and r["skipped_reused"] == 1 and r2["skipped_guard"] == 2
guarded("C_starttime_and_pid_guards", _starttime_guard)


def _sweep_reports_remaining():
    tok = D.new_run_token()
    r = D.sweep(tok, scan=lambda t: {777777: "1"}, starttime=lambda pid: "1", kill=lambda pid, sig: None, settle=0)
    return r["remaining"] == 1
guarded("C_sweep_reports_unkillable_remaining", _sweep_reports_remaining)


def _run_timeout_kills_group():
    tok = D.new_run_token()
    code = "import subprocess,sys,time; subprocess.Popen(['sleep','60']); time.sleep(60)"
    t0 = time.time()
    rc, out, err = D.run([sys.executable, "-I", "-c", code], timeout=1)
    time.sleep(0.3)
    left = D.token_procs(tok)
    return rc is None and time.time() - t0 < 15 and left == {}
guarded("C_run_timeout_kills_whole_group", _run_timeout_kills_group)

guarded("C_child_env_has_token_and_home", lambda: D.TOKEN_VAR in D.child_env() and D.child_env()[D.TOKEN_VAR] == D.current_token())


def _control_canary():
    """The cleanup instrument's positive control does not depend on the serve being alive: a canary we start carrying the token
    is seen by the scan, and the control leaves no token-carrying process behind."""
    tok = D.new_run_token()
    seen = D.cleanup_control_seen()
    return seen is True and D.token_procs(tok) == {}


guarded("C_control_canary_seen_and_gone", _control_canary)


def _control_blind_scan():
    """Negative path: with a scan that sees nothing the control reports False (never 'seen' by default), and the canary is
    still reaped (the real scan finds no token-carrying process afterwards)."""
    tok, real = D.new_run_token(), D.token_procs
    D.token_procs = lambda token, root=None: {}
    try:
        seen = D.cleanup_control_seen(wait_s=0.5)
    finally:
        D.token_procs = real
    return seen is False and D.token_procs(tok) == {}


guarded("C_control_blind_scan_false", _control_blind_scan)

import shutil as _sh
if FIXHOME.startswith(tempfile.gettempdir()) and pathlib.Path(FIXHOME).name.startswith("ocu-home."):
    _sh.rmtree(FIXHOME, ignore_errors=True)
passed = sum(1 for _, ok in RESULTS if ok); failed = len(RESULTS) - passed
print(f"passed={passed} failed={failed}")
sys.exit(0 if failed == 0 else 1)
