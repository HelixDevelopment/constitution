#!/usr/bin/env python3
"""test_render_register.py -- hermetic test of scripts/upstream_forks/render_register.py

Purpose
  Proves render() against oracles that share no code with it:
    golden   small fixture TSVs whose expected Markdown is typed by hand in this file (SPECIFIED);
    parse    the rendered register table is parsed by markdown-it-py (a third-party parser that does
             not import the renderer) and its cell text must give back the source values (INVARIANT);
    real     render() of this repository's data, parsed by markdown-it-py, equals the cell text of the
             round-5 register table read from git (`git show 4b9cd97f:<register>`), cell by cell, once
             backticks are removed by the parser (the T1 extraction round trip). Skipped, with a reason
             printed, when that commit is not in the object store.
  plus one case per refusal rule (tab, CR, LF, backslash, '|', a non-allowed character, an unknown item,
  a bad upstream, a security-private row, a licence disagreement, a probe-status mismatch, a repeated id,
  a non-numeric id) and the --write splice (bytes outside the blocks kept; bad markers refused).
Usage
  python3 scripts/upstream_forks/tests/test_render_register.py
  RENDERER_UNDER_TEST=<path> overrides the module under test (used by the mutation tool).
Outputs
  one ok/FAIL line per case, then "SUMMARY: N passed, M failed".
Exit
  0 every case passed; 1 at least one failed; 2 setup failed (module or markdown-it-py missing).
Side-effects
  creates and removes a scratch directory under ${TMPDIR:-/tmp}; no network.
Dependencies
  python3, markdown-it-py (oracle only), git (real case only)
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import importlib.util
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MODULE = os.environ.get("RENDERER_UNDER_TEST", os.path.join(HERE, "..", "render_register.py"))
try:
    spec = importlib.util.spec_from_file_location("render_register_under_test", MODULE)
    rr = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(rr)
except (OSError, ImportError, SyntaxError, AttributeError) as exc:
    print("setup: cannot load the renderer %s: %s" % (MODULE, exc.__class__.__name__))
    print("SUMMARY: 0 passed, 1 failed")
    sys.exit(2)
try:
    from markdown_it import MarkdownIt
except ImportError:
    print("setup: markdown-it-py is not importable (the parse oracle needs it)")
    sys.exit(2)

PASS, FAIL = [0], [0]


def case(name, ok, detail=""):
    if ok:
        PASS[0] += 1
        print("ok      %s" % name)
    else:
        FAIL[0] += 1
        print("FAIL    %s%s" % (name, (": " + detail) if detail else ""))


def table_cells(markdown):
    """Oracle: parse with markdown-it-py; return the text of every body cell, row by row."""
    tokens = MarkdownIt("commonmark").enable("table").parse(markdown)
    rows, cur, in_body, in_cell = [], None, False, False
    for t in tokens:
        if t.type == "tbody_open":
            in_body = True
        elif t.type == "tbody_close":
            in_body = False
        elif in_body and t.type == "tr_open":
            cur = []
        elif in_body and t.type == "tr_close":
            rows.append(cur)
        elif in_body and t.type == "inline" and cur is not None:
            cur.append("".join(c.content for c in (t.children or [])
                               if c.type in ("text", "code_inline", "softbreak")))
    return rows


TSV = {
    "candidates": "id\titem\tcomponent\tupstreams\tfinding\tevidence\tdisposition\tlicence_note\n"
                  "TP-10\tFX-3\tcomp ten\tgithub.com/acme/two\tten finding\tdocs/qa/a.txt\tnone\t(API reports NOASSERTION)\n"
                  "TP-02\tFX-1\tcomp two\tgithub.com/acme/one\ttwo `code` finding\tdocs/qa/a.txt; docs/qa/b.txt:1-2\tkeep\t-\n",
    "id_mapping": "old\tnew\nFX-90\tFX-1\nFX-91\tFX-3\n",
    "tp05": "patch\thazard\tstatus_a\tstatus_b\toutcome\n"
            "p1\thazard one\tAPPLIES\tREFUSE (shape changed)\tre-derive\n",
    "sources": "kind\tlabel\tpath\nlicence\t-\tdocs/qa/lic.tsv\n"
               "patch-probe-a\t1.0\tdocs/qa/probe_a.txt\npatch-probe-b\t2.0\tdocs/qa/probe_b.txt\n",
    "lic": "2026-12-07\nacme/one\tmeta=false\tfalse\tmain\tMIT\tlicense_file=LICENSE\tx\tMIT\tfirst_lines=MIT License\n"
           "acme/two\tmeta=false\tfalse\tmain\tNOASSERTION\tlicense_file=LICENSE\ty\tNOASSERTION\t"
           "first_lines=  Apache License  Version 2.0, January 2004\n",
    "probe_a": "package_version=1.0\np1        APPLIES     anchors=1\n",
    "probe_b": "package_version=2.0\np1        REFUSE      changed\n",
    "forks": "# comment\nh1\th2\nrow1\tx\n",
}

# Hand-typed expected output (the SPECIFIED oracle). Do not generate these strings.
GOLDEN_TABLE = (
    "| ID | Item | Reproduction | Investigation | Component | Upstream | Finding | Evidence | Disposition | Licence |\n"
    "|---|---|---|---|---|---|---|---|---|---|\n"
    "| TP-02 | FX-1 | reproduced-live (surface host-only) | root-cause-unconfirmed | comp two | "
    "`github.com/acme/one` | two `code` finding | `docs/qa/a.txt`; `docs/qa/b.txt:1-2` | keep | MIT |\n"
    "| TP-10 | FX-3 | UNSET | UNSET | comp ten | `github.com/acme/two` | ten finding | `docs/qa/a.txt` | "
    "none | Apache-2.0 (API reports NOASSERTION) |\n"
    "\n"
    "Fork pins: 1 (data rows in `docs/dependencies/upstream_forks.tsv`).\n")
GOLDEN_BINDINGS = (
    "- TP-02: item FX-1; its description holds the line `` **Register row:** TP-02 in "
    "`docs/third_party/upstream_fork_register.md` ``\n"
    "- TP-10: item FX-3; its description holds the line `` **Register row:** TP-10 in "
    "`docs/third_party/upstream_fork_register.md` ``\n")
GOLDEN_PATCHES = (
    "| Patch | Hazard | 1.0 | 2.0 | §11.4.305(A)(2) outcome |\n"
    "|---|---|---|---|---|\n"
    "| p1 | hazard one | APPLIES | REFUSE (shape changed) | re-derive |\n")
GOLDEN_MAPPING = "| Old | New |\n|---|---|\n| FX-90 | FX-1 |\n| FX-91 | FX-3 |\n"


def make_fixture(root, edits=None):
    files = {
        "docs/third_party/candidates.tsv": TSV["candidates"],
        "docs/third_party/id_mapping.tsv": TSV["id_mapping"],
        "docs/third_party/codegraph_patches.tsv": TSV["tp05"],
        "docs/third_party/sources.tsv": TSV["sources"],
        "docs/third_party/external_names.tsv": "name\tkind\tupstream\n",
        "docs/qa/lic.tsv": TSV["lic"],
        "docs/qa/probe_a.txt": TSV["probe_a"],
        "docs/qa/probe_b.txt": TSV["probe_b"],
        "docs/dependencies/upstream_forks.tsv": TSV["forks"],
    }
    for k, v in (edits or {}).items():
        files[k] = v
    for rel, text in files.items():
        p = os.path.join(root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as fh:
            fh.write(text.encode("utf-8"))
    db = os.path.join(root, "docs", "workable_items.db")
    c = sqlite3.connect(db)
    c.execute("create table items (atm_id text, reproduction_state text, reproduction_surface text, "
              "investigation_state text, description text)")
    c.executemany("insert into items values (?,?,?,?,?)", [
        ("FX-1", "reproduced-live", "host-only", "root-cause-unconfirmed", "d"),
        ("FX-3", "UNSET", None, "UNSET", "d"),
        ("FX-4", "UNSET", None, "UNSET", "d")])
    c.commit()
    c.close()
    return db


def refused(root, edits):
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(root)
    db = make_fixture(root, edits)
    try:
        rr.render(rr.collect(root, db))
    except rr.Refusal as exc:
        return True, str(exc)
    return False, "rendered without refusal"


def main():
    tmp = tempfile.mkdtemp(prefix="tp_render_test_", dir=os.environ.get("TMPDIR") or "/tmp")
    try:
        g = os.path.join(tmp, "golden")
        os.makedirs(g)
        db = make_fixture(g)
        blocks = rr.render(rr.collect(g, db))
        case("golden register-table bytes", blocks["register-table"] == GOLDEN_TABLE.encode(),
             repr(blocks["register-table"][:400]))
        case("golden bindings bytes", blocks["bindings"] == GOLDEN_BINDINGS.encode(), repr(blocks["bindings"]))
        case("golden tp05-patches bytes", blocks["tp05-patches"] == GOLDEN_PATCHES.encode(),
             repr(blocks["tp05-patches"]))
        case("golden id-mapping bytes", blocks["id-mapping"] == GOLDEN_MAPPING.encode(), repr(blocks["id-mapping"]))
        cells = table_cells(blocks["register-table"].decode())
        case("parse oracle: two rows, numeric order TP-02 before TP-10",
             [r[0] for r in cells] == ["TP-02", "TP-10"], repr(cells))
        case("parse oracle: Evidence cell text equals the TSV value",
             len(cells) == 2 and cells[0][7] == "docs/qa/a.txt; docs/qa/b.txt:1-2", repr(cells[:1]))
        case("parse oracle: Finding cell text keeps the code span text",
             len(cells) == 2 and cells[0][6] == "two code finding", repr(cells[:1]))
        case("render is pure: a second call gives the same bytes", rr.render(rr.collect(g, db)) == blocks)

        cand_head = "id\titem\tcomponent\tupstreams\tfinding\tevidence\tdisposition\tlicence_note\n"

        def row(**kw):
            base = dict(id="TP-02", item="FX-1", component="c", upstreams="github.com/acme/one", finding="f",
                        evidence="docs/qa/a.txt", disposition="d", licence_note="-")
            base.update(kw)
            return cand_head + "\t".join(base[k] for k in rr.COLUMNS[rr.CANDIDATES]) + "\n"

        m = os.path.join(tmp, "m")
        for name, edits, needle in [
            ("refuse a tab inside a cell (extra column)", {"docs/third_party/candidates.tsv": row(finding="a\tb")}, "cells"),
            ("refuse a CR inside a cell", {"docs/third_party/candidates.tsv": row(finding="a\rb")}, "CR"),
            ("refuse a backslash", {"docs/third_party/candidates.tsv": row(finding="a\\b")}, "refused"),
            ("refuse a pipe", {"docs/third_party/candidates.tsv": row(finding="a|b")}, "refused"),
            ("refuse U+2011 (non-breaking hyphen)", {"docs/third_party/candidates.tsv": row(finding="a‑b")}, "U+2011"),
            ("refuse U+00A0", {"docs/third_party/candidates.tsv": row(finding="a b")}, "U+00A0"),
            ("refuse a Cyrillic letter", {"docs/third_party/candidates.tsv": row(finding="ТP")}, "U+0422"),
            ("refuse U+2192 (the arrow D4 rewrites)", {"docs/third_party/candidates.tsv": row(finding="a→b")}, "U+2192"),
            ("refuse an empty cell", {"docs/third_party/candidates.tsv": row(disposition="")}, "empty"),
            ("refuse a leading space", {"docs/third_party/candidates.tsv": row(finding=" f")}, "spaces"),
            ("refuse an item not in the database", {"docs/third_party/candidates.tsv": row(item="FX-9")}, "rows"),
            ("refuse a bad upstream host", {"docs/third_party/candidates.tsv": row(upstreams="evil-github.com/a/b")}, "upstream"),
            ("refuse an upstream named ..", {"docs/third_party/candidates.tsv": row(upstreams="github.com/acme/..")}, "upstream"),
            ("refuse a security-private row", {"docs/third_party/candidates.tsv": row(disposition="security-private")}, "security-private"),
            ("refuse an upstream with no licence source", {"docs/third_party/candidates.tsv": row(upstreams="github.com/acme/three")}, "licence"),
            ("refuse upstreams with different licences",
             {"docs/third_party/candidates.tsv": row(upstreams="github.com/acme/one; github.com/acme/two")}, "different"),
            ("refuse a non-numeric TP id", {"docs/third_party/candidates.tsv": row(id="TP-1O")}, "TP-"),
            ("refuse a one-digit TP id", {"docs/third_party/candidates.tsv": row(id="TP-1")}, "TP-"),
            ("refuse a repeated TP id", {"docs/third_party/candidates.tsv": row() + row(item="FX-3").split("\n", 1)[1]}, "repeated"),
            ("refuse a probe-status mismatch",
             {"docs/third_party/codegraph_patches.tsv": "patch\thazard\tstatus_a\tstatus_b\toutcome\np1\th\tAPPLIES\tAPPLIES\to\n"}, "probe"),
            ("refuse a probed patch with no row",
             {"docs/third_party/codegraph_patches.tsv": "patch\thazard\tstatus_a\tstatus_b\toutcome\n"}, "no row"),
            ("refuse a wrong header", {"docs/third_party/id_mapping.tsv": "old\tnu\n"}, "header"),
            ("refuse a missing final newline", {"docs/third_party/id_mapping.tsv": "old\tnew\nFX-90\tFX-1"}, "newline"),
            ("refuse an unknown source kind", {"docs/third_party/sources.tsv": TSV["sources"] + "zz\t-\tdocs/qa/lic.tsv\n"}, "kind"),
            # review round 1 (F11): MR5 and MR6
            ("refuse an old id mapped twice (kills MR5)",
             {"docs/third_party/id_mapping.tsv": "old\tnew\nFX-90\tFX-1\nFX-90\tFX-3\n"}, "one id mapped to one id"),
            ("refuse a cell that holds security-private with more text (kills MR6)",
             {"docs/third_party/candidates.tsv": row(disposition="security-private (embargo)")}, "security-private"),
        ]:
            got, why = refused(m, edits)
            case(name, got and needle in why, why)

        doc = ("# T\n\nkeep this\n" + "".join(
            "%s\nstale\n%s\nbetween %s\n" % (rr.begin_marker(b), rr.end_marker(b), b) for b in rr.BLOCKS))
        spliced = rr.splice(doc, blocks)
        case("splice keeps every byte outside the blocks",
             spliced.startswith("# T\n\nkeep this\n") and "between id-mapping" in spliced and "stale" not in spliced)
        case("splice puts the block bytes between the markers",
             rr.begin_marker("bindings") + "\n" + blocks["bindings"].decode() + rr.end_marker("bindings") in spliced)
        for name, bad in [("splice refuses a missing END", doc.replace(rr.end_marker("bindings"), "x")),
                          ("splice refuses a duplicate block", doc + rr.begin_marker("bindings") + "\n"
                           + rr.end_marker("bindings") + "\n"),
                          ("splice refuses a missing block", doc.replace(rr.begin_marker("id-mapping"), "y"))]:
            try:
                rr.splice(bad, blocks)
                case(name, False, "accepted")
            except rr.Refusal:
                case(name, True)

        for text, form, want in [
            ("github.com/acme/one", "bare", ("acme", "one")),
            ("https://github.com/acme/one.git", "tsv", ("acme", "one")),
            ("https://github.com/acme/one/pull/7", "tsv", ("acme", "one")),
            ("github.com/acme/.", "bare", None), ("github.com/acme/..", "bare", None),
            ("github.com//one", "bare", None), ("evil-github.com/a/b", "bare", None),
            ("github.com.evil/a/b", "bare", None), ("github.com/a/b/c", "bare", None),
            ("github.com/a/b.git", "bare", None), ("https://github.com/a/..", "tsv", None),
            ("https://github.com/a/b.git/pull/1", "tsv", None), ("github.com/-a/b", "bare", None),
            ("https://evil-github.com/a/b", "tsv", None), ("http://github.com/a/b", "tsv", None)]:
            try:
                got = rr.parse_github_repo(text, form)
            except rr.Refusal:
                got = None
            case("github parser %s %r -> %r" % (form, text, want), got == want, repr(got))

        cli_cases(tmp)
        real_case()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print("SUMMARY: %d passed, %d failed" % (PASS[0], FAIL[0]))
    return 0 if FAIL[0] == 0 else 1


ACCT = "zzacct9q"  # fabricated account segment; never a real name


def cli_cases(tmp):
    """Review round 1 (F6, F7): the renderer's argparse errors and uncaught exceptions go through redact(),
    and a database path holding URI-special characters is opened as that file."""
    # The root must be under neither $HOME nor the password-database home (the renderer redacts both to
    # "<HOME>", see below), whatever TMPDIR is: put it under the first writable root outside every home.
    import pwd
    homes = set()
    for h in (os.environ.get("HOME"), pwd.getpwuid(os.getuid()).pw_dir):
        if h:
            homes.update({h, os.path.realpath(h)})
    base = None
    for cand in ("/dev/shm", "/var/tmp", "/tmp"):
        real = os.path.realpath(cand)
        if os.path.isdir(real) and os.access(real, os.W_OK) and not any(
                real == h or real.startswith(h.rstrip("/") + "/") for h in homes):
            base = tempfile.mkdtemp(prefix="tp_render_cli_", dir=real)
            break
    if base is None:
        case("cli: a scratch root outside every home directory exists", False, "none of /dev/shm, /var/tmp, /tmp")
        return
    try:
        _cli_cases(base)
    finally:
        shutil.rmtree(base, ignore_errors=True)


def _cli_cases(tmp):
    root = os.path.join(tmp, ACCT, "cli")
    os.makedirs(root)
    db = make_fixture(root)
    env = {k: v for k, v in os.environ.items() if not k.startswith("TP_")}
    # The scratch root must not lie under the HOME the renderer redacts: the full-suite runner puts TMPDIR under
    # HOME, and redaction rule 2 then leaves the path tail (with ACCT) after "<HOME>" by design. A HOME that is
    # not an ancestor of the root keeps this case about rule 3 (any other absolute path), which it tests.
    env["HOME"] = "/nonexistent-home-for-cli-case"

    def run(*args):
        r = subprocess.run([sys.executable, "-I", MODULE] + list(args), capture_output=True, text=True, env=env)
        return r.returncode, r.stdout + r.stderr
    rc, out = run("--zz=%s/q" % root, "--print")
    case("cli: unknown option carrying an absolute path exits 64 and is redacted", rc == 64 and ACCT not in out,
         "exit %d: %s" % (rc, out[-300:].replace(ACCT, "<acct>")))
    rc, out = run("--repo", root, "--db", db, "--write")  # the fixture has no register document
    case("cli: --write with the register missing exits 2 through the sink",
         rc == 2 and ACCT not in out and "internal error" in out,
         "exit %d: %s" % (rc, out[-300:].replace(ACCT, "<acct>")))
    rc, out = run("--repo", root, "--db", db, "--print")  # control: the same tree renders
    case("cli: control, --print on the same tree exits 0", rc == 0, "exit %d: %s" % (rc, out[-200:].replace(ACCT, "<acct>")))
    for ch, label in (("#", "hash"), ("?", "question mark"), ("%41", "percent")):
        sub = os.path.join(root, "h%s1" % ch)
        os.makedirs(sub)
        shutil.copy2(db, os.path.join(sub, "workable_items.db"))
        before = set(os.listdir(root))
        try:
            blocks = rr.render(rr.collect(root, os.path.join(sub, "workable_items.db")))
            ok, why = blocks["register-table"] == GOLDEN_TABLE.encode(), "rendered other bytes"
        except Exception as exc:  # any failure to open the copy is the defect
            ok, why = False, "%s: %s" % (type(exc).__name__, exc)
        stray = sorted(set(os.listdir(root)) - before)
        case("collect: --db path with a %s opens that file (no stray file)" % label, ok and not stray,
             "%s; stray %r" % (why, stray))


def real_case():
    old = subprocess.run(["git", "-C", REPO, "show", "4b9cd97f:" + rr.REGISTER], capture_output=True)
    if old.returncode != 0:
        print("skip    real round trip: commit 4b9cd97f is not in the object store")
        return
    # Re-mint of the two line ranges that moved when docs/jev/troubleshooting.md gained one line: map
    # exactly these two old tokens to the new ones (a wrong range still fails the comparison).
    old_text = old.stdout.decode("utf-8")
    for was, now in (("docs/jev/troubleshooting.md:198-213", "docs/jev/troubleshooting.md:199-214"),
                     ("docs/jev/troubleshooting.md:151-180", "docs/jev/troubleshooting.md:152-181")):
        old_text = old_text.replace(was, now)
    old_rows = table_cells(old_text)
    old_rows = [r for r in old_rows if r and r[0].startswith("TP-")]
    try:
        new = rr.render(rr.collect(REPO, os.path.join(REPO, rr.DATABASE)))
    except rr.Refusal as exc:
        case("real round trip: render the repository data", False, str(exc))
        return
    new_rows = table_cells(new["register-table"].decode("utf-8"))
    case("real round trip: 9 rows rendered", len(new_rows) == 9 and len(old_rows) == 9,
         "%d vs %d" % (len(new_rows), len(old_rows)))
    # T15 rewrote six cells to the closed citation grammar (owner/repo words, a '/' word, a bare URL
    # assignment, an npm name); review round 2 of the structural vehicle rewrote two more for the
    # allow-list word grammar (TP-01: two bare host names became code-span URLs; TP-02: the duplicate-login
    # identity is quoted in the source form of index.ts:2432). Every other cell must still read as in round 5.
    rewritten = {("TP-01", 6), ("TP-02", 6), ("TP-03", 4), ("TP-04", 6), ("TP-05", 6), ("TP-06", 6),
                 ("TP-07", 4), ("TP-09", 6)}
    diffs = {}
    for a, b in zip(old_rows, new_rows):
        for i, (x, y) in enumerate(zip(a, b)):
            if " ".join(x.split()) != " ".join(y.split()):
                diffs[(a[0], i)] = "%s col %d: %r != %r" % (a[0], i, x[:60], y[:60])
    case("real round trip: round-5 cell text == rendered text, except the eight recorded rewrites",
         set(diffs) == rewritten, "; ".join(diffs[k] for k in sorted(set(diffs) ^ rewritten) if k in diffs)
         or "missing rewrites: %s" % sorted(rewritten - set(diffs)))


if __name__ == "__main__":
    sys.exit(main())
