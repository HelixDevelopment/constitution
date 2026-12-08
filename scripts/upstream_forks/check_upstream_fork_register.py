#!/usr/bin/env python3
"""check_upstream_fork_register.py -- fabrication and schema check for the third-party upstream register.

Purpose
  Checks the human register (docs/third_party/upstream_fork_register.md, one `| TP-NN |` row per
  third-party candidate) and the machine fork-pin register (docs/dependencies/upstream_forks.tsv)
  against three sources of truth, so neither can claim what the repository does not hold:
    * the tracked tree: every evidence path in a register row resolves to a file tracked by git
      (repo-relative path, or a glob that matches one); a bare file name is not accepted; a line
      range must lie inside the file; a file listed in a SHA256SUMS next to it must match its hash;
    * the workable-items database: every row names exactly one existing item, and the row's
      Reproduction and Investigation cells quote that item's reproduction_state and
      investigation_state verbatim (the item is the source, the register quotes it);
    * the anchor text of section 11.4.305 (read at run time from --anchor): the TSV header maps every
      "Fork-register row fields, at minimum" phrase of clause (F) to exactly one column, and every
      value in a vocabulary column is a member of the clause (F) closed set that column maps to.
      The schema lives in the anchor only; this script carries no copy of the vocabularies.
  Upstream repositories named as github.com/<owner>/<repo> are checked with an anonymous,
  read-only `git ls-remote --heads` (bounded by --timeout) unless --offline is given.
  Adopted from the round-1 reviewer's check (fabricated-row detection) and extended.

Usage
  check_upstream_fork_register.py [--repo DIR] [--register MD] [--tsv TSV] [--db SQLITE]
                                  [--anchor CONSTITUTION_MD] [--offline] [--timeout SECONDS]
  Defaults (relative to --repo, default: the git top level of the current directory):
    --register docs/third_party/upstream_fork_register.md
    --tsv      docs/dependencies/upstream_forks.tsv
    --db       docs/workable_items.db
    --anchor   Constitution.md

Controls (run first; any failure makes the verdict BLIND, never a pass)
  path-positive   the register's own path with a line range resolves
  path-negative   a fabricated path does not resolve
  db-positive     the database answers and holds at least one item
  db-negative     a fabricated item id is not in the database
  anchor          the section 11.4.305 block, its clause (F) and all five vocabularies parse
  repo-positive / repo-negative (network mode only)  git/git answers, a fabricated repo does not

Outputs
  one line per control and per checked token on stdout, then one VERDICT line.

Exit
  0 PASS                every check passed, upstream reachability included
  1 FAIL                at least one unresolved or inconsistent token
  2 BLIND               a control failed, a source is unreadable, the anchor is absent, or a
                        network probe timed out; never a pass
  3 PASS-OFFLINE        every offline check passed and --offline skipped upstream reachability;
                        never a pass
  64 usage error

Side-effects
  none: reads files, the database (read-only URI) and `git ls-files`; network reads only.

Dependencies
  python3 (standard library), git

Cross-references
  docs/scripts/check_upstream_fork_register.md, scripts/upstream_forks/tests/test_check_upstream_fork_register.sh,
  section 11.4.305 (F), 11.4.294 (H), 11.4.273 (control needles), 11.4.201 (BLIND is never a pass).
"""
import argparse
import fnmatch
import hashlib
import os
import re
import sqlite3
import subprocess
import sys

PATH_TOKEN = re.compile(
    r"[A-Za-z0-9_./*~-]+\.(?:md|tsv|py|err|json|sh|txt|go|ts|js|toml|yaml|yml)(?::~?[0-9]+(?:-[0-9]+)?)?")
GH_TOKEN = re.compile(r"github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)")
ITEM_TOKEN = re.compile(r"\b[A-Z][A-Z0-9]+-[0-9]+\b")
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


class Blind(Exception):
    pass


