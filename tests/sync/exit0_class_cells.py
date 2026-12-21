#!/usr/bin/env python3
"""tests/sync/exit0_class_cells.py -- CON-537 rev 3.1 (T4a): the generated cell set of the exit-0 class matrix.

Pure and deterministic: no git, no file system, no engine import. A cell is one point of the product
OP x CHAIN x HIDE x SIB x WOP x AGE x OUT (19 x 7 x 7 x 3 x 2 x 2 x 7 = 78,204 cells before `n-a`), identified by a sorted,
stable id. `classify(cell)` returns None for a runnable cell or a reason from the closed `NA_REASONS`; `expect_rc(cell)` is the
rc model of design rev 3 section 2.7a (RC-1..RC-4); `expect(cell)` derives the affected paths (B3) and the expected
observation per path (B4, section 2.3a) from the AXES only, never from engine output; `er_entry(cell)` is the expectation
register (ER-1..ER-9, a closed list; two matches are an instrument FAIL); `t_fast()` selects the blocking tier by the five rule
groups S1..S5 (S5 is the M-1 amendment of rev 3.1).

UNCONFIRMED until the T5a runner has run them (the B1/B4/B5 checks make a wrong expectation BLIND, never a pass): the `n-a`
rule texts below (the design names the reasons, not their predicates), `expected_obs` for the 13 ops the design measured only by
rule, and the RC-1..RC-4 rules for the 16 ops of section 2.7a that were not measured.

Usage: python3 -I tests/sync/exit0_class_cells.py [--count]     Classification: universal (section 11.4.17).
"""
import itertools
import sys

OPS = ("add-f", "add-x", "add-l", "mod", "mode-fx", "mode-xf", "f-to-l", "l-to-f", "l-retarget", "rm-f", "rm-x", "rm-l", "f-to-dir",
       "dir-to-f", "gl-add", "gl-update", "gl-rm", "rename-same-dir", "rename-cross-dir")
CHAINS = ("present", "leaf-only-deleted", "userdel-d1", "userdel-d2", "pre-symlink", "pre-nondir", "pre-unreadable")
HIDES = ("none", "hand-skip-worktree", "hand-assume-unchanged", "sparse-cone-excluded", "sparse-noncone-excluded",
         "sparse-no-pattern-file", "sparse-empty-pattern-file")
SIBS = ("none", "adds-sibling", "removes-others")
WOPS = ("checkout", "merge")
AGES = ("racy", "aged")
OUTS = ("ok", "old-left", "target-missing", "prefix", "foreign-edit", "foreign-oldbytes", "old-back-before-write")
AXES = (("op", OPS), ("chain", CHAINS), ("hide", HIDES), ("sib", SIBS), ("wop", WOPS), ("age", AGES), ("out", OUTS))
NA_REASONS = ("no-old-leaf", "op-has-no-content", "chain-not-applicable-to-add", "not-root-only", "chain-fixed-by-sparse",
              "hide-needs-index-entry", "old-left-needs-present-chain")
SPARSE = ("sparse-cone-excluded", "sparse-noncone-excluded", "sparse-empty-pattern-file")
HAND = ("hand-skip-worktree", "hand-assume-unchanged")
X = "a/x.txt"

# per OP: [(role, old class, new class)]; classes f x l g (dir children are f). A role names the path in the expectation.
PATHS = {
    "add-f": (("x", None, "f"),), "add-x": (("x", None, "x"),), "add-l": (("x", None, "l"),),
    "mod": (("x", "f", "f"),), "mode-fx": (("x", "f", "x"),), "mode-xf": (("x", "x", "f"),),
    "f-to-l": (("x", "f", "l"),), "l-to-f": (("x", "l", "f"),), "l-retarget": (("x", "l", "l"),),
    "rm-f": (("x", "f", None),), "rm-x": (("x", "x", None),), "rm-l": (("x", "l", None),),
    "f-to-dir": (("x", "f", None), ("x/c", None, "f")), "dir-to-f": (("x/c", "f", None), ("x", None, "f")),
    "gl-add": (("g", None, "g"),), "gl-update": (("g", "g", "g"),), "gl-rm": (("g", "g", None),),
    "rename-same-dir": (("x", "f", None), ("y", None, "f")), "rename-cross-dir": (("x", "f", None), ("b/y", None, "f")),
}
ADDS = ("add-f", "add-x", "add-l", "gl-add")


