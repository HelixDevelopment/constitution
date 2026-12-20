#!/usr/bin/env python3
"""Paired §1.1 mutation runner for the OpenCode matrix driver UNIT checks (classes A/B/C + the owed credential item).

Each mutant rewrites ONE anchored span of a COPY of the driver (anchor must occur exactly once), runs the unit suite against the
copy through OCM_DRV, and counts the mutant KILLED when the suite exits non-zero. A pristine run first must exit 0 (control).
Hermetic: no network, no model call, the real opencode binary is never executed. Writes only under a private mkdtemp dir.
Run: python3 -I tests/opencode_live/unit_mutants.py     -> one line per mutant, then `killed=K survived=S anchor_errors=E`.
"""
import os, pathlib, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
DRV = HERE.parents[1] / "scripts/testing/opencode_live_matrix.py"
UNITS = HERE / "test_opencode_matrix_units.py"

MUTANTS = [
    # class A: the resolved target (child side)
    ("A1_home_check_off", 'if os.path.realpath(environ.get("HOME") or "/nonexistent-home") != os.path.realpath(real_home):', "if False:"),
    ("A2_xdg_check_off", "if k in environ and os.path.realpath(environ[k]) != ", "if False and k in environ and os.path.realpath(environ[k]) != "),
    ("A3_opencode_in_child_ignored", 'out += sorted(k for k in environ if k.startswith("OPENCODE_"))', "out += []"),
    ("A4_runtime_dir_check_off", 'if "XDG_RUNTIME_DIR" in environ and os.path.realpath', 'if False and "XDG_RUNTIME_DIR" in environ and os.path.realpath'),
    ("A5_allowlist_bypassed", "env = {k: v for k, v in src.items() if k in ENV_PASS or k.startswith(ENV_PASS_PREFIXES) or k in ENV_XDG}", "env = dict(src)"),
    ("A6_cwd_no_ancestors", "for a in [d] + list(d.parents):", "for a in [d]:"),
    ("A7_cwd_not_a_redirect", '        env_redirects.append("CWD_PROJECT_CONFIG")', "        pass"),
    ("A8_driver_env_not_a_redirect", 'env_redirects += [f"DRIVER_ENV:{k}" for k in driver_env_inputs(environ)]', "pass"),
    ("A9_ld_prefix_dropped", 'DRIVER_ENV_PREFIXES = ("LD_", "OPENSSL_")', 'DRIVER_ENV_PREFIXES = ("OPENSSL_",)'),
    ("A10_python_inputs_ignored", '        out += [k for k in environ if k.startswith("PYTHON")]', "        pass"),
    ("A11_resolver_names_dropped", '"HOSTALIASES", "RES_OPTIONS", "LOCALDOMAIN", ', ""),
    ("A12_hosts_substring", "return any(h in [t.lower().rstrip(\".\") for t in ln.split(\"#\", 1)[0].split()[1:]] for ln in lines)",
     "return any(h in ln.lower() for ln in lines)"),
    # F3: empty knobs
    ("F3a_empty_refusal_off", 'empty = [k for k in REFUSE_EMPTY if os.environ.get(k) == ""]', "empty = []"),
    ("F3b_empty_knob_not_recorded", 'setv = {k: clean(v) for k, v in environ.items() if k.startswith("OC_")}',
     'setv = {k: clean(v) for k, v in environ.items() if k.startswith("OC_") and v != ""}'),
    ("F3c_api_path_not_refused", 'REFUSE_EMPTY = ("OC_BIN", "OC_EXPECT_VERSION", "OC_API_PATH", ', 'REFUSE_EMPTY = ("OC_BIN", "OC_EXPECT_VERSION", '),
    # F9 / F11 / R4 / R6 / R17: target fence
    ("F9_ancestor_config_not_refused", "        if projcfg:                                   # F9", "        if False:"),
    ("F11a_xdg_not_pinned", "        for k, d in XDG_DEFAULTS.items():\n            env[k] = str(HOME / d)", "        pass"),
    ("F11b_cfg_ignores_xdg", 'CFG = _xdg_dir("XDG_CONFIG_HOME") / "opencode/opencode.json"', 'CFG = HOME / ".config/opencode/opencode.json"'),
    ("R4_child_home_not_set", '    env["HOME"] = str(HOME)\n    if _OC_HOME_SET:', "    if _OC_HOME_SET:"),
    ("R6_run_cwd_inherited", "text=True, cwd=child_cwd(),", "text=True, cwd=None,"),
    ("R6b_cwd_guard_off", '    if not CWD:\n        raise RuntimeError', '    if False:\n        raise RuntimeError'),
    ("R17_private_cwd_shared", 'return tempfile.mkdtemp(prefix="ocm-cwd.", dir=tempfile.gettempdir())', "return tempfile.gettempdir()"),
    # F4: one row of the shared credential table removed at a time (every row is load-bearing), and the two consumers
    ("F4z_clean_skips_table", "    for _, rx in CRED_RES:\n        s = _redact_one(rx, s)", "    pass"),
    ("F4y_detector_own_rule", "    return any(rx.search(s) for _, rx in CRED_RES)", '    return "password" in s'),
    # class B: protocol parsing
    ("B1_stop_after_first_event", "                data = []\n                for m in _messages(obj)",
     "                data = []\n                if not (isinstance(obj, dict) and obj.get('id') == 1): return None, st\n                for m in _messages(obj)"),
    ("B2_json_media_substring", 'return m == "application/json" or', 'return "json" in m or'),
    ("B3_protover_unchecked", 'isinstance(msg["result"].get("protocolVersion"), str) and bool(msg["result"]["protocolVersion"])', "True"),
    ("B4_sse_media_substring", 'media_type(ctype) == "text/event-stream" else FAIL', '"event-stream" in (ctype or "") else FAIL'),
    ("B5_sse_read_timeout_escapes", '        except (TimeoutError, socket.timeout):\n            st["read_timeout"] = True\n            break',
     "        except ZeroDivisionError:\n            break"),
    ("B6_json_read_timeout_escapes", '        except (TimeoutError, socket.timeout):\n            st["read_timeout"] = True\n            return None, st',
     "        except ZeroDivisionError:\n            return None, st"),
    ("R8_sse_event_bound_off", ' and st["events"] < max_events:', ":"),
    # R14: the byte bound has two sites since F5 (loop guard + bounded readline); either alone caps the total at max_bytes+1,
    # so removing one is an equivalent mutant. R14 removes the whole bound; F5 below removes only the per-line bound.
    ("R14_sse_byte_bound_off", 'st["bytes"] < max_bytes and st["events"] < max_events:\n        try:\n            line = stream.readline(max_bytes - st["bytes"] + 1)',
     'st["events"] < max_events:\n        try:\n            line = stream.readline()'),
    ("F5_readline_unbounded", 'line = stream.readline(max_bytes - st["bytes"] + 1)', "line = stream.readline()"),
    # class C: process lifetime
    ("C1_pid_guard_off", "if not isinstance(pid, int) or pid <= 1 or pid == os.getpid():", "if not isinstance(pid, int):"),
    ("C2_starttime_guard_off", "if starttime(pid) != st:", "if False:"),
    ("C3_no_token_in_child_env", "env[TOKEN_VAR] = _TOKEN[0]", "pass"),
    ("C4_run_not_own_group", "env=env if env is not None else child_env(), start_new_session=True)",
     "env=env if env is not None else child_env(), start_new_session=False)"),
    ("C5_kill_leader_only", "os.killpg(pg, sig)", "p.send_signal(sig)"),  # killpg-gate:allow mutation anchor text for the runner call, not a call
    ("C6_control_always_seen", "            if c.pid in token_procs(tok):", "            if True:"),
    ("C7_control_canary_without_token", 'cwd=child_cwd(), env=child_env(), start_new_session=True)\n    except OSError:',
     'cwd=child_cwd(), env={k: v for k, v in child_env().items() if k != TOKEN_VAR}, start_new_session=True)\n    except OSError:'),
    ("C8_control_canary_left_alive", "    finally:\n        kill_own(c)\n    return seen", "    finally:\n        pass\n    return seen"),
    ("R1_sweep_never_kills", "sig = signal.SIGTERM if r == 0 else signal.SIGKILL", "sig = signal.SIGTERM"),
    ("R18_kill_own_term_only", "for sig in (signal.SIGTERM, signal.SIGKILL):", "for sig in (signal.SIGTERM,):"),
    ("R5_environ_substring", 'return needle in (pid_dir / "environ").read_bytes().split(b"\\0")', 'return needle in (pid_dir / "environ").read_bytes()'),
    ("R13_uid_filter_off", "if int(d.name) == me or d.stat().st_uid != uid:", "if int(d.name) == me:"),
    ("R7_final_recheck_off", " and p != os.getpid() and starttime(p) == s}", " and p != os.getpid()}"),
    ("R2_blind_instrument_not_blind", "        elif not control:", "        elif False:"),
    ("R3_survivor_not_blind", '        if EXTRA["cleanup"]["remaining"]:', "        if False:"),
    ("F7a_startup_result_ignored", 'if fn is not None and not start["ok"]:', "if False:"),
    ("F7b_startup_no_control", 'res["ok"] = bool(control) and res["remaining"] == 0', 'res["ok"] = res["remaining"] == 0'),
    # owed item: credential on an MCP command line, names only
    ("S1_cred_names_dropped", "            out.append(name)\n    return sorted(out)", "            out.append(name)\n    return []"),
]
SHAPES = ("pem_private_key", "url_userinfo", "auth_scheme", "scheme_value", "key_assign", "key_flag_value", "short_p_attached",
          "known_token", "aws_key_id", "jwt", "long_token")


