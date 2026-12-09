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
#   (conservative-safe default on an unresolvable signal). THAT RESIDUE IS NOW RESOLVED, and none of
#   it by inventing a title: 2 documents were real documents missing only an H1 and were repaired,
#   and the other 32 are fragment, generator or template output, or hash-pinned captures whose bytes
#   may not change, each recorded with its reason in the exemption list described below.
#
#   DECISION — THE NO-H1 REFUSAL HAS ONE DECLARED EXEMPTION LIST, AND NOTHING ELSE. A refusal is
#   honest but invisible debt: the same 32 documents were refused on every run with no record of
#   WHY each one is outside the canon's reach, so nobody could tell a genuine fragment from a
#   document somebody forgot to title. The repair is NOT to invent an H1 and NOT a blanket rule —
#   it is a CLOSED, PER-DOCUMENT, JUSTIFIED list the tool reads:
#   `doc_header_scaffold_exemptions.tsv`, three TAB-separated columns per row (repo-relative
#   path, a reason from a closed set, a justification that says WHY). The fence (`§11.4.224(E)`
#   style, matching `config/git_env_class_exemptions.tsv`): a row may only legitimise a document
#   that really is `refused-noh1`; a row for an absent document, for a document that has an H1
#   (fixable), or for one already compliant is STALE and counts as debt, so an exemption can never
#   outlive its justification. No globs, no directory prefixes, no absolute paths, no duplicate
#   rows, and a reason outside the closed set is a CONFIGURATION ERROR (exit 2) — an unreadable or
#   malformed list FAILS CLOSED and exempts nothing, never "everything". An ABSENT list is not an
#   error: a consumer project that ships none simply has zero exemptions, which is the reusable
#   default and leaves the refusal visible.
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
#     --exemptions F   the no-H1 exemption list (default: `doc_header_scaffold_exemptions.tsv`
#                      next to this script). Absent = zero exemptions; unreadable or malformed =
#                      a configuration error, exit 2, nothing exempted.
#     --quiet          suppress the per-file detail; print only the summary
#     -h, --help       print this header
#
# Inputs
#   The tracked `*.md` files under `<root>/docs/` — the canon's IN-scope set, minus the OUT-scope
#   basenames listed above. Plus the exemption list (see `--exemptions`), whose rows carry exactly
#   three TAB-separated fields: repo-relative path, reason from the closed set
#   `{machine-consumed-prompt, machine-consumed-template, generated-fragment,
#   captured-evidence-fragment, hash-pinned-evidence}`, and a justification of at least 20
#   characters. `#` comments and blank lines are ignored. No network, no git.
#
# Outputs
#   One line per document that is not already compliant — `CREATE`, `NORMALIZE`, `REFUSE-noh1`,
#   `EXEMPT-noh1`, `SKIP-generated`, `STALE-EXEMPT`, plus `SKIP-CORRUPT-FRONTMATTER` (a header
#   table, ToC, bold header line or header row already inside pi's frontmatter; printed even
#   with --quiet) and `ERROR-WRITE` (a file that could not be written) — then a summary carrying the counts (total
#   scanned, ok, created, normalised, refused-no-h1, exempt-no-h1, stale-exempt, date-only) and
#   the final verdict banner. `--quiet` prints only the summary. Exit code is the contract, not
#   the wording:
#
#     0  every IN-scope document satisfies the mandate or is covered by a valid exemption (in
#        --check mode: nothing to do)
#     1  debt remains: at least one document still lacks a header (--check), a refusal made a
#        repair impossible (either mode), or an exemption row is STALE. Refusals and stale rows
#        are ALWAYS non-zero — a document this script cannot repair, and a row whose justification
#        no longer holds, are both owed work, not a pass.
#     3  at least one document was left alone because its frontmatter already holds header
#        content (pi_frontmatter.corrupt_frontmatter); those documents need a human, and a
#        file is never repaired by adding a second header under the H1.
#     2  usage error or configuration error: unknown flag, bad --timestamp, a --root that is not a
#        directory, or an exemption list that cannot be read or has a malformed row. On a
#        configuration error NOTHING is exempted (fail closed).
#
# Side-effects
#   --apply rewrites files through pi_frontmatter.write_guarded: it refuses a frontmatter change,
#   a read-only file and an edit made by someone else since the scan read the file
#   (`ERROR-WRITE`, exit 1). Text is inserted, or one timestamp token on the header's own line is
#   substituted (never a search of the whole text, which could hit the same text inside the
#   frontmatter); every other byte is written back as read (CR LF and bytes that are not valid
#   UTF-8 included), and hard links, mode, group, ACL and xattrs are kept
#   (docs/scripts/pi_frontmatter.md says how, and what is not guaranteed). A compliant document is never opened for write. A normalised document counts as
#   compliant, so `--apply --normalize` exits 0 when nothing else is owed.
#
# Dependencies
#   python3 >= 3.11 (stdlib only: argparse, datetime — `datetime.UTC`, os, re, sys,
#   importlib). Measured present on this host 2026-12-04 (CPython 3.14.4). No
#   third-party import, so it runs on any governed consumer with a modern CPython.
#   scripts/testing/pi_frontmatter.py beside this file (the shared frontmatter rule, loaded by
#   path so it also works under `python3 -I`, from beside this file's REAL path); missing,
#   broken (it does not load) or incomplete (no HEADER_WINDOW, ...) => exit 2, no fallback copy.
#
# Cross-references
#   docs/scripts/doc_header_scaffold.md   (external user guide, §11.4.18)
#   scripts/testing/doc_header_scaffold_exemptions.tsv  (the closed, justified no-H1 exemption list)
#   scripts/testing/tests/test_doc_header_scaffold.sh   (behavioural + fence test, 51 assertions)
#   scripts/testing/doc_revision_bump.sh  (the ONE bump mechanism; this script does not bump)
#   docs/scripts/doc_revision_bump.md     (that tool's user guide)
#   §11.4.44 (the mandate + its IN/OUT scope), §11.4.6 (no fabrication of a timestamp),
#   §11.4.201(4) (conservative-safe refusal on an unresolvable signal), §11.4.227 (one
#   mechanism per purpose), §11.4.18 (this documentation block and its companion guide)
"""Scaffold/canonicalise §11.4.44 revision headers. See the in-source block above."""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import datetime as _dt
import importlib.util
import os
import re
import sys