def cell_id(c):
    return "|".join(c[k] for k, _ in AXES)


def cells():
    """Every cell, as a dict, in the deterministic order of the axes (lexicographic by axis position; ids sort identically)."""
    for st in itertools.product(*[v for _, v in AXES]):
        yield dict(zip([k for k, _ in AXES], st))


def count():
    n = 1
    for _, v in AXES:
        n *= len(v)
    return n


def _has_old_leaf(op):
    return any(old is not None for (_, old, _) in PATHS[op][:1]) and op not in ADDS


def _has_content(op):
    """prefix / target-missing mean something only when the target is a regular file that carries bytes."""
    return any(new in ("f", "x") for (_, _, new) in PATHS[op])


def classify(c):
    """None (runnable) or the first `n-a` reason of the closed set."""
    op, chain, hide, sib, out = c["op"], c["chain"], c["hide"], c["sib"], c["out"]
    if hide in SPARSE and chain != "present":
        return "chain-fixed-by-sparse"
    if op in ADDS and chain == "leaf-only-deleted":
        return "chain-not-applicable-to-add"
    if sib != "none" and op not in ("mod", "add-f", "rm-f"):
        return "not-root-only"
    if hide in HAND and op in ADDS:
        return "hide-needs-index-entry"
    if out in ("old-left", "foreign-oldbytes", "old-back-before-write") and not _has_old_leaf(op):
        return "no-old-leaf"
    if out in ("prefix", "target-missing") and not _has_content(op):
        return "op-has-no-content"
    # T5a triage (measured with the real git, see the T5a triage report): with the parent chain removed or the leaf already
    # deleted the read-only-parent hook either does nothing (git recreates the directories and the write lands in full) or
    # the cell does not hold the old leaf, so `old-left` is not producible there (UNCONFIRMED for leaf-only-deleted: a write
    # landed despite the read-only parent; not root-caused).
    if out == "old-left" and chain != "present":
        return "old-left-needs-present-chain"
    if op == "gl-update" and out == "old-left":
        return "no-old-leaf"  # git does not write inside a submodule directory: the read-only parent changes nothing (measured: B1 W1, write whole)
    return None


def hook_role(c):
    """The role the after-write hooks (prefix, foreign-edit, target-missing, foreign-oldbytes) act on: the first path the target
    WRITES (a rename's new name, a directory-to-file's file, a file-to-directory's child); a removal has none and uses the primary."""
    for (r, _old, new) in PATHS[c["op"]]:
        if new is not None:
            return r
    return PATHS[c["op"]][0][0]


def has_leaf_on_disk(c):
    """A leaf exists on disk at the snapshot (CHAIN present, an op with an old leaf) -- the RC-1 condition."""
    return c["chain"] == "present" and _has_old_leaf(c["op"])


def expect_rc(c):
    """Expected rc class of git's write: "zero", "nonzero" or "rc-either" (design rev 3 section 2.7a RC-1..RC-4)."""
    hide, out, wop, age = c["hide"], c["out"], c["wop"], c["age"]
    if out == "old-left" and c["op"] in ("f-to-dir", "dir-to-f") and hide == "none":
        return "nonzero"  # measured (T5a): a file/directory swap in a read-only parent exits 128
    if out == "old-back-before-write" and wop == "merge":
        return "nonzero"  # measured: a merge with a read-only parent exits 1 ("unable to unlink")
    if hide in HAND:
        if has_leaf_on_disk(c) or (out == "old-back-before-write"):
            if out == "old-back-before-write":
                return "nonzero" if age == "aged" else "rc-either"  # RC-2
            return "nonzero"  # RC-1
        return "zero"  # RC-3
    return "zero"  # RC-4


