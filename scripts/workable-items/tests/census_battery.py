#!/usr/bin/env python3
"""Git census battery for the table of id_allocator_places.py (design note alloc_structural_v3, section 7.2).

Adapted from the independent reviewer's instrument (review alloc_v3_design_r1, scripts/census.py) and now part of the suite; the
battery below is DATA that can grow (STEPS). Throwaway repositories only, under the work directory given.

census_battery.py <workdir> <object-format sha1|sha256> <ref-format files|reftable> <out.jsonl>

Runs a battery of real git operations in a throwaway repository under <workdir>, each git process under strace, and after
each step records (1) every path git CREATED in the git directory during the step (transient ones included) and (2) every
file present afterwards, with the object-name carrier forms found in it (hex full / inside a longer run / glued to a letter /
abbreviated / raw binary / as an entry name). The instrument is independent of the tool under review.
"""
import json
import os
import re
import shutil
import subprocess
import sys

W, OF, RF, OUT = sys.argv[1:5] if __name__ == "__main__" else ("", "sha1", "files", os.devnull)
HEXLEN = 40 if OF == "sha1" else 64
TRACE = os.path.join(W, "trace.txt")
R = os.path.join(W, "r")
GD = os.path.join(R, ".git")
BIN = os.path.join(W, "bin")
if W:   # imported (for the instrument controls) it touches nothing
    os.makedirs(BIN, exist_ok=True)
    with open(os.path.join(BIN, "ed.sh"), "w") as fh:
        fh.write("#!/bin/sh\nprintf 'edited message\\n' > \"$1\"\n")
    with open(os.path.join(BIN, "seq_edit.sh"), "w") as fh:
        fh.write("#!/bin/sh\nsed -i '1s/^pick/edit/' \"$1\"\n")
    for f in ("ed.sh", "seq_edit.sh"):
        os.chmod(os.path.join(BIN, f), 0o755)

_date = [1700000000]
BASE_ENV = {
    "PATH": "/usr/bin:/bin", "HOME": os.environ["HOME"], "TMPDIR": os.environ.get("TMPDIR", "/tmp"), "LANG": "C.UTF-8",
    "GIT_CONFIG_NOSYSTEM": "1", "GIT_AUTHOR_NAME": "Rev", "GIT_AUTHOR_EMAIL": "rev@example.invalid",
    "GIT_COMMITTER_NAME": "Rev", "GIT_COMMITTER_EMAIL": "rev@example.invalid", "GIT_EDITOR": os.path.join(BIN, "ed.sh"),
    "GIT_SEQUENCE_EDITOR": "true", "GIT_MERGE_AUTOEDIT": "no", "FILTER_BRANCH_SQUELCH_WARNING": "1",
    "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_GLOBAL": os.devnull,
}
created_this_step: list = []
log = open(OUT, "w")


def emit(rec):
    log.write(json.dumps(rec, sort_keys=True) + "\n")
    log.flush()


def git(*args, cwd=None, check=True, env=None, stdin=None):
    _date[0] += 60
    e = dict(BASE_ENV)
    e["GIT_AUTHOR_DATE"] = e["GIT_COMMITTER_DATE"] = f"{_date[0]} +0000"
    if env:
        e.update(env)
    cmd = ["strace", "-f", "-qq", "-y", "-e",
           "trace=openat,creat,rename,renameat,renameat2,mkdir,mkdirat,link,linkat,symlink,symlinkat",
           "-o", TRACE, "--", "git", *args]
    p = subprocess.run(cmd, cwd=cwd or R, env=e, input=stdin, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    parse_trace(cwd or R)
    if check and p.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} -> {p.returncode}: {p.stderr.decode(errors='replace')[-400:]}")
    return p


_STR = r'"((?:[^"\\]|\\.)*)"'


def _unesc(s):
    return s.encode("latin-1", "backslashreplace").decode("unicode_escape")


