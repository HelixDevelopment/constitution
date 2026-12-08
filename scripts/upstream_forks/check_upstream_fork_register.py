#!/usr/bin/env python3
"""check_upstream_fork_register.py -- fabrication, integrity and schema check for the third-party upstream register.

Purpose
  Checks the human register (docs/third_party/upstream_fork_register.md, one `| TP-NN |` row per
  third-party candidate) and the machine fork-pin register (docs/dependencies/upstream_forks.tsv)
  against their sources of truth, so neither can claim what the repository does not hold.
  Recognition is fail-closed (round 5): every shape the checker reads is either recognised and
  checked, or refused with a FAIL that names it. "Not recognised" never means "not checked".
    * the register table: the one header line `| ID | ... |`, then its separator, then every line up
      to the first blank line (a GitHub table continues until a blank line, with or without a
      leading '|') must be a row whose ID cell is exactly `TP-<digits>` (ASCII). Any other line in
      that region is a FAIL; a line anywhere else whose first table cell reads as a TP id (after
      Unicode NFKC, emphasis and dash folding) is a FAIL; HTML table or link markup is a FAIL;
      invisible characters and look-alike slashes anywhere, and look-alike dashes or no-break
      spaces in table lines, are a FAIL;
    * the tracked tree: every ';'-separated item of a row's Evidence cell, as a whole, is a
      normalised repo-relative path (or a glob matching at least one tracked file; '*' never crosses
      a '/') to a tracked file; free text, an empty item, a bare file name, a `.` or `..` segment,
      an absolute path, a glob with a line range and an approximate (`~`) range are refused; a line
      range must satisfy 1 <= start <= end <= number of lines;
    * the register's prose (every line except the Evidence cells and the 'Licence sources' and
      'External names' rows): every word that holds a '/' (emphasis and trailing punctuation
      removed) must be one of: a URL with a scheme; `github.com/<owner>/<repo>`; a path under a
      tracked top-level directory, resolved like an Evidence item and hashed (a word ending in '/'
      must be a tracked directory; a register input -- register, manifest, TSV, database, anchor,
      this script -- is resolved but never hashed and never cited with a line range); a './' or
      '../' path resolved from the register's directory to a tracked file or directory; or a token
      declared in the register's 'External names' field. Anything else is a FAIL. A bare word equal
      to the name of a tracked file in the directory of a cited file is refused (the generic noun
      SHA256SUMS excepted). Every inline link (with or without a title), every reference definition
      and every image must parse and reach a tracked file; a fragment-only link must name a heading
      of the register; a reference label used must be defined;
    * 'External names': each entry is a '/'-holding token outside the repository (an upstream file,
      an owner/repo, an npm scope); it may not start with a tracked top-level directory, './' or
      '../', may not be a URL, and must be used in the register (no dead entries);
    * the citation manifest (<register without .md>.sha256, or --manifest): it lists, for every cited
      file or cited line range (globs expanded; the declared licence sources, the prose citations and
      the TSV evidence paths included), the sha256 of the cited content. A cited token without an
      entry, an entry whose hash differs, a duplicate entry and an entry nothing cites all fail.
      Every SHA256SUMS in a directory between the cited file and the repository root that lists the
      file must agree with it, and a cited file with such a SHA256SUMS above it must be listed by at
      least one of them (cited as a whole or only by a range). A SHA256SUMS name is read the way
      `sha256sum -c` reads it: a leading '*' and leading './' removed, nothing else; a name with an
      empty, '.' or '..' segment lists nothing;
    * the workable-items database: every row names exactly one existing item, not shared with another
      row; the item's description binds it to that row ("Register row: TP-NN in <register path>"),
      and every item bound to a row of this register has that row (a deleted or swapped row fails);
      the Reproduction cell equals `<reproduction_state>` or `<reproduction_state> (surface
      <reproduction_surface>)` exactly, and the Investigation cell equals `investigation_state`;
    * the Upstream cell: every token is `github.com/<owner>/<repo>` (optionally `https://`) with
      github.com as the whole host; any other token is a FAIL (evil-github.com is not github.com);
    * the licence sources declared in the register's "Licence sources" field: each row's Licence cell
      lead equals the licence a source gives for EVERY upstream the row names (an SPDX id; a
      NOASSERTION answer is classified from the recorded first lines of the LICENSE file);
    * the register's "Fork pins" field (ASCII digits, no leading zero) equals the number of TSV data
      rows; every TSV item is an item of a register row, and the TSV upstream_url of that row is the
      register row's first upstream; a TSV evidence path names one whole file (no glob, no range);
      every TSV cell that holds 'github' or '://' must be an https://github.com/<owner>/<repo> URL
      (optionally /pull/N, /issues/N or /commit/<sha>), and every such URL outside upstream_url
      (fork_url, upstream_ref, ...) must appear, with host and name boundaries, in the row's
      evidence file (offline binding); a row with such a URL and no valid evidence file fails;
    * the anchor text of section 11.4.305 (read at run time from --anchor): the TSV header maps every
      "Fork-register row fields, at minimum" phrase of clause (F) to exactly one column, and every
      value in a vocabulary column is a member of the clause (F) closed set that column maps to.
      The schema lives in the anchor only; this script carries no copy of the vocabularies. When the
      anchor is absent or unparseable, every other check still runs: a failure there is FAIL, and
      otherwise the verdict is BLIND (the anchor part could not be checked), never a pass.
  Without --offline, every distinct GitHub repository named by the register's Upstream cells and by
  any TSV cell is checked with an anonymous, read-only `git ls-remote --heads` (bounded by
  --timeout); an empty answer is NOT-FOUND, a timeout is BLIND.

Usage
  check_upstream_fork_register.py [--repo DIR] [--register MD] [--tsv TSV] [--db SQLITE]
                                  [--manifest SHA256] [--anchor CONSTITUTION_MD] [--offline]
                                  [--timeout SECONDS] [--print-manifest]
  Defaults (relative to --repo, default: the git top level of the current directory):
    --register docs/third_party/upstream_fork_register.md
    --manifest the register path with .md replaced by .sha256
    --tsv      docs/dependencies/upstream_forks.tsv
    --db       docs/workable_items.db
    --anchor   Constitution.md
  --print-manifest prints the manifest the current cited content would need (for review and for
  writing the manifest after a deliberate evidence change) and exits 0; it writes nothing.

Controls (run first; any failure makes the verdict BLIND, never a pass)
  path-positive   the register's own path with a line range resolves
  path-negative   a fabricated path does not resolve
  db-positive     the database answers and holds at least one item
  db-negative     a fabricated item id is not in the database
  anchor          the section 11.4.305 block, its clause (F) and all five vocabularies parse
                  (when it fails, the other checks still run; see Purpose)
  repo-positive / repo-negative (network mode only)  git/git answers, a fabricated repo does not

Outputs
  one line per control and per checked token on stdout, then one VERDICT line.

Exit
  0 PASS                every check passed, the GitHub probes included
  1 FAIL                at least one unresolved, unrecognised or inconsistent token
  2 BLIND               a control failed, a source is unreadable, the anchor is absent (with every
                        other check passing), or a network probe timed out; never a pass
  3 PASS-OFFLINE        every offline check passed and --offline skipped the GitHub probes;
                        never a pass
  64 usage error

Limits (stated, not closed)
  The manifest is written by --print-manifest from the current content, so a change that rewrites a
  cited file and regenerates the manifest in the same commit is detected only when a SHA256SUMS above
  that file lists it (this script never writes a SHA256SUMS). Review of the manifest diff is the
  control for the rest. Offline, a TSV GitHub URL is bound only to text in its evidence file: a URL
  fabricated together with matching evidence text is caught online (the probe) or in review. The
  probe proves a repository answers, not that a /pull/N or /commit/<sha> exists. A fragment of a
  link into another file is not checked. 'External names' are declared, not verified: a declared
  upstream path is a reviewer's claim. A cited line is not proven to say what the row claims.

Side-effects
  none: reads files, the database (read-only URI) and `git ls-files`; network reads only.

Dependencies
  python3 (standard library), git

Cross-references
  docs/scripts/check_upstream_fork_register.md, scripts/upstream_forks/tests/test_check_upstream_fork_register.sh,
  scripts/upstream_forks/tests/test_real_upstream_fork_register.sh,
  section 11.4.305 (F), 11.4.294 (H), 11.4.273 (control needles), 11.4.201 (BLIND is never a pass).
"""
import argparse
import fnmatch
import hashlib
import os
import posixpath
import re
import sqlite3
import subprocess
import sys
import unicodedata

