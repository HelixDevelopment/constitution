"""md_links.py — read the local link targets of a Markdown document.

Shared link reader for documentation gates (first consumer:
scripts/gates/cm_dir_index_lists_every_doc.sh, CM-DIR-INDEX-LISTS-EVERY-DOC,
§11.4.212).

Design (round 4, structural): ONE left-to-right pass in CommonMark order, not
a set of regex strips applied one after another. Block structure is read
first (block quotes, list items, fenced code, indented code, HTML blocks, ATX
and setext headings, thematic breaks, paragraphs, YAML front matter); then
each paragraph or heading is read inline, left to right (backslash escapes,
code spans, autolinks, raw HTML, then links and images by the CommonMark
bracket rules). Whichever construct OPENS first wins, so a fence opener
inside an HTML comment does not hide the link after the comment, and a
`<!--` inside a code span does not open a comment.

What counts as a link (the reference oracle is pandoc `-f gfm`, the
CommonMark 0.31.2 + GFM reader; see scripts/lib/test_md_links_differential.py):
  * inline links `[t](dest)` and `[t](<dest>)`, with an optional title;
    destinations may hold balanced parentheses, backslash escapes and entity
    references (`&#46;`), which are decoded;
  * reference links `[t][label]`, `[label][]` and `[label]` whose label has a
    definition `[label]: dest "title"` (definition anywhere in the document,
    in a block quote or list item too; the first definition of a label wins;
    a definition cannot interrupt a paragraph; junk after it voids it);
  * HTML `<a href=...>` in raw HTML (inline or in an HTML block), attribute
    parsed as HTML (so `title="x href=y"` is not an href, `data-href` is not
    href, unquoted values are read).
What is NOT a link (carriers, §11.4.201(7)(a)): fenced code (closed only by
a bare fence of the same character and at least the opening length; a
backtick fence's info string may not hold a backtick), indented code,
Markdown inside an HTML block (`<div>`, `<details>`, `<pre>`, comments that
start a line, ...), HTML comments, code spans, images (`![x](y.md)`),
escaped brackets (`\\[x](y.md)`), a link inside another link's text (the
inner one wins), footnote definitions (`[^1]: x.md`), unused reference
definitions, autolinks (they always carry a scheme), YAML front matter (a
leading `---` block that is a YAML mapping).
Target normalisation (resolve): fragment and query dropped, percent-decoded,
an external scheme or pure in-page anchor skipped, a leading `/` means
repository-root relative.

Known limits (stated, not hidden, §11.4.6; each is pinned by a case in the
differential test so a change is noticed):
  L1  an HTML comment left open inside an HTML block does not hide later
      Markdown (a browser would hide it); pinned by case L1_open_comment_block.
  L2  a list item that starts with a blank line followed by more than one
      blank line, and other empty-item edge cases, are not modelled.
  L3  GFM tables are read as paragraphs (their cells are read inline, which
      gives the same links); a `|` escaped in a code span is not special.
  L4  CommonMark 0.31.2 comment syntax is followed (`<!-- a -- b -->` is a
      comment), as pandoc does; markdown-it 3.0.0 and cmark-gfm 0.29 follow
      the older rule; pinned by case L4_comment_double_dash.
  L5  the file name is kept byte for byte; pandoc folds it to Unicode NFC
      (case c24). A link written in NFD therefore resolves to the NFD file.
  L6  GFM footnote definitions are read as paragraphs after the `[^x]:`
      marker (their inline links count, as in pandoc); lazy continuation of
      a footnote body is not modelled.
  L7  entity references are decoded in destinations, not in labels.
  L8  front matter is recognised by a structural YAML mapping check, not a
      YAML parser: it judges only column-0 lines and the start of an inline
      value, so invalid YAML inside an indented or continued value is still
      dropped, and a top-level flow mapping `{...}` or a column-0 continuation
      of a quoted value is read as Markdown.

API:
  targets(text) -> list[str]            link destinations (escapes and entities
                                        decoded, not percent-decoded)
  strip_carriers(text, kinds=None) -> str
                                        the text with every carrier blanked
                                        (kinds: fence, indented, html,
                                        frontmatter, code, rawhtml; None = all)
  resolve(target, doc_dir, root) -> str|None
                                        normalised absolute lexical path, or
                                        None for an external / in-page target
  dir_readme(path) -> str|None          the README of a directory link
  self_test() -> list[str]              problems; [] means the reader can see
Deps: python3 standard library only.
"""
import html
import html.parser
import os
import re
import urllib.parse

