# cm_release_tag_carry.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-15T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts the **§11.4.151 decimal-carry clause** (grammar owned by **§11.4.235(E.5)**) at the **tag** level: every
release tag of the project's prefix obeys the **positional-digit id grammar**.

- In **every** dotted numeric group of the name, every non-leftmost position is a single digit `0..9`, and the leftmost
  has no leading zero.
- The **owned** group (the dot-joined positions that END the id after its last dash, or the whole id when it has no
  dash; the `v` version marker after the prefix is stripped first) has no leading zero in any position:
  `-pre-01`, `-dev-01`, `-dev-0.01` and `v074` FAIL (§11.4.235(E.5)(iii); review O-2). A single-position owned
  group may grow (`-pre-10`, `-dev-7` PASS).
- A numeric run that is neither in a dotted group nor the owned group is **not** checked for a leading zero:
  canon holds an id that ends in a non-numeric suffix to (i) and (ii) alone. So `p-1.0.0-rc01`, `p-v74-beta02`,
  `p-v74-rc.01` and `p-v74-build-007x` PASS (golden-FALSE fixtures; review r3 finding F1: the round-3 gate
  checked every single-position run and refused them). Round 3 cited (E.5)(iii) for that check; (iii) binds only
  the owned group.
- No two numeric runs are joined by a single dash.

So `<PREFIX>-1.0.0-dev-0.0.9` is followed by `<PREFIX>-1.0.0-dev-0.1.0` and **never** by
`<PREFIX>-1.0.0-dev-0.0.10` (the operator directive of 2026-11-25).

This gate reads the **real** tag names of a repository (or a supplied tag list) and FAILs on any tag of the prefix
that breaks the grammar. It is the tag-level counterpart of the ledger-level `CM-VERSION-DECIMAL-CARRY` check inside
`cm_version_increment_on_deploy.sh`.

**Honest scope (§11.4.6):** it proves no prefixed tag is in the no-carry form. It does **not** prove each tag is the
immediate successor of the previous one, and it **ignores** tags that do not start with `<PREFIX>-` (prefix naming is
§11.4.151's own recommended gate `CM-RELEASE-PREFIX-NAMING`).

## Prerequisites
- `bash`, `awk`, and `git` **only** when `--repo` is used.
- A release prefix: `--prefix <P>` or the `HELIX_RELEASE_PREFIX` environment variable — **one of the two must be
  set**, otherwise exit `2`.
- Exactly one tag source: `--repo <dir>` (runs `git tag -l '<P>-*'`) or `--tags-file <file>` (one tag per line,
  blank/`#` lines ignored).
- Read-only.

## Usage examples
```bash
# read the real tags of a repository
bash scripts/gates/cm_release_tag_carry.sh --prefix CAT --repo /path/to/repo

# read a supplied tag list
bash scripts/gates/cm_release_tag_carry.sh --prefix CAT --tags-file /tmp/tags.txt

# a consumer that declared a non-positional scheme: honest SKIP, never a PASS
bash scripts/gates/cm_release_tag_carry.sh --prefix CAT --repo /path/to/repo \
  --exempt-decision-ref ODG-42

# print the header
bash scripts/gates/cm_release_tag_carry.sh -h
```
Flags: `--prefix`, `--repo`, `--tags-file`, `--exempt-decision-ref`, `-h|--help`. **`--prefix` alone is not enough**
— see Edge cases.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every prefixed tag obeys the grammar. |
| `1` | FAIL — at least one prefixed tag breaks the grammar. |
| `2` | Environment/usage error (no prefix, no tag source, unreadable file). |
| `4` | SKIP — no prefixed tag yet, or a declared exemption. **Never read as PASS.** |

Machine-readable line: `VERDICT: PASS|FAIL|ERROR|SKIP`.

## Edge cases
- **`--prefix` with neither `--repo` nor `--tags-file`** → exit `2`, `VERDICT: ERROR`, with the message
  `give --repo <dir> or --tags-file <file>`. Measured 2026-12-04 — this is the one flag combination users get wrong.
- **No prefixed tag yet** → `VERDICT: SKIP` with exit `4`, never PASS.
- **Declared exemption** (`--exempt-decision-ref`) → `VERDICT: SKIP`, never PASS: a consumer on SemVer/CalVer declares
  the scheme by a recorded operator decision (§11.4.66) and the gate records an honest skip rather than a green.
- **Non-prefixed tags are ignored**, by design.
- **The violation count is printed** before the verdict (`CHECKED <n> tag(s), <m> violation(s)`), so a single bad tag
  among many is identifiable without a second run.

## Internal behaviour
1. Resolves the prefix (`--prefix` else `$HELIX_RELEASE_PREFIX`); neither ⇒ exit `2`.
2. Requires exactly one tag source; neither ⇒ exit `2`.
3. Loads the tags (`git tag -l '<P>-*'` or the file), filtering to the prefix.
4. Applies the positional-digit grammar to every dotted numeric group of each tag.
5. Prints `CHECKED …`, then `VERDICT:` and the banner; exits `0`/`1`/`4`.

## Paired mutation
`scripts/gates/cm_release_tag_carry_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. It feeds a no-carry tag (must FAIL), a correctly carried tag (must PASS) and an unprefixed tag (must be
ignored) — proving the grammar is applied and the prefix boundary is respected.

## Related scripts
- `scripts/gates/cm_version_increment_on_deploy.sh` — the ledger-level carry check for the same grammar.
- `scripts/release_tag.sh`, `scripts/release/tag_and_release.sh` — the tag producers that must mint carry-legal ids.
- `scripts/release_prefix.sh` — prefix resolution (`HELIX_RELEASE_PREFIX`).
- `Constitution.md` §11.4.151, §11.4.235(E.5), §11.4.201, §11.4.66 — the anchors.

## Last verified
2026-12-04T19:33:30Z — both forms run:

```text
$ bash scripts/gates/cm_release_tag_carry.sh --prefix CAT            # no tag source
VERDICT: ERROR
CM-RELEASE-TAG-CARRY: give --repo <dir> or --tags-file <file>        # rc=2

$ printf 'CAT-1.0.0\nCAT-1.0.0-dev-0.0.9\nCAT-1.0.0-dev-0.0.10\n' > /tmp/tags.txt
$ bash scripts/gates/cm_release_tag_carry.sh --prefix CAT --tags-file /tmp/tags.txt
CHECKED 3 tag(s), 1 violation(s)
VERDICT: FAIL
❌ CM-RELEASE-TAG-CARRY: FAIL — a release tag breaks the decimal-carry grammar (§11.4.151 / §11.4.235(E.5))   # rc=1
```
