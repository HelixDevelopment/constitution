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

# ---- G1 (round 3): characterization corpus (§11.4.243). The PREVIOUS redactor (3b639a65 lines 75-77) is embedded VERBATIM
# below; every generated text whose value it fully removed must be fully removed by the new table. Removal is TRACKED per
# character (each output cell keeps the index of the input character it came from), so a value surviving anywhere in the output,
# whole or in part, is a failure. Values are fake (zz...).
OLD_REDACT = [re.compile(p, re.I) for p in (r"(password\s+)\S+", r"(bearer\s+)\S+", r"((?:api[_-]?key|token|secret|authorization)\s*[=:]\s*)\S+",
                                              r"(://[^/\s:@]+:)[^@\s]+(?=@)")]
OLD_LONGTOK = re.compile(r"\b(?:sk-|ghp_|xox[a-z]-)[A-Za-z0-9_-]{16,}\b|\b[A-Za-z0-9_-]{40,}\b")
OLD_ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


def old_clean(s):
    s = OLD_ANSI.sub("", s)
    for r in OLD_REDACT:
        s = r.sub(r"\1[REDACTED]", s)
    return OLD_LONGTOK.sub("[REDACTED]", s)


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


def _g1_corpus():
    new_steps = [(D.ANSI, False, "")] + [(rx, True, "[REDACTED]") for _, rx in D.CRED_RES]
    n = bad = 0
    for p in G1_PRE:
        for v in G1_VAL:
            t = p + v + " tail"
            if t.count(v) != 1 or not _removed(t, v, OLD_STEPS):
                continue
            n += 1
            ok = (_removed(t, v, new_steps) and "".join(c for c, _ in _track(t, new_steps)) == D.clean(t)
                  and "".join(c for c, _ in _track(t, OLD_STEPS)) == old_clean(t))
            bad += not ok
    print(f"INFO G1 corpus: {n} old-redacted texts, {bad} not removed by the new table")
    return n == G1_N and bad == 0


guarded("G1_old_redactor_subset_of_new_table_corpus", _g1_corpus)
guarded("G1_tracker_positive_control_sees_survivor", lambda: not _removed("hello zzFAKEzz tail", "zzFAKEzz", OLD_STEPS)
        and not _removed("x zzAB tail", "zzAB", [(re.compile("AB"), False, "")]) and _removed("password zzFAKEzz tail", "zzFAKEzz", OLD_STEPS))

# ---- H1 (round 4, structural): the corpus is generated PER OLD RULE. Every old rule (the 4 OLD_REDACT rows + OLD_LONGTOK) has a
# text family; a text is ATTRIBUTED to a rule when the old redactor WITHOUT that rule no longer removes the value. The attributed
# count per rule is pinned (an old rule with no attributed text fails by construction) and every old-redacted text must be
# removed by the new table. The URL family carries values with `/` `:` `%` `;` `,` `=` (round-2 leak: `https://u:pa/V@h`).
OLD_RULES = {"password_space": OLD_REDACT[0], "bearer_space": OLD_REDACT[1], "key_assign": OLD_REDACT[2], "url_userinfo": OLD_REDACT[3],
             "long_token": OLD_LONGTOK}
G1_URL = [(f"{sc}://{u}:{v}@h.example/x tail", v) for sc in ("https", "redis", "postgresql", "ftp") for u in ("u", "user.name", "a-b")
          for v in ("zzU1", "pa/zzU2", "zz:U3", "zz/U4/x", "zz%40U5", "zz;U6", "zz,U7}", "zz=U8")]
G1_TOK = [(f"{pre}{t} tail", t) for pre in ("key ", "x=", "(", "'", "\t")
          for t in [p + "zzT" + "A" * 16 for p in ("sk-", "ghp_", "xoxb-", "xoxp-")] + ["zzT" + "Q" * 40, "a_b-zzT" + "9" * 36]]