def _load_shared_rule():
    """Load pi_frontmatter.py from this script's own directory, or stop (exit 2).

    The frontmatter boundary is implemented ONCE there and shared with
    backfill_md_metadata.py. A private copy here drifted from it in review round 2 of the
    2026-12-08 fix (an exact `---` closer, no BOM strip) and no test noticed; loading the
    single implementation removes that class of defect. The directory is that of this
    file's REAL path (a file planted beside a symlink is not loaded); a missing, broken or
    incomplete module stops the tool with exit 2, never a traceback with exit 1 (which this
    tool uses for "debt remains"). Test: F34 in tests/testing/test_backfill_frontmatter.sh.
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

# --- the no-H1 exemption fence ---------------------------------------------------------------
# The list ships next to this script so it is inherited with the tool. A consumer project that
# has no such file simply has zero exemptions: the absent-file case is the reusable default, and
# it keeps the refusal visible rather than inventing a pass. A present file that cannot be READ,
# or that contains one malformed row, is a CONFIGURATION ERROR (exit 2) with nothing exempted.
EXEMPTIONS_BASENAME = "doc_header_scaffold_exemptions.tsv"

# Closed reason set. A row's reason says WHY the document is outside §11.4.44's reach; an
# invented reason is rejected, so the list cannot grow a reason nobody reviewed.
EXEMPT_REASONS = {
    "machine-consumed-prompt":
        "a tool reads this file as an instruction body (and parses a YAML front matter header), "
        "so a heading or a revision block would be injected into what its consumer sees",
    "machine-consumed-template":
        "a generator reads this file as a template whose leading bytes are structural, so adding "
        "a heading would change or corrupt the generated output",
    "generated-fragment":
        "an in-tree generator emits this file verbatim and its output format carries no H1 by "
        "construction; editing it would be overwritten or would break the generator contract",
    "captured-evidence-fragment":
        "a raw captured excerpt, table or snapshot of a run, saved as evidence; a title would be "
        "a title the evidence never had",
    "hash-pinned-evidence":
        "a captured evidence artefact whose bytes are recorded by sha256 in a sibling README or "
        "SHA256SUMS; editing it would break that recorded hash",
}

# Rejected path shapes: a pattern, a directory prefix or an absolute path would let one row cover
# documents nobody justified, which is the blanket exemption this fence exists to make impossible.
EXEMPT_PATH_FORBIDDEN_CHARS = set("*?[]{}\\")
EXEMPT_JUSTIFICATION_MIN = 20


REV_BOLD = re.compile(r"^\s*\*\*Revision:\*\*\s*(\d+)\s*$", re.MULTILINE)
LM_BOLD = re.compile(r"^\s*\*\*Last modified:\*\*\s*(.+?)\s*$", re.MULTILINE)
REV_TABLE = re.compile(r"^\|\s*Revision\s*\|\s*(\d+)\s*\|", re.MULTILINE)
LM_TABLE = re.compile(r"^\|\s*(?:Last modified|Last updated|Written)\s*\|\s*([^|]+?)\s*\|", re.MULTILINE)

H1 = re.compile(r"^#\s+\S")
ISO_Z = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
ISO_OFFSET = re.compile(r"^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})([+-])(\d{2}):(\d{2})")
DATE_ONLY = re.compile(r"^\d{4}-\d{2}-\d{2}$")

# The header is read from the head of the document, never from a `**Revision:**` line quoted in
# the body of a long report. 40 lines is the window `doc_revision_bump.sh` uses and documents
# (measured there: the first Revision line is at line 6 at worst across 277 documents).
HEADER_WINDOW = _pf.HEADER_WINDOW

# The frontmatter boundary is pi 1.8.0's extractFrontmatter rule, implemented once in
# pi_frontmatter.py. Frontmatter lines are never H1 or header lines: a YAML `# comment` must
# not be taken as the H1 (the header would land INSIDE the frontmatter and break the loader).
_fm_end = _pf.frontmatter_end


def _lines(text):
    """Lines split on `\\n` only, ends kept (pi's line model; see pi_frontmatter.py)."""
    return _pf.split_lines(text)


def _field(lines, bold, table):
    """(line index, match) of the first line in the header window that matches `bold`, else
    the first that matches `table`, else (None, None). Searched line by line over the BODY
    window only, so a match is never a line of pi's frontmatter (review round 4, I2)."""
    start, end = _pf.header_window(lines, HEADER_WINDOW)
    for rx in (bold, table):
        for i in range(start, end):
            m = rx.match(lines[i])
            if m:
                return i, m
    return None, None


def _body_text(text):
    """The text below pi's frontmatter (all of it when there is none)."""
    lines = _lines(text)
    start = _pf.body_start(lines)
    return "".join(lines[start:])


def _has_h1(text):
    lines = _lines(text)
    return any(H1.match(line) for line in lines[_pf.body_start(lines):])


def load_exemptions(path):
    """Read the no-H1 exemption list. Return (rows, errors).

    `rows` maps a repo-relative path to (reason, justification); it is an empty dict when the file
    is absent (a consumer with no list has zero exemptions). `errors` is a non-empty list when the
    file is present but unreadable or holds any malformed row, and the caller MUST then fail closed
    (exit 2, nothing exempted) rather than proceed with a partial list.
    """
    rows = {}
    if not os.path.exists(path):
        return rows, []
    try:
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
    except OSError as exc:
        return {}, [f"cannot read {path}: {exc}"]
    except UnicodeDecodeError as exc:
        return {}, [f"cannot decode {path} as UTF-8: {exc}"]

    errors = []
    for n, line in enumerate(text.splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 3:
            errors.append(
                f"line {n}: expected 3 TAB-separated fields (path, reason, justification), "
                f"got {len(parts)}")
            continue
        rel, reason, why = parts[0].strip(), parts[1].strip(), parts[2].strip()
        if not rel:
            errors.append(f"line {n}: empty path")
            continue
        if rel.startswith("/") or os.path.isabs(rel) or (len(rel) > 1 and rel[1] == ":"):
            errors.append(f"line {n}: {rel!r} is not a repo-relative path")
            continue
        if rel.endswith("/"):
            errors.append(
                f"line {n}: {rel!r} is a directory prefix; an exemption names ONE document, "
                "never a blanket")
            continue
        if EXEMPT_PATH_FORBIDDEN_CHARS.intersection(rel):
            errors.append(
                f"line {n}: {rel!r} contains a pattern character; an exemption names ONE "
                "document, never a glob")
            continue
        if ".." in rel.split("/"):
            errors.append(f"line {n}: {rel!r} escapes the project root")
            continue
        if reason not in EXEMPT_REASONS:
            errors.append(
                f"line {n}: reason {reason!r} is not in the closed set "
                f"({', '.join(sorted(EXEMPT_REASONS))})")
            continue
        if len(why) < EXEMPT_JUSTIFICATION_MIN:
            errors.append(
                f"line {n}: justification for {rel!r} is {len(why)} chars; at least "
                f"{EXEMPT_JUSTIFICATION_MIN} are required, and it must say WHY the document is "
                "outside §11.4.44's reach")
            continue
        if rel in rows:
            errors.append(f"line {n}: {rel!r} already has a row (one row per document)")
            continue
        rows[rel] = (reason, why)
    return rows, errors


class Doc:
    __slots__ = ("detail", "path", "rel", "snap", "state", "text")

    def __init__(self, path, rel, snap):
        self.path = path
        self.rel = rel
        self.snap = snap
        self.text = snap.text if snap is not None else ""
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
    lines = _lines(doc.text)
    rev = _field(lines, REV_BOLD, REV_TABLE)[1]
    lm = _field(lines, LM_BOLD, LM_TABLE)[1]
    has_h1 = _has_h1(doc.text)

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
    lines = _lines(doc.text)
    start = _pf.body_start(lines)
    for i, line in enumerate(lines):
        if start and i < start:
            continue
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
    lines = _lines(doc.text)
    idx, lm = _field(lines, LM_BOLD, LM_TABLE)
    if lm is None:
        return None
    value = lm.group(1).strip()
    token = value.split()[0]
    utc = to_utc_z(token)
    if utc is None:
        return None
    # Edit ONLY that line of the body, and only the token's own position in it: a search-and-
    # replace over the whole text would hit the same text earlier, e.g. quoted inside a
    # frontmatter value (review round 4, I2).
    k = lm.start(1) + lm.group(1).index(token)
    line = lines[idx]
    lines[idx] = line[:k] + utc + line[k + len(token):]
    return "".join(lines)


def write_document(doc, new_text):
    """Write through the one guarded writer (pi_frontmatter.write_guarded). None on success,
    else the reason; the document is then untouched (read-only target, or a new text that
    would change pi's frontmatter)."""
    try:
        _pf.write_guarded(doc.path, doc.snap, new_text)
    except (_pf.GuardError, OSError) as exc:
        return str(exc)
    return None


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
                snap = _pf.read_doc(path)
            except OSError as exc:
                d = Doc(path, rel, None)
                d.state, d.detail = "unreadable", str(exc)
                out.append(d)
                continue
            out.append(Doc(path, rel, snap))
    return out


def main(argv):
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.dirname(
        os.path.abspath(__file__)))))
    ap.add_argument("--exemptions", default=os.path.join(
        os.path.dirname(os.path.abspath(__file__)), EXEMPTIONS_BASENAME))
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
                                 (line.removeprefix("#")))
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

    # Fail closed: a present-but-broken list exempts NOTHING and stops the run, so a typo can
    # never turn into a silent pass over documents nobody justified.
    exemptions, ex_errors = load_exemptions(args.exemptions)
    if ex_errors:
        for err in ex_errors:
            sys.stderr.write(f"doc_header_scaffold: exemption configuration error: {err}\n")
        sys.stderr.write(
            "doc_header_scaffold: FAIL CLOSED — nothing is exempted; fix "
            f"{args.exemptions} (see docs/scripts/doc_header_scaffold.md)\n")
        return 2

    used_exemptions = set()
    docs = walk_scope(args.root)
    counts = {"ok": 0, "ok-annotated": 0, "ok-date-only": 0, "missing": 0,
              "offset": 0, "refused-noh1": 0, "exempt-noh1": 0, "stale-exempt": 0,
              "unreadable": 0, "created": 0, "normalised": 0, "generated-exempt": 0,
              "corrupt-frontmatter": 0, "write-error": 0}

    for doc in docs:
        if doc.state == "unreadable":
            counts["unreadable"] += 1
            if not args.quiet:
                print(f"UNREADABLE\t{doc.rel}\t{doc.detail}")
            continue
        reason = _pf.corrupt_frontmatter(_lines(doc.text))
        if reason:
            # The damage state of commit 318e1ec5: a header already INSIDE the frontmatter. A
            # second header under the body H1 would hide it; a human must repair the file.
            # Reported even with --quiet, and the run exits 3 (review round 4, I3).
            counts["corrupt-frontmatter"] += 1
            print(f"SKIP-CORRUPT-FRONTMATTER\t{doc.rel}\t({reason})")
            continue
        if GENERATED_MARKER.search(_body_text(doc.text)[:2000]):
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
            if doc.rel in exemptions:
                reason, why = exemptions[doc.rel]
                used_exemptions.add(doc.rel)
                counts["exempt-noh1"] += 1
                if not args.quiet:
                    print(f"EXEMPT-noh1\t{doc.rel}\t{reason}: {why}")
                continue
            counts["refused-noh1"] += 1
            if not args.quiet:
                print(f"REFUSE-noh1\t{doc.rel}\tno H1 to carry the header (§11.4.44)")
            continue

        if state == "missing":
            counts["missing"] += 1
            if apply_mode:
                err = write_document(doc, insert_header(doc, timestamp))
                if err:
                    counts["write-error"] += 1
                    print(f"ERROR-WRITE\t{doc.rel}\t{err}")
                    continue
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
                err = write_document(doc, new_text)
                if err:
                    counts["write-error"] += 1
                    print(f"ERROR-WRITE\t{doc.rel}\t{err}")
                    continue
                counts["normalised"] += 1
                if not args.quiet:
                    print(f"NORMALIZE\t{doc.rel}\t{detail} -> {to_utc_z(detail)}")
            elif not args.quiet:
                print(f"OFFSET\t{doc.rel}\t{detail}")
            continue

    # The fence. A row that covered no refusal — the document is absent, or it has an H1 and is
    # therefore fixable, or it is already compliant — is STALE: an exemption may not outlive its
    # justification, so it is reported by name and counted as debt.
    for rel in sorted(set(exemptions) - used_exemptions):
        counts["stale-exempt"] += 1
        if not args.quiet:
            print(f"STALE-EXEMPT\t{rel}\trow covers no refused-noh1 document "
                  "(absent, fixable, or already compliant): remove or correct the row")

    # A header this run CREATED is no longer a missing header. Without this subtraction `--apply`
    # returned 1 after a successful repair, which contradicts its own exit contract (1 = a refusal
    # or an unfixable document, not "I just fixed it") and is the §11.4.201(1) false-positive class:
    # a tool that reports FAIL on a clean state. Measured 2026-12-04 by
    # tests/test_doc_header_scaffold.sh T1c before the fix; `--check` accounting is unchanged.
    if apply_mode:
        counts["missing"] -= counts["created"]
        # Same for a timestamp this run normalised: it is no longer an offset (review round 4, M1).
        counts["offset"] -= counts["normalised"]

    total = len(docs)
    compliant = counts["ok"] + counts["ok-annotated"] + counts["ok-date-only"]
    # In an --apply run the headers this run wrote ARE compliant at the end of the run; without
    # this the same-run summary undercounts compliance by `created` and disagrees with the very
    # next --check over the tree it just repaired. Reporting only ("created" still names them).
    compliant += counts["created"] + counts["normalised"]
    debt = (counts["missing"] + counts["offset"] + counts["refused-noh1"]
            + counts["unreadable"] + counts["stale-exempt"])
    print(
        f"SUMMARY total={total} compliant={compliant} "
        f"(ok={counts['ok']} annotated={counts['ok-annotated']} "
        f"date-only={counts['ok-date-only']}) "
        f"missing={counts['missing']} offset={counts['offset']} "
        f"refused-noh1={counts['refused-noh1']} exempt-noh1={counts['exempt-noh1']} "
        f"stale-exempt={counts['stale-exempt']} unreadable={counts['unreadable']} "
        f"generated-exempt={counts['generated-exempt']} "
        f"created={counts['created']} normalised={counts['normalised']} "
        f"corrupt-frontmatter={counts['corrupt-frontmatter']} write-error={counts['write-error']}"
    )

    if counts["corrupt-frontmatter"]:
        # Exit 3 wins over 1, as in backfill_md_metadata.py: the listed files need a human.
        print(f"VERDICT: FAIL ({counts['corrupt-frontmatter']} document(s) with a header INSIDE "
              "the frontmatter, listed above as SKIP-CORRUPT-FRONTMATTER; exit 3)")
        return 3

    if debt:
        print(f"VERDICT: FAIL (§11.4.44 debt remains: {debt} document(s))")
        return 1
    print("VERDICT: PASS (every IN-scope document carries a canonical revision header)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
