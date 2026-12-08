#!/usr/bin/env python3
"""Pi LIVE deterministic test matrix (v74 plan Task 2.1, P01-P13). Structural re-scope of 2026-12-08 (review r5 findings A-J).

Drives the REAL pi CLI and pi's OWN startup code on the REAL host. No model call is made. Tests that need a model call record
SKIP(operator_attended); they never stand in for it. Verdicts (closed set): PASS | FAIL | BLOCKED_QUOTA | SKIP(<reason>) | BLIND.
Every null/absence is control-needled (§11.4.273): a needle on the SAME path proves the instrument can see.

ONE source for every startup decision (round-5 findings C, D, F): helpers/pi_startup.mjs calls pi 1.8.0's own startup path
(SettingsManager, trust, createAgentSessionServices -> package resolve + extension LOAD + skills, the startup model, and the
MCP-enable flag read on pi's real extension API object). P04, P07, P11, P12 and P13 all read that one evaluation, cached per
(cwd, agent dir). Two non-exported branches of pi's main.js are MIRRORED there (marked MIRROR): the trust pre-value and the
scoped-model choice. NOT modelled: --model/--provider/--models CLI flags (a plain `pi` start is modelled), session restore,
interactive prompts (every decision is evaluated in PRINT mode), builtin:mcp's own server config path (P12 is BLIND, never PASS,
when only builtin:mcp could serve). A pi version other than the pinned one invalidates the mirrors: P01 FAILs.
P07 TRUST BOUNDARY: which credential backs a pi provider cannot be decided from pi's code. tests/agents/pi/pi_matrix_provider_map.json
is the operator's declaration that pi provider X uses the account of matrix provider Y; a provider with no entry is FAIL
("unproven"); a WRONG entry gives a false PASS that no test here can detect.

Environment: PI_MATRIX_PI_BIN (pi binary), PI_EXPECT_VERSION (default 1.8.0), PI_AGENT_DIR (exported to pi as
PI_CODING_AGENT_DIR), PI_MATRIX_CWD (project cwd; default = this repo), PI_PACKAGE_DIR (pi's package dir; default
<home>/.pi/agent/install/releases/<ver>/...), PI_EXPECT_ADAPTER_VERSION (pi-mcp-adapter pin, default 7.0.1),
PI_MATRIX_STARTUP_HELPER (override of helpers/pi_startup.mjs; hermetic tests only; recorded as helper_overridden=true in the identity).
Every record and the summary carry an identity block (finding G): pi --version, pi binary path, package dir + version + a sha256
digest of package.json and dist/, harness git HEAD + dirty flag + sha256 of the harness and helpers, argv, PI_* environment.

Write boundary (finding A, B): `--out` must be a strict descendant of <repo>/docs/qa/pi_live or of the temp root, never the home
directory or an ancestor of it, never equal to / inside / an ancestor of ~/.pi, ~/.config or the agent dir, never the repo or
an ancestor of it; the check runs BEFORE anything is created (exit 64). The harness then re-executes itself inside bubblewrap:
read-only root, private /tmp, no network, the home directory a copy-on-write overlay whose upper dir is a fresh temp dir outside
home, `--out` bound writable, a fixture agent dir outside home bound writable. The inner process PROVES the sandbox before any
test runs (/proc/self/mountinfo: an overlay on the home directory whose upperdir is the outer's upper dir, a read-only root, only
`lo` in /proc/net/dev, and a nonce file visible only through that overlay); any failed proof is exit 2 with nothing run. The
outer refuses a summary without a passing sandbox proof. An externally set sandbox variable or a bwrap that does not build the
namespace therefore fails closed (exit 2). No bubblewrap: exit 2. The outer records the agent-dir config files by stat only
(content never read) before and after, lists pi's sandbox writes (names and sizes) and removes the upper dir.
Secrets: the harness never reads auth.json or models.json content and never hashes them; pi's own code reads them in the sandbox.
Exit codes: 0 no FAIL/BLIND, >=1 non-SKIP | 1 any FAIL (iterations differing count as FAIL) | 2 BLIND, sandbox missing or
unproven, a changed agent-dir config outside the sandbox, a shrunk failover log, pi writing agent-dir config in the sandbox |
4 BLOCKED_QUOTA | 3 unknown/empty selection or all SKIP | 64 bad arguments (--iterations < 1, a refused --out).
SKIP reasons use the §11.4.69 closed set; model-call tests use `operator_attended` (detail: needs_operator_approval).
"""
import argparse, hashlib, json, os, pwd, re, secrets, shutil, subprocess, sys, tempfile, time, datetime, pathlib

