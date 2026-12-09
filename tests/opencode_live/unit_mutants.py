#!/usr/bin/env python3
"""Paired §1.1 mutation runner for the OpenCode matrix driver UNIT checks (classes A/B/C + the owed credential item).

Each mutant rewrites anchored spans of COPIES of the driver and/or the fence (every anchor must occur exactly once), runs the unit
suite against the copies through OCM_DRV / OCM_FENCE, and counts the mutant KILLED when the suite exits non-zero. A pristine run
first must exit 0 (control). Hermetic: no network, no model call, the real opencode binary is never executed. Writes only under
a private mkdtemp dir. OCM_ONLY_MUTANTS=a,b runs only the named mutants (diagnosis; a full run sets nothing).
Run: python3 -I tests/opencode_live/unit_mutants.py     -> one line per mutant, then `killed=K survived=S anchor_errors=E`.
"""
import ast, os, pathlib, shutil, subprocess, sys, tempfile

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
# Round 5 (structural): the regex tower and the wrapper/launcher tables are GONE, so every mutant anchored on them is retired
# (name -> the round-5 mutant(s) that now carry its fault class). A retired name is never run and never counted.
RETIRED = {
    "F4z_clean_skips_table": "R5_clean_one_pass_only + R5_shape_drop_*", "F4y_detector_own_rule": "R5_detector_skips_normalize",
    "RM2_fence_spawn_off": "R5F_popen_off + R5F_exec_off", "RM12_fence_needle_branch_only": "R5F_dirs_first_only",
    "RN3_quoted_value_stops_at_space": "R5_value_quote_stops_at_space", "RN4_url_userinfo_slash_reverted": "R5_url_first_at",
    "RN10_bearer_quote_dropped": "R5_quoted_key_off", "RN18_fence_wrapper_nohup_dropped": "R5F_default_deny_off",
    "RN28_fence_sudo_dropped": "R5F_default_deny_off", "RN31_identified_by_single_space": "R5_identified_by_off",
    "FN_open_off": "R5F_event_open_dropped", "FN_listdir_off": "R5F_event_os.listdir_dropped", "FN_scandir_off": "R5F_event_os.scandir_dropped",
    "FN_popen_wrapped_off": "R5F_popen_wrapped_off", "FN_exec_wrapped_off": "R5F_exec_off", "FN_shells_not_wrappers": "R5F_shell_family_off",
    "FN_shell_script_args_checked": "R5F_shell_script_args_checked", "FN_shell_script_path_unchecked": "R5F_shell_script_unchecked",
    "FN_shell_opt_value_not_skipped": "R5F_shell_valueopt_* (table members)", "FN_wrapper_timeout_dropped": "R5F_default_deny_off",
    "R4_camel_head_off": "R5_segments_no_camel", "R4_camel_case_insensitive": "R5_segments_no_acronym",
    "R4_is_was_off": "R5_is_off + R5_was_off", "R4_flag_quoted_value_off": "R5_value_quote_off",
    "R4_userinfo_bare_slash_admitted": "R5_userinfo_off", "R4_xml_suffix_admitted": "R5_xml_off + R5_closing_tag_skip_off",
    "R4_boundaryless_scope_widened": "R5_table_BOUNDARYLESS_KEY_WORDS_*", "R4_launcher_not_wired": "R5F_python_family_off",
    "R4_words_launchers_off": "R5F_word_shell_words_off", "R4_code_opt_e_dropped": "R5F_table__NODE_CODE_OPTS_*",
    "R4_pkg_opt_off": "R5F_pkg_full_check_off", "R4_pkg_opt_eq_form_off": "R5F_word_eq_split_off",
    "R4_python_versioned_off": "R5F_python_versioned_off", "R4_module_opt_off": "R5F_python_m_off", "R4_subcmd_off": "R5F_pkg_inert_all",
    "R4_script_path_unchecked": "R5F_python_script_unchecked", "R4_pkg_only_first_positional": "R5F_pkg_only_first",
    "R4_code_tokens_not_pkg": "R5F_word_tokens_not_pkg",
}
R5_MUTANTS = {
    # ---- driver: normalisation
    "R5_normalize_no_nfkc": [(D, 'unicodedata.normalize("NFKC", ', '(lambda f, x: x)("NFKC", ')],
    "R5_normalize_cf_kept": [(D, 'if unicodedata.category(c) != "Cf"', 'if True')],
    "R5_ansi_csi_only": [(D, 'ANSI = re.compile(r"\\x1b(?:\\[', 'ANSI = re.compile(r"\\x1b\\[[0-9;]*[A-Za-z]|\\x1bZZ(?:\\[')],
    "R5_ctrl_kept": [(D, 's = _CTRL.sub("", ANSI.sub(_esc_sub, str(s).replace(_MARK, "")))', 's = ANSI.sub(_esc_sub, str(s).replace(_MARK, ""))')],
    "R5_eat_view_off": [(D, '    if idx is not None:\n        sp = sorted(', '    if False:\n        sp = sorted(')],
    "R5_keep_view_drops_final": [(D, 'keep.append(m[i + 1]); i += 2', 'i += 2')],
    "R5_clean_skips_dual_view": [(D, '    t, sp = _dual_spans(s)\n    if sp:', '    t, sp = normalize(s), []\n    if sp:')],
    "R5_esc_two_byte_removed_whole": [(D, 'return _MARK + g[-1] if', 'return "" if')],
    "R5_detector_skips_normalize": [(D, 'return bool(_dual_spans(s)[1])', 'return bool(redaction_spans(str(s)))')],
    "R5_clean_one_pass_only": [(D, '    for _ in range(8):\n        sp = redaction_spans(t)', '    for _ in range(1):\n        sp = redaction_spans(t)')],
    "R5_already_redacted_filter_off": [(D, ' and t[x[0]:x[1]] != REDACTED)', ')')],
    # ---- driver: key classification
    "R5_segments_no_camel": [(D, 'if cur and c.isupper() and (not cur[-1].isupper() or', 'if cur and c.isupper() and (False or')],
    "R5_segments_no_acronym": [(D, 'or (i + 1 < n and ident[i + 1].islower())):', 'or False):')],
    "R5_seg_key_single_segment": [(D, 'min(len(segs), i + 3)', 'min(len(segs), i + 1)')],
    "R5_boundaryless_tail_off": [(D, 'tail = low.endswith(BOUNDARYLESS_KEY_WORDS)', 'tail = False')],
    "R5_end_words_off": [(D, 'assign = tail or low.endswith(_END_W) or', 'assign = tail or')],
    "R5_flag_space_off": [(D, 'space = tail or (ident.startswith("-") and assign) or', 'space = tail or')],
    # ---- driver: value grammar
    "R5_value_escape_off": [(D, 'k += 2 if t[k] == "\\\\" and', 'k += 1 if t[k] == "\\\\" and')],
    "R5_value_quote_stops_at_space": [(D, 'while k < n and t[k] != q and t[k] not in "\\r\\n":', 'while k < n and t[k] != q and t[k] not in "\\r\\n ":')],
    "R5_value_quote_off": [(D, '    if t[j] in _QUOTES:\n        q, k = t[j], j + 1', '    if False:\n        q, k = t[j], j + 1')],
    "R5_op_single_char": [(D, 'while k < n and (t[k] in _OPS or (t[k] == "-" and', 'if k < n and (t[k] in _OPS or (t[k] == "-" and')],
    "R5_arrow_off": [(D, ' or (t[k] == "-" and k + 1 < n and t[k + 1] == ">")', '')],
    "R5_ops_eq_colon_only": [(D, '_OPS = frozenset("=:!<>~")', '_OPS = frozenset("=:")')],
    "R5_is_off": [(D, 'if (w[:2] == "is" and', 'if False and (w[:2] == "is" and')],
    "R5_was_off": [(D, '(w == "was" and', '(False and w == "was" and')],
    "R5_quoted_key_off": [(D, 'i = e + 1 if e < n and t[e] in _QUOTES else e', 'i = e')],
    "R5_closing_tag_skip_off": [(D, 'if t[max(0, ks - 2):ks] == "</":', 'if False:')],
    "R5_xml_off": [(D, 'if ks > 0 and t[ks - 1] == "<" and e < n and t[e] == ">":', 'if False:')],
    "R5_auth_scheme_off": [(D, '            if nx:\n                v, form = nx, "auth_scheme"', '            if False:\n                v, form = nx, "auth_scheme"')],
    "R5_identified_by_off": [(D, 'if low == "identified":', 'if low == "zz-identified":')],
    "R5_sshpass_off": [(D, 'if low == "sshpass" and ks > ssh_done:', 'if False:')],
    "R5_cookie_off": [(D, 'if segs and segs[-1] == "cookie":', 'if False:')],
    "R5_short_p_not_at_start": [(D, '_SHORT_P = re.compile(r"(?<!\\S)-p', '_SHORT_P = re.compile(r"(?<=\\s)-p')],
    # ---- driver: URL / userinfo / tokens
    "R5_url_first_at": [(D, 'at = seg.rfind("@")', 'at = seg.find("@")')],
    "R5_url_slash_before_colon_admitted": [(D, '0 <= slash < colon or ', '')],
    "R5_url_port_rule_off": [(D, 'if 0 <= slash and seg[colon + 1:slash].isdigit():', 'if False:')],
    "R5_userinfo_off": [(D, '    _userinfo_spans(t, out)\n    _key_spans', '    _key_spans')],
    "R5_aws_whole_word_off": [(D, ' and (end == len(p) or p[end] == "-")', '')],
    "R5_long_token_before_known": [(D, 'out.append((b, b + len(p), "long_token")); continue', 'out.append((b, b + len(p), "long_token"))')],
    # ---- control needle of the LINEAR-time test: an O(n) copy per identifier makes the scanner quadratic
    # every result unchanged; the identifier scan re-reads the whole text each time (quadratic), so only load-independent
    # checks cannot see it. The resume run showed the earlier copy-only form SURVIVING; the probe itself now carries its own
    # control needle (R5_linear_probe_control_needle_flags_quadratic_copy), which also fails here (its anchor is gone).
    "R5_quadratic_scanner": [(D, 'm = _IDENT.search(t, pos)', 'm = _IDENT.search(t, pos) if all(True for _ in _IDENT.finditer(t)) else None')],
    # ---- fence: hook wiring
    "R5F_popen_off": [(F, 'if forbidden_prog(prog, pe) or wrapped_forbidden(prog, argv, pe):', 'if False:')],
    "R5F_popen_wrapped_off": [(F, 'if forbidden_prog(prog, pe) or wrapped_forbidden(prog, argv, pe):', 'if forbidden_prog(prog, pe):')],
    "R5F_popen_path_env_ignored": [(F, '            pe = _env_path(args[3]) if len(args) > 3 else None', '            pe = None')],
    "R5F_exec_off": [(F, 'elif len(args) >= 2 and wrapped_forbidden(args[0], args[1], pe):', 'elif False:')],
    "R5F_path_events_second_arg_off": [(F, '            for i in _PATH_EVENTS[event]:', '            for i in _PATH_EVENTS[event][:1]:')],
    "R5F_dirs_first_only": [(F, '    for d in _DIRS + _needles():', '    for d in [_DIRS[0]] + _needles():')],
    "R5F_expand_off": [(F, '    p = os.path.realpath(os.path.abspath(_expand(str(p))))', '    p = os.path.realpath(os.path.abspath(str(p)))')],
    "R5F_which_off": [(F, '    w = _which(prog, path_env)\n', '    w = None\n')],
    # ---- fence: default deny and the per-kind parsers
    "R5F_default_deny_off": [(F, '        return _pkgmgr_forbidden(base, rest, path_env)\n    return _words_forbidden(rest, path_env)',
                              '        return _pkgmgr_forbidden(base, rest, path_env)\n    return False')],
    "R5F_word_eq_split_off": [(F, 'parts = {w, *w.split("="), *w.split(":")}', 'parts = {w, *w.split(":")}')],
    "R5F_word_shell_words_off": [(F, '    for x in list(parts):\n        parts.update(_words(x))\n', '')],
    "R5F_word_tokens_off": [(F, '    for x in list(parts):\n        parts.update(_TOKEN.findall(x))\n', '')],
    "R5F_word_tokens_not_pkg": [(F, 'any(p and (forbidden_prog(p, path_env) or _pkg_forbidden(p, path_env)) for p in parts)',
                                 'any(p and forbidden_prog(p, path_env) for p in parts)')],
    "R5F_token_no_slash": [(F, '_TOKEN = re.compile(r"[A-Za-z0-9_.@/~+$:{}-]+")', '_TOKEN = re.compile(r"[A-Za-z0-9_.@~+$:{}-]+")')],
    "R5F_pkg_version_last_at": [(F, 'n = n.split("@", 1)[0].lower()', 'n = n.rsplit("@", 1)[0].lower()')],
    "R5F_pkg_scheme_kept": [(F, '    if re.match(r"[a-z]+:(?!/)", n):\n        n = n.split(":", 1)[1]\n', '')],
    "R5F_shell_family_off": [(F, '    if base in _SHELLS:\n        return "shell"\n', '')],
    "R5F_shell_script_args_checked": [(F, '        else:\n            return _word_forbidden(a, path_env)\n    return False',
                                       '        elif _word_forbidden(a, path_env):\n            return True\n    return False')],
    "R5F_shell_script_unchecked": [(F, '        else:\n            return _word_forbidden(a, path_env)\n    return False', '        else:\n            return False\n    return False')],
    "R5F_shell_cluster_o_off": [(F, ' or (a[:1] in ("-", "+") and not a.startswith("--") and ("o" in a[1:] or "O" in a[1:]))', '')],
    "R5F_shell_command_cluster_off": [(F, 'and "c" in a[1:] for a in map(_s, rest))', 'and a == "-c" for a in map(_s, rest))')],
    "R5F_python_family_off": [(F, '    if re.fullmatch(r"python[0-9]*(?:\\.[0-9]+)*", base):\n        return "python"\n', '')],
    "R5F_python_versioned_off": [(F, 'r"python[0-9]*(?:\\.[0-9]+)*"', 'r"python3?"')],
    "R5F_python_cluster_first_only": [(F, '            for i, ch in enumerate(a[1:], 1):', '            for i, ch in enumerate(a[1:2], 1):')],
    "R5F_python_attached_value_off": [(F, '                    v = a[i + 1:] or next(it, "")', '                    v = next(it, "")')],
    "R5F_python_m_off": [(F, '                if ch in "cm" or ch in _PY_VALUE_CHARS:', '                if ch in "c" or ch in _PY_VALUE_CHARS:')],
    "R5F_python_script_unchecked": [(F, '        return _word_forbidden(a, path_env)                # the script', '        return False                # the script')],
    "R5F_node_family_off": [(F, '    if base in ("node", "nodejs"):\n        return "node"\n', '')],
    "R5F_node_eq_code_skipped": [(F, '            if _word_forbidden(a, path_env):\n                return True\n            if eq:',
                                  '            if not eq and _word_forbidden(a, path_env):\n                return True\n            if eq:')],
    "R5F_node_cluster_off": [(F, ' or (not k.startswith("--") and len(k) > 2 and ("e" in k[1:] or "p" in k[1:]))', '')],
    "R5F_node_value_unchecked": [(F, '            if code or k in _NODE_VALUE_OPTS:\n                if _word_forbidden(next(it, ""), path_env):',
                                  '            if code or k in _NODE_VALUE_OPTS:\n                if next(it, "") and False:')],
    "R5F_deno_family_off": [(F, '    if base == "deno":\n        return "deno"\n', '')],
    "R5F_deno_subcommand_args_unchecked": [(F, '        return _node_forbidden(rest[i + 1:], path_env, deno=True) or (', '        return False or (')],
    "R5F_pkg_full_check_off": [(F, '    if base in ("npx", "bunx", "pnpx"):\n        return _words_forbidden(rest, path_env)',
                                '    if base in ("npx", "bunx", "pnpx"):\n        return _word_forbidden(rest[0], path_env) if rest else False')],
    "R5F_pkg_only_first": [(F, '    if rest[i] in _PKG_INERT:\n        return _words_forbidden(rest[:i], path_env)',
                            '    if True:\n        return _words_forbidden(rest[:i + 1], path_env)')],
    "R5F_pkg_inert_all": [(F, '    if rest[i] in _PKG_INERT:', '    if True:')],
    "R5F_bun_script_args_checked_off": [(F, '        return _word_forbidden(rest[i], path_env) or _words_forbidden(rest[:i], path_env)   # `bun SCRIPT args`',
                                         '        return False or _words_forbidden(rest[:i], path_env)   # `bun SCRIPT args`')],
    "R5F_guard_global": [(F, '_state = threading.local()', '_state = type("S", (), {})()')],
}


