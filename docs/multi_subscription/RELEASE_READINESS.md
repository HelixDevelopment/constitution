# Release readiness — dry-run audit of `scripts/release/release_all.sh`

**Revision:** 2
**Last modified:** 2026-12-07T15:46:35Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-07T15:05:00Z |
| **Status** | active |
| **Scope** | Read-only audit of the release path for tag `helixconstitution-v73.9`. No tag created, nothing pushed, no release script modified. |
| **Authority** | Evidence record; introduces no anchor. §11.4.6 (no guessing / assert the real condition), §11.4.201 (a guard must assert the real condition; a false-negative announcement is a bluff), §11.4.299 (upstream parity), §11.4.44 / §11.4.18 (doc discipline) govern. |

## Verdict

**NO-GO today — for one reason only: the working tree is not quiescent.**

The release *machinery* is ready: all 8 configured platform targets authenticate, all 9 upstreams
accept a fast-forward write, all 8 publishers have demonstrably worked before (v73.8 PASSed on all
8), and the next tag is free everywhere. What blocks a release is that **another agent is actively
writing this checkout**: the tree went from 2 dirty entries to 37 in the ~6 minutes of this audit,
including 3 new gate scripts and 2 new docs. A release run would commit that in-flight, unvalidated
work and publish a tag over it.

Both blockers named in the task brief are **stale** — neither blocks a release today (evidence below).

| # | Question | Answer |
| --- | --- | --- |
| Can every upstream receive the push? | **Yes** — 9/9 accept a fast-forward `git push --dry-run` |
| Is every platform credential valid? | **Yes** — 6/6 APIs answer `200` |
| Has each publisher worked before? | **Yes** — v73.8 exists/PASSes on all 8 targets |
| Would any release step FAIL today? | **Only phase 2 committal of a non-quiescent tree.** One target (`github vasic-digital`) degrades to UNCONFIRMED, which does not fail the run. |
| Is the tag available? | **Yes** — `helixconstitution-v73.9` absent locally and on every remote probed |
| What is missing? | **Tree quiescence** (+ optionally the one-line AMBER fix below) |

## §11.4.299 upstream parity — exact result

Command run (read-only):

```
bash scripts/sync/verify_upstream_parity.sh --repo .
```

Output, verbatim:

```
== .  branch=main sha=4c3113a3acd6
  BEHIND       ssh://codeberg.org/HelixDevelopment/constitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
  BEHIND       git@gitflic.ru:helixdevelopment/helixconstitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
  BEHIND       git@github.com:HelixDevelopment/constitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
  BEHIND       git@github.com:HelixDevelopment/HelixConstitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
  BEHIND       git@github.com:vasic-digital/HelixConstitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
  BEHIND       git@gitlab.com:helixdevelopment1/helixconstitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
  BEHIND       git@gitlab.com:vasic-digital/HelixConstitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
  BEHIND       git@gitverse.ru:helixdevelopment/HelixConstitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
  BEHIND       ssh://git.m3w.org:2222/Helix/constitution.git  tip 457b2372523b297fd8f44988576e574fd5b9f8d2, push owed (fast-forward)
RESULT: BEHIND-OR-DIVERGED (9 finding(s), 0 undetermined) -- exit 1
```

**Reading it correctly matters** (§11.4.201 — the label is not the condition). `BEHIND` is this
script's own word for *"the upstream tip is an ancestor of your sha — push owed (fast-forward)"*
(`scripts/sync/verify_upstream_parity.sh:25,135`). So:

| Fact | Value |
| --- | --- |
| Local `main` | `4c3113a3acd6` |
| Every one of the 9 upstreams | `457b2372523b` — **identical to each other** |
| Commits upstreams lack | **12** |
| Is `457b2372` an ancestor of HEAD? | **Yes** (`git merge-base --is-ancestor` → exit 0) |
| Divergence | **None** — a clean fast-forward is owed, not a merge |

So upstream↔upstream parity is perfect; local is simply 12 commits ahead. §11.4.299 is satisfied the
moment phase 5 pushes — which is exactly what a release does. **The exit-1 is not a release blocker;
it is the pre-release condition a release exists to clear.**