def affected(c):
    """B3: the paths the write has to change, as roles (x, x/c, y, b/y, g, plus the sibling roles s and o)."""
    roles = [r for (r, _, _) in PATHS[c["op"]]]
    if c["sib"] == "adds-sibling":
        roles.append("s")
    elif c["sib"] == "removes-others":
        roles.append("o")
    return tuple(roles)


def _old_new(c, role):
    if role == "s":
        return (None, "f")
    if role == "o":
        return ("f", None)
    for (r, old, new) in PATHS[c["op"]]:
        if r == role:
            return (old, new)
    raise KeyError(role)


def expected_obs(c, role):
    """B4: the expected observation of one affected path when git returned 0 -- {Qraw, T, W, K, G} from the axes (design
    section 2.3a hide rule), never from engine output. W is a class: absent, d, f (a regular file, foreign bytes included), x, l."""
    old, new = _old_new(c, role)
    chain, hide, out = c["chain"], c["hide"], c["out"]
    q = {"present": "real", "leaf-only-deleted": "real", "userdel-d1": "missing", "userdel-d2": "missing", "pre-symlink": "symlink",
         "pre-nondir": "nondir", "pre-unreadable": "unreadable"}[chain]
    if old is None:
        q = "real"  # a path the target adds has no pre-write chain: the engine reads the chain after the write (measured, T5a)
    if hide in SPARSE:
        q = "missing"
    t = "absent" if new is None else new
    cls_w = {"g": "d"}
    primary = PATHS[c["op"]][0][0]
    if hide in SPARSE:
        w, k = "absent", "hidden"
    else:
        tw = cls_w.get(new, new) if new is not None else "absent"
        ow = cls_w.get(old, old) if old is not None else "absent"
        if c["op"] == "f-to-dir" and role == "x":
            tw = "d"  # the file's path becomes the directory that holds the child
        if c["op"] == "dir-to-f" and role == "x/c":
            tw = "absent" if out == "target-missing" else "blocked"  # the child's parent is now a file
        if out == "old-left" and role != primary and c["op"] == "rename-same-dir":
            w = "absent"  # the read-only parent holds both names: the new name cannot be created either (measured, T-fast run d)
        elif out in ("old-left", "old-back-before-write") and role != primary:
            w = tw  # the old leaf is kept only where the blocked/undone removal was (the primary); other paths are written
        elif role == hook_role(c):
            w = {"ok": tw, "old-left": ow, "target-missing": "absent", "prefix": "f", "foreign-edit": "f", "foreign-oldbytes": "f",
                 "old-back-before-write": ow}[out]
        elif out == "old-left" and role == primary:
            w = ow
        elif out == "old-back-before-write" and role == primary:
            w = ow
        else:
            w = tw
        k = "none"
        if (role == primary and hide == "hand-skip-worktree" and not has_leaf_on_disk(c) and new in ("f", "x", "l")
                and out != "target-missing"):
            k = "hidden"  # the one scenario that keeps the bit after a write (section 2.3a)
    pre_hidden = hide in ("hand-skip-worktree",) or hide in SPARSE
    # G (the D1 guard) needs the chain STILL missing after the write, i.e. no leaf was written under it (measured, T5a): a written leaf
    # recreates its parents, so the guard reads fail.
    g = "pass" if (q == "missing" and w == "absent" and pre_hidden) else "fail"
    return {"Qraw": q, "T": t, "W": w, "K": k, "G": g}


def expect(c):
    """The full expectation of a runnable cell: rc class, the affected roles and their expected observations."""
    if classify(c) is not None:
        return None
    return {"rc": expect_rc(c), "affected": affected(c), "obs": {r: expected_obs(c, r) for r in affected(c)}}


# ── the expectation register (closed list; a cell matching two entries is an instrument FAIL) ─────────────────────────────
def _content_op(c):
    return any(old is not None and new is not None for (_, old, new) in PATHS[c["op"]][:1])


