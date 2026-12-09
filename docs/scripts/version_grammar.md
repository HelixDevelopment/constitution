# version_grammar.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-10 |
| Last modified | 2026-12-10T00:00:00Z |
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

## Usage examples

```bash
python3 scripts/release/version_grammar.py parse 74-pre-1          # prints: pre
python3 scripts/release/version_grammar.py next 74-pre-1           # prints: 74
python3 scripts/release/version_grammar.py code 74                 # prints a derived integer
git tag -l 'helixconstitution-v[0-9]*' | python3 scripts/release/version_grammar.py newest helixconstitution-v
git tag -l 'helixconstitution-v[0-9]*' | python3 scripts/release/version_grammar.py sort helixconstitution-v
git tag -l 'helixconstitution-v[0-9]*' | python3 scripts/release/version_grammar.py check-explicit helixconstitution-v helixconstitution-v74-pre-2
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | ok (ignored prefixed tags are listed on stderr) |
| 1 | refused by a rule (reason on stderr) |
| 2 | usage |
| 3 | outside the version-code domain |

## Edge cases

- `74` and `74.0`, or `-dev-0.1` and `-dev-0.1.0`, are two spellings of one id: refused.
- One release carrying both `-dev-` and `-pre-` ids is refused (order undecided). Today the refusal covers the
  whole tag history, even for old ids that cannot affect the newest one; there is no recovery other than
  tagging nothing further under that release line. Narrowing it is an owed follow-up (review finding F2).
- A prefixed tag outside the grammar (`v74-rc1`, `v74.01`) is ignored and printed. An explicit `--tag` inside the
  prefix that is outside the grammar is REFUSED by the engine (exit 2); the earlier engine accepted any explicit
  tag. Consumers with another scheme under the same prefix lose that release path.
- `N` restarts at 1 for each release. The next id after `REL-pre-N` is `REL`: both are INTERPRETATION, awaiting
  operator confirmation.

## Related scripts

`scripts/release/release_all.sh` (`docs/scripts/release_all.md`), `tests/release/test_release_pre_grammar.sh`,
`tests/release/test_release_pre_grammar_mutants.sh`.
