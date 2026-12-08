#!/usr/bin/env python3
"""Pi LIVE deterministic test matrix (v74 plan Task 2.1, P01-P13).

Drives the REAL pi CLI on the REAL host. Free / zero-cost checks only: no model call is made.
Tests that need a model call record SKIP(operator_attended); they never stand in for it.
Verdicts (closed set): PASS | FAIL | BLOCKED_QUOTA | SKIP(<reason>) | BLIND.
Every null/absence is control-needled (§11.4.273): a needle proving the instrument can see.
Evidence: <out>/iter_<k>/<id>.json (+ sha256) and <out>/summary.json (incl. a "sandbox" block written by the outer process).
Environment: PI_MATRIX_PI_BIN (pi binary), PI_EXPECT_VERSION (default 1.8.0), PI_AGENT_DIR (also exported to pi as
PI_CODING_AGENT_DIR; pi 1.8.0 dist/config.js getAgentDir reads it), PI_MATRIX_CWD (project cwd for every pi call and every
pi decision; default = this repo), PI_PACKAGE_DIR (pi's installed package dir; default <home>/.pi/agent/install/releases/<ver>/...),
PI_MATRIX_SKILLDIAG_HELPER (override, mutation tests only), PI_EXPECT_ADAPTER_VERSION (pi-mcp-adapter pin, default 7.0.1).
Decision points (§11.4.276(C) enumeration; "called" = pi's / the adapter's own function is invoked, no copy):
  trust (resolveProjectTrusted, default-trusted branch, defaultProjectTrust, print-mode context): called, helpers/pi_trust.mjs on a scratch copy of trust.json
  trust inputs NOT modelled: extension `project_trust` handlers (extensionsResult) and the CLI trust override (trustOverride) are
    passed as undefined; measured 2026-12-07: no installed package and no pi built-in registers a project_trust handler (R4-7)
  skills (settings.skills, ~/.agents, package skills, project .pi/skills): called, DefaultResourceLoader; extension-contributed skills: not modelled (noExtensions)
  packages: scope merge, identity dedupe (first entry per identity within a scope wins, project replaces user), autoload:false delta,
    filters, offline skip, built-in extension enablement: called, DefaultPackageManager.resolve() under PI_OFFLINE=1 (helpers/pi_decide.mjs)
  built-in extension names: called, pi's exported builtInExtensions filtered by isBuiltinExtension (the list main.js passes)
  which MCP implementation pi loads: called, resolve(): pi-mcp-adapter extension enabled (identified by the package.json name at the
    packageRoot pi resolved; its version is read from that same packageRoot) or builtin:mcp enabled. builtin:mcp's own server
    config path is NOT modelled: when only builtin:mcp serves, P12 is BLIND, never PASS
  MCP enable flag: copied tripwire (the adapter's piSupportsMcp is not exported): pi's extension loader is checked for
    registerMcpServer instead of hardcoding true; kept next to the version pin
  MCP project-server gate / disabled: called, adapter applyProjectServerTrust + isServerDisabled (on the adapter install pi resolved)
  effective default provider/model (user + trusted-project deep merge): called, SettingsManager with pi's trust decision
  route (provider, model -> baseUrl, api; per-model baseUrl, oauth radius, built-in providers): called, ModelRuntime.create with
    in-memory credentials and models store (refreshOnCreate false) + getModel. NOT modelled: providers registered by extensions
    at runtime and a baseUrl supplied by credentials; such a default is reported as an unknown model (FAIL), never assumed
  route identity vs the model matrix: the matrix (scripts/testing/live_model_matrix.py probe()) validates ONE protocol,
    anthropic-messages, as POST <baseUrl>/v1/messages; P07 binds pi's api == anthropic-messages AND the full URL
    <pi baseUrl>/v1/messages == the record url AND the record provider == the tracked mapping of pi's provider
    (tests/agents/pi/pi_matrix_provider_map.json); never the URL origin alone
  auth provider names: called, ReadOnlyAuthStorage.list() (names and types only); statuses: `pi auth check`
  required packages / version: called, `pi list` (pi decorates a filtered entry as "<source> (filtered)"; the decoration is removed), `pi --version`
  cwd: every pi CLI call and every helper runs with cwd = PI_MATRIX_CWD (R4-8)
Mode: every pi/adapter decision is evaluated in PRINT mode (hasUI=false); interactive TUI behaviour (prompts) is NOT modelled.
Exit codes (computed over ALL iterations): 0 no FAIL/BLIND and at least one non-SKIP executed | 1 any FAIL (a non-SKIP test whose iterations differ counts as FAIL) | 2 any BLIND, no sandbox, a changed agent-dir config file outside the sandbox, a shrunk failover log, or pi writing an agent-dir config file inside the sandbox (wins over 1) | 4 BLOCKED_QUOTA | 3 unknown/empty selection or every verdict SKIP | 64 bad arguments (--iterations < 1, --out inside ~/.pi or ~/.config).
Write boundary (R4-6): the harness re-executes itself inside a bubblewrap mount namespace in which the real home directory
is a copy-on-write overlay whose upper dir is a fresh mktemp dir outside the home directory (only --out is bind-mounted
writable). Every pi process and helper runs inside it, so pi's proper-lockfile lock DIRECTORIES (mkdir of <file>.lock, removed on
release: settings.json.lock by settings-manager.js, trust.json.lock by trust-manager.js, <resolved auth.json>.lock by
auth-storage.js), migrations, launcher writes and log appends land in the upper dir, never in the real ~/.pi or ~/.config. The outer process
records the agent-dir config files by stat only (size, mtime, ctime, inode; content is never read) before and after, lists the
files pi wrote in the upper dir (names and sizes only) and removes the upper dir. A fixture agent dir outside the home
directory (mutation tests) is written directly; that is the fixture under test. No bubblewrap: exit 2, nothing runs.
Secrets: the harness never reads auth.json or models.json content; pi's own code reads them inside the sandbox.
SKIP reasons use the §11.4.69 closed set; model-call tests use `operator_attended` (detail: needs_operator_approval).
"""
import argparse, hashlib, json, os, pwd, re, shutil, subprocess, sys, tempfile, time, datetime, pathlib

