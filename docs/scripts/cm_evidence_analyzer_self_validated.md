# cm_evidence_analyzer_self_validated.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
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
`CM-EVIDENCE-ANALYZER-SELF-VALIDATED` for **§11.4.262(D)** and **§11.4.107(10)**.

§11.4.262(D) mandates: *"Every evidence analyzer golden-good/golden-bad/negative-control validated per
§11.4.107(10); analyzer that passes its golden-bad = bluff itself + release-blocker (§11.4.201)."*

This gate reads a **consumer-owned manifest** of declared analyzer scripts (DATA per §11.4.28 / §11.4.35 — the
gate itself carries **no** project literal) and, for **each** declared analyzer, checks:

1. the analyzer script **exists** and is **executable**;
2. its source **names all three** §11.4.107(10) fixture classes — golden-good, golden-bad, negative-control.
   This is a *presence* check, not a behavioural one (mirroring `cm_zero_findings_audit_sweep.sh`'s identical
   honest boundary for its own sweep-script check);
3. it genuinely supports `--selftest` **and that invocation exits 0** — the analyzer's *own* internal proof
   that its golden-bad fixture makes it FAIL and its golden-good / negative-control fixtures make it PASS.

Point 3 is deliberate delegation: this gate does **not** re-implement that proof. It requires the analyzer to
have already run it and exited 0 — exactly what `cm_badge_self_validated.sh` requires of its single
badge-computer target, generalised here to an arbitrary-length manifest of analyzers.

**This gate deliberately does NOT require `bash -n` parse-cleanliness.** Evidence analyzers may legitimately be
written in Python, Go, or any other language — §11.4.107 names OCR/vision analyzers, audio-loudness analyzers
and frame-freeze analyzers, none of which are generally bash. Requiring bash-only parseability would be a
false-positive refusal (§11.4.201) against a legitimately non-bash, genuinely working analyzer.

## Prerequisites
- `bash`, `grep`.
- A manifest at `--manifest` (default per the gate) declaring each analyzer's path.
- Each declared analyzer executable and supporting `--selftest`.

## Usage examples
```bash
# the standard invocation, root = $CONSUMER_ROOT or "."
bash scripts/gates/cm_evidence_analyzer_self_validated.sh

# explicit project root
bash scripts/gates/cm_evidence_analyzer_self_validated.sh --root /path/to/project

# a non-default analyzer manifest
bash scripts/gates/cm_evidence_analyzer_self_validated.sh --root . \
  --manifest docs/evidence/ANALYZERS.tsv
```
Flags: `--root <dir>`, `--manifest <path>`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — every declared analyzer exists, is executable, names all three fixture classes, and its selftest exits 0. |
| `1` | At least one analyzer FAILed one of the three checks. |
| `2` | **BLIND** — the project root could not be read (the only explicit BLIND guard in the script). |

The BLIND/FAIL distinction here is mostly in the **manifest resolution**: an unreadable root is BLIND (2), but a
manifest that resolves and lists zero analyzers yields no assertions at all — and "no analyzers declared" is not
a PASS you should quote as evidence. Before reporting this gate green, confirm the manifest's row count, because
a manifest reader that silently sees nothing and a project with genuinely no analyzers produce the same quiet
zero (§11.4.201(6)).

## Edge cases
- **A missing manifest is not necessarily a FAIL.** The gate's exit-0 path prints how many analyzers were
  declared; read that number. `PASS — all 0 declared analyzer(s) …` is vacuous, not reassuring.
- **Presence of fixture-class names is a weak check and is labelled as such.** An analyzer that merely mentions
  `golden-good` in a comment satisfies check 2; check 3 (a real `--selftest` exit 0) is the load-bearing one.
- **`--selftest` is required to exist.** An analyzer with no selftest cannot satisfy check 3 regardless of how
  good its fixtures are.
- **Language-agnostic by design.** Do not "fix" a failing Python analyzer by adding a bash shebang; the check
  is existence + executability + named classes + selftest exit, not parseability.
- **Honest scope (§11.4.6).** A PASS proves each analyzer *claims and demonstrates* its own three-class
  validation. It does not re-derive whether the golden-bad fixture is actually discriminating — that is the
  analyzer's own oracle strength (§11.4.107(10) / §1.1).

## Internal behaviour
Resolves `root` (BLIND 2 if it is not a directory), locates `lib_doc_manifest.sh`, resolves the manifest, then
iterates the declared rows. Per row: existence, executability, a grep for the three fixture-class tokens, and a
`--selftest` invocation whose exit code is checked. Failures accumulate; the gate exits 1 on any failure and
otherwise prints the declared count and exits 0.

## Related scripts
- `scripts/gates/cm_evidence_analyzer_self_validated_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/gates/cm_badge_self_validated.sh` — the single-target analogue of this gate (documented as
  `cm_badge_self_validated`).
- `scripts/gates/lib_doc_manifest.sh` — the shared manifest reader.
- `scripts/gates/zero_findings_sweep.sh` — carries the same stated honest boundary for its own script checks.

## Last verified
2026-12-04 — the three checks, the language-agnostic rationale, flags and exit contract read from
`scripts/gates/cm_evidence_analyzer_self_validated.sh` (186 lines) in this worktree.