G1_RULE_N = {"password_space": 77, "bearer_space": 66, "key_assign": 220, "url_userinfo": 96, "long_token": 30}   # pinned per rule


def _g1_per_rule():
    new_steps = [(D.ANSI, False, "")] + [(rx, True, "[REDACTED]") for _, rx in D.CRED_RES]
    texts = [(p + v + " tail", v) for p in G1_PRE for v in G1_VAL] + G1_URL + G1_TOK
    per, bad = {k: 0 for k in OLD_RULES}, []
    for t, v in texts:
        if t.count(v) != 1 or not _removed(t, v, OLD_STEPS):
            continue
        for k, r in OLD_RULES.items():
            if not _removed(t, v, [s for s in OLD_STEPS if s[0] is not r]):
                per[k] += 1
        if not _removed(t, v, new_steps):
            bad.append(t)
    print(f"INFO G1 per-rule corpus: {per}, {len(bad)} not removed by the new table{': ' + repr(bad[:3]) if bad else ''}")
    return per == G1_RULE_N and all(per.values()) and not bad


guarded("H1_G1_corpus_per_old_rule_pinned_and_removed", _g1_per_rule)

# ---- H2 / H6 (round 4, structural): cases GENERATED from the tables the driver reads. The pinned copies below must equal the
# driver's tables (a new row or key word without a pinned entry fails); the cases iterate the UNION of pin and driver table (a
# member dropped from the driver still gets its cases, which then fail). Every row has positive cases, each value FORM
# (bare, double-quoted with a space, single-quoted with a space) and repeated / tab whitespace, and near-miss negatives that the
# row's own regex must not match. `row_alone` cases must be removed by that row ALONE (the row's claim), the rest by clean().
PIN_SHAPES = ("pem_private_key", "url_userinfo", "auth_scheme", "cookie_header", "scheme_value", "bearer_value", "key_space_value",
              "identified_by", "xml_key_element", "key_assign", "key_flag_value", "userinfo_bare", "short_p_attached", "known_token",
              "aws_key_id", "jwt", "long_token")
PIN_KEY_WORDS = ("password", "passwd", "passphrase", "pass", "pwd", "secret", "token", "apikey", "api_key", "api-key", "accesskey",
                 "access_key", "access-key", "privatekey", "private_key", "private-key", "credential", "credentials", "auth", "authorization")
PIN_BOUNDARYLESS = ("password", "passwd")
PIN_SPACE_EXCLUDED = ("auth",)
V = S
VFORMS = ("{V}", '"aa {V}"', "'aa {V}'")


def _kw():
    return sorted(set(PIN_KEY_WORDS) | set(getattr(D, "KEY_WORDS", ())))


def _space_kw():
    return sorted(set(_kw()) - set(PIN_SPACE_EXCLUDED) - set(getattr(D, "SPACE_KEY_EXCLUDED", {})))


def _camel(w):
    return "my" + w[0].upper() + w[1:]


