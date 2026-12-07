# cm_badge_closed_color_vocabulary.sh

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
The `CM-BADGE-CLOSED-COLOR-VOCABULARY` gate for **§11.4.259**. That anchor mandates a README quality-status
badge row whose colours come from a *closed* vocabulary — **GREEN / AMBER / RED / GRAY** — so that a badge's
colour means the same thing in every project rather than drifting into an ad-hoc palette.

The gate locates the badge row at the top of the README (via the shared `lib_badge_row.sh` engine — the same
placement contract `CM-README-BADGE-ROW-AT-TOP` uses) and asserts **every** badge entry in that row carries an
unambiguous colour token drawn from `{green, amber, red, gray, grey}`. Two failure shapes:

- a badge whose URL or alt text carries **no** recognisable colour token at all;
- a badge whose colour word falls **outside** the closed set — e.g. `yellow`, `blue`, or shields.io's
  `brightgreen`.

`grey` is accepted as the British-spelling alias of `gray` and is the *same* closed-set member, not a fifth
colour.

## Prerequisites
- `bash`, `grep`, `sed`.
- `scripts/gates/lib_badge_row.sh` (same directory) — the shared badge-row and colour-token extraction engine.
  Absent, the gate is BLIND.
- A README with a badge row at the top. Absent, the gate is BLIND (see Edge cases — this is the distinction
  users get wrong).

## Usage examples
```bash
# the release-gating check, project root = $CONSUMER_ROOT or "."
bash scripts/gates/cm_badge_closed_color_vocabulary.sh

# explicit root and entry point
bash scripts/gates/cm_badge_closed_color_vocabulary.sh --root /path/to/project

# a README that is not the default entry point
bash scripts/gates/cm_badge_closed_color_vocabulary.sh --root . --readme docs/README.md

# print the embedded usage block
bash scripts/gates/cm_badge_closed_color_vocabulary.sh --help
```
Flags: `--root <dir>` (default `$CONSUMER_ROOT` or `.`), `--readme <path>` (relative to `--root` unless
absolute; default `README.md`), `-h|--help`. There is no `--quiet` and no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every badge in the row carries a closed-set colour token. |
| `1` | At least one badge FAILed — no colour token, or a token outside the closed set. |
| `2` | **BLIND** — the project root, `lib_badge_row.sh`, or the README could not be read. |

The BLIND/FAIL line is the one to internalise: **exit 2 means the gate could not see its input, so it learned
nothing; exit 1 means it saw the badges and at least one is wrong.** Exit 2 must never be reported as a pass,
and it must not be reported as "badges are broken" either — nobody has looked.

## Edge cases
- **No badge row at all is not a FAIL here.** This gate is the *colour vocabulary* check; whether a badge row
  exists at the mandated position is `CM-README-BADGE-ROW-AT-TOP`'s job. An empty row trivially satisfies the
  colour vocabulary, so a project with no badges passes *this* gate and must be caught by the placement gate.
- **`brightgreen` is deliberately outside the set (§11.4.6).** shields.io's decorative variant is treated as a
  *different* token, never silently folded into `green`. §11.4.259 mandates a closed vocabulary precisely to
  prevent palette drift, and a generator emitting `brightgreen` is exactly that drift. Consumers whose badge
  tooling emits shields.io decorative names must configure it to emit the closed-set literals; this gate
  exists to surface the mismatch, not to paper over it.
- **Whole-token matching.** The colour word is matched as a separated token, so `greenish` or `redness` does
  not satisfy the check.
- **Ambiguity is a FAIL, not a guess.** A badge carrying two different colour tokens is reported rather than
  resolved to one.

## Internal behaviour
Resolves `root`, then the `lib_badge_row.sh` path, then the README — each with its own BLIND guard. Sources
the library, calls its badge-row extractor, and iterates the returned entries. For each entry it extracts the
candidate colour tokens from the URL and alt text, applies the closed-set comparison, and prints one
`OK`/`FAIL` line naming the badge alt text and the reason. A summarising banner names every offending badge.
Read-only.

## Related scripts
- `scripts/gates/lib_badge_row.sh` — the shared placement + colour-token engine (documented as `lib_badge_row`).
- `scripts/gates/cm_badge_machine_derived_source.sh` — the sibling gate asserting each badge's value is
  machine-derived with declared provenance.
- `scripts/gates/cm_badge_self_validated.sh` — the badge-computer self-validation gate.
- `scripts/gates/cm_badge_closed_color_vocabulary_mutation_test.sh` — no paired mutation test exists at that
  path in this tree; the §1.1 coverage for this family is carried by
  `cm_badge_self_validated_mutation_test.sh` and the badge-family fixtures.

## Last verified
2026-12-04 — condition, flags and exit-code contract read from
`scripts/gates/cm_badge_closed_color_vocabulary.sh` (130 lines) in this worktree.
