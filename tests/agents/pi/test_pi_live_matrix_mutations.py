#!/usr/bin/env python3
"""Paired §1.1 mutations of tests/agents/pi/fixtures/pi_live_matrix.py, each run through the WHOLE hermetic logic suite.

Nothing is ever written into the checkout this file is run from: a private copy of the repository (a shared clone plus the
uncommitted files) is made under this run's own temp root, so a killed run leaves at most a stray temp directory. Each mutation
is applied to a mutant file written next to the harness IN THAT COPY (same directory depth, so it resolves the copy's repo,
helpers and evidence), the copy's logic suite (minus the git-history case H, which does not read the harness) runs against it
with --failfast, and the mutant file is removed. A mutation is KILLED when a suite case fails, SURVIVED otherwise. Mutations run in a small parallel pool (default 4 workers). UNIT-CLASS: no real pi, no model call.
Each run gets its own private temp root (TMPDIR, prefix pi_mutrun_); anything left in it is reported as leaked by that run,
then the root is removed. A CONTROL run of the unmutated copy goes first: it must pass every case and leak nothing.

Three groups: R* = the reviewer's mutants from the round-1 independent review (adopted verbatim in intent, anchors ported to
the rebuilt harness); A*..G* = the author's earlier mutants (ported); O* = new author mutants of structural round 2 (one per new
mechanism).
usage: test_pi_live_matrix_mutations.py [--only NAME ...] [--workers N] [--list]
Exit: 0 every mutation killed | 1 a mutation survived | 2 the CONTROL run failed or leaked (BLIND), a mutation did not apply
(its anchor text is missing or ambiguous: the list is stale), or the tracked harness changed during the run.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import argparse, concurrent.futures, os, pathlib, secrets, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
H = HERE / "fixtures" / "pi_live_matrix.py"
SUITE = HERE / "test_pi_live_matrix_logic.py"
SKIP_CASES = ["H_no_auth_hash_evidence_in_branch"]
F = "    if False:\n"
# RETIRED (not run, reported): R13 mutated the ':free'/nemotron startup-model rule; that rule cited an untracked plan file and
# was removed (review finding P4, §11.4.215), so there is no code left to mutate. Re-adding it needs a tracked policy.
RETIRED = [("R13_free_model_allowed", "rule removed with finding P4: it cited an untracked plan (§11.4.215)")]
MUTATIONS = [
    # ---- reviewer, round-1 independent review, anchors ported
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
    # ---- author, earlier rounds (ported)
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
    # ---- author, round 3: one per new mechanism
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
]


# the harness refuses a temp root under the passwd home and a sandbox puts a tmpfs over /tmp: scripts/lib/scratch_root.sh decides
# (floor + byte budget, section 12.9); the whole-checkout copy is NOT made there: it goes to the declared work-data location
# (make_copy_base, never TMPDIR, §12.9 rule 3). Both bases are removed at exit and on SIGTERM/SIGINT/SIGHUP
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[3] / "scripts" / "lib"))
sys.dont_write_bytecode = True  # no .pyc inside a checkout under test
import scratch_root
TMP = scratch_root.make_or_exit("pi_mutbase_", 1 << 29, skip_undeclared=True)  # exit 2 = BLIND when no acceptable location exists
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


def git_names(*a):
    """NUL-separated path list from the source checkout; GIT_OPTIONAL_LOCKS=0 keeps git from rewriting its index."""
    r = subprocess.run(["git", "-C", str(REPO), *a], capture_output=True, check=True, env=dict(os.environ, GIT_OPTIONAL_LOCKS="0"))
    return [os.fsdecode(n) for n in r.stdout.split(b"\0") if n]


def make_tree(dst):
    """A private copy of this checkout: shared clone (writes nothing to the source) plus modified, staged and untracked files."""
    subprocess.run(["git", "clone", "-q", "--shared", str(REPO), str(dst)], check=True, capture_output=True)
    for rel in git_names("diff", "--name-only", "-z", "--no-renames", "HEAD") + git_names("ls-files", "-z", "-o", "--exclude-standard"):
        s, d = REPO / rel, dst / rel
        if s.is_symlink() or s.is_file():
            d.parent.mkdir(parents=True, exist_ok=True)
            if d.is_symlink() or d.is_file():
                d.unlink()
            shutil.copy2(s, d, follow_symlinks=False)
        elif not s.exists() and (d.is_symlink() or d.is_file()):
            d.unlink()


def run_one(name, old, new, src, tree):
    """Runs the suite against a copy (mutated unless old is None) inside a private temp root, so every sandbox and fixture the
    run creates lands there. Returns (line, killed, leaked): leaked lists whatever the run left in its root."""
    m = tree / H.parent.relative_to(REPO) / (".mut_%s_%s.py" % (name, secrets.token_hex(3)))
    root = tempfile.mkdtemp(prefix=ROOT_PREFIX, dir=TMP)
    try:
        m.write_text(src if old is None else src.replace(old, new))
        args = [sys.executable, "-I", str(tree / SUITE.relative_to(REPO)), "--harness", str(m), "--failfast"]
        for c in SKIP_CASES:
            args += ["--skip", c]
        r = subprocess.run(args, capture_output=True, text=True, timeout=3600, env=dict(os.environ, TMPDIR=root))
        leaked = sorted(os.listdir(root))
        tail = "  leaked=%s" % leaked if leaked else ""
        fails = [l.split()[1] for l in r.stdout.splitlines() if l.startswith("FAIL ")]
        if r.returncode == 1 and fails:
            return "KILLED    %s  by %s%s" % (name, fails[0], tail), True, leaked
        return "SURVIVED  %s  rc=%s %s%s" % (name, r.returncode, (r.stdout.strip().splitlines() or [""])[-1], tail), False, leaked
    finally:
        if m.exists() and m.name.startswith(".mut_"):
            m.unlink()
        rm_root(root)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", action="append")
    ap.add_argument("--workers", type=int, default=4)
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    if a.list:
        print("\n".join(n for n, _, _ in MUTATIONS)); return 0
    src = H.read_text()
    holder = scratch_root.make_or_exit("pi_mutcopy_", 1 << 30, copy=True, skip_undeclared=True)  # the clone lives in the work-data location
    try:
        tree = pathlib.Path(holder) / "tree"
        make_tree(tree)
        return run_all(a, src, tree)
    finally:
        scratch_root.remove(holder)


def run_all(a, src, tree):
    todo, stale = [], 0
    for name, old, new in MUTATIONS:
        if a.only and name not in a.only:
            continue
        if src.count(old) != 1:
            stale += 1; print("STALE     %s (anchor found %d times)" % (name, src.count(old)), flush=True); continue
        todo.append((name, old, new))
    # control needle (§11.4.273): the UNMUTATED copy must pass every case and leave nothing behind; a suite that fails for any
    # other reason would otherwise report every mutation as KILLED
    line, failed, leaked = run_one("CONTROL_unmutated", None, None, src, tree)
    print("CONTROL   %s" % line, flush=True)
    if failed or leaked or not line.startswith("SURVIVED") or " rc=0 " not in line:
        print("BLIND: the unmutated harness did not pass the suite cleanly; no mutation result is meaningful"); return 2
    killed = survived = leaks = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, a.workers)) as ex:
        for line, ok, leaked in ex.map(lambda t: run_one(*t, src, tree), todo):
            print(line, flush=True)
            killed += ok; survived += not ok; leaks += bool(leaked)
    if H.read_text() != src:
        print("the tracked harness changed during the run"); return 2
    for n_, why in RETIRED:
        print("RETIRED   %s  (%s)" % (n_, why))
    print("mutations=%d killed=%d survived=%d stale=%d retired=%d runs_that_leaked=%d (each run's private temp root was removed)"
          % (killed + survived + stale, killed, survived, stale, len(RETIRED), leaks))
    return 2 if stale else (1 if survived else 0)


if __name__ == "__main__":
    sys.exit(main())