def parse_trace(default_cwd):
    cwds = {}
    try:
        lines = open(TRACE, encoding="utf-8", errors="replace").read().splitlines()
    except FileNotFoundError:
        return
    for ln in lines:
        m = re.match(r"(\d+) (\w+)\((.*)\) += (-?\d+)", ln)
        if not m:
            continue
        pid, call, argstr, ret = m.group(1), m.group(2), m.group(3), int(m.group(4))
        mc = re.search(r"AT_FDCWD<([^>]*)>", argstr)
        if mc:
            cwds[pid] = mc.group(1)
        if ret < 0:
            continue
        cwd = cwds.get(pid, default_cwd)
        paths = []
        if call in ("openat", "creat"):
            if call == "openat" and not re.search(r"O_CREAT|O_WRONLY|O_RDWR|O_TRUNC", argstr):
                continue
            mr = re.search(r"= \d+<([^>]*)>", ln)
            if mr:
                paths.append(mr.group(1))
        else:
            strs = [_unesc(s) for s in re.findall(_STR, argstr)]
            # dirfd-decoded paths: fd<path>
            dirs = re.findall(r"(?:^|, )(\d+)<([^>]*)>", argstr)
            if call in ("rename", "link", "symlink"):
                tgt = strs[-1:] if call != "rename" else strs[-1:]
                if call == "rename":
                    tgt = strs[-1:]
                paths += [p if p.startswith("/") else os.path.join(cwd, p) for p in tgt]
            elif call in ("mkdir",):
                paths += [p if p.startswith("/") else os.path.join(cwd, p) for p in strs[:1]]
            else:   # *at variants
                base = dirs[-1][1] if dirs else cwd
                if strs:
                    p = strs[-1]
                    paths.append(p if p.startswith("/") else os.path.join(base, p))
        for p in paths:
            p = os.path.normpath(p)
            if p.startswith(GD + "/") or p == GD:
                created_this_step.append((call, os.path.relpath(p, GD)))


def objects():
    p = subprocess.run(["git", "cat-file", "--batch-all-objects", "--batch-check=%(objectname) %(objecttype)"],
                       cwd=R, env=BASE_ENV, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:   # an empty object list would make every later check pass with zero carriers (11.4.273)
        raise RuntimeError(f"git cat-file --batch-all-objects failed ({p.returncode}): {p.stderr.decode(errors='replace')[:300]}")
    out = {}
    for ln in p.stdout.decode().split("\n"):
        if ln:
            n, t = ln.split()
            out[n] = t
    # objects of the submodule repository too (their names are "other repository" names)
    return out


RUN = re.compile(rb"[0-9A-Fa-f]{7,}")


def carriers(data, objs, objprefix):
    forms = set()
    maxrun = 0
    for m in RUN.finditer(data):
        run = m.group(0).decode().lower()
        n = len(run)
        maxrun = max(maxrun, n)
        s, e = m.start(), m.end()
        before = data[s - 1:s]
        after = data[e:e + 1]
        glued = (before.isalpha() and before.lower() not in b"abcdef") or (after.isalpha() and after.lower() not in b"abcdef")
        if n == HEXLEN and run in objs:
            line_start = s == 0 or data[s - 1:s] == b"\n"
            forms.add(("full_glued" if glued else ("full_first_word" if line_start else "full_other")) + ":" + objs[run])
        elif n > HEXLEN:
            for i in range(0, n - HEXLEN + 1):
                w = run[i:i + HEXLEN]
                if w in objs:
                    forms.add("in_longer_run:" + objs[w])
        elif n < HEXLEN:
            hit = [o for o in objprefix if o.startswith(run)]
            if hit:
                forms.add(("abbrev_glued" if glued else "abbrev") + ":" + objs[hit[0]])
    for o, t in objs.items():
        if bytes.fromhex(o) in data:
            forms.add("binary:" + t)
    return forms, maxrun


def snapshot(step):
    objs = objects()
    objprefix = list(objs)
    seen = set()
    for base, dirs, files in os.walk(GD):
        rel_base = os.path.relpath(base, GD)
        if rel_base == "objects" or rel_base.startswith("objects/") and not rel_base.startswith("objects/info"):
            # the object store: list names only
            for f in files:
                rel = os.path.normpath(os.path.join(rel_base, f))
                seen.add(rel)
                emit({"step": step, "path": rel, "present": True, "forms": [], "store": True})
            continue
        for d in dirs:
            rel = os.path.normpath(os.path.join(rel_base, d))
            ent = []
            for o in objs:
                if o in d.lower():
                    ent.append("entry_name_dir:" + objs[o])
            emit({"step": step, "path": rel + "/", "present": True, "forms": ent, "dir": True})
        for f in files:
            full = os.path.join(base, f)
            rel = os.path.normpath(os.path.join(rel_base, f))
            seen.add(rel)
            forms = set()
            maxrun = 0
            for o in objs:
                if o in f.lower():
                    forms.add("entry_name:" + objs[o])
            try:
                if os.path.islink(full):
                    data = os.fsencode(os.readlink(full))
                    kind = "link"
                else:
                    with open(full, "rb") as fh:
                        data = fh.read(8 << 20)
                    kind = "file"
                fs, maxrun = carriers(data, objs, objprefix)
                forms |= fs
                size = len(data)
            except OSError as e:
                kind, size = "unreadable:" + e.strerror, -1
            emit({"step": step, "path": rel, "present": True, "forms": sorted(forms), "kind": kind, "size": size,
                  "maxrun": maxrun})
    for call, rel in created_this_step:
        emit({"step": step, "path": rel, "created_by": call, "present": os.path.lexists(os.path.join(GD, rel))})
    created_this_step.clear()
    if os.environ.get("CENSUS_SHADOW_OUT"):   # slice 4a: the differential of the two scans on this very state (off in the census run)
        subprocess.run([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "shadow_probe.py"), os.environ["CENSUS_SHADOW_TOOL"], R,
                        os.environ["CENSUS_SHADOW_OUT"], step], env=dict(BASE_ENV, PYTHONDONTWRITEBYTECODE="1"), check=False)


