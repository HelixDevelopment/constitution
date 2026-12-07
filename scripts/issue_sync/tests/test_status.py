"""Unit tests of the offline pending-change report.

Purpose:
  Pins that the offline status counts a never-synced item as pending, counts an item
  whose content hash moved as pending, stays quiet when every leg already matches, and
  prints item ids ONLY when asked. It is the pre-commit hook's contract, so a false
  "nothing pending" would defeat the hook.

Usage:
  `python3 -m unittest discover -s scripts/issue_sync/tests -p 'test_status.py'`. No
  options.

Inputs:
  The doubles and fixtures in `issue_sync.tests_support`.

Outputs:
  `unittest`'s report; exit 0 on success.

Side-effects:
  Temporary DB files only
  no network.

Dependencies:
  `issue_sync.cli`, `issue_sync.offline_status`, `issue_sync.tests_support`.

Cross-references:
  docs/scripts/test_status.md
  docs/scripts/offline_status.md
  Constitution.md
  11.4.300(E).
"""
import io
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))
from issue_sync import cli, offline_status
from issue_sync.tests_support import (
    PROVEN,
    FakeGitHub,
    applycfg,
    cfgfile,
    mkdb,
)

ROWS = [("A-1", "Bug", "Queued", "first", "High", "first description text here ok", None, None, "Issues")]

class T(unittest.TestCase):
    # oracle: SPECIFIED (the expected counts and id list are hand-written from the stated
    # contract -- never-synced counts as pending, a moved content hash counts as pending,
    # every leg matching stays quiet -- so no expected value is read back from
    # offline_status itself)
    def test_pending_until_applied_then_clean(self):
        db = mkdb(ROWS)
        self.assertEqual(offline_status.status(db)["pending"], 1)
        c = applycfg()
        f = FakeGitHub()
        cli.run(["apply", "--apply", "--db", db, "--config", c, "--target", "github.com/o/r", "--owner-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=io.StringIO())
        self.assertEqual(offline_status.status(db), {"items": 1, "legs": 1, "pending": 0})
        import sqlite3
        k = sqlite3.connect(db)
        k.execute("update items set title='changed'")
        k.commit()
        self.assertEqual(offline_status.status(db, ids=True)["ids"], ["A-1"])
    # oracle: INVARIANT (the status path must issue zero transport calls for any input -- a
    # universal safety property observed on the FakeGitHub double this test owns, so the
    # silence cannot be satisfied by the code agreeing with itself; the rc=1 half is the
    # specified pending-exit-code contract value)
    def test_cli_status_makes_no_network_call_and_exit_codes(self):
        db = mkdb(ROWS)
        f = FakeGitHub()
        out = io.StringIO()
        rc = cli.run(["status", "--db", db, "--config", cfgfile(), "--owner-repo", "github.com/o/r"], proven_hosts=PROVEN, transport_factory=lambda v, h: f, out=out)
        self.assertEqual((rc, f.calls), (1, []))
if __name__ == "__main__":
    unittest.main()
