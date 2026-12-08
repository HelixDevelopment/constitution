#!/usr/bin/env python3
"""Paired mutation checks for pi_live_matrix.py.  GATE-LOGIC DOUBLES ONLY (§11.4.289(C)(2)):
fixture agent dirs / pi wrapper scripts exist solely to prove the harness verdict logic tracks the
real condition; nothing here is evidence of pi behaviour. Exit 0 only if every case gives the wanted
verdict and the exit-code contract holds.
HERMETIC (round 5): every harness run gets a fixture agent dir (PI_AGENT_DIR; never the operator's ~/.pi/agent),
HOME=<W>/home, XDG_CONFIG_HOME=<W>/home/.config, PI_OFFLINE=1, and the harness re-executes itself inside its own
bubblewrap overlay of the real home directory, so nothing pi writes reaches the real ~/.pi or ~/.config. No case feeds
the host's real `pi list` (the round-4 `reallist` wrapper is gone). Fixture agent dirs link the installed npm packages
read-only (symlinks into ~/.pi/agent/npm/node_modules). No model call is made.
ORACLE: wants for the pi-decided cases (P13 package enablement, P12 MCP implementation, the P07 route cases) are COMPUTED
from pi 1.8.0's own exported functions by oracle.mjs (written below; independent wiring from the harness helpers: trust is the
fixture's DECLARED trust, packages are identified by node_modules path, the default comes from SettingsManager directly). It runs
inside its own bwrap overlay with the same hermetic HOME.
PIMUT_ONLY=<regex> runs only the matching case names (used for the RED capture on the previous commit); PIMUT_WRAP_HARNESS=1
wraps each harness run in the suite's own overlay, needed only for a harness that predates its self-sandbox (RED capture)."""
import json, os, pathlib, pwd, re, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
DRV = HERE / "pi_live_matrix.py"
REAL_PI = shutil.which("pi")
if not REAL_PI:
    print("SKIP(hardware_not_present): no pi CLI"); sys.exit(3)
REAL_HOME = pathlib.Path(pwd.getpwuid(os.getuid()).pw_dir)
PK = os.environ.get("PI_PACKAGE_DIR") or str(REAL_HOME / ".pi/agent/install/releases/1.8.0/node_modules/@earendil-works/pi-coding-agent")
NM = REAL_HOME / ".pi/agent/npm/node_modules"   # installed packages, linked read-only into fixtures
BWRAP = shutil.which("bwrap")
if not BWRAP:
    print("BLIND: no bwrap; the suite cannot keep pi away from the real home directory"); sys.exit(2)
ONLY = re.compile(os.environ.get("PIMUT_ONLY") or ".*")
W = pathlib.Path(tempfile.mkdtemp(prefix="pimut_", dir=os.environ.get("TMPDIR") or "/mnt/DATA7TB/claude-tmp"))
assert str(W) and W.name.startswith("pimut_") and REAL_HOME not in W.parents
HH = W / "home"; (HH / ".config").mkdir(parents=True)
HENV = {"HOME": str(HH), "XDG_CONFIG_HOME": str(HH / ".config"), "XDG_DATA_HOME": str(REAL_HOME / ".local/share"),
        "PI_OFFLINE": "1", "PI_PACKAGE_DIR": PK, "TMPDIR": str(W)}
EMPTYP = W / "emptyproj"; EMPTYP.mkdir()
res, fails = [], 0
srv = {"command": "/bin/false", "args": []}
PROXY = "http://127.0.0.1:41977/anthropic/v1/messages"
FXPA = "http://127.0.0.1:41977/anthropic"
NPM_ALL = ["pi-multi-account", "@pi-plugins/no-spinner", "pi-static-working-indicator", "pi-mcp-adapter"]
pkgver = lambda n: json.loads((NM / n / "package.json").read_text())["version"]

ORACLE = W / "oracle.mjs"
ORACLE.write_text(r"""
import { readFileSync } from "node:fs";
import { join } from "node:path";
process.env.PI_OFFLINE = "1";
const [cmd, pk, cwd, agentDir, trusted] = process.argv.slice(2);
const { SettingsManager } = await import(pk + "/dist/core/settings-manager.js");
const sm = SettingsManager.create(cwd, agentDir, { projectTrusted: trusted === "1" });
if (cmd === "resolve") {
  const { DefaultPackageManager } = await import(pk + "/dist/core/package-manager.js");
  const r = await new DefaultPackageManager({ cwd, agentDir, settingsManager: sm, builtinExtensions: ["mcp"] }).resolve();
  const by = {};
  for (const e of r.extensions) {
    let k = null;
    if (e.path.startsWith("builtin:")) k = e.path;
    else { const m = e.path.match(/\/node_modules\/((?:@[^/]+\/)?[^/]+)\//); if (m) k = m[1]; }
    if (!k) continue;
    const b = (by[k] ??= { enabled: 0, total: 0, versions: [] });
    b.total++; if (e.enabled === true) b.enabled++;
    const root = e.metadata?.packageRoot;
    if (root) { try { const v = JSON.parse(readFileSync(join(root, "package.json"), "utf8")).version; if (!b.versions.includes(v)) b.versions.push(v); } catch {} }
  }
  console.log(JSON.stringify(by));
} else if (cmd === "route") {
  const { ModelRuntime } = await import(pk + "/dist/core/model-runtime.js");
  const { AuthStorage } = await import(pk + "/dist/core/auth-storage.js");
  const { InMemoryCodingAgentModelsStore } = await import(pk + "/dist/core/models-store.js");
  const prov = sm.getDefaultProvider() ?? null, model = sm.getDefaultModel() ?? null;
  const rt = await ModelRuntime.create({ credentials: AuthStorage.inMemory(), modelsPath: join(agentDir, "models.json"),
    modelsStore: new InMemoryCodingAgentModelsStore(), refreshOnCreate: false });
  const m = prov && model ? rt.getModel(prov, model) : null;
  console.log(JSON.stringify({ provider: prov, model, found: !!m, baseUrl: m?.baseUrl ?? null, api: m?.api ?? null }));
}
""")


def ovl(cwd):
    """bwrap prefix: the real home becomes a copy-on-write overlay whose upper dir is a scratch dir under W (bwrap cannot nest here)"""
    u = pathlib.Path(tempfile.mkdtemp(prefix="ovl_", dir=W)); (u / "u").mkdir(); (u / "w").mkdir()
    return [BWRAP, "--dev-bind", "/", "/", "--overlay-src", str(REAL_HOME), "--overlay", str(u / "u"), str(u / "w"), str(REAL_HOME), "--chdir", str(cwd), "--"]


def sandboxed(cmd, cwd, extra_env=None):
    """run cmd inside ovl(), hermetic HOME"""
    e = dict(os.environ, **HENV); e.update(extra_env or {})
    return subprocess.run(ovl(cwd) + list(cmd), capture_output=True, text=True, env=e, timeout=300)


