#!/usr/bin/env python3
"""scan_engine -- the secret-scan engine (design rev 3, docs/design; tasks T7 onward).

Purpose: one engine for the history scanner (H) and the working-tree scanner (S). This module grows task by task;
T7 supplies the budgets loader. Stdlib only; run as `python3 -I`.
Revision: 1 | Last modified: 2026-12-21T07:45:34Z
"""
import hashlib
import json
import importlib.util
import os
import re
import shlex
import shutil
import sys
import tempfile
from dataclasses import dataclass, field


import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
def _sibling(name):
    """Load a sibling module of this directory by path (the engine runs as `python3 -I`, no sys.path entry)."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), name + ".py")
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


runner = _sibling("scan_runner")
sio = _sibling("safe_source_io")

BUDGET_KEYS = ("source_call_s", "source_call_rss_mb", "max_worktrees", "max_source_file_bytes", "fetch_s",
               "fetch_rss_mb", "mirror_call_s", "mirror_call_rss_mb", "max_mirror_calls", "gitleaks_s",
               "gitleaks_rss_mb", "max_object_bytes", "max_total_bytes", "run_total_s", "disk_floor_bytes",
               "dump_shard_bytes")
_MAX_BUDGET_FILE = 64 * 1024


class EngineError(Exception):
    """An ERROR verdict (exit 2): `reason` is the closed-set token printed on the REASON line."""

    def __init__(self, reason, detail=""):
        super().__init__("%s%s" % (reason, (": " + detail) if detail else ""))
        self.reason = reason
        self.detail = detail


@dataclass(frozen=True)
class Budgets:
    source_call_s: int
    source_call_rss_mb: int
    max_worktrees: int
    max_source_file_bytes: int
    fetch_s: int
    fetch_rss_mb: int
    mirror_call_s: int
    mirror_call_rss_mb: int
    max_mirror_calls: int
    gitleaks_s: int
    gitleaks_rss_mb: int
    max_object_bytes: int
    max_total_bytes: int
    run_total_s: int
    disk_floor_bytes: int
    dump_shard_bytes: int


def load_budgets(path):
    """Parse `key<TAB>value<TAB>unit<TAB>reason` rows; any defect is EngineError('config-budget')."""
    def bad(why):
        return EngineError("config-budget", why)
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except OSError as e:
        raise bad("cannot open %s: %s" % (path, e.strerror))
    try:
        st = os.fstat(fd)
        if (st.st_mode & 0o170000) != 0o100000:
            raise bad("not a regular file")
        if st.st_size > _MAX_BUDGET_FILE:
            raise bad("file larger than %d bytes" % _MAX_BUDGET_FILE)
        raw = os.read(fd, _MAX_BUDGET_FILE + 1)
    finally:
        os.close(fd)
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        raise bad("not valid UTF-8")
    vals = {}
    for n, line in enumerate(text.split("\n"), 1):
        if not line.strip() or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 4 or not all(p.strip() for p in (parts[0], parts[1], parts[2], parts[3])):
            raise bad("line %d: need four non-empty tab-separated fields" % n)
        key, val = parts[0], parts[1]
        if key not in BUDGET_KEYS:
            raise bad("line %d: unknown key %s" % (n, key))
        if key in vals:
            raise bad("line %d: duplicate key %s" % (n, key))
        if not val.isascii() or not val.isdigit() or int(val) <= 0:
            raise bad("line %d: %s must be a positive decimal integer" % (n, key))
        vals[key] = int(val)
    missing = [k for k in BUDGET_KEYS if k not in vals]
    if missing:
        raise bad("missing keys: %s" % ",".join(missing))
    return Budgets(**vals)


# ---------------------------------------------------------------------------------------------------------------
# T9: source discovery and lists (design 4.1 closed list C1-C4, 4.0a, 4.3).  Every source-side git call is
# `<trusted git> <OV> ...` run through the runner; every other source file is read through safe_open/safe_listdir.
# ---------------------------------------------------------------------------------------------------------------
HEX = re.compile(r"^[0-9a-f]{40}([0-9a-f]{24})?$")
ZERO = re.compile(r"^0+$")
_BIG = 1 << 30


@dataclass
class Ctx:
    git: str
    budgets: "Budgets"
    home: str
    empty: str
    scratch: str
    counter: int = 0
    calls: list = field(default_factory=list)   # argv of every source-side call, for the closed-list test


def new_ctx(scratch, budgets):
    """Make the 0700 HOME and empty cwd under `scratch` and bind the trusted git."""
    home = tempfile.mkdtemp(prefix="home.", dir=scratch)
    empty = tempfile.mkdtemp(prefix="cwd.", dir=scratch)
    return Ctx(runner.trusted_git(), budgets, home, empty, scratch)


def _irr(rel, res):
    """INCONCLUSIVE source-file-irregular:<rel>; a directory listing that met an odd entry names that entry."""
    reason = getattr(res, "reason", str(res))
    for tag in ("not-regular-entry:", "symlink-entry:"):
        if reason.startswith(tag):
            return EngineError("source-file-irregular:%s/%s" % (rel, reason[len(tag):]), reason)
    return EngineError("source-file-irregular:%s" % rel, reason)


def _src_call(ctx, args, stdin_fd=None, usage_on_fail=False):
    """Run one source-side call; returns the stdout bytes. Stderr or rc != 0 or a budget overrun is INCONCLUSIVE."""
    ctx.counter += 1
    out = os.path.join(ctx.scratch, "src.%d.out" % ctx.counter)
    err = os.path.join(ctx.scratch, "src.%d.err" % ctx.counter)
    argv = [ctx.git] + runner.OV + list(args)
    ctx.calls.append(argv)
    env = runner.base_env(ctx.git, ctx.home, ctx.empty)
    b = ctx.budgets
    res = runner.run(argv, cwd=ctx.empty, env=env, timeout_s=b.source_call_s, stdin_fd=stdin_fd, stdout_path=out,
                     stderr_path=err, max_stdout_bytes=_BIG, max_rss_mb=b.source_call_rss_mb,
                     free_space_watch=(ctx.scratch, b.disk_floor_bytes))
    if res.internal:
        raise runner.EngineInternal(res.internal)
    if res.killed_reason == "disk":
        raise EngineError("budget-disk")
    if res.timed_out or res.killed_reason:
        raise EngineError("budget-source-call", res.killed_reason or "timeout")
    if res.rc != 0:
        if usage_on_fail:
            raise EngineError("usage", "not a git repository or unreadable")
        raise EngineError("source-call-error", "rc %s" % res.rc)
    if res.stderr_bytes:
        raise EngineError("source-call-stderr", "%d bytes" % res.stderr_bytes)
    return out


def _read_out(path):
    with open(path, "rb") as fh:   # scratch file written by the runner, not a source path
        return fh.read()


@dataclass(frozen=True)
class Discovery:
    passed: str       # realpath of the path the caller gave
    gitdir: str       # absolute git dir
    common: str       # realpath of the common dir (the root of 4.0a)
    fmt: str
    shallow: bool
    bare: bool


def discover(ctx, path):
    """C1. A path that is not a repository is ERROR usage; a foreign owner is INCONCLUSIVE source-foreign-owner."""
    try:
        passed = os.path.realpath(path)
        st = os.stat(passed)
    except OSError:
        raise EngineError("usage", "path not readable")
    if st.st_uid != os.getuid():
        raise EngineError("source-foreign-owner")
    out = _src_call(ctx, ["-C", passed, "rev-parse", "--path-format=absolute", "--absolute-git-dir",
                          "--git-common-dir", "--show-object-format", "--is-shallow-repository",
                          "--is-bare-repository"], usage_on_fail=True)
    lines = _read_out(out).decode("utf-8", "replace").split("\n")
    if len(lines) < 5:
        raise EngineError("source-call-error", "rev-parse output short")
    gitdir, common, fmt, shallow, bare = lines[:5]
    if fmt not in ("sha1", "sha256"):
        raise EngineError("source-call-error", "object format %s" % fmt)
    return Discovery(passed, gitdir, os.path.realpath(common), fmt, shallow == "true", bare == "true")


def _worktree_dirs(ctx, d):
    """Absolute git dirs: the common dir and every $COMMON/worktrees/<id> (at most max_worktrees)."""
    ents = sio.safe_listdir(d.common, "worktrees")
    dirs = [d.common]
    if isinstance(ents, sio.Absent):
        return dirs
    if isinstance(ents, sio.Irregular):
        raise _irr("worktrees", ents)
    ids = [e.name for e in ents if e.kind == "dir"]
    if len(ids) > ctx.budgets.max_worktrees:
        raise EngineError("budget-worktrees", "%d worktree dirs" % len(ids))
    return dirs + [os.path.join(d.common, "worktrees", i) for i in ids]


def list_refs(ctx, d):
    """C2 per git dir -> list of (oid, type, refname). Includes root refs (HEAD, ...) and worktree-private refs."""
    out = []
    for gd in _worktree_dirs(ctx, d):
        path = _src_call(ctx, ["--git-dir=%s" % gd, "for-each-ref", "--include-root-refs",
                               "--format=%(objectname) %(objecttype) %(refname)"])
        for line in _read_out(path).decode("utf-8", "replace").split("\n"):
            if not line:
                continue
            oid, typ, ref = line.split(" ", 2)
            out.append((oid, typ, ref))
    return out


def list_objects(ctx, d):
    """C3 -> dict oid -> (type, size), the set O_src (alternate and unreachable objects included)."""
    path = _src_call(ctx, ["--git-dir=%s" % d.common, "cat-file", "--batch-all-objects",
                           "--batch-check=%(objectname) %(objecttype) %(objectsize)"])
    objs = {}
    for line in _read_out(path).decode("utf-8", "replace").split("\n"):
        if not line:
            continue
        parts = line.split(" ")
        if len(parts) != 3 or parts[1] not in ("commit", "tree", "blob", "tag") or not parts[2].isdigit():
            raise EngineError("source-call-error", "unexpected cat-file row")
        objs[parts[0]] = (parts[1], int(parts[2]))
    return objs


def size_inventory(ctx, objs):
    """4.3: an object above max_object_bytes or a total above max_total_bytes stops the run before the fetch."""
    b, total = ctx.budgets, 0
    for oid, (_t, size) in sorted(objs.items()):
        if size > b.max_object_bytes:
            raise EngineError("budget-object-size", "%s %d" % (oid, size))
        total += size
    if total > b.max_total_bytes:
        raise EngineError("budget-total-bytes", str(total))
    return total


@dataclass(frozen=True)
class Store:
    path: str            # realpath of the objects directory
    in_source: bool
    rel: str             # path below the common dir (in-source only), else ""


def list_stores(ctx, d):
    """4.3: the own objects dir and every alternate (recursively for in-source stores; external stores are opened never)."""
    stores, seen = [], set()
    queue = [("objects", os.path.join(d.common, "objects"))]
    while queue:
        rel, real = queue.pop(0)
        real = os.path.realpath(real)
        if real in seen:
            continue
        seen.add(real)
        stores.append(Store(real, True, rel))
        f = sio.safe_open(d.common, rel + "/info/alternates", max_bytes=ctx.budgets.max_source_file_bytes)
        if isinstance(f, sio.Absent):
            continue
        if isinstance(f, sio.Irregular):
            raise EngineError("source-file-irregular:%s/info/alternates" % rel, f.reason)
        try:
            data = f.read()
        finally:
            f.close()
        if isinstance(data, sio.Irregular):
            raise EngineError("source-file-irregular:%s/info/alternates" % rel, data.reason)
        for raw in data.decode("utf-8", "replace").split("\n"):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            cand = os.path.realpath(os.path.join(real, line))
            if cand in seen:
                continue
            inside = False
            for base in (d.common, d.passed):
                if cand == base or cand.startswith(base.rstrip("/") + "/"):
                    inside = True
                    if base == d.common:
                        queue.append((os.path.relpath(cand, d.common), cand))
                    break
            if inside and cand.startswith(d.common.rstrip("/") + "/"):
                continue
            if inside:
                # inside the path the caller passed but outside the common dir (a hostile layout): in-source, but
                # the reader root is the common dir, so it cannot be read; refuse rather than guess.
                raise EngineError("source-storage-inconsistent", "alternate outside the common dir")
            seen.add(cand)
            stores.append(Store(cand, False, ""))
    return stores


def list_stored_ids(ctx, d, stores):
    """4.3 L_src: ids in every .idx (C4) and every loose object name of the own store and the in-source stores."""
    ids = set()
    mb = ctx.budgets.max_source_file_bytes
    for st in stores:
        if not st.in_source:
            continue
        packs = sio.safe_listdir(d.common, st.rel + "/pack")
        if isinstance(packs, sio.Irregular):
            raise _irr("%s/pack" % st.rel, packs)
        for ent in ([] if isinstance(packs, sio.Absent) else packs):
            if ent.kind != "file" or not ent.name.endswith(".idx"):
                continue
            rel = "%s/pack/%s" % (st.rel, ent.name)
            f = sio.safe_open(d.common, rel, max_bytes=mb)
            if isinstance(f, sio.Irregular):
                raise EngineError("source-file-irregular:%s" % rel, f.reason)
            if isinstance(f, sio.Absent):
                continue
            try:
                out = _src_call(ctx, ["show-index", "--object-format=%s" % d.fmt], stdin_fd=f.blocking_fd())
            finally:
                f.close()
            for line in _read_out(out).decode("utf-8", "replace").split("\n"):
                parts = line.split(" ")
                if len(parts) >= 2 and HEX.match(parts[1]):
                    ids.add(parts[1])
        top = sio.safe_listdir(d.common, st.rel)
        if isinstance(top, sio.Irregular):
            raise _irr(st.rel, top)
        for ent in ([] if isinstance(top, sio.Absent) else top):
            if ent.kind != "dir" or not re.match(r"^[0-9a-f]{2}$", ent.name):
                continue
            sub = sio.safe_listdir(d.common, "%s/%s" % (st.rel, ent.name))
            if isinstance(sub, sio.Irregular):
                raise _irr("%s/%s" % (st.rel, ent.name), sub)
            for e2 in ([] if isinstance(sub, sio.Absent) else sub):
                oid = ent.name + e2.name
                if e2.kind == "file" and HEX.match(oid):
                    ids.add(oid)
    return ids


def _ids_in_line(line):
    out = []
    for tok in line.split(None, 2)[:2]:
        t = tok.decode("ascii", "replace")
        if HEX.match(t) and not ZERO.match(t):
            out.append(t)
    return out


def _walk_logs(ctx, d, base, rel, acc):
    ents = sio.safe_listdir(d.common, rel)
    if isinstance(ents, sio.Absent):
        return
    if isinstance(ents, sio.Irregular):
        raise _irr(rel, ents)
    for e in ents:
        r = "%s/%s" % (rel, e.name)
        if e.kind == "dir":
            _walk_logs(ctx, d, base, r, acc)
        else:
            _read_log(ctx, d, r, acc)


def _read_log(ctx, d, rel, acc):
    f = sio.safe_open(d.common, rel, max_bytes=ctx.budgets.max_source_file_bytes)
    if isinstance(f, sio.Absent):
        return
    if isinstance(f, sio.Irregular):
        raise EngineError("source-file-irregular:%s" % rel, f.reason)
    try:
        for line in f.iter_lines():
            acc.update(_ids_in_line(line))
    except sio.IrregularError as e:
        raise EngineError("source-file-irregular:%s" % rel, e.reason)
    finally:
        f.close()


def _worktree_bases(d):
    ents = sio.safe_listdir(d.common, "worktrees")
    if isinstance(ents, sio.Irregular):
        raise _irr("worktrees", ents)
    if isinstance(ents, sio.Absent):
        return [""]
    return [""] + ["worktrees/" + e.name for e in ents if e.kind == "dir"]


def parse_reflogs(ctx, d):
    """Files-backend reflogs under logs/ of the common dir and each worktree dir -> set of ids (old and new)."""
    acc = set()
    bases = _worktree_bases(d)
    for b in bases:
        pre = (b + "/") if b else ""
        _read_log(ctx, d, pre + "logs/HEAD", acc)
        _walk_logs(ctx, d, b, pre + "logs/refs", acc)
    return acc


def parse_fetch_head(ctx, d):
    """FETCH_HEAD of the common dir and each worktree dir -> set of ids (first field of each line)."""
    acc = set()
    bases = _worktree_bases(d)
    for b in bases:
        rel = ((b + "/") if b else "") + "FETCH_HEAD"
        f = sio.safe_open(d.common, rel, max_bytes=ctx.budgets.max_source_file_bytes)
        if isinstance(f, sio.Absent):
            continue
        if isinstance(f, sio.Irregular):
            raise EngineError("source-file-irregular:%s" % rel, f.reason)
        try:
            for line in f.iter_lines():
                tok = line.split(None, 1)[:1]
                if tok and HEX.match(tok[0].decode("ascii", "replace")):
                    acc.add(tok[0].decode("ascii"))
        except sio.IrregularError as e:
            raise EngineError("source-file-irregular:%s" % rel, e.reason)
        finally:
            f.close()
    return acc


# ---------------------------------------------------------------------------------------------------------------
# T10: mirror, transfer, completeness assertions (design 4.2, 4.4, disk check of 4.9).
# ---------------------------------------------------------------------------------------------------------------
MIB = 1024 * 1024
MIRROR_CONFIG = (("core.commitGraph", "false"), ("fetch.writeCommitGraph", "false"), ("gc.auto", "0"),
                 ("maintenance.auto", "false"), ("fetch.fsckObjects", "false"), ("core.logAllRefUpdates", "false"),
                 ("fetch.unpackLimit", "1"), ("transfer.unpackLimit", "1"), ("log.showRoot", "true"),
                 ("diff.renames", "false"), ("log.diffMerges", "separate"), ("user.name", "scan-engine"),
                 ("user.email", "scan-engine@invalid"))
FORBIDDEN_MIRROR_ROOT = (".gitleaks.toml", "gitleaks.toml", ".gitleaksignore")


@dataclass
class Mirror:
    path: str
    calls: int = 0


def _stat_walk_bytes(dirpath):
    """Stat-only sum of regular file sizes directly inside dirpath (no file is opened; symlinks not followed)."""
    total = 0
    try:
        fd = os.open(dirpath, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError:
        return 0
    try:
        with os.scandir(fd) as it:
            for ent in it:
                if ent.is_file(follow_symlinks=False):
                    total += ent.stat(follow_symlinks=False).st_size
    finally:
        os.close(fd)
    return total


def store_disk_bytes(stores):
    """S_disk (4.9): sum of lstat sizes of regular files in objects/pack and objects/?? of every store."""
    total = 0
    for stor in stores:
        total += _stat_walk_bytes(os.path.join(stor.path, "pack"))
        try:
            names = os.listdir(stor.path) if stor.in_source else []
        except OSError:
            names = []
        if not stor.in_source:
            try:
                fd = os.open(stor.path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
                try:
                    names = [e.name for e in os.scandir(fd) if e.is_dir(follow_symlinks=False)]
                finally:
                    os.close(fd)
            except OSError:
                names = []
        for n in names:
            if re.match(r"^[0-9a-f]{2}$", n):
                total += _stat_walk_bytes(os.path.join(stor.path, n))
    return total


def disk_need(stores, objs):
    """need = 1.5 x S_disk + sum(objectsize of commit and tag objects) + 256 MiB (4.9)."""
    meta = sum(sz for (t, sz) in objs.values() if t in ("commit", "tag"))
    return int(1.5 * store_disk_bytes(stores)) + meta + 256 * MIB  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity


def check_disk(ctx, need):
    free = shutil.disk_usage(ctx.scratch).free
    if free - need < ctx.budgets.disk_floor_bytes:
        raise EngineError("budget-disk", "free %d need %d floor %d" % (free, need, ctx.budgets.disk_floor_bytes))


def _mirror_call(ctx, m, args, *, stdin_fd=None, timeout=None, rss=None, reason="mirror-call-error", fetch=False):
    """One mirror-side git call through the runner. rc != 0 or any stderr is `reason`; budgets as 4.2 / 4.9."""
    b = ctx.budgets
    if not fetch:
        m.calls += 1
        if m.calls > b.max_mirror_calls:
            raise EngineError("budget-mirror-calls", str(m.calls))
    ctx.counter += 1
    out = os.path.join(ctx.scratch, "mir.%d.out" % ctx.counter)
    err = os.path.join(ctx.scratch, "mir.%d.err" % ctx.counter)
    argv = [ctx.git] + runner.OV + ["--git-dir=%s" % m.path] + list(args)
    env = runner.base_env(ctx.git, ctx.home, ctx.empty)
    budget_reason = "budget-fetch" if fetch else "budget-mirror-call"
    res = runner.run(argv, cwd=ctx.empty, env=env, timeout_s=timeout or b.mirror_call_s, stdin_fd=stdin_fd,
                     stdout_path=out, stderr_path=err, max_stdout_bytes=_BIG,
                     max_rss_mb=rss or b.mirror_call_rss_mb, free_space_watch=(ctx.scratch, b.disk_floor_bytes))
    if res.internal:
        raise runner.EngineInternal(res.internal)
    if res.killed_reason == "disk":
        raise EngineError("budget-disk")
    if res.timed_out or res.killed_reason:
        raise EngineError(budget_reason, res.killed_reason or "timeout")
    if res.rc != 0 or res.stderr_bytes:
        raise EngineError(reason, "rc %s, %d stderr bytes" % (res.rc, res.stderr_bytes))
    return out


def init_mirror(ctx, d, need=None):
    """4.2: a bare repository of the source's object format in a 0700 dir under scratch, with the engine's config."""
    if need is not None:
        check_disk(ctx, need)
    path = tempfile.mkdtemp(prefix="mirror.", dir=ctx.scratch)
    ctx.counter += 1
    m = Mirror(path)
    _mirror_call(ctx, m, ["init", "-q", "--bare", "--object-format=%s" % d.fmt])
    for key, val in MIRROR_CONFIG:
        _mirror_call(ctx, m, ["config", key, val])
    hooks = tempfile.mkdtemp(prefix="nohooks.", dir=ctx.scratch)
    _mirror_call(ctx, m, ["config", "core.hooksPath", hooks])
    return m


def mirror_objects(ctx, m):
    path = _mirror_call(ctx, m, ["cat-file", "--batch-all-objects", "--batch-check=%(objectname)"])
    return set(x for x in _read_out(path).decode().split("\n") if x)


def mirror_reach(ctx, m, glob="refs/scan/src/*"):
    """REACH (4.3): rev-list --objects --no-object-names --glob=<glob> in the mirror."""
    path = _mirror_call(ctx, m, ["rev-list", "--objects", "--no-object-names", "--glob=%s" % glob])
    return set(x for x in _read_out(path).decode().split("\n") if x)


def _upload_pack(ctx):
    parts = [ctx.git] + runner.OV + ["-c", "uploadpack.allowAnySHA1InWant=true", "-c", "uploadpack.allowFilter=false",
                                    "upload-pack"]
    return " ".join(shlex.quote(x) for x in parts)


def _fetch(ctx, d, m, pairs):
    """Fetch `pairs` ([(oid, refname)]) from the source into the mirror with the closed fetch command of 4.4."""
    if not pairs:
        return
    wants = os.path.join(ctx.scratch, "wants.%d.txt" % ctx.counter)
    with open(wants, "w") as fh:
        for oid, ref in pairs:
            fh.write("+%s:%s\n" % (oid, ref))
    fd = os.open(wants, os.O_RDONLY)
    try:
        _mirror_call(ctx, m, ["fetch", "-q", "--no-tags", "--no-write-fetch-head", "--no-auto-maintenance",
                              "--no-auto-gc", "--no-recurse-submodules", "--upload-pack=%s" % _upload_pack(ctx)]
                     + (["--update-shallow"] if d.shallow else []) + ["--stdin", d.common], stdin_fd=fd, timeout=ctx.budgets.fetch_s,
                     rss=ctx.budgets.fetch_rss_mb, reason="transfer-error", fetch=True)
    finally:
        os.close(fd)


def _readback(ctx, m, pairs):
    path = _mirror_call(ctx, m, ["for-each-ref", "--format=%(objectname) %(refname)", "refs/scan/"])
    have = {}
    for line in _read_out(path).decode().split("\n"):
        if line:
            oid, ref = line.split(" ", 1)
            have[ref] = oid
    for oid, ref in pairs:
        if have.get(ref) != oid:
            raise EngineError("readback-mismatch", "read-back mismatch at %s" % ref)


def compute_reach(ctx, m):
    """REACH (4.3): everything reachable from the src refs of the mirror, before any wrapping."""
    return mirror_reach(ctx, m, "refs/scan/src/*")


def ownership(o_src, l_src, reach):
    """4.3: own = REACH | L_src; A_src (alternate-only) = O_src - own. An object both reachable and external is own."""
    own = (set(reach) | set(l_src)) & set(o_src)
    return own, set(o_src) - own


def _note(collect, reason, detail=""):
    """Raise the reason, or (collect mode, 4.13) record it and let the run continue."""
    if collect is None:
        raise EngineError(reason, detail)
    collect.append((reason, detail))


def transfer(ctx, d, m, r_ids, o_src, alt_ids=frozenset(), l_src=None, collect=None):
    """4.4 steps 1-6: want every R_src id, then every object not yet in the mirror; read back; superset; closure.
    r_ids: ids of C2 refs plus reflog and FETCH_HEAD ids (ids absent from O_src are dropped: a pruned reflog entry).
    Returns the set O_mirror. With `collect` (a list) the post-fetch assertions of 4.13 append (reason, detail) and the
    run continues; a failed fetch (transfer-error) stops the transfer and returns the objects the mirror holds; a
    budget kill (budget-*) always raises."""
    ids = sorted(i for i in set(r_ids) if i in o_src)
    pairs = [(oid, "refs/scan/src/%d" % n) for n, oid in enumerate(ids)]
    try:
        _fetch(ctx, d, m, pairs)
    except EngineError as e:
        if collect is None or e.reason != "transfer-error":
            raise
        collect.append((e.reason, e.detail))
        return mirror_objects(ctx, m)
    try:
        _readback(ctx, m, pairs)
    except EngineError as e:
        _note(collect, e.reason, e.detail)
    n_orphan = n_alt = 0
    if l_src is not None:
        _own, alt_ids = ownership(o_src, l_src, compute_reach(ctx, m))
    for round_no in range(2):
        have = mirror_objects(ctx, m)
        missing = sorted(set(o_src) - have)
        if not missing:
            break
        if round_no == 1:
            _note(collect, "source-changing", "%d objects still missing after the retry round" % len(missing))
            break
        extra = []
        for oid in missing:
            if oid in alt_ids:
                extra.append((oid, "refs/scan/alt/%d" % n_alt))
                n_alt += 1
            else:
                extra.append((oid, "refs/scan/orphan/%d" % n_orphan))
                n_orphan += 1
        try:
            _fetch(ctx, d, m, extra)
        except EngineError as e:
            if collect is None or e.reason != "transfer-error":
                raise
            collect.append((e.reason, e.detail))
            break
        try:
            _readback(ctx, m, extra)
        except EngineError as e:
            _note(collect, e.reason, e.detail)
    have = mirror_objects(ctx, m)
    assert_complete(ctx, m, o_src, have, src_shallow=d.shallow, collect=collect)
    return have


def assert_complete(ctx, m, o_src, o_mirror=None, src_shallow=False, collect=None):
    """4.4 steps 4-6 and the mirror-root check of 4.2: superset (superset-violation), closure and the mirror root
    (closure-violation), a shallow file (shallow-source when the source is shallow, else closure-violation)."""
    have = o_mirror if o_mirror is not None else mirror_objects(ctx, m)
    gone = set(o_src) - have
    if gone:
        _note(collect, "superset-violation", "%d source objects absent from the mirror" % len(gone))
    reach = mirror_reach(ctx, m, "refs/scan/*")
    if reach != have:
        _note(collect, "closure-violation", "closure: %d mirror objects not reachable from refs/scan/" % len(have - reach))
    if os.path.exists(os.path.join(m.path, "shallow")):
        _note(collect, "shallow-source" if src_shallow else "closure-violation", "mirror holds a shallow file")
    for n in FORBIDDEN_MIRROR_ROOT:
        if os.path.exists(os.path.join(m.path, n)):
            _note(collect, "closure-violation", "mirror root holds %s" % n)
    path = _mirror_call(ctx, m, ["for-each-ref", "--format=%(refname)", "refs/scan/"])
    for ref in _read_out(path).decode().split("\n"):
        if ref and not re.match(r"^refs/scan/(src|orphan|alt|needle|wrap|dump)/", ref):
            _note(collect, "closure-violation", "foreign ref in refs/scan/")


def snapshot(ctx, d, stores):
    """C6: the C2 rows, the C3 ids and the C4/loose ids again, as sorted lists plus their sha256 digests."""
    refs = sorted(list_refs(ctx, d))
    objs = sorted(list_objects(ctx, d))
    stored = sorted(list_stored_ids(ctx, d, stores))
    h = hashlib.sha256
    return {"refs": refs, "objs": objs, "stored": stored,
            "refs_sha": h("\n".join(" ".join(r) for r in refs).encode()).hexdigest(),
            "objs_sha": h("\n".join(objs).encode()).hexdigest()}


def compare_snapshots(a, b):
    for k in ("refs", "objs", "stored"):
        if a[k] != b[k]:
            raise EngineError("source-changing", "%s differ between the first and last snapshot" % k)


# ---------------------------------------------------------------------------------------------------------------
# T12: wrapping and sharded dumps (design 4.6). Everything the commit walk would not print as a `+` line is made
# visible in synthetic root commits under refs/scan/wrap/* and refs/scan/dump/*.
# ---------------------------------------------------------------------------------------------------------------
WRAP_BATCH = 1000  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity


def mirror_types(ctx, m):
    """oid -> type for every object of the mirror."""
    path = _mirror_call(ctx, m, ["cat-file", "--batch-all-objects", "--batch-check=%(objectname) %(objecttype)"])
    out = {}
    for line in _read_out(path).decode().split("\n"):
        if line:
            oid, typ = line.split(" ")
            out[oid] = typ
    return out


def _stdin_file(ctx, data):
    ctx.counter += 1
    path = os.path.join(ctx.scratch, "stdin.%d" % ctx.counter)
    with open(path, "wb") as fh:
        fh.write(data)
    return os.open(path, os.O_RDONLY)


def _call_in(ctx, m, args, data):
    fd = _stdin_file(ctx, data)
    try:
        return _read_out(_mirror_call(ctx, m, args, stdin_fd=fd)).decode("utf-8", "replace").strip()
    finally:
        os.close(fd)


def _commit_tree(ctx, m, tree, label):
    return _call_in(ctx, m, ["commit-tree", tree, "-m", label], b"") if False else \
        _read_out(_mirror_call(ctx, m, ["commit-tree", tree, "-m", label])).decode().strip()


def wrap(ctx, m, types):
    """Wrap blobs and trees no commit reaches (ref-tip, orphan, D objects) into synthetic root commits.
    Blobs go into trees of at most 1000 entries named by the full object id; trees are used directly."""
    commits = sorted(o for o, t in types.items() if t == "commit")
    seen = set()
    if commits:
        seen = set(_call_in(ctx, m, ["rev-list", "--objects", "--no-object-names", "--stdin"],
                            ("\n".join(commits) + "\n").encode()).split("\n"))
    loose_blobs = sorted(o for o, t in types.items() if t == "blob" and o not in seen)
    loose_trees = sorted(o for o, t in types.items() if t == "tree" and o not in seen)
    refs = []
    n = 0
    for i in range(0, len(loose_blobs), WRAP_BATCH):
        chunk = loose_blobs[i:i + WRAP_BATCH]
        entries = "".join("100644 blob %s\t%s\n" % (b, b) for b in chunk).encode()
        tree = _call_in(ctx, m, ["mktree"], entries)
        refs.append(("refs/scan/wrap/%d" % n, _commit_tree(ctx, m, tree, "wrap blobs")))
        n += 1
    for t in loose_trees:
        refs.append(("refs/scan/wrap/%d" % n, _commit_tree(ctx, m, t, "wrap tree")))
        n += 1
    if refs:
        _call_in(ctx, m, ["update-ref", "--stdin"], "".join("create %s %s\n" % (r, c) for r, c in refs).encode())
    return {"wrapped_blobs": len(loose_blobs), "wrapped_trees": len(loose_trees), "wrap_refs": len(refs)}


def _cat_batch(ctx, m, ids):
    """git cat-file --batch over ids (stdin from a file); returns [(oid, type, bytes)] with every reply checked."""
    if not ids:
        return []
    path = _mirror_call(ctx, m, ["cat-file", "--batch"], stdin_fd=_stdin_file(ctx, ("\n".join(ids) + "\n").encode()))
    data = _read_out(path)
    out, pos = [], 0
    for want in ids:
        nl = data.index(b"\n", pos)
        hdr = data[pos:nl].decode().split(" ")
        if len(hdr) != 3 or hdr[0] != want:
            raise EngineError("mirror-call-error", "cat-file reply does not match the request")
        size = int(hdr[2])
        out.append((want, hdr[1], data[nl + 1:nl + 1 + size]))
        pos = nl + 1 + size + 1
    return out


def _tree_names(raw, fmt_len):
    """Entry names of a raw tree object: `<mode> <name>\\0<id bytes>` repeated."""
    pos, names = 0, []
    while pos < len(raw):
        sp = raw.index(b" ", pos)
        nul = raw.index(b"\0", sp)
        names.append(raw[sp + 1:nul].decode("utf-8", "surrogateescape"))
        pos = nul + 1 + fmt_len
    return names


def _clean_line(text):
    return text.replace("\r", "\\r")


def _shards(records, limit):
    """Pack record lines (already prefixed) into shards of at most `limit` bytes (a record is never split)."""
    shard, size, out = [], 0, []
    for rec in records:
        b = len(rec.encode("utf-8", "surrogateescape")) + 1
        if shard and size + b > limit:
            out.append(shard)
            shard, size = [], 0
        shard.append(rec)
        size += b
    if shard:
        out.append(shard)
    return out


def dump_meta(ctx, m, types, d_fmt, ref_rows):
    """Dump what no diff shows: commit and tag objects (selected by TYPE), every tree's entry names, ref names, and the
    UTF-8 re-encoding of messages that declare an encoding. Every record line starts with the source object id.
    ref_rows: [(oid, refname)] of the source refs. Shards of dump_shard_bytes as meta/<kind>-<nnnn>.txt, one synthetic
    commit per kind under refs/scan/dump/<kind>."""
    limit = ctx.budgets.dump_shard_bytes
    id_len = 32 if d_fmt == "sha256" else 20
    kinds = {"commits": [], "tags": [], "treenames": [], "refnames": [], "reencoded": []}
    ids = sorted(o for o, t in types.items() if t in ("commit", "tag", "tree"))
    for i in range(0, len(ids), 5000):
        for oid, typ, raw in _cat_batch(ctx, m, ids[i:i + 5000]):
            if typ in ("commit", "tag"):
                text = raw.decode("utf-8", "surrogateescape")
                kinds["commits" if typ == "commit" else "tags"].extend(
                    "%s %s" % (oid, _clean_line(ln)) for ln in text.split("\n"))
                head, _sep, body = raw.partition(b"\n\n")
                for hl in head.split(b"\n"):
                    if hl.startswith(b"encoding ") and hl[9:].strip().lower() not in (b"utf-8", b"utf8"):
                        try:
                            u = raw.decode(hl[9:].strip().decode("ascii"), "replace")
                        except (LookupError, UnicodeDecodeError):
                            u = raw.decode("latin-1")
                        kinds["reencoded"].extend("%s %s" % (oid, _clean_line(ln)) for ln in u.split("\n"))
            else:
                for nm in _tree_names(raw, id_len):
                    kinds["treenames"].append("%s %s" % (oid, _clean_line(nm.replace("\n", "\\n"))))
    for oid, ref in ref_rows:
        kinds["refnames"].append("%s %s" % (oid, ref))
    refs, made = [], {}
    for kind, recs in kinds.items():
        if not recs:
            continue
        entries = b""
        for n, shard in enumerate(_shards(recs, limit)):
            blob = _call_in(ctx, m, ["hash-object", "-w", "--stdin"], ("\n".join(shard) + "\n").encode("utf-8", "surrogateescape"))
            entries += ("100644 blob %s\t%s-%04d.txt\n" % (blob, kind, n)).encode()
        meta = _call_in(ctx, m, ["mktree"], entries)
        root = _call_in(ctx, m, ["mktree"], ("040000 tree %s\tmeta\n" % meta).encode())
        refs.append(("refs/scan/dump/%s" % kind, _commit_tree(ctx, m, root, "dump " + kind)))
        made[kind] = len(recs)
    if refs:
        _call_in(ctx, m, ["update-ref", "--stdin"], "".join("create %s %s\n" % (r, c) for r, c in refs).encode())
    return made


# ---------------------------------------------------------------------------------------------------------------
# T13: needles (design 4.11). Planted in every run and scanned in the same invocation; each kind names its target
# rule id; values are random per run and per needle and are calibrated with the real scanner before planting.
# ---------------------------------------------------------------------------------------------------------------
import secrets as _secrets
import string as _string

_ALNUM = _string.ascii_letters + _string.digits
# value family -> (target rule id, one-line shape used by the calibration run)
VALUE_FAMILIES = {"ghp": ("github-pat", 'token = "%s"'), "ghu": ("github-app-token", 'token = "%s"'),
                  "generic": ("generic-api-key", 'api_key = "%s"')}
HISTORY_KINDS = ("add-del", "msg", "hdr", "tag", "refblob", "reftree", "orphan", "pathname", "enc", "gitlink-blob",
                 "path-bb", "path-octokit", "line-allow-mount", "line-allow-import", "inline-allow", "neg", "nul", "big")
DIR_KINDS = ("path-bb", "path-octokit", "line-allow-mount", "line-allow-import", "inline-allow", "neg", "nul", "big",
             "plain-sub")
# kinds of design 4.11 not implemented yet (owed, reported by the task list): evil-merge, tc-l2f, tc-f2l, symlink,
# attr-info, attr-tree, tconv, mergetag, author, tagger, tagchain, refname, note, replace, path-pdf/png/gosum/lock/
# nodemod/cfg, alt.
NEEDLE_OWED = ("evil-merge", "tc-l2f", "tc-f2l", "symlink", "attr-info", "attr-tree", "tconv", "mergetag", "author",
               "tagger", "tagchain", "refname", "note", "replace", "path-pdf", "path-png", "path-gosum", "path-lock",
               "path-nodemod", "path-cfg", "alt")
NEEDLE_PLAIN = "plain-token"


def _rand_value(family):
    if family == "ghp":
        return "ghp_" + "".join(_secrets.choice(_ALNUM) for _ in range(36))  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity
    if family == "ghu":
        return "ghu_" + "".join(_secrets.choice(_ALNUM) for _ in range(36))  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity
    return "".join(_secrets.choice(_ALNUM) for _ in range(32))  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity


@dataclass
class Needle:
    kind: str
    values: dict            # value -> expected RuleID
    expect_found: bool = True
    ids: set = field(default_factory=set)      # object ids that carry the needle (history mode)
    path: str = ""                              # relative path (dir mode)
    ref: str = ""


@dataclass
class NeedleSet:
    mode: str
    needles: list
    calibrations: int = 0
    dirname: str = ""

    def all_ids(self):
        out = set()
        for n in self.needles:
            out |= n.ids
        return out

    def all_values(self):
        return {v for n in self.needles for v in n.values}


def calibrated_value(family, calibrate, shape=None, tries=5):
    """Draw a value, check it with `calibrate(text) -> (rc, [findings])` (the real scanner, `stdin` mode, the common
    flags): rc 9, exactly one finding, RuleID == the family's target. Regenerate up to `tries` times, else ERROR."""
    rule, line = VALUE_FAMILIES[family]
    for _ in range(tries):
        v = _rand_value(family)
        rc, found = calibrate((shape or line) % v)
        if rc == 9 and len(found) == 1 and found[0].get("RuleID") == rule:
            return v
    raise EngineError("needle-calibration", family)


