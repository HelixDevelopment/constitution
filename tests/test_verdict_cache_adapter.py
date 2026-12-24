#!/usr/bin/env python3
# tests/test_verdict_cache_adapter.py -- unit tests of scripts/full_suite/verdict_cache_adapter.py (CON-PENDING-CACHE-ADAPTER).
# Oracle: SPECIFIED (the PR text and docs/guides/full_suite_verdict_cache_adapter.md): the adapter, in shadow and verify mode, never
# changes the run's result; keys depend only on declared inputs; unknown inputs always miss; the store is a hash chain.
# EVIDENCE CLASS  gate-logic only (section 11.4.289): the units are fake files under a mktemp root. EXIT 0 all pass, 1 any failure.
# The module under test is read from $ADAPTER_PATH when set (the paired mutation test points it at a mutated copy).
import importlib.util, json, os, shutil, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.environ.get("ADAPTER_PATH") or os.path.join(HERE, "..", "scripts", "full_suite", "verdict_cache_adapter.py")
spec = importlib.util.spec_from_file_location("verdict_cache_adapter_under_test", PATH)
A = importlib.util.module_from_spec(spec)
spec.loader.exec_module(A)


def tv(runner):
    return "fake-1.0"


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="vca.")
        self.root = os.path.join(self.tmp, "root")
        self.cache = os.path.join(self.tmp, "cache")
        self.out = os.path.join(self.tmp, "out")
        for d in (self.root, self.out):
            os.makedirs(d)
        os.makedirs(os.path.join(self.root, "tests"))
        os.makedirs(os.path.join(self.root, "data"))
        self.w("tests/test_a.sh", "#!/bin/sh\nexit 0\n")
        self.w("tests/test_b.sh", "#!/bin/sh\nexit 0\n")
        self.w("data/in1.txt", "one")
        self.w("other.txt", "unrelated")
        self.map = {"schema": 1, "units": {
            "tests/test_a.sh": {"inputs": ["data/"]},
            "tests/test_unk.sh": {"inputs": None},
            "tests/test_esc.sh": {"inputs": ["../outside"]},
        }}
        self.w("tests/test_unk.sh", "x")
        self.w("tests/test_esc.sh", "x")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def w(self, rel, text):
        p = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as fh:
            fh.write(text)

    def unit(self, rel):
        return {"id": rel, "path": rel, "runner": "bash", "args": []}

    def ad(self, mode="shadow", tvfn=tv, imap=None):
        return A.CacheAdapter(mode, self.root, self.cache, self.out, imap if imap is not None else self.map, tool_version_fn=tvfn)

    def run_unit(self, ad, rel, verdict="PASS"):
        u = self.unit(rel)
        ad.before_unit(u)
        ad.after_unit(u, verdict, "", "sha-" + verdict)
        return u

    def report(self, ad):
        ad.finish(lambda s: None)
        with open(os.path.join(self.out, "cache_adapter.jsonl")) as fh:
            allr = [json.loads(l) for l in fh if l.strip()]
        mine = [r for r in allr if "summary" not in r]
        return mine[len(mine) - len(ad.records) - ad.errors:]  # only this adapter's own lines (the report file is shared)


class Keys(Base):
    def key(self, rel="tests/test_a.sh", **kw):
        return self.ad(**kw).compute_key(self.unit(rel))

    def test_same_inputs_same_key(self):
        k1, k2 = self.key(), self.key()
        self.assertIsNotNone(k1[0])
        self.assertEqual(k1, k2)

    def test_changed_declared_input_changes_key(self):
        k1 = self.key()[0]
        self.w("data/in1.txt", "two")
        self.assertNotEqual(k1, self.key()[0])

    def test_new_file_in_declared_dir_changes_key(self):
        k1 = self.key()[0]
        self.w("data/in2.txt", "new")
        self.assertNotEqual(k1, self.key()[0])

    def test_renamed_file_in_declared_dir_changes_key(self):
        k1 = self.key()[0]
        os.rename(os.path.join(self.root, "data", "in1.txt"), os.path.join(self.root, "data", "in1b.txt"))
        self.assertNotEqual(k1, self.key()[0])

    def test_undeclared_file_does_not_change_key(self):
        k1 = self.key()[0]
        self.w("other.txt", "changed")
        self.assertEqual(k1, self.key()[0])

    def test_changed_script_bytes_change_key(self):
        k1 = self.key()[0]
        self.w("tests/test_a.sh", "#!/bin/sh\nexit 1\n")
        self.assertNotEqual(k1, self.key()[0])

    def test_tool_version_changes_key(self):
        k1 = self.key()[0]
        self.assertNotEqual(k1, self.key(tvfn=lambda r: "fake-2.0")[0])

    def test_mutant_set_changes_key(self):
        m = json.loads(json.dumps(self.map))
        m["units"]["tests/test_a.sh"]["mutants"] = ["other.txt"]
        k0 = self.key()[0]
        k1 = self.key(imap=m)[0]
        self.assertNotEqual(k0, k1)  # declaring a mutant set is part of the key
        self.w("other.txt", "mutated")
        self.assertNotEqual(k1, self.key(imap=m)[0])  # and so is the mutant's content

    def test_unknown_unit_uses_whole_repo_fallback(self):
        k, basis = self.key("tests/test_b.sh")
        self.assertEqual(basis, "fallback-whole-repo")
        self.w("other.txt", "changed")  # ANY repo file moves a fallback key
        self.assertNotEqual(k, self.key("tests/test_b.sh")[0])

    def test_declared_basis(self):
        self.assertEqual(self.key()[1], "declared")

    def test_null_inputs_is_unknown_no_key(self):
        self.assertEqual(self.key("tests/test_unk.sh"), (None, "unknown:inputs-undeclared"))

    def test_path_escaping_root_is_unknown(self):
        k, basis = self.key("tests/test_esc.sh")
        self.assertIsNone(k)
        self.assertTrue(basis.startswith("unknown"))

    def test_unknown_tool_version_is_unknown(self):
        k, basis = self.key(tvfn=lambda r: None)
        self.assertIsNone(k)
        self.assertTrue(basis.startswith("unknown"))

    def test_missing_script_is_unknown(self):
        k, basis = self.ad().compute_key(self.unit("tests/test_gone.sh"))
        self.assertIsNone(k)


