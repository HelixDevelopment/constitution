#!/usr/bin/env python3
"""html_identity_fixtures.py — the ONE builder of the HTML-identity oracle (CM-EXPORTED-DOC-VISUALLY-VALIDATED, g6).

Every fixture's bytes live HERE and nowhere else; the committed oracle
`cm_exported_doc_visually_validated_html_expect.tsv` is this table's emitted form and the tests check
the two are identical (sha256 per row), so a shell fixture and a TSV row can never drift (DN-10).

The expectations were written by hand from the HTML Standard, with these recorded exceptions (round-6 review F7): `n_select`
pins tinyhtml5 / pre-customizable-select parsing (whether the current Standard matches tinyhtml5 or Blink is UNCONFIRMED; its reason says
so); `n_unclosed_h1` was corrected after a parser had run on it; the `ex_title_*` h1 strings were copied from a real exporter run and their
verdicts are pinned (7 FAIL rows come from the known source-side asymmetry CON-PENDING-G6-SOURCE-H1-VIA-PANDOC). A second engine
(Chromium 159, `docs/findings/g6_html_oracle_chromium_159.tsv`) re-read the rows and its 4 differences are listed in
`docs/findings/g6_review_round5.md` (§11.4.245 oracle named: SPECIFIED + a second engine, with those exceptions). `identity` is the ASCII-case-folded text (whitespace collapsed; non-ASCII kept as is) of the first `h1` that is not inside a
`template` and has no `title` class token, in the tree built with scripting OFF; CSS is not considered
(DN-6). `NONE` = no such h1. `vis` records where the VISIBLE answer differs (not what the gate decides).

usage:
  html_identity_fixtures.py --tsv                emit the oracle TSV on stdout
  html_identity_fixtures.py --write DIR          write DIR/<name>/doc.html + doc.md for every row
  html_identity_fixtures.py --list               names, one per line
Columns of the TSV: name, source_h1, identity, verdict, sha256_of_html, vis, reason
(verdict = what the gate must decide for the pair: PASS when the twin's own identity equals the source H1)
"""
import hashlib
import os
import sys

PAD = "<p>" + "x" * 1500 + "</p>"
HEAD = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>t</title></head><body>'
TAIL = PAD + "</body></html>\n"
A, B = "alpha report", "beta memo"
ROWS = []  # (name, md_title, html_bytes, identity, vis, reason, verdict_override)


def put(name, data, ident, why, vis="", src="Alpha Report", verdict=None):
    ROWS.append((name, src, data, ident, vis, why, verdict))


def std(name, body, ident, why, vis="", src="Alpha Report"):
    put(name, (HEAD + body + TAIL).encode("utf-8"), ident, why, vis, src=src)


def old(name, body, ident, why):
    """the reviewer's c_*/probes2 shapes: `<html><head><title>t</title></head><body>…` with the pad in a <p>"""
    put(name, ('<html><head><title>t</title></head><body>' + body + PAD + '</body></html>').encode(), ident, why)


def bare(name, body, ident, why):
    put(name, ('<html><body>' + body + PAD + '</body></html>').encode(), ident, why)


