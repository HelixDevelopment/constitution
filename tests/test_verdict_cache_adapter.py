#!/usr/bin/env python3
# tests/test_verdict_cache_adapter.py -- unit tests of scripts/full_suite/verdict_cache_adapter.py (CON-PENDING-CACHE-ADAPTER).
# Oracle: SPECIFIED (the PR text and docs/guides/full_suite_verdict_cache_adapter.md): the adapter, in shadow and verify mode, never
# changes the run's result; keys depend only on declared inputs; unknown inputs always miss; the store is a hash chain.
# EVIDENCE CLASS  gate-logic only (section 11.4.289): the units are fake files under a mktemp root. EXIT 0 all pass, 1 any failure.
# The module under test is read from $ADAPTER_PATH when set (the paired mutation test points it at a mutated copy).
import fcntl, importlib.util, json, multiprocessing, os, shutil, stat, subprocess, sys, tempfile, threading, time, unittest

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
        self.fsyncs = []
        A._fsync = lambda fd: self.fsyncs.append(fd)  # P2: no disk wait in the unit test; the count is asserted where it matters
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
        ad.seal(True)  # N1: the engine seals after the end-of-run identity comparison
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


class Seal(Base):  # N1: nothing reaches the cross-run store before seal(True)
    def test_nothing_is_stored_before_seal(self):
        a = self.ad(); u = self.unit("tests/test_a.sh")
        a.before_unit(u); a.after_unit(u, "PASS", "", "s")
        self.assertFalse(os.path.exists(os.path.join(self.cache, "chain.jsonl")))
        a.seal(True)
        self.assertEqual(len(A._read_chain(self.cache)[0]), 1)

    def test_unclean_seal_discards_and_says_so(self):
        a = self.ad(); u = self.unit("tests/test_a.sh")
        a.before_unit(u); a.after_unit(u, "PASS", "", "s")
        a.seal(False)
        self.assertFalse(os.path.exists(os.path.join(self.cache, "chain.jsonl")))
        self.assertEqual(a.discarded, 1)
        lines = []
        a.finish(lines.append)
        self.assertIn("discarded=1", lines[0])
        self.assertEqual(a.fail_rc(0), 0)  # shadow stays observation-only

    def test_a_later_seal_after_unclean_does_not_resurrect_entries(self):
        a = self.ad()
        u = self.unit("tests/test_a.sh")
        a.before_unit(u); a.after_unit(u, "PASS", "", "s")
        a.seal(False); a.seal(True)
        self.assertFalse(os.path.exists(os.path.join(self.cache, "chain.jsonl")))

    def test_seal_writes_a_batch_with_one_lock_and_two_fsyncs(self):  # P1: 300 entries must not cost 600 fsyncs
        a = self.ad()
        for i in range(300):
            u = self.unit("tests/test_a.sh"); u["id"] = f"tests/u{i}.sh"
            a.before_unit(u); a.after_unit(u, "PASS", "", "s")
        self.assertEqual(self.fsyncs, [])
        t0 = time.time(); a.seal(True); dt = time.time() - t0
        self.assertEqual(a.stored, 300)
        self.assertEqual(len(self.fsyncs), 2)  # the chain once, the head once
        self.assertLess(dt, 10.0)
        self.assertTrue(A.verify_chain(self.cache)[0])
        self.assertEqual(len(A._read_chain(self.cache)[0]), 300)

    def test_batch_skips_a_repeat_of_the_same_key_and_verdict(self):
        st = A.Store(self.cache)
        n = st.append_many([("a" * 64, "u1", "PASS", "s"), ("a" * 64, "u2", "PASS", "s"), ("a" * 64, "u3", "FAIL", "s")], "r")
        self.assertEqual(n, 2)
        self.assertTrue(A.verify_chain(self.cache)[0])

    def test_interrupt_while_the_store_is_written_stops_seal_and_does_not_raise(self):  # P1
        a = self.ad(); u = self.unit("tests/test_a.sh")
        a.before_unit(u); a.after_unit(u, "PASS", "", "s")
        def boom(batch, run_id):
            raise KeyboardInterrupt()
        a.store.append_many = boom
        self.assertEqual(a.seal(True), "interrupted")  # returns (does not raise) and tells the engine
        self.assertEqual(a.discarded, 1)
        self.assertEqual(a.stored, 0)
        lines = []
        a.finish(lines.append)
        self.assertIn("discarded=1", lines[0])
        self.assertEqual(a.fail_rc(0), 0)

    def test_lock_timeout_is_latched_once_per_run(self):  # N3
        os.makedirs(self.cache)
        fd = os.open(os.path.join(self.cache, "chain.lock"), os.O_RDWR | os.O_CREAT, 0o600)
        fcntl.flock(fd, fcntl.LOCK_EX)
        try:
            os.environ["HELIX_CACHE_LOCK_TIMEOUT_S"] = "0.6"
            a = self.ad()
            for i in range(5):
                u = self.unit("tests/test_a.sh"); u["id"] = f"tests/u{i}.sh"
                a.before_unit(u); a.after_unit(u, "PASS", "", "s")
            t0 = time.time(); a.seal(True); dt = time.time() - t0
            self.assertLess(dt, 3.0)  # one timeout (0.6 s), not five
            self.assertIn("lock timeout", a.store.fault or "")
            self.assertEqual(a.stored, 0)
            self.assertEqual(a.discarded, 5)  # the whole batch is accounted for (review r3 P6): stored + discarded = buffered
        finally:
            os.environ.pop("HELIX_CACHE_LOCK_TIMEOUT_S", None)
            os.close(fd)


