#!/usr/bin/env python3
"""Paired §1.1 mutations for live_claude_matrix.py: each mutation of the harness MUST make
test_live_claude_matrix.py FAIL.  A mutation that survives means a verdict path is untested.
Mutations are applied to a copy in a scratch tree; the real files are never modified.

Baseline rule (IR2-1 / m-11): the UNMUTATED self-test must PASS under THREE ambient CLAUDE_CONFIG_DIR values
(synthetic native, provider-like, unset).  If it does not, no mutant is run and the result is BASELINE-FAIL (exit 1):
a mutant can never be reported KILLED against a baseline that already fails.

Each mutant runs under the fixed synthetic ambient MUTANT_AMBIENT, never the outer value of this process (F9 of the v2
review round 1); the runner refuses to start (exit 2) when the outer CLAUDE_CONFIG_DIR is native-classed.  `--selftest`
checks those two rules without running any suite.  For every KILLED mutant the
first FAIL line of the self-test is recorded; a mutant whose self-test exits non-zero WITHOUT any FAIL line is reported
KILLED-BY-CRASH, so a kill by an exception is never presented as a kill by an assertion (m4-4).  All counts printed at
the end are computed from the results, never typed by hand (n4-1 / n4-3).

M* = author mutants; RM* / R* = earlier review rounds; RV* = reviewer round-4 mutants; K* / I* / D* = round-5 mechanisms
(kernel trace, import-time refusal, d20_resolve); HM* = the jail + verifier wiring (HM12..HM27: round 2 of the v2 vehicle,
one per new mechanism; each is killed by an assertion of test_live_claude_matrix_jail.py J1..J24; HM28/HM29 are the
round-2 class sweep of host-side PATH lookups)."""
import concurrent.futures, os, pathlib, re, shutil, stat, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
AMBIENTS = {"native": "/nonexistent/synthetic/.claude-claude5", "provider": "/nonexistent/synthetic/.claude-prov-chutes", "unset": None}
MUTANT_AMBIENT = "/nonexistent/synthetic/.claude-prov-mutants"  # F9: every mutant run gets this, never the outer value
_NATIVE_CFG_RE = re.compile(r"^\.claude(-claude[1-5]|[1-5])?$")  # ~/.claude (claude) and the claude1..claude5 dirs
PY = [sys.executable, "-I", "-B"]  # isolated, no bytecode written into the trees
MUTS = {
    "M1 sh() without the static guard": ("    guard(args, env, cwd)\n    d = _new_trace()", "    d = _new_trace()"),
    "M2 C5 accepts no registered guard": ("    if not paths:\n", "    if False:\n"),
    "M3 C5 ignores drift": ("if g != str(repo_guard) and sha != repo_sha:", "if False:"),
    "M4 C6 ignores handshake failures": ('verdict = "FAIL" if bad else', 'verdict = "FAIL" if False else'),
    "M5 determinism check disabled": ("if len(set(verdicts)) > 1 or len(set(hashes)) > 1:", "if False:"),
    "M6 C8 always PASS": ('("FAIL" if bad else "PASS"), {"suites"', '("PASS"), {"suites"'),
    "M7 C1 negative control forced": ('("PASS" if ctrl else "BLIND"), {"version"', '("PASS"), {"version"'),
    "M8 C7 drops the wrote-nothing check": (" and names == [\"T7-main-sonnet-high\", \"T7-main-sonnet-low\"] and not wrote", " and names == [\"T7-main-sonnet-high\", \"T7-main-sonnet-low\"]"),
    "M9 cfg_dir channel dropped": ('== "native":\n        ch.append("cfg_dir")', '== "native" and False:\n        ch.append("cfg_dir")'),
    "M10 C8 counts dropped from hash": ('[v["rc"], v["counts"]]', '[v["rc"]]'),
    "HM36 a harness timeout reported as rc 124 (R4-4)": ('rc, err = HARNESS_TIMEOUT_RC, (err or "")', 'rc, err = 124, (err or "")'),
    "HM37 C8 treats a harness timeout as a FAIL (R4-4)": ('(v["rc"] != 0 and k not in timed)', 'v["rc"] != 0'),
    "HM38 C8 budget fixed at the old 900 s (RCA-C8)": ("    budget = _c8_timeout()\n", "    budget = 900\n"),
    "HM39 C8 budget override accepts a non-ASCII digit (RCA-C8)": ("    if not (v.isascii() and v.isdigit()):\n", "    if not v.isdigit():\n"),
    "M11 lexical argv channel dropped": ("if any(NATIVE_PAT.search(str(t)) for t in cmd):", "if False:"),
    "R-envkey env_key channel dropped": ("if any(NATIVE_PAT.search(k) for k in eff):", "if False:"),
    "R-envvalue lexical env_value channel dropped": ('if any(k != "CLAUDE_CONFIG_DIR" and NATIVE_PAT.search(str(v)) for k, v in eff.items()):', "if False:"),
    "RM2 shim logs to /dev/null": ('>> "${{CC_SHIM_LOG:-/dev/null}}"', ">> /dev/null"),
    "RM3 shim dir not on the child PATH": ("    e[\"PATH\"] = f\"{SHIM_DIR}:{e['PATH']}\"", "    pass"),
    "RM4 counts parser keeps the FIRST summary": ("last[kind] = int(m.group(2) or m.group(3))", "last.setdefault(kind, int(m.group(2) or m.group(3)))"),
    "RM5 C6 handshake without the guard": ("        guard(cmd, env, str(PROJ))\n        L = launch_prefix(tdir, str(PROJ), env, binds)", "        L = launch_prefix(tdir, str(PROJ), env, binds)"),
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
    "RV1 path channel checks only `claude`": ("            for n in SHIM_NAMES:\n                data, st, why = _read_nofollow(n, dir_fd=dfd)", "            for n in SHIM_NAMES[:1]:\n                data, st, why = _read_nofollow(n, dir_fd=dfd)"),
    "RV1b shim content (sha256) not checked": (" or hashlib.sha256(data).hexdigest() != SHIM_SHA.get(n):", ":"),
    "RV2 C5 scratch_rm false-positive control dropped": ('if not (ex["rm_rf_home"] == 2 and ex["echo"] == 0 and ex["scratch_rm"] == 0):', 'if not (ex["rm_rf_home"] == 2 and ex["echo"] == 0):'),
    "RV3 C6 negative control vacuous": ('ctrl = nc.get("started") is True and nc.get("initialize") is False', "ctrl = True"),
    "RV4 shim misses the ~/.claudeN spellings": ('|*.claude[1-5]|*.claude[1-5]/*) c=native', ') c=native'),
    "RV5 C1 ignores a non-zero --version exit": ("    if rc != 0 or not m:\n", "    if not m:\n"),
    "RV6 shim-first check accepts any dir named like ours": ("    if first != str(SHIM_DIR) or not _shims_intact():", "    if not _shims_intact():"),
    "RV7 C6 records a fixed tool list": ('res["tools"] = sorted(x["name"] for x in t["result"]["tools"]) if t and "result" in t else None', 'res["tools"] = ["tool_codegraph"] if t and "result" in t else None'),
    # ---- round 5: static resolution, model-call identity
    "D-symlink d20_resolve does not follow symlinks": ("        if stat.S_ISLNK(st.st_mode):\n            hops += 1", "        if False:\n            hops += 1"),
    "D-readjson _read_json reads a native-resolving file": ('    if nat or not r:\n        return None, "NOT-READ(D20)"', '    if False:\n        return None, "NOT-READ(D20)"'),
    "D-cwd child cwd channel dropped": ("    if cwd is not None and is_native(cwd):", "    if False:"),
    "D-argvres resolved argv channel dropped": ('    if any(("/" in t or t.startswith("~")) and is_native(t, base) for t in toks):', "    if False:"),
    "D-envres env values resolved lexically only": ('    return any(part.startswith(("/", "~")) and is_native(part) for part in v.split(":"))', "    return False"),
    "D-pathres PATH filter lexical only": (' and not NATIVE_PAT.search(x) and not is_native(x))', ' and not NATIVE_PAT.search(x))'),
    "D-lumen lumen candidate followed into a native dir": ("        if nat or not base or not os.path.isdir(base):", "        if not base or not os.path.isdir(base):"),
    "D-lumenprov lumen provenance not recorded": ('        LUMEN_PROVENANCE.update({"source": f"~/{root}", "version": v, "path": c})', "        pass"),
    "C1-m43 native PATH entry before claude ignored": ("    if PARENT_PATH_NATIVE_BEFORE_CLAUDE:", "    if False:"),
    # ---- round 5: kernel measurement
    "K-breach a measured breach does not stop the run": ("    if v.breaches:\n        KERNEL[\"breaches\"] += 1", "    if False:\n        KERNEL[\"breaches\"] += 1"),
    "K-nostrace children run unmeasured when strace is absent": ('    if not STRACE:\n        _close_fd(fd)\n        raise D20Blind("BLIND: kernel trace', '    if False:\n        _close_fd(fd)\n        raise D20Blind("BLIND: kernel trace'),
    "K-execsha exec'd binaries not hashed": ("        sha, st, why = _hash_nofollow(host)\n", '        sha, st, why = "", None, "mutant: not hashed"\n'),
    "K-procs answering process not recorded": ('            res["answer_procs"] = _descendants(p.pid)', "            pass"),
    # ---- round 5: import-time refusal
    "I-tmpdir TMPDIR in a native dir accepted": ("if is_native(TMPBASE):", "if False:"),
    "I-project project root resolving native accepted": ("if _proj_nat or not _proj_res:", "if not _proj_res:"),
    "I-cwd harness cwd in a native dir accepted": ('if _cwd is None or is_native(_cwd, "/"):', "if _cwd is None:"),
    "C5-blind settings NOT-READ(D20) reported as plain FAIL": ('        if any(v["d20_not_read"] for v in reg.values()):', "        if False:"),
    "C5-default child cwd not the project root": ("    cwd = str(cwd) if cwd is not None else str(PROJ)", "    cwd = str(cwd) if cwd is not None else None"),
    # ---- structural re-fix (T7..T11, own mutants HM*): jail + verifier wiring
    "HM1 jail dropped from the launch prefix": ('"-o", str(tdir / "t"), "--", *jail]', '"-o", str(tdir / "t"), "--"]'),
    "HM2 m5-4 no-jail check dropped": ('    if (not isinstance(jail, list) or len(jail) < 2 or jail[-1] != "--" or not bw\n            or not J._same_file(str(jail[0]), bw)):', "    if False:"),
    "HM3 breach caught inside the loop (run goes on)": ('        except D20Blind as e:\n            verdict, why, iters = "BLIND"', '        except (D20Blind, D20Breach) as e:\n            verdict, why, iters = "BLIND"'),
    "HM4 preflight result ignored": ("    reasons = preflight()\n    if reasons:", "    reasons = preflight()\n    if False:"),
    "HM5 C1 opt-in accepted as any non-empty value": ('if os.environ.get("CC_ALLOW_REAL_CLAUDE_VERSION") != "1":', 'if not os.environ.get("CC_ALLOW_REAL_CLAUDE_VERSION"):'),
    "HM6 C1 argv extended with -p": ('sh([J.REAL_CLAUDE_IN_JAIL, "--version"], **kw)', 'sh([J.REAL_CLAUDE_IN_JAIL, "--version", "-p"], **kw)'),
    "HM7 versioned siblings of the real binary not collected": ("                    cands += [os.path.join(", "                    cands += [] and [os.path.join("),
    "HM8 jail env inherits the caller HOME/TMPDIR": ('    out = {k: v for k, v in env.items() if k not in ("HOME", "TMPDIR")}', "    out = dict(env)"),
    "HM9 a blind verifier verdict accepted": ("    if v.blind:\n        KEEP_TRACE[0] = True  # N6", "    if False:\n        KEEP_TRACE[0] = True  # N6"),
    "HM10 trace dir left behind on a refused launch": ("        d.rmdir()  # nothing was launched", "        pass  # nothing was launched"),
    "HM11 project bound read-write for every child": ("                  project_rw: bool = False) -> Launch:", "                  project_rw: bool = True) -> Launch:"),
    # ---- round 2 of the v2 vehicle (F10): one mutant per new mechanism, each with an assertion killer (J9..J21)
    "K-nostrace2 a missing strace replaced by a PATH lookup (reviewer's variant)": ('    if not STRACE:\n        _close_fd(fd)\n        raise D20Blind("BLIND: kernel trace (strace) unavailable: nothing launched")\n    argv = [STRACE, ', '    argv = [STRACE or "strace", '),
    "HM12 the whole tool dir allowlisted (not the exact destinations)": ("    return base + ([t.dest for t in launch.tool_binds] if launch is not None else [])", "    return base + ([TOOLS_IN_JAIL] if launch is not None and launch.tool_binds else [])"),
    "HM13 (RX15) /tmp added to the exec allowlist": ('_proj_r() or str(PROJ), str(SCRATCH_REAL)]\n    return base', '_proj_r() or str(PROJ), str(SCRATCH_REAL), "/tmp"]\n    return base'),
    # ---- structural round 3 (review of 0cace7c8): RV8 / RV9 re-anchored on the structured drain flag (the verbatim
    #      anchors named the removed marker parse); RV8s re-adds that parse (a child's own stderr sets the flag)
    "RV8 (reviewer r2, re-anchored) sh() drops the drain_timeout record": ('    ent["drain_timeout"] = drain_lost\n', "    pass\n"),
    "RV8b (round 3, F-F) a lost drain not BLIND": ("    if drain_lost:\n        raise D20Blind(", "    if False:\n        raise D20Blind("),
    "RV8s (round 3, F-F) the drain flag read back from the child's stderr": ('    ent["drain_timeout"] = drain_lost\n', '    ent["drain_timeout"] = drain_lost or HARNESS_DRAIN_MARK in (err or "")\n'),
    "RV9 (reviewer r2, re-anchored) sh() drains without a bound (the round-1 fix reverted)": ("        out, err, drain_lost = _drain_after_kill(p)\n", "        _kill_jail(p); out, err = p.communicate(); drain_lost = False\n"),
    "HM14 the structural jail-argv check ignored": ("    probs = J.check_argv(jail, tb, rc_src, scratch=SCRATCH, project=PROJ)\n    if probs:", "    probs = J.check_argv(jail, tb, rc_src, scratch=SCRATCH, project=PROJ)\n    if False:"),
    "HM15 (F6) breach evidence never saved": ("    if _EVID_FD[0] is None:\n        return False\n    sub", "    if True:\n        return False\n    sub"),
    "HM16 (F6) an unsaved breach trace not kept": ("            KEEP_TRACE[0] = True  # F6", "            pass  # F6"),
    "HM17 (F1) trace root inside the scratch": ('TRACE_DIR = pathlib.Path(os.path.realpath(tempfile.mkdtemp(prefix="cct.", dir=TMPBASE)))', 'TRACE_DIR = SCRATCH_REAL / "trace"'),
    "HM18 strace --kill-on-exit dropped": ('"--kill-on-exit", "-o", str(tdir / "t")', '"-o", str(tdir / "t")'),
    "HM19 (F1) the verifier not told the launcher (root_exec)": ("root_exec=launch.jail[0])", "root_exec=None)"),
    "HM20 (F2/F3) exec hashing walk not bounded by the binds": ("    r, why = _walk(jpath, bound=lambda q: _near(q, roots))", "    r, why = _walk(jpath, cw=tuple(_CW))"),
    "HM21 (F6) evidence-dir replacement not detected": ("    return (st.st_dev, st.st_ino) != (_EVID_FD[1].st_dev, _EVID_FD[1].st_ino)", "    return False"),
    "HM22 (F6) index written by path (follows a replaced evidence dir)": ('    _evid_write("index.json", json.dumps(index, indent=2, sort_keys=True).encode())', '    (EVID / "index.json").write_bytes(json.dumps(index, indent=2, sort_keys=True).encode())'),
    "HM23 (F2/F3) C1 unidentified execs not BLIND": ("    if launch.real_src:  # C1: every exec must be identified", "    if False:  # C1: every exec must be identified"),
    "HM24 (RV5-4) B2-copy breach not added": ("    for jp in copies:  # RV5-4", "    for jp in []:  # RV5-4"),
    "HM25 (F2/F3) shim log read through a planted symlink": ("            data, _st, why = _read_nofollow(SHIM_LOG.name, dir_fd=sfd)", '            data, _st, why = SHIM_LOG.read_bytes(), None, ""'),
    "HM26 (F8) preflight self-check without the trace-root needle": ("tool_binds=tb, invisible=[str(needle)])", "tool_binds=tb, invisible=[])"),
    "HM27 (F8) preflight self-check without a tool bind": ("tool_binds=tb, invisible=[str(needle)])", "tool_binds=(), invisible=[str(needle)])"),
    "HM28 (round-2 sweep) parent-PATH claude stat-ed before its resolution is judged": (
        "        cr, cnat = d20_resolve(c)\n        if cnat:\n            pre.append(c)\n            continue\n        if cr and os.path.isfile(cr) and os.access(cr, os.X_OK):",
        "        cr = c\n        if cr and os.path.isfile(cr) and os.access(cr, os.X_OK):"),
    "HM29 (round-2 sweep) strace/lumen PATH lookups follow a candidate into a native dir": (
        "        cr, cnat = d20_resolve(c)\n        if cnat or not cr:\n            continue\n        if os.path.isfile(cr) and os.access(cr, os.X_OK):\n            return c",
        "        if os.path.isfile(c) and os.access(c, os.X_OK):\n            return c"),
    # ---- round 3 (structural, N2/N6/N8 and the reviewer's NX9), each killed by an assertion in J13/J18/J25..J28
    "HM30 (N2) start cwd re-resolved on the host after the run": ("start_cwd=launch.start_cwd, root_exec", "start_cwd=str(J.resolve_bind_source(pathlib.Path(launch.start_cwd))), root_exec"),
    "HM31 (N2) an untyped verifier error escapes _verify": ("    except Exception as e:  # noqa: BLE001 - every failure to verify", "    except ZeroDivisionError as e:  # noqa: BLE001 - every failure to verify"),
    "HM32 (N2) main() lets an untyped error escape (exit 1, no index)": ("    except Exception as e:  # noqa: BLE001 - N2: an untyped error", "    except ZeroDivisionError as e:  # noqa: BLE001 - N2: an untyped error"),
    "HM33 (N6) a BLIND trace deleted before the raise": ("        KEEP_TRACE[0] = True  # N6", "        shutil.rmtree(tdir, ignore_errors=True)  # N6"),
    "HM34 (N8) launcher checked by name, not identity": ("            or not J._same_file(str(jail[0]), bw)):", '            or not str(jail[0]).endswith("bwrap")):'),
    "HM35 (N6) index does not name the kept trace root": ("    if KEEP_TRACE[0]:  # N6: a BLIND", "    if False:  # N6: a BLIND"),
    "NX9 (reviewer) _host_file accepts a walk that leaves the binds": ("    if why or not r or not any(_under(r, x) for x in roots):", "    if not r:"),
    "RX16 (reviewer) native-valued env vars not dropped": ('if k != "PATH" and _valueish_native(v):', "if False:"),
    # ---- round 4 (structural): the reviewer's surviving harness mutant, adopted verbatim, killed by J29
    "RY26 (reviewer) start_cwd fixed to the project": ('self.start_cwd = os.path.normpath(jail[jail.index("--chdir") + 1])', 'self.start_cwd = os.path.normpath(str(PROJ))'),
    # ---- round-5 review (structural replacement, F5-3/F5-4): the reviewer's harness mutants RH2..RH6 adopted verbatim
    #      (killed by the fake-sh tests F5-3/RH* and the real C8 cases T1..T4), plus the new fail-closed sh() and the C8 bound
    "RH2 (reviewer) C7 harness timeout not turned BLIND": ('        _no_timeout(rc, "the label generator")\n', ""),
    "RH3 (reviewer) C1 --version harness timeout not turned BLIND": ('    _no_timeout(rc, "claude --version")\n', ""),
    "RH4 (reviewer) guard-probe harness timeout not turned BLIND": (
        'return _no_timeout(sh([JAIL_PY, "-I", target], input=payload, timeout=30, binds=binds)[0], "a guard probe")',
        'return sh([JAIL_PY, "-I", target], input=payload, timeout=30, binds=binds)[0]'),
    "RH5 (reviewer) C8 a timeout masks a genuine suite failure": ("    if timed and not bad:", "    if timed:"),
    "RH6 (reviewer) _no_timeout keyed on rc 124 instead of the sentinel": (
        "    if rc == HARNESS_TIMEOUT_RC:\n        raise D20Blind", "    if rc == 124:\n        raise D20Blind"),
    "HM40 (F5-3) sh() does not fail closed on a timeout by default": (
        '    if on_timeout == "blind":\n        _no_timeout(rc, ', '    if False:\n        _no_timeout(rc, '),
    "HM41 (F5-3) C8 does not opt into the sentinel (a slow suite aborts C8)": (
        'project_rw=True, on_timeout="sentinel")', 'project_rw=True)'),
    "HM42 (F5-3) the C1 negative control's timeout not turned BLIND": (
        '    _no_timeout(rc2, "the C1 negative control")', '    pass'),
    "HM43 (F5-3) sh() accepts an unknown on_timeout mode": (
        "    if on_timeout not in SH_ON_TIMEOUT:\n        raise ValueError", "    if False:\n        raise ValueError"),
    "HM44 (F5-4) the C8 budget override not capped": ("    return C8_SUITE_TIMEOUT_DEFAULT if n <= 0 else min(n, C8_SUITE_TIMEOUT_MAX)",
                                                     "    return C8_SUITE_TIMEOUT_DEFAULT if n <= 0 else n"),
    "HM45 (F5-4) a long digit string passed to int()": ('    if len(v.lstrip("0")) > 9:\n        return C8_SUITE_TIMEOUT_MAX\n', ""),
}
# Round-5 mutants whose target code was REMOVED by T7 (the static model-call resolver and the harness's own trace parser):
# recorded here, not silently dropped.  The behaviours they guarded are now owned by the jail + verifier and tested there.
NOT_APPLICABLE = {
    "R-modelcall real claude -p allowed": "static model_call channel removed (T7); outside C1 the binary is not mounted: P7 + J7 test it",
    "R-wrapper model-call check only on argv[0]": "_tokens removed (T7); wrapper shapes are P7 cases (never ran: not mounted)",
    "R-shc sh -c sub-tokens not scanned": "_tokens removed (T7); the verifier reads execs from the kernel (test_d20_verifier.py RP1 shapes)",
    "R-inode real-claude identity by path only (no inode)": "the verifier knows the real binary only by its in-jail bind path (F2/F3); copies and hard links are found by the harness (_is_real_copy: inode, or size + sha256): J7, HM7, HM24",
    "K-native kernel native paths not counted": "moved to d20_verifier.py B3; mutants VM9 / RV5-* in test_d20_verifier.py",
    "K-resolve kernel paths judged lexically only": "moved to d20_verifier.py; F9/F10 and the cwd-tracking fixtures",
    "K-beyond kernel model calls not counted": "moved to d20_verifier.py B2; RV5-1/RV5-2 in test_d20_verifier.py",
    "K-real kernel real-claude execs not counted": "moved to d20_verifier.py; J6 (real_claude_runs) + RV5-* mutants",
}
_FIRST_FAIL = re.compile(r"^FAIL .*$", re.M)  # the first FAIL line of whichever suite killed the mutant


