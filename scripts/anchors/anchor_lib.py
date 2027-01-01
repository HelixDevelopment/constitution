"""Shared anchor extraction + group-classification library.
Consumed by constitution_generate.py, constitution_link_check.py and
constitution_wiring_audit.py — the SINGLE parser for this feature
(research.md R2.4: extends, never duplicates, the existing
constitution/scripts/mechanical/anchor_census.sh opener forms).

FR-010 relationship to docs/PROJECT_GOVERNANCE_ANCHORS.md (spec.md FR-010,
resolved 2026-09-25 per /speckit-analyze remediation): ORTHOGONAL, not
extended by this feature. docs/PROJECT_GOVERNANCE_ANCHORS.md is the
project-layer overflow doc for anchors cited compactly from CLAUDE.md/
AGENTS.md at the repository root; this module's constitution/groups/ +
constitution_index.yaml reorganize the constitution SUBMODULE's own
canonical Constitution.md. Applying the same grouped+YAML-index treatment
to docs/PROJECT_GOVERNANCE_ANCHORS.md is a tracked future iteration (filed
below), not silently done, not silently declined.
"""

import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

# SIM905 is suppressed on the line below, not fixed: scripts/validation/git_env_class_census.py accepts HERMETIC only in this exact shape (a list literal or a split body makes it report the file UNSCRUBBED — measured, see scripts/gates/cm_python_lint_ratchet.sh).
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the `.split()` call IS the canonical form scripts/validation/git_env_class_census.py detects (AST: py_top_scrub needs a Call to .split() on a str constant; a list literal silently reads as an ineffective scrub)
    _ge_os.environ.pop(_ge_v, None)
import re  # noqa: E402, RUF100

