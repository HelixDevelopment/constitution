#!/usr/bin/env python3
#
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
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
#   DECISION — YAML FRONTMATTER IS NOT BODY (fix of 2026-12-08, rounds 1-3). The
#   boundary is pi 1.8.0's extractFrontmatter rule, implemented ONCE in
#   `pi_frontmatter.py` beside this script and loaded from there (the scaffold loads
#   the same file; there is no copy to drift). The text is split into lines on `\n`
#   only, as pi does: `str.splitlines()` also splits on U+2028, NEL, form feed and
#   others, which made a `--- ` after such a character look like a closer (review
#   round 2, S4). Frontmatter lines are masked like fenced code: no H1, table, ToC
#   or heading is detected inside. The header window (HEADER_WINDOW) is counted from
#   the first body line, so a long frontmatter cannot push the table out of view
#   (duplicate table / row). A table, ToC, bold header line or header row already
#   INSIDE frontmatter is not stacked on (the rule is pi_frontmatter.corrupt_frontmatter,
#   shared with the scaffold): the file is left alone, its path is printed as `SKIP-CORRUPT-FRONTMATTER`
#   and the run exits 3. Defect repaired: a YAML `# comment` was taken as the H1 and
#   the table + ToC were inserted inside the frontmatter, which broke 7 skills for
#   pi (commit 318e1ec5). Test: tests/testing/test_backfill_frontmatter.sh.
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
#     --limit N       change at most N files (bounded trial); the later files are still
#                     read for the corrupt-frontmatter check, so exit 3 stays honest,
#                     and the summary names how many files were not processed
#     --root DIR      project root (default: the directory two levels above)
#     --quiet         summary only
#
# Inputs
#   The tracked `*.md` files of the repository at `--root` (`git ls-files`), minus
#   the excluded set below; and `git log` for each in-scope file's dates.
#
# Outputs
#   stdout: one line per file with its action, then a summary block, plus one
#   `SKIP-CORRUPT-FRONTMATTER <path> (<reason>)` line per file left alone because a
#   metadata table, ToC or header line already sits inside its frontmatter (printed
#   even with --quiet), and one `ERROR-WRITE <path> (<reason>)` line per file that
#   could not be written. Exit 0 when the run completed with no such file, 3 when it
#   completed but skipped at least one corrupt-frontmatter file (the listed files need
#   a human), 1 when a write failed (for example a read-only file; nothing else of
#   that file is written),
#   2 on a configuration/environment error (not a git repository, unreadable root,
#   pi_frontmatter.py missing, broken or incomplete beside this script's real path).
#
# Side-effects
#   With `--apply` only: rewrites in-scope `*.md` files in place, every write through
#   pi_frontmatter.write_guarded: only the edited span changes (every other byte, CR LF and
#   invalid UTF-8 included, is written back as read), a frontmatter change, a read-only file and
#   an edit made by someone else since the read are refused, and inode metadata (hard links,
#   mode, group, ACL, xattrs) is kept (docs/scripts/pi_frontmatter.md). A file that is not
#   valid UTF-8 is skipped as skip-unreadable, as before. Never touches
#   git state, never commits, never stages.
#
# Dependencies
#   python3 (stdlib only), git, scripts/testing/pi_frontmatter.py (loaded by path).
#
# Cross-references
#   §11.4.61 (the mandate), §11.4.44 (revision header — superseded FORMAT),
#   §11.4.65 (export freshness, out of scope here), §11.4.18 (script docs),
#   scripts/testing/doc_revision_bump.sh, scripts/testing/doc_header_scaffold.py,
#   tests/testing/test_backfill_md_metadata.sh,
#   tests/testing/test_backfill_frontmatter.sh.

import argparse
import datetime
import importlib.util
import os
import re
import subprocess
import sys