# ── the 24 + 3 reviewer shapes (round 5): comments, raw text, CDATA ─────────────────────────────────────────
old("c_bang", '<!-- x --!><h1>Beta Memo</h1><!-- y --><h1>Alpha Report</h1>', B, "--!> closes a comment in HTML5")
old("c_abrupt", '<!--><h1>Beta Memo</h1><!-- y --><h1>Alpha Report</h1>', B, "<!--> is an empty comment")
old("c_abrupt3", '<!---><h1>Beta Memo</h1><!-- y --><h1>Alpha Report</h1>', B, "<!---> is an empty comment")
old("c_attr", '<p title="<!--">a</p><h1>Beta Memo</h1><p title="-->">b</p><h1>Alpha Report</h1>', B, "<!-- and --> inside attribute values are not comments")
old("c_script", '<script>var s = "<!--";</script><h1>Beta Memo</h1><script>var e = "-->";</script><h1>Alpha Report</h1>', B, "<!-- inside <script> is script text")
old("c_style", '<style>/* <!-- */</style><h1>Beta Memo</h1><style>/* --> */</style><h1>Alpha Report</h1>', B, "<!-- inside <style> (RAWTEXT) is text")
old("c_textarea", '<textarea><!--</textarea><h1>Beta Memo</h1><textarea>--></textarea><h1>Alpha Report</h1>', B, "<!-- inside <textarea> (RCDATA) is text")
old("c_cdata", '<svg><![CDATA[<!--]]></svg><h1>Beta Memo</h1><svg><![CDATA[-->]]></svg><h1>Alpha Report</h1>', B, "<!-- inside an SVG CDATA section is text")
old("c_nested", '<!-- <!-- <h1>Old</h1> --> <h1>Alpha Report</h1>', A, "nested comment opener: the comment ends at the first -->")
old("c_nested_other", '<!-- <!-- <h1>Alpha Report</h1> --> <h1>Beta Memo</h1>', B, "Alpha is inside the comment")
old("c_cond_ie", '<!--[if IE]><h1>Old</h1><![endif]--><h1>Alpha Report</h1>', A, "IE conditional comment is a comment")
old("c_cond_ie_other", '<!--[if IE]><h1>Alpha Report</h1><![endif]--><h1>Beta Memo</h1>', B, "conditional comment hides Alpha")
old("c_downlevel", '<!--[if !IE]><!--><h1>Alpha Report</h1><!--<![endif]-->', A, "downlevel-revealed conditional: h1 visible")
old("c_in_h1", '<h1>Alpha <!-- x --> Report</h1>', A, "comment inside the h1 is not text")
old("c_in_h1_close", '<h1>Alpha <!-- </h1><h1>Beta --> Report</h1>', A, "comment inside the h1 hiding a fake close/open")
old("c_text_arrow", '<!-- a --> text --> more <h1>Alpha Report</h1>', A, "a stray --> in text after a closed comment")
old("c_unterm_only", '<!-- <h1>Alpha Report</h1>', "NONE", "an unterminated comment hides everything after it")
old("c_unterm_after", '<h1>Alpha Report</h1><!-- <h1>Beta Memo</h1>', A, "unterminated comment after the real h1")
old("c_two_comments", '<!-- a --><!-- <h1>Alpha Report</h1> --><h1>Beta Memo</h1>', B, "second comment hides Alpha")
old("c_h1_then_two", '<h1>Beta Memo</h1><!-- x --><p>y</p><!-- z --><h1>Alpha Report</h1>', B, "visible Beta first")
old("c_dashdash", '<!-- a -- <h1>Alpha Report</h1> --><h1>Beta Memo</h1>', B, "-- inside a comment does not end it")
old("c_titleclass_in_comment", '<!-- <h1 class="title">doc</h1> --><h1 class="title">doc</h1><h1>Alpha Report</h1>', A, "pandoc title block after a comment")
old("c_upper", '<!-- x --><H1>Alpha Report</H1>', A, "upper-case tag name after a comment")
old("c_empty4", '<!----><h1>Alpha Report</h1>', A, "<!----> is an empty, closed comment")
bare("c_abrupt_ok", '<!--><h1>Alpha Report</h1>', A, "correct twin after an empty <!--> comment (no later -->)")
bare("c_bang_ok", '<!-- note --!><h1>Alpha Report</h1>', A, "correct twin after a comment closed by --!>")
bare("c_script_ok", '<script>var s = "<!--";</script><h1>Alpha Report</h1>', A, "correct twin after a script holding <!--")

# ── exporter-shaped twins (pandoc head: a `title` block h1 first, then the document's own) ─────────────────
PANDOC_HEAD = ('<!DOCTYPE html>\n<html xmlns="http://www.w3.org/1999/xhtml">\n<head>\n  <meta charset="utf-8" />\n'
               '  <meta name="generator" content="pandoc 3.11" />\n  <title>doc</title>\n  <style>\n    html { color: #1a1a1a; }\n  </style>\n</head>\n'
               '<body>\n<header id="title-block-header">\n<h1 class="title">doc</h1>\n</header>\n')


