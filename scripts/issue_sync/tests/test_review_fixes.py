"""Regression tests for the independent-review findings on the issue-sync engine (anchor 11.4.300). Test doubles prove THIS tool's logic only
(anchor 11.4.289)
nothing here is evidence about any host.

Regression tests for the independent-review findings on the issue-sync engine.

Purpose:
  Every finding raised by an independent review of this engine is pinned here as a
  named case, so it cannot silently return: the config that must be refused, the
  evidence file that proves nothing, the conflict that must not be silently applied,
  the HTTP retry rule that must not blind-retry a create, the routing that must not
  send a private item to a public tracker, the id that is refused when it cannot be
  keyed. Test doubles prove THIS tool's logic only (anchor 11.4.289).

Usage:
  `python3 -m unittest discover -s scripts/issue_sync/tests -p 'test_review_fixes.py'`.
  No options.

Inputs:
  The doubles and fixtures in `issue_sync.tests_support`.

Outputs:
  `unittest`'s report; exit 0 on success.

Side-effects:
  Temporary DB files, config files and one temporary git repository.

Dependencies:
  Almost the whole package: `cli`, `config`, `credentials`, `engine`, `mode`,
  `payload`, `redact`, `registry`, `store`, `visibility`, `adapters.*`.

Cross-references:
  docs/scripts/test_review_fixes.md
  docs/scripts/issue_sync.md
  Constitution.md
  11.4.268, 11.4.142 and 11.4.289.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import io
import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import ClassVar

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))
from issue_sync import cli, config, engine, mode, payload, redact, registry
from issue_sync import visibility as vis
from issue_sync.adapters.base import AdapterError, HttpTransport
from issue_sync.adapters.github import GitHub
from issue_sync.adapters.gitlab import GitLab
from issue_sync.tests_support import (
    PROVEN,
    FakeGitHub,
    FakeGitLab,
    applycfg,
    cfgfile,
    mkdb,
)

ROWS = [("A-1", "Bug", "Queued", "first", "High", "first description text here ok", "Q", "B", "Issues"),
        ("A-2", "Task", "Completed (→ Fixed.md)", "second", "", "second description text here ok", None, None, "Fixed")]
OR = "github.com/o/r"


def go(args, fake, proven=PROVEN, env=None):
    out = io.StringIO()
    old = dict(os.environ)
    try:
        if env:
            os.environ.update(env)
        rc = cli.run(args, proven_hosts=proven, transport_factory=lambda v, h: fake, out=out)
    finally:
        os.environ.clear()
        os.environ.update(old)
    return rc, out.getvalue()


def base(cmd, db, cfg, *x, owner=OR, target=OR):
    return [cmd, "--db", db, "--config", cfg, "--target", target, "--owner-repo", owner, *x]


class TestB1CapabilitiesUnconfirmed(unittest.TestCase):
    # oracle: SPECIFIED (expected capability flags are hand-stated from the review finding B1 (only can_list true until proven), not read back from the adapter)
    def test_adapters_declare_no_write_verb_until_proven(self):
        for cls in (GitHub, GitLab):
            a = cls(lambda *x: None)
            self.assertTrue(a.capabilities["can_list"])
            self.assertFalse(any(v for k, v in a.capabilities.items() if k != "can_list"), cls.__name__)
            self.assertTrue(cls(lambda *x: None, proven=True).capabilities["can_create"])
    # oracle: SPECIFIED (the exact host set is a literal list taken from the recorded live-evidence files under docs/qa, not computed by registry)
    def test_default_registry_proves_only_hosts_with_recorded_live_evidence(self):
        # 2026-11-25: exactly the hosts with a recorded live create+read-back under docs/qa/issue_sync/; github.com and gitverse.ru stay UNCONFIRMED
        self.assertEqual(registry.load_proven(), {"gitlab.com", "codeberg.org", "git.m3w.org", "gitflic.ru"})
    # oracle: SPECIFIED (each expected set (empty or {github.com}) is a hand-stated outcome of the rule that only a recorded create+read-back marker proves a host)
    def test_proven_row_needs_existing_evidence_file(self):
        d = tempfile.mkdtemp()
        t = os.path.join(d, "p.tsv")
        Path(t).write_text("github.com\tdocs/qa/none.txt\ngitlab.com\n", encoding="utf-8")
        self.assertEqual(registry.load_proven(t, root=d), set())
        os.makedirs(os.path.join(d, "docs/qa"))
        Path(os.path.join(d, "docs/qa/none.txt")).write_text("a read-only probe, no write", encoding="utf-8")
        self.assertEqual(registry.load_proven(t, root=d), set())            # an existing file without the recorded create+read-back marker proves nothing
        Path(os.path.join(d, "docs/qa/none.txt")).write_text("notes\n" + registry.EVIDENCE_MARKER + " gitlab.com 2026-11-25\n", encoding="utf-8")
        self.assertEqual(registry.load_proven(t, root=d), set())            # a marker line for ANOTHER host proves nothing for this one
        Path(os.path.join(d, "docs/qa/none.txt")).write_text("notes\n" + registry.EVIDENCE_MARKER + " github.com 2026-11-25\n", encoding="utf-8")
        self.assertEqual(registry.load_proven(t, root=d), {"github.com"})
        Path(t).write_text("unknown.example\tdocs/qa/none.txt\n", encoding="utf-8")
        self.assertEqual(registry.load_proven(t, root=d), set())            # host must be a declared forge host
        Path(t).write_text("github.com\tdocs/qa/none.txt\n", encoding="utf-8")
        Path(t).write_text("github.com\t../outside.txt\n", encoding="utf-8")
        self.assertEqual(registry.load_proven(t, root=d), set())
    # oracle: SPECIFIED (exit code 2, the capability-unverified message and zero writes are hand-stated from the unconfirmed-leg requirement; the fake records the real call count)
    def test_github_leg_is_unconfirmed_and_apply_writes_nothing_by_default(self):
        f = FakeGitHub()
        db = mkdb(ROWS)
        rc, out = go(base("plan", db, cfgfile()), f, proven=set())
        self.assertEqual(rc, 2)
        self.assertIn("capability-unverified:can_create", out)
        rc, out = go(base("apply", db, applycfg(), "--apply"), f, proven=set())
        self.assertEqual((f.writes, len(f.issues)), (0, 0))
        self.assertEqual(rc, 2)
    # oracle: SPECIFIED (expected (0 writes, rc 2) is hand-stated: the shipped proven file is empty so nothing may be written)
    def test_cli_default_proven_set_is_the_shipped_empty_file(self):
        f = FakeGitHub()
        out = io.StringIO()
        rc = cli.run(base("apply", mkdb(ROWS), applycfg(), "--apply"), transport_factory=lambda v, h: f, out=out)
        self.assertEqual((f.writes, rc), (0, 2))


class TestB2ApplyDecision(unittest.TestCase):
    def cfg_in_repo(self, decision, create=None, track=False):
        d = tempfile.mkdtemp()
        subprocess.run(["git", "init", "-q", d], check=True)
        if create:
            os.makedirs(os.path.dirname(os.path.join(d, create)), exist_ok=True)
            Path(os.path.join(d, create)).write_text("decision\n", encoding="utf-8")
            if track:
                subprocess.run(["git", "-C", d, "add", create], check=True)
        p = os.path.join(d, ".workable-items-sync.yaml")
        Path(p).write_text(f"enabled: true\nmode: apply\napply_decision: {decision}\n", encoding="utf-8")
        return p
    def attempt(self, cfg):
        f = FakeGitHub()
        rc, out = go(base("apply", mkdb(ROWS), cfg, "--apply"), f)
        return rc, out, f
    # oracle: SPECIFIED (rc 2, zero writes and the refusal message are literal expectations from finding B2)
    def test_nonexistent_decision_refuses_and_writes_nothing(self):
        rc, out, f = self.attempt(self.cfg_in_repo("docs/NOPE.md"))
        self.assertEqual((rc, f.writes), (2, 0))
        self.assertIn("apply refused", out)
    # oracle: SPECIFIED (rc 2 / zero writes / "not tracked" are hand-stated from the requirement that the decision file be git-tracked)
    def test_untracked_decision_refuses(self):
        rc, out, f = self.attempt(self.cfg_in_repo("d.md", create="d.md", track=False))
        self.assertEqual((rc, f.writes), (2, 0))
        self.assertIn("not tracked", out)
    # oracle: SPECIFIED (rc 0 and writes>0 are the hand-stated happy outcome for a tracked decision file; real git decides tracking)
    def test_tracked_decision_allows(self):
        rc, _out, f = self.attempt(self.cfg_in_repo("docs/d.md", create="docs/d.md", track=True))
        self.assertEqual(rc, 0)
        self.assertGreater(f.writes, 0)
    # oracle: SPECIFIED (rc 2 with zero writes is the hand-stated fail-closed outcome for a config outside a repository)
    def test_config_outside_any_repo_refuses(self):
        p = cfgfile("enabled: true\nmode: apply\napply_decision: d.md\n")
        rc, _out, f = self.attempt(p)
        self.assertEqual((rc, f.writes), (2, 0))
    # oracle: SPECIFIED (each listed bad path is hand-chosen as invalid by the path-safety requirement; the test only requires errors non-empty)
    def test_absolute_and_dotdot_paths_are_invalid_config(self):
        for bad in ("/etc/passwd", "../x.md", "a/../../x.md"):
            _, errs = config.validate({"enabled": True, "mode": "apply", "apply_decision": bad})
            self.assertTrue(errs, bad)
    # oracle: SPECIFIED (wrong-typed apply_decision values are hand-listed and must error; the valid string must give no errors)
    def test_type_checked_in_every_mode(self):
        for bad in (5, ["x"], "", {"a": 1}):
            _, errs = config.validate({"enabled": False, "mode": "dry-run", "apply_decision": bad})
            self.assertTrue(errs, repr(bad))
        _, errs = config.validate({"enabled": False, "apply_decision": "docs/x.md"})
        self.assertEqual(errs, [])
    # oracle: SPECIFIED (rc 2 / zero writes expected from the requirement that a tracked symlink pointing outside the repo is no decision; real git and a real symlink build the case)
    def test_symlink_out_of_repo_refuses(self):
        d = tempfile.mkdtemp()
        subprocess.run(["git", "init", "-q", d], check=True)
        outside = os.path.join(tempfile.mkdtemp(), "x.md")
        Path(outside).write_text("x", encoding="utf-8")
        os.symlink(outside, os.path.join(d, "d.md"))
        subprocess.run(["git", "-C", d, "add", "d.md"], check=True)
        p = os.path.join(d, ".workable-items-sync.yaml")
        Path(p).write_text("enabled: true\nmode: apply\napply_decision: d.md\n", encoding="utf-8")
        rc, _out, f = self.attempt(p)
        self.assertEqual((rc, f.writes), (2, 0))


class TestB3RoutingFailsClosed(unittest.TestCase):
    PRIV: ClassVar[list] = [("VSC-1", "Task", "Queued", "pub", "", "public item description here ok", None, None, "Issues"),
            ("WSP-1", "Task", "Queued", "priv", "", "private item description here ok", None, None, "Issues"),
            ("AII-1", "Task", "Queued", "priv2", "", "another private description ok", None, None, "Issues")]
    def titles(self, db):
        f = FakeGitHub()
        rc, out = go(base("apply", db, applycfg(), "--apply"), f)
        return rc, sorted(i["title"][:7] for i in f.issues), out
    # oracle: SPECIFIED (no titles sent, rc 2 and "unroutable" are hand-stated fail-closed outcomes of finding B3)
    def test_missing_subprojects_table_with_many_prefixes_routes_nothing(self):
        db = mkdb(self.PRIV)
        sqlite3.connect(db).execute("DROP TABLE sub_projects").connection.commit()
        rc, t, out = self.titles(db)
        self.assertEqual(t, [])
        self.assertEqual(rc, 2)
        self.assertIn("unroutable", out)
    # oracle: SPECIFIED (empty title list and rc 2 are hand-stated fail-closed outcomes of finding B3)
    def test_empty_subprojects_table_with_many_prefixes_routes_nothing(self):
        rc, t, _out = self.titles(mkdb(self.PRIV))
        self.assertEqual(t, [])
        self.assertEqual(rc, 2)
    # oracle: SPECIFIED ((rc 0, 2 titles) is the hand-stated control that single-prefix DBs still sync)
    def test_single_prefix_db_without_routing_data_still_works(self):
        rc, t, _ = self.titles(mkdb(ROWS))
        self.assertEqual((rc, len(t)), (0, 2))
    # oracle: SPECIFIED (only the parent prefix title "[VSC-1]" may be sent, hand-stated from the privacy-routing requirement)
    def test_real_routing_table_still_isolates_private_prefixes(self):
        subs = [("VSC", ".", "parent", "operator", "", "", "x"), ("WSP", "w", "owned", "operator", "git@github.com:o/workshop.git", "", "x"),
                ("AII", "a", "owned", "operator", "git@github.com:o/ai.git", "", "x")]
        f = FakeGitHub()
        _rc, _out = go(base("apply", mkdb(self.PRIV, subs), applycfg(), "--apply", "--db-repo", OR), f)
        self.assertEqual([i["title"][:7] for i in f.issues], ["[VSC-1]"])


class TestB4VisibilityLevels(unittest.TestCase):
    # oracle: SPECIFIED (None/True/False for internal, unknown, private and public visibilities are hand-stated from the visibility finding B4)
    def test_gitlab_internal_and_unknown_are_undetermined_not_private(self):
        for v in ("internal", "weird", None):
            body = {"issues_access_level": "enabled"}
            if v:
                body["visibility"] = v
            self.assertIsNone(GitLab(lambda *a, b=body: (200, {}, b)).repo_info("o", "r")["private"], v)
        self.assertTrue(GitLab(lambda *a: (200, {}, {"visibility": "private"})).repo_info("o", "r")["private"])
        self.assertFalse(GitLab(lambda *a: (200, {}, {"visibility": "public"})).repo_info("o", "r")["private"])
    # oracle: SPECIFIED (None expected for GitHub internal visibility, hand-stated from finding B4)
    def test_github_internal_is_undetermined(self):
        self.assertIsNone(GitHub(lambda *a: (200, {}, {"private": True, "visibility": "internal", "has_issues": True})).repo_info("o", "r")["private"])
    # oracle: SPECIFIED (zero writes, rc 2 and visibility-undetermined are hand-stated from the never-leak-private requirement)
    def test_private_owner_never_reaches_internal_gitlab_mirror(self):
        gh, gl = FakeGitHub(private=True), FakeGitLab(visibility="internal")
        out = io.StringIO()
        rc = cli.run(base("apply", mkdb(ROWS), applycfg(), "--apply", target="gitlab.com/o/r"), proven_hosts=PROVEN,
                     transport_factory=lambda v, h: gl if h == "gitlab.com" else gh, out=out)
        self.assertEqual((gl.writes, rc), (0, 2))
        self.assertIn("visibility-undetermined", out.getvalue())


class TestVisibilityMatrix(unittest.TestCase):
    """Every (owner visibility, target visibility, same/different repo) case through the real decision function."""
    # oracle: DERIVED (expected allowed/denied is recomputed in the test by an independent boolean formula over the 18 combinations rather than calling vis.allowed_target)
    def test_matrix(self):
        o = ("github.com", "a", "r")
        for ov in ("public", "private", "undetermined"):
            for tv in ("public", "private", "undetermined"):
                for same in (True, False):
                    t = ("gitlab.com", "a", "r") if same else ("gitlab.com", "a", "other")
                    ok, why = vis.allowed_target(o, t, ov, tv)
                    expect = same and "undetermined" not in (ov, tv) and not (ov == "private" and tv == "public")
                    self.assertEqual(ok, expect, (ov, tv, same, why))


class TestR2ParentNeedsDbRepo(unittest.TestCase):
    # oracle: SPECIFIED (rc 2, the --db-repo hint and zero calls are hand-stated from finding R2)
    def test_parent_prefix_without_db_repo_is_2_and_sends_nothing(self):
        subs = [("VSC", ".", "parent", "operator", "", "", "x")]
        rows = [("VSC-1", "Task", "Queued", "t", "", "a description long enough", None, None, "Issues")]
        f = FakeGitHub()
        rc, out = go(base("plan", mkdb(rows, subs), cfgfile()), f)
        self.assertEqual(rc, 2)
        self.assertIn("--db-repo", out)
        self.assertEqual(f.calls, [])
        rc, _ = go(base("plan", mkdb(rows, subs), cfgfile(), "--db-repo", OR), FakeGitHub())
        self.assertIn(rc, (0, 2))


class TestR3EmptyVerifyIsNotAPass(unittest.TestCase):
    # oracle: SPECIFIED (rc 2 and "no-items-routed" are hand-stated from finding R3 (empty verify is not a pass))
    def test_verify_with_nothing_routed_is_2(self):
        f = FakeGitHub()
        _rc, _out = go(base("verify", mkdb(ROWS), cfgfile(), owner="github.com/x/y", target="github.com/x/y", ), f, env={})
        rc2, out2 = go(["verify", "--db", mkdb(ROWS, [("A", ".", "owned", "o", "git@github.com:z/z.git", "", "x")]), "--config", cfgfile(), "--target", OR, "--owner-repo", OR], FakeGitHub())
        self.assertEqual(rc2, 2)
        self.assertIn("no-items-routed", out2)


class TestR4PrivateCorpusLive(unittest.TestCase):
    CORPUS = "the private roadmap says we will acquire the competitor in march after the board vote and then announce it"
    ROW: ClassVar[list] = [("A-1", "Bug", "Queued", "note we will acquire the competitor in march after the board vote ok", "", "d", None, None, "Issues")]
    def corpus(self):
        p = os.path.join(tempfile.mkdtemp(), "c.txt")
        Path(p).write_text(self.CORPUS, encoding="utf-8")
        return p
    # oracle: SPECIFIED (rc 2 / zero writes for each of plan, apply and verify when the item text overlaps the private corpus are hand-stated; the corpus is a fixed string in the test)
    def test_plan_apply_verify_block_a_corpus_overlap(self):
        c = self.corpus()
        db = mkdb(self.ROW)
        f = FakeGitHub()
        rc, out = go(base("plan", db, cfgfile(), "--private-corpus", c), f)
        self.assertEqual(rc, 2)
        self.assertIn("private-corpus", out)
        rc, out = go(base("apply", db, applycfg(), "--apply", "--private-corpus", c), f)
        self.assertEqual((rc, f.writes), (2, 0))
        rc, out = go(base("verify", db, cfgfile(), "--private-corpus", c), f)
        self.assertEqual(rc, 2)
    # oracle: SPECIFIED (control rc 0 without corpus vs rc 2 with the env corpus are hand-stated expectations on the same input)
    def test_env_var_corpus_and_no_corpus_control(self):
        db = mkdb(self.ROW)
        f = FakeGitHub()
        rc, _ = go(base("apply", db, applycfg(), "--apply"), f)
        self.assertEqual(rc, 0)   # control: without the corpus the same item is sent
        f2 = FakeGitHub()
        rc, _out = go(base("apply", db, applycfg(), "--apply"), f2, env={"ISSUE_SYNC_PRIVATE_CORPUS": self.corpus()})
        self.assertEqual((rc, f2.writes), (2, 0))
    # oracle: SPECIFIED (rc 2 and no adapter calls for a missing or too-short corpus are hand-stated fail-closed outcomes)
    def test_unreadable_or_empty_corpus_fails_closed(self):
        f = FakeGitHub()
        db = mkdb(self.ROW)
        rc, _out = go(base("plan", db, cfgfile(), "--private-corpus", "/nonexistent/c.txt"), f)
        self.assertEqual((rc, f.calls), (2, []))
        e = os.path.join(tempfile.mkdtemp(), "e.txt")
        Path(e).write_text("short", encoding="utf-8")
        rc, _out = go(base("plan", db, cfgfile(), "--private-corpus", e), f)
        self.assertEqual((rc, f.calls), (2, []))
    # oracle: SPECIFIED (counts blocked=1 and create=1 are hand-stated: only the item whose title copies its own quote is blocked)
    def test_item_own_forensic_anchor_overlap_blocks_the_title(self):
        quote = "operator said never ship the unreleased pricing table before the quarterly board meeting"
        rows = [("A-1", "Bug", "Queued", "we must never ship the unreleased pricing table before the quarterly board meeting", "", "d", quote, None, "Issues"),
                ("A-2", "Bug", "Queued", "plain parser bug", "", "d", quote, None, "Issues")]
        f = FakeGitHub()
        rc, out = go(base("plan", mkdb(rows), cfgfile()), f)
        self.assertEqual(rc, 2)
        self.assertIn('"blocked": 1', out)
        self.assertIn('"create": 1', out)
    # oracle: SPECIFIED (each BLOCKED/OK verdict is hand-stated per fixture from the 7-word verbatim-run rule; fixtures are literal strings)
    def test_title_splicing_seven_words_of_the_body_is_blocked_but_a_restated_title_passes(self):
        body = "## A-1 heading\n\nThe private rollout plan moves the vendor contract to the second quarter after legal sign off.\n"
        spliced = {"atm_id": "A-1", "type": "Bug", "status": "Queued", "title": "fix: moves the vendor contract to the second quarter after legal", "severity": "", "description": "d", "body_md": body}
        self.assertEqual(payload.prepare(spliced)["verdict"], "BLOCKED")
        restated_title = "Only 5 of 42 areas carry a test"
        ok = {"atm_id": "A-2", "type": "Bug", "status": "Queued", "title": restated_title, "severity": "", "description": "d",
              "body_md": "## A-2 - " + restated_title + "\n\nThe question put to the operator was: " + restated_title + "\n"}
        self.assertEqual(payload.prepare(ok)["verdict"], "OK")
        # a title stitched from two ADJACENT body lines is not "repeated whole": no allowance
        stitched = {"atm_id": "A-3", "type": "Bug", "status": "Queued", "title": "Fix thing: the quick brown fox jumps over the lazy dog", "severity": "",
                    "description": "d", "body_md": "Fix thing\nthe quick brown fox jumps over the lazy dog today"}
        self.assertEqual(payload.prepare(stitched)["verdict"], "BLOCKED")
        zw = {"atm_id": "A-4", "type": "Bug", "status": "Queued", "title": "A the\u200bquick brown fox jumps over the lazy", "severity": "", "description": "d",
              "body_md": "x the quick brown fox jumps over the lazy dog"}
        self.assertEqual(payload.prepare(zw)["verdict"], "BLOCKED")
        short = {"atm_id": "A-5", "type": "Bug", "status": "Queued", "title": "six seven eight nine ten eleven twelve", "severity": "", "description": "d",
                 "body_md": "one two three four five six\nseven eight nine ten eleven twelve"}
        self.assertEqual(payload.prepare(short)["verdict"], "BLOCKED")      # a run stitched across two SHORT lines is caught by the joined-words pass
        # the allowance never covers the verbatim operator quote
        q = dict(ok, forensic_anchor="Only 5 of 42 areas carry a test")
        self.assertEqual(payload.prepare(q)["verdict"], "BLOCKED")


class TestR5MalformedBody(unittest.TestCase):
    # oracle: SPECIFIED (error code "malformed_body" is hand-stated from finding R5; the HTML body is a literal fake response)
    def test_2xx_with_non_json_body_is_adapter_error(self):
        class R:
            status = 201
            headers: ClassVar[dict] = {}
            def read(self): return b"<html>gateway</html>"
            def __enter__(self): return self
            def __exit__(self, *a): return False
        class FakeOpener:
            def open(self, req, timeout=None): return R()
        t = HttpTransport("tok", min_interval=0, sleep=lambda s: None)
        t._opener = FakeOpener()
        with self.assertRaises(AdapterError) as c:
            t("POST", "https://api.github.com/x", {}, {"a": 1})
        self.assertEqual(c.exception.code, "malformed_body")


class TestR6UnkeyedTitleMatch(unittest.TestCase):
    # oracle: SPECIFIED (rc 2, unkeyed-title-match, untouched title/body, 0 writes and verify rc 1 are hand-stated from finding R6)
    def test_human_issue_with_matching_title_is_reported_not_overwritten(self):
        f = FakeGitHub()
        db = mkdb(ROWS[:1])
        f.issues.append({"number": 5, "title": "[A-1] hand made", "body": "mine", "state": "open", "labels": []})
        rc, out = go(base("apply", db, applycfg(), "--apply"), f)
        self.assertEqual(rc, 2)
        self.assertIn("unkeyed-title-match", out)
        self.assertEqual((f.issues[0]["title"], f.issues[0]["body"], f.writes), ("[A-1] hand made", "mine", 0))
        rc, out = go(base("verify", db, cfgfile()), f)
        self.assertEqual(rc, 1)   # an unmanaged issue squatting the key is drift, never in sync
    # oracle: SPECIFIED (the keyed issue (footer present) must be the indexed one for A-1; the decoy is hand-constructed and the footer regex is checked on the fake issue body)
    def test_keyed_issue_wins_over_unkeyed_title_match(self):
        f = FakeGitHub()
        db = mkdb(ROWS[:1])
        go(base("apply", db, applycfg(), "--apply"), f)
        f.issues.insert(0, {"number": 0, "title": "[A-1] decoy", "body": "x", "state": "open", "labels": []})
        idx = engine.index_issues([dict(i, labels=[]) for i in f.issues])
        self.assertTrue(engine.FOOTER.search(idx["A-1"][0]["body"]))


class TestUnkeyableIds(unittest.TestCase):
    # oracle: SPECIFIED (rc 2, zero writes and "unkeyable-id" are hand-stated for an id containing space and slash)
    def test_id_the_footer_cannot_carry_is_blocked_not_recreated(self):
        rows = [("CON 1/x", "Bug", "Queued", "t", "", "a description long enough", None, None, "Issues")]
        f = FakeGitHub()
        rc, out = go(base("apply", mkdb(rows), applycfg(), "--apply"), f)
        self.assertEqual((rc, f.writes), (2, 0))
        self.assertIn("unkeyable-id", out)


class TestR7FilteredRunsNoFalseDrift(unittest.TestCase):
    # oracle: SPECIFIED (verify rc 0 after a full apply under --only-open and --limit is hand-stated from finding R7)
    def test_only_open_and_limit_do_not_create_orphans(self):
        f = FakeGitHub()
        db = mkdb(ROWS)
        go(base("apply", db, applycfg(), "--apply"), f)
        rc, out = go(base("verify", db, cfgfile(), "--only-open"), f)
        self.assertEqual(rc, 0, out)
        rc, out = go(base("verify", db, cfgfile(), "--limit", "1"), f)
        self.assertEqual(rc, 0, out)
    # oracle: SPECIFIED (verify rc 1 after the DB row is deleted is hand-stated: a real orphan must still be reported)
    def test_real_orphan_is_still_found_when_filtered(self):
        f = FakeGitHub()
        db = mkdb(ROWS)
        go(base("apply", db, applycfg(), "--apply"), f)
        k = sqlite3.connect(db)
        k.execute("delete from items where atm_id='A-2'")
        k.commit()
        rc, _ = go(base("verify", db, cfgfile(), "--only-open"), f)
        self.assertEqual(rc, 1)


class TestConfigStrictness(unittest.TestCase):
    def load(self, text): return config.load(cfgfile(text))
    # oracle: SPECIFIED (duplicate-key errors and last-value-wins (enabled False) are hand-stated for literal YAML inputs)
    def test_duplicate_keys_are_rejected(self):
        _, errs = self.load("enabled: false\nenabled: true\n")
        self.assertTrue(any("duplicate" in e for e in errs))
        _, errs = self.load("enabled: true\nscope:\n  recursive: true\n  recursive: false\n")
        self.assertTrue(errs)
        c, _ = self.load("enabled: true\nenabled: false\n")
        self.assertFalse(c["enabled"])
    # oracle: SPECIFIED (every YAML-1.1 boolean spelling is hand-listed as invalid; true/False give exact values)
    def test_yaml11_booleans_are_not_booleans(self):
        for v in ("yes", "on", "Yes", "y", "off", "no"):
            c, errs = self.load(f"enabled: {v}\n")
            self.assertTrue(errs, v)
            self.assertFalse(c["enabled"])
        c, errs = self.load("enabled: true\n")
        self.assertEqual((c["enabled"], errs), (True, []))
        c, errs = self.load("enabled: False\n")
        self.assertEqual((c["enabled"], errs), (False, []))
    # oracle: SPECIFIED (URL, path and scp-style trackers are hand-listed as invalid; bare hosts give no errors)
    def test_trackers_must_be_bare_hosts(self):
        for bad in ("https://user:pw@host.example/x", "host.example/path", "git@host:x"):
            _, errs = config.validate({"enabled": False, "trackers": [bad]})
            self.assertTrue(errs, bad)
        _, errs = config.validate({"enabled": False, "trackers": ["github.com", "git.m3w.org"]})
        self.assertEqual(errs, [])
    # oracle: SPECIFIED (the (text, expected mode) table is hand-written literals)
    def test_mode_helper_uses_the_validator(self):
        for text, want in [("", "off"), ("enabled: true\n", "dry-run"), ("enabled: yes\nmode: apply\n", "invalid"), ("enabled: true\nenabled: false\n", "invalid"),
                           ("enabled: true\nmode: apply\napply_decision: d.md\n", "apply"), ("enabled: false\nmode: apply\n", "off"), ("enabled: true\nbogus: 1\n", "invalid")]:
            self.assertEqual(mode.effective(cfgfile(text))[0], want, text)


class TestRedactionHardening(unittest.TestCase):
    def kinds(self, t): return {h["kind"] for h in redact.scan({"description": t})}
    # oracle: SPECIFIED (each listed secret-shaped text must yield assignment-secret; texts are hand-chosen literals)
    def test_spaced_and_short_assignments(self):
        for t in ("api key = abcdefgh12", "password: hunter2", "the passphrase is hunter22", "Access Key: ABCDEF123456"):
            self.assertIn("assignment-secret", self.kinds(t), t)
    # oracle: SPECIFIED (tokens built with zero-width and fullwidth characters must still be recognised; expected kinds are hand-stated)
    def test_normalisation_defeats_homoglyphs_and_zero_width(self):
        self.assertIn("github-token", self.kinds("gh\u200bp_" + "a" * 36))
        self.assertIn("github-token", self.kinds("ｇhp_" + "a" * 36))          # fullwidth g
        self.assertIn("aws-key", self.kinds("AKIA" + "‍" + "A" * 16))
    # oracle: SPECIFIED (BLOCKED verdict, "[redacted-id]" and absence of the secret from output are hand-stated)
    def test_atm_id_that_is_a_secret_is_masked(self):
        res = payload.prepare({"atm_id": "ghp_" + "z" * 36, "type": "Bug", "status": "Queued", "title": "t", "severity": "", "description": "d"})
        self.assertEqual(res["verdict"], "BLOCKED")
        self.assertEqual(res["item"], "[redacted-id]")
        self.assertNotIn("zzzz", repr(res))
        rows = [("ghp_" + "z" * 36, "Bug", "Queued", "t", "", "a description long enough", None, None, "Issues")]
        _rc, out = go(base("verify", mkdb(rows), cfgfile()), FakeGitHub())
        self.assertNotIn("zzzz", out)
    # oracle: SPECIFIED (plain prose must give an empty hit list; the sentence is a literal)
    def test_no_new_false_positive_on_plain_prose(self):
        self.assertEqual(redact.scan({"description": "Fix flaky test in parser; tokens are counted per line; passes on retry"}), [])


class TestR6CanonicalRepo(unittest.TestCase):
    # oracle: SPECIFIED (None and the exact (host, org, repo) tuple are hand-stated canonical forms)
    def test_flat_hosts_reject_extra_path_and_keep_exact_pair(self):
        self.assertIsNone(vis.canonical_repo("https://github.com/org/repo/issues"))
        self.assertEqual(vis.canonical_repo("https://github.com/org/repo"), ("github.com", "org", "repo"))
    # oracle: SPECIFIED (expected tuples with group path are literals; the inequality asserts different groups never collapse)
    def test_gitlab_keeps_group_path_and_strips_web_suffix(self):
        self.assertEqual(vis.canonical_repo("git@gitlab.com:grp/sub/proj.git"), ("gitlab.com", "grp/sub", "proj"))
        self.assertEqual(vis.canonical_repo("https://gitlab.com/grp/sub/proj/-/issues"), ("gitlab.com", "grp/sub", "proj"))
        self.assertNotEqual(vis.canonical_repo("git@gitlab.com:a/b/proj.git"), vis.canonical_repo("git@gitlab.com:c/b/proj.git"))
    # oracle: SPECIFIED (rc 0 for identical nested owner and target is hand-stated)
    def test_nested_target_matches_nested_owner_in_cli(self):
        gl = FakeGitLab(visibility="public")
        FakeGitHub()
        out = io.StringIO()
        rc = cli.run(base("plan", mkdb(ROWS), cfgfile(), owner="gitlab.com/grp/sub/proj", target="gitlab.com/grp/sub/proj"), proven_hosts=PROVEN, transport_factory=lambda v, h: gl, out=out)
        self.assertEqual(rc, 0, out.getvalue())


if __name__ == "__main__":
    unittest.main()


class TestGeneratedPublicSummary(unittest.TestCase):
    """Operator decision 2026-11-25: issue text is a GENERATED public summary; no DB description or body is ever mirrored."""
    # Deliberately secret-shaped: this is the value the redactor must be seen to catch. Renaming it to
    # something innocuous would weaken the test that exists because a secret once leaked.
    SECRET_DESC = "UNIQUE-DB-DESCRIPTION-MARKER should never be mirrored anywhere in a tracker"
    ROWS: ClassVar[list] = [("A-1", "Bug", "Queued", "first title", "High", SECRET_DESC, "Q", "BODYTEXT-MARKER body", "Issues")]
    # oracle: INVARIANT (universal never-leak property: none of the marker strings may appear anywhere in the serialized tracker payloads)
    def test_db_description_and_body_are_never_sent(self):
        f = FakeGitHub()
        go(base("apply", mkdb(self.ROWS), applycfg(), "--apply"), f)
        blob = json.dumps(f.issues)
        self.assertEqual(len(f.issues), 1)
        for m in ("UNIQUE-DB-DESCRIPTION-MARKER", "BODYTEXT-MARKER", "should never be mirrored"):
            self.assertNotIn(m, blob)
    # oracle: SPECIFIED (the title and body lines are literal expectations of the fixed public-summary template, with sha256 checked by a regex shape)
    def test_fixed_template_shape(self):
        f = FakeGitHub()
        go(base("apply", mkdb(self.ROWS), applycfg(), "--apply"), f)
        i = f.issues[0]
        self.assertEqual(i["title"], "[A-1] first title")
        self.assertIn(payload.GENERATED_DESCRIPTION, i["body"])
        self.assertIn("Severity: High", i["body"])
        self.assertIn("Status: Queued | Type: Bug", i["body"])
        self.assertIn("Repository: https://github.com/o/r", i["body"])
        self.assertIn("`docs/workable_items.db`, item `A-1`", i["body"])
        self.assertRegex(i["body"], r"<!-- workable-item: A-1 \| sha256: [0-9a-f]{64} -->")
    # oracle: INVARIANT (idempotence/no-op property: editing a non-mirrored field leaves verify in sync and write count unchanged)
    def test_description_edit_alone_changes_nothing_in_the_mirror(self):
        f = FakeGitHub()
        db = mkdb(self.ROWS)
        c = applycfg()
        go(base("apply", db, c, "--apply"), f)
        k = sqlite3.connect(db)
        k.execute("update items set description='something else entirely'")
        k.commit()
        rc, _ = go(base("verify", db, cfgfile()), f)
        self.assertEqual(rc, 0)
        w = f.writes
        go(base("apply", db, c, "--apply"), f)
        self.assertEqual(f.writes, w)
    # oracle: SPECIFIED (the allowed-field tuple and generated description are hand-stated from the 2026-11-25 operator decision)
    def test_allowlist_and_generated_fields(self):
        self.assertEqual(payload.ALLOWED_FIELDS, ("atm_id", "type", "status", "title", "severity"))
        self.assertEqual(payload.GENERATED_FIELDS, ("description",))
        pl = payload.build({"atm_id": "A-1", "title": "t", "description": "DB TEXT", "body_md": "B"})
        self.assertEqual(pl["description"], payload.GENERATED_DESCRIPTION)
    # oracle: INVARIANT (universal property: no ghp_ token string may appear in any sent issue while sync still succeeds)
    def test_secret_in_the_db_description_cannot_leak_and_does_not_block(self):
        rows = [("A-1", "Bug", "Queued", "t", "", "token ghp_" + "a" * 36, None, None, "Issues")]
        f = FakeGitHub()
        rc, _out = go(base("apply", mkdb(rows), applycfg(), "--apply"), f)
        self.assertEqual(rc, 0)
        self.assertNotIn("ghp_", json.dumps(f.issues))
    # oracle: SPECIFIED (rc 0, create=2 and 3 not-owned items are hand-counted from the five literal rows)
    def test_real_shaped_umbrella_rows_route_unblocked_and_private_prefixes_never_sent(self):
        def body(t):
            return "## {} - {}\n\n**Status:** Queued\n\nWHAT - the question put to the operator was: {}\n".format("VSC-1", t, t)
        t1 = "operator decision 2026-09-07 #3 - Only 5 of 42 areas carry a test"
        rows = [("VSC-1", "Task", "Queued", t1, "", "WHAT - " + t1, "docs/OPERATOR-DECISIONS.md row 3", body(t1), "Issues"),
                ("VSC-2", "Task", "Queued", "second title", "", "d", None, "b", "Issues"),
                ("WSP-1", "Task", "Queued", "private", "", "private description", None, "b", "Issues"),
                ("AII-1", "Task", "Queued", "private2", "", "private description", None, "b", "Issues"),
                ("MON-1", "Task", "Queued", "private3", "", "private description", None, "b", "Issues")]
        subs = [("VSC", ".", "parent", "operator", "", "", "x")] + [(p, p.lower(), "owned", "operator", f"git@github.com:z/{p.lower()}.git", "", "x") for p in ("WSP", "AII", "MON")]
        f = FakeGitHub()
        out = io.StringIO()
        rc = cli.run(base("plan", mkdb(rows, subs), cfgfile(), "--db-repo", OR, "--json"), proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=out)
        r = json.loads(out.getvalue())
        self.assertEqual(rc, 0)
        self.assertEqual(r[0]["counts"], {"create": 2})
        self.assertEqual(r[1]["routing"]["not-owned-by-this-repo (never sent)"], 3)


