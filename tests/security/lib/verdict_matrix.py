#!/usr/bin/env python3
"""Verdict matrix (design rev 3, 4.13 and 5, T18). Run by test_scan_engine_verdict.sh.
Usage: python3 -I verdict_matrix.py <repo root> <scratch> [engine module path]   env SCAN_ENGINE_GITLEAKS for the real legs."""
import dataclasses
import importlib.util
import os
import re
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
ENGINE = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "scripts", "security", "lib", "scan_engine.py")
BIN = os.environ.get("SCAN_ENGINE_GITLEAKS", "")
results = []
CTR = [0]


def case(name, ok, why=""):
    results.append(ok)
    print(("PASS %s" % name) if ok else ("FAIL %s: %s" % (name, why)))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


fx = load("scan_fixtures", os.path.join(ROOT, "tests", "security", "lib", "scan_fixtures.py"))
try:
    eng = load("scan_engine", ENGINE)
    eng.runner.enable_subreaper()
    eng.verdict, eng.Outcome, eng.scan_history, eng.reason_level
except Exception as e:
    print("FAIL V0 engine has the T18 surface: %r" % (e,))
    sys.exit(1)
B = eng.load_budgets(os.path.join(ROOT, "config", "security", "scan_budgets.tsv"))
CONF = os.path.join(ROOT, "config", "security", "gitleaks_history.toml")


def O(reasons=(), counts=None, alt_fail=False):
    o = eng.Outcome(alt_fail=alt_fail)
    for r in reasons:
        o.add(r)
    o.counts = dict(counts or {})
    return o


def V(o, front="S"):
    code, lines = eng.verdict(o, front)
    return code, lines


# --- gate logic (pure) -------------------------------------------------------------------------------------------
c, ln = V(O())
case("V1 no reason, no finding is PASS 0 with REASON ok", c == 0 and ln[0] == "VERDICT: PASS" and "REASON: ok" in ln, str((c, ln)))
c, ln = V(O(["transfer-error"], {"src": 1}))
case("V2 SM17 FAIL beats INCONCLUSIVE (1) and both reasons are printed",
     c == 1 and ln[0] == "VERDICT: FAIL" and "REASON: transfer-error" in ln and any(x.startswith("REASON: findings src=1") for x in ln), str((c, ln)))
c, ln = V(O(["scanner-error", "transfer-error"], {"src": 2}))
case("V3 SM17b ERROR beats FAIL (2) and the findings reason is still printed",
     c == 2 and ln[0] == "VERDICT: ERROR" and "REASON: scanner-error" in ln and any(x.startswith("REASON: findings") for x in ln), str((c, ln)))
c, ln = V(O(["budget-disk"]))
case("V4 INCONCLUSIVE alone is 3, never PASS", c == 3 and ln[0] == "VERDICT: INCONCLUSIVE" and "REASON: ok" not in ln, str((c, ln)))
c, ln = V(O([], {"alternate": 2}))
case("V5 alternates are reported but PASS by default", c == 0 and "ALTERNATE-FINDINGS: 2" in ln, str((c, ln)))
c, ln = V(O([], {"alternate": 2}, alt_fail=True))
case("V5b --alternate-findings=fail makes alternates FAIL", c == 1 and "ALTERNATE-FINDINGS: 2" in ln, str((c, ln)))
hm = {"usage": 2, "config-budget": 2, "config-untrusted": 2, "scanner-missing": 4, "scanner-error": 6, "scanner-report-invalid": 6,
      "finding-unmapped": 6, "needle-misclassified:neg": 6, "needle-calibration": 6, "internal": 7}
bad = [(r, eng.verdict(O([r]), "H")[0]) for r, want in hm.items() if eng.verdict(O([r]), "H")[0] != want]
case("V6 H exit mapping: usage/config 2, scanner-missing 4, scanner-*/finding/needle 6, internal 7", not bad, str(bad))
hp = (eng.verdict(O([], {"src": 1}), "H")[0], eng.verdict(O(["budget-disk"]), "H")[0], eng.verdict(O(), "H")[0])
case("V6b H keeps 1 / 3 / 0 for FAIL / INCONCLUSIVE / PASS", hp == (1, 3, 0), str(hp))
c, ln = V(O(["not-a-reason"]))
case("V7 a reason outside the closed set is ERROR internal", c == 2 and "REASON: internal" in ln, str((c, ln)))
case("V8 exactly one VERDICT line", sum(1 for x in V(O(["budget-disk"], {"src": 1}))[1] if x.startswith("VERDICT:")) == 1)
lv = [eng.reason_level(r) for r in ("source-file-irregular:x/y", "needle-missing:tag", "needle-misclassified:neg", "source-file-irregular:",
                                     "needle-missing:", "superset-violation", "usage")]
