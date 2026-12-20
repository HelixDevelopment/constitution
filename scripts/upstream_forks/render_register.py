#!/usr/bin/env python3
"""render_register.py -- render the generated blocks of the third-party upstream register from tracked data.

Purpose
  The register document docs/third_party/upstream_fork_register.md holds four generated blocks. Each
  sits between two fixed marker lines and is rendered, byte for byte, from tracked data:
    register-table  one row per docs/third_party/candidates.tsv row (sorted by numeric TP id), with the
                    Reproduction and Investigation cells read from docs/workable_items.db, the licence
                    lead computed from the licence sources, then the fork pin count (data rows of
                    docs/dependencies/upstream_forks.tsv);
    bindings        one line per row naming the item and the binding line its description must hold;
    tp05-patches    docs/third_party/codegraph_patches.tsv, each status cell cross-checked against the
                    probe output named in docs/third_party/sources.tsv;
    id-mapping      docs/third_party/id_mapping.tsv.
  render() is a pure function of the collected data: no clock, no environment, no network. The checker
  (check_upstream_fork_register.py) imports it and compares its output with the committed document.
  Every source cell is refused (never escaped) when it holds a tab, CR, LF, backslash, '|', or any
  character outside printable ASCII (0x20..0x7E) plus U+00A7; so each cell has exactly one rendering.

Usage
  render_register.py [--repo DIR] [--db SQLITE] (--print | --write)
    --print  writes the rendered blocks to stdout (each between its marker lines)
    --write  rewrites the blocks in place in the register; every byte outside them is kept; a missing,
             duplicated or malformed marker is an error and nothing is written

Inputs (relative to --repo, default: the git top level of the current directory)
  docs/third_party/candidates.tsv, external_names.tsv (read by the checker only), id_mapping.tsv,
  codegraph_patches.tsv, sources.tsv; docs/dependencies/upstream_forks.tsv; docs/workable_items.db (read-only
  URI); the files sources.tsv names.

Exit
  0 rendered (and, with --write, written); 1 a source was refused (the reason names the file and row);
  64 usage error.

Side-effects
  --print: none. --write: rewrites the register file only.

Dependencies
  python3 (standard library)

Cross-references
  docs/scripts/render_register.md, scripts/upstream_forks/check_upstream_fork_register.py,
  scripts/upstream_forks/tests/test_render_register.py, section 11.4.305 (F) (a security-private row is
  never written to a public register).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import argparse
import os
import re
import sqlite3
import subprocess
import sys
import traceback
import urllib.parse

REGISTER = "docs/third_party/upstream_fork_register.md"
CANDIDATES = "docs/third_party/candidates.tsv"
EXTERNAL_NAMES = "docs/third_party/external_names.tsv"
ID_MAPPING = "docs/third_party/id_mapping.tsv"
TP05_PATCHES = "docs/third_party/codegraph_patches.tsv"
SOURCES = "docs/third_party/sources.tsv"
FORK_TSV = "docs/dependencies/upstream_forks.tsv"
DATABASE = "docs/workable_items.db"
RENDERER = "scripts/upstream_forks/render_register.py"

COLUMNS = {
    CANDIDATES: ["id", "item", "component", "upstreams", "finding", "evidence", "disposition", "licence_note"],
    EXTERNAL_NAMES: ["name", "kind", "upstream"],
    ID_MAPPING: ["old", "new"],
    TP05_PATCHES: ["patch", "hazard", "status_a", "status_b", "outcome"],
    SOURCES: ["kind", "label", "path"],
}
SOURCE_KINDS = ("licence", "patch-probe-a", "patch-probe-b")
BLOCKS = ("register-table", "bindings", "tp05-patches", "id-mapping")
SECTION = "§"
TP_ID = re.compile(r"^TP-([0-9]{2,})$")
ITEM_ID = re.compile(r"^[A-Z][A-Z0-9]+-[0-9]+$")
GH_OWNER = r"[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38}"
GH_REPO = r"[A-Za-z0-9_.-]+"
GH_BARE = re.compile(r"^github\.com/(%s)/(%s)$" % (GH_OWNER, GH_REPO))
GH_TSV = re.compile(r"^https://github\.com/(%s)/(%s)(?:/(?:pull|issues)/[0-9]+|/commit/[0-9a-f]{7,40})?$"
                    % (GH_OWNER, GH_REPO))
LICENCE_TEXT = (("Apache License", "Version 2.0", "Apache-2.0"), ("MIT License", "", "MIT"))
NO_ASSERTION = ("NOASSERTION", "")
REPO_HEADER = ["ID", "Item", "Reproduction", "Investigation", "Component", "Upstream", "Finding", "Evidence",
               "Disposition", "Licence"]
PATCH_OUTCOME_HEADER = SECTION + "11.4.305(A)(2) outcome"


# An absolute path starts at a '/' not preceded by a path character, a '/' (the second slash of '//') or
# '>' (already redacted '<abs>/x', '<HOME>/x'); '=' and ':' are NOT in the set, so 'db=/x/y' and 'a:/x/y'
# are redacted (a URL is safe without them: '//host' never matches, the next '/' follows a path character).
ABS_PATH = re.compile(r"(?<![A-Za-z0-9_.@+~%/>-])/[A-Za-z0-9_.@+~%=-]+(?:/[A-Za-z0-9_.@+~%=-]+)*/?")
PATH_TAIL = r"(?![A-Za-z0-9_.@+~%=-])"


def home_dirs():
    """$HOME and the password-database home, as given and as realpaths (longest first)."""
    found = set()
    if os.environ.get("HOME"):
        found.update({os.environ["HOME"], os.path.realpath(os.environ["HOME"])})
    try:
        import pwd
        entry = pwd.getpwuid(os.getuid()).pw_dir
        found.update({entry, os.path.realpath(entry)})
    except (ImportError, KeyError):
        pass
    return sorted({d.rstrip("/") for d in found if d.rstrip("/")}, key=len, reverse=True)


def redact(text, repo):
    """The one redaction rule set for everything the checker and the renderer print:
    1. the checkout root (as given and as realpath) followed by '/' becomes '' (the root alone becomes '.');
    2. $HOME and the password-database home become '<HOME>';
    3. every other absolute path becomes '<abs>/<basename>'."""
    text = str(text)
    if repo:
        for root in sorted({os.path.abspath(repo).rstrip("/"), os.path.realpath(repo).rstrip("/")}, key=len,
                           reverse=True):
            if root:
                text = text.replace(root + "/", "")
                text = re.sub(re.escape(root) + PATH_TAIL, ".", text)
    for home in home_dirs():
        text = re.sub(re.escape(home) + PATH_TAIL, "<HOME>", text)
    return ABS_PATH.sub(lambda m: "<abs>/" + m.group(0).rstrip("/").rsplit("/", 1)[-1], text)


class Refusal(Exception):
    """A source the renderer will not render; the message names the file and row."""


class Unreadable(Refusal):
    """A source that could not be read at all (an OS or database error): the content is unknown, so a
    checker reports BLIND, never FAIL. Every OSError and sqlite3.Error of collect() raises this class."""


class SinkParser(argparse.ArgumentParser):
    """An ArgumentParser whose usage, help and error text goes through redact() before it is printed:
    argparse prints a usage error before any of the tool's own code runs, so without this the value of a
    mistyped option (an absolute path, for instance) would bypass the sink."""

    def __init__(self, *a, sink=None, **k):
        super().__init__(*a, **k)
        self._sink = sink

    def _print_message(self, message, file=None):
        if not message:
            return
        if self._sink is not None:
            self._sink(message)
        else:
            (file or sys.stderr).write(redact(message, None))


def open_ro(path):
    """Open the item database read-only through a file: URI whose path is percent-encoded, so a path
    holding '#', '?' or '%' names that file (unquoted, sqlite would cut it there and create a stray file)."""
    return sqlite3.connect("file:%s?mode=ro" % urllib.parse.quote(os.path.abspath(path), safe="/"), uri=True)


_SINK_REPO = [None]


def excepthook(etype, value, tb):
    """An uncaught exception of the renderer CLI: the traceback goes through redact(), exit 2."""
    sys.stderr.write(redact("".join(traceback.format_exception(etype, value, tb)), _SINK_REPO[0]).rstrip("\n") + "\n")
    sys.stderr.write("render_register: internal error (%s)\n" % etype.__name__)
    sys.stderr.flush()
    os._exit(2)


def char_ok(c):
    """The one character rule: printable ASCII (0x20..0x7E) or U+00A7. LF is a line end, not cell text."""
    return 0x20 <= ord(c) <= 0x7E or c == SECTION


def begin_marker(name):
    return "<!-- BEGIN GENERATED %s; source: %s; do not edit -->" % (name, RENDERER)


def end_marker(name):
    return "<!-- END GENERATED %s -->" % name


def parse_github_repo(text, form="bare"):
    """The single GitHub parser. form 'bare': exactly github.com/OWNER/REPO. form 'tsv': an
    https://github.com/OWNER/REPO URL, optionally /pull/N, /issues/N or /commit/<sha>, and a '.git'
    suffix on REPO only in this form. Returns (owner, repo) or raises Refusal."""
    pat = GH_BARE if form == "bare" else GH_TSV if form == "tsv" else None
    if pat is None:
        raise Refusal("unknown GitHub form %r" % form)
    m = pat.match(text)
    if m is None:
        raise Refusal("%r is not %s" % (text, "github.com/OWNER/REPO" if form == "bare"
                                        else "an https://github.com/OWNER/REPO URL"))
    owner, repo = m.group(1), m.group(2)
    if form == "tsv" and repo.endswith(".git") and text.endswith(".git"):
        repo = repo[:-4]
    if repo in ("", ".", "..") or repo.endswith(".git") or ".." in repo:
        raise Refusal("%r names the repository %r, which is refused" % (text, repo))
    return owner, repo


def check_cell(where, value):
    for c in value:
        if c in "\t\r\n\\|":
            raise Refusal("%s holds %r, which is refused (one rendering per cell)" % (where, c))
        if not char_ok(c):
            raise Refusal("%s holds U+%04X, outside printable ASCII plus U+00A7" % (where, ord(c)))
    if value != value.strip():
        raise Refusal("%s has leading or trailing spaces" % where)


def read_tsv(repo, rel, columns):
    """Read a strict TSV: line 1 is exactly the header; LF line ends; every line has every column;
    no empty line except the final newline; every cell passes check_cell."""
    path = os.path.join(repo, rel)
    try:
        raw = open(path, "rb").read()
    except OSError as exc:
        raise Unreadable("%s cannot be read (%s)" % (rel, exc.strerror))
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        raise Refusal("%s is not UTF-8" % rel)
    if not text.endswith("\n"):
        raise Refusal("%s does not end with a newline" % rel)
    lines = text[:-1].split("\n")
    if lines[0].split("\t") != columns:
        raise Refusal("%s header is not %s" % (rel, "\\t".join(columns)))
    rows = []
    for n, line in enumerate(lines[1:], start=2):
        if "\r" in line:
            raise Refusal("%s line %d holds a CR" % (rel, n))
        cells = line.split("\t")
        if len(cells) != len(columns):
            raise Refusal("%s line %d has %d cells, the header has %d" % (rel, n, len(cells), len(columns)))
        for col, v in zip(columns, cells):
            check_cell("%s line %d column %s" % (rel, n, col), v)
            if v == "":
                raise Refusal("%s line %d column %s is empty (write '-')" % (rel, n, col))
        rows.append(dict(zip(columns, cells)))
    return rows


def licence_map(repo, sources):
    """Map OWNER/REPO -> licence from the licence sources (two recorded formats)."""
    found = {}
    for src in sources:
        try:
            text = open(os.path.join(repo, src), "rb").read().decode("utf-8", "replace")
        except OSError as exc:
            raise Unreadable("licence source %s cannot be read (%s)" % (src, exc.strerror))
        for raw in text.splitlines():
            cols = raw.split("\t")
            key = lic = None
            if len(cols) >= 5 and re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", cols[0]):
                key, lic = cols[0], cols[4].strip()
                if lic in NO_ASSERTION:
                    first = next((c for c in cols if c.startswith("first_lines=")), "")
                    words = " ".join(first.split())
                    lic = next((spdx for a, b, spdx in LICENCE_TEXT if a in words and b in words), "UNKNOWN")
            else:
                m = re.match(r"^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+) .*\blicense=(\S+)", raw)
                if m:
                    key, lic = m.group(1), m.group(2)
            if key is None:
                continue
            if key in found and found[key] != lic:
                raise Refusal("licence sources disagree on %s: %r vs %r" % (key, found[key], lic))
            found[key] = lic
    return found


def probe_status(repo, rel):
    """Map patch -> status word from a recorded probe output ('<patch> <STATUS> ...' lines)."""
    try:
        text = open(os.path.join(repo, rel), "rb").read().decode("utf-8", "replace")
    except OSError as exc:
        raise Unreadable("probe output %s cannot be read (%s)" % (rel, exc.strerror))
    out = {}
    for line in text.splitlines():
        m = re.match(r"^([a-z0-9]+)\s+(APPLIES|NOT-NEEDED|REFUSE)\b", line)
        if m:
            if m.group(1) in out:
                raise Refusal("probe output %s lists %s twice" % (rel, m.group(1)))
            out[m.group(1)] = m.group(2)
    return out


def fork_pin_rows(repo):
    try:
        raw = open(os.path.join(repo, FORK_TSV), "rb").read()
    except OSError as exc:
        raise Unreadable("%s cannot be read (%s)" % (FORK_TSV, exc.strerror))
    try:
        lines = raw.decode("utf-8").split("\n")
    except UnicodeDecodeError:
        raise Refusal("%s is not UTF-8" % FORK_TSV)
    body = [l for l in lines if l and not l.startswith("#")]
    if not body:
        raise Refusal("%s has no header line" % FORK_TSV)
    return len(body) - 1


def collect(repo, db_path):
    """Read every source the blocks need. Raises Refusal on any unreadable or refused source."""
    data = {"register": REGISTER}
    data["candidates"] = read_tsv(repo, CANDIDATES, COLUMNS[CANDIDATES])
    data["id_mapping"] = read_tsv(repo, ID_MAPPING, COLUMNS[ID_MAPPING])
    data["patches"] = read_tsv(repo, TP05_PATCHES, COLUMNS[TP05_PATCHES])
    sources = read_tsv(repo, SOURCES, COLUMNS[SOURCES])
    for s in sources:
        if s["kind"] not in SOURCE_KINDS:
            raise Refusal("%s kind %r is not one of %s" % (SOURCES, s["kind"], ", ".join(SOURCE_KINDS)))
    for kind in ("patch-probe-a", "patch-probe-b"):
        if sum(1 for s in sources if s["kind"] == kind) != 1:
            raise Refusal("%s needs exactly one %s row" % (SOURCES, kind))
    data["sources"] = sources
    data["licences"] = licence_map(repo, [s["path"] for s in sources if s["kind"] == "licence"])
    probe = {}
    for s in sources:
        if s["kind"].startswith("patch-probe-"):
            probe[s["kind"][-1]] = (s["label"], probe_status(repo, s["path"]))
    data["probes"] = probe
    data["fork_pins"] = fork_pin_rows(repo)
    if not os.path.isfile(db_path):
        raise Unreadable("database not found: %s" % db_path)
    conn = open_ro(db_path)
    try:
        states = {}
        for row in data["candidates"]:
            got = conn.execute("select reproduction_state, reproduction_surface, investigation_state "
                               "from items where atm_id=?", (row["item"],)).fetchall()
            if len(got) != 1:
                raise Refusal("%s %s: item %s has %d database rows (needs 1)"
                              % (CANDIDATES, row["id"], row["item"], len(got)))
            states[row["item"]] = tuple(v or "" for v in got[0])
    except sqlite3.Error as exc:
        raise Unreadable("database unreadable: %s" % exc)
    finally:
        conn.close()
    data["states"] = states
    return data


def cells_line(cells):
    return "| " + " | ".join(cells) + " |\n"


def code_list(value):
    return "; ".join("`%s`" % v.strip() for v in value.split(";"))


def binding_line(tp, register):
    """The one line an item's description holds to bind it to its register row."""
    return "**Register row:** %s in `%s`" % (tp, register)


