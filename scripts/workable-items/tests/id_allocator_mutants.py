"""Paired mutations (section 1.1) for scripts/workable-items/id_allocator.py.

Data only: read by test_id_allocator_mutation.sh. Each entry is
(name, find, replace, tests). `find` must occur exactly once in the tool; `tests` are unittest
names of test_id_allocator.py of which at least one must FAIL against the mutant.

Labels V2, V2R2, V2R3 and V2R4: the mutants of the structural replacement v2 and of its review rounds 1 to 4
(V2R4 also holds the round-5 enumeration of decision points).
Label meaning (the R-number is the REVISION of the tool the mutant targets, not a review round):
M1-M8   the author's set for revision 1 (the first commit).
RM1-RM6 the independent reviewer's mutants of review round 1
        (/mnt/DATA7TB/claude-tmp/rv-idalloc-r1/reviewer/mutants.py), find/replace text VERBATIM
        through revision 3; RM2 and RM3 are PORTED in revision 4 (see "Sites that moved" below).
R2-*    the author's mutants for revision 2 (the fixes made in answer to review round 1: F3
        partial check, E3 tag peeling, E5 audit order, E8 sibling worktrees, F1 git-env scrub).
RV1-RV6 the independent reviewer's mutants of review round 2
        (/mnt/DATA7TB/claude-tmp/rv-idalloc-r2/reviewer/r2_mutants.py), find/replace VERBATIM
        except RV3, PORTED in revision 4 (see "Sites that moved" below).
R3-*    the author's mutants for revision 3 (the class-wide fixes in answer to review round 2):
        (a) worktree membership, (b) the int64 id domain, S3 URI quoting, S5 audit identity,
        S6 reserve budget, S7 tag messages / ref names / stash entries.
RX1-RX4 the independent reviewer's mutants of review round 3
        (/mnt/DATA7TB/claude-tmp/rv-idalloc-r3.7EFGdJ/reviewer/r3_mutants.py); RX1, RX3 and RX4
        find/replace VERBATIM; RX2 PORTED (its site, the `git log --all *stash` message read, no
        longer exists in revision 4; the port removes the same input: the stash entries).
R4-*    the author's mutants for revision 4 (the structural round in answer to review round 3):
        F1 three-valued worktree membership, F1b worktree HEADs as tips, F2 digit runs bounded
        before int(), F3 NUL/length framing and fsdecode, strict presence of a database file.
RY*     the independent reviewer's mutants of review round 4
        (/mnt/DATA7TB/claude-tmp/rv-idalloc-r4.IeEsbI/reviewer/r4_mutants.py): RY1, RY2, RY4, RY5,
        RY16, RY17, RY18, RY23, RY26 find/replace VERBATIM; RY15 PORTED (its site, the 8000-byte
        binary skip, is gone in revision 5; the port reinstates that skip); RY7 INVERTED as
        R5-no-link-is-proof (the operator-brief N4 default makes the RY7 behaviour the bug).
R5-*    the author's mutants for revision 5 (the answer to review round 4): N1 every blob and
        every view (wide encodings, markup, containers, CANNOT READ, budget and depth), N3 empty
        id, N4 a prunable path without a .git link is "cannot tell", N7 arguments a command does
        not take, and the branches review round 4 named untested (no top level, internal error,
        half-written registration, stray registration file). Revision 6 replaced the extraction
        code, so every R5-* mutant whose site was there is PORTED (suffix -PORTED: the same input
        dropped or the same check removed on the code that now does that job); R5-no-bzip2,
        R5-depth-plus-one and R5-unreadable-silent still find their text.
RZ*     the independent reviewer's mutants of review round 5
        (/mnt/DATA7TB/claude-tmp/rv-idalloc-r5.gY36LE/reviewer/rz_mutants.py): RZ6 and RZ9
        find/replace as in the reviewer's file (RZ6 with revision 6's indentation); RZ2, RZ4, RZ5,
        RZ8, RZ13 PORTED. tests/id_allocator_rz_verbatim.py applies all seven VERBATIM to revision
        5 and runs the revision-6 tests against each.
R6-*    the author's mutants for revision 6 (the structural replacement in answer to review
        round 5): the code-unit-exact projection (BE order, non-ASCII mask), checked streams
        (Adler-32, gzip CRC-32, partial output kept), PDF filter chain (unknown filter, image
        filters), containers by parsing (offset candidates, tar, ar, end-of-central-directory),
        transforms (base64, URL-safe base64, quoted-printable, kerning, pretty-printed markup) and
        the budget (MemAvailable, the environment limit and its check, views charged, blobs above
        the budget streamed raw and reported).
RB*     the independent reviewer's mutants of the review of revision 6 (RB15, RB22, RB32).
R7-*    the author's mutants for revision 7 (different-notes advisory, all-tables database read).
RC*     the independent reviewer's mutants of the review of revision 7
        (/mnt/DATA7TB/claude-tmp/reviews/ida_r2/bin/my_mutants.py), RC1-RC10 find/replace VERBATIM.
R8-*    the author's mutants for revision 8 (the structural round in answer to that review):
        TEXT read as bytes (items and the other tables), each unordered advisory pair once, the
        notes field, full titles in JSON, distinct and widened one-line views.
RD*     the independent reviewer's mutants of the review of revision 8 (review r4,
        /mnt/DATA7TB/claude-tmp/rv_ida4.AXFUjl/rv/my_mutants.py): RD1-RD4 and RD6-RD9
        find/replace VERBATIM (RD5 not adopted). A test name in this file may be a SUBSTRING
        (unittest -k): "test_r9_db_dbopt_" selects every generated --db cell.
R9-*    the author's mutants for revision 9 (the answer to that review): contentless FTS is
        CANNOT READ (and an external-content table is not), items cells decoded losslessly.
RE1-RE8 the independent reviewer's mutants of the review of revision 9 (review r5,
        /mnt/DATA7TB/claude-tmp/reviews/ida_r5_review.dzqDtb/mut/RV1.py ... RV8.py), renamed RE*
        because RV* already names the round-2 set. Revision 10 replaced the read code, so
        RE1-RE3, RE7 and RE8 are PORTED to the new sites (same input dropped, same check removed
        or same decoder); RE4 and RE5 find/replace VERBATIM; RE6 is the reviewer's change with
        the find text cut to the changed expression. tests/id_allocator_rv_verbatim.py applies
        all eight byte-for-byte to revision 9 and runs the revision-10 tests against each.
R10-*   the author's mutants for revision 10 (the structural replacement in answer to that
        review): the private snapshot (all three parts, two agreeing reads, retry), the
        catalogue-based table list, the virtual-table proof (xinfo, hidden column, integrity
        check, scan, NULL cells), ASCII-only whitespace folding.
R10-decoder-* generated: every decoder error handler on every decoded items field, minus the
        ones a named mutant already covers.
*-PORTED (revision 10) the 26 mutants of earlier revisions whose site moved into the new read
        code (_RETIRED_R10 lists the names they replace); each removes the same input or check.
RW1, RW9 the independent reviewer's mutants of review r6 (the review of revision 10,
        /mnt/DATA7TB/claude-tmp/reviews/ida_r6_review/mut/make_mutants.py) that survived revision
        10, find/replace VERBATIM; RW2 is recorded as EQUIVALENT (reason at _REVIEW_R6).
R11-*   the author's mutants for revision 11 (the answer to that review): parts opened without
        waiting, regular files only, the size limit, the resolved path, the super-journal record,
        the stored-NULL proof (sentinel, target column, rows not matched by rowid), the column name
        that is not UTF-8.
*-PORTED11 (revision 11) the 6 mutants whose site moved in revision 11 (_RETIRED_R11).

Sites that moved in revision 5: M6, R4-commit-body-cut-at-nul and R4-commit-body-cut-at-soh now
find the `note_texts(body, ...)` call; the five cannot-tell mutants find `scan.incomplete()`.

Sites that moved in revision 4 (the mutation is the same, the find text follows the code; each is
listed so a reader can check the port): M1, RM2, RM3, RV3 (PORT: revision 3 skipped entries whose
.git is a directory through an isdir() filter; revision 4 has no such filter, so the port drops
member entries whose .git is a directory), R2-check-partial-free-is-ok, R2-json-partial-dropped,
R2-no-sibling-worktrees, R3-member-no-common-dir, R3-member-no-toplevel, R3-domain-db-unbounded,
R3-domain-ref-unbounded, R3-domain-id-unbounded, R3-reserve-contention-as-refusal, R3-no-ref-names,
R3-stash-reflog-tip-only, R3-stash-not-a-tip.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 - the census gate accepts this scrub only in the "...".split() shape (git_env_class_census.py py_top_scrub)
    _ge_os.environ.pop(_ge_v, None)

MUTANTS = [
    ("M1-no-db-on-other-refs",
     "blobs.setdefault(blob, tip)",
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
     ["test_unreadable_db_copy_is_blind", "runtime_error_in_generated_column",
      "test_r12_runtime_error_after_checks_is_blind_with_its_text"]),
    ("M5-audit-blind",
     "if len(groups) > 1:",
     "if len(groups) > 2:",
     ["test_audit_reports_collision"]),
    ("M6-no-commit-scan",
     '        note_texts(body, rx, scan, "commit:" + h[:8])',
     "        pass",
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
     '"--format=%(objectname) %(objecttype) %(refname)%00")',
     '"--format=%(objectname) %(objecttype) %(refname)%00", "refs/heads", RESERVED_NS)',
     ["test_remote_tracking_ref_db_copy_counts"]),
    ("RM3-worktree-db-ignored",
     'if db_present(work_db, f"worktree:{db_path}"):',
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
     "return EXIT_BLIND if unknown_part else EXIT_OK",
     "return EXIT_OK",
     ["test_check_partial_free_is_not_a_pass"]),
    ("R2-json-partial-dropped",
     '"partial": a.no_tree_scan or scan.incomplete(),',
     '"partial": False,',
     ["test_check_partial_free_is_not_a_pass"]),
    ("R2-no-sibling-worktrees",
     "    for wt in members:",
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
     '        if verdict == "member":\n            members.append(p)',
     '        if verdict == "member" and not os.path.isdir(os.path.join(p, ".git")):\n            members.append(p)',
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
     '    if theirs != mine:\n        return "not", "git there reports another repository"',
     '    if False:\n        return "not", "git there reports another repository"',
     ["test_member_requires_same_common_dir"]),
    ("R3-member-no-toplevel",
     "    if their_top != os.path.realpath(p):",
     "    if False:",
     ["test_member_requires_toplevel_equal_to_path"]),
    ("R3-domain-db-unbounded",
     'n = check_domain(m.group(0), f"database copy {label} ({atm_id[:40]})")',
     "n = int(m.group(0))",
     ["test_domain_db_row_over_int64_is_blind"]),
    ("R3-domain-ref-unbounded",
     'scan.reserved.add(check_domain(m.group(1), f"reservation ref {show(name)}"))',
     "scan.reserved.add(int(m.group(1)))",
     ["test_domain_reservation_ref_over_int64_is_blind"]),
    ("R3-domain-id-unbounded",
     "n = parse_digits(m.group(1))",
     "n = int(m.group(1))",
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
     'raise Blind(f"contention: lost {lost} reservation races; nothing reserved")',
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
     'scan.note_mention(m.group(1), "ref:" + show(name))',
     "pass",
     ["test_ref_name_is_read"]),
    ("R3-stash-reflog-tip-only",
     'entries = git(top, "log", "-g", "--format=%H", "refs/stash").decode("ascii").split()',
     'entries = git(top, "rev-parse", "refs/stash").decode("ascii").split()',
     ["test_older_stash_entries_are_read"]),
    ("R3-stash-not-a-tip",
     "commit_tips = sorted(set(commit_tips) | set(stash) | set(heads))",
     "commit_tips = sorted(set(commit_tips) | set(heads))",
     ["test_older_stash_entries_are_read"]),
    # ---- review round 3: reviewer mutants (RX1, RX3, RX4 verbatim; RX2 ported, see the header)
    ("RX1-stash-untracked-commit-dropped",
     "        for k in (2, 3):",
     "        for k in (2,):",
     ["test_r4_stash_untracked_commit_is_read"]),
    ("RX2-older-stash-messages-not-logged",
     "walk = sorted(set(stash) | set(heads))",
     "walk = sorted(set(heads))",
     ["test_r4_older_stash_message_is_read"]),
    ("RX3-no-atm_id-column-is-silent",
     '                raise Blind(f"database copy {label} has no items.atm_id column")',
     '                return',
     ["test_r4_db_without_atm_id_column_is_blind"]),
    ("RX4-lost-race-number-not-marked",
     "        scan.reserved.add(n)\n        if want is not None:",
     "        if want is not None:",
     ["test_race_loser_after_scan_never_overwrites", "test_reserve_skips_do_not_consume_race_budget",
      "test_concurrent_reservations_are_distinct"]),
    # ---- revision 4, F1: membership has three outcomes; every "cannot tell" turned into "not"
    ("R4-absent-registered-is-not",
     '            return "unknown", (f"{kind} worktree whose path',
     '            return "not", (f"{kind} worktree whose path',
     ["test_r4_locked_absent_worktree_is_blind", "test_r4_cannot_tell_semantics_per_command"]),
    ("R4-unexaminable-path-is-not",
     '            return "unknown", f"the path cannot be examined ({e.strerror})"',
     '            return "not", "x"',
     ["test_r4_unsearchable_parent_is_blind"]),
    ("R4-prunable-unexaminable-path-is-not",
     '            return "unknown", f"prunable, and the path cannot be examined ({e.strerror})"',
     '            return "not", "x"',
     ["test_r4_unsearchable_parent_is_blind"]),
    ("R4-prunable-unexaminable-link-is-not",
     '            return "unknown", f"prunable, and its .git link cannot be examined ({e.strerror})"',
     '            return "not", "x"',
     ["test_r4_prunable_unreadable_path_is_blind"]),
    ("R4-git-failing-is-not",
     '        return "unknown", f"git cannot run there: {err}"',
     '        return "not", "x"',
     ["test_r4_git_refusing_inside_worktree_is_blind", "test_r4_dubious_ownership_worktree_is_blind"]),
    ("R4-prunable-is-proof",
     '    if "prunable" in rec:\n        # git also prints',
     '    if "prunable" in rec:\n        return "not", "prunable"\n        # git also prints',
     ["test_r4_prunable_unreadable_path_is_blind", "test_r4_unsearchable_parent_is_blind"]),
    ("R4-unlisted-registrations-ignored",
     "    scan.unknown.extend(unlisted_registrations(mine, listed))",
     "    pass",
     ["test_r4_unlisted_registration_is_blind"]),
    ("R4-unreadable-gitdir-skipped",
     '            out.append({"path": ent.path, "reason": f"registration {show(ent.name)}: its gitdir file "',
     '            continue\n            out.append({"path": ent.path, "reason": f"registration {show(ent.name)}: its gitdir file "',
     ["test_r4_unlisted_registration_is_blind"]),
    ("R4-relative-gitdir-wrong-base",
     "            target = os.path.join(ent.path, target)",
     "            target = os.path.join(common, target)",
     ["test_r4_relative_gitdir_registration_is_read"]),
    ("R4-next-ignores-cannot-tell",
     '    if a.command == "next":\n        if scan.incomplete():',
     '    if a.command == "next":\n        if False:',
     ["test_r4_locked_absent_worktree_is_blind"]),
    ("R4-reserve-ignores-cannot-tell",
     "    if scan.incomplete():\n        print(blind_unknown, file=sys.stderr)\n        return EXIT_BLIND\n    try:\n        n, info",
     "    if False:\n        print(blind_unknown, file=sys.stderr)\n        return EXIT_BLIND\n    try:\n        n, info",
     ["test_r4_cannot_tell_semantics_per_command"]),
    ("R4-check-cannot-tell-is-free",
     "unknown_part = a.no_tree_scan or scan.incomplete()",
     "unknown_part = a.no_tree_scan",
     ["test_r4_cannot_tell_semantics_per_command"]),
    ("R4-json-cannot-tell-not-partial",
     '"partial": a.no_tree_scan or scan.incomplete(),',
     '"partial": a.no_tree_scan,',
     ["test_r4_cannot_tell_semantics_per_command"]),
    ("R4-audit-cannot-tell-is-clean",
     "        return EXIT_BLIND if scan.incomplete() else EXIT_OK",
     "        return EXIT_OK",
     ["test_r4_cannot_tell_semantics_per_command"]),
    # ---- revision 4, F1b: the HEAD of every registered worktree is a tip
    ("R4-heads-not-db-tips",
     "commit_tips = sorted(set(commit_tips) | set(stash) | set(heads))",
     "commit_tips = sorted(set(commit_tips) | set(stash))",
     ["test_r4_current_detached_head_db_counts", "test_r4_prunable_worktree_head_db_counts"]),
    ("R4-prunable-head-not-recorded",
     '            if head.strip("0"):   # an unborn branch has the all-zero HEAD',
     '            if head.strip("0") and "prunable" not in rec:',
     ["test_r4_prunable_worktree_head_db_counts"]),
    ("R4-tree-tips-no-db",
     "    for tip in commit_tips + tree_tips:",
     "    for tip in commit_tips:",
     ["test_r4_tag_on_tree_db_copy_counts"]),
    # ---- revision 4, F3: framing and decoding
    ("R4-worktree-path-first-line",
     '        p = os.fsdecode(rec["worktree"])',
     '        p = os.fsdecode(rec["worktree"].split(b"\\n")[0])',
     ["test_r4_newline_in_worktree_path_is_read"]),
    ("R4-worktree-path-utf8",
     '        p = os.fsdecode(rec["worktree"])',
     '        p = rec["worktree"].decode("utf-8", "replace")',
     ["test_r4_non_utf8_worktree_path_is_read"]),
    ("R4-commit-body-cut-at-nul",
     '        note_texts(body, rx, scan, "commit:" + h[:8])',
     '        note_texts(body.split(b"\\0")[0], rx, scan, "commit:" + h[:8])',
     ["test_r4_nul_in_commit_message_is_read"]),
    ("R4-commit-body-cut-at-soh",
     '        note_texts(body, rx, scan, "commit:" + h[:8])',
     '        note_texts(body.split(b"\\x01")[0], rx, scan, "commit:" + h[:8])',
     ["test_r4_soh_in_commit_message_is_read"]),
    ("R4-ref-name-utf8-strict",
     "os.fsdecode(parts[2])",
     'parts[2].decode("utf-8")',
     ["test_r4_non_utf8_ref_name_is_read"]),
    ("R4-stdout-strict",
     '        sys.stdout.reconfigure(errors="backslashreplace")',
     "        pass",
     ["test_r4_non_utf8_worktree_path_is_read"]),
    ("R4-lazy-fetch-allowed",
     '    env.update(GIT_NO_LAZY_FETCH="1", GIT_LITERAL_PATHSPECS="1")',
     '    env.update(GIT_LITERAL_PATHSPECS="1")',
     ["test_r4_partial_clone_is_blind_without_fetch"]),
    # ---- revision 4, F2: digit runs are bounded before int()
    ("R4-digits-int-first",
     '    t = s.lstrip("0") or "0"',
     "    t = str(int(s))",
     ["test_r4_digit_parser_bounds", "test_r4_zero_padded_run_is_one_number_everywhere"]),
    ("R4-digits-no-length-bound",
     "    if len(t) > len(_ID_MAX_DIGITS) or (len(t) == len(_ID_MAX_DIGITS) and t > _ID_MAX_DIGITS):",
     "    if False:",
     ["test_r4_long_digit_runs_are_counted_not_usage", "test_r4_digit_parser_bounds"]),
    ("R4-digits-equal-length-unbounded",
     " or (len(t) == len(_ID_MAX_DIGITS) and t > _ID_MAX_DIGITS)",
     "",
     ["test_r4_digit_parser_bounds"]),
    ("R4-zeros-not-stripped",
     '    t = s.lstrip("0") or "0"',
     "    t = s",
     ["test_r4_zero_padded_run_is_one_number_everywhere"]),
    ("R4-blob-id-skipped",
     "        atm_id = _text(atm_id)  # a BLOB id is still an id: sqlite stores what it is given",
     "        pass",
     ["test_r4_blob_atm_id_is_counted"]),
    # ---- revision 4: sources and strict presence
    ("R4-malformed-reservation-skipped",
     "                continue\n        for m in rx.finditer(os.fsencode(name)):",
     "            continue\n        for m in rx.finditer(os.fsencode(name)):",
     ["test_r4_malformed_reservation_ref_is_text"]),
    ("R4-presence-unexaminable-is-absent",
     '    except OSError as e:\n        raise Blind(f"{label}: the database file cannot be examined ({e.strerror})") from e',
     "    except OSError:\n        return False",
     ["test_r4_unreadable_db_directory_is_blind"]),
    ("R4-presence-dangling-link-is-absent",
     '        raise Blind(f"{label}: a symbolic link to a file that does not exist")',
     "        return False",
     ["test_r4_dangling_symlink_db_is_blind"]),
    ("R4-presence-directory-is-absent",
     '        raise Blind(f"{label}: not a regular file")',
     "        return False",
     ["test_r4_db_path_directory_is_blind"]),
    ("R4-tree-db-symlink-read",
     '        if mode == b"120000":',
     "        if False:",
     ["test_r4_db_symlink_in_tree_is_blind"]),
    ("R4-db-path-escape-allowed",
     '    if not db_path or db_path.startswith("/") or any(p in ("", ".", "..") for p in db_path.split("/")):',
     "    if not db_path:",
     ["test_r4_db_path_must_be_relative_inside"]),
    # ---- review round 4 (rv-idalloc-r4.IeEsbI/reviewer/r4_mutants.py): RY1, RY2, RY4, RY5, RY16,
    # RY17, RY18, RY23, RY26 find/replace VERBATIM; RY15 PORTED (its site, the 8000-byte binary
    # window, was removed by the N1 fix; the port restores the skip); RY7 INVERTED (its site now
    # answers "cannot tell" per N4; R5-no-link-is-proof restores the old proof).
    ("RY1-bound-itself-over", "(len(t) == len(_ID_MAX_DIGITS) and t > _ID_MAX_DIGITS)",
     "(len(t) == len(_ID_MAX_DIGITS) and t >= _ID_MAX_DIGITS)",
     ["test_r4_digit_parser_bounds", "test_domain_given_id_over_int64_is_usage"]),
    ("RY2-length-bound-plus-one", "if len(t) > len(_ID_MAX_DIGITS) or",
     "if len(t) > len(_ID_MAX_DIGITS) + 1 or",
     ["test_r5_ry2_twenty_digit_given_id_is_usage"]),
    ("RY4-next-free-bound-plus-one", "        if n > ID_MAX:\n            raise Blind(f\"no free id left: the next candidate {self.prefix}",
     "        if n > ID_MAX + 1:\n            raise Blind(f\"no free id left: the next candidate {self.prefix}",
     ["test_domain_db_row_at_int64_leaves_no_room"]),
    ("RY5-reserve-bound-ge", "        if n > ID_MAX:\n            raise Blind(f\"no free id left: the next candidate {scan.prefix}",
     "        if n >= ID_MAX:\n            raise Blind(f\"no free id left: the next candidate {scan.prefix}",
     ["test_r5_ry5_reserve_takes_the_bound_itself"]),
    ("RY15-binary-window-PORTED",
     '        note_texts(data, rx, scan, "tree:" + blob_path[sha])',
     '        if b"\\0" in data[:8000]:\n            continue\n        note_texts(data, rx, scan, "tree:" + blob_path[sha])',
     ["test_r5_binary_window_mention_is_read", "test_r5_tracked_sqlite_copy_at_other_path_is_read"]),
    ("RY16-race-budget-gt", "if lost >= MAX_RACE_RETRIES:", "if lost > MAX_RACE_RETRIES:",
     ["test_reserve_lost_races_is_contention_not_refusal"]),
    ("RY17-unborn-head-is-tip", "if head.strip(\"0\"):", "if True:",
     ["test_r5_ry17_unborn_worktree_head_is_not_a_tip"]),
    ("RY18-stash-index-commit-dropped", "for k in (2, 3):", "for k in (3,):",
     ["test_r5_ry18_stash_index_commit_is_read"]),
    ("RY23-id-zero-accepted", "if n is None or n < 1:", "if n is None or n < 0:",
     ["test_r5_ry23_id_zero_is_usage"]),
    ("RY26-unreadable-registrations-silent", "    except FileNotFoundError:\n        return []\n    except OSError as e:\n        return [{\"path\": adm,",
     "    except OSError:\n        return []\n    except Exception as e:\n        return [{\"path\": adm,",
     ["test_r5_ry26_unreadable_registrations_is_blind"]),
    # ---- revision 5, N1: every view of every blob (content a source skipped). Revision 6 replaced
    # the extraction structure, so every one of these is PORTED: the same mutation (the same input
    # dropped or the same check removed) on the code that now does that job.
    ("R5-no-wide-views-PORTED",
     '    if b"\\0" in data:\n        for enc, off in _WIDE:',
     '    if False:\n        for enc, off in _WIDE:',
     ["test_r5_wide_encodings_are_read", "test_r5_wide_commit_message_is_read"]),
    ("R5-wide-tail-not-padded-PORTED",
     "    n = (len(data) - off) // unit\n",
     "    n = (len(data) - off) // unit - 1\n",
     ["test_r5_wide_mention_at_end_of_blob_is_read"]),
    ("R5-wide-one-alignment-PORTED",
     ('_WIDE = (("utf-16-le", 0), ("utf-16-le", 1), ("utf-16-be", 0), ("utf-16-be", 1),\n'
     '         ("utf-32-le", 0), ("utf-32-le", 1), ("utf-32-le", 2), ("utf-32-le", 3),\n'
     '         ("utf-32-be", 0), ("utf-32-be", 1), ("utf-32-be", 2), ("utf-32-be", 3))'),
     '_WIDE = (("utf-16-le", 0),)',
     ["test_r5_wide_encodings_are_read"]),
    ("R5-no-markup-view-PORTED",
     "        for rx in (_TAG, _TAG_WS):",
     "        for rx in ():",
     ["test_r5_markup_split_mention_is_read", "test_r5_compressed_containers_are_read"]),
    ("R5-no-containers-PORTED",
     "    for inner in _containers(data, budget, depth):",
     "    for inner in ():",
     ["test_r5_compressed_containers_are_read", "test_r5_pdf_flate_stream_is_read"]),
    ("R5-prefilter-drops-zip-PORTED",
     '    if data[:4] in (b"PK\\x03\\x04", b"PK\\x05\\x06") or _find_eocd(data) >= 0:',
     '    if data[:4] in (b"PK\\x03\\x04", b"PK\\x05\\x06"):',
     ["test_r6_container_inside_a_wrapper_is_read"]),
    ("R5-no-gzip-PORTED", "    if _gzip_header_ok(data, 0):", "    if False:",
     ["test_r5_compressed_containers_are_read", "test_r5_unreadable_container_is_partial"]),
    ("R5-no-zstd-PORTED", '    if data[:4] == b"\\x28\\xb5\\x2f\\xfd":', "    if False:",
     ["test_r5_zstd_container_is_read"]),
    ("R5-zstd-reader-assumed-absent", "if _zstd is None:", "if True:",
     ["test_r5_zstd_container_is_read"]),
    ("R5-no-bzip2", 'if data[:3] == b"BZh" and data[4:10] == b"1AY&SY":', "if False:",
     ["test_r5_compressed_containers_are_read"]),
    ("R5-no-xz-PORTED", "    if _xz_header_ok(data, 0):", "    if False:",
     ["test_r5_compressed_containers_are_read"]),
    ("R5-no-zip-PORTED", '    if data[:4] in (b"PK\\x03\\x04", b"PK\\x05\\x06") or _find_eocd(data) >= 0:', "    if False:",
     ["test_r5_compressed_containers_are_read"]),
    ("R5-no-pdf-PORTED", '    if b"%PDF-" in data[:1024]:', "    if False:",
     ["test_r5_pdf_flate_stream_is_read", "test_r6_pdf_image_filter_is_not_unreadable",
      "test_r6_damaged_streams_are_unknown_decoded_part_kept"]),
    ("R5-7z-is-empty-PORTED", '            raise _Partial(b"", f"{name}: no reader for this format")',
     "            return iter(())",
     ["test_r5_unsupported_archive_is_partial"]),
    ("R5-expand-error-is-not-a-container-PORTED",
     "        raise Unreadable(str(e)) from None",
     "        return",
     ["test_r5_unreadable_container_is_partial"]),
    ("R5-expansion-unbounded-PORTED",
     "        self.left -= n\n        if self.left < 0:",
     "        self.left -= n\n        if False:",
     ["test_r5_expansion_budget"]),
    ("R5-depth-plus-one", "        if depth >= MAX_DEPTH:", "        if depth > MAX_DEPTH:",
     ["test_r5_expansion_depth"]),
    ("R5-unreadable-silent",
     '        scan.unreadable.append({"path": where, "reason": str(e)})',
     "        pass",
     ["test_r5_unreadable_container_is_partial", "test_r5_unsupported_archive_is_partial"]),
    ("R5-unreadable-not-partial",
     "        return bool(self.unknown or self.unreadable)",
     "        return bool(self.unknown)",
     ["test_r5_unreadable_container_is_partial", "test_r5_unsupported_archive_is_partial"]),
    # ---- revision 5, N3 / N7: arguments
    ("R5-empty-id-is-not-given",
     "        if a.id is not None:\n            want = parse_id(a.prefix, a.id)",
     "        if a.id:\n            want = parse_id(a.prefix, a.id)",
     ["test_r5_empty_id_is_usage"]),
    ("R5-positional-id-ignored",
     '    if a.id is not None and a.command != "check":',
     "    if False:",
     ["test_r5_argument_a_command_does_not_take_is_usage"]),
    ("R5-id-option-on-any-command",
     '        if a.command not in ("check", "reserve"):',
     "        if False:",
     ["test_r5_argument_a_command_does_not_take_is_usage"]),
    ("R5-purpose-ignored",
     '    if a.purpose is not None and a.command != "reserve":',
     "    if False:",
     ["test_r5_argument_a_command_does_not_take_is_usage"]),
    # ---- revision 5, N4 and boundary mutants of the round-4 membership branches
    ("R5-no-link-is-proof",
     '            return "unknown", "prunable: the path is present but holds no .git link (git worktree repair could revive it)"',
     '            return "not", "x"',
     ["test_member_stale_prunable_path_is_not_read"]),
    ("R5-bare-is-member",
     '        return "not", "a bare repository entry has no working tree"',
     '        return "member", ""',
     ["test_member_bare_entry_is_not_read"]),
    ("R5-other-repository-is-member",
     '        return "not", "git there reports another repository"',
     '        return "member", ""',
     ["test_member_requires_same_common_dir"]),
    ("R5-no-toplevel-is-not",
     '        return "unknown", f"git reports no top level there: {err}"',
     '        return "not", "x"',
     ["test_r5_no_top_level_is_blind"]),
    ("R5-registration-file-not-skipped",
     "            if not ent.is_dir(follow_symlinks=False):\n                continue",
     "            if False:\n                continue",
     ["test_r5_stray_file_in_registrations_is_ignored"]),
    ("R5-internal-error-is-ok",
     'print(f"BLIND: internal error while scanning: {type(e).__name__}: {str(e)[:300]}", file=sys.stderr)\n        return EXIT_BLIND',
     'print(f"BLIND: internal error while scanning: {type(e).__name__}: {str(e)[:300]}", file=sys.stderr)\n        return EXIT_OK',
     ["test_r5_internal_error_is_blind"]),
    # ---- reviewer mutants of review round 5 (rv-idalloc-r5.gY36LE/reviewer/rz_mutants.py).
    # Their find texts target revision 5's code; tests/id_allocator_rz_verbatim.py applies them
    # VERBATIM to revision 5 (git show 25a3ad53) and runs this suite against each. Here they are
    # PORTED to revision 6 (the same input dropped or check removed). RZ9 and RZ6 apply verbatim
    # to revision 6 except for indentation (RZ6) or not at all changed (RZ9).
    ("RZ2-no-utf32-alignment-2-PORTED",
     '("utf-32-le", 1), ("utf-32-le", 2), ("utf-32-le", 3),',
     '("utf-32-le", 1), ("utf-32-le", 3),',
     ["test_r6_utf32_le_at_alignment_2_is_read"]),
    ("RZ4-wide-views-only-in-first-8000-PORTED",
     '    if b"\\0" in data:\n        for enc, off in _WIDE:',
     '    if b"\\0" in data[:8000]:\n        for enc, off in _WIDE:',
     ["test_r6_wide_text_after_8000_bytes_is_read"]),
    ("RZ5-markup-strip-raw-only-PORTED",
     "            yield v\n            yield from _transforms(v, budget, depth, prefix)",
     "            yield v",
     ["test_r6_markup_split_in_wide_text_is_read"]),
    ("RZ6-skip-encrypted-zip-members",
     "                if info.is_dir():\n                    continue",
     "                if info.is_dir() or info.flag_bits & 1:\n                    continue",
     ["test_r6_encrypted_zip_member_is_unknown"]),
    ("RZ8-budget-not-shared-across-levels-PORTED",
     "        yield from texts(inner, budget, depth + 1, prefix)",
     "        yield from texts(inner, None, depth + 1, prefix)",
     ["test_r6_budget_shared_across_nesting_levels"]),
    ("RZ9-tag-message-raw-only",
     'note_texts(tag_text, rx, scan, "tag:" + msg_sha[:8])',
     'for m in rx.finditer(tag_text):\n            scan.note_mention(m.group(1), "tag:" + msg_sha[:8])',
     ["test_r6_wide_tag_message_is_read"]),
    ("RZ13-runtimeerror-not-caught-PORTED",
     "                        RuntimeError, NotImplementedError) as e:",
     "                        NotImplementedError) as e:",
     ["test_r6_encrypted_zip_with_a_found_id_is_used"]),
    # ---- revision 6 (structural): the author's mutants, one per new decoder branch or check
    ("R6-be-decoded-as-le", '    low = 0 if enc.endswith("-le") else unit - 1', "    low = 0",
     ["test_r6_wide_id_followed_by_a_character_above_u00ff", "test_r6_projection_is_code_unit_exact"]),
    ("R6-nonascii-mask-dropped", '    v |= int.from_bytes(mask, "little")', "    pass",
     ["test_r6_projection_is_code_unit_exact"]),
    ("R6-adler-unchecked", '    if int.from_bytes(rest[:4], "big") != zlib.adler32(body):', "    if False:",
     ["test_r6_pdf_flate_with_wrong_adler_is_read_then_unknown"]),
    ("R6-partial-output-dropped", "        if e.out:\n            yield e.out", "        if False:\n            yield e.out",
     ["test_r6_pdf_flate_with_wrong_adler_is_read_then_unknown", "test_r6_damaged_streams_are_unknown_decoded_part_kept"]),
    ("R6-gzip-crc-unchecked", '        if (int.from_bytes(rest[:4], "little") != zlib.crc32(body)', "        if (False",
     ["test_r6_damaged_streams_are_unknown_decoded_part_kept"]),
    ("R6-unknown-pdf-filter-skipped",
     "                raise _Partial(b\"\", f\"PDF: no decoder for the stream filter /{name.decode('ascii', 'replace')}\")",
     "                body = None\n                break",
     ["test_r6_damaged_streams_are_unknown_decoded_part_kept"]),
    ("R6-pdf-image-filter-unreadable", "                _hit(\"pdf-image\")\n                body = None\n                break",
     "                _hit(\"pdf-image\")\n                raise _Partial(b\"\", \"image\")",
     ["test_r6_pdf_image_filter_is_not_unreadable"]),
    ("R6-no-offset-candidates", "        for kind, arg in _candidates(data, budget):", "        for kind, arg in ():",
     ["test_r6_container_inside_a_wrapper_is_read", "test_r6_transfer_encodings_are_read"]),
    ("R6-offset-xz-error-ignored", "                sub = _at_zero(data[arg:], budget)\n                if sub is not None:\n                    yield from sub",
     "                try:\n                    sub = _at_zero(data[arg:], budget)\n                    if sub is not None:\n                        yield from sub\n                except _Partial:\n                    pass",
     ["test_r6_damaged_container_at_an_offset_is_unknown"]),
    ("R6-no-tar", "    if _tar_header_ok(data, 0):", "    if False:",
     ["test_r6_container_inside_a_wrapper_is_read"]),
    ("R6-no-ar", '    if data[:8] == b"!<arch>\\n":', "    if False:",
     ["test_r6_container_inside_a_wrapper_is_read"]),
    ("R6-no-base64", "                yield from texts(dec, budget, depth, prefix)", "                pass",
     ["test_r6_transfer_encodings_are_read"]),
    ("R6-no-urlsafe-base64", "            if alt:", "            if False:",
     ["test_r6_transfer_encodings_are_read"]),
    ("R6-no-quoted-printable", '    if qp and b"=" in view and _QP.search(view):', "    if False:",
     ["test_r6_transfer_encodings_are_read"]),
    ("R6-no-kerning-join", '    if b"(" in view and _KERN.search(view):', "    if False:",
     ["test_r6_pdf_tj_kerning_split_is_read"]),
    ("R6-no-whitespace-markup-view", "        for rx in (_TAG, _TAG_WS):", "        for rx in (_TAG,):",
     ["test_r6_pretty_printed_markup_is_read"]),
    ("R6-big-blob-raw-not-read",
     "            for m in rx.finditer(buf):\n                scan.note_mention(m.group(1), where)\n            tail = buf[-4096:]",
     "            tail = buf[-4096:]",
     ["test_r6_blob_above_the_budget_is_unknown_raw_still_read"]),
    ("R6-big-blob-not-unreadable",
     '        scan.unreadable.append({"path": where, "reason": f"{data.size} bytes, more than the per-blob "',
     '        (lambda *a: None)({"path": where, "reason": f"{data.size} bytes, more than the per-blob "',
     ["test_r6_blob_above_the_budget_is_unknown_raw_still_read"]),
    ("R6-memavailable-ignored", "    cap = int(m.group(1)) * 1024 // MEMORY_DIVISOR", "    cap = 1 << 40",
     ["test_r6_budget_is_derived_from_memavailable"]),
    ("R6-budget-env-ignored", "    return min(cap, _BUDGET_LIMIT) if _BUDGET_LIMIT is not None else cap", "    return cap",
     ["test_r6_blob_above_the_budget_is_unknown_raw_still_read"]),
    ("R6-budget-env-unchecked", '        if not re.fullmatch(r"[1-9][0-9]{0,18}", lim):', "        if False:",
     ["test_r6_blob_above_the_budget_is_unknown_raw_still_read"]),
    ("R6-wide-views-not-charged", '            budget.charge(max(n, 0), f"{enc} view at byte {off}")', "            pass",
     ["test_r6_views_are_charged_to_the_budget"]),
    ("R6-eocd-anywhere", "        if p + 22 <= len(data) and p + 22 + int.from_bytes(data[p + 20:p + 22], \"little\") == len(data):",
     "        if False:",
     ["test_r6_container_inside_a_wrapper_is_read"]),
    # R6-endstream-read-as-stream (drop the lookbehind of _PDF_STREAM) is EQUIVALENT and not listed:
    # the text before an "endstream" match always ends in "end", so the dictionary-adjacency check
    # (`dct.rstrip().endswith(b">>")`) already rejects it, and vice versa. Removing BOTH checks is
    # the defect of the revision-6 draft; it is RED in r6_pdf_redgreen.log (evidence directory).
    ("R6-wide-views-eager",
     ('        for enc, off in _WIDE:\n'
     '            n = (len(data) - off) // (4 if enc.startswith("utf-32") else 2)\n'
     '            budget.charge(max(n, 0), f"{enc} view at byte {off}")\n'
     '            _hit("wide")\n'
     '            v = project(data, enc, off)'),
     ('        _eager = [project(data, e, o) for e, o in _WIDE]\n'
     '        for (enc, off), v0 in zip(_WIDE, _eager):\n'
     '            n = (len(data) - off) // (4 if enc.startswith("utf-32") else 2)\n'
     '            budget.charge(max(n, 0), f"{enc} view at byte {off}")\n'
     '            _hit("wide")\n'
     '            v = v0'),
     ["test_r6_views_are_lazy"]),
    # RB15/RB22/RB32: the independent reviewer's mutants of the review of revision 6
    # (/mnt/DATA7TB/claude-tmp/reviews/ida_r1/my_mutants.py); all three
    # survived the whole revision-6 suite. RB15 and RB32 VERBATIM; RB22 PORTED (its find text now
    # also occurs in note_chain, so the find is widened to the title_key body; same replacement).
    ("RB15-db-opened-read-write", '+ "?mode=ro"', '+ "?mode=rwc"',
     ["test_r7_read_db_never_creates_a_missing_file"]),
    ("RB22-title-ws-not-folded", '    t = " ".join(title.split())\n    while True:\n        u = _TRAILING_PAREN.sub("", t)\n        if u == t or not u:\n            return t\n',
     '    t = title\n    while True:\n        u = _TRAILING_PAREN.sub("", t)\n        if u == t or not u:\n            return t\n',
     ["test_r7_audit_title_whitespace_is_same_item"]),
    ("RB32-paren-strip-single-pass", "        if u == t or not u:\n            return t\n        t = u",
     "        return u or t", ["test_r7_audit_two_trailing_notes_is_same_item"]),
    # R7-*: the author's mutants for the F3/F4 follow-ups
    ("R7-different-notes-advisory-dropped", "                        notes_only.append((t0, title))\n",
     "                        pass\n", ["test_r7_sibling_notes_merge_is_advisory"]),
    ("R7-appended-note-counted-as-different",
     "    return fa != fb and fa not in note_chain(fb) and fb not in note_chain(fa)",
     "    return fa != fb", ["test_r7_appended_note_is_not_an_advisory",
                            "test_r7_audit_two_trailing_notes_is_same_item"]),
    ("R7-other-tables-not-read", "            other = other_table_ids(con, prefix)\n",
     "            other = []\n", ["test_r7_worktree_db_id_only_in_another_table_is_used"]),
    ("R7-blob-values-not-read", "                if isinstance(v, bytes):\n                    found.extend",
     "                if isinstance(v, str):\n                    found.extend",
     ["test_r7_worktree_db_id_only_in_another_table_is_used"]),
    # RC1-RC10: the independent reviewer's mutants of the review of revision 7
    # (/mnt/DATA7TB/claude-tmp/reviews/ida_r2/bin/my_mutants.py), find/replace VERBATIM. RC1-RC7
    # and RC10 survived the revision-7 suite; the two case tables of revision 8 (DB_READ_CONTRACT,
    # ADVISORY_DECISION) kill each of them. RC6 and RC10 were reported as "no behaviour change";
    # both DO change behaviour and are adopted: RC6 makes a run BLIND on a virtual table whose
    # module this sqlite lacks (DB09) and names the FTS5 table instead of its shadow table (DB08);
    # RC10 gives a false advisory when the whitespace differs on BOTH sides (ADV06). RC8 and RC9
    # were already killed by the revision-7 tests and are kept for the record.
    ("RC1-db-opened-rw-no-create", '+ "?mode=ro"', '+ "?mode=rw"',
     ["test_r8_db03_database_and_wal_unchanged_by_a_run"]),
    ("RC2-db-opened-immutable", '+ "?mode=ro"', '+ "?mode=ro&immutable=1"',
     ["test_r8_db02_wal_only_row_is_read"]),
    ("RC3-other-tables-skip-items",
     '        if (sql or "").lstrip().upper().startswith("CREATE VIRTUAL"):\n            continue\n',
     '        if (sql or "").lstrip().upper().startswith("CREATE VIRTUAL") or name == "items":\n            continue\n',
     ["test_r8_db04_id_in_another_column_of_items_is_read"]),
    ("RC4-other-tables-first-match-only",
     '                    found.extend((m.group(1), show(name)) for m in rx.finditer(v))\n',
     '                    m = rx.search(v)\n                    if m:\n                        found.append((m.group(1), show(name)))\n',
     ["test_r8_db07_every_id_in_one_value_is_read"]),
    ("RC5-shadow-tables-skipped",
     '        if (sql or "").lstrip().upper().startswith("CREATE VIRTUAL"):\n',
     '        if (sql or "").lstrip().upper().startswith("CREATE VIRTUAL") or name.endswith(("_content", "_data", "_config", "_docsize", "_idx")):\n',
     ["test_r8_db06_ordinary_table_with_shadow_suffix_is_read",
      "test_r8_db08_fts5_read_through_shadow_table"]),
    ("RC6-virtual-tables-not-skipped",
     '        if (sql or "").lstrip().upper().startswith("CREATE VIRTUAL"):\n            continue\n',
     '        if (sql or "").lstrip().upper().startswith("CREATE VIRTUAL"):\n            pass\n',
     ["test_r8_db08_fts5_read_through_shadow_table",
      "test_r8_db09_virtual_table_with_unknown_module_is_skipped"]),
    ("RC7-advisory-fires-on-equal-created-at",
     "                    elif not (created and c0 and created == c0) and different_notes(title, t0):\n",
     "                    elif different_notes(title, t0):\n",
     ["test_r8_adv02_sibling_notes_with_shared_unique_stamp"]),
    ("RC8-different-notes-one-direction-a",
     "    return fa != fb and fa not in note_chain(fb) and fb not in note_chain(fa)",
     "    return fa != fb and fb not in note_chain(fa)",
     ["test_r7_appended_note_is_not_an_advisory", "test_r8_adv04_appended_note_is_not_advisory"]),
    ("RC9-different-notes-one-direction-b",
     "    return fa != fb and fa not in note_chain(fb) and fb not in note_chain(fa)",
     "    return fa != fb and fa not in note_chain(fb)",
     ["test_r7_appended_note_is_not_an_advisory", "test_r8_adv04_appended_note_is_not_advisory"]),
    ("RC10-different-notes-ws-not-folded",
     '    fa, fb = " ".join(a.split()), " ".join(b.split())\n',
     '    fa, fb = a, b\n',
     ["test_r8_adv06_whitespace_only_is_not_advisory"]),
    # R8-*: the author's mutants for revision 8 (r2 G4 bytes read, r2 G8 output)
    ("R8-other-tables-read-as-str",
     "    con.text_factory = bytes  # the data: every TEXT value as its bytes\n",
     "    con.text_factory = str\n",
     ["test_r8_db10_undecodable_cell_in_another_table"]),
    ("R8-items-read-as-str",
     "            con.text_factory = bytes   # a title that is not UTF-8 is decoded by _text(), never BLIND (r2 G4)\n",
     "",
     ["test_r8_db11_undecodable_title_in_items"]),
    ("R8-stamp-pairs-not-deduplicated",
     "                    for a, b, c in sorted({(*sorted((a, b)), c) for a, b, c in stamp_only})]",
     "                    for a, b, c in stamp_only]",
     ["test_r8_adv10_output_pairs_once_and_distinct"]),
    ("R8-notes-pairs-not-deduplicated",
     "                    for a, b in sorted({tuple(sorted(p)) for p in notes_only})]",
     "                    for a, b in notes_only]",
     ["test_r8_adv10_output_pairs_once_and_distinct"]),
    ("R8-notes-field-dropped",
     '                    {"titles": [a, b], "notes": [trailing_notes(a), trailing_notes(b)]}\n',
     '                    {"titles": [a, b]}\n',
     ["test_r8_adv01_sibling_notes_fire", "test_r8_adv10_output_pairs_once_and_distinct"]),
    ("R8-collision-title-cut",
     '                {"title": g[0][2], "created_at": g[0][3],\n',
     '                {"title": g[0][2][:120], "created_at": g[0][3],\n',
     ["test_r8_adv10_output_pairs_once_and_distinct"]),
    ("R8-views-are-40-char-cuts",
     "def distinct_views(titles: list[str], width: int = 60) -> list[str]:\n",
     "def distinct_views(titles: list[str], width: int = 60) -> list[str]:\n    return [t[:40] for t in titles]\n",
     ["test_r8_adv10_output_pairs_once_and_distinct"]),
    ("R8-view-not-widened",
     "    span = max(width, (max(firsts) - start + 1) if firsts else 0)\n",
     "    span = width\n",
     ["test_r8_adv10_output_pairs_once_and_distinct"]),
    # RD1-RD9: the independent reviewer's mutants of the review of revision 8 (review r4,
    # /mnt/DATA7TB/claude-tmp/rv_ida4.AXFUjl/rv/my_mutants.py), find/replace VERBATIM. RD1, RD2,
    # RD3, RD6, RD7, RD8 and RD9 survived the whole revision-8 suite; RD4 too. Each is killed by a
    # generated cell of Round9DbReadTest (DB_COPY_SOURCES x DB_READ_RULES) or a Round9Test test.
    # RD5 (nolock=1 on the read-only open) was not part of the round-5 request; not adopted.
    ("RD1-other-tables-skipped-for-db-option",
     "            other = other_table_ids(con, prefix)\n",
     "            other = [] if label.startswith(\"file:\") else other_table_ids(con, prefix)\n",
     ["test_r9_db_dbopt_"]),
    ("RD2-other-tables-skipped-for-sibling-worktree",
     "            other = other_table_ids(con, prefix)\n",
     "            other = [] if label.startswith(\"worktree:/\") else other_table_ids(con, prefix)\n",
     ["test_r9_db_sibling_"]),
    ("RD3-virtual-test-by-substring",
     '        if (sql or "").lstrip().upper().startswith("CREATE VIRTUAL"):\n',
     '        if "VIRTUAL" in (sql or "").upper():\n',
     ["_virtual_word"]),
    ("RD4-notes-misaligned-with-titles",
     '{"titles": [a, b], "notes": [trailing_notes(a), trailing_notes(b)]}',
     '{"titles": [a, b], "notes": [trailing_notes(b), trailing_notes(a)]}',
     ["test_r8_adv01_sibling_notes_fire"]),
    ("RD6-atm-id-strict-decode",
     "        atm_id = _text(atm_id)  # a BLOB id is still an id: sqlite stores what it is given\n",
     "        atm_id = atm_id.decode() if isinstance(atm_id, bytes) else atm_id\n",
     ["_items_atm_id_bytes"]),
    ("RD7-created-at-strict-decode",
     'scan.db_ids.setdefault(n, []).append((label, atm_id, _text(title) or "", _text(created)))',
     'scan.db_ids.setdefault(n, []).append((label, atm_id, _text(title) or "", created.decode() if isinstance(created, bytes) else created))',
     ["_items_created_at_bytes"]),
    ("RD8-reservation-any-prefix",
     '            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail)\n',
     '            m = re.fullmatch(r"[A-Z]+-([0-9]+)", tail)\n',
     ["test_r9_reservation_counts_only_its_own_prefix"]),
    ("RD9-value-prefix-cap",
     "                    found.extend((m.group(1), show(name)) for m in rx.finditer(v))\n",
     "                    found.extend((m.group(1), show(name)) for m in rx.finditer(v[:256]))\n",
     ["_after_4kb"]),
    # R9-*: the author's mutants for revision 9 (contentless FTS is CANNOT READ, lossless decode)
    ("R9-contentless-not-reported", "    for table in blank:\n", "    for table in []:\n",
     ["_contentless_fts5"]),
    ("R9-contentless-any-content-option",
     """                          r"\\bcontent\\s*=\\s*(?:''|\\"\\")")""",
     """                          r"\\bcontent\\s*=")""",
     ["_fts5_external"]),
    ("R9-contentless-never-matches", "            if _CONTENTLESS.search(sql or \"\")]",
     "            if False]", ["_contentless_fts5"]),
    ("R9-items-decoded-with-replace", '        return v.decode("utf-8", "surrogateescape")',
     '        return v.decode("utf-8", "replace")', ["test_r9_adv11_undecodable_titles_are_told_apart",
                                                 "test_r10_adv13_decoder_matrix"]),
]

# Revision 10 (structural replacement in answer to review r5): the database is read through a
# private snapshot (file, -wal, -journal), tables come from the catalogue (pragma_table_list), a
# virtual table is CANNOT READ unless its text is PROVEN readable (FTS hidden column, integrity
# check, shadow table or a scan with no NULL). The revision-9 sites of the mutants below no longer
# exist (no read-only URI, no CREATE-text test, no other_table_ids). Each is RETIRED here and
# replaced by its PORT (suffix -PORTED): the same input dropped or the same check removed on the
# code that does that job now. Their revision-9 find/replace text stays above as the record.
_RETIRED_R10 = {
    "M1-no-db-on-other-refs", "R3-domain-db-unbounded", "R3-uri-raw-path", "R4-blob-id-skipped",
    "RB15-db-opened-read-write", "RB22-title-ws-not-folded", "R7-other-tables-not-read",
    "R7-blob-values-not-read", "RC1-db-opened-rw-no-create", "RC2-db-opened-immutable",
    "RC3-other-tables-skip-items", "RC4-other-tables-first-match-only", "RC5-shadow-tables-skipped",
    "RC6-virtual-tables-not-skipped", "RC10-different-notes-ws-not-folded",
    "R8-other-tables-read-as-str", "R8-items-read-as-str", "RD1-other-tables-skipped-for-db-option",
    "RD2-other-tables-skipped-for-sibling-worktree", "RD3-virtual-test-by-substring",
    "RD6-atm-id-strict-decode", "RD7-created-at-strict-decode", "RD9-value-prefix-cap",
    "R9-contentless-not-reported", "R9-contentless-any-content-option",
    "R9-contentless-never-matches",
}

_CONNECT = '            con = sqlite3.connect(os.path.join(tmp, "copy.db"))\n'
_READ_TABLES = "                other, blank = read_tables(con, prefix)\n"
_EXTEND = "                found.extend((m.group(1), table) for m in rx.finditer(v))\n"
_ORDINARY = '    ordinary = [n for n, t in catalogue if t in (b"table", b"shadow")]\n'
_NULL_TEST = "    if any(v is None for row in rows for v in row):\n"
_APPEND = 'scan.db_ids.setdefault(n, []).append((label, atm_text, _text(title) or "", _text(created)))'
_TEXT_BODY = '        return v.decode("utf-8", "surrogateescape")'
_NO_SCAN = '        return None, f"a full-text table that keeps no text of its own and cannot be scanned ({e})"\n'

_PORTED_R10 = [
    ("M1-no-db-on-other-refs-PORTED", "            blobs.setdefault(parts, tip)\n", "            pass\n",
     ["test_next_skips_every_mention_and_db_on_other_refs", "test_audit_reports_collision"]),
    ("R3-domain-db-unbounded-PORTED",
     '        n = check_domain(m.group(0), f"database copy {label} ({show(atm_text[:40])})")',
     "        n = int(m.group(0))", ["test_domain_db_row_over_int64_is_blind"]),
    # the raw-URI class: sqlite opens the ORIGINAL through a raw file: URI
    ("R3-uri-raw-path-PORTED", _CONNECT,
     '            con = sqlite3.connect(f"file:{path}?mode=ro", uri=True)\n',
     ["test_uri_metacharacters_in_paths", "_wal_shm_untouched"]),
    ("R4-blob-id-skipped-PORTED", '        sel = "atm_id, title, "',
     "        sel = \"CASE WHEN typeof(atm_id) = 'blob' THEN NULL ELSE atm_id END, title, \"",
     ["test_r4_blob_atm_id_is_counted"]),
    # the read side creates or writes files next to the copy
    ("RB15-db-opened-read-write-PORTED",
     '        with open(path, "rb") as fh:\n            return fh.read()\n',
     '        with open(path, "ab+") as fh:\n            fh.seek(0)\n            return fh.read()\n',
     ["test_r7_read_db_never_creates_a_missing_file", "_wal_only"]),
    ("RB22-title-ws-not-folded-PORTED", "    t = fold(title)\n    while True:\n",
     "    t = title\n    while True:\n", ["test_r7_audit_title_whitespace_is_same_item"]),
    ("R7-other-tables-not-read-PORTED", _READ_TABLES,
     "                other, blank = [], read_tables(con, prefix)[1]\n",
     ["test_r7_worktree_db_id_only_in_another_table_is_used"]),
    ("R7-blob-values-not-read-PORTED", "            if isinstance(v, bytes):\n                found.extend",
     "            if isinstance(v, str):\n                found.extend",
     ["test_r7_worktree_db_id_only_in_another_table_is_used"]),
    # sqlite opens the original read-write (the run writes the copy, rolls back its journal)
    ("RC1-db-opened-rw-no-create-PORTED", _CONNECT,
     '            con = sqlite3.connect(f"file:{path}?mode=rw", uri=True)\n',
     ["test_r8_db03_database_and_wal_unchanged_by_a_run", "_wal_shm_untouched"]),
    # immutable=1 ignored the -wal: the snapshot without the -wal part
    ("RC2-db-opened-immutable-PORTED", 'COPY_PARTS = ("", "-wal", "-journal")',
     'COPY_PARTS = ("", "-journal")', ["test_r8_db02_wal_only_row_is_read", "_wal_only"]),
    ("RC3-other-tables-skip-items-PORTED", "    for name in ordinary + virtual:\n",
     '    for name in [n for n in ordinary if n != b"items"] + virtual:\n',
     ["test_r8_db04_id_in_another_column_of_items_is_read"]),
    ("RC4-other-tables-first-match-only-PORTED", _EXTEND,
     "                m = rx.search(v)\n                if m:\n                    found.append((m.group(1), table))\n",
     ["test_r8_db07_every_id_in_one_value_is_read"]),
    ("RC5-shadow-tables-skipped-PORTED", _ORDINARY,
     '    ordinary = [n for n, t in catalogue if t in (b"table", b"shadow") and not n.endswith((b"_content", b"_data", b"_config", b"_docsize", b"_idx"))]\n',
     ["test_r8_db06_ordinary_table_with_shadow_suffix_is_read", "test_r8_db08_fts5_read_through_shadow_table"]),
    ("RC6-virtual-tables-not-skipped-PORTED", "        if name in ordinary:\n", "        if True:\n",
     ["test_r8_db08_fts5_read_through_shadow_table",
      "test_r8_db09_virtual_table_with_unknown_module_cannot_be_read"]),
    ("RC10-different-notes-ws-not-folded-PORTED", "    fa, fb = fold(a), fold(b)\n", "    fa, fb = a, b\n",
     ["test_r8_adv06_whitespace_only_is_not_advisory"]),
    ("R8-other-tables-read-as-str-PORTED", "    con.text_factory = bytes\n    catalogue",
     "    con.text_factory = str\n    catalogue", ["test_r8_db10_undecodable_cell_in_another_table"]),
    ("R8-items-read-as-str-PORTED",
     '                rows = con.execute(f"SELECT {sel} FROM main.items").fetchall()\n',
     ('                con.text_factory = str\n'
     '                rows = con.execute(f"SELECT {sel} FROM main.items").fetchall()\n'
     '                con.text_factory = bytes\n'),
     ["test_r8_db11_undecodable_title_in_items"]),
    ("RD1-other-tables-skipped-for-db-option-PORTED", _READ_TABLES,
     '                other, blank = ([], []) if label.startswith("file:") else read_tables(con, prefix)\n',
     ["test_r9_db_dbopt_"]),
    ("RD2-other-tables-skipped-for-sibling-worktree-PORTED", _READ_TABLES,
     '                other, blank = ([], []) if label.startswith("worktree:/") else read_tables(con, prefix)\n',
     ["test_r9_db_sibling_"]),
    # the virtual/ordinary split decided from CREATE text instead of the catalogue
    ("RD3-virtual-test-by-substring-PORTED",
     "    catalogue = _catalogue(con)\n",
     "    catalogue = sorted(con.execute(\"SELECT name, CASE WHEN upper(sql) LIKE '%VIRTUAL%' THEN 'virtual' ELSE 'table' END FROM sqlite_schema WHERE type = 'table'\").fetchall())\n",
     ["_virtual_word", "_ddl_default"]),
    ("RD6-atm-id-strict-decode-PORTED", "        atm_text = _text(atm_id)\n",
     "        atm_text = atm_id.decode()\n", ["_items_atm_id_bytes"]),
    ("RD7-created-at-strict-decode-PORTED", _APPEND,
     _APPEND.replace("_text(created)", "created.decode() if isinstance(created, bytes) else created"),
     ["_items_created_at_bytes", "test_r10_adv13_decoder_matrix"]),
    ("RD9-value-prefix-cap-PORTED", _EXTEND, _EXTEND.replace("rx.finditer(v)", "rx.finditer(v[:256])"),
     ["_after_4kb"]),
    ("R9-contentless-not-reported-PORTED", "    for table, why in blank:\n", "    for table, why in []:\n",
     ["_contentless_fts5"]),
    # every full-text table without a shadow table refused (over-blocked)
    ("R9-contentless-any-content-option-PORTED", _NULL_TEST, "    if True:\n",
     ["_fts5_external_table", "_external_view"]),
    ("R9-contentless-never-matches-PORTED", _NULL_TEST, "    if False:\n", ["_contentless_fts5"]),
]

# RE1-RE8: the independent reviewer's mutants RV1-RV8 of review r5 (the review of revision 9,
# /mnt/DATA7TB/claude-tmp/reviews/ida_r5_review.dzqDtb), renamed RE* here because RV1-RV6 already
# name the review-round-2 mutants. tests/id_allocator_rv_verbatim.py applies all eight VERBATIM
# to revision 9 (882ae75e) and runs the revision-10 tests against each. RE4, RE5 and RE6 still
# find their text and are applied verbatim here; RE1, RE2, RE3, RE7 and RE8 are PORTED.
_REVIEW_R5 = [
    # RV1: immutable=1 for a sibling copy (its -wal ignored): the sibling snapshot drops its -wal
    ("RE1-sibling-wal-ignored-PORTED", "        snapshot(path, label, tmp)\n",
     ("        snapshot(path, label, tmp)\n"
     '        if label.startswith("worktree:/") and os.path.exists(os.path.join(tmp, "copy.db-wal")):\n'
     '            os.unlink(os.path.join(tmp, "copy.db-wal"))\n'),
     ["test_r9_db_sibling_wal_only", "test_r9_db_sibling_wal_shm_untouched"]),
    # RV2: a sibling copy opened read-write
    ("RE2-sibling-opened-rw-PORTED", _CONNECT,
     '            con = sqlite3.connect(path if label.startswith("worktree:/") else os.path.join(tmp, "copy.db"))\n',
     ["test_r9_db_sibling_wal_shm_untouched", "test_r9_db_sibling_hot_journal"]),
    # RV3: one spelling of the empty content option missed, so a contentless FTS4 table is taken
    # as readable. In revision 10 a contentless FTS4 table fails at the integrity check (measured
    # 2026-12-15, sqlite 3.46.1: 'SQL logic error'), so the port lets an FTS4 table through there.
    # (A port at the scan-error return was EQUIVALENT: the integrity check stops contentless FTS4
    # first; that return is reached by FTS5 tables that refuse to scan, see R10-scan-error-readable.)
    ("RE3-contentless-fts4-spelling-missed-PORTED",
     '        return None, f"a full-text table whose index does not match the text it reads back ({e})"\n',
     '        return ([], None) if b"docid" in hidden else (None, f"a full-text table whose index does not match the text it reads back ({e})")\n',
     ["_contentless_fts4_content_1", "_contentless_fts4"]),
    ("RE4-text-backslashreplace", _TEXT_BODY, '        return v.decode("utf-8", "backslashreplace")',
     ["test_r10_adv13_decoder_matrix"]),
    ("RE5-reservation-case-insensitive", '            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail)',
     '            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail, re.I)',
     ["test_r10_lowercase_reservation_name_is_not_a_reservation"]),
    # RV7: the virtual-table test never fires (every virtual table read as if readable)
    ("RE7-virtual-test-never-fires-PORTED", "    q = _qname(name)\n    try:\n        info =",
     "    return [], None\n    q = _qname(name)\n    try:\n        info =",
     ["_external_missing", "_contentless_fts5", "_rtree_aux"]),
    ("RE8-created-at-replace-PORTED", _APPEND,
     _APPEND.replace("_text(created)", 'created.decode("utf-8", "replace") if isinstance(created, bytes) else created'),
     ["test_r10_adv13_decoder_matrix"]),
]

# R10-*: the author's mutants for revision 10
_R10 = [
    ("R10-no-journal-part", 'COPY_PARTS = ("", "-wal", "-journal")', 'COPY_PARTS = ("", "-wal")',
     ["_hot_journal"]),
    ("R10-snapshot-single-read",
     "        if all(_read_part(path + sfx, label) == data for sfx, data in first.items()):\n",
     "        if True:\n", ["test_r10_snapshot_reads_until_two_reads_agree"]),
    ("R10-snapshot-no-retry", "    for _ in range(SNAPSHOT_TRIES):\n", "    for _ in range(1):\n",
     ["test_r10_snapshot_reads_until_two_reads_agree"]),
    ("R10-tree-parts-file-only", "    paths = [db_path + sfx for sfx in COPY_PARTS]\n",
     "    paths = [db_path + sfx for sfx in COPY_PARTS[:1]]\n",
     ["test_r9_db_tree_wal_only", "test_r9_db_tree_hot_journal"]),
    ("R10-integrity-check-skipped", "        con.execute(check)\n", "        pass\n",
     ["_external_missing", "_external_empty", "_external_stale", "_external_shadow_name"]),
    ("R10-non-fts-virtual-readable",
     '        return None, "a virtual table that is not a full-text (FTS3/4/5) table: its text cannot be proven readable"\n',
     "        return [], None\n", ["_rtree_aux", "_fts5vocab"]),
    ("R10-xinfo-error-readable",
     '        return None, f"a virtual table whose columns cannot be read ({e}): its text cannot be proven readable"\n',
     "        return [], None\n",
     ["test_r8_db09_virtual_table_with_unknown_module_cannot_be_read", "_unknown_module"]),
    ("R10-scan-error-readable", _NO_SCAN, "        return [], None\n",
     ["_contentless_fts4", "_contentless_fts5_opt_0"]),
    ("R10-shadow-content-not-trusted",
     '    if kinds.get(name + b"_content") == b"shadow":\n', "    if False:\n",
     ["_null_cell"]),
    ("R10-schema-table-excluded", _ORDINARY,
     '    ordinary = [n for n, t in catalogue if t in (b"table", b"shadow") and n != b"sqlite_schema"]\n',
     ["_ddl_default"]),
    ("R10-ws-unicode-folded", '_WS_RUN = re.compile(r"[ \\t\\n\\r\\x0b\\x0c]+")',
     '_WS_RUN = re.compile(r"\\s+")', ["test_r10_adv12_only_ascii_whitespace_is_folded"]),
    ("R10-paren-unicode-ws", '_TRAILING_PAREN = re.compile(r"\\s*\\([^()]*\\)\\s*$", re.ASCII)',
     '_TRAILING_PAREN = re.compile(r"\\s*\\([^()]*\\)\\s*$")',
     ["test_r10_adv12_only_ascii_whitespace_is_folded"]),
    ("R10-strip-unicode-ws", '    return _WS_RUN.sub(" ", title).strip(ASCII_WHITESPACE)',
     '    return _WS_RUN.sub(" ", title).strip()', ["test_r10_adv12_only_ascii_whitespace_is_folded"]),
]

# R10-decoder-*: GENERATED (review r5 F4): every text column of items that is decoded (title,
# created_at) and the shared decoder _text, each with every wrong decoder. Each is killed by
# test_r10_adv13_decoder_matrix, which builds its two-copy cases from the same columns and
# decoders (Round10Test.DECODED_COLUMNS, Round10Test.WRONG_DECODERS).
_WRONG_DECODERS = ("strict", "replace", "backslashreplace", "ignore")
_DECODER = []
for _err in _WRONG_DECODERS:
    _DECODER.append((f"R10-decoder-text-{_err}", _TEXT_BODY,
                     f'        return v.decode("utf-8", "{_err}")', ["test_r10_adv13_decoder_matrix"]))
    for _col in ("title", "created"):
        _DECODER.append((f"R10-decoder-{_col}-{_err}", _APPEND,
                         _APPEND.replace(f"_text({_col})",
                                         f'({_col}.decode("utf-8", "{_err}") if isinstance({_col}, bytes) else {_col})'),
                         ["test_r10_adv13_decoder_matrix"]))

# Revision 11 (answer to review r6 of revision 10, NO-GO): the shadow-name shortcut is gone (a
# virtual table is read through itself, and a NULL it returns counts only when it is PROVEN stored
# in its shadow table), the path of a copy is resolved before its parts are read, each part is
# opened without waiting and read only when it is a regular file under a size limit, and a journal
# that names a super-journal is BLIND. Six mutants of earlier revisions lost their site; each is
# RETIRED here and PORTED (suffix -PORTED11): the same input dropped or the same check removed on
# the code that does that job now. Their earlier find/replace text stays above as the record.
_RETIRED_R11 = {
    "R6-memavailable-ignored", "RB15-db-opened-read-write-PORTED",
    "R9-contentless-any-content-option-PORTED", "R9-contentless-never-matches-PORTED",
    "RE1-sibling-wal-ignored-PORTED", "R10-shadow-content-not-trusted",
}

_OPEN_PART = "        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)\n"
_SNAPSHOT_CALL = "        snapshot(real, label, tmp)\n"
_HOLE_TEST = "        if any(row[k] is None for row in rows):\n"
_PROOF_RESULT = "    return reason if still else None\n"
_TARGET = '    target = b"c%d" % k + (b"" if fts5 else col)\n'
_SUPER_GUARD = "    if journal is None or len(journal) < 16 or journal[0] == 0 or journal[-8:] != _JOURNAL_MAGIC:\n"
_SUPER_LENGTH = "    if n == 0 or n > len(journal) - 16:\n"
_SUPER_SUM = "    if (ck - signed) & 0xFFFFFFFF and (ck - unsigned) & 0xFFFFFFFF:\n"
_SENTINEL = "        con.execute(f\"UPDATE main.{shadow} SET {t} = '00' WHERE {t} IS NULL\")\n"
_REREAD = "        still = any(r[k] is None for r in again)\n"

_PORTED_R11 = [
    ("R6-memavailable-ignored-PORTED11", "    return int(m.group(1)) * 1024 // MEMORY_DIVISOR\n",
     "    return 1 << 40\n", ["test_r6_budget_is_derived_from_memavailable", "test_r11_part_size_limit"]),
    # the read side creates files next to the copy (a missing -wal or -journal is created)
    ("RB15-db-opened-read-write-PORTED11", _OPEN_PART,
     "        fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_NONBLOCK | os.O_CLOEXEC, 0o600)\n",
     ["test_r7_read_db_never_creates_a_missing_file", "_wal_only"]),
    # every column of every full-text table must be proven (a table with no shadow table and no
    # NULL is over-blocked)
    ("R9-contentless-any-content-option-PORTED11", _HOLE_TEST, "        if True:\n",
     ["_fts5_external_table", "_external_view"]),
    ("R9-contentless-never-matches-PORTED11", _HOLE_TEST, "        if False:\n", ["_contentless_fts5"]),
    ("RE1-sibling-wal-ignored-PORTED11", _SNAPSHOT_CALL,
     (_SNAPSHOT_CALL
      + '        if label.startswith("worktree:/") and os.path.exists(os.path.join(tmp, "copy.db-wal")):\n'
      '            os.unlink(os.path.join(tmp, "copy.db-wal"))\n'),
     ["test_r9_db_sibling_wal_only", "test_r9_db_sibling_wal_shm_untouched"]),
    # a stored NULL never proven: every stored table with a NULL cell is over-blocked
    ("R10-shadow-content-not-trusted-PORTED11", _PROOF_RESULT, "    return reason\n",
     ["_null_cell", "_null_first_cell", "_compress_", "stored_fts5_table_named_rowid"]),
]

# RW1, RW9: the independent reviewer's mutants of review r6 that SURVIVED on revision 10
# (/mnt/DATA7TB/claude-tmp/reviews/ida_r6_review/mut/make_mutants.py), find/replace VERBATIM.
# RW2 ("-journal" left out of the second, agreeing read) is EQUIVALENT and not run: a rollback
# journal holds only ORIGINAL page images, so playing back any prefix of a changed journal onto
# an unchanged database file leaves that file as it was (each page it restores already holds
# those bytes); a change to the database file itself is caught by the file's own comparison. The
# one case the comparison does not see (a change and its exact undo between the two reads, ABA)
# is the snapshot's general limit for every part, not this mutant's.
_REVIEW_R6 = [
    ("RW1-perm-denied-part-is-absent",
     "    except (FileNotFoundError, NotADirectoryError):\n        return None\n    except OSError as e:\n        raise Blind(f\"database copy {label}:",
     "    except (FileNotFoundError, NotADirectoryError, PermissionError):\n        return None\n    except OSError as e:\n        raise Blind(f\"database copy {label}:",
     ["test_r11_unreadable_part_is_blind"]),
    ("RW9-scan-first-column-only",
     "    cols = [r[1] for r in info if not r[6]]",
     "    cols = [r[1] for r in info if not r[6]][:1]",
     ["_external_view_second_column", "fts4_compress_"]),
]

# R11-*: the author's mutants for revision 11. Two changes considered and NOT run, EQUIVALENT:
# removing the rollback after the stored-NULL proof (the next integrity check, or the closing of
# the connection, discards the pending UPDATE, the ids were taken from rows read before it, and
# ordinary tables, the only reader of a shadow table, are read first); realpath without strict
# (a path that does not resolve is BLIND either way: db_present runs first, and a target that is
# gone by the time the parts are read is BLIND as a copy that 'disappeared while it was read').
_R11 = [
    ("R11-part-open-blocks", _OPEN_PART, "        fd = os.open(path, os.O_RDONLY | os.O_CLOEXEC)\n",
     ["test_r11_special_file_part_is_blind_and_never_waits"]),
    ("R11-part-type-unchecked", "        if not stat.S_ISREG(os.fstat(fd).st_mode):\n", "        if False:\n",
     ["test_r11_special_file_part_is_blind_and_never_waits"]),
    ("R11-part-limit-never-reached", "    if len(data) > limit:\n", "    if len(data) > limit + 1:\n",
     ["test_r11_part_size_limit"]),
    ("R11-part-limit-at-equal", "    if len(data) > limit:\n", "    if len(data) >= limit:\n",
     ["test_r11_part_size_limit"]),
    ("R11-part-read-truncated", "            data = fh.read(limit + 1)\n", "            data = fh.read(limit)\n",
     ["test_r11_part_size_limit"]),
    ("R11-copy-limit-is-blob-budget", '    return _mem_available_share("the database-copy read limit")\n',
     "    return memory_budget()\n", ["test_r11_part_size_limit"]),
    ("R11-path-not-resolved", _SNAPSHOT_CALL, "        snapshot(path, label, tmp)\n",
     ["symlink_wal_only", "symlink_hot_journal"]),
    ("R11-unresolvable-path-not-blind", "    except (OSError, RuntimeError) as e:   # RuntimeError",
     "    except RuntimeError as e:   # RuntimeError", ["test_r11_unresolvable_path_is_blind"]),
    ("R11-super-journal-unchecked", '            _super_journal_check(first["-journal"], label)\n',
     "            pass\n", ["test_r11_super_journal_is_blind_and_deletes_nothing"]),
    ("R11-super-cold-journal-read", _SUPER_GUARD, _SUPER_GUARD.replace("journal[0] == 0 or ", ""),
     ["test_r11_super_journal_in_a_journal_that_is_not_hot_is_read"]),
    ("R11-super-zero-length-taken", _SUPER_LENGTH, "    if n > len(journal) - 16:\n",
     ["test_r11_super_journal_bad_checksum_is_read"]),
    ("R11-super-length-unbounded", _SUPER_LENGTH, "    if n == 0:\n",
     ["test_r11_super_journal_bad_checksum_is_read"]),
    ("R11-super-checksum-signed-only", _SUPER_SUM, "    if (ck - signed) & 0xFFFFFFFF:\n",
     ["test_r11_super_journal_checksum_either_char_sign"]),
    ("R11-super-checksum-unchecked", _SUPER_SUM, "    if False:\n",
     ["test_r11_super_journal_bad_checksum_is_read"]),
    ("R11-sentinel-not-written", _SENTINEL, "        pass\n",
     ["_null_cell", "_null_first_cell", "_compress_"]),
    ("R11-sentinel-result-ignored", _PROOF_RESULT, "    return None\n",
     ["_fake_content_shadow_null", "external_fts5_table_named_rowid_null"]),
    ("R11-fts4-target-without-column-name", _TARGET, '    target = b"c%d" % k\n',
     ["stored_fts3_null_cell", "stored_fts4_null_first_cell", "fts3_compress_"]),
    ("R11-shadow-column-shifted", _TARGET, '    target = b"c%d" % (k + 1) + (b"" if fts5 else col)\n',
     ["stored_fts5_null_first_cell", "stored_fts4_null_first_cell"]),
    # the rows of the proof matched by 'rowid' (the revision-11 draft): an FTS5 table NAMED rowid
    # returns the same value for every row there, so two rows collapse into one
    ("R11-stored-null-rows-keyed-by-rowid", _REREAD,
     ('        still = any(v is None for v in dict(con.execute(f"SELECT rowid, {_qname(col)} '
      'FROM main.{_qname(name)}")).values())\n'),
     ["external_fts5_table_named_rowid_null"]),
    ("R11-column-name-error-not-caught",
     '            except UnicodeDecodeError:\n                unreadable.append((shown, "a table with a column name',
     '            except KeyError:\n                unreadable.append((shown, "a table with a column name',
     ["column_name_bytes"]),
]

# RR*: the independent reviewer's mutants of review r7 (the review of revision 11; mutated files in
# /mnt/DATA7TB/claude-tmp/rv2-ida-out/mutants.A4xfD6p3), find/replace VERBATIM: each applied to
# revision 11 (4e233d51) gives the reviewer's file byte for byte (checked, revision-12 evidence).
_REVIEW_R7 = [
    ("RR2-super-length-boundary", _SUPER_LENGTH, "    if n == 0 or n >= len(journal) - 16:\n",
     ["test_r12_super_journal_length_boundary"]),
    ("RR3-signed-byte-0x80", "    signed = unsigned - 256 * sum(1 for c in name if c >= 128)\n",
     "    signed = unsigned - 256 * sum(1 for c in name if c > 128)\n",
     ["test_r12_super_journal_signed_byte_0x80"]),
    ("RR4-signed-sum-unmasked", _SUPER_SUM, "    if (ck - signed) and (ck - unsigned) & 0xFFFFFFFF:\n",
     ["test_r12_super_journal_negative_signed_sum"]),
    ("RR13-shadow-type-not-read", _ORDINARY, '    ordinary = [n for n, t in catalogue if t == b"table"]\n',
     ["external_fts5_decoy_content_table"]),
    ("RR16-vanished-copy-not-blind",
     '            raise Blind(f"database copy {label} disappeared while it was read")\n', "            return\n",
     ["test_r12_vanished_copy_is_blind_with_its_text"]),
    ("RR30-missing-target-proves",
     "        if target not in {r[1] for r in con.execute(f\"PRAGMA main.table_xinfo({shadow})\")}:\n"
     "            return reason\n",
     "        if target not in {r[1] for r in con.execute(f\"PRAGMA main.table_xinfo({shadow})\")}:\n"
     "            return None\n",
     ["_contentless_fts5"]),
    ("RR46-proof-error-proves",
     "    except sqlite3.Error:   # names are UTF-8 here: the scan of the same columns decoded them\n"
     "        return reason\n",
     "    except sqlite3.Error:   # names are UTF-8 here: the scan of the same columns decoded them\n"
     "        return None\n",
     ["contentless_fts5_decoy_view_proof_fails", "contentless_fts5_decoy_check_proof_fails"]),
    ("RR47-tables-read-after-proof-order", "    for name in ordinary + virtual:\n",
     "    for name in virtual + ordinary:\n", ["test_r8_db08", "_fts5_shadow"]),
]

# R12-*: the author's mutants for revision 12 (the stored-NULL proof runs only on an inert
# connection (L1), never with a trigger on the shadow table (L2), and its rows must be unchanged
# (L3); per-table integrity check; the whole-file b-tree check; items one ordinary table; unknown
# catalogue kind). Considered
# and NOT run, EQUIVALENT: '> 1' for '!= 1' in _rows_changed (with no NULL after and as many rows,
# the values of column k after, less the non-NULL values before, always count at least one, so the
# number of distinct values is never 0); 'is False' for 'not' or '== False' in _is_inert (getconfig
# returns a bool).
_IS_INERT = ('        return (con.getconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_TRIGGER) is False\n'
             '                and con.execute("PRAGMA foreign_keys").fetchone()[0] == 0)\n')
_KNOWN_KINDS = '        if kind not in (b"table", b"shadow", b"virtual", b"view"):\n'
_ONE_VALUE = "    return len([v for v, c in added.items() if c]) != 1\n"
_R12 = [
    ("R12-inert-call-dropped", "                _make_inert(con)\n", "                pass\n",
     ["test_r12_proof_refused_when_connection_not_inert", "test_r12_trigger_decoy_never_issues_a_used_id"]),
    ("R12-triggers-left-on", "        con.setconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_TRIGGER, False)\n",
     "        pass\n", ["test_r12_inert_connection"]),
    ("R12-foreign-keys-left-on", '        con.execute("PRAGMA foreign_keys = OFF")\n', "        pass\n",
     ["test_r12_inert_connection"]),
    ("R12-inert-ignores-foreign-keys", _IS_INERT,
     "        return con.getconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_TRIGGER) is False\n",
     ["test_r12_inert_connection", "test_r12_proof_refused_when_connection_not_inert"]),
    ("R12-inert-ignores-triggers", _IS_INERT, '        return con.execute("PRAGMA foreign_keys").fetchone()[0] == 0\n',
     ["test_r12_inert_connection"]),
    ("R12-inert-check-skipped", "        if not _is_inert(con):\n", "        if False:\n",
     ["test_r12_proof_refused_when_connection_not_inert"]),
    ("R12-shadow-trigger-check-skipped", "        if _shadow_triggers(con, name):\n", "        if False:\n",
     ["test_r12_raise_trigger_reason", "_null_raise_trigger", "_trigger_decoy_"]),
    ("R12-shadow-trigger-name-case", "        if not isinstance(t, bytes) or t.lower() == shadow:\n",
     "        if not isinstance(t, bytes) or t == shadow:\n", ["test_r12_l2_trigger_on_shadow_table"]),
    ("R12-shadow-trigger-str-not-encoded",
     '        if isinstance(t, str):\n            t = t.encode("utf-8", "surrogateescape")\n', "",
     ["test_r12_l2_table_names_of_any_type"]),
    ("R12-shadow-trigger-odd-name-skipped", "        if not isinstance(t, bytes) or t.lower() == shadow:\n",
     "        if isinstance(t, bytes) and t.lower() == shadow:\n", ["test_r12_l2_table_names_of_any_type"]),
    ("R12-trigger-type-case", "WHERE type = 'trigger' COLLATE NOCASE\"):\n", "WHERE type = 'trigger'\"):\n",
     ["test_r12_l2_trigger_on_shadow_table"]),
    ("R12-rows-changed-ignored", "    if not still and _rows_changed(rows, k, again):\n", "    if False:\n",
     ["test_r12_l3_rows_changed_by_the_proof"]),
    ("R12-rows-other-cells-unchecked", "    if rest(after) != rest(before):\n", "    if False:\n",
     ["test_r12_l3_rows_changed_by_the_proof"]),
    ("R12-rows-earlier-values-kept", "    added.subtract(r[k] for r in before if r[k] is not None)\n", "",
     ["test_r12_l3_keeps_a_proven_null"]),
    ("R12-rows-one-value-unchecked", _ONE_VALUE, "    return False\n", ["test_r12_l3_rows_changed_by_the_proof"]),
    ("R12-rows-not-read-again",
     "        again = con.execute(f\"SELECT {', '.join(_qname(c) for c in cols)} FROM main.{_qname(name)}\").fetchall()\n",
     "        again = rows\n", ["test_r12_l3_rows_changed_by_the_proof"]),
    ("R12-table-integrity-ignored", "            bad = _integrity(con, q)\n", "            bad = None\n",
     ["forged_covering_index_rowid", "forged_covering_index_without_rowid"]),
    ("R12-integrity-report-ignored", '    if res == [(b"ok",)] or res == [("ok",)]:\n', "    if True:\n",
     ["forged_covering_index"]),
    ("R12-integrity-error-passes", "    except sqlite3.Error as e:\n        return show(str(e))\n",
     "    except sqlite3.Error as e:\n        return None\n", ["test_r12_integrity_error_is_cannot_read"]),
    ("R12-items-kind-unchecked",
     '                if kinds and kinds != [b"table"]:   # revision 12: a view, a virtual table\n',
     "                if False:\n", ["items_is_a_view", "items_is_fts5"]),
    ("R12-items-name-case", 'n.lower() == b"items"]', 'n == b"items"]',
     ["items_is_a_view_other_case"]),
    ("R12-items-integrity-unchecked", "                bad = _integrity(con, '\"items\"')\n",
     "                bad = None\n", ["forged_covering_index_items"]),
    ("R12-unknown-kind-skipped", _KNOWN_KINDS, "        if False:\n",
     ["test_r12_unknown_catalogue_kind_is_cannot_read"]),
    ("R12-view-kind-unknown", _KNOWN_KINDS, '        if kind not in (b"table", b"shadow", b"virtual"):\n',
     ["_external_view"]),
    ("R12-shadow-kind-unknown", _KNOWN_KINDS, '        if kind not in (b"table", b"virtual", b"view"):\n',
     ["test_r12_l3_keeps_a_proven_null"]),
    # the whole-file b-tree check (_structure, read_db)
    ("R12-structure-check-skipped", "                broken = _structure(con)\n", "                broken = None\n",
     ["forged_table_root", "forged_covering_index_shared_page", "user_function_in_check"]),
    ("R12-structure-blind-dropped", "                if broken is not None:\n", "                if False:\n",
     ["forged_table_root", "unknown_collation_in_index"]),
    ("R12-structure-prefix-wrong", '_BTREE_ROW = b"*** in database "\n', '_BTREE_ROW = b"in database "\n',
     ["forged_table_root", "test_r12_btree_check"]),
    ("R12-structure-any-row-blind", "        if text.startswith(_BTREE_ROW):\n", '        if text != b"ok":\n',
     ["contentless_fts4", "fts4_external", "test_r12_btree_check"]),
    ("R12-structure-error-passes", '        return f"cannot run ({show(str(e))})"\n', "        return None\n",
     ["user_function_in_check", "unknown_collation_in_index", "user_function_in_generated_column",
      "user_function_in_index_expression", "user_function_in_partial_index", "test_r12_btree_check"]),
    ("R12-structure-str-rows-ignored",
     '        text = v if isinstance(v, bytes) else str(v).encode("utf-8", "surrogateescape")\n',
     '        text = v if isinstance(v, bytes) else b""\n', ["test_r12_btree_check"]),
    ("R12-structure-first-row-only", "    for row in res:\n        v = row[0] if row else b\"\"\n",
     "    for row in res[:1]:\n        v = row[0] if row else b\"\"\n", ["test_r12_btree_check"]),
]

# R13-*: revision 13, the answer to review r8 of revision 12 (NO-GO; the class "anything the allocator
# asks of, or executes from inside, the database under inspection can be forged, shadowed or made
# state-dependent"). X2, X3, X6, X8 and X12 are the reviewer's survivors of review r8 (find/replace
# VERBATIM, /mnt/DATA7TB/claude-tmp/rev-ida-r8-PXhwwG/mym/mutants.py); the others are the author's.
_REVIEW_R8 = [
    ("X2-shadow-startswith", "t.lower() == shadow:", "t.lower().startswith(shadow):",
     ["test_r13_trigger_on_a_longer_table_name", "r13_trigger_on_longer_table_name"]),
    ("X3-rest-keys-only", "if rest(after) != rest(before):", "if set(rest(after)) != set(rest(before)):",
     ["test_r13_rows_changed_direct"]),
    ("X6-reserved-ref-prefix-match", 'm = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail)',
     'm = re.match(re.escape(prefix) + r"-([0-9]+)", tail)', ["test_r13_malformed_reservation_ref"]),
    ("X8-first-null-column-only", "                return None, why\n    return rows, None",
     "                return None, why\n            break\n    return rows, None",
     ["r13_contentless_unindexed"]),
    ("X12-quick-check", "PRAGMA main.integrity_check({q})", "PRAGMA main.quick_check({q})",
     ["r13_forged_index_right_counts"]),
]

_OLD_CATALOGUE = "con.execute(\"SELECT name, type FROM pragma_table_list WHERE schema = 'main'\").fetchall()"
_R13 = [
    ("R13-catalogue-by-function-tables", "    catalogue = _catalogue(con)\n",
     "    catalogue = sorted(" + _OLD_CATALOGUE + ")\n", ["r13_shadow_pragma_table_list"]),
    ("R13-catalogue-by-function-items", 'kinds = [t for n, t in _catalogue(con) if n.lower() == b"items"]',
     "kinds = [t for n, t in con.execute(\"SELECT name, type FROM pragma_table_list WHERE schema = 'main'\")"
     ' if n.lower() == b"items"]', ["r13_shadow_catalogue_items_fts5"]),
    ("R13-catalogue-any-schema", 'if r[0] in (b"main", "main"))', "if True)",
     ["test_r13_catalogue_ignores_other_schemas"]),
    ("R13-catalogue-unsorted", "return sorted((r[1], r[2]) for r in", "return list((r[1], r[2]) for r in",
     ["test_r13_shadowing_is_real_and_the_catalogue_ignores_it"]),
    ("R13-enable-view-left-on",
     "        con.setconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_VIEW, False)   # revision 13 (F2): no read through a view\n",
     "        pass\n", ["r13_view_content", "test_r13_inert_connection_switches_views"]),
    ("R13-views-off-always-true", "        return con.getconfig(sqlite3.SQLITE_DBCONFIG_ENABLE_VIEW) is False\n",
     "        return True\n", ["test_r13_views_that_cannot_be_switched_off_fail_closed", "test_r13_inert_connection"]),
    ("R13-views-unsafe-ignored",
     'views_unsafe = any(t == b"view" for _, t in catalogue) and not _views_off(con)',
     "views_unsafe = False", ["test_r13_views_that_cannot_be_switched_off_fail_closed"]),
    ("R13-views-unsafe-any-database",
     'views_unsafe = any(t == b"view" for _, t in catalogue) and not _views_off(con)',
     "views_unsafe = not _views_off(con)", ["test_r13_views_that_cannot_be_switched_off_fail_closed"]),
    ("R13-trusted-schema-left-on",
     "        con.setconfig(sqlite3.SQLITE_DBCONFIG_TRUSTED_SCHEMA, False)   # revision 13: no unsafe function in a schema\n",
     "        pass\n", ["test_r13_inert_connection_switches_views"]),
    ("R13-insert-unqualified", 'f"INSERT INTO main.{q}({q}, rank)', 'f"INSERT INTO {q}({q}, rank)',
     ["test_r13_every_executed_statement_names_nothing"]),
]

# -- structural replacement v2 -------------------------------------------------------------------
# _PORTED_V2: the same defect as the entry of that name, at its new site.
_PORTED_V2 = {
    'M2-no-mention-skip': ('while self.used(n, probe) is not None:', 'while False:'),
    'RM5-reserve-id-ignores-mentions': ('        where = scan.used(n, probe=False)\n        if where is not None:\n            if want is not None:',
        '        where = scan.used(n, probe=False) if want is None else ("reserved" if n in scan.reserved else ("db" if n in scan.db_ids else None))\n        if where is not None:\n            if want is not None:'),
    'R3-no-ref-names': ('\n        for m in rx.finditer(os.fsencode(name)):\n            scan.note_mention(m.group(1), "ref:" + show(name))\n',
        '\n        pass\n'),
    'R3-stash-reflog-tip-only': ('    entries = sorted(entries | {stash})\n',
        '    entries = [stash]\n'),
    'RX1-stash-untracked-commit-dropped': ('out.update(parents[entry][1:3])',
        'out.update(parents[entry][1:2])'),
    'RX2-older-stash-messages-not-logged': ('walk = sorted(set(stash) | set(heads) | ',
        'walk = sorted(set(heads) | '),
    'R4-lazy-fetch-allowed': ('env.update(GIT_NO_LAZY_FETCH="1", ',
        'env.update('),
    'R4-tree-db-symlink-read': ('        if mode in (b"120000", b"160000"):\n',
        '        if mode == b"160000":\n'),
    'RY18-stash-index-commit-dropped': ('out.update(parents[entry][1:3])',
        'out.update(parents[entry][2:3])'),
    'RY26-unreadable-registrations-silent': ('        return [{"path": adm, "reason": f"the worktree registrations cannot be listed ({e.strerror})"}]\n',
        '        return []\n'),
    'R8-items-read-as-str-PORTED': ('    return con.execute(f"SELECT {sel} FROM main.items").fetchall()\n',
        '    con.text_factory = str\n    rows = con.execute(f"SELECT {sel} FROM main.items").fetchall()\n    con.text_factory = bytes\n    return rows\n'),
    'R10-snapshot-no-retry': ('    for _ in range(SNAPSHOT_TRIES):\n        first = ',
        '    for _ in range(1):\n        first = '),
    # one read since the structural replacement: the mutant answers the rows read BEFORE the proof
    # (with its sentinel), so a row the proof changed is never seen
    'R12-rows-not-read-again': ('        again = _virtual_scan(con, _qname(name), cols)   # one read: judged, then compared whole (below)\n',
        '        again = [tuple(r[:k]) + (b"00" if r[k] is None else r[k],) + tuple(r[k + 1:]) for r in rows]\n'),
    'R13-catalogue-any-schema': (' if r[0] in (b"main", "main")]',
        ']'),
    'R13-catalogue-unsorted': ('listed = sorted(_table_list(con))',
        'listed = _table_list(con)'),
    'R4-reserve-ignores-cannot-tell': (
        '    if scan.incomplete():\n        print(blind_unknown, file=sys.stderr)\n        return EXIT_BLIND\n    try:\n'
        '        # the first scan can take long: every source is read again right before the ref is made\n'
        '        fresh = absorb(scan, rescan())\n        if fresh.incomplete():\n',
        '    if False:\n        print(blind_unknown, file=sys.stderr)\n        return EXIT_BLIND\n    try:\n'
        '        # the first scan can take long: every source is read again right before the ref is made\n'
        '        fresh = absorb(scan, rescan())\n        if False:\n'),
    'RY15-binary-window-PORTED': ('                note_texts(data, rx, one, where)\n',
        '                if b"\\0" in data[:8000]:\n                    continue\n                note_texts(data, rx, one, where)\n'),
}
_V2 = [
    ('V2-reserve-consults-the-live-probe', 'where = scan.used(n, probe=False)', 'where = scan.used(n)',
     ['test_reserve_lost_races_is_contention_not_refusal']),
    ('V2-no-platform-check',
     '    check_platform(repo)\n',
     '',
     ['test_vis_platform_floors']),
    ('V2-catalogue-missing-table-ignored',
     'if name != b"sqlite_schema" and kind in (b"table", b"view", b"virtual", b"shadow") and name not in held:',
     'if False:',
     ['test_vis_catalogue_schema_rows_empty']),
    ('V2-catalogue-unlisted-table-ignored',
     'if kind is None or (typ == b"view") != (kind == b"view"):',
     'if False:',
     ['test_vis_catalogue_table_list_partial']),
    ('V2-shadow-control-off',
     '        if not any(_b(t).lower() in (b"table", b"view") and _b(n).lower() == wanted',
     '        if False and any(_b(t).lower() in (b"table", b"view") and _b(n).lower() == wanted',
     ['test_vis_shadow_table_not_in_schema']),
    ('V2-virtual-width-unchecked',
     'if _visible_width(con, q) != len(cols):',
     'if False:',
     ['test_vis_virtual_columns_partial']),
    ('V2-created-at-unchecked',
     'if _has_created_at(con) != (b"created_at" in cols):',
     'if False:',
     ['test_vis_item_columns_partial']),
    ('V2-items-count-unchecked',
     'total = _count(con, \'"items"\')\n                if len(rows) != total:',
     'total = _count(con, \'"items"\')\n                if False:',
     ['test_vis_items_rows_empty']),
    ('V2-part-size-unchecked',
     'if size == len(data):',
     'if True:',
     ['test_vis_database_part_reader_short', 'test_vis_database_wal_reader_short']),
    ('V2-refs-not-compared',
     '        if got == want:\n',
     '        if True:\n',
     ['test_vis_for_each_ref_empty', 'test_vis_for_each_ref_partial', 'test_vis_ref_store_reader_nothing']),
    ('V2-reftable-not-compared',
     '        if got == second:\n',
     '        if True:\n',
     ['test_vis_reftable_show_ref_sees_nothing']),
    ('V2-no-reservation-probe',
     '    scan.probe = lambda n: ref_held(top, prefix, n)\n',
     '',
     ['test_vis_reftable_show_ref_sees_nothing']),
    ('V2-dangling-reservation-ignored',
     '        if name.startswith(RESERVED_NS):\n            raise Blind(f"{show(name)} is a symbolic ref',
     '        if False:\n            raise Blind(f"{show(name)} is a symbolic ref',
     ['test_vis_f2_dangling_symbolic_reservation_ref']),
    ('V2-checked-out-branch-unchecked',
     '        if name not in listed:\n            raise Blind',
     '        if False:\n            raise Blind',
     ['test_vis_for_each_ref_empty', 'test_vis_both_ref_readers_nothing']),
    ('V2-no-database-copy-accepted',
     '    if not scan.sources.get("database_copies"):\n',
     '    if False:\n',
     ['test_vis_no_database_copy_at_all']),
    ('V2-reserve-follows-symref',
     '"update-ref", "--no-deref", "--stdin"]',
     '"update-ref", "--stdin"]',
     ['test_vis_f2_reserve_never_writes_through_a_symbolic_ref']),
    ('V2-object-hash-unchecked',
     'if digest.hexdigest() != sha:\n                raise',
     'if False:\n                raise',
     ['test_vis_cat_file_batch_wrong_bytes']),
    ('V2-batch-count-type-unchecked',
     'if seen >= len(shas) or sha != shas[seen] or typ != want:',
     'if False:',
     ['test_vis_cat_file_batch_another_object']),
    ('V2-tar-tail-unscanned',
     '        if _tar_header_ok(data, p):\n            raise _Partial(b"", f"tar: a member header',
     '        if False:\n            raise _Partial(b"", f"tar: a member header',
     ['test_vis_tar_reader_nothing']),
    ('V2-zip-count-unchecked',
     'if total != 0xFFFF and total != len(entries) & 0xFFFF:',
     'if False:',
     ['test_vis_zip_reader_nothing']),
    ('V2-cache-checksum-unchecked', 'if check != self._sum(body):', 'if False:',
     ['test_f1_damaged_stale_or_unreadable_cache_is_read_again']),
    ('V2-cache-ignores-scanner-bytes', 'src + b"\\0" + env.encode()', 'env.encode()',
     ['test_f1_changed_scanner_reads_every_blob_again']),
    ('V2-cache-keeps-unreadable', 'if not one.unreadable:', 'if True:',
     ['test_f1_unreadable_content_is_never_cached']),
    ('V2-cache-off-ignored', 'persist=not a.no_cache', 'persist=True',
     ['test_f1_no_cache_writes_nothing']),
    ('V2-cache-hit-loses-mentions', 'unverified, oor, numbers = hit\n',
     'unverified, oor, numbers = hit[0], hit[1], ()\n',
     ['test_f1_second_run_reads_no_blob_and_loses_no_mention']),
    ('V2-cache-hit-loses-out-of-range', 'scan.count("mentions_out_of_range", oor)', 'pass',
     ['test_f1_second_run_reads_no_blob_and_loses_no_mention']),
    ('V2-time-budget-ignored', 'if deadline is not None and time.monotonic() >= deadline:', 'if False:',
     ['test_f1_time_budget_is_blind_not_a_smaller_answer']),
    ('V2-no-second-read', 'fresh = absorb(scan, rescan())', 'fresh = scan',
     ['test_f2_during_uncommitted_row', 'test_f2_during_commit_message']),
    ('V2-first-read-forgotten', 'fresh = absorb(scan, rescan())', 'fresh = rescan()',
     ['test_f2_an_id_seen_by_the_first_read_stays_used']),
    ('V2-no-check-after-the-ref', 'where = None if n is None else confirm(fresh, n, info, rescan)', 'where = None',
     ['test_f2_at_create_uncommitted_row', 'test_f2_at_create_ref_name']),
    ('V2-failed-recheck-is-free', 'raise Blind(f"{lost}: {e}") from e', 'return None',
     ['test_f2_reservation_that_cannot_be_rechecked_is_blind']),
    ('V2-own-reservation-counted', 'refs = [r for r in refs if r[2] != own_ref]', 'pass',
     ['test_f4_separate_git_dir_repository_is_read']),
    ('V2-partial-next-silent', 'if a.allow_partial != partial_next:', 'if False:',
     ['test_f3_partial_next_needs_the_flag']),
    ('V2-separate-git-dir-blind', 'os.path.realpath(p) == me or (stands_in and not i)', 'os.path.realpath(p) == me',
     ['test_f4_separate_git_dir_repository_is_read']),
    ('V2-lock-read-as-reservation', 'or git(top, "symbolic-ref", "-q", ref, check=False)):',
     'or git(top, "symbolic-ref", "-q", ref, check=False) or "File exists" in err):',
     ['test_f5_stale_ref_lock_is_blind_and_named', 'test_r3_lock_refusal_with_a_long_path']),
    ('V2-lock-not-waited-for', 'for delay in (0, *LOCK_DELAYS):', 'for delay in (0,):',
     ['test_f5_lock_released_during_the_wait_is_not_blind']),
    ('V2-writer-failure-is-lost-race', 'raise Blind(f"git update-ref failed and {ref} does not exist: {err[:200]}")',
     'return True, err', ['test_f5_writer_that_does_not_work_is_blind']),
    ('V2-large-object-digest-unchecked', 'if not self.left and self._digest.hexdigest() != self._sha:', 'if False:',
     ['test_f6_large_object_with_wrong_bytes_is_blind']),
    # review round 2 of v2: R2-1 one mutant per component of the cache key, R2-2 the third read
    ('V2R2-key-without-prefix', '_zstd is not None, prefix))', '_zstd is not None))',
     ['test_r2_prefix_change_reads_blobs_again', 'test_r2_scanner_key_changes_with_every_component']),
    ('V2R2-key-without-file-bytes', 'hashlib.sha256(src + b"\\0" + env.encode())', 'hashlib.sha256(b"\\0" + env.encode())',
     ['test_r2_scanner_key_changes_with_every_component']),
    ('V2R2-key-without-sys-version', 'repr((sys.version, zlib', 'repr((zlib',
     ['test_r2_scanner_key_changes_with_every_component']),
    ('V2R2-key-without-zlib-version', 'zlib.ZLIB_RUNTIME_VERSION, _zstd is not None, prefix', '_zstd is not None, prefix',
     ['test_r2_scanner_key_changes_with_every_component']),
    ('V2R2-key-without-zstd', 'zlib.ZLIB_RUNTIME_VERSION, _zstd is not None, prefix', 'zlib.ZLIB_RUNTIME_VERSION, prefix',
     ['test_r2_scanner_key_changes_with_every_component']),
    ('V2R2-confirm-incomplete-not-blind', '    if after.incomplete():\n        raise Blind(f"{lost}: a worktree',
     '    if False:\n        raise Blind(f"{lost}: a worktree', ['test_rv_worktree_unexaminable_at_third_read']),
    # review round 3 of v2 (reviewer mutants RM3-1, RM3-3, RM3-4 of /mnt/DATA7TB/claude-tmp/reviews/alloc_r3/rm3/rm3_mutants.py,
    # registered under the author's scheme): each yields a duplicate id and was not killed by a deterministic test
    ('V2R3-identical-note-claimed', '        err = proc.stderr.decode(errors="replace").strip()\n',
     '        err = proc.stderr.decode(errors="replace").strip()\n'
     '        if git(top, "rev-parse", "-q", "--verify", ref, check=False).decode("ascii", "replace").strip() == blob:\n'
     '            return False, ""\n',
     ['test_r3_identical_note_at_create_is_a_lost_race', 'test_r3_identical_note_stale_scan_api']),
    ('V2R3-absorb-drops-reserved', '    later.reserved |= earlier.reserved\n', '    later.reserved = set(later.reserved)\n',
     ['test_r3_reservation_seen_by_first_read_stays_used', 'test_r3_absorb_keeps_reservations_of_the_earlier_read']),
    ('V2R3-worktree-top-not-resolved', '    if their_top != os.path.realpath(p):\n', '    if their_top != os.path.normpath(p):\n',
     ['test_r3_member_worktree_through_symlink_holding_next_number', 'test_r3_member_worktree_through_symlink_is_read']),
]

# review round 4 of v2 and the decision-point enumeration (docs/findings/id_allocator_decision_points.md):
# the reviewer's RM4-1 (readback-by-presence), RM4-10 (id-identical-note-claimed), RM4-3 (own-ref-filtered-by-object),
# RM4-7 (prunable-stat-follows-link), RM4-9 (self-by-leaf-name), RM4-6 (absorb-drops-mentions) and RM4-5 (absorb-drops-db-rows,
# equivalent for duplicate safety, killed by a unit test) of alloc_r4/rm4/rm4_mutants.py; the rest are the author's own
# mutants of the other decision points.
_V2R4 = [
    ('V2R4-readback-by-presence', '.strip() != blob:', '.strip() == "":',
     ['test_r4_read_back_finds_another_note_is_blind']),
    ('V2R4-id-identical-note-claimed',
     '        if want is not None:\n            return None, f"{ref} already exists: {err[:200]}"\n',
     '        if want is not None:\n'
     '            if git(top, "rev-parse", "-q", "--verify", ref, check=False).decode("ascii", "replace").strip() == blob:\n'
     '                return n, ref\n'
     '            return None, f"{ref} already exists: {err[:200]}"\n',
     ['test_r4_reserve_id_identical_note_is_a_lost_race']),
    ('V2R4-own-ref-filtered-by-object', '    refs = [r for r in refs if r[2] != own_ref]\n',
     '    refs = [r for r in refs if r[0] not in {x[0] for x in refs if x[2] == own_ref}]\n',
     ['test_r4_other_spelling_with_our_note_still_counts']),
    ('V2R4-own-ref-not-filtered', '    refs = [r for r in refs if r[2] != own_ref]\n', '    refs = list(refs)\n',
     ['test_r4_confirm_sees_each_source_and_leaves_only_our_ref_out']),
    ('V2R4-self-by-leaf-name', 'if os.path.realpath(p) == me or (stands_in and not i):',
     'if os.path.basename(os.path.realpath(p)) == os.path.basename(me) or (stands_in and not i):',
     ['test_r4_member_with_the_same_leaf_name_is_read']),
    ('V2R4-absorb-drops-mentions',
     '    for n, where in earlier.mentioned.items():\n        later.mentioned.setdefault(n, where)\n', '    pass\n',
     ['test_r4_mention_seen_by_first_read_stays_used', 'test_r4_absorb_keeps_everything_the_earlier_read_saw']),
    ('V2R4-absorb-drops-db-rows',
     '    for n, rows in earlier.db_ids.items():\n        later.db_ids.setdefault(n, rows)\n', '    pass\n',
     ['test_r4_absorb_keeps_everything_the_earlier_read_saw']),
    ('V2R4-absorb-earlier-db-rows-win', 'later.db_ids.setdefault(n, rows)', 'later.db_ids[n] = rows',
     ['test_r4_absorb_keeps_everything_the_earlier_read_saw']),
    ('V2R4-absorb-drops-unknown',
     '    later.unknown += [u for u in earlier.unknown if u not in later.unknown]\n', '    pass\n',
     ['test_r4_absorb_keeps_everything_the_earlier_read_saw']),
    ('V2R4-absorb-drops-unreadable',
     '    later.unreadable += [u for u in earlier.unreadable if u not in later.unreadable]\n', '    pass\n',
     ['test_r4_absorb_keeps_everything_the_earlier_read_saw']),
    ('V2R4-race-budget-unbounded', '        if lost >= MAX_RACE_RETRIES:', '        if False:',
     ['test_r4_race_loss_is_remembered_and_budgeted']),
    ('V2R4-used-ignores-mentions', '        if n in self.mentioned:\n            return self.mentioned[n]\n',
     '        if False:\n            return self.mentioned[n]\n', ['test_r4_scan_used_precedence_and_sources']),
    ('V2R4-used-ignores-database', '        if n in self.db_ids:\n            return "database:',
     '        if False:\n            return "database:', ['test_r4_scan_used_precedence_and_sources']),
    ('V2R4-used-ignores-reserved', '        if n in self.reserved:\n            return "reserved"\n',
     '        if False:\n            return "reserved"\n', ['test_r4_scan_used_precedence_and_sources']),
    ('V2R4-used-probe-never', '        if probe and self.probe is not None and self.probe(n):',
     '        if False:', ['test_r4_scan_used_precedence_and_sources']),
    ('V2R4-used-probe-always', '        if probe and self.probe is not None and self.probe(n):',
     '        if self.probe is not None and self.probe(n):', ['test_r4_scan_used_precedence_and_sources']),
    ('V2R4-reserve-id-ignores-used',
     '            if want is not None:\n                return None, f"{fmt(scan.prefix, n)} is already used ({where})"',
     '            if False:\n                return None, f"{fmt(scan.prefix, n)} is already used ({where})"',
     ['test_r4_reserve_id_used_is_refused_for_each_source']),
    ('V2R4-auto-reserve-no-skip',
     '            n += 1  # a used number is skipped; only a LOST RACE spends the retry budget\n            continue\n',
     '            pass\n', ['test_r4_auto_reserve_skips_a_mention_after_a_lost_race']),
    ('V2R4-confirm-probes', '    return after.used(n, probe=False)', '    return after.used(n, probe=True)',
     ['test_r4_confirm_sees_each_source_and_leaves_only_our_ref_out']),
    ('V2R4-create-ref-symbolic-dropped',
     '        if (git(top, "rev-parse", "-q", "--verify", ref, check=False)\n                or git(top, "symbolic-ref", "-q", ref, check=False)):',
     '        if (git(top, "rev-parse", "-q", "--verify", ref, check=False)):',
     ['test_r4_create_ref_symbolic_ref_at_the_name_is_taken']),
    ('V2R4-classify-bare-is-member', '    if "bare" in rec:\n        return "not", "a bare',
     '    if False:\n        return "not", "a bare', ['test_r4_classify_bare_is_not_a_member']),
    ('V2R4-classify-no-git-link-is-proof',
     'return "unknown", "prunable: the path is present but holds no .git link',
     'return "not", "prunable: the path is present but holds no .git link',
     ['test_r4_classify_prunable_present_without_git_link_is_unknown']),
    ('V2R4-classify-not-a-repository-is-not-member', '        return "unknown", f"git cannot run there: {err}"',
     '        return "not", f"git cannot run there: {err}"', ['test_r4_classify_not_a_repository_is_unknown']),
    ('V2R4-worktree-heads-not-tips',
     '            if head.strip("0"):   # an unborn branch has the all-zero HEAD\n                scan.heads.add(head)\n',
     '            pass\n', ['test_r4_member_detached_head_row_is_read']),
    ('V2R4-unknown-worktree-read-as-member', '            scan.unknown.append({"path": p, "reason": why})',
     '            members.append(p)', ['test_r4_member_link_to_unmounted_volume_is_blind',
                                 'test_s1n_moved_member_new_repository_at_old_path',
                                 'test_s1a_locked_mountpoint_root_inside_this_repository']),
    ('V2R4-ref-held-one-spelling',
     'for name in {RESERVED_NS + fmt(prefix, n), f"{RESERVED_NS}{prefix}-{n}"}:',
     'for name in {RESERVED_NS + fmt(prefix, n)}:', ['test_r4_ref_held_looks_up_both_spellings']),
    ('V2R4-reservation-ref-not-counted',
     '                scan.reserved.add(check_domain(m.group(1), f"reservation ref {show(name)}"))\n                continue\n',
     '                continue\n', ['test_r4_auto_reserve_starts_after_every_reservation_ref']),
    ('V2R4-lock-file-not-checked',
     '    if os.path.lexists(lock):\n        raise Blind(',
     '    if False:\n        raise Blind(', ['test_r3_lock_refusal_with_a_long_path', 'test_r3_lock_refusal_with_a_short_path']),
]

_SEEN = {(m[1], m[2]) for m in MUTANTS + _PORTED_R10 + _REVIEW_R5 + _R10 + _PORTED_R11 + _REVIEW_R6 + _R11
         + _REVIEW_R7 + _R12 + _REVIEW_R8 + _R13}
# a generated decoder mutant that is the same text change as a named one above (R9-items-decoded-
# with-replace, RE4, RD7-PORTED, RE8-PORTED) is not run twice
_DECODER = [m for m in _DECODER if (m[1], m[2]) not in _SEEN]

MUTANTS = ([m for m in ([m for m in MUTANTS if m[0] not in _RETIRED_R10] + _PORTED_R10 + _REVIEW_R5 + _R10)
            if m[0] not in _RETIRED_R11]
           + _PORTED_R11 + _REVIEW_R6 + _R11 + _REVIEW_R7 + _R12 + _REVIEW_R8 + _R13 + _DECODER)
# review round 5 (R5-1 class: an absent or unreadable path read as "not a member"; R5-2/R5-3 reviewer mutants registered)
_V2R5 = [('V2R5-rm5-1-stands-in-or',
  'if os.path.realpath(p) == me or (stands_in and not i):',
  'if os.path.realpath(p) == me or (stands_in or not i):',
  ['test_rv3_main_worktree_db_counts_from_linked']),
 ('V2R5-rm5-2-readback-accepts-absent',
  '.decode("ascii", "replace").strip() != blob:',
  '.decode("ascii", "replace").strip() not in (blob, ""):',
  ['test_r4_read_back_finds_no_ref_is_blind', 'test_vis_reservation_read_back']),
 ('V2R5-rm5-3-id-lost-race-claimed',
  '        if want is not None:\n            return None, f"{ref} already exists: {err[:200]}"',
  '        if want is not None:\n            return n, ref',
  ['test_r4_reserve_id_identical_note_is_a_lost_race',
   'test_r4_reserve_id_other_note_is_a_lost_race',
   'test_r4_reserve_id_lost_race_does_not_give_another_id']),
 ('V2R5-rm5-4-auto-lost-race-claimed',
  '        lost += 1\n',
  '        return n, ref\n',
  ['test_race_loser_after_scan_never_overwrites', 'test_r3_identical_note_at_create_is_a_lost_race', 'test_r4_race_loss_is_remembered_and_budgeted']),
 ('V2R5-rm5-5-taken-only-by-symref',
  '        if (git(top, "rev-parse", "-q", "--verify", ref, check=False)\n                or git(top, "symbolic-ref", "-q", ref, check=False)):',
  '        if (False\n                or git(top, "symbolic-ref", "-q", ref, check=False)):',
  ['test_r4_create_ref_symbolic_ref_at_the_name_is_taken', 'test_create_only_refuses_existing_ref_from_race', 'test_race_loser_after_scan_never_overwrites', 'test_r3_identical_note_at_create_is_a_lost_race', 'test_r4_race_loss_is_remembered_and_budgeted']),
 ('V2R5-rm5-7-main-ignores-late-use',
  '    if where is not None:\n        print(f"refused: {fmt(a.prefix, n)} came into use',
  '    if False:\n        print(f"refused: {fmt(a.prefix, n)} came into use',
  ['test_f2_at_create_uncommitted_row', 'test_f2_at_create_ref_name']),
 ('V2R5-rm5-8-reserve-allows-no-tree-scan',
  '    if a.no_tree_scan:\n        print("reserve refuses --no-tree-scan',
  '    if False:\n        print("reserve refuses --no-tree-scan',
  ['test_reserve_refuses_partial_scan']),
 ('V2R5-rm5-9-update-ref-failure-read-as-created',
  '    raise Blind(f"git update-ref failed and {ref} does not exist: {err[:200]}")',
  '    return False, ""',
  ['test_f5_writer_that_does_not_work_is_blind']),
 ('V2R5-rm5-10-mention-lookbehind-excludes-slash',
  'rb"(?<![A-Za-z0-9_])"',
  'rb"(?<![A-Za-z0-9_/.])"',
  ['test_r4_mention_seen_by_first_read_stays_used', 'test_ref_name_is_read']),
 ('V2R5-rm5-12-own-ref-filtered-by-number',
  '    refs = [r for r in refs if r[2] != own_ref]\n',
  "    refs = [r for r in refs if not (own_ref and r[2].startswith(RESERVED_NS) and r[2].rsplit('-', 1)[-1].lstrip('0') == own_ref.rsplit('-', "
  "1)[-1].lstrip('0'))]\n",
  ['test_r4_other_spelling_with_our_note_still_counts', 'test_r4_confirm_sees_each_source_and_leaves_only_our_ref_out']),
 ('V2R5-rm5-13-confirm-checks-only-reserved',
  '    return after.used(n, probe=False)\n',
  "    return 'reserved' if n in after.reserved else None\n",
  ['test_f2_at_create_uncommitted_row', 'test_f2_at_create_ref_name']),
 ('V2R5-rm5-16-second-read-incomplete-ignored',
  '        if fresh.incomplete():\n            raise Blind(',
  '        if False:\n            raise Blind(',
  ['test_r5_second_read_incomplete_reserves_nothing']),
 ('V2R5-rm5-18-first-member-db-skipped',
  '    for wt in members:\n',
  '    for wt in members[1:]:\n',
  ['test_sibling_worktree_uncommitted_db_counts', 'test_r4_member_with_the_same_leaf_name_is_read']),
 ('V2R5-rm5-19-other-refs-not-db-tips',
  '    commit_tips = sorted({sha for sha in tips if peeled[sha][1] == "commit"})\n',
  '    commit_tips = sorted({sha for sha in tips if peeled[sha][1] == "commit" and sha not in other_refs})\n',
  ['test_vis_other_worktree_private_ref_is_read']),
 ('V2R5-rm5-20-reserved-name-zero-padded-is-text',
  '            m = re.fullmatch(re.escape(prefix) + r"-([0-9]+)", tail)\n',
  '            m = re.fullmatch(re.escape(prefix) + r"-([1-9][0-9]*)", tail)\n',
  ['test_r4_auto_reserve_starts_after_every_reservation_ref', 'test_r4_reservation_ref_counts_as_used_by_next', 'test_reservation_raises_max']),
 ('V2R5-rm5-21-prunable-unexaminable-path-is-not',
  '            return "unknown", f"prunable, and the path cannot be examined ({e.strerror})"',
  '            return "not", f"prunable, and the path cannot be examined ({e.strerror})"',
  ['test_r4_unsearchable_parent_is_blind']),
 ('V2R5-nonprunable-path-oserror-is-not',
  '            return "unknown", f"the path cannot be examined ({e.strerror})"',
  '            return "not", f"the path cannot be examined ({e.strerror})"',
  ['test_r4_unsearchable_parent_is_blind']),
 ('V2R5-prunable-absent-is-member',
  '            return "unknown", (f"prunable registration whose path',
  '            return "member", (f"prunable registration whose path',
  ['test_r4_classify_prunable_gone_is_not_a_member', 'test_r5_moved_member_is_blind_not_a_duplicate']),
 ('V2R5-prunable-present-no-link-is-member',
  '            return "unknown", "prunable: the path is present but holds no .git link (git worktree repair could revive it)"',
  '            return "member", "prunable: the path is present but holds no .git link (git worktree repair could revive it)"',
  ['test_r4_classify_prunable_present_without_git_link_is_unknown']),
 ('V2R5-rm5-22-unknown-counted-as-not',
  '        elif verdict == "not":\n',
  '        elif verdict != "member":\n',
  ['test_r4_unlisted_registration_is_blind', 'test_r4_unsearchable_parent_is_blind']),
 ('V2R5-prunable-absent-is-not',
  '            return "unknown", (f"prunable registration whose path',
  '            return "not", (f"prunable registration whose path',
  ['test_r5_moved_member_is_blind_not_a_duplicate',
   'test_r5_member_parent_moved_to_unmounted_volume_is_blind',
   'test_r4_classify_prunable_gone_is_not_a_member',
   'test_r4_prunable_gone_member_is_not_read_and_not_blind']),
 ('V2R5-prunable-absent-no-advice',
  'run `git worktree prune` (it is gone) or "',
  'run gc (it is gone) or "',
  ['test_r4_classify_prunable_gone_is_not_a_member', 'test_member_stale_prunable_path_is_not_read']),
 ('V2R5-absent-member-skipped-before-classify',
  '        verdict, why = classify(p, rec, mine)\n',
  '        if not os.path.lexists(p):\n            continue\n        verdict, why = classify(p, rec, mine)\n',
  ['test_r5_moved_member_is_blind_not_a_duplicate', 'test_r5_member_parent_moved_to_unmounted_volume_is_blind']),
 ('V2R5-unknown-prunable-not-recorded',
  '        else:\n            scan.unknown.append({"path": p, "reason": why})',
  '        elif "prunable" not in rec:\n            scan.unknown.append({"path": p, "reason": why})',
  ['test_r5_moved_member_is_blind_not_a_duplicate', 'test_r5_member_parent_moved_to_unmounted_volume_is_blind']),
 ('V2R5-unknown-absent-not-recorded',
  '        else:\n            scan.unknown.append({"path": p, "reason": why})',
  '        elif os.path.lexists(p):\n            scan.unknown.append({"path": p, "reason": why})',
  ['test_r5_moved_member_is_blind_not_a_duplicate', 'test_r5_locked_absent_member_is_blind']),
 ('V2R5-locked-absent-is-not',
  '            return "unknown", (f"{kind} worktree whose path',
  '            return ("not" if "locked" in rec else "unknown"), (f"{kind} worktree whose path',
  ['test_r5_locked_absent_member_is_blind']),
 ('V2R5-unlocked-absent-is-not',
  '            return "unknown", (f"{kind} worktree whose path',
  '            return ("unknown" if "locked" in rec else "not"), (f"{kind} worktree whose path',
  ['test_r4_classify_not_prunable_absent_path_is_unknown']),
 ('V2R5-incomplete-ignores-unknown',
  '        return bool(self.unknown or self.unreadable)',
  '        return bool(self.unreadable)',
  ['test_r5_moved_member_is_blind_not_a_duplicate', 'test_r4_unlisted_registration_is_blind']),
 ('V2R5-prunable-gitlink-unexaminable-is-not',
  '            return "unknown", f"prunable, and its .git link cannot be examined ({e.strerror})"',
  '            return "not", f"prunable, and its .git link cannot be examined ({e.strerror})"',
  ['test_r4_prunable_unreadable_path_is_blind']),
 ('V2R5-no-toplevel-is-not',
  '        return "unknown", f"git reports no top level there: {err}"',
  '        return "not", f"git reports no top level there: {err}"',
  ['test_r5_no_top_level_is_blind']),
 ('V2R5-absent-prunable-reason-lost',
  '        else:\n            scan.unknown.append({"path": p, "reason": why})',
  '        else:\n            scan.unknown.append({"path": p, "reason": ""})',
  ['test_r5_moved_member_is_blind_not_a_duplicate'])]

# review s1 (fresh budget, round 2; operator decision 2026-12-18: fail closed on any doubt). RS1-* are the
# reviewer's mutants (RS1-stat-dangling-link-absent and RS1-reftable-per-worktree-refs-dropped PORTED to
# the new sites of _absent_proof and _reftable_refs); V2S1-* are the author's, one per decision point of
# docs/findings/id_allocator_decision_points.md section H.
_PS = ('PSEUDO_REFS = ("FETCH_HEAD", "MERGE_HEAD", "ORIG_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "REBASE_HEAD",\n'
       '               "AUTO_MERGE", "BISECT_HEAD")')
_PS_NAMES = ["FETCH_HEAD", "MERGE_HEAD", "ORIG_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "REBASE_HEAD",
             "AUTO_MERGE", "BISECT_HEAD"]
_V2S1 = [
 ('RS1-stat-dangling-link-absent',
  '                raise Blind(f"{label}: {show(cur)} is a symbolic link to {what} that does not exist "\n'
  '                            "(a volume that is not mounted?)") from e',
  '                return False',
  ['test_r4_dangling_symlink_db_is_blind', 'test_s1_stat_present_by_property']),
 ('RS1-reftable-per-worktree-refs-dropped',
  '    for gd in _other_worktree_dirs(common, gitdir):\n        for sha, _, name in for_each_ref(top, gd):',
  '    for gd in _other_worktree_dirs(common, gitdir)[:0]:\n        for sha, _, name in for_each_ref(top, gd):',
  ['test_s1m_private_ref_of_a_registration_is_read', 'test_s1m_private_ref_read_for_every_registration_by_property']),
 ('V2S1-classify-no-dotgit-entry-is-not',
  '            return "unknown", (f"{kind} worktree whose path {show(p)} is present but holds no .git entry (an unmounted "',
  '            return "not", (f"{kind} worktree whose path {show(p)} is present but holds no .git entry (an unmounted "',
  ['test_s1a_locked_mountpoint_root_inside_this_repository', 'test_s1_classify_never_answers_not_except_bare']),
 ('V2S1-classify-other-repo-is-not',
  '        return "unknown", (f"git at the registered path {show(p)} reports another repository (the registered working "',
  '        return "not", (f"git at the registered path {show(p)} reports another repository (the registered working "',
  ['test_s1n_moved_member_new_repository_at_old_path', 'test_s1b_locked_mountpoint_root_inside_another_repository']),
 ('V2S1-registration-identity-dropped',
  '    if not _registration_is(gd, mine, p):',
  '    if False:',
  ['test_s1_gitfile_names_another_registration']),
 ('V2S1-core-worktree-elsewhere-is-not',
  '        return "unknown", (f"the working copy of the registration at {show(p)} is {show(their_top)} (core.worktree): "',
  '        return "not", (f"the working copy of the registration at {show(p)} is {show(their_top)} (core.worktree): "',
  ['test_s1p_core_worktree_member_copy_elsewhere']),
 ('V2S1-registration-is-main-always-true',
  '        return _dotgit_target(p) == mine',
  '        return True',
  ['test_s1_registration_is_by_property']),
 ('V2S1-registration-dotgit-back-link-ignored',
  '    if _dotgit_target(p) != gd:\n        return False',
  '    if False:\n        return False',
  ['test_s1_registration_is_by_property']),
 ('V2S1-registration-gitdir-file-ignored',
  '    return os.path.basename(target) == ".git" and os.path.realpath(os.path.dirname(target)) == os.path.realpath(p)',
  '    return True',
  ['test_s1_registration_is_by_property']),
 ('V2S1-registration-parent-dir-ignored',
  '    if os.path.realpath(os.path.dirname(gd)) != os.path.realpath(os.path.join(mine, "worktrees")):\n        return False',
  '    if False:\n        return False',
  ['test_s1_registration_is_by_property']),
 ('V2S1-absent-proof-dangling-parent-is-absent',
  '            except (FileNotFoundError, NotADirectoryError) as e:\n                what = "a file"',
  '            except (FileNotFoundError, NotADirectoryError) as e:\n'
  '                if i < len(parts) - 1:\n                    return False\n                what = "a file"',
  ['test_s1e_member_docs_dir_on_unmounted_volume', 'test_s1_stat_present_by_property']),
 ('V2S1-absent-proof-unexaminable-is-absent',
  '            raise Blind(f"{label}: the path {show(cur)} cannot be examined ({e.strerror})") from e\n        if stat.S_ISLNK',
  '            return False\n        if stat.S_ISLNK',
  ['test_s1_unexaminable_parent_is_blind']),
 ('V2S1-registration-dirs-dangling-is-none',
  '            return []\n        raise\n',
  '            return []\n        return []\n',
  ['test_s1s_registrations_directory_is_dangling_link', 'test_s1_registration_dirs_by_property']),
 ('V2S1-registration-link-skipped',
  '            if ent.is_symlink():\n                # review s1 S1-4',
  '            if False:\n                # review s1 S1-4',
  ['test_s1j_registration_dir_is_dangling_link', 'test_s1_registration_dir_is_a_live_link']),
 ('V2S1-reftable-name-filter-inverted',
  '            if name.startswith(PER_WORKTREE_NS):\n                others.add(sha)',
  '            if not name.startswith(PER_WORKTREE_NS):\n                others.add(sha)',
  ['test_s1m_private_ref_of_a_registration_is_read']),
 ('V2S1-pseudo-ref-member-dirs-not-read',
  '    for d in [gitdir] + _other_worktree_dirs(common, gitdir):\n        for name in IN_PROGRESS:',
  '    for d in [gitdir]:\n        for name in IN_PROGRESS:',
  ['test_s1_pseudo_ref_of_a_member_names_a_tip', 'test_s1_rebase_in_a_member_is_blind']),
 ('V2S1-pseudo-ref-read-not-collected',
  '            tips |= _pseudo_ref(top, d, name)',
  '            _pseudo_ref(top, d, name)',
  ['test_s1_pseudo_refs_each_name_a_tip']),
 ('V2S1-pseudo-ref-malformed-accepted',
  '        if not _SHA.fullmatch(word) or not word.strip("0"):\n            raise Blind(',
  '        if not _SHA.fullmatch(word) or not word.strip("0"):\n            continue\n        if False:\n            raise Blind(',
  ['test_s1_pseudo_ref_malformed_is_blind']),
 ('V2S1-pseudo-ref-missing-object-ignored',
  '    if answer.count(b"\\n") != len(shas) or b" missing" in answer:',
  '    if False:',
  ['test_s1_pseudo_ref_naming_a_missing_object_is_blind']),
 ('V2S1-pseudo-ref-empty-accepted',
  '        if name == "FETCH_HEAD":\n            return set()',
  '        if True:\n            return set()',
  ['test_s1_pseudo_ref_malformed_is_blind']),
 ('V2S1-pseudo-ref-not-regular-accepted',
  '    if not stat.S_ISREG(st.st_mode):\n        raise Blind(f"{show(path)} is not a regular file: what it names cannot be told")',
  '    if False:\n        raise Blind(f"{show(path)} is not a regular file: what it names cannot be told")',
  ['test_s1_pseudo_ref_that_is_a_link_or_a_directory_is_blind']),
 ('V2S1-index-members-dropped',
  '    for wt in [top] + members:       # the index',
  '    for wt in [top]:       # the index',
  ['test_s1_staged_only_row_in_a_member']),
 ('V2S1-index-this-worktree-dropped',
  '    for wt in [top] + members:       # the index',
  '    for wt in members:       # the index',
  ['test_s1t_staged_only_row_in_this_worktree']),
 ('V2S1-index-conflict-stages-dropped',
  '        parts = stages.setdefault(int(stage), [None] * len(paths))',
  '        if int(stage):\n            continue\n        parts = stages.setdefault(int(stage), [None] * len(paths))',
  ['test_s1u_conflicted_pull_from_url_incoming_row', 'test_s1_conflicted_index_alone_stage_three']),
 ('V2S1-index-mode-unchecked',
  '        if mode not in (b"100644", b"100755"):',
  '        if False:',
  ['test_s1_index_entry_that_is_a_link_is_blind']),
 ('V2S1-state-tips-not-merged-into-other-refs',
  '    other_refs = set(other_refs) | state_tips',
  '    other_refs = set(other_refs)',
  ['test_s1u_conflicted_pull_from_url_incoming_row', 'test_s1_pseudo_refs_each_name_a_tip']),
 ('V2S1-locked-head-not-a-tip-ported',
  '            if head.strip("0"):   # an unborn branch has the all-zero HEAD\n                scan.heads.add(head)',
  '            if head.strip("0") and "locked" not in rec:   # an unborn branch has the all-zero HEAD\n'
  '                scan.heads.add(head)',
  ['test_s1q_locked_member_detached_head_commit_is_read', 'test_s1_unlocked_member_detached_head_commit_is_read']),
]
for _n in _PS_NAMES:
    _V2S1.append((f'V2S1-pseudo-ref-{_n}-dropped', _PS,
                  (_PS.replace(f', "{_n}"', '') if _n == "BISECT_HEAD"
                   else (_PS.replace(f'"{_n}", ', '', 1) if f'"{_n}", ' in _PS else _PS.replace(f'"{_n}",', '', 1))),
                  ['test_s1_pseudo_refs_each_name_a_tip']))
for _n in ("rebase-merge", "rebase-apply", "sequencer"):
    _V2S1.append((f'V2S1-in-progress-{_n}-ignored',
                  'IN_PROGRESS = ("rebase-merge", "rebase-apply", "sequencer")',
                  'IN_PROGRESS = (' + ", ".join(f'"{x}"' for x in ("rebase-merge", "rebase-apply", "sequencer") if x != _n) + ',)',
                  ['test_s1_rebase_in_progress_is_blind', 'test_s1_sequencer_and_rebase_apply_dirs_are_blind']))

# the reviewer's remaining RS1-* mutants, verbatim (review s1)
_RS1_VERBATIM = [('RS1-stat-oserror-absent',
  '    except OSError as e:\n'
  '        raise Blind(f"{label}: the database file cannot be examined ({e.strerror})") from e',
  '    except OSError as e:\n        return False',
  ['test_r4_unreadable_db_directory_is_blind']),
 ('RS1-stat-nonregular-absent',
  '        raise Blind(f"{label}: not a regular file")',
  '        return False',
  ['test_r4_db_path_directory_is_blind']),
 ('RS1-dbpresent-crosscheck-dropped',
  '    if _listed(path, label):\n        raise Blind(f"{label}: the directory listed it but it was reported absent")',
  '    if False:\n        raise Blind(f"{label}: the directory listed it but it was reported absent")',
  ['test_vis_working_copy_reported_absent']),
 ('RS1-member-db-isfile',
  '        if db_present(sib_db, f"worktree:{show(wt)}:{db_path}"):',
  '        if os.path.isfile(sib_db):',
  ['test_r4_dangling_symlink_db_is_blind', 'test_sibling_worktree_uncommitted_db_counts']),
 ('RS1-work-db-isfile',
  '    if db_present(work_db, f"worktree:{db_path}"):',
  '    if os.path.isfile(work_db):',
  ['test_r4_dangling_symlink_db_is_blind', 'test_r4_db_path_directory_is_blind']),
 ('RS1-locked-head-not-a-tip',
  '            if head.strip("0"):   # an unborn branch has the all-zero HEAD\n                scan.heads.add(head)',
  '            if head.strip("0") and "locked" not in rec:   # an unborn branch has the all-zero HEAD\n'
  '                scan.heads.add(head)',
  ['test_r4_member_detached_head_row_is_read',
   'test_r4_locked_absent_worktree_is_blind',
   'test_r5_locked_absent_member_is_blind',
   'test_r4_cannot_tell_semantics_per_command']),
 ('RS1-unlisted-gitdir-unreadable-skipped',
  '        except OSError as e:\n'
  '            out.append({"path": ent.path, "reason": f"registration {show(ent.name)}: its gitdir file "',
  '        except OSError as e:\n'
  '            continue\n'
  '            out.append({"path": ent.path, "reason": f"registration {show(ent.name)}: its gitdir file "',
  ['test_r4_unlisted_registration_is_blind']),
 ('RS1-classify-top-not-resolved',
  '    if their_top != os.path.realpath(p):',
  '    if their_top != p:',
  ['test_r3_member_worktree_through_symlink']),
 ('RS1-other-wt-dirs-common-only',
  '        out += [ent.path for ent in _registration_dirs(os.path.join(common, "worktrees")) if ent.is_dir()]',
  '        out += []',
  ['test_vis_other_worktree_private_ref_is_read']),
 ('RS1-incomplete-ignores-unreadable',
  '        return bool(self.unknown or self.unreadable)',
  '        return bool(self.unknown)',
  ['test_r5_unreadable_container_is_partial', 'test_r4_confirm_incomplete_recheck_is_blind']),
 ('RS1-check-unknown-reads-free',
  '        return EXIT_BLIND if unknown_part else EXIT_OK',
  '        return EXIT_OK',
  ['test_r4_cannot_tell_semantics_per_command', 'test_r5_ry26_unreadable_registrations_is_blind']),
 ('RS1-next-incomplete-not-blind',
  '    if a.command == "next":\n        if scan.incomplete():',
  '    if a.command == "next":\n        if False:',
  ['test_r4_locked_absent_worktree_is_blind']),
 ('RS1-stash-third-parent-dropped',
  '        out.update(parents[entry][1:3])   # the index commit and the untracked-files commit',
  '        out.update(parents[entry][1:2])   # the index commit and the untracked-files commit',
  ['test_r4_stash_untracked_commit_is_read']),
 ('RS1-confirm-ignores-unreadable',
  '    if after.incomplete():\n        raise Blind(f"{lost}: a worktree or a content could not be read")',
  '    if after.unknown:\n        raise Blind(f"{lost}: a worktree or a content could not be read")',
  ['test_r4_confirm_incomplete_recheck_is_blind']),
 ('RS1-no-db-copy-ok',
  '    if not scan.sources.get("database_copies"):\n        raise Blind(',
  '    if False:\n        raise Blind(',
  ['test_vis_no_database_copy_at_all']),
 ('RS1-locked-is-not-a-member',
  '    if "bare" in rec:\n',
  '    if "bare" in rec or "locked" in rec:\n',
  ['test_r4_locked_absent_worktree_is_blind', 'test_r5_locked_absent_member_is_blind'])]
_V2S1 += _RS1_VERBATIM

_ABS = '            return "unknown", (f"{kind} worktree whose path {show(p)} is absent (moved'
_OTHER = '        return "unknown", (f"git at the registered path {show(p)} reports another repository (the registered working "'
_PORTED_S1 = {
 'R3-member-no-common-dir': ('    if theirs != mine:\n        # review s1 S1-1b',
                             '    if False:\n        # review s1 S1-1b'),
 'R4-absent-registered-is-not': (_ABS, _ABS.replace('"unknown"', '"not"', 1)),
 'R5-other-repository-is-member': (_OTHER, _OTHER.replace('"unknown"', '"member"', 1)),
 'V2R5-locked-absent-is-not': (_ABS, _ABS.replace('"unknown"', '("not" if "locked" in rec else "unknown")', 1)),
 'V2R5-unlocked-absent-is-not': (_ABS, _ABS.replace('"unknown"', '("unknown" if "locked" in rec else "not")', 1)),
 'R10-tree-parts-file-only': (
    'is not a file (None)."""\n    paths = [db_path + sfx for sfx in COPY_PARTS]\n',
    'is not a file (None)."""\n    paths = [db_path + sfx for sfx in COPY_PARTS[:1]]\n'),
}
_RETIRED_S1 = {'R4-prunable-head-not-recorded',   # EQUIVALENT since review s1: a prunable registration is always 'cannot tell' (BLIND before its HEAD matters)
               'RS1-locked-head-not-a-tip',   # the identical change as V2S1-locked-head-not-a-tip-ported (which names its killers)
               'R4-presence-dangling-link-is-absent',   # the same change as RS1-stat-dangling-link-absent
               'R3-member-no-common-dir'}   # EQUIVALENT since review s1: the later registration-identity check (_registration_is) refuses the same input; V2S1-registration-identity-dropped and V2S1-classify-other-repo-is-not cover it
_V2S1.append(('V2S1-index-parts-file-only',
              '    at the path is BLIND, as at a tip."""\n    paths = [db_path + sfx for sfx in COPY_PARTS]\n',
              '    at the path is BLIND, as at a tip."""\n    paths = [db_path + sfx for sfx in COPY_PARTS[:1]]\n',
              ['test_s1_conflicted_index_alone_stage_three', 'test_s1_staged_only_row_in_a_member']))

MUTANTS = [((m[0], *_PORTED_V2[m[0]], m[3]) if m[0] in _PORTED_V2 else m) for m in MUTANTS] + _V2 + _V2R4 + _V2R5 + _V2S1
MUTANTS = [((m[0], *_PORTED_S1[m[0]], m[3]) if m[0] in _PORTED_S1 else m) for m in MUTANTS if m[0] not in _RETIRED_S1]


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
