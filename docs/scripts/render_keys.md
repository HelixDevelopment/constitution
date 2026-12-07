# render_keys.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:40:00Z |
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

`render_keys.py` computes, verifies and stores a **content-addressed key per rendered twin** — the "key
half" of T062.

The problem it solves is the one mtime-only freshness checks cannot: a regenerated export whose source did not
change has a newer mtime and looks fresh, while a *changed* source whose export was not regenerated looks
fresh too if the export is newer than the source but predates the last source edit inside the same second.
A per-twin key over the source's content answers "does this export correspond to this source" instead of
"which file has the later timestamp".

Plan.md T-C12; tasks.md T080; SC-002, FR-022.

## Prerequisites

- `python3`, a `--source` file and (for `check`) a recorded key sidecar.
- No dedicated contract file exists; `tests/fixtures/render_keys/README.md` defines the wire format and is
  authoritative — if this guide and that README diverge, the README wins.

## Usage examples

```bash
python3 scripts/fastcycle/docs/render_keys.py compute --source doc.md --out key.json
python3 scripts/fastcycle/docs/render_keys.py check --source doc.md --key key.json
python3 scripts/fastcycle/docs/render_keys.py store --source doc.md --key-dir keys/
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The key was computed / the recorded key still matches (**FRESH**). |
| `1` | A finding — the recorded key does not match the source (**STALE**), i.e. the export is out of date. |
| `2` | Usage error — a malformed (present but unparseable) sidecar, or bad arguments. |
| `4` | `BLIND` — a required `--source` file cannot be read at all. |

The `2` / `4` split is the contract's own distinction between **failure classes**: an unreadable source is
blindness (nothing can be compared), a present-but-unparseable sidecar is malformed input. A caller that
merges them loses the ability to tell "someone corrupted the key file" from "the document was deleted".

## Internal behaviour

- **The key is over source content, not over the output.** Regenerating an export from unchanged source
  yields the same key, so a regeneration that changed nothing is not reported as a change — the opposite of
  mtime behaviour.
- **T062 is only half-wired, deliberately.** This tool does **not** edit
  `scripts/testing/sync_all_markdown_exports.sh`; the mtime-AND-key freshness gate inside that script is
  T081's separate later task. The scoping is §11.4.240 producer ≠ verifier: the tool that computes a key is
  not the tool that decides to trust it.
- **The RED test's C1/C2 sections exercise the existing exporter directly** (today's mtime-only behaviour and
  the must-be-preserved all-four-formats regeneration) and pass regardless of this file. Only C3 (a changed
  source with an untouched key sidecar must be caught **STALE**) and C4 (the parallel cases) depend on this
  module — so a green run that skips C3/C4 proves nothing about keys.

## Edge cases

- **A source edited and then reverted** yields the original key: content-addressed, so a no-op round trip is
  correctly "not stale".
- **A sidecar for a twin that no longer exists** is not an error of this tool; it is a stale sidecar the
  caller must reap.
- **Identical content in two twins** produces identical keys — dedup is a consequence, not a feature to rely
  on for identity.
- **A source that is a directory** is a usage error, never an empty hash.

## Related scripts

- `scripts/testing/sync_all_markdown_exports.sh` — the exporter whose freshness gate T081 will wire to these
  keys (untouched by this tool).
- `lib/fc_common.py` — the `body_hash`/`run_meta` split this key follows.
- `scripts/fastcycle/context/evidence_ref.py` — the same "hash the inputs, redo only on change" model for
  evidence rather than exports.
