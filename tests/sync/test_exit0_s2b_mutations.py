#!/usr/bin/env python3
"""tests/sync/test_exit0_s2b_mutations.py -- mutants of CON-537 S2b step 3 (the decision table wired into write_settled; D1, D2, D3).
Each mutant is ONE textual change of the engine; tests/sync/test_exit0_s2b.py (plus, for the pure-table mutants, the S2a suite)
runs against it through SYNC_ENGINE_PY. A mutant that survives, or whose anchor is missing or duplicated, exits 1.
M1..M15 are the design review's list (con537_s2b_dn/report.md); X1..X6 are this author's own; R7, R12, R15, R16 come from the
independent review of round 1 (con537_s2b); W7, W8, W21, W22 from the whole-range review (con537_whole), WH1a..f are this author's
mutants of the WH-1 / WH-1R fix. X1 is NOT equivalent (round-2 correction, F3): it turns the racy .gitattributes false
refusal (F4) into done; test_D3_23 pins the current behaviour.
Usage: python3 -I tests/sync/test_exit0_s2b_mutations.py [--only M1,M2]      Classification: universal (section 11.4.17).
"""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.path.join(HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py")
SUITES = [os.path.join(HERE, "test_exit0_s2b.py"), os.path.join(HERE, "test_exit0_s2a.py")]
MUTANTS = [
    ("M1", "H from the PRE-write tags", "            tags = ctx.post_tags()\n", "            tags = pre_tags\n"),
    ("M2", "no sparse-in-force guard in the table", "            h = h_effective(tags, p, ctx.sparse())\n", "            h = h_effective(tags, p, True)\n"),
    ("M3", "D1 does not require the post-walk parent to be missing",
     'h == "skip-worktree" and post["q"] == "missing" and (', 'h == "skip-worktree" and ('),
    ("M4", "D1 does not require the pre-write tag S or an added path", ' or (pre_tags is not None and pre_tags.get(p) == b"S")', " or True"),
    ("M5", "D1 reads a lower-case tag as S", 'pre_tags.get(p) == b"S"', 'pre_tags.get(p) in (b"S", b"s")'),
    ("M6", "R6 compares against the rendering under the PRE-write attributes",
     "rt = render_with_attrs(ctx.r, ctx.repo, obj(target), p, t_ent[1], budget)", "rt = render_with_attrs(ctx.r, ctx.repo, pre_head, p, t_ent[1], budget)"),
    ("M7", "R6 compares bytes without the class", "    if w == tcls and data == rt:\n", "    if data == rt:\n"),
    ("M8", "R6 renders without --attr-source (attributes of the work tree)",
     '["--attr-source", treeish, "cat-file", "--filters", "--path=" + os.fsdecode(p), blob]', '["cat-file", "--filters", "--path=" + os.fsdecode(p), blob]'),
    ("M9", "the racy rule ignores the sub-reason", 'if o.get("sub") == "racy" and o.get("conv") is False', 'if o.get("conv") is False'),
    ("M10", "R6 renders although a filter program is configured", 'o.get("conv") is False and o["T"] in _FXL', 'o.get("conv") is not None and o["T"] in _FXL'),
    ("M11", "R6 does not read the file with the no-follow walk status", '    if status != "ok":\n        return "unsettled"\n    rt = render_with_attrs',
     '    if False:\n        return "unsettled"\n    rt = render_with_attrs'),
    ("M12", "no blob-compare budget in the R6 compare", '    if budget[0] < 2:\n        return "unsettled"\n', ""),
    ("M13", "R6 shares the R5/R7 resolver (compare with the target only)",
     '        elif v == "compare-pre":\n            pending.append((p, o, pre_ent, t_ent))\n            continue\n',
     '        elif v == "compare-pre":\n            v = layer2_verdict(layer2_outcome(ctx, abs_b, p, tents[p][1], tents, budget)) if p in tents else "unsettled"\n'),
    ("M14", "a symlink entry is a symlink although core.symlinks is false", 'if c == "l" and not cmap[1]:', "if False:"),
    ("M15", "write_settled accepts anything but failed", '["verdict"] == "done"', '["verdict"] != "failed"'),
    ("X1", "the ancestor .gitattributes verdict is not required", '            if not attr_done[ga]:\n                return "unsettled"', "            if False:\n                return"),
    ("X2", "an untracked attribute file in the chain is ignored", 'elif path_kind(os.path.join(abs_b, ga)) != "absent":', "elif False:"),
    ("X3", "an unclassified R6 shape is done", '    if w == tcls and len(data) < len(rt) and rt.startswith(data):\n        return "failed"\n    return "unsettled"',
     '    if w == tcls and len(data) < len(rt) and rt.startswith(data):\n        return "failed"\n    return "done"'),
    ("X4", "the old content is not told from the target by (class, bytes) of the PRE rendering", '    if w == pcls and data == rp:\n        return "failed"',
     '    if w == pcls and data == rp and False:\n        return "failed"'),
    ("X5", "without a pre-write snapshot the table says done", '    if pre_snap is None or pre_index is None:\n        return bad', '    if pre_snap is None or pre_index is None:\n        return {"verdict": "done", "path": None}'),
    ("X6", "the D1 mapping needs no hidden tag", 'if o["Q"] == "missing" and h == "skip-worktree" and', 'if o["Q"] == "missing" and h != "unknown" and'),
    # round 2 (independent review R12, R15, R7; F1/F5/F6): the left-in-place old file in the usual (aged, not racy) case
    ("R12", "leaf identity always changed (a file left in place reads as a user's edit)",
     '                o["I"] = "same" if post["leaf"] == leaf0 else "changed"', '                o["I"] = "changed"'),
    ("R16", "leaf identity always same (a correctly replaced file reads as left in place)",
     '                o["I"] = "same" if post["leaf"] == leaf0 else "changed"', '                o["I"] = "same"'),
    ("R15", "R6: the raw pre blob left in place is done", '        if st2 == "ok" and oid == pre_ent[1]:\n            return "failed"',
     '        if st2 == "ok" and oid == pre_ent[1]:\n            return "done"'),
    ("R7", "the target tree read gets no answer -> done",
     '    tree_raw = read_target_tree(r, repo, target)\n    if tree_raw is None:\n        return bad\n    tents = tree_entries(tree_raw, gitlinks=True)',
     '    tree_raw = read_target_tree(r, repo, target)\n    if tree_raw is None:\n        return {"verdict": "done", "path": None}\n    tents = tree_entries(tree_raw, gitlinks=True)'),
    # whole-range review (WH-1 fix, WH-5, WH-6): reviewer mutants W7, W8, W21, W22 and the mutants of the WH-1 mappings
    ("W7", "C: only a symlink ancestor counts as a target change",
     'o["C"] = "yes" if ae is not None and entry_class(ae[0], cmap) in ("f", "x", "l", "g") else "no"',
     'o["C"] = "yes" if ae is not None and entry_class(ae[0], cmap) in ("l",) else "no"'),
    ("W8", "blocking ancestor off by one (grandparent)", '        if kind_of_mode(st.st_mode) != "dir":\n            return b"/".join(acc)',
     '        if kind_of_mode(st.st_mode) != "dir":\n            return b"/".join(acc[:-1])'),
    ("W21", "layer 2 compares although a conversion is configured", '    if attribute_file_unaccounted(abs_b, p, tents, tents) or ctx.conv():\n        return "undecidable"',
     '    if attribute_file_unaccounted(abs_b, p, tents, tents):\n        return "undecidable"'),
    ("W22", "an unknown X record reads as none", 'o["X"] = "none" if xy is None else xy if xy in (" M", " T", " D") else "other"',
     'o["X"] = "none" if xy is None else xy if xy in (" M", " T", " D") else "none"'),
    ("WH1a", "removal: the mapping applies for any pre-write Q (reviewer mutant A2)",
     'elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] == "missing":', 'elif o["W"] in ("absent", "d") and o["T"] == "absent":'),
    ("WH1b", "removal: no Q=missing mapping at all", '        elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] == "missing":',
     "        elif False:"),
    ("WH1e", "removal: the round-1 conjunct (post-walk parent still missing) restored (WH-1R)",
     'elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] == "missing":', 'elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] == "missing" and post["q"] == "missing":'),
    ("WH1f", "blocked path: the mapping applies for any pre-write Q (reviewer mutant A5)",
     'if o["Q"] == "missing" and o["C"] == "yes":', 'if o["C"] == "yes":'),
    ("WH1g", "removal: the mapping only for a leaf that is absent, not for a directory the write created (reviewer mutant V8, WH-1R2)",
     'elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] == "missing":', 'elif o["W"] == "absent" and o["T"] == "absent" and o["Q"] == "missing":'),
    ("WH1h", "removal: the mapping also for a file, link or unreadable leaf (reviewer mutant V1)",
     'elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] == "missing":', 'elif o["T"] == "absent" and o["Q"] == "missing":'),
    ("WH1i", "removal: the mapping also for a pre-write symlink or non-directory chain (reviewer mutant V5)",
     'elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] == "missing":', 'elif o["W"] in ("absent", "d") and o["T"] == "absent" and o["Q"] in ("missing", "symlink", "nondir"):'),
    ("WH1c", "blocked path: Q=missing becomes real although the target did not put the blocker there",
     'if o["Q"] == "missing" and o["C"] == "yes":', 'if o["Q"] == "missing":'),
    ("WH1d", "blocked path: no Q=missing mapping at all", 'if o["Q"] == "missing" and o["C"] == "yes":', "if False:"),
]


# Survivors argued EQUIVALENT (no observable verdict changes), each with its reason; a survivor outside this list exits 1.
EQUIVALENT = {
    "M12": "render_with_attrs counts the same budget and returns None when it is spent, so the early check only saves a git call",
    "WH1i": "for W=absent or d with T=absent the table rows read Q only in R0a (Q=unreadable); Q=symlink and Q=nondir are inside the domain and R2a / R2b ignore them, so mapping them to real changes no verdict (pinned by test_WH1R2_pin_a_pre_write_symlink_or_nondir_chain_with_the_path_absent_after_is_done_by_row_R2a)",
    "WH1c": "row R0 needs C=yes and R0b (W=blocked) is unsettled, so mapping Q=missing to real for a blocked path with C=no changes no verdict; the C test only states the intent",
}


def main():
    only = sys.argv[2].split(",") if len(sys.argv) > 2 and sys.argv[1] == "--only" else None
    src = open(ENGINE).read()
    scratch = tempfile.mkdtemp(prefix="s2bmut.")
    surv = []
    try:
        for mid, desc, a, b in MUTANTS:
            if only and mid not in only:
                continue
            if src.count(a) != 1:
                print(f"  {mid}: ANCHOR MISSING OR DUPLICATED ({src.count(a)})")
                surv.append(mid)
                continue
            mp = os.path.join(scratch, mid + ".py")
            with open(mp, "w") as f:
                f.write(src.replace(a, b))
            killed = False
            for suite in SUITES:
                p = subprocess.run(["python3", "-I", suite], env=dict(os.environ, SYNC_ENGINE_PY=mp), capture_output=True, text=True)
                if p.returncode:
                    killed = True
                    break
            print(f"  {mid}: {desc}: {'KILLED' if killed else 'SURVIVED'}")
            if not killed:
                surv.append(mid)
    finally:
        real, base_tmp = os.path.realpath(scratch), os.path.realpath(tempfile.gettempdir())
        if os.path.isdir(real) and os.path.dirname(real) == base_tmp and os.path.basename(real).startswith("s2bmut."):
            shutil.rmtree(real)
    print(f"s2b mutants: {len(MUTANTS)}, survivors {surv}")
    real = [x for x in surv if x not in EQUIVALENT]
    if surv != real:
        print("  argued equivalent: " + ", ".join("%s (%s)" % (x, EQUIVALENT[x]) for x in surv if x in EQUIVALENT))
    return 0 if not real else 1


sys.exit(main())
