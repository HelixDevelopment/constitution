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
import ast, hashlib, http.server, importlib.util, io, json, os, pathlib, pwd, re, signal, socket, ssl, subprocess, sys, tempfile, threading, time
import urllib.request

HERE = pathlib.Path(__file__).resolve().parent
FENCE = pathlib.Path(os.environ.get("OCM_FENCE") or HERE / "fixtures/fence.py")   # OCM_FENCE: a mutated fence copy (unit_mutants)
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
    "scheme_value": f"X-Upstream: Basic {S}",
    "bearer_value": f"X-Upstream: Bearer {S}",
    "key_space_value": f"DB_PASSWORD {S}",
    "identified_by": f"CREATE USER u IDENTIFIED BY '{S}'",
    "key_assign": f"PGPASSWORD={S}",
    "key_flag_value": f"--token {S}",
    "short_p_attached": f"mysql -p{S}",
    "known_token": f"ghp_{S}AAAAAAAAAA",
    "aws_key_id": "AKIA" + S.upper() + "AAAAAA",
    "jwt": f"eyJhbGciOiJI.eyJzdWIiOiIx.{S}Sig",
    "long_token": S + "b" * 38,
}
MORE_POS = [f"--password={S}", f'{{"password": "{S}"}}', f"passwd={S}", f"DB_PASS={S}", f"--db-password={S}", f"postgresql://u:{S}@h/db",
            f"Authorization: Basic {S}==", "sk-" + S + "a" * 30, f"api_key: {S}", f"-p{S}",
            # G1 (round-2 review samples): the old `password\s+\S+` rule and its siblings
            f"password {S}", f"Password {S}", f"using password {S}", f"DB_PASSWORD {S}", f"mypassword {S}", f"pass {S}", f"pwd {S}",
            f"client_secret = {S}", f"secret = {S}", f"API_KEY = {S}", f"x-api-key: {S}", f"x-api-key {S}", f"IDENTIFIED BY {S}",
            f"identified by '{S}'", f"bearer {S}", f"token : {S}"]
NEG = ["python3 server.py --port 8080 --verbose", "npx -y @modelcontextprotocol/server-filesystem /tmp/data", "opencode v2.3.2",
       "--max-tokens 100", "mysql -p 3306 -h db", "https://example.com/path?x=1", "tokens count 5",
       "the bypass is closed", "passed 12 checks", "a passwordless login", "compass 3 points"]


def has(s):
    return D.has_credential(s)


for name, s in SHAPE_SAMPLES.items():
    guarded(f"F4_shape_{name}_redacted_and_detected", lambda s=s: has(s) and S.upper() not in D.clean(s).upper() and D.clean(s) != s)

for i, s in enumerate(MORE_POS):
    guarded(f"F4_measured_gap_{i}_redacted_and_detected", lambda s=s: has(s) and S not in D.clean(s))
guarded("F4_R16_long_sk_token_redacted", lambda: "a" * 20 not in D.clean("key sk-" + "a" * 40) and has("sk-" + "a" * 40))
# H6 (round 4): `token` is now a key_space_value word, so prose `token count 5` IS redacted (a deliberate over-redaction: an evidence
# file loses the word `count`, never a value); recorded here so the change cannot pass unnoticed in either direction.
guarded("H6_token_word_prose_is_over_redacted_on_purpose", lambda: D.clean("token count 5") == "token [REDACTED] 5" and has("token count 5"))
guarded("F4_benign_negative_control", lambda: all(D.clean(s) == s and not has(s) for s in NEG))
guarded("F4_detector_equals_redactor", lambda: all(has(s) == (D.clean(s) != s) for s in list(SHAPE_SAMPLES.values()) + MORE_POS + NEG))

# ---- round 5 (structural): the redactor is a LINEAR scanner (identifier scan + key classification + value grammar, no
# backtracking regex). Tests are GENERATED from its tables and from PINNED copies of its bounds: a boundary moved in the code
# fails the pinned both-sides controls; a table member added or dropped fails the pin; every case iterates the union.
def _cov(t, v):
    """Every character of the single occurrence of v in normalize(t) lies inside a FIRST-PASS redaction span."""
    n = D.normalize(t)
    if n.count(v) != 1:
        return False
    i, cov = n.index(v), set()
    for a, b, _ in D.redaction_spans(n):
        cov.update(range(a, b))
    return set(range(i, i + len(v))) <= cov


def _gone(t, v):
    out = D.clean(t)
    return v not in out and v.lower() not in out.lower() and not has(out)


# G1 (round 3, kept): characterization corpus. The PREVIOUS redactor (3b639a65 lines 75-77) is embedded VERBATIM below; every
# generated text whose value it fully removed must be fully removed by the new scanner (span coverage, not output grepping).
OLD_REDACT = [re.compile(p, re.I) for p in (r"(password\s+)\S+", r"(bearer\s+)\S+", r"((?:api[_-]?key|token|secret|authorization)\s*[=:]\s*)\S+",
                                              r"(://[^/\s:@]+:)[^@\s]+(?=@)")]
OLD_LONGTOK = re.compile(r"\b(?:sk-|ghp_|xox[a-z]-)[A-Za-z0-9_-]{16,}\b|\b[A-Za-z0-9_-]{40,}\b")
OLD_ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


def _track(text, steps):
    """Apply (regex, keep_group1, insert) steps like re.sub, keeping every output character's origin (None = inserted)."""
    cells = [(c, i) for i, c in enumerate(text)]
    for rx, keep, ins in steps:
        s, out, pos = "".join(c for c, _ in cells), [], 0
        for m in rx.finditer(s):
            out += cells[pos:m.start()]
            if keep and rx.groups >= 1 and m.group(1) is not None:
                out += cells[m.start(1):m.end(1)]
            out += [(c, None) for c in ins]; pos = m.end()
        cells = out + cells[pos:]
    return cells


def _removed(text, secret, steps):
    i = text.index(secret)
    return not (set(range(i, i + len(secret))) & {o for _, o in _track(text, steps) if o is not None})


OLD_STEPS = [(OLD_ANSI, False, "")] + [(r, True, "[REDACTED]") for r in OLD_REDACT] + [(OLD_LONGTOK, False, "[REDACTED]")]
G1_PRE = ["password ", "Password\t", "PASSWORD  ", "using password ", "DB_PASSWORD ", "mypassword ", "--password ", "bearer ", "Bearer\t",
          "myBearer ", "X-Upstream: bearer ", "Authorization: Bearer ", "token=", "token : ", "Secret:", "api-key=", "API_KEY = ", "apikey:",
          "authorization=", "?token=", "x_secret=", "{\"token\":", "secret = ", "password = ", "client_secret = ", "DB_PASS : ", "Secret :",
          "pwd=", "--api-key ", "-token ", "PRIVATE_KEY=", "access-key: ", "SECRET\t=\t", "Token: ", "bearer\t\t", "--password=", "API-KEY:",
          "secret= ", "authorization : ", "Authorization:", "x-api-key=", "TOKEN = "]
G1_VAL = ["zzV1", "zz,V}2", 'zz"V3', "zz'V4", "-zzV5", "zz/V6@x", "zzV7;rm", "zz)V8(", "zz=V9", "zz:V0", "zz\\Va"]
G1_N = 363                                                   # pinned: a shrinking corpus (or an edited old redactor) is a failure
OLD_RULES = {"password_space": OLD_REDACT[0], "bearer_space": OLD_REDACT[1], "key_assign": OLD_REDACT[2], "url_userinfo": OLD_REDACT[3],
             "long_token": OLD_LONGTOK}
G1_URL = [(f"{sc}://{u}:{v}@h.example/x tail", v) for sc in ("https", "redis", "postgresql", "ftp") for u in ("u", "user.name", "a-b")
          for v in ("zzU1", "pa/zzU2", "zz:U3", "zz/U4/x", "zz%40U5", "zz;U6", "zz,U7}", "zz=U8")]
G1_TOK = [(f"{pre}{t} tail", t) for pre in ("key ", "x=", "(", "'", "\t")
          for t in [p + "zzT" + "A" * 16 for p in ("sk-", "ghp_", "xoxb-", "xoxp-")] + ["zzT" + "Q" * 40, "a_b-zzT" + "9" * 36]]
G1_RULE_N = {"password_space": 77, "bearer_space": 66, "key_assign": 220, "url_userinfo": 96, "long_token": 30}   # pinned per rule
G1_KEY_TEXTS = {p + w + " tail" for p in G1_PRE for w in G1_VAL}


def _g1_per_rule():
    texts = [(p + v + " tail", v) for p in G1_PRE for v in G1_VAL] + G1_URL + G1_TOK
    per, n, bad = {k: 0 for k in OLD_RULES}, 0, []
    for t, v in texts:
        if t.count(v) != 1 or not _removed(t, v, OLD_STEPS):
            continue
        n += t in G1_KEY_TEXTS
        for k, r in OLD_RULES.items():
            if not _removed(t, v, [s for s in OLD_STEPS if s[0] is not r]):
                per[k] += 1
        if not (_cov(t, v) and _gone(t, v)):
            bad.append(t)
    print(f"INFO G1 corpus: {n} old-redacted key texts, per rule {per}, {len(bad)} not removed{': ' + repr(bad[:3]) if bad else ''}")
    return n == G1_N and per == G1_RULE_N and all(per.values()) and not bad


guarded("H1_G1_old_redactor_corpus_per_rule_pinned_and_removed", _g1_per_rule)
guarded("G1_tracker_positive_control_sees_survivor", lambda: not _removed("hello zzFAKEzz tail", "zzFAKEzz", OLD_STEPS)
        and not _removed("x zzAB tail", "zzAB", [(re.compile("AB"), False, "")]) and _removed("password zzFAKEzz tail", "zzFAKEzz", OLD_STEPS)
        and not _cov("hello zzFAKEzz tail", "zzFAKEzz") and _cov("password zzFAKEzz tail", "zzFAKEzz"))

# ---- pinned tables and bounds (each pin must equal the code; the cases iterate the union of pin and code)
PIN_SHAPES = ("pem_private_key", "url_userinfo", "userinfo_bare", "cookie_header", "auth_scheme", "scheme_value", "identified_by",
              "xml_key_element", "key_assign", "key_space_value", "key_flag_value", "bearer_value", "sshpass_p", "short_p_attached",
              "known_token", "aws_key_id", "jwt", "long_token")
