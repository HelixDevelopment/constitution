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
#   Some checks use a condition made by the test, not by the kernel, and say so in their lines.
#   The same hook file (sitecustomize.py, each hook enabled only by its own variable) can, at a
#   named audit event inside the real module: raise OSError at the temp file's first call of an
#   event (FMW_FAULT_EVENT: W39, W43, W44 column F); set the attribute user.stray on the temp file
#   when the equality check reads the target's attribute list (FMW_STRAY_FLAG: W42); record the
#   temp file's mode and size at every event (FMW_WATCH_DIR: W47); append a line to the document
#   at the Nth event after the read (FMW_EDIT_NTH: W48); raise KeyboardInterrupt (FMW_RAISE_EVENT:
#   W49); kill the process with SIGKILL (FMW_KILL_EVENT: W51); chmod the document at the rename
#   (FMW_CHMOD_AT_RENAME: W52). Every one records that it fired; a check whose hook did not fire
#   is a FAIL (precondition not reached, §11.4.199). W53 is UNIT-CLASS (§11.4.289(C)(1)): it
#   replaces os functions inside the test process to give the writer inputs this user cannot make
#   (another user's file, a group the user is not in, file capabilities, a mode that cannot be
#   set back); it proves the writer's decision, not the kernel's behaviour.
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
#              be made equal (W39 a fault; W42 a stray attribute added after the copy), an inode
#              flag the temp file inherits from its directory and the target lacks is removed
#              (W41), temp file removed on failure, cross-file-system TMPDIR, in-place failure
#              restores the old bytes, the atomic replace of a single-link file, and the byte
#              writer's --commit command line.
#     W23..W24d the durability ORDER read from strace (control-needled): the temp file fsynced
#              before the rename and the directory after it (W23); the document fsynced after its
#              last ftruncate on the in-place path (W24), after a failed write's restore (W24b),
#              and after the mode is set back on success (W24c) and after a failed write (W24d).
#     W43      a copy error with a temp file that is already equal still means in place.
#     W44R/H/D/F/E every promised property (modes with special bits, group, xattr, ACL, user
#              inode flags) on every write path: replace, hard link, read-only directory, failed
#              metadata copy, failed write; what this user cannot make is SKIP with the reason.
#     W45/W46  the target's layout flags differ from the temp file's / are kept on the replace.
#     W47      the temp file is never more open than 0600 while it holds the new bytes.
#     W48/W48w/W48i/W48t a concurrent edit at each point of each path: refused before the last
#              comparison, lost after it (the stated windows, characterized).
#     W49/W49b a KeyboardInterrupt in the middle of each path.
#     W51/W52  the stated limits: SIGKILL leaves one 0600 temp file; a chmod at the rename is undone.
#     W53a..f  UNIT-CLASS: the in-place special-bit refusals and the mode restore's own check.
#     WEND     the library battery ran to its end (a traceback would drop later checks).
#     T1..T11  tools: the same properties through backfill --apply, scaffold --apply and the
#              bump, plus the reviewer's N7 (indented ToC in frontmatter), N14 (exit
#              precedence), N15/N16 (an OSError write failure is reported, not a traceback),
#              a concurrent edit during a real tool run, a directory default ACL (T10) and
#              the bump run through a symlink (T11).
#     X*       paired mutations (§1.1): an identity control (an unmutated copy) must pass every
#              battery first; then every mutant MUST be killed by a FAIL of the checks its row
#              names (`expect`), or is recorded with its reason (`equivalent`); a mutant whose
#              killers all printed SKIP here is reported UNTESTED (killer skipped), not killed.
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
#   bash, python3 (>= 3.8 for audit hooks), git, awk; optional: strace (W23, W24..W24d),
#   setfacl/getfacl (W17, W31, W43, T10), chattr/lsattr (W33, W40, W41, W44 flags, W45, W46), a
#   second group of the current user that chown accepts (W15, W32, the W40 group case, W44 group
#   rows; in a user namespace an unmapped group fails with EINVAL: SKIP), /dev/shm on another file
#   system (W20), ext4 (the extents flag: W45, W46). A missing optional tool gives SKIP with the
#   reason, never PASS; a mutant whose only killer printed SKIP is reported UNTESTED.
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
    case "$a" in --quiet) QUIET=1 ;; --no-mutants) MUTANTS=0 ;; --census-only) MUTANTS=2 ;;
        *) echo "usage: $0 [--quiet] [--no-mutants | --census-only]" >&2; exit 2 ;; esac
done
PASS=0; FAIL=0; SKIP=0
ok()   { PASS=$((PASS+1)); [[ $QUIET -eq 0 ]] && printf 'PASS  %s\n' "$1"; return 0; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; return 0; }
skip() { SKIP=$((SKIP+1)); printf 'SKIP  %s\n' "$1"; return 0; }
export PYTHONDONTWRITEBYTECODE=1
GIT_ID=(-c user.email=t@example.invalid -c user.name=t)

SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/fm-writer-test.XXXXXX")" || { echo "FATAL: no sandbox" >&2; exit 1; }
cleanup() {
    declare -F live_cleanup >/dev/null && live_cleanup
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

# The hooks below act on one file through its descriptor. Since round 4 the writer also changes
# the TARGET through a descriptor (the in-place path sets the mode back), so a hook that means
# "the temp file" checks what the descriptor points at (/proc/self/fd), never just "an int".
# _busy keeps a hook's own calls (which raise audit events too) from re-entering the hooks.
import signal, stat
_busy = [False]


def _fdpath(fd):
    try:
        return os.readlink("/proc/self/fd/%d" % fd)
    except OSError:
        return ""


def _is_temp_fd(arg):
    return isinstance(arg, int) and os.path.basename(_fdpath(arg)).startswith(".pi_frontmatter.")


def _mark(path, line="x"):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    os.write(fd, (line + "\n").encode())
    os.close(fd)


# Fault injection (W39, W43, the forced-fallback column of W44): at the first audit event
# FMW_FAULT_EVENT whose first argument is the TEMP file's descriptor, raise OSError(EPERM), so that
# call fails inside the real module. A `fmw.rearm` event (raised by the multi-file child between
# files) arms it again. Each firing appends the temp file's directory to FMW_FAULT_FLAG. The
# failure is made by the test, not by the kernel; the checks say so in their lines.
_fault = os.environ.get("FMW_FAULT_EVENT")
if _fault:
    import errno as _errno
    _fflag = os.environ["FMW_FAULT_FLAG"]
    _fstate = {"done": False}

    def _fhook(event, args):
        if _busy[0]:
            return
        if event == "fmw.rearm":
            _fstate["done"] = False
            return
        if event != _fault or _fstate["done"] or not args or not isinstance(args[0], int):
            return
        _busy[0] = True
        try:
            temp = _is_temp_fd(args[0])
            if temp:
                _fstate["done"] = True
                _mark(_fflag, os.path.dirname(_fdpath(args[0])))
        finally:
            _busy[0] = False
        if temp:
            raise OSError(_errno.EPERM, "fault injected by the test hook at " + event)

    sys.addaudithook(_fhook)

# Stray attribute (W42), placed by WHAT the code does, not by the order of the copy's calls (review
# round 3, R3M8): when the equality check reads the TARGET's attribute list through a descriptor,
# the hook sets user.stray on the temp file (found through /proc/self/fd) and records "set"; when
# the temp file's list is read after that, it records "seen". W42pre requires both: the comparison
# read the target and then a temp file that carried the stray attribute. Made by the test.
_stray = os.environ.get("FMW_STRAY_FLAG")
if _stray:
    _starget = os.environ["FMW_STRAY_PATH"]
    _sstate = {"set": False, "seen": False}

    def _shook(event, args):
        if _busy[0] or event != "os.listxattr" or not args or not isinstance(args[0], int):
            return
        _busy[0] = True
        try:
            path = _fdpath(args[0])
            if not _sstate["set"] and path == _starget:
                for name in os.listdir("/proc/self/fd"):
                    if _is_temp_fd(int(name)):
                        os.setxattr(int(name), "user.stray", b"x")
                        _sstate["set"] = True
                        _mark(_stray, "set")
                        break
            elif _sstate["set"] and not _sstate["seen"] and os.path.basename(path).startswith(".pi_frontmatter."):
                _sstate["seen"] = True
                _mark(_stray, "seen")
        finally:
            _busy[0] = False

    sys.addaudithook(_shook)

# Temp-file watcher (W47, W47b): at EVERY audit event, record the mode and size of each temp file
# in FMW_WATCH_DIR, so the check sees the temp file's mode at each step of the write (the mode
# while it holds the new bytes, not only the final mode). With FMW_WATCH_ACL_UID it also records
# the EFFECTIVE permission the temp file's access ACL gives that uid (its named-user entry AND the
# mask; "-" when the ACL has no such entry): mode bits alone cannot show a reader an ACL adds
# (review round 5, F3).
_wdir = os.environ.get("FMW_WATCH_DIR")
if _wdir:
    import struct as _struct
    _wlog = os.environ["FMW_WATCH_LOG"]
    _wuid = os.environ.get("FMW_WATCH_ACL_UID")

    def _eff(path):
        if _wuid is None:
            return "-"
        try:
            raw = os.getxattr(path, "system.posix_acl_access")
        except OSError:
            return "-"
        ents = [_struct.unpack_from("<HHI", raw, 4 + 8 * i) for i in range((len(raw) - 4) // 8)]
        mask = [pm for tag, pm, _i in ents if tag == 0x10]
        named = [pm for tag, pm, i in ents if tag == 0x02 and i == int(_wuid)]
        return "-" if not named else "%d" % (named[0] & (mask[0] if mask else 7))

    def _whook(event, args):
        if _busy[0]:
            return
        _busy[0] = True
        try:
            for name in os.listdir(_wdir):
                if name.startswith(".pi_frontmatter."):
                    path = os.path.join(_wdir, name)
                    try:
                        st = os.lstat(path)
                    except OSError:
                        continue
                    _mark(_wlog, "%s %o %d %s" % (event, stat.S_IMODE(st.st_mode), st.st_size, _eff(path)))
        except OSError:
            pass
        finally:
            _busy[0] = False

    sys.addaudithook(_whook)

# Edit sweep (W48): after the child raises `fmw.begin` (its read is done, the write starts), the
# Nth audit event appends a line to FMW_EDIT_PATH: a real concurrent edit at each point of the
# write in turn. FMW_EDIT_LOG gets the event's name and whether its first argument is an int.
_enth = os.environ.get("FMW_EDIT_NTH")
if _enth:
    _epath, _elog = os.environ["FMW_EDIT_PATH"], os.environ["FMW_EDIT_LOG"]
    _estate = {"on": False, "n": 0, "done": False}

    def _ehook(event, args):
        if _busy[0] or _estate["done"]:
            return
        if event == "fmw.begin":
            _estate["on"] = True
            return
        if not _estate["on"]:
            return
        _estate["n"] += 1
        if _estate["n"] != int(_enth):
            return
        _busy[0] = True
        try:
            _estate["done"] = True
            fd = os.open(_epath, os.O_WRONLY | os.O_APPEND)
            os.write(fd, b"concurrent edit\n")
            os.close(fd)
            _mark(_elog, event)
        finally:
            _busy[0] = False

    sys.addaudithook(_ehook)

# KeyboardInterrupt (W49): raised by the hook at the first audit event FMW_RAISE_EVENT, inside the
# real write, so the restore / clean-up for a BaseException that is not an Exception is exercised.
_rev = os.environ.get("FMW_RAISE_EVENT")
if _rev:
    _rflag = os.environ["FMW_RAISE_FLAG"]
    _rstate = {"done": False}

    def _rhook(event, args):
        if _busy[0] or _rstate["done"] or event != _rev:
            return
        _rstate["done"] = True
        _busy[0] = True
        try:
            _mark(_rflag)
        finally:
            _busy[0] = False
        raise KeyboardInterrupt("raised by the test hook at " + event)

    sys.addaudithook(_rhook)

# SIGKILL (W51): the process kills itself at the first audit event FMW_KILL_EVENT whose first
# argument is the temp file's descriptor (no clean-up code can run: what a crash leaves behind).
_kev = os.environ.get("FMW_KILL_EVENT")
if _kev:
    _kflag = os.environ["FMW_KILL_FLAG"]

    def _khook(event, args):
        if _busy[0] or event != _kev or not args or not _is_temp_fd(args[0]):
            return
        _busy[0] = True
        _mark(_kflag)
        os.kill(os.getpid(), signal.SIGKILL)

    sys.addaudithook(_khook)

# A concurrent chmod of the target (W52, W54): at the first audit event FMW_CHMOD_EVENT (default
# `os.rename`, just before the rename) the hook sets the mode of the document FMW_CHMOD_AT_RENAME
# to FMW_CHMOD_TO (octal, default 600). W54 uses `os.truncate`: inside the in-place write, after
# the new bytes are written and before the writer sets back a special bit.
_cat = os.environ.get("FMW_CHMOD_AT_RENAME")
if _cat:
    _cflag = os.environ["FMW_CHMOD_FLAG"]
    _cev = os.environ.get("FMW_CHMOD_EVENT", "os.rename")
    _cto = int(os.environ.get("FMW_CHMOD_TO", "600"), 8)
    _cstate = {"done": False}

    def _chook(event, args):
        if _busy[0] or _cstate["done"] or event != _cev:
            return
        _cstate["done"] = True
        _busy[0] = True
        try:
            os.chmod(_cat, _cto)
            _mark(_cflag)
        finally:
            _busy[0] = False

    sys.addaudithook(_chook)
PY

# ---- library battery ----------------------------------------------------------------------
cat > "$SANDBOX/lib.py" <<'PY'
import errno, importlib.util, os, shutil, stat, struct, subprocess, sys, tempfile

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
emit(r is not None and r.startswith("GuardError") and rb(p) == other and os.listdir(d) == ["doc.md"],
     "W8 a concurrent edit after the read is refused and kept, not reverted, no temp file left (%s, %s)"
     % (r, sorted(os.listdir(d))))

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
    left = sorted(os.listdir(d))
    emit(len(other) == len(FM) and other != FM and r is not None and r.startswith("GuardError") and rb(p) == other
         and left == (["doc.md", "second.md"] if linked else ["doc.md"]),
         "%s: a same-length concurrent edit is refused and kept, no temp file left (%s, %s)" % (tag, r, left))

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
sys.audit("fmw.begin")  # the read is done: the edit-sweep hook (W48) counts events from here
try:
    pf.write_guarded(p, s, s.text.replace("# T\n", "# T\n" + "**Revision:** 1\n" * 50, 1))
    print("WROTE")
except pf.GuardError as exc:
    print("GUARD", exc)
except OSError as exc:
    print("OSERROR", exc.errno)
except KeyboardInterrupt:
    print("KBINT")
'''


# Several documents in ONE process (the W44 F and E columns): each is read first, then each is
# written in turn; a `fmw.rearm` audit event before each write arms the fault hook again.
MULTI = r'''
import importlib.util, os, resource, sys
tooldir, limit, paths = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("pi_frontmatter", os.path.join(tooldir, "pi_frontmatter.py"))
pf = importlib.util.module_from_spec(spec); spec.loader.exec_module(pf)
snaps = [pf.read_doc(p) for p in paths]
if limit:
    resource.setrlimit(resource.RLIMIT_FSIZE, (limit, limit))
for p, s in zip(paths, snaps):
    sys.audit("fmw.rearm")
    try:
        pf.write_guarded(p, s, s.text.replace("# T\n", "# T\n" + "**Revision:** 1\n" * 50, 1))
        r = "WROTE"
    except pf.GuardError as exc:
        r = "GUARD %s" % exc
    except OSError as exc:
        r = "OSERROR %d" % exc.errno
    print("%s\t%s" % (p, r))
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
# unequal: the test hook sets user.stray on the temp file when the equality check reads the
# TARGET's attribute list (see the header; made by the test, not by the kernel). Only the equality
# check can see it, so the writer must fall back to the in-place write: same inode, the target has
# no user.stray, no temp file. W42pre (§11.4.199, review round 3, R3M8): the hook's marks prove
# that the comparison read the target and THEN a temp file carrying the stray attribute; the hook
# keys on what the code reads, not on the order of the copy's calls, so a reordered copy (R3M8)
# meets the same condition.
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
    out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_STRAY_FLAG=flag, FMW_STRAY_PATH=os.path.realpath(p)))
    names = os.listxattr(p)
    marks = open(flag).read().split() if os.path.exists(flag) else []
    pre = marks == ["set", "seen"]
    emit(pre, "W42pre the equality check read the target's attribute list, then a temp file carrying the stray"
              " attribute (hook marks %s)" % marks)
    if not pre:
        emit(False, "W42 stray attribute after the copy: precondition not reached (see W42pre) (%s)" % out)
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

# W23/W24 durability order, read from the system calls (strace -y names the file behind every
# descriptor), not from a count (review round 3, R3M2, R3M3): a count stays the same when an fsync
# moves to the wrong file or the wrong point. Control needle: strace shows the path of a file a
# probe fsyncs, so "<path>" in a line can be relied on.
TRACED = "fsync,fdatasync,ftruncate,fchmod,flistxattr,rename,renameat,renameat2"


def trace_calls(path, limit="0", env=None):
    """The successful traced calls of one child write: (name, path of the first descriptor, line)."""
    tr = os.path.dirname(path) + ".strace"
    subprocess.run(["strace", "-f", "-y", "-qq", "-e", "trace=" + TRACED, "-o", tr, sys.executable, "-c", CHILD,
                    tooldir, path, limit], capture_output=True, env=env)
    calls = []
    for line in (open(tr).read().splitlines() if os.path.exists(tr) else []):
        body = line.split(None, 1)[1] if line[:1].isdigit() else line
        name = body.split("(", 1)[0]
        if " = " not in body or body.rsplit(" = ", 1)[1].split()[0].startswith("-"):
            continue  # a failed call
        arg = body.split("(", 1)[1]
        fpath = arg.split("<", 1)[1].split(">", 1)[0] if "<" in arg.split(",", 1)[0] else ""
        calls.append((name, fpath, body))
    return calls


def order_of(calls):
    return " ".join("%s(%s)" % (c[0], os.path.basename(c[1]) or "-") for c in calls)


if shutil.which("strace") is None:
    skip("W23 fsync order: strace not installed")
    skip("W24 fsync order: strace not installed")
    for _t in ("W23b", "W23c", "W24b", "W24c", "W24d"):
        skip("%s fsync order: strace not installed" % _t)
else:
    ctl_d, ctl_p = fresh(BIG)
    tr = os.path.join(work, "strace.ctl")
    ctl = subprocess.run(["strace", "-f", "-y", "-qq", "-e", "trace=fsync", "-o", tr, sys.executable, "-c",
                          "import os, sys; fd = os.open(sys.argv[1], os.O_RDONLY); os.fsync(fd)", ctl_p], capture_output=True)
    seen = open(tr).read() if os.path.exists(tr) else ""
    if ctl.returncode != 0 or ("<%s>" % os.path.realpath(ctl_p)) not in seen:
        skip("W23 fsync order: strace cannot name the traced file here (control needle not seen, rc=%d)" % ctl.returncode)
        for _t in ("W23b", "W23c", "W24", "W24b", "W24c", "W24d"):
            skip("%s fsync order: strace cannot name the traced file here (control needle not seen)" % _t)
    else:
        # W23 replace path: the temp file is fsynced BEFORE the rename, the directory AFTER it.
        d, p = fresh(BIG)
        calls = trace_calls(p)
        ren = [i for i, c in enumerate(calls) if c[0].startswith("rename") and ".pi_frontmatter." in c[2]]
        rd = os.path.realpath(d)
        tmp_before = ren and any(c[0] == "fsync" and os.path.basename(c[1]).startswith(".pi_frontmatter.")
                                 for c in calls[:ren[0]])
        dir_after = ren and any(c[0] == "fsync" and c[1] == rd for c in calls[ren[0] + 1:])
        emit(bool(ren) and bool(tmp_before) and bool(dir_after),
             "W23 replace path: the temp file is fsynced before the rename and the directory after it (%s)"
             % order_of(calls))
        # W23b (review round 5, F5, RX7) "only when they are equal is the temporary file fsynced": the
        # temp file's fsync comes AFTER its last fchmod (the metadata copy) and its last flistxattr
        # (the equality check). Control needle: both calls are seen on the temp file.
        tmp_ix = [i for i, c in enumerate(calls) if os.path.basename(c[1]).startswith(".pi_frontmatter.")]
        t_sync = [i for i in tmp_ix if calls[i][0] == "fsync"]
        t_chm = [i for i in tmp_ix if calls[i][0] == "fchmod"]
        t_lx = [i for i in tmp_ix if calls[i][0] == "flistxattr"]
        if not t_chm or not t_lx:
            emit(False, "W23b precondition not reached: no fchmod or no flistxattr of the temp file seen (%s)"
                        % order_of(calls))
        else:
            emit(bool(t_sync) and t_sync[0] > max(t_chm[-1], t_lx[-1]),
                 "W23b replace path: the temp file is fsynced only after its metadata copy (last fchmod) and the"
                 " equality check (last flistxattr) (%s)" % order_of(calls))
        # W23c (review round 5, F5, RX7) the metadata cannot be made equal (the W42 stray attribute):
        # the temp file is NEVER fsynced. Control needles: the hook marks the stray attribute as set
        # and seen, and the document gets its in-place write (an ftruncate of the document).
        d, p = fresh(BIG)
        flag = os.path.join(work, "stray23c.%d" % n[0])
        try:
            os.setxattr(p, "user.fmw", b"probe")
            os.removexattr(p, "user.fmw")
            xa_ok = True
        except OSError:
            xa_ok = False
        if not xa_ok:
            skip("W23c no fsync of an unequal temp file: user xattrs not supported here")
        else:
            calls = trace_calls(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_STRAY_FLAG=flag,
                                            FMW_STRAY_PATH=os.path.realpath(p)))
            marks = open(flag).read().split() if os.path.exists(flag) else []
            rp = os.path.realpath(p)
            if marks != ["set", "seen"] or not any(c[0] == "ftruncate" and c[1] == rp for c in calls):
                emit(False, "W23c precondition not reached (hook marks %s; %s)" % (marks, order_of(calls)))
            else:
                emit(not any(c[0] == "fsync" and os.path.basename(c[1]).startswith(".pi_frontmatter.")
                             for c in calls),
                     "W23c the temp file whose metadata cannot be made equal is never fsynced (%s)" % order_of(calls))
        # W24 in-place path (hard link): an fsync of the document after its last ftruncate.
        rp_calls = {}
        for tag, mode, limit in (("W24", 0o640, "0"), ("W24b", 0o640, str(len(BIG) + 10)), ("W24c", 0o4755, "0"),
                                 ("W24d", 0o4755, str(len(BIG) + 10))):
            d, p = fresh(BIG, mode=mode)
            os.link(p, os.path.join(d, "second.md"))
            rp = os.path.realpath(p)
            calls = [c for c in trace_calls(p, limit) if c[1] == rp]
            trunc = [i for i, c in enumerate(calls) if c[0] == "ftruncate"]
            after = calls[trunc[-1] + 1:] if trunc else []
            names = [c[0] for c in after]
            if tag == "W24":
                emit(bool(trunc) and "fsync" in names,
                     "W24 in-place path: the document is fsynced after its last ftruncate (%s)" % order_of(calls))
            elif tag == "W24b":
                emit(bool(trunc) and "fsync" in names and rb(p) == BIG,
                     "W24b in-place path, the write fails (EFBIG): the restored old bytes are fsynced after the restore's"
                     " ftruncate (%s)" % order_of(calls))
            elif tag == "W24d":
                # the write fails (EFBIG) after it cleared set-user-ID: the old bytes and then the mode
                # are put back, and an fsync follows the mode's restore
                chm = [i for i, x in enumerate(names) if x == "fchmod"]
                emit(bool(chm) and "fsync" in names[chm[-1]:] and rb(p) == BIG
                     and stat.S_IMODE(os.stat(p).st_mode) == 0o4755,
                     "W24d in-place path, mode 4755, the write fails (EFBIG): old bytes and mode put back, an fsync"
                     " after the mode's restore; mode now %o (%s)" % (stat.S_IMODE(os.stat(p).st_mode), order_of(calls)))
            else:
                # the mode is set back BEFORE the fsync, so one fsync makes the bytes and the mode durable
                first = [x for x in names if x in ("fchmod", "fsync")][:1]
                emit(bool(trunc) and first == ["fchmod"] and "fsync" in names[names.index("fchmod"):]
                     and stat.S_IMODE(os.stat(p).st_mode) == 0o4755,
                     "W24c in-place path, mode 4755: after the last ftruncate the mode is set back (fchmod), then the"
                     " document is fsynced; mode now %o (%s)" % (stat.S_IMODE(os.stat(p).st_mode), order_of(calls)))