def oracle(cmd, cwd, ad, trusted=False):
    p = sandboxed(["node", str(ORACLE), cmd, PK, str(cwd), str(ad), "1" if trusted else "0"], cwd)
    try:
        return json.loads(p.stdout.strip().splitlines()[-1])
    except Exception:
        return None


def want_p13(cwd, ad, trusted=False):
    """pi decides: PASS iff resolve() enables >=1 extension of a working-indicator package (no-spinner or the alternate)"""
    o = oracle("resolve", cwd, ad, trusted)
    if o is None:
        return None, None
    n = sum(o.get(k, {}).get("enabled", 0) for k in ("@pi-plugins/no-spinner", "pi-static-working-indicator"))
    return ("PASS" if n >= 1 else "FAIL"), {k: o.get(k) for k in ("@pi-plugins/no-spinner", "pi-static-working-indicator")}


def want_p12(cwd, ad, trusted=False, pin="7.0.1"):
    """pi decides which MCP implementation loads: adapter enabled (pinned version) -> PASS for user-scope jev+codegraph;
    adapter not enabled and builtin:mcp enabled -> BLIND (builtin path not modelled); neither -> FAIL"""
    o = oracle("resolve", cwd, ad, trusted)
    if o is None:
        return None, None
    a, b = o.get("pi-mcp-adapter", {}), o.get("builtin:mcp", {})
    if a.get("enabled", 0) >= 1:
        w = "PASS" if a.get("versions") == [pin] else "FAIL"
    else:
        w = "BLIND" if b.get("enabled", 0) >= 1 else "FAIL"
    return w, {"adapter": a or None, "builtin:mcp": b or None}


def want_p07(cwd, ad, pmap, trusted=False, policy_model=("fxp", "claude-haiku-4-5")):
    """pi decides the effective default and its route; PASS only for the policy model on the matrix protocol + URL + mapped provider"""
    o = oracle("route", cwd, ad, trusted)
    if o is None:
        return None, None
    ok = ((o["provider"], o["model"]) == policy_model and o["found"] and o["api"] == "anthropic-messages"
          and (o["baseUrl"] or "").rstrip("/") + "/v1/messages" == PROXY and pmap.get(o["provider"]) == "claude")
    return ("PASS" if ok else "FAIL"), o


def wrapper(name, body):
    p = W / ("pi_" + name)
    p.write_text('#!/usr/bin/env bash\n%s\nexec %s "$@"\n' % (body, REAL_PI)); p.chmod(0o755)
    return str(p)


DEFAULT = object()


def agent(name, settings=DEFAULT, mcp=None, links=None, auth=None, trust=None, adapter=None, models=None, npm=NPM_ALL):
    d = W / ("agent_" + name); d.mkdir()
    if settings is DEFAULT:
        settings = DEFAULT_SETTINGS
    for fn, v in (("settings.json", settings), ("mcp.json", mcp), ("auth.json", {} if auth is None else auth), ("trust.json", trust), ("mcp-adapter.json", adapter), ("models.json", models)):
        if v is not None:
            (d / fn).write_text(json.dumps(v))
    for n in npm:
        l = d / "npm/node_modules" / n; l.parent.mkdir(parents=True, exist_ok=True); l.symlink_to(NM / n)
    if links:
        (d / "extensions").mkdir()
        for k, t in links.items():
            (d / "extensions" / k).symlink_to(t)
    return str(d)


def run(name, tid, want, pi=None, ad=None, drv=DRV, env=None, iters=1, want_rc=None, cwd=None, blind_ok=False, rc_nonzero=False, premise=None):
    global fails
    if not ONLY.search(name):
        return None
    if want is None:
        fails += 1; print("FAIL %-9s %-4s oracle unavailable (pi code could not decide)" % (name, tid), flush=True); return None
    e = {k: v for k, v in os.environ.items() if k not in ("PI_CODING_AGENT_DIR", "PI_AGENT_DIR")}
    e.update(HENV); e["PI_MATRIX_PI_BIN"] = pi or REAL_PI; e["PI_AGENT_DIR"] = ad or BASE_AD
    e["PI_MATRIX_CWD"] = str(EMPTYP)
    e.update(env or {})
    out = W / ("o_" + name)
    # PIMUT_WRAP_HARNESS=1 only for the RED capture on a harness that predates its own sandbox (round 4): the suite wraps it
    pre = ovl(cwd or W) if os.environ.get("PIMUT_WRAP_HARNESS") == "1" else []
    p = subprocess.run(pre + [sys.executable, "-I", str(drv), "--only", tid, "--out", str(out), "--iterations", str(iters), "--spacing", "0"],
                       capture_output=True, text=True, env=e, timeout=900, cwd=cwd or str(W))
    try:
        s = json.loads((out / "summary.json").read_text())
        t = next(x for x in s["tests"] if x["id"] == tid); got = t["verdict"]
        det = s["determinism"][tid]["identical"]
    except Exception:
        s, got, det = None, "NOFILE", None
    if want == "identical=False":
        ok = det is False; shown = "identical=%s" % det
    else:
        ok = got == want or (blind_ok and got == "BLIND"); shown = got
    if rc_nonzero:
        ok = ok and p.returncode != 0; shown += " rc=%d" % p.returncode
    if want_rc is not None and p.returncode != want_rc:
        ok = False; shown += " rc=%d(want %d)" % (p.returncode, want_rc)
    fails += 0 if ok else 1
    print("%s %-9s %-4s want=%-24s got=%s%s" % ("PASS" if ok else "FAIL", name, tid, want, shown, ("  premise=" + json.dumps(premise, sort_keys=True)) if premise is not None else ""), flush=True)
    return s


GOOD = ["npm:pi-multi-account", "npm:@pi-plugins/no-spinner", "npm:pi-static-working-indicator"]
good_settings = {"packages": GOOD}
DEFAULT_SETTINGS = {"packages": GOOD + ["npm:pi-mcp-adapter"], "extensions": ["-builtin:mcp"]}
FIX_AUTH = {"anthropic": {"type": "api_key", "key": "pimut-fixture-not-a-credential"}}
rc_, rj = REPO / "plugins/pi-constitution/pi-constitution.ts", REPO / "plugins/pi-jev-gate/pi-jev-gate.ts"
BASE_AD = agent("base", auth=FIX_AUTH, links={"pi-constitution.ts": str(rc_), "pi-jev-gate.ts": str(rj)}, mcp={"mcpServers": {"jev": srv, "codegraph": srv}})
RC = {"PASS": 0, "FAIL": 1, "BLIND": 2}
# ---- baselines (unmutated, fixture-positive: BASE_AD carries the required packages, a fixture credential name, the repo extension links)
for tid in ("P01", "P02", "P03", "P05D", "P11", "P13"):
    run("base_" + tid, tid, "PASS", want_rc=0)
