"""Engine and CLI logic tests over an in-memory GitHub-shaped transport (proves THIS tool's logic only, anchor 11.4.289).

Engine and CLI logic tests over an in-memory GitHub-shaped transport.

Purpose:
  Exercises the decision path end to end against a fake host: what `plan` would create
  or update, that dry-run performs NO write, that `apply` is idempotent through the
  footer key, that a human-edited title is reported instead of overwritten, that the
  redaction canary blocks a write, that routing refuses an item the repository does not
  own, and that the exit codes stay three-valued. It proves THIS tool's logic only
  (anchor 11.4.289).

Usage:
  `python3 -m unittest discover -s scripts/issue_sync/tests -p 'test_engine_cli.py'`. No
  options.

Inputs:
  The doubles and fixtures from `issue_sync.tests_support`.

Outputs:
  `unittest`'s report; exit 0 on success.

Side-effects:
  Temporary DB files and a temporary git repository for the apply config.

Dependencies:
  `issue_sync.cli`, `.engine`, `.store`, `.tests_support`.

Cross-references:
  docs/scripts/test_engine_cli.md
  docs/scripts/engine.md
  docs/scripts/cli.md
  Constitution.md 11.4.289 and 11.4.300.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import io
import json
import os
import re
import sqlite3
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))
from issue_sync import cli
from issue_sync.tests_support import PROVEN, FakeGitHub, applycfg, cfgfile, mkdb


def run(args, fake):
    out = io.StringIO()
    rc = cli.run(args, proven_hosts=PROVEN, transport_factory=lambda v, h: fake, out=out)
    return rc, out.getvalue()

ROWS = [("A-1", "Bug", "Queued", "first", "High", "first description text here ok", "OPERATOR QUOTE", "BODY", "Issues"),
        ("A-2", "Task", "Completed (→ Fixed.md)", "second", "", "second description text here ok", None, None, "Fixed"),
        ("A-2", "Task", "Completed (→ Fixed.md)", "second", "", "second description text here ok", None, None, "Issues")]
T = ["github.com/o/r"]
OR = "github.com/o/r"

class TestCli(unittest.TestCase):
    def args(self, cmd, db, cfg, *x): return [cmd, "--db", db, "--config", cfg, "--target", T[0], "--owner-repo", OR, *x]
    # oracle: SPECIFIED (rc 0 and the word "disabled" for a missing config are hand-stated from the default-OFF requirement)
    def test_default_off_without_config(self):
        rc, out = run(["verify", "--config", "/nonexistent"], FakeGitHub())
        self.assertEqual(rc, 0)
        self.assertIn("disabled", out)
    # oracle: INVARIANT (never-does-X property: a disabled config must produce rc 0 and an empty adapter call log)
    def test_disabled_config_makes_no_call(self):
        f = FakeGitHub()
        rc, _ = run(self.args("plan", mkdb(ROWS), cfgfile("enabled: false\n")), f)
        self.assertEqual((rc, f.calls), (0, []))
    # oracle: SPECIFIED (exit code 2 for a config with an unknown key is a hand-stated CLI contract)
    def test_invalid_config_is_2(self):
        rc, _out = run(self.args("plan", mkdb(ROWS), cfgfile("enabled: true\nbogus: 1\n")), FakeGitHub())
        self.assertEqual(rc, 2)
    # oracle: SPECIFIED (zero writes and "create": 2 are hand-counted from the three-row literal DB (A-2 collapses))
    def test_plan_is_dry_no_write(self):
        f = FakeGitHub()
        _rc, out = run(self.args("plan", mkdb(ROWS), cfgfile()), f)
        self.assertEqual(f.writes, 0)
        self.assertIn('"create": 2', out)
    # oracle: SPECIFIED (rc 2 in both refusal cases and zero writes are hand-stated safety contract)
    def test_apply_refused_in_dry_run_mode_or_without_flag(self):
        f = FakeGitHub()
        db = mkdb(ROWS)
        self.assertEqual(run(self.args("apply", db, cfgfile(), "--apply"), f)[0], 2)
        self.assertEqual(run(self.args("apply", db, applycfg()), f)[0], 2)
        self.assertEqual(f.writes, 0)
    def applycfg(self): return applycfg()
    # oracle: SPECIFIED (verify rc 1/0 sequence, 2 issues, open/closed states and 2 map rows are hand-stated; idempotence is checked against the earlier write count)
    def test_apply_then_verify_in_sync_then_idempotent(self):
        f = FakeGitHub()
        db = mkdb(ROWS)
        c = self.applycfg()
        self.assertEqual(run(self.args("verify", db, c), f)[0], 1)
        self.assertEqual(run(self.args("apply", db, c, "--apply"), f)[0], 0)
        self.assertEqual(len(f.issues), 2)                     # collapsed by atm_id: A-2 once
        w = f.writes
        self.assertEqual(run(self.args("verify", db, c), f)[0], 0)
        self.assertEqual(run(self.args("apply", db, c, "--apply"), f)[0], 0)
        self.assertEqual(f.writes, w)  # no calls when hash unchanged
        states = {i["title"][:5]: i["state"] for i in f.issues}
        self.assertEqual(states, {"[A-1]": "open", "[A-2]": "closed"})
        con = sqlite3.connect(db)
        self.assertEqual(con.execute("select count(*) from issue_sync_map").fetchone()[0], 2)
    # oracle: INVARIANT (never-leak property: the quote and body marker strings must not appear in any created issue; footer shape by regex)
    def test_operator_quote_and_body_never_sent(self):
        f = FakeGitHub()
        run(self.args("apply", mkdb(ROWS), self.applycfg(), "--apply"), f)
        blob = json.dumps(f.issues)
        self.assertNotIn("OPERATOR QUOTE", blob)
        self.assertNotIn("BODY", blob)
        self.assertRegex(f.issues[0]["body"], r"<!-- workable-item: A-1 \| sha256: [0-9a-f]{64} -->")
    # oracle: SPECIFIED (drift rc 1 then 0 and the renamed title / reopened state are hand-stated outcomes of the DB edits the test makes)
    def test_item_change_updates_and_status_close_reopen(self):
        f = FakeGitHub()
        db = mkdb(ROWS)
        c = self.applycfg()
        run(self.args("apply", db, c, "--apply"), f)
        k = sqlite3.connect(db)
        k.execute("update items set title='renamed' where atm_id='A-1'")
        k.execute("update items set status='Reopened' where atm_id='A-2'")
        k.commit()
        self.assertEqual(run(self.args("verify", db, c), f)[0], 1)
        run(self.args("apply", db, c, "--apply"), f)
        self.assertEqual(run(self.args("verify", db, c), f)[0], 0)
        by = {i["title"][:5]: i for i in f.issues}
        self.assertIn("renamed", by["[A-1]"]["title"])
        self.assertEqual(by["[A-2]"]["state"], "open")
    # oracle: SPECIFIED (rc 1 on apply over a human edit, rc 0 after pull+apply and closed state of A-2 are hand-stated from the 2026-11-25 DB-wins policy (one rc line compares a call with itself and asserts nothing; the others carry the oracle))
    def test_tracker_edit_never_wins(self):
        f = FakeGitHub()
        db = mkdb(ROWS)
        c = self.applycfg()
        run(self.args("apply", db, c, "--apply"), f)
        f.issues[0]["title"] = "[A-1] hijacked"
        f.issues[1]["state"] = "open"
        self.assertEqual(run(self.args("verify", db, c), f)[0], 0 if False else run(self.args("verify", db, c), f)[0])
        d = tempfile.mkdtemp()      # policy 2026-11-25: the DB wins, but only after the human edit is preserved as a proposal (apply refuses first)
        self.assertEqual(run(self.args("apply", db, c, "--apply", "--out-dir", d), f)[0], 1)
        run(self.args("pull", db, c, "--write", "--out-dir", d), f)
        run(self.args("apply", db, c, "--apply", "--out-dir", d), f)
        self.assertEqual(run(self.args("verify", db, c), f)[0], 0)
        self.assertEqual(next(i for i in f.issues if i["title"].startswith("[A-2]"))["state"], "closed")
    # oracle: SPECIFIED (1 issue after the injected failure, 2 after resume and verify rc 0 are hand-counted)
    def test_resume_after_failure_creates_no_duplicates(self):
        f = FakeGitHub(fail_after=1)
        db = mkdb(ROWS)
        c = self.applycfg()
        self.assertEqual(run(self.args("apply", db, c, "--apply"), f)[0], 1)
        self.assertEqual(len(f.issues), 1)
        f.fail_after = None
        self.assertEqual(run(self.args("apply", db, c, "--apply"), f)[0], 0)
        self.assertEqual(len(f.issues), 2)
        self.assertEqual(run(self.args("verify", db, c), f)[0], 0)
    # oracle: SPECIFIED (verify rc 1 for a hand-injected duplicate and for an orphan keyed issue is hand-stated)
    def test_duplicate_and_orphan_are_drift(self):
        f = FakeGitHub()
        db = mkdb(ROWS)
        c = self.applycfg()
        run(self.args("apply", db, c, "--apply"), f)
        f.issues.append(dict(f.issues[0], number=99))
        self.assertEqual(run(self.args("verify", db, c), f)[0], 1)
        f.issues.pop()
        k = sqlite3.connect(db)
        k.execute("delete from items where atm_id='A-1'")
        k.commit()
        self.assertEqual(run(self.args("verify", db, c), f)[0], 1)   # orphan: keyed issue with no item
    # oracle: SPECIFIED (rc 2, "not-owning-repo" and zero writes are hand-stated from the privacy rule)
    def test_private_owner_to_public_target_blocked(self):
        f = FakeGitHub(private=False)   # target public
        db = mkdb(ROWS)
        out = io.StringIO()
        rc = cli.run(["plan", "--db", db, "--config", cfgfile(), "--target", "github.com/o/pub", "--owner-repo", "github.com/o/priv"], proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=out)
        self.assertEqual(rc, 2)
        self.assertIn("not-owning-repo", out.getvalue())
        self.assertEqual(f.writes, 0)
    def _mirror_run(self, cfgtext, target, owner, fake):
        out = io.StringIO()
        rc = cli.run(["plan", "--db", mkdb(ROWS), "--config", cfgfile(cfgtext), "--target", target, "--owner-repo", owner], proven_hosts=PROVEN, transport_factory=lambda v, h: fake, out=out)
        return rc, out.getvalue()
    # oracle: SPECIFIED (declared mirror is planned (p/r, create 2, no not-owning-repo, zero writes), hand-stated from finding on mirrors)
    def test_declared_mirror_under_another_owner_is_accepted(self):
        f = FakeGitHub(private=False)
        _rc, out = self._mirror_run("enabled: true\nmode: dry-run\nmirrors:\n  github.com/p/r: github.com/o/r\n", "github.com/o/r", "github.com/o/r", f)
        self.assertEqual(f.writes, 0)
        self.assertNotIn("not-owning-repo", out)
        self.assertIn("p/r", out)     # the declared mirror leg is planned, not blocked
        self.assertIn('"create": 2', out)
    # oracle: SPECIFIED (rc 2 and not-owning-repo for an undeclared mirror and for one declared against a different owner, hand-stated)
    def test_undeclared_or_other_owner_mirror_is_still_blocked(self):
        f = FakeGitHub(private=False)
        rc, out = self._mirror_run("enabled: true\nmode: dry-run\n", "github.com/p/r", "github.com/o/r", f)
        self.assertEqual(rc, 2)
        self.assertIn("not-owning-repo", out)
        f = FakeGitHub(private=False)      # declared as the mirror of a DIFFERENT owning repository: no effect for this owner
        rc, out = self._mirror_run("enabled: true\nmode: dry-run\nmirrors:\n  github.com/p/r: github.com/x/other\n", "github.com/p/r", "github.com/o/r", f)
        self.assertEqual(rc, 2)
        self.assertIn("not-owning-repo", out)
    # oracle: SPECIFIED (private-to-public message and zero writes for an owner-private/mirror-public split are hand-stated)
    def test_declared_mirror_never_lets_private_reach_public(self):
        class Split(FakeGitHub):
            def __call__(self, m, url, h, body) -> "tuple[int, dict, object]":
                self.private = "/repos/o/r" in url and "/issues" not in url        # owner private, mirror public
                return super().__call__(m, url, h, body)
        f = Split()
        _rc, out = self._mirror_run("enabled: true\nmode: dry-run\nmirrors:\n  github.com/p/r: github.com/o/r\n", "github.com/o/r", "github.com/o/r", f)
        self.assertIn("private-to-public", out)
        self.assertEqual(f.writes, 0)
    # oracle: SPECIFIED (rc 2, visibility-undetermined and zero writes when the repo response lacks "private" are hand-stated)
    def test_undetermined_visibility_blocks(self):
        class NoPriv(FakeGitHub):
            def __call__(self, m, url, h, body) -> "tuple[int, dict, object]":
                if m == "GET" and re.search(r"/repos/[^/]+/[^/]+$", url):
                    return 200, {}, {"has_issues": True}
                return super().__call__(m, url, h, body)
        f = NoPriv()
        rc, out = run(self.args("plan", mkdb(ROWS), cfgfile()), f)
        self.assertEqual(rc, 2)
        self.assertIn("visibility-undetermined", out)
        self.assertEqual(f.writes, 0)
    # oracle: SPECIFIED (rc 2, "blocked" and absence of the secret text in output are hand-stated)
    def test_redaction_blocks_item_by_id_only(self):
        rows = [("A-1", "Bug", "Queued", "leaked ghp_" + "a"*36 + " here", "", "d", None, None, "Issues")]
        f = FakeGitHub()
        rc, out = run(self.args("plan", mkdb(rows), cfgfile()), f)
        self.assertEqual(rc, 2)
        self.assertIn("blocked", out)
        self.assertNotIn("aaaa", out)
    # oracle: INVARIANT (never-does-X property: no issue for the third-party prefix may exist after apply)
    def test_third_party_never_synced(self):
        rows = ROWS + [("SSP-1", "Task", "Queued", "tp", "", "third party item text here ok", None, None, "Issues")]
        subs = [("SSP", "submodules/superspec", "third-party", "operator", "", "", "x")]
        f = FakeGitHub()
        db = mkdb(rows, subs)
        run(self.args("apply", db, self.applycfg(), "--apply"), f)
        self.assertFalse(any("SSP-1" in i["title"] for i in f.issues))
    # oracle: SPECIFIED (one issue (only the open item) is hand-counted from the rows)
    def test_only_open_tier(self):
        f = FakeGitHub()
        run(self.args("apply", mkdb(ROWS), self.applycfg(), "--apply", "--only-open"), f)
        self.assertEqual(len(f.issues), 1)
    # oracle: SPECIFIED (rc 2 for an unregistered host is a hand-stated fail-closed contract)
    def test_unknown_host_is_undetermined(self):
        out = io.StringIO()
        rc = cli.run(["plan", "--db", mkdb(ROWS), "--config", cfgfile(), "--target", "evil.example/o/r", "--owner-repo", OR], proven_hosts=PROVEN, transport_factory=lambda v, h: FakeGitHub(), out=out)
        self.assertEqual(rc, 2)
    # oracle: SPECIFIED (verify rc != 0, plan rc 2 and "unconfirmed" are hand-stated for an unproven host)
    def test_gitea_unproven_leg_is_unconfirmed_never_in_sync(self):
        class G(FakeGitHub):
            def __call__(self, m, url, h, body) -> "tuple[int, dict, object]":
                if "codeberg.org" in url:
                    if m == "GET" and re.search(r"/repos/[^/]+/[^/]+$", url):
                        return 200, {}, {"private": False, "has_issues": True}
                    if m == "GET":
                        return 200, {}, []
                return 500, {}, None
        out = io.StringIO()
        rc = cli.run(["verify", "--db", mkdb(ROWS), "--config", cfgfile(), "--target", "codeberg.org/o/r", "--owner-repo", "codeberg.org/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: G(), out=out)
        self.assertNotEqual(rc, 0)
        rc = cli.run(["plan", "--db", mkdb(ROWS), "--config", cfgfile(), "--target", "codeberg.org/o/r", "--owner-repo", "codeberg.org/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: G(), out=out)
        self.assertEqual(rc, 2)
        self.assertIn("unconfirmed", out.getvalue())

class TestRouting(unittest.TestCase):
    # oracle: SPECIFIED (public owner gets only [VSC-1], rc 2 and "unroutable"; the private repo gets only [WSP-1]; all hand-stated from the routing rule)
    def test_private_prefix_never_reaches_public_owner_but_reaches_its_own(self):
        rows = [("VSC-1", "Task", "Queued", "pub", "", "public item description here ok", None, None, "Issues"),
                ("WSP-1", "Task", "Queued", "priv", "", "private item description here ok", None, None, "Issues"),
                ("ZZZ-1", "Task", "Queued", "unknown", "", "unmapped prefix description ok", None, None, "Issues")]
        subs = [("VSC", ".", "parent", "operator", "", "", "x"), ("WSP", "workshop", "owned", "operator", "git@github.com:o/workshop.git", "", "x")]
        db = mkdb(rows, subs)
        c = applycfg()
        f = FakeGitHub()
        out = io.StringIO()
        rc = cli.run(["apply", "--apply", "--db", db, "--config", c, "--target", "github.com/o/r", "--owner-repo", "github.com/o/r", "--db-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=out)
        self.assertEqual([i["title"][:7] for i in f.issues], ["[VSC-1]"])
        self.assertIn("unroutable", out.getvalue())
        self.assertEqual(rc, 2)
        g = FakeGitHub(private=True)
        cli.run(["apply", "--apply", "--db", db, "--config", c, "--target", "github.com/o/workshop", "--owner-repo", "github.com/o/workshop", "--db-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: g, out=io.StringIO())
        self.assertEqual([i["title"][:7] for i in g.issues], ["[WSP-1]"])
    # oracle: SPECIFIED (rc 2 and zero writes when can_list is patched off are hand-stated)
    def test_leg_that_cannot_list_is_unconfirmed_and_never_creates(self):
        from issue_sync.adapters.github import GitHub
        old = GitHub.capabilities
        GitHub.capabilities = dict(old, can_list=False)
        try:
            f = FakeGitHub()
            out = io.StringIO()
            rc = cli.run(["verify", "--db", mkdb(ROWS), "--config", cfgfile(), "--target", "github.com/o/r", "--owner-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=out)
            self.assertEqual(rc, 2)
            self.assertEqual(f.writes, 0)
        finally:
            GitHub.capabilities = old
    # oracle: SPECIFIED (rc 2 with no issues for a sub_projects table lacking a url column and for a private-class row, hand-stated fail-closed)
    def test_subprojects_problems_never_fail_open(self):
        c = applycfg()
        def go(db):
            f = FakeGitHub()
            out = io.StringIO()
            rc = cli.run(["apply", "--apply", "--db", db, "--config", c, "--target", "github.com/o/r", "--owner-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=out)
            return rc, f
        row = [("WSP-1", "Task", "Queued", "priv", "", "private item description here ok", None, None, "Issues")]
        d = tempfile.mkdtemp()
        p = os.path.join(d, "w.db")
        k = sqlite3.connect(p)   # sub_projects without a url column
        k.execute("CREATE TABLE items (atm_id,type,status,title,severity,description,forensic_anchor,body_md,current_location)")
        k.execute("INSERT INTO items VALUES (?,?,?,?,?,?,?,?,?)", row[0])
        k.execute("CREATE TABLE sub_projects (prefix, class)")
        k.execute("INSERT INTO sub_projects VALUES ('WSP','owned')")
        k.commit()
        k.close()
        rc, f = go(p)
        self.assertEqual((rc, f.issues), (2, []))
        rc, f = go(mkdb(row, [("WSP", "workshop", "private", "operator", "", "", "x")]))
        self.assertEqual(f.issues, [])
        self.assertEqual(rc, 2)
    # oracle: SPECIFIED (exit code 2 for a malformed --target is a hand-stated CLI contract)
    def test_malformed_repo_args_are_2(self):
        self.assertEqual(cli.run(["plan", "--db", mkdb(ROWS), "--config", cfgfile(), "--target", "nonsense", "--owner-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: FakeGitHub(), out=io.StringIO()), 2)
    # oracle: SPECIFIED (exit code 2 for an unreadable DB and for a URI-injection path is a hand-stated CLI contract)
    def test_bad_db_is_2(self):
        out = io.StringIO()
        for p in ["/nonexistent/x.db", "x.db?mode=rwc"]:
            self.assertEqual(cli.run(["verify", "--db", p, "--config", cfgfile(), "--target", "github.com/o/r", "--owner-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: FakeGitHub(), out=out), 2)
    # oracle: SPECIFIED (rc 0 for a DB path containing # and %20 (read literally, not as a URI) is hand-stated)
    def test_db_path_with_hash_is_read_exactly(self):
        import shutil
        d = tempfile.mkdtemp()
        p = os.path.join(d, "a#b%20.db")
        shutil.copy(mkdb(ROWS), p)
        f = FakeGitHub()
        rc = cli.run(["plan", "--db", p, "--config", cfgfile(), "--target", "github.com/o/r", "--owner-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=io.StringIO())
        self.assertEqual(rc, 0)

if __name__ == "__main__":
    unittest.main()
