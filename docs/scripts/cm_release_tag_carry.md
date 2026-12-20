# cm_release_tag_carry.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-15T13:30:00Z |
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
1. Resolves the prefix (`--prefix` else `$HELIX_RELEASE_PREFIX`); neither ⇒ exit `2`. A prefix with a character
   outside `[A-Za-z0-9_]` ⇒ exit `2`.
2. Requires exactly one tag source; neither, or both, ⇒ exit `2`.
3. A declared exemption (`--exempt-decision-ref`) ⇒ `VERDICT: SKIP`, exit `4`, before any tag is read.
4. Loads the tags (`git tag -l '<P>-*'`, or the file without blank and `#` lines) and keeps only the names that
   start with `<P>-`. None left ⇒ `VERDICT: SKIP`, exit `4`.
5. For each tag, the id is the name after `<P>-`, with a `v` marker removed when a digit follows it (`<P>-v074`
   has the id `074`). The id is then checked in this order:
   - **(ii)** two numeric runs joined by a single dash (`[0-9]-[0-9]`) ⇒ one `FAIL` line, and no further rule is
     applied to that tag;
   - **(i)** every dotted numeric group (two or more dot-joined positions, a suffix group included): a leftmost
     position with a leading zero is one `FAIL` line; the first non-leftmost position that is not one digit
     `0..9` is another;
   - **(iii)** the owned group only (the dot-joined positions that end the id after its last dash, or the whole
     id): the first position with a leading zero is one `FAIL` line. An id that ends in a non-numeric suffix
     (`-rc01`, `-beta02`, `-rc.01`, `-build-007x`) has no owned group and is held to (i) and (ii) alone.
6. Prints one `FAIL <tag>: <rule> …` line per violation, then `CHECKED <n> tag(s), <m> violation(s)`, then
   `VERDICT:` and the banner; exits `0`/`1`. `<m>` counts `FAIL` lines, so one tag can add more than one.
   `<n>` counts the tags that reached rules (i) and (iii): a tag refused by (ii) is a violation but is not in
   `<n>` (measured 2026-12-15: 5 tags, one of them refused by (ii), print `CHECKED 4 tag(s), 3 violation(s)`).

## Paired mutation
`scripts/gates/cm_release_tag_carry_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. Each case checks both the exit code and the `VERDICT:` line. The cases are:

- **MUST FAIL (11 fixture files, exit 1):** the operator's own wrong tag `p-1.0.0-dev-0.0.10`, a two-digit middle
  position, a two-digit release position (`p-1.0.10`), a leftmost leading zero, a dash-joined numeric pair, a bad
  tag hidden among good ones, a bad group inside a dotted suffix (`-rc.1.12`), and the (iii) owned-group cases
  `-pre-01`, `-dev-01`, `v074` and `-pre-00`.
- **MUST PASS (13 cases, exit 0):** the carried successor, the ladder `0.0.8 0.0.9 0.1.0`, `0.9.9 → 1.0.0`, a
  growing leftmost position (`p-10.0.0`), `-rc1`, a foreign-prefix tag in the no-carry form (ignored, the
  §11.4.201(1) guard), comment and blank lines, the published pre-release shape (`v73`, `v74-pre-1`, `v74-pre-2`,
  `v74-pre-10`, `v74`, `v74-dev-7`, `v0`, `v75-pre-1`), the four golden-FALSE fixtures of review r3 F1 (`p-1.0.0-rc01`, `p-v74-beta02`, `p-v74-rc.01`,
  `p-v74-build-007x`), and a prefix that itself ends in a digit (`v2`, no false dash join).
- **SKIP (2, exit 4):** no prefixed tag; a declared exemption.
- **ERROR (7, exit 2):** no prefix, no input, both inputs, a missing file, a `--repo` that is not a directory, an
  unknown flag, a prefix with a character outside `[A-Za-z0-9_]`.
- **Real repository (3):** a throwaway git repository with a carried ladder (PASS), the same after a no-carry tag
  is added (FAIL), and the prefix read from `HELIX_RELEASE_PREFIX` (FAIL).
- **Shared table:** every row of `tests/release/version_grammar_vectors.tsv` (the table `version_grammar.py` is
  held to as well) is fed as `p-v<id>` and must give the verdict in its `gate` column; fewer than 30 rows read is a
  failure of the meta-test.
- **Gate mutants (3):** copies of the gate with one rule changed, each of which must give a different exit code
  from the gate on EVERY named fixture: the round-3 every-group leading-zero check restored (killed by the four
  golden-FALSE fixtures), the owned-group check dropped (killed by `-pre-01`, `-dev-01`, `v074`, `-pre-00`), and
  the `v` marker strip dropped (killed by `v074`). An anchor text that is not found exactly once fails the
  meta-test instead of counting as a kill.

The meta-test prints `META: <n> cases, ALL PASS` and exits `0`; the count for the current tree is in
[Last verified](#last-verified). `tests/release/test_version_grammar_vectors.sh` checks the same table, plus a
generated corpus of ids, against both the gate and `version_grammar.py`.

## Related scripts
- `scripts/gates/cm_version_increment_on_deploy.sh` — the ledger-level carry check for the same grammar.
- `scripts/release_tag.sh`, `scripts/release/tag_and_release.sh` — the tag producers that must mint carry-legal ids.
- `scripts/release_prefix.sh` — prefix resolution (`HELIX_RELEASE_PREFIX`).
- `Constitution.md` §11.4.151, §11.4.235(E.5), §11.4.201, §11.4.66 — the anchors.

## Last verified
2026-12-15T13:25:09Z, on the merge of `github/main` `a420d8c7` into `task/release-accept-pre-n` (the gate code is
that of `895eb35d`, reviewed in round 5). Three forms were run:

```text
$ bash scripts/gates/cm_release_tag_carry.sh --prefix CAT            # no tag source
VERDICT: ERROR
CM-RELEASE-TAG-CARRY: give --repo <dir> or --tags-file <file>        # rc=2

$ printf 'CAT-1.0.0\nCAT-1.0.0-dev-0.0.9\nCAT-1.0.0-dev-0.0.10\nCAT-v74-pre-01\nCAT-1.0.0-dev-0.0-9\n' > tags.txt
$ bash scripts/gates/cm_release_tag_carry.sh --prefix CAT --tags-file tags.txt
FAIL CAT-1.0.0-dev-0.0.10: (i) position "10" of group 0.0.10 is not a single digit 0..9 (carry required)
FAIL CAT-v74-pre-01: (iii) owned group 01: position "01" has a leading zero
FAIL CAT-1.0.0-dev-0.0-9: (ii) two numeric runs joined by a single dash (ambiguous owned group)
CHECKED 4 tag(s), 3 violation(s)
VERDICT: FAIL
❌ CM-RELEASE-TAG-CARRY: FAIL — a release tag breaks the decimal-carry grammar (§11.4.151 / §11.4.235(E.5))   # rc=1

$ bash scripts/gates/cm_release_tag_carry.sh --prefix helixconstitution --repo .   # the real tags
CHECKED 18 tag(s), 0 violation(s)
VERDICT: PASS
✅ CM-RELEASE-TAG-CARRY: PASS — every 'helixconstitution-' tag obeys the decimal-carry grammar   # rc=0
```

The repository held 31 tags, 18 of them starting with `helixconstitution-` (including `helixconstitution-v74-pre-1`
and `helixconstitution-v74-pre-2`). The paired-mutation meta-test result on the same tree is recorded in
`docs/qa/release_pre_grammar_2026-12-09/r5/`.