PROSE_SPLIT = re.compile(r"[\s`|(),;\[\]<>\"']+")
RANGE_SUFFIX = re.compile(r":[0-9]+(?:-[0-9]+)?$")
CANONICAL_COUNT = re.compile(r"^(?:0|[1-9][0-9]*)$")
SUMS = "SHA256SUMS"
GH_OWNER = r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})"
GH_REPO = r"[A-Za-z0-9_.-]+?"
UPSTREAM_TOKEN = re.compile(r"^(?:https://)?github\.com/(%s)/(%s)$" % (GH_OWNER, GH_REPO))
PROSE_GITHUB = re.compile(r"^github\.com/(%s)/(%s)$" % (GH_OWNER, GH_REPO))
TSV_URL = re.compile(r"^https://github\.com/(%s)/(%s)(?:\.git)?(?:/(?:pull|issues)/[0-9]+|/commit/[0-9a-f]{7,40})?/?$"
                     % (GH_OWNER, GH_REPO))
URL_SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*://")
ITEM_TOKEN = re.compile(r"\b[A-Z][A-Z0-9]+-[0-9]+\b")
BINDING = re.compile(r"Register row:\**\s*(TP-[0-9]+)\s+in\s+`?([^\s`]+)`?")
REPRO_CELL = re.compile(r"^(\S+)(?: \(surface (\S+)\))?$")
TOKEN_SHAPE = re.compile(r"^([A-Za-z0-9_.*-]+(?:/[A-Za-z0-9_.*-]+)*)(?::([0-9]+)(?:-([0-9]+))?)?$")
ROW_ID = re.compile(r"^TP-[0-9]+$")
HEADER_LINE = re.compile(r"^\s{0,3}\|\s*ID\s*\|")
SEPARATOR = re.compile(r"^\s{0,3}\|?\s*:?-{3,}:?\s*(?:\|\s*:?-{3,}:?\s*)*\|?\s*$")
LINK_START = re.compile(r"\]\(")
LINK_INLINE = re.compile(r"\]\(\s*(?:<([^<>\n]*)>|([^\s()<>]+))(?:\s+(?:\"[^\"\n]*\"|'[^'\n]*'|\([^()\n]*\)))?\s*\)")
REF_DEF = re.compile(r"^ {0,3}\[([^\]\n]+)\]:[ \t]*(?:<([^<>\n]*)>|(\S+))", re.M)
REF_USE = re.compile(r"\[([^\]\n]+)\]\[([^\]\n]*)\]")
HTML_MARKUP = re.compile(r"<\s*/?\s*(?:table|thead|tbody|tr|td|th|a|img)\b|\b(?:href|src)\s*=", re.I)
INVISIBLE_OR_SLASH = {0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF, 0x00AD, 0x2215, 0x2044, 0x29F8, 0xFF0F}
HEADING = re.compile(r"^#{1,6}\s+(.*?)\s*#*\s*$")
ANCHOR_HEAD = "### §11.4.305 —"
VOCAB_LABELS = {
    "lifecycle state": "Lifecycle state of a fork-register row:",
    "contribution channel": "Contribution channel:",
    "contribution state": "Contribution state, as read back:",
    "return trigger": "Return trigger:",
    "return basis": "Return basis:",
}
FIELDS_LABEL = re.compile(r"Fork-register row fields, at minimum(?:\s*\([^()]*\))?:")
VTOK = re.compile(r"`([a-z][a-z0-9-]*)`")
VRUN = re.compile(r"\s*`[a-z][a-z0-9-]*`(?:\s*/\s*`[a-z][a-z0-9-]*`)*")
VMORE = re.compile(r"\s*;\s*and\b[^;:`]*:((?:\s*(?:/|,|and)?\s*`[a-z][a-z0-9-]*`)+)\s*(?=;|$)")
FIELD_LINE = re.compile(r"^#\s*field\s+([a-z0-9_]+)\s*=\s*(.+?)\s*$")
EMPTY = "-"
NO_ASSERTION = ("NOASSERTION", "")
LICENCE_TEXT = (("Apache License", "Version 2.0", "Apache-2.0"), ("MIT License", "", "MIT"))


