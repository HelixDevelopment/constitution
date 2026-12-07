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
Env: OC_BIN OC_EXPECT_VERSION OC_ONLY OC_EVID_DIR OC_N_ITER(>=3) OC_TIMEOUT OC_HOME OC_API_PATH
     OC_SKILLS_SRC OC_SKILLS_WIRED OC_EXT_FIXTURE   (the last five exist so mutations can be driven; defaults = real)
Exit: 4 refused (unknown id / N_ITER<3); 1 any FAIL; 2 any BLIND; 3 nothing executed (all SKIP); else 0.
Read-only on the host opencode config.
"""
from __future__ import annotations
import datetime, hashlib, json, os, pathlib, re, select, shutil, signal, socket, subprocess, sys, tempfile, time, urllib.error, urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
N_ITER = int(os.environ.get("OC_N_ITER", "3"))
TIMEOUT = int(os.environ.get("OC_TIMEOUT", "40"))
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


def parse_acp(text):
    for line in text.splitlines():
        try:
            j = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(j, dict) and j.get("id") == 1 and isinstance(j.get("result", {}).get("protocolVersion"), int) \
                and j["result"].get("agentInfo", {}).get("name") == "OpenCode":
            return True
    return False


def classify_api(code, ctype, body):
    return code == 401 and "json" in ctype and '"_tag"' in body


def skill_sets(src: pathlib.Path, wired: pathlib.Path):
    avail = {p.parent.name for p in src.glob("*/SKILL.md")} if src.is_dir() else set()
    good, bad = set(), set()
    if wired.is_dir():
        for l in wired.iterdir():
            tgt = (l.resolve() / "SKILL.md") if l.is_symlink() or l.is_dir() else None
            (good if tgt and tgt.is_file() and l.resolve().name == l.name else bad).add(l.name)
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


def check_wire(files, rc_wire, rc_verify, wire_out, verify_out, ext="hello-fixture"):
    ok = (rc_wire == 0 and rc_verify == 0 and f"{ext}.md" in files and "wired 1 shim" in wire_out and f"OK   {ext}" in verify_out)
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
    and not classify_api(401, "text/html", "x"),
    "OC-10": lambda: check_wire(["hello-fixture.md"], 0, 0, "wired 1 shim(s)", "OK   hello-fixture") == PASS
    and check_wire([], 0, 0, "wired 0 shim(s)", "nothing to verify") == FAIL,
    "OC-11": lambda: _n11(),
    "OC-12": lambda: _n12(),
}


def _n11():
    with tempfile.TemporaryDirectory(prefix="oc11n.") as d:
        d = pathlib.Path(d); (d / "s/a").mkdir(parents=True); (d / "s/b").mkdir(); (d / "s/a/SKILL.md").touch(); (d / "s/b/SKILL.md").touch()
        (d / "w").mkdir(); (d / "w/a").symlink_to(d / "s/a"); (d / "w/b").symlink_to(d / "s/b")
        good = classify_skills(*skill_sets(d / "s", d / "w"))[0] == PASS
        (d / "w/b").unlink(); (d / "w/b2").symlink_to(d / "s/b")
        return good and classify_skills(*skill_sets(d / "s", d / "w"))[0] == FAIL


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
    try:
        return sorted(json.loads(CFG.read_text()).get("mcp", {}).keys())   # NAMES only; opencode.json only (jsonc not read)
    except (OSError, json.JSONDecodeError, AttributeError):
        return None


def mcp_list():
    rc, out, err = run([OC_BIN, "mcp", "list"])
    return rc, ANSI.sub("", out + err)


def t02():
    rc, out = mcp_list()
    if rc is None:
        return BLIND, out, "binary not executable"
    v, obs = classify_mcp(out)
    return v, obs, f"jev line only is hashed (unrelated servers' text excluded); rc={rc}"


def t02f():
    rc, out = mcp_list()
    if rc is None:
        return BLIND, out, "binary not executable"
    names = declared_mcp()
    if names is None:
        return BLIND, "config unreadable", "declared MCP names not readable"
    v, obs = classify_mcp_all(names, out)
    return v, obs, f"{len(names)} declared in opencode.json vs listed by `mcp list` (extra listed names ignored)"


def t02c():
    try:
        url = json.loads(CFG.read_text())["mcp"]["cloudflare-docs"]["url"]
    except (OSError, KeyError, json.JSONDecodeError):
        return BLIND, "cloudflare-docs url not readable from config", "not declared/readable"
    rc, out, err = run(["curl", "-sS", "-m", "15", "-o", "/dev/null", "-w", "%{http_code}|%{remote_ip}", "-H", "Accept: text/event-stream", url])
    v, obs = classify_http(rc, out)
    if "|" in out:
        EXTRA["remote_ip_present"] = bool(out.split("|", 1)[1].strip())
    return v, f"GET declared cloudflare-docs url -> {obs}", "config NOT modified; removal needs operator decision §11.4.122"


def t07():
    p = subprocess.Popen([OC_BIN, "acp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
                         cwd=CWD, start_new_session=True)
    EXTRA.update(proc_ident(p.pid)); buf = ""
    try:
        p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": 1, "clientCapabilities": {}}}) + "\n")
        p.stdin.flush()
        end = time.time() + TIMEOUT
        while time.time() < end and not parse_acp(buf):
            r, _, _ = select.select([p.stdout], [], [], 0.5)
            if r:
                line = p.stdout.readline()
                if not line:
                    break
                buf += line
    except (OSError, ValueError):
        pass
    finally:
        kill_own(p)
    ok = parse_acp(buf)
    return (PASS if ok else FAIL), (clean(buf.strip()) if ok else "no valid initialize response within timeout"), "ACP initialize over stdio (bounded by OC_TIMEOUT)"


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
        ctl = http_get(port, "/zz-no-such-route-ctl")             # live negative control: unknown non-API route = HTML shell
        code, ctype, body = http_get(port, API_PATH)
        if code is None:
            return BLIND, f"GET {API_PATH} no response", "no response"
        if "json" in ctl[1]:
            return BLIND, "control route returned JSON; cannot tell shell from API", "negative control failed"
        tag = re.search(r'"_tag":"(\w+)"', body)
        obs = f"GET {API_PATH} -> {code} ctype={ctype.split(';')[0]} tag={tag.group(1) if tag else '-'} | control(/zz...)->{ctl[0]} {ctl[1].split(';')[0]}"
        return (PASS if classify_api(code, ctype, body) else FAIL), obs, "API layer answers (401 JSON _tag), distinct from the HTML shell; port randomised, not hashed"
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
    neg = wire_flow(False)                                     # live negative control: nothing enabled => nothing wired
    if neg[2]:
        return BLIND, "negative control wired something with no enabled extension", "engine behaves unexpectedly"
    rcw, rcv, files, ow, ov, marker = wire_flow(True)
    v = check_wire(files, rcw, rcv, ow, ov, EXT_FIXTURE.name)
    if v == PASS and not marker:
        v = FAIL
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
TESTS = {
    "OC-01": ("opencode --version", t01), "OC-02": ("opencode mcp list shows jev connected", t02),
    "OC-02F": ("every declared MCP server listed and connected", t02f), "OC-02C": ("cloudflare-docs MCP endpoint reachable", t02c),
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
            needle_ok = needle() if needle else True
        except Exception as e:                                   # a crashing needle is a failed needle
            needle_ok = False
        if not needle_ok:
            rec.update(verdict=BLIND, reason="control_needle_failed", iterations=[])
        else:
            its, verdicts, hashes, detail = [], [], [], ""
            for i in range(1, N_ITER + 1):
                EXTRA.clear()
                try:
                    v, obs, detail = fn()
                except Exception as e:                           # always write evidence
                    v, obs, detail = BLIND, f"exception {type(e).__name__}", "test crashed"
                obs = clean(obs)
                raw = evid / f"{tid}.iter{i}.raw"; raw.write_text(obs + "\n")
                h = hashlib.sha256(obs.encode()).hexdigest()
                its.append({"iter": i, "verdict": v, "obs_sha256": h, "raw": raw.name}); verdicts.append(v); hashes.append(h)
                for k, val in EXTRA.items():
                    rec["identity"][k] = val
            if len(set(verdicts)) > 1 or len(set(hashes)) > 1:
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
    only = [x for x in os.environ.get("OC_ONLY", "").split(",") if x] or list(TESTS)
    unknown = [x for x in only if x not in TESTS]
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