# W43 (review round 3, F3: RM8 is NOT equivalent) "any error in the metadata copy -> in place" is the
# stated rule, also when the temp file would happen to be equal anyway: the target is made the way
# the writer makes its temp file (mkstemp, mode 0600) in a directory with a default ACL, so it
# carries the same inherited access ACL as a fresh temp file (control needle). The temp file's
# first fsetxattr then fails (fault injected by the test hook, not by the kernel). Same inode, ACL
# unchanged, no temp file. A copy that swallows the error would find the temp file equal and replace.
n[0] += 1
d = os.path.join(work, "c%03d" % n[0])
os.makedirs(d)
if shutil.which("setfacl") is None or shutil.which("getfacl") is None:
    skip("W43 copy error with an already-equal temp file: setfacl/getfacl not installed")
elif subprocess.run(["setfacl", "-d", "-m", "u:65534:rwx", d], capture_output=True).returncode != 0:
    skip("W43 copy error with an already-equal temp file: setfacl -d refused on this file system")
else:
    fd, p = tempfile.mkstemp(dir=d, prefix="doc.", suffix=".md")
    os.write(fd, BIG)
    os.close(fd)
    probe = probe_file(d)
    try:
        same = os.getxattr(p, "system.posix_acl_access") == os.getxattr(probe, "system.posix_acl_access")
    except OSError:
        same = False
    os.unlink(probe)
    if not same:
        emit(False, "W43 copy error with an already-equal temp file: precondition not reached (the target and a new"
                    " temp file do not carry the same inherited access ACL)")
    else:
        acl0, ino = getfacl(p), ino_of(p)
        flag = os.path.join(work, "fault.%d" % n[0])
        out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_FAULT_EVENT="os.setxattr", FMW_FAULT_FLAG=flag))
        if not os.path.exists(flag):
            emit(False, "W43 copy error with an already-equal temp file: the injected fault never fired (precondition"
                        " not reached) (%s)" % out)
        else:
            emit(out == "WROTE" and ino_of(p) == ino and getfacl(p) == acl0 and os.listdir(d) == [os.path.basename(p)]
                 and b"**Revision:** 1" in rb(p),
                 "W43 a failed fsetxattr (fault injected by the test hook) with a temp file that is already equal:"
                 " in place anyway, same inode %s, ACL unchanged %s, no temp file (%s, %s)"
                 % (ino_of(p) == ino, getfacl(p) == acl0, out, sorted(os.listdir(d))))


# W44 (review round 3, F1 and its class) every property the writer promises to keep, on EVERY write
# path: R replace (single link: new inode), H hard link (in place), D read-only directory (no temp
# file: in place), F the metadata copy fails (fault injected by the test hook at the temp file's
# fchmod, one process re-armed per file: in place), E hard link and the write fails (EFBIG from
# RLIMIT_FSIZE: the old bytes are put back). The oracle reads mode, owner, group and every listed
# extended attribute with stat/os.getxattr and the inode flags with lsattr (not with the writer's
# _metadata), and compares ALL of them before and after, so a side effect on another property is
# seen too. Each property is first made on a probe file (control needle): what this user cannot
# make here is a SKIP with the measured reason, never a PASS.
HAVE_LS = shutil.which("chattr") is not None and shutil.which("lsattr") is not None
LAYOUT_LETTERS = "eINh"  # extents, directory index, inline data, huge file: set by the file system


def all_xattrs(path):
    try:
        names = sorted(os.listxattr(path))
    except OSError:
        return []
    out = []
    for x in names:
        try:
            out.append((x, os.getxattr(path, x)))
        except OSError as exc:
            out.append((x, "unreadable: %s" % os.strerror(exc.errno)))
    return out


def meta_of(path):
    st = os.stat(path)
    return (stat.S_IMODE(st.st_mode), st.st_uid, st.st_gid, all_xattrs(path))


def lsattr_many(paths):
    if not HAVE_LS or not paths:
        return {}
    cp = subprocess.run(["lsattr", "-d"] + paths, capture_output=True, text=True)
    got = {}
    for line in cp.stdout.splitlines():
        parts = line.split(None, 1)
        if len(parts) == 2:
            got[parts[1]] = parts[0]
    return got


def letters(attrs, strip_layout):
    if attrs is None:
        return None
    return "".join(sorted(set(c for c in attrs if c != "-" and not (strip_layout and c in LAYOUT_LETTERS))))


def set_mode(m):
    def f(path):
        os.chmod(path, m)
        got = stat.S_IMODE(os.stat(path).st_mode)
        return None if got == m else "chmod %04o reads back as %04o here" % (m, got)
    return f


def set_group(path):
    return chown_alt_group(path)[1]


def set_group_sgid(path):
    g, why = chown_alt_group(path)
    if g is None:
        return why
    os.chmod(path, 0o2670)
    got = stat.S_IMODE(os.stat(path).st_mode)
    return None if got == 0o2670 else "chmod 2670 with group %d reads back as %04o here" % (g, got)


def set_xattr(path):
    try:
        os.setxattr(path, "user.fmw", b"keep")
        return None
    except OSError as exc:
        return "user xattrs not supported here (%s)" % os.strerror(exc.errno)


def set_acl(path):
    if shutil.which("setfacl") is None:
        return "setfacl not installed"
    cp = subprocess.run(["setfacl", "-m", "u:%d:r--" % os.getuid(), path], capture_output=True, text=True)
    if cp.returncode != 0:
        return "setfacl refused here (%s)" % cp.stderr.strip()
    try:
        os.getxattr(path, "system.posix_acl_access")
        return None
    except OSError as exc:
        return "setfacl left no system.posix_acl_access (%s)" % os.strerror(exc.errno)


def set_flag(letter):
    def f(path):
        if not HAVE_LS:
            return "chattr/lsattr not installed"
        cp = subprocess.run(["chattr", "+" + letter, path], capture_output=True, text=True)
        if cp.returncode != 0:
            return "chattr +%s refused here (%s)" % (letter, cp.stderr.strip().rsplit(": ", 1)[-1])
        attrs = lsattr(path) or ""
        return None if letter in attrs else "chattr +%s accepted but lsattr shows %s" % (letter, attrs)
    return f


CAP_BLOB = struct.pack("<5I", 0x02000000, 1 << 13, 0, 0, 0)  # VFS_CAP_REVISION_2, CAP_NET_RAW permitted


def set_cap(path):
    try:
        os.setxattr(path, "security.capability", CAP_BLOB)
        return None
    except OSError as exc:
        return "security.capability cannot be set by this user (%s)" % os.strerror(exc.errno)


PROPS = [("mode 0604", set_mode(0o604)), ("mode 4755 (set-user-ID)", set_mode(0o4755)),
         ("mode 2775 (set-group-ID, group x)", set_mode(0o2775)), ("mode 2640 (set-group-ID, no group x)", set_mode(0o2640)),
         ("mode 1644 (sticky)", set_mode(0o1644)), ("another group of this user", set_group),
         ("mode 2670 with another group", set_group_sgid), ("user xattr", set_xattr), ("access ACL", set_acl)]
