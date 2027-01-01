#!/usr/bin/env python3
"""tests/sync/test_exit0_class_cells.py -- CON-537 rev 3.1 (T4a): unit tests of the generated cell set (exit0_class_cells.py).
Pure: no git, no engine. Usage: python3 -I tests/sync/test_exit0_class_cells.py     Classification: universal (section 11.4.17)."""
import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("exit0_class_cells", os.path.join(HERE, "exit0_class_cells.py"))
C = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(C)


class Totals(unittest.TestCase):
    def test_total_is_78204(self):
        self.assertEqual(C.count(), 78204)
        self.assertEqual(19 * 7 * 7 * 3 * 2 * 2 * 7, 78204)
        self.assertEqual(sum(1 for _ in C.cells()), 78204)

    def test_ids_are_unique_and_sorted_by_axis_order(self):
        ids = [C.cell_id(c) for c in C.cells()]
        self.assertEqual(len(set(ids)), len(ids))
        self.assertEqual(ids[0].split("|")[0], "add-f")
        self.assertEqual(ids[-1].split("|")[0], "rename-cross-dir")

    def test_every_cell_is_runnable_or_has_a_closed_reason(self):
        seen = set()
        for c in C.cells():
            r = C.classify(c)
            self.assertTrue(r is None or r in C.NA_REASONS, (C.cell_id(c), r))
            seen.add(r)
            e = C.expect(c)
            self.assertEqual(e is None, r is not None, C.cell_id(c))  # totality: expect is non-None for every runnable cell
        self.assertEqual(seen - {None}, set(C.NA_REASONS))  # every reason is live


class RcModel(unittest.TestCase):
    def cell(self, **kw):
        base = dict(op="mod", chain="present", hide="none", sib="none", wop="checkout", age="aged", out="ok")
        base.update(kw)
        return base

    def test_rc1_hand_hide_with_a_leaf_on_disk_is_nonzero(self):
        for h in C.HAND:
            for age in C.AGES:
                for out in ("ok", "prefix", "foreign-edit", "old-left"):
                    self.assertEqual(C.expect_rc(self.cell(hide=h, age=age, out=out)), "nonzero", (h, age, out))

    def test_rc2_old_back_aged_nonzero_racy_either(self):
        for h in C.HAND:
            for ch in ("present", "userdel-d1"):
                self.assertEqual(C.expect_rc(self.cell(hide=h, chain=ch, age="aged", out="old-back-before-write")), "nonzero")
                self.assertEqual(C.expect_rc(self.cell(hide=h, chain=ch, age="racy", out="old-back-before-write")), "rc-either")

    def test_rc3_hand_hide_without_a_leaf_is_zero(self):
        for h in C.HAND:
            for ch in ("leaf-only-deleted", "userdel-d1", "userdel-d2"):
                for out in ("ok", "prefix", "foreign-edit"):
                    self.assertEqual(C.expect_rc(self.cell(hide=h, chain=ch, out=out)), "zero", (h, ch, out))

    def test_rc4_other_hides_are_zero(self):
        for h in ("none", "sparse-cone-excluded", "sparse-noncone-excluded", "sparse-no-pattern-file", "sparse-empty-pattern-file"):
            for out in ("ok", "old-left", "prefix", "foreign-edit"):
                self.assertEqual(C.expect_rc(self.cell(hide=h, out=out)), "zero", (h, out))

    def test_merge_old_back_is_nonzero(self):
        self.assertEqual(C.expect_rc(self.cell(wop="merge", out="old-back-before-write")), "nonzero")
        self.assertEqual(C.expect_rc(self.cell(wop="checkout", out="old-back-before-write")), "zero")


class Obs(unittest.TestCase):
    def cell(self, **kw):
        base = dict(op="mod", chain="userdel-d1", hide="hand-skip-worktree", sib="none", wop="checkout", age="aged", out="ok")
        base.update(kw)
        return base

    def test_dr1_shape_keeps_the_hidden_bit_and_a_missing_chain(self):
        o = C.expected_obs(self.cell(), "x")
        self.assertEqual((o["Qraw"], o["T"], o["W"], o["K"], o["G"]), ("missing", "f", "f", "hidden", "fail"))  # measured in T5a: a written leaf recreates its parents, so the D1 guard reads fail (UNCONFIRMED vs the design DR1 text)

    def test_hand_assume_unchanged_is_visible_after_the_write(self):
        self.assertEqual(C.expected_obs(self.cell(hide="hand-assume-unchanged"), "x")["K"], "none")

    def test_sparse_excluded_path_stays_absent_and_hidden(self):
        o = C.expected_obs(self.cell(hide="sparse-cone-excluded", chain="present"), "x")
        self.assertEqual((o["Qraw"], o["W"], o["K"]), ("missing", "absent", "hidden"))

    def test_affected_sets(self):
        self.assertEqual(C.affected(self.cell(op="rename-cross-dir")), ("x", "b/y"))
        self.assertEqual(C.affected(self.cell(op="f-to-dir")), ("x", "x/c"))
        self.assertEqual(C.affected(self.cell(sib="adds-sibling")), ("x", "s"))
        self.assertEqual(C.affected(self.cell(sib="removes-others")), ("x", "o"))


class Register(unittest.TestCase):
    def test_no_cell_matches_two_entries(self):
        for c in C.cells():
            if C.classify(c) is None:
                C.er_entry(c)  # raises on two matches

    def test_every_entry_is_live(self):
        hit = set()
        for c in C.cells():
            if C.classify(c) is None:
                hit.update(i for i, _ in C.er_entries(c))
        self.assertEqual(hit, {i for i, _, _ in C.ER})

    def test_er5_pins_the_hidden_foreign_edit(self):
        c = dict(op="mod", chain="userdel-d1", hide="hand-skip-worktree", sib="none", wop="checkout", age="aged", out="foreign-edit")
        self.assertEqual(C.er_entry(c), ("ER-5", "not-done"))


class TFast(unittest.TestCase):
    def test_upper_bound_is_656_before_na(self):
        self.assertEqual(C.t_fast_upper_bound(), 656)

    def test_s5_has_the_four_m1_cells(self):
        s5 = [c for c, g in C.t_fast() if "S5" in g]
        self.assertEqual(sorted(C.cell_id(c) for c in s5), sorted(
            "%s|%s|none|none|checkout|aged|foreign-edit" % (op, ch) for op in ("gl-add", "gl-update") for ch in ("userdel-d1", "userdel-d2")
            if C.classify(dict(op=op, chain=ch, hide="none", sib="none", wop="checkout", age="aged", out="foreign-edit")) is None))

    def test_required_dr1_dr2_cells_are_a_subset(self):
        ids = {C.cell_id(c) for c, _ in C.t_fast()}
        for ch in ("leaf-only-deleted", "userdel-d1", "userdel-d2"):
            for age in C.AGES:
                for out in ("ok", "prefix", "foreign-edit"):
                    cid = "mod|%s|hand-skip-worktree|none|checkout|%s|%s" % (ch, age, out)
                    self.assertIn(cid, ids)
        for age in C.AGES:
            for ch in ("present", "userdel-d1"):
                self.assertIn("mod|%s|none|none|checkout|%s|old-back-before-write" % (ch, age), ids)

    def test_every_t_fast_cell_is_runnable_and_has_expectations(self):
        for c, g in C.t_fast():
            self.assertIsNone(C.classify(c))
            self.assertIsNotNone(C.expect(c))
            self.assertTrue(g)


if __name__ == "__main__":
    unittest.main(verbosity=1)