def _row_cases():
    """{row: [(text, row_alone)]}"""
    f = lambda prefixes, forms=VFORMS: [(p + fm.format(V=V), True) for p in prefixes for fm in forms]   # noqa: E731
    sp = [x for w in _space_kw() for x in (f"{w} ", f"{w}\t\t", f"X_{w} ", f"x-{w}  ", f"{_camel(w)} ", f"{w.upper()} is ", f"the {w} was ")]
    return {
        "pem_private_key": [(f"-----BEGIN RSA PRIVATE KEY-----\nMIIE{V}\n-----END RSA PRIVATE KEY-----", True),
                            (f"-----BEGIN PRIVATE KEY-----\n{V}", True), (f"-----BEGIN OPENSSH PRIVATE KEY-----\n{V}\n-----END OPENSSH PRIVATE KEY-----", True)],
        "url_userinfo": [(t.format(V=V), True) for t in ("https://u:{V}@h/x", "https://u:pa/{V}@h/x", "redis://:a/{V}@h", "redis://:{V}@h:6379/0",
                                                          "ftp://u:a:{V}@h", "postgresql://u:{V}@h/db", "https://u.n:x/{V}/y@h", "s3://:%2F{V}@h")],
        "auth_scheme": f(["Authorization: ", "authorization=", "Proxy-Authorization: Basic ", "Authorization: Token ", "AUTHORIZATION : Digest ",
                          "authorization:\tBearer "], ("{V}",)) + [(f'Authorization: "{V}"', True)],
        "cookie_header": [(t.format(V=V), True) for t in ("Cookie: session={V}", "Set-Cookie: sid={V}; Path=/", "cookie:a=1; b={V}", "COOKIE :  x={V}")],
        "scheme_value": f(["X: Basic ", "x: digest ", "Negotiate  ", "basic\t"], ("{V}",)),
        "bearer_value": f(["Bearer ", "bearer\t\t", "X-Upstream: bearer  ", "BEARER "]),
        "key_space_value": f(sp),
        "identified_by": f(["IDENTIFIED BY ", "identified  by  ", "Identified\tBy\t", "ALTER USER u IDENTIFIED   BY "]),
        "xml_key_element": [(f"<{w}>{V}</{w}>", True) for w in _kw()] + [(f"<db_{w}>{V}</db_{w}>", True) for w in _kw()],
        "key_assign": f([x for w in _kw() for x in (f"{w}=", f"{w}: ", f"X_{w} = ", f'"{w}": ', f"{w.upper()}:", f"{_camel(w)}=")]),
        "key_flag_value": f([x for w in _kw() for x in (f"--{w} ", f"-{w} ", f"--db-{w}  ")]),
        "userinfo_bare": [(t.format(V=V), True) for t in ("user:{V}@host", "scp u.name:{V}@10.0.0.1:/x", "a-b:{V}@h.example", "x u%40:{V}@h")],
        "short_p_attached": [(t.format(V=V), True) for t in ("mysql -p{V}", "psql -u x -p{V} db")],
        "known_token": [(p + V + "A" * 10, True) for p in ("sk-", "ghp_", "gho_", "ghs_", "ghu_", "github_pat_", "glpat-", "xoxb-", "xoxp-", "AIza")],
        "aws_key_id": [(p + V.upper() + "AAAAAA", True) for p in ("AKIA", "ASIA")],
        "jwt": [(f"eyJhbGciOiJI.eyJzdWIiOiIx.{V}Sig", True), (f"x eyJ0eXAiOiJK.eyJpc3MiOiJh.{V}_-z", True)],
        "long_token": [(V + "b" * 30, True), ("a_b-" + V + "9" * 26, True)],
    }


ROW_NEG = {
    "pem_private_key": ["-----BEGIN PUBLIC KEY-----\nMIIB\n-----END PUBLIC KEY-----", "-----BEGIN CERTIFICATE-----"],
    "url_userinfo": ["https://example.com/a@b", "git@github.com:org/repo.git", "https://h.example:8443/x"],
    "auth_scheme": ["authorization required", "authorizations: 3"],
    "cookie_header": ["cookies: 3", "no cookie here"],
    "scheme_value": ["basic io", "a basic"],
    "bearer_value": ["bearers 3", "the bearer"],
    "key_space_value": ["passed 12 checks", "compass 3 points", "tokens 5", "a passwordless login", "bypass x", "secretary pool",
                        "auth failed", "--max-tokens 100", "password=", "secret: x"],
    "identified_by": ["identified bypass", "unidentified"],
    "xml_key_element": ["<passengers>3</passengers>", "<password/>", "<tokens>3</tokens>"],
    "key_assign": ["max_tokens=100", "passengers=3", "x=1"],
    "key_flag_value": ["--max-tokens 100", "--token-count 5", "--secret -x", "--password-file=/x"],
    "userinfo_bare": ["joe@example.com", "https://example.com/x@y", "git@github.com:org/r.git", "12:30 @home", "npx -y @scope/pkg"],
    "short_p_attached": ["mysql -p 3306", "a-pfoo"],
    "known_token": ["sk-short", "ghp_abc"],
    "aws_key_id": ["AKIA123", "XAKIAZQ9SECRETVAAAAAA"],
    "jwt": ["eyJ.a.b", "eyJabc"],
    "long_token": ["a" * 39],
}