REPO = pathlib.Path(__file__).resolve().parents[3]
PI = os.environ.get("PI_MATRIX_PI_BIN") or "pi"
REAL_HOME = pathlib.Path(pwd.getpwuid(os.getuid()).pw_dir)  # the passwd home: independent of $HOME
AGENT = pathlib.Path(os.environ.get("PI_AGENT_DIR") or str(REAL_HOME / ".pi/agent"))
os.environ["PI_CODING_AGENT_DIR"] = str(AGENT)
SANDBOX_ENV = "PI_MATRIX_SANDBOX_UPPER"
CONFIG_FILES = ("settings.json", "auth.json", "models.json", "mcp.json", "trust.json")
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
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout, cwd=cwd or CWD, env=env)  # R4-8: pi resolves project settings from cwd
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
    # package source lines are the 2-space indented, non-path lines of `pi list`; pi prints a filtered entry as
    # "<source> (filtered)" (package-manager-cli.js formatPackage), so that decoration is removed (R4-3)
    return [re.sub(r" \(filtered\)$", "", l.strip()) for l in out.splitlines() if l.startswith("  ") and not l.startswith("    ")]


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
    # provider names from pi's own read-only credential store (names and types only; the harness never reads auth.json)
    d = pi_decide("authnames", str(AGENT / "auth.json"))
    if d is None:
        return res("BLIND", "pi ReadOnlyAuthStorage.list() failed (auth.json unreadable or invalid per pi)")
    names = sorted({x["id"] for x in d["providers"]})
    if not names:
        return res("BLIND", "no provider names in pi's credential store")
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
    d = REAL_HOME / ".pi/agent/install/releases" / m.group(0) / "node_modules/@earendil-works/pi-coding-agent"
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


def pi_decide(cmd, *args, timeout=120):
    """pi's OWN decision functions (helpers/pi_decide.mjs): resolve | default | route | authnames. None = could not evaluate."""
    pk = pi_package_dir()
    if not pk:
        return None
    r = run(["node", str(HELPERS / "pi_decide.mjs"), cmd, pk, *map(str, args)], timeout=timeout)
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


