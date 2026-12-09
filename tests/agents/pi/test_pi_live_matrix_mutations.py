#!/usr/bin/env python3
"""Paired §1.1 mutations of tests/agents/pi/pi_live_matrix.py, each run through the WHOLE hermetic logic suite.

Each mutation is applied to a COPY written next to the harness (same directory depth, so the copy resolves the same repo,
helpers and evidence), the full logic suite (minus the git-history case H, which does not read the harness) runs against the
copy with --failfast, and the copy is removed. The tracked harness is never edited. A mutation is KILLED when a suite case
fails, SURVIVED otherwise. Mutations run in a small parallel pool (default 4 workers). UNIT-CLASS: no real pi, no model call.
Each run gets its own private temp root (TMPDIR, prefix pi_mutrun_); anything left in it is reported as leaked by that run,
then the root is removed. A CONTROL run of the unmutated copy goes first: it must pass every case and leak nothing.

Groups: R* = the mutants of the first independent review of this matrix (adopted in intent, anchors ported to the rebuilt
harness); RV* = the mutants of the first independent review of the rebuilt harness (adopted verbatim: same anchor, same
replacement); A*..G* = the author's earlier mutants (ported); O* = author mutants of the rebuilt sandbox mechanisms; O2* = author
mutants of the process lifecycle (bwrap's child pid, pidfd kill, proof of death, signals), the namespace proof, the PI_* value
allowlist, the tagged helper result and the iteration rules (one per new mechanism); RW* = the mutants of the second independent
review of the rebuilt harness (adopted verbatim: same anchor, same replacement); O3* = author mutants of the round-3 fixes (tmpfs
temp root, adaptive bounds, pidfd_open failure, disarm after stop); K* = DERIVED, one per branch atom of the lifecycle class as
enumerated by tests/agents/pi/pi_lifecycle_census.py (a census that is not clean makes this run BLIND).
Each run also gets its own private tmpfs root for the suite's per-case harness temp roots (PI_LOGIC_TMPFS, prefix pi_mutrun_,
under PI_MUT_TMPFS, default /dev/shm), leak-checked and removed the same way.
Environment-proof (round 4, review F5): the run is cut into batches and the unmutated CONTROL is run BEFORE and AFTER every batch,
alone (no mutant running). A batch's results count only when BOTH bracketing controls pass the whole suite and leak nothing, i.e.
every case passes unmutated in that same window; a batch whose bracket fails is run once more (after a fresh control), and a second
failure makes the run BLIND (exit 2). A kill is recorded with the killing case AND its failure message. The suite needs a working
sandbox environment (README, "Preconditions"): a foreign session whose read-write mount cannot be resolved makes inner-proof cases
fail without any mutation, which the controls then report as BLIND instead of as 'killed'.
usage: test_pi_live_matrix_mutations.py [--only NAME ...] [--group PREFIX ...] [--workers N] [--batch N] [--evidence PATH] [--list]
Exit: 0 every mutation killed | 1 a mutation survived | 2 a CONTROL run failed or leaked (BLIND), a mutation did not apply
(its anchor text is missing or ambiguous: the list is stale), or the tracked harness changed during the run.
"""
import argparse, concurrent.futures, json, os, pathlib, secrets, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import pi_lifecycle_census  # noqa: E402  (the census lives next to this driver)
H = HERE / "pi_live_matrix.py"
SUITE = HERE / "test_pi_live_matrix_logic.py"
# U_lifecycle_census_clean checks the census INSTRUMENT against the tracked harness: it fails on ANY change to a census atom, so
# in a mutant run it would "kill" every lifecycle mutant by text, not by behaviour. It is skipped here (and in the control run);
# the plain suite runs it. A mutant must be killed by a case that exercises the code path.
SKIP_CASES = ["H_no_auth_hash_evidence_in_branch", "U_lifecycle_census_clean"]
# --skip-env-cases: cases that need a real bwrap sandbox whose inner proof passes. On a host with an unresolvable read-write
# mount they fail WITHOUT any mutation. Skipping them gives a PARTIAL run: mutants only those cases could kill stay unproven.
ENV_CASES = ["SX_ok_real_bwrap_proof", "PR_exit_status_bound_to_bundle", "OS_real_config_changed", "OS_failover_log_shrunk",
             "OS_pi_wrote_config_own_overlay", "OS_pi_wrote_config_home_layout", "OS_post_write_change_refused",
             "OS_published_booleans_only", "CH_stdout_injection_blocked", "CH_out_not_writable_in_namespace",
             "CH_symlink_in_upper_not_followed", "LC_timeout_kills_the_sandbox_then_cleans",
             "LC_sigterm_kills_the_sandbox_then_cleans", "LC_sighup_kills_the_sandbox_then_cleans",
             "LC_sigkill_outer_leaves_no_process", "LC_symlinked_tmpdir_base_under_real_root",
             "LC_unverified_child_never_signalled_base_kept"]
