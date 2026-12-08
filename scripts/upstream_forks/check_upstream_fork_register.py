#!/usr/bin/env python3
"""check_upstream_fork_register.py -- integrity and schema check for the third-party upstream register.

Purpose
  Checks docs/third_party/upstream_fork_register.md (the register) and docs/dependencies/upstream_forks.tsv
  (the machine fork register) against their sources, with allow-lists instead of recognisers:
    * generated blocks: the four blocks between the fixed marker lines are rendered by render() of
      scripts/upstream_forks/render_register.py from the tracked data (candidates.tsv, id_mapping.tsv,
      codegraph_patches.tsv, sources.tsv, the fork TSV, the item database) and compared byte for byte. A
      block missing or present twice, a malformed marker, an END without its BEGIN and any byte
      difference FAIL; a difference prints the first differing line and a diff of at most 20 lines;
    * character set: every byte of the register is LF, printable ASCII (0x20..0x7E) or U+00A7; anything
      else (CR included) FAILs with its code point and line;
    * tables: the only table outside the blocks is the metadata header directly under the H1; its keys
      are a closed ordered list, each exactly once; every other table line, and every '|' outside a
      code span outside the blocks and the header, FAILs;
    * markup: '<' and '\\' FAIL everywhere except on the eight marker lines; only inline links
      [text](target) are allowed (no image, reference definition or reference use); a target is a
      '#heading' of the register, a relative path to a tracked file, or a declared https URL;
    * code spans: one line each, closed by a backtick run of the same length; an unmatched run FAILs;
    * TP tokens: every 'T', optional non-alphanumerics, 'P', optional non-alphanumerics, then a digit
      or one of O o I l | (at a word start) must be exactly TP-<two or more digits>, the id of a row of
      candidates.tsv;
    * item ids: every [A-Z][A-Z0-9]+-<digits> token is a TP id, an item of the database, or an old id
      in id_mapping.tsv; a lower-case token whose upper-case form starts with one of those prefixes
      (tp-01, con-424242) FAILs;
    * prose words (default deny): outside code spans and the generated blocks, '&' and '@' FAIL, and
      every word must fully match the closed prose word grammar: a plain or hyphenated word or a version
      (round-1, v1.6.7, Apache-2.0), a range X..Y, #N, :N or :N-M, N%, an ISO timestamp, a section number
      (section-sign form), an --option, a heading or list marker, or a table rule. Anything else (a
      path, URL, host name, file name, character reference, symbol) FAILs and belongs in a code span;
    * citations: a code span word holding '://' or a path shape ('/', '@', 'github.com', a dot before a
      letter) is a citation and must be exactly one of: a repository path (tracked file, tracked
      directory ending '/', or glob; a line range 1 <= a <= b <= lines; no range on a directory or an
      input file), github.com/OWNER/REPO naming a known repository, or a name in
      docs/third_party/external_names.tsv (kinds github-repo, npm-package, upstream-path, url, code-term,
      each with its own grammar; a code-term is a printable source expression such as process.env,
      without '/', attributed to a known upstream). Every external name must be used;
    * citation manifest (docs/third_party/upstream_fork_register.sha256): the sha256 of every cited file
      and line range; a missing entry, a changed hash, a duplicate and an unused entry FAIL;
    * SHA256SUMS: every tracked SHA256SUMS between a cited file and the root is verified by running
      `sha256sum --check --strict --quiet SHA256SUMS` in its directory (exit 0 required; the tool
      and its version are printed; tool absent or timeout is BLIND). Its lines must match
      '<64 hex> <space or *><name>' (CRLF allowed); a name is mapped by realpath, as the OS opens it;
      an absolute name or one resolving outside the SUMS directory FAILs; a cited file below a
      SHA256SUMS must be listed by one of them;
    * bindings: each row's item description holds its rendered binding line exactly once, and no
      other line of any description names a register row: a line that reads 'register', at most five
      non-word characters, 'row', at most eight, then T, P and a digit or digit look-alike (case
      ignored, so 'Register-row: TP-01' and a line without the file name are caught);
    * the fork TSV against clause (F) of section 11.4.305, read at run time from --anchor: every row
      field phrase maps to one column, every vocabulary value is in its closed set; the anchor absent
      makes the verdict BLIND when everything else passed.
  Without --offline every distinct GitHub repository (row upstreams, TSV URLs, github-repo external
  names) is probed with an anonymous `git ls-remote --heads`; an empty answer is NOT-FOUND, a timeout
  is BLIND.

Usage
  check_upstream_fork_register.py [--repo DIR] [--db SQLITE] [--anchor CONSTITUTION_MD] [--offline]
                                  [--timeout SECONDS] [--print-manifest]
  Defaults: --repo the git top level of the current directory; --db docs/workable_items.db;
  --anchor Constitution.md (relative to --repo). --print-manifest prints the manifest the current cited
  content needs and exits 0; it writes nothing.

Controls (run first; any failure makes the verdict BLIND)
  path-positive / path-negative, db-positive / db-negative, sums-right / sums-wrong (the sha256sum tool
  accepts a right hash and refuses a wrong one), repo-positive / repo-negative (network mode only).

Outputs
  every line goes through one sink (render_register.redact) that rewrites a path under the checkout
  root to its repository-relative form and the root alone to '.', the home directory to <HOME> and any
  other absolute path to <abs>/<basename>; an uncaught exception goes through it too.

Exit
  0 PASS; 1 FAIL; 2 BLIND (a control failed, a source is unreadable, the anchor is absent with every
  other check passing, a probe or the SUMS tool timed out, or an internal error); 3 PASS-OFFLINE (never
  a pass); 64 usage error.

Limits (stated, not closed)
  The manifest is written by --print-manifest, so a cited file outside every SHA256SUMS can be
  rewritten together with its manifest line; review of the manifest diff is the control. A cited line
  is not proven to say what the prose claims. An external name is declared, not verified (except
  github-repo names online). A link fragment into another file is not checked. A binding written
  in another word order ("Row TP-01 of the register") is not recognised. A code-term is declared, not
  checked against the upstream source.

Side-effects
  none: reads files, the database (read-only URI), `git ls-files`, runs sha256sum in a temporary
  directory for its control; network reads only.

Dependencies
  python3 (standard library), git, sha256sum supporting --check --strict (GNU or uutils coreutils)

Cross-references
  docs/scripts/check_upstream_fork_register.md, scripts/upstream_forks/render_register.py,
  scripts/upstream_forks/tests/test_check_upstream_fork_register.py, section 11.4.305 (F), 11.4.294 (H),
  11.4.273 (control needles), 11.4.201 (BLIND is never a pass).
"""
import argparse
import difflib
import fnmatch
import hashlib
import os
import posixpath
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import traceback

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_register as rr  # noqa: E402

