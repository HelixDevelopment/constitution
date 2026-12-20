#!/usr/bin/env python3
"""Table of (place, kind) cells for the git-directory scan (design note alloc_structural_v3, slice 1).

Documentation (section 11.4.18): docs/guides/id_allocator_guide.md, "Coverage table (generated)".
DATA plus a loader plus a renderer. NOT used by the scan yet (slice 4 switches it over). `build_table` refuses a table that
is not the full product places x kinds, uses a reason or reader outside the closed lists, names a plain `g` outside P12 (the reason
is limited to P12 by REASON_PLACE),
has ambiguous place patterns, or (once the census exists, slice 2) an `O:` cell whose reason needs census proof and has none.
`python3 id_allocator_places.py --render-guide` prints the guide section; `--write-guide PATH` replaces it between its markers.
"""
from __future__ import annotations

import os
import re
import sys
from dataclasses import dataclass

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE_DIR = "workable-items-scan-cache"   # the tool's own cache under the git common directory (equals id_allocator.CACHE_DIR; tested)
KINDS = tuple(f"K{i}" for i in range(1, 13))
S_READERS = ("R_STRICT_REF", "R_PACKED", "R_REFLOG", "R_TEXT", "R_GITDIR_RECURSE", "R_GIT_LISTING", "R_ORDER")
G_READERS = ("R_GIT_REFS", "R_GIT_REFLOG", "R_INDEX")
O_REASONS = ("git-never-writes-this-kind-here", "names-no-object", "object-store-reached-through-git", "other-repository",
             "blob-or-tree-names-only", "own-tool-state")
NEEDS_PROOF = frozenset({"git-never-writes-this-kind-here", "names-no-object"})   # N2: census proof required
REASON_PLACE = {"object-store-reached-through-git": "P12", "other-repository": "P8", "own-tool-state": "P14c"}
BLIND_ADVICE = {("P9", "in-progress"): "finish or abort the rebase, am, cherry-pick, revert or notes merge in this git directory, then retry"}
STRICT_ROOT_NAMES = ("FETCH_HEAD", "MERGE_HEAD", "ORIG_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "REBASE_HEAD", "AUTO_MERGE",
                     "BISECT_HEAD", "MERGE_AUTOSTASH", "BISECT_EXPECTED_REV", "NOTES_MERGE_PARTIAL", "NOTES_MERGE_REF")
# The order the dispatch of id_allocator.git_state_tips_table ITERATES (design note v3 section 3 step 6): a permutation of every reader name
# plus the generic reader of unclassified files; R_ORDER (K12, the non-first parents, octopus included) is last because it reads what the others found.
SOURCE_ORDER = ("R_STRICT_REF", "R_PACKED", "R_REFLOG", "R_GIT_REFLOG", "R_TEXT", "R_GENERIC", "R_GITDIR_RECURSE", "R_GIT_REFS",
                "R_GIT_LISTING", "R_INDEX", "R_ORDER")
CENSUS_GIT_VERSION = "2.53.0"   # the git the census (tests/census_battery.py, test_id_allocator_census.py) measured; the test prints the host's
CENSUS_PENDING = False   # the proof check is ON: an O cell that needs proof and has none refuses the load (N2)
# Battery operations (census_battery.py STEPS) that wrote at least one path classified to the place, in the four configurations
# (sha1/sha256 x files/reftable). The census test checks every name here against what git really did; a place the battery never wrote
# has no entry and so no proof (P12, P8, P14c need none: their reasons are scoped).
PLACE_WRITERS = {
    "P1f": ("init", "worktree"), "P1r": ("init", "worktree"), "P2s": ("commit", "fetch"), "P2t": ("bisect_run", "worktree"),
    "P3f": ("branch_D", "branch_amend"), "P3r": ("init", "worktree"), "P4": ("commit", "gc"), "P5": ("branch_D", "branch_amend"),
    "P6": ("am_conflict", "bisect_main"), "P7a": ("worktree",), "P7b": ("worktree", "worktree2"), "P9": ("am_conflict", "notes"),
    "P10": ("commit", "cherry_pick_conflict"), "P11": ("gc", "lost_found"), "P13": ("commit", "stash"), "P14a": ("init",),
    "P14b": ("init", "sparse"),
}
CENSUS_PROOF = {(p, k): ops for p, ops in PLACE_WRITERS.items() for k in KINDS}   # (place, kind) -> operations that wrote that place
EXCLUSION_FILE = os.path.join(HERE, "id_allocator_exclusions.tsv")
EXCLUSION_STATUS = ("decided", "needs-operator-decision")
GUIDE_BEGIN = "<!-- BEGIN GENERATED: id_allocator_places -->"
GUIDE_END = "<!-- END GENERATED: id_allocator_places -->"
_SHORT = {"-": ("O", "git-never-writes-this-kind-here"), "n": ("O", "names-no-object"), "g": ("O", "object-store-reached-through-git")}