F = "    if False:\n"
# RETIRED (not run, reported), each with the reason its anchor is gone and, where the property remains, its successor:
# R13 mutated the ':free'/nemotron startup-model rule; that rule cited an untracked plan file and was removed (§11.4.215), so there
# is no code left to mutate. Re-adding it needs a tracked policy.
# RV11 turned off the redaction of PI_* values whose NAME looks like a credential; redaction by name is gone because PI_* values
# are now recorded only for the allowlisted path and mode variables (every other PI_* variable: name only). Successor:
# O2_pi_env_allowlist_ignored (records every PI_* value), killed by G_identity_on_every_record (a canary value must not appear).
RETIRED = [("R13_free_model_allowed", "rule removed: it cited an untracked plan (§11.4.215)"),
           ("RV11_pi_env_values_unredacted", "anchor removed: PI_* values are allowlist-only now; successor O2_pi_env_allowlist_ignored")]
MUTATIONS = [
    # ---- reviewer, first independent review of this matrix, anchors ported
    ("R1_net_check_dropped", '        if ifs != ["lo"]:\n', '        if False:\n'),
    ("R2_root_ro_check_dropped", '    if not root_row or "ro" not in root_row["mopts"]:\n', F),
    ("R3_nonce_check_dropped", '            if pathlib.Path(where, nname).read_text() != nonce:\n', '            if False:\n'),
    ("R4_real_unchanged_ignored", '    if before["config"] != after["config"]:\n', F),
    ("R5_pi_wrote_config_ignored", '    if wrote:\n', F),
    ("R6_log_ok_ignored", '    if not log_not_shrunk(before, after):\n', F),
    ("R7_in_repo_not_ev_allowed", '    if repo in out.parents and not ev in out.parents:\n', F),
    ("R8_allowed_roots_dropped", '    if not any(r in out.parents for r in roots):\n', F),
    ("R9_inner_rc_unchecked", '    if inner_rc != rc:\n', F),
    ("R10_outer_depth_dropped", '    if os.environ.get(OUTER_DEPTH_ENV):\n', F),
    ("R11_tmp_in_home_allowed", '    if _anc_or_eq(pathlib.Path(os.path.realpath(REAL_HOME)), tmp):\n', F),
    ("R12_upperdir_not_bound", ' and up and any(u in (up, "/oldroot" + up) for u in ups)', ' and up'),
    ("R14_fable_allowed", '    if "fable" in ident:\n', F),
    ("R15_p12_multi_root_blind_dropped", '    if len(roots) > 1:\n', F),
    ("R16_no_model_pass", '    if not model:\n', F),
    # ---- reviewer, first independent review of the rebuilt harness (verbatim; RV11 retired above)
    ("RV1_channel_takes_last_bundle_line",
     '    lines = (stdout or b"").decode("utf-8", "replace").splitlines()\n',
     '    lines = [l for l in (stdout or b"").decode("utf-8", "replace").splitlines() if l.startswith(BUNDLE_TAG + " ")][-1:]\n'),
    ("RV2_unshare_ipc_dropped", '"--as-pid-1", "--unshare-ipc", "--unshare-uts",', '"--as-pid-1", "--unshare-uts",'),
    ("RV3_unshare_uts_dropped", '"--unshare-ipc", "--unshare-uts", "--die-with-parent",', '"--unshare-ipc", "--die-with-parent",'),
    ("RV4_new_session_dropped", '"--die-with-parent", "--new-session",', '"--die-with-parent",'),
    ("RV5_die_with_parent_dropped", '"--unshare-uts", "--die-with-parent", "--new-session",', '"--unshare-uts", "--new-session",'),
    ("RV6_record_verdict_set_unchecked",
     ' and (r["verdict"] in VERDICTS or r["verdict"].startswith("SKIP("))', ''),
    ("RV7_verify_binds_first_iteration_only",
     '        last = recs.get("iter_%s" % s.get("iterations")) or {}\n', '        last = recs.get("iter_1") or {}\n'),
    ("RV8_determinism_rule_ignored",
     '        final[tid] = (last[tid]["verdict"], last[tid]["reason"]) if det[tid]["identical"] else',
     '        final[tid] = (last[tid]["verdict"], last[tid]["reason"]) if True else'),
    ("RV9_foreign_rw_overlay_exempt",
     '        if "rw" not in r["mopts"] or r["id"] in ours:\n',
     '        if "rw" not in r["mopts"] or r["id"] in ours or r["fstype"] == "overlay":\n'),
    ("RV10_timeout_treated_as_exit",
     '            except subprocess.TimeoutExpired:\n                p = None\n',
     '            except subprocess.TimeoutExpired as e:\n                p = subprocess.CompletedProcess(cmd, 0, e.stdout or b"", None)\n'),
    ("RV12_rm_sandbox_no_mode_fix", 'walk_nofollow(fd, fix_modes=True)', 'walk_nofollow(fd, fix_modes=False)'),
    ("RV13_startup_cache_kept_across_iterations", '        _STARTUP.clear()\n', '        pass\n'),
    # ---- author, earlier mutants (ported)
    ("A_home_check_dropped", '    if _anc_or_eq(out, home):\n', F),
    ("A_protected_dirs_dropped", '    for p in protected:\n', '    for p in []:\n'),
    ("A_repo_root_allowed", '    if _anc_or_eq(out, repo):\n', F),
    ("A_temp_root_in_home_kept", '        roots.remove(tmp)  # a temp root', '        pass  # a temp root'),
    ("C_configured_default_as_startup_model", '    prov, model = m["provider"], m["id"]\n', '    prov, model = (m["configured"] or "/").split("/", 1)\n'),
    ("C_auth_check_dropped", '    if not m["has_configured_auth"]:\n', F),
    ("C_model_needles_dropped", "    if not ok:\n        return res(\"BLIND\", \"needles failed on pi's startup-model path\", obs)\n", ""),
    ("D_P13_load_errors_ignored", "    if errs:\n        return res(\"FAIL\", \"pi failed to load a spinner remedy", "    if False:\n        return res(\"FAIL\", \"pi failed to load a spinner remedy"),
    ("D_P13_filter_needle_dropped", ' or n["exclude_all_loaded"] != 0', ""),
    ("P_P11_presence_as_loaded", "        is_loaded = bool(real) and str(real) in loaded\n", "        is_loaded = bool(real)\n"),
    ("D_P12_load_errors_ignored", "    if errs:\n        return res(\"FAIL\", \"pi failed to load %s", "    if False:\n        return res(\"FAIL\", \"pi failed to load %s"),
    ("F_P12_flag_unchecked", "    if not isinstance(flag, bool):\n", F),
    ("F_P12_trust_not_bool_accepted", '    if not isinstance(s.get("trusted"), bool):\n', F),
    ("F_P12_trust_echo_unchecked", '    if mr.get("trusted") is not s["trusted"]:\n', F),
    ("G_identity_not_on_records", "pi_bin=PI, repo=str(REPO), identity=ident)", "pi_bin=PI, repo=str(REPO))"),
    ("G_P01_package_version_unchecked", "    if pv != v:\n", F),
    ("E_malformed_map_accepted", "    if not isinstance(m, dict) or not all(", "    if m is None or not all("),
    # ---- author, rebuilt sandbox mechanisms: one per mechanism
    ("O_proof_tmp_check_dropped", '    if not tmp_row or tmp_row["fstype"] != "tmpfs" or tmp_row["mp"] != "/tmp" or "rw" not in tmp_row["mopts"]:\n', F),
    ("O_proof_pid1_check_dropped", '    if os.getpid() != 1:\n', F),
    ("O_proof_rw_allowlist_dropped", '        if r["fstype"] not in RW_ALLOWED.get(r["mp"], ()):\n', '        if False:\n'),
    ("O_proof_every_mount_shadowed", '        if vid != r["id"]:\n', '        if True:\n'),
    ("O_proof_agent_overlay_unchecked", '        if not ag_row:\n', '        if False:\n'),
    ("O_namespace_binds_temp_root_rw", '"--overlay-src", home, "--overlay", upper, work, home]',
     '"--overlay-src", home, "--overlay", upper, work, home, "--bind", os.path.realpath(tempfile.gettempdir()), os.path.realpath(tempfile.gettempdir())]'),
    ("O_not_dumpable_dropped", '            not_dumpable()\n', '            pass\n'),
    ("O_inner_runs_without_proof", '    if not proof["ok"]:\n        print("no sandbox proof', '    if False:\n        print("no sandbox proof'),
    ("O_verify_hmac_skipped", '    if not hmac.compare_digest(hmac.new(key, body, hashlib.sha256).hexdigest(), parts[2]):\n', F),
    ("O_verify_run_id_skipped", '    if pl.get("run_id") != msg["run_id"]:\n', F),
    ("O_verify_nonce_echo_skipped", '    if pl.get("nonce_sha256") != sha(msg["nonce"].encode()):\n', F),
    ("O_verify_proof_ok_skipped", '    if pr.get("ok") is not True:\n', F),
    ("O_verify_upper_binding_skipped", '    if pr.get("upper") != msg["upper"] or pr.get("upper_agent") != msg.get("upper_agent"):\n', F),
    ("O_verify_timestamps_skipped", '    if not (isinstance(ts, (int, float)) and isinstance(te, (int, float)) and t0 <= ts <= te <= t1):\n', F),
    ("O_verify_record_digest_skipped", '            if not isinstance(body_t, str) or sha(body_t.encode()) != t.get("evidence_sha256"):\n', '            if False:\n'),
    ("O_verify_rc_vs_verdicts_skipped", '        if rc != want:\n', '        if False:\n'),
    ("O_out_fresh_dropped", '    why = why or out_fresh(out)\n', '    why = why\n'),
    ("O_out_changed_check_dropped", '        if os.readlink("/proc/self/fd/%d" % out_fd) != str(out) or os.listdir(out_fd):\n', '        if False:\n'),
    ("O_write_without_excl", '    fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644, dir_fd=dir_fd)\n',
     '    fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644, dir_fd=dir_fd)\n'),
    ("O_walk_follows_symlinks", '        st = os.stat(name, dir_fd=dir_fd, follow_symlinks=False)\n', '        st = os.stat(name, dir_fd=dir_fd, follow_symlinks=True)\n'),
    ("O_rm_sandbox_guard_dropped", '    if os.path.dirname(base) != tmp or not os.path.basename(base).startswith(prefix) or not stat.S_ISDIR(st.st_mode):\n', F),
    ("O_sandbox_writes_hidden", '        if p in skip_names:\n', '        if True:\n'),
    ("O_published_state_leaks_stat", '    return {n: {"present": before["config"][n] is not None, "unchanged": before["config"][n] == after["config"][n]} for n in CONFIG_FILES}\n',
     '    return {n: {"present": before["config"][n] is not None, "unchanged": before["config"][n] == after["config"][n], "stat": before["config"][n]} for n in CONFIG_FILES}\n'),
    ("O_post_write_problems_ignored", '    if safety or post:\n', '    if safety:\n'),
    ("O_safety_problems_ignored", '    if safety or post:\n', '    if post:\n'),
    ("O_auth_env_names_dropped", '    return {"auth_env_names_set": sorted(k for k in os.environ if k in AUTH_ENV_NAMES or AUTH_ENV_RX.search(k)),\n',
     '    return {"auth_env_names_set": [],\n'),
    ("O_config_writes_agent_overlay_missed", '            return p[6:] in CONFIG_FILES\n', '            return False\n'),
    # ---- author: process lifecycle, namespace proof, PI_* values, helper results, iterations
    ("O2_pi_env_allowlist_ignored", '{k: os.environ[k] for k in names if k in PI_ENV_VALUE_ALLOWLIST}', '{k: os.environ[k] for k in names}'),
    ("O2_info_fd_dropped", '        full = [cmd[0], "--info-fd", str(info_w)] + cmd[1:]\n', '        full = list(cmd)\n'),
    ("O2_verified_kill_dropped", '    if L["cstate"] == "verified" and not pidfd_exited(L["cfd"], 0) and _send_kill(L["cfd"]):\n', F),
    ("O2_pin_checks_ignored", '        fails += [k for k, ok in checks.items() if not ok]\n', '        fails += []\n'),
    ("O2_rm_gate_ignores_death", '        if base is not None and L["dead"]:\n', '        if base is not None:\n'),
    ("O2_death_proof_assumed", '    L["dead"] = proc is None or (L["cstate"] == "verified" and pidfd_exited(L["cfd"], DEATH_WAIT_S))\n',
     '    L["dead"] = True\n'),
    ("O2_mkdtemp_dir_dropped", 'tempfile.mkdtemp(prefix=prefix, dir=str(tmp))', 'tempfile.mkdtemp(prefix=prefix)'),
    ("O2_signal_handlers_not_installed", '            signal.signal(sg, _on_signal)\n', '            pass\n'),
    ("O2_signal_kill_not_called", '    if k:\n        k()\n', '    if False:\n        k()\n'),
    ("O2_signal_kill_not_armed", '    _SIG["kill"] = lambda: _kill_now(L)\n', '    pass\n'),
    ("O2_pid_guard_dropped", '    if isinstance(child, bool) or not isinstance(child, int) or child <= 1:\n', F),
    ("O2_ipc_check_dropped", '    for n in ("ipc", "uts"):\n        if not outer_ns', '    for n in ("uts",):\n        if not outer_ns'),
    ("O2_uts_check_dropped", '    for n in ("ipc", "uts"):\n        if not outer_ns', '    for n in ("ipc",):\n        if not outer_ns'),
    ("O2_session_check_dropped", '    if os.getsid(0) != os.getpid():\n', F),
    ("O2_pdeathsig_set_dropped", '        set_parent_death_signal()  # first:', '        pass  # first:'),
    ("O2_pdeathsig_check_dropped", '    if parent_death_signal() != signal.SIGKILL:\n', F),
    ("O2_result_reads_last_line", '    hits = [l for l in r["out"].splitlines() if l.startswith(want)]\n',
     '    hits = [l for l in r["out"].splitlines()[-1:] if l.startswith(want)]\n'),
    ("O2_got_refusal_dropped", '        if got is not None:\n', '        if False:\n'),
    ("O2_spacing_dropped", '        if k > 1 and a.spacing:\n', '        if False:\n'),
    ("O2_evidence_from_first_iteration", 'records["iter_%d" % a.iterations][t]', 'records["iter_1"][t]'),
    ("O2_skip_not_excluded", 'for k, v in det.items() if not last[k]["verdict"].startswith("SKIP("))', 'for k, v in det.items())'),
    ("O2_last_from_first_iteration", '    last = per_iter[-1]\n', '    last = per_iter[0]\n'),
    ("O2_lifecycle_problems_ignored", '        if payload is None or life:\n', '        if payload is None:\n'),
    # ---- reviewer, second independent review of the rebuilt harness (verbatim: same anchor, same replacement; RW6-8 and RW14
    # were killed in that review and are covered by O2*/RV* and the census)
    ("RW12_lifecycle_dead_without_pidfd_proof",
     '    L["dead"] = proc is None or (L["cstate"] == "verified" and pidfd_exited(L["cfd"], DEATH_WAIT_S))\n',
     '    L["dead"] = proc is None or L["cstate"] == "verified"\n'),
    ("RW1_pin_uid_check_true", '"our uid": st.get("Uid", [])[:4] == [str(os.getuid())] * 4,', '"our uid": True,'),
    ("RW2_pin_exited_check_dropped", '    if pidfd_exited(pfd, 0):\n        fails.append("exited before it could be verified")\n',
     '    if False:\n        fails.append("exited before it could be verified")\n'),
    ("RW3_post_arm_kill_dropped", '    _SIG["kill"] = lambda: _kill_now(L)\n    if _SIG["got"] is not None:\n        _kill_now(L)\n',
     '    _SIG["kill"] = lambda: _kill_now(L)\n    if False:\n        _kill_now(L)\n'),
    ("RW4_prestart_signal_ignored", '    if _SIG["got"] is not None:\n        return b""\n', '    if False:\n        return b""\n'),
    ("RW5_outer_ns_missing_accepted", '        if not outer_ns.get(n) or not mine.get(n) or outer_ns[n] == mine[n]:\n',
     '        if outer_ns.get(n) and mine.get(n) and outer_ns[n] == mine[n]:\n'),
    ("RW9_unverified_started_process_not_killed",
     '    elif L["proc_pfd"] is not None and not pidfd_exited(L["proc_pfd"], 0) and _send_kill(L["proc_pfd"]):\n', '    elif False:\n'),
    ("RW10_death_wait_zero", 'pidfd_exited(L["cfd"], DEATH_WAIT_S))', 'pidfd_exited(L["cfd"], 0))'),
    ("RW11_pdeathsig_set_failure_ignored_and_check_sigterm", '    if parent_death_signal() != signal.SIGKILL:\n',
     '    if parent_death_signal() == 0:\n'),
    ("RW13_handlers_not_restored", '        for sg, h in old_handlers.items():\n            signal.signal(sg, h)\n',
     '        for sg, h in old_handlers.items():\n            pass\n'),
    # ---- author: the round-3 fixes
    ("O3_tmpfs_check_dropped", '    if fs != "tmpfs":\n', F),
    ("O3_bounds_not_from_load", '    REAP_WAIT_S, DEATH_WAIT_S = wait_bounds()\n', '    pass\n'),
    ("O3_load_factor_unclamped", '    f = min(LOAD_FACTOR_MAX, max(1.0, f))\n', '    f = max(1.0, f)\n'),
    ("O3_load_factor_below_one", '    f = min(LOAD_FACTOR_MAX, max(1.0, f))\n', '    f = min(LOAD_FACTOR_MAX, f)\n'),
    ("O3_pidfd_failure_not_killed", '            _kill_started(L)\n            return b""\n', '            return b""\n'),
    ("O3_disarm_after_stop_dropped", '    _SIG["kill"] = None  # disarmed first', '    pass  # disarmed first'),
]


