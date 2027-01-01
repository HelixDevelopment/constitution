#!/usr/bin/env python3
"""tests/sync/exit0_class_matrix_run.py -- CON-537 rev 3.1 (T5a + T5b + T5c): the runner of the generated exit-0 class matrix.

For each selected cell: build the repository (exit0_class_builders), take the pre-write facts the way write_git does, run the
`before` hook, run the real git write (checkout --detach, or merge --ff-only), the `after` hook, then ask the engine
(write_settled and the table with a trace). The truth is a DERIVED REFERENCE TREE (`git archive` of the target commit, section 2.6),
never the engine: W1 (right after git) and W2 (after the post-step) compare the work tree path with the reference entry
(class and bytes; a sparse-excluded path is expected ABSENT). Verdict exit codes: 0 pass, 1 mismatch (FALSE-DONE, FALSE-REFUSAL,
LABEL), 2 BLIND (a precondition B1..B5 did not hold; never a pass). Tiers: --tier fast (T-fast, S1..S5), --tier all (T-full).
Needles (section 2.9 item 6) are run with --needle <a..g>. A run writes one JSON line per cell to --out (default: stdout).

LIMITS (stated): cells are run one by one, each with its own aging wait (no batch aging yet), so a T-fast run is serial; use
--shard I/N to split it across processes. T5c: `--reach-check FILES` checks the run files against the 30 required reach tuples (exit0_reach.py);
the committed expected-reach file and the metamorphic partner check are owed.
Usage: python3 -I tests/sync/exit0_class_matrix_run.py --tier fast [--limit N] [--shard I/N] [--only SUBSTR] [--out FILE]
Classification: universal (section 11.4.17)."""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import json
import os
import shutil
import sys
import tarfile
import tempfile
import time
import importlib.util

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, fn):
    s = importlib.util.spec_from_file_location(name, os.path.join(HERE, fn))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


S2B = _load("s2b_helpers", "test_exit0_s2b.py")  # pre_facts, git env, E (the engine under test)
E = S2B.E
B = _load("exit0_class_builders", "exit0_class_builders.py")
R = _load("exit0_reach", "exit0_reach.py")
NEEDLE = os.environ.get("CON537_NEEDLE", "")  # f / g: instrument needles (design 2.9.6); a / b / c / d / e mutate the engine copy
C = B.CELLS


def state(root, rel):
    """The state of a work-tree path, no-follow: ("absent",) | ("d",) | ("l", target) | ("f"|"x", bytes)."""
    p = os.path.join(root, rel)
    if not os.path.lexists(p):
        return ("absent",)
    if os.path.islink(p):
        return ("l", os.readlink(p))
    if os.path.isdir(p):
        return ("d",)
    with open(p, "rb") as fh:
        data = fh.read()
    return ("x" if os.stat(p).st_mode & 0o111 else "f", data)


def reference_tree(d, rev, dest):
    """DERIVED oracle (section 2.6): `git archive` of the target, extracted to ``dest``. Limits: no export-ignore / export-subst in the
    cell repositories (they define none); a gitlink is shown as an empty directory."""
    out = B.git(d, "archive", "--format=tar", rev).stdout
    os.makedirs(dest)
    tmp = os.path.join(dest + ".tar")
    with open(tmp, "wb") as fh:
        fh.write(out)
    with tarfile.open(tmp) as t:
        t.extractall(dest, filter="tar")
    os.remove(tmp)


def expected_state(cell, role, ref):
    if cell["hide"] in C.SPARSE:
        return ("absent",)  # the hide rule: an excluded path is not written
    st = state(ref, B.ROLE_PATH[role])
    if NEEDLE == "f" and st[0] == "x":  # needle f: a reference tree that ignores the mode bit
        return ("f", st[1])
    return st


