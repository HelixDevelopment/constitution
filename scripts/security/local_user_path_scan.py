#!/usr/bin/env python3
"""local_user_path_scan.py - the ONE definition of local-user path forms.

Purpose
    Finds, and optionally masks, the local operator account name where it
    appears inside a PATH-SHAPED string in tracked content (section 11.4.10,
    section 11.4.303, item CON-584). The same FORMS table drives both the
    masking pass (`mask-files`) and the regression gate
    (scripts/gates/cm_no_local_user_paths.sh), so the two can never disagree
    about what a leak is (section 11.4.276(C) class-wide closure).

Declared forms (each one is a member of the class; the self-test needles
every one; the list is closed, and anything not on it is out of scope)
    exact          home/<user>              (also /home/<user>, /var/home/<user>)
                   Every "/" between path segments of the slash forms (exact, prefix,
                   run_media, macos, tmp_dir, mnt_volume) is matched by ONE
                   separator normaliser, SL: one or more slashes with any "./"
                   segments between them, so home//<user> and home/./<user> are the
                   exact form too.
    prefix         home/<first k chars>     (k >= 5; a truncated account)
    encoded        -home-<user>-            (per-project directory encoding)
    systemd_unit   home-<user>-...          (systemd unit escaping, no dash)
    underscore     home_<user>_...          (file names built from a path)
    run_media      media/<user>             (/run/media/<user>, /media/<user>)
    enc_run_media  -run-media-<user>-
    macos          Users/<user>
    windows        Users\\<user>            (C:\\Users\\<user>, one or two \\)
    tmp_dir        tmp/<user>, tmp/<seg>/<user>  (/tmp/<user>, /var/tmp/<user>,
                   /tmp/.private/<user>/; also a truncated prefix of the name)
    mnt_volume     mnt/<user>, mnt/<vol>/<user>
    shell_var      $VAR/<user>, ${VAR}/<user>
    json_escaped   \\/home\\/<user>
    url_encoded    %2Fhome%2F<user>, also %252F (any depth of %25)
    html_entity    &#47;home&#47;<user>, &#x2F;, &sol;
    split_list     'home', '<user>'         (a path split into a list)
    tilde          ~<user>
    user_at        <user>@                  (ssh login, user@host)
Declared layers (the same forms, read through an encoding or a container)
    raw, wrapped (line breaks inside a path joined), utf16 (LE and BE),
    utf32 (LE and BE), base64 and hex of "home/<user>" (needle search, no
    masking), zip members (docx, xlsx, ...), gzip, xz, bzip2 (every level),
    zstd, SQLite text cells, PDF text layer and PDF Flate streams; the
    symlink layer: a symlink's target text (git publishes it as the link's
    blob; the file behind the link is never read), labelled
    <path>!symlink-target; and the path layer: the tracked file path itself
    (`git ls-files` publishes it), which an exclusion row never covers.
    A 7z, lz4 or rar container cannot be opened and makes the scan BLIND.
Out of scope by design (see docs/security/local_path_mask_exclusions.md)
    Bare mentions that are not path-shaped: a public forge handle such as
    <handle>/<repo>, a Java package segment, an OS-user field such as
    `user:<name>`, the owner and group columns of `ls -l`, the user name in an
    sshd log line, a waiver authoriser name. A path composed at run time from
    separate pieces (`H=/ho; P="${H}me/<user>"`) is undecidable statically and
    is also out of scope; the shell_var form covers the common `$VAR/<user>`.

The account name
    Read from HELIX_LOCAL_USER (the gate sets it; a test seam) or else from
    the OS password database for the running uid (pwd.getpwuid), never from
    the LOGNAME or USER environment. It is NEVER printed, not even in part:
    a context line is cut from a region masked before the cut (every form hit
    and every full-name occurrence), and a label masks every piece of the name
    of 5 or more characters; both print <USER>. A name shorter than 3 characters,
    or one equal to the mask placeholder, cannot be scanned honestly and
    yields BLIND (exit 2).

Usage
    local_user_path_scan.py selftest
    local_user_path_scan.py scan --root R [--exclusions TSV] [--json OUT]
                                 [--files-from F | --files-from0 F | FILE...]
        --files-from0 reads a NUL-separated list (git ls-files -z), so a path
        git would quote is still scanned. A listed path that is neither a
        regular file nor a symlink is BLIND (never skipped silently); an
        exclusion row is STALE when it matches no scanned file or when every
        file it matches holds no hit.
    local_user_path_scan.py fixtures DIR      (control files for the gate)
    local_user_path_scan.py mask-files --root R [--exclusions TSV] FILE...
    local_user_path_scan.py mask-db DB [--skip TABLE.COLUMN ...]

Exit codes
    0 PASS (no hit outside the exclusions, no stale exclusion row)
    1 FAIL (a hit outside the exclusions, or a stale exclusion row)
    2 BLIND (account name unresolvable, a control needle misbehaved, a
            required extractor such as pdftotext is missing for a PDF, an
            unreadable file or container, or any unexpected error) - never
            a pass
    64 usage error

Side effects
    scan and selftest are read-only. mask-files replaces each changed text file
    ATOMICALLY: the masked text is written to a temporary file in the same
    directory, fsynced, given the original mode and renamed over the path
    (os.replace), and the directory is fsynced. It never writes into the old
    inode, so a hardlinked copy of the file (a section 9.2 `cp -al` backup)
    keeps the unmasked bytes, and a crash leaves either the old or the new
    file, never a truncated one (a file with more than one link is reported
    NOTE-HARDLINK: the other links keep the old text). It never writes through
    a link: a symlink is reported SKIP-SYMLINK (its target text is fixed by
    hand), a path whose parent leads out of the root SKIP-OUTSIDE-ROOT, a file
    owned by another user SKIP-NOT-OWNER, a binary file (a known container
    magic or a NUL byte) SKIP-BINARY. Exclusion rows are matched on the
    root-relative path after one normaliser (./x and an absolute path inside
    the root match the same row as x). mask-db sets `pragma secure_delete=ON`
    (and reads it back; otherwise BLIND) so freed pages hold no old text, and
    REFUSES (exit 2) a database path that is a symlink or a file with more
    than one hard link, and likewise a -wal, -shm or -journal sidecar that is
    a symlink or has more than one hard link (SQLite writes all of them in
    place, so a hardlinked backup would change too; copy the database and
    every sidecar to new files and move them over the originals), then
    rewrites text cells of a plain SQLite database in one
    transaction, and REFUSES (exit 2) a workable-items database, whose
    history rows are append-only and are written only by the engine
    (scripts/workable-items/bin/workable-items). Neither touches a path
    listed in the exclusions file.

Dependencies
    python3 >= 3.14 (stdlib; compression.zstd for zstd streams); pdftotext
    (poppler) only when a PDF is scanned.
"""
import base64
import bisect
import bz2
import fnmatch
import gzip
import io
import json
import lzma
import os
import pwd
import re
import shutil
import stat
import sqlite3
import subprocess
import sys
import tempfile
import zipfile
import zlib

