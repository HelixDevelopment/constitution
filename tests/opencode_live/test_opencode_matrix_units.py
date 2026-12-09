#!/usr/bin/env python3
"""Hermetic unit tests for scripts/testing/opencode_live_matrix.py (structural re-scope, finding classes A/B/C/D).

Run: python3 -I tests/opencode_live/test_opencode_matrix_units.py [DRIVER]   (DRIVER defaults to the in-tree driver; OCM_DRV overrides)
Prints one PASS/FAIL line per check and `passed=N failed=M`; exit 0 only when failed == 0.

Hermetic by construction (class D, F1): this file installs the in-process I/O fence (fixtures/fence.py) BEFORE it loads the
driver. The fence REFUSES and logs any open/listdir under the operator's OpenCode / Claude / Pi state, any start of a program
named opencode / claude* / pi, and any non-loopback connect or name lookup. Its positive control (a refused open of a needle
path) and the empty violation log are checks of this file. Driver subprocesses run under the same fence (fence.py as wrapper).
Every driver load points OC_HOME at an empty fixture home; run_context() is always called with injected I/O.
Zero model calls, zero network; the real opencode binary is never read nor executed.
Class A: the child environment is built from an allowlist; every redirecting input (HOME, XDG_*, any OPENCODE_*, driver-side
         loader/TLS/resolver/interpreter inputs, project config reachable from the child cwd, present OC_* knobs) makes
         live_evidence false and is named. Empty no-default knobs are refused.
Class B: protocol responses are parsed (JSON / SSE event stream, event by event, bounded by events, bytes and per-line size).
Class C: every spawned process carries a per-iteration token; cleanup finds survivors by that token, escalates TERM -> KILL,
         re-checks start time, never signals pid <= 1 or itself; a blind instrument or a survivor is BLIND, never PASS.
Processes spawned here are our own short `sleep` / python children; the cleanup under test only signals processes that carry
the random token this file generated.
"""
from __future__ import annotations
import ast, importlib.util, io, json, os, pathlib, pwd, signal, subprocess, sys, tempfile, time

HERE = pathlib.Path(__file__).resolve().parent
FENCE = HERE / "fixtures/fence.py"
DRV = pathlib.Path(os.environ.get("OCM_DRV") or (sys.argv[1] if len(sys.argv) > 1 else HERE.parents[1] / "scripts/testing/opencode_live_matrix.py"))
RESULTS: list = []
SCRATCH = pathlib.Path(tempfile.mkdtemp(prefix="ocu-scratch."))
FENCE_LOG = SCRATCH / "fence.log"
os.environ["OCM_FENCE_LOG"] = str(FENCE_LOG)
REAL_HOME = pwd.getpwuid(os.getuid()).pw_dir
NEEDLE_PATH = os.path.join(REAL_HOME, ".config/opencode/zz-ocu-fence-needle")     # never created; only the refusal is observed

_spec = importlib.util.spec_from_file_location("ocm_fence", FENCE)
fence = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(fence)
fence.install()


def check(name, cond):
    RESULTS.append((name, bool(cond)))
    print(("PASS " if cond else "FAIL ") + name)


def guarded(name, fn):
    """A crash or a missing function is a FAIL of that check (so a RED run reports per-check, never one traceback)."""
    try:
        check(name, fn())
    except Exception as e:                                   # noqa: BLE001 - every exception is a failed check
        check(f"{name} [{type(e).__name__}: {str(e)[:80]}]", False)


def _fence_positive():
    try:
        open(NEEDLE_PATH).close()
    except PermissionError:
        return True
    return False


def _fence_negative():
    p = SCRATCH / "ok.txt"; p.write_text("x")
    return p.read_text() == "x"


guarded("D_fence_positive_control_refuses_needle", _fence_positive)
guarded("D_fence_negative_control_allows_scratch", _fence_negative)

FIXHOME = str(SCRATCH / "home"); os.mkdir(FIXHOME)          # every load points the driver at an EMPTY fixture home


def load(env: dict | None = None, oc_home: bool = True):
    for k in [k for k in os.environ if k.startswith("OC_")]:
        del os.environ[k]
    os.environ.update({**({"OC_HOME": FIXHOME} if oc_home else {}), **(env or {})})
    spec = importlib.util.spec_from_file_location("ocm_driver", DRV)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


D = load()
D.CWD = tempfile.mkdtemp(prefix="ocm-cwd.", dir=SCRATCH)     # main() normally creates it; the units supply a private one
NOFILE = str(SCRATCH / "no-such-config.json")
NOCFG = lambda d: []                                         # noqa: E731 - injected project-config finder: none
BASE_ENV = {"HOME": REAL_HOME, "PATH": "/usr/bin:/bin"}
NO_DEFAULT_KNOBS = ("OC_BIN", "OC_EXPECT_VERSION", "OC_API_PATH", "OC_CTL_PATH", "OC_ENDPOINT_SERVER")   # F3 (review census)

