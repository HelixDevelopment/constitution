#!/usr/bin/env python3
"""Pi LIVE deterministic test matrix, P01-P13.

Drives the REAL pi CLI and pi's OWN startup code on the REAL host. No model call is made. Tests that need a model call record
SKIP(operator_attended); they never stand in for it. Verdicts (closed set): PASS | FAIL | BLOCKED_QUOTA | SKIP(<reason>) | BLIND.
Every null/absence is control-needled (§11.4.273): a needle on the SAME path proves the instrument can see.

ONE source for every startup decision: helpers/pi_startup.mjs calls pi 1.8.0's own startup path (SettingsManager, trust,
createAgentSessionServices -> package resolve + extension LOAD + skills, the startup model, and the MCP-enable flag read on pi's
real extension API object). P04, P07, P11, P12 and P13 read that one evaluation, cached per (cwd, agent dir) within one
iteration and re-evaluated in every iteration; P12 hands the startup trust to the adapter helper and goes BLIND when the
helper does not echo it (one trust source). Two non-exported branches of pi's main.js are MIRRORED there (marked MIRROR): the
trust pre-value and the scoped-model choice. Known differences, not modelled: MIRROR 2 matches the saved default by provider
and id (pi uses modelsAreEqual from @earendil-works/pi-ai); main.js runMigrations(cwd); --model/--provider/--models CLI flags
(a plain `pi` start is modelled); session restore; interactive prompts (every decision is evaluated in PRINT mode);
builtin:mcp's own server config path (P12 is BLIND, never PASS, when only builtin:mcp could serve). A pi version other than the
pinned one invalidates the mirrors: P01 FAILs.
Helper results: every helper (pi_startup.mjs, pi_decide.mjs, mcp_resolve.mjs) is called with a fresh per-call tag in
PI_MATRIX_RESULT_TAG, writes its decision as ONE line `PI_MATRIX_RESULT <tag> <json>` and exits 0 at once. The harness accepts
exactly one such line from a helper that exited 0; other stdout lines (an extension printing before or at exit) are ignored.
Honest boundary: code running in the helper's own node process can read the tag and forge a line; the tag defeats stray
output, not a hostile extension.
PROVISIONAL (§11.4.290): helpers/pi_startup.mjs has never been executed against a real pi in this repository's evidence (the
only pi install on the host lives under ~/.pi, which the authoring session may not read). Every verdict that rests on it (the
startup model, extensions loaded rather than merely resolved, the MCP-enable flag) stays PROVISIONAL until the owed
operator-approved live window runs this harness against the real pi.
P07 TRUST BOUNDARY: which credential backs a pi provider cannot be decided from pi's code. tests/agents/pi/pi_matrix_provider_map.json
is the operator's declaration that pi provider X uses the account of matrix provider Y; a provider with no entry is FAIL
("unproven"); a WRONG entry gives a false PASS that no test here can detect.

Environment: PI_MATRIX_PI_BIN (pi binary), PI_EXPECT_VERSION (default 1.8.0), PI_AGENT_DIR (exported to pi as
PI_CODING_AGENT_DIR), PI_MATRIX_CWD (project cwd; default = this repo), PI_PACKAGE_DIR (pi's package dir; default
<home>/.pi/agent/install/releases/<ver>/...), PI_EXPECT_ADAPTER_VERSION (pi-mcp-adapter pin, default 7.0.1),
PI_MATRIX_STARTUP_HELPER and PI_MATRIX_MCP_HELPER (overrides of helpers/pi_startup.mjs and helpers/mcp_resolve.mjs; hermetic
tests only; recorded as helper_overridden / mcp_helper_overridden in the identity).
Every record and the summary carry an identity block: pi --version, pi binary path, package dir + version + a sha256 digest of
package.json and dist/, harness git HEAD + dirty flag + sha256 of the harness and helpers, argv, node path + version, and
environment NAMES: the provider-auth variables pi 1.8.0 reads that are set, the NODE_* variables that are set, and every
PI_* variable. A PI_* VALUE is recorded only for the path and mode variables on PI_ENV_VALUE_ALLOWLIST; every other PI_*
variable is recorded by name only (a credential-shaped name is never a reason to publish, nor its absence a reason to trust).

Write boundary: `--out` must be a strict descendant of <repo>/docs/qa/pi_live or of the temp root, never the home directory or
an ancestor of it, never equal to / inside / an ancestor of ~/.pi, ~/.config or the agent dir, never the repo or an ancestor of
it, and it must not exist or be an EMPTY real directory: a stale or foreign result is never re-used. All of this runs
BEFORE anything is created (exit 64); a temp root inside the home directory is refused first (exit 2).
Sandbox: the harness re-executes itself inside bubblewrap: read-only root, private /tmp, network, pid, ipc and uts namespaces,
a new session, the home directory a copy-on-write overlay whose upper dir is a fresh temp dir outside home, and an agent dir
outside home a second overlay. NOTHING is bound read-write: `--out` is not visible writable inside the namespace. The
inner process is selected by `--sandbox-inner <fd>`; it first sets its own parent-death signal (SIGKILL), then reads a run
message (a fresh HMAC key, a nonce, the upper dirs, the run id, the outer's ipc and uts namespace ids) from a private pipe fd,
closes it, PROVES the sandbox (/proc/self/mountinfo: our overlay on home and on the agent dir, a read-only root, every
reachable read-write mount on an allowlist, overlays included; /tmp a private read-write tmpfs; only `lo` in /proc/net/dev;
this process = pid 1 (bwrap --as-pid-1, so no other process in the namespace holds the channel); ipc and uts namespace ids
different from the outer's; the inner leads its own session; its parent-death signal is SIGKILL; the nonce visible through
each overlay), makes itself non-dumpable (children cannot open its stdout through /proc), runs the tests, and prints ONE
authenticated bundle line on its stdout; children run with their own pipes and stdin = /dev/null. The outer accepts the
bundle only when the HMAC, the run id, the nonce echo, the proof bound to this run's upper dirs, the timestamps inside this
run, the record digests (bound to the last iteration), every record's id, iteration and closed-set verdict, and the exit
status (inner exit == bundle rc == rc of its verdicts) all agree; it then writes the evidence itself with
O_NOFOLLOW|O_CREAT|O_EXCL under a directory fd it created before the run. A refused bundle writes only outer_refusal.json.
Process lifecycle: bwrap reports the sandboxed process's host pid on --info-fd; the outer checks it (our uid, pid 1 of a nested
pid namespace, a descendant of the bwrap it started, a command line carrying the inner flag, this run's message fd and this
harness) and pins it with a pidfd. On every exit path the outer survives (normal end, --timeout, SIGTERM, SIGHUP) it kills
that pid 1 through the pidfd (the kernel then kills every process of the namespace; §11.4.263: one checked pid > 1, never a
process group), reaps bwrap, and removes the sandbox base only once the inner is proven dead; when that cannot be proven the
base is left in place and the run is refused. A SIGKILL of the outer cannot be caught: bwrap --die-with-parent then kills
bwrap, and the inner dies by its own parent-death signal (bwrap's flag alone did not reach the inner on the measured host,
bubblewrap 0.11.1 with --as-pid-1; cause UNCONFIRMED); the base is then left behind (no reaper yet, owed).
The base is created under the REAL temp root (a symlinked TMPDIR is resolved first), so the guarded remover never refuses it.
The outer records the agent-dir config files by stat only (content never read; published as present/unchanged booleans) before
the run, after it and after its own writes, lists pi's sandbox writes without following symlinks, and removes the sandbox
without following symlinks.
Secrets: the harness never reads auth.json or models.json content and never hashes them; pi's own code reads them in the sandbox.
Exit codes: 0 no FAIL/BLIND, >=1 non-SKIP | 1 any FAIL (iterations differing count as FAIL) | 2 BLIND, sandbox missing,
unproven or refused, a timeout, a SIGTERM/SIGHUP to the outer, a changed agent-dir config, a shrunk failover log, pi writing
agent-dir config in the sandbox | 4 BLOCKED_QUOTA | 3 unknown/empty selection or all SKIP | 64 bad arguments (--iterations < 1,
a refused --out).
SKIP reasons use the §11.4.69 closed set; model-call tests use `operator_attended` (detail: needs_operator_approval).
"""
import argparse, base64, ctypes, datetime, hashlib, hmac, json, math, os, pathlib, pwd, re, secrets, select, shutil, signal, stat, subprocess, sys, tempfile, threading, time