def _row_rx(name):
    return dict(D.CRED_RES).get(name)


guarded("H2_pinned_shape_table_equals_driver", lambda: tuple(n for n, _ in D.CRED_SHAPES) == PIN_SHAPES)
guarded("H6_pinned_key_words_equal_driver", lambda: tuple(D.KEY_WORDS) == PIN_KEY_WORDS and tuple(D.BOUNDARYLESS_KEY_WORDS) == PIN_BOUNDARYLESS
        and tuple(sorted(D.SPACE_KEY_EXCLUDED)) == PIN_SPACE_EXCLUDED and all(len(r) > 20 for r in D.SPACE_KEY_EXCLUDED.values()))
guarded("H2_every_row_has_cases_and_negatives", lambda: set(_row_cases()) == set(PIN_SHAPES) == set(ROW_NEG)
        and all(len(c) >= 2 for c in _row_cases().values()))
for _row in PIN_SHAPES:
    def _row_pos(row=_row):
        rx, bad = _row_rx(row), []
        for t, alone in _row_cases()[row]:
            if V.upper() in D.clean(t).upper() or not has(t) or (alone and (rx is None or V.upper() in D._redact_one(rx, t).upper())):
                bad.append(t)
        if bad:
            print(f"INFO {row} leaks: {bad[:4]!r} (+{max(0, len(bad) - 4)})")
        return not bad
    guarded(f"H2_row_{_row}_every_form_redacted", _row_pos)
    guarded(f"H2_row_{_row}_near_miss_not_matched", lambda row=_row: _row_rx(row) is not None and not any(_row_rx(row).search(n) for n in ROW_NEG[row]))
# the documented exclusion is honoured (negative control per excluded word): `auth V` is NOT a key_space_value
guarded("H6_space_key_exclusion_honoured", lambda: all(not _row_rx("key_space_value").search(f"{w} {V}") for w in PIN_SPACE_EXCLUDED))
# per space word: a boundary near-miss (word continued, or glued to a lowercase prefix) is not the row; boundaryless words are
guarded("H6_space_key_near_miss_per_word", lambda: all(not _row_rx("key_space_value").search(f"{w}zz {V}") for w in _space_kw())
        and all(not _row_rx("key_space_value").search(f"zz{w} {V}") for w in _space_kw() if w not in PIN_BOUNDARYLESS)
        and all(_row_rx("key_space_value").search(f"zz{w} {V}") for w in PIN_BOUNDARYLESS))
# R4: the camel-case head of _SPACE_KEYS is case-sensitive ON PURPOSE: under re.I `(?:[a-z0-9]+(?=[A-Z]))*` can split a word at
# every letter and backtracks exponentially. The check runs clean()/has_credential() on adversarial words in a CHILD process
# with a time bound, so a catastrophic pattern is a named FAIL, never a hang of the unit run. Control: the same child on a
# camelCase credential must still redact it (the bound is not met by a pattern that matches nothing).
REDOS_PROBE = SCRATCH / "redos_probe.py"
REDOS_PROBE.write_text("import importlib.util, json, sys\n"
                       "s = importlib.util.spec_from_file_location('d', sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)\n"
                       "adv = ['a' * 64 + ' x', 'aB' * 48 + ' x', 'a' * 64 + 'Z', ('ab' * 32) + '_' + ('cd' * 32) + ' x']\n"
                       "out = [m.clean(t) for t in adv] + [m.has_credential(t) for t in adv]\n"
                       "print(json.dumps({'ok': True, 'ctl': m.clean('clientSecret zzCtl9'), 'n': len(out)}))\n")


