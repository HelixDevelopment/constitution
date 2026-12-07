# con515_gitea_token_binding_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:00:00Z |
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

The LIVE regression guard for CON-515. The gitea leg of `tag_and_release.sh`
passed no `--token-var` to the publisher, so `M3W_GITEA_TOKEN` was exported to it
unconditionally and sent to WHATEVER https host a gitea spec named — codeberg.org
included (rehearsal B-M2 of the v73.4 dry run). The defect is a property of a REAL
bash process's argument decision, so this guard observes exactly that: it runs the
artifact with a gitea spec and reads the process's own exit status and diagnostics.

Four observations, in the order the script makes them:

- a spec naming **no** token variable must be refused as malformed (the fifth field
  is REQUIRED after the fix);
- a spec naming a token variable the binding table **lists** for that host must be
  ACCEPTED — the false-positive direction: a fix that refused every gitea spec
  would be useless;
- a spec naming a token variable the table does **not** list must be refused
  BEFORE anything is fetched or written, with the binding table named in the
  diagnostic — this is the security property the item is about;
- the token value must appear in no output.

Every run is `--dry-run` and stops at the artifact's own "not inside a git
repository" abort, so nothing is fetched, tagged or published and the observation
needs no network.

The guard judges only the bytes it is handed (`--artifact`), never a revision it
chose itself — the custody harness points it at the artifact the live deployment
target installed, so the DEPLOYED bytes are what run.

## Prerequisites

- `bash`, `git`, `sha256sum`, `grep`, `mktemp`, `timeout`.
- `scripts/lib/safe_rm.sh` (the sanctioned delete helper, §11.4.287).
- The binding table beside the artifact, i.e. `config/forge/hosts.tsv` two
  directories above `scripts/release/`. For a deployed artifact the custody row's
  `mirrors` column must carry `scripts/release,config/forge`, or the table is
  absent and the guard exits 2 — an absent table is a refusal, never a PASS.
- The station (a `mktemp` directory) must NOT sit inside a git repository; the
  guard asserts that, because inside a repository the run would go past the point
  this guard observes.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con515_gitea_token_binding_live.sh \
     --artifact /tmp/constitution-custody-live/CON-515/scripts/release/tag_and_release.sh

# the working-tree artifact, for a manual look
bash scripts/custody/guards/con515_gitea_token_binding_live.sh

# observe a different (host, variable) pair — all five values are DATA
CON515_BOUND_HOST=https://git.m3w.org CON515_BOUND_VAR=M3W_GITEA_TOKEN \
CON515_UNBOUND_VAR=CODEBERG_TOKEN \
  bash scripts/custody/guards/con515_gitea_token_binding_live.sh

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-515 \
     --evidence-class runtime \
     --runtime-probe "env CUSTODY_LIVE_ITEM=CON-515 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **The artifact is not under a `scripts/release/` directory** — exit 2: the guard
  cannot resolve the binding table the artifact reads, so it refuses instead of
  guessing a path.
- **The binding table is absent or unreadable** — exit 2, same reason.
- **The station sits inside a git repository** — exit 2. The observation relies on
  the run stopping at its own "not inside a git repository" abort; inside a
  repository the run would continue into real git work and the observation would
  change meaning.
- **The host/variable pair the guard names is not in the table** — `N3` and `N4`
  both report it. The defaults are the row that reproduces the item
  (codeberg.org with `CODEBERG_TOKEN` bound and `M3W_GITEA_TOKEN` not); a project
  whose table differs overrides them through the `CON515_*` variables.
- **A slow or hung artifact** — each run is bounded by `timeout 120`; a timeout is
  a non-zero exit and therefore a FAIL of the assertion it belongs to, never a
  silent pass.
- **The token sentinel** — the guard sets a constant value shaped like a credential
  in the unbound variable's place so the redaction paths are exercised. It is a
  sentinel, it is compared, and it is never derived from the environment; the guard
  holds no real credential (§11.4.10).

## Internal behaviour

1. `N0` — precondition: the station is outside any git repository.
2. `N1` — accept-direction needle: a GitHub spec reaches the artifact's run phase
   (its own `== <ts> start tag=… dry_run=1` banner is printed).
3. `N2` — `gitea:<remote>:<https-host>:OWNER/REPO` (no fifth field) must be refused
   as malformed: exit 2, a `bad --release spec` diagnostic, and the required
   `TOKEN_VAR` field named.
4. `N3` — the same spec with a table-BOUND variable must be accepted and reach the
   run phase.
5. `N4` — the same spec with an UNBOUND variable must be refused by the binding
   check: exit 2 with `config/forge/hosts.tsv` named in the diagnostic.
6. `N4b` — the unbound pair never reaches the run phase (no start banner), so the
   token is never offered to that host.
7. `N5` — the token value appears in no output of any run.
8. `N6` — determinism: the same observation twice must give the same exit status.
9. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line. Every
   verdict-bearing line carries its case id, so the harness can compare verdict
   signatures across iterations (§11.4.50).

`ARTIFACT_SHA256:` and `BINDING_TABLE_SHA256:` are printed as evidence for the
record; the verdict never reads them.

## Related scripts

- `tests/release/test_tag_and_release.sh` and `tests/release/test_publish_gitea.sh`
  — the batteries that own this property's mutation coverage (the publisher one runs
  a loopback stub that records every `Authorization` header and never sees the M3W
  value). This guard is the live-artifact observation the custody chain invokes; the
  two serve different seams and neither replaces the other.
- `scripts/release/redact_cut.sh` — `rc_gitea_binding`, the binding decision the
  artifact makes.
- `config/forge/hosts.tsv` — the DATA that decision reads.
- `scripts/release_publish_gitea.sh` — the publisher the fixed artifact calls with
  `--token-var`.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the probe and the row whose `mirrors`
  column carries `scripts/release` and `config/forge` into the deployment.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`85f4e880^`, sha256 `73f7be5e…`): `N2`
FAIL (a four-field gitea spec was accepted and reached the run phase), `N3` and
`N4` FAIL (the binding check does not exist, so a table-bound variable was rejected
as malformed and an unbound pair was never examined), `N0`, `N1`, `N4b`, `N5`, `N6`
PASS as needles, guard exit 1. GREEN on the current artifact (sha256 `db083f54…`):
all 8 assertions PASS, guard exit 0. Recorded in
`docs/qa/custody/CON-515/{red.txt,green.txt}` at `runtime` class, fingerprints
`73f7be5e…` → `db083f54…`.
