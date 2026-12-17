#!/usr/bin/env bash
# cm_no_local_user_paths_mutation_test.sh — paired test of CM-NO-LOCAL-USER-PATHS (§1.1).
#
# Purpose:   drives the REAL gate (cm_no_local_user_paths.sh) over scratch git
#            repositories that hold the CONDITION (the synthetic account name
#            fixtureacct in a tracked blob or path) and over clean ones, then
#            breaks the scanner and the gate one way at a time (mutants) and
#            requires some case to notice each break.
# Usage:     cm_no_local_user_paths_mutation_test.sh [--cases-only]
# Outputs:   one line per case and per mutant, then a SUMMARY line.
# Exit:      0 all cases as expected and every mutant killed; 1 otherwise.
# Side effects: writes only below one mktemp directory, removed on exit.
# Dependencies: bash, git, python3 >= 3.14, pdftotext.
set -uo pipefail
# §11.4.201: an ambient repository-locating GIT_* variable must not redirect git
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
W="$(mktemp -d "${TMPDIR:-/tmp}/cmnlup.XXXXXX")" || exit 1
trap 'rm -rf -- "${W:?}"' EXIT
MODE="${1:-all}"
HELIX_TEST_HERE="$HERE" HELIX_TEST_WORK="${W:?}" HELIX_TEST_MODE="$MODE" python3 - <<'PY'
import base64, bz2, gzip, hashlib, io, lzma, os, shutil, sqlite3, subprocess, sys, tarfile, tempfile, zipfile, zlib
from compression import zstd

