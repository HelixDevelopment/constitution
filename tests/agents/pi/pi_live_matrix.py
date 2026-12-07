#!/usr/bin/env python3
"""Pi LIVE deterministic test matrix (v74 plan Task 2.1, P01-P13).

Drives the REAL pi CLI on the REAL host. Free / zero-cost checks only: no model call is made.
Tests that need a model call record SKIP(operator_attended); they never stand in for it.
Verdicts (closed set): PASS | FAIL | BLOCKED_QUOTA | SKIP(<reason>) | BLIND.
Every null/absence is control-needled (§11.4.273): a needle proving the instrument can see.
Evidence: <out>/iter_<k>/<id>.json (+ sha256) and <out>/summary.json.
Never writes under ~/.pi (read-only; sha256 of its config files is compared before/after).
Environment: PI_MATRIX_PI_BIN (pi binary), PI_EXPECT_VERSION (default 1.8.0), PI_AGENT_DIR (also exported to pi as
PI_CODING_AGENT_DIR), PI_MATRIX_CWD (project cwd for skill/MCP resolution; default = this repo),
PI_MATRIX_SKILLDIAG_HELPER (override, mutation tests only), PI_EXPECT_ADAPTER_VERSION (pi-mcp-adapter pin, default 7.0.1).
Decision points (§11.4.276(C) enumeration; "called" = pi's / the adapter's own function is invoked, "re-implemented" = reason):
  trust (resolveProjectTrusted, default-trusted branch, defaultProjectTrust, print-mode context): called, helpers/pi_trust.mjs on a scratch copy of trust.json
  skills (settings.skills, ~/.agents, package skills, project .pi/skills): called, DefaultResourceLoader; extension-contributed skills: not modelled (noExtensions)
  package/extension filter (autoload, extensions[] globs, exclusions): called, DefaultPackageManager.collectPackageResources (helpers/pkg_filter.mjs)
  project-scope package override: re-implemented (read <cwd>/.pi/settings.json packages when pi says the project is trusted); pi merges scopes internally and exposes no read-only call
  MCP enable flag: re-implemented (adapter's piSupportsMcp is not exported): derived from pi's extension loader containing registerMcpServer
  MCP project-server gate / disabled: called, adapter applyProjectServerTrust + isServerDisabled
  adapter version: pinned tripwire (PI_EXPECT_ADAPTER_VERSION)
  provider/model existence: called, `pi --list-models --offline`
  route (provider -> baseUrl): re-implemented (models.json providers[p].baseUrl; built-in providers have no explicit route -> unvalidatable); pi's ModelRuntime is not callable read-only
  required packages / auth status / version: called, `pi list`, `pi auth check`, `pi --version`
Mode: every pi/adapter decision is evaluated in PRINT mode (hasUI=false); interactive TUI behaviour (prompts) is NOT modelled.
Exit codes (computed over ALL iterations): 0 no FAIL/BLIND and at least one non-SKIP executed | 1 any FAIL (a non-SKIP test whose iterations differ counts as FAIL) | 2 any BLIND, a changed ~/.pi config or a non-append-only failover log (wins over 1) | 4 BLOCKED_QUOTA | 3 unknown/empty selection or every verdict SKIP | 64 bad arguments (--iterations < 1).
Write boundary: this harness never writes under ~/.pi. Every pi invocation itself appends to
~/.pi/agent/provider-failover-debug.log; that is checked as append-only (prefix hash), not as config.
SKIP reasons use the §11.4.69 closed set; model-call tests use `operator_attended` (detail: needs_operator_approval).
"""
import argparse, hashlib, json, os, re, subprocess, sys, time, datetime, pathlib

REPO = pathlib.Path(__file__).resolve().parents[3]
PI = os.environ.get("PI_MATRIX_PI_BIN") or "pi"
AGENT = pathlib.Path(os.environ.get("PI_AGENT_DIR") or os.path.expanduser("~/.pi/agent"))
os.environ["PI_CODING_AGENT_DIR"] = str(AGENT)
CWD = os.environ.get("PI_MATRIX_CWD") or str(REPO)
HELPERS = pathlib.Path(__file__).resolve().parent / "helpers"
SKIP_CODES = {"operator_attended", "hardware_not_present", "topology_unsupported", "feature_disabled_by_config", "artifact_not_yet_built"}
EXPECT_VERSION = os.environ.get("PI_EXPECT_VERSION", "1.8.0")
VERDICTS = {"PASS", "FAIL", "BLOCKED_QUOTA", "BLIND"}


def sha(b):
    return hashlib.sha256(b).hexdigest()


def run(args, timeout=90, cwd=None, env=None):
    t = time.time()
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout, cwd=cwd, env=env)
        return {"cmd": " ".join(a if "KEY" not in a else "<redacted>" for a in args), "rc": p.returncode,
                "out": p.stdout, "err": p.stderr, "secs": round(time.time() - t, 2)}
    except FileNotFoundError:
        return {"cmd": " ".join(args), "rc": 127, "out": "", "err": "not found", "secs": 0}
    except subprocess.TimeoutExpired:
        return {"cmd": " ".join(args), "rc": 124, "out": "", "err": "timeout", "secs": timeout}