class BatchCrash(Base):
    """Round-4 Q1/Q2/Q3/Q4/Q5 (CON-PENDING-CACHE-ADAPTER): a stop anywhere in a batch of 2+ entries must leave a store that is OK
    (never TAMPERED, never a false PASS), and the next writer finishes it. Oracle: SPECIFIED (the guide: a stop between the chain
    write and the head write is recoverable)."""
    K = [c * 64 for c in "abc"]

    def batch(self, ks=None):
        return [(k, "u" + k[0], "PASS", "s") for k in (ks or self.K)]

    def stop_at(self, name, exc=KeyboardInterrupt):
        """Make the n-th disk step raise: 'chain-fsync' (after the chain bytes are written) or 'head' (before the head replace)."""
        if name == "chain-fsync":
            def f(fd):
                if os.readlink(f"/proc/self/fd/{fd}").endswith("chain.jsonl"):
                    raise exc()
            A._fsync = f
        else:
            def w(self_, seq, h):
                raise exc()
            self._orig_wh = A.Store._write_head
            A.Store._write_head = w
            self.addCleanup(lambda: setattr(A.Store, "_write_head", self._orig_wh))

    def assertRecovers(self, n_in_chain):
        if hasattr(self, "_orig_wh"):
            A.Store._write_head = self._orig_wh  # the stop is over: the next run's writer is a healthy one
        A._fsync = lambda fd: None
        ok, why = A.verify_chain(self.cache)
        self.assertTrue(ok, why)                                         # Q1: not TAMPERED
        self.assertEqual(len(A._read_chain(self.cache)[0]), n_in_chain)
        st = A.Store(self.cache)
        self.assertTrue(st.ok, st.why)                                    # a later run's store is usable, so shadow/verify do not fail
        self.assertTrue(st.append_many(self.batch(["d" * 64]), "r2") == 1)  # the next writer finishes the interrupted batch
        self.assertTrue(A.verify_chain(self.cache)[0])
        self.assertEqual(len(A._read_chain(self.cache)[0]), n_in_chain + 1)
        self.assertEqual(open(os.path.join(self.cache, "chain.head")).read().split()[0], str(n_in_chain + 1))

    def test_stop_after_chain_write_before_head_batch_of_3(self):  # Q1 route 1
        self.stop_at("chain-fsync")
        with self.assertRaises(KeyboardInterrupt):
            A.Store(self.cache).append_many(self.batch(), "r")
        A._fsync = lambda fd: None
        self.assertRecovers(3)

    def test_stop_between_the_two_writes_batch_of_3(self):
        self.stop_at("head")
        with self.assertRaises(KeyboardInterrupt):
            A.Store(self.cache).append_many(self.batch(), "r")
        self.assertRecovers(3)

    def test_stop_after_a_committed_batch_then_another_batch_is_cut(self):
        st = A.Store(self.cache)
        self.assertEqual(st.append_many(self.batch(["x" * 64, "y" * 64]), "r0"), 2)
        self.stop_at("head")
        with self.assertRaises(KeyboardInterrupt):
            A.Store(self.cache).append_many(self.batch(), "r")
        self.assertRecovers(5)

    def test_torn_batch_two_whole_lines_and_a_torn_third_is_recoverable(self):  # a crash mid-write
        self.stop_at("head")
        with self.assertRaises(KeyboardInterrupt):
            A.Store(self.cache).append_many(self.batch(), "r")
        p = os.path.join(self.cache, "chain.jsonl")
        raw = open(p, "rb").read().split(b"\n")
        open(p, "wb").write(raw[0] + b"\n" + raw[1] + b"\n" + raw[2][:20])  # entries 1,2 whole, 3 torn
        self.assertRecovers(2)

    def test_write_fault_part_way_is_not_tampering(self):  # Q1 route 3 (a disk error after some lines)
        self.stop_at("head", exc=OSError)
        self.assertEqual(A.Store(self.cache).append_many(self.batch(), "r"), 0)
        self.assertRecovers(3)

    def test_unlocked_reader_during_a_slow_batch_sees_no_tampering(self):  # Q1 route 2
        gate, inside = threading.Event(), threading.Event()
        def slow(fd):
            if os.readlink(f"/proc/self/fd/{fd}").endswith("chain.jsonl"):
                inside.set(); gate.wait(10)
        A._fsync = slow
        t = threading.Thread(target=lambda: A.Store(self.cache).append_many(self.batch(), "r")); t.start()
        try:
            self.assertTrue(inside.wait(10))
            t0 = time.time()
            ok, why = A.verify_chain(self.cache)  # the writer is between its chain write and its head write
            st = A.Store(self.cache)
            self.assertTrue(ok, why)
            self.assertTrue(st.ok, st.why)
        finally:
            gate.set(); t.join(20)
        self.assertTrue(A.verify_chain(self.cache)[0])

    def test_tail_must_be_a_prefix_of_one_batch_starting_at_its_first_entry(self):  # F3b kept: a stray or rolled-back tail is refused
        A.Store(self.cache).append_many(self.batch(), "r")
        L = open(os.path.join(self.cache, "chain.jsonl")).read().splitlines()
        h = lambda i: json.loads(L[i])["hash"]
        self.wr("chain.head", "1 " + h(0) + "\n")  # head rolled back into the middle of the batch: tail = entries 2,3 (do not start at 1)
        self.assertFalse(A.verify_chain(self.cache)[0])
        self.wr("chain.head", "2 " + h(1) + "\n")  # tail = entry 3 only, which is entry 3 of 3: not a first entry
        self.assertFalse(A.verify_chain(self.cache)[0])
        self.wr("chain.head", "0 " + A.GENESIS + "\n")  # nothing committed, a whole batch in the chain: the batch itself is a valid tail
        self.assertTrue(A.verify_chain(self.cache)[0])

    def test_a_forged_entry_beyond_the_batch_size_is_tampering(self):  # the tail may not be longer than its own batch
        A.Store(self.cache).append_many(self.batch(["a" * 64, "b" * 64]), "r")
        es = A._read_chain(self.cache)[0]
        bid = es[-1]["batch"][0]
        body = {"seq": 3, "prev": es[-1]["hash"], "key": "c" * 64, "unit": "u", "verdict": "PASS", "log_sha256": "s", "run_id": "r",
                "batch": [bid, 3, 2]}
        body["hash"] = A._entry_hash(es[-1]["hash"], {k: v for k, v in body.items() if k != "hash"})
        with open(os.path.join(self.cache, "chain.jsonl"), "a") as fh:
            fh.write(json.dumps(body, sort_keys=True) + "\n")
        self.wr("chain.head", "0 " + A.GENESIS + "\n")
        self.assertFalse(A.verify_chain(self.cache)[0])

    def test_a_tail_mixing_two_batch_ids_is_tampering(self):  # indices and size look right, the ids differ
        prev, lines = A.GENESIS, []
        for i, bid in enumerate(("aaaaaaaaaaaa", "bbbbbbbbbbbb"), 1):
            body = {"seq": i, "prev": prev, "key": str(i) * 64, "unit": "u", "verdict": "PASS", "log_sha256": "s", "run_id": "r",
                    "batch": [bid, i, 2]}
            body["hash"] = prev = A._entry_hash(prev, {k: v for k, v in body.items() if k != "hash"})
            lines.append(json.dumps(body, sort_keys=True) + "\n")
        os.makedirs(self.cache)
        with open(os.path.join(self.cache, "chain.jsonl"), "w") as fh:
            fh.writelines(lines)
        self.wr("chain.head", "0 " + A.GENESIS + "\n")
        self.assertFalse(A.verify_chain(self.cache)[0])

    def test_two_batches_past_the_head_are_tampering(self):
        st = A.Store(self.cache)
        st.append_many(self.batch(["a" * 64]), "r"); st.append_many(self.batch(["b" * 64]), "r")
        L = open(os.path.join(self.cache, "chain.jsonl")).read().splitlines()
        self.wr("chain.head", "0 " + A.GENESIS + "\n")
        self.assertFalse(A.verify_chain(self.cache)[0])

    def test_chain_is_fsynced_before_the_head_is_written(self):  # Q5: head-before-chain survived the suite
        order = []
        A._fsync = lambda fd: order.append(os.path.basename(os.readlink(f"/proc/self/fd/{fd}")))
        A.Store(self.cache).append_many(self.batch(), "r")
        self.assertEqual(order, ["chain.jsonl", "chain.head.tmp"])

    def test_every_buffered_entry_is_stored_or_discarded_on_any_write_fault(self):  # Q3
        self.stop_at("head", exc=OSError)
        a = self.ad()
        for i in range(5):
            u = self.unit("tests/test_a.sh"); u["id"] = f"tests/u{i}.sh"
            a.before_unit(u); a.after_unit(u, "PASS", "", "s")
        a.seal(True)
        self.assertEqual(a.stored + a.discarded, 5)

    def test_interrupted_seal_wording_does_not_claim_the_entries_are_gone(self):  # Q4
        a = self.ad(); u = self.unit("tests/test_a.sh"); a.before_unit(u); a.after_unit(u, "PASS", "", "s")
        def boom(batch, run_id):
            raise KeyboardInterrupt()
        a.store.append_many = boom
        a.seal(True)
        recs = [json.loads(l) for l in open(os.path.join(self.out, "cache_adapter.jsonl")) if '"seal"' in l]
        self.assertNotIn("dropped", recs[-1]["why"])
        self.assertIn("next writer", recs[-1]["why"])

    def wr(self, name, text):
        with open(os.path.join(self.cache, name), "w") as fh:
            fh.write(text)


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


