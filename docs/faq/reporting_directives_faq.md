# Reporting Directives FAQ — no config, a refused `--kind issue`, why a tracker SKIPs, and why exit 0 is not "everything mirrored"

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:06Z |
| Status | active. Answers derived from the actual code paths in `scripts/reporting/report_item.sh` |

## Table of contents

- [Setting it up](#setting-it-up)
  - [`report_item: config not found` and exit 2. Where does it look?](#report_item-config-not-found-and-exit-2-where-does-it-look)
  - ["binary not resolvable", exit 3. I did not change anything.](#binary-not-resolvable-exit-3-i-did-not-change-anything)
  - [The `db:` path exists as a directory, or the file is empty. Is that OK?](#the-db-path-exists-as-a-directory-or-the-file-is-empty-is-that-ok)
- [Creating items](#creating-items)
  - [`--kind issue` was refused with exit 64 even though I named a type in the text.](#--kind-issue-was-refused-with-exit-64-even-though-i-named-a-type-in-the-text)
  - [I re-ran the engine after a failure and now there are two items for one report.](#i-re-ran-the-engine-after-a-failure-and-now-there-are-two-items-for-one-report)
  - [Some sections of the description say `UNKNOWN:`. Did the engine lose my text?](#some-sections-of-the-description-say-unknown-did-the-engine-lose-my-text)
  - [Can I pass a fourth type, like `Improvement`?](#can-i-pass-a-fourth-type-like-improvement)
- [Trackers and mirrors](#trackers-and-mirrors)
  - [A tracker reports `SKIP credentials_absent: unset env: X`. Is that a failure?](#a-tracker-reports-skip-credentials_absent-unset-env-x-is-that-a-failure)
  - [A tracker reports `SKIP tracker_client_absent`. What should be true here?](#a-tracker-reports-skip-tracker_client_absent-what-should-be-true-here)
  - [Exit was 0 but every tracker SKIPped. Can I report "synced to all trackers"?](#exit-was-0-but-every-tracker-skipped-can-i-report-synced-to-all-trackers)
  - [A tracker FAILs. Where do I look?](#a-tracker-fails-where-do-i-look)
  - [What are `{db}` and `{id}` in a tracker command or `env_passthrough`?](#what-are-db-and-id-in-a-tracker-command-or-env_passthrough)
- [Sync and documents](#sync-and-documents)
  - [Exit 5 — "sync command failed". The item exists; are the documents wrong?](#exit-5-sync-command-failed-the-item-exists-are-the-documents-wrong)
  - [My `sync_command` is empty and the documents never update.](#my-sync_command-is-empty-and-the-documents-never-update)
  - [The `sync_command` needs to regenerate HTML/PDF/DOCX too. Is that the engine's job?](#the-sync_command-needs-to-regenerate-htmlpdfdocx-too-is-that-the-engines-job)
- [Directives and grammar](#directives-and-grammar)
  - [I typed `TODO: something` and it was not turned into an item. Why not?](#i-typed-todo-something-and-it-was-not-turned-into-an-item-why-not)
  - [`/bug …` did nothing, but `/DEFAULT::BUG …` worked.](#bug-did-nothing-but-defaultbug-worked)
  - [Does the directive exist for every agent platform?](#does-the-directive-exist-for-every-agent-platform)
- [Governance](#governance)
  - [Why is a prose acknowledgement of my report considered a violation?](#why-is-a-prose-acknowledgement-of-my-report-considered-a-violation)
  - [Can I edit the engine to hardcode my project's DB path?](#can-i-edit-the-engine-to-hardcode-my-projects-db-path)
  - [Does this engine also import GitHub issues, or publish items to upstream Issues?](#does-this-engine-also-import-github-issues-or-publish-items-to-upstream-issues)

and its shipped config template. Full contract: [the manual](../manuals/reporting_directives_manual.md).
Task walkthrough: [the guide](../guides/reporting_directives_guide.md).

---

## Setting it up

### `report_item: config not found` and exit 2. Where does it look?

Three places, first readable wins: `$HELIX_REPORTING_CONFIG`, `<project-root>/.helix/reporting.yaml`,
`<project-root>/config/reporting/reporting.yaml`. Exit 2 names the template path. The engine
deliberately has **no** built-in default DB path — guessing where a project keeps its tracker is
exactly the §11.4.6 failure it refuses.

Fix:

```bash
mkdir -p .helix
cp submodules/constitution/scripts/reporting/reporting.example.yaml .helix/reporting.yaml
$EDITOR .helix/reporting.yaml      # db, sync_command, trackers
```

### "binary not resolvable", exit 3. I did not change anything.

Resolution is `$WORKABLE_ITEMS_BIN` → the config's `workable_items_bin` → the committed constitution
binary → a fresh `go build`. Exit 3 means all four failed: usually a submodule that is not
initialised (so the committed binary is absent), and no Go toolchain to build one. Check
`ls submodules/constitution/scripts/workable-items/` and `command -v go`. Do not work around it by
writing rows into SQLite by hand — the derived documents are regenerated **from** the DB, so a
hand-written row desynchronises everything downstream.

### The `db:` path exists as a directory, or the file is empty. Is that OK?

No. The engine requires the DB to already exist and be usable; it creates an **item**, never a
schema. An empty file is not a schema. Point `db:` at the file your project's workable-items
initialisation produced.

## Creating items

### `--kind issue` was refused with exit 64 even though I named a type in the text.

The type must be passed as `--type Bug|Feature|Task`. Free text is not parsed for a classification —
that would be a guess. If you genuinely cannot classify (running unattended), pass `--autonomous`:
the engine then applies the §11.4.16 lowest-stakes default `Task` and records that the
classification was defaulted, in the item's own description, so a reader can reclassify later.

### I re-ran the engine after a failure and now there are two items for one report.

Re-running after **exit 5** (sync failed) is the usual cause: creation had already succeeded. The DB
is the single source of truth, so the correct recovery after exit 5 is to re-run **only the sync
command**, not the engine. If you already have a duplicate, close one as a duplicate-of the other
(§11.4.90 `duplicate-of`) rather than deleting it — the id is never reused (§11.4.54) and a silently
deleted id is indistinguishable from one that evaporated.

### Some sections of the description say `UNKNOWN:`. Did the engine lose my text?

No — that is the honest gap marker (§11.4.148 D2 / §11.4.171). A section you did not supply
(`--scope`, `--repro`, `--acceptance`) is written as an explicit `UNKNOWN:` rather than invented.
Pass the flag, or leave the gap visible so the next reader knows what is missing. An invented
acceptance criterion is a bluff that survives into the fix.

### Can I pass a fourth type, like `Improvement`?

No. The type set is closed: `Bug`, `Feature`, `Task` (§11.4.16). `ISSUE` is a reporting **channel**,
not a fourth type — the anchor says so explicitly. An item whose type is outside the closed set
breaks the type-aware closure vocabulary (§11.4.33) and the summary generators.

## Trackers and mirrors

### A tracker reports `SKIP credentials_absent: unset env: X`. Is that a failure?

No, it is an honest SKIP (§11.4.3) — and it is the *correct* outcome when a credential is absent.
Note what it prints: the **variables** that are unset, never a value. The engine tests presence only
(§11.4.10). The item still exists in the DB and in the documents; a missing mirror never blocks the
report from landing.

### A tracker reports `SKIP tracker_client_absent`. What should be true here?

That the tracker's `command` is configured **empty** — the deliberate state for a mirror whose client
is not built yet (PENDING-OPERATOR-INPUT). It is not a bug in the engine and not a licence to
configure a fake command: a tracker `PASS` is recorded only after a real push command exited 0, and
fabricating that is a §11.4.202 bluff at the integration layer.

### Exit was 0 but every tracker SKIPped. Can I report "synced to all trackers"?

No. Exit 0 means "created, and every later step reported honestly" — three SKIPs is an honest run
that mirrored nothing. Read the per-step verdicts in `result.json`; a green exit with only SKIPs is
the exact shape of a truthful-but-empty result, and calling it "synced" would be the failure.

### A tracker FAILs. Where do I look?

`<evidence_dir>/<id>_<ts>/tracker_<name>.log`. A `FAIL` carries the command's exit code and is
reported, never hidden. The item still exists — the report is never lost because a mirror refused
it. Fix the mirror, re-run the tracker leg if you have one, or record the SKIP-shaped reality
honestly instead of editing the verdict.

### What are `{db}` and `{id}` in a tracker command or `env_passthrough`?

Placeholders substituted at run time with the resolved DB path and the newly assigned item id. A
command that needs neither can ignore them. A command that reads the wrong database because you
hardcoded a path instead of using `{db}` is a configuration defect that shows up as a confusing
`FAIL`, not as a substitution error.

## Sync and documents

### Exit 5 — "sync command failed". The item exists; are the documents wrong?

Yes, they are stale, and the DB is right. Exit 5 means exactly that. Do not re-run the engine (a
second item), re-run the configured sync command. It is run from the **project root** with `{db}`
substituted, so you can reproduce it by hand with the substitution applied.

### My `sync_command` is empty and the documents never update.

That is a configured SKIP: the engine reports an honest `SKIPPED` with a reason rather than inventing
a command it does not have. Until you set `sync_command` to your project's real doc-sync wrapper, the
derived documents are stale by configuration. This is the single most common "the engine is broken"
report that turns out to be an empty config value.

### The `sync_command` needs to regenerate HTML/PDF/DOCX too. Is that the engine's job?

No. The engine runs **your** command; regeneration of the derived documents and their export
siblings is the command's job (§11.4.12 / §11.4.53 / §11.4.65 / §11.4.106). A `sync_command` that
only rewrites `Issues.md` leaves the siblings stale, and the composite documentation gate will say so.

## Directives and grammar

### I typed `TODO: something` and it was not turned into an item. Why not?

Because `TODO` is not a registered action. The single-colon form is **registered-action-only by
construction** — only `ISSUE` / `BUG` / `TASK` (and any other registered row) expand. That is
deliberate: ordinary English prose shares the `NAME:` shape, and routing every such sentence to the
clarify path would question `WARNING:`, `NOTE:` and every normal colon in a prompt.

### `/bug …` did nothing, but `/DEFAULT::BUG …` worked.

A bare `/NAME` that collides with a host built-in is not honoured — the platform answers first. The
registered-row mechanism handles this with `slash_bare: auto` plus `slash_conflicts`, so the
namespaced form `(/DEFAULT::BUG)` is the unambiguous one. Note the non-slash forms — `BUG:`,
`BUG ::`, `BUG --->` — are never affected by any host command.

### Does the directive exist for every agent platform?

The grammar is the engine's; whether a given platform delivers the prompt to the parser at all is a
platform property. On a platform that does not expand directives, call `report_item.sh` directly —
same engine, same guarantees, no grammar involved.

## Governance

### Why is a prose acknowledgement of my report considered a violation?

Because §11.4.202 treats it as the entry point of §11.4.197: the requirement was accepted and then
silently evaporated. The test is mechanical — did a tracked item with a Type, a Status and an id
land? If not, nothing was recorded, regardless of how helpful the reply was.

### Can I edit the engine to hardcode my project's DB path?

No. The engine carries zero project literals by construction and the `CM-REPORTING-DIRECTIVES` gate
fails on one; the whole point is that it is inherited by reference (§11.4.28 / §11.4.177). Put your
values in `.helix/reporting.yaml`. If a value you need has no config key, that is a tracked
improvement to the config schema, not a local edit.

### Does this engine also import GitHub issues, or publish items to upstream Issues?

No. Three different directions, three different engines, and confusing them produces duplicate
items:

| Direction | Engine | Anchor |
| --- | --- | --- |
| a report → a tracked item | **this engine** (`scripts/reporting/`) | §11.4.202 |
| GitHub Issues → tracked items | `scripts/issue_sync/` import direction | §11.4.296 |
| tracked items → upstream Issues | `scripts/issue_sync/` mirror direction | §11.4.300 |