def _hash_obj(ctx, m, typ, data):
    return _call_in(ctx, m, ["hash-object", "-t", typ, "-w", "--stdin", "--literally"], data)


def _tree_obj(ctx, m, entries):
    """entries: {path: (mode, oid)} -> tree oid (nested trees, git order)."""
    def build(items):
        direct, sub = {}, {}
        for pth, (mode, oid) in items.items():
            head_, _, rest = pth.partition("/")
            if rest:
                sub.setdefault(head_, {})[rest] = (mode, oid)
            else:
                direct[head_] = (mode, oid)
        rows = []
        for name, (mode, oid) in direct.items():
            rows.append((name.encode() + (b"/" if mode == "40000" else b""), mode, name, bytes.fromhex(oid)))
        for name, inner in sub.items():
            rows.append((name.encode() + b"/", "40000", name, bytes.fromhex(_tree_obj_raw(ctx, m, build(inner)))))
        rows.sort(key=lambda r: r[0])
        return b"".join(("%s %s" % (mode, name)).encode() + b"\0" + raw for _k, mode, name, raw in rows)
    return _tree_obj_raw(ctx, m, build(entries))


def _tree_obj_raw(ctx, m, raw):
    return _hash_obj(ctx, m, "tree", raw) if isinstance(raw, bytes) else raw