def run_cell(cell, scratch):
    cid = C.cell_id(cell)
    res = {"id": cid, "class": "PASS", "notes": []}
    exp = C.expect(cell)
    if NEEDLE == "g":  # needle g: the expected W of the first affected role is deliberately wrong -> B4 must say BLIND
        r0 = exp["affected"][0]
        exp["obs"][r0] = dict(exp["obs"][r0], W="d" if exp["obs"][r0]["W"] != "d" else "absent")
    t0 = time.time()
    root = tempfile.mkdtemp(prefix="c.", dir=scratch)
    try:
        b = B.build(cell, root)
        d = b.d
        r, repo, pre_index, head0, tags, snap = S2B.pre_facts(d, b.c2, cell["age"])
        if b.before:
            b.before()
        if cell["wop"] == "merge":
            B.git(d, "checkout", "-q", "-B", "ffb", head0)
            p = B.git(d, "merge", "--quiet", "--ff-only", b.c2, check=False)
        else:
            p = B.git(d, "checkout", "--quiet", "--detach", b.c2, check=False)
        rc = p.returncode
        res["rc"] = rc
        # B5: the rc class
        want_rc = exp["rc"]
        if (want_rc == "zero" and rc != 0) or (want_rc == "nonzero" and rc == 0):
            res["class"], res["notes"] = "BLIND", ["B5 rc %s expected %s" % (rc, want_rc)]
            return res
        ref = os.path.join(root, "ref")
        reference_tree(d, b.c2, ref)
        w1 = {role: state(d, B.ROLE_PATH[role]) == expected_state(cell, role, ref) for role in exp["affected"]}
        if b.after:
            b.after()
        w2 = {role: state(d, B.ROLE_PATH[role]) == expected_state(cell, role, ref) for role in exp["affected"]}
        res["w1"], res["w2"] = w1, w2
        if rc != 0:
            if want_rc == "rc-either" or want_rc == "nonzero":
                gr = E.GitResult(True, rc, "", p.stderr.decode(), None)
                done = E.write_settled(r, repo, "merge" if cell["wop"] == "merge" else "checkout", b.c2, gr, pre_index, None, snap, tags, head0)
                if done:
                    res["class"], res["notes"] = "FALSE-DONE", ["exit-nonzero reported settled"]
                return res
        # B1 / B2: the harness produced the intended write
        old_out = cell["out"] in ("old-left", "old-back-before-write")
        # B1: the harness produced the intended write. old-left / old-back: at least one path must NOT be what git would write (the
        # old leaf is still there); every other out: every path is the reference state (the hook acts only after).
        if cell["hide"] not in C.SPARSE and cell["out"] != "target-missing":
            bad_b1 = (not any(v is False for v in w1.values())) if old_out else any(v is False for v in w1.values())
            if bad_b1:
                res["class"], res["notes"] = "BLIND", ["B1 W1 %s expected %s" % (w1, "some False" if old_out else "all True")]
                return res
        res_g = E.GitResult(True, 0, "", "", None)
        back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
        recs, _clean = E.changed_tracked_records(back.out)
        trace = []
        tbl = E.exit_zero_table_verdict(r, repo, b.c2, recs, pre_index, snap, tags, head0, trace=trace)
        settled = E.write_settled(r, repo, "checkout", b.c2, res_g, pre_index, None, snap, tags, head0)
        res["table"], res["settled"] = tbl["verdict"], settled
        res["trace"] = [(t[0].decode("utf-8", "replace"), {k: t[1].get(k) for k in "QTWIKGHX"}, t[3], t[4], t[5]) for t in trace]
        # B3 affected set
        got = sorted(t[0] for t in res["trace"])
        want = sorted(B.ROLE_PATH[r_] for r_ in exp["affected"])
        if got != want:
            res["class"], res["notes"] = "BLIND", ["B3 affected %s expected %s" % (got, want)]
            return res
        # B4 observation reached
        bad = []
        for role in exp["affected"]:
            ob = exp["obs"][role]
            t = [x for x in res["trace"] if x[0] == B.ROLE_PATH[role]][0][1]
            for k_eng, k_exp in (("Q", "Qraw"), ("T", "T"), ("W", "W"), ("K", "K"), ("G", "G")):
                if k_exp in ("W", "T"):
                    ev = {"x": "f"}.get(t[k_eng], t[k_eng])
                    xv = {"x": "f"}.get(ob[k_exp], ob[k_exp])
                else:
                    ev, xv = t[k_eng], ob[k_exp]
                if ev != xv:
                    bad.append("%s %s engine=%s expected=%s" % (role, k_eng, t[k_eng], ob[k_exp]))
        if bad:
            res["class"], res["notes"] = "BLIND", ["B4 " + "; ".join(bad)]
            return res
        # verdict class
        er = C.er_entry(cell)
        exp_done = all(w2.values())
        if er is not None and er[1] in ("done", "not-done", "failed", "unsettled"):
            exp_done = er[1] == "done"
            if er[1] == "unsettled" and tbl["verdict"] != "unsettled" and not settled:
                res["class"], res["notes"] = "LABEL", ["ER pins unsettled, engine %s" % tbl["verdict"]]
        res["expected"], res["er"] = "done" if exp_done else "not-done", er[0] if er else None
        if settled and not exp_done:
            res["class"], res["notes"] = "FALSE-DONE", ["expected not-done (%s)" % (er[0] if er else "W2")]
        elif not settled and exp_done:
            res["class"], res["notes"] = "FALSE-REFUSAL", ["expected done"]
        elif er is not None and er[1] == "failed" and tbl["verdict"] != "failed":
            res["class"], res["notes"] = "LABEL", ["ER pins failed, engine %s" % tbl["verdict"]]
        return res
    except Exception as e:  # an instrument error is BLIND, never a pass
        res["class"], res["notes"] = "BLIND", ["instrument %s: %s" % (type(e).__name__, e)]
        return res
    finally:
        res["secs"] = round(time.time() - t0, 2)
        for dp, dns, _f in os.walk(root):
            for dn in dns:
                try:
                    os.chmod(os.path.join(dp, dn), 0o755)
                except OSError:
                    pass
        if os.path.basename(root).startswith("c.") and os.path.dirname(root) == scratch:
            shutil.rmtree(root, ignore_errors=True)