# The `(?:\.[A-Z]|\([A-Z]+\))?` suffix on every id pattern below recognizes
# a real sub-anchor form — EITHER of two real-corpus punctuation conventions
# for the same underlying concept (a numbered extension of an existing
# anchor id):
#   - `.LETTER` (regression fix, real-corpus crash at Constitution.md:753,
#     heading "### §11.4.10.A — Pre-store credential leak audit") — a
#     trailing single-uppercase-letter suffix on the normal 3-component
#     dotted id.
#   - `(LETTER+)` (fix round 1 on the fourth regression, real-corpus crash
#     at Constitution.md:10279, heading "**§11.4.184(I) — HawkScan (DAST)
#     + OWASP ZAP + gitleaks + Trivy: mandatory local security-tooling
#     extension (operator mandate, 2026-09-18).**") — a parenthesized
#     one-or-more-uppercase-letter suffix, the SAME underlying "numbered
#     extension" concept as `.LETTER`, just a different real-corpus
#     punctuation convention; `[A-Z]+` (not just one letter) is deliberate,
#     accepting the obvious Roman-numeral continuation (`(II)`, `(III)`,
#     ...) the naming convention itself implies, even though only `(I)`
#     exists in the corpus today — a justified generalisation of an
#     established convention actually present in the document, not an
#     unevidenced guess.
# Either way, a sub-anchor id is distinct from and never truncated down to
# its parent id (§11.4.10 and §11.4.10.A are two separate, real anchors;
# likewise §11.4.184 and §11.4.184(I)).
# PER-FORM id-core width (fix round 2, real-corpus silent drop of 13
# genuine 2-component anchors, e.g. §9.2, §12.6, §12.10, §11.4, §7.1 —
# Constitution.md:400, :10097, :10127, :454, :282): the `### §` form's
# id-core is widened from EXACTLY 3 dot-separated numeric components
# (`\d+\.\d+\.\d+`) to a MANDATORY 2 with an OPTIONAL 3rd
# (`\d+\.\d+(?:\.\d+)?`) — every one of the 13 real 2-component ids uses
# `### §`-form exclusively, zero exceptions. The bold (`**§`) and bullet
# (`- §`) forms deliberately KEEP their existing 3-component-minimum
# id-core, UNCHANGED — widening those too would create a phantom anchor
# from Constitution.md:7305's `- §1.1 (paired mutation): ...`, a bullet
# citing the general mutation-testing convention (~280 body-text citations
# throughout the document). CORRECTION (2026-10-08): the earlier version of
# this comment claimed "1.1" has ZERO heading-form definition anywhere —
# that was FALSE. It IS defined, by a BARE numbered heading with no `§`
# sign (`### 1.1 False-positive immunity is an invariant`, Constitution.md
# :147; likewise `### 2.1 Multi-upstream push is the norm`, :185), a form
# this parser did not recognise, so both anchors were silently missing from
# constitution_index.yaml. They are now recognised by the fourth, bare-form
# branch below (see _BARE_FORM_NOTE). The 3-component minimum on the
# bold/bullet forms is still correct and still kept: those forms only ever
# CITE `§1.1`, they never define it. `_ATTEMPTED_OPENER_RE` (the loose gate) and `_STRICT_OPENER_RE`
# (the strict parser) must stay in agreement about what each form is
# allowed to match, so both are restructured the SAME way: from one
# id-core pattern shared across all three prefix forms into a per-form
# alternation, each form's id-core matching exactly what that form's
# `_STRICT_OPENER_RE` branch now requires.
# _BARE_FORM_NOTE (2026-10-08, real-corpus silent drop of §1.1 and §2.1):
# the bare numbered-heading form `### N.M Title` — exactly `###` at column
# 0, a space, EXACTLY two dot-separated numeric components, a space, then a
# title. Deliberately narrow, so lookalikes never open an anchor:
#   - body text / list items ("7.1 audio ...", "- 1.1 item", "1. 1.1 step")
#     are not `###` headings at column 0;
#   - `####`/`##` numbered headings are other levels (only `### N.M` is the
#     document's own sub-section numbering convention);
#   - 3+-component or v-prefixed versions ("### 1.2.3 Release",
#     "### v1.2 Release") never match: the id core is followed by a
#     negative lookahead `(?![\d.])` in the loose gate.
# The loose gate below treats `### N.M` + any non-digit/non-dot character
# (or end of line) as an ATTEMPTED bare opener, so a malformed one
# ("### 1.1", "### 1.1:Title", trailing-space-only) fails loud via
# MalformedHeadingError instead of being silently skipped — the same
# honesty contract the other three forms already have. No parent-section
# check is applied on purpose: regrouped documents (constitution/groups/*.md,
# governance_subset) carry the anchor without its original `## N.` parent,
# and a parent check would silently drop it there.
_ATTEMPTED_OPENER_RE = re.compile(
    r"^(?:"
    r"### §\d+\.\d+(?:\.\d+)?(?:\.[A-Z]|\([A-Z]+\))?|"
    r"\*\*§\d+\.\d+\.\d+(?:\.[A-Z]|\([A-Z]+\))?|"
    r"- §\d+\.\d+\.\d+(?:\.[A-Z]|\([A-Z]+\))?|"
    r"### \d+\.\d+(?![\d.])"
    r")"
)
_STRICT_OPENER_RE = re.compile(
    r"^(?:"
    r"### §(?P<id1>\d+\.\d+(?:\.\d+)?(?:\.[A-Z]|\([A-Z]+\))?) (?P<title1>.+)$|"
    # Bold-form branch (regression fix #4, real-corpus silent drop of 26
    # real anchors, e.g. the real §11.4.170 and §11.4.202): unlike the
    # ### and - branches above/below, this branch has NO trailing `$` —
    # a genuine bold-form anchor's own body routinely starts on the SAME
    # physical line as its closing `**` (e.g. "**§11.4.170 — Title
    # (details).** Body text starts here immediately..."), which has the
    # IDENTICAL surface shape ("bold title, then more text on the same
    # line") as a false-positive inline citation to a DIFFERENT anchor
    # embedded in body prose. The whole-line-bold heuristic this fix
    # replaces could not tell these two cases apart. The real
    # discriminator is not "does the line end right after the closing
    # **" but "is this id ALREADY defined via a ### §-form heading
    # elsewhere in the document" (canonical_ids, checked in the main scan
    # loop below) — so this branch matches and captures id2/title2 up to
    # the FIRST closing ** regardless of what, if anything, follows it on
    # the same line; canonical_ids is what decides whether the match is a
    # genuine opener or an inline self-citation.
    r"\*\*§(?P<id2>\d+\.\d+\.\d+(?:\.[A-Z]|\([A-Z]+\))?) (?P<title2>.+?)\*\*|"
    r"- §(?P<id3>\d+\.\d+\.\d+(?:\.[A-Z]|\([A-Z]+\))?) (?P<title3>.+)$|"
    # Bare numbered-heading branch — see _BARE_FORM_NOTE above.
    r"### (?P<id4>\d+\.\d+) (?P<title4>\S.*)$"
    r")"
)


class MalformedHeadingError(ValueError):
    """Raised when a line looks like an anchor opener (starts with one of the
    four known prefixes followed by a dotted id) but fails strict parsing —
    per contracts/generator-cli.md G-004, this MUST fail loud, never be
    silently skipped as ordinary prose."""


