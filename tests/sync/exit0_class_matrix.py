#!/usr/bin/env python3
"""tests/sync/exit0_class_matrix.py -- the CLASS instrument of CON-537 S2b "a correct write reported failed" (WH-1, WH-1R) and its
mirror "a broken write reported done". Every shape is a real git write (checkout and fast-forward merge, racy and aged leaves)
through write_settled; a shape is OK when the verdict equals what the shape's ground truth wants. Shapes cover every way the
WRITE ITSELF creates or removes a parent of a path it changes, in or out of a sparse checkout (class check of WH-1R).
Controls: (1) CONTROL_BROKEN_* are writes that really leave something old (git exits 0 or the leftover is put back) and MUST read
not done; one that reads done means the instrument is blind. (2) Two control needles, one per direction: the same matrix against an
engine copy with the removal mapping disabled MUST report mismatches (it cannot otherwise see a correct write reported failed), and
against an engine copy whose table always says done MUST report blind controls and a mismatch (it cannot otherwise see a broken
write reported done). The shapes include the WH-1R2 members (a file the write turns into a directory with a missing pre-write chain)
and the reviewer's extension shapes of round 2 (depth 3-4, cone mode, rename within a directory, a symlink added in the cone,
untracked content keeping the parent).
Usage: python3 -I tests/sync/exit0_class_matrix.py [--no-needle]     exit 0 = all OK, 1 = a mismatch or a blind control.
Classification: universal (section 11.4.17)."""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_exit0_s2b as T  # noqa: E402  (loads the engine named by SYNC_ENGINE_PY, else the repository's)

git, two_commits, sparse_on, drive_op, put, E = T.git, T.two_commits, T.sparse_on, T.drive_op, T.put, T.E
SCEN = {}


def sc(name, want=True, racy_want=None):
    """want: the ground truth (the write is correct, so done). racy_want: a DOCUMENTED limit (WH-2, manual rev 19): a racy
    file-to-directory replacement is reported failed in the safe direction on main and here; stated per shape, never silent."""
    def w(f):
        SCEN[name] = (f, want, racy_want)
        return f
    return w


def sp(d, pat="/*\n!/sp/\n"):
    sparse_on(d, pat)
    git(d, "read-tree", "-mu", "HEAD")


@sc("nonsparse_userdeleted_dir_target_removes")
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/x.txt": None})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("nonsparse_userdeleted_dir_target_removes_sibling_kept")
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "a/y.txt": b"2\n", "k.txt": b"k\n"}, {"a/x.txt": None})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R_nonsparse_userdeleted_dir_target_removes_and_adds_in_it")
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/y.txt": b"2\n"})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R_nonsparse_userdeleted_dir_target_removes_two_adds_one")
def _():
    d, c1, c2 = two_commits({"a/b/x.txt": b"1\n", "a/b/z.txt": b"3\n", "k.txt": b"k\n"}, {"a/b/x.txt": None, "a/b/z.txt": None, "a/b/y.txt": b"2\n"})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R_nonsparse_userdeleted_dir_target_removes_nested_adds_shallower")
def _():
    d, c1, c2 = two_commits({"a/b/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/b/x.txt": None, "a/y.txt": b"2\n"})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R_nonsparse_userdeleted_dir_target_removes_and_adds_exec_and_link")
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/y.sh": (b"x\n", 0o755), "a/l": (b"k.txt",)})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R_sparse_noncone_remove_and_add_in_cone")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/keep.txt": b"keep\n"})
    sp(d, "/*\n!/sp/\n/sp/keep.txt\n")
    return d, c2


@sc("WH1R_sparse_noncone_remove_two_add_one_in_cone")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "sp/b.txt": b"b\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/b.txt": None, "sp/keep.txt": b"keep\n"})
    sp(d, "/*\n!/sp/\n/sp/keep.txt\n")
    return d, c2


@sc("WH1R_sparse_noncone_remove_nested_add_in_cone_deeper")
def _():
    d, c1, c2 = two_commits({"sp/d/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/d/a.txt": None, "sp/d/keep.txt": b"keep\n"})
    sp(d, "/*\n!/sp/\n/sp/d/keep.txt\n")
    return d, c2


@sc("WH1R_sparse_noncone_remove_and_modify_in_cone")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "sp/keep.txt": b"k1\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/keep.txt": b"k2\n"})
    sp(d, "/*\n!/sp/\n/sp/keep.txt\n")
    return d, c2


@sc("WH1R2_sparse_noncone_file_turned_into_dir_with_in_cone_child")
def _():
    d, c1, c2 = two_commits({"sp/x.txt": b"x\n", "k.txt": b"k\n"}, {"sp/x.txt": None, "sp/x.txt/in.txt": b"i\n"})
    sp(d, "/*\n!/sp/\n/sp/x.txt/in.txt\n")
    return d, c2


