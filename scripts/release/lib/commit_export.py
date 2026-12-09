#!/usr/bin/env python3
"""commit_export.py — write the exact content of one git commit into an empty directory, every object hash-checked.

Used by scripts/release/lib/seam_on_commit.sh (§11.4.305 gate paragraph; structural replacement of the round-5
finding R5-2): the release seam must read the text the tag names, and nothing that only exists in a working tree or
an index. The working tree, the index and its flags (assume-unchanged, skip-worktree), checkout filters, end-of-line
conversion, archive attributes (export-ignore, export-subst), replace refs and grafts can all make a checkout, an
archive or `git status` disagree with the commit. This program reads raw objects only
(`git --no-replace-objects cat-file --batch`) and checks the hash of every object it uses against the object id that
named it, so the files it writes are, byte for byte, the content of the commit.

Usage:
  commit_export.py export --repo DIR --commit OID --dest DIR [--index-info FILE]
  commit_export.py probe  --repo DIR --commit OID --path P [--path P ...]

export
  DIR must be the top level of a work tree (or a bare repository) whose object store holds OID. DEST must be an empty
  directory. Regular files keep the executable bit (100755) or not (100644); symlinks (120000) are written as symlinks
  with the committed target, EXCEPT a symlink whose target leaves DEST (an absolute target, or a relative one that
  resolves outside DEST, through other links too): that one is written as a regular file (100644) holding the link
  text, and reported on standard output as "SYMLINK-NEUTRALISED <path>" (round-1 review of the structural
  replacement, finding F1: a committed link into a host file or an ignored working-tree file let the seam read bytes
  the commit does not hold). After the export no path under DEST resolves outside DEST. A gitlink (160000, a submodule) is exported recursively at its recorded commit from the
  first local object store found: the submodule's own git directory in the work tree, then <git-common-dir>/modules/
  <name> (the name read from the exported .gitmodules). A submodule with a local object store that does not hold the
  recorded commit is an error. A submodule with no local object store at all is written as an empty directory, as in
  a clone made without --recursive, and reported on standard output as "SUBMODULE-NOT-EXPORTED <path> <oid>".
  Containment is decided by one resolver, contain_links(): the physical resolution (os.path.realpath) of every
  exported link must lie inside DEST, repeated until no link changes.
  The last line of standard output is "TREE <tree-oid>" (the root tree of OID). With --index-info, FILE (which must
  not exist) receives one NUL-terminated `git update-index -z --index-info` record per file, symlink and gitlink of
  the top-level commit, taken from the hash-checked walk, so an index built from it lists exactly the exported paths.
probe
  Prints one line per --path: "<kind> <path>", kind = blob (100644/100755), symlink, tree, gitlink, absent, or
  symlink-parent (a component above the path is a committed symlink, so the commit alone cannot say what it is).
  Only the objects on the way to each path are read (and hash-checked).

Exit status: 0 done; 2 any error (bad arguments, a missing or corrupt object, a malformed tree, a path that would
escape DEST, a non-empty DEST, a .gitmodules git cannot read). An error message goes to standard error.
"""
import hashlib
import os
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
import re
import subprocess
import sys

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the canonical form scripts/validation/git_env_class_census.py detects
    _ge_os.environ.pop(_ge_v, None)

MODE_BLOB = b"100644"
MODE_EXEC = b"100755"
MODE_LINK = b"120000"
MODE_TREE = b"40000"
MODE_GITLINK = b"160000"


class ExportError(Exception):
    pass


def git_env():
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env["GIT_NO_REPLACE_OBJECTS"] = "1"
    env["GIT_CONFIG_NOSYSTEM"] = "1"
    env["GIT_CONFIG_GLOBAL"] = os.devnull
    env["LC_ALL"] = "C"
    return env


def git_out(repo, *args):
    r = subprocess.run(["git", "-C", repo, "--no-replace-objects", *args], capture_output=True, env=git_env(),
                       check=False)
    if r.returncode != 0:
        raise ExportError(f"git {' '.join(args)} failed in {repo}: {r.stderr.decode(errors='replace').strip()}")
    return r.stdout.decode().strip()