TMP = os.path.realpath(tempfile.gettempdir())
ROOT_PREFIX = "pi_mutrun_"


def rm_root(root):
    # guarded recursive delete (§11.4.287): only a mkdtemp dir of ours (prefix pi_mutrun_) directly under the temp root, never a
    # symlink; owner write is restored on every dir first (overlay work dirs are mode 0); the walk never follows symlinks
    r = os.path.realpath(root)
    if (os.path.dirname(r) != TMP or not os.path.basename(r).startswith(ROOT_PREFIX) or os.path.islink(root)
            or not shutil.rmtree.avoids_symlink_attacks):
        raise RuntimeError("refusing to remove %r" % root)
    for dp, dn, _ in os.walk(r):
        for d in dn:
            p = os.path.join(dp, d)
            if not os.path.islink(p):
                os.chmod(p, 0o755)
    shutil.rmtree(r)


TMPFS = os.path.realpath(os.environ.get("PI_MUT_TMPFS", "/dev/shm"))


def rm_tmpfs_root(root):
    # guarded recursive delete (§11.4.287): only a mkdtemp dir of ours (prefix pi_mutrun_) directly under the tmpfs root
    r = os.path.realpath(root)
    if (os.path.dirname(r) != TMPFS or not os.path.basename(r).startswith(ROOT_PREFIX) or os.path.islink(root)
            or not shutil.rmtree.avoids_symlink_attacks):
        raise RuntimeError("refusing to remove %r" % root)
    for dp, dn, _ in os.walk(r):
        for d in dn:
            p = os.path.join(dp, d)
            if not os.path.islink(p):
                os.chmod(p, 0o755)
    shutil.rmtree(r)


