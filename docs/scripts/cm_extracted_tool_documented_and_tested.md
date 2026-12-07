# cm_extracted_tool_documented_and_tested — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Anchor | §11.4.274 |
| Script | `scripts/gates/cm_extracted_tool_documented_and_tested` |

## Overview

Asserts §11.4.274(b): every extracted shell tool under the declared tool root carries a documentation guide AND is referenced by a test artefact.

## Checks

- **T-DOC** every `.sh` tool has a guide at `docs/scripts/<basename>.md`\n- **T-TEST** at least one test artefact names the tool, by repo-relative path or by basename\n- The debt is the UNION of the two halves, ratcheted against a checked-in baseline

## Edge cases

- T-TEST is a REFERENCE test, not an execution test: it proves a test file NAMES the tool, not that the test invokes it through the tool real path. §11.4.274(b) stronger requirement is owned by each tool own harness and by the §11.4.224(A) real-invocation rule. The weaker instrument is used deliberately — a name census is deterministic, cheap and has no false NEGATIVES, so its debt set is trustworthy even though it is not sufficient.\n- An EMPTY test corpus or an empty guide directory is the MAXIMUM-debt state and FAILs loudly. Blindness (exit 2) is reserved for a zero that would read as CLEAN (§11.4.201(6)); here a zero can only make the verdict worse.\n- The positive control is READABILITY, not vocabulary: a token-specific needle (`export`, `functions`) fired falsely on a legitimate fixture whose test is `bash scripts/tool_a.sh` (measured 2026-12-07).

## Honest boundary

Proves the pair EXISTS for each tool. It does not prove the guide is accurate, nor that the test asserts anything — those stay §11.4.194 review territory.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding §11.4.96).

The gate prints a single machine-readable verdict line so a caller parses that rather than an exit code alone.

## Usage

```
bash scripts/gates/cm_extracted_tool_documented_and_tested [--root <dir>] [--help]
```

`--help` prints the in-source header. Every path is consumer DATA (§11.4.35).

## Prerequisites

bash; the files the declaration names. No network, no device, read-only.

## Related

- Paired §1.1 mutation test: `scripts/gates/cm_extracted_tool_documented_and_tested_mutation_test.sh`
- §11.4.274 (the anchor enforced)
- §11.4.201(1)/(4)/(6) (dual guard, conservative default, no FALSE-NULL)