REPO = pathlib.Path(__file__).resolve().parents[3]
PI = os.environ.get("PI_MATRIX_PI_BIN") or "pi"
REAL_HOME = pathlib.Path(pwd.getpwuid(os.getuid()).pw_dir)  # the passwd home: independent of $HOME
AGENT = pathlib.Path(os.environ.get("PI_AGENT_DIR") or str(REAL_HOME / ".pi/agent"))
os.environ["PI_CODING_AGENT_DIR"] = str(AGENT)
SANDBOX_ENV, NONCE_ENV, NONCE_FILE_ENV = "PI_MATRIX_SANDBOX_UPPER", "PI_MATRIX_SANDBOX_NONCE", "PI_MATRIX_SANDBOX_NONCE_FILE"
CONFIG_FILES = ("settings.json", "auth.json", "models.json", "mcp.json", "trust.json")
CWD = os.environ.get("PI_MATRIX_CWD") or str(REPO)
HELPERS = pathlib.Path(__file__).resolve().parent / "helpers"
STARTUP_HELPER = os.environ.get("PI_MATRIX_STARTUP_HELPER") or str(HELPERS / "pi_startup.mjs")
SKIP_CODES = {"operator_attended", "hardware_not_present", "topology_unsupported", "feature_disabled_by_config", "artifact_not_yet_built"}
EXPECT_VERSION = os.environ.get("PI_EXPECT_VERSION", "1.8.0")
VERDICTS = {"PASS", "FAIL", "BLOCKED_QUOTA", "BLIND"}
EVIDENCE_ROOT = REPO / "docs/qa/pi_live"


def sha(b):
    return hashlib.sha256(b).hexdigest()


def run(args, timeout=90, cwd=None, env=None):
    t = time.time()
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout, cwd=cwd or CWD, env=env)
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
    # "<source> (filtered)" (package-manager-cli.js formatPackage), so that decoration is removed
    return [re.sub(r" \(filtered\)$", "", l.strip()) for l in out.splitlines() if l.startswith("  ") and not l.startswith("    ")]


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


def pi_version_text():
    r = run([PI, "--version"])
    m = re.search(r"\d+\.\d+\.\d+", r["out"] + r["err"])
    return (m.group(0) if m else None), r


def pi_package_dir():
    if os.environ.get("PI_PACKAGE_DIR"):
        return os.environ["PI_PACKAGE_DIR"]
    v, _ = pi_version_text()
    if not v:
        return None
    d = REAL_HOME / ".pi/agent/install/releases" / v / "node_modules/@earendil-works/pi-coding-agent"
    return str(d) if d.exists() else None


def pkg_json(root):
    try:
        return json.loads((pathlib.Path(root) / "package.json").read_text())
    except Exception:
        return None


# ---------------------------------------------------------------- identity (finding G)
_IDENTITY = None


def tree_digest(root, rels):
    h, n = hashlib.sha256(), 0
    root = pathlib.Path(root)
    files = []
    for rel in rels:
        p = root / rel
        if p.is_file():
            files.append(p)
        elif p.is_dir():
            files += [x for x in p.rglob("*") if x.is_file()]
    for f in sorted(files, key=lambda x: str(x.relative_to(root))):
        h.update(str(f.relative_to(root)).encode() + b"\0" + hashlib.sha256(f.read_bytes()).hexdigest().encode() + b"\n"); n += 1
    return h.hexdigest(), n


def identity(argv):
    global _IDENTITY
    if _IDENTITY is not None:
        return _IDENTITY
    v, _ = pi_version_text()
    pk = pi_package_dir()
    pj = pkg_json(pk) if pk else None
    dg, nf = tree_digest(pk, ("package.json", "dist")) if pk else (None, 0)
    head = run(["git", "-C", str(REPO), "rev-parse", "HEAD"], timeout=30)
    dirty = run(["git", "-C", str(REPO), "status", "--porcelain", "--", "tests/agents/pi"], timeout=30)
    code = [pathlib.Path(__file__).resolve()] + sorted(HELPERS.glob("*.mjs")) + [pathlib.Path(STARTUP_HELPER).resolve()]
    env = {k: ("<redacted>" if re.search(r"KEY|TOKEN|SECRET|PASS", k) else v_) for k, v_ in sorted(os.environ.items()) if k.startswith("PI_")}
    _IDENTITY = {"pi_version": v, "pi_bin": shutil.which(PI) or PI, "pi_package_dir": pk, "pi_package_version": (pj or {}).get("version"),
                 "pi_package_digest_sha256": dg, "pi_package_digest_files": nf,
                 "harness_git_head": head["out"].strip() or None, "harness_dirty": bool(dirty["out"].strip()) if dirty["rc"] == 0 else None,
                 "harness_code_sha256": {str(p.name): sha(p.read_bytes()) for p in code if p.is_file()},
                 "startup_helper": STARTUP_HELPER, "helper_overridden": bool(os.environ.get("PI_MATRIX_STARTUP_HELPER")),
                 "argv": list(argv), "pi_env": env}
    return _IDENTITY


# ---------------------------------------------------------------- pi's startup evaluation (one source)
_STARTUP = {}


def startup(cwd, agent_dir):
    """pi's own startup decisions for (cwd, agent dir); None = pi could not be evaluated. Cached per key."""
    key = (str(cwd), str(agent_dir))
    if key in _STARTUP:
        return _STARTUP[key]
    pk = pi_package_dir()
    out = None
    if pk:
        env = dict(os.environ, PI_CODING_AGENT_DIR=str(agent_dir))
        r = run(["node", STARTUP_HELPER, pk, str(cwd), str(agent_dir)], timeout=180, cwd=str(cwd), env=env)
        try:
            out = json.loads(r["out"].strip().splitlines()[-1])
        except Exception:
            out = None
    _STARTUP[key] = out
    return out


def pi_decide(cmd, *args, timeout=120):
    pk = pi_package_dir()
    if not pk:
        return None
    r = run(["node", str(HELPERS / "pi_decide.mjs"), cmd, pk, *map(str, args)], timeout=timeout)
    try:
        return json.loads(r["out"].strip().splitlines()[-1])
    except Exception:
        return None


