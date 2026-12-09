# CM-HOST-LIMITS-DERIVED — host-dependent limits must be derived, overridable or justified

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 |
| Status | active (gate implemented; ratchet baseline seeded) |

## What it checks

Every host-dependent number in tracked code — memory and disk floors, heap sizes, job counts,
thread reserves, load/PSI thresholds, timeouts, sleeps, retry counts, batch sizes — must be one of:

- **derived** from capacity measured at run time (`nproc`, `MemTotal`, `MemAvailable`, `RLIMIT_NPROC`,
  `df`, load), normally through `scripts/lib/host_capacity.sh`;
- **overridable** by an environment variable or flag (the value is consumer DATA, §11.4.35);
- **annotated** `host-limit: <derived|override|constant|test-fixture> <reason>` on the line or on a pure
  comment line directly above it (the reason is required);
- or **listed in the ratchet baseline** `config/host_limits/baseline.tsv` (pre-existing debt that may only shrink).

A new literal in code that is none of these makes the gate FAIL and names `path:line`.

## Usage

```
bash scripts/gates/cm_host_limits_derived.sh [--root DIR] [--baseline FILE]
```

Exit codes: `0` PASS, `1` FAIL (new literal), `2` BLIND (scanner self-test failed, empty corpus,
missing baseline, or any scanner error — never a pass).

The instrument is `scripts/host_limits/scan_host_literals.py`. It runs its own control needles
(9 positive, 3 negative) before every scan and refuses to report if any fails.

## Shared helper

`scripts/lib/host_capacity.sh` (POSIX sh) holds the formulas, each clamped:

| Quantity | Formula |
| --- | --- |
| memory ceiling | 60% of MemTotal (§12.6) |
| reserve cores | max(1, cores / 8) |
| thread reserve | clamp(5% of RLIMIT_NPROC, 64, 1024) (§12.12) |
| jobs | min over cores-reserve, (MemAvailable ∧ ceiling) / per-job, (nproc limit − used − reserve) / threads-per-job; ≥ 1; `HELIX_JOBS` overrides downward |
| timeout scale (×100) | clamp(max(100, 400/cores) × max(100, load×100/cores) / 100, 100, 1000); `HELIX_TIMEOUT_SCALE` (≥ 100) overrides |
| disk floor | max(2 × expected write, min(5% of volume, 60 GiB), 1 GiB) |
| memory floor | capped at the ceiling (exit 3 when capped) |

Tests: `scripts/lib/test_host_capacity.sh` (weak 2 cores / 4 GiB, medium, strong 128 cores / 1 TiB,
tiny-ulimit profiles) and `scripts/lib/test_host_capacity_mutation.sh` (paired mutations).

## Paired test

`scripts/gates/cm_host_limits_derived_mutation_test.sh` builds fixture repositories and checks:
golden-FALSE (derived / override / annotated / comment-carrier lines PASS), golden-TRUE (a new
`timeout 30` FAILs and is named), baselined literal PASS, annotation without a reason FAIL, BLIND on an
empty corpus and on a missing baseline; then six scanner mutations, each of which must be killed.

## Honest boundary (§11.4.6)

The scanner is a regex census, not a parser. It finds host-dependent numbers by shape, so it has
false positives (for example `*_LOADED=1` matched as load) and can miss a literal spelled in an
unusual way. The baseline records current debt; it does not claim every baselined line is wrong.
The full enumeration with a per-row class is `docs/host_limits/enumeration.tsv`.
