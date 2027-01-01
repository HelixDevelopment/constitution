# con517_dryrun_id_dedup_unconfirmed_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T13:30:00Z |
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

The LIVE regression guard for CON-517. `tag_and_release.sh --dry-run` printed `RESULT: OK` although the GitHub repository-id de-duplication could not be confirmed, so a release leg that the real run would skip or refuse showed only after the tags were pushed (rehearsal B-M5). The fix makes it a would-gap: exit 5, `RESULT: GAPS`, a `WOULD-GAP ... ID-DEDUP-UNCONFIRMED` line.

The guard judges only the bytes it is handed (`--artifact`), never a revision it chose itself: the custody harness points it at the artifact the live deployment target installed, so the DEPLOYED bytes are what run. Observations: C2 a real `gh` is unauthenticated here (precondition observed); C1 local remotes keep the dry run OK; D1 two github.com push urls with an unconfirmed de-duplication: rc 5 and a would-gap line (pre-fix: rc 0, OK); D0 repeatability.

## Prerequisites

- `bash`, `git`, `sha256sum`, `mktemp`, `timeout`; `gh` optional.
- Siblings beside the artifact; the custody row mirrors `scripts/release,config/forge`.

## Usage examples

```bash
bash scripts/custody/guards/con517_dryrun_id_dedup_unconfirmed_live.sh # the repository's own artifact
bash scripts/custody/guards/con517_dryrun_id_dedup_unconfirmed_live.sh --artifact /path/to/tag_and_release.sh
```

Exit codes: 0 every observation passed, 1 an observation failed, 2 the artifact or a prerequisite is unusable (never a PASS).

## Edge cases

- If `gh` is authenticated even with an empty config directory the guard exits 2: the precondition cannot be observed.
- The ssh transport for the github.com urls is a local script running git-upload-pack against local bare repositories; it stands in for the network only.

## Internal behaviour

Each case builds throw-away repositories under one `mktemp` station, runs the artifact as a real bash process and reads its exit status, output and resulting repository state. Verdict lines carry case ids only, no temp path, so three iterations are byte-identical apart from the `ARTIFACT_SHA256` evidence line (section 11.4.50). The station is removed on exit through `safe_rm_rf` (section 11.4.287). The pre-fix artifact is `49d410e9^:scripts/release/tag_and_release.sh`; the custody row is in `scripts/custody/probes/live_items.tsv`.

## Related scripts

- `tests/release/test_con446_516_517.sh` (the gate-logic tests of the same three items)
- `scripts/custody/probes/live_artifact_probe.sh`, `scripts/custody/record_custody_pairs.sh`
- [con515_gitea_token_binding_live](con515_gitea_token_binding_live.md) (sibling guard of the same release tooling)

## Last verified

2027-01-01: observed with `record_custody_pairs.sh --check` (nothing written): RED rc 1 on the pre-fix artifact, GREEN on the fixed one.