# ---- P01
run("badver", "P01", "FAIL", pi=wrapper("badver", '[ "${1:-}" = "--version" ] && { echo 9.9.9; exit 0; }'), want_rc=1)
run("silentver", "P01", "BLIND", pi=wrapper("silentver", '[ "${1:-}" = "--version" ] && exit 0'), want_rc=2)
# ---- P02
run("nolist", "P02", "FAIL", pi=wrapper("nolist", '[ "${1:-}" = "list" ] && { printf "User packages:\\n  npm:pi-lmstudio\\n    /x\\n"; exit 0; }'))
run("blindlist", "P02", "BLIND", pi=wrapper("blindlist", '[ "${1:-}" = "list" ] && exit 0'))
run("flap", "P02", "identical=False", iters=3, pi=wrapper("flap",
    'C="%s/c"; [ "${1:-}" = "list" ] && { n=$(( $(cat "$C" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$C"; if [ $((n %% 2)) -eq 1 ]; then "%s" list | awk \'/^  npm:pi-multi-account$/ {getline; next} {print}\'; else "%s" list; fi; exit 0; }' % (W, REAL_PI, REAL_PI)))
# ---- P03
badauth = lambda st, rc: wrapper("auth" + st, '[ "${1:-}" = "auth" ] && { echo "{\\"status\\":\\"%s\\",\\"provider\\":\\"x\\"}"; exit %d; }' % (st, rc))
run("garbage", "P03", "FAIL", pi=wrapper("garbage", '[ "${1:-}" = "auth" ] && { echo garbage; exit 0; }'))
run("allinvalid", "P03", "FAIL", pi=badauth("invalid", 2))
run("allnotready", "P03", "FAIL", pi=badauth("not_ready", 1))
run("rcmismatch", "P03", "FAIL", pi=badauth("ready", 2))
# ---- P04: fixture-positive baseline, live host, round-1/2 reviewer mutants (R8, R9, R9b, D1)
cleanproj = W / "cleanproj"; cleanproj.mkdir()
def skill(dirpath, name, desc="d"):
    q = pathlib.Path(dirpath) / name; q.mkdir(parents=True); (q / "SKILL.md").write_text("---\nname: %s\ndescription: %s\n---\nbody\n" % (name, desc)); return q
run("base_P04", "P04", "PASS", ad=agent("p04clean", settings=good_settings), env={"PI_MATRIX_CWD": str(cleanproj)})
a4h = agent("p04h", settings=good_settings); skill(pathlib.Path(a4h) / "skills", "nodescr", ""); (pathlib.Path(a4h) / "skills/nodescr/SKILL.md").write_text("---\nname: nodescr\n---\nbody\n")
run("P04_host_replica", "P04", "FAIL", ad=a4h, env={"PI_MATRIX_CWD": str(cleanproj)}, want_rc=1)  # replica of the live host: user-scope frontmatter warning, untrusted cwd
blind = W / "blind_helper.mjs"; blind.write_text('console.log(JSON.stringify({skills:0,diagnostics:[]}))\n')
run("P04_blind", "P04", "BLIND", env={"PI_MATRIX_SKILLDIAG_HELPER": str(blind)}, want_rc=2)
bs = W / "badskills/nodesc"; bs.mkdir(parents=True); (bs / "SKILL.md").write_text("---\nname: nodesc\n---\nbody\n")
p8 = W / "proj_R8"; p8.mkdir()
run("R8_settings_skills", "P04", "FAIL", ad=agent("R8", settings={"skills": [str(bs)]}), env={"PI_MATRIX_CWD": str(p8)})
a9 = agent("R9", settings={}, auth=None); skill(pathlib.Path(a9) / "skills", "dup", "user copy"); (pathlib.Path(a9) / "trust.json").write_text("{}")
p9 = W / "proj_R9"; skill(p9 / ".pi/skills", "dup", "project copy")
run("R9_untrusted_nocollision", "P04", "PASS", ad=a9, env={"PI_MATRIX_CWD": str(p9)})
a9b = agent("R9b", settings={}); skill(pathlib.Path(a9b) / "skills", "dup", "user copy"); p9b = W / "proj_R9b"; skill(p9b / ".pi/skills", "dup", "project copy")
(pathlib.Path(a9b) / "trust.json").write_text(json.dumps({str(p9b.resolve()): True}))
run("R9b_trusted_collision", "P04", "FAIL", ad=a9b, env={"PI_MATRIX_CWD": str(p9b)})
alt = W / "alt_helper.mjs"; cnt = W / "cnt"
alt.write_text("import fs from 'node:fs'; import {spawnSync} from 'node:child_process'; const a = process.argv.slice(2); const extra = a.slice(4);\n"
               "if (extra.length) { const r = spawnSync('node', [%r, ...a], {encoding: 'utf8'}); process.stdout.write(r.stdout); process.exit(0); }\n"
               "const c = %r; const n = (+((fs.existsSync(c) && fs.readFileSync(c, 'utf8')) || 0)) + 1; fs.writeFileSync(c, String(n)); const k = n %% 2;\n"
               "console.log(JSON.stringify({skills: 1, trusted: false, diagnostics: Array.from({length: k}, (_, i) => ({type: 'warning', message: 'm' + i, path: '/x', collision: null}))}))\n" % (str(HERE / "helpers/skill_diag.mjs"), str(cnt)))
run("D1_flap", "P04", "identical=False", iters=3, env={"PI_MATRIX_SKILLDIAG_HELPER": str(alt)}, rc_nonzero=True)
# N8: FAIL,FAIL,PASS across iterations (not alternating): the final verdict is NOT the last iteration's PASS -> rc != 0
cnt8 = W / "cnt8"; flap8 = W / "flap8.mjs"
flap8.write_text("import fs from 'node:fs'; import {spawnSync} from 'node:child_process'; const a = process.argv.slice(2); const extra = a.slice(4);\n"
                 "if (extra.length) { const r = spawnSync('node', [%r, ...a], {encoding: 'utf8'}); process.stdout.write(r.stdout); process.exit(0); }\n"
                 "const c = %r; const n = (+((fs.existsSync(c) && fs.readFileSync(c, 'utf8')) || 0)) + 1; fs.writeFileSync(c, String(n)); const k = n < 3 ? 1 : 0;\n"
                 "console.log(JSON.stringify({skills: 1, trusted: false, diagnostics: Array.from({length: k}, (_, i) => ({type: 'warning', message: 'm', path: '/x', collision: null}))}))\n" % (str(HERE / "helpers/skill_diag.mjs"), str(cnt8)))
run("N8_flap_FFP", "P04", "FAIL", ad=agent("n8", settings=good_settings), env={"PI_MATRIX_CWD": str(cleanproj), "PI_MATRIX_SKILLDIAG_HELPER": str(flap8)}, iters=3, rc_nonzero=True)
# N3 defaultProjectTrust=always: pi trusts the project -> its bad project skill yields a diagnostic (pi branch, not a trust.json entry)
def badproj(n):
    p = W / ("badproj_" + n); skill(p / ".pi/skills", "projbad", ""); (p / ".pi/skills/projbad/SKILL.md").write_text("---\nname: projbad\n---\nbody\n"); return str(p)
