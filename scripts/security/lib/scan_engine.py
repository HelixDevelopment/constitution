#!/usr/bin/env python3
"""scan_engine -- the secret-scan engine (design rev 3, docs/design; tasks T7 onward).

Purpose: one engine for the history scanner (H) and the working-tree scanner (S). This module grows task by task;
T7 supplies the budgets loader. Stdlib only; run as `python3 -I`.
Revision: 1 | Last modified: 2026-12-21T07:45:34Z
"""
import importlib.util
import os
import re
import sys
import tempfile
from dataclasses import dataclass, field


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


if __name__ == "__main__":
    sys.stderr.write("scan_engine is a library until T18; no CLI yet\n")
    sys.exit(2)
