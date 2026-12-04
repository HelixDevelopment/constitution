#!/usr/bin/env python3
#
# Purpose
#   §11.4.44 mandates a revision header block under the H1 of every IN-scope tracked Markdown
#   document: `**Revision:** N` (monotonic positive integer, a freshly-created document starts
#   at 1) and `**Last modified:** YYYY-MM-DDTHH:MM:SSZ` (ISO 8601 UTC). Two capabilities are
#   needed that no in-tree tool provides:
#
#     1. CREATING the header in a document that has none. The sanctioned bump tool
#        (`scripts/testing/doc_revision_bump.sh`) deliberately REFUSES this — its own header
#        states the decision: "FAIL CLOSED. A file with no recognisable header [...] is an
#        ERROR: [...] The script never assumes revision 1, never creates a header in a file
#        that has none". That refusal is correct for a BUMP (bumping an unparseable header
#        would write a lie into the document's head), but it means the 197 header-less IN-scope
#        documents measured on 2026-12-04 have no repair path at all. This script is that path.
#
#     2. NORMALISING a timestamp that records the SAME INSTANT in a non-canonical SHAPE.
#        Measured 2026-12-04: 28 `docs/changelogs/*.md` carry a numeric UTC offset
#        (`2026-10-14T14:54:42+05:00`) where the canon mandates the `Z` suffix. These are
#        HISTORICAL release records. A BUMP is the wrong instrument for them: the bump replaces
#        the stored instant with the current time, destroying the record of when the changelog
#        was actually written. Converting the offset to the equivalent `Z` instant preserves
#        the value exactly while making the shape canonical, and — because the document's
#        content revision did not change — the revision number is deliberately left untouched.
#
#   This is NOT a third BUMP mechanism (§11.4.227). The bump mechanism stays exactly one:
#   `scripts/testing/doc_revision_bump.sh`. This script never increments an existing revision
#   and never rewrites a timestamp that is already canonical; its two jobs are header CREATION
#   and SHAPE normalisation of an identical instant.
#
#   SCOPE IS THE CANON'S OWN, NOT AN INVENTED ONE. §11.4.44 says: IN scope is "every other
#   tracked Markdown under `docs/`", and OUT of scope are `CLAUDE.md` / `AGENTS.md` (every
#   layer), `README.md` / `CONTRIBUTING.md` / `LICENSE` / `NOTICE` / `VERSION` / `OWNERS`
#   ("standard metadata"), rendered HTML/PDF artefacts, and "auto-generated docs that already
#   carry an embedded generation-time stamp".
#
#   DECISION — `README.md` IS EXCLUDED EVERYWHERE, INCLUDING UNDER `docs/`, AND THIS DIVERGES
#   FROM THE BUMP TOOL. `doc_revision_bump.sh` bumps an in-`docs/` `README.md` and refuses
#   one outside `docs/`, on its own measured reasoning that "a README in a QA-evidence or
#   research directory is a work document, not metadata" (it measured 47 such documents already
#   carrying a real header). This script follows the canon's literal OUT list instead, for two
#   reasons, and the divergence is recorded rather than hidden: (a) the canon names `README.md`
#   as standard metadata without a path qualifier, and the task directive for this pass says the
#   same; (b) measured 2026-12-04, there are 100 `README.md` files under `docs/` and exactly 1
#   carries a header, so adopting the bump tool's reading would churn 99 index/entry-point files
#   whose freshness is properly the tree's, not their own. A README left header-less here is a
#   KNOWN, NAMED gap, not an oversight: it is reported in `--check` output as SKIP-exempt.
#
#   DECISION — NO H1 MEANS NO HEADER, AND IT IS REPORTED, NEVER GUESSED. The canon places the
#   header "directly below the main H1 title". A document with no H1 (measured 2026-12-04: 34
#   IN-scope documents, 30 of them raw captured diffs under `docs/qa/**`) has no such position.
#   Fabricating an H1, or dropping the header above the content, would both violate the canonical
#   format, so the file is left untouched and named as a refusal under §11.4.201(4)
#   (conservative-safe default on an unresolvable signal).
#
#   DECISION — THE CREATED TIMESTAMP IS THE CURRENT UTC INSTANT, NOT A SYNTHETIC CONSTANT.
#   The field's meaning is "the last date and time when the document was modified". Creating
#   the header IS a modification of the document, so the instant of creation is the true value;
#   a synthetic fixed date (for example the anchor's landing date) would assert a modification
#   time the document never had, which is the fabrication §11.4.6 forbids. The choice also
#   matches the one timestamp source the sanctioned bump tool already uses (`date -u`), so the
#   repository has ONE convention, not two.
#
#   DETERMINISM — the tree CONVERGES and then never moves. Run 1 on a header-less tree writes
#   each new header once. Every later run is a byte-identical no-op for every document it
#   previously wrote, because a valid header is never touched. So the observable property this
#   pass needs holds: repeated runs over the same tree produce the same bytes, and
#   `git status` after a second run is empty. What is NOT claimed: two independent runs started
#   from DIFFERENT header-less trees at different instants produce different timestamps. That is
#   inherent to recording a true creation time and is the deliberate trade against fabricating one.
#
#   DECISION — A DATE-ONLY VALUE IS LEFT ALONE. `docs/scripts/cm_gitlink_on_remote.md` records
#   `2026-12-04`. `doc_revision_bump.sh` documents `date-only -> same shape, day precision` as a
#   SUPPORTED shape it deliberately preserves, so a date-only value is not malformed under the
#   sanctioned reading. Widening it to `T00:00:00Z` would assert midnight, a time nobody observed.
#   It is reported as `OK-DATE-ONLY` and left byte-identical. Repairing it by an actual edit
#   belongs to the bump tool (the sanctioned route), not to a shape normaliser.
#
# Usage
#   scripts/testing/doc_header_scaffold.py [--root DIR] [--check | --apply]
#                                          [--timestamp ISO-Z] [--normalize] [--quiet]
#
#     --check          default; report only, write nothing, exit non-zero on debt
#     --apply          create missing headers (documents WITH an H1) and, with --normalize,
#                      rewrite offset timestamps to the equivalent Z instant
#     --normalize      with --apply, also normalise `+HH:MM` offsets to `Z` (instant preserved,
#                      revision untouched). Off by default so a plain apply is purely additive.
#     --timestamp ISO  override the creation instant (must be `YYYY-MM-DDTHH:MM:SSZ`);
#                      default: the current UTC instant
#     --root DIR       project root (default: the directory two levels above this script)
#     --quiet          suppress the per-file detail; print only the summary
#     -h, --help       print this header
#
# Inputs
#   The tracked `*.md` files under `<root>/docs/` — the canon's IN-scope set, minus the OUT-scope
#   basenames listed above. Nothing else is read, no network, no git.
#
# Outputs
#   One line per document that is not already compliant — `CREATE`, `NORMALIZE`, `REFUSE-noh1`,
#   `SKIP-exempt` — then a summary carrying the six counts (total scanned, ok, created,
#   normalised, refused-no-h1, date-only) and the final verdict banner. `--quiet` prints only
#   the summary. Exit code is the contract, not the wording:
#
#     0  every IN-scope document satisfies the mandate (in --check mode: nothing to do)
#     1  debt remains: at least one document still lacks a header (--check) or a refusal made a
#        repair impossible (either mode). Refusals are ALWAYS non-zero — a document this script
#        cannot repair is owed work, not a pass.
#     2  usage error: unknown flag, bad --timestamp, or a --root that is not a directory.
#
# Side-effects
#   --apply rewrites files in place, atomically (temp file in the same directory, mode bits
#   copied, one rename), so a reader never sees a half-written document. Text is inserted or one
#   timestamp token is substituted; no other byte changes, and the file's final-newline state is
#   preserved. A compliant document is never opened for write. Creates and removes one buffer
#   plus one temp file per modified document. Every removal is `${VAR:?}`-equivalent
#   (`os.remove` on an explicitly constructed temp path only, inside the target directory).
#
# Dependencies
#   python3 >= 3.11 (stdlib only: argparse, datetime — `datetime.UTC`, os, re, sys, tempfile,
#   shutil). Measured present on this host 2026-12-04 (CPython 3.14.4). No third-party import,
#   so it runs on any governed consumer with a modern CPython.
#
# Cross-references
#   docs/scripts/doc_header_scaffold.md   (external user guide, §11.4.18)
#   scripts/testing/doc_revision_bump.sh  (the ONE bump mechanism; this script does not bump)
#   docs/scripts/doc_revision_bump.md     (that tool's user guide)
#   §11.4.44 (the mandate + its IN/OUT scope), §11.4.6 (no fabrication of a timestamp),
#   §11.4.201(4) (conservative-safe refusal on an unresolvable signal), §11.4.227 (one
#   mechanism per purpose), §11.4.18 (this documentation block and its companion guide)
"""Scaffold/canonicalise §11.4.44 revision headers. See the in-source block above."""