def _redos_bounded():
    try:
        r = subprocess.run([sys.executable, "-I", str(FENCE), str(REDOS_PROBE), str(DRV)], capture_output=True, text=True, timeout=60,
                           env={"PATH": "/usr/bin:/bin", "OCM_FENCE_LOG": str(SCRATCH / "redos.fence.log")}, cwd=SCRATCH)
    except subprocess.TimeoutExpired:
        return False
    j = json.loads(r.stdout.strip().splitlines()[-1])
    return j["ok"] and j["n"] == 8 and "zzCtl9" not in j["ctl"]


guarded("R4_space_keys_no_catastrophic_backtracking", _redos_bounded)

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


PIN_WRAPPERS = frozenset({"env", "timeout", "nice", "nohup", "stdbuf", "setsid", "ionice", "chrt", "taskset", "time", "xargs", "sudo", "doas",
                          "exec", "command", "flock", "unshare", "nsenter", "runuser", "su", "script", "watch", "strace", "ltrace"})
PIN_SHELLS = frozenset({"sh", "bash", "dash", "zsh", "ksh", "mksh", "fish", "busybox"})
PIN_DIRS = (".config/opencode", ".local/share/opencode", ".cache/opencode", ".local/state/opencode", ".opencode", ".pi")
PIN_SCRIPT_LAUNCHERS = frozenset({"node", "nodejs", "bun", "deno", "python", "python3"})
PIN_PKG_LAUNCHERS = frozenset({"npx", "bunx", "pnpx"})
PIN_SUBCMD_LAUNCHERS = {"bun": frozenset({"x"}), "npm": frozenset({"exec", "x"}), "pnpm": frozenset({"dlx", "exec"}), "yarn": frozenset({"dlx"})}
PIN_CODE_OPTS = frozenset({"-c", "-e", "--eval", "-p", "--print"})
PIN_PKG_OPTS = frozenset({"-p", "--package"})
guarded("H5_pinned_fence_lists_equal_code", lambda: fence._WRAPPERS == PIN_WRAPPERS and fence._SHELLS == PIN_SHELLS
        and tuple(os.path.relpath(d, REAL_HOME) for d in fence._DIRS[:len(PIN_DIRS)]) == PIN_DIRS
        and fence._SCRIPT_LAUNCHERS == PIN_SCRIPT_LAUNCHERS and fence._PKG_LAUNCHERS == PIN_PKG_LAUNCHERS
        and fence._SUBCMD_LAUNCHERS == PIN_SUBCMD_LAUNCHERS and fence._CODE_OPTS == PIN_CODE_OPTS and fence._PKG_OPTS == PIN_PKG_OPTS)
for _w in sorted(PIN_WRAPPERS | getattr(fence, "_WRAPPERS", frozenset())):
    guarded(f"H5_wrapper_{_w}_refuses_opencode", lambda w=_w: _refused(_hk(*_pop([w, "opencode", "--x"])), "subprocess.Popen"))
    guarded(f"H5_wrapper_{_w}_negative_true_allowed", lambda w=_w: _allowed(*_pop([w, "true"])))
for _sh in sorted(PIN_SHELLS | getattr(fence, "_SHELLS", frozenset())):
    guarded(f"H5_shell_{_sh}_c_refuses_opencode", lambda s=_sh: _refused(_hk(*_pop([s, "-c", "opencode --x"])), "subprocess.Popen"))
    guarded(f"H5_shell_{_sh}_negative_echo_and_script_data_allowed", lambda s=_sh: _allowed(*_pop([s, "-c", "echo hi"]))
            and _allowed(*_pop([s, str(SCRATCH / "engine.sh"), "--agent", "opencode"])))
