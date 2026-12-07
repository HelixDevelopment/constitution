#!/usr/bin/env python3
"""Paired §1.1 mutations for live_claude_matrix.py: each mutation of the harness MUST make
test_live_claude_matrix.py FAIL.  A mutation that survives means a verdict path is untested.
Mutations are applied to a copy in a scratch tree; the real files are never modified."""
import concurrent.futures, os, pathlib, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MUTS = {
    "M1 sh() without native_guard": ("    native_guard(args, env)\n    real =", "    real ="),
    "M2 C5 accepts no registered guard": ("    if not paths:\n", "    if False:\n"),
    "M3 C5 ignores drift": ("if g != str(repo_guard) and sha != repo_sha:", "if False:"),
    "M4 C6 ignores handshake failures": ('("PASS" if not bad and ctrl else "FAIL")', '("PASS" if ctrl else "FAIL")'),
    "M5 determinism check disabled": ("if len(set(verdicts)) > 1 or len(set(hashes)) > 1:", "if False:"),
    "M6 C8 always PASS": ('("FAIL" if bad else "PASS"), {"suites"', '("PASS"), {"suites"'),
    "M7 C1 negative control forced": ('("PASS" if ctrl else "BLIND"), {"version"', '("PASS"), {"version"'),
    "M8 C7 drops the wrote-nothing check": (" and names == [\"T7-main-sonnet-high\", \"T7-main-sonnet-low\"] and not wrote", " and names == [\"T7-main-sonnet-high\", \"T7-main-sonnet-low\"]"),
    "M9 guard ignores effective CLAUDE_CONFIG_DIR": ('if cfg_class(eff.get("CLAUDE_CONFIG_DIR")) == "native":', "if False:"),
    "M10 C8 counts dropped from hash": ('[v["rc"], v["counts"]]', '[v["rc"]]'),
    "M11 guard ignores command names": ("if NATIVE_CMD.search(\" \".join(cmd)):", "if False:"),
}


def run(item):
    name, (old, new) = item
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as td:
        td = pathlib.Path(td)
        (td / "scripts/testing").mkdir(parents=True)
        (td / "scripts/hooks").mkdir(parents=True)
        shutil.copy(HERE / "test_live_claude_matrix.py", td / "scripts/testing/")
        shutil.copy(ROOT / "scripts/hooks/guard-destructive-paths.py", td / "scripts/hooks/")
        src = (HERE / "live_claude_matrix.py").read_text()
        if src.count(old) != 1:
            return name, "MUTATION-DID-NOT-APPLY (blind)"
        (td / "scripts/testing/live_claude_matrix.py").write_text(src.replace(old, new))
        r = subprocess.run([sys.executable, str(td / "scripts/testing/test_live_claude_matrix.py")], capture_output=True, text=True, timeout=600)
        return name, ("KILLED" if r.returncode != 0 else "SURVIVED")


def main():
    base = subprocess.run([sys.executable, str(HERE / "test_live_claude_matrix.py")], capture_output=True, text=True, timeout=600)
    print("baseline (unmutated) self-test:", "PASS" if base.returncode == 0 else "FAIL")
    bad = base.returncode != 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        for name, res in ex.map(run, MUTS.items()):
            print(f"{res:34s} {name}")
            bad |= res != "KILLED"
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
