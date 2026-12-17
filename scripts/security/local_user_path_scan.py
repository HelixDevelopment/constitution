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
    alignments, also wrapped); hex (also of the UTF-16 spellings); the text of
    every container found (nested up to 4 levels); the PDF text layer; SQLite
    cells and schema objects; the tracked path itself. A symlink's blob is its
    target text.

Containers (searched at EVERY offset, so a file inside a tar or appended to a
script is opened too)
    gzip, xz, bzip2, zstd, zip members (stored, deflate, bzip2, zstd), PNG
    compressed chunks, PDF streams, SQLite, LZMA-alone (embedded only with the
    usual 5d 00 00 properties) and zlib with every valid two-byte header.
    "Could not look" is never "nothing there": a truncated or unreadable
    stream, a corrupt or encrypted zip member, a zip method that is not
    opened, and any 7z, lz4 or rar file are BLIND. The exceptions, all for
    signatures that binary code or plain text spell by chance:
      - at offset 0, a zlib or lzma stream that fails at once on plain UTF-8
        text is not a stream;
      - an embedded zlib or lzma candidate is BLIND only from 1024 decoded
        bytes; a shorter fragment is searched for the name and not reopened;
        one that decodes nothing is skipped;
      - an embedded gzip signature with an illegal header (XFL, OS) that
        decodes nothing is skipped.

SQLite files
    The raw file may show the name no more often than its stored values of
    a table or index (b-tree pages and overflow chains are walked). A name in
    free space, in record headers or formed across two values is a hit, as is a
    value holding the name whose sha256 is not pinned.

Out of scope (stated, not silently)
    NOT DETECTED: text drawn inside images (no OCR); the name split by a space,
    punctuation, a NUL byte or "&period;"; reversed or rot13 text; fullwidth or
    other look-alike letters inside the first 5 characters; mixed-case base64;
    base64 of compressed data; base64 of base64; base32; raw deflate without a
    container; an embedded zlib stream that needs a preset dictionary and has
    no output, or is cut before 1024 decoded bytes (what decodes is searched);
    an embedded lzma-alone stream with other properties or an unusual
    dictionary size; a truncated name
    shorter than 5 characters or not right after home, Users, media, mnt or tmp; encodings not listed above. Also outside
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
    owed   pin = sha256 of the whole blob; the blob still holds the name. It is
           listed OWED on every run and does not fail it (exit 0).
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

# §11.4.201: an ambient repository-locating GIT_* variable must not redirect git
import os as _ge_os
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():
    _ge_os.environ.pop(_ge_v, None)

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


def alone(memlimit=256 * 1024 * 1024):
    return lzma.LZMADecompressor(lzma.FORMAT_ALONE, memlimit=memlimit)


MAKE = {"gzip": lambda: zlib.decompressobj(31), "zlib": zlib.decompressobj,
        "deflate": lambda: zlib.decompressobj(-15), "lzma": alone,
        "xz": lambda: lzma.LZMADecompressor(lzma.FORMAT_XZ, memlimit=256 * 1024 * 1024),
        "bzip2": bz2.BZ2Decompressor, "zstd": zstd.ZstdDecompressor}


def drain(kind, data, start):
    """(output, end, complete) of the one stream at data[start:].

    Bad or short data is not an exception here: the output that could be decoded
    comes back with complete False and the caller decides. Never "nothing"."""
    d = MAKE[kind]()
    out, pos, step = bytearray(), start, 64
    while not d.eof:
        chunk = data[pos:pos + step]
        if not chunk:
            break
        try:
            out += d.decompress(chunk, MAX_BYTES + 1 - len(out))
        except Exception:
            d = MAKE[kind]()  # again, byte by byte through the failing chunk
            out = bytearray(d.decompress(data[start:pos], MAX_BYTES)) if pos > start else bytearray()
            for i in range(pos, pos + len(chunk)):
                try:
                    out += d.decompress(data[i:i + 1], MAX_BYTES)
                except Exception:
                    break
            return bytes(out), pos, False
        if len(out) > MAX_BYTES:
            raise Blind("compressed stream larger than the scan limit")
        pos += len(chunk)
        step = min(step * 2, 1 << 20)
    return bytes(out), pos - len(d.unused_data) if d.eof else pos, d.eof