def tracked_files(repo):
    out = subprocess.run(["git", "-C", repo, "ls-files", "-z"], capture_output=True)
    if out.returncode != 0:
        raise Blind("git ls-files failed in %s" % repo)
    return [p for p in out.stdout.decode("utf-8", "replace").split("\0") if p]


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def resolve_path(token, repo, files, fileset):
    """Return (ok, reason)."""
    m = re.match(r"^(.*?)(?::~?([0-9]+)(?:-([0-9]+))?)?$", token)
    path, lo, hi = m.group(1), m.group(2), m.group(3)
    if "/" not in path:
        return False, "bare file name (cite the repo-relative path)"
    if "*" in path:
        return (any(fnmatch.fnmatch(f, path) for f in files), "glob matches no tracked file")
    if path not in fileset:
        return False, "not a tracked file"
    full = os.path.join(repo, path)
    if lo:
        last = int(hi or lo)
        with open(full, encoding="utf-8", errors="replace") as fh:
            n = sum(1 for _ in fh)
        if last > n:
            return False, "line %d is beyond the file's %d lines" % (last, n)
    sums = os.path.join(os.path.dirname(full), "SHA256SUMS")
    if os.path.isfile(sums):
        rel = os.path.relpath(full, os.path.dirname(full))
        for line in open(sums, encoding="utf-8"):
            parts = line.split()
            if len(parts) == 2 and parts[1].lstrip("*") == rel:
                if parts[0] != sha256_of(full):
                    return False, "sha256 differs from SHA256SUMS"
    return True, ""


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


def check_register(args, files, fileset, conn, report):
    lines = open(args.register, encoding="utf-8").read().split("\n")
    header = next((l for l in lines if re.match(r"^\|\s*ID\s*\|", l)), None)
    if header is None:
        raise Blind("register table header '| ID |' not found")
    cols = [c.strip() for c in header.strip().strip("|").split("|")]
    need = ["ID", "Item", "Reproduction", "Investigation", "Upstream", "Evidence"]
    missing = [n for n in need if n not in cols]
    if missing:
        raise Blind("register header lacks columns: %s" % ", ".join(missing))
    idx = {n: cols.index(n) for n in need}
    rows = [l for l in lines if re.match(r"^\|\s*TP-[0-9]+\s*\|", l)]
    if not rows:
        raise Blind("no TP rows parsed")
    seen_tp, seen_item, gh = set(), set(), []
    for row in rows:
        cells = [c.strip() for c in row.strip().strip("|").split("|")]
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
        db = conn.execute("select reproduction_state, investigation_state from items where atm_id=?", (item,)).fetchone()
        if db is None:
            report(False, "%s item %s NOT IN DATABASE" % (tp, item))
        else:
            for col, val in (("Reproduction", db[0]), ("Investigation", db[1])):
                got = (cells[idx[col]].replace("`", " ").split() or [""])[0]
                report(got == (val or ""), "%s %s cell %r == database %r" % (tp, col, got, val))
        for tok in PATH_TOKEN.findall(cells[idx["Evidence"]]):
            ok, why = resolve_path(tok, args.repo, files, fileset)
            report(ok, "%s evidence %s%s" % (tp, tok, "" if ok else " UNRESOLVED: " + why))
        for owner, name in GH_TOKEN.findall(cells[idx["Upstream"]]):
            gh.append((tp, owner, name))
    return len(rows), gh