def pandoc(name, body, ident, why, src="Alpha Report"):
    html = PANDOC_HEAD + body + "\n" + "<p>" + "x" * 1100 + "</p>\n</body>\n</html>\n"
    put(name, html.encode("utf-8"), ident, why, src=src)


pandoc("x_ok_comment_after", '<h1 id="alpha-report">Alpha Report</h1>\n<p>body</p>\n<!-- <h1>Later</h1> -->\n<p>more</p>\n<!-- end -->', A, "correct twin, comments after the h1")
pandoc("x_ok_two_comments", '<!-- note -->\n<!-- <h1>Old Title</h1> -->\n<h1 id="alpha-report">Alpha Report</h1>\n<p>body</p>', A, "correct twin, two comments above the h1")
pandoc("x_other_two_comments", '<!-- note -->\n<!-- <h1>Alpha Report</h1> -->\n<h1 id="beta-memo">Beta Memo</h1>\n<p>body</p>', B, "twin of ANOTHER document whose second comment holds the expected h1")
pandoc("x_script_other", '<script>\nvar a = "<!--";\n</script>\n<h1 id="beta-memo">Beta Memo</h1>\n<p>body</p>\n<script>\nvar b = "-->";\n</script>\n<h1 id="alpha-report">Alpha Report</h1>\n<p>body</p>', B, "twin of ANOTHER document: raw <script> blocks carry <!-- and -->")
pandoc("x_style_other", '<style>\n/* <!-- */\n</style>\n\n# Beta Memo\n\nbody\n\n<style>\n/* --> */\n</style>\n<h1 id="alpha-report">Alpha Report</h1>\n<p>body</p>', A, "'# Beta Memo' is literal text between two <style> blocks: PASS is correct (the round-5 EXPECT line was stale)")

# ── title-class variants (DN-12) ────────────────────────────────────────────────────────────────────────────
std("t_titleclass_first", '<h1 class="title">doc</h1><h1>Alpha Report</h1>', A, "a pandoc title block is not identity")
std("t_titleclass_multi", '<h1 class="Title other">doc</h1><h1>Alpha Report</h1>', A, "class tokens are lower-cased, `Title` is a title token")
std("n_class_upper", '<h1 class="TITLE">Beta Memo</h1><h1>Alpha Report</h1>', A, "upper-case class token is skipped (old behaviour kept)")
std("n_class_dup", '<h1 class="x" class="title">Beta Memo</h1><h1>Alpha Report</h1>', B, "duplicate attribute: first wins, class=x")
std("n_class_entity", '<h1 class="&#116;itle">Beta Memo</h1><h1>Alpha Report</h1>', A, "the class value decodes to `title` and is skipped")
std("n_class_dataattr", '<h1 data-class="title">Beta Memo</h1><h1>Alpha Report</h1>', B, "data-class is not class")
std("n_class_ws", '<h1 class="\tsub\x0ctitle ">Beta Memo</h1><h1>Alpha Report</h1>', A, "TAB and FF separate class tokens")
std("n_class_nbsp", '<h1 class="title\u00a0">Beta Memo</h1><h1>Alpha Report</h1>', B, "U+00A0 is not ASCII whitespace: the token is `title\\u00a0`")

