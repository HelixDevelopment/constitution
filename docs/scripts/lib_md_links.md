# md_links.py — read the local link targets of a Markdown document

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T22:00:00Z |
| Status | active |

## Overview

A Python library, not a gate: it returns the link targets of a Markdown text and resolves a target to a
repository path. Standard library only.

## How it reads (revision 3)

One left-to-right pass in CommonMark order. The block structure is read first: block quotes, list items,
fenced code, indented code, HTML blocks, ATX and setext headings, thematic breaks, paragraphs and YAML
front matter. Each paragraph and heading is then read inline from left to right: backslash escapes, code
spans, autolinks, raw HTML, then links and images by the CommonMark bracket rules. Whichever construct
opens first wins. So a fence opener inside an HTML comment does not hide the link after the comment, and a
`<!--` inside a code span does not open a comment.

Revisions 1 and 2 removed carriers with regular expressions applied one after another (all fences, then all
comments, then all code spans). That order was wrong whenever two carriers overlapped, and each review round
found another overlap. Revision 3 replaces the strips; it does not add another rule to them.

## Forms read

- inline links `[t](dest)` and `[t](<dest>)`, with an optional title; a destination may hold balanced
  parentheses, backslash escapes and entity references, which are decoded;
- reference links `[t][label]`, `[label][]` and `[label]`, when the label has a definition `[label]: dest`
  anywhere in the document (also inside a block quote or a list item). The first definition of a label
  wins. A definition cannot interrupt a paragraph, and text after its destination or title voids it;
- `<a href=...>` in raw HTML, inline or in an HTML block, with the attribute read as HTML (so `data-href`
  and `title="x href=y"` are not an href; quoted and unquoted values are read).

Not links (carriers): fenced code (closed only by a bare fence of the same character and at least the
opening length; a backtick fence's info string may not hold a backtick), indented code, Markdown inside
an HTML block, HTML comments, code spans, images, escaped brackets, a link inside another link's text
(the inner one wins), footnote definitions, unused definitions, autolinks (they always carry a scheme) and
YAML front matter (a leading `---` block that reads as a YAML mapping; any other `---` block is ordinary
Markdown).

Fragments and queries are dropped, the target is percent-decoded, external schemes and in-page anchors are
skipped, and a leading `/` means repository-root relative.

## Oracle and tests

The reference is pandoc `-f gfm` (CommonMark 0.31.2 plus GFM); markdown-it-py 3.0.0 is the second
reference. `scripts/lib/test_md_links_differential.py` ([guide](test_md_links_differential.md)) holds 95
cases with the target sets both renderers produced, and checks the reader against them. The 16 divergence
classes found in review round 3 are each a case.

## Known limits

Each limit is named `L1`..`L8` in the module docstring and pinned by a case where a case can show it:
an HTML comment left open inside an HTML block does not hide later Markdown (L1); some empty-list-item edge
cases are not modelled (L2); GFM tables are read as paragraphs, which gives the same links (L3); the
CommonMark 0.31.2 comment syntax is followed, as pandoc does, while markdown-it 3.0.0 and cmark-gfm follow
the older one (L4); file names are kept byte for byte, while pandoc folds them to Unicode NFC (L5); lazy
continuation of a footnote body is not modelled (L6); entities are decoded in destinations, not in labels
(L7); front matter is recognised by a structural YAML mapping check, not a YAML parser, so invalid YAML
inside an indented or continued value is still dropped, and a top-level flow mapping is read as Markdown
(L8).

## Control needle

`self_test()` parses a fixed sample that holds every form and every carrier, including a fence opener
inside an HTML comment, and returns the problems. A caller treats a non-empty result as BLIND.

## API

`targets(text)`, `strip_carriers(text, kinds=None)` (kinds: `fence`, `indented`, `html`, `frontmatter`,
`code`, `rawhtml`; the default is all of them), `resolve(target, doc_dir, root)`, `dir_readme(path)`,
`self_test()`.

## Consumers

- `scripts/gates/cm_dir_index_lists_every_doc.sh` ([guide](cm_dir_index_lists_every_doc.md)).
- `scripts/gates/cm_readme_doc_entrypoint_complete.sh` still uses its own awk/grep reader (fences only);
  moving it to this library is follow-up FU-4 in `docs/qa/doclinks_followups_2026_12_09.md`.

## Last verified date

2026-12-09
