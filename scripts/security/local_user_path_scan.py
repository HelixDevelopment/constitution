#!/usr/bin/env python3
"""local_user_path_scan.py - the ONE definition of local-user path forms.

Purpose
    Finds, and optionally masks, the local operator account name where it
    appears inside a PATH-SHAPED string in tracked content (section 11.4.10,
    section 11.4.303, item CON-584). The same FORMS table drives both the
    masking pass (`mask-files`, `mask-db`) and the regression gate
    (scripts/gates/cm_no_local_user_paths.sh), so the two can never disagree
    about what a leak is (section 11.4.276(C) class-wide closure).

Forms (each one is a member of the class; the self-test needles every one)
    exact        home/<user>            (also /home/<user>, home/<user>/...)
    prefix       home/<first k chars>   (k >= 5; a truncated account on another
                                         host, e.g. a shorter login)
    encoded      -home-<user>-          (per-project directory encoding)
    run_media    media/<user>           (/run/media/<user>, /media/<user>)
    enc_run_media -run-media-<user>-
    macos        Users/<user>
    json_escaped \\/home\\/<user>
    url_encoded  %2Fhome%2F<user>
    tilde        ~<user>
    user_at      <user>@                (ssh login, user@host)
    utf16        any form above, stored as UTF-16LE text
    Bare mentions that are not path-shaped (a public forge handle such as
    <handle>/<repo>, a Java package segment, an OS-user field such as
    `user:<name>`, a waiver authoriser name) are OUT of scope by design; they
    are not local paths (see docs/security/local_path_mask_exclusions.md).

The account name
    Read at run time from HELIX_LOCAL_USER (a test seam) or from the OS
    (getpass.getuser()). It is NEVER printed: every context line replaces it
    with <USER>. A name shorter than 3 characters, or one equal to the mask
    placeholder, cannot be scanned honestly and yields BLIND (exit 2).

Usage
    local_user_path_scan.py selftest
    local_user_path_scan.py scan --root R [--exclusions TSV] [--json OUT]
                                 [--files-from F | FILE...]
    local_user_path_scan.py fixtures DIR      (control files for the gate)
    local_user_path_scan.py mask-files --root R [--exclusions TSV] FILE...
    local_user_path_scan.py mask-db DB [--skip TABLE.COLUMN ...]

Exit codes
    0 PASS (no hit outside the exclusions; self-test needles all behaved)
    1 FAIL (at least one hit outside the exclusions)
    2 BLIND (account name unresolvable, a control needle misbehaved, a
            required extractor such as pdftotext is missing for a PDF, or an
            unreadable file) - never a pass
    64 usage error

Side effects
    scan and selftest are read-only. mask-files rewrites the named text files
    in place; mask-db rewrites text cells of the named SQLite database in one
    transaction. Neither touches a path listed in the exclusions file.

Dependencies
    python3 (stdlib); pdftotext (poppler) only when a PDF is scanned.
"""
import bz2
import fnmatch
import getpass
import gzip
import io
import json
import lzma
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import zipfile
import zlib

PLACEHOLDER = "USER"
PREFIX_MIN = 5
WORDCH = "A-Za-z0-9_"

# (form name, regex template). {N} = the needle alternation (full name, and for
# path forms its truncated prefixes). Group "u" is the part that masking
# replaces with the placeholder. Ordered: the most specific forms first so a
# hit is classified once.
FORMS = [
    ("json_escaped", r"\\/home\\/(?P<u>{N})(?![" + WORDCH + r"])"),
    ("url_encoded", r"%2[Ff]home%2[Ff](?P<u>{N})(?![" + WORDCH + r"])"),
    ("enc_run_media", r"-run-media-(?P<u>{N})(?![" + WORDCH + r"])"),
    ("encoded", r"-home-(?P<u>{N})(?![" + WORDCH + r"])"),
    ("run_media", r"(?<![" + WORDCH + r"])media/(?P<u>{N})(?![" + WORDCH + r"])"),
    ("macos", r"(?<![" + WORDCH + r"])Users/(?P<u>{N})(?![" + WORDCH + r"])"),
    ("exact", r"(?<![" + WORDCH + r"])home/(?P<u>{F})(?![" + WORDCH + r"])"),
    ("prefix", r"(?<![" + WORDCH + r"])home/(?P<u>{P})(?![" + WORDCH + r"])"),
    ("tilde", r"~(?P<u>{F})(?![" + WORDCH + r"])"),
    ("user_at", r"(?<![" + WORDCH + r".@-])(?P<u>{F})@"),
]
FORM_NAMES = [f[0] for f in FORMS] + ["utf16"]


