#!/usr/bin/env python3
#
# Purpose
#   The ONE Python implementation of "where does pi's YAML frontmatter start and end".
#   `backfill_md_metadata.py` and `doc_header_scaffold.py` both load this file (by its
#   path, beside themselves) instead of keeping their own copy of the rule. Two copies of
#   this rule drifted before: review round 2 of the 2026-12-08 frontmatter fix showed that
#   a change to the scaffold's copy (exact `---` closer, or no BOM strip) put the header
#   INSIDE pi's frontmatter again and no test noticed. One implementation removes that
#   class of defect by construction.
#
#   The rule, read from pi 1.8.0 `dist/utils/frontmatter.js` (extractFrontmatter):
#     1. strip ONE leading BOM (U+FEFF); a second BOM stays and the text then does not
#        start with `---`, so it has no frontmatter;
#     2. normalise `\r\n` and bare `\r` to `\n`;
#     3. the text has frontmatter when it STARTS WITH `---` (so `----` and `--- x` open);
#     4. it closes at the first later line that STARTS WITH `---` (`indexOf("\n---", 3)`,
#        a prefix match, so `--- # end` and `----` close it too);
#     5. no closing line means no frontmatter at all.
#   Lines are split on `\n` ONLY. Python's `str.splitlines()` also splits on U+2028,
#   U+2029, U+0085, form feed, vertical tab and FS/GS/RS; pi does not, so a
#   `description: a<U+2028>--- b` value would look like a closer to `splitlines()` and
#   the tools put their table inside pi's frontmatter (review round 2, finding S4).
#
#   The boundary functions do NOT perform step 2 on their input: the two Python tools read
#   their files with read_doc() (below), which turns `\r\n` and a bare `\r` into `\n` as pi
#   does, and pass that text here. That read is part of the rule: the test runs the corpus
#   through each tool's real file read (F32), so a read without step 2 fails it.
#
#   The bump tool (`doc_revision_bump.sh`) cannot import this file. It carries steps 1, 3, 4
#   and 5 in awk (the marked PI_FM_AWK block), and it does NOT implement step 2: it refuses,
#   without writing, any file that holds a carriage return not followed by a line feed
#   (`pi_bare_cr`, same block), because pi would read that CR as a line break and awk does
#   not. A `\r\n` file is accepted: a `\r` at the end of a line moves no line start.
#
#   Pinned by `tests/testing/test_backfill_frontmatter.sh`: one seeded corpus (F30) against
#   this module, the tools' functions and the bump's awk block; the same corpus through each
#   tool's real read, write and command line (F32), checked with the text-level oracle and,
#   when pi is installed, pi's real parser; the window boundary in each tool (F27 bump, F28
#   backfill, F33 scaffold); the call sites (F31b: the bump's one `"$PI_FM_AWK"` call, every
#   tool's HEADER_WINDOW taken unchanged from this module).
#
# Usage
#   Library. Loaded with importlib from the tools' own directory. `python3
#   pi_frontmatter.py FILE` prints the 0-based closing-line index (0 = no frontmatter);
#   a diagnostic only. `python3 pi_frontmatter.py --commit TARGET SNAPSHOT NEW` writes the
#   bytes of the file NEW to TARGET through commit_bytes(), with the bytes of the file SNAPSHOT
#   as the expected current content; exit 0 written, 1 refused or failed (reason on stderr),
#   2 usage. Used by doc_revision_bump.sh.
#
# Inputs / Outputs
#   Strings and lists of lines in, integers or reason strings out, plus the one write path:
#   read_doc() takes a byte snapshot of a document; write_guarded() writes a new text into it;
#   commit_bytes() is the byte writer under both, and `--commit` gives the bump the same writer.
#   Both Python tools send every write through write_guarded (pinned by F31c), and the bump
#   sends its write through --commit (T7c). What the writer guarantees, and what it does not,
#   is stated in commit_bytes() and in docs/scripts/pi_frontmatter.md; it is tested by
#   tests/testing/test_pi_frontmatter_writer.sh.
#
# Side-effects
#   commit_bytes() writes one file (see its docstring); nothing else writes.
#
# Dependencies
#   python3 (stdlib only).
#
# Cross-references
#   §11.4.61, §11.4.44, §11.4.227 (one mechanism per purpose), §11.4.276(C) (class closed,
#   not instance), scripts/testing/backfill_md_metadata.py,
#   scripts/testing/doc_header_scaffold.py, scripts/testing/doc_revision_bump.sh,
#   tests/testing/test_backfill_frontmatter.sh.
"""pi 1.8.0 frontmatter boundary, shared by the Python doc tools. See the block above."""

