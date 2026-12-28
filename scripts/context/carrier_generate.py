#!/usr/bin/env python3
"""carrier_generate.py — generate the thin governance carriers and move between carrier forms (WP5b).

Purpose
    Context-efficiency plan (docs/superpowers/plans/2026-12-24-context-efficiency.md, WP5b, section 2.6).
    A governance carrier (CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md) has a declared form in
    config/carrier_forms.tsv:
      full   the root file IS the full text; carriers/full/<STEM>.full.md is a symbolic link to it
      core   generated thin root file: header + L0 core + L1 index; carriers/full/<STEM>.full.md is the
             real file holding the full text
      cards  as core, plus every L2 card (progressive/cards.json, verbatim)
    This tool derives the thin text as a pure function of progressive/core.md, progressive/index.md and
    progressive/cards.json (themselves generated from Constitution.md by build_layers.py), and moves a
    checkout between forms across the four carriers with a journal, so an interrupted run never loses the
    full text. This pull request ships the tool only: no committed carrier is switched (the flip is WP9).
    Run it on a scratch clone to see the thin form.

Usage
    carrier_generate.py --form full|core|cards --carrier NAME|all  (--write | --check | --emit DIR)
                        [--root DIR] [--skip-layer-check] [--accept-full-change] [--accept-root-change]
    carrier_generate.py --abandon-journal [--root DIR]
    Exactly one of --write, --check, --emit, --abandon-journal; each option at most once; anything else is a usage error (64).
      --check    exit 0 when the root files and config/carrier_forms.tsv already are in the target form;
                 1 on drift; nothing is written. It also fails when a full text is empty, looks like a
                 generated thin file, is not a regular file (thin forms) or is not the link back to the root
                 (form full), and when a full text differs from the sha256 recorded by the last write
                 (unless --accept-full-change).
      --emit DIR write the thin text of the target form (core|cards) to DIR/<NAME>. DIR must not be, or
                 resolve to, the repository root, nor the root of a git work tree or of a tree with this tool's
                 layout (another checkout, a submodule). An existing target is overwritten ONLY when it is a
                 regular file whose bytes are EXACTLY a thin text this checkout generates (core or cards); a
                 generated file with an operator note, a stale one, a symbolic link, a full text, a file of
                 another checkout or anything else is refused and nothing is written. The replace is a
                 compare-and-swap against the bytes that were checked. --emit does not read the checkout's
                 journal.
      --abandon-journal  move a journal that cannot be rolled back (for example after an edit it refuses to
                 overwrite) to <git-dir>/helix-carrier-backups/<time>-<pid>-abandoned/ with one rename and exit
                 0; nothing is deleted or restored, and that directory is NEVER pruned (it may hold the only
                 copy of a full text: <NAME>.fulltext).
      --write    switch the selected carriers to the target form, update carrier_forms.tsv and record the
                 sha256 of each full text. See "Data safety".
      --accept-full-change  accept that a full text differs from the recorded sha256 (a deliberate edit).
      --accept-root-change  (--write only) a thin root file (core or cards) whose bytes are neither the thin text of its
                 declared form now nor the root text this clone's last write recorded (an operator note, a hand edit,
                 or stale text in a clone with no record) is REFUSED by --write (exit 1, the file named); with this
                 flag it is replaced after a copy was put in <git-dir>/helix-carrier-backups/<time>-<pid>-replaced/
                 (never pruned). A stale generated file of this clone is regenerated without the flag.
    NAME is a carrier file name (CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md) or `all`.

Data safety (--write): compare-and-swap
    The invariant: no byte of a carrier, a full text or the declaration is replaced unless the file's current
    content is a state the journal knows (its old or its new sha256, or the expected link), checked as late as
    possible and on the file that was actually displaced.
    1. The exclusive lock (flock, exit 75 when busy) is taken before anything is read and held for the whole
       span plan, journal, write, retire. --abandon-journal takes it too.
    2. PLAN (read-only): the declared form agrees with the files (a root declared `full` that looks like a
       generated thin file is refused), every full text is non-empty, not thin and equal to its recorded
       sha256, enough free space. What was read (sha256 or link target of the declaration, of every root file
       and of every full-text path) is the SNAPSHOT.
    3. JOURNAL: every file is read again and must equal the snapshot; an edit made in between is refused
       (exit 1, "nothing was changed, your edit is intact") and the half-written journal dropped. Then a byte
       copy of every root carrier, real full-text file and the declaration is written under the git
       directory (helix-carrier-journal/) with journal.json (sha256, size, mode); copies are read back.
    4. REPLACE: before every replace ALL covered files must be in a journalled state; the replace is
       renameat2(RENAME_EXCHANGE) (RENAME_NOREPLACE when the target is absent): new and old file swap in one
       step and the DISPLACED file is compared again; an edit made after the check is put back (exchange
       undone). The temp name then holds the displaced file and is deleted only after its bytes were proven to
       be a journalled state; after an undo the temp file must be our own new text, otherwise it is KEPT and
       named in the error. SIGINT, SIGTERM and SIGHUP are held back across the exchange and that proof.
       Limits that stay (nothing in user space can close them): without renameat2 (old kernel or libc,
       HELIX_CARRIER_GENERATE_NO_EXCHANGE=1) the replace is a plain atomic rename after a stderr NOTE and an
       edit within microseconds of it can be lost; with or without renameat2 a writer that already held the old
       file open (an editor that keeps the file open, a process appending through an open file handle) writes
       into the displaced file and its bytes are not seen; owner, ACLs and extended attributes of a replaced
       file are not preserved (the mode is).
    5. Order: the four full-text files first (read back), then the root carriers, then the links (form full),
       then the declaration, then the post-check (scripts/gates/lib/carrier_body.sh --check) and a read-back;
       only then the sha256 record is updated and the journal retired.
    6. Messages are truthful: a refusal after this run already replaced files says which ones (their old
       bytes are in the journal); "Nothing was overwritten by this run" appears only when that is true.
    7. Any failure, including SIGINT, SIGTERM and SIGHUP, rolls back from the journal (each copy verified
       before use, each restored file after, each restore a compare-and-swap). A rollback that cannot finish
       leaves the journal and says so. A file in a state the journal does not know (a later edit, a git
       checkout, newer canon) is refused: exit 2, the file named, the journal kept. What a rollback replaces
       is first copied to <git-dir>/helix-carrier-backups/<journal time>-<pid>-rollback/ (one directory per
       journal). Resolve a refusal by putting the file back in a known state, or --abandon-journal.
    8. A run killed without cleanup (SIGKILL, power loss) leaves the journal; the next --write rolls back to
       the recorded state first, then continues; --check reports it (exit 2). A journal that cannot be
       verified is never used and never deleted. A finished or undone run retires its journal by ONE rename
       of the directory into helix-carrier-backups/ (kinds done, undone, rollback: the newest 3 of EACH kind
       are kept; abandoned, leftover and replaced directories are never pruned; across file systems the copies are
       copied and verified first). A directory without journal.json is removed by the next --write.
    9. Temp files .<name>.cg-<16 hex> left by a killed run are removed by the next --write; one whose bytes
       are not a journalled state is first copied to helix-carrier-backups/<time>-<pid>-leftover/ (never
       pruned). --check only reports them on stderr.
    Temporary files are created exclusively (O_EXCL, O_NOFOLLOW, random names) next to their target.

Rules (§11.4.157 as amended by WP5a)
    - A move that takes a carrier away from `full`, or back to it, must cover all four carriers (--carrier all).
      A move between core and cards may be per carrier. A tree whose carriers are partly full is refused.
    - Unless --skip-layer-check, build_layers.py --check must pass first: a stale layer set would make a
      stale thin carrier.
    - The thin text holds no date, revision, session id or host path; running twice gives the same bytes.
    - Thin text size must fit config/context/layer_limits.json (core_form_limit_bytes / cards_form_limit_bytes);
      a move to `full` does not read that file.

Exit codes
    0 done / in the target form   1 --check drift, or a refused move (lockstep, size limit, free space,
    a precondition of Data safety 1)   2 an unreadable or inconsistent input, an interrupted-run journal found
    by --check, or a write that failed and was undone   64 usage   75 another run holds the lock

Env (test hooks, never set in production): HELIX_CARRIER_GENERATE_FAIL_AFTER=N fails after N root carriers
    were written; HELIX_CARRIER_GENERATE_FAIL_AFTER_FULL=1 fails after the four full texts were written, before
    any root carrier; HELIX_CARRIER_GENERATE_KILL_AFTER=N sends SIGKILL to itself after N root carriers;
    HELIX_CARRIER_GENERATE_PAUSE_FILE=PATH creates PATH after the first root carrier and waits up to 60 s
    (or until PATH.go exists); HELIX_CARRIER_GENERATE_PAUSE_BEFORE=1 creates PATH before the first root
    carrier is written instead (same wait).
    HELIX_CARRIER_GENERATE_PAUSE_AT=POINT[,POINT] with HELIX_CARRIER_GENERATE_PAUSE_DIR=DIR stops at a named
    point (plan-done, journal-start, journal-mid, before-links, before-declaration, replace:<file>,
    link:<file>) by creating DIR/<point>.paused and waiting up to 60 s for DIR/<point>.go (`/` and `:` in
    the point become `_`); HELIX_CARRIER_GENERATE_NO_EXCHANGE=1 uses a plain rename instead of renameat2;
    HELIX_CARRIER_GENERATE_FAIL_ROLLBACK=1 makes every restore step of a rollback fail;
    HELIX_CARRIER_GENERATE_CORRUPT_ROLLBACK=1 changes CLAUDE.md after the restore, before the read-back;
    HELIX_CARRIER_GENERATE_DEBUG=1 prints a traceback for an unexpected error.
Side effects: --write rewrites the four root carriers, carriers/full/*.full.md, config/carrier_forms.tsv and,
    under the git directory, helix-carrier-state.json, helix-carrier-generate.lock and (during a write)
    helix-carrier-journal/.
Deps: python3 standard library, bash (post-check), scripts/context/build_layers.py.
Classification: universal (§11.4.17).
"""
import ctypes
import errno
import fcntl
import hashlib
import json
import os
import re
import secrets
import signal
import subprocess
import sys
import time

