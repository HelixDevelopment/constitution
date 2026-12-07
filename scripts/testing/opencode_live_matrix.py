#!/usr/bin/env python3
"""opencode_live_matrix.py - deterministic LIVE OpenCode evidence matrix OC-01..OC-12 (§11.4.50/.201/.262/.273/.289).

Every test drives the REAL opencode binary / REAL endpoints / REAL engine. No mocks as evidence.
Model-bearing tests (OC-03..06, OC-09) are SKIP(needs_operator_approval): this harness NEVER calls a model.
Verdicts (closed): PASS / FAIL / BLOCKED_QUOTA / SKIP / BLIND.
Each test runs N_ITER (>=3, floor enforced) times; PASS needs identical verdict AND identical observation hash.
Each oracle is control-needled by CALLING THE SAME FUNCTION the test uses (golden-good must pass, golden-bad must
fail); flow-based tests (OC-08, OC-10) also run a live negative control per iteration. A failing needle => BLIND.
Records carry §11.4.289(D) identity: realpath + sha256 of the binary, version output, and for OC-07/OC-08 the
pid + /proc exe realpath/sha256 of the answering process, so a stub cannot produce an identical record.
Evidence: <OC_EVID_DIR | docs/qa/opencode_live/<UTC>>/<id>.json, <id>.iterN.raw, SHA256SUMS, summary.json
Env: OC_BIN OC_EXPECT_VERSION OC_ONLY OC_EVID_DIR OC_N_ITER(>=3) OC_TIMEOUT OC_HOME OC_API_PATH OC_ROOT
     OC_SKILLS_SRC OC_SKILLS_WIRED OC_EXT_FIXTURE OC_CTL_PATH OC_T10_FORCE_NEG_ENABLE OC_FORCE_NEEDLE_FAIL OC_DAEMON_GAP
     (the later ones exist so mutations can be driven; defaults = real)
OC-02 runs `mcp list --standalone` (binary under test). OC-02F observes the operator's background DAEMON (not the binary
under test) and is BLIND when the daemon answer changes within the run (state is unstable on a minutes timescale).
Exit: 4 refused (unknown id / N_ITER<3 / non-numeric N_ITER or TIMEOUT); 1 any FAIL; 2 any BLIND; 3 nothing executed (all SKIP); else 0.
Read-only on the host opencode config.
"""
from __future__ import annotations
import datetime, hashlib, http.client, json, os, pathlib, re, select, shutil, signal, socket, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request

ROOT = pathlib.Path(os.environ.get("OC_ROOT") or pathlib.Path(__file__).resolve().parents[2])


def _int(name, default):
    try:
        return int(os.environ.get(name, default))
    except ValueError:
        return None


N_ITER = _int("OC_N_ITER", "3")
TIMEOUT = _int("OC_TIMEOUT", "40")
DAEMON_GAP = float(os.environ.get("OC_DAEMON_GAP", "5") or 5)
OC_BIN = os.environ.get("OC_BIN", str(pathlib.Path.home() / ".opencode/bin/opencode"))
EXPECT_VER = os.environ.get("OC_EXPECT_VERSION", "2.3.2")
HOME = pathlib.Path(os.environ.get("OC_HOME") or pathlib.Path.home())
CFG = HOME / ".config/opencode/opencode.json"
CACHE = HOME / ".cache/opencode/npm"
API_PATH = os.environ.get("OC_API_PATH", "/api/health")
SKILLS_SRC = pathlib.Path(os.environ.get("OC_SKILLS_SRC") or ROOT / "skills")
SKILLS_WIRED = pathlib.Path(os.environ.get("OC_SKILLS_WIRED") or ROOT / ".opencode/skills")
EXT_FIXTURE = pathlib.Path(os.environ.get("OC_EXT_FIXTURE") or ROOT / "tests/extensions/fixtures/hello-fixture")
CWD = tempfile.gettempdir()
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
REDACT = [re.compile(p, re.I) for p in (r"(password\s+)\S+", r"(bearer\s+)\S+", r"((?:api[_-]?key|token|secret|authorization)\s*[=:]\s*)\S+",
                                          r"(://[^/\s:@]+:)[^@\s]+(?=@)")]