def plain_text(data):
    try:
        data.decode("utf-8")
    except UnicodeDecodeError:
        return False
    return not re.search(rb"[\x00-\x08\x0b\x0e-\x1a\x1c-\x1f]", data)


# every two-byte zlib header: CM 8, CINFO 0..7, valid check bits, with or without FDICT
ZLIB_HEADS = [bytes((c, f)) for c in range(0x08, 0x80, 0x10) for f in range(256) if (c * 256 + f) % 31 == 0]
ZIP_METHODS = {0, 1, 6, 8, 9, 12, 14, 93, 95, 98, 99}
ZIP_OPEN = {8: "deflate", 12: "bzip2", 93: "zstd"}
# a truncated embedded stream with a weak (two or three byte) signature: chance
# matches in binary data decode a few hundred bytes at most, so this much is real
PARTIAL_BLIND = 1024

# kind -> pattern. Everything is searched at EVERY offset of every blob.
SIGNATURES = {
    "gzip": rb"\x1f\x8b\x08", "xz": rb"\xfd7zXZ\x00", "bzip2": rb"BZh[1-9]1AY&SY", "zstd": rb"\x28\xb5\x2f\xfd",
    "zip": rb"PK\x03\x04", "sqlite": rb"SQLite format 3\x00", "png": rb"\x89PNG\r\n\x1a\n",
    "pdf": rb"%PDF-\d\.\d[\r\n]", "lzma": rb"\x5d\x00\x00",
    "zlib": b"(?=(?:" + b"|".join(re.escape(h) for h in ZLIB_HEADS) + b"))",
    "closed": rb"7z\xbc\xaf\x27\x1c\x00|\x04\x22\x4d\x18[\x40-\x7f]|\x02\x21\x4c\x18|Rar!\x1a\x07(?:\x00|\x01\x00)",
}
SIGNATURES = {k: re.compile(v) for k, v in SIGNATURES.items()}


def lzma_header(data, i):
    """A plausible LZMA-alone header whatever its properties byte."""
    head = data[i:i + 13]
    if len(head) < 13 or head[0] >= 225:
        return False
    size = int.from_bytes(head[1:5], "little")
    sizes = {1 << n for n in range(12, 31)} | {3 << n for n in range(11, 29)}
    return size in sizes and (head[5:] == b"\xff" * 8 or not any(head[10:]))


def candidates(data):
    """(offset, kind) of everything that may be a container, in offset order."""
    found = [(m.start(), kind) for kind, pat in SIGNATURES.items() for m in pat.finditer(data)]
    # at offset 0 the magic alone is enough: what cannot be opened there is BLIND
    for kind, magic in (("gzip", b"\x1f\x8b"), ("xz", b"\xfd7zXZ\x00"), ("zstd", b"\x28\xb5\x2f\xfd"),
                        ("zip", b"PK\x03\x04"), ("pdf", b"%PDF-"),
                        ("closed", b"7z\xbc\xaf\x27\x1c"), ("closed", b"\x04\x22\x4d\x18"),
                        ("closed", b"Rar!\x1a\x07")):
        if data.startswith(magic):
            found.append((0, kind))
    if lzma_header(data, 0):
        found.append((0, "lzma"))
    return sorted(set(found))


def header_ok(kind, data, i):
    """Is an embedded signature the start of a real container, not text quoting it?"""
    if kind == "gzip":
        return len(data) > i + 3 and not data[i + 3] & 0xe0
    if kind == "xz":
        return data[i + 6:i + 7] == b"\0" and zlib.crc32(data[i + 6:i + 8]).to_bytes(4, "little") == data[i + 8:i + 12]
    if kind == "lzma":
        return lzma_header(data, i)
    if kind == "zstd":
        return len(data) > i + 4 and not data[i + 4] & 0x08
    if kind == "sqlite":
        h = data[i:i + 100]
        page = int.from_bytes(h[16:18], "big")
        return len(h) == 100 and (page == 1 or (page >= 512 and not page & (page - 1))) and h[21:24] == b"\x40\x20\x20"
    return True