# ======================= class A: the resolved target (child side) =======================
guarded("A_clean_env_no_redirect", lambda: D.target_redirects_env(dict(BASE_ENV), REAL_HOME) == [])
guarded("A_home_redirect", lambda: D.target_redirects_env(dict(BASE_ENV, HOME="/tmp/fakehome"), REAL_HOME) == ["HOME"])
guarded("A_home_unset_redirect", lambda: D.target_redirects_env({"PATH": "/bin"}, REAL_HOME) == ["HOME"])
guarded("A_home_trailing_slash_same", lambda: D.target_redirects_env(dict(BASE_ENV, HOME=REAL_HOME + "/"), REAL_HOME) == [])
for x, d in (("XDG_CONFIG_HOME", ".config"), ("XDG_DATA_HOME", ".local/share"), ("XDG_CACHE_HOME", ".cache"), ("XDG_STATE_HOME", ".local/state")):
    guarded(f"A_{x}_custom_redirect", lambda x=x: D.target_redirects_env(dict(BASE_ENV, **{x: "/tmp/xdg"}), REAL_HOME) == [x])
    guarded(f"A_{x}_default_not_redirect", lambda x=x, d=d: D.target_redirects_env(dict(BASE_ENV, **{x: os.path.join(REAL_HOME, d)}), REAL_HOME) == [])
guarded("A_XDG_RUNTIME_DIR_custom_redirect", lambda: D.target_redirects_env(dict(BASE_ENV, XDG_RUNTIME_DIR="/tmp/rt"), REAL_HOME) == ["XDG_RUNTIME_DIR"])
guarded("A_XDG_RUNTIME_DIR_default_not_redirect",
        lambda: D.target_redirects_env(dict(BASE_ENV, XDG_RUNTIME_DIR=f"/run/user/{os.getuid()}"), REAL_HOME) == [])
# ANY OPENCODE_* name in the child env is a redirect (plugin namespace included: A-m2, the old exclusion is reversed)
for n in ("OPENCODE_CONFIG", "OPENCODE_CONFIG_CONTENT", "OPENCODE_DB", "OPENCODE_AGENT_SKILLS_SUPERPOWERS_MODE", "OPENCODE_ZZ_UNKNOWN"):
    guarded(f"A_child_{n}_redirect", lambda n=n: D.target_redirects_env(dict(BASE_ENV, **{n: "x"}), REAL_HOME) == [n])

# the allowlist (F2): every class member of the review's census is DROPPED from the child; pass-through names survive
CLASS_A_DROP = ("LD_PRELOAD", "LD_LIBRARY_PATH", "LD_AUDIT", "NODE_OPTIONS", "NODE_EXTRA_CA_CERTS", "NODE_TLS_REJECT_UNAUTHORIZED",
                "NODE_PATH", "HTTP_PROXY", "HTTPS_PROXY", "http_proxy", "https_proxy", "ALL_PROXY", "NO_PROXY", "no_proxy",
                "SSL_CERT_FILE", "SSL_CERT_DIR", "SSLKEYLOGFILE", "BUN_CONFIG", "BUN_INSTALL", "BUN_OPTIONS", "OPENCODE_CONFIG",
                "OPENCODE_AGENT_SKILLS_SUPERPOWERS_MODE", "PYTHONPATH", "npm_config_registry", "HOSTALIASES", "RES_OPTIONS",
                "LOCALDOMAIN", "GCONV_PATH", "OPENSSL_CONF", "DENO_DIR", "ZZ_ANY_UNKNOWN_NAME")
PASS_THROUGH = {"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8", "LC_ALL": "C", "TERM": "xterm", "TZ": "UTC", "TMPDIR": "/tmp"}


def _allowlist():
    src = dict(PASS_THROUGH, **{k: "zz" for k in CLASS_A_DROP})
    c = D.child_env_base(src)
    allowed = set(D.ENV_PASS) | set(D.ENV_XDG) | {"HOME"}
    return (not any(k in c for k in CLASS_A_DROP) and all(c.get(k) == v for k, v in PASS_THROUGH.items())
            and all(k in allowed or k.startswith(D.ENV_PASS_PREFIXES) for k in c))


guarded("A_child_env_built_from_allowlist", _allowlist)
guarded("A_child_env_home_is_fixture_R4", lambda: D.child_env()["HOME"] == FIXHOME and D.child_env_base({})["HOME"] == FIXHOME)


def _xdg_pinned():                                           # F11: under a fixture OC_HOME no ambient XDG value reaches the child
    c = D.child_env_base({"XDG_CONFIG_HOME": "/zz-op-config", "XDG_DATA_HOME": "/zz-op-data", "XDG_CACHE_HOME": "/zz-c", "XDG_STATE_HOME": "/zz-s"})
    return all(c[k] == os.path.join(FIXHOME, d) for k, d in D.XDG_DEFAULTS.items()) and str(D.CFG).startswith(FIXHOME + "/")


guarded("A_F11_fixture_home_pins_every_xdg", _xdg_pinned)


