# catalog-engine/lib/parse_helixqa.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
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
Parses a HelixQA test-bank YAML into **one catalog record per test_case** (Challenge). A `test_case` is a YAML list
item carrying `- id:` or `- challenge_id:` at `test_cases` depth; its sibling fields drive the record.

**Scope decision (§11.4.28 decoupling, from the P1b report).** Only the **project-owned** banks under
`tools/helixqa/banks/*.yaml` are catalogued — they carry the consumer's own taxonomy. The project-agnostic HelixQA
submodule corpus (`tools/helixqa/HelixQA/**.yaml`, 73 files) belongs to a **different owned submodule** and is
**out of scope** for this catalog. Cataloguing it here would mix two repositories' inventories into one artifact and
break the decoupling rule the engine is built on.

It is a **library**: `parse_helixqa_file(path, type_root)` returns a list of records.

## Prerequisites
- `python3` (stdlib only: `re`, `os`).
- **No PyYAML.** A tiny indentation-aware list-item walker covers the bank schema, matching the stdlib-only
  decoupling the rest of the engine uses.
- An absolute path to an in-scope bank YAML and a type-root tag.

## Usage examples
```python
from lib.parse_helixqa import parse_helixqa_file

records = parse_helixqa_file("/abs/path/tools/helixqa/banks/atmosphere.yaml", "challenge")
```

## Exit codes
None — no entry point. An unreadable path yields no records; the caller's record count is where an empty bank shows
up, so check the count when adding a bank.

## Edge cases
- **The scope decision is the thing a reader gets wrong.** Pointing this parser at `tools/helixqa/HelixQA/**.yaml` will
  produce records, and they will look correct — but they belong to a different submodule's inventory and their presence
  in this catalog contradicts the design. Scope is a decision, not a technical limit the parser enforces.
- **Measurements from the design note, useful as sanity checks:** the four in-scope banks are `atmosphere.yaml` (35
  test_cases), `atmosphere_119_fix_coverage.yaml` (7), `atmosphere_v119.yaml` (38) and
  `atmosphere_release_gate_video.yaml` (13). A run reporting very different counts for the same files is a parser
  change, not a corpus change.
- **`- id:` and `- challenge_id:` are both accepted**, because banks differ. A bank using a third key will yield no
  records rather than a wrong record.
- **The walker is indentation-aware, not a YAML engine.** Anchors, aliases, multi-document streams and flow-style
  collections are outside its model. A bank that starts using them needs a real YAML reader — which would reintroduce
  the PyYAML dependency the engine deliberately avoids, so that is a design decision, not a patch.
- **It reads only.** Bank content is never executed.

## Internal behaviour
1. Read the file.
2. Walk lines tracking indentation to find `test_cases` depth.
3. At that depth, open a record at each list item carrying `- id:` or `- challenge_id:`.
4. Attach sibling fields at the item's own indent level to the open record.
5. Emit records in the §2 schema (challenge subset), stamped with `type_root`.

## Related scripts
- `scripts/catalog-engine/lib/scan.py` — the caller.
- `scripts/catalog-engine/lib/parse_gate.py`, `parse_mutation.py`, `parse_shell.py` — the sibling parsers.
- `docs/research/test_catalog/P0_design.md` — the design note whose §1 defines the scope.
- `Constitution.md` §11.4.28.

## Last verified
2026-12-05T09:00:00Z — not invoked directly in this pass. **UNCONFIRMED** for a direct parse; the catalog-engine
derivation path was verified live through `validators/validate_catalog.py` → `VERDICT: GREEN`.
