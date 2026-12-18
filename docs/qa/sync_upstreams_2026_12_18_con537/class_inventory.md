# Class inventory: work-tree compare of a failed write (CON-537 forward fix)

**Revision:** 1
**Last modified:** 2026-12-18T00:00:00Z

Class: "a function reads a tracked path of the work tree to compare it with git's object". Members found and closed:
`fs_blob_sha` (the only reader; inside the path-access layer), `work_tree_left_target_content` (the only caller),
`changed_tracked_paths` (parses `CHANGED_ARGS`, no filesystem access). Rule R5
(`docs/qa/sync_upstreams_2026_11_15_r9/class_inventory_write_paths.py`): violations 0, instrument SEES. Gate oracle
rows added for `CHANGED_ARGS` and `ls-tree -r -z <target>` (class `blind`, ok `(0,)`).