PIN_BOUNDS = {"known_token_min": 16, "jwt_segment_min": 8, "scheme_value_min": 4, "long_token_min": 40, "aws_tail": 16}
PIN_TOKEN_PREFIXES = ("sk-", "ghp_", "gho_", "ghs_", "ghu_", "github_pat_", "glpat-", "aiza")
PIN_AWS = ("akia", "asia")
PIN_SCHEME_VALUE_WORDS = ("basic", "digest", "negotiate")
PIN_SCHEME_WORDS = ("basic", "bearer", "digest", "token", "negotiate")
PIN_BOUNDARYLESS = ("password", "passwd", "bearer")
PIN_SPACE_EXCLUDED = ("auth",)
PIN_KEY_WORDS = ('password', 'passwd', 'passphrase', 'pass', 'pwd', 'secret', 'token', 'apikey', 'api_key', 'api-key', 'accesskey', 'access_key', 'access-key', 'privatekey', 'private_key', 'private-key', 'credential', 'credentials', 'auth', 'authorization')
guarded("R5_pinned_redactor_tables_equal_driver", lambda: tuple(D.SHAPES) == PIN_SHAPES and dict(D.REDACT_BOUNDS) == PIN_BOUNDS
        and tuple(D.TOKEN_PREFIXES) == PIN_TOKEN_PREFIXES and tuple(D.AWS_PREFIXES) == PIN_AWS
        and tuple(D.SCHEME_VALUE_WORDS) == PIN_SCHEME_VALUE_WORDS and tuple(D.SCHEME_WORDS) == PIN_SCHEME_WORDS
        and tuple(D.KEY_WORDS) == PIN_KEY_WORDS and tuple(D.BOUNDARYLESS_KEY_WORDS) == PIN_BOUNDARYLESS and tuple(D.SPACE_KEY_EXCLUDED) == PIN_SPACE_EXCLUDED)


def _shapes(t):
    return {s for _, _, s in D.redaction_spans(D.normalize(t))}


C = "Wq7canaryX"                                             # a fake 10-character value, below every token bound
# round 5 (mutant R5_long_token_before_known survived; clean() output is the same either way): a piece of 40+ characters carries ONE
# label, long_token, and is not scanned again for prefixes (the attribution the evidence records, and one scan per piece)
guarded("R5_long_piece_single_label", lambda: _shapes("x ghp_" + "a" * 40 + " y") == {"long_token"}
        and _shapes("x AKIA" + "B" * 36 + " y") == {"long_token"} and _shapes("x ghp_" + "a" * 20 + " y") == {"known_token"})


SHAPE_OWN = {                                               # one sample per shape whose span carries THAT shape label
    "pem_private_key": "-----BEGIN RSA PRIVATE KEY-----\nMIIE" + C + "\n-----END RSA PRIVATE KEY-----",
    "url_userinfo": f"redis://:{C}@h:6379/0", "userinfo_bare": f"user:{C}@host", "cookie_header": f"Cookie: a=1; b={C}",
    "auth_scheme": f"Authorization: Token {C}", "scheme_value": f"X-Upstream: Basic {C}", "identified_by": f"IDENTIFIED BY '{C}'",
    "xml_key_element": f"<db_password>{C}</db_password>", "key_assign": f"PGPASSWORD={C}", "key_space_value": f"DB_PASSWORD {C}",
    "key_flag_value": f"--token {C}", "bearer_value": f"X-Upstream: Bearer {C}", "sshpass_p": f"sshpass -p {C} ssh h",
    "short_p_attached": f"mysql -p{C}", "known_token": "ghp_" + C + "AAAAAAAAAA", "aws_key_id": "AKIA" + C.upper() + "AAAAAA",
    "jwt": f"eyJ{C}.{C}.{C}", "long_token": C * 4,
}
for _sh in sorted(set(PIN_SHAPES) | set(getattr(D, "SHAPES", ()))):
    guarded(f"R5_shape_{_sh}_sample_spans_with_its_label", lambda s=_sh: s in SHAPE_OWN and s in _shapes(SHAPE_OWN[s])
            and _gone(SHAPE_OWN[s], C.upper() if s == "aws_key_id" else C))

# ---- generated BOTH-SIDES boundary controls from the PINNED bounds (a moved bound fails one side)
_B = PIN_BOUNDS
for _p in PIN_TOKEN_PREFIXES + ("xoxb-", "xoxp-"):
    guarded(f"R5_bound_known_token_{_p}_at_min_redacted", lambda p=_p: "known_token" in _shapes("k " + p + "b" * _B["known_token_min"] + " z"))
    guarded(f"R5_bound_known_token_{_p}_below_min_not", lambda p=_p: "known_token" not in _shapes("k " + p + "b" * (_B["known_token_min"] - 1) + " z"))
guarded("R5_bound_jwt_all_segments_at_min_redacted", lambda: "jwt" in _shapes("t eyJ" + ".".join(["a" * _B["jwt_segment_min"]] * 3) + " z"))
for _seg in range(3):
    guarded(f"R5_bound_jwt_segment{_seg}_below_min_not", lambda i=_seg: "jwt" not in _shapes(
        "t eyJ" + ".".join("a" * (_B["jwt_segment_min"] - (j == i)) for j in range(3)) + " z"))
for _w in PIN_SCHEME_VALUE_WORDS:
    for _form in (_w, _w.title(), _w.upper()):
        guarded(f"R5_bound_scheme_value_{_form}_at_min_redacted", lambda f=_form: "scheme_value" in _shapes(f"{f} " + "a" * _B["scheme_value_min"]))
        guarded(f"R5_bound_scheme_value_{_form}_below_min_not", lambda f=_form: _shapes(f"{f} " + "a" * (_B["scheme_value_min"] - 1)) == set())
guarded("R5_bound_long_token_at_min_redacted", lambda: "long_token" in _shapes("x " + "a" * _B["long_token_min"] + " y"))
guarded("R5_bound_long_token_below_min_not", lambda: _shapes("x " + "a" * (_B["long_token_min"] - 1) + " y") == set())
for _p in PIN_AWS:
    for _form in (_p, _p.upper()):
        guarded(f"R5_bound_aws_{_form}_exact_tail_redacted", lambda p=_form: "aws_key_id" in _shapes("k " + p + "A" * _B["aws_tail"] + " z"))
        guarded(f"R5_bound_aws_{_form}_short_and_long_not", lambda p=_form: "aws_key_id" not in _shapes("k " + p + "A" * (_B["aws_tail"] - 1) + " z")
                and "aws_key_id" not in _shapes("k " + p + "A" * (_B["aws_tail"] + 1) + " z"))
for _n in (1, 2, 3, 4, 11, 12, 13, 40, 200):                 # xml element value: every length, to the closing tag (tail kept)
    guarded(f"R5_bound_xml_value_len{_n}_fully_removed", lambda n=_n: D.clean(f"<token>{('Q' + C * 21)[:n]}</token> tail")
            == "<token>[REDACTED]</token> tail")
for _k in (1, 2, 3):                                         # URL userinfo: the password ends at the LAST @ of the authority
    for _u in ("u", "first.last", "a-b", "a_b", ""):
        _pw = "@".join(f"zP{i}{C}" for i in range(_k))
        guarded(f"R5_url_userinfo_user_{_u or 'EMPTY'}_{_k}at_removed", lambda u=_u, pw=_pw: all(
            part not in D.clean(f"https://{u}:{pw}@host.example/x") for part in pw.split("@"))
            and "host.example/x" in D.clean(f"https://{u}:{pw}@host.example/x"))

# ---- key grammar: GENERATED over key word x key spelling x operator x value form (R1, R2, R3, R4)
OPS = ["=", ":", " = ", ": ", "= ", " : ", "=>", " => ", ":=", " := ", "==", " == ", "->", " -> ", " is ", " was ", " is: ", " was: ",
       "：", " ： ", "=\t"]
VALS = [C, f'"{C}"', f"'{C}'", f'"ab\\"{C}"', f"'ab\\'{C}'", f'"{C} with space"',
        # round 5 (mutants R5_value_quote_stops_at_space / R5_value_quote_off survived): the secret AFTER a space inside the quotes,
        # in every quote character the grammar reads (`"`, `'`, backtick)
        f'"ab {C}"', f"'ab {C}'", f"`ab {C}`"]


def _spellings(w):
    core = w.replace("-", "_")
    camel = "".join(p.title() for p in re.split(r"[_-]", w))
    return {w, w.upper(), w.title(), f"DB_{core.upper()}", f"{core.upper()}_PROD", f"db.{w}", f"x-{w}", f"my{camel}", f"Client{camel}",
            f"{camel}Hash", f"{core}_hash", f"--{w}", f"-{w}", f'"{w}"', f"'{w}'", f":{w}"}


for _w in sorted(set(getattr(D, "KEY_WORDS", ())) | set(PIN_KEY_WORDS)):
    def _grid(w=_w):
        ops = [o for o in OPS if w not in PIN_SPACE_EXCLUDED or o not in (" is ", " was ")]   # `auth is required`: prose, see below
        bad = [f"{k}{o}{v}" for k in sorted(_spellings(w)) for o in ops for v in VALS if not _gone(f"{k}{o}{v} tail", C)]
        if bad:
            print(f"INFO R5 key grid {w}: {len(bad)} leaks, e.g. {bad[:3]!r}")
        return not bad
    guarded(f"R5_key_grid_{_w}_every_spelling_operator_value_removed", _grid)
    if _w not in PIN_SPACE_EXCLUDED:
        guarded(f"R5_key_space_{_w}_every_spelling_removed", lambda w=_w: all(_gone(f"{k} {v} tail", C) and _gone(f"{k}\t{v}", C)
                for k in _spellings(w) for v in VALS[:3]))
guarded("R5_space_excluded_auth_prose_kept", lambda: D.clean("auth failed for user") == "auth failed for user"
        and D.clean("auth is required") == "auth is required" and _gone(f"auth={C}", C) and _gone(f"auth is: {C}", C)
        and _gone(f"--auth {C}", C))

