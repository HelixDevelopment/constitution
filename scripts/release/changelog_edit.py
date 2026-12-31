#!/usr/bin/env python3
"""CHANGELOG surgery for the release engine — promote a release and open the next cycle.

Why this exists (measured 2026-12-04): `scripts/release/tag_and_release.sh` refuses to tag unless the FIRST
`## ` heading of the tagged CHANGELOG starts with the tag. The Constitution's changelog keeps older prose
above its release headings, so a promotion that edits the heading "wherever the Unreleased heading happens
to be" leaves an older release first and the tagger refuses. This tool guarantees the structure the tagger
requires, and is idempotent so a re-run after a partial failure cannot duplicate a heading.

Usage:
    changelog_edit.py promote  <changelog> <tag> <label> <handover-tag> <date>
    changelog_edit.py handover <changelog> <handover-tag> <date>

`promote` collapses the bodies of any existing `## <tag>` and `## Unreleased` sections into ONE release
section placed as the first `## ` heading, and puts the next-cycle `## Unreleased` section immediately after
it so the tag remains first.

`handover` ensures exactly one `## Unreleased` section naming <handover-tag>, placed immediately after the
first `## ` heading (the release). It rewrites a heading that names a different version and never adds a
second one.

Exit: 0 written (or already correct), 1 nothing to do, 2 usage/IO error.
"""
import os
import re
import sys

HEADING = re.compile(r"^## (?!#)")
OWN_PREFIXES = ("Unreleased",)       # heading families this tool owns; everything else is left alone
RELEASE_HEAD = re.compile(r"^[A-Za-z0-9]")   # a release heading starts with the tag/version text


def safe_path(path, *, writing):
    """Refuse a path that escapes its own directory or is not a regular file.

    The path arrives on the command line from the release engine, not from user input, but validating it
    keeps this tool from being usable as a write primitive if it is ever called with an untrusted value.
    """
    if ".." in path.split("/"):
        raise OSError(f"refusing a path containing '..': {path}")
    if writing:
        parent = path.rsplit("/", 1)[0] if "/" in path else "."
        if not os.path.isdir(parent):
            raise OSError(f"parent directory does not exist: {parent}")
    elif not os.path.isfile(path):
        raise OSError(f"not a regular file: {path}")
    return path


def split(path):
    """(preamble lines, [(heading line, body lines)]) by `## ` headings."""
    safe_path(path, writing=False)
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            lines = fh.read().splitlines()
    except OSError as exc:
        raise OSError(f"cannot read {path}: {exc}") from exc
    pre, sections, cur = [], [], None
    for ln in lines:
        if HEADING.match(ln):
            cur = (ln, [])
            sections.append(cur)
        elif cur is None:
            pre.append(ln)
        else:
            cur[1].append(ln)
    return pre, sections


def write(path, pre, sections):
    out = list(pre)
    for head, body in sections:
        out.append(head)
        out.extend(body)
    while out and out[-1].strip() == "":
        out.pop()
    safe_path(path, writing=True)
    try:
        with open(path, "w", encoding="utf-8") as fh:
            fh.write("\n".join(out) + "\n")
    except OSError as exc:
        raise OSError(f"cannot write {path}: {exc}") from exc


def trim(body):
    while body and body[0].strip() == "":
        body.pop(0)
    while body and body[-1].strip() == "":
        body.pop()
    return body


def heading_is(rest, name):
    """True only when the heading text IS `name`: equal, or `name` then whitespace then a separator
    (em/en dash, hyphen, or an opening parenthesis). A `name-pre-2` / `nameish` suffix is a DIFFERENT heading."""
    if not rest.startswith(name):
        return False
    tail = rest[len(name):]
    return tail == "" or (tail[0].isspace() and (tail.strip() == "" or tail.strip()[0] in "—–-("))


def names_section(head, tag):
    # `## <tag> — date — label` and `## Unreleased` are the two we own; EXACT match, never startswith
    rest = head[3:].strip()
    return any(heading_is(rest, n) for n in (tag,) + OWN_PREFIXES)


def promote(path, tag, label, handover_tag, today):
    pre, sections = split(path)
    keep, mine = [], []
    for head, body in sections:
        if names_section(head, tag):
            mine.extend(trim(list(body)))          # collapse, never duplicate
            mine.append("")
        else:
            keep.append((head, body))
    while mine and mine[-1].strip() == "":
        mine.pop()
    release = (f"## {tag} — {today} — {label}", ([""] + mine) if mine else [""])
    unreleased = (f"## Unreleased — {today} — development toward {handover_tag}", [""])
    write(path, pre, [release, unreleased] + keep)
    return 0


def handover(path, handover_tag, today):
    pre, sections = split(path)
    want = f"## Unreleased — {today} — development toward {handover_tag}"
    outside, released, found = [], None, None
    for head, body in sections:
        rest = head[3:].strip()
        if heading_is(rest, "Unreleased"):
            if found is None:
                found = (want, list(body))         # rewrite the heading, keep its content
            continue                                # a second Unreleased heading is dropped
        if released is None and RELEASE_HEAD.match(rest):
            released = (head, list(body))           # the release (first heading)
        else:
            outside.append((head, body))
    if released is None:
        print("changelog_edit: no release heading to anchor the handover against", file=sys.stderr)
        return 2
    new = (released[0], released[1])
    if found is None:
        found = (want, [""])
    write(path, pre, [new, found] + outside)
    return 0


def main(argv):
    if len(argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    mode = argv[1]
    try:
        if mode == "promote" and len(argv) == 7:
            return promote(argv[2], argv[3], argv[4], argv[5], argv[6])
        if mode == "handover" and len(argv) == 5:
            return handover(argv[2], argv[3], argv[4])
    except OSError as exc:
        print(f"changelog_edit: {exc}", file=sys.stderr)
        return 2
    print(f"changelog_edit: bad arguments for mode {mode!r}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