# The model matrix (scripts/testing/live_model_matrix.py probe()) validates exactly one protocol: POST <baseUrl>/v1/messages
# with the anthropic-version header. A pi route counts as the validated one only on that api and that full URL.
MATRIX_API, MATRIX_PATH = "anthropic-messages", "/v1/messages"
PROVIDER_MAP = "tests/agents/pi/pi_matrix_provider_map.json"
MATRIX_RECENT_K = 3


def route_needles():
    """Control needles on pi's route path (ModelRuntime.getModel): provider baseUrl, per-model override, unknown provider."""
    with tempfile.TemporaryDirectory(prefix="pi_p07_needle_") as nd:
        pathlib.Path(nd, "models.json").write_text(json.dumps({"providers": {"needle-p": {
            "baseUrl": "http://127.0.0.1:9/needle", "api": MATRIX_API, "apiKey": "needle-not-a-credential",
            "models": [{"id": "n1"}, {"id": "n2", "baseUrl": "http://127.0.0.1:9/override", "api": "openai-completions"}]}}}))
        n1, n2, nx = (pi_decide("route", nd, *pm) for pm in (("needle-p", "n1"), ("needle-p", "n2"), ("__no_such_provider__", "x")))
    got = {"provider_baseUrl": n1 and (n1["baseUrl"], n1["api"]), "per_model_override": n2 and (n2["baseUrl"], n2["api"]), "unknown_found": nx and nx["found"]}
    ok = (got["provider_baseUrl"] == ("http://127.0.0.1:9/needle", MATRIX_API) and got["per_model_override"] == ("http://127.0.0.1:9/override", "openai-completions")
          and got["unknown_found"] is False)
    return ok, got


def t_p07():
    # 1) effective default from pi's SettingsManager with pi's trust decision (user + trusted project merge, R4-5)
    d = pi_decide("default", CWD, AGENT)
    if d is None:
        return res("BLIND", "pi SettingsManager produced no result")
    prov, model = d["defaultProvider"], d["defaultModel"]
    obs = {"default": "%s/%s" % (prov, model), "project_trusted": d["trusted"]}
    if not model:
        return res("FAIL", "no defaultModel set", obs)
    ident = ("%s/%s" % (prov, model)).lower()
    # 2) free/nemotron/fable checks FIRST and unconditionally (plan Task 1.4, §11.4.231, §11.4.301)
    if "fable" in ident:
        return res("FAIL", "default is the forbidden fable tier (§11.4.231)", obs)
    if ":free" in ident or "nemotron" in ident or "/free" in ident:
        return res("FAIL", "default is a free/nemotron model; plan Task 1.4 forbids it", obs)
    # 3) pi's own route for the default (R4-1): ModelRuntime composition, per-model baseUrl and built-ins included
    ok, needles = route_needles()
    obs["route_needles"] = needles
    if not ok:
        return res("BLIND", "needles failed on pi's route path (ModelRuntime.getModel)", obs)
    rt = pi_decide("route", AGENT, prov, model)
    if rt is None:
        return res("BLIND", "pi ModelRuntime produced no result for the default", obs)
    if not rt["found"]:
        return res("FAIL", "pi has no model %s/%s (provider known to pi: %s; extension-registered providers are not modelled)" % (prov, model, rt["known_provider"]), obs)
    obs["pi_route"] = {"provider": prov, "baseUrl": rt["baseUrl"], "api": rt["api"]}
    # 4) validation evidence: ONLY git-tracked, unmodified, sha256-verified in-repo matrices (no env-redirectable path)
    base = REPO / "docs/qa/live_model_matrix"
    dirs = sorted(x for x in base.glob("*") if (x / "matrix.json").is_file()) if base.is_dir() else []
    dirs = [x for x in dirs if tracked_clean(str((x / "matrix.json").relative_to(REPO)))]
    if not dirs:
        return res("BLIND", "no git-tracked, unmodified model-matrix evidence in the repo", obs)
    runs = []
    for x in dirs[-MATRIX_RECENT_K:]:
        mj = x / "matrix.json"
        try:
            want_sha = (x / "matrix.json.sha256").read_text().split()[0]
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
    best = sorted(passed, key=model_rank)[0]
    sonnet_pass = [m for m in passed if "sonnet" in m.lower()]
    obs.update(matrix=str(mj.relative_to(REPO)), matrix_sha256=want_sha, matrix_git_tracked=True, matrices_considered=[str(m.relative_to(REPO)) for m, _, _ in runs],
               validated_pass_models=passed, strongest_validated=best)
    # 5) route identity: pi's api must be the matrix protocol, the full URL must match, the record provider must be the
    #    tracked mapping of pi's provider (two pi providers can share one URL with different credentials)
    if rt["api"] != MATRIX_API or not rt["baseUrl"]:
        return res("FAIL", "pi sends %s/%s over api %s to %s; the matrix validates only %s" % (prov, model, rt["api"], rt["baseUrl"], MATRIX_API), obs)
    want_url = rt["baseUrl"].rstrip("/") + MATRIX_PATH
    try:
        pmap = json.loads((REPO / PROVIDER_MAP).read_text())["map"] if tracked_clean(PROVIDER_MAP) else None
    except Exception:
        pmap = None
    if pmap is None:
        return res("BLIND", "no git-tracked, unmodified provider map %s" % PROVIDER_MAP, obs)
    mprov = pmap.get(prov)
    obs.update(route_url=want_url, matrix_provider=mprov)
    if not mprov:
        return res("FAIL", "pi provider %s has no tracked mapping to a matrix provider in %s" % (prov, PROVIDER_MAP), obs)

    def same(r):
        return r.get("provider") == mprov and r.get("model") == model and r.get("url") == want_url
    if not [r for r in recs if same(r) and r.get("verdict") == "PASS"]:
        return res("FAIL", "no validated PASS record for %s on pi's route (%s, %s) (matrix validated: %s)" % (
            model, mprov, want_url, sorted({(r.get("provider"), r.get("model"), r.get("url")) for r in recs if r.get("verdict") == "PASS"})), obs)
    flaky = [str(m.relative_to(REPO)) for m, _, rr in runs for r in rr if same(r) and r.get("verdict") != "PASS"]
    if flaky:
        return res("FAIL", "validated PASS is not stable: non-PASS records for the same model+route in recent runs %s" % flaky, obs)
    dm = model.lower()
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
                 and pol.get("model", "").lower() == ident)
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