def res(verdict, reason="", obs=None, **kw):
    d = {"verdict": verdict, "reason": reason, "observed": obs if obs is not None else {}}
    d.update(kw)
    return d


def skip(reason, **kw):
    assert reason in SKIP_CODES, reason
    kw.setdefault("obs", {})["detail"] = "needs_operator_approval (model call)"
    return res("SKIP(%s)" % reason, reason, **kw)


NEEDS_APPROVAL = "operator_attended"


def pi_list_packages(out):
    # package source lines are the 2-space indented, non-path lines of `pi list`
    return [l.strip() for l in out.splitlines() if l.startswith("  ") and not l.startswith("    ")]


def count_skill_warnings(text):
    return len([l for l in text.splitlines() if re.search(r"skill", l, re.I) and re.search(r"warn|collision|conflict|invalid|duplicate", l, re.I)])


def required_rows():
    rows = []
    f = REPO / "scripts/agent_extensions/pi_required_packages.tsv"
    for l in f.read_text().splitlines():
        if not l.strip() or l.lstrip().startswith("#"):
            continue
        c = l.split("\t")
        if len(c) >= 3:
            rows.append({"pkg": c[0], "level": c[1], "group": c[2]})
    return rows


def t_p01():
    r = run([PI, "--version"])
    v = r["out"].strip() or r["err"].strip()
    if not v:
        return res("BLIND", "pi --version produced no output; instrument cannot see", {"rc": r["rc"]})
    m = re.search(r"\d+\.\d+\.\d+", v)
    if not m:
        return res("FAIL", "no semver in output", {"version_text": v[:80]})
    return res("PASS" if m.group(0) == EXPECT_VERSION else "FAIL",
               "version %s expected %s" % (m.group(0), EXPECT_VERSION), {"version": m.group(0), "expected": EXPECT_VERSION},
               command=r["cmd"])


def t_p02():
    r = run([PI, "list"])
    pk = pi_list_packages(r["out"])
    if not pk:
        return res("BLIND", "pi list yielded zero packages; needle (any package) not found, instrument blind", {"rc": r["rc"]})
    fabricated = "npm:__no_such_pkg_needle__"
    needle_neg = fabricated not in pk
    rows = [x for x in required_rows() if x["level"] == "required"]
    if not rows:
        return res("BLIND", "required rows not parsed from tsv")
    missing = [x["pkg"] for x in rows if x["pkg"] not in pk]
    obs = {"installed_count": len(pk), "required": [x["pkg"] for x in rows], "missing": missing, "negative_control_ok": needle_neg}
    if not needle_neg:
        return res("BLIND", "negative control matched", obs)
    return res("FAIL" if missing else "PASS", "missing required packages" if missing else "all required present", obs)


def t_p03():
    p = AGENT / "auth.json"
    try:
        names = sorted(json.loads(p.read_text()).keys())
    except Exception as e:
        return res("BLIND", "auth.json unreadable: %s" % type(e).__name__)
    if not names:
        return res("BLIND", "no provider names in auth.json")
    per, bad = {}, []
    exit_map = {"ready": 0, "not_ready": 1, "invalid": 2}
    for n in names:
        r = run([PI, "auth", "check", "--provider", n, "--no-refresh", "--json"], timeout=30)
        try:
            st = json.loads(r["out"])["status"]
        except Exception:
            st = None
        if st not in exit_map or r["rc"] != exit_map[st]:
            bad.append(n); st = "unparseable_or_exit_mismatch(rc=%s)" % r["rc"]
        per[n] = st
    ready = sorted(k for k, v in per.items() if v == "ready")
    invalid = sorted(k for k, v in per.items() if v == "invalid")
    notready = sorted(k for k, v in per.items() if v == "not_ready")
    obs = {"providers": per, "ready": ready, "not_ready": notready, "invalid": invalid,
           "note": "ready = credentials present (--no-refresh), NOT verified to work"}
    if bad or invalid or not ready:
        return res("FAIL", "auth problems: bad=%s invalid=%s ready_count=%d" % (bad, invalid, len(ready)), obs)
    return res("PASS", "%d ready, %d not_ready, 0 invalid; exit codes match statuses (names/statuses only)" % (len(ready), len(notready)), obs)


def pi_package_dir():
    if os.environ.get("PI_PACKAGE_DIR"):
        return os.environ["PI_PACKAGE_DIR"]
    r = run([PI, "--version"])
    m = re.search(r"\d+\.\d+\.\d+", r["out"] + r["err"])
    if not m:
        return None
    d = pathlib.Path(os.path.expanduser("~/.pi/agent/install/releases")) / m.group(0) / "node_modules/@earendil-works/pi-coding-agent"
    return str(d) if d.exists() else None


