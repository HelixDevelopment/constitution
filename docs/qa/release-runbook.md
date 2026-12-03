# Release runbook — `helixconstitution-v73.5`

| Field | Value |
|---|---|
| Revision | 2 |
| Last modified | 2026-12-03T23:08:51Z |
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

The tagger is `scripts/release/tag_and_release.sh` (NOT `scripts/tag_and_release.sh` — an earlier draft of
this page had the wrong path; corrected 2026-12-04). It refuses to write anything unless every preflight
passes, and its preconditions shape the last commit before the tag:

```bash
# preflight constraints enforced by the tagger, in its own words:
#   * every remote is fetched (a failed fetch aborts)
#   * every remote's main must be an ANCESTOR of the SHA being tagged
#   * HEAD must equal SHA and the tree must be clean
#   * the FIRST "## " heading of CHANGELOG.md at SHA must START WITH THE TAG
#   * scripts/badges/compute_badges.sh --check must pass
```

Because of the fourth rule, the changelog heading must be renamed in the SAME commit that is tagged:

```bash
# 1. rename the entry heading (this is the release commit)
sed -i '1,20s/^## Unreleased — 2026-12-03 — what landed on `main` after `helixconstitution-v73.4` (next tag: `helixconstitution-v73.5`)$/## helixconstitution-v73.5 — 2026-12-04 — PROVISIONAL pre-release: the bootstrap trio, the doc-sync chain closed end to end, and two rate-limited providers documented/' CHANGELOG.md
bash scripts/doc_revision_bump.sh CHANGELOG.md      # only if CHANGELOG carries a revision header
git commit -am "release: helixconstitution-v73.5"
SHA=$(git rev-parse HEAD)
bash scripts/sync/push_all_upstreams.sh --repo . --sha "$SHA" --branch main --apply

# 2. the tag itself (add --prerelease; add --release specs for the platforms that have them)
bash scripts/release/tag_and_release.sh \
  --tag helixconstitution-v73.5 --sha "$SHA" \
  --remotes "codeberg gitflic github github_helixdevelopment github_vasic_digital gitlab_helixdevelopment1 gitlab_vasic_digital gitverse m3w" \
  --prerelease --dry-run          # inspect, then re-run without --dry-run
```

An agent has verified the preflight inputs it can verify (`--verify-manifest` exits 0, badge `--check` exits 0,
every upstream carries the current `main`), but the tag itself is yours to cut: it publishes nine mirrors and
platform releases, which is a publishing act, not a build act.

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
