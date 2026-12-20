#!/usr/bin/env python3
"""Hermetic tests for scripts/workable-items/id_allocator_places.py (slice 1 of the table-driven scan; design note 7.1, N1, N2, N4).

Pure Python: no git, no network, nothing outside the process. The module under test may be overridden with
ID_ALLOCATOR_PLACES (used by id_allocator_places_mutation.py).
Run: python3 scripts/workable-items/tests/test_id_allocator_places.py
"""
from __future__ import annotations

import importlib.util
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
WI = os.path.dirname(HERE)
MOD = os.environ.get("ID_ALLOCATOR_PLACES") or os.path.join(WI, "id_allocator_places.py")
GUIDE = os.path.join(os.path.dirname(os.path.dirname(WI)), "docs", "guides", "id_allocator_guide.md")


def _load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


P = _load(MOD, "idalloc_places_under_test")
A = _load(os.path.join(WI, "id_allocator.py"), "idalloc_for_places_test")


def rows_copy():
    return {k: list(v) for k, v in P.ROWS.items()}


def build(rows=None, places=None, **kw):
    return P.build_table(places if places is not None else P.PLACES, rows if rows is not None else P.ROWS, **kw)


class TableTests(unittest.TestCase):
    def test_table_complete(self):
        t = P.TABLE
        self.assertEqual(len(P.KINDS), 12)
        for pl in P.PLACES:
            for k in P.KINDS:
                self.assertIn((pl.id, k), t.cells, (pl.id, k))
        self.assertEqual(len(t.cells), len(P.PLACES) * 12)
        for c in t.cells.values():
            self.assertIn(c.status, "SGOB")
            if c.status == "O":
                self.assertIn(c.reason, P.O_REASONS)

    def test_explicit_places_expanded(self):
        ids = {p.id for p in P.PLACES}
        for want in ("P7a", "P7b", "P8", "P9", "P11", "P14a", "P14b", "P14c", "P12", "P13"):
            self.assertIn(want, ids)
        for k in P.KINDS:  # explicit cells, one per kind, for the places the design says must not be prose
            for pid in ("P7a", "P8", "P11", "P14a", "P14c"):
                self.assertIn((pid, k), P.TABLE.cells)

    def test_deterministic_render(self):
        self.assertEqual(P.render_guide_section(P.TABLE, P.EXCLUSIONS), P.render_guide_section(build(), P.load_exclusions()))

    def test_guide_section_generated(self):
        with open(GUIDE, encoding="utf-8") as fh:
            text = fh.read()
        a, b = text.index(P.GUIDE_BEGIN), text.index(P.GUIDE_END)
        self.assertEqual(text[a:b + len(P.GUIDE_END)].strip(), P.render_guide_section(P.TABLE, P.EXCLUSIONS).strip())

    def test_render_has_no_hand_typed_state(self):
        r = P.render_guide_section(P.TABLE, P.EXCLUSIONS)
        self.assertIn(f"{len(P.TABLE.cells)} cells", r)
        for pl in P.PLACES:
            self.assertIn(pl.id, r)