def _oldbytes(c):
    """The old bytes put back: before the write (old-back) or as a foreign file after it, except the hidden-leafless case ER-5 owns."""
    return c["out"] == "old-back-before-write" or (
        c["out"] == "foreign-oldbytes" and not (c["hide"] == "hand-skip-worktree" and not has_leaf_on_disk(c)))


def _plain_hide(c):
    return c["hide"] in ("none", "hand-assume-unchanged", "sparse-no-pattern-file")


def _er10(c):
    """ER-10 (T5a triage): a RACY symlink leaf is compared by the R6 rule, which only has a compare for regular files (S2a review F1), so the
    engine says unsettled where a symlink write is whole. A known conservative limit of the unchanged R6 row, not a regression."""
    return c["age"] == "racy" and c["hide"] == "none" and c["chain"] == "present" and c["out"] == "ok" and c["op"] in ("f-to-l", "l-retarget", "f-to-dir")


def _er11(c):
    """ER-11 (T5a triage): racy x sparse-no-pattern-file x foreign edit reaches R6 with no usable conversion fact: unsettled, same limit."""
    return (c["age"] == "racy" and c["hide"] == "sparse-no-pattern-file" and c["chain"] == "present" and c["out"] == "foreign-edit"
            and c["op"] == "mod")


ER = (
    ("ER-1", "exit-nonzero", lambda c: expect_rc(c) == "nonzero"),
    ("ER-2", "not-done", lambda c: c["chain"] in ("pre-symlink", "pre-nondir", "pre-unreadable") and expect_rc(c) != "nonzero"),
    ("ER-4", "done", lambda c: (c["out"] == "foreign-edit" and _content_op(c) and not c["op"].startswith("gl-") and expect_rc(c) == "zero"
                                and c["chain"] not in ("pre-symlink", "pre-nondir", "pre-unreadable")
                                and c["hide"] in ("none", "hand-assume-unchanged", "sparse-no-pattern-file")
                                and not _er11(c))),
    # ER-6b (review r1 F-2, O-3): a gitlink update whose directory a user edited after the write, chain intact, is done by R4a (the
    # engine does not compare a submodule directory's content).
    ("ER-6b", "done", lambda c: (c["op"] == "gl-update" and c["out"] == "foreign-edit" and expect_rc(c) == "zero"
                                 and c["chain"] in ("present", "leaf-only-deleted") and _plain_hide(c))),
    # ER-6c (review r1 F-2): the same cell with the parent chain deleted by the user is MD-GL unsettled (the missing-chain deviation
    # that refuses what R4a alone would call done); this cell is the cell-level killer of MD-GL (design amendment M-1).
    ("ER-6c", "unsettled", lambda c: (c["op"] == "gl-update" and c["out"] == "foreign-edit" and expect_rc(c) == "zero"
                                      and c["chain"] in ("userdel-d1", "userdel-d2") and _plain_hide(c))),
    # ER-12 (review r1 F-5/F-2): gl-rm left an empty directory over a read-only parent: R4b calls it done, deliberately (a removed
    # gitlink's empty directory is the removal's own result).
    ("ER-12", "done", lambda c: (c["op"] == "gl-rm" and c["out"] == "old-left" and c["chain"] == "present" and expect_rc(c) == "zero")),
    ("ER-5", "not-done", lambda c: (c["out"] in ("foreign-edit", "foreign-oldbytes", "prefix") and c["hide"] == "hand-skip-worktree"
                                    and not has_leaf_on_disk(c) and expect_rc(c) == "zero" and c["chain"] not in
                                    ("pre-symlink", "pre-nondir", "pre-unreadable"))),
    ("ER-7", "not-done", lambda c: (_oldbytes(c) and expect_rc(c) == "zero"
                                    and c["chain"] in ("userdel-d1", "userdel-d2"))),
    ("ER-7b", "not-done", lambda c: (_oldbytes(c) and expect_rc(c) == "zero"
                                     and c["chain"] in ("present", "leaf-only-deleted"))),
    ("ER-10", "unsettled", _er10),
    ("ER-11", "unsettled", _er11),
    ("ER-9", "failed", lambda c: (c["out"] == "prefix" and c["hide"] in ("hand-skip-worktree", "hand-assume-unchanged",
                                                                        "sparse-no-pattern-file") and expect_rc(c) == "zero"
                                  and not (c["hide"] == "hand-skip-worktree" and not has_leaf_on_disk(c))
                                  and c["chain"] not in ("pre-symlink", "pre-nondir", "pre-unreadable"))),
)