HERE = os.environ["HELIX_TEST_HERE"]
W = os.environ["HELIX_TEST_WORK"]
MODE = os.environ["HELIX_TEST_MODE"]
N = "fixtureacct"
HOME = "/home/" + N + "/x"
GATE = os.path.join(HERE, "cm_no_local_user_paths.sh")
SCAN = os.path.join(HERE, "..", "security", "local_user_path_scan.py")
ENV = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
ENV.update(HELIX_LOCAL_USER=N, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")


def git(d, *a):
    subprocess.run(["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@t.invalid", *a],
                   check=True, capture_output=True, env=ENV)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def zipped(body, member="m.txt"):
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr(member, body)
    return b.getvalue()


def database(*values, sql=()):
    p = os.path.join(W, "mk.db")
    if os.path.exists(p):
        os.remove(p)
    c = sqlite3.connect(p)
    c.execute("create table t(v)")
    for v in values:
        c.execute("insert into t values(?)", (v,))
    for stmt in sql:
        c.execute(stmt)
    c.commit()
    c.close()
    with open(p, "rb") as f:
        return f.read()


def pdf(stream_text, flate=False, op=None):
    body = b"BT /F1 12 Tf 10 100 Td " + (op or b"(" + stream_text.encode() + b") Tj") + b" ET"
    flt = b""
    if flate:
        body = zlib.compress(body)
        flt = b" /Filter /FlateDecode"
    objs = [b"<< /Type /Catalog /Pages 2 0 R >>",
            b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 900 200] /Contents 4 0 R "
            b"/Resources << /Font << /F1 5 0 R >> >> >>",
            b"<< /Length %d%s >>\nstream\n" % (len(body), flt) + body + b" endstream",
            b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    out = b"%PDF-1.4\n"
    offs = []
    for i, o in enumerate(objs, 1):
        offs.append(len(out))
        out += b"%d 0 obj\n" % i + o + b"\nendobj\n"
    x = len(out)
    out += b"xref\n0 6\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % o for o in offs)
    return out + b"trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % x


def hidden_stream(text):
    return (b"9 0 obj\n<< /Filter /FlateDecode >>\nstream\n" + zlib.compress(text.encode())
            + b"\nendstream\nendobj\n%%EOF\n")


def png(text):
    def chunk(k, d):
        return len(d).to_bytes(4, "big") + k + d + zlib.crc32(k + d).to_bytes(4, "big")
    return b"\x89PNG\r\n\x1a\n" + chunk(b"zTXt", b"c\0\0" + zlib.compress(text.encode())) + chunk(b"IEND", b"")


def T(s):
    return s.encode()


def wrap(b, width=6):
    return b"\n".join(b[i:i + width] for i in range(0, len(b), width))


def cellpin(v, path="a.db"):
    return ("cells", path, sha(T(v)) + ":1")


LINE = "owner " + N + " recorded"
LINEPIN = [("lines", "a.txt", sha(T(LINE)) + ":1")]
BASE = "x\n" + LINE + "\ny\n"
VIEW = "create view v as select '%s' as c"
# name -> (files {path: bytes or ("link", target)}, exclusion rows or None, expected exit)
CASES = {
    "clean": ({"a.txt": T("/home/USER/x fixtur acct\n")}, None, 0),
    "home_path": ({"a.txt": T(HOME)}, None, 1),
    "bare_name": ({"a.txt": T("by " + N)}, None, 1),
    "upper_case": ({"a.txt": T("/HOME/" + N.upper())}, None, 1),
    "backslash_mixed": ({"a.txt": T("\\\\wsl\\home\\/" + N + " home%5C" + N)}, None, 1),
    "url_name": ({"a.txt": T("%66ixture%2561cct".replace("%2561", "%61"))}, None, 1),
    "url_double": ({"a.txt": T("%2566ixtureacct")}, None, 1),
    "html_name": ({"a.txt": T("fixture&#97;cct")}, None, 1),
    "uni_escape": ({"a.txt": T("fixture\\u0061cct")}, None, 1),
    "wrapped": ({"a.txt": T("by fixtu\\\n  reacct")}, None, 1),
    "base64": ({"a.txt": base64.b64encode(T("zz" + HOME))}, None, 1),
    "base64_wrapped": ({"a.txt": b"\n".join(base64.b64encode(T(HOME))[i:i + 4] for i in range(0, 40, 4))}, None, 1),
    "hex": ({"a.txt": T(HOME).hex().encode()}, None, 1),
    "utf16": ({"a.bin": HOME.encode("utf-16-be")}, None, 1),
    "utf32": ({"a.bin": HOME.encode("utf-32-le")}, None, 1),
    "truncated": ({"a.txt": T("/home/fixtu/x")}, None, 1),
    "handle_not_path": ({"a.txt": T("github.com/fixtu/repo")}, None, 0),
    "zip": ({"a.docx": zipped(HOME)}, None, 1),
    "zip_member_name": ({"a.zip": zipped("ok", N + ".txt")}, None, 1),
    "gzip_nested": ({"a.gz": gzip.compress(zipped(HOME))}, None, 1),
    "xz": ({"a.xz": lzma.compress(T(HOME))}, None, 1),
    "bzip2": ({"a.bz2": bz2.compress(T(HOME))}, None, 1),
    "zstd": ({"a.zst": zstd.compress(T(HOME))}, None, 1),
    "pdf_text": ({"a.pdf": pdf(HOME)}, None, 1),
    "pdf_flate": ({"a.pdf": pdf(HOME, True)}, None, 1),
    "pdf_clean": ({"a.pdf": pdf("nothing here", True)}, None, 0),
    "pdf_kerned": ({"a.pdf": pdf("", True, b"[(/srv/fixtu) -1 (reacct)] TJ")}, None, 1),
    "pdf_unrendered": ({"a.pdf": pdf("nothing here") + hidden_stream(HOME)}, None, 1),
    "png_ztxt": ({"a.png": png(HOME)}, None, 1),
    "sqlite": ({"a.db": database(HOME)}, None, 1),
    "symlink": ({"l": ("link", HOME)}, None, 1),
    "path_name": ({"d/" + N + ".txt": T("ok")}, None, 1),
    "corrupt_gzip": ({"a.gz": b"\x1f\x8b\x08junkjunk"}, None, 2),
    "seven_zip": ({"a.7z": b"7z\xbc\xaf\x27\x1c0000"}, None, 2),
    "file_pin": ({"e.log": T(HOME)}, [("file", "e.log", sha(T(HOME)))], 0),
    "file_pin_changed": ({"e.log": T(HOME + "\n" + HOME)}, [("file", "e.log", sha(T(HOME)))], 1),
    "file_pin_stale": ({"e.log": T("clean")}, [("file", "e.log", sha(T(HOME)))], 1),
    "pin_missing_file": ({"a.txt": T("ok")}, [("file", "gone", sha(T(HOME)))], 1),
    "line_pin": ({"a.txt": T("x\n" + LINE + "\ny\n")}, [("lines", "a.txt", sha(T(LINE)) + ":1")], 0),
    "line_pin_second": ({"a.txt": T(LINE + "\n" + LINE + "\n")}, [("lines", "a.txt", sha(T(LINE)) + ":1")], 1),
    "line_pin_new_line": ({"a.txt": T(LINE + "\n" + HOME)}, [("lines", "a.txt", sha(T(LINE)) + ":1")], 1),
    "line_pin_extra_view": ({"a.txt": T(LINE + "\n" + T(HOME).hex())}, [("lines", "a.txt", sha(T(LINE)) + ":1")], 1),
    "line_pin_stale": ({"a.txt": T("clean\n")}, [("lines", "a.txt", sha(T(LINE)) + ":1")], 1),
    "line_pin_one_of_two_gone": ({"a.txt": T(LINE + "\n")},
                                 [("lines", "a.txt", sha(T(LINE)) + ":1"), ("lines", "a.txt", sha(T(HOME)) + ":1")], 1),
    "cell_pin": ({"a.db": database(HOME)}, [("cells", "a.db", sha(T(HOME)) + ":1")], 0),
    "cell_pin_new_cell": ({"a.db": database(HOME, LINE)}, [("cells", "a.db", sha(T(HOME)) + ":1")], 1),
    "cell_pin_residue": ({"a.db": database(HOME) + T(LINE)}, [("cells", "a.db", sha(T(HOME)) + ":1")], 1),
    "cell_pin_stale": ({"a.db": database("ok")}, [("cells", "a.db", sha(T(HOME)) + ":1")], 1),
    "owed": ({"bin/x": T(HOME)}, [("owed", "bin/x", sha(T(HOME)))], 0),
    "owed_not_other": ({"bin/x": T(HOME), "y": T(HOME)}, [("owed", "bin/x", sha(T(HOME)))], 1),
    "owed_changed": ({"bin/x": T(HOME + "\n" + HOME + "/o")}, [("owed", "bin/x", sha(T(HOME)))], 1),
    "owed_stale": ({"bin/x": T("clean")}, [("owed", "bin/x", sha(T(HOME)))], 1),
    "owed_unpinned": ({"bin/x": T(HOME)}, [("owed", "bin/x", "-")], 2),
    "file_bad_pin": ({"e.log": T(HOME)}, [("file", "e.log", "-")], 2),
    "lines_bad_pin": ({"a.txt": T(BASE)}, [("lines", "a.txt", "-")], 2),
    # F1: a lines-excluded file holds its pinned lines and nothing more, in every view
    "line_new_wrapped": ({"a.txt": T(BASE + "/home/%s\n%s/y\n" % (N[:4], N[4:]))}, LINEPIN, 1),
    "line_new_b64_wrapped": ({"a.txt": T(BASE) + wrap(base64.b64encode(T("zz" + HOME)))}, LINEPIN, 1),
    "line_new_escaped": ({"a.txt": T(BASE + "fixture&#97;cct\n")}, LINEPIN, 1),
    "line_pin_two_rows": ({"a.txt": T(LINE + "\n" + LINE + "\n")}, LINEPIN * 2, 0),
    "line_pin_fewer": ({"a.txt": T(LINE + "\n")}, LINEPIN * 2, 1),
    # F2: one cells row explains one cell occurrence
    "cell_duplicate": ({"a.db": database(HOME, HOME, HOME)}, [cellpin(HOME)], 1),
    "cell_two_rows": ({"a.db": database(HOME, HOME)}, [cellpin(HOME)] * 2, 0),
    "cell_fewer": ({"a.db": database(HOME)}, [cellpin(HOME)] * 2, 1),
    # F3: everything in the database that is not a table cell
    "schema_hex": ({"a.db": database(HOME, sql=[VIEW % T(HOME).hex()])}, [cellpin(HOME)], 1),
    "schema_truncated": ({"a.db": database(HOME, sql=[VIEW % ("/home/%s/z" % N[:6])])}, [cellpin(HOME)], 1),
    "schema_raw": ({"a.db": database(HOME, sql=[VIEW % HOME])}, [cellpin(HOME)], 1),
    "column_name": ({"a.db": database(HOME, sql=['create table u("%s")' % N])}, [cellpin(HOME)], 1),
    "cell_gzip_excluded": ({"a.db": database(HOME, gzip.compress(T(HOME)))}, [cellpin(HOME)], 1),
    "cell_gzip_plain": ({"a.db": database(gzip.compress(T(HOME * 40)))}, None, 1),
    # any view that cannot be computed is BLIND
    "pdf_bad_flate": ({"a.pdf": pdf("nothing here") + b"9 0 obj\n<< /Filter /FlateDecode >>\nstream\n\x78\x9cjunkjunkjunk\nendstream\n"}, None, 2),
    "png_bad_ztxt": ({"a.png": b"\x89PNG\r\n\x1a\n" + (7).to_bytes(4, "big") + b"zTXtc\0\0\x78\x9cZZ" + b"\0\0\0\0"}, None, 2),
    "png_garbage_ztxt": ({"a.png": b"\x89PNG\r\n\x1a\n" + (11).to_bytes(4, "big") + b"zTXtc\0\0garbage!" + b"\0\0\0\0"}, None, 2),
    # F10
    "octal": ({"a.txt": T("\\146ixtureacct")}, None, 1),
    "soft_hyphen": ({"a.txt": T("fixture\u00adacct")}, None, 1),
    "zero_width": ({"a.txt": T("fixture\u200bacct")}, None, 1),
    "shy_entity": ({"a.txt": T("fixture&shy;acct")}, None, 1),
    "wbr": ({"a.html": T("fixture<wbr>acct")}, None, 1),
    "docx_runs": ({"a.docx": zipped("<w:r><w:t>fixtu</w:t></w:r><w:r><w:t>reacct</w:t></w:r>")}, None, 1),
    "utf16_hex": ({"a.txt": HOME.encode("utf-16-le").hex().encode()}, None, 1),
    "utf16be_hex_upper": ({"a.txt": HOME.encode("utf-16-be").hex().upper().encode()}, None, 1),
    "dash_split": ({"a.txt": T("by fixtur-\n  eacct")}, None, 1),
    "zlib_container": ({"a.bin": zlib.compress(T(HOME * 20))}, None, 1),
    "lzma_alone": ({"a.lzma": lzma.compress(T(HOME), format=lzma.FORMAT_ALONE)}, None, 1),
    # "x^" and "x " are valid zlib headers: only an immediate decode error on plain text is skipped
    "x_caret_text": ({"a.txt": T("x^2 + y")}, None, 2),
    "x_text_no_output": ({"a.txt": T("x = 1\nfoo\n")}, None, 0),
    "bad_row": ({"a.txt": T("ok")}, [("glob", "*", "-")], 2),
    "empty_tree": ({}, None, 2),
    "excl_not_utf8": ({"a.txt": T("ok")}, b"\xff\xfe\n", 2),
}
# ── class cases, generated from the class definitions, not from reported instances ──
PLAIN = T((HOME + " pad pad pad\n") * 40)


def rawdeflate(data, wbits=-15, zdict=None):
    args = (9, zlib.DEFLATED, wbits)
    o = zlib.compressobj(*args, zdict=zdict) if zdict else zlib.compressobj(*args)
    return o.compress(data) + o.flush()


# every two-byte zlib header there is: CM=8, CINFO 0..7, check bits, with and without FDICT
ZHEADS = [bytes((c, f)) for c in range(0x08, 0x80, 0x10) for f in range(256) if (c * 256 + f) % 31 == 0]
for h in ZHEADS:
    tag = "zhead_%s" % h.hex()
    data = T((HOME + "\n") * 3)
    adler = zlib.adler32(data).to_bytes(4, "big")
    if h[1] & 0x20:  # preset dictionary: cannot be opened without it
        d = T(HOME)
        CASES[tag + "_dict"] = ({"a.bin": h + zlib.adler32(d).to_bytes(4, "big") + rawdeflate(data, zdict=d) + adler},
                                None, 2)
        continue
    w = -max(9, (h[0] >> 4) + 8)
    CASES[tag] = ({"a.bin": h + rawdeflate(data, w) + adler}, None, 1)
    CASES[tag + "_cut"] = ({"a.bin": h + rawdeflate(PLAIN, w)[:-3]}, None, 2)


def tar(member):
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode="w") as t:
        ti = tarfile.TarInfo("inner")
        ti.size = len(member)
        t.addfile(ti, io.BytesIO(member))
    return b.getvalue()