class ObjectReader:
    """A raw object reader over `git cat-file --batch`; every object is hash-checked against its id."""

    def __init__(self, repo):
        self.repo = repo
        fmt = git_out(repo, "rev-parse", "--show-object-format")
        if fmt not in ("sha1", "sha256"):
            raise ExportError(f"unsupported object format {fmt!r} in {repo}")
        self.fmt = fmt
        self.hexlen = 40 if fmt == "sha1" else 64
        self.rawlen = self.hexlen // 2
        self.proc = subprocess.Popen(
            ["git", "-C", repo, "--no-replace-objects", "cat-file", "--batch"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=git_env())

    def close(self):
        if self.proc.stdin:
            self.proc.stdin.close()
        self.proc.wait()

    def read(self, oid, want_type=None, missing_ok=False):
        if not re.fullmatch(rf"[0-9a-f]{{{self.hexlen}}}", oid):
            raise ExportError(f"not a full object id: {oid!r}")
        self.proc.stdin.write(oid.encode() + b"\n")
        self.proc.stdin.flush()
        header = self.proc.stdout.readline()
        if not header:
            raise ExportError(f"git cat-file stopped while reading {oid} in {self.repo}")
        parts = header.split()
        if len(parts) == 2 and parts[1] == b"missing":
            if missing_ok:
                return None, None
            raise ExportError(f"object {oid} is missing from {self.repo}")
        if len(parts) != 3:
            raise ExportError(f"unexpected cat-file header {header!r}")
        typ, size = parts[1].decode(), int(parts[2])
        data = self.proc.stdout.read(size)
        if len(data) != size or self.proc.stdout.read(1) != b"\n":
            raise ExportError(f"short read of object {oid}")
        h = hashlib.new(self.fmt)
        h.update(f"{typ} {size}\0".encode())
        h.update(data)
        if h.hexdigest() != oid:
            raise ExportError(f"object {oid} in {self.repo} does not hash to its id (corrupt or substituted object)")
        if want_type and typ != want_type:
            raise ExportError(f"object {oid} is a {typ}, expected a {want_type}")
        return typ, data

    def commit_tree(self, commit_oid):
        _, data = self.read(commit_oid, "commit")
        first = data.split(b"\n", 1)[0]
        if not first.startswith(b"tree "):
            raise ExportError(f"commit {commit_oid} has no tree line")
        return first[5:].decode()

    def tree_entries(self, tree_oid):
        _, data = self.read(tree_oid, "tree")
        out, i, seen = [], 0, set()
        while i < len(data):
            sp = data.index(b" ", i)
            nul = data.index(b"\0", sp)
            mode, name = data[i:sp], data[sp + 1:nul]
            raw = data[nul + 1:nul + 1 + self.rawlen]
            if len(raw) != self.rawlen:
                raise ExportError(f"tree {tree_oid} is truncated")
            i = nul + 1 + self.rawlen
            if (not name or name in (b".", b"..") or b"/" in name or name.lower() == b".git"
                    or name in seen):
                raise ExportError(f"tree {tree_oid} holds an unsafe or duplicate entry name {name!r}")
            seen.add(name)
            out.append((mode, name, raw.hex()))
        return out


def write_blob(reader, oid, path, executable):
    _, data = reader.read(oid, "blob")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o755 if executable else 0o644)
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    os.chmod(path, 0o755 if executable else 0o644)


def export_tree(reader, tree_oid, dest, rel, gitlinks, entries):
    for mode, name, oid in reader.tree_entries(tree_oid):
        p = os.path.join(dest, os.fsdecode(name))
        r = os.path.join(rel, os.fsdecode(name)) if rel else os.fsdecode(name)
        if mode in (MODE_BLOB, MODE_EXEC):
            write_blob(reader, oid, p, mode == MODE_EXEC)
            entries.append((mode, oid, r))
        elif mode == MODE_LINK:
            _, target = reader.read(oid, "blob")
            os.symlink(target, os.fsencode(p))
            entries.append((mode, oid, r))
        elif mode == MODE_TREE:
            os.mkdir(p, 0o755)
            export_tree(reader, oid, p, r, gitlinks, entries)
        elif mode == MODE_GITLINK:
            os.mkdir(p, 0o755)
            gitlinks.append((r, oid))
            entries.append((mode, oid, r))
        else:
            raise ExportError(f"tree {tree_oid} entry {r!r} has an unknown mode {mode!r}")