class TableError(Exception):
    """The table or the exclusion list is not loadable (a refusal, never a silent default)."""


@dataclass(frozen=True)
class Place:
    id: str
    name: str
    scope: str            # "gitdir" (main git directory only) or "both" (also inside worktrees/<id>/)
    fmt: str              # "files", "reftable" or "both"
    regex: str            # full match against the path relative to the git directory
    prio: int             # most specific wins; equal priority on one path is a load refusal
    samples: tuple        # paths that must classify to this place
    gitdir_test: bool = False   # P8: only where git itself treats the directory as a git directory


@dataclass(frozen=True)
class Cell:
    status: str           # S, G, O, B
    reason: str = ""
    reader: str = ""

    def describe(self) -> str:
        return f"{self.status}:{self.reader or self.reason}"


@dataclass(frozen=True)
class Table:
    places: tuple
    cells: dict


@dataclass(frozen=True)
class Exclusion:
    path: str
    status: str
    decision: str
    reason: str


_N = "(" + "|".join(STRICT_ROOT_NAMES) + ")"
_P10 = ("(MERGE_MSG|MERGE_MODE|MERGE_RR|SQUASH_MSG|COMMIT_EDITMSG|TAG_EDITMSG|NOTES_EDITMSG|EDIT_DESCRIPTION|BISECT_LOG|rebased-patches"
        "|shallow|gc\\.log|gc\\.pid)(\\.lock)?|rr-cache/.+|info/(grafts|refs|exclude|sparse-checkout)(\\.lock)?|lost-found/(commit|other)/.+"
        "|subtree-cache/.+")
