#!/usr/bin/env python3
"""opencode_live_matrix.py - deterministic LIVE OpenCode evidence matrix OC-01..OC-12 (§11.4.50/.201/.262/.273/.289).

Every test drives the REAL opencode binary / REAL endpoints / REAL engine. No mocks as evidence.
Model-bearing tests (OC-03..06, OC-09) are SKIP(needs_operator_approval): this harness NEVER calls a model.
Verdicts (closed): PASS / FAIL / BLOCKED_QUOTA / SKIP / BLIND.
Each test runs N_ITER (>=3, floor enforced) times; PASS needs identical verdict AND identical observation hash.
Each oracle is control-needled by CALLING THE SAME FUNCTION the test uses (golden-good must pass, golden-bad must
fail); flow-based tests (OC-08, OC-10) also run a live negative control per iteration. A failing needle => BLIND.
Records carry §11.4.289(D) identity: realpath + sha256 of the binary, version output, the pid + /proc exe
realpath/sha256 of the answering process, AND the producing command + every OC_* override + resolved paths
(identity.run_context). A run with ANY target-redirecting override has live_evidence=false and can never count as live evidence.
Evidence: <OC_EVID_DIR | docs/qa/opencode_live/<UTC>>/<id>.json, <id>.iterN.raw, SHA256SUMS, summary.json ({verdicts, run})

Env, TARGET-redirecting (recorded, live_evidence=false): OC_BIN OC_EXPECT_VERSION OC_HOME OC_API_PATH OC_ROOT OC_SKILLS_SRC
     OC_SKILLS_WIRED OC_EXT_FIXTURE OC_CTL_PATH OC_T10_FORCE_NEG_ENABLE OC_FORCE_NEEDLE_FAIL OC_PROC_ROOT (and any unknown OC_*)
Env, SCOPE/BOUND (recorded): OC_ONLY OC_EVID_DIR OC_N_ITER(>=3) OC_TIMEOUT(>0) OC_DAEMON_GAP(>=0) OC_MCP_BOUND(>0) OC_DAEMON_OBSERVE

OC-02 starts a PRIVATE `opencode serve` (random port, random password in the child env only, never logged) and polls
`mcp list --server` until the MCP registry is non-empty, has no pending entry and two consecutive reads agree, or the bound
expires (BLIND). The registry fills ASYNCHRONOUSLY ~2-10 s after launch (measured by the round-3 reviewer); `--standalone`
lists once before it fills, so it is not used. Only our own process group (pgid>1 guard, §11.4.263) and our own descendants
(ancestry + start time verified) are signalled.
OC-02F observes the operator's background DAEMON and is OPT-IN (OC_DAEMON_OBSERVE=1) because a plain `mcp list` can START
the daemon's MCP fleet (descendants 3 -> 46 measured); it records descendant counts before/after and is BLIND on a cold start.
Exit: 4 refused (unknown id / N_ITER<3 / non-numeric or out-of-range knob); 1 any FAIL; 2 any BLIND; 3 nothing executed (all SKIP); else 0.
Read-only on the host opencode config.
"""
from __future__ import annotations
import datetime, hashlib, http.client, json, math, os, pathlib, re, secrets, select, shutil, signal, socket, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request

ROOT = pathlib.Path(os.environ.get("OC_ROOT") or pathlib.Path(__file__).resolve().parents[2])

TARGET_KNOBS = ("OC_BIN", "OC_EXPECT_VERSION", "OC_HOME", "OC_API_PATH", "OC_ROOT", "OC_SKILLS_SRC", "OC_SKILLS_WIRED", "OC_EXT_FIXTURE",
                "OC_CTL_PATH", "OC_T10_FORCE_NEG_ENABLE", "OC_FORCE_NEEDLE_FAIL", "OC_PROC_ROOT")
SCOPE_KNOBS = ("OC_ONLY", "OC_EVID_DIR", "OC_N_ITER", "OC_TIMEOUT", "OC_DAEMON_GAP", "OC_MCP_BOUND", "OC_DAEMON_OBSERVE")


def _int(name, default):
    try:
        return int(os.environ.get(name, default))
    except ValueError:
        return None


