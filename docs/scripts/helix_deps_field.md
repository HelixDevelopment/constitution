# deps_manifest/helix_deps_field.py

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
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Reads named fields of **one named dep** from `helix-deps.yaml`, **structurally** (constitution §11.4.31).

**Why it exists.** It replaces hand-written `awk`/`grep` readers of a dep entry — a bare `-`, quoted keys, `key :` with a
space before the colon, and duplicate keys all fooled them. It parses with the §11.4.31 verifier's `StrictLoader` (all
scalars strings, duplicate keys refused) exactly like `helix_deps_tsv.py`, but it can return fields that reader does not
emit — for example `recursive_init`.

## Prerequisites
- `python3` with PyYAML.
- A manifest path, a dep name, and one or more field names.

## Usage examples
```bash
# a field the TSV reader does not carry
python3 -I scripts/deps_manifest/helix_deps_field.py helix-deps.yaml llmctl ssh_url ref recursive_init
# → git@github.com:vasic-digital/llmctl.git␟391d8177650bdb7eb2a94107a755c733d6ea4a2f␟false

# one field, consumed in bash
val="$(python3 -I scripts/deps_manifest/helix_deps_field.py helix-deps.yaml llmctl ref)"
```

## Output
The requested field values on **stdout, US (0x1f) separated, in request order**. An **absent field is the empty
string** — so the field count always equals the request count and a caller can index positionally without re-aligning.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | ok |
| `9` | **no dep with that name** — parsed fine, nothing printed. Measured 2026-12-05 with `constitution` (not a dep in this manifest) → exit `9` with empty stdout |
| `3` | PyYAML unavailable (or `HELIX_DEPS_FIELD_FORCE_NO_YAML=1`, a test switch honoured **only** together with `HELIX_TEST_MODE=1`; alone it is ignored) |
| `4` | unreadable / unparseable / duplicate key |
| `6` | unknown shape — top level not a mapping, `deps` not a list, a dep not a mapping, two deps with the same name (**ambiguous**), or a requested value that is not a string or contains a C0 control character (0x00–0x1f, including US, LF, CR, NUL) or DEL (0x7f) |
| `7` | usage |

**On any non-zero exit nothing is printed to stdout.** Read-only, no network.

## Edge cases
- **`9` is not `0`.** "There is no dep by that name" is a distinct outcome from "the field is empty": a caller that
  treated `9` as `0` would silently accept an empty `ssh_url` for a dep that does not exist. Measured behaviour:
  `helix_deps_field.py helix-deps.yaml constitution ref` → exit `9`, empty stdout.
- **Duplicate dep names are exit `6`, not "first wins".** Two deps sharing a name make every lookup ambiguous, and
  guessing which one the caller meant is the class of defect the structural readers exist to remove.
- **Absent field → empty string, deliberately.** This keeps the output positional: request three fields, receive three
  values, even when the middle one does not exist.
- **The output format is a wire format for bash.** Values containing US, LF, CR, NUL or DEL are **refused** (exit `6`)
  rather than escaped, because an escaped value would need a matching decoder in every consumer.
- **`HELIX_DEPS_FIELD_FORCE_NO_YAML` alone does nothing.** It is a test switch; without `HELIX_TEST_MODE=1` it is
  ignored, so a stray production variable cannot force the tool into a degraded mode.
- **`-I` in the documented invocation isolates the interpreter** from the caller's environment and site-packages, which
  keeps the parse reproducible.

## Internal behaviour
1. Validate the argument count (manifest, dep name, ≥1 field).
2. Load the manifest with the shared `StrictLoader` (duplicate keys refused, all scalars strings).
3. Require a mapping top level and a `deps` list; require each dep to be a mapping.
4. Find the dep by exact name; two matches → exit `6`; none → exit `9`.
5. Reject a requested value that is not a string or contains a forbidden control character.
6. Print the requested values US-joined, in request order.

## Related scripts
- `scripts/deps_manifest/helix_deps_tsv.py` — the sibling structural reader that emits one record per dep.
- `scripts/deps_manifest/helix_deps_manifest.py` — owns the `StrictLoader` both readers share.
- `scripts/deps_manifest/verify_helix_deps_manifests.sh` — the verifier entry point.
- `Constitution.md` §11.4.31.

## Last verified
2026-12-05T09:00:00Z — `python3 scripts/deps_manifest/helix_deps_field.py helix-deps.yaml llmctl ssh_url ref
recursive_init` → exit `0`, `git@github.com:vasic-digital/llmctl.git␟391d8177650bdb7eb2a94107a755c733d6ea4a2f␟false`
(US rendered as ␟). `… helix-deps.yaml constitution ref` → exit `9`, empty stdout.