def run(item):
    name, (old, new) = item
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as td:
        td = pathlib.Path(td)
        (td / "scripts/testing").mkdir(parents=True)
        (td / "scripts/hooks").mkdir(parents=True)
        for f in ("test_live_claude_matrix.py", "test_live_claude_matrix_jail.py", "d20_jail.py", "d20_verifier.py"):
            shutil.copy(HERE / f, td / "scripts/testing/")
        shutil.copy(ROOT / "scripts/hooks/guard-destructive-paths.py", td / "scripts/hooks/")
        src = (HERE / "live_claude_matrix.py").read_text()
        if src.count(old) != 1:
            return name, f"MUTATION-DID-NOT-APPLY (blind, matches={src.count(old)})", ""
        (td / "scripts/testing/live_claude_matrix.py").write_text(src.replace(old, new))
        r = None
        for suite in ("test_live_claude_matrix_jail.py", "test_live_claude_matrix.py"):  # the fast jail suite first
            try:
                r = subprocess.run([*PY, str(td / "scripts/testing" / suite)], capture_output=True, text=True, timeout=900,
                                   env=_mutant_env(), cwd=str(td))
            except subprocess.TimeoutExpired:
                return name, "KILLED-BY-TIMEOUT", suite
            if r.returncode != 0:
                break
        return (name, *classify(r.returncode, r.stdout, r.stderr))


