# sibling_search_validate.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:14:00Z |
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

`sibling_search_validate.py` validates **one already-produced** `SiblingSearchArtefact` JSON document
against the DEC-20 closed disposition set (data-model.md §6.4), and is invoked by
`../sibling_search_check.sh`.

It is the Python half of a two-file mechanism and it deliberately does **not** re-run `search_method`. It
reads the artefact's own self-reported fields and decides whether that record is honest. This split exists
so the shell entry point owns argv handling and the exit-code table, while the schema rules live in one
testable module — the same split `closure/lib/` uses for the other closure tools.

Both files are documented separately because they are separately invocable, but they are **one mechanism**:
`../../closure/sibling_search_check.sh` is the operator-facing entry point and the source of the exit-code
contract; this file's docstring defers to that header (C-001).

## Prerequisites

- `python3` (stdlib only: `json`, `re`, `sys`).
- Exactly one positional argument: the artefact JSON path.

## Usage examples

```bash
# normal path: via the shell entry point, which supplies argv and exit codes
sh scripts/fastcycle/closure/sibling_search_check.sh artefact.json

# direct: schema-only validation of a single artefact
python3 scripts/fastcycle/closure/lib/sibling_search_validate.py artefact.json
```

## Exit codes

Invoked directly, it returns the status its `main()` resolves to:

| Code | Meaning |
| --- | --- |
| `0` | The artefact satisfies the schema and the disposition rules. |
| `1` | A rule violation — a disposition outside the closed set, or a null/empty `instances_found` without a proven control needle. |
| `2` | Usage error: wrong argument count or unreadable/unparseable JSON. |
| `4` | `BLIND` — the artefact is structurally unusable, so no honest verdict is possible. |

When driven through `sibling_search_check.sh`, the shell wrapper's own table governs; read it there.

## Internal behaviour

- **The disposition set is closed at two values**, `fixed-here` and `proven-not-an-instance`. Anything else
  is a finding, so a new disposition cannot appear just by being written into a record.
- `canonicalIDRe` (`^[A-Z]{3,}-[0-9A-Za-z]+$`) is **mirrored** from
  `scripts/workable-items/cmd/workable-items/crud.go:25` — the same shape the tracker uses for a ticket
  id, deliberately duplicated rather than re-derived, so a validation run cannot disagree with the tracker
  about what an id looks like.
- A `tracked-as <ID>` line is parsed by `_TRACKED_AS_RE` and its id checked against that regex, which is how
  a "proven not an instance" claim must name the other ticket it was proven under.
- A null (empty) `instances_found` is only accepted when `control_needle_found` is true. This is the
  §11.4.273(f) rule inside a schema validator: an empty result is never evidence on its own.

## Edge cases

- **An artefact with a control needle that was never searched for** — the needle field present but the
  `found` flag absent — is not a proof, so an empty instance list fails.
- **A class statement present but whitespace-only** fails; the schema rule is non-empty text, not a key.
- **Non-object JSON at the top level** (an array or a scalar) is `4`: unusable rather than a rule violation.
- **Duplicate or extra keys** are tolerated by `json.loads` here; the canonical-JSON hygiene that rejects
  duplicate keys lives in `lib/fc_common.py`, not in this validator.

## Related scripts

- `sibling_search_check.sh` — the shell entry point and the authoritative exit-code table.
- `escape_classify.py` — the sibling DEC-19 closure-refusal validator.
- `scripts/workable-items` — the tracker whose ticket-id shape `canonicalIDRe` mirrors.