@sc("WH1R2_sparse_noncone_file_turned_into_dir_deeper_child")
def _():
    d, c1, c2 = two_commits({"sp/d/x.txt": b"x\n", "k.txt": b"k\n"}, {"sp/d/x.txt": None, "sp/d/x.txt/e/f/in.txt": b"i\n"})
    sp(d, "/*\n!/sp/\n/sp/d/x.txt/e/f/in.txt\n")
    return d, c2


@sc("WH1R2_sparse_noncone_file_turned_into_dir_and_sibling_added_in_cone")
def _():
    d, c1, c2 = two_commits({"sp/x.txt": b"x\n", "k.txt": b"k\n"}, {"sp/x.txt": None, "sp/x.txt/in.txt": b"i\n", "sp/keep.txt": b"keep\n"})
    sp(d, "/*\n!/sp/\n/sp/x.txt/in.txt\n/sp/keep.txt\n")
    return d, c2


@sc("WH1R2_nonsparse_userdeleted_dir_file_turned_into_dir")
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"x\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/x.txt/in.txt": b"i\n"})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R2_nonsparse_userdeleted_nested_depth4_file_turned_into_dir")
def _():
    d, c1, c2 = two_commits({"a/b/c/d/x.txt": b"x\n", "k.txt": b"k\n"}, {"a/b/c/d/x.txt": None, "a/b/c/d/x.txt/in.txt": b"i\n"})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R_nonsparse_userdeleted_depth4_remove_and_add_sibling")
def _():
    d, c1, c2 = two_commits({"a/b/c/d/x.txt": b"x\n", "k.txt": b"k\n"}, {"a/b/c/d/x.txt": None, "a/b/c/d/y.txt": b"y\n"})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R_sparse_noncone_depth3_remove_and_add_in_cone")
def _():
    d, c1, c2 = two_commits({"sp/d1/d2/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/d1/d2/a.txt": None, "sp/d1/d2/keep.txt": b"keep\n"})
    sp(d, "/*\n!/sp/\n/sp/d1/d2/keep.txt\n")
    return d, c2


@sc("WH1R_sparse_noncone_rename_within_directory_to_in_cone")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/b.txt": b"a\n"})
    sp(d, "/*\n!/sp/\n/sp/b.txt\n")
    return d, c2


@sc("WH1R_sparse_noncone_remove_and_add_symlink_in_cone")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/l": (b"k.txt",)})
    sp(d, "/*\n!/sp/\n/sp/l\n")
    return d, c2


@sc("WH1R_sparse_cone_mode_remove_out_of_cone_and_add_in_cone_child")
def _():
    d, c1, c2 = two_commits({"sp/other/x.txt": b"x\n", "k.txt": b"k\n"}, {"sp/other/x.txt": None, "sp/inner/y.txt": b"y\n"})
    git(d, "sparse-checkout", "set", "--cone", "sp/inner")
    return d, c2


@sc("WH1R_nonsparse_userdeleted_rename_within_directory")
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"x\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/z.txt": b"x\n"})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


@sc("WH1R_nonsparse_untracked_sibling_keeps_the_parent_remove_and_add")
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"x\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/y.txt": b"y\n"})
    os.remove(os.path.join(d, "a", "x.txt"))
    put(d, "a/u.txt", b"untracked\n")
    return d, c2


@sc("sparse_noncone_remove")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "sp/b.txt": b"b\n", "k.txt": b"k\n"}, {"sp/a.txt": None})
    sp(d)
    return d, c2


@sc("sparse_noncone_remove_all_below")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "sp/b.txt": b"b\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/b.txt": None})
    sp(d)
    return d, c2


@sc("sparse_noncone_remove_and_add_other_out_of_cone")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/n.txt": b"n\n"})
    sp(d)
    return d, c2


@sc("sparse_cone_mode_remove")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "sp/b.txt": b"b\n", "k.txt": b"k\n"}, {"sp/a.txt": None})
    git(d, "sparse-checkout", "set", "--cone", "other")
    return d, c2


@sc("sparse_cone_mode_remove_and_add_in_cone")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "other/n.txt": b"n\n"})
    git(d, "sparse-checkout", "set", "--cone", "other")
    return d, c2


@sc("sparse_remove_dir_replaced_by_file")
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp": b"now a file\n"})
    sp(d)
    return d, c2


@sc("nonsparse_dir_replaced_by_file_parent_removed_by_write")
def _():
    d, c1, c2 = two_commits({"d/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/x.txt": None, "d": b"now a file\n"})
    return d, c2


@sc("nonsparse_dir_replaced_by_symlink_parent_removed_by_write")
def _():
    d, c1, c2 = two_commits({"d/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/x.txt": None, "d": (b"k.txt",)})
    return d, c2


