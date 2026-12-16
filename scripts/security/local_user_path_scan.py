#!/usr/bin/env python3
"""local_user_path_scan.py - read-only scan of tracked content for the local account name.

Rule (CM-NO-LOCAL-USER-PATHS, section 11.4.10 / 11.4.303)
    The local account name, in ANY letter case, must not occur in any tracked
    blob or tracked path. The rule is about the NAME, not about path shapes, so
    no path separator or path form can be missed: a home-directory path holds
    the name. One extra rule covers a TRUNCATED name (first 5 or more
    characters, not the whole name) right after home, Users, media, mnt or tmp.

Views each blob is read through
    raw bytes; UTF-16 and UTF-32 (both byte orders); decoded escapes (percent,
    HTML entities, \\uXXXX, \\xNN, octal, backslashes dropped, repeated);
    invisible characters removed (soft hyphen, zero width, BOM); markup tags
    removed; joined lines (also across a trailing dash); base64 (all three
    alignments, also wrapped); hex (also of the UTF-16 spellings); zip members,
    gzip, xz, lzma, bzip2, zstd and zlib streams (nested up to 4 levels); PDF
    text layer and PDF Flate streams; PNG compressed chunks; SQLite cells and
    schema objects; the tracked path itself. A symlink's blob is its target
    text. A 7z, lz4 or rar file, a corrupt container, a declared compressed
    stream that cannot be inflated, or any unexpected error is BLIND, never a
    pass.

Out of scope (stated, not silently)
    NOT DETECTED: text drawn inside images (no OCR); the name split by a space,
    punctuation, a NUL byte or "&period;"; reversed or rot13 text; fullwidth or
    other look-alike letters inside the first 5 characters; mixed-case base64;
    base64 of compressed data; base64 of base64; base32; raw deflate without a
    container; a truncated name shorter than 5 characters or not right after
    home, Users, media, mnt or tmp; encodings not listed above. Also outside
    the scan: untracked files; submodule content (its own repository); history
    before the scanned tree; another operator's account name (the scan looks
    for the running account).

What is scanned
    The git INDEX (`git ls-files -s`), or the tree of --rev. Never the worktree.
    The exclusions file is read from that same tree (--exclusions is a test
    seam).

Exclusions (TSV: kind, path, pin, reason, item; exact paths, no globs)
    file   pin = sha256 of the whole blob (hash-recorded evidence).
    lines  pin = <sha256 of one line without newline>:<occurrences in that line>
           one row per occurrence of such a line; no other view may hold more.
    cells  pin = <sha256 of one SQLite cell or schema text>:<occurrences in it>
           one row per such unit; no other view may hold more.
    owed   pin = sha256 of the whole blob; reported as OWED, never as clean.
    A row that no longer matches is STALE and fails. A new or changed
    occurrence is a HIT and fails. A row never exempts more than it pins.

Output
    Paths, view names and counts only. File CONTENT is never printed. Every
    output line passes one redaction of the name and of each piece of it of 5
    or more characters.

Usage
    local_user_path_scan.py scan [--root R] [--rev REV] [--exclusions TSV] [--json OUT]
    local_user_path_scan.py selftest
    local_user_path_scan.py pins [--root R] [--rev REV] PATH...   (print exclusion pins)
    Account name: HELIX_LOCAL_USER (test seam) or the password database.

Exit codes
    0 PASS, 1 FAIL (hit or stale row), 2 BLIND, 64 usage.

Side effects
    Read-only on the repository. PDF and SQLite blobs are copied to a private
    temporary directory that is removed. No network.

Dependencies
    python3 >= 3.14 (compression.zstd), git, pdftotext (only when a PDF is
    scanned).
"""
import base64
import bz2
import collections
import gzip
import hashlib
import html
import io
import json
import lzma
import os
import pwd
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import urllib.parse
import zipfile
import zlib
from compression import zstd

MAX_DEPTH = 4
MAX_BYTES = 256 * 1024 * 1024
GENERIC = {"root", "user", "admin", "runner", "build", "ubuntu"}
PINS = {"file": r"[0-9a-f]{64}", "owed": r"[0-9a-f]{64}",
        "lines": r"[0-9a-f]{64}:[1-9][0-9]*", "cells": r"[0-9a-f]{64}:[1-9][0-9]*"}