def extract_anchors(
    source_text: str, known_ids: "set[str] | None" = None
) -> list[dict]:
    lines = source_text.splitlines()
    anchors: list[dict] = []
    current: dict | None = None

    # First pass (regression fix, real-corpus over-count 344->243): collect
    # the SET of ids that have at least one canonical `### §`-form occurrence
    # anywhere in the document, BEFORE the main scan begins. constitution/
    # Constitution.md legitimately re-cites an anchor's own id via the
    # `- §`/`**§` forms elsewhere (a short summary/index pointer TO an anchor
    # fully defined elsewhere via `###`, never a redefinition) — including,
    # verified against the real corpus, 2 of 40 such ids (§11.4.55,
    # §11.4.57) where the bullet-form citation appears BEFORE the real `###`
    # definition later in the file. Scanning the whole document up front
    # (rather than "first occurrence wins" during the single scan) is what
    # lets the fix recognize that early citation correctly: the `###` form
    # is always canonical regardless of document order. This same
    # canonical_ids set (regression fix #4) is now ALSO the discriminator
    # for `**§` matches, replacing the earlier whole-line-bold heuristic:
    # a `**§` match whose id is NOT in canonical_ids is a genuine opener
    # (the id has no ###-form definition anywhere else), regardless of
    # whether its own body starts on the same physical line.
    # `known_ids` (T010/T011 fix, real-corpus regrouping defect): a
    # per-group document (constitution/groups/<group>.md) legitimately
    # contains a bullet/bold-form citation to an anchor id whose OWN
    # `### §`-form definition lives in a DIFFERENT group's file — e.g.
    # §11.4.48's real body (Constitution.md) cites "- §11.4.3" as part of
    # an ordinary "**Composition.**" cross-reference list, but §11.4.3's
    # own heading is classified into a different group entirely. When this
    # function is called on the FULL, ORIGINAL Constitution.md, that
    # citation is harmless (§11.4.3's own `###` heading is present in the
    # SAME text, so the canonical_ids pre-scan below already protects it).
    # But when a caller re-parses a SMALLER, REGROUPED document derived
    # from the original (T010's own byte-identity acceptance test does
    # exactly this), §11.4.3's heading is no longer present in THAT text,
    # so the pre-scan cannot see it, and the bullet citation is misread as
    # a fresh anchor opener — confirmed live: this silently truncated
    # §11.4.48's real body (and 13 further real anchors' bodies) mid-way
    # through their own "Composition."-style cross-reference lists, first
    # caught when T010's test was widened, beyond its own literal 10-id
    # sample, to check all 283 real anchors. `known_ids`, when the caller
    # supplies it, is unioned into canonical_ids below — treating every id
    # in that set as already-canonically-defined regardless of whether
    # ITS OWN heading appears in `source_text` — so a caller re-parsing a
    # regrouped/partial document can pass in the FULL id set (e.g. the
    # keys of a prior extract_anchors() call over the original,
    # complete document) to correctly disambiguate every genuine
    # cross-reference. Defaulting to `None` (union with an empty set)
    # preserves this function's EXACT prior behavior for every existing
    # caller that omits it — no existing test's parse of the full,
    # original Constitution.md is affected.
    canonical_ids: set[str] = set(known_ids) if known_ids else set()
    for line in lines:
        m = _STRICT_OPENER_RE.match(line)
        if m and m.group("id1") is not None:
            canonical_ids.add(m.group("id1"))
        elif m and m.group("id4") is not None:
            # A bare `### N.M` heading is a canonical heading-form
            # definition exactly like `### §N.M` (2026-10-08).
            canonical_ids.add(m.group("id4"))

    # Second, DYNAMIC id-tracking set (fix round 1, Finding B — real-corpus
    # content-misattribution defect: §11.4.214, a genuine ###-form anchor at
    # Constitution.md:10654, was losing its own clauses (1)-(6) + Honest
    # boundary + Classification line to a spurious second "11.4.202" record,
    # because a bold-form self-citation to §11.4.202 — embedded 10 lines
    # into §11.4.214's OWN body at Constitution.md:10664 — was misread as a
    # new opener. canonical_ids alone cannot protect this: §11.4.202's real
    # definition is bold-form-ONLY (it has no ### §-form heading anywhere),
    # so it is never added to canonical_ids by the pre-scan above. opened_ids
    # closes that gap: it starts empty and is populated, DURING the main
    # scan below, with the id of every anchor actually opened so far (by ANY
    # of the three forms) — so a later bold/bullet-form self-citation to an
    # id this SAME scan has already opened (regardless of which form opened
    # it) is correctly recognized as ordinary body text, not a new anchor.
    # canonical_ids and opened_ids are complementary, not redundant:
    # canonical_ids protects a ###-form id's citations regardless of
    # document order (including cited-BEFORE-defined, per the third
    # regression fix's real §11.4.55/§11.4.57 case, since it is built from a
    # full-document pre-scan before the main loop even starts); opened_ids
    # additionally protects a bold/bullet-form-ONLY id's citations, but only
    # for those appearing AFTER that id's own opening (it is populated
    # during the single forward scan, so it structurally cannot "see
    # ahead").
    opened_ids: set[str] = set()

    def _close(end_line: int) -> None:
        # Narrowing guard, not a new failure mode (CON-707, disclosed micro-fix):
        # `current` is `dict | None` (declared line 137) because it starts closed,
        # and the type checker cannot see that this closure is only ever called
        # with an anchor open. The invariant is already true for every input the
        # scan accepted before this line existed — without it the same state raised
        # `TypeError: 'NoneType' object does not support item assignment` one line
        # later — so behaviour is unchanged; the assert only states it. Proven
        # unchanged by regenerating: `constitution_generate.py check` -> "no drift"
        # and `generate_split.py --check` -> "reproducible" over all 313 anchors.
        assert current is not None
        current["end_line"] = end_line
        current["body"] = "\n".join(lines[current["start_line"] - 1 : end_line])
        anchors.append(current)

    for lineno, line in enumerate(lines, start=1):
        if _ATTEMPTED_OPENER_RE.match(line):
            m = _STRICT_OPENER_RE.match(line)
            if not m:
                raise MalformedHeadingError(
                    f"line {lineno}: looks like an anchor opener but does not "
                    f"strictly parse: {line!r}"
                )
            anchor_id = (
                m.group("id1") or m.group("id2") or m.group("id3") or m.group("id4")
            )
            is_heading_form = m.group("id1") is not None or m.group("id4") is not None
            if not is_heading_form and anchor_id in (canonical_ids | opened_ids):
                # A `**§`/`- §` self-citation to an id that is ALSO defined
                # via `### §` elsewhere in the document (canonical_ids), OR
                # that this SAME scan has already opened earlier via ANY
                # form (opened_ids, fix round 1 Finding B), is ordinary body
                # text, not a new anchor opener — do not close the
                # currently-open anchor, do not open a new one. Every `### §`
                # or bare `### N.M` match (id1/id4 is not None) is exempt
                # from this check and
                # continues to open a new anchor unconditionally, including
                # when it duplicates an already-seen id — that is a genuine
                # error condition build_records (not this function) is
                # responsible for catching.
                continue
            title = (
                m.group("title1")
                or m.group("title2")
                or m.group("title3")
                or m.group("title4")
            ).strip()
            if current is not None:
                _close(lineno - 1)
            current = {"id": anchor_id, "title": title, "start_line": lineno}
            opened_ids.add(anchor_id)
    if current is not None:
        _close(len(lines))
    return anchors


