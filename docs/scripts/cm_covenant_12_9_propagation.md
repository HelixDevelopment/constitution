# cm_covenant_12_9_propagation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T15:17:11Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Enforces that the **DISK axis of §12 travels whole** into the governance carriers
(`CM-COVENANT-12-9-PROPAGATION`).

**Why it exists.** §12 bounds four independent host-exhaustion axes: §12.6 memory, §12.11 build parallelism,
§12.12 threads — and §12.9 DISK. A carrier (an `AGENTS.md`, `CLAUDE.md`, `QWEN.md` or `GEMINI.md`) that
enumerates the first three but omits §12.9 is propagating an **incomplete axis list**: an agent that reads only
that carrier will check memory, threads and parallelism and will never check disk. That is precisely the shape
of the 2026-12-03 incident recorded in the §12.9 anchor, where the host root filesystem filled to 100%
(893 MB free) because nothing measured free space before writing and nothing in the axis list told an agent
to. A carrier that claims to enumerate the exhaustion axes and silently drops one is worse than one that never
mentions them, because it reads as complete.

**Why a separate gate instead of the `11.4` wrapper family.** This gate is deliberately **NOT** part of the
`covenant_propagation_wrappers_generate.sh` family. That generator hardcodes an `11.4.` anchor prefix, so
rendering a §12 anchor through it would emit a malformed `cm_covenant_114_12.9_propagation.sh` (measured
2026-12-04). §12 is a different section with a different rule shape, so this gate states its own — small —
rule rather than bending the generator.

**Development history worth knowing (FACT).** The first version of this gate had its `"no carrier"`
early-return placed **before** the canon-failure check, so on a tree with no §12.9 block at all it printed the
"nothing for this rule to reach" PASS. The paired mutation test caught it: **two mutations survived** until the
order was corrected. The corrected order is now explicit in the source, with a comment recording the incident.
That episode is the concrete argument for §11.4.227(A) — a gate nobody has watched fail is
indistinguishable from a gate that cannot fail, and two of this gate's own six mutations proved it.

## Prerequisites
- `bash` and `grep`.
- `Constitution.md` at the root being checked (without it the gate cannot run: exit 2).
- No network, no privileges, no writes: the gate is entirely read-only.

## Usage examples
```bash
# the release-gating check, default root = the repository this script lives in
bash scripts/gates/cm_covenant_12_9_propagation.sh
# → exit 0

# same check, terse
bash scripts/gates/cm_covenant_12_9_propagation.sh --quiet
# → exit 0

# check a different checkout
bash scripts/gates/cm_covenant_12_9_propagation.sh --root /path/to/repo --quiet
# → exit 0 on a compliant tree, 1 on a violation, 2 if /path/to/repo has no Constitution.md

# print the in-source documentation block
bash scripts/gates/cm_covenant_12_9_propagation.sh --help
# → exit 0
```
Exit codes: `0` PASS, `1` FAIL (at least one assertion failed), `2` configuration error — the gate could not
run at all (no `Constitution.md` under the root, or an unknown argument).

`--quiet` suppresses only the `say()` narration lines. `FAIL` lines are always written to stderr.

## Edge cases
- **No `Constitution.md` under `--root`** → exit `2` with `no Constitution.md under <root>`. No guessed root,
  no vacuous PASS.
- **§12.9 has no normative block in the canon** → FAIL, `the anchor other documents cite does not exist`.
  This verdict is reached **regardless of how many carriers exist** — the ordering that matters, see the
  Overview.
- **§12.9 block-start occurs more than once** → FAIL, naming the count (duplicated anchor text).
- **A carrier file is absent** → an honest `skip (absent): <file>` narration line, never a failure. A carrier
  that does not exist cannot be an incomplete axis list.
- **A carrier exists but does not enumerate all three of §12.6, §12.11 and §12.12** → the carrier is **not
  reached** by this rule. It is counted as a skip and narrated as `not a carrier for this rule`. This is the
  §11.4.201(1) false-positive guard: the rule only binds documents that claim the axis list, and refusing an
  unrelated document would be a FAIL-bluff.
- **No carrier is reached at all, and the canon is intact** → PASS with the explicit
  `nothing for this rule to reach` wording and the skip count, so the reader can tell "checked and clean" apart
  from "there was nothing to check".
- **An unknown argument** → exit `2` with `unknown argument <arg>`.

## Internal behaviour
1. Resolves `ROOT` from its own location (`../..` from `scripts/gates/`), then lets `--root` override it, and
   requires `Constitution.md` under it.
2. Counts block-starts of `§12.9` in `Constitution.md` with `grep -c '^### §12\.9 '` and requires **exactly
   one**; zero and greater-than-one produce different FAIL messages.
3. Iterates the four carrier names `AGENTS.md`, `CLAUDE.md`, `QWEN.md`, `GEMINI.md` in that fixed order. A
   missing file is narrated as a skip and ignored.
4. For each present carrier, tests four independent substrings — `§12.6`, `§12.11`, `§12.12` and `§12.9` —
   with `grep -q`.
5. If all three of §12.6, §12.11 and §12.12 are present, the file **is** a carrier for this rule: it either
   propagates §12.9 (narrated) or FAILs with `enumerates §12.6/§12.11/§12.12 but NEVER mentions §12.9 — the
   DISK axis is missing from it`.
6. Any other combination is counted as a skip and narrated as not applicable.
7. Checks the accumulated failure flag **after** the canon check and **before** the no-carrier shortcut, so a
   broken canon can never be masked by the absence of carriers.
8. Prints the verdict: the FAIL line and exit `1`; or, when no carrier was reached, the `nothing for this rule
   to reach` PASS with the skip count; or the normal PASS with the carrier and skip counts.

## Related scripts
- `scripts/gates/cm_covenant_12_9_propagation_mutation_test.sh` — the §1.1 paired mutation test: six cases,
  including the two that caught the ordering defect described above.
- `scripts/gates/cm_storage_floor_and_scratch_budget.sh` — the sibling §12.9 gate that proves the mechanism
  actually refuses; this gate proves the axis is not dropped from the carriers.
- `scripts/lib/storage_budget.sh` and `docs/scripts/storage_budget.md` — the §12.9 mechanism and its guide.
- `scripts/gates/covenant_propagation_wrappers_generate.sh` — the `11.4`-prefix wrapper generator this gate is
  deliberately outside of, for the reason given in the Overview.
- `Constitution.md` §12.9 — the normative anchor; §12.6, §12.11 and §12.12 are the axes a carrier must not
  list without it.

## Last verified
2026-12-04T15:17:11Z — `bash scripts/gates/cm_covenant_12_9_propagation.sh` → exit 0, final line:

```text
CM-COVENANT-12-9-PROPAGATION: PASS — 4 carrier(s) propagate the §12.9 axis (0 not applicable).
```

Paired mutation test in the same run: `bash scripts/gates/cm_covenant_12_9_propagation_mutation_test.sh` →
`total: PASS=6 FAIL=0` (golden-GOOD, carrier omitting §12.9, the same carrier passing once it mentions §12.9,
canon block removed, canon block duplicated, and an unrelated carrier not being refused).
