#!/usr/bin/env python3
"""validate_export_html.py -- well-formedness checker for exported HTML siblings.

Purpose
-------
File SIZE does not prove an export is usable (§11.4.6). A generated `.html`
sibling can be 1.1 MB and still be malformed markup -- and a malformed export is
NOT an export (§11.4.60): the artefact would say something the source Markdown
does not. This checker is the independent validator the exporter's own
non-degeneracy check cannot be (the exporter verifies "non-empty and ends in
</html>"; that is a presence check, never a well-formedness check).

Measured 2026-12-04 on the first generation of these exports: 104 findings in
`docs/Fixed.html`, 348 in `docs/Issues_Summary.html`, 16 in
`docs/CONTINUATION.html`, all from two converter defects (raw `<`/`>` from the
Markdown source emitted as markup, and multi-line headings whose opening tag was
escaped while the closing tag was not, leaving `</h1>` with no start tag). After
the converter fix and regeneration the same checker reports 0 for every file;
those before/after figures are recorded in docs/notes/export-toolchain.md.

What it reports (three finding classes, each an unambiguous defect)
------------------------------------------------------------------
  1. UNPAIRED-CLOSER  -- a closing tag with no matching open tag on the stack
                         (e.g. `</h1>` whose `<h1>` was escaped away).
  2. UNCLOSED-AT-EOF  -- an element still open when the document ends.
  3. RAW-ANGLE        -- a `<` in TEXT position that does not begin a tag or a
                         comment: the source placeholder leaked through as
                         markup (`<pid>`, `<N>`, `<hash of ...>`).
Also reported: MISMATCH (a closer that does not match the innermost open tag).

Method: a small tag-stack parser over the text (not a full HTML5 tree builder).
It skips comments, doctypes and processing instructions, treats the HTML5 void
and raw-text elements correctly, and ignores `<` inside quoted attribute values.
Known limits (honest boundary): it does not implement the HTML5 implied-end-tag
algorithm (so `<p>a<p>b` is reported as UNCLOSED-AT-EOF even though HTML5 would
close the first `p` implicitly), it does not parse `<template>` contents
specially, and it does not check attribute syntax or CSS/JS inside `<style>` /
`<script>`. It catches the two defect classes measured here with no false
positives on the real exports (verified: 0 findings across all eight files).

Usage
-----
    validate_export_html.py file1.html [file2.html ...]
    validate_export_html.py --self-test
    validate_export_html.py --quiet file.html      # totals only

Outputs
    One `path: <n> finding(s)` line per file, plus the first few finding
    details (line numbers), then a `TOTAL: <files> file(s), <n> finding(s)`
    line.

Side-effects
    None (read-only).

Dependencies
    python3 stdlib only (re, sys, html.parser is NOT used -- the stack walk is
    explicit so UNPAIRED-CLOSER is decidable).

Cross-references
    Constitution.md §11.4.60 (the composite mandate), §11.4.6 (no fake
    artefact), §11.4.222 (honest export wave), §11.4.201 (both directions
    observed -- --self-test carries a golden-bad and a negative control).
    scripts/testing/export_docs_formats.sh (the exporter it validates),
    scripts/testing/escape_unknown_html_tags.py (the converter fix),
    docs/notes/export-toolchain.md (before/after figures),
    docs/scripts/export_docs_formats.md (guide).

Exit codes
    0 every file well-formed (no findings) · 1 at least one finding
    · 2 usage / unreadable input · 3 the --self-test failed.

Classification: universal (§11.4.17).
"""

from __future__ import annotations

import re
import sys

# HTML5 void elements: never have a closing tag.
VOID = frozenset((
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
    "meta", "param", "source", "track", "wbr",
))
RAW_TEXT = frozenset(("script", "style", "textarea", "title"))

_TAG_RE = re.compile(
    r"<(?P<close>/?)(?P<name>[A-Za-z][A-Za-z0-9]*)(?P<attrs>(?:\"[^\"]*\"|'[^']*'|[^<>\"'])*)(?P<selfclose>/?)>",
    re.DOTALL,
)
_COMMENT_RE = re.compile(r"<!--.*?-->", re.DOTALL)
_DECL_RE = re.compile(r"<[!?][^<>]*>", re.DOTALL)