def _literal_stmt(src: str, name: str):
    """(statement text, literal value, ast node) of a module-level `NAME = (...)` / frozenset({...}) / "..." / {...}."""
    tree = ast.parse(src)
    lines = src.splitlines(keepends=True)
    for node in tree.body:
        if isinstance(node, ast.Assign) and len(node.targets) == 1 and getattr(node.targets[0], "id", None) == name:
            v = node.value.args[0] if isinstance(node.value, ast.Call) else node.value
            return "".join(lines[node.lineno - 1:node.end_lineno]), ast.literal_eval(v), node
    return None, None, None


def table_member_mutants(src: str, target: str, names) -> list:
    """One mutant per MEMBER of each pinned table: the member is removed (anchor = the whole assignment statement)."""
    out = []
    for nm in names:
        text, val, node = _literal_stmt(src, nm)
        if text is None:
            out.append((f"R5{'F' if target == F else ''}_table_{nm}_missing", [(target, f"<missing table {nm}>", "")])); continue
        head = text.split("=", 1)[0] + "= "
        members = sorted(val) if isinstance(val, (set, frozenset)) else list(val.items()) if isinstance(val, dict) else list(val)
        for m in members:
            if isinstance(val, dict):
                new = dict(val); new[m[0]] = m[1] + 1; lit = repr(new); tag = f"{m[0]}_plus1"
            elif isinstance(val, str):
                lit = repr(val.replace(m, "", 1)); tag = m
            else:
                rest = [x for x in members if x != m]
                lit = (f"frozenset({set(rest)!r})" if rest else "frozenset()") if isinstance(node.value, ast.Call) else repr(tuple(rest))
                tag = m
            out.append((f"R5{'F' if target == F else ''}_table_{nm}_{tag}", [(target, text, head + lit + "\n")]))
        if isinstance(val, dict):
            for k, v in val.items():
                new = dict(val); new[k] = v - 1
                out.append((f"R5_table_{nm}_{k}_minus1", [(target, text, head + repr(new) + "\n")]))
    return out


