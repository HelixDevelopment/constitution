#!/usr/bin/env python3
"""issues_item_blocks.py — the ONE tracker item-block extractor (§11.4.15/§11.4.16).

── Purpose ──────────────────────────────────────────────────────────────────
Three tracker gates need the SAME thing: walk a Markdown tracker (Issues.md,
Fixed.md), find each ITEM heading, and read the `**Field:** value` lines that
sit within the anchor-declared audit WINDOW of that heading.

  * CM-ITEM-TYPE-TRACKING          (§11.4.16) — `**Type:**` present in window,
                                               value in the closed set.
  * CM-CLOSURE-VOCAB-TYPE-AWARE    (§11.4.33) — terminal `**Status:**` agrees
                                               with `**Type:**`.
  * CM-ITEM-REOPENED-DETAILS       (§11.4.34) — `Reopened` items carry
                                               `**Reopened-Details:**`.

They therefore share this extractor BY REFERENCE instead of shipping three
divergent parsers (§11.4.227 "no second implementation exists", §11.4.251).
The extractor decides ONLY two things — which lines are item headings, and
which `**Field:**` lines fall in the window. Every verdict belongs to the
calling gate.

── What counts as an item heading ──────────────────────────────────────────
A line that (a) starts with a level-2..4 ATX heading marker, AND (b) whose
first token is a stable ticket id per §11.4.54 — `<KEY>-<NNN>` with `KEY` an
uppercase alphanumeric run, optionally wrapped in `[ ]` for the `[KEY-NNN]`
heading form. Measured on this corpus 2026-12-06: 549/549 Issues.md h2 lines
and 71/71 Fixed.md h2 lines match, and no non-item heading matches — the
structural section headings (`## Items`, `## Counts by Type × Status`) carry
no id and are correctly skipped. A tracker that uses another id shape passes
`--heading-regex` (consumer DATA per §11.4.35).

── Window semantics ────────────────────────────────────────────────────────
The anchors say "within eight NON-BLANK lines of its heading". Blank lines do
not consume the window; a field line after the eighth non-blank line is
outside it, which is exactly the discipline the anchors state.

── Usage ───────────────────────────────────────────────────────────────────
  issues_item_blocks.py --file <tracker.md> [--window 8] [--format json|tsv]
                        [--heading-regex RE]
    --file PATH        the tracker to parse (required)
    --window N         non-blank lines after the heading to scan (default 8,
                       the value the §11.4.15/§11.4.16/§11.4.34 anchors state)
    --format json|tsv  json (default): one JSON array of item objects;
                       tsv: `<line>\t<id>\t<Field>=<value>` per field line
    --heading-regex RE override the item-heading detector (consumer DATA)
    -h|--help          print this header

── Inputs / Outputs ────────────────────────────────────────────────────────
  Reads one Markdown file; writes the extraction to stdout. No environment
  variable affects the output.

── Side-effects / Dependencies ─────────────────────────────────────────────
  None — read-only, no temporary files. python3 stdlib only (json, re, sys,
  argparse), so it runs anywhere the gates run.

── Exit codes ──────────────────────────────────────────────────────────────
  0 items extracted · 1 the file parsed but yielded ZERO items (the caller
  MUST treat that as BLIND, never as "nothing to check") · 2 usage or I/O
  error.

── Cross-references ────────────────────────────────────────────────────────
  §11.4.15 (status), §11.4.16 (type), §11.4.33 (closure vocabulary),
  §11.4.34 (reopened attribution), §11.4.54 (ticket ids), §11.4.201(6)
  (a zero extraction is BLIND, never clean), §11.4.227 (one mechanism),
  §11.4.18 (guides: docs/scripts/cm_item_type_tracking.md and siblings).

Classification: universal (§11.4.17).
"""

from __future__ import annotations

import argparse
import json
import re
import sys

# A `**Field:** value` line. The key is kept verbatim (trailing colon stripped)
# so the calling gate owns the vocabulary, not this parser.
FIELD_RE = re.compile(r"^\*\*([A-Za-z][A-Za-z0-9 /._-]*?):\*\*[ \t]*(.*?)[ \t]*$")

# Default item-heading detector: heading marker, then a ticket id as the first
# token (§11.4.54). `[KEY-NNN]` and `KEY-NNN` are the two shapes this corpus
# uses; nothing else is guessed.
DEFAULT_HEADING_RE = re.compile(
    r"^#{2,4}[ \t]+\[?[A-Z][A-Z0-9]{1,9}-[0-9]{1,6}\]?(?:[ \t]|$)"
)

DEFAULT_WINDOW = 8


def parse_items(text: str, window: int, heading_re: re.Pattern[str]) -> list[dict]:
    """Return every item heading with the field lines inside its window."""
    lines = text.splitlines()
    items: list[dict] = []
    current: dict | None = None
    seen = 0  # non-blank lines consumed since the current heading

    for idx, line in enumerate(lines, start=1):
        if heading_re.match(line):
            current = {"line": idx, "heading": line, "fields": {}, "window": []}
            items.append(current)
            seen = 0
            continue
        if current is None:
            continue
        if not line.strip():
            continue  # blank lines never consume the window
        if seen >= window:
            # The window is closed; a later heading starts a new item, and any
            # other content is body prose that cannot satisfy the audit.
            continue
        seen += 1
        current["window"].append(line)
        m = FIELD_RE.match(line)
        if m:
            key = m.group(1).strip()
            # First occurrence wins: a second `**Status:**` inside one window is
            # a duplicate the calling gate can see in `window`, not a silent
            # overwrite here.
            current["fields"].setdefault(key, m.group(2))

    for item in items:
        item["id"] = item_id(item["heading"])
    return items


def item_id(heading: str) -> str:
    m = re.search(r"[A-Z][A-Z0-9]{1,9}-[0-9]{1,6}", heading)
    return m.group(0) if m else ""


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--file", required=False)
    ap.add_argument("--window", type=int, default=DEFAULT_WINDOW)
    ap.add_argument("--format", choices=("json", "tsv"), default="json")
    ap.add_argument("--heading-regex", default=None)
    ap.add_argument("-h", "--help", action="store_true")
    try:
        args = ap.parse_args(argv)
    except SystemExit:
        return 2

    if args.help:
        print(__doc__)
        return 0
    if not args.file:
        sys.stderr.write("issues_item_blocks: --file is required\n")
        return 2
    if args.window < 1:
        sys.stderr.write("issues_item_blocks: --window must be >= 1\n")
        return 2
    if args.heading_regex:
        try:
            heading_re = re.compile(args.heading_regex)
        except re.error as exc:
            sys.stderr.write(f"issues_item_blocks: bad --heading-regex: {exc}\n")
            return 2
    else:
        heading_re = DEFAULT_HEADING_RE

    try:
        with open(args.file, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError as exc:
        sys.stderr.write(f"issues_item_blocks: cannot read {args.file}: {exc}\n")
        return 2

    items = parse_items(text, args.window, heading_re)

    if args.format == "tsv":
        for item in items:
            for key, value in item["fields"].items():
                print(f"{item['line']}\t{item['id']}\t{key}={value}")
    else:
        print(json.dumps(items, ensure_ascii=False))

    return 0 if items else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