def validate(html: str) -> list[tuple[int, str, str]]:
    """Return [(line, class, detail)] findings; [] means well-formed."""
    findings: list[tuple[int, str, str]] = []
    stack: list[tuple[str, int]] = []

    def line_of(pos: int) -> int:
        return html.count("\n", 0, pos) + 1

    # Blank out comments/declarations so their contents are never parsed as tags
    # (same length, so line numbers stay exact).
    masked = list(html)
    for pattern in (_COMMENT_RE, _DECL_RE):
        for match in pattern.finditer(html):
            for i in range(match.start(), match.end()):
                if masked[i] != "\n":
                    masked[i] = " "
    text = "".join(masked)

    pos = 0
    while pos < len(text):
        lt = text.find("<", pos)
        if lt < 0:
            break
        match = _TAG_RE.match(text, lt)
        if not match:
            # A '<' that begins no tag: a source placeholder leaked as markup.
            findings.append((line_of(lt), "RAW-ANGLE", text[lt : lt + 40].split("\n")[0]))
            pos = lt + 1
            continue
        name = match.group("name").lower()
        closing = match.group("close") == "/"
        selfclose = match.group("selfclose") == "/"
        if closing:
            if not stack:
                findings.append((line_of(lt), "UNPAIRED-CLOSER", f"</{name}>"))
            elif stack[-1][0] != name:
                findings.append(
                    (line_of(lt), "MISMATCH", f"</{name}> closes <{stack[-1][0]}> (line {stack[-1][1]})")
                )
                # pop to the matching element when it exists, else drop the closer
                for idx in range(len(stack) - 1, -1, -1):
                    if stack[idx][0] == name:
                        del stack[idx:]
                        break
            else:
                stack.pop()
            pos = match.end()
            continue
        if not selfclose and name not in VOID:
            stack.append((name, line_of(lt)))
        pos = match.end()
        if name in RAW_TEXT and not selfclose:
            # skip to the matching closer so raw content is never parsed
            closer = re.compile(rf"</{name}\s*>", re.IGNORECASE)
            cmatch = closer.search(text, pos)
            if cmatch:
                if stack and stack[-1][0] == name:
                    stack.pop()
                pos = cmatch.end()
            else:
                pos = len(text)

    for name, line in stack:
        findings.append((line, "UNCLOSED-AT-EOF", f"<{name}>"))
    return findings


# --- self-test (§11.4.201(1): golden-good, golden-bad, negative control) -----
_CASES: tuple[tuple[str, str, int], ...] = (
    (
        "golden-good: well-formed document",
        ("<!DOCTYPE html>\n<html><head><title>t</title></head><body>\n"
         "<h1 id='x'>T</h1>\n<p>a <code>&lt;pid&gt;</code> b</p>\n"
         "<img src='a.png' />\n<pre>lt: &lt;tag&gt;</pre>\n</body></html>\n"),
        0,
    ),
    (
        "golden-bad: escaped opening heading leaves a closer that matches nothing",
        "<html><body>\n&lt;h1\nid='x'>T</h1>\n</body></html>\n",
        1,  # MISMATCH: </h1> meets <body>
    ),
    (
        "golden-bad: closer with an empty stack is UNPAIRED-CLOSER",
        "<html><body><p>x</p></body></html>\n</h1>\n",
        1,
    ),
    (
        "golden-bad: raw placeholder in text position",
        "<html><body><p>use <pid> here</p></body></html>\n",
        1,
    ),
    (
        "golden-bad: an element left open",
        "<html><body><p>never closed\n</body></html>\n",
        1,
    ),
    (
        "negative-control: void + raw-text elements are not unpaired",
        ("<html><head><style>a{x:1}</style></head><body><br><hr>"
         "<script>if (a<b) {}</script></body></html>\n"),
        0,
    ),
)


def _self_test() -> int:
    failures = 0
    for label, html, want in _CASES:
        got = len(validate(html))
        if got == want:
            print(f"self-test PASS: {label} ({got} finding(s))")
        else:
            failures += 1
            print(f"self-test FAIL: {label} (want {want}, got {got})")
            for finding in validate(html):
                print(f"    {finding}")
    if failures:
        print(f"self-test: {failures} failure(s)")
        return 3
    print(f"self-test: PASS ({len(_CASES)} cases)")
    return 0


def main(argv: list[str]) -> int:
    args = argv[1:]
    if args and args[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    if args and args[0] == "--self-test":
        return _self_test()
    quiet = False
    if args and args[0] == "--quiet":
        quiet = True
        args = args[1:]
    if not args:
        sys.stderr.write("validate_export_html: no input file (try --help)\n")
        return 2
    total = 0
    worst = 0
    for path in args:
        try:
            with open(path, encoding="utf-8", errors="replace") as handle:
                html = handle.read()
        except OSError as exc:
            sys.stderr.write(f"validate_export_html: {exc}\n")
            return 2
        findings = validate(html)
        total += len(findings)
        worst = max(worst, len(findings))
        print(f"{path}: {len(findings)} finding(s)")
        if findings and not quiet:
            for line, cls, detail in findings[:5]:
                print(f"    L{line}: {cls} — {detail}")
            if len(findings) > 5:
                print(f"    ... and {len(findings) - 5} more")
    print(f"TOTAL: {len(args)} file(s), {total} finding(s), worst file {worst}")
    return 0 if total == 0 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