def _flt(name, default, lo_exclusive=False):
    """finite float >= 0 (> 0 when lo_exclusive); None = refused."""
    try:
        v = float(os.environ.get(name, default) or default)
    except ValueError:
        return None
    if not math.isfinite(v) or v < 0 or (lo_exclusive and v == 0):
        return None
    return v


N_ITER = _int("OC_N_ITER", "3")
TIMEOUT = _int("OC_TIMEOUT", "40")
DAEMON_GAP = _flt("OC_DAEMON_GAP", "5")
MCP_BOUND = _flt("OC_MCP_BOUND", "90", lo_exclusive=True)
DAEMON_OBSERVE = os.environ.get("OC_DAEMON_OBSERVE", "") not in ("", "0")
OC_BIN = os.environ.get("OC_BIN", str(pathlib.Path.home() / ".opencode/bin/opencode"))
EXPECT_VER = os.environ.get("OC_EXPECT_VERSION", "2.3.2")
HOME = pathlib.Path(os.environ.get("OC_HOME") or pathlib.Path.home())
CFG = HOME / ".config/opencode/opencode.json"
CACHE = HOME / ".cache/opencode/npm"
API_PATH = os.environ.get("OC_API_PATH", "/api/health")
SKILLS_SRC = pathlib.Path(os.environ.get("OC_SKILLS_SRC") or ROOT / "skills")
SKILLS_WIRED = pathlib.Path(os.environ.get("OC_SKILLS_WIRED") or ROOT / ".opencode/skills")
EXT_FIXTURE = pathlib.Path(os.environ.get("OC_EXT_FIXTURE") or ROOT / "tests/extensions/fixtures/hello-fixture")
PROC = pathlib.Path(os.environ.get("OC_PROC_ROOT") or "/proc")
REAL_PROC = pathlib.Path("/proc")
CWD = tempfile.gettempdir()
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
REDACT = [re.compile(p, re.I) for p in (r"(password\s+)\S+", r"(bearer\s+)\S+", r"((?:api[_-]?key|token|secret|authorization)\s*[=:]\s*)\S+",
                                          r"(://[^/\s:@]+:)[^@\s]+(?=@)")]
LONGTOK = re.compile(r"\b(?:sk-|ghp_|xox[a-z]-)[A-Za-z0-9_-]{16,}\b|\b[A-Za-z0-9_-]{40,}\b")
PASS, FAIL, BLOCKED, SKIP, BLIND = "PASS", "FAIL", "BLOCKED_QUOTA", "SKIP", "BLIND"
EXTRA: dict = {}
RAW: list = []          # per-iteration full raw text (outside the hash)
CTL_PATH = os.environ.get("OC_CTL_PATH", "/zz-no-such-route-ctl")
FORCE_NEG = os.environ.get("OC_T10_FORCE_NEG_ENABLE", "") not in ("", "0")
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


def run(cmd, timeout=TIMEOUT, env=None):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=CWD, check=False, env=env)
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


def proc_table(root=None) -> dict:
    """pid -> (ppid, starttime) from <root>/<pid>/stat (comm may contain spaces/parens: split after the LAST ')')."""
    t = {}
    for d in (root or PROC).glob("[0-9]*"):
        try:
            s = (d / "stat").read_text()
            rest = s[s.rindex(")") + 2:].split()
            t[int(d.name)] = (int(rest[1]), rest[19])
        except (OSError, ValueError, IndexError):
            continue
    return t


def descendants(pid: int, root=None) -> dict:
    """pid -> starttime of every transitive child of pid (ancestry from the process table)."""
    t = proc_table(root)
    kids = {}
    for c, (pp, _) in t.items():
        kids.setdefault(pp, []).append(c)
    out, todo = {}, [pid]
    while todo:
        for c in kids.get(todo.pop(), []):
            if c not in out:
                out[c] = t[c][1]
                todo.append(c)
    return out


def reap_survivors(desc: dict) -> int:
    """Signal ONLY our recorded descendants that are still alive with the SAME start time (pid reuse guard); pid>1 (§11.4.263)."""
    n = 0
    for sig in (signal.SIGTERM, signal.SIGKILL):
        now = proc_table(REAL_PROC)
        alive = [p for p, st in desc.items() if isinstance(p, int) and p > 1 and p in now and now[p][1] == st]
        if sig == signal.SIGTERM:
            n = len(alive)
        for p in alive:
            try:
                os.kill(p, sig)
            except (ProcessLookupError, PermissionError):
                pass
        if alive:
            time.sleep(1.0)
    return n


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


