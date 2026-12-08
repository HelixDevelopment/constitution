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
#
#   Checks (each prints PASS, FAIL or SKIP with its reason):
#     W1..W30  library: byte-exact splice (CR LF, bare-LF-free output, invalid UTF-8 kept),
#              frontmatter-change refusal, concurrent edit refused, snapshot forgery refused,
#              read-back mismatch refused, hard link and inode kept, symlink kept, mode,
#              group, extended attribute and ACL kept, temp file removed on failure,
#              cross-file-system TMPDIR, in-place failure restores the old bytes, fsync of
#              the file and of the directory (strace, control-needled), the atomic replace
#              of a single-link file, and the byte writer's --commit command line.
#     T1..T9   tools: the same properties through backfill --apply, scaffold --apply and the
#              bump, plus the reviewer's N7 (indented ToC in frontmatter), N14 (exit
#              precedence), N15/N16 (an OSError write failure is reported, not a traceback)
#              and a concurrent edit during a real tool run.
#     X*       paired mutations (§1.1): every mutant MUST be killed by the batteries above.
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
#   setfacl/getfacl (W17), a second group of the current user (W15), /dev/shm on another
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
PY

# ---- library battery ----------------------------------------------------------------------
cat > "$SANDBOX/lib.py" <<'PY'
import importlib.util, os, shutil, stat, subprocess, sys

tooldir, work = sys.argv[1], sys.argv[2]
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

# W14 mode bits kept.
d, p = fresh(FM, mode=0o604)
s = read_doc(p)
r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
emit(r is None and stat.S_IMODE(os.stat(p).st_mode) == 0o604, "W14 mode 0604 kept (%s, mode %o)" % (r, stat.S_IMODE(os.stat(p).st_mode)))

# W15 group kept (needs a second group of this user).
d, p = fresh(FM)
alt = [g for g in os.getgroups() if g != os.stat(p).st_gid]
if not alt:
    skip("W15 group kept: this user has no second group")
else:
    os.chown(p, -1, alt[0])
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    emit(r is None and os.stat(p).st_gid == alt[0], "W15 group %d kept (%s, now %d)" % (alt[0], r, os.stat(p).st_gid))

# W16 extended attribute kept.
d, p = fresh(FM)
try:
    os.setxattr(p, "user.fmw", b"keep")
except OSError as exc:
    skip("W16 xattr kept: user xattrs not supported here (%s)" % exc)
else:
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    try:
        got = os.getxattr(p, "user.fmw")
    except OSError:
        got = None
    emit(r is None and got == b"keep", "W16 user xattr kept (%s, %r)" % (r, got))

# W17 ACL kept.
d, p = fresh(FM)
uid = str(os.getuid())
if shutil.which("setfacl") is None or shutil.which("getfacl") is None:
    skip("W17 ACL kept: setfacl/getfacl not installed")
elif subprocess.run(["setfacl", "-m", "u:%s:r--" % uid, p], capture_output=True).returncode != 0:
    skip("W17 ACL kept: setfacl refused on this file system")
else:
    before = subprocess.run(["getfacl", "-n", "-p", p], capture_output=True, text=True).stdout
    s = read_doc(p)
    r = guarded(p, s, s.text.replace("# T\n", "# T\n" + HDR, 1))
    after = subprocess.run(["getfacl", "-n", "-p", p], capture_output=True, text=True).stdout
    emit(r is None and ("user:%s:r--" % uid) in after and after == before, "W17 ACL entry kept (%s)" % r)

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

lib_run() { python3 "$SANDBOX/lib.py" "$1" "$SANDBOX/lib.$RANDOM.$RANDOM"; }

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
KILLED=0; SURVIVED=0; UNBUILT=0
kill_mutant() { # kill_mutant NAME FILE OLD NEW [all]
    local name="$1" file="$2" old="$3" new="$4" mode="${5:-}" md="$SANDBOX/mut.$RANDOM.$RANDOM" out f
    mkdir -p "$md"
    for f in pi_frontmatter.py backfill_md_metadata.py doc_header_scaffold.py doc_revision_bump.sh; do cp -p -- "$TOOLDIR/$f" "$md/$f"; done
    if ! mutate "$TOOLDIR/$file" "$md/$file" "$old" "$new" $mode 2>"$SANDBOX/mut.err"; then
        UNBUILT=$((UNBUILT+1)); bad "X mutant could not be built: $name ($(cat "$SANDBOX/mut.err"))"; return
    fi
    out="$(run_all "$md" 2>&1)"
    if grep -q '^FAIL' <<<"$out"; then KILLED=$((KILLED+1)); ok "X mutant killed: $name"
    else SURVIVED=$((SURVIVED+1)); bad "X mutant SURVIVED: $name"; fi
}

if [[ $MUTANTS -eq 1 ]]; then
    M=pi_frontmatter.py; B=backfill_md_metadata.py; SC=doc_header_scaffold.py; BU=doc_revision_bump.sh
    # shellcheck disable=SC1090
    source "$SCRIPT_DIR/test_pi_frontmatter_writer.mutants"
    printf 'mutants: killed %d  survived %d  unbuilt %d\n' "$KILLED" "$SURVIVED" "$UNBUILT"
fi

printf '\npassed: %d  failed: %d  skipped: %d\n' "$PASS" "$FAIL" "$SKIP"
if [[ $FAIL -eq 0 ]]; then echo "RESULT: PASS"; exit 0; fi
echo "RESULT: FAIL"; exit 1
