#!/usr/bin/env python3
"""Paired §1.1 mutation runner for the OpenCode matrix driver UNIT checks (classes A/B/C + the owed credential item).

Each mutant rewrites anchored spans of COPIES of the driver and/or the fence (every anchor must occur exactly once), runs the unit
suite against the copies through OCM_DRV / OCM_FENCE, and counts the mutant KILLED when the suite exits non-zero. A pristine run
first must exit 0 (control). Hermetic: no network, no model call, the real opencode binary is never executed. Writes only under
a private mkdtemp dir. OCM_ONLY_MUTANTS=a,b runs only the named mutants (diagnosis; a full run sets nothing).
Run: python3 -I tests/opencode_live/unit_mutants.py     -> one line per mutant, then `killed=K survived=S anchor_errors=E`.
"""
import os, pathlib, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
DRV = HERE.parents[1] / "scripts/testing/opencode_live_matrix.py"
FENCE = HERE / "fixtures/fence.py"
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
    # R14: the byte bound has two sites since F5 (loop guard + bounded readline). They are NOT equivalent (the round-2 note said
    # so and was wrong): the loop guard stops at max_bytes, the per-line bound alone admits one more line (max_bytes + 1 in
    # total). R14 removes both; F5 removes only the per-line bound; RM3 (below) removes only the loop guard (G7 boundary check).
    ("R14_sse_byte_bound_off", 'st["bytes"] < max_bytes and st["events"] < max_events:\n        try:\n            line = stream.readline(max_bytes - st["bytes"] + 1)',
     'st["events"] < max_events:\n        try:\n            line = stream.readline()'),
    ("F5_readline_unbounded", 'line = stream.readline(max_bytes - st["bytes"] + 1)', "line = stream.readline()"),
    # class C: process lifetime
    ("C1_pid_guard_off", "if not isinstance(pid, int) or pid <= 1 or pid == os.getpid():", "if not isinstance(pid, int):"),
    ("C2_starttime_guard_off", "if starttime(pid) != st:", "if False:"),
    ("C3_no_token_in_child_env", "env[TOKEN_VAR] = _TOKEN[0]", "pass"),
    ("C4_run_not_own_group", "env=env if env is not None else child_env(), start_new_session=True)",
     "env=env if env is not None else child_env(), start_new_session=False)"),
    ("C5_kill_leader_only", "os.killpg(pg, sig)", "p.send_signal(sig)"),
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
    # round 3 (own): G6 runtime dir, N5 per-iteration recheck
    ("G6_runtime_dir_not_dropped", '        env.pop("XDG_RUNTIME_DIR", None)\n', ""),
    ("N5_recheck_off", '                if appeared:\n                    EXTRA["project_configs_appeared"]',
     '                if False:\n                    EXTRA["project_configs_appeared"]'),
]
# Reviewer-authored mutants of round 2 (§11.4.194(6)(d)), adopted VERBATIM from rm_apply.py: a list of (target, old, new) edits,
# applied in order, each anchor exactly once. F = the fence, D = the driver.
F, D = "F", "D"
REVIEWER_MUTANTS = {
    "RM1_fence_network_off": [(F, 'elif event == "socket.connect" and len(args) >= 2:', 'elif False:'),
                              (F, 'elif event == "socket.getaddrinfo" and args and not _loopback(args[0]):', 'elif False:')],
    "RM2_fence_spawn_off": [(F, 'elif event == "subprocess.Popen":', 'elif False:'),
                            (F, 'elif event in ("os.exec", "os.posix_spawn") and args and forbidden_prog(args[0]):', 'elif False:')],
    "RM3_r14_loop_guard_only": [(D, 'while time.time() < deadline and st["bytes"] < max_bytes and st["events"] < max_events:',
                                 'while time.time() < deadline and st["events"] < max_events:')],
    "RM4_test_redirects_ignored": [(D, '            if test_redirects:\n                rec["live_evidence"] = False', '            if False:\n                rec["live_evidence"] = False')],
    "RM5_hosts_resolver_unwired": [(D, '    if hosts_file_names(u.hostname):', '    if False:')],
    "RM6_python_default_isolated": [(D, 'ignore_env = sys.flags.ignore_environment if ignore_env is None else ignore_env', 'ignore_env = True if ignore_env is None else ignore_env')],
    "RM7_fence_claude_prefix_off": [(F, '    return any(p.startswith(x) for x in _PREFIX_NAMES)', '    return False')],
    "RM8_driver_proxy_honoured": [(D, '_NO_PROXY = urllib.request.build_opener(urllib.request.ProxyHandler({}))', '_NO_PROXY = urllib.request.build_opener()')],
    "RM9_tls_peer_not_recorded": [(D, 'EXTRA["tls_peer_cert_sha256"] = hashlib.sha256(peer).hexdigest() if peer else', 'EXTRA["tls_peer_cert_sha256"] = "unavailable" if peer else')],
    "RM10_refuse_empty_member_dropped": [(D, '"OC_CTL_PATH", "OC_ENDPOINT_SERVER")', '"OC_CTL_PATH")')],
    "RM11_xdg_pin_one_member": [(D, '        for k, d in XDG_DEFAULTS.items():\n            env[k] = str(HOME / d)',
                                 '        for k, d in XDG_DEFAULTS.items():\n            if k != "XDG_STATE_HOME": env[k] = str(HOME / d)')],
    "RM12_fence_needle_branch_only": [(F, 'p = os.path.realpath(os.path.abspath(str(p)))\n    for d in _DIRS + _needles():',
                                       'p = os.path.realpath(os.path.abspath(str(p)))\n    for d in [_DIRS[0]] + _needles():')],
}
# Reviewer-authored mutants of round 3 (§11.4.194(6)(d)) that SURVIVED round 3, adopted VERBATIM (lines copied byte for byte
# from rn_apply.py, sha256 41d9c4f8eb9b7d0d5c130f2e0f50abfd7e968486b320a1f637c3675bcdd446ad); same (target, old, new) format.
REVIEWER_MUTANTS_R3 = {
 "RN3_quoted_value_stops_at_space": [(D, '_VAL = r"(?:(?<=\\")[^\\"\\r\\n]+|', '_VAL = r"(?:(?<=\\")[^\\"\\r\\n ]+|')],
 "RN4_url_userinfo_slash_reverted": [(D, '("url_userinfo", r"(://[^/\\s:@]*:)[^@\\s]+(?=@)")', '("url_userinfo", r"(://[^/\\s:@]*:)[^@\\s/]+(?=@)")')],
 "RN6_hosts_default_path": [(D, 'def hosts_file_names(host, path="/etc/hosts")', 'def hosts_file_names(host, path="/etc/hostsZZ")')],
 "RN9_python_only_pythonpath": [(D, 'out += [k for k in environ if k.startswith("PYTHON")]', 'out += [k for k in environ if k == "PYTHONPATH"]')],
 "RN10_bearer_quote_dropped": [(D, '("bearer_value", r"(bearer\\s+[\\"\']?)" + _VAL)', '("bearer_value", r"(bearer\\s+)" + _VAL)')],
 "RN14_fence_any_v4mapped_loopback": [(F, 'bool(getattr(ip, "ipv4_mapped", None) and ip.ipv4_mapped.is_loopback)', 'bool(getattr(ip, "ipv4_mapped", None))')],
 "RN17_fence_unparseable_cmd_unchecked": [(F, '    except ValueError:\n        return cmd.split()', '    except ValueError:\n        return []')],
 "RN18_fence_wrapper_nohup_dropped": [(F, '"nohup", ', '')],
 "RN19_fence_shell_zsh_dropped": [(F, '"zsh", ', '')],
 "RN27_fence_state_dir_itself_allowed": [(F, '        if p == d or p.startswith(d.rstrip("/") + "/"):', '        if p.startswith(d.rstrip("/") + "/"):')],
 "RN28_fence_sudo_dropped": [(F, '"sudo",', '')],
 "RN31_identified_by_single_space": [(D, '(\\bidentified\\s+by\\s+', '(\\bidentified by\\s+')],
}
# Round 3 (own): one mutant per fence branch the reviewer set does not already remove (G5 positive controls must kill each).
FENCE_MUTANTS = {
    "FN_open_off": [(F, 'if event in ("open", "os.listdir", "os.scandir") and args', 'if event in ("os.listdir", "os.scandir") and args')],
    "FN_listdir_off": [(F, 'if event in ("open", "os.listdir", "os.scandir") and args', 'if event in ("open", "os.scandir") and args')],
    "FN_scandir_off": [(F, 'if event in ("open", "os.listdir", "os.scandir") and args', 'if event in ("open", "os.listdir") and args')],
    "FN_popen_wrapped_off": [(F, 'if forbidden_prog(prog) or wrapped_forbidden(prog, argv):', 'if forbidden_prog(prog):')],
    "FN_exec_wrapped_off": [(F, 'elif event in ("os.exec", "os.posix_spawn") and len(args) >= 2 and wrapped_forbidden(args[0], args[1]):', 'elif False:')],
    "FN_shells_not_wrappers": [(F, 'if base in _WRAPPERS or (base in _SHELLS and _shell_command_mode(rest)):', 'if base in _WRAPPERS:')],
    "FN_shell_script_args_checked": [(F, 'if base in _WRAPPERS or (base in _SHELLS and _shell_command_mode(rest)):',
                                      'if base in _WRAPPERS or base in _SHELLS:')],
    "FN_shell_script_path_unchecked": [(F, 'return forbidden_prog(_shell_script(rest))', 'return False')],
    "FN_shell_opt_value_not_skipped": [(F, 'if a in ("-o", "+o", "-O", "+O"):\n            next(it, None)\n        elif',
                                        'if False:\n            next(it, None)\n        elif')],
    "FN_shell_c_cluster_missed": [(F, 'and "c" in a[1:] for a in', 'and a == "-c" for a in')],
    "FN_wrapper_timeout_dropped": [(F, '"env", "timeout", "nice"', '"env", "nice"')],
    "FN_system_off": [(F, 'elif event == "os.system" and args and _words_forbidden(_words(args[0])):', 'elif False:')],
    "FN_gethostby_off": [(F, 'elif event in ("socket.gethostbyname", "socket.gethostbyaddr") and args and not _loopback(args[0]):', 'elif False:')],
    "FN_getnameinfo_off": [(F, 'elif event == "socket.getnameinfo" and args and not _loopback(_addr_host(args[0])):', 'elif False:')],
    "FN_sendto_off": [(F, 'elif event in ("socket.sendto", "socket.sendmsg") and len(args) >= 2', 'elif False and len(args) >= 2')],
    "FN_name_trusted_by_spelling": [(F, '        return False                                     # a name is never trusted',
                                     '        return h.startswith("127.")                      # a name is never trusted')],
    "FN_guard_global_not_per_thread": [(F, '_state = threading.local()', '_state = type("S", (), {})()')],
    "FN_symlinked_state_dir_unresolved": [(F, '_DIRS += [r for r in map(os.path.realpath, list(_DIRS)) if r not in _DIRS]', '_DIRS += []')],
    "FN_symlinked_home_prefix_unresolved": [(F, '_PREFIX_NAMES += [x for x in [os.path.join(os.path.realpath(_HOME), ".claude")] if x not in _PREFIX_NAMES]',
                                             '_PREFIX_NAMES += []')],
    "FN_progs_pi_dropped": [(F, '_PROGS = ("opencode", "pi")', '_PROGS = ("opencode",)')],
}
# Round 4 (own, structural): one mutant per new table member / mechanism (credential key words, camelCase head, `is`/`was`,
# quoted flag values, scheme-less userinfo, XML element, launchers). Each must be killed by the table-generated controls.
R4_MUTANTS = {
    'R4_key_word_passphrase_dropped': [(D, '"passphrase", "pass"', '"pass"')],
    'R4_space_word_token_excluded': [(D, 'SPACE_KEY_WORDS = tuple(w for w in KEY_WORDS if w not in SPACE_KEY_EXCLUDED)', 'SPACE_KEY_WORDS = tuple(w for w in KEY_WORDS if w not in SPACE_KEY_EXCLUDED and w != "token")')],
    'R4_space_exclusion_ignored': [(D, 'SPACE_KEY_WORDS = tuple(w for w in KEY_WORDS if w not in SPACE_KEY_EXCLUDED)', 'SPACE_KEY_WORDS = KEY_WORDS')],
    'R4_camel_head_off': [(D, '|(?-i:[a-z0-9]+(?=[A-Z]))', '')],
    'R4_camel_case_insensitive': [(D, '(?-i:[a-z0-9]+(?=[A-Z]))', '(?:[a-z0-9]+(?=[A-Z]))')],
    'R4_is_was_off': [(D, '(?:\\s+(?:is|was))?', '')],
    'R4_flag_quoted_value_off': [(D, '\\s+[\\"\']?)(?:(?<=[\\"\'])[^\\"\'\\r\\n]+|(?!-)[^\\s\\"\',}]+)")', '\\s+)(?!-)[^\\s\\"\',}]+")')],
    'R4_userinfo_bare_slash_admitted': [(D, '[A-Za-z0-9._%+-]+:)[^@\\s/]+(?=@)', '[A-Za-z0-9._%+-]+:)[^@\\s]+(?=@)')],
    'R4_xml_suffix_admitted': [(D, '_KEYS + r">)[^<\\r\\n]+")', '_KEYS + r"[A-Za-z]*>)[^<\\r\\n]+")')],
    'R4_boundaryless_scope_widened': [(D, 'BOUNDARYLESS_KEY_WORDS = ("password", "passwd")', 'BOUNDARYLESS_KEY_WORDS = ("password", "passwd", "secret")')],
    'R4_launcher_not_wired': [(F, '    return _launcher_forbidden(prog, rest)', '    return False')],
    'R4_words_launchers_off': [(F, ' or any(_launcher_forbidden(w, words[i + 1:]) for i, w in enumerate(words))', '')],
    'R4_code_opt_e_dropped': [(F, '"-c", "-e", ', '"-c", ')],
    'R4_pkg_opencode_ai_dropped': [(F, '"opencode-ai", "pi"', '"pi"')],
    'R4_pkg_claude_prefix_off': [(F, ' or n.startswith("claude")', '')],
    'R4_pkg_module_spelling_off': [(F, '.lower().replace("_", "-")', '.lower()')],
    'R4_pkg_opt_off': [(F, 'if pkg and (a in _PKG_OPTS or a.startswith("--package=")):', 'if False:')],
    'R4_pkg_opt_eq_form_off': [(F, ' or a.startswith("--package=")):', '):')],
    'R4_pkg_scope_not_stripped': [(F, '    if n.startswith("@") and "/" in n:\n        n = n.split("/", 1)[1]\n', '')],
    'R4_python_versioned_off': [(F, 'bool(re.fullmatch(r"python[0-9]+(?:\\.[0-9]+)*", base))', 'False')],
    'R4_module_opt_off': [(F, '        elif a == "-m" and script:', '        elif False:')],
    'R4_subcmd_off': [(F, '        elif first and a in subs:', '        elif False:')],
    'R4_script_path_unchecked': [(F, '            return forbidden_prog(a)                      # the script', '            return False                      # the script')],
    'R4_pkg_only_first_positional': [(F, '        elif pkg:\n            if _pkg_forbidden(a):\n                return True\n', '        elif pkg:\n            return _pkg_forbidden(a)\n')],
    'R4_code_tokens_not_pkg': [(F, 'forbidden_prog(t) or _pkg_forbidden(t) for t in', 'forbidden_prog(t) for t in')],
}
SHAPES = ("pem_private_key", "url_userinfo", "auth_scheme", "cookie_header", "scheme_value", "bearer_value", "key_space_value",
          "identified_by", "xml_key_element", "key_assign", "key_flag_value", "userinfo_bare", "short_p_attached", "known_token",
          "aws_key_id", "jwt", "long_token")


