#!/usr/bin/env python3
"""html_first_h1.py — the identity of an exported HTML twin: its first non-title <h1>, read by a real HTML5 parser.

Part of CM-EXPORTED-DOC-VISUALLY-VALIDATED (§11.4.168). Replaces every shell/awk emulation of HTML parsing (round 5, G6V2-E).

Definition (DN-6). The identity is the text of the FIRST `h1` element that is not inside a `template` element and has no `title`
class token, in the tree tinyhtml5 builds with scripting OFF (the parser weasyprint renders the PDF twin with, called the same way:
namespace_html_elements=False). CSS and rendering are NOT considered. Honest boundary, measured 2026-12-20 with tinyhtml5 2.0.0 / 2.1.0:
a `hidden`, `display:none` or closed-`<details>` h1 counts here but is not rendered; `<noscript>` content counts (scripting off, as
weasyprint renders it), unlike a browser with scripting on; inside `<select>` tinyhtml5 drops the h1 where Blink keeps it. Each of these
is a row of the oracle with its tree answer.

Text: element text and the tails of children, string-tag elements only (a comment's own text is never text, its tail is); `template`
subtrees are pruned; whitespace (ASCII only) collapsed to single spaces; entities are decoded by the parser, so the gate does NOT decode
again. Case is NOT folded here: the gate folds ASCII case identically on both sides.

Class tokens: the FIRST `class` attribute wins (the parser drops duplicates), split on ASCII whitespace only (space TAB LF FF CR; U+00A0
is not a separator), ASCII-lower-cased; a token `title` marks the exporter's title block, which is never identity.

Encoding: tinyhtml5.parse is given default_encoding="utf-8" (a BOM and a <meta charset> still win; DN-1). The encoding used and how it
was chosen (bom / meta / default) go to stderr as `html_first_h1: file=… encoding=… source=…`.

Both walks (the h1 search and the text collection) are ITERATIVE with an explicit stack, so a deeply nested valid document cannot raise
RecursionError (DN-5).

usage:
  html_first_h1.py FILE         print the identity on ONE line; exit 0
  html_first_h1.py --selfcheck  parse built-in golden strings; exit 0 only if every answer is right (once per gate run)
  html_first_h1.py --version    print `tinyhtml5 <version> <module path>` and the interpreter path; exit 0
Exit codes: 0 identity printed · 3 the document has no non-title h1 (the gate reports H1-ABSENT) · 2 anything else (unreadable file, file
above the byte cap, library missing or below the floor, parser raised, output not valid UTF-8 or not one line): never a pass.
Environment (DATA): CMXDVV_HTML_MAX_BYTES (default 8388608; above Constitution.html's 2.66 MB), CMXDVV_TINYHTML5_MIN (default 2.0.0).
Dependencies: python >= 3.8 and tinyhtml5 (the parser weasyprint itself uses). Run with `python3 -I`.
"""
import os
import sys

ASCII_WS = "\t\n\f\r "
ASCII_WS_TABLE = {ord(c): " " for c in ASCII_WS}
DEFAULT_MAX_BYTES = 8388608
DEFAULT_MIN_VERSION = "2.0.0"


def fail(msg):
    sys.stderr.write("html_first_h1: %s\n" % msg)
    sys.exit(2)


def version_tuple(v):
    out = []
    for p in v.split("."):
        digits = ""
        for ch in p:
            if ch.isdigit():
                digits += ch
            else:
                break
        out.append(int(digits or 0))
    return tuple(out)


def load_parser():
    try:
        import tinyhtml5
    except Exception as e:  # ImportError, or a broken install
        fail("cannot import tinyhtml5 (%s: %s)" % (type(e).__name__, e))
    ver = getattr(tinyhtml5, "__version__", None)
    if not ver:
        try:
            from importlib.metadata import version
            ver = version("tinyhtml5")
        except Exception:
            ver = None
    if not ver:
        fail("tinyhtml5 version unknown, so the floor cannot be checked")
    floor = os.environ.get("CMXDVV_TINYHTML5_MIN", DEFAULT_MIN_VERSION)
    if version_tuple(ver) < version_tuple(floor):
        fail("tinyhtml5 %s is below the floor %s" % (ver, floor))
    return tinyhtml5, ver


def parse_bytes(tinyhtml5, data):
    """-> (root element, encoding name, source). Called like weasyprint calls it (no HTML namespace), scripting off."""
    from tinyhtml5.parser import HTMLParser  # the class weasyprint's own `tinyhtml5.parse` builds
    parser = HTMLParser(namespace_html_elements=False)
    root = parser.parse(data, default_encoding="utf-8")
    enc = parser.encoding or "?"
    if data[:3] == b"\xef\xbb\xbf" or data[:2] in (b"\xff\xfe", b"\xfe\xff"):
        source = "bom"
    else:
        try:
            certain = parser.tokenizer.stream.encoding[1] == "certain"
        except Exception:
            certain = False
        source = "meta" if certain else "default"
    return root, enc, source


