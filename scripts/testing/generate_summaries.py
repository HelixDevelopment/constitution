#!/usr/bin/env python3
"""generate_summaries.py -- §11.4.44 revision-header reconciliation for the
regenerated short-form summaries (Issues_Summary.md / Fixed_Summary.md).

Purpose
-------
`workable-items export` renders the summary BODIES from the SQLite single
source of truth (§11.4.12 / §11.4.53) but deliberately writes no §11.4.44
header for them (it reconciles headers only for Issues.md / Fixed.md, see
export_revision.go). §11.4.44 requires `**Revision:** N` + `**Last modified:**`
on every IN-scope tracked Markdown document, and both summaries are IN scope.

This helper is the ONE place that adds that header. It is deliberately NOT a
renderer: it never reads the database, never invents a row, and never re-derives
the column contract (that would be a second, drifting copy of export.go -- the
§11.4.251 byte-identical-fork defect). It only:
  1. splits the engine-rendered body from any header already present;
  2. decides the Revision monotonic rule;
  3. writes the composed file (`--write`) or compares it (`--check`).

Revision rule (§11.4.44 "monotonic positive integer, never reset, never
skipped", and the same rule export_revision.go applies to the trackers):
  * the rendered body is the ONLY thing that can earn a bump;
  * body unchanged vs the committed file  -> Revision and Last modified are
    preserved BYTE-FOR-BYTE (so the same DB yields an identical file: this is
    what makes `--check` meaningful and `--write` idempotent);
  * body changed -> Revision = max(committed, 0) + 1, Last modified = now;
  * target absent -> Revision = 1.
A no-op regeneration must never re-stamp, and a real change must never be
silently absorbed into an unchanged Revision.

Usage
-----
  generate_summaries.py --rendered <path> --target <path> (--write | --check)
                        [--label <name>] [--quiet]

Exit codes
----------
  0  success (`--write`: file written; `--check`: target is up to date)
  1  `--check` only: target is MISSING or STALE versus the rendered body
  2  usage error
  4  internal error (unreadable rendered file, unwritable target)

Determinism
-----------
`SOURCE_DATE_EPOCH` (integer seconds) overrides "now" for the Last-modified
stamp, so a test or CI run can be fully reproducible.

Cross-references: Constitution.md §11.4.44, §11.4.12, §11.4.53, §11.4.60,
§11.4.251, §11.4.6; scripts/testing/generate_summaries.sh (the driver);
scripts/workable-items/cmd/workable-items/export_revision.go (the tracker-side
twin of this rule).

Last verified: 2026-12-03
"""

from __future__ import annotations

import argparse
import os
import re
import sys
import time

REV_RE = re.compile(r"^\*\*Revision:\*\*[ \t]*(\d+)[ \t]*$")
LM_RE = re.compile(r"^\*\*Last modified:\*\*.*$")

EXIT_OK = 0
EXIT_STALE = 1
EXIT_USAGE = 2
EXIT_INTERNAL = 4


def now_utc_z() -> str:
    """ISO-8601 UTC timestamp with a trailing Z, honouring SOURCE_DATE_EPOCH."""
    epoch = os.environ.get("SOURCE_DATE_EPOCH", "").strip()
    if epoch:
        try:
            return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(int(epoch)))
        except ValueError:
            pass  # fall through to wall clock; a bad override is not fatal
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def split_doc(text: str) -> tuple[str, str, int | None, str | None]:
    """Return (h1_line, body, revision, last_modified_line).

    The header block is recognised ONLY in the leading block directly after the
    H1, so a `**Revision:**`-looking string deeper in the document is left alone.
    """
    lines = text.split("\n")
    h1_idx = None
    for i, line in enumerate(lines):
        if line.startswith("# "):
            h1_idx = i
            break
    if h1_idx is None:
        raise ValueError("no H1 line found; refusing to guess a document shape")

    h1 = lines[h1_idx]
    rest = lines[h1_idx + 1:]

    i = 0
    while i < len(rest) and rest[i].strip() == "":
        i += 1

    revision: int | None = None
    last_modified: str | None = None
    while i < len(rest):
        m = REV_RE.match(rest[i])
        if m:
            revision = int(m.group(1))
            i += 1
            continue
        if LM_RE.match(rest[i]):
            last_modified = rest[i]
            i += 1
            continue
        break

    while i < len(rest) and rest[i].strip() == "":
        i += 1

    return h1, "\n".join(rest[i:]), revision, last_modified