The checkout has **10 remote names but 9 distinct push URLs**: `upstream` and
`github_helixdevelopment` both name `git@github.com:HelixDevelopment/HelixConstitution.git`, and that
in turn is the *same repository* as the `github` remote `HelixDevelopment/constitution` (both resolve
to GitHub repo id `1238419173`; the current canonical name is `HelixDevelopment/constitution`).
Pushing one of them covers the repository, which is why the v73.8 tag is present on all 10 remote
names while `PUSH_REMOTES` lists only 8.

## Per-platform readiness

`config/release.conf` declares 8 `TARGET` rows (the driver's own preflight reports
`publishable targets: 8 of 8`). Every credential is present *and* valid — measured by read-only
`GET`s, token values referenced by name only and never printed (§11.4.10).

| # | Platform | Target | Credential | Auth probe | Prior release v73.8 | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | github | `HelixDevelopment/constitution` | `GITHUB_TOKEN_PR_WRITE` | `200` | `PASS (gh)` | **GO** |
| 2 | github | `vasic-digital/HelixConstitution` | `GITHUB_TOKEN_PR_WRITE` | `200` (repo) / **`301`** (by-tag) | `PASS (gh)` | **AMBER — read-back blind** |
| 3 | gitlab | `helixdevelopment1/helixconstitution` | `GITLAB_TOKEN` | `200` | `PASS (HTTP 201)` | **GO** |
| 4 | gitlab | `vasic-digital/HelixConstitution` | `GITLAB_TOKEN` | `200` | `PASS (HTTP 201)` | **GO** |
| 5 | codeberg | `HelixDevelopment/constitution` | `CODEBERG_GITEA_TOKEN` | `200` | `PASS (HTTP 201)` | **GO** |
| 6 | m3w | `Helix/constitution` | `M3W_GITEA_TOKEN` | `200` | `PASS (HTTP 201)` | **GO** |
| 7 | gitflic | `helixdevelopment/helixconstitution` | `GITFLIC_TOKEN` | `200`, v73.8 in list (page 0/1) | `PASS (HTTP 200)` | **GO** |
| 8 | gitverse | `helixdevelopment/HelixConstitution` | `GITVERSE_TOKEN` | `200` **with** versioned `Accept` | `PASS (HTTP 201)` | **GO** |