MANIFEST = "docs/third_party/upstream_fork_register.sha256"
CHECKER = "scripts/upstream_forks/check_upstream_fork_register.py"
SUMS = "SHA256SUMS"
METADATA_KEYS = ["Revision", "Created", "Last modified", "Status", "Status summary", "Authority", "Landing order",
                 "Scope", "Issues", "Item ids", "Issues summary", "Fixed", "Fixed summary", "Continuation"]
META_ROW = re.compile(r"^\| ([^|]+) \| ([^|]+) \|$")
CITATION = re.compile(r"^([A-Za-z0-9_.@*-]+(?:/[A-Za-z0-9_.@*-]+)*/?)(?::([0-9]+)(?:-([0-9]+))?)?$")
TOKEN_SHAPE = re.compile(r"^([A-Za-z0-9_.*-]+(?:/[A-Za-z0-9_.*-]+)*)(?::([0-9]+)(?:-([0-9]+))?)?$")
TP_TRIGGER = re.compile(r"(?<![A-Za-z0-9])[Tt][^A-Za-z0-9\n]*[Pp][^A-Za-z0-9\n]*[0-9OoIl|]")
TP_CANON = re.compile(r"TP-[0-9]{2,}(?![A-Za-z0-9])")
ITEM_TOKEN = re.compile(r"(?<![A-Za-z0-9])[A-Z][A-Z0-9]+-[0-9]+(?![A-Za-z0-9])")
LINK = re.compile(r"\[([^\[\]\n]*)\]\(([^\s()<>]*)\)")
BAD_LINK = re.compile(r"\]\(|!\[|\]\[|^ {0,3}\[[^\]]*\]:")
TABLE_LINE = re.compile(r"^\s*(?:>\s*)?\|")
HEADING = re.compile(r"^#{1,6}\s+(.*?)\s*#*\s*$")
SUMS_LINE = re.compile(r"^([0-9A-Fa-f]{64}) ([ *])(.+?)\r?$")
NPM_NAME = re.compile(r"^(?:@[a-z0-9][a-z0-9._-]*/)?[a-z0-9][a-z0-9._-]*$")
UPSTREAM_PATH = re.compile(r"^[A-Za-z0-9_.@-]+(?:/[A-Za-z0-9_.@-]+)*$")
URL_NAME = re.compile(r"^https://((?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,})(/[A-Za-z0-9_.~%/-]*)?$")
KINDS = ("github-repo", "npm-package", "upstream-path", "url", "code-term")
CODE_TERM = re.compile(r"^[!-~]+$")  # printable ASCII, no space; quoted verbatim from its upstream
ANCHOR_HEAD = "### §11.4.305 —"
ANCHOR_DEFAULT = "Constitution.md"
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
# a line is binding-shaped when 'register' and 'row' (any case, at most five separators between them) are
# followed by a TP-like token (at most eight separators): the exact binding form and its near variants
# (hyphen, underscore, no file name) all match; a file list naming the register file does not
BINDING_LIKE = re.compile(r"register[\W_]{0,5}row[\W_]{0,8}t[\W_]{0,3}p[\W_]{0,3}[0-9OoIl|]", re.I)
# the prose word grammar (default-deny): outside code spans and link targets every word, after removing
# ( ) [ ] " * ~ and stripping a leading ' _ and trailing . , ; : ! ? ' _, must be one of these shapes
PROSE_WORD = re.compile(
    r"(?:[A-Za-z0-9]+(?:[-'_][A-Za-z0-9]+)*(?:\.[0-9]+)*"  # word, hyphenated word, version 'v1.6.7', 'Apache-2.0'
    r"|[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*\.\.[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*"  # range 'TP-01..TP-09'
    r"|#[0-9]+|:[0-9]+(?:-[0-9]+)?|[0-9]+%"  # '#1567', ':2459', '40%'
    r"|[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z"  # timestamp
    r"|\u00a7[0-9]+(?:\.[0-9]+)*[A-Z0-9]*"  # section mark '§11.4.305(A)(3)' (parentheses removed)
    r"|--[a-z][a-z0-9-]*|#{1,6}|[-+]|[|:-]+)")  # option '--mcp', heading marks, list marks, table rules
