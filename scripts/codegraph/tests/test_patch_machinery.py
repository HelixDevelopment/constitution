#!/usr/bin/env python3
# ============================================================================
# test_patch_machinery.py — RED/GREEN cases for the runner-patch MACHINERY of
# fk_index_patch.py (anchor uniqueness, reuse validation, default patch set).
# ============================================================================
# Purpose   Reproduces three review findings against a TINY fake platform
#           package (a few KiB, built under a temp dir), so no real CodeGraph
#           bundle is copied:
#             P1  fkidx1 anchors must be UNIQUE: a commented duplicate or a
#                 duplicated list declaration must refuse (exit 2, no runner)
#             P2  the reuse (REUSED) path must verify the WHOLE runner tree and
#                 an executable launcher, not only the edited files
#             P3  the default patch set is EXACTLY the tested subset
#                 (fkidx1,resolve1,resolve2); lockfix1/datafrag1 stay
#                 selectable by name (P3c); P3b: a BARE run on the REAL
#                 installed package builds that runner (SKIP with a reason
#                 when the real package cannot be resolved)
#             P4  minor: stale <dst>.partial (dir or file) removed on REUSED;
#                 a corrupt or non-object receipt refusal names --force
#             (P2g/P2h/P4d/P4e are the review round-1 cases X1-X4: symlink,
#             exec bit on a non-launcher, .partial file, `[]` receipt;
#             P2i/P2j are the round-2 cases X6/X7: a directory symlink and a
#             retargeted shipped symlink)
#             P5  the skip contract: a forced P3b skip exits 77 with a counted
#                 summary line ending reason=topology_unsupported
# Usage     python3 test_patch_machinery.py            (exit 0 = all PASS, 1 = a FAIL,
#                                                     77 = no FAIL but a case SKIPped, reason=topology_unsupported)
#           PATCH_TOOL_ROOT=<dir> python3 ...          (test a copied/mutated tool)
# Inputs    PATCH_TOOL_ROOT (default: this file's parent's parent)
# Outputs   one PASS/FAIL line per case on stdout; exit 1 on any FAIL
# Side effects  temp dirs only (removed on exit)
# Dependencies  python3 stdlib
# ============================================================================
import fcntl
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.environ.get("PATCH_TOOL_ROOT") or os.path.dirname(
    os.path.dirname(os.path.abspath(__file__))
)
TOOL = os.path.join(ROOT, "fk_index_patch.py")

SCHEMA = """CREATE TABLE IF NOT EXISTS nodes (
  id TEXT PRIMARY KEY
);
CREATE TABLE IF NOT EXISTS edges (
  source TEXT,
  other TEXT,
  FOREIGN KEY (source) REFERENCES nodes(id)
);
CREATE INDEX IF NOT EXISTS idx_edges_source ON edges(source);
CREATE INDEX IF NOT EXISTS idx_edges_other ON edges(other);
"""
PARSE_LIST = """  static BULK_PARSE_INDEX_NAMES = [
    'idx_edges_source',
    'idx_edges_other',
  ];
"""
DBJS_TMPL = """db.pragma('foreign_keys = ON');
{pre}class Db {{
{parse}  static BULK_REF_INDEX_NAMES = [
    'idx_edges_other',
  ];
  static BULK_EDGE_INDEX_NAMES = [
    'idx_edges_other',
  ];
}}
"""

FAILS = []
SKIPS = []
PASSES = []


def check(cid, ok, msg):
    print(f"{'PASS' if ok else 'FAIL'} {cid}: {msg}")
    (PASSES if ok else FAILS).append(cid)


def make_pkg(base, pre="", parse=PARSE_LIST):
    src = os.path.join(base, "pkg")
    os.makedirs(os.path.join(src, "lib", "dist", "db"))
    os.makedirs(os.path.join(src, "bin"))
    files = {
        "package.json": json.dumps({"version": "9.9.9"}),
        "lib/dist/db/schema.sql": SCHEMA,
        "lib/dist/db/index.js": DBJS_TMPL.format(pre=pre, parse=parse),
        "lib/dist/db/queries.js": "const q = 'INSERT OR REPLACE INTO nodes (id) VALUES (?)';\n",
        "lib/dist/other.js": "module.exports = 42;\n" * 20,
        "bin/codegraph": "#!/bin/sh\necho stub\n",
    }
    for rel, text in files.items():
        with open(os.path.join(src, rel), "w") as fh:
            fh.write(text)
    os.chmod(os.path.join(src, "bin", "codegraph"), 0o755)
    return src


