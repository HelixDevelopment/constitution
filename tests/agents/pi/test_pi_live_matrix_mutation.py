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
    p = subprocess.run([sys.executable, "-I", str(drv), "--only", tid, "--out", str(out), "--iterations", str(iters), "--spacing", "0"],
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
# ---- P04: fixture-positive baseline, live host, round-1/2 reviewer mutants (R8, R9, R9b, D1)
cleanproj = W / "cleanproj"; cleanproj.mkdir()
def skill(dirpath, name, desc="d"):
    q = pathlib.Path(dirpath) / name; q.mkdir(parents=True); (q / "SKILL.md").write_text("---\nname: %s\ndescription: %s\n---\nbody\n" % (name, desc)); return q
run("base_P04", "P04", "PASS", ad=agent("p04clean", settings=good_settings), env={"PI_MATRIX_CWD": str(cleanproj)})
run("P04_live_host", "P04", "FAIL", want_rc=1)  # real host: 7 frontmatter warnings at the (untrusted) worktree cwd, 0 collisions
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
run("D1_flap", "P04", "identical=False", iters=3, env={"PI_MATRIX_SKILLDIAG_HELPER": str(alt)})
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
# ---- P07: tree variants with a fixture model matrix + optional in-tree policy (the policy path is NOT env-redirectable)
def mrec(model, verdict):
    return {"provider": "claude", "model": model, "verdict": verdict, "codes": []}
def p07tree(name, records, policy=None, tamper=False):
    t = W / ("t07_" + name); (t / "tests/agents").mkdir(parents=True); shutil.copytree(HERE, t / "tests/agents/pi", ignore=shutil.ignore_patterns("__pycache__"))
    d = t / "docs/qa/live_model_matrix/20261201T000000Z"; d.mkdir(parents=True)
    raw = json.dumps({"records": records}).encode(); (d / "matrix.json").write_bytes(raw)
    import hashlib; (d / "matrix.json.sha256").write_text(hashlib.sha256(raw).hexdigest() + "  matrix.json\n")
    if tamper:
        (d / "matrix.json").write_bytes(raw.replace(b"PASS", b"PASS "))
    if policy is not None:
        (t / "tests/agents/pi/default_model_policy.json").write_text(json.dumps(policy))
    return t / "tests/agents/pi/pi_live_matrix.py"
mk = lambda n, prov, mod: agent(n, settings=dict(good_settings, defaultProvider=prov, defaultModel=mod))
M_SON = [mrec("claude-sonnet-x", "PASS"), mrec("claude-haiku-4-5", "PASS"), mrec("claude-opus-5", "FAIL"), mrec("claude-sonnet-4-5", "FAIL")]
M_HAI = [mrec("claude-haiku-4-5", "PASS"), mrec("claude-sonnet-4-6", "FAIL"), mrec("claude-opus-5", "FAIL"), mrec("claude-sonnet-4-5", "FAIL")]
POL = {"model": "anthropic/claude-haiku-4-5", "reason": "only validated model; sonnet 429/404", "evidence": "docs/qa/live_model_matrix/20261201T000000Z/matrix.json"}
run("base_P07", "P07", "PASS", drv=p07tree("base", M_SON), ad=mk("p7s", "anthropic", "claude-sonnet-x"), want_rc=0)
run("P07_haiku_policy", "P07", "PASS", drv=p07tree("hp", M_HAI, POL), ad=mk("p7h", "anthropic", "claude-haiku-4-5"))
run("R1_phantom404", "P07", "FAIL", drv=p07tree("r1", M_HAI, POL), ad=mk("p7r1", "anthropic", "claude-sonnet-4-5"))
run("R2_sonnet429", "P07", "FAIL", drv=p07tree("r2", M_HAI, POL), ad=mk("p7r2", "anthropic", "claude-sonnet-4-6"))
run("R3_freesonnet", "P07", "FAIL", drv=p07tree("r3", M_SON, POL), ad=mk("p7r3", "fcm-openrouter", "anthropic/claude-sonnet-4:free"))
run("R4_selfpolicy", "P07", "FAIL", drv=p07tree("r4", M_HAI, {"model": "fcm-groq/llama-3.1-8b-instant", "reason": "x"}), ad=mk("p7r4", "fcm-groq", "llama-3.1-8b-instant"))
run("R5_opus429", "P07", "FAIL", drv=p07tree("r5", M_HAI, POL), ad=mk("p7r5", "anthropic", "claude-opus-5"))
run("M7a_fable", "P07", "FAIL", drv=p07tree("a", M_SON), ad=mk("p7a", "anthropic", "claude-fable-5"))
run("M7b_none", "P07", "FAIL", drv=p07tree("b", M_SON), ad=agent("p7b", settings=dict(good_settings)))
run("M7c_host", "P07", "FAIL", ad=mk("p7c", "fcm-openrouter", "nvidia/nemotron-3.5-super-vl:free"), want_rc=1)
run("M7d_weak", "P07", "FAIL", drv=p07tree("d", M_HAI, POL), ad=mk("p7d", "fcm-groq", "llama-3.1-8b-instant"))
run("M7e_noevidence", "P07", "FAIL", drv=p07tree("e", M_HAI, {"model": "anthropic/claude-haiku-4-5", "reason": "r"}), ad=mk("p7e", "anthropic", "claude-haiku-4-5"))
run("M7f_nopolicy", "P07", "FAIL", drv=p07tree("f", M_HAI), ad=mk("p7f", "anthropic", "claude-haiku-4-5"))
envp = W / "envpolicy.json"; envp.write_text(json.dumps(POL))
run("M7g_envredirect", "P07", "FAIL", drv=p07tree("g", M_HAI), ad=mk("p7g", "anthropic", "claude-haiku-4-5"), env={"PI_MATRIX_POLICY_FILE": str(envp)})
run("M7h_sonnet_exists_haiku_default", "P07", "FAIL", drv=p07tree("h", M_SON, POL), ad=mk("p7hh", "anthropic", "claude-haiku-4-5"))
run("M7i_tampered_matrix", "P07", "BLIND", drv=p07tree("i", M_SON, tamper=True), ad=mk("p7i", "anthropic", "claude-sonnet-x"))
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
run("P12_live_host", "P12", "FAIL", want_rc=1)  # jev absent; codegraph blocked:untrusted at the untrusted worktree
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
# ---- P13
reallist = wrapper("reallist", '[ "${1:-}" = "list" ] && PI_CODING_AGENT_DIR="$HOME/.pi/agent" exec "%s" "$@"' % REAL_PI)
run("M13a_nolist", "P13", "FAIL", pi=wrapper("p13a", '[ "${1:-}" = "list" ] && { PI_CODING_AGENT_DIR="$HOME/.pi/agent" "%s" list | grep -v -e no-spinner -e static-working-indicator; exit 0; }' % REAL_PI), ad=agent("p13a", settings=good_settings))
run("M13b_nosettings", "P13", "FAIL", pi=reallist, ad=agent("p13b", settings={"packages": ["npm:pi-multi-account"]}))
run("M13c_inert", "P13", "FAIL", pi=reallist, ad=agent("p13c", settings={"packages": ["npm:pi-multi-account", {"source": "npm:@pi-plugins/no-spinner", "extensions": []}, {"source": "npm:pi-static-working-indicator", "extensions": []}]}))
run("R12_filter_matches_nothing", "P13", "FAIL", pi=reallist, ad=agent("R12", settings={"packages": ["npm:pi-multi-account", {"source": "npm:@pi-plugins/no-spinner", "extensions": ["does-not-exist.ts"]}, {"source": "npm:pi-static-working-indicator", "extensions": ["does-not-exist.ts"]}]}))
run("P13_filter_ok", "P13", "PASS", pi=reallist, ad=agent("p13ok", settings={"packages": ["npm:pi-multi-account", "npm:@pi-plugins/no-spinner"]}))
# ---- exit-code contract: empty selection
run("emptysel", "P99", "NOFILE", want_rc=3)
shutil.rmtree(W)  # W is mktemp'd pimut_* dir asserted above
print("TOTAL fails=%d" % fails)
sys.exit(1 if fails else 0)