# a code-span token is path-shaped (so it must resolve) when it holds '/', '@', 'github.com' or a dotted name
PATH_SHAPED = re.compile(r"/|@|github\.com|(?:^|[^A-Za-z0-9])\.[A-Za-z]|[A-Za-z0-9_)\]}]\.[A-Za-z]", re.I)
ID_SHAPE = re.compile(r"^([A-Za-z][A-Za-z0-9]*)-[0-9]+$")
EMPTY = "-"
SUMS_RIGHT = "abc\n"


class Blind(Exception):
    pass


class Out:
    """The one output sink: every line, diff and exception message passes rr.redact()."""

    def __init__(self):
        self.repo = None

    def line(self, text, err=False):
        stream = sys.stderr if err else sys.stdout
        stream.write(rr.redact(text, self.repo).rstrip("\n") + "\n")
        stream.flush()


OUT = Out()


def excepthook(etype, value, tb):
    OUT.line("".join(traceback.format_exception(etype, value, tb)), err=True)
    OUT.line("VERDICT: BLIND (internal error: %s)" % etype.__name__)
    os._exit(2)


# ---- tracked tree -----------------------------------------------------------------------------------

def tracked_files(repo):
    out = subprocess.run(["git", "-C", repo, "ls-files", "-z"], capture_output=True)
    if out.returncode != 0:
        raise Blind("git ls-files failed in %s" % repo)
    return [p for p in out.stdout.decode("utf-8", "replace").split("\0") if p]


def read_bytes(repo, path):
    try:
        with open(os.path.join(repo, path), "rb") as fh:
            return fh.read()
    except OSError as exc:
        raise Blind("cannot read %s (%s)" % (os.path.join(repo, path), exc.strerror))


def glob_match(path, pattern):
    """Shell-like: '*' never crosses a '/'."""
    a, b = path.split("/"), pattern.split("/")
    return len(a) == len(b) and all(fnmatch.fnmatchcase(x, y) for x, y in zip(a, b))


class Tree:
    def __init__(self, repo):
        self.repo = repo
        self.files = tracked_files(repo)
        self.fileset = set(self.files)
        self.tops = {f.split("/", 1)[0] for f in self.files if "/" in f}

    def is_dir(self, path):
        return any(f.startswith(path.rstrip("/") + "/") for f in self.files)

    def expand(self, token):
        """Return (list of (key, path, lo, hi), reason)."""
        m = TOKEN_SHAPE.match(token)
        if m is None:
            return [], "not a normalised path"
        path, lo, hi = m.group(1), m.group(2), m.group(3)
        segs = path.split("/")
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
        if lo is not None:
            data = b"".join(data.splitlines(True)[lo - 1:hi])
        return hashlib.sha256(data).hexdigest()


def repo_exists(owner, name, timeout):
    url = "https://github.com/%s/%s" % (owner, name)
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="/bin/false")
    try:
        r = subprocess.run(["git", "ls-remote", "--heads", url], capture_output=True, timeout=timeout, env=env)
    except subprocess.TimeoutExpired:
        return None
    return r.returncode == 0 and bool(r.stdout.strip())


# ---- anchor -----------------------------------------------------------------------------------------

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


# ---- document structure -----------------------------------------------------------------------------

def markers():
    return {rr.begin_marker(b): ("begin", b) for b in rr.BLOCKS} | {rr.end_marker(b): ("end", b) for b in rr.BLOCKS}


def split_blocks(lines, report):
    """Return ({block: content bytes}, {line index: block} for content lines, set of marker indices)."""
    mk = markers()
    content, inside, marker_lines, open_block = {}, {}, set(), None
    start = None
    for i, l in enumerate(lines):
        if l.startswith("<!--"):
            if l not in mk:
                report(False, "line %d is a comment or marker outside the closed marker set" % (i + 1))
                continue
            marker_lines.add(i)
            kind, name = mk[l]
            if kind == "begin":
                if open_block is not None:
                    report(False, "line %d: BEGIN %s inside block %s" % (i + 1, name, open_block))
                if name in content:
                    report(False, "block %s appears more than once" % name)
                open_block, start = name, i
            else:
                if open_block != name:
                    report(False, "line %d: END %s without its BEGIN" % (i + 1, name))
                    continue
                body = lines[start + 1:i]
                content.setdefault(name, ("".join(x + "\n" for x in body)).encode("utf-8"))
                content.setdefault("@" + name, start + 2)
                for j in range(start + 1, i):
                    inside[j] = name
                open_block = None
        elif open_block is not None:
            pass
    if open_block is not None:
        report(False, "block %s has no END marker" % open_block)
    for b in rr.BLOCKS:
        if b not in content:
            report(False, "block %s is missing" % b)
    return content, inside, marker_lines


def compare_blocks(content, rendered, report):
    for b in rr.BLOCKS:
        if b not in content:
            continue
        got, want = content[b], rendered[b]
        if got == want:
            report(True, "block %s equals its rendering (%d bytes)" % (b, len(want)))
            continue
        g, w = got.decode("utf-8", "replace").split("\n"), want.decode("utf-8").split("\n")
        first = next((k for k in range(max(len(g), len(w))) if k >= len(g) or k >= len(w) or g[k] != w[k]), 0)
        report(False, "block %s differs from its rendering, first at register line %d" % (b, content["@" + b] + first))
        diff = list(difflib.unified_diff(w, g, "rendered", "register", lineterm="", n=1))[:20]
        for d in diff:
            OUT.line("        | " + d)


def check_charset(text, report):
    for n, line in enumerate(text.split("\n"), start=1):
        for c in line:
            if not rr.char_ok(c):
                report(False, "line %d holds U+%04X, outside LF, printable ASCII and U+00A7" % (n, ord(c)))


