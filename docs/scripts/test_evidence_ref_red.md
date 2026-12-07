# test_evidence_ref_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T108 RED baseline for `context/evidence_ref.py` (implemented later as T117) — SpecKit-004 User Story 4, plan T-E05,
contract `evidence-reference-reverify.md`. The contract's own framing: "Let a later step (or a resumed agent) consume
a fact an earlier step verified, **re-verifying only when something that fact depends on actually changed** — the
Bazel action-digest model applied to agent evidence".

T108's task line, quoted as committed at HEAD when the test was authored (2026-09-29): a RED test with "fixtures per
contract evidence-reference-reverify (FR-014 **two-step fixture: unchanged artefact → no re-verification, changed →
re-verification**; golden-bad: **a reference whose on-target fingerprint differs is refused**)".

The header carries an **honest note about its own provenance** (§11.4.6, "caught while authoring, not silently
absorbed"): the dispatch that produced this file named a *paired mutation* — "compare paths instead of content hashes
→ the changed-artefact fixture FAILs" — quoting the `tasks.md` T108 line **as it stood when the dispatch was issued**.
By the time the file was authored, the committed `tasks.md` line had been edited and no longer contained that
mutation clause. The discrepancy is recorded rather than quietly resolved, which is the correct handling of a
moved-target task text.

## Prerequisites

- `bash`, `python3`, real `git`, `mktemp`.
- Fixtures following the contract's names for the two-step and golden-bad cases, with **content hashes** (not paths)
  as the identity of the earlier step's evidence.
- No device is required by the RED baseline itself; the "on-target fingerprint" is fixtured.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_evidence_ref_red.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The RED baseline held: the tool is absent and every derived-contract assertion passed. |
| `1` | Any check failed (`fail` set to a literal `1`). |

Notes:

- The tail is **`exit $fail`** (safe only because `fail` is assigned `1`, never incremented), preceded by a
  multi-line prose block naming what T117 must satisfy to turn the file GREEN: "…all independently re-derived and
  self-validated above, are the interim contract T117 must satisfy to turn this GREEN."
- No `SUMMARY pass=…` line: this file reports by exit status plus its prose account, so a reader cannot count passes
  from the output — the same convention as `test_cycle_report_red.sh`.
- The **tool-side** codes the contract will eventually fix are not asserted numerically here (the tool does not
  exist); the file's RED claim is about absence plus the derived contract, not about a verdict vocabulary.
- There is no `77` path, so a missing tool is the expected RED state rather than a skip.

## Internal behaviour

- An absence check for `context/evidence_ref.py`, then executable contract stubs encoding the three named
  behaviours: unchanged artefact ⇒ **no re-verification**, changed artefact ⇒ **re-verification**, and a reference
  whose **on-target fingerprint differs** ⇒ **refused** (the golden-bad half).
- The change-detection identity is a **content hash**, not a path — which is exactly the distinction the dispatch's
  quoted mutation was about ("compare paths instead of content hashes"). Content-hash identity is what makes the
  "only re-verify what actually changed" property meaningful: a path comparison would re-verify on a touch and skip a
  genuine content change at the same path.
- The golden-bad case is a *refusal*, not a re-verification: a fingerprint mismatch means the stored fact cannot be
  trusted, which is a different outcome from "it changed, so recompute".
- Fixtures and expected values are self-validated inside the file, so the contract is executable before T117 exists.

## Edge cases

- **The moved task text is the main caveat.** The paired mutation the dispatch asked for is no longer in the
  committed task line; whether it belongs in the eventual guard is `UNCONFIRMED:` and is recorded as such.
- **`on-target fingerprint` is fixtured, not measured from a device** in this baseline; a real device-attached check
  would be a different (and much slower) suite.
- **Not covered:** what "something that fact depends on" means transitively (a dependency graph of evidence), which
  the Bazel analogy implies but the task line does not fix.
- The prose verdict is the only machine-adjacent account of what passed, so log-scraping this file is effectively
  impossible — by design, but worth knowing before wiring it into a runner that parses `SUMMARY`.

## Related scripts

- `context/evidence_ref.py` — the T117 implementation this baseline constrains.
- `test_core_ondemand_red.sh` — another RED baseline in this group with the same "absence proof + derived contract"
  shape and the same no-`SUMMARY` reporting.
- `docs/scripts/fc_common.md` — the emit/hash conventions an evidence-reference tool would share.