def _commit_obj(ctx, m, tree, msg, parents=(), author="a <a@x> 1 +0000", extra=""):
    body = "tree %s\n" % tree + "".join("parent %s\n" % p for p in parents)
    body += "author %s\ncommitter a <a@x> 1 +0000\n%s\n%s\n" % (author, extra, msg)
    return _hash_obj(ctx, m, "commit", body.encode())


def plant_needles(ctx, mode, calibrate, m=None, tree=None):
    """mode "history": plant under refs/scan/needle/* in the mirror `m` (before wrap/dump, so those see them);
    mode "dir": write files under `<tree>/.scan-needles-<random>/` (the name must be absent in the source tree).
    Returns a NeedleSet. Every value is calibrated; the neg needle is the one that must stay absent."""
    cal = [0]

    def cv(family):
        cal[0] += 1
        return calibrated_value(family, calibrate)

    def gen_values(kind):
        if kind == "path-octokit":
            return {cv("ghp"): "github-pat", cv("ghu"): "github-app-token"}
        fam = {"path-bb": "generic", "line-allow-mount": "generic", "line-allow-import": "generic",
               "plain-sub": "ghp"}.get(kind, "ghp")
        v = cv(fam)
        return {v: VALUE_FAMILIES[fam][0]}

    texts = {}   # kind -> (path, content bytes)
    needles = []
    kinds = HISTORY_KINDS if mode == "history" else DIR_KINDS
    for kind in kinds:
        vals = gen_values(kind) if kind != "neg" else {}
        v1 = next(iter(vals), "")
        if kind == "add-del":
            content = None
        elif kind == "path-bb":
            texts[kind] = ("x.bb", ('SRC_APIKEY = "%s"\n' % v1).encode())
        elif kind == "path-octokit":
            a, b = list(vals)
            texts[kind] = ("@octokit/auth-token/README.md", ('token = "%s"\ntoken = "%s"\n' % (a, b)).encode())
        elif kind == "line-allow-mount":
            texts[kind] = ("cfg/mount.txt", ('api_key = "%s" # --mount=type=secret,\n' % v1).encode())
        elif kind == "line-allow-import":
            texts[kind] = ("cfg/imp.js", ("secret_token = \"%s\"; import { a } from 'b'\n" % v1).encode())
        elif kind == "inline-allow":
            texts[kind] = ("cfg/allow.txt", ('token = "%s" # gitleaks:allow\n' % v1).encode())
        elif kind == "neg":
            texts[kind] = ("cfg/neg.txt", b'api_key = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"\n')
        elif kind == "nul":
            texts[kind] = ("bin/nul.dat", b"\0\0\0" + ('token = "%s"\n' % v1).encode())
        elif kind == "big":
            texts[kind] = ("big/big.txt", b"filler line of text\n" * 70000 + ('token = "%s"\n' % v1).encode())
        elif kind == "plain-sub":
            texts[kind] = ("sub/a.txt", ('token = "%s"\n' % v1).encode())
        needles.append(Needle(kind, vals, expect_found=(kind != "neg")))
    ns = NeedleSet(mode, needles, calibrations=0)
    if mode == "dir":
        if tree is None:
            raise EngineError("internal", "dir needles need a tree")
        name = ".scan-needles-" + "".join(_secrets.choice(_string.ascii_lowercase) for _ in range(10))  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity
        if os.path.lexists(os.path.join(tree, name)):
            raise EngineError("needle-calibration", "needle dir name present in the source tree")
        ns.dirname = name
        for n in needles:
            rel, data = texts[n.kind]
            full = os.path.join(tree, name, n.kind, rel)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "wb") as fh:
                fh.write(data)
            n.path = "%s/%s/%s" % (name, n.kind, rel)
        ns.calibrations = cal[0]
        return ns
    if m is None:
        raise EngineError("internal", "history needles need a mirror")
    refs = []
    for n in needles:
        k = n.kind
        v1 = next(iter(n.values), "")
        ref = "refs/scan/needle/" + k
        if k == "add-del":
            b = _hash_obj(ctx, m, "blob", ('token = "%s"\n' % v1).encode())
            t1 = _tree_obj(ctx, m, {"ad/secret.txt": ("100644", b)})
            c1 = _commit_obj(ctx, m, t1, "add")
            t0 = _tree_obj(ctx, m, {"ad/keep.txt": ("100644", _hash_obj(ctx, m, "blob", b"k\n"))})
            c2 = _commit_obj(ctx, m, t0, "del", parents=(c1,))
            n.ids |= {c1, c2, b}
            refs.append((ref, c2))
        elif k in texts:
            rel, data = texts[k]
            b = _hash_obj(ctx, m, "blob", data)
            t = _tree_obj(ctx, m, {rel: ("100644", b)})
            c = _commit_obj(ctx, m, t, "needle " + k)
            n.ids |= {c, b}
            refs.append((ref, c))
        elif k == "msg":
            t = _tree_obj(ctx, m, {"m.txt": ("100644", _hash_obj(ctx, m, "blob", b"m\n"))})
            c = _commit_obj(ctx, m, t, 'msg token = "%s"' % v1)
            n.ids |= {c}
            refs.append((ref, c))
        elif k == "hdr":
            t = _tree_obj(ctx, m, {"h.txt": ("100644", _hash_obj(ctx, m, "blob", b"h\n"))})
            c = _commit_obj(ctx, m, t, "hdr", author='token = "%s" <a@x> 1 +0000' % v1)
            n.ids |= {c}
            refs.append((ref, c))
        elif k == "enc":
            t = _tree_obj(ctx, m, {"e.txt": ("100644", _hash_obj(ctx, m, "blob", b"e\n"))})
            c = _commit_obj(ctx, m, t, 'enc token = "%s"' % v1, extra="encoding ISO-8859-1\n")
            n.ids |= {c}
            refs.append((ref, c))
        elif k == "tag":
            t = _tree_obj(ctx, m, {"t.txt": ("100644", _hash_obj(ctx, m, "blob", b"t\n"))})
            c = _commit_obj(ctx, m, t, "tagged")
            tg = _hash_obj(ctx, m, "tag", ("object %s\ntype commit\ntag nt\ntagger a <a@x> 1 +0000\n\ntag token = \"%s\"\n" % (c, v1)).encode())
            n.ids |= {tg}
            refs.append((ref + "-c", c))
            refs.append((ref, tg))
        elif k == "refblob":
            b = _hash_obj(ctx, m, "blob", ('token = "%s"\n' % v1).encode())
            n.ids |= {b}
            refs.append((ref, b))
        elif k == "reftree":
            b = _hash_obj(ctx, m, "blob", ('token = "%s"\n' % v1).encode())
            t = _tree_obj(ctx, m, {"rt.txt": ("100644", b)})
            n.ids |= {t, b}
            refs.append((ref, t))
        elif k == "orphan":
            n.ids |= {_hash_obj(ctx, m, "blob", ('token = "%s"\n' % v1).encode())}
        elif k == "pathname":
            b = _hash_obj(ctx, m, "blob", b"p\n")
            t = _tree_obj(ctx, m, {"pn/token_%s.txt" % v1: ("100644", b)})
            c = _commit_obj(ctx, m, t, "pathname")
            n.ids |= {c, t}
            refs.append((ref, c))
        elif k == "gitlink-blob":
            b = _hash_obj(ctx, m, "blob", ('token = "%s"\n' % v1).encode())
            t = _tree_obj(ctx, m, {"gl": ("160000", b)})
            c = _commit_obj(ctx, m, t, "gitlink")
            n.ids |= {c, b}
            refs.append((ref, c))
        elif k == "neg":
            pass
        n.ref = ref
    # neg needle: its files are planted by the generic branch above (texts["neg"]); handled there
    uniq = {}
    for r, o in refs:
        uniq[r] = o
    if uniq:
        _call_in(ctx, m, ["update-ref", "--stdin"], "".join("update %s %s\n" % (r, o) for r, o in uniq.items()).encode())
    ns.calibrations = cal[0]
    return ns