LONGTOK = re.compile(r"\b(?:sk-|ghp_|xox[a-z]-)[A-Za-z0-9_-]{16,}\b|\b[A-Za-z0-9_-]{40,}\b")
PASS, FAIL, BLOCKED, SKIP, BLIND = "PASS", "FAIL", "BLOCKED_QUOTA", "SKIP", "BLIND"
EXTRA: dict = {}
RAW: list = []          # per-iteration full raw text (outside the hash)
CTL_PATH = os.environ.get("OC_CTL_PATH", "/zz-no-such-route-ctl")
FORCE_NEG = bool(os.environ.get("OC_T10_FORCE_NEG_ENABLE"))
FORCE_NEEDLE_FAIL = os.environ.get("OC_FORCE_NEEDLE_FAIL", "")


def clean(s: str) -> str:
    s = ANSI.sub("", s)
    for r in REDACT:
        s = r.sub(r"\1[REDACTED]", s)
    return LONGTOK.sub("[REDACTED]", s)


def sha_file(p) -> str:
    try:
        return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
    except OSError:
        return ""


def run(cmd, timeout=TIMEOUT):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=CWD, check=False)
        return r.returncode, r.stdout, r.stderr
    except FileNotFoundError as e:
        return None, "", f"NOEXEC {e}"
    except (OSError, subprocess.SubprocessError) as e:
        return None, "", f"ERR {type(e).__name__}"


def kill_own(p: subprocess.Popen):
    pg = p.pid
    if isinstance(pg, int) and pg > 1:          # §11.4.263: never signal pgid <= 1
        for sig in (signal.SIGTERM, signal.SIGKILL):
            try:
                os.killpg(pg, sig)
            except ProcessLookupError:
                break
            try:
                p.wait(timeout=5); break
            except subprocess.TimeoutExpired:
                continue


def proc_ident(pid: int) -> dict:
    try:
        exe = os.path.realpath(f"/proc/{pid}/exe")
        return {"pid": pid, "exe_realpath": exe, "exe_sha256": sha_file(exe)}
    except OSError:
        return {"pid": pid}


def bin_ident() -> dict:
    real = shutil.which(OC_BIN) or OC_BIN
    real = os.path.realpath(real) if os.path.exists(real) else ""
    rc, out, err = run([OC_BIN, "--version"], 15)
    return {"bin_realpath": real, "bin_sha256": sha_file(real) if real else "", "version_out": clean((out or err).strip())[:80]}


# ---------------- oracles / classifiers (pure; called by tests AND by needles) ----------------
def o_version(text, expect=None):
    return re.fullmatch(r"opencode v" + re.escape(expect or EXPECT_VER), text.strip()) is not None


def jev_line(text):
    m = re.search(r"^([✓✗]) jev\s+(\S+)", text, re.M)
    return f"{m.group(1)} jev {m.group(2)}" if m else ""


def listed(text):
    return {n: ok == "✓" for ok, n in re.findall(r"^([✓✗]) (\S+)", text, re.M)}


def reasons(text):
    """name -> first 160 chars of the failure text (same line + continuation lines), for diagnosis; not hashed."""
    out, cur = {}, None
    for line in text.splitlines():
        m = re.match(r"^([✓✗]) (\S+)\s*(.*)$", line)
        if m:
            cur = m.group(2) if m.group(1) == "✗" else None
            if cur:
                out[cur] = m.group(3)
        elif cur and line.strip():
            out[cur] += " " + line.strip()
    return {k: v[:160] for k, v in out.items()}


def classify_mcp(text):
    """-> (verdict, obs) for OC-02: jev must be listed connected. Empty/markerless list is BLIND."""
    if not listed(text):
        return BLIND, "no MCP status markers in output"
    return (PASS if jev_line(text) == "✓ jev connected" else FAIL), jev_line(text) or "jev not listed"


