#!/usr/bin/env python3
"""Safe reader for files of a scanned source repository (design rev 3, section 4.0a, T5).

The scanner reads files of a repository it does not trust (reflogs, FETCH_HEAD, objects/info/alternates, .idx
files, directory listings). A plain open() on such a path can block forever on a FIFO, follow a symlink out of
the repository, or read an unbounded file. Every Python access to a source path goes through this module:

  safe_open(root, rel, max_bytes=N)  -> SafeFile | Absent | Irregular
  safe_listdir(root, rel)            -> list[Entry] | Absent | Irregular      (Entry = name, kind, size)

`root` is the source git directory, resolved once by the caller (only the root may be reached through a symlink).
`rel` is split on "/"; an empty, "." or ".." component is refused. Each directory component is opened relative to
its parent fd with O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC, the file with O_RDONLY|O_NONBLOCK|O_NOFOLLOW|
O_CLOEXEC; containment is by construction (no path string is ever resolved). A symlink anywhere below the root, a
FIFO, socket or device, a size above max_bytes (checked with fstat and again while reading) is Irregular(reason).
ENOENT is Absent. Standard library only.
"""
import errno
import os
import stat
from dataclasses import dataclass

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)
_DIR_FLAGS = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC
_FILE_FLAGS = os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW | os.O_CLOEXEC
_BLOCK = 64 * 1024


@dataclass(frozen=True)
class Irregular:
    reason: str


@dataclass(frozen=True)
class Absent:
    pass


@dataclass(frozen=True)
class Entry:
    name: str
    kind: str      # 'file' | 'dir'
    size: int


class IrregularError(Exception):
    def __init__(self, reason):
        super().__init__(reason)
        self.reason = reason


def _components(rel):
    if not isinstance(rel, str) or rel == "":
        return Irregular("path-component")
    parts = rel.split("/")
    if any(p in ("", ".", "..") for p in parts):
        return Irregular("path-component")
    return parts


def _errno_result(exc):
    if exc.errno == errno.ENOENT:
        return Absent()
    if exc.errno in (errno.ELOOP, errno.ENOTDIR):
        return Irregular("symlink-or-not-directory")
    if exc.errno in (errno.ENXIO, errno.EPERM, errno.EACCES):
        return Irregular("unopenable:%s" % errno.errorcode.get(exc.errno, exc.errno))
    return Irregular("os-error:%s" % errno.errorcode.get(exc.errno, exc.errno))


def _open_dir(root, parts):
    """Open root and descend through `parts` (all directories). Returns an fd, Absent or Irregular."""
    try:
        fd = os.open(root, _DIR_FLAGS & ~os.O_NOFOLLOW)   # the root itself may be a symlink (resolved by the caller)
    except OSError as exc:
        return _errno_result(exc)
    for part in parts:
        try:
            nxt = os.open(part, _DIR_FLAGS, dir_fd=fd)
        except OSError as exc:
            os.close(fd)
            return _errno_result(exc)
        os.close(fd)
        fd = nxt
    return fd


class SafeFile:
    """An opened regular file. read() and iter_lines() enforce the byte cap again while reading."""

    def __init__(self, fd, size, max_bytes):
        self.fd, self.size, self.max_bytes = fd, size, max_bytes

    def read(self):
        """All bytes (at most max_bytes), or Irregular('oversized') when the file grew past the cap."""
        chunks, total = [], 0
        while True:
            block = os.read(self.fd, _BLOCK)
            if not block:
                break
            total += len(block)
            if total > self.max_bytes:
                return Irregular("oversized")
            chunks.append(block)
        return b"".join(chunks)

    def iter_lines(self):
        """Yield lines without the newline; raises IrregularError('oversized') past the cap."""
        total, pending = 0, b""
        while True:
            block = os.read(self.fd, _BLOCK)
            if not block:
                break
            total += len(block)
            if total > self.max_bytes:
                raise IrregularError("oversized")
            pending += block
            *lines, pending = pending.split(b"\n")
            for line in lines:
                yield line
        if pending:
            yield pending

    def blocking_fd(self):
        """The fd with O_NONBLOCK cleared (the only kind of fd the runner accepts as a child's stdin)."""
        import fcntl
        fcntl.fcntl(self.fd, fcntl.F_SETFL, fcntl.fcntl(self.fd, fcntl.F_GETFL) & ~os.O_NONBLOCK)
        return self.fd

    def close(self):
        if self.fd is not None:
            os.close(self.fd)
            self.fd = None


def safe_open(root, rel, *, max_bytes):
    parts = _components(rel)
    if isinstance(parts, Irregular):
        return parts
    dfd = _open_dir(str(root), parts[:-1])
    if not isinstance(dfd, int):
        return dfd
    try:
        fd = os.open(parts[-1], _FILE_FLAGS, dir_fd=dfd)
    except OSError as exc:
        return _errno_result(exc)
    finally:
        os.close(dfd)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            os.close(fd)
            return Irregular("not-regular")
        if st.st_size > max_bytes:
            os.close(fd)
            return Irregular("oversized")
    except OSError as exc:
        os.close(fd)
        return _errno_result(exc)
    return SafeFile(fd, st.st_size, max_bytes)


def safe_listdir(root, rel):
    parts = _components(rel)
    if isinstance(parts, Irregular):
        return parts
    dfd = _open_dir(str(root), parts)
    if not isinstance(dfd, int):
        return dfd
    out = []
    try:
        with os.scandir(dfd) as it:
            for ent in it:
                if ent.is_symlink():
                    return Irregular("symlink-entry:%s" % ent.name)
                if ent.is_dir(follow_symlinks=False):
                    out.append(Entry(ent.name, "dir", 0))
                elif ent.is_file(follow_symlinks=False):
                    out.append(Entry(ent.name, "file", ent.stat(follow_symlinks=False).st_size))
                else:
                    return Irregular("not-regular-entry:%s" % ent.name)
    except OSError as exc:
        return _errno_result(exc)
    finally:
        os.close(dfd)
    return sorted(out, key=lambda e: e.name)
