#!/usr/bin/env bash
#
# Purpose
#   Test for the ONE write path of the three header tools: pi_frontmatter.write_guarded (the
#   two Python tools) and pi_frontmatter.py --commit (doc_revision_bump.sh). The class under
#   test is "a tool write changes bytes it was not asked to change, or loses something the
#   file had". Review round 5 of the 2026-12-08 frontmatter fix measured these members of it:
#
#     F1  CR LF turned into LF, an invalid UTF-8 byte turned into U+FFFD, a concurrent edit
#         reverted, a hard link split (the guard compared DECODED text, not on-disk bytes);
#     F6  owner, group, ACL and extended attributes dropped, hard links split, no fsync;
#     F2  nine reviewer mutants survived because nothing tested these behaviours.
#
#   Every check below runs the REAL module or the REAL tool command line on real files in a
#   sandbox. No part of the system under test is replaced. Two kinds of instrumentation are
#   used and named here so they are not mistaken for doubles (§11.4.289):
#     * an audit hook (sitecustomize.py in the sandbox, enabled only by FMW_HOOK_PATH) that,
#       at the Nth open of one document inside the tool's own process, appends one line to
#       that document: a real concurrent write at a fixed point, so the concurrency check is
#       deterministic. The hook records that it fired; a run where it did not fire is a FAIL
#       (precondition not reached, §11.4.199), never a PASS;
#     * RLIMIT_FSIZE (`ulimit -f`), so the kernel refuses the write with EFBIG: a real
#       write failure, used to test the failure paths.
#   Two checks use a condition made by the test, not by the kernel, and say so: W39, where the
#   same hook file raises OSError at the temp file's first fsetxattr (FMW_FAULT_EVENT), and W42,
#   where it sets the attribute user.stray on the temp file at its fchmod (FMW_STRAY_FLAG), so
#   the copy completes without an error and only the equality check can see the difference;
#   because on this host every property a user can give the target can also be given to the
#   temp file.
#
#   Checks (each prints PASS, FAIL or SKIP with its reason):
#     W1..W42  library: byte-exact splice (CR LF, bare-LF-free output, invalid UTF-8 kept,
#              multibyte UTF-8 W34), frontmatter-change refusal, concurrent edit refused (also
#              a same-length edit on both paths, W35/W36), snapshot forgery refused, read-back
#              mismatch refused, hard link and inode kept, shorter in-place write (W37),
#              symlink kept, mode, set-group-ID with another group (W32), group, extended
#              attribute, ACL, directory default ACL (W31) and inode flag (W33) kept while the
#              replace is still atomic (new inode), the metadata comparison itself (W40), the
#              in-place fallback for a read-only directory (W38) and for metadata that cannot
#              be made equal (W39, a fault injected by the audit hook below; W42, a stray
#              attribute the hook adds after the copy), an inode flag the temp file inherits
#              from its directory and the target lacks is removed (W41), temp file removed
#              on failure, cross-file-system TMPDIR, in-place failure restores the old bytes,
#              fsync of the file and of the directory (strace, control-needled), the atomic
#              replace of a single-link file, and the byte writer's --commit command line.
#     WEND     the library battery ran to its end (a traceback would drop later checks).
#     T1..T11  tools: the same properties through backfill --apply, scaffold --apply and the
#              bump, plus the reviewer's N7 (indented ToC in frontmatter), N14 (exit
#              precedence), N15/N16 (an OSError write failure is reported, not a traceback),
#              a concurrent edit during a real tool run, a directory default ACL (T10) and
#              the bump run through a symlink (T11).
#     X*       paired mutations (§1.1): an identity control (an unmutated copy) must pass every
#              battery first; then every mutant MUST be killed by a FAIL of the checks its row
#              names (`expect`), or is recorded with its reason (`equivalent`).
#
# Usage
#   bash tests/testing/test_pi_frontmatter_writer.sh [--quiet] [--no-mutants]
#
# Inputs / Outputs
#   Reads scripts/testing/{pi_frontmatter.py,backfill_md_metadata.py,doc_header_scaffold.py,
#   doc_revision_bump.sh}. Prints PASS/FAIL/SKIP lines and a summary; exit 0 when no FAIL.
#
# Side-effects
#   One mktemp -d sandbox under $TMPDIR, removed on exit (path-guarded, §11.4.287). Nothing
#   outside it is written. HOME is not changed.
#
# Dependencies
#   bash, python3 (>= 3.8 for audit hooks), git, awk; optional: strace (W23/W24),
#   setfacl/getfacl (W17, W31, T10), chattr/lsattr (W33, W40, W41), a second group of the current user that chown accepts
#   (W15, W32, the W40 group case; in a user namespace an unmapped group fails with EINVAL: SKIP), /dev/shm on another
#   file system (W20). A missing optional tool gives SKIP with the reason, never PASS.
#
# Cross-references
#   scripts/testing/pi_frontmatter.py, docs/scripts/pi_frontmatter.md,
#   tests/testing/test_backfill_frontmatter.sh (boundary rule, corpus, earlier mutants),
#   §1.1, §9, §11.4.199, §11.4.201, §11.4.276(C)/(D), §11.4.289.

set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TOOLDIR="$REPO_ROOT/scripts/testing"
QUIET=0; MUTANTS=1
for a in "$@"; do
    case "$a" in --quiet) QUIET=1 ;; --no-mutants) MUTANTS=0 ;; *) echo "usage: $0 [--quiet] [--no-mutants]" >&2; exit 2 ;; esac
done
PASS=0; FAIL=0; SKIP=0
ok()   { PASS=$((PASS+1)); [[ $QUIET -eq 0 ]] && printf 'PASS  %s\n' "$1"; return 0; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; return 0; }
skip() { SKIP=$((SKIP+1)); printf 'SKIP  %s\n' "$1"; return 0; }
export PYTHONDONTWRITEBYTECODE=1
GIT_ID=(-c user.email=t@example.invalid -c user.name=t)

SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/fm-writer-test.XXXXXX")" || { echo "FATAL: no sandbox" >&2; exit 1; }
cleanup() {
    chmod -R u+w -- "${SANDBOX:?}" 2>/dev/null
    case "$SANDBOX" in
        "${TMPDIR:-/tmp}"/fm-writer-test.?*) rm -rf -- "${SANDBOX:?}" ;;
        *) echo "WARN: refusing to remove unexpected path: $SANDBOX" >&2 ;;
    esac
}
trap cleanup EXIT

# ---- the concurrent-edit hook (see the header) ---------------------------------------------
mkdir -p "$SANDBOX/hook"
cat > "$SANDBOX/hook/sitecustomize.py" <<'PY'
import os, sys
_target = os.environ.get("FMW_HOOK_PATH")
if _target:
    _nth = int(os.environ.get("FMW_HOOK_NTH", "2"))
    _flag = os.environ["FMW_HOOK_FLAG"]
    _state = {"n": 0, "done": False}

    def _hook(event, args):
        if event != "open" or _state["done"] or not args:
            return
        p = args[0]
        if not isinstance(p, (str, bytes)):
            return
        try:
            if os.path.realpath(os.fsdecode(p)) != _target:
                return
        except Exception:
            return
        _state["n"] += 1
        if _state["n"] == _nth:
            _state["done"] = True
            fd = os.open(_target, os.O_WRONLY | os.O_APPEND)
            os.write(fd, b"concurrent edit\n")
            os.close(fd)
            fd = os.open(_flag, os.O_WRONLY | os.O_CREAT, 0o600)
            os.close(fd)

    sys.addaudithook(_hook)

# Fault injection for ONE branch (W39): at the first audit event FMW_FAULT_EVENT whose first
# argument is a file descriptor (the temp file; the target is never changed through an fd), the
# hook raises OSError(EPERM), so that call fails inside the real module. The failure is made by
# the test, not by the kernel; W39 says so in its line.
_fault = os.environ.get("FMW_FAULT_EVENT")
if _fault:
    import errno as _errno
    _fflag = os.environ["FMW_FAULT_FLAG"]
    _fstate = {"done": False}

    def _fhook(event, args):
        if event != _fault or _fstate["done"] or not args or not isinstance(args[0], int):
            return
        _fstate["done"] = True
        fd = os.open(_fflag, os.O_WRONLY | os.O_CREAT, 0o600)
        os.close(fd)
        raise OSError(_errno.EPERM, "fault injected by the test hook at " + event)

    sys.addaudithook(_fhook)

# Stray attribute for ONE branch (W42): at the first `os.chmod` audit event whose first argument
# is a file descriptor (the writer's fchmod of the temp file; the target is never changed through
# an fd), the hook sets the extended attribute user.stray on that descriptor. The copy itself then
# completes without an error, but the temp file now carries an attribute the target does not
# have, so only the equality check can see it. Made by the test, not by the kernel; W42 says so.
_stray = os.environ.get("FMW_STRAY_FLAG")
if _stray:
    _sstate = {"done": False}

    def _shook(event, args):
        if event != "os.chmod" or _sstate["done"] or not args or not isinstance(args[0], int):
            return
        _sstate["done"] = True
        os.setxattr(args[0], "user.stray", b"x")
        fd = os.open(_stray, os.O_WRONLY | os.O_CREAT, 0o600)
        os.close(fd)

    sys.addaudithook(_shook)
