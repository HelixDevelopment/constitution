# foreign_uid_cause.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

`foreign_uid_cause.sh` prints, on **one line**, the *measured* reason why this host can or cannot give the
fastcycle safepath / supervisor suites a real foreign uid — a subordinate uid obtained through
`unshare --map-users=auto`.

It exists because those suites used to print a **guessed** SKIP reason. Carry review round 1 (F5) found that
`"no subordinate uid available"` / `"no POSIX ACL support"` were both wrong on the reference host:
`/etc/subuid` **has** an entry and `setfacl` works. What actually fails is the namespace root itself — `chown`
and `setpriv --reuid` get `EPERM` because `kernel.apparmor_restrict_unprivileged_userns=1`. A SKIP must state
the cause it measured (§11.4.6), with the closed §11.4.69 reason code `topology_unsupported`.

## Prerequisites

- `unshare` and `setpriv` on `PATH`. If either is missing the script says so and exits `0` — a missing probe
  tool is itself a measured cause.
- Read access to `/etc/subuid` and `/proc/sys/kernel/apparmor_restrict_unprivileged_userns` (both optional).
- `mktemp -d`; one temporary directory is created and removed before exit. No credentials are touched.

## Usage examples

```bash
bash scripts/fastcycle/tests/lib/foreign_uid_cause.sh
# ok
```

```bash
bash scripts/fastcycle/tests/lib/foreign_uid_cause.sh
# namespace root gets EPERM (chown: Operation not permitted; setpriv: setresuid failed: Operation not permitted); subuid entry present; kernel.apparmor_restrict_unprivileged_userns=1
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | **Always** — this is a probe, never a gate. |

Every failure path (`unshare` missing, `setpriv` missing, `mktemp` failing, EPERM, any other cause) also exits
`0`; the cause is carried in the printed text, never in the status. A caller that reads the exit code as the
verdict would conclude every host is capable. This is a deliberate and documented deviation from the C-001
table, and a reasonable one for a probe — but it means the file cannot be used as a gate.

## Internal behaviour

- **Two capability probes, both inside the namespace**: `chown 1000:1000 <tmpfile>` and
  `setpriv --reuid=1000 --regid=1000 --clear-groups true`. Only when **both** succeed does it print `ok`.
- **Three context facts are gathered separately** so the cause is attributable: whether `/etc/subuid` has an
  entry for the current user (`id -un`), and the value of
  `kernel.apparmor_restrict_unprivileged_userns` when the file exists.
- **Error strings are normalised for the one-line contract**: only the first stderr line is kept, the
  `chown: <path>:` prefix is collapsed to `chown:`, and `(os error N)` suffixes are stripped, so the output
  does not vary with the temporary path.
- **A successful `chown` with a failing `setpriv`** reports `chown ok` plus the `setpriv` cause, so the two
  probes are never conflated into "namespace broken".
- Cleanup is attempted twice (`unshare … rm -rf` then a plain `rm -rf`) so a failed namespace teardown does
  not leak the temp directory.

## Edge cases

- **`/proc/sys/kernel/apparmor_restrict_unprivileged_userns` absent** (non-AppArmor kernel) simply omits that
  clause rather than asserting a value.
- **`id -un` failing** prints `?` and the subuid clause becomes `subuid entry absent for ?`.
- **Rootless-only hosts** with user namespaces disabled by policy will report the EPERM cause, which is the
  shape this script was written for.
- **Not covered:** the script does not test POSIX ACL support (`setfacl`) or any other capability a suite may
  need; it answers only "can this host hand out a real foreign uid".

## Related scripts

- `consumer_required.sh` — the general `topology_unsupported` SKIP helper whose reason text this script makes
  honest.
- The fastcycle safepath and supervisor suites — the callers that embed this one-line cause in their SKIP
  messages.