def check_metadata(lines, report):
    """Return the set of line indices of the metadata table."""
    meta = set()
    if not lines or not lines[0].startswith("# "):
        report(False, "line 1 is not the H1 title")
        return meta
    if len(lines) < 4 or lines[1] != "" or lines[2] != "| Field | Value |" or lines[3] != "| --- | --- |":
        report(False, "the metadata table '| Field | Value |' / '| --- | --- |' is not directly under the H1")
        return meta
    meta.update({2, 3})
    keys, i = [], 4
    while i < len(lines) and lines[i] != "":
        m = META_ROW.match(lines[i])
        meta.add(i)
        if m is None:
            report(False, "metadata line %d is not '| <key> | <value> |'" % (i + 1))
        else:
            keys.append(m.group(1))
        i += 1
    ok = keys == METADATA_KEYS
    report(ok, "metadata keys are the closed ordered list, each once" if ok else
           "metadata keys %r differ from the closed ordered list %r" % (keys, METADATA_KEYS))
    return meta


def code_spans(line):
    """Return (list of (start, end, content)) or raise ValueError for an unmatched backtick run."""
    spans, i = [], 0
    while i < len(line):
        if line[i] != "`":
            i += 1
            continue
        j = i
        while j < len(line) and line[j] == "`":
            j += 1
        run = j - i
        k = j
        close = None
        while k < len(line):
            if line[k] == "`":
                e = k
                while e < len(line) and line[e] == "`":
                    e += 1
                if e - k == run:
                    close = (k, e)
                    break
                k = e
            else:
                k += 1
        if close is None:
            raise ValueError("unmatched backtick run at column %d" % (i + 1))
        body = line[j:close[0]]
        if len(body) >= 2 and body[0] == " " and body[-1] == " " and body.strip():
            body = body[1:-1]
        spans.append((i, close[1], body))
        i = close[1]
    return spans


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


def blank(s, a, b):
    return s[:a] + " " * (b - a) + s[b:]


# ---- external names ---------------------------------------------------------------------------------

def external_names(repo, tree, known_repos, report):
    """Read external_names.tsv; return {name: kind} of the valid entries."""
    try:
        rows = rr.read_tsv(repo, rr.EXTERNAL_NAMES, rr.COLUMNS[rr.EXTERNAL_NAMES])
    except rr.Refusal as exc:
        report(False, "external names: %s" % exc)
        return {}, set()
    names, github = {}, set()
    for r in rows:  # github-repo names first, so an upstream-path may name one declared below it
        if r["kind"] == "github-repo":
            try:
                github.add(rr.parse_github_repo(r["name"], "bare"))
            except rr.Refusal:
                pass
    for r in rows:
        name, kind, up = r["name"], r["kind"], r["upstream"]
        why = None
        if name in names:
            why = "listed twice"
        elif kind not in KINDS:
            why = "kind %r is not one of %s" % (kind, ", ".join(KINDS))
        elif kind not in ("upstream-path", "code-term") and up != EMPTY:
            why = "only an upstream-path or a code-term names an upstream"
        elif kind == "github-repo":
            try:
                rr.parse_github_repo(name, "bare")
            except rr.Refusal as exc:
                why = str(exc)
        elif kind == "npm-package":
            if NPM_NAME.match(name) is None or len(name) > 214:
                why = "not an npm package name"
        elif kind in ("upstream-path", "code-term"):
            segs = name.split("/")
            if kind == "upstream-path" and (UPSTREAM_PATH.match(name) is None or any(s in (".", "..") for s in segs)):
                why = "not a normalised relative path"
            elif kind == "code-term" and (CODE_TERM.match(name) is None or "/" in name or
                                          PATH_SHAPED.search(name) is None):
                why = "not a code term (printable ASCII, no space, no '/', holding a dotted name)"
            elif segs[0] in tree.tops or name in tree.fileset:
                why = "names a path of this repository (cite it instead)"
            else:
                try:
                    if rr.parse_github_repo(up, "bare") not in known_repos | github:
                        why = "its upstream %s is not a known repository" % up
                except rr.Refusal as exc:
                    why = "upstream: %s" % exc
        elif kind == "url":
            m = URL_NAME.match(name)
            if m is None:
                why = "not an https URL with a host"
            elif m.group(1) == "github.com" or m.group(1).endswith(".github.com"):
                why = "a GitHub URL is declared as github-repo"
        if why is not None:
            report(False, "external name %s (%s): %s" % (name, kind, why))
            continue
        names[name] = kind
    return names, github


# ---- the register document --------------------------------------------------------------------------