def run_one(name, old, new, src):
    """Runs the suite against a copy (mutated unless old is None) inside a private temp root, so every sandbox and fixture the
    run creates lands there. Returns (line, killed, leaked): leaked lists whatever the run left in its root. run_detail returns the
    same run as a dict that also carries the killing case and its failure message."""
    d = run_detail(name, old, new, src)
    return d["line"], d["killed"], d["leaked"]


def run_detail(name, old, new, src):
    m = HERE / (".mut_%s_%s.py" % (name, secrets.token_hex(3)))
    root = tempfile.mkdtemp(prefix=ROOT_PREFIX, dir=TMP)
    troot = None
    try:
        troot = tempfile.mkdtemp(prefix=ROOT_PREFIX, dir=TMPFS)
        m.write_text(src if old is None else src.replace(old, new))
        args = [sys.executable, "-I", str(SUITE), "--harness", str(m), "--failfast"]
        for c in SKIP_CASES:
            args += ["--skip", c]
        try:
            r = subprocess.run(args, capture_output=True, text=True, timeout=3600, env=dict(os.environ, TMPDIR=root, PI_LOGIC_TMPFS=troot))
        except subprocess.TimeoutExpired:
            # the suite bounds each case (CaseTimeout), so this means the suite itself hung: never counted as a kill
            leaked = sorted(os.listdir(root)) + ["tmpfs:" + n for n in sorted(os.listdir(troot))]
            return {"name": name, "line": "SURVIVED  %s  rc=timeout (the suite did not finish in 3600 s)  leaked=%s" % (name, leaked),
                    "killed": False, "leaked": leaked, "rc": "timeout", "case": None, "message": None}
        leaked = sorted(os.listdir(root)) + ["tmpfs:" + n for n in sorted(os.listdir(troot))]
        tail = "  leaked=%s" % leaked if leaked else ""
        fail_lines = [l for l in r.stdout.splitlines() if l.startswith("FAIL ")]
        fails = [l.split()[1] for l in fail_lines]
        if r.returncode == 1 and fails:
            msg = fail_lines[0].split(None, 2)[2].strip() if len(fail_lines[0].split(None, 2)) > 2 else ""
            return {"name": name, "line": "KILLED    %s  by %s: %s%s" % (name, fails[0], msg[:160], tail), "killed": True, "leaked": leaked,
                    "rc": 1, "case": fails[0], "message": msg, "all_failed_cases": len(fails)}
        last = (r.stdout.strip().splitlines() or [""])[-1]
        return {"name": name, "line": "SURVIVED  %s  rc=%s %s%s" % (name, r.returncode, last, tail), "killed": False, "leaked": leaked,
                "rc": r.returncode, "case": None, "message": None, "summary": last}
    finally:
        if m.exists() and m.parent == HERE and m.name.startswith(".mut_"):
            m.unlink()
        try:
            if troot is not None:
                rm_tmpfs_root(troot)
        finally:
            rm_root(root)