# ---------------------------------------------------------------- tests
def t_p01():
    v, r = pi_version_text()
    txt = (r["out"] or r["err"]).strip()
    if not txt:
        return res("BLIND", "pi --version produced no output; instrument cannot see", {"rc": r["rc"]})
    if not v:
        return res("FAIL", "no semver in output", {"version_text": txt[:80]})
    pk = pi_package_dir()
    pv = (pkg_json(pk) or {}).get("version") if pk else None
    obs = {"version": v, "expected": EXPECT_VERSION, "package_dir": pk, "package_version": pv}
    if pv is None:
        return res("BLIND", "pi's package dir or its package.json is not readable; the startup evaluation has no source", obs)
    if pv != v:
        return res("FAIL", "the pi binary reports %s but the package the harness evaluates is %s" % (v, pv), obs)
    return res("PASS" if v == EXPECT_VERSION else "FAIL", "version %s expected %s (binary and package agree)" % (v, EXPECT_VERSION), obs, command=r["cmd"])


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


def _write_skill(base, name, fm):
    d = pathlib.Path(base) / name; d.mkdir(parents=True)
    (d / "SKILL.md").write_text(fm + "body\n")


def _agent(base, name, settings=None, trust=None, models=None):
    d = pathlib.Path(base) / ("ag_" + name); d.mkdir(parents=True)
    for fn, v in (("settings.json", settings), ("trust.json", trust), ("models.json", models)):
        if v is not None:
            (d / fn).write_text(json.dumps(v))
    return d


def t_p04():
    # skill diagnostics from pi's startup path (resources load with extensions, as pi starts). One needle per trust branch.
    with tempfile.TemporaryDirectory(prefix="pi_p04_needle_") as nd:
        nd = pathlib.Path(nd)
        bad = nd / "bad"; _write_skill(bad, "bad_name", "---\nname: bad name!\ndescription: x\n---\n"); _write_skill(bad, "nodesc", "---\nname: nodesc\n---\n")
        proj = nd / "proj"; _write_skill(proj / ".pi/skills", "projbad", "---\nname: projbad\n---\n")
        P = str(proj.resolve())
        ags = {"invalid_extra_skills": _agent(nd, "x", settings={"skills": [str(bad)]}, trust={}),
               "untrusted_project_skills": _agent(nd, "u", trust={}),
               "trusted_project_skills": _agent(nd, "t", trust={P: True}),
               "defaultProjectTrust_always": _agent(nd, "always", settings={"defaultProjectTrust": "always"}),
               "defaultProjectTrust_never": _agent(nd, "never", settings={"defaultProjectTrust": "never"})}
        n = {k: startup(proj, a) for k, a in ags.items()}
    c = {k: (None if v is None else len(v["skill_diagnostics"])) for k, v in n.items()}
    want_ok = (c["invalid_extra_skills"] is not None and c["invalid_extra_skills"] >= 2 and c["untrusted_project_skills"] == 0
               and c["trusted_project_skills"] is not None and c["trusted_project_skills"] >= 1
               and c["defaultProjectTrust_always"] is not None and c["defaultProjectTrust_always"] >= 1 and c["defaultProjectTrust_never"] == 0)
    if not want_ok:
        return res("BLIND", "needles failed on pi's startup path (want >=2, 0, >=1, >=1, 0)", {"needles": c})
    s = startup(CWD, AGENT)
    if s is None:
        return res("BLIND", "pi's startup path produced no result for cwd", {"needles": c})
    d = s["skill_diagnostics"]
    coll = sorted({x["collision"]["name"] for x in d if x.get("collision")})
    obs = {"cwd": CWD, "project_trusted": s["trusted"], "defaultProjectTrust": s.get("defaultProjectTrust"), "mode": s.get("mode"),
           "skills_loaded": s["skills"], "diagnostic_count": len(d), "collision_names": coll, "paths": sorted({str(x.get("path")) for x in d})[:20], "needles": c}
    if d:
        return res("FAIL", "%d skill diagnostics on pi's real startup path at this cwd (project trusted=%s, %d collisions)" % (len(d), s["trusted"], len(coll)), obs)
    return res("PASS", "0 skill diagnostics on pi's real startup path (project trusted=%s)" % s["trusted"], obs)


EXPECTED_CASE_NAMES = ["a/self", "b/submodule", "c/missing", "d/not-self-no-git", "d2/not-self-lone-file", "e/legacy", "e2/preference", "f/veto", "g/not-self-subdir", "h/copies-in-step", "i/self-with-broken-git-probe"]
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
    names = [n.rstrip(":") for n in re.findall(r"^PASS (\S+?):?(?: |$)", txt, re.M)]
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


MATRIX_API, MATRIX_PATH = "anthropic-messages", "/v1/messages"
PROVIDER_MAP = "tests/agents/pi/pi_matrix_provider_map.json"
MATRIX_RECENT_K = 3


