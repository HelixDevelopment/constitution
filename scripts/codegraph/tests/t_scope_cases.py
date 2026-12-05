#!/usr/bin/env python3
# ============================================================================
# t_scope_cases.py — behavioural tests for scope_render.py + codegraph_scope_guard.py
# ============================================================================
# Purpose      Test-first (§11.4.224) golden-true / golden-false cases
#              (§11.4.201) on a REAL git fixture (t_scope_fixture.py), driving the
#              REAL runner's scanDirectory through the tools under test.
# Usage        python3 t_scope_cases.py [CASE_ID ...]
#              env SCOPE_TOOL_DIR   dir holding the tools under test (default: ..)
#                  SCOPE_RUNNER_DIST runner lib/dist (default: $CODEGRAPH_RUNNER_DIST)
#                  SCOPE_WORK        scratch dir (default: mkdtemp)
# Inputs       none beyond env
# Outputs      "RESULT <id> PASS|FAIL <desc>" lines; exit 1 on any FAIL
# Side effects fixtures under SCOPE_WORK only
# Dependencies python3 + PyYAML, node, git
# Cross-refs   t_scope_fixture.py, t_scope_mutations.py, run_scope_tests.sh
# ============================================================================
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the `.split()` call IS the canonical form scripts/validation/git_env_class_census.py detects (AST: py_top_scrub needs a Call to .split() on a str constant; a list literal silently reads as an ineffective scrub)
    _ge_os.environ.pop(_ge_v, None)
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import t_scope_fixture as fx  # late import by design: sys.path is extended above

TOOL = os.environ.get("SCOPE_TOOL_DIR") or os.path.dirname(HERE)
DIST = os.environ.get("SCOPE_RUNNER_DIST") or os.environ.get("CODEGRAPH_RUNNER_DIST", "")
WORK = os.environ.get("SCOPE_WORK") or tempfile.mkdtemp(prefix="t_scope_")
RESULTS = []


def run(args, **kw):
    p = subprocess.run(args, capture_output=True, text=True, **kw, check=False)
    return p.returncode, p.stdout, p.stderr


def render(scope, root, *extra):
    return run([sys.executable, os.path.join(TOOL, "scope_render.py"), "--scope", scope, "--root", root, *extra])


def guard(scope, root, *extra):
    rc, out, err = run([sys.executable, os.path.join(TOOL, "codegraph_scope_guard.py"), "--scope", scope,
                        "--root", root, "--dist", DIST, "--work", os.path.join(WORK, "gwork"), *extra])
    rep = None
    m = re.search(r"^SCOPE_GUARD_REPORT (.*)$", err, re.MULTILINE)
    if m:
        rep = json.loads(m.group(1))
    return rc, out, err, rep


def run_guard_with_dist(f, dist, *extra):
    rc, out, err = run([sys.executable, os.path.join(TOOL, "codegraph_scope_guard.py"), "--scope", f["scope"],
                        "--root", f["root"], "--dist", dist, "--work", os.path.join(WORK, "gwork_alt"), "--print-count", *extra])
    m = re.search(r"^SCOPE_GUARD_REPORT (.*)$", err, re.MULTILINE)
    return rc, out, err, (json.loads(m.group(1)) if m else None)


def reasons(rep):
    return sorted({v["check"] for v in (rep or {}).get("violations", [])})


def _read(path):
    """One-line file read under a context manager (SIM115); the call sites keep their own short-circuit guards."""
    with open(path) as fh:
        return fh.read()


def check(cid, desc, ok, detail: object = ""):   # `detail` is diagnostic payload: every call site passes a tuple/str/exception and it is str()-ed below
    RESULTS.append((cid, bool(ok)))
    print(f"RESULT {cid} {'PASS' if ok else 'FAIL'} {desc}")
    if not ok:
        print(f"  detail[{cid}]: {str(detail)[:1500]}")


def set_count(scope, n):
    with open(scope) as _fh:
        t = _fh.read()
    t = re.sub(r"^accepted_count: .*$", f"accepted_count: {n}", t, flags=re.MULTILINE)
    with open(scope, "w") as _fh:
        _fh.write(t)


def green_fixture(name):
    """Fixture rendered + accepted: the compliant golden-false state."""
    f = fx.build(os.path.join(WORK, name))
    rc, o, e = render(f["scope"], f["root"], "--write")
    assert rc == 0, (rc, o, e)
    rc, out, _err, _rep = guard(f["scope"], f["root"], "--print-count")
    n = out.strip().splitlines()[-1]
    set_count(f["scope"], n)
    rc, o, e = render(f["scope"], f["root"], "--write")
    assert rc == 0, (rc, o, e)
    return f