PY

# ---- library battery ----------------------------------------------------------------------
cat > "$SANDBOX/lib.py" <<'PY'
import importlib.util, os, shutil, stat, subprocess, sys, tempfile

tooldir, work, hookdir = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(work, exist_ok=True)


def emit(good, msg):
    print(("PASS  " if good else "FAIL  ") + msg)


def skip(msg):
    print("SKIP  " + msg)


sys.dont_write_bytecode = True
try:
    spec = importlib.util.spec_from_file_location("pi_frontmatter", os.path.join(tooldir, "pi_frontmatter.py"))
    pf = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(pf)
    read_doc, write_guarded, GuardError = pf.read_doc, pf.write_guarded, pf.GuardError
except Exception as exc:  # the interface itself is under test
    emit(False, "W0 module interface read_doc/write_guarded/GuardError: %s: %s" % (type(exc).__name__, exc))
    sys.exit(0)
emit(True, "W0 module interface read_doc/write_guarded/GuardError present")

n = [0]


def fresh(raw, mode=0o640, name=None):
    n[0] += 1
    d = os.path.join(work, "c%03d" % n[0])
    os.makedirs(d)
    p = os.path.join(d, name or "doc.md")
    with open(p, "wb") as fh:
        fh.write(raw)
    os.chmod(p, mode)
    return d, p


def rb(p):
    with open(p, "rb") as fh:
        return fh.read()


def guarded(p, snap, new):
    try:
        write_guarded(p, snap, new)
        return None
    except GuardError as exc:
        return "GuardError: %s" % exc
    except Exception as exc:
        return "%s: %s" % (type(exc).__name__, exc)


HDR = "**Revision:** 1\n"
CRLF = b"---\r\nname: c\r\ndescription: d\r\n---\r\n# T\r\n\r\nbody one\r\nbody two\r\n"