def run(src, dst, *extra):
    p = subprocess.run(
        [
            sys.executable,
            TOOL,
            "--src",
            src,
            "--dst",
            dst,
            "--patches",
            "fkidx1",
            *extra,
        ],
        capture_output=True,
        text=True,
        timeout=120,
        check=False,
    )
    return p.returncode, p.stdout, p.stderr


def status(out):
    try:
        return json.loads(out).get("status")
    except Exception:  # noqa: BLE001
        return None


def case_p1(base):
    # baseline: a clean package builds and the keep-index leaves the parse list
    src = make_pkg(os.path.join(base, "p1a"))
    dst = os.path.join(base, "p1a", "run")
    rc, _out, _err = run(src, dst)
    if rc == 0:
        with open(os.path.join(dst, "lib/dist/db/index.js")) as _fh:
            txt = _fh.read()
    else:
        txt = ""
    check(
        "P1a",
        rc == 0 and "'idx_edges_source'" not in txt.split("BULK_REF")[0],
        f"clean package builds and drops idx_edges_source from the parse list (rc={rc})",
    )
    # commented duplicate of the list anchor BEFORE the real one
    src = make_pkg(
        os.path.join(base, "p1b"),
        pre="// static BULK_PARSE_INDEX_NAMES = ['idx_edges_source', 'idx_edges_other'];\n",
    )
    dst = os.path.join(base, "p1b", "run")
    rc, _out, _err = run(src, dst)
    check(
        "P1b",
        rc == 2 and not os.path.exists(dst),
        f"commented duplicate list anchor refuses with no runner (rc={rc}, dst_exists={os.path.exists(dst)})",
    )
    # duplicated real declaration
    src = make_pkg(os.path.join(base, "p1c"), parse=PARSE_LIST + PARSE_LIST)
    dst = os.path.join(base, "p1c", "run")
    rc, _out, _err = run(src, dst)
    check(
        "P1c",
        rc == 2 and not os.path.exists(dst),
        f"duplicated list declaration refuses with no runner (rc={rc}, dst_exists={os.path.exists(dst)})",
    )
    # CON-170 / review I1-2: a commented OPENER with NO closer merges into ONE regex match with the real list,
    # so a count of matches says "exactly once" while two openers exist. The openers must be counted instead.
    src = make_pkg(
        os.path.join(base, "p1d"), pre="// static BULK_PARSE_INDEX_NAMES = [\n"
    )
    dst = os.path.join(base, "p1d", "run")
    rc, _out, _err = run(src, dst)
    check(
        "P1d",
        rc == 2 and not os.path.exists(dst),
        f"commented OPENER without a closer refuses with no runner (rc={rc}, dst_exists={os.path.exists(dst)})",
    )


