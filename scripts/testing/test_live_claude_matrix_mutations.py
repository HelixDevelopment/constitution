#!/usr/bin/env python3
"""Paired §1.1 mutations for live_claude_matrix.py: each mutation of the harness MUST make
test_live_claude_matrix.py FAIL.  A mutation that survives means a verdict path is untested.
Mutations are applied to a copy in a scratch tree; the real files are never modified.

Baseline rule (IR2-1 / m-11): the UNMUTATED self-test must PASS under THREE ambient CLAUDE_CONFIG_DIR values
(synthetic native, provider-like, unset).  If it does not, no mutant is run and the result is BASELINE-FAIL (exit 1):
a mutant can never be reported KILLED against a baseline that already fails.
M* = author mutants; RM* / R* = reviewer-derived (round 2) and structural (round 3) mutants."""
import concurrent.futures, os, pathlib, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
AMBIENTS = {"native": "/nonexistent/synthetic/.claude-claude5", "provider": "/nonexistent/synthetic/.claude-prov-chutes", "unset": None}
MUTS = {
    "M1 sh() without the guard": ("    guard(args, env)\n    real =", "    real ="),
    "M2 C5 accepts no registered guard": ("    if not paths:\n", "    if False:\n"),
    "M3 C5 ignores drift": ("if g != str(repo_guard) and sha != repo_sha:", "if False:"),
    "M4 C6 ignores handshake failures": ('verdict = "FAIL" if (bad or not ctrl) else', 'verdict = "FAIL" if (not ctrl) else'),
    "M5 determinism check disabled": ("if len(set(verdicts)) > 1 or len(set(hashes)) > 1:", "if False:"),
    "M6 C8 always PASS": ('("FAIL" if bad else "PASS"), {"suites"', '("PASS"), {"suites"'),
    "M7 C1 negative control forced": ('("PASS" if ctrl else "BLIND"), {"version"', '("PASS"), {"version"'),
    "M8 C7 drops the wrote-nothing check": (" and names == [\"T7-main-sonnet-high\", \"T7-main-sonnet-low\"] and not wrote", " and names == [\"T7-main-sonnet-high\", \"T7-main-sonnet-low\"]"),
    "M9 cfg_dir channel dropped": ('== "native":\n        ch.append("cfg_dir")', '== "native" and False:\n        ch.append("cfg_dir")'),
    "M10 C8 counts dropped from hash": ('[v["rc"], v["counts"]]', '[v["rc"]]'),
    "M11 argv channel dropped": ("if any(NATIVE_PAT.search(str(t)) for t in cmd):", "if False:"),
    "R-envkey env_key channel dropped": ("if any(NATIVE_PAT.search(k) for k in eff):", "if False:"),
    "R-envvalue env_value channel dropped": ('if any(k != "CLAUDE_CONFIG_DIR" and NATIVE_PAT.search(str(v)) for k, v in eff.items()):', "if False:"),
    "RM2 shim logs to /dev/null": ('>> "${{CC_SHIM_LOG:-/dev/null}}"', ">> /dev/null"),
    "RM3 shim dir not on the child PATH": ("    e[\"PATH\"] = f\"{SHIM_DIR}:{e['PATH']}\"", "    pass"),
    "RM4 counts parser keeps the FIRST summary": ("last[kind] = int(m.group(2) or m.group(3))", "last.setdefault(kind, int(m.group(2) or m.group(3)))"),
    "RM5 C6 handshake without the guard": ("        guard(cmd, env)\n    except SystemExit", "        pass\n    except SystemExit"),
    "RM7 JSON-RPC error counted as initialize": ('res["initialize"] = bool(r and "result" in r)', 'res["initialize"] = bool(r)'),
    "RM9 ~/.claudeN form dropped": (r"\.claude(?:-claude)?[1-5](?![0-9])|(?:^|", r"\.claude-claude[1-5](?![0-9])|(?:^|"),
    "RM11 real-claude counter hard-wired 0": ('"real_claude_runs": sum(1 for c in ex if c["real_claude"]),', '"real_claude_runs": 0,'),
    "RM12 C5 ignores guard false-positive controls": ('if not (ex["rm_rf_home"] == 2 and ex["echo"] == 0 and ex["scratch_rm"] == 0):', 'if not (ex["rm_rf_home"] == 2):'),
    "R-shimfirst PATH-shim-first check dropped": ("if not _in_shim(shutil.which(n, path=path)):", "if False:"),
    "R-modelcall real claude -p allowed": ("not _in_shim(w) and set(cmd[1:]) not in ALLOWED_REAL_CLAUDE_ARGV:", "False:"),
    "R-allowlist child env inherits everything": ("        if k in ENV_ALLOW_EXACT or k.startswith(ENV_ALLOW_PREFIX):", "        if True:"),
    "R-pathfilter native PATH entries kept": ('e["PATH"] = ":".join(x for x in e.get("PATH", "").split(":") if x and not NATIVE_PAT.search(x))', 'e["PATH"] = e.get("PATH", "")'),
    "R-nativeval native-valued vars kept": ('if k != "PATH" and NATIVE_PAT.search(v):', "if False:"),
    "R-c5native C5 executes a native-dir guard": ("if NATIVE_PAT.search(g):  # D20: never read, hash or execute a path inside a native alias dir", "if False:"),
    "R-measure refusals not measured (named=False)": ('named=bool(NATIVE_PAT.search(" ".join(map(str, cmd)))))', "named=False)"),
    "R-exit3 documented exit 3 treated as blind for any server kind": ('and kind == "project" and r.get("exit") == 3:', 'and r.get("exit") == 3:'),
    "R-exit3b documented exit 3 rule dropped": ('elif not r.get("initialize") and kind == "project" and r.get("exit") == 3:', 'elif False:'),
    "R-lumen lumen binary may come from a native dir": ('if n.startswith(".claude") and not NATIVE_PAT.search(n):', 'if n.startswith(".claude"):'),
    "R-oneline C6 reader drops the rest of a chunk after the first line": ("                del buf[:i + 1]", "                del buf[:]"),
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
            return name, f"MUTATION-DID-NOT-APPLY (blind, matches={src.count(old)})"
        (td / "scripts/testing/live_claude_matrix.py").write_text(src.replace(old, new))
        r = subprocess.run([sys.executable, str(td / "scripts/testing/test_live_claude_matrix.py")], capture_output=True, text=True, timeout=900, env=_env(None))
        return name, ("KILLED" if r.returncode != 0 else "SURVIVED")


def _env(amb):
    e = {k: v for k, v in os.environ.items() if k != "CLAUDE_CONFIG_DIR"}
    if amb:
        e["CLAUDE_CONFIG_DIR"] = amb
    return e


def baseline():
    ok = True
    for nm, amb in AMBIENTS.items():
        r = subprocess.run([sys.executable, str(HERE / "test_live_claude_matrix.py")], capture_output=True, text=True, timeout=900, env=_env(amb))
        print(f"baseline (unmutated) self-test, ambient={nm}: {'PASS' if r.returncode == 0 else 'FAIL'}", flush=True)
        if r.returncode != 0:
            ok = False
            print("\n".join(ln for ln in r.stdout.splitlines() if ln.startswith("FAIL"))[:600])
    return ok


def main():
    if not baseline():
        print("BASELINE-FAIL: mutants NOT run (no mutant may be reported KILLED against a failing baseline)")
        return 1
    bad = False
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        for name, res in ex.map(run, MUTS.items()):
            print(f"{res:34s} {name}", flush=True)
            bad |= res != "KILLED"
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