PROPS += [("inode flag +%s" % c, set_flag(c)) for c in "AsSutxcd"]
# Not makeable by an unprivileged user (measured each run): SKIP with the reason. If one IS makeable
# here (a privileged run), this matrix states no expectation for it: SKIP, NOT covered.
PRIV = [("inode flag +%s" % c, set_flag(c)) for c in "iaj"] + [("file capabilities", set_cap)]
for name, setup in PRIV:
    pd, pp = fresh(FM)
    why = setup(pp)
    if why:
        skip("W44 property %s: %s (cannot be made by this user here; not covered by the matrix)" % (name, why))
    else:
        subprocess.run(["chattr", "-iaj", pp], capture_output=True)
        skip("W44 property %s: makeable here (a privileged run?); the matrix states no expectation for it: NOT covered"
             % name)

COLS = ("R", "H", "D", "F", "E")
cases = dict((c, []) for c in COLS)
for name, setup in PROPS:
    pd, pp = fresh(FM)
    why = setup(pp)  # control needle: the property can be made and reads back here
    if why:
        skip("W44 property %s: %s" % (name, why))
        continue
    for col in COLS:
        d, p = fresh(BIG)
        if col in ("H", "E"):
            os.link(p, os.path.join(d, "second.md"))
        why = setup(p)
        cases[col].append({"name": name, "d": d, "p": p, "why": why, "ino": ino_of(p)})

ro_probe_d, _ = fresh(FM)
os.chmod(ro_probe_d, 0o555)
try:
    os.unlink(probe_file(ro_probe_d))
    ro_dir_works = False
except OSError:
    ro_dir_works = True
finally:
    os.chmod(ro_probe_d, 0o755)
TITLE = {"R": "replace (single link, new inode)", "H": "hard link (in place)", "D": "read-only directory (in place)",
         "F": "metadata copy fails, fault injected by the test hook at the temp file's fchmod (in place)",
         "E": "hard link and the write fails with EFBIG (old bytes put back)"}
for col in COLS:
    rows = [c for c in cases[col] if not c["why"]]
    problems = ["%s: setup failed after the control needle passed (%s)" % (c["name"], c["why"]) for c in cases[col] if c["why"]]
    if col == "D" and not ro_dir_works:
        skip("W44D %s: a 0555 directory is writable for this user" % TITLE[col])
        continue
    for c in rows:
        c["before"] = meta_of(c["p"])
    fl0 = lsattr_many([c["p"] for c in rows])
    outs = {}
    fired = ""
    if col in ("R", "H", "D"):
        for c in rows:
            s = read_doc(c["p"])
            if col == "D":
                os.chmod(c["d"], 0o555)
            try:
                outs[c["p"]] = guarded(c["p"], s, s.text.replace("# T\n", "# T\n" + "**Revision:** 1\n" * 50, 1)) or "WROTE"
            finally:
                if col == "D":
                    os.chmod(c["d"], 0o755)
    elif rows:
        env, limit = dict(os.environ), "0"
        flag = os.path.join(work, "w44f.%d" % n[0])
        if col == "F":
            env.update(PYTHONPATH=hookdir, FMW_FAULT_EVENT="os.chmod", FMW_FAULT_FLAG=flag)
        else:
            limit = str(len(BIG) + 10)
        cp = subprocess.run([sys.executable, "-c", MULTI, tooldir, limit] + [c["p"] for c in rows],
                            capture_output=True, text=True, env=env)
        for line in cp.stdout.splitlines():
            k, _, v = line.partition("\t")
            outs[k] = v
        if cp.returncode != 0:
            problems.append("the writer process failed (rc %d: %s)" % (cp.returncode, cp.stderr.strip()[-300:]))
        fired = open(flag).read() if os.path.exists(flag) else ""
    fl1 = lsattr_many([c["p"] for c in rows])
    for c in rows:
        p, out = c["p"], outs.get(c["p"], "no result")
        got = rb(p)
        want_out = "OSERROR %d" % errno.EFBIG if col == "E" else "WROTE"
        content_ok = got == BIG if col == "E" else b"**Revision:** 1" in got
        same_ino = ino_of(p) == c["ino"]
        want_left = ["doc.md", "second.md"] if col in ("H", "E") else ["doc.md"]
        after = meta_of(p)
        f0, f1 = letters(fl0.get(p), col == "R"), letters(fl1.get(p), col == "R")
        bad_ = []
        if not out.startswith(want_out):
            bad_.append("result %s (want %s)" % (out, want_out))
        if not content_ok:
            bad_.append("content %s" % ("not the old bytes" if col == "E" else "without the new header"))
        if same_ino != (col != "R"):
            bad_.append("inode %s" % ("kept (no atomic replace)" if same_ino else "changed (not in place)"))
        if after != c["before"]:
            bad_.append("metadata %s -> %s" % (c["before"], after))
        if f0 != f1:
            bad_.append("inode flags %s -> %s" % (f0, f1))
        if sorted(os.listdir(c["d"])) != want_left:
            bad_.append("directory %s" % sorted(os.listdir(c["d"])))
        if col == "F" and os.path.realpath(c["d"]) not in fired.split("\n"):
            bad_.append("the injected fault did not fire for this file (precondition not reached)")
        if bad_:
            problems.append("%s: %s" % (c["name"], "; ".join(bad_)))
    emit(not problems and bool(rows), "W44%s %s: %d properties kept, each read with stat/getxattr/lsattr before and after"
         " (%s)" % (col, TITLE[col], len(rows), " | ".join(problems) or ", ".join(c["name"] for c in rows)))


# W45 (review round 3, F3/F4: RM7 is not equivalent) the target's LAYOUT flags differ from the temp
# file's: `chattr -e` gives the target a block map instead of an extent tree (ext4), while a new
# file in the same directory has extents (control needle). The user flags are equal, so the writer
# must still replace atomically (new inode) with the user flags unchanged; comparing the raw flags,
# layout included, would make the copy look unequal and fall back to in place.
# The target is fsynced before `chattr -e`: without it the conversion failed with EOPNOTSUPP on
# 10 of 40 fresh files under IO load on ext4 (and 0 of 40 with it; measured 2026-12-09), which
# made W45 SKIP in two mutant runs and left RM7 UNTESTED. The likely cause is an extent that is
# still unwritten while its writeback runs (UNCONFIRMED; the measured toggle is the fsync).
d, p = fresh(FM)
with open(p, "rb") as fh:
    os.fsync(fh.fileno())
probe = probe_file(d)
probe_attrs = lsattr(probe) if HAVE_LS else None
os.unlink(probe)
if not HAVE_LS:
    skip("W45 layout flags differ: chattr/lsattr not installed")
elif "e" not in (probe_attrs or ""):
    skip("W45 layout flags differ: a new file here has no extents flag (lsattr %s): no layout flags to differ" % probe_attrs)
elif subprocess.run(["chattr", "-e", p], capture_output=True).returncode != 0 or "e" in (lsattr(p) or ""):
    skip("W45 layout flags differ: chattr -e is not possible here (lsattr %s)" % lsattr(p))
else:
    before, ino = lsattr(p), ino_of(p)
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    emit(r is None and ino_of(p) != ino and letters(lsattr(p), True) == letters(before, True)
         and os.listdir(d) == ["doc.md"],
         "W45 target without extents (chattr -e), temp file with: replaced atomically, user flags unchanged"
         " (%s, %s -> %s, new inode %s)" % (r, before, lsattr(p), ino_of(p) != ino))

# W46 (review round 3, R3M7) the flag copy keeps the temp file's layout flags: the target carries
# +d and extents, a new file here has extents (control needle); after the replace the document
# still has both (a copy that sets only the user flags clears the extents flag of the temp file).
d, p = fresh(FM)
probe = probe_file(d)
probe_attrs = lsattr(probe) if HAVE_LS else None
os.unlink(probe)
if not HAVE_LS:
    skip("W46 layout flags kept: chattr/lsattr not installed")
elif "e" not in (probe_attrs or ""):
    skip("W46 layout flags kept: a new file here has no extents flag (lsattr %s): no layout flag to keep" % probe_attrs)
elif subprocess.run(["chattr", "+d", p], capture_output=True).returncode != 0 or "d" not in (lsattr(p) or "") \
        or "e" not in (lsattr(p) or ""):
    skip("W46 layout flags kept: the target cannot carry +d and extents here (lsattr %s)" % lsattr(p))
else:
    before, ino = lsattr(p), ino_of(p)
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    emit(r is None and ino_of(p) != ino and lsattr(p) == before,
         "W46 +d and extents: replaced atomically, every flag letter unchanged, extents kept (%s, %s -> %s)"
         % (r, before, lsattr(p)))

# W47 (review round 3, R3M6) the temp file is never more open than 0600 while it holds the new
# bytes: the test hook records the temp file's mode and size at EVERY audit event of the write
# (the target is 0600, so 0600 is also its final mode). Control needle: at least one record shows
# the temp file holding all the new bytes.
d, p = fresh(BIG, mode=0o600)
wlog = os.path.join(work, "watch.%d" % n[0])
out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_WATCH_DIR=d, FMW_WATCH_LOG=wlog))
obs = [line.split() for line in open(wlog).read().splitlines()] if os.path.exists(wlog) else []
want_size = len(BIG) + 50 * len("**Revision:** 1\n")
full = [o for o in obs if len(o) >= 3 and int(o[2]) == want_size]
wide = sorted(set("%s %s" % (o[0], o[1]) for o in obs if len(o) >= 3 and int(o[1], 8) & ~0o600))
if not full:
    emit(False, "W47 temp file mode: precondition not reached (no record of the temp file holding the new bytes; %d"
                " records) (%s)" % (len(obs), out))
else:
    emit(out == "WROTE" and not wide,
         "W47 the temp file is never more open than 0600 (%d records, %d with all the new bytes; wider: %s) (%s)"
         % (len(obs), len(full), wide or "none", out))

# W47b (review round 5, F3: R3M8 is NOT equivalent) the same guarantee for a reader an ACL adds: the
# directory has a DEFAULT ACL naming uid 65534 (rwx), the target (0640) has no ACL, so the temp
# file inherits an access ACL naming 65534. While the temp file holds the new bytes, that ACL must
# never give 65534 any permission (its mask stays empty until the ACL is removed, then the mode is
# set). Control needles: a record shows the inherited named entry (the effective value is not
# "-"), and a record shows the temp file holding all the new bytes.
d, p = fresh(BIG)
if shutil.which("setfacl") is None or subprocess.run(["setfacl", "-d", "-m", "u:65534:rwx", d],
                                                     capture_output=True).returncode != 0:
    skip("W47b ACL reader on the temp file: no setfacl, or a default ACL is refused here")