class Blind(Exception):
    pass


def resolve_user():
    u = os.environ.get("HELIX_LOCAL_USER") or ""
    if not u:
        try:
            u = getpass.getuser()
        except Exception:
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
        rx = tmpl.replace("{N}", both).replace("{F}", full).replace("{P}", pre)
        out.append((name, re.compile(rx, re.I)))
    return out


class Scanner:
    def __init__(self, user):
        self.user = user
        self.forms = compile_forms(user)
        self.u16 = user.lower().encode("utf-16-le")
        self.mask_rx = re.compile(re.escape(user), re.I)

    # ---- text layer -------------------------------------------------------
    def hits_text(self, text):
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

    def masked_ctx(self, text, s, e):
        # the hit span itself (full name or a truncated prefix) is replaced,
        # then any other full-name occurrence in the window: nothing of the
        # account name is ever printed.
        a = max(0, s - 30)
        c = text[a:s] + "<USER>" + text[e:min(len(text), e + 30)]
        c = self.mask_text(c)[0]
        return self.mask_rx.sub("<USER>", c).replace("\n", "\\n")

    def mask_text(self, text):
        spans = sorted(((s, e) for _, s, e in self.hits_text(text)), reverse=True)
        for s, e in spans:
            text = text[:s] + PLACEHOLDER + text[e:]
        return text, len(spans)

    # ---- byte layers ------------------------------------------------------
    def scan_bytes(self, label, buf, report, path=None):
        text = buf.decode("utf-8", "replace")
        for name, s, e in self.hits_text(text):
            report(label, "raw", name, self.masked_ctx(text, s, e))
        low = buf.lower()
        if self.u16 in low:
            for off in (0, 1):
                t16 = buf[off:].decode("utf-16-le", "ignore")
                for name, s, e in self.hits_text(t16):
                    report(label, "utf16", "utf16:" + name, "<utf16 hit>")
        self.containers(label, buf, report, path)

    def containers(self, label, buf, report, path):
        if buf[:4] == b"PK\x03\x04":
            try:
                with zipfile.ZipFile(io.BytesIO(buf)) as z:
                    for n in z.namelist():
                        self.scan_bytes(label + "!" + n, z.read(n), report)
            except Exception as ex:
                raise Blind("zip unreadable: %s (%s)" % (label, type(ex).__name__))
        for magic, fn in ((b"\x1f\x8b", gzip.decompress), (b"\xfd7zXZ\x00", lzma.decompress),
                          (b"BZh9", bz2.decompress)):
            if buf.startswith(magic):
                try:
                    self.scan_bytes(label + "!decompressed", fn(buf), report)
                except Exception as ex:
                    raise Blind("archive unreadable: %s (%s)" % (label, type(ex).__name__))
        if buf.startswith(b"SQLite format 3\x00"):
            self.scan_sqlite(label, buf, path, report)
        if buf.startswith(b"%PDF"):
            self.scan_pdf(label, buf, path, report)

    def scan_pdf(self, label, buf, path, report):
        exe = shutil.which("pdftotext")
        if not exe:
            raise Blind("pdftotext missing; cannot read the text layer of " + label)
        with tempfile.NamedTemporaryFile(suffix=".pdf") as tf:
            tf.write(buf)
            tf.flush()
            r = subprocess.run([exe, "-q", tf.name, "-"], capture_output=True, timeout=300)
        if r.returncode != 0:
            raise Blind("pdftotext failed on " + label)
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
                        rows = con.execute('select NULL, "%s" from "%s"' % (c, t)).fetchall()
                    for rid, v in rows:
                        if v is None:
                            continue
                        s = v.decode("utf-8", "replace") if isinstance(v, bytes) else str(v)
                        for name, a, b in self.hits_text(s):
                            report("%s!%s.%s#%s" % (label, t, c, rid), "sqlite", name,
                                   self.masked_ctx(s, a, b))
            con.close()
        except sqlite3.DatabaseError as ex:
            raise Blind("sqlite unreadable: %s (%s)" % (label, type(ex).__name__))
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