def shape_mutants(src: str) -> list:
    """One mutant per shape label: every span of THAT shape is dropped at the single filter in redaction_spans()."""
    anchor = ' and t[x[0]:x[1]] != REDACTED)'
    return [(f"R5_shape_drop_{s}", [(D, anchor, f' and t[x[0]:x[1]] != REDACTED and x[2] != "{s}")')]) for s in _literal_stmt(src, "SHAPES")[1]]


D_TABLES = ("KEY_WORDS", "BOUNDARYLESS_KEY_WORDS", "SCHEME_WORDS", "SCHEME_VALUE_WORDS", "TOKEN_PREFIXES", "AWS_PREFIXES", "REDACT_BOUNDS")
F_TABLES = ("_PROGS", "_PKG_NAMES", "_SHELLS", "_SHELL_VALUE_OPTS", "_PY_VALUE_CHARS", "_NODE_CODE_OPTS", "_DENO_RUNNING", "_PKGMGRS")
# _NODE_VALUE_OPTS and _PKG_INERT members are NOT mutated one by one: removing a value option or an inert subcommand makes the
# fence check MORE arguments (a stricter fence), which no test can or should catch; recorded as equivalent-by-design.


TIMING_SENSITIVE = ("linear_time", "linear_probe", "TimeoutExpired")   # marks of a load-dependent FAIL line (a timing bound, a helper timeout)


