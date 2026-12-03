# Release runbook — `helixconstitution-v73.5`

| Field | Value |
|---|---|
| Revision | 1 |
| Last modified | 2026-12-04T00:05:00Z |
| Status | active |
| Written by | the 2026-12-03 overnight cycle (autonomous) |
| Tree | `main` at `6ba254e6`+ (every landing in this cycle is pushed to all nine upstreams) |

## What is already done

Everything that can be done without the operator has been done: the code, the gates, the documentation, the
tracker and the changelog are ready. This page lists **only** the steps that require a human, in the order they
must run, with the exact command for each.

## The three operator-only steps

### 1. Accept the excluded-set change (blocks the full suite, therefore blocks the release)

`scripts/run_full_suite.sh --verify-manifest` refuses to run because the excluded set differs from the
checked-in lock:

```
MANIFEST: excluded set differs from the accepted lock config/full_suite_excluded.lock
  (added ['tests/jev_live/lib.sh', 'tests/jev_live/run_matrix.sh', 'tests/update/reads_keys.sh'],
   removed [], note changed [])
```

Only a **rostered human** may accept it — that is the whole point of the lock, and an agent accepting it would
be exactly the bluff it exists to prevent. Pick a reviewer id from the roster and run:

```bash
bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change <rostered-reviewer-id>
```

Effect: writes `config/full_suite_excluded.lock` with your id and the accepted set. Commit that file.

### 2. Run the §11.4.40 full retest

Only after step 1 exits 0. This is the long one (hours, not minutes); start it when the host is otherwise quiet:

```bash
TMPDIR=/tmp bash scripts/run_full_suite.sh --include-heavy
```

`TMPDIR=/tmp` is deliberate — see `docs/jev/DECISIONS.md` D27: on this host a trivial SQLite WAL write takes
17 ms on `/tmp` and 277 ms on the `/mnt/DATA7TB` work mount, and the Go engine tests block beyond 300 s there.
The heavy suite is SQLite- and process-heavy, so the fast local filesystem is the correct choice for it.

Do not skip `--include-heavy` for a release tag: §11.4.40 requires a complete retest on a clean baseline, and a
reduced run is not that.

### 3. Tag and publish

Only after step 2 is green:

```bash
bash scripts/tag_and_release.sh helixconstitution-v73.5     # inspect --dry-run first
bash scripts/sync/push_all_upstreams.sh --repo . --branch main --apply --tags
```

The changelog entry is already in `CHANGELOG.md` under `## Unreleased — 2026-12-03 … (next tag:
helixconstitution-v73.5)`; when the tag exists the badge computer reads `v73.5` from it automatically, so no
manual badge edit is needed. If `tag_and_release.sh` moves the `## Unreleased` heading, keep the section
headings (`###`) and the correction/limitation paragraphs intact.

## What is honestly NOT proven at the time of writing

| claim | state | where it is recorded |
|---|---|---|
| full suite green on a clean baseline | **NOT RUN** — blocked by step 1 | `docs/qa/release-readiness.md` |
| independent review of this cycle's landings | **OWED** — decision D20 forbids the claude-native aliases that §11.4.209 requires | commit trailers `PROVISIONAL: … REVIEW-OWED` |
| every upstream carries every landing | **PROVEN**, re-verified after each push | `scripts/sync/verify_upstreams_parity.sh --repo .` |
| tracker and documents in sync | **PROVEN** — 598 items, `validate: OK`, summaries regenerated | `docs/Issues_Summary.md` revision header |
| gate ledger within its ratchet | **PROVEN** — 391 unimplemented < 394 baseline | `bash scripts/gates/cm_gate_ledger_ratchet.sh` |
| escape ratchet baseline | **AWAITING YOUR DECISION** — the gate refuses to invent a gating metric | `CON-629`, `docs/requests/discovery_channel.jsonl` |

## Two decisions waiting on you (not release blockers, but they gate later cycles)

1. **CON-629 — the §11.4.238 escape-ratchet initial ceiling.** The ledger now records the six real defects found
   outside the automated seams this cycle. `CM-ESCAPE-RATCHET` answers `BASELINE SKIP
   operator_decision_pending` because it refuses to invent a gating metric (§11.4.201(8)). Name a ceiling, or
   authorise the first cycle's measured count as it.
2. **CON-630 — the verifier-seam ledger row for my duplicate-badge-tool escape.** `CM-ESCAPE-RATCHET` correctly
   refuses a row whose author is its producer, so my own mistake cannot be entered by me. It needs a verifier.

## If something fails

- Suite failure: `docs/jev/troubleshooting.md` first, then the failing test's own guide under `docs/scripts/`.
- Manifest mismatch again: `bash scripts/run_full_suite.sh --verify-manifest` names the exact file and rule.
- Parity `BEHIND`: `bash scripts/sync/push_all_upstreams.sh --repo . --branch main --apply` (fast-forward only;
  never force).