def mcp_resolve(ad, cwd, agent_dir=None):
    """The adapter's own resolution + trust gate (helpers/mcp_resolve.mjs) on the adapter install `ad` that pi resolved."""
    pk = pi_package_dir()
    if not pk:
        return None
    env = dict(os.environ, PI_CODING_AGENT_DIR=str(agent_dir or AGENT))
    r = run(["node", str(HELPERS / "mcp_resolve.mjs"), str(ad), str(cwd), pk], timeout=60, env=env)
    try:
        return json.loads(r["out"].strip().splitlines()[-1])
    except Exception:
        return None


EXPECT_ADAPTER = os.environ.get("PI_EXPECT_ADAPTER_VERSION", "7.0.1")
ADAPTER_NAME = "pi-mcp-adapter"


def pkg_json(root):
    try:
        return json.loads((pathlib.Path(root) / "package.json").read_text())
    except Exception:
        return None


def t_p12():
    # R4-4: which MCP implementation does pi load for this agent dir and cwd? pi's own resolve() decides.
    r = pi_decide("resolve", CWD, AGENT)
    if r is None:
        return res("BLIND", "pi DefaultPackageManager.resolve() produced no result")
    ext = r["extensions"]
    if "mcp" not in r["builtins"] or not [e for e in ext if e["path"] == "builtin:mcp"]:
        return res("BLIND", "needle: pi resolve() shows no builtin:mcp entry (instrument cannot see built-in extensions)", {"builtins": r["builtins"]})
    roots = {}
    for e in ext:
        if e.get("packageRoot") and (pkg_json(e["packageRoot"]) or {}).get("name") == ADAPTER_NAME:
            roots[e["packageRoot"]] = roots.get(e["packageRoot"], 0) + (1 if e["enabled"] else 0)
    builtin_on = any(e["path"] == "builtin:mcp" and e["enabled"] for e in ext)
    live = sorted(k for k, n in roots.items() if n >= 1)
    obs = {"cwd": CWD, "project_trusted": r["trusted"], "adapter_installs_resolved": roots, "builtin_mcp_enabled": builtin_on}
    if not live:
        if builtin_on:
            return res("BLIND", "only pi's builtin:mcp serves MCP here; its server config path is not modelled (no PASS without it)", obs)
        return res("FAIL", "pi loads no MCP implementation: %s enabled extensions 0, builtin:mcp disabled" % ADAPTER_NAME, obs)
    if len(live) > 1:
        return res("BLIND", "pi resolves more than one enabled %s install: %s" % (ADAPTER_NAME, live), obs)
    ad = live[0]
    av = (pkg_json(ad) or {}).get("version")
    obs.update(adapter_root=ad, adapter_version=av, serves=ADAPTER_NAME)
    if av != EXPECT_ADAPTER:
        return res("FAIL", "the %s install pi loads is %s, not the pinned %s: re-verify the trust semantics before trusting this test" % (ADAPTER_NAME, av, EXPECT_ADAPTER), obs)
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
            r_ = mcp_resolve(ad, pr, d)
            got[k] = (r_ or {"servers": {}})["servers"].get("needle-srv")
    want = {"trusted_allow": None, "trusted_default": "approval-required", "untrusted": "untrusted", "default_trusted_allow": None, "default_trusted_default": "approval-required"}
    needles = {k: (None if v is None else v["blocked"]) if v else "absent" for k, v in got.items()}
    obs["needles"] = needles
    if needles != want:
        return res("BLIND", "needles failed on the adapter trust path (got %s want %s)" % (needles, want), obs)
    m = mcp_resolve(ad, CWD)
    if m is None:
        return res("BLIND", "adapter resolver failed for cwd", obs)
    s = m["servers"]
    obs.update(defaultProjectTrust=m.get("defaultProjectTrust"), mode=m.get("mode"), mcp_enabled=m.get("mcp_enabled"), resolved=s)
    if not s:
        return res("FAIL", "resolver returned zero servers", obs)
    bad = {n_: ("absent" if n_ not in s else ("blocked:%s" % s[n_]["blocked"] if s[n_]["blocked"] else "disabled")) for n_ in ("jev", "codegraph") if n_ not in s or s[n_]["disabled"] or s[n_]["blocked"]}
    obs["not_usable"] = bad
    return res("FAIL" if bad else "PASS", "jev/codegraph not usable via pi-mcp-adapter (trust gate applied) at cwd: %s" % bad if bad else "pi loads %s %s; jev and codegraph resolved enabled and unblocked for cwd" % (ADAPTER_NAME, av), obs)


