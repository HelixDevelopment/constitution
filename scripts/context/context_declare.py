#!/usr/bin/env python3
"""context_declare engine: validate a declaration against the router tables and write it for the hook (WP4).

Purpose : a declaration names a phase, an action class and anchors; it is checked against config/context and the card
          catalog, then written atomically as declaration.json. It never removes anything from a selection.
Usage   : context_declare.py [--root DIR] [--state-dir DIR] [--phase P] [--class NAME] [--add ID]...
Exit    : 0 written / 2 unusable option, unknown class or anchor, unreadable tables (nothing written)
Side-effects: one 0600 file in the state directory (0700). Text of the declaration is not logged anywhere.
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", default=os.path.abspath(os.path.join(HERE, "..", "..")))
    ap.add_argument("--state-dir", default=None)
    ap.add_argument("--phase", default=None)
    ap.add_argument("--class", dest="cls", default=None)
    ap.add_argument("--add", action="append", default=[])
    try:
        a = ap.parse_args(argv)
    except SystemExit:
        return 2
    if not (a.phase or a.cls or a.add):
        sys.stderr.write("context_declare: give at least one of --phase, --class, --add\n")
        return 2
    if a.phase is not None and not re.fullmatch(r"[A-Za-z0-9_.-]{1,40}", a.phase):
        sys.stderr.write("context_declare: --phase must be 1 to 40 letters, digits, dot, dash or underscore\n")
        return 2
    import router
    from delivery_log import LedgerError, state_dir
    try:
        d = router.load_data(a.root)
        sdir = state_dir(a.state_dir)
    except (router.DataError, LedgerError) as exc:
        sys.stderr.write("context_declare: %s\n" % exc)
        return 2
    names = [c["name"] for c in d["classes"]["classes"]]
    if a.cls is not None and a.cls not in names:
        sys.stderr.write("context_declare: unknown class; known classes: %s\n" % ", ".join(names))
        return 2
    ids = [x.lstrip("\u00a7") for x in a.add]
    for i in ids:
        if i not in d["cards"]:
            sys.stderr.write("context_declare: unknown anchor %s\n" % i[:40])
            return 2
    rec = {"class": a.cls, "add": ids, "phase": a.phase}
    try:
        os.makedirs(sdir, mode=0o700, exist_ok=True)
        tmp = os.path.join(sdir, "declaration.json.tmp%d" % os.getpid())
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump({k: v for k, v in rec.items() if v}, fh, sort_keys=True)
        os.replace(tmp, os.path.join(sdir, "declaration.json"))
    except OSError as exc:
        sys.stderr.write("context_declare: not written: %s\n" % type(exc).__name__)
        return 2
    sys.stdout.write("declared: class=%s add=%d phase=%s (read at the next hook event; a declaration only adds; the phase is "
                     "recorded and changes no selection)\n" % (a.cls or "-", len(ids), a.phase or "-"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