# ---- the reviewer's round-4 leak table (R1-R4), verbatim inputs, plus every escape-sequence family inside a key word
R14 = [f"'password' => '{C}'", f':password => "{C}"', f'password := "{C}"', f'if password == "{C}"', f"Your password is: {C}",
       f"token was: {C}", f"password -> {C}", '{"password": "ab\\"' + C + '"}', f"https://u:p@{C}@host/x", f"DB_PASSWORD_PROD={C}",
       f"SECRET_KEY_BASE={C}", f"GITHUB_TOKEN_RO={C}", '{"password_hash": "' + C + '"}', f"ClientSecret {C}", f"ApiToken {C}",
       f"sshpass -p {C} ssh h", f"password：{C}", f"pass\x1b[?1hword {C}", "pass​word " + C, f"pass\x1b]0;t\x07word {C}",
       f"pass\x1bPq\x1b\\word {C}", f"\x1b[31mpassword\x1b[0m {C}", f"pass\x9b1mword {C}"]
for _i, _t in enumerate(R14):
    guarded(f"R5_review_R1_R4_leak_{_i}_removed", lambda t=_t: has(t) and _gone(t, C))
# round 5 (mutants R5_segments_no_camel, R5_segments_no_acronym, R5_end_words_off survived): each branch of the key grammar gets a
# witness that ONLY that branch catches. camel: lower->UPPER followed by a non-lower (`clientSECRET V`, space form needs the segment);
# acronym: UPPER-run->Word (`DBSecret V`); end words: a key word glued to a prefix with no boundary, assignment form (`mysecret=V`)
for _w in [f"clientSECRET {C}", f"myTOKEN {C}", f"appPASSPHRASE {C}"]:
    guarded(f"R5_key_camel_upper_tail_{_w.split()[0]}_removed", lambda t=_w: has(t) and _gone(t, C))
for _w in [f"DBSecret {C}", f"AWSToken {C}", f"SQLPassphrase {C}"]:
    guarded(f"R5_key_acronym_head_{_w.split()[0]}_removed", lambda t=_w: has(t) and _gone(t, C))
for _w in [f"mysecret={C}", f"dbtoken={C}", f"xapikey={C}", f"appcredentials={C}"]:
    guarded(f"R5_key_glued_end_word_{_w.split('=')[0]}_removed", lambda t=_w: has(t) and _gone(t, C))
# round 5: a TWO-BYTE ESC form (`ESC F`, `ESC ( B`) consumes its final byte on a terminal; read only that way `pass ESC w ord=V` is
# `passord=V` and leaked (found while writing the control-byte witnesses), read only the other way `password ESC 7 =V` is
# `password7=V` and leaks. The scanner reads BOTH views; clean() returns the KEEP view (the final byte stays: over-retention)
for _t in [f"pass\x1bword={C}", f"password\x1b7={C}", f"pass\x1b(Bword {C}", f"token\x1bM {C}", f"x\x1b7 password\x1b8={C}",
           f"pass\x1b\x1bword {C}", f"PASS\x1bWORD:{C}"]:
    guarded(f"R5_esc_two_byte_both_views_{_t.encode('unicode_escape').decode()[:24]}_removed", lambda t=_t: has(t) and _gone(t, C))
guarded("R5_esc_two_byte_keep_view_text", lambda: D.clean("ok \x1b7 fine \x1b[1mbold\x1b[0m") == "ok 7 fine bold")
# round 5 (mutant R5_ctrl_kept survived): a C0 / DEL control byte inside a key word, on a pure-ASCII line, splits the key unless
# normalize() drops it; one case per class member (every C0 byte except TAB/LF/CR/VT/FF, which are whitespace, plus DEL)
_CTRL_BYTES = [chr(c) for c in list(range(0x00, 0x09)) + [0x0e + i for i in range(0x20 - 0x0e)] + [0x7f]]
for _b in _CTRL_BYTES:
    guarded(f"R5_ascii_control_{ord(_b):02x}_inside_key_removed", lambda b=_b: has(f"pass{b}word={C}") and _gone(f"pass{b}word={C}", C))
NEG5 = ["python3 server.py --port 8080 --verbose", "npx -y @modelcontextprotocol/server-filesystem /tmp/data", "opencode v2.3.2",
        "--max-tokens 100", "mysql -p 3306 -h db", "https://example.com/path?x=1", "the bypass is closed", "passed 12 checks",
        "a passwordless login", "compass 3 points", "max_tokens=100", "auth failed", "git@github.com:org/repo.git", "joe@example.com",
        "12:30 @home", "https://h.example:8443/x", "https://h.example:8443/a@b/c", "basic io", "the bearer", "sshpass -V", "a -> b", "x == y",
        # round 5 (mutant R5_url_slash_before_colon_admitted survived): a `:` and `@` in the URL PATH are not userinfo
        "https://example.com/wiki/User:Bob@host", "https://h.example/a:b@c/d"]
guarded("R5_negative_controls_untouched", lambda: [n for n in NEG5 if D.clean(n) != n or has(n)] == [])
# deliberate over-redaction (recorded both ways so a change cannot pass unnoticed): a key word as a SEGMENT redacts what follows
OVER = {"PASSWORD_FILE=/run/x": "PASSWORD_FILE=[REDACTED]", "token_count=3": "token_count=[REDACTED]", "token count 5": "token [REDACTED] 5",
        "--password-file /run/x": "--password-file [REDACTED]"}
guarded("R5_over_redaction_recorded", lambda: all(D.clean(k) == v for k, v in OVER.items()))

# ---- invariant over a GENERATED corpus: clean() never leaves anything has_credential() flags, and is idempotent
FRAG = ["password", "PASS", "token", "Bearer ", "Basic ", "secret", "api_key", "x-api-key", "=", ":", "=>", ":=", "->", " is ", " was ",
        "：", '"', "'", "\\", "@", "://", "https", "/", "<", ">", "</token>", "<token>", "-p", "sshpass", "ghp_", "sk-", "eyJ", "AKIA",
        ".", "_", "-", " ", "\t", "\n", "\x1b[", "\x1b]", "\x07", "m", "?1h", "​", "Cookie: ", ";", "IDENTIFIED BY", C, "zz9", "A" * 9,
        "\x1b7", "\x1bw", "\x1b(B", "[REDACTED]"]   # round 5: two-byte ESC forms and an already-redacted marker


def _inv_corpus(n=4000, seed=20261209):
    import random
    rnd, bad = random.Random(seed), []
    for _ in range(n):
        t = "".join(rnd.choice(FRAG) for _ in range(rnd.randint(1, 14)))
        o = D.clean(t)
        if has(o) or D.clean(o) != o:
            bad.append(t)
    print(f"INFO R5 invariant corpus: {n} texts, {len(bad)} violations{': ' + repr(bad[:3]) if bad else ''}")
    return not bad


guarded("R5_invariant_clean_never_leaves_detected_value_and_idempotent", _inv_corpus)
# round 5 (mutant R5_clean_one_pass_only survived): a redaction can expose a NEW span (`secret:="V"` -> `secret:[REDACTED]@zz9:=sk-..`
# is a bare userinfo, then a key_assign), found by a 100k-text search over the fragments above; one fixpoint pass is not enough
_MP = 'secret:="Basic https' + C + '""=>?1h-p@zz9:=sk-IDENTIFIED BY\x1b]'
guarded("R5_clean_fixpoint_needs_more_than_one_pass", lambda: has(_MP) and not has(D.clean(_MP)) and D.clean(D.clean(_MP)) == D.clean(_MP))
guarded("R5_invariant_control_detector_flags_raw_corpus", lambda: has("password=" + C) and has("Bearer " + C) and not has("hello world"))

# ---- the reviewer's round-4 witnesses (verbatim from the review probe): each was True on the reviewer's mutant; False here
W4 = {
 "RV4_01_val_bare_truncated": ("D", lambda m: C + "Abcdefghij0123" in m.clean("password " + C + "Abcdefghij0123")
                                or ("0123" in m.clean("password " + C + "Abcdefghij0123"))),
 "RV4_02_long_token_41": ("D", lambda m: "A"*30 + C in m.clean("x " + "A"*30 + C + " y")),
 "RV4_03_known_token_17": ("D", lambda m: "ghp_" + "b"*6 + C in m.clean("ghp_" + "b"*6 + C)),
 "RV4_04_jwt_segment_9": ("D", lambda m: "eyJabcdefgh.ijklmnop.qrstuvwx" in m.clean("t eyJabcdefgh.ijklmnop.qrstuvwx z")),
 "RV4_05_scheme_value_5": ("D", lambda m: "abcd" in m.clean("Basic abcd")),
 "RV4_06_short_p_not_at_start": ("D", lambda m: C in m.clean("-p" + C)),
 "RV4_07_aws_asia_dropped": ("D", lambda m: "ASIAABCDEFGHIJKLMNOP" in m.clean("k ASIAABCDEFGHIJKLMNOP z")),
 "RV4_08_bearer_single_space": ("D", lambda m: C in m.clean("bearer  " + C)),
 "RV4_09_space_prefix_no_dot": ("D", lambda m: C in m.clean("db.secret " + C)),
 "RV4_10_xml_value_bounded": ("D", lambda m: "TAIL" in m.clean("<token>" + C + "0123TAIL</token>")),
 "RV4_11_was_dropped": ("D", lambda m: C in m.clean("token was " + C)),
 "RV4_12_shell_plusO_not_skipped": ("F", lambda f: not f.wrapped_forbidden("bash", ["bash", "+O", "extglob", "opencode"])),
 "RV4_13_pkg_version_tail_kept": ("F", lambda f: not f._launcher_forbidden("npx", ["opencode-ai@1@x"])),
 "RV4_14_code_token_charclass_no_slash": ("F", lambda f: not f._launcher_forbidden("python3", ["-c", "import os;os.execv('" + f._HOME + "/.opencode/bin/x',['x'])"])),
 "RV4_15_url_userinfo_user_has_dot_excluded": ("D", lambda m: C in m.clean("https://first.last:" + C + "@host")),
 "RV4_16_kv_eq_no_space_after": ("D", lambda m: C in m.clean("password= " + C)),
}
for _n, (_k, _f) in W4.items():
    guarded(f"{_n}_witness_not_missed", lambda k=_k, f=_f: not f(D if k == "D" else fence))