PLACES = (
    Place("P1f", "HEAD (files)", "both", "files", r"HEAD(\.lock)?", 80, ("HEAD", "HEAD.lock")),
    Place("P1r", "HEAD (reftable stub)", "both", "reftable", r"HEAD(\.lock)?", 80, ("HEAD",)),
    Place("P2s", "root refs, strict (the twelve exact names)", "both", "both", _N + r"(\.lock)?", 60, ("FETCH_HEAD", "BISECT_HEAD")),
    Place("P2t", "root refs, text (every other [A-Z][A-Z0-9_]* file)", "both", "both", r"[A-Z][A-Z0-9_]*(\.lock)?", 10, ("ZZ_NEW_ROOT", "BISECT_START")),
    Place("P3f", "refs/** (files)", "both", "files", r"refs/.+", 20, ("refs/heads/x", "refs/heads/objects")),
    Place("P3r", "refs/** (reftable stubs)", "both", "reftable", r"refs/.+", 20, ("refs/heads",)),
    Place("P4", "packed-refs, packed-refs.new", "gitdir", "both", r"packed-refs(\.new|\.lock)?", 50, ("packed-refs", "packed-refs.new")),
    Place("P5", "logs/** (files only)", "both", "files", r"logs/.+", 20, ("logs/HEAD", "logs/refs/heads/objects")),
    Place("P6", "reftable/* (tables, tables.list)", "both", "reftable", r"reftable/.+", 20, ("reftable/tables.list",)),
    Place("P7a", "worktrees/<id>/gitdir, commondir (paths)", "gitdir", "both", r"worktrees/[^/]+/(gitdir|commondir)", 90, ("worktrees/w1/gitdir",)),
    Place("P7b", "worktrees/<id>/locked, config.worktree (user text)", "gitdir", "both", r"worktrees/[^/]+/(locked|config\.worktree)", 90, ("worktrees/w1/locked",)),
    Place("P8", "modules/<name>/** where git sees a git directory", "gitdir", "both", r"modules/.+", 95, ("modules/sub/HEAD",), True),
    Place("P9", "in-progress state (rebase, am, sequencer, notes merge)", "both", "both", r"(rebase-merge|rebase-apply|sequencer|NOTES_MERGE_WORKTREE)(/.+)?", 70, ("rebase-merge/done", "sequencer/todo")),
    Place("P10", "text state (MERGE_MSG, rr-cache, shallow, info, lost-found, subtree-cache)", "both", "both", _P10, 50, ("MERGE_MSG", "rr-cache/ab/preimage", "shallow.lock")),
    Place("P11", "pending-value file (any unclassified name + .lock)", "both", "both", r".+\.lock", 5, ("unknown/thing.lock",)),
    Place("P12", "objects/**", "gitdir", "both", r"objects(/.+)?", 50, ("objects/pack/pack-1.idx",)),
    Place("P13", "index, index.stash.<pid>, sharedindex.*", "both", "both", r"(index(\.lock)?|index\.stash\.[0-9]+(\.lock)?|sharedindex\.[^/]+)", 50, ("index", "index.stash.12")),
    Place("P14a", "hooks/*.sample", "gitdir", "both", r"hooks/[^/]+\.sample", 50, ("hooks/pre-commit.sample",)),
    Place("P14b", "config, description (user text)", "gitdir", "both", r"(config|description|config\.worktree)(\.lock)?", 50, ("config", "description")),
    Place("P14c", "the tool's own cache directory", "gitdir", "both", re.escape(CACHE_DIR) + r"(/.+)?", 50, (CACHE_DIR + "/x",)),
)
_R = lambda *c: list(c)  # noqa: E731 - one explicit row of twelve cells per place; K1..K12 left to right
_T, _L, _O, _GL = "S:R_TEXT", "S:R_TEXT", "S:R_ORDER", "S:R_GIT_LISTING"
ROWS = {  #        K1              K2         K3              K4              K5   K6   K7              K8   K9            K10            K11          K12
    "P1f": _R("S:R_STRICT_REF", "-", "-", "-", "-", "-", "-", "n", "-", "-", _L, _O),
    "P1r": _R("n", "-", "-", "-", "-", "-", "-", "n", "-", "-", _L, "G:R_GIT_REFS"),
    "P2s": _R("S:R_STRICT_REF", "-", "-", "-", "-", "-", "-", "n", "-", "-", _L, _O),
    "P2t": _R(_T, "-", "-", "-", _T, "-", _T, "n", "-", "-", _L, _O),
    "P3f": _R("S:R_STRICT_REF", "-", "-", "-", "-", "-", "-", "n", "-", _GL, _L, _O),
    "P3r": _R("n", "-", "-", "-", "-", "-", "-", "n", "-", "n", "-", "-"),
    "P4": _R("-", "S:R_PACKED", "-", "-", "-", "-", "-", "-", "-", "-", "S:R_PACKED", _O),
    "P5": _R("-", "-", "S:R_REFLOG", "S:R_REFLOG", "-", "-", "S:R_REFLOG", "-", "-", _GL, _L, _O),
    "P6": _R("G:R_GIT_REFS", "G:R_GIT_REFS", "G:R_GIT_REFLOG", "G:R_GIT_REFLOG", "-", "-", "G:R_GIT_REFLOG", "-", "G:R_GIT_REFS", "G:R_GIT_REFS", _L, "G:R_GIT_REFS"),
    "P7a": _R(*["n"] * 12),
    "P7b": _R("-", "-", "-", "-", _T, "-", _T, "-", "-", "n", "-", "-"),
    "P8": _R(*["O:other-repository"] * 12),
    "P9": _R(*["B:in-progress"] * 12),
    "P10": _R("-", "-", "-", "-", _T, "-", _T, "-", "-", _GL, _L, _O),
    "P11": _R("-", "-", "-", "-", "-", "-", "-", "-", "-", "-", _L, "-"),
    "P12": _R(*["g"] * 12),
    "P13": _R("-", "-", "-", "-", "-", "-", "-", "-", "G:R_INDEX", "-", "G:R_INDEX", "-"),
    "P14a": _R("-", "-", "-", "-", _T, "-", _T, "-", "-", "n", _L, "-"),   # operator 2026-12-20: hooks/*.sample are READ, as today's walk does
    "P14b": _R("-", "-", "-", "-", _T, "-", _T, "-", "-", "n", _L, "-"),
    "P14c": _R(*["O:own-tool-state"] * 12),
}