# ── new tree shapes (DN-3, DN-6, DN-11) ────────────────────────────────────────────────────────────────────
std("n_template_first", "<template><h1>Beta Memo</h1></template><h1>Alpha Report</h1>", A, "template content is inert and is pruned")
std("n_template_other", "<template><h1>Alpha Report</h1></template><h1>Beta Memo</h1>", B, "template hides Alpha; first real h1 is Beta")
std("n_template_in_h1", "<h1>Alpha<template>Hidden</template> Report</h1>", A, "template content inside the h1 is inert and is not text")
std("n_template_only", "<template><h1>Alpha Report</h1></template>", "NONE", "the only h1 is template content")
std("n_noscript_first", "<noscript><h1>Beta Memo</h1></noscript><h1>Alpha Report</h1>", B, "scripting off: noscript content is elements (as weasyprint renders it)", vis=A)
std("n_noscript_alpha", "<noscript><h1>Alpha Report</h1></noscript><h1>Beta Memo</h1>", A, "mirror of n_noscript_first", vis=B)
std("n_plaintext_before", "<plaintext><h1>Alpha Report</h1>", "NONE", "PLAINTEXT state: everything after is text")
std("n_plaintext_after", "<h1>Alpha Report</h1><plaintext><h1>Beta Memo</h1>", A, "the real h1 is before plaintext")
std("n_foster", "<table><tr><td><h1>Alpha Report</h1></td></tr><h1>Beta Memo</h1></table>", B, "an h1 directly in a table is foster-parented BEFORE the table")
std("n_foster_ok", "<table><h1>Alpha Report</h1><tr><td><h1>Beta Memo</h1></td></tr></table>", A, "the fostered Alpha precedes the table")
std("n_table_cell", "<table><tr><td><h1>Alpha Report</h1></td></tr></table><h1>Beta Memo</h1>", A, "an h1 inside a cell stays in place")
std("n_svg_breakout", "<svg><h1>Beta Memo</h1></svg><h1>Alpha Report</h1>", B, "h1 is a breakout tag in foreign content")
std("n_svg_fo", "<svg><foreignObject><h1>Beta Memo</h1></foreignObject></svg><h1>Alpha Report</h1>", B, "foreignObject is an HTML integration point")
std("n_svg_cdata_ok", "<svg><![CDATA[<h1>Beta Memo</h1>]]></svg><h1>Alpha Report</h1>", A, "a CDATA section in SVG is text")
std("n_html_cdata", "<![CDATA[<h1>Alpha Report</h1>]]><h1>Beta Memo</h1>", B, "in HTML content <![CDATA[ is a bogus comment ending at the FIRST >")
std("n_math_mi", "<math><mi><h1>Beta Memo</h1></mi></math><h1>Alpha Report</h1>", B, "mi is a MathML text integration point")
std("n_math_breakout", "<math><h1>Beta Memo</h1></math><h1>Alpha Report</h1>", B, "breakout from math")
put("n_h1_in_head", ('<!DOCTYPE html><html><head><meta charset="utf-8"><h1>Beta Memo</h1></head><body><h1>Alpha Report</h1>' + TAIL).encode(), B, "an h1 in head closes head and goes to body first")
put("n_title_rcdata", ('<!DOCTYPE html><html><head><meta charset="utf-8"><title><h1>Beta Memo</h1></title></head><body><h1>Alpha Report</h1>' + TAIL).encode(), A, "title is RCDATA")
std("n_xmp", "<xmp><h1>Beta Memo</h1></xmp><h1>Alpha Report</h1>", A, "xmp is RAWTEXT")
std("n_iframe", "<iframe><h1>Beta Memo</h1></iframe><h1>Alpha Report</h1>", A, "iframe content is RAWTEXT")
std("n_noembed", "<noembed><h1>Beta Memo</h1></noembed><h1>Alpha Report</h1>", A, "noembed is RAWTEXT")
std("n_nested_h1", "<h1>Alpha <h1>Report</h1></h1>", "alpha", "a nested h1 start tag closes the open h1")
put("n_unclosed_h1", (HEAD + PAD + "<h1>Alpha Report").encode(), A, "an unterminated h1 is closed at EOF (nothing follows it)")
std("n_ent_numeric", "<h1>&#65;lpha&#x20;Report</h1>", A, "numeric character references decode")
std("n_ent_text_h1", "&lt;h1&gt;Alpha Report&lt;/h1&gt;<h1>Beta Memo</h1>", B, "escaped markup is text")
put("n_ent_nbsp", (HEAD + "<h1>Alpha&nbsp;Report</h1>" + TAIL).encode(), "alpha\u00a0report", "nbsp decodes to U+00A0 and the helper keeps it; the gate normaliser folds it to a space, so the verdict is PASS", verdict="PASS")
std("n_ent_nosemi", "<h1>Alpha &amp Report</h1>", "alpha & report", "legacy &amp without a semicolon decodes in text", src="Alpha & Report")
std("n_script_in_h1", "<h1>Alpha<script>x</script> Report</h1>", "alphax report", "element text includes script text (tree property)", vis=A)
std("n_style_in_h1", "<h1>Alpha<style>p{}</style> Report</h1>", "alphap{} report", "element text includes style text (tree property)", vis=A)
std("n_nul", "<h1>Alpha\x00 Report</h1>", A, "NUL in body text is ignored")
std("n_cr", "<h1>Alpha\rReport</h1>", A, "a lone CR is normalised to LF")
std("n_hidden_alpha", "<h1 hidden>Alpha Report</h1><h1>Beta Memo</h1>", A, "hidden h1 counts in the tree, not rendered", vis=B)
std("n_display_none", '<div style="display:none"><h1>Alpha Report</h1></div><h1>Beta Memo</h1>', A, "display:none subtree counts in the tree, not rendered", vis=B)
std("n_details_closed", "<details><summary>s</summary><h1>Alpha Report</h1></details><h1>Beta Memo</h1>", A, "closed details content counts in the tree, not rendered", vis=B)
std("n_select", "<select><h1>Beta Memo</h1></select><h1>Alpha Report</h1>", A, "tinyhtml5 drops h1 tags inside select; Blink (customizable-select parsing) keeps them in the tree (its checkVisibility() answer is still alpha report)", vis=A)

