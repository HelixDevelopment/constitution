#!/usr/bin/env python3
"""carrier_generate_round2_probe.py — round-2 data-safety checks for scripts/context/carrier_generate.py (WP5b).

Purpose : drive the generator through the cases an independent review (round 1) showed can lose an operator's
          bytes, and through the guards no other check reaches: an operator note in a thin root (F1), a signal or a
          second edit around the exchange (F2), a failing undo, the fallback when renameat2 is refused, the
          containment, free-space and foreign-journal refusals, fsync ordering (F8), rollback mode and signals,
          retention per kind (F7) and the truthful list of replaced files (F6).
Usage   : carrier_generate_round2_probe.py CG FULL_TREE CORE_TREE WORKDIR
          CG = the carrier_generate.py under test; FULL_TREE / CORE_TREE = master trees (form full / core, a git
          repository each, made by tests/context/test_carrier_generate.sh); WORKDIR = an empty scratch directory.
Output  : one line per check, "ok   NAME" or "FAIL NAME | detail"; exit 0 when all are ok.
Side effects: copies the master trees under WORKDIR; deletes only paths under WORKDIR/t/ it created itself.
Deps    : python3 standard library, git, bash (the tool's own post-check).
Classification: universal (§11.4.17).
"""
import errno
import hashlib
import importlib.util
import os
import shutil
import signal
import stat
import subprocess
import sys
import time

CG, M_FULL, M_CORE, W = sys.argv[1:5]
T = os.path.join(W, "t")
os.makedirs(T, exist_ok=True)
FAILED = []


def report(name, cond, detail=""):
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else (" | " + detail if detail else "")), flush=True)
    if not cond:
        FAILED.append(name)


def tree(name, master):
    d = os.path.join(T, name)
    assert d.startswith(T + os.sep)
    if os.path.isdir(d):
        shutil.rmtree(d)
    subprocess.run(["cp", "-a", master, d], check=True)
    return d


def load():
    spec = importlib.util.spec_from_file_location("cg_r2", CG)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def where(d, needle):
    out = []
    for r, _, fs in os.walk(d):
        for f in fs:
            p = os.path.join(r, f)
            if os.path.islink(p):
                continue
            try:
                if needle in open(p, "rb").read():
                    out.append(os.path.relpath(p, d))
            except OSError:
                pass
    return out


def cli(d, *a, env=None):
    e = dict(os.environ)
    e.update(env or {})
    r = subprocess.run([sys.executable, "-I", CG, "--skip-layer-check", "--root", d, *a], capture_output=True,
                       text=True, env=e)
    return r.returncode, (r.stdout + r.stderr)


def w(form, *extra):
    return ("--form", form, "--carrier", "all", "--write") + extra


def rd(p):
    return open(p, "rb").read()


def sh(b):
    return hashlib.sha256(b).hexdigest()


def tsnap(d):
    out = {}
    for n in ("CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md", "config/carrier_forms.tsv"):
        out[n] = sh(rd(os.path.join(d, n)))
    for n in ("CLAUDE", "AGENTS", "GEMINI", "QWEN"):
        p = os.path.join(d, "carriers/full/%s.full.md" % n)
        out[p] = os.readlink(p) if os.path.islink(p) else sh(rd(p))
    return out


def fork_run(d, argv, hook, errfile):
    """Run main() in a child with `hook(module)` applied first; returns the exit status of main()."""
    pid = os.fork()
    if pid == 0:
        try:
            os.dup2(os.open(errfile, os.O_CREAT | os.O_WRONLY | os.O_TRUNC), 2)
            m = load()
            hook(m)
            rc = m.main(["--skip-layer-check", "--root", d] + list(argv))
        except BaseException as exc:  # noqa
            sys.stderr.write("CHILD CRASH %r\n" % (exc,))
            rc = 99
        os._exit(rc)
    _, st = os.waitpid(pid, 0)
    return os.waitstatus_to_exitcode(st)


