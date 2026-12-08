#!/usr/bin/env python3
#
# Purpose
#   The ONE Python implementation of "where does pi's YAML frontmatter start and end".
#   `backfill_md_metadata.py` and `doc_header_scaffold.py` both load this file (by its
#   path, beside themselves) instead of keeping their own copy of the rule. Two copies of
#   this rule drifted before: review round 2 of the 2026-12-08 frontmatter fix showed that
#   a change to the scaffold's copy (exact `---` closer, or no BOM strip) put the header
#   INSIDE pi's frontmatter again and no test noticed. One implementation removes that
#   class of defect by construction.
#
#   The rule, read from pi 1.8.0 `dist/utils/frontmatter.js` (extractFrontmatter):
#     1. strip ONE leading BOM (U+FEFF); a second BOM stays and the text then does not
#        start with `---`, so it has no frontmatter;
#     2. normalise `\r\n` and bare `\r` to `\n`;
#     3. the text has frontmatter when it STARTS WITH `---` (so `----` and `--- x` open);
#     4. it closes at the first later line that STARTS WITH `---` (`indexOf("\n---", 3)`,
#        a prefix match, so `--- # end` and `----` close it too);
#     5. no closing line means no frontmatter at all.
#   Lines are split on `\n` ONLY. Python's `str.splitlines()` also splits on U+2028,
#   U+2029, U+0085, form feed, vertical tab and FS/GS/RS; pi does not, so a
#   `description: a<U+2028>--- b` value would look like a closer to `splitlines()` and
#   the tools put their table inside pi's frontmatter (review round 2, finding S4).
#
#   Callers pass text read with Python's universal newlines (`open(path)` without
#   `newline=`), which performs step 2 exactly as pi does. The bump tool
#   (`doc_revision_bump.sh`) implements the same rule in awk; it cannot import this file.
#   `tests/testing/test_backfill_frontmatter.sh` (F30) runs one seeded corpus against
#   this module, both Python tools and the bump's awk program, with pi's real parser as
#   the reference when pi is installed.
#
# Usage
#   Library. Loaded with importlib from the tools' own directory. `python3
#   pi_frontmatter.py FILE` prints the 0-based closing-line index (0 = no frontmatter);
#   a diagnostic only.
#
# Inputs / Outputs
#   Strings and lists of lines in, integers out. No I/O except the diagnostic CLI.
#
# Side-effects
#   None.
#
# Dependencies
#   python3 (stdlib only).
#
# Cross-references
#   §11.4.61, §11.4.44, §11.4.227 (one mechanism per purpose), §11.4.276(C) (class closed,
#   not instance), scripts/testing/backfill_md_metadata.py,
#   scripts/testing/doc_header_scaffold.py, scripts/testing/doc_revision_bump.sh,
#   tests/testing/test_backfill_frontmatter.sh.
"""pi 1.8.0 frontmatter boundary, shared by the Python doc tools. See the block above."""

import sys

BOM = "﻿"

# Lines of the header window, counted from the first body line. doc_revision_bump.sh uses
# the same number in awk (HEADER_WINDOW=40); the corpus test pins the boundary in all tools.
HEADER_WINDOW = 40


def split_lines(text):
    """Split on `\\n` only, keeping the line ends (pi's line model; see the header)."""
    parts = text.split("\n")
    out = [part + "\n" for part in parts[:-1]]
    if parts[-1]:
        out.append(parts[-1])
    return out


def frontmatter_end(lines):
    """Index of the closing line of the leading frontmatter block, or 0 when there is none.

    `lines` come from split_lines() (or any `\\n`-only split, with or without line ends).
    Index 0 can never be a closing line, so 0 is unambiguous as "no frontmatter".
    """
    if not lines:
        return 0
    first = lines[0][1:] if lines[0].startswith(BOM) else lines[0]
    if not first.startswith("---"):
        return 0
    for i in range(1, len(lines)):
        if lines[i].startswith("---"):
            return i
    return 0


def body_start(lines):
    """Index of the first line after the frontmatter (0 when there is no frontmatter)."""
    end = frontmatter_end(lines)
    return end + 1 if end else 0


def header_window(lines, window=HEADER_WINDOW):
    """(start, end) of the header window: `window` lines from the first body line.

    `end` is exclusive and clipped to len(lines).
    """
    start = body_start(lines)
    return start, min(len(lines), start + window)


def _main(argv):
    if len(argv) != 1:
        sys.stderr.write("usage: pi_frontmatter.py FILE\n")
        return 2
    with open(argv[0], encoding="utf-8") as fh:
        print(frontmatter_end(split_lines(fh.read())))
    return 0


if __name__ == "__main__":
    sys.exit(_main(sys.argv[1:]))