for _i, _rel in enumerate(PIN_DIRS):
    _d = os.path.join(REAL_HOME, _rel)
    guarded(f"H5_dir_{_i}_itself_refused_open_listdir_scandir", lambda d=_d: _refused(_hk("open", (d, "r", 0)), "open")
            and _refused(_hk("os.listdir", (d,)), "os.listdir") and _refused(_hk("os.scandir", (d,)), "os.scandir"))
    guarded(f"H5_dir_{_i}_child_refused", lambda d=_d: _refused(_hk("open", (os.path.join(d, "zz-ocu"), "r", 0)), "open"))
    guarded(f"H5_dir_{_i}_sibling_negative_allowed", lambda d=_d: _allowed("open", (d + "zz-ocu-sibling", "r", 0)))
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
# an UNPARSEABLE command string is still split and checked (positive); one without a forbidden program passes (negative)
guarded("H5_unparseable_command_string_checked", lambda: _refused(_hk(*_pop(["sh", "-c", 'opencode "unterminated'])), "subprocess.Popen")
        and _refused(_hk("os.system", ('pi "unterminated',)), "os.system") and _refused(_hk(*_pop(["env", 'opencode "x'])), "subprocess.Popen"))
guarded("H5_unparseable_command_string_negative", lambda: _allowed(*_pop(["sh", "-c", 'echo "unterminated'])) and _allowed("os.system", ('echo "x',)))
# H6: interpreter / package launchers, generated per member and per code option
_OCJS = os.path.join(REAL_HOME, ".opencode/bin/zz-ocu.js")
for _l in sorted(PIN_SCRIPT_LAUNCHERS | getattr(fence, "_SCRIPT_LAUNCHERS", frozenset())) + ["python3.12"]:
    guarded(f"H6_launcher_{_l}_script_under_dot_opencode_refused", lambda l=_l: _refused(_hk(*_pop([l, _OCJS])), "subprocess.Popen"))
    for _o in sorted(PIN_CODE_OPTS):
        guarded(f"H6_launcher_{_l}_code_{_o}_refused", lambda l=_l, o=_o: _refused(
            _hk(*_pop([l, o, "import os; os.execvp('opencode', ['opencode'])"])), "subprocess.Popen"))
    guarded(f"H6_launcher_{_l}_negative_script_data_and_benign_code", lambda l=_l: _allowed(*_pop([l, str(SCRATCH / "app.js"), "opencode"]))
            and _allowed(*_pop([l, "-c", "print(1)"])) and _allowed(*_pop([l, "-W", "ignore", str(SCRATCH / "app.py")])))
for _l in sorted(PIN_PKG_LAUNCHERS | getattr(fence, "_PKG_LAUNCHERS", frozenset())):
    for _pkg in ("opencode", "opencode-ai", "opencode-ai@latest", "@anthropic-ai/claude-code", "@mariozechner/pi-coding-agent", "pi"):
        guarded(f"H6_launcher_{_l}_pkg_{_pkg}_refused", lambda l=_l, p=_pkg: _refused(_hk(*_pop([l, "-y", p, "--x"])), "subprocess.Popen"))
    guarded(f"H6_launcher_{_l}_negative_other_pkg", lambda l=_l: _allowed(*_pop([l, "-y", "prettier", "opencode.json", "pi.txt"])))
for _l, _subs in sorted(PIN_SUBCMD_LAUNCHERS.items()):
    for _sub in sorted(_subs):
        guarded(f"H6_launcher_{_l}_{_sub}_pkg_refused", lambda l=_l, s=_sub: _refused(_hk(*_pop([l, s, "opencode-ai@latest"])), "subprocess.Popen"))
    guarded(f"H6_launcher_{_l}_negative_install", lambda l=_l: _allowed(*_pop([l, "install", "opencode-ai"])) and _allowed(*_pop([l, "run", "build"])))