# ----------------------------------------------------------------------------------------------- F1
d = tree("f1a", M_CORE)
open(d + "/AGENTS.md", "ab").write(b"\nOPNOTE-F1\n")
before = tsnap(d)
rc, out = cli(d, *w("core"))
report("R2-F1a a thin root with an operator note: --write core is REFUSED (exit 1), the file is byte-identical, "
       "and the message names AGENTS.md", rc == 1 and tsnap(d) == before and "AGENTS.md" in out
       and b"OPNOTE-F1" in rd(d + "/AGENTS.md"), "rc=%s %s" % (rc, out[-300:]))
rc, out = cli(d, *w("full"))
report("R2-F1b ... and core -> full is refused the same way (the note is not dropped from the root)",
       rc == 1 and tsnap(d) == before, "rc=%s %s" % (rc, out[-300:]))
rc, out = cli(d, *w("core", "--accept-root-change"))
rep = [x for x in where(d, b"OPNOTE-F1") if "-replaced" in x]
report("R2-F1c with --accept-root-change the write goes through (exit 0) and a copy of the root is kept in a "
       "'-replaced' directory", rc == 0 and len(rep) == 1, "rc=%s kept=%s %s" % (rc, rep, out[-200:]))
for i in range(6):
    cli(d, *w("cards" if i % 2 == 0 else "core"))
rep = [x for x in where(d, b"OPNOTE-F1") if "-replaced" in x]
report("R2-F1d ... and that copy survives six further writes (the kind is never pruned)", len(rep) == 1, str(rep))
# more than KEEP_BACKUPS (3) replaced copies: none of them may be pruned
for i in range(5):
    form = "cards" if i % 2 == 0 else "core"
    cli(d, *w(form))
    open(d + "/AGENTS.md", "ab").write(("\nOPNOTE-F1-MORE-%d\n" % i).encode())
    cli(d, *w("core" if form == "cards" else "cards", "--accept-root-change"))
miss = [i for i in range(5) if not [x for x in where(d, ("OPNOTE-F1-MORE-%d" % i).encode()) if "-replaced" in x]]
report("R2-F1d2 ... five more operator notes accepted in turn: all five copies are still there (more than the "
       "retention of 3 for the kinds that are pruned)", not miss, "missing=%s" % miss)
d = tree("f1e", M_CORE)
with open(d + "/progressive/core.md", "ab") as fh:
    fh.write(b"\nA later canon line.\n")
rc, out = cli(d, *w("core"))
report("R2-F1e a STALE generated thin root (the recorded text of this clone's last write, canon since changed) is "
       "regenerated without a flag (exit 0)", rc == 0 and b"A later canon line." in rd(d + "/CLAUDE.md"), "rc=%s %s" % (rc, out[-200:]))
d = tree("f1f", M_CORE)
os.unlink(d + "/.git/helix-carrier-state.json")
with open(d + "/progressive/core.md", "ab") as fh:
    fh.write(b"\nA later canon line.\n")
before = tsnap(d)
rc, out = cli(d, *w("core"))
report("R2-F1f a thin root with no record of this clone and text that is not the current generated text is refused "
       "(it cannot be told from an operator note); the flag accepts it", rc == 1 and tsnap(d) == before and
       cli(d, *w("core", "--accept-root-change"))[0] == 0)
rc, out = cli(d, "--form", "core", "--carrier", "all", "--check", "--accept-root-change")
report("R2-F1g --accept-root-change applies to --write only (usage error 64 otherwise)", rc == 64, "rc=%s" % rc)