REPO = pathlib.Path(__file__).resolve().parents[3]
PI = os.environ.get("PI_MATRIX_PI_BIN") or "pi"
REAL_HOME = pathlib.Path(pwd.getpwuid(os.getuid()).pw_dir)  # the passwd home: independent of $HOME
AGENT = pathlib.Path(os.environ.get("PI_AGENT_DIR") or str(REAL_HOME / ".pi/agent"))
os.environ["PI_CODING_AGENT_DIR"] = str(AGENT)
OUTER_DEPTH_ENV, INNER_FLAG, BUNDLE_TAG = "PI_MATRIX_OUTER_DEPTH", "--sandbox-inner", "PI_MATRIX_BUNDLE"
CONFIG_FILES = ("settings.json", "auth.json", "models.json", "mcp.json", "trust.json")
CWD = os.environ.get("PI_MATRIX_CWD") or str(REPO)
HELPERS = pathlib.Path(__file__).resolve().parent / "helpers"
STARTUP_HELPER = os.environ.get("PI_MATRIX_STARTUP_HELPER") or str(HELPERS / "pi_startup.mjs")
MCP_HELPER = os.environ.get("PI_MATRIX_MCP_HELPER") or str(HELPERS / "mcp_resolve.mjs")
SKIP_CODES = {"operator_attended", "hardware_not_present", "topology_unsupported", "feature_disabled_by_config", "artifact_not_yet_built"}
EXPECT_VERSION = os.environ.get("PI_EXPECT_VERSION", "1.8.0")
VERDICTS = {"PASS", "FAIL", "BLOCKED_QUOTA", "BLIND"}
EVIDENCE_ROOT = REPO / "docs/qa/pi_live"
# provider-auth environment variables listed by pi 1.8.0 (dist/cli/args.js help); names only are ever recorded
AUTH_ENV_NAMES = frozenset((
    "ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY ANTHROPIC_OAUTH_TOKEN ANT_LING_API_KEY OPENAI_API_KEY AZURE_OPENAI_API_KEY "
    "AZURE_OPENAI_BASE_URL AZURE_OPENAI_RESOURCE_NAME AZURE_OPENAI_API_VERSION AZURE_OPENAI_DEPLOYMENT_NAME_MAP DEEPSEEK_API_KEY "
    "NVIDIA_API_KEY GEMINI_API_KEY GROQ_API_KEY CEREBRAS_API_KEY XAI_API_KEY FIREWORKS_API_KEY TOGETHER_API_KEY BASETEN_API_KEY "
    "OPENROUTER_API_KEY AI_GATEWAY_API_KEY ZAI_API_KEY ZAI_CODING_CN_API_KEY MISTRAL_API_KEY MINIMAX_API_KEY MOONSHOT_API_KEY "
    "OPENCODE_API_KEY KIMI_API_KEY META_API_KEY CLOUDFLARE_API_KEY CLOUDFLARE_ACCOUNT_ID CLOUDFLARE_GATEWAY_ID "
    "QWEN_TOKEN_PLAN_TEAM_API_KEY QWEN_TOKEN_PLAN_TEAM_CN_API_KEY QWEN_TOKEN_PLAN_INDIVIDUAL_API_KEY "
    "QWEN_TOKEN_PLAN_INDIVIDUAL_CN_API_KEY XIAOMI_API_KEY XIAOMI_TOKEN_PLAN_CN_API_KEY XIAOMI_TOKEN_PLAN_AMS_API_KEY "
    "XIAOMI_TOKEN_PLAN_SGP_API_KEY AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_BEARER_TOKEN_BEDROCK AWS_REGION").split())
AUTH_ENV_RX = re.compile(r"API_KEY|_TOKEN|SECRET|ACCESS_KEY")


def sha(b):
    return hashlib.sha256(b).hexdigest()


def run(args, timeout=90, cwd=None, env=None):
    t = time.time()
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout, cwd=cwd or CWD, env=env, stdin=subprocess.DEVNULL)
        return {"cmd": " ".join(a if "KEY" not in a else "<redacted>" for a in args), "rc": p.returncode,
                "out": p.stdout, "err": p.stderr, "secs": round(time.time() - t, 2)}
    except FileNotFoundError:
        return {"cmd": " ".join(args), "rc": 127, "out": "", "err": "not found", "secs": 0}
    except subprocess.TimeoutExpired:
        return {"cmd": " ".join(args), "rc": 124, "out": "", "err": "timeout", "secs": timeout}


def git(*a):
    return run(["git", "-C", str(REPO), *a], timeout=30, env=dict(os.environ, GIT_OPTIONAL_LOCKS="0"))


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


# ---------------------------------------------------------------- identity: what produced each record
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


# PI_* variables whose VALUE is published: paths and modes only. Every other PI_* variable is recorded by NAME only, whatever
# its name looks like (a denylist of credential-shaped names would publish PI_AUTH, PI_BEARER, PI_COOKIE, ...).
PI_ENV_VALUE_ALLOWLIST = frozenset(("PI_AGENT_DIR", "PI_CODING_AGENT_DIR", "PI_PACKAGE_DIR", "PI_OFFLINE", "PI_EXPECT_VERSION",
                                    "PI_EXPECT_ADAPTER_VERSION", "PI_MATRIX_PI_BIN", "PI_MATRIX_CWD", "PI_MATRIX_STARTUP_HELPER",
                                    "PI_MATRIX_MCP_HELPER", "PI_MATRIX_OUTER_DEPTH"))


def pi_env():
    """PI_* environment: values of the allowlisted path/mode variables, names of every other one."""
    names = sorted(k for k in os.environ if k.startswith("PI_"))
    return {"values": {k: os.environ[k] for k in names if k in PI_ENV_VALUE_ALLOWLIST},
            "other_names_set": [k for k in names if k not in PI_ENV_VALUE_ALLOWLIST]}


def env_names():
    """Names (never values) of the environment inputs that can change a pi or helper decision."""
    return {"auth_env_names_set": sorted(k for k in os.environ if k in AUTH_ENV_NAMES or AUTH_ENV_RX.search(k)),
            "node_env_names_set": sorted(k for k in os.environ if k.startswith("NODE_"))}


def identity(argv):
    global _IDENTITY
    if _IDENTITY is not None:
        return _IDENTITY
    v, _ = pi_version_text()
    pk = pi_package_dir()
    pj = pkg_json(pk) if pk else None
    dg, nf = tree_digest(pk, ("package.json", "dist")) if pk else (None, 0)
    head = git("rev-parse", "HEAD")
    dirty = git("status", "--porcelain", "--", "tests/agents/pi")
    code = [pathlib.Path(__file__).resolve()] + sorted(HELPERS.glob("*.mjs")) + [pathlib.Path(STARTUP_HELPER).resolve(), pathlib.Path(MCP_HELPER).resolve()]
    env = pi_env()
    node = shutil.which("node")
    nv = run(["node", "--version"], timeout=30)
    _IDENTITY = {"pi_version": v, "pi_bin": shutil.which(PI) or PI, "pi_package_dir": pk, "pi_package_version": (pj or {}).get("version"),
                 "pi_package_digest_sha256": dg, "pi_package_digest_files": nf,
                 "harness_git_head": head["out"].strip() or None, "harness_dirty": bool(dirty["out"].strip()) if dirty["rc"] == 0 else None,
                 "harness_code_sha256": {str(p.name): sha(p.read_bytes()) for p in code if p.is_file()},
                 "startup_helper": STARTUP_HELPER, "helper_overridden": bool(os.environ.get("PI_MATRIX_STARTUP_HELPER")),
                 "mcp_helper": MCP_HELPER, "mcp_helper_overridden": bool(os.environ.get("PI_MATRIX_MCP_HELPER")),
                 "node": {"path": node, "realpath": os.path.realpath(node) if node else None, "version": nv["out"].strip() or None},
                 "argv": list(argv), "pi_env": env, **env_names()}
    return _IDENTITY


# ---------------------------------------------------------------- helper results: one tagged line, never the last line
RESULT_TAG_ENV, RESULT_PREFIX = "PI_MATRIX_RESULT_TAG", "PI_MATRIX_RESULT"


def tagged_result(r, tag):
    """The helper's decision: the ONE stdout line `PI_MATRIX_RESULT <tag> <json object>` of a helper that exited 0; None
    otherwise. Other lines (an extension printing before or after the result) never decide anything."""
    if r["rc"] != 0:
        return None
    want = "%s %s " % (RESULT_PREFIX, tag)
    hits = [l for l in r["out"].splitlines() if l.startswith(want)]
    if len(hits) != 1:
        return None
    try:
        d = json.loads(hits[0][len(want):])
    except ValueError:
        return None
    return d if isinstance(d, dict) else None