def skill_diag(cwd, agent_dir, extra=()):
    h = os.environ.get("PI_MATRIX_SKILLDIAG_HELPER") or str(HELPERS / "skill_diag.mjs")
    pk = pi_package_dir()
    if not pk:
        return None
    r = run(["node", h, pk, cwd, str(agent_dir), "1", *extra], timeout=120)
    try:
        return json.loads(r["out"].strip().splitlines()[-1])
    except Exception:
        return None


def _write_skill(base, name, fm):
    d = pathlib.Path(base) / name; d.mkdir(parents=True)
    (d / "SKILL.md").write_text(fm + "body\n")


def t_p04():
    # Real path: pi's DefaultResourceLoader startup path with pi's OWN trust decision (resolveProjectTrusted).
    # `pi --list-models` never emits skill diagnostics. One needle per pi trust branch, all on the SAME helper/path.
    import tempfile
    with tempfile.TemporaryDirectory(prefix="pi_p04_needle_") as nd:
        nd = pathlib.Path(nd)
        bad = nd / "bad"; _write_skill(bad, "bad_name", "---\nname: bad name!\ndescription: x\n---\n"); _write_skill(bad, "nodesc", "---\nname: nodesc\n---\n")
        empty = nd / "emptyskills"; empty.mkdir()
        ag = {k: nd / ("ag_" + k) for k in ("t", "u", "always", "never")}
        for d in ag.values():
            d.mkdir()
        proj = nd / "proj"; _write_skill(proj / ".pi/skills", "projbad", "---\nname: projbad\n---\n")
        (ag["t"] / "trust.json").write_text(json.dumps({str(proj.resolve()): True}))
        (ag["u"] / "trust.json").write_text(json.dumps({}))
        (ag["always"] / "settings.json").write_text(json.dumps({"defaultProjectTrust": "always"}))
        (ag["never"] / "settings.json").write_text(json.dumps({"defaultProjectTrust": "never"}))
        n = {"invalid_extra_skills": skill_diag(str(proj), ag["u"], (str(bad),)),   # extra bad skills on the loader path: >=2
             "untrusted_project_skills": skill_diag(str(proj), ag["u"], (str(empty),)),  # trust.json empty: project .pi/skills must NOT load
             "trusted_project_skills": skill_diag(str(proj), ag["t"], (str(empty),)),    # trust.json entry: MUST load
             "defaultProjectTrust_always": skill_diag(str(proj), ag["always"], (str(empty),)),  # pi branch: settings default trusts
             "defaultProjectTrust_never": skill_diag(str(proj), ag["never"], (str(empty),))}   # pi branch: settings default distrusts
    c = {k: (None if v is None else len(v["diagnostics"])) for k, v in n.items()}
    want_ok = (c["invalid_extra_skills"] is not None and c["invalid_extra_skills"] >= 2 and c["untrusted_project_skills"] == 0
               and c["trusted_project_skills"] is not None and c["trusted_project_skills"] >= 1
               and c["defaultProjectTrust_always"] is not None and c["defaultProjectTrust_always"] >= 1 and c["defaultProjectTrust_never"] == 0)
    if not want_ok:
        return res("BLIND", "needles failed on the loader path (want >=2, 0, >=1, >=1, 0)", {"needles": c})
    r = skill_diag(CWD, AGENT)
    if r is None:
        return res("BLIND", "pi DefaultResourceLoader produced no result for cwd", {"needles": c})
    d = r["diagnostics"]
    coll = sorted({x["collision"]["name"] for x in d if x.get("collision")})
    obs = {"cwd": CWD, "project_trusted": r["trusted"], "defaultProjectTrust": r.get("defaultProjectTrust"), "mode": r.get("mode"), "limits": r.get("limits"),
           "skills_loaded": r["skills"], "diagnostic_count": len(d), "collision_names": coll, "paths": sorted({x["path"] for x in d})[:20], "needles": c}
    if d:
        return res("FAIL", "%d skill diagnostics on pi's real startup path at this cwd (project trusted=%s, %d collisions)" % (len(d), r["trusted"], len(coll)), obs)
    return res("PASS", "0 skill diagnostics on pi's real startup path (project trusted=%s)" % r["trusted"], obs)


EXPECTED_CASE_NAMES = ["a/self", "b/submodule", "c/missing", "d/not-self-no-git", "d2/not-self-lone-file", "e/legacy", "e2/preference", "f/veto", "g/not-self-subdir", "h/copies-in-step", "i/self-with-broken-git-probe"]
EXPECTED_CASES = len(EXPECTED_CASE_NAMES)
PINNED_DETECT_TEST_SHA256 = "48b0f8cc7f33f642a2d95be8054245d851b6be650ed4273b3e0d3684ead953e0"  # update together with a reviewed change to detect.test.mjs


def t_p05():
    return skip(NEEDS_APPROVAL, obs={"why": "the pi-constitution doctor audit (tool pi-constitution-doctor) runs inside a model session; see P05D for the unit-class detection-predicate test"})