def remedy_count(resolved, identity):
    return sum(1 for e in resolved["extensions"] if e["identity"] == identity and e["enabled"])


def t_p13():
    grp = [x["pkg"] for x in required_rows() if x["group"] == "working-indicator"]
    if not grp:
        return res("BLIND", "working-indicator group not parsed")
    # R4-2/R4-3: pi's own resolve() decides (scope merge, identity dedupe, autoload:false delta, filters, offline skip)
    r = pi_decide("resolve", CWD, AGENT, *grp)
    if r is None:
        return res("BLIND", "pi DefaultPackageManager.resolve() produced no result")
    ident = {g: r["identities"].get(g) for g in grp}
    if None in ident.values():
        return res("BLIND", "pi could not compute a package identity for the group %s" % ident)
    pkg_ext = [e for e in r["extensions"] if e["identity"]]
    if not pkg_ext:
        return res("BLIND", "pi resolve() returned no package extension at all; needle (any package) not found, instrument blind")
    gid = set(ident.values())
    rem = [e for e in pkg_ext if e["identity"] in gid]
    active = sorted({e["identity"] for e in rem if e["enabled"]})
    inert = sorted({e["identity"] for e in rem} - set(active))
    obs = {"group": grp, "cwd": CWD, "project_trusted": r["trusted"], "satisfied_by": active, "inert": inert,
           "remedy_entries": [{"identity": e["identity"], "scope": e["scope"], "source": e["source"], "enabled": e["enabled"]} for e in rem]}
    root = next((e for e in rem if e.get("packageRoot")), None)
    if root is None:
        return res("FAIL", "no spinner-remedy package (%s) is configured and installed according to pi resolve()" % grp, obs)
    # needles on the SAME resolve path: the real installed remedy in a scratch agent dir; unfiltered -> >=1, ["*","!*"] -> 0
    src = next(g for g in grp if ident[g] == root["identity"])
    with tempfile.TemporaryDirectory(prefix="pi_p13_needle_") as nd:
        nd = pathlib.Path(nd); proj = nd / "proj"; proj.mkdir(); n = {}
        for k, entry in (("unfiltered", src), ("exclude_all", {"source": src, "extensions": ["*", "!*"]})):
            ag = nd / ("ag_" + k); link = ag / "npm/node_modules" / root["identity"][len("npm:"):]
            link.parent.mkdir(parents=True); link.symlink_to(os.path.realpath(root["packageRoot"]))
            (ag / "settings.json").write_text(json.dumps({"packages": [entry]}))
            rn = pi_decide("resolve", proj, ag, src)
            n[k] = None if rn is None else remedy_count(rn, root["identity"])
    obs["needles"] = n
    if not root["identity"].startswith("npm:") or n["unfiltered"] is None or n["unfiltered"] < 1 or n["exclude_all"] != 0:
        return res("BLIND", "needles failed on pi's resolve() (unfiltered=%s, exclude-all=%s)" % (n.get("unfiltered"), n.get("exclude_all")), obs)
    return res("PASS" if active else "FAIL", "spinner remedy (§11.4.304) active per pi resolve(): %s; configured but enabling 0 extensions: %s" % (active, inert), obs)


