#!/usr/bin/env python3
"""test_md_links_differential.py — differential case set for scripts/lib/md_links.py.

Oracle (§11.4.245 DERIVED): what a reference CommonMark/GFM renderer links to.
Each case is a Markdown text and the set of `.md` / `.markdown` targets that
pandoc 3.11 `-f gfm` (CommonMark 0.31.2 + GFM; the primary reference) and
markdown-it-py 3.0.0 (`commonmark` + tables; the secondary reference) render
as `<a href>`. A stored pandoc set of None means pandoc refuses the document; the
markdown-it set then decides. The sets were captured from both renderers on 2026-12-09 and
are stored below, so the static half needs no renderer and always runs.

Two halves:
  static     the reader's target set must equal the stored pandoc set (or the
             stored reader set of a pinned known limit). Always runs.
  reference  each stored set is re-derived from the installed renderers and
             must still match (the oracle re-checked). When a renderer is not
             installed this half prints `REFERENCE-SKIP <renderer> <reason>`;
             a skip is never a pass of that half, and the static half still
             decides the exit code. No renderer is stubbed (§11.4.289).

Case ids: cNN are the round-3 review witnesses (wit/cNN, census classes);
vNN are the reviewer-mutant witnesses V1..V12 (round 3); nNN are forms added
in round 4; L* pin a known limit of the reader (the reader's set is stored
next to the renderers' sets, and the limit is named in md_links.py).

The 16 F4 divergence classes of review round 3, each handled (H) or pinned as
a limit (L) by the case named:
  c07/c09/c33 HTML block without blank line  H  c07, c09, c33
  c11 definition cannot interrupt a paragraph H  c11
  c12 definition followed by junk           H  c12
  c15 duplicate label, first wins           H  c15
  c16 escaped bracket                       H  c16
  c17 image is not a link                   H  c17
  c27 href inside another attribute         H  c27
  c37 backslash escape in a destination     H  c37
  c42 comment with -- inside (line start)   H  c42 (inline form: L4)
  c10 definition with a title               H  c10
  c13 definition inside a block quote       H  c13
  c14 definition in a list item indent 4    H  c14
  c22 tab-indented fence line               H  c22
  c25 <!-- inside a code span               H  c25
  c32 backtick fence info holds a backtick  H  c32
  c49 entity in a destination               H  c49
Reviewer mutants of round 3 on the reader, killed here: V1 v01_fence_close_info,
V2 v02_fence_indent2 / v02b_fence_indent2_blank, V3 v03b_two_inline_comments, V4
c29_label_fold, V7 v07_href_unquoted, V9 v09a_fence_in_comment /
v09b_comment_after_text, V11 v11_angle_dest (the gate-side mutants V5, V6,
V8, V10, V12 are killed by gate cases in cm_dir_index_lists_every_doc_mutation_test.sh).

Usage: python3 -I scripts/lib/test_md_links_differential.py [--lib <md_links.py>]
       [--static-only]
Exit: 0 every static case passed (and the reference half passed or was
      SKIPPED with a printed reason); 1 a case failed; 2 the test could not
      run (library missing or unloadable, bad arguments).
Side effects: none (pandoc is fed on stdin). Deps: python3; optional pandoc,
markdown-it-py for the reference half.
"""
import importlib.util
import os
import posixpath
import re
import shutil
import subprocess
import sys
import unicodedata
import urllib.parse
import html.parser

