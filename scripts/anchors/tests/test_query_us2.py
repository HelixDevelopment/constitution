# test_query_us2.py — US2's queryable-metadata tests.
# Purpose: asserts that the generated index is QUERYABLE: every anchor carries its
#   classification, its propagation gate and its cross-references, the enum values come
#   from the closed set (universal / project-specific / mixed), and a bold-markdown
#   `**Classification:**` line whose value does not follow the label immediately still
#   resolves to the right value.
# Usage: python3 scripts/anchors/tests/test_query_us2.py — no arguments.
# Inputs: the canonical Constitution.md, the real generator, PyYAML.
# Outputs: PASS/FAIL lines per assertion.
# Side-effects: temporary directories only.
# Dependencies: constitution_generate.py; _paths.py; PyYAML.
# Cross-references: docs/scripts/test_query_us2.md; docs/scripts/constitution_generate.md;
#   docs/scripts/anchor_lib.md.
# Exit codes: 0 all assertions held; 1 one failed.
# constitution/scripts/anchors/tests/test_query_us2.py
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

# SIM905 is suppressed on the line below, not fixed: scripts/validation/git_env_class_census.py accepts HERMETIC only in this exact shape (a list literal or a split body makes it report the file UNSCRUBBED — measured, see scripts/gates/cm_python_lint_ratchet.sh).
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the `.split()` call IS the canonical form scripts/validation/git_env_class_census.py detects (AST: py_top_scrub needs a Call to .split() on a str constant; a list literal silently reads as an ineffective scrub)
    _ge_os.environ.pop(_ge_v, None)
import os  # noqa: E402, RUF100
import subprocess  # noqa: E402, RUF100
import tempfile  # noqa: E402, RUF100

import yaml  # noqa: E402, RUF100
from _paths import SRC  # noqa: E402, RUF100

GEN = os.path.join(os.path.dirname(__file__), "..", "constitution_generate.py")

# oracle: SPECIFIED (hand-stated schema requirement)
def test_every_anchor_has_classification_and_explicit_gate_key():
    with tempfile.TemporaryDirectory() as tmp:
        groups_dir = os.path.join(tmp, "groups")
        index_out = os.path.join(tmp, "index.yaml")
        r = subprocess.run(["python3", GEN, "generate", "--source", SRC,
                             "--groups-dir", groups_dir, "--index-out", index_out],
                            capture_output=True, check=False, text=True)
        assert r.returncode == 0, r.stderr
        with open(index_out) as f:
            idx = yaml.safe_load(f)
        assert idx["schema_version"] == 1
        for a in idx["anchors"]:
            # "mixed" added 2026-09-25 (census-validation finding): 2 real anchors
            # (§11.4.23, §11.4.24) carry this genuine third value — an enum check
            # that omits it would itself be wrong, not the generator.
            # "unstated" added 2026-09-26 (final whole-branch review finding
            # I-4): a 4th genuine value for an anchor whose source carries no
            # Classification line at all — see anchor_lib.derive_metadata's
            # own docstring for why defaulting silence to "universal" was
            # itself a §11.4.6 guess.
            assert a["classification"] in ("universal", "project-specific", "mixed", "unstated"), a["id"]
            assert "propagation_gate" in a, f"{a['id']} missing explicit propagation_gate key"