else:
    wlog = os.path.join(work, "watchacl.%d" % n[0])
    out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_WATCH_DIR=d, FMW_WATCH_LOG=wlog,
                            FMW_WATCH_ACL_UID="65534"))
    obs = [line.split() for line in open(wlog).read().splitlines()] if os.path.exists(wlog) else []
    seen = [o for o in obs if len(o) == 4 and o[3] != "-"]
    full = [o for o in obs if len(o) == 4 and int(o[2]) == want_size]
    leak = sorted(set("%s eff=%s" % (o[0], o[3]) for o in full if o[3] not in ("-", "0")))
    if not seen or not full:
        emit(False, "W47b precondition not reached (%d records, %d with the inherited ACL entry, %d with all the new"
                    " bytes) (%s)" % (len(obs), len(seen), len(full), out))
    else:
        emit(out == "WROTE" and not leak,
             "W47b the inherited ACL never gives uid 65534 a permission while the temp file holds the new bytes"
             " (%d records, %d with the ACL entry; leaks: %s) (%s)" % (len(obs), len(seen), leak or "none", out))


# W48 (review round 3, R3M9) a concurrent edit at EVERY point of the replace path, one run per point:
# the test hook appends a line to the document at the Nth audit event after the read. An edit at any
# point before the rename must be refused and kept: GuardError, the edit on disk, no header, no
# temp file. Control needle (§11.4.199): the sweep's refused points include the metadata copy's
# fchmod (`os.chmod`) and the sweep reaches the rename. W48w (the stated window, characterization):
# an edit made at the rename itself, after the last comparison, is lost.
def sweep(linked):
    refused, problems, at = [], [], {}
    for nth in range(1, 200):
        d, p = fresh(BIG)
        if linked:
            os.link(p, os.path.join(d, "second.md"))
        else:
            try:
                os.setxattr(p, "user.fmw", b"x")  # so the copy has an fsetxattr point too
            except OSError:
                pass
        elog = os.path.join(work, "edit.%d" % n[0])
        out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_EDIT_NTH=str(nth), FMW_EDIT_PATH=p, FMW_EDIT_LOG=elog))
        ev = open(elog).read().strip() if os.path.exists(elog) else ""
        if not ev:
            break
        got = rb(p)
        kept = got == BIG + b"concurrent edit\n"
        left = sorted(os.listdir(d))
        at[ev] = at.get(ev, []) + [(nth, out, kept, got.endswith(b"concurrent edit\n"), left)]
        if not linked and ev == "os.rename":
            break
        if out.startswith("GUARD") and kept and left == (["doc.md", "second.md"] if linked else ["doc.md"]):
            refused.append(ev)
        else:
            problems.append("point %d (%s): %s, edit kept %s, %s" % (nth, ev, out, kept, left))
    return refused, problems, at


refused, problems, at = sweep(False)
emit(not problems and "os.chmod" in refused and "os.rename" in at,
     "W48 replace path: a concurrent edit at each of %d points before the rename is refused and kept (refused at %s)%s"
     % (len(refused), " ".join(refused), (" | " + " | ".join(problems)) if problems else ""))
w = at.get("os.rename", [])
emit(bool(w) and w[0][1] == "WROTE" and not w[0][3],
     "W48w replace path (stated window, characterization): an edit made at the rename, after the last comparison,"
     " is lost (%s)" % (repr(w[0][1:]) if w else "the sweep did not reach the rename"))
refused, problems, at = sweep(True)
before_cmp = at.get("os.listxattr", [])
emit(bool(before_cmp) and all(x[1].startswith("GUARD") and x[2] for x in before_cmp),
     "W48i in-place path: an edit made at the special-bit check (its attribute read, before the byte comparison) is"
     " refused and kept (%s; all points: %s)" % (repr(before_cmp) if before_cmp else "no os.listxattr point on the in-place path",
                                                 " ".join("%s=%s" % (k, (v[0][1].split() or ["(no output)"])[0])
                                                          for k, v in sorted(at.items()))))
t = at.get("os.truncate", [])
emit(bool(t) and t[0][1] == "WROTE" and not t[0][3],
     "W48t in-place path (stated limit, characterization): an edit made after the comparison, at the ftruncate, is"
     " lost (%s)" % (repr(t[0][1:]) if t else "no os.truncate point"))

# W49 (review round 3, R3M10) a KeyboardInterrupt (a BaseException, not an Exception) in the middle
# of the in-place write: the test hook raises it at the ftruncate, after the new bytes are written.
# The old bytes must be back, same inode. W49b: the same at the rename of the replace path: the
# document unchanged and no temp file left.
for tag, linked, ev in (("W49", True, "os.truncate"), ("W49b", False, "os.rename")):
    d, p = fresh(BIG)
    if linked:
        os.link(p, os.path.join(d, "second.md"))
    ino = ino_of(p)
    flag = os.path.join(work, "kbint.%d" % n[0])
    out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_RAISE_EVENT=ev, FMW_RAISE_FLAG=flag))
    left = sorted(os.listdir(d))
    if not os.path.exists(flag):
        emit(False, "%s KeyboardInterrupt at %s: the hook never fired (precondition not reached) (%s)" % (tag, ev, out))
    else:
        emit(out == "KBINT" and rb(p) == BIG and ino_of(p) == ino
             and left == (["doc.md", "second.md"] if linked else ["doc.md"]),
             "%s KeyboardInterrupt raised by the test hook at %s (%s path): old bytes kept, same inode, no temp file (%s, %s)"
             % (tag, ev, "in-place" if linked else "replace", out, left))

# W51 (review round 3, F7, characterization of the stated limit) the writer is killed (SIGKILL, by
# the test hook at the temp file's fchmod): the document is unchanged and ONE temp file is left
# behind, mode 0600 (no clean-up code can run). The guide states this; the temp file is removed here.
d, p = fresh(BIG)
flag = os.path.join(work, "kill.%d" % n[0])
cp = subprocess.run([sys.executable, "-c", CHILD, tooldir, p, "0"], capture_output=True, text=True,
                    env=dict(os.environ, PYTHONPATH=hookdir, FMW_KILL_EVENT="os.chmod", FMW_KILL_FLAG=flag))
left = [x for x in os.listdir(d) if x.startswith(".pi_frontmatter.") and x.endswith(".tmp")]
modes = [stat.S_IMODE(os.stat(os.path.join(d, x)).st_mode) for x in left]
emit(os.path.exists(flag) and cp.returncode == -9 and rb(p) == BIG and len(left) == 1 and modes == [0o600],
     "W51 (stated limit) the writer killed by SIGKILL (test hook, at the temp file's fchmod): document unchanged, one"
     " temp file left, mode 0600 (rc %s, left %s, modes %s)" % (cp.returncode, left, ["%o" % m for m in modes]))
for x in left:
    os.unlink(os.path.join(d, x))

# W52 (review round 3, F6, characterization of the stated metadata race) a chmod of the document made
# after the metadata copy (by the test hook, at the rename) is undone by the replace: the document
# ends with the mode it had when the copy read it (0640), not the 0600 set meanwhile.
d, p = fresh(BIG)
flag = os.path.join(work, "chmod.%d" % n[0])
out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_CHMOD_AT_RENAME=p, FMW_CHMOD_FLAG=flag))
emit(os.path.exists(flag) and out == "WROTE" and stat.S_IMODE(os.stat(p).st_mode) == 0o640,
     "W52 (stated metadata race) a chmod 0600 made at the rename is undone: mode now %o (%s)"
     % (stat.S_IMODE(os.stat(p).st_mode), out))


# W54 (review round 5, F2) a concurrent chmod of the document while the in-place write runs: the
# test hook sets the mode at the ftruncate (`os.truncate`), after the new bytes are written and before
# the writer sets back a cleared bit. The writer sets back ONLY the bits the write cleared; it never
# undoes the other mode change. W54a: 0644 (no special bit), chmod 0600: the mode stays 0600.
# W54b: 4755, chmod 0700 (which also drops set-user-ID): set-user-ID is set again (the bit the
# write cleared) and the rest stays 0700, so 4700. Control needle: the hook's flag.
for tag, mode, to, want, what in (
        ("W54a", 0o644, "600", 0o600, "0644 file, chmod 0600 during the write: mode stays 0600"),
        ("W54b", 0o4755, "700", 0o4700, "4755 file, chmod 0700 during the write: only set-user-ID set back, 4700")):
    d, p = fresh(BIG, mode=mode)
    os.link(p, os.path.join(d, "second.md"))
    flag = os.path.join(work, "chmod54.%d" % n[0])
    out = child(p, env=dict(os.environ, PYTHONPATH=hookdir, FMW_CHMOD_AT_RENAME=p, FMW_CHMOD_FLAG=flag,
                            FMW_CHMOD_EVENT="os.truncate", FMW_CHMOD_TO=to))
    m = stat.S_IMODE(os.stat(p).st_mode)
    if not os.path.exists(flag):
        emit(False, "%s precondition not reached: the chmod hook never fired at os.truncate (%s)" % (tag, out))
    else:
        emit(out == "WROTE" and m == want and b"**Revision:** 1" in rb(p),
             "%s %s (mode now %o, %s)" % (tag, what, m, out))


# W53 UNIT-CLASS (§11.4.289(C)(1)): the writer's DECISION for inputs given by replacing functions INSIDE
# this process (os functions and the module's own /proc reader, put back afterwards). They prove the
# decision on a given input, not the kernel's behaviour: the live leg (W55, real files of other
# users, real user namespaces) and W44 (real files) prove that. Each row names the exact outcome:
# `None` written; "GuardError" refused before writing (bytes and mode unchanged); a tuple
# (type, errno, context errno) for an exception that must be exactly of that type and errno, the
# old bytes put back.
def unit_case(mode, patches, linked=True):
    d, p = fresh(FM, mode=mode)
    if linked:
        os.link(p, os.path.join(d, "second.md"))
    s = read_doc(p)
    saved = []
    for k, v in patches.items():
        owner, attr = (pf, k[3:]) if k.startswith("pf.") else (os, k)
        saved.append((owner, attr, getattr(owner, attr)))
    exc = None
    try:
        for owner, attr, _old in saved:
            setattr(owner, attr, patches[("pf." if owner is pf else "") + attr])
        write_guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    except Exception as e:  # the exception itself (type, errno, context) is under test
        exc = e
    finally:
        for owner, attr, old in saved:
            setattr(owner, attr, old)
    return exc, p


def proc_reader(uid_map="0 0 4294967295", gid_map="0 0 4294967295", capeff="0000000000000000",
                overflowuid="65534", overflowgid="65534"):
    """A replacement for pf._read_proc: the given /proc contents (None = unreadable)."""
    table = {"/proc/self/uid_map": uid_map, "/proc/self/gid_map": gid_map,
             "/proc/self/status": None if capeff is None else "Name:\tpython3\nCapEff:\t%s\n" % capeff,
             "/proc/sys/kernel/overflowuid": overflowuid, "/proc/sys/kernel/overflowgid": overflowgid}
    return lambda path: table.get(path)