def select(tier, only, shard):
    cs = [c for c, _ in C.t_fast()] if tier == "fast" else [c for c in C.cells() if C.classify(c) is None]
    if only:
        cs = [c for c in cs if only in C.cell_id(c)]
    if shard:
        i, n = shard
        cs = cs[i::n]
    return cs


# needles (design 2.9.6): (engine text anchor, replacement, cell selector, class that MUST appear). a-e mutate a copy of the engine and re-run
# the matrix on a small subset (needle c: without MD-RM, `rm-f x userdel-d1 x foreign-edit` reads R2p other = done; the deviations are load-bearing, review r1 F-3); f and g mutate the instrument (CON537_NEEDLE). Every needle must produce its class or the matrix is blind.
NEEDLES = {
    "a": ('        o, prefix = dict(o, Q="real"), "EQ1:"', '        return "unsettled", "NEEDLE-a"', "mod|userdel-d1|none|none|checkout|aged|ok", "FALSE-REFUSAL"),
    "b": ("    return exit0_aggregate([(p, verdicts[p]) for p in affected])", '    return {"verdict": "done", "path": None}',
          "mod|present|none|none|checkout|aged|old-back-before-write", "FALSE-DONE"),
    "c": ("        for name, cond, verdict in MISSING_DEVIATIONS:", "        for name, cond, verdict in ():",
          "rm-f|userdel-d1|none|none|checkout|aged|foreign-edit", "FALSE-DONE"),
    "d": ('("R5h", {"T": _FXL, "W": "=T", "I": ("changed", "none"), "K": ("hidden", "unknown")}, "compare-strict"),',
          '("R5h", {"T": _FXL, "W": "=T", "I": ("changed", "none"), "K": ("hidden", "unknown")}, "done"),',
          "mod|leaf-only-deleted|hand-skip-worktree|none|checkout|aged|foreign-edit", "FALSE-DONE"),
    "e": ("    if pre_blob is not None and oid == pre_blob:", "    if False:", "mod|present|none|none|checkout|aged|old-back-before-write", "FALSE-DONE"),
    "f": (None, None, "mode-fx|present|none|none|checkout|aged|ok", "BLIND"),
    "g": (None, None, "mod|present|none|none|checkout|aged|ok", "BLIND"),
}