# oracle: INVARIANT (classification buckets partition the index and mixed count is the stated 2)
def test_filter_by_classification_matches_plain_yaml_list_comprehension():
    # US2's own Independent Test: a plain filter, no query engine, per
    # yaml-index-schema.md's Consumers section.
    with tempfile.TemporaryDirectory() as tmp:
        groups_dir = os.path.join(tmp, "groups")
        index_out = os.path.join(tmp, "index.yaml")
        subprocess.run(["python3", GEN, "generate", "--source", SRC,
                         "--groups-dir", groups_dir, "--index-out", index_out], check=True)
        with open(index_out) as f:
            idx = yaml.safe_load(f)
        universal = [a for a in idx["anchors"] if a["classification"] == "universal"]
        project_specific = [a for a in idx["anchors"] if a["classification"] == "project-specific"]
        # "mixed" added 2026-09-25 (census-validation finding): a 2-way partition
        # assumption (universal + project-specific == total) is wrong once the
        # real 3rd enum value is correctly extracted — 2 real anchors (§11.4.23,
        # §11.4.24) would otherwise silently vanish from this sum, making it a
        # false negative on exactly the anchors this test exists to catch.
        mixed = [a for a in idx["anchors"] if a["classification"] == "mixed"]
        # "unstated" added 2026-09-26 (final whole-branch review finding
        # I-4): a 3-way partition assumption is ALSO wrong — 108 real
        # anchors carry no Classification line at all and must NOT be
        # silently folded into "universal" (that was the exact defect this
        # anchor's own fix closes). Independently re-measured here, not
        # copied from the fix's own commit message.
        unstated = [a for a in idx["anchors"] if a["classification"] == "unstated"]
        assert len(universal) + len(project_specific) + len(mixed) + len(unstated) == len(idx["anchors"])
        assert len(universal) > 0  # this project's constitution is overwhelmingly universal-scoped
        assert len(mixed) == 2, f"expected exactly 2 mixed-classified anchors (§11.4.23, §11.4.24), got {len(mixed)}"
        # Re-measured 2026-10-08 (corpus + parser moved since 2026-09-26):
        # universal 173 -> 174 = +1 §11.4.276 ("Classification: universal",
        # landed 2026-10-05); an independent line grep of the corpus for a
        # Classification line stating universal also reads 174. unstated
        # 108 -> 110 = +2 for the bare-form anchors §1.1 and §2.1 (newly
        # recognised by anchor_lib; their source states no Classification).
        # Re-measured 2026-10-13: universal 174 -> 176 = +2 for §11.4.277 and
        # §11.4.278 (each states "Classification: universal (§11.4.17)"; the
        # count is the generator's measurement over the real corpus).
        # Re-measured 2026-10-23 (W1 canon, Jev anchors §11.4.279-§11.4.286
        # added, each "Classification: universal"): universal 176 -> 184 = +8.
        # 184 + 110 + 2 mixed = 296 = total index entries.
        # Re-measured 2026-10-26: universal 184 -> 186 = +1 §11.4.287
        # (destructive-path safeguard, landed 2026-10-24; this test was stale
        # at 184 before this change) +1 §11.4.288 (all work on main), each
        # "Classification: universal". 186 + 110 + 2 mixed = 298 = total index
        # entries (generator: "298 anchors across 12 groups").
        # Re-measured 2026-10-26 (second): +1 §11.4.289 (no stubs or mocks as evidence),
        # "Classification: universal": 187 + 110 + 2 mixed = 299.
        # Re-measured 2026-10-27 (§11.4.290 optimistic done + parallel background
        # verification added, "Classification: universal (§11.4.17)"): universal
        # 187 -> 188 = +1. 188 + 110 + 2 mixed = 300 = total index entries.
        # Re-measured 2026-10-28 (§11.4.291 capacity-aware decision-model placement
        # added, "Classification: universal (§11.4.17)"): universal 188 -> 189 = +1.
        # 189 + 110 + 2 mixed = 301 = total index entries.
        # Re-measured 2026-11-03 (§11.4.292 reproduce first added, "Classification:
        # universal (§11.4.17)"): universal 189 -> 190 = +1. 190 + 110 + 2 mixed = 302.
        # Re-measured 2026-11-03 (§11.4.293 scope discipline + image no-worse proof added,
        # "Classification: universal (§11.4.17)"): universal 190 -> 191 = +1. 191 + 110 + 2 mixed = 303.
        # Re-measured 2026-11-03 (§11.4.294 reproduction + investigation states as item fields added,
        # "Classification: universal (§11.4.17)"): universal 191 -> 192 = +1. 192 + 110 + 2 mixed = 304.
        # Re-measured 2026-11-03 (§11.4.295 substitute app, same verdict added,
        # "Classification: universal (§11.4.17)"): universal 192 -> 193 = +1. 193 + 110 + 2 mixed = 305.
        # Re-measured 2026-11-05 (§11.4.296 GitHub Issues as a source of workable items added,
        # "Classification: universal (§11.4.17)"): universal 193 -> 194 = +1. 194 + 110 + 2 mixed = 306.
        # Re-measured 2026-11-07 (§11.4.297 pull-request delivery added,
        # "Classification: universal (§11.4.17)"): universal 194 -> 195 = +1. 195 + 110 + 2 mixed = 307.
        # Re-measured 2026-11-07 (§11.4.298 release gate per product added,
        # "Classification: universal (§11.4.17)"): universal 195 -> 196 = +1. 196 + 110 + 2 mixed = 308.
        # Re-measured 2026-11-12: unstated 110 -> 111 = +1 for the §11.4.184(J) EXTENSION
        # paragraph (no Classification line; universal stays 196).
        # Re-measured 2026-11-24 (§11.4.299 merged-is-not-delivered-until-pushed added,
        # "Classification: universal (§11.4.17)"): universal 196 -> 197 = +1.
        # Re-measured 2026-11-24 (§11.4.300 workable-items issue mirror added, "Classification: universal (§11.4.17)"): universal 197 -> 198 = +1.
        # Re-measured 2026-12-04 (§12.9 storage floor and scratch budget added to chapter 12,
        # "Classification: universal (§11.4.17)"): universal 198 -> 199 = +1. This one went unrecorded when it
        # landed, which is why the full-suite retest failed here — the stale number was the only thing that
        # noticed. Re-measured against helixconstitution-v73.8 by regenerating both indexes and diffing the
        # classification sets: the ONLY difference is {'12.9'}, so no 'unstated' anchor leaked into universal.
        # Re-measured 2026-12-01 (§11.4.302 every spotted issue is fixed added, "Classification: universal (§11.4.17)"): universal 199 -> 200 = +1 (main had already reached 199 via §12.9).
        # Re-measured 2026-11-30 (§11.4.303 sensitive data only in a private nested submodule added,
        # "Classification: universal (§11.4.17)"): universal 200 -> 201 = +1.
        # Re-measured 2026-12-23 (full-suite retest of main 2fca6975): §11.4.301 (cost-tier default-deny),
        # §11.4.304 (Pi spinner / mandatory extension set) and §11.4.305 (upstream fork-fix-contribute-return)
        # each carry "Classification: universal (§11.4.17)" and landed without this count being updated:
        # universal 201 -> 204 = +3 (unstated unchanged).
        assert len(universal) == 204, (
            f"expected exactly 204 anchors whose source TEXT genuinely states "
            f"'universal' (independently re-measured), got {len(universal)} — "
            f"if this grew, check whether 'unstated' anchors are leaking back in"
        )
        assert len(unstated) == 111, (
            f"expected exactly 111 anchors with no Classification line at all "
            f"(independently re-measured against the real corpus), got {len(unstated)}"
        )