def _cfg_follows_xdg():                                      # F11: the config the driver scans is the one the CHILD resolves
    old = os.environ.get("XDG_CONFIG_HOME")
    os.environ["XDG_CONFIG_HOME"] = str(SCRATCH / "xdgcfg")
    try:
        m = load(oc_home=False)
        return str(m.CFG) == str(SCRATCH / "xdgcfg/opencode/opencode.json") and str(m.HOME) == REAL_HOME
    finally:
        if old is None:
            os.environ.pop("XDG_CONFIG_HOME", None)
        else:
            os.environ["XDG_CONFIG_HOME"] = old


guarded("A_F11_cfg_follows_child_xdg_config_home", _cfg_follows_xdg)

# driver-side inputs (F2: loader, TLS trust, resolver, interpreter)
for n in ("LD_PRELOAD", "LD_LIBRARY_PATH", "SSL_CERT_FILE", "SSL_CERT_DIR", "SSLKEYLOGFILE", "OPENSSL_CONF", "HOSTALIASES", "RES_OPTIONS",
          "LOCALDOMAIN", "GCONV_PATH"):
    guarded(f"A_driver_input_{n}", lambda n=n: D.driver_env_inputs(dict(BASE_ENV, **{n: "x"})) == [n])
guarded("A_driver_input_PYTHONPATH_when_not_isolated", lambda: D.driver_env_inputs(dict(BASE_ENV, PYTHONPATH="x"), ignore_env=False) == ["PYTHONPATH"]
        and D.driver_env_inputs(dict(BASE_ENV, PYTHONPATH="x"), ignore_env=True) == [])
guarded("A_driver_input_negative_control", lambda: D.driver_env_inputs(dict(BASE_ENV, LANG="C", TERM="x", NODE_OPTIONS="y")) == [])


def _cwd_configs():
    p = pathlib.Path(tempfile.mkdtemp(dir=SCRATCH))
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


def ctx(m=None, **kw):
    """run_context with EVERY I/O injected (F1): no default config path, no real cwd walk."""
    m = m or D
    kw.setdefault("cfg", NOFILE)
    kw.setdefault("project_configs", NOCFG)
    kw.setdefault("work_dir", SCRATCH)
    return m.run_context(**kw)


def _clean_env():
    return {k: v for k, v in os.environ.items() if k in D.ENV_PASS and k != "TMPDIR"}


def _ctx_live_default():
    m = load(oc_home=False)
    c = ctx(m, environ=dict(_clean_env(), HOME=REAL_HOME))
    return c["live_evidence"] is True and c["target_redirects"] == [] and c["child_env"]["home"] == REAL_HOME


guarded("A_run_context_default_target_is_live", _ctx_live_default)


def _ctx_oc_home():
    c = ctx(environ=dict(_clean_env(), OC_HOME=FIXHOME))
    return c["live_evidence"] is False and "OC_HOME" in c["target_redirects"] and "HOME" in c["target_redirects"]


guarded("A_run_context_fixture_home_not_live", _ctx_oc_home)


def _ctx_ambient_opencode_dropped():
    m = load(oc_home=False)
    c = ctx(m, environ=dict(_clean_env(), OPENCODE_CONFIG="/tmp/ocu-op.json", OPENCODE_AGENT_SKILLS_SUPERPOWERS_MODE="x"))
    return (c["live_evidence"] is True and "OPENCODE_CONFIG" in c["child_env"]["dropped_names"]
            and "OPENCODE_AGENT_SKILLS_SUPERPOWERS_MODE" in c["child_env"]["dropped_names"] and "/tmp/ocu-op.json" not in json.dumps(c))


guarded("A_run_context_ambient_opencode_dropped_names_only", _ctx_ambient_opencode_dropped)


def _ctx_child_opencode_redirect():
    m = load(oc_home=False)
    c = ctx(m, environ=_clean_env(), child=dict(m.child_env_base(_clean_env()), OPENCODE_CONFIG="/tmp/x"))
    return c["live_evidence"] is False and "OPENCODE_CONFIG" in c["target_redirects"]


guarded("A_run_context_opencode_in_child_is_redirect", _ctx_child_opencode_redirect)


def _ctx_driver_env():
    m = load(oc_home=False)
    c = ctx(m, environ=dict(_clean_env(), LD_PRELOAD="/zz/libx.so"))
    return c["live_evidence"] is False and "DRIVER_ENV:LD_PRELOAD" in c["target_redirects"] and "/zz/libx.so" not in json.dumps(c)


guarded("A_run_context_ld_preload_not_live", _ctx_driver_env)


def _ctx_cwd():
    m = load(oc_home=False)
    c = ctx(m, environ=_clean_env(), project_configs=lambda d: ["/zz/opencode.json"])
    return c["live_evidence"] is False and "CWD_PROJECT_CONFIG" in c["target_redirects"] and c["cwd_project_configs"]


guarded("A_run_context_cwd_config_not_live", _ctx_cwd)


def _ctx_path_recorded():
    c = ctx(environ=dict(_clean_env(), PATH="/a:/b:/c"))
    return c["child_env"]["path_entries"] == 3 and len(c["child_env"]["path_sha256"]) == 64 and "/a:/b" not in json.dumps(c["child_env"])