def compose(h1: str, body: str, revision: int, last_modified_line: str) -> str:
    return f"{h1}\n\n**Revision:** {revision}\n{last_modified_line}\n\n{body}"


def first_difference(a: str, b: str) -> str:
    """Human-readable pointer at the first differing line (for --check output)."""
    al, bl = a.split("\n"), b.split("\n")
    for idx in range(min(len(al), len(bl))):
        if al[idx] != bl[idx]:
            return (
                f"first difference at line {idx + 1}:\n"
                f"  committed: {al[idx][:160]!r}\n"
                f"  expected : {bl[idx][:160]!r}"
            )
    return f"line count differs: committed {len(al)} vs expected {len(bl)}"


def resolve_desired(rendered_text: str, target_path: str) -> tuple[str, str]:
    """Return (desired_bytes, action) where action describes what was decided."""
    h1, body, _rendered_rev, _rendered_lm = split_doc(rendered_text)

    existing = None
    if os.path.exists(target_path):
        try:
            with open(target_path, encoding="utf-8") as fh:
                existing = fh.read()
        except OSError as exc:
            raise SystemExit(f"cannot read target {target_path}: {exc}") from exc

    if existing is None:
        return compose(h1, body, 1, f"**Last modified:** {now_utc_z()}"), "create (Revision 1)"

    existing_h1, existing_body, existing_rev, existing_lm = split_doc(existing)
    if existing_rev is None:
        existing_rev = 0

    if existing_body == body and existing_h1 == h1:
        # No genuine change: preserve the committed header verbatim (never
        # re-stamp, never regress). This is what makes the run idempotent.
        lm = existing_lm or f"**Last modified:** {now_utc_z()}"
        return compose(h1, body, existing_rev, lm), "unchanged (header preserved)"

    new_rev = max(existing_rev, 0) + 1
    return (
        compose(h1, body, new_rev, f"**Last modified:** {now_utc_z()}"),
        f"update (Revision {existing_rev} -> {new_rev})",
    )


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--rendered", required=True, help="engine-rendered summary (temp)")
    ap.add_argument("--target", required=True, help="committed summary path")
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--write", action="store_true", help="write the composed file")
    mode.add_argument("--check", action="store_true", help="exit 1 when stale/missing")
    ap.add_argument("--label", default="", help="document label for messages")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args(argv)

    label = args.label or os.path.basename(args.target)

    try:
        with open(args.rendered, encoding="utf-8") as fh:
            rendered = fh.read()
    except OSError as exc:
        print(f"generate_summaries: cannot read rendered file {args.rendered}: {exc}", file=sys.stderr)
        return EXIT_INTERNAL

    try:
        desired, action = resolve_desired(rendered, args.target)
    except ValueError as exc:
        print(f"generate_summaries: {label}: {exc}", file=sys.stderr)
        return EXIT_INTERNAL

    if args.check:
        if not os.path.exists(args.target):
            print(f"generate_summaries: STALE {label}: target missing ({args.target})", file=sys.stderr)
            return EXIT_STALE
        with open(args.target, encoding="utf-8") as fh:
            current = fh.read()
        if current == desired:
            if not args.quiet:
                print(f"generate_summaries: up to date {label}")
            return EXIT_OK
        print(
            f"generate_summaries: STALE {label}: committed file differs from the "
            f"database-rendered body\n{first_difference(current, desired)}",
            file=sys.stderr,
        )
        return EXIT_STALE

    try:
        tmp_target = f"{args.target}.tmp.{os.getpid()}"
        with open(tmp_target, "w", encoding="utf-8") as fh:
            fh.write(desired)
        os.replace(tmp_target, args.target)
    except OSError as exc:
        print(f"generate_summaries: cannot write {args.target}: {exc}", file=sys.stderr)
        return EXIT_INTERNAL

    if not args.quiet:
        print(f"generate_summaries: {label}: {action}")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