def helper_result(args, timeout, cwd=None, env=None):
    """Runs a node helper with a fresh per-call result tag in its environment and returns its tagged decision (or None)."""
    tag = secrets.token_hex(16)
    env = dict(os.environ if env is None else env, **{RESULT_TAG_ENV: tag})
    return tagged_result(run(args, timeout=timeout, cwd=cwd, env=env), tag)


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
        out = helper_result(["node", STARTUP_HELPER, pk, str(cwd), str(agent_dir)], timeout=180, cwd=str(cwd), env=env)
    _STARTUP[key] = out
    return out


def pi_decide(cmd, *args, timeout=120):
    pk = pi_package_dir()
    if not pk:
        return None
    return helper_result(["node", str(HELPERS / "pi_decide.mjs"), cmd, pk, *map(str, args)], timeout=timeout)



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
    # the model pi STARTS with, not the configured default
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
        return res("FAIL", "pi starts with the fable tier, which §11.4.231(A) excludes from the dispatch ladder", obs)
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
    # extension load from pi's load result (never from stderr text); needle on the SAME path: one good, one broken extension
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


def mcp_resolve(ad, cwd, flag, trusted, agent_dir=None):
    """The adapter's own resolution + trust gate (helpers/mcp_resolve.mjs) on the adapter install `ad` pi loaded, with the
    project trust pi's startup resolved (ONE trust source); the helper echoes the trust it applied."""
    env = dict(os.environ, PI_CODING_AGENT_DIR=str(agent_dir or AGENT))
    return helper_result(["node", MCP_HELPER, str(ad), str(cwd), "true" if flag else "false", "true" if trusted else "false"], timeout=60, env=env)


EXPECT_ADAPTER = os.environ.get("PI_EXPECT_ADAPTER_VERSION", "7.0.1")
ADAPTER_NAME = "pi-mcp-adapter"


def t_p12():
    # which MCP implementation pi LOADS: the loaded extensions of pi's startup, not resolve() enablement
    s = startup(CWD, AGENT)
    if s is None:
        return res("BLIND", "pi's startup path produced no result")
    if "mcp" not in s["builtins"]:
        return res("BLIND", "needle: pi's built-in extension list shows no mcp entry (instrument cannot see built-ins)", {"builtins": s["builtins"]})
    flag = s.get("mcp_enabled_flag")
    if not isinstance(flag, bool):
        return res("BLIND", "the MCP-enable flag could not be read on pi's extension API object", {"mcp_enabled_flag": flag})
    if not isinstance(s.get("trusted"), bool):
        return res("BLIND", "pi's startup produced no project-trust decision for the cwd", {"project_trusted": s.get("trusted")})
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
            st = startup(pr, d)
            tv = st and st.get("trusted")
            r_ = mcp_resolve(ad, pr, flag, tv, d) if isinstance(tv, bool) else None
            got[k] = "trust-echo-mismatch" if r_ and r_.get("trusted") is not tv else (r_ or {"servers": {}})["servers"].get("needle-srv")
    want = {"trusted_allow": None, "trusted_default": "approval-required", "untrusted": "untrusted", "default_trusted_allow": None, "default_trusted_default": "approval-required"}
    needles = {k: v if isinstance(v, str) else ((None if v is None else v["blocked"]) if v else "absent") for k, v in got.items()}
    obs["needles"] = needles
    if needles != want:
        return res("BLIND", "needles failed on the adapter trust path (got %s want %s)" % (needles, want), obs)
    mr = mcp_resolve(ad, CWD, flag, s["trusted"])
    if mr is None:
        return res("BLIND", "adapter resolver failed for cwd", obs)
    if mr.get("trusted") is not s["trusted"]:
        return res("BLIND", "the adapter resolver did not apply pi's startup trust (echo %r, startup %r)" % (mr.get("trusted"), s["trusted"]), obs)
    sv = mr["servers"]
    obs.update(defaultProjectTrust=s.get("defaultProjectTrust"), mode=mr.get("mode"), resolved=sv)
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
    # needles on the SAME startup path (LOADED, not merely resolved): unfiltered loads, exclude-all loads 0, a throwing copy errors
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



# ---------------------------------------------------------------- write boundary: where --out may be, and that it is fresh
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
    tmp = pathlib.Path(os.path.realpath(tempfile.gettempdir()))
    roots = [r for r in (ev, tmp) if not _anc_or_eq(r, home) and not any(_anc_or_eq(r, p) for p in home_dirs)]
    if _anc_or_eq(home, tmp) and tmp in roots:
        roots.remove(tmp)  # a temp root inside the home directory is never a write root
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


def out_fresh(out):
    """None when --out does not exist or is an empty real directory; else the refusal reason (a result is never re-used)."""
    try:
        st = os.lstat(out)
    except FileNotFoundError:
        return None
    if not stat.S_ISDIR(st.st_mode):
        return "--out %s exists and is not a directory" % out
    if os.listdir(out):
        return "--out %s exists and is not empty (a stale or foreign result is never re-used)" % out
    return None


def open_out(out):
    """Create --out (parents as needed), open it O_NOFOLLOW and prove the fd is the checked path (closes the check/use gap)."""
    out.parent.mkdir(parents=True, exist_ok=True)
    try:
        os.mkdir(out, 0o755)
    except FileExistsError:
        pass
    fd = os.open(out, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    if os.readlink("/proc/self/fd/%d" % fd) != str(out) or os.listdir(fd):
        os.close(fd)
        return None
    return fd


def _write_new(dir_fd, name, data):
    fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644, dir_fd=dir_fd)
    with os.fdopen(fd, "wb") as f:
        f.write(data)


def write_files(out_fd, files):
    """files: [(relative path with at most one directory level, bytes)]. Every create is O_EXCL|O_NOFOLLOW under out_fd."""
    subs = {}
    try:
        for rel, data in files:
            d, _, name = rel.rpartition("/")
            if d and d not in subs:
                os.mkdir(d, 0o755, dir_fd=out_fd)
                subs[d] = os.open(d, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=out_fd)
            _write_new(subs[d] if d else out_fd, name, data)
    finally:
        for fd in subs.values():
            os.close(fd)


def evidence_file(name, body):
    return [(name, body), (name + ".sha256", (sha(body) + "  " + name.rpartition("/")[2] + "\n").encode())]


# ---------------------------------------------------------------- sandbox: namespace, proof, channel
RW_ALLOWED = {"/dev": {"tmpfs"}, "/dev/pts": {"devpts"}, "/proc": {"proc"}, "/tmp": {"tmpfs"},
              **{"/dev/" + n: {"devtmpfs"} for n in ("null", "zero", "full", "random", "urandom", "tty")}}


def namespace_args(bw, upper, work, agent=None, upper2=None, work2=None):
    """The bwrap namespace. Nothing is bound read-write: home and an outside-home agent dir are copy-on-write overlays.
    --as-pid-1: the inner is pid 1, so no other process in the namespace holds the verdict channel (with bwrap's own init as
    pid 1, a child can open /proc/1/fd/1; measured 2026-12-08 with bubblewrap 0.11.1)."""
    home = str(REAL_HOME)
    cmd = [bw, "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp",
           "--unshare-net", "--unshare-pid", "--as-pid-1", "--unshare-ipc", "--unshare-uts", "--die-with-parent", "--new-session",
           "--overlay-src", home, "--overlay", upper, work, home]
    if agent:
        cmd += ["--overlay-src", agent, "--overlay", upper2, work2, agent]
    return cmd


def _unesc(s):
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), s)


def mounts():
    rows = {}
    for line in open("/proc/self/mountinfo").read().splitlines():
        f = line.split(" ")
        sep = f.index("-")
        rows[f[0]] = {"id": f[0], "mp": _unesc(f[4]), "mopts": f[5].split(","), "fstype": f[sep + 1], "sopts": f[sep + 3].split(",")}
    return rows


def visible_mount_id(mp):
    """The id of the mount a path resolves to in THIS namespace (a shadowed mount resolves to the mount above it)."""
    fd = os.open(mp, os.O_PATH | os.O_NOFOLLOW)
    try:
        for l in open("/proc/self/fdinfo/%d" % fd).read().splitlines():
            if l.startswith("mnt_id:"):
                return l.split()[1]
    finally:
        os.close(fd)
    return None


def ns_ids():
    """This process's ipc and uts namespace ids (readlink of /proc/self/ns/<name>); None when unreadable."""
    ids = {}
    for n in ("ipc", "uts"):
        try:
            ids[n] = os.readlink("/proc/self/ns/" + n)
        except OSError:
            ids[n] = None
    return ids