ALL_KINDS = frozenset(("fence", "indented", "html", "frontmatter", "code", "rawhtml"))
_PUNCT = set("!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~")
_ENTITY = re.compile(r"&(?:#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[A-Za-z][A-Za-z0-9]{1,31});")
_SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")

# ---- block-level patterns (applied to the line after its container prefix)
_FENCE_OPEN = re.compile(r"^( {0,3})(`{3,}|~{3,})(.*)$")
_ATX = re.compile(r"^ {0,3}#{1,6}(?:[ \t]|$)")
_THEMATIC = re.compile(r"^ {0,3}(?:(?:\*[ \t]*){3,}|(?:-[ \t]*){3,}|(?:_[ \t]*){3,})$")
_SETEXT = re.compile(r"^ {0,3}(?:=+|-+)[ \t]*$")
_BULLET = re.compile(r"^( {0,3})([-+*])( +|$)")
_ORDERED = re.compile(r"^( {0,3})([0-9]{1,9})([.)])( +|$)")
_HTML_T1 = re.compile(r"^ {0,3}<(?:script|pre|style|textarea)(?:\s|>|$)", re.I)
_HTML_T1_END = re.compile(r"</(?:script|pre|style|textarea)>", re.I)
_BLOCK_TAGS = (
    "address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|"
    "details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|"
    "h1|h2|h3|h4|h5|h6|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|nav|"
    "noframes|ol|optgroup|option|p|param|search|section|summary|table|tbody|td|tfoot|th|"
    "thead|title|tr|track|ul")
_HTML_T6 = re.compile(r"^ {0,3}</?(?:%s)(?:\s|/?>|$)" % _BLOCK_TAGS, re.I)
_ATTR = r"(?:\s+[A-Za-z_:][A-Za-z0-9_.:-]*(?:\s*=\s*(?:[^\s\"'=<>`]+|'[^']*'|\"[^\"]*\"))?)"
_OPEN_TAG = r"<[A-Za-z][A-Za-z0-9-]*%s*\s*/?>" % _ATTR
_CLOSE_TAG = r"</[A-Za-z][A-Za-z0-9-]*\s*>"
_HTML_T7 = re.compile(r"^ {0,3}(?:%s|%s)[ \t]*$" % (_OPEN_TAG, _CLOSE_TAG))
_HTML_T7_NAME = re.compile(r"^ {0,3}</?([A-Za-z][A-Za-z0-9-]*)")
# ---- inline raw HTML (CommonMark 0.31.2), tried at a '<'
_RAW_HTML = re.compile(
    r"<!-->|<!--->|<!--[\s\S]*?-->"         # comment  # MUT:comment
    r"|<\?[\s\S]*?\?>"                        # processing instruction
    r"|<![A-Za-z][^>]*>"                      # declaration
    r"|<!\[CDATA\[[\s\S]*?\]\]>"              # CDATA
    r"|" + _CLOSE_TAG + r"|" + _OPEN_TAG)
_AUTOLINK = re.compile(r"<[A-Za-z][A-Za-z0-9+.-]{1,31}:[^\s<>]*>|<[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*>")
_TAG_ATTR = re.compile(r"\s+([A-Za-z_:][A-Za-z0-9_.:-]*)(?:\s*=\s*([^\s\"'=<>`]+|'[^']*'|\"[^\"]*\"))?")
# ---- YAML front matter: a top-level `key: value` line
_FM_KEY = re.compile(
    r"""^(?:"(?:[^"\\]|\\.)*"|'(?:[^']|'')*'"""
    r"""|(?:[^\s"'\[\]{}#&*!|>%@`,?:-]|[?:-](?=\S)).*?)[ \t]*:(?:[ \t]+(.*))?$""")


