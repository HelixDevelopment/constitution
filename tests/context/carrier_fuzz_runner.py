#!/usr/bin/env python3
"""carrier_fuzz_runner.py — run scripts/context/carrier_generate.py with a signal, or a full disk, injected at ONE
file-operation point (the interrupt fuzz of tests/context/test_carrier_generate_interrupt.sh).
Run only on scratch trees (their config/carrier_forms.tsv is the test's own), never on the real carriers.

Purpose
    The test needs the tool to be stopped after every single file operation it makes, by a real signal, and
    needs the number of such operations. This runner loads the tool as a module, wraps the operations that
    change the file system (os.replace, os.rename, os.unlink, os.symlink, os.mkdir, os.rmdir, os.link, a
    creating os.open, the renameat2 call) and os.write, and delivers the signal to its own process right after
    the K-th operation. It changes nothing else: the tool's own code runs unmodified.
Usage
    carrier_fuzz_runner.py TOOL.py [tool arguments...]
Env (all optional)
    FUZZ_KILL_AT=K       send the signal after the K-th counted operation (1-based); unset: only count
    FUZZ_SIGNAL=KILL|TERM|INT|HUP   default KILL
    FUZZ_MIDWRITE=1      count os.write calls too and deliver the signal in the MIDDLE of the K-th counted
                         operation when it is a write: half of the bytes are written first
    FUZZ_EDIT_AT=K       with FUZZ_EDIT_FILE=P: append a marker line to P right after the K-th counted operation (an
                         editor saving a file at that moment), before any signal of the same operation
    FUZZ_COUNT_FILE=P    write the number of counted operations to P when the run ends normally
    FUZZ_ENOSPC_BYTES=B  after B bytes were written through os.write every os.write raises ENOSPC (a full disk
                         that stays full, also during a rollback)
Exit    the tool's exit status (a signal kills the process: 128+n from the shell)
Side-effects: none beyond what the tool does. Never use outside a throwaway clone.
Classification: universal (§11.4.17).
"""
import errno
import importlib.util
import os
import signal
import sys

SIGS = {"KILL": signal.SIGKILL, "TERM": signal.SIGTERM, "INT": signal.SIGINT, "HUP": signal.SIGHUP}


def main(argv):
    tool = argv[0]
    spec = importlib.util.spec_from_file_location("cg", tool)
    cg = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cg)
    kill_at = int(os.environ["FUZZ_KILL_AT"]) if os.environ.get("FUZZ_KILL_AT") else None
    sig = SIGS[os.environ.get("FUZZ_SIGNAL", "KILL")]
    mid = os.environ.get("FUZZ_MIDWRITE") == "1"
    budget = int(os.environ["FUZZ_ENOSPC_BYTES"]) if os.environ.get("FUZZ_ENOSPC_BYTES") else None
    state = {"n": 0, "written": 0}

    edit_at = int(os.environ["FUZZ_EDIT_AT"]) if os.environ.get("FUZZ_EDIT_AT") else None
    edit_file = os.environ.get("FUZZ_EDIT_FILE")

    def tick():
        state["n"] += 1
        if edit_at is not None and edit_file and state["n"] == edit_at:
            with open(edit_file, "ab") as fh:
                fh.write(b"\nFUZZ-EDIT-MARKER\n")
        if kill_at is not None and state["n"] == kill_at:
            os.kill(os.getpid(), sig)

    def wrap(name):
        real = getattr(os, name)

        def f(*a, **k):
            r = real(*a, **k)
            tick()
            return r
        setattr(os, name, f)

    for name in ("replace", "rename", "unlink", "symlink", "mkdir", "rmdir", "link"):
        wrap(name)
    real_open = os.open

    def fopen(path, flags, *a, **k):
        fd = real_open(path, flags, *a, **k)
        if flags & os.O_CREAT:
            tick()
        return fd
    os.open = fopen
    real_write = os.write

    def fwrite(fd, data):
        if budget is not None and state["written"] >= budget:
            raise OSError(errno.ENOSPC, "No space left on device (injected)")
        if mid:
            state["n"] += 1
            if kill_at is not None and state["n"] == kill_at and len(data) > 1:
                half = real_write(fd, bytes(data[:len(data) // 2]))
                state["written"] += half
                os.kill(os.getpid(), sig)
                return half
        n = real_write(fd, data)
        state["written"] += n
        return n
    os.write = fwrite
    real_ren2 = cg._renameat2

    def fren2(*a, **k):
        r = real_ren2(*a, **k)
        tick()
        return r
    cg._renameat2 = fren2
    rc = cg.main(argv[1:])
    cf = os.environ.get("FUZZ_COUNT_FILE")
    if cf:
        with open(cf, "w") as fh:
            fh.write("%d\n" % state["n"])
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