def run_units(drv: pathlib.Path, fence: pathlib.Path, work: pathlib.Path) -> tuple:
    """(returncode, FAIL lines). The FAIL lines are kept so that a kill made ONLY by load-dependent checks is reported as
    KILLED_TIMING_ONLY (to be re-run on a quiet host), never silently counted as proof that the guard is tested."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("OC_")}
    env.update(OCM_DRV=str(drv), OCM_FENCE=str(fence), TMPDIR=str(work))
    try:
        p = subprocess.run([sys.executable, "-I", str(UNITS)], env=env, stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, timeout=900, text=True, errors="replace")
    except subprocess.TimeoutExpired:
        return -9, []  # a unit run that never ends is a failed run (the mutant is reported KILLED, timeout noted below)
    return p.returncode, [ln for ln in p.stdout.splitlines() if ln.startswith("FAIL ")]


def timing_only(fails: list) -> bool:
    return bool(fails) and all(any(m in ln for m in TIMING_SENSITIVE) for ln in fails)


def all_mutants(src: str, fsrc: str = None) -> list:
    """Every mutant as (name, [(target, old, new), ...]); RETIRED names are dropped (their class moved to a round-5 mutant)."""
    fsrc = FENCE.read_text() if fsrc is None else fsrc
    out = [(n, [(D, o, w)]) for n, o, w in MUTANTS]
    out += list(REVIEWER_MUTANTS.items()) + list(REVIEWER_MUTANTS_R3.items()) + list(FENCE_MUTANTS.items()) + list(R4_MUTANTS.items())
    out = [(n, e) for n, e in out if n not in RETIRED]
    return out + list(R5_MUTANTS.items()) + shape_mutants(src) + table_member_mutants(src, D, D_TABLES) + table_member_mutants(fsrc, F, F_TABLES)


def main() -> int:
    src = {D: DRV.read_text(), F: FENCE.read_text()}
    work = pathlib.Path(tempfile.mkdtemp(prefix="ocm-umut."))
    try:
        rc0, fails0 = run_units(DRV, FENCE, work)
        if rc0 != 0:
            print("CONTROL_FAIL pristine units did not pass; no mutant result is meaningful")
            print("\n".join(fails0[:20])); return 2
        killed = survived = errors = timing = 0
        only = set(filter(None, os.environ.get("OCM_ONLY_MUTANTS", "").split(",")))
        jobs, todo = [], []
        for name, edits in all_mutants(src[D], src[F]):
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
            todo.append((name, m, mf))
        # OCM_MUTANT_JOBS: mutants run in parallel (each unit run is its own process with its own scratch dir); default 1
        from concurrent.futures import ThreadPoolExecutor
        with ThreadPoolExecutor(max_workers=max(1, int(os.environ.get("OCM_MUTANT_JOBS", "1")))) as ex:
            for name, (rc, fails) in zip([t[0] for t in todo], ex.map(lambda t: run_units(t[1], t[2], work), todo)):
                if rc != 0:
                    killed += 1
                    tag = "KILLED_TIMING_ONLY" if timing_only(fails) else "KILLED"
                    timing += tag == "KILLED_TIMING_ONLY"
                    why = " (unit run timed out)" if rc == -9 else f" [{len(fails)} FAIL; first: {fails[0][5:90] if fails else '-'}]"
                    print(f"{tag} {name}{why}", flush=True)
                else:
                    survived += 1; print(f"SURVIVED {name}", flush=True)
        # timing_only counts kills whose every FAIL line is load-dependent; each must be confirmed by a quiet re-run
        print(f"killed={killed} survived={survived} anchor_errors={errors} timing_only={timing}")
        return 0 if survived == 0 and errors == 0 else 1
    finally:
        if str(work).startswith(tempfile.gettempdir().rstrip("/") + "/ocm-umut."):
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