def want(cid):
    sel = sys.argv[1:]
    return not sel or cid in sel


if want("T01"):
    f = fx.build(os.path.join(WORK, "t01"))
    a1, b1 = os.path.join(WORK, "t01_a.json"), os.path.join(WORK, "t01_a.block")
    a2, b2 = os.path.join(WORK, "t01_b.json"), os.path.join(WORK, "t01_b.block")
    r1 = render(f["scope"], f["root"], "--out-config", a1, "--out-gitignore-block", b1)
    r2 = render(f["scope"], f["root"], "--out-config", a2, "--out-gitignore-block", b2)
    ok = r1[0] == 0 and r2[0] == 0 and _read(a1) == _read(a2) and _read(b1) == _read(b2)
    cfg = json.loads(_read(a1)) if r1[0] == 0 else {}
    ex = cfg.get("exclude", [])
    gen = cfg.get("_generated", {})
    ok = ok and "/tp_top/" in ex and "/own_sub/vendored_tp/" in ex and not any(p.rstrip("/") == "/own_sub" for p in ex)
    ok = ok and re.fullmatch(r"[0-9a-f]{64}", str(gen.get("scope_sha256", ""))) \
        and re.fullmatch(r"[0-9a-f]{64}", str(gen.get("gitmodules_sha256", "")))
    with open(b1) as _fh:
        blk = _fh.read() if r1[0] == 0 else ""
    ok = ok and blk.startswith("# BEGIN helix-codegraph-scope") and "\n!/build/\n" in blk \
        and blk.rstrip().endswith("# END helix-codegraph-scope")
    check("T01", "render deterministic; third-party roots (incl. nested) excluded; own-org not; provenance + block",
          ok, (r1, r2, ex, gen, blk))

if want("T02"):
    f = fx.build(os.path.join(WORK, "t02"))
    bad = os.path.join(WORK, "t02_bad.yaml")
    with open(bad, "w") as _fh:
        _fh.write("schema_version: 1\nown_orgs: [unclosed\n")
    rc1 = render(bad, f["root"], "--out-config", os.path.join(WORK, "t02.json"))[0]
    # gitlink without any URL in .gitmodules and no override -> refuse
    subprocess.run(["git", "config", "-f", ".gitmodules", "--unset", "submodule.tp_top.url"], cwd=f["root"], check=True)
    rc2, o2, e2 = render(f["scope"], f["root"], "--out-config", os.path.join(WORK, "t02b.json"))
    check("T02", "render fails closed (exit 3) on unparsable scope and on an unclassifiable gitlink",
          rc1 == 3 and rc2 == 3 and "tp_top" in e2, (rc1, rc2, e2))

if want("T03"):
    f = fx.build(os.path.join(WORK, "t03"), count="5")
    rc, out, err, rep = guard(f["scope"], f["root"])
    rs = reasons(rep)
    need = {"third_party_files", "forbidden_class", "negation_target_empty", "stale_render"}
    check("T03", "RED: un-scoped fixture -> guard exit 1 with third-party/secret/qa/negation/stale violations",
          rc == 1 and need.issubset(rs), (rc, rs, err[-1500:]))

if want("T04"):
    try:
        f = green_fixture("t04")
        rc, out, err, rep = guard(f["scope"], f["root"])
        en = set(_read(rep["enumeration_file"]).split("\n")) if rep else set()
        ok = rc == 0 and not reasons(rep)
        # owned source re-included by the negation; *secret* DIRECTORY kept (files-only exclusion)
        ok = ok and (rep or {})["negation_targets"].get("/build/", 0) >= 1 and "app/secretmgr/impl.py" in en
        ok = ok and "own_sub/lib.c" in en and "own_sub/vendored_tp/tp.c" not in en and "tp_top/t.c" not in en
        check("T04", "GREEN: rendered fixture -> guard exit 0; build/ re-included; own-org in; third-party out",
              ok, (rc, reasons(rep), err[-1500:]))
    except AssertionError as e:
        check("T04", "GREEN: rendered fixture -> guard exit 0", False, e)