# ---- LINEAR time (R5): generated adversarial repetitions, timed in a child process RELATIVE to the same host's own rate on a
# benign text of the same size. Bound: t(4N)/t(N) <= 8 (linear ~4, quadratic ~16) and t(4N) <= 60 x the benign rate x 4N.
LIN_PROBE = SCRATCH / "linear_probe.py"
LIN_PROBE.write_text(r'''
import importlib.util, itertools, json, sys, time
spec = importlib.util.spec_from_file_location("ocm_lin", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
def t(s):
    best = 9e9
    for _ in range(3):
        a = time.perf_counter(); m.clean(s); best = min(best, time.perf_counter() - a)
    return best
N = int(sys.argv[2])
benign = ("the quick brown fox 12 jumps " * (4 * N))[:4 * N]
rate = max(t(benign) / (4 * N), 1e-8)
alpha = list("aA0_.-:=@/\"'\\<> \x1b[;") + ["​", "eyJ", "sk-", "://", "password", "Bearer "]
pats = [a + b for a, b in itertools.product(alpha, repeat=2)] + alpha + ["abC_", "aB.", "x.y.", "(a:", "a:", "@a", "<a"]
if len(sys.argv) > 3:                                # a pattern subset as JSON (the control-needle run uses one pattern)
    pats = json.loads(sys.argv[3])
worst = []
for p in pats:
    s1 = (p * (N // len(p) + 1))[:N]; s4 = (p * (4 * N // len(p) + 1))[:4 * N]
    t1, t4 = t(s1), t(s4)
    ratio = t4 / max(t1, 1e-6)
    bad = (t4 > 0.02 and ratio > 8) or t4 > 60 * rate * 4 * N
    if bad:                                        # a suspect is re-measured one size up (4N -> 16N) before it is called non-linear
        s16 = (p * (16 * N // len(p) + 1))[:16 * N]
        t16 = min(t(s16) for _ in range(2)); t4 = min(t4, t(s4))
        bad = t16 / max(t4, 1e-6) > 8 or t16 > 60 * rate * 16 * N
    worst.append((t4 / (rate * 4 * N), ratio, p, bad))
    if bad:                                          # one confirmed non-linear pattern decides the check: stop measuring
        break
worst.sort(key=lambda w: w[0], reverse=True)
print(json.dumps({"rate_ns_per_char": rate * 1e9, "patterns": len(pats), "bad": [repr(w[2]) for w in worst if w[3]],
                  "top": [[round(a, 1), round(b, 2), repr(c)] for a, b, c, _ in worst[:5]]}))
''')