def write(path, text, cwd=None):
    full = os.path.join(cwd or R, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w") as fh:
        fh.write(text)


def step(name, fn):
    try:
        fn()
        emit({"step": name, "status": "ok"})
    except Exception as e:   # record and continue: a failed step is listed, never hidden
        emit({"step": name, "status": "error", "error": str(e)[-600:]})
    snapshot(name)


def s_init():
    git("init", "-q", "-b", "main", f"--object-format={OF}", f"--ref-format={RF}", R, cwd=W)
    # remote / submodule source / bare push target
    for d in ("u", "s"):
        git("init", "-q", "-b", "main", f"--object-format={OF}", f"--ref-format={RF}", os.path.join(W, d), cwd=W)
    git("init", "-q", "--bare", "-b", "main", f"--object-format={OF}", f"--ref-format={RF}", os.path.join(W, "b.git"), cwd=W)


def s_commit():
    for i in range(1, 4):
        write("a.txt", f"a{i}\n")
        write("b.txt", f"b{i}\n")
        write("db.txt", f"CON-{i}\n")
        git("add", "-A")
        git("commit", "-q", "-m", f"c{i}")


def s_tag():
    git("tag", "-a", "v1", "-m", "tag msg")
    git("tag", "light")
    git("tag", "-a", "v2")   # editor -> TAG_EDITMSG


def s_branch_amend():
    git("switch", "-q", "-c", "feature")
    write("f.txt", "f1\n"); git("add", "f.txt"); git("commit", "-q", "-m", "f1")
    git("commit", "-q", "--amend", "-m", "f1b")
    git("switch", "-q", "main")


def s_branch_D():
    git("switch", "-q", "-c", "topic")
    write("t.txt", "t1\n"); git("add", "t.txt"); git("commit", "-q", "-m", "t1")
    git("switch", "-q", "main")
    git("branch", "-q", "-D", "topic")


def s_reset_hard():
    write("a.txt", "a4\n"); git("commit", "-q", "-am", "c4")
    git("reset", "-q", "--hard", "HEAD~1")


def s_merge_clean():
    git("merge", "--no-ff", "feature", "-m", "merge feature")


def s_merge_conflict_rerere():
    git("config", "rerere.enabled", "true")
    git("switch", "-q", "-c", "side", "HEAD~1")
    write("b.txt", "side\n"); git("commit", "-q", "-am", "side b")
    git("switch", "-q", "main")
    write("b.txt", "main\n"); git("commit", "-q", "-am", "main b")
    git("merge", "side", check=False)   # conflict: stop here


def s_merge_resolve():
    write("b.txt", "resolved\n"); git("add", "b.txt"); git("commit", "-q", "--no-edit")


def s_merge_autostash():
    git("switch", "-q", "-c", "side2", "HEAD~1")
    write("b.txt", "side2\n"); git("commit", "-q", "-am", "side2 b")
    git("switch", "-q", "main")
    write("a.txt", "dirty\n")
    git("merge", "--autostash", "side2", check=False)


def s_merge_abort():
    git("merge", "--abort", check=False)
    git("checkout", "-q", "--", ".", check=False)
    git("stash", "list")


def s_cherry_pick_conflict():
    git("cherry-pick", "side2", check=False)


def s_cherry_pick_abort():
    git("cherry-pick", "--abort", check=False)


def s_cherry_pick_seq():
    git("switch", "-q", "-c", "seq", "HEAD~2")
    write("q.txt", "q1\n"); git("add", "q.txt"); git("commit", "-q", "-m", "q1")
    write("b.txt", "seqb\n"); git("commit", "-q", "-am", "q2")
    git("switch", "-q", "main")
    git("cherry-pick", "seq~2..seq", check=False)


def s_revert_conflict():
    git("cherry-pick", "--abort", check=False)
    git("revert", "--no-edit", "HEAD~1", check=False)


def s_rebase_i_edit():
    git("revert", "--abort", check=False)
    git("rebase", "-i", "--update-refs", "HEAD~2", env={"GIT_SEQUENCE_EDITOR": os.path.join(BIN, "seq_edit.sh")},
        check=False)


def s_rebase_conflict():
    git("rebase", "--abort", check=False)
    git("switch", "-q", "seq")
    git("rebase", "main", check=False)


def s_rebase_apply_conflict():
    git("rebase", "--abort", check=False)
    git("rebase", "--apply", "main", check=False)


def s_am_conflict():
    git("rebase", "--abort", check=False)
    git("switch", "-q", "main")
    pdir = os.path.join(W, "patches")
    git("format-patch", "-q", "-1", "seq", "-o", pdir)
    patch = sorted(os.listdir(pdir))[0]
    git("am", os.path.join(pdir, patch), check=False)


def s_stash():
    git("am", "--abort", check=False)
    write("a.txt", "stash1\n"); write("u.txt", "untracked\n")
    git("stash", "push", "-u", "-m", "s1")
    write("a.txt", "stash2\n")
    git("stash", "push", "-m", "s2")
    git("stash", "apply", "stash@{1}", check=False)
    git("checkout", "-q", "--", ".", check=False)
    git("clean", "-fdq", check=False)


def s_notes():
    git("notes", "add", "-m", "n1", "HEAD")
    git("notes", "--ref=other", "add", "-m", "n2", "HEAD")
    git("notes", "edit", "HEAD")   # editor -> NOTES_EDITMSG
    git("notes", "merge", "other", check=False)


def s_notes_abort():
    git("notes", "merge", "--abort", check=False)


def s_describe():
    git("describe", "--long", "--abbrev=40", "--tags", check=False)


def s_edit_description():
    git("branch", "--edit-description", "main")


def s_squash():
    git("switch", "-q", "-c", "sq", "HEAD~1")
    write("z.txt", "z\n"); git("add", "z.txt"); git("commit", "-q", "-m", "z")
    git("switch", "-q", "main")
    git("merge", "--squash", "sq", check=False)


def s_squash_commit():
    git("commit", "-q")   # editor -> COMMIT_EDITMSG


def s_replace_logall():
    git("config", "core.logAllRefUpdates", "always")
    git("replace", "HEAD~1", "HEAD~2")
    git("update-ref", "-m", "custom move", "refs/custom/x", "HEAD~1")


def s_worktree():
    wt = os.path.join(W, "wt2")
    git("worktree", "add", "-q", "-b", "wtb", wt, "HEAD~1")
    git("worktree", "lock", "--reason", "rev", wt)
    write("w.txt", "w\n", cwd=wt)
    git("add", "w.txt", cwd=wt); git("commit", "-q", "-m", "w1", cwd=wt)
    git("reset", "-q", "--hard", "HEAD~1", cwd=wt)
    git("bisect", "start", cwd=wt)
    git("bisect", "bad", cwd=wt)
    git("bisect", "good", "HEAD~2", cwd=wt, check=False)


def s_worktree2():
    wt = os.path.join(W, "wt2")
    git("bisect", "reset", cwd=wt, check=False)
    git("config", "extensions.worktreeConfig", "true")
    git("config", "--worktree", "x.y", "z", cwd=wt)
    git("switch", "-q", "-c", "wtc", cwd=wt)
    write("b.txt", "wt conflict\n", cwd=wt); git("commit", "-q", "-am", "wtc", cwd=wt)
    git("merge", "main", cwd=wt, check=False)


def s_worktree3():
    wt = os.path.join(W, "wt2")
    git("merge", "--abort", cwd=wt, check=False)


def s_merge_sha_conflict():
    side = git("rev-parse", "side2").stdout.decode().strip()
    git("switch", "-q", "-c", "side3", "HEAD")
    write("b.txt", "side3\n"); git("commit", "-q", "-am", "side3 b")
    git("switch", "-q", "main")
    git("merge", side, check=False)


def s_merge_sha_abort():
    git("merge", "--abort", check=False)


def s_bisect_run():
    git("bisect", "start", "--first-parent", "HEAD", "HEAD~3")
    git("bisect", "run", "sh", "-c", "exit 0", check=False)


def s_bisect_main():
    git("bisect", "reset", check=False)
    git("bisect", "start")
    git("bisect", "bad")
    git("bisect", "good", "HEAD~3", check=False)
    git("bisect", "log", check=False)


def s_bisect_reset():
    git("bisect", "reset", check=False)


def s_submodule():
    write("s.txt", "s\n", cwd=os.path.join(W, "s"))
    git("add", "s.txt", cwd=os.path.join(W, "s")); git("commit", "-q", "-m", "s1", cwd=os.path.join(W, "s"))
    git("-c", "protocol.file.allow=always", "submodule", "add", "-q", os.path.join(W, "s"), "sub")
    git("commit", "-q", "-m", "add sub")


def s_fetch():
    u = os.path.join(W, "u")
    write("u.txt", "u\n", cwd=u); git("add", "u.txt", cwd=u); git("commit", "-q", "-m", "u1", cwd=u)
    git("remote", "add", "up", u)
    git("fetch", "-q", "up")
    git("fetch", "-q", u, "main")   # an unnamed fetch: FETCH_HEAD only


def s_push():
    git("push", "-q", os.path.join(W, "b.git"), "main")


def s_sparse():
    git("sparse-checkout", "set", "--no-cone", "/*", "!/z.txt")


def s_split_index():
    git("update-index", "--split-index")
    write("a.txt", "si\n"); git("add", "a.txt")
    git("update-index", "--untracked-cache"); git("status", "--porcelain")


def s_graph_midx():
    git("commit-graph", "write", "--reachable", "--split", "--changed-paths")


def s_gc():
    git("gc", "-q")
    git("pack-refs", "--all")
    git("repack", "-adq", "--write-bitmap-index")
    git("update-server-info")
    git("multi-pack-index", "write")


def s_cruft():
    write("a.txt", "cruft\n"); git("commit", "-q", "-am", "cr"); git("reset", "-q", "--hard", "HEAD~1")
    git("reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all")
    git("repack", "-dq", "--cruft")


def s_lost_found():
    write("a.txt", "lost\n"); git("commit", "-q", "-am", "lost commit")
    git("reset", "-q", "--hard", "HEAD~1")
    git("reflog", "expire", "--expire=now", "--expire-unreachable=now", "--all")
    git("fsck", "--lost-found", check=False)


def s_subtree():
    write("st/x.txt", "x\n"); git("add", "st"); git("commit", "-q", "-m", "st")
    git("subtree", "split", "-q", "-P", "st", check=False)


def s_filter_branch():
    git("filter-branch", "-f", "--msg-filter", "cat", "--", "feature", check=False)


def s_maintenance():
    git("maintenance", "run", "--task=commit-graph", "--task=loose-objects", "--task=incremental-repack",
        "--task=pack-refs", check=False)


def s_fixup_autosquash():
    git("switch", "-q", "main")
    write("a.txt", "fx\n"); git("commit", "-q", "-am", "fx base")
    write("a.txt", "fx2\n"); git("commit", "-q", "-a", "--fixup", "HEAD")
    git("rebase", "-q", "-i", "--autosquash", "HEAD~2", check=False)


def s_detach_orphan():
    git("checkout", "-q", "--detach", "HEAD~1")
    git("switch", "-q", "--orphan", "orph")
    write("o.txt", "o\n"); git("add", "o.txt"); git("commit", "-q", "-m", "orphan")
    git("switch", "-q", "main")


def s_reflog_expire_prune():
    git("reflog", "expire", "--expire=now", "--all")
    git("prune")


def s_shallow():
    u2 = os.path.join(W, "u2")
    git("init", "-q", "-b", "main", f"--object-format={OF}", f"--ref-format={RF}", u2, cwd=W)
    for i in range(3):
        write("x.txt", f"x{i}\n", cwd=u2); git("add", "x.txt", cwd=u2); git("commit", "-q", "-m", f"x{i}", cwd=u2)
    git("-c", "protocol.file.allow=always", "fetch", "-q", "--depth=1", "file://" + u2, "main")


def s_refs_migrate():
    if RF != "files":
        return
    git("refs", "migrate", "--ref-format=reftable", check=False)


STEPS = [("init", s_init), ("commit", s_commit), ("tag", s_tag), ("branch_amend", s_branch_amend),
         ("branch_D", s_branch_D), ("reset_hard", s_reset_hard), ("merge_clean", s_merge_clean),
         ("merge_conflict_rerere", s_merge_conflict_rerere), ("merge_resolve", s_merge_resolve),
         ("merge_autostash", s_merge_autostash), ("merge_abort", s_merge_abort),
         ("cherry_pick_conflict", s_cherry_pick_conflict), ("cherry_pick_abort", s_cherry_pick_abort),
         ("cherry_pick_seq", s_cherry_pick_seq), ("revert_conflict", s_revert_conflict),
         ("rebase_i_edit", s_rebase_i_edit), ("rebase_conflict", s_rebase_conflict),
         ("rebase_apply_conflict", s_rebase_apply_conflict), ("am_conflict", s_am_conflict), ("stash", s_stash),
         ("notes", s_notes), ("notes_abort", s_notes_abort), ("describe", s_describe),
         ("edit_description", s_edit_description), ("squash", s_squash), ("squash_commit", s_squash_commit),
         ("replace_logall", s_replace_logall), ("worktree", s_worktree), ("worktree2", s_worktree2),
         ("worktree3", s_worktree3), ("merge_sha_conflict", s_merge_sha_conflict), ("merge_sha_abort", s_merge_sha_abort),
         ("bisect_run", s_bisect_run), ("bisect_main", s_bisect_main), ("bisect_reset", s_bisect_reset),
         ("submodule", s_submodule), ("fetch", s_fetch), ("push", s_push), ("sparse", s_sparse),
         ("split_index", s_split_index), ("graph_midx", s_graph_midx), ("gc", s_gc), ("cruft", s_cruft),
         ("lost_found", s_lost_found), ("subtree", s_subtree), ("filter_branch", s_filter_branch),
         ("maintenance", s_maintenance), ("fixup_autosquash", s_fixup_autosquash), ("detach_orphan", s_detach_orphan),
         ("reflog_expire_prune", s_reflog_expire_prune), ("shallow", s_shallow), ("refs_migrate", s_refs_migrate)]

if __name__ == "__main__":
    v = subprocess.run(["git", "--version"], stdout=subprocess.PIPE, env=BASE_ENV).stdout.decode().strip()
    emit({"meta": True, "git": v, "object_format": OF, "ref_format": RF})
    for name, fn in STEPS:
        step(name, fn)
    log.close()