def check_document(args, tree, data, conn, report, cited):
    rel = rr.REGISTER
    text = read_bytes(args.repo, rel).decode("utf-8", "replace")
    check_charset(text, report)
    lines = text.split("\n")
    meta = check_metadata(lines, report)
    content, inside, marker_lines = split_blocks(lines, report)
    compare_blocks(content, rr.render(data), report)

    tps = {r["id"] for r in data["candidates"]}
    olds = {r["old"] for r in data["id_mapping"]}
    known = set()
    for r in data["candidates"]:
        for u in r["upstreams"].split(";"):
            known.add(rr.parse_github_repo(u.strip(), "bare"))
    names, github = external_names(args.repo, tree, known, report)
    known_l = {(o.lower(), n.lower()) for o, n in known | github}
    used = set()
    slugs = heading_slugs(lines)
    inputs = {rr.REGISTER, MANIFEST, rr.CANDIDATES, rr.EXTERNAL_NAMES, rr.ID_MAPPING, rr.TP05_PATCHES, rr.SOURCES,
              rr.FORK_TSV, rr.RENDERER, CHECKER, rr.DATABASE, ANCHOR_DEFAULT, os.path.relpath(args.db, args.repo),
              os.path.relpath(args.anchor, args.repo)}
    items_cache = {}
    prefixes = {"TP"} | {r[0].split("-", 1)[0] for r in conn.execute("select atm_id from items") if r[0]} | \
        {o.split("-", 1)[0] for o in olds}

    def item_exists(i):
        if i not in items_cache:
            items_cache[i] = conn.execute("select 1 from items where atm_id=?", (i,)).fetchone() is not None
        return items_cache[i]

    def cite(c, where):
        if names.get(c) == "code-term":
            used.add(c)
            report(True, "%s %s is a declared code-term" % (where, c))
            return
        if "://" in c:
            ok = names.get(c) == "url"
            if ok:
                used.add(c)
            report(ok, "%s URL %s %s" % (where, c, "is a declared url" if ok else "is not a declared url"))
            return
        m = CITATION.match(c)
        if m is None:
            report(False, "%s citation %r is not a path, github.com/OWNER/REPO or a declared name" % (where, c))
            return
        path, lo = m.group(1), m.group(2)
        if path.startswith("github.com/"):
            try:
                o, n = rr.parse_github_repo(path, "bare")
                ok = lo is None and (o.lower(), n.lower()) in known_l
            except rr.Refusal:
                ok = False
            if ok and path in names:
                used.add(path)
            report(ok, "%s %s %s" % (where, c, "is a known repository" if ok else
                                     "is not a known github.com/OWNER/REPO"))
            return
        first = path.split("/", 1)[0]
        if first in tree.tops or path in tree.fileset:
            if path.endswith("/"):
                ok = lo is None and all(s not in ("", ".", "..") for s in path[:-1].split("/")) \
                    and tree.is_dir(path)
                report(ok, "%s directory %s %s" % (where, c, "is tracked" if ok else
                                                   "is not a tracked directory (or carries a range)"))
                return
            if path in inputs:
                ok = lo is None and path in tree.fileset
                report(ok, "%s input %s %s" % (where, c, "is tracked" if ok else
                                               "is not tracked or carries a range"))
                return
            units, why = tree.expand(c)
            report(bool(units), "%s citation %s%s" % (where, c, "" if units else " UNRESOLVED: " + why))
            for key, p, a, b in units:
                cited.setdefault(key, (p, a, b))
            return
        if path in names and names[path] in ("upstream-path", "npm-package") and \
                (lo is None or names[path] == "upstream-path"):
            used.add(path)
            report(True, "%s %s is a declared %s" % (where, c, names[path]))
            return
        report(False, "%s %s is not a tracked path, a known repository or a declared external name" % (where, c))

    for i, line in enumerate(lines):
        if i in marker_lines:
            continue
        where = "line %d:" % (i + 1)
        for ch in "<\\":
            if ch in line:
                report(False, "%s holds %r outside a marker line" % (where, ch))
        if i not in inside and i not in meta and TABLE_LINE.match(line):
            report(False, "%s is a table line outside the metadata header and the generated blocks" % where)
        try:
            spans = code_spans(line)
        except ValueError as exc:
            report(False, "%s %s" % (where, exc))
            continue
        masked = line
        for a, b, _ in spans:
            masked = blank(masked, a, b)
        scan = line
        for m in LINK.finditer(masked):
            target = m.group(2)
            masked = blank(masked, m.start(2) - 2, m.end(2) + 1)
            scan = blank(scan, m.start(2), m.end(2))
            if target.startswith("#"):
                report(target[1:] in slugs, "%s link %s %s" % (where, target, "names a heading" if target[1:] in
                                                               slugs else "names no heading"))
            elif target.startswith("https://"):
                ok = names.get(target) == "url"
                if not ok:
                    try:
                        o, n = rr.parse_github_repo(target[len("https://"):], "bare")
                        ok = (o.lower(), n.lower()) in known_l
                        if ok and target[len("https://"):] in names:
                            used.add(target[len("https://"):])
                    except rr.Refusal:
                        ok = False
                elif ok:
                    used.add(target)
                report(ok, "%s link %s %s" % (where, target, "is declared" if ok else "is not a declared URL"))
            else:
                t = posixpath.normpath(posixpath.join(posixpath.dirname(rel), target.split("#", 1)[0]))
                ok = bool(target) and t in tree.fileset
                report(ok, "%s link %s %s" % (where, target, ("resolves to " + t) if ok else
                                              "does not resolve to a tracked file"))
        if BAD_LINK.search(masked):
            report(False, "%s holds an image, a reference link or a link that is not [text](target)" % where)
        if i not in inside and i not in meta and "|" in masked:
            report(False, "%s holds '|' outside a code span" % where)
        if i in meta and i >= 4:
            mm = META_ROW.match(line)
            if mm and "|" in mm.group(2):
                report(False, "%s metadata value holds '|'" % where)
        # prose (default-deny): outside code spans and link targets, '&' (a character reference renders
        # as any character) and '@' (an email autolink) are refused, and every word must match PROSE_WORD
        for ch in "&@":
            if ch in masked:
                report(False, "%s holds %r outside a code span" % (where, ch))
        for w in re.split(r"[\s|]+", masked):
            w = re.sub(r"[()\[\]\"*~]", "", w).lstrip("'_").rstrip(".,;:!?'_")
            if not w or "&" in w or "@" in w:
                continue
            if PROSE_WORD.fullmatch(w) is None:
                report(False, "%s word %r is outside the prose word grammar (a path, URL, file name or "
                       "other non-word belongs in a code span, where it must resolve)" % (where, w))
                continue
            idm = ID_SHAPE.match(w)
            if idm and idm.group(1) != idm.group(1).upper() and idm.group(1).upper() in prefixes:
                report(False, "%s word %r is a lower-case item or TP id (ids are written in upper case)" % (where, w))
        for a, b, c in spans:
            for tok in c.split():  # a span with spaces is a list of tokens; each is judged alone
                tok = tok.strip("`*_~").rstrip(".,;:!?").strip("`*_~") if len(c.split()) > 1 else tok
                if "://" in tok or PATH_SHAPED.search(tok):
                    cite(tok, where)
        for m in TP_TRIGGER.finditer(scan):
            canon = TP_CANON.match(scan, m.start())
            ok = canon is not None and canon.group(0) in tps
            report(ok, "%s TP token %r %s" % (where, scan[m.start():m.end() + 2],
                                               "is a register row" if ok else
                                               "is not exactly TP-<digits> naming a row of candidates.tsv"))
        for m in ITEM_TOKEN.finditer(scan):
            tok = m.group(0)
            if tok.startswith("TP-"):
                continue
            ok = item_exists(tok) or tok in olds
            if not ok:
                report(False, "%s item id %s is not in the database or id_mapping.tsv" % (where, tok))
    for n in sorted(names):
        report(n in used, "external name %s is %s" % (n, "used" if n in used else "not used in the register"))
    return known | github