class Blind(Exception):
    pass


def tracked_files(repo):
    out = subprocess.run(["git", "-C", repo, "ls-files", "-z"], capture_output=True)
    if out.returncode != 0:
        raise Blind("git ls-files failed in %s" % repo)
    return [p for p in out.stdout.decode("utf-8", "replace").split("\0") if p]


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def read_bytes(repo, path):
    with open(os.path.join(repo, path), "rb") as fh:
        return fh.read()


def glob_match(path, pattern):
    """Shell-like: '*' never crosses a '/' (fnmatch alone would let it)."""
    a, b = path.split("/"), pattern.split("/")
    return len(a) == len(b) and all(fnmatch.fnmatchcase(x, y) for x, y in zip(a, b))


class Tree:
    """The tracked tree plus a cache of file contents."""

    def __init__(self, repo):
        self.repo = repo
        self.files = tracked_files(repo)
        self.fileset = set(self.files)
        self.tops = {f.split("/", 1)[0] for f in self.files if "/" in f}

    def is_dir(self, path):
        return any(f.startswith(path.rstrip("/") + "/") for f in self.files)

    def expand(self, token):
        """Return (list of (key, path, lo, hi), reason). key is the manifest key of one cited unit."""
        m = TOKEN_SHAPE.match(token)
        if m is None:  # refuses an approximate range ("~"), an absolute path and stray characters
            return [], "not a normalised path"
        path, lo, hi = m.group(1), m.group(2), m.group(3)
        segs = path.split("/")
        if len(segs) < 2:
            return [], "bare file name (cite the repo-relative path)"
        if any(s in ("", ".", "..") for s in segs):
            return [], "not a normalised path (empty, '.' or '..' segment)"
        if "*" in path:
            if lo:
                return [], "a glob cannot carry a line range"
            hits = sorted(f for f in self.files if glob_match(f, path))
            if not hits:
                return [], "glob matches no tracked file"
            return [(f, f, None, None) for f in hits], ""
        if path not in self.fileset:
            return [], "not a tracked file"
        if not os.path.isfile(os.path.join(self.repo, path)):
            return [], "tracked but missing from the work tree"
        if lo:
            a, b = int(lo), int(hi or lo)
            n = read_bytes(self.repo, path).count(b"\n")
            if a < 1:
                return [], "line range starts before line 1"
            if a > b:
                return [], "line range has its start after end (%d > %d)" % (a, b)
            if b > n:
                return [], "line %d is beyond the file's %d lines" % (b, n)
            return [(token, path, a, b)], ""
        return [(path, path, None, None)], ""

    def content_sha(self, path, lo, hi):
        data = read_bytes(self.repo, path)
        if lo is None:
            return sha256_bytes(data)
        return sha256_bytes(b"".join(data.splitlines(True)[lo - 1:hi]))

    def sums_disagreements(self, path):
        """Return (disagreeing, seen, listing): the tracked SHA256SUMS files between the file and the
        repo root whose line for the file has another hash, all of them, and those that list it.
        A name is read as `sha256sum -c` reads it: a leading '*' and leading './' removed; a name
        with an empty, '.' or '..' segment never lists the file."""
        bad, seen, listing = [], [], []
        whole = sha256_bytes(read_bytes(self.repo, path))
        d = os.path.dirname(path)
        if os.path.basename(path) == SUMS:  # a SHA256SUMS never lists itself: start one level up
            d = os.path.dirname(os.path.dirname(path)) if os.path.dirname(path) else None
        while d is not None:
            sums = os.path.join(d, SUMS) if d else SUMS
            if sums in self.fileset and os.path.isfile(os.path.join(self.repo, sums)):
                seen.append(sums)
                rel = os.path.relpath(path, d) if d else path
                for line in open(os.path.join(self.repo, sums), encoding="utf-8", errors="replace"):
                    parts = line.split()
                    if len(parts) != 2:
                        continue
                    name = parts[1][1:] if parts[1].startswith("*") else parts[1]
                    while name.startswith("./"):
                        name = name[2:]
                    if any(s in ("", ".", "..") for s in name.split("/")):
                        continue
                    if name == rel:
                        listing.append(sums)
                        if parts[0] != whole:
                            bad.append(sums)
            if not d:
                break
            d = os.path.dirname(d)
        return bad, seen, listing


def repo_exists(owner, name, timeout):
    url = "https://github.com/%s/%s" % (owner, name)
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="/bin/false")
    try:
        r = subprocess.run(["git", "ls-remote", "--heads", url], capture_output=True, timeout=timeout, env=env)
    except subprocess.TimeoutExpired:
        return None
    return r.returncode == 0 and bool(r.stdout.strip())


