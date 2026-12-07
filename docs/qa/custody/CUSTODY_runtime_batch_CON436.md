# Custody runtime batch — CON-436 (measured, NOT closed)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T23:40:00Z |
| Status | active |

## Table of contents

- [What was delivered](#what-was-delivered)
- [Verified (GREEN direction, HEAD artifact)](#verified-green-direction-head-artifact)
- [Why no pair was recorded — measured instrument limit, not a guess](#why-no-pair-was-recorded-measured-instrument-limit-not-a-guess)
- [Next step (one bounded action)](#next-step-one-bounded-action)

Status: **OPEN — no pair recorded.** This note records measured facts so the next
worker starts from evidence instead of re-deriving it. Nothing here claims a
closure, a pair, or a verdict that does not exist.

## What was delivered

`scripts/custody/guards/con436_fetched_ref_collision_live.sh` — a LIVE guard for
CON-436 (`history_secret_scan.sh`: the forced fetch of remote #2 overwrote a ref
remote #1 held under `refs/fetched/r1/`, hiding the commit reachable only from
it). It builds three real bare repositories (remote #1 occupying
`refs/fetched/r1/heads/x` with the secret commit, remote #2 with branch `x`, and
a plain repository carrying the same token on a normal branch), runs the
DEPLOYED artifact as a real bash process, and reports per-case verdicts with
its own case ids.

Declared as item DATA (not as a closure):
`scripts/custody/record_custody_pairs.sh` (`ITEM_SUBJECT` / `ITEM_GUARD` /
`ITEM_ORIGIN` / `ITEM_RUNTIME_ONLY`) and
`scripts/custody/probes/live_items.tsv` (row: subject
`scripts/security/history_secret_scan.sh`, guard
`scripts/custody/guards/con436_fetched_ref_collision_live.sh`, prefix_ref
`ff5f6e16`, target root `/tmp/constitution-custody-live/CON-436`, mirror
`scripts/lib`).

## Verified (GREEN direction, HEAD artifact)

```text
$ bash scripts/custody/guards/con436_fetched_ref_collision_live.sh
ARTIFACT_SHA256: 1a46b500361ed4de1a53cb0feb57e1d19d208570de53f47c0115afb9966f35a8
PASS L0: control needle -- the deployed script completes a scan of the plain fixture (rc 1)
PASS L1: positive needle -- the same token on a NORMAL branch is found (MYKEY counted 1x)
PASS L1b: negative needle -- a value that is in no fixture is counted 0x (0)
PASS L2: the deployed scan REFUSED the occupied namespace (rc 7: git error: the mirror already holds 1 ref(s) under refs/fetched/r1/ ...)
PASS L3: determinism -- the collision verdict is identical on a second run (refused)
VERDICT: PASS
```

Prefix confirmed genuine: `git show 'ff5f6e16^:scripts/security/history_secret_scan.sh'`
holds 0 occurrences of `would overwrite them`; HEAD holds 2.

## Why no pair was recorded — measured instrument limit, not a guess

The defect is a LOSS OF REACHABILITY. Only the reachable-history channel (step 3:
`gitleaks git --log-opts="--all …"`) observes it. Measured on this host:

```text
$ command -v gitleaks
gitleaks ABSENT
```

The `--exact-only` pass is NOT that channel: it enumerates
`git cat-file --batch-all-objects` (`scripts/security/history_secret_scan.sh:311`),
i.e. every object in the mirror, reachable or not, so it finds the overwritten
ref's blob regardless. Measured with the PRE-FIX artifact deployed at the right
layout (`<dir>/scripts/security/…` + `<dir>/scripts/lib/safe_rm.sh`):

```text
PASS L2: the deployed scan found the value reachable only from refs/fetched/r1/ (not hidden by the forced fetch)
VERDICT: PASS
```

That is a guard passing BOTH artifacts — decoration (§1.1). The guard therefore
REFUSES (`exit 2`, `VERDICT: FAIL INSTRUMENT-BLIND`) on BOTH artifacts rather
than mint a verdict it cannot discriminate, and the recorder agrees:

```text
$ bash scripts/custody/record_custody_pairs.sh --item CON-436 --evidence-class runtime \
    --runtime-probe "env CUSTODY_LIVE_ITEM=CON-436 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
PAIR: CON-436 FAIL CTL exited 2 (the control fails on the CURRENT artifact: the RED is an artefact of the observation, not the artifact's)
VERDICT: FAIL 1 of 1 item(s) did not produce a genuine pair (written: 0)
```

`select count(*) from verdicts where item_id='CON-436'` → `0`. Nothing was
written, so no bluff is in the store.

## Next step (one bounded action)

Install a pinned gitleaks v8 on PATH (or set `GITLEAKS`), then re-run the exact
command above unchanged. The guard needs no edit: with the reachability channel
present it discriminates pre-fix `found` from fixed `refused`.
