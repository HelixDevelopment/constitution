# Class inventory: work-tree compare of a failed write (CON-537 forward fix)

**Revision:** 3
**Last modified:** 2026-12-18T12:00:00Z

Class: "a function reads a tracked path of the work tree to compare it with git's object". Members found and closed:
`fs_blob_sha` (the only reader; inside the path-access layer), `work_tree_left_target_content` (the only caller),
`changed_tracked_paths` (parses `CHANGED_ARGS`, no filesystem access). Rule R5
(`docs/qa/sync_upstreams_2026_11_15_r9/class_inventory_write_paths.py`): violations 0, instrument SEES. Gate oracle
rows added for `CHANGED_ARGS` and `ls-tree -r -z <target>` (class `blind`, ok `(0,)`).

## Round 2: behavioural members (class "a path of the work tree is neither old nor target after a failed write")

Each member has a real-git test (`Con537RealGit`, `RLIMIT_FSIZE` makes a real `merge --ff-only` fail) and a mutant:
modified (CF10), deleted (CF12), added-untracked and ignored (CF05), partial write (CF13, CF15), eol/smudge/ident
(CF14), case folding (CF16), changed `.gitattributes` (CF17), budget (CF18), unanswered `cat-file` (CF19),
undecidable (CF20), too large (CF21, CF22), FIFO/symlink swap (RM1, RM2), rename Y=R (RM3), short read (RM7).
Undecidable members are not settled.

## Round 3

The full decision-space inventory (36 rows: member, expected decision, proving test, breaking mutant) is
[settle-decision inventory](../../findings/con537_settle_decision_inventory.md). Round 3 closed: bytes end to end,
new directories, recreated files sorting first, binary partial writes, `core.ignorecase` spellings, edited and
untracked `.gitattributes`, non-deterministic filters (blamed, never run), assume-unchanged and skip-worktree,
non-ASCII symlinks, hash read races.