def set_parent_death_signal():
    """prctl(PR_SET_PDEATHSIG, SIGKILL): the inner dies when its parent (bwrap) dies, also when the outer was SIGKILLed and
    bwrap --die-with-parent ended bwrap (that flag alone did not reach the inner on the measured host)."""
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.prctl(1, int(signal.SIGKILL), 0, 0, 0) != 0:
        raise OSError(ctypes.get_errno(), "prctl(PR_SET_PDEATHSIG) failed")


def parent_death_signal():
    """prctl(PR_GET_PDEATHSIG): the signal this process gets when its parent dies (0 = none); None when unreadable."""
    libc = ctypes.CDLL(None, use_errno=True)
    v = ctypes.c_int(-1)
    if libc.prctl(2, ctypes.byref(v), 0, 0, 0) != 0:
        return None
    return v.value


def sandbox_proof(msg):
    """Inner proof that THIS process runs in the namespace the outer built for THIS run. Read-only."""
    upper, upper2, nonce, nname, agent = (msg.get(k) for k in ("upper", "upper_agent", "nonce", "nonce_name", "agent_overlay"))
    if not (isinstance(upper, str) and upper and isinstance(nonce, str) and nonce and isinstance(nname, str) and nname.startswith(".pi_matrix_nonce_")):
        return {"ok": False, "problems": ["sandbox message incomplete"], "upper": upper, "upper_agent": upper2}
    probs = []
    try:
        rows = mounts()
    except Exception as e:
        return {"ok": False, "problems": ["mountinfo unreadable: %s" % type(e).__name__], "upper": upper, "upper_agent": upper2}

    def visible(p):
        try:
            return rows.get(visible_mount_id(p))
        except OSError:
            return None

    def our_overlay(p, up):
        r = visible(p)
        ups = [o[len("upperdir="):] for o in (r["sopts"] if r else []) if o.startswith("upperdir=")]
        return (r if r and r["fstype"] == "overlay" and up and any(u in (up, "/oldroot" + up) for u in ups) else None)

    ours = []
    home_row = our_overlay(str(REAL_HOME), upper)
    if not home_row:
        probs.append("no overlay with the outer's upper dir on %s" % REAL_HOME)
    else:
        ours.append(home_row["id"])
    if agent:
        ag_row = our_overlay(agent, upper2)
        if not ag_row:
            probs.append("no overlay with the outer's agent upper dir on %s" % agent)
        else:
            ours.append(ag_row["id"])
    root_row = visible("/")
    if not root_row or "ro" not in root_row["mopts"]:
        probs.append("root is not mounted read-only")
    tmp_row = visible("/tmp")
    if not tmp_row or tmp_row["fstype"] != "tmpfs" or tmp_row["mp"] != "/tmp" or "rw" not in tmp_row["mopts"]:
        probs.append("/tmp is not a private tmpfs")
    for where in [str(REAL_HOME)] + ([agent] if agent else []):
        try:
            if pathlib.Path(where, nname).read_text() != nonce:
                probs.append("nonce mismatch at %s" % where)
        except Exception:
            probs.append("nonce not visible through the overlay at %s" % where)
    try:
        ifs = sorted(l.split(":")[0].strip() for l in open("/proc/net/dev").read().splitlines()[2:] if ":" in l)
        if ifs != ["lo"]:
            probs.append("network namespace not private: %s" % ifs)
    except Exception:
        probs.append("/proc/net/dev unreadable")
    if os.getpid() != 1:
        probs.append("pid namespace not private (this process is not pid 1)")
    outer_ns, mine = msg.get("outer_ns") or {}, ns_ids()
    for n in ("ipc", "uts"):
        if not outer_ns.get(n) or not mine.get(n) or outer_ns[n] == mine[n]:
            probs.append("%s namespace not private (outer %s, inner %s)" % (n, outer_ns.get(n), mine.get(n)))
    if os.getsid(0) != os.getpid():
        probs.append("not a new session (session id %s, pid %s)" % (os.getsid(0), os.getpid()))
    if parent_death_signal() != signal.SIGKILL:
        probs.append("parent-death signal is not SIGKILL")
    for r in sorted(rows.values(), key=lambda x: int(x["id"])):
        if "rw" not in r["mopts"] or r["id"] in ours:
            continue
        try:
            vid = visible_mount_id(r["mp"])
        except OSError as e:
            probs.append("read-write mount %s (%s) cannot be resolved: %s" % (r["mp"], r["fstype"], e.strerror)); continue
        if vid != r["id"]:
            continue  # shadowed by a mount above it: not reachable through its path in this namespace
        if r["fstype"] not in RW_ALLOWED.get(r["mp"], ()):
            probs.append("read-write mount not allowed: %s (%s)" % (r["mp"], r["fstype"]))
    return {"ok": not probs, "problems": probs, "upper": upper, "upper_agent": upper2}


def not_dumpable():
    """prctl(PR_SET_DUMPABLE, 0): no other process of this uid can open /proc/<inner>/fd/1 or ptrace the inner."""
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.prctl(4, 0, 0, 0, 0) != 0:
        raise OSError(ctypes.get_errno(), "prctl(PR_SET_DUMPABLE, 0) failed")


def emit_bundle(payload, key):
    body = json.dumps(payload, sort_keys=True).encode()
    sys.stdout.write("%s %s %s\n" % (BUNDLE_TAG, base64.b64encode(body).decode(), hmac.new(key, body, hashlib.sha256).hexdigest()))
    sys.stdout.flush()


def exit_code(vs):
    if not vs:
        return 3
    if "BLIND" in vs:
        return 2
    if "FAIL" in vs:
        return 1
    if "BLOCKED_QUOTA" in vs:
        return 4
    if all(v.startswith("SKIP(") for v in vs):
        return 3
    return 0


def verify_bundle(stdout, key, msg, inner_rc, t0, t1):
    """(payload, problems). Pure: decides whether the inner's stdout is THIS run's authentic, consistent result."""
    lines = (stdout or b"").decode("utf-8", "replace").splitlines()
    if len(lines) != 1 or not lines[0].startswith(BUNDLE_TAG + " "):
        return None, ["the inner channel must carry exactly one bundle line (got %d lines)" % len(lines)]
    parts = lines[0].split(" ")
    if len(parts) != 3:
        return None, ["malformed bundle line"]
    try:
        body = base64.b64decode(parts[1], validate=True)
    except Exception:
        return None, ["bundle is not base64"]
    if not hmac.compare_digest(hmac.new(key, body, hashlib.sha256).hexdigest(), parts[2]):
        return None, ["bundle authentication failed (not written by this run's inner)"]
    try:
        pl = json.loads(body)
    except Exception:
        return None, ["bundle payload is not JSON"]
    probs = []
    if pl.get("run_id") != msg["run_id"]:
        probs.append("run id mismatch")
    if pl.get("nonce_sha256") != sha(msg["nonce"].encode()):
        probs.append("nonce echo mismatch")
    pr = pl.get("proof") or {}
    if pr.get("ok") is not True:
        probs.append("inner sandbox proof failed: %s" % "; ".join(pr.get("problems") or ["(no problems given)"]))
    if pr.get("upper") != msg["upper"] or pr.get("upper_agent") != msg.get("upper_agent"):
        probs.append("the proof is bound to another upper dir")
    ts, te = pl.get("t_inner_start"), pl.get("t_inner_end")
    if not (isinstance(ts, (int, float)) and isinstance(te, (int, float)) and t0 <= ts <= te <= t1):
        probs.append("bundle timestamps are outside this run")
    rc = pl.get("rc")
    if pr.get("ok") is True:
        s, recs = pl.get("summary") or {}, pl.get("records") or {}
        tests = s.get("tests") or []
        last = recs.get("iter_%s" % s.get("iterations")) or {}
        for t in tests:
            body_t = last.get(t.get("id"))
            if not isinstance(body_t, str) or sha(body_t.encode()) != t.get("evidence_sha256"):
                probs.append("record of %s does not match the summary digest" % t.get("id"))
        for it, rows in recs.items():
            for tid, b in rows.items():
                try:
                    r = json.loads(b)
                    ok = r["id"] == tid and "iter_%d" % r["iteration"] == it and (r["verdict"] in VERDICTS or r["verdict"].startswith("SKIP("))
                except Exception:
                    ok = False
                if not ok:
                    probs.append("record %s/%s is malformed" % (it, tid))
        want = exit_code([t.get("verdict") for t in tests])
        if rc != want:
            probs.append("bundle rc %s differs from the rc its verdicts give (%s)" % (rc, want))
    if inner_rc != rc:
        probs.append("inner exit status %s differs from the bundle rc %s" % (inner_rc, rc))
    return (None if probs else pl), probs