def read_anchor(path):
    """Return (vocabularies dict phrase->set, field sentence)."""
    if not os.path.isfile(path):
        raise Blind("anchor file not found: %s" % path)
    lines = open(path, encoding="utf-8").read().split("\n")
    start = next((i for i, l in enumerate(lines) if l.startswith(ANCHOR_HEAD)), None)
    if start is None:
        raise Blind("section 11.4.305 is not in %s; this register lands after that anchor" % path)
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("### ")), len(lines))
    para = next((l for l in lines[start:end] if l.startswith("**(F)")), None)
    if para is None:
        raise Blind("clause (F) of section 11.4.305 not found")
    vocab = {}
    for phrase, label in VOCAB_LABELS.items():
        i = para.find(label)
        if i < 0:
            raise Blind("clause (F) label not found: %r" % label)
        seg = para[i + len(label):]
        while re.search(r"\([^()]*\)", seg):
            seg = re.sub(r"\([^()]*\)", "", seg)
        seg = re.split(r"\.\s|\.$", seg, maxsplit=1)[0]
        # The set is the leading `a` / `b` / ... run, plus any "; and <words>: `x` and `y`"
        # continuation (a second group of the same set). Any other shape is BLIND, never guessed.
        run = VRUN.match(seg)
        if run is None:
            raise Blind("clause (F) vocabulary %r does not start with a `token` list" % label)
        members = VTOK.findall(run.group(0))
        rest = seg[run.end():]
        more = VMORE.match(rest)
        while more is not None:
            members += VTOK.findall(more.group(1))
            rest = rest[more.end():]
            more = VMORE.match(rest)
        if len(members) < 2 or len(set(members)) != len(members):
            raise Blind("clause (F) vocabulary %r parsed to %r" % (label, members))
        vocab[phrase] = set(members)
    lab = FIELDS_LABEL.search(para)
    if lab is None:
        raise Blind("clause (F) field list not found")
    sentence = re.split(r"\.\s|\.$", para[lab.end():], maxsplit=1)[0].strip()
    return vocab, sentence


