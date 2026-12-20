# `pre_review_checklist.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-19 |
| Last modified | 2026-12-20T21:00:00Z |
| Status | draft |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Checks and rules](#checks-and-rules)
- [BLIND conditions](#blind-conditions)
- [Control needle](#control-needle)
- [Tests](#tests)
- [Limits](#limits)
- [Known follow-ups (placeholder ids, not yet filed in a tracker)](#known-follow-ups-placeholder-ids-not-yet-filed-in-a-tracker)

## Overview

`scripts/review/pre_review_checklist.sh` is the mechanical pre-review gate of review protocol v2 (§11.4.276(H), addition A1). An author runs it over `base..head` before requesting any independent review, so the reviewer's round is not spent on mechanics. It proves only the mechanical properties below; it is not a review and says nothing about correctness.

## Usage

```
scripts/review/pre_review_checklist.sh --base REF [--head REF] [--repo DIR] [--key KEY]
    [--placeholder-re ERE] [--manifest FILE] [--strict-unfiled] [--no-needle]
```

Exit 0 PASS, 1 FAIL, 2 BLIND (cannot determine; usage errors too). BLIND wins over FAIL. Output is machine readable: `CHECK <id> PASS|FAIL|BLIND|ADVISE|SKIP`, `FAIL <id> <where> <rule>: <reason>`, `BLIND <id> <reason>`, `VERDICT: ...`.

## Checks and rules

| id | rules |
| --- | --- |
| a-email | a1 every commit has a non-empty author email |
| b-trailer | b1 blank line before the last paragraph; b2 it is a pure trailer block; b3/b4 exactly one `Roadmap-Item:`; b5 its value is an id or placeholder (same regexps as `scripts/release/land_vehicle.sh`, default key `CON`); b6 directly above `Co-Authored-By:`; b7 not the last line |
| c-unfiled | c1 added line, c2 commit message: the upper-case unfiled-placeholder word. ADVISORY: reported `ADVISE`, never changes the verdict, because the repository's documented practice allows an "owed" marker; `--strict-unfiled` makes it a FAIL |
| d-docrev | changed `docs/**/*.md`: d3 header problems (delegated by reference to `scripts/testing/doc_header_scaffold.py --check`); d1 revision not bumped (bold form); d2 same, table form; d4 head revision unparseable while base had one |
| e-userpath | the account name from `id -un` (then `USER`, `LOGNAME`), never printed: e1 `/home/<U>`, e2 `/Users/<U>`, e7 `C:\Users\<U>`, e6 `~<U>`, e5 `<U>@host`, e3 the HOME value (only when HOME holds the name as a component) in added lines; e4 any of these in a commit message; e8 the name as a changed path component |
| f-conflict | f1 open marker, f2 close marker, f3 diff3 base marker (7 or more characters, CRLF ok); f4 a separator line in a file that also has one of those |
| g-manifest | g1 with `--manifest FILE`, changed paths matched by no line fail (bash globs, `*` crosses `/`, trailing `/` is a directory prefix, `#` comments) |

Rule e8 (normative text; the test oracle `tests/review/e8_oracle.py` is written from it, not from the awk): an occurrence of a local account name in a changed path is a finding iff the byte before it and the byte after it are both outside `[0-9A-Za-z]` (ASCII, `LC_ALL=C`). Path start and path end count as outside. Every occurrence is judged, overlapping ones too; two adjacent occurrences border each other and are NOT flagged. Matching is case-sensitive. Non-ASCII and control bytes are outside. TAB, LF and CR in a path become `?` before the rule runs. Names are `id -un`, then `USER`, then `LOGNAME`, de-duplicated; the printed path has each name replaced by `<U>`. Status PROVISIONAL (nothing dispatches a review through it yet; see Limits) is carried here, outside the Status field, because the closed set of the field is `active`, `draft`, `deprecated`, `superseded`.

Changed files are read with `-z`, so names with spaces or tabs are handled; added lines are the hunk bodies only.

## BLIND conditions

Not a repository, unresolvable refs, empty range, git failure, unreadable manifest, python3 or the header engine missing while docs changed, an invalid placeholder regexp, and any control-needle failure. An unmeasured tree is never reported clean.

## Control needle

Before each real run, every rule gets its own throwaway repository (fresh per case, removed with `safe_rm_rf`): good boundary cases must PASS, and one known-bad commit per rule must FAIL with exactly that rule while every other check stays PASS; otherwise the whole run is BLIND. `--no-needle` skips this and exists for the test suite only.

## Tests

Three kinds of unit run the suite, each its own row of `config/full_suite_manifest.tsv` with its own 900 s timeout:

- `tests/test_pre_review_checklist.sh` (default `PRC_MODE=baseline`): the baseline scenarios, the generated per-rule needle scenarios and the generated e8 boundary tables. A bare run prints `RESULT: PASS (part run: baseline ...)`; that line names the part and is not the whole verdict.
- `tests/test_pre_review_checklist_mutants_1.sh` to `_6.sh`: the replay of the mutants in `tests/review/mutants/` (M, R, N, X, Y, Z, K, Q sets, each in a fresh tree, two replays at a time) as six shards (`PRC_SHARD=i/6`, round robin in name order, so each shard holds at least one of the six equivalent E* controls). A kill table is printed; E* controls MUST survive (a kill would mean the suite is unsound).
- The whole verdict is the baseline unit plus every shard. `PRC_MODE=all` runs both parts in one process (diagnostics; it is far over the unit cap on a loaded host).

Controls: `PRC_JOBS` (1 or 2, default 2), `PRC_BUDGET` (seconds, default 780: over it the run FAILS with a `TIMING` message listing the mutants not replayed, which catches a run that is slow overall; the budget is checked only BEFORE a replay starts, so a replay started just under the budget can still reach the unit cap first (a timeout is a failure, never a pass)), `PRC_MUT_FILTER` (diagnostics: replay only mutants whose name starts with one of the given globs; the result line says FILTERED). The suite exports `LC_ALL=C`. Shard timings were measured under `nice -n 15`; the official runner starts a unit as `nice -n 15 ionice -c3`, which starves under heavy IO pressure on this host, so the shard timings under the runner are UNCONFIRMED except these measurements: round 2, shard 1 in runner form: 343 s (load about 15). Round 3, measured at host load 25 to 40 with nice only and `PRC_BUDGET=3000`: baseline 274 s, shards 2 to 6 took 1298, 1369, 1231, 1130 and 1640 s, each with all its mutants killed and its control surviving; shard 1 took 598 s (nice only, run alone, load about 25) and 20/20 killed, while the same shard in runner form (`nice -n 15 ionice -c3 timeout 900`), run next to another shard, hit the 900 s cap. So at that load the shards do NOT fit the default 780 s budget or the 900 s unit cap; whether they fit at low load (about 15) is UNCONFIRMED for round 3 and the cost is mostly deep-tree creation (system time). `PRC_E8_ALLOW_SKIP=1` lets the e8 tables skip paths the filesystem refuses; without it any skipped cell FAILS the unit (the created/skipped count of every table is a printed line).

The e8 table is generated from byte classes (`tests/review/e8_gen.py`: every representative of every class at prefix length 1 to 3 and suffix length 1 to 2 against fixed references of the other side, occurrence cells, case cells; a position dimension: the same contexts behind prefixes of 32, 64 and 250 bytes, two occurrences far apart in good/bad orders, components near 255 bytes; a length dimension (deepest occurrence at total lengths 255, 256, 300, 1000, 2000 and a run-time maximum near PATH_MAX, relative to the table root, 4060 bytes; a cell that does not fit fails the skip check); an occurrence-count dimension (3, 4 and 5 occurrences in every good/bad ordering, near and far; self-overlap chains of `ab-ab`); an extension table with control bytes and a second name `ab-ab`; a third table with the mixed-case name `Qxv7`), run in two repositories (name at path end, name not at path end), and compared as a whole e-userpath output set with the independent oracle `tests/review/e8_oracle.py`, which is written from the rule text above (no regular expression, every start offset compared). The needle's own e8 cases (`n_e8_dot`, `n_e8_dash`, `n_e8_dir`, `n_good_e8path`) are cross-checked against the oracle (bad ones flagged, the good one holds the name and is not flagged). `tests/review/e8_golden.py` checks the oracle against 28 hand-written pairs and 7 deliberately wrong oracle variants. python3 is a test dependency; an empty table or an empty oracle result is BLIND, never a pass. The suite lives in `tests/` so the section 11.4.274 gate finds it. See `tests/review/mutants/README.md`.

## Limits

- The generated e8 tables FAIL on a host whose account name occurs inside a generated cell (for example one made of the letters a, b, d, e, g, o, q, w, x, y, z or `-` only, such as `d` or `eee`): the generator refuses so the expected set stays unambiguous. This fails safe and is host-dependent (follow-up with `CON-PENDING-PRECHK-GENERATOR-GRAMMAR`).
- Length inventory: the cells sit at the listed lengths only; a defect keyed to an exact other length is not inventoried (class inventory in the design note).

- Mechanical only: no check says the change is correct.
- A1 member 3 (counts quoted in documents match) is not implemented: no census source or claim syntax exists to compare against. Follow-up item `CON-PENDING-PRECHK-DOC-COUNTS` (placeholder id: no tracker row exists yet; to be filed); this guide quotes no counts for that reason.
- A file that git treats as binary is not scanned for markers or account names, and a pure rename is not checked for a revision bump.
- The usernames come from the running account; other accounts' names are not known to it.
- No review is dispatched through this script yet (dispatch seam owed, follow-up `CON-PENDING-PRECHK-DISPATCH-SEAM`, placeholder id, not yet filed); status stays PROVISIONAL.

## Known follow-ups (placeholder ids, not yet filed in a tracker)

- `CON-PENDING-PRECHK-NEEDLE-GOOD-CASES` (R4-03, Y04): the `n_good_*` needle cases, `n_e8_*` and `n_g_in` are pinned by no generated scenario; the Y04 mutant (the good e8 path needle case dropped) is not yet in the mutant set.
- `CON-PENDING-PRECHK-GENERATOR-GRAMMAR` (R4-04): the rule-id grammar `\b[a-g][0-9]\b`, the injection list and the floor of 27 are hardcoded in the suite.
- `CON-PENDING-PRECHK-PREPARE-SINGLE-PASS` (N7): `prepare()` runs one `git diff` and one awk per changed path (about 10 ms per path); a single pass would cut the suite cost.
- `CON-PENDING-PRECHK-MUTANT-SELECTION` (B6): per-check mutant selection (only under the seven conditions of the design review) is not implemented; the shards are the runtime answer.
- `CON-PENDING-PRECHK-FILING` (R3-06, R5-05, R6-05): these placeholders have no tracker row, owner or deadline yet. RECORDED SEQUENCING DECISION: filing waits for the id allocator; until then the placeholders stay `CON-PENDING-*` (no CON id is minted by this item) and the orchestrator records that in CONTINUATION.

- `CON-PENDING-PRECHK-ENV-IDENTITY`: identity environment variables such as `GIT_AUTHOR_EMAIL` are not unset (the needle can go BLIND, which fails safe).
- `CON-PENDING-PRECHK-HOME-SLASH`: a HOME with a trailing slash is not matched by rule e3.
- `CON-PENDING-PRECHK-REV-DIGITS`: a revision written in non-ASCII digits reaches the integer comparison.
- `CON-PENDING-PRECHK-REGEX-LOCKSTEP`: the id and placeholder regexps are copied from `land_vehicle.sh` without a lockstep test.
- `CON-PENDING-PRECHK-UNKNOWN-ARG-REDACT`: the unknown-argument echo and the cleanup warning are not redacted.
- `CON-PENDING-PRECHK-PRIVATE-ENGINE-NAMES`: check d depends on private names of `doc_header_scaffold.py`.
- `CON-PENDING-EXTRACTED-TOOL-GLOB`: widen the default test glob of `cm_extracted_tool_documented_and_tested.sh` to `tests/*/*.sh` as its own item, with a mutation-test case and a ratchet.