# ---------------------------------------------------------------- outer post-run: state by stat, no-follow walk and removal
def stat_only(path):
    try:
        st = os.stat(path)
        return {"size": st.st_size, "mtime_ns": st.st_mtime_ns, "ctime_ns": st.st_ctime_ns, "ino": st.st_ino}
    except FileNotFoundError:
        return None


def real_state():
    return {"config": {n: stat_only(AGENT / n) for n in CONFIG_FILES}, "failover_log": stat_only(AGENT / "provider-failover-debug.log")}


def published_state(before, after):
    """Booleans only: a byte size or time of a credential file is never published."""
    return {n: {"present": before["config"][n] is not None, "unchanged": before["config"][n] == after["config"][n]} for n in CONFIG_FILES}


def log_not_shrunk(before, after):
    lb, la = before["failover_log"], after["failover_log"]
    return lb is None or (la is not None and la["ino"] == lb["ino"] and la["size"] >= lb["size"])


def config_writes(writes, agent_rel):
    """Sandbox writes of an agent-dir config file: in the agent's own overlay ('agent:<name>') or, for an agent dir inside
    home, at <agent_rel>/<name> in the home overlay."""
    def hit(p):
        if p.startswith("agent:"):
            return p[6:] in CONFIG_FILES
        return agent_rel is not None and os.path.dirname(p) == agent_rel and os.path.basename(p) in CONFIG_FILES
    return sorted(w["path"] for w in writes if hit(w["path"]))


def safety_problems(before, after, writes, agent_rel):
    """Host and data safety of the run, decided by the outer (never by the inner). Each element is its own refusal."""
    probs = []
    if before["config"] != after["config"]:
        probs.append("the real agent-dir config changed during the run (by stat)")
    if not log_not_shrunk(before, after):
        probs.append("the failover log shrank or was replaced during the run")
    wrote = config_writes(writes, agent_rel)
    if wrote:
        probs.append("pi wrote agent-dir config in the sandbox: %s" % wrote)
    return probs


def post_write_problems(after, final):
    """The outer's own evidence writes must not change the agent-dir config or the failover log."""
    if after["config"] != final["config"] or not log_not_shrunk(after, final):
        return ["the real agent-dir config or failover log changed while the outer wrote the evidence"]
    return []


def _open_dir_nofollow(dir_fd, name, st, fix_modes):
    """Open the directory entry `name` (already lstat'ed as a directory) without following a symlink; make it traversable."""
    try:
        pfd = os.open(name, os.O_PATH | os.O_NOFOLLOW | os.O_DIRECTORY, dir_fd=dir_fd)
    except OSError:
        return None
    try:
        ps = os.fstat(pfd)
        if (ps.st_dev, ps.st_ino) != (st.st_dev, st.st_ino) or not stat.S_ISDIR(ps.st_mode):
            return None
        if fix_modes and (ps.st_mode & 0o700) != 0o700:
            os.chmod("/proc/self/fd/%d" % pfd, 0o700)  # the inode the O_PATH fd holds: never a symlink target
        fd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=dir_fd)
        if (os.fstat(fd).st_dev, os.fstat(fd).st_ino) != (st.st_dev, st.st_ino):
            os.close(fd)
            return None
        return fd
    except OSError:
        return None
    finally:
        os.close(pfd)


def walk_nofollow(dir_fd, rel="", rows=None, skip_names=(), fix_modes=False):
    """lstat walk under an open directory fd; symlinks are listed, never followed or changed."""
    rows = [] if rows is None else rows
    for name in sorted(os.listdir(dir_fd)):
        p = os.path.join(rel, name) if rel else name
        if p in skip_names:
            continue
        st = os.stat(name, dir_fd=dir_fd, follow_symlinks=False)
        if stat.S_ISLNK(st.st_mode):
            rows.append({"path": p, "kind": "symlink", "size": 0})
        elif stat.S_ISDIR(st.st_mode):
            rows.append({"path": p, "kind": "dir", "size": 0})
            sub = _open_dir_nofollow(dir_fd, name, st, fix_modes)
            if sub is None:
                rows.append({"path": p, "kind": "dir-unreadable", "size": 0}); continue
            try:
                walk_nofollow(sub, p, rows, skip_names, fix_modes)
            finally:
                os.close(sub)
        elif stat.S_ISCHR(st.st_mode) and st.st_rdev == 0:
            rows.append({"path": p, "kind": "whiteout", "size": 0})
        else:
            rows.append({"path": p, "kind": "file" if stat.S_ISREG(st.st_mode) else "other", "size": st.st_size if stat.S_ISREG(st.st_mode) else 0})
    return rows