class Round1Review(Base):
    """PR 165 review round 1 (R2, R3, R5). Oracle: SPECIFIED (the guide): a stop is recoverable, a forged head or a store found
    tampered is never trusted, a failed head write leaves the Store usable, a timeout from the environment is always bounded."""

    K = BatchCrash.K
    batch = BatchCrash.batch
    stop_at = BatchCrash.stop_at
    assertRecovers = BatchCrash.assertRecovers

    def test_two_stops_in_a_row_leave_a_recoverable_store(self):  # RD: the interrupted batch is finished before the next append
        self.stop_at("head")
        with self.assertRaises(KeyboardInterrupt):
            A.Store(self.cache).append_many(self.batch(), "r1")
        with self.assertRaises(KeyboardInterrupt):  # the next run is stopped in the same window (finishing the head, or its own)
            A.Store(self.cache).append_many(self.batch(["d" * 64, "e" * 64]), "r2")
        self.assertRecovers(3)

    def test_forged_head_hash_with_a_valid_batch_tail_is_tampering(self):  # RI
        st = A.Store(self.cache)
        self.assertEqual(st.append_many(self.batch(["a" * 64, "b" * 64]), "r1"), 2)
        self.assertEqual(st.append_many(self.batch(["c" * 64, "d" * 64]), "r2"), 2)
        with open(os.path.join(self.cache, "chain.head"), "w") as fh:
            fh.write("2 " + "f" * 64 + "\n")  # right count, forged hash, a whole valid batch after it
        self.assertFalse(A.verify_chain(self.cache)[0])

    def test_head_zero_with_a_forged_hash_is_tampering(self):  # RI at the start of the chain
        st = A.Store(self.cache)
        self.assertEqual(st.append_many(self.batch(["a" * 64, "b" * 64]), "r1"), 2)
        with open(os.path.join(self.cache, "chain.head"), "w") as fh:
            fh.write("0 " + "f" * 64 + "\n")
        self.assertFalse(A.verify_chain(self.cache)[0])

    def test_store_found_tampered_under_the_lock_is_latched_and_verify_fails(self):  # RK
        a0 = self.ad("verify"); self.run_unit(a0, "tests/test_a.sh"); a0.seal(True)
        a = self.ad("verify"); u = self.unit("tests/test_a.sh")
        a.before_unit(u)
        self.assertTrue(a.store.ok)
        open(os.path.join(self.cache, "chain.jsonl"), "wb").close()  # the chain is truncated while this run is going
        a.after_unit(u, "PASS", "", "s"); a.seal(True)
        self.assertFalse(a.store.ok)
        self.assertIsNotNone(a.verify_failure())
        self.assertEqual(a.fail_rc(0), 1)

    def test_a_failed_head_write_leaves_the_same_store_usable(self):  # R3
        st = A.Store(self.cache)
        self.assertEqual(st.append_many(self.batch(["z" * 64]), "r0"), 1)  # a head exists, so the next append may take the fast path
        self.stop_at("head", exc=OSError)
        self.assertEqual(st.append_many(self.batch(["a" * 64, "b" * 64]), "r1"), 0)
        A.Store._write_head = self._orig_wh
        self.assertEqual(st.append_many(self.batch(["c" * 64]), "r2"), 1)  # the SAME Store object, no duplicate sequence number
        ok, why = A.verify_chain(self.cache)
        self.assertTrue(ok, why)
        seqs = [e["seq"] for e in A._read_chain(self.cache)[0]]
        self.assertEqual(seqs, list(range(1, len(seqs) + 1)))

    def test_bad_lock_timeouts_from_the_environment_are_bounded(self):  # R5
        try:
            for bad in ("nan", "NaN", "inf", "-inf", "-5", "abc", ""):
                os.environ["HELIX_CACHE_LOCK_TIMEOUT_S"] = bad
                self.assertEqual(self.ad().store.lock_timeout_s, 10.0, bad)
            os.environ["HELIX_CACHE_LOCK_TIMEOUT_S"] = "2.5"
            self.assertEqual(self.ad().store.lock_timeout_s, 2.5)
        finally:
            os.environ.pop("HELIX_CACHE_LOCK_TIMEOUT_S", None)
        for bad in (float("nan"), float("inf"), -1.0):
            self.assertEqual(A.Store(self.cache, bad).lock_timeout_s, 10.0)