# (id, markdown, pandoc-gfm set, markdown-it set)
CASES = [
    ('L1_open_comment_block',
     '<div>\n<!--\n</div>\n\n[x](x.md)\n',
     [], []),
    ('L4_comment_double_dash',
     'x <!-- a -- [l](l.md) -->\n',
     [], ['l.md']),
    ('c01_indented_code',
     'Para.\n\n    [ic](ic.md)\n\nend [ok](ok.md)\n',
     ['ok.md'], ['ok.md']),
    ('c02_list_fence4',
     '- item\n\n    ```\n    [lf](lf.md)\n    ```\n\n- [ok](ok.md)\n',
     ['ok.md'], ['ok.md']),
    ('c03_list_fence2',
     '- item\n\n  ```\n  [lf2](lf2.md)\n  ```\n\n- [ok](ok.md)\n',
     ['ok.md'], ['ok.md']),
    ('c04_ordered_fence3',
     '1. item\n\n   ```\n   [of](of.md)\n   ```\n',
     [], []),
    ('c05_ordered_fence5',
     '10. item\n\n    ```\n    [of5](of5.md)\n    ```\n',
     [], []),
    ('c06_autolink',
     '<https://x.invalid/a.md> and <au.md> and <./au2.md>\n',
     [], []),
    ('c07_html_block_nolank',
     '<div>\n[hb](hb.md)\n</div>\n',
     [], []),
    ('c08_html_block_blank',
     '<div>\n\n[hbb](hbb.md)\n\n</div>\n',
     ['hbb.md'], ['hbb.md']),
    ('c09_details_noblank',
     '<details><summary>s</summary>\n[det](det.md)\n</details>\n',
     [], []),
    ('c10_refdef_title',
     '[r1]: r1.md "T"\n[r2]: r2.md\n  \'T2\'\n[r3]:\n  r3.md\n\n[r1] [r2] [r3]\n',
     ['r1.md', 'r2.md', 'r3.md'], ['r1.md', 'r2.md', 'r3.md']),
    ('c11_refdef_interrupts_para',
     'Some text\n[rp]: rp.md\n\nuse [rp]\n',
     [], []),
    ('c12_refdef_junk',
     '[rj]: rj.md junk\n\nuse [rj]\n',
     [], []),
    ('c13_refdef_blockquote',
     '> [rq]: rq.md\n\nuse [rq]\n',
     ['rq.md'], ['rq.md']),
    ('c14_refdef_list_indent4',
     '- item\n\n    [rl]: rl.md\n\nuse [rl]\n',
     ['rl.md'], ['rl.md']),
    ('c15_refdef_dup',
     '[d]: d1.md\n[d]: d2.md\n\nuse [d]\n',
     ['d1.md'], ['d1.md']),
    ('c16_escaped_bracket',
     '\\[e1](e1.md) and [e2\\](e2.md) and [e3]\\(e3.md)\n',
     [], []),
    ('c17_image',
     '![img](img.md) and [![b](b.png)](wrapped.md)\n',
     ['wrapped.md'], ['wrapped.md']),
    ('c18_table',
     '| a | b |\n|---|---|\n| [t](t.md) | `[tc](tc.md)` |\n',
     ['t.md'], ['t.md']),
    ('c19_headings',
     '# [h1](h1.md)\n\n[s1](s1.md)\n===\n\n#[h0](h0.md)\n',
     ['h0.md', 'h1.md', 's1.md'], ['h0.md', 'h1.md', 's1.md']),
    ('c20_crlf_span',
     'x `y\r\n\r\n[cr](cr.md) z`\r\n',
     ['cr.md'], ['cr.md']),
    ('c21_crlf_basic',
     '[a](crb.md)\r\n\r\n```\r\n[f](crf.md)\r\n```\r\n\r\n[r]: crr.md\r\n\r\nuse [r]\r\n',
     ['crb.md', 'crr.md'], ['crb.md', 'crr.md']),
    ('c22_tab_fence',
     '\t```\n[tf](tf.md)\n\t```\n',
     ['tf.md'], ['tf.md']),
    ('c23_tab_refdef',
     '\t[tr]: tr.md\n\nuse [tr]\n',
     [], []),
    ('c24_unicode',
     '[u](ü.md) [v](%C3%BCv.md) [w](café.md)\n',
     ['café.md', 'ü.md', 'üv.md'], ['café.md', 'ü.md', 'üv.md']),
    ('c25_comment_in_span',
     'Mark `<!--` start.\n\n[cs](cs.md)\n\nand `-->` end.\n',
     ['cs.md'], ['cs.md']),
    ('c26_fence_in_comment',
     '<!--\n```\n-->\n[fc](fc.md)\n\n```\n[fc2](fc2.md)\n',
     ['fc.md'], ['fc.md']),
    ('c27_href_in_attr',
     '<a title="x href=hx.md" href="hz.md">z</a>\n',
     ['hz.md'], ['hz.md']),
    ('c28_href_multiline',
     '<a\nhref="hm.md">m</a>\n',
     ['hm.md'], ['hm.md']),
    ('c29_label_fold',
     '[Foo  Bar][]\n\n[foo bar]: lf.md\n',
     ['lf.md'], ['lf.md']),
    ('c30_paren_dest',
     '[p](p(1).md) [q](q\\(2\\).md)\n',
     ['p(1).md', 'q(2).md'], ['p(1).md', 'q(2).md']),
    ('c31_bq_link',
     '> [bq](bq.md)\n',
     ['bq.md'], ['bq.md']),
    ('c32_fence_info_backtick',
     '```a`b\n[fi](fi.md)\n```\n',
     ['fi.md'], ['fi.md']),
    ('c33_pre_html',
     '<pre>\n[pre](pre.md)\n</pre>\n',
     [], []),
    ('c34_emph_code_text',
     '*[em](em.md)* and [`code`](ct.md) and [a `b](nb.md)`\n',
     ['ct.md', 'em.md'], ['ct.md', 'em.md']),
    ('c35_footnote_link',
     'Text[^1].\n\n[^1]: see [fn](fn.md) and fnplain.md\n',
     ['fn.md'], ['fn.md']),
    ('c36_dest_space',
     '[a](a b.md) [c](<c d.md>)\n',
     ['c d.md'], ['c d.md']),
    ('c37_backslash_dest',
     '[bs](a\\_b.md)\n',
     ['a_b.md'], ['a_b.md']),
    ('c38_frontmatter',
     '---\nlink: "[fm](fm.md)"\n---\n\n# T\n',
     [], ['fm.md']),
    ('c39_shortcut_in_text',
     '[lbl](inline.md)\n\n[lbl]: unusedref.md\n',
     ['inline.md'], ['inline.md']),
    ('c40_unclosed_fence',
     '[a](before.md)\n\n```\n[x](after.md)\n',
     ['before.md'], ['before.md']),
    ('c41_fence_close_info',
     '```\n[x](inside.md)\n```bash\n[y](still.md)\n```\n',
     [], []),
    ('c42_html_comment_inline_dash',
     '<!-- a -- b -->[hc](hc.md)\n',
     [], []),
    ('c43_link_in_link_text',
     '[a [b](inner.md) c](outer.md)\n',
     ['inner.md'], ['inner.md']),
    ('c44_ref_full_undef',
     '[t][nolabel] and [nolabel2]\n',
     [], []),
    ('c45_refdef_label_bracket_used_in_code',
     '`[cu]`\n\n[cu]: cu.md\n',
     [], []),
    ('c46_html_a_in_code_span',
     '`<a href="sp.md">`\n',
     [], []),
    ('c47_html_a_in_indented',
     '    <a href="ind.md">x</a>\n',
     [], []),
    ('c48_setext_code_span',
     '`\n[sx](sx.md)\n`\n',
     [], []),
    ('c49_entity_dest',
     '[en](en&#46;md)\n',
     ['en.md'], ['en.md']),
    ('c50_angle_in_refdef',
     '[ra]: <ra b.md> "t"\n\n[ra]\n',
     ['ra b.md'], ['ra b.md']),
    ('n01_inline_comment_multiline',
     'a <!-- x\n[h](h.md) -->\n[k](k.md)\n',
     ['k.md'], ['k.md']),
    ('n02_bq_fence',
     '> ```\n> [q](q.md)\n> ```\n\n[o](o.md)\n',
     ['o.md'], ['o.md']),
    ('n03_bq_lazy',
     '> para [x](x.md)\ncontinued [y](y.md)\n',
     ['x.md', 'y.md'], ['x.md', 'y.md']),
    ('n04_nested_list_fence',
     '- a\n  - b\n\n    ```\n    [nf](nf.md)\n    ```\n  - [c](c.md)\n',
     ['c.md'], ['c.md']),
    ('n05_setext_refdef',
     '[s]: s.md\n---\n\n[s]\n',
     ['s.md'], ['s.md']),
    ('n06_heading_closing_hashes',
     '## [h](h.md) ##\n',
     ['h.md'], ['h.md']),
    ('n07_code_span_backslash',
     '`\\`[x](x.md)\n',
     ['x.md'], ['x.md']),
    ('n08_escaped_backtick',
     '\\`[e](e.md)`\n',
     ['e.md'], ['e.md']),
    ('n09_refdef_multiline_label',
     '[foo\nbar]: fb.md\n\n[Foo Bar]\n',
     ['fb.md'], ['fb.md']),
    ('n10_html_type7_no_interrupt',
     'para\n<span>\n[s](s.md)\n',
     ['s.md'], ['s.md']),
    ('n11_html_type7_block',
     '<span>\n[s](s.md)\n',
     [], []),
    ('n12_tab_indented_code',
     '\t[t](t.md)\n',
     [], []),
    ('n13_empty_dest',
     '[e]() [f](<>)\n',
     [], []),
    ('n14_title_paren_newline',
     '[a](a.md\n"t")\n',
     ['a.md'], ['a.md']),
    ('n15_link_in_image_alt',
     '![x [y](y.md)](z.png) [w](w.md)\n',
     ['w.md'], ['w.md']),
    ('n16_shortcut_after_bracket',
     '[foo][bar]\n\n[foo]: f.md\n',
     [], []),
    ('n17_entity_href_html',
     '<a href="e&#46;md">e</a>\n',
     ['e.md'], ['e.md']),
    ('n18_list_lazy',
     '- item [i](i.md)\nlazy [l](l.md)\n',
     ['i.md', 'l.md'], ['i.md', 'l.md']),
    ('n19_ordered_interrupt',
     'para\n2. not a list [n](n.md)\n',
     ['n.md'], ['n.md']),
    ('n20_dest_nested_parens',
     '[p](a(b(c)).md)\n',
     ['a(b(c)).md'], ['a(b(c)).md']),
    ('v01_fence_close_info',
     '[a](a.md)\n\n```bash\nx\n```bash\n[b](b.md)\n```\n',
     ['a.md'], ['a.md']),
    ('v02_fence_indent2',
     '[a](a.md)\n\n  ```\n  [b](b.md)\n  ```\n',
     ['a.md'], ['a.md']),
    ('v02b_fence_indent2_blank',
     '[a](a.md)\n\n  ```\n\n  [b](b.md)\n\n  ```\n',
     ['a.md'], ['a.md']),
    ('v03_two_comments',
     '[a](a.md)\n\n<!-- one -->\n[b](b.md)\n<!-- two -->\n',
     ['a.md', 'b.md'], ['a.md', 'b.md']),
    ('v03b_two_inline_comments',
     '[a](a.md) <!-- one --> [b](b.md) <!-- two -->\n',
     ['a.md', 'b.md'], ['a.md', 'b.md']),
    ('v07_href_unquoted',
     '[a](a.md)\n<a href=b.md>B</a>\n',
     ['a.md', 'b.md'], ['a.md', 'b.md']),
    ('v09a_fence_in_comment',
     '[a](a.md)\n\n<!--\n```\n-->\n[b](b.md)\n\n```\n',
     ['a.md', 'b.md'], ['a.md', 'b.md']),
    ('v09b_comment_after_text',
     '[a](a.md)\n\nx <!--\n```\n-->\n[b](b.md)\n```\n',
     ['a.md'], ['a.md']),
    ('v11_angle_dest',
     '[a](a.md)\n[b](<b.md>)\n',
     ['a.md', 'b.md'], ['a.md', 'b.md']),
    ('f3a_shortcut_after_stray_bracket',
     'a][x]\n\n[x]: x.md\n',
     ['x.md'], ['x.md']),
    ('f3b_shortcut_after_escaped_bracket',
     '\\][x]\n\n[x]: x.md\n',
     ['x.md'], ['x.md']),
    ('f3c_shortcut_after_bracket_pair',
     '[y]][x]\n\n[x]: x.md\n',
     ['x.md'], ['x.md']),
    ('f3d_collapsed_after_stray_bracket',
     'a][x][]\n\n[x]: x.md\n',
     ['x.md'], ['x.md']),
    ('f3e_shortcut_after_image_and_bracket',
     '![i](i.png)][x]\n\n[x]: x.md\n',
     ['x.md'], ['x.md']),
    ('f6a_fm_scalar_is_markdown',
     '---\nSee [a](a.md) now\n---\n',
     ['a.md'], ['a.md']),
    ('f6b_fm_no_space_after_colon',
     '---\nk:[a](a.md)\n---\n',
     ['a.md'], ['a.md']),
    ('f6c_fm_not_yaml',
     '---\n[a](a.md)\n---\n\nT\n',
     None, ['a.md']),
    ('f6d_fm_junk_after_flow',
     '---\nk: [a](a.md)\n---\n',
     None, ['a.md']),
    ('f6e_fm_top_level_list',
     '---\n- [a](a.md)\n---\n',
     None, ['a.md']),
    ('f6f_fm_key_then_prose',
     '---\ntitle: t\nsee [a](a.md)\n---\n',
     None, ['a.md']),
    ('f6g_fm_mapping_nested',
     '---\na:\n  - "[a](a.md)"\nb: |\n  [b](b.md)\n---\n',
     [], ['a.md', 'b.md']),
    ('f6h_fm_mapping_list_at_key_indent',
     '---\ntags:\n- "[a](a.md)"\n# c\n"k k": v\n---\n',
     [], ['a.md']),
    ('f6i_fm_comment_only',
     '---\n# [a](a.md)\n---\n',
     [], ['a.md']),
]