Probe detail: the *prior release* column is a live read of `…/releases/tags/helixconstitution-v73.8`
(or GitFlic's paged list) — `200` proves the release object exists there today, i.e. that platform's
publisher has actually produced a release through this engine.

### The one AMBER, and its precise fix — BOTH HALVES APPLIED 2026-12-07

`vasic-digital/HelixConstitution` was **renamed upstream** to `vasic-digital/helix_constitution`
(repo id `1250168567`; deterministic `301` on both the repo GET and the by-tag read-back, N=3).

| Path | Behaviour when this audit was written |
| --- | --- |
| **Create** (`gh release create --repo vasic-digital/HelixConstitution`) | **Works** — `gh` follows the redirect (`gh repo view` → `nameWithOwner: vasic-digital/helix_constitution`, rc 0) |
| **Read-back** (`rb_fetch_github` → `rb_curl`) | `301` → falls into the `*)` catch-all → **`UNCONFIRMED`**, detail *"the read-back GET answered HTTP 301"* (`rb_curl` passed no `-L`) |

Consequence: the run still **exited 0** but printed `NOT PROVEN PUBLISHED on 1 platform(s)`, so that
target could never reach `PASS` again while the old name was configured. This was a §11.4.201(2)
false-negative announcement — the instrument, not the provider, was blind. It was **new since v73.8**
(the rename postdates 2026-12-04).

**Fix — applied 2026-12-07. Both halves, not one:**

1. *Configuration* — `config/release.conf` now pins the canonical slot
   `TARGET=github|https://api.github.com|vasic-digital/helix_constitution|GITHUB_TOKEN_PR_WRITE`,
   with a comment recording the rename so the old spelling is not restored. The GitLab and GitVerse
   slots that share the old spelling were **re-measured and left alone**: `gitlab.com`
   `vasic-digital/HelixConstitution` still answers `200` (and `…/helix_constitution` answers `404`),
   so only GitHub was renamed.
2. *Instrument* — `rb_curl` sends `-L` and follows up to `RELEASE_READBACK_MAX_REDIRS` (default 5)
   hops, so a renamed repository is read through the redirect rather than reported blind. Blast radius
   was contained by a rule that does not depend on the redirect being followable: an unfollowed `3xx`
   in any of the six fetchers is now a NAMED `FAIL` (`rb_redirect_verdict`) whose detail gives the
   redirect target and says it is **not** a verdict on the release — so no future `3xx` can hide in a
   generic `answered HTTP <code>` again.

Measured before/after through the real read-back functions against the real API (read-only GETs):

| Code | Slot | Result |
| --- | --- | --- |
| pre-fix (`git HEAD`, no `-L`) | `vasic-digital/HelixConstitution` | `UNCONFIRMED` — *the read-back GET answered HTTP 301* |
| fixed | `vasic-digital/HelixConstitution` | **`PASS`** — *read back: tag, not-a-draft, body 3368/3378 bytes, pre-release flag* (1 redirect followed) |
| fixed | `vasic-digital/helix_constitution` | **`PASS`** — same detail (0 redirects) |
| fixed, `RELEASE_READBACK_MAX_REDIRS=0` | `vasic-digital/HelixConstitution` | `FAIL` — *…HTTP 301 redirecting to `https://api.github.com/repositories/1250168567/…` and that redirect could not be followed … NOT a verdict on the release; point TARGET at the canonical name* |

Regression coverage: `tests/release/test_release_all.sh` gained four assertions (a `301` is followed
to `PASS`; an unfollowable `3xx` is a named `FAIL` that NAMES the target; a paired §1.1 mutation that
removes `-L` and must reproduce `UNCONFIRMED`; and the named branch holding without `-L`). Its stub
`curl` now models `-L`/`--max-redirs` and honours the `-w` format it is given, because a stub that
always printed both fields made the create path read `"201 "` and fail — the stub has to be the same
instrument the code talks to.

## External tools the script shells out to

`command -v` on this host:

| Tool | Needed for | Present | Path / note |
| --- | --- | --- | --- |
| `git` | every phase | **yes** | `/usr/bin/git` 2.53.0 |
| `curl` | all REST publishers + every read-back | **yes** | `/usr/bin/curl` 8.18.0 |
| `python3` | payload building, notes, census, read-back parsing | **yes** | `/usr/bin/python3` 3.14.4 |
| `gh` | GitHub create (primary path) | **yes** | `/usr/bin/gh` 2.98.0 — absence only warns, REST fallback |
| `glab` | nothing (GitLab always uses REST) | **yes** | `/snap/bin/glab` — absence only warns |
| `aws` | CodeCommit only | **no** | `aws` absent → a `codecommit` target would `SKIP`; **not in `config/release.conf`**, so not a blocker |
| `pandoc` | phase 3 export twins (`export_docs_formats.sh`, `sync_governance_twins.sh`) | **yes** | `~/.local/bin/pandoc` |
| `weasyprint` | phase 3 PDF exports | **yes** | `~/.local/bin/weasyprint` |
| `jq` | **not used by `release_all.sh`** (0 references) | yes | present anyway |

The script's own hard requirement is exactly three tools — `for tool in git curl python3` →
`die 2 "required tool missing"` (`release_all.sh:545`). All three are present, so the preflight
cannot fail for a missing dependency.

## Steps in firing order, and what would fail today

| Phase | Action | Today |
| --- | --- | --- |
| 1 | **PREFLIGHT** — derive targets, probe tokens, require git/curl/python3 | **PASS** — 8 of 8 `[will publish]`, 6 token vars `present` |
| 2 | **COMMIT pending work** | **WOULD FAIL THE INTENT** — the tree has 37 dirty entries written by a concurrent agent moments earlier. The step itself would succeed; committing another agent's in-flight work is the defect. |
| 3 | **PREPARE** — changelog, 1563 revision-header bumps, trackers, twins, exports, badges | would run (long, minutes); self-heals the two stale artefacts below |
| 4 | **VALIDATE** — `compute_badges --check`, `run_full_suite --verify-manifest` | **both FAIL on the tree as found** — and both are **repaired by phase 3**. See below. |
| 5 | **COMMIT + PUSH** — `push_all_upstreams.sh --apply` to 9 upstreams | **PASS** — 9/9 `git push --dry-run` exit 0 |
| 6 | **TAG** — atomic `main`+tag push to the 8 `PUSH_REMOTES`; aborts if `compute_badges --check` fails at SHA | **PASS** (after phase 3 rewrites the row). Tag `v73.9` free on every remote probed. |
| 7 | **PUBLISH** — 8 platform releases, each read back | **7 PASS / 1 UNCONFIRMED** (`github vasic-digital`), `nfail=0` → run exits 0 |
| 8 | **HANDOVER** — open v74.0, commit, push | **PASS** — same push path proven |

### Why the two phase-4 failures are not blockers (measured, not assumed)

On the tree **as found**, both phase-4 gates fail:

```
BADGES: MISMATCH
 computed: …gates-348%2F349_paired-amber…
 readme:   …gates-348%2F348_paired-green…
```

```
MANIFEST: docs/guides/full_suite_runner_guide.md: census block is stale (run --sync-guide)
RESULT: MANIFEST-MISMATCH (1 problem(s); nothing was run)
```

Phase 3 runs **before** phase 4 and regenerates both artefacts. I verified the producers are the same
code path, not a second implementation:

- `update_readme_badges.sh:49` writes `want="$(bash "$COMPUTE" --root "$ROOT" --print)"` — i.e. the
  badge row comes from the very script phase 4 then checks. Row mismatch is self-clearing by
  construction.
- For the census I ran the measurement in place: `--sync-guide` rewrote the block
  (`sha256 f4866f4a…` → `80d91e3c…`) and the following `--verify-manifest` **no longer reported the
  stale-block problem**; it reported one *different* problem —
  `census file without manifest row: scripts/gates/cm_extension_declaration_complete_mutation_test.sh`
  — a file the concurrent agent had created seconds earlier. I then restored the guide
  byte-identically (`sha256sum -c` → `OK`) and verified the concurrent agent's files were untouched.

That is the whole hazard in one line: **the gates are not failing on a defect, they are failing on a
moving tree.** Each `--sync-guide`/`--generate-manifest` pass is immediately stale again if another
writer keeps adding files, and the same `compute_badges --check` is re-asserted at phase 6 as
`abort "compute_badges.sh --check fails at $SHA"` — a **late** abort, after the tag commit.

Note red/amber *values* never block — only a row **mismatch** does. `twins-5/7_current-red` and
`readiness-blocked-red` are identical in both computed and committed rows, so they pass the check
while remaining honestly red.

## Both "known blockers" in the brief are stale

### GitVerse 415 — the fix **is** applied; this is not a blocker today

The brief said the fix was "recorded but NOT yet applied to `release_all.sh`". The code says otherwise:

- `publish_gitverse()` sets `local acc='application/vnd.gitverse.object+json;version=1'` and sends
  `-H "Accept: $acc"` on **both** the `tags/$TAG` probe and the `POST` (`release_all.sh:1193-1250`).
- Its own `415` branch reports a missing header as a defect rather than blaming the network.
- The finding itself concludes: *"All three in-repo GitVerse call sites now send the header, so the
  release path is **not** 415-blocked today"* (`docs/findings/gitverse_415_root_cause.md`).

Measured now: `GET /repos/helixdevelopment/HelixConstitution` with the versioned `Accept` → **`200`**,
and `GET …/releases/tags/helixconstitution-v73.8` → **`200`**, i.e. v73.8's GitVerse release exists
(the engine reports `PASS (HTTP 201)` for it).

The finding's **second** defect — a trailing newline in the JSON body producing a *false*
"already exists" SKIP — does **not** reach this path: `release_all.sh` builds the payload with
`python3` `sys.stdout.write(json.dumps(...))` (no trailing newline). The newline defect lives in
`scripts/forge/providers/gitverse.sh:64` (`jq` terminates with a newline), and `release_all.sh` never
invokes the forge providers (all 6 `forge` references are comments). So it is a real defect **in a
different tool**, not in the release path.

### GitHub 366-day fine-grained-PAT error — not a blocker

`docs/findings/github_release_blocker.md` (rev 2) already measured this: the cap constrains
*creating* a fine-grained token, not *using* the classic PATs this host holds. Confirmed now:

- `GITHUB_TOKEN_PR_WRITE` present → repo GET `200`, `gh repo view` rc 0.
- All three GitHub-side release objects for v73.8 exist (`200`), created through this engine.
- The engine resolves `GITHUB_TOKEN_PR_WRITE` → `GITHUB_TOKEN` → `GH_TOKEN`, and annotates
  `[will publish]`, so no path depends on a fine-grained token.

## `--production` would be refused today (by design — not a defect)

Only templates exist: `docs/qa/release-evidence/` holds `retest-latest.json.TEMPLATE` and
`manual-qa-latest.confirmed.TEMPLATE`, no live records. `require_full_release_evidence` therefore
refuses a `--production` label (§11.4.40 retest + §11.4.185 manual QA both absent).

A plain (default) release is classed **`prerelease`** and is **allowed** — this is the honest label,
not a workaround. **Today's release must be a pre-release unless both records are produced first.**

## What is needed to complete a release

| # | Requirement | Status |
| --- | --- | --- |
| 1 | **Tree quiescence** — the concurrent agent finishes and the tree is clean | **MISSING — the only true blocker** |
| 2 | Optionally: repoint `github vasic-digital` at the canonical repo name (§ above) | recommended, not required |
| 3 | Accept class `prerelease` (default) | decision, not a blocker |
| 4 | 12 commits pushed to 9 upstreams | **ready** — proven by 9/9 dry-run pushes |
| 5 | Tag `helixconstitution-v73.9` free | **ready** — absent on every remote probed |
| 6 | All 8 platform credentials valid | **ready** — 6/6 API probes `200`, v73.8 exists on all 8 |

Ordered run plan once the tree is quiescent: confirm `git status --porcelain` is empty → optionally
apply the AMBER fix → `bash scripts/release.sh --yes` (or `/release`) → expect `8 published`
(7 `PASS` + 1 `UNCONFIRMED` if the AMBER fix is not applied, `nfail=0`, exit 0) → then re-run
`verify_upstream_parity.sh`, which must report `CURRENT` on all 9 to declare §11.4.299 satisfied.

## Method and honest boundary

Everything above is read-only or byte-reversibly restored:

- `scripts/release.sh --dry-run` → exit **0**, `publishable targets: 8 of 8`, closing
  `DRY RUN — nothing was committed, tagged or published.`
- `git push --dry-run` per remote → **9/9 exit 0** (negotiates, moves no ref).
- Read-only `GET`s for auth/release existence; token values sourced by name in a subshell, never
  echoed.
- The one write (`--sync-guide`) was snapshotted, restored, and proven byte-identical
  (`sha256sum -c` → `OK`); the concurrent agent's files were hashed before and after and were
  unchanged (`sha256sum -c` → `OK`).

Honest limits (§11.4.6): a create was **never executed** — creating a release is out of scope for an
audit, so "the publishers work" rests on the live existence of the v73.8 releases plus valid
credentials, not on a fresh create. `200` on a `GET` proves authentication and existence, not
write scope, for every platform; for GitHub the prior-release evidence plus `permissions.push=true`
recorded in `docs/findings/github_release_blocker.md` covers that gap, and for the other five the
existence of their v73.8 releases is the equivalent proof. Whether the concurrent agent's in-flight
work is itself correct is **not** assessed here — the audit only asserts that releasing over it
would be unsound.

## Related

- `docs/findings/gitverse_415_root_cause.md` — the 415 matrix (fix verified applied)
- `docs/findings/github_release_blocker.md` — the 366-day PAT analysis (not a blocker)
- `docs/qa/releases/helixconstitution-v73.8.md` — last release's per-platform PASS evidence
- `scripts/release/release_all.sh` — the engine; `scripts/sync/verify_upstream_parity.sh` — §11.4.299