def listing(top, skip_names=()):
    fd = os.open(top, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        return walk_nofollow(fd, skip_names=skip_names)
    finally:
        os.close(fd)


def rm_sandbox(base, prefix):
    # guarded recursive delete (§11.4.287): only a fresh mkdtemp dir of ours directly under the temp root, never via a symlink
    tmp = os.path.realpath(tempfile.gettempdir())
    st = os.lstat(base)
    if os.path.dirname(base) != tmp or not os.path.basename(base).startswith(prefix) or not stat.S_ISDIR(st.st_mode):
        raise RuntimeError("refusing to remove %r" % base)
    if not shutil.rmtree.avoids_symlink_attacks:
        raise RuntimeError("shutil.rmtree is not symlink-safe on this platform; refusing to remove %r" % base)
    fd = os.open(base, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        walk_nofollow(fd, fix_modes=True)
    finally:
        os.close(fd)
    shutil.rmtree(base)


def stable(r):
    return {"verdict": r["verdict"], "observed": r["observed"]}


# ---------------------------------------------------------------- outer: process lifecycle (bwrap child pid, pidfd, proof of death)
OUTER_SIGNALS = (signal.SIGTERM, signal.SIGHUP)
# Bounds of the waits after a kill. MEASURED (docs/qa/pi_live/README.md, "Process lifecycle bounds"): with the overlay upper
# and work dirs on tmpfs, the namespace's pid 1 is gone and bwrap reaped well under a second after the SIGKILL, also at a
# load of about 2x the CPU count. With them on a busy disk file system the same kill took MORE than 120 s: the unmount of the
# overlay syncs the upper file system (sync_filesystem; the dying process sat in D state in wb_wait_for_completion), so no
# fixed bound is safe there. That is why the temp root must be tmpfs (outer refuses otherwise) and why these are bounds with a
# wide margin, stretched by the run-queue load factor (wait_bounds), not expected durations.
INFO_WAIT_S, REAP_WAIT_S, DEATH_WAIT_S = 30.0, 10.0, 15.0
LOAD_FACTOR_MAX = 8.0


def cgroup_cpu_quota(proc_cgroup="/proc/self/cgroup", root="/sys/fs/cgroup"):
    """The tightest cgroup v2 cpu.max quota (in CPUs) on the path from this process's cgroup up to the root, or None when there
    is none or it cannot be read."""
    try:
        with open(proc_cgroup) as f:
            rel = next((l.rstrip("\n").split(":", 2)[2] for l in f if l.startswith("0::")), None)
    except (OSError, IndexError):
        return None
    if rel is None:
        return None
    parts, best = [x for x in rel.split("/") if x], None
    for n in range(len(parts), -1, -1):
        try:
            with open(os.path.join(root, *parts[:n], "cpu.max")) as f:
                quota, period = f.read().split()[:2]
            if quota != "max" and float(period) > 0:
                q = float(quota) / float(period)
                best = q if best is None else min(best, q)
        except (OSError, ValueError, IndexError):
            continue
    return best


def cpu_budget(quota=None):
    """CPUs this process may really use: its affinity set (os.cpu_count() ignores it), capped by the cgroup cpu quota (§12.11)."""
    try:
        n = len(os.sched_getaffinity(0))
    except (AttributeError, OSError):
        n = os.cpu_count() or 1
    q = cgroup_cpu_quota() if quota is None else quota
    if q is not None:
        n = min(n, max(1, math.ceil(q)))
    return max(1, n)


def wait_bounds(base_reap=10.0, base_death=15.0):
    """(reap, death) seconds: the base bounds times the run-queue load per usable CPU (1-minute load average / cpu_budget, at
    least 1, at most LOAD_FACTOR_MAX), so a run on a loaded host waits longer before it reports a process as not reaped or not
    dead."""
    try:
        f = os.getloadavg()[0] / cpu_budget()
    except OSError:
        f = LOAD_FACTOR_MAX
    f = min(LOAD_FACTOR_MAX, max(1.0, f))
    return base_reap * f, base_death * f


def temp_root_fstype(tmp):
    """The file-system type of the mount the temp root resolves to in this namespace, or None when it cannot be read."""
    try:
        return mounts().get(visible_mount_id(str(tmp)), {}).get("fstype")
    except (OSError, ValueError):
        return None
# Byte budget of the sandbox's overlay uppers (§12.6 / §12.9): with the temp root on tmpfs they live in RAM. The outer refuses to
# start unless the temp root has the budget plus a floor free (file system) and the host has them available (MemAvailable); a
# monitor thread then measures the allocated bytes under the sandbox base and kills the sandbox when the budget is exceeded.
# 2 GiB: a pi run writes a few MB (measured: docs/qa/pi_live/README.md, "Byte budget"); the figure is a ceiling, not an expectation.
BYTE_BUDGET = 2 * 1024 ** 3
FREE_FLOOR = 2 * 1024 ** 3
MEMINFO = "/proc/meminfo"
BUDGET_POLL_S = 1.0


def tmp_space_problem(tmp, budget, floor):
    """None when the temp root's file system and the host's available memory each have budget + floor bytes free; else why not
    (also when either cannot be read: fail closed)."""
    try:
        sv = os.statvfs(str(tmp))
        free = sv.f_bavail * sv.f_frsize
        with open(MEMINFO) as f:
            avail = next(int(l.split()[1]) * 1024 for l in f if l.startswith("MemAvailable:"))
    except (OSError, ValueError, StopIteration, IndexError) as e:
        return "the free space of %s or the available memory cannot be read (%s)" % (tmp, type(e).__name__)
    need = budget + floor
    if free < need:
        return "the temp root %s has %d bytes free, less than the byte budget %d plus the floor %d" % (tmp, free, budget, floor)
    if avail < need:
        return "the host has %d bytes of memory available, less than the byte budget %d plus the floor %d" % (avail, budget, floor)
    return None


def used_bytes(base):
    """Bytes allocated (st_blocks * 512) under base, never following a symlink; an unreadable entry counts nothing."""
    total, stack = 0, [base]
    while stack:
        d = stack.pop()
        try:
            it = os.scandir(d)
        except OSError:
            continue
        with it:
            for e in it:
                try:
                    st = e.stat(follow_symlinks=False)
                except OSError:
                    continue
                total += st.st_blocks * 512
                if stat.S_ISDIR(st.st_mode):
                    stack.append(e.path)
    return total


def start_budget_monitor(L, base, budget, interval=BUDGET_POLL_S):
    """A thread that measures the sandbox base every `interval` s and, once it holds more than `budget` bytes, marks the life
    over budget and kills the sandbox through the armed kill hook. Returns (stop event, thread); stop it before stop_sandbox."""
    stop = threading.Event()

    def watch():
        while not stop.wait(interval):
            if used_bytes(base) > budget:
                L["over_budget"] = True
                k = _SIG["kill"]
                if k:
                    k()
                return
    t = threading.Thread(target=watch, daemon=True)
    t.start()
    return stop, t


_SIG = {"got": None, "kill": None}


def _on_signal(signum, frame):
    """SIGTERM/SIGHUP to the outer: remember it and stop the sandboxed run now (the outer then cleans up and refuses)."""
    _SIG["got"] = signum
    k = _SIG["kill"]
    if k:
        k()


def pidfd_exited(pfd, timeout):
    """True once the process behind the pidfd has exited (the pidfd polls readable); False if it still runs after `timeout` s,
    and False (never True) for a closed or invalid fd: a death proof must not say 'dead' for a descriptor it cannot read."""
    po = select.poll()
    po.register(pfd, select.POLLIN)
    # only POLLIN is an exit: a closed or invalid fd polls POLLNVAL (and an error POLLERR), which proves nothing about the process
    return any(ev & select.POLLIN for _, ev in po.poll(max(0, int(timeout * 1000))))


def parse_info(buf):
    try:
        d = json.loads(buf.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        return None
    return d if isinstance(d, dict) else None


def read_bwrap_info(info_r, out_fd, proc_pfd, limit):
    """(info, pre): bwrap's --info-fd JSON (None if absent or not JSON) and the inner's stdout read meanwhile. Stops at a
    complete JSON object, EOF on the info fd, the exit of the started process, or after `limit` seconds."""
    buf, pre, end = b"", b"", time.monotonic() + limit
    po = select.poll()
    for fd in (info_r, out_fd):
        po.register(fd, select.POLLIN | select.POLLHUP)
    po.register(proc_pfd, select.POLLIN)
    info_open, proc_gone = True, False
    while info_open and not proc_gone and parse_info(buf) is None:
        left = end - time.monotonic()
        if left <= 0:
            break
        for fd, _ in po.poll(int(left * 1000) + 1):
            if fd == proc_pfd:
                proc_gone = True
                continue
            ch = os.read(fd, 65536)
            if fd == info_r:
                buf += ch
                if not ch:
                    info_open = False
                    po.unregister(info_r)
            elif ch:
                pre += ch
            else:
                po.unregister(out_fd)
    if info_open:
        os.set_blocking(info_r, False)
        try:
            while True:
                ch = os.read(info_r, 65536)
                if not ch:
                    break
                buf += ch
        except BlockingIOError:
            pass
    return parse_info(buf), pre


def _proc_status(pid):
    rows = {}
    with open("/proc/%d/status" % pid) as f:
        for line in f:
            k, _, v = line.partition(":")
            rows[k] = v.split()
    return rows


def _descends_from(pid, top, depth=8):
    """True when `top` is the parent, grandparent, ... (up to `depth` levels) of `pid`."""
    for _ in range(depth):
        try:
            ppid = int(_proc_status(pid)["PPid"][0])
        except (OSError, KeyError, IndexError, ValueError):
            return False
        if ppid == top:
            return True
        if ppid <= 1:
            return False
        pid = ppid
    return False


def pin_child(child, top, rfd, harness):
    """(pidfd, state, why) for the pid bwrap reported for the sandboxed process. state 'verified': a pidfd on a process proven
    to be this run's inner (our uid, pid 1 of a nested pid namespace, a descendant of the started process `top`, a command line
    carrying the inner flag with this run's message fd and naming this harness; the pidfd was taken BEFORE /proc was read and
    shows the process still running after it). Otherwise 'unverified' with the failed checks; the pid is never signalled.
    The verified process is pid 1 of the namespace: with --as-pid-1 the inner itself; without it, bwrap's own init, whose command
    line is bwrap's argv and so carries the same flag, fd and harness path. Killing either ends every process of the namespace.
    §11.4.263: only an int > 1 is ever considered."""
    if isinstance(child, bool) or not isinstance(child, int) or child <= 1:
        return None, "unverified", "bwrap's child-pid %r is not a pid > 1" % (child,)
    try:
        pfd = os.pidfd_open(child)
    except OSError as e:
        return None, "unverified", "no process with pid %d (%s)" % (child, e.strerror)
    fails = []
    try:
        st = _proc_status(child)
        cl = open("/proc/%d/cmdline" % child, "rb").read().split(b"\0")
        seq = [INNER_FLAG.encode(), str(rfd).encode()]
        checks = {"our uid": st.get("Uid", [])[:4] == [str(os.getuid())] * 4,
                  "pid 1 of a nested pid namespace": len(st.get("NSpid", [])) >= 2 and st["NSpid"][-1] == "1",
                  "a descendant of the started process": _descends_from(child, top),
                  "the inner flag with this run's message fd": any(cl[i:i + 2] == seq for i in range(len(cl))),
                  "this harness": os.fsencode(harness) in cl}
        fails += [k for k, ok in checks.items() if not ok]
    except OSError as e:
        fails.append("/proc/%d unreadable (%s)" % (child, e.strerror))
    if pidfd_exited(pfd, 0):
        fails.append("exited before it could be verified")
    if fails:
        os.close(pfd)
        return None, "unverified", "pid %d failed: %s" % (child, "; ".join(fails))
    return pfd, "verified", None


def _send_kill(pfd):
    try:
        signal.pidfd_send_signal(pfd, signal.SIGKILL)
        return True
    except OSError:
        return False


def _killed(L, what):
    if what not in L["killed"]:
        L["killed"].append(what)


def _kill_started(L):
    """SIGKILL the started process (bwrap): through its pidfd, or, when no pidfd could be taken, through the Popen handle of
    this unreaped child of ours (its pid cannot be reused before we reap it; §11.4.263: one pid > 1, never a group)."""
    if L["proc_pfd"] is not None:
        ok = _send_kill(L["proc_pfd"])
    elif L["proc"] is not None and L["proc"].returncode is None and L["proc"].pid > 1:
        try:
            L["proc"].send_signal(signal.SIGKILL)
            ok = True
        except OSError:
            ok = False
    else:
        ok = False
    if ok:
        _killed(L, "started process")
    return ok


def _kill_now(L):
    """SIGKILL the verified sandboxed process through its pidfd: it is pid 1 of its namespace, so the kernel kills every
    process of the namespace (one checked pid, never a process group). Without a verified one: the started process."""
    if L["cstate"] == "verified":
        if not pidfd_exited(L["cfd"], 0) and _send_kill(L["cfd"]):
            _killed(L, "sandboxed process")
    elif L["proc_pfd"] is not None and not pidfd_exited(L["proc_pfd"], 0) and _send_kill(L["proc_pfd"]):
        _killed(L, "started process")


def new_life():
    return {"proc": None, "proc_pfd": None, "cfd": None, "cstate": "none", "why": None, "child_pid": None, "killed": [],
            "dead": False, "base_removed": False, "over_budget": False}


def start_sandbox(L, cmd, env, rfd, harness):
    """Starts bwrap with --info-fd, reads the sandboxed process's host pid from it and pins it (pin_child); then arms the signal
    path. Returns the inner's stdout read meanwhile. Nothing starts once a stop signal has arrived."""
    if _SIG["got"] is not None:
        return b""
    info_r, info_w = os.pipe()
    try:
        full = [cmd[0], "--info-fd", str(info_w)] + cmd[1:]
        proc = subprocess.Popen(full, env=env, pass_fds=(rfd, info_w), stdin=subprocess.DEVNULL, stdout=subprocess.PIPE)
        L["proc"] = proc
        try:
            L["proc_pfd"] = os.pidfd_open(proc.pid)
        except OSError as e:
            L["why"] = "no pidfd on the started process (%s)" % e.strerror
            _kill_started(L)
            return b""
        os.close(info_w)
        info_w = None
        info, pre = read_bwrap_info(info_r, proc.stdout.fileno(), L["proc_pfd"], INFO_WAIT_S)
    finally:
        os.close(info_r)
        if info_w is not None:
            os.close(info_w)
    L["child_pid"] = (info or {}).get("child-pid")
    if L["child_pid"] is None:
        L["why"] = "bwrap reported no child-pid"
    else:
        L["cfd"], L["cstate"], L["why"] = pin_child(L["child_pid"], proc.pid, rfd, harness)
    _SIG["kill"] = lambda: _kill_now(L)
    if _SIG["got"] is not None:
        _kill_now(L)
    return pre


def stop_sandbox(L):
    """Every exit path: SIGKILL the verified sandboxed process if it still runs, reap the started process (SIGKILL through its
    pidfd if it does not end), then PROVE the sandboxed process dead through its pidfd. Sets L['dead']; returns problems."""
    _SIG["kill"] = None  # disarmed first: the fds below are closed, a later signal must not reach them
    probs, proc = [], L["proc"]
    if L["cstate"] == "verified" and not pidfd_exited(L["cfd"], 0) and _send_kill(L["cfd"]):
        _killed(L, "sandboxed process")
    if proc is not None:
        try:
            proc.wait(timeout=REAP_WAIT_S)
        except subprocess.TimeoutExpired:
            _kill_started(L)
            try:
                proc.wait(timeout=REAP_WAIT_S)
            except subprocess.TimeoutExpired:
                probs.append("the started process (pid %d) was not reaped" % proc.pid)
        if proc.stdout and not proc.stdout.closed:
            proc.stdout.close()
        if L["cstate"] != "verified":
            probs.append("the sandboxed process could not be verified: %s" % L["why"])
    L["dead"] = proc is None or (L["cstate"] == "verified" and pidfd_exited(L["cfd"], DEATH_WAIT_S))
    for k in ("cfd", "proc_pfd"):
        if L[k] is not None:
            os.close(L[k])
            L[k] = None
    if not L["dead"]:
        probs.append("the sandboxed process was not proven dead")
    return probs


# ---------------------------------------------------------------- outer
def refuse(out_fd, why, **detail):
    print("refused: %s" % why, file=sys.stderr)
    if out_fd is not None:
        write_files(out_fd, evidence_file("outer_refusal.json", json.dumps(dict(detail, refused=why), indent=2, sort_keys=True).encode()))
    return 2


def outer(a, argv):
    """Installs the stop-signal handlers for the WHOLE run, including the removal of the base and the evidence writes (a signal
    there is recorded and the writes complete, instead of the default action ending the outer half way), runs _outer, and puts
    the handlers back last."""
    old_handlers = {sg: signal.getsignal(sg) for sg in OUTER_SIGNALS}
    _SIG.update(got=None, kill=None)
    try:
        for sg in OUTER_SIGNALS:
            signal.signal(sg, _on_signal)
        return _outer(a, argv)
    finally:
        for sg, h in old_handlers.items():
            signal.signal(sg, h)
        _SIG["kill"] = None


def _outer(a, argv):
    if os.environ.get(OUTER_DEPTH_ENV):
        print("no sandbox: re-entered the outer without a namespace (a bwrap that does not build one)", file=sys.stderr); return 2
    tmp = pathlib.Path(os.path.realpath(tempfile.gettempdir()))
    if _anc_or_eq(pathlib.Path(os.path.realpath(REAL_HOME)), tmp):
        print("no sandbox: the temp root %s is inside the home directory; nothing created" % tmp, file=sys.stderr); return 2
    fs = temp_root_fstype(tmp)
    if fs != "tmpfs":
        print("no sandbox: the temp root %s is on %s, not tmpfs: the sandbox's overlay upper dirs live there, and on a disk file "
              "system the overlay's unmount syncs that whole file system, so a killed sandbox is not proven dead in any fixed bound "
              "(measured: more than 120 s); nothing created (set TMPDIR to a tmpfs, e.g. /dev/shm)" % (tmp, fs or "an unreadable mount"),
              file=sys.stderr); return 2
    why = tmp_space_problem(tmp, BYTE_BUDGET, FREE_FLOOR)
    if why:
        print("no sandbox: %s; nothing created" % why, file=sys.stderr); return 2
    global REAP_WAIT_S, DEATH_WAIT_S
    REAP_WAIT_S, DEATH_WAIT_S = wait_bounds()
    out, why = check_out(a.out)
    why = why or out_fresh(out)
    if why:
        print("refused: %s; nothing created, bwrap not started" % why, file=sys.stderr); return 64
    bw = shutil.which("bwrap")
    if not bw:
        print("no sandbox: bubblewrap (bwrap) not found; nothing runs (exit 2)", file=sys.stderr); return 2
    out_fd = open_out(out)
    if out_fd is None:
        print("refused: --out %s changed between the check and its creation" % out, file=sys.stderr); return 64
    prefix = "pi_matrix_sbx_"
    L, base, harness = new_life(), None, os.path.abspath(__file__)
    try:
        base = tempfile.mkdtemp(prefix=prefix, dir=str(tmp))  # under the REAL temp root: the guarded remover accepts it
        home = pathlib.Path(os.path.realpath(REAL_HOME))
        ag = pathlib.Path(os.path.realpath(AGENT))
        agent_ov = str(ag) if not _anc_or_eq(home, ag) and os.path.isdir(ag) else None
        upper, work = os.path.join(base, "u"), os.path.join(base, "w")
        upper2, work2 = (os.path.join(base, "u2"), os.path.join(base, "w2")) if agent_ov else (None, None)
        nonce, nname, key = secrets.token_hex(16), ".pi_matrix_nonce_" + secrets.token_hex(6), secrets.token_bytes(32)
        msg = {"key": key.hex(), "nonce": nonce, "nonce_name": nname, "upper": upper, "upper_agent": upper2, "agent_overlay": agent_ov,
               "run_id": secrets.token_hex(8), "outer_ns": ns_ids()}
        p, rfd, monitor = None, None, None
        try:
            for d in (upper, work, upper2, work2):
                if d:
                    os.mkdir(d, 0o700)
            for d in (upper, upper2):
                if d:
                    dfd = os.open(d, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
                    try:
                        _write_new(dfd, nname, nonce.encode())
                    finally:
                        os.close(dfd)
            before = real_state()
            rfd, wfd = os.pipe()
            os.write(wfd, json.dumps(msg).encode())
            os.close(wfd)
            cmd = namespace_args(bw, upper, work, agent_ov, upper2, work2) + ["--chdir", os.getcwd(), "--", sys.executable, "-I",
                                                                            harness, INNER_FLAG, str(rfd), *argv]
            env = dict(os.environ, TMPDIR="/tmp", **{OUTER_DEPTH_ENV: "1"})
            t0 = time.time()
            pre = start_sandbox(L, cmd, env, rfd, harness)
            proc = L["proc"]
            monitor = start_budget_monitor(L, base, BYTE_BUDGET) if proc else None
            try:
                rest = proc.communicate(timeout=max(0.0, a.timeout - (time.time() - t0)))[0] if proc else None
                p = None if proc is None else subprocess.CompletedProcess(cmd, proc.returncode, pre + (rest or b""), None)
            except subprocess.TimeoutExpired:
                p = None
            t1 = time.time()
        finally:
            if monitor:
                monitor[0].set()
                monitor[1].join(timeout=BUDGET_POLL_S * 5 + 5)
            if rfd is not None:
                os.close(rfd)
            life = stop_sandbox(L)  # the sandboxed process is killed and proven dead BEFORE anything of the base is touched
        after = real_state()
        skip = (nname,)
        writes = listing(upper, skip) + ([dict(w, path="agent:" + w["path"]) for w in listing(upper2, skip)] if upper2 else [])
    finally:
        _SIG["kill"] = None
        if base is not None and L["dead"]:
            rm_sandbox(base, prefix)
            L["base_removed"] = True
    if not L["dead"]:
        life.append("the sandbox base %s is left in place (its users are not proven dead)" % base)
    got = _SIG["got"]
    agent_rel = os.path.relpath(ag, home) if _anc_or_eq(home, ag) and ag != home else None
    safety = safety_problems(before, after, writes, agent_rel)
    pi_wrote_config = config_writes(writes, agent_rel)
    bv = run([bw, "--version"], timeout=30)
    checked = ["read-only root", "private /tmp", "network namespace", "pid namespace (inner is pid 1)", "ipc namespace", "uts namespace",
               "new session", "parent-death signal SIGKILL", "copy-on-write overlay on %s" % REAL_HOME] + \
              (["copy-on-write overlay on %s" % agent_ov] if agent_ov else []) + ["every reachable read-write mount on an allowlist"]
    sandbox = {"mechanism": {"tool": "bwrap", "checked_by_inner": checked, "bound_read_write": [],
                             "requested_not_checked_in_run": ["--die-with-parent (covered by the hermetic suite's outer-SIGKILL case)"],
                             "uppers_removed_after_run": L["base_removed"]},
               "bwrap": {"path": bw, "realpath": os.path.realpath(bw), "version": bv["out"].strip() or None},
               "lifecycle": {k: L[k] for k in ("child_pid", "killed", "dead", "base_removed")} | {"child_state": L["cstate"], "why": L["why"]},
               "inner_rc": None if p is None else p.returncode, "agent_layout": "own-overlay" if agent_ov else ("home-overlay" if agent_rel else "read-only-root"),
               "safety_problems": safety, "real_agent_config": published_state(before, after),
               "sandbox_writes": writes, "pi_wrote_agent_config_in_sandbox": pi_wrote_config}
    try:
        if os.readlink("/proc/self/fd/%d" % out_fd) != str(out) or os.listdir(out_fd):
            print("refused: --out %s was changed by another process during the run" % out, file=sys.stderr); return 2
        if got is not None:
            return refuse(out_fd, "the outer received signal %d; the sandboxed run was stopped and nothing it produced is used" % got,
                          problems=life, sandbox=sandbox)
        if L["over_budget"]:
            return refuse(out_fd, "the sandbox wrote more than the byte budget of %d bytes; it was stopped and nothing it produced is used"
                          % BYTE_BUDGET, problems=life, sandbox=sandbox)
        if p is None:
            return refuse(out_fd, "the sandboxed run timed out after %ss" % a.timeout, problems=life, sandbox=sandbox)
        payload, probs = verify_bundle(p.stdout, key, msg, p.returncode, t0, t1)
        if payload is None or life:
            return refuse(out_fd, "the inner bundle was not accepted" if payload is None else "the run's process lifecycle was not proven",
                          problems=probs + life, sandbox=sandbox)
        summary = payload["summary"]
        summary["sandbox"] = sandbox
        files = []
        for it in sorted(payload["records"]):
            for tid in sorted(payload["records"][it]):
                files += evidence_file("%s/%s.json" % (it, tid), payload["records"][it][tid].encode())
        files += evidence_file("summary.json", json.dumps(summary, indent=2, sort_keys=True).encode())
        write_files(out_fd, files)
        post = post_write_problems(after, real_state())
        write_files(out_fd, evidence_file("outer_final.json", json.dumps({"post_write_problems": post}, sort_keys=True).encode()))
    finally:
        os.close(out_fd)
    print("sandbox: proof_ok=True safety_problems=%s post_write_problems=%s sandbox_writes=%d inner_rc=%s"
          % (safety, post, len(writes), p.returncode), file=sys.stderr)
    if safety or post:
        return 2
    return payload["rc"]


# ---------------------------------------------------------------- inner
def run_tests(a, argv, proof):
    ids = [i for i, _ in TESTS if not a.only or i in a.only]
    ident = identity(argv)
    per_iter, records = [], {}
    for k in range(1, a.iterations + 1):
        if k > 1 and a.spacing:
            time.sleep(a.spacing)
        _STARTUP.clear()
        rows, recs = {}, {}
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
            recs[tid] = json.dumps(r, indent=2, sort_keys=True)
            rows[tid] = r
        per_iter.append(rows)
        records["iter_%d" % k] = recs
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
                          "evidence_sha256": sha(records["iter_%d" % a.iterations][t].encode())} for t in ids],
               "determinism": det, "iterations": a.iterations, "all_deterministic": all(v["identical"] for k, v in det.items() if not last[k]["verdict"].startswith("SKIP(")),
               "non_skip_tests_determinism_checked": sum(1 for k in det if not last[k]["verdict"].startswith("SKIP(")),
               "mode": "print (pi/adapter decisions evaluated non-interactively)", "identity": ident, "sandbox_proof": proof}
    for t in summary["tests"]:
        print("%s %s  %s" % (t["id"], t["verdict"], t["reason"][:110]), file=sys.stderr)
    print("deterministic=%s" % summary["all_deterministic"], file=sys.stderr)
    return exit_code([t["verdict"] for t in summary["tests"]]), records, summary


def inner(a, argv):
    t_start = time.time()
    try:
        set_parent_death_signal()  # first: from here on the inner cannot outlive bwrap (the proof checks it)
    except OSError:
        pass
    try:
        fd, raw = int(a.sandbox_inner), b""
        while True:
            chunk = os.read(fd, 65536)
            if not chunk:
                break
            raw += chunk
        os.close(fd)
        msg = json.loads(raw)
        key = bytes.fromhex(msg["key"])
    except Exception:
        print("no sandbox message on the inner channel; nothing runs (exit 2)", file=sys.stderr); return 2
    proof = sandbox_proof(msg)
    if proof["ok"]:
        try:
            not_dumpable()
        except OSError as e:
            proof = dict(proof, ok=False, problems=proof["problems"] + [str(e)])
    payload = {"run_id": msg.get("run_id"), "nonce_sha256": sha(str(msg.get("nonce")).encode()), "proof": proof, "t_inner_start": t_start}
    if not proof["ok"]:
        print("no sandbox proof (%s); nothing runs (exit 2)" % "; ".join(proof["problems"]), file=sys.stderr)
        payload.update(rc=2, t_inner_end=time.time())
        emit_bundle(payload, key)
        return 2
    rc, records, summary = run_tests(a, argv, proof)
    payload.update(rc=rc, records=records, summary=summary, t_inner_end=time.time())
    emit_bundle(payload, key)
    return rc


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--iterations", type=int, default=3)
    ap.add_argument("--only", action="append")
    ap.add_argument("--spacing", type=float, default=8.0, help="seconds between iterations (determinism over time)")
    ap.add_argument("--timeout", type=float, default=7200.0, help="seconds before the sandboxed run is killed and refused")
    ap.add_argument(INNER_FLAG, dest="sandbox_inner", help=argparse.SUPPRESS)
    a = ap.parse_args(argv)
    if a.iterations < 1:
        print("--iterations must be >= 1", file=sys.stderr); return 64
    unknown = [x for x in (a.only or []) if x not in [i for i, _ in TESTS]]
    if unknown:
        print("unknown test ids: %s" % unknown, file=sys.stderr); return 3
    if a.sandbox_inner is not None:
        user = list(argv)
        while INNER_FLAG in user:
            i = user.index(INNER_FLAG); del user[i:i + 2]
        return inner(a, user)
    try:
        return outer(a, argv)
    except Exception as e:  # an outer failure is never a verdict: exit 2 (cannot determine), never 1
        print("outer error: %s: %s" % (type(e).__name__, e), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