def _inside(path, root):
    return path == root or path.startswith(root + os.sep)


def contain_links(dest, notes):
    """The single containment resolver of the export: every symlink under DEST that can lead outside DEST (an absolute
    text, a relative text that leaves DEST lexically, or a physical resolution outside DEST, through chains of other
    links included) is replaced by a regular file holding its link text. Each pass first DECIDES on the unchanged tree
    and then rewrites, and passes repeat until none changes anything, so the result does not depend on walk order. A
    link is kept only when its text is relative and it stays inside DEST both lexically and physically (dangling or
    not): it can then only lead to bytes the export holds."""
    root = os.path.realpath(dest)
    while True:
        escaping = []
        for d, dirs, files in os.walk(root, followlinks=False):
            for n in sorted(dirs + files):
                p = os.path.join(d, n)
                if not os.path.islink(p):
                    continue
                target = os.readlink(os.fsencode(p))
                if (not target.startswith(b"/")
                        and _inside(os.path.normpath(os.path.join(d, os.fsdecode(target))), root)
                        and _inside(os.path.realpath(p), root)):
                    continue
                escaping.append((p, target))
        if not escaping:
            return
        for p, target in sorted(escaping):
            os.unlink(p)
            fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
            with os.fdopen(fd, "wb") as f:
                f.write(target)
            os.chmod(p, 0o644)
            notes.append(("SYMLINK-NEUTRALISED", os.path.relpath(p, root), None))


def submodule_names(gitmodules_path):
    """path -> name, read from an exported .gitmodules (a regular file written by this program)."""
    if not os.path.isfile(gitmodules_path) or os.path.islink(gitmodules_path):
        return {}
    r = subprocess.run(["git", "config", "-f", gitmodules_path, "--null", "--get-regexp", r"^submodule\..*\.path$"],
                       capture_output=True, env=git_env(), check=False)
    # 0 = matches, 1 = no submodule path at all; anything else (a file git cannot parse) would hide every name and turn
    # a submodule whose only store is <git-common-dir>/modules/<name> into an empty export, so it is an error
    if r.returncode not in (0, 1):
        raise ExportError(f"cannot read .gitmodules of the commit: {r.stderr.decode(errors='replace').strip()}")
    names = {}
    for rec in r.stdout.split(b"\0"):
        if not rec:
            continue
        key, _, value = rec.partition(b"\n")
        k = key.decode(errors="replace")
        names[value.decode(errors="replace")] = k[len("submodule."):-len(".path")]
    return names


def submodule_store(worktree, common_dir, sub_path, name, oid):
    """the first local repository directory that may hold the submodule's objects, or None"""
    cands = []
    if worktree:
        w = os.path.join(worktree, sub_path)
        if os.path.lexists(os.path.join(w, ".git")):
            cands.append(w)
    if common_dir and name:
        m = os.path.join(common_dir, "modules", name)
        if os.path.isdir(m):
            cands.append(m)
    return cands