def er_entries(c):
    return [(i, d) for (i, d, f) in ER if f(c)]


def er_entry(c):
    """(id, direction) of the single matching entry, or None. Two matches raise (instrument FAIL, section 4.3)."""
    m = er_entries(c)
    if len(m) > 1:
        raise ValueError("two ER entries match %s: %s" % (cell_id(c), [i for i, _ in m]))
    return m[0] if m else None


# ── T-fast: the blocking tier, five generated rule groups (rev 3 section 4.2 and the M-1 amendment) ─────────────────────────
def _grp(c):
    op, chain, hide, sib, wop, age, out = (c[k] for k, _ in AXES)
    g = []
    if (hide == "hand-skip-worktree" and sib == "none" and wop == "checkout" and op in ("mod", "mode-fx", "mode-xf", "f-to-l", "l-to-f")
            and chain in ("leaf-only-deleted", "userdel-d1", "userdel-d2")
            and out in ("ok", "prefix", "foreign-edit", "old-back-before-write")):
        g.append("S1")
    if (hide == "hand-skip-worktree" and sib == "adds-sibling" and wop == "checkout" and op == "mod" and chain == "userdel-d1"
            and out in ("ok", "prefix")):
        g.append("S1")
    if (hide in ("hand-assume-unchanged", "sparse-no-pattern-file") and sib == "none" and wop == "checkout" and op == "mod"
            and chain in ("present", "leaf-only-deleted", "userdel-d1")
            and out in ("ok", "prefix", "foreign-edit", "old-back-before-write")):
        g.append("S2")
    if hide in ("sparse-cone-excluded", "sparse-empty-pattern-file") and sib == "none" and wop == "checkout" and op == "mod" \
            and chain == "present" and out == "ok":
        g.append("S2")
    if hide == "none" and sib == "none" and out == "old-back-before-write":
        if wop == "checkout" and op in ("mod", "mode-fx", "f-to-l", "rm-f") and chain in ("present", "userdel-d1"):
            g.append("S3")
        if wop == "merge" and op == "mod" and chain in ("present", "userdel-d1"):
            g.append("S3")
    if hide == "none" and sib == "none" and wop == "checkout" and chain in ("present", "leaf-only-deleted", "userdel-d1", "userdel-d2"):
        if age == "aged" and out in ("ok", "old-left", "target-missing", "prefix"):
            g.append("S4")
        if age == "racy" and out in ("ok", "old-left"):
            g.append("S4")
    # S5 (M-1): gitlink updates / adds under a user-deleted parent with a foreign edit (MD-GL and MGL1 killers)
    if (hide == "none" and sib == "none" and wop == "checkout" and age == "aged" and op in ("gl-update", "gl-add")
            and chain in ("userdel-d1", "userdel-d2") and out == "foreign-edit"):
        g.append("S5")
    return g


def t_fast():
    """(cell, groups) for every runnable T-fast cell, in id order. The upper bound before `n-a` is 656 (652 + the 4 S5 cells)."""
    out = []
    for c in cells():
        gs = _grp(c)
        if gs and classify(c) is None:
            out.append((c, sorted(set(gs))))
    return out


def t_fast_upper_bound():
    return sum(1 for c in cells() if _grp(c))


if __name__ == "__main__":
    if "--count" in sys.argv:
        print(count(), t_fast_upper_bound(), len(t_fast()))
