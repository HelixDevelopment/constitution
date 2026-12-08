#!/usr/bin/env python3
"""Paired §1.1 mutations for live_claude_matrix.py: each mutation of the harness MUST make
test_live_claude_matrix.py FAIL.  A mutation that survives means a verdict path is untested.
Mutations are applied to a copy in a scratch tree; the real files are never modified.

Baseline rule (IR2-1 / m-11): the UNMUTATED self-test must PASS under THREE ambient CLAUDE_CONFIG_DIR values
(synthetic native, provider-like, unset).  If it does not, no mutant is run and the result is BASELINE-FAIL (exit 1):
a mutant can never be reported KILLED against a baseline that already fails.

Each mutant runs under the OUTER ambient of this process (synthetic, never a real alias dir).  For every KILLED mutant the
first FAIL line of the self-test is recorded; a mutant whose self-test exits non-zero WITHOUT any FAIL line is reported
KILLED-BY-CRASH, so a kill by an exception is never presented as a kill by an assertion (m4-4).  All counts printed at
the end are computed from the results, never typed by hand (n4-1 / n4-3).

M* = author mutants; RM* / R* = earlier review rounds; RV* = reviewer round-4 mutants; K* / I* / D* = round-5 mechanisms
(kernel trace, import-time refusal, d20_resolve)."""
import concurrent.futures, os, pathlib, re, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
AMBIENTS = {"native": "/nonexistent/synthetic/.claude-claude5", "provider": "/nonexistent/synthetic/.claude-prov-chutes", "unset": None}
MUTS = {
    "M1 sh() without the static guard": ("    guard(args, env, cwd)\n    if not STRACE:", "    if not STRACE:"),
    "M2 C5 accepts no registered guard": ("    if not paths:\n", "    if False:\n"),
    "M3 C5 ignores drift": ("if g != str(repo_guard) and sha != repo_sha:", "if False:"),
    "M4 C6 ignores handshake failures": ('verdict = "FAIL" if bad else', 'verdict = "FAIL" if False else'),
    "M5 determinism check disabled": ("if len(set(verdicts)) > 1 or len(set(hashes)) > 1:", "if False:"),
    "M6 C8 always PASS": ('("FAIL" if bad else "PASS"), {"suites"', '("PASS"), {"suites"'),
    "M7 C1 negative control forced": ('("PASS" if ctrl else "BLIND"), {"version"', '("PASS"), {"version"'),
    "M8 C7 drops the wrote-nothing check": (" and names == [\"T7-main-sonnet-high\", \"T7-main-sonnet-low\"] and not wrote", " and names == [\"T7-main-sonnet-high\", \"T7-main-sonnet-low\"]"),
    "M9 cfg_dir channel dropped": ('== "native":\n        ch.append("cfg_dir")', '== "native" and False:\n        ch.append("cfg_dir")'),
    "M10 C8 counts dropped from hash": ('[v["rc"], v["counts"]]', '[v["rc"]]'),
    "M11 lexical argv channel dropped": ("if any(NATIVE_PAT.search(str(t)) for t in cmd):", "if False:"),
    "R-envkey env_key channel dropped": ("if any(NATIVE_PAT.search(k) for k in eff):", "if False:"),
    "R-envvalue lexical env_value channel dropped": ('if any(k != "CLAUDE_CONFIG_DIR" and NATIVE_PAT.search(str(v)) for k, v in eff.items()):', "if False:"),
    "RM2 shim logs to /dev/null": ('>> "${{CC_SHIM_LOG:-/dev/null}}"', ">> /dev/null"),
    "RM3 shim dir not on the child PATH": ("    e[\"PATH\"] = f\"{SHIM_DIR}:{e['PATH']}\"", "    pass"),
    "RM4 counts parser keeps the FIRST summary": ("last[kind] = int(m.group(2) or m.group(3))", "last.setdefault(kind, int(m.group(2) or m.group(3)))"),
    "RM5 C6 handshake without the guard": ("        guard(cmd, env, str(PROJ))\n    except SystemExit", "        pass\n    except SystemExit"),
    "RM7 JSON-RPC error counted as initialize": ('res["initialize"] = bool(r and "result" in r)', 'res["initialize"] = bool(r)'),
    "RM9 ~/.claudeN form dropped": (r"\.claude(?:-claude)?[1-5](?![0-9])|(?:^|", r"\.claude-claude[1-5](?![0-9])|(?:^|"),
    "RM11 real-claude counter hard-wired 0": ('"real_claude_runs": KERNEL["real_claude_runs"],', '"real_claude_runs": 0,'),
    "RM12 C5 ignores guard false-positive controls": ('if not (ex["rm_rf_home"] == 2 and ex["echo"] == 0 and ex["scratch_rm"] == 0):', 'if not (ex["rm_rf_home"] == 2):'),
    "R-allowlist child env inherits everything": ("        if k in ENV_ALLOW_EXACT or k.startswith(ENV_ALLOW_PREFIX):", "        if True:"),
    "R-pathfilter native PATH entries kept": ('e["PATH"] = ":".join(x for x in e.get("PATH", "").split(":") if x and not NATIVE_PAT.search(x) and not is_native(x))', 'e["PATH"] = e.get("PATH", "")'),
    "R-nativeval native-valued vars kept": ('if k != "PATH" and _valueish_native(v):', "if False:"),
    "R-c5native C5 executes a guard resolving into a native dir": ("if is_native(g):  # D20: never read, hash or execute a path RESOLVING into a native alias dir", "if False:"),
    "R-measure refusals not measured (named=False)": ('named=bool(NATIVE_PAT.search(" ".join(map(str, cmd)))))', "named=False)"),
    "R-exit3 documented exit 3 treated as blind for any server kind": ('and kind == "project" and r.get("exit") == 3:', 'and r.get("exit") == 3:'),
    "R-exit3b documented exit 3 rule dropped": ('elif not r.get("initialize") and kind == "project" and r.get("exit") == 3:', 'elif False:'),
    "R-oneline C6 reader drops the rest of a chunk after the first line": ("                del buf[:i + 1]", "                del buf[:]"),
    # ---- reviewer round-4 mutants (RV1..RV7)
    "RV1 path channel checks only `claude`": ("for n in SHIM_NAMES):\n        ch.append(\"path\")", "for n in SHIM_NAMES[:1]):\n        ch.append(\"path\")"),
    "RV1b shim content (sha256) not checked": ("fsha(SHIM_DIR / n) != SHIM_SHA.get(n) or ", ""),
    "RV2 C5 scratch_rm false-positive control dropped": ('if not (ex["rm_rf_home"] == 2 and ex["echo"] == 0 and ex["scratch_rm"] == 0):', 'if not (ex["rm_rf_home"] == 2 and ex["echo"] == 0):'),
    "RV3 C6 negative control vacuous": ('ctrl = nc.get("started") is True and nc.get("initialize") is False', "ctrl = True"),
    "RV4 shim misses the ~/.claudeN spellings": ('|*.claude[1-5]|*.claude[1-5]/*) c=native', ') c=native'),
    "RV5 C1 ignores a non-zero --version exit": ("    if rc != 0 or not m:\n", "    if not m:\n"),
    "RV6 shim-first check accepts any dir named like ours": ("if first != str(SHIM_DIR) or any(", "if any("),
    "RV7 C6 records a fixed tool list": ('res["tools"] = sorted(x["name"] for x in t["result"]["tools"]) if t and "result" in t else None', 'res["tools"] = ["tool_codegraph"] if t and "result" in t else None'),
    # ---- round 5: static resolution, model-call identity
    "D-symlink d20_resolve does not follow symlinks": ("        if stat.S_ISLNK(st.st_mode):\n            hops += 1", "        if False:\n            hops += 1"),
    "D-readjson _read_json reads a native-resolving file": ('    if nat or not r:\n        return None, "NOT-READ(D20)"', '    if False:\n        return None, "NOT-READ(D20)"'),
    "D-cwd child cwd channel dropped": ("    if cwd is not None and is_native(cwd):", "    if False:"),
    "D-argvres resolved argv channel dropped": ('        if ("/" in t or t.startswith("~")) and is_native(t, base):', "        if False:"),
    "D-envres env values resolved lexically only": ('    return any(part.startswith(("/", "~")) and is_native(part) for part in v.split(":"))', "    return False"),
    "D-pathres PATH filter lexical only": (' and not NATIVE_PAT.search(x) and not is_native(x))', ' and not NATIVE_PAT.search(x))'),
    "D-lumen lumen candidate followed into a native dir": ("        if nat or not base or not os.path.isdir(base):", "        if not base or not os.path.isdir(base):"),
    "D-lumenprov lumen provenance not recorded": ('        LUMEN_PROVENANCE.update({"source": f"~/{root}", "version": v, "path": c})', "        pass"),
    "R-modelcall real claude -p allowed": ("if _is_real_claude(w, ids, paths) and not (i == 0 and set(map(str, cmd[1:])) in ALLOWED_REAL_CLAUDE_ARGV):", "if False:"),
    "R-wrapper model-call check only on argv[0]": ("    for i, t in _tokens(cmd):\n        if not t or t.startswith(\"-\"):", "    for i, t in _tokens(cmd)[:1]:\n        if not t or t.startswith(\"-\"):"),
    "R-shc sh -c sub-tokens not scanned": ("                out += [(-1, x) for x in shlex.split(t, comments=True)]", "                pass"),
    "R-inode real-claude identity by path only (no inode)": ("    return (st.st_dev, st.st_ino) in ids", "    return False"),
    "C1-m43 native PATH entry before claude ignored": ("    if PARENT_PATH_NATIVE_BEFORE_CLAUDE:", "    if False:"),
    # ---- round 5: kernel measurement
    "K-native kernel native paths not counted": ("                if NATIVE_PAT.search(full) or memo.get(full):", "                if False:"),
    "K-resolve kernel paths judged lexically only": ("                if NATIVE_PAT.search(full) or memo.get(full):", "                if NATIVE_PAT.search(full):"),
    "K-breach a measured breach does not stop the run": ('    if t["native"] or t["beyond"]:', "    if False:"),
    "K-beyond kernel model calls not counted": ("""                    if "..." in seg.replace('"...', "") or set(argv[1:]) not in ALLOWED_REAL_CLAUDE_ARGV:""", "                    if False:"),
    "K-real kernel real-claude execs not counted": ("                if _is_real_claude(path, ids, paths):\n                    real += 1", "                if False:\n                    real += 1"),
    "K-nostrace children run unmeasured when strace is absent": ('    if not STRACE:\n        _log(args, env, cwd, refused="blind_no_kernel_trace")', '    if False:\n        _log(args, env, cwd, refused="blind_no_kernel_trace")'),
    "K-execsha exec'd binaries not hashed": ("                    execs[path] = fsha(path)", "                    execs[path] = None"),
    "K-procs answering process not recorded": ('            res["answer_procs"] = _descendants(p.pid)', "            pass"),
    # ---- round 5: import-time refusal
    "I-tmpdir TMPDIR in a native dir accepted": ("if is_native(TMPBASE):", "if False:"),
    "I-project project root resolving native accepted": ("if _proj_nat or not _proj_res:", "if not _proj_res:"),
    "I-cwd harness cwd in a native dir accepted": ('if _cwd is None or is_native(_cwd, "/"):', "if _cwd is None:"),
    "C5-blind settings NOT-READ(D20) reported as plain FAIL": ('        if any(v["d20_not_read"] for v in reg.values()):', "        if False:"),
    "C5-default child cwd not the project root": ("    cwd = str(cwd) if cwd is not None else str(PROJ)", "    cwd = str(cwd) if cwd is not None else None"),
}
_FIRST_FAIL = re.compile(r"^FAIL .*$", re.M)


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
            return name, f"MUTATION-DID-NOT-APPLY (blind, matches={src.count(old)})", ""
        (td / "scripts/testing/live_claude_matrix.py").write_text(src.replace(old, new))
        try:
            r = subprocess.run([sys.executable, str(td / "scripts/testing/test_live_claude_matrix.py")], capture_output=True, text=True, timeout=900,
                               env=_env(os.environ.get("CLAUDE_CONFIG_DIR")), cwd=str(td))
        except subprocess.TimeoutExpired:
            return name, "KILLED-BY-TIMEOUT", ""
        if r.returncode == 0:
            return name, "SURVIVED", ""
        m = _FIRST_FAIL.search(r.stdout)
        if m:
            return name, "KILLED", m.group(0)[:150]
        tail = ((r.stderr or r.stdout).strip().splitlines() or [""])[-1]
        return name, "KILLED-BY-CRASH", tail[:150]


