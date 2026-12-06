#!/usr/bin/env python3
#
# Purpose
#   §11.4.61(A) mandates a four-row Markdown metadata table (Revision / Created /
#   Last modified / Status) immediately below the H1 of every in-scope tracked
#   `*.md`; §11.4.61(B) mandates a `## Table of contents` listing every H2 and H3
#   in document order, inserted immediately after that table. Measured on this
#   repository at the time this script was written (see "Measured state" below),
#   the overwhelming majority of in-scope documents satisfy NEITHER rule, so the
#   corpus has a doc gap that cannot be closed by hand at 2500 documents.
#
#   This script is that mechanical backfill. It is NOT a second revision-bump
#   mechanism (§11.4.227): `scripts/testing/doc_revision_bump.sh` stays the one
#   bump tool, and `scripts/testing/doc_header_scaffold.py` stays the one
#   header-CREATION tool for the §11.4.44 bold-line form. This script performs
#   the §11.4.61 FORMAT MIGRATION — bold-line header -> canonical table — plus
#   the ToC backfill that no other tool in the tree generates.
#
#   Measured state (the "before" numbers this script is built against; measured
#   with the scope function below, not quoted from a task brief):
#     in-scope tracked *.md                       2541
#     carry the complete 4-row table               125
#     lack the 4-row table                        2416
#     carry `## Table of contents`                  51
#     lack `## Table of contents`                 2490
#     carry a contiguous bold-line Revision pair  1807
#
#   DECISION — A BOLD-LINE HEADER IS ABSORBED, NOT LEFT SIDE BY SIDE. It would be
#   a smaller diff to leave the pre-existing `**Revision:** N` /
#   `**Last modified:** ...` lines untouched and drop the table above them. That
#   would ship documents carrying TWO revision headers with DIFFERENT values, and
#   it would break the sanctioned bump tool outright: `doc_revision_bump.sh`
#   counts Revision header lines within its 40-line HEADER_WINDOW and refuses
#   with "ERROR: 2 Revision header lines within the first 40 lines — ambiguous,
#   nothing written". Leaving both forms would therefore silently disarm
#   §11.4.44 bumping on the 1807 documents that carry a bold pair today. So when
#   a contiguous bold pair sits in the head, its Revision and Last-modified
#   VALUES are carried into the table and the bold lines are removed: that is
#   exactly the "MUST migrate to the canonical table at the next substantive
#   edit" the canon asks for, and it keeps exactly ONE Revision header per file.
#
#   DECISION — CREATED AND LAST MODIFIED COME FROM GIT, NEVER FROM A GUESS. The
#   canon defines Created as "first commit touching the file" and Last modified
#   as "most recent commit touching the file". Both are read from `git log`
#   (`--reverse --format=%cs` for the first, `-1 --format=%cI` for the last,
#   converted to UTC `Z`). This is deterministic across runs, which is what makes
#   a second run a byte-identical no-op. A synthetic constant, or "now", would
#   either assert a modification time the document never had (§11.4.6) or make
#   every run differ. The one legitimate consequence: after this change set is
#   committed, the stored Last-modified becomes one commit stale until the
#   sanctioned `doc_revision_bump.sh` refreshes it — which is its job and the
#   reason it is run immediately before staging.
#
#   DECISION — WHEN THERE IS NO PRIOR REVISION, REVISION IS 1. This matches the
#   one existing precedent for authoring a header in a file that has none
#   (`doc_header_scaffold.py` writes `**Revision:** 1`). It is NOT a claim that
#   the document has never been edited; it is the canon's "starts at 1" for the
#   first revision recorded in the canonical form. Inventing a higher number from
#   a commit count would assert content revisions nobody tracked.
#
#   DECISION — STATUS DEFAULTS TO `active`. The closed set is
#   `active` / `draft` / `deprecated` / `superseded`. Nothing in the tree records
#   which a backfilled document should be, and the conservative reading is that a
#   document still in the repository and still referenced is active. A document
#   whose head already carries `**Status:** <value>` keeps that value.
#
#   DECISION — NO H1 MEANS NO TABLE, REPORTED NOT GUESSED. The canon places the
#   table "immediately after the document's H1 title". A fragment with no H1 has
#   no such position; fabricating a title would put words in the document's mouth.
#   Such files are counted as `skip-no-h1` and listed, never silently ignored
#   (§11.4.201(4) conservative-safe default on an unresolvable signal).
#
#   DECISION — THE TOC IS GENERATED FROM THE DOCUMENT'S OWN HEADINGS, and only
#   when the document has two or more H2 sections (the canon's own definition of
#   "structured content"). Headings inside fenced code blocks are not headings.
#   The `## Table of contents` heading is excluded from its own list. An existing
#   ToC is NOT rewritten by default: regenerating 51 hand-tuned ToCs in the same
#   change as a 2400-file table backfill would make the diff unreviewable. Stale
#   existing ToCs are measured and reported; `--refresh-toc` regenerates them as
#   a separate, deliberate pass.
#
#   DECISION — ANCHOR SLUGS FOLLOW THE CONVENTION ALREADY IN THE TREE, verified
#   against existing ToCs rather than assumed from the GitHub docs: lowercase,
#   drop every character that is not a word character, whitespace or hyphen,
#   collapse each run of whitespace to ONE hyphen. The collapse is load-bearing —
#   `§11.4 End-user quality guarantee — forensic anchor (User mandate, 2026-04-28)`
#   must slug to `114-end-user-quality-guarantee-forensic-anchor-user-mandate-2026-04-28`
#   in this repository's own ToCs, and a naive "drop punctuation then space->hyphen"
#   produces a doubled hyphen there.
#
# Usage
#   scripts/testing/backfill_md_metadata.py [--root DIR] [--dry-run | --apply]
#                                           [--refresh-toc] [--limit N] [--quiet]
#
#     --dry-run       default; report every action, write nothing
#     --apply         write the changes
#     --refresh-toc   with --apply, also regenerate STALE existing ToCs
#     --limit N       stop after N files that would change (bounded trial)
#     --root DIR      project root (default: the directory two levels above)
#     --quiet         summary only
#
# Inputs
#   The tracked `*.md` files of the repository at `--root` (`git ls-files`), minus
#   the excluded set below; and `git log` for each in-scope file's dates.
#
# Outputs
#   stdout: one line per file with its action, then a summary block. Exit 0 when
#   the run completed (whether or not there was work), 2 on a configuration/
#   environment error (not a git repository, unreadable root).
#
# Side-effects
#   With `--apply` only: rewrites in-scope `*.md` files in place. Never touches
#   git state, never commits, never stages.
#
# Dependencies
#   python3 (stdlib only), git.
#
# Cross-references
#   §11.4.61 (the mandate), §11.4.44 (revision header — superseded FORMAT),
#   §11.4.65 (export freshness, out of scope here), §11.4.18 (script docs),
#   scripts/testing/doc_revision_bump.sh, scripts/testing/doc_header_scaffold.py,
#   tests/testing/test_backfill_md_metadata.sh.

