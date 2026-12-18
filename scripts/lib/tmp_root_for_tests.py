"""tmp_root_for_tests.py -- Python front end of scripts/lib/tmp_root_for_tests.sh (the one implementation of the rule).

make_base(prefix, need_bytes) returns a fresh private directory chosen by the shell library: the operator's TMPDIR when it is
outside the PASSWD home and not /tmp, else the sanctioned work-data location, after the free-space floor and the byte budget
were checked (section 12.9). It raises RuntimeError when the library refuses. The directory is removed at normal exit and on
SIGTERM/SIGINT/SIGHUP; a SIGKILL leaves it in the work-data area, never in the checkout.
"""
import atexit, os, pathlib, shutil, signal, subprocess

_LIB = pathlib.Path(__file__).resolve().with_name("tmp_root_for_tests.sh")
_made = []


def _rm(path):
    r = os.path.realpath(path)
    if os.path.islink(path) or not os.path.isdir(r) or not any(r == m for m in _made):
        return
    for dp, dn, _ in os.walk(r):
        for d in dn:
            p = os.path.join(dp, d)
            if not os.path.islink(p):
                os.chmod(p, 0o755)
    shutil.rmtree(r, ignore_errors=True)


def remove(path):
    """Remove a directory made by make_base now (not only at exit); anything else is refused."""
    _rm(path)
    r = os.path.realpath(path)
    if r in _made:
        _made.remove(r)


def _cleanup_all():
    for m in list(_made):
        _rm(m)


def make_base(prefix, need_bytes):
    p = subprocess.run(["bash", str(_LIB), prefix, str(int(need_bytes))], capture_output=True, text=True)
    if p.returncode != 0 or not p.stdout.strip():
        raise RuntimeError("tmp_root_for_tests refused (rc=%d): %s" % (p.returncode, p.stderr.strip()))
    base = os.path.realpath(p.stdout.strip())
    if not _made:
        atexit.register(_cleanup_all)
        for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            signal.signal(s, lambda n, f: (_cleanup_all(), os._exit(128 + n)))
    _made.append(base)
    return base