@sc("nonsparse_all_files_removed_parent_removed_by_write")
def _():
    d, c1, c2 = two_commits({"d/e/x.txt": b"x\n", "k.txt": b"k\n"}, {"d/e/x.txt": None})
    return d, c2


@sc("nonsparse_file_replaced_by_dir_parent_created_by_write", racy_want=False)
def _():
    d, c1, c2 = two_commits({"a": b"was a file\n", "k.txt": b"k\n"}, {"a": None, "a/x.txt": b"x\n"})
    return d, c2


@sc("nonsparse_file_replaced_by_dir_and_sibling_parent_created_by_write", racy_want=False)
def _():
    d, c1, c2 = two_commits({"a": b"was a file\n", "b/y.txt": b"y\n", "k.txt": b"k\n"}, {"a": None, "a/x.txt": b"x\n", "b/y.txt": None})
    return d, c2


@sc("nonsparse_add_in_new_dir_parent_created_by_write")
def _():
    d, c1, c2 = two_commits({"k.txt": b"k\n"}, {"n/m/x.txt": b"x\n"})
    return d, c2


@sc("sparse_symlink_remove")
def _():
    d, c1, c2 = two_commits({"sp/l": (b"k.txt",), "k.txt": b"k\n"}, {"sp/l": None})
    sp(d)
    return d, c2


@sc("sparse_gitlink_remove")
def _():
    d = T.new_repo()
    put(d, "k.txt", b"k\n")
    T.commit(d, "c0")
    h = git(d, "rev-parse", "HEAD").stdout.decode().strip()
    git(d, "update-index", "--add", "--cacheinfo", "160000,%s,sp/g" % h)
    git(d, "commit", "-q", "-m", "c1")
    c1 = T.sha_of(d)
    git(d, "rm", "-q", "--cached", "sp/g")
    git(d, "commit", "-q", "-m", "c2")
    c2 = T.sha_of(d)
    git(d, "checkout", "-q", "--detach", c1)
    sp(d)
    return d, c2


@sc("plain_modify")
def _():
    d, c1, c2 = two_commits({"a.txt": b"1\n", "k.txt": b"k\n"}, {"a.txt": b"2\n"})
    return d, c2


# ---- controls: a broken write must NOT read done (want=False). Each leaves something old that the write had to change.
def _ro_write(d, c2, r, repo, pre_index, head0, tags, snap, op, ro_dirs):
    for rd in ro_dirs:
        os.chmod(os.path.join(d, rd), 0o555)
    if op == "merge":
        git(d, "checkout", "-q", "-B", "ffb", head0)
        p = git(d, "merge", "--quiet", "--ff-only", c2, check=False)
    else:
        p = git(d, "checkout", "--quiet", "--detach", c2, check=False)
    for rd in ro_dirs:
        os.chmod(os.path.join(d, rd), 0o755)
    return p


CONTROLS = {}


def ctl(name, ro):
    def w(f):
        CONTROLS[name] = (f, ro)
        return f
    return w


@ctl("CONTROL_BROKEN_modify_old_content_left", ["a"])
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/x.txt": b"2\n"})
    return d, c2


@ctl("CONTROL_BROKEN_removal_old_file_left", ["a"])
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "a/y.txt": b"2\n", "k.txt": b"k\n"}, {"a/x.txt": None})
    return d, c2


@ctl("CONTROL_BROKEN_removal_left_while_other_parent_created", ["ro"])
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "ro/f.txt": b"f\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/y.txt": b"2\n", "ro/f.txt": None})
    shutil.rmtree(os.path.join(d, "a"))  # the write creates a/ again (WH-1R shape) AND must unlink ro/f.txt, which it cannot
    return d, c2


@ctl("CONTROL_BROKEN_removal_left_while_sparse_parent_created", ["ro"])
def _():
    d, c1, c2 = two_commits({"sp/a.txt": b"a\n", "ro/f.txt": b"f\n", "k.txt": b"k\n"}, {"sp/a.txt": None, "sp/keep.txt": b"keep\n", "ro/f.txt": None})
    sp(d, "/*\n!/sp/\n/sp/keep.txt\n")
    return d, c2


@ctl("CONTROL_BROKEN_add_missing_in_created_parent_then_deleted", [])
def _():
    d, c1, c2 = two_commits({"a/x.txt": b"1\n", "k.txt": b"k\n"}, {"a/x.txt": None, "a/y.txt": b"2\n"})
    shutil.rmtree(os.path.join(d, "a"))
    return d, c2


def run_shape(name, f, want, op, age):
    d, c2 = f()
    ok, t = drive_op(d, c2, op, age)
    return ok, t