def check_tsv(args, files, fileset, conn, vocab, sentence, report):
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
    rest = sentence
    for col, phrase in sorted(fieldmap.items(), key=lambda kv: -len(kv[1])):
        found = phrase in rest
        report(found, "TSV column %s maps to clause (F) phrase %r" % (col, phrase))
        if found:
            rest = rest.replace(phrase, " ", 1)
    left = [w for w in re.findall(r"[A-Za-z0-9`]+", rest) if w not in ("and", "with")]
    report(not left, "every clause (F) row field is mapped (unmapped words: %s)" % (" ".join(left) or "none"))
    enum_cols = {col: vocab[ph] for col, ph in fieldmap.items() if ph in vocab}
    for n, l in enumerate(body[1:], start=1):
        cells = l.split("\t")
        if len(cells) != len(header):
            report(False, "TSV row %d has %d cells, header has %d" % (n, len(cells), len(header)))
            continue
        row = dict(zip(header, cells))
        for col, members in enum_cols.items():
            v = row[col]
            ok = v in members or (v == EMPTY and fieldmap[col] != "lifecycle state")
            report(ok, "TSV row %d %s=%r in clause (F) set" % (n, col, v))
            if v == "security-private":
                report(False, "TSV row %d is security-private in a public register (clause (F), (I)(4))" % n)
        item_col = next((c for c, p in fieldmap.items() if p == "tracked item id"), None)
        if item_col:
            hit = conn.execute("select 1 from items where atm_id=?", (row[item_col],)).fetchone()
            report(hit is not None, "TSV row %d item %s in database" % (n, row[item_col]))
        path_col = next((c for c, p in fieldmap.items() if p == "the evidence path"), None)
        sum_col = next((c for c, p in fieldmap.items() if p.startswith("its sha256")), None)
        if path_col and row[path_col] != EMPTY:
            ok, why = resolve_path(row[path_col], args.repo, files, fileset)
            report(ok, "TSV row %d evidence %s%s" % (n, row[path_col], "" if ok else " UNRESOLVED: " + why))
            if ok and sum_col:
                got = sha256_of(os.path.join(args.repo, row[path_col]))
                report(row[sum_col] == got, "TSV row %d evidence sha256 matches the file" % n)
    return len(body) - 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--repo")
    ap.add_argument("--register", default="docs/third_party/upstream_fork_register.md")
    ap.add_argument("--tsv", default="docs/dependencies/upstream_forks.tsv")
    ap.add_argument("--db", default="docs/workable_items.db")
    ap.add_argument("--anchor", default="Constitution.md")
    ap.add_argument("--offline", action="store_true")
    ap.add_argument("--timeout", type=int, default=30)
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
    for name in ("register", "tsv", "db", "anchor"):
        val = getattr(args, name)
        setattr(args, name, val if os.path.isabs(val) else os.path.join(args.repo, val))

    bad = []

    def report(ok, text):
        print(("ok      " if ok else "FAIL    ") + text)
        if not ok:
            bad.append(text)

    try:
        files = tracked_files(args.repo)
        fileset = set(files)
        rel_register = os.path.relpath(args.register, args.repo)
        if not os.path.isfile(args.db):
            raise Blind("database not found: %s" % args.db)
        conn = sqlite3.connect("file:%s?mode=ro" % args.db, uri=True)
        try:
            n_items = conn.execute("select count(*) from items").fetchone()[0]
            fab = conn.execute("select 1 from items where atm_id='ZZQ-999999'").fetchone()
        except sqlite3.Error as exc:
            raise Blind("database unreadable: %s" % exc)
        vocab, sentence = read_anchor(args.anchor)
        controls = [
            ("path-positive", resolve_path(rel_register + ":1-2", args.repo, files, fileset)[0], True),
            ("path-negative", resolve_path("docs/findings/zz-fabricated-needle-q9.md", args.repo, files, fileset)[0], False),
            ("db-positive", n_items > 0, True),
            ("db-negative", fab is not None, False),
            ("anchor", all(vocab.values()) and bool(sentence), True),
        ]
        if not args.offline:
            controls += [("repo-positive", repo_exists("git", "git", args.timeout), True),
                         ("repo-negative", repo_exists("git", "zz-fabricated-needle-q9", args.timeout), False)]
        blind = False
        for name, got, want in controls:
            ok = got is want
            print("CONTROL %-14s got=%s want=%s %s" % (name, got, want, "ok" if ok else "FAILED"))
            blind = blind or not ok
        if blind:
            print("VERDICT: BLIND (a control failed; no finding is reported)")
            return 2
        print("ANCHOR  vocabularies: " + "; ".join("%s=%d" % (k, len(v)) for k, v in sorted(vocab.items())))
        n_rows, gh = check_register(args, files, fileset, conn, report)
        n_tsv = check_tsv(args, files, fileset, conn, vocab, sentence, report)
    except Blind as exc:
        print("VERDICT: BLIND (%s)" % exc)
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
    if timeouts:
        print("VERDICT: BLIND (%d upstream probes timed out; %s)" % (timeouts, summary))
        return 2
    if args.offline:
        print("VERDICT: PASS-OFFLINE (%s; upstream reachability NOT checked)" % summary)
        return 3
    print("VERDICT: PASS (%s)" % summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
