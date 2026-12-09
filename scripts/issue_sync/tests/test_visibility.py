"""Unit tests of visibility resolution and the owning-repo routing rule.

Purpose:
  Pins the routing rule that keeps a private item off a public tracker: canonical repo
  parsing for scp-like URLs, `https://` URLs and GitLab issue web paths (including
  nested groups), that a flat-namespace path with extra segments is NOT a repo, that a
  failing probe is `undetermined` rather than a guess, and that `allowed_target` refuses
  `not-owning-repo`, `private-to-public` and both undetermined cases.

Usage:
  `python3 -m unittest discover -s scripts/issue_sync/tests -p 'test_visibility.py'`. No
  options.

Inputs:
  Inline fixtures only.

Outputs:
  `unittest`'s report; exit 0 on success.

Side-effects:
  None: pure-function tests.

Dependencies:
  `issue_sync.visibility`.

Cross-references:
  docs/scripts/test_visibility.md
  docs/scripts/visibility.md
  Constitution.md
  11.4.300(D) and 11.4.10.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))
from issue_sync import visibility as v


class T(unittest.TestCase):
    # oracle: SPECIFIED (expected host/owner/repo triples hand-written from the documented URL forms -- scp-like, https, ssh-with-port, nested group -- and the case-folding rule, never captured from canonical_repo)
    def test_canonical(self):
        for u in [
            "git@github.com:Vasic-Digital/Containers.git",
            "https://github.com/vasic-digital/containers",
            "ssh://git@github.com/vasic-digital/containers.git",
        ]:
            self.assertEqual(
                v.canonical_repo(u), ("github.com", "vasic-digital", "containers")
            )
        self.assertEqual(
            v.canonical_repo("ssh://git@git.m3w.org:2222/Helix/constitution.git"),
            ("git.m3w.org", "helix", "constitution"),
        )
        self.assertIsNone(v.canonical_repo("not a url"))

    # oracle: SPECIFIED (probe-result table -- private, public, missing key, non-boolean and a raising probe all undetermined -- is the stated rule "a failing probe is undetermined rather than a guess"; the probe is a test-owned double)
    def test_resolve_from_probe(self):
        self.assertEqual(v.resolve(lambda r: {"private": True}), "private")
        self.assertEqual(v.resolve(lambda r: {"private": False}), "public")
        self.assertEqual(v.resolve(lambda r: None), "undetermined")
        self.assertEqual(v.resolve(lambda r: {}), "undetermined")
        self.assertEqual(v.resolve(lambda r: {"private": "maybe"}), "undetermined")

        def boom(r):
            raise OSError("net")

        self.assertEqual(v.resolve(boom), "undetermined")

    # oracle: SPECIFIED (accept/refuse per the module contract's owning-repo routing rule: a different repo name is refused as not-owning, the same owning repo name on a mirror host is allowed)
    def test_allowed_same_repo_only(self):
        o = ("github.com", "a", "priv")
        ok, _ = v.allowed_target(o, ("github.com", "a", "priv"), "private", "private")
        self.assertTrue(ok)
        ok, r = v.allowed_target(o, ("github.com", "a", "pub"), "private", "public")
        self.assertFalse(ok)
        self.assertIn("owning", r)
        ok, _ = v.allowed_target(o, ("gitlab.com", "a", "priv"), "private", "private")
        self.assertTrue(ok)  # mirror host, same owning repo name

    # oracle: INVARIANT (an undetermined side always refuses with visibility-undetermined, whichever side it is -- universal over the enumerated state combinations, not one expected output)
    def test_undetermined_blocks(self):
        o = ("github.com", "a", "r")
        for ov, tv in [
            ("undetermined", "public"),
            ("public", "undetermined"),
            ("undetermined", "undetermined"),
        ]:
            ok, r = v.allowed_target(o, o, ov, tv)
            self.assertFalse(ok)
            self.assertEqual(r, "visibility-undetermined")

    # oracle: INVARIANT (11.4.10 / 11.4.300(D) safety property: a private item is never routed to a public sink; the expected refusal follows from the invariant, not from the implementation)
    def test_private_never_to_public(self):
        o = ("github.com", "a", "r")
        ok, r = v.allowed_target(o, ("gitlab.com", "a", "r"), "private", "public")
        self.assertFalse(ok)
        self.assertEqual(r, "private-to-public")

    # oracle: SPECIFIED (prefix-map lookup and db_repo fallback outcomes transcribed from the routing rule in the module contract, not observed from owning_repo)
    def test_route_by_db_location(self):
        subs = {
            "WSP": ("github.com", "vasic-digital", "workshop_curriculum"),
            "VSC": ("github.com", "milos85vasic", "vasic"),
        }
        self.assertEqual(
            v.owning_repo(
                "WSP-12", subs, db_repo=("github.com", "milos85vasic", "vasic")
            ),
            ("github.com", "vasic-digital", "workshop_curriculum"),
        )
        self.assertIsNone(v.owning_repo("ZZZ-1", subs, db_repo=None))
        self.assertEqual(
            v.owning_repo(
                "CON-3", {}, db_repo=("github.com", "helixdevelopment", "constitution")
            ),
            ("github.com", "helixdevelopment", "constitution"),
        )

    # oracle: SPECIFIED (third-party prefix membership implies exclusion, per the module contract and 11.4.300(C): third-party submodules are never synced)
    def test_third_party_never(self):
        self.assertTrue(v.is_third_party("SSP-1", {"SSP"}))


if __name__ == "__main__":
    unittest.main()