class LoaderRefusalTests(unittest.TestCase):
    def refuses(self, rows=None, places=None, **kw):
        with self.assertRaises(P.TableError):
            build(rows, places, **kw)

    def test_missing_row_extra_row_short_row(self):
        r = rows_copy(); del r["P4"]; self.refuses(r)
        r = rows_copy(); r["ZZ"] = ["-"] * 12; self.refuses(r)
        r = rows_copy(); r["P4"] = r["P4"][:11]; self.refuses(r)

    def test_unknown_reason_and_reader(self):
        r = rows_copy(); r["P4"][0] = "O:because-i-say-so"; self.refuses(r)
        r = rows_copy(); r["P4"][0] = "S:R_NOPE"; self.refuses(r)
        r = rows_copy(); r["P4"][0] = "G:R_TEXT"; self.refuses(r)     # an S reader named as a git reader
        r = rows_copy(); r["P4"][0] = "S:R_GIT_REFS"; self.refuses(r)  # a git reader named as a file reader
        r = rows_copy(); r["P4"][0] = "S:"; self.refuses(r)
        r = rows_copy(); r["P4"][0] = "weird"; self.refuses(r)

    def test_plain_g_only_for_p12(self):
        r = rows_copy(); r["P4"][0] = "g"; self.refuses(r)
        r = rows_copy(); r["P12"][0] = "-"; self.assertIsNotNone(build(r))  # P12 may use another O reason; g is allowed only there

    def test_scoped_reasons(self):
        r = rows_copy(); r["P4"][0] = "O:other-repository"; self.refuses(r)
        r = rows_copy(); r["P4"][0] = "O:own-tool-state"; self.refuses(r)
        r = rows_copy(); r["P4"][0] = "O:object-store-reached-through-git"; self.refuses(r)

    def test_blind_needs_advice(self):
        r = rows_copy(); r["P4"][0] = "B:in-progress"; self.refuses(r)          # P4 has no advice text
        r = rows_copy(); r["P4"][0] = "B:made-up"; self.refuses(r)

    def test_ambiguity_and_bad_samples(self):
        a = P.Place("PA", "a", "gitdir", "both", r"x/.+", 10, ("x/y",))
        b = P.Place("PB", "b", "gitdir", "both", r"x/y", 10, ("x/y",))
        rows = {"PA": ["-"] * 12, "PB": ["-"] * 12}
        with self.assertRaises(P.TableError):
            P.build_table((a, P.Place("PA", "b", "gitdir", "both", r"y/.+", 10, ("y/z",))), {"PA": ["-"] * 12})  # duplicate id, rows otherwise consistent
        with self.assertRaises(P.TableError):
            P.build_table((a, b), rows)
        b2 = P.Place("PB", "b", "gitdir", "both", r"x/y", 20, ("x/y",))
        a2 = P.Place("PA", "a", "gitdir", "both", r"x/.+", 10, ("x/z",))
        P.build_table((a2, b2), rows)  # more specific wins: loads
        bad = P.Place("PB", "b", "gitdir", "both", r"x/y", 20, ("q/z",))
        with self.assertRaises(P.TableError):
            P.build_table((a2, bad), rows)

    def test_census_proof_refused_when_empty(self):
        with self.assertRaises(P.TableError):
            build(require_census=True, census_proof={})
        proofs = {k: ("op",) for k, c in P.TABLE.cells.items() if c.status == "O" and c.reason in P.NEEDS_PROOF}
        build(require_census=True, census_proof=proofs)  # complete proofs load
        k0 = next(iter(proofs)); del proofs[k0]
        with self.assertRaises(P.TableError):
            build(require_census=True, census_proof=proofs)
        # the proof-free reasons are not asked for proof
        for k, c in P.TABLE.cells.items():
            if c.status == "O" and c.reason not in P.NEEDS_PROOF:
                self.assertNotIn(k, proofs)

    def test_census_proof_is_on_and_filled(self):
        # Slice 2: the census test (test_id_allocator_census.py) checks PLACE_WRITERS against git; here the loader side.
        self.assertFalse(P.CENSUS_PENDING)
        needing = [k for k, c in P.TABLE.cells.items() if c.status == "O" and c.reason in P.NEEDS_PROOF]
        self.assertTrue(needing)
        for k in needing:
            self.assertTrue(P.CENSUS_PROOF.get(k), k)


