# Follow-ups (round 4, gitenv class)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-11-15 |
| Last modified | 2026-12-05T12:45:05Z |
| Status | active |
| # | Item | Why it is open |
| --- | --- | --- |
| F1 | RESOLVED (merge_main/): origin/main merged twice (464cd498, then 584c287e) with merges only | Six plus one conflicts resolved with both sides kept; 17 main-only members scrubbed, 51 justified rows; census PASS with tracked=accounted=6113 and unclassified=0; two merge regressions found and fixed (test_timeout_tty.sh trailing-comment reachability, X15 STALE). See merge_main/README.md. |
| F2 | Labeler under a caller GIT_DIR | `scripts/multitrack/track_branch_label.sh` is scrubbed, so its label describes the cwd while the guard fallback describes GIT_DIR. Decide whether the labeler also follows the caller, then re-run B4_guard_label against the labeler path. |
| F3 | Reviewer mutants RV1 to RV3 survive | They hide git behind names the text census cannot see (no letters `git` on the line). Documented boundary; closing it needs a runtime instrument, not a text rule. |
| F4 | ECHO_ONLY limit | An echo/printf line that writes through a variable expansion is treated as non-writing for `subject-follows-caller`. |
| F5 | Extensionless non-executable files without a shebang | Counted as data, not members (fixture C2r4b2). |
| F6 | `progressive/evidence/PREFLIGHT_MANIFEST.json` | Pins hashes of touched files; already stale before this change and read by no script. Regenerate or retire it as its own item. |
| F7 | Behaviour sweep exclusions | 137 hermetic members that signal processes, push, use the network, a container or a device were not run (sweep/excluded_host_safety.tsv). They need a sandboxed run (network namespace, no signals to foreign processes). |
| F8 | Sweep side effects | One swept member writes agent-config links (.claude/, .gemini/, .qwen/, prompts/) into its cwd. Not a git-state change and outside the class, but a script that writes into the working tree when run without arguments is worth its own look (sweep/untracked_side_effects.txt). |
| F9 | Displaced shellcheck directives | insert_scrub4.py placed the scrub line between a `# shellcheck ...` directive and the line it was written for in 33 files (found by an awk scan during the merge), so the directive now applies to the scrub loop. Three of these files were checked and their shellcheck finding counts are unchanged; the rest were not checked. test_timeout_tty.sh was placed correctly. Move each scrub above its directive in a follow-up. |
| F10 | Full run of test_release_tooling_mutations.sh | 383 mutants; a 3 h budget reached 145 of them (all killed or recorded equivalent, except X15, which was fixed). STALE_ONLY=1 shows all 383 apply on c85e1908, and X15 is killed with --only, but the remaining about 238 mutants have no kill verdict on the merged tree. Needs a run of about 8 h (or sharding support in the suite). |
| F11 | Stale pinned SHA256SUMS entries | Scrubbing docs/qa/engine_created_at_2026_11_13/round2/test_apply_restore_plan.sh and the docs/qa/con227_234 tools changes their bytes, so their packs' SHA256SUMS lines are stale (some packs were already stale before). These are evidence records; regenerate them or note them in those packs. |
| F12 | `pinned-fixture` reason stretched | 49 rows use pinned-fixture for closed-round evidence tools that no suite runs (the reason was defined for a fixture a test compares or replays; one earlier row already used it this way). A dedicated reason (for example `closed-evidence-tool`) needs review. |
| F13 | LEGACY own-scrub placement | The LEGACY branch of the census (names_all + list_clear) does not check that the scrub precedes the first git write. This is pre-existing, and the mutant MG3 confirms only the names_all half. |
| F14 | Trailing-comment reachability fix in test_timeout_tty.sh | The new nocomment() tracks quotes per line only (a `#` inside a multi-line string can cut a line), so it can lose a reference (a false negative), never add one. The three control needles cover the shapes seen. |
