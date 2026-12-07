# bridge_supply_chain_check.sh — Bridge dependency registry and install-time refusal API

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:16:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Records the measured supply-chain health of every Bridge dependency at the one place an implementer
actually hits it: **install-time refusal logic**, not a note in a document nobody reads before
running the installer. The file is deliberately both things at once — a **sourceable library** of two
public functions that a future installer calls, and a **standalone CLI** check runnable on its own.

The registry is a closed set of four ids with fixed risk classes: `obra-superpowers` LOW,
`superspec` MEDIUM (pinned-only), `superb` HIGH (pinned archive **plus** a recorded operator vetting
decision), `erophames-superpowers-mcp` PROHIBITED. Every field was re-verified against the live
upstream on 2026-09-22 with captured `gh api` evidence; two fields in the original task brief's
snapshot had gone stale and were corrected rather than carried forward.

## Prerequisites

`bash` only — no `python3`, no `jq` — so sourcing it from any installer is cheap. It is written for
bash 3.2: the registry is a `case` statement, not an associative array, so it sources cleanly on
macOS's stock bash.

## Usage examples

```bash
# standalone: the whole registry
bash scripts/extensions/bridge_supply_chain_check.sh --list

# standalone: one verdict (exit 0 LOW/MEDIUM, 2 HIGH, 1 PROHIBITED, 3 unknown id)
bash scripts/extensions/bridge_supply_chain_check.sh superspec

# library use — the intended installer call shape
. scripts/extensions/bridge_supply_chain_check.sh
bridge_supply_chain_refuse_if_unpinned superspec c20ac6c1a7e4 || exit 1
```

## Edge cases

**An unknown id is refused, never silently tolerated.** `bridge_supply_chain_verdict` returns `3` for
anything outside the registry, and `bridge_supply_chain_refuse_if_unpinned` refuses it too. An
unregistered dependency is by definition one nobody reviewed.

**`superb` is refused unconditionally by the refusal function.** It returns `2` for HIGH risk
regardless of the ref supplied — the function's own comment says "this function alone never
authorises it". Only a separate operator-vetting record, checked by the installer, can clear the
path; this file never provides one.

**The pin heuristic is a heuristic, and its grammar is stated.** A ref counts as pinned when it is a
12–40 character hex commit SHA, or an `https://…/releases/download/…` URL. `main`, `master`, `HEAD`,
`latest` (any case) and the empty ref are not pinned. Anything else with a non-hex character is not
pinned — the check refuses on doubt rather than accepting a branch-shaped ref.

**Exit codes are per-function, not one convention.** The verdict function returns `0` for LOW and
MEDIUM (both adoptable, differently conditioned), `2` for HIGH, `1` for PROHIBITED and `3` for an
unknown id; the refusal function returns `0` allow, `1` PROHIBITED, `3` unknown and `4` not-pinned.
A caller must branch on the specific code, not on "non-zero".

## Internal behaviour

Private helpers (`_bridge_dep_risk`, `_bridge_dep_requires_immutable_pin`, `_bridge_dep_reason`,
`_bridge_ref_is_pinned`) hold the registry as data plus prose. `bridge_supply_chain_verdict` prints
one `VERDICT: <RISK> …` line and returns the class code; `bridge_supply_chain_refuse_if_unpinned`
prints `ALLOW`/`REFUSE` naming the exact reason and returns the installer-facing code. Nothing here
touches the filesystem or the network, and every refusal names its reason so an operator reads the
cause instead of guessing at it.

## Related scripts

`install_speckit_superpowers_bridge.sh` (sources this file and calls the refusal function before any
L4 write) · `probe_bridge_layers.sh` and `validate_bridge.sh` (the measured layer state this registry
classifies dependencies for).

## Last verified

2026-09-22.