def _load_shared_rule():
    """Load pi_frontmatter.py from this script's own directory, or stop (exit 2).

    Loaded by path, not by sys.path, so it works under `python3 -I` and never picks
    up another file of the same name; the directory is that of this script's REAL path,
    so a file planted beside a symlink to it is not loaded (test F34). A missing, broken
    or incomplete rule is a configuration error (exit 2): there is no fallback copy,
    because a fallback copy is exactly what drifted before.
    """
    path = os.path.join(os.path.dirname(os.path.realpath(__file__)), "pi_frontmatter.py")
    # A run of a doc tool must not leave a __pycache__ beside the source (review round 4, N2).
    sys.dont_write_bytecode = True
    try:
        spec = importlib.util.spec_from_file_location("pi_frontmatter", path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
    except Exception as exc:  # a present but broken file (SyntaxError, NameError, ...) too
        sys.stderr.write(
            f"ERROR: shared frontmatter rule not loadable: {path}: {type(exc).__name__}: {exc}\n")
        sys.exit(2)
    # A file that loads but lacks the interface would fail later with a traceback and exit 1,
    # which the scaffold uses for "debt remains"; report it as a configuration error instead.
    bad = [n for n in ("split_lines", "frontmatter_end", "body_start", "header_window")
           if not callable(getattr(mod, n, None))]
    bad += [n for n in ("corrupt_frontmatter", "read_doc", "write_guarded") if not callable(getattr(mod, n, None))]
    if not (isinstance(getattr(mod, "GuardError", None), type)
            and issubclass(mod.GuardError, Exception)):
        bad.append("GuardError")
    window = getattr(mod, "HEADER_WINDOW", None)
    if not (type(window) is int and window > 0):
        bad.append("HEADER_WINDOW")
    if bad:
        sys.stderr.write(
            f"ERROR: shared frontmatter rule not loadable: {path}: missing or invalid {', '.join(bad)}\n")
        sys.exit(2)
    return mod


_pf = _load_shared_rule()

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

HEADER_WINDOW = _pf.HEADER_WINDOW  # 40, the same window doc_revision_bump.sh uses

BOLD_REV = re.compile(r"^\*\*Revision:\*\*\s*(\S.*?)\s*$")
BOLD_LAST = re.compile(r"^\*\*Last modified:\*\*\s*(\S.*?)\s*$")
BOLD_STATUS = re.compile(r"^\*\*Status:\*\*\s*(\S.*?)\s*$")
BOLD_CREATED = re.compile(r"^\*\*Created:\*\*\s*(\S.*?)\s*$")
BOLD_FIELDS = (
    ("Revision", BOLD_REV),
    ("Created", BOLD_CREATED),
    ("Last modified", BOLD_LAST),
    ("Status", BOLD_STATUS),
)
TABLE_REV = re.compile(r"^\|\s*Revision\s*\|\s*(.*?)\s*\|\s*$")
H1_RE = re.compile(r"^#\s+(\S.*?)\s*$")
H23_RE = re.compile(r"^(#{2,3})\s+(\S.*?)\s*$")
FENCE_RE = re.compile(r"^\s*(```|~~~)")


def run_git(root, *args):
    return subprocess.run(
        ["git", "-C", root, *args],
        capture_output=True,
        text=True,
        check=False,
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
    res = run_git(
        root, "log", "--reverse", "--format=C %cI", "--name-only", "--", "*.md"
    )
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


def read_lines(text):
    """The document's lines, split on `\\n` only (pi's line model, see pi_frontmatter.py).

    `text` comes from `_pf.read_doc`, which already turns `\\r\\n` and bare `\\r`
    into `\\n` the way pi does.
    """
    return _pf.split_lines(text)


def frontmatter_end(lines):
    """Index of the closing line of a leading YAML frontmatter block, or 0.

    The shared rule in pi_frontmatter.py (pi 1.8.0's extractFrontmatter). A different
    rule here re-creates the defect this fixes: a YAML `# comment` taken as the H1 and
    the table inserted INSIDE pi's frontmatter (commit 318e1ec5 broke 7 skills that
    way). Test: tests/testing/test_backfill_frontmatter.sh.
    """
    return _pf.frontmatter_end(lines)


def header_limit(lines):
    """End (exclusive) of the header window: HEADER_WINDOW lines BELOW the frontmatter.

    The window is relative to where the body starts, not absolute: with a 49-line
    frontmatter an absolute window of 40 never sees the table under the body H1, so
    the next run inserted a second table or a duplicate row.
    """
    return _pf.header_window(lines, HEADER_WINDOW)[1]


def corrupt_frontmatter(lines):
    """A reason string when a header table, header line or ToC already sits INSIDE the
    frontmatter (the damage state of commit 318e1ec5), else None. The rule is the shared one in
    pi_frontmatter.py, so the scaffold refuses exactly the same files (review round 4, I3)."""
    return _pf.corrupt_frontmatter(lines)


def fenced_mask(lines):
    """True for every line that is inside (or is a delimiter of) a fenced block.

    Lines of a leading YAML frontmatter block are masked too: they are not body
    content, so no heading, table or ToC detection may match inside them.
    """
    fm_end = frontmatter_end(lines)
    mask = []
    inside = False
    for idx, line in enumerate(lines):
        if idx <= fm_end and fm_end:
            mask.append(True)
            continue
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
    """(start, end, rows) for the first Field/Value table in the header window.

    `rows` maps each MANDATORY row name it found to its line index, and may be
    INCOMPLETE. An incomplete table is a real and common state — measured on this
    tree, 266 documents carried a `| Field | Value |` table missing one or more of
    the four mandatory rows (most often `Created`) — and the correct response is to
    COMPLETE IT IN PLACE, never to add a second table above it. Returning only
    complete tables was the defect this docstring records: it made the tool insert
    a duplicate, which the structural audit caught on 266 files.
    """
    limit = header_limit(lines)
    mask = fenced_mask(lines)
    for i in range(limit - 2):
        if mask[i] or lines[i].strip() != "| Field | Value |":
            continue
        if lines[i + 1].strip().replace(" ", "") not in ("|---|---|", "|:--|:--|"):
            continue
        found = {}
        j = i + 2
        while j < limit and lines[j].lstrip().startswith("|"):
            cell = lines[j].strip()
            for row in MANDATORY_ROWS:
                if re.match(rf"^\|\s*{re.escape(row)}\s*\|", cell):
                    found[row] = j
            j += 1
        if found:
            return i, j, found
    return None


def first_block_after_h1(lines, h1_idx):
    """Index of the first non-blank, non-fenced line after the H1, or None."""
    mask = fenced_mask(lines)
    for i in range(h1_idx + 1, len(lines)):
        if mask[i] or lines[i].strip() == "":
            continue
        return i
    return None


def drop_leading_duplicate(lines, h1_idx):
    """Remove a duplicate table this tool inserted immediately below the H1.

    The defect this repairs: an earlier run saw only COMPLETE tables as existing,
    so a document whose table was missing (say) `Created` got a SECOND complete
    table inserted above the original. The repair drops the leading complete table
    and any `## Table of contents` inserted with it, so the original table can then
    be completed IN PLACE and exactly one table remains. Idempotent: once repaired,
    the condition no longer matches.
    """
    first = find_table(lines)
    if first is None:
        return lines, False
    start, end, rows = first
    if start != first_block_after_h1(lines, h1_idx):
        return lines, False
    if not all(r in rows for r in MANDATORY_ROWS):
        return lines, False
    # a second Field/Value table must exist further down, else this is the only one
    mask = fenced_mask(lines)
    others = [
        i
        for i, line in enumerate(lines)
        if i >= end and not mask[i] and line.strip() == "| Field | Value |"
    ]
    if not others:
        return lines, False
    drop_to = end
    toc = find_toc(lines)
    if (
        toc is not None
        and toc[0] >= end
        and not any(lines[k].strip() for k in range(end, toc[0]))
    ):
        drop_to = toc[1]
    out = list(lines[:start])
    k = drop_to
    while k < len(lines) and lines[k].strip() == "":
        k += 1
    out.extend(lines[k:])
    return out, True


def complete_table(lines, table, values):
    """Insert any MISSING mandatory rows into an existing table, in canonical order.

    Existing rows keep their position and value; only the absent ones are added,
    placed immediately before the first present canonical row that follows them (or
    appended to the table when nothing follows). Nothing is rewritten, so a table a
    human ordered differently is preserved.
    """
    _start, end, rows = table
    missing = [r for r in MANDATORY_ROWS if r not in rows]
    if not missing:
        return lines
    out = list(lines)
    # work from the LAST missing row backwards so earlier indices stay valid
    for row in reversed(missing):
        order = list(MANDATORY_ROWS)
        pos = order.index(row)
        after = [rows[r] for r in order[pos + 1 :] if r in rows]
        if after:
            at = min(after)
        else:
            at = max(rows.values()) + 1 if rows else end
        out.insert(at, _row_line(row, values))
        # shift every recorded index that sat at or after the insertion point
        rows = {k: (v + 1 if v >= at else v) for k, v in rows.items()}
        rows[row] = at
    return out


def _row_line(row, values):
    return f"| {row} | {values[row]} |\n"


def find_bold_header(lines, h1_idx, start_after=None):
    """The document's OWN bold-field header run, immediately below the H1.

    Returns (indices_to_absorb, values). The run starts at the first bold field line
    after the H1 and continues while each line is a bold field or blank — the canon
    allows either shape, and measured on this tree both occur:

        **Revision:** 4          <-- tight
        **Last modified:** ...       and
                                     **Revision:** 4
                                     (blank)
                                     **Created:** ...

    The run STOPS at the first non-blank non-field line. That boundary is
    load-bearing: `docs/scripts/sync_wizard_ui_block.md` documents a script by
    embedding that script's body, so it carries a SECOND `**Revision:**` line as
    CONTENT a few lines below its own header. Absorbing beyond the document's own
    run would delete documented content.
    """
    limit = header_limit(lines)
    begin = (h1_idx + 1) if start_after is None else max(start_after, h1_idx + 1)
    first = None
    for i in range(begin, limit):
        if any(rx.match(lines[i]) for _n, rx in BOLD_FIELDS):
            first = i
            break
        if lines[i].strip() != "":
            return None, {}
    if first is None:
        return None, {}
    indices = []
    values = {}
    for i in range(first, limit):
        line = lines[i]
        if line.strip() == "":
            indices.append(i)
            continue
        matched = False
        for name, rx in BOLD_FIELDS:
            m = rx.match(line)
            if m:
                values.setdefault(name, m.group(1))
                matched = True
                break
        if not matched:
            break
        indices.append(i)
    # never absorb a trailing blank run past the last field line
    while indices and lines[indices[-1]].strip() == "":
        indices.pop()
    if "Revision" not in values:
        return None, {}
    return indices, values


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
    for level, heading in heads:
        label = heading.replace("[", r"\[").replace("]", r"\]")
        indent = "" if level == 2 else "  "
        lines.append(f"{indent}- [{label}](#{slug(heading)})")
    lines.append("")
    return "\n".join(lines)


def find_toc(lines):
    """(start, end) of an existing `## Table of contents` block, else None.

    The block is the ToC heading followed by blank lines and list items ONLY. It
    ends at the first line that is neither. Ending it at the next H2 instead would
    swallow whatever prose sits between the ToC and the first section — measured
    on `docs/BADGES.md`, whose intro paragraphs sit exactly there, which made a
    freshly generated ToC read as permanently stale.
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
    end = start + 1
    for j in range(start + 1, len(lines)):
        stripped = lines[j].strip()
        if stripped == "" or re.match(r"^\s*[-*]\s+", lines[j]):
            end = j + 1
            continue
        break
    # leave trailing blank lines outside the block
    while end > start + 1 and lines[end - 1].strip() == "":
        end -= 1
    return start, end


def process(root, rel, dates, seen=None):
    """Return (action, new_text, detail). new_text is None when nothing is written.

    `seen`, when given, receives the snapshot as read (pi_frontmatter.read_doc): the caller hands
    it to the guarded writer, which writes only if the file still holds exactly those bytes."""
    path = os.path.join(root, rel)
    try:
        snap = _pf.read_doc(path)
    except OSError as exc:
        return "skip-unreadable", None, str(exc)
    if snap.undecodable:
        return "skip-unreadable", None, "not valid UTF-8"
    text = snap.text
    if seen is not None:
        seen.append(snap)

    lines = read_lines(text)

    reason = corrupt_frontmatter(lines)
    if reason:
        return "skip-corrupt-frontmatter", None, reason

    h1_idx, _ = find_h1(lines)
    if h1_idx is None:
        # A tracked `*.md` that is not Markdown at all is a DIFFERENT refusal from a
        # Markdown document missing its title, and conflating them would hide which
        # is which. Measured on this tree: the `.pi/todos/*.md` files are JSON state
        # blobs that merely carry the `.md` extension.
        stripped = text.lstrip()
        if stripped[:1] in ("{", "["):
            try:
                import json

                json.loads(text)
                return "skip-not-markdown", None, ""
            except ValueError:
                pass
        return "skip-no-h1", None, ""

    actions = []

    # --- self-heal a duplicate table an earlier run inserted --------------------
    lines, repaired = drop_leading_duplicate(lines, h1_idx)
    if repaired:
        actions.append("repair-duplicate")

    table = find_table(lines)
    bold_idx, bold_header = find_bold_header(lines, h1_idx)
    bold_values = bold_header
    bold_status = bold_header.get("Status")
    toc = find_toc(lines)
    heads = headings(lines)
    structured = sum(1 for lvl, _ in heads if lvl == 2) >= 2

    created, modified = dates.get(rel, ("", ""))
    if created and modified and created > modified[:10]:
        created = modified[:10]

    # --- table already present: COMPLETE IT IN PLACE, never add a second one ----
    if table is not None:
        _start, tend, rows = table
        default_values = {
            "Revision": "1",
            "Created": created or "\u2014",
            "Last modified": modified or "\u2014",
            "Status": bold_status or "active",
        }
        values = {row: default_values[row] for row in MANDATORY_ROWS}
        # an existing row keeps its own value
        for row, idx in rows.items():
            cell = lines[idx].strip().strip("|").split("|")
            if len(cell) >= 2:
                values[row] = cell[-1].strip()
        if any(r not in rows for r in MANDATORY_ROWS):
            lines = complete_table(lines, table, values)
            actions.append("complete-table")
            table = find_table(lines)
            if table is None:
                # unreachable: a table was just written back at the same position.
                # Named rather than unpacked blind, so a future refactor that breaks
                # that invariant fails loudly instead of raising TypeError.
                return "skip-unrepairable", None, ""
            _start, tend, rows = table

        # A document can carry BOTH a canonical table and a pre-existing bold-line
        # header below it (an earlier pass inserted the table without migrating the
        # header). Two Revision headers inside the bump tool's 40-line window make
        # `doc_revision_bump.sh` refuse with "ambiguous, nothing written", so the bold
        # run is absorbed here too. The bold values WIN over the synthesised cells:
        # they are the document's own recorded history, the table's are derived.
        # A ToC inserted by an earlier run sits between the table and the header, so
        # the scan must start past it — otherwise the ToC heading reads as "content"
        # and the document's own header is never absorbed (measured on 3 documents).
        toc2 = find_toc(lines)
        scan_from = tend
        if (
            toc2 is not None
            and toc2[0] >= tend
            and not any(lines[k].strip() for k in range(tend, toc2[0]))
        ):
            scan_from = toc2[1]
        lag_idx, lag_values = find_bold_header(lines, h1_idx, start_after=scan_from)
        if lag_idx:
            for row, cell_idx in rows.items():
                if row in lag_values and lag_values[row] != values.get(row):
                    cell = lines[cell_idx].strip()
                    parts = cell.strip("|").split("|")
                    if len(parts) >= 2:
                        label = parts[0].strip()
                        value = lag_values[row].strip()
                        lines[cell_idx] = f"| {label} | {value} |\n"
            drop = set(lag_idx)
            lines = [ln for i, ln in enumerate(lines) if i not in drop]
            actions.append("absorb-bold")
            table = find_table(lines)
            if table is not None:
                _start, tend, rows = table

        if structured and toc is None:
            pos = tend
            while pos < len(lines) and lines[pos].strip() == "":
                pos += 1
            out = list(lines[:pos])
            if out and not out[-1].endswith("\n"):
                out[-1] = out[-1].rstrip("\n") + "\n"
            if out and out[-1].strip() != "":
                out.append("\n")
            out.append(toc_block(heads) + "\n")
            if pos < len(lines) and lines[pos].strip() != "":
                out.append("\n")
            out.extend(lines[pos:])
            lines = out
            actions.append("insert-toc")
        elif structured and toc is not None:
            actions.append("toc-present")

        new_text = "".join(lines)
        if not actions or new_text == text:
            # nothing structural left to do; fall through to the stale-ToC report
            if structured and toc is not None:
                s2, e2 = toc
                if "".join(lines[s2:e2]).rstrip("\n") != toc_block(heads).rstrip("\n"):
                    if REFRESH_TOC:
                        out = list(lines[:s2])
                        out.append(toc_block(heads) + "\n")
                        if e2 < len(lines) and lines[e2].strip() != "":
                            out.append("\n")
                        out.extend(lines[e2:])
                        refreshed = "".join(out)
                        if refreshed != text:
                            return "refresh-toc", refreshed, ""
                    return "noop-stale-toc", None, ""
            return "noop", None, ""
        return "+".join(actions), new_text, ""

    # --- no table: absorb any bold-line header, then insert the canonical table --
    revision = bold_values.get("Revision", "1")
    if not re.fullmatch(r"\d+", revision or ""):
        revision = "1"
    if bold_values.get("Created"):
        # a captured `**Created:**` is the document's own record — preferred over the
        # git-derived date, which for an uncommitted file can be later than it should.
        created = bold_values["Created"][:10]
    # Take the LATER of the two observed instants: a bold `Last modified` is a real
    # recorded edit and git's last-commit date is a real recorded commit; the
    # document's most recent known modification is whichever is newer.
    last_mod = modified or ""
    prior = bold_values.get("Last modified") or ""
    if prior and (not last_mod or prior[:10] >= last_mod[:10]):
        last_mod = prior
    last_mod = last_mod or "\u2014"
    if created and last_mod != "\u2014" and created > last_mod[:10]:
        created = last_mod[:10]
    status = bold_status or "active"
    body = "".join(
        [
            "| Field | Value |\n",
            "|---|---|\n",
            f"| Revision | {revision} |\n",
            f"| Created | {created or chr(0x2014)} |\n",
            f"| Last modified | {last_mod} |\n",
            f"| Status | {status} |\n",
        ]
    )

    head_end = h1_idx + 1
    while head_end < len(lines) and lines[head_end].strip() == "":
        head_end += 1
    working = list(lines)
    if bold_idx:
        drop = set(bold_idx)
        working = [ln for i, ln in enumerate(working) if i not in drop]
        head_end = h1_idx + 1
        while head_end < len(working) and working[head_end].strip() == "":
            head_end += 1

    prefix = working[: h1_idx + 1]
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


REFRESH_TOC = False


def main(argv):
    global REFRESH_TOC
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument(
        "--root",
        default=os.path.abspath(
            os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
        ),
    )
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
    skipped_by_dir = {}
    changed = 0
    corrupt = 0
    write_errors = 0
    limited = 0
    for rel in files:
        seen = []
        action, new_text, detail = process(root, rel, dates, seen)
        if limited:
            # --limit stopped the writes, not the corrupt-frontmatter check: a later file that
            # needs a human is still named and still sets exit 3 (review round 4, M3).
            limited += 1
            if action != "skip-corrupt-frontmatter":
                continue
        counts[action] = counts.get(action, 0) + 1
        if action == "skip-corrupt-frontmatter":
            corrupt += 1
            print(f"SKIP-CORRUPT-FRONTMATTER {rel} ({detail})")
        if action == "skip-no-h1":
            top = rel.split("/")[0] if "/" in rel else "(root)"
            skipped_by_dir[top] = skipped_by_dir.get(top, 0) + 1
        if new_text is not None:
            changed += 1
            if not args.quiet:
                verb = "DONE " if apply_mode else "WOULD"
                print(f"{verb} {action:<12} {rel}")
            if apply_mode:
                try:
                    _pf.write_guarded(os.path.join(root, rel), seen[0], new_text)
                except (_pf.GuardError, OSError) as exc:
                    write_errors += 1
                    print(f"ERROR-WRITE {rel} ({exc})")
            if args.limit and changed >= args.limit:
                limited = 1

    print()
    print(
        "mode:   "
        + ("apply" if apply_mode else "dry-run")
        + (" +refresh-toc" if REFRESH_TOC else "")
    )
    print(f"root:   {root}")
    print(f"in-scope tracked *.md: {len(files)}")
    for key in sorted(counts):
        print(f"  {key:<18} {counts[key]}")
    if skipped_by_dir:
        print("skip-no-h1 composition (top-level dir -> count):")
        for name, n in sorted(skipped_by_dir.items(), key=lambda kv: -kv[1])[:10]:
            print(f"  {name:<18} {n}")
    print(f"files changed:         {changed}")
    if limited:
        print(f"-- limit {args.limit} reached: {limited - 1} later file(s) not processed; "
              "corrupt-frontmatter check still run on them")
    if write_errors:
        print(f"write errors:          {write_errors} file(s) not written, listed above (exit 1)")
    if corrupt:
        print(f"corrupt frontmatter:   {corrupt} file(s) left alone, listed above (exit 3)")
    return 3 if corrupt else (1 if write_errors else 0)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
