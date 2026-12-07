# cm_install_upstreams_on_clone_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:21:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview
The paired §1.1 meta-test for `cm_install_upstreams_on_clone.sh`
(`CM-INSTALL-UPSTREAMS-ON-CLONE`, §11.4.36). The gate's condition is the JOIN "every
upstream the tree DECLARES is INSTALLED as a push target", so every case builds a throwaway
**git repository** with real configured remotes and real recipe files — the tree the gate
judges. The harness never touches the real repository's remotes.

## Prerequisites
`bash`, `git`, `python3`, `mktemp`.

## Usage examples
```bash
scripts/gates/cm_install_upstreams_on_clone_mutation_test.sh
# exits 0 only when every case holds AND every mutant is caught
```

## Edge cases
- `G2` is the only divergence: a recipe declaring a URL no remote pushes to — the skipped
  `install_upstreams` invocation — and it must FAIL.
- `G4`/`G5` require `SKIP` (exit 3): no `upstreams/` directory, or a directory with no
  `*.sh`. §11.4.36 binds only a tree that declares recipes, and a null is not a pass.
- `G6` exercises the legacy `Upstreams/` spelling (§11.4.29 transition); `GM4` removes the
  fallback so `G6` fails, proving the transition support is live.
- `CM_UPSTREAMS_GATE_UNDER_TEST` overrides the gate path for the mutants.

## Internal behaviour
1. Six cases run against the real gate (installed, not-installed, no declaration, no dir,
   empty dir, legacy dir).
2. Five mutants are generated and must each be caught: `GM0` identity, `GM1` the
   installed-URL check disabled, `GM2` the declares-nothing check disabled, `GM3` the
   vacuous SKIP promoted to PASS, `GM4` the legacy fallback dropped.
3. Output is `PASS:`/`FAIL:` lines plus `SUMMARY pass=N fail=M`. Measured 2026-12-06:
   `SUMMARY pass=11 fail=0`.

## Related scripts
- `scripts/gates/cm_install_upstreams_on_clone.sh` — the gate under test.
- `scripts/sync/verify_upstream_parity.sh` — §11.4.299, parity after a push.
- `docs/scripts/cm_install_upstreams_on_clone.md` — the gate's guide.

## Honest boundary
Throwaway repositories prove the gate can see a declared-but-uninstalled upstream; they do
not prove any real remote reachable or any push successful.

**Last verified:** 2026-12-06 (`pass=11 fail=0`).