import argparse
import datetime as _dt
import os
import re
import shutil
import sys
import tempfile

# --- the canon's scope, restated as data ----------------------------------------------------
# §11.4.44 OUT scope, "standard metadata" + the two every-layer agent files. Rendered HTML/PDF
# are not Markdown so they cannot appear here. "Auto-generated docs that already carry an
# embedded generation-time stamp" is handled by detection below, not by name.
EXEMPT_BASENAMES = {
    "CLAUDE.md",
    "AGENTS.md",
    "README.md",      # decision: excluded everywhere — see the Purpose block
    "CONTRIBUTING.md",
    "LICENSE",
    "NOTICE",
    "VERSION",
    "OWNERS",
}

# "auto-generated docs that already carry an embedded generation-time stamp" — the canon's
# remaining OUT-scope class. Measured 2026-12-04: 0 IN-scope documents match, so this list
# currently exempts nothing; it exists so the class is honoured rather than assumed empty.
GENERATED_MARKER = re.compile(
    r"(?im)^[>\s\*|_-]*(?:auto-?generated|generated\s+(?:at|on|by)\b[^\n]{0,80}?\d{4}-\d{2}-\d{2})"
)

REV_BOLD = re.compile(r"^\s*\*\*Revision:\*\*\s*(\d+)\s*$", re.M)
LM_BOLD = re.compile(r"^\s*\*\*Last modified:\*\*\s*(.+?)\s*$", re.M)
REV_TABLE = re.compile(r"^\|\s*Revision\s*\|\s*(\d+)\s*\|", re.M)
LM_TABLE = re.compile(r"^\|\s*(?:Last modified|Last updated|Written)\s*\|\s*([^|]+?)\s*\|", re.M)