CARRIERS = ["CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md"]
FORMS = ("full", "core", "cards")
THIN_MARKER = b"> Generated thin carrier (form: "
JOURNAL_DIR = "helix-carrier-journal"
STATE_FILE = "helix-carrier-state.json"
LOCK_FILE = "helix-carrier-generate.lock"
BACKUP_DIR = "helix-carrier-backups"
KEEP_BACKUPS = 3


class Refused(Exception):
    """A precondition does not hold; nothing was changed (exit 1)."""


class Broken(Exception):
    """An unreadable or inconsistent input, or a failed write that was undone (exit 2)."""


class Busy(Exception):
    """Another run holds the lock (exit 75)."""


class Changed(Broken):
    """A file was found in a state the journal does not know at the moment it was about to be replaced (a later
    edit, a git checkout, newer canon text). The file was NOT replaced (exit 2)."""


class Interrupted(BaseException):
    """SIGINT, SIGTERM or SIGHUP arrived."""


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_bytes(path):
    try:
        with open(path, "rb") as fh:
            return fh.read()
    except OSError as exc:
        raise Broken("cannot read %s: %s" % (path, exc))


def stem(name):
    return name[:-3]


def full_rel(name):
    return "carriers/full/%s.full.md" % stem(name)


def looks_thin(data):
    return THIN_MARKER in data[:400]


def real(path):
    return os.path.realpath(path)


def fingerprint(path):
    """The state of a path as one comparable string: `absent`, `link:<target>`, `sha:<sha256>` (regular file),
    `other` (a directory, device ...) or `unreadable`. Never follows a symbolic link."""
    try:
        if os.path.islink(path):
            return "link:" + os.readlink(path)
        if not os.path.lexists(path):
            return "absent"
        if not os.path.isfile(path):
            return "other"
        with open(path, "rb") as fh:
            return "sha:" + sha(fh.read())
    except OSError:
        return "unreadable"


def inside(root, path):
    r = real(root)
    p = real(path)
    return p == r or p.startswith(r.rstrip("/") + "/")


# ------------------------------------------------------------------ declaration
def parse_forms(root, snap=None):
    """Return (lines, {name: form}) of config/carrier_forms.tsv; every carrier needs exactly one row. When `snap`
    is given, the sha256 of the bytes that were parsed is recorded in snap["cfg"]."""
    path = os.path.join(root, "config", "carrier_forms.tsv")
    raw = read_bytes(path)
    if snap is not None:
        snap["cfg"] = "sha:" + sha(raw)
    text = raw.decode("utf-8")
    lines = text.split("\n")
    forms = {}
    for ln in lines:
        if not ln or ln.startswith("#"):
            continue
        cols = ln.split("\t")
        if len(cols) != 3:
            raise Broken("%s: a row without 3 TAB columns: %r" % (path, ln))
        if cols[0] in forms:
            raise Broken("%s: duplicate row for %s" % (path, cols[0]))
        if cols[1] not in FORMS:
            raise Broken("%s: unknown form %r for %s" % (path, cols[1], cols[0]))
        if cols[2] != full_rel(cols[0]):
            raise Broken("%s: %s must declare %s, not %s" % (path, cols[0], full_rel(cols[0]), cols[2]))
        forms[cols[0]] = cols[1]
    missing = [c for c in CARRIERS if c not in forms]
    if missing:
        raise Broken("%s: no row for %s" % (path, ", ".join(missing)))
    extra = [c for c in forms if c not in CARRIERS]
    if extra:
        raise Broken("%s: row(s) for non-carrier %s" % (path, ", ".join(extra)))
    return lines, forms


def render_forms(lines, forms):
    out = []
    for ln in lines:
        if ln and not ln.startswith("#"):
            cols = ln.split("\t")
            ln = "\t".join([cols[0], forms[cols[0]], cols[2]])
        out.append(ln)
    return "\n".join(out).encode("utf-8")


# ------------------------------------------------------------------ thin text
def thin_text(root, name, form):
    """The thin carrier text: a pure function of the three generated layer files."""
    core = read_bytes(os.path.join(root, "progressive", "core.md")).decode("utf-8")
    index = read_bytes(os.path.join(root, "progressive", "index.md")).decode("utf-8")
    head = (
        "# Helix Constitution — Universal %s\n\n"
        "> Generated thin carrier (form: %s). Do not edit; regenerate with scripts/context/carrier_generate.py.\n"
        "> The full text of every anchor is at `%s`; canon is `Constitution.md`.\n\n"
    ) % (name, form, full_rel(name))
    body = head + core.rstrip("\n") + "\n\n" + index.rstrip("\n") + "\n"
    if form == "cards":
        cards = read_bytes(os.path.join(root, "progressive", "cards.json")).decode("utf-8")
        body += "\n## L2 cards\n\nOne card per anchor, verbatim from canon (progressive/cards.json).\n\n" \
                + cards.rstrip("\n") + "\n"
    return body.encode("utf-8")


def load_limits(root):
    try:
        return json.loads(read_bytes(os.path.join(root, "config", "context", "layer_limits.json")).decode("utf-8"))
    except ValueError as exc:
        raise Broken("config/context/layer_limits.json is not valid JSON: %s" % exc)


