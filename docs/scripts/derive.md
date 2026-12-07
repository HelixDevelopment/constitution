# catalog-engine/lib/derive.py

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
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Cluster/component taxonomy derivation (the §2 cluster rule). It loads a **PROJECT-injected** taxonomy config (a
keyword → cluster map) and derives the cluster and component bucket for a record from its `name`, `feature_class` and
tokens.

§11.4.28 is the whole point: **the engine knows NO clusters**; the project injects them. A shipped cluster vocabulary
would couple the universal engine to one consumer's product taxonomy.

It is a **library**: `load_taxonomy(path)` returns a `Taxonomy` object exposing `cluster_for(record)`.

## Prerequisites
- `python3` (stdlib only: `json`, plus a **minimal YAML fallback** rather than a PyYAML dependency).
- A taxonomy file (YAML or JSON) mapping keywords to clusters.

## Usage examples
```python
from lib.derive import load_taxonomy

tx = load_taxonomy("config/catalog-taxonomy.yaml")
cluster, component = tx.cluster_for(record)
```

## Outputs
A `(cluster, component)` pair. When the taxonomy cannot place a record the result is **`uncategorised`**, never a
guess: an unclassified record is an honest signal that the injected taxonomy is incomplete, whereas a fabricated
cluster is a false statement in the catalog.

## Exit codes
None — it is a pure function library with no entry point.

## Edge cases
- **`uncategorised` is a finding about the taxonomy, not an engine defect.** If a large share of a project's records
  land there, the keyword map is thin. Fixing that is a consumer-side task; patching the engine to guess is the
  failure mode §11.4.28 forbids.
- **The YAML support is a minimal fallback, not a YAML engine.** A taxonomy that uses advanced YAML features
  (anchors, multi-document streams, complex keys) may not load as expected. If in doubt, supply JSON — it is parsed by
  the stdlib without a fallback.
- **`feature_class` participates in derivation**, so a record whose `feature_class` is `None` derives from `name` and
  tokens alone. That is exactly why `validators/validate_catalog.py` asserts
  `bad.feature_class is None` on the golden-bad fixture: a deriver that invents a class there would also over-classify
  real records.
- **No side effects** — it reads the taxonomy once at load time and then answers queries from memory.
- **Derivation is deterministic.** The same taxonomy and the same record always yield the same pair; nothing here
  consults the clock, the environment, or git.

## Internal behaviour
1. `load_taxonomy(path)` reads the file (JSON first; a minimal indentation-aware YAML fallback when JSON fails) and
   builds the keyword → cluster map.
2. `cluster_for(record)` tokenises `name`, consults `feature_class`, matches against the keyword map, and returns the
   cluster plus the component bucket.
3. A record matching nothing returns `("uncategorised", …)`.

## Related scripts
- `scripts/catalog-engine/lib/scan.py` — the caller that annotates each record with this pair.
- `scripts/catalog-engine/lib/render.py` — renders the hierarchy (`TYPE → CLUSTER → COMPONENT → record`), so this
  module determines the catalog's middle two levels.
- `Constitution.md` §11.4.28, §11.4.35.

## Last verified
2026-12-05T09:00:00Z — exercised through `validators/validate_catalog.py`, which asserts the derived
`feature_class` on both fixtures: `[PASS] good.feature_class == audio_output` and
`[PASS] bad.feature_class is None`, `VERDICT: GREEN`. A direct `load_taxonomy` call against a project taxonomy was
**not** made in this pass — **UNCONFIRMED** for a real keyword map.