# ----------------------------------------------------------------------------------------------- F2
for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
    d = tree("f2c", M_FULL)

    def hook(m, sig=sig):
        real = m._renameat2
        done = []

        def r2(s, t, f):
            if t.endswith("/QWEN.md") and not done:
                done.append(1)
                open(t, "ab").write(b"\nEDIT-F2C\n")
                r = real(s, t, f)
                os.kill(os.getpid(), sig)   # right AFTER the exchange: the displaced file holds the edit
                return r
            return real(s, t, f)
        m._renameat2 = r2
    rc = fork_run(d, w("core"), hook, os.path.join(W, "f2c.err"))
    err = open(os.path.join(W, "f2c.err")).read()
    cur = rd(d + "/QWEN.md")
    keep = [x for x in where(d, b"EDIT-F2C")]
    report("R2-F2a %s right after the exchange, edit made after the pre-check: the edit is back in QWEN.md or kept "
           "in a named file, never deleted (exit 2)" % sig.name, rc == 2 and keep, "rc=%s keep=%s" % (rc, keep))
    report("R2-F2a2 %s: the edit is still on disk after the next --write" % sig.name,
           (cli(d, *w("full"))[0] in (0, 1, 2)) and bool(where(d, b"EDIT-F2C")), str(where(d, b"EDIT-F2C")))

d = tree("f2d", M_FULL)
m = load()
real2 = m._renameat2
cnt = [0]


def r2d(s, t, f):
    if t.endswith("/QWEN.md"):
        cnt[0] += 1
        if cnt[0] == 1:
            open(t, "ab").write(b"\nEDIT-D1\n")
        if cnt[0] == 2:
            open(t, "ab").write(b"\nEDIT-D2\n")
    return real2(s, t, f)


m._renameat2 = r2d
rc = m.main(["--skip-layer-check", "--root", d] + list(w("core")))
report("R2-F2b a second edit arriving between the exchange and its undo: BOTH edits are still on disk",
       rc == 2 and where(d, b"EDIT-D1") and where(d, b"EDIT-D2"), "rc=%s D1=%s D2=%s" % (rc, where(d, b"EDIT-D1"), where(d, b"EDIT-D2")))

# unit: undo failure keeps the displaced file (RV11) and names it
d = os.path.join(T, "unit1")
os.makedirs(d, exist_ok=True)
m = load()
p = os.path.join(d, "X.md")
open(p, "wb").write(b"known")
real2 = m._renameat2
calls = [0]


def r2u(s, t, f):
    calls[0] += 1
    if calls[0] == 1:
        open(t, "wb").write(b"operator edit")
        return real2(s, t, f)
    raise OSError(errno.EIO, "injected", t)


m._renameat2 = r2u
try:
    m.atomic_write(p, b"new", 0o644, expect={"sha:" + sh(b"known")})
    broke = None
except m.Broken as exc:
    broke = str(exc)
left = [f for f in os.listdir(d) if f != "X.md"]
report("R2-F2c an exchange whose undo FAILS keeps the displaced file (the operator's edit) and names it",
       broke is not None and len(left) == 1 and rd(os.path.join(d, left[0])) == b"operator edit" and left[0] in broke,
       "broke=%r left=%s" % (broke, left))
m._renameat2 = real2

# unit: the caller is told about the swap AND about its undo (F6: a replaced-file list must not keep an undone file)
d = os.path.join(T, "unit1b")
os.makedirs(d, exist_ok=True)
m = load()
p = os.path.join(d, "X.md")
open(p, "wb").write(b"known")
real2 = m._renameat2
calls = [0]


def r2e(s, t, f):
    calls[0] += 1
    if calls[0] == 1:
        open(t, "wb").write(b"operator edit")
    return real2(s, t, f)


m._renameat2 = r2e
events = []
try:
    m.atomic_write(p, b"new", 0o644, expect={"sha:" + sh(b"known")},
                   on_swap=lambda: events.append("swap"), on_undo=lambda: events.append("undo"))
except m.Changed:
    pass
m._renameat2 = real2
report("R2-F6b an exchange that is undone tells the caller (swap, then undo), so a replaced-files list is truthful",
       events == ["swap", "undo"] and rd(p) == b"operator edit", "events=%s" % events)

# unit: signals are held back during the exchange window
d = os.path.join(T, "unit2")
os.makedirs(d, exist_ok=True)
m = load()
p = os.path.join(d, "X.md")
open(p, "wb").write(b"known")
real2 = m._renameat2
seen = {}


def r2s(s, t, f):
    seen["blocked"] = signal.SIGINT in signal.pthread_sigmask(signal.SIG_BLOCK, [])
    return real2(s, t, f)