def classify_mcp_all(declared, text):
    """-> (verdict, obs) for OC-02F: every declared server must be listed AND connected."""
    L = listed(text)
    if not L:
        return BLIND, "no MCP status markers in output"
    missing = sorted(set(declared) - set(L))
    failed = sorted(n for n, ok in L.items() if not ok)
    return (PASS if not missing and not failed else FAIL), f"declared_missing_from_list={missing} failed={failed}"


def classify_http(rc, out, want="200"):
    """curl rc + stdout 'CODE|IP' -> (verdict, obs). Non-zero rc / 000 => BLIND (network), never FAIL."""
    code = out.strip().split("|")[0]
    if rc != 0 or not re.fullmatch(r"\d{3}", code) or code == "000":
        return BLIND, f"curl rc={rc} no http status"
    return (PASS if code == want else FAIL), f"http={code}"


def classify_sse(status, ctype):
    return (PASS if status == 200 and "text/event-stream" in (ctype or "") else FAIL), f"http={status} ctype={(ctype or '-').split(';')[0]}"


def parse_acp(text, version=None):
    for line in text.splitlines():
        try:
            j = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(j, dict) and j.get("id") == 1 and isinstance(j.get("result", {}).get("protocolVersion"), int) \
                and j["result"].get("agentInfo", {}).get("name") == "OpenCode" \
                and (version is None or j["result"]["agentInfo"].get("version") == version):
            return True
    return False


def classify_api(code, ctype, body, ctl=None):
    """API layer answered (401 JSON _tag) AND differs from the control route's answer."""
    if ctl is not None and (ctl[0], ctl[1].split(";")[0]) == (code, ctype.split(";")[0]):
        return False
    return code == 401 and "json" in ctype and '"_tag"' in body


def skill_ok(f: pathlib.Path) -> bool:
    try:
        t = f.read_text()
    except OSError:
        return False
    return bool(t.strip()) and t.startswith("---")


def skill_sets(src: pathlib.Path, wired: pathlib.Path):
    avail = {p.parent.name for p in src.glob("*/SKILL.md") if skill_ok(p)} if src.is_dir() else set()
    good, bad = set(), set()
    if wired.is_dir():
        for l in wired.iterdir():
            ok = l.is_symlink() and l.resolve() == (src / l.name).resolve() and skill_ok(l.resolve() / "SKILL.md")
            (good if ok else bad).add(l.name)
    return avail, good, bad


def classify_skills(avail, good, bad):
    missing, extra = sorted(avail - good), sorted((good | bad) - avail)
    return (PASS if avail and not missing and not extra and not bad else FAIL), \
        f"wired_ok={len(good)} available={len(avail)} missing={missing} extra_or_bad={sorted(set(extra) | bad)}"


def check_plugin(cache: pathlib.Path, pin: str):
    """pin 'name@ver' -> (verdict, obs). Requires non-empty package.json whose name/version match the pin."""
    name, _, ver = pin.rpartition("@")
    hits = sorted(cache.glob(f"{name}@{ver}/*/node_modules/{name}/package.json")) if cache.is_dir() else []
    for h in hits:
        try:
            j = json.loads(h.read_text())
        except (OSError, json.JSONDecodeError):
            continue
        if j.get("name") == name and j.get("version") == ver:
            return PASS, f"cache package {name}@{ver} package.json valid (name+version match pin)"
    return FAIL, f"no valid {name}@{ver} package.json in plugin cache (candidates={len(hits)})"


def check_wire(files, rc_wire, rc_verify, wire_out, verify_out, ext="hello-fixture", marker=True):
    ok = (rc_wire == 0 and rc_verify == 0 and f"{ext}.md" in files and "wired 1 shim" in wire_out and f"OK   {ext}" in verify_out and marker)
    return PASS if ok else FAIL