def _fm_value_ok(v):
    """False only for an inline value that a YAML parser refuses."""
    if not v or v[0] in "#|>&!":
        return True
    if v[0] in "@`%*":
        return False
    if v[0] in "\"'[{":
        close = {"[": "]", "{": "}"}.get(v[0], v[0])
        depth, i = 0, 0
        while i < len(v):
            c = v[i]
            if v[0] != "'" and c == "\\":
                i += 2; continue
            if c == close and (i > 0 or close != v[0]):
                depth -= 1
                if depth <= 0:
                    tail = v[i + 1:].strip()
                    return not tail or tail.startswith("#")
            elif c == v[0] and v[0] in "[{":
                depth += 1
            elif i == 0:
                depth = 1
            i += 1
        return True  # continued on a later line
    plain = re.split(r"[ \t]#", v, maxsplit=1)[0].rstrip()
    return ": " not in plain and not plain.endswith(":")


def _is_yaml_mapping(body):
    """True if the lines between the `---` fences read as a YAML mapping (or
    hold nothing). A structural check, not a YAML parser (limit L8)."""
    seen_key = False
    for line in body:
        s = line.rstrip()
        if not s or s.lstrip().startswith("#"):
            continue
        m = _FM_KEY.match(s)
        if m:
            if not _fm_value_ok((m.group(1) or "").strip()):
                return False
            seen_key = True
        elif not (seen_key and (s[0] == " " or s == "-" or s.startswith("- ")
                                or s in ("]", "}"))):
            return False
    return True


def _decode(s):
    """Backslash escapes and entity references of a destination."""
    out, i = [], 0
    while i < len(s):
        if s[i] == "\\" and i + 1 < len(s) and s[i + 1] in _PUNCT:  # MUT:dest-escape
            out.append(s[i + 1]); i += 2; continue
        m = _ENTITY.match(s, i) if s[i] == "&" else None
        if m:
            out.append(html.unescape(m.group(0))); i = m.end(); continue  # MUT:entity
        out.append(s[i]); i += 1
    return "".join(out)


def _label(s):
    return " ".join(s.split()).casefold()  # MUT:label-fold


