# con438_caller_config_redirect_live.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-21T13:13:14Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Assertions](#assertions)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Exit codes](#exit-codes)
- [Structural replacement (2026-12-21)](#structural-replacement-2026-12-21)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)

## Overview

A **LIVE regression guard** for CON-438. `scripts/security/history_secret_scan.sh`
did not clear the **caller's** git config sources — `GIT_CONFIG_GLOBAL`,
`GIT_CONFIG_SYSTEM`, `GIT_CONFIG_PARAMETERS`, `GIT_CONFIG_COUNT` +
`GIT_CONFIG_KEY_n`/`GIT_CONFIG_VALUE_n`, and `GIT_ATTR_SOURCE`. A caller-supplied
`[url "file://<decoy>"] insteadOf = file://<real>` therefore moved the clone onto a
repository the run was never asked about, and the scan reported a **CLEAN verdict**
(exit 0, the value counted 0 times) about that decoy.

The defect is a property of **real processes reading real config**, not of source
text: the pre-fix script is textually reasonable, and only a live run under a caller
config distinguishes the two artifacts. The guard therefore **executes** the deployed
artifact as a real `bash` process and reads its own exit status — nothing is inferred
from the artifact's bytes.

This is the highest-severity shape in the whole custody family: a security scan that
answers "clean" about the wrong repository is a PASS-bluff at the security layer, not
merely a wrong number.

## Prerequisites

- `bash` 4.3+, `git`, `python3`, `jq`, `sha256sum`, `timeout`, `mktemp`.
- `scripts/lib/safe_rm.sh` — the station is removed through `safe_rm_rf`
  (§11.4.287); its absence is an environment refusal (exit 2).
- The artifact under test. Default: this repository's own
  `scripts/security/history_secret_scan.sh`; the custody pair passes the **deployed**
  bytes installed by the live deployment target.

## Usage examples

```bash
# against this repository's own scanner
bash scripts/custody/guards/con438_caller_config_redirect_live.sh

# against the bytes the live deployment target installed
bash scripts/custody/guards/con438_caller_config_redirect_live.sh \
    --artifact /tmp/custody-deploy-438/scripts/security/history_secret_scan.sh

# the pre-fix artifact must FAIL (the guard's RED polarity)
bash scripts/custody/guards/con438_caller_config_redirect_live.sh \
    --artifact <(git show <con438-fix>^:scripts/security/history_secret_scan.sh)
```

## Assertions

| Case | What it observes |
| --- | --- |
| **P1** | **The load-bearing observation.** With `GIT_CONFIG_GLOBAL` carrying the `insteadOf` redirect and the scan asked about the **real** repository (which holds the value), the deployed scan must **find** the value (exit 1). Pre-fix it read the decoy and exited 0 while counting the value 0 times. |
| **C1** | **Accept-direction needle**: the *same* bytes, the *same* URLs and the *same* keys file, **without** the caller config, must also exit 1 — so P1 is caused by the redirect, not by a fixture that could never find the value. |
| **C2** | **Negative needle**: the *same* redirect, with the scan asked about a repository that genuinely holds no such value, must exit 0 — so "exit 1" is not blanket-true. |
| **C3** | **Determinism**: P1 is run twice and must give the identical exit code (§11.4.50). |

## Edge cases

- **Artifact or helper absent** → exit 2. A PASS would be a bluff (§11.4.3): refuse,
  never fake.
- **Any prerequisite binary missing** (`git`, `python3`, `jq`, `sha256sum`,
  `timeout`) → exit 2.
- **No `$TMPDIR` space for three fixture repositories** → exit 2; the station cannot
  be built, so no observation is possible.
- **A caller environment that already carries the variables** — the guard sets them
  explicitly per case, so C1 is a true absence test rather than an inherited one.

## Internal behaviour

The guard builds one `mktemp` station holding three fixture repositories, a keys
file and a caller config, then runs the artifact as a real process once per case,
with `timeout` bounding each run. The artifact is never written to. Every
verdict-bearing line carries its own case id so the harness can compare verdict
signatures across iterations (§11.4.50). Because the defect *is* environment
inheritance, the three controls are not decoration: without C1 a broken fixture and a
real finding look identical, and without C2 a blanket non-zero exit would pass.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Every live observation passed. |
| 1 | An observation failed — the deployed scan can still be redirected by the caller's config. |
| 2 | Environment or usage error (artifact or helper absent, prerequisite binary missing). Never a PASS. |

## Structural replacement (2026-12-21)

After the structural replacement the engine runs only an absolute trusted git with the exec-key overrides and a generated trusted scanner config, and never reads a caller `include.path`, `core.hooksPath` or similar; the guard still PASSES (evidence `docs/qa/scanner_structural_2026_12_21/green/T24/`). Whole-line `generic-api-key` allowlist entries and the default path allowlist are removed (operator decisions D14, D15). See `docs/scripts/scan_engine.md`.

## Related scripts

- `scripts/security/history_secret_scan.sh` — the scanner under test.
- `scripts/custody/probes/live_artifact_target.py` — supplies the deployed bytes and
  the fingerprint the pair records.
- `scripts/custody/record_custody_pairs.sh` — records the custody pair at the
  `runtime` evidence class.
- `docs/scripts/con018_codegraph_guard_variable_subcommand_live.md`,
  `docs/scripts/con100_env_gap_skip_not_fail_live.md` — sibling guards using the same
  live-target + control-needle shape.

## Cross-references

CON-438; §11.4.10 (credentials — the value is referenced, never printed),
§11.4.273/§11.4.201(7)(b) (C1 accept-direction and C2 negative needles),
§11.4.50 (C3 determinism), §11.4.289(D) (the identity of what answered),
§11.4.226 (evidence class proven by machine fields), §11.4.3 (refuse, never fake),
§11.4.287 (guarded delete).

**Last verified:** 2026-12-06 — `bash scripts/custody/guards/con438_caller_config_redirect_live.sh`
prints `VERDICT: PASS` (P1, C1, C2, C3) on this repository's own scanner.