class KeyCompleteness(Base):
    """Review F4: every change of an input the unit can see must move the key, or the key must be UNKNOWN."""
    def mk(self, ins, **extra):
        m = {"schema": 1, "units": {"tests/test_a.sh": dict({"inputs": ins}, **extra)}}
        return self.ad(imap=m)

    def key(self, ins, **extra):
        return self.mk(ins, **extra).compute_key(self.unit("tests/test_a.sh"))

    def test_symlink_target_content_change_moves_key(self):
        os.symlink("in1.txt", os.path.join(self.root, "data", "lnk"))
        k1 = self.key(["data/lnk"])[0]
        self.assertIsNotNone(k1)
        self.w("data/in1.txt", "changed")
        self.assertNotEqual(k1, self.key(["data/lnk"])[0])

    def test_symlink_to_dir_inside_declared_dir_moves_key(self):
        os.makedirs(os.path.join(self.root, "d1")); os.makedirs(os.path.join(self.root, "d2"))
        self.w("d1/f", "1"); self.w("d2/f", "2")
        os.symlink("../d1", os.path.join(self.root, "data", "dl"))
        k1 = self.key(["data/"])[0]
        self.w("d1/f", "1b")
        k2 = self.key(["data/"])[0]
        self.assertNotEqual(k1, k2)
        os.unlink(os.path.join(self.root, "data", "dl")); os.symlink("../d2", os.path.join(self.root, "data", "dl"))
        self.assertNotEqual(k2, self.key(["data/"])[0])

    def test_symlink_escaping_root_is_unknown(self):  # R1
        os.symlink(self.tmp, os.path.join(self.root, "data", "out"))
        k, basis = self.key(["data/"])
        self.assertIsNone(k)
        self.assertIn("outside the root", basis)

    def test_dangling_symlink_is_unknown(self):
        os.symlink("nowhere", os.path.join(self.root, "data", "dang"))
        self.assertIsNone(self.key(["data/"])[0])

    def test_symlink_cycle_is_unknown(self):
        os.symlink("b", os.path.join(self.root, "data", "a")); os.symlink("a", os.path.join(self.root, "data", "b"))
        self.assertIsNone(self.key(["data/"])[0])

    def test_unreadable_subdirectory_is_unknown(self):
        sub = os.path.join(self.root, "data", "sub"); os.makedirs(sub); self.w("data/sub/f", "x")
        os.chmod(sub, 0)
        try:
            if os.access(sub, os.R_OK):
                self.skipTest("running as a user that ignores directory modes")
            k, basis = self.key(["data/"])
            self.assertIsNone(k)
            self.assertIn("unreadable", basis)
        finally:
            os.chmod(sub, 0o700)

    def test_nonexistent_declared_input_is_unknown(self):
        k, basis = self.key(["data/typo.txt"])
        self.assertIsNone(k)
        self.assertIn("missing", basis)

    def test_exec_bit_moves_key_declared_and_fallback(self):
        k1 = self.key(["data/in1.txt"])[0]
        f1 = self.ad().compute_key(self.unit("tests/test_b.sh"))[0]
        os.chmod(os.path.join(self.root, "data", "in1.txt"), 0o755)
        os.chmod(os.path.join(self.root, "other.txt"), 0o755)
        self.assertNotEqual(k1, self.key(["data/in1.txt"])[0])
        self.assertNotEqual(f1, self.ad().compute_key(self.unit("tests/test_b.sh"))[0])

    def test_empty_directory_added_moves_key(self):
        k1 = self.key(["data/"])[0]
        os.makedirs(os.path.join(self.root, "data", "emptydir"))
        self.assertNotEqual(k1, self.key(["data/"])[0])

    def test_mutants_given_as_string_is_unknown(self):
        k, basis = self.key(["data/"], mutants="other.txt")
        self.assertIsNone(k)

    def test_script_symlink_target_change_moves_key(self):
        self.w("tests/real.sh", "#!/bin/sh\nexit 0\n")
        os.symlink("real.sh", os.path.join(self.root, "tests", "link.sh"))
        a = self.mk(["data/"])
        k1 = a.compute_key(self.unit("tests/link.sh"))[0]
        self.assertIsNotNone(k1)
        self.w("tests/real.sh", "#!/bin/sh\nexit 1\n")
        self.assertNotEqual(k1, a.compute_key(self.unit("tests/link.sh"))[0])

    def test_args_are_part_of_the_key(self):  # R3
        u1, u2 = self.unit("tests/test_a.sh"), dict(self.unit("tests/test_a.sh"), args=["--x"])
        a = self.ad()
        self.assertNotEqual(a.compute_key(u1)[0], a.compute_key(u2)[0])

    def test_unit_id_is_part_of_the_key(self):  # R4
        u1, u2 = self.unit("tests/test_a.sh"), dict(self.unit("tests/test_a.sh"), id="other-id")
        a = self.ad()
        self.assertNotEqual(a.compute_key(u1)[0], a.compute_key(u2)[0])

    def test_untracked_file_moves_a_fallback_key_in_a_git_root(self):  # R2
        subprocess.run(["git", "init", "-q", self.root], check=True)
        subprocess.run(["git", "-C", self.root, "add", "-A"], check=True)
        subprocess.run(["git", "-C", self.root, "-c", "user.email=a@b", "-c", "user.name=t", "commit", "-qm", "i"], check=True)
        a = self.ad()
        k1 = a.compute_key(self.unit("tests/test_b.sh"))[0]
        self.w("untracked_new.txt", "u")
        self.assertNotEqual(k1, self.ad().compute_key(self.unit("tests/test_b.sh"))[0])

    def test_unreadable_map_file_makes_every_unit_unknown(self):  # R7
        os.makedirs(os.path.join(self.root, "config"))
        self.w("config/gate_inputs_map.json", "{not json")
        a = A.make_adapter("shadow", self.root, self.cache, self.out, tool_version_fn=tv)
        k, basis = a.compute_key(self.unit("tests/test_b.sh"))
        self.assertIsNone(k)
        self.assertIn("map-unreadable", basis)

    def test_key_is_taken_before_the_unit_runs(self):  # R8
        a = self.ad()
        u = self.unit("tests/test_a.sh")
        before = a.compute_key(u)[0]
        a.before_unit(u)
        self.w("data/in1.txt", "the unit changed its own input")
        a.after_unit(u, "PASS", "", "s")
        a.seal(True)
        self.assertEqual(a.store.latest[before]["key"], before)
        self.assertIn(before, a.store.latest)


