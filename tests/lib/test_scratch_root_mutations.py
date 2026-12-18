#!/usr/bin/env python3
"""Paired mutations for scripts/lib/scratch_root.sh and scratch_root.py (reviews R3-3, R3-1..R3-8).

Each mutant applies EXACTLY ONE textual replacement to its OWN fixture copy of the library (never the real files): the helper
refuses a replacement whose old text does not occur exactly once and a mutant equal to the original. A mutant is KILLED when
tests/lib/test_scratch_root.sh or tests/lib/test_scratch_root_py.py (run with SR_LIB_DIR = the mutant copy) fails. The unmutated
copy runs first as the control needle and must pass. A fake HOME is passed to every child; nothing runs against the real home.
Usage: test_scratch_root_mutations.py [--only ID,ID] [--list]    Exit: 0 all killed | 1 a mutant survived | 2 BLIND (control fails)
"""
import os, pathlib, shutil, subprocess, sys

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
LIB = HERE.parents[1] / "scripts" / "lib"
sys.path.insert(0, str(LIB))
import scratch_root

SH, PY = "scratch_root.sh", "scratch_root.py"
CAL = "caller"  # tests/agents/pi/test_pi_live_matrix_logic.sh, mutated in its own directory and handed to the shell test through SR_PI_WRAPPER
CALLER_PATH = HERE.parents[0] / "agents" / "pi" / "test_pi_live_matrix_logic.sh"
# (id, file, old, new, what it guards)
# NOT a mutant, on purpose: widening the descendant walk to every process of the uid would make a surviving-or-killed run signal
# the operator's own session; the 'unrelated process is left alone' case guards that instead.
MUTANTS = [
    ("M3_budget_off_by_one", SH, 'if [ "$need" -gt $(( free - floor )) ]', 'if [ "$need" -ge $(( free - floor )) ]', "budget boundary"),
    ("M3b_budget_plus_one", SH, 'if [ "$need" -gt $(( free - floor )) ]', 'if [ "$(( need + 1 ))" -gt $(( free - floor )) ]', "budget boundary"),
    ("M5_repo_check_dropped", SH, '  under "$p" "$repo" && { echo "scratch_root: refused $p: inside the repository checkout" >&2; return 1; }\n', '', "repo location check"),
    ("M6_home_check_dropped", SH, '  under "$p" "$pwh" && { echo "scratch_root: refused $p: under the passwd home" >&2; return 1; }\n', '', "home location check (the R3-1 bug)"),
    ("M7_symlink_not_resolved", SH, 'p="$(realpath -m -- "$r")" || return 1', 'p="$r"', "symlink resolution"),
    ("M8_budget_check_removed", SH, 'if [ "$need" -gt $(( free - floor )) ]; then', 'if false; then', "budget check"),
    ("M9_tmp_not_refused", SH, '  under "$p" /tmp && { echo "scratch_root: refused $p: under /tmp" >&2; return 1; }\n', '', "/tmp refusal"),
    ("M10_declared_exemption_removed", SH, '  if [ "$declared" = 1 ]; then', '  if false; then', "declared work location exemption"),
    ("M11_copy_uses_tmpdir", SH, 'if [ "$mode" = scratch ]; then\n  t=', 'if true; then\n  t=', "copy mode never uses TMPDIR"),
    ("M12_conf_overrides_env", SH, 'if [ -z "${STORAGE_FLOOR_MIN_BYTES:-}" ] && [ -z "${STORAGE_FLOOR_PCT:-}" ]; then', 'if true; then', "environment floor wins"),
    ("M13_relative_root_accepted", SH, '    case "$r" in /*) ;; *) continue;; esac\n', '', "relative declared root refused"),
    ("M14_pct_ignored", SH, '[ -n "$fp" ] && export STORAGE_FLOOR_PCT="$fp"', ':', "config percentage"),
    ("M15_invented_default_floor", SH, 'floor="$(storage_floor_bytes "$base")"; frc=$?', 'floor="$(STORAGE_FLOOR_MIN_BYTES=${STORAGE_FLOOR_MIN_BYTES:-21474836480} storage_floor_bytes "$base")"; frc=$?', "no invented floor"),
    ("M16_volumes_ignored", SH, '  for r in ${roots[@]+"${roots[@]}"}; do', '  for r in ${roots[0]:-}; do', "HELIX_WORK_VOLUMES / FILE"),
    ("P1_signal_handlers_removed", PY, '                signal.signal(s, _on_signal)', '                pass', "signal cleanup"),
    ("P2_atexit_removed", PY, '            atexit.register(_cleanup_all)\n', '            pass\n', "atexit cleanup"),
    ("P3_ownership_check_removed", PY, ' or r not in _made:', ':', "removal ownership guard"),
    ("P4_children_not_stopped", PY, '        return\n    _stop_descendants()\n', '        return\n', "descendants stopped"),
    ("P5_blind_mapped_to_1", PY, 'print("BLIND " + str(e), file=sys.stderr)\n        sys.exit(2)', 'print("BLIND " + str(e), file=sys.stderr)\n        sys.exit(1)', "BLIND exit code"),
    ("P6_copy_flag_dropped", PY, 'return _make(["--copy"] + (["--skip-undeclared"] if skip_undeclared else []), prefix, need_bytes)', 'return _make((["--skip-undeclared"] if skip_undeclared else []), prefix, need_bytes)', "copy base"),
    ("P8_symlink_followed", PY, 'if os.path.islink(path) or not os.path.isdir(r)', 'if not os.path.isdir(r)', "removal does not follow links"),
    # --- reviewer-authored mutants of review round 4 (R4-1), adopted verbatim
    ("RM1_pwhome_not_resolved", SH, 'pwh="$(realpath -m -- "$pwh")"\n', ':\n', "passwd home compared unresolved (symlinked home)"),
    ("RM2_tmp_check_unresolved", SH, '  under "$p" /tmp && {', '  under "$r" /tmp && {', "/tmp refusal judged on the unresolved path"),
    ("RM3_getent_fail_open", SH, '[ -n "$pwh" ] || { echo "scratch_root: cannot resolve the passwd home (refusing, conservative default)" >&2; exit 2; }',
     '[ -n "$pwh" ] || pwh=/nonexistent-home', "no passwd entry: fail open"),
    ("RM4_under_prefix_overbroad", SH, '  case "$1/" in "$2"/*|"$2/") return 0;; esac; return 1; }',
     '  case "$1/" in "$2"*) return 0;; esac; return 1; }', "prefix match without the slash (over-refusal)"),
    ("RM5_df_failure_exit1", SH, 'cannot measure free space of $base" >&2; exit 2; }', 'cannot measure free space of $base" >&2; exit 1; }', "df failure reported as refused"),
    ("RM6_pwhome_from_HOME", SH, 'pwh="$(getent passwd "$(id -u)" | cut -d: -f6)"', 'pwh="$HOME"', "passwd home taken from $HOME"),
    ("RM8_declared_exempt_from_tmp", SH, '  under "$p" /tmp && { echo "scratch_root: refused $p: under /tmp" >&2; return 1; }\n  if [ "$declared" = 1 ]; then',
     '  if [ "$declared" = 1 ]; then', "declared root exempt from the /tmp refusal"),
    ("RP1_direct_children_only", PY, '                out.append(k)\n                todo.append(k)\n', '                out.append(k)\n', "descendant walk not recursive"),
    ("RP2_killpg", PY, '                os.kill(p, sig)\n', '                g = os.getpgid(p)\n                if g > 1:\n                    os.killpg(g, sig)\n', "process-group kill instead of single pids"),
    ("RP3_no_grace", PY, 'end = time.monotonic() + 15', 'end = time.monotonic() + 0', "no grace window before SIGKILL"),
    ("RP4_zombie_not_skipped", PY, '            if rest[0] == "Z":  # a zombie is dead: it only waits for its parent to reap it\n                continue\n', '', "zombies counted as live"),
    ("RP5_walk_parent_tree", PY, '        pids = _descendants(os.getpid())\n', '        pids = _descendants(os.getppid())\n', "walk widened to the parent's tree"),
    ("RP7_codes_swapped", PY, 'cls = ScratchRefused if p.returncode == 1 else ScratchSkip if p.returncode == 77 else ScratchBlind', 'cls = ScratchBlind if p.returncode == 1 else ScratchSkip if p.returncode == 77 else ScratchRefused', "exit-code classes swapped"),
    # --- reviewer-authored mutants of review round 5 (R5-1..R5-6), adopted verbatim in effect, plus mutants this author derived from the decision inventory
    ("V1_checkout_unresolved", SH, '  under "$p" "$repo" && { echo "scratch_root: refused $p: inside the repository checkout" >&2; return 1; }', '  under "$r" "$repo" && { echo "scratch_root: refused $p: inside the repository checkout" >&2; return 1; }', "checkout check on the unresolved path (R5-1)"),
    ("V1b_checkout_declared_unresolved", SH, 'under "$p" "$repo" && ! under "$p" "$repo/.helix/work" &&', 'under "$r" "$repo" && ! under "$r" "$repo/.helix/work" &&', "declared-root checkout check on the unresolved path (R5-1)"),
    ("V3_chmod_follows_links", PY, '            if not os.path.islink(p):', '            if True:', "cleanup chmods symlinks (R5-4)"),
    ("V6_mode_777", SH, "printf '%s\\n' \"$d\"", "chmod 0777 -- \"$d\"; printf '%s\\n' \"$d\"", "scratch directory world-writable (R5-6)"),
    ("V7_fixed_name", SH, 'd="$(mktemp -d -- "$base/${prefix}XXXXXXXX")"', 'd="$(mkdir -p -- "$base/${prefix}shared" && echo "$base/${prefix}shared")"', "fixed directory name, two callers share it (R5-5)"),
    ("V9_prefix_ownership", PY, ' or r not in _made:', ' or not any(r.startswith(m) for m in _made):', "ownership guard by string prefix (R5-2)"),
    ("V10_no_relist", PY, '    for sig in (signal.SIGTERM, signal.SIGKILL):\n        pids = _descendants(os.getpid())\n', '    first = _descendants(os.getpid())\n    for sig in (signal.SIGTERM, signal.SIGKILL):\n        pids = first\n', "SIGKILL pass reuses the SIGTERM list (R5-3)"),
    ("V11_no_uid_filter", PY, '            if os.stat("/proc/%s" % n).st_uid != me:\n                continue\n', '', "descendant walk without the uid filter (R5-15)"),
    # --- derived by this author across the inventory (docs/findings/scratch_root_decision_inventory_2026-12-18.md)
    ("N1_home_check_unresolved", SH, 'under "$p" "$pwh" && {', 'under "$r" "$pwh" && {', "passwd-home check on the unresolved path"),
    ("N2_root_home_not_special", SH, '[ "$2" = / ] && return 0', 'false', "a passwd home of / matches nothing (R5-13)"),
    ("N4_tmpdir_default_home", SH, 't="${TMPDIR:-/tmp}"', 't="${TMPDIR:-$HOME}"', "unset TMPDIR falls back to HOME"),
    ("N5_conf_min_ignored", SH, '[ -n "$fm" ] && export STORAGE_FLOOR_MIN_BYTES="$fm"', ':', "config STORAGE_FLOOR_MIN_BYTES ignored"),
    ("N7_need_letters_ok", SH, 'case "$need" in ""|*[!0-9]*)', 'case "$need" in ""|*[!0-9a-z]*)', "NEED_BYTES with letters accepted"),
    ("N8_free_below_floor_unchecked", SH, 'if [ "$free" -lt "$floor" ]; then echo', 'if false; then echo', "free < floor not checked on its own"),
    ("N10_copy_subdir_tmp", SH, "sub=tmp; [ \"$mode\" = copy ] && sub=copies", "sub=tmp", "copy base placed in <root>/tmp"),
    ("N11_volumes_split_comma", SH, 'IFS=: read -r -a _v <<<"$vols"', 'IFS=, read -r -a _v <<<"$vols"', "HELIX_WORK_VOLUMES split on a comma"),
    ("N12_file_readable_unchecked", SH, '[ -r "$HELIX_WORK_DIR_FILE" ]', 'true', "readability of HELIX_WORK_DIR_FILE not tested"),
    ("N14_template_short", SH, '${prefix}XXXXXXXX', '${prefix}XXXXXX', "shorter random suffix"),
    ("N15_base_not_resolved", SH, 'base="$(realpath -m -- "$t")"', 'base="$t"', "TMPDIR printed through its link"),
    ("N16_declared_base_not_resolved", SH, 'c="$(realpath -m -- "$r/$sub")"', 'c="$r/$sub"', "declared root printed through its link"),
    ("N17_ancestor_stop_dropped", SH, 'while [ ! -e "$a" ] && [ "$a" != / ]; do', 'while [ ! -e "$a" ]; do', "ancestor walk without the root stop"),
    ("N18_ancestor_dir_unchecked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if ! { [ -w "$a" ] && [ -x "$a" ]; }; then', "ancestor not required to be a directory"),
    ("N19_ancestor_write_unchecked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if ! { [ -d "$a" ] && [ -x "$a" ]; }; then', "ancestor not required to be writable"),
    ("N20_ancestor_search_unchecked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if ! { [ -d "$a" ] && [ -w "$a" ]; }; then', "ancestor not required to be searchable"),
    ("N21_getent_by_name", SH, 'getent passwd "$(id -u)"', 'getent passwd "$(id -un)"', "passwd entry looked up by name"),
    ("N22_pw_field5", SH, 'cut -d: -f6', 'cut -d: -f5', "gecos instead of home"),
    ("N23_mktemp_failure_ignored", SH, '|| { echo "scratch_root: cannot create a directory in $base" >&2; exit 2; }', '|| :', "failed mktemp not an error"),
    ("N24_mkdir_failure_ignored", SH, '|| { echo "scratch_root: cannot create $base" >&2; exit 2; }', '|| :', "failed mkdir of the base not an error"),
    ("N25_skip_reason_text", SH, 'echo "scratch_root: SKIP reason=work_dir_undeclared', 'echo "scratch_root: SKIP reason=other', "SKIP reason text changed"),
    ("N26_repo_from_cwd", SH, 'repo="$(cd "$HERE/../.." && pwd -P)"', 'repo="$(pwd -P)"', "checkout derived from the current directory"),
    ("N27_helixwork_prefix_by_name", SH, '! under "$p" "$repo/.helix/work" &&', '! case "$p" in "$repo/.helix/work"*) true;; *) false;; esac &&', ".helix/work allowed by name prefix (.helix/workx)"),
    ("N28_floor_checked_after_budget_only", SH, 'if [ "$free" -lt "$floor" ]; then echo "scratch_root: free-space floor not met on $base (free $free, floor $floor)" >&2; exit 1; fi', ':', "floor message path removed"),
    ("N30_py_realpath_dropped", PY, 'base = os.path.realpath(p.stdout.strip())', 'base = p.stdout.strip()', "printed base registered unresolved"),
    ("N31_py_empty_output_ok", PY, 'if p.returncode != 0 or not p.stdout.strip():', 'if p.returncode != 0:', "rc 0 with empty output accepted"),
    ("N32_py_made_not_forgotten", PY, '        _made.remove(r)', '        pass', "remove() does not forget the path"),
    ("N33_py_rm_unresolved", PY, '    r = os.path.realpath(path)\n    if os.path.islink(path)', '    r = path\n    if os.path.islink(path)', "removal judged on the unresolved spelling"),
    ("N34_py_base_chmod_dropped", PY, '        os.chmod(r, 0o700)  # the base itself', '        pass  # the base itself', "base made accessible before the walk"),
    ("N35_py_chmod_000", PY, 'os.chmod(p, 0o700)', 'os.chmod(p, 0o000)', "subdirectories left unreadable"),
    ("N36_py_walk_follows_links", PY, 'for dp, dn, _ in os.walk(r):', 'for dp, dn, _ in os.walk(r, followlinks=True):', "walk follows symlinks"),
    ("N37_py_rmtree_raises", PY, 'shutil.rmtree(r, ignore_errors=True)', 'shutil.rmtree(r)', "cleanup raises on a failing removal"),
    ("N38_py_signal_code", PY, 'os._exit(128 + n)', 'os._exit(n)', "signal exit code"),
    ("N39_py_hup_dropped", PY, 'for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):', 'for s in (signal.SIGTERM, signal.SIGINT):', "SIGHUP not handled"),
    ("N40_py_rindex", PY, 's.rindex(")")', 's.index(")")', "stat parsed from the first ')'"),
    ("N41_py_ppid_field", PY, 'ppid = int(rest[1])', 'ppid = int(rest[2])', "process group read as the parent"),
    ("N42_py_float_need", PY, 'str(int(need_bytes))', 'str(need_bytes)', "NEED_BYTES passed without int()"),
    ("N43_py_args_swapped", PY, '*args, prefix, str(int(need_bytes))]', '*args, str(int(need_bytes)), prefix]', "PREFIX and NEED_BYTES swapped"),
    ("N44_py_no_capture", PY, 'capture_output=True, text=True)', 'text=True)', "library output not captured"),
    ("N45_py_blind_to_stdout", PY, 'print("BLIND " + str(e), file=sys.stderr)', 'print("BLIND " + str(e), file=sys.stdout)', "BLIND reported on stdout"),
    ("N47_py_owner_guard_dropped", PY, '    if _owner != os.getpid():  # a forked child inherits', '    if False:  # a forked child inherits', "forked child cleans the parent's bases (R5-14)"),
    ("N48_py_owner_reset_dropped", PY, '            del _made[:]  # forked child', '            pass  # forked child', "forked child keeps the parent's list (R5-14)"),
    ("N49_py_owner_always_first", PY, '        first = _owner is None\n', '        first = True\n', "handlers registered again in a forked child"),
    ("N50_py_sigterm_wait_only_if_pids", PY, 'if sig == signal.SIGTERM and pids:', 'if sig == signal.SIGTERM:', "grace wait also without pids"),
    ("N51_py_k_gt_0", PY, 'if k > 1 and k != os.getpid()', 'if k > 0 and k != os.getpid()', "pid 1 may be listed"),
    # --- callers (tests/agents/pi/test_pi_live_matrix_logic.sh), R5-7
    ("C1_caller_dir_check_dropped", CAL, '[ -d "$own" ] || {', '[ -n "$own" ] || {', "caller accepts a missing directory"),
    ("C2_caller_refusal_exit0", CAL, "refusing\" >&2; exit 2; }", "refusing\" >&2; exit 0; }", "caller refuses an empty path with exit 0"),
    ("C3_caller_rc_passthrough", CAL, '[ "$rc" = 0 ] || exit "$rc"', '[ "$rc" = 0 ] || exit 1', "caller maps every library code to 1"),
    ("C4_caller_skip_dropped", CAL, '[ "$rc" = 77 ] && {', '[ "$rc" = 78 ] && {', "caller does not treat 77 as SKIP"),
    ("C5_caller_cleanup_any_dir", CAL, '*/pi_logic_tmp.*) rm -rf', '*) rm -rf', "caller removes a directory whose name does not carry its prefix"),
    ("C6_caller_tmpdir_not_passed", CAL, 'TMPDIR="$own" python3', 'python3', "suite not run in the library's directory"),
    ("C7_caller_cleanup_dropped", CAL, 'trap cleanup EXIT', ':', "directory not removed at exit"),
    ("S1_skip_always", SH, '[ "$skip_undeclared" = 1 ] && [ "${#roots[@]}" = 0 ]', '[ "${#roots[@]}" = 0 ]', "SKIP even when not asked"),
    ("S2_skip_when_declared", SH, '[ "$skip_undeclared" = 1 ] && [ "${#roots[@]}" = 0 ]', '[ "$skip_undeclared" = 1 ]', "SKIP although a location was declared (and refused)"),
    ("S3_flag_ignored", SH, '--skip-undeclared) skip_undeclared=1; shift;;', '--skip-undeclared) skip_undeclared=0; shift;;', "flag parsed and ignored"),
    ("S4_skip_class_missing", PY, 'ScratchSkip if p.returncode == 77 else ScratchBlind', 'ScratchBlind', "exit 77 not mapped to the skip class"),
    ("S5_skip_exit_code", PY, '        sys.exit(77)', '        sys.exit(0)', "SKIP exits 0 (a pass)"),
    ("S6_base_flag_dropped", PY, 'return _make(["--skip-undeclared"] if skip_undeclared else [], prefix, need_bytes)', 'return _make([], prefix, need_bytes)', "flag not passed in scratch mode"),
    ("S7_copy_flag_dropped", PY, '["--copy"] + (["--skip-undeclared"] if skip_undeclared else [])', '["--copy"]', "flag not passed in copy mode"),
    # --- derived for the whole decision surface (R4-1, class enumeration)
    ("D1_sigkill_pass_removed", PY, 'for sig in (signal.SIGTERM, signal.SIGKILL):', 'for sig in (signal.SIGTERM,):', "no SIGKILL pass"),
    ("D2_sigterm_pass_removed", PY, 'for sig in (signal.SIGTERM, signal.SIGKILL):', 'for sig in (signal.SIGKILL,):', "no SIGTERM pass (no grace at all)"),
    ("D3_self_not_excluded", PY, 'if k > 1 and k != os.getpid() and k not in out:', 'if k > 1 and k not in out:', "own pid not excluded from the walk"),
    ("D4_repo_declared_root_allowed", SH, 'under "$p" "$repo" && ! under "$p" "$repo/.helix/work" &&', 'false &&', "declared root inside the checkout accepted (R4-3)"),
    ("D5_helixwork_area_overbroad", SH, '! under "$p" "$repo/.helix/work" &&', '! under "$p" "$repo/.helix" &&', "the whole .helix directory allowed for a declared root inside the checkout"),
    ("D6_unwritable_not_checked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if false; then', "unwritable root not detected (R4-5)"),
    ("D7_writable_check_exit1", SH, 'is not a writable directory)" >&2; exit 2', 'is not a writable directory)" >&2; exit 1', "unwritable root reported as refused"),
    ("D8_floor_boundary", SH, 'if [ "$free" -lt "$floor" ]; then', 'if [ "$free" -le "$floor" ]; then', "free == floor refused"),
    ("D9_file_blank_line", SH, "sed -n '1{/^[[:space:]]*$/d;p;q}'", "sed -n '1{p;q}'", "blank or blanks-only first line of HELIX_WORK_DIR_FILE taken as a declaration (R5-9)"),
    ("D10_vols_before_file", SH, 'if [ -n "${HELIX_WORK_DIR_FILE:-}" ] && [ -r "$HELIX_WORK_DIR_FILE" ]; then', 'if false; then', "HELIX_WORK_DIR_FILE ignored"),
    ("D11_workdir_ignored", SH, '[ -n "${HELIX_WORK_DIR:-}" ] && roots+=("$HELIX_WORK_DIR")', ':', "HELIX_WORK_DIR ignored"),
    ("D12_floor_rc_ignored", SH, '[ "$frc" = 0 ] || {', '[ "$frc" = 99 ] || {', "unusable floor not refused"),
    ("D13_empty_need_accepted", SH, 'case "$need" in ""|*[!0-9]*)', 'case "$need" in *[!0-9]*)', "empty budget accepted"),
    ("D14_slash_prefix_accepted", SH, 'case "$prefix" in ""|*/*)', 'case "$prefix" in "")', "prefix with a slash accepted"),
    ("D15_exact_root_accepted", SH, '  case "$1/" in "$2"/*|"$2/") return 0;; esac; return 1; }', '  case "$1/" in "$2"/*) return 0;; esac; return 1; }',
     "second pattern of under() dropped (equivalent: \"$1/\" equals \"$2/\" only when \"$2\"/* matches it, the star matches the empty string)"),
    ("D16_copy_message_only", SH, '[ "$mode" = scratch ] && why=', '[ "$mode" = scratch ] || why=', "message text only (the copy-mode reason must not blame TMPDIR; asserted by the --copy undeclared case)"),
]


# Mutants judged equivalent by reading (reason required). A survivor that is not listed here fails the run.
EQUIV = {
    # Every entry was checked by running the mutant against both test files (it survives) and by the probe named in the reason.
    "A_sh_ret1->0_5c02b1": "sr_validate is only called with a non-empty argument (TMPDIR or `${TMPDIR:-/tmp}`, or the realpath of a non-empty root + sub) and `realpath -m` fails only for an empty argument (probe: a 5303-byte path succeeds), so the branch is unreachable",
    "D3_self_not_excluded": "a process is never its own descendant: the walk starts at the children of the root pid and a pid is listed once, so the own pid never reaches the test",
    "D15_exact_root_accepted": '"$1/" equals "$2/" only when "$1" equals "$2", and then "$2"/* matches "$2/" already (the star matches the empty string), so the second pattern is redundant',
    "V1b_checkout_declared_unresolved": "the loop resolves each declared candidate (`c=$(realpath -m ...)`) BEFORE sr_validate, so `$r` and `$p` are the same string for a declared root; the R5-1 mutant is not reachable on this line (the undeclared line is V1, killed; the resolved-candidate cases are killed by N16)",
    "N17_ancestor_stop_dropped": "`/` always exists, so `[ ! -e \"$a\" ]` is false there and the walk ends without the second condition",
    "N50_py_sigterm_wait_only_if_pids": "with an empty list the wait loop tests `_descendants()` once, finds it empty and ends at once: the same result without the guard",
    "N51_py_k_gt_0": "pid 1 can be listed only as a child of a pid already in the todo list; init's parent is 0 and the walk starts at this process's own pid (above 1), so pid 1 is never reachable",
}


def auto_mutants():
    """Mechanical single-point mutants of every decision point: each exit/return code, each comparison, each `|| exit`.
    Returned as (id, file, None, (lineno, newline), why); the line number is 1-based."""
    import re
    out = []
    for f, rules in ((SH, [(r"\bexit 2\b", "exit 1", "exit2->1"), (r"\bexit 1\b", "exit 2", "exit1->2"), (r"\bexit 2\b", "exit 0", "exit2->0"),
                           (r"\breturn 1\b", "return 0", "ret1->0"), (r"-lt\b", "-le", "lt->le"), (r"-gt\b", "-ge", "gt->ge"),
                           (r"\|\| exit 2", "|| true", "orexit->true"), (r"\|\| \{ echo", "|| : ; { echo", "orblock-noop")]),
                     (PY, [(r"sys\.exit\(2\)", "sys.exit(1)", "exit2->1"), (r"sys\.exit\(1\)", "sys.exit(2)", "exit1->2"),
                           (r"p\.returncode == 1", "p.returncode == 2", "rc1->2"), (r"p\.returncode != 0", "p.returncode != 1", "rc!=0->!=1")])):
        lines = (LIB / f).read_text().split("\n")
        for i, ln in enumerate(lines, 1):
            if ln.lstrip().startswith("#"):
                continue
            for rx, rep, tag in rules:
                if re.search(rx, ln):
                    new = re.sub(rx, rep, ln, count=1)
                    if new != ln:
                        # the id is stable under line shifts: tag + a short hash of the line text (+ a counter when the same text repeats)
                        import hashlib
                        base = "A_%s_%s_%s" % ("sh" if f == SH else "py", tag, hashlib.sha1(ln.strip().encode()).hexdigest()[:6])
                        n = sum(1 for o in out if o[0].startswith(base))
                        out.append((base + ("" if n == 0 else "_%d" % (n + 1)), f, None, (i, new), "line %d: %s" % (i, ln.strip()[:60])))
    return out


def mutate(src, old, new):
    if old is None:  # line-based auto mutant
        ln, newline = new
        parts = src.split("\n")
        if parts[ln - 1] == newline:
            raise SystemExit("mutation helper: the mutant equals the original (line %d)" % ln)
        parts[ln - 1] = newline
        return "\n".join(parts)
    if src.count(old) != 1:
        raise SystemExit("mutation helper: old text occurs %d times (need exactly 1): %r" % (src.count(old), old[:70]))
    out = src.replace(old, new)
    if out == src:
        raise SystemExit("mutation helper: the mutant equals the original: %r" % old[:70])
    return out


def valid_syntax(path, kind):
    """A mutant that does not parse is not a kill: it is an INVALID mutant and fails the run."""
    if kind == "py":
        import ast
        try:
            ast.parse(pathlib.Path(path).read_text()); return True
        except SyntaxError:
            return False
    return subprocess.run(["bash", "-n", str(path)], capture_output=True).returncode == 0


def run_tests(libdir, env, stop_on_kill=False):
    """Both test files, each in its own session (setsid -w: a process-group signal from a mutant cannot reach this runner).
    With stop_on_kill the second file is skipped once the first one failed (the mutant is already killed)."""
    rc = []
    for cmd in (["setsid", "-w", "bash", str(HERE / "test_scratch_root.sh")], ["setsid", "-w", sys.executable, "-I", str(HERE / "test_scratch_root_py.py")]):
        if stop_on_kill and rc and rc[-1][0] != 0:
            rc.append((-1, ["not run: already killed"])); continue
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=600, env=dict(env, SR_LIB_DIR=str(libdir)))
        rc.append((p.returncode, [l for l in p.stdout.splitlines() if l.startswith("FAIL")][:2]))
    return rc


DOC = HERE.parents[1] / "docs" / "scripts" / "scratch_root.md"


def preflight():
    """Every mutant must apply (its old text occurs exactly once) and parse, BEFORE any test runs: one bad entry must not end a 20-minute run."""
    bad = []
    for mid, f, old, new, why in MUTANTS + auto_mutants():
        src = (CALLER_PATH if f == CAL else LIB / f).read_text()
        try:
            out = mutate(src, old, new)
        except SystemExit as e:
            bad.append("%s: %s" % (mid, e)); continue
        tmp = pathlib.Path(os.environ.get("TMPDIR", "/var/tmp"), "srmut_pre_%d.%s" % (os.getpid(), "py" if f == PY else "sh"))
        tmp.write_text(out)
        try:
            if not valid_syntax(tmp, "py" if f == PY else "sh"):
                bad.append("%s: the mutant does not parse" % mid)
        finally:
            tmp.unlink()
    return bad


def counts():
    allm = MUTANTS + auto_mutants()
    ids = [m[0] for m in allm]
    assert len(ids) == len(set(ids)), "duplicate mutant ids"
    stale = [e for e in EQUIV if e not in ids]
    return len(ids), len(MUTANTS), len(ids) - len(MUTANTS), len(EQUIV), stale


def main(argv):
    if "--list" in argv:
        print("\n".join(m[0] for m in MUTANTS + auto_mutants())); return 0
    if "--count" in argv or "--check-doc" in argv:
        total, hand, auto, eq, stale = counts()
        line = "Mutants: %d (%d hand-written, %d derived mechanically, %d judged equivalent)" % (total, hand, auto, eq)
        print(line)
        if stale:
            print("EQUIV entries that name no mutant: %s" % stale); return 1
        if "--check-doc" in argv:
            ok = line in DOC.read_text()
            print("docs/scripts/scratch_root.md %s the exact line above" % ("holds" if ok else "does NOT hold")); return 0 if ok else 1
        return 0
    bad = preflight()
    if bad:
        print("PREFLIGHT: mutants that do not apply or do not parse:\n  " + "\n  ".join(bad)); return 3
    only = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
    jobs = int(argv[argv.index("--jobs") + 1]) if "--jobs" in argv else 1
    base = scratch_root.make_or_exit("srmut_", 1 << 26)
    fake = pathlib.Path(base, "fakehome"); fake.mkdir()
    env = dict(os.environ, HOME=str(fake), TMPDIR=base)
    try:
        ctl = pathlib.Path(base, "control"); ctl.mkdir()
        for n in (SH, PY, "storage_budget.sh"):
            shutil.copy2(LIB / n, ctl / n)
        res = run_tests(ctl, env)
        print("CONTROL  shell rc=%d  python rc=%d" % (res[0][0], res[1][0]))
        if any(r[0] != 0 for r in res):
            print("BLIND: the unmutated copy fails; mutation results would mean nothing", res); return 2
        surv, invalid, rows = [], [], []

        def one(m):
            mid, f, old, new, why = m
            d = pathlib.Path(base, mid); d.mkdir()
            for n in (SH, PY, "storage_budget.sh"):
                shutil.copy2(LIB / n, d / n)
            extra = {}
            if f == CAL:
                (d / "caller.sh").write_text(mutate(CALLER_PATH.read_text(), old, new)); target, kind = d / "caller.sh", "sh"
                extra = {"SR_PI_WRAPPER": str(target)}
            else:
                (d / f).write_text(mutate((d / f).read_text(), old, new)); target, kind = d / f, ("py" if f == PY else "sh")
            if not valid_syntax(target, kind):
                return mid, "INVALID", why, []
            res = run_tests(d, dict(env, **extra), stop_on_kill=True)
            killed = any(r[0] not in (0, -1) for r in res)
            return mid, ("KILLED" if killed else ("EQUIVALENT" if mid in EQUIV else "SURVIVED")), why, res

        from concurrent.futures import ThreadPoolExecutor
        todo = [m for m in MUTANTS + auto_mutants() if not only or m[0] in only]
        with ThreadPoolExecutor(max_workers=jobs) as ex:
            for mid, verdict, why, res in ex.map(one, todo):
                print("%-10s %s  (%s)%s" % (verdict, mid, why, "  [" + EQUIV[mid] + "]" if verdict == "EQUIVALENT" else ""), flush=True)
                rows.append(verdict)
                if verdict == "SURVIVED":
                    surv.append(mid)
                if verdict == "INVALID":
                    invalid.append(mid)
        print("total=%d killed=%d equivalent=%d survived=%d invalid=%d" % (len(rows), rows.count("KILLED"), rows.count("EQUIVALENT"), len(surv), len(invalid)))
        print("survived=%d %s" % (len(surv), surv))
        return 3 if invalid else (1 if surv else 0)
    finally:
        scratch_root.remove(base)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