def stream_payloads(kind, data, i, consumed):
    out, end, done = drain(kind, data, i)
    while done and kind not in ("zlib", "lzma"):  # concatenated members are one stream
        nxt = end
        while kind == "xz" and data[nxt:nxt + 1] == b"\0":
            nxt += 1
        if not SIGNATURES[kind].match(data, nxt):
            break
        more, end, done = drain(kind, data, nxt)
        out += more
    if done:
        consumed.append((i, end))
        yield kind, out
        return
    if kind not in ("zlib", "lzma"):
        # machine code can spell the gzip magic: it is not a member only when the
        # header is illegal (RFC 1952 XFL and OS) AND nothing at all decodes
        if kind == "gzip" and i and not out and not (
                data[i + 8:i + 9] in (b"\0", b"\2", b"\4") and data[i + 9:i + 10] and
                (data[i + 9] <= 13 or data[i + 9] == 255)):
            return
        raise Blind("truncated or unreadable %s stream" % kind)
    if i == 0:
        # only an immediate decode error on plain text is not a stream
        if out or data.startswith(b"\x5d\x00\x00") or not plain_text(data):
            raise Blind("truncated or unreadable %s stream" % kind)
    elif len(out) >= PARTIAL_BLIND:
        raise Blind("truncated or unreadable embedded %s stream" % kind)
    elif out:
        yield kind + "-cut", out


def zip_payloads(data, i, consumed, members):
    """The member whose local header is at i. Records (offset, method) in members."""
    head = data[i:i + 30]
    if len(head) < 30:
        return
    ver, flags, method = head[4], int.from_bytes(head[6:8], "little"), int.from_bytes(head[8:10], "little")
    csize = int.from_bytes(head[18:22], "little")
    nlen, xlen = int.from_bytes(head[26:28], "little"), int.from_bytes(head[28:30], "little")
    if ver > 63 or method not in ZIP_METHODS or not 0 < nlen <= 4096:
        return  # the signature quoted in code or data, not a member
    start = i + 30 + nlen + xlen
    members[i] = method
    if flags & 1:
        raise Blind("an encrypted zip member cannot be opened")
    if start > len(data) or (method == 0 and not flags & 8 and start + csize > len(data)):
        raise Blind("truncated zip member")
    if method == 0:
        return  # stored bytes are scanned as they are, containers inside are found by offset
    if method not in ZIP_OPEN:
        raise Blind("a zip member uses a compression that cannot be opened")
    out, end, done = drain(ZIP_OPEN[method], data, start)
    if not done:
        raise Blind("truncated or unreadable zip member")
    consumed.append((start, end))
    yield "zip", out


def zip_check(data, members):
    """What the central directory lists must be what the local headers gave."""
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            infos = z.infolist()
    except Exception as exc:
        if data.startswith(b"PK\x03\x04"):
            raise Blind("corrupt or unreadable zip (%s)" % type(exc).__name__)
        return  # no directory of its own: the local headers were walked
    for info in infos:
        if members.get(info.header_offset) != info.compress_type:
            raise Blind("a zip directory entry does not match a local header")


def png_payloads(data, i, consumed):
    pos = i + 8
    while pos + 8 <= len(data):
        size = int.from_bytes(data[pos:pos + 4], "big")
        kind = data[pos + 4:pos + 8]
        start = pos + 8
        body = data[start:start + size]
        pos += 12 + size
        at = None
        if kind == b"IDAT":  # pixel data: text drawn in images is out of scope
            consumed.append((start, start + len(body)))
        elif kind in (b"zTXt", b"iCCP"):
            at = body.find(b"\x00") + 2  # keyword NUL, method byte, stream
        elif kind == b"iTXt":
            j = body.find(b"\x00") + 1
            if body[j:j + 1] == b"\x01":  # compressed: flag, method, language NUL, keyword NUL
                parts = body[j + 2:].split(b"\x00", 2)
                at = len(body) - len(parts[2]) if len(parts) == 3 else len(body)
        if at is not None:
            out, end, done = drain("zlib", body, at)
            if not done:
                raise Blind("truncated or unreadable PNG compressed chunk")
            consumed.append((start + at, start + end))
            yield "png", out
        if kind == b"IEND":
            break