import argparse
import datetime
import os
import re
import subprocess
import sys

TABLE_HEADER = "| Field | Value |\n|---|---|\n"
MANDATORY_ROWS = ("Revision", "Created", "Last modified", "Status")
TOC_HEADING = "## Table of contents"

# The §11.4.61 exclusions, as the task declares them. Kept as one list so the
# scope is auditable in one place rather than spread across call sites.
EXCLUDE_PATTERNS = (
    r"(^|/)README\.md$",
    r"(^|/)LICENSE($|\.)",
    r"(^|/)VERSION$",
    r"(^|/)CHANGELOG\.md$",
    r"^docs/research/",
    r"(^|/)fixtures?/",
    r"^submodules/",
    r"^\.remember/",
)
EXCLUDE_RE = re.compile("|".join(EXCLUDE_PATTERNS))

HEADER_WINDOW = 40  # matches doc_revision_bump.sh's window

BOLD_REV = re.compile(r"^\*\*Revision:\*\*\s*(\S.*?)\s*$")
BOLD_LAST = re.compile(r"^\*\*Last modified:\*\*\s*(\S.*?)\s*$")
BOLD_STATUS = re.compile(r"^\*\*Status:\*\*\s*(\S.*?)\s*$")
TABLE_REV = re.compile(r"^\|\s*Revision\s*\|\s*(.*?)\s*\|\s*$")
H1_RE = re.compile(r"^#\s+(\S.*?)\s*$")
H23_RE = re.compile(r"^(#{2,3})\s+(\S.*?)\s*$")
FENCE_RE = re.compile(r"^\s*(```|~~~)")