ANCHOR_DRIFT_RC = 3  # test_d20_verifier.py / test_d20_jail.py: only their mutant table's anchors failed


def classify(rc: int, out: str, err: str) -> tuple[str, str]:
    """-> (result, why) of one mutant's suite run.  Structural round 2 (mutant-table rule): a suite that failed ONLY
    because its own mutant table no longer matches the mutated source (ANCHOR-DRIFT lines, no FAIL line) is a FAILURE
    of this run, never a kill: the mutated behaviour was not shown to be caught."""
    if rc == 0:
        return "SURVIVED", ""
    m = _FIRST_FAIL.search(out)
    if m:
        return "KILLED", m.group(0)[:150]
    drift = [ln for ln in out.splitlines() if ln.startswith("ANCHOR-DRIFT:")]
    if drift or rc == ANCHOR_DRIFT_RC:
        return "ANCHOR-DRIFT (not a kill)", (drift[0] if drift else f"rc {rc}")[:150]
    tail = ((err or out).strip().splitlines() or [""])[-1]
    return "KILLED-BY-CRASH", tail[:150]


def _env(amb):
    e = {k: v for k, v in os.environ.items() if k != "CLAUDE_CONFIG_DIR"}
    if amb:
        e["CLAUDE_CONFIG_DIR"] = amb
    return e


