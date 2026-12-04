#!/usr/bin/env python3
"""escape_unknown_html_tags.py -- escape non-HTML placeholder tags in generated HTML.

Purpose
-------
Pandoc passes any `<name ...>` found in Markdown through as a RAW HTML element.
The §11.4.60 documentation classes legitimately contain ANGLE-BRACKET
PLACEHOLDERS as literal text -- `<pid>`, `<uid>`, `<real uid>`, `<root>/x`,
`<N>`, `<CON-NNN>`, `<hash of ignored non-pycache files>`,
`<CANONICAL_PATCH_OPTS>`, `<eval>`, `<parent>`, `</dev/null` -- which are NOT
HTML. Exporting them verbatim produces invalid markup: an html linter reports
"Tag must be paired" / "Special characters must be escaped", and a browser
silently swallows the placeholder and everything it appears to nest. That is a
content-fidelity defect in a derived artefact: the export would say something
the source does not.

Measured 2026-12-04 before this helper existed: 63 such defects in
`docs/Issues.html`, 9 in `docs/Fixed.html`, 2 in `README.html` -- every one a
placeholder from the source Markdown, none a real element.

How it works (bounded + IDEMPOTENT -- both properties are load-bearing)
----------------------------------------------------------------------
The HTML is split into two kinds of region:

  * PROTECTED regions, reproduced byte for byte: an HTML comment, a doctype or
    processing instruction, and any tag whose element name is in the HTML5
    element set (with a bounded attribute grammar that cannot cross `<`, `>` or
    a newline). Real HTML the authors wrote is therefore preserved (e.g.
    README's `<img src="assets/helix-seal-512.png" ...>` block).
  * Every OTHER region: a literal `<` is escaped to `&lt;`. That turns
    `<pid>`, `<hash of ignored non-pycache files>`, `</dev/null` and `<N>`
    into text, and is what makes a second pass a NO-OP.

An earlier version matched ANY `<name ...>` and escaped it; because its
attribute grammar could span `<` and newlines, one match swallowed hundreds of
characters, a second pass then escaped a DIFFERENT region, and the filter was
not idempotent (measured: 1,157,934 -> 1,157,940 bytes on the second pass).
The exporter now asserts idempotency on every run, so that regression class
fails the export instead of shipping a drifting artefact.

Before escaping, an empty unknown pair `<pid></pid>` is collapsed to `<pid>`
so a placeholder renders once instead of twice.

It never modifies the source `.md` (which stays the source of truth, §11.4.60).

Usage
-----
    escape_unknown_html_tags.py < input.html > output.html
    escape_unknown_html_tags.py input.html > output.html
    escape_unknown_html_tags.py --self-test          # golden-good/bad/negative-control
    escape_unknown_html_tags.py --help

Inputs
    HTML on stdin or in the single path argument.

Outputs
    The same HTML on stdout with non-HTML placeholders escaped. Exit 0 on success.

Side-effects
    None: read-only on the input, stdout only, never writes a file in place.

Dependencies
    python3 (stdlib only: re, sys).

Cross-references
    Constitution.md §11.4.60 (the class set), §11.4.222 (honest export wave),
    §11.4.6 (no fake artefacts), §11.4.201 (a null result is not evidence --
    the --self-test fixtures make both directions observable, including a
    non-idempotence fixture).
    scripts/testing/export_docs_formats.sh (its only caller).
    docs/scripts/export_docs_formats.md, docs/notes/export-toolchain.md.

Exit codes
    0 success · 1 the --self-test failed · 2 usage error.

Classification: universal (§11.4.17).
"""

from __future__ import annotations

import re
import sys

# The HTML5 element set (WHATWG). A tag whose name is not here is treated as a
# literal placeholder from the source Markdown, not markup.
_HTML5_ELEMENT_TEXT = """
a abbr address area article aside audio b base bdi bdo blockquote body br
button canvas caption cite code col colgroup data datalist dd del details
dfn dialog div dl dt em embed fieldset figcaption figure footer form h1 h2
h3 h4 h5 h6 head header hgroup hr html i iframe img input ins kbd label
legend li link main map mark menu meta meter nav noscript object ol
optgroup option output p param picture pre progress q rp rt ruby s samp
script section select slot small source span strong style sub summary sup
table tbody td template textarea footer th thead time title tr track u ul
var video wbr
"""
HTML5_ELEMENTS = frozenset(_HTML5_ELEMENT_TEXT.split())

# A single attribute grammar shared by both expressions below: a quoted value
# (which may contain '>') or an unquoted run. It can never cross '<' or '>' so a
# match can never swallow neighbouring text -- that is what made the first
# version non-idempotent.
_ATTRS = r"""(?:"[^"<]*"|'[^'<]*'|[^<>"'])*"""

