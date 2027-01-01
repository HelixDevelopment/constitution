#!/usr/bin/env python3
"""rebase_pdf_links.py -- make the relative <a href> links of an HTML document safe to print into a PDF.

Usage:   python3 -I rebase_pdf_links.py --dir REL_DIR [--base URL] [--root GIT_ROOT] IN.html > OUT.html
  --dir   repository-relative directory of the SOURCE document ("" or "." for the repository root)
  --base  URL prefix that repository-relative paths map to, e.g. https://github.com/ORG/REPO/blob/main
          (default: env PDF_LINK_BASE, else derived from the `github` or `origin` remote of --root)

Why:     WeasyPrint resolves a relative href against the directory of the HTML it renders, so every
         `[text](docs/x.md)` became a `file://<render directory>/docs/x.md` link annotation: it leaks the
         path of the machine that rendered the PDF and is dead for every reader (measured 2026-12-31: 1636
         file:// targets in the seven governance PDFs).  The HTML twin keeps its relative links; only the
         copy handed to WeasyPrint is rewritten.
Rules:   fragment-only links (#x) are kept; links with a scheme other than file (https:, mailto:, ...) are
         kept; a relative link is resolved against --dir and prefixed with the base; a link that cannot be
         resolved (no base, escapes the repository root, absolute path, file: scheme) loses its href (the
         text stays) -- a file:// target is never emitted.  Exit 0 ok, 2 bad usage.
"""
import os
import posixpath
import re
import subprocess
import sys
from urllib.parse import urlsplit

_A = re.compile(r'(<a\b[^>]*?)\bhref="([^"]*)"', re.I | re.S)
_SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")


_SSH = re.compile(r"^(?:git@|ssh://git@)([^/:@]+)[:/]([^/@]+/[^/@]+?)(?:\.git)?/?$")


def base_from_remote(url):
    """Repository blob base for a remote URL, or None. A remote carrying userinfo (user:token@host) yields
    NO base: the base is printed into every PDF, so credentials must never reach it."""
    if re.match(r"^https?://", url, re.I):
        try:
            u = urlsplit(url)
            host = u.hostname
        except ValueError:
            return None
        if u.username is not None or u.password is not None or "@" in u.netloc or not host:
            return None
        m = re.match(r"^/([^/@]+/[^/@]+?)(?:\.git)?/?$", u.path)
        return f"https://{host}/{m.group(1)}/blob/main" if m else None
    m = _SSH.match(url)
    return f"https://{m.group(1)}/{m.group(2)}/blob/main" if m else None


def derive_base(root):
    for remote in ("github", "origin"):
        try:
            url = subprocess.run(["git", "-C", root, "remote", "get-url", remote], capture_output=True,
                                 text=True, timeout=20, check=True).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            continue
        b = base_from_remote(url)
        if b:
            return b
    return None


def resolve(href, rel_dir, base):
    """Return the new href, or None to drop it."""
    h = href.strip()
    if h.startswith("#") or h == "":
        return href
    if _SCHEME.match(h):
        return None if h.lower().startswith("file:") else href
    if base is None or h.startswith("/") or h.startswith("//"):
        return None
    path, sep, frag = h.partition("#")
    path, _, query = path.partition("?")
    joined = posixpath.normpath(posixpath.join(rel_dir or ".", path))
    if joined == ".." or joined.startswith("../"):
        return None
    joined = "" if joined == "." else joined
    return base.rstrip("/") + "/" + joined + ("?" + query if query else "") + (sep + frag if sep else "")


def rewrite(html, rel_dir, base):
    def sub(m):
        new = resolve(m.group(2), rel_dir, base)
        return m.group(1) if new is None else f'{m.group(1)}href="{new}"'
    return _A.sub(sub, html)


def main(argv):
    rel_dir, base, root, src = ".", os.environ.get("PDF_LINK_BASE") or None, ".", None
    it = iter(argv)
    for a in it:
        if a == "--dir":
            rel_dir = next(it, None)
        elif a == "--base":
            base = next(it, None)
        elif a == "--root":
            root = next(it, None)
        elif src is None and not a.startswith("--"):
            src = a
        else:
            src = None
            break
    if src is None or rel_dir is None or root is None:
        print(__doc__, file=sys.stderr)
        return 2
    if base is None:
        base = derive_base(root)
    with open(src, encoding="utf-8") as f:
        sys.stdout.write(rewrite(f.read(), rel_dir, base))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