NEEDLES = {
    "OC-01": lambda: o_version("opencode v2.3.2", "2.3.2") and not o_version("opencode v2.3.2 build-1", "2.3.2") and not o_version("", "2.3.2"),
    "OC-02": lambda: classify_mcp("✓ jev   connected\n✗ x failed")[0] == PASS and classify_mcp("✗ jev failed: x")[0] == FAIL
    and classify_mcp("No MCP servers configured")[0] == BLIND and classify_mcp("✓ a connected")[0] == FAIL,
    "OC-02F": lambda: classify_mcp_all(["a", "b"], "✓ a c\n✓ b c")[0] == PASS and classify_mcp_all(["a", "b"], "✓ a c")[0] == FAIL
    and classify_mcp_all(["a"], "✗ a failed")[0] == FAIL and classify_mcp_all(["a"], "")[0] == BLIND,
    "OC-02C": lambda: classify_http(0, "200|1.2.3.4")[0] == PASS and classify_http(0, "410|1.2.3.4")[0] == FAIL
    and classify_http(6, "000|")[0] == BLIND and classify_http(0, "000|")[0] == BLIND,
    "OC-07": lambda: parse_acp('{"id":1,"result":{"protocolVersion":1,"agentInfo":{"name":"OpenCode"}}}') and not parse_acp("garbage")
    and not parse_acp('{"id":1,"result":{}}'),
    "OC-08": lambda: classify_api(401, "application/json", '{"_tag":"UnauthorizedError"}') and not classify_api(200, "text/html", "<html>")
    and not classify_api(401, "text/html", "x") and not classify_api(401, "application/json", '{"_tag":"U"}', (401, "application/json")),
    "OC-10": lambda: check_wire(["hello-fixture.md"], 0, 0, "wired 1 shim(s)", "OK   hello-fixture") == PASS
    and check_wire([], 0, 0, "wired 0 shim(s)", "nothing to verify") == FAIL
    and check_wire(["hello-fixture.md"], 0, 0, "wired 1 shim(s)", "OK   hello-fixture", marker=False) == FAIL,
    "OC-11": lambda: _n11(),
    "OC-12": lambda: _n12(),
}


def _n11():
    with tempfile.TemporaryDirectory(prefix="oc11n.") as d:
        d = pathlib.Path(d); (d / "s/a").mkdir(parents=True); (d / "s/b").mkdir(); (d / "s/a/SKILL.md").write_text("---\nx\n"); (d / "s/b/SKILL.md").write_text("---\ny\n")
        (d / "w").mkdir(); (d / "w/a").symlink_to(d / "s/a"); (d / "w/b").symlink_to(d / "s/b")
        good = classify_skills(*skill_sets(d / "s", d / "w"))[0] == PASS
        (d / "w/b").unlink(); (d / "w/b2").symlink_to(d / "s/b")
        renamed = classify_skills(*skill_sets(d / "s", d / "w"))[0] == FAIL
        (d / "w/b2").unlink(); (d / "w/b").symlink_to(d / "s/a")              # cross-wired
        cross = classify_skills(*skill_sets(d / "s", d / "w"))[0] == FAIL
        return good and renamed and cross


def _n12():
    with tempfile.TemporaryDirectory(prefix="oc12n.") as d:
        d = pathlib.Path(d); p = d / "x@1.0.0/1/node_modules/x"; p.mkdir(parents=True)
        (p / "package.json").write_text("")
        bad = check_plugin(d, "x@1.0.0")[0] == FAIL
        (p / "package.json").write_text('{"name":"x","version":"1.0.0"}')
        return bad and check_plugin(d, "x@1.0.0")[0] == PASS and check_plugin(d, "x@2.0.0")[0] == FAIL


# ---------------- tests: each returns (verdict, observation, detail); may fill EXTRA ----------------
def t01():
    rc, out, err = run([OC_BIN, "--version"])
    if rc is None:
        return BLIND, err, "binary not executable"
    return (PASS if o_version(out) else FAIL), clean(out.strip()), f"expect v{EXPECT_VER} rc={rc}"