try:
    from compression import zstd as _zstd
except ImportError:  # older Python: a zstd stream then makes the scan BLIND
    _zstd = None

PLACEHOLDER = "USER"
BLANK = "\ue000"  # a private-use character: marks masked text before a context cut
PREFIX_MIN = 5
WORDCH = "A-Za-z0-9_"
# a slash written as an HTML character reference
ENT_SLASH = r"(?:&#0*47;|&#[xX]0*2[Ff];|&sol;)"

# ONE separator normaliser for the slash path forms: "/" or "//" or "/./" ...
SL = r"/+(?:\./+)*"

# (form name, regex template). {N} = the needle alternation (full name, and for
# path forms its truncated prefixes); {F} = the full name only; {P} = the
# truncated prefixes only. Group "u" is the part that masking replaces with
# the placeholder. Ordered: the most specific forms first so a hit is
# classified once.
FORMS = [
    ("json_escaped", r"(?:\\/)+home(?:\\/)+(?P<u>{N})(?![" + WORDCH + r"])"),
    ("url_encoded", r"(?:%(?:25)*2[Ff])+home(?:%(?:25)*2[Ff])+(?P<u>{N})(?![" + WORDCH + r"])"),
    ("html_entity", r"(?:" + ENT_SLASH + r")+home(?:" + ENT_SLASH + r")+(?P<u>{N})(?![" + WORDCH + r"])"),
    ("split_list", r"""['"](?:home|Users|media)['"]\s*,\s*['"](?P<u>{N})['"]"""),
    ("enc_run_media", r"-run-media-(?P<u>{N})(?![" + WORDCH + r"])"),
    ("encoded", r"-home-(?P<u>{N})(?![" + WORDCH + r"])"),
    ("systemd_unit", r"(?<![" + WORDCH + r"-])home-(?P<u>{N})(?![" + WORDCH + r"])"),
    ("underscore", r"(?<![A-Za-z0-9])home_(?P<u>{F})(?![A-Za-z0-9])"),
    ("run_media", r"(?<![" + WORDCH + r"])media{SL}(?P<u>{N})(?![" + WORDCH + r"])"),
    ("macos", r"(?<![" + WORDCH + r"])Users{SL}(?P<u>{N})(?![" + WORDCH + r"])"),
    ("windows", r"(?<![" + WORDCH + r"])Users\\+(?P<u>{N})(?![" + WORDCH + r"])"),
    ("tmp_dir", r"(?<![" + WORDCH + r"])tmp{SL}(?:[^/\\\s]{1,64}{SL})?(?P<u>{N})(?![" + WORDCH + r"])"),
    ("mnt_volume", r"(?<![" + WORDCH + r"])mnt{SL}(?:[^/\\\s]{1,64}{SL})?(?P<u>{F})(?![" + WORDCH + r"])"),
    ("shell_var", r"\$\{?[A-Za-z_][A-Za-z0-9_]*\}?[/\\]+(?P<u>{F})(?![" + WORDCH + r"])"),
    ("exact", r"(?<![" + WORDCH + r"])home{SL}(?P<u>{F})(?![" + WORDCH + r"])"),
    ("prefix", r"(?<![" + WORDCH + r"])home{SL}(?P<u>{P})(?![" + WORDCH + r"])"),
    ("tilde", r"~(?P<u>{F})(?![" + WORDCH + r"])"),
    ("user_at", r"(?<![" + WORDCH + r".@-])(?P<u>{F})@"),
]
LAYER_FORMS = ["utf16", "utf32", "base64", "hex", "wrapped"]
FORM_NAMES = [f[0] for f in FORMS] + LAYER_FORMS

# a line break, with the blanks around it, that may split a path
WRAP_RX = re.compile(r"[ \t]*\r?\n[ \t]*")
# bzip2 header byte 4 is the block size, 1..9; level 9 is listed inline
BZ2_LOWER_LEVELS = tuple((b"BZh%d" % i, bz2.decompress) for i in range(1, 9))
ZSTD_MAGIC = b"\x28\xb5\x2f\xfd"
UNOPENABLE = ((b"7z\xbc\xaf\x27\x1c", "7z"), (b"\x04\x22\x4d\x18", "lz4"),
              (b"Rar!\x1a\x07", "rar"))


class Blind(Exception):
    pass


class Usage(Exception):
    pass