class Shadow(Base):
    def test_off_writes_nothing(self):
        ad = A.make_adapter("off", self.root, self.cache, self.out, tool_version_fn=tv)
        u = self.unit("tests/test_a.sh")
        ad.before_unit(u); ad.after_unit(u, "PASS", "", "s")
        self.assertEqual(ad.finish(lambda s: None), None)
        self.assertEqual(ad.fail_rc(0), 0)
        self.assertFalse(os.path.exists(self.cache))
        self.assertFalse(os.path.exists(os.path.join(self.out, "cache_adapter.jsonl")))

    def test_use_mode_is_refused(self):
        with self.assertRaises(ValueError):
            A.make_adapter("use", self.root, self.cache, self.out)
        with self.assertRaises(ValueError):
            A.make_adapter("bogus", self.root, self.cache, self.out)

    def test_miss_then_would_hit(self):
        a1 = self.ad()
        self.run_unit(a1, "tests/test_a.sh")
        r1 = self.report(a1)
        self.assertEqual(r1[0]["prediction"], "would-miss")
        a2 = self.ad()
        self.run_unit(a2, "tests/test_a.sh")
        r2 = self.report(a2)
        self.assertEqual(r2[0]["prediction"], "would-hit")
        self.assertEqual(r2[0]["cached_verdict"], "PASS")

    def test_input_change_is_miss(self):
        self.run_unit(self.ad(), "tests/test_a.sh")
        self.w("data/in1.txt", "changed")
        a = self.ad(); self.run_unit(a, "tests/test_a.sh")
        self.assertEqual(self.report(a)[0]["prediction"], "would-miss")

    def test_unknown_inputs_always_miss_even_if_stored(self):
        for _ in range(2):
            a = self.ad(); self.run_unit(a, "tests/test_unk.sh")
            r = self.report(a)[0]
            self.assertEqual(r["prediction"], "would-miss")
            self.assertTrue(r["basis"].startswith("unknown"))

    def test_shadow_never_changes_rc_even_on_disagreement(self):
        self.run_unit(self.ad(), "tests/test_a.sh", "PASS")
        a = self.ad("shadow"); self.run_unit(a, "tests/test_a.sh", "FAIL")
        r = self.report(a)[0]
        self.assertEqual(r["prediction"], "would-hit")
        self.assertIs(r["agree"], False)  # recorded, but...
        for rc in (0, 1, 4, 7, 10):
            self.assertEqual(a.fail_rc(rc), rc)  # ...the result code is untouched

    def test_only_pass_fail_are_stored(self):
        a = self.ad()
        for v in ("SKIP", "ERROR", "TIMEOUT", "SKIPPED-heavy"):
            self.run_unit(a, "tests/test_a.sh", v)
        self.assertFalse(os.path.exists(os.path.join(self.cache, "chain.jsonl")) and open(os.path.join(self.cache, "chain.jsonl")).read().strip())

    def test_adapter_error_never_changes_rc_in_shadow(self):
        def boom(r):
            raise RuntimeError("boom")
        a = self.ad("shadow", tvfn=boom)
        self.run_unit(a, "tests/test_a.sh")
        self.assertEqual(a.fail_rc(0), 0)
        self.assertEqual(a.fail_rc(1), 1)
        rep = self.report(a)
        self.assertTrue(any("adapter_error" in x for x in rep))  # the fault is recorded, not raised
        r = [x for x in rep if "unit" in x][0]
        self.assertEqual(r["prediction"], "would-miss")