class ClassifyTests(unittest.TestCase):
    def c(self, rel, fmt="files", git=False):
        return P.classify(rel, fmt, is_git_dir=(lambda r: git))

    def test_n1_strict_list_equals_tool(self):
        self.assertEqual(set(P.STRICT_ROOT_NAMES), set(A.STRICT_ROOT_REFS))
        self.assertEqual(len(P.STRICT_ROOT_NAMES), 12)
        for n in P.STRICT_ROOT_NAMES:
            self.assertEqual(self.c(n), "P2s", n)

    def test_n1_bisect_files_are_text_not_strict(self):
        self.assertEqual(self.c("BISECT_HEAD"), "P2s")
        for n in ("BISECT_START", "BISECT_TERMS", "BISECT_NAMES", "BISECT_ANCESTORS_OK", "ZZ_NEW_ROOT"):
            self.assertEqual(self.c(n), "P2t", n)
        self.assertEqual(self.c("BISECT_LOG"), "P10")
        for k in P.KINDS:
            self.assertNotEqual(P.TABLE.cells[("P2t", k)].reader, "R_STRICT_REF")
        self.assertEqual(P.TABLE.cells[("P2t", "K1")].describe(), "S:R_TEXT")
        self.assertEqual(P.TABLE.cells[("P2s", "K1")].describe(), "S:R_STRICT_REF")

    def test_n4_user_text_places_are_read_as_text(self):
        for rel in ("config", "description", "config.worktree", "worktrees/w1/locked", "worktrees/w1/config.worktree"):
            pid = self.c(rel)
            self.assertIn(pid, ("P14b", "P7b"), rel)
            for k in ("K5", "K7"):
                self.assertEqual(P.TABLE.cells[(pid, k)].describe(), "S:R_TEXT", (rel, k))
        for rel in ("worktrees/w1/gitdir", "worktrees/w1/commondir"):
            pid = self.c(rel)
            self.assertEqual(pid, "P7a")
            for k in P.KINDS:
                self.assertEqual(P.TABLE.cells[(pid, k)].describe(), "O:names-no-object")

    def test_hook_samples_are_a_read_place(self):
        """Operator decision 2026-12-20: hooks/*.sample (P14a) are read as text, as today's walk reads them."""
        self.assertEqual(self.c("hooks/pre-commit.sample"), "P14a")
        for k in ("K5", "K7", "K11"):
            self.assertEqual(P.TABLE.cells[("P14a", k)].describe(), "S:R_TEXT", k)

    def test_n2_modules_and_lfs_and_cache(self):
        self.assertIsNone(P.classify("modules/sub/HEAD", "files"))     # no git-directory test supplied: never P8
        self.assertIsNone(self.c("modules/notes.txt"))               # not a git directory: unclassified, read by the generic reader
        self.assertEqual(self.c("modules/sub/HEAD", git=True), "P8")  # a git directory git itself recognises
        self.assertIsNone(self.c("modules/sub/HEAD", git=False))
        self.assertIsNone(self.c("lfs/objects/aa/bb/cc"))             # not pruned: unclassified until the operator decides
        self.assertEqual(self.c(A.CACHE_DIR + "/x"), "P14c")
        self.assertEqual(P.CACHE_DIR, A.CACHE_DIR)
        for k in P.KINDS:
            self.assertEqual(P.TABLE.cells[("P14c", k)].describe(), "O:own-tool-state")

    def test_full_path_not_name_at_any_depth(self):
        self.assertEqual(self.c("objects/pack/pack-1.idx"), "P12")
        self.assertIsNone(self.c("info/last.rev"))
        self.assertIsNone(self.c("mytool/state.idx"))
        for rel in ("refs/heads/objects", "refs/heads/x.idx", "refs/heads/x.rev", "refs/heads/index"):
            self.assertEqual(self.c(rel), "P3f", rel)
        self.assertEqual(self.c("logs/refs/heads/objects"), "P5")
        self.assertIsNone(self.c("hooks/pre-commit"))
        self.assertEqual(self.c("hooks/pre-commit.sample"), "P14a")

    def test_unread_places_have_pinned_boundaries(self):
        """Review F6/F7: a widened pattern silently stops reading files the generic reader reads today."""
        for rel in ("info/x.sample", "hooks/a/b.sample", "worktrees/w/hooks/x.sample", "hooks/x.samples", "hooks/.sample",
                    "sharedindexes", "sharedindex_tmp", "sharedindex.", "sharedindex.d/inner", "sharedindex.d/x",
                    "index.lockx", "index.stash.", "index.stash.1a", "indexx"):
            self.assertIsNone(self.c(rel), rel)
        for rel in ("sharedindex.0123", "index.stash.12", "index.stash.12.lock", "index.lock", "index"):
            self.assertEqual(self.c(rel), "P13", rel)

    def test_locks_and_pending_files(self):
        self.assertEqual(self.c("HEAD.lock"), "P1f")
        self.assertEqual(self.c("packed-refs.new"), "P4")
        self.assertEqual(self.c("packed-refs.lock"), "P4")
        self.assertEqual(self.c("shallow.lock"), "P10")
        self.assertEqual(self.c("MERGE_RR.lock"), "P10")
        self.assertEqual(self.c("index.lock"), "P13")
        self.assertEqual(self.c("index.stash.123"), "P13")
        self.assertEqual(self.c("unknown/thing.lock"), "P11")

    def test_ref_format_and_worktrees(self):
        self.assertEqual(self.c("HEAD", "files"), "P1f")
        self.assertEqual(self.c("HEAD", "reftable"), "P1r")
        self.assertEqual(self.c("refs/heads", "reftable"), "P3r")
        self.assertIsNone(self.c("logs/refs/heads/x", "reftable"))    # git writes no logs/ there: unclassified, read generically
        self.assertIsNone(self.c("reftable/tables.list", "files"))
        self.assertEqual(self.c("reftable/tables.list", "reftable"), "P6")
        self.assertEqual(self.c("worktrees/w1/reftable/tables.list", "reftable"), "P6")
        self.assertEqual(self.c("worktrees/w1/HEAD"), "P1f")
        self.assertEqual(self.c("worktrees/w1/index"), "P13")
        self.assertIsNone(self.c("worktrees/w1/loose.txt"))
        with self.assertRaises(P.TableError):
            P.classify("HEAD", "svn", is_git_dir=lambda r: False)
        for bad in ("", "/HEAD", "a//b", "a/../b", "./HEAD", "refs/"):
            with self.assertRaises(P.TableError, msg=bad):
                P.classify(bad, "files")

    def test_in_progress_and_text_state(self):
        for rel in ("rebase-merge/git-rebase-todo", "rebase-apply/patch", "sequencer/todo", "NOTES_MERGE_WORKTREE/x"):
            self.assertEqual(self.c(rel), "P9", rel)
        for rel in ("rr-cache/ab/preimage", "lost-found/commit/ab", "subtree-cache/1/ab", "info/grafts", "MERGE_MSG", "gc.log"):
            self.assertEqual(self.c(rel), "P10", rel)

    def test_every_sample_classifies_to_its_place(self):
        for pl in P.PLACES:
            for s in pl.samples:
                fmt = "reftable" if pl.fmt == "reftable" else "files"
                self.assertEqual(P.classify(s, fmt, is_git_dir=lambda r: True), pl.id, (pl.id, s))