# --- appended to constitution/scripts/anchors/anchor_lib.py ---
# Taxonomy source: research pass preserved at
# .superpowers/sdd/tasks-003-reorganize-constitution-yaml/
# foundational-phase-taxonomy-completion.md ("Complete, ready-to-paste
# updated Python structures" section) — pasted verbatim, including its own
# explanatory header comment below. That pass ran the real extract_anchors()
# + a faithful re-implementation of this same assign_group() against the
# live corpus as it stood at that time (243 anchors) and self-verified 0
# unclassified / 0 collisions / 0 gaps. T006/T007 (this task) additionally
# verified it against the CURRENT corpus (283 anchors, after a fourth
# regression fix taught extract_anchors to recognize 26 more same-line-bold
# real anchors) and widened/added entries as needed — see this task's
# report for the itemized list and rationale.

# Ranges are inclusive on the anchor's numeric TAIL within the "11.4" family
# (e.g. id "11.4.209" -> tail 209). Anchors outside that family (bare "9",
# "9.2", "12", "12.6".."12.12") are matched by EXPLICIT_ID_GROUPS below.
# Twelve groups total — satisfies FR-001's "small number of thematic /
# principle-bound documents" clarification (never one-file-per-anchor,
# never a monolith).
ID_RANGE_GROUPS = [
    (
        "anti-bluff-and-evidence",
        [
            (1, 7),
            (13, 13),
            (38, 38),
            (68, 69),  # 68 added, was (69,69) # WIDENED
            (83, 83),
            (105, 105),
            (107, 108),
            (110, 110),
            (123, 123),
            (139, 139),
            (146, 146),
            (158, 160),
            (163, 163),
            (193, 193),  # 193 added — T006/T007 283-corpus widening (see report)
            (201, 201),
            (226, 226),
            (262, 262),
            (268, 271),
            (277, 277),
            (289, 289),
        ],
    ),  # 289 added 2026-10-26 — no stubs or mocks as evidence, live testing only; 277 added 2026-10-13 — §11.4.277 llmctl model validation gate
    (
        "code-review-and-quality",
        [
            (124, 125),  # 124 added, was (125,125) # WIDENED
            (134, 134),
            (142, 142),
            (145, 145),
            (165, 165),
            (194, 194),
            (209, 209),
            (240, 241),  # 240 added, was (241,241) # WIDENED
            (251, 251),
            (276, 276),
        ],
    ),  # 276 added 2026-10-08 — §11.4.276 review-round budget (composes §11.4.134/.209); was unmapped, so `generate` exited 6
    (
        "testing-and-tdd",
        [
            (14, 14),
            (25, 25),
            (27, 27),
            (39, 39),
            (43, 43),
            (48, 51),
            (67, 67),
            (81, 81),
            (85, 85),
            (98, 98),
            (114, 114),
            (115, 115),
            (116, 118),
            (120, 120),
            (135, 135),
            (136, 138),
            (143, 143),
            (169, 169),
            (
                189,
                189,
            ),  # 189 added — fix round 2, was wrongly reachable via multi-track's range (see report)
            (199, 199),
            (224, 224),
            (238, 239),
            (242, 250),
            (
                278,
                278,
            ),  # 250 added, was (242,249) # WIDENED; 278 added 2026-10-13 — §11.4.278 HelixQA UI QA with Vision eyes
            (
                292,
                292,
            ),  # 292 added 2026-11-03 — §11.4.292 reproduce first (live reproduction record); sibling of 43/115/199
            (295, 295),
        ],
    ),  # 295 added 2026-11-03 — §11.4.295 substitute app, same verdict (geo-restricted content tests); sibling of 136/143
    (
        "workable-items-and-tracking",
        [
            (15, 16),
            (21, 21),
            (33, 34),
            (54, 55),
            (90, 93),
            (95, 95),
            (104, 104),
            (112, 112),
            (148, 149),
            (171, 171),
            (202, 202),
            (214, 214),
            (
                290,
                290,
            ),  # 290 added 2026-10-27 — §11.4.290 optimistic done + parallel background verification
            (
                294,
                294,
            ),  # 294 added 2026-11-03 — §11.4.294 reproduction + investigation states as item fields; sibling of 34/93/148/290
            (296, 296),
            (302, 302),
            (303, 303),
        ],
    ),  # 302 added 2026-12-01 — §11.4.302 every spotted issue is fixed. 303 added 2026-11-30 — §11.4.303 sensitive data only in a private nested submodule, never left behind; changes reach main through PRs; sibling of 197/202/214/261. 296 note: 296 added 2026-11-05 — §11.4.296 GitHub Issues as a source of workable items; sibling of 93/148/202/294
    (
        "documentation-and-export",
        [
            (12, 12),
            (18, 19),  # 19 added, was (18,18) # WIDENED
            (22, 23),
            (44, 45),  # 45 added, was (44,44) # WIDENED
            (53, 53),
            (56, 57),
            (59, 61),  # 61 added, was (59,60) # WIDENED
            (63, 63),
            (65, 65),
            (73, 73),
            (86, 86),
            (99, 99),
            (106, 106),
            (153, 153),
            (168, 168),
            (
                186,
                186,
            ),  # 186 added — fix round 2, was wrongly reachable via multi-track's range (see report)
            (212, 212),
            (215, 215),
            (257, 259),
        ],
    ),
    # NOTE (fix round 1, real-corpus range-overlap defect): the ORIGINAL
    # (176, 182) tuple here and multi-track-and-parallelism's ORIGINAL
    # (176, 192) tuple below both claimed the same 176-182 span (plus
    # 184/185/188/190/191 individually), so several ids resolved to
    # whichever group happened to sit EARLIER in ID_RANGE_GROUPS's list
    # order regardless of real content (§11.4.176/§11.4.191, genuinely
    # multi-track-themed, were both silently resolving here instead).
    # Narrowed to (179, 181) — the specific tails whose real content
    # (§11.4.179 corruption-isolated own-`.git` streams, §11.4.180
    # stale-lock auto-reap, §11.4.181 branch-naming consistency) is
    # genuinely git-workflow/data-safety, not track-coordination — and the
    # erroneous (191, 191) tuple (§11.4.191 is genuinely
    # multi-track-and-parallelism, see below) is REMOVED rather than left
    # duplicated. See this fix round's report for the full per-id rationale.
    (
        "git-and-data-safety",
        [
            (10, 10),
            (30, 30),
            (36, 37),
            (41, 41),
            (71, 71),
            (84, 84),
            (88, 88),
            (113, 113),
            (121, 121),
            (179, 181),
            (188, 188),
            (195, 195),
            (206, 206),
            (234, 234),
            (252, 253),
            (
                288,
                288,
            ),  # 288 added 2026-10-26 — all work on main, recursively; sibling of 113/188/195
            (297, 297),
            (299, 299),
            (305, 305),
        ],
    ),  # 305 added 2026-12-07 — §11.4.305 upstream fork-fix-contribute-return (fork pin, upstream pull request, return to mainstream); sibling of 288/297/299 (fork lands on main, pull-request delivery, push to every upstream). 299 added 2026-11-24 — §11.4.299 merged is not delivered until fast-forward pushed to every upstream and read back; sibling of 113/288/297. 297 note: 297 added 2026-11-07 — §11.4.297 pull-request delivery (declared mode, author-agent self-review and merge unless a human merge gate, reviewers read back); sibling of 113/181/188/288
    (
        "host-and-resource-safety",
        [
            (24, 24),
            (58, 58),
            (96, 96),
            (111, 111),
            (119, 119),
            (128, 128),
            (144, 144),
            (147, 147),
            (154, 155),
            (174, 174),  # 174 added — T006/T007 283-corpus widening (see report)
            (225, 225),
            (254, 254),
            (263, 263),
            (
                287,
                287,
            ),  # 287 added 2026-10-24 — destructive-path safeguard; sibling of 263 (signal-safety) in this group
            (
                291,
                291,
            ),  # 291 added 2026-10-28 — capacity-aware decision-model placement; sibling of 225 (quota throttling) and §12.6/§12.12
            (301, 301),
            (304, 304),
        ],
    ),  # 301 added 2026-12-05 — §11.4.301 cost-tier default-deny (a pay-as-you-go provider alias defaults to the cheap model tier, an expensive tier needs an explicit opt-in): the MONEY axis of the same consumption-discipline family as 225 (quota telemetry) and 291 (capacity placement), not a memory rule. Measured before adding: no other group's range and no EXPLICIT_ID_GROUPS key claimed this tail, so no collision is introduced. Its add was the single reason `constitution_generate.py` refused with `FATAL: anchor '11.4.301' matches no group rule` (exit 6) and left constitution_index.yaml + progressive/catalog.json stale against Constitution.md — the state CON-707 was filed against.
    # 304 added 2026-12-05 — §11.4.304 Pi's working spinner is a known CPU sink (~12.5 re-renders/s, 33-40% of a core on a large session, observed as the session appearing STUCK) plus the mandatory declared extension set: the same CPU-consumption axis as 225 (quota throttling) / 291 (capacity placement) / 301 (cost tier) in this group. Landing 304 without this entry reproduced the identical `FATAL: anchor '11.4.304' matches no group rule` (exit 6) that 301 caused, leaving constitution_index.yaml stale — measured on merge, not guessed.
    # NOTE (fix round 1): the ORIGINAL (176, 192) single contiguous tuple
    # here silently swallowed several tails that genuinely belong to OTHER
    # groups (177 governance-and-constitution-meta, 179-181/188 git-and-
    # data-safety, 184 governance-and-constitution-meta, 185 project-
    # lifecycle-and-release, 190 design-system-and-ui) purely because this
    # group sits earlier in ID_RANGE_GROUPS's list order than all of those.
    # Narrowed to the tails whose real content is genuinely about
    # multi-track work-division/coordination/identity (176, 178, 182-183,
    # 186-187, 189, 191-192) — see this fix round's report for the full
    # per-id rationale. 183/186/187/189/192 were NOT part of the collision
    # investigation this fix round scoped (no other group's range ever
    # claimed them) and are carried forward unchanged.
    # NOTE (fix round 2, non-colliding-but-wrong defect, a different class
    # from round 1's overlap defect): 186 and 189 were REMOVED from this
    # group's coverage below — the round-1 structural no-overlap test
    # cannot catch this class (only ONE group ever claimed either tail, so
    # there was no overlap to detect); both were found wrong by reading
    # their real content — §11.4.186 (cross-document consistency /
    # export-gate) belongs in documentation-and-export, §11.4.189
    # (most-reopened-cases live-testing scrutiny) belongs in testing-and-tdd
    # — see this fix round's report.
    (
        "multi-track-and-parallelism",
        [
            (103, 103),
            (167, 167),
            (176, 176),
            (178, 178),
            (182, 183),
            (187, 187),
            (191, 192),
            (230, 233),
        ],
    ),
    ("translation-and-localization", [(237, 237), (255, 256)]),
    ("design-system-and-ui", [(162, 162), (170, 170), (190, 190), (216, 223)]),
    (
        "governance-and-constitution-meta",
        [
            (11, 11),
            (17, 17),
            (26, 26),
            (28, 29),
            (31, 31),
            (32, 32),
            (35, 35),
            (74, 74),
            (75, 75),
            (76, 80),
            (100, 100),  # 100 added — T006/T007 283-corpus widening (see report)
            (109, 109),
            (140, 141),
            (156, 157),  # 156 added, was (157,157) # WIDENED
            (161, 161),
            (164, 164),
            (166, 166),
            (173, 173),  # 173 added — T006/T007 283-corpus widening (see report)
            (
                177,
                177,
            ),  # 177 added — fix round 1, was wrongly reachable via multi-track's over-broad (176,192) (see report)
            (184, 184),
            (196, 198),
            (227, 227),
            (228, 228),
            (272, 275),
            (282, 284),
        ],
    ),  # 282-284 added 2026-10-23 — Jev decision-layer: utilization, token-reduction proof, pre-ladder stage
    (
        "project-lifecycle-and-release",
        [
            (8, 9),
            (20, 20),
            (40, 40),
            (42, 42),
            (46, 47),
            (52, 52),
            (66, 66),
            (70, 70),
            (72, 72),
            (82, 82),
            (87, 87),
            (89, 89),
            (94, 94),
            (97, 97),
            (101, 102),
            (122, 122),
            (126, 127),  # 127 added, was (126,126) # WIDENED
            (129, 133),
            (150, 152),
            (172, 172),  # 172 added — T006/T007 283-corpus widening (see report)
            (185, 185),
            (200, 200),
            (207, 207),
            (208, 208),
            (210, 211),
            (213, 213),
            (229, 229),
            (235, 236),
            (260, 261),
            (264, 267),
            (279, 281),
            (
                285,
                286,
            ),  # 279-281, 285-286 added 2026-10-23 — Jev decision-layer: detection, wiring, bootstrap, auto-tuning, dependency submodules
            (
                293,
                293,
            ),  # 293 added 2026-11-03 — §11.4.293 scope discipline + image no-worse proof; sibling of 40/235/236
            (298, 298),
            (300, 300),
        ],
    ),  # 300 added 2026-11-24 — §11.4.300 workable-items issue mirror (default-OFF, DB truth, visibility by owning repo); sibling of 93/106/296. 298 note: 298 added 2026-11-07 — §11.4.298 release gate per product (live run on connected hardware, closed gate state); sibling of 40/236/293
]

