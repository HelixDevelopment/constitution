#!/usr/bin/env python3
"""Paired mutation checks for pi_live_matrix.py.  GATE-LOGIC DOUBLES ONLY (§11.4.289(C)(2)):
fixture agent dirs / pi wrapper scripts exist solely to prove the harness verdict logic tracks the
real condition; nothing here is evidence of pi behaviour. Every mutated test has an UNMUTATED
baseline (fixture-positive where the live host legitimately FAILs). The real ~/.pi is never written.
Exit 0 only if every baseline and every mutant gives the wanted verdict and exit-code contract holds."""
import json, os, pathlib, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
DRV = HERE / "pi_live_matrix.py"
REAL_PI = shutil.which("pi")
if not REAL_PI:
    print("SKIP(hardware_not_present): no pi CLI"); sys.exit(3)
W = pathlib.Path(tempfile.mkdtemp(prefix="pimut_", dir=os.environ.get("TMPDIR") or "/mnt/DATA7TB/claude-tmp"))
assert str(W) and W.name.startswith("pimut_")
res, fails = [], 0
srv = {"command": "/bin/false", "args": []}


def wrapper(name, body):
    p = W / ("pi_" + name)
    p.write_text('#!/usr/bin/env bash\n%s\nexec %s "$@"\n' % (body, REAL_PI)); p.chmod(0o755)
    return str(p)


def agent(name, settings=None, mcp=None, links=None, auth=None):
    d = W / ("agent_" + name); d.mkdir()
    for fn, v in (("settings.json", settings), ("mcp.json", mcp), ("auth.json", auth)):
        if v is not None:
            (d / fn).write_text(json.dumps(v))
    if links:
        (d / "extensions").mkdir()
        for k, t in links.items():
            (d / "extensions" / k).symlink_to(t)
    return str(d)


def run(name, tid, want, pi=None, ad=None, drv=DRV, env=None, iters=1, want_rc=None, cwd=None):
    global fails
    e = dict(os.environ); e["PI_MATRIX_PI_BIN"] = pi or REAL_PI
    if ad: e["PI_AGENT_DIR"] = ad
    e.update(env or {})
    out = W / ("o_" + name)
    p = subprocess.run([sys.executable, "-I", str(drv), "--only", tid, "--out", str(out), "--iterations", str(iters)],
                       capture_output=True, text=True, env=e, timeout=900, cwd=cwd or str(W))
    try:
        s = json.loads((out / "summary.json").read_text())
        t = next(x for x in s["tests"] if x["id"] == tid); got = t["verdict"]
        det = s["determinism"][tid]["identical"]
    except Exception:
        got, det = "NOFILE", None
    if want == "identical=False":
        ok = det is False; shown = "identical=%s" % det
    else:
        ok = got == want; shown = got
    if want_rc is not None and p.returncode != want_rc:
        ok = False; shown += " rc=%d(want %d)" % (p.returncode, want_rc)
    fails += 0 if ok else 1
    print("%s %-9s %-4s want=%-24s got=%s" % ("PASS" if ok else "FAIL", name, tid, want, shown), flush=True)


good_settings = {"packages": ["npm:pi-multi-account", "npm:@pi-plugins/no-spinner", "npm:pi-static-working-indicator"]}
RC = {"PASS": 0, "FAIL": 1, "BLIND": 2}
# ---- baselines (unmutated: live host where it legitimately PASSes, fixture-positive otherwise)
for tid in ("P01", "P02", "P03", "P05D", "P11", "P13"):
    run("base_" + tid, tid, "PASS", want_rc=0)