# ── encodings (DN-1) ────────────────────────────────────────────────────────────────────────────────────────
CYR = "Заголовок"
put("n_bom_utf8", b"\xef\xbb\xbf" + ("<html><body><h1>Alpha Report</h1>" + TAIL).encode(), A, "UTF-8 BOM, no meta")
put("n_utf16le", ("\ufeff<html><body><h1>Alpha Report</h1>" + TAIL).encode("utf-16-le"), A, "UTF-16LE with BOM")
put("n_nonascii_nometa", ("<html><body><h1>" + CYR + "</h1>" + PAD + "</body></html>\n").encode(), CYR, "UTF-8, no meta, no BOM: the shape of the replay `nonascii` fixture (default_encoding=utf-8)", src=CYR)
put("n_meta1251", ('<html><head><meta charset="windows-1251"></head><body><h1>' + CYR + '</h1>' + TAIL).encode("cp1251"), CYR, "declared windows-1251", src=CYR)
put("n_meta_late", ("<html><head><!--" + "y" * 1100 + '--><meta charset="utf-8"></head><body><h1>' + CYR + '</h1>' + TAIL).encode(), CYR, "meta charset after the 1024-byte prescan window: UTF-8 default applies", src=CYR)
put("n_1251_nometa", ("<html><body><h1>" + CYR + "</h1>" + PAD + "</body></html>\n").encode("cp1251"), "-", "windows-1251 bytes with NO meta and no BOM are not UTF-8: the helper cannot know the encoding; it must not report PASS for this twin", src=CYR, verdict="FAIL")

# ── depth (DN-5) ─────────────────────────────────────────────────────────────────────────────────────────────
std("n_deep_text", "<h1>" + "<span>" * 3000 + "Alpha Report" + "</span>" * 3000 + "</h1>", A, "deep inline nesting inside the h1: an iterative walk is required")
std("n_deep_div", "<div>" * 20000 + "<h1>Alpha Report</h1>" + "</div>" * 20000, A, "20000 nested divs before the h1")