def _mutant_env():
    """The environment of every mutant run (F9 of review round 1): a fixed synthetic CLAUDE_CONFIG_DIR, never the outer
    value of this process."""
    return _env(MUTANT_AMBIENT)


def _resolves_native(p: str) -> bool:
    """Walk p component by component; a component NAMED like a native dir is never lstat-ed (D20), a symlink's target is
    followed from readlink alone, and the components after a missing one are judged lexically."""
    queue, cur, hops = p.split("/"), "/", 0
    while queue:
        c = queue.pop(0)
        if c in ("", "."):
            continue
        if c == "..":
            cur = os.path.dirname(cur) or "/"
            continue
        if _NATIVE_CFG_RE.match(c):
            return True
        nxt = os.path.join(cur, c)
        try:
            st = os.lstat(nxt)
        except OSError:  # missing: the rest is judged lexically
            return any(_NATIVE_CFG_RE.match(x) for x in queue)
        if stat.S_ISLNK(st.st_mode):
            hops += 1
            if hops > 40:
                return True  # a loop: fail closed
            try:
                tgt = os.readlink(nxt)
            except OSError:
                return True
            if tgt.startswith("/"):
                cur = "/"
            queue = tgt.split("/") + queue
        else:
            cur = nxt
    return False


def outer_refusal(v):
    """-> a reason when the OUTER CLAUDE_CONFIG_DIR is native-classed (F9), else None.  Native-classed: any path
    component named .claude (the `claude` alias) or .claude1..5 / .claude-claude1..5, before or after `~` expansion and
    normalisation, or a path that resolves into one through symlinks.  Never stats a native-named path."""
    if not v or not str(v).strip():
        return None
    raw = os.path.expanduser(str(v).strip())
    if any(_NATIVE_CFG_RE.match(c) for c in raw.split("/")):  # normalising never creates a component name: raw suffices
        return f"the outer CLAUDE_CONFIG_DIR {str(v)[:80]!r} names a native alias config dir"
    if raw.startswith("/") and _resolves_native(raw):
        return f"the outer CLAUDE_CONFIG_DIR {str(v)[:80]!r} resolves into a native alias config dir"
    return None