def check_needles(findings, ns, class_of=None):
    """findings: the raw finding dicts (unredacted, in memory). Returns the findings without needle findings.
    Missing needle -> EngineError needle-missing:<kind>; wrong RuleID / wrong class / neg found ->
    needle-misclassified:<kind>."""
    def hit(n):
        out = []
        for f in findings:
            sec, mat = f.get("Secret", ""), f.get("Match", "")
            for v in n.values:
                if v and (v == sec or v in mat or v in f.get("Line", "")):
                    out.append((f, v))
        return out
    needle_ids = []
    for n in ns.needles:
        found = hit(n)
        if n.kind == "neg":
            na = [f for f in findings if "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" in (f.get("Secret", "") + f.get("Match", ""))]
            if na:
                raise EngineError("needle-misclassified:neg", "neg needle was found")
            continue
        if not found:
            raise EngineError("needle-missing:" + n.kind)
        for v, rule in n.values.items():
            rules = {f.get("RuleID") for f, vv in found if vv == v}
            if not rules:
                raise EngineError("needle-missing:" + n.kind)
            if rule not in rules:
                raise EngineError("needle-misclassified:" + n.kind, "rule %s" % sorted(rules))
        if class_of is not None:
            for f, _v in found:
                if class_of(f) != "needle":
                    raise EngineError("needle-misclassified:" + n.kind, "class %s" % class_of(f))
        needle_ids.extend(id(f) for f, _v in found)
    drop = set(needle_ids)
    return [f for f in findings if id(f) not in drop]