def render(data):
    """Pure: data (from collect) -> {block name: bytes}. Raises Refusal on any rule a row breaks."""
    rows, seen_ids, seen_items = [], set(), set()
    for row in data["candidates"]:
        where = "%s %s" % (CANDIDATES, row["id"])
        m = TP_ID.match(row["id"])
        if m is None:
            raise Refusal("%s: id is not TP-<two or more digits>" % where)
        if row["id"] in seen_ids or row["item"] in seen_items:
            raise Refusal("%s: id or item repeated" % where)
        seen_ids.add(row["id"])
        seen_items.add(row["item"])
        if ITEM_ID.match(row["item"]) is None:
            raise Refusal("%s: item %r is not an item id" % (where, row["item"]))
        if row["item"] not in data["states"]:
            raise Refusal("%s: item %s is not in the database" % (where, row["item"]))
        if any("security-private" in v for v in row.values()):
            raise Refusal("%s: a security-private row is never written to a public register" % where)
        ups = []
        for u in row["upstreams"].split(";"):
            try:
                ups.append(parse_github_repo(u.strip(), "bare"))
            except Refusal as exc:
                raise Refusal("%s: upstream %s" % (where, exc))
        lics = set()
        for owner, name in ups:
            key = "%s/%s" % (owner, name)
            if key not in data["licences"]:
                raise Refusal("%s: no licence source names %s" % (where, key))
            lics.add(data["licences"][key])
        if len(lics) != 1:
            raise Refusal("%s: the upstreams have different licences %s" % (where, sorted(lics)))
        rows.append((int(m.group(1)), row, ups, lics.pop()))
    rows.sort(key=lambda r: r[0])
    table = [cells_line(REPO_HEADER), "|" + "---|" * len(REPO_HEADER) + "\n"]
    bindings = []
    for _, row, ups, lead in rows:
        r_state, r_surface, i_state = data["states"][row["item"]]
        repro = r_state + (" (surface %s)" % r_surface if r_surface else "")
        lic = lead + ("" if row["licence_note"] == "-" else " " + row["licence_note"])
        table.append(cells_line([row["id"], row["item"], repro, i_state, row["component"],
                                 "; ".join("`github.com/%s/%s`" % u for u in ups), row["finding"],
                                 code_list(row["evidence"]), row["disposition"], lic]))
        bindings.append("- %s: item %s; its description holds the line `` %s ``\n"
                        % (row["id"], row["item"], binding_line(row["id"], data["register"])))
    table.append("\nFork pins: %d (data rows in `%s`).\n" % (data["fork_pins"], FORK_TSV))
    label_a, status_a = data["probes"]["a"]
    label_b, status_b = data["probes"]["b"]
    patches = [cells_line(["Patch", "Hazard", label_a, label_b, PATCH_OUTCOME_HEADER]), "|---|---|---|---|---|\n"]
    seen = set()
    for p in data["patches"]:
        where = "%s %s" % (TP05_PATCHES, p["patch"])
        if p["patch"] in seen:
            raise Refusal("%s: patch repeated" % where)
        seen.add(p["patch"])
        for col, (label, status) in (("status_a", data["probes"]["a"]), ("status_b", data["probes"]["b"])):
            lead = p[col].split(" ", 1)[0]
            if status.get(p["patch"]) != lead:
                raise Refusal("%s: %s status %r != the probe output's %r"
                              % (where, label, lead, status.get(p["patch"])))
        patches.append(cells_line([p["patch"], p["hazard"], p["status_a"], p["status_b"], p["outcome"]]))
    for patch in sorted(set(status_a) | set(status_b)):
        if patch not in seen:
            raise Refusal("%s: probed patch %s has no row" % (TP05_PATCHES, patch))
    mapping = [cells_line(["Old", "New"]), "|---|---|\n"]
    olds = set()
    for r in data["id_mapping"]:
        if ITEM_ID.match(r["old"]) is None or ITEM_ID.match(r["new"]) is None or r["old"] in olds:
            raise Refusal("%s: %s -> %s is not one id mapped to one id" % (ID_MAPPING, r["old"], r["new"]))
        olds.add(r["old"])
        mapping.append(cells_line([r["old"], r["new"]]))
    out = {"register-table": table, "bindings": bindings, "tp05-patches": patches, "id-mapping": mapping}
    return {k: "".join(v).encode("utf-8") for k, v in out.items()}