def selftest():
    """F9: the runner's own environment rules.  Pure: no suite, no mutant, no child process."""
    res = []

    def chk(what, ok):
        res.append(ok)
        print(f"{'PASS' if ok else 'FAIL'} {what}")
    home = os.path.expanduser("~")
    for v in ("/nonexistent/synthetic/.claude-claude5", f"{home}/.claude-claude3", "~/.claude3", "/x/.claude", "~/.claude",
              "/x/.claude-claude1/sub", " /x/.claude-claude2", "/x/./.claude4/", "/x/y/../.claude-claude5"):
        chk(f"outer {v!r} is refused (native-classed)", outer_refusal(v) is not None)
    for v in (None, "", "/nonexistent/synthetic/.claude-prov-review", "/x/.claude-prov-chutes", "/x/claude6", "/x/.claude10"):
        chk(f"outer {v!r} is accepted", outer_refusal(v) is None)
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as td:  # symlinks to nonexistent synthetic targets only
        os.symlink("/nonexistent/synthetic/.claude-claude5", os.path.join(td, "cfg"))
        os.symlink("/nonexistent/synthetic/.claude-prov-x", os.path.join(td, "prov"))
        chk("an outer value that is a symlink into a native-named dir is refused", outer_refusal(os.path.join(td, "cfg")) is not None)
        chk("an outer value that is a symlink into a provider dir is accepted", outer_refusal(os.path.join(td, "prov")) is None)
    saved = os.environ.get("CLAUDE_CONFIG_DIR")
    try:
        os.environ["CLAUDE_CONFIG_DIR"] = "/nonexistent/synthetic/.claude-claude5"
        e = _mutant_env()
        chk("a mutant run never inherits the outer value", e.get("CLAUDE_CONFIG_DIR") != os.environ["CLAUDE_CONFIG_DIR"])
        chk("a mutant run gets a synthetic, non-native value", str(e.get("CLAUDE_CONFIG_DIR", "")).startswith("/nonexistent/synthetic/")
            and outer_refusal(e.get("CLAUDE_CONFIG_DIR")) is None)
    finally:
        if saved is None:
            os.environ.pop("CLAUDE_CONFIG_DIR", None)
        else:
            os.environ["CLAUDE_CONFIG_DIR"] = saved
    chk("an anchor-drift-only suite failure is not a kill", classify(3, "PASS: a\nANCHOR-DRIFT: mutant X\n", "")[0].startswith("ANCHOR-DRIFT"))
    chk("an anchor-drift exit code without the line is not a kill", classify(3, "PASS: a\n", "")[0].startswith("ANCHOR-DRIFT"))
    chk("a FAIL line next to an anchor drift is a kill (behaviour caught)",
        classify(1, "ANCHOR-DRIFT: mutant X\nFAIL [J30] breach masked\n", "")[0] == "KILLED")
    chk("control: rc 0 survives, a crash without FAIL is KILLED-BY-CRASH",
        classify(0, "", "")[0] == "SURVIVED" and classify(1, "PASS: a\n", "Traceback\nValueError")[0] == "KILLED-BY-CRASH")
    print(f"RESULT: pass={sum(res)} fail={len(res) - sum(res)}")
    return 0 if all(res) else 1