def declared_mcp():
    """NAMES only, from opencode.json (mcp.<name>) and opencode.jsonc (mcp.servers.<name> or mcp.<name>)."""
    names, seen = set(), False
    for fn, jsonc in ((CFG, False), (CFG.with_suffix(".jsonc"), True)):
        try:
            t = fn.read_text()
            if jsonc:
                t = re.sub(r"^\s*//.*$", "", t, flags=re.M)
            m = json.loads(t).get("mcp", {})
        except (OSError, json.JSONDecodeError, AttributeError):
            continue
        seen = seen or isinstance(m, dict)
        if isinstance(m, dict):
            names |= set(m["servers"]) if isinstance(m.get("servers"), dict) else set(m)
    return sorted(names) if seen else None


def mcp_list(standalone=False):
    rc, out, err = run([OC_BIN, "mcp", "list"] + (["--standalone"] if standalone else []))
    return rc, ANSI.sub("", out + err)


def daemon_ident():
    """Read-only look (same uid, no signal) at the operator's `serve --service` daemon that a plain `mcp list` talks to.
    Justification (§11.4.174): we did NOT start it; we only read /proc/<pid>/{cmdline,exe} to RECORD who answers."""
    found = []
    for d in pathlib.Path("/proc").glob("[0-9]*"):
        try:
            if d.stat().st_uid != os.getuid():
                continue
            argv = (d / "cmdline").read_bytes().split(b"\0")
            if b"serve" in argv and b"--service" in argv and os.path.basename(argv[0].decode()) == "opencode":
                found.append({"pid": int(d.name), "exe_realpath": os.path.realpath(d / "exe"), "exe_sha256": sha_file(d / "exe")})
        except (OSError, ValueError):
            continue
    return found[:3]


def t02():
    rc, out = mcp_list(standalone=True)
    RAW.append(out)
    if rc is None:
        return BLIND, out, "binary not executable"
    v, obs = classify_mcp(out)
    return v, obs, f"`mcp list --standalone` = binary under test with a private server; jev line only is hashed; rc={rc}. Empty list => BLIND (cause UNCONFIRMED: standalone did not load servers on v2.3.2)"


def t02f():
    rc, out = mcp_list()
    RAW.append(out)
    EXTRA["daemon"] = daemon_ident()
    if rc is None:
        return BLIND, out, "binary not executable"
    names = declared_mcp()
    if names is None:
        return BLIND, "config unreadable", "declared MCP names not readable"
    v, obs = classify_mcp_all(names, out)
    EXTRA["failure_reasons"] = {k: clean(r) for k, r in reasons(out).items()}
    return v, obs, (f"DAEMON-STATE observation of the operator's background service, NOT the binary under test; {len(names)} declared "
                    "(opencode.json + opencode.jsonc) vs listed; per-server reasons in identity.failure_reasons; agreement within one run proves little")


def t02c():
    try:
        url = json.loads(CFG.read_text())["mcp"]["cloudflare-docs"]["url"]
    except (OSError, KeyError, json.JSONDecodeError):
        return BLIND, "cloudflare-docs url not readable from config", "not declared/readable"
    u = urllib.parse.urlsplit(url)
    try:
        C = http.client.HTTPSConnection if u.scheme == "https" else http.client.HTTPConnection
        conn = C(u.hostname, u.port, timeout=15)
        conn.request("GET", (u.path or "/") + (f"?{u.query}" if u.query else ""), headers={"Accept": "text/event-stream"})
        ip = conn.sock.getpeername()[0] if conn.sock else ""      # before getresponse: http.client may drop the socket
        resp = conn.getresponse()                      # headers only: a healthy SSE stream stays open, we never read the body
        status, ctype = resp.status, resp.getheader("content-type", "")
        conn.close()
    except (socket.gaierror, OSError):
        return BLIND, "no http response (dns/connect/timeout)", "cannot reach endpoint"
    except http.client.HTTPException:
        return BLIND, "malformed http response", "cannot parse endpoint response"
    EXTRA["endpoint_host"], EXTRA["endpoint_ip"] = u.hostname, ip
    v, obs = classify_sse(status, ctype)
    return v, f"GET declared cloudflare-docs url -> {obs}", "header-only probe (a healthy SSE stream passes); config NOT modified; removal needs operator decision §11.4.122"