m._renameat2 = r2s
m.atomic_write(p, b"new", 0o644, expect={"sha:" + sh(b"known")})
report("R2-F2d SIGINT, SIGTERM and SIGHUP are blocked while the exchange and the check of the displaced file run",
       seen.get("blocked") is True and signal.SIGINT not in signal.pthread_sigmask(signal.SIG_BLOCK, []))

# ----------------------------------------------------------------------------------------------- F2 / RV5, RV12
for en in (errno.ENOSYS, errno.EINVAL, errno.EOPNOTSUPP):
    d = os.path.join(T, "unit3")
    shutil.rmtree(d, ignore_errors=True) if d.startswith(T + os.sep) else None
    os.makedirs(d)
    m = load()
    m.swap_in.noted = True
    p = os.path.join(d, "X.md")
    open(p, "wb").write(b"known")

    def r3(s, t, f, en=en):
        raise OSError(en, "refused", t)
    m._renameat2 = r3
    try:
        m.atomic_write(p, b"new", 0o644, expect={"sha:" + sh(b"known")})
        okk = rd(p) == b"new" and sorted(os.listdir(d)) == ["X.md"]
    except Exception as exc:  # noqa
        okk = False
    report("R2-RV5 renameat2 answering %s falls back to a plain atomic replace" % errno.errorcode[en], okk)
d = os.path.join(T, "unit4")
os.makedirs(d, exist_ok=True)
m = load()
p = os.path.join(d, "NEW.md")
flags = []
real2 = m._renameat2


def r4(s, t, f):
    flags.append(f)
    open(t, "wb").write(b"appeared")  # a file appears between the check and the rename
    return real2(s, t, f)


m._renameat2 = r4
try:
    m.atomic_write(p, b"mine", 0o644, expect={"absent"})
    refused = False
except m.Changed:
    refused = True
report("R2-RV12 an absent target is linked in with RENAME_NOREPLACE: a file that appears at the last moment is "
       "refused and left intact", refused and flags == [m.RENAME_NOREPLACE] and rd(p) == b"appeared"
       and sorted(os.listdir(d)) == ["NEW.md"], "flags=%s refused=%s" % (flags, refused))

# ----------------------------------------------------------------------------------------------- RV10 fsync
d = os.path.join(T, "unit5")
os.makedirs(d, exist_ok=True)
m = load()
p = os.path.join(d, "X.md")
open(p, "wb").write(b"known")
events = []
rf = m.os.fsync
rr = m._renameat2


def fs(fd):
    events.append("fsync-file" if stat.S_ISREG(os.fstat(fd).st_mode) else "fsync-dir")
    return rf(fd)


def rn(s, t, f):
    events.append("rename")
    return rr(s, t, f)


m.os.fsync = fs
m._renameat2 = rn
m.atomic_write(p, b"new", 0o644, expect={"sha:" + sh(b"known")})
m.os.fsync = rf
report("R2-RV10 the data of the new file is fsynced BEFORE it is renamed in, the directory after",
       events[:3] == ["fsync-file", "rename", "fsync-dir"], str(events))

# ----------------------------------------------------------------------------------------------- RV7 containment
root = os.path.join(T, "unit6")
shutil.rmtree(root, ignore_errors=True) if root.startswith(T + os.sep) else None
os.makedirs(root + "/outside")
os.makedirs(root + "/r/carriers")
os.symlink("../../outside", root + "/r/carriers/full")
m = load()
try:
    m.atomic_write(root + "/r/carriers/full/X.md", b"x", 0o644, root=root + "/r")
    refused = False
except m.Broken:
    refused = True
report("R2-RV7 a directory that resolves outside the root is refused and nothing is written through it",
       refused and os.listdir(root + "/outside") == [])