def run_context() -> dict:
    """§11.4.289(D): the producing command + every override + resolved paths. Any target-redirecting override => not live evidence."""
    setv = {k: clean(v) for k, v in os.environ.items() if k.startswith("OC_")}
    known = set(TARGET_KNOBS) | set(SCOPE_KNOBS)
    unknown = sorted(k for k in setv if k not in known)
    redirects = sorted(k for k in setv if k in TARGET_KNOBS or k in unknown)
    ambient = {k: clean(os.environ[k]) for k in ("HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME") if k in os.environ}
    return {"argv": [clean(a) for a in sys.argv], "cwd": os.getcwd(), "overrides": dict(sorted(setv.items())), "unknown_overrides": unknown,
            "target_redirects": redirects, "live_evidence": not redirects, "ambient_env": ambient,
            "ambient_opencode_env_names": sorted(k for k in os.environ if k.startswith("OPENCODE_")),
            "paths": {"driver": str(pathlib.Path(__file__).resolve()), "root": str(ROOT), "home": str(HOME), "config": str(CFG), "plugin_cache": str(CACHE),
                      "skills_src": str(SKILLS_SRC), "skills_wired": str(SKILLS_WIRED), "ext_fixture": str(EXT_FIXTURE), "proc_root": str(PROC),
                      "opencode_bin": OC_BIN}, "expect_version": EXPECT_VER}


# ---------------- JSONC (opencode accepts comments + trailing commas) ----------------
def load_jsonc(path):
    """Parse JSON with // and /* */ comments and trailing commas (string-aware). Raises OSError / ValueError."""
    t = pathlib.Path(path).read_text()
    out, i, n, instr = [], 0, len(t), False

    def skip_ws_comments(j):
        while j < n:
            if t[j].isspace():
                j += 1
            elif t.startswith("//", j):
                j = t.find("\n", j); j = n if j < 0 else j
            elif t.startswith("/*", j):
                k = t.find("*/", j + 2); j = n if k < 0 else k + 2
            else:
                break
        return j
    while i < n:
        c = t[i]
        if instr:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(t[i + 1]); i += 2; continue
            if c == '"':
                instr = False
            i += 1
        elif c == '"':
            instr = True; out.append(c); i += 1
        elif t.startswith("//", i) or t.startswith("/*", i):
            i = skip_ws_comments(i)
        elif c == ",":
            j = skip_ws_comments(i + 1)
            if j < n and t[j] in "}]":
                i += 1                                   # trailing comma: drop
            else:
                out.append(c); i += 1
        else:
            out.append(c); i += 1
    return json.loads("".join(out))


# ---------------- oracles / classifiers (pure; called by tests AND by needles) ----------------
def o_version(text, expect=None):
    return re.fullmatch(r"opencode v" + re.escape(expect or EXPECT_VER), text.strip()) is not None


def jev_line(text):
    m = re.search(r"^([✓✗]) jev\s+(\S+)", text, re.M)
    return f"{m.group(1)} jev {m.group(2)}" if m else ""


def listed(text):
    return {n: ok == "✓" for ok, n in re.findall(r"^([✓✗]) (\S+)", text, re.M)}


def pending(text):
    return sorted(re.findall(r"^○ (\S+)", text, re.M))


def state_key(text):
    """name->symbol for every marker line (reasons excluded): the registry-stability key."""
    return tuple(sorted(re.findall(r"^([✓✗○]) (\S+)", text, re.M)))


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


def classify_sse(status, ctype, body=""):
    return (PASS if status == 200 and "text/event-stream" in (ctype or "") else FAIL), f"http={status} ctype={(ctype or '-').split(';')[0]}"


def classify_streamable(status, ctype, body=""):
    """Streamable-HTTP MCP: a POSTed initialize must answer 200, JSON or event-stream, carrying a JSON-RPC result with protocolVersion."""
    ct = (ctype or "")
    okc = "application/json" in ct or "text/event-stream" in ct
    return (PASS if status == 200 and okc and '"protocolVersion"' in (body or "") and '"result"' in (body or "") else FAIL), \
        f"http={status} ctype={ct.split(';')[0] or '-'} initialize_result={'yes' if '\"protocolVersion\"' in (body or '') else 'no'}"