guarded("A_run_context_path_recorded_as_digest", _ctx_path_recorded)
for k in NO_DEFAULT_KNOBS:                                     # F3: a PRESENT empty knob is recorded and is a redirect
    guarded(f"A_F3_empty_{k}_recorded", lambda k=k: (lambda c: k in c["overrides"] and k in c["target_redirects"] and c["live_evidence"] is False)(
        ctx(environ=dict(_clean_env(), **{k: ""}))))


def _cmdline_creds():
    cfg = {"mcp": {"pg": {"type": "local", "command": ["npx", "server-postgres", "postgresql://u:SECRETVALUE@h:5432/db"]},
                   "ok": {"type": "local", "command": ["python3", "x.py", "--port", "8080"]},
                   "pw": {"type": "local", "command": ["tool", "--password", "SECRETVALUE"]},
                   "my": {"type": "local", "command": ["mysql", "-pSECRETVALUE"]},
                   "rd": {"type": "local", "command": ["cli", "redis://:SECRETVALUE@h"]},
                   "env": {"type": "local", "command": ["tool"], "environment": {"PGPASSWORD": "SECRETVALUE"}},
                   "rem": {"type": "remote", "url": "https://h/sse"}}}
    names = D.cmdline_credential_servers(cfg)
    return names == ["my", "pg", "pw", "rd"] and "SECRETVALUE" not in json.dumps(names)


guarded("A_cmdline_credential_servers_names_only", _cmdline_creds)


def _hosts():
    h = SCRATCH / "hosts"
    h.write_text("127.0.0.1 localhost\n# 10.0.0.1 commented.example\n10.0.0.2 api.example.com other # trailing comment.example\n")
    return (D.hosts_file_names("api.example.com", h) and D.hosts_file_names("OTHER.", h) and not D.hosts_file_names("commented.example", h)
            and not D.hosts_file_names("example.com", h) and not D.hosts_file_names("x", SCRATCH / "absent"))


guarded("A_hosts_file_names_parsed", _hosts)


def _knob_census():
    """Every os.environ.get('OC_*') call: with an `or` fallback, or in REFUSE_EMPTY / EMPTY_IS_OFF (F3 class closure).
    Needles: OC_HOME must land in the fallback group, OC_FORCE_NEEDLE_FAIL in the no-fallback group."""
    tree = ast.parse(DRV.read_text())
    parent = {c: p for p in ast.walk(tree) for c in ast.iter_child_nodes(p)}
    fb, nofb, parsed = set(), set(), set()
    for n in ast.walk(tree):
        if not (isinstance(n, ast.Call) and n.args and isinstance(n.args[0], ast.Constant) and isinstance(n.args[0].value, str)
                and n.args[0].value.startswith("OC_")):
            continue
        name, f = n.args[0].value, n.func
        if isinstance(f, ast.Name) and f.id in ("_int", "_flt"):
            parsed.add(name); continue
        if not (isinstance(f, ast.Attribute) and f.attr == "get" and isinstance(f.value, ast.Attribute) and f.value.attr == "environ"):
            continue
        p = parent.get(n)
        (fb if isinstance(p, ast.BoolOp) and isinstance(p.op, ast.Or) and p.values[0] is n else nofb).add(name)
    known = set(D.TARGET_KNOBS) | set(D.SCOPE_KNOBS)
    return ("OC_HOME" in fb and "OC_FORCE_NEEDLE_FAIL" in nofb and nofb <= set(D.REFUSE_EMPTY) | set(D.EMPTY_IS_OFF)
            and not set(D.REFUSE_EMPTY) & set(D.EMPTY_IS_OFF) and (fb | nofb | parsed) <= known and len(nofb) >= 5)


guarded("A_F3_knob_census_every_no_default_knob_decided", _knob_census)

# ======================= class A: the private child cwd (R6, R17, F9) =======================
guarded("A_R6_run_child_cwd_is_private", lambda: D.run([sys.executable, "-I", "-c", "import os; print(os.getcwd())"], timeout=20)[1].strip()
        == os.path.realpath(D.CWD))


def _cwd_unset_refuses():
    m = load()
    try:
        m.run([sys.executable, "-I", "-c", "pass"], timeout=10)
    except RuntimeError:
        return True
    return False


guarded("A_child_cwd_unset_refuses", _cwd_unset_refuses)
guarded("A_R17_make_private_cwd_fresh", lambda: (lambda a, b: a != b and pathlib.Path(a).name.startswith("ocm-cwd.") and os.listdir(a) == []
                                                   and pathlib.Path(a).parent == pathlib.Path(tempfile.gettempdir())
                                                   and (os.rmdir(a), os.rmdir(b)) and True)(D.make_private_cwd(), D.make_private_cwd()))

# driver subprocesses, under the fence, with a stub binary (the real opencode is never started)
STUB_LOG = SCRATCH / "stub.log"
STUB = SCRATCH / "oc-stub"
STUB.write_text(f"#!/bin/sh\npwd >> '{STUB_LOG}'\necho 'opencode v2.3.2'\n")
STUB.chmod(0o755)