def resolve_user():
    u = os.environ.get("HELIX_LOCAL_USER") or ""
    if not u:
        try:
            u = pwd.getpwuid(os.getuid()).pw_name
        except KeyError:
            u = ""
    if len(u) < 3 or u.lower() == PLACEHOLDER.lower() or not re.fullmatch(r"[A-Za-z0-9._-]+", u):
        raise Blind("account name unresolvable or unscannable")
    return u


def compile_forms(user):
    full = re.escape(user)
    prefixes = [re.escape(user[:k]) for k in range(len(user) - 1, PREFIX_MIN - 1, -1)]
    pre = "|".join(prefixes) if prefixes else "(?!x)x"
    both = full + ("|" + pre if prefixes else "")
    out = []
    for name, tmpl in FORMS:
        rx = tmpl.replace("{SL}", SL).replace("{N}", both).replace("{F}", full).replace("{P}", pre)
        out.append((name, re.compile(rx, re.I)))
    return out


def b64_needles(needle):
    """Base64 cores of `needle` at the three byte alignments, standard and
    URL-safe alphabets. A core keeps only characters fixed by needle bytes."""
    out = set()
    start = {0: 0, 1: 2, 2: 3}
    for k in (0, 1, 2):
        enc = base64.b64encode(b"\0" * k + needle)
        core = enc[start[k]:((k + len(needle)) // 3) * 4]
        if len(core) >= 8:
            out.add(core)
            out.add(core.translate(bytes.maketrans(b"+/", b"-_")))
    return sorted(out)


class Scanner:
    def __init__(self, user):
        self.user = user
        self.forms = compile_forms(user)
        self.pre = user[:PREFIX_MIN].lower()
        low = user.lower()
        self.u16 = low.encode("utf-16-le")
        self.u32 = low.encode("utf-32-le")
        needle = ("home/" + low).encode()
        self.b64 = b64_needles(needle)
        self.hexn = sorted({needle.hex().encode(), needle.hex().upper().encode()})
        self.mask_rx = re.compile(re.escape(user), re.I)
        # every piece of the name of PREFIX_MIN or more characters (the whole name
        # when it is shorter), longest first: a label never prints a fragment
        k = min(PREFIX_MIN, len(user))
        pieces = sorted({user[i:j] for i in range(len(user)) for j in range(i + k, len(user) + 1)},
                        key=len, reverse=True)
        self.label_rx = re.compile("|".join(re.escape(x) for x in pieces), re.I)

    # ---- text layer -------------------------------------------------------
    def hits_text(self, text):
        if self.pre not in text.lower():
            return []
        found = []
        taken = []
        for name, rx in self.forms:
            for m in rx.finditer(text):
                s, e = m.span("u")
                if any(a <= s < b for a, b in taken):
                    continue
                taken.append((s, e))
                found.append((name, s, e))
        return found

    def wrapped_hits(self, text):
        """Hits that exist only once line breaks inside a path are joined.
        Spans are mapped back to the raw text."""
        if "\n" not in text:
            return []
        segs = []
        parts = []
        j = r = 0
        for m in WRAP_RX.finditer(text):
            segs.append((j, r))
            parts.append(text[r:m.start()])
            j += m.start() - r
            r = m.end()
        segs.append((j, r))
        parts.append(text[r:])
        joined = "".join(parts)
        starts = [s[0] for s in segs]

        def raw(pos):
            k = bisect.bisect_right(starts, pos) - 1
            return segs[k][1] + (pos - segs[k][0])
        return [(name, raw(s), raw(e - 1) + 1) for name, s, e in self.hits_text(joined)]

    def text_hits(self, text):
        """(layer, form, start, end) for the raw text and the wrapped layer;
        a wrapped hit that overlaps a raw hit is not reported twice."""
        raw = self.hits_text(text)
        out = [("raw", n, s, e) for n, s, e in raw]
        for n, s, e in self.wrapped_hits(text):
            if not any(s < b and a < e for _, a, b in raw):
                out.append(("wrapped", n, s, e))
        return out

    def masked_ctx(self, text, s, e):
        # Mask BEFORE cutting: every form hit and every full-name occurrence of
        # a region wider than the window is blanked (length kept), then the
        # window is cut, so a name that straddles the window edge can never be
        # printed in part (R3-4).
        a = max(0, s - 30)
        b = min(len(text), e + 30)
        pad = len(self.user) + 64
        wa = max(0, a - pad)
        wb = min(len(text), b + pad)
        seg = list(text[wa:wb])
        for x, y in self.mask_spans(text[wa:wb]):
            seg[x:y] = BLANK * (y - x)
        for m in self.mask_rx.finditer(text, wa, wb):
            seg[m.start() - wa:m.end() - wa] = BLANK * (m.end() - m.start())
        seg[s - wa:e - wa] = BLANK * (e - s)
        c = re.sub(BLANK + "+", "<USER>", "".join(seg)[a - wa:b - wa])
        # a standalone piece of the name (5 or more characters) is no form hit: mask it too (F2)
        return self.label_rx.sub("<USER>", c).replace("\n", "\\n")

    def safe(self, label):
        return self.label_rx.sub("<USER>", label)

    def mask_spans(self, text):
        merged = []
        for s, e in sorted((s, e) for _, _, s, e in self.text_hits(text)):
            if merged and s < merged[-1][1]:
                merged[-1] = (merged[-1][0], max(merged[-1][1], e))
            else:
                merged.append((s, e))
        return sorted(merged, reverse=True)

    def mask_text(self, text):
        spans = self.mask_spans(text)
        for s, e in spans:
            text = text[:s] + PLACEHOLDER + text[e:]
        return text, len(spans)

    # ---- byte layers ------------------------------------------------------
    def scan_bytes(self, label, buf, report, path=None):
        text = buf.decode("utf-8", "replace")
        for layer, name, s, e in self.text_hits(text):
            report(label, layer, name, self.masked_ctx(text, s, e))
        low = buf.lower()
        # a little-endian needle also sits inside big-endian text one byte
        # (UTF-16) or three bytes (UTF-32) later, so the shifted decodes below
        # read both byte orders
        if self.u16 in low:
            for off in (0, 1):
                t16 = buf[off:].decode("utf-16-le", "ignore")
                for name, s, e in self.hits_text(t16):
                    report(label, "utf16", "utf16:" + name, "<utf16 hit>")
        if self.u32 in low:
            for off in range(4):
                t32 = buf[off:].decode("utf-32-le", "ignore")
                for name, s, e in self.hits_text(t32):
                    report(label, "utf32", "utf32:" + name, "<utf32 hit>")
        for kind, needles in (("base64", self.b64), ("hex", self.hexn)):
            if any(n in buf for n in needles):
                report(label, kind, kind, "<%s of home/<USER> >" % kind)
        self.containers(label, buf, report, path)

    def containers(self, label, buf, report, path):
        if buf[:4] == b"PK\x03\x04":
            try:
                with zipfile.ZipFile(io.BytesIO(buf)) as z:
                    for n in z.namelist():
                        self.scan_bytes(label + "!" + n, z.read(n), report)
            except Blind:
                raise
            except Exception as ex:
                raise Blind("zip unreadable: %s (%s)" % (self.safe(label), type(ex).__name__))
        for magic, fn in ((b"\x1f\x8b", gzip.decompress), (b"\xfd7zXZ\x00", lzma.decompress),
                          (b"BZh9", bz2.decompress)) + BZ2_LOWER_LEVELS:
            if buf.startswith(magic):
                try:
                    data = fn(buf)
                except Exception as ex:
                    raise Blind("archive unreadable: %s (%s)" % (self.safe(label), type(ex).__name__))
                self.scan_bytes(label + "!decompressed", data, report)
        if buf.startswith(ZSTD_MAGIC):
            if _zstd is None:
                raise Blind("zstd stream but no zstd module: " + self.safe(label))
            try:
                data = _zstd.decompress(buf)
            except Exception as ex:
                raise Blind("zstd unreadable: %s (%s)" % (self.safe(label), type(ex).__name__))
            self.scan_bytes(label + "!decompressed", data, report)
        for magic, kind in UNOPENABLE:
            if buf.startswith(magic):
                raise Blind("container not opened: %s (%s)" % (self.safe(label), kind))
        if buf.startswith(b"SQLite format 3\x00"):
            self.scan_sqlite(label, buf, path, report)
        if buf.startswith(b"%PDF"):
            self.scan_pdf(label, buf, path, report)

    def scan_pdf(self, label, buf, path, report):
        exe = shutil.which("pdftotext")
        if not exe:
            raise Blind("pdftotext missing; cannot read the text layer of " + self.safe(label))
        with tempfile.NamedTemporaryFile(suffix=".pdf") as tf:
            tf.write(buf)
            tf.flush()
            r = subprocess.run([exe, "-q", tf.name, "-"], capture_output=True, timeout=300)
        if r.returncode != 0:
            raise Blind("pdftotext failed on " + self.safe(label))
        t = r.stdout.decode("utf-8", "replace")
        for layer, tt in (("pdftotext", t), ("pdftotext-joined", re.sub(r"[\s\x0c]+", "", t))):
            for name, s, e in self.hits_text(tt):
                report(label, layer, name, self.masked_ctx(tt, s, e))
        for m in re.finditer(rb"stream\r?\n(.*?)\r?\nendstream", buf, re.S):
            try:
                d = zlib.decompress(m.group(1))
            except Exception:
                continue
            dt = d.decode("latin-1")
            for name, s, e in self.hits_text(dt):
                report(label, "pdf-inflated", name, self.masked_ctx(dt, s, e))

    def scan_sqlite(self, label, buf, path, report):
        tmpd = tempfile.mkdtemp(prefix="lups_")
        try:
            p = os.path.join(tmpd, "x.db")
            with open(p, "wb") as f:
                f.write(buf)
            con = sqlite3.connect("file:%s?mode=ro" % p, uri=True)
            tabs = [r[0] for r in con.execute("select name from sqlite_master where type='table'")]
            for t in tabs:
                cols = [r[1] for r in con.execute('pragma table_info("%s")' % t.replace('"', '""'))]
                for c in cols:
                    q = 'select rowid, "%s" from "%s"' % (c.replace('"', '""'), t.replace('"', '""'))
                    try:
                        rows = con.execute(q).fetchall()
                    except sqlite3.OperationalError:
                        rows = con.execute('select NULL, "%s" from "%s"' % (
                            c.replace('"', '""'), t.replace('"', '""'))).fetchall()
                    for rid, v in rows:
                        if v is None:
                            continue
                        s = v.decode("utf-8", "replace") if isinstance(v, bytes) else str(v)
                        for layer, name, a, b in self.text_hits(s):
                            report("%s!%s.%s#%s" % (label, t, c, rid), "sqlite", name,
                                   self.masked_ctx(s, a, b))
            con.close()
        except sqlite3.DatabaseError as ex:
            raise Blind("sqlite unreadable: %s (%s)" % (self.safe(label), type(ex).__name__))
        finally:
            shutil.rmtree(tmpd, ignore_errors=True)


# ---- exclusions -----------------------------------------------------------
def load_exclusions(path):
    """TSV: <glob>\t<reason>\t<item-id>. Every row needs all three fields."""
    rows = []
    if not path:
        return rows
    with open(path, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) < 3 or not all(p.strip() for p in parts[:3]):
                raise Blind("exclusions row %d lacks glob, reason or item id" % n)
            if not re.fullmatch(r"[A-Z]{2,}-\d+", parts[2].strip()):
                raise Blind("exclusions row %d item id is not an id" % n)
            rows.append(parts[0].strip())
    return rows


def norm_rel(root, rel):
    """The ONE path normaliser for exclusion matching: the root-relative path
    of `rel` with its parent directory resolved and the leaf kept (a leaf
    symlink is not followed). None when the parent leads out of the root."""
    top = os.path.realpath(root)
    p = os.path.join(root, rel)
    base = os.path.basename(p)
    if base in ("", ".", ".."):
        parent, base = os.path.realpath(p), ""
    else:
        parent = os.path.realpath(os.path.dirname(p) or ".")
    if parent != top and not parent.startswith(top.rstrip(os.sep) + os.sep):
        return None
    full = os.path.join(parent, base) if base else parent
    return os.path.relpath(full, top).replace(os.sep, "/")


def excluded(rel, globs):
    return any(fnmatch.fnmatchcase(rel, g) for g in globs)


# ---- self-test (control needles) -------------------------------------------
def positive_texts(u, p):
    """One positive text per text form."""
    t = {
        "exact": "see /home/%s/Projects/x" % u,
        "encoded": "dir -home-%s-Projects-c/01" % u,
        "systemd_unit": "unit home-%s-Projects.mount" % u,
        "underscore": "db home_%s_Projects_c.sqlite" % u,
        "run_media": "mount /run/media/%s/DISK" % u,
        "enc_run_media": "x -run-media-%s-DISK-y" % u,
        "macos": "path /Users/%s/Library" % u,
        "windows": "C:\\Users\\%s\\AppData" % u,
        "tmp_dir": "scratch /tmp/%s/work" % u,
        "mnt_volume": "disk /mnt/DATA/%s/x" % u,
        "shell_var": 'P="$H/%s/x"' % u,
        "json_escaped": '{"p":"\\/home\\/%s\\/a"}' % u,
        "url_encoded": "file=%%252Fhome%%252F%s%%252Fa" % u,
        "html_entity": "<p>&#x2F;home&#47;%s&#47;x</p>" % u,
        "split_list": "(1, ['', 'home', '%s', '.cache'])" % u,
        "tilde": "cd ~%s/work" % u,
        "user_at": "ssh %s@host.example" % u,
    }
    if p:
        t["prefix"] = "on that host /home/%s/Factory/x" % p
    return t


def positive_blobs(u):
    """One positive byte blob per byte layer: layer -> bytes."""
    needle = ("x /home/%s/y" % u)
    return {
        "utf16": needle.encode("utf-16-le"),
        "utf32": needle.encode("utf-32-be"),
        "base64": b"cfg=" + base64.b64encode(("q/home/%s/y" % u).encode()),
        "hex": b"blob " + ("/home/%s/y" % u).encode().hex().encode(),
        "wrapped": ("path /home/\n  %s/Projects/x\n" % u).encode(),
    }


def selftest(sc):
    u = sc.user
    p = u[:PREFIX_MIN] if len(u) > PREFIX_MIN else None
    positives = positive_texts(u, p)
    bad = []
    for form, text in positives.items():
        names = [h[0] for h in sc.hits_text(text)]
        if form not in names:
            bad.append("positive needle missed form " + form)
        masked, n = sc.mask_text(text)
        if n < 1 or sc.hits_text(masked):
            bad.append("mask did not clear form " + form)
    two = "a /home/%s/x and b /home/%s/y" % (u, u)
    masked, n = sc.mask_text(two)
    if n != 2 or sc.hits_text(masked) or sc.mask_rx.search(masked):
        bad.append("mask did not clear every occurrence")
    blobs = positive_blobs(u)
    other_order = [("utf16", ("x /home/%s/y" % u).encode("utf-16-be")),
                   ("utf32", ("x /home/%s/y" % u).encode("utf-32-le"))]
    for layer, blob in list(blobs.items()) + other_order:
        got = []
        sc.scan_bytes("selftest.bin", blob, lambda *a: got.append(a))
        if not any(g[1] == layer for g in got):
            bad.append("positive needle missed layer " + layer)
    wrapped, n = sc.mask_text(blobs["wrapped"].decode())
    if n < 1 or sc.text_hits(wrapped):
        bad.append("mask did not clear layer wrapped")
    # negative needle: the same text with a fabricated account name
    fake = Scanner("zqxnobodyq" if u.lower() != "zqxnobodyq" else "qzynobodyr")
    for form, text in positives.items():
        if fake.hits_text(text):
            bad.append("negative needle fired on form " + form)
    for layer, blob in blobs.items():
        got = []
        fake.scan_bytes("selftest.bin", blob, lambda *a: got.append(a))
        if got:
            bad.append("negative needle fired on layer " + layer)
    # golden-FALSE: the mask placeholder and non-path mentions never fire
    golden_false = [
        "/home/USER/Projects/x", "-home-USER-Projects", "~USER/x", "USER@host",
        "%s/vasic is a forge handle" % u, "package net.%s.factory" % u,
        "user:%s, kernel" % u, "/home/%sx/y" % u, "/homeless/%s" % u,
        "build%s@ci" % u, "x.%s@y" % u, "ci-%s@z" % u, "/tmp/%sx" % u,
        "home_%sx" % u, "nohome-%s" % u, "C:\\Users\\%sx" % u,
        "Accepted publickey for %s from 10.0.0.2" % u,
        "-rw-r--r-- 1 %s %s 10 Dec 1 x" % (u, u), "['', 'opt', '%s']" % u,
        "~%sx" % u, "/tmp/a/%sx" % u, "/home//%sx" % u,
    ]
    for t in golden_false:
        if sc.hits_text(t) or sc.text_hits(t):
            bad.append("golden-FALSE text fired")
    return bad


# ---- commands --------------------------------------------------------------
def value(args, i):
    if i + 1 >= len(args) or not args[i + 1]:
        raise Usage("%s needs a value" % args[i])
    return args[i + 1]


def cmd_scan(args, sc):
    root = "."
    excl = None
    jout = None
    files = []
    ff = None
    ff0 = None
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--root":
            root = value(args, i); i += 2
        elif a == "--exclusions":
            excl = value(args, i); i += 2
        elif a == "--json":
            jout = value(args, i); i += 2
        elif a == "--files-from":
            ff = value(args, i); i += 2
        elif a == "--files-from0":
            ff0 = value(args, i); i += 2
        elif a.startswith("--"):
            raise Usage("unknown option " + a)
        else:
            files.append(a); i += 1
    if ff:
        with open(ff, encoding="utf-8") as f:
            files += [l.rstrip("\n") for l in f if l.strip()]
    if ff0:
        with open(ff0, "rb") as f:
            files += [os.fsdecode(x) for x in f.read().split(b"\0") if x]
    globs = load_exclusions(excl)
    used = set()
    ghits = {g: 0 for g in globs}
    hits = []
    skipped = []
    scanned = 0
    for rel in files:
        nr = norm_rel(root, rel)
        if nr is None:
            raise Blind("listed path outside the root: " + sc.safe(rel))
        mine = [g for g in globs if fnmatch.fnmatchcase(nr, g)]
        used.update(mine)
        # the tracked path itself (`git ls-files` publishes it); an exclusion
        # row covers content only, never the name of the file
        for name, s, e in sc.hits_text(rel):
            hits.append({"file": sc.safe(rel), "layer": "path", "form": name,
                         "ctx": sc.masked_ctx(rel, s, e)})
        p = os.path.join(root, rel)
        if os.path.islink(p):
            # git publishes a symlink as a blob holding its target text: scan
            # that text, never the file the link points at
            try:
                buf = os.fsencode(os.readlink(p))
            except OSError as ex:
                raise Blind("unreadable symlink: %s (%s)" % (sc.safe(rel), type(ex).__name__))
            rel_lab = rel + "!symlink-target"
        elif os.path.isfile(p):
            try:
                with open(p, "rb") as f:
                    buf = f.read()
            except OSError as ex:
                raise Blind("unreadable file: %s (%s)" % (sc.safe(rel), type(ex).__name__))
            rel_lab = rel
        else:
            # a listed path that is not a file is never skipped silently (R3-6)
            raise Blind("listed path missing or not a regular file: " + sc.safe(rel))
        scanned += 1
        # a symlink's bytes are its target text: no file path is handed on, so
        # no layer can ever open the file behind the link
        fp = None if rel_lab != rel else p
        if mine:
            n0 = []
            sc.scan_bytes(rel_lab, buf, lambda *a: n0.append(a), fp)
            for g in mine:
                ghits[g] += len(n0)
            if n0:
                skipped.append({"file": sc.safe(rel), "hits": len(n0)})
            continue
        sc.scan_bytes(rel_lab, buf, lambda lab, lay, form, ctx: hits.append(
            {"file": sc.safe(lab), "layer": lay, "form": form, "ctx": ctx}), fp)
    # stale: a row that matches no scanned file, or whose files hold no hit
    # (it hides nothing today and would hide a future leak) (R3-11)
    stale = [g for g in globs if g not in used or ghits[g] == 0]
    summary = {"files_scanned": scanned, "hits": len(hits),
               "files_with_hits": len({h["file"].split("!")[0] for h in hits}),
               "excluded_files_with_hits": len(skipped),
               "excluded_hits": sum(s["hits"] for s in skipped),
               "stale_exclusions": len(stale)}
    if jout:
        with open(jout, "w", encoding="utf-8") as f:
            json.dump({"summary": summary, "hits": hits, "excluded": skipped,
                       "stale": stale}, f, indent=1)
    for g in stale:
        why = "matches no scanned file" if g not in used else "its files hold no hit"
        print("STALE-EXCLUSION %s (%s; a stale row can hide a future leak)" % (sc.safe(g), why))
    for h in hits:
        print("HIT %s layer=%s form=%s ctx=%s" % (h["file"], h["layer"], h["form"], h["ctx"]))
    print("SUMMARY " + " ".join("%s=%s" % kv for kv in summary.items()))
    if scanned == 0:
        raise Blind("no file scanned")
    return 1 if (hits or stale) else 0


def write_pdf(path, objs):
    """objs: list of PDF object bodies (bytes). Writes a minimal valid PDF."""
    out = b"%PDF-1.4\n"
    offs = []
    for i, o in enumerate(objs, 1):
        offs.append(len(out))
        out += b"%d 0 obj\n" % i + o + b"\nendobj\n"
    x = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    out += b"".join(b"%010d 00000 n \n" % o for o in offs)
    out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, x)
    with open(path, "wb") as f:
        f.write(out)


def cmd_fixtures(args, sc):
    """Write one positive control file per form, per byte layer and per
    container into DIR/pos and a golden-FALSE file into DIR/neg. Used by the
    gate as its real-path control needle; the files live only in a temporary
    directory."""
    if len(args) != 1:
        raise Usage("fixtures needs exactly one directory")
    d = args[0]
    u = sc.user
    pos = os.path.join(d, "pos")
    neg = os.path.join(d, "neg")
    os.makedirs(pos)
    os.makedirs(neg)
    # no prefix.txt for a name of PREFIX_MIN characters or fewer: such a name
    # has no truncated prefix; the gate then does not require the form
    p = u[:PREFIX_MIN] if len(u) > PREFIX_MIN else None
    for form, text in positive_texts(u, p).items():
        with open(os.path.join(pos, form + ".txt"), "w", encoding="utf-8") as f:
            f.write(text + "\n")
    for layer, blob in positive_blobs(u).items():
        with open(os.path.join(pos, layer + ".bin"), "wb") as f:
            f.write(blob)
    # the path layer: the name is only in the file name, never in its content
    with open(os.path.join(pos, "home-%s-Projects.txt" % u), "w", encoding="utf-8") as f:
        f.write("no account name in this content\n")
    # the symlink layer: the name only in a link's target text (the link dangles)
    os.symlink("/home/%s/lnk" % u, os.path.join(pos, "link.lnk"))
    with zipfile.ZipFile(os.path.join(pos, "doc.docx"), "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("word/document.xml", "<w:t>/home/%s/a</w:t>" % u)
    data = ("/home/%s/b\n" % u).encode() * 4
    for name, blob in (("log.gz", gzip.compress(data)), ("log.xz", lzma.compress(data)),
                       ("log9.bz2", bz2.compress(data, 9)), ("log1.bz2", bz2.compress(data, 1)),
                       ("log.zst", _zstd.compress(data) if _zstd else b"")):
        with open(os.path.join(pos, name), "wb") as f:
            f.write(blob)
    con = sqlite3.connect(os.path.join(pos, "t.db"))
    con.execute("create table t (v text)")
    con.execute("insert into t values (?)", ("/home/%s/c" % u,))
    con.commit()
    con.close()
    font = b"<< /Type /Font /Subtype /Type1 /BaseFont /Courier >>"
    page = (b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 100] /Contents 4 0 R "
            b"/Resources << /Font << /F1 5 0 R >> >> >>")
    body = ("BT /F1 12 Tf 10 50 Td (/home/%s/pdfpath) Tj ET" % u).encode()
    write_pdf(os.path.join(pos, "doc.pdf"), [
        b"<< /Type /Catalog /Pages 2 0 R >>", b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>", page,
        b"<< /Length %d >>\nstream\n" % len(body) + body + b"\nendstream", font])
    # the name only across two text lines: only the pdftotext-joined layer sees it
    split = ("BT /F1 12 Tf 10 70 Td (/home/%s) Tj 0 -20 Td (%s/joined) Tj ET" % (u[:3], u[3:])).encode()
    write_pdf(os.path.join(pos, "joined.pdf"), [
        b"<< /Type /Catalog /Pages 2 0 R >>", b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>", page,
        b"<< /Length %d >>\nstream\n" % len(split) + split + b"\nendstream", font])
    # the name only inside a Flate stream that no page draws: only the
    # pdf-inflated layer can see it
    hidden = zlib.compress(("<x:path>/home/%s/meta</x:path>" % u).encode(), 9)
    clean = b"BT /F1 12 Tf 10 50 Td (nothing here) Tj ET"
    write_pdf(os.path.join(pos, "meta.pdf"), [
        b"<< /Type /Catalog /Pages 2 0 R >>", b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>", page,
        b"<< /Length %d >>\nstream\n" % len(clean) + clean + b"\nendstream", font,
        b"<< /Length %d /Filter /FlateDecode >>\nstream\n" % len(hidden) + hidden + b"\nendstream"])
    with open(os.path.join(neg, "golden_false.md"), "w", encoding="utf-8") as f:
        f.write("/home/USER/Projects/x -home-USER-P ~USER/x USER@host\n"
                "%s/vasic forge handle; package net.%s.factory; user:%s\n"
                "Accepted publickey for %s from 10.0.0.2 port 22\n"
                "-rw-r--r-- 1 %s %s 10 Dec 1 x\n" % (u, u, u, u, u, u))
    print("FIXTURES pos=%d neg=1" % len(os.listdir(pos)))
    return 0


# a file that starts with one of these is a container, not text: masking it
# would break its internal offsets (a PDF xref) or its checksum (R3-8)
BINARY_MAGICS = (b"%PDF", b"SQLite format 3\x00", b"PK\x03\x04", b"\x1f\x8b", b"\xfd7zXZ\x00",
                 b"BZh", ZSTD_MAGIC) + tuple(m for m, _ in UNOPENABLE)


SQLITE_SIDECARS = ("-wal", "-shm", "-journal")


def write_atomic(p, data, st):
    """Replace the file at p with data: a temporary file in the same directory,
    fsync, the original mode, os.replace, then fsync of the directory. The old
    inode is never written, so other hard links keep their bytes, and a crash
    leaves the old or the new file, never a partial one (R3-1)."""
    d = os.path.dirname(p) or "."
    fd, tmp = tempfile.mkstemp(prefix=".lups.", dir=d)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, stat.S_IMODE(st.st_mode))
        os.replace(tmp, p)
    except BaseException:
        if os.path.lexists(tmp):
            os.unlink(tmp)
        raise
    dfd = os.open(d, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(dfd)
    finally:
        os.close(dfd)


def cmd_mask_files(args, sc):
    root = "."
    excl = None
    files = []
    i = 0
    while i < len(args):
        if args[i] == "--root":
            root = value(args, i); i += 2
        elif args[i] == "--exclusions":
            excl = value(args, i); i += 2
        elif args[i].startswith("--"):
            raise Usage("unknown option " + args[i])
        else:
            files.append(args[i]); i += 1
    globs = load_exclusions(excl)
    total = 0
    for rel in files:
        # one normaliser: ./x and an absolute path inside the root match the
        # same exclusion row as x (R3-3); a parent outside the root is refused
        nr = norm_rel(root, rel)
        if nr is None:
            print("SKIP-OUTSIDE-ROOT " + sc.safe(rel))
            continue
        if excluded(nr, globs):
            print("SKIP-EXCLUDED " + sc.safe(nr))
            continue
        p = os.path.join(root, rel)
        # a symlink's blob is its target text (fix it by hand)
        if os.path.islink(p):  # never write through a link
            print("SKIP-SYMLINK " + sc.safe(nr))
            continue
        # O_NOFOLLOW: a link swapped in after the check above is refused; O_NONBLOCK: a FIFO
        # is opened without waiting for a writer and then skipped by the S_ISREG check (F5)
        fd = os.open(p, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as f:
            st = os.fstat(f.fileno())
            buf = f.read()
        if not stat.S_ISREG(st.st_mode):
            print("SKIP-NOT-REGULAR " + sc.safe(nr))
            continue
        if st.st_uid != os.getuid():
            print("SKIP-NOT-OWNER " + sc.safe(nr))
            continue
        if buf.startswith(BINARY_MAGICS) or b"\0" in buf:
            print("SKIP-BINARY " + sc.safe(nr))
            continue
        try:
            text = buf.decode("utf-8")
        except UnicodeDecodeError:
            print("SKIP-NOT-UTF8 " + sc.safe(nr))
            continue
        new, n = sc.mask_text(text)
        if n:
            write_atomic(p, new.encode("utf-8"), st)
            if st.st_nlink > 1:
                print("NOTE-HARDLINK %d other link(s) keep the old text: %s" % (st.st_nlink - 1, sc.safe(nr)))
            total += n
            print("MASKED %d %s" % (n, sc.safe(nr)))
    print("TOTAL-MASKED %d" % total)
    return 0


def cmd_mask_db(args, sc):
    if not args or args[0].startswith("--"):
        raise Usage("mask-db needs a database path")
    db = args[0]
    skip = set()
    i = 1
    while i < len(args):
        if args[i] == "--skip":
            skip.add(value(args, i)); i += 2
        else:
            raise Usage("unknown option " + args[i])
    # SQLite writes the database file in place: through a symlink, or into an
    # inode that a hardlinked backup (section 9.2 `cp -al`) shares, the backup
    # would be masked too. Refuse both; break the link first (R3-1 class).
    if os.path.islink(db):
        raise Blind("refusing a database path that is a symlink: " + sc.safe(db))
    nl = os.stat(db).st_nlink
    if nl > 1:
        raise Blind("refusing a database with %d hard links (a backup would change too); "
                    "break the link first: copy the database and every sidecar (-wal, -shm, "
                    "-journal) to new files and move them over the originals" % nl)
    # SQLite also writes -wal and -shm in place (and rolls back through a hot -journal):
    # every file it may write is checked, not only the main file (F3, the R3-1 class)
    for suf in SQLITE_SIDECARS:
        sp = db + suf
        if os.path.islink(sp):
            raise Blind("refusing a database whose sidecar %s is a symlink (SQLite would write "
                        "through it); replace it with a copy first" % suf)
        try:
            sn = os.lstat(sp).st_nlink
        except FileNotFoundError:
            continue
        if sn > 1:
            raise Blind("refusing a database whose sidecar %s has %d hard links (a backup would "
                        "change too); copy the database and every sidecar (-wal, -shm, -journal) "
                        "to new files and move them over the originals" % (suf, sn))
    con = sqlite3.connect(db)
    tabs = {r[0] for r in con.execute("select name from sqlite_master where type='table'")}
    if {"items", "item_history"} <= tabs:
        con.close()
        raise Blind("refusing a workable-items database: its history rows are append-only "
                    "and only the engine writes it (use workable-items correct-history-evidence "
                    "or update)")
    # freed pages must hold no old text: SQLite's upstream default is
    # secure_delete=0, so set it and read it back (R3-10)
    con.execute("pragma secure_delete=ON")
    if con.execute("pragma secure_delete").fetchone()[0] != 1:
        con.close()
        raise Blind("pragma secure_delete could not be set; freed pages would keep the old text")
    con.isolation_level = None
    con.execute("BEGIN")
    total = 0
    try:
        for t in sorted(x for x in tabs if not x.startswith("sqlite_")):
            cols = [r[1] for r in con.execute('pragma table_info("%s")' % t.replace('"', '""'))]
            for c in cols:
                if "%s.%s" % (t, c) in skip:
                    continue
                q = 'select rowid, "%s" from "%s"' % (c.replace('"', '""'), t.replace('"', '""'))
                for rid, v in con.execute(q).fetchall():
                    if not isinstance(v, str):
                        continue
                    new, n = sc.mask_text(v)
                    if n:
                        con.execute('update "%s" set "%s"=? where rowid=?' % (
                            t.replace('"', '""'), c.replace('"', '""')), (new, rid))
                        total += n
                        print("MASKED %d %s rowid=%s" % (n, sc.safe("%s.%s" % (t, c)), rid))
        con.execute("COMMIT")
    except Exception:
        con.execute("ROLLBACK")
        raise
    finally:
        con.close()
    print("TOTAL-MASKED %d" % total)
    return 0


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 64 if not argv else 0
    cmd, rest = argv[0], argv[1:]
    safe = str
    try:
        sc = Scanner(resolve_user())
        safe = sc.safe
        bad = selftest(sc)
        if bad:
            for b in bad:
                print("NEEDLE-FAIL " + b, file=sys.stderr)
            raise Blind("control needles misbehaved")
        print("NEEDLES PASS forms=%d (positive per form and layer, negative fake-name, "
              "golden-FALSE)" % len(FORM_NAMES))
        if cmd == "selftest":
            return 0
        if cmd == "scan":
            return cmd_scan(rest, sc)
        if cmd == "fixtures":
            return cmd_fixtures(rest, sc)
        if cmd == "mask-files":
            return cmd_mask_files(rest, sc)
        if cmd == "mask-db":
            return cmd_mask_db(rest, sc)
        raise Usage("unknown command " + cmd)
    except Usage as u:
        print("USAGE " + safe(str(u)) + " (see --help)", file=sys.stderr)
        return 64
    except Blind as b:
        print("BLIND " + safe(str(b)), file=sys.stderr)
        return 2
    except Exception as ex:  # an unexpected error is never a verdict
        print("BLIND unexpected %s" % type(ex).__name__, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