# ---- bindings ---------------------------------------------------------------------------------------

def check_bindings(data, conn, report):
    want = {r["item"]: rr.binding_line(r["id"], rr.REGISTER) for r in data["candidates"]}
    found = {}
    for atm_id, desc in conn.execute("select atm_id, description from items"):
        for l in (desc or "").split("\n"):
            if BINDING_LIKE.search(l):
                found.setdefault(atm_id, []).append(l.strip())
    for item, line in sorted(want.items()):
        got = found.get(item, [])
        ok = got == [line]
        report(ok, "item %s description holds its binding line exactly once%s" % (
            item, "" if ok else " (found %r)" % got))
    for item in sorted(set(found) - set(want)):
        report(False, "item %s names a row of this register but is not a register row's item" % item)


# ---- SHA256SUMS -------------------------------------------------------------------------------------

def sums_tool(timeout):
    exe = shutil.which("sha256sum")
    if exe is None:
        raise Blind("sha256sum is not on PATH")
    try:
        v = subprocess.run([exe, "--version"], capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        raise Blind("sha256sum --version timed out")
    first = (v.stdout.decode("utf-8", "replace").splitlines() or ["?"])[0]
    return exe, "%s (%s)" % (first, os.path.realpath(exe))


def run_sums(exe, directory, timeout):
    try:
        r = subprocess.run([exe, "--check", "--strict", "--quiet", SUMS], cwd=directory, capture_output=True,
                           timeout=timeout)
    except subprocess.TimeoutExpired:
        raise Blind("sha256sum timed out in %s" % directory)
    return r.returncode, (r.stdout + r.stderr).decode("utf-8", "replace")


def sums_control(exe, timeout):
    d = tempfile.mkdtemp(prefix="tp_sums_control_")
    try:
        with open(os.path.join(d, "f.txt"), "w") as fh:
            fh.write(SUMS_RIGHT)
        right = hashlib.sha256(SUMS_RIGHT.encode()).hexdigest()
        with open(os.path.join(d, SUMS), "w") as fh:
            fh.write("%s  f.txt\n" % right)
        a, _ = run_sums(exe, d, timeout)
        with open(os.path.join(d, SUMS), "w") as fh:
            fh.write("%s  f.txt\n" % ("0" * 64))
        b, _ = run_sums(exe, d, timeout)
        return a == 0, b != 0
    finally:
        shutil.rmtree(d, ignore_errors=True)


def check_sums(args, tree, cited, exe, report):
    files = sorted({p for p, _, _ in cited.values()})
    above = {}
    for path in files:
        d = posixpath.dirname(path)
        if posixpath.basename(path) == SUMS:
            d = posixpath.dirname(d) if d else None
        while d is not None:
            s = posixpath.join(d, SUMS) if d else SUMS
            if s in tree.fileset:
                above.setdefault(path, []).append(s)
            if not d:
                break
            d = posixpath.dirname(d)
    listed = {}
    for s in sorted({s for v in above.values() for s in v}):
        sdir = os.path.join(args.repo, posixpath.dirname(s))
        real_dir = os.path.realpath(sdir)
        rc, out = run_sums(exe, sdir, args.timeout)
        report(rc == 0, "%s verified by sha256sum --check --strict (exit %d)%s" % (
            s, rc, "" if rc == 0 else ": " + " ".join(out.split())[:200]))
        names = set()
        for n, raw in enumerate(read_bytes(args.repo, s).decode("utf-8", "replace").split("\n"), start=1):
            if raw == "":
                continue
            m = SUMS_LINE.match(raw)
            if m is None:
                report(False, "%s line %d is not '<sha256> <space or *><name>' (BSD tag and escaped names "
                       "are refused)" % (s, n))
                continue
            name = m.group(3)
            if name.startswith("\\") or os.path.isabs(name):
                report(False, "%s line %d names %r: escaped or absolute names are refused" % (s, n, name))
                continue
            real = os.path.realpath(os.path.join(sdir, name))
            if not real.startswith(real_dir + os.sep):
                report(False, "%s line %d names %r, which resolves outside its directory" % (s, n, name))
                continue
            names.add(real)
        listed[s] = names
    for path, sums in sorted(above.items()):
        real = os.path.realpath(os.path.join(args.repo, path))
        ok = any(real in listed.get(s, ()) for s in sums)
        report(ok, "%s is listed by %s" % (path, ", ".join(sums)) if ok else
               "%s is not listed by %s (a SHA256SUMS above it)" % (path, ", ".join(sums)))


def check_manifest(args, tree, cited, report):
    path = os.path.join(args.repo, MANIFEST)
    if not os.path.isfile(path):
        report(False, "citation manifest not found: %s" % MANIFEST)
        return
    report(MANIFEST in tree.fileset, "citation manifest %s is tracked" % MANIFEST)
    entries = {}
    for n, line in enumerate(read_bytes(args.repo, MANIFEST).decode("utf-8", "replace").splitlines(), start=1):
        parts = line.split("  ", 1)
        if len(parts) != 2 or not re.match(r"^[0-9a-f]{64}$", parts[0]):
            report(False, "citation manifest line %d is not '<sha256>  <token>'" % n)
            continue
        if parts[1] in entries:
            report(False, "citation manifest: %s is listed more than once" % parts[1])
        entries[parts[1]] = parts[0]
    for key, (p, lo, hi) in sorted(cited.items()):
        if key not in entries:
            report(False, "%s has no citation manifest entry" % key)
            continue
        got = tree.content_sha(p, lo, hi)
        report(got == entries[key], "%s sha256 %s the citation manifest" % (
            key, "matches" if got == entries[key] else "differs from"))
    for key in sorted(set(entries) - set(cited)):
        report(False, "citation manifest entry %s is not cited by the register" % key)


# ---- fork TSV ---------------------------------------------------------------------------------------

def check_tsv(args, tree, conn, vocab, sentence, report, data, cited, gh):
    raw = read_bytes(args.repo, rr.FORK_TSV).decode("utf-8", "replace").split("\n")
    register_items = {r["item"] for r in data["candidates"]}
    row_upstream = {r["item"]: "https://github.com/%s/%s" % rr.parse_github_repo(r["upstreams"].split(";")[0].strip())
                    for r in data["candidates"]}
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
    enum_cols = {}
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
            report(v in members or (v == EMPTY and col != life_col), "TSV row %d %s=%r in clause (F) set" % (n, col, v))
        if any(v == "security-private" for v in row.values()):
            report(False, "TSV row %d is security-private in a public register (clause (F), (I)(4))" % n)
        if item_col in row:
            hit = conn.execute("select 1 from items where atm_id=?", (row[item_col],)).fetchone()
            report(hit is not None, "TSV row %d item %s in database" % (n, row[item_col]))
            report(row[item_col] in register_items, "TSV row %d item %s is an item of a register row" % (n, row[item_col]))
        to_bind = []
        for col in header:
            v = row[col]
            if "github" not in v.lower() and "://" not in v:
                continue
            try:
                owner, name = rr.parse_github_repo(v, "tsv")
            except rr.Refusal:
                report(False, "TSV row %d %s=%r is not an https://github.com/<owner>/<repo> URL" % (n, col, v))
                continue
            gh.add((owner, name))
            if col == up_col and row.get(item_col) in row_upstream:
                want = row_upstream[row[item_col]]
                report("https://github.com/%s/%s" % (owner, name) == want,
                       "TSV row %d upstream_url %r == register row upstream %r" % (n, v, want))
            elif col != up_col:
                to_bind.append((col, owner, name))
        evidence_text = None
        if path_col in row and row[path_col] != EMPTY:
            units, why = tree.expand(row[path_col])
            ok = len(units) == 1 and units[0][2] is None and units[0][0] == row[path_col]
            report(ok, "TSV row %d evidence %s%s" % (n, row[path_col], "" if ok else " UNRESOLVED: " + (
                why or "not one whole file named without a glob")))
            if ok:
                cited.setdefault(units[0][0], (units[0][1], None, None))
                evidence_text = read_bytes(args.repo, units[0][1]).decode("utf-8", "replace")
                if sum_col in row:
                    report(row[sum_col] == tree.content_sha(units[0][1], None, None),
                           "TSV row %d evidence sha256 matches the file" % n)
        for col, owner, name in to_bind:
            if evidence_text is None:
                report(False, "TSV row %d %s github.com/%s/%s cannot be bound (no valid evidence file)"
                       % (n, col, owner, name))
                continue
            pat = re.compile(r"(?<![A-Za-z0-9.-])github\.com/%s/%s(?:\.git)?(?![A-Za-z0-9_.-])" % (
                re.escape(owner), re.escape(name)), re.I)
            report(pat.search(evidence_text) is not None, "TSV row %d %s github.com/%s/%s is %s" % (
                n, col, owner, name, "found in its evidence file" if pat.search(evidence_text)
                else "not found in its evidence file"))
    return len(body) - 1


# ---- main -------------------------------------------------------------------------------------------

def main(argv=None):
    ap = rr.SinkParser(description=__doc__.split("\n\n")[0], sink=lambda t: OUT.line(t, err=True))
    ap.add_argument("--repo")
    ap.add_argument("--db", default=rr.DATABASE)
    ap.add_argument("--anchor", default=ANCHOR_DEFAULT)
    ap.add_argument("--offline", action="store_true")
    ap.add_argument("--timeout", type=int, default=30)
    ap.add_argument("--print-manifest", action="store_true")
    try:
        args = ap.parse_args(argv)
    except SystemExit as exc:
        return 0 if exc.code == 0 else 64
    if not args.repo:
        top = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        if top.returncode != 0:
            OUT.line("VERDICT: BLIND (not inside a git work tree; pass --repo)")
            return 2
        args.repo = top.stdout.strip()
    args.repo = os.path.abspath(args.repo)
    OUT.repo = args.repo
    for name in ("db", "anchor"):
        val = getattr(args, name)
        setattr(args, name, val if os.path.isabs(val) else os.path.join(args.repo, val))
    quiet = args.print_manifest
    bad = []

    def report(ok, text):
        if not quiet:
            OUT.line(("ok      " if ok else "FAIL    ") + text)
        if not ok:
            bad.append(text)

    if not quiet:
        OUT.line("INPUT   db=%s anchor=%s" % (args.db, args.anchor))
    anchor_blind = None
    try:
        tree = Tree(args.repo)
        if not os.path.isfile(args.db):
            raise Blind("database not found: %s" % args.db)
        conn = rr.open_ro(args.db)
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
            vocab, sentence, anchor_blind = None, None, str(exc)
        exe, identity = sums_tool(args.timeout)
        right, wrong = sums_control(exe, args.timeout)
        controls = [
            ("path-positive", bool(tree.expand(rr.REGISTER + ":1-2")[0]), True),
            ("path-negative", bool(tree.expand("docs/findings/zz-fabricated-needle-q9.md")[0]), False),
            ("db-positive", n_items > 0, True),
            ("db-negative", fab is not None, False),
            ("sums-right", right, True),
            ("sums-wrong", wrong, True),
        ]
        if not args.offline and not quiet:
            controls += [("repo-positive", repo_exists("git", "git", args.timeout), True),
                         ("repo-negative", repo_exists("git", "zz-fabricated-needle-q9", args.timeout), False)]
        blind = False
        for name, got, want in controls:
            ok = got is want
            if not quiet:
                OUT.line("CONTROL %-14s got=%s want=%s %s" % (name, got, want, "ok" if ok else "FAILED"))
            blind = blind or not ok
        if not quiet:
            OUT.line("CONTROL %-14s %s" % ("anchor", "ok" if anchor_blind is None else "UNAVAILABLE: " + anchor_blind))
            OUT.line("TOOL    sha256sum %s" % identity)
        if blind:
            OUT.line("VERDICT: BLIND (a control failed; no finding is reported)")
            return 2
        try:
            data = rr.collect(args.repo, args.db)
            rr.render(data)
        except rr.Unreadable as exc:
            raise Blind("a register source cannot be read: %s" % exc)
        except rr.Refusal as exc:
            report(False, "the register data cannot be rendered: %s" % exc)
            OUT.line("VERDICT: FAIL (the register data cannot be rendered)")
            return 1
        cited = {}
        for s in data["sources"]:
            units, why = tree.expand(s["path"])
            ok = len(units) == 1 and units[0][2] is None and units[0][0] == s["path"]
            report(ok, "source %s %s%s" % (s["kind"], s["path"], "" if ok else " UNRESOLVED: " + (why or "not one file")))
            if ok:
                cited.setdefault(s["path"], (s["path"], None, None))
        known = check_document(args, tree, data, conn, report, cited)
        check_bindings(data, conn, report)
        gh = set(known)
        n_tsv = check_tsv(args, tree, conn, vocab, sentence, report, data, cited, gh)
        if quiet:
            for key, (p, lo, hi) in sorted(cited.items()):
                OUT.line("%s  %s" % (tree.content_sha(p, lo, hi), key))
            return 0
        check_sums(args, tree, cited, exe, report)
        check_manifest(args, tree, cited, report)
    except Blind as exc:
        OUT.line("VERDICT: BLIND (%s)" % exc)
        return 2
    probes = {}
    for owner, name in sorted(gh):
        probes.setdefault((owner.lower(), name.lower()), (owner, name))
    timeouts = 0
    for owner, name in probes.values():
        if args.offline:
            OUT.line("skip    github.com/%s/%s (offline)" % (owner, name))
            continue
        ok = repo_exists(owner, name, args.timeout)
        if ok is None:
            timeouts += 1
            OUT.line("BLIND   github.com/%s/%s TIMEOUT" % (owner, name))
        else:
            report(ok, "github.com/%s/%s %s" % (owner, name, "EXISTS" if ok else "NOT-FOUND"))
    summary = "%d register rows, %d TSV rows, %d GitHub repositories, %d failed checks" % (
        len(data["candidates"]), n_tsv, len(probes), len(bad))
    if bad:
        OUT.line("VERDICT: FAIL (%s)" % summary)
        return 1
    if anchor_blind is not None:
        OUT.line("VERDICT: BLIND (anchor unavailable: %s; every other check passed%s: %s)" % (
            anchor_blind, " (offline: upstream reachability NOT checked)" if args.offline else "", summary))
        return 2
    if timeouts:
        OUT.line("VERDICT: BLIND (%d upstream probes timed out; %s)" % (timeouts, summary))
        return 2
    if args.offline:
        OUT.line("VERDICT: PASS-OFFLINE (%s; upstream reachability NOT checked; a cited file outside every "
                 "SHA256SUMS can be rewritten together with its manifest line, see Limits)" % summary)
        return 3
    OUT.line("VERDICT: PASS (%s)" % summary)
    return 0


def cli():
    sys.excepthook = excepthook
    sys.exit(main())


if __name__ == "__main__":
    cli()