class _Hrefs(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.found = []

    def handle_starttag(self, tag, attrs):
        if tag == "a":
            for k, v in attrs:
                if k == "href" and v is not None:
                    self.found.append(v); break


def _html_hrefs(raw):
    p = _Hrefs()
    try:
        p.feed(raw); p.close()
    except Exception:  # malformed HTML: whatever was read before the error stands
        pass
    return p.found


def _tag_href(tag):
    """href of one open tag `<a ...>` read as HTML attributes; None otherwise."""
    m = re.match(r"<([A-Za-z][A-Za-z0-9-]*)", tag)
    if not m or m.group(1).lower() != "a":
        return None
    for am in _TAG_ATTR.finditer(tag, m.end()):
        if am.group(1).lower() == "href":  # MUT:href-attr
            v = am.group(2)
            if v is None:
                return None
            if v[:1] in "\"'":  # MUT:href-quote
                v = v[1:-1]
            return html.unescape(v)  # MUT:href
    return None


def _indent(s, p):
    q = p
    while q < len(s) and s[q] == " ":
        q += 1
    return q - p


# ------------------------------------------------------------------- blocks
class _Doc:
    def __init__(self, text):
        text = text.replace("\r\n", "\n").replace("\r", "\n")
        self.lines = [l.expandtabs(4) for l in text.split("\n")]
        self.carriers = []      # (kind, line, col_start, col_end or None = to end)
        self.units = []         # (text, segs, is_paragraph); segs = [(off, line, col)]
        self.html_raw = []      # raw HTML block texts
        self._parse()

    def _carrier(self, kind, line, a=0, b=None):
        self.carriers.append((kind, line, a, b))

    def _parse(self):
        L = self.lines
        start = 0
        # YAML front matter (pandoc / GitHub): '---' on line 1, a non-blank line
        # after it, closed by '---' or '...', and a YAML mapping in between;
        # anything else is ordinary Markdown
        if L and L[0].rstrip() == "---" and len(L) > 1 and L[1].strip():
            for k in range(1, len(L)):
                if L[k].rstrip() in ("---", "..."):
                    if _is_yaml_mapping(L[1:k]):  # MUT:fm-yaml
                        for j in range(0, k + 1):
                            self._carrier("frontmatter", j)
                        start = k + 1
                    break
        stack = []          # containers: ("bq", None) or ("li", content_indent)
        leaf = None         # dict: kind = para|fence|icode|html, depth
        for ln in range(start, len(L)):
            s = L[ln]
            p = 0
            matched = 0
            for kind, ci in stack:
                if kind == "bq":
                    ind = _indent(s, p)
                    if ind <= 3 and p + ind < len(s) and s[p + ind] == ">":
                        p += ind + 1
                        if p < len(s) and s[p] == " ":
                            p += 1
                        matched += 1; continue
                    break
                else:
                    if not s[p:].strip():
                        matched += 1; continue
                    if _indent(s, p) >= ci:
                        p += ci; matched += 1; continue
                    break
            rest = s[p:]
            all_matched = matched == len(stack)
            # continue an open verbatim leaf
            if leaf and leaf["kind"] in ("fence", "icode", "html") and all_matched:  # MUT:verbatim-first
                if leaf["kind"] == "fence":
                    self._carrier("fence", ln)
                    m = _FENCE_OPEN.match(rest)
                    if m and m.group(2)[0] == leaf["ch"] and len(m.group(2)) >= leaf["len"] \
                            and not m.group(3).strip():  # MUT:fence-close
                        leaf = None
                    continue
                if leaf["kind"] == "html":
                    if leaf["end"] is None:
                        if not rest.strip():
                            self._close(leaf); leaf = None; continue
                        leaf["raw"].append(rest); self._carrier("html", ln); continue
                    leaf["raw"].append(rest); self._carrier("html", ln)
                    if leaf["end"].search(rest):
                        self._close(leaf); leaf = None
                    continue
                if leaf["kind"] == "icode":
                    if not rest.strip() or _indent(rest, 0) >= 4:
                        self._carrier("indented", ln); continue
                    leaf = None
            # lazy paragraph continuation
            if leaf and leaf["kind"] == "para" and not all_matched and rest.strip() \
                    and not self._starts_block(rest, interrupting=True):
                leaf["lines"].append((ln, p + _indent(rest, 0))); continue
            # close unmatched containers (and any leaf inside them)
            if not all_matched:
                del stack[matched:]
                if leaf and leaf["depth"] > len(stack):
                    self._close(leaf); leaf = None
            if leaf and leaf["kind"] != "para":
                self._close(leaf); leaf = None
            # new containers
            opened = False
            while True:
                rest = s[p:]
                ind = _indent(rest, 0)
                if ind >= 4:
                    break
                if rest[ind:ind + 1] == ">":
                    if leaf:
                        self._close(leaf); leaf = None
                    p += ind + 1
                    if p < len(s) and s[p] == " ":
                        p += 1
                    stack.append(("bq", None)); opened = True; continue
                if _THEMATIC.match(rest) or (leaf and not opened and _SETEXT.match(rest)):
                    break
                li = self._list_start(rest, interrupting=bool(leaf) and not opened)
                if li is not None:
                    if leaf:
                        self._close(leaf); leaf = None
                    marker_end, ci = li
                    stack.append(("li", ci)); opened = True
                    if not s[p + marker_end:].strip():
                        p += marker_end
                        break
                    p += ci
                    continue
                break
            rest = s[p:]
            ind = _indent(rest, 0)
            depth = len(stack)
            if not rest.strip():
                if leaf:
                    self._close(leaf); leaf = None
                continue
            if ind >= 4 and not (leaf and leaf["kind"] == "para"):  # MUT:icode
                self._carrier("indented", ln)
                leaf = {"kind": "icode", "depth": depth}
                continue
            m = _FENCE_OPEN.match(rest)
            if m and not (m.group(2)[0] == "`" and "`" in m.group(3)):  # MUT:fence
                if leaf:
                    self._close(leaf)
                self._carrier("fence", ln)
                leaf = {"kind": "fence", "depth": depth, "ch": m.group(2)[0], "len": len(m.group(2))}
                continue
            hb = self._html_start(rest, interrupting=bool(leaf))
            if hb is not None:
                if leaf:
                    self._close(leaf)
                self._carrier("html", ln)
                leaf = {"kind": "html", "depth": depth, "end": hb, "raw": [rest]}
                if hb is not None and hb != "blank" and hb.search(rest[ind + 1:]):
                    self._close(leaf); leaf = None
                elif hb == "blank":
                    leaf["end"] = None
                continue
            if _ATX.match(rest):
                if leaf:
                    self._close(leaf); leaf = None
                h = rest.lstrip(" ")
                k = len(h) - len(h.lstrip("#"))
                body = re.sub(r"(?:^|[ \t]+)#+[ \t]*$", "", h[k:]).strip()
                col = p + ind + k + (len(h[k:]) - len(h[k:].lstrip()))
                self.units.append((body, [(0, ln, col)], False))
                continue
            if leaf and leaf["kind"] == "para" and not opened and _SETEXT.match(rest):
                self._close(leaf); leaf = None
                continue
            if _THEMATIC.match(rest):
                if leaf:
                    self._close(leaf); leaf = None
                continue
            if leaf and leaf["kind"] == "para":
                leaf["lines"].append((ln, p + ind)); continue
            leaf = {"kind": "para", "depth": depth, "lines": [(ln, p + ind)]}  # MUT:para-indent
        if leaf:
            self._close(leaf)

    def _list_start(self, rest, interrupting):
        m = _BULLET.match(rest) or _ORDERED.match(rest)
        if not m:
            return None
        ordered = m.re is _ORDERED
        if ordered and interrupting and m.group(2) != "1":
            return None
        sp = m.group(m.lastindex)
        marker_end = m.end() - len(sp)
        tail = rest[marker_end:]
        if not tail.strip():
            if interrupting:
                return None
            return marker_end, marker_end + 1
        n = len(sp)
        if n >= 5:
            n = 1
        return marker_end, marker_end + n

    def _html_start(self, rest, interrupting):
        if _HTML_T1.match(rest):
            return _HTML_T1_END
        r = rest.lstrip(" ")
        if r.startswith("<!--"):
            return re.compile(r"-->")
        if r.startswith("<?"):
            return re.compile(r"\?>")
        if r.startswith("<![CDATA["):
            return re.compile(r"\]\]>")
        if re.match(r"<![A-Za-z]", r):
            return re.compile(r">")
        if _HTML_T6.match(rest):  # MUT:html-block
            return "blank"
        if not interrupting and _HTML_T7.match(rest):
            nm = _HTML_T7_NAME.match(rest)
            if nm and nm.group(1).lower() not in ("script", "style", "pre", "textarea"):
                return "blank"
        return None

    def _starts_block(self, rest, interrupting):
        ind = _indent(rest, 0)
        if ind >= 4:
            return False
        r = rest[ind:]
        if r.startswith(">") or _THEMATIC.match(rest) or _ATX.match(rest):
            return True
        m = _FENCE_OPEN.match(rest)
        if m and not (m.group(2)[0] == "`" and "`" in m.group(3)):
            return True
        if self._html_start(rest, interrupting) is not None:
            return True
        return self._list_start(rest, interrupting) is not None

    def _close(self, leaf):
        if leaf["kind"] == "html":
            self.html_raw.append("\n".join(leaf["raw"]))
            return
        if leaf["kind"] != "para":
            return
        text, segs = "", []
        for ln, col in leaf["lines"]:
            if text:
                text += "\n"
            segs.append((len(text), ln, col))
            text += self.lines[ln][col:]
        self.units.append((text, segs, True))


# ------------------------------------------------------------------- inline
def _skip_ws(s, i, newline=True):
    nl = 0
    while i < len(s) and s[i] in " \t\n":
        if s[i] == "\n":
            nl += 1
            if nl > 1 or not newline:
                break
        i += 1
    return i


def _parse_dest(s, i):
    """(raw destination, end) or None."""
    n = len(s)
    if i < n and s[i] == "<":  # MUT:angle
        j = i + 1
        while j < n:
            c = s[j]
            if c == "\\" and j + 1 < n and s[j + 1] in _PUNCT:
                j += 2; continue
            if c == ">":
                return s[i + 1:j], j + 1
            if c in "<\n":
                return None
            j += 1
        return None
    j, depth = i, 0
    while j < n:
        c = s[j]
        if c == "\\" and j + 1 < n and s[j + 1] in _PUNCT:
            j += 2; continue
        if ord(c) <= 32 or c == "\x7f":
            break
        if c == "(":
            depth += 1  # MUT:dest-paren
            if depth > 32:
                return None
        elif c == ")":
            if depth == 0:
                break
            depth -= 1
        j += 1
    if j == i or depth != 0:
        return None
    return s[i:j], j


def _parse_title(s, i):
    n = len(s)
    if i >= n or s[i] not in "\"'(":
        return None
    close = ")" if s[i] == "(" else s[i]
    j = i + 1
    while j < n:
        c = s[j]
        if c == "\\" and j + 1 < n and s[j + 1] in _PUNCT:
            j += 2; continue
        if c == close:
            return j + 1
        if close == ")" and c == "(":
            return None
        j += 1
    return None


def _parse_label(s, i):
    """At s[i] == '[': (label text, end) or None."""
    j, n = i + 1, len(s)
    while j < n:
        c = s[j]
        if c == "\\" and j + 1 < n and s[j + 1] in _PUNCT:
            j += 2; continue
        if c == "[":
            return None
        if c == "]":
            if j - i - 1 > 999:
                return None
            return s[i + 1:j], j + 1
        j += 1
    return None


def _refdefs(text, defs):
    """Consume link reference definitions at the start of a paragraph; return
    the offset where the paragraph's inline content starts."""
    pos, n = 0, len(text)
    while pos < n and text[pos] == "[":
        lab = _parse_label(text, pos)
        if not lab or lab[1] >= n or text[lab[1]] != ":":
            break
        label, after = lab
        if label.startswith("^"):  # MUT:footnote (GFM footnote definition: body is inline text)
            return after + 1
        if not label.strip():
            break
        k = _skip_ws(text, after + 1)
        d = _parse_dest(text, k)
        if not d or (d[0] == "" and text[k] != "<"):
            break
        dest, k2 = d
        j = _skip_ws(text, k2, newline=False)
        dest_eol = j >= n or text[j] == "\n"
        end = None
        j2 = _skip_ws(text, k2)
        if j2 > k2 and j2 < n and text[j2] in "\"'(":
            te = _parse_title(text, j2)
            if te:
                j3 = _skip_ws(text, te, newline=False)
                if j3 >= n or text[j3] == "\n":
                    end = j3 + 1
        if end is None and dest_eol:  # MUT:refdef-junk
            end = j + 1
        if end is None:
            break
        defs.setdefault(_label(label), _decode(dest))  # MUT:refdef-first
        pos = end
    return pos


def _inline(text, base, defs, links, spans):
    """Read one inline unit; append (position, dest) to links and carrier
    (start, end) offsets to spans."""
    s, n, i = text, len(text), base
    brackets = []
    mine = []
    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n and s[i + 1] in _PUNCT:  # MUT:escape
            i += 2; continue
        if c == "`":
            j = i
            while j < n and s[j] == "`":
                j += 1
            run, k, close = j - i, j, -1
            while k < n:
                if s[k] == "`":
                    e = k
                    while e < n and s[e] == "`":
                        e += 1
                    if e - k == run:
                        close = e; break
                    k = e
                else:
                    k += 1
            if close < 0:  # MUT:codespan
                i = j; continue
            spans.append(("code", i, close))
            i = close; continue
        if c == "<":
            m = _AUTOLINK.match(s, i)
            if m:
                spans.append(("rawhtml", i, m.end())); i = m.end(); continue
            m = _RAW_HTML.match(s, i)
            if m:  # MUT:rawhtml
                spans.append(("rawhtml", i, m.end()))
                h = _tag_href(m.group(0))
                if h is not None:
                    mine.append((i, h))  # MUT:href-inline
                i = m.end(); continue
            i += 1; continue
        if c == "!" and i + 1 < n and s[i + 1] == "[":
            brackets.append({"pos": i, "img": True, "active": True, "start": i + 2})
            i += 2; continue
        if c == "[":
            brackets.append({"pos": i, "img": False, "active": True, "start": i + 1})
            i += 1; continue
        if c == "]" and brackets:
            op = brackets[-1]
            if not op["active"]:
                brackets.pop(); i += 1; continue
            res, j = None, i + 1
            if j < n and s[j] == "(":
                k = _skip_ws(s, j + 1)
                if k < n and s[k] == ")":
                    res = ("", k + 1)
                else:
                    d = _parse_dest(s, k)
                    if d:
                        k2 = _skip_ws(s, d[1])
                        if k2 < n and s[k2] == ")":
                            res = (_decode(d[0]), k2 + 1)
                        elif k2 > d[1] and k2 < n:  # MUT:title
                            te = _parse_title(s, k2)
                            if te:
                                k3 = _skip_ws(s, te)
                                if k3 < n and s[k3] == ")":
                                    res = (_decode(d[0]), k3 + 1)
            if res is None:
                label, after = None, j
                if j < n and s[j] == "[":
                    lab = _parse_label(s, j)
                    if lab and lab[0].strip():
                        label, after = lab
                    elif lab:
                        label, after = s[op["start"]:i], lab[1]
                    else:
                        label = s[op["start"]:i]
                else:
                    label = s[op["start"]:i]  # MUT:shortcut
                if label is not None and len(label) <= 999 \
                        and not re.search(r"(?<!\\)[\[\]]", label) and _label(label) in defs:
                    res = (defs[_label(label)], after)
            brackets.pop()
            if res is None:
                i += 1; continue
            dest, end = res
            if op["img"]:  # MUT:image
                mine = [x for x in mine if x[0] < op["pos"]]
            else:
                mine.append((op["pos"], dest))  # MUT:dotslash
                for b in brackets:  # MUT:nested-link
                    if not b["img"]:
                        b["active"] = False
            i = end; continue
        i += 1
    links.extend(d for _, d in mine)


def _read(text):
    doc = _Doc(text)
    defs = {}
    starts = []
    for unit, segs, is_para in doc.units:
        starts.append(_refdefs(unit, defs) if is_para else 0)
    links, spans_by_unit = [], []
    for (unit, segs, is_para), base in zip(doc.units, starts):
        spans = []
        _inline(unit, base, defs, links, spans)
        spans_by_unit.append(spans)
    for raw in doc.html_raw:
        links.extend(_html_hrefs(raw))
    return doc, links, spans_by_unit


def targets(text):
    return _read(text)[1]


def strip_carriers(text, kinds=None):
    kinds = ALL_KINDS if kinds is None else frozenset(kinds)
    doc, _, spans_by_unit = _read(text)
    lines = [list(l) for l in doc.lines]
    for kind, ln, a, b in doc.carriers:
        if kind in kinds:
            b = len(lines[ln]) if b is None else b
            lines[ln][a:b] = [" "] * (b - a)
    for (unit, segs, _), spans in zip(doc.units, spans_by_unit):
        for kind, a, b in spans:
            if kind not in kinds:
                continue
            for k, (off, ln, col) in enumerate(segs):
                end = segs[k + 1][0] - 1 if k + 1 < len(segs) else len(unit)
                lo, hi = max(a, off), min(b, end)
                for q in range(lo, hi):
                    lines[ln][col + q - off] = " "
    return "\n".join("".join(l) for l in lines)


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
    "See [ref].\n\n[ref]: g.md\n\n<a href='h.md'>h</a> [ext](https://x.invalid/y.md)\n\n"
    "[unused]: u.md\n[^1]: n.md\n\n<a data-href='dh.md'>x</a>\n\n"
    "lone ` tick\n\n[k](k.md) and ` later\n\n"
    "```\n[no](fence.md)\n```\n<!-- [no](comment.md) -->\n\n`[no](span.md)` ![no](img.md)\n\n"
    "    [no](indented.md)\n\n<div>\n[no](htmlblock.md)\n</div>\n\n"
    "<!--\n```\n-->\n[m](m.md)\n"
)
_SAMPLE_WANT = {"a.md", "b.md", "c d.md", "e f.md", "g.md", "h.md", "k.md", "m.md"}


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