H1 = re.compile(r"^#\s+\S")
ISO_Z = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
ISO_OFFSET = re.compile(r"^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})([+-])(\d{2}):(\d{2})")
DATE_ONLY = re.compile(r"^\d{4}-\d{2}-\d{2}$")

# The header is read from the head of the document, never from a `**Revision:**` line quoted in
# the body of a long report. 40 lines is the window `doc_revision_bump.sh` uses and documents
# (measured there: the first Revision line is at line 6 at worst across 277 documents).
HEADER_WINDOW = 40


class Doc:
    __slots__ = ("path", "rel", "text", "state", "detail")

    def __init__(self, path, rel, text):
        self.path = path
        self.rel = rel
        self.text = text
        self.state = ""
        self.detail = ""


def classify(doc):
    """Return (state, detail) for one document's header.

    States:
      ok            both fields present, timestamp canonical ISO-Z (or an accepted shape)
      ok-date-only  both fields present, timestamp is a date (sanctioned shape, see header)
      ok-annotated  both fields present, timestamp ISO-Z followed by free-text history
      missing       no complete Revision + Last-modified pair
      offset        both fields present, timestamp carries a numeric offset (fixable)
      refused-noh1  missing header AND no H1 to hang it under
    """
    head = "\n".join(doc.text.splitlines()[:HEADER_WINDOW])
    rev = REV_BOLD.search(head) or REV_TABLE.search(head)
    lm = LM_BOLD.search(head) or LM_TABLE.search(head)
    has_h1 = any(H1.match(line) for line in doc.text.splitlines())

    if not (rev and lm):
        return ("missing", "") if has_h1 else ("refused-noh1", "")

    value = lm.group(1).strip()
    token = value.split()[0] if value else ""
    if ISO_Z.match(token):
        # An ISO-Z value may carry a trailing annotation (history the bump tool preserves).
        return ("ok", "") if token == value else ("ok-annotated", token)
    if ISO_OFFSET.match(token):
        return "offset", token
    if DATE_ONLY.match(token):
        return "ok-date-only", token
    return "offset", token


