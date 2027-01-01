#!/usr/bin/env python3
"""pdf_link_targets.py -- list the link targets (/URI actions) a PDF carries.

Usage:   python3 -I pdf_link_targets.py [--scheme S] FILE.pdf [FILE.pdf ...]
Output:  one line per target: "<file>\t<target>"; with --scheme only targets of that scheme (case-insensitive;
         leading white space and tab/CR/LF inside the scheme are ignored, as a viewer ignores them).
Exit:    0 ok (even when nothing is listed), 2 a file is unreadable or is not a PDF we can read to the end.
Blind:   a PDF is refused (exit 2, never "no targets") unless ALL of these hold:
           - a %PDF- header, a `startxref` and a `%%EOF` in its tail;
           - no /Encrypt entry;
           - at least one page object (`/Type /Page`, raw or inside a decoded stream);
           - every stream is readable: its keyword is `stream` + LF or CRLF (the count of `>> stream` keywords
             equals the count of streams found), it ends with `endstream`, and its filter is absent, or exactly ONE
             /FlateDecode that decodes completely (no truncation, good Adler-32), or an image filter
             (DCT/JPX/CCITT/JBIG2) on a `/Subtype /Image` stream.  Any other filter or filter chain
             (ASCIIHex, ASCII85, RunLength, LZW, a chain, an indirect /Filter) is refused, never skipped;
           - no action the reader cannot follow: /Launch, /GoToR, /JavaScript, /JS, /XFA, /Base, or an indirect
             `/URI n n R`; #xx name escapes are decoded first, so `/Laun#63h` counts too, and a /URI that only
             exists after decoding a name escape is refused.
         Action words inside a string literal (a URL that contains "/Launch") are not actions and are not refused.
         A truncated, header-only or encrypted file therefore never reads as "no file: link".

Standard library only (zlib + re): a PDF written by WeasyPrint keeps its annotation dictionaries inside
compressed object streams, so a plain byte search of the file finds NOTHING (measured 2026-12-31 on
README.pdf: raw search 0, decompressed streams 425).  The same scan reads uncompressed bodies too.
Both string forms of a URI are decoded: literal "(...)" and hex "<...>".
Limits (stated, not hidden): no cross-reference walk (an object no xref entry reaches is still read), no
Object Streams inside incremental updates that are not in the file tail, no decoding of predictors.
"""
import re
import sys
import zlib

_LIT = re.compile(rb"/URI\s*\(((?:\\.|[^\\)])*)\)", re.S)
_HEX = re.compile(rb"/URI\s*<([0-9A-Fa-f\s]*)>")
_PAGE = re.compile(rb"/Type\s*/Page\b")
_KEYWORD = re.compile(rb">>\s*stream(?![A-Za-z0-9])")
_STREAM = re.compile(rb">>\s*stream(?:\r\n|\n)(.*?)endstream", re.S)
_STR = re.compile(rb"\((?:\\.|[^\\)])*\)|<[0-9A-Fa-f\s]*>", re.S)
_NAME = re.compile(rb"/[^\x00\t\n\f\r /<>\[\]()%{}]+")
_DANGER = re.compile(rb"/(?:Launch|GoToR|JavaScript|JS|XFA|Base)(?![A-Za-z0-9_])")
_URI_REF = re.compile(rb"/URI\s+\d+\s+\d+\s+R\b")
_FILTER = re.compile(rb"/Filter\s*(\[[^\]]*\]|/[^\x00\t\n\f\r /<>\[\]()%{}]+)")
_IMG_FILTERS = {"DCTDecode", "JPXDecode", "CCITTFaxDecode", "JBIG2Decode"}
_SCHEME_SKIP = " \t\r\n\f\x00"


class Blind(ValueError):
    pass


def _name_dec(m):
    return re.sub(rb"#([0-9A-Fa-f]{2})", lambda h: bytes([int(h.group(1), 16)]), m.group(0))