def shape_mutants(src: str) -> list:
    """F4: one mutant per row of CRED_SHAPES: the whole row line is removed (anchor = the row's own line)."""
    out = []
    for n in SHAPES:
        rows = [ln for ln in src.splitlines(keepends=True) if ln.startswith(f'    ("{n}", ')]
        out.append((f"F4_drop_row_{n}", rows[0] if len(rows) == 1 else f"<missing row {n}>", ""))
    return out


def run_units(drv: pathlib.Path, work: pathlib.Path) -> int:
    env = {k: v for k, v in os.environ.items() if not k.startswith("OC_")}
    env.update(OCM_DRV=str(drv), TMPDIR=str(work))
    return subprocess.run([sys.executable, "-I", str(UNITS)], env=env, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL, timeout=600).returncode


def main() -> int:
    src = DRV.read_text()
    work = pathlib.Path(tempfile.mkdtemp(prefix="ocm-umut."))
    try:
        if run_units(DRV, work) != 0:
            print("CONTROL_FAIL pristine units did not pass; no mutant result is meaningful"); return 2
        killed = survived = errors = 0
        for name, old, new in MUTANTS + shape_mutants(src):
            if src.count(old) != 1:
                errors += 1; print(f"ANCHOR_ERROR {name} (count={src.count(old)})"); continue
            m = work / f"{name}.py"; m.write_text(src.replace(old, new))
            rc = run_units(m, work)
            if rc != 0:
                killed += 1; print(f"KILLED {name}")
            else:
                survived += 1; print(f"SURVIVED {name}")
        print(f"killed={killed} survived={survived} anchor_errors={errors}")
        return 0 if survived == 0 and errors == 0 else 1
    finally:
        if str(work).startswith(tempfile.gettempdir().rstrip("/") + "/ocm-umut."):
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
