# cm_protected_regression_spec_gate.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:59:50Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)
- [Honest boundary](#honest-boundary)

## Overview
The `CM-PROTECTED-REGRESSION-SPEC-GATE` gate for **§11.4.248(B)**. A regression test that codifies a
known-broken defect's fix may be tagged `[PROTECTED-SPEC: <ID>]`, naming the workable item it guards
and marking it as a load-bearing guard "whose modification requires elevated review". The discipline
only works if the tag is resolvable, deliberate and actually backed by a required reviewer.

The gate asserts three conditions:
1. **Resolvable** — every tag id matches the declared `<KEY>-NNN` shape and resolves to a tracked
   item recorded in the project's tracker documents (or a per-item `docs/issues/<ID>/` directory);
2. **Deliberate** — tagged test files may not exceed the declared fraction of all test files
   ("blanket tagging voids the discipline");
3. **Reviewed** — a required-reviewer rule (CODEOWNERS, owner-bearing) covers every tagged test path
   and the declared regression path scope.

## Prerequisites
- `bash`, coreutils. Read-only.

## Usage examples
```bash
scripts/gates/cm_protected_regression_spec_gate.sh

# a consumer with a different id key, tracker documents and reviewer file
CM_ITEM_ID_RE='^CON-[0-9]{3,}$' \
CM_ITEM_SOURCES=docs/backlog.md:docs/done.md \
CM_CODEOWNERS_FILE=.gitlab/CODEOWNERS \
  scripts/gates/cm_protected_regression_spec_gate.sh

# a project whose guards live outside tests/
CM_TEST_FILE_RE='(^|/)spec/|_spec\.rb$' scripts/gates/cm_protected_regression_spec_gate.sh
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND (tag extractor blind or over-eager / bad config) ·
`3` SKIP (no tag and no regression path scope: the discipline has nothing to protect — latent, never
a PASS) · `64` usage.

## Edge cases
- **Fixture carriers are excluded** from both the scan and the ratio denominator
  (`CM_PROTECTED_SCAN_EXCLUDE_RE`, default `scripts/gates/`, `fixtures/`, `*_mutation_test.*`). Without
  this the gate's own golden-bad payload — a tag planted on purpose — was read as a live protected
  spec and the gate refused a clean tree. Measured during construction; the exclusion is the fix.
- **An untagged neighbour test** never fires (control needle).
- **A CODEOWNERS rule that does not cover the path**, or one with no owner token, FAILs — a rule
  nobody is designated on grants no elevated review.
- **`docs/issues/<ID>/`** satisfies resolution for the §11.4.55 per-item directory form.
- **No tracker document exists** while tags do: every tag FAILs as unresolvable, which is the honest
  verdict (a guard naming a debt nobody tracks is the bluff the anchor forbids).

## Internal behaviour
Test files are discovered by `CM_TEST_FILE_RE` over the usual source extensions, minus git-ignored
build trees and the fixture-carrier exclusion. The tag regex is `\[PROTECTED-SPEC:[[:space:]]*[^]]+\]`,
certified in both directions before use (it must see a planted tag and must not invent one), so an
empty tag set can be SKIP rather than a silent blindness. The CODEOWNERS matcher implements the common
forms on repo-relative paths: `*`, `dir/`, `dir/*`, `*.ext`, plus bare prefix matching; a rule counts
only when a later field begins with `@`.

## Related scripts
- `cm_flaky_test_quarantine_wired.sh` — §11.4.248(A), the sibling discipline.
- `cm_protected_regression_spec_gate_mutation_test.sh` — the §1.1 paired proof (10/10 GREEN).
- `scripts/gates/lib/issues_item_blocks.py` — the shared item-block extractor other item gates use.

## Last verified date
2026-12-06 — live run SKIP (no tag and no `regression/` subject in this tree: honest latent binding)
and the paired mutation test 10/10 GREEN, covering golden-good, the untagged-neighbour needle, and the
unresolved / malformed / codeowners-absent / uncovered / ownerless / blanket mutations plus a restore.

## Honest boundary
The matcher proves a rule with an OWNER exists for the path; it does not prove the hosting platform
enforces it (§11.4.297(G) — no branch is called protected without the platform's read-back) — and it
does not judge whether the guard actually catches the defect it guards (the §11.4.245 oracle question).
Negation (`!`) and unusually anchored patterns may be read differently from the platform: declared
NOT-CHECKED.