# W1 CR LF everywhere: only the inserted line is new, it takes the file's CR LF, nothing else moves.
d, p = fresh(CRLF)
s = read_doc(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
want = CRLF.replace(b"# T\r\n", b"# T\r\n**Revision:** 1\r\n", 1)
emit(r is None and rb(p) == want, "W1 CR LF document: inserted line written as CR LF, every other byte unchanged (%s)" % r)
emit(rb(p).count(b"\n") == rb(p).count(b"\r\n"), "W2 CR LF document: no bare LF line end after the write")

# W3 mixed line ends: CR LF frontmatter kept byte for byte, an LF body keeps LF.
MIX = b"---\r\nname: m\r\n---\r\n# T\n\nbody\n"
d, p = fresh(MIX)
s = read_doc(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is None and rb(p) == MIX.replace(b"# T\n", b"# T\n**Revision:** 1\n", 1),
     "W3 mixed line ends: CR LF frontmatter kept, inserted line LF (%s)" % r)

# W4 invalid UTF-8 in the frontmatter and the body: both bytes survive the write.
BAD = b"---\nname: caf\xe9\n---\n# T\n\nbody \xff\n"
d, p = fresh(BAD)
s = read_doc(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is None and rb(p) == BAD.replace(b"# T\n", b"# T\n**Revision:** 1\n", 1),
     "W4 invalid UTF-8 bytes 0xE9 (frontmatter) and 0xFF (body) kept byte for byte (%s)" % r)
emit(b"\xef\xbf\xbd" not in rb(p), "W5 no U+FFFD replacement character written")

# W6 a frontmatter change is refused, nothing written.
FM = b"---\nname: x\ndescription: d\n---\n# T\n\nbody\n"
d, p = fresh(FM)
s = read_doc(p)
r = guarded(p, s, s.text.replace("description: d", "description: e"))
emit(r is not None and r.startswith("GuardError") and rb(p) == FM, "W6 a changed frontmatter value is refused, file unchanged (%s)" % r)
r = guarded(p, s, s.text.replace("---\n# T", "# T", 1))
emit(r is not None and r.startswith("GuardError") and rb(p) == FM, "W7 a moved closer is refused, file unchanged (%s)" % r)

# W8 a concurrent edit between the read and the write is refused and kept.
d, p = fresh(FM)
s = read_doc(p)
with open(p, "ab") as fh:
    fh.write(b"edited by someone else\n")
other = rb(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is not None and r.startswith("GuardError") and rb(p) == other,
     "W8 a concurrent edit after the read is refused and kept, not reverted (%s)" % r)

# W9 a snapshot of another file (same frontmatter) is refused: the writer checks the disk bytes.
d, p = fresh(FM)
_, q = fresh(FM.replace(b"body", b"other body"))
r = guarded(p, read_doc(q), read_doc(q).text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is not None and r.startswith("GuardError") and rb(p) == FM, "W9 a snapshot that is not the target's bytes is refused (%s)" % r)

# W10 a plain string instead of a snapshot is refused (no caller-supplied text can be the reference).
d, p = fresh(FM)
r = guarded(p, FM.decode(), FM.decode().replace("# T\n", "# T\n" + HDR, 1))
emit(r is not None and r.startswith("GuardError") and rb(p) == FM, "W10 a string instead of a snapshot is refused (%s)" % r)

# W11 bytes that would not read back as the intended text are refused (bare CR + inserted LF).
CR = b"---\nx: 1\n---\n# T\rline\n"
d, p = fresh(CR)
s = read_doc(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n\n", 1))
emit(r is not None and r.startswith("GuardError") and rb(p) == CR,
     "W11 an edit whose bytes would merge with a bare CR (read back differently) is refused (%s)" % r)

# W12 hard link: inode and link count kept, the other name shows the new bytes.
d, p = fresh(FM)
link = os.path.join(d, "other_name.md")
os.link(p, link)
ino = os.stat(p).st_ino
s = read_doc(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
st = os.stat(p)
emit(r is None and st.st_ino == ino and st.st_nlink == 2 and rb(link) == rb(p) and HDR.encode() in rb(p),
     "W12 hard link kept: same inode, 2 links, both names show the new bytes (%s)" % r)

# W13 symlink: the link stays a link, the real file gets the bytes.
d, real = fresh(FM, name="real.md")
lnk = os.path.join(d, "link.md")
os.symlink("real.md", lnk)
s = read_doc(lnk)
r = guarded(lnk, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is None and os.path.islink(lnk) and HDR.encode() in rb(real), "W13 a symlinked document stays a symlink, the real file is written (%s)" % r)

# W14..W17, W31..W33: each property is kept AND the atomic replace was still taken (a new inode):
# the replace path copies the property; the in-place fallback (which keeps it trivially) is only
# for what cannot be made equal, and is tested on its own (W38, W39).
def ino_of(path):
    return os.stat(path).st_ino


# W14 mode bits kept.
d, p = fresh(FM, mode=0o604)
ino = ino_of(p)
s = read_doc(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is None and stat.S_IMODE(os.stat(p).st_mode) == 0o604 and ino_of(p) != ino,
     "W14 mode 0604 kept, replaced atomically (%s, mode %o, new inode %s)" % (r, stat.S_IMODE(os.stat(p).st_mode), ino_of(p) != ino))

def chown_alt_group(path):
    """Give `path` a group of this user other than its own: (gid, None) on success, or
    (None, reason) when no such group exists or the kernel refuses every one. In a user namespace
    a supplementary group that is not mapped shows as the overflow group (65534) and chown to it
    fails with EINVAL (review round 2, N1): that is a host limit, reported as SKIP, not a crash."""
    own = os.stat(path).st_gid
    alt = sorted(set(g for g in os.getgroups() if g != own))
    if not alt:
        return None, "this user has no second group"
    errors = []
    for g in alt:
        try:
            os.chown(path, -1, g)
            return g, None
        except OSError as exc:
            errors.append("chown to group %d: %s" % (g, os.strerror(exc.errno)))
    return None, "no second group can be given to a file here (%s)" % "; ".join(errors)


# W15 group kept (needs a second group of this user that chown accepts).
d, p = fresh(FM)
g, why = chown_alt_group(p)
if g is None:
    skip("W15 group kept: %s" % why)
else:
    ino = ino_of(p)
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    emit(r is None and os.stat(p).st_gid == g and ino_of(p) != ino,
         "W15 group %d kept, replaced atomically (%s, now %d, new inode %s)" % (g, r, os.stat(p).st_gid, ino_of(p) != ino))

# W16 extended attribute kept.
d, p = fresh(FM)
try:
    os.setxattr(p, "user.fmw", b"keep")
except OSError as exc:
    skip("W16 xattr kept: user xattrs not supported here (%s)" % exc)
else:
    ino = ino_of(p)
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    try:
        got = os.getxattr(p, "user.fmw")
    except OSError:
        got = None
    emit(r is None and got == b"keep" and ino_of(p) != ino,
         "W16 user xattr kept, replaced atomically (%s, %r, new inode %s)" % (r, got, ino_of(p) != ino))

# W17 ACL kept.
d, p = fresh(FM)
uid = str(os.getuid())
if shutil.which("setfacl") is None or shutil.which("getfacl") is None:
    skip("W17 ACL kept: setfacl/getfacl not installed")
elif subprocess.run(["setfacl", "-m", "u:%s:r--" % uid, p], capture_output=True).returncode != 0:
    skip("W17 ACL kept: setfacl refused on this file system")
else:
    before = subprocess.run(["getfacl", "-n", "-p", p], capture_output=True, text=True).stdout
    ino = ino_of(p)
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    after = subprocess.run(["getfacl", "-n", "-p", p], capture_output=True, text=True).stdout
    emit(r is None and ("user:%s:r--" % uid) in after and after == before and ino_of(p) != ino,
         "W17 ACL entry kept, replaced atomically (%s, new inode %s)" % (r, ino_of(p) != ino))

# W18 a read-only target is refused.
d, p = fresh(FM, mode=0o444)
if os.access(p, os.W_OK):
    skip("W18 read-only refused: a 0444 file is writable for this user")
else:
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    emit(r is not None and r.startswith("GuardError") and rb(p) == FM, "W18 a read-only target is refused (%s)" % r)

# W25 a single-link file of this user is replaced atomically (a new inode), not written in place.
d, p = fresh(FM)
ino = os.stat(p).st_ino
s = read_doc(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is None and os.stat(p).st_ino != ino and os.listdir(d) == ["doc.md"],
     "W25 single-link file: replaced atomically (new inode), no temp file left (%s)" % r)

# W26 the in-place path (hard-linked file) refuses a concurrent edit too.
d, p = fresh(FM)
os.link(p, os.path.join(d, "second.md"))
s = read_doc(p)
with open(p, "ab") as fh:
    fh.write(b"edited by someone else\n")
other = rb(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is not None and r.startswith("GuardError") and rb(p) == other,
     "W26 hard-linked file: a concurrent edit is refused and kept (%s)" % r)

# W27 an edit whose span contains a byte that is not valid UTF-8 writes that byte back unchanged.
B2 = b"# T\n\nbody \xff x\n"
d, p = fresh(B2)
s = read_doc(p)
r = guarded(p, s, s.text.replace("body", "BODY").replace(" x\n", " Y\n"))
emit(r is None and rb(p) == b"# T\n\nBODY \xff Y\n", "W27 an edited span holding 0xFF writes 0xFF back (%s, %r)" % (r, rb(p)))

# W28/W29 the byte writer itself (pi_frontmatter.py --commit, the bump's path): a frontmatter
# whose TEXT is equal but whose BYTES differ (CR LF -> LF) is refused, as is a value change.
for tag, new in (("W28 frontmatter CR LF -> LF (same text, other bytes)", CRLF.replace(b"---\r\nname: c\r\n", b"---\nname: c\n", 1)),
                 ("W29 frontmatter value change", CRLF.replace(b"description: d", b"description: e"))):
    d, p = fresh(CRLF)
    snapf, newf = os.path.join(d, "..", os.path.basename(d) + ".snap"), os.path.join(d, "..", os.path.basename(d) + ".new")
    open(snapf, "wb").write(CRLF)
    open(newf, "wb").write(new)
    cp = subprocess.run([sys.executable, os.path.join(tooldir, "pi_frontmatter.py"), "--commit", p, snapf, newf],
                        capture_output=True, text=True)
    emit(cp.returncode == 1 and rb(p) == CRLF, "%s: --commit refuses, exit 1, file unchanged (rc=%d)" % (tag, cp.returncode))
d, p = fresh(CRLF)
snapf, newf = p + ".snap", p + ".new"
open(snapf, "wb").write(CRLF)
open(newf, "wb").write(CRLF.replace(b"body one", b"body ONE"))
cp = subprocess.run([sys.executable, os.path.join(tooldir, "pi_frontmatter.py"), "--commit", p, snapf, newf],
                    capture_output=True, text=True)
emit(cp.returncode == 0 and rb(p) == CRLF.replace(b"body one", b"body ONE"), "W29b --commit writes a body change (rc=%d)" % cp.returncode)

# W30 commit_bytes refuses text in place of bytes.
d, p = fresh(FM)
try:
    pf.commit_bytes(p, FM.decode(), FM)
    r = None
except GuardError as exc:
    r = "GuardError: %s" % exc
except Exception as exc:
    r = "%s: %s" % (type(exc).__name__, exc)
emit(r is not None and r.startswith("GuardError") and rb(p) == FM, "W30 commit_bytes refuses a str snapshot (%s)" % r)

def getfacl(path):
    return subprocess.run(["getfacl", "-n", "-p", "--omit-header", path], capture_output=True, text=True).stdout


def lsattr(path):
    cp = subprocess.run(["lsattr", "-d", path], capture_output=True, text=True)
    return cp.stdout.split()[0] if cp.returncode == 0 and cp.stdout.split() else None


def probe_file(directory):
    """A new file made in `directory` the way the writer makes its temp file (control needle)."""
    fd, probe = tempfile.mkstemp(dir=directory, prefix=".probe.")
    os.close(fd)
    return probe


# W31 (review F-S1) a directory default ACL: the temp file inherits an access ACL naming another
# user; the replace must REMOVE it, so the document keeps exactly its own permissions. Control
# needle (§11.4.199): a new file made in that directory does carry the inherited entry.
d, p = fresh(FM, mode=0o640)
if shutil.which("setfacl") is None or shutil.which("getfacl") is None:
    skip("W31 directory default ACL: setfacl/getfacl not installed")
elif subprocess.run(["setfacl", "-d", "-m", "u:65534:rwx", d], capture_output=True).returncode != 0:
    skip("W31 directory default ACL: setfacl -d refused on this file system")
else:
    probe = probe_file(d)
    needle = "user:65534:" in getfacl(probe)
    os.unlink(probe)
    if not needle:
        emit(False, "W31 directory default ACL: precondition not reached (a new file in the directory did not inherit the entry)")
    else:
        before = getfacl(p)
        ino = ino_of(p)
        s = read_doc(p)
        r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
        after = getfacl(p)
        emit(r is None and after == before and "65534" not in after and ino_of(p) != ino and os.listdir(d) == ["doc.md"],
             "W31 directory default ACL: no inherited entry added, ACL unchanged, replaced atomically (%s, after %r)"
             % (r, after.replace("\n", ";")))

# W32 (review F-S2) set-group-ID with another group: an unprivileged chown that changes the group
# clears set-group-ID, so the mode must be set after the group.
d, p = fresh(FM)
g, why = chown_alt_group(p)
if g is None:
    skip("W32 set-group-ID with another group: %s" % why)
else:
    alt = [g]
    os.chmod(p, 0o2670)
    if stat.S_IMODE(os.stat(p).st_mode) != 0o2670:
        skip("W32 set-group-ID: the file system did not keep mode 2670 on the fixture")
    else:
        ino = ino_of(p)
        s = read_doc(p)
        r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
        m = stat.S_IMODE(os.stat(p).st_mode)
        emit(r is None and m == 0o2670 and os.stat(p).st_gid == alt[0] and ino_of(p) != ino,
             "W32 mode 2670 and group %d kept, replaced atomically (%s, mode %o, gid %d, new inode %s)"
             % (alt[0], r, m, os.stat(p).st_gid, ino_of(p) != ino))

# W33 (review F-S3) an inode flag (chattr +d, nodump) is kept. Control needle: a new file in the
# directory does not get the flag, so the writer, not inheritance, must carry it.
d, p = fresh(FM)
if shutil.which("chattr") is None or shutil.which("lsattr") is None:
    skip("W33 inode flag: chattr/lsattr not installed")
elif subprocess.run(["chattr", "+d", p], capture_output=True).returncode != 0 or "d" not in (lsattr(p) or ""):
    skip("W33 inode flag: chattr +d not supported on this file system")
else:
    probe = probe_file(d)
    inherited = "d" in (lsattr(probe) or "")
    os.unlink(probe)
    before = lsattr(p)
    ino = ino_of(p)
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    emit(not inherited and r is None and lsattr(p) == before and ino_of(p) != ino,
         "W33 inode flag nodump kept, replaced atomically (%s, %s -> %s, inherited by a new file: %s)"
         % (r, before, lsattr(p), inherited))

# W34 (review F-I1) valid multibyte UTF-8 before and after the edit (2-, 3- and 4-byte characters,
# with LF and with CR LF): every byte outside the inserted line is unchanged.
for tag, nl in (("W34 LF", b"\n"), ("W34b CR LF", b"\r\n")):
    MB = nl.join([b"---", "name: café §".encode(), b"---",
                  "# Tîtle § — ü \U0001F600".encode(), b"",
                  "pre ¶ € 中".encode(), b"# T", "after é—\U0001F600 end".encode(), b""])
    d, p = fresh(MB)
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("\n# T\n", "\n# T\n" + HDR, 1))
    want = MB.replace(nl + b"# T" + nl, nl + b"# T" + nl + b"**Revision:** 1" + nl, 1)
    emit(r is None and rb(p) == want and want != MB,
         "%s: multibyte UTF-8 before and after the edit, every other byte unchanged (%s)" % (tag, r))

# W35/W36 (review F-I2, RV2/RV3) a SAME-LENGTH concurrent edit is refused and kept, on the replace
# path (one link) and on the in-place path (hard link).
for tag, linked in (("W35 replace path", False), ("W36 in-place path", True)):
    d, p = fresh(FM)
    if linked:
        os.link(p, os.path.join(d, "second.md"))
    s = read_doc(p)
    with open(p, "r+b") as fh:  # same length, same inode: only the content differs
        fh.write(FM.replace(b"body", b"BODY"))
    other = rb(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    emit(len(other) == len(FM) and other != FM and r is not None and r.startswith("GuardError") and rb(p) == other,
         "%s: a same-length concurrent edit is refused and kept (%s)" % (tag, r))

# W37 (review F-I2, RV6) the in-place path writes a SHORTER content: exact bytes, no stale tail.
LONG = b"---\nname: x\n---\n# T\n\nline one\nline two\nline three\n"
d, p = fresh(LONG)
os.link(p, os.path.join(d, "second.md"))
s = read_doc(p)
r = guarded(p, s, s.text.replace("line two\nline three\n", ""))
emit(r is None and rb(p) == b"---\nname: x\n---\n# T\n\nline one\n",
     "W37 in-place path, shorter content: exact bytes, no stale tail (%s, %r)" % (r, rb(p)))

# W38 (review F-I2, RV7) a read-only directory: no temp file is possible, so the writer falls back
# to the in-place write (same inode) instead of failing. Control needle: a new file there fails.
d, p = fresh(FM)
ino = ino_of(p)
os.chmod(d, 0o555)
try:
    try:
        os.unlink(probe_file(d))
        writable_dir = True
    except OSError:
        writable_dir = False
    if writable_dir:
        skip("W38 read-only directory: a 0555 directory is writable for this user")
    else:
        s = read_doc(p)
        r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
        emit(r is None and ino_of(p) == ino and HDR.encode() in rb(p) and os.listdir(d) == ["doc.md"],
             "W38 read-only directory: written in place, same inode (%s)" % r)
finally:
    os.chmod(d, 0o755)


# W40 the metadata comparison (pf._metadata) on real files: each single difference is detected,
# and two equal files compare equal (the control).
def meta(path):
    fd = os.open(path, os.O_RDONLY)
    try:
        return pf._metadata(fd)
    finally:
        os.close(fd)


def reset(path):
    os.chmod(path, 0o640)
    os.chown(path, -1, os.getgid())
    for x in os.listxattr(path):
        if x.startswith("user."):
            os.removexattr(path, x)
    if shutil.which("chattr"):
        subprocess.run(["chattr", "-d", path], capture_output=True)


d, a = fresh(FM, mode=0o640, name="a.md")
b = os.path.join(d, "b.md")
shutil.copyfile(a, b)
g40, why40 = chown_alt_group(b)
os.chown(b, -1, os.getgid())
alt = [] if g40 is None else [g40]
if g40 is None:
    skip("W40 group case: %s (the other W40 cases still run)" % why40)
cases = [("equal files (control)", lambda: None, True),
         ("set-group-ID bit", lambda: os.chmod(b, 0o2640), False),
         ("permission bits", lambda: os.chmod(b, 0o600), False),
         ("extra xattr", lambda: os.setxattr(b, "user.fmw", b"x"), False),
         ("xattr value", lambda: (os.setxattr(a, "user.fmw", b"x"), os.setxattr(b, "user.fmw", b"y")), False)]
if alt:
    cases.append(("group", lambda: os.chown(b, -1, alt[0]), False))
if shutil.which("chattr"):
    cases.append(("inode flag", lambda: subprocess.run(["chattr", "+d", b], capture_output=True, check=True), False))
problems = []
for name, change, want_equal in cases:
    reset(a)
    reset(b)
    try:
        change()
    except (OSError, subprocess.CalledProcessError) as exc:
        problems.append("%s: could not set up (%s)" % (name, exc))
        continue
    if (meta(a) == meta(b)) != want_equal:
        problems.append("%s: compared %s" % (name, "unequal" if want_equal else "EQUAL"))
emit(not problems, "W40 _metadata detects each single difference and passes the equal control (%d cases) (%s)"
     % (len(cases), "; ".join(problems) or "ok"))

# W41 (review round 2, R2-1) an inode flag the temp file INHERITS from its directory and the target
# does not have (chattr +d on the directory, not on the document): the flag copy must REMOVE it, so
# the document is replaced atomically without the flag. Control needle (§11.4.199): a new file made
# in that directory does carry the flag. A copy that only adds the target's flags leaves it on the
# temp file; with the equality check the writer then falls back to in place (same inode, so this
# check fails on the inode), without it the document gains the flag.
d, p = fresh(FM)
if shutil.which("chattr") is None or shutil.which("lsattr") is None:
    skip("W41 inherited inode flag: chattr/lsattr not installed")
elif subprocess.run(["chattr", "+d", d], capture_output=True).returncode != 0 or "d" not in (lsattr(d) or ""):
    skip("W41 inherited inode flag: chattr +d on a directory not supported on this file system")
else:
    probe = probe_file(d)
    inherited = "d" in (lsattr(probe) or "")
    os.unlink(probe)
    before = lsattr(p)
    if not inherited:
        emit(False, "W41 inherited inode flag: precondition not reached (a new file in the +d directory did not get the flag)")
    elif "d" in (before or ""):
        emit(False, "W41 inherited inode flag: precondition not reached (the target already carries the flag: %s)" % before)
    else:
        ino = ino_of(p)
        s = read_doc(p)
        r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
        emit(r is None and lsattr(p) == before and ino_of(p) != ino and os.listdir(d) == ["doc.md"],
             "W41 directory flag nodump inherited by the temp file is removed: flags unchanged, replaced atomically"
             " (%s, %s -> %s, new inode %s)" % (r, before, lsattr(p), ino_of(p) != ino))

# Child runs: a fresh interpreter with a resource limit or a different TMPDIR.
CHILD = r'''
import importlib.util, os, resource, sys
tooldir, p, limit = sys.argv[1], sys.argv[2], int(sys.argv[3])
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("pi_frontmatter", os.path.join(tooldir, "pi_frontmatter.py"))
pf = importlib.util.module_from_spec(spec); spec.loader.exec_module(pf)
s = pf.read_doc(p)
if limit:
    resource.setrlimit(resource.RLIMIT_FSIZE, (limit, limit))
try:
    pf.write_guarded(p, s, s.text.replace("# T\n", "# T\n" + "**Revision:** 1\n" * 50, 1))
    print("WROTE")
except pf.GuardError as exc:
    print("GUARD", exc)
except OSError as exc:
    print("OSERROR", exc.errno)
'''


def child(p, limit=0, env=None):
    return subprocess.run([sys.executable, "-c", CHILD, tooldir, p, str(limit)], capture_output=True, text=True,
                          env=env).stdout.strip()


BIG = b"---\nname: big\n---\n# T\n\n" + b"x" * 3000 + b"\n"
# W19 a failed write (EFBIG) leaves the target unchanged and no temp file.
d, p = fresh(BIG)
out = child(p, limit=len(BIG) + 10)
emit(out.startswith("OSERROR") and rb(p) == BIG and os.listdir(d) == ["doc.md"],
     "W19 a write failure (EFBIG) raises OSError, target unchanged, no temp file left (%s, %s)" % (out, sorted(os.listdir(d))))

# W20 a TMPDIR on another file system does not matter (the temp file is made beside the target).
shm = "/dev/shm"
if not os.path.isdir(shm) or os.stat(shm).st_dev == os.stat(work).st_dev or not os.access(shm, os.W_OK):
    skip("W20 cross-file-system TMPDIR: no writable /dev/shm on another file system")
else:
    d, p = fresh(BIG)
    env = dict(os.environ, TMPDIR=shm)
    out = child(p, env=env)
    emit(out == "WROTE" and b"**Revision:** 1" in rb(p), "W20 TMPDIR on another file system: written (%s)" % out)

# W39 the temp file's metadata cannot be made equal (its first fsetxattr fails; the failure is
# injected by the test hook, see the header, not made by the kernel): the writer falls back to the
# in-place write, keeps the attribute and the inode, and leaves no temp file. The hook's flag
# proves that the failure happened (§11.4.199).
d, p = fresh(BIG)
try:
    os.setxattr(p, "user.fmw", b"keep")
    has_xattr = True
except OSError:
    has_xattr = False
if not has_xattr:
    skip("W39 metadata copy fails: user xattrs not supported here")
else:
    ino = ino_of(p)
    flag = os.path.join(work, "fault.%d" % n[0])
    out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_FAULT_EVENT="os.setxattr", FMW_FAULT_FLAG=flag))
    got = os.getxattr(p, "user.fmw") if "user.fmw" in os.listxattr(p) else None
    if not os.path.exists(flag):
        emit(False, "W39 metadata copy fails: the injected fault never fired (precondition not reached) (%s)" % out)
    else:
        emit(out == "WROTE" and ino_of(p) == ino and got == b"keep" and os.listdir(d) == ["doc.md"],
             "W39 metadata copy fails (fault injected by the test hook): in-place fallback, inode and xattr kept,"
             " no temp file (%s, %r, %s)" % (out, got, sorted(os.listdir(d))))

# W42 (review round 2, R2-1) the metadata copy COMPLETES without an error but leaves the temp file
# unequal: the test hook sets user.stray on the temp file at its fchmod (see the header; made by
# the test, not by the kernel). Only the equality check can see it, so the writer must fall back
# to the in-place write: same inode, the target has no user.stray, no temp file. The hook's flag
# proves that the stray attribute was set (§11.4.199).
d, p = fresh(BIG)
try:
    os.setxattr(p, "user.fmw", b"probe")
    os.removexattr(p, "user.fmw")
    has_xattr = True
except OSError:
    has_xattr = False
if not has_xattr:
    skip("W42 stray attribute after the copy: user xattrs not supported here")
else:
    ino = ino_of(p)
    flag = os.path.join(work, "stray.%d" % n[0])
    out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_STRAY_FLAG=flag))
    names = os.listxattr(p)
    if not os.path.exists(flag):
        emit(False, "W42 stray attribute after the copy: the hook never fired (precondition not reached) (%s)" % out)
    else:
        emit(out == "WROTE" and ino_of(p) == ino and "user.stray" not in names and os.listdir(d) == ["doc.md"]
             and b"**Revision:** 1" in rb(p),
             "W42 temp file unequal after a complete copy (stray xattr set by the test hook): in-place fallback,"
             " same inode, no stray attribute, no temp file (%s, same inode %s, xattrs %s, %s)"
             % (out, ino_of(p) == ino, names, sorted(os.listdir(d))))

