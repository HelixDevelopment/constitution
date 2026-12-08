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
    # class A: the resolved target
    ("A1_home_check_off", 'if os.path.realpath(environ.get("HOME") or "/nonexistent-home") != os.path.realpath(real_home):', "if False:"),
    ("A2_xdg_check_off", "if k in environ and os.path.realpath(environ[k]) != ", "if False and k in environ and os.path.realpath(environ[k]) != "),
    ("A3_opencode_env_ignored", "out += ocv if honoured is None else [k for k in ocv if k in honoured]", "out += []"),
    ("A4_blind_enum_fail_open", "out += ocv if honoured is None else", "out += [] if honoured is None else"),
    ("A5_enum_needles_off", "if _NEEDLE_PRESENT not in names or _NEEDLE_ABSENT in names:", "if False:"),
    ("A6_cwd_no_ancestors", "for a in [d] + list(d.parents):", "for a in [d]:"),
    ("A7_cwd_not_a_redirect", '        env_redirects.append("CWD_PROJECT_CONFIG")', "        pass"),
    ("A8_blind_enum_not_a_redirect", '        env_redirects.append("ENV_ENUMERATION_BLIND")', "        pass"),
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
    # class C: process lifetime
    ("C1_pid_guard_off", "if not isinstance(pid, int) or pid <= 1 or pid == os.getpid():", "if not isinstance(pid, int):"),
    ("C2_starttime_guard_off", "if starttime(pid) != st:", "if False:"),
    ("C3_no_token_in_child_env", "env[TOKEN_VAR] = _TOKEN[0]", "pass"),
    ("C4_run_not_own_group", "env=env if env is not None else child_env(), start_new_session=True)",
     "env=env if env is not None else child_env(), start_new_session=False)"),
    ("C5_kill_leader_only", "os.killpg(pg, sig)", "p.send_signal(sig)"),
    ("C6_control_always_seen", "            if c.pid in token_procs(tok):", "            if True:"),
    ("C7_control_canary_without_token", 'stderr=subprocess.DEVNULL, env=child_env(), start_new_session=True)\n    except OSError:',
     'stderr=subprocess.DEVNULL, env={k: v for k, v in child_env().items() if k != TOKEN_VAR}, start_new_session=True)\n    except OSError:'),
    ("C8_control_canary_left_alive", "    finally:\n        kill_own(c)\n    return seen", "    finally:\n        pass\n    return seen"),
    # owed item: credential on an MCP command line, names only
    ("S1_cred_names_dropped", "            out.append(name)\n    return sorted(out)", "            out.append(name)\n    return []"),
]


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
        for name, old, new in MUTANTS:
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