# ---- P01
run("badver", "P01", "FAIL", pi=wrapper("badver", '[ "${1:-}" = "--version" ] && { echo 9.9.9; exit 0; }'), want_rc=1)
run("silentver", "P01", "BLIND", pi=wrapper("silentver", '[ "${1:-}" = "--version" ] && exit 0'), want_rc=2)
# ---- P02
run("nolist", "P02", "FAIL", pi=wrapper("nolist", '[ "${1:-}" = "list" ] && { printf "User packages:\\n  npm:pi-lmstudio\\n    /x\\n"; exit 0; }'))
run("blindlist", "P02", "BLIND", pi=wrapper("blindlist", '[ "${1:-}" = "list" ] && exit 0'))
run("flap", "P02", "identical=False", iters=3, pi=wrapper("flap",
    'C="%s/c"; [ "${1:-}" = "list" ] && { n=$(( $(cat "$C" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$C"; if [ $((n %% 2)) -eq 1 ]; then "%s" list | awk \'/^  npm:pi-lmstudio$/ {getline; next} {print}\'; else "%s" list; fi; exit 0; }' % (W, REAL_PI, REAL_PI)))
# ---- P03
badauth = lambda st, rc: wrapper("auth" + st, '[ "${1:-}" = "auth" ] && { echo "{\\"status\\":\\"%s\\",\\"provider\\":\\"x\\"}"; exit %d; }' % (st, rc))
run("garbage", "P03", "FAIL", pi=wrapper("garbage", '[ "${1:-}" = "auth" ] && { echo garbage; exit 0; }'))
run("allinvalid", "P03", "FAIL", pi=badauth("invalid", 2))
run("allnotready", "P03", "FAIL", pi=badauth("not_ready", 1))
run("rcmismatch", "P03", "FAIL", pi=badauth("ready", 2))
# ---- P04: fixture-positive baseline + real-path needle mutants
cleanproj = W / "cleanproj"; cleanproj.mkdir()
run("base_P04", "P04", "PASS", ad=agent("p04clean", settings=good_settings), env={"PI_MATRIX_CWD": str(cleanproj)})
run("P04_live_host", "P04", "FAIL", want_rc=1)  # real host today: 4 name collisions (+frontmatter warnings)
blind = W / "blind_helper.mjs"; blind.write_text('console.log(JSON.stringify({skills:0,diagnostics:[]}))\n')
run("P04_blind", "P04", "BLIND", env={"PI_MATRIX_SKILLDIAG_HELPER": str(blind)}, want_rc=2)
# ---- P05 (doctor audit needs a model session) and P05D (detection predicate, unit-class)
run("P05_skip", "P05", "SKIP(operator_attended)", want_rc=0)


def tree_variant(name, content=None, drop_git=False):
    t = W / ("tree_" + name)
    shutil.copytree(REPO, t, symlinks=True, ignore=shutil.ignore_patterns(".git", "docs", "submodules", "node_modules", "*.pdf"))
    if content is not None:
        (t / "plugins/pi-constitution/detect.test.mjs").write_text(content)
    return t / "tests/agents/pi/pi_live_matrix.py"
run("M5a_nogit", "P05D", "FAIL", drv=tree_variant("nogit"))
run("M5b_gutted", "P05D", "FAIL", drv=tree_variant("gutted", 'console.log("11/11 passed")\n'))
run("M5c_crash", "P05D", "FAIL", drv=tree_variant("crash", 'throw new Error("boom")\n'))
run("M5d_zero", "P05D", "FAIL", drv=tree_variant("zero", 'console.log("0/0 passed")\n'))
# ---- P06/P08/P09/P10 SKIP closed-set code
for t in ("P06", "P08", "P09", "P10"):
    run("skip_" + t, t, "SKIP(operator_attended)", want_rc=0)
