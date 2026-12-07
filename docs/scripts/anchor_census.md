# mechanical/anchor_census.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Counts governance anchors across N carrier files, verifies that each anchor id opens **exactly one block per
carrier**, and verifies that the carriers hold the **same anchor set**. It is the mechanical form of the lockstep
check (§11.4.157) and the exactly-once check (§11.4.227(B)), both of which are pure counting: extract declared ids,
sort, hash, compare.

The distinction the tool is built on: a carrier **cites** far more anchors than it **declares**. Counting bare
occurrences of an id conflates "this file defines §11.4.N" with "this file mentions §11.4.N in passing", so the
census keys on the shapes that **open a block**, not on mentions:

| Default opener form | Example |
| --- | --- |
| `^### §11.4.N …` | the canonical constitution heading |
| `^\*\*§11.4.N …` | a consumer-carrier bolded opener |
| `^- §11.4.N …` | the bullet compact-summary form |

Override with `--opener-re` for a corpus whose block shape differs.

## Prerequisites
- `bash`, `grep`, `sort`, `comm`, `md5sum`, `awk`.
- Two or more readable carrier files for a cross-carrier comparison (one file is a **census only** — it still
  reports duplicates, but there is nothing to compare sets against).

## Usage examples
```bash
# census + exactly-once + set equality across the three governance carriers
bash scripts/mechanical/anchor_census.sh Constitution.md AGENTS.md CLAUDE.md

# single carrier: exactly-once only, no set comparison
bash scripts/mechanical/anchor_census.sh Constitution.md

# prove the instrument can see, and restrict to the heading form only
bash scripts/mechanical/anchor_census.sh \
  --opener-re '^### §11\.4\.[0-9]+' --control-needle 11.4.1 \
  --quiet Constitution.md AGENTS.md
```

Flags: `--opener-re ERE` (default `^(### §|\*\*§|- §)11\.4\.[0-9]+`), `--id-re ERE` (default `11\.4\.[0-9]+`),
`--control-needle ID`, `--quiet`. Positional arguments are the carriers; they are the only positional input.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | the census ran; every carrier holds the same set and no id opens two blocks in a carrier |
| `1` | a **finding** — sets differ (`SET-DRIFT`) or an id opens more than one block (`DUPLICATE-OPENER`) |
| `2` | **could not run** — missing/unreadable carrier, no carriers, zero anchors in a carrier, or a control needle that does not open a block |

`1` and `2` are different facts. "The sets differ" is a result; "the pattern matched nothing" is a broken
instrument. Collapsing them would make a drifted regex look like a clean census.

## Edge cases
- **The false-null is the tool's reason to exist.** A census that silently matches nothing reports "0 anchors in
  every carrier, all sets identical" — a perfect, meaningless green. So **zero anchors in ANY carrier is exit 2**,
  never a pass, and `--control-needle ID` names an id that must open a block in **every** carrier.
- **The default opener set is deliberately broad, and it will report duplicates on `Constitution.md`.** Measured
  2026-12-05: `--quiet Constitution.md` on the default pattern returns exit `1` with 44 `DUPLICATE-OPENER` ids
  (`11.4.1`, `11.4.3`, `11.4.6`, …), because the `- §11.4.N` bullet form is used *inside* compact-summary blocks
  as well as at block starts. That is the instrument behaving as specified, not a defect: for the governance
  carriers use `--opener-re '^### §11\.[0-9]+\.[0-9]+'` when you want heading-only semantics.
- **With the heading-only pattern the real duplicate is `11.4.10`.** Measured 2026-12-05 over
  `Constitution.md AGENTS.md CLAUDE.md`: `DUPLICATE-OPENER Constitution.md: 11.4.10` plus a `SET-DRIFT` block — an
  anchor number heading two mandates, exactly the §11.4.227(B) collision class.
- **A control needle that exists as a *mention* but not as an *opener* is exit 2**, and the message says so
  ("does not open a block in … — the census cannot see what it is meant to see"). Measured 2026-12-05:
  `--control-needle 11.4.1 Constitution.md AGENTS.md` → `AGENTS.md` has no `### §11.4.1` opener.
- The id is extracted **from the opener match**, not from the whole line, so a heading that cites other anchors
  later in the same line does not inflate the set.

## Internal behaviour
1. For each carrier: `grep -oE "$OPENER_RE"` then `grep -oE "$ID_RE"` into a per-carrier id file (both under
   `LC_ALL=C`, so bracket ranges and collation cannot shift under the ambient locale).
2. Exactly-once: duplicate ids within the carrier are printed as `DUPLICATE-OPENER <carrier>: <ids>`, collected
   into the findings count.
3. Control needle: the id must appear in that carrier's opener-derived id list, else `mech_die` → exit 2.
4. Cross-carrier: the first carrier's set is the reference; every later carrier is diffed against it
   (`comm`-style) and each divergence is printed as a `SET-DRIFT` pair with `only-in <carrier>: <id>` lines.
5. A per-carrier `SET_HASH` (md5 of the sorted id list) is printed so a reader can compare carriers by eye.
6. It renders **no verdict about correctness** (§11.4.274(d)): whether an id *should* be in a carrier, whether a
   duplicate is a mistake or a deliberate re-mint, and what a drift means for a release are all the reader's calls.

## Related scripts
- `scripts/mechanical/census_query.sh` — the general control-needled census (carries the **negative** needle;
  this tool's needle only proves the instrument can see, not that it is not over-matching).
- `scripts/mechanical/lib/mech_common.sh` — `mech_die`, `mech_log`, the shared exit-code vocabulary.
- `scripts/mechanical/tests/test_anchor_census.sh` — the suite, including the dedicated false-null case.
- `Constitution.md` §11.4.157, §11.4.227(B), §11.4.273, §11.4.274 — the anchors.
- `scripts/mechanical/README.md` § "anchor_census.sh" — the prose companion.

## Last verified
2026-12-05T09:00:00Z — `bash scripts/mechanical/anchor_census.sh` with no arguments → exit `2`; with
`--quiet Constitution.md` (default pattern) → exit `1`, `44` `DUPLICATE-OPENER` ids; with
`--opener-re '^### §11\.4\.[0-9]+' --quiet Constitution.md AGENTS.md CLAUDE.md` → exit `1`,
`DUPLICATE-OPENER Constitution.md: 11.4.10` and a `SET-DRIFT` block listing the compact-summary-only ids. Both
findings are real properties of the corpus, not instrument artefacts.
