# `pre_review_checklist.sh` — user guide

**Revision:** 2
**Last modified:** 2026-12-19T14:14:43Z

## Purpose

`scripts/review/pre_review_checklist.sh` is the mechanical pre-review gate of review protocol v2 (§11.4.276(H), addition A1). An author runs it over `base..head` before requesting any independent review, so the reviewer's round is not spent on mechanics. It proves only the mechanical properties below; it is not a review and says nothing about correctness.

## Usage

```
scripts/review/pre_review_checklist.sh --base REF [--head REF] [--repo DIR] [--key KEY]
    [--placeholder-re ERE] [--manifest FILE] [--no-needle]
```

Exit 0 PASS, 1 FAIL, 2 BLIND (cannot determine; usage errors too). BLIND wins over FAIL. Output is machine readable: `CHECK <id> PASS|FAIL|BLIND|SKIP`, `FAIL <id> <where> <reason>`, `BLIND <id> <reason>`, `VERDICT: ...`.

## Checks

| id | what it proves |
| --- | --- |
| a-email | every commit has a non-empty author email |
| b-trailer | each non-merge commit ends in a trailer block after a blank line, with exactly one `Roadmap-Item:` (id or placeholder, same regexps as `scripts/release/land_vehicle.sh`, default key `CON`) directly above `Co-Authored-By:` |
| c-unfiled | no upper-case unfiled-placeholder word in added lines or commit messages |
| d-docrev | changed `docs/**/*.md` carry a header (delegated by reference to `scripts/testing/doc_header_scaffold.py --check` on a temp tree holding only the changed docs) and a Revision greater than at the merge base |
| e-userpath | no `/home/<U>`, `/Users/<U>` or `$HOME` value in added lines or messages; `<U>` is read at run time and never printed |
| f-conflict | no conflict markers in added lines (a separator line counts only in a file that also has an angle marker) |
| g-manifest | with `--manifest FILE`, changed paths outside it fail (bash globs, `*` crosses `/`, trailing `/` is a directory prefix, `#` comments) |

## BLIND conditions

Not a repository, unresolvable refs, empty range, git failure, unreadable manifest, python3 or the header engine missing while docs changed, and any control-needle failure. An unmeasured tree is never reported clean.

## Control needle

Before each real run a throwaway repository (mktemp, removed with `safe_rm_rf`) receives one known-good commit and one known-bad commit per check. Every check must PASS on the good one and FAIL on the bad one, otherwise the whole run is BLIND. `--no-needle` skips this and exists for the test suite only.

## Tests

`tests/review/test_pre_review_checklist.sh` runs real-git scenarios and 13 paired mutants (`tests/review/mutants/M*.sed`, replayable sed scripts applied to a copy of the script); each mutant must be killed by a scenario or by the needle.

## Limits

Merge commits are exempt from the trailer check. The trailer rule covers the last paragraph only. Header presence for check d depends on the header engine's own scope rules.