guarded("H6_launcher_nested_in_wrapper_shell_system", lambda: _refused(_hk(*_pop(["env", "npx", "-y", "opencode-ai"])), "subprocess.Popen")
        and _refused(_hk(*_pop(["sh", "-c", "npx -y opencode-ai; echo x"])), "subprocess.Popen")
        and _refused(_hk("os.system", ("bun x opencode-ai",)), "os.system")
        and _refused(_hk("os.posix_spawn", ("/usr/bin/node", ["node", _OCJS], {})), "os.posix_spawn"))
# R4 discriminating controls: each input is caught ONLY by the branch named (forbidden_prog alone does not match it)
for _l in sorted(PIN_SCRIPT_LAUNCHERS | getattr(fence, "_SCRIPT_LAUNCHERS", frozenset())):
    guarded(f"R4_launcher_{_l}_code_names_package_refused", lambda l=_l: _refused(_hk(*_pop([l, "-e", "require('opencode-ai')"])), "subprocess.Popen"))
    guarded(f"R4_launcher_{_l}_module_spelling_refused", lambda l=_l: _refused(_hk(*_pop([l, "-m", "opencode_ai"])), "subprocess.Popen")
            and _refused(_hk(*_pop([l, "-m", "pi_coding_agent"])), "subprocess.Popen"))
    guarded(f"R4_launcher_{_l}_module_negative", lambda l=_l: _allowed(*_pop([l, "-m", "http_server_zz", "opencode_ai"])))
for _l in sorted(PIN_PKG_LAUNCHERS | getattr(fence, "_PKG_LAUNCHERS", frozenset())):
    # every positional is checked (over-approximation: later positionals are the command's own arguments)
    guarded(f"R4_launcher_{_l}_later_positional_refused", lambda l=_l: _refused(_hk(*_pop([l, "prettier", "opencode-ai"])), "subprocess.Popen"))
    # a package option's VALUE is a package spec, in both forms; a benign package value passes
    guarded(f"R4_launcher_{_l}_package_option_refused", lambda l=_l: _refused(_hk(*_pop([l, "-p", "prettier", "-p", "opencode-ai", "prettier"])), "subprocess.Popen")
            and _refused(_hk(*_pop([l, "--package=opencode-ai", "x"])), "subprocess.Popen")
            and _refused(_hk(*_pop([l, "--package", "@anthropic-ai/claude-code", "x"])), "subprocess.Popen"))
    for _po in sorted(PIN_PKG_OPTS | getattr(fence, "_PKG_OPTS", frozenset())):   # per member, both forms (`-p` is also a code option)
        guarded(f"R4_launcher_{_l}_pkgopt_{_po}_refused", lambda l=_l, o=_po: _refused(_hk(*_pop([l, o, "opencode-ai", "x"])), "subprocess.Popen")
                and _refused(_hk(*_pop([l, f"{o}=opencode-ai", "x"])), "subprocess.Popen") if o.startswith("--")
                else _refused(_hk(*_pop([l, o, "opencode-ai", "x"])), "subprocess.Popen"))
    guarded(f"R4_launcher_{_l}_package_option_negative", lambda l=_l: _allowed(*_pop([l, "--package=prettier", "-p", "eslint", "prettier"])))
    guarded(f"R4_launcher_{_l}_package_case_refused", lambda l=_l: _refused(_hk(*_pop([l, "Claude-Code"])), "subprocess.Popen"))
guarded("R4_launcher_discriminating_inputs_not_forbidden_prog", lambda: not any(fence.forbidden_prog(w) for w in
        ("opencode-ai", "opencode_ai", "pi_coding_agent", "Claude-Code", "require('opencode-ai')")))
guarded("H6_launcher_nested_negative", lambda: _allowed(*_pop(["env", "npx", "-y", "prettier"])) and _allowed("os.system", ("npm install x",)))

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
