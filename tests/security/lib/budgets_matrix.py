#!/usr/bin/env python3
"""Budgets loader matrix (design rev 3, 4.9, T7). Run by tests/security/test_scan_engine_budgets.sh.

Usage: python3 -I budgets_matrix.py <repo root> <scratch dir> [engine module path]
One `PASS name` / `FAIL name: why` line per case; exit 0 only when every case passes.
"""
import importlib.util
import os
import sys

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
ROOT, SCRATCH = sys.argv[1], sys.argv[2]
ENGINE = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "scripts", "security", "lib", "scan_engine.py")
SHIPPED = os.path.join(ROOT, "config", "security", "scan_budgets.tsv")
KEYS = ["source_call_s", "source_call_rss_mb", "max_worktrees", "max_source_file_bytes", "fetch_s", "fetch_rss_mb",
        "mirror_call_s", "mirror_call_rss_mb", "max_mirror_calls", "gitleaks_s", "gitleaks_rss_mb",
        "max_object_bytes", "max_total_bytes", "run_total_s", "disk_floor_bytes", "dump_shard_bytes"]
results = []


def case(name, ok, why=""):
    results.append(ok)
    print(("PASS %s" % name) if ok else ("FAIL %s: %s" % (name, why)))


def load_engine():
    spec = importlib.util.spec_from_file_location("scan_engine", ENGINE)
    mod = importlib.util.module_from_spec(spec)
    sys.modules["scan_engine"] = mod
    spec.loader.exec_module(mod)
    return mod


def write(name, text):
    p = os.path.join(SCRATCH, name)
    with open(p, "w") as fh:
        fh.write(text)
    return p


def rows(skip=(), override=None):
    out = []
    for i, k in enumerate(KEYS):
        if k in skip:
            continue
        v = (override or {}).get(k, str(1000 + i))
        out.append("%s\t%s\tunit\treason %s\n" % (k, v, k))
    return "".join(out)


def refuses(eng, path, why_substr="config-budget"):
    try:
        eng.load_budgets(path)
    except eng.EngineError as e:
        return why_substr in str(e) or getattr(e, "reason", "") == why_substr
    except Exception:
        return False
    return False


try:
    eng = load_engine()
except Exception as e:  # RED: engine absent
    print("FAIL B0 engine module loads: %r" % (e,))
    sys.exit(1)

# B1 the shipped file loads and has every key, all positive integers
try:
    b = eng.load_budgets(SHIPPED)
    ok = all(isinstance(getattr(b, k, None), int) and getattr(b, k) > 0 for k in KEYS)
    case("B1 shipped scan_budgets.tsv loads with every key positive", ok, repr(b))
except Exception as e:
    case("B1 shipped scan_budgets.tsv loads with every key positive", False, repr(e))

# B2 documented defaults (4.9)
try:
    b = eng.load_budgets(SHIPPED)
    exp = {"source_call_s": 120, "source_call_rss_mb": 2048, "max_worktrees": 256,
           "max_source_file_bytes": 268435456, "fetch_s": 1800, "fetch_rss_mb": 4096, "mirror_call_s": 1800,
           "mirror_call_rss_mb": 4096, "max_mirror_calls": 100000, "gitleaks_s": 3600, "gitleaks_rss_mb": 8192,
           "max_object_bytes": 268435456, "max_total_bytes": 8589934592, "run_total_s": 7200,
           "dump_shard_bytes": 8388608}
    bad = [k for k, v in exp.items() if getattr(b, k) != v]
    case("B2 shipped defaults equal the 4.9 table", not bad, "differ: %s" % bad)
except Exception as e:
    case("B2 shipped defaults equal the 4.9 table", False, repr(e))

# B3 a complete synthetic file loads with its own values
p = write("full.tsv", rows())
try:
    b = eng.load_budgets(p)
    case("B3 complete file loads, values taken from the file", b.fetch_s == 1000 + KEYS.index("fetch_s"))
except Exception as e:
    case("B3 complete file loads, values taken from the file", False, repr(e))

# B4 each key missing is refused (one case per key)
bad = []
for k in KEYS:
    if not refuses(eng, write("miss.tsv", rows(skip=(k,)))):
        bad.append(k)
case("B4 every missing key is ERROR config-budget", not bad, "accepted without: %s" % bad)

# B5 malformed / hostile contents
cases = {
    "absent file": os.path.join(SCRATCH, "nope.tsv"),
    "empty file": write("e.tsv", ""),
    "directory": SCRATCH,
    "non-numeric": write("n.tsv", rows(override={"fetch_s": "fast"})),
    "negative": write("neg.tsv", rows(override={"fetch_s": "-5"})),
    "zero": write("zero.tsv", rows(override={"fetch_s": "0"})),
    "float": write("fl.tsv", rows(override={"fetch_s": "1.5"})),
    "empty value": write("ev.tsv", rows(override={"fetch_s": ""})),
    "leading zero hex": write("hx.tsv", rows(override={"fetch_s": "0x10"})),
    "duplicate key": write("dup.tsv", rows() + "fetch_s\t5\tunit\tagain\n"),
    "unknown key": write("unk.tsv", rows() + "bogus_key\t5\tunit\tx\n"),
    "short row": write("short.tsv", rows() + "fetch_s\n"),
    "no reason": write("nr.tsv", rows().replace("reason fetch_s", "")),
    "bad utf8": None,
}
badp = os.path.join(SCRATCH, "u8.tsv")
with open(badp, "wb") as fh:
    fh.write(rows().encode() + b"\xff\xfe\t1\tu\tr\n")
cases["bad utf8"] = badp
bad = [n for n, pth in cases.items() if not refuses(eng, pth)]
case("B5 malformed files are all ERROR config-budget", not bad, "accepted: %s" % bad)

# B6 comments and blank lines are allowed (header line starting with #)
p = write("cm.tsv", "# key\tvalue\tunit\treason\n\n" + rows())
try:
    eng.load_budgets(p)
    case("B6 comment and blank lines tolerated", True)
except Exception as e:
    case("B6 comment and blank lines tolerated", False, repr(e))

# B7 a huge file is refused rather than read whole
p = write("big.tsv", rows() + "#" + "x" * (2 * 1024 * 1024) + "\n")  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
case("B7 oversized budget file refused", refuses(eng, p))

# B8 EngineError carries the closed reason string
try:
    eng.load_budgets(os.path.join(SCRATCH, "nope.tsv"))
    case("B8 EngineError reason is config-budget", False, "no error")
except eng.EngineError as e:
    case("B8 EngineError reason is config-budget", getattr(e, "reason", None) == "config-budget", repr(e))
except Exception as e:
    case("B8 EngineError reason is config-budget", False, repr(e))

sys.exit(0 if all(results) else 1)