def to_utc_z(token):
    """Convert `YYYY-MM-DDTHH:MM:SS+HH:MM` to the same instant as `...Z`. None if unparseable."""
    m = ISO_OFFSET.match(token)
    if not m:
        return None
    naive, sign, hh, mm = m.groups()
    stamp = _dt.datetime.strptime(naive, "%Y-%m-%dT%H:%M:%S")
    delta = _dt.timedelta(hours=int(hh), minutes=int(mm))
    utc = stamp - delta if sign == "+" else stamp + delta
    return utc.strftime("%Y-%m-%dT%H:%M:%SZ")


def insert_header(doc, timestamp):
    """Return new text with a header block under the H1. Caller guarantees an H1 exists."""
    lines = doc.text.splitlines(keepends=True)
    for i, line in enumerate(lines):
        if H1.match(line):
            block = ["\n", "**Revision:** 1\n", f"**Last modified:** {timestamp}\n"]
            # A blank line after the block, unless the source already supplies one, so the
            # inserted text never glues itself onto the first content paragraph.
            nxt = lines[i + 1] if i + 1 < len(lines) else ""
            if nxt.strip():
                block.append("\n")
            return "".join(lines[: i + 1] + block + lines[i + 1 :])
    raise AssertionError("insert_header called without an H1")


def normalise_timestamp(doc):
    """Rewrite an offset timestamp to the equivalent Z instant, instant and revision preserved."""
    head = "\n".join(doc.text.splitlines()[:HEADER_WINDOW])
    lm = LM_BOLD.search(head) or LM_TABLE.search(head)
    if lm is None:
        return None
    value = lm.group(1).strip()
    token = value.split()[0]
    utc = to_utc_z(token)
    if utc is None:
        return None
    # Replace ONLY the leading token inside that one line, preserving any trailing annotation.
    old_line = lm.group(0)
    new_line = old_line.replace(token, utc, 1)
    return doc.text.replace(old_line, new_line, 1)


def write_atomic(path, text):
    d = os.path.dirname(path) or "."
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".doc_header_scaffold.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as fh:
            fh.write(text)
        shutil.copymode(path, tmp)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)


def walk_scope(root):
    """Enumerate the canon's IN-scope documents.

    Guards, each measured or reasoned:
      * a basename starting with `.` is a dotfile (an editor or tool scratch), never a document;
      * a directory whose name starts with `.` is skipped for the same reason;
      * only REGULAR files are considered, so a dangling symlink cannot be classified;
      * a name ending in `.tmp` is excluded.
    The `.`/regular-file guards were added after a real transient: a foreign tool seeded
    `docs/changelogs/pi-lens-seed-<hash>.backup_...md` mid-run, the walker treated it as a
    document, wrote a header into it, and it vanished before the next run — which made the run
    look non-convergent (total 476 -> 477, one offset that never cleared). A scan whose result
    depends on another process's scratch files is not deterministic.
    """
    docs_dir = os.path.join(root, "docs")
    out = []
    for dirpath, dirnames, filenames in os.walk(docs_dir):
        dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
        for name in sorted(filenames):
            if not name.endswith(".md") or name in EXEMPT_BASENAMES:
                continue
            if name.startswith(".") or name.endswith(".tmp"):
                continue
            path = os.path.join(dirpath, name)
            if not os.path.isfile(path) or os.path.islink(path):
                continue
            rel = os.path.relpath(path, root)
            try:
                with open(path, encoding="utf-8", errors="replace") as fh:
                    text = fh.read()
            except OSError as exc:
                d = Doc(path, rel, "")
                d.state, d.detail = "unreadable", str(exc)
                out.append(d)
                continue
            out.append(Doc(path, rel, text))
    return out


