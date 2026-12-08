# Third-party defect candidates and upstream fork register

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-07 |
| Last modified | 2026-12-08T14:00:00Z |
| Status | active |
| Status summary | Nine third-party candidates (TP-01..TP-09), each a tracked item (CON-2002..CON-2010), with captured upstream evidence. No fork, issue, comment or pull request was created by this work. One pre-existing public fork of a TP-05 upstream exists (operator account, 2026-08-18) and needs an operator disposition. No candidate has started a §11.4.305 lifecycle. |
| Authority | Constitution §11.4.305 (fork-fix-contribute-return), §11.4.302(B), §11.4.294 (item states), §11.4.270 (existence verdicts). Where this document and the constitution differ, the constitution wins. |
| Landing order | This document lands on `main` AFTER §11.4.305. Until then its §11.4.305 citations point at an anchor that is not on `main`, and `scripts/upstream_forks/check_upstream_fork_register.py` run against this repository's `Constitution.md` reports BLIND (anchor absent). The dependency is recorded on item CON-2012. |
| Scope | Project-local DATA (§11.4.35). The machine fork register is `docs/dependencies/upstream_forks.tsv` (no rows: no fork pin exists). |
| Issues | CON-2002..CON-2010 (one per candidate); CON-2011 (outside-scope finding, round 1); CON-2012 (landing after §11.4.305); CON-2013..CON-2017 (outside-scope findings, round 2); CON-2001, CON-2018, CON-2019 (outside-scope findings, round 3) |
| Fork pins | 0 |
| Licence sources | docs/qa/third_party_register_2026_12_07/upstream_licences.tsv; docs/qa/third_party_register_2026_12_07/kimi_code_upstream.txt |
| External names | ory/lumen; jnsahaj/lumen; MoonshotAI/kimi-code; MoonshotAI/kimi-cli; nexu-io/open-design; WangX0111/superspec; ArcBlock/agent-skills; @earendil-works/pi-coding-agent; @pi-plugins/no-spinner; cmd/stdio.go:1561; cmd/root.go:31-33; .github/CONTRIBUTING.md; /mcp |
| Item ids | Re-minted 2026-12-08 (round 3); section 8 maps the old numbers to the new ones. |
| Issues summary | see section 1; every row quotes its item's states from `docs/workable_items.db` |
| Fixed | none |
| Fixed summary | none |
| Continuation | Next step: the operator declares a contribution account and fork namespace (§11.4.305 Terms, (C)(2)) and decides the pre-existing fork's disposition; then TP-03 (CON-2004) is the first candidate (section 5). |

## Table of contents

