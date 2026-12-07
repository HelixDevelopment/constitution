# deepwiki.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:05:45Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The detection contract (measured, not invented)](#the-detection-contract-measured-not-invented)
- [Candidate precedence](#candidate-precedence)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The engine behind the "Ask DeepWiki" badge: a verified indexing oracle plus an idempotent, byte-conservative
README writer. One question — *is this project, or one of its declared upstreams, genuinely indexed on
DeepWiki?* — answered from the real index, and a badge written only from a verified positive.

The engine is **decoupled by construction**: it carries no project literal. The badge image host, the MCP
endpoint, the control repository and the candidate precedence are documented defaults overridable by consumer
DATA (`.git/config`, `upstreams/*.sh`, `config/deepwiki_badge.conf`, `DEEPWIKI_*` environment variables). A
consumer inherits it **by reference** (§11.4.28 / §11.4.177) and supplies only data.

## The detection contract (measured, not invented)

Everything below was measured against the live service on 2026-12-04 (`serverInfo: DeepWiki 4.0.2`). It is
recorded here because the shape is what the code depends on.

**The oracle is `https://mcp.deepwiki.com/mcp`, not the web UI.** The web UI answers HTTP 429 `Vercel Security
Checkpoint` for indexed, unindexed and fabricated repositories alike, and two requests for the *same* URL
return different bytes (per-request challenge-script randomisation). It cannot discriminate — it is blind.
The MCP endpoint can: one JSON-RPC `tools/call` of `read_wiki_structure`, no authentication, no session.

Request:

```http
POST https://mcp.deepwiki.com/mcp
Content-Type: application/json
Accept: application/json, text/event-stream      <- BOTH are mandatory; anything else answers 406

{"jsonrpc":"2.0","id":1,"method":"tools/call",
 "params":{"name":"read_wiki_structure","arguments":{"repoName":"<owner>/<repo>"}}}
```

Response framing: Server-Sent Events, exactly one event — `event: message`, then `data: <one line of JSON>`.

| Outcome | `result.isError` | `result.structuredContent` | prose |
| --- | --- | --- | --- |
| **INDEXED** | `false` | **present** | starts `Available pages for <repo>:` |
| **NOT_INDEXED** | `true` | **absent** | starts `Error fetching wiki for <repo>: Repository not found.` |
| **CANNOT_DETERMINE** | anything else | anything else | anything else |

**Where the contract is weak, stated honestly.** INDEXED-versus-anything is **structural** (`isError` plus
`structuredContent` presence) and solid. NOT-INDEXED-versus-MALFORMED is **prose only**: both are
`isError: true` with no `structuredContent`; only the text differs. So unknown prose is classified
`CANNOT_DETERMINE`, never `NOT_INDEXED` — a wording change on the far side degrades to "withhold the badge and
say so", never to a silently wrong negative.

Exit codes:

| Code | State | Meaning |
| --- | --- | --- |
| 0 | `INDEXED` | index present — safe to render the badge |
| 1 | `NOT_INDEXED` | DeepWiki answered "Repository not found" — withhold |
| 2 | `CANNOT_DETERMINE` | transport / protocol / unknown shape / blind control — withhold and flag; never 1 |
| 3 | `INVALID_IDENTIFIER` | local precondition failed; **no call was made** |
| 64 | usage | CLI misuse |

`sync` has a **different** contract, because it must never break a caller: exit `0` on every verdict
(`PASS`, `SKIP`, `CANNOT-DETERMINE`, `DEFERRED`, `DRY-RUN`); exit `1` only with `--strict`; `64` usage.

## Candidate precedence

Order is a pure function of declared data (§11.4.111, §11.4.50): every tier but 1 and 7 is norm-sorted, so
neither git's remote enumeration order nor the filesystem's recipe order can change the winner.

| Tier | Source | Meaning |
| --- | --- | --- |
| 1 | `config:repo` | the consumer's explicit `repo = owner/name` declaration |
| 2 | `remote:origin:url` | the origin remote's **fetch** URL — the project's own identity |
| 3 | `remote:<name>:url` | another remote's fetch URL, norm-sorted |
| 4 | `remote:<name>:pushurl` | a declared mirror push URL, norm-sorted |
| 5 | `recipe:<file>:primary` | a `UPSTREAMABLE_PRIMARY=1` recipe, norm-sorted |
| 6 | `recipe:<file>` | another enabled recipe, norm-sorted |
| 7 | `config:extra_repos` | the consumer's `extra_repos` list, in declared order |

Only `github.com` candidates are probed (DeepWiki indexes GitHub). Push URLs and upstream recipes are **mirrors**
and rank *below* the project's own fetch identity — which matters: measured on this repository, the recipe and
mirror names resolve to `HelixDevelopment/HelixConstitution`, which DeepWiki reports as **not indexed**, while
the origin fetch identity `HelixDevelopment/constitution` **is** indexed. A recipes-only strategy would find
nothing and withhold a badge that is legitimately owed.

## Prerequisites

- `python3` >= 3.10 (stdlib only: `urllib`, `json`, `re`, `fcntl`, `hashlib`, `tempfile`).
- No git binary required: remotes are read from `.git/config` (including the `.git`-as-a-**file** linked-worktree
  indirection via `commondir`), so the whole feature stays hermetically testable.
- Outbound HTTPS for a real probe; nothing else.

## Usage examples

```bash
python3 scripts/deepwiki/deepwiki.py detect acme/widget --json
python3 scripts/deepwiki/deepwiki.py sync --root . --dry-run
python3 scripts/deepwiki/deepwiki.py candidates --root .
python3 scripts/deepwiki/deepwiki.py badge acme/widget
```

Library use (the interface the test suite drives):

```python
import deepwiki
probe  = deepwiki.probe("acme/widget", "https://mcp.deepwiki.com/mcp", 30.0)   # -> Probe(state, exit_code, ...)
result = deepwiki.run_sync(deepwiki.Options(root="."))                        # -> Result(verdict, **fields)
plan   = deepwiki.plan_readme(text, deepwiki.badge_markdown("acme", "widget")) # -> (new_text, action, detail)
```

## Edge cases

Every case the design review enumerated is implemented and covered by a named test case.

| Case | Behaviour |
| --- | --- |
| Badge already correct | `action=noop`, byte-identical, the file is not rewritten |
| Badge with the **wrong** URL | corrected in place; never a second badge |
| Hand-added badge, different alt text | normalised to the canonical form, one badge |
| Duplicate badges | collapsed to one (the first), unrelated text preserved |
| No badge row | a row is inserted immediately below the H1, so the §11.4.259 badge-row gates pass |
| Marked slot (`<!-- deepwiki-badge:begin/end -->`) | only the slot is edited; duplicates outside it are removed |
| README has no H1 | `SKIP reason=feature_disabled_by_config`; never a guess about placement |
| README is a symlink inside the repo | written **through** to the target; the symlink survives |
| README is a symlink escaping the repo | `SKIP`; the target is never touched |
| README read-only | `SKIP`, one actionable line, nothing changed |
| CRLF | preserved, including on the inserted line |
| Mixed line endings | `SKIP` — normalising them is an unrelated diff |
| No trailing newline | preserved |
| Very large README | one line differs; nothing else is rewritten |
| Service unreachable / timeout | `SKIP`/`CANNOT-DETERMINE`; an existing badge is **preserved** |
| Non-GitHub host only | `SKIP reason=topology_unsupported`, the host named in the detail |
| Not a git working tree | `CANNOT-DETERMINE reason=not-a-git-worktree` |
| Two concurrent runs | one `PASS`, the other `DEFERRED reason=concurrent-run`; README never corrupted |
| No `config/` directory | nothing is created; the README is the only file touched |

**Reason codes are drawn from the §11.4.69 CLOSED set only** (`network_unreachable_external`,
`topology_unsupported`, `feature_disabled_by_config`). No member is minted here, because adding one would make
every consumer's `ab_skip_with_reason` reject it until migrated. One consequence, stated rather than hidden:
the closed set has **no** code for "the repository exists but is not indexed", so that outcome reuses
`topology_unsupported` with the verbatim tool message in `detail`/`verbatim`.

## Internal behaviour

1. **Config layering** — `Options` defaults, then `config/deepwiki_badge.conf`, then `DEEPWIKI_*` environment
   variables, never overriding a value the caller passed explicitly (tracked in `Options.provided`).
2. **Safety before network** — root exists, git tree present, README present and inside the root, writable, has
   an H1, has consistent line endings, and `--offline` is honoured. Only then is anything probed. A README that
   cannot be safely written is never probed for, so a broken README costs no network calls.
3. **Lock** — a deterministic `flock` file under the system temp directory, keyed by the sha256 of the root, held
   as a bare descriptor so its lifetime is explicit.
4. **Resolve** — candidates in the documented order, bounded by `--max-probes` (default 5; anything beyond the cap
   is reported as `not_probed=N`, never as an unprobed negative). The **first** `CANNOT_DETERMINE` aborts the
   sweep: a blind instrument cannot be trusted for the candidates it has not reached.
5. **Control needle** — before any negative, a known-indexed repository is probed with the same instrument. Blind
   control ⇒ `CANNOT-DETERMINE reason=probe-inconclusive`.
6. **Plan** — `plan_readme` is a pure function of (text, badge); it never touches the filesystem, which is why the
   whole writer is testable without a repository.
7. **Write** — `tempfile.mkstemp` in the same directory, `fsync`, then `os.replace`: an interrupted run can never
   leave a half-written README, and the symlink case writes the target rather than replacing the link.

## Related scripts

- `scripts/deepwiki/deepwiki.sh` — the shell front end.
- `scripts/deepwiki/test_deepwiki.sh` — the hermetic suite (62 cases).
- `scripts/deepwiki/mutation_test_deepwiki.sh` — paired §1.1 mutations (11).
- `scripts/deepwiki/deepwiki_badge.conf.example` — the consumer DATA file template.
- `scripts/testing/verify_readme_badge_images.sh` — the image-host rule the emitted badge must satisfy.
- `scripts/sync/verify_upstream_parity.sh` — the URL normaliser and upstream-union contract mirrored here.
- `docs/guides/deepwiki_badge.md` — the consumer-facing guide.

## Last verified

2026-12-05 — `test_deepwiki: PASS 62/62 cases 0 failed`; `mutation_test_deepwiki: PASS 11/11 mutations killed`.
Live: `detect HelixDevelopment/constitution` → `state=INDEXED exit=0`; `detect
HelixDevelopment/HelixConstitution` → `state=NOT_INDEXED exit=1`; `sync --root . --dry-run` →
`verdict=PASS action=noop probes=1` with the README byte-identical.