# W21 in-place path (hard-linked document) restores the old bytes when the write fails.
d, p = fresh(BIG)
os.link(p, os.path.join(d, "second.md"))
out = child(p, limit=len(BIG) + 10)
emit(out.startswith("OSERROR") and rb(p) == BIG and sorted(os.listdir(d)) == ["doc.md", "second.md"],
     "W21 in-place write failure: OSError, old bytes restored, no temp file (%s)" % out)

# W22 the frontmatter rule is unchanged by the snapshot read: CR LF frontmatter boundary is pi's.
d, p = fresh(CRLF)
s = read_doc(p)
emit(s.text == CRLF.decode().replace("\r\n", "\n") and s.raw == CRLF, "W22 read_doc: raw bytes kept, text read with universal newlines")

# W23/W24 fsync: strace counts fsync calls of one write (control needle: a plain os.fsync is seen).
if shutil.which("strace") is None:
    skip("W23/W24 fsync: strace not installed")
else:
    tr = os.path.join(work, "strace.ctl")
    ctl = subprocess.run(["strace", "-f", "-qq", "-e", "trace=fsync,fdatasync", "-o", tr, sys.executable, "-c",
                          "import os; fd = os.open('.', os.O_RDONLY); os.fsync(fd)"], capture_output=True)
    seen = open(tr).read().count("fsync(") if os.path.exists(tr) else 0
    if ctl.returncode != 0 or seen < 1:
        skip("W23/W24 fsync: strace cannot trace here (control needle not seen, rc=%d)" % ctl.returncode)
    else:
        for tag, linked in (("W23 replace path", False), ("W24 in-place path", True)):
            d, p = fresh(BIG)
            if linked:
                os.link(p, os.path.join(d, "second.md"))
            tr = os.path.join(d, "..", os.path.basename(d) + ".strace")
            subprocess.run(["strace", "-f", "-qq", "-e", "trace=fsync,fdatasync", "-o", tr, sys.executable, "-c",
                            CHILD, tooldir, p, "0"], capture_output=True)
            calls = open(tr).read().count("sync(") if os.path.exists(tr) else 0
            want = 1 if linked else 2
            emit(calls >= want, "%s: %d fsync call(s), want >= %d (file%s)" % (tag, calls, want, "" if linked else " and directory"))