import errno
import fcntl
import os
import re
import stat
import struct
import sys
import tempfile

BOM = "\ufeff"
TOC_HEADING = "## Table of contents"
# A §11.4.44 header line or §11.4.61 header row at column 0. Inside YAML frontmatter such a line
# is never valid YAML (a mapping line cannot start with `**` or `|`), so it is damage, not data.
_HEADER_AT_COL0 = re.compile(
    r"^(?:\*\*(?:Revision|Last modified):\*\*|\|[ \t]*(?:Revision|Last modified)[ \t]*\|)")

# Lines of the header window, counted from the first body line. doc_revision_bump.sh uses
# the same number in awk (HEADER_WINDOW=40). F31b checks that the bump's number equals this one
# and that both Python tools take this value unchanged; F27, F28 and F33 pin the boundary line.
HEADER_WINDOW = 40


def split_lines(text):
    """Split on `\\n` only, keeping the line ends (pi's line model; see the header)."""
    parts = text.split("\n")
    out = [part + "\n" for part in parts[:-1]]
    if parts[-1]:
        out.append(parts[-1])
    return out


def frontmatter_end(lines):
    """Index of the closing line of the leading frontmatter block, or 0 when there is none.

    `lines` come from split_lines() (or any `\\n`-only split, with or without line ends).
    Index 0 can never be a closing line, so 0 is unambiguous as "no frontmatter".
    """
    if not lines:
        return 0
    first = lines[0][1:] if lines[0].startswith(BOM) else lines[0]
    if not first.startswith("---"):
        return 0
    for i in range(1, len(lines)):
        if lines[i].startswith("---"):
            return i
    return 0


def body_start(lines):
    """Index of the first line after the frontmatter (0 when there is no frontmatter)."""
    end = frontmatter_end(lines)
    return end + 1 if end else 0


def header_window(lines, window=HEADER_WINDOW):
    """(start, end) of the header window: `window` lines from the first body line.

    `end` is exclusive and clipped to len(lines).
    """
    start = body_start(lines)
    return start, min(len(lines), start + window)


def corrupt_frontmatter(lines):
    """A reason string when a header table, header line or ToC already sits INSIDE the
    frontmatter (the damage of commit 318e1ec5), else None.

    Every tool that writes a header MUST refuse such a file: adding a second header under the
    body H1 would hide the damage, and the duplicate would be bumped or normalised later. Tested
    as F25 (backfill) and F26g (scaffold). Matched: a `| Field | Value |` row (any indentation),
    a ToC heading (any case, any indentation), and a bold header line or header row at column 0,
    on any frontmatter line including the rest of the opener line after its first four characters.
    """
    end = frontmatter_end(lines)
    if not end:
        return None
    # pi's frontmatter text starts at character 4 of the opener line (slice(4, end)), so what
    # follows `----` on the opener line is frontmatter too and is checked as line 1.
    opener = lines[0][len(BOM):] if lines[0][:1] == BOM else lines[0]
    rows = [(0, opener[4:])] + list(enumerate(lines[1:end], start=1))
    for idx, line in rows:
        text = line.strip()
        if text == "| Field | Value |":
            return f"metadata table inside frontmatter, line {idx + 1}"
        if text.lower() == TOC_HEADING.lower():
            return f"table of contents inside frontmatter, line {idx + 1}"
        if _HEADER_AT_COL0.match(line):
            return f"header line inside frontmatter, line {idx + 1}"
    return None


class GuardError(Exception):
    """The guarded writer refused the write; the target was not touched."""