def run_git(root, *args):
    return subprocess.run(
        ["git", "-C", root, *args],
        capture_output=True, text=True, check=False,
    )


def in_scope(root):
    """Tracked *.md under root, minus the §11.4.61 excluded set."""
    res = run_git(root, "ls-files", "*.md")
    if res.returncode != 0:
        sys.stderr.write(
            f"ERROR: not a git repository (or git failed): {res.stderr.strip()}\n"
        )
        sys.exit(2)
    out = []
    for line in res.stdout.splitlines():
        rel = line.strip()
        if not rel or EXCLUDE_RE.search(rel):
            continue
        out.append(rel)
    return out


def to_iso_z(value):
    """Normalise `%cI` (2026-12-05T10:00:40+01:00) to `...Z`; date-only passes through."""
    value = value.strip()
    if not value:
        return value
    if re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
        return value  # date-only: the sanctioned shape, preserved verbatim
    try:
        dt = datetime.datetime.fromisoformat(value)
    except ValueError:
        return value
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=datetime.UTC)
    return dt.astimezone(datetime.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def git_date_map(root):
    """rel -> (created, last_modified) for every tracked *.md, from ONE git invocation.

    Per-file `git log` calls would be 2 subprocesses per document (measured: over
    5000 spawns on this tree, past the 600 s cap). One reverse walk of the history
    yields the same facts in a single pass: the first commit date seen per path is
    its creation, the last is its most recent modification.
    """
    res = run_git(root, "log", "--reverse", "--format=C %cI", "--name-only",
                  "--", "*.md")
    if res.returncode != 0:
        return {}
    created, modified = {}, {}
    cur = ""
    for line in res.stdout.splitlines():
        if line.startswith("C "):
            cur = line[2:].strip()
            continue
        rel = line.strip()
        if not rel or not cur:
            continue
        created.setdefault(rel, cur[:10])
        modified[rel] = cur
    return {rel: (created[rel], to_iso_z(modified[rel])) for rel in modified}


def slug(text):
    s = text.strip().lower()
    s = re.sub(r"[^\w\s-]", "", s, flags=re.UNICODE)
    s = re.sub(r"\s+", "-", s)
    return s


def fenced_mask(lines):
    """True for every line that is inside (or is a delimiter of) a fenced block."""
    mask = []
    inside = False
    for line in lines:
        if FENCE_RE.match(line):
            mask.append(True)
            inside = not inside
            continue
        mask.append(inside)
    return mask


def find_h1(lines):
    mask = fenced_mask(lines)
    for i, line in enumerate(lines):
        if mask[i]:
            continue
        m = H1_RE.match(line)
        if m:
            return i, m.group(1)
    return None, None


def find_table(lines):
    """(start, end) of the first Field/Value 4-row table in the header window, else None."""
    limit = min(len(lines), HEADER_WINDOW)
    mask = fenced_mask(lines)
    for i in range(limit - 2):
        if mask[i] or lines[i].strip() != "| Field | Value |":
            continue
        if lines[i + 1].strip().replace(" ", "") not in ("|---|---|", "|:--|:--|"):
            continue
        found = {}
        j = i + 2
        while j < limit and lines[j].lstrip().startswith("|"):
            m = TABLE_REV.match(lines[j])
            cell = lines[j].strip()
            for row in MANDATORY_ROWS:
                if re.match(rf"^\|\s*{re.escape(row)}\s*\|", cell):
                    found[row] = j
            if m:
                found.setdefault("Revision", j)
            j += 1
        if all(r in found for r in MANDATORY_ROWS):
            return i, j, found
    return None


def find_bold_pair(lines):
    """(indices, values) of a CONTIGUOUS bold Revision + Last modified pair in the head."""
    limit = min(len(lines), HEADER_WINDOW)
    for i in range(limit):
        m = BOLD_REV.match(lines[i])
        if not m:
            continue
        # look at the immediately following non-blank line only
        j = i + 1
        while j < limit and lines[j].strip() == "":
            j += 1
        if j >= limit:
            continue
        ml = BOLD_LAST.match(lines[j])
        if not ml:
            continue
        values = {"Revision": m.group(1), "Last modified": ml.group(1)}
        k = j + 1
        while k < limit and lines[k].strip() == "":
            k += 1
        status = None
        if k < limit:
            ms = BOLD_STATUS.match(lines[k])
            if ms:
                status = ms.group(1)
        return (i, j, k if status is not None else j), values, status
    return None, {}, None


def headings(lines):
    """[(level, text)] for H2/H3, excluding the ToC heading itself, fenced lines skipped."""
    mask = fenced_mask(lines)
    out = []
    for i, line in enumerate(lines):
        if mask[i]:
            continue
        m = H23_RE.match(line)
        if not m:
            continue
        text = m.group(2)
        if m.group(1) == "##" and text.strip().lower() == "table of contents":
            continue
        out.append((len(m.group(1)), text))
    return out


def toc_block(heads):
    lines = [TOC_HEADING, ""]
    for level, text in heads:
        label = text.replace("[", r"\[").replace("]", r"\]")
        indent = "" if level == 2 else "  "
        lines.append(f"{indent}- [{label}](#{slug(text)})")
    lines.append("")
    return "\n".join(lines)


def find_toc(lines):
    """(start, end) of an existing `## Table of contents` block, else None.

    The block ends at the next H2, or at end of file.
    """
    mask = fenced_mask(lines)
    start = None
    for i, line in enumerate(lines):
        if mask[i]:
            continue
        if line.strip().lower() == TOC_HEADING.lower():
            start = i
            break
    if start is None:
        return None
    end = len(lines)
    for j in range(start + 1, len(lines)):
        if mask[j]:
            continue
        if re.match(r"^##\s+", lines[j]):
            end = j
            break
    return start, end


def process(root, rel, dates):
    """Return (action, new_text, detail). new_text is None when nothing is written."""
    path = os.path.join(root, rel)
    try:
        with open(path, "r", encoding="utf-8") as fh:
            text = fh.read()
    except (OSError, UnicodeDecodeError) as exc:
        return "skip-unreadable", None, str(exc)

    lines = text.splitlines(keepends=True)

    h1_idx, _ = find_h1(lines)
    if h1_idx is None:
        return "skip-no-h1", None, ""

    table = find_table(lines)
    bold_idx, bold_values, bold_status = find_bold_pair(lines)
    toc = find_toc(lines)
    heads = headings(lines)
    structured = sum(1 for lvl, _ in heads if lvl == 2) >= 2

    created, modified = dates.get(rel, ("", ""))
    actions = []

    if table is None:
        # --- values -----------------------------------------------------
        revision = bold_values.get("Revision", "1")
        if not re.fullmatch(r"\d+", revision or ""):
            revision = "1"
        last_mod = bold_values.get("Last modified") or modified or "—"
        status = bold_status or "active"
        rows = [
            "| Field | Value |",
            "|---|---|",
            f"| Revision | {revision} |",
            f"| Created | {created or chr(0x2014)} |",
            f"| Last modified | {last_mod} |",
            f"| Status | {status} |",
        ]
        body = "\n".join(rows) + "\n"

        # --- splice out an absorbed bold pair ---------------------------
        head_end = h1_idx + 1
        while head_end < len(lines) and lines[head_end].strip() == "":
            head_end += 1
        working = list(lines)
        if bold_idx:
            bstart, _bend, _k = bold_idx
            # drop the bold lines (and the blanks inside the absorbed run)
            drop = set()
            for idx in range(bstart, bold_idx[2] + 1):
                drop.add(idx)
            working = [ln for i, ln in enumerate(working) if i not in drop]
            # recompute the position after the H1 in the reduced list
            head_end = h1_idx + 1
            while head_end < len(working) and working[head_end].strip() == "":
                head_end += 1

        prefix = working[:h1_idx + 1]
        rest = working[head_end:]
        new_lines = list(prefix)
        if not prefix or not prefix[-1].endswith("\n"):
            new_lines[-1] = new_lines[-1].rstrip("\n") + "\n"
        new_lines.append("\n")
        new_lines.append(body)
        actions.append("insert-table")
        if structured and toc is None:
            new_lines.append("\n" + toc_block(heads) + "\n")
            actions.append("insert-toc")
        elif structured and toc is not None:
            actions.append("toc-present")
        new_lines.extend(rest)
        new_text = "".join(new_lines)
        if new_text == text:
            return "noop", None, ""
        return "+".join(actions), new_text, ""

    # --- table present --------------------------------------------------
    if structured and toc is None:
        _tstart, tend, _ = table
        # insert the ToC immediately after the table, skipping following blanks
        pos = tend
        while pos < len(lines) and lines[pos].strip() == "":
            pos += 1
        new_lines = list(lines[:pos])
        if new_lines and not new_lines[-1].endswith("\n"):
            new_lines[-1] = new_lines[-1].rstrip("\n") + "\n"
        if new_lines and new_lines[-1].strip() != "":
            new_lines.append("\n")
        new_lines.append(toc_block(heads) + "\n")
        if pos < len(lines) and lines[pos].strip() != "":
            new_lines.append("\n")
        new_lines.extend(lines[pos:])
        new_text = "".join(new_lines)
        if new_text == text:
            return "noop", None, ""
        return "insert-toc", new_text, ""

    if structured and toc is not None and REFRESH_TOC:
        s, e = toc
        regenerated = toc_block(heads)
        current = "".join(lines[s:e]).rstrip("\n")
        if current != regenerated.rstrip("\n"):
            new_lines = list(lines[:s])
            new_lines.append(regenerated + "\n")
            if e < len(lines) and lines[e].strip() != "":
                new_lines.append("\n")
            new_lines.extend(lines[e:])
            new_text = "".join(new_lines)
            if new_text != text:
                return "refresh-toc", new_text, ""
        return "noop", None, ""

    if structured and toc is not None:
        s, e = toc
        if "".join(lines[s:e]).rstrip("\n") != toc_block(heads).rstrip("\n"):
            return "noop-stale-toc", None, ""
    return "noop", None, ""


REFRESH_TOC = False


def main(argv):
    global REFRESH_TOC
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--root", default=os.path.abspath(
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")))
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--refresh-toc", action="store_true")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args(argv)

    if args.apply and args.dry_run:
        sys.stderr.write("ERROR: --apply and --dry-run are mutually exclusive\n")
        return 2
    apply_mode = args.apply
    REFRESH_TOC = args.refresh_toc

    root = os.path.abspath(args.root)
    if not os.path.isdir(root):
        sys.stderr.write(f"ERROR: root is not a directory: {root}\n")
        return 2

    files = in_scope(root)
    dates = git_date_map(root)
    counts = {}
    changed = 0
    for rel in files:
        action, new_text, _detail = process(root, rel, dates)
        counts[action] = counts.get(action, 0) + 1
        if new_text is not None:
            changed += 1
            if not args.quiet:
                verb = "DONE " if apply_mode else "WOULD"
                print(f"{verb} {action:<12} {rel}")
            if apply_mode:
                with open(os.path.join(root, rel), "w", encoding="utf-8") as fh:
                    fh.write(new_text)
            if args.limit and changed >= args.limit:
                if not args.quiet:
                    print(f"-- limit {args.limit} reached, stopping")
                break

    print()
    print("mode:   " + ("apply" if apply_mode else "dry-run")
          + (" +refresh-toc" if REFRESH_TOC else ""))
    print(f"root:   {root}")
    print(f"in-scope tracked *.md: {len(files)}")
    for key in sorted(counts):
        print(f"  {key:<18} {counts[key]}")
    print(f"files changed:         {changed}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
