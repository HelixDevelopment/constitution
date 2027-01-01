#!/usr/bin/env python3
"""test_scan_host_literals_base.py — unit test of the base-ref helpers of scan_host_literals.py (review r7 N3, N7).

Purpose: pins every branch of `legacy_keys` (the exact legacy 3-column format of a base-ref baseline, anything else
refused) and of `base_counts` (the literal counts of the baselined files at --base-ref) to an exact value: the parsed
key set or the refusal reason, the Counter, or the BLIND reason string. Review r7 sweep: also `write_baseline` with an
old file that is missing or not UTF-8, the usage exit 64, and `_safe_main` (a crash is BLIND 2, a SystemExit passes). The error branches of `base_counts` that no
git repository produces on demand (cat-file failing, a truncated answer, a short blob, an ambiguous name) are driven
by a stub `git` placed first on PATH; this is a UNIT test (§11.4.27: a stub is allowed here and only here). The
integration layer is the gate's fixture test, scripts/gates/cm_host_limits_derived_mutation_test.sh (G41-G58), which
runs real git repositories.
Usage: python3 scripts/host_limits/test_scan_host_literals_base.py
Exit codes: 0 every case passed; 1 at least one case failed (each failure is printed with got and want).
Side effects: a private temporary directory (removed on exit); no network; the caller's PATH is changed only inside
this process.
Cross-refs: scripts/host_limits/scan_host_literals.py · docs/scripts/cm_host_limits_derived.md · §11.4.201, §11.4.27.
"""
from __future__ import annotations

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import contextlib
import importlib.util
import io
import os
import subprocess
import sys
import tempfile
from collections import Counter

sys.dont_write_bytecode = True   # no __pycache__ next to the scanner
HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = importlib.util.spec_from_file_location("scan_host_literals", os.path.join(HERE, "scan_host_literals.py"))
SH = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SH)

fails = 0
cases = 0


def check(name, got, want):
    global fails, cases
    cases += 1
    if got != want:
        fails += 1
        print(f"FAIL {name}\n  got:  {got!r}\n  want: {want!r}")
    else:
        print(f"PASS {name}")


# ── legacy_keys: only the exact legacy format is accepted ────────────────────────────────────────────────────────
K = "scripts/a.sh\ttimeout\ttimeout 30 x"   # host-limit: test-fixture baseline key text
check("legacy: rows, a comment and a blank line", SH.legacy_keys(f"# c\n\n{K}\nscripts/b.sh\tsleep\tsleep 5\n"),  # host-limit: test-fixture baseline key text
      ({K, "scripts/b.sh\tsleep\tsleep 5"}, None))  # host-limit: test-fixture baseline key text
check("legacy: four fields refused", SH.legacy_keys(f"{K}\t1\n"), (None, "row 1 has 4 field(s), not 3 non-empty ones"))
check("legacy: two fields refused", SH.legacy_keys("scripts/a.sh\ttimeout\n"), (None, "row 1 has 2 field(s), not 3 non-empty ones"))
check("legacy: an empty field refused", SH.legacy_keys("scripts/a.sh\t\tx\n"), (None, "row 1 has 3 field(s), not 3 non-empty ones"))
check("legacy: a blank field refused", SH.legacy_keys("scripts/a.sh\t \tx\n"), (None, "row 1 has 3 field(s), not 3 non-empty ones"))
check("legacy: a repeated row refused", SH.legacy_keys(f"{K}\n# between\n{K}\n"), (None, "row 3 repeats an earlier row"))
check("legacy: empty text is an empty set", SH.legacy_keys("# only a comment\n"), (set(), None))

# ── base_counts against a stub git ──────────────────────────────────────────────────────────────────────────────
tmp = tempfile.TemporaryDirectory()
root = os.path.join(tmp.name, "root")
os.makedirs(os.path.join(root, "scripts"))
binp = os.path.join(tmp.name, "bin")
os.makedirs(binp)
with open(os.path.join(binp, "git"), "w") as fh:
    fh.write("#!/usr/bin/env python3\n"
             "import os, sys\n"
             "sys.stdin.buffer.read()\n"
             "sys.stdout.buffer.write(open(os.environ['STUB_OUT'], 'rb').read())\n"
             "sys.stderr.write(os.environ.get('STUB_ERR', ''))\n"
             "sys.exit(int(os.environ.get('STUB_RC', '0')))\n")
