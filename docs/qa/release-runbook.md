# Release runbook

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-03 |
| Last modified | 2026-12-09T13:10:52Z |
| Status | active |
| Applies to | every release of this repository; last released tag `helixconstitution-v73.6` (tag object `94be1545`, commit `553e82cc`), open candidate `helixconstitution-v73.7` |
| Corrects | Revision 2, which told the operator the full suite was blocked by an excluded-set act. It is not. |

## Table of contents

- [What changed since revision 2 — read this before following it](#what-changed-since-revision-2-read-this-before-following-it)
- [1. The supported path — `scripts/release.sh`](#1-the-supported-path-scriptsreleasesh)
- [2. What the engine enforces itself — you do not have to check these by hand](#2-what-the-engine-enforces-itself-you-do-not-have-to-check-these-by-hand)
- [3. The manual fallback — only when the engine cannot run](#3-the-manual-fallback-only-when-the-engine-cannot-run)
- [4. What is honestly NOT proven at the time of writing](#4-what-is-honestly-not-proven-at-the-time-of-writing)
- [5. Two decisions waiting on you (not release blockers, but they gate later cycles)](#5-two-decisions-waiting-on-you-not-release-blockers-but-they-gate-later-cycles)
- [6. If something fails](#6-if-something-fails)


## What changed since revision 2 — read this before following it

1. **The manifest check no longer blocks the suite.** Measured on 2026-12-04T12:31Z:

   ```text
   $ bash scripts/run_full_suite.sh --verify-manifest
   census: go/entry=5 js/entry=1 js/excluded=5 py/entry=32 py/excluded=49 py/fixture=22 py/member=37
           runall/entry=12 sh/entry=435 sh/excluded=34 sh/fixture=118 sh/member=383 total=1133
   RESULT: MANIFEST-OK
   ```

   Revision 2 instructed the operator to accept an excluded-set change listing
   `tests/jev_live/lib.sh`, `tests/jev_live/run_matrix.sh`, `tests/update/reads_keys.sh` before anything could
   run. That cause is gone. **Do not run `--accept-excluded-change` as a matter of course** — run it only if the
   tool itself reports a lock diff, and then only as a rostered human (§11.4.240 — an agent forging that accept
   is exactly the bluff the lock exists to prevent).
2. **There is now one release command.** The manual procedure is the **fallback**, not the standard path.

## 1. The supported path — `scripts/release.sh`

`scripts/release.sh` is the per-project shim; it forwards every argument to `scripts/release/release_all.sh`.
Every flag below was read from `bash scripts/release.sh --help` on 2026-12-04T12:32Z, not from memory.

```bash
# preview only — this is the DEFAULT when neither --release nor --yes is given
bash scripts/release.sh

# a real release, interactive: lists every platform and repository, then asks for consent
bash scripts/release.sh --release

# a real release with no prompt (automation; implies --release)
bash scripts/release.sh --yes

# re-publish ONE platform for an EXISTING tag: no commit, no new tag, no next-cycle handover
bash scripts/release.sh --publish-only --platforms gitflic --tag helixconstitution-v73.6

# add the heavy §11.4.40 full-suite retest to the validation gate for this release
bash scripts/release.sh --release --with-retest
```

| Flag | Effect |
| --- | --- |
| `--release` | real release; interactive confirmation listing every platform and repository |
| `--yes`, `-y` | real release without asking (automation; implies `--release`) |
| `--dry-run` | print every action, change nothing — **the default when no `--yes` is given** |
| `--tag TAG` | release an explicit tag instead of the derived next version |
| `--with-retest` | run the heavy full-suite retest as the validation gate (§11.4.40) |
| `--production` | label the release a full release |
| `--prerelease` | label it a provisional pre-release (**the default**) |
| `--no-publish` | skip platform releases (commit + tag + handover only) |
| `--platforms "github gitlab codeberg m3w gitverse gitflic\|all"` | restrict targets; default `all` |
| `--publish-only` | publish an EXISTING tag; no commit, no new tag, no handover |
| `--allow-dirty` | permit a dirty tree at tag time. Phase 5 commits everything first, so this only covers files a hook or generator writes AFTER that commit — it is **not** a way to protect uncommitted work |
| `--conf FILE` | read target/tag configuration from FILE |
| `--quiet` | suppress per-step detail (errors and the summary always print) |
| `-h`, `--help` | usage |

- **Exit status:** `0` complete (or a clean dry run) · `1` aborted or partially published · `2` usage or
  environment error.
- **Output:** one PASS/SKIP/FAIL line per platform, and an evidence report at `docs/qa/releases/<tag>.md`.
- **While any platform fails the engine reports `RELEASE PARTIAL`, never `COMPLETE`** (recorded in `d00e1eab`).
  A partial is a real state, not a warning to ignore: re-publish the failed platform with
  `--publish-only --platforms <name> --tag <tag>` after fixing the cause.
- **Side-effects of a real release:** it commits pending work, pushes to every upstream, creates and pushes the
  tag, creates the platform releases, and commits the next cycle's changelog entry. A dry run does none of these.

## 2. What the engine enforces itself — you do not have to check these by hand

Verified by reading the tagger (`scripts/release/tag_and_release.sh`) at HEAD, which refuses to write anything
unless all of the following pass:

- every remote is fetched (a failed fetch aborts);
- every remote's `main` must be an **ancestor** of the SHA being tagged;
- HEAD must equal that SHA and the tree must be clean;
- the **first** `## ` heading of `CHANGELOG.md` at that SHA must start with the tag;
- `scripts/badges/compute_badges.sh --check` must pass.

Because the engine performs the changelog heading surgery itself via its tested tool, the fragile manual `sed`
step revision 2 quoted for `v73.5` is no longer part of any procedure. If you ever do it by hand, edit the entry
heading in the **same commit that is tagged** — that is the constraint the tagger enforces, not the `sed` text.

## 3. The manual fallback — only when the engine cannot run

Marked clearly: this is the **fallback**. Prefer §1. Use it when the engine is unusable on this host, or when you
must tag by hand.

**Step A — confirm the suite's manifest is clean (conditional, not a routine step).**

```bash
bash scripts/run_full_suite.sh --verify-manifest      # expect: RESULT: MANIFEST-OK
```

Only if that reports an excluded-set lock diff does a rostered human accept it, with their own reviewer id:

```bash
bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change <rostered-reviewer-id>
```

Effect: writes `config/full_suite_excluded.lock` with that id and the accepted set. Commit that file.

**Step B — the §11.4.40 heavy retest.** Hours, not minutes; start it when the host is otherwise quiet:

```bash
TMPDIR=/tmp bash scripts/run_full_suite.sh --include-heavy
```

`TMPDIR=/tmp` is deliberate — `docs/jev/DECISIONS.md` D27: on this host a trivial SQLite WAL write takes
17 ms on `/tmp` and 277 ms on the `/mnt/DATA7TB` work mount, and the Go engine tests block beyond 300 s there.
Do not drop `--include-heavy` for a release tag: §11.4.40 requires a complete retest on a clean baseline, and a
reduced run is not that.

**Step C — tag and publish by hand.** The tagger is `scripts/release/tag_and_release.sh` (verified present at
HEAD; **not** `scripts/tag_and_release.sh`, which does not exist — an earlier draft of this page had that wrong
path):

```bash
# 1. ensure the tag heading is first in CHANGELOG.md, in the commit you will tag
git commit -am "release: <tag>"
SHA=$(git rev-parse HEAD)
bash scripts/sync/push_all_upstreams.sh --repo . --sha "$SHA" --branch main --apply

# 2. inspect, then re-run without --dry-run
bash scripts/release/tag_and_release.sh \
  --tag <tag> --sha "$SHA" \
  --remotes "gitflic github github_helixdevelopment github_vasic_digital gitlab_helixdevelopment1 gitlab_vasic_digital gitverse m3w" \
  --prerelease --dry-run
```

The remote list above is the one recorded in revision 2 without `codeberg`: revision 5 (2026-12-09) removed it,
because the Constitution project itself has NO Codeberg mirror ([forges and mirrors](../forges_and_mirrors.md); a
checkout made before that date removes its old `codeberg` remote with the steps in that page's "Existing checkouts"
section). The list is the push-remote set of a checkout with named remotes, not a value read from `config/release.conf`; the engine derives an equivalent `PUSH_REMOTES` set itself, one entry per distinct repository, because a URL
comparison cannot detect a GitHub rename.

## 4. What is honestly NOT proven at the time of writing

| claim | state | where it is recorded |
| --- | --- | --- |
| full §11.4.40 heavy retest on a clean baseline | **NOT RUN by this revision** | `docs/qa/release-readiness.md` |
| independent review of the current cycle's landings | **OWED** — `git log -80 --format='%B' \| grep -c REVIEW-OWED` = 12. The recorded cause is decision D20 forbidding the claude-native aliases §11.4.209 requires; **`UNCONFIRMED:` whether D20 is still in force** | commit trailers `PROVISIONAL: … REVIEW-OWED` |
| GitVerse publishing | **REFUSED at the gateway, HTTP 415**, re-measured 2026-12-04T12:33Z with and without credentials — not a token problem | `d00e1eab`, `docs/qa/releases/helixconstitution-v73.6.md` |
| the two GitHub mirror releases | one target answered **200**; `vasic-digital/HelixConstitution` answered **404** both unauthenticated and with the org token → `UNCONFIRMED:` whether the release exists there or the repository moved | `docs/qa/releases/helixconstitution-v73.6.md`, re-checked today |
| `gh`-mediated work (PRs, release creation) | **403** — "The 'HelixDevelopment' organization forbids access via a fine-grained personal access tokens if the token's lifetime is greater than 366 days" | re-measured today, `gh api` |
| escape-ratchet baseline | **AWAITING YOUR DECISION** — the gate refuses to invent a gating metric | `CON-629`, `docs/requests/discovery_channel.jsonl` |
| `tests/update` full scenario sweep | **UNCONFIRMED as recorded at 2026-12-04 00:40Z** — did not finish inside a 1 500 s bound on this host; not re-measured by this revision | `docs/qa/update-rev3/` |

## 5. Two decisions waiting on you (not release blockers, but they gate later cycles)

1. **CON-629 — the §11.4.238 escape-ratchet initial ceiling.** The ledger records the real defects found outside
   the automated seams. `CM-ESCAPE-RATCHET` answers `BASELINE SKIP operator_decision_pending` because it refuses
   to invent a gating metric (§11.4.201(8)). Name a ceiling, or authorise the first cycle's measured count as it.
   The measured evidence for that choice — what the metric counts, the current values, and why no number changes
   today's verdict — is in [the escape-ratchet baseline decision evidence](escape_ratchet_baseline_decision.md).
2. **CON-630 — the verifier-seam ledger row** for the duplicate-badge-tool escape. `CM-ESCAPE-RATCHET` correctly
   refuses a row whose author is its producer, so it needs a verifier.

## 6. If something fails

- **One platform FAILed:** read its own message in `docs/qa/releases/<tag>.md`, fix the cause, then
  `bash scripts/release.sh --publish-only --platforms <that-platform> --tag <tag>`. Never cut a second tag to
  retry a publication.
- **Suite failure:** `docs/jev/troubleshooting.md` first, then the failing test's own guide under `docs/scripts/`.
- **Manifest mismatch:** `bash scripts/run_full_suite.sh --verify-manifest` names the exact file and rule.
- **Parity `BEHIND`:** `bash scripts/sync/push_all_upstreams.sh --repo . --branch main --apply` (fast-forward
  only; never force).