# oracle: SPECIFIED (hand-stated schema requirement)
def test_project_specific_classification_is_detected_via_synthetic_fixture():
    # Correction (`/speckit-superspec-execute` proactive-audit finding D3,
    # 2026-09-25): the REAL constitution/Constitution.md corpus, verified
    # live, contains ZERO anchors ever classified `project-specific` (173
    # universal + 2 mixed = 175 Classification-shaped lines, 0 with a
    # `project-specific` value — confirmed via `grep -icE
    # 'Classification:\s*project-specific' Constitution.md` returning `0`,
    # AND via a full sweep of T017's own extraction regex tallying every
    # Classification value in the document). This is BY DESIGN of the
    # project's own §11.4.35 doctrine (project-specific rules live outside
    # the constitution submodule, only in a consuming project's own
    # governance files) — so `test_project_specific_count_matches_an_
    # independently_derived_manual_count` below, which cross-checks the
    # generator's count against an independent grep on the REAL corpus,
    # always compares `0 == 0` and can NEVER fail even if the
    # `project-specific`-detection code path were completely broken or
    # absent — there is no real positive data point to exercise it. This
    # test closes that gap with a SYNTHETIC fixture carrying a genuine
    # `project-specific`-classified anchor, so the extraction logic for
    # that specific value is actually exercised and can actually fail.
    with tempfile.TemporaryDirectory() as tmp:
        synthetic_src = os.path.join(tmp, "synthetic.md")
        # Ids corrected 2026-09-26 (controller-found T017 plan defect, pre-
        # existing and independent of the T010/T011 I-2 exit-code fix): the
        # plan's OWN literal fixture used ids "§99.1.1"/"§99.1.2", which fall
        # OUTSIDE every real-corpus id family (`assign_group` only classifies
        # the "11.4.*" numeric family plus a small fixed EXPLICIT_ID_GROUPS
        # set) -- so build_records's own assign_group call rejected them as
        # UnclassifiedAnchorError (exit 6) BEFORE the classification-metadata
        # extraction this test exists to exercise was ever reached, making
        # generate() fail with a CalledProcessError rather than the intended
        # test scenario. Confirmed this was NOT an artefact of the I-2 fix:
        # assign_group("99.1.1") raises UnclassifiedAnchorError unconditionally
        # (verified directly via a real assign_group() call), so this fixture
        # would have failed identically before that fix too (exit 5 vs 6,
        # same CalledProcessError either way, `check=True` raises on ANY
        # non-zero code). Replaced with "11.4.206" (falls in the real
        # git-and-data-safety numeric range) and "12.7" (a real
        # EXPLICIT_ID_GROUPS key) -- both independently confirmed, via a
        # direct extract_anchors() scan of the real corpus AND a separate
        # anchored grep for the exact heading form, to have NO existing
        # heading-form definition anywhere in Constitution.md (they appear
        # only as CITATIONS in other anchors' prose), so this fixture cannot
        # collide with or corrupt any real anchor's data.
        with open(synthetic_src, "w") as f:
            f.write(
                "### §11.4.206 — A synthetic project-specific anchor for oracle testing\n\n"
                "**Classification:** project-specific (§11.4.17) — this anchor exists only "
                "in this synthetic fixture to prove the extraction path for the "
                "`project-specific` value is genuinely exercised, since the real corpus "
                "has none.\n\n"
                "### §12.7 — A synthetic universal anchor, for contrast\n\n"
                "Classification: universal\n\n"
            )
        groups_dir = os.path.join(tmp, "groups")
        index_out = os.path.join(tmp, "index.yaml")
        subprocess.run(["python3", GEN, "generate", "--source", synthetic_src,
                         "--groups-dir", groups_dir, "--index-out", index_out], check=True)
        with open(index_out) as f:
            idx = yaml.safe_load(f)
        generator_count = sum(1 for a in idx["anchors"] if a["classification"] == "project-specific")

        # Pattern fixed 2026-09-26 (found running this test for real, the
        # FIRST place this exact grep pattern ever met a genuine positive
        # case): the plan's original r"Classification:\s*project-specific"
        # cannot match the synthetic fixture's own bold-markdown form
        # ("**Classification:** project-specific") because `\s*` only
        # skips WHITESPACE, never the literal "**" closing-bold asterisks
        # sitting between the colon and the value -- confirmed directly
        # (old pattern: 0 matches; new pattern: 1 match on the identical
        # text). "\**" added to tolerate zero-or-more literal asterisks,
        # mirroring anchor_lib.py's own _CLASSIFICATION_LINE_RE bold-marker
        # tolerance (`\*{0,2}`) -- the two extraction paths must agree on
        # what a real bold-form Classification line even looks like, or
        # this "independent oracle" isn't independently checking the same
        # thing. Re-confirmed this introduces no false positive against the
        # real corpus (still an exact 0 match, per this same anchor's other
        # test below).
        grep_count = int(subprocess.run(
            ["grep", "-icE", r"Classification:\**\s*project-specific", synthetic_src],
            capture_output=True, check=False, text=True,
        ).stdout.strip() or "0")

        assert generator_count == 1, f"expected exactly 1 project-specific anchor in the synthetic fixture, got {generator_count}"
        assert grep_count == 1, f"independent grep expected exactly 1 match in the synthetic fixture, got {grep_count}"
        assert generator_count == grep_count
        print(f"synthetic project-specific oracle PASS: {generator_count} == {grep_count} == 1")