def needle(name):
    """Run one needle; 0 = it produced its class (the matrix can see this defect class), 1 = it did not (the matrix is blind to it)."""
    anchor, repl, only, want = NEEDLES[name]
    import subprocess
    env = dict(os.environ, CON537_NEEDLE=name)
    tmp = tempfile.mkdtemp(prefix="con537nd.")
    try:
        if anchor is not None:
            src = open(S2B.ENGINE).read()
            if src.count(anchor) != 1:
                print("needle %s: anchor count %d (must be 1)" % (name, src.count(anchor)), file=sys.stderr)
                return 1
            mp = os.path.join(tmp, "engine_needle.py")
            open(mp, "w").write(src.replace(anchor, repl))
            env["SYNC_ENGINE_PY"] = mp
        outf = os.path.join(tmp, "n.jsonl")
        subprocess.run([sys.executable, "-I", os.path.abspath(__file__), "--tier", "all", "--only", only, "--out", outf], env=env,
                       capture_output=True, text=True)
        rows = [json.loads(l) for l in open(outf)] if os.path.exists(outf) else []
        got = sum(1 for r in rows if r["class"] == want)
        print("needle %s: cells=%d want=%s got=%d" % (name, len(rows), want, got), file=sys.stderr)
        return 0 if rows and got > 0 else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def reach_check(files):
    rows = [json.loads(l) for f in files for l in open(f)]
    miss = R.missing(rows)
    print("reach: observed=%d required=%d missing=%d %s" % (len(R.observed(rows)), len(R.REQUIRED), len(miss), miss), file=sys.stderr)
    return 1 if miss else 0


def main(argv):
    if argv[:1] == ["--needle"]:
        return needle(argv[1])
    if argv[:1] == ["--reach-check"]:
        return reach_check(argv[1:])
    a = dict(tier="fast", limit=None, only=None, shard=None, out=None)
    it = iter(argv)
    for x in it:
        if x == "--tier":
            a["tier"] = next(it)
        elif x == "--limit":
            a["limit"] = int(next(it))
        elif x == "--only":
            a["only"] = next(it)
        elif x == "--shard":
            i, n = next(it).split("/")
            a["shard"] = (int(i), int(n))
        elif x == "--out":
            a["out"] = next(it)
        else:
            print("exit0_class_matrix_run: unknown argument %r (see the module docstring for the usage)" % x, file=sys.stderr)
            return 64
    cs = select(a["tier"], a["only"], a["shard"])[: a["limit"]]
    scratch = tempfile.mkdtemp(prefix="con537mx.")
    out = open(a["out"], "w") if a["out"] else sys.stdout
    counts, rc = {}, 0
    t0 = time.time()
    try:
        for c in cs:
            r = run_cell(c, scratch)
            counts[r["class"]] = counts.get(r["class"], 0) + 1
            out.write(json.dumps(r, sort_keys=True) + "\n")
            out.flush()
    finally:
        shutil.rmtree(scratch, ignore_errors=True)
    secs = time.time() - t0
    print("cells=%d %s wall=%.1fs per_cell=%.2fs" % (len(cs), counts, secs, secs / max(1, len(cs))), file=sys.stderr)
    if counts.get("BLIND"):
        return 2
    return 1 if any(counts.get(k) for k in ("FALSE-DONE", "FALSE-REFUSAL", "LABEL")) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
