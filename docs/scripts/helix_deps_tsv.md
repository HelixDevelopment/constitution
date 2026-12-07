# deps_manifest/helix_deps_tsv.py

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
- [Exit codes — Python reader](#exit-codes-python-reader)
- [Exit codes — sourced bash wrapper `cm_hdeps_tsv`](#exit-codes-sourced-bash-wrapper-cm_hdeps_tsv)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The ONE structural `helix-deps.yaml` reader for bash consumers (constitution §11.4.31). It emits one record per
`deps[]` entry taken **strictly from the parsed YAML structure** — PyYAML via the §11.4.31 verifier's `StrictLoader`
(all scalars strings, duplicate keys refused).

**Why it exists.** It replaces every hand-written line parser. Measured finding from review round 3: bare `-`, quoted
keys, `key :` (space before the colon) and duplicate keys all fooled the line parsers. A structural reader cannot be
fooled by any of them.

There are **two files under one guide**, because `docs/scripts/` guides are keyed by basename:

| File | Role |
| --- | --- |
| `scripts/deps_manifest/helix_deps_tsv.py` | the Python reader (the real work) |
| `scripts/deps_manifest/helix_deps_tsv.sh` | a **sourced** bash wrapper exposing `cm_hdeps_tsv` |

The `.sh` is **not** a CLI: it is sourced and provides a shell function, adding a cross-check the Python reader does
not perform.

## Prerequisites
- `python3` **with PyYAML**, and `bash` for the wrapper.
- A manifest path.

## Usage examples
```bash
# the Python reader: one US(0x1f)-separated line per dep
python3 -I scripts/deps_manifest/helix_deps_tsv.py helix-deps.yaml

# read it in bash with the separator that survives empty fields
python3 -I scripts/deps_manifest/helix_deps_tsv.py helix-deps.yaml \
  | while IFS=$'\x1f' read -r name path ssh_url ref third_party; do
      printf '%s -> %s (%s)\n' "$name" "$ssh_url" "$ref"
    done
```

```bash
# the sourced bash wrapper
source scripts/deps_manifest/helix_deps_tsv.sh
while IFS=$'\x1f' read -r name path ssh_url ref third_party; do
  [ "$third_party" = 1 ] && continue
  echo "$name"
done < <(cm_hdeps_tsv helix-deps.yaml)
```

## Output
One line per dep, fields separated by **US (0x1f)** — a non-whitespace separator, chosen so empty fields survive
`IFS=$'\x1f' read`:

```text
name ⟨US⟩ path ⟨US⟩ ssh_url ⟨US⟩ ref ⟨US⟩ third_party
```

`third_party` is `"1"` **iff** the scalar is exactly `true`, else `"0"`. Diagnostics go to **stderr**, so a consumer can
capture stdout safely. Measured 2026-12-05 (US shown as `|`):

```text
docs_chain||git@github.com:vasic-digital/docs_chain.git|8e0abe8|0
continuum||git@github.com:vasic-digital/continuum.git|213ad07|0
anti_bluff||git@github.com:vasic-digital/anti_bluff.git|d060d08|0
```

## Exit codes — Python reader
| Code | Meaning |
| --- | --- |
| `0` | ok (possibly **zero** deps) |
| `3` | PyYAML unavailable (or `HELIX_DEPS_TSV_FORCE_NO_YAML=1`, a test switch honoured **only** with `HELIX_TEST_MODE=1`) |
| `4` | unreadable / unparseable / duplicate key / multi-document |
| `6` | unknown shape — top level not a mapping, `deps` not a list or null, a dep not a mapping, a scalar field that is not a string, or a field value containing a C0 control character or DEL (including NUL, US, newline, CR) |

## Exit codes — sourced bash wrapper `cm_hdeps_tsv`
Same as above, plus:

| Code | Meaning |
| --- | --- |
| `5` | **CROSS-CHECK FAILED** — the parsed dep count differs from an independent line count of the top-level `deps:` list items (this also catches flow-style non-empty lists the cheap count cannot see) |
| `7` | `python3` missing |

**On any non-zero return NOTHING is printed to stdout** — callers fail closed.

## Edge cases
- **The US separator is not cosmetic.** A whitespace separator collapses empty fields, so `path` (usually empty) would
  shift every later column. A consumer that re-splits on whitespace reintroduces the exact bug this tool removed.
- **The `5` cross-check is the wrapper's added value and it is a genuine instrument check.** A parser that suddenly
  returns fewer deps than the file lists is caught even though the YAML parsed "successfully". A flow-style
  `deps: [a, b]` cannot be counted by the cheap line count, so it is reported rather than silently under-counted.
- **`HELIX_DEPS_TSV_PY` overrides the helper path, and only in test mode.** The override needs `HELIX_TEST_MODE=1`
  **and** a path that resolves under the temp root (`override_guard.sh`); otherwise it is ignored with a stderr note.
  That is deliberate: a stray variable in production must not be able to swap the parser.
- **`6` covers control characters on purpose.** A field containing US or a newline would forge a record boundary or an
  extra column; refusing is the only safe behaviour for a format that is a wire format for bash.
- **Zero deps is exit `0`,** not an error — an empty `deps: []` is a legal manifest.
- **PyYAML absence is exit `3`, never a fallback parse.** Falling back would silently reintroduce the line-parser class
  of defect.
- **The reader does not execute manifest content** and makes no network calls.

## Internal behaviour
Python reader: load the file with `StrictLoader`, require a mapping at top level and `deps` to be a list (or null),
validate each dep as a mapping of string scalars, reject control characters, then print US-joined fields in a fixed
order.

Bash wrapper: resolve the helper path through `override_guard.sh`, invoke the Python reader, and — on success —
compare the number of emitted records against an independent count of top-level `deps:` list items; mismatch → exit
`5` with nothing on stdout.

## Related scripts
- `scripts/deps_manifest/helix_deps_field.py` — the same strict loader, for reading named fields of one named dep.
- `scripts/deps_manifest/helix_deps_manifest.py` — the engine owning the `StrictLoader` both readers share.
- `scripts/deps_manifest/override_guard.sh` — the production-safe test-override resolution used by the wrapper.
- `scripts/deps_manifest/verify_helix_deps_manifests.sh` — the verifier entry point.
- `Constitution.md` §11.4.31.

## Last verified
2026-12-05T09:00:00Z — `python3 scripts/deps_manifest/helix_deps_tsv.py helix-deps.yaml` → exit `0`, three records
printed with US separators, empty `path` fields preserved (`docs_chain||git@github.com:…|8e0abe8|0`). The sourced
wrapper `cm_hdeps_tsv` was **not** invoked in this pass — **UNCONFIRMED** for the exit-`5` cross-check path.