- [1. Candidate register TP-01..TP-09](#1-candidate-register-tp-01tp-09)
- [2. Upstream verification: TP-01 and TP-02 pi-multi-account](#2-upstream-verification-tp-01-and-tp-02-pi-multi-account)
- [3. Upstream verification: TP-03 ory/lumen](#3-upstream-verification-tp-03-orylumen)
- [4. TP-05 CodeGraph: per-patch status, mainstream check, prior contribution](#4-tp-05-codegraph-per-patch-status-mainstream-check-prior-contribution)
- [5. Recommendation](#5-recommendation)
- [6. Honest gaps (UNKNOWN / UNCONFIRMED)](#6-honest-gaps-unknown--unconfirmed)
- [7. How this register is checked](#7-how-this-register-is-checked)
- [8. Item id mapping (round 3)](#8-item-id-mapping-round-3)

## 1. Candidate register TP-01..TP-09

The Reproduction and Investigation columns quote the item's §11.4.294 `reproduction_state` and `investigation_state` from `docs/workable_items.db` (the item is the source; `UNSET` means never assessed, and for a defect it reads `UNREPRODUCED` per §11.4.292(B)). These are item states, not fork-register states: no candidate has a §11.4.305(F) lifecycle state, because none is forked. Licences are read from each repository's LICENSE file (`docs/qa/third_party_register_2026_12_07/upstream_licences.tsv`) or npm metadata (`docs/qa/third_party_register_2026_12_07/npm_package_meta.txt`). Every evidence path below is repository-relative; the evidence directory `docs/qa/third_party_register_2026_12_07/` ([README](../qa/third_party_register_2026_12_07/README.md)) records how each file was made and carries a `SHA256SUMS`.

| ID | Item | Reproduction | Investigation | Component | Upstream | Finding | Evidence | Disposition | Licence |
|---|---|---|---|---|---|---|---|---|---|
| TP-01 | CON-2002 | UNSET | UNSET | pi-multi-account 1.29.0 (Pi extension) | github.com/Sarrius/pi-multi-account | Enhancement, not a defect: `KIMI_BASE_URL` is hardcoded to `https://api.kimi.com/coding` (index.ts:3102 on main 2f2c2c69) with no env or config override. No failure is attributed to it: the decisive finding measured byte-identical HTTP 429 bodies from api.kimi.com and api.kimi.ai with one fresh token. | docs/qa/third_party_register_2026_12_07/pi_multi_account_upstream.txt; docs/qa/third_party_register_2026_12_07/upstream_dup_search_and_contributing.txt; docs/findings/kimi-quota-exhausted-not-region.md:22-29 | Operator decision; an upstream offer only from a declared contribution account. | MIT |
| TP-02 | CON-2003 | UNSET | UNSET | pi-multi-account 1.29.0 | github.com/Sarrius/pi-multi-account | Source-cited, not reproduced: the duplicate-login identity is `tok:hash12(entry.access)` (index.ts:2432, used by `rejectDuplicateLogin` at :2459), so one subscription logged in twice with different tokens is not detected. The project is not exposed (its own pi-msub uses a stable claim). | docs/qa/third_party_register_2026_12_07/pi_multi_account_upstream.txt; docs/qa/third_party_register_2026_12_07/upstream_dup_search_and_contributing.txt; docs/findings/msub-identity-defect.md; docs/findings/anthropic-identity-impossible.md | Reproduce against upstream first (§11.4.292). | MIT |
| TP-03 | CON-2004 | reproduced-live (surface host-only) | root-cause-unconfirmed | ory/lumen v0.0.42 via the Claude Code Lumen plugin 0.0.42 | github.com/ory/lumen | `lumen stdio` exits 1 with `Error: server is closing: EOF` and no reply when stdin reaches EOF right after `initialize` (3 of 3 runs, twice); with stdin held open 3 s it replies (248 bytes) and exits 0. Which go-sdk line returns the EOF error is not read yet. | docs/qa/third_party_register_2026_12_07/lumen_stdio_eof_repro.txt; docs/qa/third_party_register_2026_12_07/lumen_stdio_eof_repro_rerun.txt; docs/qa/third_party_register_2026_12_07/tools/lumen_stdio_eof_repro.sh; docs/qa/third_party_register_2026_12_07/ory_lumen_source_lines.txt; docs/qa/third_party_register_2026_12_07/ory_lumen_upstream.txt; docs/jev/troubleshooting.md:198-213 | First candidate (section 5). | Apache-2.0 (API reports NOASSERTION) |
| TP-04 | CON-2005 | UNSET | UNSET | lumen-pi-extension 0.3.0 | github.com/jnsahaj/lumen | The extension spawns `lumen diff` and expects jnsahaj/lumen; `lumen` on PATH here is ory/lumen (no `diff`). Name collision between two upstreams, not a defect of either; extension removed from the Pi settings. | docs/jev/troubleshooting.md:151-180; docs/qa/third_party_register_2026_12_07/npm_package_meta.txt | Close or an optional upstream note (check the binary before spawning). | MIT (repo LICENSE); npm field `MIT OR Apache-2.0` (mismatch noted) |
| TP-05 | CON-2006 | UNSET | UNSET | CodeGraph 1.6.4 installed; mainstream v1.6.7 (2026-11-30) | github.com/colbymchenry/codegraph | Six version-keyed runner patches; per-patch status against 1.6.4 and 1.6.7 in section 4. A public fork owned by the operator account exists (2026-08-18, 0 ahead / 1231 behind), head of closed-unmerged PR #1568 for issue #1567. Related fixed item: CON-637. | docs/qa/third_party_register_2026_12_07/codegraph_patch_probe_1.6.4.txt; docs/qa/third_party_register_2026_12_07/codegraph_patch_probe_1.6.7.txt; docs/qa/third_party_register_2026_12_07/codegraph_prior_report_search.txt; docs/qa/third_party_register_2026_12_07/fork_codegraph_compare.txt; scripts/codegraph/runner_patches/datafrag1.py; scripts/codegraph/runner_patches/fkidx1.py; scripts/codegraph/runner_patches/lockfix1.py; scripts/codegraph/runner_patches/mcpro1.py; scripts/codegraph/runner_patches/resolve1.py; scripts/codegraph/runner_patches/resolve2.py | Per patch (section 4); operator question on the fork. | MIT |
| TP-06 | CON-2007 | UNREPRODUCED | in-progress | opencode v2.3.2 (mainstream v2.4.5, 2026-12-04) | github.com/anomalyco/opencode | Not an opencode defect: this host's opencode user config sets MCP `cloudflare-docs` to `https://docs.mcp.cloudflare.com/sse`, which answers 410 (control: fabricated path 404, `/mcp` 405). The opencode-level failure was not observed: `opencode mcp list` prints `No MCP servers configured` although the config holds 21 `mcp` entries. | docs/qa/third_party_register_2026_12_07/opencode_cloudflare_docs_entry.txt; docs/qa/third_party_register_2026_12_07/cloudflare_docs_probe_rerun.txt; docs/qa/third_party_register_2026_12_07/opencode_mcp_list.txt; docs/qa/third_party_register_2026_12_07/opencode_upstream.txt | Host configuration fix; no upstream action. | MIT |
| TP-07 | CON-2008 | UNSET | UNSET | Pi 1.8.0 (@earendil-works/pi-coding-agent) | github.com/earendil-works/pi | The working spinner redraws the whole transcript 12 times a second (~40% of a core fullscreen) per the @pi-plugins/no-spinner 0.1.0 description; not re-measured here. Mitigated by the declared no-spinner extension (§11.4.304). The upstream position ("core stays minimal, extension route") is UNCONFIRMED: no source was read. | scripts/agent_extensions/pi_required_packages.tsv:103; docs/qa/third_party_register_2026_12_07/npm_package_meta.txt | Keep the extension; an upstream issue only after reading upstream's contribution policy. | MIT |
| TP-08 | CON-2009 | not-reproducible-with-evidence (surface host-only) | closed-no-defect | Pi 1.8.0 default model | github.com/earendil-works/pi | Refuted: Pi does not default to a Fable model (settings `defaultModel` is an OpenRouter model, 0 fable hits with positive and negative controls); the fable ids are only built-in catalog entries. Item closed Obsolete (not-reproducible). | docs/qa/third_party_register_2026_12_07/pi_default_model.txt | None. | MIT |
| TP-09 | CON-2010 | UNSET | UNSET | Kimi Code CLI 2.9.0 | github.com/MoonshotAI/kimi-code | The region file says `mainland-cn` while `config.toml` sets `base_url = https://api.kimi.ai`; effect UNKNOWN, no failure attributed. Upstream is MoonshotAI/kimi-code (MIT, active); the round-1 register named the archived MoonshotAI/kimi-cli. | docs/qa/third_party_register_2026_12_07/kimi_code_upstream.txt; docs/findings/kimi-quota-exhausted-not-region.md | Test the CLI with a matching region first; host config, not upstream. | MIT (kimi-code, from the GitHub API, LICENSE not read); archived kimi-cli Apache-2.0 |

Excluded as not third-party defects: the Pi phantom model `claude-sonnet-4-5` in models.json, and Kimi or Claude HTTP 429 replies (account quota, not code). Third-party submodules (`third_party: true`, for example nexu-io/open-design, WangX0111/superspec, ArcBlock/agent-skills) were not surveyed; any defect there is unrecorded, not absent.

## 2. Upstream verification: TP-01 and TP-02 pi-multi-account

Captured in `docs/qa/third_party_register_2026_12_07/pi_multi_account_upstream.txt` (main `2f2c2c69`, index.ts sha256 recorded) and `docs/qa/third_party_register_2026_12_07/upstream_licences.tsv`.

- §11.4.270 existence verdict: VERIFIED (repository readable, not archived, not a fork; `const VERSION = "1.29.0"` at index.ts:1097 matches the installed npm version).
- Latest release `v1.29.0` (2026-11-24). Licence: MIT (LICENSE file).
- TP-01: `KIMI_BASE_URL` at index.ts:3102, used at :3120 and :4160; `PI_MULTI_ACCOUNT_KIMI` 0 hits; 5 `process.env` reads, none for the base URL; fabricated needle 0 hits.
- TP-02: `tok:${hash12(entry.access)}` at index.ts:2432; `rejectDuplicateLogin` at :2459.
- Duplicate search (`docs/qa/third_party_register_2026_12_07/upstream_dup_search_and_contributing.txt`, issues and pull requests, all states, first 5 hits): "region", "duplicate login" and "rejectDuplicateLogin" find nothing; "kimi", "baseUrl" and "base url" find only closed or merged items about other things (#123, #122, #124, #68, #91, #128, #69, #83, #111). The fabricated-needle control finds nothing. A duplicate worded without these terms is not excluded.
- CONTRIBUTING.md (same file, sha256 recorded): discuss large or breaking changes in an issue first (line 14), run `npm run check` and `npm run pack:check` (lines 29-30), update `CHANGELOG.md` (line 40). No line matches "CLA" or "contributor license".

## 3. Upstream verification: TP-03 ory/lumen

Captured in `docs/qa/third_party_register_2026_12_07/ory_lumen_upstream.txt` and `docs/qa/third_party_register_2026_12_07/upstream_licences.tsv`.

- §11.4.270 existence verdict: VERIFIED. Main `f60f9ece` (2026-08-11); latest release `v0.0.42` (2026-08-11).
- Licence: the LICENSE file is the Apache License 2.0 text; the GitHub API reports `NOASSERTION`.
- Source (`docs/qa/third_party_register_2026_12_07/ory_lumen_source_lines.txt`, files read at main `f60f9ece`, sha256 of each recorded): `runStdio` ends with `return server.Run(context.Background(), &mcp.StdioTransport{})` (cmd/stdio.go:1561) and `Execute()` calls `os.Exit(1)` on any returned error (cmd/root.go:31-33); go-sdk is `v1.3.1` (go.mod:53). The pattern `EOF` matches 0 lines of stdio.go; positive control: the pattern `^func ` matches 41 lines (a plain `func` matches 61); a fabricated needle matches 0. Any error from `Run` therefore exits 1. That `Run` returns an error on stdin EOF is shown by the live reproduction, not by a source line (root cause UNCONFIRMED at source level).
- Duplicate search: issue search "EOF" 2 hits, "server is closing" 0, control "stdio" 52; open #136 "Lumen MCP does not connect" (0 comments) is possibly related, cause unknown; #125 is closed and unrelated.
- Maintenance: 19 open pull requests; open #189 "Is this project still maintained?" (2026-10-08, 0 comments); no commit since 2026-08-11. A contribution may sit unmerged, so the §11.4.305(E) stale-contribution rule is likely to apply.
- Contribution guide: `CONTRIBUTING.md` and `.github/CONTRIBUTING.md` both return 404 (`docs/qa/third_party_register_2026_12_07/upstream_dup_search_and_contributing.txt`; control: the same call on pi-multi-account returns the file). Whether a CLA applies is UNKNOWN.

## 4. TP-05 CodeGraph: per-patch status, mainstream check, prior contribution

Each patch's own `plan()` was run read-only against the installed 1.6.4 package and the mainstream v1.6.7 package (`docs/qa/third_party_register_2026_12_07/tools/probe_patches.py`; outputs `docs/qa/third_party_register_2026_12_07/codegraph_patch_probe_1.6.4.txt`, `docs/qa/third_party_register_2026_12_07/codegraph_patch_probe_1.6.7.txt`). APPLIES means the defective upstream code the patch targets is still present; NOT-NEEDED means the patch's own check proves the hazard absent; REFUSE means the upstream shape changed and the patch cannot tell.

| Patch | Hazard | 1.6.4 | 1.6.7 | §11.4.305(A)(2) outcome |
|---|---|---|---|---|
| lockfix1 | lock taken over by age, regardless of a live holder | NOT-NEEDED | NOT-NEEDED | fixed in mainstream (at least since 1.6.4): no fork, no contribution |
| datafrag1 | data-fragment and binary files parsed to timeout | APPLIES | APPLIES | still present; candidate for an upstream report |
| resolve1 | resolve context rebuilds the file list per call | APPLIES | APPLIES | still present; candidate |
| mcpro1 | `serve --mcp` is not read-only | APPLIES | APPLIES | still present; candidate |
| fkidx1 | bulk index drops FK child indexes | APPLIES | REFUSE (FK child `object_members.owner` has no index candidate) | UNCONFIRMED on 1.6.7: re-derive the patch before deciding |
| resolve2 | Swift and Objective-C map materialises every method node | APPLIES | REFUSE (`iterateNodesByKind` shape changed) | UNCONFIRMED on 1.6.7: re-derive the patch before deciding |

Prior reports (§11.4.305(A)(3)), captured in `docs/qa/third_party_register_2026_12_07/codegraph_prior_report_search.txt` (titles only; relation to our patches UNCONFIRMED unless stated): "stale lock" and "FileLock" find merged #3056 "only one process takes over a stale write lock" and closed #2979 and #2983 (lock races); "parse timeout" finds merged #3374 and #1242 (parse cancellation, false parse timeouts); "getNodesByKind" finds closed #900 (large-repo OOMs); "getAllFiles" finds open #3598 (Map maximum size exceeded while resolving refs); "foreign key index" and "serve --mcp read-only" find nothing; the fabricated-needle control finds nothing.

Prior contribution from the operator account: issue #1567 (nested `.gitignore` walk, filed 2026-08-18, closed `not_planned` 2026-10-22 after the owner's retest on main did not reproduce it) and pull request #1568 (diagnostic log on the git-to-filesystem fallback, head on the fork, closed unmerged 2026-10-28). Merged #1750 "diagnose git→FS scan fallback + lock nested .gitignore (#1567)" appears to have taken the same idea upstream (title only, UNCONFIRMED). The fork (`docs/qa/third_party_register_2026_12_07/fork_codegraph.json`, `docs/qa/third_party_register_2026_12_07/fork_codegraph_compare.txt`: public, created 2026-08-18, 0 commits ahead, 1231 behind) lies outside any declared fork namespace. **Operator question (§11.4.66):** keep, archive or delete the fork.

The installed 1.6.4 is three patch releases behind v1.6.7. Upgrading is a separate decision (it changes which patches apply) and is not made here.

## 5. Recommendation

No §11.4.305 lifecycle can start yet: the operator has declared neither a contribution account nor a fork namespace (Terms, (C)(2)), nor the expiry window, stale-contribution window N and read-back cadence (§11.4.35). Once declared:

1. **TP-03 (CON-2004) first.** It is the only candidate reproduced live and deterministically (3 of 3, twice, with a control that toggles the signature: stdin held open 3 s after `initialize`, then closed, exits 0). The measured trigger is stdin EOF before the `initialize` reply. `docs/jev/troubleshooting.md` attributes the intermittent Claude Code warning `lumen exited with status 1` to this server; that the warning comes from this exact trigger is UNCONFIRMED. The fix looks small (treat stdin EOF as a clean shutdown) and upstream is Apache-2.0. Before a contribution, read the go-sdk line that returns the EOF error (to move the item to `root-cause-found-with-evidence`) and record the RED-to-GREEN pair (§11.4.305(B)(2), (B)(7)). Upstream maintenance is the risk (section 3).
2. **TP-05 next, per patch:** report datafrag1, resolve1 and mcpro1 upstream after reproducing each on v1.6.7; re-derive fkidx1 and resolve2 for 1.6.7 first; lockfix1 needs nothing.
3. TP-01 is an enhancement with no reproduced failure; TP-02 needs a live reproduction; TP-04, TP-06, TP-08 and TP-09 need no upstream action; TP-07 needs upstream's policy read first.

## 6. Honest gaps (UNKNOWN / UNCONFIRMED)

- Whether go-sdk's `Run` returns the EOF error itself: UNCONFIRMED at source level.
- fkidx1 and resolve2 on v1.6.7: UNCONFIRMED (REFUSE).
- TP-06: whether opencode 2.3.2 loads the configured `cloudflare-docs` entry at all, and how the URL got into the host config: UNCONFIRMED.
- TP-07: upstream's stated position on core changes: UNCONFIRMED.
- kimi-code licence: from the GitHub API only; its LICENSE file was not read.
- Third-party submodules: not surveyed.

## 7. How this register is checked

`scripts/upstream_forks/check_upstream_fork_register.py` checks this table and `docs/dependencies/upstream_forks.tsv`. Recognition is fail-closed: a shape the checker reads is either checked or refused with a FAIL that names it.

- the register table: after the one `| ID |` header and its separator, every line up to the first blank line must be a row whose ID cell is exactly `TP-<digits>`; any other line there fails, a line elsewhere whose first table cell reads as a TP id (after Unicode, emphasis and dash folding) fails, HTML table or link markup fails, and invisible characters, look-alike slashes, and look-alike dashes or no-break spaces in table lines fail;
- every `;`-separated item of an Evidence cell, as a whole, is a normalised repository-relative path (or a glob matching at least one tracked file, where `*` never crosses a `/`) to a tracked file, with a line range where `1 <= start <= end <=` the file's line count; free text, an empty item and a glob with a range fail;
- the prose outside the Evidence cells: every word that holds a `/` must be a URL, `github.com/OWNER/REPO`, a path under a tracked top-level directory (resolved like an Evidence item and hashed; a register input is resolved but never cited with a range), a `./` or `../` path to a tracked file or directory, or a token declared in the `External names` field; any other such word fails. Every inline link (with or without a title), reference definition and image must parse and reach a tracked file, a `#fragment` link must name a heading of this document, and a reference label used must be defined. `External names` entries must be used and may not start with a tracked top-level directory; they are declared, not verified (each is a name outside this repository, read from the evidence files);
- the citation manifest `docs/third_party/upstream_fork_register.sha256` holds the sha256 of every cited file or cited line range (globs expanded; the licence sources, the prose citations and the TSV evidence paths included); a cited token without an entry, a changed hash, a duplicate entry and an entry nothing cites all fail. Every SHA256SUMS between a cited file and the repository root that lists it must agree, and a cited file with a SHA256SUMS above it must be listed by one of them; a SHA256SUMS name is read the way `sha256sum -c` reads it (a leading `*` and leading `./` removed, a name with a `.` or `..` segment lists nothing);
- every row names one item, not shared with another row; the item's description binds it to the row (`Register row: TP-NN in docs/third_party/upstream_fork_register.md`), every bound item has its row, and the Reproduction and Investigation cells equal the item's states in full (with the surface where the item has one);
- every Upstream token is `github.com/OWNER/REPO` with github.com as the whole host; the lead of each Licence cell (before the first `;` or `(`) equals the licence the declared licence sources give for every upstream the row names;
- the declared `Fork pins` count (ASCII digits, no leading zero) equals the number of TSV rows; every TSV item is an item of a register row, its `upstream_url` is that row's first upstream, and its evidence path names one whole file without a glob; every TSV cell that holds a GitHub URL (`fork_url` included) must be an `https://github.com/OWNER/REPO` URL, and a URL outside `upstream_url` must appear in the row's evidence file (offline binding). The TSV has no row today, so these TSV checks are proven only on the hermetic fixture;
- the §11.4.305(F) text: every TSV column maps to one row field and every vocabulary value is in the anchor's set; while the anchor is not on `main` this part is BLIND and the other parts still run;
- online (without `--offline`), every distinct GitHub repository named by an Upstream cell or by any TSV cell is probed read-only with `git ls-remote`; an empty answer is NOT-FOUND and a timeout gives BLIND. Offline, the verdict says that upstream reachability was not checked.

Controls run first; a failed control gives BLIND, never a pass. After a deliberate evidence change, `--print-manifest` prints the manifest the cited content needs (it writes nothing); the diff is reviewed and the new manifest committed. The check proves that cited content has not changed since the manifest was written; it does not prove that a cited line says what the row claims (that stays a review task). Limits: `--print-manifest` writes the manifest from the current content, so a commit that rewrites a cited file and regenerates the manifest together is caught only where a SHA256SUMS above that file lists it; for a cited file outside every SHA256SUMS (for example `docs/findings/`), the manifest diff in review is the only control. The same holds for a row deleted together with its item binding and its manifest lines. Offline, a TSV GitHub URL is bound only to text in its evidence file, so a URL fabricated together with matching evidence text is caught only online or in review; the probe proves a repository answers, not that a pull request or commit in the URL exists. The fragment of a link into another file is not checked. Usage and exit codes: [docs/scripts/check_upstream_fork_register.md](../scripts/check_upstream_fork_register.md).

## 8. Item id mapping (round 3)

Rounds 1 and 2 minted CON-679..CON-694 on this vehicle. Those numbers were already in use elsewhere, though never minted in the item database: in commit trailers and evidence on `main`, and on another vehicle that minted CON-679 and CON-680 for other items. They were re-minted on 2026-12-08 to CON-2002..CON-2017 (CON-2001 records the root cause, CON-2018 and CON-2019 are later items of this vehicle).

Census at base `bdc162a4`, re-measured 2026-12-08 in round 4 (`docs/qa/third_party_register_2026_12_07/runs_round4/id_census.txt`; positive control CON-678 found in the database, negative control CON-424242 found nowhere): the item database holds 643 CON items, the highest CON-678. Tracked files hold 136 distinct ids in CON-679..CON-999, CON-1000, CON-1005 and CON-1050, CON-1217 and CON-1234, and 910 distinct ids at CON-2100 and above (test fixtures and QA evidence, for example under `docs/qa/land_vehicle_r5_2026_11_13/`). CON-1051 and CON-1999 occur only in this vehicle's own commit messages (63ee41f7 and 043bacd7; re-measured 2026-12-08 with `git log --all --grep`, positive control CON-2012 found, negative control CON-424242 not found), so they are not uses elsewhere. The band CON-2000..CON-2099 is used by no tracked file and no database item at base; its only uses are this vehicle's own commit messages. Round 3 wrote that the floor was above every CON number found and that nothing used CON-1051..CON-1999; both statements were wrong and are withdrawn. The new ids are collision-free only because that band is empty, not because they lie above every number in use.

Id-floor rule as measured: the engine mints the next id from the database maximum, so on `main` the next mint would be CON-679, a number commit trailers already use. Whether the gap CON-679..CON-2000 stays reserved, and what floor future mints on `main` use, is an operator decision that is owed and UNCONFIRMED (recorded on CON-2001). No further re-mint is made on this vehicle. Commit trailers and dated evidence written before the re-mint keep the old numbers (history is not rewritten); read them with this table.

| Old | New | Old | New |
|---|---|---|---|
| CON-679 | CON-2002 | CON-687 | CON-2010 |
| CON-680 | CON-2003 | CON-688 | CON-2011 |
| CON-681 | CON-2004 | CON-689 | CON-2012 |
| CON-682 | CON-2005 | CON-690 | CON-2013 |
| CON-683 | CON-2006 | CON-691 | CON-2014 |
| CON-684 | CON-2007 | CON-692 | CON-2015 |
| CON-685 | CON-2008 | CON-693 | CON-2016 |
| CON-686 | CON-2009 | CON-694 | CON-2017 |
