# DeepWiki Badge FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:59:48Z |
| Status | active |
| Status summary | Short answers to the questions people actually ask about the "Ask DeepWiki" badge engine, each tied to the measured contract, the verdict or the script that settles it. |
| Authority | The scripts govern. §11.4.6, §11.4.69, §11.4.201 / §11.4.273, §11.4.259, §11.4.28 / §11.4.177, §11.4.18, §11.4.257. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [The verdict](#the-verdict)
- [The badge](#the-badge)
- [Running it](#running-it)
- [Wiring and configuration](#wiring-and-configuration)
- [Honesty](#honesty)


Related: [DeepWiki badge manual](../manuals/deepwiki_badge_manual.md) · [DeepWiki badge guide](../guides/deepwiki_badge.md)

## The verdict

**The engine told me `CANNOT_DETERMINE`. Is my project not indexed?**

Unknown — and that is exactly what the value means. It says the *instrument* could not decide: transport or
protocol error, an unrecognised response shape, a blind control needle, or a refused endpoint. Reading it as
"not indexed" is the single mistake this engine is built to prevent. Only `NOT_INDEXED` means the oracle said
"Repository not found", and only after a control repository was seen as indexed in the same run.

**So what would make it say `NOT_INDEXED`?**

An `isError: true` frame with no `structuredContent` whose prose starts, exactly,
`Error fetching wiki for <owner/repo>: Repository not found.` — plus a successful control probe. Anything
else, including a reworded message, is `CANNOT_DETERMINE`.

**Why does a reworded message become "unknown" instead of "not indexed"?**

Because the NOT-INDEXED-versus-malformed discriminator is **prose only** (both are `isError: true` with no
`structuredContent`). Matching unknown prose as a negative would turn a far-side wording change into a
silently wrong answer about your project. Unknown prose is therefore classified `CANNOT_DETERMINE`
(§11.4.201: a null needs a control before it means "absent").

**What is the control needle, and can I turn it off?**

A repository independently known to be indexed (default `facebook/react`). When no candidate answers
"indexed", the engine probes the control with the same instrument in the same run; if the control is not
indexed either, the answer becomes `CANNOT_DETERMINE` — the instrument is blind, not your repository absent.
`--no-control` disables it, and is for diagnosing the oracle only. `--control OWNER/REPO` or
`DEEPWIKI_CONTROL_REPO` replaces it.

**Why did `detect a/b/c` exit 3 and make no network call?**

A three-segment path is not `owner/repo`. The server would accept `a/b/c` as a host-qualified custom-domain
form and answer with the NOT-INDEXED prose, which would be a false negative. The engine rejects it locally
(`INVALID_IDENTIFIER`, exit 3) so that can never happen.

**Why does detection go through an MCP endpoint instead of the website?**

Because the website cannot answer. Measured 2026-12-04, `https://deepwiki.com/<owner>/<repo>` answers
**HTTP 429 `Vercel Security Checkpoint`** for an indexed repository, an unindexed one and a fabricated one
alike, and two requests for the same URL return different bytes (per-request challenge randomisation, not
repository state). The web UI is blind; `https://mcp.deepwiki.com/mcp` is the oracle.

**Can I check in a browser instead?**

No — see above. A browser check is a second blind oracle, not a second opinion.

## The badge

**The badge image 404s / renders broken. Why?**

Someone used `https://deepwiki.com/badge.svg` as the image. It is **not** an image endpoint (HTTP 429,
`text/html`, bot-protection page). The badge **image** must be shields.io; only the **link** points at
DeepWiki:

```markdown
[![Ask DeepWiki](https://img.shields.io/badge/Ask-DeepWiki-6E4AFF)](https://deepwiki.com/<owner>/<repo>)
```

`scripts/testing/verify_readme_badge_images.sh` exists to catch exactly this, and `deepwiki.com` is
deliberately absent from `config/badge_image_hosts.list`.

**Which repository does the badge link to?**

Whichever candidate was verified indexed — which is not necessarily the first one listed. Candidates are
probed in a documented order (declared `repo =`, then the `origin` remote, then other remotes, push URLs,
upstream recipes, then `extra_repos`), and the winner is the first that answers `INDEXED`. On this
repository that is `HelixDevelopment/constitution` from the origin remote, not the alphabetically-first
mirror.

**Can I force a particular identity?**

Yes: `repo = owner/name` in `config/deepwiki_badge.conf` (or `--repo`). It is the highest-precedence
candidate. Set it **only** when the project name and its DeepWiki name genuinely differ — a wrong value
silently costs you the badge, because an unindexed identity simply yields no badge.

**My project is on GitLab / Codeberg / m3w / GitVerse / GitFlic only.**

Then the verdict is `SKIP` with reason `topology_unsupported` and the hosts named: DeepWiki indexes GitHub
only. Candidates on those hosts are listed with `probeable=no` rather than probed and misread.

**The README has two badges now. Did the engine duplicate it?**

No — it collapses duplicates. With the slot markers present one badge survives **inside** the slot
(`action=slot-updated`); without markers the first badge is corrected in place and later ones removed
(`action=corrected`). If you see duplicates, someone edited the file by hand after a run.

**Can I choose where the badge goes?**

Put the `<!-- deepwiki-badge:begin -->` / `<!-- deepwiki-badge:end -->` markers where you want it; the engine
keeps exactly one badge between them. Without markers the badge joins the existing top badge row, or is
inserted immediately below the H1.

**Does a run rewrite my README even when nothing changed?**

No. When the badge is already correct the action is `noop`, the file is not opened for writing, and its
mtime is unchanged.

**What if the write is interrupted?**

It cannot leave a half-written README: the engine writes a temp file in the same directory, `fsync`s it and
`os.replace`s it. It also refuses to normalise mixed line endings, so a CRLF file stays CRLF.

## Running it

**`./scripts/deepwiki/deepwiki.sh` says "Permission denied".**

At this revision the front end is mode `0664`, not executable. Invoke it with `bash`:
`bash scripts/deepwiki/deepwiki.sh …`. That is what the shipped hook does.

**What does `sync` exit with when DeepWiki is down?**

`0`. `sync` exits 0 on every verdict (PASS, SKIP, CANNOT-DETERMINE, DEFERRED, DRY-RUN) so a third-party
outage can never fail a build; `1` only with the opt-in `--strict`. The shipped hook never passes
`--strict`.

**`DEFERRED` — what happened?**

Another run holds the per-root lock (`/tmp/deepwiki-badge-<hash16>.lock`). That run will produce the verdict.
`--lock-wait S` makes a second run wait instead of deferring.

**Nothing is written even though the index exists. What check failed first?**

Before any network call, `sync` requires: a git working tree, an existing readable **and writable**
`README.md` that is not a symlink escaping the root, an H1 heading, and non-mixed line endings. Each failure
is a `SKIP` with its own reason and detail. The reason code is always from the §11.4.69 closed set
(`feature_disabled_by_config`, `topology_unsupported`, `network_unreachable_external`).

**How do I see what it decided, in a parseable form?**

`detect` prints `DEEPWIKI_DETECT state=… repo=… exit=… http=… reason="…"` plus an `evidence:` line with the
oracle's own words, or `--json` for `{state, repo, exit, http, reason, verbatim}`. `sync` prints one
`DEEPWIKI_SYNC verdict=… key=value …` line, with whitespace-bearing values quoted.

**The probe times out. Can I raise the budget?**

`--timeout S` (or `timeout =` / `DEEPWIKI_TIMEOUT`). The default is 30 s, set deliberately: a cold first call
was measured at 6.6 s, so a much smaller value produces `CANNOT_DETERMINE` on a cold path.

## Wiring and configuration

**Is it wired automatically?**

Yes, for constitution pulls: `scripts/post_update_hook.sh` runs STEP 5d on **every** pull, above the "nothing
to propagate" early return, so a consumer that never had the badge learns about it on its next pull. The
default mode is `offline` — no network, no write.

**How do I let it actually write?**

`DEEPWIKI_BADGE_SYNC=apply` for that pull (or in the systemd unit if you schedule it). `dry-run` probes and
writes nothing; `off` skips the engine entirely; an unrecognised value is a WARNING and is treated as
`offline`, never as `apply`.

**Why is the default offline?**

Because a constitution pull must never make an unsolicited request to a third-party service, and because the
badge is a write into the consumer's README — a reviewed document.

**Can a DeepWiki outage break my pull?**

No. The engine exits 0 on every verdict and the hook function always returns 0; unexpected exits and a
`CANNOT_DETERMINE` under `apply` are recorded as WARNINGs, never as errors.

**Does the release engine add the badge?**

No. `scripts/release/release_all.sh` refreshes the **documentation** badge row via
`scripts/testing/update_readme_badges.sh`, which is a different badge. If you want the DeepWiki badge
refreshed before a release, add the one line yourself — it is your edit, not shipped wiring.

**Which file configures it, and can a flag override it?**

`<project>/config/deepwiki_badge.conf` (optional; the annotated template is
`scripts/deepwiki/deepwiki_badge.conf.example`). Precedence is **command-line flag, then config file, then
environment, then default** — a flag you actually passed always wins.

**Do I need the config file at all?**

Usually not. The engine resolves the identity from `.git/config` and `upstreams/*.sh`; in the normal case the
origin remote is the correct answer.

**What does `max_probes` do?**

It bounds the sweep (default 5). Candidates beyond the cap are reported as `not_probed=N` — never presented as
unprobed negatives.

## Honesty

**A `PASS` — what exactly does it prove?**

That the oracle returned a positive frame for that identifier in that run, and that the README now holds one
correct badge line (or already did). It does not prove the wiki content is good, current or complete.

**Is pointing `--mcp-url` at a local fixture a live test?**

No. It proves the engine's own logic against a known input and is never evidence about the real index
(§11.4.289).

**`UNCONFIRMED:` anything?**

Whether the oracle's prose or frame shape can change without notice (a change surfaces as
`CANNOT_DETERMINE` — the designed behaviour, not a crash); whether a private repository can ever be made
visible to DeepWiki without changing its identifier; and how the endpoint behaves beyond the per-run probe
budget.