def drive(extra_env: dict, tmpdir: pathlib.Path, timeout=180):
    tmpdir.mkdir(parents=True, exist_ok=True)
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LANG": "C.UTF-8", "TMPDIR": str(tmpdir), "OCM_FENCE_LOG": str(FENCE_LOG),
           "OC_HOME": FIXHOME, "OC_BIN": str(STUB), "OC_N_ITER": "3", "OC_TIMEOUT": "10", "OC_ONLY": "OC-01", **extra_env}
    p = subprocess.run([sys.executable, "-I", str(FENCE), str(DRV)], env=env, capture_output=True, text=True, timeout=timeout, cwd=str(SCRATCH))
    return p.returncode, p.stdout, p.stderr


def _r17_driver_cwd():
    if STUB_LOG.exists():
        STUB_LOG.unlink()
    tmp, evid = SCRATCH / "r17tmp", SCRATCH / "r17evid"
    rc, out, err = drive({"OC_EVID_DIR": str(evid)}, tmp)
    lines = STUB_LOG.read_text().splitlines() if STUB_LOG.exists() else []
    prefix = os.path.realpath(tmp) + "/ocm-cwd."
    return len(lines) >= 4 and all(x.startswith(prefix) for x in lines) and not list(tmp.glob("ocm-cwd.*")) and (evid / "OC-01.json").exists()


guarded("A_R17_driver_children_run_in_private_cwd_removed_after", _r17_driver_cwd)


def _f9_refusal():
    if STUB_LOG.exists():
        STUB_LOG.unlink()
    base = SCRATCH / "f9"; (base / "a/b").mkdir(parents=True, exist_ok=True)
    (base / "a/opencode.json").write_text("{}")
    rc, out, err = drive({"OC_EVID_DIR": str(base / "evid")}, base / "a/b")
    return (rc == 4 and "REFUSED: project config reachable" in err and not STUB_LOG.exists() and not (base / "evid").exists()
            and not list((base / "a/b").glob("ocm-cwd.*")))


guarded("A_F9_ancestor_project_config_refused_stub_never_run", _f9_refusal)
for k in NO_DEFAULT_KNOBS:                                     # F3: every empty no-default knob is refused before anything runs
    def _f3(k=k):
        if STUB_LOG.exists():
            STUB_LOG.unlink()
        ev = SCRATCH / f"f3evid-{k}"
        rc, out, err = drive({k: "", "OC_EVID_DIR": str(ev)}, SCRATCH / "f3tmp")
        return rc == 4 and "REFUSED: empty value" in err and k in err and not STUB_LOG.exists() and not ev.exists()
    guarded(f"A_F3_empty_{k}_refused_exit4", _f3)

# ======================= F4: one credential-shape table for detector AND redactor =======================
S = "Zq9secretv"
SHAPE_SAMPLES = {                                            # each sample leaks when ITS shape is removed (per-shape mutants)
    "pem_private_key": f"-----BEGIN RSA PRIVATE KEY-----\nMIIE{S}body\n-----END RSA PRIVATE KEY-----",
    "url_userinfo": f"redis://:{S}@h:6379/0",
    "auth_scheme": f"Authorization: Token {S}",
    "scheme_value": f"X-Upstream: Bearer {S}",
    "key_assign": f"PGPASSWORD={S}",
    "key_flag_value": f"--token {S}",
    "short_p_attached": f"mysql -p{S}",
    "known_token": f"ghp_{S}AAAAAAAAAA",
    "aws_key_id": "AKIA" + S.upper() + "AAAAAA",
    "jwt": f"eyJhbGciOiJI.eyJzdWIiOiIx.{S}Sig",
    "long_token": S + "b" * 38,
}
MORE_POS = [f"--password={S}", f'{{"password": "{S}"}}', f"passwd={S}", f"DB_PASS={S}", f"--db-password={S}", f"postgresql://u:{S}@h/db",
            f"Authorization: Basic {S}==", "sk-" + S + "a" * 30, f"api_key: {S}", f"-p{S}"]
NEG = ["python3 server.py --port 8080 --verbose", "npx -y @modelcontextprotocol/server-filesystem /tmp/data", "opencode v2.3.2",
       "--max-tokens 100", "mysql -p 3306 -h db", "https://example.com/path?x=1", "token count 5"]


def has(s):
    return D.has_credential(s)


for name, s in SHAPE_SAMPLES.items():
    guarded(f"F4_shape_{name}_redacted_and_detected", lambda s=s: has(s) and S.upper() not in D.clean(s).upper() and D.clean(s) != s)

for i, s in enumerate(MORE_POS):
    guarded(f"F4_measured_gap_{i}_redacted_and_detected", lambda s=s: has(s) and S not in D.clean(s))
guarded("F4_R16_long_sk_token_redacted", lambda: "a" * 20 not in D.clean("key sk-" + "a" * 40) and has("sk-" + "a" * 40))
guarded("F4_benign_negative_control", lambda: all(D.clean(s) == s and not has(s) for s in NEG))
guarded("F4_detector_equals_redactor", lambda: all(has(s) == (D.clean(s) != s) for s in list(SHAPE_SAMPLES.values()) + MORE_POS + NEG))