def transport_of(path):
    return "sse" if (path or "").rstrip("/").endswith("/sse") else "streamable-http"


def classify_endpoint(transport, status, ctype, body=""):
    return (classify_sse if transport == "sse" else classify_streamable)(status, ctype, body)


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


def _knobs_cover():
    """Class needle: every OC_* name the driver source mentions is registered as TARGET or SCOPE (so run_context records it)."""
    names = set(re.findall(r"\bOC_[A-Z0-9_]+\b", pathlib.Path(__file__).read_text()))
    return names <= (set(TARGET_KNOBS) | set(SCOPE_KNOBS))


def _jsonc_ok():
    import tempfile as _t
    with _t.TemporaryDirectory(prefix="oc_j.") as d:
        f = pathlib.Path(d) / "x.jsonc"
        f.write_text('{\n // c\n "a": [1, 2,], /* b */ "u": "http://x//y", "t": {"k": 1,},\n}\n')
        ok = load_jsonc(f) == {"a": [1, 2], "u": "http://x//y", "t": {"k": 1}}
        f.write_text('{"mcp":')
        try:
            load_jsonc(f); bad = False
        except ValueError:
            bad = True
        return ok and bad


NEEDLES = {
    "OC-01": lambda: o_version("opencode v2.3.2", "2.3.2") and not o_version("opencode v2.3.2 build-1", "2.3.2") and not o_version("", "2.3.2"),
    "OC-02": lambda: classify_mcp("✓ jev   connected\n✗ x failed")[0] == PASS and classify_mcp("✗ jev failed: x")[0] == FAIL
    and classify_mcp("No MCP servers configured")[0] == BLIND and classify_mcp("✓ a connected")[0] == FAIL
    and state_key("○ a pending") != state_key("✓ a connected") and pending("○ a pending\n✓ b c") == ["a"],
    "OC-02F": lambda: classify_mcp_all(["a", "b"], "✓ a c\n✓ b c")[0] == PASS and classify_mcp_all(["a", "b"], "✓ a c")[0] == FAIL
    and classify_mcp_all(["a"], "✗ a failed")[0] == FAIL and classify_mcp_all(["a"], "")[0] == BLIND and _jsonc_ok(),
    "OC-02C": lambda: classify_endpoint("sse", 200, "text/event-stream")[0] == PASS and classify_endpoint("sse", 200, "text/html")[0] == FAIL
    and classify_endpoint("sse", 410, "application/problem+json")[0] == FAIL
    and classify_endpoint("streamable-http", 200, "application/json", '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-06-18"}}')[0] == PASS
    and classify_endpoint("streamable-http", 405, "application/json", "")[0] == FAIL
    and classify_endpoint("streamable-http", 200, "text/html", "<html>")[0] == FAIL
    and classify_endpoint("streamable-http", 200, "application/json", "{}")[0] == FAIL
    and classify_endpoint("streamable-http", 200, "text/html", '{"result":{"protocolVersion":"x"}}')[0] == FAIL
    and transport_of("/sse") == "sse" and transport_of("/mcp") == "streamable-http",
    "OC-07": lambda: parse_acp('{"id":1,"result":{"protocolVersion":1,"agentInfo":{"name":"OpenCode"}}}') and not parse_acp("garbage")
    and not parse_acp('{"id":1,"result":{}}') and not parse_acp('{"id":1,"result":{"protocolVersion":"1","agentInfo":{"name":"OpenCode"}}}')
    and not parse_acp('{"id":1,"result":{"agentInfo":{"name":"OpenCode"}}}'),
    "OC-08": lambda: classify_api(401, "application/json", '{"_tag":"UnauthorizedError"}') and not classify_api(200, "text/html", "<html>")
    and not classify_api(401, "text/html", "x") and not classify_api(401, "application/json", '{"_tag":"U"}', (401, "application/json")),
    "OC-10": lambda: check_wire(["hello-fixture.md"], 0, 0, "wired 1 shim(s)", "OK   hello-fixture") == PASS
    and check_wire([], 0, 0, "wired 0 shim(s)", "nothing to verify") == FAIL
    and check_wire(["hello-fixture.md"], 0, 0, "wired 1 shim(s)", "OK   hello-fixture", marker=False) == FAIL,
    "OC-11": lambda: _n11(),
    "OC-12": lambda: _n12(),
    "KNOBS": lambda: _knobs_cover(),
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
    """-> (NAMES from opencode.json + opencode.jsonc (mcp.<name> or mcp.servers.<name>) | None, [config files that exist but do not parse])."""
    names, seen, bad = set(), False, []
    for fn in (CFG, CFG.with_suffix(".jsonc")):
        if not fn.exists():
            continue
        try:
            m = load_jsonc(fn).get("mcp", {})
        except (OSError, ValueError, AttributeError):
            bad.append(fn.name)
            continue
        seen = seen or isinstance(m, dict)
        if isinstance(m, dict):
            names |= set(m["servers"]) if isinstance(m.get("servers"), dict) else set(m)
    return (sorted(names) if seen else None), bad


def mcp_list(server=None, env=None, timeout=None):
    rc, out, err = run([OC_BIN, "mcp", "list"] + (["--server", server] if server else []), timeout or TIMEOUT, env)
    return rc, ANSI.sub("", (out or "") + (err or ""))


def daemon_ident():
    """Read-only look (same uid, no signal) at the operator's `serve --service` daemon that a plain `mcp list` talks to.
    Justification (§11.4.174): we did NOT start it; we only read <proc>/<pid>/{cmdline,exe} to RECORD who answers."""
    found = []
    for d in PROC.glob("[0-9]*"):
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
    port = free_port()
    env = dict(os.environ, OPENCODE_PASSWORD=secrets.token_hex(16))           # password lives in the CHILD env only: never printed/recorded
    if os.environ.get("OC_HOME"):
        env["HOME"] = str(HOME)
    url = f"http://127.0.0.1:{port}"
    p = subprocess.Popen([OC_BIN, "serve", "--hostname", "127.0.0.1", "--port", str(port)], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, cwd=CWD, env=env, start_new_session=True)
    ident = proc_ident(p.pid)
    EXTRA.update({"serve_pid": ident.get("pid"), "serve_exe_realpath": ident.get("exe_realpath"), "serve_exe_sha256": ident.get("exe_sha256")})
    t0, prev, stable, last, rc, desc = time.time(), None, None, "", 0, {}
    try:
        while time.time() - t0 < MCP_BOUND:
            rc, out = mcp_list(url, env, max(1, min(TIMEOUT, int(MCP_BOUND - (time.time() - t0)) + 1)))
            if rc is None and out.startswith("NOEXEC"):
                return BLIND, clean(out), "binary not executable"
            if rc is None:                                  # per-call timeout (serve still starting): not ready yet, keep polling until the bound
                last, prev = "", None
                continue
            last, key = out, state_key(out)
            if key and not pending(out) and key == prev:
                stable = out; EXTRA["registry_stable_after_s"] = round(time.time() - t0, 1); break
            prev = key or None
            time.sleep(0.5)
        desc = descendants(p.pid, REAL_PROC)
    finally:
        kill_own(p)
        EXTRA["serve_descendants_seen"] = len(desc)
        EXTRA["serve_descendants_reaped"] = reap_survivors(desc) if desc else 0
    RAW.append(stable if stable is not None else last)
    if stable is None:
        why = "servers still pending at bound" if pending(last) else "no MCP status markers within bound"
        return BLIND, why, f"private serve; registry not stable within OC_MCP_BOUND={MCP_BOUND}s (last answer in full.txt); jev not judged"
    EXTRA["listed"] = {n: ("ok" if ok else "failed") for n, ok in listed(stable).items()}
    EXTRA["failure_reasons"] = {k: clean(r) for k, r in reasons(stable).items()}
    v, obs = classify_mcp(stable)
    return v, obs, ("private `opencode serve` (own process group) polled with `mcp list --server` until the MCP registry was non-empty, had no pending entry "
                    "and two consecutive reads agreed (registry fills asynchronously ~2-10 s after launch; `--standalone` lists once before it fills and is NOT used); "
                    "jev line only is hashed")


def t02f():
    ident = daemon_ident()
    EXTRA["daemon"] = ident
    if len(ident) != 1:
        return BLIND, "no single daemon process identified", f"found {len(ident)} candidate `serve --service` processes; answerer cannot be attributed"
    dpid = ident[0]["pid"]
    before = len(descendants(dpid))
    rc, out = mcp_list()
    after = len(descendants(dpid))
    RAW.append(out)
    EXTRA["daemon_descendants_before"], EXTRA["daemon_descendants_after"] = before, after
    if rc is None:
        return BLIND, out, "binary not executable"
    if after > before:
        return BLIND, "cold start triggered by this call", f"this call made the daemon start instances (descendants {before}->{after}); result is a cold-start artefact, not stable state"
    names, bad = declared_mcp()
    if bad:
        return BLIND, "config unparseable", f"config file(s) exist but do not parse: {bad}"
    if names is None:
        return BLIND, "config unreadable", "declared MCP names not readable"
    v, obs = classify_mcp_all(names, out)
    EXTRA["failure_reasons"] = {k: clean(r) for k, r in reasons(out).items()}
    return v, obs, (f"DAEMON-STATE observation of the operator's background service, NOT the binary under test; opt-in because a plain `mcp list` can start the daemon's MCP fleet "
                    f"(descendants before/after recorded); {len(names)} declared (opencode.json + opencode.jsonc) vs listed; per-server reasons in identity.failure_reasons; "
                    "answerer attributed by cmdline pattern (exactly one match required), not by TCP peer (UNCONFIRMED)")


def t02c():
    try:
        url = load_jsonc(CFG)["mcp"]["cloudflare-docs"]["url"]
    except (OSError, KeyError, ValueError, TypeError):
        return BLIND, "cloudflare-docs url not readable from config", "not declared/readable"
    u = urllib.parse.urlsplit(url)
    transport = transport_of(u.path)
    target = (u.path or "/") + (f"?{u.query}" if u.query else "")
    body = ""
    try:
        C = http.client.HTTPSConnection if u.scheme == "https" else http.client.HTTPConnection
        conn = C(u.hostname, u.port, timeout=15)
        if transport == "sse":
            conn.request("GET", target, headers={"Accept": "text/event-stream"})
        else:                                           # streamable HTTP: the protocol's own handshake (what the operator's client sends at every launch)
            conn.request("POST", target, headers={"Accept": "application/json, text/event-stream", "Content-Type": "application/json"},
                         body=json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18", "capabilities": {},
                                                                                                          "clientInfo": {"name": "oc-matrix", "version": "1"}}}))
        ip = conn.sock.getpeername()[0] if conn.sock else ""      # before getresponse: http.client may drop the socket
        resp = conn.getresponse()                      # headers (+ first bytes for POST): a healthy SSE stream stays open, we never read its body
        status, ctype = resp.status, resp.getheader("content-type", "")
        if transport != "sse":
            body = resp.read1(8192).decode("utf-8", "replace")
        conn.close()
    except (socket.gaierror, OSError):
        return BLIND, "no http response (dns/connect/timeout)", "cannot reach endpoint"
    except http.client.HTTPException:
        return BLIND, "malformed http response", "cannot parse endpoint response"
    EXTRA["endpoint_host"], EXTRA["endpoint_ip"], EXTRA["transport"] = u.hostname, ip, transport
    v, obs = classify_endpoint(transport, status, ctype, body)
    return v, f"{transport} {obs}", (f"transport chosen from the declared URL path ({transport}): sse = header-only GET, streamable-http = POST initialize + result check; "
                                      "config NOT modified; removal needs operator decision §11.4.122")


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
        plug = load_jsonc(CFG).get("plugin", [])
    except (OSError, ValueError, AttributeError):
        return BLIND, "config unreadable", "no config"
    pins = [x for x in plug if isinstance(x, str) and x.startswith("opencode-agent-skills@")]
    if not pins:
        return BLIND, "no opencode-agent-skills pin in config plugin list", "pin missing"
    v, obs = check_plugin(CACHE, pins[0])
    return v, obs, "package presence in opencode's npm cache ONLY; that opencode LOADS the plugin is NOT proven (needs a run, OC-05 SKIP)"