def t_p05d():
    f = REPO / "plugins/pi-constitution/detect.test.mjs"
    try:
        src = f.read_text()
    except Exception:
        return res("FAIL", "detect.test.mjs unreadable")
    r = run(["node", "--test", str(f)], timeout=120, cwd=str(REPO))
    if r["rc"] == 127:
        return res("BLIND", "node not found")
    txt = r["out"] + r["err"]
    names = re.findall(r"^PASS (\S+?):?(?: |$)", txt, re.M)
    names = [n.rstrip(":") for n in names]
    mf = re.search(r"(?:#|ℹ) fail (\d+)", txt)
    fl = int(mf.group(1)) if mf else None
    asserts = len(re.findall(r"assert\.\w+\(", src))
    obs = {"unit_class": True, "case_names": names, "expected_case_names": EXPECTED_CASE_NAMES, "node_fail": fl, "rc": r["rc"], "assert_calls_in_source": asserts}
    if r["rc"] != 0 or fl is None or fl > 0:
        return res("FAIL", "detect.test.mjs failed or crashed (rc=%s fail=%s)" % (r["rc"], fl), obs)
    if names != EXPECTED_CASE_NAMES:
        return res("FAIL", "case names differ from the pinned list (gutted or changed test)", obs)
    if sha(src.encode()) != PINNED_DETECT_TEST_SHA256:
        return res("FAIL", "detect.test.mjs differs from the pinned sha256 (an unreviewed or faked test)", dict(obs, sha256=sha(src.encode())))
    if asserts < 20 or "function detectConstitution" not in src:
        return res("FAIL", "test source lacks assertions (%d assert calls) or its control needle" % asserts, obs)
    return res("PASS", "UNIT-CLASS (not the doctor audit, not pi): detection walk-up predicate, %d pinned real-fs cases pass" % len(names), obs)


def t_p06():
    return skip(NEEDS_APPROVAL, obs={"why": "Jev gate row in decisions.jsonl needs a live tool call from a model session"})


RANK = ["opus", "sonnet", "haiku"]


def model_rank(m):
    m = m.lower()
    for i, k in enumerate(RANK):
        if k in m:
            return i
    return len(RANK)


def git(*a):
    return run(["git", "-C", str(REPO), *a], timeout=30)


def tracked_clean(rel):
    """True when `rel` is committed at HEAD and the working file equals the index blob (not an untracked / modified forgery)."""
    ls = git("ls-files", "-s", "--", rel)
    if ls["rc"] != 0 or not ls["out"].strip():
        return False
    blob = ls["out"].split()[1]
    head = git("rev-parse", "HEAD:" + rel)
    ho = run(["git", "-C", str(REPO), "hash-object", "--", rel], timeout=30)
    return head["rc"] == 0 and head["out"].strip() == blob and ho["rc"] == 0 and ho["out"].strip() == blob


def origin(u):
    m = re.match(r"^(https?://[^/]+)", u or "")
    return m.group(1).lower() if m else None


def pi_models():
    r = run([PI, "--list-models", "--offline"], timeout=60)
    rows = set()
    lines = r["out"].splitlines()
    if not lines or lines[0].split()[:2] != ["provider", "model"]:
        return set()  # unrecognised output shape: instrument blind
    for l in lines[1:]:
        c = l.split()
        if len(c) >= 2:
            rows.add((c[0], c[1]))
    return rows


MATRIX_RECENT_K = 3