def layer_check(root):
    script = os.path.join(root, "scripts", "context", "build_layers.py")
    r = subprocess.run([sys.executable, "-I", script, "--check",
                        "--source", os.path.join(root, "Constitution.md"),
                        "--out", os.path.join(root, "progressive"),
                        "--config", os.path.join(root, "config", "context")],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise Broken("build_layers.py --check failed (rc %d): %s" % (r.returncode, (r.stdout + r.stderr).strip()[-300:]))


# ------------------------------------------------------------------ safe file writes
def fsync_dir(d):
    fd = os.open(d, os.O_RDONLY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def tmp_name(path):
    d, b = os.path.split(path)
    return os.path.join(d, ".%s.cg-%s" % (b, secrets.token_hex(8)))


RENAME_NOREPLACE = 1
RENAME_EXCHANGE = 2
_LIBC = []


def _renameat2(src, dst, flags):
    """renameat2(2) through libc. Raises AttributeError when libc has no renameat2, OSError on failure."""
    if not _LIBC:
        _LIBC.append(ctypes.CDLL(None, use_errno=True))
    fn = _LIBC[0].renameat2
    fn.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    if fn(-100, os.fsencode(src), -100, os.fsencode(dst), flags) != 0:
        e = ctypes.get_errno()
        raise OSError(e, os.strerror(e), dst)


def pause_point(name):
    """Test hook (never set in production): HELIX_CARRIER_GENERATE_PAUSE_AT lists point names; at a listed
    point the run creates $HELIX_CARRIER_GENERATE_PAUSE_DIR/<name>.paused and waits up to 60 s for <name>.go."""
    at = os.environ.get("HELIX_CARRIER_GENERATE_PAUSE_AT")
    d = os.environ.get("HELIX_CARRIER_GENERATE_PAUSE_DIR")
    if not at or not d or name not in at.split(","):
        return
    safe = name.replace("/", "_").replace(":", "_")
    with open(os.path.join(d, safe + ".paused"), "w") as fh:
        fh.write("paused\n")
    for _ in range(600):
        if os.path.exists(os.path.join(d, safe + ".go")):
            return
        time.sleep(0.1)


def unknown_msg(path, cur):
    return ("%s has content that the journal does not know (%s): it was NOT replaced" % (path, cur))


_SIGS = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)


def swap_in(tmp, path, expect, label, keep, on_swap=None, on_undo=None):
    """Put the finished temp file at `path`.
    expect None: plain atomic rename (files nobody else owns: the journal copies, the state file, --emit into
    a new directory). Otherwise COMPARE-AND-SWAP: the current state of `path` must be one of `expect` (see
    fingerprint()), checked now and then again on the file that was actually displaced:
      1. the state is read and compared (a refusal here changes nothing);
      2. the temp file and `path` are EXCHANGED with one renameat2(RENAME_EXCHANGE) (or, when the path is
         absent, linked in with RENAME_NOREPLACE);
      3. the displaced file (now at the temp name) is compared again; when it is not a state the journal knows
         (an edit made between 1 and 2) the exchange is undone and the edit is back at `path`.
    From the exchange on, the temp name holds the DISPLACED file: it is added to `keep` at once and taken out
    again only after its bytes were proven to be a journalled state (or, after an undo, to be our own new file).
    A displaced file that is not proven stays on disk (the error names it) and the next --write copies it to a
    never-pruned directory. SIGINT, SIGTERM and SIGHUP are held back from just before the exchange until that
    proof is done, so a signal can neither skip the check nor delete the temp file in between.
    Where renameat2 is not available (an old kernel or libc, a file system without it, or
    HELIX_CARRIER_GENERATE_NO_EXCHANGE=1) step 2 is a plain rename and a window of microseconds between 1 and 2
    stays open; the tool says so once on stderr. Even with renameat2 a writer that already held the old file
    OPEN writes into the displaced file, and that is not detectable from here."""
    if expect is None:
        os.replace(tmp, path)
        return
    cur = fingerprint(path)
    if cur not in expect:
        raise Changed(unknown_msg(path, cur.split(":")[0]))
    pause_point(label)
    own = fingerprint(tmp)
    cas = os.environ.get("HELIX_CARRIER_GENERATE_NO_EXCHANGE") != "1"
    held = signal.pthread_sigmask(signal.SIG_BLOCK, _SIGS)
    try:
        if cas:
            try:
                _renameat2(tmp, path, RENAME_NOREPLACE if cur == "absent" else RENAME_EXCHANGE)
            except AttributeError:
                cas = False
            except OSError as exc:
                if exc.errno in (errno.ENOSYS, errno.EINVAL, errno.EOPNOTSUPP):
                    cas = False
                elif exc.errno in (errno.EEXIST, errno.ENOENT):
                    raise Changed("%s changed while it was being replaced (%s): it was NOT replaced"
                                  % (path, exc.strerror))
                else:
                    raise
        if not cas:
            if not getattr(swap_in, "noted", False):
                swap_in.noted = True
                print("carrier_generate: NOTE: renameat2 is not available here: the last check before a replace is "
                      "a plain read, so an edit made within microseconds of the replace can still be lost",
                      file=sys.stderr)
            os.replace(tmp, path)
            if on_swap:
                on_swap()
            return
        if on_swap:
            on_swap()
        if cur == "absent":
            return
        keep.append(tmp)
        displaced = fingerprint(tmp)
        if displaced in expect:
            keep.remove(tmp)
            return
        try:
            _renameat2(tmp, path, RENAME_EXCHANGE)
        except (OSError, AttributeError) as exc:
            raise Broken("%s was replaced and the file it displaced is not a state the journal knows; undoing the "
                         "replace failed (%s). The displaced file is kept as %s: copy it back over %s by hand"
                         % (path, exc, tmp, path))
        if on_undo:
            on_undo()
        back = fingerprint(tmp)
        if back == own:
            keep.remove(tmp)
            raise Changed(unknown_msg(path, displaced.split(":")[0])
                          + " (it changed within the replace itself; it was put back)")
        raise Changed(unknown_msg(path, displaced.split(":")[0])
                      + " (it changed within the replace itself; it was put back). A further edit arrived while "
                      "that was undone: the file that edit went into is kept as %s, nothing was deleted" % tmp)
    finally:
        signal.pthread_sigmask(signal.SIG_SETMASK, held)


def note_kept(exc, keep):
    """Remember on the exception which temp files were kept because they hold bytes the journal does not know, so
    the final message names them whatever else (a stop signal, a failed undo) replaced the original error."""
    if keep:
        have = getattr(exc, "kept", [])
        exc.kept = have + [k for k in keep if k not in have]


def atomic_write(path, data, mode, root=None, expect=None, on_swap=None, on_undo=None):
    """Create the file exclusively next to the target (O_EXCL, O_NOFOLLOW, random name), fsync, rename in
    (compare-and-swap against `expect`, see swap_in), fsync the directory, read back and compare. Never writes
    through a symbolic link. `on_swap` / `on_undo` tell the caller when `path` was replaced / put back."""
    d = os.path.dirname(path)
    if root is not None and not inside(root, d):
        raise Broken("%s resolves outside %s: refused" % (d, root))
    tmp = tmp_name(path)
    keep = []
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        try:
            view = memoryview(data)
            while view:
                n = os.write(fd, view)
                view = view[n:]
            os.fsync(fd)
            os.fchmod(fd, mode)
        finally:
            os.close(fd)
        swap_in(tmp, path, expect, "replace:" + os.path.basename(path), keep, on_swap, on_undo)
        fsync_dir(d)
    except BaseException as exc:
        note_kept(exc, keep)
        raise
    finally:
        if not keep:
            try:
                os.unlink(tmp)
            except OSError:
                pass
    back = read_bytes(path)
    if back != data:
        raise OSError("read-back of %s differs from what was written" % path)


def atomic_link(path, target, root=None, expect=None, on_swap=None, on_undo=None):
    d = os.path.dirname(path)
    if root is not None and not inside(root, d):
        raise Broken("%s resolves outside %s: refused" % (d, root))
    tmp = tmp_name(path)
    keep = []
    try:
        os.symlink(target, tmp)
        swap_in(tmp, path, expect, "link:" + os.path.basename(path), keep, on_swap, on_undo)
        fsync_dir(d)
    except BaseException as exc:
        note_kept(exc, keep)
        raise
    finally:
        if not keep:
            try:
                os.unlink(tmp)
            except OSError:
                pass
    if os.readlink(path) != target:
        raise OSError("read-back of link %s differs" % path)


# ------------------------------------------------------------------ context (paths, state, lock)
class Ctx:
    def __init__(self, root):
        self.root = root
        self.gitdir = self._gitdir()
        self.jdir = os.path.join(self.gitdir, JOURNAL_DIR)
        self.state_path = os.path.join(self.gitdir, STATE_FILE)
        self.lock_path = os.path.join(self.gitdir, LOCK_FILE)
        self.lock_fd = None
        self.changed = []   # files this run replaced (relative paths), for truthful messages
        self.unknown_root = {}   # thin roots with content this tool did not write, accepted by --accept-root-change
        self.snap = {}      # what plan() read: {name: {"root": fingerprint, "full": fingerprint}, "cfg": fingerprint}

    def put(self, rel, data, mode, expect=None):
        """Replace a file inside the checkout (compare-and-swap against `expect`) and record it as changed."""
        atomic_write(os.path.join(self.root, rel), data, mode, self.root, expect,
                     on_swap=lambda: self.changed.append(rel), on_undo=lambda: self._unchange(rel))

    def put_link(self, rel, target, expect=None):
        atomic_link(os.path.join(self.root, rel), target, self.root, expect,
                    on_swap=lambda: self.changed.append(rel), on_undo=lambda: self._unchange(rel))

    def _unchange(self, rel):
        if rel in self.changed:
            self.changed.remove(rel)

    def _gitdir(self):
        try:
            r = subprocess.run(["git", "-C", self.root, "rev-parse", "--show-toplevel", "--absolute-git-dir"],
                               capture_output=True, text=True, env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"),
                                                                    "HOME": os.environ.get("HOME", "/")})
            top, gd = r.stdout.split("\n")[:2]
            if r.returncode == 0 and real(top) == real(self.root) and os.path.isdir(gd):
                return gd
        except (OSError, ValueError):
            pass
        return os.path.join(self.root, ".helix-carrier")

    def lock(self, shared):
        os.makedirs(self.gitdir, exist_ok=True)
        fd = os.open(self.lock_path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
        try:
            fcntl.flock(fd, (fcntl.LOCK_SH if shared else fcntl.LOCK_EX) | fcntl.LOCK_NB)
        except OSError:
            os.close(fd)
            raise Busy("another carrier_generate run holds %s" % self.lock_path)
        self.lock_fd = fd

    def load_state(self):
        if not os.path.exists(self.state_path):
            return {}
        try:
            d = json.loads(read_bytes(self.state_path).decode("utf-8"))
            return d["carriers"]
        except (ValueError, KeyError, TypeError):
            raise Broken("%s is damaged: remove it by hand only after checking the full texts" % self.state_path)

    def save_state(self, carriers):
        os.makedirs(self.gitdir, exist_ok=True)
        data = json.dumps({"version": 1, "carriers": carriers}, indent=1, sort_keys=True).encode("utf-8") + b"\n"
        atomic_write(self.state_path, data, 0o600)


# ------------------------------------------------------------------ state inspection
def regular(path):
    """True for a regular file that is not a symbolic link."""
    return os.path.isfile(path) and not os.path.islink(path)


def abandoned_hint(ctx):
    """When --abandon-journal set copies aside, say where: they hold the full texts."""
    bd = os.path.join(ctx.gitdir, BACKUP_DIR)
    try:
        ab = sorted(d for d in os.listdir(bd) if d.endswith("-abandoned") or re.search(r"-abandoned-\d+$", d))
    except OSError:
        return ""
    if not ab:
        return ""
    return (" Copies of the full texts that --abandon-journal set aside are in %s (files <NAME>.fulltext); they are "
            "never deleted by this tool" % os.path.join(bd, ab[-1]))


def full_text(ctx, name, form, snap=None):
    """Read the full text of a carrier in its declared form, verifying it is a plausible full text. When `snap`
    is given, the state of the root file and of the full-text path that was read is recorded in snap[name]."""
    root = ctx.root
    rp = os.path.join(root, name)
    fp = os.path.join(root, full_rel(name))
    if not regular(rp):
        raise Refused("%s is not a regular file (symbolic link or missing): refusing" % name)
    rb = read_bytes(rp)
    if form == "full":
        data = rb
        if looks_thin(data):
            raise Refused("%s is declared `full` but is a generated thin file: refusing to take it as the full text "
                          "(an interrupted run? recover with the journal or restore %s).%s"
                          % (name, full_rel(name), abandoned_hint(ctx)))
        if not os.path.islink(fp) or real(fp) != real(rp):
            raise Refused("%s is declared `full` but %s is not a link to it: refusing" % (name, full_rel(name)))
        fpf = "link:" + os.readlink(fp)
    else:
        if not regular(fp):
            raise Refused("%s is declared %s but %s is not a regular file: refusing" % (name, form, full_rel(name)))
        data = read_bytes(fp)
        if looks_thin(data):
            raise Refused("the full text %s is a generated thin file: refusing.%s" % (full_rel(name), abandoned_hint(ctx)))
        if not looks_thin(rb):
            raise Refused("%s is declared %s but is not a generated thin file: refusing" % (name, form))
        fpf = "sha:" + sha(data)
    if not data.strip():
        raise Refused("the full text of %s is empty: refusing" % name)
    if snap is not None:
        snap[name] = {"root": "sha:" + sha(rb), "full": fpf}
    return data


def note_unrecorded(name):
    print("carrier_generate: NOTE: no recorded sha256 for %s (a fresh clone): a truncated or damaged full text cannot "
          "be detected until a write has recorded it (WP9 precondition: the flip is made only after the full texts "
          "were verified against canon)" % name, file=sys.stderr)


def verify_recorded(ctx, name, data, accept):
    rec = ctx.load_state().get(name)
    if rec is None:
        note_unrecorded(name)
    if rec is None or accept:
        return
    if rec.get("sha256") != sha(data):
        raise Refused("the full text of %s differs from the sha256 recorded by the last write "
                      "(%d B recorded, %d B now); if the edit is deliberate, repeat with --accept-full-change"
                      % (name, rec.get("bytes", -1), len(data)))


def check_thin_root(ctx, name, declared, state, accept_root):
    """A thin root file is regenerated without asking only when its bytes are a text this tool wrote: the thin
    text of its declared form now, or the root text recorded by this clone's last write (a stale generated
    file). Anything else (an operator note appended, a hand edit) is NOT silently overwritten: it is refused
    with the file named, or, with --accept-root-change, replaced after a copy was put in a never-pruned
    directory (see write())."""
    rb = read_bytes(os.path.join(ctx.root, name))
    known = {sha(thin_text(ctx.root, name, declared))}
    rec = state.get(name, {}).get("root_sha256")
    if rec:
        known.add(rec)
    if sha(rb) in known:
        return
    if not accept_root:
        raise Refused("%s is a generated thin file with content this tool did not write (an operator note or a hand "
                      "edit, or stale text from a clone with no record): it would be replaced and the content lost "
                      "from the checkout. Move the content to where it belongs, or repeat with --accept-root-change "
                      "to replace it after a copy was kept (never pruned) under %s"
                      % (name, os.path.join(ctx.gitdir, BACKUP_DIR)))
    ctx.unknown_root[name] = rb


def plan(ctx, forms, form, names, accept, accept_root=False):
    """For each selected carrier: the full text now, and the new root bytes and full-path action."""
    root = ctx.root
    states = [forms[c] for c in CARRIERS]
    nfull = states.count("full")
    if 0 < nfull < 4:
        raise Refused("carriers are partly full (%s): refusing to move (§11.4.157 lockstep)"
                      % ", ".join("%s=%s" % (c, forms[c]) for c in CARRIERS))
    changes_fullness = any((forms[n] == "full") != (form == "full") for n in names)
    if changes_fullness and sorted(names) != sorted(CARRIERS):
        raise Refused("a move away from or back to `full` must cover all four carriers (--carrier all)")
    limits = load_limits(root) if form != "full" else None
    out = {}
    state = ctx.load_state()
    for n in names:
        full = full_text(ctx, n, forms[n], ctx.snap)
        verify_recorded(ctx, n, full, accept)
        if forms[n] != "full":
            check_thin_root(ctx, n, forms[n], state, accept_root)
        if form == "full":
            out[n] = {"full_old": full, "root": full, "full": "link"}
        else:
            thin = thin_text(root, n, form)
            lim = limits["cards_form_limit_bytes"] if form == "cards" else limits["core_form_limit_bytes"]
            if len(thin) > lim:
                raise Refused("%s thin text %d B exceeds the %s limit %d B" % (n, len(thin), form, lim))
            out[n] = {"full_old": full, "root": thin, "full": full}
    return out


# ------------------------------------------------------------------ journal
def space_free(path):
    st = os.statvfs(path)
    return st.f_bavail * st.f_frsize


def write_journal(ctx, forms, form, names, spec, cfg_old, cfg_new):
    """Back up every root carrier, real full-text file and the declaration; then write journal.json. Nothing
    of the checkout changes before this returns. COMPARE-AND-SWAP, first half: every file is read here AGAIN and
    must equal what plan() read (ctx.snap); an edit made in between is refused (Refused, nothing changed, the
    journal dropped) instead of being recorded as the 'old' state and replaced later."""
    root, jd = ctx.root, ctx.jdir
    pause_point("journal-start")
    need = len(cfg_old)
    for n in names:
        need += 3 * len(read_bytes(os.path.join(root, n))) + 3 * len(spec[n]["full_old"]) + len(spec[n]["root"])
    need += 1 << 20
    for d in (root, ctx.gitdir):
        if space_free(d) < need:
            raise Refused("not enough free space on %s for a safe write (%d B needed, %d B free)" % (d, need, space_free(d)))
    if os.path.lexists(jd):
        raise Broken("a journal exists at %s: recover it first" % jd)
    if "sha:" + sha(cfg_old) != ctx.snap.get("cfg"):
        raise Refused("config/carrier_forms.tsv changed between the plan and the write: nothing was changed, your edit "
                      "is intact; repeat the command")
    os.mkdir(jd, 0o700)
    fsync_dir(ctx.gitdir)   # the directory entry of the journal is durable before any root file is replaced
    rec = {"version": 1, "form": form, "names": names, "pid": os.getpid(), "time": int(time.time()),
           "root": root, "carriers": {}}
    try:
        for i, n in enumerate(names):
            rp = os.path.join(root, n)
            fp = os.path.join(root, full_rel(n))
            rb = read_bytes(rp)
            snap = ctx.snap.get(n)
            if snap is None or "sha:" + sha(rb) != snap["root"]:
                raise Refused("%s changed between the plan and the write: nothing was changed, your edit is intact; "
                              "repeat the command" % n)
            ent = {"root_sha": sha(rb), "root_bytes": len(rb), "root_mode": os.stat(rp).st_mode & 0o7777,
                   "new_root_sha": sha(spec[n]["root"]), "new_root_bytes": len(spec[n]["root"])}
            atomic_write(os.path.join(jd, n + ".root"), rb, 0o600)
            if os.path.islink(fp):
                if "link:" + os.readlink(fp) != snap["full"]:
                    raise Refused("%s changed between the plan and the write: nothing was changed; repeat the command"
                                  % full_rel(n))
                ent["full_kind"] = "link"
                ent["full_link"] = os.readlink(fp)
            else:
                fb = read_bytes(fp)
                if "sha:" + sha(fb) != snap["full"]:
                    raise Refused("%s changed between the plan and the write: nothing was changed, your edit is "
                                  "intact; repeat the command" % full_rel(n))
                ent.update({"full_kind": "file", "full_sha": sha(fb), "full_bytes": len(fb),
                            "full_mode": os.stat(fp).st_mode & 0o7777})
                atomic_write(os.path.join(jd, n + ".fullfile"), fb, 0o600)
            # the full text itself (whatever its location), kept as an independent third copy
            atomic_write(os.path.join(jd, n + ".fulltext"), spec[n]["full_old"], 0o600)
            ent["fulltext_sha"] = sha(spec[n]["full_old"])
            ent["fulltext_bytes"] = len(spec[n]["full_old"])
            rec["carriers"][n] = ent
            if i == 0:
                pause_point("journal-mid")
        atomic_write(os.path.join(jd, "carrier_forms.tsv"), cfg_old, 0o600)
        rec["cfg_sha"] = sha(cfg_old)
        rec["new_cfg_sha"] = sha(cfg_new)
        rec["cfg_bytes"] = len(cfg_old)
        atomic_write(os.path.join(jd, "journal.json"), json.dumps(rec, indent=1, sort_keys=True).encode("utf-8") + b"\n", 0o600)
    except BaseException:
        drop_journal(jd)
        raise
    return rec


def drop_journal(jd):
    """Remove a journal directory that holds no finished work (copies being made, or a stale directory):
    journal.json FIRST, so a kill can never leave a journal.json whose copies are gone; then the copies;
    then the directory."""
    if not os.path.isdir(jd) or os.path.islink(jd):
        return
    names = sorted(os.listdir(jd), key=lambda f: f != "journal.json")
    for f in names:
        p = os.path.join(jd, f)
        if os.path.isfile(p) and not os.path.islink(p):
            os.unlink(p)
    os.rmdir(jd)


# Backup directories are named '<UTC time>-<pid>-<kind>[-<n>]'. RETENTION: only the directories of runs that
# ended well are pruned (kinds in PRUNABLE, the newest KEEP_BACKUPS are kept). `abandoned` (copies set aside by
# --abandon-journal: they may hold the ONLY copy of a full text) and `leftover` (temp files of a killed run that
# held bytes no journal knows) are NEVER pruned by this tool.
PRUNABLE = ("done", "undone", "rollback")


def prune_backups(bd):
    """Keep the newest KEEP_BACKUPS directories of EACH prunable kind (done, undone, rollback); never touch any
    other directory."""
    try:
        names = sorted(os.listdir(bd))
    except OSError:
        return
    for kind in PRUNABLE:
        mine = [d for d in names
                if (m := re.fullmatch(r"\d{8}T\d{6}Z-\d+-([a-z]+)(-\d+)?", d)) and m.group(1) == kind]
        for d in mine[:-KEEP_BACKUPS]:
            p = os.path.join(bd, d)
            if os.path.isdir(p) and not os.path.islink(p):
                for f in os.listdir(p):
                    fp = os.path.join(p, f)
                    if os.path.isfile(fp) and not os.path.islink(fp):
                        os.unlink(fp)
                try:
                    os.rmdir(p)
                except OSError:
                    pass


def backup_path(ctx, kind, stamp=None, pid=None):
    bd = os.path.join(ctx.gitdir, BACKUP_DIR)
    os.makedirs(bd, mode=0o700, exist_ok=True)
    base = "%s-%d-%s" % (time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(stamp)), pid if pid is not None else os.getpid(), kind)
    dest, k = os.path.join(bd, base), 0
    while os.path.lexists(dest):
        k += 1
        dest = os.path.join(bd, "%s-%d" % (base, k))
    return bd, dest