def pdf_payloads(data, consumed_at, consumed, name):
    """Views of a PDF: every stream tried as Flate, then the text layer."""
    for m in re.finditer(rb"(?<!end)stream\r?\n", data):
        head = data[max(0, m.start() - 4096):m.start()]
        head = head[max(head.rfind(b" obj"), 0):]
        declared = b"/FlateDecode" in head or b"/Fl " in head
        out, end, done = drain("zlib", data, m.end())
        if done:
            consumed.append((consumed_at + m.end(), consumed_at + end))
        elif declared or out:
            raise Blind("truncated or unreadable PDF Flate stream")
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


def sqlite_units(data, name):
    """Every value a SQLite database holds: each table cell and each schema text.

    Returns ([(table, column, value bytes)], [root page numbers])."""
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "in.db")
        with open(path, "wb") as f:
            f.write(data)
        try:
            con = sqlite3.connect("file:%s?mode=ro&immutable=1" % path, uri=True)
            con.text_factory = bytes
            units, tables, roots = [], [], [1]
            for kind, tname, tbl, sql, root in con.execute(
                    "select type, name, tbl_name, sql, rootpage from sqlite_master"):
                if kind == b"table":
                    tables.append(tname.decode())
                if root:
                    roots.append(root)
                for col, val in (("name", tname), ("tbl_name", tbl), ("sql", sql)):
                    if isinstance(val, bytes):
                        units.append(("sqlite_master", col, val))
            for t in tables:
                cur = con.execute('select * from "%s"' % t.replace('"', '""'))
                cols = [c[0] for c in cur.description]
                for row in cur:
                    units += [(t, col, val) for col, val in zip(cols, row) if isinstance(val, bytes)]
            con.close()
        except sqlite3.Error as exc:
            raise Blind("unreadable SQLite database (%s)" % type(exc).__name__)
    return units, roots


def varint(data, pos):
    value = 0
    for i in range(9):
        byte = data[pos + i]
        if i == 8:
            return value << 8 | byte, pos + 9
        value = value << 7 | byte & 0x7f
        if not byte & 0x80:
            return value, pos + i + 1


def sqlite_values(data, roots):
    """Every text or blob value stored in any b-tree (tables AND indexes), as
    (value as the cell reads, [(start, end) of its contiguous runs in the file])."""
    u32 = lambda p: int.from_bytes(data[p:p + 4], "big")
    u16 = lambda p: int.from_bytes(data[p:p + 2], "big")
    page = u16(16)
    page = 65536 if page == 1 else page
    usable = page - data[20]
    enc = {2: "utf-16-le", 3: "utf-16-be"}.get(u32(56))
    seen, todo = set(), list(roots)
    while todo:
        number = todo.pop()
        if number in seen:
            continue
        seen.add(number)
        base = (number - 1) * page
        top = base + (100 if number == 1 else 0)
        kind = data[top]
        if kind not in (2, 5, 10, 13):
            raise Blind("unreadable SQLite page")
        interior = kind in (2, 5)
        if interior:
            todo.append(u32(top + 8))
        for i in range(u16(top + 3)):
            pos = base + u16(top + (12 if interior else 8) + 2 * i)
            if interior:
                todo.append(u32(pos))
                pos += 4
            if kind == 5:
                continue
            total, pos = varint(data, pos)
            if kind == 13:
                _, pos = varint(data, pos)
            most = usable - 35 if kind == 13 else (usable - 12) * 64 // 255 - 23
            local = total
            if total > most:
                least = (usable - 12) * 32 // 255 - 23
                local = least + (total - least) % (usable - 4)
                local = local if local <= most else least
            runs = [(pos, pos + local)]
            link, left = u32(pos + local) if local < total else 0, total - local
            while left > 0:
                if not link or len(runs) > len(data) // page + 1:
                    raise Blind("broken SQLite overflow chain")
                at = (link - 1) * page
                runs.append((at + 4, at + 4 + min(left, usable - 4)))
                left -= usable - 4
                link = u32(at)
            payload = b"".join(data[a:b] for a, b in runs)
            if len(payload) != total:
                raise Blind("short SQLite record")
            size, p = varint(payload, 0)
            body = size
            while p < size:
                serial, p = varint(payload, p)
                if serial >= 12:
                    length = (serial - 12) // 2
                    value = payload[body:body + length]
                    spans, offset = [], 0
                    for a, b in runs:
                        lo, hi = max(body, offset), min(body + length, offset + b - a)
                        if lo < hi:
                            spans.append((a + lo - offset, a + hi - offset))
                        offset += b - a
                    if enc and serial & 1:
                        value = value.decode(enc, "replace").encode()
                    yield value, spans
                else:
                    length = (0, 1, 2, 3, 4, 6, 8, 8, 0, 0, 0, 0)[serial]
                body += length