# Every candidate tag: name + a bounded attribute grammar. The grammar allows
# NEWLINES (pandoc emits multi-line tags such as "<h1\nid=\"x\">") but never
# '<' or '>', so a match can never swallow neighbouring text -- the property
# whose absence made the first version non-idempotent.
_TAG_RE = re.compile(
    r"<(?P<close>/?)(?P<name>[A-Za-z][A-Za-z0-9]*)" + _ATTRS + r"(?P<selfclose>/?)>",
    re.DOTALL,
)
_COMMENT_RE = re.compile(r"<!--.*?-->", re.DOTALL)
_DECL_RE = re.compile(r"<[!?][^<>]*>", re.DOTALL)

# Elements that never have a closer, and elements whose CONTENT is not markup.
_VOID = frozenset(("area", "base", "br", "col", "embed", "hr", "img", "input",
                   "link", "meta", "param", "source", "track", "wbr"))
_RAW_TEXT = frozenset(("script", "style", "textarea", "title"))


# A bare '&' that does NOT begin an entity reference. Existing entities
# (&lt; &gt; &amp; &#39; &quot; ...) produced by pandoc MUST survive untouched,
# which is what makes escaping idempotent and keeps <code>/<pre>/<style>
# content intact.
_BARE_AMP_RE = re.compile(r"&(?![A-Za-z][A-Za-z0-9]*;|#\d+;|#[xX][0-9A-Fa-f]+;)")


def _escape_text(text: str) -> str:
    """Escape the three text-level specials, entity-aware.

    Idempotent: '&' becomes '&amp;' only when it does not already start an
    entity, and neither '&lt;' nor '&gt;' contains a raw '<' or '>', so a second
    pass is a byte-identical no-op (asserted by the exporter on every run and by
    the --self-test idempotence fixtures).
    """
    return _BARE_AMP_RE.sub("&amp;", text).replace("<", "&lt;").replace(">", "&gt;")


# `<pid></pid>` -> `<pid>`: a placeholder must render once, not twice.
_EMPTY_PAIR_RE = re.compile(r"<(?P<name>[A-Za-z][A-Za-z0-9]*)></(?P=name)>")


def _is_known(name: str) -> bool:
    return name.lower() in HTML5_ELEMENTS


def _collapse_empty_unknown_pairs(html: str) -> str:
    for _ in range(5):  # nested leftovers resolve in a few passes
        before = html
        html = _EMPTY_PAIR_RE.sub(
            lambda m: m.group(0) if _is_known(m.group("name")) else f"<{m.group('name')}>",
            html,
        )
        if html == before:
            break
    return html


def _render(html: str, force_escape: set[int]) -> tuple[str, set[int]]:
    """One walk. Returns (output, positions whose known tag is unbalanced).

    A KNOWN element name is not proof of markup: the source Markdown writes
    `refs/remotes/<r>/<b>` as literal text, where `<b>` is a valid HTML name used
    as a placeholder. Protection is therefore BALANCE-AWARE -- a known tag is
    kept only while it pairs up; one that ends up unmatched (an open never
    closed, or a closer that meets a different open) is escaped as text on the
    next pass, and the loop below repeats until nothing is left unbalanced.
    """
    pieces: list[str] = []
    unbalanced: set[int] = set()
    stack: list[tuple[str, int]] = []
    pos = 0
    while pos < len(html):
        lt = html.find("<", pos)
        if lt < 0:
            pieces.append(_escape_text(html[pos:]))
            break
        # A comment / doctype / processing instruction is always reproduced.
        construct = _COMMENT_RE.match(html, lt) or _DECL_RE.match(html, lt)
        if construct:
            pieces.append(_escape_text(html[pos:lt]))
            pieces.append(construct.group(0))
            pos = construct.end()
            continue
        match = _TAG_RE.match(html, lt)
        if not match:
            pieces.append(_escape_text(html[pos : lt + 1]))
            pos = lt + 1
            continue
        pieces.append(_escape_text(html[pos:lt]))
        raw = match.group(0)
        name = match.group("name").lower()
        closing = match.group("close") == "/"
        selfclose = match.group("selfclose") == "/"

        if not _is_known(name) or lt in force_escape:
            pieces.append(_escape_text(raw))
            pos = match.end()
            continue

        if closing:
            if stack and stack[-1][0] == name:
                stack.pop()
                pieces.append(raw)
            else:
                # A closer that meets a different open: the intervening opens are
                # unbalanced placeholders; escape the closer's partners, not it.
                match_idx = next((i for i in range(len(stack) - 1, -1, -1) if stack[i][0] == name), None)
                if match_idx is None:
                    pieces.append(_escape_text(raw))  # no open at all: placeholder
                else:
                    for _, open_pos in stack[match_idx + 1 :]:
                        unbalanced.add(open_pos)
                    del stack[match_idx:]
                    pieces.append(raw)
            pos = match.end()
            continue

        pieces.append(raw)
        pos = match.end()
        if name in _RAW_TEXT and not selfclose:
            closer = re.compile(rf"</{name}\s*>", re.IGNORECASE)
            cmatch = closer.search(html, pos)
            if cmatch:  # content is not markup: reproduce it verbatim
                pieces.append(html[pos : cmatch.start()])
                pieces.append(cmatch.group(0))
                pos = cmatch.end()
            continue
        if not selfclose and name not in _VOID:
            stack.append((name, lt))

    for _, open_pos in stack:  # opens never closed
        unbalanced.add(open_pos)
    return "".join(pieces), unbalanced