def retire_journal(ctx, kind="done"):
    """Finish a journal in ONE atomic step: rename the whole directory into the backups area (the copies of
    the pre-write state stay as a timestamped backup). A kill leaves either the journal or the backup. When the
    backups area is on another file system (a rename cannot cross it) the copies are copied there, verified, and
    only then is the journal dropped (journal.json first)."""
    jd = ctx.jdir
    if not os.path.isdir(jd) or os.path.islink(jd):
        return
    bd, dest = backup_path(ctx, kind)
    try:
        os.rename(jd, dest)
    except OSError as exc:
        if exc.errno != errno.EXDEV:
            raise
        part = dest + ".partial"
        os.mkdir(part, 0o700)
        for f in sorted(os.listdir(jd)):
            data = read_bytes(os.path.join(jd, f))
            atomic_write(os.path.join(part, f), data, 0o600)
        os.rename(part, dest)
        drop_journal(jd)
    fsync_dir(ctx.gitdir)
    prune_backups(bd)


def abandon_journal(ctx):
    if not os.path.lexists(ctx.jdir):
        print("carrier_generate: no journal to abandon")
        return
    bd, dest = backup_path(ctx, "abandoned")
    os.rename(ctx.jdir, dest)
    print("carrier_generate: the journal was moved to %s; nothing was restored and nothing was deleted, the checkout "
          "keeps its current files. This directory is NEVER pruned by this tool: it may hold the only copy of a "
          "full text (<NAME>.fulltext is the full text of each carrier; <NAME>.root and <NAME>.fullfile are the "
          "files as they were before the interrupted run). To get a full text back, copy that file over the carrier "
          "by hand and check it with `git diff`." % dest)


