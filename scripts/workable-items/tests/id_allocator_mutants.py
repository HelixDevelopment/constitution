"""Paired mutations (section 1.1) for scripts/workable-items/id_allocator.py.

Data only: read by test_id_allocator_mutation.sh. Each entry is
(name, find, replace, tests). `find` must occur exactly once in the tool; `tests` are unittest
names of test_id_allocator.py of which at least one must FAIL against the mutant.

Label meaning (the R-number is the REVISION of the tool the mutant targets, not a review round):
M1-M8   the author's set for revision 1 (the first commit).
RM1-RM6 the independent reviewer's mutants of review round 1
        (/mnt/DATA7TB/claude-tmp/rv-idalloc-r1/reviewer/mutants.py), find/replace text VERBATIM.
R2-*    the author's mutants for revision 2 (the fixes made in answer to review round 1: F3
        partial check, E3 tag peeling, E5 audit order, E8 sibling worktrees, F1 git-env scrub).
RV1-RV6 the independent reviewer's mutants of review round 2
        (/mnt/DATA7TB/claude-tmp/rv-idalloc-r2/reviewer/r2_mutants.py), find/replace VERBATIM.
R3-*    the author's mutants for revision 3 (the class-wide fixes in answer to review round 2):
        (a) worktree membership, (b) the int64 id domain, S3 URI quoting, S5 audit identity,
        S6 reserve budget, S7 tag messages / ref names / stash entries.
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
     "    for wt in member_worktrees(top, scan):",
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
    # ---- review round 2: reviewer mutants, verbatim
    ("RV1-sibling-unreadable-db-skipped",
     '            read_db(sib_db, f"worktree:{wt}:{db_path}", prefix, scan)',
     '            try:\n                read_db(sib_db, f"worktree:{wt}:{db_path}", prefix, scan)\n            except Blind:\n                pass',
     ["test_rv1_sibling_unreadable_db_is_blind"]),
    ("RV2-direct-tree-blob-refs-ignored",
     '    tips += sorted({sha for sha, typ, name in refs if typ in ("tree", "blob")} - set(tips))\n',
     '',
     ["test_rv2_lightweight_tag_on_blob_is_read"]),
    ("RV3-main-worktree-skipped",
     'if os.path.realpath(p) != me and os.path.isdir(p):',
     'if os.path.realpath(p) != me and os.path.isdir(p) and not os.path.isdir(os.path.join(p, ".git")):',
     ["test_rv3_main_worktree_db_counts_from_linked"]),
    ("RV4-tag-on-tree-text-not-read",
     'tree_set = {obj for obj, typ in peeled.values() if typ == "tree"}',
     'tree_set = set()',
     ["test_rv4_annotated_tag_on_tree_text_is_read"]),
    ("RV5-union-overwrites-link",
     '                    parent[find(i)] = find(j)',
     '                    parent[i] = find(j)',
     ["test_audit_is_order_independent"]),
    ("RV6-peel-skipped-commit-tips-only",
     'commit_tips = sorted({sha for sha in tips if peeled[sha][1] == "commit"})',
     'commit_tips = sorted({sha for sha, typ, name in refs if typ == "commit"})',
     ["test_annotated_tag_db_copy_counts"]),
    # ---- revision 3: one mutant per class member
    ("R3-member-no-common-dir",
     "if theirs is None or theirs[0] != mine[0] or theirs[1]",
     "if theirs is None or theirs[1]",
     ["test_member_requires_same_common_dir"]),
    ("R3-member-no-toplevel",
     " or theirs[1] != os.path.realpath(p):",
     ":",
     ["test_member_requires_toplevel_equal_to_path"]),
    ("R3-domain-db-unbounded",
     'n = check_domain(int(m.group(0)), f"database copy {label} ({atm_id[:40]})")',
     "n = int(m.group(0))",
     ["test_domain_db_row_over_int64_is_blind"]),
    ("R3-domain-ref-unbounded",
     'scan.reserved.add(check_domain(int(m.group(1)), f"reservation ref {name}"))',
     "scan.reserved.add(int(m.group(1)))",
     ["test_domain_reservation_ref_over_int64_is_blind"]),
    ("R3-domain-id-unbounded",
     "if not 1 <= n <= ID_MAX:",
     "if n < 1:",
     ["test_domain_given_id_over_int64_is_usage"]),
    ("R3-domain-mention-uncounted",
     'self.count("mentions_out_of_range")',
     "pass",
     ["test_domain_mention_over_int64_is_counted_not_used"]),
    ("R3-domain-next-output-unbounded",
     "        if n > ID_MAX:\n            raise Blind(f\"no free id left: the next candidate {self.prefix}",
     "        if False:\n            raise Blind(f\"no free id left: the next candidate {self.prefix}",
     ["test_domain_db_row_at_int64_leaves_no_room"]),
    ("R3-domain-reserve-output-unbounded",
     "        if n > ID_MAX:\n            raise Blind(f\"no free id left: the next candidate {scan.prefix}",
     "        if False:\n            raise Blind(f\"no free id left: the next candidate {scan.prefix}",
     ["test_reserve_never_reserves_above_int64"]),
    ("R3-uri-raw-path",
     'return Path(path).resolve().as_uri() + "?mode=ro"',
     'return f"file:{path}?mode=ro"',
     ["test_uri_metacharacters_in_paths"]),
    ("R3-audit-batch-stamp-is-identity",
     "return {k for k, v in seen.items() if v > 1}",
     "return set()",
     ["test_audit_batch_created_at_is_not_identity"]),
    ("R3-audit-advisory-dropped",
     "stamp_only.append((t0, title, created))",
     "pass",
     ["test_audit_created_at_only_merge_is_advisory"]),
    ("R3-reserve-skips-spend-budget",
     "n += 1  # a used number is skipped; only a LOST RACE spends the retry budget",
     "n += 1\n            lost += 1\n            if lost >= MAX_RACE_RETRIES:\n                raise Blind(\"budget\")",
     ["test_reserve_skips_do_not_consume_race_budget"]),
    ("R3-reserve-contention-as-refusal",
     'raise Blind(f"contention: lost {lost} reservation races in a row; nothing reserved")',
     'return None, f"gave up after {lost} reservation races"',
     ["test_reserve_lost_races_is_contention_not_refusal"]),
    ("R3-no-tag-messages",
     'for msg_sha, tag_text in tag_messages(top, [sha for sha, typ, name in refs if typ == "tag"]):',
     "for msg_sha, tag_text in []:",
     ["test_annotated_tag_message_is_read"]),
    ("R3-tag-chain-not-followed",
     "todo.append(obj.group(1).decode())",
     "pass",
     ["test_annotated_tag_message_is_read"]),
    ("R3-no-ref-names",
     'scan.note_mention(int(m.group(1)), "ref:" + name)',
     "pass",
     ["test_ref_name_is_read"]),
    ("R3-stash-reflog-tip-only",
     'entries = git(top, "log", "-g", "--format=%H", "refs/stash").decode().split()',
     'entries = git(top, "rev-parse", "refs/stash").decode().split()',
     ["test_older_stash_entries_are_read"]),
    ("R3-stash-not-a-tip",
     "commit_tips = sorted(set(commit_tips) | set(stash))",
     "commit_tips = sorted(set(commit_tips))",
     ["test_older_stash_entries_are_read"]),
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