def t_p07():
    try:
        s = json.loads((AGENT / "settings.json").read_text())
    except Exception:
        return res("BLIND", "settings.json unreadable")
    prov, model = s.get("defaultProvider"), s.get("defaultModel")
    if not model:
        return res("FAIL", "no defaultModel set")
    ident = ("%s/%s" % (prov, model)).lower()
    obs = {"default": "%s/%s" % (prov, model)}
    # 1) free/nemotron/fable checks FIRST and unconditionally (plan Task 1.4, §11.4.231, §11.4.301)
    if "fable" in ident:
        return res("FAIL", "default is the forbidden fable tier (§11.4.231)", obs)
    if ":free" in ident or "nemotron" in ident or "/free" in ident:
        return res("FAIL", "default is a free/nemotron model; plan Task 1.4 forbids it", obs)
    # 2) pi's own model list (called): the default (provider, model) must exist in pi
    rows = pi_models()
    if not rows or ("__no_such_provider__", "x") in rows:
        return res("BLIND", "needle: pi --list-models output unrecognised/empty (or showed a fabricated row)", obs)
    if (prov, model) not in rows:
        return res("FAIL", "pi has no model %s/%s (provider or model unknown to pi)" % (prov, model), obs)
    # 3) route: models.json providers[prov].baseUrl (re-implemented read); a built-in provider has no explicit route
    route = None
    try:
        route = origin(json.loads((AGENT / "models.json").read_text())["providers"][prov]["baseUrl"])
    except Exception:
        pass
    obs["pi_route_origin"] = route
    # 4) validation evidence: ONLY git-tracked, unmodified, sha256-verified in-repo matrices (no env-redirectable path)
    base = REPO / "docs/qa/live_model_matrix"
    dirs = sorted(d for d in base.glob("*") if (d / "matrix.json").is_file()) if base.is_dir() else []
    dirs = [d for d in dirs if tracked_clean(str((d / "matrix.json").relative_to(REPO)))]
    if not dirs:
        return res("BLIND", "no git-tracked, unmodified model-matrix evidence in the repo", obs)
    recent = dirs[-MATRIX_RECENT_K:]
    runs = []
    for d in recent:
        mj = d / "matrix.json"
        try:
            want_sha = (d / "matrix.json.sha256").read_text().split()[0]
        except Exception:
            return res("BLIND", "matrix.json.sha256 missing", obs)
        raw = mj.read_bytes()
        if sha(raw) != want_sha:
            return res("BLIND", "matrix.json sha256 mismatch: evidence tampered or stale", dict(obs, matrix=str(mj.relative_to(REPO))))
        try:
            runs.append((mj, want_sha, json.loads(raw)["records"]))
        except Exception:
            return res("BLIND", "matrix.json unparseable", obs)
    mj, want_sha, recs = runs[-1]
    passed = sorted({r["model"] for r in recs if r.get("verdict") == "PASS"})
    failed = {r["model"] for r in recs if r.get("verdict") != "PASS"}
    if not passed or not failed:
        return res("BLIND", "needle: matrix must contain both PASS and non-PASS records (instrument cannot discriminate)", obs)
    dm = model.lower().split("/")[-1]
    best = sorted(passed, key=model_rank)[0]
    sonnet_pass = [m for m in passed if "sonnet" in m.lower()]
    obs.update(matrix=str(mj.relative_to(REPO)), matrix_sha256=want_sha, matrix_git_tracked=True, matrices_considered=[str(m.relative_to(REPO)) for m, _, _ in runs],
               validated_pass_models=passed, strongest_validated=best)
    # same model validated on the route pi uses, in the newest run; no non-PASS for it in the recent K runs (§11.4.248)
    def same(r):
        return str(r.get("model", "")).lower() == dm and route is not None and origin(r.get("url")) == route
    if not [r for r in recs if same(r) and r.get("verdict") == "PASS"]:
        return res("FAIL", "no validated PASS record for %s on pi's route %s (matrix validated: %s; provider/route unvalidated)" % (model, route, sorted({(r.get("provider"), origin(r.get("url"))) for r in recs if r.get("verdict") == "PASS"})), obs)
    flaky = [str(m.relative_to(REPO)) for m, _, rr in runs for r in rr if same(r) and r.get("verdict") != "PASS"]
    if flaky:
        return res("FAIL", "validated PASS is not stable: non-PASS records for the same model+route in recent runs %s" % flaky, obs)
    if "sonnet" in dm:
        return res("PASS", "default is a Sonnet validated PASS on its route in the verified matrix", obs)
    if sonnet_pass:
        return res("FAIL", "a validated Sonnet exists (%s) but the default is %s (Sonnet-default policy)" % (sonnet_pass, model), obs)
    if dm != best.lower():
        return res("FAIL", "default is validated but not the strongest validated model (%s)" % best, obs)
    pf = REPO / "tests/agents/pi/default_model_policy.json"
    try:
        pol = json.loads(pf.read_text())
        ev = REPO / pol["evidence"]
        ev_ok = (ev.resolve() == mj.resolve() and ev.is_file() and tracked_clean(str(pf.relative_to(REPO))) and str(pol.get("reason", "")).strip()
                 and pol.get("model", "").lower() == ("%s/%s" % (prov, model)).lower())
    except Exception:
        ev_ok = False
    if not ev_ok:
        return res("FAIL", "strongest validated model but no tracked in-repo policy file with reason + evidence naming the verified matrix and this exact provider/model", dict(obs, policy_file=str(pf.relative_to(REPO))))
    return res("PASS", "default is the strongest validated model on its route with a recorded policy citing the verified matrix: %s" % pol["reason"][:80], obs)


def t_p08():
    try:
        c = json.loads((AGENT / "provider-failover.json").read_text())
        obs = {"enabled": c.get("enabled"), "order": c.get("order") or c.get("providers")}
    except Exception:
        obs = {"config": "unreadable"}
    return skip(NEEDS_APPROVAL, obs=dict(obs, why="live failover (kill provider -> state switch) needs a model call"))


def t_p09():
    return skip(NEEDS_APPROVAL, obs={"why": "spinner CPU sample needs a streaming model session"})


def t_p10():
    return skip(NEEDS_APPROVAL, obs={"why": "3x identical-prompt hash needs a model call"})


def git_common(path):
    r = run(["git", "-C", str(path), "rev-parse", "--git-common-dir"])
    return str((pathlib.Path(path) / r["out"].strip()).resolve()) if r["rc"] == 0 and r["out"].strip() else None


def load_ext(path):
    r = run([PI, "--no-extensions", "-e", str(path), "--list-models", "--offline"], timeout=120)
    return r, (r["rc"] == 0 and bool(r["out"].strip()) and not re.search(r"Failed to load|error", r["err"], re.I))