DEFAULT_EXCLUSIONS = "docs/security/local_path_mask_exclusions.tsv"
# characters that print as nothing: soft hyphen, zero width space/joiners, word joiner, BOM
INVISIBLE = "\u00ad\u200b\u200c\u200d\u2060\ufeff"
INVIS_STR = re.compile("[%s]" % INVISIBLE)
INVIS = re.compile(b"|".join(re.escape(c.encode()) for c in INVISIBLE))
ESC = re.compile(rb"%[0-9a-fA-F]{2}|&#|&[a-zA-Z]+;|\\")
UESC = re.compile(rb"\\(?:u00|x)([0-9a-fA-F]{2})")
OESC = re.compile(rb"\\([0-3][0-7]{2})")
TAG = re.compile(rb"<[^<>]{0,400}>")


class Blind(Exception):
    pass


class Name:
    def __init__(self, name):
        if len(name) < 3 or name.lower() in GENERIC:
            raise Blind("the account name is too short or too generic to scan for")
        self.text = name.lower()
        self.b = self.text.encode()
        self.wide = [self.text.encode(c) for c in ("utf-16-le", "utf-16-be", "utf-32-le", "utf-32-be")]
        self.hex = [self.b.hex().encode()] + [w.hex().encode() for w in self.wide[:2]]
        self.b64 = set()
        for spelled in (self.text, self.text.capitalize(), self.text.upper()):
            raw = spelled.encode()
            for off in range(3):
                enc = base64.b64encode(b"\0" * off + raw)
                first = (off * 8 + 5) // 6
                last = (off + len(raw)) * 8 // 6
                self.b64.add(enc[first:last])
        cuts = [self.text[:k] for k in range(len(self.text) - 1, 4, -1)]
        self.trunc = None
        if cuts:
            alt = "|".join(re.escape(c) for c in cuts)
            self.trunc = re.compile(
                (r"(?:home|users|media|mnt|tmp)(?:[\\/._'\", -]|%2f){1,6}(?:" + alt + r")(?![a-z0-9])").encode())
        pieces = {self.text[i:j] for i in range(len(self.text))
                  for j in range(i + min(5, len(self.text)), len(self.text) + 1)}
        self.pieces = re.compile("|".join(re.escape(p) for p in sorted(pieces, key=len, reverse=True)), re.I)

    def redact(self, s):
        return self.pieces.sub("<U>", s)


def decode_escapes(low):
    cur = low
    for _ in range(4):
        new = urllib.parse.unquote_to_bytes(INVIS.sub(b"", cur))
        text = INVIS_STR.sub("", html.unescape(new.decode("latin-1")))
        new = text.encode("latin-1", "replace")
        new = UESC.sub(lambda m: bytes([int(m.group(1), 16)]), new)
        new = OESC.sub(lambda m: bytes([int(m.group(1), 8)]), new)
        new = INVIS.sub(b"", new.replace(b"\\", b"").lower())
        if new == cur:
            break
        cur = new
    return cur


def text_views(data, name):
    """(view, count) for the byte-level views of one blob."""
    low = data.lower()
    raw = low.count(name.b)
    if raw:
        yield "raw", raw
    wide = sum(low.count(w) for w in name.wide)
    if wide:
        yield "utf16-32", wide
    decoded = low
    if ESC.search(low) or INVIS.search(low):
        decoded = decode_escapes(low)
        extra = decoded.count(name.b) - raw
        if extra > 0:
            yield "escaped", extra
    if b"<" in decoded:
        outside = sum(part.count(name.b) for part in TAG.split(decoded))
        extra = TAG.sub(b"", decoded).count(name.b) - outside
        if extra > 0:
            yield "markup", extra
    if b"\n" in low:
        extra = max(re.sub(mark + rb"\r?\n[ \t]*", b"", low).count(name.b) for mark in (rb"\\?", rb"-?")) - raw
        if extra > 0:
            yield "wrapped", extra
    flat = re.sub(rb"[\r\n]+[ \t]*", b"", data)
    n = sum(flat.count(n64) for n64 in name.b64)
    if n:
        yield "base64", n
    n = sum(low.count(h) for h in name.hex)
    if n:
        yield "hex", n
    if name.trunc:
        n = len(name.trunc.findall(low))
        if n:
            yield "truncated", n


def inflate(data, make):
    try:
        with make(io.BytesIO(data)) as f:
            out = f.read(MAX_BYTES + 1)
    except Exception as exc:
        raise Blind("corrupt or unreadable compressed stream (%s)" % type(exc).__name__)
    if len(out) > MAX_BYTES:
        raise Blind("compressed stream larger than the scan limit")
    return out