def reviewer_round3(src):
    """The round-3 reviewer's mutants RX2, RX4, RX6, RX8, RX10 (adopted verbatim from rx_mutants.py: same anchor, same replacement;
    RX1, RX3, RX5 and RX9 were already killed and are kept too)."""
    pin_old = src[src.index("    fails = []\n    try:\n        st = _proc_status(child)"):src.index("    if fails:\n        os.close(pfd)")]
    pin_new = ('    fails = ["exited before it could be verified"] if pidfd_exited(pfd, 0) else []\n'
               + pin_old.replace("    fails = []\n", "", 1).replace(
                   '    if pidfd_exited(pfd, 0):\n        fails.append("exited before it could be verified")\n', "", 1))
    stop_body = src[src.index('    probs, proc = [], L["proc"]\n'):src.index('    if not L["dead"]:\n        probs.append("the sandboxed process was not proven dead")')]
    return [
        ("RX1_load_15min_not_1min", "f = os.getloadavg()[0] / cpu_budget()", "f = os.getloadavg()[2] / cpu_budget()"),
        ("RX2_death_wait_unit_10x_short", "return any(ev & select.POLLIN for _, ev in po.poll(max(0, int(timeout * 1000))))",
         "return any(ev & select.POLLIN for _, ev in po.poll(max(0, int(timeout * 100))))"),
        ("RX3_kill_is_sigterm", "signal.pidfd_send_signal(pfd, signal.SIGKILL)\n        return True",
         "signal.pidfd_send_signal(pfd, signal.SIGTERM)\n        return True"),
        ("RX4_unreadable_fstype_accepted", '    if fs != "tmpfs":\n', '    if fs is not None and fs != "tmpfs":\n'),
        ("RX5_fds_closed_before_death_proof",
         '    L["dead"] = proc is None or (L["cstate"] == "verified" and pidfd_exited(L["cfd"], DEATH_WAIT_S))\n'
         '    for k in ("cfd", "proc_pfd"):\n        if L[k] is not None:\n            os.close(L[k])\n            L[k] = None\n',
         '    _c = L["cfd"]\n'
         '    for k in ("cfd", "proc_pfd"):\n        if L[k] is not None:\n            os.close(L[k])\n            L[k] = None\n'
         '    L["dead"] = proc is None or (L["cstate"] == "verified" and pidfd_exited(_c, DEATH_WAIT_S))\n'),
        ("RX6_pending_check_before_arming",
         '    _SIG["kill"] = lambda: _kill_now(L)\n    if _SIG["got"] is not None:\n        _kill_now(L)\n',
         '    if _SIG["got"] is not None:\n        _kill_now(L)\n    _SIG["kill"] = lambda: _kill_now(L)\n'),
        ("RX8_pin_exited_check_before_proc_read", pin_old, pin_new),
        ("RX9_pidfd_failure_falls_through", '            _kill_started(L)\n            return b""\n', '            _kill_started(L)\n'),
        ("RX10_disarm_after_fds_closed",
         '    _SIG["kill"] = None  # disarmed first: the fds below are closed, a later signal must not reach them\n' + stop_body,
         '    pass\n' + stop_body + '    _SIG["kill"] = None\n'),
        # round 4: POLLNVAL read as an exit (the pre-fix pidfd_exited)
        ("RX11_pollnval_is_an_exit", "return any(ev & select.POLLIN for _, ev in po.poll(max(0, int(timeout * 1000))))",
         "return bool(po.poll(max(0, int(timeout * 1000))))"),
    ]