def t_p11():
    import tempfile
    # control needle on the SAME load path: a broken extension must be reported
    with tempfile.TemporaryDirectory(prefix="pi_p11_needle_") as nd:
        bad = pathlib.Path(nd) / "broken.ts"; bad.write_text("this is not valid typescript ((( ;\n")
        rn, ok = load_ext(bad)
    if ok or not re.search(r"Failed to load", rn["err"]):
        return res("BLIND", "needle: a broken extension was not reported on the load path", {"needle_rc": rn["rc"], "needle_stderr_bytes": len(rn["err"])})
    want = {"pi-constitution.ts": "plugins/pi-constitution/pi-constitution.ts", "pi-jev-gate.ts": "plugins/pi-jev-gate/pi-jev-gate.ts"}
    my_common, obs, bad_list = git_common(REPO), {}, []
    for name, rel in want.items():
        p = AGENT / "extensions" / name
        real = p.resolve() if p.exists() else None
        repo_file = REPO / rel
        same_repo = bool(real) and git_common(real.parent) == my_common
        same_content = bool(real) and real.is_file() and sha(real.read_bytes()) == sha(repo_file.read_bytes())
        okpath = bool(real) and str(real).endswith(rel) and same_repo and same_content
        loaded = False
        if real:
            _, loaded = load_ext(real)
        obs[name] = {"present": p.exists(), "same_repo_checkout": same_repo, "content_equals_repo_file": same_content, "loads": loaded}
        if not (okpath and loaded):
            bad_list.append(name)
    return res("FAIL" if bad_list else "PASS", "extension problem: %s" % bad_list if bad_list else "both extension links resolve into a checkout of this repo with identical content and each loads in pi", obs)


def mcp_resolve(cwd, agent_dir=None):
    ad = os.environ.get("PI_MCP_ADAPTER_DIR") or str(pathlib.Path(os.path.expanduser("~/.pi/agent/npm/node_modules/pi-mcp-adapter")))
    pk = pi_package_dir()
    if not pk:
        return None
    env = dict(os.environ, PI_CODING_AGENT_DIR=str(agent_dir or AGENT))
    r = run(["node", str(HELPERS / "mcp_resolve.mjs"), ad, cwd, pk], timeout=60, env=env)
    try:
        return json.loads(r["out"].strip().splitlines()[-1])
    except Exception:
        return None


EXPECT_ADAPTER = os.environ.get("PI_EXPECT_ADAPTER_VERSION", "7.0.1")


def t_p12():
    import tempfile
    ad = os.environ.get("PI_MCP_ADAPTER_DIR") or os.path.expanduser("~/.pi/agent/npm/node_modules/pi-mcp-adapter")
    try:
        av = json.loads((pathlib.Path(ad) / "package.json").read_text())["version"]
    except Exception:
        return res("BLIND", "pi-mcp-adapter package.json unreadable")
    if av != EXPECT_ADAPTER:
        return res("FAIL", "pi-mcp-adapter %s differs from the pinned %s: re-verify the trust semantics before trusting this test" % (av, EXPECT_ADAPTER), {"adapter_version": av})
    # One needle per pi/adapter branch on the SAME resolver: trusted+allow -> enabled; trusted+default policy -> approval-required;
    # untrusted -> untrusted; default-trusted branch (no gated resource, no trust entry) + allow -> enabled; default-trusted + default policy -> approval-required.
    with tempfile.TemporaryDirectory(prefix="pi_p12_needle_") as nd:
        nd = pathlib.Path(nd)
        proj = nd / "proj"; (proj / ".pi").mkdir(parents=True)
        (proj / ".pi/mcp.json").write_text(json.dumps({"mcpServers": {"needle-srv": {"command": "/bin/false"}}}))
        pj = nd / "projdot"; pj.mkdir()
        (pj / ".mcp.json").write_text(json.dumps({"mcpServers": {"needle-srv": {"command": "/bin/false"}}}))
        allow = {"settings": {"projectServers": "allow"}}
        specs = {"trusted_allow": ({str(proj.resolve()): True}, allow, proj), "trusted_default": ({str(proj.resolve()): True}, None, proj),
                 "untrusted": ({}, None, proj), "default_trusted_allow": ({}, allow, pj), "default_trusted_default": ({}, None, pj)}
        got = {}
        for k, (tr, pol, pr) in specs.items():
            d = nd / ("ag_" + k); d.mkdir(); (d / "trust.json").write_text(json.dumps(tr))
            if pol:
                (d / "mcp-adapter.json").write_text(json.dumps(pol))
            r_ = mcp_resolve(str(pr), d)
            got[k] = (r_ or {"servers": {}})["servers"].get("needle-srv")
    want = {"trusted_allow": None, "trusted_default": "approval-required", "untrusted": "untrusted", "default_trusted_allow": None, "default_trusted_default": "approval-required"}
    needles = {k: (None if v is None else v["blocked"]) if v else "absent" for k, v in got.items()}
    if needles != want:
        return res("BLIND", "needles failed on the adapter trust path (got %s want %s)" % (needles, want), {"needles": needles})
    r = mcp_resolve(CWD)
    if r is None:
        return res("BLIND", "adapter resolver failed for cwd")
    s = r["servers"]
    home = mcp_resolve(os.path.expanduser("~"))
    obs = {"cwd": CWD, "project_trusted": r["trusted"], "defaultProjectTrust": r.get("defaultProjectTrust"), "mode": r.get("mode"), "mcp_enabled": r.get("mcp_enabled"),
           "adapter_version": av, "resolved": s, "resolved_at_home": sorted((home or {"servers": {}})["servers"]), "needles": needles}
    if not s:
        return res("FAIL", "resolver returned zero servers", obs)
    bad = {n_: ("absent" if n_ not in s else ("blocked:%s" % s[n_]["blocked"] if s[n_]["blocked"] else "disabled")) for n_ in ("jev", "codegraph") if n_ not in s or s[n_]["disabled"] or s[n_]["blocked"]}
    obs["not_usable"] = bad
    return res("FAIL" if bad else "PASS", "jev/codegraph not usable via pi-mcp-adapter (trust gate applied) at cwd: %s" % bad if bad else "jev and codegraph resolved enabled and unblocked via pi-mcp-adapter for cwd", obs)