# ----------------------------------------------------------------------------------------------- RV8 free space
d = tree("rv8", M_FULL)
m = load()
m.space_free = lambda p: 0
before = tsnap(d)
rc = m.main(["--skip-layer-check", "--root", d] + list(w("core")))
report("R2-RV8 not enough free space: refused (exit 1), nothing changed, no journal",
       rc == 1 and tsnap(d) == before and not os.path.exists(d + "/.git/helix-carrier-journal"), "rc=%s" % rc)

# ----------------------------------------------------------------------------------------------- RV1 RV2 RV9
d = tree("rv1", M_CORE)
rc, _ = cli(d, *w("cards"), env={"HELIX_CARRIER_GENERATE_KILL_AFTER": "2"})
jd = d + "/.git/helix-carrier-journal"
before = tsnap(d)
with open(jd + "/CLAUDE.md.fulltext", "ab") as fh:
    fh.write(b"damaged")
rc, out = cli(d, *w("cards"))
report("R2-RV1 a damaged .fulltext copy in the journal is NOT used for a rollback (exit 2, files untouched)",
       rc == 2 and "does not match" in out and tsnap(d) == before, "rc=%s %s" % (rc, out[-200:]))
d = tree("rv2", M_CORE)
cli(d, *w("cards"), env={"HELIX_CARRIER_GENERATE_KILL_AFTER": "2"})
jd = d + "/.git/helix-carrier-journal"
before = tsnap(d)
with open(jd + "/CLAUDE.md.fullfile", "ab") as fh:
    fh.write(b"damaged")
rc, out = cli(d, *w("cards"))
report("R2-RV2 a damaged .fullfile copy in the journal is NOT used for a rollback (exit 2, files untouched)",
       rc == 2 and "does not match" in out and tsnap(d) == before, "rc=%s %s" % (rc, out[-200:]))
d = tree("rv9", M_CORE)
cli(d, *w("cards"), env={"HELIX_CARRIER_GENERATE_KILL_AFTER": "2"})
d2 = tree("rv9b", d)
before = tsnap(d2)
rc, out = cli(d2, *w("cards"))
report("R2-RV9 a journal that belongs to another tree (a copied checkout) is refused (exit 2), files untouched",
       rc == 2 and "another tree" in out and tsnap(d2) == before, "rc=%s %s" % (rc, out[-200:]))

# ----------------------------------------------------------------------------------------------- RV3 mode
d = tree("rv3", M_FULL)
for n in ("CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md"):
    os.chmod(d + "/" + n, 0o640)
cli(d, *w("core"), env={"HELIX_CARRIER_GENERATE_FAIL_AFTER": "3"})
modes = {n: stat.S_IMODE(os.stat(d + "/" + n).st_mode) for n in ("CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md")}
report("R2-RV3 a rollback restores the file mode of every root carrier", all(v == 0o640 for v in modes.values()), str(modes))

# ----------------------------------------------------------------------------------------------- RV4 signal during rollback
d = tree("rv4", M_FULL)
before = tsnap(d)
pd = os.path.join(W, "rv4pause")
shutil.rmtree(pd, ignore_errors=True) if pd.startswith(W + os.sep) else None
os.makedirs(pd)
env = dict(os.environ, HELIX_CARRIER_GENERATE_FAIL_AFTER="3", HELIX_CARRIER_GENERATE_PAUSE_AT="replace:QWEN.md",
           HELIX_CARRIER_GENERATE_PAUSE_DIR=pd)
