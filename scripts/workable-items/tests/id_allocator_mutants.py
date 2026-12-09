"""Paired mutations (section 1.1) for scripts/workable-items/id_allocator.py.

Data only: read by test_id_allocator_mutation.sh. Each entry is
(name, find, replace, tests). `find` must occur exactly once in the tool; `tests` are unittest
names of test_id_allocator.py of which at least one must FAIL against the mutant.

M1-M8: the author's set (round 0). RM1-RM6: the independent reviewer's mutants of review round 1
(/mnt/DATA7TB/claude-tmp/rv-idalloc-r1/reviewer/mutants.py), adopted with their find and replace
text VERBATIM. R2-*: mutants of the round-2 fixes (F3 partial check, E3 tag peeling, E5 audit
order, E8 sibling worktrees, F1 git-env scrub).
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)

MUTANTS = [
    ("M1-no-db-on-other-refs",
     "blobs.setdefault(out.stdout.decode().strip(), sha)",
     "pass",
     ["test_next_skips_every_mention_and_db_on_other_refs", "test_audit_reports_collision"]),
    ("M2-no-mention-skip",
     "while self.used(n) is not None:",
     "while False:",
     ["test_next_skips_every_mention_and_db_on_other_refs"]),
    ("M3-overwrite-on-race",
     '"create {ref}',
     '"update {ref}',
     ["test_create_only_refuses_existing_ref_from_race", "test_race_loser_after_scan_never_overwrites"]),
    ("M4-unreadable-db-silent",
     'raise Blind(f"database copy {label} cannot be read: {e}") from e',
     "return",
     ["test_unreadable_db_copy_is_blind"]),
    ("M5-audit-blind",
     "if len(groups) > 1:",
     "if len(groups) > 2:",
     ["test_audit_reports_collision"]),
    ("M6-no-commit-scan",
     "for m in rx.finditer(body):",
     "for m in []:",
     ["test_next_skips_every_mention_and_db_on_other_refs"]),
    ("M7-no-prefix-boundary",
     'rb"(?<![A-Za-z0-9_])" + ',
     'b"" + ',
     ["test_check_used_and_free"]),
    ("M8-title-key-off",
     "or title_key(title) == title_key(t0)",
     "or title == t0",
     ["test_audit_status_note_is_same_item"]),
    # ---- reviewer mutants, verbatim
    ("RM1-max-ignores-reservations",
     "nums = list(self.db_ids) + list(self.reserved)",
     "nums = list(self.db_ids)",
     ["test_reservation_raises_max"]),
    ("RM2-local-branches-only",
     '"--format=%(objectname) %(objecttype) %(refname)").decode()',
     '"--format=%(objectname) %(objecttype) %(refname)", "refs/heads", RESERVED_NS).decode()',
     ["test_remote_tracking_ref_db_copy_counts"]),
    ("RM3-worktree-db-ignored",
     "if os.path.exists(work_db):",
     "if False:",
     ["test_working_tree_db_copy_counts"]),
    ("RM4-audit-created-at-rule-off",
     "if (created and c0 and created == c0) or title_key(title)",
     "if False or title_key(title)",
     ["test_audit_same_created_at_is_same_item"]),
    ("RM5-reserve-id-ignores-mentions",
     "        where = scan.used(n)\n        if where is not None:\n            if want is not None:",
     "        where = scan.used(n) if want is None else (\"reserved\" if n in scan.reserved else (\"db\" if n in scan.db_ids else None))\n        if where is not None:\n            if want is not None:",
     ["test_reserve_id_refuses_mentioned_only_id"]),
    ("RM6-tags-excluded",
     'if typ in ("commit", "tag")}',
     'if typ in ("commit",)}',
     ["test_annotated_tag_db_copy_counts"]),
    # ---- round-2 fixes
    ("R2-check-partial-free-is-ok",
     "return EXIT_BLIND if a.no_tree_scan else EXIT_OK",
     "return EXIT_OK",
     ["test_check_partial_free_is_not_a_pass"]),
    ("R2-json-partial-dropped",
     '"partial": a.no_tree_scan}',
     '"partial": False}',
     ["test_check_partial_free_is_not_a_pass"]),
    ("R2-no-sibling-worktrees",
     "    for wt in sibling_worktrees(top):",
     "    for wt in []:",
     ["test_sibling_worktree_uncommitted_db_counts"]),
    ("R2-tag-blob-not-read",
     'blob_path: dict[str, str] = {obj: "tag:" + obj[:8] for obj, typ in peeled.values() if typ == "blob"}',
     "blob_path: dict[str, str] = {}",
     ["test_tag_on_blob_is_read_not_blind"]),
    ("R2-audit-first-match-only",
     "                    parent[find(i)] = find(j)",
     "                    parent[find(i)] = find(j)\n                    break",
     ["test_audit_is_order_independent"]),
    ("R2-no-git-env-scrub",
     "    _ge_os.environ.pop(_ge_v, None)",
     "    pass",
     ["test_inherited_git_dir_is_ignored"]),
]


def apply_all(tool: str, sandbox: str) -> None:
    """Write <sandbox>/<name>.py per mutant and print name<TAB>tests; exit non-zero when a find
    text is not found exactly once or a mutation changes nothing."""
    import os
    import sys
    with open(tool) as fh:
        src = fh.read()
    for name, find, repl, tests in MUTANTS:
        if src.count(find) != 1:
            sys.exit(f"BLIND: {name}: mutation site found {src.count(find)} times")
        out = src.replace(find, repl)
        if out == src:
            sys.exit(f"BLIND: {name}: mutation changed nothing")
        with open(os.path.join(sandbox, name + ".py"), "w") as fh:
            fh.write(out)
        print(name + "\t" + ",".join(tests))


if __name__ == "__main__":
    import sys
    apply_all(sys.argv[1], sys.argv[2])