def known_map(ctx, rec):
    """{relative path: set of fingerprints the journal knows} for every file a write or rollback replaces."""
    out = {}
    for n, ent in rec["carriers"].items():
        out[n] = {"sha:" + ent["root_sha"], "sha:" + ent["new_root_sha"]}
        fk = {"sha:" + ent["fulltext_sha"], "link:../../" + n}
        if ent["full_kind"] == "file":
            fk.add("sha:" + ent["full_sha"])
        else:
            fk.add("link:" + ent["full_link"])
        out[full_rel(n)] = fk
    out["config/carrier_forms.tsv"] = {"sha:" + rec["cfg_sha"], "sha:" + rec.get("new_cfg_sha", rec["cfg_sha"])}
    return out


def journal_shas(rec):
    """Every sha256 the journal knows (to tell a temp file that is just a known state from one that is not)."""
    out = set()
    if rec:
        for ent in rec["carriers"].values():
            for k in ("root_sha", "new_root_sha", "full_sha", "fulltext_sha"):
                if k in ent:
                    out.add(ent[k])
        out.update(x for x in (rec.get("cfg_sha"), rec.get("new_cfg_sha")) if x)
    return out


def state_problems(ctx, rec):
    """Every file the journal covers must be in one of the states the journal knows (old or new sha256, expected
    link). Returns a list of messages; empty = safe to overwrite."""
    bad = []
    for rel, fps in known_map(ctx, rec).items():
        cur = fingerprint(os.path.join(ctx.root, rel))
        if cur not in fps:
            what = {"absent": "is missing", "other": "is not a regular file", "unreadable": "cannot be read"}.get(cur)
            if what is None:
                what = ("is a link to an unexpected target" if cur.startswith("link:")
                        else "has content that is neither the journalled old nor the new text")
            bad.append("%s %s" % (rel, what))
    return bad


def changed_tail(ctx):
    """The honest statement of what this run already replaced."""
    if not ctx.changed:
        return "Nothing was overwritten by this run."
    return ("This run had ALREADY replaced %s (their previous bytes are in the journal); no other file was touched "
            "by this run." % ", ".join(ctx.changed))


def require_known_state(ctx, rec, what):
    bad = state_problems(ctx, rec)
    if bad:
        raise Changed("%s refused: %s. %s The journal %s is kept. Put the named file(s) back in one of the journalled "
                      "states (the old copies are in the journal), or run --abandon-journal to set the journal aside "
                      "and keep the current files (the set-aside copies are never deleted)"
                      % (what, "; ".join(bad), changed_tail(ctx), ctx.jdir))