# ---------------------------------------------------------------------------------------------------------------
# T14: one scanner contract for every mode (design 4.7).
# ---------------------------------------------------------------------------------------------------------------
HISTORY_LOG_OPTS = "--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames"
GL_MODES = ("history", "dir", "stdin")


@dataclass
class GitleaksResult:
    mode: str
    argv: list
    cwd: str
    rc: int
    killed_reason: str
    timed_out: bool
    stdout_path: str
    stderr_path: str
    report_path: str
    stdout_bytes: int
    stderr_bytes: int
    wall_s: float
    peak_rss_mb: float


def gitleaks_argv(gl_bin, mode, config, ignore, report, target=None):
    """The one argv builder: common flags of 4.7 for every mode; never --redact, never --max-target-megabytes,
    never -v/--verbose, never a config from the environment."""
    if mode not in GL_MODES:
        raise EngineError("internal", "unknown gitleaks mode %s" % mode)
    common = ["--no-banner", "--no-color", "-l", "warn", "-c", config, "-i", ignore, "--ignore-gitleaks-allow",
              "--exit-code", "9", "--report-format", "json", "--report-path", report]
    if mode == "history":
        if not target:
            raise EngineError("internal", "history mode needs the mirror path")
        return [gl_bin, "git", target] + common + ["--log-opts", HISTORY_LOG_OPTS]
    if mode == "dir":
        return [gl_bin, "dir", "."] + common
    return [gl_bin, "stdin"] + common


def run_gitleaks(ctx, gl_bin, mode, config, work, *, target=None, tree=None, ignore=None, stdin_text=None):
    """Run the scanner once. history: target = mirror path, cwd = the empty 0700 dir; dir: cwd = `tree` (the staged
    root), target `.`; stdin: calibration. The raw report goes to <work>/raw/report.json (0700 dir); a stale report is
    removed first. The environment is the base env of 4.1 (no GITLEAKS_*, PATH = trusted git dir + system dirs)."""
    raw = os.path.join(work, "raw")
    os.makedirs(raw, mode=0o700, exist_ok=True)
    os.chmod(raw, 0o700)
    ctx.counter += 1
    report = os.path.join(raw, "report.%d.json" % ctx.counter)
    for stale in (report,):
        try:
            os.unlink(stale)
        except FileNotFoundError:
            pass
    if ignore is None:
        ignore = os.path.join(raw, "empty.ignore")
        fd = os.open(ignore, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        os.close(fd)
    argv = gitleaks_argv(gl_bin, mode, config, ignore, report, target)
    if mode == "dir":
        if not tree:
            raise EngineError("internal", "dir mode needs the staged tree")
        cwd = tree
    else:
        cwd = ctx.empty
    out = os.path.join(raw, "gl.%d.out" % ctx.counter)
    err = os.path.join(raw, "gl.%d.err" % ctx.counter)
    sfd = None
    if mode == "stdin":
        sfd = _stdin_file(ctx, (stdin_text or "").encode())
    env = runner.base_env(ctx.git, ctx.home, cwd)
    try:
        res = runner.run(argv, cwd=cwd, env=env, timeout_s=ctx.budgets.gitleaks_s, stdin_fd=sfd, stdout_path=out,
                         stderr_path=err, max_stdout_bytes=1 << 20, max_rss_mb=ctx.budgets.gitleaks_rss_mb,
                         free_space_watch=(ctx.scratch, ctx.budgets.disk_floor_bytes))
    finally:
        if sfd is not None:
            os.close(sfd)
    if res.internal:
        raise runner.EngineInternal(res.internal)
    return GitleaksResult(mode, argv, cwd, res.rc, res.killed_reason or "", bool(res.timed_out), out, err, report,
                          res.stdout_bytes, res.stderr_bytes, res.wall_s, res.peak_rss_mb)


# ---------------------------------------------------------------------------------------------------------------
# T15: result validation, closed table G1-G9 (design 4.7). G8/G9 (classification) are T16.
# ---------------------------------------------------------------------------------------------------------------
REPORT_KEYS = ("RuleID", "Description", "StartLine", "EndLine", "StartColumn", "EndColumn", "Match", "Secret", "File",
               "SymlinkFile", "Commit", "Entropy", "Author", "Email", "Date", "Message", "Tags", "Fingerprint")
_CSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
_WRN = re.compile(r"^\d{1,2}:\d{2}(AM|PM) WRN leaks found: (\d+)$")
_MAX_REPORT = 1 << 30


@dataclass
class Validated:
    findings: list      # raw finding dicts (unredacted; stay in memory / $WORK)
    n: int
    rc: int


def _clean_lines(path):
    text = _read_out(path).decode("utf-8", "replace")
    return [ln for ln in _CSI.sub("", text).split("\n") if ln.strip() != ""]


def validate(res):
    """G1-G7 of design 4.7 in table order (first match wins). Returns Validated or raises EngineError."""
    if res.timed_out or res.killed_reason:
        raise EngineError("budget-disk" if res.killed_reason == "disk" else "budget-gitleaks", res.killed_reason or "timeout")
    out_lines = _clean_lines(res.stdout_path)
    err_lines = _clean_lines(res.stderr_path)
    wrn_n = None
    if out_lines or len(err_lines) > 1:
        raise EngineError("scanner-error", "unexpected scanner output")
    if err_lines:
        mm = _WRN.match(err_lines[0])
        if not mm:
            raise EngineError("scanner-error", "stderr is not the leaks line")
        wrn_n = int(mm.group(2))
    if res.rc not in (0, 9):
        raise EngineError("scanner-error", "rc %s" % res.rc)
    try:
        if os.path.getsize(res.report_path) > _MAX_REPORT:
            raise ValueError("report too large")
        with open(res.report_path, "rb") as fh:   # engine-written report in $WORK, not a source path
            data = json.loads(fh.read().decode("utf-8"))
    except (OSError, ValueError):
        raise EngineError("scanner-report-invalid", "report missing or not JSON")
    if not isinstance(data, list):
        raise EngineError("scanner-report-invalid", "report is not an array")
    if res.rc == 0:
        raise EngineError("scanner-report-inconsistent", "rc 0 with needles planted")
    if wrn_n is None or not data or wrn_n != len(data):
        raise EngineError("scanner-report-inconsistent", "WRN line and report disagree")
    for f in data:
        if not isinstance(f, dict) or any(k not in f for k in REPORT_KEYS):
            raise EngineError("scanner-report-invalid", "finding without the 18 keys")
    return Validated(data, len(data), res.rc)


# ---------------------------------------------------------------------------------------------------------------
# T16: classification, suppression, redaction, dedup (design 4.10, 4.8).
# ---------------------------------------------------------------------------------------------------------------
_OID = re.compile(r"^[0-9a-f]{40}([0-9a-f]{24})?$")
CLASSES = ("src", "orphan", "wrap", "meta", "alternate", "needle")


@dataclass
class Classifier:
    """Per-namespace sets of the mirror, built once per run (rev-list --objects --glob per namespace)."""
    m: object
    reach: dict            # namespace -> set of object ids reachable from refs/scan/<ns>/*
    wrap_commits: set
    dump_commits: set
    orphan_tips: set
    needle_ids: set
    alt_ids: set
    o_src: set
    types: dict


def build_classifier(ctx, m, needle_ids, alt_ids, o_src, types):
    reach = {ns: mirror_reach(ctx, m, "refs/scan/%s/*" % ns) for ns in ("src", "orphan", "alt", "needle")}
    wrap_c = {o for o in mirror_reach(ctx, m, "refs/scan/wrap/*") if types.get(o) == "commit"}
    dump_c = {o for o in mirror_reach(ctx, m, "refs/scan/dump/*") if types.get(o) == "commit"}
    path = _mirror_call(ctx, m, ["for-each-ref", "--format=%(objectname)", "refs/scan/orphan/"])
    tips = set(x for x in _read_out(path).decode().split("\n") if x)
    return Classifier(m, reach, wrap_c, dump_c, tips, set(needle_ids), set(alt_ids), set(o_src), types)


def _mirror_blob(ctx, m, spec):
    return _read_out(_mirror_call(ctx, m, ["cat-file", "blob", spec]))


def classify(ctx, findings, cl, mode="history", staged_root_names=None, needle_dir=""):
    """Add `class` and `source_id` to every finding (in place) and return the list. A finding that maps to no
    class raises ERROR finding-unmapped (never dropped)."""
    for f in findings:
        if mode == "dir":
            fl = f.get("File", "")
            if not fl or fl.startswith("/") or fl.split("/")[0] in ("", "..") or ".." in fl.split("/"):
                raise EngineError("finding-unmapped", "path outside the staged tree")
            f["class"] = "needle" if needle_dir and fl.split("/")[0] == needle_dir else "src"
            f["source_id"] = fl
            continue
        commit, fl = f.get("Commit", ""), f.get("File", "")
        if not _OID.match(commit or ""):
            raise EngineError("finding-unmapped", "finding without a commit id")
        sid, cls = None, None
        if commit in cl.dump_commits:
            line_no = int(f.get("StartLine", 0))
            blob = _mirror_blob(ctx, cl.m, "%s:%s" % (commit, fl))
            lines = blob.decode("utf-8", "surrogateescape").split("\n")
            prefix = lines[line_no - 1].split(" ", 1)[0] if 1 <= line_no <= len(lines) else ""
            if not _OID.match(prefix) or prefix not in cl.types:
                raise EngineError("finding-unmapped", "dump line without an object id prefix")
            sid, cls = prefix, "meta"
        elif commit in cl.wrap_commits:
            if _OID.match(fl or "") and fl in cl.types:
                sid = fl
            else:
                tree = _read_out(_mirror_call(ctx, cl.m, ["rev-parse", commit + "^{tree}"])).decode().strip()
                if cl.types.get(tree) != "tree" or not fl:
                    raise EngineError("finding-unmapped", "wrapper finding without an object id")
                sid = tree      # a directly wrapped tree: the wrapped object is the tree, File a path inside it
            cls = "wrap"
        elif commit in cl.reach["needle"]:
            sid, cls = commit, "needle"
        elif commit in cl.reach["src"]:
            sid, cls = commit, "src"
        elif commit in cl.reach["orphan"]:
            sid, cls = commit, "orphan"
        elif commit in cl.reach["alt"]:
            sid, cls = commit, "alternate"
        else:
            raise EngineError("finding-unmapped", "commit not reachable from any refs/scan ref")
        if cls in ("wrap", "meta"):
            if sid in cl.needle_ids:
                cls = "needle"
            elif sid in cl.alt_ids:
                cls = "alternate"
            elif sid in cl.orphan_tips:
                cls = "orphan"
        if cls == "alternate" and sid not in cl.alt_ids and commit not in cl.reach["alt"]:
            cls = "src"
        f["class"], f["source_id"] = cls, sid
    return findings


def load_object_allow(path, o_src):
    """TSV `<object id>\t<rule id>\t<reason>`; returns (rows, stale) where stale = ids not in O_src."""
    rows, stale = [], []
    with open(path, "r", encoding="utf-8") as fh:   # reviewed operator file, read once
        for n, line in enumerate(fh.read().split("\n"), 1):
            if not line.strip() or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) != 3 or not _OID.match(parts[0]) or not parts[1] or not parts[2].strip():
                raise EngineError("config-object-allow", "line %d" % n)
            rows.append((parts[0], parts[1], parts[2]))
            if parts[0] not in o_src:
                stale.append(parts[0])
    return rows, stale


def apply_suppression(findings, allow_rows):
    """Object-id allow list: the only way to suppress orphan / wrap / meta / alternate findings. A row matches when the
    mapped source object id AND the rule id are equal. `src` and `needle` findings are never suppressed here."""
    allowed = {(o, r) for o, r, _w in allow_rows}
    keep, supp = [], []
    for f in findings:
        if f.get("class") in ("orphan", "wrap", "meta", "alternate") and (f.get("source_id"), f.get("RuleID")) in allowed:
            supp.append(f)
        else:
            keep.append(f)
    return keep, supp


_STR_FIELDS = ("Description", "Match", "Secret", "File", "SymlinkFile", "Commit", "Author", "Email", "Date", "Message",
               "Fingerprint", "Line")