def split_cells(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def meta_field(lines, name):
    """Value of a `| <name> | <value> |` row of the register's metadata table, or None."""
    hits = [split_cells(l) for l in lines if re.match(r"^\|\s*%s\s*\|" % re.escape(name), l)]
    if len(hits) != 1 or len(hits[0]) != 2:
        return None
    return hits[0][1]


def looks_like_tp(cell):
    """True when a table cell reads as a TP id once Unicode, emphasis and dashes are folded."""
    t = unicodedata.normalize("NFKC", cell)
    t = "".join("-" if unicodedata.category(c) == "Pd" else c for c in t)
    t = re.sub(r"[\s*_~`]+", "", t).casefold()
    return re.match(r"^tp-?[0-9]", t) is not None


def heading_slugs(lines):
    slugs, counts = set(), {}
    for l in lines:
        m = HEADING.match(l)
        if not m:
            continue
        base = re.sub(r"[^\w\- ]", "", m.group(1).strip().lower()).replace(" ", "-")
        n = counts.get(base, 0)
        counts[base] = n + 1
        slugs.add(base if n == 0 else "%s-%d" % (base, n))
    return slugs


def clean_word(word):
    w = word.strip("*_~")
    w = w.rstrip(".:,!?")
    return w.strip("*_~")


def licence_map(tree, sources, report):
    """Map owner/repo -> licence from the declared sources (two recorded formats)."""
    found = {}
    for src in sources:
        for raw in read_bytes(tree.repo, src).decode("utf-8", "replace").splitlines():
            cols = raw.split("\t")
            repo = lic = None
            if len(cols) >= 5 and re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", cols[0]):
                repo, lic = cols[0], cols[4].strip()
                if lic in NO_ASSERTION:
                    first = next((c for c in cols if c.startswith("first_lines=")), "")
                    text = " ".join(first.split())
                    lic = next((spdx for a, b, spdx in LICENCE_TEXT if a in text and b in text), "UNKNOWN")
            else:
                m = re.match(r"^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+) .*\blicense=(\S+)", raw)
                if m:
                    repo, lic = m.group(1), m.group(2)
            if repo is None:
                continue
            if repo in found and found[repo] != lic:
                report(False, "licence sources disagree on %s: %r vs %r" % (repo, found[repo], lic))
            found[repo] = lic
    return found


def scan_table(lines, report):
    """Recognise the register table fail-closed. Return (header index, {line index: cells} of rows)."""
    headers = [i for i, l in enumerate(lines) if HEADER_LINE.match(l)]
    if not headers:
        raise Blind("register table header '| ID |' not found")
    report(len(headers) == 1, "register table header appears %d times (needs 1)" % len(headers))
    h = headers[0]
    ncols = len(split_cells(lines[h]))
    sep = lines[h + 1] if h + 1 < len(lines) else ""
    report(SEPARATOR.match(sep) is not None and len(split_cells(sep)) == ncols,
           "register table separator line %d has %d cells like the header" % (h + 2, ncols))
    rows, i = {}, h + 2
    while i < len(lines) and lines[i].strip() != "":
        cells = split_cells(lines[i])
        if lines[i].lstrip().startswith("|") and ROW_ID.match(cells[0]):
            rows[i] = cells
        else:
            report(False, "register table line %d is not a header, separator or recognised TP row: %r"
                   % (i + 1, lines[i][:60]))
        i += 1
    region = set(range(h, i))
    for j, l in enumerate(lines):
        if j not in region and "|" in l and looks_like_tp(split_cells(l)[0]):
            report(False, "line %d looks like a TP row outside the register table: %r" % (j + 1, l[:60]))
    for j, l in enumerate(lines):
        if HTML_MARKUP.search(l):
            report(False, "line %d holds HTML markup (%s), which this checker does not parse"
                   % (j + 1, HTML_MARKUP.search(l).group(0)))
        for c in l:
            o = ord(c)
            table_bad = l.lstrip().startswith("|") and (
                (unicodedata.category(c) == "Pd" and c != "-") or o in (0x00A0, 0x202F, 0x2007))
            if o in INVISIBLE_OR_SLASH or table_bad:
                report(False, "register holds a look-alike or invisible character U+%04X at line %d" % (o, j + 1))
    return h, rows


def check_register(args, tree, conn, report, cited):
    rel_register = os.path.relpath(args.register, args.repo)
    lines = open(args.register, encoding="utf-8").read().split("\n")
    h, rows = scan_table(lines, report)
    cols = split_cells(lines[h])
    need = ["ID", "Item", "Reproduction", "Investigation", "Upstream", "Evidence", "Licence"]
    missing = [n for n in need if n not in cols]
    if missing:
        raise Blind("register header lacks columns: %s" % ", ".join(missing))
    report(len(set(cols)) == len(cols), "register header columns are unique")
    idx = {n: cols.index(n) for n in need}

    pins = meta_field(lines, "Fork pins")
    report(pins is not None and pins.isdigit(), "register declares 'Fork pins' as a number (got %r)" % pins
           if pins is not None else "register does not declare 'Fork pins'")
    if pins is not None and pins.isdigit():
        report(CANONICAL_COUNT.match(pins) is not None,
               "register 'Fork pins' %r is written in ASCII digits without leading zeros" % pins)
    sources_cell = meta_field(lines, "Licence sources")
    sources = []
    if sources_cell is None:
        report(False, "register does not declare 'Licence sources'")
    else:
        for tok in [t.strip() for t in sources_cell.replace("`", "").split(";")]:
            if not tok:
                report(False, "'Licence sources' has an empty item")
                continue
            units, why = tree.expand(tok)
            whole = bool(units) and units[0][2] is None
            report(bool(units) and units[0][2] is None, "licence source %s%s" % (
                tok, "" if whole else " UNRESOLVED: " + (why or "a line range (cite the whole file)")))
            for key, path, lo, hi in (units if whole else []):
                cited.setdefault(key, (path, lo, hi))
                sources.append(path)
    licences = licence_map(tree, sources, report)

    if not rows:
        raise Blind("no TP rows parsed")
    seen_tp, seen_item, gh, row_items, row_upstream = set(), set(), [], {}, {}
    for cells in rows.values():
        if len(cells) != len(cols):
            report(False, "row %s has %d cells, header has %d" % (cells[0], len(cells), len(cols)))
            continue
        tp = cells[idx["ID"]]
        report(tp not in seen_tp, "%s id unique" % tp)
        seen_tp.add(tp)
        items = ITEM_TOKEN.findall(cells[idx["Item"]])
        if len(items) != 1:
            report(False, "%s Item cell names %d item ids (needs exactly 1)" % (tp, len(items)))
            continue
        item = items[0]
        report(item not in seen_item, "%s item %s not shared with another row" % (tp, item))
        seen_item.add(item)
        row_items[tp] = item
        db = conn.execute("select reproduction_state, reproduction_surface, investigation_state, description "
                          "from items where atm_id=?", (item,)).fetchone()
        if db is None:
            report(False, "%s item %s NOT IN DATABASE" % (tp, item))
        else:
            r_state, r_surface, i_state, desc = (v or "" for v in db)
            want_r = r_state + (" (surface %s)" % r_surface if r_surface else "")
            got_r = cells[idx["Reproduction"]].replace("`", "")
            report(got_r == want_r, "%s Reproduction cell %r == database %r" % (tp, got_r, want_r))
            got_i = cells[idx["Investigation"]].replace("`", "")
            report(got_i == i_state, "%s Investigation cell %r == database %r" % (tp, got_i, i_state))
            binds = [b for b, path in BINDING.findall(desc) if path == rel_register]
            if not binds:
                report(False, "%s item %s names no register row (its description has no 'Register row: %s in %s')"
                       % (tp, item, tp, rel_register))
            else:
                report(binds == [tp], "%s item %s is bound to %s" % (tp, item, ", ".join(binds)))
        for item_text in cells[idx["Evidence"]].split(";"):
            tok = item_text.replace("`", "").strip()
            if not tok:
                report(False, "%s Evidence cell has an empty item" % tp)
                continue
            units, why = tree.expand(tok)
            report(bool(units), "%s evidence %s%s" % (tp, tok, "" if units else " UNRESOLVED: " + why))
            for key, path, lo, hi in units:
                cited.setdefault(key, (path, lo, hi))
        ups = []
        for tok in [t for t in re.split(r"[\s,;]+", cells[idx["Upstream"]].replace("`", "")) if t]:
            m = UPSTREAM_TOKEN.match(tok)
            if m and m.group(2) not in (".", ".."):
                ups.append((m.group(1), m.group(2)))
            else:
                report(False, "%s Upstream token %r is not github.com/<owner>/<repo>" % (tp, tok))
        for owner, name in ups:
            gh.append((tp, owner, name))
        lic_cell = cells[idx["Licence"]].replace("`", "")
        got_lic = re.split(r"[;(]", lic_cell, maxsplit=1)[0].strip()  # the whole lead, not its first word
        if not ups:
            report(False, "%s names no github.com upstream, so its licence cannot be checked" % tp)
        else:
            row_upstream[item] = "https://github.com/%s/%s" % ups[0]
            # every upstream the row names is checked, not only the first (round-4 N15)
            for owner, name in ups:
                repo = "%s/%s" % (owner, name)
                if repo not in licences:
                    report(False, "%s no licence source names %s" % (tp, repo))
                else:
                    report(got_lic == licences[repo], "%s licence %r == licence source %r for %s"
                           % (tp, got_lic, licences[repo], repo))

    # completeness: every item bound to a row of this register has that row, with that item
    bound = {}
    for atm_id, desc in conn.execute("select atm_id, description from items where description like '%Register row:%'"):
        for tp, path in BINDING.findall(desc or ""):
            if path == rel_register:
                bound.setdefault(tp, []).append(atm_id)
    for tp, ids in sorted(bound.items()):
        report(len(ids) == 1, "%s is bound by exactly one item (%s)" % (tp, ", ".join(ids)))
        report(tp in row_items, "%s is missing from the register although %s is bound to it" % (tp, ", ".join(ids)))
    check_prose(args, tree, lines, rows, idx, report, cited)
    return (len(rows), gh, (int(pins) if pins and CANONICAL_COUNT.match(pins) else None),
            set(row_items.values()), row_upstream)


def external_names(tree, lines, report):
    cell = meta_field(lines, "External names")
    names = set()
    if cell is None:
        return names
    for tok in [t.strip() for t in cell.replace("`", "").split(";")]:
        first = tok.split("/", 1)[0]
        if not tok:
            report(False, "'External names' has an empty item")
        elif "/" not in tok:
            report(False, "external name %s holds no '/' (only path-shaped tokens are declared)" % tok)
        elif URL_SCHEME.match(tok) or first == "github.com":
            report(False, "external name %s is a URL or a github.com path (those need no declaration)" % tok)
        elif first in tree.tops:
            report(False, "external name %s starts with a tracked top-level directory (cite it instead)" % tok)
        elif first in (".", ".."):
            report(False, "external name %s is a relative path (cite it instead)" % tok)
        else:
            names.add(tok)
    return names


def check_prose(args, tree, lines, rows, idx, report, cited):
    """Citations outside the Evidence cells: every '/'-holding word, every link, every bare file name."""
    rel_register = os.path.relpath(args.register, args.repo)
    reg_dir = posixpath.dirname(rel_register)
    inputs = {os.path.relpath(getattr(args, n), args.repo) for n in ("register", "manifest", "tsv", "db", "anchor")}
    inputs.add(os.path.relpath(os.path.abspath(__file__), args.repo))
    external = external_names(tree, lines, report)
    kept = []
    for i, line in enumerate(lines):
        if re.match(r"^\|\s*(?:Licence sources|External names)\s*\|", line):
            kept.append("")  # checked as licence sources / external names; the line count is kept
            continue
        if i in rows:
            cells = list(rows[i])
            if len(cells) > idx["Evidence"]:
                cells[idx["Evidence"]] = ""  # checked as evidence
            line = " | ".join(cells)
        kept.append(line)
    text = "\n".join(kept)
    slugs = heading_slugs(lines)

    def check_target(link, where):
        if URL_SCHEME.match(link) or link.startswith("mailto:"):
            return
        if link.startswith("#"):
            report(link[1:] in slugs, "link %s %s" % (link, "names a heading" if link[1:] in slugs
                                                      else "names no heading of the register"))
            return
        target = posixpath.normpath(posixpath.join(reg_dir, link.split("#", 1)[0]))
        found = target in tree.fileset
        report(found, "link %s %s" % (link, ("resolves to " + target) if found else
                                      "does not resolve to a tracked file (%s)" % where))

    for m in LINK_START.finditer(text):
        mm = LINK_INLINE.match(text, m.start())
        line_no = text.count("\n", 0, m.start()) + 1
        if mm is None:
            report(False, "link at line %d is not a parsable markdown link: %r"
                   % (line_no, text[m.start():m.start() + 40]))
            continue
        check_target(mm.group(1) if mm.group(1) is not None else mm.group(2), "line %d" % line_no)
    labels = set()
    for m in REF_DEF.finditer(text):
        labels.add(" ".join(m.group(1).split()).casefold())
        check_target(m.group(2) if m.group(2) is not None else m.group(3), "reference [%s]" % m.group(1))
    for m in REF_USE.finditer(text):
        label = " ".join((m.group(2) or m.group(1)).split()).casefold()
        report(label in labels, "reference link label %r %s" % (label, "is defined" if label in labels
                                                                 else "has no definition"))

    words = [clean_word(w) for w in PROSE_SPLIT.split(text) if w]
    seen = set()
    for word in words:
        if "/" not in word or word in seen:
            continue
        seen.add(word)
        first = word.split("/", 1)[0]
        if not re.search(r"[A-Za-z0-9]", word) or URL_SCHEME.match(word) or word in external:
            continue
        if first == "github.com":
            ok = PROSE_GITHUB.match(word) is not None
            report(ok, "prose GitHub path %s %s" % (word, "is github.com/<owner>/<repo>" if ok
                                                    else "is not github.com/<owner>/<repo>"))
            continue
        if first in (".", ".."):
            target = posixpath.normpath(posixpath.join(reg_dir, word.split("#", 1)[0]))
            ok = not target.startswith("..") and (target in tree.fileset or tree.is_dir(target))
            report(ok, "prose relative path %s %s" % (word, ("resolves to " + target) if ok else
                                                      "does not resolve to a tracked file or directory"))
            continue
        if first not in tree.tops:
            report(False, "prose token %s is not a tracked path, a URL, github.com/<owner>/<repo> or a "
                   "declared external name" % word)
            continue
        if word.endswith("/"):
            ok = all(seg not in ("", ".", "..") for seg in word[:-1].split("/")) and tree.is_dir(word)
            report(ok, "prose directory %s %s" % (word, "is tracked" if ok else "is not a tracked directory"))
            continue
        bare = RANGE_SUFFIX.sub("", word)
        if bare in inputs:
            if bare != word:
                report(False, "prose input %s is cited with a line range (an input file cannot be bound "
                       "to a range)" % word)
                continue
            ok = word in tree.fileset
            report(ok, "prose input %s %s" % (word, "is tracked" if ok else "UNRESOLVED: not a tracked file"))
            continue
        units, why = tree.expand(word)
        report(bool(units), "prose citation %s%s" % (word, "" if units else " UNRESOLVED: " + why))
        for key, path, lo, hi in units:
            cited.setdefault(key, (path, lo, hi))
    for name in sorted(external):
        report(name in seen, "external name %s is %s" % (name, "used" if name in seen
                                                         else "not used in the register"))
    dirs = {os.path.dirname(p) for p, _, _ in cited.values()}
    names = {os.path.basename(f) for f in tree.files if os.path.dirname(f) in dirs} - {SUMS}
    for word in sorted({RANGE_SUFFIX.sub("", w) for w in words if "/" not in w}):
        if word in names:
            report(False, "bare file name in prose: %s (cite the repo-relative path)" % word)


def check_manifest(args, tree, cited, report):
    for path in sorted({p for p, _, _ in cited.values()}):
        bad, seen, listing = tree.sums_disagreements(path)
        for sums in bad:
            report(False, "%s sha256 differs from %s" % (path, sums))
        if seen and not listing:
            report(False, "%s is not listed by %s (a SHA256SUMS above it)" % (path, ", ".join(seen)))
    if not os.path.isfile(args.manifest):
        report(False, "citation manifest not found: %s" % os.path.relpath(args.manifest, args.repo))
        return
    rel_manifest = os.path.relpath(args.manifest, args.repo)
    report(rel_manifest in tree.fileset, "citation manifest %s is tracked" % rel_manifest)
    entries = {}
    for n, line in enumerate(open(args.manifest, encoding="utf-8").read().splitlines(), start=1):
        parts = line.split("  ", 1)
        if len(parts) != 2 or not re.match(r"^[0-9a-f]{64}$", parts[0]):
            report(False, "citation manifest line %d is not '<sha256>  <token>'" % n)
            continue
        if parts[1] in entries:
            report(False, "citation manifest: %s is listed more than once" % parts[1])
        entries[parts[1]] = parts[0]
    for key, (path, lo, hi) in sorted(cited.items()):
        if key not in entries:
            report(False, "%s has no citation manifest entry" % key)
            continue
        got = tree.content_sha(path, lo, hi)
        report(got == entries[key], "%s sha256 %s the citation manifest" % (
            key, "matches" if got == entries[key] else "differs from"))
    for key in sorted(set(entries) - set(cited)):
        report(False, "citation manifest entry %s is not cited by the register" % key)


def check_tsv(args, tree, conn, vocab, sentence, report, register_items, row_upstream, cited, gh):
    raw = open(args.tsv, encoding="utf-8").read().split("\n")
    fieldmap = {}
    for l in raw:
        m = FIELD_LINE.match(l)
        if m:
            report(m.group(1) not in fieldmap, "TSV field line for %s is unique" % m.group(1))
            fieldmap[m.group(1)] = m.group(2)
    body = [l for l in raw if l and not l.startswith("#")]
    if not body:
        raise Blind("TSV has no header line")
    header = body[0].split("\t")
    report(len(set(header)) == len(header), "TSV header columns are unique")
    for col in header:
        report(col in fieldmap, "TSV column %s has a field line" % col)
    for col in fieldmap:
        report(col in header, "TSV field line %s names a header column" % col)
    if vocab is not None:
        rest = sentence
        for col, phrase in sorted(fieldmap.items(), key=lambda kv: -len(kv[1])):
            found = phrase in rest
            report(found, "TSV column %s maps to clause (F) phrase %r" % (col, phrase))
            if found:
                rest = rest.replace(phrase, " ", 1)
        left = [w for w in re.findall(r"[A-Za-z0-9`]+", rest) if w not in ("and", "with")]
        report(not left, "every clause (F) row field is mapped (unmapped words: %s)" % (" ".join(left) or "none"))
        enum_cols = {col: vocab[ph] for col, ph in fieldmap.items() if ph in vocab}
    else:
        enum_cols = {}
    item_col = next((c for c, p in fieldmap.items() if p == "tracked item id"), None)
    path_col = next((c for c, p in fieldmap.items() if p == "the evidence path"), None)
    sum_col = next((c for c, p in fieldmap.items() if p.startswith("its sha256")), None)
    life_col = next((c for c, p in fieldmap.items() if p == "lifecycle state"), None)
    up_col = next((c for c, p in fieldmap.items() if p == "upstream URL"), None)
    for n, l in enumerate(body[1:], start=1):
        cells = l.split("\t")
        if len(cells) != len(header):
            report(False, "TSV row %d has %d cells, header has %d" % (n, len(cells), len(header)))
            continue
        row = dict(zip(header, cells))
        for col, members in enum_cols.items():
            v = row[col]
            ok = v in members or (v == EMPTY and col != life_col)
            report(ok, "TSV row %d %s=%r in clause (F) set" % (n, col, v))
        for col, v in row.items():
            if v == "security-private":
                report(False, "TSV row %d is security-private in a public register (clause (F), (I)(4))" % n)
        if item_col in row:
            hit = conn.execute("select 1 from items where atm_id=?", (row[item_col],)).fetchone()
            report(hit is not None, "TSV row %d item %s in database" % (n, row[item_col]))
            report(row[item_col] in register_items, "TSV row %d item %s is an item of a register row" % (n, row[item_col]))
            if up_col in row and row[item_col] in row_upstream:
                got_up = re.sub(r"(?:\.git)?/*$", "", row[up_col])
                want_up = row_upstream[row[item_col]]
                report(got_up == want_up, "TSV row %d upstream_url %r == register row upstream %r for %s"
                       % (n, row[up_col], want_up, row[item_col]))
        # every GitHub URL in every column: parsed with a host boundary, probed online, bound offline
        to_bind = []
        for col in header:
            v = row[col]
            if "github" not in v.lower() and "://" not in v:
                continue
            m = TSV_URL.match(v)
            if m is None or m.group(2) in (".", ".."):
                report(False, "TSV row %d %s=%r is not an https://github.com/<owner>/<repo> URL" % (n, col, v))
                continue
            gh.append(("TSV row %d %s" % (n, col), m.group(1), m.group(2)))
            if col != up_col:
                to_bind.append((col, m.group(1), m.group(2)))
        evidence_text = None
        if path_col in row and row[path_col] != EMPTY:
            units, why = tree.expand(row[path_col])
            ok = bool(units) and units[0][2] is None and len(units) == 1
            ok = ok and (len(units) != 1 or units[0][0] == row[path_col])  # one file named without a glob
            report(ok, "TSV row %d evidence %s%s" % (n, row[path_col], "" if ok else " UNRESOLVED: " + (
                why or "not one whole file named without a glob")))
            if ok:
                cited.setdefault(units[0][0], (units[0][1], None, None))
                evidence_text = read_bytes(tree.repo, units[0][1]).decode("utf-8", "replace")
            if ok and sum_col in row:
                got = tree.content_sha(units[0][1], None, None)
                report(row[sum_col] == got, "TSV row %d evidence sha256 matches the file" % n)
        for col, owner, name in to_bind:
            if evidence_text is None:
                report(False, "TSV row %d %s github.com/%s/%s cannot be bound (no valid evidence file)"
                       % (n, col, owner, name))
                continue
            pat = re.compile(r"(?<![A-Za-z0-9.-])github\.com/%s/%s(?![A-Za-z0-9_.-])" % (
                re.escape(owner), re.escape(name)), re.I)
            report(pat.search(evidence_text) is not None, "TSV row %d %s github.com/%s/%s is %s %s" % (
                n, col, owner, name, "found in its evidence file" if pat.search(evidence_text)
                else "not found in its evidence file", row[path_col]))
    return len(body) - 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--repo")
    ap.add_argument("--register", default="docs/third_party/upstream_fork_register.md")
    ap.add_argument("--manifest")
    ap.add_argument("--tsv", default="docs/dependencies/upstream_forks.tsv")
    ap.add_argument("--db", default="docs/workable_items.db")
    ap.add_argument("--anchor", default="Constitution.md")
    ap.add_argument("--offline", action="store_true")
    ap.add_argument("--timeout", type=int, default=30)
    ap.add_argument("--print-manifest", action="store_true")
    try:
        args = ap.parse_args()
    except SystemExit as exc:
        return 0 if exc.code == 0 else 64
    if not args.repo:
        top = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        if top.returncode != 0:
            print("VERDICT: BLIND (not inside a git work tree; pass --repo)")
            return 2
        args.repo = top.stdout.strip()
    args.repo = os.path.abspath(args.repo)
    if not args.manifest:
        args.manifest = re.sub(r"\.md$", "", args.register) + ".sha256"
    for name in ("register", "manifest", "tsv", "db", "anchor"):
        val = getattr(args, name)
        setattr(args, name, val if os.path.isabs(val) else os.path.join(args.repo, val))

    bad = []

    def shown(text):  # never print the absolute checkout path (it can carry an account name)
        return str(text).replace(args.repo + os.sep, "")

    def report(ok, text):
        if not args.print_manifest:
            print(("ok      " if ok else "FAIL    ") + text)
        if not ok:
            bad.append(text)

    anchor_blind = None
    try:
        tree = Tree(args.repo)
        rel_register = os.path.relpath(args.register, args.repo)
        if not os.path.isfile(args.db):
            raise Blind("database not found: %s" % args.db)
        conn = sqlite3.connect("file:%s?mode=ro" % args.db, uri=True)
        try:
            n_items = conn.execute("select count(*) from items").fetchone()[0]
            fab = conn.execute("select 1 from items where atm_id='ZZQ-999999'").fetchone()
            conn.execute("select reproduction_state, reproduction_surface, investigation_state, description "
                         "from items limit 1").fetchall()
        except sqlite3.Error as exc:
            raise Blind("database unreadable: %s" % exc)
        try:
            vocab, sentence = read_anchor(args.anchor)
        except Blind as exc:
            vocab, sentence, anchor_blind = None, None, shown(exc)
        controls = [
            ("path-positive", bool(tree.expand(rel_register + ":1-2")[0]), True),
            ("path-negative", bool(tree.expand("docs/findings/zz-fabricated-needle-q9.md")[0]), False),
            ("db-positive", n_items > 0, True),
            ("db-negative", fab is not None, False),
        ]
        if not args.offline and not args.print_manifest:
            controls += [("repo-positive", repo_exists("git", "git", args.timeout), True),
                         ("repo-negative", repo_exists("git", "zz-fabricated-needle-q9", args.timeout), False)]
        blind = False
        for name, got, want in controls:
            ok = got is want
            if not args.print_manifest:
                print("CONTROL %-14s got=%s want=%s %s" % (name, got, want, "ok" if ok else "FAILED"))
            blind = blind or not ok
        if not args.print_manifest:
            print("CONTROL %-14s %s" % ("anchor", "ok" if anchor_blind is None else "UNAVAILABLE: " + anchor_blind))
        if blind:
            print("VERDICT: BLIND (a control failed; no finding is reported)")
            return 2
        if vocab is not None and not args.print_manifest:
            print("ANCHOR  vocabularies: " + "; ".join("%s=%d" % (k, len(v)) for k, v in sorted(vocab.items())))
        cited = {}
        n_rows, gh, pins, register_items, row_upstream = check_register(args, tree, conn, report, cited)
        n_tsv = check_tsv(args, tree, conn, vocab, sentence, report, register_items, row_upstream, cited, gh)
        if args.print_manifest:
            for key, (path, lo, hi) in sorted(cited.items()):
                print("%s  %s" % (tree.content_sha(path, lo, hi), key))
            return 0
        check_manifest(args, tree, cited, report)
        if pins is not None:
            report(pins == n_tsv, "register declares %d fork pins, the TSV has %d" % (pins, n_tsv))
    except Blind as exc:
        print("VERDICT: BLIND (%s)" % shown(exc))
        return 2
    probes = {}
    for label, owner, name in gh:  # one probe per distinct repository, every label kept
        probes.setdefault((owner.lower(), name.lower()), [owner, name, []])[2].append(label)
    timeouts = 0
    for owner, name, labels in probes.values():
        where = ", ".join(labels)
        if args.offline:
            print("skip    %s github.com/%s/%s (offline)" % (where, owner, name))
            continue
        ok = repo_exists(owner, name, args.timeout)
        if ok is None:
            timeouts += 1
            print("BLIND   %s github.com/%s/%s TIMEOUT" % (where, owner, name))
        else:
            report(ok, "%s github.com/%s/%s %s" % (where, owner, name, "EXISTS" if ok else "NOT-FOUND"))
    summary = "%d register rows, %d TSV rows, %d GitHub repositories, %d failed checks" % (
        n_rows, n_tsv, len(probes), len(bad))
    if bad:
        print("VERDICT: FAIL (%s)" % summary)
        return 1
    if anchor_blind is not None:
        print("VERDICT: BLIND (anchor unavailable: %s; every other check passed%s: %s)" % (
            anchor_blind, " (offline: upstream reachability NOT checked)" if args.offline else "", summary))
        return 2
    if timeouts:
        print("VERDICT: BLIND (%d upstream probes timed out; %s)" % (timeouts, summary))
        return 2
    if args.offline:
        print("VERDICT: PASS-OFFLINE (%s; upstream reachability NOT checked; a cited file outside every "
              "SHA256SUMS can be rewritten together with its manifest line, see Limits)" % summary)
        return 3
    print("VERDICT: PASS (%s)" % summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