def excluded(rel, globs):
    return any(fnmatch.fnmatchcase(rel, g) for g in globs)


# ---- self-test (control needles) -------------------------------------------
def selftest(sc):
    u = sc.user
    p = u[:PREFIX_MIN] if len(u) > PREFIX_MIN else None
    positives = {
        "exact": "see /home/%s/Projects/x" % u,
        "encoded": "dir -home-%s-Projects-c/01" % u,
        "run_media": "mount /run/media/%s/DISK" % u,
        "enc_run_media": "x -run-media-%s-DISK-y" % u,
        "macos": "path /Users/%s/Library" % u,
        "json_escaped": '{"p":"\\/home\\/%s\\/a"}' % u,
        "url_encoded": "file=%%2Fhome%%2F%s%%2Fa" % u,
        "tilde": "cd ~%s/work" % u,
        "user_at": "ssh %s@host.example" % u,
    }
    if p:
        positives["prefix"] = "on that host /home/%s/Factory/x" % p
    bad = []
    for form, text in positives.items():
        names = [h[0] for h in sc.hits_text(text)]
        if form not in names:
            bad.append("positive needle missed form " + form)
        masked, n = sc.mask_text(text)
        if n < 1 or sc.hits_text(masked):
            bad.append("mask did not clear form " + form)
    u16 = ("x /home/%s/y" % u).encode("utf-16-le")
    got = []
    sc.scan_bytes("selftest.bin", u16, lambda *a: got.append(a))
    if not any(g[1] == "utf16" for g in got):
        bad.append("positive needle missed form utf16")
    # negative needle: the same text with a fabricated account name
    fake = Scanner("zqxnobodyq" if u.lower() != "zqxnobodyq" else "qzynobodyr")
    for form, text in positives.items():
        if fake.hits_text(text):
            bad.append("negative needle fired on form " + form)
    # golden-FALSE: the mask placeholder and non-path mentions never fire
    golden_false = [
        "/home/USER/Projects/x", "-home-USER-Projects", "~USER/x", "USER@host",
        "%s/vasic is a forge handle" % u, "package net.%s.factory" % u,
        "user:%s, kernel" % u, "/home/%sx/y" % u, "/homeless/%s" % u,
    ]
    for t in golden_false:
        if sc.hits_text(t):
            bad.append("golden-FALSE text fired")
    return bad