def backup_current(ctx, rec, dest):
    """Copy every file the rollback is about to replace (current bytes, or the link target) into dest."""
    os.makedirs(dest, mode=0o700, exist_ok=True)
    root = ctx.root
    paths = ["config/carrier_forms.tsv"]
    for n in rec["carriers"]:
        paths += [n, full_rel(n)]
    for rel in paths:
        p = os.path.join(root, rel)
        out = os.path.join(dest, rel.replace("/", "__"))
        if os.path.islink(p):
            data = ("link -> %s\n" % os.readlink(p)).encode("utf-8")
        elif os.path.isfile(p):
            data = read_bytes(p)
        else:
            continue
        atomic_write(out, data, 0o600)


TEMP_RE = re.compile(r"^\.[^/]+\.cg-[0-9a-f]{16}$")


def clean_temps(ctx, rec):
    """Remove the temp files a killed run left next to its targets (root, carriers/full, config, git dir). A temp
    whose bytes are a state the journal knows is simply removed; one that holds anything else (a partial write,
    or bytes displaced by an edit) is first copied to <git-dir>/helix-carrier-backups/<time>-<pid>-leftover/,
    which is never pruned. Runs under the exclusive lock, so no other run is writing."""
    known = journal_shas(rec)
    root = ctx.root
    dirs = [root, os.path.join(root, "carriers", "full"), os.path.join(root, "config")]
    aside = [None]

    def keep_copy(path, data):
        if aside[0] is None:
            aside[0] = backup_path(ctx, "leftover")[1]
            os.makedirs(aside[0], mode=0o700, exist_ok=True)
        rel = os.path.relpath(path, root).replace("/", "__").lstrip(".").replace(".cg-", ".leftover-")
        atomic_write(os.path.join(aside[0], rel), data, 0o600)
    n = 0
    # temps inside the backup directories (a kill while a backup copy was written): the complete copy is made again
    # by the journal that owns the directory, and everything such a copy could hold is a journalled state
    bd = os.path.join(ctx.gitdir, BACKUP_DIR)
    try:
        subs = [os.path.join(bd, x) for x in sorted(os.listdir(bd))]
    except OSError:
        subs = []
    for sd in subs:
        if os.path.isdir(sd) and not os.path.islink(sd):
            for f in sorted(os.listdir(sd)):
                if TEMP_RE.match(f) and fingerprint(os.path.join(sd, f)).startswith("sha:"):
                    try:
                        os.unlink(os.path.join(sd, f))
                        n += 1
                    except OSError:
                        pass
    for d in dirs + [ctx.gitdir]:
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for f in names:
            if not TEMP_RE.match(f):
                continue
            p = os.path.join(d, f)
            fpnt = fingerprint(p)
            if d == ctx.gitdir:
                pass
            elif fpnt.startswith("sha:") and fpnt[4:] in known:
                pass
            elif fpnt.startswith("link:"):
                keep_copy(p, ("link -> %s\n" % fpnt[5:]).encode("utf-8"))
            elif fpnt.startswith("sha:"):
                keep_copy(p, read_bytes(p))
            elif fpnt != "absent":
                continue  # a directory or something else: not ours, left alone
            try:
                os.unlink(p)
                n += 1
            except OSError:
                pass
    if n:
        print("carrier_generate: removed %d temp file(s) left by an interrupted run%s" %
              (n, "" if aside[0] is None else "; those holding bytes the journal does not know were copied to %s" % aside[0]))


def rollback_dir(ctx, rec):
    """ONE rollback backup directory per journal (named after the journal's own time and pid): a rollback that
    keeps failing reuses it instead of adding a directory per attempt. Everything it holds is a state the journal
    knows (the rollback refuses anything else first), so reusing it loses nothing."""
    bd = os.path.join(ctx.gitdir, BACKUP_DIR)
    os.makedirs(bd, mode=0o700, exist_ok=True)
    name = "%s-%d-rollback" % (time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(rec.get("time", 0))), rec.get("pid", 0))
    return bd, os.path.join(bd, name)


def rollback(ctx, rec):
    """Restore every carrier and the declaration to the journalled bytes. Each copy is verified against its
    sha256 BEFORE use and each restored file after; each replace is a compare-and-swap against the states the
    journal knows. Raises Broken when a copy fails verification (the journal is then left untouched)."""
    root, jd = ctx.root, ctx.jdir
    known = known_map(ctx, rec)
    # 1. verify every copy first: nothing is touched when one is bad
    copies = {}
    for n, ent in rec["carriers"].items():
        rb = read_bytes(os.path.join(jd, n + ".root"))
        if sha(rb) != ent["root_sha"] or len(rb) != ent["root_bytes"]:
            raise Broken("journal copy of %s does not match its recorded sha256: not used" % n)
        ft = read_bytes(os.path.join(jd, n + ".fulltext"))
        if sha(ft) != ent["fulltext_sha"] or len(ft) != ent["fulltext_bytes"]:
            raise Broken("journal copy of the full text of %s does not match its recorded sha256: not used" % n)
        fb = None
        if ent["full_kind"] == "file":
            fb = read_bytes(os.path.join(jd, n + ".fullfile"))
            if sha(fb) != ent["full_sha"] or len(fb) != ent["full_bytes"]:
                raise Broken("journal copy of carriers/full for %s does not match its recorded sha256: not used" % n)
        copies[n] = (rb, fb)
    cb = read_bytes(os.path.join(jd, "carrier_forms.tsv"))
    if sha(cb) != rec["cfg_sha"]:
        raise Broken("journal copy of carrier_forms.tsv does not match its recorded sha256: not used")
    # 1b. refuse to overwrite anything that is not in a journalled state; keep a copy of what is replaced
    require_known_state(ctx, rec, "rollback")
    bd, bdest = rollback_dir(ctx, rec)
    backup_current(ctx, rec, bdest)
    # 2. restore. Order keeps a full text on disk at all times: roots first when the old root was the full text
    errs = []
    for n, ent in rec["carriers"].items():
        rb, fb = copies[n]
        try:
            if os.environ.get("HELIX_CARRIER_GENERATE_FAIL_ROLLBACK") == "1":
                raise OSError("injected rollback failure")
            if ent["full_kind"] == "file":
                ctx.put(full_rel(n), fb, ent["full_mode"], known[full_rel(n)])
                ctx.put(n, rb, ent["root_mode"], known[n])
            else:
                ctx.put(n, rb, ent["root_mode"], known[n])
                ctx.put_link(full_rel(n), ent["full_link"], known[full_rel(n)])
        except Exception as exc:  # keep going, restore as much as possible
            errs.append("%s: %s" % (n, exc))
    try:
        ctx.put("config/carrier_forms.tsv", cb, 0o644, known["config/carrier_forms.tsv"])
    except Exception as exc:
        errs.append("carrier_forms.tsv: %s" % exc)
    if os.environ.get("HELIX_CARRIER_GENERATE_CORRUPT_ROLLBACK") == "1":  # test hook: a change after the restore
        with open(os.path.join(root, "CLAUDE.md"), "ab") as fh:
            fh.write(b"corrupted after the restore\n")
    # 3. verify the outcome against the journal
    for n, ent in rec["carriers"].items():
        try:
            if sha(read_bytes(os.path.join(root, n))) != ent["root_sha"]:
                errs.append("%s: restored root differs from the journal" % n)
            fp = os.path.join(root, full_rel(n))
            if ent["full_kind"] == "link":
                if not os.path.islink(fp) or os.readlink(fp) != ent["full_link"]:
                    errs.append("%s: full-text link not restored" % n)
            elif sha(read_bytes(fp)) != ent["full_sha"]:
                errs.append("%s: restored full-text file differs from the journal" % n)
        except Exception as exc:
            errs.append("%s: %s" % (n, exc))
    if errs:
        raise Broken("rollback incomplete, the journal %s is kept (the full texts are in it): %s. Run --write again to "
                     "finish it. Files this run replaced: %s" % (jd, "; ".join(errs), ", ".join(ctx.changed) or "none"))
    retire_journal(ctx, "undone")
    prune_backups(bd)


def load_journal(ctx):
    jf = os.path.join(ctx.jdir, "journal.json")
    if not os.path.exists(jf):
        return None
    try:
        rec = json.loads(read_bytes(jf).decode("utf-8"))
        rec["carriers"], rec["cfg_sha"]
    except (ValueError, KeyError, TypeError):
        raise Broken("the journal %s cannot be read: nothing was changed; resolve it by hand (it holds copies of the "
                     "full texts)" % ctx.jdir)
    if real(rec.get("root", "")) != real(ctx.root):
        raise Broken("the journal %s belongs to another tree (%s)" % (ctx.jdir, rec.get("root")))
    return rec


