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
    ("P1_signal_handlers_removed", PY, '            signal.signal(s, _on_signal)', '            pass', "signal cleanup"),
    ("P2_atexit_removed", PY, '        atexit.register(_cleanup_all)\n', '', "atexit cleanup"),
    ("P3_ownership_check_removed", PY, ' or r not in _made:', ':', "removal ownership guard"),
    ("P4_children_not_stopped", PY, 'def _cleanup_all():\n    _stop_descendants()\n', 'def _cleanup_all():\n', "descendants stopped"),
    ("P5_blind_mapped_to_1", PY, 'print("BLIND " + str(e), file=sys.stderr)\n        sys.exit(2)', 'print("BLIND " + str(e), file=sys.stderr)\n        sys.exit(1)', "BLIND exit code"),
    ("P6_copy_flag_dropped", PY, 'return _make(["--copy"] + (["--skip-undeclared"] if skip_undeclared else []), prefix, need_bytes)', 'return _make((["--skip-undeclared"] if skip_undeclared else []), prefix, need_bytes)', "copy base"),
    ("P8_symlink_followed", PY, 'if os.path.islink(path) or not os.path.isdir(r)', 'if not os.path.isdir(r)', "removal does not follow links"),
    # --- reviewer-authored mutants of review round 4 (R4-1), adopted verbatim
    ("RM1_pwhome_not_resolved", SH, 'pwh="$(realpath -m -- "$pwh")"\n', ':\n', "passwd home compared unresolved (symlinked home)"),
    ("RM2_tmp_check_unresolved", SH, '  under "$p" /tmp && {', '  under "$r" /tmp && {', "/tmp refusal judged on the unresolved path"),
    ("RM3_getent_fail_open", SH, '[ -n "$pwh" ] || { echo "scratch_root: cannot resolve the passwd home (refusing, conservative default)" >&2; exit 2; }',
     '[ -n "$pwh" ] || pwh=/nonexistent-home', "no passwd entry: fail open"),
    ("RM4_under_prefix_overbroad", SH, 'under() { case "$1/" in "$2"/*|"$2/") return 0;; esac; return 1; }',
     'under() { case "$1/" in "$2"*) return 0;; esac; return 1; }', "prefix match without the slash (over-refusal)"),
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
    ("D3_self_not_excluded", PY, 'if k > 1 and k != os.getpid() and k not in out:', 'if k > 1 and k not in out:', "own pid not excluded from the walk (expected equivalent: a process is never its own descendant)"),
    ("D4_repo_declared_root_allowed", SH, 'under "$p" "$repo" && ! under "$p" "$repo/.helix/work" &&', 'false &&', "declared root inside the checkout accepted (R4-3)"),
    ("D5_helixwork_area_overbroad", SH, '! under "$p" "$repo/.helix/work" &&', '! under "$p" "$repo/.helix" &&', "the whole .helix directory allowed for a declared root inside the checkout"),
    ("D6_unwritable_not_checked", SH, 'if ! { [ -d "$a" ] && [ -w "$a" ] && [ -x "$a" ]; }; then', 'if false; then', "unwritable root not detected (R4-5)"),
    ("D7_writable_check_exit1", SH, 'is not a writable directory)" >&2; exit 2', 'is not a writable directory)" >&2; exit 1', "unwritable root reported as refused"),
    ("D8_floor_boundary", SH, 'if [ "$free" -lt "$floor" ]; then', 'if [ "$free" -le "$floor" ]; then', "free == floor refused"),
    ("D9_file_blank_line", SH, "sed -n '1{/^[[:space:]]*$/d;p;q}'", "sed -n '1{p;q}'", "blank first line of HELIX_WORK_DIR_FILE taken as a declaration (expected equivalent: the empty value is skipped by -n test)"),
    ("D10_vols_before_file", SH, 'if [ -n "${HELIX_WORK_DIR_FILE:-}" ] && [ -r "$HELIX_WORK_DIR_FILE" ]; then', 'if false; then', "HELIX_WORK_DIR_FILE ignored"),
    ("D11_workdir_ignored", SH, '[ -n "${HELIX_WORK_DIR:-}" ] && roots+=("$HELIX_WORK_DIR")', ':', "HELIX_WORK_DIR ignored"),
    ("D12_floor_rc_ignored", SH, '[ "$frc" = 0 ] || {', '[ "$frc" = 99 ] || {', "unusable floor not refused"),
    ("D13_empty_need_accepted", SH, 'case "$need" in ""|*[!0-9]*)', 'case "$need" in *[!0-9]*)', "empty budget accepted"),
    ("D14_slash_prefix_accepted", SH, 'case "$prefix" in ""|*/*)', 'case "$prefix" in "")', "prefix with a slash accepted"),
    ("D15_exact_root_accepted", SH, 'under() { case "$1/" in "$2"/*|"$2/") return 0;; esac; return 1; }', 'under() { case "$1/" in "$2"/*) return 0;; esac; return 1; }',
     "the root itself not recognised (expected equivalent: p/ always matches p/* except for the root itself; killed by the exact-root cases)"),
    ("D16_copy_message_only", SH, '[ "$mode" = scratch ] && why=', '[ "$mode" = scratch ] || why=', "message text only (expected survivor-equivalent unless the message is asserted)"),
]


# Mutants judged equivalent by reading (reason required). A survivor that is not listed here fails the run.
EQUIV = {
    "A_sh_orexit->true_3e595b": "a sourcing failure leaves storage_floor_bytes undefined; the next step gets rc 127 and exits 2 (the exit-code mutants of the same line are killed by the missing-file case)",
    "A_sh_exit2->1_b7e038": "the nearest existing ancestor was checked writable just before; mkdir fails only by a race (and mktemp then fails too)",
    "A_sh_exit2->0_b7e038": "same as A_sh_exit2->1_b7e038",
    "A_sh_orexit->true_b7e038": "same as A_sh_exit2->1_b7e038",
    "A_sh_ret1->0_5c02b1": "a failed realpath leaves p empty; every later path (TMPDIR candidate, declared root) then ends with an empty base, which exits 2",
    "D3_self_not_excluded": "a process is never its own descendant, so the pid is never listed",
    "D9_file_blank_line": "sed 'd' on a blank first line prints nothing; the printed empty line is skipped by the -n test",
    "D15_exact_root_accepted": '"$1/" of the root itself matches "$2"/* (the star matches empty), so the second pattern is redundant',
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


def main(argv):
    if "--list" in argv:
        print("\n".join(m[0] for m in MUTANTS + auto_mutants())); return 0
    only = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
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
        surv = []
        for mid, f, old, new, why in MUTANTS + auto_mutants():
            if only and mid not in only:
                continue
            d = pathlib.Path(base, mid); d.mkdir()
            for n in (SH, PY, "storage_budget.sh"):
                shutil.copy2(LIB / n, d / n)
            (d / f).write_text(mutate((d / f).read_text(), old, new))
            res = run_tests(d, env, stop_on_kill=True)
            killed = any(r[0] not in (0, -1) for r in res)
            verdict = "KILLED" if killed else ("EQUIVALENT" if mid in EQUIV else "SURVIVED")
            print("%-10s %s  (%s)%s" % (verdict, mid, why, "  [" + EQUIV[mid] + "]" if verdict == "EQUIVALENT" else ""), flush=True)
            if verdict == "SURVIVED":
                surv.append(mid)
        print("survived=%d %s" % (len(surv), surv))
        return 1 if surv else 0
    finally:
        scratch_root.remove(base)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