if want("T05"):
    f = green_fixture("t05")
    rc0 = render(f["scope"], f["root"], "--check")[0]
    cg = os.path.join(f["root"], "codegraph.json")
    with open(cg) as _fh:
        orig = _fh.read()
    with open(cg, "w") as _fh:
        _fh.write(orig.replace('"/tp_top/"', '"/tp_topX/"'))
    rc1 = render(f["scope"], f["root"], "--check")[0]
    with open(cg, "w") as _fh:
        _fh.write(orig)
    gi = os.path.join(f["root"], ".gitignore")
    with open(gi) as _fh:
        gorig = _fh.read()
    with open(gi, "w") as _fh:
        _fh.write(gorig + "build/\n")          # content after END -> block not last
    rc2 = render(f["scope"], f["root"], "--check")[0]
    with open(gi, "w") as _fh:
        _fh.write(re.sub(r"# BEGIN helix-codegraph-scope.*# END helix-codegraph-scope\n", "", gorig, flags=re.DOTALL))
    rc3 = render(f["scope"], f["root"], "--check")[0]
    check("T05", "--check: fresh=0; edited config=1; block not last=1; block missing=1",
          (rc0, rc1, rc2, rc3) == (0, 1, 1, 1), (rc0, rc1, rc2, rc3))

if want("T06"):
    f = green_fixture("t06")
    with open(f["scope"], "a") as fh:
        fh.write("# edited after render\n")
    rc, out, err, rep = guard(f["scope"], f["root"])
    check("T06", "stale render (scope.yaml edited, not re-rendered) -> guard exit 1 stale_render",
          rc == 1 and "stale_render" in reasons(rep), (rc, reasons(rep)))

if want("T07"):
    f = green_fixture("t07")
    r1 = guard(f["scope"], f["root"])
    r2 = guard(f["scope"], f["root"])
    check("T07", "golden-false: compliant unchanged fixture PASSes twice with identical report",
          r1[0] == 0 and r2[0] == 0 and r1[3] == r2[3], (r1[0], r2[0], reasons(r1[3])))

if want("T08"):
    f = green_fixture("t08")
    with open(f["scope"]) as _fh:
        t = _fh.read().replace("regex: '(^|/)qa-results/'", "regex: '(^|/)qa-resultz/'")
    with open(f["scope"], "w") as _fh:
        _fh.write(t)
    render(f["scope"], f["root"], "--write")
    rc, out, err, rep = guard(f["scope"], f["root"])
    check("T08", "blind forbidden-class regex (positive needle unmatched) -> guard exit 4",
          rc == 4 and "control_needle" in reasons(rep), (rc, reasons(rep)))

if want("T09"):
    f = green_fixture("t09")
    with open(f["scope"]) as _fh:
        t = _fh.read().replace('present: ["src/main.c"]', 'present: ["src/main.c", "src/not_there.c"]')
    with open(f["scope"], "w") as _fh:
        _fh.write(t)
    render(f["scope"], f["root"], "--write")
    rc, out, err, rep = guard(f["scope"], f["root"])
    check("T09", "enumeration control needle absent -> guard exit 4", rc == 4 and "control_needle" in reasons(rep),
          (rc, reasons(rep)))

if want("T10"):
    f = green_fixture("t10")
    with open(f["scope"]) as _fh:
        t = _fh.read().replace('project_excludes: ["/rubbish/"]', 'project_excludes: ["/rubbish/", "/own_sub/"]')
    with open(f["scope"], "w") as _fh:
        _fh.write(t)
    render(f["scope"], f["root"], "--write")
    rc, out, err, rep = guard(f["scope"], f["root"])
    check("T10", "own-org submodule excluded -> guard exit 1 own_org_empty", rc == 1 and "own_org_empty" in reasons(rep),
          (rc, reasons(rep)))

if want("T11"):
    f = green_fixture("t11")
    with open(f["scope"]) as _fh:
        t = _fh.read()
    t = re.sub(r"^accepted_count: .*$", "accepted_count: 1000", t, flags=re.MULTILINE)
    with open(f["scope"], "w") as _fh:
        _fh.write(t)
    render(f["scope"], f["root"], "--write")
    rc, out, err, rep = guard(f["scope"], f["root"])
    check("T11", "enumerated count outside tolerance -> guard exit 1 count_out_of_tolerance",
          rc == 1 and "count_out_of_tolerance" in reasons(rep), (rc, reasons(rep)))