def model_needles():
    """Needles on pi's startup-model path: saved default (findInitialModel) and an enabledModels scope that overrides it."""
    models = {"providers": {"needle-p": {"baseUrl": "http://127.0.0.1:9/needle", "api": MATRIX_API, "apiKey": "needle-not-a-credential",
              "models": [{"id": "n1"}, {"id": "n2", "baseUrl": "http://127.0.0.1:9/override", "api": "openai-completions"}]}}}
    with tempfile.TemporaryDirectory(prefix="pi_p07_needle_") as nd:
        proj = pathlib.Path(nd) / "proj"; proj.mkdir()
        sv = startup(proj, _agent(nd, "saved", settings={"defaultProvider": "needle-p", "defaultModel": "n1"}, models=models))
        sc = startup(proj, _agent(nd, "scoped", settings={"defaultProvider": "needle-p", "defaultModel": "n1", "enabledModels": ["needle-p/n2"]}, models=models))
    pick = lambda s: s and (s["model"]["provider"], s["model"]["id"], s["model"]["baseUrl"], s["model"]["api"], s["model"]["via"])
    got = {"saved_default": pick(sv), "scope_overrides_default": pick(sc)}
    ok = (got["saved_default"] == ("needle-p", "n1", "http://127.0.0.1:9/needle", MATRIX_API, "findInitialModel:saved-default")
          and got["scope_overrides_default"] == ("needle-p", "n2", "http://127.0.0.1:9/override", "openai-completions", "scoped:first"))
    return ok, got


def load_provider_map():
    """(map, error). The map is the operator's trust-boundary declaration; anything but {"map": {str: str}} is malformed."""
    if not tracked_clean(PROVIDER_MAP):
        return None, "not git-tracked or modified"
    try:
        doc = json.loads((REPO / PROVIDER_MAP).read_text())
    except Exception as e:
        return None, "malformed: not JSON (%s)" % type(e).__name__
    m = doc.get("map") if isinstance(doc, dict) else None
    if not isinstance(m, dict) or not all(isinstance(k, str) and isinstance(v, str) for k, v in m.items()):
        return None, "malformed: \"map\" must be an object of provider-name strings"
    return m, None


def t_p07():
    # the model pi STARTS with (finding C), not the configured default
    s = startup(CWD, AGENT)
    if s is None:
        return res("BLIND", "pi's startup path produced no result")
    m = s["model"]
    prov, model = m["provider"], m["id"]
    obs = {"startup_model": "%s/%s" % (prov, model), "via": m["via"], "configured_default": m["configured"], "enabled_models": m["enabled_models"],
           "has_configured_auth": m["has_configured_auth"], "project_trusted": s["trusted"]}
    if not model:
        return res("FAIL", "pi starts with no model", obs)
    ident = ("%s/%s" % (prov, model)).lower()
    if "fable" in ident:
        return res("FAIL", "pi starts with the forbidden fable tier (§11.4.231)", obs)
    if ":free" in ident or "nemotron" in ident or "/free" in ident:
        return res("FAIL", "pi starts with a free/nemotron model; plan Task 1.4 forbids it", obs)
    if not m["has_configured_auth"]:
        return res("FAIL", "pi starts with %s but has no configured auth for provider %s" % (ident, prov), obs)
    ok, needles = model_needles()
    obs["model_needles"] = needles
    if not ok:
        return res("BLIND", "needles failed on pi's startup-model path", obs)
    obs["pi_route"] = {"provider": prov, "baseUrl": m["baseUrl"], "api": m["api"]}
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
    sonnet_pass = [x for x in passed if "sonnet" in x.lower()]
    obs.update(matrix=str(mj.relative_to(REPO)), matrix_sha256=want_sha, matrices_considered=[str(q.relative_to(REPO)) for q, _, _ in runs],
               validated_pass_models=passed, strongest_validated=best)
    if m["api"] != MATRIX_API or not m["baseUrl"]:
        return res("FAIL", "pi sends %s over api %s to %s; the matrix validates only %s" % (ident, m["api"], m["baseUrl"], MATRIX_API), obs)
    want_url = m["baseUrl"].rstrip("/") + MATRIX_PATH
    pmap, perr = load_provider_map()
    if pmap is None:
        return res("BLIND", "provider map %s %s" % (PROVIDER_MAP, perr), obs)
    mprov = pmap.get(prov)
    obs.update(route_url=want_url, matrix_provider=mprov)
    if not mprov:
        return res("FAIL", "unproven: no operator declaration for provider %s in %s (which account backs a pi provider is an operator statement, not decidable from pi's code)" % (prov, PROVIDER_MAP), obs)

    def same(r):
        return r.get("provider") == mprov and r.get("model") == model and r.get("url") == want_url
    if not [r for r in recs if same(r) and r.get("verdict") == "PASS"]:
        return res("FAIL", "no validated PASS record for %s on pi's route (%s, %s)" % (model, mprov, want_url), obs)
    flaky = [str(q.relative_to(REPO)) for q, _, rr in runs for r in rr if same(r) and r.get("verdict") != "PASS"]
    if flaky:
        return res("FAIL", "validated PASS is not stable: non-PASS records for the same model+route in recent runs %s" % flaky, obs)
    dm = model.lower()
    if "sonnet" in dm:
        return res("PASS", "pi starts with a Sonnet validated PASS on its route in the verified matrix", obs)
    if sonnet_pass:
        return res("FAIL", "a validated Sonnet exists (%s) but pi starts with %s (Sonnet-default policy)" % (sonnet_pass, model), obs)
    if dm != best.lower():
        return res("FAIL", "pi's startup model is validated but not the strongest validated model (%s)" % best, obs)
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
    return res("PASS", "pi starts with the strongest validated model on its route with a recorded policy citing the verified matrix: %s" % pol["reason"][:80], obs)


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