case("V9 families need a suffix; levels", lv == ["INCONCLUSIVE", "INCONCLUSIVE", "ERROR", None, None, "INCONCLUSIVE", "ERROR"], str(lv))

# --- R1-1: every FAIL class gives FAIL exit 1 (a `meta` finding is a commit/tag/tree/ref-name secret) -------------------
_fc = {c: V(O([], {c: 1})) for c in ("src", "orphan", "wrap", "meta")}
case("V11 each of src/orphan/wrap/meta alone is FAIL 1 with its count printed (RM1: meta removed from FAIL_CLASSES)",
     all(code == 1 and lines[0] == "VERDICT: FAIL" and any(x.startswith("REASON: findings") and ("%s=1" % c) in x for x in lines)
         for c, (code, lines) in _fc.items()), str(_fc))
_mc, _ml = V(O([], {"meta": 1}), "H")
case("V11b a meta finding on the H front end is FAIL 1", _mc == 1 and _ml[0] == "VERDICT: FAIL", str((_mc, _ml)))

src = open(ENGINE).read()
lits = set(re.findall(r'EngineError\(\s*"([a-z0-9:_%-]+)"', src)) | set(re.findall(r'_note\(collect,\s*"([a-z0-9:_%-]+)"', src)) \
    | set(re.findall(r'reason="([a-z0-9:_%-]+)"', src)) | set(re.findall(r'"(shallow-source|closure-violation)"', src))
lits.discard("mirror-call-error") if False else None
unclassified = []
for r in sorted(lits):
    base = re.sub(r"%s.*$", "x", r)           # "source-file-irregular:%s" -> family with a suffix
    if r.endswith(":"):
        base = r + "x"
    if eng.reason_level(base) is None:
        unclassified.append(r)
case("V10 every reason literal raised in the engine is in the closed set of section 5", not unclassified, str(unclassified))

# --- history read path with the continuation table (real scanner) ----------------------------------------------------
if not BIN or not os.access(BIN, os.X_OK):
    print("SKIP scanner-binary-absent (real legs)")
    print("RESULT %d/%d" % (sum(results), len(results)))
    sys.exit(0 if all(results) else 1)


def run(path, budgets=None, git=None, **kw):
    CTR[0] += 1
    sc = os.path.join(SCRATCH, "sc%d" % CTR[0])
    work = os.path.join(sc, "work")
    os.makedirs(work)
    c = eng.new_ctx(sc, budgets or B)
    if git:
        c.git = git
    o = eng.scan_history(c, path, BIN, CONF, work, **kw)
    return o, eng.verdict(o)


_orig_sh = eng.scan_history
tok = fx.rand_ghp()
r = fx.Repo(os.path.join(SCRATCH, "tokrepo"))
r.write("sub/a.txt", 'token = "%s"\n' % tok)
r.commit("c")
clean = fx.Repo(os.path.join(SCRATCH, "clean"))
clean.write("sub/a.txt", "nothing here\n")
clean.commit("c")

o, (code, lines) = run(clean.path)
case("R1 a clean repository is PASS 0 with its needles found", code == 0 and "REASON: ok" in lines, str((code, lines[:6])))
o, (code, lines) = run(r.path)
case("R1b a token in a reachable commit is FAIL 1 with src=1", code == 1 and o.counts.get("src") == 1, str((code, o.counts, lines[:6])))
text = "\n".join(lines)
case("R1c no secret value reaches the verdict lines or the evidence groups", tok not in text and tok not in repr(o.groups))

deep = fx.Repo(os.path.join(SCRATCH, "deep"))
deep.write("sub/a.txt", 'token = "%s"\n' % fx.rand_ghp())
deep.commit("c0")
for i in range(3):
    deep.write("f%d.txt" % i, "v%d\n" % i)
    deep.commit("c%d" % (i + 1))