if want("T12"):
    f = green_fixture("t12")
    rc, out, err, rep = guard(f["scope"], f["root"], "--print-count")
    lines = out.strip().splitlines()
    check("T12", "--print-count prints exactly the integer count on stdout",
          rc == 0 and len(lines) == 1 and lines[0].isdigit() and int(lines[0]) == (rep or {})["count"], (rc, out))

if want("T13"):
    # contract-only needs no accepted count: build + render only, so a DRIFTED runner (mutation M3/M3b) reaches
    # the contract probe instead of crashing inside green_fixture's --print-count (which the drift exits 2 before).
    f = fx.build(os.path.join(WORK, "t13"))
    assert render(f["scope"], f["root"], "--write")[0] == 0
    rc, out, err, rep = guard(f["scope"], f["root"], "--contract-only")
    check("T13", "--contract-only on the installed runner -> exit 0 with all contract checks ok",
          rc == 0 and rep and all(c["ok"] for c in rep["contract"]["checks"] if not c.get("info")), (rc, err[-800:]))

if want("T14"):
    # exclusion voided by a later negation (last-match-wins in the engine's `ignore` matcher): the renderer must
    # REFUSE (exit 3, naming both patterns); the intended carve-out pair (`*secret*` + `!*secret*/`) alone is fine.
    def with_secrets(f, lst):
        with open(f["scope"]) as _fh:
            t = _fh.read()
        t2 = re.sub(r"^  secrets: \[.*\]$", "  secrets: " + lst, t, flags=re.MULTILINE)
        assert t2 != t or lst in t
        with open(f["scope"], "w") as _fh:
            _fh.write(t2)
    f = fx.build(os.path.join(WORK, "t14"))
    with_secrets(f, '[".env", "*.env", "**/secrets/", "*secret*", "!*secret*/"]')          # BAD order
    rb, ob, eb = render(f["scope"], f["root"], "--out-config", os.path.join(WORK, "t14_bad.json"))
    with_secrets(f, '[".env", "*.env", "*secret*", "!*secret*/", "**/secrets/"]')          # GOOD order
    rg, og, eg = render(f["scope"], f["root"], "--out-config", os.path.join(WORK, "t14_good.json"))
    check("T14", "render refuses an exclusion voided by a later negation (exit 3, names both); carve-out pair in safe order renders",
          rb == 3 and "**/secrets/" in eb and "!*secret*/" in eb and rg == 0, (rb, eb[-500:], rg, eg[-300:]))

if want("T15"):
    # `include_patterns` -> codegraph.json `include`: forces source that a NESTED .gitignore hides back into the index
    # (root .gitignore negations cannot reach it); an include target that enumerates nothing is a violation.
    def with_include(f, lst):
        with open(f["scope"]) as _fh:
            t = _fh.read()
        t2 = re.sub(r"^include_patterns: .*$", "include_patterns: " + lst, t, flags=re.MULTILINE)
        assert t2 != t or lst in t
        with open(f["scope"], "w") as _fh:
            _fh.write(t2)
    def enumerated(rep):
        return set(open(rep["enumeration_file"]).read().split("\n")) if rep else set()
    f = fx.build(os.path.join(WORK, "t15"))
    with_include(f, "[]")
    assert render(f["scope"], f["root"], "--write")[0] == 0
    rc0, out0, err0, rep0 = guard(f["scope"], f["root"], "--print-count")
    absent = "app/vend/gen/g.py" not in enumerated(rep0) and "app/vend/keep.py" in enumerated(rep0)
    with_include(f, '["/app/vend/gen/"]')
    assert render(f["scope"], f["root"], "--write")[0] == 0
    cfg = json.loads(_read(os.path.join(f["root"], "codegraph.json")))
    rc1, out1, err1, rep1 = guard(f["scope"], f["root"], "--print-count")
    present = "app/vend/gen/g.py" in enumerated(rep1) and cfg.get("include") == ["/app/vend/gen/"]
    with_include(f, '["/app/vend/nothing_here/"]')
    assert render(f["scope"], f["root"], "--write")[0] == 0
    rc2, out2, err2, rep2 = guard(f["scope"], f["root"], "--print-count")
    empty = rc2 == 1 and "include_target_empty" in reasons(rep2)
    check("T15", "include_patterns: nested-.gitignore'd source absent without it, enumerated with it (config `include` rendered); empty include target -> violation",
          absent and present and empty, (absent, present, empty, rc0, rc1, rc2, cfg.get("include"), reasons(rep2)))