PY

# A library battery that stops early (a traceback) would drop every later check silently, so its
# exit status is a check of its own: WEND.
lib_run() {
    local rc
    python3 "$SANDBOX/lib.py" "$1" "$SANDBOX/lib.$RANDOM.$RANDOM" "$SANDBOX/hook"; rc=$?
    if [[ $rc -eq 0 ]]; then echo "PASS  WEND library battery ran to its end"
    else echo "FAIL  WEND library battery stopped early (exit $rc): the checks after the last line above did not run"; fi
}

# ---- tool battery ---------------------------------------------------------------------------
cat > "$SANDBOX/mk.py" <<'PY'
import os, sys
d, kind = sys.argv[1], sys.argv[2]
AB = "\n## A\n\nx\n\n## B\n\ny\n"


def w(name, data, mode=0o640):
    p = os.path.join(d, name)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as fh:
        fh.write(data if isinstance(data, bytes) else data.encode())
    os.chmod(p, mode)


if kind == "bf":
    w("crlf.md", ("---\nname: c\ndescription: d\n---\n# Crlf doc\n" + AB).replace("\n", "\r\n"))
    w("hl.md", "# Hl doc\n" + AB)
    w("xa.md", "# Xa doc\n" + AB)
elif kind == "sc":
    w("docs/crlf.md", ("---\nname: c\ndescription: d\n---\n# Crlf doc\n\nbody\n").replace("\n", "\r\n"))
    w("docs/bad.md", b"---\nname: caf\xe9\n---\n# Bad doc\n\nbody \xff\n")
    w("docs/hl.md", "# Hl doc\n\nbody\n")
    w("docs/xa.md", "# Xa doc\n\nbody\n")
elif kind == "bu":
    w("crlf.md", "---\r\nname: c\r\n---\r\n# Crlf doc\r\n\r\n**Revision:** 3\r\n**Last modified:** 2020-01-01T00:00:00Z\r\n\r\nbody\r\n")
    w("hl.md", "# Hl doc\n\n**Revision:** 3\n**Last modified:** 2020-01-01T00:00:00Z\n\nbody\n")
    w("xa.md", "# Xa doc\n\n**Revision:** 3\n**Last modified:** 2020-01-01T00:00:00Z\n\nbody\n")
PY

# props DIR FILE...: prints "ino nlink mode gid xattr acl" per file (a fingerprint of what must be kept).
cat > "$SANDBOX/props.py" <<'PY'
import os, stat, subprocess, sys
for p in sys.argv[1:]:
    st = os.stat(p)
    try:
        xa = os.getxattr(p, "user.fmw").decode()
    except OSError:
        xa = "-"
    acl = subprocess.run(["getfacl", "-n", "-p", "--omit-header", p], capture_output=True, text=True).stdout.replace("\n", ";") if os.path.exists("/usr/bin/getfacl") or os.path.exists("/bin/getfacl") else "-"
    # The inode is part of the fingerprint only for a hard-linked file: a file with one link may
    # be replaced (new inode) as long as everything else is kept.
    print(os.path.basename(p), st.st_ino if st.st_nlink > 1 else "-", st.st_nlink, oct(stat.S_IMODE(st.st_mode)), st.st_gid, xa, acl)
PY

setup_attrs() { # setup_attrs HL_FILE XA_FILE: a hard link outside the tree, an xattr + ACL, another group
    local hl="$1" xa="$2" g
    ln -- "$hl" "$SANDBOX/outside.$RANDOM.$RANDOM.md" 2>/dev/null
    python3 -c 'import os,sys; os.setxattr(sys.argv[1], "user.fmw", b"keep")' "$xa" 2>/dev/null
    command -v setfacl >/dev/null 2>&1 && setfacl -m "u:$(id -u):r--" "$xa" 2>/dev/null
    for g in $(id -G); do
        if [[ "$g" != "$(stat -c %g "$xa")" ]]; then chgrp "$g" "$xa" 2>/dev/null; break; fi
    done
}

lf_only_lines() { python3 -c 'import sys; b=open(sys.argv[1],"rb").read(); print(b.count(b"\n")-b.count(b"\r\n"))' "$1"; }