def redact_and_dedup(findings):
    """Group by (RuleID, sha256(secret), source object id); build the evidence copy with every occurrence of the secret
    string replaced by REDACTED in every string field. The hash never leaves the in-memory structure returned as
    `hashes`; callers keep it in $WORK only. Returns (groups, hashes)."""
    groups, order, hashes = {}, [], {}
    for f in findings:
        secret = f.get("Secret") or f.get("Match") or ""
        h = hashlib.sha256(secret.encode("utf-8", "surrogateescape")).hexdigest()
        key = (f.get("RuleID"), h, f.get("source_id"))
        if key not in groups:
            ev = {}
            for k, v in f.items():
                if isinstance(v, str) and secret and k != "class" and k != "source_id":
                    v = v.replace(secret, "REDACTED")
                ev[k] = v
            ev["Secret"] = "REDACTED"
            ev["count"] = 0
            groups[key] = ev
            order.append(key)
            hashes[len(order)] = h
        groups[key]["count"] += 1
    out = []
    for n, key in enumerate(order, 1):
        g = groups[key]
        g["group"] = n
        out.append(g)
    return out, hashes


# ---------------------------------------------------------------------------------------------------------------
# T17: optional log pre-run (design 4.7, last paragraph): the same `git log -p -U0 <opts>` gitleaks runs, stdout to
# /dev/null, stderr captured; rc 0 and empty stderr are required. History modes only; the second instrument for a
# stderr warning that makes gitleaks discard findings.
# ---------------------------------------------------------------------------------------------------------------
def prerun_log(ctx, m):
    ctx.counter += 1
    err = os.path.join(ctx.scratch, "prerun.%d.err" % ctx.counter)
    argv = [ctx.git, "-C", m.path, "log", "-p", "-U0"] + HISTORY_LOG_OPTS.split(" ")
    env = runner.base_env(ctx.git, ctx.home, ctx.empty)
    res = runner.run(argv, cwd=ctx.empty, env=env, timeout_s=ctx.budgets.gitleaks_s, stdin_fd=None, stdout_path="/dev/null",
                     stderr_path=err, max_stdout_bytes=_BIG, max_rss_mb=ctx.budgets.gitleaks_rss_mb,
                     free_space_watch=(ctx.scratch, ctx.budgets.disk_floor_bytes))
    if res.internal:
        raise runner.EngineInternal(res.internal)
    if res.killed_reason == "disk":
        raise EngineError("budget-disk")
    if res.timed_out or res.killed_reason:
        raise EngineError("budget-gitleaks", res.killed_reason or "timeout")
    if res.rc != 0 or res.stderr_bytes:
        raise EngineError("scanner-error", "log pre-run: rc %s, %d stderr bytes" % (res.rc, res.stderr_bytes))
    return True



# ---------------------------------------------------------------------------------------------------------------
# T18: verdict, precedence (D2) and the continuation after INCONCLUSIVE (design sections 4.13 and 5).
# ---------------------------------------------------------------------------------------------------------------
INCONCLUSIVE_REASONS = frozenset((
    "transfer-error", "readback-mismatch", "superset-violation", "closure-violation", "shallow-source",
    "source-changing", "source-storage-inconsistent", "source-foreign-owner", "source-call-stderr", "source-call-error",
    "partial-clone-missing", "object-format-mismatch", "tag-chain-limit", "mirror-call-error", "budget-source-call",
    "budget-worktrees", "budget-fetch", "budget-mirror-call", "budget-mirror-calls", "budget-gitleaks",
    "budget-object-size", "budget-total-bytes", "budget-disk", "budget-run-total"))
ERROR_REASONS = frozenset((
    "usage", "config-untrusted", "config-budget", "config-object-allow", "scanner-missing", "scanner-error",
    "scanner-report-invalid", "scanner-report-inconsistent", "finding-unmapped", "needle-calibration", "internal"))
FAIL_REASONS = frozenset(("replace-refs", "noncommit-refs", "keys-found"))   # H front end only: a finding to classify by hand
INCONCLUSIVE_FAMILIES = ("source-file-irregular:", "needle-missing:")
ERROR_FAMILIES = ("needle-misclassified:",)
FAIL_CLASSES = ("src", "orphan", "wrap", "meta")
ALL_CLASSES = FAIL_CLASSES + ("alternate",)


def reason_level(reason):
    """"ERROR" | "INCONCLUSIVE" | None (not in the closed set of section 5)."""
    if reason in FAIL_REASONS:
        return "FAIL"
    if reason in ERROR_REASONS or any(reason.startswith(f) and len(reason) > len(f) for f in ERROR_FAMILIES):
        return "ERROR"
    if reason in INCONCLUSIVE_REASONS or any(reason.startswith(f) and len(reason) > len(f) for f in INCONCLUSIVE_FAMILIES):
        return "INCONCLUSIVE"
    return None


@dataclass
class Outcome:
    reasons: list = field(default_factory=list)     # [(reason, detail)] in the order raised
    counts: dict = field(default_factory=dict)      # class -> findings after suppression (needles excluded)
    info: dict = field(default_factory=dict)        # PASS line facts
    groups: list = field(default_factory=list)      # redacted evidence groups
    alt_fail: bool = False
    stopped: str = ""                               # stage at which the run stopped (4.13), "" when it ran through

    def add(self, reason, detail=""):
        self.reasons.append((reason, detail))


def _h_code(reason):
    if reason == "usage" or reason.startswith("config-"):
        return 2
    if reason == "scanner-missing":
        return 4
    if reason == "internal":
        return 7
    return 6


def verdict(o, front="S"):
    """-> (exit, lines). Precedence ERROR > FAIL > INCONCLUSIVE > PASS; every applicable REASON line is printed; an
    unclassified reason is itself an ERROR `internal` (the set is closed)."""
    reasons = list(o.reasons)
    for r, d in list(reasons):
        if reason_level(r) is None:
            reasons.append(("internal", "unclassified reason %s" % r))
    errs = [r for r, _d in reasons if reason_level(r) == "ERROR"]
    incs = [r for r, _d in reasons if reason_level(r) == "INCONCLUSIVE"]
    counts = {c: int(o.counts.get(c, 0)) for c in ALL_CLASSES}
    fails = (sum(counts[c] for c in FAIL_CLASSES) + (counts["alternate"] if o.alt_fail else 0)
             + sum(1 for r, _d in reasons if reason_level(r) == "FAIL"))
    if errs:
        v = "ERROR"
    elif fails:
        v = "FAIL"
    elif incs:
        v = "INCONCLUSIVE"
    else:
        v = "PASS"
    if front == "H":
        code = {"PASS": 0, "FAIL": 1, "INCONCLUSIVE": 3}.get(v) if v != "ERROR" else _h_code(errs[0])
    else:
        code = {"PASS": 0, "FAIL": 1, "ERROR": 2, "INCONCLUSIVE": 3}[v]
    lines = ["VERDICT: %s" % v]
    seen = set()
    for r, _d in reasons:
        if r not in seen:
            seen.add(r)
            lines.append("REASON: %s" % r)
    if fails:
        lines.append("REASON: findings %s" % " ".join("%s=%d" % (c, counts[c]) for c in ALL_CLASSES))
    if v == "PASS":
        lines.append("REASON: ok")
    for r, d in reasons:
        if d:
            lines.append("DETAIL: %s: %s" % (r, d))
    if "alternate" in o.counts or o.alt_fail:
        lines.append("ALTERNATE-FINDINGS: %d" % counts["alternate"])
    if v == "PASS":
        for k in sorted(o.info):
            lines.append("INFO: %s=%s" % (k, o.info[k]))
    return code, lines


def make_calibrator(ctx, gl_bin, config, work):
    """The calibrate callable of calibrated_value: the real scanner in stdin mode (4.11)."""
    def cal(text):
        res = run_gitleaks(ctx, gl_bin, "stdin", config, work, stdin_text=text)
        if res.rc != 9:
            return res.rc, []
        try:
            return 9, validate(res).findings
        except EngineError:
            return 9, []
    return cal


def _stop(o, e, stage):
    o.add(e.reason, e.detail)
    o.stopped = o.stopped or stage
    return o


def scan_history(ctx, path, gl_bin, config, work, *, ignore=None, object_allow=None, alt_fail=False, flag_refs=False):
    """The history read path end to end with the continuation table of 4.13. Returns an Outcome; never raises an
    EngineError (a stage that cannot continue is recorded and the run ends there)."""
    o = Outcome(alt_fail=alt_fail)
    m = None
    try:
        d = discover(ctx, path)
        refs = list_refs(ctx, d)
        objs = list_objects(ctx, d)
        size_inventory(ctx, objs)
        stores = list_stores(ctx, d)
        l_src = list_stored_ids(ctx, d, stores)
        snap1 = snapshot(ctx, d, stores)
        if flag_refs:
            if any(re.match(r"refs/(fetched/r\d+/)?replace/", r[2]) for r in refs):
                o.add("replace-refs", "a replace ref exists in the scanned history")
            if any(r[1] in ("blob", "tree") for r in refs):
                o.add("noncommit-refs", "a ref points straight at a blob or a tree")
        r_ids = [r[0] for r in refs] + sorted(parse_reflogs(ctx, d)) + sorted(parse_fetch_head(ctx, d))
    except EngineError as e:
        return _stop(o, e, "discovery")
    except runner.EngineInternal as e:
        o.add("internal", str(e))
        return o
    except Exception as e:      # R1-3: an unexpected exception is ERROR internal, never a traceback with exit 1 (type only: no value is echoed)
        o.add("internal", "unexpected %s" % type(e).__name__)
        return o
    try:
        m = init_mirror(ctx, d, disk_need(stores, objs))
        collect = []
        transfer(ctx, d, m, r_ids, objs, l_src=l_src, collect=collect)
        for r, det in collect:
            o.add(r, det)
        if d.shallow and not any(r == "shallow-source" for r, _ in o.reasons):
            o.add("shallow-source", "source repository is shallow")
        try:
            snap2 = snapshot(ctx, d, stores)
            compare_snapshots(snap1, snap2)
        except EngineError as e:
            o.add(e.reason, e.detail)
        reach = compute_reach(ctx, m)
        own, alt = ownership(objs, l_src, reach)
        ns = plant_needles(ctx, "history", make_calibrator(ctx, gl_bin, config, work), m=m)
        types = mirror_types(ctx, m)
        for step in (lambda: wrap(ctx, m, types),
                     lambda: dump_meta(ctx, m, mirror_types(ctx, m), d.fmt, [(x[0], x[2]) for x in refs])):
            try:
                step()
            except EngineError as e:
                if e.reason != "mirror-call-error":
                    raise
                o.add(e.reason, e.detail)
        types = mirror_types(ctx, m)
        prerun_log(ctx, m)
        res = run_gitleaks(ctx, gl_bin, "history", config, work, target=m.path, ignore=ignore)
        v = validate(res)
        cl = build_classifier(ctx, m, ns.all_ids() | mirror_reach(ctx, m, "refs/scan/needle/*"), alt, set(objs), types)
        findings = classify(ctx, v.findings, cl)
        try:
            findings = check_needles(findings, ns, class_of=lambda f: f.get("class"))
        except EngineError as e:
            if reason_level(e.reason) == "INCONCLUSIVE":
                o.add(e.reason, e.detail)
                findings = [f for f in findings if f.get("class") != "needle"]
            else:
                raise
        findings = [f for f in findings if f.get("class") != "needle"]
        stale = []
        if object_allow:
            rows, stale = load_object_allow(object_allow, set(objs))
            findings, _supp = apply_suppression(findings, rows)
        for f in findings:
            o.counts[f["class"]] = o.counts.get(f["class"], 0) + 1
        o.counts.setdefault("alternate", 0)
        o.groups, _hashes = redact_and_dedup(findings)
        o.info.update({"refs": len(refs), "objects": len(objs), "own": len(own), "alternate": len(alt),
                       "needles": len(ns.needles), "refs_sha": snap1["refs_sha"], "objs_sha": snap1["objs_sha"],
                       "object-allow-stale": len(stale), "inline-allow": "ignored"})
    except EngineError as e:
        _stop(o, e, "scan")
    except runner.EngineInternal as e:
        o.add("internal", str(e))
    except Exception as e:      # R1-3 (see the discovery stage of scan_history)
        o.add("internal", "unexpected %s" % type(e).__name__)
    return o


# ---------------------------------------------------------------------------------------------------------------
# T19: --no-git staging (design 4.8). The scanned directory is copied through the safe reader into $WORK/tree: every
# path component named `.git` is left out (history is the history mode's job), symlinks are not followed (listed),
# FIFOs / sockets / devices are not opened (listed as source-file-irregular), and the three scanner config file names
# at the staged root are renamed to <name>.scanned-as-content so gitleaks reads them as content, never as config.
# ---------------------------------------------------------------------------------------------------------------
STAGE_RENAME = (".gitleaksignore", ".gitleaks.toml", "gitleaks.toml")
_STAGE_BIG = 64 << 20  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity


@dataclass
class Staged:
    tree: str
    files: int = 0
    bytes: int = 0
    git_excluded: int = 0
    symlinks: list = field(default_factory=list)       # relative paths of symlinks left out
    irregular: list = field(default_factory=list)      # relative paths of FIFOs / sockets / devices left out
    renamed: list = field(default_factory=list)


def stage_worktree(ctx, path, work):
    """Copy `path` to <work>/tree and return Staged. usage when `path` is not a directory; budget-object-size for a file
    above max_object_bytes; budget-total-bytes above max_total_bytes; budget-disk below the free-space floor."""
    src = os.path.realpath(path)
    if not os.path.isdir(src):
        raise EngineError("usage", "not a directory")
    tree = os.path.join(work, "tree")
    os.makedirs(tree, mode=0o700)
    os.chmod(tree, 0o700)
    st = Staged(tree)
    b = ctx.budgets
    check_disk(ctx, 0)
    stack = [()]
    while stack:
        parts = stack.pop()
        dfd = sio._open_dir(src, list(parts))
        if not isinstance(dfd, int):
            raise _irr("/".join(parts) or ".", dfd)
        try:
            with os.scandir(dfd) as it:
                ents = sorted(it, key=lambda e: e.name)
                rows = []
                for e in ents:
                    rel = "/".join(parts + (e.name,))
                    if e.name == ".git":
                        st.git_excluded += 1
                    elif e.is_symlink():
                        st.symlinks.append(rel)
                    elif e.is_dir(follow_symlinks=False):
                        rows.append(("dir", e.name))
                    elif e.is_file(follow_symlinks=False):
                        rows.append(("file", e.name))
                    else:
                        st.irregular.append(rel)
        finally:
            os.close(dfd)
        for kind, name in rows:
            rel = "/".join(parts + (name,))
            if kind == "dir":
                os.makedirs(os.path.join(tree, rel), mode=0o700, exist_ok=True)
                stack.append(parts + (name,))
                continue
            f = sio.safe_open(src, rel, max_bytes=b.max_object_bytes)
            if isinstance(f, sio.Absent):
                st.irregular.append(rel)       # vanished while staging
                continue
            if isinstance(f, sio.Irregular):
                if f.reason == "oversized":
                    raise EngineError("budget-object-size", rel)
                st.irregular.append(rel)
                continue
            try:
                if f.size > _STAGE_BIG:
                    check_disk(ctx, f.size)
                dest_rel = rel + ".scanned-as-content" if (not parts and name in STAGE_RENAME) else rel
                if dest_rel != rel:
                    st.renamed.append(rel)
                out = os.open(os.path.join(tree, dest_rel), os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
                try:
                    total = 0
                    while True:
                        block = os.read(f.fd, 1 << 16)
                        if not block:
                            break
                        total += len(block)
                        if total > b.max_object_bytes:
                            raise EngineError("budget-object-size", rel)
                        os.write(out, block)
                finally:
                    os.close(out)
            finally:
                f.close()
            st.files += 1
            st.bytes += total
            if st.bytes > b.max_total_bytes:
                raise EngineError("budget-total-bytes", str(st.bytes))
    return st

# ---------------------------------------------------------------------------------------------------------------
# T20: dir orchestrator, trust checks (scanner pin, trusted config) and the command line (design 4.12, 4.1).
# ---------------------------------------------------------------------------------------------------------------
ENGINE_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))


def _sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _pinned_scanner_sha(root):
    p = os.path.join(root, "config", "security", "gitleaks_release.sha256")
    try:
        for line in open(p):
            line = line.strip()
            if line and not line.startswith("#"):
                return line.split()[0]
    except OSError:
        pass
    raise EngineError("scanner-missing", "pinned scanner checksum file unreadable")


def resolve_scanner(env, root=ENGINE_ROOT):
    """The scanner binary: SCAN_ENGINE_GITLEAKS, else gitleaks on PATH; its sha256 must be the pinned one. The test-only
    SCAN_ENGINE_TEST_ALLOW_UNPINNED_SCANNER waives the pin and the PASS line says TEST-SCANNER (not valid evidence).
    Returns (path, test_flag)."""
    p = env.get("SCAN_ENGINE_GITLEAKS") or shutil.which("gitleaks", path=env.get("PATH", "/usr/bin:/bin"))
    if not p or not os.path.isfile(p) or not os.access(p, os.X_OK):
        raise EngineError("scanner-missing", "gitleaks not found (run gitleaks_install_check.sh)")
    if env.get("SCAN_ENGINE_TEST_ALLOW_UNPINNED_SCANNER"):
        return os.path.realpath(p), True
    if _sha256_file(p) != _pinned_scanner_sha(root):
        raise EngineError("scanner-missing", "scanner sha256 is not the pinned release")
    return os.path.realpath(p), False


def check_config(caller_config, env, root=ENGINE_ROOT):
    """The trusted config. Returns (path, test_flag). A caller config other than the vendored file is `usage` unless the
    test-only SCAN_ENGINE_TEST_CONFIG is set; the vendored file must match its .sha256 sidecar (config-untrusted)."""
    vendored = os.path.join(root, "config", "security", "gitleaks_history.toml")
    if caller_config and os.path.realpath(caller_config) != os.path.realpath(vendored):
        if not env.get("SCAN_ENGINE_TEST_CONFIG"):
            raise EngineError("usage", "--config other than the vendored trusted config is refused")
        return os.path.realpath(caller_config), True
    try:
        want = open(vendored + ".sha256").read().split()[0]
        if _sha256_file(vendored) != want:
            raise EngineError("config-untrusted", "vendored config does not match its sha256 sidecar")
    except OSError:
        raise EngineError("config-untrusted", "vendored config or sidecar unreadable")
    return vendored, False


def scan_dir(ctx, path, gl_bin, config, work, *, ignore=None, object_allow=None):
    """The --no-git path: stage, plant dir needles, one `gitleaks dir .`, validate, classify, needle check."""
    o = Outcome()
    try:
        st = stage_worktree(ctx, path, work)
    except EngineError as e:
        return _stop(o, e, "discovery")
    except runner.EngineInternal as e:
        o.add("internal", str(e))
        return o
    try:
        for rel in st.irregular:
            o.add("source-file-irregular:%s" % rel, "not opened")
        ns = plant_needles(ctx, "dir", make_calibrator(ctx, gl_bin, config, work), tree=st.tree)
        res = run_gitleaks(ctx, gl_bin, "dir", config, work, tree=st.tree, ignore=ignore)
        v = validate(res)
        findings = classify(ctx, v.findings, None, mode="dir", needle_dir=ns.dirname)
        try:
            findings = check_needles(findings, ns, class_of=lambda f: f.get("class"))
        except EngineError as e:
            if reason_level(e.reason) == "INCONCLUSIVE":
                o.add(e.reason, e.detail)
            else:
                raise
        findings = [f for f in findings if f.get("class") != "needle"]
        for f in findings:
            o.counts[f["class"]] = o.counts.get(f["class"], 0) + 1
        o.groups, _h = redact_and_dedup(findings)
        o.info.update({"files": st.files, "bytes": st.bytes, "git-excluded": st.git_excluded,
                       "symlinks-left-out": len(st.symlinks), "needles": len(ns.needles), "inline-allow": "ignored"})
    except EngineError as e:
        _stop(o, e, "scan")
    except runner.EngineInternal as e:
        o.add("internal", str(e))
    except Exception as e:      # R1-3 (see the discovery stage of scan_history)
        o.add("internal", "unexpected %s" % type(e).__name__)
    return o


# ---------------------------------------------------------------------------------------------------------------
# T21: H front end support: acquisition of one or more remotes into one mirror, the value-free TSV, the exact-match
# keys pass (design 4.12). Network transports are PROVISIONAL: only paths and file:// are exercised by tests.
# ---------------------------------------------------------------------------------------------------------------
_CRED_URL = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*://[^/@]*(:[^/@]*)?@", re.I)
_PLACEHOLDERS = (b"YOUR", b"CHANGE", b"placeholder", b"xxxx")


def refuse_credential_url(u):
    if re.match(r"^https?://[^/]*@", u, re.I) or re.match(r"^[A-Za-z][A-Za-z0-9+.-]*://[^/@]*:[^/@]*@", u):
        raise EngineError("usage", "refused a URL that carries credentials (the URL is not printed)")


def _acq_env(ctx):
    env = {"PATH": "/usr/bin:/bin", "HOME": ctx.home, "LC_ALL": "C", "GIT_CONFIG_GLOBAL": "/dev/null",
           "GIT_CONFIG_SYSTEM": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0",
           "GIT_NO_REPLACE_OBJECTS": "1"}
    for k in ("SSH_AUTH_SOCK",):
        if os.environ.get(k):
            env[k] = os.environ[k]
    return env


def _acq_git(ctx, args, what):
    import subprocess
    try:
        r = subprocess.run([ctx.git, "-c", "protocol.allow=user", "-c", "protocol.file.allow=always"] + args,
                           env=_acq_env(ctx), cwd=ctx.empty, capture_output=True, timeout=ctx.budgets.fetch_s)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise EngineError("source-call-error", "%s: %s" % (what, type(e).__name__))
    if r.returncode != 0:
        raise EngineError("source-call-error", "%s failed" % what)
    return r.stdout


def acquire(ctx, urls, dest):
    """Remote #1 -> `git clone --mirror`; remote #n -> fetched into refs/fetched/r<n-1>/{heads,tags,replace}/*. An occupied
    target namespace is refused (CON-436). Returns the mirror path."""
    for u in urls:
        refuse_credential_url(u)
    m = os.path.join(dest, "m.git")
    _acq_git(ctx, ["clone", "-q", "--mirror", "--no-hardlinks", "--", urls[0], m], "clone of remote #1")
    held0 = _acq_git(ctx, ["-C", m, "for-each-ref", "--format=%(refname)", "refs/scan/", "refs/fetched/needle/"], "listing refs").decode().split()
    if held0:
        raise EngineError("internal", "git error: remote #1 already holds a ref in the needle namespace (first: %s)" % held0[0])
    for i, u in enumerate(urls[1:], 1):
        held = _acq_git(ctx, ["-C", m, "for-each-ref", "--format=%(refname)", "refs/fetched/r%d/" % i], "listing refs").decode().split()
        if held:
            raise EngineError("internal", "git error: the mirror already holds a ref under refs/fetched/r%d/ (first: %s): the forced fetch of remote #%d would overwrite it" % (i, held[0], i + 1))
        _acq_git(ctx, ["-C", m, "fetch", "-q", "--no-tags", "--", u, "+refs/heads/*:refs/fetched/r%d/heads/*" % i,
                       "+refs/tags/*:refs/fetched/r%d/tags/*" % i, "+refs/replace/*:refs/fetched/r%d/replace/*" % i],
                 "fetch of remote #%d" % (i + 1))
    return m