# pinned known limits: the reader's own set where it deliberately differs from
# pandoc (the limit is named and explained in md_links.py)
READER_LIMITS = {
    "L1_open_comment_block": ["x.md"],
}


def norm(ts):
    out = set()
    for t in ts:
        t = t.strip()
        if t.startswith("<") and t.endswith(">"):
            t = t[1:-1]
        t = t.split("#", 1)[0].split("?", 1)[0]
        if not t or re.match(r"^[A-Za-z][A-Za-z0-9+.-]*:", t):
            continue
        t = posixpath.normpath(urllib.parse.unquote(t))
        if t.lower().endswith((".md", ".markdown")):
            out.add(unicodedata.normalize("NFC", t))
    return sorted(out)


class _A(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.h = []

    def handle_starttag(self, tag, attrs):
        if tag == "a":
            self.h.extend(v for k, v in attrs if k == "href" and v is not None)


def _hrefs(h):
    p = _A(); p.feed(h); p.close(); return p.h


def main(argv):
    lib = os.path.join(os.path.dirname(os.path.abspath(__file__)), "md_links.py")
    static_only = False
    i = 0
    while i < len(argv):
        if argv[i] == "--lib" and i + 1 < len(argv) and argv[i + 1]:
            lib = argv[i + 1]; i += 2
        elif argv[i] == "--static-only":
            static_only = True; i += 1
        else:
            print("usage: test_md_links_differential.py [--lib <md_links.py>] [--static-only]")
            return 2
    try:
        spec = importlib.util.spec_from_file_location("md_links_under_test", lib)
        md = importlib.util.module_from_spec(spec); spec.loader.exec_module(md)
    except Exception as e:  # the library is missing or broken: cannot run
        print("BLIND cannot load %s: %s" % (lib, e))
        return 2
    fail = 0
    ids = [c[0] for c in CASES]
    if len(ids) != len(set(ids)):
        print("FAIL duplicate case id"); fail = 1
    for cid, text, pandoc_set, mdit_set in CASES:
        # pandoc_set None: pandoc refuses the document (bad YAML metadata), so
        # the secondary reference decides
        want = READER_LIMITS.get(cid, mdit_set if pandoc_set is None else pandoc_set)
        try:
            got = norm(md.targets(text))
        except Exception as e:
            print("FAIL %s reader raised %s" % (cid, e)); fail = 1; continue
        if got != want:
            print("FAIL %s reader=%s want=%s" % (cid, got, want)); fail = 1
        else:
            print("PASS %s" % cid)
    # control needle for the static half: a case the reader must see
    if norm(md.targets("[n](needle.md)\n")) != ["needle.md"]:
        print("FAIL control needle not seen"); fail = 1
    if static_only:
        print("REFERENCE-SKIP all --static-only")
    else:
        refs = []
        if shutil.which("pandoc"):
            def pandoc(t):
                r = subprocess.run(["pandoc", "-f", "gfm", "-t", "html"],
                                   input=t.encode(), capture_output=True)
                if r.returncode == 64 and b"YAML" in r.stderr:
                    return None
                r.check_returncode()
                return norm(_hrefs(r.stdout.decode()))
            refs.append(("pandoc", 2, pandoc))
        else:
            print("REFERENCE-SKIP pandoc not installed")
        try:
            from markdown_it import MarkdownIt
            mi = MarkdownIt("commonmark").enable("table")
            refs.append(("markdown-it", 3, lambda t: norm(_hrefs(mi.render(t)))))
        except ImportError:
            print("REFERENCE-SKIP markdown-it not installed")
        for name, col, fn in refs:
            bad = 0
            for case in CASES:
                got = fn(case[1])
                if got != case[col]:
                    print("FAIL reference %s %s rendered=%s stored=%s" % (name, case[0], got, case[col]))
                    bad = 1
            print("%s reference %s %d cases" % ("FAIL" if bad else "PASS", name, len(CASES)))
            fail |= bad
    print("DIFFERENTIAL %s" % ("FAIL" if fail else "PASS"))
    return 1 if fail else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