os.chmod(os.path.join(binp, "git"), 0o755)
os.environ["PATH"] = binp + os.pathsep + os.environ.get("PATH", "")
stub_out = os.path.join(tmp.name, "out")
os.environ["STUB_OUT"] = stub_out
A = "timeout 30 curl -s http://example.invalid\n"   # host-limit: test-fixture scanned source line
KA = "scripts/a.sh\ttimeout\ttimeout 30 curl -s http://example.invalid"   # host-limit: test-fixture key of that line


def stub(out: bytes, rc: int = 0, err: str = ""):
    with open(stub_out, "wb") as fh:
        fh.write(out)
    os.environ["STUB_RC"] = str(rc)
    os.environ["STUB_ERR"] = err


def blob(data: bytes) -> bytes:
    return b"0123abcd blob %d\n" % len(data) + data + b"\n"


def put(path, data: bytes | None):
    fp = os.path.join(root, path)
    if data is None:
        if os.path.exists(fp):
            os.remove(fp)
        return
    with open(fp, "wb") as fh:
        fh.write(data)


stub(b"", rc=128, err="fatal: not a git repository\n")
check("base_counts: cat-file exit != 0 is BLIND", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (None, "git cat-file --batch exit 128: fatal: not a git repository"))
stub(b"", rc=128)
check("base_counts: cat-file exit != 0 without stderr", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (None, "git cat-file --batch exit 128: "))
stub(b"B:scripts/a.sh missing\n")
check("base_counts: answer ends early is BLIND", SH.base_counts(root, "B", ["scripts/a.sh", "scripts/b.sh"], {}),
      (None, "git cat-file --batch output ended before scripts/b.sh"))
stub(b"B:scripts/a.sh missing\n")
check("base_counts: a path absent at the base counts 0", SH.base_counts(root, "B", ["scripts/a.sh"], {"scripts/a.sh": Counter({KA: 7})}),
      (Counter(), None))
stub(b"0123abcd tree 30\n" + b"x" * 30 + b"\n")
check("base_counts: a tree is BLIND", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (None, "scripts/a.sh at B: unexpected git cat-file answer '0123abcd tree 30'"))
stub(b"B:scripts/a.sh ambiguous\n")
check("base_counts: an ambiguous name is BLIND", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (None, "scripts/a.sh at B: unexpected git cat-file answer 'B:scripts/a.sh ambiguous'"))
stub(b"0123abcd blob x\n")
check("base_counts: a non-numeric size is BLIND", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (None, "scripts/a.sh at B: unexpected git cat-file answer '0123abcd blob x'"))
stub(b"0123abcd blob 10\nabc")
check("base_counts: a short blob is BLIND", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (None, "scripts/a.sh at B: short blob (3 of 10 bytes)"))
put("scripts/a.sh", A.encode())
stub(blob(A.encode()))
check("base_counts: byte-identical file reuses the current counts", SH.base_counts(root, "B", ["scripts/a.sh"], {"scripts/a.sh": Counter({KA: 7})}),
      (Counter({KA: 7}), None))
put("scripts/a.sh", b"# changed\n" + A.encode())
stub(blob(A.encode() + A.encode()))
check("base_counts: a changed file is scanned at the base", SH.base_counts(root, "B", ["scripts/a.sh"], {"scripts/a.sh": Counter({KA: 7})}),
      (Counter({KA: 2}), None))
put("scripts/a.sh", None)
stub(blob(A.encode()))
check("base_counts: a file absent in the work tree is scanned at the base", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (Counter({KA: 1}), None))
put("scripts/a.sh", b"x\n")
big = b"#" * 1_000_001
stub(blob(big))
check("base_counts: an oversize changed base blob is BLIND", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (None, "scripts/a.sh at B: 1000001 bytes, over the scanner's size cap"))
put("scripts/a.sh", big)
check("base_counts: an oversize byte-identical file reuses the current counts", SH.base_counts(root, "B", ["scripts/a.sh"], {"scripts/a.sh": Counter()}),
      (Counter(), None))