run("N3_default_trust_always", "P04", "FAIL", ad=agent("n3", settings={"defaultProjectTrust": "always"}), env={"PI_MATRIX_CWD": badproj("n3")})
run("N3c_no_setting_untrusted", "P04", "PASS", ad=agent("n3c", settings={}), env={"PI_MATRIX_CWD": badproj("n3c")})
run("N3n_default_trust_never", "P04", "PASS", ad=agent("n3n", settings={"defaultProjectTrust": "never"}), env={"PI_MATRIX_CWD": badproj("n3n")})
# ---- P05 (doctor audit needs a model session) and P05D (detection predicate, unit-class)
run("P05_skip", "P05", "SKIP(operator_attended)", want_rc=3)  # F-5: an all-SKIP selection must not exit 0


def tree_variant(name, content=None, drop_git=False):
    t = W / ("tree_" + name)
    shutil.copytree(REPO, t, symlinks=True, ignore=shutil.ignore_patterns(".git", "docs", "submodules", "node_modules", "*.pdf"))
    if content is not None:
        (t / "plugins/pi-constitution/detect.test.mjs").write_text(content)
    return t / "tests/agents/pi/pi_live_matrix.py"
run("M5a_nogit", "P05D", "FAIL", drv=tree_variant("nogit"))
run("M5b_gutted", "P05D", "FAIL", drv=tree_variant("gutted", 'console.log("11/11 passed")\n'))
run("M5c_crash", "P05D", "FAIL", drv=tree_variant("crash", 'throw new Error("boom")\n'))
run("R10_fakepass", "P05D", "FAIL", drv=tree_variant("fake", "for (let i = 0; i < 11; i++) console.log('PASS fake' + i)\n"))
run("M5d_zero", "P05D", "FAIL", drv=tree_variant("zero", 'console.log("0/0 passed")\n'))
# ---- P06/P08/P09/P10 SKIP closed-set code
for t in ("P06", "P08", "P09", "P10"):
    run("skip_" + t, t, "SKIP(operator_attended)", want_rc=3)
# ---- P07: committed (git) fixture trees with a model matrix + optional in-tree policy; the validated PROVIDER ROUTE is bound
# (pi's models.json baseUrl origin == matrix record url origin). The policy path is NOT env-redirectable.
import hashlib
PROXY = "http://127.0.0.1:41977/anthropic/v1/messages"
def mrec(model, verdict, url=PROXY):
    return {"provider": "claude", "model": model, "verdict": verdict, "codes": [], "url": url}
FXMODELS = ["claude-sonnet-x", "claude-haiku-4-5", "claude-sonnet-4-5", "claude-sonnet-4-6", "claude-opus-5", "llama-3.1-8b-instant"]
def models_json(prov="fxp", base="http://127.0.0.1:41977/anthropic", ids=FXMODELS, api="anthropic-messages"):
    return {"providers": {prov: {"baseUrl": base, "api": api, "apiKey": "x", "models": [{"id": m} for m in ids]}}}
PMAP = {"fxp": "claude", "fxp2": "claude", "fxp3": "claude", "fxo": "claude", "fcm-or": "claude", "fcm-openrouter": "claude", "anthropic": "claude", "no-such-provider": "claude"}
def gitc(t, *a):
    subprocess.run(["git", "-C", str(t), "-c", "user.name=x", "-c", "user.email=x@x", "-c", "commit.gpgsign=false", *a], check=True, capture_output=True)
def p07tree(name, runs=None, policy=None, tamper=False, real=False, forged=None, pmap=PMAP):
    t = W / ("t07_" + name); (t / "tests/agents").mkdir(parents=True); shutil.copytree(HERE, t / "tests/agents/pi", ignore=shutil.ignore_patterns("__pycache__"))
    def put(dname, records):
        d = t / "docs/qa/live_model_matrix" / dname; d.mkdir(parents=True)
        raw = json.dumps({"records": records}).encode(); (d / "matrix.json").write_bytes(raw)
        (d / "matrix.json.sha256").write_text(hashlib.sha256(raw).hexdigest() + "  matrix.json\n"); return d
    if real:
        shutil.copytree(REPO / "docs/qa/live_model_matrix", t / "docs/qa/live_model_matrix")
    for k, recs in enumerate(runs or []):
        put("2026120%dT000000Z" % (k + 1), recs)
    if policy is not None:
        (t / "tests/agents/pi/default_model_policy.json").write_text(json.dumps(policy))
    (t / "tests/agents/pi/pi_matrix_provider_map.json").write_text(json.dumps({"_doc": "fixture", "map": pmap}))
    gitc(t, "init", "-q"); gitc(t, "add", "-A"); gitc(t, "commit", "-q", "-m", "fx")
    if forged:
        put(forged[0], forged[1])        # untracked, self-consistent sidecar
    if tamper:
        d = sorted((t / "docs/qa/live_model_matrix").glob("*"))[-1]; (d / "matrix.json").write_bytes((d / "matrix.json").read_bytes().replace(b"PASS", b"PASS "))
    return t / "tests/agents/pi/pi_live_matrix.py"
def mk(n, prov, mod, models=None):
    return agent(n, settings=dict(good_settings, defaultProvider=prov, defaultModel=mod), models=models or models_json())