def unzlib(data, what):
    """A whole zlib stream, or Blind: a partial or unreadable stream is never clean."""
    d = zlib.decompressobj()
    try:
        out = d.decompress(data, MAX_BYTES + 1)
    except zlib.error:
        raise Blind("unreadable %s" % what)
    if len(out) > MAX_BYTES or not d.eof:
        raise Blind("truncated or oversized %s" % what)
    return out


def pdf_views(data, name):
    for m in re.finditer(rb"(?<!end)stream\r?\n", data):
        head = data[max(0, m.start() - 4096):m.start()]
        head = head[max(head.rfind(b" obj"), 0):]
        if b"/FlateDecode" in head or b"/Fl " in head:
            out = unzlib(data[m.end():], "PDF Flate stream")
        else:
            try:
                out = zlib.decompressobj().decompress(data[m.end():], MAX_BYTES)
            except zlib.error:
                continue  # not a Flate stream; its raw bytes are already scanned
        for view, n in text_views(out, name):
            yield "pdf-stream-" + view, n
    tool = shutil.which("pdftotext")
    if not tool:
        raise Blind("pdftotext is missing and a PDF is tracked")
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "in.pdf")
        with open(path, "wb") as f:
            f.write(data)
        run = subprocess.run([tool, "-q", path, "-"], capture_output=True, timeout=300)
    if run.returncode != 0:
        raise Blind("pdftotext failed on a tracked PDF")
    for view, n in text_views(run.stdout, name):
        yield "pdf-text-" + view, n


def sqlite_units(data, name, compact=False):
    """Every value a SQLite database holds: each table cell and each schema text.

    Returns [(table, column, value bytes)], and with compact=True also the
    bytes of a VACUUMed copy (no free pages, no trailing bytes)."""
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "in.db")
        with open(path, "wb") as f:
            f.write(data)
        try:
            con = sqlite3.connect("file:%s?mode=ro&immutable=1" % path, uri=True)
            con.text_factory = bytes
            units = []
            tables = []
            for kind, tname, tbl, sql in con.execute("select type, name, tbl_name, sql from sqlite_master"):
                if kind == b"table":
                    tables.append(tname.decode())
                for col, val in (("name", tname), ("tbl_name", tbl), ("sql", sql)):
                    if isinstance(val, bytes):
                        units.append(("sqlite_master", col, val))
            for t in tables:
                cur = con.execute('select * from "%s"' % t.replace('"', '""'))
                cols = [c[0] for c in cur.description]
                for row in cur:
                    units += [(t, col, val) for col, val in zip(cols, row) if isinstance(val, bytes)]
            small = None
            if compact:
                copy = os.path.join(tmp, "vacuum.db")
                con.execute("vacuum into ?", (copy,))
                with open(copy, "rb") as f:
                    small = f.read()
            con.close()
        except sqlite3.Error as exc:
            raise Blind("unreadable SQLite database (%s)" % type(exc).__name__)
    return units, small


def cell_hits(units, name, depth=0):
    """Yield (table, column, value, views Counter) for every unit holding the name."""
    for t, col, val in units:
        found = collections.Counter()
        for view, n in views(val, name, depth + 1):
            found[view] += n
        if found:
            yield t, col, val, found


