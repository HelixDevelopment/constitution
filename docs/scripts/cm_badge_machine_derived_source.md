# cm_badge_machine_derived_source.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Provenance manifest format (consumer-owned DATA, §11.4.28 / §11.4.35)](#provenance-manifest-format-consumer-owned-data-11428-11435)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The `CM-BADGE-MACHINE-DERIVED-SOURCE` gate for **§11.4.259**. That anchor requires every README badge to be
**MACHINE-DERIVED** — "no hand-typed colors", provenance embedded in a tooltip or in `docs/BADGES.md`. This
gate enforces the `docs/BADGES.md` provenance-manifest form of that mandate.

For **every** badge present in the README's top-of-file badge row (found via the shared `lib_badge_row.sh`
engine — the same placement contract as `CM-README-BADGE-ROW-AT-TOP`), the provenance manifest MUST declare a
non-empty `Source:` value naming the script / pipeline / data source that *computes* that badge. A badge with
no provenance row, or with an empty `Source:`, FAILs — because an editor could have typed its value by hand
and nothing would have noticed.

### Provenance manifest format (consumer-owned DATA, §11.4.28 / §11.4.35)
Markdown, one `## <badge alt text>` heading per badge, followed within a few non-blank lines by
`Source: <script-or-pipeline-path>`:

```markdown
## Build
Source: scripts/badges/compute_build_badge.sh

## Security
Source: scripts/testing/security_scan.sh
```

The badge alt text (the `![<alt>](...)` text) is the lookup key and MUST match a `## ` heading in the manifest
**exactly**, case-sensitively.

## Prerequisites
- `bash`, `grep`, `sed`.
- `scripts/gates/lib_badge_row.sh` — badge-row extraction. Absent → BLIND.
- `scripts/gates/lib_doc_manifest.sh` — the manifest reader. Absent → BLIND.
- A README with a badge row, and the provenance manifest (default `docs/BADGES.md`).

## Usage examples
```bash
# the release-gating check, defaults: README.md + docs/BADGES.md under $CONSUMER_ROOT or "."
bash scripts/gates/cm_badge_machine_derived_source.sh

# explicit project root
bash scripts/gates/cm_badge_machine_derived_source.sh --root /path/to/project

# non-default README and manifest locations
bash scripts/gates/cm_badge_machine_derived_source.sh --root . \
  --readme README.md --provenance docs/security/BADGES.md
```
Flags: `--root <dir>`, `--readme <path>`, `--provenance <path>`, `-h|--help`. Nothing else; there is no
`--quiet`, no `--strict`, no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every badge in the row has a manifest row with a non-empty `Source:`. |
| `1` | At least one badge has no manifest row, or its `Source:` is empty. |
| `2` | **BLIND** — root, `lib_badge_row.sh`, `lib_doc_manifest.sh` or the README could not be read. |

Exit 2 is not a pass and is not a failure of the badges: the gate never reached the comparison. A missing
**provenance manifest**, by contrast, is a genuine FAIL (1) when badges exist — the manifest is the thing
being asserted, not the instrument being used to assert it. Keep those two apart.

## Edge cases
- **Empty badge row.** No badges means nothing to prove; the gate does not manufacture a requirement. Whether
  a row *exists* is `CM-README-BADGE-ROW-AT-TOP`'s assertion.
- **Alt-text matching is exact and case-sensitive.** `## Build` does not satisfy a badge with alt text
  `build`, and a duplicated heading resolves to the first one. Give every badge a distinct alt text.
- **`Source:` must be non-empty.** `Source:` with nothing after it is the hand-typed case wearing a label.
- **The gate proves provenance is DECLARED, not that the declared script computes the badge.** That second
  question — does the badge computer actually derive the colour and does it refuse when it cannot — belongs to
  `cm_badge_self_validated.sh` and `cm_badge_closed_color_vocabulary.sh`. §11.4.6: do not read a PASS here as
  "every badge value is correct".

## Internal behaviour
Resolves root → badge-row library → manifest library → README, each behind its own BLIND guard; a failure at
any of those steps exits 2 before any comparison. Then it extracts the badge row, reads the manifest, builds a
`heading → Source` map, and walks the badges in row order. Per badge it prints one `OK`/`FAIL` line naming the
alt text and the reason, and the final banner names every offender. Read-only; no files are written.

## Related scripts
- `scripts/gates/cm_badge_closed_color_vocabulary.sh` — the sibling gate asserting the closed colour set.
- `scripts/gates/lib_badge_row.sh` — shared badge-row placement/extraction engine.
- `scripts/gates/lib_doc_manifest.sh` — the manifest reader this gate depends on.
- `scripts/gates/cm_badge_self_validated.sh` — the badge-computer golden-good/golden-bad/negative-control
  self-validation gate (§11.4.107(10)).
- No paired mutation test exists at `scripts/gates/cm_badge_machine_derived_source_mutation_test.sh` in this
  tree; the badge family's §1.1 coverage is carried by `cm_badge_self_validated_mutation_test.sh`.

## Last verified
2026-12-04 — condition, manifest format, flags and exit codes read from
`scripts/gates/cm_badge_machine_derived_source.sh` (181 lines) in this worktree.
