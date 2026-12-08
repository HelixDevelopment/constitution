#!/usr/bin/env python3
"""check_upstream_fork_register.py -- fabrication, integrity and schema check for the third-party upstream register.

Purpose
  Checks the human register (docs/third_party/upstream_fork_register.md, one `| TP-NN |` row per
  third-party candidate) and the machine fork-pin register (docs/dependencies/upstream_forks.tsv)
  against their sources of truth, so neither can claim what the repository does not hold:
    * the tracked tree: every ';'-separated item of a row's Evidence cell, as a whole, is a
      normalised repo-relative path (or a glob matching at least one tracked file) to a tracked file;
      free text, an empty item, a bare file name, a `.` or `..` segment, an absolute path and an
      approximate (`~`) range are refused; a line range must satisfy 1 <= start <= end <= number of
      lines;
    * the register's prose (every line except the Evidence cells and the 'Licence sources' row):
      every word that starts with a top-level tracked directory and holds a '/' is a citation and
      must resolve the same way (a word ending in '/' must be a tracked directory); a bare word equal
      to the name of a tracked file in the directory of a cited file is refused (the generic noun
      SHA256SUMS excepted); every relative markdown link must reach a tracked file. The register's
      own inputs (register, manifest, TSV, database, anchor, this script) are resolved, not hashed;
    * the citation manifest (<register without .md>.sha256, or --manifest): it lists, for every cited
      file or cited line range (globs expanded; the declared licence sources, the prose citations and
      the TSV evidence paths included), the sha256 of the cited content. A cited token without an
      entry, an entry whose hash differs, a duplicate entry and an entry nothing cites all fail.
      Every SHA256SUMS in a directory between the cited file and the repository root that lists the
      file (names normalised: a leading '*' and './' removed) must agree with it, and a cited file
      with such a SHA256SUMS above it must be listed by at least one of them;
    * the workable-items database: every row names exactly one existing item, not shared with another
      row; the item's description binds it to that row ("Register row: TP-NN in <register path>"),
      and every item bound to a row of this register has that row (a deleted or swapped row fails);
      the Reproduction cell equals `<reproduction_state>` or `<reproduction_state> (surface
      <reproduction_surface>)` exactly, and the Investigation cell equals `investigation_state`;
    * the licence sources declared in the register's "Licence sources" field: each row's Licence cell
      lead equals the licence a source gives for EVERY github.com upstream the row names (an SPDX id; a
      NOASSERTION answer is classified from the recorded first lines of the LICENSE file);
    * the register's "Fork pins" field (ASCII digits, no leading zero) equals the number of TSV data
      rows; every TSV item is an item of a register row, and the TSV upstream_url of that row is the
      register row's first github.com upstream; a TSV evidence path names one whole file (no glob);
    * the anchor text of section 11.4.305 (read at run time from --anchor): the TSV header maps every
      "Fork-register row fields, at minimum" phrase of clause (F) to exactly one column, and every
      value in a vocabulary column is a member of the clause (F) closed set that column maps to.
      The schema lives in the anchor only; this script carries no copy of the vocabularies. When the
      anchor is absent or unparseable, every other check still runs: a failure there is FAIL, and
      otherwise the verdict is BLIND (the anchor part could not be checked), never a pass.
  Upstream repositories named as github.com/<owner>/<repo> are checked with an anonymous,
  read-only `git ls-remote --heads` (bounded by --timeout) unless --offline is given.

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
  0 PASS                every check passed, upstream reachability included
  1 FAIL                at least one unresolved or inconsistent token
  2 BLIND               a control failed, a source is unreadable, the anchor is absent (with every
                        other check passing), or a network probe timed out; never a pass
  3 PASS-OFFLINE        every offline check passed and --offline skipped upstream reachability;
                        never a pass
  64 usage error

Limits (stated, not closed)
  The manifest is written by --print-manifest from the current content, so a change that rewrites a
  cited file and regenerates the manifest in the same commit is detected only when a SHA256SUMS above
  that file lists it (this script never writes a SHA256SUMS). Review of the manifest diff is the
  control for the rest. Upstream existence and the TSV fork URLs are probed only without --offline.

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

PROSE_SPLIT = re.compile(r"[\s`|(),;\[\]<>\"']+")
LINK = re.compile(r"\]\(([^()\s]+)\)")
RANGE_SUFFIX = re.compile(r":[0-9]+(?:-[0-9]+)?$")
CANONICAL_COUNT = re.compile(r"^(?:0|[1-9][0-9]*)$")
SUMS = "SHA256SUMS"
GH_TOKEN = re.compile(r"github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)")
ITEM_TOKEN = re.compile(r"\b[A-Z][A-Z0-9]+-[0-9]+\b")
BINDING = re.compile(r"Register row:\**\s*(TP-[0-9]+)\s+in\s+`?([^\s`]+)`?")
REPRO_CELL = re.compile(r"^(\S+)(?: \(surface (\S+)\))?$")
TOKEN_SHAPE = re.compile(r"^([A-Za-z0-9_.*-]+(?:/[A-Za-z0-9_.*-]+)*)(?::([0-9]+)(?:-([0-9]+))?)?$")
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


class Tree:
    """The tracked tree plus a cache of file contents."""

    def __init__(self, repo):
        self.repo = repo
        self.files = tracked_files(repo)
        self.fileset = set(self.files)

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
            hits = sorted(f for f in self.files if fnmatch.fnmatchcase(f, path))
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
        Names are normalised (a leading '*' binary marker removed, then posixpath.normpath)."""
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
                    name = posixpath.normpath(parts[1][1:] if parts[1].startswith("*") else parts[1])
                    if name == rel:
                        listing.append(sums)
                        if parts[0] != whole:
                            bad.append(sums)
            if not d:
                break
            d = os.path.dirname(d)
        return bad, seen, listing


