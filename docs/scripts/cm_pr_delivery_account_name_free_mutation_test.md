# cm_pr_delivery_account_name_free_mutation_test.sh — the §1.1 proof that no reviewer or assignee account name is stored in the corpus, past every disguise the normaliser undoes

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:52:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The four case classes](#the-four-case-classes)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_pr_delivery_account_name_free.sh` (`CM-PR-DELIVERY-ACCOUNT-NAME-FREE`,
§11.4.297). The gate asserts no operator account name is stored anywhere in the governance corpus — the
§11.4.297 decoupling rule that reviewer and assignee accounts are project DATA, never constitution text.

The fixture layout is the honest part: the test copies the corpus into `<tmp>/consumer/constitution`
next to a **fixture** consumer configuration `<tmp>/consumer/config/delivery.conf` whose reviewer list
holds two **fixture** accounts. No real account name is stored in this file, so the test itself obeys the
rule it enforces.

### The four case classes

| Class | Examples | Required |
| --- | --- | --- |
| GREEN control | the unmodified copy with the fixture consumer | `0` |
| golden-FALSE | a longer account name that **contains** a fixture account; a fixture account in a file outside the corpus; a NUL byte in a file outside the corpus; an empty assignee list; a changed file outside the corpus without `--changed-since`; and the two audit-3 `B2` confusables — a serial of `0`s and `1`s under an account of `l`s and `o`s, and a rule of bars under an account of `l`s | must still PASS (§11.4.201(1)) |
| RED | a fixture account written into **each corpus file class** (canon block, each of the four mirrors, group file, progressive rule file, index, rules manifest, changelog, readme, owed-gates page, the three registries, each pull-request and release-gate file, the generated propagation gates, the hub test, the post-update hook, the suite manifest, the anchor library and its test, a guide), a case variant, each disguise the normaliser undoes (Cyrillic and Greek look-alikes, a Cyrillic io, a lunate sigma, a zero-width space, a soft hyphen, a Hangul filler, a halfwidth Hangul filler, a Braille blank, full-width letters, a combining mark, non-breaking hyphens), each disguise the **skeleton** form undoes (a vertical bar for `1`, a long s for `f`, a `1` for `i`, a `0` for `o`, digits after a hyphen), plus an assignee account, an account given only by `--forbid-login`, a file named by `--changed-since` (changed / untracked / committed after the base) and an `@`-mention in a mirror block | `1`, **naming the file** |
| SKIP / BLIND | no consumer data at all → `3`; a configuration without the reviewer key, an empty reviewer list (bare or comment-only), a malformed reviewer or assignee value, a missing configuration file, a corpus file with a NUL byte | `3` / `2` — never `0` |

The confusable cases are the substance. A homoglyph check that only handles Cyrillic `а` misses a
zero-width space, a soft hyphen, a Braille blank, or a **skeleton** substitution (`1` for `i`). Each of
those is a separate way to store a real name in a file that reads as account-free.

## Prerequisites

`bash`, `python3`, `mktemp -d`, the corpus, and the gate. The gate is driven through the fixture
consumer directory, so no real account is needed.

## Usage examples

```bash
bash scripts/gates/cm_pr_delivery_account_name_free_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case behaved (GREEN pass, all RED cases exited `1` naming the file, all SKIP/BLIND cases produced `3`/`2`) |
| `1` | `FAIL: at least one case misbehaved or one gate mutant survived` |
| `-` | this test defines `0`/`1`; the **gate** uses `0`/`1`/`2`/`3` (SKIP `3` for no consumer data, BLIND `2`) |

**Finding — no environment code on the test itself.** A missing corpus or an unusable temp root lands on
`1`, the same line as "the account-name rule is broken". Reported to the conductor as part of the
`0`/`1`-only family.

## What a FAIL means, and the top three causes

1. **A homoglyph or skeleton case survived** — a real account name is stored under a confusable form. This
   is a §11.4.297 decoupling violation and, because account names identify a person, also a privacy
   finding.
2. **The `--changed-since` cases survived** — the incremental path is unchecked while the full sweep
   passes, so the rule holds only on the runs nobody uses in CI.
3. **The no-consumer-data case returned `0`** — an unmeasurable run reads as compliant (§11.4.201(6)).

## Related scripts

- `scripts/gates/cm_pr_delivery_account_name_free.sh` — the gate.
- `scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh` — the anchor-wiring sibling that also cites this gate.
- `Constitution.md` §1.1, §11.4.297, §11.4.201(1)(6), §11.4.35.

## Last verified

2026-12-05T04:52:00Z — read directly from
`scripts/gates/cm_pr_delivery_account_name_free_mutation_test.sh` (lines 1–40 and the tail). Not executed here.