class Snapshot:
    """The bytes of one document as a tool read them, and the text the tool works on.

    `raw` is the file's bytes. `text` is those bytes decoded the way pi and the tools read a
    document: UTF-8 with universal newlines (`\\r\\n` and a bare `\\r` become `\\n`, the BOM is
    kept as U+FEFF). A byte that is not valid UTF-8 becomes a lone surrogate (surrogateescape),
    so it is carried through an edit and written back as the same byte, never as U+FFFD;
    `undecodable` says whether the file had such a byte. Only read_doc() makes snapshots.
    """

    __slots__ = ("path", "raw", "text", "undecodable")

    def __init__(self, path, raw):
        self.path = path
        self.raw = raw
        self.text, self.undecodable = _decode(raw)


def _decode(raw):
    """(text, undecodable) for `raw`, the same text open(path, encoding="utf-8") would give
    for a valid file (universal newlines)."""
    text = raw.decode("utf-8", "surrogateescape")
    try:
        raw.decode("utf-8")
        undecodable = False
    except UnicodeDecodeError:
        undecodable = True
    return text.replace("\r\n", "\n").replace("\r", "\n"), undecodable


def _offsets(raw):
    """Byte offset in `raw` of every character of _decode(raw)[0], plus len(raw) at the end.

    A `\\r\\n` pair is ONE character of the text and maps to the offset of its `\\r`, so a text
    boundary never falls between the two bytes of a CR LF.
    """
    rtext = raw.decode("utf-8", "surrogateescape")
    out = []
    b = 0
    i = 0
    n = len(rtext)
    while i < n:
        ch = rtext[i]
        out.append(b)
        if ch == "\r" and i + 1 < n and rtext[i + 1] == "\n":
            b += 2
            i += 2
            continue
        b += 1 if "\udc80" <= ch <= "\udcff" else len(ch.encode("utf-8"))
        i += 1
    out.append(b)
    return out


def _line_end(raw):
    """The line end of inserted text: the file's own when it uses exactly one kind, else LF."""
    crlf = raw.count(b"\r\n")
    lf = raw.count(b"\n") - crlf
    cr = raw.count(b"\r") - crlf
    kinds = [k for k, c in (("\r\n", crlf), ("\n", lf), ("\r", cr)) if c]
    return kinds[0] if len(kinds) == 1 else "\n"


def read_doc(path):
    """Read one document for a later write_guarded(). Raises OSError when it cannot be read."""
    with open(path, "rb") as fh:
        return Snapshot(path, fh.read())


def _splice(snap, new_text):
    """The bytes of the document with `new_text` written into it: every byte before and after
    the changed span of the text is the file's own byte, unchanged; only the span is encoded,
    with the file's line end. GuardError when the result would not read back as `new_text`."""
    old = snap.text
    p = 0
    limit = min(len(old), len(new_text))
    while p < limit and old[p] == new_text[p]:
        p += 1
    s = 0
    while s < limit - p and old[len(old) - 1 - s] == new_text[len(new_text) - 1 - s]:
        s += 1
    offs = _offsets(snap.raw)
    middle = new_text[p:len(new_text) - s].replace("\n", _line_end(snap.raw))
    raw = snap.raw[:offs[p]] + middle.encode("utf-8", "surrogateescape") + snap.raw[offs[len(old) - s]:]
    if _decode(raw)[0] != new_text:
        raise GuardError("the new bytes would not read back as the new text "
                         "(an edit next to a bare CR); nothing written")
    return raw


def _frontmatter_bytes(raw):
    """Length in bytes of the frontmatter block (opener to closer line, BOM included), 0 if none."""
    text = _decode(raw)[0]
    lines = split_lines(text)
    start = body_start(lines)
    return _offsets(raw)[len("".join(lines[:start]))]


def _check_frontmatter(old_raw, new_raw):
    """GuardError unless the new bytes keep the old frontmatter byte for byte (or keep having
    none) and the frontmatter boundary does not move."""
    a = _frontmatter_bytes(old_raw)
    b = _frontmatter_bytes(new_raw)
    if a != b or old_raw[:a] != new_raw[:b]:
        raise GuardError("the new bytes would change pi's frontmatter; nothing written")


def _read_bytes(path):
    with open(path, "rb") as fh:
        return fh.read()


