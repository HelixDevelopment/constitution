# cm_lumen_scoped_fresh.sh — CM-LUMEN-SCOPED-FRESH gate

**Revision:** 1
**Last modified:** 2026-12-07T15:11:22Z

| Field | Value |
| --- | --- |
| Gate | `CM-LUMEN-SCOPED-FRESH` (constitution §11.4.275(B)) |
| Script | `scripts/gates/cm_lumen_scoped_fresh.sh` |
| Paired §1.1 mutation test | `scripts/gates/cm_lumen_scoped_fresh_mutation_test.sh` |
| Deferral retired | `OWED-GATE-099` |
| Last verified | 2026-12-07 |

## Overview

Asserts that the semantic (Lumen) index **scope** is *generated* from the same class source as the
structural scope and is *fresh* — i.e. the tracked ignore artifact is the sanctioned generator's own
output for the tracked scope DATA, carries a provenance stamp matching that DATA, still excludes the
mandated classes, and (when a Lumen index exists for the project) is not older than the code it
describes.

§11.4.275(B) requires the semantic scope to be generated "from the SAME class source as the
structural scope … so third-party and secret classes are excluded identically". The failure mode is
silent: nothing errors when the scope drifts, the index simply stops covering (or starts covering) a
class. This gate is the signal.

## Prerequisites

- `bash`, `python3` (stdlib only).
- The sanctioned generator at `scripts/lumen/gen_lumenignore.py` — it is **invoked, never
  re-implemented** (§11.4.74). A missing generator is `BLIND`, not a pass.
- A project that maintains a semantic index declares its scope at `config/lumen/scope.json`
  (override with `--scope`).

## Usage examples

```bash
# normal run (this repository)
./scripts/gates/cm_lumen_scoped_fresh.sh

# a host with no Lumen index at all — skip only the freshness assertion
./scripts/gates/cm_lumen_scoped_fresh.sh --no-freshness

# a different scope/artifact pair with a tighter freshness ceiling
./scripts/gates/cm_lumen_scoped_fresh.sh \
  --root /path/to/project \
  --scope config/lumen/scope.json \
  --ignore .lumenignore \
  --ttl-hours 24 --json

# prove the gate is load-bearing
bash scripts/gates/cm_lumen_scoped_fresh_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND / config error · `3` SKIP (no semantic scope declared —
explicitly **not** a pass, §11.4.96 latent binding).

## What it asserts

| Check | Condition | Failure means |
| --- | --- | --- |
| `present` | scope DATA exists | scope declared but no generated artifact → FAIL |
| `regenerates` | generator output for the scope DATA is byte-identical to the tracked artifact | the artifact is hand-edited, stale, or generated from other DATA |
| `stamp` | `# scope-sha256:` equals `sha256(scope DATA)` | artifact and provenance line describe different DATA |
| `needle` | positive `/.git/` found, negative fabricated token not found | the instrument cannot see the artifact → BLIND, never PASS |
| `mandated-vcs` | `.git` excluded (only when the tree has one) | VCS metadata entering an index |
| `mandated-submodules` | `submodules/` or `upstreams/` excluded (only when present) | third-party code entering a first-party index (§11.4.79) |
| `mandated-secret-env` | `.env` class excluded (**unconditional**) | §11.4.10 secret class reachable by the indexer |
| `fresh` | index newer than the newest in-scope source and within `--ttl-hours` | the index is stale relative to the code it describes |

`--no-freshness` skips the last row only; freshness is then neither claimed nor denied.

## Edge cases

- **No scope DATA at all** → `SKIP` (3). A project that maintains no semantic index is latent under
  §11.4.96; absence is never evidence the scope *was* correct.
- **Scope DATA present, artifact missing** → `FAIL` (1). A declared scope that emits nothing
  constrains nothing.
- **Generator errors** → `BLIND` (2). A broken generator proves nothing about the artifact.
- **Structural classes absent from the tree** (`mandated-vcs`, `mandated-submodules`) → per-check
  `SKIP` line, not a failure. Demanding the exclusion of a class the tree cannot contain would be a
  §11.4.201(1) false-positive refusal. The secret class is the deliberate exception: a `.env` can
  appear at any time, so its exclusion is a data-safety invariant, not a property of today's tree.
- **No Lumen index registered for the project** → `fresh` reports `SKIP` with the reason; the other
  checks still decide the verdict.

## Internal behaviour

1. Resolves `--root` (default: this repository) and derives the scope / artifact / generator paths.
2. Regenerates the artifact into a `mktemp -d` and removes it on exit — the tracked artifact is
   **never written** (§11.4.84).
3. Compares with `cmp`; on difference prints the first 40 diff lines so the drift is diagnosable in
   one step (§11.4.201(5)).
4. Verifies the provenance stamp against the scope DATA's own sha256.
5. Runs the control needles before any "clean" verdict, so a blind read can never be reported as a
   pass (§11.4.201(6)–(7), §11.4.273).
6. Runs the tree-aware mandated-class assertions.
7. Optionally locates the project's Lumen `index.db` through Lumen's own `projects` registry and
   compares index mtime with the newest in-scope source file.

Everything is read-only toward the project. No index is opened for writing, no server is started.

## Related scripts

- `scripts/lumen/gen_lumenignore.py` — the only sanctioned producer of the artifact this gate checks.
- `scripts/gates/cm_lumen_model_proven.sh` — sibling gate: proves the embedding model *behind* the
  index actually produced vectors (a scope with no model is still useless).
- `scripts/lumen/lumen_mcp.sh` — the only sanctioned MCP route; refuses an unindexed project.
- `scripts/gates/cm_codegraph_single_writer.sh` — the structural-index analogue of the one-writer
  discipline.