class Verify(Base):
    def test_agreement_keeps_rc(self):
        self.run_unit(self.ad("verify"), "tests/test_a.sh", "PASS")
        a = self.ad("verify"); self.run_unit(a, "tests/test_a.sh", "PASS")
        self.assertIs(self.report(a)[0]["agree"], True)
        self.assertEqual(a.fail_rc(0), 0)

    def test_disagreement_fails_the_run(self):
        self.run_unit(self.ad("verify"), "tests/test_a.sh", "PASS")
        a = self.ad("verify"); self.run_unit(a, "tests/test_a.sh", "FAIL")
        self.assertIs(self.report(a)[0]["agree"], False)
        self.assertEqual(a.fail_rc(0), 1)
        self.assertEqual(a.fail_rc(4), 1)

    def test_disagreement_does_not_overwrite_the_cached_entry(self):
        self.run_unit(self.ad("verify"), "tests/test_a.sh", "PASS")
        a = self.ad("verify"); self.run_unit(a, "tests/test_a.sh", "FAIL")
        a3 = self.ad("shadow"); self.run_unit(a3, "tests/test_a.sh", "PASS")
        self.assertEqual(self.report(a3)[0]["cached_verdict"], "PASS")

    def test_miss_is_not_a_failure(self):
        a = self.ad("verify"); self.run_unit(a, "tests/test_a.sh")
        self.assertEqual(a.fail_rc(0), 0)

    def test_fresh_skip_on_hit_is_incomparable_not_failure(self):
        self.run_unit(self.ad("verify"), "tests/test_a.sh", "PASS")
        a = self.ad("verify"); self.run_unit(a, "tests/test_a.sh", "SKIP")
        r = self.report(a)[0]
        self.assertIsNone(r["agree"])
        self.assertEqual(a.fail_rc(0), 0)

    def test_adapter_error_fails_verify(self):
        def boom(r):
            raise RuntimeError("boom")
        a = self.ad("verify", tvfn=boom); self.run_unit(a, "tests/test_a.sh")
        self.assertEqual(a.fail_rc(0), 1)


class Chain(Base):
    def seed(self):
        a = self.ad()
        for r in ("tests/test_a.sh", "tests/test_b.sh"):
            self.run_unit(a, r)
        self.w("data/in1.txt", "v2"); self.run_unit(self.ad(), "tests/test_a.sh")
        return os.path.join(self.cache, "chain.jsonl")

    def lines(self, p):
        with open(p) as fh:
            return fh.read().splitlines()

    def test_intact_chain_verifies(self):
        p = self.seed()
        ok, why = A.verify_chain(self.cache)
        self.assertTrue(ok, why)
        self.assertEqual(len(self.lines(p)), 3)

    def assert_tampered(self, p, new_lines):
        self.w("data/in1.txt", "one")  # the unit's key is the one of the FIRST stored entry, so a trusted partial chain would answer a hit
        with open(p, "w") as fh:
            fh.write("\n".join(new_lines) + ("\n" if new_lines else ""))
        ok, why = A.verify_chain(self.cache)
        self.assertFalse(ok)
        # shadow: store ignored (miss, noted), rc untouched; verify: run fails
        a = self.ad("shadow"); self.run_unit(a, "tests/test_a.sh")
        r = self.report(a)
        self.assertEqual(r[0]["prediction"], "would-miss")
        self.assertEqual(a.fail_rc(0), 0)
        self.assertIn("store_tampered", json.dumps(r))
        v = self.ad("verify"); self.run_unit(v, "tests/test_a.sh")
        self.assertEqual(v.fail_rc(0), 1)

    def test_modified_entry(self):
        p = self.seed(); L = self.lines(p)
        d = json.loads(L[0]); d["verdict"] = "FAIL" if d["verdict"] == "PASS" else "PASS"
        self.assert_tampered(p, [json.dumps(d)] + L[1:])

    def test_deleted_middle_entry(self):
        p = self.seed(); L = self.lines(p)
        self.assert_tampered(p, [L[0], L[2]])

    def test_reordered_entries(self):
        p = self.seed(); L = self.lines(p)
        self.assert_tampered(p, [L[1], L[0], L[2]])

    def test_truncated_tail(self):
        p = self.seed(); L = self.lines(p)
        self.assert_tampered(p, L[:2])

    def test_garbage_line(self):
        p = self.seed(); L = self.lines(p)
        self.assert_tampered(p, L + ["not json"])

    def test_forged_pass_for_a_new_key_without_chain(self):
        p = self.seed(); L = self.lines(p)
        d = json.loads(L[-1]); d["key"] = "f" * 64; d["verdict"] = "PASS"
        self.assert_tampered(p, L[:-1] + [json.dumps(d)])


if __name__ == "__main__":
    unittest.main(verbosity=1)