EXPLICIT_ID_GROUPS = {
    "9": "git-and-data-safety",
    "9.2": "git-and-data-safety",
    "12": "host-and-resource-safety",
    "12.6": "host-and-resource-safety",
    "12.7": "host-and-resource-safety",
    "12.8": "host-and-resource-safety",
    "12.9": "host-and-resource-safety",
    "12.10": "host-and-resource-safety",
    "12.11": "host-and-resource-safety",
    "12.12": "host-and-resource-safety",
    # --- added — T006/T007 283-corpus widening (see report for rationale) ---
    # Ids outside the "11.4" family entirely, and the "11.4.184(I)" sub-anchor
    # whose parenthesized tail does not convert cleanly to int — none of
    # these can be reached by the range mechanism above, per assign_group's
    # own gating condition (len(parts) >= 3 and parts[0] == "11" and
    # parts[1] == "4"), so EXPLICIT_ID_GROUPS is the only correct mechanism.
    "7.1": "anti-bluff-and-evidence",
    "9.1": "git-and-data-safety",
    "9.3": "git-and-data-safety",
    "9.4": "git-and-data-safety",
    "11.4": "anti-bluff-and-evidence",
    "12.1": "host-and-resource-safety",
    "12.2": "host-and-resource-safety",
    "12.3": "host-and-resource-safety",
    "11.4.184(I)": "governance-and-constitution-meta",
    "11.4.184(J)": "governance-and-constitution-meta",
    # --- added 2026-10-08 — bare `### N.M` heading form (see _BARE_FORM_NOTE) ---
    # §1.1 False-positive immunity (paired-mutation rule, under "## 1. Test
    # coverage is mandatory"); §2.1 Multi-upstream push (under "## 2. Commit
    # and push mechanics").
    "1.1": "testing-and-tdd",
    "2.1": "git-and-data-safety",
    # --- added 2026-12-25 (context-efficiency WP1) — top-level section anchors the
    # progressive split carries (§8, §10, §11 are `## §N.` sections with their own rule
    # text) but the constitution_index.yaml generator never listed. The L1 layer builder
    # needs a group for every anchor the split emits and fails when one has none.
    "8": "testing-and-tdd",
    "10": "governance-and-constitution-meta",
    "11": "anti-bluff-and-evidence",
    # --- added 2026-12-25 (context-efficiency WP1 round 2, review F1) — the numbered canon
    # sections '## 1.' to '## 7.' and the three appendices. Each is a section of canon with MUST
    # text and now has its own rule file, so each needs a group.
    "1": "testing-and-tdd",
    "2": "git-and-data-safety",
    "3": "git-and-data-safety",
    "4": "project-lifecycle-and-release",
    "5": "documentation-and-export",
    "6": "documentation-and-export",
    "7": "anti-bluff-and-evidence",
    "Appendix.A": "testing-and-tdd",
    "Appendix.B": "governance-and-constitution-meta",
    "Appendix.C": "git-and-data-safety",
}