def _parse(pid: str, kind: str, code: str) -> Cell:
    where = f"{pid}/{kind}"
    if not isinstance(code, str):
        raise TableError(f"{where}: cell is not text")
    if code in _SHORT:
        st, reason = _SHORT[code]
        return _checked(pid, kind, Cell(st, reason=reason))
    st, _, arg = code.partition(":")
    if st == "S" and arg in S_READERS:
        return Cell("S", reader=arg)
    if st == "G" and arg in G_READERS:
        return Cell("G", reader=arg)
    if st == "O" and arg in O_REASONS:
        return _checked(pid, kind, Cell("O", reason=arg))
    if st == "B" and (pid, arg) in BLIND_ADVICE:
        return Cell("B", reason=arg)
    raise TableError(f"{where}: cell {code!r} is not a known disposition (reader or reason outside the closed lists, or no advice for B)")


def _checked(pid: str, kind: str, c: Cell) -> Cell:
    want = REASON_PLACE.get(c.reason)
    if want and want != pid:
        raise TableError(f"{pid}/{kind}: reason {c.reason} is limited to {want}")
    return c


def _best(places, rel, fmt, in_worktree=False):
    """Places whose pattern fully matches rel for this format and scope, at the top priority (a list; one is the normal case)."""
    hit = [p for p in places if p.fmt in (fmt, "both") and (p.scope == "both" or not in_worktree) and re.fullmatch(p.regex, rel)]
    top = max((p.prio for p in hit), default=None)
    return [p for p in hit if p.prio == top]


def build_table(places, rows, require_census=False, census_proof=None) -> Table:
    ids = [p.id for p in places]
    if len(set(ids)) != len(ids):
        raise TableError("duplicate place id")
    if set(rows) != set(ids):
        raise TableError(f"rows and places differ: missing {sorted(set(ids) - set(rows))}, extra {sorted(set(rows) - set(ids))}")
    cells = {}
    for pid in ids:
        if len(rows[pid]) != len(KINDS):
            raise TableError(f"{pid}: {len(rows[pid])} cells, want {len(KINDS)}")
        for kind, code in zip(KINDS, rows[pid]):
            cells[(pid, kind)] = _parse(pid, kind, code)
            c = cells[(pid, kind)]
            if require_census and c.status == "O" and c.reason in NEEDS_PROOF and not (census_proof or {}).get((pid, kind)):
                raise TableError(f"{pid}/{kind}: O:{c.reason} has no census proof (no battery operation wrote that path)")
    for p in places:
        if p.scope not in ("gitdir", "both") or p.fmt not in ("files", "reftable", "both") or not p.samples:
            raise TableError(f"{p.id}: bad scope, format or no samples")
        re.compile(p.regex)
        for s in p.samples:
            for fmt in (("files", "reftable") if p.fmt == "both" else (p.fmt,)):
                got = _best(places, s, fmt)
                if [g.id for g in got] != [p.id]:
                    raise TableError(f"{p.id}: sample {s!r} ({fmt}) classifies to {[g.id for g in got]} (ambiguous or wrong)")
    return Table(tuple(places), cells)


def classify(rel: str, ref_format: str, is_git_dir=None):
    """Place id of a path relative to the git directory, or None (unclassified: the generic reader reads it). Never reads the file system
    itself; `is_git_dir(rel_dir)` answers git's own is_git_directory test for modules/<name> candidates (absent: not a git directory)."""
    if ref_format not in ("files", "reftable"):
        raise TableError(f"unknown ref format {ref_format!r}")
    parts = rel.split("/")
    if not rel or rel.startswith("/") or any(s in ("", ".", "..") for s in parts):
        raise TableError(f"not a normalised relative path: {rel!r}")
    if parts[0] == "modules" and is_git_dir is not None:
        for i in range(2, len(parts) + 1):
            if is_git_dir("/".join(parts[:i])):
                return "P8"
    plain = tuple(p for p in PLACES if not p.gitdir_test)
    got = _best(plain, rel, ref_format)
    if not got and parts[0] == "worktrees" and len(parts) > 2:
        got = _best(plain, "/".join(parts[2:]), ref_format, in_worktree=True)
    if len(got) > 1:
        raise TableError(f"{rel}: ambiguous {[g.id for g in got]}")
    return got[0].id if got else None