def _real(p):
    return os.path.realpath(str(p))


def t_p11():
    # extension load from pi's load result (finding P: no stderr text); needle on the SAME path: one good, one broken extension
    with tempfile.TemporaryDirectory(prefix="pi_p11_needle_") as nd:
        ag = _agent(nd, "ext"); (ag / "extensions").mkdir()
        (ag / "extensions/good.js").write_text("export default function (pi) {}\n")
        (ag / "extensions/broken.ts").write_text("this is not valid typescript ((( ;\n")
        proj = pathlib.Path(nd) / "proj"; proj.mkdir()
        sn = startup(proj, ag)
        good, broken = _real(ag / "extensions/good.js"), _real(ag / "extensions/broken.ts")
    nl = sn and {"good_loaded": any(_real(e["path"]) == good for e in sn["extensions_loaded"]),
                 "broken_reported": any(_real(x["path"]) == broken for x in sn["extension_errors"])}
    if not nl or not all(nl.values()):
        return res("BLIND", "needle: pi's load result did not show a good extension loaded and a broken one reported", {"needles": nl})
    s = startup(CWD, AGENT)
    if s is None:
        return res("BLIND", "pi's startup path produced no result", {"needles": nl})
    loaded = {_real(e["path"]) for e in s["extensions_loaded"]}
    errored = {_real(x["path"]) for x in s["extension_errors"]}
    want = {"pi-constitution.ts": "plugins/pi-constitution/pi-constitution.ts", "pi-jev-gate.ts": "plugins/pi-jev-gate/pi-jev-gate.ts"}
    my_common, obs, bad_list = git_common(REPO), {"needles": nl}, []
    for name, rel in want.items():
        p = AGENT / "extensions" / name
        real = p.resolve() if p.exists() else None
        same_repo = bool(real) and git_common(real.parent) == my_common
        same_content = bool(real) and real.is_file() and sha(real.read_bytes()) == sha((REPO / rel).read_bytes())
        okpath = bool(real) and str(real).endswith(rel) and same_repo and same_content
        is_loaded = bool(real) and str(real) in loaded
        is_err = bool(real) and str(real) in errored
        obs[name] = {"present": p.exists(), "same_repo_checkout": same_repo, "content_equals_repo_file": same_content, "loaded": is_loaded, "load_error": is_err}
        if not (okpath and is_loaded and not is_err):
            bad_list.append(name)
    return res("FAIL" if bad_list else "PASS", "extension problem: %s" % bad_list if bad_list else "both extension links resolve into a checkout of this repo with identical content and pi's startup loaded each without error", obs)


def mcp_resolve(ad, cwd, flag, agent_dir=None):
    """The adapter's own resolution + trust gate (helpers/mcp_resolve.mjs) on the adapter install `ad` pi loaded."""
    pk = pi_package_dir()
    if not pk:
        return None
    env = dict(os.environ, PI_CODING_AGENT_DIR=str(agent_dir or AGENT))
    r = run(["node", str(HELPERS / "mcp_resolve.mjs"), str(ad), str(cwd), pk, "true" if flag else "false"], timeout=60, env=env)
    try:
        return json.loads(r["out"].strip().splitlines()[-1])
    except Exception:
        return None


EXPECT_ADAPTER = os.environ.get("PI_EXPECT_ADAPTER_VERSION", "7.0.1")
ADAPTER_NAME = "pi-mcp-adapter"