tool_run() {
    local dir="$1" d out rc before after f
    # ---- T1 backfill ----
    d="$SANDBOX/bf.$RANDOM.$RANDOM"; mkdir -p "$d" && ( cd "$d" && git init -q . ) || return 1
    python3 "$SANDBOX/mk.py" "$d" bf
    ( cd "$d" && git add -A && git "${GIT_ID[@]}" commit -qm f ) >/dev/null 2>&1
    setup_attrs "$d/hl.md" "$d/xa.md"
    cp -p -- "$d/crlf.md" "$SANDBOX/crlf.orig.$$"
    before="$(python3 "$SANDBOX/props.py" "$d/hl.md" "$d/xa.md")"
    out="$(python3 "$dir/backfill_md_metadata.py" --root "$d" --apply --quiet 2>&1)"; rc=$?
    after="$(python3 "$SANDBOX/props.py" "$d/hl.md" "$d/xa.md")"
    if [[ $rc -eq 0 ]] && grep -q '| Field | Value |' "$d/crlf.md" && [[ "$(lf_only_lines "$d/crlf.md")" == 0 ]] \
       && cmp -s <(head -c 40 "$SANDBOX/crlf.orig.$$") <(head -c 40 "$d/crlf.md"); then
        echo "PASS  T1a backfill --apply on a CR LF document: table added, frontmatter bytes kept, no bare LF line end"
    else echo "FAIL  T1a backfill CR LF document: rc=$rc, bare-LF lines=$(lf_only_lines "$d/crlf.md") ($out)"; fi
    if [[ "$before" == "$after" ]] && grep -q '| Field | Value |' "$d/hl.md" "$d/xa.md"; then
        echo "PASS  T1b backfill --apply keeps inode, link count, mode, group, xattr and ACL"
    else echo "FAIL  T1b backfill lost a file property: before [$before] after [$after]"; fi
    # ---- T2 scaffold ----
    d="$SANDBOX/sc.$RANDOM.$RANDOM"; mkdir -p "$d" && ( cd "$d" && git init -q . ) || return 1
    python3 "$SANDBOX/mk.py" "$d" sc
    setup_attrs "$d/docs/hl.md" "$d/docs/xa.md"
    before="$(python3 "$SANDBOX/props.py" "$d/docs/hl.md" "$d/docs/xa.md")"
    out="$(python3 "$dir/doc_header_scaffold.py" --root "$d" --exemptions /nonexistent/none.tsv --apply --quiet --timestamp 2026-12-08T00:00:00Z 2>&1)"; rc=$?
    after="$(python3 "$SANDBOX/props.py" "$d/docs/hl.md" "$d/docs/xa.md")"
    if [[ $rc -eq 0 ]] && grep -q 'Revision:\*\* 1' "$d/docs/crlf.md" && [[ "$(lf_only_lines "$d/docs/crlf.md")" == 0 ]]; then
        echo "PASS  T2a scaffold --apply on a CR LF document: header added, no bare LF line end"
    else echo "FAIL  T2a scaffold CR LF document: rc=$rc, bare-LF lines=$(lf_only_lines "$d/docs/crlf.md") ($out)"; fi
    if python3 -c 'import sys; b=open(sys.argv[1],"rb").read(); sys.exit(0 if b"caf\xe9\n" in b and b"body \xff\n" in b and b"\xef\xbf\xbd" not in b and b"Revision:** 1" in b else 1)' "$d/docs/bad.md"; then
        echo "PASS  T2b scaffold --apply keeps invalid UTF-8 bytes (0xE9 in frontmatter, 0xFF in body), no U+FFFD"
    else echo "FAIL  T2b scaffold changed invalid UTF-8 bytes or added no header (rc=$rc)"; fi
    if [[ "$before" == "$after" ]] && grep -q 'Revision:\*\* 1' "$d/docs/hl.md" "$d/docs/xa.md"; then
        echo "PASS  T2c scaffold --apply keeps inode, link count, mode, group, xattr and ACL"
    else echo "FAIL  T2c scaffold lost a file property: before [$before] after [$after]"; fi
    # ---- T3 bump ----
    d="$SANDBOX/bu.$RANDOM.$RANDOM"; mkdir -p "$d"
    python3 "$SANDBOX/mk.py" "$d" bu
    setup_attrs "$d/hl.md" "$d/xa.md"
    chmod 0640 "$d/hl.md"
    before="$(python3 "$SANDBOX/props.py" "$d/hl.md" "$d/xa.md")"
    out="$(bash "$dir/doc_revision_bump.sh" --force "$d/crlf.md" "$d/hl.md" "$d/xa.md" 2>&1)"; rc=$?
    after="$(python3 "$SANDBOX/props.py" "$d/hl.md" "$d/xa.md")"
    if [[ $rc -eq 0 && "$before" == "$after" ]] && grep -q 'Revision:\*\* 4' "$d/hl.md" "$d/xa.md"; then
        echo "PASS  T3a bump keeps inode, link count, mode 0640, group, xattr and ACL"
    else echo "FAIL  T3a bump lost a file property: rc=$rc before [$before] after [$after] ($out)"; fi
    if grep -q 'Revision:\*\* 4' "$d/crlf.md" && [[ "$(lf_only_lines "$d/crlf.md")" == 0 ]]; then
        echo "PASS  T3b bump on a CR LF document: bumped, no bare LF line end"
    else echo "FAIL  T3b bump CR LF document (rc=$rc)"; fi
    # ---- T4 (reviewer N7) indented ToC heading inside frontmatter ----
    d="$SANDBOX/n7.$RANDOM.$RANDOM"; mkdir -p "$d/docs" && ( cd "$d" && git init -q . ) || return 1
    printf -- '---\nname: c\ndescription: |\n  ## Table of contents\n---\n# T doc\n\n## A\n\nx\n' > "$d/toc.md"
    cp -- "$d/toc.md" "$d/docs/toc.md"; cp -- "$d/toc.md" "$SANDBOX/toc.orig.$$"
    ( cd "$d" && git add toc.md && git "${GIT_ID[@]}" commit -qm f ) >/dev/null 2>&1
    out="$(python3 "$dir/backfill_md_metadata.py" --root "$d" --apply --quiet 2>&1)"; rc=$?
    if [[ $rc -eq 3 ]] && cmp -s "$SANDBOX/toc.orig.$$" "$d/toc.md"; then
        echo "PASS  T4a backfill: an indented ToC heading inside frontmatter is corrupt (exit 3, unchanged)"
    else echo "FAIL  T4a backfill indented ToC in frontmatter: rc=$rc (want 3, file unchanged)"; fi
    out="$(python3 "$dir/doc_header_scaffold.py" --root "$d" --exemptions /nonexistent/none.tsv --apply --quiet --timestamp 2026-12-08T00:00:00Z 2>&1)"; rc=$?
    if [[ $rc -eq 3 ]] && cmp -s "$SANDBOX/toc.orig.$$" "$d/docs/toc.md"; then
        echo "PASS  T4b scaffold: an indented ToC heading inside frontmatter is corrupt (exit 3, unchanged)"
    else echo "FAIL  T4b scaffold indented ToC in frontmatter: rc=$rc (want 3, file unchanged)"; fi
    # ---- T5 (reviewer N14) corrupt beats write error in backfill's exit code ----
    d="$SANDBOX/n14.$RANDOM.$RANDOM"; mkdir -p "$d" && ( cd "$d" && git init -q . ) || return 1
    printf -- '---\nname: z\n| Field | Value |\n---\n# Z doc\n\n## A\n\nx\n' > "$d/z.md"
    printf -- '# Ro doc\n\n## A\n\nx\n' > "$d/ro.md"
    ( cd "$d" && git add -A && git "${GIT_ID[@]}" commit -qm f ) >/dev/null 2>&1
    chmod 0444 "$d/ro.md"
    if [[ -w "$d/ro.md" ]]; then echo "SKIP  T5 exit precedence: a 0444 file is writable for this user"
    else
        out="$(python3 "$dir/backfill_md_metadata.py" --root "$d" --apply --quiet 2>&1)"; rc=$?
        if [[ $rc -eq 3 ]] && grep -q '^ERROR-WRITE ro\.md' <<<"$out"; then
            echo "PASS  T5 backfill with a corrupt file and a write error exits 3 (corrupt wins) and names the write error"
        else echo "FAIL  T5 backfill exit precedence: rc=$rc (want 3) ($out)"; fi
    fi
    # ---- T6 (reviewer N15/N16) an OSError write failure is reported, not a traceback ----
    d="$SANDBOX/n15.$RANDOM.$RANDOM"; mkdir -p "$d/docs" && ( cd "$d" && git init -q . ) || return 1
    python3 -c 'import sys; open(sys.argv[1],"w").write("# Big doc\n\n## A\n\n" + "x" * 3000 + "\n")' "$d/big.md"
    cp -- "$d/big.md" "$d/docs/big.md"; cp -- "$d/big.md" "$SANDBOX/big.orig.$$"
    ( cd "$d" && git add big.md && git "${GIT_ID[@]}" commit -qm f ) >/dev/null 2>&1
    out="$( (ulimit -f 1; python3 "$dir/backfill_md_metadata.py" --root "$d" --apply 2>&1) )"; rc=$?
    if [[ $rc -eq 1 && "$out" != *Traceback* ]] && grep -q '^ERROR-WRITE big\.md' <<<"$out" && grep -q '^files changed:' <<<"$out" \
       && cmp -s "$SANDBOX/big.orig.$$" "$d/big.md" && [[ -z "$(ls -A "$d" | grep -v -e '^big\.md$' -e '^docs$' -e '^\.git$')" ]]; then
        echo "PASS  T6a backfill: a write failure (EFBIG) gives ERROR-WRITE, the summary, exit 1, no traceback, no temp file"
    else echo "FAIL  T6a backfill write failure: rc=$rc ($(head -c 300 <<<"$out"))"; fi
    out="$( (ulimit -f 1; python3 "$dir/doc_header_scaffold.py" --root "$d" --exemptions /nonexistent/none.tsv --apply --timestamp 2026-12-08T00:00:00Z 2>&1) )"; rc=$?
    if [[ $rc -eq 1 && "$out" != *Traceback* ]] && grep -q 'ERROR-WRITE' <<<"$out" \
       && cmp -s "$SANDBOX/big.orig.$$" "$d/docs/big.md" && [[ "$(ls -A "$d/docs")" == "big.md" ]]; then
        echo "PASS  T6b scaffold: a write failure (EFBIG) gives ERROR-WRITE, exit 1, no traceback, no temp file"
    else echo "FAIL  T6b scaffold write failure: rc=$rc ($(head -c 300 <<<"$out"))"; fi
    # ---- T7 a concurrent edit during a real tool run is kept, not reverted ----
    d="$SANDBOX/cc.$RANDOM.$RANDOM"; mkdir -p "$d/docs" && ( cd "$d" && git init -q . ) || return 1
    printf -- '# Cc doc\n\n## A\n\nx\n' > "$d/cc.md"; cp -- "$d/cc.md" "$d/docs/cc.md"
    ( cd "$d" && git add cc.md && git "${GIT_ID[@]}" commit -qm f ) >/dev/null 2>&1
    local flag="$SANDBOX/flag.$RANDOM.$RANDOM"
    out="$(PYTHONPATH="$SANDBOX/hook" FMW_HOOK_PATH="$(readlink -f "$d/cc.md")" FMW_HOOK_NTH=2 FMW_HOOK_FLAG="$flag" \
           python3 "$dir/backfill_md_metadata.py" --root "$d" --apply --quiet 2>&1)"; rc=$?
    if [[ ! -e "$flag" ]]; then echo "FAIL  T7a backfill concurrent edit: the hook never fired (no second open of the document: precondition not reached)"
    elif [[ $rc -eq 1 ]] && tail -n 1 "$d/cc.md" | grep -qx 'concurrent edit' && ! grep -q '| Field | Value |' "$d/cc.md"; then
        echo "PASS  T7a backfill: an edit made after its read is kept (ERROR-WRITE, exit 1), not reverted"
    else echo "FAIL  T7a backfill reverted or mangled a concurrent edit: rc=$rc ($out)"; fi
    flag="$SANDBOX/flag.$RANDOM.$RANDOM"
    out="$(PYTHONPATH="$SANDBOX/hook" FMW_HOOK_PATH="$(readlink -f "$d/docs/cc.md")" FMW_HOOK_NTH=2 FMW_HOOK_FLAG="$flag" \
           python3 "$dir/doc_header_scaffold.py" --root "$d" --exemptions /nonexistent/none.tsv --apply --quiet --timestamp 2026-12-08T00:00:00Z 2>&1)"; rc=$?
    if [[ ! -e "$flag" ]]; then echo "FAIL  T7b scaffold concurrent edit: the hook never fired (precondition not reached)"
    elif [[ $rc -eq 1 ]] && tail -n 1 "$d/docs/cc.md" | grep -qx 'concurrent edit' && ! grep -q 'Revision:' "$d/docs/cc.md"; then
        echo "PASS  T7b scaffold: an edit made after its read is kept (exit 1), not reverted"
    else echo "FAIL  T7b scaffold reverted or mangled a concurrent edit: rc=$rc ($out)"; fi
    printf -- '# Cb doc\n\n**Revision:** 3\n**Last modified:** 2020-01-01T00:00:00Z\n\nbody\n' > "$d/cb.md"
    flag="$SANDBOX/flag.$RANDOM.$RANDOM"
    out="$(PYTHONPATH="$SANDBOX/hook" FMW_HOOK_PATH="$(readlink -f "$d/cb.md")" FMW_HOOK_NTH=1 FMW_HOOK_FLAG="$flag" \
           bash "$dir/doc_revision_bump.sh" --force "$d/cb.md" 2>&1)"; rc=$?
    if [[ ! -e "$flag" ]]; then echo "FAIL  T7c bump concurrent edit: the hook never fired (the write is not done by pi_frontmatter.py --commit: precondition not reached)"
    elif [[ $rc -eq 1 ]] && tail -n 1 "$d/cb.md" | grep -qx 'concurrent edit' && grep -q 'Revision:\*\* 3' "$d/cb.md"; then
        echo "PASS  T7c bump: an edit made after its snapshot is kept (ERROR, exit 1), not reverted"
    else echo "FAIL  T7c bump reverted or mangled a concurrent edit: rc=$rc ($out)"; fi
    # ---- T9 backfill leaves a document that is not valid UTF-8 alone (skip-unreadable) ----
    d="$SANDBOX/bf9.$RANDOM.$RANDOM"; mkdir -p "$d" && ( cd "$d" && git init -q . ) || return 1
    printf '# Bad doc\n\n## A\n\nx \377\n' > "$d/bad.md"; cp -- "$d/bad.md" "$SANDBOX/bad9.orig.$$"
    ( cd "$d" && git add bad.md && git "${GIT_ID[@]}" commit -qm f ) >/dev/null 2>&1
    out="$(python3 "$dir/backfill_md_metadata.py" --root "$d" --apply 2>&1)"; rc=$?
    if [[ $rc -eq 0 ]] && cmp -s "$SANDBOX/bad9.orig.$$" "$d/bad.md" && grep -q 'skip-unreadable' <<<"$out"; then
        echo "PASS  T9 backfill: a document that is not valid UTF-8 is skip-unreadable and unchanged"
    else echo "FAIL  T9 backfill on a document that is not valid UTF-8: rc=$rc ($(head -c 200 <<<"$out"))"; fi
    # ---- T8 bump: a write failure leaves the document and no temp file ----
    d="$SANDBOX/bf8.$RANDOM.$RANDOM"; mkdir -p "$d"
    python3 -c 'import sys; open(sys.argv[1],"w").write("# B doc\n\n**Revision:** 3\n**Last modified:** 2020-01-01T00:00:00Z\n\n" + "x" * 5000 + "\n")' "$d/b.md"
    cp -- "$d/b.md" "$SANDBOX/b8.orig.$$"
    out="$( (ulimit -f 1; bash "$dir/doc_revision_bump.sh" --force "$d/b.md" 2>&1) )"; rc=$?
    if [[ $rc -eq 1 ]] && cmp -s "$SANDBOX/b8.orig.$$" "$d/b.md" && [[ "$(ls -A "$d")" == "b.md" ]] && [[ "$out" != *Traceback* ]]; then
        echo "PASS  T8 bump: a write failure (EFBIG) leaves the document unchanged, no temp file, exit 1"
    else echo "FAIL  T8 bump write failure: rc=$rc, dir [$(ls -A "$d" | tr '\n' ' ')] ($(head -c 300 <<<"$out"))"; fi
    # ---- T10 (review F-S1) a directory default ACL naming another user adds nothing to the document ----
    if command -v setfacl >/dev/null 2>&1 && command -v getfacl >/dev/null 2>&1; then
        d="$SANDBOX/t10.$RANDOM.$RANDOM"; mkdir -p "$d/docs" && ( cd "$d" && git init -q . ) || return 1
        printf -- '# Sc doc\n\nbody\n' > "$d/docs/sc.md"
        printf -- '# Bu doc\n\n**Revision:** 3\n**Last modified:** 2020-01-01T00:00:00Z\n\nbody\n' > "$d/docs/bu.md"
        chmod 0640 "$d/docs/sc.md" "$d/docs/bu.md"
        if ! setfacl -d -m u:65534:rwx "$d/docs" 2>/dev/null; then
            echo "SKIP  T10 directory default ACL: setfacl -d refused on this file system"
        else
            : > "$d/docs/.needle"
            if ! getfacl -n -p --omit-header "$d/docs/.needle" 2>/dev/null | grep -q '^user:65534:'; then
                echo "FAIL  T10 directory default ACL: precondition not reached (a new file did not inherit the entry)"
            else
                rm -f -- "$d/docs/.needle"
                local acl_sc acl_bu
                acl_sc="$(getfacl -n -p --omit-header "$d/docs/sc.md")"; acl_bu="$(getfacl -n -p --omit-header "$d/docs/bu.md")"
                out="$(bash "$dir/doc_revision_bump.sh" --force "$d/docs/bu.md" 2>&1)"; rc=$?
                if [[ $rc -eq 0 ]] && grep -q 'Revision:\*\* 4' "$d/docs/bu.md" && [[ "$(getfacl -n -p --omit-header "$d/docs/bu.md")" == "$acl_bu" ]]; then
                    echo "PASS  T10b bump in a directory with a default ACL: the document's ACL is unchanged"
                else echo "FAIL  T10b bump in a default-ACL directory: rc=$rc, ACL now [$(getfacl -n -p --omit-header "$d/docs/bu.md" | tr '\n' ';')] ($out)"; fi
                out="$(python3 "$dir/doc_header_scaffold.py" --root "$d" --exemptions /nonexistent/none.tsv --apply --quiet --timestamp 2026-12-08T00:00:00Z 2>&1)"; rc=$?
                if [[ $rc -eq 0 ]] && grep -q 'Revision:\*\* 1' "$d/docs/sc.md" && [[ "$(getfacl -n -p --omit-header "$d/docs/sc.md")" == "$acl_sc" ]]; then
                    echo "PASS  T10a scaffold --apply in a directory with a default ACL: the document's ACL is unchanged"
                else echo "FAIL  T10a scaffold in a default-ACL directory: rc=$rc, ACL now [$(getfacl -n -p --omit-header "$d/docs/sc.md" | tr '\n' ';')] ($out)"; fi
            fi
        fi
    else
        echo "SKIP  T10 directory default ACL: setfacl/getfacl not installed"
    fi
    # ---- T11 (review RV12) the bump run through a symlink in another directory finds its writer ----
    d="$SANDBOX/t11.$RANDOM.$RANDOM"; mkdir -p "$d/bin"
    ln -s -- "$dir/doc_revision_bump.sh" "$d/bin/doc_revision_bump.sh"
    printf -- '# Ln doc\n\n**Revision:** 3\n**Last modified:** 2020-01-01T00:00:00Z\n\nbody\n' > "$d/ln.md"
    out="$(bash "$d/bin/doc_revision_bump.sh" --force "$d/ln.md" 2>&1)"; rc=$?
    if [[ ! -e "$d/bin/pi_frontmatter.py" && $rc -eq 0 ]] && grep -q 'Revision:\*\* 4' "$d/ln.md"; then
        echo "PASS  T11 bump invoked through a symlink in another directory: the writer is found by the real path, document bumped"
    else echo "FAIL  T11 bump through a symlink: rc=$rc ($(head -c 300 <<<"$out"))"; fi
}