put("scripts/a.sh", b"x\n")
stub(blob(b"timeout 30 x\r\ntimeout 30 x\r\n"))   # host-limit: test-fixture CRLF base blob
check("base_counts: CRLF read like the work-tree walk (universal newlines)", SH.base_counts(root, "B", ["scripts/a.sh"], {}),
      (Counter({"scripts/a.sh\ttimeout\ttimeout 30 x": 2}), None))   # host-limit: test-fixture key text
stub(b"B:scripts/a.sh missing\n" + blob(A.encode()))
check("base_counts: two paths, answers in sorted order", SH.base_counts(root, "B", {"scripts/b.sh", "scripts/a.sh"}, {}),
      (Counter({"scripts/b.sh\ttimeout\ttimeout 30 curl -s http://example.invalid": 1}), None))   # host-limit: test-fixture key text


# ── write_baseline: an old file that is missing or not UTF-8 is not reused (review r7 sweep: with the read-error
# handler narrowed, a first --write-baseline crashed) ─────────────────────────────────────────────────────────────
def write_and_read(path, c):
    try:
        SH.write_baseline(path, c)
    except Exception as e:   # the exact exception name is the observable of the narrowed-handler mutant
        return f"raised {type(e).__name__}"
    with open(path, encoding="utf-8") as fh:
        return fh.read()


wb = os.path.join(tmp.name, "wb.tsv")
check("write_baseline: no old file -> the header and the rows", write_and_read(wb, Counter({KA: 2})),
      SH.BASELINE_HEADER + KA + "\t2\n")
with open(wb, "wb") as fh:
    fh.write(b"# old \xff comment\n")
check("write_baseline: an old file that is not UTF-8 -> the header and the rows", write_and_read(wb, Counter({KA: 1})),
      SH.BASELINE_HEADER + KA + "\t1\n")

# ── usage errors exit 64 with the reason on stderr, never 1 (FAIL) or 2 (BLIND) (review r7 sweep: 64 -> 1 survived) ──
SCAN = os.path.join(HERE, "scan_host_literals.py")
for args, reason in ((["--no-such-option"], "usage error: unrecognized arguments: --no-such-option"),
                     (["--root"], "usage error: argument --root: expected one argument")):
    p = subprocess.run([sys.executable, SCAN] + args, capture_output=True, text=True,
                       env=dict(os.environ, PYTHONDONTWRITEBYTECODE="1"))
    check(f"usage: {' '.join(args)} -> exit 64, nothing on stdout, the reason on stderr",
          (p.returncode, p.stdout, reason in p.stderr.splitlines()), (64, "", True))


# ── _safe_main: an instrument crash is BLIND 2 and named, a SystemExit passes through (review r7 sweep: the catch-all
# narrowed survived, because no case made main() crash) ──────────────────────────────────────────────────────────
def safe_main_with(fake_main):
    orig = SH.main
    SH.main = fake_main
    buf = io.StringIO()
    try:
        with contextlib.redirect_stdout(buf):
            rc = SH._safe_main()
    except BaseException as e:   # the exact escape is the observable of the narrowed-handler mutants
        rc = f"raised {type(e).__name__}"
    finally:
        SH.main = orig
    return rc, buf.getvalue()


def crash():
    raise RuntimeError("boom")


def usage_exit():
    raise SystemExit(64)


check("_safe_main: a crash in main is BLIND 2, naming the exception", safe_main_with(crash),
      (2, "VERDICT: BLIND (scanner error: RuntimeError: boom)\n"))
check("_safe_main: a SystemExit from main passes through", safe_main_with(usage_exit), ("raised SystemExit", ""))
tmp.cleanup()
print(f"test_scan_host_literals_base: {cases} cases, {fails} failed")
sys.exit(1 if fails else 0)