def write_tsv(out, groups):
    """Value-free TSV: rule, file:line, commit, entropy (no secret, no match text)."""
    fd = os.open(out, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        for g in groups:
            fh.write("%s\t%s:%s\t%s\t%s\n" % (g.get("RuleID", ""), g.get("File", ""), g.get("StartLine", ""),
                                               (g.get("Commit") or "")[:12], g.get("Entropy", "")))


def read_keys_file(path):
    """Source the file in a clean bash and return [(NAME, value bytes)] of the variables it defines."""
    import subprocess
    script = ('before=$(compgen -v | sort); set +u; . "$KF" >/dev/null 2>&1\n'
              'for n in $(comm -13 <(echo "$before") <(compgen -v | sort)); do\n'
              ' case "$n" in before|n|BASH_*|_|PIPESTATUS|FUNCNAME|LINENO|RANDOM|SECONDS|SRANDOM|EPOCH*|COLUMNS|LINES) continue ;; esac\n'
              ' printf "%s\\0%s\\0" "$n" "${!n}"\n'
              'done')
    r = subprocess.run(["env", "-i", "KF=" + path, "/bin/bash", "--noprofile", "--norc", "-c", script],
                       capture_output=True, timeout=60)  # host-limit: constant fixed scanner engine bound or random-token length, not derived from host capacity
    raw = r.stdout.split(b"\0")
    return [(raw[i].decode(), raw[i + 1]) for i in range(0, len(raw) - 1, 2)]


def keys_pass(ctx, mirror, pairs, out_tsv):
    """Exact-match every variable value (>= 12 bytes, not a placeholder) in every blob of the mirror. Names + counts only
    to out_tsv. Controls: a present control must be found, an absent one must not (else EngineError needle-calibration).
    Returns (searched, hits, short_names, placeholder_names)."""
    pos = _rand_value("ghp").encode()
    neg = _rand_value("ghp").encode()
    vals, short, place = [], [], []
    for n, v in pairs:
        if len(v) < 12:
            short.append(n)
        elif any(b in v for b in _PLACEHOLDERS):
            place.append(n)
        else:
            vals.append((n, v))
    cnt = {n: 0 for n, _ in vals}
    cpos = cneg = 0
    ids = _acq_git(ctx, ["--git-dir=" + mirror, "cat-file", "--batch-all-objects", "--batch-check=%(objectname) %(objecttype)"],
                   "object listing").split(b"\n")
    blobs = [l.split()[0] for l in ids if l.endswith(b" blob")]
    reqf = os.path.join(ctx.scratch, "blob_ids")
    with open(reqf, "wb") as f:
        f.write(b"".join(b + b"\n" for b in blobs))
    import subprocess
    with open(reqf, "rb") as req:
        p = subprocess.Popen([ctx.git, "--git-dir=" + mirror, "cat-file", "--batch"], stdin=req, stdout=subprocess.PIPE,
                             env=_acq_env(ctx))
        for b in blobs:
            hdr = p.stdout.readline().split()
            if len(hdr) != 3 or hdr[0] != b or hdr[1] != b"blob" or not hdr[2].isdigit():
                p.kill(); p.wait()
                raise EngineError("internal", "unexpected reply from git cat-file --batch")
            size = int(hdr[2]); data = p.stdout.read(size)
            if len(data) != size or p.stdout.read(1) != b"\n":
                p.kill(); p.wait()
                raise EngineError("internal", "short read from git cat-file --batch")
            for n, v in vals:
                if v in data:
                    cnt[n] += 1
            if neg in data:
                cneg += 1
            if pos in data:
                cpos += 1
        if p.stdout.read(1) != b"" or p.wait() != 0:
            raise EngineError("internal", "git cat-file --batch did not end cleanly")
    # the positive control: plant it as a blob of the mirror and search for it the same way
    h = _hash_obj_m(ctx, mirror, pos)
    if not h:
        raise EngineError("needle-calibration", "exact-match control could not be planted")
    cpos = 1 if _blob_has(ctx, mirror, h, pos) else 0
    if cpos < 1:
        raise EngineError("needle-calibration", "BLIND: exact-match control value was not found")
    if cneg != 0:
        raise EngineError("needle-calibration", "BLIND: exact-match negative control was found")
    fd = os.open(out_tsv, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        for n in cnt:
            fh.write("%s\t%d\n" % (n, cnt[n]))
    return len(vals), sum(1 for n in cnt if cnt[n] > 0), short, place


def _hash_obj_m(ctx, mirror, data):
    import subprocess
    r = subprocess.run([ctx.git, "--git-dir=" + mirror, "hash-object", "-w", "--stdin"], input=data,
                       env=_acq_env(ctx), capture_output=True)
    return r.stdout.decode().strip() if r.returncode == 0 else ""


def _blob_has(ctx, mirror, oid, needle):
    import subprocess
    r = subprocess.run([ctx.git, "--git-dir=" + mirror, "cat-file", "blob", oid], env=_acq_env(ctx), capture_output=True)
    return r.returncode == 0 and needle in r.stdout



def write_evidence(outdir, o, code, lines):
    os.makedirs(outdir, mode=0o700, exist_ok=True)
    fd = os.open(os.path.join(outdir, "findings.json"), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        json.dump(o.groups, fh, indent=1, sort_keys=True)
        fh.write("\n")
    fd = os.open(os.path.join(outdir, "outcome.txt"), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        fh.write("\n".join(lines) + "\nEXIT: %d\n" % code)


_VALUE_OPTS = {"--front", "--config", "--budgets", "--gitleaks-ignore", "--object-allow", "--alternate-findings",
               "--evidence", "--out", "--keys-file", "--log-opts"}
_FLAG_OPTS = {"--exact-only"}


def parse_args(argv):
    """-> (mode, opts, positionals). A malformed command line raises EngineError usage."""
    if not argv or argv[0] not in ("history", "dir"):
        raise EngineError("usage", "first argument must be history or dir")
    mode, opts, pos, i = argv[0], {}, [], 1
    while i < len(argv):
        a = argv[i]
        if a.startswith("--") and "=" in a and a.split("=", 1)[0] in _VALUE_OPTS:
            k, v = a.split("=", 1)
            opts[k] = v
        elif a in _VALUE_OPTS:
            if i + 1 >= len(argv):
                raise EngineError("usage", "%s needs a value" % a)
            opts[a] = argv[i + 1]
            i += 1
        elif a in _FLAG_OPTS:
            opts[a] = True
        elif a.startswith("-") and a != "-":
            raise EngineError("usage", "unknown option %s" % a)
        else:
            pos.append(a)
        i += 1
    if opts.get("--front", "S") not in ("S", "H"):
        raise EngineError("usage", "--front must be S or H")
    if opts.get("--alternate-findings", "report") not in ("report", "fail"):
        raise EngineError("usage", "--alternate-findings must be report or fail")
    return mode, opts, pos


def _emit(o, front):
    code, lines = verdict(o, front)
    sys.stdout.write("\n".join(lines) + "\n")
    if lines and lines[0] == "VERDICT: ERROR":
        for l in lines:
            if l.startswith("DETAIL: "):
                sys.stderr.write(l[8:] + "\n")
    return code, lines


def _main_h(opts, urls, env):
    """H front end: SCRATCH + one or more remotes -> one mirror -> scan_history (+ replace/noncommit FAIL reasons) ->
    value-free TSV at OUT -> optional keys pass. Returns the exit code."""
    o = Outcome()
    work = None
    try:
        keys, exact = opts.get("--keys-file"), bool(opts.get("--exact-only"))
        if not urls:
            raise EngineError("usage", "need at least one remote URL")
        if exact and not keys:
            raise EngineError("usage", "--exact-only needs --keys-file")
        scratch0 = env.get("SCRATCH", "")
        if not scratch0 or not scratch0.startswith("/") or not os.path.isdir(scratch0):
            raise EngineError("usage", "set SCRATCH to an absolute scratch directory")
        for u in urls:
            refuse_credential_url(u)
        if keys:
            if not os.path.isfile(keys) or not os.access(keys, os.R_OK):
                raise EngineError("usage", "keys file not readable")
            if os.stat(keys).st_mode & 0o077:
                raise EngineError("usage", "keys file is readable by group/others")
        out = env.get("OUT") or os.path.join(scratch0, "history_secret_scan_%s.tsv" % __import__("time").strftime("%Y-%m-%d"))
        cfg = gl = None
        test_cfg = test_gl = False
        if not exact:
            cfg, test_cfg = check_config(opts.get("--config"), env)
            gl, test_gl = resolve_scanner(env)
        budgets = load_budgets(opts.get("--budgets") or os.path.join(ENGINE_ROOT, "config", "security", "scan_budgets.tsv"))
        work = tempfile.mkdtemp(prefix="hss.", dir=scratch0)
        os.chmod(work, 0o700)
        runner.enable_subreaper()
        scratch = os.path.join(work, "s")
        os.mkdir(scratch, 0o700)
        ctx = new_ctx(scratch, budgets)
        wdir = os.path.join(work, "w")
        os.mkdir(wdir, 0o700)
        try:
            mirror = acquire(ctx, urls, work)
        except EngineError as e:
            sys.stderr.write("%s\n" % e.detail)
            raise
        if exact and _acq_git(ctx, ["--git-dir=" + mirror, "rev-parse", "--is-shallow-repository"], "shallow check").strip() == b"true":
            o.add("shallow-source", "source repository is shallow")
            keys = None
        rows = _acq_git(ctx, ["--git-dir=" + mirror, "for-each-ref", "--format=%(refname)\t%(objectname)\t%(objecttype)"],
                        "ref listing").decode("utf-8", "replace").split("\n")
        reps = [r.split("\t") for r in rows if re.match(r"refs/(fetched/r\d+/)?replace/", r)]
        nonc = [r for r in rows if r.endswith("\tblob") or r.endswith("\ttree")]
        fd = os.open(out + ".replace.tsv", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as fh:
            for r in reps:
                fh.write("\t".join(r) + "\n")
        sys.stdout.write("replace refs: %d -> %s.replace.tsv\nnon-commit refs: %d\n" % (len(reps), out, len(nonc)))
        if reps:
            o.add("replace-refs", "%d replace ref(s) in the scanned history; ids in %s.replace.tsv" % (len(reps), out))
        if nonc:
            o.add("noncommit-refs", "%d ref(s) point straight at a blob or a tree" % len(nonc))
        if exact:
            sys.stdout.write("scanner not run (--exact-only)\n")
        if not exact:
            so = scan_history(ctx, mirror, gl, cfg, wdir, ignore=opts.get("--gitleaks-ignore"),
                              object_allow=opts.get("--object-allow"),
                              alt_fail=opts.get("--alternate-findings", "report") == "fail")
            so.reasons = o.reasons + so.reasons
            o = so
            write_tsv(out, o.groups)
            if test_cfg:
                o.info["TEST-CONFIG"] = "not valid evidence"
            if test_gl:
                o.info["TEST-SCANNER"] = "not valid evidence"
        if keys:
            searched, hits, short, place = keys_pass(ctx, mirror, read_keys_file(keys), out + ".keys.tsv")
            sys.stdout.write("exact-match: %d variables searched, %d found in a blob -> %s.keys.tsv (names + counts only)\n"
                             % (searched, hits, out))
            sys.stdout.write("exact-match note: not searched: %d shorter than 12 characters (%s), %d placeholder (%s)\n"
                             % (len(short), ",".join(sorted(short)), len(place), ",".join(sorted(place))))
            if hits:
                o.add("keys-found", "%d variable(s)" % hits)
    except EngineError as e:
        o.add(e.reason, e.detail)
    except runner.EngineInternal as e:
        o.add("internal", str(e))
    except OSError as e:
        o.add("internal", "%s: %s" % (type(e).__name__, e.strerror or e))
    except Exception as e:      # R1-3: S exit 2 / H exit 7 via ERROR internal, never a traceback with exit 1
        o.add("internal", "unexpected %s" % type(e).__name__)
    finally:
        if work:
            shutil.rmtree(work, ignore_errors=True)
    code, _lines = _emit(o, "H")
    return code



def main(argv, env=None):
    env = os.environ if env is None else env
    front = "S"
    o = Outcome()
    work = None
    try:
        mode, opts, pos = parse_args(argv)
        front = opts.get("--front", "S")
        if front == "H" and mode == "history":
            return _main_h(opts, pos, env)
        if len(pos) != 1:
            raise EngineError("usage", "exactly one path is required")
        path = pos[0]
        if not os.path.isdir(path):
            raise EngineError("usage", "path is not a directory")
        o.alt_fail = opts.get("--alternate-findings", "report") == "fail"
        cfg, test_cfg = check_config(opts.get("--config"), env)
        gl, test_gl = resolve_scanner(env)
        budgets = load_budgets(opts.get("--budgets") or os.path.join(ENGINE_ROOT, "config", "security", "scan_budgets.tsv"))
        ignore = opts.get("--gitleaks-ignore")
        if ignore and not os.path.isfile(ignore):
            raise EngineError("usage", "--gitleaks-ignore file not found")
        base = env.get("TMPDIR") or "/tmp"
        work = tempfile.mkdtemp(prefix="scan.", dir=base)
        os.chmod(work, 0o700)
        runner.enable_subreaper()
        scratch = os.path.join(work, "s")
        os.mkdir(scratch, 0o700)
        ctx = new_ctx(scratch, budgets)
        wdir = os.path.join(work, "w")
        os.mkdir(wdir, 0o700)
        if mode == "history":
            o = scan_history(ctx, path, gl, cfg, wdir, ignore=ignore, object_allow=opts.get("--object-allow"),
                             alt_fail=o.alt_fail)
        else:
            o = scan_dir(ctx, path, gl, cfg, wdir, ignore=ignore)
        if test_cfg:
            o.info["TEST-CONFIG"] = "not valid evidence"
        if test_gl:
            o.info["TEST-SCANNER"] = "not valid evidence"
    except EngineError as e:
        o.add(e.reason, e.detail)
    except runner.EngineInternal as e:
        o.add("internal", str(e))
    except OSError as e:
        o.add("internal", "%s: %s" % (type(e).__name__, e.strerror or e))
    except Exception as e:      # R1-3: S exit 2 / H exit 7 via ERROR internal, never a traceback with exit 1
        o.add("internal", "unexpected %s" % type(e).__name__)
    finally:
        if work:
            shutil.rmtree(work, ignore_errors=True)
    code, lines = _emit(o, front)
    ev = None
    for i, a in enumerate(argv):
        if a == "--evidence" and i + 1 < len(argv):
            ev = argv[i + 1]
        elif a.startswith("--evidence="):
            ev = a.split("=", 1)[1]
    if ev:
        try:
            write_evidence(ev, o, code, lines)
        except OSError as e:
            sys.stderr.write("evidence not written: %s\n" % e)
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