uid, egid = os.geteuid(), os.getegid()
REAL_KEEPS = pf._kernel_keeps_special_bits()  # True only for a caller with CAP_FSETID in the initial namespace
real_listxattr, real_ftruncate = os.listxattr, os.ftruncate
NS = "0 1000 1\n1 100000 65536\n"  # a user namespace's map (not the initial namespace)
fchmod_calls = []


def eperm(*a):
    raise PermissionError(errno.EPERM, "Operation not permitted (unit-class stand-in)")


def efbig_once():
    state = {"n": 0}

    def ftr(fd, length):
        state["n"] += 1
        if state["n"] == 1:
            raise OSError(errno.EFBIG, "File too large (unit-class stand-in)")
        return real_ftruncate(fd, length)
    return ftr


def record_fchmod(fd, m):
    fchmod_calls.append(m)


for tag, mode, patches, want, what in (
        ("W53a", 0o4755, {"geteuid": lambda: uid + 1}, "GuardError",
         "another user's 4755 file: refused (set-user-ID could not be set back)"),
        ("W53b", 0o644, {"geteuid": lambda: uid + 1, "fchmod": eperm}, None,
         "another user's 0644 file (fchmod not permitted): written, no fchmod attempted (no special bit)"),
        ("W53c", 0o2640, {"getegid": lambda: egid + 1, "getgroups": lambda: []}, "GuardError",
         "a 2640 file of a group this user is not in: refused (set-group-ID could not be set back)"),
        ("W53d", 0o2640, {"getegid": lambda: egid + 1, "getgroups": lambda: [egid]}, None,
         "a 2640 file of a SUPPLEMENTARY group of this user: written"),
        ("W53e", 0o640, {"listxattr": lambda *a, **k: list(real_listxattr(*a, **k)) + ["security.capability"]},
         "GuardError", "a file with file capabilities: refused (the write would remove them)"),
        ("W53f", 0o4755, {"fchmod": lambda fd, m: None}, ("PermissionError", errno.EPERM, None),
         "4755 file whose mode cannot be set back (fchmod does nothing): exactly PermissionError EPERM, old bytes"),
        ("W53g", 0o2770, {"geteuid": lambda: uid + 1}, "GuardError",
         "another user's 2770 file, this user in its group: refused (set-group-ID with group execute is cleared)"),
        ("W53h", 0o664, {"geteuid": lambda: uid + 1, "fchmod": eperm}, None,
         "another user's group-writable 0664 file (fchmod not permitted): written"),
        ("W53i", 0o4755, {"ftruncate": efbig_once(), "fchmod": lambda fd, m: None},
         ("PermissionError", errno.EPERM, errno.EFBIG),
         "4755 file, the write fails (EFBIG) and the mode cannot be set back: the PermissionError replaces the EFBIG"
         " (the lost bit is reported), old bytes put back"),
        ("W53j", 0o2664, {"pf._read_proc": proc_reader(uid_map=NS, gid_map=NS, overflowgid=str(egid))}, "GuardError",
         "a user namespace where the file's group is the overflow gid: refused (an unmapped group is never 'mine')"),
        ("W53k", 0o4755, {"pf._read_proc": proc_reader(uid_map=NS, gid_map=NS, overflowuid=str(uid))}, "GuardError",
         "a user namespace where the file's owner is the overflow uid: refused (an unmapped owner is never 'me')"),
        ("W53l", 0o4755, {"pf._read_proc": proc_reader(uid_map=NS, gid_map=NS)}, None,
         "a user namespace, overflow 65534, this user's own 4755 file: written, set-user-ID set back"),
        ("W53m", 0o4755, {"geteuid": lambda: uid + 1, "fchmod": record_fchmod,
                          "pf._read_proc": proc_reader(capeff="0000000000000010")}, None,
         "initial namespace with CAP_FSETID (bit 4): another user's 4755 file written, no fchmod attempted")):
    del fchmod_calls[:]
    exc, p = unit_case(mode, patches)
    m = stat.S_IMODE(os.stat(p).st_mode)
    r = None if exc is None else "%s: %s" % (type(exc).__name__, exc)
    if want is None:
        good = exc is None and HDR.encode() in rb(p)
        if tag == "W53m":  # the real kernel cleared the bit; the writer trusted CAP_FSETID and did not set it back
            good = good and not fchmod_calls and m == (0o4755 if REAL_KEEPS else 0o755)
        else:
            good = good and m == mode
    elif want == "GuardError":
        good = isinstance(exc, GuardError) and rb(p) == FM and m == mode
    else:
        cls, eno, ctx = want
        good = (exc is not None and type(exc).__name__ == cls and getattr(exc, "errno", None) == eno and rb(p) == FM
                and (ctx is None or getattr(exc.__context__, "errno", None) == ctx))
        r = "%s (context %r)" % (r, exc.__context__ if exc is not None else None)
    emit(good, "%s UNIT-CLASS (functions replaced in this process) %s (%s, mode now %o)" % (tag, what, r, m))


# W56 UNIT-CLASS: the probe's decision table, on given /proc contents. Privileged (the kernel keeps the
# special bits) ONLY in the initial user namespace (both maps the identity map) with CAP_FSETID
# (bit 4) in CapEff; every unreadable or malformed input reads as NOT privileged. An id is aliased
# ONLY outside the initial namespace and only when it equals the overflow id (65534 when the file
# is unreadable or malformed). Control needle: the real probe on this host returns a bool.
INIT = "         0          0 4294967295\n"
rows = (
    ("keeps", dict(capeff="0000000000000010"), True),
    ("keeps", dict(uid_map=INIT, gid_map=INIT, capeff="000001ffffffffff"), True),
    ("keeps", dict(capeff="0000000000000008"), False),
    ("keeps", dict(capeff="00000000000000ef"), False),
    ("keeps", dict(gid_map=NS, capeff="0000000000000010"), False),
    ("keeps", dict(uid_map=NS, capeff="0000000000000010"), False),
    ("keeps", dict(uid_map=None, capeff="0000000000000010"), False),
    ("keeps", dict(gid_map=None, capeff="0000000000000010"), False),
    ("keeps", dict(uid_map="0 0 4294967295 extra", capeff="0000000000000010"), False),
    ("keeps", dict(capeff=None), False),
    ("keeps", dict(capeff="zz"), False),
    ("alias", dict(uid_map=NS, gid_map=NS), (65534, True)),
    ("alias", dict(uid_map=NS, gid_map=NS), (65533, False)),
    ("alias", dict(uid_map=NS, gid_map=NS, overflowgid="123"), (123, True)),
    ("alias", dict(uid_map=NS, gid_map=NS, overflowgid="123"), (65534, False)),
    ("alias", dict(uid_map=NS, gid_map=NS, overflowgid=None), (65534, True)),
    ("alias", dict(uid_map=NS, gid_map=NS, overflowgid="x"), (65534, True)),
    ("alias", dict(), (65534, False)),
    ("alias", dict(gid_map=NS), (65534, True)),
    ("ualias", dict(uid_map=NS, gid_map=NS, overflowuid="77", overflowgid="88"), (77, True)),
    ("ualias", dict(uid_map=NS, gid_map=NS, overflowuid="77", overflowgid="88"), (88, False)),
)
bad_rows = []
saved = pf._read_proc
try:
    for i, (kind, kw, expect_v) in enumerate(rows):
        pf._read_proc = proc_reader(**kw)
        if kind == "keeps":
            got = pf._kernel_keeps_special_bits()
            ok_ = got is expect_v
        else:
            value, want_b = expect_v
            got = pf._aliased_id(value, "uid" if kind == "ualias" else "gid")
            ok_ = got is want_b
        if not ok_:
            bad_rows.append("row %d %s %s -> %r" % (i, kind, kw, got))
finally:
    pf._read_proc = saved
real = pf._kernel_keeps_special_bits()
none_read = pf._read_proc(os.path.join(work, "no-such-file"))
self_read = pf._read_proc("/proc/self/status")
emit(not bad_rows and isinstance(real, bool) and none_read is None and "CapEff:" in (self_read or ""),
     "W56 UNIT-CLASS probe decision table: %d rows (privileged only in the initial namespace with CAP_FSETID;"
     " overflow aliasing only outside it); real probe here %r; unreadable file None%s"
     % (len(rows), real, (" | " + " | ".join(bad_rows)) if bad_rows else ""))
PY

# A library battery that stops early (a traceback) would drop every later check silently, so its
# exit status is a check of its own: WEND.
lib_run() {
    local rc
    python3 "$SANDBOX/lib.py" "$1" "$SANDBOX/lib.$RANDOM.$RANDOM" "$SANDBOX/hook"; rc=$?
    if [[ $rc -eq 0 ]]; then echo "PASS  WEND library battery ran to its end"
    else echo "FAIL  WEND library battery stopped early (exit $rc): the checks after the last line above did not run"; fi
}

# ---- live battery: real files of other users, real user namespaces (W55; §11.4.289) ---------
# `podman unshare` gives this (unprivileged) user a user namespace with a subordinate id range, so
# the test can make, as real files on the real kernel, what the writer must refuse or keep: a file
# of another user with set-user-ID or set-group-ID, a set-group-ID file of a group the writer is not
# in, file capabilities, and a root (euid 0) WITHOUT CAP_FSETID in the initial namespace. Nested
# `unshare --user` namespaces make an owner or group the namespace does not map (it reads as the
# overflow id 65534). Each case has a control needle: the same identity writes the same bytes with
# a bare os.write, and the kernel must clear the bit (or the capability) - this proves the case
# reaches the condition the writer must handle. The base is under /tmp (FMW_LIVE_BASE): the
# namespace's other users must traverse it, and the session scratch directories are 0700.
cat > "$SANDBOX/live_case.py" <<'PY'
# live_case.py MODULE TARGET plain|writer: one line "r=... mode=.... changed=0|1 cap=0|1|?"
import importlib.util, os, stat, sys
mod, p, how = sys.argv[1:4]
old = open(p, "rb").read()
new = old.replace(b"# T\n", b"# T\n**Revision:** 1\n", 1)
try:
    if how == "plain":
        fd = os.open(p, os.O_WRONLY)
        os.write(fd, new)
        os.close(fd)
    else:
        spec = importlib.util.spec_from_file_location("pf", mod)
        pf = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(pf)
        pf.commit_bytes(p, old, new)
    r = "WROTE"
except Exception as exc:
    r = "GUARD" if type(exc).__name__ == "GuardError" else "ERR:%s" % type(exc).__name__