def repo_exists(owner, name, timeout):
    url = "https://github.com/%s/%s" % (owner, name.rstrip(".,);"))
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


def check_register(args, tree, conn, report, cited):
    rel_register = os.path.relpath(args.register, args.repo)
    lines = open(args.register, encoding="utf-8").read().split("\n")
    headers = [l for l in lines if re.match(r"^\|\s*ID\s*\|", l)]
    if not headers:
        raise Blind("register table header '| ID |' not found")
    report(len(headers) == 1, "register table header appears %d times (needs 1)" % len(headers))
    cols = split_cells(headers[0])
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

    rows = [l for l in lines if re.match(r"^\|\s*TP-[0-9]+\s*\|", l)]
    if not rows:
        raise Blind("no TP rows parsed")
    seen_tp, seen_item, gh, row_items, row_upstream = set(), set(), [], {}, {}
    for row in rows:
        cells = split_cells(row)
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
        ups = GH_TOKEN.findall(cells[idx["Upstream"]])
        for owner, name in ups:
            gh.append((tp, owner, name))
        lic_cell = cells[idx["Licence"]].replace("`", "")
        got_lic = re.split(r"[;(]", lic_cell, maxsplit=1)[0].strip()  # the whole lead, not its first word
        if not ups:
            report(False, "%s names no github.com upstream, so its licence cannot be checked" % tp)
        else:
            row_upstream[item] = "https://github.com/%s/%s" % (ups[0][0], ups[0][1].rstrip(".,);"))
            # every upstream the row names is checked, not only the first (round-4 N15)
            for owner, name in ups:
                repo = "%s/%s" % (owner, name.rstrip(".,);"))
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
    check_prose(args, tree, lines, idx, report, cited)
    return (len(rows), gh, (int(pins) if pins and CANONICAL_COUNT.match(pins) else None),
            set(row_items.values()), row_upstream)