# ---- commands --------------------------------------------------------------
def cmd_scan(args, sc):
    root = "."
    excl = None
    jout = None
    files = []
    ff = None
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--root":
            root = args[i + 1]; i += 2
        elif a == "--exclusions":
            excl = args[i + 1]; i += 2
        elif a == "--json":
            jout = args[i + 1]; i += 2
        elif a == "--files-from":
            ff = args[i + 1]; i += 2
        else:
            files.append(a); i += 1
    if ff:
        with open(ff, encoding="utf-8") as f:
            files += [l.rstrip("\n") for l in f if l.strip()]
    globs = load_exclusions(excl)
    used = set()
    hits = []
    skipped = []
    scanned = 0
    for rel in files:
        for g in globs:
            if fnmatch.fnmatchcase(rel, g):
                used.add(g)
        p = os.path.join(root, rel)
        if os.path.islink(p) or not os.path.isfile(p):
            continue
        with open(p, "rb") as f:
            buf = f.read()
        scanned += 1
        if excluded(rel, globs):
            n0 = []
            sc.scan_bytes(rel, buf, lambda *a: n0.append(a), p)
            if n0:
                skipped.append({"file": rel, "hits": len(n0)})
            continue
        sc.scan_bytes(rel, buf, lambda lab, lay, form, ctx: hits.append(
            {"file": lab, "layer": lay, "form": form, "ctx": ctx}), p)
    summary = {"files_scanned": scanned, "hits": len(hits),
               "files_with_hits": len({h["file"].split("!")[0] for h in hits}),
               "excluded_files_with_hits": len(skipped),
               "excluded_hits": sum(s["hits"] for s in skipped)}
    if jout:
        with open(jout, "w", encoding="utf-8") as f:
            json.dump({"summary": summary, "hits": hits, "excluded": skipped}, f, indent=1)
    stale = [g for g in globs if g not in used]
    for g in stale:
        print("STALE-EXCLUSION %s (matches no scanned file; a stale row can hide a future leak)" % g)
    for h in hits:
        print("HIT %s layer=%s form=%s ctx=%s" % (h["file"], h["layer"], h["form"], h["ctx"]))
    print("SUMMARY " + " ".join("%s=%s" % kv for kv in summary.items()))
    if scanned == 0:
        raise Blind("no file scanned")
    return 1 if (hits or stale) else 0


def cmd_fixtures(args, sc):
    """Write one positive control file per form (and per container) into
    DIR/pos and a golden-FALSE file into DIR/neg. Used by the gate as its
    real-path control needle; the files live only in a temporary directory."""
    if len(args) != 1:
        return 64
    d = args[0]
    u = sc.user
    pos = os.path.join(d, "pos")
    neg = os.path.join(d, "neg")
    os.makedirs(pos)
    os.makedirs(neg)
    p5 = u[:PREFIX_MIN]
    texts = {
        "exact.md": "see /home/%s/Projects/x\n" % u,
        "prefix.md": "on that host /home/%s/Factory\n" % p5,
        "encoded.txt": "dir -home-%s-Projects-c\n" % u,
        "run_media.txt": "mount /run/media/%s/DISK\n" % u,
        "enc_run_media.tsv": "a\t-run-media-%s-DISK\n" % u,
        "macos.md": "/Users/%s/Library\n" % u,
        "json_escaped.json": '{"p":"\\/home\\/%s\\/a"}\n' % u,
        "url_encoded.txt": "f=%%2Fhome%%2F%s%%2Fa\n" % u,
        "tilde.sh": "# cd ~%s/work\n" % u,
        "user_at.txt": "ssh %s@host.example\n" % u,
    }
    for n, t in texts.items():
        with open(os.path.join(pos, n), "w", encoding="utf-8") as f:
            f.write(t)
    with open(os.path.join(pos, "utf16.bin"), "wb") as f:
        f.write(("x /home/%s/y" % u).encode("utf-16-le"))
    with zipfile.ZipFile(os.path.join(pos, "doc.docx"), "w") as z:
        z.writestr("word/document.xml", "<w:t>/home/%s/a</w:t>" % u)
    with open(os.path.join(pos, "log.gz"), "wb") as f:
        f.write(gzip.compress(("/home/%s/b\n" % u).encode()))
    con = sqlite3.connect(os.path.join(pos, "t.db"))
    con.execute("create table t (v text)")
    con.execute("insert into t values (?)", ("/home/%s/c" % u,))
    con.commit()
    con.close()
    body = "BT /F1 12 Tf 10 50 Td (/home/%s/pdfpath) Tj ET" % u
    objs = ["<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 100] /Contents 4 0 R "
            "/Resources << /Font << /F1 5 0 R >> >> >>",
            "<< /Length %d >>\nstream\n%s\nendstream" % (len(body), body),
            "<< /Type /Font /Subtype /Type1 /BaseFont /Courier >>"]
    out = "%PDF-1.4\n"
    offs = []
    for i, o in enumerate(objs, 1):
        offs.append(len(out))
        out += "%d 0 obj\n%s\nendobj\n" % (i, o)
    x = len(out)
    out += "xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    out += "".join("%010d 00000 n \n" % o for o in offs)
    out += "trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, x)
    with open(os.path.join(pos, "doc.pdf"), "w", encoding="latin-1") as f:
        f.write(out)
    with open(os.path.join(neg, "golden_false.md"), "w", encoding="utf-8") as f:
        f.write("/home/USER/Projects/x -home-USER-P ~USER/x USER@host\n"
                "%s/vasic forge handle; package net.%s.factory; user:%s\n" % (u, u, u))
    print("FIXTURES pos=%d neg=1" % len(os.listdir(pos)))
    return 0