# oracle: DERIVED (independent grep count of the corpus is the oracle)
def test_project_specific_count_matches_an_independently_derived_manual_count():
    # FR-002's Checked-by clause (`/speckit-analyze` remediation, finding C2):
    # "a scripted query against it returns a result set matching a manual
    # count from the source Markdown." T016's other two tests only check the
    # YAML's INTERNAL self-consistency (the same generator that WROTE the
    # classification field grading its own output) — that is not an
    # independent oracle per Principle IV ("the same actor MUST NOT both
    # pick the test inputs and write the fix"). This test cross-checks
    # against a count derived by a DIFFERENT tool/path (raw shell `grep -c`
    # on the source Markdown, never anchor_lib's own regex) so the two
    # counts genuinely disagree if the generator's classification logic is
    # wrong, rather than merely echoing it. NOTE (finding D3): against the
    # REAL corpus this always compares 0 == 0 (see the synthetic-fixture
    # test above, which is what actually exercises the detection logic
    # with a positive case) — this test remains valuable as confirmation
    # that BOTH extraction paths agree the real corpus has genuinely zero,
    # not as the sole oracle for the `project-specific` value.
    with tempfile.TemporaryDirectory() as tmp:
        groups_dir = os.path.join(tmp, "groups")
        index_out = os.path.join(tmp, "index.yaml")
        subprocess.run(["python3", GEN, "generate", "--source", SRC,
                         "--groups-dir", groups_dir, "--index-out", index_out], check=True)
        with open(index_out) as f:
            idx = yaml.safe_load(f)
        generator_count = sum(1 for a in idx["anchors"] if a["classification"] == "project-specific")

        # Independent oracle: raw grep, no anchor_lib import, no shared code
        # path with the generator's own classification extraction. Same
        # bold-marker-tolerant pattern as the synthetic-fixture test above
        # (2026-09-26 fix) for consistency; re-confirmed this still returns
        # exactly 0 against the real corpus (no false positive introduced).
        grep_count = int(subprocess.run(
            ["grep", "-icE", r"Classification:\**\s*project-specific", SRC],
            capture_output=True, check=False, text=True,
        ).stdout.strip() or "0")
        assert generator_count == grep_count, (
            f"generator reports {generator_count} project-specific anchors, "
            f"but an independent grep of the source counts {grep_count} — "
            f"one of the two extraction paths is wrong"
        )
        print(f"independent cross-check PASS: {generator_count} == {grep_count}")