def case_p2(base):
    src = make_pkg(os.path.join(base, "p2"))
    dst = os.path.join(base, "p2", "run")
    rc, out, _ = run(src, dst)
    check("P2a", rc == 0 and status(out) == "CREATED", f"first build CREATED (rc={rc})")
    rc, out, _ = run(src, dst)
    check(
        "P2b",
        rc == 0 and status(out) == "REUSED",
        f"untouched runner is REUSED (status={status(out)})",
    )
    # truncate a NON-edited file in the runner
    other = os.path.join(dst, "lib/dist/other.js")
    open(other, "w").close()
    rc, out, _ = run(src, dst)
    check(
        "P2c",
        rc == 0 and status(out) != "REUSED" and os.path.getsize(other) > 0,
        f"truncated non-edited file is NOT reused and gets rebuilt (status={status(out)}, size={os.path.getsize(other)})",
    )
    # delete the launcher
    os.remove(os.path.join(dst, "bin", "codegraph"))
    rc, out, _ = run(src, dst, "--print-bin")
    path = out.strip()
    check(
        "P2d",
        rc == 0 and os.path.isfile(path) and os.access(path, os.X_OK),
        f"--print-bin never prints a missing launcher (rc={rc}, exists={os.path.isfile(path)})",
    )
    # an EXTRA file planted in the runner
    with open(os.path.join(dst, "lib/dist/planted.js"), "w") as _fh:
        _fh.write("x")
    rc, out, _ = run(src, dst)
    check(
        "P2e",
        rc == 0
        and status(out) != "REUSED"
        and not os.path.exists(os.path.join(dst, "lib/dist/planted.js")),
        f"a planted extra file is NOT reused (status={status(out)})",
    )
    # legacy receipt (no 'patches') with a deleted launcher
    rcp = os.path.join(dst, "RUNNER_RECEIPT.json")
    with open(rcp) as _fh:
        rj = json.load(_fh)
    legacy = {
        k: rj[k]
        for k in ("patch_id", "source_dbjs_sha256", "patched_dbjs_sha256")
        if k in rj
    }
    with open(rcp, "w") as _fh:
        json.dump(legacy, _fh)
    if os.path.lexists(os.path.join(dst, "bin", "codegraph")):
        os.remove(os.path.join(dst, "bin", "codegraph"))
    rc, out, _ = run(src, dst, "--print-bin")
    path = out.strip()
    check(
        "P2f",
        rc == 0 and os.path.isfile(path) and os.access(path, os.X_OK),
        f"legacy receipt + missing launcher is not reused (rc={rc}, exists={os.path.isfile(path)})",
    )
    # review round 1 X1: a planted SYMLINK in the runner tree is not reused (the manifest must see links)
    src = make_pkg(os.path.join(base, "p2g"))
    dst = os.path.join(base, "p2g", "run")
    run(src, dst)
    os.symlink("/etc/hostname", os.path.join(dst, "lib", "dist", "planted_link.js"))
    rc, out, _ = run(src, dst)
    check(
        "P2g",
        rc == 0
        and status(out) == "CREATED"
        and not os.path.lexists(os.path.join(dst, "lib/dist/planted_link.js")),
        f"a planted symlink is NOT reused (status={status(out)})",
    )
    # review round 1 X2: an exec bit added to a file that is not the launcher is not reused
    src = make_pkg(os.path.join(base, "p2h"))
    dst = os.path.join(base, "p2h", "run")
    run(src, dst)
    other = os.path.join(dst, "lib", "dist", "other.js")
    os.chmod(other, 0o755)
    rc, out, _ = run(src, dst)
    check(
        "P2h",
        rc == 0 and status(out) == "CREATED" and not os.access(other, os.X_OK),
        f"an exec-bit change on a non-launcher file is NOT reused (status={status(out)})",
    )
    # review round 2 X6 (mutant N1a): a planted DIRECTORY symlink is not reused (the manifest must list
    # symlinked directories, which os.walk reports in dirnames, not in filenames)
    src = make_pkg(os.path.join(base, "p2i"))
    dst = os.path.join(base, "p2i", "run")
    run(src, dst)
    os.symlink("/etc", os.path.join(dst, "lib", "dist", "planted_dir"))
    rc, out, _ = run(src, dst)
    check(
        "P2i",
        rc == 0
        and status(out) == "CREATED"
        and not os.path.lexists(os.path.join(dst, "lib/dist/planted_dir")),
        f"a planted directory symlink is NOT reused (status={status(out)})",
    )
    # review round 2 X7 (mutant N1b): a symlink the SOURCE package ships, retargeted in the runner, is not
    # reused (the manifest must record each link's target, not only that a link exists)
    src = make_pkg(os.path.join(base, "p2j"))
    os.symlink("other.js", os.path.join(src, "lib", "dist", "alias.js"))
    dst = os.path.join(base, "p2j", "run")
    run(src, dst)
    link = os.path.join(dst, "lib", "dist", "alias.js")
    shipped = os.path.islink(link) and os.readlink(link) == "other.js"
    os.unlink(link)
    os.symlink("/etc/hostname", link)
    rc, out, _ = run(src, dst)
    target = os.readlink(link) if os.path.islink(link) else None
    check(
        "P2j",
        shipped and rc == 0 and status(out) == "CREATED" and target == "other.js",
        f"a retargeted shipped symlink is NOT reused (shipped={shipped}, status={status(out)}, target={target!r})",
    )
    # CON-176 / review round 3 PM3-1 (reviewer mutant RP3): the manifest must pin the LAUNCHER'S CONTENT, not only
    # its presence and its exec bit — P2d only deletes the launcher, so a launcher that is rewritten while staying
    # executable survived. Rewrite the launcher, expect a rebuild and the SOURCE content back.
    src = make_pkg(os.path.join(base, "p2k"))
    dst = os.path.join(base, "p2k", "run")
    run(src, dst)
    launcher = os.path.join(dst, "bin", "codegraph")
    with open(os.path.join(src, "bin", "codegraph")) as _fh:
        want = _fh.read()
    with open(launcher, "w") as _fh:
        _fh.write("#!/bin/sh\necho hijacked\n")
    os.chmod(launcher, 0o755)
    rc, out, _ = run(src, dst)
    if os.path.isfile(launcher):
        with open(launcher) as _fh:
            got = _fh.read()
    else:
        got = None
    check(
        "P2k",
        rc == 0 and status(out) == "CREATED" and got == want,
        f"a REWRITTEN (still executable) launcher is NOT reused (status={status(out)}, restored={got == want})",
    )