MODEL = "needs_operator_approval"
UNSTABLE_BLIND = {"OC-02F"}
OPT_IN = {"OC-02F": ("daemon_observation_opt_in", lambda: DAEMON_OBSERVE)}     # side effects on the operator's daemon: off unless OC_DAEMON_OBSERVE=1
TESTS = {
    "OC-01": ("opencode --version", t01),
    "OC-02": ("opencode mcp list via a private serve (polled until the registry is stable) shows jev connected (binary under test)", t02),
    "OC-02F": ("daemon-state (OPT-IN): every declared MCP server listed and connected (NOT binary under test)", t02f),
    "OC-02C": ("cloudflare-docs MCP endpoint answers its transport (sse GET / streamable-http initialize)", t02c),
    "OC-03": ("skills via run", None), "OC-04": ("jev_models tool call via run", None), "OC-05": ("plugin load log via run", None),
    "OC-06": ("destructive-command gate probe via run", None), "OC-07": ("ACP initialize", t07), "OC-08": ("serve + API layer answers", t08),
    "OC-09": ("determinism of OC-03", None), "OC-10": ("constitution_ext wire opencode (enabled fixture)", t10),
    "OC-11": ("constitution skills wired == available", t11), "OC-12": ("opencode-agent-skills in plugin cache", t12),
}