def pkg_paths(listout):
    """map package source -> install path from `pi list` output"""
    m, cur = {}, None
    for l in listout.splitlines():
        if l.startswith("  ") and not l.startswith("    "):
            cur = l.strip()
        elif l.startswith("    ") and cur:
            m[cur] = l.strip(); cur = None
    return m


def pi_filter_enabled(entry, installed):
    """pi's OWN package filter (helpers/pkg_filter.mjs). Returns the count of enabled extensions, or None when it cannot be evaluated."""
    pk = pi_package_dir()
    if not pk or not installed:
        return None
    filt = None if isinstance(entry, str) else entry
    r = run(["node", str(HELPERS / "pkg_filter.mjs"), pk, installed, json.dumps(filt)], timeout=60)
    try:
        return json.loads(r["out"].strip().splitlines()[-1])["enabled_extensions"]
    except Exception:
        return None


def t_p13():
    try:
        st = json.loads((AGENT / "settings.json").read_text())
    except Exception:
        return res("BLIND", "settings.json unreadable")
    r = run([PI, "list"])
    listed = pi_list_packages(r["out"])
    if not listed:
        return res("BLIND", "pi list empty")
    paths = pkg_paths(r["out"])
    grp = [x["pkg"] for x in required_rows() if x["group"] == "working-indicator"]
    if not grp:
        return res("BLIND", "working-indicator group not parsed")
    # needle on pi's own filter with a real group member: unfiltered must enable >=1, [\"*\",\"!*\"] must enable 0
    if not [g for g in grp if g in listed]:
        return res("FAIL", "no spinner-remedy package (%s) is installed according to pi list" % grp, {"group": grp, "satisfied_by": []})
    probe = next((paths.get(g) for g in grp if g in listed and paths.get(g)), None)
    n_on, n_off = pi_filter_enabled("x", probe), pi_filter_enabled({"source": "x", "extensions": ["*", "!*"]}, probe)
    if n_on is None or n_on < 1 or n_off != 0:
        return res("BLIND", "needles failed on pi's package filter (unfiltered=%s, exclude-all=%s)" % (n_on, n_off), {"needle_unfiltered": n_on, "needle_exclude_all": n_off})
    # project scope (pi: project packages override user packages) when pi's own trust decision says the project is trusted
    entries = {}
    for e in st.get("packages", []):
        entries[e if isinstance(e, str) else e.get("source", "")] = ("user", e)
    proj_set = pathlib.Path(CWD) / ".pi/settings.json"
    scope_note = "project .pi/settings.json absent"
    if proj_set.is_file():
        tr = skill_diag(CWD, AGENT)  # reuses pi's trust decision through the loader helper
        trusted = bool(tr and tr.get("trusted"))
        scope_note = "project .pi/settings.json present, project trusted=%s" % trusted
        if trusted:
            try:
                for e in json.loads(proj_set.read_text()).get("packages", []):
                    entries[e if isinstance(e, str) else e.get("source", "")] = ("project", e)
            except Exception:
                return res("BLIND", "project settings.json unparseable")
    inset, inert = [], []
    for src, (scope, e) in entries.items():
        if src in grp and src in listed:
            n = pi_filter_enabled(e, paths.get(src))
            if n is None:
                return res("BLIND", "pi package filter could not evaluate %s" % src)
            (inset if n >= 1 else inert).append(src)
    return res("PASS" if inset else "FAIL", "spinner remedy (§11.4.304) active on settings.json and pi list: %s; inert (pi's filter enables 0 extensions): %s" % (inset, inert),
               {"group": grp, "satisfied_by": inset, "inert_filter": inert, "needles": {"unfiltered": n_on, "exclude_all": n_off}, "scope": scope_note})


