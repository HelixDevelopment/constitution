# cm_core_scripts_project_literal_free_mutation_test.sh — the §1.1 proof that the constitution layer carries no consumer literal

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:12:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Scope is a declared guard set, not a whole-tree sweep](#scope-is-a-declared-guard-set-not-a-whole-tree-sweep)
  - [The literal class is a run-time alternation, not a hand-written list](#the-literal-class-is-a-run-time-alternation-not-a-hand-written-list)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The regression guard for the constitution-side half of `CM-OWNED-SUBMODULE-DECOUPLING`
(§11.4.28(B)/§11.4.35) and `CM-CRED-SCAN-LIB-SELF-VALIDATED` invariant 4. Constitution logic is
consumed by every project, so **no consumer project literal may appear in it**.

Two things make this file worth reading rather than skimming.

### Scope is a declared guard set, not a whole-tree sweep

`GUARD SET` = every constitution script the 2026-10-14 pre-build remedy batch genericised, plus
(round-4 review `N9b`) every other file that batch added or changed — **except** three whose fixture
data pre-dates the batch and still carries members of the class on purpose: this test itself (built
from fragments), the credential-scan suite (an org-name and key-alias fixture),
`test_dispatch_stamp.sh` and the dangerous-combination mutation test (tracker-id fixture data). The
header states the honest boundary explicitly: the wider tree still carries members of the class, and
that backlog belongs to the consumer's `CM-OWNED-SUBMODULE-DECOUPLING` gate (§11.4.6).

### The literal class is a run-time alternation, not a hand-written list

`WIDE_RE` is built as `(C1)|(C2)|…|EXTRAS` where the `Ci` are the consumer's **own** regexes read at
test time and `EXTRAS` covers what they miss. Two review rounds shaped this:

- `N3` — `(A|B|C)-\d+` and `A-\d+` escaped a previous hand-written class.
- `N10` — the **bare word alone** (a person's name, a cash-machine word in prose) is deliberately
  **not** a member; matching it was a false-refusal risk (§11.4.201(1)), and case `N0` holds that
  line.

Because every `Ci` is a member of the alternation, `WIDE_RE` matches every line any `Ci` matches and
more, applied with `-i`. That superset property is checked by construction in `S2` and empirically in
`S1`, with **needles generated from each `Ci`** (one per top-level alternative), each first verified
against `Ci` itself — so a needle the generator got wrong is reported as **BLIND**, never as a pass.

## Prerequisites

`bash`, `grep`, the guard-set files. Consumer data comes from (§11.4.35) `--consumer-source FILE:VAR`
(repeatable), `CORE_LITERAL_CONSUMER_SOURCES` (space-separated `FILE:VAR`) and
`<ROOT>/../config/core_literal_consumer_sources.tsv`; extra tokens from
`<ROOT>/../config/core_literal_consumer_tokens.tsv` or `--consumer-tokens FILE` (repeatable). With
**no** source at all (the constitution checked out on its own) the built-in mirror is used and the
output says so.

## Usage examples

```bash
bash scripts/gates/cm_core_scripts_project_literal_free_mutation_test.sh
bash scripts/gates/cm_core_scripts_project_literal_free_mutation_test.sh \
    --root . --consumer-source ../config/literals.sh:CORE_LITERAL_RE --consumer-tokens ../config/tokens.tsv
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `CORE-SCRIPTS-LITERAL-FREE: PASS` — all checks and all eleven mutations passed |
| `1` | `CORE-SCRIPTS-LITERAL-FREE: FAIL` — any check failed |
| `-` | **no environment/BLIND code** |

A `VAR='<ERE>'` that does not occur exactly once in `FILE`, an unreadable source, or an invalid ERE is
reported as **BLIND** — as a printed FAIL, not as an exit code. `SUMMARY pass=<n> fail=<n>` precedes
the verdict.

## What a FAIL means, and the top three causes

1. **`M1`–`M11` SURVIVED** — a re-injected literal was not caught, so the class has a hole. Since the
   needles are generated from the consumer's own regexes, a survivor usually means the *consumer data*
   is wrong, not the sweep.
2. **`S1`/`S2` failed** — the superset construction broke, so the generated needles no longer prove the
   alternation covers its own members.
3. **`MC` consumer-needle SURVIVED** — a consumer-supplied token is not reaching the scan. Every
   downstream project's serials and host names are then unchecked.

## Related scripts

- `scripts/gates/cm_core_scripts_project_literal_free.sh` — the gate.
- `scripts/gates/cm_canonical_root_clarity_mutation_test.sh` — the sibling §11.4.35 direction check.
- `config/core_literal_consumer_sources.tsv`, `config/core_literal_consumer_tokens.tsv` — the consumer DATA.
- `Constitution.md` §11.4.28(B), §11.4.35, §11.4.201(1), §11.4.6.

## Last verified

2026-12-05T04:12:00Z — read directly from
`scripts/gates/cm_core_scripts_project_literal_free_mutation_test.sh` (lines 1–60 and the tail). Not executed here.