def _write_all(fd, data):
    view = memoryview(data)
    while view:
        done = os.write(fd, view)
        view = view[done:]


# Inode flags (chattr, lsattr) are read and set with FS_IOC_GETFLAGS / FS_IOC_SETFLAGS
# (_IOR/_IOW('f', 1/2, long); the kernel reads and writes an int). The layout flags are set by the
# file system from a file's size, content or directory (0x1000 directory index, 0x40000 huge file,
# 0x80000 extents, 0x200000 an extended attribute inode, 0x10000000 inline data), never by a user,
# so two files that carry the same user flags may still differ in them (a file made before
# extents, or one converted with `chattr -e`); they are left out of the comparison and kept as the
# file system set them on the temp file. The verity flag (0x100000) is NOT in this set: a verity
# file cannot be opened for writing, so the writer never reaches the flag copy for one (stated,
# not tested: fs-verity is not available on the test host).
_FLAGS_SIZE = struct.calcsize("l")
_FS_IOC_GETFLAGS = (2 << 30) | (_FLAGS_SIZE << 16) | (ord("f") << 8) | 1
_FS_IOC_SETFLAGS = (1 << 30) | (_FLAGS_SIZE << 16) | (ord("f") << 8) | 2
_LAYOUT_FLAGS = 0x00001000 | 0x00040000 | 0x00080000 | 0x00200000 | 0x10000000
_NO_FLAGS_ERRNOS = (errno.ENOTTY, errno.ENOTSUP, errno.EOPNOTSUPP, errno.EINVAL, errno.ENOSYS)


def _raw_flags(fd):
    """The inode flags of `fd`, or None when the file system has none."""
    buf = bytearray(_FLAGS_SIZE)
    try:
        fcntl.ioctl(fd, _FS_IOC_GETFLAGS, buf, True)
    except OSError as exc:
        if exc.errno in _NO_FLAGS_ERRNOS:
            return None
        raise
    return struct.unpack_from("i", buf)[0]


def _user_flags(fd):
    raw = _raw_flags(fd)
    return None if raw is None else raw & ~_LAYOUT_FLAGS


def _xattr_names(fd):
    try:
        return os.listxattr(fd)
    except OSError as exc:
        if exc.errno in (errno.ENOTSUP, errno.EOPNOTSUPP):
            return []
        raise


def _metadata(fd):
    """What a replace must keep, as one comparable value: the mode with its special bits, the
    owner, the group, every extended attribute this process can list (name AND value; POSIX ACLs
    are the system.posix_acl_* attributes) and the user inode flags. OSError when unreadable."""
    st = os.fstat(fd)
    xattrs = sorted((name, os.getxattr(fd, name)) for name in _xattr_names(fd))
    return (stat.S_IMODE(st.st_mode), st.st_uid, st.st_gid, xattrs, _user_flags(fd))


def _same_metadata(src_fd, fd):
    return _metadata(src_fd) == _metadata(fd)


def _copy_flags(src_fd, fd):
    want = _user_flags(src_fd)
    if want is None or _user_flags(fd) == want:
        return
    buf = bytearray(_FLAGS_SIZE)
    struct.pack_into("i", buf, 0, (_raw_flags(fd) & _LAYOUT_FLAGS) | want)
    fcntl.ioctl(fd, _FS_IOC_SETFLAGS, buf, True)


def _copy_metadata(src_st, src, fd):
    """Make the temp file `fd` carry EXACTLY the target's metadata (_metadata): True only when
    the two are then equal, checked after copying; False otherwise (or on any error), and the
    caller writes in place instead, which keeps all of it. The order matters: the group first
    (an unprivileged chown that changes the group clears set-group-ID, so the mode comes after
    it); then the extended attributes, removing every one the temp file got at creation and the
    target does not have (for example the access ACL inherited from a directory's default ACL,
    which would otherwise ADD permissions to the document) and copying every one the target has;
    then the mode; then the inode flags."""
    try:
        sfd = os.open(src, os.O_RDONLY)
    except OSError:
        return False
    try:
        if os.fstat(fd).st_gid != src_st.st_gid:
            os.fchown(fd, -1, src_st.st_gid)
        try:
            names = os.listxattr(src)
        except OSError as exc:
            if exc.errno not in (errno.ENOTSUP, errno.EOPNOTSUPP):
                return False
            names = []
        for name in _xattr_names(fd):
            if name not in names:
                os.removexattr(fd, name)
        for name in names:
            os.setxattr(fd, name, os.getxattr(src, name))
        os.fchmod(fd, stat.S_IMODE(src_st.st_mode))
        _copy_flags(sfd, fd)
        return _same_metadata(sfd, fd)
    except OSError:
        return False
    finally:
        os.close(sfd)