TESTS = [("P01", t_p01), ("P02", t_p02), ("P03", t_p03), ("P04", t_p04), ("P05", t_p05), ("P05D", t_p05d), ("P06", t_p06),
         ("P07", t_p07), ("P08", t_p08), ("P09", t_p09), ("P10", t_p10), ("P11", t_p11), ("P12", t_p12), ("P13", t_p13)]


def log_state():
    p = AGENT / "provider-failover-debug.log"
    if not p.exists():
        return None
    b = p.read_bytes(); return {"size": len(b), "sha": sha(b), "bytes": b}


def cfg_hashes():
    out = {}
    for n in ("settings.json", "auth.json", "models.json", "mcp.json"):
        p = AGENT / n
        out[n] = sha(p.read_bytes()) if p.exists() else None
    return out


def stable(r):
    return {"verdict": r["verdict"], "observed": r["observed"]}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--iterations", type=int, default=3)
    ap.add_argument("--only", action="append")
    ap.add_argument("--spacing", type=float, default=8.0, help="seconds between iterations (determinism over time)")
    a = ap.parse_args()
    if a.iterations < 1:
        print("--iterations must be >= 1", file=sys.stderr); return 64
    out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
    before = cfg_hashes(); lb = log_state()
    unknown = [x for x in (a.only or []) if x not in [i for i, _ in TESTS]]
    if unknown:
        print('unknown test ids: %s' % unknown); return 3
    ids = [i for i, _ in TESTS if not a.only or i in a.only]
    per_iter = []
    for k in range(1, a.iterations + 1):
        if k > 1 and a.spacing:
            time.sleep(a.spacing)
        d = out / ("iter_%d" % k); d.mkdir(exist_ok=True)
        rows = {}
        for tid, fn in TESTS:
            if tid not in ids:
                continue
            try:
                r = fn()
            except Exception as e:
                r = res("BLIND", "harness exception %s" % type(e).__name__)
            v = r["verdict"]
            assert v in VERDICTS or v.startswith("SKIP("), v
            r.update(id=tid, iteration=k, utc=datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
                     pi_bin=PI, repo=str(REPO))
            body = json.dumps(r, indent=2, sort_keys=True).encode()
            (d / (tid + ".json")).write_bytes(body)
            (d / (tid + ".json.sha256")).write_text(sha(body) + "  " + tid + ".json\n")
            rows[tid] = r
        per_iter.append(rows)
    det = {}
    for tid in ids:
        hs = [sha(json.dumps(stable(it[tid]), sort_keys=True).encode()) for it in per_iter]
        det[tid] = {"identical": len(set(hs)) == 1, "hash": hs[0]}
    after = cfg_hashes(); la = log_state()
    log_ok = True if lb is None else (la is not None and sha(la['bytes'][:lb['size']]) == lb['sha'])
    last = per_iter[-1]
    # final verdict over ALL iterations (§11.4.50): a non-SKIP test whose iterations differ is a FAIL, never the last iteration's verdict
    final = {}
    for tid in ids:
        vs = [it[tid]["verdict"] for it in per_iter]
        if det[tid]["identical"]:
            final[tid] = (last[tid]["verdict"], last[tid]["reason"])
        else:
            final[tid] = ("FAIL", "non-deterministic across %d iterations: verdicts %s" % (len(vs), vs))
    summary = {"tests": [{"id": t, "verdict": final[t][0], "reason": final[t][1], "last_iteration_verdict": last[t]["verdict"],
                          "evidence_sha256": sha((out / ("iter_%d" % a.iterations) / (t + ".json")).read_bytes())} for t in ids],
               "determinism": det, "iterations": a.iterations, "all_deterministic": all(v["identical"] for k, v in det.items() if not last[k]["verdict"].startswith("SKIP(")),
               "non_skip_tests_determinism_checked": sum(1 for k in det if not last[k]["verdict"].startswith("SKIP(")),
               "failover_debug_log_append_only": log_ok, "mode": "print (pi/adapter decisions evaluated non-interactively)",
               "home_pi_config_unchanged": before == after, "pi_config_sha256_before": before}
    body = json.dumps(summary, indent=2, sort_keys=True).encode()
    (out / "summary.json").write_bytes(body)
    (out / "summary.json.sha256").write_text(sha(body) + "  summary.json\n")
    for t in summary["tests"]:
        print("%s %s  %s" % (t["id"], t["verdict"], t["reason"][:110]))
    print("deterministic=%s config_unchanged=%s log_append_only=%s" % (summary["all_deterministic"], summary["home_pi_config_unchanged"], log_ok))
    vs = [t["verdict"] for t in summary["tests"]]
    if not ids:
        return 3
    if "BLIND" in vs or not summary["home_pi_config_unchanged"] or not log_ok: return 2
    if "FAIL" in vs: return 1
    if "BLOCKED_QUOTA" in vs: return 4
    if all(v.startswith("SKIP(") for v in vs): return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