def run_control(name, f, ro, op, age):
    d, c2 = f()
    r, repo, pre_index, head0, tags, snap = T.pre_facts(d, c2, age)
    p = _ro_write(d, c2, r, repo, pre_index, head0, tags, snap, op, ro)
    if name.endswith("then_deleted"):  # the write was correct, then the added file is removed again: not done
        os.remove(os.path.join(d, "a", "y.txt"))
        p = git(d, "status", "--short", check=False)
    res = E.GitResult(True, 0, "", "", None)
    back = r.run(d, E.CHANGED_ARGS, ok=(0,), final=True)
    recs, _clean = E.changed_tracked_records(back.out)
    ok = E.write_settled(r, repo, "merge" if op == "merge" else "checkout", c2, res, pre_index, None, snap, tags, head0) \
        if (p.returncode == 0 or name.endswith("then_deleted")) else False  # a git that exited non-zero is settled by the failure path, not exit 0
    t = E.exit_zero_table_verdict(r, repo, c2, recs, pre_index, snap, tags, head0) if p.returncode == 0 or name.endswith("then_deleted") else {"verdict": "git-exit-%d" % p.returncode}
    return ok, t, p.returncode


def main():
    bad, blind, n = [], [], 0
    for name, (f, want0, racy_want) in SCEN.items():
        for op in ("checkout", "merge"):
            for age in ("racy", "aged"):
                n += 1
                want = racy_want if (age == "racy" and racy_want is not None) else want0
                try:
                    ok, t = run_shape(name, f, want, op, age)
                except Exception as e:  # noqa: BLE001
                    ok, t = None, repr(e)
                good = ok == want
                print("%-72s %-8s %-5s done=%s want=%s %s %s" % (name, op, age, ok, want, "OK" if good else "MISMATCH", "" if good else t), flush=True)
                if not good:
                    bad.append((name, op, age))
    for name, (f, ro) in CONTROLS.items():
        for op in ("checkout", "merge"):
            for age in ("racy", "aged"):
                n += 1
                try:
                    ok, t, rc = run_control(name, f, ro, op, age)
                except Exception as e:  # noqa: BLE001
                    ok, t, rc = None, repr(e), None
                good = ok is False
                print("%-72s %-8s %-5s done=%s want=False %s git_rc=%s %s" % (name, op, age, ok, "OK" if good else "BLIND-CONTROL", rc, t), flush=True)
                if not good:
                    blind.append((name, op, age))
    print("class matrix: %d runs, %d mismatches, %d blind controls" % (n, len(bad), len(blind)))
    return bad, blind


if __name__ == "__main__":
    bad, blind = main()
    if "--no-needle" not in sys.argv and not os.environ.get("CLASS_MATRIX_NEEDLE"):
        src = open(E.__file__).read()
        scratch = T.tempfile.mkdtemp(prefix="cmneedle.")

        def needle(label, mutated, anchor):
            assert src.count(anchor) == 1, "needle anchor missing: " + label
            mp = os.path.join(scratch, "engine_%s.py" % label)
            open(mp, "w").write(src.replace(anchor, mutated))
            p = subprocess.run([sys.executable, "-I", os.path.join(HERE, "exit0_class_matrix.py"), "--no-needle"],
                               env=dict(os.environ, SYNC_ENGINE_PY=mp, CLASS_MATRIX_NEEDLE="1"), capture_output=True, text=True)
            last = [x for x in p.stdout.splitlines() if x.startswith("class matrix:")]
            print("needle (%s): %s" % (label, last[0] if last else "NO OUTPUT"))
            nums = [int(x) for x in last[0].replace(",", " ").split() if x.isdigit()] if last else [0, 0, 0]
            return nums  # runs, mismatches, blind controls

        # (1) the removal mapping disabled: the removal shapes MUST mismatch (the instrument sees a missing mapping)
        n1 = needle("removal_mapping_disabled", "elif False:",
                    'elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] == "missing":')
        if n1[1] == 0:
            print("NEEDLE BLIND: the instrument does not see a missing removal mapping")
            sys.exit(1)
        # (2) the reverse: a table that always says done: the broken-write controls MUST read blind (a live control leaves
        # something old), and a racy shape the engine reports failed on purpose (racy_want False) MUST mismatch
        n2 = needle("always_done", 'def exit_zero_table_verdict(r, repo, target, recs, pre_index, pre_snap, pre_tags, pre_head=None):\n    return {"verdict": "done", "path": None}\n\n\ndef _unused_table_verdict(r, repo, target, recs, pre_index, pre_snap, pre_tags, pre_head=None):',
                    'def exit_zero_table_verdict(r, repo, target, recs, pre_index, pre_snap, pre_tags, pre_head=None):')
        if n2[2] == 0 or n2[1] == 0:
            print("NEEDLE BLIND: the instrument does not see a table that always says done (blind controls %d, mismatches %d)" % (n2[2], n2[1]))
            sys.exit(1)
        shutil.rmtree(scratch)
    sys.exit(1 if (bad or blind) else 0)