TESTS = [("P01", t_p01), ("P02", t_p02), ("P03", t_p03), ("P04", t_p04), ("P05", t_p05), ("P05D", t_p05d), ("P06", t_p06),
         ("P07", t_p07), ("P08", t_p08), ("P09", t_p09), ("P10", t_p10), ("P11", t_p11), ("P12", t_p12), ("P13", t_p13)]


def stat_only(path):
    """size/mtime/ctime/inode of a file; its content is never read (R4-6: the harness reads no auth/key content)."""
    try:
        st = os.stat(path)
        return {"size": st.st_size, "mtime_ns": st.st_mtime_ns, "ctime_ns": st.st_ctime_ns, "ino": st.st_ino}
    except FileNotFoundError:
        return None


def real_state():
    return {"config": {n: stat_only(AGENT / n) for n in CONFIG_FILES}, "failover_log": stat_only(AGENT / "provider-failover-debug.log")}


def upper_listing(upper):
    rows = []
    for dp, dns, fns in os.walk(upper):
        for n in dns + fns:
            fp = os.path.join(dp, n); st = os.lstat(fp)
            kind = "dir" if os.path.isdir(fp) and not os.path.islink(fp) else ("whiteout" if (st.st_mode & 0o170000) == 0o020000 else "file")
            rows.append({"path": os.path.relpath(fp, upper), "kind": kind, "size": st.st_size if kind == "file" else 0})
    return sorted(rows, key=lambda r: r["path"])


def rm_sandbox(base, prefix):
    # guarded recursive delete: only a fresh mkdtemp dir of ours under the temp root (§11.4.287)
    base = os.path.realpath(base)
    tmp = os.path.realpath(tempfile.gettempdir())
    if not base or os.path.dirname(base) != tmp or not os.path.basename(base).startswith(prefix):
        raise RuntimeError("refusing to remove %r" % base)
    for dp, dns, fns in os.walk(base):
        for n in dns:
            try:
                os.chmod(os.path.join(dp, n), 0o700)
            except OSError:
                pass
    shutil.rmtree(base)


def stable(r):
    return {"verdict": r["verdict"], "observed": r["observed"]}


