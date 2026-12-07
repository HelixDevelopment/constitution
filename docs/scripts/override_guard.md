# deps_manifest/override_guard.sh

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
Production-safe **test-override resolution** (§11.4.276 round 5, finding M-3).

It exposes one function, `cm_hdeps_override <ENV_NAME> <default-path>`, which prints the helper path a caller should
use. The environment override named by `<ENV_NAME>` is honoured **only** when **both** conditions hold:

1. `HELIX_TEST_MODE=1`, **and**
2. the override path resolves (`readlink -m`) **under the temp root** (`${TMPDIR:-/tmp}`).

Otherwise the override is **ignored** with a note on stderr, and the real default path is printed.

The reason is a specific production hazard: a stray variable left in a production environment must not be able to swap
the manifest parser for something else. Test seams that honour any override give an attacker (or an unlucky `.bashrc`)
a way to redirect a verifier at an arbitrary file.

This is a **library**: it is sourced, not executed, and provides one shell function.

## Prerequisites
- `bash`, `readlink`.
- Sourcing it: `source scripts/deps_manifest/override_guard.sh`.

## Usage examples
```bash
source scripts/deps_manifest/override_guard.sh

# production: whatever HELIX_DEPS_TSV_PY says, the default is printed
py="$(cm_hdeps_override HELIX_DEPS_TSV_PY "$HERE/helix_deps_tsv.py")"

# test: the override is honoured because it is under /tmp and HELIX_TEST_MODE=1
HELIX_TEST_MODE=1 \
HELIX_DEPS_TSV_PY=/tmp/fake/helix_deps_tsv.py \
  bash -c 'source override_guard.sh; cm_hdeps_override HELIX_DEPS_TSV_PY /real/helix_deps_tsv.py'
```

## Output
Exactly one line on **stdout**: the path to use. A rejected override additionally writes a note on **stderr**, so a
caller capturing stdout never has its path polluted by the warning.

## Exit codes
None — the function returns a path and always succeeds. A caller that needs to know whether the override was honoured
must compare the printed path against its default, or inspect stderr.

## Edge cases
- **Both conditions are required, and the second one is the interesting half.** `HELIX_TEST_MODE=1` alone is not
  enough: an override pointing at `/etc/passwd` or at a repository file is refused even in test mode. Conversely a
  `/tmp` path without `HELIX_TEST_MODE=1` is also refused.
- **`readlink -m` is the correct resolver here, not `readlink -f`.** `-m` resolves a path that need not exist, so a
  test can name a not-yet-created helper; `-f` would return empty for a missing file and the containment check would
  then have nothing to compare.
- **A symlink inside `/tmp` pointing outside it is judged on its resolved target**, so the containment check cannot be
  defeated by a link whose lexical path looks safe.
- **The default is always printed on rejection.** A caller never receives an empty string it would then have to
  handle; it silently gets the safe path plus a warning.
- **This guards test seams, not security boundaries.** It stops accidents and stray variables; it is not a sandbox. A
  caller running in an environment where the attacker can set both `HELIX_TEST_MODE` and a `/tmp` path has already lost
  more than this function can protect.
- **The same pattern is reused by the other override seams in this directory** (`HELIX_DEPS_TSV_PY`, and the analogous
  force-no-YAML switches), which is why it is a shared file rather than a few lines inline.

## Internal behaviour
1. Read the named environment variable.
2. If it is empty → print the default.
3. If `HELIX_TEST_MODE` is not `1` → print the default and a stderr note.
4. Resolve the override with `readlink -m`; if the resolved path is not under `${TMPDIR:-/tmp}` → print the default and a
   stderr note.
5. Otherwise print the resolved override.

## Related scripts
- `scripts/deps_manifest/helix_deps_tsv.sh` — the wrapper that calls this before invoking the Python reader.
- `scripts/deps_manifest/helix_deps_tsv.py`, `helix_deps_field.py` — the readers whose force-no-YAML switches follow the
  same "test-mode-only" discipline.
- `scripts/deps_manifest/verify_helix_deps_manifests.sh` — the verifier entry point.
- `Constitution.md` §11.4.276, §11.4.35.

## Last verified
2026-12-05T09:00:00Z — behaviour read from source and cross-checked against the documented contract in
`helix_deps_tsv.sh`'s header (`HELIX_DEPS_TSV_PY overrides the helper path (tests only: needs HELIX_TEST_MODE=1 and a
path under the temp root, see override_guard.sh)`). Not invoked directly in this pass — **UNCONFIRMED** for a live
override-honoured / override-refused pair.