def shape_mutants(src: str) -> list:
    """F4: one mutant per row of CRED_SHAPES: the whole row line is removed (anchor = the row's own line)."""
    out = []
    for n in SHAPES:
        rows = [ln for ln in src.splitlines(keepends=True) if ln.startswith(f'    ("{n}", ')]
        out.append((f"F4_drop_row_{n}", rows[0] if len(rows) == 1 else f"<missing row {n}>", ""))
    return out


def run_units(drv: pathlib.Path, fence: pathlib.Path, work: pathlib.Path) -> int:
    env = {k: v for k, v in os.environ.items() if not k.startswith("OC_")}
    env.update(OCM_DRV=str(drv), OCM_FENCE=str(fence), TMPDIR=str(work))
    try:
        return subprocess.run([sys.executable, "-I", str(UNITS)], env=env, stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL, timeout=900).returncode
    except subprocess.TimeoutExpired:
        return -9  # a unit run that never ends is a failed run (the mutant is reported KILLED, timeout noted below)


def all_mutants(src: str) -> list:
    """Every mutant as (name, [(target, old, new), ...])."""
    out = [(n, [(D, o, w)]) for n, o, w in MUTANTS + shape_mutants(src)]
    return out + list(REVIEWER_MUTANTS.items()) + list(REVIEWER_MUTANTS_R3.items()) + list(FENCE_MUTANTS.items()) + list(R4_MUTANTS.items())