def t07():
    rcv, vout, verr = run([OC_BIN, "--version"], 15)
    mv = re.search(r"v(\S+)", vout or verr or "")
    if rcv is None or not mv:
        return BLIND, "cannot read --version", "version for comparison unavailable"
    ver = mv.group(1)
    p = subprocess.Popen([OC_BIN, "acp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                         cwd=CWD, start_new_session=True)
    EXTRA.update(proc_ident(p.pid)); buf = b""; ok = False
    try:
        p.stdin.write((json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": 1, "clientCapabilities": {}}}) + "\n").encode())
        p.stdin.flush()
        fd, end = p.stdout.fileno(), time.time() + TIMEOUT
        while time.time() < end and not ok:                     # byte-level, overall deadline: a partial line cannot hold us
            r, _, _ = select.select([fd], [], [], min(0.5, max(0.0, end - time.time())))
            if r:
                chunk = os.read(fd, 65536)
                if not chunk:
                    break
                buf += chunk
                ok = parse_acp(buf.decode("utf-8", "replace"), ver)
    except (OSError, ValueError):
        pass
    finally:
        kill_own(p)
    RAW.append(buf.decode("utf-8", "replace"))
    return (PASS if ok else FAIL), (clean(buf.decode("utf-8", "replace").strip()) if ok else "no valid initialize response (incl. version==--version) within timeout"), \
        f"ACP initialize over stdio; agentInfo.version must equal --version ({ver}); bounded by OC_TIMEOUT"


def free_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close(); return port


def http_get(port, path):
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}{path}", timeout=4) as r:
            return r.status, r.headers.get("content-type", ""), r.read(300).decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.headers.get("content-type", ""), e.read(300).decode("utf-8", "replace")
    except (urllib.error.URLError, OSError):
        return None, "", ""


def t08():
    port = free_port()
    p = subprocess.Popen([OC_BIN, "serve", "--hostname", "127.0.0.1", "--port", str(port)], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, cwd=CWD, start_new_session=True)
    ident = proc_ident(p.pid)
    EXTRA.update({"serve_pid": ident.get("pid"), "serve_exe_realpath": ident.get("exe_realpath"), "serve_exe_sha256": ident.get("exe_sha256")})
    try:
        up = False
        for _ in range(40):
            time.sleep(0.5)
            if http_get(port, "/health")[0] == 200:
                up = True; break
        if not up:
            return BLIND, "server never became ready", "serve did not start within 20s"
        ctl = http_get(port, CTL_PATH)             # live negative control: unknown non-API route = HTML shell
        code, ctype, body = http_get(port, API_PATH)
        if code is None:
            return BLIND, f"GET {API_PATH} no response", "no response"
        if ctl[0] is None:
            return BLIND, "control route no response", "negative control unavailable"
        if "json" in ctl[1]:
            return BLIND, "control route returned JSON; cannot tell shell from API", "negative control failed"
        tag = re.search(r'"_tag":"(\w+)"', body)
        obs = f"GET {API_PATH} -> {code} ctype={ctype.split(';')[0]} tag={tag.group(1) if tag else '-'} | control({CTL_PATH})->{ctl[0]} {ctl[1].split(';')[0]}"
        return (PASS if classify_api(code, ctype, body, ctl[:2]) else FAIL), obs, "API layer answers (401 JSON _tag), distinct from the HTML shell; port randomised, not hashed"
    finally:
        kill_own(p)


def wire_flow(enable: bool):
    base = pathlib.Path(tempfile.mkdtemp(prefix="oc10.", dir=CWD))
    try:
        r, proj = base / "root", base / "proj"
        (r / "scripts").mkdir(parents=True); (r / "extensions").mkdir()
        shutil.copytree(ROOT / "scripts/constitution_ext", r / "scripts/constitution_ext")
        shutil.copytree(ROOT / "scripts/lib", r / "scripts/lib")
        shutil.copytree(EXT_FIXTURE, r / "extensions" / EXT_FIXTURE.name)
        shutil.copy(ROOT / "Constitution.md", r / "Constitution.md")
        subprocess.run(["git", "init", "-q", str(proj)], check=False, capture_output=True)
        eng = ["bash", str(r / "scripts/constitution_ext/constitution_ext.sh"), "--root", str(r), "--project-root", str(proj)]
        if enable:
            run(eng + ["enable", EXT_FIXTURE.name, "--yes"], 120)
        rcw, ow, ew = run(eng + ["wire", "--agent", "opencode", "--target", str(proj)], 120)
        rcv, ov, ev = run(eng + ["verify"], 120)
        d = proj / ".opencode/commands"
        files = sorted(x.name for x in d.glob("*")) if d.is_dir() else []
        marker = bool(files) and "managed-by: constitution_ext" in (d / files[0]).read_text()
        n = lambda s: s.replace(str(base), "<scratch>")
        return rcw, rcv, files, n(ow + ew), n(ov + ev), marker
    finally:
        if base.is_dir() and base.name.startswith("oc10.") and len(base.parts) >= 3:
            shutil.rmtree(base, ignore_errors=True)


def t10():
    if not EXT_FIXTURE.is_dir() or not (ROOT / "Constitution.md").is_file():
        return BLIND, "fixture extension or Constitution.md missing", f"fixture={EXT_FIXTURE}"
    neg = wire_flow(FORCE_NEG)                                     # live negative control: nothing enabled => nothing wired
    if neg[2]:
        return BLIND, "negative control wired something with no enabled extension", "engine behaves unexpectedly"
    rcw, rcv, files, ow, ov, marker = wire_flow(True)
    v = check_wire(files, rcw, rcv, ow, ov, EXT_FIXTURE.name, marker)
    return v, f"enabled fixture -> wire rc={rcw} out={ow.strip()} | verify rc={rcv} out={ov.strip()} | files={files} marker={marker} | control(no enable) files={neg[2]}", \
        "engine-only test (opencode binary not involved): wire --agent opencode with an ENABLED fixture extension in a scratch root"


def t11():
    v, obs = classify_skills(*skill_sets(SKILLS_SRC, SKILLS_WIRED))
    return v, obs, "static repo-tree check (opencode not involved): wired set == available set, each link resolves to same-named dir with SKILL.md"


def t12():
    try:
        plug = json.loads(CFG.read_text()).get("plugin", [])
    except (OSError, json.JSONDecodeError):
        return BLIND, "config unreadable", "no config"
    pins = [x for x in plug if isinstance(x, str) and x.startswith("opencode-agent-skills@")]
    if not pins:
        return BLIND, "no opencode-agent-skills pin in config plugin list", "pin missing"
    v, obs = check_plugin(CACHE, pins[0])
    return v, obs, "package presence in opencode's npm cache ONLY; that opencode LOADS the plugin is NOT proven (needs a run, OC-05 SKIP)"


MODEL = "needs_operator_approval"
UNSTABLE_BLIND = {"OC-02F"}
TESTS = {
    "OC-01": ("opencode --version", t01), "OC-02": ("opencode mcp list --standalone shows jev connected (binary under test)", t02),
    "OC-02F": ("daemon-state: every declared MCP server listed and connected (NOT binary under test)", t02f), "OC-02C": ("cloudflare-docs MCP endpoint reachable", t02c),
    "OC-03": ("skills via run", None), "OC-04": ("jev_models tool call via run", None), "OC-05": ("plugin load log via run", None),
    "OC-06": ("destructive-command gate probe via run", None), "OC-07": ("ACP initialize", t07), "OC-08": ("serve + API layer answers", t08),
    "OC-09": ("determinism of OC-03", None), "OC-10": ("constitution_ext wire opencode (enabled fixture)", t10),
    "OC-11": ("constitution skills wired == available", t11), "OC-12": ("opencode-agent-skills in plugin cache", t12),
}


def execute(tid, evid, ident):
    title, fn = TESTS[tid]
    rec = {"id": tid, "title": title, "n_iter": N_ITER, "ts": datetime.datetime.now(datetime.UTC).isoformat(), "identity": ident}
    if fn is None:
        rec.update(verdict=SKIP, reason=MODEL, detail="model-bearing; harness never calls a model without operator approval", iterations=[])
    else:
        needle = NEEDLES.get(tid)
        try:
            needle_ok = (needle() if needle else True) and FORCE_NEEDLE_FAIL != tid
        except Exception as e:                                   # a crashing needle is a failed needle
            needle_ok = False
        if not needle_ok:
            rec.update(verdict=BLIND, reason="control_needle_failed", iterations=[])
        else:
            its, verdicts, hashes, detail = [], [], [], ""
            for i in range(1, N_ITER + 1):
                EXTRA.clear(); RAW.clear()
                if i > 1 and tid in UNSTABLE_BLIND:
                    time.sleep(DAEMON_GAP)                       # spread iterations over a longer window
                try:
                    v, obs, detail = fn()
                except Exception as e:                           # always write evidence
                    v, obs, detail = BLIND, f"exception {type(e).__name__}", "test crashed"
                obs = clean(obs)
                raw = evid / f"{tid}.iter{i}.raw"; raw.write_text(obs + "\n")
                h = hashlib.sha256(obs.encode()).hexdigest()
                if RAW:
                    (evid / f"{tid}.iter{i}.full.txt").write_text(clean("\n".join(RAW)) + "\n")
                its.append({"iter": i, "verdict": v, "obs_sha256": h, "raw": raw.name, "extra": json.loads(json.dumps(EXTRA, default=str))}); verdicts.append(v); hashes.append(h)
                for k, val in EXTRA.items():
                    rec["identity"][k] = val
            if len(set(verdicts)) > 1 or len(set(hashes)) > 1:
                if tid in UNSTABLE_BLIND:
                    v = BLIND; rec["reason"] = "daemon_state_unstable"; detail = "daemon answer changed within the run; observation is not stable evidence: " + detail
                else:
                    v = FAIL; rec["reason"] = "nondeterministic"; detail = "NONDETERMINISTIC across iterations: " + detail
            else:
                v = verdicts[0]
            rec.update(verdict=v, detail=detail, iterations=its, control_needle="passed" if needle else "n/a")
    (evid / f"{tid}.json").write_text(json.dumps(rec, indent=2) + "\n")
    return rec


def selftest():
    bad = []
    for k, f in NEEDLES.items():
        try:
            if not f():
                bad.append(k)
        except Exception:
            bad.append(k)
    print("selftest:", "OK" if not bad else f"FAILED {bad}")
    return 1 if bad else 0


def main():
    if "--selftest" in sys.argv:
        return selftest()
    only = list(dict.fromkeys([x for x in os.environ.get("OC_ONLY", "").split(",") if x] or list(TESTS)))
    unknown = [x for x in only if x not in TESTS]
    if N_ITER is None or TIMEOUT is None:
        print("REFUSED: non-numeric OC_N_ITER or OC_TIMEOUT", file=sys.stderr)
        return 4
    if unknown or N_ITER < 3:
        print(f"REFUSED: unknown ids {unknown}" if unknown else f"REFUSED: OC_N_ITER={N_ITER} < 3 (§11.4.50 floor)", file=sys.stderr)
        return 4
    evid = pathlib.Path(os.environ.get("OC_EVID_DIR") or ROOT / "docs/qa/opencode_live" / datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ"))
    evid.mkdir(parents=True, exist_ok=True)
    ident = bin_ident()
    recs = [execute(t, evid, dict(ident)) for t in only]
    (evid / "summary.json").write_text(json.dumps({r["id"]: r["verdict"] for r in recs}, indent=2) + "\n")
    with open(evid / "SHA256SUMS", "w") as f:
        for p in sorted(evid.iterdir()):
            if p.name != "SHA256SUMS":
                f.write(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n")
    for r in recs:
        print(f"{r['id']:7} {r['verdict']:14} {r.get('reason') or r.get('detail', '')[:90]}")
    vs = {r["verdict"] for r in recs}
    return 1 if FAIL in vs else 2 if BLIND in vs else 3 if not vs - {SKIP} else 0


if __name__ == "__main__":
    sys.exit(main())
