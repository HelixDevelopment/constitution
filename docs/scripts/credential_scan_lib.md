# credential_scan_lib — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:26:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Sharp edges](#sharp-edges)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/credential_scan_lib.sh` (1106 lines).
Tests: `test_credential_scan_lib.sh` (golden-good / golden-bad fixtures both directions),
`test_credential_scan_lib_akia_literal_free.sh`, `test_credential_scan_lib_subsuite_mutation_test.sh`.

## Overview

A project-**agnostic** shared credential-leak scan library (§11.4.10 + §11.4.75 layer 1 +
§11.4.201), so a consuming project's pre-commit hook can inherit the detectors **by reference**
(§11.4.28 / §11.4.177) instead of copying them. Zero project literals: no credential source-of-truth
path, no project or vendor name, no device serial, no region endpoint (header lines 24-26).

Two detectors, each with explicit carrier-strips, because §11.4.201 makes a **false-positive refusal
a FAIL-bluff exactly as a false-negative pass is a PASS-bluff**:

- **Detector 1** — keyword-anchored / known-token-format value patterns, with two strips: value
  starting with a `$` / `<` / `%` / `{` sigil (baked into the pattern), and a placeholder-value
  allowlist plus a base64-image data-URI check applied by `_helix_cred_detector1_real_hit`. A
  `PASSWORD={CHANGE_ME}` template line, a `SECRET={…must_not_leak}` fixture marker and a
  `data:image/png;base64,…` blob are **not** flagged; a genuine `password: {hunter2hunter2}` or
  `AKIA…` leak still is.
- **Detector 2** — an email+password-shape adjacency heuristic, with four strips: git SSH remotes,
  systemd `@N.service` units, Java/Android object references `@pkg.CamelCaseClass`, and Java
  `$$`-synthetic tokens. A genuine `user@company.com : <pw>` leak is untouched.

## Prerequisites

- Sourced into `bash` (it is a library, not an executable).
- `git` for the staged-content idiom shown in the header.

## Usage

```sh
. "$REPO_ROOT/constitution/scripts/hooks/credential_scan_lib.sh"

# patterns directly, against STAGED content
if git show ":$f" | grep -Eiq "$HELIX_CRED_VALUE_PATTERN"; then hit=1; fi
if ! helix_cred_is_binary_skip "$f"; then
  if awk "$HELIX_CRED_ADJACENCY_AWK" < <(git show ":$f"); then hit=1; fi
fi

# or end-to-end against a file on disk
helix_cred_scan_file "$path" && echo "credential found" || echo "clean"
```

Exported names: `HELIX_CRED_VALUE_PATTERN` (detector-1 ERE for `grep -Ei`), the detector-2 `awk`
program, `helix_cred_is_binary_skip`, `helix_cred_scan_file`.

## Exit codes / failure contract

The library exports a predicate, not a verdict: `helix_cred_scan_file` returns **0 = a hit was
found** and non-zero = clean, matching `grep`'s convention so it composes in an `if`. Callers own
their own refusal message and their own exit status — the header states that the consumer supplies
the allowlist filter and the `REFUSED` message while the library supplies only the detectors.

`helix_cred_is_binary_skip` returns 0 for "skip this file" (binary), so the caller writes
`if ! helix_cred_is_binary_skip "$f"`.

## Edge cases

- A binary file (e.g. a committed `.db`) embedding an email plus a password-shaped token is
  **skipped**, and that skip is one of the pinned golden-good cases: without it detector 2
  false-positives on every binary that happens to contain an email.
- A systemd forensic note such as `user@1000.service was SIGKILLed (status=9/KILL)` must stay clean
  — it is an email-shaped string in a Note.
- The fixtures are deliberately checked in both directions. Adding a detector without a
  golden-good carrier for the obvious false positive converts the guard into a refusal generator.

## Internal behaviour

The patterns are built once at source time into exported variables; the two helper functions apply
the strips and the binary skip. There is no state, no file written, no network.

## Sharp edges

- **Never print a credential value.** A caller that echoes the matching line for debugging defeats
  the entire library. Report the file and line number only.
- The detectors are heuristics over text; they are not entropy analysis and do not see a secret split
  across lines.

## Related scripts

- [`test_credential_scan_lib`](test_credential_scan_lib.md) — the fixture suite that pins both
  directions.
- `scripts/credscan/` — the standalone scanner built on the same detectors.
- §11.4.10 / §11.4.201 for the rules the headers cite.

## Last verified date

2026-12-05 — detector descriptions, strips, exported names and the fixture list read at this
revision. Not executed.
