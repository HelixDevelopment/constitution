# version_grammar.py

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-09 |
| Last modified | 2026-12-20T18:38:55Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

The single implementation of the release version-id grammar, ordering and arithmetic used by
`scripts/release/release_all.sh` (§11.4.151, §11.4.230(F.1), §11.4.235(E.5)). Ids are the part of a tag after the
project prefix: `REL`, `REL-dev-GROUP` or `REL-pre-N`. A pre-release orders before its release;
`git tag --sort=-v:refname` does not know that, which is why this tool exists. The `code` subcommand (a derived,
strictly monotone integer) has no caller in the engine; it is for consumers that need a version code.

Grammar (round 4, review r3 finding F2): `REL` and the `-dev-` group are in the §11.4.235(E.5) **carry form**: the
leftmost position is `0` or has no leading zero and may grow; every other position is ONE digit `0..9`. So
`73.10`, `1.0.10` and `74-dev-0.0.10` are refused (exit 1), never bumped, exactly as `CM-RELEASE-TAG-CARRY`
FAILs them. Tool-only rules, stricter than the gate (one spelling per id): the pre number starts at 1, is one
position, and no position carries a leading zero anywhere (`074-pre-1` is refused; the gate PASSes it because
`074` is neither dotted nor owned). The gate and the tool read ONE shared test-vector table,
`tests/release/version_grammar_vectors.tsv`; `tests/release/test_version_grammar_vectors.sh` checks every row
against both, plus a generated corpus of 3106 ids for the invariant "tool accepts ⇒ gate PASSes, gate FAILs ⇒
tool refuses".

Version-code domain: a release id of 1 to 4 components, the leftmost 0..999 and every other 0..9 (the carry
form); a dev group of 1 to 3 components, the leftmost 0..99 and every other 0..9; a pre-release number 1..999999. Trailing zero components are dropped first, so `74.0.0.0.0` gets the code
of `74`. Order inside one release: every `-dev-` id < every `-pre-` id < the release. Anything outside the domain
is exit 3, never wrapped or truncated. `tests/release/version_code_boundaries.py` generates the whole boundary
table (every position at 0, 1, max-1 and max; every length at and past its limit) and checks order, collisions,
spellings and refusals against its own statement of this domain.

## Usage examples

```bash
python3 scripts/release/version_grammar.py parse 74-pre-1          # prints: pre
python3 scripts/release/version_grammar.py next 74-pre-1           # prints: 74
python3 scripts/release/version_grammar.py code 74                 # prints a derived integer
git tag -l 'helixconstitution-v[0-9]*' | python3 scripts/release/version_grammar.py newest helixconstitution-v
git tag -l 'helixconstitution-v[0-9]*' | python3 scripts/release/version_grammar.py sort helixconstitution-v
git tag -l 'helixconstitution-v[0-9]*' | python3 scripts/release/version_grammar.py check-explicit helixconstitution-v helixconstitution-v74-pre-2
git tag -l 'helixconstitution-v[0-9]*' | python3 scripts/release/version_grammar.py prev helixconstitution-v helixconstitution-v74
# prints the grammar tag immediately BEFORE v74 (v75 is never chosen); nothing when v74 is the oldest
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | ok (ignored prefixed tags are listed on stderr) |
| 1 | refused by a rule (reason on stderr) |
| 2 | usage |
| 3 | outside the version-code domain |

## Edge cases

- `74` and `74.0`, `-dev-0.1` and `-dev-0.1.0`, or `74-pre-1` and `74.0-pre-1`, are two spellings of one id:
  refused by `newest`/`sort` (exit 1), and an explicit second spelling is refused by `check-explicit` as the same
  id. `-dev-` and `-pre-` ids of one release are refused even when they spell the release differently
  (`74-dev-0.0.3` with `74.0-pre-1`).
- One release carrying both `-dev-` and `-pre-` ids is refused (order undecided). Today the refusal covers the
  whole tag history, even for old ids that cannot affect the newest one; there is no recovery other than
  tagging nothing further under that release line. Narrowing it is an owed follow-up (review finding F2).
- A prefixed tag outside the grammar (`v74-rc1`, `v74.01`) is ignored and printed when it is read.
- An explicit tag that BEGINS with the prefix is inside the release line and must be a grammar id:
  `helixconstitution-v74-rc1`, `helixconstitution-vnext` and `helixconstitution-v-pre-1` are all refused by
  `check-explicit` (exit 1; the engine exits 2). The reason: the engine reads back only `<prefix>[0-9]*` tags,
  so a tag such as `helixconstitution-vnext` would be created and then never seen again. A tag that does not
  begin with the prefix (`other-line-1.0`) is foreign and is not checked. The earlier engine accepted any
  explicit tag; consumers with another scheme under the same prefix lose that release path.
- `N` restarts at 1 for each release: PENDING operator decision (tracked as CON-PENDING-PRE-N-RESTART). §11.4.230(F.1) forbids
  the `-dev-` counter to restart at a release boundary and §11.4.151 says "never reset"; that the release
  component orders first is true of both counters, so it does not justify restarting one and not the other.
  The next id after `REL-pre-N` being `REL` is INTERPRETATION too (CON-PENDING-PRE-N-TO-FINAL; a relayed conductor note of
  2026-12-09, "tag helixconstitution-v74, next cycle v75", may already confirm it: UNCONFIRMED).
- The grammar admits releasing `v75` (or `v75-pre-1`) while `v74` exists only as pre-releases, leaving an orphan
  pre-release line: allowed by the grammar text, listed as follow-up F7 in
  `docs/findings/release_tag_readers_unfiled_2026-12-15.md` next to the operator decisions above.
- An id is matched in full (`fullmatch`): a trailing newline is not part of an id and is refused (review r1 F4).

## Related scripts

`scripts/release/release_all.sh` (`docs/scripts/release_all.md`), `tests/release/test_release_pre_grammar.sh`,
`tests/release/test_release_pre_grammar_mutants.sh`.