# ======================= class B: protocol responses parsed, not substring-matched =======================
INIT = {"jsonrpc": "2.0", "id": 1, "result": {"protocolVersion": "2025-06-18", "capabilities": {}}}


def sse(*events):
    return io.BytesIO("".join(events).encode())


IM = lambda *a, **k: D.initialize_message(*a, **k)           # noqa: E731
guarded("B_json_body_result_pass", lambda: IM("application/json", io.BytesIO(json.dumps(INIT).encode()), time.time() + 5)[0] is not None)
guarded("B_json_error_with_words_fail", lambda: IM(
    "application/json", io.BytesIO(b'{"jsonrpc":"2.0","id":1,"error":{"code":-1,"message":"no \\"result\\" with \\"protocolVersion\\""}}'), time.time() + 5)[0] is None)
guarded("B_json_result_without_protocolversion_fail", lambda: IM("application/json", io.BytesIO(b'{"jsonrpc":"2.0","id":1,"result":{}}'), time.time() + 5)[0] is None)
guarded("B_json_wrong_id_fail", lambda: IM("application/json", io.BytesIO(json.dumps(dict(INIT, id=2)).encode()), time.time() + 5)[0] is None)
guarded("B_sse_priming_then_result_pass", lambda: IM(
    "text/event-stream", sse("id: 0\ndata:\n\n", f"id: 1\nevent: message\ndata: {json.dumps(INIT)}\n\n"), time.time() + 5)[0] is not None)
guarded("B_sse_notification_then_result_pass", lambda: IM(
    "text/event-stream", sse('data: {"jsonrpc":"2.0","method":"notifications/message","params":{}}\n\n', f"data: {json.dumps(INIT)}\n\n"), time.time() + 5)[0] is not None)
guarded("B_sse_multiline_data_pass", lambda: IM(
    "text/event-stream", sse('data: {"jsonrpc":"2.0","id":1,\ndata: "result":{"protocolVersion":"x"}}\n\n'), time.time() + 5)[0] is not None)
guarded("B_sse_only_priming_fail", lambda: IM("text/event-stream", sse("id: 0\ndata:\n\n"), time.time() + 5)[0] is None)
NOTE = 'data: {"jsonrpc":"2.0","method":"notifications/message","params":{}}\n\n'
guarded("B_R8_event_bound_stops_before_late_result", lambda: (lambda r: r[0] is None and r[1]["events"] == 200)(
    IM("text/event-stream", sse(*([NOTE] * 300), f"data: {json.dumps(INIT)}\n\n"), time.time() + 30, max_events=200)))
guarded("B_R8_negative_control_result_within_bound", lambda: IM(
    "text/event-stream", sse(*([NOTE] * 100), f"data: {json.dumps(INIT)}\n\n"), time.time() + 30, max_events=200)[0] is not None)
BIG = 'data: {"jsonrpc":"2.0","method":"notifications/message","params":{"x":"' + "y" * 4000 + '"}}\n\n'
guarded("B_R14_byte_bound_stops_before_late_result", lambda: (lambda r: r[0] is None and r[1]["bytes"] <= (1 << 20) + 4200)(
    IM("text/event-stream", sse(*([BIG] * 520), f"data: {json.dumps(INIT)}\n\n"), time.time() + 60, max_bytes=1 << 20, max_events=10 ** 6)))
guarded("B_F5_single_huge_line_bounded", lambda: (lambda r: r[0] is None and r[1]["bytes"] <= (1 << 20) + 1)(
    IM("text/event-stream", io.BytesIO(b"data: " + b"z" * (8 << 20)), time.time() + 60, max_bytes=1 << 20)))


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
    msg, st = D.initialize_message(ctype, _StallAfter(body), time.time() + 5)
    return msg is None and st.get("read_timeout") is True


guarded("B_sse_stall_after_priming_no_exception", lambda: _stall_is_a_finding("text/event-stream", b"id: 0\ndata:\n\n"))
guarded("B_json_stall_no_exception", lambda: _stall_is_a_finding("application/json", b""))
guarded("B_sse_error_fail", lambda: IM("text/event-stream", sse('data: {"jsonrpc":"2.0","id":1,"error":{"code":1,"message":"\\"result\\""}}\n\n'), time.time() + 5)[0] is None)
guarded("B_classify_streamable_needs_message", lambda: D.classify_streamable(200, "application/json", None)[0] == D.FAIL
        and D.classify_streamable(200, "application/json", INIT)[0] == D.PASS and D.classify_streamable(200, "text/html", INIT)[0] == D.FAIL
        and D.classify_streamable(500, "application/json", INIT)[0] == D.FAIL)
guarded("B_media_type", lambda: D.media_type("Text/Event-Stream; charset=utf-8") == "text/event-stream" and D.media_type(None) == "")
guarded("B_json_media_exact", lambda: D.is_json_media("application/json; charset=utf-8") and D.is_json_media("application/problem+json")
        and not D.is_json_media("text/x-not-json") and not D.is_json_media("application/jsonlines") and not D.is_json_media("text/html"))