def views(data, name, depth=0):
    """(view, count) for a blob, containers opened."""
    if depth > MAX_DEPTH:
        raise Blind("container nesting deeper than the scan limit")
    yield from text_views(data, name)
    head = data[:16]
    if head.startswith(b"SQLite format 3\0"):
        for _, _, _, found in cell_hits(sqlite_units(data, name)[0], name, depth):
            for view, n in found.items():
                yield "sqlite-" + view, n
    elif head.startswith(b"PK\x03\x04"):
        try:
            z = zipfile.ZipFile(io.BytesIO(data))
            members = [(i.filename, z.read(i)) for i in z.infolist() if i.file_size <= MAX_BYTES]
            if len(members) != len(z.infolist()):
                raise Blind("zip member larger than the scan limit")
        except Blind:
            raise
        except Exception as exc:
            raise Blind("corrupt or unreadable zip (%s)" % type(exc).__name__)
        for member, body in members:  # a member name is stored raw, the raw view sees it
            for view, n in views(body, name, depth + 1):
                yield "zip-" + view, n
    elif head.startswith(b"\x1f\x8b"):
        for view, n in views(inflate(data, lambda b: gzip.GzipFile(fileobj=b)), name, depth + 1):
            yield "gzip-" + view, n
    elif head.startswith(b"\xfd7zXZ\x00"):
        for view, n in views(inflate(data, lzma.LZMAFile), name, depth + 1):
            yield "xz-" + view, n
    elif head.startswith(b"BZh") and head[3:4] in b"123456789" and data[4:10] == b"1AY&SY":
        for view, n in views(inflate(data, bz2.BZ2File), name, depth + 1):
            yield "bzip2-" + view, n
    elif head.startswith(b"\x28\xb5\x2f\xfd"):
        for view, n in views(inflate(data, zstd.ZstdFile), name, depth + 1):
            yield "zstd-" + view, n
    elif head.startswith(b"\x5d\x00\x00"):
        for view, n in views(inflate(data, lzma.LZMAFile), name, depth + 1):
            yield "lzma-" + view, n
    elif head.startswith((b"\x78\x01", b"\x78\x9c", b"\x78\xda")):
        for view, n in views(unzlib(data, "zlib stream"), name, depth + 1):
            yield "zlib-" + view, n
    elif head.startswith(b"\x78\x5e"):  # also the plain text "x^": only a whole stream counts
        try:
            out = unzlib(data, "zlib stream")
        except Blind:
            return
        for view, n in views(out, name, depth + 1):
            yield "zlib-" + view, n
    elif head.startswith((b"7z\xbc\xaf\x27\x1c", b"\x04\x22\x4d\x18", b"Rar!\x1a\x07")):
        raise Blind("a 7z, lz4 or rar file cannot be opened")
    elif head.startswith(b"%PDF-"):
        yield from pdf_views(data, name)
    elif head.startswith(b"\x89PNG\r\n\x1a\n"):
        pos = 8
        while pos + 8 <= len(data):
            size = int.from_bytes(data[pos:pos + 4], "big")
            kind = data[pos + 4:pos + 8]
            body = data[pos + 8:pos + 8 + size]
            pos += 12 + size
            z = None
            if kind in (b"zTXt", b"iCCP"):
                z = body[body.find(b"\x00") + 2:]  # keyword NUL, method byte, stream
            elif kind == b"iTXt":
                i = body.find(b"\x00") + 1
                if body[i:i + 1] == b"\x01":  # compressed: flag, method, language NUL, keyword NUL
                    parts = body[i + 2:].split(b"\x00", 2)
                    z = parts[2] if len(parts) == 3 else b""
            if z is not None:
                for view, n in text_views(unzlib(z, "PNG compressed chunk"), name):
                    yield "png-" + view, n


def entries(root, rev):
    cmd = ["git", "-C", root, "ls-tree", "-r", "-z", "--full-tree", rev] if rev \
        else ["git", "-C", root, "ls-files", "-s", "-z"]
    run = subprocess.run(cmd, capture_output=True)
    if run.returncode != 0:
        raise Blind("git could not list the tree")
    for item in run.stdout.split(b"\0"):
        if not item:
            continue
        meta, path = item.split(b"\t", 1)
        parts = meta.split()
        mode, sha = parts[0], parts[2] if rev else parts[1]
        if not rev and parts[2] != b"0":
            raise Blind("the index holds an unmerged path")
        if mode != b"160000":
            yield sha, path.decode("utf-8", "surrogateescape")


class Blobs:
    def __init__(self, root):
        self.p = subprocess.Popen(["git", "-C", root, "cat-file", "--batch"],
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE)

    def get(self, sha):
        self.p.stdin.write(sha + b"\n")
        self.p.stdin.flush()
        head = self.p.stdout.readline().split()
        if len(head) != 3:
            raise Blind("a listed blob cannot be read")
        size = int(head[2])
        if size > MAX_BYTES:
            raise Blind("a tracked blob is larger than the scan limit")
        data = self.p.stdout.read(size + 1)[:-1]
        if len(data) != size:
            raise Blind("short read of a blob")
        return data


def sha256(b):
    return hashlib.sha256(b).hexdigest()


def line_hits(data, name):
    """Counter pin -> number of lines with that pin, plus total occurrences covered."""
    out = collections.Counter()
    for line in data.split(b"\n"):
        low = line.lower()
        n = low.count(name.b)
        if not n:
            n = sum(c for _, c in text_views(line, name))
        if n:
            out["%s:%d" % (sha256(line), n)] += 1
    return out