def outside_values(data, roots, name, pinned):
    """Views in which the database file shows the name beyond what its stored
    values hold: free space, record headers, a name formed across two values."""
    stored, unpinned = collections.Counter(), False
    for value, runs in sqlite_values(data, roots):
        for a, b in runs:
            for view, n in text_views(data[a:b], name):
                stored[view] += n
        if list(text_views(value, name)) and sha256(value) not in pinned:
            unpinned = True
    # runs never overlap, so a match that straddles two values is a count excess
    loose = {v for v, n in text_views(data, name) if n > stored[v]}
    if unpinned:
        loose.add("unpinned-copy")
    return sorted(loose)


def cell_hits(units, name, depth=0):
    """Yield (table, column, value, views Counter) for every unit holding the name."""
    for t, col, val in units:
        found = collections.Counter()
        for view, n in views(val, name, depth + 1):
            found[view] += n
        if found:
            yield t, col, val, found


def views(data, name, depth=0):
    """(view, count) for a blob, every container found at any offset opened."""
    if depth > MAX_DEPTH:
        raise Blind("container nesting deeper than the scan limit")
    yield from text_views(data, name)
    consumed, members, zips = [], {}, data.startswith(b"PK\x03\x04")
    reach, taken = 0, 0  # candidates come in offset order: decompressed bytes are not searched again
    for i, kind in candidates(data):
        for _, end in consumed[taken:]:
            reach = max(reach, end)
        taken = len(consumed)
        if i < reach and any(a <= i < b for a, b in consumed):
            continue
        if i and not header_ok(kind, data, i):
            continue
        if kind == "closed":
            raise Blind("a 7z, lz4 or rar file cannot be opened")
        if kind == "sqlite":
            size = int.from_bytes(data[i + 16:i + 18], "big") * int.from_bytes(data[i + 28:i + 32], "big")
            units = sqlite_units(data[i:i + size] if i and size else data[i:], name)[0]
            for _, _, _, found in cell_hits(units, name, depth):
                for view, n in found.items():
                    yield "sqlite-" + view, n
            continue
        if kind == "pdf":
            end = data.rfind(b"%%EOF")
            whole = data[i:end + 6] if i and end > i else data[i:]
            yield from pdf_payloads(whole, i, consumed, name)
            continue
        if kind == "zip":
            zips = True
            payloads = zip_payloads(data, i, consumed, members)
        elif kind == "png":
            payloads = png_payloads(data, i, consumed)
        else:
            payloads = stream_payloads(kind, data, i, consumed)
        for label, out in payloads:
            # a fragment of a cut stream is searched, never reopened as a file
            found = text_views(out, name) if label.endswith("-cut") else views(out, name, depth + 1)
            for view, n in found:
                yield label + "-" + view, n
    if zips:
        zip_check(data, members)


def entries(root, rev):
    # a replace ref must not stand in for the object a tree or index names
    cmd = ["git", "--no-replace-objects", "-C", root, "ls-tree", "-r", "-z", "--full-tree", rev] if rev \
        else ["git", "--no-replace-objects", "-C", root, "ls-files", "-s", "-z"]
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
        self.p = subprocess.Popen(["git", "--no-replace-objects", "-C", root, "cat-file", "--batch"],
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
        units, roots = sqlite_units(data, name)
        for _, _, val, views_of in cell_hits(units, name):
            have["%s:%d" % (sha256(val), sum(views_of.values()))] += 1
        unexplained = outside_values(data, roots, name, {p.split(":")[0] for p in pins})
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