def outer(a, argv):
    """Re-run this file inside a bubblewrap mount namespace: REAL_HOME is a copy-on-write overlay (R4-6)."""
    out = pathlib.Path(a.out).resolve()
    for forbidden in (REAL_HOME / ".pi", REAL_HOME / ".config"):
        if out == forbidden or forbidden in out.parents:
            print("--out must not be inside %s" % forbidden, file=sys.stderr); return 64
    bw = shutil.which("bwrap")
    if not bw:
        print("no sandbox: bubblewrap (bwrap) not found; nothing runs (exit 2)", file=sys.stderr); return 2
    out.mkdir(parents=True, exist_ok=True)
    prefix = "pi_matrix_sbx_"
    base = tempfile.mkdtemp(prefix=prefix)
    if pathlib.Path(base).resolve() == REAL_HOME or REAL_HOME in pathlib.Path(base).resolve().parents:
        os.rmdir(base); print("no sandbox: the temp dir %s is inside the home directory" % base, file=sys.stderr); return 2
    upper, work = os.path.join(base, "u"), os.path.join(base, "w")
    os.mkdir(upper); os.mkdir(work)
    try:
        before = real_state()
        cmd = [bw, "--dev-bind", "/", "/", "--overlay-src", str(REAL_HOME), "--overlay", upper, work, str(REAL_HOME)]
        if out == REAL_HOME or REAL_HOME in out.parents:
            cmd += ["--bind", str(out), str(out)]
        cmd += ["--chdir", os.getcwd(), "--", sys.executable, "-I", os.path.abspath(__file__), *argv]
        p = subprocess.run(cmd, env=dict(os.environ, **{SANDBOX_ENV: upper}))
        after = real_state()
        writes = upper_listing(upper)
    finally:
        rm_sandbox(base, prefix)
    agent_rel = None
    if AGENT.resolve() == REAL_HOME or REAL_HOME in AGENT.resolve().parents:
        agent_rel = os.path.relpath(AGENT.resolve(), REAL_HOME)
    pi_wrote_config = sorted(w["path"] for w in writes if agent_rel is not None and os.path.dirname(w["path"]) == agent_rel
                             and os.path.basename(w["path"]) in CONFIG_FILES)
    real_unchanged = before["config"] == after["config"]
    lb, la = before["failover_log"], after["failover_log"]
    log_ok = lb is None or (la is not None and la["ino"] == lb["ino"] and la["size"] >= lb["size"])
    sp = out / "summary.json"
    try:
        summary = json.loads(sp.read_text())
    except Exception:
        summary = None
    sandbox = {"mechanism": "bwrap overlay on %s (upper removed after the run)" % REAL_HOME, "inner_rc": p.returncode,
               "real_agent_config_unchanged_by_stat": real_unchanged, "real_agent_config_stat_before": before["config"],
               "failover_log_not_shrunk_by_stat": log_ok, "sandbox_writes": writes, "pi_wrote_agent_config_in_sandbox": pi_wrote_config}
    if summary is not None:
        summary["sandbox"] = sandbox
        body = json.dumps(summary, indent=2, sort_keys=True).encode()
        sp.write_bytes(body)
        (out / "summary.json.sha256").write_text(sha(body) + "  summary.json\n")
    print("sandbox: real_config_unchanged=%s log_not_shrunk=%s sandbox_writes=%d pi_wrote_agent_config=%s inner_rc=%s"
          % (real_unchanged, log_ok, len(writes), pi_wrote_config, p.returncode))
    if p.returncode in (64,):
        return 64
    if summary is None or not real_unchanged or not log_ok or pi_wrote_config or p.returncode not in (0, 1, 2, 3, 4):
        return 2
    return p.returncode


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--iterations", type=int, default=3)
    ap.add_argument("--only", action="append")
    ap.add_argument("--spacing", type=float, default=8.0, help="seconds between iterations (determinism over time)")
    a = ap.parse_args(argv)
    if a.iterations < 1:
        print("--iterations must be >= 1", file=sys.stderr); return 64
    unknown = [x for x in (a.only or []) if x not in [i for i, _ in TESTS]]
    if unknown:
        print('unknown test ids: %s' % unknown); return 3
    if not os.environ.get(SANDBOX_ENV):
        return outer(a, argv)
    out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
    ids = [i for i, _ in TESTS if not a.only or i in a.only]
    if not ids:
        return 3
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
               "mode": "print (pi/adapter decisions evaluated non-interactively)"}
    body = json.dumps(summary, indent=2, sort_keys=True).encode()
    (out / "summary.json").write_bytes(body)
    (out / "summary.json.sha256").write_text(sha(body) + "  summary.json\n")
    for t in summary["tests"]:
        print("%s %s  %s" % (t["id"], t["verdict"], t["reason"][:110]))
    print("deterministic=%s" % summary["all_deterministic"])
    vs = [t["verdict"] for t in summary["tests"]]
    if "BLIND" in vs: return 2
    if "FAIL" in vs: return 1
    if "BLOCKED_QUOTA" in vs: return 4
    if all(v.startswith("SKIP(") for v in vs): return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
