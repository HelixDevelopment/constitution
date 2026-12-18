# fixture_contain.sh and fixture_launch.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T20:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [What is covered and what is not](#what-is-covered-and-what-is-not)
- [Tests](#tests)

## Overview

`scripts/lib/fixture_contain.sh` re-runs a fixture script (the SUT) inside a bubblewrap sandbox built from an empty root, so a
defect in the fixture cannot change the caller's repository. `scripts/lib/fixture_launch.py` runs before bubblewrap: it closes
inherited descriptors, joins a new session keyring, sets `RLIMIT_CORE` to (1, 1), and loads a seccomp denylist through libseccomp
(`--seccomp`). Inside the sandbox the SUT calls `fixture_contain.sh probe`, which refuses (exit 2, message starting `probe:`) when the
sandbox is weaker than designed: host namespace inodes, mounts, environment, descriptors, stdin, capabilities, seccomp, sockets.

## Usage

```bash
bash scripts/lib/fixture_contain.sh run <script under scripts/gates/> [args...]   # from the SUT's own preamble
bash scripts/lib/fixture_contain.sh probe                                          # inside the sandbox only
python3 -I scripts/lib/fixture_launch.py selfcheck | dump | session-id | child-test [--control]
```

Environment: `HELIX_FIXTURE_ROBIND` (colon list of absolute paths bound read-only; sockets, fifos and devices are refused),
`HELIX_FIXTURE_PASSENV` (names passed into the sandbox; bus, agent, `GIT_*` and `LD_*` names are refused).

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | the SUT's own exit status 0 |
| 1 | the SUT's own status (any non-zero status of the SUT is passed on) |
| 2 | a defect: the probe refused, the sandbox arguments were rejected although a minimal sandbox works, a bad `HELIX_FIXTURE_ROBIND`, or the scratch directory could not be removed |
| 77 | no usable sandbox on this host (bubblewrap missing, user namespaces off, libseccomp unusable): nothing was run; SKIP `topology_unsupported` |

## What is covered and what is not

See `docs/findings/fixture_containment_inventory.md` (closed covered list with the probe check of each row, and the KNOWN-UNCOVERED
list). The seccomp filter is a denylist. A SIGKILL of the helper leaves its scratch directory; exit, TERM, INT and HUP remove it.

## Tests

`tests/test_fixture_containment.sh` (the SUT cannot change its caller; 100+ mutants), `tests/test_fixture_containment_channels.sh`
(per-channel helper and launcher mutants and the reviewer probes, with a stub SUT), `tests/test_fixture_launch_filter.sh` (the filter
unit test).