def is_title(el):
    cls = el.get("class")
    if cls is None:
        return False
    toks = [t.lower() for t in cls.translate(ASCII_WS_TABLE).split(" ") if t]
    return "title" in toks


def first_h1(root):
    """iterative pre-order walk in document order; the subtree of every `template` is pruned"""
    stack = [root]
    while stack:
        el = stack.pop()
        if not isinstance(el.tag, str):
            continue
        if el.tag == "template":
            continue
        if el.tag == "h1" and not is_title(el):
            return el
        stack.extend(reversed(list(el)))
    return None


def text_of(h1):
    """iterative text collection: element text, then each child's subtree and its tail; comments/PIs contribute only their tail"""
    parts = []
    stack = [("n", h1)]
    while stack:
        kind, x = stack.pop()
        if kind == "t":
            parts.append(x)
            continue
        if not isinstance(x.tag, str) or x.tag == "template":
            continue
        kids = list(x)
        for c in reversed(kids):
            if c.tail:
                stack.append(("t", c.tail))
            stack.append(("n", c))
        if x.text:
            stack.append(("t", x.text))
    return "".join(parts)


def collapse(s):
    return " ".join(p for p in s.translate(ASCII_WS_TABLE).split(" ") if p)


def identity(tinyhtml5, data):
    root, enc, source = parse_bytes(tinyhtml5, data)
    el = first_h1(root)
    if el is None:
        return None, enc, source
    return collapse(text_of(el)), enc, source


GOLDEN = [
    (b"<!--><h1>Beta</h1><!-- y --><h1>Alpha</h1>", "Beta"),                                              # abrupt comment
    (b"<style>/* <!-- */</style><h1>Beta</h1><style>/* --> */</style><h1>Alpha</h1>", "Beta"),             # RAWTEXT
    (b"<template><h1>X</h1></template><h1>Real</h1>", "Real"),                                              # template pruned
    (b'<h1 class="title">t</h1><h1>Own</h1>', "Own"),                                                       # title block skipped
    (b"<h1>A<!-- x -->B</h1>", "AB"),                                                                       # comment text is not text
    ("<html><body><h1>\u0417\u0430\u0433\u043e\u043b\u043e\u0432\u043e\u043a</h1>".encode("utf-8"), "\u0417\u0430\u0433\u043e\u043b\u043e\u0432\u043e\u043a"),  # no meta: UTF-8
]


def selfcheck(tinyhtml5):
    for data, want in GOLDEN:
        got = identity(tinyhtml5, data)[0]
        if got != want:
            fail("self-check differs: %r gave %r, expected %r" % (data[:40], got, want))


def main(argv):
    if len(argv) == 2 and argv[1] == "--version":
        tinyhtml5, ver = load_parser()
        sys.stdout.write("tinyhtml5 %s %s\ninterpreter %s\n" % (ver, getattr(tinyhtml5, "__file__", "?"), sys.executable))
        return 0
    if len(argv) == 2 and argv[1] == "--selfcheck":
        tinyhtml5, ver = load_parser()
        selfcheck(tinyhtml5)
        sys.stdout.write("selfcheck ok (%d golden strings, tinyhtml5 %s)\n" % (len(GOLDEN), ver))
        return 0
    if len(argv) != 2 or argv[1].startswith("--"):
        fail("usage: html_first_h1.py FILE | --selfcheck | --version")
    path = argv[1]
    try:
        cap = int(os.environ.get("CMXDVV_HTML_MAX_BYTES", DEFAULT_MAX_BYTES))
    except ValueError:
        fail("CMXDVV_HTML_MAX_BYTES is not an integer")
    if cap <= 0:
        fail("CMXDVV_HTML_MAX_BYTES must be positive")
    try:
        with open(path, "rb") as f:
            data = f.read(cap + 1)
    except OSError as e:
        fail("cannot read %s (%s)" % (path, e.strerror))
    if len(data) > cap:
        fail("%s is larger than the byte cap %d (CMXDVV_HTML_MAX_BYTES), so it was not parsed" % (path, cap))
    tinyhtml5, _ = load_parser()
    try:
        ident, enc, source = identity(tinyhtml5, data)
    except Exception as e:
        fail("the parser raised %s: %s" % (type(e).__name__, e))
    sys.stderr.write("html_first_h1: file=%s encoding=%s source=%s\n" % (path.replace("\n", "\\n"), enc, source))
    if ident is None:
        return 3
    if "\x00" in ident or "\n" in ident:
        fail("the identity is not one clean line")
    try:
        out = (ident + "\n").encode("utf-8")
    except UnicodeEncodeError:
        fail("the identity is not valid UTF-8")
    sys.stdout.buffer.write(out)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