def load_exclusions(text=None) -> tuple:
    if text is None:
        with open(EXCLUSION_FILE, encoding="utf-8") as fh:
            text = fh.read()
    out, seen = [], set()
    for n, line in enumerate(text.splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        f = line.split("\t")
        if len(f) != 4:
            raise TableError(f"exclusion line {n}: {len(f)} fields, want 4 (path, status, decision, reason)")
        path, status, decision, reason = (x.strip() for x in f)
        if not path or path in seen or status not in EXCLUSION_STATUS or not reason:
            raise TableError(f"exclusion line {n}: empty or duplicate path, status outside {EXCLUSION_STATUS}, or no reason")
        if (status == "decided") != bool(decision):
            raise TableError(f"exclusion line {n}: a decided entry needs a decision id; a pending entry must not cite one")
        seen.add(path)
        out.append(Exclusion(path, status, decision, reason))
    return tuple(out)


def excluded_paths(exclusions) -> tuple:
    """Only a DECIDED entry is not read; a pending entry (lfs/) stays read by the generic reader."""
    return tuple(e.path for e in exclusions if e.status == "decided")


def render_guide_section(table: Table, exclusions) -> str:
    n = {s: sum(1 for c in table.cells.values() if c.status == s) for s in "SGOB"}
    L = [GUIDE_BEGIN, "", "### Coverage table (generated)", "",
         "Generated from `scripts/workable-items/id_allocator_places.py` and `id_allocator_exclusions.tsv`; do not edit by hand "
         "(`python3 scripts/workable-items/id_allocator_places.py --write-guide docs/guides/id_allocator_guide.md`). "
         "The scan does NOT use this table yet (a later slice switches it over).", "",
         f"{len(table.places)} places x {len(KINDS)} kinds = {len(table.cells)} cells: {n['S']} S (file reader), {n['G']} G (read through git), "
         f"{n['O']} O (out of scope, with a closed reason), {n['B']} B (blind). Every O cell that needs proof has census proof "
         f"(`tests/test_id_allocator_census.py`, measured with git {CENSUS_GIT_VERSION}, sha1 and sha256, files and reftable), "
         f"checked {'at load' if not CENSUS_PENDING else 'NOT YET (pending)'}.", "",
         "| Place | Description | Format | Scope | " + " | ".join(KINDS) + " |", "| --- | --- | --- | --- | " + " | ".join("---" for _ in KINDS) + " |"]
    for p in table.places:
        L.append(f"| {p.id} | {p.name} | {p.fmt} | {p.scope} | " + " | ".join(table.cells[(p.id, k)].describe().replace("|", "/") for k in KINDS) + " |")
    L += ["", "Closed O reasons: " + ", ".join(f"`{r}`" for r in O_REASONS) + ".", "", "Operator-recorded exclusion list:", ""]
    L += [f"- `{e.path}`: {e.status}" + (f" ({e.decision})" if e.decision else "") + f": {e.reason}" for e in exclusions] or ["- (empty)"]
    L += ["", f"Paths read only by the generic reader are those no place matches. Not read at all: the O places and the decided exclusions "
          f"({', '.join(excluded_paths(exclusions)) or 'none decided'}).", "", GUIDE_END]
    return "\n".join(L) + "\n"


def check_source_order(order=None) -> None:
    order = SOURCE_ORDER if order is None else order
    want = set(S_READERS) | set(G_READERS) | {"R_GENERIC"}
    if len(set(order)) != len(order) or set(order) != want:
        raise TableError(f"SOURCE_ORDER is not a permutation of the readers: missing {sorted(want - set(order))}, extra {sorted(set(order) - want)}")
    if order[-1] != "R_ORDER":
        raise TableError("SOURCE_ORDER must end with R_ORDER (K12 reads what the others found)")


check_source_order()
TABLE = build_table(PLACES, ROWS, require_census=not CENSUS_PENDING, census_proof=CENSUS_PROOF)
EXCLUSIONS = load_exclusions()


def _main(argv) -> int:
    if argv[1:2] == ["--render-guide"]:
        sys.stdout.write(render_guide_section(TABLE, EXCLUSIONS))
        return 0
    if argv[1:2] == ["--write-guide"] and len(argv) == 3:
        with open(argv[2], encoding="utf-8") as fh:
            text = fh.read()
        a, b = text.find(GUIDE_BEGIN), text.find(GUIDE_END)
        new = render_guide_section(TABLE, EXCLUSIONS).rstrip("\n")
        text = text[:a] + new + text[b + len(GUIDE_END):] if a >= 0 and b > a else text.rstrip("\n") + "\n\n" + new + "\n"
        with open(argv[2], "w", encoding="utf-8") as fh:
            fh.write(text)
        return 0
    sys.stderr.write("usage: id_allocator_places.py --render-guide | --write-guide GUIDE.md\n")
    return 2


if __name__ == "__main__":
    sys.exit(_main(sys.argv))