SCRIPT = T("#!/bin/sh\necho installer\nexit 0\n")


def pngz(kind, payload):
    def chunk(k, d):
        return len(d).to_bytes(4, "big") + k + d + zlib.crc32(k + d).to_bytes(4, "big")
    return b"\x89PNG\r\n\x1a\n" + chunk(kind, payload) + chunk(b"IEND", b"")


def rnd(n):  # deterministic incompressible bytes, so a cut really cuts the payload
    out = b""
    for i in range(n // 32 + 1):
        out += hashlib.sha256(b"%d" % i).digest()
    return out[:n]


BIG = PLAIN + rnd(6000)
# every container kind the scanner opens
CONTAINERS = {
    "zip": zipped(HOME * 20), "gzip": gzip.compress(PLAIN), "xz": lzma.compress(PLAIN),
    "lzma": lzma.compress(PLAIN, format=lzma.FORMAT_ALONE), "bzip2": bz2.compress(PLAIN),
    "zstd": zstd.compress(PLAIN), "zlib": zlib.compress(PLAIN),
    "sqlite": database(gzip.compress(PLAIN)), "pdf": pdf("", True, b"[(/srv/fixtu) -1 (reacct)] TJ"),
    "png": png(HOME * 20),
}
for kind, blob in CONTAINERS.items():
    CASES["in_tar_" + kind] = ({"a.tar": tar(blob)}, None, 1)
    CASES["appended_" + kind] = ({"a.sh": SCRIPT + blob}, None, 1)
CASES["two_zips"] = ({"a.bin": zipped(HOME) + zipped("ok")}, None, 1)
CASES["gzip_two_members"] = ({"a.gz": gzip.compress(T("by fixtu")) + gzip.compress(T("reacct\n"))}, None, 1)
# every stream kind cut short: at offset 0 and inside another file
for kind, blob in (("zip", zipped(T(HOME) + rnd(4000))), ("gzip", gzip.compress(BIG)), ("xz", lzma.compress(BIG)),
                   ("lzma", lzma.compress(BIG, format=lzma.FORMAT_ALONE)), ("bzip2", bz2.compress(BIG)),
                   ("zstd", zstd.compress(BIG)), ("zlib", zlib.compress(BIG))):
    cut = blob[:len(blob) // 2]
    CASES["cut_" + kind] = ({"a.bin": cut}, None, 2)
    if kind in ("zip", "gzip", "xz", "bzip2", "zstd"):  # strong signature: also inside another file
        CASES["cut_appended_" + kind] = ({"a.sh": SCRIPT + cut}, None, 2)
# a truncated embedded zlib stream has a two-byte signature: what decodes is scanned, much of it is BLIND
CASES["cut_appended_zlib_large"] = ({"a.sh": SCRIPT + zlib.compress(BIG * 4)[:3000]}, None, 2)
PACKED = zlib.compress(T("home " + N + " " + "abcdefgh " * 40))
assert N.encode() not in PACKED  # a stored block would show the name as it is
CASES["cut_appended_zlib_small"] = ({"a.sh": SCRIPT + PACKED[:len(PACKED) - 6]}, None, 1)
for kind, magic in (("7z", b"7z\xbc\xaf\x27\x1c\x00\x04"), ("lz4", b"\x04\x22\x4d\x18\x64\x40"),
                    ("lz4_legacy", b"\x02\x21\x4c\x18\0\0"), ("rar4", b"Rar!\x1a\x07\x00"),
                    ("rar5", b"Rar!\x1a\x07\x01\x00")):
    CASES["closed_" + kind] = ({"a.bin": magic + rnd(64)}, None, 2)
    CASES["closed_appended_" + kind] = ({"a.sh": SCRIPT + magic + rnd(64)}, None, 2)
for kind in (b"zTXt", b"iCCP"):
    CASES["png_%s" % kind.decode()] = ({"a.png": pngz(kind, b"c\0\0" + zlib.compress(T(HOME)))}, None, 1)
CASES["png_iTXt"] = ({"a.png": pngz(b"iTXt", b"c\0\1\0\0\0" + zlib.compress(T(HOME)))}, None, 1)
# signatures in source text or in data are not containers
CASES["signatures_clean"] = ({"a.bin": SCRIPT + b"PK\x03\x04 \x1f\x8b SQLite format 3\x00 %PDF- \x5d\x00\x00 BZh9"}, None, 0)


# the gzip magic in machine code (illegal XFL/OS, nothing decodes) is not a member;
# an odd header is still opened when it decodes, a legal one with junk is BLIND
MACHINE = bytes.fromhex("1f8b080fb6500448c1e22048") + b"\x89\x85\x95\xff" * 32
ODD = gzip.compress(PLAIN, mtime=0)
ODD = ODD[:8] + b"\xc1\xe2" + ODD[10:]
CASES["gzip_magic_in_code"] = ({"a.bin": SCRIPT + MACHINE}, None, 0)
CASES["appended_gzip_odd_header"] = ({"a.bin": SCRIPT + ODD}, None, 1)
CASES["cut_appended_gzip_odd_header"] = ({"a.bin": SCRIPT + ODD[:-4]}, None, 2)
CASES["appended_gzip_legal_junk"] = ({"a.bin": SCRIPT + b"\x1f\x8b\x08\x00\0\0\0\0\x00\x03" + b"\xff" * 64}, None, 2)


def dbfile(script, rows=()):
    p = os.path.join(W, "mk2.db")
    if os.path.exists(p):
        os.remove(p)
    c = sqlite3.connect(p)
    c.executescript(script)
    for stmt, vals in rows:
        c.execute(stmt, vals)
    c.commit()
    c.close()
    with open(p, "rb") as f:
        return f.read()


HALF = (N[:5], N[5:])
# a name formed only by the bytes of two neighbouring values is not explained by any cell
CASES["cells_adjacent"] = ({"a.db": dbfile("create table t(v); create table u(a, b);",
                                           [("insert into t values(?)", (HOME,)),
                                            ("insert into u values(?, ?)", ("pre " + HALF[0], HALF[1] + " post"))])},
                           [cellpin(HOME)], 1)
CASES["cells_adjacent_index"] = ({"a.db": dbfile("create table t(v); create table u(a, b); create index i on u(a, b);",
                                                 [("insert into t values(?)", (HOME,)),
                                                  ("insert into u values(?, ?)", (HALF[0], HALF[1]))])},
                                 [cellpin(HOME)], 1)
CASES["cells_adjacent_path"] = ({"a.db": dbfile("create table t(v); create table u(a, b);",
                                                [("insert into t values(?)", (HOME,)),
                                                 ("insert into u values(?, ?)", ("/home/" + N[:3], N[3:6]))])},
                                [cellpin(HOME)], 1)
# control: index copies, WITHOUT ROWID trees, overflow pages and interior pages are explained by the cell pins
LONG = "a" * 5000 + " " + HOME + " " + "b" * 9000
CASES["cell_index_copy"] = ({"a.db": dbfile("create table t(v); create index i on t(v);",
                                            [("insert into t values(?)", (HOME,))])}, [cellpin(HOME)], 0)
CASES["cell_without_rowid"] = ({"a.db": dbfile("create table t(v text primary key, n) without rowid;",
                                               [("insert into t values(?, 1)", (HOME,))])}, [cellpin(HOME)], 0)
CASES["cell_overflow"] = ({"a.db": dbfile("create table t(v); create index i on t(v);",
                                          [("insert into t values(?)", (LONG,))])}, [cellpin(LONG)], 0)
MANY = ["%05d %s" % (i, HOME) for i in range(400)]
CASES["cell_interior_pages"] = ({"a.db": dbfile("pragma page_size=512; create table t(v); create index i on t(v);",
                                                [("insert into t values(?)", (v,)) for v in MANY])},
                                [cellpin(v) for v in MANY], 0)
CASES["cell_utf16_db"] = ({"a.db": dbfile("pragma encoding='UTF-16le'; create table t(v);",
                                          [("insert into t values(?)", (HOME,))])}, [cellpin(HOME)], 0)

# a value only an index still holds: no pin describes it
def index_only():
    raw = dbfile("create table t(a); create index i on t(a); create table u(b);"
                 "insert into u values('by fixtureacct');"
                 "insert into t values('home /srv/fixtureacct/x')")
    assert raw.count(b"/srv/fixtureacct/x") >= 2
    at = raw.index(b"/srv/fixtureacct/x")
    return raw[:at] + b"/srv/somebodyels/x" + raw[at + 18:]


CASES["cell_index_only"] = ({"a.db": index_only()}, [cellpin("by " + N)], 1)
# a short fragment of a cut stream is searched, never reopened as a file
CASES["fragment_not_reopened"] = ({"a.bin": SCRIPT + zlib.compress(b"H\x89\x85\x95\xff\xfc" + rnd(200))[:60]}, None, 0)
# an unusual (1.2 MB, decodable) dictionary size is chance bytes, not lzma-alone (a stated limit)
ODDLZ = b"\x5d\x00\x00\x13\x00" + lzma.compress(BIG * 4, format=lzma.FORMAT_ALONE)[5:3000]
CASES["lzma_magic_in_data"] = ({"a.bin": SCRIPT + ODDLZ}, None, 0)
CASES["cell_pin_twice"] = ({"a.db": database(HOME, HOME)}, [cellpin(HOME)], 1)
STORED_VIEW = "CREATE VIEW" + (VIEW % HOME)[len("create view"):]
CASES["schema_pinned"] = ({"a.db": database(HOME, sql=[VIEW % HOME])}, [cellpin(HOME), cellpin(STORED_VIEW)], 0)
ESCAPED = "".join("&#%d;" % ord(c) for c in N)
CASES["cell_utf16_db_escaped"] = ({"a.db": dbfile("pragma encoding='UTF-16le'; create table t(a);"
                                               "insert into t values('by %s')" % ESCAPED)}, None, 1)


# ── every "raise Blind" reachable from input: a case that only its raise turns BLIND ──
def stored_zip(body):
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w", zipfile.ZIP_STORED) as z:
        z.writestr("m.txt", body)
    return b.getvalue()


def patched(blob, at, new):
    return blob[:at] + new + blob[at + len(new):]


CLEANZIP = zipped("nothing to see " * 20)
CENTRAL = CLEANZIP.index(b"PK\x01\x02")
STORED = stored_zip("nothing to see " * 20)
CASES["zip_encrypted_flag"] = ({"a.zip": patched(patched(CLEANZIP, 6, b"\x01"), CENTRAL + 8, b"\x01")}, None, 2)
CASES["zip_stored_member_cut"] = ({"a.sh": SCRIPT + STORED[:60]}, None, 2)
CASES["zip_no_directory"] = ({"a.zip": STORED[:STORED.index(b"PK\x01\x02")]}, None, 2)
CASES["zip_member_not_walked"] = ({"a.zip": patched(CLEANZIP, 4, b"\x40")}, None, 2)
CASES["pdf_unreadable"] = ({"a.pdf": b"%PDF-1.4\nnot a document\n"}, None, 2)
CASES["sqlite_malformed"] = ({"a.db": patched(database("nothing"), 100, b"\0")}, None, 2)


def broken_index(script, rows, damage):
    """A database whose INDEX is damaged: table scans still read it, the raw
    b-tree walk of the cells exclusion cannot."""
    raw = dbfile(script, rows)
    p = os.path.join(W, "mk3.db")
    with open(p, "wb") as f:
        f.write(raw)
    c = sqlite3.connect(p)
    root = c.execute("select rootpage from sqlite_master where name='i'").fetchone()[0]
    size = c.execute("pragma page_size").fetchone()[0]
    c.close()
    return damage(raw, (root - 1) * size, size)


PLAIN_INDEX = ("create table u(v); create table t(a, b);",
               [("insert into u values(?)", (HOME,)), ("insert into t values('zz', 'other')", ()),
                ("create index i on t(a)", ())])
CASES["index_page_bad_type"] = ({"a.db": broken_index(*PLAIN_INDEX, lambda raw, at, size: patched(raw, at, b"\0"))},
                                [cellpin(HOME)], 2)


def long_record(raw, at, size):
    # the index root is the last page and its one cell ends at the end of the file:
    # a longer payload size than is stored makes the record short
    cell = at + int.from_bytes(raw[at + 8:at + 10], "big")
    assert at + size == len(raw) and raw[cell] < 64
    return patched(raw, cell, bytes((raw[cell] + 60,)))


CASES["index_record_short"] = ({"a.db": broken_index(*PLAIN_INDEX, long_record)}, [cellpin(HOME)], 2)


def cut_chain(raw, at, size):
    pages = [o for o in range(size, len(raw), size) if raw[o + 4:o + 36] == b"y" * 32 and raw[o:o + 4] != b"\0" * 4]
    return patched(raw, pages[-1], b"\0" * 4)


CASES["index_chain_broken"] = ({"a.db": broken_index("pragma page_size=512; create table u(v); create table t(a, b);",
                                                     [("insert into u values(?)", (HOME,)),
                                                      ("insert into t values(?, 'other')", ("y" * 3000,)),
                                                      ("create index i on t(a)", ())], cut_chain)},
                               [cellpin(HOME)], 2)
FILE_PIN = sha(T(HOME))
CASES["row_empty_reason"] = ({"e.log": T(HOME)}, T("file\te.log\t%s\t \tITEM-1\n" % FILE_PIN), 2)
CASES["row_mixed_kinds"] = ({"e.log": T(HOME)}, [("file", "e.log", FILE_PIN), ("lines", "e.log", FILE_PIN + ":1")], 2)
# the size limit, lowered in a copy of the scanner: (files, rows, expected) under it
SMALL_LIMIT = {
    # exactly one byte over the limit: the stream ends cleanly, so only this limit can refuse it
    "limit_stream": ({"a.gz": gzip.compress((b"nothing " * 4000)[:16 * 1024 + 1])}, None, 2),
    "limit_stream_at": ({"a.gz": gzip.compress((b"nothing " * 4000)[:16 * 1024])}, None, 0),
    "limit_blob": ({"a.txt": b"nothing " * 4000}, None, 2),
}
CASES.update(SMALL_LIMIT)

NEST = b"nothing here\n" * 4
for _ in range(7):
    NEST = gzip.compress(NEST)
CASES["nest_clean"] = ({"a.gz": NEST}, None, 2)

# gate-level cases: what is scanned is the index, never the worktree
EXTRA = ("index_not_worktree", "worktree_only", "rev_head", "generic_name", "no_git",
         "excl_worktree_ignored", "excl_from_index", "excl_from_rev",
         "replaced_blob", "replaced_commit", "unmerged_index", "short_blob_read",
         "control_negative", "control_view", "control_cell", "tree_part_missing",
         "decoy_git_env", "decoy_git_env_scanner")
EXCL_PATH = "docs/security/local_path_mask_exclusions.tsv"


def build(name, files):
    d = os.path.join(W, "repo", name)
    if os.path.exists(d):
        return d
    os.makedirs(d)
    git(d, "init", "-q")
    for path, body in files.items():
        p = os.path.join(d, path)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        if isinstance(body, tuple):
            os.symlink(body[1], p)
        else:
            with open(p, "wb") as f:
                f.write(body)
    git(d, "add", "-A")
    return d


def run(gate, root, excl, env=ENV, more=()):
    cmd = ["bash", gate, "--root", root, *(["--exclusions", excl] if excl else []), *more]
    r = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=600)
    return r.returncode, r.stdout + r.stderr


def one(gate, name):
    env, more = ENV, ()
    if name in SMALL_LIMIT or name == "control_cell":
        old, new = (("MAX_BYTES = 256 * 1024 * 1024", "MAX_BYTES = 16 * 1024") if name in SMALL_LIMIT
                    # a broken cell reader: the SQLite control needle has to notice
                    else ("views(val, name, depth + 1)", "()"))
        low = tempfile.mkdtemp(dir=W)
        os.makedirs(low + "/gates")
        os.makedirs(low + "/security")
        shutil.copy(gate, low + "/gates/")
        src = open(os.path.join(os.path.dirname(gate), "..", "security", "local_user_path_scan.py")).read()
        assert src.count(old) == 1
        open(low + "/security/local_user_path_scan.py", "w").write(src.replace(old, new))
        gate = low + "/gates/cm_no_local_user_paths.sh"
    empty = os.path.join(W, "empty.tsv")
    open(empty, "w").close()
    excl = empty
    if name in CASES:
        files, rows, want = CASES[name]
        d = build(name, files)
        if rows is not None:
            excl = os.path.join(W, name + ".tsv")
            if not isinstance(rows, bytes):
                rows = "".join("%s\t%s\t%s\treason\tITEM-1\n" % r for r in rows).encode()
            with open(excl, "wb") as f:
                f.write(rows)
    elif name in ("index_not_worktree", "rev_head"):
        d = build(name, {"a.txt": T(HOME)})
        if name == "rev_head":
            git(d, "commit", "-qm", "x", "--allow-empty")
            open(os.path.join(d, "a.txt"), "w").write("ok")
            git(d, "add", "a.txt")
            more, want = ("--rev", "HEAD"), 1
        else:
            open(os.path.join(d, "a.txt"), "w").write("ok")
            want = 1
    elif name == "worktree_only":
        d = build(name, {"a.txt": T("ok")})
        open(os.path.join(d, "a.txt"), "w").write(HOME)
        want = 0
    elif name.startswith("excl_"):
        pin = "file\ta.txt\t%s\treason\tITEM-1\n" % sha(T(HOME))
        in_tree = "" if name == "excl_worktree_ignored" else pin
        excl = None
        if name == "excl_from_rev":
            d = build(name, {"a.txt": T(HOME), EXCL_PATH: b""})
            git(d, "commit", "-qm", "x", "--allow-empty")
            open(os.path.join(d, EXCL_PATH), "w").write(pin)
            git(d, "add", EXCL_PATH)
            more, want = ("--rev", "HEAD"), 1
        else:
            d = build(name, {"a.txt": T(HOME), EXCL_PATH: T(in_tree)})
            open(os.path.join(d, EXCL_PATH), "w").write("" if in_tree else pin)
            want = 0 if in_tree else 1
    elif name == "generic_name":
        d = build(name, {"a.txt": T("ok")})
        env, want = dict(ENV, HELIX_LOCAL_USER="root"), 2
    elif name == "replaced_blob":
        # a replace ref must not stand in for the blob the tree names
        d = build(name, {"a.txt": T(HOME)})
        clean = os.path.join(W, name + ".clean")
        open(clean, "w").write("clean\n")
        ids = [subprocess.run(["git", "-C", d, *a], capture_output=True, text=True, check=True,
                              env=ENV).stdout.strip() for a in (("rev-parse", ":a.txt"),
                                                                ("hash-object", "-w", clean))]
        git(d, "replace", "-f", *ids)
        want = 1
    elif name == "replaced_commit":
        d = build(name, {"a.txt": T(HOME)})
        git(d, "commit", "-qm", "dirty", "--allow-empty")
        ids = [subprocess.run(["git", "-C", d, "rev-parse", "HEAD"], capture_output=True, text=True,
                              check=True, env=ENV).stdout.strip()]
        open(os.path.join(d, "a.txt"), "w").write("clean\n")
        git(d, "commit", "-qam", "clean", "--allow-empty")
        ids.append(subprocess.run(["git", "-C", d, "rev-parse", "HEAD"], capture_output=True, text=True,
                                  check=True, env=ENV).stdout.strip())
        git(d, "replace", "-f", *ids)
        more, want = ("--rev", ids[0]), 1
    elif name == "unmerged_index":
        d = build(name, {"a.txt": T("ok")})
        blob = subprocess.run(["git", "-C", d, "rev-parse", ":a.txt"], capture_output=True, text=True,
                              check=True, env=ENV).stdout.strip()
        stages = "".join("100644 %s %d\tc.txt\n" % (blob, n) for n in (1, 2, 3))
        subprocess.run(["git", "-C", d, "update-index", "--index-info"], input=stages, text=True,
                       check=True, env=ENV)
        want = 2
    elif name == "short_blob_read":
        # a git that dies in the middle of a blob
        d = build(name, {"a.txt": T("ok")})
        shim = os.path.join(W, "shim")
        os.makedirs(shim, exist_ok=True)
        with open(os.path.join(shim, "git"), "w") as f:
            f.write('#!/bin/sh\ncase " $* " in *" cat-file "*) read -r sha; '
                    'printf "%%s blob 100\\nabc" "$sha"; exit 0 ;; esac\nexec %s "$@"\n' % shutil.which("git"))
        os.chmod(os.path.join(shim, "git"), 0o755)
        env, want = dict(ENV, PATH=shim + os.pathsep + ENV["PATH"]), 2
    elif name == "control_cell":
        d = build(name, {"a.txt": T("ok")})
        want = 2
    elif name in ("control_negative", "control_view"):
        # account names the instrument cannot handle: one that the clean control text holds,
        # and one that a view cannot find back
        d = build(name, {"a.txt": T("ok")})
        env, want = dict(ENV, HELIX_LOCAL_USER="zqxv" if name == "control_negative" else "abc def"), 2
    elif name.startswith("decoy_git_env"):
        # an ambient GIT_DIR / GIT_INDEX_FILE (a hook's, a caller's) names another,
        # clean repository: the verdict must still be the one of --root (§11.4.201)
        d = build(name, {"a.txt": T(HOME)})
        other = build(name + ".decoy", {"a.txt": T("ok")})
        env = dict(ENV, GIT_DIR=os.path.join(other, ".git"),
                   GIT_INDEX_FILE=os.path.join(other, ".git", "index"))
        want = 1
        if name == "decoy_git_env_scanner":  # the scanner run without the gate
            scanner = os.path.join(os.path.dirname(gate), "..", "security", "local_user_path_scan.py")
            r = subprocess.run([sys.executable, "-I", scanner, "scan", "--root", d, "--exclusions", excl],
                               capture_output=True, text=True, env=env, timeout=600)
            out = r.stdout + r.stderr
            ok = r.returncode == want and "HIT " in out and N not in out.lower()
            return ok, "got=%d want=%d" % (r.returncode, want)
    elif name == "tree_part_missing":
        # git lists a.txt and then fails on the missing subtree: a part listing is not a listing
        d = build(name, {"a.txt": T("ok"), "sub/b.txt": T(HOME)})
        git(d, "commit", "-qm", "x", "--allow-empty")
        sub = subprocess.run(["git", "-C", d, "rev-parse", "HEAD:sub"], capture_output=True, text=True,
                             check=True, env=ENV).stdout.strip()
        obj = os.path.join(d, ".git", "objects", sub[:2], sub[2:])
        if os.path.exists(obj):
            os.remove(obj)
        more, want = ("--rev", "HEAD"), 2
    else:
        d = os.path.join(W, "plain")
        os.makedirs(d, exist_ok=True)
        want = 2
    got, out = run(gate, d, excl, env, more)
    low = out.lower()
    leak = any(N[i:i + 5] in low for i in range(len(N) - 4))
    verdict = {0: "PASS", 1: "FAIL", 2: "BLIND"}[want]
    ok = got == want and not leak and "VERDICT: " + verdict in out
    return ok, "got=%d want=%d%s" % (got, want, " LEAK" if leak else "")


ALL = list(CASES) + list(EXTRA)
bad = 0
for c in ALL:
    ok, why = one(GATE, c)
    bad += not ok
    print("CASE %-28s %s %s" % (c, "ok" if ok else "MISMATCH", why), flush=True)

# (mutant, file, old, new, cases that must notice)
S, G = "scan", "gate"
MUTANTS = [
    ("raw", S, 'yield "raw", raw', 'pass', ["bare_name"]),
    ("fold_case", S, "low = data.lower()\n    raw", "low = data\n    raw", ["upper_case"]),
    ("wide", S, 'yield "utf16-32", wide', 'pass', ["utf16", "utf32"]),
    ("escaped", S, 'yield "escaped", extra', 'pass', ["html_name", "url_double"]),
    ("one_round", S, "for _ in range(4):", "for _ in range(1):", ["url_double"]),
    ("wrapped", S, 'yield "wrapped", extra', 'pass', ["wrapped"]),
    ("base64", S, 'yield "base64", n', 'pass', ["base64"]),
    ("base64_flat", S, 'flat = re.sub(rb"[\\r\\n]+[ \\t]*", b"", data)', 'flat = data', ["base64_wrapped"]),
    ("hex", S, 'yield "hex", n', 'pass', ["hex"]),
    ("truncated", S, 'yield "truncated", n', 'pass', ["truncated"]),
    ("pdf_text", S, 'yield "pdf-text-" + view, n', 'pass', ["pdf_kerned"]),
    ("pdf_flate", S, 'yield "pdf-stream-" + view, n', 'pass', ["pdf_unrendered"]),
    ("path_name", S, 'res["hits"].setdefault(path, {})["path-name"] = path_hits', 'pass', ["path_name"]),
    ("7z_passes", S, 'raise Blind("a 7z, lz4 or rar file cannot be opened")', 'continue', ["seven_zip"]),
    ("file_pin_any", S, 'if sha256(data) in {p for _, p in rows}:', 'if True:', ["file_pin_changed", "owed_changed"]),
    ("no_stale_missing", S, 'res["stale"] += [p for p in rows if p not in seen]', 'pass', ["pin_missing_file"]),
    ("no_stale_clean", S, 'res["stale"].append(path)\n            continue', 'pass\n            continue',
     ["file_pin_stale", "line_pin_stale", "cell_pin_stale", "owed_stale"]),
    ("no_stale_partial", S, 'return "stale", found', 'return "excluded", found',
     ["line_pin_one_of_two_gone", "line_pin_fewer", "cell_fewer"]),
    ("count_excess", S, 'bad = [p for p in have if have[p] > pins[p]]', 'bad = [p for p in have if p not in pins]',
     ["cell_duplicate"]),
    ("line_views", S, 'unexplained = [v for v, n in found.items() if n > expected[v]]', 'unexplained = []',
     ["line_new_wrapped", "line_new_b64_wrapped"]),
    ("no_bad", S, 'if bad or unexplained:', 'if unexplained:', ["cell_pin_twice", "cell_pin_new_cell", "schema_hex"]),
    ("no_pin_form", S, 'if not re.fullmatch(PINS[kind], pin):', 'if False:', ["owed_unpinned", "file_bad_pin"]),
    ("no_schema", S, 'units.append(("sqlite_master", col, val))', 'pass', ["schema_pinned", "schema_hex", "column_name"]),
    ("no_sqlite_view", S, 'yield "sqlite-" + view, n', 'pass', ["cell_utf16_db_escaped", "cell_gzip_plain"]),
    ("owed_all", S, 'return "hit", found\n    pins', 'return "owed", found\n    pins', ["owed_not_other", "owed_changed"]),
    ("tree_excl", S, 'if p == DEFAULT_EXCLUSIONS))', 'if False))', ["excl_from_index"]),
    ("octal", S, 'new = OESC.sub(', 'new = (lambda *a: a[1])(', ["octal"]),
    ("invisible", S, 'text = INVIS_STR.sub("", html.unescape(new.decode("latin-1")))',
     'text = html.unescape(new.decode("latin-1"))', ["shy_entity"]),
    ("markup", S, 'yield "markup", extra', 'pass', ["wbr", "docx_runs"]),
    ("dash_join", S, 'for mark in (rb"\\\\?", rb"-?")', 'for mark in (rb"\\\\?",)', ["dash_split"]),
    ("hex_wide", S, 'sum(low.count(h) for h in name.hex)', 'low.count(name.hex[0])', ["utf16_hex", "utf16be_hex_upper"]),
    ("empty_passes", S, 'raise Blind("no tracked file was listed")', 'pass', ["empty_tree"]),
    ("generic_ok", S, 'or name.lower() in GENERIC', '', ["generic_name"]),
    ("no_redact", S, 'return self.pieces.sub("<U>", s)', 'return s', ["path_name"]),
    ("rc_zero", S, 'return 1 if res["hits"] or res["stale"] else 0', 'return 0', ["home_path"]),
    ("error_passes", S, 'print("BLIND unexpected %s" % type(exc).__name__)\n        return 2',
     'return 0', ["excl_not_utf8"]),
    ("gate_blind_pass", G, '*) verdict BLIND 2 ;;', '*) verdict PASS 0 ;;', ["seven_zip"]),
    ("gate_fail_pass", G, '1) verdict FAIL 1 ;;', '1) verdict PASS 0 ;;', ["home_path"]),
    ("gate_drops_rev", G, '--rev) REV="${2:?--rev needs a value}"; shift 2 ;;', '--rev) shift 2 ;;', ["rev_head"]),
    ('zip', S, 'for label, out in payloads:', 'for label, out in (p for p in payloads if p[0] != "zip"):', ['zip']),
    ('gzip', S, 'for label, out in payloads:', 'for label, out in (p for p in payloads if p[0] != "gzip"):', ['gzip_nested']),
    ('xz', S, 'for label, out in payloads:', 'for label, out in (p for p in payloads if p[0] != "xz"):', ['xz']),
    ('bzip2', S, 'for label, out in payloads:', 'for label, out in (p for p in payloads if p[0] != "bzip2"):', ['bzip2']),
    ('zstd', S, 'for label, out in payloads:', 'for label, out in (p for p in payloads if p[0] != "zstd"):', ['zstd']),
    ('png', S, 'for label, out in payloads:', 'for label, out in (p for p in payloads if p[0] != "png"):', ['png_ztxt']),
    ('zlib', S, 'for label, out in payloads:', 'for label, out in (p for p in payloads if p[0] != "zlib"):', ['zlib_container']),
    ('lzma', S, 'for label, out in payloads:', 'for label, out in (p for p in payloads if p[0] != "lzma"):', ['lzma_alone']),
    ('zlib_head_7801', S, 'if (c * 256 + f) % 31 == 0]', 'if (c * 256 + f) % 31 == 0 and (c, f) != (0x78, 1)]', ['zhead_7801']),
    ('zlib_head_78_only', S, 'range(0x08, 0x80, 0x10)', '(0x78,)', ['zhead_081d']),
    ('zlib_cut_passes', S, 'if out or data.startswith(b"\\x5d\\x00\\x00") or not plain_text(data):', 'if False:', ['zhead_789c_cut']),
    ('x_header_cut_passes', S, 'if out or data.startswith(b"\\x5d\\x00\\x00") or not plain_text(data):', 'if not data.startswith(b"x") and (out or not plain_text(data)):', ['zhead_789c_cut', 'zhead_78da_cut']),
    ('embedded_cut_passes', S, 'elif len(out) >= PARTIAL_BLIND:', 'elif False:', ['cut_appended_zlib_large']),
    ('fragment_dropped', S, 'yield kind + "-cut", out', 'pass', ['cut_appended_zlib_small']),
    ('fragment_reopened', S, 'if label.endswith("-cut") else', 'if False else', ['fragment_not_reopened']),
    ('corrupt_passes', S, '            return\n        raise Blind("truncated or unreadable %s stream" % kind)', '            return\n        return', ['corrupt_gzip']),
    ('no_embedded', S, 'if i and not header_ok(kind, data, i):', 'if i:', ['in_tar_gzip', 'appended_zip']),
    ('zip_member_cut', S, 'raise Blind("truncated or unreadable zip member")', 'return', ['cut_appended_zip']),
    ('png_bad_chunk', S, 'raise Blind("truncated or unreadable PNG compressed chunk")', 'pass', ['png_bad_ztxt', 'png_garbage_ztxt']),
    ('pdf_partial', S, 'raise Blind("truncated or unreadable PDF Flate stream")', 'pass', ['pdf_bad_flate']),
    ('gzip_no_magic_rule', S, 'if kind == "gzip" and i and not out and not (', 'if False and not (', ['gzip_magic_in_code']),
    ('gzip_magic_any_output', S, 'if kind == "gzip" and i and not out and not (', 'if kind == "gzip" and i and not (', ['cut_appended_gzip_odd_header']),
    ('lzma_header_any', S, 'return lzma_header(data, i)', 'return True', ['lzma_magic_in_data']),
    ('cell_residue', S, 'unexplained = outside_values(data, roots, name, {p.split(":")[0] for p in pins})', 'unexplained = []', ['cell_pin_residue', 'cells_adjacent']),
    ('zip_encrypted_passes', S, 'raise Blind("an encrypted zip member cannot be opened")', 'pass', ['zip_encrypted_flag']),
    ('zip_stored_cut_passes', S, 'raise Blind("truncated zip member")', 'pass', ['zip_stored_member_cut']),
    ('zip_corrupt_passes', S, 'raise Blind("corrupt or unreadable zip (%s)" % type(exc).__name__)', 'pass', ['zip_no_directory']),
    ('zip_mismatch_passes', S, 'raise Blind("a zip directory entry does not match a local header")', 'pass', ['zip_member_not_walked']),
    ('pdftotext_failed_passes', S, 'raise Blind("pdftotext failed on a tracked PDF")', 'pass', ['pdf_unreadable']),
    ('sqlite_error_passes', S, 'raise Blind("unreadable SQLite database (%s)" % type(exc).__name__)', 'pass', ['sqlite_malformed']),
    ('page_type_passes', S, 'raise Blind("unreadable SQLite page")', 'pass', ['index_page_bad_type']),
    ('chain_broken_passes', S, 'raise Blind("broken SQLite overflow chain")', 'pass', ['index_chain_broken']),
    ('short_record_passes', S, 'raise Blind("short SQLite record")', 'pass', ['index_record_short']),
    ('nesting_passes', S, 'raise Blind("container nesting deeper than the scan limit")', 'pass', ['nest_clean']),
    ('unmerged_passes', S, 'raise Blind("the index holds an unmerged path")', 'pass', ['unmerged_index']),
    ('short_read_passes', S, 'raise Blind("short read of a blob")', 'pass', ['short_blob_read']),
    ('row_form_passes', S, 'raise Blind("exclusions line %d is not kind, path, pin, reason, item" % no)', 'pass', ['row_empty_reason']),
    ('mixed_kinds_passes', S, 'raise Blind("exclusions line %d mixes kinds for one path" % no)', 'pass', ['row_mixed_kinds']),
    ('stream_limit_passes', S, 'raise Blind("compressed stream larger than the scan limit")', 'pass', ['limit_stream']),
    ('blob_limit_passes', S, 'raise Blind("a tracked blob is larger than the scan limit")', 'pass', ['limit_blob']),
    ('path_blind_swallowed', S, 'raise Blind("%s: %s" % (path, exc))', 'pass', ['corrupt_gzip']),
    ('replace_blob', S, '"git", "--no-replace-objects", "-C", root, "cat-file"', '"git", "-C", root, "cat-file"', ['replaced_blob']),
    ('replace_tree', S, '"git", "--no-replace-objects", "-C", root, "ls-tree"', '"git", "-C", root, "ls-tree"', ['replaced_commit']),
    ('tree_fail_ignored', S, 'raise Blind("git could not list the tree")', 'pass', ['tree_part_missing']),
    ('view_needle_off', S, 'raise Blind("control needle not found through view %s" % view)', 'pass', ['control_view']),
    ('cell_needle_off', S, 'raise Blind("control needle not found in a SQLite cell")', 'pass', ['control_cell']),
    ('negative_control_off', S, 'raise Blind("negative control: a clean text was reported")', 'pass', ['control_negative']),
    ('index_copy_unpinned', S, 'loose.add("unpinned-copy")', 'pass', ['cell_index_only']),
    # the gate unsets the same variables first, so only the direct scanner run sees this one
    ('git_env_unscrubbed', S, '    _ge_os.environ.pop(_ge_v, None)', '    pass', ['decoy_git_env_scanner']),
]
alive = 0
if MODE != "--cases-only":
    for mid, which, old, new, hints in MUTANTS:
        md = os.path.join(W, "mut", mid)
        os.makedirs(md + "/gates")
        os.makedirs(md + "/security")
        shutil.copy(GATE, md + "/gates/")
        shutil.copy(SCAN, md + "/security/")
        target = md + ("/security/local_user_path_scan.py" if which == S else "/gates/cm_no_local_user_paths.sh")
        src = open(target).read()
        if src.count(old) != 1:
            alive += 1
            print("MUTANT %-20s APPLY-FAILED matches=%d" % (mid, src.count(old)))
            continue
        open(target, "w").write(src.replace(old, new))
        gate = md + "/gates/cm_no_local_user_paths.sh"
        killed = [h for h in hints if not one(gate, h)[0]]
        alive += not killed
        print("MUTANT %-20s %s" % (mid, "killed by " + killed[0] if killed else "SURVIVED"), flush=True)

print("SUMMARY cases=%d mismatches=%d mutants=%d not_killed=%d"
      % (len(ALL), bad, 0 if MODE == "--cases-only" else len(MUTANTS), alive))
sys.exit(1 if bad or alive else 0)
PY