def t_p12():
    # which MCP implementation pi LOADS (finding D): the loaded extensions of pi's startup, not resolve() enablement
    s = startup(CWD, AGENT)
    if s is None:
        return res("BLIND", "pi's startup path produced no result")
    if "mcp" not in s["builtins"]:
        return res("BLIND", "needle: pi's built-in extension list shows no mcp entry (instrument cannot see built-ins)", {"builtins": s["builtins"]})
    flag = s.get("mcp_enabled_flag")
    if not isinstance(flag, bool):
        return res("BLIND", "the MCP-enable flag could not be read on pi's extension API object", {"mcp_enabled_flag": flag})
    ads = [e for e in s["extensions_loaded"] if e.get("packageName") == ADAPTER_NAME]
    roots = sorted({e["packageRoot"] for e in ads if e.get("packageRoot")})
    errs = [x for x in s["extension_errors"] if ("/%s/" % ADAPTER_NAME) in x["path"]]
    obs = {"cwd": CWD, "project_trusted": s["trusted"], "adapter_roots_loaded": roots, "adapter_load_errors": errs, "mcp_enabled_flag": flag}
    if errs:
        return res("FAIL", "pi failed to load %s: %s" % (ADAPTER_NAME, errs[0]["error"][:120]), obs)
    if not roots:
        return res("BLIND", "pi loaded no %s; only builtin:mcp could serve and its server config path is not modelled (no PASS without it)" % ADAPTER_NAME, obs)
    if len(roots) > 1:
        return res("BLIND", "pi loaded more than one %s install: %s" % (ADAPTER_NAME, roots), obs)
    ad = roots[0]
    av = next(e["packageVersion"] for e in ads if e["packageRoot"] == ad)
    obs.update(adapter_root=ad, adapter_version=av, serves=ADAPTER_NAME)
    if av != EXPECT_ADAPTER:
        return res("FAIL", "the %s install pi loads is %s, not the pinned %s: re-verify the trust semantics before trusting this test" % (ADAPTER_NAME, av, EXPECT_ADAPTER), obs)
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
            r_ = mcp_resolve(ad, pr, flag, d)
            got[k] = (r_ or {"servers": {}})["servers"].get("needle-srv")
    want = {"trusted_allow": None, "trusted_default": "approval-required", "untrusted": "untrusted", "default_trusted_allow": None, "default_trusted_default": "approval-required"}
    needles = {k: (None if v is None else v["blocked"]) if v else "absent" for k, v in got.items()}
    obs["needles"] = needles
    if needles != want:
        return res("BLIND", "needles failed on the adapter trust path (got %s want %s)" % (needles, want), obs)
    mr = mcp_resolve(ad, CWD, flag)
    if mr is None:
        return res("BLIND", "adapter resolver failed for cwd", obs)
    sv = mr["servers"]
    obs.update(defaultProjectTrust=mr.get("defaultProjectTrust"), mode=mr.get("mode"), resolved=sv)
    if not sv:
        return res("FAIL", "resolver returned zero servers", obs)
    bad = {n_: ("absent" if n_ not in sv else ("blocked:%s" % sv[n_]["blocked"] if sv[n_]["blocked"] else "disabled")) for n_ in ("jev", "codegraph") if n_ not in sv or sv[n_]["disabled"] or sv[n_]["blocked"]}
    obs["not_usable"] = bad
    return res("FAIL" if bad else "PASS", "jev/codegraph not usable via pi-mcp-adapter (trust gate applied) at cwd: %s" % bad if bad else "pi loads %s %s; jev and codegraph resolved enabled and unblocked for cwd" % (ADAPTER_NAME, av), obs)


NEEDLE_PKG = "pi-matrix-needle-ext"


def _needle_pkg(base, throws):
    d = pathlib.Path(base) / ("pkg_throw" if throws else "pkg_ok"); d.mkdir()
    (d / "package.json").write_text(json.dumps({"name": NEEDLE_PKG, "version": "0.0.1", "type": "module", "pi": {"extensions": ["./index.js"]}}))
    (d / "index.js").write_text("throw new Error('needle load error');\n" if throws else "export default function (pi) {}\n")
    return d


def _pkg_agent(base, name, pkgdir, entry):
    ag = _agent(base, name, settings={"packages": [entry]})
    link = ag / "npm/node_modules" / NEEDLE_PKG; link.parent.mkdir(parents=True); link.symlink_to(pkgdir)
    return ag


def t_p13():
    grp = [x["pkg"] for x in required_rows() if x["group"] == "working-indicator"]
    if not grp:
        return res("BLIND", "working-indicator group not parsed")
    names = {g[len("npm:"):] if g.startswith("npm:") else g for g in grp}
    # needles on the SAME startup path (finding D: LOADED, not resolved): unfiltered loads, exclude-all loads 0, a throwing copy errors
    with tempfile.TemporaryDirectory(prefix="pi_p13_needle_") as nd:
        nd = pathlib.Path(nd); proj = nd / "proj"; proj.mkdir()
        ok, th = _needle_pkg(nd, False), _needle_pkg(nd, True)
        src = "npm:" + NEEDLE_PKG
        rs = {"unfiltered": startup(proj, _pkg_agent(nd, "unf", ok, src)),
              "exclude_all": startup(proj, _pkg_agent(nd, "excl", ok, {"source": src, "extensions": ["*", "!*"]})),
              "throwing": startup(proj, _pkg_agent(nd, "throw", th, src))}
    cnt = lambda s: None if s is None else sum(1 for e in s["extensions_loaded"] if e.get("packageName") == NEEDLE_PKG)
    errc = lambda s: None if s is None else sum(1 for x in s["extension_errors"] if ("/%s/" % NEEDLE_PKG) in x["path"] or "pkg_throw" in x["path"])
    n = {"unfiltered_loaded": cnt(rs["unfiltered"]), "exclude_all_loaded": cnt(rs["exclude_all"]), "throwing_errors": errc(rs["throwing"])}
    if n["unfiltered_loaded"] is None or n["unfiltered_loaded"] < 1 or n["exclude_all_loaded"] != 0 or not n["throwing_errors"]:
        return res("BLIND", "needles failed on pi's startup load path (unfiltered>=1, exclude-all=0, throwing>=1 error): %s" % n, {"needles": n})
    s = startup(CWD, AGENT)
    if s is None:
        return res("BLIND", "pi's startup path produced no result", {"needles": n})
    active = sorted({e["packageName"] for e in s["extensions_loaded"] if e.get("packageName") in names})
    errs = [x for x in s["extension_errors"] if any(("/node_modules/%s/" % nm) in x["path"] for nm in names)]
    obs = {"group": grp, "cwd": CWD, "project_trusted": s["trusted"], "loaded_remedies": active, "remedy_load_errors": errs, "needles": n}
    if errs:
        return res("FAIL", "pi failed to load a spinner remedy (§11.4.304): %s" % errs[0]["error"][:120], obs)
    return res("PASS" if active else "FAIL", "spinner remedy (§11.4.304) loaded by pi's startup: %s" % active if active else "no spinner remedy of %s is loaded by pi's startup" % grp, obs)