def case_p3():
    code = (
        "import sys; sys.dont_write_bytecode=True; sys.path.insert(0, sys.argv[1]); import runner_patches as r;"
        "print(','.join(m.PATCH_ID for m in r.load()))"
    )
    p = subprocess.run(
        [sys.executable, "-c", code, ROOT], capture_output=True, text=True, check=False
    )
    got = p.stdout.strip()
    check(
        "P3",
        got == "fkidx1,resolve1,resolve2",
        f"default patch set is exactly fkidx1,resolve1,resolve2 (got '{got}')",
    )
    # the untested patches stay selectable BY NAME (opt-in), they are only out of the default
    code = (
        "import sys; sys.dont_write_bytecode=True; sys.path.insert(0, sys.argv[1]); import runner_patches as r;"
        "print(','.join(m.PATCH_ID for m in r.load(['fkidx1', 'lockfix1', 'datafrag1'])))"
    )
    p = subprocess.run(
        [sys.executable, "-c", code, ROOT], capture_output=True, text=True, check=False
    )
    got = p.stdout.strip()
    check(
        "P3c",
        got == "fkidx1,lockfix1,datafrag1",
        f"lockfix1 and datafrag1 remain selectable by name (got '{got}', rc={p.returncode})",
    )


def case_p3b(base):
    # A BARE run (no --patches) on the REAL installed platform package must not refuse
    # (operator decision 2026-11-05, Option A). Needs the real package: when it cannot be
    # resolved the case is SKIP with a reason, never a PASS.
    code = (
        "import sys; sys.dont_write_bytecode=True; sys.path.insert(0, sys.argv[1]); import fk_index_patch as m;"
        "print(m.default_src())"
    )
    p = subprocess.run(
        [sys.executable, "-c", code, ROOT], capture_output=True, text=True, check=False
    )
    src = p.stdout.strip()
    if (
        os.environ.get("PATCH_MACH_FORCE_P3B_SKIP") == "1"
    ):  # test hook for P5 only: exercise the skip path
        src = ""
    if (
        p.returncode != 0
        or not src
        or not os.path.isfile(os.path.join(src, "package.json"))
    ):
        # reason topology_unsupported (review I1-7): the real package is a third-party install on the host,
        # not a build output of this project, so artifact_not_yet_built was the wrong code (section 11.4.69)
        print(
            f"SKIP P3b: topology_unsupported: real codegraph platform package not installed or not resolvable (rc={p.returncode})"
        )
        SKIPS.append("P3b")
        return
    with open(os.path.join(src, "package.json")) as _fh:
        ver = json.load(_fh).get("version")
    dst = os.path.join(base, "p3b", "run")
    q = subprocess.run(
        [sys.executable, TOOL, "--src", src, "--dst", dst],
        capture_output=True,
        text=True,
        timeout=600,
        check=False,
    )
    key = ""
    try:
        key = json.loads(q.stdout).get("runner_key", "")
    except Exception:  # noqa: BLE001 — a malformed receipt is a FAIL below, never a crash
        key = ""
    check(
        "P3b",
        q.returncode == 0 and key == f"{ver}-fkidx1-resolve1-resolve2",
        f"bare run on the real package {ver} builds the default runner (rc={q.returncode}, key='{key}', "
        f"out={q.stdout.strip()[:160]!r})",
    )


