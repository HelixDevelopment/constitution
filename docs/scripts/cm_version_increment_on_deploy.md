# cm_version_increment_on_deploy.sh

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
Two related assertions over a deploy ledger:

1. **§11.4.235(B) — CM-VERSION-INCREMENT-ON-DEPLOY.** The moment an artifact deploys, the version id is incremented:
   every deployed artifact carries a **distinct, monotonic, greppable** id (§11.4.151 / §11.4.108 / §11.4.200). The
   gate FAILs when the ledger records **one** version id against **two or more distinct artifact fingerprints**. A
   re-deploy of the **identical** artifact (same fingerprint) under the same version id is **not** a new-artifact
   deploy and is the §11.4.201(1) negative control that MUST pass.
2. **§11.4.235(E.5) — CM-VERSION-DECIMAL-CARRY.** For a `positional-digit` scheme, the id grammar and decimal-carry
   rule hold: in every dotted numeric group every non-leftmost position is a single digit `0..9`, the leftmost has no
   leading zero, no two numeric runs are joined by a single dash, so `…-dev-0.0.9` is followed by `…-dev-0.1.0` and
   never by `…-dev-0.0.10`.

## Prerequisites
- `bash`, `awk`, `grep`, `sha256sum`.
- A **consumer key=value config** (`--config <file>` or `CM_VERSION_DEPLOY_CONFIG`). The parser is strict: every
  non-blank, non-`#` line must be `key = value` with a key from the list and a non-empty value — an unknown key, a
  non-`key=value` line, an empty value or a duplicate key is a **config error (exit 2)**, never a silent unbind.
  Keys:
  - `deploy_ledger` — append-only TSV, one `<version_id>\t<artifact_fingerprint>` per deploy;
  - `version_scheme` — **required** once `deploy_ledger` is bound: closed set `positional-digit | semver | calver | other`;
  - `scheme_decision_ref` — **required** with `semver`/`calver`/`other`: a reference to the recorded operator decision;
  - `carry_adoption_marker` — optional §11.4.224(E) fence line; the carry check binds only rows **after** the first
    line whose trimmed text equals it exactly (the marker line itself is exclusive).
- Read-only.

## Usage examples
```bash
# the release-gating check against a consumer config
bash scripts/gates/cm_version_increment_on_deploy.sh --config config/deploy.conf

# no config named at all — honest SKIP
bash scripts/gates/cm_version_increment_on_deploy.sh
```
The documented flags are `--config <file>` (plus the informational `--help` / `--print-example-config` modes, which
print and exit with **no verdict line**).

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | `VERDICT: PASS`, or `CARRY: PASS`. |
| `1` | FAIL — a version-id collision (two fingerprints under one id) or a carry-grammar violation. |
| `2` | Config error — unusable config, unknown/duplicate/empty key, unreadable input. |
| `3` | UNDECLARED — a bound ledger with no `version_scheme`, or a non-positional scheme with no `scheme_decision_ref`. A consuming release seam MUST treat this as blocking (§11.4.135). |
| `4` | SKIP — no ledger bound, or an honest topology SKIP. **Never the PASS code.** |

The exit code alone is ambiguous by design (`0` covers `VERDICT: PASS` and `CARRY: SKIP`; `1` covers a collision and
a carry failure), so callers MUST parse the machine-readable `VERDICT:` and `CARRY:` lines.

## Edge cases
- **No config named at all** → honest SKIP (`feature_disabled_by_config`). Measured 2026-12-04: exit `4`,
  `VERDICT: SKIP`, `CARRY: NOT_EVALUATED`.
- **A config named but missing/unreadable** → exit `2`, never a SKIP.
- **`deploy_ledger` unset** → honest SKIP (nothing bound). That is legitimate only for a consumer **not** bound by
  §11.4.235(E.4); for an (E.4)-bound consumer the release seam must treat this SKIP as a config error — the gate
  cannot know which kind of consumer called it.
- **Declared `carry_adoption_marker` absent from the ledger** → exit `2` (config error), never a silent pass, whatever
  the scheme. Present with **no data row after it** → `CARRY: SKIP` (an empty set is never a carry PASS).
- **A re-deploy of the identical fingerprint** under the same id PASSES — the §11.4.201(1) negative control.
- **Honest boundary (§11.4.6):** the carry check proves no in-scope deployed id is in the no-carry form; it does
  **not** prove each deploy used the *immediate* successor. `scheme_decision_ref` is checked only for being declared —
  whether the decision record exists and says so is a review obligation.

## Internal behaviour
1. Parses the config with the strict `key = value` parser; unknown/duplicate/empty keys exit `2`.
2. Resolves `deploy_ledger` relative to the config's directory; no config ⇒ SKIP (`4`).
3. `deploy_ledger` unset ⇒ SKIP (`4`). Bound but absent file ⇒ SKIP provided the scheme is properly declared.
4. Groups ledger rows by version id and FAILs when one id carries ≥2 distinct fingerprints.
5. If `version_scheme` is `positional-digit`, applies the positional-digit grammar and decimal-carry check to rows
   after `carry_adoption_marker` (when declared); a bound ledger with no scheme is UNDECLARED (`3`).
6. Prints machine-readable `VERDICT:` and `CARRY:` lines and exits per the table above.

## Paired mutation
`scripts/gates/cm_version_increment_on_deploy_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes; the carry check was added inside this gate with its discriminators in that test (RED observed before
the check existed). It reproduces an id collision, a no-carry id after the adoption fence, a missing `version_scheme`
(UNDECLARED), and the identical-fingerprint re-deploy negative control.

## Related scripts
- `scripts/gates/cm_release_tag_carry.sh` — the same grammar at the tag level.
- `scripts/gates/cm_build_on_source_proven_not_test_side.sh` — the §11.4.235(A) build-GO half.
- `scripts/lib/version_*` — the consumer's version tooling (§11.4.151).
- `Constitution.md` §11.4.235(B), §11.4.235(E.5), §11.4.151, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:31:00Z — `bash scripts/gates/cm_version_increment_on_deploy.sh` with no config → exit `4`:

```text
VERDICT: SKIP
CARRY: NOT_EVALUATED
```

A bound-ledger run was not performed in this pass; **UNCONFIRMED** for a real deploy ledger.