def baseline():
    ok = True
    r = subprocess.run([*PY, str(HERE / "test_live_claude_matrix_jail.py")], capture_output=True, text=True, timeout=900, env=_env(None))
    print(f"baseline (unmutated) jail suite: {'PASS' if r.returncode == 0 else 'FAIL'} {r.stdout.strip().splitlines()[-1] if r.stdout.strip() else ''}", flush=True)
    ok = ok and r.returncode == 0
    for nm, amb in AMBIENTS.items():
        r = subprocess.run([*PY, str(HERE / "test_live_claude_matrix.py")], capture_output=True, text=True, timeout=900, env=_env(amb))
        summ = [ln for ln in r.stdout.splitlines() if ln.startswith("SELFTEST:")]
        print(f"baseline (unmutated) self-test, ambient={nm}: {'PASS' if r.returncode == 0 else 'FAIL'} {summ[-1] if summ else '(no summary)'}", flush=True)
        if r.returncode != 0:
            ok = False
            print("\n".join(ln for ln in r.stdout.splitlines() if ln.startswith("FAIL"))[:600])
    return ok


def main():
    if selftest() != 0:  # the runner's own F9 rules are checked on every run (the full-suite manifest runs main())
        print("RUNNER-SELFTEST-FAIL: mutants NOT run")
        return 1
    why = outer_refusal(os.environ.get("CLAUDE_CONFIG_DIR"))
    if why:
        print(f"REFUSED (F9): {why}; run with a synthetic value, e.g. CLAUDE_CONFIG_DIR=/nonexistent/synthetic/.claude-prov-review")
        return 2
    if not baseline():
        print("BASELINE-FAIL: mutants NOT run (no mutant may be reported KILLED against a failing baseline)")
        return 1
    tally: dict[str, int] = {}
    for name, why in NOT_APPLICABLE.items():
        print(f"{'NOT_APPLICABLE':34s} {name}  <- {why}", flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as ex:  # brief: at most 2 heavy processes
        for name, res, why in ex.map(run, MUTS.items()):
            print(f"{res:34s} {name}" + (f"  <- {why}" if why else ""), flush=True)
            tally[res.split(" ")[0]] = tally.get(res.split(" ")[0], 0) + 1
    print(f"MUTANTS: total={len(MUTS)} not_applicable={len(NOT_APPLICABLE)} " + " ".join(f"{k}={v}" for k, v in sorted(tally.items())))
    killed = sum(v for k, v in tally.items() if k.startswith("KILLED"))
    print(f"MUTANTS-KILLED: {killed}/{len(MUTS)} (by assertion {tally.get('KILLED', 0)}, by crash {tally.get('KILLED-BY-CRASH', 0)}, by timeout {tally.get('KILLED-BY-TIMEOUT', 0)})")
    return 0 if killed == len(MUTS) else 1


if __name__ == "__main__":
    sys.exit(selftest() if sys.argv[1:] == ["--selftest"] else main())
