#!/usr/bin/env python3
"""Git census of the table in id_allocator_places.py (design note alloc_structural_v3, section 7.2; slice 2).

The battery (census_battery.py, data: STEPS) runs real git operations under strace in throwaway repositories in all four
configurations (sha1/sha256 x files/reftable) with the installed git (its version is printed). The table is then checked against
what git did, not against our beliefs:
  * no cell is contradicted: a commit name found in a path whose place has only `O:` cells for the kinds that carry that form;
  * no path that carries a commit name is unclassified (a new git place or version is noticed: "classify it");
  * every place the battery wrote has proof recorded in the module (PLACE_WRITERS), and the recorded writers really wrote there.
The instrument has its own controls (positive and negative per form, section 11.4.273). Hermetic: env -i style environment, HOME and
TMPDIR inside the temporary work root, no network. ID_ALLOCATOR_PLACES overrides the module (mutation runner); ID_ALLOCATOR_CENSUS_DIR
reuses an earlier battery output (the runner generates it once; the battery does not depend on the module).
Run: python3 scripts/workable-items/tests/test_id_allocator_census.py
"""
from __future__ import annotations

import collections
import concurrent.futures
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
WI = os.path.dirname(HERE)
MOD = os.environ.get("ID_ALLOCATOR_PLACES") or os.path.join(WI, "id_allocator_places.py")
CONFIGS = ("sha1_files", "sha1_reftable", "sha256_files", "sha256_reftable")
BATTERY = os.path.join(HERE, "census_battery.py")
# Transient names git creates and removes (the stable walk and the generic reader cover them; no place of their own: design 2.2).
TRANSIENT = re.compile(r"(info/refs_[A-Za-z0-9]{6}|objects/info/packs_[A-Za-z0-9]{6}|sharedindex_[A-Za-z0-9]{6}|t[A-Za-z0-9]{6}"
                       r"|worktrees/[^/]+/t[A-Za-z0-9]{6}|.*/\.tmp-\d+-pack-.*)")
FORM_KINDS = {"full_first_word": ("K1", "K2", "K3", "K4", "K5"), "full_other": ("K1", "K2", "K3", "K4", "K5"), "full_glued": ("K7",),
              "in_longer_run": ("K7",), "abbrev": ("K6",), "abbrev_glued": ("K6", "K7"), "binary": ("K9",),
              "entry_name": ("K10",), "entry_name_dir": ("K10",)}
LOCK = re.compile(r"\.lock$|\.new$|index\.stash\.\d+$")
MIN_CARRIERS = 200
NEEDLE_PATHS = ("FETCH_HEAD", "MERGE_HEAD")
EXEMPT = ("P12", "P8", "P14c")    # the object store, other repositories, the tool's own cache: not scanned by classification


def _load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


P = _load(MOD, "idalloc_places_census")
B = _load(BATTERY, "census_battery_under_test")


def analyze(P, recs_by_cfg):
    """-> (unclassified hits {path: forms}, contradictions {(place, what): paths}, writers {place: set(steps)})."""
    unc, contra, wr = collections.defaultdict(set), collections.defaultdict(set), collections.defaultdict(set)
    for cfg, recs in recs_by_cfg.items():
        rf = cfg.split("_")[1]
        present = {r["path"] for r in recs if r.get("present") and "path" in r}
        is_gd = lambda d: (d + "/HEAD") in present  # noqa: E731 - git's own test for a git directory under modules/
        seen = collections.defaultdict(set)
        for r in recs:
            if "path" not in r:
                continue
            p, isdir = r["path"].rstrip("/"), r["path"].endswith("/")
            forms = [f.split(":")[0] for f in r.get("forms", []) if f.split(":")[1] in ("commit", "tag")]
            if p in ("", "."):
                continue
            if not isdir and (r.get("present") or "created_by" in r):
                seen[r["step"]].add(p)
            if isdir and not forms:
                continue
            pl = P.classify(p + "/_" if isdir else p, rf, is_gd)
            if pl is None:
                if forms and not r.get("store") and not TRANSIENT.fullmatch(p):
                    unc[p].update(forms)
                continue
            if pl in EXEMPT:
                continue
            for f in forms:
                if all(P.TABLE.cells[(pl, k)].status == "O" for k in FORM_KINDS[f]):
                    contra[(pl, f)].add(p)
            if "created_by" in r and LOCK.search(p) and P.TABLE.cells[(pl, "K11")].status == "O":
                contra[(pl, "K11")].add(p)
        prev = set()
        for st in [r["step"] for r in recs if "status" in r]:
            for p in seen[st] - prev:
                pl = P.classify(p, rf, is_gd)
                if pl:
                    wr[pl].add(st)
            prev |= seen[st]
    return unc, contra, wr


class CensusTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = None
        d = os.environ.get("ID_ALLOCATOR_CENSUS_DIR")
        if not d:
            if not (shutil.which("git") and shutil.which("strace")):
                raise unittest.SkipTest("git or strace not installed: census not run (an honest SKIP, never a pass)")
            cls.tmp = tempfile.TemporaryDirectory(prefix="idalloc-census.")
            d = cls.tmp.name
            run_battery(d)
        cls.recs = {}
        for c in CONFIGS:
            with open(os.path.join(d, c + ".jsonl"), encoding="utf-8") as fh:
                cls.recs[c] = [json.loads(x) for x in fh]
        cls.version = [r for r in cls.recs[CONFIGS[0]] if r.get("meta")][0]["git"]
        sys.stderr.write(f"census: {cls.version}, configurations {', '.join(CONFIGS)}\n")
        cls.unc, cls.contra, cls.wr = analyze(P, cls.recs)

    @classmethod
    def tearDownClass(cls):
        if cls.tmp:
            cls.tmp.cleanup()

    def test_battery_ran_every_step_in_every_configuration(self):
        names = [n for n, _ in B.STEPS]
        self.assertGreaterEqual(len(names), 50)
        for c, recs in self.recs.items():
            ok = [r["step"] for r in recs if r.get("status") == "ok"]
            self.assertEqual(ok, names, c)          # none errored, none missing
            self.assertTrue(any(r.get("created_by") for r in recs), c)   # the strace layer saw transient creations

    def test_every_configuration_holds_carriers_and_a_known_needle(self):
        """Control needle (11.4.273, review F5): a census with zero carriers would pass every other test here; each configuration must hold
        records that carry an object name, among them one in a place git is known to write a name into."""
        for c, recs in self.recs.items():
            carrying = [r for r in recs if any(f.split(":")[1] in ("commit", "tag") for f in r.get("forms", []))]
            self.assertGreaterEqual(len(carrying), MIN_CARRIERS, c)
            known = {r["path"] for r in carrying if r["path"] in NEEDLE_PATHS and any(f.startswith("full_first_word:commit") for f in r["forms"])}
            self.assertTrue(known, (c, "no commit name in any of", NEEDLE_PATHS))

    def test_no_cell_is_contradicted_by_git(self):
        self.assertEqual({k: sorted(v)[:3] for k, v in self.contra.items()}, {})

    def test_no_commit_name_in_an_unclassified_path(self):
        self.assertEqual({k: sorted(v) for k, v in self.unc.items()}, {})

    def test_recorded_writers_really_wrote_there(self):
        for place, ops in P.PLACE_WRITERS.items():
            self.assertTrue(ops, place)
            self.assertLessEqual(set(ops), self.wr[place], (place, sorted(set(ops) - self.wr[place])))

    def test_every_place_the_battery_wrote_has_recorded_proof(self):
        for place, ops in self.wr.items():
            if place not in EXEMPT:
                self.assertIn(place, P.PLACE_WRITERS, place)
        for (place, kind), c in P.TABLE.cells.items():
            if c.status == "O" and c.reason in P.NEEDS_PROOF:
                self.assertTrue(P.CENSUS_PROOF.get((place, kind)), (place, kind))

    def test_census_state_is_recorded(self):
        self.assertFalse(P.CENSUS_PENDING)
        self.assertTrue(re.fullmatch(r"\d+\.\d+(\.\d+)?", P.CENSUS_GIT_VERSION))

    def test_census_is_deterministic_over_the_same_data(self):
        again = analyze(P, self.recs)
        self.assertEqual((dict(again[0]), dict(again[1])), (dict(self.unc), dict(self.contra)))