guarded("B_sse_ctype_exact", lambda: D.classify_sse(200, "text/event-stream")[0] == D.PASS and D.classify_sse(200, "text/plain; x=text/event-stream")[0] == D.FAIL)
guarded("B_api_parsed_json", lambda: D.classify_api(401, "application/json", '{"_tag":"UnauthorizedError"}')
        and not D.classify_api(401, "application/json", '<html>"_tag"</html>') and not D.classify_api(401, "application/json", '{"x":"\\"_tag\\""}')
        and not D.classify_api(401, "text/html", '{"_tag":"U"}'))
guarded("B_acp_result_not_dict_no_crash", lambda: D.parse_acp('{"id":1,"result":"x"}\n{"id":1,"result":{"protocolVersion":1,"agentInfo":{"name":"OpenCode"}}}') is True
        and D.parse_acp('{"id":1,"result":[1]}') is False)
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
TERM_IGNORER = "import signal, sys, time; signal.signal(signal.SIGTERM, signal.SIG_IGN); print('ready', flush=True); time.sleep(60)"


def _term_ignorer():
    p = subprocess.Popen([sys.executable, "-I", "-c", TERM_IGNORER], env=D.child_env(), start_new_session=True, cwd=D.CWD,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    p.stdout.readline()                                       # the TERM handler is installed before any signal is sent
    return p


def _reap(*ps):
    for c in ps:
        if c.poll() is None:
            os.kill(c.pid, signal.SIGKILL)
        c.wait(5)


def _double_fork():
    tok = D.new_run_token()
    p = subprocess.Popen([sys.executable, "-I", "-c", DOUBLE_FORK], env=D.child_env(), start_new_session=True, cwd=D.CWD,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1.0)
    seen = D.token_procs(tok)
    D.kill_own(p)
    after_group = D.token_procs(tok)
    res = D.sweep(tok)
    left = D.token_procs(tok)
    return len(seen) >= 2 and p.pid in seen and len(after_group) >= 1 and res["remaining"] == 0 and res["found"] >= 1 and left == {}


guarded("C_double_fork_found_by_token_and_reaped", _double_fork)


def _r1_sweep_escalates():
    tok = D.new_run_token()
    p = _term_ignorer()
    try:
        r = D.sweep(tok, settle=0.3)
        return r["remaining"] == 0 and p.wait(5) == -signal.SIGKILL
    finally:
        _reap(p)


guarded("C_R1_sweep_escalates_TERM_to_KILL", _r1_sweep_escalates)


def _r18_kill_own_escalates():
    D.new_run_token()
    p = _term_ignorer()
    try:
        D.kill_own(p)
        return p.poll() == -signal.SIGKILL
    finally:
        _reap(p)


guarded("C_R18_kill_own_escalates_TERM_to_KILL", _r18_kill_own_escalates)


def _token_positive_and_negative():
    tok = D.new_run_token()
    p = subprocess.Popen(["sleep", "30"], env=D.child_env(), start_new_session=True, cwd=D.CWD)
    q = subprocess.Popen(["sleep", "30"], env={"PATH": os.environ.get("PATH", "")}, start_new_session=True)   # no token: never signalled
    try:
        time.sleep(0.3)
        found = D.token_procs(tok)
        D.sweep(tok)
        q_alive = q.poll() is None
        return p.pid in found and q.pid not in found and q_alive and p.wait(5) is not None
    finally:
        _reap(p, q)


guarded("C_token_scan_positive_and_negative_control", _token_positive_and_negative)


def _fakeproc():
    """A fixture /proc: pid 4242 carries the token as an EXACT environ element (positive), pid 4343 only INSIDE another value."""
    tok = "ab" * 12
    root = pathlib.Path(tempfile.mkdtemp(dir=SCRATCH))
    stat = " ".join(str(i) for i in range(40))
    for pid, envb in ((4242, f"A=1\0{D.TOKEN_VAR}={tok}\0".encode()), (4343, f"X=pre{D.TOKEN_VAR}={tok}\0Y=1\0".encode())):
        (root / str(pid)).mkdir()
        (root / str(pid) / "environ").write_bytes(envb)
        (root / str(pid) / "stat").write_text(f"{pid} (x) S {stat}\n")
    return tok, root


guarded("C_R5_token_exact_element_not_substring", lambda: (lambda t, r: set(D.token_procs(t, root=r)) == {4242})(*_fakeproc()))
guarded("C_R13_uid_filter", lambda: (lambda t, r: D.token_procs(t, root=r, uid=os.getuid() + 1) == {} and 4242 in D.token_procs(t, root=r))(*_fakeproc()))


def _starttime_guard():
    tok = D.new_run_token()
    sent = []
    r = D.sweep(tok, scan=lambda t: {12345: "999"}, starttime=lambda pid: "1000", kill=lambda pid, sig: sent.append((pid, sig)), settle=0)
    r2 = D.sweep(tok, scan=lambda t: {1: "5", os.getpid(): "5"}, starttime=lambda pid: "5", kill=lambda pid, sig: sent.append((pid, sig)), settle=0)
    return sent == [] and r["skipped_reused"] == 1 and r2["skipped_guard"] == 2 and r["remaining"] == 0 and r2["remaining"] == 0   # R7


guarded("C_starttime_and_pid_guards_R7", _starttime_guard)
guarded("C_sweep_reports_unkillable_remaining", lambda: D.sweep(D.new_run_token(), scan=lambda t: {777777: "1"}, starttime=lambda pid: "1",
                                                                kill=lambda pid, sig: None, settle=0)["remaining"] == 1)


def _run_timeout_kills_group():
    tok = D.new_run_token()
    code = "import subprocess,sys,time; subprocess.Popen(['sleep','60']); time.sleep(60)"
    t0 = time.time()
    rc, out, err = D.run([sys.executable, "-I", "-c", code], timeout=1)
    time.sleep(0.3)
    return rc is None and time.time() - t0 < 15 and D.token_procs(tok) == {}


guarded("C_run_timeout_kills_whole_group", _run_timeout_kills_group)
guarded("C_child_env_has_token", lambda: D.child_env()[D.TOKEN_VAR] == D.current_token())


def _control_canary():
    tok = D.new_run_token()
    return D.cleanup_control_seen() is True and D.token_procs(tok) == {}


guarded("C_control_canary_seen_and_gone", _control_canary)


def _control_blind_scan():
    tok, real = D.new_run_token(), D.token_procs
    D.token_procs = lambda token, root=None, uid=None: {}
    try:
        seen = D.cleanup_control_seen(wait_s=0.5)
    finally:
        D.token_procs = real
    return seen is False and D.token_procs(tok) == {}


guarded("C_control_blind_scan_false", _control_blind_scan)

# execute(): the cleanup verdict mapping (R2, R3) and the startup sweep (F7), on a fake test entry that would PASS
EVID = SCRATCH / "evid"; EVID.mkdir()
CALLS = []


def _fake_test():
    CALLS.append(1)
    return D.PASS, "fake ok", "fake"


D.TESTS["ZZ-FAKE"] = ("fake test (units)", _fake_test)
OK_START = {"ok": True, "remaining": 0}


def _exec(start=OK_START, **patch):
    saved = {k: getattr(D, k) for k in patch}
    for k, v in patch.items():
        setattr(D, k, v)
    try:
        CALLS.clear()
        return D.execute("ZZ-FAKE", EVID, {}, {"live_evidence": True, "startup_cleanup": dict(start)})
    finally:
        for k, v in saved.items():
            setattr(D, k, v)


def _obs(rec):
    return (EVID / rec["iterations"][0]["raw"]).read_text().strip() if rec.get("iterations") else ""


guarded("C_execute_negative_control_fake_passes", lambda: _exec()["verdict"] == D.PASS and len(CALLS) == D.N_ITER)
guarded("C_R2_blind_instrument_is_BLIND", lambda: (lambda r: r["verdict"] == D.BLIND and _obs(r) == "cleanup_instrument_blind")(
    _exec(cleanup_control_seen=lambda *a, **k: False)))
guarded("C_R3_survivor_is_BLIND", lambda: (lambda r: r["verdict"] == D.BLIND and _obs(r) == "cleanup_failed")(
    _exec(sweep=lambda tok, **k: {"found": 1, "reaped": 0, "remaining": 1, "skipped_reused": 0, "skipped_guard": 0})))
guarded("C_F7_startup_survivor_blocks_tests", lambda: (lambda r: r["verdict"] == D.BLIND and r["reason"] == "startup_cleanup_failed" and CALLS == [])(
    _exec(start={"ok": False, "remaining": 1})))
guarded("C_F7_startup_blind_blocks_tests", lambda: (lambda r: r["verdict"] == D.BLIND and r["reason"] == "startup_cleanup_instrument_blind" and CALLS == [])(
    _exec(start={"ok": False, "remaining": 0})))


def _startup_cleanup():
    D.new_run_token()
    good = D.startup_cleanup()
    real = D.cleanup_control_seen
    D.cleanup_control_seen = lambda *a, **k: False
    try:
        blind = D.startup_cleanup()
    finally:
        D.cleanup_control_seen = real
    return good["ok"] is True and good["control_seen"] is True and blind["ok"] is False


guarded("C_F7_startup_cleanup_has_positive_control", _startup_cleanup)

# ======================= class D: the fence log (nothing but the needle was refused) =======================


def _fence_log_clean():
    lines = FENCE_LOG.read_text().splitlines() if FENCE_LOG.exists() else []
    return len(lines) == 1 and lines[0].startswith("open\t") and lines[0].endswith("zz-ocu-fence-needle")


guarded("D_fence_log_only_the_needle", _fence_log_clean)

import shutil as _sh
if SCRATCH.name.startswith("ocu-scratch.") and str(SCRATCH).startswith(tempfile.gettempdir().rstrip("/") + "/"):
    _sh.rmtree(SCRATCH, ignore_errors=True)
passed = sum(1 for _, ok in RESULTS if ok); failed = len(RESULTS) - passed
print(f"passed={passed} failed={failed}")
sys.exit(0 if failed == 0 else 1)