def read_exclusions(data):
    rows = collections.defaultdict(list)
    lines = data.decode("utf-8").split("\n")
    for no, line in enumerate(lines, 1):
        if not line or line.startswith("#"):
            continue
        cols = line.split("\t")
        if len(cols) != 5 or cols[0] not in PINS or not all(c.strip() for c in cols):
            raise Blind("exclusions line %d is not kind, path, pin, reason, item" % no)
        kind, target, pin = cols[0], cols[1], cols[2]
        if not re.fullmatch(PINS[kind], pin):
            raise Blind("exclusions line %d has no content pin of the form its kind needs" % no)
        if rows[target] and rows[target][0][0] != kind:
            raise Blind("exclusions line %d mixes kinds for one path" % no)
        rows[target].append((kind, pin))
    return rows


def judge(data, found, rows, name):
    """Return (status, detail). status: excluded | owed | hit | stale.

    An excluded file holds exactly what its rows pin: nothing more (hit),
    nothing less (stale), judged per view and per occurrence."""
    if not rows:
        return "hit", found
    kind = rows[0][0]
    if kind in ("file", "owed"):
        if sha256(data) in {p for _, p in rows}:
            return ("owed" if kind == "owed" else "excluded"), found
        return "hit", found
    pins = collections.Counter(p for _, p in rows)
    expected = collections.Counter()
    have = collections.Counter()
    if kind == "lines":
        have = line_hits(data, name)
        for line in data.split(b"\n"):
            for view, n in text_views(line, name):
                expected[view] += n
        unexplained = [v for v, n in found.items() if n > expected[v]]
    else:
        if not data.startswith(b"SQLite format 3\0"):
            return "hit", found
        units, small = sqlite_units(data, name, compact=True)
        for _, _, val, views_of in cell_hits(units, name):
            have["%s:%d" % (sha256(val), sum(views_of.values()))] += 1
            for view, n in text_views(val, name):
                expected[view] += n
        compacted = collections.Counter(dict(text_views(small, name)))
        # bytes of the file outside every value (free pages, trailing data)
        unexplained = [v for v, n in text_views(data, name) if n > max(expected[v], compacted[v])]
    bad = [p for p in have if have[p] > pins[p]]
    if bad or unexplained:
        return "hit", dict(found, unpinned=len(bad))
    if any(have[p] < pins[p] for p in pins):
        return "stale", found
    return "excluded", found


def scan(root, rev, excl, name):
    """excl: an explicit exclusions file, or None for the one in the scanned tree."""
    blobs = Blobs(root)
    listed = list(entries(root, rev))
    if excl is None:
        rows = read_exclusions(b"".join(blobs.get(s) for s, p in listed if p == DEFAULT_EXCLUSIONS))
    else:
        try:
            with open(excl, "rb") as f:
                rows = read_exclusions(f.read())
        except OSError:
            raise Blind("the exclusions file cannot be read")
    res = {"files": 0, "hits": {}, "excluded": {}, "owed": {}, "stale": []}
    seen = set()
    for sha, path in listed:
        res["files"] += 1
        seen.add(path)
        low = path.lower().encode("utf-8", "surrogateescape")
        path_hits = sum(n for _, n in text_views(low, name))
        data = blobs.get(sha)
        found = collections.Counter()
        try:
            for view, n in views(data, name):
                found[view] += n
        except Blind as exc:
            raise Blind("%s: %s" % (path, exc))
        if path_hits:
            res["hits"].setdefault(path, {})["path-name"] = path_hits
        if not found:
            if path in rows:
                res["stale"].append(path)
            continue
        status, detail = judge(data, dict(found), rows.get(path, []), name)
        if status == "stale":
            res["stale"].append(path)
        else:
            key = {"hit": "hits", "owed": "owed", "excluded": "excluded"}[status]
            res[key].setdefault(path, {}).update(detail)
    res["stale"] += [p for p in rows if p not in seen]
    return res


