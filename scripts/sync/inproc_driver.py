#!/usr/bin/python3 -I
"""scripts/sync/inproc_driver.py -- test-only driver for tests/sync/test_robustness.sh (never used by the engine).

It loads the REAL engine module (scripts/sync/sync_all_upstreams.py, or the mutated copy next to $SX_ENGINE),
applies ONE named fault at a point that no external program can reach in time (the microseconds between two
statements of the engine), runs the engine's own main() against real git repositories, and prints one line
``DRIVER {"rc": <exit status>, "markers": [<op of every write_marker call>]}`` on stdout. Each fault is a test
double for the ENVIRONMENT (a signal, the clock, the kernel), never for git or for the engine's logic: every git
call still reaches the real binary. Review round 7 (RV6-1, RV6-3).

Usage: inproc_driver.py <engine.py> <fault> <engine argv...>
Faults:
  stop-after-marker      the stop signal lands right after a write's marker is written (STOP_REQUESTED)
  deadline-after-marker  the run deadline passes right after a write's marker is written
  stop-before-marker     the stop signal lands right after the write-time branch re-check (step 4), before the
                         write's marker would be written
  deadline-before-marker the run deadline passes at the same point
  spawn-fails-write      the kernel cannot start the write's git process (Popen raises OSError) for merge,
                         checkout or add; every other call runs
  hardstop-after-stage-marker   the second stop signal lands right after the stage-pin marker is written
  hardstop-before-stage-marker  the second stop signal lands right after the child's post-write branch read (the
                         first final read_branch), before the stage-pin marker would be written; since review
                         round 13 the parent's pre-add index read is refused first, so the marker site is not reached
  hardstop-after-pre-index  the second stop signal lands right after the parent's pre-add index read answered (round
                         13, mutant S04): the stage-pin marker site is the next step; ``fired`` names the parent
  flock-error-root       the root run lock's flock fails with ENOLCK (not "held by another run")
  flock-error-repo       the first per-repository run lock's flock fails with ENOLCK
  flock-held-repo        control: the first per-repository flock fails with EWOULDBLOCK (another run holds it)
Review round 8 (RV7-1, the marker state machine); the driver also prints every write git it saw start, with what
the marker of that write's git dir held at that moment (``spawns``), and the bytes of every marker it planted:
  kill-first-add         the FIRST 'add' (a stage-pin) is ended by its own limit and SIGKILLed: the parent's
                         index.lock is created and the call returns 'timeout' (what a SIGKILLed git add leaves)
  kill-first-add-then-wipe  as kill-first-add, then the parent's marker AND index.lock are removed before the
                         next advance-pin starts (only the run's own state remembers the killed write)
  plant-<site>           a FOREIGN marker (not written by this run) is put into the git dir of the write at <site>
                         (ff, pin, follow, stage) right before that write asks for its marker (begin_write)
  race-<site>            the same marker appears in the window between begin_write's checks and the marker's
                         creation (only O_EXCL can see it)
  swap-<site>            the foreign marker replaces the write's own marker right after it was created, before
                         git starts (Runner.run's token check must see it)
  plant-pinparent        the foreign marker is put into the ROOT's git dir before an advance-pin starts
  lock-pinparent         an index.lock (a user's git) appears in the ROOT's git dir before an advance-pin starts
  lock-parent-at-pin-checkout  the same lock appears while the advance-pin checkout runs (after step 3a passed):
                         only the stage-pin's own begin_write can see it
  stop-at-pin-checkout   the stop signal lands while the advance-pin checkout runs (its second half, the stage-pin
                         add, must still run, holding its marker)
  none                   no fault (a control run with the spawn audit)
Review round 9 (RV8-1, RV8-3):
  vanish-<site>          the write's own marker is REMOVED right after it was created, before git starts (Runner.run's
                         token check must refuse: a write never starts without its marker; reviewer mutant W03)
  lockspawn:<lock>:<site>  a lock file (git-dir relative, or common/<path> for the common dir) appears right before
                         the write git of <site> starts and is removed right after it ended: another git process
                         that held the lock while the engine's write ran (git then fails, possibly half-way)
Review round 10 (RV9-6):
  lockspawn:<lock>:<site>:wt  as lockspawn, and the write also leaves an untracked work-tree file
                         (stray_by_write.txt) before git refuses: a failed write that changed ONLY the work tree
                         (a model of the class; git 2.53 itself was not measured to do this)
CON-537:
  lockspawn:<lock>:ff:wt-target  as lockspawn, and the write put the TARGET tree's content of a TRACKED path
                         (README) into the work tree before git refused: a failed write whose work-tree change IS
                         the target's content, so it can be attributed to the write
  lockspawn:<lock>:ff:wt-user  as lockspawn, and a USER edit (content equal to neither the index nor the target)
                         landed in that tracked path before git refused: never attributable to the write
"""