def _appender(args):
    cache, n, tag = args
    A._fsync = lambda fd: None  # P2: the child may not inherit the patch of Base.setUp (start method); the chain logic is what is under test
    st = None
    for i in range(n):
        st = A.Store(cache, lock_timeout_s=300.0)  # N2: slow fsync must not turn the documented bounded timeout into a lost entry
        st.append(f"{tag}-{i:03d}".ljust(64, "0"), f"u{tag}{i}", "PASS", "s", "r")
    return True


class Robustness(Base):
    def rd(self, n):
        with open(os.path.join(self.cache, n)) as fh:
            return fh.read()

    def wr(self, n, text):
        with open(os.path.join(self.cache, n), "w") as fh:
            fh.write(text)

    def test_concurrent_processes_keep_one_valid_chain(self):  # R5: no file lock => interleaved appends break the chain
        procs = [multiprocessing.Process(target=_appender, args=((self.cache, 15, t),)) for t in "abcd"]
        for p in procs: p.start()
        for p in procs: p.join(120)
        ok, why = A.verify_chain(self.cache)
        self.assertTrue(ok, why)
        self.assertEqual(len(A._read_chain(self.cache)[0]), 60)

    def test_interrupted_append_is_recoverable_not_tampered(self):  # F3
        st = A.Store(self.cache)
        st.append("a" * 64, "u1", "PASS", "s", "r")
        head = self.rd("chain.head")
        st.append("b" * 64, "u2", "PASS", "s", "r")
        self.wr("chain.head", head)  # the stop landed between the chain append and the head replace
        ok, why = A.verify_chain(self.cache)
        self.assertTrue(ok, why)
        a = self.ad("verify"); self.run_unit(a, "tests/test_a.sh")
        self.assertIsNone(a.verify_failure())
        self.assertTrue(a.store.ok)
        a.store.append("c" * 64, "u3", "PASS", "s", "r")  # the next writer repairs the head
        self.assertTrue(A.verify_chain(self.cache)[0])
        self.assertEqual(len(A._read_chain(self.cache)[0]), 4 if a.store.latest.get(a.compute_key(self.unit("tests/test_a.sh"))[0]) else 3)

    def test_two_entries_past_the_head_is_still_tampering(self):
        st = A.Store(self.cache)
        for k in "abc":
            st.append(k * 64, "u", "PASS", "s", "r")
        hp = os.path.join(self.cache, "chain.head")
        L = self.rd("chain.jsonl").splitlines()
        self.wr("chain.head", "1 " + json.loads(L[0])["hash"] + "\n")
        self.assertFalse(A.verify_chain(self.cache)[0])

    def test_unterminated_last_line_is_in_flight_not_tampering(self):
        st = A.Store(self.cache)
        st.append("a" * 64, "u1", "PASS", "s", "r")
        with open(os.path.join(self.cache, "chain.jsonl"), "a") as fh:
            fh.write('{"seq": 2, "prev": "x"')  # a writer is mid-write
        self.assertTrue(A.verify_chain(self.cache)[0])
        st2 = A.Store(self.cache)
        self.assertTrue(st2.append("b" * 64, "u2", "PASS", "s", "r"))  # the writer under the lock cuts the torn tail
        self.assertTrue(A.verify_chain(self.cache)[0])
        self.assertEqual(len(A._read_chain(self.cache)[0]), 2)

    def test_unlocked_readers_never_see_a_false_tamper(self):  # F3
        stop = []
        bad = []
        def writer():
            st = A.Store(self.cache)
            for i in range(60):
                st.append(f"w{i:03d}".ljust(64, "0"), "u", "PASS", "s", "r")
            stop.append(1)
        t = threading.Thread(target=writer); t.start()
        while not stop:
            ok, why = A.verify_chain(self.cache)
            if not ok:
                bad.append(why)
        t.join()
        self.assertEqual(bad, [])

    def test_agreeing_rerun_does_not_grow_the_store(self):  # F5
        for _ in range(3):
            a = self.ad(); self.run_unit(a, "tests/test_a.sh")
        self.assertEqual(len(A._read_chain(self.cache)[0]), 1)
        a = self.ad(); self.run_unit(a, "tests/test_a.sh", "FAIL")  # a changed verdict for the same key IS recorded... but a verify disagreement is not
        self.assertEqual(len(A._read_chain(self.cache)[0]), 1)

    def test_append_does_not_reread_the_chain(self):  # F5: O(1) append
        st = A.Store(self.cache)
        st.append("a" * 64, "u", "PASS", "s", "r")
        calls = []
        orig = A._read_chain
        A._read_chain = lambda d: (calls.append(1), orig(d))[1]
        try:
            for i in range(20):
                st.append(f"n{i:03d}".ljust(64, "0"), "u", "PASS", "s", "r")
        finally:
            A._read_chain = orig
        self.assertEqual(calls, [])
        self.assertTrue(A.verify_chain(self.cache)[0])

    # ---- F2: shadow never aborts, hangs or changes a run
    def test_unreadable_chain_file_is_a_recorded_fault_not_a_traceback(self):
        os.makedirs(self.cache)
        os.makedirs(os.path.join(self.cache, "chain.jsonl"))  # a directory where the chain should be
        a = self.ad("shadow"); self.run_unit(a, "tests/test_a.sh")
        self.assertFalse(a.store.ok)
        self.assertEqual(a.fail_rc(0), 0)
        v = self.ad("verify"); self.run_unit(v, "tests/test_a.sh")
        self.assertEqual(v.fail_rc(0), 1)

    def test_unwritable_report_never_raises_and_fails_only_verify(self):
        os.makedirs(os.path.join(self.out, "cache_adapter.jsonl"))
        for mode, want in (("shadow", 0), ("verify", 1)):
            a = self.ad(mode); self.run_unit(a, "tests/test_a.sh")
            lines = []
            a.finish(lines.append)
            self.assertTrue(lines)
            self.assertEqual(a.fail_rc(0), want)

    def test_unwritable_store_dir_is_a_recorded_fault_not_an_exception(self):
        os.makedirs(self.cache)
        a = self.ad("shadow")
        os.chmod(self.cache, 0o500)  # the store directory becomes read-only after the adapter was built
        try:
            if os.access(self.cache, os.W_OK):
                self.skipTest("directory permissions are not enforced for this user")
            self.run_unit(a, "tests/test_a.sh")  # must not raise
            self.assertTrue(a.store.fault)
            self.assertEqual(a.fail_rc(0), 0)
            v = self.ad("verify"); self.run_unit(v, "tests/test_a.sh")
            self.assertEqual(v.fail_rc(0), 1)
        finally:
            os.chmod(self.cache, 0o700)

    def test_held_lock_times_out_with_a_recorded_fault(self):
        os.makedirs(self.cache)
        fd = os.open(os.path.join(self.cache, "chain.lock"), os.O_RDWR | os.O_CREAT, 0o600)
        fcntl.flock(fd, fcntl.LOCK_EX)
        try:
            os.environ["HELIX_CACHE_LOCK_TIMEOUT_S"] = "0.5"
            a = self.ad("shadow"); t0 = time.time(); self.run_unit(a, "tests/test_a.sh")
            self.assertLess(time.time() - t0, 5)
            self.assertIn("lock timeout", a.store.fault or "")
            self.assertEqual(a.fail_rc(0), 0)
            v = self.ad("verify"); self.run_unit(v, "tests/test_a.sh")
            self.assertEqual(v.fail_rc(0), 1)
        finally:
            os.environ.pop("HELIX_CACHE_LOCK_TIMEOUT_S", None)
            os.close(fd)

    def test_verify_failure_is_decided_before_any_result_line(self):  # F1: verify_failure() is what the engine prints in RESULT
        self.run_unit(self.ad("verify"), "tests/test_a.sh", "PASS")
        a = self.ad("verify"); self.run_unit(a, "tests/test_a.sh", "FAIL")
        self.assertIn("differ", a.verify_failure())
        self.assertIsNone(self.ad("shadow").verify_failure())

    def test_constructor_fault_gives_a_null_adapter_that_says_why(self):
        bad = A.make_adapter("verify", self.root, self.cache, self.out, tool_version_fn=tv)
        self.assertTrue(bad.enabled)
        orig = A.CacheAdapter.__init__
        def boom(*a, **k): raise RuntimeError("ctor")
        A.CacheAdapter.__init__ = boom
        try:
            sh = A.make_adapter("shadow", self.root, self.cache, self.out)
            vf = A.make_adapter("verify", self.root, self.cache, self.out)
        finally:
            A.CacheAdapter.__init__ = orig
        self.assertIsNone(sh.verify_failure())
        self.assertIn("unavailable", vf.verify_failure())