def main() -> int:
    src = {D: DRV.read_text(), F: FENCE.read_text()}
    work = pathlib.Path(tempfile.mkdtemp(prefix="ocm-umut."))
    try:
        if run_units(DRV, FENCE, work) != 0:
            print("CONTROL_FAIL pristine units did not pass; no mutant result is meaningful"); return 2
        killed = survived = errors = 0
        only = set(filter(None, os.environ.get("OCM_ONLY_MUTANTS", "").split(",")))
        for name, edits in all_mutants(src[D]):
            if only and name not in only:
                continue
            cur, bad = dict(src), None
            for tgt, old, new in edits:
                if cur[tgt].count(old) != 1:
                    bad = f"{tgt} count={cur[tgt].count(old)}"; break
                cur[tgt] = cur[tgt].replace(old, new)
            if bad:
                errors += 1; print(f"ANCHOR_ERROR {name} ({bad})"); continue
            m, mf = work / f"{name}.py", work / f"{name}.fence.py"
            m.write_text(cur[D]); mf.write_text(cur[F])
            rc = run_units(m, mf, work)
            if rc != 0:
                killed += 1; print(f"KILLED {name}" + (" (unit run timed out)" if rc == -9 else ""))
            else:
                survived += 1; print(f"SURVIVED {name}")
        print(f"killed={killed} survived={survived} anchor_errors={errors}")
        return 0 if survived == 0 and errors == 0 else 1
    finally:
        if str(work).startswith(tempfile.gettempdir().rstrip("/") + "/ocm-umut."):
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