class UnclassifiedAnchorError(ValueError):
    """Raised when an anchor id matches no range and no explicit mapping —
    per contracts/generator-cli.md, this is a FATAL generation error, never
    a silently-dropped anchor (FR-005 zero-content-loss)."""


def assign_group(anchor_id: str) -> str:
    if anchor_id in EXPLICIT_ID_GROUPS:
        return EXPLICIT_ID_GROUPS[anchor_id]
    parts = anchor_id.split(".")
    if len(parts) >= 3 and parts[0] == "11" and parts[1] == "4":
        try:
            tail = int(parts[2])
        except ValueError:
            raise UnclassifiedAnchorError(anchor_id) from None
        for group_name, ranges in ID_RANGE_GROUPS:
            for lo, hi in ranges:
                if lo <= tail <= hi:
                    return group_name
    raise UnclassifiedAnchorError(anchor_id)


# --- T017 [US2]: queryable metadata fields — classification / gate / refs ---
import re as _re  # noqa: E402, RUF100

# Corrected 2026-09-25 (census-validation finding, verified live against the
# real constitution/Constitution.md corpus — the original regexes below,
# executed for real, failed on 51% and 98.8% of real anchors respectively;
# see data-model.md's Anchor entity table for the full evidence trail).
#
# Real Classification lines take TWO forms in the corpus: a plain
# `Classification: universal` line (69 occurrences), and a bold-markdown
# `**Classification:** ...` line (85 occurrences) where the enum VALUE does
# not always immediately follow the label — e.g. the two real `mixed`
# anchors read "**Classification:** §11.4.17-classified **mixed** — the
# discipline ... is universal ... The implementation ... is
# project-specific" (Constitution.md:1511, :1612). A regex anchored
# immediately after "Classification:" can never match this. Instead:
# locate the Classification LINE (bold-marker-tolerant), then find the
# FIRST occurrence of any of the three enum words within that line's
# remaining text — which correctly resolves to "mixed" for both real
# mixed-classified anchors, since "mixed" appears before "universal"/
# "project-specific" in their explanatory sentences.
_CLASSIFICATION_LINE_RE = _re.compile(
    r"^\*{0,2}Classification:\*{0,2}(.*)$", _re.IGNORECASE | _re.MULTILINE
)
_CLASSIFICATION_VALUE_RE = _re.compile(
    r"\b(universal|project-specific|mixed)\b", _re.IGNORECASE
)
_PROPAGATION_GATE_RE = _re.compile(r"propagation gate `([A-Z0-9\-]+)`", _re.IGNORECASE)
_CROSS_REF_RE = _re.compile(r"§(\d+(?:\.\d+)+)")