_CAP_FSETID = 4  # linux/capability.h
_FULL_ID_MAP = ["0", "0", "4294967295"]  # /proc/self/uid_map of the initial user namespace


def _read_proc(path):
    """The text of a /proc or /proc/sys file, or None when it cannot be read. The one place the
    writer reads its process identity from; the unit-class checks (W53j..W53l, W56) replace it."""
    try:
        with open(path, encoding="ascii") as fh:
            return fh.read()
    except (OSError, ValueError):
        return None


def _in_init_userns():
    """True only when BOTH /proc/self/uid_map and gid_map are the identity map of every id (the
    initial user namespace). Unreadable or any other map: False (inside a user namespace an id
    the namespace does not map shows as the overflow id, and a capability is not an
    init-namespace capability)."""
    for name in ("uid_map", "gid_map"):
        text = _read_proc("/proc/self/" + name)
        if text is None or text.split() != _FULL_ID_MAP:
            return False
    return True


def _kernel_keeps_special_bits():
    """Whether a write by this process leaves set-user-ID and set-group-ID in place: the kernel
    keeps them only for a caller with CAP_FSETID in the INITIAL user namespace (capable() in
    file_remove_privs). Euid 0 is not enough: the root of a user namespace (a rootless container)
    has no init-namespace capability, and the kernel clears the bits for it as for any user.
    Unreadable /proc: False (the bits are treated as cleared, the safe assumption)."""
    if not _in_init_userns():
        return False
    for line in (_read_proc("/proc/self/status") or "").splitlines():
        if line.startswith("CapEff:"):
            try:
                return bool(int(line.split(":", 1)[1].strip(), 16) >> _CAP_FSETID & 1)
            except ValueError:
                return False
    return False


def _aliased_id(value, kind):
    """True when `value` (a file's uid or gid; `kind` is "uid" or "gid") may stand for an id this
    user namespace does not map: outside the initial namespace every unmapped id reads as the
    overflow id (/proc/sys/kernel/overflowuid / overflowgid, 65534 when unreadable), so such a
    file's owner or group cannot be told apart from a mapped id of the same number."""
    if _in_init_userns():
        return False
    text = _read_proc("/proc/sys/kernel/overflow" + kind)
    try:
        overflow = int(text) if text is not None else 65534
    except ValueError:
        overflow = 65534
    return value == overflow


def _in_group(gid):
    """Whether this process is in group `gid` (its effective group or a supplementary one). An
    overflow gid outside the initial user namespace is never "in": an unmapped file group and an
    unmapped supplementary group both read as that id (review round 5, F6)."""
    if _aliased_id(gid, "gid"):
        return False
    return gid == os.getegid() or gid in os.getgroups()


def _special_bits_lost(st):
    """The special mode bits a write by this process to the file `st` makes the kernel clear
    (file_remove_privs): none for a caller with CAP_FSETID in the initial user namespace; else
    set-user-ID always, and set-group-ID when the group may execute the file or the writer is not
    in the file's group. Conservative inside a user namespace: a namespace capability that would
    keep set-group-ID of a mapped group is not counted, so such a write may be refused."""
    if _kernel_keeps_special_bits():
        return 0
    mode = st.st_mode
    lost = mode & stat.S_ISUID
    if mode & stat.S_ISGID and (mode & stat.S_IXGRP or not _in_group(st.st_gid)):
        lost |= stat.S_ISGID
    return lost