import subprocess
shal = os.path.join(SCRATCH, "shallow_src")
# the token is in the boundary commit's tree, so a depth-1 clone still holds it reachable
subprocess.run(["/usr/bin/git", "clone", "-q", "--depth", "1", "file://" + deep.path, shal], env=deep.env, capture_output=True, check=True)
o, (code, lines) = run(shal)
case("R2 SM48 a shallow source with a token is FAIL 1 and REASON shallow-source is printed",
     code == 1 and "REASON: shallow-source" in lines and o.counts.get("src", 0) >= 1, str((code, o.counts, lines[:8])))

wrap = os.path.join(SCRATCH, "git_wrapper.sh")
with open(wrap, "w") as fh:
    fh.write('#!/bin/sh\nfor a in "$@"; do if [ "$a" = upload-pack ]; then echo "noise" >&2; fi; done\nexec /usr/bin/git "$@"\n')
os.chmod(wrap, 0o700)
o, (code, lines) = run(r.path, git=wrap)
case("R3 a failed fetch continues with the objects held: FAIL 1 plus REASON transfer-error",
     code == 1 and "REASON: transfer-error" in lines and o.counts.get("src", 0) >= 1, str((code, o.counts, lines[:8])))

o, (code, lines) = run(r.path, budgets=dataclasses.replace(B, max_object_bytes=1))
case("R4 a discovery-stage budget stops the run: INCONCLUSIVE 3, nothing scanned",
     code == 3 and o.stopped == "discovery" and not o.counts and "REASON: budget-object-size" in lines, str((code, o.stopped, lines[:6])))

wd = os.path.join(SCRATCH, "wrapgit")
os.makedirs(wd)
with open(os.path.join(wd, "git"), "w") as fh:
    fh.write('#!/bin/sh\ncase " $* " in *" log "*) echo "warning: benign" >&2;; esac\nexec /usr/bin/git "$@"\n')
os.chmod(os.path.join(wd, "git"), 0o755)
o, (code, lines) = run(r.path, git=os.path.join(wd, "git"))
case("R5 SM17b stderr warning on `git log` with a second token present is ERROR 2 scanner-error, not FAIL",
     code == 2 and "REASON: scanner-error" in lines and lines[0] == "VERDICT: ERROR", str((code, lines[:6])))

_orig = {k: getattr(eng, k) for k in ("check_needles", "wrap", "run_gitleaks")}
try:
    def nm(findings, ns, class_of=None):
        raise eng.EngineError("needle-missing:tag")
    eng.check_needles = nm
    o, (code, lines) = run(r.path)
    case("R6 needle-missing keeps the report: findings count, REASON needle-missing:tag printed",
         code == 1 and "REASON: needle-missing:tag" in lines and o.counts.get("src", 0) >= 1, str((code, o.counts, lines[:6])))
    eng.check_needles = _orig["check_needles"]

    def wr(ctx, m, types):
        raise eng.EngineError("mirror-call-error", "shard 3")
    eng.wrap = wr
    o, (code, lines) = run(r.path)
    case("R7 mirror-call-error continues with the shards built: FAIL 1 plus REASON mirror-call-error",
         code == 1 and "REASON: mirror-call-error" in lines and o.counts.get("src", 0) >= 1, str((code, o.counts, lines[:6])))
    eng.wrap = _orig["wrap"]

    def vb(ctx, gl_bin, mode, *a, **k):
        if mode == "history":
            raise eng.EngineError("budget-gitleaks", "timeout")
        return _orig["run_gitleaks"](ctx, gl_bin, mode, *a, **k)
    eng.run_gitleaks = vb
    o, (code, lines) = run(r.path)
    case("R8 a scan-stage budget stops: INCONCLUSIVE 3 and no report is trusted (no counts)",
         code == 3 and not o.counts and "REASON: budget-gitleaks" in lines, str((code, o.counts, lines[:6])))
finally:
    for k, v in _orig.items():
        setattr(eng, k, v)