TESTS = [("P01", t_p01), ("P02", t_p02), ("P03", t_p03), ("P04", t_p04), ("P05", t_p05), ("P05D", t_p05d), ("P06", t_p06),
         ("P07", t_p07), ("P08", t_p08), ("P09", t_p09), ("P10", t_p10), ("P11", t_p11), ("P12", t_p12), ("P13", t_p13)]


# ---------------------------------------------------------------- write boundary (findings A, B)
def _anc_or_eq(a, b):
    """a == b or a is an ancestor of b (both resolved pathlib paths)."""
    return a == b or a in b.parents


def check_out(path):
    """(resolved_out, refusal_reason). Runs BEFORE anything is created; symlinks and .. are resolved."""
    out = pathlib.Path(os.path.realpath(os.path.abspath(path)))
    home = pathlib.Path(os.path.realpath(REAL_HOME))
    protected = [pathlib.Path(os.path.realpath(p)) for p in (REAL_HOME / ".pi", REAL_HOME / ".config", AGENT)]
    repo = pathlib.Path(os.path.realpath(REPO))
    ev = pathlib.Path(os.path.realpath(EVIDENCE_ROOT))
    home_dirs = [pathlib.Path(os.path.realpath(p)) for p in (REAL_HOME / ".pi", REAL_HOME / ".config")]
    roots = [r for r in (ev, pathlib.Path(os.path.realpath(tempfile.gettempdir())))
             if not _anc_or_eq(r, home) and not any(_anc_or_eq(r, p) for p in home_dirs)]
    if _anc_or_eq(out, home):
        return out, "--out %s is the home directory or an ancestor of it" % out
    for p in protected:
        if _anc_or_eq(out, p) or _anc_or_eq(p, out):
            return out, "--out %s is, contains or is inside %s" % (out, p)
    if _anc_or_eq(out, repo):
        return out, "--out %s is the repository or an ancestor of it" % out
    if repo in out.parents and not ev in out.parents:
        return out, "--out %s is inside the repository but not under %s" % (out, ev)
    if not any(r in out.parents for r in roots):
        return out, "--out %s is not a strict descendant of an allowed root %s" % (out, [str(r) for r in roots])
    return out, None


def _unesc(s):
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), s)


def sandbox_proof():
    """Inner proof that THIS process runs in the namespace the outer built. Nothing here trusts an environment variable alone."""
    upper, nonce, nname = (os.environ.get(k) for k in (SANDBOX_ENV, NONCE_ENV, NONCE_FILE_ENV))
    if not (upper and nonce and nname):
        return {"ok": False, "problems": ["sandbox environment incomplete"]}
    probs, home_mount, root_mount = [], None, None
    try:
        for line in open("/proc/self/mountinfo").read().splitlines():
            f = line.split(" ")
            sep = f.index("-")
            mp, mopts, fstype, sopts = _unesc(f[4]), f[5].split(","), f[sep + 1], f[sep + 3].split(",")
            if mp == str(REAL_HOME):
                home_mount = (fstype, sopts)
            if mp == "/":
                root_mount = mopts
    except Exception as e:
        return {"ok": False, "problems": ["mountinfo unreadable: %s" % type(e).__name__]}
    ups = [o[len("upperdir="):] for o in (home_mount[1] if home_mount else []) if o.startswith("upperdir=")]
    if not home_mount or home_mount[0] != "overlay" or not any(u in (upper, "/oldroot" + upper) for u in ups):
        probs.append("no overlay with the outer's upper dir on %s" % REAL_HOME)
    if not root_mount or "ro" not in root_mount:
        probs.append("root is not mounted read-only")
    try:
        if (REAL_HOME / nname).read_text() != nonce:
            probs.append("nonce mismatch")
    except Exception:
        probs.append("nonce not visible through the home overlay")
    try:
        ifs = sorted(l.split(":")[0].strip() for l in open("/proc/net/dev").read().splitlines()[2:] if ":" in l)
        if ifs != ["lo"]:
            probs.append("network namespace not private: %s" % ifs)
    except Exception:
        probs.append("/proc/net/dev unreadable")
    return {"ok": not probs, "problems": probs, "upper": upper, "home_overlay": bool(home_mount and home_mount[0] == "overlay")}


def stat_only(path):
    try:
        st = os.stat(path)
        return {"size": st.st_size, "mtime_ns": st.st_mtime_ns, "ctime_ns": st.st_ctime_ns, "ino": st.st_ino}
    except FileNotFoundError:
        return None


def real_state():
    return {"config": {n: stat_only(AGENT / n) for n in CONFIG_FILES}, "failover_log": stat_only(AGENT / "provider-failover-debug.log")}