def _check_in_place_keeps(fd, st, lost):
    """GuardError (nothing written) when an in-place write would remove something that cannot be
    put back afterwards: a special mode bit (`lost`, from _special_bits_lost) of a file this user
    may not chmod (another user's file, or one whose owner this user namespace does not map),
    set-group-ID of a group this user is not in (chmod silently drops it), or file capabilities
    (the kernel removes security.capability on every write). Called before the byte comparison,
    so an edit made while it runs is still seen."""
    if lost:
        if st.st_uid != os.geteuid():
            raise GuardError("an in-place write would clear the set-user-ID/set-group-ID bit of another "
                             "user's file, which cannot be set back; nothing written")
        if _aliased_id(st.st_uid, "uid"):
            raise GuardError("an in-place write would clear the set-user-ID/set-group-ID bit of a file whose "
                             "owner this user namespace does not map, which cannot be set back; nothing written")
        if lost & stat.S_ISGID and not _in_group(st.st_gid):
            raise GuardError("an in-place write would clear set-group-ID, which cannot be set back "
                             "(not in the file's group); nothing written")
    if "security.capability" in _xattr_names(fd):
        raise GuardError("an in-place write would remove the file capabilities (security.capability); "
                         "nothing written")


def _restore_mode(fd, mode, lost, sync=False):
    """Set back the special bits of `mode` that the write cleared (`lost`) and nothing else: the
    new mode is the CURRENT mode plus those bits, so a chmod made by someone else during the write
    keeps its permission bits (review round 5, F2). OSError(EPERM) when they do not read back.
    With `sync`, fsync after a change (the failure path's last step). A special bit in `lost` that
    a concurrent chmod removed is set again (the write cleared it too; the two cannot be told
    apart)."""
    want = mode & lost
    current = stat.S_IMODE(os.fstat(fd).st_mode)
    if current & want == want:
        return
    os.fchmod(fd, current | want)
    if stat.S_IMODE(os.fstat(fd).st_mode) & want != want:
        raise OSError(errno.EPERM, "the mode %04o could not be set back after the write" % (current | want))
    if sync:
        os.fsync(fd)