try:
    cap = "1" if "security.capability" in os.listxattr(p) else "0"
except OSError:
    cap = "?"
print("r=%s mode=%04o changed=%d cap=%s" % (r, stat.S_IMODE(os.stat(p).st_mode), open(p, "rb").read() != old, cap))
PY
cat > "$SANDBOX/live.sh" <<'SH'
# live.sh RUN: run as root of `podman unshare`. RUN holds pf.py and live_case.py (both 0644).
set -u
RUN="${1:?}"
mk() { # mk NAME OWNER GROUP MODE [link] [cap]
    local f="$RUN/$1"
    printf -- '---\nname: x\n---\n# T\n\nbody\n' > "$f" && chown "$2:$3" "$f" && chmod "$4" "$f" || return 1
    if [[ "${5:-}" == link ]]; then ln "$f" "$f.link" || return 1; fi
    if [[ "${6:-}" == cap ]]; then setcap cap_net_raw+p "$f" 2>/dev/null || return 1; fi
    return 0
}
# case_ TAG OWNER GROUP MODE LINK CAP RUNNER... : the RUNNER words (real executables only) are put in
# front of the python3 command; the control (a bare os.write) and the writer each get a fresh file.
case_() {
    local tag="$1" o="$2" g="$3" m="$4" l="$5" c="$6"; shift 6
    if ! mk "$tag.ctl" "$o" "$g" "$m" "$l" "$c" || ! mk "$tag" "$o" "$g" "$m" "$l" "$c"; then
        echo "$tag setup FAILED"; return; fi
    echo "$tag ctl $("$@" python3 -I "$RUN/live_case.py" "$RUN/pf.py" "$RUN/$tag.ctl" plain 2>&1 | tail -1)"
    echo "$tag writer $("$@" python3 -I "$RUN/live_case.py" "$RUN/pf.py" "$RUN/$tag" writer 2>&1 | tail -1)"
}
U2=(setpriv --reuid=2 --regid=2 --clear-groups --)
U2G7=(setpriv --reuid=2 --regid=2 --groups=7 --)
NROOT=(unshare --user --map-root-user --)
NCUR=(unshare --user --map-current-user --)
echo "UIDMAP $(tr -s ' \n' ' ' < /proc/self/uid_map)"
if unshare --user --map-root-user -- true 2>/dev/null; then echo "NESTED ok"; else echo "NESTED fail"; fi
case_ a 1 1 4777 - -     "${U2[@]}"
case_ b 2 5 2666 - -     "${U2[@]}"
case_ c 1 7 2770 - -     "${U2G7[@]}"
case_ d 1 7 0664 - -     "${U2G7[@]}"
case_ e 0 0 0644 link cap env --
case_ f 0 0 4755 link -  env --
case_ g 0 0 2775 link -  env --
case_ h 1 1 4777 - -     "${NROOT[@]}"
case_ i 2 9 2664 - -     "${U2G7[@]}" "${NCUR[@]}"
case_ j 1 1 4755 link -  env --
case_ k 1 1 4777 - -     setpriv --reuid=65534 --regid=65534 --clear-groups -- "${NCUR[@]}"
SH
cat > "$SANDBOX/live_judge.py" <<'PY'
# live_judge.py < live.sh output: PASS/FAIL/SKIP lines W55a..W55k (see the table below).
import sys
CASES = {  # tag: (writer result, writer mode, changed, cap, needle: ctl mode or "cap0", what)
    "a": ("GUARD", "4777", "0", None, "0777", "another user's 4777 file, writer uid 2: refused, bit kept"),
    "b": ("GUARD", "2666", "0", None, "0666", "own 2666 file of a group the writer is not in: refused, bit kept"),
    "c": ("GUARD", "2770", "0", None, "0770", "another user's 2770 file, writer in its group: refused, bit kept"),
    "d": ("WROTE", "0664", "1", None, None, "another user's 0664 file (no special bit), writer in its group: written"),
    "e": ("GUARD", "0644", "0", "1", "cap0", "hard-linked file with file capabilities, namespace root: refused, kept"),
    "f": ("WROTE", "4755", "1", None, "0755", "namespace root (no initial-namespace CAP_FSETID), own hard-linked"
          " 4755: written, set-user-ID set back"),
    "g": ("WROTE", "2775", "1", None, "0775", "namespace root, own hard-linked 2775: written, set-group-ID set back"),
    "h": ("GUARD", "4777", "0", None, "0777", "nested namespace root, 4777 file of an UNMAPPED owner: refused, bit"
          " kept"),
    "i": ("GUARD", "2664", "0", None, "0664", "nested namespace, own 2664 file whose group and the writer's group"
          " both read as the overflow gid: refused, bit kept"),
    "j": ("GUARD", "4755", "0", None, "0755", "(stated limit) namespace root, another mapped user's hard-linked 4755"
          " file: refused (namespace capabilities are not trusted)"),
    "k": ("GUARD", "4777", "0", None, "0777", "nested namespace, writer uid 65534 = the overflow uid, 4777 file of an"
          " unmapped owner (also reads 65534): refused, bit kept"),
}
lines = sys.stdin.read().splitlines()
got = {}
nested = None
for line in lines:
    parts = line.split(None, 2)
    if parts[:1] == ["NESTED"]:
        nested = parts[1] == "ok"
    elif len(parts) == 3 and parts[0] in CASES:
        kv = dict(x.split("=", 1) for x in parts[2].split() if "=" in x)
        got.setdefault(parts[0], {})[parts[1]] = kv if kv else {"raw": parts[2]}
for tag, (res, mode, changed, cap, needle, what) in sorted(CASES.items()):
    cid = "W55" + tag
    g = got.get(tag, {})
    if tag in ("h", "i", "k") and nested is False:
        print("SKIP  %s %s: a nested user namespace cannot be made here" % (cid, what))
        continue
    if "setup" in g:
        if tag == "e":
            print("SKIP  %s %s: setcap refused in this namespace" % (cid, what))
        else:
            print("FAIL  %s %s: setup failed (%s)" % (cid, what, g))
        continue
    w, c = g.get("writer", {}), g.get("ctl", {})
    if needle is None:
        pre = True
    elif needle == "cap0":
        pre = c.get("cap") == "0" and c.get("r") == "WROTE"
    else:
        pre = c.get("mode") == needle and c.get("r") == "WROTE"
    if not pre:
        print("FAIL  %s precondition not reached: the plain write did not clear the bit/capability (ctl %s)"
              % (cid, c or "missing"))
        continue
    good = w.get("r") == res and w.get("mode") == mode and w.get("changed") == changed and (cap is None or w.get("cap") == cap)
    print("%s  %s LIVE %s (writer %s; ctl %s)" % ("PASS" if good else "FAIL", cid, what, w or "missing", c or "-"))
PY

LIVE_SKIP=""; LIVE_ROOT=""
live_probe() {
    local t
    for t in podman setpriv unshare setcap timeout; do
        command -v "$t" >/dev/null 2>&1 || { LIVE_SKIP="$t not installed"; return; }
    done
    LIVE_ROOT="$(mktemp -d "${FMW_LIVE_BASE:-/tmp}/fm-writer-live.XXXXXX")" || { LIVE_SKIP="no live base directory"; LIVE_ROOT=""; return; }
    chmod 0711 -- "$LIVE_ROOT"
    if ! timeout 120 podman unshare true >/dev/null 2>&1; then LIVE_SKIP="podman unshare refused here (no user namespace)"; fi
}
live_cleanup() {
    [[ -n "$LIVE_ROOT" ]] || return 0
    case "$LIVE_ROOT" in
        "${FMW_LIVE_BASE:-/tmp}"/fm-writer-live.?*) rm -rf -- "${LIVE_ROOT:?}" ;;
        *) echo "WARN: refusing to remove unexpected path: $LIVE_ROOT" >&2 ;;
    esac
}
live_run() { # live_run TOOLDIR
    local run out
    if [[ -n "$LIVE_SKIP" ]]; then
        printf 'SKIP  W55 live battery (real files of other users, real user namespaces): %s\n' "$LIVE_SKIP"; return
    fi
    run="$LIVE_ROOT/r.$RANDOM.$RANDOM"
    mkdir -m 0755 -- "$run" && cp -- "$1/pi_frontmatter.py" "$run/pf.py" && cp -- "$SANDBOX/live_case.py" "$run/live_case.py" \
        && chmod 0644 -- "$run/pf.py" "$run/live_case.py" || { echo "FAIL  W55 live battery: run directory not made"; return; }
    out="$(timeout 300 podman unshare bash "$SANDBOX/live.sh" "$run" 2>&1)"
    python3 "$SANDBOX/live_judge.py" <<<"$out"
    case "$run" in "$LIVE_ROOT"/r.?*) rm -rf -- "${run:?}" ;; esac
}
live_probe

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

# run_all TOOLDIR: every battery, each run with its OWN TMPDIR inside the sandbox (review round 5,
# F8: a mutant that makes its temp file in TMPDIR, killed before it cleans up, left one outside the
# sandbox). WTMP: no writer temp file is left in that TMPDIR.
run_all() {
    local wt="$SANDBOX/tmp.$RANDOM.$RANDOM" left
    mkdir -p -- "$wt"
    TMPDIR="$wt" lib_run "$1"; TMPDIR="$wt" tool_run "$1"; live_run "$1"
    left="$(find "$wt" -maxdepth 1 -name '.pi_frontmatter.*' -printf '%f ' 2>/dev/null)"
    if [[ -z "$left" ]]; then echo "PASS  WTMP no writer temp file left in the batteries' TMPDIR"
    else echo "FAIL  WTMP writer temp files left in the batteries' TMPDIR: $left"; fi
}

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