def _linear():
    r = subprocess.run([sys.executable, str(LIN_PROBE), str(DRV), "4000"], capture_output=True, text=True, timeout=900)
    try:
        j = json.loads(r.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        print("INFO R5 linear probe failed:", r.stderr[-400:]); return False
    print(f"INFO R5 linear: {j['patterns']} patterns, benign {j['rate_ns_per_char']:.0f} ns/char, worst (x benign, ratio 4N/N, pattern) "
          f"{j['top']}, bad {j['bad'][:5]}")
    return j["patterns"] > 500 and not j["bad"]


guarded("R5_linear_time_generated_adversarial_bounded_relative_to_size", _linear)

# Control needle for the probe above (§11.4.201(7)(b)), run by the SAME probe on the SAME path: a copy of the driver whose
# identifier scan re-reads the WHOLE text at every identifier (quadratic; every result is unchanged) must be flagged, and the real
# driver with the same single pattern must not. Revision 5's needle only copied the text per identifier; at ~2 us/char of Python
# work that copy is noise, so its "KILLED" depended on host load and a quiet re-run let it survive (resume run, M0).
QUADRATIC_EDIT = ("m = _IDENT.search(t, pos)", "m = _IDENT.search(t, pos) if all(True for _ in _IDENT.finditer(t)) else None")


def _linear_needle():
    src = DRV.read_text()
    if src.count(QUADRATIC_EDIT[0]) != 1:
        print("INFO R5 linear needle: anchor count", src.count(QUADRATIC_EDIT[0])); return False
    quad = SCRATCH / "quadratic_driver.py"
    quad.write_text(src.replace(*QUADRATIC_EDIT))
    out = []
    for drv in (quad, DRV):
        r = subprocess.run([sys.executable, str(LIN_PROBE), str(drv), "250", json.dumps(["a "])], capture_output=True, text=True,
                           timeout=600)
        out.append(json.loads(r.stdout.strip().splitlines()[-1])["bad"])
    print(f"INFO R5 linear needle: quadratic copy bad={out[0]}, real driver bad={out[1]}")
    return out[0] == ["'a '"] and out[1] == []


guarded("R5_linear_probe_control_needle_flags_quadratic_copy", _linear_needle)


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


def _line_of(n):
    """One SSE data line carrying INIT, padded to EXACTLY n bytes including its newline."""
    base = "data: " + json.dumps(dict(INIT, pad="")) + "\n"
    return ("data: " + json.dumps(dict(INIT, pad="p" * (n - len(base)))) + "\n").encode()


# G7 (round 3): the two byte-bound sites are NOT equivalent (the round-2 R14 note was wrong). The loop guard stops reading once
# max_bytes bytes were read; the per-line bound alone would still read ONE more line (up to max_bytes + 1 bytes in total). An
# event whose data line ends exactly at max_bytes is therefore never dispatched (its terminating blank line is byte max_bytes+1);
# the same event one byte shorter is (boundary negative control). RM3 (loop guard without the byte condition) dispatches it.
_MB = 4096
guarded("B_G7_event_within_max_bytes_dispatched", lambda: len(_line_of(_MB - 1) + b"\n") == _MB and IM(
    "text/event-stream", io.BytesIO(_line_of(_MB - 1) + b"\n"), time.time() + 5, max_bytes=_MB)[0] is not None)
guarded("B_G7_loop_guard_stops_at_max_bytes", lambda: len(_line_of(_MB)) == _MB and (lambda r: r[0] is None and r[1]["bytes"] == _MB)(IM(
    "text/event-stream", io.BytesIO(_line_of(_MB) + b"\n"), time.time() + 5, max_bytes=_MB)))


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
        print("ready", flush=True); time.sleep(60); os._exit(0)
    os._exit(0)
time.sleep(60)
"""
READY_DEADLINE_S = 30.0   # a readiness handshake, never a fixed sleep: a loaded host can take over 1 s to start the interpreter


def _wait_ready(stream, deadline_s=READY_DEADLINE_S) -> bool:
    """True once the child wrote 'ready'; False at the deadline. Replaces the fixed 1.0 s sleep that flaked under load (R2 run)."""
    import select
    end = time.monotonic() + deadline_s
    while time.monotonic() < end:
        r, _, _ = select.select([stream], [], [], max(0.0, end - time.monotonic()))
        if r:
            return stream.readline().strip() == "ready"
    return False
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
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    if not _wait_ready(p.stdout):          # the grandchild exists (and carries the token) before the scan
        D.kill_own(p); D.sweep(tok)
        return False
    seen = D.token_procs(tok)
    D.kill_own(p)
    after_group = D.token_procs(tok)
    res = D.sweep(tok)
    left = D.token_procs(tok)
    return len(seen) >= 2 and p.pid in seen and len(after_group) >= 1 and res["remaining"] == 0 and res["found"] >= 1 and left == {}


guarded("C_double_fork_found_by_token_and_reaped", _double_fork)


def _ready_handshake_controls():
    """The handshake that replaced the fixed sleep: a SLOW child (1.5 s before 'ready') is waited for, and a SILENT child is
    reported not-ready at the deadline (negative control, so the wait can never pass vacuously)."""
    out = []
    for code, dl in (("import time; time.sleep(1.5); print('ready', flush=True); time.sleep(30)", 30.0),
                     ("import time; time.sleep(30)", 1.0)):
        c = subprocess.Popen([sys.executable, "-I", "-c", code], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        try:
            out.append(_wait_ready(c.stdout, dl))
        finally:
            _reap(c)
    return out == [True, False]


guarded("C_ready_handshake_waits_slow_child_and_refuses_silent", _ready_handshake_controls)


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


def _exec(start=OK_START, tid="ZZ-FAKE", **patch):
    saved = {k: getattr(D, k) for k in patch}
    for k, v in patch.items():
        setattr(D, k, v)
    try:
        CALLS.clear()
        return D.execute(tid, EVID, {}, {"live_evidence": True, "startup_cleanup": dict(start)})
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

# ======================= ROUND 3: one killing check per claimed property (G2-G6, N5, N8) =======================


class _Init(http.server.BaseHTTPRequestHandler):
    """Loopback MCP fixture (gate logic, §11.4.289(C)(2)): POST -> the initialize result as JSON; GET -> 200 {}."""
    def do_POST(self):
        self.rfile.read(int(self.headers.get("content-length") or 0))
        self._send(json.dumps(INIT).encode())

    def do_GET(self):
        self._send(b"{}")

    def _send(self, body):
        self.send_response(200); self.send_header("content-type", "application/json"); self.send_header("content-length", str(len(body)))
        self.end_headers(); self.wfile.write(body)

    def log_message(self, *a):
        pass


def _serve(tls=None):
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), _Init)
    if tls is not None:
        srv.socket = tls.wrap_socket(srv.socket, server_side=True)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv


def _stop(srv):
    srv.shutdown(); srv.server_close()


# G2: the /etc/hosts resolver input reaches the record (RM5) and a test redirect makes the record non-live (RM4)
HFN = D.hosts_file_names                                       # the real parser, pointed at fixture hosts files
HOSTS_BAD = SCRATCH / "hosts.redirect"; HOSTS_BAD.write_text("127.0.0.1 other.example\n192.0.2.10 localhost  # fixture\n")
HOSTS_OK = SCRATCH / "hosts.clean"; HOSTS_OK.write_text("127.0.0.1 other.example\n# 192.0.2.10 localhost\n")
guarded("G2_hosts_parser", lambda: HFN("localhost", HOSTS_BAD) and HFN("LOCALHOST.", HOSTS_BAD) and not HFN("localhost", HOSTS_OK)
        and not HFN("local", HOSTS_BAD) and not HFN("192.0.2.10", HOSTS_BAD) and not HFN("x", SCRATCH / "no-hosts"))


def _hosts_default_path():
    """H3 (round 4): the production DEFAULT path is /etc/hosts. A name /etc/hosts carries (read here, at test time) must be found by
    the no-path call, and the no-path answer must equal the explicit-path answer for it and for an absent name."""
    names = [t for ln in pathlib.Path("/etc/hosts").read_text().splitlines() for t in ln.split("#", 1)[0].split()[1:]]
    absent = "zz-ocu-absent.invalid"
    return (bool(names) and HFN(names[0]) is True and HFN(names[0]) == HFN(names[0], "/etc/hosts")
            and HFN(absent) is False and HFN(absent) == HFN(absent, "/etc/hosts") and absent not in names)


guarded("H3_hosts_default_path_is_etc_hosts", _hosts_default_path)

# H4 (round 4): every driver-input name / prefix / PYTHON* member, one positive and one near-miss negative each
PIN_DRIVER_NAMES = frozenset({"SSL_CERT_FILE", "SSL_CERT_DIR", "SSLKEYLOGFILE", "HOSTALIASES", "RES_OPTIONS", "LOCALDOMAIN", "GCONV_PATH"})
PIN_DRIVER_PREFIXES = ("LD_", "OPENSSL_")
PY_FAMILY = ("PYTHONPATH", "PYTHONHOME", "PYTHONSTARTUP", "PYTHONUSERBASE", "PYTHONSAFEPATH", "PYTHONINSPECT", "PYTHONZZ")
DEI = D.driver_env_inputs
guarded("H4_pinned_driver_env_tables_equal_code", lambda: D.DRIVER_ENV_NAMES == PIN_DRIVER_NAMES and tuple(D.DRIVER_ENV_PREFIXES) == PIN_DRIVER_PREFIXES)
for _n in sorted(PIN_DRIVER_NAMES | D.DRIVER_ENV_NAMES):
    guarded(f"H4_driver_name_{_n}", lambda n=_n: DEI({n: "x"}, ignore_env=True) == [n] and DEI({n: "x"}, ignore_env=False) == [n]
            and DEI({"ZZ" + n: "x", n + "ZZ": "x"}, ignore_env=True) == [])
for _p in sorted(set(PIN_DRIVER_PREFIXES) | set(D.DRIVER_ENV_PREFIXES)):
    guarded(f"H4_driver_prefix_{_p}", lambda p=_p: DEI({p + "ZZ": "x"}, ignore_env=True) == [p + "ZZ"] and DEI({"ZZ" + p + "X": "x"}, ignore_env=True) == [])
for _n in PY_FAMILY:
    guarded(f"H4_python_family_{_n}", lambda n=_n: DEI({n: "x"}, ignore_env=False) == [n] and DEI({n: "x"}, ignore_env=True) == []
            and DEI({"ZZ" + n: "x"}, ignore_env=False) == [])


def _t02c_rec(hosts):
    srv = _serve()
    try:
        url = f"http://localhost:{srv.server_address[1]}/mcp"
        return _exec(tid="OC-02C", declared_server=lambda n: ({"url": url}, "fixture"), hosts_file_names=lambda h, path=None: HFN(h, hosts))
    finally:
        _stop(srv)


guarded("G2_hosts_entry_makes_record_not_live", lambda: (lambda r: r["verdict"] == D.PASS and r["live_evidence"] is False
        and r.get("test_redirects") == ["RESOLVER:/etc/hosts"])(_t02c_rec(HOSTS_BAD)))
guarded("G2_hosts_negative_control_stays_live", lambda: (lambda r: r["verdict"] == D.PASS and r["live_evidence"] is True
        and "test_redirects" not in r)(_t02c_rec(HOSTS_OK)))


def _redir_test():
    D.EXTRA.setdefault("test_redirects", []).append("ZZ:fixture-redirect")
    return D.PASS, "redirected ok", "fake"


D.TESTS["ZZ-REDIR"] = ("fake redirecting test (units)", _redir_test)
guarded("G2_any_test_redirect_makes_record_not_live", lambda: (lambda r: r["verdict"] == D.PASS and r["live_evidence"] is False
        and r["test_redirects"] == ["ZZ:fixture-redirect"])(_exec(tid="ZZ-REDIR")))
# N5: the F9 ancestor check is re-run after every iteration; a config that appears mid-run makes the record BLIND
guarded("N5_config_appearing_mid_run_is_BLIND", lambda: (lambda r: r["verdict"] == D.BLIND and _obs(r) == "project_config_appeared"
        and r["identity"]["project_configs_appeared"] == ["/zz-ocu/opencode.json"])(_exec(cwd_project_configs=lambda d: ["/zz-ocu/opencode.json"])))

# G3 (RM6): driver_env_inputs() WITHOUT ignore_env reads sys.flags; run in fresh interpreters with and without -I (under the fence)
RM6_PROBE = SCRATCH / "rm6_probe.py"
RM6_PROBE.write_text("import importlib.util, json, os, sys\nos.environ['OC_HOME'] = sys.argv[2]\n"
                     "s = importlib.util.spec_from_file_location('d', sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)\n"
                     "print(json.dumps(m.driver_env_inputs({'PYTHONPATH': '/zz-ocu'})))\n")
RM6_LOG = SCRATCH / "rm6.fence.log"


def _driver_inputs_default(flags):
    r = subprocess.run([sys.executable, *flags, str(FENCE), str(RM6_PROBE), str(DRV), FIXHOME], capture_output=True, text=True, timeout=120,
                       env={"PATH": "/usr/bin:/bin", "OCM_FENCE_LOG": str(RM6_LOG)}, cwd=SCRATCH)
    return json.loads(r.stdout.strip().splitlines()[-1])


_NOISO = ["-s"] + (["-P"] if sys.version_info >= (3, 11) else [])
guarded("G3_RM6_python_env_named_when_not_isolated", lambda: _driver_inputs_default(_NOISO) == ["PYTHONPATH"])
guarded("G3_RM6_python_env_ignored_under_I", lambda: _driver_inputs_default(["-I"]) == [] and not (RM6_LOG.exists() and RM6_LOG.read_text()))


# G3 (RM9): the TLS peer certificate digest is recorded (loopback TLS fixture, throwaway self-signed certificate)
def _tls_peer_digest():
    key, crt = SCRATCH / "tls.key", SCRATCH / "tls.crt"
    subprocess.run(["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes", "-keyout", str(key),
                    "-out", str(crt), "-days", "1", "-subj", "/CN=localhost", "-addext", "subjectAltName=IP:127.0.0.1,DNS:localhost"],
                   check=True, capture_output=True, timeout=60, env={"PATH": "/usr/bin:/bin"})
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); tls.load_cert_chain(crt, key)
    want = hashlib.sha256(ssl.PEM_cert_to_DER_cert(crt.read_text())).hexdigest()
    got = {}
    for scheme, srv in (("https", _serve(tls)), ("http", _serve())):
        saved, old = D.declared_server, os.environ.get("SSL_CERT_FILE")
        try:
            os.environ["SSL_CERT_FILE"] = str(crt)
            D.declared_server = lambda n, u=f"{scheme}://127.0.0.1:{srv.server_address[1]}/mcp": ({"url": u}, "fixture")
            D.EXTRA.clear()
            got[scheme] = (D.t02c()[0], D.EXTRA.get("tls_peer_cert_sha256"))
        finally:
            D.declared_server = saved; _stop(srv)
            if old is None:
                os.environ.pop("SSL_CERT_FILE", None)
            else:
                os.environ["SSL_CERT_FILE"] = old
    D.EXTRA.clear()
    return got == {"https": (D.PASS, want), "http": (D.PASS, "none (plain http)")}


guarded("G3_RM9_tls_peer_digest_recorded", _tls_peer_digest)


# G4 (RM8): the loopback probe never goes through an ambient proxy (a dead proxy: honouring it fails; control: urllib's default does)
def _closed_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); p = s.getsockname()[1]; s.close()
    return p


def _proxy_bypassed():
    keys = ("http_proxy", "HTTP_PROXY", "no_proxy", "NO_PROXY", "all_proxy", "ALL_PROXY")
    saved = {k: os.environ.get(k) for k in keys}
    srv = _serve()
    try:
        for k in keys:
            os.environ.pop(k, None)
        os.environ["http_proxy"] = os.environ["HTTP_PROXY"] = f"http://127.0.0.1:{_closed_port()}"
        m = load()                                              # the probe opener is built at import, under the ambient proxy
        status = m.http_get(srv.server_address[1], "/x")[0]
        try:
            urllib.request.build_opener().open(f"http://127.0.0.1:{srv.server_address[1]}/x", timeout=4).close(); control = "reached"
        except OSError:
            control = "proxied"
    finally:
        _stop(srv)
        for k, v in saved.items():
            os.environ.pop(k, None)
            if v is not None:
                os.environ[k] = v
    return status == 200 and control == "proxied"


guarded("G4_RM8_loopback_probe_bypasses_ambient_proxy", _proxy_bypassed)

# G6: under OC_HOME the operator's XDG_RUNTIME_DIR never reaches the child (dropped and named); default runs still pass it
RT = {"XDG_RUNTIME_DIR": f"/run/user/{os.getuid()}", "PATH": "/bin"}
guarded("G6_runtime_dir_dropped_under_oc_home", lambda: "XDG_RUNTIME_DIR" not in D.child_env_base(dict(RT))
        and "XDG_RUNTIME_DIR" in D.run_context(environ=dict(RT), cfg=NOFILE, project_configs=NOCFG)["child_env"]["dropped_names"])
guarded("G6_negative_control_default_run_passes_runtime_dir",
        lambda: load(oc_home=False).child_env_base(dict(RT)).get("XDG_RUNTIME_DIR") == RT["XDG_RUNTIME_DIR"])
# N8 (kept conservative on purpose): an EMPTY XDG value is a redirect (false non-live, never a false live)
guarded("N8_empty_xdg_is_a_redirect", lambda: D.target_redirects_env(dict(BASE_ENV, XDG_CONFIG_HOME=""), REAL_HOME) == ["XDG_CONFIG_HOME"]
        and D.target_redirects_env(dict(BASE_ENV, XDG_RUNTIME_DIR=""), REAL_HOME) == ["XDG_RUNTIME_DIR"])

# ======================= G5: a positive control for EVERY fence branch (probes are side-effect free even with the fence off) ======
PROBE_LOG = SCRATCH / "fence.probes.log"
EMPTY = SCRATCH / "empty-path"; EMPTY.mkdir()


def _probe_lines():
    return PROBE_LOG.read_text().splitlines() if PROBE_LOG.exists() else []


def _refused(fn, kind):
    """fn() raises PermissionError AND the fence logs exactly one `kind` line (to the probe log, never the main log)."""
    n0, saved = len(_probe_lines()), os.environ["OCM_FENCE_LOG"]
    os.environ["OCM_FENCE_LOG"] = str(PROBE_LOG)
    try:
        fn(); raised = False
    except PermissionError:
        raised = True
    except OSError:                                          # e.g. FileNotFoundError: the call got past the fence
        raised = False
    finally:
        os.environ["OCM_FENCE_LOG"] = saved
    lines = _probe_lines()
    return raised and len(lines) == n0 + 1 and lines[-1].split("\t", 1)[0] == kind


def _popen(argv, **kw):                                      # PATH and cwd are an EMPTY dir: nothing can be found or started
    subprocess.Popen(argv, env={"PATH": str(EMPTY)}, cwd=EMPTY, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, **kw).wait(10)


def _closed(kind=socket.SOCK_STREAM, fam=socket.AF_INET):  # a CLOSED socket: connect/send fail with EBADF if the fence lets them by
    s = socket.socket(fam, kind); s.close()
    return s


def _system(cmd):                                           # os.system ON PURPOSE: it probes the fence's os.system branch (fixed literal)
    old = os.environ.get("PATH"); os.environ["PATH"] = str(EMPTY)
    try:
        os.system(cmd)
    finally:
        os.environ.pop("PATH", None)
        if old is not None:
            os.environ["PATH"] = old


FH = REAL_HOME
PROBES = [(f"open_state_dir_{i}", (lambda d=d: open(os.path.join(d, "zz-ocu-probe"))), "open") for i, d in enumerate(fence._DIRS)]
PROBES += [(f"listdir_state_dir_{i}", (lambda d=d: os.listdir(os.path.join(d, "zz-ocu-noexist"))), "os.listdir") for i, d in enumerate(fence._DIRS)]
PROBES += [
    ("scandir_state_dir", lambda: os.scandir(os.path.join(fence._DIRS[-1], "zz-ocu-noexist")), "os.scandir"),
    ("open_claude_prefix_dir", lambda: open(os.path.join(FH, ".claude-zz-ocu-noexist", "x")), "open"),
    ("open_claude_prefix_file", lambda: open(os.path.join(FH, ".claude.zz-ocu-noexist.json")), "open"),
    ("popen_opencode", lambda: _popen(["opencode", "--version"]), "subprocess.Popen"),
    ("popen_claude_star", lambda: _popen(["claude-zz"]), "subprocess.Popen"),
    ("popen_pi", lambda: _popen(["pi"]), "subprocess.Popen"),
    ("popen_under_dot_opencode", lambda: _popen([os.path.join(FH, ".opencode/bin/zz-ocu-noexist")]), "subprocess.Popen"),
    ("popen_wrapper_env", lambda: _popen(["env", "opencode"]), "subprocess.Popen"),
    ("popen_wrapper_timeout", lambda: _popen(["timeout", "5", "pi"]), "subprocess.Popen"),
    ("popen_shell_c", lambda: _popen(["sh", "-c", "claude --zz"]), "subprocess.Popen"),
    ("popen_shell_true", lambda: _popen("pi --zz", shell=True), "subprocess.Popen"),
    ("popen_shell_lc_cluster", lambda: _popen(["bash", "-lc", "pi --zz"]), "subprocess.Popen"),
    ("popen_shell_script_under_dot_opencode", lambda: _popen(["sh", os.path.join(FH, ".opencode/bin/zz-ocu-noexist")]), "subprocess.Popen"),
    ("popen_shell_opt_value_then_script", lambda: _popen(["bash", "-o", "pipefail", os.path.join(FH, ".opencode/bin/zz-ocu-noexist")]),
     "subprocess.Popen"),
    ("popen_busybox_applet", lambda: _popen(["busybox", "opencode"]), "subprocess.Popen"),
    ("posix_spawn_prog", lambda: os.posix_spawn("/nonexistent/zz-ocu/pi", ["pi"], {}), "os.posix_spawn"),
    ("posix_spawn_wrapped", lambda: os.posix_spawn("/nonexistent/zz-ocu/env", ["env", "opencode"], {}), "os.posix_spawn"),
    ("execv_prog", lambda: os.execv("/nonexistent/zz-ocu/claude", ["claude"]), "os.exec"),
    ("os_system", lambda: _system("pi --zz"), "os.system"),
    ("connect_non_loopback", lambda: _closed().connect(("192.0.2.1", 9)), "socket.connect"),
    ("connect_ex_non_loopback", lambda: _closed().connect_ex(("192.0.2.1", 9)), "socket.connect"),
    ("connect_v6_non_loopback", lambda: _closed(fam=socket.AF_INET6).connect(("2001:db8::1", 9, 0, 0)), "socket.connect"),
    ("sendto_non_loopback", lambda: _closed(socket.SOCK_DGRAM).sendto(b"x", ("192.0.2.1", 9)), "socket.sendto"),
    ("sendmsg_non_loopback", lambda: _closed(socket.SOCK_DGRAM).sendmsg([b"x"], [], 0, ("192.0.2.1", 9)), "socket.sendmsg"),
    ("getaddrinfo_name", lambda: socket.getaddrinfo("zz-ocu.invalid", None, flags=socket.AI_NUMERICHOST), "socket.getaddrinfo"),
    ("getaddrinfo_loopback_lookalike", lambda: fence._hook("socket.getaddrinfo", ("127.evil.example", 80, 0, 0, 0, 0)), "socket.getaddrinfo"),
    ("gethostbyname", lambda: socket.gethostbyname("192.0.2.1"), "socket.gethostbyname"),
    ("gethostbyaddr", lambda: fence._hook("socket.gethostbyaddr", ("192.0.2.1",)), "socket.gethostbyaddr"),
    ("getnameinfo", lambda: socket.getnameinfo(("192.0.2.1", 9), socket.NI_NUMERICHOST | socket.NI_NUMERICSERV), "socket.getnameinfo"),
]
for _n, _fn, _kind in PROBES:
    guarded(f"G5_fence_refuses_{_n}", lambda f=_fn, k=_kind: _refused(f, k))


def _fence_allows():
    """Negative controls: loopback literals, `localhost`, ordinary programs and carriers that only MENTION a name pass, unlogged."""
    n0, s = len(_probe_lines()), _closed()
    for ev, a in (("socket.getaddrinfo", ("localhost", 80, 0, 0, 0, 0)), ("socket.getaddrinfo", ("127.0.0.1", 80, 0, 0, 0, 0)),
                  ("socket.getaddrinfo", ("::1", 80, 0, 0, 0, 0)), ("socket.connect", (s, ("127.0.0.2", 9))),
                  ("socket.connect", (s, ("::ffff:127.0.0.1", 9, 0, 0))), ("socket.sendto", (s, None)),
                  ("subprocess.Popen", ("/bin/sh", ["sh", "-c", "pip install x && echo opencode-free"], None, None)),
                  ("subprocess.Popen", (None, ["python3", "-c", "pass"], None, None)), ("open", (str(SCRATCH / "x"), "r", 0)),
                  # a shell running a SCRIPT whose DATA arguments name opencode (the OC-10 engine call shape) is not a start of opencode
                  ("subprocess.Popen", (None, ["bash", str(SCRATCH / "engine.sh"), "--root", "/r", "wire", "--agent", "opencode"], None, None))):
        fence._hook(ev, a)
    return len(_probe_lines()) == n0


guarded("G5_fence_negative_controls_allowed", _fence_allows)


def _guard_is_per_thread():
    """A hook busy in one thread never lets ANOTHER thread's forbidden open through."""
    out, saved = [], os.environ["OCM_FENCE_LOG"]

    def other():
        try:
            open(os.path.join(fence._DIRS[1], "zz-ocu-thread")); out.append("opened")
        except PermissionError:
            out.append("refused")
        except OSError:
            out.append("opened")
    os.environ["OCM_FENCE_LOG"] = str(PROBE_LOG)
    fence._state.busy = True
    try:
        t = threading.Thread(target=other); t.start(); t.join(10)
    finally:
        fence._state.busy = False; os.environ["OCM_FENCE_LOG"] = saved
    return out == ["refused"]


guarded("G5_fence_guard_is_per_thread", _guard_is_per_thread)


def _symlinked_state_dir():
    """A state dir under a symlinked parent (~/.config -> elsewhere) and a ~/.claude* path under a symlinked HOME are refused by
    their resolved paths: a fence COPY is loaded with the passwd home pointed at a fixture link (the operator's home is not touched)."""
    fh, el, hl = SCRATCH / "fakehome", SCRATCH / "elsewhere", SCRATCH / "homelink"
    (el / "opencode").mkdir(parents=True); fh.mkdir(); (fh / ".config").symlink_to(el); hl.symlink_to(fh)
    real = pwd.getpwuid
    pwd.getpwuid = lambda uid: type("P", (), {"pw_dir": str(hl)})()
    try:
        sp = importlib.util.spec_from_file_location("ocm_fence_copy", FENCE)
        f2 = importlib.util.module_from_spec(sp); sp.loader.exec_module(f2)
    finally:
        pwd.getpwuid = real
    return (f2.forbidden_path(str(hl / ".config/opencode/x")) and f2.forbidden_path(str(el / "opencode/x"))
            and f2.forbidden_path(str(fh / ".claude-zz/x")) and not f2.forbidden_path(str(el / "other")) and not f2.forbidden_path(str(fh / "notes")))


guarded("G5_fence_symlinked_state_dir_refused", _symlinked_state_dir)

# ======================= round 4 (structural): fence + driver-input lists, one positive and one negative control PER MEMBER =========
# Each pinned list must equal the code's table; the controls iterate the UNION (a member dropped from the code keeps its controls,
# which then fail). Every probe calls the fence hook directly: nothing is opened, started, resolved or sent.


def _allowed(event, args):
    n0, saved = len(_probe_lines()), os.environ["OCM_FENCE_LOG"]
    os.environ["OCM_FENCE_LOG"] = str(PROBE_LOG)
    try:
        fence._hook(event, args)
        ok = True
    except PermissionError:
        ok = False
    finally:
        os.environ["OCM_FENCE_LOG"] = saved
    return ok and len(_probe_lines()) == n0


def _hk(event, args):
    return lambda: fence._hook(event, args)


def _pop(argv):
    return ("subprocess.Popen", (None, list(argv), None, None))


PIN_PROGS = ("opencode", "pi")
PIN_PKG_NAMES = frozenset({"pi", "opencode", "pi-coding-agent", "opencode-ai"})
PIN_SHELLS = frozenset({"sh", "bash", "dash", "zsh", "ksh", "mksh", "fish"})          # busybox is NOT a shell here: fully checked
PIN_SHELL_VALUE_OPTS = frozenset({"--rcfile", "--init-file"})
SHELL_VALUE_FORMS = sorted(PIN_SHELL_VALUE_OPTS) + ["-o", "+o", "-O", "+O", "-eo", "+eO", "-xo"]   # clusters: the o/O rule
PIN_PY_VALUE_CHARS = "WX"
PIN_NODE_CODE_OPTS = frozenset({"-e", "-p", "--eval", "--print"})
PIN_DENO_RUNNING = frozenset({"task", "test", "serve", "bench", "compile", "repl", "jupyter", "x", "eval", "run", "install"})
PIN_PKGMGRS = frozenset({"pnpm", "pnpx", "npx", "bunx", "yarn", "npm", "bun"})
PIN_DIRS = (".config/opencode", ".local/share/opencode", ".cache/opencode", ".local/state/opencode", ".opencode", ".pi")
guarded("R5_pinned_fence_tables_equal_code", lambda: tuple(fence._PROGS) == PIN_PROGS and fence._PKG_NAMES == PIN_PKG_NAMES
        and fence._SHELLS == PIN_SHELLS and fence._SHELL_VALUE_OPTS == PIN_SHELL_VALUE_OPTS and fence._PY_VALUE_CHARS == PIN_PY_VALUE_CHARS
        and fence._NODE_CODE_OPTS == PIN_NODE_CODE_OPTS and fence._DENO_RUNNING == PIN_DENO_RUNNING and fence._PKGMGRS == PIN_PKGMGRS
        and tuple(os.path.relpath(d, REAL_HOME) for d in fence._DIRS[:len(PIN_DIRS)]) == PIN_DIRS)
_P = lambda argv: _refused(_hk(*_pop(argv)), "subprocess.Popen")      # noqa: E731
_A = lambda argv: _allowed(*_pop(argv))                                 # noqa: E731
_OCJS = os.path.join(REAL_HOME, ".opencode/bin/zz-ocu.js")
_APP = str(SCRATCH / "app.js")
_CODE = "import os; os.execvp('opencode', ['opencode'])"

# ---- F3: DEFAULT-DENY of every program that is not a parsed family: every argument is checked, whatever the wrapper is called.
WRAPPERS = ["env", "timeout", "nice", "nohup", "stdbuf", "setsid", "ionice", "chrt", "taskset", "time", "xargs", "sudo", "doas", "exec",
            "command", "flock", "unshare", "nsenter", "runuser", "su", "script", "watch", "strace", "ltrace",
            "bwrap", "systemd-run", "firejail", "setpriv", "prlimit", "faketime", "xvfb-run", "dbus-run-session", "tmux", "valgrind",
            "chroot", "catchsegv", "busybox", "zz-renamed-wrapper", "/usr/local/bin/zz-mywrap", "my.wrap-2"]
for _w in WRAPPERS:
    _b = os.path.basename(_w)
    guarded(f"R5_wrapper_{_b}_refuses_forbidden_argument_any_form", lambda w=_w: _P([w, "opencode", "run"]) and _P([w, "--opt=x", "pi"])
            and _P([w, "-c", "opencode run"]) and _P([w, "--cmd=opencode"]) and _P([w, "x", "sh -c 'opencode'"]) and _P([w, _OCJS]))
    guarded(f"R5_wrapper_{_b}_negative_true_allowed", lambda w=_w: _A([w, "true"]) and _A([w, "--opt=x", "echo", "hi"]))

# ---- shells: every value option form, in every member (RV4_12 +O); the script name and option values are checked
for _sh in sorted(PIN_SHELLS | getattr(fence, "_SHELLS", frozenset())):
    for _o in SHELL_VALUE_FORMS:
        guarded(f"R5_shell_{_sh}_valueopt_{_o}_script_opencode_refused", lambda s=_sh, o=_o: _P([s, o, "extglob", "opencode"])
                and _P([s, o, "opencode", "-c", "true"]))
        guarded(f"R5_shell_{_sh}_valueopt_{_o}_negative", lambda s=_sh, o=_o: _A([s, o, "extglob", str(SCRATCH / "engine.sh"), "--agent", "opencode"]))
    guarded(f"R5_shell_{_sh}_c_cluster_forms_refused", lambda s=_sh: _P([s, "-c", "opencode --x"]) and _P([s, "-ec", "opencode"])
            and _P([s, "-xc", "x; pi"]) and _P([s, "-o", "pipefail", "-c", "opencode"]))
    # round 5 (mutant FN_shell_c_cluster_missed survived): in command mode the arguments AFTER the command string become $0, $1 ...,
    # so `bash -lc 'exec "$0"' opencode` runs opencode; a cluster holding c must switch to command mode (every word checked)
    guarded(f"R5_shell_{_sh}_c_cluster_positional_program_refused", lambda s=_sh: _P([s, "-lc", 'exec "$0"', "opencode"])
            and _P([s, "-ec", 'exec "$1"', "x", "pi"]) and _P([s, "-xc", 'exec "$@"', "claude-zz"]))
    guarded(f"R5_shell_{_sh}_negative_echo_and_script_data", lambda s=_sh: _A([s, "-c", "echo hi"]) and _A([s, "-ec", "echo opencode-free"])
            and _A([s, str(SCRATCH / "engine.sh"), "--agent", "opencode"]))

# ---- python: clusters, attached and = values, module spellings (F1); the value-taking options are generated from the table
for _l in ("python", "python3", "python3.12", "/usr/bin/python3"):
    _b = os.path.basename(_l)
    _code_forms = [["-c", _CODE], ["-c" + _CODE], ["-Ic", _CODE], ["-Ic" + _CODE], ["-IEsc", _CODE], ["-Bc", "import opencode_ai"],
                   ["-m", "opencode_ai"], ["-mopencode_ai"], ["-Im", "opencode_ai"], ["-Impi_coding_agent"], [_OCJS]]
    _code_forms += [[f"-{v}", "ignore", "-c", _CODE] for v in PIN_PY_VALUE_CHARS] + [[f"-{v}ignore", "-c", _CODE] for v in PIN_PY_VALUE_CHARS]
    for _j, _f in enumerate(_code_forms):
        guarded(f"R5_python_{_b}_form{_j}_refused", lambda l=_l, f=_f: _P([l] + f))
    for _v in PIN_PY_VALUE_CHARS:   # the value of a value option is not the script: `-W opencode app.py` is allowed only as data
        guarded(f"R5_python_{_b}_valueopt_{_v}_negative", lambda l=_l, v=_v: _A([l, f"-{v}", "ignore", _APP, "opencode"]) and _A([l, f"-{v}x", _APP]))
    guarded(f"R5_python_{_b}_negatives", lambda l=_l: _A([l, "-c", "print(1)"]) and _A([l, "-Ic", "print('opencode-free')"])
            and _A([l, "-m", "http_server_zz", "opencode_ai"]) and _A([l, _APP, "opencode"]))

# ---- node: code options in every form (separate, attached cluster, =), value options consume their value
for _l in ("node", "nodejs"):
    for _o in sorted(PIN_NODE_CODE_OPTS):
        guarded(f"R5_node_{_l}_codeopt_{_o}_forms_refused", lambda l=_l, o=_o: _P([l, o, "require('child_process').exec('opencode')"])
                and (_P([l, f"{o}=require('opencode-ai')"]) if o.startswith("--") else _P([l, f"{o}e", "x('opencode')"])))
    guarded(f"R5_node_{_l}_script_and_negatives", lambda l=_l: _P([l, _OCJS]) and _P([l, "--require", "x", _OCJS]) and _P([l, "-r", "opencode-ai", _APP])
            and _P([l, "--title", "opencode", _APP]) and _A([l, _APP, "opencode"]) and _A([l, "-e", "console.log(1)"]) and _A([l, "--title", "zz", _APP]))

# ---- deno and bun subcommands (F2)
guarded("R5_deno_subcommands_refused", lambda: all(_P(a) for a in (["deno", "run", "-A", "npm:opencode-ai"], ["deno", "eval", _CODE],
        ["deno", "run", _OCJS], ["deno", "x", "opencode-ai"], ["deno", "run", "--allow-all", "jsr:@zz/opencode"], ["deno", "task", "opencode"])))
for _sub in sorted(PIN_DENO_RUNNING | getattr(fence, "_DENO_RUNNING", frozenset())):
    guarded(f"R5_deno_{_sub}_package_refused", lambda s=_sub: _P(["deno", s, "-A", "npm:opencode-ai"]) and _P(["deno", s, _OCJS]))
guarded("R5_deno_negatives", lambda: _A(["deno", "run", "-A", _APP, "opencode"]) and _A(["deno", "fmt", "opencode.json"]) and _A(["deno", "--version"]))
guarded("R5_bun_subcommands_refused", lambda: all(_P(a) for a in (["bun", "run", "opencode"], ["bun", "x", "opencode-ai"], ["bun", "exec", "opencode run"],
        ["bun", _OCJS], ["bun", "-e", _CODE], ["bunx", "opencode-ai"])))
guarded("R5_bun_negatives", lambda: _A(["bun", "run", "build"]) and _A(["bun", "install", "opencode-ai"]) and _A(["bun", _APP, "opencode"]))

# ---- package managers: every package-spec spelling (RV4_13 multi-@), options and subcommands; inert subcommands are data
SPECS = ["opencode", "opencode-ai", "opencode-ai@latest", "opencode-ai@1@x", "opencode-ai@1.2.3", "npm:opencode-ai", "@sst/opencode",
         "@anthropic-ai/claude-code", "@mariozechner/pi-coding-agent", "pi", "Claude-Code", "OPENCODE-AI"]
for _l in sorted(PIN_PKGMGRS | getattr(fence, "_PKGMGRS", frozenset())):
    for _j, _sp in enumerate(SPECS):
        guarded(f"R5_pkg_{_l}_spec{_j}_refused", lambda l=_l, sp=_sp: _P([l, "exec", sp]) and _P([l, "x", sp]) and _P([l, "dlx", sp])
                and _P([l, "-y", sp]) and _P([l, "--package", sp, "x"]) and _P([l, f"--package={sp}", "x"]) and _P([l, "-p", sp, "x"]))
    guarded(f"R5_pkg_{_l}_call_and_bare_run_refused", lambda l=_l: _P([l, "--call=opencode"]) and _P([l, "-c", "opencode run"])
            and _P([l, "opencode"]))
    guarded(f"R5_pkg_{_l}_negatives", lambda l=_l: (l in ("npx", "bunx", "pnpx") or _A([l, "install", "opencode-ai"]) and _A([l, "run", "build"])) and _A([l, "-y", "prettier", "opencode.json", "pi.txt"])
            and _A([l, "--package=prettier", "-p", "eslint", "prettier"]))

# ---- code-token class (RV4_14): a path to the state dirs inside code, in every spelling, is refused
for _j, _path in enumerate([REAL_HOME + "/.opencode/bin/x", "~/.opencode/bin/x", "$HOME/.opencode/bin/x", "${HOME}/.pi/agent/x",
                            REAL_HOME + "/.config/opencode/opencode.json", "~/.claude/settings.json"]):
    guarded(f"R5_code_token_path_{_j}_refused", lambda p=_path: _P(["python3", "-c", f"import os;os.execv('{p}',['x'])"])
            and _P(["node", "-e", f"require('fs').readFileSync(\"{p}\")"]) and _P(["sh", "-c", f"cat {p}"]))
guarded("R5_code_token_negative_other_paths", lambda: _A(["python3", "-c", "open('/tmp/opencode.json')"]) and _A(["sh", "-c", "cat ~/notes.txt"]))

# ---- F5: a bare name is resolved through the started process's PATH; a symlink renamed to anything still resolves to the binary
_FB = SCRATCH / "fakebin"; _FB.mkdir(exist_ok=True)
_REAL = SCRATCH / "realbin"; _REAL.mkdir(exist_ok=True)
(_REAL / "opencode").write_text("#!/bin/sh\nexit 0\n"); (_REAL / "opencode").chmod(0o755)
(_REAL / "harmless").write_text("#!/bin/sh\nexit 0\n"); (_REAL / "harmless").chmod(0o755)
for _nm, _t in (("oc-alias", "opencode"), ("ok-alias", "harmless")):
    if not (_FB / _nm).exists():
        os.symlink(_REAL / _t, _FB / _nm)
guarded("R5_F5_path_resolved_symlink_alias_refused", lambda: fence.forbidden_prog("oc-alias", str(_FB))
        and _refused(_hk("subprocess.Popen", (None, ["oc-alias", "run"], None, {"PATH": str(_FB)})), "subprocess.Popen")
        and _refused(_hk("subprocess.Popen", (None, ["env", "oc-alias"], None, {"PATH": str(_FB)})), "subprocess.Popen"))
guarded("R5_F5_path_resolved_negative", lambda: not fence.forbidden_prog("ok-alias", str(_FB))
        and _allowed("subprocess.Popen", (None, ["ok-alias"], None, {"PATH": str(_FB)})) and not fence.forbidden_prog("oc-alias", str(EMPTY)))

# ---- each layer of _word_forbidden on its own: an input only THAT layer turns into the state-dir path ~/.pi (no layer but the
#      named one yields an absolute path; ".pi" is not a forbidden program name, so only forbidden_path can fire)
_TR = f"/a,b/../..{fence._HOME}"
for _bad, _good, _lbl in ((f"--x={_TR}/.pi", f"--x={_TR}/.pj", "eq_value_only"),
                          (f"'{_TR}/.pi'", f"'{_TR}/.pj'", "quoted_shell_word_only"),
                          ("x,~/.pi", "x,~/.pj", "slash_token_only")):
    guarded(f"R5_word_layer_{_lbl}_refused", lambda b=_bad: fence._word_forbidden(b, str(EMPTY)))
    guarded(f"R5_word_layer_{_lbl}_negative", lambda g=_good: not fence._word_forbidden(g, str(EMPTY)))
guarded("R5_pkg_scheme_stripped", lambda: fence._pkg_forbidden("npm:opencode-ai") and fence._pkg_forbidden("jsr:claude-x")
        and not fence._pkg_forbidden("npm:left-pad"))

# ---- F4: every path-bearing audit event on every state dir is refused; the same event on a scratch path is allowed
_EV = {"os.remove": 1, "os.rmdir": 1, "os.mkdir": 1, "os.chmod": 1, "os.chown": 1, "os.utime": 1, "os.truncate": 1, "os.chflags": 1,
       "os.setxattr": 1, "os.removexattr": 1, "os.getxattr": 1, "os.listxattr": 1, "os.chdir": 1, "glob.glob": 1, "os.walk": 1,
       "shutil.rmtree": 1, "os.rename": 2, "os.link": 2, "os.symlink": 2, "shutil.copyfile": 2, "shutil.copytree": 2, "shutil.move": 2,
       "shutil.copymode": 2, "shutil.copystat": 2}
for _e, _np in sorted(_EV.items()):
    for _i, _rel in enumerate(PIN_DIRS + (".claude", ".claude.json", ".claude-zz")):
        _d = os.path.join(REAL_HOME, _rel, "zz-ocu")
        guarded(f"R5_event_{_e}_dir{_i}_refused", lambda e=_e, n=_np, d=_d: _refused(_hk(e, (d,) + ((str(SCRATCH / "a"),) if n == 2 else ())), e)
                and (n == 1 or _refused(_hk(e, (str(SCRATCH / "a"), d)), e)))
    guarded(f"R5_event_{_e}_scratch_negative", lambda e=_e, n=_np: _allowed(e, (str(SCRATCH / "x"),) + ((str(SCRATCH / "y"),) if n == 2 else ())))
guarded("R5_event_table_covers_review_list", lambda: {"os.remove", "os.rename", "os.chmod", "os.utime", "os.truncate", "os.mkdir", "os.symlink",
        "os.rmdir", "os.chown", "os.link"} <= set(fence._PATH_EVENTS))

# ---- network forms (kept from round 4)
LOOP_OK = ("127.0.0.1", "127.0.0.2", "127.255.255.254", "::1", "[::1]", "::1%lo", "::ffff:127.0.0.1", "::ffff:127.9.9.9", "localhost", "LOCALHOST")
LOOP_BAD = ("192.0.2.1", "::ffff:192.0.2.1", "::ffff:10.0.0.1", "2001:db8::1", "0.0.0.0", "::", "127.evil.example", "localhost.evil.example")
_S4 = _closed()
for _h in LOOP_OK:
    guarded(f"H5_loopback_form_{_h}_allowed", lambda h=_h: _allowed("socket.connect", (_S4, (h, 9))) and _allowed("socket.sendto", (_S4, (h, 9)))
            and _allowed("socket.sendmsg", (_S4, (h, 9))) and _allowed("socket.getaddrinfo", (h, 80, 0, 0, 0, 0)))
for _h in LOOP_BAD:
    guarded(f"H5_non_loopback_form_{_h}_refused", lambda h=_h: _refused(_hk("socket.connect", (_S4, (h, 9))), "socket.connect")
            and _refused(_hk("socket.sendto", (_S4, (h, 9))), "socket.sendto") and _refused(_hk("socket.sendmsg", (_S4, (h, 9))), "socket.sendmsg")
            and _refused(_hk("socket.getaddrinfo", (h, 80, 0, 0, 0, 0)), "socket.getaddrinfo"))
for _i, _rel in enumerate(PIN_DIRS):
    _d = os.path.join(REAL_HOME, _rel)
    guarded(f"H5_dir_{_i}_itself_refused_open_listdir_scandir", lambda d=_d: _refused(_hk("open", (d, "r", 0)), "open")
            and _refused(_hk("os.listdir", (d,)), "os.listdir") and _refused(_hk("os.scandir", (d,)), "os.scandir"))
    guarded(f"H5_dir_{_i}_sibling_negative_allowed", lambda d=_d: _allowed("open", (d + "zz-ocu-sibling", "r", 0)))
guarded("H5_unparseable_command_string_checked", lambda: _P(["sh", "-c", 'opencode "unterminated']) and _refused(_hk("os.system", ('pi "unterminated',)), "os.system")
        and _P(["env", 'opencode "x']))
guarded("H5_unparseable_command_string_negative", lambda: _A(["sh", "-c", 'echo "unterminated']) and _allowed("os.system", ('echo "x',)))
guarded("H6_launcher_nested_in_wrapper_shell_system", lambda: _P(["env", "npx", "-y", "opencode-ai"]) and _P(["sh", "-c", "npx -y opencode-ai; echo x"])
        and _refused(_hk("os.system", ("bun x opencode-ai",)), "os.system")
        and _refused(_hk("os.posix_spawn", ("/usr/bin/node", ["node", _OCJS], {})), "os.posix_spawn"))
guarded("H6_launcher_nested_negative", lambda: _A(["env", "npx", "-y", "prettier"]) and _allowed("os.system", ("npm install x",)))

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
