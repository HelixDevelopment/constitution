# cm_build_on_source_proven_not_test_side.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:31:00Z |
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
Asserts **§11.4.235(A)**: the build's GO-SIGNAL is **source-correctness alone** (the mandatory independent review
returned a clean GO on the source diff); **test-side hardening** (gate/mutation authoring, regression instrumentation
and its re-review) is a **deploy-independent parallel stage**, never a build gate.

This is the **§11.4.201(1) dual-assertion** guard the anchor declares:

| Id | Condition |
| --- | --- |
| `FAIL-A` | the source is proven-correct (a source-review GO marker is present) **yet** the build was not launched, and an unfinished test-instrumentation stage is being **treated as a build gate** (a "test-side is blocking the build" marker present). Holding the build behind test-side work when source is GO is the sequential anti-pattern the anchor forbids. |
| `FAIL-B` | a build **was** launched but **no** source-review GO marker is present — it skipped its §11.4.125/§11.4.142/§11.4.194 → §11.4.134 GO precondition. |

A build not yet launched, with source review still genuinely running and **no** test-side-blocking marker, is a
**normal in-flight state and MUST PASS** — blocking it would be a false-positive refusal, rated by §11.4.201(1) as
seriously as a false pass.

## Prerequisites
- `bash`.
- A **consumer marker-binding config** (`--config <file>` or the `CM_BUILD_PROVEN_CONFIG` environment variable) with
  these `key = value` keys, all optional (a missing key means that marker is treated ABSENT):
  - `source_review_go` — exists+non-empty ⟺ the mandatory source-correctness review returned a clean GO;
  - `build_launched` — exists+non-empty ⟺ the build has been triggered;
  - `test_instrumentation_blocking` — exists+non-empty ⟺ an unfinished test-instrumentation stage is being treated
    as a build gate (the violation flag).
- Marker paths resolve relative to the config file's directory when not absolute.
- Read-only; no network, no commit, no device mutation.

## Usage examples
```bash
# print a documented example config template and exit
bash scripts/gates/cm_build_on_source_proven_not_test_side.sh --print-example-config

# the release-gating check against a consumer config
bash scripts/gates/cm_build_on_source_proven_not_test_side.sh --config config/build_proven.conf
```
Flags: `--config <file>`, `--print-example-config`. There is no `--quiet`, no `--root`, no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS **or** honest SKIP — no `FAIL-A`/`FAIL-B` condition, or the gate has no binding on this host. |
| `1` | FAIL — `FAIL-A` or `FAIL-B`. |
| `2` | Config error (a named config that is missing or unreadable). |

A SKIP exits `0`, so read the verdict line: `SKIP — feature_disabled_by_config` is **not** a pass claim.

## Edge cases
- **No config supplied** → SKIP with reason `feature_disabled_by_config` (exit `0`), never a fake pass. Measured
  2026-12-04:
  ```text
  ⏭ CM-BUILD-ON-SOURCE-PROVEN-NOT-TEST-SIDE: SKIP — feature_disabled_by_config: no consumer marker-binding config
     (supply --config <file> or $CM_BUILD_PROVEN_CONFIG; see --print-example-config)
  ```
- **Config supplied but no cycle in flight** (neither `source_review_go` nor `build_launched` present) → SKIP with
  reason `topology_unsupported`.
- **A config named but missing/unreadable** → exit `2` (config error), never a silent SKIP.
- **Resolved evidence is printed** (`§11.4.201(5)`): every marker path plus its present/absent state, so a refusal is
  diagnosable in one step without re-reading config.
- **Honest boundary (§11.4.6):** the gate reads MARKER FILES. It does not verify that the review which wrote
  `source_review_go` actually returned GO — that is the review seam's contract (§11.4.125/§11.4.134).

## Internal behaviour
1. Parses `--config` (else `$CM_BUILD_PROVEN_CONFIG`); `--print-example-config` short-circuits.
2. If no config is named at all → SKIP `feature_disabled_by_config`. If a named config is missing/unreadable → exit `2`.
3. Parses `key = value` rows; resolves each marker path relative to the config's directory.
4. Prints one resolved-evidence line per marker (path + present/absent).
5. Evaluates: `source_review_go` present **and** `build_launched` absent **and** `test_instrumentation_blocking`
   present ⇒ `FAIL-A`; `build_launched` present **and** `source_review_go` absent ⇒ `FAIL-B`; otherwise PASS or SKIP.

## Paired mutation
`scripts/gates/cm_build_on_source_proven_not_test_side_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It drives both FAILs (a GO'd source held behind a test-side blocking marker; a launched build
with no GO) **and** the negative control (GO'd source, no build yet, no blocking marker ⇒ PASS), proving the dual
assertion holds in both directions.

## Related scripts
- `scripts/gates/cm_version_increment_on_deploy.sh` — the §11.4.235(B) deploy-identity half.
- `scripts/gates/cm_release_tag_carry.sh` — the §11.4.235(E.5) tag-grammar half.
- `scripts/gates/cm_full_suite_manifest_complete.sh` — the §11.4.40 full-suite census seam.
- `Constitution.md` §11.4.235(A), §11.4.125, §11.4.134, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:31:00Z — `bash scripts/gates/cm_build_on_source_proven_not_test_side.sh` → exit `0`, honest SKIP
(no consumer config bound in this checkout):

```text
⏭ CM-BUILD-ON-SOURCE-PROVEN-NOT-TEST-SIDE: SKIP — feature_disabled_by_config: no consumer marker-binding config
```