import errno
import importlib.util
import json
import os
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
import subprocess
import sys

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)

WRITES = ("merge", "checkout", "add")
SITES = {
    "ff": "fast-forward",
    "pin": "advance-pin",
    "follow": "follow-pin",
    "stage": "stage-pin",
}


class Proxy:
    """Delegates every attribute to ``real`` except the ones given."""

    def __init__(self, real, **over):
        self._real = real
        self.__dict__.update(over)

    def __getattr__(self, name):
        return getattr(self._real, name)


def main(argv):
    eng_path, fault, args = argv[0], argv[1], argv[2:]
    spec = importlib.util.spec_from_file_location("sync_engine_inproc", eng_path)
    # spec_from_file_location is typed Optional; a failure here means eng_path vanished, which must
    # fail loudly with a named error rather than surface as an AttributeError on None later.
    assert spec is not None and spec.loader is not None, (
        f"cannot load engine from {eng_path}"
    )
    eng = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(eng)
    markers = []
    BEGIN = hasattr(
        eng, "begin_write"
    )  # the round-8 engine; the round-7 engine (control needle) has none
    orig_marker = eng.write_marker
    created = {}  # git dir -> bytes of the LAST marker this run created there
    spawns = []
    planted = {}  # git dir -> bytes of the foreign marker the driver planted
    vanished = set()  # git dirs whose own marker the driver removed (vanish-<site>)

    def deadline_now():
        eng.Runner.remaining = lambda self: -1.0

    def marker(gitdir, op, target, run_id, *rest, **kw):
        markers.append(op)
        site = SITES.get(fault.partition("-")[2])
        if (
            site == op
            and os.path.realpath(gitdir) not in planted
            and (
                fault.startswith("race-") or (fault.startswith("plant-") and not BEGIN)
            )
        ):
            plant(
                gitdir
            )  # race-: after begin_write's checks; plant- on an engine without begin_write (round 7)
        done = orig_marker(gitdir, op, target, run_id, *rest, **kw)
        if done in (True, "written"):
            try:
                with open(os.path.join(gitdir, eng.WRITE_MARKER), "rb") as f_:
                    created[os.path.realpath(gitdir)] = f_.read()
            except OSError:
                pass
            if (
                fault.startswith("swap-")
                and site == op
                and os.path.realpath(gitdir) not in planted
            ):
                plant(gitdir)  # after the marker was created, before git starts
            if (
                fault.startswith("vanish-")
                and site == op
                and os.path.realpath(gitdir) not in vanished
            ):
                vanished.add(os.path.realpath(gitdir))
                os.unlink(
                    os.path.join(gitdir, eng.WRITE_MARKER)
                )  # after the marker was created, before git starts
        if fault == "stop-after-marker":
            eng.STOP_REQUESTED.set()
        elif fault == "deadline-after-marker":
            deadline_now()
        elif fault == "hardstop-after-stage-marker" and op == "stage-pin":
            eng.STOP_REQUESTED.set()
            eng.HARD_STOP.set()
        return done

    eng.write_marker = marker

    if fault in ("stop-before-marker", "deadline-before-marker"):
        orig_branch, seen = eng.read_branch, []

        def branch(r, repo, final=False):
            got = orig_branch(r, repo, final)
            seen.append(repo)
            if (
                not final and seen.count(repo) == 2
            ):  # the write-time re-check of step 4 (the first is inspection)
                if fault == "stop-before-marker":
                    eng.STOP_REQUESTED.set()
                else:
                    deadline_now()
            return got

        eng.read_branch = branch

    if fault == "hardstop-before-stage-marker":
        orig_branch2 = eng.read_branch

        def branch2(r, repo, final=False):
            got = orig_branch2(r, repo, final)
            if final and not eng.HARD_STOP.is_set():
                eng.STOP_REQUESTED.set()
                eng.HARD_STOP.set()
            return got

        eng.read_branch = branch2

    fired = []
    if fault == "hardstop-after-pre-index":
        orig_idx = eng.index_gitlinks

        def idx(r, repo, final=False, raw=None):
            got = orig_idx(r, repo, final=final, raw=raw)
            if (
                final
                and raw is not None
                and got is not None
                and not eng.HARD_STOP.is_set()
                and markers[-1:] == ["advance-pin"]
            ):
                fired.append(
                    os.path.realpath(repo)
                )  # the parent's pre-add read answered; the stop lands now
                eng.STOP_REQUESTED.set()
                eng.HARD_STOP.set()
            return got

        eng.index_gitlinks = idx

    if fault == "spawn-fails-write":
        real_popen = eng.subprocess.Popen

        def popen(argv_, *a, **k):
            # argv_ = <git> -C <repo> (-c k=v)... --no-optional-locks <subcommand> ... (git_argv)
            i = (
                argv_.index("--no-optional-locks") + 1
                if "--no-optional-locks" in argv_
                else len(argv_)
            )
            if argv_[i : i + 1] and argv_[i] in WRITES:
                raise OSError(
                    errno.EACCES, "Permission denied (inproc_driver: spawn-fails-write)"
                )
            return real_popen(argv_, *a, **k)

        eng.subprocess = Proxy(eng.subprocess, Popen=popen)

    if fault.startswith("flock-"):
        real_flock, n = eng.fcntl.flock, []

        def flock(fd, how):
            n.append(fd)
            if (fault == "flock-error-root" and len(n) == 1) or (
                fault != "flock-error-root" and len(n) == 2
            ):
                if fault == "flock-held-repo":
                    raise BlockingIOError(
                        errno.EWOULDBLOCK, "Resource temporarily unavailable"
                    )
                raise OSError(
                    errno.ENOLCK, f"No locks available (inproc_driver: {fault})"
                )
            return real_flock(fd, how)

        eng.fcntl = Proxy(eng.fcntl, flock=flock)

    def plant(gitdir):
        data = json.dumps(
            {
                "op": "fast-forward",
                "target": "0" * 40,
                "run_id": "planted-by-driver",
                "write_id": "planted:0:0",
                "started": "x",
            }
        ).encode()
        with open(os.path.join(gitdir, eng.WRITE_MARKER), "wb") as f_:
            f_.write(data)
        planted[os.path.realpath(gitdir)] = data

    def gitdir_of(repo):
        out = subprocess.run(
            ["git", "-C", repo, "rev-parse", "--absolute-git-dir"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=False,
        ).stdout.strip()
        return out

    if fault.startswith("plant-") and BEGIN:
        orig_begin = eng.begin_write

        def begin(r, gitdir, op, target, final=False, **kw):  # kw: pre_hidden (CON-537 round 5), later keywords
            if SITES.get(fault[6:]) == op and os.path.realpath(gitdir) not in planted:
                plant(gitdir)
            return orig_begin(r, gitdir, op, target, final, **kw)

        eng.begin_write = begin

    if fault == "plant-pinparent":
        orig_wg0 = eng.write_git

        def wg0(r, repo, op, target):
            if op == "advance-pin" and not planted:
                plant(
                    repo.parent.rec.get("_gitdir") or ""
                )  # in the ROOT's git dir, before the advance starts
            return orig_wg0(r, repo, op, target)

        eng.write_git = wg0

    pend = []  # lock-parent-at-pin-checkout: the parent's git dir of the advance-pin under way
    if fault in ("lock-pinparent", "lock-parent-at-pin-checkout"):
        orig_wg1, locked = eng.write_git, []

        def wg1(r, repo, op, target):
            if op == "advance-pin" and not locked:
                pg = repo.parent.rec.get("_gitdir") or ""
                if fault == "lock-pinparent":
                    open(
                        os.path.join(pg, "index.lock"), "w"
                    ).close()  # a user's git holds the ROOT's index
                else:
                    pend.append(pg)
                locked.append(pg)
            return orig_wg1(r, repo, op, target)

        eng.write_git = wg1

    if fault == "kill-first-add-then-wipe":
        orig_wg, pins = eng.write_git, []

        def wg(r, repo, op, target):
            if op == "advance-pin":
                pins.append(repo)
                if len(pins) == 2:
                    pg = repo.parent.rec.get("_gitdir") or ""
                    for n in (eng.WRITE_MARKER, "index.lock"):
                        try:
                            os.unlink(os.path.join(pg, n))
                        except FileNotFoundError:
                            pass
            return orig_wg(r, repo, op, target)

        eng.write_git = wg

    real_run_git = eng.proc_run_git
    adds = []
    lockspawn = fault.split(":") if fault.startswith("lockspawn:") else None
    lock_done = []
    SUB_OF = {"ff": "merge", "pin": "checkout", "follow": "checkout", "stage": "add"}

    def common_of(repo):
        return subprocess.run(
            [
                "git",
                "-C",
                repo,
                "rev-parse",
                "--path-format=absolute",
                "--git-common-dir",
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=False,
        ).stdout.strip()

    def run_git(git_bin, repo, args_, env, limit, level=1):
        if args_[:1] and args_[0] in WRITES:
            gd = gitdir_of(repo)
            try:
                with open(os.path.join(gd, eng.WRITE_MARKER), "rb") as f_:
                    now = f_.read()
            except OSError:
                now = None
            spawns.append(
                {
                    "sub": args_[0],
                    "gitdir": gd,
                    "marker": now is not None,
                    "own": now is not None and now == created.get(os.path.realpath(gd)),
                    "planted": now is not None
                    and now == planted.get(os.path.realpath(gd)),
                }
            )
            if args_[0] == "checkout" and fault == "stop-at-pin-checkout":
                eng.STOP_REQUESTED.set()
            if (
                args_[0] == "checkout"
                and fault == "lock-parent-at-pin-checkout"
                and pend
            ):
                open(
                    os.path.join(pend.pop(), "index.lock"), "w"
                ).close()  # after step 3a, while the child moves
            if lockspawn and not lock_done and args_[0] == SUB_OF[lockspawn[2]]:
                rel = lockspawn[1]
                base = common_of(repo) if rel.startswith("common/") else gd
                lk = os.path.join(base, rel.removeprefix("common/"))
                lock_done.append(lk)
                os.makedirs(os.path.dirname(lk), exist_ok=True)
                open(
                    lk, "w"
                ).close()  # another git process holds this lock while the engine's write runs
                if lockspawn[3:] == [
                    "wt"
                ]:  # the write changed the work tree only, then failed (RV9-6 model)
                    with open(os.path.join(repo, "stray_by_write.txt"), "w") as f_:
                        f_.write("left by a failed write\n")
                if lockspawn[3:] in (
                    ["wt-target"],
                    ["wt-user"],
                ):  # CON-537: a TRACKED work-tree change, then a
                    tgt = (
                        args_[2].removesuffix("^{commit}")
                        if args_[0] == "merge"
                        else ""
                    )  # the write's target
                    want = (
                        subprocess.run(
                            [git_bin, "-C", repo, "show", tgt + ":README"],
                            stdin=subprocess.DEVNULL,
                            stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL,
                            check=False,
                        ).stdout
                        if lockspawn[3:] == ["wt-target"]
                        else b"a user edit\n"
                    )
                    with open(os.path.join(repo, "README"), "wb") as f_:
                        f_.write(want)
                try:
                    return real_run_git(git_bin, repo, args_, env, limit, level)
                finally:
                    os.unlink(lk)  # ... and has ended
            if args_[0] == "add" and fault.startswith("kill-first-add"):
                adds.append(repo)
                if len(adds) == 1:
                    open(
                        os.path.join(gd, "index.lock"), "w"
                    ).close()  # what a SIGKILLed git add leaves
                    return (
                        "timeout",
                        None,
                        "",
                        f"timeout after {int(limit)}s; ended by SIGKILL",
                    )
        return real_run_git(git_bin, repo, args_, env, limit, level)

    eng.proc_run_git = run_git

    rc = eng.main(args)
    left = {}
    for gd, data in planted.items():
        try:
            with open(os.path.join(gd, eng.WRITE_MARKER), "rb") as f_:
                left[gd] = f_.read() == data
        except OSError:
            left[gd] = False
    sys.stdout.flush()
    sys.stderr.flush()
    print(
        "DRIVER "
        + json.dumps(
            {
                "rc": rc,
                "markers": markers,
                "spawns": spawns,
                "planted_intact": left,
                "fired": fired,
            }
        )
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
