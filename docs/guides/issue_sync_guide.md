# Issue Sync Guide — turning the mirror on, checking drift, and fixing it

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:59:48Z |
| Status | active |
| Status summary | Task-oriented walkthrough for the workable-items Issues mirror: enable it safely, read the plan, apply in tiers, verify, classify and fix drift, capture inbound proposals, and run the whole chain. Reference detail lives in the manual. |
| Authority | The scripts govern. §11.4.300 (the mirror), §11.4.93 / §11.4.95 (the database is the source of truth), §11.4.106 / §11.4.60 (doc sync), §11.4.156 (never in CI/CD), §11.4.296 (inbound intake), §11.4.289 (live evidence), §11.4.257. |
| Scope | Universal (§11.4.17). A consuming project supplies `.workable-items-sync.yaml` and its tokens (by variable NAME) as DATA. |
| Measured | 2026-12-04, at the revision of this document: `bash scripts/issue_sync.sh --help`; `bash scripts/issue_sync.sh status --owner-repo github.com/HelixDevelopment/HelixConstitution` (the mechanism is OFF in this repository — transcript in §1); `bash scripts/testing/sync_issues_docs.sh --check` (transcript in §6). No command in this guide wrote to a tracker or to the database. |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [1. Before you start](#1-before-you-start)
- [2. Step 1 — find out whether it is even on](#2-step-1-find-out-whether-it-is-even-on)
- [3. Step 2 — declare the mirror (and keep it OFF)](#3-step-2-declare-the-mirror-and-keep-it-off)
- [4. Step 3 — read the plan before anything writes](#4-step-3-read-the-plan-before-anything-writes)
- [5. Step 4 — decide whether you may write at all](#5-step-4-decide-whether-you-may-write-at-all)
- [6. Step 5 — apply in tiers](#6-step-5-apply-in-tiers)
- [7. Step 6 — verify, and read the three-valued answer](#7-step-6-verify-and-read-the-three-valued-answer)
- [8. Step 7 — classify and fix drift](#8-step-7-classify-and-fix-drift)
  - [8.1 Classify it (read-only)](#81-classify-it-read-only)
  - [8.2 Preserve the human's text, then apply](#82-preserve-the-humans-text-then-apply)
  - [8.3 The other direction — the documents](#83-the-other-direction-the-documents)
- [9. Step 8 — capture inbound proposals](#9-step-8-capture-inbound-proposals)
- [10. Step 9 — the whole chain in one command](#10-step-9-the-whole-chain-in-one-command)
- [11. Step 10 — wire the hooks and the schedule](#11-step-10-wire-the-hooks-and-the-schedule)
- [12. What it synchronises, and what it never does](#12-what-it-synchronises-and-what-it-never-does)
- [13. Troubleshooting](#13-troubleshooting)


Related: [issue_sync manual](../manuals/issue_sync_manual.md) · [issue_sync FAQ](../faq/issue_sync_faq.md) · [workable-items tracker](../Issues.md) · script companions [`sync_issues_docs.md`](../scripts/sync_issues_docs.md)

## Contents

- [1. Before you start](#1-before-you-start)
- [2. Step 1 — find out whether it is even on](#2-step-1--find-out-whether-it-is-even-on)
- [3. Step 2 — declare the mirror (and keep it OFF)](#3-step-2--declare-the-mirror-and-keep-it-off)
- [4. Step 3 — read the plan before anything writes](#4-step-3--read-the-plan-before-anything-writes)
- [5. Step 4 — decide whether you may write at all](#5-step-4--decide-whether-you-may-write-at-all)
- [6. Step 5 — apply in tiers](#6-step-5--apply-in-tiers)
- [7. Step 6 — verify, and read the three-valued answer](#7-step-6--verify-and-read-the-three-valued-answer)
- [8. Step 7 — classify and fix drift](#8-step-7--classify-and-fix-drift)
- [9. Step 8 — capture inbound proposals](#9-step-8--capture-inbound-proposals)
- [10. Step 9 — the whole chain in one command](#10-step-9--the-whole-chain-in-one-command)
- [11. Step 10 — wire the hooks and the schedule](#11-step-10--wire-the-hooks-and-the-schedule)
- [12. What it synchronises, and what it never does](#12-what-it-synchronises-and-what-it-never-does)
- [13. Troubleshooting](#13-troubleshooting)

## 1. Before you start

Three things must be true, and the guide does not work if any is missing:

| Need | Where it comes from |
| --- | --- |
| a workable-items SQLite database | `docs/workable_items.db` (default) — the single source of truth (§11.4.93) |
| the repository that **owns** the items | `--owner-repo HOST/OWNER/REPO`; items go only to that repository's trackers |
| tokens, if you intend to write | variable **names** in the environment or `~/api_keys.sh`; the engine never prints a value |

The engine's own usage, measured:

```text
$ bash scripts/issue_sync.sh --help
usage: issue_sync [-h] [--config CONFIG] [--db DB] [--target TARGET]
                  [--owner-repo OWNER_REPO] [--db-repo DB_REPO]
                  [--private-corpus PRIVATE_CORPUS] [--apply] [--only-open]
                  [--limit LIMIT] [--json] [--ack-lossy-capture] [--write]
                  [--out-dir OUT_DIR]
                  {plan,apply,verify,status,reconcile,pull}
```

Three entry points, one engine — use the narrowest one that does your job:

| Script | Use it for |
| --- | --- |
| `scripts/issue_sync.sh <cmd>` | the engine itself: `plan`, `apply`, `verify`, `status`, `reconcile`, `pull` |
| `scripts/verify_issues_sync.sh` | the verifier alone (`= issue_sync verify`), plus `--prove-failure` |
| `scripts/issues_sync_pipeline.sh <cmd>` | the facade: same commands plus `run` (the whole Docs Chain) and `init-context` |

## 2. Step 1 — find out whether it is even on

The mechanism is **OFF by default**, and "off" is a success, not an error: with no config file, or
`enabled: false`, every command prints one line and exits 0.

```text
$ bash scripts/issue_sync.sh status --owner-repo github.com/HelixDevelopment/HelixConstitution
disabled (default OFF): nothing to do
→ exit 0
```

That is this repository at this revision — no `.workable-items-sync.yaml` at the root, so nothing mirrors.
`status` is the one command that needs no `--target` and no network: it compares each item's current content
hash with the last recorded write and answers offline. It exits `1` when anything is pending (or a prefix
cannot be routed), `0` otherwise.

## 3. Step 2 — declare the mirror (and keep it OFF)

Copy the shipped template to the project root and edit it there. The template **must** ship
`enabled: false` (gate `CM-ISSUE-SYNC-TEMPLATE-DEFAULT-OFF`); turning it on is your tracked edit.

```bash
cp templates/workable-items-sync.yaml.template .workable-items-sync.yaml
```

Keys, as validated by `scripts/issue_sync/config.py`:

| Key | Allowed values | Notes |
| --- | --- | --- |
| `enabled` | `true` / `false` only | `enabled: yes` is a **validation error**, deliberately: the strict loader reads only `true`/`false` as booleans, so YAML 1.1 `yes/on/off` stay strings and can never silently switch it on |
| `scope.recursive` | bool | `true` walks own-org submodules derived from `.gitmodules` + `helix-deps.yaml`; third-party is never synced |
| `mode` | `dry-run` / `apply` | `apply` additionally requires `apply_decision` |
| `apply_decision` | relative path | must be an existing, non-empty, **git-tracked** file inside the repository — a string in a YAML file is not a recorded operator decision |
| `trackers` | `[]` or bare host names | `[]` derives per repository from declared upstreams and remotes |
| `visibility_policy` | `owning-repo` (the only value) | an item goes only to its owning repository's trackers |
| `interval_hours` | integer 1..24 | the verifier/apply cadence never exceeds 24 h |
| `mirrors` | `HOST/OWNER/REPO` → owning `HOST/OWNER/REPO` | declared mirrors of the owning repository |
| `inbound` | `{enabled: bool, assignees: [str]}` | §11.4.296 intake; engine-owned issues are never re-imported |
| `docs_chain` | `{context: issues-sync}` | the Docs Chain context to bind to |
| `token_vars` | host → list of variable NAMES | names only; defaults come from `config/forge/hosts.tsv` |

Anything else — an unknown key, a bad type, an absolute `apply_decision`, a `..` in it, a tracker entry that
is a URL — is `CONFIG-INVALID: …` and **exit 2**, before any network call.

## 4. Step 3 — read the plan before anything writes

With `enabled: true` and `mode: dry-run`, `plan` prints, per tracker leg, the counts of the operations it
*would* perform. It never writes.

```bash
bash scripts/issue_sync.sh plan \
  --owner-repo github.com/OWNER/REPO \
  --target github.com/OWNER/REPO \
  --json
```

Read the report for four things:

- `counts` — `create`, `update`, `close`, `reopen`, `noop`, and the three that mean "not done":
  `duplicate`, `orphan`, `anomaly`;
- `blocked` / `unconfirmed` items and their `reasons` (ids are never printed alongside reasons — counts only);
- a `routing` row, when items exist that this repository does not own
  (`not-owned-by-this-repo (never sent)` / `unroutable-prefix (blocked)`);
- the exit code: `0` ok, `1` drift/failure, `2` cannot determine. `2` is never a pass.

## 5. Step 4 — decide whether you may write at all

`apply` is gated by **three** independent things, and each gate has its own refusal message:

1. `--apply` on the command line, **and**
2. `mode: apply` in the config, **and**
3. an `apply_decision` that resolves to a real tracked file.

Failing any of them: `apply refused: …` and exit 2. Then a fourth, per host:

4. the host must be listed in `config/forge/issue_sync_proven.tsv`, and its evidence file must exist and carry
   a line starting `LIVE-CREATE-READBACK-RECORDED` that names the host. A host whose write verbs are not
   proven stays read-only; `apply` refuses to write to it.

At this revision the proven-write hosts are `git.m3w.org`, `codeberg.org`, `gitlab.com` and `gitflic.ru`
(label writes were exercised on `gitlab.com` only). **GitHub and GitVerse are `UNCONFIRMED`** — the recorded
evidence shows a GitHub token without `Issues: write` (403) and GitVerse `POST /issues` answering 403 with an
empty body — so neither is listed and neither will be written to.

## 6. Step 5 — apply in tiers

Once the four gates pass, apply in increasing blast radius, verifying after each tier:

```bash
# tier 1: open items only, to the owning repository's own trackers
bash scripts/issue_sync.sh apply --apply --only-open \
  --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO

# tier 2: everything, bounded by a limit while you watch
bash scripts/issue_sync.sh apply --apply --limit 25 \
  --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO

# tier 3: closed items, then mirrors, then the fleet (scope.recursive)
bash scripts/issue_sync.sh apply --apply \
  --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO
```

`--limit N` takes the first N routed items; `--only-open` skips items in a closed status. Both are filters on
the item set, applied before any leg is planned.

A run that cannot preserve a tracker edit stops instead of overwriting it:
`verdict REFUSED reason tracker-edits-not-preserved … next: run pull --write …` and exit 1 (§8.1).

## 7. Step 6 — verify, and read the three-valued answer

```bash
bash scripts/verify_issues_sync.sh --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO
```

| Exit | Meaning |
| --- | --- |
| `0` | every enabled leg matches the database (also: the mechanism is disabled — the default) |
| `1` | drift, with the item ids and trackers named |
| `2` | cannot determine: no token, host unreachable, capability unverified, visibility undetermined, a redaction hard stop, quota — **never a pass** |

Precedence is `1` over `2` over `0`. Two more rules worth knowing before you interpret an exit code:

- **Nothing routed is not "in sync".** If no item routes to this repository the verdict is
  `UNDETERMINED reason no-items-routed`, exit 2.
- **Items that are not yours are counted, never sent.** A `routing` row appears so silence cannot be mistaken
  for coverage.

## 8. Step 7 — classify and fix drift

### 8.1 Classify it (read-only)

```bash
bash scripts/issue_sync.sh reconcile --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO
```

`reconcile` classes each difference and writes nothing:

| Class | Meaning | Who wins |
| --- | --- | --- |
| `missing-in-tracker` | the item has no issue | next `apply` creates it |
| `db-ahead` | the database moved since the last sync | next `apply` updates the tracker — not a conflict |
| `tracker-edited` | the issue's title or body is not what the engine last wrote (`rendered_sha`), or the footer hash matches the database but the fields differ | **the database** — and the human's version is preserved first (§8.2) |
| `duplicate` | two issues for one item | you resolve it in the tracker |
| `orphan` | an engine-owned issue whose item is gone | you decide |
| `anomaly` | e.g. an unkeyed issue whose title starts `[ID]` | you decide |

An issue with **no recorded last write** is treated as `tracker-edited` (fail closed). Legacy rows synced
before `rendered_sha` existed therefore read as conflicts until their engine text is captured once — expect
one-time noise, and review it rather than assuming a regression.

### 8.2 Preserve the human's text, then apply

```bash
# 1. capture every conflicting tracker version as a reviewable proposal file
bash scripts/issue_sync.sh pull --write \
  --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO

# 2. read the proposals under docs/issues_sync/inbound/
#    (a proposal that had to withhold a secret shape or truncate is marked `lossy`)

# 3. apply. If a lossy proposal is outstanding, apply stays refused until you have read the
#    tracker text and pass the acknowledgement:
bash scripts/issue_sync.sh apply --apply --ack-lossy-capture \
  --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO

# 4. confirm
bash scripts/verify_issues_sync.sh --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO
```

The guard lives in the run path itself, on the very listing the apply uses, so **every** entry point inherits
it — including the post-merge hook, whose background apply now stops with a `REFUSED` row until `pull --write`
has run. `--ack-lossy-capture` is global to the run: it acks every lossy proposal at once, so read each one's
tracker text first.

### 8.3 The other direction — the documents

The mirror is only half of the drift surface. The tracker documents are regenerated from the same database:

```bash
# staleness only; writes nothing
bash scripts/testing/sync_issues_docs.sh --check

# regenerate: trackers -> summaries -> HTML/PDF siblings, in that order
bash scripts/testing/sync_issues_docs.sh
```

Measured `--check` on a fresh worktree of this repository at this revision:

```text
export_docs_formats: STALE -- docs/Issues.md (sibling older than the .md)
export_docs_formats: FAIL -- 6 of 8 class instance(s) missing or stale; run without --check to regenerate.
sync_issues_docs: stage 3: HTML/PDF siblings are MISSING or STALE versus their .md (run without --check to regenerate)
→ exit 1
```

Read that carefully: in a fresh checkout every file's mtime is the checkout time, so sibling ordering is
arbitrary and the exporter can legitimately report stale **without any content drift**. It is a
regeneration hint, not proof that the documents disagree with the database —
`UNCONFIRMED:` whether the mtimes in this particular checkout were written ancestor-first. The stages and
their exit codes (`0` ok, `1` stale, `2` usage, `3` stage 1, `4` stage 2, `5` missing input, `6` stage 3,
`7` formats unverified) are the authority.

## 9. Step 8 — capture inbound proposals

Reading new intake is default OFF (`inbound.enabled`); capturing conflicts is always on.

```bash
bash scripts/issue_sync.sh pull \
  --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO            # dry-run
bash scripts/issue_sync.sh pull --write \
  --owner-repo github.com/OWNER/REPO --target github.com/OWNER/REPO            # write proposal files
```

Proposal kinds: `new-issue` (no footer; with `inbound.assignees` set, only assigned issues), `comment` (a human
comment on an engine-owned issue), `adoption-candidate` (a human issue titled `[ITEM-ID]` of a known item),
`footer-stripped` (the `wi-sync` label without the footer) and `conflict`. Files are named
`<ITEM|NEW>--<kind>--<tracker>-<number>-<sha8>.md`; the text hash makes `pull` idempotent, a changed text
becomes a new file, and an existing file is never overwritten.

Nothing is adopted automatically. Adopting means opening or updating the item through the normal procedure
(`workable-items add` / `update`) and setting the proposal's Status to `ADOPTED` or `REJECTED`. Tracker text is
treated as **data**: normalised, length-capped, scanned for secret and personal-data shapes, and placed only
inside a fence longer than any backtick run it contains.

Comments and assignees are read only where the adapter reports them; elsewhere the leg is
`comments-unsupported` / `assignees-unsupported` and `pull` exits 2 on every run — permanent until that adapter
gains the read verb, never "no comments".

## 10. Step 9 — the whole chain in one command

`scripts/issues_sync_pipeline.sh` is the facade over the same engine plus the inbound and reconcile legs,
bound to the Docs Chain context `issues-sync`
(`templates/docs_chain/issues-sync.yaml`):

```bash
bash scripts/issues_sync_pipeline.sh run                 # read-only: docs_chain doctor + verify, then verify
bash scripts/issues_sync_pipeline.sh run --write         # docs_chain doctor + sync, pull --write, verify
bash scripts/issues_sync_pipeline.sh init-context --root . --write   # install the context (never overwrites)
```

Nodes: `workable_items_db` → `issues_md`, `fixed_md` → `outbound_report`, `inbound_report`, `verify_report`.
Each stage writes only its staged output file, so `docs_chain verify` stays side-effect free, and the outbound
stage is a PLAN — a stage **refuses** `--apply` / `--write` with exit 2. `docs_chain` is found through
`DOCS_CHAIN_BIN` or `PATH`; its absence is exit 2.

## 11. Step 10 — wire the hooks and the schedule

| Piece | Behaviour |
| --- | --- |
| `scripts/hooks/issue_sync_pre_commit.sh` | offline; refuses a commit when database changes are not reflected in the mirror map unless `ISSUE_SYNC_ACK=1` |
| `scripts/hooks/issue_sync_post_merge.sh` | when enabled and `mode: apply`, starts `apply` **detached under a lock** (needs `ISSUE_SYNC_TARGETS` and `ISSUE_SYNC_OWNER_REPO`) |
| schedule | a systemd `--user` timer or a cron entry running `scripts/verify_issues_sync.sh` at most every 24 hours (`interval_hours`) |

**Never in CI/CD** (§11.4.156): the verifier writes nothing and needs credentials that a CI runner has no
business holding. Cadence is bounded by `interval_hours` (1..24), and the declared `interval_hours` is the
contract the schedule must not exceed.

## 12. What it synchronises, and what it never does

**Synchronised, one way, database → tracker:**

- the issue **title** (`[<ID>] <title>`) and body from a fixed template: the item id, type, status, severity,
  a link to the owning repository and a repository-relative pointer to the workable-items database;
- the issue state — open, or closed when the item is in a closed status;
- the hidden footer carrying the item key (that footer is what makes the mirror adoptable, and what exempts it
  from the §11.4.296 inbound scope ruling — an issue without it is never touched).

**Never:**

- the database's `description`, `body_md` or `forensic_anchor` — the description on the issue is a fixed
  generated sentence, so no operator quote, reproduction evidence or test diary can leak or block an item;
- an item to a repository that does not own it (routing refuses, and the count is reported);
- an item of a third-party submodule (§11.4.28 / §11.4.300(C));
- a write to a host whose write verbs are not proven, or to a tracker whose visibility cannot be determined;
- a tracker edit inbound — the database wins, and the human's version survives as a proposal file;
- a re-import of an engine-owned issue (the footer identifies it);
- a token, ever: tokens are read by variable name and sent only to the origin named in `config/forge/hosts.tsv`,
  with redirects refused.

## 13. Troubleshooting

| Symptom | Cause and next step |
| --- | --- |
| `disabled (default OFF): nothing to do`, exit 0 | no config, or `enabled: false`. This is the shipped default, not a defect. |
| `CONFIG-INVALID: …`, exit 2 | the config failed validation; the message names the key. Common: `enabled: yes` (write `true`), an absolute `apply_decision`, `interval_hours: 48`. |
| `apply refused: needs --apply AND mode: apply with a recorded apply_decision`, exit 2 | one of the three gates is unmet; the message says which. |
| `apply refused: apply_decision … (file is not tracked by git)`, exit 2 | commit the decision file. An untracked decision is not a recorded decision. |
| `cannot determine: --target and --owner-repo are required`, exit 2 | pass both; `status` needs only `--owner-repo`. |
| `cannot determine: --db-repo is required when the DB has parent prefixes`, exit 2 | name the DB's owning repository explicitly; the engine refuses to route a parent's items to whichever `--owner-repo` happened to be passed. |
| `cannot determine: workable-items DB unreadable`, exit 2 | check `--db` and its permissions. `apply` opens the DB for writing. |
| `verdict REFUSED reason tracker-edits-not-preserved`, exit 1 | run `pull --write`, review, then apply again (§8.2). |
| `UNDETERMINED reason comments-unsupported`, exit 2 | that host's adapter has no comment read verb; the inbound leg cannot be confirmed there. |
| `verify` exits 2 with `no-items-routed` | nothing routes to this repository — check `--owner-repo`, `--db-repo` and the item prefixes. |
| A host is listed in `trackers` and still never written | it is not in `config/forge/issue_sync_proven.tsv`, or its evidence file lacks the `LIVE-CREATE-READBACK-RECORDED` line naming it. Add a row **only** together with the recorded evidence. |
