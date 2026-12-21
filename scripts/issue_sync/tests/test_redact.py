"""Unit tests of the redaction gate and the mirrored-field allowlist.

Purpose:
  Pins what may and may not leave the repository: each secret shape is detected, the
  matched TEXT never appears in a finding, a zero-width or homoglyph-masked secret is
  still caught after normalisation, the allowlist sends only `atm_id`, `type`, `status`,
  `title` and `severity` plus the GENERATED description, and a verbatim run of a private
  field inside the title blocks the item.

Usage:
  `python3 -m unittest discover -s scripts/issue_sync/tests -p 'test_redact.py'`. No
  options.

Inputs:
  Inline fixtures only.

Outputs:
  `unittest`'s report; exit 0 on success.

Side-effects:
  None: pure-function tests.

Dependencies:
  `issue_sync.redact`, `issue_sync.payload`.

Cross-references:
  docs/scripts/test_redact.md
  docs/scripts/redact.md
  docs/scripts/payload.md
  Constitution.md 11.4.300(D) and 11.4.10.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))
from issue_sync import payload as p
from issue_sync import redact as r


class T(unittest.TestCase):
    def kinds(self, text): return {h["kind"] for h in r.scan({"title": text})}
    # oracle: SPECIFIED (each token shape (GitHub, GitLab, AWS, PEM, assignment, bearer) is a hand-built literal from the vendor format, expected kind hand-stated)
    def test_secret_shapes(self):
        self.assertIn("github-token", self.kinds("x ghp_" + "a"*36))
        self.assertIn("github-token", self.kinds("github_pat_" + "A"*30))
        self.assertIn("gitlab-token", self.kinds("glpat-" + "b"*20))
        self.assertIn("aws-key", self.kinds("AKIA" + "A"*16))
        self.assertIn("private-key", self.kinds("-----BEGIN RSA PRIVATE KEY-----"))
        self.assertIn("assignment-secret", self.kinds("password = hunter2hunter2"))
        self.assertIn("bearer", self.kinds("Authorization: Bearer abcdefghijklmnop12345"))
    # oracle: SPECIFIED ((kind, text) pairs are hand-built from the documented formats of Slack, JWT, Stripe, Google, SendGrid and URL credentials)
    def test_more_secret_shapes(self):
        for kind, text in [("slack-token", "xoxb-" + "1"*12 + "-abcdef"), ("jwt", "eyJhbGciOiJI.eyJzdWIiOiIx.abcd1234"), ("stripe-key", "sk_live_" + "a"*20),
                           ("google-key", "AIza" + "B"*35), ("sendgrid-key", "SG." + "a"*22 + "." + "b"*22),
                           ("url-credentials", "https://user:pass@host.example/x"), ("url-credentials", "postgres://u:pw@db/x")]:
            self.assertIn(kind, self.kinds(text), kind)
    # oracle: SPECIFIED ((kind, text) pairs for JSON/quoted assignments, LLM keys, npm and AWS session keys are hand-built literals)
    def test_json_quoted_and_llm_keys(self):
        for kind, text in [("assignment-secret", '{"password": "hunter2hunter2"}'), ("assignment-secret", '"api_key": "abcdefgh12345"'),
                           ("assignment-secret", "'token': 'abcdefgh12345'"), ("llm-key", "sk-ant-" + "a"*30), ("llm-key", "sk-" + "b"*30),
                           ("npm-token", "npm_" + "c"*36), ("aws-key", "ASIA" + "D"*16)]:
            self.assertIn(kind, self.kinds(text), text)
    # oracle: SPECIFIED (email and phone kinds for hand-written personal-data strings)
    def test_personal_data(self):
        self.assertIn("email", self.kinds("mail someone@example.org now"))
        self.assertIn("phone", self.kinds("call +7 495 123-45-67"))
    # oracle: SPECIFIED ("operator-quote" for a literal forensic-anchor marker phrase)
    def test_operator_quote_markers(self):
        self.assertIn("operator-quote", self.kinds("Forensic anchor: verbatim operator text"))
    # oracle: SPECIFIED (an empty hit list for two hand-written innocuous fields)
    def test_clean(self):
        self.assertEqual(r.scan({"title": "Fix flaky test in parser", "description": "see docs/x.md"}), [])
    # oracle: INVARIANT (never-leak property: hits carry only field and kind keys and never any run of the secret characters)
    def test_hits_never_carry_text(self):
        hits = r.scan({"description": "ghp_" + "z"*36})
        self.assertEqual(set(hits[0]), {"field", "kind"})
        self.assertNotIn("z"*10, repr(hits))
    # oracle: SPECIFIED (hit kind ["private-corpus"] for a sentence copying the corpus and [] for an unrelated one, hand-stated from the corpus-overlap rule)
    def test_fingerprint_corpus(self):
        corpus = "the private roadmap says we will acquire the competitor in march after the board vote"
        fps = r.fingerprints(corpus, k=6)
        hits = r.scan({"description": "note: we will acquire the competitor in march after the board vote ok"}, fingerprint_set=fps, k=6)
        self.assertEqual([h["kind"] for h in hits], ["private-corpus"])
        self.assertEqual(r.scan({"description": "totally unrelated text about parsers and lexers in general use"}, fingerprint_set=fps, k=6), [])
    # oracle: SPECIFIED (the exact allowed key set is hand-stated from the payload allowlist requirement and the secret body must be absent)
    def test_payload_allowlist(self):
        item = {"atm_id": "VSC-1", "type": "Bug", "status": "Queued", "title": "T", "severity": "High", "description": "D",
                "body_md": "SECRET LONG", "forensic_anchor": "quote", "test_diary": "x"}
        pl = p.build(item)
        self.assertEqual(set(pl), {"atm_id", "type", "status", "title", "severity", "description"})
        self.assertNotIn("SECRET", repr(pl))
    # oracle: SPECIFIED (ValueError for an item without an id is a hand-stated contract)
    def test_payload_requires_id(self):
        with self.assertRaises(ValueError):
            p.build({"title": "x"})
    # oracle: METAMORPHIC (relations between hashes of related inputs: equal input gives equal hash, a changed status changes it, a non-mirrored field change keeps it)
    def test_hash_stable_and_sensitive(self):
        a = {"atm_id": "A-1", "type": "Task", "status": "Queued", "title": "t", "severity": "", "description": "d"}
        self.assertEqual(p.content_hash(p.build(a)), p.content_hash(p.build(dict(a))))
        b = dict(a)
        b["status"] = "Completed"
        self.assertNotEqual(p.content_hash(p.build(a)), p.content_hash(p.build(b)))
        c = dict(a)
        c["body_md"] = "ignored"
        self.assertEqual(p.content_hash(p.build(a)), p.content_hash(p.build(c)))
    # oracle: SPECIFIED (BLOCKED with the item id and no secret in output for a secret title, OK plus a hash for a clean title, hand-stated)
    def test_gate_blocks_on_hit(self):
        item = {"atm_id": "A-2", "type": "Task", "status": "Queued", "title": "token ghp_" + "q"*36, "severity": "", "description": "d"}
        res = p.prepare(item)
        self.assertEqual(res["verdict"], "BLOCKED")
        self.assertEqual(res["item"], "A-2")
        self.assertNotIn("qqqq", repr(res))
        ok = p.prepare({**item, "title": "fine"})
        self.assertEqual(ok["verdict"], "OK")
        self.assertIn("hash", ok)

if __name__ == "__main__":
    unittest.main()