def export_commit(repo, commit_oid, dest, worktree, notes, entries):
    reader = ObjectReader(repo)
    try:
        tree = reader.commit_tree(commit_oid)
        gitlinks = []
        export_tree(reader, tree, dest, "", gitlinks, entries)
    finally:
        reader.close()
    if gitlinks:
        names = submodule_names(os.path.join(dest, ".gitmodules"))
        common = git_out(repo, "rev-parse", "--path-format=absolute", "--git-common-dir")
        for sub_path, oid in gitlinks:
            cands = submodule_store(worktree, common, sub_path, names.get(sub_path), oid)
            if not cands:
                notes.append(("SUBMODULE-NOT-EXPORTED", sub_path, oid))
                continue
            src = None
            for c in cands:
                probe = ObjectReader(c)
                try:
                    typ, _ = probe.read(oid, missing_ok=True)
                finally:
                    probe.close()
                if typ == "commit":
                    src = c
                    break
            if src is None:
                raise ExportError(f"submodule {sub_path}: a local object store exists ({', '.join(cands)}) but does "
                                  f"not hold the recorded commit {oid}; fetch it or remove the stale store")
            sub_notes = []
            export_commit(src, oid, os.path.join(dest, sub_path),
                          os.path.join(worktree, sub_path) if worktree else None, sub_notes, [])
            notes.extend((kind, f"{sub_path}/{p}", o) for kind, p, o in sub_notes)
    return tree


def probe(repo, commit_oid, paths):
    reader = ObjectReader(repo)
    try:
        root = reader.commit_tree(commit_oid)
        for p in paths:
            parts = [x for x in p.split("/") if x]
            kind, cur = "tree", root
            for i, part in enumerate(parts):
                if kind != "tree":
                    # a path below a committed symlink is not "absent": in a working tree it may well be reachable
                    # through the link (round-1 review of the structural replacement, finding F4)
                    kind = "symlink-parent" if kind == "symlink" else "absent"
                    break
                hit = [e for e in reader.tree_entries(cur) if e[1] == os.fsencode(part)]
                if not hit:
                    kind = "absent"
                    break
                mode, _, oid = hit[0]
                cur = oid
                kind = {MODE_BLOB: "blob", MODE_EXEC: "blob", MODE_LINK: "symlink", MODE_TREE: "tree",
                        MODE_GITLINK: "gitlink"}.get(mode, "unknown")
            print(f"{kind} {p}")
    finally:
        reader.close()


def main(argv):
    if not argv or argv[0] not in ("export", "probe"):
        print(__doc__.strip().split("\n\n")[1], file=sys.stderr)
        return 2
    cmd, rest = argv[0], argv[1:]
    opts, paths = {}, []
    i = 0
    while i < len(rest):
        a = rest[i]
        if a in ("--repo", "--commit", "--dest", "--path", "--index-info") and i + 1 < len(rest):
            if a == "--path":
                paths.append(rest[i + 1])
            else:
                opts[a] = rest[i + 1]
            i += 2
        else:
            print(f"commit_export: unknown or incomplete argument {a!r}", file=sys.stderr)
            return 2
    repo, commit = opts.get("--repo"), opts.get("--commit")
    if not repo or not commit:
        print("commit_export: --repo and --commit are required", file=sys.stderr)
        return 2
    try:
        if cmd == "probe":
            if not paths:
                raise ExportError("probe needs at least one --path")
            probe(repo, commit, paths)
            return 0
        dest = opts.get("--dest")
        if not dest or not os.path.isdir(dest) or os.path.islink(dest) or os.listdir(dest):
            raise ExportError("--dest must be an existing, empty directory (not a symlink)")
        worktree = None
        r = subprocess.run(["git", "-C", repo, "rev-parse", "--is-bare-repository"], capture_output=True,
                           env=git_env(), check=False)
        if r.returncode == 0 and r.stdout.strip() == b"false":
            worktree = git_out(repo, "rev-parse", "--show-toplevel")
        notes, entries = [], []
        tree = export_commit(repo, commit, os.path.realpath(dest), worktree, notes, entries)
        contain_links(dest, notes)
        if opts.get("--index-info"):
            with open(opts["--index-info"], "xb") as f:
                f.writelines(mode + b" " + oid.encode() + b"\t" + os.fsencode(rel) + b"\0" for mode, oid, rel in entries)
        for kind, p, o in notes:
            print(f"{kind} {p}" if o is None else f"{kind} {p} {o}")
        print(f"TREE {tree}")
        return 0
    except (ExportError, OSError, ValueError) as e:
        print(f"commit_export: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