def _env(amb):
    e = {k: v for k, v in os.environ.items() if k != "CLAUDE_CONFIG_DIR"}
    if amb:
        e["CLAUDE_CONFIG_DIR"] = amb
    return e


def baseline():
    ok = True
    for nm, amb in AMBIENTS.items():
        r = subprocess.run([sys.executable, str(HERE / "test_live_claude_matrix.py")], capture_output=True, text=True, timeout=900, env=_env(amb))
        summ = [ln for ln in r.stdout.splitlines() if ln.startswith("SELFTEST:")]
        print(f"baseline (unmutated) self-test, ambient={nm}: {'PASS' if r.returncode == 0 else 'FAIL'} {summ[-1] if summ else '(no summary)'}", flush=True)
        if r.returncode != 0:
            ok = False
            print("\n".join(ln for ln in r.stdout.splitlines() if ln.startswith("FAIL"))[:600])
    return ok


def main():
    if not baseline():
        print("BASELINE-FAIL: mutants NOT run (no mutant may be reported KILLED against a failing baseline)")
        return 1
    tally: dict[str, int] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        for name, res, why in ex.map(run, MUTS.items()):
            print(f"{res:34s} {name}" + (f"  <- {why}" if why else ""), flush=True)
            tally[res.split(" ")[0]] = tally.get(res.split(" ")[0], 0) + 1
    print(f"MUTANTS: total={len(MUTS)} " + " ".join(f"{k}={v}" for k, v in sorted(tally.items())))
    killed = sum(v for k, v in tally.items() if k.startswith("KILLED"))
    print(f"MUTANTS-KILLED: {killed}/{len(MUTS)} (by assertion {tally.get('KILLED', 0)}, by crash {tally.get('KILLED-BY-CRASH', 0)}, by timeout {tally.get('KILLED-BY-TIMEOUT', 0)})")
    return 0 if killed == len(MUTS) else 1


if __name__ == "__main__":
    sys.exit(main())