if want("T16"):
    # a typo'd / unknown top-level scope key must FAIL CLOSED (a silently ignored key silently drops a rule)
    f = fx.build(os.path.join(WORK, "t16"))
    with open(f["scope"], "a") as fh:
        fh.write("include_pattern: [\"/app/vend/gen/\"]\n")          # typo of include_patterns
    rc, o, e = render(f["scope"], f["root"], "--out-config", os.path.join(WORK, "t16.json"))
    check("T16", "render fails closed (exit 3) on an unknown top-level scope key, naming it",
          rc == 3 and "include_pattern" in e, (rc, e[-400:]))

if want("T17"):
    # the runner silently switches from `git ls-files` to a filesystem walk when git's listing exceeds its
    # execFileSync maxBuffer (measured: 144 MB > 50 MiB -> ENOBUFS -> walk) and also when the host cannot
    # spawn git at all (ENOBUFS/ENOMEM under load - measured on a loaded host, where the PRISTINE runner
    # legitimately reports walk_fallback:ENOBUFS). The file-set semantics differ (nested .gitignore drops
    # TRACKED files, dir symlinks alias paths), so the guard must REPORT the mode it measured - never
    # assume it. Two mutated runner copies prove the report is measured, in both directions:
    #   tiny (16 B buffer) -> the listing cannot fit -> walk_fallback:<the real buffer cause>
    #   big  (1 GiB buffer) -> the listing always fits -> git (positive control: `git` IS reachable on this
    #                         host/tree, whatever the pristine run happened to report)
    # The buffer is mutated BY NAME (`maxBuffer: 50 * 1024 * 1024`) at EVERY site, so neither a formatting
    # change nor a relocated gitOpts object can silently turn the mutant into a no-op (measured 2026-12-04 on
    # codegraph 1.6.4: the old layout-anchored mutant matched 0x, n1=0, and the case then failed for the wrong
    # reason — the runner had moved the tracked-file listing onto a shared `gitOpts` object).
    import shutil
    BUF = "maxBuffer: 50 * 1024 * 1024"
    DOC_MODES = {"git"} | {"walk_fallback:" + c for c in ("ENOBUFS", "ENOMEM", "not_a_git_repo", "error")}
    f = green_fixture("t17")
    rc, out, err, rep = guard(f["scope"], f["root"], "--print-count")
    mode_pristine = (rep or {}).get("scan_mode")

    def rebuffer(dist, value):
        """Rewrite EVERY git exec buffer to `value`; returns (dist_path, replacements_applied)."""
        md = os.path.join(WORK, "t17_runner_" + value.replace(" ", "").replace("<", "").replace("*", ""))
        shutil.rmtree(md, ignore_errors=True)
        os.makedirs(md)
        shutil.copytree(dist, os.path.join(md, "dist"), symlinks=True)
        nm = os.path.join(os.path.dirname(os.path.abspath(dist)), "node_modules")
        if os.path.isdir(nm):
            os.symlink(nm, os.path.join(md, "node_modules"))
        ip = os.path.join(md, "dist", "extraction", "index.js")
        with open(ip) as fh:
            src = fh.read()
        n = src.count(BUF)
        with open(ip, "w") as fh:
            fh.write(src.replace(BUF, "maxBuffer: " + value))
        return os.path.join(md, "dist"), n

    dist_tiny, n_tiny = rebuffer(DIST, "16")
    dist_big, n_big = rebuffer(DIST, "1 << 30")
    _, _, err2, rep2 = run_guard_with_dist(f, dist_tiny)
    mode_tiny = (rep2 or {}).get("scan_mode")
    _, _, _, rep3 = run_guard_with_dist(f, dist_big)
    mode_big = (rep3 or {}).get("scan_mode")
    tiny_reason = str(mode_tiny).split(":", 1)[1] if str(mode_tiny).startswith("walk_fallback:") else None
    check("T17", "scan mode is reported and MEASURED: pristine in the documented set, walk_fallback:<ENOBUFS|ENOMEM> "
                 "when the listing cannot fit the buffer, git when it can",
          mode_pristine in DOC_MODES and n_tiny >= 1 and n_big >= 1
          and tiny_reason in ("ENOBUFS", "ENOMEM") and mode_big == "git",
          (mode_pristine, n_tiny, mode_tiny, n_big, mode_big, err2[-300:]))


fails = [c for c, ok in RESULTS if not ok]
print(f"SUMMARY cases={len(RESULTS)} fail={len(fails)}")
sys.exit(1 if fails else 0)