def case_p4(base):
    src = make_pkg(os.path.join(base, "p4"))
    dst = os.path.join(base, "p4", "run")
    run(src, dst)
    os.makedirs(dst + ".partial")
    rc, out, _ = run(src, dst)
    check(
        "P4a",
        rc == 0 and status(out) == "REUSED" and not os.path.exists(dst + ".partial"),
        f"stale .partial removed on REUSED (status={status(out)}, partial={os.path.exists(dst + '.partial')})",
    )
    with open(os.path.join(dst, "RUNNER_RECEIPT.json"), "w") as _fh:
        _fh.write("{corrupt")
    rc, out, err = run(src, dst)
    check(
        "P4b",
        rc == 2 and "--force" in err,
        f"corrupt receipt refuses and names --force (rc={rc})",
    )
    rc, out, err = run(src, dst, "--force")
    check(
        "P4c",
        rc == 0 and status(out) == "CREATED",
        f"--force rebuilds over a corrupt receipt (rc={rc})",
    )
    # review round 1 X3: a stale <dst>.partial that is a regular FILE is removed on REUSED too
    with open(dst + ".partial", "w") as _fh:
        _fh.write("stale\n")
    rc, out, _ = run(src, dst)
    check(
        "P4d",
        rc == 0 and status(out) == "REUSED" and not os.path.lexists(dst + ".partial"),
        f"stale .partial FILE removed on REUSED (status={status(out)}, left={os.path.lexists(dst + '.partial')})",
    )
    # review round 1 X4: a receipt that is valid JSON but not an object refuses and names --force
    with open(os.path.join(dst, "RUNNER_RECEIPT.json"), "w") as _fh:
        _fh.write("[]\n")
    rc, out, err = run(src, dst)
    check(
        "P4e",
        rc == 2 and "--force" in err and status(out) is None,
        f"a non-object receipt ([]) refuses and names --force (rc={rc})",
    )
    # CON-171 / review I1-3: the REUSED path must NOT delete a <dst>.partial that a CONCURRENT --force build of the
    # same key is filling. The lock is the evidence: while the test holds <dst>.build.lock, a REUSED run leaves the
    # partial alone; once the lock is free the stale partial is removed again (P4a/P4d above still hold).
    src = make_pkg(os.path.join(base, "p4f"))
    dst = os.path.join(base, "p4f", "run")
    run(src, dst)
    os.makedirs(dst + ".partial")
    fd = os.open(dst + ".build.lock", os.O_CREAT | os.O_RDWR, 0o644)
    fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    try:
        rc, out, _ = run(src, dst)
        held = status(out) == "REUSED" and os.path.isdir(dst + ".partial")
    finally:
        os.close(fd)
    rc2, out2, _ = run(src, dst)
    check(
        "P4f",
        rc == 0
        and held
        and rc2 == 0
        and status(out2) == "REUSED"
        and not os.path.exists(dst + ".partial"),
        f"a .partial held by a live build lock is left alone; a released one is removed (held={held}, "
        f"after={os.path.exists(dst + '.partial')})",
    )


def case_p5():
    # review I1-6 (mutant N1c): pin the skip contract the full-suite runner relies on. A child run of this
    # file with P3b forced to skip must exit 77 and end in a counted summary line with reason=topology_unsupported;
    # exit 0, or a line without the reason, would be judged PASS by the runner's parser.
    if os.environ.get("PATCH_MACH_CHILD") == "1":
        return
    env = dict(os.environ, PATCH_MACH_FORCE_P3B_SKIP="1", PATCH_MACH_CHILD="1")
    p = subprocess.run(
        [sys.executable, os.path.abspath(__file__)],
        capture_output=True,
        text=True,
        env=env,
        timeout=600,
        check=False,
    )
    lines = [ln for ln in p.stdout.splitlines() if ln.strip()]
    last = lines[-1] if lines else ""
    check(
        "P5",
        p.returncode == 77
        and last.startswith("SUMMARY ")
        and " skip=1 " in last
        and "(skipped: P3b)" in last
        and last.endswith(" reason=topology_unsupported"),
        f"a forced P3b skip exits 77 with a counted reason line (rc={p.returncode}, last={last!r})",
    )


def main():
    base = tempfile.mkdtemp(prefix="cg_patch_mach.")
    try:
        for name, fn in (
            ("P1", lambda: case_p1(base)),
            ("P2", lambda: case_p2(base)),
            ("P3", case_p3),
            ("P3b", lambda: case_p3b(base)),
            ("P4", lambda: case_p4(base)),
            ("P5", case_p5),
        ):
            try:
                fn()
            except Exception as exc:  # noqa: BLE001  a crashing case is a FAIL, never a silent skip
                check(name + "-crash", False, f"{type(exc).__name__}: {exc}")
    finally:
        shutil.rmtree(base, ignore_errors=True)
    # One summary shape the full-suite runner's structural parser reads (review I6-3): counters only, ids in
    # parentheses. A FAIL exits 1; a SKIP with no FAIL exits 77 with its reason (the unit is a SKIP, never a
    # green PASS, because a skipped case was not run); all PASS exits 0.
    npass = len(PASSES)
    ids = "; ".join(
        x
        for x in (
            ("failed: " + " ".join(FAILS)) if FAILS else "",
            ("skipped: " + " ".join(SKIPS)) if SKIPS else "",
        )
        if x
    )
    line = f"SUMMARY pass={npass} fail={len(FAILS)} skip={len(SKIPS)}" + (
        f" ({ids})" if ids else ""
    )
    if FAILS:
        print(line)
        return 1
    if SKIPS:
        print(line + " reason=topology_unsupported")
        return 77
    print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