if [[ $MUTANTS -ne 2 ]]; then tally "" <<<"$(run_all "$TOOLDIR")"; fi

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
KILLED=0; SURVIVED=0; UNBUILT=0; RECORDED=0; UNTESTED=0; EXPECT=""; EQUIV=""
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
# The driver is ENVIRONMENT-PROOF (review round 5, item 7): mutants run in batches of BATCH, and an
# unmutated copy (the control) runs before and after each batch in the same environment. A kill
# counts only when the killing check PASSED in both controls; a check that did not pass unmutated
# says nothing about the mutant (UNTESTED). A closing control that fails voids its batch: a FAIL
# line, and every mutant of the batch is UNTESTED. The opening control of a batch is the closing
# control of the one before (the identity control for the first).
BATCH="${FMW_MUTANT_BATCH:-12}"; QN=0; BATCH_NO=0; CTL_OPEN=""
Q_NAME=(); Q_FILE=(); Q_OLD=(); Q_NEW=(); Q_MODE=(); Q_WANT=(); Q_EQV=(); M_OLDS=()
kill_mutant() { # kill_mutant NAME FILE OLD NEW [all]   (preceded by expect IDS or equivalent REASON)
    local want="$EXPECT" eqv="$EQUIV"
    EXPECT=""; EQUIV=""
    if [[ -z "$want" && -z "$eqv" ]]; then
        UNBUILT=$((UNBUILT+1)); bad "X mutant has no 'expect IDS' or 'equivalent REASON' line before it: $1"; return
    fi
    [[ "$2" == "$M" ]] && M_OLDS+=("$3")
    Q_NAME[QN]="$1"; Q_FILE[QN]="$2"; Q_OLD[QN]="$3"; Q_NEW[QN]="$4"; Q_MODE[QN]="${5:-}"; Q_WANT[QN]="$want"; Q_EQV[QN]="$eqv"
    QN=$((QN+1))
    if [[ $QN -ge $BATCH ]]; then flush_batch; fi
}
passed_in() { # passed_in OUTPUT ID: the check ID printed PASS in OUTPUT
    awk -v id="$2" '$1=="PASS" && $2==id {f=1} END {exit !f}' <<<"$1"
}
flush_batch() {
    local i md out ids hit ran skipped name want eqv envfail cand ctl_close void="" outs=()
    [[ $QN -gt 0 ]] || return 0
    BATCH_NO=$((BATCH_NO+1))
    for ((i = 0; i < QN; i++)); do
        md="$SANDBOX/mut.$RANDOM.$RANDOM"; copy_tools "$md"
        if ! mutate "$TOOLDIR/${Q_FILE[i]}" "$md/${Q_FILE[i]}" "${Q_OLD[i]}" "${Q_NEW[i]}" ${Q_MODE[i]} 2>"$SANDBOX/mut.err"; then
            outs[i]="UNBUILT $(cat "$SANDBOX/mut.err")"
        else
            outs[i]="$(run_all "$md" 2>&1)"
        fi
    done
    ctl_close="$(run_all "$IDC" 2>&1)"
    if grep -q '^FAIL' <<<"$ctl_close" || ! grep -q '^PASS  WEND ' <<<"$ctl_close"; then
        void="$(grep -m 3 '^FAIL' <<<"$ctl_close" | tr '\n' ' ')"
        bad "X batch $BATCH_NO voided: its closing control (unmutated copy) failed (${void:-no WEND}); its $QN mutants are UNTESTED"
    fi
    for ((i = 0; i < QN; i++)); do
        name="${Q_NAME[i]}"; want="${Q_WANT[i]}"; eqv="${Q_EQV[i]}"; out="${outs[i]}"
        if [[ "$out" == UNBUILT* ]]; then UNBUILT=$((UNBUILT+1)); bad "X mutant could not be built: $name (${out#UNBUILT })"; continue; fi
        if [[ -n "$void" ]]; then UNTESTED=$((UNTESTED+1)); skip "X mutant UNTESTED (batch $BATCH_NO voided): $name"; continue; fi
        # ids that failed under the mutant AND passed in both controls: only these are the mutant's effect
        ids=""; envfail=""
        for cand in $(awk '$1=="FAIL"{print $2}' <<<"$out" | sort -u); do
            if passed_in "$CTL_OPEN" "$cand" && passed_in "$ctl_close" "$cand"; then ids+="$cand "; else envfail+="$cand "; fi
        done
        if [[ -n "$eqv" ]]; then
            if [[ -z "$ids" ]]; then RECORDED=$((RECORDED+1)); ok "X mutant recorded as equivalent, survives as stated: $name ($eqv)${envfail:+ [not counted, not PASS in a control: $envfail]}"
            else bad "X mutant recorded as equivalent was KILLED (failing: $ids): the recorded reason is wrong: $name"; fi
            continue
        fi
        hit=""
        for cand in $ids; do
            if [[ "$cand" =~ ^($want)$ ]]; then hit="$(awk -v id="$cand" '$1=="FAIL" && $2==id {print; exit}' <<<"$out")"; break; fi
        done
        # A killer that printed SKIP (and no expected id printed PASS or FAIL) did not run here: the
        # mutant is UNTESTED, never counted as killed and never as survived (review round 3, F11).
        ran="$(awk -v re="^($want)\$" '($1=="PASS" || $1=="FAIL") && $2 ~ re {print; exit}' <<<"$out")"
        skipped="$(awk -v re="^($want)\$" '$1=="SKIP" && $2 ~ re {print; exit}' <<<"$out")"
        if [[ -n "$hit" ]]; then KILLED=$((KILLED+1)); ok "X mutant killed: $name [by ${hit#FAIL  }]"
        elif [[ -n "$(for cand in $envfail; do [[ "$cand" =~ ^($want)$ ]] && echo y; done)" ]]; then
            UNTESTED=$((UNTESTED+1)); skip "X mutant UNTESTED (its killer failed, but did not PASS in both controls of batch $BATCH_NO: $envfail): $name"
        elif [[ -z "$ran" && -n "$skipped" ]]; then UNTESTED=$((UNTESTED+1)); skip "X mutant UNTESTED (killer skipped): $name [${skipped#SKIP  }]"
        elif [[ -z "$ran" ]]; then SURVIVED=$((SURVIVED+1)); bad "X mutant SURVIVED (expected FAIL of $want; the killer printed nothing: it did not run; failed only: ${ids:-none}): $name"
        elif [[ -n "$ids" ]]; then SURVIVED=$((SURVIVED+1)); bad "X mutant SURVIVED (expected FAIL of $want; failed only: $ids): $name"
        else SURVIVED=$((SURVIVED+1)); bad "X mutant SURVIVED (expected FAIL of $want; no check failed): $name"; fi
    done
    CTL_OPEN="$ctl_close"
    if [[ -z "$void" ]]; then ok "X batch $BATCH_NO: $QN mutants between two passing controls"; fi
    QN=0; Q_NAME=(); Q_FILE=(); Q_OLD=(); Q_NEW=(); Q_MODE=(); Q_WANT=(); Q_EQV=()
}

# Census (review round 5, item 7, §11.4.201(7)(b), §11.4.273): every statement of the writer's
# functions (from _read_bytes up to _main) must lie inside the OLD text of at least one mutant, or be
# listed in the census exemptions with its reason. Control needles: a synthetic function added to
# the source must come out uncovered, and a statement known to be mutated (C43) must come out
# covered; an exemption that matches no statement is stale and FAILs.
census() {
    local olds="$SANDBOX/census.olds" o
    : > "$olds"
    for o in "${M_OLDS[@]}"; do printf '%s\0' "$o" >> "$olds"; done
    python3 - "$TOOLDIR/$M" "$olds" "$SCRIPT_DIR/test_pi_frontmatter_writer.census" <<'PY'
import ast, sys
src_path, olds_path, ex_path = sys.argv[1:4]
real = open(src_path, encoding="utf-8").read()
olds = [o for o in open(olds_path, encoding="utf-8").read().split("\0") if o]
ex = {}
for line in open(ex_path, encoding="utf-8").read().splitlines():
    if line.strip() and not line.startswith("#"):
        key, _, why = line.partition("\t#")
        func, _, text = key.partition(": ")
        ex[(func.strip(), text.strip())] = why.strip()
NEEDLE = "def _census_needle():\n    census_needle_value = 1\n    return census_needle_value\n\n\n"


def uncovered(src):
    tree = ast.parse(src)
    names = [n.name for n in tree.body if isinstance(n, ast.FunctionDef)]
    start, stop = names.index("_read_bytes"), names.index("_main")
    spans = []
    for o in olds:
        i = src.find(o)
        while i >= 0:
            a = src.count("\n", 0, i) + 1
            spans.append((a, a + o.count("\n")))
            i = src.find(o, i + 1)
    lines = src.splitlines()
    out, every = [], []
    for f in tree.body:
        if not isinstance(f, ast.FunctionDef) or f.name not in names[start:stop]:
            continue
        for node in ast.walk(f):
            if not isinstance(node, ast.stmt) or node is f:
                continue
            if isinstance(node, ast.Expr) and isinstance(node.value, ast.Constant) and isinstance(node.value.value, str):
                continue
            item = (f.name, lines[node.lineno - 1].strip())
            every.append(item)
            if not any(a <= node.lineno <= b for a, b in spans):
                out.append(item)
    return sorted(set(out)), set(every)


unc, every = uncovered(real)
needled, _ = uncovered(real.replace("def _main", NEEDLE + "def _main", 1))
needle_ok = ("_census_needle", "census_needle_value = 1") in needled
known_ok = ("_special_bits_lost", "lost = mode & stat.S_ISUID") in every and \
    ("_special_bits_lost", "lost = mode & stat.S_ISUID") not in unc
open_ = [u for u in unc if u not in ex]
stale = [k for k in ex if k not in every]
covered = len(every) - len(unc)
good = needle_ok and known_ok and not open_ and not stale
print("%s  XCENSUS writer statements: %d, inside a mutant's OLD text %d, exempted with a reason %d, uncovered and not"
      " exempted %d, stale exemptions %d; needles: synthetic function uncovered %s, C43 line covered %s%s"
      % ("PASS" if good else "FAIL", len(every), covered, len(unc) - len(open_), len(open_), len(stale), needle_ok,
         known_ok, "".join(" | uncovered %s: %s" % u for u in open_) + "".join(" | stale %s: %s" % k for k in stale)))
PY
}

if [[ $MUTANTS -eq 2 ]]; then  # --census-only: the census alone (no battery, no mutant is run)
    M=pi_frontmatter.py; B=backfill_md_metadata.py; SC=doc_header_scaffold.py; BU=doc_revision_bump.sh
    flush_batch() { QN=0; Q_NAME=(); Q_FILE=(); Q_OLD=(); Q_NEW=(); Q_MODE=(); Q_WANT=(); Q_EQV=(); }
    # shellcheck disable=SC1090
    source "$SCRIPT_DIR/test_pi_frontmatter_writer.mutants"
    tally "" <<<"$(census)"
fi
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
        CTL_OPEN="$idc_out"
        # shellcheck disable=SC1090
        source "$SCRIPT_DIR/test_pi_frontmatter_writer.mutants"
        flush_batch
        tally "" <<<"$(census)"
    fi
    printf 'mutants: killed %d  survived %d  unbuilt %d  recorded-equivalent %d  untested %d\n' "$KILLED" "$SURVIVED" "$UNBUILT" "$RECORDED" "$UNTESTED"
fi

printf '\npassed: %d  failed: %d  skipped: %d\n' "$PASS" "$FAIL" "$SKIP"
if [[ $FAIL -eq 0 ]]; then echo "RESULT: PASS"; exit 0; fi
echo "RESULT: FAIL"; exit 1