def upper_listing(upper, skip_names=()):
    rows = []
    for dp, dns, fns in os.walk(upper):
        for n in dns + fns:
            fp = os.path.join(dp, n); rel = os.path.relpath(fp, upper)
            if rel in skip_names:
                continue
            st = os.lstat(fp)
            kind = "dir" if os.path.isdir(fp) and not os.path.islink(fp) else ("whiteout" if (st.st_mode & 0o170000) == 0o020000 else "file")
            rows.append({"path": rel, "kind": kind, "size": st.st_size if kind == "file" else 0})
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
    out, why = check_out(a.out)
    if why:
        print("refused: %s; nothing created, bwrap not started" % why, file=sys.stderr); return 64
    if os.environ.get("PI_MATRIX_OUTER_DEPTH"):
        print("no sandbox: re-entered the outer without a namespace (a bwrap that does not build one)", file=sys.stderr); return 2
    bw = shutil.which("bwrap")
    if not bw:
        print("no sandbox: bubblewrap (bwrap) not found; nothing runs (exit 2)", file=sys.stderr); return 2
    prefix = "pi_matrix_sbx_"
    base = tempfile.mkdtemp(prefix=prefix)
    bp = pathlib.Path(os.path.realpath(base))
    if _anc_or_eq(pathlib.Path(os.path.realpath(REAL_HOME)), bp):
        os.rmdir(base); print("no sandbox: the temp dir %s is inside the home directory" % base, file=sys.stderr); return 2
    out.mkdir(parents=True, exist_ok=True)
    upper, work = os.path.join(base, "u"), os.path.join(base, "w")
    os.mkdir(upper); os.mkdir(work)
    nonce, nname = secrets.token_hex(16), ".pi_matrix_nonce_" + secrets.token_hex(6)
    pathlib.Path(upper, nname).write_text(nonce)
    home = str(REAL_HOME)
    try:
        before = real_state()
        cmd = [bw, "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp", "--unshare-net",
               "--overlay-src", home, "--overlay", upper, work, home, "--bind", str(out), str(out)]
        ag = pathlib.Path(os.path.realpath(AGENT))
        if not _anc_or_eq(pathlib.Path(os.path.realpath(home)), ag) and ag.is_dir():
            cmd += ["--bind", str(ag), str(ag)]  # a fixture agent dir outside home is the fixture under test
        cmd += ["--chdir", os.getcwd(), "--", sys.executable, "-I", os.path.abspath(__file__), *argv]
        env = dict(os.environ, TMPDIR="/tmp", PI_MATRIX_OUTER_DEPTH="1", **{SANDBOX_ENV: upper, NONCE_ENV: nonce, NONCE_FILE_ENV: nname})
        p = subprocess.run(cmd, env=env)
        after = real_state()
        writes = upper_listing(upper, skip_names=(nname,))
    finally:
        rm_sandbox(base, prefix)
    agent_rel = None
    if _anc_or_eq(REAL_HOME, AGENT.resolve()) and AGENT.resolve() != REAL_HOME:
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
    proof_ok = bool(summary and (summary.get("sandbox_proof") or {}).get("ok") is True)
    sandbox = {"mechanism": "bwrap: ro root, private /tmp and network, overlay on %s (upper removed after the run)" % REAL_HOME, "bwrap": bw,
               "inner_rc": p.returncode, "inner_proof_ok": proof_ok,
               "real_agent_config_unchanged_by_stat": real_unchanged, "real_agent_config_stat_before": before["config"],
               "failover_log_not_shrunk_by_stat": log_ok, "sandbox_writes": writes, "pi_wrote_agent_config_in_sandbox": pi_wrote_config}
    if summary is not None:
        summary["sandbox"] = sandbox
        body = json.dumps(summary, indent=2, sort_keys=True).encode()
        sp.write_bytes(body)
        (out / "summary.json.sha256").write_text(sha(body) + "  summary.json\n")
    print("sandbox: proof_ok=%s real_config_unchanged=%s log_not_shrunk=%s sandbox_writes=%d pi_wrote_agent_config=%s inner_rc=%s"
          % (proof_ok, real_unchanged, log_ok, len(writes), pi_wrote_config, p.returncode))
    if p.returncode == 64:
        return 64
    if summary is None or not proof_ok or not real_unchanged or not log_ok or pi_wrote_config or p.returncode not in (0, 1, 2, 3, 4):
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
    proof = sandbox_proof()
    if not proof["ok"]:
        print("no sandbox proof (%s); nothing runs (exit 2)" % "; ".join(proof["problems"]), file=sys.stderr); return 2
    out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
    ids = [i for i, _ in TESTS if not a.only or i in a.only]
    if not ids:
        return 3
    ident = identity(argv)
    per_iter = []
    for k in range(1, a.iterations + 1):
        if k > 1 and a.spacing:
            time.sleep(a.spacing)
        _STARTUP.clear()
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
                     pi_bin=PI, repo=str(REPO), identity=ident)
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
    final = {}
    for tid in ids:
        vs = [it[tid]["verdict"] for it in per_iter]
        final[tid] = (last[tid]["verdict"], last[tid]["reason"]) if det[tid]["identical"] else ("FAIL", "non-deterministic across %d iterations: verdicts %s" % (len(vs), vs))
    summary = {"tests": [{"id": t, "verdict": final[t][0], "reason": final[t][1], "last_iteration_verdict": last[t]["verdict"],
                          "evidence_sha256": sha((out / ("iter_%d" % a.iterations) / (t + ".json")).read_bytes())} for t in ids],
               "determinism": det, "iterations": a.iterations, "all_deterministic": all(v["identical"] for k, v in det.items() if not last[k]["verdict"].startswith("SKIP(")),
               "non_skip_tests_determinism_checked": sum(1 for k in det if not last[k]["verdict"].startswith("SKIP(")),
               "mode": "print (pi/adapter decisions evaluated non-interactively)", "identity": ident, "sandbox_proof": proof}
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