def cmd_mask_files(args, sc):
    root = "."
    excl = None
    files = []
    i = 0
    while i < len(args):
        if args[i] == "--root":
            root = args[i + 1]; i += 2
        elif args[i] == "--exclusions":
            excl = args[i + 1]; i += 2
        else:
            files.append(args[i]); i += 1
    globs = load_exclusions(excl)
    total = 0
    for rel in files:
        if excluded(rel, globs):
            print("SKIP-EXCLUDED " + rel)
            continue
        p = os.path.join(root, rel)
        with open(p, "rb") as f:
            buf = f.read()
        try:
            text = buf.decode("utf-8")
        except UnicodeDecodeError:
            print("SKIP-NOT-UTF8 " + rel)
            continue
        new, n = sc.mask_text(text)
        if n:
            with open(p, "wb") as f:
                f.write(new.encode("utf-8"))
            total += n
            print("MASKED %d %s" % (n, rel))
    print("TOTAL-MASKED %d" % total)
    return 0


def cmd_mask_db(args, sc):
    if not args:
        return 64
    db = args[0]
    skip = set()
    i = 1
    while i < len(args):
        if args[i] == "--skip":
            skip.add(args[i + 1]); i += 2
        else:
            return 64
    con = sqlite3.connect(db)
    con.isolation_level = None
    con.execute("BEGIN")
    total = 0
    try:
        tabs = [r[0] for r in con.execute(
            "select name from sqlite_master where type='table' and name not like 'sqlite_%'")]
        for t in tabs:
            cols = [r[1] for r in con.execute('pragma table_info("%s")' % t)]
            for c in cols:
                if "%s.%s" % (t, c) in skip:
                    continue
                for rid, v in con.execute('select rowid, "%s" from "%s"' % (c, t)).fetchall():
                    if not isinstance(v, str):
                        continue
                    new, n = sc.mask_text(v)
                    if n:
                        con.execute('update "%s" set "%s"=? where rowid=?' % (t, c), (new, rid))
                        total += n
                        print("MASKED %d %s.%s rowid=%s" % (n, t, c, rid))
        con.execute("COMMIT")
    except Exception:
        con.execute("ROLLBACK")
        raise
    finally:
        con.close()
    print("TOTAL-MASKED %d" % total)
    return 0


def main(argv):
    if not argv:
        print(__doc__)
        return 64
    cmd, rest = argv[0], argv[1:]
    try:
        sc = Scanner(resolve_user())
        bad = selftest(sc)
        if bad:
            for b in bad:
                print("NEEDLE-FAIL " + b, file=sys.stderr)
            raise Blind("control needles misbehaved")
        print("NEEDLES PASS forms=%d (positive per form, negative fake-name, golden-FALSE)"
              % len(FORM_NAMES))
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
        print("usage: see --help", file=sys.stderr)
        return 64
    except Blind as b:
        print("BLIND " + str(b), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