def _norm(blob):
    """Decode #xx escapes inside names (only used to look for keywords, never to extract a target)."""
    return _NAME.sub(_name_dec, blob)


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


def _check_blob(blob):
    """Refuse a blob holding an action the reader cannot follow, or a /URI hidden by a name escape."""
    norm = _norm(blob)
    bare = _STR.sub(b"", norm)
    m = _DANGER.search(bare)
    if m:
        raise Blind("unreadable: action the reader cannot follow (" + m.group(0).decode("latin-1") + ")")
    if _URI_REF.search(bare):
        raise Blind("unreadable: indirect /URI (n n R) target")
    if len(list(_targets(norm))) != len(list(_targets(blob))):
        raise Blind("unreadable: a /URI hidden by a #xx name escape")


def _decode(data, m):
    """The decoded bytes of one stream match, or None for a stream that is plain; Blind on anything else."""
    start = data.rfind(b"obj", 0, m.start())
    hdr = _norm(data[start if start >= 0 else 0:m.start() + 2])
    fm = _FILTER.search(hdr)
    if fm is None:
        if b"/Filter" in hdr:
            raise Blind("unreadable: stream /Filter is not a direct name or array")
        return None
    names = [x.decode("latin-1") for x in re.findall(rb"/([^\x00\t\n\f\r /<>\[\]()%{}]+)", fm.group(1))]
    if names == ["FlateDecode"]:
        d = zlib.decompressobj()
        try:
            out = d.decompress(m.group(1))
        except zlib.error as e:
            raise Blind(f"unreadable: a FlateDecode stream does not decode ({e})")
        if not d.eof or d.unused_data.strip(b"\r\n \t\x00"):
            raise Blind("unreadable: a FlateDecode stream is truncated or has trailing bytes")
        return out
    if names and set(names) <= _IMG_FILTERS and re.search(rb"/Subtype\s*/Image\b", hdr):
        return None
    raise Blind("unreadable: unsupported stream filter (" + "+".join(names) + "); only one FlateDecode is read")


def targets(path):
    data = open(path, "rb").read()
    if not data.startswith(b"%PDF-"):
        raise Blind("not a PDF (no %PDF- header)")
    tail = data[-1024:]
    if b"startxref" not in data[-2048:] or b"%%EOF" not in tail:
        raise Blind("unreadable: no startxref / %%EOF in the tail (truncated or header-only)")
    if re.search(rb"/Encrypt\b", data):
        raise Blind("unreadable: encrypted PDF (/Encrypt), streams cannot be decoded")
    _check_blob(data)
    found = list(_targets(data))
    pages = len(_PAGE.findall(data))
    streams = list(_STREAM.finditer(data))
    if len(_KEYWORD.findall(data)) != len(streams):
        raise Blind("unreadable: a `stream` keyword is not followed by LF/CRLF or has no `endstream`")
    for m in streams:
        blob = _decode(data, m)
        if blob is None:
            continue
        _check_blob(blob)
        found.extend(_targets(blob))
        pages += len(_PAGE.findall(blob))
    if pages == 0:
        raise Blind("unreadable: no page object found (raw or in a decoded stream)")
    return found


def main(argv):
    scheme = None
    if argv and argv[0] == "--scheme":
        if len(argv) < 2:
            print(__doc__, file=sys.stderr)
            return 2
        scheme, argv = argv[1].lower(), argv[2:]
    if not argv:
        print(__doc__, file=sys.stderr)
        return 2
    rc = 0
    for p in argv:
        try:
            ts = targets(p)
        except (OSError, ValueError) as e:  # Blind is a ValueError
            print(f"pdf_link_targets: {p}: {e}", file=sys.stderr)
            rc = 2
            continue
        for t in ts:
            if scheme is None or re.sub(r"[\t\r\n]", "", t.lstrip(_SCHEME_SKIP)).lower().startswith(scheme + ":"):
                print(f"{p}\t{t}")
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