M_SON = [mrec("claude-sonnet-x", "PASS"), mrec("claude-haiku-4-5", "PASS"), mrec("claude-opus-5", "FAIL"), mrec("claude-sonnet-4-5", "FAIL")]
M_HAI = [mrec("claude-haiku-4-5", "PASS"), mrec("claude-sonnet-4-6", "FAIL"), mrec("claude-opus-5", "FAIL"), mrec("claude-sonnet-4-5", "FAIL")]
M_HAI_FLAKY = [mrec("claude-haiku-4-5", "FAIL"), mrec("claude-sonnet-4-6", "FAIL"), mrec("claude-opus-5", "FAIL"), mrec("claude-sonnet-4-5", "FAIL")]
M_HAI_PASS_ELSEWHERE = [mrec("claude-haiku-4-5", "PASS", "https://openrouter.ai/api/v1/chat"), mrec("claude-opus-5", "FAIL")]
POL = {"model": "fxp/claude-haiku-4-5", "reason": "only validated model; sonnet 429/404", "evidence": "docs/qa/live_model_matrix/20261201T000000Z/matrix.json"}
POL2 = dict(POL, evidence="docs/qa/live_model_matrix/20261202T000000Z/matrix.json")
run("base_P07", "P07", "PASS", drv=p07tree("base", [M_SON]), ad=mk("p7s", "fxp", "claude-sonnet-x"), want_rc=0)
run("P07_haiku_policy", "P07", "PASS", drv=p07tree("hp", [M_HAI], POL), ad=mk("p7h", "fxp", "claude-haiku-4-5"))
run("R1_phantom404", "P07", "FAIL", drv=p07tree("r1", [M_HAI], POL), ad=mk("p7r1", "fxp", "claude-sonnet-4-5"))
run("R2_sonnet429", "P07", "FAIL", drv=p07tree("r2", [M_HAI], POL), ad=mk("p7r2", "fxp", "claude-sonnet-4-6"))
run("R3_freesonnet", "P07", "FAIL", drv=p07tree("r3", [M_SON], POL), ad=mk("p7r3", "fcm-openrouter", "anthropic/claude-sonnet-4:free"))
run("R4_selfpolicy", "P07", "FAIL", drv=p07tree("r4", [M_HAI], {"model": "fxp/llama-3.1-8b-instant", "reason": "x"}), ad=mk("p7r4", "fxp", "llama-3.1-8b-instant"))
run("R5_opus429", "P07", "FAIL", drv=p07tree("r5", [M_HAI], POL), ad=mk("p7r5", "fxp", "claude-opus-5"))
run("M7a_fable", "P07", "FAIL", drv=p07tree("a", [M_SON]), ad=mk("p7a", "anthropic", "claude-fable-5"))
run("M7b_none", "P07", "FAIL", drv=p07tree("b", [M_SON]), ad=agent("p7b", settings=dict(good_settings)))
run("M7c_host_replica", "P07", "FAIL", drv=p07tree("c", [M_SON]), ad=mk("p7c", "fcm-openrouter", "nvidia/nemotron-3.5-super-vl:free"), want_rc=1)
run("M7d_weak", "P07", "FAIL", drv=p07tree("d", [M_HAI], POL), ad=mk("p7d", "fxp", "llama-3.1-8b-instant"))
run("M7e_noevidence", "P07", "FAIL", drv=p07tree("e", [M_HAI], {"model": "fxp/claude-haiku-4-5", "reason": "r"}), ad=mk("p7e", "fxp", "claude-haiku-4-5"))
run("M7f_nopolicy", "P07", "FAIL", drv=p07tree("f", [M_HAI]), ad=mk("p7f", "fxp", "claude-haiku-4-5"))
envp = W / "envpolicy.json"; envp.write_text(json.dumps(POL))
run("M7g_envredirect", "P07", "FAIL", drv=p07tree("g", [M_HAI]), ad=mk("p7g", "fxp", "claude-haiku-4-5"), env={"PI_MATRIX_POLICY_FILE": str(envp)})
run("M7h_sonnet_exists_haiku_default", "P07", "FAIL", drv=p07tree("h", [M_SON], POL), ad=mk("p7hh", "fxp", "claude-haiku-4-5"))
run("M7i_tampered_matrix", "P07", "BLIND", drv=p07tree("i", [M_SON], tamper=True), ad=mk("p7i", "fxp", "claude-sonnet-x"))
# round 3 reviewer mutants + structural needles (provider/route binding, git-tracked evidence, recent-K stability)
run("N1a_phantom_provider", "P07", "FAIL", drv=p07tree("n1a", [M_SON]), ad=mk("n1a", "no-such-provider", "claude-sonnet-x"))
orm = models_json("fcm-or", "https://openrouter.ai/api/v1", ["anthropic/claude-haiku-4-5", "claude-haiku-4-5"])
POL_OR = {"model": "fcm-or/claude-haiku-4-5", "reason": "only validated model", "evidence": "docs/qa/live_model_matrix/20261201T000000Z/matrix.json"}
run("N1b_unvalidated_route", "P07", "FAIL", drv=p07tree("n1b", [M_HAI], POL_OR), ad=mk("n1b", "fcm-or", "claude-haiku-4-5", orm))
run("N1b2_route_pass_elsewhere", "P07", "FAIL", drv=p07tree("n1b2", [M_HAI_PASS_ELSEWHERE], POL_OR), ad=mk("n1b2", "fxp", "claude-haiku-4-5"))
run("N1b3_builtin_route", "P07", "FAIL", drv=p07tree("n1b3", [M_HAI], dict(POL, model="anthropic/claude-haiku-4-5")), ad=agent("n1b3", settings=dict(good_settings, defaultProvider="anthropic", defaultModel="claude-haiku-4-5")))
forged = ("20991231T235959Z", [mrec("claude-sonnet-4-6", "PASS"), mrec("claude-opus-5", "FAIL")])
run("N2_forged_untracked", "P07", "FAIL", drv=p07tree("n2", real=True, forged=forged), ad=mk("n2", "fxp", "claude-sonnet-4-6"))
run("N2b_forged_only_untracked", "P07", "BLIND", drv=p07tree("n2b", forged=forged), ad=mk("n2b", "fxp", "claude-sonnet-4-6"))
run("G6_flaky_recent", "P07", "FAIL", drv=p07tree("g6", [M_HAI_FLAKY, M_HAI], POL2), ad=mk("g6", "fxp", "claude-haiku-4-5"))
run("G6_stable_recent", "P07", "PASS", drv=p07tree("g6ok", [M_HAI, M_HAI], POL2), ad=mk("g6ok", "fxp", "claude-haiku-4-5"))
# ---- P11
stale = W / "stale/plugins"; (stale / "pi-constitution").mkdir(parents=True); (stale / "pi-jev-gate").mkdir(parents=True)
(stale / "pi-constitution/pi-constitution.ts").write_text("// stale empty copy\n")
(stale / "pi-jev-gate/pi-jev-gate.ts").write_text("this is not valid typescript ((( ;\n")
rc_, rj = REPO / "plugins/pi-constitution/pi-constitution.ts", REPO / "plugins/pi-jev-gate/pi-jev-gate.ts"
run("P11_ok", "P11", "PASS", ad=agent("p11ok", settings=good_settings, links={"pi-constitution.ts": str(rc_), "pi-jev-gate.ts": str(rj)}))
run("M11a_dangling", "P11", "FAIL", ad=agent("p11a", links={"pi-constitution.ts": "/nonexistent/x.ts", "pi-jev-gate.ts": str(rj)}))
run("M11b_stale", "P11", "FAIL", ad=agent("p11b", links={"pi-constitution.ts": str(stale / "pi-constitution/pi-constitution.ts"), "pi-jev-gate.ts": str(rj)}))
run("M11c_stderr", "P11", "FAIL", pi=wrapper("p11c", 'for a in "$@"; do [ "$a" = "-e" ] && { echo "Error: Failed to load extension x: ParseError" >&2; break; }; done'),
    ad=agent("p11c", links={"pi-constitution.ts": str(rc_), "pi-jev-gate.ts": str(rj)}))
run("M11d_jevbad", "P11", "FAIL", ad=agent("p11d", links={"pi-constitution.ts": str(rc_), "pi-jev-gate.ts": str(stale / "pi-jev-gate/pi-jev-gate.ts")}))
# ---- P12 (cwd = repo; adapter resolver + applyProjectServerTrust + isServerDisabled)
def proj(n, servers, fname=".pi/mcp.json"):
    d = W / ("proj_" + n); (d / pathlib.Path(fname).parent).mkdir(parents=True, exist_ok=True); (d / fname).write_text(json.dumps({"mcpServers": servers})); return str(d)
