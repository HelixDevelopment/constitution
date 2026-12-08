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
#   This module does NOT perform step 2 itself: the two Python tools read their files with
#   Python's universal newlines (`open(path)` without `newline=`), which turns `\r\n` and a
#   bare `\r` into `\n` as pi does, and pass that text here. That read is part of the rule:
#   the test runs the corpus through each tool's real file read (F32), so a read without
#   universal newlines fails it.
#
#   The bump tool (`doc_revision_bump.sh`) cannot import this file. It carries steps 1, 3, 4
#   and 5 in awk (the marked PI_FM_AWK block), and it does NOT implement step 2: it refuses,
#   without writing, any file that holds a carriage return not followed by a line feed
#   (`pi_bare_cr`, same block), because pi would read that CR as a line break and awk does
#   not. A `\r\n` file is accepted: a `\r` at the end of a line moves no line start.
#
#   Pinned by `tests/testing/test_backfill_frontmatter.sh`: one seeded corpus (F30) against
#   this module, the tools' functions and the bump's awk block; the same corpus through each
#   tool's real read, write and command line (F32), checked with the text-level oracle and,
#   when pi is installed, pi's real parser; the window boundary in each tool (F27 bump, F28
#   backfill, F33 scaffold); the call sites (F31b: the bump's one `"$PI_FM_AWK"` call, every
#   tool's HEADER_WINDOW taken unchanged from this module).
#
# Usage
#   Library. Loaded with importlib from the tools' own directory. `python3
#   pi_frontmatter.py FILE` prints the 0-based closing-line index (0 = no frontmatter);
#   a diagnostic only.
#
# Inputs / Outputs
#   Strings and lists of lines in, integers or reason strings out. One writer, write_guarded():
#   both Python tools send every write through it (pinned by F31c), so no tool path can change
#   a byte of pi's frontmatter or replace a read-only document.
#
# Side-effects
#   write_guarded() replaces one file atomically (see its docstring); nothing else writes.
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

import os
import re
import shutil
import sys
import tempfile

BOM = "\ufeff"
TOC_HEADING = "## Table of contents"
# A §11.4.44 header line or §11.4.61 header row at column 0. Inside YAML frontmatter such a line
# is never valid YAML (a mapping line cannot start with `**` or `|`), so it is damage, not data.
_HEADER_AT_COL0 = re.compile(
    r"^(?:\*\*(?:Revision|Last modified):\*\*|\|[ \t]*(?:Revision|Last modified)[ \t]*\|)")

# Lines of the header window, counted from the first body line. doc_revision_bump.sh uses
# the same number in awk (HEADER_WINDOW=40). F31b checks that the bump's number equals this one
# and that both Python tools take this value unchanged; F27, F28 and F33 pin the boundary line.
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


def corrupt_frontmatter(lines):
    """A reason string when a header table, header line or ToC already sits INSIDE the
    frontmatter (the damage of commit 318e1ec5), else None.

    Every tool that writes a header MUST refuse such a file: adding a second header under the
    body H1 would hide the damage, and the duplicate would be bumped or normalised later. Tested
    as F25 (backfill) and F26g (scaffold). Matched: a `| Field | Value |` row (any indentation),
    a ToC heading (any case, any indentation), and a bold header line or header row at column 0,
    on any frontmatter line including the rest of the opener line after its first four characters.
    """
    end = frontmatter_end(lines)
    if not end:
        return None
    # pi's frontmatter text starts at character 4 of the opener line (slice(4, end)), so what
    # follows `----` on the opener line is frontmatter too and is checked as line 1.
    opener = lines[0][len(BOM):] if lines[0][:1] == BOM else lines[0]
    rows = [(0, opener[4:])] + list(enumerate(lines[1:end], start=1))
    for idx, line in rows:
        text = line.strip()
        if text == "| Field | Value |":
            return f"metadata table inside frontmatter, line {idx + 1}"
        if text.lower() == TOC_HEADING.lower():
            return f"table of contents inside frontmatter, line {idx + 1}"
        if _HEADER_AT_COL0.match(line):
            return f"header line inside frontmatter, line {idx + 1}"
    return None


class GuardError(Exception):
    """write_guarded() refused the write; the target was not touched."""


def write_guarded(path, old_text, new_text):
    """The ONE write path of the Python doc tools. Replace `path` with `new_text` only when the
    write cannot touch pi's frontmatter, else raise GuardError and write nothing.

    `old_text` is the text the tool read (universal newlines). Refused: a new text whose
    frontmatter lines (opener..closer, BOM included) or boundary differ from the old text's,
    including frontmatter appearing on a document that had none, and a target this process may
    not write (a read-only document is never replaced behind its owner's back). The write is
    atomic (temp file in the same directory, mode bits copied, os.replace onto the real path, so
    a symlinked document stays a symlink) and leaves no temp file. Tested as F35.
    """
    old_lines, new_lines = split_lines(old_text), split_lines(new_text)
    a, b = body_start(old_lines), body_start(new_lines)
    if a != b or old_lines[:a] != new_lines[:b]:
        raise GuardError("the new text would change pi's frontmatter; nothing written")
    target = os.path.realpath(path)
    if not os.access(target, os.W_OK):
        raise GuardError("not writable; nothing written")
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(target), prefix=".pi_frontmatter.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as fh:
            fh.write(new_text)
        shutil.copymode(target, tmp)
        os.replace(tmp, target)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def _main(argv):
    if len(argv) != 1:
        sys.stderr.write("usage: pi_frontmatter.py FILE\n")
        return 2
    with open(argv[0], encoding="utf-8") as fh:
        print(frontmatter_end(split_lines(fh.read())))
    return 0


if __name__ == "__main__":
    sys.exit(_main(sys.argv[1:]))