pr = subprocess.Popen([sys.executable, "-I", CG, "--skip-layer-check", "--root", d, *w("core")], env=env,
                      stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
for _ in range(300):
    if os.path.exists(pd + "/replace_QWEN.md.paused"):
        break
    time.sleep(0.1)
os.kill(pr.pid, signal.SIGTERM)
open(pd + "/replace_QWEN.md.go", "w").close()
out = pr.communicate(timeout=60)[0]
report("R2-RV4 a SIGTERM that arrives while the rollback runs does not interrupt it: every file is back as it was",
       pr.returncode == 2 and tsnap(d) == before, "rc=%s %s" % (pr.returncode, out[-300:]))

# ----------------------------------------------------------------------------------------------- F7 retention per kind
d = tree("f7", M_CORE)
for i in range(4):
    cli(d, *w("cards" if i % 2 == 0 else "core"))
for i in range(2):
    cli(d, *w("cards"), env={"HELIX_CARRIER_GENERATE_FAIL_AFTER": "1"})
bk = sorted(os.listdir(d + "/.git/helix-carrier-backups"))
nd = len([x for x in bk if x.endswith("-done") or "-done-" in x])
nu = len([x for x in bk if x.endswith("-undone") or "-undone-" in x])
report("R2-F7 after 4 good and 2 undone writes the newest 3 of EACH kind are kept (done 3, undone 2)",
       nd == 3 and nu == 2, str(bk))

# ----------------------------------------------------------------------------------------------- F6 truthful message
d = tree("f6", M_CORE)
m = load()
real2 = m._renameat2
done = []


def r6(s, t, f):
    r = real2(s, t, f)
    if t.endswith("/CLAUDE.md") and not done:
        done.append(1)
        open(t, "ab").write(b"\nEDIT-F6\n")
    return r


m._renameat2 = r6
import io  # noqa
err = io.StringIO()
oe = sys.stderr
sys.stderr = err
try:
    rc = m.main(["--skip-layer-check", "--root", d] + list(w("cards")))
finally:
    sys.stderr = oe
msg = err.getvalue()
report("R2-F6 an edit right after the first replace (before the read-back): the message does NOT say that nothing "
       "was overwritten and names CLAUDE.md as replaced", rc == 2 and "Nothing was overwritten by this run" not in msg
       and "ALREADY replaced" in msg and "CLAUDE.md" in msg.split("ALREADY replaced", 1)[1][:200], "rc=%s %s" % (rc, msg[-400:]))

# ----------------------------------------------------------------------------------------------- F8 fsync of the git dir
d = tree("f8", M_FULL)
m = load()
ev = []
rf8 = m.fsync_dir
rr8 = m._renameat2


def fsd(x):
    ev.append(("dir", os.path.realpath(x)))
    return rf8(x)


def rn8(s, t, f):
    ev.append(("rename", os.path.basename(t)))
    return rr8(s, t, f)


m.fsync_dir = fsd
m._renameat2 = rn8
m.main(["--skip-layer-check", "--root", d] + list(w("core")))
gd = os.path.realpath(d + "/.git")
first_root = next(i for i, e in enumerate(ev) if e[0] == "rename")
report("R2-F8 the git directory is fsynced (the journal's directory entry) before the first root file is replaced",
       ("dir", gd) in ev[:first_root], str(ev[:first_root + 1]))

# ------------------------------------------------------------------------------------- round 2 review: N1, N2, N5
# N1: an edit in the window, a second edit while it is undone, and a stop signal: the error must name the kept file
d = tree("n1a", M_FULL)


def hook_n1(m):
    real = m._renameat2
    cnt = [0]

    def r2(s, t, f):
        if not t.endswith("/QWEN.md"):
            return real(s, t, f)
        cnt[0] += 1
        if cnt[0] == 1:
            open(t, "ab").write(b"\nEDIT-N1A\n")
            return real(s, t, f)
        r = real(s, t, f)                       # the undo
        open(s, "ab").write(b"\nEDIT-N1B\n")      # a second edit lands in the file the undo left at the temp name
        os.kill(os.getpid(), signal.SIGTERM)    # and a stop signal, held back until the proof is done
        return r
    m._renameat2 = r2


rc = fork_run(d, w("core"), hook_n1, os.path.join(W, "n1a.err"))
err = open(os.path.join(W, "n1a.err")).read()
kept = [x for x in where(d, b"EDIT-N1B") if os.path.basename(x).startswith(".QWEN.md.cg-")]
report("R2-N1a edit + second edit + SIGTERM: exit 2, the second edit is in a kept temp file, and the message NAMES that file",
       rc == 2 and len(kept) == 1 and os.path.basename(kept[0]) in err, "rc=%s kept=%s err=%s" % (rc, kept, err[-400:]))
d = tree("n1c", M_FULL)
open(d + "/.QWEN.md.cg-0123456789abcdef", "wb").write(b"unknown bytes")
rc, out = cli(d, "--form", "full", "--carrier", "all", "--check")
report("R2-N1c --check says the next --write COPIES a temp file with unknown bytes to a never-pruned directory (it does not only 'remove')",
       "never-pruned" in out and "copies" in out, out[-400:])

# N2a: atomic_link keeps the displaced file, also when a second edit arrives while the link swap is undone
d = os.path.join(T, "n2a")
os.makedirs(d, exist_ok=True)
m = load()
lp = os.path.join(d, "L.md")
if os.path.lexists(lp):
    os.unlink(lp)
os.symlink("known-target", lp)
real2 = m._renameat2
calls = [0]


def r2l(s, t, f):
    calls[0] += 1
    if calls[0] == 1:
        os.unlink(t)
        open(t, "wb").write(b"operator edit")
        return real2(s, t, f)
    r = real2(s, t, f)
    os.unlink(s)                                  # the link the undo left at the temp name is replaced by an edit
    open(s, "wb").write(b"SECOND-EDIT")
    return r


m._renameat2 = r2l
try:
    m.atomic_link(lp, "new-target", None, {"link:known-target"})
    err = ""
except m.Changed as exc:
    err = str(exc)
m._renameat2 = real2
left = [f for f in os.listdir(d) if f != "L.md"]
report("R2-N2a atomic_link: a second edit during the undo keeps the file that holds it, and the error names it",
       len(left) == 1 and b"SECOND-EDIT" in rd(os.path.join(d, left[0])) and left[0] in err, "left=%s err=%s" % (left, err))

# N2b: --accept-root-change with several noted roots keeps a copy of EVERY one
d = tree("n2b", M_CORE)
for n in ("CLAUDE", "AGENTS", "GEMINI"):
    open(d + "/%s.md" % n, "ab").write(("\nNOTE-N2B-%s\n" % n).encode())
rc, out = cli(d, *w("cards", "--accept-root-change"))
miss = [n for n in ("CLAUDE", "AGENTS", "GEMINI") if not [x for x in where(d, ("NOTE-N2B-%s" % n).encode()) if "-replaced" in x]]
report("R2-N2b --accept-root-change with three noted roots: a '-replaced' copy of each", rc == 0 and not miss, "rc=%s miss=%s" % (rc, miss))

# N2c: without renameat2 the replaced file is still reported to the caller
d = os.path.join(T, "n2c")
os.makedirs(d, exist_ok=True)
m = load()
p = os.path.join(d, "X.md")
open(p, "wb").write(b"known")
ev2 = []
os.environ["HELIX_CARRIER_GENERATE_NO_EXCHANGE"] = "1"
try:
    m.atomic_write(p, b"new", 0o644, expect={"sha:" + sh(b"known")}, on_swap=lambda: ev2.append("swap"))
finally:
    del os.environ["HELIX_CARRIER_GENERATE_NO_EXCHANGE"]
report("R2-N2c the plain-rename fallback tells the caller the file was replaced", ev2 == ["swap"] and rd(p) == b"new", str(ev2))

# N5: the message of a failed write must not say a file was replaced and also that the named files were not touched
d = tree("n5", M_FULL)


def hook_n5(m):
    real = m._renameat2
    cnt = [0]

    def r2(s, t, f):
        cnt[0] += 1
        if cnt[0] == 2:
            open(t, "ab").write(b"\nEDIT-N5\n")
        return real(s, t, f)
    m._renameat2 = r2


rc = fork_run(d, w("core"), hook_n5, os.path.join(W, "n5.err"))
err = open(os.path.join(W, "n5.err")).read()
report("R2-N5 a message that lists replaced files does not also say 'the file(s) named above were not touched'",
       rc != 0 and "ALREADY replaced" in err and "named above were not touched" not in err, "rc=%s err=%s" % (rc, err[-500:]))

sys.exit(1 if FAILED else 0)
