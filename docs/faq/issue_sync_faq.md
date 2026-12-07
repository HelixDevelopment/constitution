# Issue Sync FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:59:48Z |
| Status | active |
| Status summary | Short answers to the questions people actually ask about the workable-items Issues mirror and its document chain, each tied to the command, the config key or the exit code that settles it. |
| Authority | The scripts govern. §11.4.300, §11.4.93 / §11.4.95, §11.4.106 / §11.4.60, §11.4.156, §11.4.296, §11.4.289, §11.4.257. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Turning it on](#turning-it-on)
- [What it does and does not do](#what-it-does-and-does-not-do)
- [Drift](#drift)
- [Inbound](#inbound)
- [Running and scheduling](#running-and-scheduling)
- [Honesty](#honesty)


Related: [issue_sync guide](../guides/issue_sync_guide.md) · [issue_sync manual](../manuals/issue_sync_manual.md)

## Turning it on

**Nothing happens when I run it. Is it broken?**

No — it is **OFF by default**. With no `.workable-items-sync.yaml`, or `enabled: false`, every command
prints `disabled (default OFF): nothing to do` and exits 0. That is the shipped state of this repository
too. Turning it on is a deliberate tracked edit in the consuming project.

**`enabled: yes` is rejected. Why?**

The config loader is strict on purpose: only `true` / `false` are booleans; YAML 1.1's `yes` / `no` / `on` /
`off` stay strings, so a config can never silently switch a mirror to trackers on. Write `true`.

**Why does `apply` refuse even though I configured `mode: apply`?**

Four gates, in order: `--apply` on the command line **and** `mode: apply` **and** an `apply_decision` that
is an existing, non-empty, **git-tracked** file inside the repository **and** a host whose write verbs are
proven. Each refusal names the gate it failed. A path in a YAML file is not a recorded operator decision —
that is why the file must be tracked.

**Which hosts can actually be written to?**

Only those listed in `config/forge/issue_sync_proven.tsv` **and** whose evidence file exists and carries a
line starting `LIVE-CREATE-READBACK-RECORDED` naming that host. At this revision: `git.m3w.org`,
`codeberg.org`, `gitlab.com`, `gitflic.ru`. GitHub and GitVerse stay `UNCONFIRMED` and therefore read-only.
A row may be added only together with its recorded evidence.

## What it does and does not do

**What exactly lands on an issue?**

A generated public summary: `[<ID>] <title>`, the type, status and severity, a link to the owning
repository, and a repository-relative pointer to `docs/workable_items.db` with the item id — plus a hidden
footer carrying the item key. That is the whole mirror.

**Why is the item's description not on the issue?**

By operator decision (2026-11-25) the issue text is a generated summary: `description` is a fixed sentence,
and the database's `description`, `body_md` and `forensic_anchor` are **never** sent. So a verbatim operator
quote, a reproduction log or a test diary can neither leak to a tracker nor block an item. Read them in the
repository.

**Can somebody edit an issue and change the item?**

No. The database is the source of truth; a tracker edit is a CONFLICT (`tracker-edited`), it is preserved as a
reviewable proposal, and the next apply resets the tracker. Nothing is adopted inbound without a human.

**Will it mirror my submodules' items?**

Only own-org submodules, and only with `scope.recursive: true`; third-party submodules are never synced. Items
route to the repository that **owns** them, so a run against one repository never writes another repository's
items — and it tells you how many it did not send.

**Why did an issue not appear on a mirror I listed?**

Because only the owning repository's trackers receive an item (`visibility_policy: owning-repo`, the only
allowed value). A mirror is declared in `mirrors:` as `HOST/OWNER/REPO → owning HOST/OWNER/REPO`, and only
then is it treated as a declared mirror of that owner.

## Drift

**How do I check drift without changing anything?**

`bash scripts/verify_issues_sync.sh --owner-repo HOST/OWNER/REPO --target HOST/OWNER/REPO`. Exit `0` = every
enabled leg matches the database, `1` = drift (ids and trackers named), `2` = cannot determine (never a pass).
`reconcile` goes further: it *classes* each difference (`missing-in-tracker`, `db-ahead`, `tracker-edited`,
`duplicate`, `orphan`, `anomaly`) and still writes nothing. `status` is the offline one: it compares content
hashes with `issue_sync_map` and prints a pending count, no network.

**`verify` exited 2 with `no-items-routed`. Surely "nothing to compare" means in sync?**

No. Nothing to compare is **not** "in sync" — that is exactly the silent pass this mechanism refuses. Check
`--owner-repo`, `--db-repo` and the item id prefixes.

**`verify` exited 2 because of `comments-unsupported`. Can I make it pass?**

Not without the adapter gaining the read verb. Comments and assignees are read only where the adapter reports
them (GitHub today); elsewhere the leg is honestly `comments-unsupported` / `assignees-unsupported` and the run
exits 2 on every attempt — which is the correct answer, not a nuisance to suppress.

**`apply` said `REFUSED reason tracker-edits-not-preserved`. What now?**

Run `pull --write` to save each conflicting tracker version as a proposal under `docs/issues_sync/inbound/`,
review them, then apply again. If a proposal had to withhold a secret shape or truncate the text it is `lossy`,
and apply stays refused until you have read the tracker text and pass `--ack-lossy-capture` (global to the run,
so read every lossy proposal first). The guard sits in the run path itself, so the post-merge hook's background
apply obeys it too.

**Every legacy synced issue suddenly reads as a conflict. Regression?**

No — it is fail-closed by design. An issue with no recorded last write (`rendered_sha`) is treated as
`tracker-edited`. Legacy rows synced before that column existed have no record, so after the database moves
they read as conflicts until their engine text is captured once with `pull --write`. Review the proposals and
discard them; it is one-time noise, not a defect.

**How do I fix the tracker documents (Issues/Fixed, summaries, HTML/PDF) rather than the mirror?**

That is the document chain, not the mirror:
`bash scripts/testing/sync_issues_docs.sh` regenerates trackers → summaries → `--skip-formats`-less export, in
that order; `--check` reports staleness and writes nothing (exit 1 stale, 7 formats unverified). Note that a
fresh checkout can report `STALE` purely because every mtime is the checkout time — treat it as a regeneration
hint, not proof of content drift.

**Does the database or the tracker win?**

The database. Inbound is reviewable PROPOSALS; a conflicting tracker edit is REPORTED and never silently
applied.

## Inbound

**Are new GitHub/GitLab issues imported automatically?**

No. Reading new intake is default OFF (`inbound.enabled`), and even with `--write` the output is proposal
files, never items. Adopting a proposal is a human opening or updating the item the normal way
(`workable-items add` / `update`) and marking the proposal `ADOPTED` or `REJECTED`.

**Why was my own mirror issue proposed as new intake?**

It should not be: engine-owned issues are recognised by the hidden footer and never re-imported. An issue with
the `wi-sync` label but **no** footer is proposed as `footer-stripped`, because the footer — not the label — is
what proves ownership. A footer naming a different item than the title is likewise treated as intake.

**Is trackers' text safe to read?**

It is treated as data: normalised, length-capped, scanned for secret and personal-data shapes (a hit withholds
the whole text and records the kinds), and placed only inside a code fence longer than any backtick run it
contains. Nothing in the pipeline executes it or calls the workable-items tool.

**What is `--private-corpus`?**

One or more files whose 8-word shingles must never leave the repository (repeatable, also
`ISSUE_SYNC_PRIVATE_CORPUS`, path-separated). An unreadable or empty corpus is **exit 2** — fail closed, because
a fingerprint set that matches nothing protects nothing.

## Running and scheduling

**Where may it run?**

Never in CI/CD (§11.4.156): the verifier needs credentials a runner should not hold. Run it from a workstation
or a `systemd --user` timer, at most every `interval_hours` (1..24).

**Which command should the schedule run?**

`scripts/verify_issues_sync.sh` — read-only, no writes to tracker or database. The post-merge hook is what
*applies*, detached under a lock, and only when the mechanism is enabled with `mode: apply`.

**What does the pre-commit hook refuse?**

A commit whose database changes are not reflected in the mirror map, unless `ISSUE_SYNC_ACK=1`. It is offline:
no network, no token, just the map comparison.

**One command for the whole chain?**

`bash scripts/issues_sync_pipeline.sh run` (read-only: Docs Chain doctor + verify, then verify) or
`run --write` (doctor + sync, `pull --write`, verify). The outbound stage inside it is a PLAN: a stage refuses
`--apply` / `--write` with exit 2, by design.

**Does it print my token?**

No. Tokens are resolved by variable name and sent only to the origin named in `config/forge/hosts.tsv`, with
redirects refused. The output names the source (`env:` / keys file), never a value.

**How do I prove the mechanism's own logic?**

`bash scripts/verify_issues_sync.sh --prove-failure` runs paired mutations over an in-memory tracker double.
That proves this tool's logic — not any host's behaviour, and never that a real issue exists.

## Honesty

**What would make me distrust a green result?**

`verify` exiting 0 while the mirror is disabled, or while no item routes to the repository — neither can happen
without you seeing it: disabled prints `disabled`, and no-routed-items is exit 2. What a green `verify` does
**not** prove: that the tracker pages render well, that a human agrees with the summary, or that a host's write
path still works (that is the `issue_sync_proven.tsv` evidence, which is dated).

**`UNCONFIRMED:` anything?**

Whether GitHub will accept issue writes once a token carries `Issues: write` (the recorded attempt answered 403
with `x-accepted-github-permissions: issues=write; pull_requests=write`), and whether GitVerse's issue-create
endpoint works at all (`POST /issues` answered 403 with an empty body while labels and milestones were writable
with the same token). Both stay out of the proven list until a live create and read-back is recorded. No live
INBOUND read (pull, comments) has been recorded either: inbound is proven against the double only.