class Affected(Base):  # S12: affected-set prediction, observation only (CON-PENDING-SPEED-S12)
    def predict(self, changed, rel="tests/test_a.sh", verdict="PASS", mode="shadow"):
        a = self.ad(mode)
        if changed is not None:
            a.set_changed(changed)
        self.run_unit(a, rel, verdict)
        return a, self.report(a)[0]

    def test_no_base_means_would_run(self):
        a, r = self.predict(None)
        self.assertNotIn("affected", r)  # feature not engaged without a base
        self.assertEqual(a.affected_prediction(self.unit("tests/test_a.sh")), ("would-run", "no-base"))

    def test_unrelated_change_is_would_skip(self):
        a, r = self.predict(["other.txt"])
        self.assertEqual(r["affected"], "would-skip")
        self.assertIs(r["affected_agree"], True)

    def test_change_inside_declared_dir_is_would_run(self):
        self.assertEqual(self.predict(["data/in1.txt"])[1]["affected"], "would-run")

    def test_prefix_lookalike_dir_is_not_inside(self):
        self.assertEqual(self.predict(["data2/x.txt"])[1]["affected"], "would-skip")

    def test_unit_script_change_is_would_run(self):
        r = self.predict(["tests/test_a.sh"])[1]
        self.assertEqual((r["affected"], r["affected_basis"]), ("would-run", "self-change"))

    def test_unit_without_map_entry_is_would_run(self):
        r = self.predict(["other.txt"], rel="tests/test_b.sh")[1]
        self.assertEqual((r["affected"], r["affected_basis"]), ("would-run", "inputs-unknown"))

    def test_undeclared_inputs_is_would_run(self):
        self.assertEqual(self.predict(["other.txt"], rel="tests/test_unk.sh")[1]["affected"], "would-run")

    def test_unreadable_map_is_would_run(self):
        a = self.ad("shadow", imap={"schema": 1, "units": {}})
        a.imap = None
        a.set_changed(["other.txt"])
        self.run_unit(a, "tests/test_a.sh")
        self.assertEqual(self.report(a)[0]["affected"], "would-run")

    def test_would_skip_with_fresh_fail_is_a_disagreement_shadow_keeps_rc(self):
        a, r = self.predict(["other.txt"], verdict="FAIL")
        self.assertIs(r["affected_agree"], False)
        self.assertEqual(a.affected_disagree, 1)
        self.assertIsNone(a.verify_failure())
        self.assertEqual(a.fail_rc(0), 0)

    def test_would_skip_with_fresh_fail_fails_verify(self):
        a, r = self.predict(["other.txt"], verdict="FAIL", mode="verify")
        self.assertIn("affected-set", a.verify_failure())
        self.assertEqual(a.fail_rc(0), 1)

    def test_would_run_with_fresh_fail_is_no_disagreement(self):
        a, r = self.predict(["data/in1.txt"], verdict="FAIL", mode="verify")
        self.assertEqual(a.affected_disagree, 0)
        self.assertIsNone(a.verify_failure())

    def test_skip_verdict_on_would_skip_is_incomparable(self):
        a, r = self.predict(["other.txt"], verdict="SKIP", mode="verify")
        self.assertIsNone(r["affected_agree"])
        self.assertEqual(a.fail_rc(0), 0)

    def test_summary_has_its_own_affected_line_only_with_a_base(self):
        a = self.ad(); a.set_changed(["other.txt"]); self.run_unit(a, "tests/test_a.sh")
        out = []; a.finish(out.append)
        self.assertEqual(len(out), 2)
        self.assertIn("affected[shadow]: units=1 would-run=0 would-skip=1 affected-disagreements=0", out[1])
        self.assertIn("nothing was skipped", out[1])
        b = self.ad(); self.run_unit(b, "tests/test_a.sh")
        out = []; b.finish(out.append)
        self.assertEqual(len(out), 1)

    # ---- review F187-1/2/4: shapes of a false would-skip, each its own test (RED before the fix)
    def pred(self, inputs, changed, mutants=None, extra=None, create=True):
        ent = {"inputs": inputs}
        if mutants is not None:
            ent["mutants"] = mutants
        ent.update(extra or {})
        m = {"schema": 1, "units": {"tests/test_a.sh": ent}}
        for x in (list(inputs or []) + list(mutants if isinstance(mutants, list) else []) if create else []):
            if isinstance(x, str) and x and not os.path.isabs(x) and ".." not in x.split("/") and not os.path.lexists(os.path.join(self.root, x)):
                if x.endswith("/"):
                    os.makedirs(os.path.join(self.root, x))
                else:
                    self.w(x, "x")  # an absent declared input is would-run (R2-4); these tests are about the other shapes
        a = self.ad("shadow", imap=m)
        a.set_changed(changed)
        return a, a.affected_prediction(self.unit("tests/test_a.sh"))

    def test_whole_repo_input_dot_any_change_is_would_run(self):
        self.assertEqual(self.pred(["."], ["other.txt"])[1][0], "would-run")

    def test_whole_repo_input_dot_slash_any_change_is_would_run(self):
        self.assertEqual(self.pred(["./"], ["other.txt"])[1][0], "would-run")

    def test_changed_ancestor_of_declared_input_is_would_run(self):  # submodule pointer bump
        self.assertEqual(self.pred(["submodules/x/lib"], ["submodules/x"])[1][0], "would-run")

    def test_changed_sibling_of_declared_input_stays_would_skip(self):
        self.assertEqual(self.pred(["submodules/x/lib"], ["submodules/xy"])[1][0], "would-skip")

    def test_input_escaping_root_is_would_run(self):
        self.assertEqual(self.pred(["../out"], ["other.txt"])[1][0], "would-run")

    def test_absolute_input_is_would_run(self):
        self.assertEqual(self.pred(["/etc/passwd"], ["other.txt"])[1][0], "would-run")

    def test_exact_file_input_changed_is_would_run(self):  # kills: dropping the exact-file match in _covers
        self.assertEqual(self.pred(["data/in1.txt"], ["data/in1.txt"])[1], ("would-run", "input-changed"))

    def test_mutant_changed_is_would_run(self):  # kills: ignoring mutants
        self.assertEqual(self.pred(["data/"], ["mut/m.txt"], mutants=["mut/m.txt"])[1], ("would-run", "input-changed"))

    def test_uncacheable_entry_is_would_run(self):  # kills: ignoring uncacheable
        self.assertEqual(self.pred(["data/"], ["other.txt"], extra={"uncacheable": True})[1], ("would-run", "inputs-unknown"))

    def test_non_string_input_is_would_run(self):  # kills: dropping the non-string input check
        self.assertEqual(self.pred(["data/", 7], ["other.txt"])[1], ("would-run", "inputs-unknown"))

    def test_string_mutants_value_is_would_run_and_record_is_appended(self):
        a, p = self.pred(["data/"], ["other.txt"], mutants="mut/m.txt")
        self.assertEqual(p[0], "would-run")
        self.run_unit(a, "tests/test_a.sh")
        self.assertEqual(a.errors, 0)
        self.assertEqual(self.report(a)[0]["affected"], "would-run")

    def test_non_list_mutants_of_other_types_are_would_run(self):
        for bad in ({"a": 1}, 5, True):
            self.assertEqual(self.pred(["data/"], ["other.txt"], mutants=bad)[1][0], "would-run", bad)

    # ---- round-2 follow-ups of the review (R2-1 / R2-4 / R2-5): each shape of a false would-skip, RED before the fix
    def link(self, rel, target):
        os.makedirs(os.path.dirname(os.path.join(self.root, rel)) or self.root, exist_ok=True)
        os.symlink(target, os.path.join(self.root, rel))

    def test_symlinked_input_file_target_edited_is_would_run(self):
        self.w("real/x.txt", "x"); self.link("lnk.txt", "real/x.txt")
        self.assertEqual(self.pred(["lnk.txt"], ["real/x.txt"])[1], ("would-run", "input-changed"))

    def test_symlinked_input_dir_target_edited_is_would_run(self):
        self.w("realdir/f.txt", "x"); self.link("lnkdir", "realdir")
        self.assertEqual(self.pred(["lnkdir"], ["realdir/f.txt"])[1], ("would-run", "input-changed"))

    def test_input_inside_a_symlinked_dir_is_would_run_when_the_target_file_changes(self):
        self.w("realdir/f.txt", "x"); self.link("lnkdir", "realdir")
        self.assertEqual(self.pred(["lnkdir/f.txt"], ["realdir/f.txt"])[1], ("would-run", "input-changed"))

    def test_symlink_chain_middle_hop_changed_is_would_run(self):
        self.w("real/x.txt", "x"); self.link("hop2", "real/x.txt"); self.link("hop1", "hop2")
        self.assertEqual(self.pred(["hop1"], ["hop2"])[1], ("would-run", "input-changed"))

    def test_symlinked_input_with_an_unrelated_change_stays_would_skip(self):  # control: the fix is not a would-run-always
        self.w("real/x.txt", "x"); self.link("lnk.txt", "real/x.txt")
        self.assertEqual(self.pred(["lnk.txt"], ["other.txt"])[1][0], "would-skip")

    def test_symlink_leaving_the_root_is_would_run(self):
        out = os.path.join(self.tmp, "outside.txt")
        with open(out, "w") as fh:
            fh.write("x")
        self.link("esc.txt", out)
        self.assertEqual(self.pred(["esc.txt"], ["other.txt"])[1][0], "would-run")
        self.link("esc2.txt", "../outside.txt")
        self.assertEqual(self.pred(["esc2.txt"], ["other.txt"])[1][0], "would-run")

    def test_dangling_symlink_input_is_would_run(self):
        self.link("dang.txt", "nowhere.txt")
        self.assertEqual(self.pred(["dang.txt"], ["other.txt"])[1], ("would-run", "input-missing"))

    def test_absent_input_is_would_run(self):  # R2-4
        a, p = self.pred(["data/"], ["other.txt"], mutants=["no/such/mutant.sh"], create=False)
        self.assertEqual(p, ("would-run", "input-missing"))

    def test_wrongly_cased_input_is_would_run(self):  # R2-4: on a case-sensitive file system `Data/` is not `data/`
        if os.path.exists(os.path.join(self.root, "DATA")):
            self.skipTest("case-insensitive file system")
        a = self.ad("shadow", imap={"schema": 1, "units": {"tests/test_a.sh": {"inputs": ["DATA/"]}}})
        a.set_changed(["other.txt"])
        self.assertEqual(a.affected_prediction(self.unit("tests/test_a.sh")), ("would-run", "input-missing"))

    def test_empty_inputs_list_is_would_run(self):  # R2-5
        self.assertEqual(self.pred([], ["other.txt"])[1], ("would-run", "inputs-empty"))
        self.assertEqual(self.pred([], ["other.txt"], mutants=["data/in1.txt"])[1], ("would-run", "inputs-empty"))

    def test_unit_script_under_a_changed_submodule_pointer_is_would_run(self):
        self.w("submodules/s/tests/t.sh", "#!/bin/sh\n")
        a = self.ad("shadow", imap={"schema": 1, "units": {"submodules/s/tests/t.sh": {"inputs": ["data/"]}}})
        a.set_changed(["submodules/s"])
        self.assertEqual(a.affected_prediction(self.unit("submodules/s/tests/t.sh")), ("would-run", "self-change"))

    def test_unit_script_symlink_target_edited_is_would_run(self):
        self.w("real/t.sh", "#!/bin/sh\n"); self.link("tests/t_link.sh", "../real/t.sh")
        a = self.ad("shadow", imap={"schema": 1, "units": {"tests/t_link.sh": {"inputs": ["data/"]}}})
        a.set_changed(["real/t.sh"])
        self.assertEqual(a.affected_prediction(self.unit("tests/t_link.sh")), ("would-run", "self-change"))

    def test_absent_unit_script_is_would_run(self):
        a = self.ad("shadow", imap={"schema": 1, "units": {"tests/gone.sh": {"inputs": ["data/"]}}})
        a.set_changed(["other.txt"])
        self.assertEqual(a.affected_prediction(self.unit("tests/gone.sh")), ("would-run", "inputs-unknown"))

    def test_symlink_loop_is_would_run_not_a_crash(self):
        self.link("loop1", "loop2"); self.link("loop2", "loop1")
        self.assertEqual(self.pred(["loop1"], ["other.txt"])[1][0], "would-run")

    def test_prediction_fault_never_prevents_the_record(self):
        a = self.ad()
        a.set_changed(["other.txt"])
        a.affected_prediction = lambda u: (_ for _ in ()).throw(RuntimeError("boom"))
        self.run_unit(a, "tests/test_a.sh")
        r = self.report(a)
        self.assertEqual(len([x for x in r if x.get("unit")]), 1)
        self.assertEqual(r[0]["affected"], "would-run")
        self.assertEqual(r[0]["affected_basis"], "prediction-fault")

    def test_poisoned_cache_entry_is_rejected_and_reported(self):
        self.run_unit(self.ad(), "tests/test_a.sh", "FAIL")
        cp = os.path.join(self.cache, "chain.jsonl")
        with open(cp) as fh:
            txt = fh.read()
        self.assertIn('"verdict": "FAIL"', txt)
        with open(cp, "w") as fh:
            fh.write(txt.replace('"verdict": "FAIL"', '"verdict": "PASS"'))  # a cached false PASS
        a = self.ad("verify"); self.run_unit(a, "tests/test_a.sh", "FAIL")
        r = self.report(a)[0]
        self.assertEqual(r["prediction"], "would-miss")
        self.assertIsNone(r["cached_verdict"])
        out = []; a.finish(out.append)
        self.assertIn("store=TAMPERED", out[0])
        self.assertEqual(a.fail_rc(0), 1)


if __name__ == "__main__":
    unittest.main(verbosity=1)