# ---- P07
pol = W / "policy_ok.json"
pol.write_text(json.dumps({"model": "groq/llama-3.3-70b-versatile", "reason": "strongest validated model; sonnet unavailable (quota)", "evidence": "scripts/testing/live_model_matrix.py"}))
polbad = W / "policy_noreason.json"; polbad.write_text(json.dumps({"model": "groq/llama-3.3-70b-versatile", "reason": ""}))
mk = lambda n, prov, mod: agent(n, settings=dict(good_settings, defaultProvider=prov, defaultModel=mod))
run("base_P07", "P07", "PASS", ad=mk("p7s", "anthropic", "claude-sonnet-4-5"), want_rc=0)
run("P07_policy", "P07", "PASS", ad=mk("p7p", "groq", "llama-3.3-70b-versatile"), env={"PI_MATRIX_POLICY_FILE": str(pol)})
run("M7a_fable", "P07", "FAIL", ad=mk("p7a", "anthropic", "claude-fable-5"))
run("M7b_none", "P07", "FAIL", ad=agent("p7b", settings=dict(good_settings)))
run("M7c_host", "P07", "FAIL", ad=mk("p7c", "fcm-openrouter", "nvidia/nemotron-3.5-super-vl:free"), want_rc=1)
run("M7d_weak", "P07", "FAIL", ad=mk("p7d", "fcm-groq", "llama-3.1-8b-instant"))
run("M7e_noreason", "P07", "FAIL", ad=mk("p7e", "groq", "llama-3.3-70b-versatile"), env={"PI_MATRIX_POLICY_FILE": str(polbad)})
run("M7f_freepolicy", "P07", "FAIL", ad=mk("p7f", "fcm-openrouter", "nvidia/nemotron-3.5-super-vl:free"), env={"PI_MATRIX_POLICY_FILE": str(pol)})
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
# ---- P12 (cwd = repo; fixture project dirs carry .pi/mcp.json; agent dir fixture carries global)
def proj(n, servers):
    d = W / ("proj_" + n); (d / ".pi").mkdir(parents=True); (d / ".pi/mcp.json").write_text(json.dumps({"mcpServers": servers})); return str(d)
run("P12_live_host", "P12", "FAIL", want_rc=1)  # jev only at ~ -> missing for project cwd (real adapter resolution)
run("base_P12", "P12", "PASS", ad=agent("p12a", mcp={"mcpServers": {"jev": srv, "codegraph": srv}}), env={"PI_MATRIX_CWD": proj("none", {})}, want_rc=0)
run("M12b_disabled", "P12", "FAIL", ad=agent("p12b", mcp={"mcpServers": {"jev": dict(srv, enabled=False), "codegraph": dict(srv, enabled=False)}}), env={"PI_MATRIX_CWD": proj("none2", {})})
# NOTE: the reviewer's `disabled:true` mutant is NOT disabled under pi-mcp-adapter's own semantics (pi-format key is `enabled:false`; the adapter resolver is the oracle)
run("M12b2_disabledtrue_adapter_ignores", "P12", "PASS", ad=agent("p12b2", mcp={"mcpServers": {"jev": dict(srv, disabled=True), "codegraph": dict(srv, disabled=True)}}), env={"PI_MATRIX_CWD": proj("none2b", {})})
run("M12c_substr", "P12", "FAIL", ad=agent("p12c", mcp={"mcpServers": {"jevons-econ": srv, "codegraph": srv}}), env={"PI_MATRIX_CWD": proj("none3", {})})
run("M12d_zero", "P12", "FAIL", ad=agent("p12d", mcp={"mcpServers": {}}), env={"PI_MATRIX_CWD": proj("none4", {})})
run("M12e_projscope", "P12", "PASS", ad=agent("p12e", mcp={"mcpServers": {"ory-lumen": srv}}), env={"PI_MATRIX_CWD": proj("both", {"jev": srv, "codegraph": srv})})
# ---- P13
run("M13a_nolist", "P13", "FAIL", pi=wrapper("p13a", '[ "${1:-}" = "list" ] && { "%s" list | grep -v -e no-spinner -e static-working-indicator; exit 0; }' % REAL_PI), ad=agent("p13a", settings=good_settings))
run("M13b_nosettings", "P13", "FAIL", ad=agent("p13b", settings={"packages": ["npm:pi-multi-account"]}))
run("M13c_inert", "P13", "FAIL", ad=agent("p13c", settings={"packages": ["npm:pi-multi-account", {"source": "npm:@pi-plugins/no-spinner", "extensions": []}, {"source": "npm:pi-static-working-indicator", "extensions": []}]}))
# ---- exit-code contract: empty selection
run("emptysel", "P99", "NOFILE", want_rc=3)
shutil.rmtree(W)  # W is mktemp'd pimut_* dir asserted above
print("TOTAL fails=%d" % fails)
sys.exit(1 if fails else 0)
