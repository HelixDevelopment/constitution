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
         text stays) -- a file:// target is never emitted.  Links are found with html.parser (double-, single-
         or un-quoted, entity-encoded, any spacing; <a> and <area>; href and data-href).  The base, wherever it
         comes from (--base, PDF_LINK_BASE, a remote), passes ONE validator (validate_base): https only, no
         userinfo, strict host/path characters, port kept; an invalid explicit base is exit 2 with a message.
         With no usable base the number of stripped links is printed to stderr (warning).
         Exit 0 ok, 2 bad usage or invalid base.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the `.split()` call IS the canonical form git_env_class_census.py detects via AST
    _ge_os.environ.pop(_ge_v, None)
import html  # escape only: html.parser has already unescaped every attribute value once
import html.parser
import os
import posixpath
import re
import subprocess
import sys
from urllib.parse import urlsplit

_SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")
# scp-like (git@host:org/repo) and ssh://git@host/org/repo; an ssh:// URL with a port has NO web mapping
# (the ssh port is not the https port), so it yields no base rather than a wrong one.
_SCP = re.compile(r"^git@([A-Za-z0-9.-]+):([A-Za-z0-9._-]+/[A-Za-z0-9._-]+?)(?:\.git)?/?$")
_SSHURL = re.compile(r"^ssh://git@([A-Za-z0-9.-]+)/([A-Za-z0-9._-]+/[A-Za-z0-9._-]+?)(?:\.git)?/?$")
_HOST = re.compile(r"^[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?$")
_SEG = re.compile(r"^[A-Za-z0-9._~-]+$")


def validate_base(url):
    """The ONE base validator. Returns the normalised base (no trailing slash) or None.
    https only; no userinfo; host [A-Za-z0-9.-]; optional numeric port (kept); path segments [A-Za-z0-9._~-]
    (no quotes, angle brackets, spaces, control characters, percent-encoding, '..'); no query or fragment."""
    if not isinstance(url, str) or not url.isascii() or not url.isprintable() or any(c in url for c in " \t\r\n"):
        return None
    if not url.startswith("https://"):
        return None
    try:
        u = urlsplit(url)
        host, port = u.hostname, u.port
    except ValueError:
        return None
    if u.query or u.fragment or "?" in url or "#" in url or "@" in u.netloc or u.username is not None or u.password is not None:
        return None
    if not host or not _HOST.match(host) or ".." in host:
        return None
    netloc = u.netloc.lower()
    if ":" in netloc and (port is None or netloc.rsplit(":", 1)[1] != str(port) or not 1 <= port <= 65535):
        return None
    segs = [x for x in u.path.split("/")[1:] if x != ""] if u.path.startswith("/") else None
    if not segs or any(not _SEG.match(x) or x in (".", "..") for x in segs):
        return None
    return "https://" + netloc + "/" + "/".join(segs)


def base_from_remote(url):
    """Repository blob base for a remote URL, or None. A remote carrying userinfo (user:token@host) yields
    NO base: the base is printed into every PDF, so credentials must never reach it."""
    cand = None
    if re.match(r"^https?://", url, re.I):
        if not url.lower().startswith("https://"):
            return None
        try:
            u = urlsplit(url)
            netloc = u.netloc
        except ValueError:
            return None
        m = re.match(r"^/([^/]+/[^/]+?)(?:\.git)?/?$", u.path)
        if "@" in netloc or not m:
            return None
        cand = "https://" + netloc + "/" + m.group(1)
    else:
        m = _SCP.match(url) or _SSHURL.match(url)
        if m:
            cand = f"https://{m.group(1)}/{m.group(2)}"
    if cand is None:
        return None
    v = validate_base(cand)
    return v + "/blob/main" if v else None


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
    h = re.sub(r"[\t\r\n]", "", href).strip()  # a viewer ignores tab/CR/LF anywhere in a URL (R3-5)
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


_LINK_ATTRS = ("href", "data-href")


class _Tags(html.parser.HTMLParser):
    def __init__(self, text):
        super().__init__(convert_charrefs=False)
        self.text, self.hits = text, []
        self.starts = [0]
        for m in re.finditer("\n", text):
            self.starts.append(m.end())

    def _hit(self, tag, attrs):
        if tag not in ("a", "area") or not any(k in _LINK_ATTRS for k, _ in attrs):
            return
        line, col = self.getpos()
        off = self.starts[line - 1] + col
        self.hits.append((off, off + len(self.get_starttag_text()), tag, attrs,
                          self.get_starttag_text().rstrip().endswith("/>")))

    def handle_starttag(self, tag, attrs):
        self._hit(tag, attrs)

    def handle_startendtag(self, tag, attrs):
        self._hit(tag, attrs)


def rewrite(html_text, rel_dir, base, stats=None):
    p = _Tags(html_text)
    p.feed(html_text)
    p.close()
    out, pos = [], 0
    for a, b, tag, attrs, selfclose in p.hits:
        parts = []
        for k, v in attrs:
            if k in _LINK_ATTRS:
                new = resolve(v or "", rel_dir, base)
                if new is None:
                    if stats is not None:
                        stats["stripped"] = stats.get("stripped", 0) + 1
                    continue
                v = new
            parts.append(k if v is None else f'{k}="{html.escape(v, quote=True)}"')
        out.append(html_text[pos:a])
        out.append("<" + " ".join([tag] + parts) + (" />" if selfclose else ">"))
        pos = b
    out.append(html_text[pos:])
    return "".join(out)


def main(argv):
    rel_dir, base, root, src = ".", os.environ.get("PDF_LINK_BASE") or None, ".", None
    it = iter(argv)
    for a in it:
        if a == "--dir":
            rel_dir = next(it, None)
        elif a == "--base":
            base = next(it, None)
            if base is None:
                src = None
                break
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
    if base is not None:
        good = validate_base(base)
        if good is None:
            print("rebase_pdf_links: invalid base (want https://HOST[:PORT]/PATH: no userinfo, no query, strict "
                  "characters): not echoed", file=sys.stderr)
            return 2
        base = good
    else:
        base = derive_base(root)
    stats = {}
    with open(src, encoding="utf-8") as f:
        sys.stdout.write(rewrite(f.read(), rel_dir, base, stats))
    if base is None:
        print(f"rebase_pdf_links: WARNING no usable link base (no --base, PDF_LINK_BASE or github/origin remote); "
              f"{stats.get('stripped', 0)} link(s) lost their href", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