def splice(doc, blocks):
    """Return the document with every block's content replaced; raise Refusal on bad markers."""
    lines = doc.split("\n")
    out, i = [], 0
    done = []
    while i < len(lines):
        line = lines[i]
        out.append(line)
        name = next((b for b in BLOCKS if line == begin_marker(b)), None)
        if name is None:
            i += 1
            continue
        end = next((j for j in range(i + 1, len(lines)) if lines[j].startswith("<!-- ")), None)
        if end is None or lines[end] != end_marker(name):
            raise Refusal("block %s has no END marker after its BEGIN" % name)
        if name in done:
            raise Refusal("block %s appears twice" % name)
        done.append(name)
        out.extend(blocks[name].decode("utf-8").rstrip("\n").split("\n"))
        out.append(lines[end])
        i = end + 1
    missing = [b for b in BLOCKS if b not in done]
    if missing:
        raise Refusal("blocks without markers: %s" % ", ".join(missing))
    return "\n".join(out)


def main(argv=None):
    ap = SinkParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--repo")
    ap.add_argument("--db", default=DATABASE)
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--print", action="store_true")
    mode.add_argument("--write", action="store_true")
    try:
        args = ap.parse_args(argv)
    except SystemExit as exc:
        return 0 if exc.code == 0 else 64
    repo = args.repo
    if not repo:
        top = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
        if top.returncode != 0:
            sys.stderr.write("not inside a git work tree; pass --repo\n")
            return 64
        repo = top.stdout.strip()
    _SINK_REPO[0] = repo
    db = args.db if os.path.isabs(args.db) else os.path.join(repo, args.db)
    try:
        blocks = render(collect(repo, db))
        if args.print:
            for name in BLOCKS:
                sys.stdout.write(begin_marker(name) + "\n" + blocks[name].decode("utf-8") + end_marker(name) + "\n")
            return 0
        path = os.path.join(repo, REGISTER)
        doc = open(path, "rb").read().decode("utf-8")
        new = splice(doc, blocks)
        if new != doc:
            with open(path, "wb") as fh:
                fh.write(new.encode("utf-8"))
        return 0
    except Refusal as exc:
        sys.stderr.write(redact("REFUSED: %s\n" % exc, repo))
        return 1


if __name__ == "__main__":
    sys.excepthook = excepthook
    sys.exit(main())