class InstrumentControls(unittest.TestCase):
    """Section 11.4.273: a known carrier is found, a look-alike is not; the analyzer reports a planted contradiction."""
    N = "ab" * 20

    def carriers(self, data, objs=None):
        B.HEXLEN = 40
        objs = {self.N: "commit"} if objs is None else objs
        return B.carriers(data, objs, list(objs))[0]

    def test_positive_controls_per_form(self):
        n = self.N.encode()
        self.assertIn("full_first_word:commit", self.carriers(n + b" refs/heads/x\n"))
        self.assertIn("full_other:commit", self.carriers(b"merge " + n + b"\n"))
        self.assertIn("full_glued:commit", self.carriers(b"v1-3-g" + n + b"\n"))
        self.assertIn("in_longer_run:commit", self.carriers(b"\n" + n + b"00ff\n"))
        self.assertIn("abbrev:commit", self.carriers(b"pick " + n[:9] + b" msg\n"))
        self.assertIn("binary:commit", self.carriers(b"DIRC" + bytes.fromhex(self.N) + b"tail"))

    def test_negative_controls(self):
        for data in (b"cd" * 20, b"cd" * 19, b"x" + b"cd" * 20 + b"\n", b"no hex at all\n", bytes.fromhex("cd" * 20)):
            self.assertEqual(self.carriers(data), set(), data)

    def test_analyzer_finds_a_planted_contradiction_and_planted_unclassified(self):
        recs = [{"step": "s", "path": "packed-refs", "present": True, "forms": ["full_first_word:commit"]},
                {"step": "s", "path": "HEAD", "present": True, "forms": ["full_first_word:commit"]},          # fine: P1f K1 is S
                {"step": "s", "path": "P7a-planted", "present": True, "forms": []},
                {"step": "s", "path": "worktrees/w/gitdir", "present": True, "forms": ["full_first_word:commit"]},   # P7a is all O
                {"step": "s", "path": "mytool/seen", "present": True, "forms": ["full_other:commit"]},     # unclassified
                {"step": "s", "path": "info/refs_AbCdEf", "present": True, "forms": ["full_other:commit"]},   # transient: ignored
                {"step": "s", "status": "ok"}]
        unc, contra, _ = analyze(P, {"sha1_files": recs})
        self.assertEqual(sorted(unc), ["mytool/seen"])
        self.assertEqual(sorted(contra), [("P7a", "full_first_word")])

    def test_a_failing_object_listing_is_an_error_not_an_empty_census(self):
        saved = B.BASE_ENV, B.R
        with tempfile.TemporaryDirectory(prefix="idalloc-census-ctl.") as td:
            B.BASE_ENV, B.R = dict(saved[0], GIT_DIR=os.path.join(td, "not-a-git-dir")), td
            try:
                with self.assertRaises(RuntimeError):
                    B.objects()
            finally:
                B.BASE_ENV, B.R = saved

    def test_analyzer_clean_data_reports_nothing(self):
        recs = [{"step": "s", "path": "HEAD", "present": True, "forms": ["full_first_word:commit"]},
                {"step": "s", "path": "packed-refs", "present": True, "forms": ["full_first_word:tree"]},   # trees do not matter
                {"step": "s", "status": "ok"}]
        unc, contra, _ = analyze(P, {"sha1_files": recs})
        self.assertEqual((dict(unc), dict(contra)), ({}, {}))


def run_battery(root):
    env = {"PATH": "/usr/bin:/bin", "HOME": os.path.join(root, "home"), "TMPDIR": os.path.join(root, "tmp"), "LANG": "C.UTF-8"}
    os.makedirs(env["HOME"]); os.makedirs(env["TMPDIR"])  # noqa: E702
    def one(cfg):
        of, rf = cfg.split("_")
        p = subprocess.run([sys.executable, BATTERY, os.path.join(root, "w", cfg), of, rf, os.path.join(root, cfg + ".jsonl")],
                           env=env, capture_output=True, text=True)
        if p.returncode != 0:
            raise RuntimeError(f"census {cfg} rc={p.returncode}: {p.stderr[-500:]}")
    with concurrent.futures.ThreadPoolExecutor(4) as ex:
        list(ex.map(one, CONFIGS))


if __name__ == "__main__":
    unittest.main()
