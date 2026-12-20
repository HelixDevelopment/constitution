# `pre_review_checklist.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-19 |
| Last modified | 2026-12-20T09:30:00Z |
| Status | PROVISIONAL (nothing dispatches a review through it yet) |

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

Changed files are read with `-z`, so names with spaces or tabs are handled; added lines are the hunk bodies only.

## BLIND conditions

Not a repository, unresolvable refs, empty range, git failure, unreadable manifest, python3 or the header engine missing while docs changed, an invalid placeholder regexp, and any control-needle failure. An unmeasured tree is never reported clean.

## Control needle

Before each real run, every rule gets its own throwaway repository (fresh per case, removed with `safe_rm_rf`): good boundary cases must PASS, and one known-bad commit per rule must FAIL with exactly that rule while every other check stays PASS; otherwise the whole run is BLIND. `--no-needle` skips this and exists for the test suite only.

## Tests

`tests/test_pre_review_checklist.sh` runs baseline scenarios, then replays every mutant in `tests/review/mutants/` (M01..M19, R01..R15 from review round 1, N01..N10 from review round 2, X01..X05 and the equivalent E02 from review round 3, Y01..Y03 from round 4, each in a fresh tree, two replays at a time (`PRC_JOBS`, default and maximum 2); the suite also generates, in one layered copy and one needle run each, a needle-neutering scenario for every rule id of the script header (plus the extra e8 cases) and an extra-rule and isolation scenario for every check, and checks the full e8 left x right boundary table in one repository and one run (`PRC_MODE=baseline|mutants|all` selects the part); the suite lives in `tests/` so the §11.4.274 gate finds it) and prints a kill table. E01 is an equivalent mutant (comment only) and must SURVIVE; a kill would mean the suite is unsound. See `tests/review/mutants/README.md`.

## Limits

- Mechanical only: no check says the change is correct.
- A1 member 3 (counts quoted in documents match) is not implemented: no census source or claim syntax exists to compare against. Follow-up item `CON-PENDING-PRECHK-DOC-COUNTS` (placeholder id: no tracker row exists yet; to be filed); this guide quotes no counts for that reason.
- A file that git treats as binary is not scanned for markers or account names, and a pure rename is not checked for a revision bump.
- The usernames come from the running account; other accounts' names are not known to it.
- No review is dispatched through this script yet (dispatch seam owed, follow-up `CON-PENDING-PRECHK-DISPATCH-SEAM`, placeholder id, not yet filed); status stays PROVISIONAL.

## Known follow-ups (placeholder ids, not yet filed in a tracker)

- `CON-PENDING-PRECHK-ENV-IDENTITY`: identity environment variables such as `GIT_AUTHOR_EMAIL` are not unset (the needle can go BLIND, which fails safe).
- `CON-PENDING-PRECHK-HOME-SLASH`: a HOME with a trailing slash is not matched by rule e3.
- `CON-PENDING-PRECHK-REV-DIGITS`: a revision written in non-ASCII digits reaches the integer comparison.
- `CON-PENDING-PRECHK-REGEX-LOCKSTEP`: the id and placeholder regexps are copied from `land_vehicle.sh` without a lockstep test.
- `CON-PENDING-PRECHK-UNKNOWN-ARG-REDACT`: the unknown-argument echo and the cleanup warning are not redacted.
- `CON-PENDING-PRECHK-PRIVATE-ENGINE-NAMES`: check d depends on private names of `doc_header_scaffold.py`.
- `CON-PENDING-EXTRACTED-TOOL-GLOB`: widen the default test glob of `cm_extracted_tool_documented_and_tested.sh` to `tests/*/*.sh` as its own item, with a mutation-test case and a ratchet.
