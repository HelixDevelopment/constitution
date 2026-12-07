# DeepWiki Badge Engine Manual — `scripts/deepwiki/` (verdicts, contract, wiring, evidence)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:59:48Z |
| Status | active |
| Status summary | Reference for the "Ask DeepWiki" badge engine: the four-value detect verdict and the three-value sync verdict, why `CANNOT_DETERMINE` must never be read as "not indexed", the measured MCP-endpoint contract (the web UI is blind), the shields.io image versus the DeepWiki link, the consumer config, the `post_update_hook.sh` STEP 5d modes, and idempotency. |
| Authority | The scripts govern. §11.4.6 (no guessing), §11.4.69 (SKIP-with-reason, closed set), §11.4.201 / §11.4.273 (a null needs a control needle), §11.4.259 (badges), §11.4.28 / §11.4.177 (inherit by reference), §11.4.18 / §11.4.44 / §11.4.257. Where this document and `deepwiki.py` disagree, the script is right. |
| Scope | Universal (§11.4.17). No project literal: the badge image host, the MCP endpoint, the control needle and the candidate precedence are documented defaults overridable by consumer DATA. |
| Measured | 2026-12-04, at the revision of this document: `bash scripts/deepwiki/deepwiki.sh --help`; `candidates --root .`; `badge HelixDevelopment/HelixConstitution`; `detect facebook/react` (control); `detect zzz-no-such-owner-9f3a/zzz-no-such-repo-9f3a`; `detect a/b/c`; `sync --root . --dry-run`. Every transcript below is a real run; the only network calls were read-only wiki-structure reads. |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [1. What the engine answers](#1-what-the-engine-answers)
- [2. Invocation](#2-invocation)
  - [2.1 Options per subcommand](#21-options-per-subcommand)
- [3. The detect verdict — four values, not two](#3-the-detect-verdict-four-values-not-two)
- [4. The measured oracle contract](#4-the-measured-oracle-contract)
- [5. The sync verdict and its preconditions](#5-the-sync-verdict-and-its-preconditions)
  - [5.1 Preconditions, checked in this order, all before any network work](#51-preconditions-checked-in-this-order-all-before-any-network-work)
- [6. The badge line, the markers and the six actions](#6-the-badge-line-the-markers-and-the-six-actions)
- [7. Candidate resolution](#7-candidate-resolution)
- [8. Consumer configuration and precedence](#8-consumer-configuration-and-precedence)
- [9. Hook wiring — `post_update_hook.sh` STEP 5d](#9-hook-wiring-post_update_hooksh-step-5d)
- [10. Idempotency](#10-idempotency)
- [11. Evidence: verdict lines and a real run](#11-evidence-verdict-lines-and-a-real-run)
  - [11.1 Transcripts, measured at this revision](#111-transcripts-measured-at-this-revision)
- [12. Honest limits](#12-honest-limits)
- [13. Reference tables](#13-reference-tables)
  - [13.1 Exit codes](#131-exit-codes)
  - [13.2 Files and locations](#132-files-and-locations)


Related: [DeepWiki badge guide](../guides/deepwiki_badge.md) · [DeepWiki badge FAQ](../faq/deepwiki_badge_faq.md) · script companions [`deepwiki.md`](../scripts/deepwiki.md) · [`deepwiki_py.md`](../scripts/deepwiki_py.md) · [`README badge images`](../../README.md)

## Contents

- [1. What the engine answers](#1-what-the-engine-answers)
- [2. Invocation](#2-invocation)
- [3. The detect verdict — four values, not two](#3-the-detect-verdict--four-values-not-two)
- [4. The measured oracle contract](#4-the-measured-oracle-contract)
- [5. The sync verdict and its preconditions](#5-the-sync-verdict-and-its-preconditions)
- [6. The badge line, the markers and the six actions](#6-the-badge-line-the-markers-and-the-six-actions)
- [7. Candidate resolution](#7-candidate-resolution)
- [8. Consumer configuration and precedence](#8-consumer-configuration-and-precedence)
- [9. Hook wiring — `post_update_hook.sh` STEP 5d](#9-hook-wiring--post_update_hooksh-step-5d)
- [10. Idempotency](#10-idempotency)
- [11. Evidence: verdict lines and a real run](#11-evidence-verdict-lines-and-a-real-run)
- [12. Honest limits](#12-honest-limits)
- [13. Reference tables](#13-reference-tables)

## 1. What the engine answers

One question — *is this project, or one of its declared upstreams, genuinely indexed on DeepWiki?* — and,
only on a verified positive, one README line:

```markdown
[![Ask DeepWiki](https://img.shields.io/badge/Ask-DeepWiki-6E4AFF)](https://deepwiki.com/<owner>/<repo>)
```

Two properties make this engine worth having instead of a hardcoded badge:

1. **The verdict is measured, never assumed.** A badge is written only after an external oracle says the
   index exists; a third-party outage can never produce one.
2. **A negative is only believed next to a positive.** When no candidate answers "indexed", the engine
   probes a repository independently known to be indexed, in the same run, with the same instrument. If
   that control is not seen as indexed, the answer is `CANNOT_DETERMINE` — the instrument is blind, not
   the repository absent (§11.4.201 / §11.4.273).

Structure: `deepwiki.sh` is a thin shell front end that `exec`s `deepwiki.py` (Python ≥ 3.10, standard
library only). Every decision lives in the Python engine; the shell adds `PYTHONDONTWRITEBYTECODE=1` (a
consumer checkout must not collect a `__pycache__`) and maps a missing interpreter to exit **64**, never
to "not indexed".

## 2. Invocation

```bash
bash scripts/deepwiki/deepwiki.sh {detect,sync,candidates,badge} [arguments...]
bash scripts/deepwiki/deepwiki.sh --help
```

**Invoke it with `bash`.** At this revision `scripts/deepwiki/deepwiki.sh` is mode `0664` (not
executable), so `./scripts/deepwiki/deepwiki.sh` fails with `Permission denied`. `bash <path>` works
everywhere and is what the shipped hook uses.

`--help` prints the engine's own argparse usage:

```text
usage: deepwiki [-h] {detect,sync,candidates,badge} ...

DeepWiki badge engine: verified indexing oracle plus idempotent README writer

positional arguments:
  {detect,sync,candidates,badge}
    detect              ask the DeepWiki oracle about one owner/repo
    sync                write the badge into a README when, and only when, it
                        is verified
    candidates          print the resolved identity candidates in probe order
    badge               print the canonical badge line for one owner/repo

options:
  -h, --help            show this help message and exit
```

### 2.1 Options per subcommand

| Subcommand | Options |
| --- | --- |
| `detect <owner/repo>` | `--mcp-url URL`, `--timeout S`, `--control OWNER/REPO`, `--no-control`, `--json` |
| `sync` | `--root DIR`, `--readme PATH`, `--repo OWNER/REPO`, `--offline`, `--dry-run`, `--timeout S`, `--mcp-url URL`, `--control OWNER/REPO`, `--no-control`, `--max-probes N`, `--lock-wait S`, `--strict`, `--quiet` |
| `candidates` | `--root DIR` |
| `badge <owner/repo>` | none |

`badge` is offline and pure: it validates `owner/repo` locally and prints the canonical line (exit 64 on a
malformed identifier).

## 3. The detect verdict — four values, not two

| State | Exit | Meaning | What a caller may do |
| --- | --- | --- | --- |
| `INDEXED` | 0 | the oracle returned a positive frame for **this** identifier | render the badge |
| `NOT_INDEXED` | 1 | the oracle returned its "Repository not found" prose for this identifier | withhold the badge |
| `CANNOT_DETERMINE` | 2 | transport, protocol, unknown response shape, a blind control needle, or a refused endpoint | withhold the badge **and flag it** |
| `INVALID_IDENTIFIER` | 3 | the local precondition failed; **no call was made** | fix the identifier |
| usage error | 64 | argparse rejected the invocation | fix the call |

**`CANNOT_DETERMINE` is never "not indexed".** The distinction is the whole point of the engine:

- `NOT_INDEXED` requires an `isError: true` frame with **no** `structuredContent` whose prose starts,
  exactly, `Error fetching wiki for <owner/repo>: Repository not found.`
- Anything else that is not a positive — a JSON-RPC `error`, a non-object `result`, a different wording, a
  timeout, a TLS failure — is `CANNOT_DETERMINE`. A wording change on the far side therefore degrades to
  "withhold and say so", never to a silently wrong negative.
- A `NOT_INDEXED` is only reported after the **control needle** (default `facebook/react`, override
  `--control` or `DEEPWIKI_CONTROL_REPO`) was seen as `INDEXED` by the same instrument in the same run.
  If the control is not indexed, the verdict is rewritten to `CANNOT_DETERMINE`
  (`control needle … not indexed … — negative verdict withheld`). `--no-control` disables that check and
  should be reserved for diagnosing the oracle itself.

Two consequences encoded in the engine, both from measurement:

1. A three-segment identifier (`a/b/c`) is accepted by the server as a *host-qualified custom-domain*
   form and answered with the NOT-INDEXED prose. It is therefore rejected **locally** by a strict
   `owner/repo` pattern (`INVALID_IDENTIFIER`, exit 3, no network), so it can never become a false
   negative.
2. `Repository not found` conflates "not indexed", "not visible to DeepWiki" and "misspelled". The engine
   records the **verbatim** tool message as evidence and never asserts which of the three it was.

## 4. The measured oracle contract

**Why the MCP endpoint and not the web UI.** Measured 2026-12-04: `https://deepwiki.com/<owner>/<repo>`
answers **HTTP 429 `Vercel Security Checkpoint`** for an indexed repository, an unindexed one and a
fabricated one alike, and two requests for the *same* URL return different bytes (per-request
challenge-script randomisation, not repository state). The web UI is **blind**. Detection therefore goes
through `https://mcp.deepwiki.com/mcp`.

| Element | Measured value (serverInfo `DeepWiki 4.0.2`, 2026-12-04) |
| --- | --- |
| Transport | HTTPS `POST`, unauthenticated, stateless |
| Body | JSON-RPC 2.0 `tools/call` of `read_wiki_structure` with `{"repoName": "<owner>/<repo>"}` |
| `Accept` | **must list both** `application/json` and `text/event-stream`; anything else answers **406** |
| Response | Server-Sent Events: `event: message`, then `data: <one line of JSON>`, HTTP 200 |
| INDEXED | `result.isError == false` **and** `result.structuredContent` present **and** the prose starts `Available pages for <repo>:` |
| NOT INDEXED | `result.isError == true` **and** `structuredContent` **absent** **and** the prose starts `Error fetching wiki for <repo>: Repository not found.` |
| Everything else | `CANNOT_DETERMINE` |

Honest statement of where the contract is weak: the INDEXED-versus-anything discriminator is
**structural** (`isError` plus `structuredContent` presence) and solid; the NOT-INDEXED-versus-malformed
discriminator is **prose only**, because both are `isError: true` with no `structuredContent`. The engine
matches that prose exactly and by prefix, and the test suite asserts it.

Defaults: `timeout = 30 s` per probe (a cold first call measured 6.6 s, so a much smaller value will
produce `CANNOT_DETERMINE` on a cold path), `max_probes = 5`. Only `http`/`https` endpoint schemes are
ever opened; `file:` or a custom scheme is refused as `CANNOT_DETERMINE` before an opener sees it.

## 5. The sync verdict and its preconditions

`sync` never fails its caller. Its exit status is `0` on **every** verdict, and `1` only with the opt-in
`--strict` when the verdict is not `PASS`. The shipped hook does not pass `--strict`.

| Verdict | Emitted when |
| --- | --- |
| `PASS` | a candidate was verified indexed; the README either already held the correct badge (`action=noop`) or was updated |
| `SKIP` | a precondition or an honest negative: `feature_disabled_by_config` (`--offline`, no README, unwritable README, no H1, mixed line endings, symlink escaping the root, atomic write failed, unparseable plan) or `topology_unsupported` (no GitHub identity among the resolved candidates, or no candidate indexed) |
| `CANNOT_DETERMINE` | not a git worktree, an invalid declared identity, a blind instrument or control needle, or an unresolvable identity |
| `DEFERRED` | another run holds the per-root lock (`concurrent-run`) — that run will produce the verdict |
| `DRY-RUN` | the badge **would** have been written; `--dry-run` |

SKIP reason codes are drawn from the §11.4.69 **closed** set — `topology_unsupported`,
`feature_disabled_by_config`, `network_unreachable_external` — so a consumer's `ab_skip_with_reason`
accepts them; this engine mints no new code.

### 5.1 Preconditions, checked in this order, all before any network work

1. The root is a git working tree (no `.git` → `CANNOT_DETERMINE not-a-git-worktree`: nothing was
   disabled, so this is not a SKIP).
2. `README.md` exists; it is not a symlink escaping the root; it is readable **and** writable.
3. It has an H1 heading (the badge row is placed relative to it) and does **not** have mixed line endings
   (the engine refuses to normalise them).
4. `--offline` short-circuits here: `the index probe was deliberately disabled, so no badge may be
   asserted`.
5. A per-root exclusive `flock` is taken (`--lock-wait S` to wait); failing it is `DEFERRED`, never a
   write.

Only then is the identity resolved and the oracle probed. Because the README is validated before the probe,
a project that cannot be written to never spends a network call — and a project that cannot be probed
never has its README touched.

## 6. The badge line, the markers and the six actions

| Constant | Value |
| --- | --- |
| image | `https://img.shields.io/badge/Ask-DeepWiki-6E4AFF` |
| alt text | `Ask DeepWiki` |
| link | `https://deepwiki.com/<owner>/<repo>` |
| slot markers | `<!-- deepwiki-badge:begin -->` … `<!-- deepwiki-badge:end -->` |

**The image is shields.io; only the link points at DeepWiki.** That split is load-bearing:
`https://deepwiki.com/badge.svg` is **not** an image endpoint (measured: HTTP 429, `text/html`,
bot-protection page), so it renders as a broken picture. That exact mistake broke this repository's own
README once, which is why `scripts/testing/verify_readme_badge_images.sh` exists and why `deepwiki.com` is
deliberately absent from `config/badge_image_hosts.list`.

`plan_readme()` is pure — same input, same output, no I/O — and returns one of six actions:

| Action | Meaning |
| --- | --- |
| `noop` | already correct; the file is **not** touched (byte-identical) |
| `slot-updated` | a badge inside the marked slot was corrected; duplicates outside the slot were dropped |
| `corrected` | an existing DeepWiki badge was corrected in place, duplicates removed |
| `appended-to-row` | the badge joined the existing top badge row |
| `inserted-row` | a new badge line was created immediately below the H1 |
| `cannot-parse` | nothing was done; the detail says why |

A write is atomic: a temp file in the **same directory**, `fsync`, then `os.replace`. An interrupted run
can never leave a half-written README, and the trailing-newline/CRLF style of the original is preserved
(`line_ending_style()`; mixed endings are refused rather than normalised).

## 7. Candidate resolution

The engine asks "which identity could this project legitimately be badged as?" and answers it from
declared data only — no guessing. Order is a pure function of that data: every tier but 1 and 7 is
norm-sorted, so neither git's remote enumeration order nor the filesystem's recipe order can change the
winner. Duplicate `(host, owner, repo)` triples are probed once.

| Tier | Source |
| --- | --- |
| 1 | `repo =` in `config/deepwiki_badge.conf` (or `--repo`) — highest precedence |
| 2 | the `origin` remote's fetch URL |
| 3 | every other remote's fetch URLs (norm-sorted) |
| 4 | every remote's **push** URLs (norm-sorted) |
| 5 | `upstreams/*.sh` / `Upstreams/*.sh` recipes marked primary (`UPSTREAMABLE_PRIMARY`) |
| 6 | the remaining recipes |
| 7 | `extra_repos` from the config, in the order written |

Only `github.com` identities are `probeable=yes`: DeepWiki indexes GitHub only, so a Codeberg, GitLab,
GitVerse or m3w identity is listed and marked `probeable=no` rather than probed and misread. If **no**
candidate is probeable the verdict is `SKIP topology_unsupported` naming the hosts seen; if nothing
resolves at all it is `CANNOT_DETERMINE no-repository-identity` (`nothing is guessed`).

`max_probes` bounds the sweep. Candidates beyond the cap are reported as `not_probed=N` — never as an
unprobed negative.

## 8. Consumer configuration and precedence

`<root>/config/deepwiki_badge.conf` is optional consumer DATA (`scripts/deepwiki/deepwiki_badge.conf.example`
is the annotated template). Format: `key = value`, `#` starts a comment, keys case-insensitive, `-`
normalised to `_`, a blank value ignored.

| Key | Default | Environment |
| --- | --- | --- |
| `repo` | — (tier 1) | — |
| `extra_repos` | — | — |
| `control_repo` | `facebook/react` | `DEEPWIKI_CONTROL_REPO` |
| `mcp_url` | `https://mcp.deepwiki.com/mcp` | `DEEPWIKI_MCP_URL` |
| `timeout` | `30` | `DEEPWIKI_TIMEOUT` |
| `max_probes` | `5` | — |

Precedence: **an explicit command-line flag always wins** (the engine records which option fields the
caller actually set), then the config file, then the environment, then the built-in default. A value that
does not cast (e.g. `timeout = soon`) is ignored rather than fatal.

Set `repo =` **only** when the project name and its DeepWiki name genuinely differ and neither the remotes
nor the recipes carry the indexed name: an identity that is not indexed simply yields no badge, so a wrong
value silently costs you the badge.

## 9. Hook wiring — `post_update_hook.sh` STEP 5d

`scripts/post_update_hook.sh` runs `sync_deepwiki_badge` on **every** constitution pull, changed files or
not, right after STEP 5c (upstream sync check), above the "nothing to propagate" early return — so a
consumer that never had the badge learns about it on its next pull. The engine lives in the constitution
checkout and is invoked **by reference** (§11.4.28 / §11.4.177); the consumer supplies only data.

`DEEPWIKI_BADGE_SYNC` selects the mode:

| Mode | Effect |
| --- | --- |
| `offline` (**default**) | runs the engine with `--offline`: no network, no write. A constitution pull must never make an unsolicited request to a third-party service. |
| `dry-run` | probes the oracle, writes nothing |
| `apply` | writes the badge after a **verified** positive |
| `off` | does not run the engine at all |
| anything else | a WARNING, then treated as `offline` — **never** as `apply` |

The step cannot fail the hook: the engine exits 0 on every verdict, the call keeps `|| rc=$?`, and the
function always returns 0. An unexpected non-zero exit, and a `CANNOT_DETERMINE` while `apply` was asked
for, are recorded as **WARNINGS**, never as ERRORS (§11.4.201(1): a false refusal is as wrong as a missed
defect). A constitution revision without the engine is an honest SKIP.

The hook is not the only possible trigger; a periodic systemd `--user` timer calling the same idempotent
command is the repository's existing pattern for recurring work, and the exact units are in the
[guide §3b](../guides/deepwiki_badge.md). The engine is **not** wired into release preparation: phase 3 of
`scripts/release/release_all.sh` refreshes the *documentation* badge row
(`scripts/testing/update_readme_badges.sh`), which is a different badge.

## 10. Idempotency

Idempotency is a property of the pair, not a promise:

- `plan_readme()` is pure, and returns `noop` with the **original** text when the badge is already correct,
  so a correct README is never rewritten (no mtime churn, no diff noise).
- Duplicates are collapsed: one badge survives (inside the slot when the project uses one), others are
  removed.
- The verify path costs one bounded HTTPS POST (plus one control probe when the answer would be negative),
  so re-running is cheap and safe.
- The per-root `flock` (`/tmp/deepwiki-badge-<sha256(root)[:16]>.lock`) makes two concurrent runs
  serialise; the loser reports `DEFERRED` instead of racing a write.
- Repeated `sync` runs on this repository returned `action=noop` (§11.1).

## 11. Evidence: verdict lines and a real run

Every run prints one machine-readable line, `key=value`, with whitespace-bearing values quoted:

```text
DEEPWIKI_SYNC verdict=PASS repo=acme/widget badge=https://deepwiki.com/acme/widget action=noop
DEEPWIKI_SYNC verdict=SKIP reason=topology_unsupported detail="..." probes=2
DEEPWIKI_DETECT state=INDEXED repo=acme/widget exit=0 http=200
```

`detect` adds a second line carrying the oracle's own words (`evidence: …`, first 200 characters), and
`--json` prints `{state, repo, exit, http, reason, verbatim}` instead.

### 11.1 Transcripts, measured at this revision

Identity resolution, with no network:

```text
$ bash scripts/deepwiki/deepwiki.sh candidates --root .
candidate=HelixDevelopment/constitution tier=2 host=github.com … probeable=yes source=remote:origin:url
candidate=helixdevelopment/constitution tier=3 host=codeberg.org … probeable=no source=remote:codeberg:url
candidate=HelixDevelopment/HelixConstitution tier=3 host=github.com … probeable=yes source=remote:github:url
… (9 candidates)
DEEPWIKI_CANDIDATES count=9
```

The canonical badge line (offline):

```text
$ bash scripts/deepwiki/deepwiki.sh badge HelixDevelopment/HelixConstitution
[![Ask DeepWiki](https://img.shields.io/badge/Ask-DeepWiki-6E4AFF)](https://deepwiki.com/HelixDevelopment/HelixConstitution)
```

The four detect verdicts:

```text
$ bash scripts/deepwiki/deepwiki.sh detect facebook/react                    # control needle
DEEPWIKI_DETECT state=INDEXED repo=facebook/react exit=0 http=200 reason="index present"
  evidence: Available pages for facebook/react:
→ exit 0

$ bash scripts/deepwiki/deepwiki.sh detect zzz-no-such-owner-9f3a/zzz-no-such-repo-9f3a
DEEPWIKI_DETECT state=NOT_INDEXED repo=zzz-no-such-owner-9f3a/zzz-no-such-repo-9f3a exit=1 http=200 reason="DeepWiki reports 'Repository not found' for this identifier"
  evidence: Error fetching wiki for zzz-no-such-owner-9f3a/zzz-no-such-repo-9f3a: Repository not found. Visit https://deepwiki.com/… to index it.
→ exit 1   (reported only because the control probe in the same process run was INDEXED)

$ bash scripts/deepwiki/deepwiki.sh detect a/b/c
DEEPWIKI_DETECT state=INVALID_IDENTIFIER repo=a/b/c exit=3 http=0 reason="identifier is not owner/repo"
→ exit 3   (no network call was made)

$ bash scripts/deepwiki/deepwiki.sh sync --root . --dry-run
DEEPWIKI_SYNC verdict=PASS repo=HelixDevelopment/constitution url=https://deepwiki.com/HelixDevelopment/constitution badge="[![Ask DeepWiki](…)](…)" action=noop source=remote:origin:url readme=README.md probes=1
→ exit 0
```

Read the last line as the idempotency proof: the verified positive produced `action=noop`, i.e. the README
already carries the correct badge and was not touched. Note also which candidate won — the **origin**
remote (tier 2), not the first alphabetically.

## 12. Honest limits

- **DeepWiki indexes GitHub only.** A project whose only remotes are GitLab/Codeberg/m3w/GitVerse/GitFlic
  gets `SKIP topology_unsupported` with the hosts named. That is a topology fact, not a defect.
- **`Repository not found` is ambiguous.** It covers "not indexed", "not visible to DeepWiki" (private or
  unlisted) and "misspelled". The engine will not assert which.
- **The web UI cannot answer the question** (429 for every repository, differing bytes per request), so a
  human "checking in the browser" is not a second opinion — it is a blind oracle.
- **`--no-control` weakens the negative.** Without the control probe a `NOT_INDEXED` rests on the prose
  alone; use it only to diagnose the oracle.
- **`--mcp-url` pointing at a local fixture proves the engine's logic, never the real index** (§11.4.289).
- **A `PASS` proves an index exists, not that its content is good**, current, or complete.
- **`UNCONFIRMED:`** whether the oracle's prose or frame shape can change without notice (a change would
  surface as `CANNOT_DETERMINE`, which is the designed behaviour); whether a private repository can ever
  be made visible to DeepWiki without changing its identifier; and how the endpoint behaves above the
  engine's probe budget (the engine never asks more than `max_probes` per run).
- **The shell front end is not executable** at this revision (`0664`); `bash <path>` is required. The
  shipped hook already calls it that way.

## 13. Reference tables

### 13.1 Exit codes

| Command | Code | Meaning |
| --- | --- | --- |
| `detect` | 0 / 1 / 2 / 3 | INDEXED / NOT_INDEXED / CANNOT_DETERMINE / INVALID_IDENTIFIER |
| `sync` | 0 | the verdict was reached and emitted (PASS, SKIP, CANNOT-DETERMINE, DEFERRED, DRY-RUN) |
| `sync --strict` | 1 | the verdict was not PASS (opt-in; never used by hook wiring) |
| `candidates` | 0 | always (even `count=0`) |
| `badge` | 0 / 64 | printed / not `owner/repo` |
| any | 64 | usage error, or `python3` missing (the shell front end) |

### 13.2 Files and locations

| Path | Role |
| --- | --- |
| `scripts/deepwiki/deepwiki.sh` | shell front end (invoke with `bash`) |
| `scripts/deepwiki/deepwiki.py` | the engine and its measured contract |
| `scripts/deepwiki/deepwiki_badge.conf.example` | annotated consumer template |
| `scripts/deepwiki/test_deepwiki.py`, `test_deepwiki.sh`, `mutation_test_deepwiki.sh` | unit contract, shell suite, paired mutation |
| `<root>/README.md` | the only file `sync` ever writes |
| `<tmp>/deepwiki-badge-<hash16>.lock` | the per-root `flock` |
| `config/badge_image_hosts.list` | the hosts a badge **image** may come from (`deepwiki.com` is deliberately absent) |
