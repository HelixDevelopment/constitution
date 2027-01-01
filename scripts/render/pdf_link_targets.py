#!/usr/bin/env python3
"""pdf_link_targets.py -- list the link targets (/URI actions) a PDF carries.

Usage:   python3 -I pdf_link_targets.py [--scheme S] FILE.pdf [FILE.pdf ...]
Output:  one line per target: "<file>\t<target>"; with --scheme only targets of that scheme.
Exit:    0 ok (even when nothing is listed), 2 a file is unreadable or is not a PDF.

Standard library only (zlib + re): a PDF written by WeasyPrint keeps its annotation dictionaries inside
compressed object streams, so a plain byte search of the file finds NOTHING (measured 2026-12-31 on
README.pdf: raw search 0, decompressed streams 425).  The same scan reads uncompressed bodies too.
Both string forms of a URI are decoded: literal "(...)" and hex "<...>".
"""
import re
import sys
import zlib

_LIT = re.compile(rb"/URI\s*\(((?:\\.|[^\\)])*)\)", re.S)
_HEX = re.compile(rb"/URI\s*<([0-9A-Fa-f\s]*)>")
_STREAM = re.compile(rb"stream\r?\n(.*?)endstream", re.S)


def _unescape(b):
    out = re.sub(rb"\\([0-7]{1,3})", lambda m: bytes([int(m.group(1), 8) & 255]), b)
    return re.sub(rb"\\(.)", rb"\1", out, flags=re.S)


def _targets(blob):
    for m in _LIT.finditer(blob):
        yield _unescape(m.group(1)).decode("latin-1")
    for m in _HEX.finditer(blob):
        h = re.sub(rb"\s", b"", m.group(1))
        if len(h) % 2:
            h += b"0"
        yield bytes.fromhex(h.decode()).decode("latin-1")


def targets(path):
    data = open(path, "rb").read()
    if not data.startswith(b"%PDF-"):
        raise ValueError("not a PDF (no %PDF- header)")
    found = list(_targets(data))
    for m in _STREAM.finditer(data):
        try:
            found.extend(_targets(zlib.decompress(m.group(1))))
        except zlib.error:
            continue
    return found


def main(argv):
    scheme = None
    if argv and argv[0] == "--scheme":
        scheme, argv = argv[1].lower(), argv[2:]
    if not argv:
        print(__doc__, file=sys.stderr)
        return 2
    rc = 0
    for p in argv:
        try:
            ts = targets(p)
        except (OSError, ValueError) as e:
            print(f"pdf_link_targets: {p}: {e}", file=sys.stderr)
            rc = 2
            continue
        for t in ts:
            if scheme is None or t.lower().startswith(scheme + ":"):
                print(f"{p}\t{t}")
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
