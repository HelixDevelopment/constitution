#!/usr/bin/env python3
"""--prove-failure for the verifier (anchor 11.4.300(E), section 1.1): builds an in-sync mirror over an in-memory GitHub-shaped tracker, asserts the
control verdict is 0, then applies each mutation and asserts the verdict flips to its expected non-zero code. Exit 0 only when the control is green
AND every mutation is caught. Tests THIS tool's logic with a test double (anchor 11.4.289); it is not evidence about any host.

--prove-failure for the verifier: the §1.1 mutation proof of THIS tool's logic.

Purpose:
  Builds an in-sync mirror over an in-memory GitHub-shaped tracker, asserts the control
  verdict is 0, then applies one mutation per case and asserts the verdict flips to its
  expected non-zero code. It exists so "the verifier catches a defect" is a measured
  fact instead of a claim. It tests this package's own logic against a test double and
  is NOT evidence about any real host (anchor 11.4.289).

Usage:
  `python3 -m issue_sync.prove_failure`. No arguments, no options.

Inputs:
  None from the command line. Everything it needs -- the fixed item rows, the throwaway
  DB, the throwaway git-backed `apply` config and the fake transports -- it builds
  itself.

Outputs:
  One `OK  ` / `FAIL` line per case, then `PROVE-FAILURE: PASS|FAIL (N cases)`. Exit 0
  only when the control is green AND every mutation is caught.

Side-effects:
  Creates temporary directories and SQLite files, and initialises a temporary git
  repository for the `apply_decision` fixture. Touches no real repository and no host.

Dependencies:
  `cli`, and the doubles in `tests_support` (`FakeGitHub`, `FakeGitLab`, `mkdb`,
  `cfgfile`, `applycfg`, `PROVEN`).

Cross-references:
  docs/scripts/prove_failure.md
  docs/scripts/tests_support.md
  Constitution.md 1.1, 11.4.289 and 11.4.115.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import io
import json
import re
import sqlite3
import sys

from . import cli
from .tests_support import PROVEN, FakeGitHub, FakeGitLab, applycfg, cfgfile, mkdb

ROWS = [("A-1", "Bug", "Queued", "first", "High", "first description text here ok", "Q", "B", "Issues"),
        ("A-2", "Task", "Completed (→ Fixed.md)", "second", "", "second description text here ok", None, None, "Fixed"),
        ("A-3", "Feature", "Obsolete (→ Fixed.md)", "third", "", "third description text here ok", None, None, "Fixed")]


def _run(db, cfg, f, owner="github.com/o/r", target="github.com/o/r", cmd="verify", extra=()):
    out = io.StringIO()
    rc = cli.run([cmd, "--db", db, "--config", cfg, "--target", target, "--owner-repo", owner, *extra], proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=out)
    return rc


def scenario(mutate, expect, name, results):
    f, db = FakeGitHub(), mkdb(ROWS)
    cfg = applycfg()
    assert _run(db, cfg, f, cmd="apply", extra=["--apply"]) == 0
    mutate(f, db)
    rc = _run(db, cfg, f)
    ok = rc == expect
    results.append((name, expect, rc, ok))


def m_delete(f, db): f.issues.pop(0)
def m_title(f, db): f.issues[0]["title"] += " edited"
def m_close(f, db): f.issues[0]["state"] = "closed"
def m_reopen_closed(f, db): f.issues[1]["state"] = "open"
def m_dup(f, db): f.issues.append(dict(f.issues[0], number=900))
def m_footer(f, db): f.issues[0]["body"] = re.sub(r"<!--.*?-->", "", f.issues[0]["body"])
def m_corrupt_hash(f, db): f.issues[0]["body"] = re.sub(r"sha256: [0-9a-f]{8}", "sha256: 00000000", f.issues[0]["body"])
def m_db_status(f, db):
    c = sqlite3.connect(db)
    c.execute("update items set status = ? where atm_id = ?", ("In progress", "A-1"))
    c.commit()
def m_orphan(f, db):
    c = sqlite3.connect(db)
    c.execute("delete from items where atm_id = ?", ("A-1",))
    c.commit()
def m_canary(f, db):
    c = sqlite3.connect(db)
    c.execute("update items set title = ? where atm_id = ?",
              ("canary ghp_" + "c" * 36 + " here", "A-1"))
    c.commit()
def m_label(f, db): f.issues[0]["labels"] = []
def m_rate(f, db): f.always = 429


def main():
    results = []
    f, db = FakeGitHub(), mkdb(ROWS)
    cfg = applycfg()
    assert _run(db, cfg, f, cmd="apply", extra=["--apply"]) == 0
    results.append(("CONTROL in-sync", 0, _run(db, cfg, f), None))
    results[-1] = results[-1][:3] + (results[-1][2] == 0,)
    for fn, exp, name in [(m_delete, 1, "tracker issue deleted"), (m_title, 1, "title edited"), (m_close, 1, "open item's issue closed"),
                          (m_reopen_closed, 1, "closed item's issue reopened"), (m_dup, 1, "duplicate key"), (m_footer, 1, "hidden footer stripped"),
                          (m_corrupt_hash, 1, "footer hash corrupted"), (m_db_status, 1, "DB status change without sync"), (m_orphan, 1, "keyed issue with no item"),
                          (m_label, 1, "labels stripped"), (m_canary, 2, "redaction canary in title (hard stop, never a pass)")]:
        scenario(fn, exp, name, results)
    # visibility/ownership cases run the REAL apply path against two doubles (GitHub owner, GitLab mirror) with DIFFERENT per-repo visibility;
    # the case passes only when the verdict is the expected rc, NO double saw a write and the report names the expected reason.
    def two_hosts(name, owner, target, gh, gl, reason, proven=PROVEN, cmd="apply", extra=("--apply",), conf=None):
        out = io.StringIO()
        rc = cli.run([cmd, "--db", mkdb(ROWS), "--config", conf or applycfg(), "--target", target, "--owner-repo", owner, *extra], proven_hosts=proven,
                     transport_factory=lambda v, h: gl if h == "gitlab.com" else gh, out=out)
        ok = rc == 2 and gh.writes == 0 and gl.writes == 0 and reason in out.getvalue()
        results.append((name, 2, rc, ok))
    two_hosts("private owner mirrored to PUBLIC tracker (same repo name)", "github.com/o/r", "gitlab.com/o/r", FakeGitHub(private=True), FakeGitLab("public"), "private-to-public")
    two_hosts("owner mirrored to a DIFFERENT repo (both public)", "github.com/o/r", "gitlab.com/o/other", FakeGitHub(private=False), FakeGitLab("public"), "not-owning-repo")
    two_hosts("target visibility undetermined", "github.com/o/r", "gitlab.com/o/r", FakeGitHub(private=False), FakeGitLab(None), "visibility-undetermined")
    two_hosts("private owner to GitLab 'internal' tracker", "github.com/o/r", "gitlab.com/o/r", FakeGitHub(private=True), FakeGitLab("internal"), "visibility-undetermined")
    two_hosts("write verbs unproven (no host listed as proven)", "github.com/o/r", "gitlab.com/o/r", FakeGitHub(private=False), FakeGitLab("public"), "capability-unverified", proven=set())
    two_hosts("apply_decision names no tracked file", "github.com/o/r", "gitlab.com/o/r", FakeGitHub(private=False), FakeGitLab("public"), "apply refused",
              conf=cfgfile("enabled: true\nmode: apply\napply_decision: docs/NOPE.md\n"))
    # a DB without routing data and with several prefixes must route NOTHING (never the whole DB to the owner)
    rowsx = ROWS + [("WSP-1", "Task", "Queued", "priv", "", "private item description here ok", None, None, "Issues")]
    dbx = mkdb(rowsx)
    sqlite3.connect(dbx).execute("DROP TABLE sub_projects").connection.commit()
    fx = FakeGitHub()
    rcx = cli.run(["apply", "--apply", "--db", dbx, "--config", cfg, "--target", "github.com/o/r", "--owner-repo", "github.com/o/r"],
                                     proven_hosts=PROVEN, transport_factory=lambda v, h: fx, out=io.StringIO())
    results.append(("routing data missing, several prefixes", 2, rcx, rcx == 2 and not fx.issues))
    # host answers 429 to everything -> could not determine, not a pass
    class Always429(FakeGitHub):
        def __call__(self, m, u, h, b) -> "tuple[int, dict, object]":
            return 429, {}, None
    results.append(("host 429 for every call", 2, _run(db, cfg, Always429()), None))
    results[-1] = results[-1][:3] + (results[-1][2] == 2,)
    # no token: unauthenticated private repo answers 404 -> repo-absent -> never a pass
    class NoAuth(FakeGitHub):
        def __call__(self, m, u, h, b): return 404, {}, None
    results.append(("token unset (repo invisible)", 2, _run(db, cfg, NoAuth()), None))
    results[-1] = results[-1][:3] + (results[-1][2] == 2,)
    # a private-prefix item must never be written to the public owner's tracker (routing by sub_projects)
    rows3 = ROWS + [("WSP-1", "Task", "Queued", "priv", "", "private item description here ok", None, None, "Issues")]
    subs = [("WSP", "workshop", "owned", "operator", "git@github.com:o/workshop.git", "", "x")]
    f3, db3 = FakeGitHub(), mkdb(rows3, subs)
    _run(db3, cfg, f3, cmd="apply", extra=["--apply"])
    leaked = any("WSP-1" in i["title"] for i in f3.issues)
    results.append(("private-prefix item routed to public tracker", 0, 1 if leaked else 0, not leaked))
    # the DB description and body are NEVER mirrored: a marker planted in both must not reach the tracker (catches a mutant that sends them)
    rowsd = [("D-1", "Bug", "Queued", "marker title", "", "DESCRIPTION-MARKER-XYZ text", "Q", "BODY-MARKER-XYZ text", "Issues")]
    fd = FakeGitHub()
    rcd = _run(mkdb(rowsd), cfg, fd, cmd="apply", extra=["--apply"])
    sent = json.dumps(fd.issues)
    results.append(("DB description/body never sent (generated summary only)", 0, rcd, rcd == 0 and len(fd.issues) == 1 and "MARKER-XYZ" not in sent))
    bad = 0
    for name, exp, rc, ok in results:
        print(f"{'OK  ' if ok else 'FAIL'} {name:<55} expected rc {exp} got rc {rc}")
        bad += 0 if ok else 1
    print(f"PROVE-FAILURE: {'PASS' if not bad else 'FAIL'} ({len(results)} cases)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