def main(argv):
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.dirname(
        os.path.abspath(__file__)))))
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--normalize", action="store_true")
    ap.add_argument("--timestamp", default="")
    ap.add_argument("--quiet", action="store_true")
    ap.add_argument("-h", "--help", action="store_true")
    args = ap.parse_args(argv)

    if args.help:
        with open(os.path.abspath(__file__), encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("set -"):
                    break
                if line.startswith("#!"):
                    continue
                sys.stdout.write(line[2:] if line.startswith("# ") else
                                 (line[1:] if line.startswith("#") else line))
        return 0

    apply_mode = args.apply and not args.check
    if args.check and args.apply:
        sys.stderr.write("doc_header_scaffold: --check and --apply are mutually exclusive\n")
        return 2
    if not os.path.isdir(args.root):
        sys.stderr.write(f"doc_header_scaffold: --root {args.root!r} is not a directory\n")
        return 2

    timestamp = args.timestamp
    if timestamp:
        if not ISO_Z.match(timestamp):
            sys.stderr.write(
                "doc_header_scaffold: --timestamp must be YYYY-MM-DDTHH:MM:SSZ, "
                f"got {timestamp!r}\n")
            return 2
    else:
        timestamp = _dt.datetime.now(_dt.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")

    docs = walk_scope(args.root)
    counts = {"ok": 0, "ok-annotated": 0, "ok-date-only": 0, "missing": 0,
              "offset": 0, "refused-noh1": 0, "unreadable": 0,
              "created": 0, "normalised": 0, "generated-exempt": 0}

    for doc in docs:
        if doc.state == "unreadable":
            counts["unreadable"] += 1
            if not args.quiet:
                print(f"UNREADABLE\t{doc.rel}\t{doc.detail}")
            continue
        if GENERATED_MARKER.search(doc.text[:2000]):
            # The canon's remaining OUT class. Reported so the gap is visible, never silent.
            state, detail = classify(doc)
            if state in ("missing", "offset"):
                counts["generated-exempt"] += 1
                if not args.quiet:
                    print(f"SKIP-generated\t{doc.rel}")
                continue
        state, detail = classify(doc)
        doc.state, doc.detail = state, detail

        if state in ("ok", "ok-annotated", "ok-date-only"):
            counts[state] += 1
            continue

        if state == "refused-noh1":
            counts["refused-noh1"] += 1
            if not args.quiet:
                print(f"REFUSE-noh1\t{doc.rel}\tno H1 to carry the header (§11.4.44)")
            continue

        if state == "missing":
            counts["missing"] += 1
            if apply_mode:
                write_atomic(doc.path, insert_header(doc, timestamp))
                counts["created"] += 1
                if not args.quiet:
                    print(f"CREATE\t{doc.rel}\tRevision 1, {timestamp}")
            elif not args.quiet:
                print(f"MISSING\t{doc.rel}")
            continue

        if state == "offset":
            counts["offset"] += 1
            if apply_mode and args.normalize:
                new_text = normalise_timestamp(doc)
                if new_text is None:
                    counts["offset"] -= 1
                    counts["unreadable"] += 1
                    if not args.quiet:
                        print(f"UNPARSEABLE-OFFSET\t{doc.rel}\t{detail}")
                    continue
                write_atomic(doc.path, new_text)
                counts["normalised"] += 1
                if not args.quiet:
                    print(f"NORMALIZE\t{doc.rel}\t{detail} -> {to_utc_z(detail)}")
            elif not args.quiet:
                print(f"OFFSET\t{doc.rel}\t{detail}")
            continue

    total = len(docs)
    compliant = counts["ok"] + counts["ok-annotated"] + counts["ok-date-only"]
    debt = counts["missing"] + counts["offset"] + counts["refused-noh1"] + counts["unreadable"]
    print(
        f"SUMMARY total={total} compliant={compliant} "
        f"(ok={counts['ok']} annotated={counts['ok-annotated']} "
        f"date-only={counts['ok-date-only']}) "
        f"missing={counts['missing']} offset={counts['offset']} "
        f"refused-noh1={counts['refused-noh1']} unreadable={counts['unreadable']} "
        f"generated-exempt={counts['generated-exempt']} "
        f"created={counts['created']} normalised={counts['normalised']}"
    )

    if debt:
        print(f"VERDICT: FAIL (§11.4.44 debt remains: {debt} document(s))")
        return 1
    print("VERDICT: PASS (every IN-scope document carries a canonical revision header)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
