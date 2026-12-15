# `release_all.sh --record-retest-evidence` — owed items not yet filed (UNFILED - owed), 2026-12-15

**Revision:** 1
**Last modified:** 2026-12-15T13:30:00Z
**Status:** UNFILED - owed. Each row below is owed work with NO row in `docs/workable_items.db`. They are
not filed with an id because ids are minted only through the collision-free allocator (see
[`v74_wrapup_unfiled_items_2026-12-09.md`](v74_wrapup_unfiled_items_2026-12-09.md) for why hand-minted ids
are refused, §11.4.54, §11.4.214). File each one through the allocator once it lands on `main`, then delete
its row here in the same change.

Source: the independent review of `task/retest-evidence-head-length`, round 4 (report `review_s1_r4.md`,
held outside the repository; finding F6: "source (pre-existing, out of scope), minor"), plus one item spotted while writing this file (§11.4.302(B)). Both F6 defects sit on lines that
commit `9b10dba4a` (2026-12-04) introduced; the CON-2022 branch does not touch them (`git diff bdc162a4
d3d548ed -- scripts/release/release_all.sh` changes neither line). Line numbers are those of the merged
branch tree.

Tracker check, 2026-12-15 (`sqlite3 -readonly docs/workable_items.db`): no row whose `title`,
`description` or `body_md` mentions `record-retest-evidence` names either defect (the one match, CON-642,
is about missing retest evidence); the same query on `release_all` returns 3 rows, so the instrument can
see this text (§11.4.273), and a fabricated needle returns 0.

| # | Owed item (proposed title) | Type | Evidence | Reproduction |
| --- | --- | --- | --- | --- |
| U1 | `--record-retest-evidence` reads a FAILING `git status --porcelain` as a clean tree (fail-open) | Bug | `scripts/release/release_all.sh:534` is `if [ -n "$(git -C "$PROJECT_ROOT" status --porcelain 2>/dev/null)" ]`: when `git status` fails (an unreadable index, a lock, a corrupt object) it prints nothing to stdout, the test sees an empty string, and the record is written as if the tree were clean. The exit status of `git status` is never read. Expected: a failing `git status` refuses (exit 1), §11.4.201(4), §11.4.252. | UNREPRODUCED — found by reading the source (review r4 F6(a)); a live RED (§11.4.292) is owed before any fix. |
| U2 | `--record-retest-evidence` writes the log path into `retest-latest.json` unescaped | Bug | `scripts/release/release_all.sh:538-539` builds the record with `printf '{...,"log":"%s"}\n' ... "$RECORD_EVIDENCE_FROM"`: a log path containing `"`, `\` or a control character produces invalid JSON, or JSON with extra keys, in `docs/qa/release-evidence/retest-latest.json`, the file the `--production` gate reads. Expected: the path is JSON-escaped (or the record is written by a JSON encoder). | UNREPRODUCED — found by reading the source (review r4 F6(b)); a live RED is owed before any fix. |
| U3 | `docs/findings/README.md` says it indexes every finding document, but 13 of the Markdown files under `docs/findings/` are not in its table | Task | The index says "every measured finding under `docs/findings/` is linked from here" (§11.4.212). Measured 2026-12-15 by checking each `docs/findings/*.md` (except `README.md`) for a `(<file>)` link in the index: 13 are absent — `agent-brief-sizing.md`, `anthropic-identity-impossible.md`, `claude-api-failure-root-cause.md`, `con653_git_env_scrub_scripts_gates.md`, `host_saturation_from_oversubscription.md`, `kimi-quota-exhausted-not-region.md`, `kimi-region-hardcoded-wrong.md`, `kimi-token-expired.md`, `live-model-verification.md`, `model-availability-live-matrix.md`, `msub-identity-defect.md`, `tui_glitch_root_cause_measured.md`, `warning-triage.md` (positive control: `agent_type_label_gate_hang.md` is found once). Whether another README-reachable document links them was NOT checked: UNCONFIRMED that they are orphans. | Measured (the check above); not a defect of the CON-2022 change. |