def derive_metadata(body: str) -> dict:
    """Best-effort extraction of the four optional Anchor fields from an
    anchor's free-text body. A field this project's own prose does not state
    resolves to None/[]/"unstated" (the honest, documented default) —
    NEVER guessed (§11.4.6) — never fabricated.

    `classification` fixed 2026-09-26 (final whole-branch review finding
    I-4, IMPORTANT): this used to default to the SPECIFIC enum value
    "universal" whenever no Classification line was found at all — measured
    against the real corpus, 108/283 anchors have no Classification line,
    yet the generated index claimed "universal" for every one of them
    (281/283 total, vs only 173 anchors whose source text actually states
    it). Defaulting an UNSTATED field to any one specific enum value is
    itself the exact kind of guess §11.4.6 forbids — this project's own
    §11.4.17 "when uncertain, default to project-specific" guidance is a
    HUMAN-AUTHORING heuristic for someone deciding how to classify a NEW
    rule they are writing, not license for a PARSER to silently assert a
    classification the existing source text never states. "unstated" is a
    fourth, genuinely distinct enum value (never confusable with a real
    "universal"/"project-specific"/"mixed" answer), so a naive consumer
    query like `classification == "universal"` now correctly excludes
    every anchor whose source is silent on the question, instead of
    silently including 108 anchors it should not."""
    line_m = _CLASSIFICATION_LINE_RE.search(body)
    classification = "unstated"
    if line_m:
        value_m = _CLASSIFICATION_VALUE_RE.search(line_m.group(1))
        if value_m:
            classification = value_m.group(1).lower()
    gate_m = _PROPAGATION_GATE_RE.search(body)
    refs = sorted(set(_CROSS_REF_RE.findall(body)))
    return {
        "classification": classification,
        "propagation_gate": gate_m.group(1) if gate_m else None,
        "cross_references": refs,
        # NOT derivable from prose (census-validation finding: the corpus contains
        # zero occurrences of any "binds a SpecKit Principle" table/convention) —
        # populated by the reorganization's own manual review pass instead.
        "binds_principle": [],
    }