def check_prose(args, tree, lines, idx, report, cited):
    """Citations outside the Evidence cells: repository paths, bare file names and relative links."""
    rel_register = os.path.relpath(args.register, args.repo)
    inputs = {os.path.relpath(getattr(args, n), args.repo) for n in ("register", "manifest", "tsv", "db", "anchor")}
    inputs.add(os.path.relpath(os.path.abspath(__file__), args.repo))
    tops = {f.split("/", 1)[0] for f in tree.files if "/" in f}
    text = []
    for line in lines:
        if re.match(r"^\|\s*Licence sources\s*\|", line):
            continue  # checked as licence sources
        if re.match(r"^\|\s*TP-[0-9]+\s*\|", line):
            cells = split_cells(line)
            if len(cells) > idx["Evidence"]:
                cells[idx["Evidence"]] = ""  # checked as evidence
            line = " | ".join(cells)
        text.append(line)
    text = "\n".join(text)
    for link in LINK.findall(text):
        if re.match(r"^[a-z][a-z0-9+.-]*:", link) or link.startswith("#"):
            continue
        target = posixpath.normpath(posixpath.join(posixpath.dirname(rel_register), link.split("#", 1)[0]))
        found = target in tree.fileset
        report(found, "link %s %s" % (link, ("resolves to " + target) if found else
                                      "does not resolve to a tracked file"))
    words = [w.rstrip(".:") for w in PROSE_SPLIT.split(text) if w]
    seen = set()
    for word in words:
        if "/" not in word or word.split("/", 1)[0] not in tops or word in seen:
            continue
        seen.add(word)
        if word.endswith("/"):
            ok = all(seg not in ("", ".", "..") for seg in word[:-1].split("/")) and any(
                f.startswith(word) for f in tree.files)
            report(ok, "prose directory %s %s" % (word, "is tracked" if ok else "is not a tracked directory"))
            continue
        if RANGE_SUFFIX.sub("", word) in inputs:
            ok = RANGE_SUFFIX.sub("", word) in tree.fileset
            report(ok, "prose input %s %s" % (word, "is tracked" if ok else "UNRESOLVED: not a tracked file"))
            continue
        units, why = tree.expand(word)
        report(bool(units), "prose citation %s%s" % (word, "" if units else " UNRESOLVED: " + why))
        for key, path, lo, hi in units:
            cited.setdefault(key, (path, lo, hi))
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
        if up_col in row:
            for owner, name in GH_TOKEN.findall(row[up_col]):
                gh.append(("TSV row %d" % n, owner, re.sub(r"\.git$", "", name)))
        if path_col in row and row[path_col] != EMPTY:
            units, why = tree.expand(row[path_col])
            ok = bool(units) and units[0][2] is None and len(units) == 1
            ok = ok and (len(units) != 1 or units[0][0] == row[path_col])  # one file named without a glob
            report(ok, "TSV row %d evidence %s%s" % (n, row[path_col], "" if ok else " UNRESOLVED: " + (
                why or "not one whole file named without a glob")))
            if ok:
                cited.setdefault(units[0][0], (units[0][1], None, None))
            if ok and sum_col in row:
                got = tree.content_sha(units[0][1], None, None)
                report(row[sum_col] == got, "TSV row %d evidence sha256 matches the file" % n)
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
    timeouts = 0
    if args.offline:
        for tp, owner, name in gh:
            print("skip    %s upstream github.com/%s/%s (offline)" % (tp, owner, name))
    else:
        for tp, owner, name in gh:
            ok = repo_exists(owner, name, args.timeout)
            if ok is None:
                timeouts += 1
                print("BLIND   %s upstream github.com/%s/%s TIMEOUT" % (tp, owner, name))
            else:
                report(ok, "%s upstream github.com/%s/%s %s" % (tp, owner, name, "EXISTS" if ok else "NOT-FOUND"))
    summary = "%d register rows, %d TSV rows, %d failed checks" % (n_rows, n_tsv, len(bad))
    if bad:
        print("VERDICT: FAIL (%s)" % summary)
        return 1
    if anchor_blind is not None:
        print("VERDICT: BLIND (anchor unavailable: %s; every other check passed: %s)" % (anchor_blind, summary))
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