def journal_present(ctx):
    return os.path.lexists(ctx.jdir)


def recover(ctx):
    """Run at the start of --write: a journal means an earlier run did not finish. Temp files of the killed run
    are cleaned first (see clean_temps)."""
    rec = load_journal(ctx) if journal_present(ctx) else None
    clean_temps(ctx, rec)
    if not journal_present(ctx):
        return False
    if rec is None:
        # copies were being made and journal.json was never completed: no change to the checkout can have been made
        drop_journal(ctx.jdir)
        print("carrier_generate: removed a journal directory without journal.json (no change to the checkout had "
              "been made, or the run had completed)")
        return True
    print("carrier_generate: found the journal of an interrupted run (pid %s); rolling back to the recorded state"
          % rec.get("pid"))
    rollback(ctx, rec)
    print("carrier_generate: rolled back; every carrier and the declaration equal the journalled bytes")
    return True


# ------------------------------------------------------------------ write
def hook_int(name):
    v = os.environ.get(name)
    return int(v) if v not in (None, "") else None


def write(ctx, forms_lines, forms, form, names, spec):
    root = ctx.root
    cfg = os.path.join(root, "config", "carrier_forms.tsv")
    pause_point("plan-done")
    cfg_old = read_bytes(cfg)
    new_forms = dict(forms)
    for n in names:
        new_forms[n] = form
    cfg_new = render_forms(forms_lines, new_forms)
    rec = write_journal(ctx, forms, form, names, spec, cfg_old, cfg_new)
    known = known_map(ctx, rec)
    if ctx.unknown_root:
        keep_dir = backup_path(ctx, "replaced")[1]
        os.makedirs(keep_dir, mode=0o700, exist_ok=True)
        for n, data in sorted(ctx.unknown_root.items()):
            atomic_write(os.path.join(keep_dir, n + ".root"), data, 0o600)
        print("carrier_generate: NOTE: %s had content this tool did not write; a copy of each is in %s (never pruned)"
              % (", ".join(sorted(ctx.unknown_root)), keep_dir), file=sys.stderr)
    fail_after = hook_int("HELIX_CARRIER_GENERATE_FAIL_AFTER")
    kill_after = hook_int("HELIX_CARRIER_GENERATE_KILL_AFTER")
    pause_file = os.environ.get("HELIX_CARRIER_GENERATE_PAUSE_FILE")
    pause_before = os.environ.get("HELIX_CARRIER_GENERATE_PAUSE_BEFORE") == "1"

    def pause():
        atomic_write(pause_file, b"paused\n", 0o600)
        for _ in range(600):
            if os.path.exists(pause_file + ".go"):
                return
            time.sleep(0.1)

    pause_point("write-start")
    try:
        require_known_state(ctx, rec, "write")
        # (a) the four full texts exist as real files, read back, BEFORE any root carrier changes
        if form != "full":
            for n in names:
                fp = os.path.join(root, full_rel(n))
                if forms[n] == "full":
                    require_known_state(ctx, rec, "write")
                    ctx.put(full_rel(n), spec[n]["full"], rec["carriers"][n]["root_mode"], known[full_rel(n)])
                if sha(read_bytes(fp)) != rec["carriers"][n]["fulltext_sha"]:
                    raise OSError("the full text of %s was not created intact" % n)
        else:
            for n in names:
                if sha(read_bytes(os.path.join(root, full_rel(n)))) != rec["carriers"][n]["fulltext_sha"]:
                    raise OSError("the full text of %s changed under us" % n)
        if hook_int("HELIX_CARRIER_GENERATE_FAIL_AFTER_FULL") == 1:
            raise OSError("injected failure after the full texts")
        # (b) the root carriers
        for i, n in enumerate(names):
            if fail_after is not None and i >= fail_after:
                raise OSError("injected failure after %d carrier(s)" % i)
            if i == 0 and pause_file and pause_before:
                pause()
            require_known_state(ctx, rec, "write")
            ctx.put(n, spec[n]["root"], rec["carriers"][n]["root_mode"], known[n])
            if i == 0 and pause_file and not pause_before:
                pause()
            if kill_after is not None and i + 1 >= kill_after:
                os.kill(os.getpid(), signal.SIGKILL)
        # (c) form full: the full-text path becomes the link back
        pause_point("before-links")
        require_known_state(ctx, rec, "write")
        if form == "full":
            for n in names:
                ctx.put_link(full_rel(n), "../../" + n, known[full_rel(n)])
        # (d) the declaration, the post-check and a read-back of everything
        pause_point("before-declaration")
        require_known_state(ctx, rec, "write")
        ctx.put("config/carrier_forms.tsv", cfg_new, 0o644, known["config/carrier_forms.tsv"])
        post = subprocess.run(["bash", os.path.join(root, "scripts", "gates", "lib", "carrier_body.sh"),
                               "--check", root], capture_output=True, text=True)
        if post.returncode != 0:
            raise OSError("carrier_body --check failed after the write: " + post.stderr.strip()[-300:])
        for n in names:
            if sha(read_bytes(os.path.join(root, n))) != rec["carriers"][n]["new_root_sha"]:
                raise OSError("%s differs from what was written" % n)
            ft = read_bytes(os.path.join(root, n if form == "full" else full_rel(n)))
            if sha(ft) != rec["carriers"][n]["fulltext_sha"]:
                raise OSError("the full text of %s differs from the journal after the write" % n)
        carriers = ctx.load_state() if os.path.exists(ctx.state_path) else {}
        for n in CARRIERS:
            if n in names:
                carriers[n] = {"sha256": rec["carriers"][n]["fulltext_sha"], "bytes": rec["carriers"][n]["fulltext_bytes"]}
                if form != "full":
                    carriers[n]["root_sha256"] = rec["carriers"][n]["new_root_sha"]
            elif n not in carriers:
                carriers[n] = {"sha256": sha(full_text(ctx, n, forms[n])), "bytes": len(full_text(ctx, n, forms[n]))}
        ctx.save_state(carriers)
    except BaseException as exc:  # includes Interrupted and KeyboardInterrupt: undo from the journal
        saved = {s: signal.signal(s, signal.SIG_IGN) for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}
        try:
            try:
                rollback(ctx, rec)
                msg = "write failed and was undone: %s" % (exc if str(exc) else type(exc).__name__)
            except Exception as e2:
                msg = "write failed (%s) and the rollback did not finish: %s" % (exc if str(exc) else type(exc).__name__, e2)
        finally:
            for s, h in saved.items():
                signal.signal(s, h)
        kept = getattr(exc, "kept", [])
        if kept:
            msg += (". File(s) kept because they hold bytes the journal does not know: %s (the next --write copies them "
                    "to a never-pruned leftover directory before it removes them)" % ", ".join(kept))
        raise Broken(msg)
    try:
        retire_journal(ctx, "done")
    except OSError as exc:
        raise Broken("the write itself completed and was verified (every selected carrier is in the target form) but "
                     "the journal could not be set aside: %s. The journal %s is still there: the next --write rolls "
                     "back to the old state first; to keep the written state run --abandon-journal" % (exc, ctx.jdir))


# ------------------------------------------------------------------ check
def check(ctx, forms, form, names, accept):
    """Drift report for --check: list of strings (empty = in form)."""
    bad = []
    root = ctx.root
    state = ctx.load_state()
    for n in names:
        if forms[n] != form:
            bad.append("%s is declared %s, not %s" % (n, forms[n], form))
            continue
        try:
            data = full_text(ctx, n, form)
        except Refused as exc:
            bad.append(str(exc))
            continue
        rec = state.get(n)
        if rec is None:
            note_unrecorded(n)
        if rec is not None and not accept and rec.get("sha256") != sha(data):
            bad.append("the full text of %s differs from the sha256 recorded by the last write (use --accept-full-change "
                       "after a deliberate edit)" % n)
        if form != "full" and read_bytes(os.path.join(root, n)) != thin_text(root, n, form):
            bad.append("%s differs from the generated %s form" % (n, form))
    return bad


# ------------------------------------------------------------------ emit
def find_temps(ctx):
    root = ctx.root
    out = []
    for d in (root, os.path.join(root, "carriers", "full"), os.path.join(root, "config"), ctx.gitdir):
        try:
            out += [os.path.join(d, f) for f in sorted(os.listdir(d)) if TEMP_RE.match(f)]
        except OSError:
            pass
    return out