def escape_unknown_tags(html: str) -> str:
    html = _collapse_empty_unknown_pairs(html)
    force: set[int] = set()
    out = html
    for _ in range(5):
        out, unbalanced = _render(html, force)
        if not unbalanced:
            return out
        force |= unbalanced
    return out


# --- self-test fixtures (§11.4.201(1): prove BOTH directions) ---------------
_CASES: tuple[tuple[str, str, str], ...] = (
    (
        "golden-good: placeholders escaped",
        "<p>Use <pid> and <real uid> and <N> and <CON-NNN> here.</p>\n",
        "<p>Use &lt;pid&gt; and &lt;real uid&gt; and &lt;N&gt; and &lt;CON-NNN&gt; here.</p>\n",
    ),
    (
        "golden-bad-carrier: real HTML kept, unknown pair collapsed then escaped",
        '<p>Keep <img src="a.png"> and <a href="x>y">l</a> and <pid></pid>.</p>\n',
        '<p>Keep <img src="a.png"> and <a href="x>y">l</a> and &lt;pid&gt;.</p>\n',
    ),
    (
        "golden-bad: a greedy-looking descriptive placeholder does not swallow neighbours",
        "<p>a <hash of ignored non-pycache files> b <em>c</em> d</p>\n",
        "<p>a &lt;hash of ignored non-pycache files&gt; b <em>c</em> d</p>\n",
    ),
    (
        "golden-bad: a bare '</dev/null' with no closing '>' is escaped, not matched",
        "<p>stdin </dev/null here <code>x</code></p>\n",
        "<p>stdin &lt;/dev/null here <code>x</code></p>\n",
    ),
    (
        "doctype and comments are preserved",
        "<!DOCTYPE html>\n<!-- a <b> comment -->\n<p>x</p>\n",
        "<!DOCTYPE html>\n<!-- a <b> comment -->\n<p>x</p>\n",
    ),
    (
        "golden-bad regression: a MULTI-LINE known tag is preserved, not escaped",
        '<h1\nid="x">T</h1>\n<img\nsrc="a.png" />\n',
        '<h1\nid="x">T</h1>\n<img\nsrc="a.png" />\n',
    ),
    (
        "negative-control: clean input unchanged",
        "<p>nothing to escape here</p>\n",
        "<p>nothing to escape here</p>\n",
    ),
)


def _self_test() -> int:
    failures = 0
    for label, src, want in _CASES:
        got = escape_unknown_tags(src)
        if got == want:
            print(f"self-test PASS: {label}")
        else:
            failures += 1
            print(f"self-test FAIL: {label}\n  want: {want!r}\n  got:  {got!r}")
        # IDEMPOTENCE is the property the first version lacked: a second pass
        # over the output MUST be byte-identical.
        twice = escape_unknown_tags(got)
        if twice == got:
            print(f"self-test PASS: idempotent ({label})")
        else:
            failures += 1
            print(f"self-test FAIL: not idempotent ({label})\n  once: {got!r}\n  twice:{twice!r}")
    if failures:
        print(f"self-test: {failures} failure(s)")
        return 1
    print(f"self-test: PASS ({len(_CASES)} cases + idempotence)")
    return 0


def main(argv: list[str]) -> int:
    args = argv[1:]
    if args and args[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    if args and args[0] == "--self-test":
        return _self_test()
    if len(args) > 1:
        sys.stderr.write("escape_unknown_html_tags: at most one input path\n")
        return 2
    if args:
        try:
            with open(args[0], encoding="utf-8", errors="replace") as handle:
                html = handle.read()
        except OSError as exc:
            sys.stderr.write(f"escape_unknown_html_tags: {exc}\n")
            return 2
    else:
        html = sys.stdin.read()
    sys.stdout.write(escape_unknown_tags(html))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