# --- R1-1 end to end: a secret only in a commit message is FAIL 1 with meta >= 1 ------------------------------------------
mf = fx.build_msg_token(SCRATCH)
o, (code, lines) = run(mf.path)
case("R9 a secret only in a commit message is FAIL 1 (class meta), never PASS",
     code == 1 and lines[0] == "VERDICT: FAIL" and o.counts.get("meta", 0) >= 1 and mf.tokens["ghp"] not in "\n".join(lines),
     str((code, o.counts, lines[:6])))

# --- R1-3: an unexpected exception is ERROR internal (S 2, H 7), never a traceback with exit 1 -----------------------------
import contextlib
import io
_o2 = {k: getattr(eng, k) for k in ("list_refs", "compute_reach", "acquire")}
try:
    def boom_v(*a, **k):
        raise ValueError("injected")
    def boom_k(*a, **k):
        raise KeyError("injected")
    eng.list_refs = boom_v
    o, (code, lines) = run(clean.path)
    case("R10 scan_history: an unexpected exception in the discovery stage is ERROR 2 with REASON internal, not an exception",
         code == 2 and lines[0] == "VERDICT: ERROR" and "REASON: internal" in lines, str((code, lines[:6])))
    eng.list_refs = _o2["list_refs"]
    eng.compute_reach = boom_k
    o, (code, lines) = run(clean.path)
    case("R10b scan_history: an unexpected exception in the scan stage is ERROR 2 with REASON internal",
         code == 2 and lines[0] == "VERDICT: ERROR" and "REASON: internal" in lines, str((code, lines[:6])))
    eng.compute_reach = _o2["compute_reach"]

    def run_main(argv, env_extra):
        CTR[0] += 1
        sc = os.path.join(SCRATCH, "m%d" % CTR[0])
        os.makedirs(sc)
        env = {"PATH": "/usr/bin:/bin", "HOME": sc, "LC_ALL": "C", "TMPDIR": sc, "SCAN_ENGINE_GITLEAKS": BIN}
        env.update(env_extra(sc))
        buf, err = io.StringIO(), io.StringIO()
        try:
            with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(err):
                rc = eng.main(argv, env)
            return rc, buf.getvalue(), ""
        except BaseException as e:      # a leaking exception is the defect under test
            return None, buf.getvalue(), repr(e)

    eng.scan_history = boom_k
    rc, out, leaked = run_main(["history", clean.path], lambda sc: {})
    case("R11 main (S): an unexpected exception is exit 2 with VERDICT: ERROR and REASON: internal, not a leaked exception or exit 1",
         rc == 2 and "VERDICT: ERROR" in out and "REASON: internal" in out and not leaked, str((rc, out[:200], leaked)))
    eng.scan_history = _orig_sh
    eng.acquire = boom_v
    # _main_h called directly (main's own catch-all would otherwise mask a missing one in _main_h; the SM-R13c mutant)
    CTR[0] += 1
    _sc = os.path.join(SCRATCH, "d%d" % CTR[0])
    os.makedirs(_sc)
    _buf = io.StringIO()
    try:
        with contextlib.redirect_stdout(_buf), contextlib.redirect_stderr(io.StringIO()):
            _rc = eng._main_h({}, [clean.path], {"PATH": "/usr/bin:/bin", "HOME": _sc, "LC_ALL": "C", "TMPDIR": _sc,
                                               "SCAN_ENGINE_GITLEAKS": BIN, "SCRATCH": _sc, "OUT": os.path.join(_sc, "o.tsv")})
        _leak = ""
    except BaseException as e:
        _rc, _leak = None, repr(e)
    case("R11c _main_h called directly: an unexpected exception is exit 7 with REASON internal, not a leaked exception",
         _rc == 7 and "REASON: internal" in _buf.getvalue() and not _leak, str((_rc, _buf.getvalue()[:200], _leak)))
    rc, out, leaked = run_main(["history", "--front", "H", clean.path], lambda sc: {"SCRATCH": sc, "OUT": os.path.join(sc, "o.tsv")})
    case("R11b main (H): an unexpected exception is exit 7 with VERDICT: ERROR and REASON: internal, not a leaked exception or exit 1",
         rc == 7 and "VERDICT: ERROR" in out and "REASON: internal" in out and not leaked, str((rc, out[:200], leaked)))
finally:
    for k, v in _o2.items():
        setattr(eng, k, v)
    eng.scan_history = _orig_sh

print("RESULT %d/%d" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
