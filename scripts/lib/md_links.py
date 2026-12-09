"""md_links.py — read the local link targets of a Markdown document.

Shared link reader for documentation gates (first consumer:
scripts/gates/cm_dir_index_lists_every_doc.sh, CM-DIR-INDEX-LISTS-EVERY-DOC,
§11.4.212). It extends the carrier stripping of
scripts/gates/cm_readme_doc_entrypoint_complete.sh (fenced code blocks are not
links) with the other non-link carriers and the other CommonMark link forms.

What counts as a link (each form is a case in the paired mutation test):
  * inline links `[t](dest)`, with an optional title in "...", '...' or (...),
    and the angle-bracket destination `[t](<dest with spaces>)`;
  * reference definitions `[label]: dest` (up to 3 leading spaces), counted
    only when the label is used as [text][label], [label][] or [label];
  * HTML anchors `<a href="dest">` (any case, either quote, or unquoted; the
    attribute must be `href` itself, so `data-href` is not read).
What is NOT a link (carriers, §11.4.201(7)(a)):
  * anything inside a fenced code block (``` or ~~~, closed by the same
    character with at least the opening length);
  * anything inside an HTML comment `<!-- ... -->` (may span lines);
  * anything inside an inline code span (`...`); a span never crosses a blank
    line, so a lone backtick cannot hide a later paragraph;
  * a footnote definition `[^n]: dest` and an unused reference definition.
Target normalisation: the fragment (#...) and query (?...) are dropped, the
destination is percent-decoded, an external scheme (`x:`) or a pure in-page
anchor is skipped, a leading `/` means repository-root relative.

Known limits (stated, not hidden, §11.4.6): indented (4-space) code blocks are
not stripped, because list continuation lines use the same indent; a
destination containing a balanced `(...)` pair is not read; a reference
definition whose destination is on the next line is not read; a shortcut
reference is matched by label text alone, so a bracketed word equal to a
defined label (for example inline link text) counts as a use.

API:
  targets(text) -> list[str]            raw targets, carriers stripped
  resolve(target, doc_dir, root) -> str|None
                                        normalised absolute lexical path, or
                                        None for an external / in-page target
  dir_readme(path) -> str|None          the README of a directory link
  self_test() -> list[str]              problems; [] means the reader can see
Deps: python3 standard library only.
"""
import os
import re
import urllib.parse

_FENCE_OPEN = re.compile(r"^ {0,3}(`{3,}|~{3,})")
_COMMENT = re.compile(r"<!--.*?-->", re.S)
# a code span never crosses a blank line (it lives in one paragraph)
_CODE_SPAN = re.compile(r"(`+)(?!`)(?:(?!\n[ \t]*\n).)*?(?<!`)\1(?!`)", re.S)  # MUT:codespan-para
_INLINE = re.compile(
    r"\]\(\s*(<[^<>\n]*>|[^\s()<>]+)"
    r"(?:\s+(?:\"[^\"\n]*\"|'[^'\n]*'|\([^()\n]*\)))?\s*\)"
)
# a footnote definition `[^1]: ...` is not a link definition
_REFDEF = re.compile(r"^ {0,3}\[(?!\^)([^\]\n]+)\]:[ \t]*(<[^<>\n]*>|\S+)", re.M)  # MUT:footnote
_BRACKET = re.compile(r"\[([^\[\]\n]+)\]")
_HREF = re.compile(r"<a\s[^>]*?(?<=\s)href\s*=\s*(\"[^\"]*\"|'[^']*'|[^\s>]+)", re.I)  # MUT:href-ws
_SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")


def _strip_fences(text):
    out, fence = [], None
    for line in text.split("\n"):
        m = _FENCE_OPEN.match(line)
        if fence is None:
            if m:  # MUT:fence
                fence = m.group(1)
                continue
            out.append(line)
        else:
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence) \
                    and line.strip() == m.group(1):
                fence = None
    return "\n".join(out)


def strip_carriers(text):
    text = _strip_fences(text)
    text = _COMMENT.sub(" ", text)  # MUT:comment
    text = _CODE_SPAN.sub(" ", text)
    return text


def _label(s):
    return " ".join(s.split()).lower()


def targets(text):
    text = strip_carriers(text)
    found = [m.group(1) for m in _INLINE.finditer(text)]  # MUT:dotslash
    # a definition renders a link only where its label is used ([t][label],
    # [label][] or [label]); labels match case-insensitively, whitespace folded
    used = {_label(m.group(1)) for m in _BRACKET.finditer(_REFDEF.sub("", text))}
    for m in _REFDEF.finditer(text):
        if _label(m.group(1)) not in used: continue  # MUT:refdef-used
        found.append(m.group(2))  # MUT:refdef
    for m in _HREF.finditer(text):
        found.append(m.group(1).strip("\"'"))
    return found


def resolve(target, doc_dir, root):
    t = target.strip()
    if t.startswith("<") and t.endswith(">"):
        t = t[1:-1].strip()
    t = t.split("#", 1)[0].split("?", 1)[0]
    if not t or _SCHEME.match(t):
        return None
    t = urllib.parse.unquote(t)  # MUT:pct
    base = os.path.join(root, t.lstrip("/")) if t.startswith("/") else os.path.join(doc_dir, t)
    return os.path.normpath(base)


def dir_readme(path):
    """README of a directory link, matched case-insensitively; None if none."""
    if not os.path.isdir(path):
        return None
    for name in sorted(os.listdir(path)):
        if name.lower() == "readme.md":
            return os.path.join(path, name)  # MUT:dirlink
    return None


_SAMPLE = (
    "[a](a.md) [b](./b.md \"t\") [c](<c d.md>) [e](e%20f.md#x)\n"
    "See [ref].\n\n[ref]: g.md\n<a href='h.md'>h</a> [ext](https://x.invalid/y.md)\n"
    "[unused]: u.md\n[^1]: n.md\n<a data-href='dh.md'>x</a>\n"
    "lone ` tick\n\n[k](k.md) and ` later\n"
    "```\n[no](fence.md)\n```\n<!-- [no](comment.md) -->\n`[no](span.md)`\n"
)
_SAMPLE_WANT = {"a.md", "b.md", "c d.md", "e f.md", "g.md", "h.md", "k.md"}


def self_test():
    """Control needle: the reader must see every form and no carrier."""
    got = set()
    for t in targets(_SAMPLE):
        r = resolve(t, "/s", "/r")
        if r is not None:
            got.add(os.path.relpath(r, "/s"))
    problems = []  # MUT:selftest
    if got - _SAMPLE_WANT:
        problems.append("carrier or external target read as a link: %s" % sorted(got - _SAMPLE_WANT))
    if _SAMPLE_WANT - got:
        problems.append("link form not read: %s" % sorted(_SAMPLE_WANT - got))
    return problems