def is_other_checkout(od):
    """True when DIR is the root of a git work tree or of a tree that has this tool's layout: a thin file found
    there may be another checkout's root carrier, which is never ours to replace."""
    if os.path.lexists(os.path.join(od, ".git")) or os.path.lexists(os.path.join(od, "config", "carrier_forms.tsv")) \
            or os.path.isdir(os.path.join(od, "carriers", "full")):
        return True
    try:
        r = subprocess.run(["git", "-C", od, "rev-parse", "--show-toplevel"], capture_output=True, text=True,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": os.environ.get("HOME", "/")})
        return r.returncode == 0 and real(r.stdout.strip()) == od
    except OSError:
        return False


def emit(ctx, form, names, outdir):
    """Write the thin text to outdir/<NAME>. An existing target is overwritten ONLY when it is a regular file whose
    bytes are EXACTLY a thin text this checkout generates (core or cards form): a generated file with an operator
    note appended, a stale one, one from another checkout and anything else is refused first. A DIR that is itself
    the root of a git work tree or of a tree with this tool's layout (another checkout, a submodule) is refused.
    The replace is a compare-and-swap against the bytes that were checked."""
    root = ctx.root
    od = real(outdir)
    rr = real(root)
    if od == rr:
        raise Refused("--emit DIR is the repository root (%s): refusing" % outdir)
    protect = set()
    for n in CARRIERS:
        protect.add(real(os.path.join(root, n)))
        protect.add(real(os.path.join(root, full_rel(n))))
    if od == real(os.path.join(root, "carriers", "full")):
        raise Refused("--emit DIR is carriers/full: refusing")
    if os.path.isdir(od) and is_other_checkout(od):
        raise Refused("--emit DIR %s is the root of a git work tree or of a tree with this tool's layout (another "
                      "checkout or a submodule): refusing; use a new or empty directory" % outdir)
    expect = {}
    for n in names:
        target = os.path.join(outdir, n)
        if os.path.islink(target):
            raise Refused("%s is a symbolic link: refusing to write through it" % target)
        if real(target) in protect or any(os.path.exists(target) and os.path.samefile(target, p)
                                           for p in protect if os.path.exists(p)):
            raise Refused("%s is, or resolves to, a root carrier or a full-text file: refusing" % target)
        if os.path.lexists(target):
            if not regular(target):
                raise Refused("%s exists and is not a regular file: refusing" % target)
            cur = read_bytes(target)
            if cur not in (thin_text(root, n, "core"), thin_text(root, n, "cards")):
                raise Refused("%s exists and is not byte-identical to a thin text this checkout generates (an operator "
                              "note was added, it is stale, or it comes from another checkout): refusing to overwrite "
                              "it; remove it yourself or use a new or empty directory" % target)
            expect[n] = {"sha:" + sha(cur)}
        else:
            expect[n] = {"absent"}
    os.makedirs(outdir, exist_ok=True)
    done = []
    try:
        for n in names:
            atomic_write(os.path.join(outdir, n), thin_text(root, n, form), 0o644, expect=expect[n])
            done.append(n)
    except Changed as exc:
        raise Broken("%s. Already written by this run: %s" % (exc, ", ".join(done) or "nothing"))


# ------------------------------------------------------------------ main
def _on_signal(signum, frame):
    raise Interrupted("interrupted by signal %d" % signum)


def usage(msg):
    print("carrier_generate: %s" % msg, file=sys.stderr)
    return 64


def main(argv):
    opts = {}
    modes = []
    root = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    skip_layer = accept = accept_root = False
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("-h", "--help"):
            print(__doc__)
            return 0
        if a in ("--form", "--carrier", "--root", "--emit"):
            if i + 1 >= len(argv):
                return usage("%s needs a value" % a)
            if a in opts:
                return usage("%s given twice" % a)
            opts[a] = argv[i + 1]
            if a == "--emit":
                modes.append("emit")
            i += 2
            continue
        if a in ("--write", "--check"):
            modes.append(a[2:])
        elif a == "--abandon-journal":
            modes.append("abandon")
        elif a == "--skip-layer-check":
            skip_layer = True
        elif a == "--accept-full-change":
            accept = True
        elif a == "--accept-root-change":
            accept_root = True
        else:
            return usage("unknown argument %r" % a)
        i += 1
    if len(modes) != 1:
        return usage("give exactly one of --write, --check, --emit DIR, --abandon-journal (got %s)" % (", ".join(modes) or "none"))
    mode = modes[0]
    form, carrier = opts.get("--form"), opts.get("--carrier")
    if "--root" in opts:
        root = os.path.abspath(opts["--root"])
    if mode == "abandon":
        if form is not None or carrier is not None or accept or accept_root or skip_layer:
            return usage("--abandon-journal takes only --root")
        try:
            if not os.path.isdir(root):
                raise Broken("root %s is not a directory" % root)
            ctx = Ctx(root)
            ctx.lock(shared=False)
            abandon_journal(ctx)
            return 0
        except Busy as exc:
            print("carrier_generate: BUSY: %s" % exc, file=sys.stderr)
            return 75
        except (Broken, OSError) as exc:
            print("carrier_generate: ERROR: %s" % exc, file=sys.stderr)
            return 2
    if form not in FORMS or carrier is None:
        return usage("need --form full|core|cards, --carrier NAME|all and one of --write|--check|--emit DIR")
    names = list(CARRIERS) if carrier == "all" else [carrier]
    if any(n not in CARRIERS for n in names):
        return usage("unknown carrier %r" % carrier)
    if mode == "emit" and form == "full":
        return usage("--emit needs form core or cards")
    if mode == "emit" and accept:
        return usage("--accept-full-change does not apply to --emit")
    if accept_root and mode != "write":
        return usage("--accept-root-change applies to --write only")
    for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(s, _on_signal)
    ctx = None
    try:
        if not os.path.isdir(root):
            raise Broken("root %s is not a directory" % root)
        ctx = Ctx(root)
        if mode != "emit":
            ctx.lock(shared=(mode == "check"))
        lines, forms = parse_forms(root, ctx.snap)
        if mode == "check":
            if journal_present(ctx):
                raise Broken("an interrupted --write left its journal at %s: run --write (any form) to roll back (a "
                             "directory without journal.json is simply removed), or --abandon-journal; see "
                             "docs/scripts/carrier_generate.md" % ctx.jdir)
            tmps = find_temps(ctx)
            if tmps:
                print("carrier_generate: NOTE: %d temp file(s) of an interrupted run found (%s); the next --write "
                      "copies each one whose bytes the journal does not know to a never-pruned leftover directory and then removes it" % (len(tmps), ", ".join(os.path.relpath(t, root) for t in tmps[:4])), file=sys.stderr)
            if form != "full" and not skip_layer:
                layer_check(root)
            bad = check(ctx, forms, form, names, accept)
            if bad:
                print("carrier_generate: DRIFT: " + "; ".join(bad))
                return 1
            print("carrier_generate: %s in form %s" % (",".join(names), form))
            return 0
        if mode == "emit":
            if form != "full" and not skip_layer:
                layer_check(root)
            emit(ctx, form, names, opts["--emit"])
            return 0
        if recover(ctx):
            ctx.snap.clear()
            lines, forms = parse_forms(root, ctx.snap)
        if form != "full" and not skip_layer:
            layer_check(root)
        spec = plan(ctx, forms, form, names, accept, accept_root)
        write(ctx, lines, forms, form, names, spec)
        print("carrier_generate: wrote form %s for %s" % (form, ",".join(names)))
        return 0
    except Refused as exc:
        print("carrier_generate: REFUSED: %s" % exc, file=sys.stderr)
        return 1
    except Busy as exc:
        print("carrier_generate: BUSY: %s" % exc, file=sys.stderr)
        return 75
    except Broken as exc:
        print("carrier_generate: ERROR: %s" % exc, file=sys.stderr)
        return 2
    except Interrupted as exc:
        tail = ""
        if ctx is not None and mode != "check":
            if ctx.changed:
                tail += " This run had replaced: %s." % ", ".join(ctx.changed)
            if journal_present(ctx):
                tail += (" The journal %s is kept: the next --write rolls back to the recorded state first (full texts "
                         "are in it)." % ctx.jdir)
            elif not ctx.changed:
                tail += " Nothing was changed by this run."
        print("carrier_generate: ERROR: %s.%s" % (exc, tail), file=sys.stderr)
        return 2
    except Exception as exc:
        if os.environ.get("HELIX_CARRIER_GENERATE_DEBUG"):
            raise
        print("carrier_generate: ERROR: %s: %s" % (type(exc).__name__, exc), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