run("P12_host_replica", "P12", "FAIL", ad=agent("p12h", mcp={"mcpServers": {}}), env={"PI_MATRIX_CWD": proj("host", {"codegraph": srv})}, want_rc=1)  # replica: jev absent, codegraph project-scope at an untrusted cwd
run("base_P12", "P12", "PASS", ad=agent("p12a", mcp={"mcpServers": {"jev": srv, "codegraph": srv}}), env={"PI_MATRIX_CWD": proj("none", {})}, want_rc=0)
run("M12b_enabledfalse", "P12", "FAIL", ad=agent("p12b", mcp={"mcpServers": {"jev": dict(srv, enabled=False), "codegraph": dict(srv, enabled=False)}}), env={"PI_MATRIX_CWD": proj("none2", {})})
# pi-format `disabled:true` is ignored by the adapter (author was right in round 1)
run("M12b2_disabledtrue_ignored", "P12", "PASS", ad=agent("p12b2", mcp={"mcpServers": {"jev": dict(srv, disabled=True), "codegraph": dict(srv, disabled=True)}}), env={"PI_MATRIX_CWD": proj("none2b", {})})
run("M12c_substr", "P12", "FAIL", ad=agent("p12c", mcp={"mcpServers": {"jevons-econ": srv, "codegraph": srv}}), env={"PI_MATRIX_CWD": proj("none3", {})})
run("M12d_zero", "P12", "FAIL", ad=agent("p12d", mcp={"mcpServers": {}}), env={"PI_MATRIX_CWD": proj("none4", {})})
# project-scope registration in an UNTRUSTED cwd is blocked by the adapter -> FAIL (round-1 M12e expectation was wrong)
run("M12e_projscope_untrusted", "P12", "FAIL", ad=agent("p12e", mcp={"mcpServers": {"jev": srv}}), env={"PI_MATRIX_CWD": proj("both", {"codegraph": srv})})
run("R6_untrusted_codegraph", "P12", "FAIL", ad=agent("R6", mcp={"mcpServers": {"jev": srv}}), env={"PI_MATRIX_CWD": proj("R6", {"codegraph": srv})})
a7 = pathlib.Path(agent("R7", mcp={"mcpServers": {}})); (a7 / "trust.json").write_text(json.dumps({str(W): True}))
run("R7_trusted_needs_approval", "P12", "FAIL", ad=str(a7), env={"PI_MATRIX_CWD": proj("R7", {"jev": dict(srv, enabled=False), "codegraph": srv}, ".mcp.json")})
a7b = pathlib.Path(agent("R7b", mcp={"mcpServers": {}})); (a7b / "trust.json").write_text("{}")
(a7b / "mcp-adapter.json").write_text(json.dumps({"mcpServers": {"jev": dict(srv, enabled=False), "codegraph": srv}}))
run("R7b_std_enabledfalse_ignored", "P12", "PASS", ad=str(a7b), env={"PI_MATRIX_CWD": proj("R7b", {})})
# ---- P13: wants computed by pi's own resolve() (oracle); fixtures only (the round-4 `reallist` host feed is removed)
def p13(name, settings, npm=NPM_ALL, cwd=None, trust=None, trusted=False, want_rc=None):
    ad = agent(name, settings=settings, npm=npm, trust=trust)
    c = cwd or EMPTYP
    w, prem = want_p13(c, ad, trusted)
    return run(name, "P13", w, ad=ad, env={"PI_MATRIX_CWD": str(c)}, premise=prem, want_rc=want_rc)
p13("M13a_not_installed", good_settings, npm=["pi-multi-account", "pi-mcp-adapter"])
p13("M13b_nosettings", {"packages": ["npm:pi-multi-account"]})
p13("M13c_inert", {"packages": ["npm:pi-multi-account", {"source": "npm:@pi-plugins/no-spinner", "extensions": []}, {"source": "npm:pi-static-working-indicator", "extensions": []}]})
p13("R12_filter_matches_nothing", {"packages": ["npm:pi-multi-account", {"source": "npm:@pi-plugins/no-spinner", "extensions": ["does-not-exist.ts"]}, {"source": "npm:pi-static-working-indicator", "extensions": ["does-not-exist.ts"]}]})
p13("P13_filter_ok", {"packages": ["npm:pi-multi-account", "npm:@pi-plugins/no-spinner"]})
# ---- round 4: P12 structural needles (trusted+allow, default-trusted branch) + reviewer mutants N4/N5
def p12proj(n, fname, servers=None):
    d = W / ("p12_" + n); (d / pathlib.Path(fname).parent).mkdir(parents=True, exist_ok=True)
    (d / fname).write_text(json.dumps({"mcpServers": servers or {"jev": srv, "codegraph": srv}})); return d
ALLOW = {"settings": {"projectServers": "allow"}}
pt = p12proj("trusted", ".pi/mcp.json")
run("P12_trusted_allow", "P12", "PASS", ad=agent("p12ta", mcp={"mcpServers": {}}, trust={os.path.realpath(pt): True}, adapter=ALLOW), env={"PI_MATRIX_CWD": str(pt)}, want_rc=0)
run("P12_trusted_default_needs_approval", "P12", "FAIL", ad=agent("p12td", mcp={"mcpServers": {}}, trust={os.path.realpath(pt): True}), env={"PI_MATRIX_CWD": str(pt)})
pd = p12proj("dot", ".mcp.json")
run("N5_default_trusted_allow", "P12", "PASS", ad=agent("n5", mcp={"mcpServers": {}}, adapter=ALLOW), env={"PI_MATRIX_CWD": str(pd)}, want_rc=0)
run("N5c_default_trusted_default_policy", "P12", "FAIL", ad=agent("n5c", mcp={"mcpServers": {}}), env={"PI_MATRIX_CWD": str(pd)})
run("P12_adapter_pin", "P12", "FAIL", env={"PI_EXPECT_ADAPTER_VERSION": "0.0.0"}, want_rc=1)
def htree(name, hfile, old, new):
    t = W / ("th_" + name); shutil.copytree(HERE, t / "tests/agents/pi", ignore=shutil.ignore_patterns("__pycache__"))
    p = t / "tests/agents/pi/helpers" / hfile; src = p.read_text(); assert old in src, (hfile, old); p.write_text(src.replace(old, new))
    return t / "tests/agents/pi/pi_live_matrix.py"
run("N4_allowUnapproved", "P12", "FAIL", drv=htree("n4", "mcp_resolve.mjs", "applyProjectServerTrust(loaded, ctx)", "applyProjectServerTrust(loaded, ctx, { allowUnapproved: true })"),
    ad=agent("n4", mcp={"mcpServers": {}}, trust={os.path.realpath(pt): True}), env={"PI_MATRIX_CWD": str(pt)}, blind_ok=True)