def _fsync_dir(directory):
    fd = os.open(directory, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def _write_in_place(target, old_raw, new_raw):
    """Overwrite the target's own inode (keeps hard links, owner, group, ACL, xattrs, inode flags).
    The kernel clears set-user-ID (and set-group-ID when the group may execute the file or the
    writer is not in its group) on such a write, unless the writer has CAP_FSETID in the initial
    user namespace; the bits it cleared are set back after the write, before the fsync, and also
    after a failed write (only those bits: the rest of the current mode is kept), or the write is
    refused before it starts when that is not possible (_check_in_place_keeps). Not atomic: on a
    failed write (any BaseException) it puts the old bytes back and re-raises."""
    fd = os.open(target, os.O_RDWR)
    try:
        st = os.fstat(fd)
        mode = stat.S_IMODE(st.st_mode)
        lost = _special_bits_lost(st)
        _check_in_place_keeps(fd, st, lost)
        now = b""
        while True:
            chunk = os.read(fd, 1 << 20)
            if not chunk:
                break
            now += chunk
        if now != old_raw:
            raise GuardError("the document changed on disk since it was read; nothing written")
        try:
            os.lseek(fd, 0, os.SEEK_SET)
            _write_all(fd, new_raw)
            os.ftruncate(fd, len(new_raw))
            _restore_mode(fd, mode, lost)
            os.fsync(fd)
        except BaseException:
            os.lseek(fd, 0, os.SEEK_SET)
            _write_all(fd, old_raw)
            os.ftruncate(fd, len(old_raw))
            os.fsync(fd)
            raise
        finally:
            _restore_mode(fd, mode, lost, sync=True)
    finally:
        os.close(fd)


def _write_replace(target, st, old_raw, new_raw):
    """Write a temp file beside the target, make its metadata equal the target's, fsync, replace,
    fsync the directory. False (nothing changed, no temp file left) when the metadata cannot be
    made equal or no temp file can be made."""
    directory = os.path.dirname(target)
    try:
        fd, tmp = tempfile.mkstemp(dir=directory, prefix=".pi_frontmatter.", suffix=".tmp")
    except OSError:
        return False  # no temp file possible beside the target (for example a read-only directory)
    try:
        try:
            _write_all(fd, new_raw)
            if not _copy_metadata(st, target, fd):
                os.close(fd)
                fd = -1
                os.unlink(tmp)
                return False
            os.fsync(fd)
        finally:
            if fd >= 0:
                os.close(fd)
        if _read_bytes(target) != old_raw:
            raise GuardError("the document changed on disk since it was read; nothing written")
        os.replace(tmp, target)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    _fsync_dir(directory)
    return True


def commit_bytes(path, old_raw, new_raw):
    """The ONE byte writer of the three header tools. Writes `new_raw` to `path` only when:
    the file on disk still holds exactly `old_raw` (a concurrent edit is refused, never
    reverted), the frontmatter bytes and boundary are unchanged, and this process may write the
    file. Writes the file's real path (a symlink stays a symlink). The file keeps its inode
    metadata: a file with one link owned by this user is replaced atomically by a temp file in
    the same directory that carries its mode, group and extended attributes (ACLs included),
    fsync'ed, then the directory is fsync'ed, but only when the temp file's metadata, checked
    after the copy, EQUALS the target's (_metadata: mode with special bits, owner, group, every
    listable extended attribute both ways, user inode flags); any other file (hard links, another
    owner, metadata that cannot be made equal, or no temp file possible beside it) is overwritten
    in place, which keeps the inode and its links, owner, group, attributes and flags but is not
    atomic (a failed write puts the old bytes back). An in-place write makes the kernel clear
    set-user-ID (and set-group-ID when the group may execute the file or the writer is not in its
    group) unless the writer has CAP_FSETID in the initial user namespace (euid 0 inside a user
    namespace does not count); the writer sets back the bits it cleared, keeping the rest of the
    current mode, and refuses BEFORE writing when it could not: another user's file with such a
    bit, a file whose owner or group the user namespace does not map (it reads as the overflow
    id), set-group-ID of a group this user is not in, or a file with file capabilities (removed by
    any write). Each path compares the disk bytes with `old_raw` immediately before it
    writes; an edit made after that comparison is not seen, and a metadata change made after the
    replace path's copy (for example a chmod) is undone by the replace.
    GuardError: refused, nothing written. OSError: the write failed (nothing written, or the old
    bytes put back)."""
    if not isinstance(old_raw, bytes) or not isinstance(new_raw, bytes):
        raise GuardError("bytes expected; nothing written")
    _check_frontmatter(old_raw, new_raw)
    target = os.path.realpath(path)
    if not os.access(target, os.W_OK):
        raise GuardError("not writable; nothing written")
    st = os.stat(target)
    if not (st.st_nlink == 1 and st.st_uid == os.geteuid() and _write_replace(target, st, old_raw, new_raw)):
        _write_in_place(target, old_raw, new_raw)


def write_guarded(path, snap, new_text):
    """The ONE write path of the Python doc tools: write `new_text` into the document `snap`
    was read from (read_doc), changing no byte outside the edited span (see _splice) and
    nothing commit_bytes() refuses. GuardError: refused, nothing written."""
    if not isinstance(snap, Snapshot) or not isinstance(new_text, str):
        raise GuardError("a read_doc() snapshot and a text are required; nothing written")
    commit_bytes(path, snap.raw, _splice(snap, new_text))


def _main(argv):
    if argv[:1] == ["--commit"]:
        if len(argv) != 4:
            sys.stderr.write("usage: pi_frontmatter.py --commit TARGET SNAPSHOT NEW\n")
            return 2
        try:
            commit_bytes(argv[1], _read_bytes(argv[2]), _read_bytes(argv[3]))
        except (GuardError, OSError) as exc:
            sys.stderr.write("pi_frontmatter --commit: %s\n" % exc)
            return 1
        return 0
    if len(argv) != 1:
        sys.stderr.write("usage: pi_frontmatter.py FILE | --commit TARGET SNAPSHOT NEW\n")
        return 2
    with open(argv[0], encoding="utf-8") as fh:
        print(frontmatter_end(split_lines(fh.read())))
    return 0


if __name__ == "__main__":
    sys.exit(_main(sys.argv[1:]))