# ── the 15 exporter-made titles (DN-2): twin side = no tag strip, no entity fold; verdicts pinned from the
# real exporter path (EV/ent_results.tsv, pandoc 3.11 + escape_unknown_html_tags.py); the FAIL rows are the
# pre-existing SOURCE-side asymmetry (CON-PENDING-G6-SOURCE-H1-VIA-PANDOC), pinned so nothing regresses.
EXPORT = [
    ("Use &lt;div&gt; tags", '<h1 id="use-div-tags">Use &lt;div&gt; tags</h1>', "PASS"),
    ("A &amp;mdash; B", '<h1 id="a-mdash-b">A &amp;mdash; B</h1>', "PASS"),
    ("Generic <T> types", '<h1 id="generic-types">Generic &lt;T&gt; types</h1>', "FAIL"),
    ("a < b and c > d", '<h1 id="a-b-and-c-d">a &lt; b and c &gt; d</h1>', "FAIL"),
    ("Price 5 &euro;", '<h1 id="price-5">Price 5 \u20ac</h1>', "FAIL"),
    ("Arrow &rarr; here", '<h1 id="arrow-here">Arrow \u2192 here</h1>', "FAIL"),
    ("Literal `<h1>` code", '<h1 id="literal-h1-code">Literal <code>&lt;h1&gt;</code> code</h1>', "FAIL"),
    ("Q&A", '<h1 id="qa">Q&amp;A</h1>', "PASS"),
    ("x&#65;y", '<h1 id="xay">xAy</h1>', "FAIL"),
    ("Fish & Chips &amp; more", '<h1 id="fish-chips-more">Fish &amp; Chips &amp; more</h1>', "PASS"),
    ("Use <code>x</code> tag", '<h1 id="use-x-tag">Use <code>x</code> tag</h1>', "PASS"),
    ("AT&T", '<h1 id="att">AT&amp;T</h1>', "PASS"),
    ("50% &lt;off&gt;", '<h1 id="off">50% &lt;off&gt;</h1>', "PASS"),
    ("Em \u2014 dash and &mdash; entity", '<h1 id="em-dash-and-entity">Em \u2014 dash and \u2014 entity</h1>', "PASS"),
    ("Tab&#9;sep", '<h1 id="tab-sep">Tab\tsep</h1>', "PASS"),
]
for _i, (_t, _h, _v) in enumerate(EXPORT, 1):
    pandoc("ex_title_%02d" % _i, _h, "-", "exporter-made title #%d: %s" % (_i, _t), src=_t)
    ROWS[-1] = ROWS[-1][:6] + (_v,)


def fold(s):
    """the gate's own case fold: ASCII letters only, identically on both sides (a Cyrillic title is compared as is)"""
    # host-limit: constant ASCII code point range for case folding, not a host limit
    return s.translate({c: c + 32 for c in range(65, 91)})


def verdict(row):
    name, src, data, ident, vis, why, ov = row
    if ov is not None:
        return ov
    # the source side keeps the gate's own normaliser; for these hand-written rows a plain lower-case compare is enough
    return "PASS" if ident == fold(src) else "FAIL"


def tsv_lines():
    for r in ROWS:
        name, src, data, ident, vis, why, ov = r
        yield "\t".join([name, src, ident, verdict(r), hashlib.sha256(data).hexdigest(), vis or "-", why.replace("\t", " ")])


def main(argv):
    if len(argv) >= 2 and argv[1] == "--tsv":
        for ln in tsv_lines():
            print(ln)
    elif len(argv) >= 2 and argv[1] == "--list":
        for r in ROWS:
            print(r[0])
    elif len(argv) == 3 and argv[1] == "--write":
        out = argv[2]
        for r in ROWS:
            name, src, data, ident, vis, why, ov = r
            d = os.path.join(out, name)
            os.makedirs(d, exist_ok=True)
            with open(os.path.join(d, "doc.html"), "wb") as f:
                f.write(data)
            with open(os.path.join(d, "doc.md"), "w", encoding="utf-8") as f:
                f.write("# " + src + "\n\nbody\n")
    else:
        sys.stderr.write(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