run("N4b_hardcoded_trust", "P12", "FAIL", drv=htree("n4b", "pi_trust.mjs", "return { trusted, defaultProjectTrust: dflt ?? null };", "return { trusted: false, defaultProjectTrust: dflt ?? null };"),
    ad=agent("n4b", mcp={"mcpServers": {}}, trust={os.path.realpath(pt): True}, adapter=ALLOW), env={"PI_MATRIX_CWD": str(pt)}, blind_ok=True)
run("N3b_skill_trust_hardcoded", "P04", "FAIL", drv=htree("n3b", "pi_trust.mjs", "return { trusted, defaultProjectTrust: dflt ?? null };", "return { trusted: false, defaultProjectTrust: dflt ?? null };"),
    ad=agent("n3b", settings={}), env={"PI_MATRIX_CWD": str(cleanproj)}, blind_ok=True)
# ---- round 4 P13 mutants, wants from the oracle
for mid, filt in (("N6_autoload_false", {"autoload": False}), ("N7_star_notstar", {"extensions": ["*", "!*"]}), ("N7b_package_json", {"extensions": ["package.json"]})):
    p13(mid, {"packages": ["npm:pi-multi-account", dict(filt, source="npm:@pi-plugins/no-spinner"), dict(filt, source="npm:pi-static-working-indicator")]})
p13("P13_index_mjs_enabled", {"packages": ["npm:pi-multi-account", {"source": "npm:@pi-plugins/no-spinner", "extensions": ["index.mjs"]}]})
p13p = W / "p13_proj"; (p13p / ".pi").mkdir(parents=True)
(p13p / ".pi/settings.json").write_text(json.dumps({"packages": [{"source": "npm:@pi-plugins/no-spinner", "extensions": ["*", "!*"]}, {"source": "npm:pi-static-working-indicator", "extensions": ["*", "!*"]}]}))
p13("N13_project_scope_override", good_settings, cwd=p13p, trust={os.path.realpath(p13p): True}, trusted=True)
p13("N13c_project_untrusted_ignored", good_settings, cwd=p13p, trust={}, trusted=False)
# ---- round 4: exit semantics. N9 config written during the run, N10 --iterations 0
a9x = agent("n9", settings=good_settings)
touch = wrapper("touch", 'case "${PI_CODING_AGENT_DIR:?}" in %s/*) [ "${1:-}" = "list" ] && printf " " >> "${PI_CODING_AGENT_DIR:?}/settings.json";; *) echo refuse >&2; exit 97;; esac' % W)
run("N9_config_written", "P02", "PASS", pi=touch, ad=a9x, want_rc=2)
def rc_case(name, argv, want_rc, extra_env=None):
    global fails
    if not ONLY.search(name):
        return
    e = dict(os.environ, **HENV); e.update(PI_MATRIX_PI_BIN=REAL_PI, PI_AGENT_DIR=BASE_AD); e.update(extra_env or {})
    q = subprocess.run([sys.executable, "-I", str(DRV), *argv], capture_output=True, text=True, env=e, cwd=str(W), timeout=300)
    ok = q.returncode == want_rc; fails += 0 if ok else 1
    print("%s %-9s exit want=rc%d got=rc%d" % ("PASS" if ok else "FAIL", name, want_rc, q.returncode), flush=True)
rc_case("N10_iter0", ["--only", "P01", "--out", str(W / "o_N10"), "--iterations", "0", "--spacing", "0"], 64)
# ---- round 4: P05D N11 fake test with comment-only assertions and the pinned case names
names11 = ["a/self", "b/submodule", "c/missing", "d/not-self-no-git", "d2/not-self-lone-file", "e/legacy", "e2/preference", "f/veto", "g/not-self-subdir", "h/copies-in-step", "i/self-with-broken-git-probe"]
run("N11_fake_test", "P05D", "FAIL", drv=tree_variant("n11", "// function detectConstitution\n" + "// assert.ok(\n" * 20 + "for (const n of %s) console.log('PASS ' + n);\n" % json.dumps(names11)))
# ---- exit-code contract: empty selection
run("emptysel", "P99", "NOFILE", want_rc=3)
# ---- round 5: the round-4 reviewer's mutants (13) + controls (3), wants computed from pi's own code (oracle.mjs);
#      plus extra needles (unmapped provider, same URL other provider, builtin-only MCP) and sandbox needles
def prov(base, ids, api="anthropic-messages", per=None):
    per = per or {}
    return {"baseUrl": base, "api": api, "apiKey": "x", "models": [dict({"id": i}, **per.get(i, {})) for i in ids]}
def pol(pv, m):
    return {"model": "%s/%s" % (pv, m), "reason": "only validated model; sonnet 429", "evidence": "docs/qa/live_model_matrix/20261201T000000Z/matrix.json"}
HAI = "claude-haiku-4-5"
def p07rv(name, provs, dprov, dmodel, policy, pmap=PMAP, cwd=None, trust=None, trusted=False):
    ad = agent("rv_" + name, settings=dict(good_settings, defaultProvider=dprov, defaultModel=dmodel), models={"providers": provs}, trust=trust)
    c = cwd or EMPTYP
    w, prem = want_p07(c, ad, pmap, trusted, tuple(policy["model"].split("/", 1)))
    return run(name, "P07", w, drv=p07tree("rv_" + name, [M_HAI], policy, pmap=pmap), ad=ad, env={"PI_MATRIX_CWD": str(c)}, premise=prem, want_rc=RC.get(w))
p07rv("ME_ctl", {"fxp": prov(FXPA, [HAI])}, "fxp", HAI, pol("fxp", HAI))
p07rv("ME", {"fxp": prov(FXPA, [HAI], per={HAI: {"baseUrl": "https://openrouter.ai/api/v1", "api": "openai-completions"}})}, "fxp", HAI, pol("fxp", HAI))
p07rv("MF", {"fxp2": prov(FXPA + "-account-2", [HAI])}, "fxp2", HAI, pol("fxp2", HAI))
p07rv("MF2", {"fxp3": prov("http://127.0.0.1:41977/openai-account-1/v1", [HAI], api="openai-completions")}, "fxp3", HAI, pol("fxp3", HAI))
p07rv("V_OR", {"fcm-openrouter": prov("https://openrouter.ai/api/v1", ["anthropic/" + HAI], api="openai-completions")}, "fcm-openrouter", "anthropic/" + HAI, pol("fcm-openrouter", "anthropic/" + HAI))
p07rv("V_NSP", {"fxp": prov(FXPA, [HAI])}, "no-such-provider", HAI, pol("no-such-provider", HAI))
gproj = W / "gproj"; (gproj / ".pi").mkdir(parents=True); (gproj / ".pi/settings.json").write_text(json.dumps({"defaultProvider": "fxo", "defaultModel": HAI}))
p07rv("MG", {"fxp": prov(FXPA, [HAI]), "fxo": prov("https://openrouter.ai/api/v1", [HAI], api="openai-completions")}, "fxp", HAI, pol("fxp", HAI),
      cwd=gproj, trust={os.path.realpath(gproj): True}, trusted=True)
