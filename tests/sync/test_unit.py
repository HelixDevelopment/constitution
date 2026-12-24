#!/usr/bin/env python3
"""tests/sync/test_unit.py -- UNIT tests of scripts/sync/sync_all_upstreams.py (pure functions only).

Run: python3 -I tests/sync/test_unit.py   (exit 0 all pass, 1 a failure). SYNC_ENGINE_PY overrides the
engine file (used by the mutation harness). No git repository is created here; the git-backed layers are
covered by tests/sync/test_integration.sh and the other suites.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import importlib.util
import json
import os
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
import sys
import unittest
from typing import Any

_GE_VARS = (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_PREFIX",
    "GIT_COMMON_DIR",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_NAMESPACE",
    "GIT_SHALLOW_FILE",
    "GIT_GRAFT_FILE",
    "GIT_REPLACE_REF_BASE",
    "GIT_NO_REPLACE_OBJECTS",
    "GIT_QUARANTINE_PATH",
    "GIT_INTERNAL_SUPER_PREFIX",
)
for _ge_v in _GE_VARS:
    _ge_os.environ.pop(_ge_v, None)

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.environ.get("SYNC_ENGINE_PY") or os.path.join(
    HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py"
)
spec = importlib.util.spec_from_file_location("sync_engine", ENGINE)
# spec_from_file_location is typed Optional; a failure here means ENGINE vanished,
# which must fail loudly at import rather than surface as an AttributeError later.
assert spec is not None and spec.loader is not None, f"cannot load engine from {ENGINE}"
E = importlib.util.module_from_spec(spec)
spec.loader.exec_module(E)
SHA = "a" * 40
total = SHA + "^{commit}"  # the exact object name of SHA (review round 12)


def fake_runner(result):
    """A real Runner whose ONE spawn point (proc_run_git) is replaced by a canned (kind, code, out, err)."""
    E.proc_run_git = lambda git_bin, repo, args, env, limit, level=1, _r=result: (
        E.check_git_args(args) and _r
    )
    return E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600)


class AllowList(unittest.TestCase):
    def ok(self, *a):
        self.assertTrue(E.check_git_args(list(a)))

    def bad(self, *a):
        with self.assertRaises(E.GitRefused):
            E.check_git_args(list(a))

    # oracle: SPECIFIED (accept/refuse verdicts per git argv shape are hand-stated from the allow-list policy (closed shapes, never prune/force/push); not computed by check_git_args)
    def test_fetch_shapes(self):
        # the ONE engine-owned shape (F1): explicit remote-tracking refspec, --refmap=, never prune
        self.ok(*E.fetch_args("origin", False))
        self.ok(*E.fetch_args("github_helix", True))
        self.ok(*E.fetch_args("team/mirror", False))
        base = E.fetch_args("origin", False)
        self.assertIn("--no-prune", base)
        self.assertIn("--no-prune-tags", base)
        self.assertIn("--refmap=", base)
        self.assertEqual(base[-1], "+refs/heads/*:refs/remotes/origin/*")
        self.bad("fetch", "origin")
        self.bad(
            "fetch", "--prune", "--no-recurse-submodules", "--", "origin"
        )  # the old, config-inheriting shape
        self.bad(
            "fetch", "--prune", "--no-recurse-submodules", "--tags", "--", "origin"
        )
        self.bad(
            *(base[:-1] + ["+refs/heads/*:refs/heads/*"])
        )  # a mirror refspec into the local namespace
        self.bad(
            *(base[:-1] + ["+refs/heads/*:refs/remotes/other/*"])
        )  # another remote's namespace
        self.bad(*(base[:1] + ["--prune"] + base[1:]))
        self.bad(*([x for x in base if x != "--no-prune"]))
        self.bad(*([x for x in base if x != "--refmap="]))
        self.bad(*([x for x in base if x != "--no-tags"]))
        self.bad(*(base + ["+refs/tags/*:refs/tags/*"]))  # a forced tag refspec
        self.bad(*(base[:1] + ["--force"] + base[1:]))
        self.bad(*(base[:1] + ["--depth=1"] + base[1:]))
        self.bad(*(base[:1] + ["--upload-pack=sh"] + base[1:]))
        for r in (
            "-oops",
            "ext::sh -c id",
            "a/..",
            "a/./b",
            "x.lock",
            "a//b",
            "",
            "a*",
        ):
            self.bad(*E.fetch_args(r, False))

    # oracle: SPECIFIED (required -c safety settings and argv prefix/suffix are hand-listed from the hardening requirement, not produced by the code)
    def test_safe_config_on_every_call(self):
        cmd = E.git_argv("/usr/bin/git", "/r", ["status"])
        self.assertEqual(cmd[:3], ["/usr/bin/git", "-C", "/r"])
        pairs = {cmd[i + 1] for i, x in enumerate(cmd) if x == "-c"}
        for kv in (
            "core.hooksPath=/dev/null",
            "core.fsmonitor=false",
            "submodule.recurse=false",
            "gc.auto=0",
            "maintenance.auto=false",
            "fetch.prune=false",
            "fetch.pruneTags=false",
        ):
            self.assertIn(kv, pairs)
        self.assertEqual(cmd[-2:], ["--no-optional-locks", "status"])

    # oracle: SPECIFIED (accept/refuse verdicts per git argv shape are hand-stated from the allow-list policy (closed shapes, never prune/force/push); not computed by check_git_args)
    def test_transport_helper_refused_everywhere(self):
        # the "::" rule on its own: these shapes pass every other check, so only that rule refuses them
        self.ok("config", "--get", "x:y")
        self.bad("config", "--get", "x::y")
        self.bad("config", "--get", "remote.ext::sh.url")
        self.bad("cat-file", "-e", "ext::sh")
        self.bad(
            "cat-file", "-e", SHA
        )  # cat-file left the allow-list in round 3: presence is rev-parse --verify

    # oracle: SPECIFIED (accept/refuse verdicts per git argv shape are hand-stated from the allow-list policy (closed shapes, never prune/force/push); not computed by check_git_args)
    def test_forced_refspec_refused_where_a_shape_is_open(self):
        # review round 13 (mutant M01): every non-fetch shape is closed now except config --get/--get-regexp, so a
        # leading '+' reaches the '+' rule ONLY through config; these pass every other check, the '+' rule refuses
        self.ok("config", "--get", "x.y")
        self.bad("config", "--get", "+refs/heads/*:refs/heads/*")
        self.bad("config", "--get-regexp", "+x")

    # oracle: SPECIFIED (expected tuple is a literal copy of the input argv, written by hand)
    def test_check_returns_the_checked_tuple(
        self,
    ):  # proc_run_git builds the command from the CHECKED value
        self.assertEqual(
            E.check_git_args(["rev-parse", "--show-toplevel"]),
            ("rev-parse", "--show-toplevel"),
        )

    # oracle: SPECIFIED (accept/refuse verdicts per git argv shape are hand-stated from the allow-list policy (closed shapes, never prune/force/push); not computed by check_git_args)
    def test_writes_exact(self):
        self.ok("merge", "--ff-only", total)
        self.bad("merge", total)
        for flag in (
            "--ff",
            "--no-ff",
            "--squash",
            "--commit",
            "--no-commit",
        ):  # R1 shape: --ff is not --ff-only
            self.bad("merge", flag, total)
        self.bad("merge", "--ff-only", "-s", "ours", total)
        self.bad("merge", "--ff-only", "origin/main")
        self.ok("checkout", "--quiet", "--detach", total)
        self.bad("checkout", "-f", total)
        self.bad("checkout", "--quiet", "--detach", "--force", total)
        self.bad("checkout", "--quiet", "--detach", "main")
        self.ok("add", "--", "libs/a")
        self.bad("add", "-A")
        self.bad("add", "--", "../x")
        self.bad("add", "--", "/abs")
        self.bad("add", "--", "-x")

    # oracle: SPECIFIED (accept/refuse verdicts per git argv shape are hand-stated from the allow-list policy (closed shapes, never prune/force/push); not computed by check_git_args)
    def test_forbidden_subcommands(self):
        for s in (
            "push",
            "reset",
            "rebase",
            "commit",
            "clean",
            "update-ref",
            "filter-branch",
            "branch",
            "tag",
            "switch",
            "submodule",
            "gc",
            "pull",
            "remote-ext",
            "send-pack",
            "stash",
            "restore",
            "worktree",
        ):
            self.bad(s)

    # oracle: SPECIFIED (accept/refuse verdicts per git argv shape are hand-stated from the allow-list policy (closed shapes, never prune/force/push); not computed by check_git_args)
    def test_read_only_shapes(self):
        self.ok("rev-parse", "--verify", "-q", "HEAD^{commit}")
        self.bad(
            "rev-parse", "HEAD"
        )  # round 12: the closed set of rev-parse shapes (no bare names)
        self.ok("ls-files", "-s", "-z")
        self.ok("symbolic-ref", "-q", "HEAD")
        self.bad(
            "symbolic-ref", "--short", "-q", "HEAD"
        )  # round 11 (RV10-1): --short disambiguates (heads/dev)
        self.bad("symbolic-ref", "HEAD", "refs/heads/x")
        self.ok("config", "--get", "remote.origin.url")
        self.bad("config", "remote.origin.url", "x")
        self.bad("config", "--unset", "x")
        self.ok("remote")
        self.bad("remote", "add", "x", "y")
        self.bad("rev-parse", "--git-dir=/x")
        self.bad("status", "--force")

    # oracle: SPECIFIED (accept/refuse verdicts per git argv shape are hand-stated from the allow-list policy (closed shapes, never prune/force/push); not computed by check_git_args)
    def test_injection_shapes(self):
        self.bad("rev-parse", "a\nb")
        self.bad("rev-parse", "+x")
        self.bad()


class TypedAnswer(
    unittest.TestCase
):  # review round 2, I-1: no answer is never "nothing there"
    # oracle: SPECIFIED (answered/why/unresolved labels per canned (kind,code) result are hand-written from the typed-answer rule that only declared exit statuses are answers)
    def test_declared_statuses_only(self):
        for res, ok, answered in (
            (("exit", 0, "x", ""), (0,), True),
            (("exit", 1, "", ""), (0, 1), True),
            (("exit", 1, "", ""), (0,), False),
            (("exit", 128, "", ""), (0, 1), False),
            (("exit", 129, "", ""), (0, 1), False),
            (("exit", 77, "", ""), (0,), False),
            (("signal", 9, "", ""), (0, 1), False),
            (("signal", 15, "", ""), (0,), False),
            (("exit", 137, "", ""), (0, 1), False),
            (("timeout", None, "", ""), (0,), False),
            (("not-runnable", None, "", "x"), (0,), False),
        ):
            r = fake_runner(res)
            g = r.run("/r", ["status"], ok=ok)
            self.assertEqual(g.answered, answered, (res, ok))
            if not answered:
                self.assertTrue(r.unresolved_for("/r"), (res, ok))
                self.assertIsNone(g.text())
            else:
                self.assertEqual(r.unresolved_for("/r"), [])

    # oracle: SPECIFIED (answered/why/unresolved labels per canned (kind,code) result are hand-written from the typed-answer rule that only declared exit statuses are answers)
    def test_why_classes(self):
        cases = (
            (("signal", 9, "", ""), "signal:9"),
            (("exit", 128, "", ""), "rc:128"),
            (("timeout", None, "", ""), "timeout"),
            (("not-runnable", None, "", ""), "not-runnable"),
        )
        for res, why in cases:
            r = fake_runner(res)
            self.assertEqual(r.run("/r", ["status"], ok=(0,)).why, why)
            self.assertEqual(r.unresolved_for("/r"), ["status:" + why])

    # oracle: SPECIFIED (answered/why/unresolved labels per canned (kind,code) result are hand-written from the typed-answer rule that only declared exit statuses are answers)
    def test_shape(self):  # n-5: an rc-0 answer of the wrong shape is no answer
        r = fake_runner(("exit", 0, "", ""))
        g = r.run(
            "/r",
            ["rev-parse", "--verify", "-q", "HEAD^{commit}"],
            ok=(0, 1),
            want=E.SHA_RE,
        )
        self.assertFalse(g.answered)
        self.assertEqual(r.unresolved_for("/r"), ["rev-parse:malformed-output"])

    # oracle: SPECIFIED (answered/why/unresolved labels per canned (kind,code) result are hand-written from the typed-answer rule that only declared exit statuses are answers)
    def test_network_timeout_is_the_remotes_state(self):
        r = fake_runner(("timeout", None, "", ""))
        g = r.run("/r", E.fetch_args("origin", False), ok=(0, 1, 128), network=True)
        self.assertEqual((g.answered, g.why), (False, "timeout"))
        self.assertEqual(r.unresolved_for("/r"), [])
        r = fake_runner(("signal", 9, "", ""))
        r.run("/r", E.fetch_args("origin", False), ok=(0, 1, 128), network=True)
        self.assertEqual(r.unresolved_for("/r"), ["fetch:signal:9"])

    # oracle: SPECIFIED (answered/why/unresolved labels per canned (kind,code) result are hand-written from the typed-answer rule that only declared exit statuses are answers)
    def test_deadline_and_refused(self):
        r = fake_runner(("exit", 0, "", ""))
        r.deadline = E.time.monotonic() - 1
        self.assertEqual(r.run("/r", ["status"], ok=(0,)).why, "deadline")
        r = fake_runner(("exit", 0, "", ""))
        self.assertEqual(r.run("/r", ["push"], ok=(0,)).why, "refused")
        self.assertEqual(r.unresolved_for("/r"), ["push:refused"])

    # oracle: SPECIFIED (a push must raise GitRefused and a status on a missing git binary must say not-runnable, stated from the choke-point requirement)
    def test_choke_point_refuses_before_spawning(self):
        import importlib.util as iu

        sp = iu.spec_from_file_location("sync_engine_fresh", ENGINE)
        assert sp is not None and sp.loader is not None, (
            f"cannot load engine from {ENGINE}"
        )
        F = iu.module_from_spec(sp)
        sp.loader.exec_module(F)
        with self.assertRaises(
            F.GitRefused
        ):  # refused before any Popen, so no OSError for a missing git
            F.proc_run_git("/nonexistent/git", "/", ["push"], {}, 1)
        self.assertEqual(
            F.proc_run_git("/nonexistent/git", "/", ["status"], {}, 1)[0],
            "not-runnable",
        )

    # oracle: SPECIFIED (a stand-in git that SIGKILLs itself must be reported as signal 9; the OS delivers the real signal, the expectation is hand-stated)
    def test_signal_is_reported_as_a_signal(
        self,
    ):  # review round 3: own mutant M62 survived without this
        # a stand-in "git" that kills itself with SIGKILL (it is our own child, in its own session): the spawn
        # point must say "signal 9", never an exit status, and the Runner must name it signal:9 (no answer)
        import importlib.util as iu
        import shutil
        import tempfile

        sp = iu.spec_from_file_location("sync_engine_sig", ENGINE)
        assert sp is not None and sp.loader is not None, (
            f"cannot load engine from {ENGINE}"
        )
        F = iu.module_from_spec(sp)
        sp.loader.exec_module(F)
        d = tempfile.mkdtemp(prefix="sync_unit_sig.")
        try:
            fake = os.path.join(d, "git")
            with open(fake, "w", encoding="utf-8") as fh:
                fh.write("#!/bin/sh\nkill -9 $$\n")
            os.chmod(fake, 0o700)
            kind, code, _, _ = F.proc_run_git(
                fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 10
            )
            self.assertEqual((kind, code), ("signal", 9))
            r = F.Runner(fake, 10, F.time.monotonic() + 600)
            r.env = {"PATH": "/usr/bin:/bin"}
            res = r.run(d, ["status"], ok=(0,))
            self.assertFalse(res.answered)
            self.assertEqual(res.why, "signal:9")
        finally:
            shutil.rmtree(d)  # made by mkdtemp above


class Redaction(unittest.TestCase):
    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_userinfo(self):
        self.assertEqual(
            E.redact("https://user:s3cret@github.com/o/r.git"),
            "https://github.com/o/r.git",
        )
        self.assertEqual(
            E.redact("fatal: https://x-access-token:abc@host/r"),
            "fatal: https://host/r",
        )

    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_tokens(self):
        t = E.redact("token ghp_ABCDEFGHIJKLMNOPQRSTUVWXYZ0123 and glpat-abcdEFGH1234")
        self.assertNotIn("ghp_ABC", t)
        self.assertNotIn("glpat-abcd", t)
        self.assertIn("[REDACTED]", t)

    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_control_chars(self):
        self.assertEqual(E.redact("a\x1b[31mb"), "a?[31mb")

    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_negative_control(self):
        self.assertEqual(E.redact("git@github.com:o/r.git"), "git@github.com:o/r.git")
        self.assertEqual(
            E.redact("https://github.com/o/r.git"), "https://github.com/o/r.git"
        )
        self.assertEqual(E.redact("plain text, no url"), "plain text, no url")

    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_structural_userinfo(
        self,
    ):  # review round 2, S-1: '@' and spaces inside the userinfo
        for url, secret in (
            ("https://u:p@ss@host/r.git", "ss@"),
            ("https://u:pa ss@host/r.git", "pa ss"),
            ("https://u:a@b@c@host/r", "a@b"),
            ("ssh://u:x y@z@host:22/r", "x y"),
            ("fatal: https://tok@host/r and http://u2:p2@h2/x", "p2"),
            ("https://user:ghp_ABCDEFGHIJKLMNOP@host/o/r", "ghp_"),
            ("HTTPS://U:P@HOST/r", "U:P"),
            ("git+ssh://u:p@h/r", "u:p"),
            ("https://u:p%40q@host/r", "p%40q"),
        ):
            out = E.redact(url)
            self.assertNotIn(secret, out, url)
            self.assertNotIn("@host", out.replace("@h2", ""), url)
        self.assertEqual(E.redact("https://u:p@ss@host/r.git"), "https://host/r.git")
        self.assertEqual(
            E.redact("a https://h/x\nb https://u:p@h/y"), "a https://h/x\nb https://h/y"
        )
        self.assertEqual(
            E.redact(E.redact("https://u:p@ss@host/r.git")), "https://host/r.git"
        )  # idempotent

    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_token_in_path(
        self,
    ):  # review round 2, K12 shape: a token in the URL PATH, not in the userinfo
        self.assertNotIn(
            "ghp_",
            E.redact("fatal: unable to access 'https://host/ghp_ABCDEFGHIJKL/r.git/'"),
        )

    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_report_backstop(self):
        hits = []
        rep = E.redact_report(
            {
                "a": "https://u:p@h/r",
                "_raw": "secret",
                "b": ["ok", "glpat-ABCDEFGH"],
                "c": 3,
            },
            "report",
            hits,
        )
        self.assertEqual(rep, {"a": "https://h/r", "b": ["ok", "[REDACTED]"], "c": 3})
        self.assertEqual(hits, ["report.a", "report.b[1]"])
        hits = []
        E.redact_report({"a": "x\x1by", "b": "https://h/r"}, "report", hits)
        self.assertEqual(
            hits, []
        )  # control characters are not a credential: no backstop hit


class Classification(unittest.TestCase):
    # oracle: SPECIFIED (expected classes/values for small pure helpers are hand-stated literals from the documented semantics)
    def test_classify(self):
        self.assertEqual(E.classify(0, 0), "equal")
        self.assertEqual(E.classify(0, 3), "behind")
        self.assertEqual(E.classify(2, 0), "ahead")
        self.assertEqual(E.classify(1, 1), "diverged")

    # oracle: SPECIFIED (expected classes/values for small pure helpers are hand-stated literals from the documented semantics)
    def test_pick_newest_linear(self):
        order = ["a", "b", "c"]

        def anc(x, y):
            return order.index(x) <= order.index(y)

        self.assertEqual(E.pick_newest(["a", "c", "b"], anc), "c")
        self.assertEqual(E.pick_newest(["b"], anc), "b")
        self.assertIsNone(E.pick_newest([], anc))

    # oracle: SPECIFIED (expected classes/values for small pure helpers are hand-stated literals from the documented semantics)
    def test_pick_newest_diverged(self):
        self.assertIsNone(E.pick_newest(["x", "y"], lambda a, b: a == b))

    # oracle: SPECIFIED (expected classes/values for small pure helpers are hand-stated literals from the documented semantics)
    def test_own_org(self):
        orgs = E.DEFAULT_OWN_ORGS
        self.assertTrue(
            E.is_own_org("git@github.com:HelixDevelopment/HelixConstitution.git", orgs)
        )
        self.assertTrue(E.is_own_org("https://gitlab.com/vasic-digital/x.git", orgs))
        self.assertTrue(E.is_own_org("file:///s/remotes/helixdevelopment/a.git", orgs))
        self.assertFalse(
            E.is_own_org("https://github.com/ggml-org/llama.cpp.git", orgs)
        )
        self.assertFalse(
            E.is_own_org("https://github.com/other/HelixDevelopment.git", orgs)
        )

    # oracle: SPECIFIED (expected classes/values for small pure helpers are hand-stated literals from the documented semantics)
    def test_safe_relpath(self):
        self.assertTrue(E.safe_relpath("a/b"))
        for p in ("", "-a", "/a", "a/../b", "a//b", ".", "a\\b"):
            self.assertFalse(E.safe_relpath(p), p)

    # oracle: SPECIFIED (expected classes/values for small pure helpers are hand-stated literals from the documented semantics)
    def test_clamp_jobs(self):
        self.assertEqual(E.clamp_jobs(None, 16), 4)
        self.assertEqual(E.clamp_jobs(100, 64), 8)
        self.assertEqual(E.clamp_jobs(3, 1), 1)
        self.assertEqual(E.clamp_jobs(None, None), 1)

    # oracle: METAMORPHIC (hash equality under change of volatile fields only and inequality under a real field change, a relation between related inputs)
    def test_canonical_ignores_volatile(self):
        a = {
            "started": "1",
            "run_id": "x",
            "repos": [{"path": ".", "fetch_error": "e1"}],
            "v": 1,
        }
        b = {
            "started": "2",
            "run_id": "y",
            "repos": [{"path": ".", "fetch_error": "e2"}],
            "v": 1,
        }
        c = {
            "started": "2",
            "run_id": "y",
            "repos": [{"path": ".", "fetch_error": "e2"}],
            "v": 2,
        }
        self.assertEqual(E.canonical_sha256(a), E.canonical_sha256(b))
        self.assertNotEqual(E.canonical_sha256(a), E.canonical_sha256(c))

    # oracle: SPECIFIED (blocker-reason lists for hand-built records are stated from the reason policy, with negative controls asserting absent reasons)
    def test_reasons(self):
        rec = {
            "kind": "root",
            "initialised": True,
            "dirty": True,
            "in_progress": ["MERGE_HEAD"],
            "branch": "dev",
            "remotes": [{"name": "o", "state": "unreachable"}],
            "upstream_state": "upstreams-diverged",
        }
        rs = E.reasons_for(rec, False, "main")
        for want in (
            "dirty-tree",
            "in-progress:MERGE_HEAD",
            "unreachable:o",
            "upstreams-diverged",
            "root-not-on-main",
        ):
            self.assertIn(want, rs)
        sub = {
            "kind": "submodule",
            "initialised": False,
            "pin": {"state": "uninitialised"},
        }
        self.assertEqual(E.reasons_for(sub, False, "main"), [])
        self.assertEqual(E.reasons_for(sub, True, "main"), ["pin-uninitialised"])

    # oracle: SPECIFIED (blocker-reason lists for hand-built records are stated from the reason policy, with negative controls asserting absent reasons)
    def test_reasons_new_blockers(self):
        rec = {
            "kind": "submodule",
            "initialised": True,
            "ignored_clobber": ["secret.env"],
            "gitlink_modified": ["libs/a"],
            "remotes": [],
        }
        rs = E.reasons_for(rec, False, "main")
        self.assertIn("ignored-file-would-be-overwritten", rs)
        self.assertIn("gitlink-modified:libs/a", rs)
        self.assertIn(
            "head-unreadable",
            E.reasons_for(
                {
                    "kind": "submodule",
                    "initialised": True,
                    "remotes": [],
                    "head_unreadable": True,
                },
                False,
                "main",
            ),
        )

    # oracle: SPECIFIED (hand-listed mapping of canned git outputs to head/branch/failure labels from the spec that only well-formed answers count)
    def test_read_head_only_a_full_object_id(
        self,
    ):  # F3: empty, odd or failed output is never a head
        sha = "0123456789abcdef0123456789abcdef01234567"
        self.assertEqual(
            E.read_head(fake_runner(("exit", 0, sha + "\n", "")), "/r"), sha
        )
        for res in (
            ("exit", 0, "", ""),
            ("exit", 0, "\n", ""),
            ("exit", 0, "HEAD", ""),
            ("exit", 0, sha[:12], ""),
            ("exit", 1, "", ""),
            ("exit", 128, sha, ""),
            ("exit", 0, sha + "\nx", ""),
            ("signal", 9, sha, ""),
            ("timeout", None, "", ""),
            ("not-runnable", None, "", ""),
        ):
            self.assertIsNone(E.read_head(fake_runner(res), "/r"), res)

    # oracle: SPECIFIED (hand-listed mapping of canned git outputs to head/branch/failure labels from the spec that only well-formed answers count)
    def test_fetch_failure_labels(self):  # F12
        self.assertEqual(
            E.classify_fetch_failure(
                1, " ! [rejected] v1 -> v1 (would clobber existing tag)"
            ),
            "tag-rejected",
        )
        self.assertEqual(
            E.classify_fetch_failure(128, "would clobber existing tag"), "other"
        )  # only rc 1 (m-4)
        self.assertEqual(
            E.classify_fetch_failure(
                128,
                "git@x: Permission denied (publickey).\nfatal: Could not read from remote repository.",
            ),
            "auth",
        )
        self.assertEqual(
            E.classify_fetch_failure(
                128, "fatal: '/x' does not appear to be a git repository"
            ),
            "not-found",
        )
        self.assertEqual(
            E.classify_fetch_failure(
                128, "fatal: unable to access 'https://h/': Could not resolve host: h"
            ),
            "network",
        )
        self.assertEqual(
            E.classify_fetch_failure(1, "error: something unexpected"), "other"
        )

    # oracle: SPECIFIED (branch set parsed from a hand-written FETCH_HEAD fixture is a literal expectation, with absent and relative path controls)
    def test_fetched_branches(self):
        import tempfile

        d = tempfile.mkdtemp()
        try:
            f = os.path.join(d, "FETCH_HEAD")
            with open(f, "w") as h:
                h.write(
                    f"{SHA}\t\tbranch 'main' of /x\n{SHA}\tnot-for-merge\tbranch 'feature/main' of /x\n"
                )
            self.assertEqual(E.fetched_branches(f), {"main", "feature/main"})
            self.assertIsNone(E.fetched_branches(os.path.join(d, "absent")))
            self.assertIsNone(E.fetched_branches("relative/FETCH_HEAD"))
        finally:
            for n in os.listdir(d):
                os.unlink(os.path.join(d, n))
            os.rmdir(d)

    # oracle: INVARIANT (universal property: the exit-code constants are pairwise distinct, checked by set cardinality not by values from the code)
    def test_exit_codes_distinct(self):  # N3
        codes = [
            E.EXIT_OK,
            E.EXIT_FAIL,
            E.EXIT_USAGE,
            E.EXIT_BEHIND,
            E.EXIT_ATTENTION,
            E.EXIT_INCONCLUSIVE,
            E.EXIT_BLIND,
            E.EXIT_LOCKED,
            E.EXIT_INTERRUPTED,
        ]
        self.assertEqual(len(set(codes)), len(codes))

    # oracle: SPECIFIED (expected classes/values for small pure helpers are hand-stated literals from the documented semantics)
    def test_has_update(self):
        self.assertTrue(
            E.has_update(
                {"initialised": True, "branch": "main", "local_vs_target": "behind"}
            )
        )
        self.assertTrue(
            E.has_update(
                {"initialised": True, "own_org": True, "pin": {"state": "behind-main"}}
            )
        )
        self.assertFalse(
            E.has_update(
                {"initialised": True, "own_org": False, "pin": {"state": "behind-main"}}
            )
        )
        self.assertFalse(E.has_update({"initialised": False}))

    # oracle: SPECIFIED (which environment variables must be dropped or pinned is hand-listed from the hardening requirement; kept variables are negative controls)
    def test_git_env_scrub(self):
        env = E.git_env(
            {
                "GIT_DIR": "/x",
                "GIT_CONFIG_KEY_0": "a",
                "GIT_CONFIG_VALUE_0": "b",
                "PATH": "/bin",
                "GIT_CONFIG_GLOBAL": "/g",
                "GIT_ASKPASS": "/p",
            }
        )
        for k in ("GIT_DIR", "GIT_CONFIG_KEY_0", "GIT_CONFIG_VALUE_0"):
            self.assertNotIn(k, env)
        self.assertEqual(
            env["GIT_ASKPASS"], ""
        )  # empty: no askpass program, and it beats core.askPass (D9, D10)
        self.assertEqual(env["SSH_ASKPASS_REQUIRE"], "never")
        self.assertEqual(env["GIT_TERMINAL_PROMPT"], "0")
        self.assertIn("BatchMode=yes", env["GIT_SSH_COMMAND"])
        self.assertEqual(env["GIT_CONFIG_GLOBAL"], "/g")

    # oracle: SPECIFIED (which environment variables must be dropped or pinned is hand-listed from the hardening requirement; kept variables are negative controls)
    def test_git_env_scrubs_every_config_injector(self):  # review round 2, K16
        bad = {
            "GIT_CONFIG_PARAMETERS": "'core.sshCommand'='x'",
            "GIT_CONFIG_COUNT": "1",
            "GIT_CONFIG_KEY_7": "k",
            "GIT_CONFIG_VALUE_7": "v",
            "GIT_SSH": "/x",
            "GIT_PROXY_COMMAND": "/x",
            "GIT_EXEC_PATH": "/x",
        }
        env = E.git_env(dict(bad, PATH="/bin"))
        for k in bad:
            self.assertNotIn(k, env)


class Evidence(unittest.TestCase):  # review round 2, n-3
    def setUp(self):
        import tempfile

        self.d = tempfile.mkdtemp()

    def tearDown(self):
        for n in os.listdir(self.d):
            os.unlink(os.path.join(self.d, n))
        os.rmdir(self.d)

    # oracle: SPECIFIED (ownership verdicts on real files, atomic write leaving the predictable symlink untouched and usage exit codes are hand-stated from requirements)
    def test_only_our_files(self):
        j, t = (
            os.path.join(self.d, "sync_report.json"),
            os.path.join(self.d, "sync_report.tsv"),
        )
        self.assertTrue(E.evidence_file_ours(j, "json"))
        with open(j, "w") as f:
            f.write('{"mine": 1}')
        self.assertFalse(E.evidence_file_ours(j, "json"))
        with open(j, "w") as f:
            f.write(f'{{\n  "schema": "{E.SCHEMA}"\n}}')
        self.assertTrue(E.evidence_file_ours(j, "json"))
        with open(t, "w") as f:
            f.write("\t".join(E.TSV_COLS) + "\n")
        self.assertTrue(E.evidence_file_ours(t, "tsv"))
        os.unlink(t)
        os.symlink(j, t)
        self.assertFalse(E.evidence_file_ours(t, "tsv"))

    # oracle: SPECIFIED (ownership verdicts on real files, atomic write leaving the predictable symlink untouched and usage exit codes are hand-stated from requirements)
    def test_write_atomic_unpredictable(self):
        p = os.path.join(self.d, "sync_report.json")
        trap = os.path.join(self.d, "sync_report.json.tmp")
        os.symlink(
            "/nonexistent/target", trap
        )  # the round-2 predictable name: never opened
        E.fs_write_atomic(p, "x")
        with open(p) as f:
            self.assertEqual(f.read(), "x")
        self.assertEqual(
            sorted(os.listdir(self.d)), ["sync_report.json", "sync_report.json.tmp"]
        )
        self.assertTrue(os.path.islink(trap))

    # oracle: SPECIFIED (ownership verdicts on real files, atomic write leaving the predictable symlink untouched and usage exit codes are hand-stated from requirements)
    def test_usage_exit_codes(self):
        self.assertEqual(E.main([]), E.EXIT_USAGE)
        self.assertEqual(E.main(["--check", "--dry-run"]), E.EXIT_USAGE)
        self.assertEqual(E.main(["--check", "--timeout", "0"]), E.EXIT_USAGE)
        self.assertEqual(E.main(["--apply", "--advance-third-party"]), E.EXIT_USAGE)
        self.assertEqual(E.main(["--check", "--branch", "-x"]), E.EXIT_USAGE)


# ───────────────────────────── review round 3 findings (round 4 tests) ─────────────────────────────
def scripted_runner(script):
    """A real Runner whose ONE spawn point answers from SCRIPT(repo, args) -> (kind, code, out, err). Every call
    passes the real allow-list first and is recorded in ``runner.seen`` as (repo, tuple(args))."""
    seen = []

    def spawn(git_bin, repo, args, env, limit, level=1):
        E.check_git_args(args)
        seen.append((repo, tuple(args)))
        return script(repo, list(args))

    E.proc_run_git = spawn  # the one spawn point, replaced for this Runner
    r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600)
    r.seen = seen
    return r


def fresh_engine(name) -> Any:
    sp = importlib.util.spec_from_file_location(name, ENGINE)
    assert sp is not None and sp.loader is not None, ENGINE
    m = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(m)
    return m


def read_bytes(path):
    with open(path, "rb") as f:
        return f.read()


def live_token(test, F, r, op="fast-forward"):
    """A live WriteToken of ``r`` (review round 8): its marker created in a fresh temporary git dir and the dir's
    state moved to GD_WRITING, exactly as begin_write leaves it, without begin_write's refusal checks (so a test can
    hold a token while a stop or the deadline is in force). The directory is removed by the test's cleanup."""
    import tempfile

    d = tempfile.mkdtemp(prefix="sync_unit_tok.")

    def gone():
        for n in os.listdir(d):
            os.unlink(os.path.join(d, n))
        os.rmdir(d)

    test.addCleanup(gone)
    test.assertEqual(F.write_marker(d, op, SHA, "t", "t:1:1"), F.MARKER_WRITTEN)
    test.assertTrue(r.gd_move(d, F.GD_WRITING))
    return F.WriteToken(d, op, "t:1:1")


class TempDir(unittest.TestCase):
    def setUp(self):
        import tempfile

        self.d = tempfile.mkdtemp(prefix="sync_unit.")
        self.locked = []

    def tearDown(self):
        import shutil

        for p in (
            self.locked
        ):  # a directory a test made unreadable is made readable again before removal
            os.chmod(p, 0o700)
        shutil.rmtree(self.d)  # made by mkdtemp in setUp

    def lock(self, p):
        """Make P unreadable (mode 000); refused when this test runs as root (permissions would not apply)."""
        if os.geteuid() == 0:
            self.fail(
                "the permission tests cannot run as root (mode 000 does not stop root)"
            )
        os.chmod(p, 0)
        self.locked.append(p)


class KillGroup(
    unittest.TestCase
):  # review round 3, F5 / X04 (§11.4.263): no test called proc_kill_group
    def patched(self, getpgid, child_pid=None):
        """A fresh engine copy whose ``os`` is a stand-in: ``getpgid`` as given and a killpg that RECORDS every
        call. It forwards a real SIGKILL only to the group of CHILD_PID, our own child in its own session, so a
        mutated guard (pgid 1, 0, -1, a foreign group) is recorded and fails the test, and is never sent."""
        import types

        F = fresh_engine("sync_engine_killgroup")
        calls = []

        def killpg(  # killpg-gate:allow recording stand-in; forwards only to our own child group after pgid > 1 check
            pg, sig
        ):  # killpg-gate:allow recording stand-in; forwards only to our own child's group after pgid>1 check
            calls.append((pg, sig))
            if (
                child_pid is not None
                and type(pg) is int
                and pg == child_pid
                and pg > 1
                and sig in (E.signal.SIGTERM, E.signal.SIGKILL)
                and os.getpgid(child_pid) == child_pid
            ):
                os.killpg(pg, sig)

        def waitid(
            idtype, pid, options
        ):  # a real child is asked for real; a made-up pid counts as ended
            if child_pid is not None and pid == child_pid:
                return os.waitid(idtype, pid, options)
            return object()

        ns = types.SimpleNamespace(
            getpgid=getpgid,
            killpg=killpg,  # killpg-gate:allow stand-in killpg handed to the engine copy under test
            waitid=waitid,
            P_PID=os.P_PID,
            WEXITED=os.WEXITED,
            WNOHANG=os.WNOHANG,
            WNOWAIT=os.WNOWAIT,
        )
        F.os = ns
        self.assertIs(
            F.proc_kill_group.__globals__["os"], ns
        )  # the patch took before it is used
        return F, calls

    # oracle: INVARIANT (never-does-X safety property of the 263 process-group rule: a recording killpg stand-in must see zero calls for every unsafe pgid)
    def test_never_signals_a_pgid_that_is_not_the_childs_own(self):
        import types

        child = types.SimpleNamespace(pid=4242)
        for value in (1, 0, -1, "4242", True, False, None, 4243, 4242.0, 2**70):
            F, calls = self.patched(lambda pid, v=value: v)
            F.proc_kill_group(child, 1)
            self.assertEqual(calls, [], f"getpgid -> {value!r}")

    # oracle: INVARIANT (never-does-X safety property of the 263 process-group rule: a recording killpg stand-in must see zero calls for every unsafe pgid)
    def test_pid_one_is_never_signalled(self):
        import types

        F, calls = self.patched(lambda pid: 1)
        F.proc_kill_group(types.SimpleNamespace(pid=1), 1)
        self.assertEqual(calls, [])

    # oracle: INVARIANT (never-does-X safety property of the 263 process-group rule: a recording killpg stand-in must see zero calls for every unsafe pgid)
    def test_getpgid_error_sends_nothing(self):
        import types

        def boom(pid):
            raise ProcessLookupError("gone")

        F, calls = self.patched(boom)
        F.proc_kill_group(types.SimpleNamespace(pid=4242), 1)
        self.assertEqual(calls, [])

    # oracle: SPECIFIED (exact recorded killpg calls and a no-raise result are hand-stated for the legal own-group case)
    def test_own_group_gets_sigterm_then_sigkill(
        self,
    ):  # the positive case of the patched copy (review round 6)
        import types

        F, calls = self.patched(lambda pid: pid)
        self.assertEqual(
            F.proc_kill_group(types.SimpleNamespace(pid=4242), 1), "SIGTERM"
        )
        self.assertEqual(calls, [(4242, E.signal.SIGTERM), (4242, E.signal.SIGKILL)])

    # oracle: SPECIFIED (exact recorded killpg calls and a no-raise result are hand-stated for the legal own-group case)
    def test_killpg_error_is_swallowed(self):
        import types

        F = fresh_engine("sync_engine_killgroup_err")

        def killpg(pg, sig):  # killpg-gate:allow stand-in that raises; sends nothing
            raise ProcessLookupError("already gone")

        F.os = types.SimpleNamespace(
            getpgid=lambda pid: pid,
            killpg=killpg,  # killpg-gate:allow stand-in killpg handed to the engine copy under test
            waitid=lambda *a: None,
            P_PID=os.P_PID,
            WEXITED=os.WEXITED,
            WNOHANG=os.WNOHANG,
            WNOWAIT=os.WNOWAIT,
        )
        self.assertIsNone(
            F.proc_kill_group(types.SimpleNamespace(pid=4242), 1)
        )  # must not raise

    # oracle: SPECIFIED (a real child process observed via the OS (wait status, poll) decides the verdict; expected signal and no-signal outcomes are hand-stated)
    def test_real_child_in_its_own_session_ends_with_sigterm(
        self,
    ):  # real positive control (review round 6)
        import subprocess

        p = subprocess.Popen(
            ["sleep", "30"],
            start_new_session=True,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        try:
            self.assertGreater(p.pid, 1)
            self.assertEqual(
                os.getpgid(p.pid), p.pid
            )  # its own group, which this test owns
            F, calls = self.patched(os.getpgid, child_pid=p.pid)
            self.assertEqual(F.proc_kill_group(p, 5), "SIGTERM")
            self.assertEqual(
                calls, [(p.pid, E.signal.SIGTERM), (p.pid, E.signal.SIGKILL)]
            )
            # never reaped by proc_kill_group (WNOWAIT): the exit status is still there, and it is SIGTERM's
            self.assertEqual(p.wait(timeout=10), -E.signal.SIGTERM)
        finally:
            if p.poll() is None:
                p.kill()  # our own child, by pid
                p.wait(timeout=10)

    # oracle: SPECIFIED (a real child process observed via the OS (wait status, poll) decides the verdict; expected signal and no-signal outcomes are hand-stated)
    def test_real_child_that_ignores_sigterm_ends_with_sigkill_after_grace(
        self,
    ):  # review round 6, RV5-1
        import subprocess
        import time as t_

        p = subprocess.Popen(
            ["sh", "-c", "trap '' TERM; exec sleep 30"],
            start_new_session=True,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        try:
            t_.sleep(0.3)  # the trap is installed
            F, calls = self.patched(os.getpgid, child_pid=p.pid)
            t0 = t_.monotonic()
            self.assertEqual(F.proc_kill_group(p, 1), "SIGKILL")
            self.assertGreaterEqual(
                t_.monotonic() - t0, 0.9
            )  # the grace period was waited
            self.assertEqual(
                calls, [(p.pid, E.signal.SIGTERM), (p.pid, E.signal.SIGKILL)]
            )
            self.assertEqual(p.wait(timeout=10), -E.signal.SIGKILL)
        finally:
            if p.poll() is None:
                p.kill()  # our own child, by pid
                p.wait(timeout=10)

    # oracle: SPECIFIED (a real child process observed via the OS (wait status, poll) decides the verdict; expected signal and no-signal outcomes are hand-stated)
    def test_real_child_in_our_group_is_never_signalled(self):  # real negative control
        import subprocess

        p = subprocess.Popen(
            ["sleep", "30"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )  # NOT a new session: its group is this test's group
        try:
            self.assertNotEqual(os.getpgid(p.pid), p.pid)
            F, calls = self.patched(os.getpgid, child_pid=p.pid)
            F.proc_kill_group(p, 5)
            self.assertEqual(calls, [])
            self.assertIsNone(p.poll())  # still running: nothing was sent
        finally:
            p.kill()  # our own child, by pid
            p.wait(timeout=10)


class ProbeChild(
    TempDir
):  # review round 3, F1 and class B: an unread path is never "absent" / "not initialised"
    # oracle: SPECIFIED (expected path-kind and probe verdicts over real temp files made by the test (fifo, symlink, mode 000) are hand-stated; unreadable is never absent)
    def test_path_kind(self):
        f = os.path.join(self.d, "f")
        open(f, "w").close()
        os.symlink(self.d, os.path.join(self.d, "ln"))
        os.symlink("/nonexistent/x", os.path.join(self.d, "dangling"))
        self.assertEqual(E.path_kind(os.path.join(self.d, "nope")), "absent")
        self.assertEqual(
            E.path_kind(os.path.join(f, "below-a-file")), "absent"
        )  # ENOTDIR
        self.assertEqual(E.path_kind(self.d), "dir")
        self.assertEqual(E.path_kind(f), "regular")
        self.assertEqual(
            E.path_kind(os.path.join(self.d, "ln")), "symlink"
        )  # the last component is not followed
        self.assertEqual(E.path_kind(os.path.join(self.d, "dangling")), "symlink")
        os.mkfifo(
            os.path.join(self.d, "fifo")
        )  # review round 9: every kind is named, none is "other"
        self.assertEqual(E.path_kind(os.path.join(self.d, "fifo")), "fifo")
        self.assertEqual(E.path_kind("/dev/null"), "char-device")
        self.assertEqual(
            E.path_kind(os.path.join(self.d, "x" * 5000)), "unreadable"
        )  # ENAMETOOLONG

    # oracle: SPECIFIED (expected path-kind and probe verdicts over real temp files made by the test (fifo, symlink, mode 000) are hand-stated; unreadable is never absent)
    def test_path_kind_permission_denied_is_unreadable(self):
        box = os.path.join(self.d, "box")
        os.mkdir(box)
        self.assertEqual(
            E.path_kind(os.path.join(box, "child")), "absent"
        )  # control: readable box, no child
        self.lock(box)
        self.assertEqual(E.path_kind(os.path.join(box, "child")), "unreadable")
        self.assertFalse(
            os.path.exists(os.path.join(box, "child"))
        )  # what os.path.exists says instead

    # oracle: SPECIFIED (expected path-kind and probe verdicts over real temp files made by the test (fifo, symlink, mode 000) are hand-stated; unreadable is never absent)
    def test_in_progress(self):
        g = os.path.join(self.d, "gitdir")
        os.mkdir(g)
        self.assertEqual(E.in_progress(g), [])
        open(os.path.join(g, "MERGE_HEAD"), "w").close()
        os.mkdir(os.path.join(g, "rebase-merge"))
        self.assertEqual(E.in_progress(g), ["MERGE_HEAD", "rebase-merge"])
        self.lock(g)
        # review round 9 (RV8-1): every lock any engine write takes is checked, not only index.lock
        self.assertEqual(
            E.in_progress(g),
            [
                n + "?unreadable"
                for n in (
                    "MERGE_HEAD",
                    "CHERRY_PICK_HEAD",
                    "REVERT_HEAD",
                    "BISECT_LOG",
                    "rebase-merge",
                    "rebase-apply",
                    "index.lock",
                    "HEAD.lock",
                    "AUTO_MERGE.lock",
                    "packed-refs.lock",
                    "reftable/tables.list.lock",
                    "ORIG_HEAD.lock",
                )
            ],
        )
        self.assertIn("refs/heads/main.lock?unreadable", E.in_progress(g, g, "main"))

    def probe(self, path, answer):
        r = scripted_runner(lambda repo, a: answer)
        return E.probe_child(r, path), r

    # oracle: SPECIFIED (expected path-kind and probe verdicts over real temp files made by the test (fifo, symlink, mode 000) are hand-stated; unreadable is never absent)
    def test_probe_child_kinds(self):
        sub = os.path.join(self.d, "sub")
        self.assertEqual(self.probe(sub, ("exit", 0, sub + "\n", ""))[0], "absent")
        open(sub, "w").close()
        self.assertEqual(
            self.probe(sub, ("exit", 0, sub + "\n", ""))[0], "not-a-directory"
        )
        os.unlink(sub)
        os.symlink(self.d, sub)
        self.assertEqual(
            self.probe(sub, ("exit", 0, sub + "\n", ""))[0], "not-a-directory"
        )
        os.unlink(sub)
        os.mkdir(sub)
        kind, r = self.probe(sub, ("exit", 0, sub + "\n", ""))
        self.assertEqual(kind, "uninitialised")
        self.assertEqual(r.seen, [])  # no .git: git is not asked
        with open(os.path.join(sub, ".git"), "w") as fh:
            fh.write("gitdir: /nonexistent/broken\n")
        kind, r = self.probe(sub, ("exit", 0, sub + "\n", ""))
        self.assertEqual(
            (kind, r.unresolved_for(sub)), ("repo", [])
        )  # control: git answers with this path

    # oracle: SPECIFIED (expected path-kind and probe verdicts over real temp files made by the test (fifo, symlink, mode 000) are hand-stated; unreadable is never absent)
    def test_probe_child_exit_128_is_unreadable_not_uninitialised(
        self,
    ):  # F1 (X01's class at this site)
        sub = os.path.join(self.d, "sub")
        os.mkdir(sub)
        with open(os.path.join(sub, ".git"), "w") as fh:
            fh.write("gitdir: /nonexistent/broken\n")
        kind, r = self.probe(
            sub, ("exit", 128, "", "fatal: not a git repository: /nonexistent/broken")
        )
        self.assertEqual(kind, "unreadable")
        self.assertEqual(r.unresolved_for(sub), ["rev-parse:rc:128"])

    # oracle: SPECIFIED (expected path-kind and probe verdicts over real temp files made by the test (fifo, symlink, mode 000) are hand-stated; unreadable is never absent)
    def test_probe_child_foreign_toplevel_is_unreadable(
        self,
    ):  # a .git git ignores: rev-parse walks up
        sub = os.path.join(self.d, "sub")
        os.makedirs(os.path.join(sub, ".git"))
        kind, r = self.probe(sub, ("exit", 0, self.d + "\n", ""))
        self.assertEqual(kind, "unreadable")
        self.assertEqual(r.unresolved_for(sub), ["rev-parse:not-own-toplevel"])

    # oracle: SPECIFIED (expected path-kind and probe verdicts over real temp files made by the test (fifo, symlink, mode 000) are hand-stated; unreadable is never absent)
    def test_probe_child_unreadable_parent(self):
        box = os.path.join(self.d, "box")
        os.mkdir(box)
        sub = os.path.join(box, "sub")
        self.lock(box)
        kind, r = self.probe(sub, ("exit", 0, sub + "\n", ""))
        self.assertEqual(kind, "unreadable")
        self.assertEqual(r.unresolved_for(sub), ["lstat:unreadable"])
        self.assertEqual(r.seen, [])

    def main_quiet(self, argv):
        import contextlib
        import io

        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = E.main(argv)
        return code, out.getvalue(), err.getvalue()

    # oracle: SPECIFIED (expected path-kind and probe verdicts over real temp files made by the test (fifo, symlink, mode 000) are hand-stated; unreadable is never absent)
    def test_start_directory_exit_128(
        self,
    ):  # class A "start-dir": 128 is "not a work tree" only without .git
        scripted_runner(
            lambda repo, a: ("exit", 128, "", "fatal: not a git repository")
        )
        code, out, err = self.main_quiet(["--check", "--root", self.d])
        self.assertEqual(code, E.EXIT_USAGE)
        self.assertIn("not inside a git work tree", err)
        with open(os.path.join(self.d, ".git"), "w") as fh:
            fh.write("gitdir: /nonexistent/broken\n")
        code, out, err = self.main_quiet(["--check", "--root", self.d])
        self.assertEqual(code, E.EXIT_BLIND)
        self.assertIn("RESULT: BLIND exit=6", out)


class Integrate(
    unittest.TestCase
):  # review round 3, F3: --advance-pins never detaches a branch
    def tree(self, branch):
        import tempfile

        # CON-537 S2b: the exit-0 table looks at the real work tree, so the root and the submodule's empty directory
        # (what git makes of a gitlink) exist; git itself is still the scripted answer
        self.root_dir = tempfile.mkdtemp(prefix="sync_unit_rootdir.")
        os.makedirs(os.path.join(self.root_dir, "libs", "a", "libs", "a"))  # the scripted index lists libs/a in BOTH repositories
        root = E.Repo(self.root_dir, ".", 0, None)
        self.root_gitdir = tempfile.mkdtemp(prefix="sync_unit_rootgitdir.")
        root.rec.update(
            initialised=True,
            branch="main",
            local_vs_target="equal",
            upstream_state="same",
            head_before=SHA,
            _gitdir=self.root_gitdir,
        )
        c = E.Repo(os.path.join(self.root_dir, "libs", "a"), "libs/a", 1, root)
        self.gitdir = tempfile.mkdtemp(prefix="sync_unit_gitdir.")
        c.rec.update(
            initialised=True,
            branch=branch,
            own_org=True,
            head_before=SHA,
            target="b" * 40,
            path_in_parent="libs/a",
            recorded_gitlink=SHA,
            _gitdir=self.gitdir,
            pin={"state": "behind-main", "checkout": "at-pin", "gitlink": SHA},
        )
        return root, c

    def tearDown(self):
        # made by mkdtemp in tree(); empty again: every write-in-progress marker was removed (review round 6, RV5-1)
        os.rmdir(self.gitdir)
        os.rmdir(self.root_gitdir)
        os.rmdir(os.path.join(self.root_dir, "libs", "a", "libs", "a"))
        os.rmdir(os.path.join(self.root_dir, "libs", "a", "libs"))
        os.rmdir(os.path.join(self.root_dir, "libs", "a"))
        os.rmdir(os.path.join(self.root_dir, "libs"))
        os.rmdir(self.root_dir)

    @staticmethod
    def make_answer(branch):
        """A stateful model of the two repositories, close to real git (round 5): symbolic-ref -q exits 1 on a
        detached HEAD, the parent's HEAD tree records the gitlink, and a checkout moves the submodule's HEAD."""
        head = {}

        def answer(repo, a):
            if a[:2] == ["ls-files", "-s"]:
                return "exit", 0, f"160000 {SHA} 0\tlibs/a\0", ""
            if a[:4] == ["ls-tree", "-r", "-z", "HEAD"]:
                return "exit", 0, f"160000 commit {SHA}\tlibs/a\0", ""
            if a[:1] == ["symbolic-ref"]:
                b = branch if repo.endswith("/libs/a") else "main"
                return (
                    ("exit", 0, "refs/heads/" + b + "\n", "")
                    if b
                    else ("exit", 1, "", "")
                )
            if a[:3] == ["checkout", "--quiet", "--detach"]:
                head[repo] = a[3][: -len("^{commit}")]
            if a[0] == "rev-parse":
                return "exit", 0, head.get(repo, SHA) + "\n", ""
            return "exit", 0, "", ""

        return answer

    @staticmethod
    def register(r, *repos):
        """What inspect_local does for each repository (review round 9: a git dir this run did not inspect is never
        written)."""
        for x in repos:
            r.register_site(
                x.rec["_gitdir"], x.rec.get("_common_dir"), x.rec.get("branch")
            )

    def run_integrate(self, branch):
        r = scripted_runner(self.make_answer(branch))
        root, c = self.tree(branch)
        self.register(r, root, c)
        E.integrate(
            r, [root, c], "main", True, False, False, {"integrate": True, "pins": True}
        )
        return r, c

    # oracle: SPECIFIED (expected write calls, action records and reasons for a scripted git model are hand-written from the integrate policy; the git model is canned, not the code under test)
    def test_submodule_on_a_branch_is_kept(self):
        r, c = self.run_integrate("topic")
        self.assertIn(
            {"op": "none", "why": "advance-skipped:submodule-on-branch"},
            c.rec["actions"],
        )
        self.assertEqual(c.rec.get("kept_on_branch"), "advance-pin")
        self.assertIn("kept-on-branch:advance-pin", E.reasons_for(c.rec, False, "main"))
        self.assertEqual([a for _, a in r.seen if a[0] in E.WRITE_SUBCOMMANDS], [])

    # oracle: SPECIFIED (expected write calls, action records and reasons for a scripted git model are hand-written from the integrate policy; the git model is canned, not the code under test)
    def test_detached_submodule_is_advanced(
        self,
    ):  # control: the same tree, detached, reaches the writer
        r, c = self.run_integrate(None)
        writes = [a for _, a in r.seen if a[0] in E.WRITE_SUBCOMMANDS]
        self.assertEqual(
            writes,
            [
                ("checkout", "--quiet", "--detach", "b" * 40 + "^{commit}"),
                ("add", "--", "libs/a"),
            ],
        )
        self.assertNotIn("kept_on_branch", c.rec)

    # oracle: SPECIFIED (expected write calls, action records and reasons for a scripted git model are hand-written from the integrate policy; the git model is canned, not the code under test)
    def test_marker_unwritable_blocks_the_write(
        self,
    ):  # RV5-1 (round 6): no marker, no write
        r = scripted_runner(self.make_answer(None))
        root, c = self.tree(None)
        self.register(r, root, c)
        os.chmod(self.gitdir, 0o555)
        try:
            E.integrate(
                r,
                [root, c],
                "main",
                True,
                False,
                False,
                {"integrate": True, "pins": True},
            )
        finally:
            os.chmod(self.gitdir, 0o755)
        self.assertIn(
            {
                "op": "none",
                "why": "blocked:write-marker-unwritable",
                "for": "advance-pin",
            },
            c.rec["actions"],
        )
        self.assertEqual([a for _, a in r.seen if a[0] in E.WRITE_SUBCOMMANDS], [])

    # oracle: SPECIFIED (expected write calls, action records and reasons for a scripted git model are hand-written from the integrate policy; the git model is canned, not the code under test)
    def test_stage_pin_ended_by_its_limit_is_write_killed(
        self,
    ):  # RV5-1 (round 6): the parent's 'add' half
        inner = self.make_answer(None)

        def answer(repo, a):
            if a[:1] == ["add"]:
                return (
                    "timeout",
                    None,
                    "",
                    "",
                )  # what proc_run_git returns when the write's own limit ended it
            return inner(repo, a)

        r = scripted_runner(answer)
        root, c = self.tree(None)
        self.register(r, root, c)
        E.integrate(
            r, [root, c], "main", True, False, False, {"integrate": True, "pins": True}
        )
        pin = [x for x in c.rec["actions"] if x.get("op") == "advance-pin"]
        self.assertEqual(pin[-1].get("why"), "write-killed:stage-pin")
        self.assertEqual(
            (root.rec.get("write_killed"), root.rec.get("failed"), c.rec.get("failed")),
            ("stage-pin", True, True),
        )
        self.assertIn("write-killed:stage-pin", E.reasons_for(root.rec, False, "main"))
        self.assertEqual(
            E.read_marker(self.root_gitdir), "stage-pin"
        )  # kept: the next run attributes leftovers
        self.assertIsNone(
            E.read_marker(self.gitdir)
        )  # the child's checkout answered: its marker is gone
        E.clear_marker(self.root_gitdir)

    # oracle: SPECIFIED (expected write calls, action records and reasons for a scripted git model are hand-written from the integrate policy; the git model is canned, not the code under test)
    def test_a_stop_starts_no_write(
        self,
    ):  # RR40 (round 6): after a stop integrate starts no write, says why
        r = scripted_runner(self.make_answer(None))
        root, c = self.tree(None)
        self.register(r, root, c)
        E.STOP_REQUESTED.set()
        try:
            E.integrate(
                r,
                [root, c],
                "main",
                True,
                False,
                False,
                {"integrate": True, "pins": True},
            )
        finally:
            E.STOP_REQUESTED.clear()
        self.assertIn({"op": "none", "why": "interrupted"}, c.rec["actions"])
        self.assertIn({"op": "none", "why": "interrupted"}, root.rec["actions"])
        self.assertEqual([a for _, a in r.seen if a[0] in E.WRITE_SUBCOMMANDS], [])
        self.assertEqual(
            [a for _, a in r.seen if a[:1] == ("status",)], []
        )  # not even the pre-write re-read

    # oracle: SPECIFIED (expected write calls, action records and reasons for a scripted git model are hand-written from the integrate policy; the git model is canned, not the code under test)
    def test_head_after_is_read_for_every_repository(
        self,
    ):  # F2: never a copy of head_before
        r, c = self.run_integrate("topic")
        heads = [repo for repo, a in r.seen if a[:2] == ("rev-parse", "--verify")]
        self.assertEqual(
            sorted(heads), sorted([self.root_dir, os.path.join(self.root_dir, "libs", "a")])
        )
        self.assertEqual(c.rec["head_after"], SHA)


class TraceScrub(unittest.TestCase):  # review round 3, F7
    # oracle: SPECIFIED (which environment variables must be dropped or pinned is hand-listed from the hardening requirement; kept variables are negative controls)
    def test_every_trace_and_curl_verbose_variable_is_dropped(self):
        bad = {
            k: "1"
            for k in (
                "GIT_TRACE",
                "GIT_TRACE2",
                "GIT_TRACE2_EVENT",
                "GIT_TRACE2_PERF",
                "GIT_TRACE2_EVENT_NESTING",
                "GIT_TRACE2_CONFIG_PARAMS",
                "GIT_TRACE2_ENV_VARS",
                "GIT_TRACE_CURL",
                "GIT_TRACE_CURL_NO_DATA",
                "GIT_TRACE_PACKET",
                "GIT_TRACE_PACKFILE",
                "GIT_TRACE_PACK_ACCESS",
                "GIT_TRACE_PERFORMANCE",
                "GIT_TRACE_SETUP",
                "GIT_TRACE_SHALLOW",
                "GIT_TRACE_REFS",
                "GIT_TRACE_FSMONITOR",
                "GIT_TRACE_REDACT",
                "GIT_CURL_VERBOSE",
                "GIT_REDACT_COOKIES",
            )
        }
        keep = {
            "PATH": "/bin",
            "MY_GIT_TRACE": "x",
            "XGIT_CURL_VERBOSE": "y",
            "GIT_CONFIG_GLOBAL": "/g",
        }
        env = E.git_env(dict(bad, **keep))
        self.assertEqual(sorted(k for k in bad if k in env), [])
        for (
            k,
            v,
        ) in (
            keep.items()
        ):  # negative control: the scrub drops what it names, not everything
            self.assertEqual(env.get(k), v, k)


class LongSecrets(
    unittest.TestCase
):  # review round 3, F9 / X05: no fixed-width cut, any length, any character
    def setUp(
        self,
    ):  # each test starts with an empty known-secret registry (an engine without one has nothing)
        if hasattr(E, "_KNOWN"):
            with E._KNOWN_LOCK:
                E._KNOWN.clear()

    tearDown = setUp
    LINE = "fatal: unable to access 'https://user:%s@host/o/r.git/': The requested URL returned error: 403"
    CLEAN = "fatal: unable to access 'https://host/o/r.git/': The requested URL returned error: 403"

    # oracle: SPECIFIED (clean output strings are hand-written; control needles show the same text in a path survives so the check cannot pass on an engine that blanks input)
    def test_long_secrets(self):
        for n in (1, 7, 8, 47, 48, 49, 64, 255, 256, 1000, 4096, 65536):
            secret = ("p4ss-w0rd." * (n // 10 + 1))[:n]
            self.assertIn(secret, self.LINE % secret)  # the needle is in the input
            self.assertEqual(E.redact(self.LINE % secret), self.CLEAN, n)
            # control needle: a string as long in the PATH (no userinfo) survives intact, so the check above is
            # not met by an engine that blanks long input
            path = f"https://host/{secret}/r.git"
            self.assertEqual(E.redact(path), path, n)

    # oracle: SPECIFIED (clean output strings are hand-written; control needles show the same text in a path survives so the check cannot pass on an engine that blanks input)
    def test_secret_holding_scheme_marks_and_at_signs(self):
        for secret in (
            "a://b",
            "x@y@z",
            "https://evil@host",
            "pa ss://w@rd",
            "%40:%2F%2F",
            "é日本@x://y",
        ):
            self.assertEqual(E.redact(self.LINE % secret), self.CLEAN, secret)

    # oracle: SPECIFIED (seeded generated secrets are placed in fixed templates whose clean form is a hand-written constant; clean inputs are controls)
    def test_fuzz(self):
        import random

        rnd = random.Random(20261113)  # fixed seed: the same cases on every run
        alphabet = (
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
            + "@:/ %#?!$&'()*+,;=~-._[]"
            + "éß日本"
        )
        for i in range(3000):
            n = rnd.choice((1, 2, 5, 8, 16, 47, 48, 49, 50, 100, 300, 2000))
            secret = "".join(rnd.choice(alphabet) for _ in range(n))
            for line, clean in (
                (self.LINE % secret, self.CLEAN),
                (f"ssh://git:{secret}@host:22/o/r", "ssh://host:22/o/r"),
                (
                    f"a https://h/x\nfetch https://u:{secret}@h2/y\nb",
                    "a https://h/x\nfetch https://h2/y\nb",
                ),
            ):
                self.assertEqual(E.redact(line), clean, (i, secret))
        for clean in (
            self.CLEAN,
            "ssh://host:22/o/r",
            "git@host:o/r.git",
        ):  # control: clean input is untouched
            self.assertEqual(E.redact(clean), clean)

    # oracle: SPECIFIED (clean output strings are hand-written; control needles show the same text in a path survives so the check cannot pass on an engine that blanks input)
    def test_known_secret_quoted_without_its_url(self):
        E.register_secret("https://user:hunter2hunter2@host/r")
        self.assertEqual(
            E.redact("remote said: bad password hunter2hunter2."),
            "remote said: bad password [REDACTED].",
        )
        self.assertEqual(
            E.redact("remote said: bad password."), "remote said: bad password."
        )  # control

    # oracle: SPECIFIED (clean output strings are hand-written; control needles show the same text in a path survives so the check cannot pass on an engine that blanks input)
    def test_register_secret_pieces(self):
        E.register_secret(
            "https://u:aaaaaaaaaa\nbbbbbbbbbbbb@host/r"
        )  # a value holding a newline
        self.assertEqual(
            E.redact("x bbbbbbbbbbbb y aaaaaaaaaa"), "x [REDACTED] y [REDACTED]"
        )
        E.register_secret("https://git:short@host/r")
        with E._KNOWN_LOCK:
            known = set(E._KNOWN)
        self.assertIn("git:short", known)
        self.assertNotIn(
            "short", known
        )  # under 8 characters: never registered, ordinary words survive
        self.assertEqual(E.redact("a short word"), "a short word")
        E.register_secret("git@host:o/r.git")  # no scheme: nothing to register
        with E._KNOWN_LOCK:
            self.assertEqual(set(E._KNOWN), known)

    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_redact_url_whole_value(self):
        self.assertEqual(E.redact_url("https://u:p\nq@host/r"), "https://host/r")
        self.assertEqual(
            E.redact_url("https://u:%s@host/r" % ("z" * 5000)), "https://host/r"
        )
        self.assertEqual(E.redact_url("git@host:o/r.git"), "git@host:o/r.git")

    # oracle: SPECIFIED (redacted outputs and unchanged-input controls are hand-written literal strings from the credential-redaction requirement)
    def test_report_keys(self):
        hits = []
        rep = E.redact_report({"https://u:topsecretpw@h/r": "v"}, "report", hits)
        self.assertEqual(rep, {"https://h/r": "v"})
        self.assertEqual(hits, ["report.https://h/r"])

    # oracle: SPECIFIED (secret must be absent from captured stderr while the error message itself must be present, stated from the no-leak requirement)
    def test_argparse_error_is_redacted(self):
        import contextlib
        import io

        err = io.StringIO()
        with contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()):
            code = E.main(["--check", "--frob=https://u:hunter2hunter2@host/r"])
        self.assertEqual(code, E.EXIT_USAGE)
        self.assertIn(
            "unrecognized arguments", err.getvalue()
        )  # the message was printed, not swallowed
        self.assertNotIn("hunter2", err.getvalue())

    # oracle: SPECIFIED (secret must be absent from captured stderr while the error message itself must be present, stated from the no-leak requirement)
    def test_internal_error_is_redacted(self):
        import contextlib
        import io

        F = fresh_engine("sync_engine_entry")

        def boom(argv):
            raise RuntimeError("boom https://u:topsecret99@host/r")

        F.main = boom
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = F.entry([])
        self.assertEqual(code, F.EXIT_FAIL)
        self.assertIn("RESULT: FAILED exit=1", out.getvalue())
        self.assertIn("internal error", err.getvalue())
        self.assertNotIn("topsecret99", err.getvalue())


# ───────────────────────────── review round 4 findings (round 5 tests) ─────────────────────────────
def old_strip_userinfo(text):
    """The round-4 algorithm (regex finditer + rfind per match), kept here as the equivalence oracle."""
    import re

    out, pos = [], 0
    for m in re.finditer(r"[A-Za-z][A-Za-z0-9+.-]*://", text):
        if m.start() < pos:
            continue
        start = m.end()
        nl = text.find("\n", start)
        end = nl if nl != -1 else len(text)
        at = text.rfind("@", start, end)
        if at == -1:
            continue
        out.append(text[pos:start])
        pos = at + 1
    out.append(text[pos:])
    return "".join(out)


class RoundFive(unittest.TestCase):
    # oracle: DERIVED (expected value comes from old_strip_userinfo, a separate regex-based reimplementation kept in the test file)
    def test_strip_userinfo_equals_round4_on_random_text(
        self,
    ):  # RV4-3: same output, linear time
        import random

        rnd = random.Random(20261113)
        alphabet = [
            "a",
            "Z",
            "9",
            "+",
            ".",
            "-",
            ":",
            "/",
            "@",
            " ",
            "\n",
            "://",
            "h://",
            "1://",
            "x@y",
        ]
        for _ in range(4000):
            t = "".join(rnd.choice(alphabet) for _ in range(rnd.randint(0, 40)))
            self.assertEqual(E.strip_userinfo(t), old_strip_userinfo(t), repr(t))

    # oracle: INVARIANT (universal property: running time stays under a fixed 2 s bound on adversarial long inputs)
    def test_strip_userinfo_is_linear(self):
        import time as t_

        for text in (
            "remote: " + "abc" * 300000,
            ("https://" + "a" * 50 + " ") * 20000 + "@x",
            "a://" * 200000,
        ):
            t0 = t_.monotonic()
            E.strip_userinfo(text)
            self.assertLess(t_.monotonic() - t0, 2.0, len(text))

    def _fake_git(self, body):
        import tempfile

        d = tempfile.mkdtemp(prefix="sync_unit_r5.")
        fake = os.path.join(d, "git")
        with open(fake, "w", encoding="utf-8") as fh:
            fh.write(f"#!{sys.executable} -I\nimport os, sys\n{body}\n")
        os.chmod(fake, 0o700)
        return d, fake

    # oracle: SPECIFIED (a real stand-in git script with scripted output decides the verdict; expected kind/cap/stop outcomes are hand-stated from the requirement)
    def test_stdout_cap_is_no_answer(
        self,
    ):  # RV4-4: stdout beyond OUT_CAP is "output-too-large", never kept
        import shutil

        F = fresh_engine("sync_engine_cap")
        F.OUT_CAP = 1 << 20
        d, fake = self._fake_git(
            "c = b'x' * 65536\nfor _ in range(64):\n    os.write(1, c)"
        )
        try:
            kind, code, out, _ = F.proc_run_git(
                fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 30
            )
            self.assertEqual((kind, code, out), ("output-too-large", None, ""))
        finally:
            shutil.rmtree(d)  # made by mkdtemp in _fake_git

    # oracle: SPECIFIED (a real stand-in git script with scripted output decides the verdict; expected kind/cap/stop outcomes are hand-stated from the requirement)
    def test_stderr_tail_drops_partial_first_line(
        self,
    ):  # RV4-3/4: only the tail is kept, no half URL
        import shutil

        F = fresh_engine("sync_engine_tail")
        body = (
            "os.write(2, b'https://user:SECRETpw@h.example/x ' + b'y' * (300 * 1024) + b'\\n')\n"
            "os.write(2, b'last line\\n')\nsys.exit(1)"
        )
        d, fake = self._fake_git(body)
        try:
            kind, code, _, err = F.proc_run_git(
                fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 30
            )
            self.assertEqual((kind, code), ("exit", 1))
            self.assertLessEqual(len(err), F.ERR_TAIL + 64)
            self.assertTrue(err.startswith("[earlier stderr dropped]"), err[:60])
            self.assertIn("last line", err)
            self.assertNotIn(
                "yyyy", err
            )  # the partial first line of the tail is dropped
        finally:
            shutil.rmtree(d)  # made by mkdtemp in _fake_git

    # oracle: SPECIFIED (a real stand-in git script with scripted output decides the verdict; expected kind/cap/stop outcomes are hand-stated from the requirement)
    def test_stop_interrupts_a_read_never_a_write(self):  # RV4-5
        import shutil
        import threading

        F = fresh_engine("sync_engine_stop")
        d, fake = self._fake_git("import time\ntime.sleep(3)\nsys.exit(0)")
        try:
            threading.Timer(0.3, F.STOP_REQUESTED.set).start()
            t0 = F.time.monotonic()
            kind = F.proc_run_git(
                fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 30, 1
            )[0]
            self.assertEqual(kind, "interrupted")
            self.assertLess(F.time.monotonic() - t0, 2.5)
            kind, code = F.proc_run_git(
                fake, d, ["merge", "--ff-only", total], {"PATH": "/usr/bin:/bin"}, 30, 0
            )[:2]
            self.assertEqual((kind, code), ("exit", 0))  # a write runs to its end
            r = F.Runner(fake, 10, F.time.monotonic() + 600)
            res = r.run(d, ["status"], ok=(0,))
            self.assertEqual(
                res.why, "interrupted"
            )  # refused before spawning after a stop
        finally:
            shutil.rmtree(d)  # made by mkdtemp in _fake_git

    # oracle: SPECIFIED (hand-listed mapping of canned git outputs to head/branch/failure labels from the spec that only well-formed answers count)
    def test_read_branch_three_states(
        self,
    ):  # RV4-1: detached and unread are told apart
        r = fake_runner(
            ("exit", 0, "refs/heads/main\n", "")
        )  # the FULL ref since round 11 (RV10-1)
        self.assertEqual(E.read_branch(r, "/r"), ("branch", "main"))
        r = fake_runner(("exit", 1, "", ""))
        self.assertEqual(E.read_branch(r, "/r"), ("detached", None))
        r = fake_runner(("exit", 128, "", "fatal"))
        self.assertEqual(E.read_branch(r, "/r"), ("unknown", None))
        r = fake_runner(("exit", 0, "\n", ""))
        self.assertEqual(E.read_branch(r, "/r"), ("unknown", None))
        self.assertTrue(r.unresolved_for("/r"))

    def integrate_with(self, tweak):
        """The Integrate fixture (detached submodule, advance-pins) with one answer of the git model replaced."""
        fx = Integrate("test_detached_submodule_is_advanced")
        base = Integrate.make_answer(None)

        def answer(repo, a):
            got = tweak(repo, a)
            return got if got is not None else base(repo, a)

        r = scripted_runner(answer)
        root, c = fx.tree(None)
        Integrate.register(r, root, c)
        try:
            E.integrate(
                r,
                [root, c],
                "main",
                True,
                False,
                False,
                {"integrate": True, "pins": True},
            )
        finally:
            fx.tearDown()
        writes = [a for _, a in r.seen if a[0] in E.WRITE_SUBCOMMANDS]
        return r, c, writes

    # oracle: SPECIFIED (each scripted pre-write change must yield zero writes and a named blocked reason, hand-stated from the re-check requirement)
    def test_unread_branch_at_write_time_blocks(
        self,
    ):  # RV4-1: an unread symbolic ref is never "detached"
        _r, c, writes = self.integrate_with(
            lambda repo, a: (
                ("exit", 128, "", "fatal")
                if a[:1] == ["symbolic-ref"] and repo.endswith("libs/a")
                else None
            )
        )
        self.assertEqual(writes, [])
        self.assertIn("unresolved:branch-recheck", json.dumps(c.rec["actions"]))

    # oracle: SPECIFIED (each scripted pre-write change must yield zero writes and a named blocked reason, hand-stated from the re-check requirement)
    def test_branch_at_write_time_blocks_a_pin_write(
        self,
    ):  # RV4-1: a user checked out a branch: never detached
        _r, c, writes = self.integrate_with(
            lambda repo, a: (
                ("exit", 0, "refs/heads/user-branch\n", "")
                if a[:1] == ["symbolic-ref"] and repo.endswith("libs/a")
                else None
            )
        )
        self.assertEqual(writes, [])
        self.assertIn(
            "blocked:branch-changed-before-write", json.dumps(c.rec["actions"])
        )

    # oracle: SPECIFIED (each scripted pre-write change must yield zero writes and a named blocked reason, hand-stated from the re-check requirement)
    def test_moved_head_at_write_time_blocks(
        self,
    ):  # RV4-1: a user commit after inspection is never overwritten
        _r, c, writes = self.integrate_with(
            lambda repo, a: (
                ("exit", 0, "c" * 40 + "\n", "")
                if a[:2] == ["rev-parse", "--verify"] and repo.endswith("libs/a")
                else None
            )
        )
        self.assertEqual(writes, [])
        self.assertIn("blocked:head-changed-before-write", json.dumps(c.rec["actions"]))

    # oracle: SPECIFIED (each scripted pre-write change must yield zero writes and a named blocked reason, hand-stated from the re-check requirement)
    def test_parent_head_tree_changed_blocks(
        self,
    ):  # RV4-2: a commit in the parent moved the gitlink
        _r, c, writes = self.integrate_with(
            lambda repo, a: (
                ("exit", 0, "160000 commit %s\tlibs/a\0" % ("d" * 40), "")
                if a[:4] == ["ls-tree", "-r", "-z", "HEAD"]
                else None
            )
        )
        self.assertEqual(writes, [])
        self.assertIn("blocked:parent-index-changed", json.dumps(c.rec["actions"]))

    # oracle: SPECIFIED (each scripted pre-write change must yield zero writes and a named blocked reason, hand-stated from the re-check requirement)
    def test_head_not_at_target_after_write_is_a_failure(
        self,
    ):  # RV4-1 step 6: the write is verified
        _r, c, writes = self.integrate_with(
            lambda repo, a: (
                ("exit", 0, SHA + "\n", "") if a[:1] == ["rev-parse"] else None
            )
        )
        self.assertEqual(
            writes, [("checkout", "--quiet", "--detach", "b" * 40 + "^{commit}")]
        )  # never staged after a bad write
        self.assertTrue(c.rec.get("failed"))
        self.assertIn("head-not-at-target-after-write", json.dumps(c.rec["actions"]))

    # oracle: SPECIFIED (first signal sets STOP only and the second sets HARD_STOP, hand-stated from the signal protocol)
    def test_second_signal_is_a_hard_stop(
        self,
    ):  # RV4-5: the second signal also ends the final reads
        F = fresh_engine("sync_engine_sig")
        F.on_stop_signal(15, None)
        self.assertTrue(F.STOP_REQUESTED.is_set())
        self.assertFalse(F.HARD_STOP.is_set())
        F.on_stop_signal(15, None)
        self.assertTrue(F.HARD_STOP.is_set())

    # oracle: SPECIFIED (which environment variables must be dropped or pinned is hand-listed from the hardening requirement; kept variables are negative controls)
    def test_round5_environment_scrub(
        self,
    ):  # RV4-6/7: variables that weaken the call are dropped
        bad = {
            "GIT_ALLOW_PROTOCOL": "ext",
            "GIT_PROTOCOL_FROM_USER": "1",
            "SSH_ASKPASS_REQUIRE": "force",
            "GIT_SSL_NO_VERIFY": "1",
            "GIT_ASKPASS": "/x/ask",
            "PATH": "/bin",
        }
        env = E.git_env(bad)
        for k in ("GIT_ALLOW_PROTOCOL", "GIT_PROTOCOL_FROM_USER", "GIT_SSL_NO_VERIFY"):
            self.assertNotIn(k, env)
        self.assertEqual(
            (env["GIT_ASKPASS"], env["SSH_ASKPASS_REQUIRE"], env["PATH"]),
            ("", "never", "/bin"),
        )

    # oracle: SPECIFIED (expected classes/values for small pure helpers are hand-stated literals from the documented semantics)
    def test_scp_like_org_segments(
        self,
    ):  # the linear rewrite of the scp-like test keeps its meaning
        self.assertEqual(
            E.url_org_segments("git@github.com:HelixDevelopment/x.git"),
            ["HelixDevelopment"],
        )
        self.assertEqual(E.url_org_segments("host:org/x"), ["org"])
        self.assertEqual(E.url_org_segments("/abs/org/x"), ["abs", "org"])


class RoundSix(unittest.TestCase):  # review round 6 (RV5-1 .. RV5-7)
    def limits_runner(self, deadline_in, F=None):
        """A real Runner whose spawn point records (args, limit, level) and answers exit 0."""
        F = F or fresh_engine("sync_engine_r6_limits")
        seen = []

        def spawn(git_bin, repo, args, env, limit, level=1):
            F.check_git_args(args)
            seen.append((tuple(args), limit, level))
            return "exit", 0, "", ""

        F.proc_run_git = spawn
        r = F.Runner("/nonexistent/git", 7, F.time.monotonic() + deadline_in, 1234)
        return F, r, seen

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_write_has_its_own_limit_not_the_deadline(
        self,
    ):  # RV5-1: a write never gets min(timeout, deadline)
        F, r, seen = self.limits_runner(2)
        res = r.run(
            "/r",
            ["merge", "--ff-only", total],
            ok=(0,),
            write=True,
            token=live_token(self, F, r),
        )
        self.assertTrue(res.answered)
        self.assertEqual(seen[-1], (("merge", "--ff-only", total), 1234, 0))

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_no_process_starts_after_a_second_signal(
        self,
    ):  # RR39 (round 6): a final read is refused BEFORE spawn
        F, r, seen = self.limits_runner(10)
        F.STOP_REQUESTED.set()
        F.HARD_STOP.set()
        res = r.run(
            "/r",
            ["rev-parse", "--verify", "-q", "HEAD^{commit}"],
            ok=(0, 1),
            final=True,
        )
        self.assertEqual(
            (res.answered, res.why, seen, r.calls), (False, "interrupted", [], 0)
        )
        F.HARD_STOP.clear()  # control: after the FIRST signal only, a final read still runs
        res = r.run(
            "/r",
            ["rev-parse", "--verify", "-q", "HEAD^{commit}"],
            ok=(0, 1),
            final=True,
        )
        self.assertEqual((res.answered, len(seen)), (True, 1))

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_write_never_starts_after_the_deadline(self):
        F, r, seen = self.limits_runner(-1)
        res = r.run(
            "/r",
            ["merge", "--ff-only", total],
            ok=(0,),
            write=True,
            token=live_token(self, F, r),
        )
        self.assertEqual((res.answered, res.why, seen), (False, "deadline", []))

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_second_half_of_a_write_and_final_reads_run_after_the_deadline(self):
        F, r, seen = self.limits_runner(-1)
        self.assertTrue(
            r.run(
                "/p",
                ["add", "--", "libs/a"],
                ok=(0,),
                write=True,
                final=True,
                token=live_token(self, F, r, "stage-pin"),
            ).answered
        )
        self.assertEqual(seen[-1][1:], (1234, 0))
        self.assertTrue(
            r.run(
                "/p",
                ["rev-parse", "--verify", "-q", "HEAD^{commit}"],
                ok=(0, 1),
                final=True,
            ).answered
        )
        self.assertEqual(
            seen[-1][1:], (10, 2)
        )  # at most 10 seconds once the deadline has passed
        self.assertFalse(
            r.run("/p", ["remote"], ok=(0,)).answered
        )  # an ordinary read is still refused

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_ordinary_read_keeps_the_deadline_bound(self):
        _F, r, seen = self.limits_runner(30)
        r.run("/p", ["remote"], ok=(0,))
        self.assertLessEqual(seen[-1][1], 30)
        self.assertGreater(seen[-1][1], 20)

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_write_killed_by_its_limit_is_a_known_failure(self):
        F = fresh_engine("sync_engine_r6_wk")
        F.proc_run_git = lambda *a, **k: (
            "timeout",
            None,
            "",
            "timeout after 3s; ended by SIGTERM",
        )
        r = F.Runner("/nonexistent/git", 7, F.time.monotonic() + 600, 3)
        res = r.run(
            "/r",
            ["merge", "--ff-only", total],
            ok=(0, 1, 128),
            write=True,
            token=live_token(self, F, r),
        )
        self.assertEqual((res.answered, res.why), (False, "write-killed"))
        self.assertEqual(
            r.unresolved_for("/r"), []
        )  # never an unknown state: the write's end is known
        res = r.run(
            "/r", ["remote"], ok=(0,)
        )  # a READ timeout stays a no-answer (control)
        self.assertEqual(r.unresolved_for("/r"), ["remote:timeout"])

    def fake_git(self, body):
        import tempfile

        d = tempfile.mkdtemp(prefix="sync_unit_r6.")
        fake = os.path.join(d, "git")
        with open(fake, "w", encoding="utf-8") as fh:
            fh.write("#!/bin/sh\n" + body + "\n")
        os.chmod(fake, 0o700)
        self.addCleanup(self.rm_fake, d, fake)
        return d, fake

    @staticmethod
    def rm_fake(d, fake):
        os.unlink(fake)
        os.rmdir(d)

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_a_stop_signal_never_ends_a_write(
        self,
    ):  # level 0 ignores STOP_REQUESTED and HARD_STOP
        F = fresh_engine("sync_engine_r6_stop")
        d, fake = self.fake_git("sleep 1; exit 0")
        F.STOP_REQUESTED.set()
        F.HARD_STOP.set()
        self.assertEqual(
            F.proc_run_git(fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 30, 0)[:2],
            ("exit", 0),
        )
        self.assertEqual(
            F.proc_run_git(fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 30, 1)[0],
            "interrupted",
        )

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_write_limit_ends_the_call_with_sigterm_first(
        self,
    ):  # a real child: SIGTERM ends `sleep`
        F = fresh_engine("sync_engine_r6_term")
        d, fake = self.fake_git("exec sleep 30")
        kind, _code, _out, err = F.proc_run_git(
            fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 1, 0
        )
        self.assertEqual(kind, "timeout")
        self.assertIn("ended by SIGTERM", err)

    # oracle: SPECIFIED (limits, levels, refusals and grace values observed at a recording spawn stub or a real fake-git child are compared with hand-stated numbers from the write/read timing policy)
    def test_write_gets_the_long_grace_a_read_the_short_one(
        self,
    ):  # RV5-1 (Q17): grace per level
        F = fresh_engine("sync_engine_r6_grace")
        d, fake = self.fake_git("exec sleep 30")
        real, graces = F.proc_kill_group, []

        def recorder(p, grace):
            graces.append(grace)
            return real(p, grace)

        F.proc_kill_group = recorder
        F.proc_run_git(
            fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 1, 0
        )  # level 0: a write
        F.proc_run_git(
            fake, d, ["status"], {"PATH": "/usr/bin:/bin"}, 1, 1
        )  # level 1: a read
        self.assertEqual(graces, [F.WRITE_KILL_GRACE, F.KILL_GRACE])
        self.assertGreater(F.WRITE_KILL_GRACE, F.KILL_GRACE)

    # oracle: SPECIFIED (two read-only config shapes accepted and listed abusive ones refused, hand-stated from the allow-list policy)
    def test_config_read_shapes(self):  # RV5-7: exactly two new read-only shapes
        ok = (
            ["config", "-z", "--get-regexp", "^submodule\\\\..*\\\\.update$"],
            ["config", "--file", ".gitmodules", "-z", "--get-regexp", "x"],
        )
        for a in ok:
            E.check_git_args(a)
        for a in (
            ["config", "--file", "/etc/passwd", "-z", "--get-regexp", "x"],
            ["config", "-z", "--get-regexp", "x", "y"],
            ["config", "-z", "core.x", "v"],
            ["config", "--file", ".gitmodules", "-z", "submodule.a.url", "x"],
            ["config", "--file", ".gitmodules", "-z", "--get-regexp", "x", "y"],
        ):
            with self.assertRaises(E.GitRefused, msg=a):
                E.check_git_args(a)

    # oracle: SPECIFIED (expected strategy map is a literal derived by hand from the canned gitmodules/config text; no answer is None)
    def test_update_strategies(self):
        gm = (
            "submodule.libs/a.path\nlibs/a\0submodule.libs/a.update\nnone\0submodule.b.path\nb\0"
            "submodule.c.path\nc\0submodule.c.update\n!true\0submodule.d.path\nd\0"
        )
        cf = "submodule.b.update\nRebase\0submodule.libs/a.update\ncheckout\0"

        def answer(repo, a):
            return "exit", 0, gm if "--file" in a else cf, ""

        r = scripted_runner(answer)
        self.assertEqual(
            E.update_strategies(r, "/p"),
            {"libs/a": "checkout", "b": "rebase", "c": "command", "d": "checkout"},
        )
        r = scripted_runner(
            lambda repo, a: ("exit", 1, "", "")
        )  # no .gitmodules, nothing configured
        self.assertEqual(E.update_strategies(r, "/p"), {})
        r = scripted_runner(
            lambda repo, a: ("signal", 9, "", "")
        )  # no answer: never "checkout"
        self.assertIsNone(E.update_strategies(r, "/p"))

    # oracle: SPECIFIED (marker lifecycle outcomes on real temp dirs, never-overwrite, unknown-never-none and ENOLCK-not-busy are hand-stated from the requirement)
    def test_write_marker_round_trip(self):
        import tempfile

        d = tempfile.mkdtemp(prefix="sync_unit_marker.")
        try:
            self.assertIsNone(E.read_marker(d))
            self.assertEqual(
                E.write_marker(d, "fast-forward", SHA, "r1", "r1:1:1"), E.MARKER_WRITTEN
            )
            self.assertEqual(E.read_marker(d), "fast-forward")
            self.assertEqual(E.marker_write_id(d), "r1:1:1")
            before = read_bytes(
                os.path.join(d, E.WRITE_MARKER)
            )  # round 8 (RV7-1): never overwritten
            self.assertEqual(
                E.write_marker(d, "advance-pin", SHA, "r2", "r2:1:1"), E.MARKER_EXISTS
            )
            self.assertEqual(read_bytes(os.path.join(d, E.WRITE_MARKER)), before)
            E.clear_marker(d)
            self.assertIsNone(E.read_marker(d))
            E.clear_marker(d)  # absent: no error
            with open(os.path.join(d, E.WRITE_MARKER), "w") as fh:
                fh.write("{garbage")
            self.assertEqual(
                E.read_marker(d), "unknown"
            )  # unreadable is never "no marker"
            os.unlink(os.path.join(d, E.WRITE_MARKER))
            os.symlink("/nonexistent/x", os.path.join(d, E.WRITE_MARKER))
            # never written through a link (O_EXCL: the link itself is "already there")
            self.assertEqual(
                E.write_marker(d, "fast-forward", SHA, "r1"), E.MARKER_EXISTS
            )
            # review round 9: a link at the marker path is no marker (never opened); in_progress reports it
            self.assertIsNone(E.read_marker(d))
            self.assertIn("write-marker-path-not-a-file:symlink", E.in_progress(d))
            self.assertIsNone(E.marker_write_id(d))
            os.unlink(os.path.join(d, E.WRITE_MARKER))
            self.assertEqual(
                E.write_marker("", "fast-forward", SHA, "r1"), E.MARKER_UNWRITABLE
            )  # no git dir
            open(os.path.join(d, "index.lock"), "w").close()
            self.assertEqual(E.locks_left(d, "main"), ["index.lock"])
            os.unlink(os.path.join(d, "index.lock"))
        finally:
            os.rmdir(d)

    # oracle: SPECIFIED (blocker-reason lists for hand-built records are stated from the reason policy, with negative controls asserting absent reasons)
    def test_marker_attribution_reasons(self):
        rec = {
            "initialised": True,
            "kind": "root",
            "branch": "main",
            "dirty": True,
            "in_progress": ["index.lock"],
            "write_interrupted_earlier": "fast-forward",
            "upstream_state": "linear",
        }
        reasons = E.reasons_for(rec, False, "main")
        self.assertIn("write-interrupted-earlier:fast-forward", reasons)
        self.assertIn("dirty-tree-since-write-interrupted", reasons)
        self.assertIn("in-progress-since-write-interrupted:index.lock", reasons)
        self.assertNotIn("dirty-tree", reasons)
        rec.update(
            dirty=False, in_progress=[]
        )  # a marker that left nothing is not a reason
        self.assertEqual(
            [x for x in E.reasons_for(rec, False, "main") if "write" in x], []
        )

    # oracle: SPECIFIED (a real pty prompt must end False on a stop and read y otherwise; observed from the real tty, expected hand-stated)
    def test_prompt_ends_on_a_stop_signal(
        self,
    ):  # RV5-5: the wait is never a blocking read
        import time as t_

        F = fresh_engine("sync_engine_r6_tty")
        master, slave = os.openpty()
        try:
            tty = object.__new__(F.Tty)
            tty.fd = slave
            F.STOP_REQUESTED.set()
            import threading as th_

            got = []
            w = th_.Thread(target=lambda: got.append(tty.ask("Proceed?")), daemon=True)
            t0 = t_.monotonic()
            w.start()
            w.join(
                3
            )  # bounded: an engine that waits for Enter fails this ASSERTION, never by the suite timeout (Q12)
            ended = not w.is_alive()
            if not ended:
                os.write(
                    master, b"\n"
                )  # release the waiting prompt so the test process can end
                w.join(5)
            self.assertTrue(ended, "the prompt did not end on the stop signal")
            self.assertEqual(got, [False])
            self.assertLess(t_.monotonic() - t0, 2)
            F.STOP_REQUESTED.clear()
            os.write(master, b"y\n")  # control: an answer is still read
            self.assertTrue(tty.ask("Proceed?"))
        finally:
            os.close(master)
            os.close(slave)


class RoundSeven(unittest.TestCase):  # review round 7 (RV6-1 .. RV6-3)
    def runner(self, F, deadline_in):
        seen = []

        def spawn(git_bin, repo, args, env, limit, level=1):
            F.check_git_args(args)
            seen.append(tuple(args))
            return "exit", 0, "", ""

        F.proc_run_git = spawn
        return F.Runner(
            "/nonexistent/git", 7, F.time.monotonic() + deadline_in, 1234
        ), seen

    # oracle: INVARIANT (the predicate and the real run must agree for every stop/deadline/final combination, with the independent spawn-stub record seen==[] as the observed side)
    def test_write_refused_now_is_runs_own_refusal(
        self,
    ):  # RV6-1: the pre-check and r.run never disagree
        for stop in (False, True):
            for hard in (False, True):
                for left in (30, -1):
                    for final in (False, True):
                        F = fresh_engine("sync_engine_r7_pred")
                        r, seen = self.runner(F, left)
                        if stop:
                            F.STOP_REQUESTED.set()
                        if stop and hard:
                            F.HARD_STOP.set()
                        tok = live_token(self, F, r)
                        pred = r.write_refused_now(final=final)
                        res = r.run(
                            "/r",
                            ["merge", "--ff-only", total],
                            ok=(0,),
                            write=True,
                            final=final,
                            token=tok,
                        )
                        self.assertEqual(
                            pred, not res.started, (stop, hard, left, final)
                        )
                        self.assertEqual(pred, seen == [], (stop, hard, left, final))

    # oracle: SPECIFIED (started flag per hand-listed result kind, true exactly when a process existed)
    def test_started_is_false_only_without_a_process(self):
        F = fresh_engine("sync_engine_r7_started")
        r, _seen = self.runner(F, 30)
        # refused by the allow-list (round 8: with a live token, else the token check would refuse it first)
        pushed = r.run(
            "/r", ["push", "origin"], ok=(0,), write=True, token=live_token(self, F, r)
        )
        self.assertEqual((pushed.why, pushed.started), ("refused", False))
        for kind, code, started in (
            ("not-runnable", None, False),
            ("exit", 0, True),
            ("exit", 5, True),
            ("signal", 9, True),
            ("timeout", None, True),
            ("output-too-large", None, True),
        ):
            F.proc_run_git = lambda *a, _k=kind, _c=code, **kw: (_k, _c, "", "")
            res = r.run(
                "/r",
                ["merge", "--ff-only", total],
                ok=(0, 1, 128),
                write=True,
                token=live_token(self, F, r),
            )
            self.assertEqual(res.started, started, kind)
        F.STOP_REQUESTED.set()
        self.assertFalse(
            r.run("/r", ["remote"], ok=(0,)).started
        )  # interrupted before spawn
        F.STOP_REQUESTED.clear()
        r2, _ = self.runner(F, -1)
        self.assertFalse(
            r2.run("/r", ["remote"], ok=(0,)).started
        )  # deadline before spawn

    # oracle: SPECIFIED (marker lifecycle outcomes on real temp dirs, never-overwrite, unknown-never-none and ENOLCK-not-busy are hand-stated from the requirement)
    def test_half_written_marker_is_removed(
        self,
    ):  # a created but unwritten marker would read 'unknown' later
        import tempfile

        F = fresh_engine("sync_engine_r7_half")
        d = tempfile.mkdtemp(prefix="sync_unit_r7.")
        real_os = F.os

        class FailingWrite:
            def __getattr__(self, name):
                if name in ("write", "fsync"):

                    def boom(*a):
                        raise OSError(28, "No space left on device")

                    return boom
                return getattr(real_os, name)

        try:
            F.os = FailingWrite()
            self.assertEqual(
                F.write_marker(d, "fast-forward", SHA, "r1"), F.MARKER_UNWRITABLE
            )
            F.os = real_os
            self.assertFalse(os.path.exists(os.path.join(d, F.WRITE_MARKER)))
            self.assertIsNone(F.read_marker(d))
            with open(
                os.path.join(d, F.WRITE_MARKER), "w"
            ) as fh:  # an EARLIER marker is never removed by a failure
                fh.write(json.dumps({"op": "advance-pin"}))
            F.os = FailingWrite()
            self.assertEqual(
                F.write_marker(d, "fast-forward", SHA, "r1"), F.MARKER_EXISTS
            )
            F.os = real_os
            self.assertTrue(os.path.exists(os.path.join(d, F.WRITE_MARKER)))
            self.assertEqual(F.read_marker(d), "advance-pin")  # its content too
        finally:
            F.os = real_os
            for n in os.listdir(d):
                os.unlink(os.path.join(d, n))
            os.rmdir(d)

    # oracle: SPECIFIED (blocker-reason lists for hand-built records are stated from the reason policy, with negative controls asserting absent reasons)
    def test_lock_only_leftover_is_attributed(
        self,
    ):  # RV6-2 (mutant RV6B): an in-progress-only leftover
        rec = {
            "initialised": True,
            "kind": "root",
            "branch": "main",
            "dirty": False,
            "in_progress": ["index.lock"],
            "write_interrupted_earlier": "fast-forward",
            "upstream_state": "linear",
        }
        reasons = E.reasons_for(rec, False, "main")
        self.assertIn("write-interrupted-earlier:fast-forward", reasons)
        self.assertIn("in-progress-since-write-interrupted:index.lock", reasons)
        self.assertNotIn("in-progress:index.lock", reasons)

    # oracle: SPECIFIED (marker lifecycle outcomes on real temp dirs, never-overwrite, unknown-never-none and ENOLCK-not-busy are hand-stated from the requirement)
    def test_flock_error_is_not_another_run(
        self,
    ):  # RV6-3 (mutant RV6E): ENOLCK is not EWOULDBLOCK
        import errno
        import tempfile

        F = fresh_engine("sync_engine_r7_flock")
        d = tempfile.mkdtemp(prefix="sync_unit_r7l.")
        real = F.fcntl

        class Flock:
            def __init__(self, exc):
                self.exc = exc

            def flock(self, fd, how):
                raise self.exc

            def __getattr__(self, name):
                return getattr(real, name)

        x = type("X", (), {})()
        x.rec = {"_common_dir": d}
        try:
            for exc, held in (
                (OSError(errno.ENOLCK, "No locks available"), False),
                (BlockingIOError(errno.EWOULDBLOCK, "busy"), True),
            ):
                fds = []
                F.fcntl = Flock(exc)
                got = F.lock_repositories([x], "/nonexistent-root-common", fds)
                F.fcntl = real
                for fd_ in fds:
                    os.close(fd_)
                self.assertEqual(
                    (got[0], got[1]),
                    (
                        os.path.join(os.path.realpath(d), "helix-sync-upstreams.lock"),
                        held,
                    ),
                    exc,
                )
        finally:
            F.fcntl = real
            for n in os.listdir(d):
                os.unlink(os.path.join(d, n))
            os.rmdir(d)


class RoundEight(
    unittest.TestCase
):  # review round 8 (RV7-1): the per-git-dir marker state machine
    def setUp(self):
        import tempfile

        self.d = tempfile.mkdtemp(prefix="sync_unit_r8.")
        self.r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600, 4321)
        self.r.run_id = "r8"
        self.r.register_site(self.d, self.d, "main")

    def tearDown(self):
        for n in os.listdir(self.d):
            os.unlink(os.path.join(self.d, n))
        os.rmdir(self.d)

    # oracle: SPECIFIED (the allowed state-transition set is hand-listed and compared for every ordered pair of states)
    def test_transition_table_is_exactly_the_declared_one(self):
        states = (
            E.GD_NONE,
            E.GD_EARLIER,
            E.GD_WRITING,
            E.GD_KILLED,
            E.GD_INTERRUPTED,
            E.GD_CLEARED,
        )
        allowed = {
            (E.GD_NONE, E.GD_WRITING),
            (E.GD_NONE, E.GD_EARLIER),
            (E.GD_NONE, E.GD_CLEARED),
            (E.GD_CLEARED, E.GD_WRITING),
            (E.GD_WRITING, E.GD_CLEARED),
            (E.GD_WRITING, E.GD_KILLED),
            (E.GD_WRITING, E.GD_INTERRUPTED),
        }
        for a in states:
            for b in states:
                r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600)
                if a != E.GD_NONE:
                    r.gitdirs[os.path.realpath(self.d)] = a
                self.assertEqual(r.gd_move(self.d, b), (a, b) in allowed, (a, b))
                self.assertEqual(
                    r.gd_state(self.d), b if (a, b) in allowed else a, (a, b)
                )
        self.assertEqual(
            set(E.GD_UNRESOLVED),
            {E.GD_EARLIER, E.GD_WRITING, E.GD_KILLED, E.GD_INTERRUPTED},
        )

    # oracle: SPECIFIED (write-block reasons, token refusals and marker states over real temp git dirs are hand-stated from the marker state machine)
    def test_every_unresolved_state_blocks_a_write(self):
        self.assertIsNone(E.gitdir_write_block(self.r, self.d))
        self.assertEqual(E.gitdir_write_block(self.r, ""), "unknown-git-dir")
        for st in E.GD_UNRESOLVED:
            self.r.gitdirs[os.path.realpath(self.d)] = st
            self.assertEqual(
                E.gitdir_write_block(self.r, self.d), "earlier-write-unresolved:" + st
            )
        self.r.gitdirs[os.path.realpath(self.d)] = E.GD_CLEARED
        self.assertIsNone(E.gitdir_write_block(self.r, self.d))
        open(os.path.join(self.d, "index.lock"), "w").close()
        self.assertEqual(E.gitdir_write_block(self.r, self.d), "in-progress:index.lock")
        os.unlink(os.path.join(self.d, "index.lock"))
        open(os.path.join(self.d, E.WRITE_MARKER), "w").close()
        self.assertEqual(E.gitdir_write_block(self.r, self.d), "write-marker-present")

    # oracle: SPECIFIED (write-block reasons, token refusals and marker states over real temp git dirs are hand-stated from the marker state machine)
    def test_token_refusals(self):
        self.assertEqual(self.r.token_refusal(None), "no-write-token")
        tok, why = E.begin_write(self.r, self.d, "fast-forward", SHA)
        self.assertIsNone(why)
        self.assertIsNone(self.r.token_refusal(tok))
        self.assertTrue(tok.write_id.startswith("r8:"))
        self.assertEqual(E.marker_write_id(self.d), tok.write_id)
        os.unlink(os.path.join(self.d, E.WRITE_MARKER))
        E.write_marker(self.d, "fast-forward", SHA, "other", "other:1:1")
        self.assertEqual(self.r.token_refusal(tok), "write-marker-not-ours")
        E.end_write(
            self.r,
            tok,
            E.GitResult(False, None, "", "", "write-marker-not-ours", started=False),
        )
        self.assertEqual(
            E.marker_write_id(self.d), "other:1:1"
        )  # a foreign marker is never removed
        self.assertEqual(self.r.gd_state(self.d), E.GD_INTERRUPTED)
        self.assertEqual(self.r.token_refusal(tok), "write-token-stale")

    # oracle: SPECIFIED (write-block reasons, token refusals and marker states over real temp git dirs are hand-stated from the marker state machine)
    def test_end_write_transitions(self):
        cases = (
            (E.GitResult(True, 0, "", "", None), E.GD_CLEARED, False, True),
            (
                E.GitResult(True, 1, "", "", None),
                E.GD_CLEARED,
                False,
                True,
            ),  # RV7E: answered, settled: clears
            # review round 9 (RV8-1): answered, but the repository shows a half-done write: marker kept
            (E.GitResult(True, 128, "", "", None), E.GD_INTERRUPTED, True, False),
            (
                E.GitResult(False, None, "", "", "refused", started=False),
                E.GD_CLEARED,
                False,
                True,
            ),
            (
                E.GitResult(False, None, "", "", "refused", started=False),
                E.GD_CLEARED,
                False,
                False,
            ),
            (E.GitResult(False, None, "", "", "write-killed"), E.GD_KILLED, True, True),
            (E.GitResult(False, 9, "", "", "signal"), E.GD_INTERRUPTED, True, True),
        )
        for res, state, kept, settled in cases:
            r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600)
            r.run_id = "r8"
            r.register_site(self.d, self.d, None)
            tok, why = E.begin_write(r, self.d, "advance-pin", SHA)
            self.assertIsNone(why)
            E.end_write(r, tok, res, settled)
            self.assertEqual(r.gd_state(self.d), state, res.why)
            self.assertEqual(
                os.path.exists(os.path.join(self.d, E.WRITE_MARKER)), kept, res.why
            )
            if kept:
                os.unlink(os.path.join(self.d, E.WRITE_MARKER))
        E.end_write(
            self.r, None, E.GitResult(True, 0, "", "", None)
        )  # no token: nothing to end, no error

    # oracle: SPECIFIED (write-block reasons, token refusals and marker states over real temp git dirs are hand-stated from the marker state machine)
    def test_begin_write_never_overwrites_and_reports_unwritable(self):
        E.write_marker(self.d, "fast-forward", SHA, "earlier", "earlier:1:1")
        tok, why = E.begin_write(self.r, self.d, "fast-forward", SHA)
        self.assertEqual((tok, why), (None, "blocked:write-marker-present"))
        self.assertEqual(E.marker_write_id(self.d), "earlier:1:1")
        os.unlink(os.path.join(self.d, E.WRITE_MARKER))
        gone = os.path.join(self.d, "no-such-dir")
        self.r.register_site(gone, gone, "main")
        tok, why = E.begin_write(self.r, gone, "fast-forward", SHA)
        self.assertEqual((tok, why), (None, "blocked:write-marker-unwritable"))
        self.assertEqual(self.r.gd_state(gone), E.GD_NONE)


class RoundNine(
    unittest.TestCase
):  # review round 9: the path access layer and the lock sets (RV8-1 .. RV8-4)
    def setUp(self):
        import tempfile

        self.d = tempfile.mkdtemp(prefix="sync_unit_r9.")
        self.r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600, 4321)
        self.r.run_id = "r9"
        self.r.register_site(self.d, self.d, "main")

    def tearDown(self):
        import shutil

        shutil.rmtree(self.d)  # a mkdtemp directory of this test, never anything else

    def kinds(self):
        """{kind: path} with one object of every kind the engine may meet at a path it reads."""
        import socket

        k = {}
        k["fifo"] = os.path.join(self.d, "fifo")
        os.mkfifo(k["fifo"])
        k["dir"] = os.path.join(self.d, "dir")
        os.mkdir(k["dir"])
        k["symlink"] = os.path.join(self.d, "ln")
        os.symlink("/dev/zero", k["symlink"])
        k["socket"] = os.path.join(self.d, "s")
        old = os.getcwd()
        os.chdir(self.d)
        try:
            so = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            so.bind("s")
            so.close()
        finally:
            os.chdir(old)
        k["char-device"] = "/dev/null"
        return k

    # oracle: INVARIANT (never-blocks and never-touches-non-regular property over real fifo, socket, symlink, char-device objects, guarded by a SIGALRM bound)
    def test_fs_read_never_opens_a_non_regular_file(self):
        import signal as sig

        sig.signal(
            sig.SIGALRM,
            lambda *a: (_ for _ in ()).throw(AssertionError("fs_read blocked")),
        )
        sig.alarm(
            10
        )  # a blocking open on the FIFO (the r8 defect, RV8-2) would end here, never hang the suite
        try:
            for kind, path in self.kinds().items():
                self.assertEqual(
                    E.fs_read(path, 4096), ("not-regular:" + kind, b""), kind
                )
        finally:
            sig.alarm(0)
        f = os.path.join(self.d, "f")
        with open(f, "wb") as fh:
            fh.write(b"abc")
        self.assertEqual(E.fs_read(f, 3), ("ok", b"abc"))
        self.assertEqual(E.fs_read(f, 2), ("too-large", b""))  # never half-read
        self.assertEqual(E.fs_read(os.path.join(self.d, "nope"), 9), ("absent", b""))

    # oracle: INVARIANT (never-blocks and never-touches-non-regular property over real fifo, socket, symlink, char-device objects, guarded by a SIGALRM bound)
    def test_fs_read_refuses_a_fifo_swapped_in_after_the_lstat(self):
        f = os.path.join(self.d, "f")
        fifo = os.path.join(self.d, "fifo")
        os.mkfifo(fifo)
        open(f, "w").close()
        real = E.path_kind

        def swap(path):
            k = real(path)
            if path == f:
                os.unlink(f)
                os.rename(fifo, f)
            return k

        E.path_kind = swap
        import signal as sig

        sig.signal(
            sig.SIGALRM,
            lambda *a: (_ for _ in ()).throw(AssertionError("fs_read blocked")),
        )
        sig.alarm(10)
        try:
            self.assertEqual(
                E.fs_read(f, 9), ("not-regular:fifo", b"")
            )  # fstat on the open descriptor
        finally:
            sig.alarm(0)
            E.path_kind = real

    # oracle: INVARIANT (never-blocks and never-touches-non-regular property over real fifo, socket, symlink, char-device objects, guarded by a SIGALRM bound)
    def test_fs_remove_removes_regular_files_only_and_never_raises(self):
        for kind, path in self.kinds().items():
            self.assertEqual(E.fs_remove(path), "not-regular:" + kind, kind)
            self.assertNotEqual(E.path_kind(path), "absent", kind)  # left untouched
        f = os.path.join(self.d, "f")
        open(f, "w").close()
        self.assertEqual(E.fs_remove(f), "removed")
        self.assertEqual(E.fs_remove(f), "absent")
        box = os.path.join(self.d, "box")
        os.mkdir(box)
        open(os.path.join(box, "g"), "w").close()
        os.chmod(box, 0o500)
        try:
            if os.geteuid() != 0:
                self.assertEqual(E.fs_remove(os.path.join(box, "g")), "failed:EACCES")
        finally:
            os.chmod(box, 0o700)

    # oracle: INVARIANT (never-blocks and never-touches-non-regular property over real fifo, socket, symlink, char-device objects, guarded by a SIGALRM bound)
    def test_clear_marker_on_every_kind_reports_and_keeps_it(self):  # RV8-4
        mp = os.path.join(self.d, E.WRITE_MARKER)
        os.mkdir(mp)
        self.assertEqual(E.clear_marker(self.d), "not-regular:dir")
        self.assertEqual(E.path_kind(mp), "dir")
        self.assertIsNone(E.read_marker(self.d))
        self.assertIn("write-marker-path-not-a-file:dir", E.in_progress(self.d))
        self.assertEqual(E.gitdir_write_block(self.r, self.d), "write-marker-present")
        os.rmdir(mp)
        os.mkfifo(mp)
        import signal as sig

        sig.signal(
            sig.SIGALRM,
            lambda *a: (_ for _ in ()).throw(AssertionError("marker read blocked")),
        )
        sig.alarm(10)
        try:  # RV8-2: every marker reader on a FIFO answers at once
            self.assertIsNone(E.read_marker(self.d))
            self.assertIsNone(E.marker_write_id(self.d))
            self.assertIn("write-marker-path-not-a-file:fifo", E.in_progress(self.d))
            self.assertEqual(E.clear_marker(self.d), "not-regular:fifo")
        finally:
            sig.alarm(0)
        self.assertEqual(E.path_kind(mp), "fifo")

    # oracle: INVARIANT (never-blocks and never-touches-non-regular property over real fifo, socket, symlink, char-device objects, guarded by a SIGALRM bound)
    def test_fs_open_lock_refuses_non_regular_objects(self):
        import signal as sig

        sig.signal(
            sig.SIGALRM,
            lambda *a: (_ for _ in ()).throw(AssertionError("lock open blocked")),
        )
        sig.alarm(10)
        try:
            for kind, path in self.kinds().items():
                if kind == "char-device":
                    continue  # /dev/null is not ours to open read-write here
                fd, why = E.fs_open_lock(path)
                self.assertIsNone(fd, kind)
                self.assertTrue(why, kind)
        finally:
            sig.alarm(0)
        fd, why = E.fs_open_lock(os.path.join(self.d, "lock"))
        self.assertIsNone(why)
        os.close(fd)
        self.assertEqual(E.path_kind(os.path.join(self.d, "lock")), "regular")

    # oracle: INVARIANT (never-blocks and never-touches-non-regular property over real fifo, socket, symlink, char-device objects, guarded by a SIGALRM bound)
    def test_fetched_branches_on_a_fifo_answers_at_once(self):
        fifo = os.path.join(self.d, "FETCH_HEAD")
        os.mkfifo(fifo)
        import signal as sig

        sig.signal(
            sig.SIGALRM,
            lambda *a: (_ for _ in ()).throw(AssertionError("FETCH_HEAD read blocked")),
        )
        sig.alarm(10)
        try:
            self.assertIsNone(E.fetched_branches(fifo))
        finally:
            sig.alarm(0)

    # oracle: GOLDEN_MASTER (expected lock-name lists are the ground truth previously measured on real git, hand-copied into the test)
    def test_lock_sets_follow_the_measured_ground_truth(self):
        g = self.d

        def labels(sub, common=None, branch="main"):
            return [n for n, _ in E.lock_paths(g, common or g, branch, sub)]

        self.assertEqual(
            labels("merge"),
            [
                "index.lock",
                "HEAD.lock",
                "ORIG_HEAD.lock",
                "AUTO_MERGE.lock",
                "packed-refs.lock",
                "refs/heads/main.lock",
                "reftable/tables.list.lock",
            ],
        )
        self.assertEqual(
            labels("checkout"),
            [
                "index.lock",
                "HEAD.lock",
                "AUTO_MERGE.lock",
                "packed-refs.lock",
                "reftable/tables.list.lock",
            ],
        )
        self.assertEqual(labels("add"), ["index.lock"])
        wt = os.path.join(g, "worktrees", "w")
        os.makedirs(wt)
        got = dict(E.lock_paths(wt, g, "main", "merge"))
        self.assertEqual(
            got["HEAD.lock"], os.path.join(wt, "HEAD.lock")
        )  # per worktree
        self.assertEqual(
            got["common:refs/heads/main.lock"], os.path.join(g, "refs/heads/main.lock")
        )
        self.assertNotIn(
            os.path.join(g, "HEAD.lock"), got.values()
        )  # the main worktree's HEAD.lock: not taken
        for name in (
            "HEAD.lock",
            "ORIG_HEAD.lock",
            "AUTO_MERGE.lock",
            "packed-refs.lock",
        ):
            open(os.path.join(g, name), "w").close()
            self.assertEqual(
                E.gitdir_write_block(self.r, g), "in-progress:" + name, name
            )
            os.unlink(os.path.join(g, name))
        os.makedirs(os.path.join(g, "refs", "heads"))
        open(os.path.join(g, "refs", "heads", "main.lock"), "w").close()
        self.assertEqual(
            E.gitdir_write_block(self.r, g), "in-progress:refs/heads/main.lock"
        )
        os.unlink(os.path.join(g, "refs", "heads", "main.lock"))
        open(
            os.path.join(g, "refs", "heads", "other.lock"), "w"
        ).close()  # golden-FALSE: not taken for main
        self.assertIsNone(E.gitdir_write_block(self.r, g))
        open(
            os.path.join(g, "config.lock"), "w"
        ).close()  # golden-FALSE: measured, no effect on a write
        self.assertIsNone(E.gitdir_write_block(self.r, g))

    # oracle: SPECIFIED (write-block reasons, token refusals and marker states over real temp git dirs are hand-stated from the marker state machine)
    def test_an_uninspected_git_dir_is_never_written(self):
        other = os.path.join(self.d, "other")
        os.mkdir(other)
        self.assertEqual(E.gitdir_write_block(self.r, other), "unknown-git-dir")
        self.assertEqual(
            E.begin_write(self.r, other, "fast-forward", SHA),
            (None, "blocked:unknown-git-dir"),
        )
        self.assertEqual(os.listdir(other), [])

    def settle(self, head_now, index_now, rc=128, op="fast-forward"):
        def answer(repo, a):
            if a[:2] == ["ls-files", "-s"]:
                return "exit", 0, index_now, ""
            if a[0] == "rev-parse":
                return "exit", 0, head_now + "\n", ""
            return "exit", 0, "", ""

        r = scripted_runner(answer)
        repo = E.Repo("/nonexistent/w", ".", 0, None)
        repo.rec.update(head_before=SHA, branch="main", _gitdir=self.d)
        return E.write_settled(
            r, repo, op, "b" * 40, E.GitResult(True, rc, "", "", None), "I0"
        )

    # oracle: SPECIFIED (settled true/false for each hand-built head/index/gitlink change is stated from the half-done-write policy)
    def test_write_settled(
        self,
    ):  # RV8-1: an answered failure that changed the index or HEAD is NOT settled
        self.assertTrue(
            self.settle(SHA, "I0")
        )  # refused cleanly: settled, the marker may go
        self.assertFalse(
            self.settle(SHA, "I1")
        )  # the index changed (git's half-applied merge)
        self.assertFalse(self.settle("c" * 40, "I0"))  # HEAD moved although git failed
        self.assertTrue(
            self.settle("c" * 40, "I1", rc=0)
        )  # exit 0: git completed; step 6 checks HEAD
        r = scripted_runner(
            lambda repo, a: ("signal", 9, "", "")
        )  # a read that does not answer: not settled
        repo = E.Repo("/nonexistent/w", ".", 0, None)
        repo.rec.update(head_before=SHA, branch="main", _gitdir=self.d)
        self.assertFalse(
            E.write_settled(
                r, repo, "follow-pin", SHA, E.GitResult(True, 1, "", "", None), "I0"
            )
        )

    # oracle: SPECIFIED (write-block reasons, token refusals and marker states over real temp git dirs are hand-stated from the marker state machine)
    def test_end_write_never_removes_a_marker_that_is_not_its_own(self):
        tok, why = E.begin_write(self.r, self.d, "fast-forward", SHA)
        self.assertIsNone(why)
        os.unlink(os.path.join(self.d, E.WRITE_MARKER))
        E.write_marker(
            self.d, "fast-forward", SHA, "other", "other:1:1"
        )  # replaced while git ran
        E.end_write(self.r, tok, E.GitResult(True, 0, "", "", None), True)
        self.assertEqual(E.marker_write_id(self.d), "other:1:1")


class RoundTen(unittest.TestCase):  # review round 10 (RV9-1 .. RV9-6)
    def setUp(self):
        import tempfile

        self.d = tempfile.mkdtemp(prefix="sync_unit_r10.")

    def tearDown(self):
        import shutil

        shutil.rmtree(self.d)  # a mkdtemp directory of this test, never anything else

    # oracle: DERIVED (expected lock paths are rebuilt independently with os.path.join from the branch and git dir, with golden-FALSE lock files for other branches)
    def test_branch_parameter_of_the_lock_path(
        self,
    ):  # RV9-1 / Z04: the branch is substituted, never assumed
        g = self.d
        for br in ("main", "dev", "feature/x", "a.b-c/d_e"):
            got = dict(E.lock_paths(g, g, br, "merge"))
            self.assertEqual(
                got[f"refs/heads/{br}.lock"],
                os.path.join(g, "refs", "heads", *(br + ".lock").split("/")),
            )
            self.assertEqual(
                [n for n in got if n.startswith("refs/heads/")],
                [f"refs/heads/{br}.lock"],
                br,
            )
        self.assertEqual(
            [n for n, _ in E.lock_paths(g, g, None, "merge") if "refs/heads" in n], []
        )  # unknown: none
        r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600, 4321)
        r.register_site(g, g, "feature/x")
        os.makedirs(os.path.join(g, "refs", "heads", "feature"))
        for other in (
            "refs/heads/main.lock",
            "refs/heads/x.lock",
            "refs/heads/feature.lock",
        ):  # golden-FALSE
            open(os.path.join(g, other), "w").close()
            self.assertIsNone(E.gitdir_write_block(r, g), other)
            os.unlink(os.path.join(g, other))
        open(os.path.join(g, "refs/heads/feature/x.lock"), "w").close()
        self.assertEqual(
            E.gitdir_write_block(r, g), "in-progress:refs/heads/feature/x.lock"
        )

    # oracle: DERIVED (expected lock paths are rebuilt independently with os.path.join from the branch and git dir, with golden-FALSE lock files for other branches)
    def test_git_dir_and_common_dir_parameters(
        self,
    ):  # RV9-1: per-worktree names in the git dir, ref locks in common
        common = self.d
        wt = os.path.join(common, "worktrees", "id1")
        other = os.path.join(common, "worktrees", "id2")
        os.makedirs(wt)
        os.makedirs(other)
        got = dict(E.lock_paths(wt, common, "dev"))
        for n in E.WRITE_LOCKS:
            self.assertEqual(got[n], os.path.join(wt, n), n)
        for n in (
            "packed-refs.lock",
            "refs/heads/dev.lock",
            "reftable/tables.list.lock",
        ):
            self.assertEqual(got["common:" + n], os.path.join(common, n), n)
        self.assertFalse(
            [p for p in got.values() if p.startswith(other + os.sep)]
        )  # another worktree id: never
        for name in ("MERGE_HEAD", "HEAD.lock"):
            for base, busy in ((wt, True), (other, False), (common, False)):
                open(os.path.join(base, name), "w").close()
                self.assertEqual(
                    bool(E.in_progress(wt, common, "dev")), busy, (name, base)
                )
                os.unlink(os.path.join(base, name))
        for base, busy in (
            (wt, True),
            (other, False),
            (common, False),
        ):  # the marker path: this git dir only
            os.mkfifo(os.path.join(base, E.WRITE_MARKER))
            self.assertEqual(
                "write-marker-path-not-a-file:fifo" in E.in_progress(wt, common, "dev"),
                busy,
                base,
            )
            os.unlink(os.path.join(base, E.WRITE_MARKER))
        self.assertEqual(E.marker_path(wt), os.path.join(wt, E.WRITE_MARKER))
        r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600, 4321)
        r.register_site(wt, common, "dev")
        self.assertEqual(r.site(wt), (common, "dev"))
        open(os.path.join(common, "packed-refs.lock"), "w").close()
        self.assertEqual(
            E.gitdir_write_block(r, wt), "in-progress:common:packed-refs.lock"
        )

    # oracle: SPECIFIED (marker read status per hand-listed file content, too-large and unreadable are unknown never None)
    def test_marker_read_statuses(
        self,
    ):  # RV9-2 / Z11: a too-large or unreadable marker is 'unknown', never None
        mp = os.path.join(self.d, E.WRITE_MARKER)
        with open(mp, "w") as f:
            f.write(json.dumps({"op": "fast-forward", "pad": "x" * (E.MARKER_READ_CAP + 10)}))
        self.assertEqual(E.fs_read(mp, E.MARKER_READ_CAP)[0], "too-large")
        self.assertEqual(E.read_marker(self.d), "unknown")
        os.unlink(mp)
        with open(mp, "w") as f:
            f.write(json.dumps({"op": "fast-forward"}))
        self.assertEqual(E.read_marker(self.d), "fast-forward")
        if os.geteuid() != 0:
            os.chmod(mp, 0)
            self.assertEqual(E.read_marker(self.d), "unknown")
            os.chmod(mp, 0o600)
        os.unlink(mp)
        self.assertIsNone(E.read_marker(self.d))

    def staged(self, links_now, rc=128, answer=True):
        child_gitlink = SHA
        parent = E.Repo("/nonexistent/p", ".", 0, None)
        repo = E.Repo("/nonexistent/p/libs/a", "libs/a", 1, parent)
        repo.rec.update(
            path_in_parent="libs/a",
            recorded_gitlink=child_gitlink,
            head_before=SHA,
            branch=None,
        )

        def answer_(repo_, a):
            if not answer:
                return "signal", 9, "", ""
            if a[:2] == ["ls-files", "-s"] and repo_ == parent.abspath:
                return (
                    "exit",
                    0,
                    "".join(f"160000 {s} 0\t{p}\0" for p, s in links_now.items()),
                    "",
                )
            return "exit", 0, "", ""

        r = scripted_runner(answer_)
        return E.write_settled(
            r, repo, "stage-pin", "b" * 40, E.GitResult(True, rc, "", "", None), None
        )

    # oracle: SPECIFIED (settled true/false for each hand-built head/index/gitlink change is stated from the half-done-write policy)
    def test_failed_stage_pin_settled_only_when_the_gitlink_is_unchanged(
        self,
    ):  # RV9-3 / Z01
        self.assertTrue(
            self.staged({"libs/a": SHA})
        )  # git refused before writing: the recorded gitlink is still there
        self.assertFalse(
            self.staged({"libs/a": "c" * 40})
        )  # the failed add changed the gitlink: NOT settled
        self.assertFalse(
            self.staged({})
        )  # the gitlink is gone from the index: NOT settled
        self.assertFalse(
            self.staged({"libs/a": SHA}, answer=False)
        )  # an unanswered read: NOT settled
        self.assertTrue(
            self.staged({"libs/a": "c" * 40}, rc=0)
        )  # exit 0: git completed the stage-pin

    # oracle: SPECIFIED (settled true/false for each hand-built head/index/gitlink change is stated from the half-done-write policy)
    def test_failed_write_settled_check_reads_head_index_and_work_tree(
        self,
    ):  # RV9-6 + CON-537: the compare
        def answer(repo, a):
            if a[:2] == ["ls-files", "-s"]:
                return "exit", 0, "I0", ""
            if a[0] == "rev-parse":
                return "exit", 0, SHA + "\n", ""
            return "exit", 0, "", ""  # CHANGED_ARGS: git itself leaves the untracked stray_by_write.txt out

        r = scripted_runner(answer)
        repo = E.Repo("/nonexistent/w", ".", 0, None)
        repo.rec.update(head_before=SHA, branch="main", _gitdir=self.d)
        self.assertTrue(
            E.write_settled(
                r,
                repo,
                "fast-forward",
                "b" * 40,
                E.GitResult(True, 128, "", "", None),
                "I0",
            )
        )
        # CON-537 moved this pin: the failed write is settled only after ONE work-tree read (status), and the set is
        # asserted EXACTLY so a fourth read appears here. An UNTRACKED path alone is never the write's: still settled.
        self.assertEqual(
            sorted({a[0] for _, a in r.seen}),
            ["ls-files", "ls-tree", "rev-parse", "status"],
        )

        # CON-537: once a TRACKED path differs from the unchanged index the compare decides, so removing the compare
        # (the old HEAD+index-only reading) returns True here and this assertion FAILS: the pin is not a rubber stamp.
        def answer_tracked(repo, a):
            if a[:2] == ["ls-files", "-s"]:
                return "exit", 0, "I0", ""
            if a[0] == "rev-parse":
                return "exit", 0, SHA + "\n", ""
            if a[0] == "status":
                return "exit", 0, " M README\0", ""
            return (
                "signal",
                9,
                "",
                "",
            )  # the target tree cannot be read: NOT settled, never a silent settle

        r2 = scripted_runner(answer_tracked)
        self.assertFalse(
            E.write_settled(
                r2,
                repo,
                "fast-forward",
                "b" * 40,
                E.GitResult(True, 128, "", "", None),
                "I0",
            )
        )


class RoundEleven(unittest.TestCase):  # review round 11 (RV10-1 .. RV10-8)
    def setUp(self):
        import tempfile

        self.d = tempfile.mkdtemp(prefix="sync_unit_r11.")

    def tearDown(self):
        import shutil

        shutil.rmtree(self.d)  # a mkdtemp directory of this test, never anything else

    # oracle: SPECIFIED (branch interpretation per hand-listed ref text and valid/invalid branch names follow git ref-name rules written out by hand)
    def test_read_branch_reads_the_full_ref(
        self,
    ):  # RV10-1: --short answers heads/dev beside a tag dev
        seen = []

        def answer(out, rc=0):
            def f(git_bin, repo, args, env, limit, level=1):
                seen.append(list(args))
                E.check_git_args(args)
                return ("exit", rc, out, "")

            return f

        cases = (
            ("refs/heads/dev\n", ("branch", "dev")),
            ("refs/heads/heads/dev\n", ("branch", "heads/dev")),
            ("refs/heads/Dev\n", ("branch", "Dev")),
            ("refs/heads/Feature/X\n", ("branch", "Feature/X")),
            ("refs/heads/feature/x\n", ("branch", "feature/x")),
            ("refs/heads/café\n", ("branch", "café")),
            ("refs/heads/origin/dev\n", ("branch", "origin/dev")),
            ("refs/remotes/origin/dev\n", ("other", None)),
            ("refs/tags/dev\n", ("other", None)),
            ("dev\n", ("unknown", None)),
            ("heads/dev\n", ("unknown", None)),  # a short name: never trusted
            ("refs/heads/dev\nrefs/heads/x\n", ("unknown", None)),
            ("refs/heads/../x\n", ("unknown", None)),
            ("refs/heads/a/../b\n", ("unknown", None)),
            ("refs/heads/x.lock\n", ("unknown", None)),
            ("refs/heads/\n", ("unknown", None)),
            ("refs/heads/-x\n", ("unknown", None)),
            ("refs/heads/a b\n", ("unknown", None)),
            ("refs/heads/.x\n", ("unknown", None)),
            # two lines whose first is outside refs/heads/: malformed, never 'other' (kills AB08)
            ("refs/tags/x\nrefs/heads/main\n", ("unknown", None)),
            ("refs/remotes/o/x\nrefs/heads/y\n", ("unknown", None)),
        )
        for out, want in cases:
            E.proc_run_git = answer(out)
            r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600)
            self.assertEqual(E.read_branch(r, "/r"), want, out)
            self.assertEqual(bool(r.unresolved_for("/r")), want[0] == "unknown", out)
        self.assertTrue(
            seen and all(a == ["symbolic-ref", "-q", "HEAD"] for a in seen), seen
        )

    # oracle: SPECIFIED (branch interpretation per hand-listed ref text and valid/invalid branch names follow git ref-name rules written out by hand)
    def test_symbolic_ref_short_is_refused(
        self,
    ):  # RV10-1: the disambiguating form can never come back
        with self.assertRaises(E.GitRefused):
            E.check_git_args(["symbolic-ref", "--short", "-q", "HEAD"])
        self.assertTrue(E.check_git_args(["symbolic-ref", "-q", "HEAD"]))

    # oracle: DERIVED (expected lock paths are rebuilt independently with os.path.join from the branch and git dir, with golden-FALSE lock files for other branches)
    def test_branch_case_is_kept_in_every_lock_path(
        self,
    ):  # RV10-2 / AA01: Dev.lock is not dev.lock
        g = self.d
        for br in ("Dev", "DEV", "Feature/X", "mIxEd/CaSe/Br", "heads/dev", "café"):
            names = [
                n
                for n, _ in E.lock_paths(g, g, br, "merge")
                if n.startswith("refs/heads/")
            ]
            self.assertEqual(names, [f"refs/heads/{br}.lock"], br)
            self.assertEqual(
                dict(E.lock_paths(g, g, br, "merge"))[names[0]],
                os.path.join(g, "refs", "heads", *(br + ".lock").split("/")),
            )
            self.assertEqual([n for n in E.in_progress(g, g, br)], [])
        os.makedirs(os.path.join(g, "refs", "heads"))
        r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600, 4321)
        r.register_site(g, g, "Dev")
        open(
            os.path.join(g, "refs/heads/dev.lock"), "w"
        ).close()  # golden-FALSE: another branch's lock
        self.assertIsNone(E.gitdir_write_block(r, g))
        self.assertEqual(E.locks_left(g, "Dev", g, "merge"), [])
        open(os.path.join(g, "refs/heads/Dev.lock"), "w").close()
        self.assertEqual(E.gitdir_write_block(r, g), "in-progress:refs/heads/Dev.lock")
        self.assertEqual(E.locks_left(g, "Dev", g, "merge"), ["refs/heads/Dev.lock"])
        self.assertIn("refs/heads/Dev.lock", E.in_progress(g, g, "Dev"))
        os.unlink(os.path.join(g, "refs/heads/dev.lock"))
        self.assertNotIn("refs/heads/dev.lock", E.in_progress(g, g, "Dev"))

    # oracle: SPECIFIED (branch interpretation per hand-listed ref text and valid/invalid branch names follow git ref-name rules written out by hand)
    def test_valid_branch_name(
        self,
    ):  # RV10-1 class: one rule for a name read from git and for --branch
        good = (
            "main",
            "dev",
            "Dev",
            "feature/x",
            "heads/dev",
            "origin/dev",
            "a.b-c/d_e",
            "café",
            "v1.2",
        )
        bad = (
            "",
            "-x",
            "/x",
            "x/",
            "x.",
            "x..y",
            "x//y",
            "x/.y",
            ".x",
            "x.lock",
            "x/y.lock/z",
            "HEAD",
            "@",
            "x@{1}",
            "a b",
            "a\tb",
            "a\nb",
            "x~1",
            "x^",
            "x:y",
            "x?",
            "x*",
            "x[y",
            "x\\y",
            "x\x7f",
        )
        for n in good:
            self.assertTrue(E.valid_branch_name(n), n)
        for n in bad:
            self.assertFalse(E.valid_branch_name(n), repr(n))
        self.assertEqual(E.branch_of_ref("refs/heads/heads/dev"), "heads/dev")
        self.assertIsNone(E.branch_of_ref("refs/tags/dev"))
        self.assertIsNone(E.branch_of_ref("heads/dev"))

    # oracle: SPECIFIED (branch interpretation per hand-listed ref text and valid/invalid branch names follow git ref-name rules written out by hand)
    def test_invalid_branch_parameter_is_a_usage_error(
        self,
    ):  # RV10-1 class: refused before any git call
        E.proc_run_git = lambda *a, **k: self.fail(
            "git must not run for an invalid --branch"
        )
        for br in (
            "dev/",
            "dev.lock",
            "dev..x",
            "dev/.x",
            "HEAD",
            "dev//x",
            "-x",
            "café",
            "a@{1}",
        ):
            self.assertEqual(
                E.main(["--check", "--no-fetch", "--branch=" + br, "--root", self.d]),
                E.EXIT_USAGE,
                br,
            )

    # oracle: DERIVED (canonical variable list is read independently from the shell library constitution_layout.sh and compared with the engine scrub list)
    def test_engine_scrub_covers_the_canonical_list(
        self,
    ):  # RV10-3: git_env drops every repository-locating name
        lib = os.path.join(HERE, "..", "..", "scripts", "lib", "constitution_layout.sh")
        with open(lib, encoding="utf-8") as fh:
            line = [x for x in fh if x.startswith("CL_GIT_SCRUB_VARS=")]
        self.assertEqual(len(line), 1)
        names = line[0].split("=", 1)[1].strip().strip('"').split()
        self.assertEqual(
            len(names), 14, names
        )  # control needle: the list was really read
        self.assertEqual(sorted(set(names) - set(E._SCRUB)), [])
        env = E.git_env({n: "/elsewhere" for n in names} | {"PATH": "/usr/bin"})
        # round 12 (RV11-2): the caller's value never reaches git; two names are then PINNED (replace refs off, an
        # empty graft file), the rest are absent
        pinned = dict(E.OBJECT_VISIBILITY_PIN)
        self.assertEqual(sorted(pinned), ["GIT_GRAFT_FILE", "GIT_NO_REPLACE_OBJECTS"])
        self.assertEqual(sorted(n for n in names if n in env), sorted(pinned))
        self.assertEqual(
            {n: env[n] for n in pinned},
            {"GIT_NO_REPLACE_OBJECTS": "1", "GIT_GRAFT_FILE": "/dev/null"},
        )
        self.assertEqual([n for n in names if env.get(n) == "/elsewhere"], [])
        self.assertEqual(
            env["PATH"], "/usr/bin"
        )  # golden-FALSE: an unrelated variable is kept

    # oracle: SPECIFIED (marker read status per hand-listed file content, too-large and unreadable are unknown never None)
    def test_marker_op_outside_the_vocabulary_is_unknown(self):  # RV10-7 / AA10
        g = self.d
        path = E.marker_path(g)
        for op, want in (
            ("fast-forward", "fast-forward"),
            ("stage-pin", "stage-pin"),
            ("fast-forward\tCURRENT\n[sync-upstreams] . current -", "unknown"),
            ("reset", "unknown"),
            ("", "unknown"),
            (["fast-forward"], "unknown"),
            (7, "unknown"),
            (None, "unknown"),
        ):
            with open(path, "w") as fh:
                json.dump({"op": op, "write_id": "w"}, fh)
            self.assertEqual(E.read_marker(g), want, repr(op))
        os.unlink(path)
        self.assertIsNone(E.read_marker(g))


class RoundTwelve(
    unittest.TestCase
):  # review round 12 (RV11-1, RV11-2, the checkout-by-branch-name instance)
    """One rule for every object name the engine gives git: HEAD, or an object id with ^{commit} (git never reads
    a ref name out of '<hex>^{commit}': '^' cannot be in a ref name). A ref name is resolved ONLY by
    resolve_ref_exact() (for-each-ref, exact refname match). Object visibility is real history: git_env pins
    GIT_NO_REPLACE_OBJECTS=1 and GIT_GRAFT_FILE=/dev/null on every call."""

    def bad(self, *a):
        with self.assertRaises(E.GitRefused, msg=repr(a)):
            E.check_git_args(list(a))

    def ok(self, *a):
        self.assertEqual(E.check_git_args(list(a)), tuple(a))

    # oracle: SPECIFIED (accepted/refused object-name forms and the exact argv produced by the builders are hand-written)
    def test_obj_form(self):
        self.assertEqual(E.obj(SHA), SHA + "^{commit}")
        for x in (
            "",
            "main",
            "refs/remotes/origin/dev",
            SHA[:39],
            SHA.upper(),
            SHA + "^{commit}",
            None,
            7,
        ):
            self.assertEqual(E.obj(x), E.INVALID_OBJ, repr(x))
            self.bad(
                "merge", "--ff-only", E.obj(x)
            )  # never a lookup: the call is refused before git starts
        # the whole string, never a prefix: re's '$' also matches before a final newline
        self.assertEqual(E.obj(SHA + "\n"), E.INVALID_OBJ)
        self.assertFalse(E._exact_obj(SHA + "^{commit}\n"))
        self.assertTrue(E._exact_obj(SHA + "^{commit}"))

    # oracle: SPECIFIED (accepted/refused object-name forms and the exact argv produced by the builders are hand-written)
    def test_object_names_are_exact_at_the_allow_list(self):
        o = SHA + "^{commit}"
        self.ok("rev-parse", "--verify", "-q", "HEAD^{commit}")
        self.ok("rev-parse", "--verify", "-q", o)
        for name in (
            "refs/remotes/origin/dev^{commit}",
            "main",
            "origin/main",
            SHA,
            "HEAD",
            "@",
            "dev^{commit}",
        ):
            self.bad(
                "rev-parse", "--verify", "-q", name
            )  # RV11-1: never a DWIM lookup of a ref name
        self.bad("rev-parse", "refs/remotes/origin/dev")
        self.ok("merge", "--ff-only", o)
        self.bad(
            "merge", "--ff-only", SHA
        )  # a bare id is refused: one form for every object name
        self.ok("checkout", "--quiet", "--detach", o)
        self.bad(
            "checkout", "--quiet", "--detach", SHA
        )  # checkout reads a branch named <hex> before the object
        self.ok("merge-base", "--is-ancestor", o, o)
        self.bad("merge-base", "--is-ancestor", SHA, o)
        self.bad("merge-base", "--is-ancestor", "main", o)
        self.ok("rev-list", "--left-right", "--count", o + "..." + o, "--")
        self.ok("rev-list", "--left-right", "--count", "HEAD...HEAD", "--")
        self.ok("rev-list", "--count", "HEAD", "--")
        self.bad("rev-list", "--left-right", "--count", SHA + "..." + SHA, "--")
        self.bad("rev-list", "--left-right", "--count", "origin/main...HEAD", "--")
        self.ok("ls-tree", "-r", "-z", "HEAD")
        self.ok("ls-tree", "-r", "-z", o)
        self.ok("ls-tree", "-r", "-z", "--name-only", "--full-tree", o)
        self.bad("ls-tree", "-r", "-z", SHA)
        self.bad("ls-tree", "-r", "-z", "main")
        self.ok(
            "for-each-ref",
            "--contains",
            o,
            "--format=" + E.FER_CONTAINS_FORMAT,
            "refs/remotes",
        )
        self.bad(
            "for-each-ref",
            "--contains",
            SHA,
            "--format=" + E.FER_CONTAINS_FORMAT,
            "refs/remotes",
        )
        self.ok(
            "for-each-ref", "--format=" + E.FER_EXACT_FORMAT, "refs/remotes/origin/dev"
        )
        self.ok(
            "for-each-ref",
            "--format=" + E.FER_EXACT_FORMAT,
            "refs/remotes/up/x/feature/y",
        )
        for ref in (
            "refs/remotes/origin/*",
            "refs/heads/dev",
            "refs/tags/x",
            "refs/remotes/origin/de?",
            "refs/remotes/../x",
            "dev",
            "refs/remotes/origin/dev.lock",
        ):
            self.bad("for-each-ref", "--format=" + E.FER_EXACT_FORMAT, ref)
        self.bad("for-each-ref", "--format=%(refname)", "refs/remotes/origin/dev")

    # oracle: SPECIFIED (accepted/refused object-name forms and the exact argv produced by the builders are hand-written)
    def test_every_engine_object_name_goes_through_obj(
        self,
    ):  # the class, read on the engine's own builders
        seen = []
        r = scripted_runner(lambda repo, a: seen.append(a) or ("exit", 0, "", ""))
        E.is_ancestor(r, "/r", SHA, "b" * 40)
        E.count_range(r, "/r", SHA, "b" * 40)
        E.commit_present(r, "/r", SHA)
        E.tree_gitlinks(r, "/r", SHA)
        self.assertEqual(
            seen,
            [
                [
                    "merge-base",
                    "--is-ancestor",
                    SHA + "^{commit}",
                    "b" * 40 + "^{commit}",
                ],
                [
                    "rev-list",
                    "--left-right",
                    "--count",
                    "{}^{{commit}}...{}^{{commit}}".format(SHA, "b" * 40),
                    "--",
                ],
                ["rev-parse", "--verify", "-q", SHA + "^{commit}"],
                ["ls-tree", "-r", "-z", SHA + "^{commit}"],
            ],
        )

    # oracle: SPECIFIED (upstream/pin state per hand-built for-each-ref output, symbolic and prefix refs never count, with golden-FALSE ordinary-ref cases)
    def test_resolve_ref_exact(
        self,
    ):  # RV11-1: only the EXACT refname counts; children and DWIM never do
        want = "refs/remotes/origin/dev"
        rows = {
            "exact-commit": (f"{want}\0\0commit\0{SHA}\0\0\n", SHA),
            "child-only": ("{}/x\0\0commit\0{}\0\0\n".format(want, "c" * 40), None),
            "child-and-exact": (
                "{}/x\0\0commit\0{}\0\0\n{}\0\0commit\0{}\0\0\n".format(
                    want, "c" * 40, want, SHA
                ),
                SHA,
            ),
            "annotated-tag": (
                "{}\0\0tag\0{}\0commit\0{}\n".format(want, "d" * 40, SHA),
                SHA,
            ),
            "tag-of-tree": (
                "{}\0\0tag\0{}\0tree\0{}\n".format(want, "d" * 40, "e" * 40),
                None,
            ),
            "tree": ("{}\0\0tree\0{}\0\0\n".format(want, "e" * 40), None),
            # review round 13 (RV12-1): a symbolic ref at the exact name is never the upstream (its id is its target's)
            "symbolic-to-branch": (
                f"{want}\0refs/heads/evil\0commit\0{SHA}\0\0\n",
                None,
            ),
            "symbolic-to-tag": (f"{want}\0refs/tags/t\0commit\0{SHA}\0\0\n", None),
            "absent": ("", None),
        }
        for label, (out, sha) in rows.items():
            r = scripted_runner(lambda repo, a, _o=out: ("exit", 0, _o, ""))
            res, got = E.resolve_ref_exact(r, "/r", want)
            self.assertTrue(res.answered, label)
            self.assertEqual(got, sha, label)
            self.assertEqual(
                r.seen,
                [("/r", ("for-each-ref", "--format=" + E.FER_EXACT_FORMAT, want))],
                label,
            )
        for out in (
            f"{want}\0\0commit\0nothex\0\0\n",
            "{}\0\0commit\0{}\0\0\n{}\0\0commit\0{}\0\0\n".format(
                want, SHA, want, "c" * 40
            ),
            "garbage\n",
            f"{want}\0commit\0{SHA}\0\0\n",
        ):  # the last: the 5-field (r12) shape
            r = scripted_runner(lambda repo, a, _o=out: ("exit", 0, _o, ""))
            res, got = E.resolve_ref_exact(r, "/r", want)
            self.assertFalse(
                res.answered, repr(out)
            )  # malformed output is no answer, never "absent"
            self.assertIsNone(got)
        r = scripted_runner(lambda repo, a: ("exit", 128, "", "fatal"))
        res, got = E.resolve_ref_exact(r, "/r", want)
        self.assertFalse(res.answered)
        self.assertIsNone(got)

    # oracle: SPECIFIED (upstream/pin state per hand-built for-each-ref output, symbolic and prefix refs never count, with golden-FALSE ordinary-ref cases)
    def test_evaluate_upstream_uses_the_exact_lookup(self):
        r = scripted_runner(lambda repo, a: ("exit", 0, "", ""))
        rec = {
            "remotes": [{"name": "origin", "_name": "origin", "fetch": "ok"}],
            "head_before": SHA,
        }
        repo = type("Repo", (), {"rec": rec, "abspath": "/r"})()
        E.evaluate_upstream(r, repo, "dev")
        self.assertEqual(
            [a for _, a in r.seen if a[0] in ("rev-parse", "for-each-ref")],
            [
                (
                    "for-each-ref",
                    "--format=" + E.FER_EXACT_FORMAT,
                    "refs/remotes/origin/dev",
                )
            ],
        )
        self.assertEqual(
            rec["upstream_state"], "none"
        )  # absent exact ref: no upstream, never a fallback

    # oracle: SPECIFIED (pinned GIT_NO_REPLACE_OBJECTS, GIT_GRAFT_FILE and GIT_LITERAL_PATHSPECS values and scrubbed variables hand-listed from the requirement)
    def test_git_env_pins_object_visibility(
        self,
    ):  # RV11-2: the user's value is never what git sees
        for given in (
            {},
            {"GIT_NO_REPLACE_OBJECTS": "1"},
            {"GIT_NO_REPLACE_OBJECTS": ""},
            {"GIT_NO_REPLACE_OBJECTS": "0", "GIT_GRAFT_FILE": "/tmp/grafts"},
            {"GIT_GRAFT_FILE": ""},
        ):
            env = E.git_env(dict(given, PATH="/usr/bin"))
            self.assertEqual(env.get("GIT_NO_REPLACE_OBJECTS"), "1", given)
            self.assertEqual(env.get("GIT_GRAFT_FILE"), "/dev/null", given)
            self.assertNotIn("GIT_REPLACE_REF_BASE", env)
            self.assertEqual(env["PATH"], "/usr/bin")
        r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600)
        self.assertEqual(
            (r.env["GIT_NO_REPLACE_OBJECTS"], r.env["GIT_GRAFT_FILE"]),
            ("1", "/dev/null"),
        )
        self.assertEqual(
            (
                r.env_repo_ssh["GIT_NO_REPLACE_OBJECTS"],
                r.env_repo_ssh["GIT_GRAFT_FILE"],
            ),
            ("1", "/dev/null"),
        )


class RoundThirteen(unittest.TestCase):  # review round 13 (RV12-1 .. RV12-8)
    """RV12-1: a SYMBOLIC ref is never an upstream answer, neither at the exact name nor in the pin's --contains list.
    RV12-2: every path is literal (GIT_LITERAL_PATHSPECS=1 pinned, the caller's pathspec variables scrubbed) and the
    stage-pin is verified on the index (exactly one entry changed). RV12-3: rev-list shapes end with '--'. RV12-5:
    ls-files and status have closed shapes. RV12-7: one refusal per position of every closed shape. RV12-8: main is
    matched EXACTLY, never by prefix."""

    def bad(self, *a):
        with self.assertRaises(E.GitRefused, msg=repr(a)):
            E.check_git_args(list(a))

    def ok(self, *a):
        self.assertEqual(E.check_git_args(list(a)), tuple(a))

    # oracle: SPECIFIED (accepted/refused object-name forms and the exact argv produced by the builders are hand-written)
    def test_closed_shapes_refuse_each_position(
        self,
    ):  # RV12-7 (reviewer mutants RV12C, RV12D, RV12E), RV12-3, RV12-5
        o = SHA + "^{commit}"
        # rev-list: the HEAD needles exactly, '--' required (a file named HEAD makes the bare form ambiguous)
        self.ok("rev-list", "--count", "HEAD", "--")
        for x in (
            "main",
            "origin/main",
            SHA,
            o,
            "HEAD^{commit}",
            "refs/remotes/origin/main",
        ):
            self.bad("rev-list", "--count", x, "--")
        self.bad("rev-list", "--count", "HEAD")
        self.bad("rev-list", "--left-right", "--count", "HEAD...HEAD")
        self.bad("rev-list", "--left-right", "--count", o + "..." + o)
        self.bad("rev-list", "--left-right", "--count", o + "..." + o, "x")
        self.bad("rev-list", "--left-right", "--count", o + "..." + "main", "--")
        self.bad("rev-list", "--left-right", "--count", "main..." + o, "--")
        self.bad("rev-list", "--left-right", "--count", "HEAD...main", "--")
        # RV13-4 (reviewer mutant RV13J): HEAD is accepted only as the exact HEAD...HEAD needle, never beside an id
        self.bad("rev-list", "--left-right", "--count", "HEAD..." + o, "--")
        self.bad("rev-list", "--left-right", "--count", o + "...HEAD", "--")
        self.bad("rev-list", "--left-right", "--count", "HEAD..." + SHA, "--")
        # for-each-ref --contains: valid object in position 1, every other position wrong in turn
        self.ok(
            "for-each-ref",
            "--contains",
            o,
            "--format=" + E.FER_CONTAINS_FORMAT,
            "refs/remotes",
        )
        self.bad(
            "for-each-ref", "--contains", o, "--format=%(refname)", "refs/remotes"
        )  # the r12 (symref-blind) format
        self.bad(
            "for-each-ref",
            "--contains",
            o,
            "--format=" + E.FER_CONTAINS_FORMAT,
            "refs/heads",
        )
        self.bad(
            "for-each-ref", "--contains", o, "--format=" + E.FER_CONTAINS_FORMAT, "refs"
        )
        self.bad(
            "for-each-ref",
            "--contains",
            o,
            "--format=" + E.FER_CONTAINS_FORMAT,
            "refs/remotes",
            "x",
        )
        self.bad(
            "for-each-ref",
            "--contains",
            "main",
            "--format=" + E.FER_CONTAINS_FORMAT,
            "refs/remotes",
        )
        self.bad(
            "for-each-ref",
            "--format=" + E.FER_EXACT_FORMAT.replace("%(symref)%00", ""),
            "refs/remotes/o/dev",
        )
        # merge-base: the SECOND object checked as well as the first
        self.ok("merge-base", "--is-ancestor", o, o)
        for x in ("main", SHA, "HEAD", "refs/remotes/origin/main"):
            self.bad("merge-base", "--is-ancestor", o, x)
            self.bad("merge-base", "--is-ancestor", x, o)
        self.bad("merge-base", o, o, o)
        # ls-files, status: closed (RV12-5)
        self.ok("ls-files", "-s", "-z")
        self.ok("ls-files", "-z", "--others", "--ignored", "--exclude-standard")
        for a in (
            ["--with-tree=main"],
            ["-s", "-z", "--", "x"],
            ["-s"],
            ["-z", "--others"],
            ["-s", "-z", "--with-tree=HEAD"],
        ):
            self.bad("ls-files", *a)
        self.ok(*E.STATUS_ARGS)
        self.bad("status", "--porcelain=v1", "--", "x")
        self.bad("status", "--porcelain=v2")

    # oracle: SPECIFIED (upstream/pin state per hand-built for-each-ref output, symbolic and prefix refs never count, with golden-FALSE ordinary-ref cases)
    def test_symbolic_ref_at_the_exact_name_is_not_the_upstream(self):  # RV12-1
        want = "refs/remotes/origin/dev"
        for target in ("refs/heads/evil", "refs/tags/t-evil", "refs/remotes/other/dev"):
            out = f"{want}\0{target}\0commit\0{SHA}\0\0\n"
            r = scripted_runner(lambda repo, a, _o=out: ("exit", 0, _o, ""))
            notes = {}
            res, got = E.resolve_ref_exact(r, "/r", want, notes)
            self.assertTrue(res.answered, target)
            self.assertIsNone(got, target)
            self.assertEqual(notes, {"symbolic": target})
        # through evaluate_upstream: no upstream, and the reason names the symbolic ref
        out = f"{want}\0refs/heads/evil\0commit\0{SHA}\0\0\n"
        r = scripted_runner(
            lambda repo, a: ("exit", 0, out if a[0] == "for-each-ref" else "", "")
        )
        rec = {
            "remotes": [{"name": "origin", "_name": "origin", "fetch": "ok"}],
            "head_before": SHA,
            "kind": "root",
            "branch": "dev",
            "initialised": True,
        }
        repo = type("Repo", (), {"rec": rec, "abspath": "/r"})()
        E.evaluate_upstream(r, repo, "dev")
        self.assertEqual(rec["upstream_state"], "none")
        self.assertIsNone(rec["target"])
        self.assertIn("symbolic-tracking-ref:origin", E.reasons_for(rec, False, "dev"))
        self.assertIn("no-upstream-dev", E.reasons_for(rec, False, "dev"))
        # golden-FALSE: an ordinary (non-symbolic) exact ref is still the upstream, and no symbolic reason
        out2 = f"{want}\0\0commit\0{SHA}\0\0\n"
        r = scripted_runner(
            lambda repo, a: (
                "exit",
                0,
                out2 if a[0] == "for-each-ref" else "0\t0\n",
                "",
            )
        )
        rec2 = dict(rec, remotes=[{"name": "origin", "_name": "origin", "fetch": "ok"}])
        repo2 = type("Repo", (), {"rec": rec2, "abspath": "/r"})()
        E.evaluate_upstream(r, repo2, "dev")
        self.assertEqual(rec2["target"], SHA)
        self.assertNotIn(
            "symbolic-tracking-ref:origin", E.reasons_for(rec2, False, "dev")
        )

    def pin(self, contains_out, branch="main", target=None, remotes=("origin",)):
        def answer(repo_, a):
            if a[0] == "rev-parse":
                return "exit", 0, SHA + "\n", ""
            if a[0] == "for-each-ref":
                return "exit", 0, contains_out, ""
            if a[0] == "merge-base":
                return "exit", 0, "", ""
            return "exit", 0, "0\t1\n", ""

        r = scripted_runner(answer)
        rec = {
            "remotes": [
                {"name": n, "_name": n, "_url": "file:///x/" + n} for n in remotes
            ],
            "head_before": SHA,
            "_branch_wanted": branch,
            "target": target,
        }
        repo = type("Repo", (), {"rec": rec, "abspath": "/r"})()
        E.evaluate_pin(r, repo, SHA, ["HelixDevelopment"])
        return rec["pin"]["state"], r

    # oracle: SPECIFIED (upstream/pin state per hand-built for-each-ref output, symbolic and prefix refs never count, with golden-FALSE ordinary-ref cases)
    def test_contains_list_drops_symbolic_lines(
        self,
    ):  # RV12-1, the pin half (the false CURRENT of the hook mode)
        st, r = self.pin("refs/remotes/origin/main\0refs/heads/local\n")
        self.assertEqual(st, "not-on-any-remote")
        self.assertIn(
            (
                "/r",
                (
                    "for-each-ref",
                    "--contains",
                    SHA + "^{commit}",
                    "--format=" + E.FER_CONTAINS_FORMAT,
                    "refs/remotes",
                ),
            ),
            r.seen,
        )
        st, _ = self.pin(
            "refs/remotes/origin/main\0refs/heads/local\nrefs/remotes/origin/feature\0\n"
        )
        self.assertEqual(st, "not-on-main")
        # golden-FALSE: the ordinary refs/remotes/origin/HEAD symref beside the real main changes nothing
        st, _ = self.pin(
            "refs/remotes/origin/HEAD\0refs/remotes/origin/main\nrefs/remotes/origin/main\0\n",
            target=SHA,
        )
        self.assertEqual(st, "at-main")
        # RV13-3 (reviewer mutants RV13A, RV13C): a symbolic line is dropped whatever it points at - a local tag, a
        # local branch, another remote-tracking ref - so the pin is on no remote
        for tgt in (
            "refs/tags/v1",
            "refs/heads/local",
            "refs/remotes/other/x",
            "refs/remotes/origin/feature",
        ):
            st, _ = self.pin(f"refs/remotes/origin/main\0{tgt}\n", target=SHA)
            self.assertEqual(st, "not-on-any-remote", tgt)
        # RV13-5: a ref under a remote that is NOT configured is not "on a remote"; under a configured one it is
        st, _ = self.pin("refs/remotes/ghost/x\0\n")
        self.assertEqual(st, "not-on-any-remote")
        st, _ = self.pin(
            "refs/remotes/ghost/x\0\nrefs/remotes/origin/main\0\n", target="b" * 40
        )
        self.assertEqual(
            st, "behind-main"
        )  # golden-FALSE: the real origin/main beside the stale ghost ref (scripted: ancestor)
        st, _ = self.pin(
            "refs/remotes/origin2/main\0\n"
        )  # prefix of a configured name is not that remote
        self.assertEqual(st, "not-on-any-remote")
        st, _ = self.pin("refs/remotes/ghost/x\0\n", remotes=("origin", "ghost"))
        self.assertEqual(
            st, "not-on-main"
        )  # golden-FALSE: configured, so on a remote (not on main)
        # malformed output is no answer, never "not on any remote"
        for out in ("refs/remotes/origin/main\n", "refs/heads/x\0\n", "a\0b\0c\n"):
            st, _ = self.pin(out)
            self.assertEqual(st, "unknown", repr(out))

    # oracle: SPECIFIED (upstream/pin state per hand-built for-each-ref output, symbolic and prefix refs never count, with golden-FALSE ordinary-ref cases)
    def test_main_is_matched_exactly_never_by_prefix(
        self,
    ):  # RV12-8 (reviewer mutant RV12F), F13 both directions
        for refs in (
            "refs/remotes/origin/main-x\0\n",
            "refs/remotes/origin/main/y\0\n",
            "refs/remotes/origin/feature/main\0\n",
            "refs/remotes/origin/mainx\0\n",
            "refs/remotes/origin/main-x\0\nrefs/remotes/origin/main/y\0\n",
        ):
            st, _ = self.pin(refs, target="b" * 40)
            self.assertEqual(st, "not-on-main", repr(refs))
        st, _ = self.pin("refs/remotes/origin/main\0\n", target=SHA)
        self.assertEqual(st, "at-main")

    # oracle: SPECIFIED (pinned GIT_NO_REPLACE_OBJECTS, GIT_GRAFT_FILE and GIT_LITERAL_PATHSPECS values and scrubbed variables hand-listed from the requirement)
    def test_git_env_pins_literal_pathspecs(
        self,
    ):  # RV12-2: the caller's pathspec grammar never reaches git
        for given in (
            {},
            {"GIT_ICASE_PATHSPECS": "1"},
            {"GIT_GLOB_PATHSPECS": "1"},
            {"GIT_NOGLOB_PATHSPECS": "1"},
            {"GIT_LITERAL_PATHSPECS": "0"},
            {"GIT_ICASE_PATHSPECS": "1", "GIT_GLOB_PATHSPECS": "1"},
        ):
            env = E.git_env(dict(given, PATH="/usr/bin"))
            self.assertEqual(env.get("GIT_LITERAL_PATHSPECS"), "1", given)
            for k in (
                "GIT_ICASE_PATHSPECS",
                "GIT_GLOB_PATHSPECS",
                "GIT_NOGLOB_PATHSPECS",
            ):
                self.assertNotIn(k, env, given)
        r = E.Runner("/nonexistent/git", 10, E.time.monotonic() + 600)
        self.assertEqual(
            (r.env["GIT_LITERAL_PATHSPECS"], r.env_repo_ssh["GIT_LITERAL_PATHSPECS"]),
            ("1", "1"),
        )

    def verify(self, before, after, answer=True):
        parent = E.Repo("/nonexistent/p", ".", 0, None)
        repo = E.Repo("/nonexistent/p/lib[1]", "lib[1]", 1, parent)
        repo.rec.update(path_in_parent="lib[1]")
        r = scripted_runner(
            lambda repo_, a: ("exit", 0, after, "") if answer else ("signal", 9, "", "")
        )
        return E.stage_pin_verified(r, repo, "b" * 40, before)

    # oracle: SPECIFIED (verdicts and restore commands for hand-built index dumps are literal expected values from the exactly-one-entry-changes rule)
    def test_stage_pin_is_verified_on_the_index(
        self,
    ):  # RV12-2: exactly one entry may change, to the target
        A, B, L = SHA, "b" * 40, "c" * 40

        def ent(m, s, p, st="0"):
            return f"{m} {s} {st}\t{p}\0"

        base = (
            ent("160000", A, "lib[1]")
            + ent("160000", A, "lib1")
            + ent("100644", A, "README")
        )
        exact = (
            ent("160000", B, "lib[1]")
            + ent("160000", A, "lib1")
            + ent("100644", A, "README")
        )
        self.assertEqual(self.verify(base, exact), ("exact", []))
        # a second gitlink staged at the user's local commit (the 'lib[1]' glob shape of the reviewer's probe)
        self.assertEqual(
            self.verify(
                base,
                ent("160000", B, "lib[1]")
                + ent("160000", L, "lib1")
                + ent("100644", A, "README"),
            ),
            ("other-entries", ["lib1"]),
        )
        # the intended one NOT staged, another one staged (the GIT_ICASE_PATHSPECS shape)
        self.assertEqual(
            self.verify(
                base,
                ent("160000", A, "lib[1]")
                + ent("160000", L, "lib1")
                + ent("100644", A, "README"),
            ),
            ("other-entries", ["lib1"]),
        )
        self.assertEqual(
            self.verify(base, base), ("not-staged", [])
        )  # git said 0 and staged nothing
        self.assertEqual(
            self.verify(
                base,
                ent("100644", B, "lib[1]")
                + ent("160000", A, "lib1")
                + ent("100644", A, "README"),
            ),
            ("not-staged", []),
        )  # not a gitlink
        self.assertEqual(
            self.verify(base, ent("160000", B, "lib[1]") + ent("160000", A, "lib1")),
            ("other-entries", ["README"]),
        )  # an entry removed
        self.assertEqual(
            self.verify(base, exact + ent("160000", B, "lib[1]", "1")),
            ("not-staged", []),
        )  # a conflict stage
        self.assertEqual(self.verify(base, exact, answer=False), ("no-answer", []))

    # oracle: SPECIFIED (verdicts and restore commands for hand-built index dumps are literal expected values from the exactly-one-entry-changes rule)
    def test_stage_pin_conflict_stages_are_distinct_entries(
        self,
    ):  # RV13-4 (reviewer mutant RV13H)
        A, B = SHA, "b" * 40

        def ent(m, s, p, st="0"):
            return f"{m} {s} {st}\t{p}\0"

        base = ent("100644", A, "X") + ent("160000", A, "lib[1]")
        # X turned into a conflict: stage 1 B, stage 3 A (the stage-0 entry gone); collapsing the stages onto 0 would
        # read the LAST one (A) as the unchanged stage-0 entry and miss the change
        after = (
            ent("160000", B, "lib[1]")
            + ent("100644", B, "X", "1")
            + ent("100644", A, "X", "3")
        )
        self.assertEqual(self.verify(base, after), ("other-entries", ["X"]))
        self.assertEqual(E.index_entries(after)[("X", "1")], ("100644", B, "1"))
        self.assertEqual(E.index_entries(after)[("X", "3")], ("100644", A, "3"))

    # oracle: SPECIFIED (verdicts and restore commands for hand-built index dumps are literal expected values from the exactly-one-entry-changes rule)
    def test_stage_pin_other_entries_are_recorded_with_a_restore_command(
        self,
    ):  # RV13-1
        A, B, L = SHA, "b" * 40, "c" * 40

        def ent(m, s, p):
            return f"{m} {s} 0\t{p}\0"

        base = (
            ent("160000", A, "LIB")
            + ent("160000", L, "lib")
            + ent("100644", A, "new file")
        )
        after = (
            ent("160000", B, "LIB")
            + ent("160000", B, "lib")
            + ent("100644", A, "new file")
        )
        detail = []
        parent = E.Repo("/nonexistent/p", ".", 0, None)
        repo = E.Repo("/nonexistent/p/LIB", "LIB", 1, parent)
        repo.rec.update(path_in_parent="LIB")
        r = scripted_runner(lambda repo_, a: ("exit", 0, after, ""))
        self.assertEqual(
            E.stage_pin_verified(r, repo, B, base, detail), ("other-entries", ["lib"])
        )
        self.assertEqual(
            detail,
            [
                {
                    "path": "lib",
                    "stage": "0",
                    "before": f"160000 {L} 0",
                    "after": f"160000 {B} 0",
                    "restore": "git -C /nonexistent/p -c core.ignoreCase=false update-index "
                    f"--cacheinfo 160000,{L},lib",
                }
            ],
        )
        # an entry the add CREATED is removed with 'rm --cached'; a conflict stage has no one-command restore
        self.assertEqual(
            E.restore_command("/p", "new file", "0", None),
            "GIT_LITERAL_PATHSPECS=1 git -C /p -c core.ignoreCase=false rm --cached -- 'new file'",
        )
        self.assertIsNone(E.restore_command("/p", "x", "2", ("100644", A, "2")))
        # golden-FALSE: an exact result records no detail
        detail = []
        ok_after = (
            ent("160000", B, "LIB")
            + ent("160000", L, "lib")
            + ent("100644", A, "new file")
        )
        r = scripted_runner(lambda repo_, a: ("exit", 0, ok_after, ""))
        self.assertEqual(E.stage_pin_verified(r, repo, B, base, detail), ("exact", []))
        self.assertEqual(detail, [])

    # oracle: SPECIFIED (verdicts and restore commands for hand-built index dumps are literal expected values from the exactly-one-entry-changes rule)
    def test_index_entries(self):
        raw = "160000 {} 0\tlib[1]\x00100644 {} 0\ta b\x00".format(SHA, "b" * 40)
        self.assertEqual(
            E.index_entries(raw),
            {
                ("lib[1]", "0"): ("160000", SHA, "0"),
                ("a b", "0"): ("100644", "b" * 40, "0"),
            },
        )


class Con537ForwardFix(unittest.TestCase):
    """CON-537 forward fix (review sync_up 2026-12-18, F1 to F4, F7): the work-tree compare that tells a failed write
    that changed only the work tree from a user edit. Scripted git answers, REAL files (and real FIFOs, sockets,
    symlinks) under a mktemp directory; the hash oracle is git itself (git hash-object), never the engine.
    Run-time rule: a compare that cannot be read is NOT settled (True), never a silent settle, and nothing here may
    block (a FIFO at a tracked path is checked by a child process under a hard timeout)."""

    GIT = __import__("shutil").which("git")

    def setUp(self):
        import tempfile

        self.tmp = tempfile.mkdtemp(prefix="con537u.")
        self.addCleanup(self._rm)
        self.sha256_home = None

    def _rm(self):
        import shutil

        shutil.rmtree(self.tmp, ignore_errors=True)

    def hash_obj(self, data, fmt="sha1"):
        """git's own blob id of ``data`` (git hash-object in a throw-away repository of that object format)."""
        import subprocess

        d = os.path.join(self.tmp, "hash_" + fmt)
        if not os.path.isdir(d):
            subprocess.run(
                [self.GIT, "init", "-q", "--object-format=" + fmt, d],
                check=True,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        return (
            subprocess.run(
                [self.GIT, "-C", d, "hash-object", "--stdin"],
                input=data,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                check=True,
            )
            .stdout.decode()
            .strip()
        )

    def tree_rec(self, mode, oid, path):
        return "%s blob %s\t%s\0" % (mode, oid, path)

    def run_cmp(
        self,
        status_out,
        tree_out,
        status_rc=0,
        tree_rc=0,
        root=None,
        index_out=None,
        ignorecase="",
        cat=None,
        cat_rc=0,
        config_rc=1,
        hidden="",
        hidden_rc=0,
        inputs="",
        inputs_rc=1,
        pre_hidden=None,
    ):
        """work_tree_left_target_content with scripted status / ls-tree / config / cat-file answers; returns
        (result, runner). ``index_out`` defaults to an index that has every path of the target tree with another blob
        (so no path of the target is 'added'); ``cat`` maps a path to the text 'git cat-file --filters' writes."""
        root = root or self.tmp
        if index_out is None:
            index_out = "".join(
                "100644 %s 0\t%s\0" % ("1" * 40, rec.partition("\t")[2])
                for rec in tree_out.split("\0")
                if rec
            )

        def script(repo, args):
            if args[0] == "status":
                return ("exit", status_rc, status_out, "")
            if args[0] == "ls-tree":
                return ("exit", tree_rc, tree_out, "")
            if args[0] == "rev-parse":  # the object probe after an ls-tree that failed (R5-G): the object is present
                return ("exit", 0, SHA + "\n", "")
            if args[0] == "config" and args[1] == "--get":  # core.ignorecase; config_rc 1 = unset
                return ("exit", config_rc, ignorecase, "")
            if args[0] == "config" and list(args[1:3]) == ["-z", "--get-regexp"]:  # filter.* / core.autocrlf / eol / attributesfile
                z = ""  # ``inputs`` is written as 'key value' lines; the real answer under -z is 'key NL value NUL'
                for ln in inputs.split("\n"):
                    if ln:
                        k, sp, v = ln.partition(" ")
                        z += k + ("\n" + v if sp else "") + "\0"
                return ("exit", inputs_rc, z, "")
            if args[0] == "ls-files":  # -v -z: the assume-unchanged / skip-worktree tags
                return ("exit", hidden_rc, hidden, "")
            if args[0] == "cat-file":
                out = (cat or {}).get(args[2][len("--path=") :], "")
                if isinstance(out, bytes):  # the exact bytes git wrote: what the real runner returns (RawText)
                    t = E.RawText(out.decode("utf-8", "replace"))
                    t.raw = out
                    out = t
                return ("exit", cat_rc, out, "")
            raise AssertionError(args)

        r = scripted_runner(script)
        repo = E.Repo(root, ".", 0, None)
        return E.work_tree_left_target_content(r, repo, SHA, index_out, pre_hidden), r

    def put(self, name, data):
        full = os.path.join(self.tmp, name)
        with open(full, "wb") as f:
            f.write(data)
        return full

    # ---- the new shape and the path-access function ----
    def test_changed_args_shape(self):
        self.assertEqual(
            E.CHANGED_ARGS,
            ["status", "--porcelain=v1", "-z", "--ignore-submodules=all", "--untracked-files=no"],
        )
        self.assertTrue(E.check_git_args(list(E.CHANGED_ARGS)))
        for bad in (
            ["status", "--porcelain=v1", "-z"],
            ["status", "--porcelain=v1", "-z", "--ignore-submodules=all", "--untracked-files=normal"],
            ["status", "--porcelain=v1", "-z", "--ignore-submodules=all", "--untracked-files=all"],
            list(E.CHANGED_ARGS) + ["--force"],
            ["status", "-z"],
        ):
            with self.assertRaises(E.GitRefused):
                E.check_git_args(bad)

    def test_fs_blob_sha_matches_git(self):
        full = self.put("a.txt", b"hello\nworld\n")
        self.assertEqual(
            E.fs_blob_sha(full, 40), ("ok", self.hash_obj(b"hello\nworld\n"))
        )
        self.assertEqual(E.fs_blob_sha(self.put("e", b""), 40), ("ok", self.hash_obj(b"")))
        big = os.urandom(300000)  # larger than one read chunk
        self.assertEqual(E.fs_blob_sha(self.put("big", big), 40), ("ok", self.hash_obj(big)))

    def test_fs_blob_sha_sha256_object_format(self):
        full = self.put("a.txt", b"hello\n")
        st, oid = E.fs_blob_sha(full, 64)
        self.assertEqual((st, len(oid)), ("ok", 64))
        self.assertEqual(oid, self.hash_obj(b"hello\n", "sha256"))
        self.assertNotEqual(oid[:40], self.hash_obj(b"hello\n")[:40])

    def test_fs_blob_sha_symlink_and_non_utf8_link(self):
        for name, target in (("l1", b"ok-target"), ("l2", b"\xff\xfe-bad")):
            full = os.path.join(self.tmp, name)
            os.symlink(target, full)
            self.assertEqual(E.fs_blob_sha(full, 40), ("ok", self.hash_obj(target)))

    def test_fs_blob_sha_refuses_without_blocking(self):
        import socket
        import subprocess

        fifo = os.path.join(self.tmp, "fifo")
        os.mkfifo(fifo)
        sock = os.path.join(self.tmp, "sock")
        s = socket.socket(socket.AF_UNIX)
        self.addCleanup(s.close)
        s.bind(sock)
        os.mkdir(os.path.join(self.tmp, "adir"))
        code = (
            "import importlib.util,sys;sp=importlib.util.spec_from_file_location('e',sys.argv[1]);"
            "E=importlib.util.module_from_spec(sp);sp.loader.exec_module(E);"
            "print([E.fs_blob_sha(p,40)[0] for p in sys.argv[2:]])"
        )
        paths = [fifo, sock, os.path.join(self.tmp, "adir"), os.path.join(self.tmp, "nope")]
        out = subprocess.run(
            [sys.executable, "-I", "-c", code, ENGINE] + paths,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            stdin=subprocess.DEVNULL,
            # host-limit: test-fixture per-command wall-clock cap of 15 s on this one fixture invocation so a hang fails the test, not the suite
            timeout=15,  # a FIFO that blocks open() is killed here and the test FAILS (never hangs the suite)
            check=True,
        ).stdout.decode()
        self.assertEqual(
            out.strip(),
            "['not-regular:fifo', 'not-regular:socket', 'not-regular:dir', 'absent']",
        )

    # ---- review round 1, N3: the mechanism of F1 (a swap AFTER the lstat), proven by behaviour ----
    SWAP = (
        "import importlib.util,sys,os;sp=importlib.util.spec_from_file_location('e',sys.argv[1]);"
        "E=importlib.util.module_from_spec(sp);sp.loader.exec_module(E)\n"
        "f, other = sys.argv[2], sys.argv[3]\nreal = E.path_kind\n"
        "def k(path):\n    r = real(path)\n    if path == f:\n        os.unlink(f); os.rename(other, f)\n    return r\n"
        "E.path_kind = k\nprint(E.fs_blob_sha(f, 40))\n"
    )

    def swap_run(self, make_other):
        import subprocess

        f = os.path.join(self.tmp, "victim")
        other = os.path.join(self.tmp, "other")
        self.put("victim", b"")
        make_other(other)
        try:
            p = subprocess.run(
                [sys.executable, "-I", "-c", self.SWAP, ENGINE, f, other],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                stdin=subprocess.DEVNULL,
                # host-limit: test-fixture per-command wall-clock cap of 15 s on this one fixture invocation so a hang fails the test, not the suite
                timeout=15,  # an open that blocks on the FIFO is killed here and the test FAILS, never hangs the suite
            )
        except subprocess.TimeoutExpired:
            self.fail("fs_blob_sha blocked on a FIFO swapped in after the lstat")
        return p.stdout.decode().strip()

    def test_fs_blob_sha_refuses_a_fifo_swapped_in_after_the_lstat(self):
        self.assertEqual(self.swap_run(os.mkfifo), "('not-regular:fifo', '')")

    def test_fs_blob_sha_does_not_follow_a_symlink_swapped_in_after_the_lstat(self):
        out = self.swap_run(lambda o: os.symlink("/etc/hostname", o))
        self.assertEqual(out, "('unreadable', '')")

    def test_fs_blob_sha_size_cap_and_changed_size(self):
        full = self.put("a.txt", b"0123456789")
        old = E.FS_BLOB_CAP
        E.FS_BLOB_CAP = 5
        self.addCleanup(setattr, E, "FS_BLOB_CAP", old)
        self.assertEqual(E.fs_blob_sha(full, 40), ("too-large", ""))
        E.FS_BLOB_CAP = old
        real_read = os.read
        calls = []

        def short_read(fd, n):  # the file 'changed size while it was read': fewer bytes than fstat said
            calls.append(1)
            return b"x" * 4 if len(calls) == 1 else b""

        os.read = short_read
        try:
            res = E.fs_blob_sha(full, 40)
        finally:
            os.read = real_read
        self.assertEqual(res, ("unreadable", ""))

    def test_rename_in_the_work_tree_column_y_is_not_a_record(self):
        # real git (intent-to-add + a rename) gives ' R new2.txt\0old.txt\0': the second field is the source name
        self.assertEqual(
            E.changed_tracked_paths(" R new2.txt\0old.txt\0"), (["new2.txt"], True)
        )
        self.assertEqual(
            E.changed_tracked_paths("R  new2.txt\0old.txt\0 M b\0"), (["new2.txt", "b"], True)
        )

    # ---- the compare itself ----
    def test_target_content_is_blamed_sha1_and_shape_used(self):
        self.put("README", b"target\n")
        res, r = self.run_cmp(
            " M README\0", self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        )
        self.assertTrue(res)
        self.assertEqual(r.seen[0][1], tuple(E.CHANGED_ARGS))  # the -z, tracked-only shape, not STATUS_ARGS

    def test_sha256_repository_is_blamed(self):
        self.put("README", b"target\n")
        res, _ = self.run_cmp(
            " M README\0",
            self.tree_rec("100644", self.hash_obj(b"target\n", "sha256"), "README"),
        )
        self.assertTrue(res)

    def test_symlink_with_target_content_is_blamed(self):
        os.symlink(b"dest", os.path.join(self.tmp, "lnk"))
        res, _ = self.run_cmp(
            " M lnk\0", self.tree_rec("120000", self.hash_obj(b"dest"), "lnk")
        )
        self.assertTrue(res)

    def test_non_utf8_symlink_target_does_not_abort(self):
        os.symlink(b"\xff\xfe", os.path.join(self.tmp, "bad"))
        res, _ = self.run_cmp(
            " M bad\0", self.tree_rec("120000", self.hash_obj(b"\xff\xfe"), "bad")
        )
        self.assertTrue(res)  # compares fine, equal content: blamed
        res2, _ = self.run_cmp(
            " M bad\0", self.tree_rec("120000", self.hash_obj(b"other"), "bad")
        )
        self.assertFalse(res2)  # differs: a user's change, settled; and no exception

    def test_names_that_need_quoting_are_compared(self):
        for name in ("my file.txt", "\u045b\u0438\u0440.txt", 'q"uote.txt', "tab\tname"):
            self.put(name, b"target\n")
            res, _ = self.run_cmp(
                " M %s\0" % name, self.tree_rec("100644", self.hash_obj(b"target\n"), name)
            )
            self.assertTrue(res, name)

    def test_unanswered_status_is_not_settled(self):
        res, _ = self.run_cmp("", "", status_rc=128)
        self.assertTrue(res)

    def test_unanswered_ls_tree_is_not_settled(self):
        self.put("README", b"x")
        res, _ = self.run_cmp(" M README\0", "", tree_rc=128)
        self.assertTrue(res)

    def test_unreadable_path_is_not_settled(self):
        full = self.put("README", b"target\n")
        os.chmod(full, 0)
        self.addCleanup(os.chmod, full, 0o600)
        if os.geteuid() == 0:
            self.skipTest("root reads mode-0 files")
        res, _ = self.run_cmp(
            " M README\0", self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        )
        self.assertTrue(res)

    def test_non_comparable_kinds_are_not_settled(self):
        import socket

        os.mkdir(os.path.join(self.tmp, "d"))
        s = socket.socket(socket.AF_UNIX)
        self.addCleanup(s.close)
        s.bind(os.path.join(self.tmp, "so"))
        for name in ("d", "so"):
            res, _ = self.run_cmp(
                " M %s\0" % name, self.tree_rec("100644", self.hash_obj(b"t"), name)
            )
            self.assertTrue(res, name)

    def test_fifo_at_tracked_path_is_not_settled_and_does_not_hang(self):
        import subprocess

        os.mkfifo(os.path.join(self.tmp, "README"))
        code = (
            "import importlib.util,sys;sp=importlib.util.spec_from_file_location('e',sys.argv[1]);"
            "E=importlib.util.module_from_spec(sp);sp.loader.exec_module(E);"
            "\n"
            "def spawn(g,repo,args,env,limit,level=1):\n"
            "    out=' M README\\0' if args[0]=='status' else '100644 blob %s\\tREADME\\0'\n"
            "    return ('exit',0,out,'')\n"
            "E.proc_run_git=spawn\n"
            "r=E.Runner('/x',10,E.time.monotonic()+600)\n"
            "print(E.work_tree_left_target_content(r,E.Repo(sys.argv[2],'.',0,None),'a'*40,''))"
        ).replace("%s", self.hash_obj(b"t"))
        out = subprocess.run(
            [sys.executable, "-I", "-c", code, ENGINE, self.tmp],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            stdin=subprocess.DEVNULL,
            # host-limit: test-fixture per-command wall-clock cap of 15 s on this one fixture invocation so a hang fails the test, not the suite
            timeout=15,
            check=True,
        ).stdout.decode()
        self.assertEqual(out.strip(), "True")

    def test_golden_false_user_edit_and_unrelated_paths_stay_settled(self):
        self.put("README", b"a user edit\n")  # content equal to neither the index nor the target, nor a prefix of it
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        cat = {"README": "target\n"}
        self.assertFalse(self.run_cmp(" M README\0", tree, cat=cat)[0])
        self.assertFalse(self.run_cmp("", tree, cat=cat)[0])  # nothing changed
        self.put("other", b"x")  # changed, but not in the target tree: not the write's
        self.assertFalse(self.run_cmp(" M other\0", tree, cat=cat)[0])
        # a path of the target that is gone after the status read (a race, ' M' then removed): not the write's
        self.assertFalse(
            self.run_cmp(" M gone\0", self.tree_rec("100644", self.hash_obj(b"t"), "gone"))[0]
        )
        # an untracked file that is NOT in the target: a user's
        self.put("mine.txt", b"x")
        self.assertFalse(self.run_cmp("", tree, cat=cat)[0])

    # ---- N1 (round 2): what the failed write ADDED or DELETED ----
    def test_deleted_path_is_blamed(self):
        for in_target in (True, False):  # ' D': the write removes the old file before it creates the new one
            tree = self.tree_rec("100644", self.hash_obj(b"t"), "gone") if in_target else ""
            index = "100644 %s 0\tgone\0" % ("1" * 40)
            self.assertTrue(self.run_cmp(" D gone\0", tree, index_out=index)[0], in_target)

    def test_added_untracked_path_holding_the_target_blob_is_blamed(self):
        self.put("fresh.txt", b"new\n")
        tree = self.tree_rec("100644", self.hash_obj(b"new\n"), "fresh.txt")
        res, r = self.run_cmp("", tree, index_out="")  # the index has no fresh.txt, status lists nothing
        self.assertTrue(res)

    def test_added_untracked_path_with_other_content_stays_settled(self):
        self.put("fresh.txt", b"a user file\n")
        tree = self.tree_rec("100644", self.hash_obj(b"new\n"), "fresh.txt")
        self.assertFalse(self.run_cmp("", tree, index_out="", cat={"fresh.txt": "new\n"})[0])

    def test_added_path_absent_stays_settled(self):
        tree = self.tree_rec("100644", self.hash_obj(b"new\n"), "fresh.txt")
        self.assertFalse(self.run_cmp("", tree, index_out="")[0])  # the write never reached it

    # ---- N2 (round 2): a partial write, and what filters write ----
    def test_partial_write_prefix_of_the_target_is_blamed(self):
        full = b"0123456789" * 4000
        self.put("big.bin", full[:16384])
        tree = self.tree_rec("100644", self.hash_obj(full), "big.bin")
        res, r = self.run_cmp(" M big.bin\0", tree, cat={"big.bin": full.decode()})
        self.assertTrue(res)
        self.put("big.bin", b"")  # created and truncated, nothing written yet
        self.assertTrue(self.run_cmp(" M big.bin\0", tree, cat={"big.bin": full.decode()})[0])

    def test_prefix_cut_inside_a_multibyte_character_is_blamed(self):
        full = ("\u045b" * 200).encode()  # 2 bytes each
        self.put("u.txt", full[:101])  # cut inside a character
        tree = self.tree_rec("100644", self.hash_obj(full), "u.txt")
        self.assertTrue(self.run_cmp(" M u.txt\0", tree, cat={"u.txt": full.decode()})[0])

    def test_content_the_target_has_after_eol_conversion_is_blamed(self):
        self.put("mod.txt", b"new\r\n")  # the work tree holds what git writes; the blob is "new\n"
        tree = self.tree_rec("100644", self.hash_obj(b"new\n"), "mod.txt")
        self.assertTrue(self.run_cmp(" M mod.txt\0", tree, cat={"mod.txt": "new\r\n"})[0])
        self.put("mod.txt", b"ne")  # a partial write of the converted form
        self.assertTrue(self.run_cmp(" M mod.txt\0", tree, cat={"mod.txt": "new\r\n"})[0])
        self.put("mod.txt", b"my edit\r\n")  # a user edit under the same filter stays settled
        self.assertFalse(self.run_cmp(" M mod.txt\0", tree, cat={"mod.txt": "new\r\n"})[0])

    def test_cat_file_that_does_not_answer_is_not_settled(self):
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        self.assertTrue(self.run_cmp(" M README\0", tree, cat_rc=128)[0])

    def test_case_folding_file_system_is_not_settled(self):
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        self.assertTrue(self.run_cmp(" M README\0", tree, ignorecase="true\n", config_rc=0)[0])
        self.assertTrue(self.run_cmp(" M README\0", tree, config_rc=128)[0])  # config does not answer

    def test_changed_gitattributes_makes_a_non_matching_path_undecidable(self):
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README") + self.tree_rec(
            "100644", self.hash_obj(b"* text eol=crlf\n"), ".gitattributes"
        )
        index = "100644 %s 0\tREADME\0" % ("1" * 40)  # the index has no .gitattributes: the target adds it
        self.assertTrue(self.run_cmp(" M README\0", tree, index_out=index)[0])

    def test_more_materialisations_than_the_budget_is_not_settled(self):
        tree = ""
        status = ""
        for i in range(E.BLOB_COMPARE_MAX + 1):
            n = "f%d" % i
            self.put(n, b"user\n")
            tree += self.tree_rec("100644", self.hash_obj(b"target\n"), n)
            status += " M %s\0" % n
        # host-limit: test-fixture 200 generated fixture entries, enough to exceed the tested batch or truncation threshold
        res, r = self.run_cmp(status, tree, cat=dict(("f%d" % i, "target\n") for i in range(200)))
        self.assertTrue(res)
        self.assertEqual(len([a for _, a in r.seen if a[0] == "cat-file"]), E.BLOB_COMPARE_MAX)

    def test_too_large_file_is_not_settled(self):
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        old = E.BLOB_TEXT_CAP
        E.BLOB_TEXT_CAP = 4
        self.addCleanup(setattr, E, "BLOB_TEXT_CAP", old)
        self.assertTrue(self.run_cmp(" M README\0", tree, cat={"README": "target\n"})[0])

    def test_long_name_that_cannot_be_read_is_not_settled(self):
        name = "d/" * 3000 + "f"  # beyond PATH_MAX: lstat answers an error, never 'absent'
        tree = self.tree_rec("100644", self.hash_obj(b"t"), name)
        self.assertTrue(self.run_cmp(" M %s\0" % name, tree)[0])

    def test_cat_file_shape_is_closed(self):
        ok = ["cat-file", "--filters", "--path=a b/c.txt", "a" * 40]
        self.assertTrue(E.check_git_args(ok))
        self.assertTrue(E.check_git_args(["cat-file", "--filters", "--path=x", "b" * 64]))
        for bad in (
            ["cat-file", "-p", "a" * 40],
            ["cat-file", "blob", "a" * 40],
            ["cat-file", "--filters", "--path=", "a" * 40],
            ["cat-file", "--filters", "--path=x", "HEAD"],
            ["cat-file", "--filters", "--path=x", "a" * 40 + "^{commit}"],
            ["cat-file", "--filters", "--path=x\ny", "a" * 40],
            ["cat-file", "--filters", "--path=x", "a" * 40, "--"],
            ["cat-file", "--textconv", "--path=x", "a" * 40],
            ["cat-file", "--batch"],
        ):
            with self.assertRaises(E.GitRefused):
                E.check_git_args(bad)

    def test_rename_source_name_is_not_a_record(self):
        # "R  new\0xx ldname\0": the second field is the SOURCE name, never an 'XY path' record
        self.put("ldname", b"target\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "ldname")
        self.assertFalse(self.run_cmp("R  new\0xx ldname\0", tree)[0])
        self.put("new", b"target\n")
        tree2 = tree + self.tree_rec("100644", self.hash_obj(b"target\n"), "new")
        self.assertTrue(self.run_cmp("R  new\0xx ldname\0", tree2)[0])

    def test_replacement_character_in_a_changed_name_is_not_settled(self):
        res, _ = self.run_cmp(" M bad\ufffdname\0", self.tree_rec("100644", self.hash_obj(b"t"), "x"))
        self.assertTrue(res)

    # ---- CON-537 round 3 (structural): every member of the settle decision, bytes end to end. The member ids (I01 ...)
    # are the rows of docs/findings/con537_settle_decision_inventory.md; rt_* are the round-2 reviewer's tests, adopted.
    def rawtext(self, data):
        """What the real runner returns for git output ``data`` (bytes): lossy text that remembers the exact bytes."""
        t = E.RawText(data.decode("utf-8", "replace"))
        t.raw = data
        return t

    def tree_rec_b(self, mode, oid, name):
        return b"%s blob %s\t%s\0" % (mode.encode(), oid.encode(), name)

    def put_b(self, name, data):
        full = os.path.join(os.fsencode(self.tmp), name)
        with open(full, "wb") as f:
            f.write(data)
        return full

    def test_rt_a_target_adds_a_path_in_a_new_directory(self):  # I03 (RV01)
        os.makedirs(os.path.join(self.tmp, "newdir"))
        self.put("newdir/fresh.txt", b"new\n")
        tree = self.tree_rec("100644", self.hash_obj(b"new\n"), "newdir/fresh.txt")
        self.assertTrue(self.run_cmp("", tree, index_out="")[0])

    def test_rt_b_non_target_changed_path_sorting_first_does_not_end_the_scan(self):  # I04 (RV02)
        self.put("a.txt", b"a user file\n")  # tracked, changed, not in the target tree
        self.put("mod.txt", b"target\n")  # the write's content
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "mod.txt")
        index = "100644 %s 0\ta.txt\x00" % ("1" * 40) + "100644 %s 0\tmod.txt\x00" % ("2" * 40)
        self.assertTrue(self.run_cmp(" M a.txt\0 M mod.txt\0", tree, index_out=index)[0])

    def test_rt_c_absent_added_path_sorting_first_does_not_end_the_scan(self):  # I05 (RV03)
        self.put("mod.txt", b"target\n")
        tree = self.tree_rec("100644", self.hash_obj(b"x\n"), "a_fresh.txt") + self.tree_rec(
            "100644", self.hash_obj(b"target\n"), "mod.txt"
        )
        index = "100644 %s 0\tmod.txt\0" % ("2" * 40)
        self.assertTrue(self.run_cmp(" M mod.txt\0", tree, index_out=index)[0])

    def test_rt_d_partial_write_of_a_binary_blob(self):  # I06 (RV04): compared as bytes, never as decoded text
        import random

        rnd = random.Random(537)
        # host-limit: test-fixture 40000 pseudo-random bytes (byte values 0 to 255) of fixture content, sized above the helper's small-input path
        full = bytes(rnd.randrange(256) for _ in range(40000))
        self.put("big.bin", full[:16384])
        tree = self.tree_rec("100644", self.hash_obj(full), "big.bin")
        self.assertTrue(self.run_cmp(" M big.bin\0", tree, cat={"big.bin": full})[0])
        self.put("big.bin", full[:16383] + bytes([full[16383] ^ 1]))  # a user's edit that is not a prefix
        self.assertFalse(self.run_cmp(" M big.bin\0", tree, cat={"big.bin": full})[0])

    def test_rt_e_ignorecase_spellings_that_fold(self):  # I07 (RV05)
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        for v in ("true\n", "yes\n", "on\n", "1\n", "TRUE\n", "Yes\n", "\n", "2\n", "-1\n", "maybe\n", "0x1\n"):
            self.assertTrue(
                self.run_cmp(" M README\0", tree, ignorecase=v, config_rc=0, cat={"README": "target\n"})[0], repr(v)
            )

    def test_inv_i07_ignorecase_read_that_does_not_answer_folds(self):  # I07 (RV12): an unanswered read is never "not folding"
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        for rc in (128, 2, 255):
            self.assertTrue(self.run_cmp(" M README\0", tree, config_rc=rc, cat={"README": "target\n"})[0], rc)
            # even if the failed read left a false-looking value on stdout, a read that failed answers nothing
            self.assertTrue(
                self.run_cmp(" M README\0", tree, ignorecase="false\n", config_rc=rc, cat={"README": "target\n"})[0], rc
            )

    def test_rt_e2_ignorecase_spellings_that_do_not_fold(self):  # I07 golden-FALSE: git reads these as false
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        for v in ("false\n", "no\n", "off\n", "0\n", "False\n", "OFF\n"):
            self.assertFalse(
                self.run_cmp(" M README\0", tree, ignorecase=v, config_rc=0, cat={"README": "target\n"})[0], repr(v)
            )
        # unset (rc 1): git's default, names are exact
        self.assertFalse(self.run_cmp(" M README\0", tree, config_rc=1, cat={"README": "target\n"})[0])

    def test_rt_f_target_deletes_gitattributes(self):  # I08 (RV06)
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        index = "100644 %s 0\t.gitattributes\x00" % ("3" * 40) + "100644 %s 0\tREADME\x00" % ("1" * 40)
        self.assertTrue(self.run_cmp(" M README\0", tree, index_out=index, cat={"README": "target\n"})[0])

    def test_rt_h_symlink_with_non_ascii_text_added_by_the_target(self):  # I09 (RV08)
        os.symlink("caf\u00e9", os.path.join(self.tmp, "lnk"))
        tree = self.tree_rec("120000", self.hash_obj("caf\u00e9".encode()), "lnk")
        self.assertTrue(self.run_cmp("", tree, index_out="")[0])

    def test_rt_i_gitattributes_in_a_subdirectory_changes(self):  # I10 (RV09)
        os.makedirs(os.path.join(self.tmp, "sub"))
        self.put("sub/README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "sub/README") + self.tree_rec(
            "100644", self.hash_obj(b"* text eol=crlf\n"), "sub/.gitattributes"
        )
        index = "100644 %s 0\tsub/README\0" % ("1" * 40)
        self.assertTrue(self.run_cmp(" M sub/README\0", tree, index_out=index, cat={"sub/README": "target\n"})[0])

    def test_rt_j_unreadable_hash_status_is_blamed_even_if_a_later_read_works(self):  # I11 (CF07 / RV10)
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        for status in ("unreadable", "too-large", "not-regular:fifo", "not-regular:symlink", "not-regular:dir"):
            old = E.fs_blob_sha
            E.fs_blob_sha = lambda path, hexlen, s=status: (s, "")
            try:
                self.assertTrue(self.run_cmp(" M README\0", tree, cat={"README": "target\n"})[0], status)
            finally:
                E.fs_blob_sha = old

    def test_rt_k_non_utf8_name_added_by_the_target_plain_text(self):  # I12: a lossy listing cannot be decided
        self.put_b(b"caf\xe9.txt", b"new\n")
        tree = self.tree_rec("100644", self.hash_obj(b"new\n"), "caf\ufffd.txt")
        self.assertTrue(self.run_cmp("", tree, index_out="")[0])

    def test_rt_l_budget_spent_is_not_a_user_edit(self):  # I13 (RV13)
        tree, status = "", ""
        for i in range(E.BLOB_COMPARE_MAX + 1):
            n = "f%03d" % i
            self.put(n, b"user\n")
            tree += self.tree_rec("100644", self.hash_obj(b"target\n"), n)
            status += " M %s\0" % n
        # host-limit: test-fixture 500 generated fixture entries, enough to exceed the tested batch or truncation threshold
        self.assertTrue(self.run_cmp(status, tree, cat=dict(("f%03d" % i, "target\n") for i in range(500)))[0])

    def test_inv_i12_non_utf8_name_added_by_the_target_exact_bytes(self):
        name = b"caf\xe9.txt"
        self.put_b(name, b"new\n")
        tree = self.rawtext(self.tree_rec_b("100644", self.hash_obj(b"new\n"), name))
        self.assertTrue(self.run_cmp("", tree, index_out="")[0])  # the file at THOSE bytes is the target's
        self.put_b(name, b"a user file\n")
        self.assertFalse(self.run_cmp("", tree, index_out="", cat={"caf\ufffd.txt": "new\n"})[0])
        os.unlink(os.path.join(os.fsencode(self.tmp), name))
        self.assertFalse(self.run_cmp("", tree, index_out="")[0])  # absent: the write never reached it

    def test_inv_i14_two_non_utf8_names_stay_two_names(self):
        # the lossy text of both is 'a\ufffd'; as bytes the index has only a\xe9, so a\xea is ADDED by the target
        self.put_b(b"a\xea", b"new\n")
        oid = self.hash_obj(b"new\n")
        tree = self.rawtext(self.tree_rec_b("100644", oid, b"a\xe9") + self.tree_rec_b("100644", oid, b"a\xea"))
        index = self.rawtext(b"100644 " + (b"1" * 40) + b" 0\ta\xe9\0")
        self.assertTrue(self.run_cmp("", tree, index_out=index)[0])

    def test_inv_i16_lossy_plain_text_listings_are_not_decided(self):
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        bad_index = "100644 %s 0\tcaf\ufffd\0" % ("1" * 40)
        self.assertTrue(self.run_cmp(" M README\0", tree, index_out=bad_index, cat={"README": "target\n"})[0])
        self.assertTrue(self.run_cmp(" M README\0", tree + "100644 blob %s\tx\ufffd\0" % ("2" * 40),
                                     cat={"README": "target\n"})[0])

    def test_inv_i17_exact_bytes_with_a_real_replacement_character_are_decided(self):
        name = "caf\ufffd.txt".encode()  # valid UTF-8 for U+FFFD: a name, not a loss
        self.put_b(name, b"a user file\n")
        tree = self.rawtext(self.tree_rec_b("100644", self.hash_obj(b"new\n"), name))
        self.assertFalse(self.run_cmp("", tree, index_out="", cat={"caf\ufffd.txt": "new\n"})[0])

    def test_inv_i18_hidden_listing_that_does_not_answer_or_is_lossy_is_not_settled(self):
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        self.assertTrue(self.run_cmp(" M README\0", tree, hidden_rc=128, cat={"README": "target\n"})[0])
        self.assertTrue(self.run_cmp(" M README\0", tree, hidden="H x\ufffd\0", cat={"README": "target\n"})[0])

    def test_inv_i19_gitattributes_changed_in_the_work_tree_is_not_decided(self):
        self.put("README", b"a user edit\n")
        self.put(".gitattributes", b"* text eol=crlf\n")
        blob = self.hash_obj(b"* text\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README") + self.tree_rec(
            "100644", blob, ".gitattributes"
        )
        index = "100644 %s 0\tREADME\x00100644 %s 0\t.gitattributes\x00" % ("1" * 40, blob)  # index == target
        self.assertTrue(self.run_cmp(" M .gitattributes\0 M README\0", tree, index_out=index,
                                     cat={"README": "target\n"})[0])
        # golden-FALSE: the same .gitattributes untouched (not in the status): the user edit stays settled
        self.assertFalse(self.run_cmp(" M README\0", tree, index_out=index, cat={"README": "target\n"})[0])

    def test_inv_i20_untracked_gitattributes_above_the_path_is_not_decided(self):
        os.makedirs(os.path.join(self.tmp, "sub", "deep"))
        self.put("sub/deep/README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "sub/deep/README")
        index = "100644 %s 0\tsub/deep/README\0" % ("1" * 40)
        args = dict(index_out=index, cat={"sub/deep/README": "target\n"})
        self.assertFalse(self.run_cmp(" M sub/deep/README\0", tree, **args)[0])
        for where in (".gitattributes", "sub/.gitattributes", "sub/deep/.gitattributes"):
            self.put(where, b"* text eol=crlf\n")  # created by the user: untracked, no status line
            self.assertTrue(self.run_cmp(" M sub/deep/README\0", tree, **args)[0], where)
            os.unlink(os.path.join(self.tmp, where))

    def test_inv_i21_render_inputs_configured_are_not_decided(self):
        self.put("README", b"a user edit\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "README")
        for line in ("filter.lfs.smudge git-lfs smudge\n", "filter.lfs.process git-lfs filter-process\n", "core.autocrlf true\n",
                     "core.autocrlf\n", "core.eol crlf\n", "core.eol native\n", "core.attributesfile /x/attrs\n",
                     "core.autocrlf false\ncore.autocrlf true\n"):
            res, r = self.run_cmp(" M README\0", tree, inputs=line, inputs_rc=0, cat={"README": "target\n"})
            self.assertTrue(res, line)
            self.assertEqual([a for _, a in r.seen if a[0] == "cat-file"], [], line)  # no program is run
        # round 4 (N3): settings whose effective value renders nothing do not blame a user's edit
        for line in ("filter.nd.clean cat\n", "filter.nd.required true\n", "core.autocrlf false\n", "core.autocrlf input\n",
                     "core.eol lf\n", "core.autocrlf true\ncore.autocrlf false\n"):
            self.assertFalse(self.run_cmp(" M README\0", tree, inputs=line, inputs_rc=0, cat={"README": "target\n"})[0], line)
        self.assertTrue(self.run_cmp(" M README\0", tree, inputs_rc=128, cat={"README": "target\n"})[0])
        # golden-FALSE: nothing configured (rc 1): the user edit is told apart from the write's content
        self.assertFalse(self.run_cmp(" M README\0", tree, inputs_rc=1, cat={"README": "target\n"})[0])

    def test_inv_i21_render_inputs_are_read_once_and_only_when_a_content_compare_needs_them(self):
        tree = ""
        status = ""
        for n in ("a", "b", "c"):
            self.put(n, b"user\n")
            tree += self.tree_rec("100644", self.hash_obj(b"target\n"), n)
            status += " M %s\0" % n
        _, r = self.run_cmp(status, tree, cat={"a": "target\n", "b": "target\n", "c": "target\n"})
        self.assertEqual(len([a for _, a in r.seen if a[:3] == ("config", "-z", "--get-regexp")]), 1)
        self.put("raw", b"target\n")  # the raw compare decides: no config read at all
        _, r2 = self.run_cmp(" M raw\0", self.tree_rec("100644", self.hash_obj(b"target\n"), "raw"))
        self.assertEqual([a for _, a in r2.seen if a[0] == "config" and a[1:3] == ("-z", "--get-regexp")], [])

    def test_inv_i24_hidden_paths(self):
        # skip-worktree / assume-unchanged paths are not in the status read
        self.put("mod.txt", b"target\n")
        tree = self.tree_rec("100644", self.hash_obj(b"target\n"), "mod.txt")
        index = "100644 %s 0\tmod.txt\0" % ("1" * 40)
        for tag in ("h ", "S ", "s "):  # assume-unchanged, skip-worktree, both
            self.assertTrue(self.run_cmp("", tree, index_out=index, hidden=tag + "mod.txt\0")[0], tag)
        # golden-FALSE: a hidden path the user's content sits at stays settled; the same without the flag is clean
        self.put("mod.txt", b"a user edit\n")
        self.assertFalse(self.run_cmp("", tree, index_out=index, hidden="h mod.txt\0",
                                      cat={"mod.txt": "target\n"})[0])
        self.assertFalse(self.run_cmp("", tree, index_out=index, hidden="H mod.txt\0")[0])  # an ordinary tag is nothing
        # a skip-worktree path that the target changes and that is absent: the state before the write is not recorded,
        # so it may have been removed by the write: blamed (round 4, N1; stated cost for a sparse checkout)
        os.unlink(os.path.join(self.tmp, "mod.txt"))
        self.assertTrue(self.run_cmp("", tree, index_out=index, hidden="S mod.txt\0")[0])
        # a hidden path the target leaves alone (same blob) is never a candidate, absent or not (round 4, N4)
        same = "100644 %s 0\tmod.txt\0" % self.hash_obj(b"target\n")
        self.assertFalse(self.run_cmp("", tree, index_out=same, hidden="S mod.txt\0")[0])
        self.put("mod.txt", b"target\n")
        self.assertFalse(self.run_cmp("", tree, index_out=same, hidden="h mod.txt\0")[0])

    def test_inv_i25_assume_unchanged_path_the_target_removes(self):
        index = "100644 %s 0\tgone.txt\0" % ("1" * 40)
        self.assertTrue(self.run_cmp("", "", index_out=index, hidden="h gone.txt\0")[0])  # gone: the write may have removed it
        self.put("gone.txt", b"mine\n")
        self.assertFalse(self.run_cmp("", "", index_out=index, hidden="h gone.txt\0")[0])  # still there: not the write's
        os.unlink(os.path.join(self.tmp, "gone.txt"))
        self.assertTrue(self.run_cmp("", "", index_out=index, hidden="S gone.txt\0")[0])  # round 4 (N1): skip-worktree too

    def test_inv_i37_every_lower_case_tag_is_a_hidden_path(self):  # R03: not only the tag h; R02: one byte is a name
        index = "100644 %s 0\tx\0" % ("1" * 40)
        for tag in ("h", "s", "f", "z", "S"):
            self.assertTrue(self.run_cmp("", "", index_out=index, hidden=tag + " x\0")[0], tag)  # gone: blamed (unknown before)
        self.assertFalse(self.run_cmp("", "", index_out=index, hidden="H x\0")[0])  # an ordinary tag is nothing
        self.assertFalse(self.run_cmp("", "", index_out=index, hidden="h x\0", pre_hidden={})[0])  # absent before

    def test_inv_i42_ignored_clobber_names_that_decode_alike_only_ever_add_a_hit(self):
        # the decoded-names class, safe direction: an ignored file and a target path that differ only in undecodable
        # bytes compare equal as text: a (false) hit that blocks the move, never a missed one
        def raw(b):
            x = E.RawText(b.decode("utf-8", "replace"))
            x.raw = b
            return x

        def script(repo, args):
            if args[0] == "ls-files":
                return ("exit", 0, raw(b"a\xe9\0"), "")
            if args[0] == "ls-tree":
                return ("exit", 0, raw(b"a\xe8\0"), "")
            raise AssertionError(args)

        self.assertEqual(len(E.ignored_clobbers(scripted_runner(script), self.tmp, SHA)), 1)

    def test_inv_i39_next_run_hidden_read_that_does_not_answer_keeps_the_marker(self):
        def script(repo, args):
            if args[0] == "ls-files" and args[1] == "-s":
                empty = E.RawText("")
                empty.raw = b""
                return ("exit", 0, empty, "")
            if args[0] == "ls-files" and args[1] == "-v":
                return ("exit", 128, "", "boom")
            raise AssertionError(args)

        self.assertTrue(E.earlier_write_left_hidden(scripted_runner(script), E.Repo(self.tmp, ".", 0, None), "fast-forward", self.tmp))

    def test_inv_i39_next_run_index_read_that_does_not_answer_keeps_the_marker(self):
        def script(repo, args):
            if args[0] == "ls-files" and args[1] == "-s":
                return ("exit", 128, "", "boom")
            raise AssertionError(args)

        self.assertTrue(E.earlier_write_left_hidden(scripted_runner(script), E.Repo(self.tmp, ".", 0, None), "fast-forward", self.tmp))

    def test_inv_i28_user_content_with_a_replacement_character_is_a_user_edit(self):
        self.put("README", b"\xef\xbf\xbd only\n")  # the three bytes of U+FFFD in the file
        tree = self.tree_rec("100644", self.hash_obj(b"x\n"), "README")
        self.assertFalse(self.run_cmp(" M README\0", tree, cat={"README": b"x\n"})[0])
        self.put("README", b"\xe5")  # one byte of a three-byte character, as git's own output starts
        self.assertTrue(self.run_cmp(" M README\0", tree, cat={"README": "\u5de5".encode()})[0])  # a byte prefix
        self.put("README", b"\xe5\xb7")  # two bytes, then the output goes on differently: not a prefix
        self.assertFalse(self.run_cmp(" M README\0", tree, cat={"README": b"\xe5z"})[0])

    def test_inv_i28_lossy_cat_file_text_is_undecidable(self):
        self.put("README", b"\xff\xfe\n")
        tree = self.tree_rec("100644", self.hash_obj(b"x\n"), "README")
        self.assertTrue(self.run_cmp(" M README\0", tree, cat={"README": "\ufffd\ufffd\n"})[0])  # plain text, no bytes

    def test_inv_i29_empty_file_is_a_prefix_of_everything(self):
        self.put("README", b"")
        tree = self.tree_rec("100644", self.hash_obj(b"x\n"), "README")
        self.assertTrue(self.run_cmp(" M README\0", tree, cat={"README": "x\n"})[0])

    def test_inv_i32_directory_where_the_target_has_a_file(self):
        os.mkdir(os.path.join(self.tmp, "d"))
        tree = self.tree_rec("100644", self.hash_obj(b"x\n"), "d")
        self.assertTrue(self.run_cmp(" M d\0", tree)[0])
        self.assertTrue(self.run_cmp("", tree, index_out="")[0])

    def test_inv_i33_a_file_where_the_target_has_a_directory_is_a_users(self):
        self.put("d", b"a user file\n")  # the target adds d/f: the write cannot have put a file at d
        tree = self.tree_rec("100644", self.hash_obj(b"x\n"), "d/f")
        self.assertFalse(self.run_cmp("", tree, index_out="")[0])

    def test_inv_i26_symlink_text_is_hashed_as_bytes(self):
        for name, text in (("l1", "caf\u00e9"), ("l2", "\u0441\u0440\u043f"), ("l3", "plain")):
            os.symlink(text, os.path.join(self.tmp, name))
        os.symlink(b"\xff\xfe-x", os.path.join(self.tmp, "l4"))
        for name, text in (("l1", "caf\u00e9".encode()), ("l2", "\u0441\u0440\u043f".encode()), ("l3", b"plain"),
                           ("l4", b"\xff\xfe-x")):
            tree = self.tree_rec("120000", self.hash_obj(text), name)
            self.assertTrue(self.run_cmp("", tree, index_out="")[0], name)

    def test_inv_i26_symlink_with_a_non_ascii_name(self):
        name = "\u045b\u0438\u0440-caf\u00e9"
        os.symlink("dest", os.path.join(self.tmp, name))
        self.assertTrue(self.run_cmp("", self.tree_rec("120000", self.hash_obj(b"dest"), name), index_out="")[0])
        os.unlink(os.path.join(self.tmp, name))
        os.symlink("other", os.path.join(self.tmp, name))
        self.assertFalse(self.run_cmp("", self.tree_rec("120000", self.hash_obj(b"dest"), name), index_out="")[0])

    def test_inv_i26_hash_of_a_file_whose_size_changes_while_it_is_read(self):
        full = self.put("a.txt", b"0123456789")
        real = os.read
        n = []

        def grow(fd, size):
            n.append(1)
            return real(fd, size) + (b"extra" if len(n) == 1 else b"")  # more bytes than fstat said

        os.read = grow
        try:
            self.assertEqual(E.fs_blob_sha(full, 40), ("unreadable", ""))
        finally:
            os.read = real

    def test_inv_i26_readlink_that_fails_is_unreadable(self):
        os.symlink("dest", os.path.join(self.tmp, "l"))
        real = os.readlink

        def boom(path):
            raise FileNotFoundError(path)  # the link was removed between the lstat and the readlink

        os.readlink = boom
        try:
            self.assertEqual(E.fs_blob_sha(os.path.join(self.tmp, "l"), 40), ("unreadable", ""))
        finally:
            os.readlink = real

    def test_inv_i26_hash_accepts_str_and_bytes_paths(self):
        full = self.put("a.txt", b"hello\n")
        self.assertEqual(E.fs_blob_sha(full, 40), E.fs_blob_sha(os.fsencode(full), 40))

    def test_inv_i35_hidden_tag_parser_and_tree_parser_read_bytes(self):
        self.assertEqual(E.tree_blob_ids(b"100644 blob " + b"a" * 40 + b"\tx\xe9\x00160000 commit " + b"b" * 40 + b"\tsub\0"),
                         {b"x\xe9": "a" * 40})  # a gitlink is outside the compare
        self.assertEqual(E.index_blob_map(b"100644 " + b"a" * 40 + b" 0\tx\xe9\0"), {b"x\xe9": ("100644", "a" * 40)})

    def test_inv_i36_render_inputs_regex_matches_the_documented_keys_only(self):
        import re

        rx = re.compile(E.RENDER_INPUTS_RE)
        for k in ("filter.lfs.smudge", "filter.x.process", "core.autocrlf", "core.eol", "core.attributesfile"):
            self.assertTrue(rx.match(k), k)
        for k in ("core.ignorecase", "core.filemode", "user.name", "filtering.x", "core.autocrlfx", "xcore.eol"):
            self.assertFalse(rx.match(k), k)

    def test_inv_cat_file_arg_is_the_exact_name(self):
        self.put_b(b"caf\xe9.txt", b"user\n")
        name = b"caf\xe9.txt"
        tree = self.rawtext(self.tree_rec_b("100644", self.hash_obj(b"target\n"), name))
        _, r = self.run_cmp("", tree, index_out="", cat={})
        (args,) = [a for _, a in r.seen if a[0] == "cat-file"]
        self.assertEqual(os.fsencode(args[2][len("--path="):]), name)  # str with surrogate escapes: the same bytes

    def test_inv_ls_files_v_shape_is_allowed_and_closed(self):
        self.assertTrue(E.check_git_args(["ls-files", "-v", "-z"]))
        for bad in (["ls-files", "-v"], ["ls-files", "-v", "-z", "--"], ["ls-files", "-t", "-z"], ["ls-files", "-v", "-z", "x"]):
            with self.assertRaises(E.GitRefused):
                E.check_git_args(bad)


class RealGitMixin:
    """Helpers shared by the real-git classes (CON-537 round 5, R4-G: a subclass of a test class re-ran every parent test,
    39 tests ran twice): a fake-HOME git environment, ``scenario`` (a real failed ff-only merge) and ``settled``."""

    GIT = __import__("shutil").which("git")

    def setUp(self):
        # CON-537 round 4 (N3): a real-git member must not depend on the host's global or system git configuration
        # (core.autocrlf, git-lfs filter.* ...): the golden-FALSE members hold only on a host whose config carries none
        self._pre_hidden = {}
        saved = dict((k, os.environ.get(k)) for k in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_NOSYSTEM"))
        os.environ["GIT_CONFIG_GLOBAL"] = os.devnull
        os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
        self.addCleanup(self._restore_env, saved)

    @staticmethod
    def _restore_env(saved):
        for k, v in saved.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v

    def g(self, repo, *a, inp=None, check=True):
        import subprocess

        p = subprocess.run(
            [self.GIT, "-C", repo, "-c", "user.email=t@e", "-c", "user.name=t", "-c", "commit.gpgsign=false", *a],
            input=inp,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=check,
        )
        return p.stdout.decode()

    def rd(self, path):
        with open(path, "rb") as f:
            return f.read()

    def scenario(self, base, target, fsize=8192, attrs=None, config=(), pad=400, before_fail=None, force_add=False):
        """base / target: {path: bytes | ('L', link text) | ('X', bytes) | None (absent)}. Returns (repo, target id,
        head, index listing) after a real failed ff-only merge of target into base; asserts the failure shape."""
        import resource
        import shutil
        import signal
        import subprocess
        import tempfile

        tmp = tempfile.mkdtemp(prefix="con537g.")
        self.addCleanup(shutil.rmtree, tmp, True)
        repo = os.path.join(tmp, "r")
        os.mkdir(repo)
        self.g(repo, "init", "-q", "-b", "main")
        for k, v in config:
            self.g(repo, "config", k, v)
        for i in range(pad):
            with open(os.path.join(repo, "pad_%d.txt" % i), "w") as f:
                f.write("f%d\n" % i)
        if attrs:
            with open(os.path.join(repo, ".gitattributes"), "w") as f:
                f.write(attrs)

        def apply(tree):
            for path, v in tree.items():
                full = os.path.join(repo, path)
                if v is None:
                    if os.path.lexists(full):
                        os.unlink(full)
                    continue
                os.makedirs(os.path.dirname(full), exist_ok=True)
                if os.path.isdir(full) and not os.path.islink(full):
                    shutil.rmtree(full)
                elif os.path.lexists(full):
                    os.unlink(full)
                if isinstance(v, tuple) and v[0] == "L":
                    os.symlink(v[1], full)
                else:
                    data = v[1] if isinstance(v, tuple) else v
                    with open(full, "wb") as f:
                        f.write(data)
                    if isinstance(v, tuple):
                        os.chmod(full, 0o755)

        add = ["add", "-A"] + (["-f"] if force_add else [])
        apply(base)
        self.g(repo, *add)
        self.g(repo, "commit", "-qm", "base")
        apply(target)
        self.g(repo, *add)
        self.g(repo, "commit", "-qm", "target")
        tid = self.g(repo, "rev-parse", "HEAD").strip()
        self.g(repo, "reset", "-q", "--hard", "HEAD~1")
        if before_fail:
            before_fail(repo)
        head = self.g(repo, "rev-parse", "HEAD").strip()
        idx0 = self.g(repo, "ls-files", "-s", "-z")
        e0 = fresh_engine("con537_pre_hidden")  # what the engine reads right before a write (hidden_present_before)
        self._pre_hidden[repo] = e0.hidden_present_before(e0.Runner(self.GIT, 30, e0.time.monotonic() + 600), e0.Repo(repo, ".", 0, None))

        def limits():
            signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
            resource.setrlimit(resource.RLIMIT_FSIZE, (fsize, fsize))

        p = subprocess.run(
            [self.GIT, "-C", repo, "-c", "core.hooksPath=/dev/null", "merge", "--ff-only", tid],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL,
            preexec_fn=limits,
        )
        self.assertNotEqual(p.returncode, 0, "the write must fail: " + p.stdout.decode("utf-8", "replace"))
        self.assertEqual(self.g(repo, "rev-parse", "HEAD").strip(), head, "HEAD must be unchanged")
        self.assertEqual(self.g(repo, "ls-files", "-s", "-z"), idx0, "the index must be unchanged")
        return repo, tid, head, idx0

    def settled(self, repo, tid, head, idx0):
        e2 = fresh_engine("con537_real")
        r = e2.Runner(self.GIT, 30, e2.time.monotonic() + 600)
        rp = e2.Repo(repo, ".", 0, None)
        rp.rec["head_before"] = head
        return e2.write_settled(r, rp, "fast-forward", tid, e2.GitResult(True, 128, "", "", None), idx0,
                                self._pre_hidden.get(repo))


class Con537RealGit(RealGitMixin, unittest.TestCase):
    """The compare against REAL git (a fresh engine copy, the real spawn point). Every member of the class 'what a
    failed git write can leave in the work tree' is made by a REAL failed ``git merge --ff-only``: the file-size limit
    (RLIMIT_FSIZE, SIGXFSZ ignored, the EFBIG shape of a full disk) hits the new index (index.lock) or a work-tree
    file, after the work tree was changed; HEAD and the index are left unchanged. The oracle is the state git left
    (read by the test with git itself), the object under test is write_settled."""

    # -- the members; each asserts the state git left and then the verdict (False = a half-done write is shown) --
    def test_real_modified_path_holding_the_target_is_not_settled(self):
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.assertEqual(self.rd(os.path.join(sc[0], "mod.txt")), b"new\n")
        self.assertFalse(self.settled(*sc))

    def test_real_added_untracked_path_is_not_settled(self):  # N1
        sc = self.scenario({"keep.txt": b"k\n"}, {"fresh.txt": b"fresh content\n"})
        self.assertEqual(self.rd(os.path.join(sc[0], "fresh.txt")), b"fresh content\n")
        self.assertIn("?? fresh.txt", self.g(sc[0], "status", "--porcelain"))
        self.assertFalse(self.settled(*sc))

    def test_real_added_path_with_a_users_content_is_settled_when_the_write_did_not_reach_it(self):
        # golden-FALSE: the file exists with OTHER content and the write left nothing else (fsize big enough for the
        # index but the user's file is not the target's): the tree shows no half-done write
        def user_file(repo):
            with open(os.path.join(repo, "fresh.txt"), "w") as f:
                f.write("mine\n")

        # the failing merge refuses to overwrite an untracked file BEFORE touching anything: HEAD, index unchanged
        sc = self.scenario({"keep.txt": b"k\n"}, {"fresh.txt": b"fresh content\n"}, before_fail=user_file)
        self.assertEqual(self.rd(os.path.join(sc[0], "fresh.txt")), b"mine\n")
        self.assertTrue(self.settled(*sc))

    def test_real_deleted_path_is_not_settled(self):  # N1
        sc = self.scenario({"gone.txt": b"bye\n", "keep.txt": b"k\n"}, {"gone.txt": None})
        self.assertFalse(os.path.lexists(os.path.join(sc[0], "gone.txt")))
        self.assertIn(" D gone.txt", self.g(sc[0], "status", "--porcelain"))
        self.assertFalse(self.settled(*sc))

    def test_real_file_replaced_by_a_directory_is_not_settled(self):
        sc = self.scenario({"f": b"file\n"}, {"f": None, "f/x": b"in dir\n"})
        self.assertFalse(self.settled(*sc))

    def test_real_directory_replaced_by_a_file_is_not_settled(self):
        sc = self.scenario({"d/x": b"in dir\n"}, {"d/x": None, "d": b"now a file\n"})
        self.assertFalse(self.settled(*sc))

    def test_real_partial_write_is_not_settled(self):  # N2
        full = b"b" * 40000
        sc = self.scenario({"big.bin": b"a" * 2000}, {"big.bin": full}, fsize=16384, pad=3)
        have = self.rd(os.path.join(sc[0], "big.bin"))
        self.assertTrue(0 < len(have) < len(full) and full.startswith(have), len(have))
        self.assertFalse(self.settled(*sc))

    def test_real_eol_filter_path_is_not_settled(self):  # N2
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, attrs="*.txt text eol=crlf\n")
        self.assertEqual(self.rd(os.path.join(sc[0], "mod.txt")), b"new\r\n")
        self.assertFalse(self.settled(*sc))

    def test_real_user_edit_under_an_eol_filter_is_settled(self):
        def edit(repo):
            with open(os.path.join(repo, "mod.txt"), "wb") as f:
                f.write(b"my edit\r\n")

        # the user's edit makes the tree dirty before the write: git refuses at once, nothing half-done
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, attrs="*.txt text eol=crlf\n", before_fail=edit)
        self.assertEqual(self.rd(os.path.join(sc[0], "mod.txt")), b"my edit\r\n")
        self.assertTrue(self.settled(*sc))

    def test_real_ident_filter_path_is_not_settled(self):
        sc = self.scenario({"mod.txt": b"$Id$ old\n"}, {"mod.txt": b"$Id$ new\n"}, attrs="*.txt ident\n")
        self.assertIn(b"$Id:", self.rd(os.path.join(sc[0], "mod.txt")))
        self.assertFalse(self.settled(*sc))

    def test_real_smudge_filter_path_is_not_settled(self):
        cfg = (("filter.up.smudge", "tr a-z A-Z"), ("filter.up.clean", "tr A-Z a-z"))
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, attrs="*.txt filter=up\n", config=cfg)
        self.assertEqual(self.rd(os.path.join(sc[0], "mod.txt")), b"NEW\n")
        self.assertFalse(self.settled(*sc))

    def test_real_mode_only_change_is_not_settled(self):
        sc = self.scenario({"run.sh": b"echo\n"}, {"run.sh": ("X", b"echo\n")})
        self.assertTrue(os.stat(os.path.join(sc[0], "run.sh")).st_mode & 0o100)
        self.assertFalse(self.settled(*sc))

    def test_real_symlink_replacing_a_file_is_not_settled(self):
        sc = self.scenario({"l": b"file\n"}, {"l": ("L", "dest")})
        self.assertTrue(os.path.islink(os.path.join(sc[0], "l")))
        self.assertFalse(self.settled(*sc))

    def test_real_file_replacing_a_symlink_is_not_settled(self):
        sc = self.scenario({"l": ("L", "dest")}, {"l": b"file\n"})
        self.assertFalse(os.path.islink(os.path.join(sc[0], "l")))
        self.assertFalse(self.settled(*sc))

    def test_real_ignored_path_added_by_the_target_is_not_settled(self):
        sc = self.scenario(
            {".gitignore": b"*.log\n", "keep.txt": b"k\n"}, {"build.log": b"log\n"}, force_add=True
        )
        self.assertEqual(self.rd(os.path.join(sc[0], "build.log")), b"log\n")
        self.assertEqual(self.g(sc[0], "status", "--porcelain"), "")  # status cannot see it
        self.assertFalse(self.settled(*sc))

    def test_real_case_folding_repository_is_not_settled(self):
        # core.ignorecase=true: the file system may fold names; the compare cannot tell paths apart: not settled
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, config=(("core.ignorecase", "true"),))
        self.assertFalse(self.settled(*sc))

    def test_real_unchanged_when_the_write_stopped_before_the_work_tree_is_settled(self):
        # an index.lock held by someone else: git stops before it touches a file; nothing half-done
        import shutil
        import tempfile

        tmp = tempfile.mkdtemp(prefix="con537h.")
        self.addCleanup(shutil.rmtree, tmp, True)
        repo = os.path.join(tmp, "r")
        os.mkdir(repo)
        self.g(repo, "init", "-q", "-b", "main")
        with open(os.path.join(repo, "a.txt"), "w") as f:
            f.write("1\n")
        self.g(repo, "add", "-A")
        self.g(repo, "commit", "-qm", "b")
        with open(os.path.join(repo, "a.txt"), "w") as f:
            f.write("2\n")
        self.g(repo, "add", "-A")
        self.g(repo, "commit", "-qm", "t")
        tid = self.g(repo, "rev-parse", "HEAD").strip()
        self.g(repo, "reset", "-q", "--hard", "HEAD~1")
        head = self.g(repo, "rev-parse", "HEAD").strip()
        idx0 = self.g(repo, "ls-files", "-s", "-z")
        open(os.path.join(repo, ".git", "index.lock"), "w").close()
        self.g(repo, "merge", "--ff-only", tid, check=False)
        self.assertEqual(self.rd(os.path.join(repo, "a.txt")), b"1\n")
        self.assertTrue(self.settled(repo, tid, head, idx0))

    def test_real_read_only_directory_leaves_the_old_content_and_is_settled(self):
        if os.geteuid() == 0:
            self.skipTest("root ignores directory modes")

        def lock_dir(repo):
            os.chmod(os.path.join(repo, "ro"), 0o555)

        sc = self.scenario({"ro/f.txt": b"old\n"}, {"ro/f.txt": b"new\n"}, before_fail=lock_dir, fsize=1 << 30)
        self.addCleanup(os.chmod, os.path.join(sc[0], "ro"), 0o755)
        self.assertEqual(self.rd(os.path.join(sc[0], "ro", "f.txt")), b"old\n")
        self.assertTrue(self.settled(*sc))

    def test_real_sparse_checkout_path_outside_the_cone_is_not_a_leftover(self):
        def sparse(repo):
            self.g(repo, "sparse-checkout", "set", "--cone", "in")

        sc = self.scenario({"in/a.txt": b"1\n", "out/b.txt": b"1\n"}, {"out/b.txt": b"2\n"}, before_fail=sparse)
        self.assertFalse(os.path.exists(os.path.join(sc[0], "out", "b.txt")))
        self.assertTrue(self.settled(*sc))

    def test_real_new_submodule_path_is_outside_the_compare(self):
        # stated limit: a gitlink path has no work-tree content to compare (--ignore-submodules=all); the compare
        # sees an empty directory as nothing, and the stage-pin logic reads the gitlink itself
        import shutil
        import tempfile

        tmp = tempfile.mkdtemp(prefix="con537s.")
        self.addCleanup(shutil.rmtree, tmp, True)
        sub = os.path.join(tmp, "sub")
        os.mkdir(sub)
        self.g(sub, "init", "-q", "-b", "main")
        open(os.path.join(sub, "s.txt"), "w").write("s\n")
        self.g(sub, "add", "-A")
        self.g(sub, "commit", "-qm", "s")

        sc = self.scenario({"keep.txt": b"k\n"}, {"keep.txt": b"k2\n"})
        repo = sc[0]
        # a repository whose target adds a gitlink: build it with git directly
        self.g(repo, "checkout", "-q", "--detach", "HEAD")
        self.g(repo, "checkout", "-q", "--", ".")
        self.g(repo, "-c", "protocol.file.allow=always", "submodule", "add", "-q", sub, "libs/s")
        self.g(repo, "commit", "-qm", "add sub")
        tid2 = self.g(repo, "rev-parse", "HEAD").strip()
        self.g(repo, "reset", "-q", "--hard", "HEAD~1")
        shutil.rmtree(os.path.join(repo, "libs"), ignore_errors=True)
        head = self.g(repo, "rev-parse", "HEAD").strip()
        idx0 = self.g(repo, "ls-files", "-s", "-z")
        self.assertTrue(self.settled(repo, tid2, head, idx0))

    def test_real_git_compare_golden_false_user_edit(self):
        def edit(repo):
            with open(os.path.join(repo, "README"), "w") as f:
                f.write("my own edit\n")

        sc = self.scenario({"README": b"old\n"}, {"README": b"new\n"}, before_fail=edit)
        self.assertTrue(self.settled(*sc))

    def test_real_fifo_swapped_in_is_not_settled_and_returns(self):
        sc = self.scenario({"README": b"old\n"}, {"README": b"new\n"})
        os.unlink(os.path.join(sc[0], "README"))
        os.mkfifo(os.path.join(sc[0], "README"))
        self.assertFalse(self.settled(*sc))

    # ---- CON-537 round 3: the members of docs/findings/con537_settle_decision_inventory.md, each from a REAL failed merge ----
    def test_real_non_utf8_name_added_by_the_target_is_not_settled(self):  # I12 (round 2, F1)
        name = os.fsdecode(b"caf\xe9.txt")
        sc = self.scenario({"keep.txt": b"k\n"}, {name: b"fresh content\n"})
        self.assertEqual(self.rd(os.path.join(os.fsencode(sc[0]), b"caf\xe9.txt")), b"fresh content\n")
        self.assertFalse(self.settled(*sc))

    def test_real_non_utf8_name_user_file_at_that_name_is_settled(self):  # I12 golden-FALSE
        name = os.fsdecode(b"caf\xe9.txt")

        def user_file(repo):
            with open(os.path.join(os.fsencode(repo), b"caf\xe9.txt"), "wb") as f:
                f.write(b"mine\n")

        sc = self.scenario({"keep.txt": b"k\n"}, {name: b"fresh content\n"}, before_fail=user_file)
        self.assertTrue(self.settled(*sc))

    def test_real_target_adds_a_path_in_a_new_directory_is_not_settled(self):  # I03
        sc = self.scenario({"keep.txt": b"k\n"}, {"newdir/deeper/fresh.txt": b"fresh content\n"})
        self.assertEqual(self.rd(os.path.join(sc[0], "newdir", "deeper", "fresh.txt")), b"fresh content\n")
        self.assertFalse(self.settled(*sc))

    def test_real_a_users_recreated_file_sorting_first_does_not_hide_the_writes(self):  # I04
        sc = self.scenario({"a.txt": b"old a\n", "mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        with open(os.path.join(sc[0], "a.txt"), "w") as f:
            f.write("the user changed this after the failure\n")
        self.assertIn(" M a.txt", self.g(sc[0], "status", "--porcelain"))
        self.assertFalse(self.settled(*sc))

    def test_real_an_added_path_the_user_removed_sorting_first_does_not_hide_the_writes(self):  # I05
        sc = self.scenario({"keep.txt": b"k\n", "mod.txt": b"old\n"}, {"a_fresh.txt": b"fresh\n", "mod.txt": b"new\n"})
        os.unlink(os.path.join(sc[0], "a_fresh.txt"))
        self.assertFalse(self.settled(*sc))

    def test_real_partial_binary_write_is_not_settled_and_an_edit_of_it_is(self):  # I06
        import random

        rnd = random.Random(537)
        # host-limit: test-fixture 40000 pseudo-random bytes (byte values 0 to 255) of fixture content, sized above the helper's small-input path
        full = bytes(rnd.randrange(256) for _ in range(40000))
        sc = self.scenario({"big.bin": b"a" * 2000}, {"big.bin": full}, fsize=16384, pad=3)
        have = self.rd(os.path.join(sc[0], "big.bin"))
        self.assertTrue(0 < len(have) < len(full) and full.startswith(have), len(have))
        self.assertFalse(self.settled(*sc))
        with open(os.path.join(sc[0], "big.bin"), "wb") as f:
            f.write(b"\xff" + have[1:])  # the user overwrote it after the failure
        self.assertTrue(self.settled(*sc))

    def test_real_ignorecase_spellings_that_git_reads_as_true_are_not_settled(self):  # I07
        for how in ("yes", "on", "1", "2", "TRUE", "valueless"):
            sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
            with open(os.path.join(sc[0], "mod.txt"), "w") as f:
                f.write("a user edit after the failure\n")
            if how == "valueless":
                with open(os.path.join(sc[0], ".git", "config"), "a") as f:
                    f.write("[core]\n\tignorecase\n")
            else:
                self.g(sc[0], "config", "core.ignorecase", how)
            self.assertEqual(self.g(sc[0], "config", "--type=bool", "core.ignorecase").strip(), "true", how)
            self.assertFalse(self.settled(*sc), how)

    def test_real_ignorecase_spellings_that_git_reads_as_false_are_settled(self):  # I07 golden-FALSE
        for how in ("false", "no", "off", "0"):
            sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
            with open(os.path.join(sc[0], "mod.txt"), "w") as f:
                f.write("a user edit after the failure\n")
            self.g(sc[0], "config", "core.ignorecase", how)
            self.assertEqual(self.g(sc[0], "config", "--type=bool", "core.ignorecase").strip(), "false", how)
            self.assertTrue(self.settled(*sc), how)

    def test_real_gitattributes_edited_after_the_failure_is_not_settled(self):  # I19 (F4)
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, attrs="*.txt text eol=crlf\n")
        self.assertEqual(self.rd(os.path.join(sc[0], "mod.txt")), b"new\r\n")
        with open(os.path.join(sc[0], ".gitattributes"), "a") as f:
            f.write("# edited by the user\n")
        self.assertIn(" M .gitattributes", self.g(sc[0], "status", "--porcelain"))
        self.assertFalse(self.settled(*sc))

    def test_real_untracked_gitattributes_created_after_the_failure_is_not_settled(self):  # I20
        sc = self.scenario({"sub/mod.txt": b"old\n"}, {"sub/mod.txt": b"new\n"})
        with open(os.path.join(sc[0], "sub", ".gitattributes"), "w") as f:
            f.write("*.txt text eol=crlf\n")
        with open(os.path.join(sc[0], "sub", "mod.txt"), "wb") as f:
            f.write(b"new\r\n")  # a user's file that looks like the converted write
        self.assertFalse(self.settled(*sc))

    def test_real_non_deterministic_smudge_filter_is_not_settled(self):  # I21 (F5)
        cfg = (("filter.nd.smudge", "sh -c 'cat; date +%s%N'"), ("filter.nd.clean", "sed -E '/^[0-9]{15,}$/d'"))
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, attrs="*.txt filter=nd\n", config=cfg)
        self.assertTrue(self.rd(os.path.join(sc[0], "mod.txt")).startswith(b"new\n"))
        self.assertFalse(self.settled(*sc))

    def test_real_a_filter_program_is_never_run_by_the_compare(self):  # I21 (F5): the compare itself must not run it
        import shutil
        import tempfile

        tmp = tempfile.mkdtemp(prefix="con537f.")
        self.addCleanup(shutil.rmtree, tmp, True)
        flag = os.path.join(tmp, "ran")
        cfg = (("filter.nd.smudge", "sh -c 'cat; touch %s'" % flag), ("filter.nd.clean", "cat"))
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, attrs="*.txt filter=nd\n", config=cfg)
        self.assertTrue(os.path.exists(flag), "the failed write itself ran the smudge filter")
        os.unlink(flag)
        with open(os.path.join(sc[0], "mod.txt"), "w") as f:
            f.write("a user edit\n")
        self.settled(*sc)
        self.assertFalse(os.path.exists(flag), "the compare ran a filter program")

    def test_real_assume_unchanged_path_the_write_rewrote_is_not_settled(self):  # I24
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.g(sc[0], "update-index", "--assume-unchanged", "mod.txt")
        self.assertEqual(self.g(sc[0], "status", "--porcelain"), "")  # git status cannot see it
        self.assertFalse(self.settled(*sc))

    def test_real_skip_worktree_path_the_write_rewrote_is_not_settled(self):  # I24
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.g(sc[0], "update-index", "--skip-worktree", "mod.txt")
        self.assertEqual(self.g(sc[0], "status", "--porcelain"), "")
        self.assertFalse(self.settled(*sc))

    def test_real_assume_unchanged_path_with_a_users_content_is_settled(self):  # I24 golden-FALSE
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        with open(os.path.join(sc[0], "mod.txt"), "w") as f:
            f.write("a user edit\n")
        self.g(sc[0], "update-index", "--assume-unchanged", "mod.txt")
        self.assertTrue(self.settled(*sc))

    def test_real_symlink_with_non_ascii_name_and_text_added_by_the_target_is_not_settled(self):  # I26
        sc = self.scenario({"keep.txt": b"k\n"}, {os.fsdecode("\u045b\u0438\u0440-caf\u00e9".encode()): ("L", "caf\u00e9")})
        self.assertTrue(os.path.islink(os.path.join(sc[0], "\u045b\u0438\u0440-caf\u00e9")))
        self.assertFalse(self.settled(*sc))

    def test_real_a_users_edit_under_a_configured_filter_is_blamed_conservatively(self):  # I21: the stated cost
        cfg = (("filter.up.smudge", "tr a-z A-Z"), ("filter.up.clean", "tr A-Z a-z"))
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, attrs="*.txt filter=up\n", config=cfg)
        with open(os.path.join(sc[0], "mod.txt"), "w") as f:
            f.write("a user edit\n")
        self.assertFalse(self.settled(*sc))  # not provable without running the program: not settled


class Con537RealGitRound4(RealGitMixin, unittest.TestCase):
    """CON-537 round 4 (review round 3, N1 to N5): the hidden-path class (index tag x what the target does x work-tree
    state before and after x the next run's marker decision), the decoded-names class, and the render-inputs rule.
    Reviewer tests of round 3 (harness/reviewer_tests_r3.py) are adopted here as test_rv3_*."""

    USER = b"a user edit made in the window\n"

    def put(self, repo, rel, data):
        with open(os.path.join(repo, rel), "wb") as f:
            f.write(data)

    def hide(self, tag, name):
        flags = {"h": ["--assume-unchanged"], "S": ["--skip-worktree"], "s": ["--assume-unchanged", "--skip-worktree"]}[tag]
        return lambda r: self.g(r, "update-index", *flags, name)

    # ---- N1: hidden path x target removes it x present before the write (tags h, S, s) ----
    def test_rv3_RED_n1_skip_worktree_file_the_write_removed_is_not_settled(self):
        sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"committed defaults\n"}, {"local.cfg": None},
                           before_fail=self.hide("S", "local.cfg"))
        self.assertFalse(os.path.lexists(os.path.join(sc[0], "local.cfg")), "the failed write removed the file")
        self.assertEqual(self.g(sc[0], "status", "--porcelain"), "", "status shows nothing (skip-worktree)")
        self.assertFalse(self.settled(*sc))

    def test_inv_i37_hidden_path_removed_by_the_write_is_blamed_for_every_tag(self):
        for tag in ("h", "S", "s"):
            sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"committed defaults\n"}, {"local.cfg": None},
                               before_fail=self.hide(tag, "local.cfg"))
            self.assertFalse(os.path.lexists(os.path.join(sc[0], "local.cfg")), tag)
            self.assertFalse(self.settled(*sc), tag)

    def test_inv_i37_hidden_path_the_target_removes_and_the_user_modified_is_settled(self):
        # golden-FALSE: with local content git refuses the merge at once (nothing removed): the file is the user's
        for tag in ("h", "S"):
            def mod(r, tag=tag):
                self.put(r, "local.cfg", b"my local settings\n")
                self.hide(tag, "local.cfg")(r)

            sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"committed defaults\n"}, {"local.cfg": None}, before_fail=mod)
            self.assertEqual(self.rd(os.path.join(sc[0], "local.cfg")), b"my local settings\n", tag)
            self.assertTrue(self.settled(*sc), tag)

    def test_inv_i37_hidden_path_absent_before_the_write_is_not_the_writes(self):
        # golden-FALSE (a sparse checkout): absent BEFORE the write (read right before it), the write had nothing to
        # remove; when the state before is unknown (None) the path is blamed (fail closed)
        def sparse(r):
            self.g(r, "update-index", "--skip-worktree", "local.cfg")
            os.unlink(os.path.join(r, "local.cfg"))

        sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"committed defaults\n"}, {"local.cfg": None}, before_fail=sparse)
        self.assertEqual(self._pre_hidden[sc[0]], {})
        self.assertTrue(self.settled(*sc))
        self._pre_hidden[sc[0]] = None
        self.assertFalse(self.settled(*sc))

    def test_inv_i37_hidden_path_the_target_changes_and_that_is_gone_is_blamed(self):
        # a changed hidden path: the write removes the old file before it creates the new one
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, before_fail=self.hide("S", "mod.txt"))
        os.unlink(os.path.join(sc[0], "mod.txt"))
        self.assertFalse(self.settled(*sc))

    def test_inv_i37_one_byte_hidden_path_is_a_hidden_path(self):  # R02: a one-byte name is a name
        sc = self.scenario({"x": b"committed\n", "keep.txt": b"k\n"}, {"x": None}, before_fail=self.hide("h", "x"))
        self.assertFalse(os.path.lexists(os.path.join(sc[0], "x")))
        self.assertFalse(self.settled(*sc))

    # ---- N4: a hidden path the target does not change is never a candidate ----
    def test_rv3_RED_n4_untouched_assume_unchanged_file_does_not_blame_a_users_edit(self):
        sc = self.scenario({"mod.txt": b"old\n", "au.txt": b"au content\n"}, {"mod.txt": b"new\n"},
                           before_fail=self.hide("h", "au.txt"))
        self.assertEqual(self.rd(os.path.join(sc[0], "mod.txt")), b"new\n")
        self.put(sc[0], "mod.txt", self.USER)
        self.assertTrue(self.settled(*sc))

    def test_inv_i38_untouched_hidden_path_never_blames_a_users_edit_every_tag(self):
        for tag in ("h", "S", "s"):
            sc = self.scenario({"mod.txt": b"old\n", "au.txt": b"au content\n"}, {"mod.txt": b"new\n"},
                               before_fail=self.hide(tag, "au.txt"))
            self.put(sc[0], "mod.txt", self.USER)
            self.assertTrue(self.settled(*sc), tag)

    def test_inv_i38_untouched_hidden_path_does_not_hide_a_real_write_leftover(self):
        sc = self.scenario({"mod.txt": b"old\n", "au.txt": b"au content\n"}, {"mod.txt": b"new\n"},
                           before_fail=self.hide("h", "au.txt"))
        self.assertEqual(self.rd(os.path.join(sc[0], "mod.txt")), b"new\n")
        self.assertFalse(self.settled(*sc))  # the target's content is still there: the write's

    def test_rv3_ctl_n4_users_edit_without_hidden_file_is_settled(self):
        sc = self.scenario({"mod.txt": b"old\n", "au.txt": b"au content\n"}, {"mod.txt": b"new\n"})
        self.put(sc[0], "mod.txt", self.USER)
        self.assertTrue(self.settled(*sc))

    # ---- N1 second half: the next run's marker decision reads the hidden paths too ----
    def _marker(self, repo, target, op="fast-forward"):
        e2 = fresh_engine("con537_r4")
        r = e2.Runner(self.GIT, 30, e2.time.monotonic() + 600)
        rp = e2.Repo(repo, ".", 0, None)
        gd = os.path.join(repo, ".git")
        e2.write_marker(gd, op, target, "run", "run:1:1")
        return e2, r, rp, gd

    def test_inv_i39_next_run_keeps_a_marker_for_a_hidden_path_the_write_removed(self):
        for tag in ("h", "S"):
            sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"committed defaults\n"}, {"local.cfg": None},
                               before_fail=self.hide(tag, "local.cfg"))
            self.assertEqual(self.g(sc[0], "status", "--porcelain"), "")  # what the old next-run rule read: clean
            e2, r, rp, gd = self._marker(sc[0], sc[1])
            self.assertTrue(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd), tag)

    def test_inv_i39_next_run_clears_when_no_hidden_path_is_involved(self):
        sc = self.scenario({"mod.txt": b"old\n", "au.txt": b"au\n"}, {"mod.txt": b"new\n"}, before_fail=self.hide("h", "au.txt"))
        self.put(sc[0], "mod.txt", b"old\n")  # the user restored the file
        e2, r, rp, gd = self._marker(sc[0], sc[1])
        self.assertFalse(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))  # au.txt: the target leaves it alone

    def test_inv_i39_next_run_keeps_a_marker_for_a_hidden_path_holding_the_targets_content(self):
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, before_fail=self.hide("h", "mod.txt"))
        self.assertEqual(self.rd(os.path.join(sc[0], "mod.txt")), b"new\n")
        e2, r, rp, gd = self._marker(sc[0], sc[1])
        self.assertTrue(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))

    def test_inv_i39_next_run_without_a_hidden_path_or_for_a_stage_pin_is_not_kept(self):
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.put(sc[0], "mod.txt", b"old\n")
        e2, r, rp, gd = self._marker(sc[0], sc[1])
        self.assertFalse(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))
        self.assertFalse(e2.earlier_write_left_hidden(r, rp, "stage-pin", gd))

    def test_inv_i39_a_stage_pin_marker_has_no_hidden_path_of_its_own(self):
        sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"d\n"}, {"local.cfg": None}, before_fail=self.hide("S", "local.cfg"))
        e2, r, rp, gd = self._marker(sc[0], sc[1], "stage-pin")
        self.assertTrue(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))
        self.assertFalse(e2.earlier_write_left_hidden(r, rp, "stage-pin", gd))

    def test_inv_i39_unreadable_marker_target_is_conservative_for_a_hidden_path(self):
        sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"d\n"}, {"local.cfg": None}, before_fail=self.hide("S", "local.cfg"))
        e2, r, rp, gd = self._marker(sc[0], "not-a-sha")
        self.assertTrue(e2.earlier_write_left_hidden(r, rp, "unknown", gd))

    # ---- CON-537 v2, R5-G: a marker whose target field is readable but whose OBJECT is absent ----
    ABSENT_IDS = ("0" * 40, "ab" * 20)

    def test_r5g_absent_target_object_with_no_hidden_path_decides_nothing(self):
        # the round-5 engine answered True (blind, exit 6, every run); the base engine and the rule: nothing to decide
        for tgt in self.ABSENT_IDS:
            sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
            self.put(sc[0], "mod.txt", b"old\n")
            e2, r, rp, gd = self._marker(sc[0], tgt)
            self.assertFalse(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd), tgt)

    def test_r5g_absent_target_object_with_a_present_hidden_path_keeps_the_marker(self):
        for tgt in self.ABSENT_IDS:
            sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"d\n"}, {"local.cfg": None},
                               before_fail=self.hide("S", "local.cfg"))
            e2, r, rp, gd = self._marker(sc[0], tgt)
            self.assertTrue(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd), tgt)

    def test_r5g_absent_target_object_with_a_hidden_path_the_write_removed_keeps_the_marker(self):
        sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"d\n"}, {"local.cfg": None},
                           before_fail=self.hide("h", "local.cfg"))
        e2, r, rp, gd = self._marker(sc[0], "0" * 40)
        self.assertFalse(os.path.lexists(os.path.join(sc[0], "local.cfg")))
        self.assertTrue(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))

    def test_r5g_controls_head_as_target_and_empty_pre_hidden_clear(self):
        sc = self.scenario({"mod.txt": b"old\n", "au.txt": b"au\n"}, {"mod.txt": b"new\n"},
                           before_fail=self.hide("h", "au.txt"))
        self.put(sc[0], "mod.txt", b"old\n")
        head = self.g(sc[0], "rev-parse", "HEAD").strip()
        e2, r, rp, gd = self._marker(sc[0], head)
        self.assertFalse(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))

    def test_r5g_an_unanswered_object_probe_is_not_settled(self):
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.put(sc[0], "mod.txt", b"old\n")
        absent = "ab" * 20
        e2, r, rp, gd = self._marker(sc[0], absent)
        self.assertFalse(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))  # the probe answers: absent, no hidden path
        real = r.run

        def deaf(cwd, args, *a, **k):
            if args[:3] == ["rev-parse", "--verify", "-q"] and absent in args[3]:
                return real(cwd, ["version-that-does-not-exist-x"], *a, **k)
            return real(cwd, args, *a, **k)

        r.run = deaf
        self.assertTrue(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))

    def test_r5g_an_unanswered_probe_of_a_present_target_is_not_settled(self):
        # the compare would answer False for this clean tree; only the unanswered probe makes it True
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.put(sc[0], "mod.txt", b"old\n")
        head = self.g(sc[0], "rev-parse", "HEAD").strip()
        e2, r, rp, gd = self._marker(sc[0], head)
        real = r.run

        def deaf(cwd, args, *a, **k):
            if args[:3] == ["rev-parse", "--verify", "-q"] and head in args[3]:
                return real(cwd, ["version-that-does-not-exist-x"], *a, **k)
            return real(cwd, args, *a, **k)

        r.run = deaf
        self.assertTrue(e2.earlier_write_left_hidden(r, rp, "fast-forward", gd))

    # ---- N3: render inputs by effective value ----
    def test_rv3_RED_n3_autocrlf_false_does_not_blame_a_users_edit(self):
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"}, config=(("core.autocrlf", "false"),))
        self.put(sc[0], "mod.txt", self.USER)
        self.assertTrue(self.settled(*sc))

    def test_rv3_RED_n3_global_autocrlf_input_does_not_blame_a_users_edit(self):
        import tempfile

        fd, cfg = tempfile.mkstemp(prefix="gcfg.")
        os.write(fd, b"[core]\n\tautocrlf = input\n")
        os.close(fd)
        self.addCleanup(os.unlink, cfg)
        os.environ["GIT_CONFIG_GLOBAL"] = cfg  # restored by setUp's cleanup
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.put(sc[0], "mod.txt", self.USER)
        self.assertTrue(self.settled(*sc))

    def _render_inputs(self, *pairs):
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        for k, v in pairs:
            self.g(sc[0], "config", k, v)
        e2 = fresh_engine("con537_ri")
        r = e2.Runner(self.GIT, 30, e2.time.monotonic() + 600)
        return e2.render_inputs_configured(r, e2.Repo(sc[0], ".", 0, None))

    def test_inv_i40_render_inputs_by_effective_value(self):
        self.assertFalse(self._render_inputs())
        for v in ("false", "no", "off", "0", "FALSE", "input", "Input"):
            self.assertFalse(self._render_inputs(("core.autocrlf", v)), v)
        for v in ("true", "yes", "on", "1", "weird", ""):
            self.assertTrue(self._render_inputs(("core.autocrlf", v)), v)
        self.assertFalse(self._render_inputs(("core.eol", "lf")))
        for v in ("crlf", "native", "x"):
            self.assertTrue(self._render_inputs(("core.eol", v)), v)
        self.assertTrue(self._render_inputs(("core.attributesfile", "/nowhere")))
        self.assertTrue(self._render_inputs(("filter.lfs.smudge", "git-lfs smudge")))
        self.assertTrue(self._render_inputs(("filter.x.process", "prog")))
        self.assertFalse(self._render_inputs(("filter.x.clean", "cat")))  # a clean filter does not render
        self.assertFalse(self._render_inputs(("filter.x.required", "true")))

    def test_inv_i40_last_value_of_autocrlf_wins(self):
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.g(sc[0], "config", "--add", "core.autocrlf", "true")
        self.g(sc[0], "config", "--add", "core.autocrlf", "false")
        e2 = fresh_engine("con537_ri2")
        r = e2.Runner(self.GIT, 30, e2.time.monotonic() + 600)
        self.assertFalse(e2.render_inputs_configured(r, e2.Repo(sc[0], ".", 0, None)))
        self.g(sc[0], "config", "--add", "core.autocrlf", "true")
        self.assertTrue(e2.render_inputs_configured(r, e2.Repo(sc[0], ".", 0, None)))

    def test_inv_i40_suite_is_hermetic_against_the_hosts_global_config(self):
        import tempfile

        self.assertEqual(os.environ.get("GIT_CONFIG_NOSYSTEM"), "1")
        self.assertEqual(os.environ.get("GIT_CONFIG_GLOBAL"), os.devnull)
        sc = self.scenario({"mod.txt": b"old\n"}, {"mod.txt": b"new\n"})
        self.assertEqual(self.g(sc[0], "config", "--show-scope", "--get-regexp", "^core\\.autocrlf$", check=False), "")

    # ---- N2: the decoded-names class ----
    def _gitlink_rename(self, a, b):
        import shutil
        import subprocess
        import tempfile

        tmp = tempfile.mkdtemp(prefix="con537r4.")
        self.addCleanup(shutil.rmtree, tmp, True)
        repo = os.path.join(tmp, "r")
        os.mkdir(repo)
        self.g(repo, "init", "-q", "-b", "main")
        self.put(repo, "keep.txt", b"k\n")
        self.g(repo, "add", "-A")
        self.g(repo, "commit", "-qm", "c0")
        c0 = self.g(repo, "rev-parse", "HEAD").strip()
        self.g(repo, "update-index", "--add", "--cacheinfo", "160000,%s,%s" % (c0, os.fsdecode(a)))
        self.g(repo, "commit", "-qm", "base")
        self.g(repo, "rm", "-q", "--cached", os.fsdecode(a))
        self.g(repo, "update-index", "--add", "--cacheinfo", "160000,%s,%s" % (c0, os.fsdecode(b)))
        self.g(repo, "commit", "-qm", "target")
        tid = self.g(repo, "rev-parse", "HEAD").strip()
        self.g(repo, "reset", "-q", "--hard", "HEAD~1")
        os.makedirs(os.path.join(os.fsencode(repo), a), exist_ok=True)
        head = self.g(repo, "rev-parse", "HEAD").strip()
        idx0 = subprocess.run([self.GIT, "-C", repo, "ls-files", "-s", "-z"], stdout=subprocess.PIPE, check=True).stdout
        lock = os.path.join(repo, ".git", "refs", "heads", "main.lock")
        with open(lock, "x"):
            pass
        p = subprocess.run([self.GIT, "-C", repo, "-c", "core.hooksPath=/dev/null", "merge", "--ff-only", tid],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
        os.unlink(lock)
        self.assertNotEqual(p.returncode, 0)
        self.assertEqual(self.g(repo, "rev-parse", "HEAD").strip(), head)
        idx1 = subprocess.run([self.GIT, "-C", repo, "ls-files", "-s", "-z"], stdout=subprocess.PIPE, check=True).stdout
        self.assertNotEqual(idx1, idx0, "the failed write changed the index bytes")
        e2 = fresh_engine("con537_r4n2")
        r = e2.Runner(self.GIT, 30, e2.time.monotonic() + 600)
        return repo, tid, head, idx0, idx1, e2, r

    def _settled_pre(self, repo, tid, head, idx0, e2, r):
        pre = e2.RawText(idx0.decode("utf-8", "replace"))
        pre.raw = idx0
        rp = e2.Repo(repo, ".", 0, None)
        rp.rec["head_before"] = head
        return e2.write_settled(r, rp, "fast-forward", tid, e2.GitResult(True, 128, "", "", None), pre)

    def test_rv3_RED_n2_index_changed_only_in_undecodable_bytes_is_not_settled(self):
        repo, tid, head, idx0, idx1, e2, r = self._gitlink_rename(b"sub\xe9", b"sub\xe8")
        self.assertEqual(idx1.decode("utf-8", "replace"), idx0.decode("utf-8", "replace"), "same decoded text")
        self.assertFalse(self._settled_pre(repo, tid, head, idx0, e2, r))

    def test_rv3_ctl_n2_ascii_gitlink_rename_is_not_settled(self):
        repo, tid, head, idx0, idx1, e2, r = self._gitlink_rename(b"suba", b"subb")
        self.assertFalse(self._settled_pre(repo, tid, head, idx0, e2, r))

    def test_inv_i41_a_plain_text_pre_index_with_a_replacement_character_is_not_settled(self):
        repo, tid, head, idx0, idx1, e2, r = self._gitlink_rename(b"suba", b"subb")
        self.assertFalse(e2.write_settled(r, e2.Repo(repo, ".", 0, None), "fast-forward", tid,
                                          e2.GitResult(True, 128, "", "", None), idx0.decode("utf-8", "replace") + "\ufffd"))

    def test_inv_i41_two_equal_plain_text_index_listings_with_a_replacement_character_are_not_settled(self):
        # plain text (no exact bytes) on BOTH sides, equal: equal lossy text proves nothing about the bytes
        repo, tid, head, idx0, idx1, e2, r = self._gitlink_rename(b"suba", b"subb")
        plain = "160000 %s 0\tsub\ufffd\0" % ("1" * 40)

        class Fake(e2.Runner):
            def run(self, cwd, args, **kw):
                if args[:3] == ["ls-files", "-s", "-z"]:
                    return e2.GitResult(True, 0, plain, "", None)
                return e2.Runner.run(self, cwd, args, **kw)

        r2 = Fake(self.GIT, 30, e2.time.monotonic() + 600)
        rp = e2.Repo(repo, ".", 0, None)
        rp.rec["head_before"] = head
        self.assertFalse(e2.write_settled(r2, rp, "fast-forward", tid, e2.GitResult(True, 128, "", "", None), plain))

    def test_inv_i41_two_gitlinks_whose_names_decode_alike_are_unresolved_not_merged(self):
        import subprocess

        sc = self.scenario({"keep.txt": b"k\n"}, {"keep.txt": b"k2\n"})
        c0 = self.g(sc[0], "rev-parse", "HEAD").strip()
        for n in (b"sub\xe9", b"sub\xe8"):
            self.g(sc[0], "update-index", "--add", "--cacheinfo", "160000,%s,%s" % (c0, os.fsdecode(n)))
        e2 = fresh_engine("con537_r4c")
        r = e2.Runner(self.GIT, 30, e2.time.monotonic() + 600)
        self.assertIsNone(e2.index_gitlinks(r, sc[0]))  # two names, one decoded key: no answer, never one entry
        subprocess.run([self.GIT, "-C", sc[0], "update-index", "--force-remove", os.fsdecode(b"sub\xe9"), os.fsdecode(b"sub\xe8")], check=True)
        self.assertEqual(e2.index_gitlinks(r, sc[0]), {})

    def test_inv_i41_head_and_target_gitlink_reads_refuse_colliding_names(self):
        sc = self.scenario({"keep.txt": b"k\n"}, {"keep.txt": b"k2\n"})
        c0 = self.g(sc[0], "rev-parse", "HEAD").strip()
        for n in (b"sub\xe9", b"sub\xe8"):
            self.g(sc[0], "update-index", "--add", "--cacheinfo", "160000,%s,%s" % (c0, os.fsdecode(n)))
        self.g(sc[0], "commit", "-qm", "two gitlinks")
        e2 = fresh_engine("con537_r4d")
        r = e2.Runner(self.GIT, 30, e2.time.monotonic() + 600)
        self.assertIsNone(e2.head_gitlinks(r, sc[0]))
        self.assertIsNone(e2.tree_gitlinks(r, sc[0], self.g(sc[0], "rev-parse", "HEAD").strip()))

    def test_inv_i41_stage_pin_with_a_lossy_path_is_not_settled(self):
        sc = self.scenario({"keep.txt": b"k\n"}, {"keep.txt": b"k2\n"})
        e2 = fresh_engine("con537_r4e")
        r = e2.Runner(self.GIT, 30, e2.time.monotonic() + 600)
        parent = e2.Repo(sc[0], ".", 0, None)
        child = e2.Repo(os.path.join(sc[0], "c"), "c", 1, parent)
        child.rec["path_in_parent"] = "sub\ufffd"
        child.rec["recorded_gitlink"] = None
        self.assertFalse(e2.write_settled(r, child, "stage-pin", "x", e2.GitResult(True, 128, "", "", None), None))

    # ---- N1 second half, through the real engine: the marker of an earlier write, the run's own decision ----
    def _engine_run(self, mode, repo, home):
        import subprocess
        import tempfile

        out = tempfile.mkdtemp(prefix="con537o.")
        self.addCleanup(__import__("shutil").rmtree, out, True)
        p = subprocess.run(
            ["env", "HOME=" + home, "python3", "-I", E.__file__, mode, "--no-fetch", "--jobs", "1", "--root", repo,
             "--out", os.path.join(out, "r"), "--run-id", "t"],
            # host-limit: test-fixture per-command wall-clock cap of 300 s on this one fixture invocation so a hang fails the test, not the suite
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=300,
        )
        with open(os.path.join(out, "r", "sync_report.json"), encoding="utf-8") as f:
            return p.returncode, json.load(f)["repos"][0]

    def _earlier_marker_repo(self, hide):
        import tempfile

        home = tempfile.mkdtemp(prefix="con537h.")
        self.addCleanup(__import__("shutil").rmtree, home, True)
        sc = self.scenario({"keep.txt": b"k\n", "local.cfg": b"committed defaults\n"}, {"local.cfg": None},
                           before_fail=self.hide(hide, "local.cfg") if hide else None)
        e2 = fresh_engine("con537_r4m")
        e2.write_marker(os.path.join(sc[0], ".git"), "fast-forward", sc[1], "run", "run:1:1")
        return sc, home

    def test_inv_i39_the_engine_keeps_the_marker_of_a_write_that_removed_a_hidden_path(self):
        for mode in ("--apply", "--dry-run"):
            for hide in ("S", "h"):
                sc, home = self._earlier_marker_repo(hide)
                self.assertEqual(self.g(sc[0], "status", "--porcelain"), "")
                rc, rec = self._engine_run(mode, sc[0], home)
                self.assertIn("write-marker-kept:hidden-paths-of-fast-forward", rec.get("notes", []), (mode, hide))
                self.assertTrue(os.path.exists(os.path.join(sc[0], ".git", E.WRITE_MARKER)), (mode, hide))
                self.assertIn("write-interrupted-earlier:fast-forward", json.dumps(rec), (mode, hide))

    def test_inv_i39_the_engine_clears_the_marker_when_the_target_removed_nothing_hidden(self):
        sc, home = self._earlier_marker_repo(None)  # no hidden path: the old rule (status clean) stands
        os.makedirs(os.path.join(sc[0], "x"), exist_ok=True)
        self.put(sc[0], "local.cfg", b"committed defaults\n")  # the user has the file again; status clean
        rc, rec = self._engine_run("--apply", sc[0], home)
        self.assertIn("write-marker-cleared:fast-forward-left-nothing", rec.get("notes", []))
        self.assertFalse(os.path.exists(os.path.join(sc[0], ".git", E.WRITE_MARKER)))

    def _failing_ff_engine_run(self, hide, remove_before, fail_hidden_read=False):
        """The real engine (--apply --no-fetch) on a clone one commit behind whose target removes local.cfg; git's
        merge is run by a PATH wrapper under a 16 KiB file-size limit, so the index write fails after the work tree
        was rewritten (the failed-write shape of this fix). Returns (report record, marker present afterwards)."""
        import subprocess
        import tempfile

        base = tempfile.mkdtemp(prefix="con537e.")
        self.addCleanup(__import__("shutil").rmtree, base, True)
        home = os.path.join(base, "home")
        os.mkdir(home)
        os.mkdir(os.path.join(base, "bin"))
        wrapper = os.path.join(base, "bin", "git")
        with open(wrapper, "w") as f:
            f.write("#!/usr/bin/env bash\n" + ('case " $* " in *" ls-files -v "*) echo fatal >&2; exit 77;; esac\n' if fail_hidden_read else "") + "for a in \"$@\"; do\n  if [ \"$a\" = merge ]; then\n    ( trap '' XFSZ; ulimit -f 16; exec %s \"$@\" ); exit $?\n  fi\ndone\nexec %s \"$@\"\n" % (self.GIT, self.GIT))
        os.chmod(wrapper, 0o755)
        up, seed, work = (os.path.join(base, n) for n in ("U.git", "seed", "W"))
        self.g(base, "init", "-q", "--bare", "-b", "main", up)
        subprocess.run([self.GIT, "clone", "-q", up, seed], check=True, stderr=subprocess.DEVNULL)
        # host-limit: test-fixture 400 generated fixture entries, enough to exceed the tested batch or truncation threshold
        for i in range(400):
            self.put(seed, "pad_%03d.txt" % i, b"pad %d\n" % i)
        self.put(seed, "keep.txt", b"k\n")
        self.put(seed, "local.cfg", b"committed defaults\n")
        self.g(seed, "add", "-A")
        self.g(seed, "commit", "-qm", "base")
        self.g(seed, "push", "-q", "origin", "main")
        self.g(seed, "rm", "-q", "local.cfg")
        self.g(seed, "commit", "-qm", "target")
        self.g(seed, "push", "-q", "origin", "main")
        subprocess.run([self.GIT, "clone", "-q", up, work], check=True, stderr=subprocess.DEVNULL)
        self.g(work, "reset", "-q", "--hard", "HEAD~1")
        if hide:
            self.hide(hide, "local.cfg")(work)
        if remove_before:
            os.unlink(os.path.join(work, "local.cfg"))
        out = os.path.join(base, "out")
        subprocess.run(
            ["env", "HOME=" + home, "PATH=" + os.path.join(base, "bin") + ":" + os.environ["PATH"], "python3", "-I",
             E.__file__, "--apply", "--no-fetch", "--jobs", "1", "--timeout", "30", "--root", work, "--out", out, "--run-id", "t"],
            # host-limit: test-fixture per-command wall-clock cap of 300 s on this one fixture invocation so a hang fails the test, not the suite
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=300,
        )
        with open(os.path.join(out, "sync_report.json"), encoding="utf-8") as f:
            rec = json.load(f)["repos"][0]
        self._last_work = work
        return rec, os.path.exists(os.path.join(work, ".git", E.WRITE_MARKER))

    def test_inv_i37_a_hidden_presence_read_that_does_not_answer_refuses_the_write(self):
        # round 4 (fault run): the read right before the write gave no answer, so nothing is known: no write at all
        rec, marker = self._failing_ff_engine_run("S", remove_before=False, fail_hidden_read=True)
        work = self._last_work
        self.assertTrue(os.path.exists(os.path.join(work, "local.cfg")))
        self.assertNotEqual(self.g(work, "rev-parse", "HEAD").strip(), self.g(work, "rev-parse", "origin/main").strip())
        self.assertFalse(marker)
        self.assertIn("unresolved:hidden-before-write", json.dumps(rec))

    def test_inv_i37_the_engine_blames_a_hidden_file_its_failed_write_removed(self):
        for hide in ("S", "h"):
            rec, marker = self._failing_ff_engine_run(hide, remove_before=False)
            whys = [a.get("why") for a in rec.get("actions", [])]
            self.assertIn("write-left-changes:fast-forward", whys, (hide, whys))
            self.assertTrue(marker, hide)

    def test_inv_i37_the_engine_settles_a_hidden_path_that_was_absent_before_its_failed_write(self):
        rec, marker = self._failing_ff_engine_run("S", remove_before=True)  # a sparse-checkout path: never there
        whys = [a.get("why") for a in rec.get("actions", [])]
        self.assertNotIn("write-left-changes:fast-forward", whys, whys)
        self.assertFalse(marker)


class Con537Round5Matrix(unittest.TestCase):
    """CON-537 round 5: the state x operation x immediate/next-run matrix of the ONE hidden-path predicate. Every cell is
    run end to end with real git in a throwaway repository: a real failed write (``git merge --ff-only`` for a
    fast-forward, ``git checkout --detach`` for follow-pin and advance-pin; EFBIG via RLIMIT_FSIZE with SIGXFSZ ignored,
    or a held index.lock), then (1) the immediate decision (write_settled, with the hidden paths read before the write
    and passed through the marker's own encoding) and (2) the NEXT run's decision, made on a marker written for that
    write (the run()'s order: git status shows changes -> kept; else earlier_marker_verdict). The property every cell
    must hold: with a clean status the next run keeps the marker exactly when the immediate decision said not settled.
    The reviewer's round-4 scenarios (harness/probe4.py) and mutants RV4A..RV4AD are adopted here; the expected verdict of
    every cell is derived by hand from the invariants in hidden_path_verdict, not from the engine's answer; the verdict table itself is
    tested, with mechanically derived mutants, by Con537V2Verdict (an oracle that does not read the table)."""

    GIT = __import__("shutil").which("git")
    AU, SW = "--assume-unchanged", "--skip-worktree"
    USER = b"a user edit made in the window\n"
    OPS = (("fast-forward", "merge"), ("follow-pin", "checkout"), ("advance-pin", "checkout"))

    def setUp(self):
        saved = dict((k, os.environ.get(k)) for k in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_NOSYSTEM"))
        os.environ["GIT_CONFIG_GLOBAL"] = os.devnull
        os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
        self.addCleanup(RealGitMixin._restore_env, saved)

    # -- helpers (bytes end to end: a name need not be UTF-8) --
    def g(self, repo, *a, check=True):
        import subprocess

        p = subprocess.run([self.GIT, "-C", repo, "-c", "user.email=t@e", "-c", "user.name=t", "-c", "commit.gpgsign=false", *a],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=check)
        return p.stdout

    @staticmethod
    def full(repo, rel):
        return os.path.join(os.fsencode(repo), rel if isinstance(rel, bytes) else os.fsencode(rel))

    def put(self, repo, rel, spec):
        import shutil

        f = self.full(repo, rel)
        if os.path.lexists(f):
            if os.path.isdir(f) and not os.path.islink(f):
                shutil.rmtree(f)
            else:
                os.unlink(f)
        if spec is None:
            return
        os.makedirs(os.path.dirname(f), exist_ok=True)
        if isinstance(spec, tuple) and spec[0] == "l":
            os.symlink(spec[1], f)
            return
        with open(f, "wb") as fh:
            fh.write(spec[1] if isinstance(spec, tuple) else spec)
        os.chmod(f, 0o755 if isinstance(spec, tuple) and spec[0] == "x" else 0o644)

    def hide(self, repo, *flag_paths):
        for flag, rel in flag_paths:
            self.g(repo, "update-index", flag, "--", os.fsdecode(rel))

    def build(self, base, tgt, force=()):
        import tempfile

        tmp = tempfile.mkdtemp(prefix="con537m.")
        self.addCleanup(__import__("shutil").rmtree, tmp, True)
        repo = os.path.join(tmp, "r")
        os.mkdir(repo)
        self.g(repo, "init", "-q", "-b", "main")
        # host-limit: test-fixture 400 generated fixture entries, enough to exceed the tested batch or truncation threshold
        for i in range(400):
            self.put(repo, "pad_%03d.txt" % i, b"pad %d\n" % i)
        for rel, spec in base.items():
            self.put(repo, rel, spec)
        self.g(repo, "add", "-A")
        for rel in force:
            if os.path.lexists(self.full(repo, rel)):
                self.g(repo, "add", "-f", "--", os.fsdecode(rel))
        self.g(repo, "commit", "-qm", "base")
        for rel, spec in tgt.items():
            self.put(repo, rel, spec)
        self.g(repo, "add", "-A")
        for rel in force:
            if os.path.lexists(self.full(repo, rel)):
                self.g(repo, "add", "-f", "--", os.fsdecode(rel))
        self.g(repo, "commit", "-qm", "target")
        tid = self.g(repo, "rev-parse", "HEAD").decode().strip()
        self.g(repo, "reset", "-q", "--hard", "HEAD~1")
        return repo, tid

    def fail_write(self, repo, tid, how, fsize=8192, indexlock=False):
        import resource
        import signal
        import subprocess

        def lim():
            if fsize:
                signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
                resource.setrlimit(resource.RLIMIT_FSIZE, (fsize, fsize))

        ilock = os.path.join(repo, ".git", "index.lock")
        if indexlock:
            with open(ilock, "x"):
                pass
        args = ["merge", "--ff-only", tid] if how == "merge" else ["checkout", "--detach", tid]
        p = subprocess.run([self.GIT, "-C", repo, "-c", "core.hooksPath=/dev/null", *args], stdout=subprocess.PIPE,
                           stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, preexec_fn=lim)
        if indexlock:
            os.unlink(ilock)
        return p.returncode

    def run_cell(self, cell, op, how, marker_target="sha", marker_pre="recorded"):
        """Returns (immediate settled, next run keeps the marker, status dirty). Asserts the failed-write shape: git
        failed, HEAD and the index are as before."""
        base, tgt = cell["base"], cell["tgt"]
        repo, tid = self.build(base, tgt, force=cell.get("force", ()))
        if cell.get("before"):
            cell["before"](self, repo)
        self.hide(repo, *cell.get("hide", ()))
        e = fresh_engine("con537_r5_matrix")
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        head = self.g(repo, "rev-parse", "HEAD").decode().strip()
        pre_idx = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,))
        self.assertTrue(pre_idx.answered)
        pre = e.hidden_present_before(r, rp)
        enc = e.encode_pre_hidden(pre)
        pre_dec = e.decode_pre_hidden(enc)
        rc = self.fail_write(repo, tid, how, **cell.get("fk", {}))
        self.assertNotEqual(rc, 0, (cell["name"], op, "the write must fail"))
        if cell.get("after"):
            cell["after"](self, repo)
        self.assertEqual(self.g(repo, "rev-parse", "HEAD").decode().strip(), head, (cell["name"], op, "HEAD moved"))
        self.assertEqual(self.g(repo, "ls-files", "-s", "-z"), pre_idx.out.raw, (cell["name"], op, "index changed"))
        rp.rec["head_before"] = head
        settled = e.write_settled(r, rp, op, tid, e.GitResult(True, rc, "", "", None), pre_idx.out, pre_dec)
        gd = os.path.join(repo, ".git")
        tgt_id = tid if marker_target == "sha" else "not-a-sha"
        e.write_marker(gd, op, tgt_id, "probe", "probe:1:1", enc if marker_pre == "recorded" else None)
        r2 = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp2 = e.Repo(repo, ".", 0, None)
        stn = r2.run(repo, e.STATUS_ARGS, ok=(0,))
        dirty = (not stn.answered) or bool(stn.out.strip())
        rp2.rec["dirty"] = dirty
        rp2.rec["in_progress"] = e.in_progress(gd, gd, "main")
        verdict = e.earlier_marker_verdict(r2, rp2, op, gd)
        return settled, verdict != "nothing", dirty, verdict

    # -- the cells: (state x what the target does x what happens after) --
    @classmethod
    def cells(cls):
        AU, SW = cls.AU, cls.SW
        U = cls.USER
        K = {"keep.txt": b"k\n"}

        def mk(name, base, tgt, imm, hide=(), **kw):
            c = dict(name=name, base={**K, **base}, tgt=tgt, hide=hide, imm=imm)
            c.update(kw)
            return c

        def sparse(self, repo):
            self.g(repo, "update-index", SW, "--", "sparse/x.txt")
            os.unlink(self.full(repo, "sparse/x.txt"))

        def local_edit_hidden(self, repo):
            self.put(repo, "tool.sh", b"echo MY LOCAL EDIT\n")

        cells = [
            # removed by the write
            mk("removed_sw", {"local.cfg": b"defaults\n"}, {"local.cfg": None}, False, [(SW, "local.cfg")]),
            mk("removed_au", {"local.cfg": b"defaults\n"}, {"local.cfg": None}, False, [(AU, "local.cfg")]),
            mk("removed_subdir_sw", {"conf/local.cfg": b"defaults\n"}, {"conf/local.cfg": None}, False, [(SW, "conf/local.cfg")]),
            mk("removed_symlink_sw", {"lnk": ("l", b"keep.txt")}, {"lnk": None}, False, [(SW, "lnk")]),
            mk("removed_nonutf8_name_sw", {b"caf\xe9.cfg": b"defaults\n"}, {b"caf\xe9.cfg": None}, False, [(SW, b"caf\xe9.cfg")]),
            mk("removed_dir_to_file_sw", {"d/f": b"inner\n"}, {"d/f": None, "d": b"now a file\n"}, False, [(SW, "d/f")]),
            # changed by the target: whole, partial, rendered, edited after
            mk("full_target_sw", {"conf.txt": b"old\n"}, {"conf.txt": b"new content\n"}, False, [(SW, "conf.txt")]),
            mk("full_target_au", {"conf.txt": b"old\n"}, {"conf.txt": b"new content\n"}, False, [(AU, "conf.txt")]),
            mk("partial_sw", {"big.dat": b"old\n"}, {"big.dat": b"B" * 20000 + b"\n"}, False, [(SW, "big.dat")]),
            mk("partial_au", {"big.dat": b"old\n"}, {"big.dat": b"B" * 20000 + b"\n"}, False, [(AU, "big.dat")]),
            mk("partial_subdir_sw", {"data/big.dat": b"old\n"}, {"data/big.dat": b"B" * 20000 + b"\n"}, False, [(SW, "data/big.dat")]),
            mk("rendered_crlf_au", {".gitattributes": b"*.txt text eol=crlf\n", "mod.txt": b"old\n"},
               {"mod.txt": b"new line one\nnew line two\n"}, False, [(AU, "mod.txt")]),
            mk("user_edit_over_target_sw", {"conf.txt": b"old\n"}, {"conf.txt": b"new content\n"}, True, [(SW, "conf.txt")],
               after=lambda self, r: self.put(r, "conf.txt", cls.USER)),
            mk("unreadable_after_sw", {"s.cfg": b"old\n"}, {"s.cfg": b"new from target\n"}, False, [(SW, "s.cfg")],
               after=lambda self, r: os.chmod(self.full(r, "s.cfg"), 0)),
            mk("nonutf8_name_full_target_sw", {b"d\xe9.cfg": b"old\n"}, {b"d\xe9.cfg": b"new content\n"}, False, [(SW, b"d\xe9.cfg")]),
            # mode and type
            mk("mode_only_sw", {"tool.sh": b"echo hi\n"}, {"tool.sh": ("x", b"echo hi\n")}, False, [(SW, "tool.sh")]),
            mk("mode_only_au", {"tool.sh": b"echo hi\n"}, {"tool.sh": ("x", b"echo hi\n")}, False, [(AU, "tool.sh")]),
            mk("mode_only_plain", {"tool.sh": b"echo hi\n"}, {"tool.sh": ("x", b"echo hi\n")}, False),
            mk("mode_only_au_local_edit", {"tool.sh": b"echo hi\n"}, {"tool.sh": ("x", b"echo hi\n")}, True, [(AU, "tool.sh")],  # the write never reached it (model: w is the index class, left alone)
               before=local_edit_hidden),
            mk("typechange_au", {"conf": b"elsewhere"}, {"conf": ("l", b"elsewhere")}, False, [(AU, "conf")]),
            mk("typechange_sw", {"conf": b"elsewhere"}, {"conf": ("l", b"elsewhere")}, False, [(SW, "conf")]),
            # not the write's
            mk("untouched_au_plus_user_edit", {"README": b"old\n", "big.cfg": b"same\n"}, {"README": b"new\n"}, True, [(AU, "big.cfg")],
               after=lambda self, r: self.put(r, "README", cls.USER)),
            mk("untouched_nonutf8_plus_user_edit", {"README": b"old\n", b"b\xe9g.cfg": b"same\n"}, {"README": b"new\n"}, True,
               [(AU, b"b\xe9g.cfg")], after=lambda self, r: self.put(r, "README", cls.USER)),
            mk("two_hidden_one_edited_one_removed", {"a.txt": b"a0\n", "b.txt": b"b0\n"}, {"a.txt": b"a1\n", "b.txt": None}, False,
               [(SW, "a.txt"), (SW, "b.txt")], after=lambda self, r: self.put(r, "a.txt", cls.USER)),
            mk("sparse_absent_changed_sw", {"sparse/x.txt": b"x\n"}, {"sparse/x.txt": b"y\n"}, True, (), before=sparse,
               fk={"fsize": 0, "indexlock": True}),
            mk("sparse_absent_removed_sw", {"sparse/x.txt": b"x\n"}, {"sparse/x.txt": None}, True, (), before=sparse,
               fk={"fsize": 0, "indexlock": True}),
            mk("user_edit_plain", {"README": b"old\n"}, {"README": b"new\n"}, True, (),
               after=lambda self, r: self.put(r, "README", cls.USER)),
            mk("mode_only_x_to_f_sw", {"tool.sh": ("x", b"echo hi\n")}, {"tool.sh": b"echo hi\n"}, False, [(SW, "tool.sh")]),
            mk("mode_preset_to_target_class_sw", {"tool.sh": b"echo hi\n"}, {"tool.sh": ("x", b"echo hi\n")}, True, [(SW, "tool.sh")],
               before=lambda self, r: os.chmod(self.full(r, "tool.sh"), 0o755)),
            mk("mode_only_replaced_by_dir_sw", {"tool.sh": b"echo hi\n"}, {"tool.sh": ("x", b"echo hi\n")}, False, [(SW, "tool.sh")],
               after=lambda self, r: (os.unlink(self.full(r, "tool.sh")), os.mkdir(self.full(r, "tool.sh")))[0]),
            mk("removed_user_edit_sw", {"local.cfg": b"defaults\n"}, {"local.cfg": None}, True, [(SW, "local.cfg")],
               before=lambda self, r: self.put(r, "local.cfg", b"my local settings\n")),
            mk("unreadable_hidden_sw", {"conf.txt": b"old\n"}, {"conf.txt": b"new content\n"}, False, [(SW, "conf.txt")],
               after=lambda self, r: os.chmod(self.full(r, "conf.txt"), 0)),
            mk("plain_unicode_name_target_content", {"\u65e5\u672c.txt": b"old\n"}, {"\u65e5\u672c.txt": b"new content\n"}, False, ()),
            mk("plain_nonutf8_target_content", {b"d\xe9.txt": b"old\n"}, {b"d\xe9.txt": b"new content\n"}, False, ()),
            mk("nothing_hidden_nothing_written", {"a.txt": b"a\n"}, {"a.txt": b"b\n"}, True, (), fk={"fsize": 0, "indexlock": True}),
            # an ignored path the target adds (not hidden: it is not in the index)
            mk("ignored_add", {".gitignore": b"gen/\n"}, {"gen/out.txt": b"generated by target\n"}, False, (),
               force=("gen/out.txt",)),
            mk("ignored_add_user_content", {".gitignore": b"gen/\n"}, {"gen/out.txt": b"generated by target\n"}, True, (),
               force=("gen/out.txt",), fk={"fsize": 0, "indexlock": True},
               before=lambda self, r: (os.makedirs(self.full(r, "gen"), exist_ok=True), self.put(r, "gen/out.txt", b"MINE\n"))[0]),
            # CON-537 v2 (R5-A, R5-E): the write changed the TYPE of a hidden path and then failed (git unlinks the file, makes
            # the directory, the first create fails): HEAD and the index are as before, the status shows nothing, the path
            # is an empty directory. Reproduced as the end state (the failed write is the held index.lock, the after-hook
            # makes the state git leaves); the strace-injected version of the same state was measured by the round-5 reviewer, ev/probe5_file_to_dir.txt).
            mk("v2_file_to_empty_dir_sw", {"a": b"x\n"}, {"a": None, "a/x": b"y\n"}, False, [(SW, "a")],
               fk={"fsize": 0, "indexlock": True}, after=cls._file_to_dir("a")),
            mk("v2_file_to_empty_dir_au", {"a": b"x\n"}, {"a": None, "a/x": b"y\n"}, False, [(AU, "a")],
               fk={"fsize": 0, "indexlock": True}, after=cls._file_to_dir("a")),
            mk("v2_symlink_to_empty_dir_sw", {"lnk": ("l", b"keep.txt")}, {"lnk": None, "lnk/x": b"y\n"}, False, [(SW, "lnk")],
               fk={"fsize": 0, "indexlock": True}, after=cls._file_to_dir("lnk")),
            mk("v2_nonascii_subdir_file_to_empty_dir_sw", {"sub/\u00e7a\u00f1": b"x\n"},
               {"sub/\u00e7a\u00f1": None, "sub/\u00e7a\u00f1/x": b"y\n"}, False, [(SW, "sub/\u00e7a\u00f1")],
               fk={"fsize": 0, "indexlock": True}, after=cls._file_to_dir("sub/\u00e7a\u00f1")),
            mk("v2_nonutf8_name_file_to_empty_dir_au", {b"d\xe9": b"x\n"}, {b"d\xe9": None, b"d\xe9/x": b"y\n"}, False, [(AU, b"d\xe9")],
               fk={"fsize": 0, "indexlock": True}, after=cls._file_to_dir(b"d\xe9")),
            # golden-FALSE (the write never reached the hidden path: same class as before, the target removes it): settled
            mk("v2_removed_hidden_untouched_sw", {"local.cfg": b"defaults\n"}, {"local.cfg": None}, True, [(SW, "local.cfg")],
               fk={"fsize": 0, "indexlock": True}),
            mk("v2_removed_hidden_symlink_untouched_au", {"lnk": ("l", b"keep.txt")}, {"lnk": None}, True, [(AU, "lnk")],
               fk={"fsize": 0, "indexlock": True}),
            # a path that cannot be looked at is the write's, whether the target removes it or not (R5-E: one rule)
            mk("v2_unreadable_hidden_removed_sw", {"sub/x": b"x\n"}, {"sub/x": None}, False, [(SW, "sub/x")],
               fk={"fsize": 0, "indexlock": True}, before=cls._unreadable_dir("sub")),
        ]
        return cells

    @staticmethod
    def _file_to_dir(rel):
        def f(self, repo):
            self.put(repo, rel, None)
            os.makedirs(self.full(repo, rel))

        return f

    @staticmethod
    def _unreadable_dir(rel):
        def f(self, repo):
            d = self.full(repo, rel)
            os.chmod(d, 0)
            self.addCleanup(os.chmod, d, 0o755)

        return f

    def test_matrix_every_cell_immediate_and_next_run_agree(self):
        failures = []
        n = 0
        for cell in self.cells():
            for op, how in self.OPS:
                n += 1
                imm, keep, dirty, verdict = self.run_cell(cell, op, how)
                want = cell.get("imm_" + how, cell["imm"])
                if imm != want:
                    failures.append("%s/%s immediate settled=%s want %s" % (cell["name"], op, imm, want))
                if not dirty and keep != (not imm):
                    failures.append("%s/%s next run keep=%s but immediate settled=%s (%s)" % (cell["name"], op, keep, imm, verdict))
        self.assertEqual(failures, [], "\n".join(failures))
        self.assertEqual(n, 3 * len(self.cells()))  # every cell x fast-forward, follow-pin, advance-pin

    def test_matrix_unreadable_marker_target_keeps_a_present_hidden_path(self):  # R4-E
        for name in ("full_target_sw", "partial_au", "mode_only_sw", "removed_sw"):
            cell = [c for c in self.cells() if c["name"] == name][0]
            _, keep, dirty, verdict = self.run_cell(cell, "fast-forward", "merge", marker_target="bad")
            self.assertTrue(keep, (name, verdict))

    def test_matrix_unreadable_marker_target_a_hidden_path_gone_but_never_there_is_left(self):
        cell = [c for c in self.cells() if c["name"] == "sparse_absent_removed_sw"][0]
        _, keep, dirty, verdict = self.run_cell(cell, "fast-forward", "merge", marker_target="bad")
        self.assertFalse(keep, verdict)
        _, keep, dirty, verdict = self.run_cell(cell, "fast-forward", "merge", marker_target="bad", marker_pre=None)
        self.assertTrue(keep, verdict)  # the state before the write is unknown: fail closed

    def test_matrix_unreadable_marker_target_with_no_hidden_path_decides_nothing(self):  # stated limit, not a claim
        cell = [c for c in self.cells() if c["name"] == "nothing_hidden_nothing_written"][0]
        settled, keep, dirty, verdict = self.run_cell(cell, "fast-forward", "merge", marker_target="bad")
        self.assertEqual((settled, keep, dirty, verdict), (True, False, False, "nothing"))

    def test_matrix_old_marker_without_pre_hidden_counts_a_gone_hidden_path_as_the_writes(self):
        cell = [c for c in self.cells() if c["name"] == "sparse_absent_removed_sw"][0]
        _, keep, dirty, verdict = self.run_cell(cell, "fast-forward", "merge", marker_pre=None)
        self.assertTrue(keep, verdict)

    def test_matrix_pre_hidden_marker_round_trip(self):
        e = fresh_engine("con537_r5_rt")
        pre = {b"a.txt": "f", b"caf\xe9": "x", b"d/l": "l"}
        enc = e.encode_pre_hidden(pre)
        self.assertEqual(e.decode_pre_hidden(json.loads(json.dumps(enc))), pre)
        self.assertEqual(e.decode_pre_hidden(e.encode_pre_hidden({})), {})
        self.assertIsNone(e.encode_pre_hidden(None))
        self.assertIsNone(e.decode_pre_hidden(None))
        self.assertIsNone(e.decode_pre_hidden([["zz", "f"]]))  # not hex
        self.assertIsNone(e.decode_pre_hidden([["61", "q"]]))  # not a class
        self.assertIsNone(e.decode_pre_hidden([["61"]]))
        # host-limit: test-fixture 20000 generated fixture entries, enough to exceed the tested batch or truncation threshold
        big = dict((("p%06d" % i).encode(), "f") for i in range(20000))
        self.assertIsNone(e.encode_pre_hidden(big), "a list over the marker cap is unknown, for both decisions")

    def test_matrix_marker_carries_pre_hidden_and_a_too_large_marker_target_still_reads(self):
        import tempfile

        e = fresh_engine("con537_r5_marker")
        d = tempfile.mkdtemp(prefix="con537m.")
        self.addCleanup(__import__("shutil").rmtree, d, True)
        # host-limit: test-fixture 3000 generated fixture entries, enough to exceed the tested batch or truncation threshold
        pre = e.encode_pre_hidden(dict((("p%05d" % i).encode(), "f") for i in range(3000)))
        self.assertIsNotNone(pre)
        e.write_marker(d, "fast-forward", "a" * 40, "r", "r:1:1", pre)
        self.assertEqual(e.marker_target(d), "a" * 40)
        self.assertEqual(e.marker_pre_hidden(d), e.decode_pre_hidden(pre))
        self.assertEqual(e.marker_write_id(d), "r:1:1")

    def test_matrix_the_two_decisions_call_one_predicate(self):
        import inspect

        e = fresh_engine("con537_r5_one")
        self.assertIn("work_tree_left_target_content(", inspect.getsource(e.earlier_write_left_hidden))
        self.assertIn("work_tree_left_target_content(", inspect.getsource(e.write_settled))
        self.assertNotIn("hidden_path_verdict(", inspect.getsource(e.earlier_write_left_hidden))

    def test_matrix_s40_a_lossy_pre_index_listing_is_not_settled_by_write_settled_itself(self):
        # R4-F / S40, function level (the reviewer's probe_s40): a pre-write index listing given as PLAIN text that holds a
        # genuine U+FFFD (a name with the bytes EF BF BD) is never compared as bytes; whatever else is true, it is not
        # settled. (The work-tree predicate never sees pre_index, so only write_settled's own check can refuse it.)
        e = fresh_engine("con537_r5_s40")
        repo, tid = self.build({"README": b"old\n", "x\ufffd.txt": b"genuine U+FFFD in the name\n"}, {"README": b"new\n"})
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        rp.rec["head_before"] = self.g(repo, "rev-parse", "HEAD").decode().strip()
        pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,))
        plain = str(pre.out)
        self.assertIn("\ufffd", plain)
        self.assertEqual(plain.encode("utf-8"), pre.out.raw, "the plain text spells the same bytes: only the lossy flag differs")
        rc = self.fail_write(repo, tid, "merge")
        self.assertNotEqual(rc, 0)
        self.put(repo, "README", self.USER)  # a user's edit: the work tree alone would be settled
        self.assertTrue(e.write_settled(r, rp, "fast-forward", tid, e.GitResult(True, rc, "", "", None), pre.out, {}))
        self.assertFalse(e.write_settled(r, rp, "fast-forward", tid, e.GitResult(True, rc, "", "", None), plain, {}))

    def _two_run_engine(self, base, tgt, hide=(), force=(), before=None):
        """The real engine (--apply --no-fetch) twice: run 1 under a PATH git whose merge runs with a 16 KiB file-size
        limit (the index write fails after the work tree was rewritten); run 2 on what that left. Returns the two
        report records, the work dir and whether the marker exists after each run."""
        import subprocess
        import tempfile

        tmp = tempfile.mkdtemp(prefix="con537e2.")
        self.addCleanup(__import__("shutil").rmtree, tmp, True)
        home = os.path.join(tmp, "home")
        os.mkdir(home)
        os.mkdir(os.path.join(tmp, "bin"))
        wrapper = os.path.join(tmp, "bin", "git")
        with open(wrapper, "w") as f:
            f.write("#!/usr/bin/env bash\nfor a in \"$@\"; do\n  if [ \"$a\" = merge ]; then\n    ( trap '' XFSZ; ulimit -f 16; exec %s \"$@\" ); exit $?\n  fi\ndone\nexec %s \"$@\"\n" % (self.GIT, self.GIT))
        os.chmod(wrapper, 0o755)
        up, seed, work = (os.path.join(tmp, n) for n in ("U.git", "seed", "W"))
        self.g(tmp, "init", "-q", "--bare", "-b", "main", up)
        subprocess.run([self.GIT, "clone", "-q", up, seed], check=True, stderr=subprocess.DEVNULL)
        # host-limit: test-fixture 400 generated fixture entries, enough to exceed the tested batch or truncation threshold
        for i in range(400):
            self.put(seed, "pad_%03d.txt" % i, b"pad %d\n" % i)
        for rel, spec in base.items():
            self.put(seed, rel, spec)
        self.g(seed, "add", "-A")
        for rel in force:
            if os.path.lexists(self.full(seed, rel)):
                self.g(seed, "add", "-f", "--", os.fsdecode(rel))
        self.g(seed, "commit", "-qm", "base")
        self.g(seed, "push", "-q", "origin", "main")
        for rel, spec in tgt.items():
            self.put(seed, rel, spec)
        self.g(seed, "add", "-A")
        for rel in force:
            if os.path.lexists(self.full(seed, rel)):
                self.g(seed, "add", "-f", "--", os.fsdecode(rel))
        self.g(seed, "commit", "-qm", "target")
        self.g(seed, "push", "-q", "origin", "main")
        subprocess.run([self.GIT, "clone", "-q", up, work], check=True, stderr=subprocess.DEVNULL)
        self.g(work, "reset", "-q", "--hard", "HEAD~1")
        self.hide(work, *hide)
        if before:
            before(self, work)
        out = []
        marker = os.path.join(work, ".git", E.WRITE_MARKER)
        recs, marks = [], []
        for n in (1, 2):
            o = os.path.join(tmp, "out%d" % n)
            subprocess.run(
                ["env", "HOME=" + home, "GIT_CONFIG_NOSYSTEM=1", "PATH=" + os.path.join(tmp, "bin") + ":" + os.environ["PATH"],
                 "python3", "-I", E.__file__, "--apply", "--no-fetch", "--jobs", "1", "--timeout", "30", "--root", work,
                 "--out", o, "--run-id", "t%d" % n],
                # host-limit: test-fixture per-command wall-clock cap of 300 s on this one fixture invocation so a hang fails the test, not the suite
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=300)
            with open(os.path.join(o, "sync_report.json"), encoding="utf-8") as fh:
                recs.append(json.load(fh)["repos"][0])
            marks.append(os.path.exists(marker))
        return recs, marks, work

    def _write_git_failing(self, op, detach):
        """The engine's own write_git on a real repository whose git (the Runner's binary: a wrapper) runs merge and
        checkout under a 16 KiB file-size limit. Returns (write_git result, record, marker JSON or None)."""
        import tempfile

        e = fresh_engine("con537_r5_wg")
        repo, tid = self.build({"local.cfg": b"defaults\n", "keep.txt": b"k\n"}, {"local.cfg": None})
        self.hide(repo, (self.SW, "local.cfg"))
        if detach:
            self.g(repo, "checkout", "-q", "--detach")
        wrap = os.path.join(os.path.dirname(repo), "gitw")
        with open(wrap, "w") as f:
            f.write('#!/usr/bin/env bash\nfor a in "$@"; do if [ "$a" = checkout ] || [ "$a" = merge ]; then '
                    '( trap "" XFSZ; ulimit -f 16; exec %s "$@" ); exit $?; fi; done\nexec %s "$@"\n' % (self.GIT, self.GIT))
        os.chmod(wrap, 0o755)
        r = e.Runner(wrap, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        e.inspect_local(r, rp, "main")
        res = e.write_git(r, rp, op, tid)
        mk = os.path.join(repo, ".git", e.WRITE_MARKER)
        marker = None
        if os.path.exists(mk):
            with open(mk, encoding="utf-8") as f:
                marker = json.load(f)
        return res, rp.rec, marker

    def test_matrix_write_git_blames_a_hidden_file_removed_by_a_failed_checkout_and_records_pre_hidden(self):  # RV4F
        for op, detach in (("fast-forward", False), ("follow-pin", True)):
            res, rec, marker = self._write_git_failing(op, detach)
            whys = [a.get("why") for a in rec.get("actions", [])]
            self.assertEqual(res, "failed", (op, whys))
            self.assertIn("write-left-changes:" + op, whys, (op, whys))
            self.assertIsNotNone(marker, op)
            self.assertEqual(marker["pre_hidden"], [["6c6f63616c2e636667", "f"]], op)

    def test_matrix_a_pre_hidden_list_over_the_marker_cap_is_unknown_for_the_decision_too(self):
        # the marker cannot record more than PRE_HIDDEN_MARKER_MAX bytes of hidden-path names; the immediate decision then
        # reads the same unknown (a hidden path that is gone counts as the write's): one rule for both decisions
        e = fresh_engine("con537_r5_cap")
        base = {"local.cfg": b"d\n", "keep.txt": b"k\n"}
        # host-limit: test-fixture 7000 generated fixture entries, enough to exceed the tested batch or truncation threshold
        base.update(dict(("h/f%05d.txt" % i, b"x\n") for i in range(7000)))
        repo, tid = self.build(base, {"local.cfg": None})
        # host-limit: test-fixture 7000 generated fixture entries, enough to exceed the tested batch or truncation threshold
        names = [("h/f%05d.txt" % i) for i in range(7000)]
        self.g(repo, "update-index", "--skip-worktree", "--", "local.cfg", *names)
        os.unlink(self.full(repo, "local.cfg"))  # absent before the write: with the list known, leave; unknown, blame
        wrap = os.path.join(os.path.dirname(repo), "gitw")
        with open(wrap, "w") as f:
            f.write('#!/usr/bin/env bash\nfor a in "$@"; do if [ "$a" = merge ]; then ( trap "" XFSZ; ulimit -f 16; exec %s "$@" ); exit $?; fi; done\nexec %s "$@"\n' % (self.GIT, self.GIT))
        os.chmod(wrap, 0o755)
        r = e.Runner(wrap, 60, e.time.monotonic() + 900)
        rp = e.Repo(repo, ".", 0, None)
        e.inspect_local(r, rp, "main")
        self.assertIsNone(e.encode_pre_hidden(e.hidden_present_before(r, rp)))
        res = e.write_git(r, rp, "fast-forward", tid)
        whys = [a.get("why") for a in rp.rec.get("actions", [])]
        self.assertEqual(res, "failed", whys)
        self.assertIn("write-left-changes:fast-forward", whys, whys)

    def test_matrix_render_inputs_value_with_a_newline_is_not_another_setting(self):  # R4-I
        e = fresh_engine("con537_r5_z")
        repo, _tid = self.build({"a.txt": b"a\n"}, {"a.txt": b"b\n"})
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 60)
        rp = e.Repo(repo, ".", 0, None)
        self.g(repo, "config", "filter.a.clean", "x\ncore.autocrlf true")  # one filter.clean value; renders nothing
        self.assertFalse(e.render_inputs_configured(r, rp))
        self.g(repo, "config", "core.autocrlf", "true")
        self.assertTrue(e.render_inputs_configured(r, rp))

    def _whys(self, rec):
        return [a.get("why") for a in rec.get("actions", [])]

    def test_matrix_engine_two_runs_a_hidden_leftover_is_kept_by_run_two(self):
        AU, SW = self.AU, self.SW
        cases = [
            ("removed_sw", {"local.cfg": b"d\n"}, {"local.cfg": None}, [(SW, "local.cfg")]),
            ("partial_sw", {"big.dat": b"old\n"}, {"big.dat": b"B" * 20000 + b"\n"}, [(SW, "big.dat")]),
            ("partial_au", {"big.dat": b"old\n"}, {"big.dat": b"B" * 20000 + b"\n"}, [(AU, "big.dat")]),
            ("mode_only_sw", {"tool.sh": b"echo hi\n"}, {"tool.sh": ("x", b"echo hi\n")}, [(SW, "tool.sh")]),
        ]
        for name, base, tgt, hide in cases:
            recs, marks, work = self._two_run_engine({**base, "keep.txt": b"k\n"}, tgt, hide=hide)
            self.assertIn("write-left-changes:fast-forward", self._whys(recs[0]), (name, self._whys(recs[0])))
            self.assertEqual(marks, [True, True], name)
            notes = recs[1].get("notes", [])
            self.assertIn("write-marker-kept:hidden-paths-of-fast-forward", notes, (name, notes))
            self.assertFalse([n for n in notes if n.startswith("write-marker-cleared")], (name, notes))
            self.assertIn("write-interrupted-earlier:fast-forward", json.dumps(recs[1]), name)

    def test_matrix_engine_two_runs_ignored_file_the_target_adds_is_kept_by_run_two(self):  # R4-B
        recs, marks, work = self._two_run_engine({".gitignore": b"gen/\n", "keep.txt": b"k\n"}, {"gen/out.txt": b"generated by target\n"},
                                                 force=("gen/out.txt",))
        self.assertIn("write-left-changes:fast-forward", self._whys(recs[0]), self._whys(recs[0]))
        self.assertEqual(marks, [True, True])
        self.assertIn("write-marker-kept:hidden-paths-of-fast-forward", recs[1].get("notes", []))


class Con537V2Verdict(unittest.TestCase):
    """CON-537 v2 (R5-C): ``hidden_path_verdict`` against an ORACLE THAT DOES NOT READ ITS TABLE. The round-5 test copied the
    implementation's if/elif chain line by line (producer = oracle, so it confirmed the hole in row 3 instead of testing it).
    Here the expected verdicts come from STATED INVARIANTS over a behavioural model of what a failed git write can leave at a
    path (``outcomes``), checked over the FULL state space (was x i x t x w), and then the engine's table is attacked with
    mutants derived MECHANICALLY from its own syntax tree (every returned verdict, every comparison, every boolean operator,
    every ``if`` test, every tuple element): a mutant that changes the table over the domain and still passes the oracle
    is a failure. Equivalence of a mutant is never claimed by hand: it is 'identical output over the whole domain'."""

    BA, BB = "a" * 40, "b" * 40
    ENTS = (None, ("100644", BA), ("100755", BA), ("120000", BA), ("100644", BB), ("100664", BA))  # 100664: a legacy mode
    WS = "afxldou"
    WAS = (None,) + tuple("afxldou")
    MODE = {"100644": "f", "100755": "x", "120000": "l"}

    @classmethod
    def outcomes(cls, i, t):
        """The path classes a write that is stopped at any point can leave at a hidden path whose index entry is ``i``
        and which the target gives as ``t``: set of classes (the 'nothing happened' outcome is not a class). Model of git:
        no change when the target equals the index; otherwise it may have unlinked the file ('a'), then created it with
        the target's mode (the target's class; 'o' for a mode this model does not name) or, when the target has no blob
        there (it removes the path, or puts a directory or a submodule), made a directory ('d')."""
        if t is not None and i == t:
            return set()
        if t is None:
            return {"a", "d"}
        return {"a", cls.MODE.get(t[0], "o")}

    @classmethod
    def allowed(cls, w, i, t, was):
        """The verdicts every stated invariant allows for one state (an intersection; the domain test requires exactly one)."""
        ok = {"leave", "blame", "compare"}
        blob_differs = t is not None and (i is None or i[1] != t[1])
        out = cls.outcomes(i, t)
        if t is not None and i == t:  # P-EQ: the target leaves the path alone
            ok &= {"leave"}
            return ok
        if w == "a":  # P-ABS: gone now: the write's when it was there before or that is unknown
            ok &= {"leave"} if was == "a" else {"blame"}
            return ok
        if w in "dou":  # P-FC: a directory, a special file, a path nobody can look at: fail closed, whatever else is true
            ok &= {"blame"}
            return ok
        # from here w is a file, an executable file or a link
        if blob_differs:  # P-COMP: the content decides (equal, a prefix, rendered: blame; the user's: leave)
            ok &= {"compare"}
            return ok
        if t is not None:  # the same blob, another mode
            if cls.MODE.get(t[0]) is None or (i is not None and cls.MODE.get(i[0]) is None):
                ok &= {"blame"}  # P-NC: a mode that cannot be compared: fail closed
                return ok
            if was is not None and w == was:  # P-SAME: the class it had before the write: the write did not change it
                ok &= {"leave"}
            if w not in out:  # P-LIVE: the write cannot leave this class here: the user's
                ok &= {"leave"}
            if w in out and (was is None or was != w):  # P-SAFE: a class the write can leave, not the one it had
                ok &= {"blame"}
            return ok
        # t is None: the write cannot leave a file, a link or an executable file here (it removes the path or makes a directory)
        if w not in out:
            ok &= {"leave"}  # P-LIVE
        return ok

    def test_oracle_is_total_and_unambiguous_over_the_whole_state_space(self):
        n = 0
        for w in self.WS:
            for i in self.ENTS:
                for t in self.ENTS:
                    for was in self.WAS:
                        n += 1
                        a = self.allowed(w, i, t, was)
                        self.assertEqual(len(a), 1, ("the invariants must decide exactly one verdict", w, i, t, was, a))
        self.assertEqual(n, 7 * 6 * 6 * 8)

    def test_engine_verdicts_satisfy_every_invariant_over_the_whole_state_space(self):
        e = fresh_engine("con537_v2_verdict")
        bad = []
        for w in self.WS:
            for i in self.ENTS:
                for t in self.ENTS:
                    for was in self.WAS:
                        v = e.hidden_path_verdict(w, i, t, was)
                        if v not in self.allowed(w, i, t, was):
                            bad.append((w, i, t, was, v))
        self.assertEqual(bad, [], "%d states violate an invariant, first %s" % (len(bad), bad[:5]))

    def test_the_two_named_holes_of_round_5(self):
        e = fresh_engine("con537_v2_named")
        f_a = ("100644", self.BA)
        # R5-A: a hidden file or symlink replaced by an (empty) directory after a failed write is the write's
        for was in ("f", "x", "l", None):
            self.assertEqual(e.hidden_path_verdict("d", f_a, None, was), "blame", was)
        # R5-E: a path nobody can look at is the write's whether the target removes it or changes it, whatever was known
        for t in (None, ("100755", self.BA), ("100644", self.BB)):
            for was in ("u", "f", None):
                self.assertEqual(e.hidden_path_verdict("u", f_a, t, was), "blame", (t, was))
        # golden-FALSE: the write never reached a hidden file the target removes
        self.assertEqual(e.hidden_path_verdict("f", f_a, None, "f"), "leave")
        self.assertEqual(e.hidden_path_verdict("l", ("120000", self.BA), None, "l"), "leave")

    # -- mutants derived from the engine's own syntax tree --
    @staticmethod
    def mutants(src):
        """(label, mutated function source) for every single-point mutation of one function."""
        import ast
        import copy

        tree = ast.parse(src)
        fn = tree.body[0]
        flips = {ast.Eq: ast.NotEq, ast.NotEq: ast.Eq, ast.Is: ast.IsNot, ast.IsNot: ast.Is, ast.In: ast.NotIn, ast.NotIn: ast.In}
        out = []
        nodes = [n for n in ast.walk(fn)]
        for idx, n in enumerate(nodes):
            def mutate(f, label):
                tr = copy.deepcopy(tree)
                m = [x for x in ast.walk(tr.body[0])][idx]
                f(m)
                ast.fix_missing_locations(tr)
                out.append((label + "@%d" % idx, ast.unparse(tr)))
            if isinstance(n, ast.Return) and isinstance(n.value, ast.Constant) and n.value.value in ("leave", "blame", "compare"):
                for other in ("leave", "blame", "compare"):
                    if other != n.value.value:
                        mutate(lambda m, o=other: setattr(m.value, "value", o), "return %s->%s" % (n.value.value, other))
            if isinstance(n, ast.Compare):
                for k, op in enumerate(n.ops):
                    if type(op) in flips:
                        mutate(lambda m, k=k: m.ops.__setitem__(k, flips[type(m.ops[k])]()), "cmp-flip")
            if isinstance(n, ast.BoolOp):
                mutate(lambda m: setattr(m, "op", ast.Or() if isinstance(m.op, ast.And) else ast.And()), "boolop")
            if isinstance(n, ast.UnaryOp) and isinstance(n.op, ast.Not):
                mutate(lambda m: setattr(m, "op", ast.UAdd()), "not-removed")
            if isinstance(n, (ast.If, ast.IfExp)):
                mutate(lambda m: setattr(m, "test", ast.Constant(True)), "test-true")
                mutate(lambda m: setattr(m, "test", ast.Constant(False)), "test-false")
            if isinstance(n, ast.Tuple) and n.elts and all(isinstance(x, ast.Constant) for x in n.elts):
                for k in range(len(n.elts)):
                    mutate(lambda m, k=k: m.elts.pop(k), "tuple-drop")
            if isinstance(n, ast.Constant) and isinstance(n.value, str) and n.value in "afxldou" and len(n.value) == 1:
                for other in "afxldou":
                    if other != n.value:
                        mutate(lambda m, o=other: setattr(m, "value", o), "class %s->%s" % (n.value, other))
        return out

    def test_every_mechanically_derived_mutant_of_the_table_is_killed_or_proven_equivalent_over_the_domain(self):
        import inspect

        e = fresh_engine("con537_v2_mut")
        src = inspect.getsource(e.hidden_path_verdict)
        mut = self.mutants(src)
        self.assertGreaterEqual(len(mut), 60, "the derivation must cover the table (returns, comparisons, tests, tuples, classes)")
        domain = [(w, i, t, was) for w in self.WS for i in self.ENTS for t in self.ENTS for was in self.WAS]
        base = dict((d, e.hidden_path_verdict(*d)) for d in domain)
        survivors, equivalent, killed = [], 0, 0
        for label, msrc in mut:
            ns = {"mode_class": e.mode_class}
            exec(compile(msrc, "<mutant>", "exec"), ns)
            f = ns["hidden_path_verdict"]
            def run_(d):
                try:
                    return f(*d)
                except Exception:  # a mutant that crashes is not a table: its output is not an allowed verdict
                    return "CRASH"

            diff = [d for d in domain if run_(d) != base[d]]
            if not diff:
                equivalent += 1  # identical output over the whole domain: nothing the oracle could tell apart
            elif any(run_(d) not in self.allowed(*d) for d in diff):
                killed += 1
            else:
                survivors.append((label, diff[:2]))
        self.assertEqual(survivors, [], "mutants the invariants cannot tell from the table: %s" % survivors[:5])
        self.assertGreater(killed, 0)
        # the equivalents are few and are not hand-picked: the count is pinned so a change that makes a mutant dead code shows
        self.assertLessEqual(equivalent, killed // 3, (equivalent, killed))

    def test_the_mutant_derivation_is_not_vacuous_it_reintroduces_the_round_5_hole(self):
        # the round-5 table, written out, must be one of the shapes the oracle refuses (the hole is a known bad)
        e = fresh_engine("con537_v2_hole")
        f_a = ("100644", self.BA)

        def round5(w, i, t, was):
            if t is not None and i == t:
                return "leave"
            if w == "a":
                return "blame" if was is None or was != "a" else "leave"
            if t is None:
                return "leave"
            if i is not None and i[1] == t[1]:
                if w not in ("f", "x", "l"):
                    return "blame"
                tc, ic = e.mode_class(t[0]), e.mode_class(i[0])
                if tc is None or ic is None:
                    return "blame"
                return "blame" if w == tc and w != ic and was != w else "leave"
            return "compare"

        self.assertNotIn(round5("d", f_a, None, "f"), self.allowed("d", f_a, None, "f"))
        self.assertNotIn(round5("u", f_a, None, "f"), self.allowed("u", f_a, None, "f"))


class Con537V2Settle(unittest.TestCase):
    """CON-537 v2 (R5-B): an exit status of 0 is not proof that git completed the write. 'git checkout --quiet --detach'
    exits 0 after 'error: unable to create file' (measured by the round-5 reviewer, git 2.53.0): HEAD moves, the file is
    missing, the tracked tree shows ' D'. The settle decision reads the state back (a status of the tracked tree) instead of
    trusting the exit status."""

    GIT = Con537Round5Matrix.GIT
    g = Con537Round5Matrix.g
    full = staticmethod(Con537Round5Matrix.full)
    put = Con537Round5Matrix.put
    build = Con537Round5Matrix.build
    setUp = Con537Round5Matrix.setUp

    def _ro_repo(self, readonly, name="ro/new.txt"):
        repo, tid = self.build({"ro/keep.txt": b"k\n", "other.txt": b"o\n"}, {name: b"new\n"})
        self.g(repo, "checkout", "-q", "--detach")
        if readonly:
            d = self.full(repo, "ro")
            os.chmod(d, 0o555)
            self.addCleanup(os.chmod, d, 0o755)
        return repo, tid

    def _write_git(self, op, readonly):
        e = fresh_engine("con537_v2_settle")
        repo, tid = self._ro_repo(readonly)
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        e.inspect_local(r, rp, "main")
        res = e.write_git(r, rp, op, tid)
        mk = os.path.join(repo, ".git", e.WRITE_MARKER)
        return e, repo, res, rp.rec, os.path.exists(mk)

    def test_git_itself_exits_zero_after_failing_to_create_a_file(self):  # the premise, measured here, not assumed
        import subprocess

        repo, tid = self._ro_repo(True)
        p = subprocess.run([self.GIT, "-C", repo, "checkout", "--quiet", "--detach", tid], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn(b"unable to create file", p.stderr)
        self.assertFalse(os.path.exists(self.full(repo, "ro/new.txt")))

    def test_a_follow_pin_checkout_that_exits_zero_after_a_failed_create_is_not_settled_and_keeps_the_marker(self):
        for op in ("follow-pin",):  # advance-pin needs a parent repository; the same writer, see the decision test below
            e, repo, res, rec, marker = self._write_git(op, True)
            whys = [a.get("why") for a in rec.get("actions", [])]
            self.assertEqual(res, "failed", (op, whys))
            self.assertIn("write-left-changes:" + op, whys, (op, whys))
            self.assertTrue(marker, "the marker of a write that left the tree changed is kept")

    def test_write_settled_reads_the_state_back_after_exit_zero_for_every_write_op(self):
        for op in ("fast-forward", "follow-pin", "advance-pin"):
            e = fresh_engine("con537_v2_settle2")
            repo, tid = self._ro_repo(True)
            r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
            rp = e.Repo(repo, ".", 0, None)
            pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,))
            import subprocess

            subprocess.run([self.GIT, "-C", repo, "checkout", "--quiet", "--detach", tid], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            rp.rec["head_before"] = self.g(repo, "rev-parse", "HEAD~0").decode().strip()
            settled = e.write_settled(r, rp, op, tid, e.GitResult(True, 0, "", "", None), pre.out, {})
            self.assertFalse(settled, op)

    def test_exit_zero_with_a_path_name_that_cannot_be_rebuilt_is_not_settled(self):
        # the missing file has a non-UTF-8 name: the status record cannot be decoded, so it is not listed as a record; the
        # read-back must still refuse to settle (a record that cannot be read is not 'clean')
        import subprocess

        e = fresh_engine("con537_v2_settle5")
        repo, tid = self._ro_repo(True, name=b"ro/d\xe9.txt")
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,))
        p = subprocess.run([self.GIT, "-C", repo, "checkout", "--quiet", "--detach", tid], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertFalse(e.write_settled(r, rp, "follow-pin", tid, e.GitResult(True, 0, "", "", None), pre.out, {}))

    def test_golden_false_a_write_that_really_completed_is_settled_and_clears_its_marker(self):
        for op in ("follow-pin",):
            e, repo, res, rec, marker = self._write_git(op, False)
            self.assertEqual(res, "done", (op, [a.get("why") for a in rec.get("actions", [])]))
            self.assertFalse(marker)
            self.assertTrue(os.path.exists(self.full(repo, "ro/new.txt")))

    def test_golden_false_exit_zero_with_a_status_that_does_not_answer_is_not_settled_fail_closed(self):
        e = fresh_engine("con537_v2_settle3")
        repo, tid = self._ro_repo(False)
        r = e.Runner("/nonexistent-git-for-this-test", 30, e.time.monotonic() + 60)
        rp = e.Repo(repo, ".", 0, None)
        self.assertFalse(e.write_settled(r, rp, "follow-pin", tid, e.GitResult(True, 0, "", "", None), b"", {}))

    def test_stage_pin_exit_zero_is_still_settled_without_a_work_tree_read(self):
        e = fresh_engine("con537_v2_settle4")
        repo, tid = self._ro_repo(False)
        r = e.Runner("/nonexistent-git-for-this-test", 30, e.time.monotonic() + 60)
        rp = e.Repo(repo, ".", 0, None)
        self.assertTrue(e.write_settled(r, rp, "stage-pin", tid, e.GitResult(True, 0, "", "", None), None))


class Con537V2FixRound2(unittest.TestCase):
    """CON-537 v2 fix round 2 (review round 2): RG-1 (the object probe of the settle decision is a final read) and RG-2
    (an exit-0 write is blamed only for the shapes a write leaves, not for a user's edit or a renormalisation), plus
    the two unpinned branches of hidden_only_decision (OM03, OM09). Real git, real files."""

    GIT = Con537Round5Matrix.GIT
    g = Con537Round5Matrix.g
    full = staticmethod(Con537Round5Matrix.full)
    put = Con537Round5Matrix.put
    build = Con537Round5Matrix.build
    setUp = Con537Round5Matrix.setUp

    def drive(self, repo, tid, op, after, before=None):
        """write_git(op) on a real repository; ``before`` runs just before git starts and ``after`` right after git
        answered (both inside the write: the window a stop signal, a deadline or a user's edit falls into)."""
        e = fresh_engine("con537_v2_r2_" + op.replace("-", "_"))
        self.addCleanup(e.STOP_REQUESTED.clear)
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        e.inspect_local(r, rp, "main")
        real = r.run

        def run(cwd, args, *a, **k):
            if args and args[0] in ("merge", "checkout") and k.get("write"):
                if before:
                    before()
                res = real(cwd, args, *a, **k)
                after(e, r)
                return res
            return real(cwd, args, *a, **k)

        r.run = run
        out = e.write_git(r, rp, op, tid)
        mk = os.path.exists(os.path.join(repo, ".git", e.WRITE_MARKER))
        return e, r, rp, out, mk

    def head(self, repo):
        return self.g(repo, "rev-parse", "HEAD").decode().strip()

    def build_crlf(self):
        """A repository that stores a.txt with CRLF, and a target that only ADDS '*.txt text' (a.txt is not in its diff, so
        its blob stays CRLF): the classic phantom modification."""
        import tempfile

        tmp = tempfile.mkdtemp(prefix="con537r2.")
        self.addCleanup(__import__("shutil").rmtree, tmp, True)
        repo = os.path.join(tmp, "r")
        os.mkdir(repo)
        self.g(repo, "init", "-q", "-b", "main")
        self.put(repo, "README", b"r\n")
        self.put(repo, "a.txt", b"l1\r\nl2\r\n")
        self.g(repo, "add", "-A")
        self.g(repo, "commit", "-qm", "base")
        self.put(repo, ".gitattributes", b"*.txt text\n")
        self.put(repo, "CHANGES", b"added\n")
        self.g(repo, "add", ".gitattributes", "CHANGES")
        self.g(repo, "commit", "-qm", "target")
        tid = self.head(repo)
        self.g(repo, "reset", "-q", "--hard", "HEAD~1")
        return repo, tid

    # ---- RG-1: the probe is final ----
    def test_a_write_git_refused_cleanly_is_failed_not_left_changes_when_a_stop_or_the_deadline_arrives_during_it(self):
        for variant in ("control", "stop", "deadline"):
            for hidden in (False, True):
                repo, tid = self.build({"keep.txt": b"k\n"}, {"CHANGES": b"added\n"})
                if hidden:
                    self.g(repo, "update-index", "--skip-worktree", "keep.txt")
                lock = os.path.join(repo, ".git", "index.lock")

                def before(lock=lock):
                    os.close(os.open(lock, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644))  # another process holds the index

                def after(e, r, variant=variant, lock=lock):
                    os.unlink(lock)
                    if variant == "stop":
                        e.STOP_REQUESTED.set()
                    elif variant == "deadline":
                        r.deadline = e.time.monotonic() - 1

                e, r, rp, out, marker = self.drive(repo, tid, "fast-forward", after, before)
                tag = (variant, hidden)
                whys = [a.get("why") for a in rp.rec.get("actions", [])]
                self.assertEqual(out, "failed", (tag, whys))
                self.assertEqual([w for w in whys if w], [], tag)
                self.assertIsNone(rp.rec.get("write_left_changes"), tag)
                self.assertFalse(marker, tag)
                self.assertFalse(r.unresolved_for(repo), tag)
                self.assertNotEqual(self.head(repo), tid, tag)

    def test_commit_present_final_answers_after_a_stop_and_the_default_does_not(self):
        e = fresh_engine("con537_v2_r2_cp")
        self.addCleanup(e.STOP_REQUESTED.clear)
        repo, tid = self.build({"keep.txt": b"k\n"}, {"CHANGES": b"added\n"})
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        self.assertTrue(e.commit_present(r, repo, tid))
        e.STOP_REQUESTED.set()
        self.assertTrue(e.commit_present(r, repo, tid, final=True))
        self.assertIsNone(e.commit_present(r, repo, tid))

    # ---- RG-2: a completed write is not blamed for state it did not leave ----
    def _completed(self, op, tamper, files=None, tgt=None, crlf=False):
        repo, tid = self.build_crlf() if crlf else self.build(files or {"keep.txt": b"k\n"}, tgt or {"CHANGES": b"added\n"})
        if op != "fast-forward":
            self.g(repo, "checkout", "-q", "--detach")
        e, r, rp, out, marker = self.drive(repo, tid, op, lambda e_, r_: tamper(repo))
        return repo, tid, rp, out, marker

    def test_golden_false_a_completed_write_with_a_users_edit_or_staged_file_in_the_window_is_done(self):
        def edit(repo):
            self.put(repo, "keep.txt", b"a user edit made in the window\n")

        def staged(repo):
            edit(repo)
            self.g(repo, "add", "--", "keep.txt")

        def staged_new(repo):
            self.put(repo, "mine.txt", b"mine\n")
            self.g(repo, "add", "--", "mine.txt")

        for op in ("fast-forward", "follow-pin"):
            for name, tamper in (("edit", edit), ("staged", staged), ("staged-new", staged_new)):
                repo, tid, rp, out, marker = self._completed(op, tamper)
                whys = [a.get("why") for a in rp.rec.get("actions", [])]
                self.assertEqual(out, "done", (op, name, whys))
                self.assertFalse(marker, (op, name))
                self.assertEqual(self.head(repo), tid, (op, name))

    def test_golden_false_a_completed_write_that_leaves_a_crlf_file_modified_by_a_new_text_attribute_is_done(self):
        for op in ("fast-forward", "follow-pin"):
            def renorm(repo):
                p = os.path.join(repo, "a.txt")
                os.utime(p, (os.stat(p).st_atime + 10, os.stat(p).st_mtime + 10))  # racy-clean made stat-dirty, deterministically
                st = self.g(repo, "status", "--porcelain=v1").decode()
                self.assertIn(" M a.txt", st, "premise: the target's text attribute leaves a.txt modified")

            repo, tid, rp, out, marker = self._completed(op, renorm, crlf=True)
            whys = [a.get("why") for a in rp.rec.get("actions", [])]
            self.assertEqual(out, "done", (op, whys))
            self.assertFalse(marker, op)

    def test_golden_false_the_raw_blob_of_the_target_is_complete_even_when_a_filter_is_configured(self):
        # the shortcut 'the file IS the target's blob' needs no render: with core.autocrlf=true the compare would be
        # undecidable (blamed), but the path is complete
        repo, tid = self.build_crlf()
        self.g(repo, "config", "core.autocrlf", "true")
        e = fresh_engine("con537_v2_r2_raw")
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,)).out
        self.g(repo, "merge", "-q", "--ff-only", tid)
        self.assertFalse(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "a.txt")], pre))

    def test_golden_true_an_exit_zero_write_that_left_a_target_path_missing_or_cut_short_is_not_settled(self):
        def delete(repo):
            os.unlink(os.path.join(repo, "CHANGES"))

        def cut(repo):
            self.put(repo, "CHANGES", b"adde")  # a byte prefix of the content git writes

        def empty(repo):
            self.put(repo, "CHANGES", b"")

        for op in ("fast-forward", "follow-pin"):
            for name, tamper in (("deleted", delete), ("prefix", cut), ("empty", empty)):
                repo, tid, rp, out, marker = self._completed(op, tamper, tgt={"CHANGES": b"added by the target\n"})
                whys = [a.get("why") for a in rp.rec.get("actions", [])]
                self.assertEqual(out, "failed", (op, name, whys))
                self.assertIn("write-left-changes:" + op, whys, (op, name))
                self.assertTrue(marker, (op, name))

    def test_an_exit_zero_read_that_cannot_be_told_is_not_settled(self):
        repo, tid = self.build({"keep.txt": b"k\n"}, {"CHANGES": b"added\n"})
        e = fresh_engine("con537_v2_r2_unans")
        r = e.Runner("/nonexistent-git-for-this-test", 30, e.time.monotonic() + 60)
        rp = e.Repo(repo, ".", 0, None)
        self.assertTrue(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "CHANGES")], b""))

    # ---- OM03 / OM09: hidden_only_decision, the two branches no test pinned ----
    def _hidden(self, replace):
        repo, tid = self.build({"sub/h.txt": b"h\n", "keep.txt": b"k\n"}, {"CHANGES": b"added\n"})
        self.g(repo, "update-index", "--skip-worktree", "sub/h.txt")
        replace(repo)
        e = fresh_engine("con537_v2_r2_hid")
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        return e, r, rp

    def test_target_unknown_a_present_hidden_path_of_any_class_counts_as_the_writes(self):
        h = os.path.join

        def as_link(repo):
            os.unlink(h(repo, "sub", "h.txt"))
            os.symlink("keep.txt", h(repo, "sub", "h.txt"))

        def as_exec(repo):
            os.chmod(h(repo, "sub", "h.txt"), 0o755)

        def as_dir(repo):
            os.unlink(h(repo, "sub", "h.txt"))
            os.mkdir(h(repo, "sub", "h.txt"))

        def as_file(repo):
            pass

        for name, rep in (("regular", as_file), ("link", as_link), ("exec", as_exec), ("dir", as_dir)):
            e, r, rp = self._hidden(rep)
            for pre in ({b"sub/h.txt": "f"}, {}, None):  # a present path counts whatever the record says
                self.assertTrue(e.hidden_only_decision(r, rp, pre), (name, pre))

    def test_target_unknown_an_unreadable_present_hidden_path_counts_as_the_writes(self):
        if os.geteuid() == 0:
            self.skipTest("root can look at every path")

        def lock(repo):
            os.chmod(os.path.join(repo, "sub"), 0)
            self.addCleanup(os.chmod, os.path.join(repo, "sub"), 0o755)

        e, r, rp = self._hidden(lock)
        for pre in ({b"sub/h.txt": "u"}, {}, None):
            self.assertTrue(e.hidden_only_decision(r, rp, pre), pre)

    def test_target_unknown_a_gone_hidden_path_is_the_writes_only_when_it_was_there_before_or_unknown(self):
        def gone(repo):
            os.unlink(os.path.join(repo, "sub", "h.txt"))

        e, r, rp = self._hidden(gone)
        for was, want in (("f", True), ("x", True), ("l", True), ("u", True), ("d", True), ("a", False)):
            self.assertEqual(e.hidden_only_decision(r, rp, {b"sub/h.txt": was}), want, was)
        self.assertFalse(e.hidden_only_decision(r, rp, {}), "never there: a sparse checkout")
        self.assertTrue(e.hidden_only_decision(r, rp, None), "unknown before: fail closed")

    def test_target_unknown_with_no_hidden_path_nothing_is_decided(self):
        repo, tid = self.build({"keep.txt": b"k\n"}, {"CHANGES": b"added\n"})
        e = fresh_engine("con537_v2_r2_none")
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        self.assertFalse(e.hidden_only_decision(r, rp, {}))


class Con537V2Anchors(unittest.TestCase):
    """CON-537 v2 (R5-D): every mutant of tests/sync/test_mutations.py must still match the engine exactly once; a mutant whose
    anchor no longer matches is a harness error that makes the whole mutation suite exit 1, and a stale mutant tests nothing.
    The 151 anchors that were already stale on main before CON-537 are the frozen OWED list (docs/findings, R5-F); the set
    can only shrink: a NEW stale anchor, or RV6B / RV13G (made stale by CON-537 itself and re-anchored here), fails."""

    OWED = os.path.join(os.path.dirname(os.path.abspath(__file__)), "owed_stale_mutant_anchors.txt")

    @staticmethod
    def stale():
        sp = importlib.util.spec_from_file_location("con537_v2_tm", os.path.join(os.path.dirname(os.path.abspath(__file__)), "test_mutations.py"))
        assert sp is not None and sp.loader is not None
        m = importlib.util.module_from_spec(sp)
        sp.loader.exec_module(m)
        with open(m.ENGINE, encoding="utf-8") as f:
            src = f.read()
        return [x[0] for x in m.MUTANTS if src.count(x[2]) != 1], len(m.MUTANTS)

    def test_no_mutant_anchor_became_stale_beyond_the_frozen_owed_list(self):
        stale, total = self.stale()
        with open(self.OWED, encoding="utf-8") as f:
            owed = [x.strip() for x in f if x.strip() and not x.startswith("#")]
        self.assertEqual(len(owed), len(set(owed)))
        self.assertEqual([x for x in stale if x not in owed], [], "new stale mutant anchors: re-anchor them")
        self.assertGreater(total, 500)

    def test_the_two_anchors_made_stale_by_con537_match_exactly_once(self):
        stale, _ = self.stale()
        self.assertNotIn("RV6B", stale)
        self.assertNotIn("RV13G", stale)

    def test_the_owed_list_cannot_grow_by_naming_a_new_stale_anchor(self):
        # FU-3: the list is frozen at 151 entries; a name ADDED to it would hide a stale anchor from the test above
        with open(self.OWED, encoding="utf-8") as f:
            owed = [x.strip() for x in f if x.strip() and not x.startswith("#")]
        self.assertLessEqual(len(owed), 151, "the owed list may only shrink")
        # FU-R3-4: the NAME SET is pinned too (a count lets one fixed name be swapped for a new stale one)
        self.assertEqual(sorted(set(owed) - self.OWED_FROZEN), [], "a name that was not owed when the list was frozen")

    OWED_FROZEN = frozenset(
        """
AA02 AA04 AA05 AA10 AA12 AB02 AB03 AB04 AB09 AB10 AB11 AB13 AB14 AC01 AC03 AC04 AC06 AC07 AC09 AD01 AD03 AD06
AD07 AD11 AE04 AE05 AE08 AE11 AF01 AF03 AF05 AF06 K05 K08 K12 K15 K16 M05 M08 M11 M15 M17 M21 M25 M29 M31 M35
M37b M39 M41 M42 M43 M44 M46 M47 M52 M54 M55 M58 M59 M60 M61 M65 M67 M69 M72 N08 N11 N12 N19 N20 N21 N24 P02
P03 P04 P05 P07 P08 P11 P17 P18 P19 P21 P22 P23 P25 P29 P30 P31 Q11 Q14 Q16 R5 R6 RR14 RR16 RR27 RR36 RR37
RR38 RV12B RV12C RV12D RV12E RV12G RV12H RV12I RV13E RV13I RV13J RV6G RV7A RV7H RV7K S02 S06 S07 S08 T07 T11
T12 T14 T15 U02 U03 U09 U12 U13 U16 U18 V01 V02 V03 V05 V06 V08 V09 V11 V15 V16 V21 V22 W08 X01 X07 Y05 Y09
Z01 Z07 Z11
        """.split()
    )

    def test_the_owed_list_only_names_mutants_that_exist_and_are_still_stale(self):
        stale, _ = self.stale()
        with open(self.OWED, encoding="utf-8") as f:
            owed = [x.strip() for x in f if x.strip() and not x.startswith("#")]
        self.assertEqual([x for x in owed if x not in stale], [], "re-anchored since: remove it from the owed list")



class Con537V2FixRound4(unittest.TestCase):
    """CON-537 v2 fix round 4 (review round 3): RG3-1 (the OLD state left in place after exit 0: 'unable to unlink old'),
    PRE-2 (a file the target removes that git could not unlink), and the pins E6 / E7. Real git 2.x, real read-only
    directories; the premise (git exits 0) is measured in the test, never assumed."""

    GIT = Con537Round5Matrix.GIT
    g = Con537Round5Matrix.g
    full = staticmethod(Con537Round5Matrix.full)
    put = Con537Round5Matrix.put
    build = Con537Round5Matrix.build
    setUp = Con537Round5Matrix.setUp

    KINDS = {
        "content": ({"ro/f.txt": b"old content\n", "other.txt": b"o\n"}, {"ro/f.txt": b"new content from the target\n"}),
        "mode": ({"ro/f.txt": b"same\n", "other.txt": b"o\n"}, {"ro/f.txt": ("x", b"same\n")}),
        "type": ({"ro/f.txt": ("l", "../other.txt"), "other.txt": b"o\n"}, {"ro/f.txt": b"now a file\n"}),
        "removed": ({"ro/f.txt": b"old content\n", "other.txt": b"o\n"}, {"ro/f.txt": None}),
    }

    def _stamp(self, repo, tid, stamp):
        """F2/F1 (round-2 review of S2b): force the pre-write class of every work-tree file and ASSERT it from the engine's
        own snapshot, so the verdict path cannot change with the load. "racy": mtime one hour ahead (negative age, racy for
        ever). "aged": mtime set back and the wait until the newer of mtime and ctime is past the racy window (the age only
        grows afterwards, so it cannot flip back)."""
        import time as _t

        e = fresh_engine("con537_v2_r4_stamp")
        files = []
        for root, dirs, fs in os.walk(repo):
            dirs[:] = [x for x in dirs if x != ".git"]
            files += [os.path.join(root, f) for f in fs]
        if stamp == "racy":
            t = _t.time() + 3600
            for f in files:
                os.utime(f, (t, t), follow_symlinks=False)
        else:
            newest = 0.0
            for f in files:
                os.utime(f, (_t.time() - 60, _t.time() - 60), follow_symlinks=False)
                st = os.lstat(f)
                newest = max(newest, st.st_ctime, st.st_mtime)
            wait = newest + e.RACY_WINDOW_NS / 1e9 + 0.4 - _t.time()
            if wait > 0:
                _t.sleep(wait)
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        pre = self.g(repo, "ls-files", "-s", "-z").decode("utf-8", "replace")
        snap = e.snapshot_before_write(r, e.Repo(repo, ".", 0, None), pre, tid)
        self.assertIsNotNone(snap)
        seen = [bool(sp["racy"]) for sp in snap["paths"].values() if isinstance(sp.get("leaf"), tuple)]
        self.assertTrue(seen and all(x == (stamp == "racy") for x in seen), (stamp, seen))

    def _repo(self, kind, readonly, stamp="racy"):
        base, tgt = self.KINDS[kind]
        repo, tid = self.build(base, tgt)
        self.g(repo, "checkout", "-q", "--detach")
        if stamp:
            self._stamp(repo, tid, stamp)
        if readonly:
            d = self.full(repo, "ro")
            os.chmod(d, 0o555)
            self.addCleanup(os.chmod, d, 0o755)
        return repo, tid

    def _git_direct(self, repo, tid):
        import subprocess

        return subprocess.run([self.GIT, "-C", repo, "checkout", "--quiet", "--detach", tid], stdout=subprocess.PIPE, stderr=subprocess.PIPE)

    def _write_git(self, kind, readonly, stamp="racy"):
        e = fresh_engine("con537_v2_r4_wg")
        repo, tid = self._repo(kind, readonly, stamp)
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        e.inspect_local(r, rp, "main")
        res = e.write_git(r, rp, "follow-pin", tid)
        mk = os.path.exists(os.path.join(repo, ".git", e.WRITE_MARKER))
        self.last_errors = [a.get("error", "") for a in rp.rec.get("actions", [])]
        return res, [a.get("why") for a in rp.rec.get("actions", [])], mk

    def _premise(self, kind):
        repo, tid = self._repo(kind, True)
        p = self._git_direct(repo, tid)
        self.assertEqual(p.returncode, 0, (kind, p.stderr))
        self.assertIn(b"unable to unlink old", p.stderr, kind) if kind != "removed" else None
        return repo, tid

    def test_premise_git_exits_zero_and_leaves_the_old_state_in_a_read_only_directory(self):
        for kind in ("content", "mode", "type", "removed"):
            repo, tid = self._premise(kind)
            st = self.g(repo, "status", "--porcelain=v1", "--untracked-files=all").decode()
            self.assertIn("ro/f.txt", st, (kind, st))

    def test_golden_true_the_old_content_mode_or_type_left_in_place_after_exit_zero_is_not_settled(self):
        for kind in ("content", "mode", "type"):
            res, whys, marker = self._write_git(kind, True)
            self.assertEqual(res, "failed", (kind, whys))
            self.assertIn("write-left-changes:follow-pin", whys, kind)
            self.assertTrue(marker, kind)
            self.assertTrue(any("unable to unlink old" in x for x in self.last_errors), (kind, self.last_errors))

    def test_golden_true_the_old_state_left_in_place_is_not_settled_when_the_files_are_older_than_the_racy_window(self):
        # F1: the usual production case. The identity of the leaf is trusted: the SAME file after exit 0 is the old state.
        for kind in ("content", "mode", "type", "removed"):
            res, whys, marker = self._write_git(kind, True, "aged")
            self.assertEqual(res, "failed", (kind, whys))
            self.assertIn("write-left-changes:follow-pin", whys, kind)
            self.assertTrue(marker, kind)

    def test_golden_false_aged_without_a_read_only_directory_every_kind_is_done(self):
        for kind in ("content", "mode", "type", "removed"):
            res, whys, marker = self._write_git(kind, False, "aged")
            self.assertEqual(res, "done", (kind, whys))
            self.assertFalse(marker, kind)

    def test_golden_true_advance_pin_decision_blames_the_old_state_too(self):
        # advance-pin runs the same checkout in a child repository; its decision is write_settled(op='advance-pin')
        for kind in ("content", "mode", "type", "removed"):
            e = fresh_engine("con537_v2_r4_adv")
            repo, tid = self._repo(kind, True)
            r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
            rp = e.Repo(repo, ".", 0, None)
            pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,))
            p = self._git_direct(repo, tid)
            self.assertEqual(p.returncode, 0, p.stderr)
            rp.rec["head_before"] = self.g(repo, "rev-parse", "HEAD").decode().strip()
            self.assertFalse(e.write_settled(r, rp, "advance-pin", tid, e.GitResult(True, 0, "", "", None), pre.out, {}), kind)

    def test_golden_true_a_file_the_target_removes_and_git_could_not_unlink_is_not_settled(self):
        res, whys, marker = self._write_git("removed", True)
        self.assertEqual(res, "failed", whys)
        self.assertIn("write-left-changes:follow-pin", whys)
        self.assertTrue(marker)

    def test_golden_false_without_a_read_only_directory_every_kind_is_done_and_clears_the_marker(self):
        for kind in ("content", "mode", "type", "removed"):
            res, whys, marker = self._write_git(kind, False)
            self.assertEqual(res, "done", (kind, whys))
            self.assertFalse(marker, kind)

    def test_golden_false_a_users_content_where_the_target_removed_the_file_is_the_users(self):
        e = fresh_engine("con537_v2_r4_user")
        repo, tid = self._repo("removed", False)
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,)).out
        self._git_direct(repo, tid)
        self.put(repo, "ro/f.txt", b"the user created this file after the write\n")
        self.assertFalse(e.exit_zero_write_unfinished(r, rp, tid, [], pre))

    def test_golden_false_old_content_with_the_targets_mode_class_is_not_the_old_state(self):
        # target: new content AND mode x. The work tree holds the OLD blob but already with the target's class: not the
        # pre-write state (blob AND class must both equal it)
        base = {"ro/f.txt": b"old content\n", "other.txt": b"o\n"}
        repo, tid = self.build(base, {"ro/f.txt": ("x", b"new content\n")})
        self.g(repo, "checkout", "-q", "--detach")
        e = fresh_engine("con537_v2_r4_cls")
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,)).out
        self._git_direct(repo, tid)
        self.put(repo, "ro/f.txt", ("x", b"old content\n"))
        self.assertFalse(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "ro/f.txt")], pre))

    def test_golden_false_a_users_edit_is_still_the_users_with_the_pre_write_index(self):
        e = fresh_engine("con537_v2_r4_edit")
        repo, tid = self._repo("content", False)
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,)).out
        self._git_direct(repo, tid)
        self.put(repo, "ro/f.txt", b"a user edit, neither old nor new\n")
        self.assertFalse(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "ro/f.txt")], pre))

    def test_a_pre_write_index_that_is_unknown_or_cannot_be_rebuilt_is_not_settled(self):
        e = fresh_engine("con537_v2_r4_pre")
        repo, tid = self._repo("content", False)
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        self._git_direct(repo, tid)
        self.assertTrue(e.exit_zero_write_unfinished(r, rp, tid, [], None))
        self.assertTrue(e.exit_zero_write_unfinished(r, rp, tid, [], "100644 " + "a" * 40 + " 0\tx\ufffd\0"))

    # ---- E6 / E7 pins (reviewer mutants RM02, RM03) ----
    def _target_path_with(self, content):
        base = {"keep.txt": b"k\n"}
        repo, tid = self.build(base, {"CHANGES": b"added by the target\n"})
        e = fresh_engine("con537_v2_r4_e")
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        rp = e.Repo(repo, ".", 0, None)
        pre = r.run(repo, ["ls-files", "-s", "-z"], ok=(0,)).out
        self.g(repo, "merge", "-q", "--ff-only", tid)
        self.put(repo, "CHANGES", content)
        return e, r, rp, repo, tid, pre

    def test_e6_an_undecidable_compare_is_not_settled(self):
        # content the compare cannot decide: a configured smudge filter makes the rendered content unknowable
        e, r, rp, repo, tid, pre = self._target_path_with(b"user text\n")
        self.assertFalse(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "CHANGES")], pre), "control: decidable, the user's")
        self.g(repo, "config", "filter.x.smudge", "cat")
        self.put(repo, ".gitattributes", None)
        self.assertTrue(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "CHANGES")], pre), "a configured filter: undecidable")

    def test_e6_undecidable_relation_from_blob_relation_is_not_settled(self):
        e, r, rp, repo, tid, pre = self._target_path_with(b"user text\n")
        orig = e.blob_relation
        e.blob_relation = lambda *a, **k: "undecidable"
        self.addCleanup(setattr, e, "blob_relation", orig)
        self.assertTrue(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "CHANGES")], pre))
        e.blob_relation = lambda *a, **k: "other"
        self.assertFalse(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "CHANGES")], pre))

    def test_e7_an_attribute_file_the_index_does_not_know_is_not_settled(self):
        e, r, rp, repo, tid, pre = self._target_path_with(b"user text\n")
        self.assertFalse(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "CHANGES")], pre), "control: none")
        self.put(repo, ".gitattributes", b"*.txt text\n")  # created by the user: untracked
        self.assertTrue(e.exit_zero_write_unfinished(r, rp, tid, [(" M", "CHANGES")], pre))


class Con537V2PathClass(unittest.TestCase):
    """CON-537 v2 (R5-K, R5-J): the path class reads the OWNER execute bit (git's 100755), and the pre-write record
    names an unreadable hidden path. Real files, real git."""

    GIT = Con537Round5Matrix.GIT
    g = Con537Round5Matrix.g
    setUp = Con537Round5Matrix.setUp

    def _tmp(self):
        import shutil
        import tempfile

        d = tempfile.mkdtemp(prefix="v2pc-")
        self.addCleanup(shutil.rmtree, d, True)
        return d

    def test_owner_execute_bit_decides_x_under_umask_077(self):
        # git writes a 100755 file as 0700 under umask 077: owner x set, group x not (the reviewer's mutant MR09b read
        # the group bit 0o010 and called it 'f')
        e = fresh_engine("con537_v2_pc1")
        d = self._tmp()
        old = os.umask(0o077)
        try:
            import subprocess

            subprocess.run([self.GIT, "init", "-q", d], check=True)
            with open(os.path.join(d, "run.sh"), "wb") as f:
                f.write(b"#!/bin/sh\n")
            self.g(d, "add", "run.sh")
            self.g(d, "update-index", "--chmod=+x", "run.sh")
            self.g(d, "commit", "-q", "-m", "x")
            os.unlink(os.path.join(d, "run.sh"))
            self.g(d, "checkout", "-q", "--", "run.sh")
        finally:
            os.umask(old)
        mode = os.lstat(os.path.join(d, "run.sh")).st_mode & 0o777
        self.assertEqual(mode, 0o700, oct(mode))
        self.assertEqual(e.fs_path_class(os.path.join(d, "run.sh").encode()), "x")

    def test_group_or_other_execute_without_owner_execute_is_not_x(self):
        e = fresh_engine("con537_v2_pc2")
        d = self._tmp()
        for mode in (0o010, 0o001, 0o011, 0o644):
            f = os.path.join(d, "f%o" % mode)
            with open(f, "wb") as h:
                h.write(b"x")
            os.chmod(f, mode)
            self.assertEqual(e.fs_path_class(f.encode()), "f", oct(mode))
        f = os.path.join(d, "own")
        with open(f, "wb") as h:
            h.write(b"x")
        os.chmod(f, 0o100)
        self.assertEqual(e.fs_path_class(f.encode()), "x")

    def test_an_unreadable_present_hidden_path_is_recorded_before_the_write(self):
        # R5-J (reviewer mutant MR18): a hidden path that cannot be looked at ('u') is PRESENT; the marker must say so
        e = fresh_engine("con537_v2_pc3")
        d = self._tmp()
        import subprocess

        subprocess.run([self.GIT, "init", "-q", d], check=True)
        os.makedirs(os.path.join(d, "sub"))
        for n in ("sub/h.txt", "ok.txt"):
            with open(os.path.join(d, n), "wb") as f:
                f.write(b"c\n")
        self.g(d, "add", ".")
        self.g(d, "commit", "-q", "-m", "x")
        self.g(d, "update-index", "--skip-worktree", "sub/h.txt", "ok.txt")
        os.chmod(os.path.join(d, "sub"), 0)
        self.addCleanup(os.chmod, os.path.join(d, "sub"), 0o755)
        r = e.Runner(self.GIT, 30, e.time.monotonic() + 600)
        pre = e.hidden_present_before(r, e.Repo(d, ".", 0, None))
        self.assertEqual(pre, {b"ok.txt": "f", b"sub/h.txt": "u"})
        enc = e.encode_pre_hidden(pre)
        self.assertEqual(e.decode_pre_hidden(enc), pre)


class Con537V2Harness(unittest.TestCase):
    """CON-537 v2 (R5-I): a suite that hits its time limit is NOT a kill of the mutant."""

    def _mod(self):
        spec = importlib.util.spec_from_file_location("sync_mutations_v2", os.path.join(os.path.dirname(os.path.abspath(__file__)), "test_mutations.py"))
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        return m

    def test_a_timeout_is_inconclusive_not_killed(self):
        m = self._mod()
        self.assertEqual(m.verdict_of("timeout", "AH01"), "INCONCLUSIVE")
        self.assertEqual(m.verdict_of(1, "AH01"), "KILLED")
        self.assertEqual(m.verdict_of(0, "AH01"), "SURVIVED")
        eq = next(iter(m.EQUIVALENT))
        self.assertEqual(m.verdict_of(0, eq), "EQUIVALENT")

    def test_the_faults_limit_has_headroom_over_the_measured_run(self):
        m = self._mod()
        self.assertGreaterEqual(m.LIMIT["faults"], 3000)  # the round-5 run took 2398 s of a 2400 s limit under load

if __name__ == "__main__":
    r = unittest.main(exit=False, verbosity=1).result
    n, f, s = r.testsRun, len(r.failures) + len(r.errors), len(r.skipped)
    print(f"sync-unit: PASS {n - f - s} FAIL {f} SKIP {s}")
    sys.exit(0 if f == 0 and s == 0 and n > 0 else 1)  # a skipped test is never a pass