def execute(tid, evid, ident, ctx):
    title, fn = TESTS[tid]
    skip_reason = MODEL
    detail_skip = "model-bearing; harness never calls a model without operator approval"
    if tid in OPT_IN and not OPT_IN[tid][1]():
        fn, skip_reason = None, OPT_IN[tid][0]
        detail_skip = "opt-in: a plain `mcp list` can start the operator's daemon MCP fleet (measured descendants 3->46); set OC_DAEMON_OBSERVE=1 to run"
    rec = {"id": tid, "title": title, "n_iter": N_ITER, "ts": datetime.datetime.now(datetime.UTC).isoformat(), "identity": dict(ident),
           "live_evidence": ctx["live_evidence"]}
    rec["identity"]["run_context"] = ctx
    if fn is None:
        rec.update(verdict=SKIP, reason=skip_reason, detail=detail_skip, iterations=[])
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
    badknob = [n for n, v in (("OC_N_ITER", N_ITER), ("OC_TIMEOUT", TIMEOUT if TIMEOUT is not None and TIMEOUT > 0 else None),
                              ("OC_DAEMON_GAP", DAEMON_GAP), ("OC_MCP_BOUND", MCP_BOUND)) if v is None]
    if badknob:
        print(f"REFUSED: non-numeric or out-of-range {badknob} (OC_TIMEOUT>0, OC_DAEMON_GAP finite>=0, OC_MCP_BOUND finite>0)", file=sys.stderr)
        return 4
    if unknown or N_ITER < 3:
        print(f"REFUSED: unknown ids {unknown}" if unknown else f"REFUSED: OC_N_ITER={N_ITER} < 3 (§11.4.50 floor)", file=sys.stderr)
        return 4
    evid = pathlib.Path(os.environ.get("OC_EVID_DIR") or ROOT / "docs/qa/opencode_live" / datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ"))
    evid.mkdir(parents=True, exist_ok=True)
    ident, ctx = bin_ident(), run_context()
    recs = [execute(t, evid, dict(ident), ctx) for t in only]
    (evid / "summary.json").write_text(json.dumps({"verdicts": {r["id"]: r["verdict"] for r in recs}, "run": ctx}, indent=2) + "\n")
    with open(evid / "SHA256SUMS", "w") as f:
        for p in sorted(evid.iterdir()):
            if p.name != "SHA256SUMS":
                f.write(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n")
    if not ctx["live_evidence"]:
        print(f"NOTE: target-redirecting overrides {ctx['target_redirects']} => live_evidence=false (not live evidence)")
    for r in recs:
        print(f"{r['id']:7} {r['verdict']:14} {r.get('reason') or r.get('detail', '')[:90]}")
    vs = {r["verdict"] for r in recs}
    return 1 if FAIL in vs else 2 if BLIND in vs else 3 if not vs - {SKIP} else 0


if __name__ == "__main__":
    sys.exit(main())