p07rv("P07_unmapped_provider", {"fxp5": prov(FXPA, [HAI])}, "fxp5", HAI, pol("fxp5", HAI))
p07rv("MF3_same_url_other_provider", {"fxp4": prov(FXPA, [HAI])}, "fxp4", HAI, pol("fxp4", HAI), pmap=dict(PMAP, fxp4="kimi"))
# P13 reviewer cases
NSV, STV = pkgver("@pi-plugins/no-spinner"), pkgver("pi-static-working-indicator")
MAX = ["*", "!*"]
p13("MA_ctl", good_settings, want_rc=0)
p13("MA", {"packages": ["npm:pi-multi-account", {"source": "npm:@pi-plugins/no-spinner", "extensions": MAX}, "npm:@pi-plugins/no-spinner",
                        {"source": "npm:pi-static-working-indicator", "extensions": MAX}, "npm:pi-static-working-indicator"]})
def tproj(name, pkgs):
    d = W / ("tp_" + name); (d / ".pi").mkdir(parents=True); (d / ".pi/settings.json").write_text(json.dumps({"packages": pkgs})); return d
mb = tproj("MB", [{"source": "npm:@pi-plugins/no-spinner@" + NSV, "extensions": MAX}, {"source": "npm:pi-static-working-indicator@" + STV, "extensions": MAX}])
p13("MB", good_settings, cwd=mb, trust={os.path.realpath(mb): True}, trusted=True)
mc = tproj("MC", [{"source": "npm:@pi-plugins/no-spinner", "autoload": False}, {"source": "npm:pi-static-working-indicator", "autoload": False}])
p13("MC", good_settings, cwd=mc, trust={os.path.realpath(mc): True}, trusted=True)
NO_AD = ["pi-multi-account", "@pi-plugins/no-spinner", "pi-static-working-indicator"]
for mid, filt in (("MJ", {"extensions": ["dist/index.mjs"]}), ("MJ2", {"skills": []}), ("MJ3", {"extensions": ["index.mjs"]})):
    p13(mid, {"packages": ["npm:pi-multi-account", dict(filt, source="npm:@pi-plugins/no-spinner")]}, npm=NO_AD)
# P12 reviewer cases: which MCP implementation pi loads
MCPU = {"mcpServers": {"jev": srv, "codegraph": srv}}
def p12rv(name, settings, npm=NPM_ALL):
    ad = agent("rv_" + name, settings=settings, mcp=MCPU, npm=npm)
    w, prem = want_p12(EMPTYP, ad)
    return run(name, "P12", w, ad=ad, env={"PI_MATRIX_CWD": str(EMPTYP)}, premise=prem, want_rc=RC.get(w))
p12rv("MD_ctl", DEFAULT_SETTINGS)
p12rv("MD", {"extensions": ["-builtin:mcp"], "packages": GOOD})
p12rv("MD2", {"extensions": ["-builtin:mcp"], "packages": GOOD + [{"source": "npm:pi-mcp-adapter", "extensions": MAX}]})
fake = W / "fake_adapter"; fake.mkdir()
for ent in (NM / "pi-mcp-adapter").iterdir():
    if ent.name == "package.json":
        pj = json.loads(ent.read_text()); pj["version"] = "6.0.0"; (fake / "package.json").write_text(json.dumps(pj))
    else:
        (fake / ent.name).symlink_to(ent)
ad_mi = agent("rv_MI", settings=DEFAULT_SETTINGS, mcp=MCPU, npm=NO_AD)
(pathlib.Path(ad_mi) / "npm/node_modules/pi-mcp-adapter").symlink_to(fake)
w_mi, prem_mi = want_p12(EMPTYP, ad_mi)
run("MI", "P12", w_mi, ad=ad_mi, env={"PI_MATRIX_CWD": str(EMPTYP)}, premise=prem_mi, want_rc=RC.get(w_mi))
p12rv("MD3_builtin_only", {"packages": GOOD})
# sandbox needles: the harness's own write boundary (R4-6)
if ONLY.search("S1_overlay_absorbs_home_write"):
    probe = REAL_HOME / ".cache" / ("pimut_probe_" + W.name)
    assert probe.parent.is_dir() and not probe.exists()
    sw = wrapper("homewrite", '[ "${1:-}" = "list" ] && printf x >> "%s"' % probe)
    s1 = run("S1_overlay_absorbs_home_write", "P02", "PASS", pi=sw, want_rc=0)
    leaked = probe.exists()
    if leaked:
        probe.unlink()   # a single file this suite named; never a recursive delete
    seen = bool(s1) and (".cache/" + probe.name) in [x["path"] for x in s1.get("sandbox", {}).get("sandbox_writes", [])]
    ok = (not leaked) and seen; fails += 0 if ok else 1
    print("%s %-9s write to the real home landed only in the overlay upper dir: leaked=%s listed_in_sandbox_writes=%s" % ("PASS" if ok else "FAIL", "S1b", leaked, seen), flush=True)
nobin = W / "nobin"; nobin.mkdir()
rc_case("S2_no_bwrap", ["--only", "P01", "--out", str(W / "o_S2"), "--iterations", "1", "--spacing", "0"], 2, {"PATH": str(nobin)})
s3 = REAL_HOME / ".pi" / ("pimut_never_" + W.name)
if ONLY.search("S3_out_in_dotpi"):   # run inside an overlay of its own: a refusal bug could not create anything in the real ~/.pi
    q = sandboxed([sys.executable, "-I", str(DRV), "--only", "P01", "--out", str(s3), "--iterations", "1", "--spacing", "0"], W,
                  {"PI_MATRIX_PI_BIN": REAL_PI, "PI_AGENT_DIR": BASE_AD})
    ok = q.returncode == 64; fails += 0 if ok else 1
    print("%s %-9s exit want=rc64 got=rc%d" % ("PASS" if ok else "FAIL", "S3_out_in_dotpi", q.returncode), flush=True)
if s3.exists():
    fails += 1; print("FAIL S3b      --out inside ~/.pi was created", flush=True)
def rm_w():
    # guarded recursive delete of our own mkdtemp dir (§11.4.287); overlay work dirs are mode 000, so chmod first
    w = os.path.realpath(W)
    assert w and os.path.basename(w).startswith("pimut_") and REAL_HOME not in pathlib.Path(w).parents and w != "/"
    for dp, dns, _ in os.walk(w):
        for n in dns:
            try:
                os.chmod(os.path.join(dp, n), 0o700)
            except OSError:
                pass
    shutil.rmtree(w)
rm_w()
print("TOTAL fails=%d" % fails)
sys.exit(1 if fails else 0)