def selftest(name):
    """Every view must see a planted name, and a clean text must stay clean."""
    n = name.text
    raw = ("x /home/%s/y\n" % n).encode()
    z = io.BytesIO()
    with zipfile.ZipFile(z, "w", zipfile.ZIP_DEFLATED) as f:
        f.writestr("m.txt", raw)
    half = len(n) // 2
    cases = {
        "raw": raw, "utf16-32": raw.decode().encode("utf-16-le"),
        "escaped": "".join("%%%02x" % c for c in raw).encode(),
        "wrapped": ("/home/%s\n%s/y\n" % (n[:half], n[half:])).encode(),
        "base64": base64.b64encode(raw), "hex": raw.hex().encode(),
        "gzip-raw": gzip.compress(raw), "xz-raw": lzma.compress(raw),
        "bzip2-raw": bz2.compress(raw), "zstd-raw": zstd.compress(raw), "zip-raw": z.getvalue(),
    }
    cases.update({
        "markup": ("%s<wbr>%s\n" % (n[:half], n[half:])).encode(),
        "zlib-raw": zlib.compress(raw), "lzma-raw": lzma.compress(raw, format=lzma.FORMAT_ALONE),
    })
    if len(n) > 5:
        cases["truncated"] = ("/home/%s /z\n" % n[:5]).encode()
    for view, blob in cases.items():
        if view not in {v for v, _ in views(blob, name)}:
            raise Blind("control needle not found through view %s" % view)
    with tempfile.TemporaryDirectory() as tmp:
        db = os.path.join(tmp, "c.db")
        con = sqlite3.connect(db)
        con.execute("create table t(v)")
        con.execute("insert into t values(?)", (raw.decode(),))
        con.commit()
        con.close()
        with open(db, "rb") as f:
            if not list(cell_hits(sqlite_units(f.read(), name)[0], name)):
                raise Blind("control needle not found in a SQLite cell")
    if list(views(b"/home/USER/.cache zqxv\n", name)):
        raise Blind("negative control: a clean text was reported")
    return len(cases) + 2


def main(argv):
    args = list(argv)
    if not args or args[0] not in ("scan", "selftest", "pins"):
        print("usage: local_user_path_scan.py scan|selftest|pins [--root R] [--rev REV] "
              "[--exclusions TSV] [--json OUT]", file=sys.stderr)
        return 64
    cmd = args.pop(0)
    opt = {"--root": ".", "--rev": None, "--exclusions": None, "--json": None}
    rest = []
    while args:
        a = args.pop(0)
        if a in opt and args:
            opt[a] = args.pop(0)
        elif a.startswith("--") or cmd != "pins":
            print("usage: unknown or incomplete argument", file=sys.stderr)
            return 64
        else:
            rest.append(a)
    name = None
    try:
        user = os.environ.get("HELIX_LOCAL_USER") or pwd.getpwuid(os.getuid()).pw_name
        name = Name(user)
        needles = selftest(name)
        if cmd == "selftest":
            print("NEEDLES PASS views=%d" % needles)
            return 0
        root = opt["--root"]
        if cmd == "pins":
            blobs = Blobs(root)
            for sha, path in entries(root, opt["--rev"]):
                if path not in rest:
                    continue
                data = blobs.get(sha)
                print("file\t%s\t%s" % (name.redact(path), sha256(data)))
                if data.startswith(b"SQLite format 3\0"):
                    for t, col, val, found in cell_hits(sqlite_units(data, name)[0], name):
                        print("cells\t%s\t%s:%d\t# %s.%s"
                              % (name.redact(path), sha256(val), sum(found.values()), t, col))
                else:
                    for pin, c in line_hits(data, name).items():
                        for _ in range(c):
                            print("lines\t%s\t%s" % (name.redact(path), pin))
            return 0
        res = scan(root, opt["--rev"], opt["--exclusions"], name)
        if res["files"] == 0:
            raise Blind("no tracked file was listed")
        out = lambda s: print(name.redact(s))
        for kind, key in (("HIT", "hits"), ("OWED", "owed")):
            for path, found in sorted(res[key].items()):
                out("%s %s %s" % (kind, path, " ".join("%s=%d" % kv for kv in sorted(found.items()))))
        for path in sorted(res["stale"]):
            out("STALE %s" % path)
        out("SUMMARY files_scanned=%d files_with_hits=%d excluded_files=%d owed_files=%d stale_rows=%d"
            % (res["files"], len(res["hits"]), len(res["excluded"]), len(res["owed"]), len(res["stale"])))
        if opt["--json"]:
            with open(opt["--json"], "w", encoding="utf-8") as f:
                f.write(name.redact(json.dumps(res, sort_keys=True, indent=1)) + "\n")
        return 1 if res["hits"] or res["stale"] else 0
    except Blind as exc:
        msg = str(exc)
        print("BLIND " + (name.redact(msg) if name else msg))
        return 2
    except BaseException as exc:  # an unexpected error is never a pass, and never echoes data
        print("BLIND unexpected %s" % type(exc).__name__)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