run_all() { lib_run "$1"; tool_run "$1"; }

tally() { # tally PREFIX <<< output
    local line
    while IFS= read -r line; do
        case "$line" in
            "PASS  "*) ok "$1${line#PASS  }" ;;
            "FAIL  "*) bad "$1${line#FAIL  }" ;;
            "SKIP  "*) skip "$1${line#SKIP  }" ;;
        esac
    done
}

tally "" <<<"$(run_all "$TOOLDIR")"

# ---- paired mutations (§1.1) ------------------------------------------------------------------
mutate() { # mutate SRC OUT OLD NEW [all]
    python3 - "$@" <<'PY'
import sys
src, out, old, new = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
n = s.count(old)
if n == 0 or (n > 1 and len(sys.argv) <= 5):
    sys.stderr.write("MUTANT PATTERN COUNT %d (want exactly 1, or 'all'): %r\n" % (n, old)); sys.exit(3)
s = s.replace(old, new) if len(sys.argv) > 5 else s.replace(old, new, 1)
open(out, "w", encoding="utf-8").write(s)
PY
}
KILLED=0; SURVIVED=0; UNBUILT=0; RECORDED=0; EXPECT=""; EQUIV=""
copy_tools() { # copy_tools DIR: the four tools, as every mutant and the identity control get them
    local f
    mkdir -p "$1"
    for f in pi_frontmatter.py backfill_md_metadata.py doc_header_scaffold.py doc_revision_bump.sh; do cp -p -- "$TOOLDIR/$f" "$1/$f"; done
}
# expect IDS: the check ids (an ERE alternation, for example 'W35|W36') of which at least one
# MUST print FAIL for the NEXT kill_mutant to count as killed. A FAIL of any other check does not
# count: a mutant that breaks something unrelated has not been shown to be caught by the check
# written for it.
expect() { EXPECT="$1"; EQUIV=""; }
# equivalent REASON: the NEXT kill_mutant is recorded as an equivalent (or untestable here) mutant;
# it must NOT be killed (a kill means the recorded reason is wrong and is reported as FAIL).
equivalent() { EQUIV="$1"; EXPECT=""; }
kill_mutant() { # kill_mutant NAME FILE OLD NEW [all]   (preceded by expect IDS or equivalent REASON)
    local name="$1" file="$2" old="$3" new="$4" mode="${5:-}" md="$SANDBOX/mut.$RANDOM.$RANDOM" out want="$EXPECT" eqv="$EQUIV" ids hit
    EXPECT=""; EQUIV=""
    if [[ -z "$want" && -z "$eqv" ]]; then
        UNBUILT=$((UNBUILT+1)); bad "X mutant has no 'expect IDS' or 'equivalent REASON' line before it: $name"; return
    fi
    copy_tools "$md"
    if ! mutate "$TOOLDIR/$file" "$md/$file" "$old" "$new" $mode 2>"$SANDBOX/mut.err"; then
        UNBUILT=$((UNBUILT+1)); bad "X mutant could not be built: $name ($(cat "$SANDBOX/mut.err"))"; return
    fi
    out="$(run_all "$md" 2>&1)"
    ids="$(awk '$1=="FAIL"{print $2}' <<<"$out" | sort -u | tr '\n' ' ')"
    if [[ -n "$eqv" ]]; then
        if [[ -z "$ids" ]]; then RECORDED=$((RECORDED+1)); ok "X mutant recorded as equivalent, survives as stated: $name ($eqv)"
        else bad "X mutant recorded as equivalent was KILLED (failing: $ids): the recorded reason is wrong: $name"; fi
        return
    fi
    hit="$(awk -v re="^($want)\$" '$1=="FAIL" && $2 ~ re {print; exit}' <<<"$out")"
    if [[ -n "$hit" ]]; then KILLED=$((KILLED+1)); ok "X mutant killed: $name [by ${hit#FAIL  }]"
    elif [[ -n "$ids" ]]; then SURVIVED=$((SURVIVED+1)); bad "X mutant SURVIVED (expected FAIL of $want; failed only: $ids): $name"
    else SURVIVED=$((SURVIVED+1)); bad "X mutant SURVIVED (expected FAIL of $want; no check failed): $name"; fi
}