class SourceOrderTests(unittest.TestCase):
    """Slice 4a: the order the dispatch iterates (design note section 3 step 6)."""

    def test_is_a_permutation_of_every_reader_ending_in_r_order(self):
        want = set(P.S_READERS) | set(P.G_READERS) | {"R_GENERIC"}
        self.assertEqual(set(P.SOURCE_ORDER), want)
        self.assertEqual(len(P.SOURCE_ORDER), len(want))
        self.assertEqual(P.SOURCE_ORDER[-1], "R_ORDER")

    def test_the_loader_refuses_a_bad_order(self):
        good = list(P.SOURCE_ORDER)
        P.check_source_order(good)
        for bad in (good[:-1], good + ["R_TEXT"], good + ["R_NEW"], ["R_ORDER"] + good[:-1], good[:3] + good[4:] + ["R_TEXT"],
                    [x for x in good if x != "R_GENERIC"] + ["R_GENERIC"],
                    good[:-1] + ["R_TEXT", "R_ORDER"], good[:-1] + ["R_NEW", "R_ORDER"], [x for x in good if x != "R_TEXT"]):
            with self.assertRaises(P.TableError, msg=str(bad)):
                P.check_source_order(bad)

    def test_the_module_checks_its_own_order_at_load(self):
        import shutil
        import tempfile
        text = open(MOD, encoding="utf-8").read()
        old = '"R_ORDER")\nCENSUS_GIT_VERSION'
        self.assertEqual(text.count(old), 1)
        with tempfile.TemporaryDirectory(prefix="idalloc-order.") as box:
            shutil.copy(os.path.join(WI, "id_allocator_exclusions.tsv"), box)
            path = os.path.join(box, "id_allocator_places.py")
            open(path, "w", encoding="utf-8").write(text.replace(old, '"R_ORDER", "R_TEXT")\nCENSUS_GIT_VERSION'))
            with self.assertRaises(Exception) as ctx:
                _load(path, "idalloc_places_badorder")
            self.assertEqual(type(ctx.exception).__name__, "TableError")   # the copy's own class
            open(path, "w", encoding="utf-8").write(text)
            _load(path, "idalloc_places_goodorder")   # control: the same copy, unchanged, loads


class ExclusionTests(unittest.TestCase):
    def test_lfs_is_read_the_operator_decision_of_2026_12_19(self):
        """Review F12: lfs/ is not on the exclusion list (operator, 2026-12-19, 'we confirm'): it is unclassified and read by the generic reader."""
        self.assertNotIn("lfs/", {x.path for x in P.EXCLUSIONS})
        self.assertNotIn("lfs/", P.excluded_paths(P.EXCLUSIONS))
        self.assertIsNone(P.classify("lfs/objects/aa/bb/cc", "files"))

    def test_decided_entry_needs_decision_id(self):
        with self.assertRaises(P.TableError):
            P.load_exclusions("foo/\tdecided\t\tbecause\n")
        with self.assertRaises(P.TableError):
            P.load_exclusions("foo/\tdecided\tD-1\t\n")           # reason required
        with self.assertRaises(P.TableError):
            P.load_exclusions("foo/\tmaybe\tD-1\tr\n")             # status outside the closed set
        with self.assertRaises(P.TableError):
            P.load_exclusions("foo/\tmaybe\t\tr\n")                  # status outside the closed set, no decision cited
        with self.assertRaises(P.TableError):
            P.load_exclusions("foo/\tdecided\tD-1\tr\nfoo/\tdecided\tD-1\tr\n")  # duplicate path
        with self.assertRaises(P.TableError):
            P.load_exclusions("a\tb\n")                            # wrong field count
        ok = P.load_exclusions("foo/\tdecided\tD-1\tr\n# note\n\nbar/\tneeds-operator-decision\t\tr\n")
        self.assertEqual(P.excluded_paths(ok), ("foo/",))
        with self.assertRaises(P.TableError):
            P.load_exclusions("bar/\tneeds-operator-decision\tD-9\tr\n")  # pending entry must not cite a decision


if __name__ == "__main__":
    unittest.main()
