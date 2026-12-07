# install_speckit_superpowers_bridge.sh — HXC-159 Bridge layer installer (L3 + L4)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T15:49:56Z |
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

Installs, or — when the layer is already present — **verifies** the two Bridge layers that the fresh
probe found to be this project's actual remaining installation scope: **L3 SuperSpec**
(`WangX0111/superspec`, orchestration) and **L4 SuperB** (`RbBtSn0w/spec-kit-extensions`, discipline).

The two layers are treated completely differently, and that asymmetry is the whole point of the
script. L3 is measured WIRED, so the L3 step is **validate-and-skip**: it installs only if the probe
report says L3 is genuinely absent, and then only from a pinned ref. L4 is DESIGNED-ONLY and the
supply-chain library classifies it HIGH, so its refusal function refuses it unconditionally —
therefore an L4 install requires a **separate, explicit operator-vetting-decision record** supplied on
the command line. With no such record the script writes nothing for L4 and reports the refusal as the
correct default state, not as a failure.

There is deliberately **no L5 step**. L5 (a "SuperBridge MCP" server) was measured NONEXISTENT as
software by two independent derivations; a step that can never succeed is a defect, not a TODO.

## Prerequisites

`bash`, `python3` (report assembly and JSON parsing), the `specify` CLI (or `$SPECIFY_BIN`), and
`bridge_supply_chain_check.sh` sitting next to this script — it is **sourced, never copied**. When
`--report-file` is not supplied, `probe_bridge_layers.sh` must also be present beside it.

## Usage examples

```bash
# default state: verify L1/L2/L3, leave L4 un-vetted (correct, exit 0)
bash scripts/extensions/install_speckit_superpowers_bridge.sh

# never mutate: run every check, record what would have run
bash scripts/extensions/install_speckit_superpowers_bridge.sh --dry-run

# inject a synthetic layer report (the paired test does this; §11.4.84 sandboxing)
bash scripts/extensions/install_speckit_superpowers_bridge.sh --report-file /tmp/report.json

# the only shape that may attempt an L4 install: pinned archive + recorded vetting decision
bash scripts/extensions/install_speckit_superpowers_bridge.sh \
  --superb-from https://example.invalid/releases/download/v1.9.0/superpowers-bridge.zip \
  --superb-vetted-by 'operator:jdoe — vetted 2026-09-22 per HXC-159 T-B2.02'
```

Exit `0` when L1/L2 are WIRED and L3 is WIRED (installed-or-already-present) — an un-vetted L4 is
**not** a failure. Exit `1` when L1/L2 are not WIRED, `specify` is unavailable, L3 could not be
confirmed or installed, an attempted L4 install failed, or the closing RS-19 verification did not
hold. An unrecognised argument exits `2` — one of the two codes this script uses for a refusal that
its own header's exit list does not enumerate (see *Edge cases*).

## Edge cases

**`--superb-from` without `--superb-vetted-by`** is a partial override and is refused: the vetting
record and the pinned source are a pair, and supplying one never authorises the other.

**A relative path argument is resolved against the caller's cwd, before the `cd` into `--root`.**
`abs_local_source` rewrites an existing relative path to an absolute one and leaves URLs alone. It
emits a warning in the two cases it cannot resolve safely: a relative value that does not exist in
the caller's cwd (it is passed unchanged and will therefore resolve against `--root`), and an
existing local path shaped like scp-style `user@host:path` (treated as remote). That second warning
advises an **absolute** path only: a `./`-relative form still matches `user@host:path` and is still
treated as remote, so advising `./<value>` would send the operator in a circle (CON-005).

**The probe report path is parsed from the probe's own stdout** (`report written: <path>`), never
taken as "the newest directory under `bridge_layers/` by sort". This checkout is shared by
concurrent tracks that may run the same probe at the same moment, and a lexicographic "latest"
races a sibling's in-flight run-id directory into a false "no report" fatal.

**Re-running against an already-satisfied state is a pure no-op** producing the identical evidence
shape, so the script is safe to run any number of times.

## Internal behaviour

1. Clears the caller's repository-locating `GIT_*` variables (the git-env-hermetic prelude), then
   resolves `--root`, `--report-file`, `$SPECIFY_BIN` and the two `--superb-*` values to absolute
   form before changing directory.
2. Creates `qa-results/hxc159/bridge_install/<UTC run-id>/` and both evidence files immediately, so a
   later fatal still leaves a record of why.
3. Sources `bridge_supply_chain_check.sh`; a missing library is fatal rather than an inline
   re-implementation.
4. Obtains the layer report — injected via `--report-file`, else a fresh `probe_bridge_layers.sh`
   run whose own stdout supplies the report path.
5. Evaluates L1/L2 first and refuses on either being unwired; then the L3 validate-and-skip; then L4
   only with both `--superb-*` values present, honouring `--dry-run`.
6. Writes `install_report.json` (per-layer outcome) plus `install.log` (every check, decision and
   command), and re-verifies the runtime signature before exiting.

## Related scripts

`bridge_supply_chain_check.sh` (sourced refusal library) · `probe_bridge_layers.sh` (layer report) ·
`validate_bridge.sh` (the 8-check self-validation) ·
`install_speckit_superpowers_bridge_test.sh` (unit, integration, gate-logic and chaos coverage of
this installer).

## Last verified

2026-12-06 (CON-005: the scp-shaped warning now advises an absolute path, the only form the
classifier accepts; earlier 2026-11-04 N4 `abs_local_source` warnings; 2026-09-22).
