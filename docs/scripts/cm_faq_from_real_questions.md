# cm_faq_from_real_questions.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T23:48:26Z |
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
`CM-FAQ-FROM-REAL-QUESTIONS` for **§11.4.257(c)** — every component's FAQ is properly created **from real
operator / QA / end-user questions**, never invented.

The gate reads a **consumer-owned FAQ manifest** (DATA per §11.4.28 / §11.4.35 — this project-agnostic
constitution carries **zero** project literals) and asserts four things per declared component FAQ:

| Id | Asserts |
| --- | --- |
| (a) | the FAQ document **exists**, is non-empty, and is not marked incomplete — via the shared `lib_doc_manifest.sh` target check, same `MISSING`/`EMPTY`/`INCOMPLETE`/`OK` vocabulary as the manual and guide gates |
| (b) | the FAQ contains **at least one** `Source: <id>` citation — an FAQ answering zero cited real questions is not "derived from real questions", it is invented |
| (c) | **every** `Source: <id>` citation resolves to a real `[<id>]`-bracketed entry in the component's declared real-question **corpus** file — an unresolvable citation is a **fabricated source** and FAILs |
| (d) | the corpus file itself exists and is non-empty — an FAQ cannot be "from real questions" if there is no real-question record to derive it from |

**Honest boundary (§11.4.6).** This gate proves every answered question **traces to a real captured question**
and that at least one real question was actually answered. It does **not** judge whether the answer text is
correct — semantic correctness stays §11.4.257's stated boundary plus §11.4.99 / §11.4.194 review territory.

## Prerequisites
- `bash`, `grep`.
- `scripts/gates/lib_doc_manifest.sh`. Absent → BLIND.
- A manifest at `--manifest` (default `docs/faq/MANIFEST.tsv`): TSV, `#` comments and blank lines ignored.

## Usage examples
```bash
# the standard invocation, root = $CONSUMER_ROOT or "."
bash scripts/gates/cm_faq_from_real_questions.sh

# explicit project root
bash scripts/gates/cm_faq_from_real_questions.sh --root /path/to/project

# a non-default FAQ manifest
bash scripts/gates/cm_faq_from_real_questions.sh --root . --manifest docs/faq/MANIFEST.tsv
```
Flags: `--root <dir>`, `--manifest <path>`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every declared FAQ exists, cites at least one real question, has all citations resolve, and has a non-empty corpus. |
| `1` | At least one FAQ FAILed — missing/empty/incomplete, zero citations, an unresolvable citation, or a missing/empty corpus. |
| `2` | **BLIND** — the project root or `lib_doc_manifest.sh` could not be read. |
| `3` | **SKIP** — zero components declared, so there was no subject to judge. Never a PASS (§11.4.3, §11.4.201(6)). |

Keep BLIND, SKIP, FAIL and PASS apart here: **exit 1 on a fabricated citation is the gate working** — the FAQ
claims a source that does not exist in the corpus. **Exit 2 means the gate never compared anything**, usually
because the shared manifest library is missing from the checkout; the FAQs themselves are unjudged. **Exit 3
means there was nothing to judge at all** — recorded as an honest SKIP, never promoted to a green PASS.

## Edge cases
- **A citation that does not resolve is worse than no citation.** Shape (b) alone would accept a single
  real-looking `Source:` line; (c) is what makes the claim checkable.
- **One resolvable citation is enough for (b) but not for (c).** Every citation must resolve; only one needs to
  exist.
- **The corpus must be non-empty (d).** An empty corpus with a cited FAQ means the citation cannot possibly
  have resolved — the two checks agree by construction, and (d) makes the failure legible.
- **A manifest with no rows passes vacuously.** Read the row count in the output; "all 0 declared" is not
  evidence of coverage.
- **Honest scope (§11.4.6).** Reachability of the *content* is not asserted here — that is the guide/manual
  trio's job (`cm_guide_per_user_workflow.sh`, `cm_user_manual_per_component.sh`) plus §11.4.212.

## Internal behaviour
Resolves `root` (BLIND 2), locates `lib_doc_manifest.sh` (BLIND 2), reads the manifest rows, and per row applies
the shared target check, then greps the FAQ for `Source:` citations and the corpus for `[<id>]` entries,
intersecting the two sets. Each FAQ prints an OK/FAIL line naming the specific deficiency; the summary names
every failing component. Read-only.

## Related scripts
- `scripts/gates/lib_doc_manifest.sh` — the shared manifest reader / target checker.
- `scripts/gates/cm_faq_from_real_questions_mutation_test.sh` — the paired §1.1 mutation test; it plants a
  fabricated `Source:` and proves the gate flips to exit 1.
- `scripts/gates/cm_guide_per_user_workflow.sh` and `scripts/gates/cm_user_manual_per_component.sh` — the other
  two legs of §11.4.257's manual + guide + FAQ trio.

## Last verified
2026-12-04 — the four assertions, honest boundary, flags and exit contract read from
`scripts/gates/cm_faq_from_real_questions.sh` (187 lines) in this worktree.