if [[ $MUTANTS -eq 1 ]]; then
    M=pi_frontmatter.py; B=backfill_md_metadata.py; SC=doc_header_scaffold.py; BU=doc_revision_bump.sh
    # Identity control (§1.1): an UNMUTATED copy, made exactly as each mutant's copy is, must pass
    # every battery and reach the end of the library battery (WEND). Without it a copy that breaks
    # on its own (a missing file, a path that only resolves in the repository) would make every
    # mutant look killed. Mutants are run only when this control passes.
    IDC="$SANDBOX/identity.$RANDOM.$RANDOM"; copy_tools "$IDC"
    idc_out="$(run_all "$IDC" 2>&1)"
    if grep -q '^FAIL' <<<"$idc_out" || ! grep -q '^PASS  WEND ' <<<"$idc_out"; then
        bad "X identity control: an unmutated copy fails the batteries; no mutant is counted ($(grep -m 3 '^FAIL' <<<"$idc_out" | tr '\n' ' '))"
    else
        ok "X identity control: an unmutated copy passes every battery (mutant kills count)"
        # shellcheck disable=SC1090
        source "$SCRIPT_DIR/test_pi_frontmatter_writer.mutants"
    fi
    printf 'mutants: killed %d  survived %d  unbuilt %d  recorded-equivalent %d\n' "$KILLED" "$SURVIVED" "$UNBUILT" "$RECORDED"
fi

printf '\npassed: %d  failed: %d  skipped: %d\n' "$PASS" "$FAIL" "$SKIP"
if [[ $FAIL -eq 0 ]]; then echo "RESULT: PASS"; exit 0; fi
echo "RESULT: FAIL"; exit 1