# oracle: SPECIFIED (hand-stated schema requirement)
def test_location_never_carries_a_fragment_that_does_not_resolve_anywhere():
    # Final whole-branch review finding I-5, 2026-09-26, IMPORTANT: the
    # old `location` scheme (`constitution/groups/{group}.md#{id-with-
    # dashes}`) does not match any real renderer's actual heading-id slug
    # — measured: the real committed .html sibling this project's own
    # export pipeline (pandoc) produces for §11.4.209 carries
    # `id="114209--code-review-must-run-..."`, never `id="11-4-209"`, and
    # a bare uninvoked `pandoc -t html` on the same heading in isolation
    # produces yet a THIRD, still-different slug. Shipping a fragment
    # proven wrong is worse than shipping none, so `location` now points
    # ONLY at the group file — this test proves no `#` ever appears.
    with tempfile.TemporaryDirectory() as tmp:
        groups_dir = os.path.join(tmp, "groups")
        index_out = os.path.join(tmp, "index.yaml")
        subprocess.run(["python3", GEN, "generate", "--source", SRC,
                         "--groups-dir", groups_dir, "--index-out", index_out], check=True)
        with open(index_out) as f:
            idx = yaml.safe_load(f)
        with_fragment = [a["id"] for a in idx["anchors"] if "#" in a["location"]]
        assert not with_fragment, (
            f"location carries an unresolvable fragment for: {with_fragment[:5]} "
            f"(and {len(with_fragment) - 5} more)" if with_fragment else ""
        )
        # The location MUST still be a genuinely resolvable file path.
        sample = idx["anchors"][0]
        assert os.path.exists(os.path.join(tmp, sample["location"].replace("constitution/groups/", "groups/"))), (
            f"location {sample['location']!r} does not resolve to a real file"
        )


if __name__ == "__main__":
    test_every_anchor_has_classification_and_explicit_gate_key()
    test_filter_by_classification_matches_plain_yaml_list_comprehension()
    test_project_specific_classification_is_detected_via_synthetic_fixture()
    test_project_specific_count_matches_an_independently_derived_manual_count()
    test_location_never_carries_a_fragment_that_does_not_resolve_anywhere()
    print("PASS")