def window_ok(d):
    """A CONTROL result counts when the whole suite passed on the unmutated copy and nothing leaked."""
    return bool(d["rc"] == 0 and not d["killed"] and not d["leaked"])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", action="append")
    ap.add_argument("--group", action="append", help="run only mutants whose name starts with this prefix")
    ap.add_argument("--workers", type=int, default=2)
    ap.add_argument("--batch", type=int, default=60, help="mutants per batch; the CONTROL runs before and after every batch")
    ap.add_argument("--evidence", help="write one JSON line per mutant (case, message, window) and per control to this file")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--skip-env-cases", action="store_true", help="PARTIAL run: skip the real-sandbox cases (host precondition)")
    a = ap.parse_args()
    global SKIP_CASES
    if a.skip_env_cases:
        SKIP_CASES = SKIP_CASES + ENV_CASES
        print("PARTIAL RUN: %d real-sandbox cases skipped (host precondition); mutants only they could kill are UNPROVEN" % len(ENV_CASES), flush=True)
    src = H.read_text()
    try:
        derived = pi_lifecycle_census.derived_mutants(src)
    except RuntimeError as e:
        print("BLIND: %s" % e); return 2
    allm = MUTATIONS + reviewer_round3(src) + derived
    if a.list:
        print("\n".join(n for n, _, _ in allm)); return 0
    todo, stale = [], 0
    for name, old, new in allm:
        if a.only and name not in a.only:
            continue
        if a.group and not any(name.startswith(g) for g in a.group):
            continue
        if src.count(old) != 1:
            stale += 1; print("STALE     %s (anchor found %d times)" % (name, src.count(old)), flush=True); continue
        todo.append((name, old, new))
    ev = open(a.evidence, "w") if a.evidence else None

    def log(rec):
        if ev:
            ev.write(json.dumps(rec, sort_keys=True) + "\n"); ev.flush()

    window = [0]

    def control(label):
        window[0] += 1
        d = run_detail("CONTROL_" + label, None, None, src)
        d["window"] = window[0]
        print("CONTROL   %s  %s" % (label, d["line"]), flush=True)
        log({k: d[k] for k in ("name", "rc", "case", "message", "leaked", "window")} | {"control": True, "ok": window_ok(d)})
        return window_ok(d), d

    # the CONTROL (§11.4.273): the UNMUTATED copy must pass every case and leave nothing behind, before the first batch and
    # again after EVERY batch; a suite that fails for any other reason (a changed environment) would otherwise report every
    # mutation as KILLED, which the round-3 review showed happening live (91 of 312 'kills' were environment failures)
    ok, d = control("start")
    if not ok:
        print("BLIND: the unmutated harness did not pass the suite cleanly; no mutation result is meaningful"); return 2
    killed = survived = leaks = 0
    results = []
    batches = [todo[i:i + max(1, a.batch)] for i in range(0, len(todo), max(1, a.batch))]
    for bi, batch in enumerate(batches, 1):
        for attempt in (1, 2):
            with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, a.workers)) as ex:
                got = list(ex.map(lambda t: run_detail(*t, src), batch))
            ok_after, d = control("after_batch_%d%s" % (bi, "" if attempt == 1 else "_retry"))
            if ok_after:
                break
            print("WINDOW    batch %d attempt %d: the control FAILED after the batch (%s); its results are discarded" % (bi, attempt, d["line"][:200]), flush=True)
            if attempt == 2:
                print("BLIND: the environment failed the unmutated suite twice around batch %d; no mutation result of it is meaningful" % bi)
                return 2
            ok_again, d = control("before_batch_%d_retry" % bi)
            if not ok_again:
                print("BLIND: the unmutated suite fails after a changed environment (%s)" % d["line"][:200]); return 2
        for g in got:
            print(g["line"], flush=True)
            log({k: g.get(k) for k in ("name", "killed", "case", "message", "rc", "leaked")} | {"window": window[0], "batch": bi})
            killed += g["killed"]; survived += not g["killed"]; leaks += bool(g["leaked"])
            results.append(g)
    if H.read_text() != src:
        print("the tracked harness changed during the run"); return 2
    for n_, why in RETIRED:
        print("RETIRED   %s  (%s)" % (n_, why))
    print("mutations=%d killed=%d survived=%d stale=%d retired=%d runs_that_leaked=%d batches=%d controls=%d (every kill counted only "
          "with a passing control before and after its batch; each run's private temp root was removed)"
          % (killed + survived + stale, killed, survived, stale, len(RETIRED), leaks, len(batches), window[0]))
    return 2 if stale else (1 if survived else 0)


if __name__ == "__main__":
    sys.exit(main())
