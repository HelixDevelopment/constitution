# Feature Research Engine Manual — `scripts/feature/`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:39:28Z |
| Status | active |
| Status summary | Reference for the §11.4.213 `FEATURE` directive engine: the schedule-never-execute flow, the consumer config schema, the CLI surface, exit codes, outputs and evidence. |
| Authority | The script governs. §11.4.213 (this mandate), §11.4.202 (the delegated item-creation engine), §11.4.197 (a started research effort never evaporates), §11.4.140 (the directive grammar), §11.4.93 / §11.4.95 (DB single source of truth), §11.4.28 / §11.4.177 (decoupling, inherited by reference), §11.4.35 (consumer-owned data), §11.4.6 (no guessing), §11.4.10 (credentials). Where this document and the script disagree, the script is right and this document is wrong. |
| Scope | Universal (§11.4.17). The engine carries **zero** project literals; every project-specific value is consumer config data. |
| Measured | 2026-12-04, read off `scripts/feature/schedule_feature_research.sh` and `scripts/feature/feature.example.yaml`. |
| Twins | `.html` / `.pdf` not produced: the formats-export switch ships `false` (§11.4.106(E)). |

## Table of contents

- [Purpose](#purpose)
- [The pieces](#the-pieces)
- [Usage](#usage)
- [Configuration](#configuration)
  - [`trackers\[\]` entries](#trackers-entries)
- [Exit codes](#exit-codes)
- [Outputs](#outputs)
- [Side-effects](#side-effects)
- [Decoupling](#decoupling)
- [Dependencies](#dependencies)
- [Companion documents](#companion-documents)


## Purpose

A `FEATURE` directive is not a request to build something now. It is a request to **schedule a deep,
enterprise-grade research and implementation-planning effort** and to make absolutely sure that
effort cannot evaporate.

The engine turns a plain-language feature description into exactly that:

```text
feature description
   │
   ├─(1) CREATE  a Type=Task workable item in the project's workable-items SQLite SSoT,
   │             by DELEGATING to report_item.sh — never a duplicate implementation —
   │             with the full research-and-planning work program embedded as its
   │             acceptance-defining description
   │
   ├─(2) SYNC + PUSH   delegated to report_item.sh exactly as §11.4.202 does it:
   │             derived documents regenerated FROM the DB, external trackers pushed,
   │             absent credentials or client ⇒ honest SKIP-with-reason, never a fake push
   │
   └─(3) QUEUE   one append-only row in docs/requests/feature_queue.md
```

The multi-day research itself is **not performed here**. It is performed later by the project's
standing autonomous loop (§11.4.87 / §11.4.94 / §11.4.97 / §11.4.103 / §11.4.126) when it claims
the item, and driven to a genuinely completed-and-wired or explicitly evidence-backed closed
terminal state under §11.4.197.

That division is the whole design: the engine guarantees the request is **tracked and durable**; the
loop guarantees the work is **done**. An engine that also tried to do the research would block the
caller for days; a queue that only wrote a line would forget it.

## The pieces

| Piece | Role |
| --- | --- |
| `scripts/feature/schedule_feature_research.sh` | The engine. |
| `scripts/feature/feature.example.yaml` | The consumer config template. Copy it; never edit the engine. |
| `scripts/reporting/report_item.sh` | The **delegated** item-creation + sync + tracker engine (§11.4.202). Not reimplemented. |
| `<project>/docs/requests/feature_queue.md` | The durable, append-only queue. Created if absent. |
| `<evidence_dir>/<id>_<ts>/` | `result.json` + `report_item_result.json`. |
| `<research_doc_root>/<slug>_<ts>/` | The destination tree recorded on the item; the loop populates it later. |

## Usage

```bash
schedule_feature_research.sh (--description <TEXT> | --description-file <PATH> | stdin) \
    [--title <T>] [--severity <S>] [--reported-by <WHO>] \
    [--config <PATH>] [--db <PATH>] \
    [--no-sync] [--no-tracker] [--dry-run] [--json]
```

| Flag | Effect |
| --- | --- |
| `--description TEXT` | the feature description |
| `--description-file PATH` | read it from a file instead (safer for long or quote-heavy text) |
| *(stdin)* | with neither flag, the description is read from stdin; supplying none at all is exit 64 |
| `--title T` | the item title; derived from the description otherwise |
| `--severity S` | overrides `default_severity` from the config |
| `--reported-by WHO` | overrides `default_reported_by` |
| `--config PATH` | the consumer config; overrides `$HELIX_FEATURE_CONFIG` and the searched defaults |
| `--db PATH` | override the database path from the config |
| `--no-sync` | skip the doc-sync step (delegated) |
| `--no-tracker` | skip the external-tracker pushes (delegated) |
| `--dry-run` | compute and report, create nothing |
| `--json` | emit a JSON object instead of the human summary |

## Configuration

Resolution order, first hit wins:

1. `--config PATH`
2. `$HELIX_FEATURE_CONFIG`
3. `<project-root>/.helix/feature.yaml`
4. `<project-root>/config/feature/feature.yaml`

There is no implicit fifth source. An absent config is exit 2 with a message, never a guess
(§11.4.6).

The file is a **schema-compatible superset** of `reporting.example.yaml` (§11.4.202). Keys
`db`, `id_prefix`, `default_severity`, `default_reported_by`, `sync_command`, `evidence_dir`,
`workable_items_bin` and `trackers` are read by the **delegated** `report_item.sh` when the same file
is passed through `--config`. Only `research_doc_root` is read by this engine itself.

| Key | Meaning | Default if omitted |
| --- | --- | --- |
| `schema_version` | config schema version | `1` |
| `db` | workable-items SQLite path, relative to the project root or absolute. **Must already exist.** | — (required by the delegate) |
| `id_prefix` | ticket-id prefix (§11.4.54); ids are `<PREFIX>-NNN`, monotonic, never reused | the workable-items binary's own default |
| `default_severity` | severity when `--severity` is absent | — |
| `default_reported_by` | `created_by` attribution (§11.4.104) when `--reported-by` is absent | — |
| `research_doc_root` | root for each request's own research tree `<root>/<slug-of-title>_<UTC-timestamp>/`; the destination is recorded in the created item's description | `docs/research` |
| `sync_command` | the FULL doc-sync command, run from the project root after the item lands in the DB. `{db}` is substituted. **Empty means skip**, and the engine reports an honest SKIP-with-reason rather than inventing a command | `""` |
| `evidence_dir` | where captured evidence is written | `qa-results/feature` |
| `workable_items_bin` | explicit workable-items binary; else `$WORKABLE_ITEMS_BIN`, then the committed binary, then a fresh `go build` | — |
| `trackers[]` | external tracker pushes (§11.4.148 D5), pushed **after** the DB and docs are in sync, by the delegate | `[]` |

### `trackers[]` entries

| Field | Meaning |
| --- | --- |
| `name` | label used in the verdict and the evidence filename |
| `command` | push command run from the project root; `{db}` and `{id}` substituted. **Empty command ⇒ honest SKIP (`tracker_client_absent`)** — the correct state for a tracker whose client is not built yet |
| `required_env` | env vars that must be **non-empty** for the push to run. The engine tests presence only — it never reads, prints or logs a value (§11.4.10). Any missing var ⇒ honest SKIP `credentials_absent: unset env: NAME …` |
| `env_passthrough` | extra env injected into the command; values may use `{db}` / `{id}` |

A tracker is never faked. "No client", "no credentials" and "push failed" are three different
recorded outcomes, and none of them is a PASS.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | OK — item created and queued; sync and trackers reported honestly |
| `2` | config not found or invalid (this engine's **or** the delegated engine's) |
| `3` | the §11.4.202 `report_item.sh` engine is not resolvable |
| `4` | item creation failed (the delegate's rc=4) |
| `5` | sync command failed (the delegate's rc=5) — **the item IS created** |
| `64` | usage error |

`5` is the one worth reading twice: the workable item exists even though the sync failed. Re-running
the whole command would create a second item for the same request. Fix the sync, or run the sync
command directly; do not re-run the scheduler blindly.

## Outputs

- **stdout** — a human summary, or a JSON object with `--json` (`item_id`, `feature_queue`, and the
  delegated result fields).
- **`docs/requests/feature_queue.md`** — one append-only row. The file is created if absent, with its own
  header and a five-column table: `Item ID | Title | Destination | Scheduled (UTC) | Status`, where
  `Status` is the literal `Queued`. A literal `|` in the title is escaped so the row cannot shift
  columns. This mirrors the durable queue pattern of the `BACKGROUND` action, so a scheduled request
  cannot be silently dropped.
- **`<evidence_dir>/<id>_<ts>/result.json`** and **`report_item_result.json`** — the captured
  record of what this run did.

## Side-effects

Delegates to `report_item.sh`, which creates one workable item, may regenerate derived documents,
and may push to external trackers. Appends one row to the project's queue file. **Never commits,
never pushes git.**

## Decoupling

The engine carries no project literal. The DB path, id prefix, research root, sync command, tracker
commands and their env vars all come from the consumer config — data, never an edit to this script
(§11.4.28 / §11.4.177). It is inherited **by reference** from the constitution submodule; a copy is a
fork and will drift.

## Dependencies

`bash`, `python3`, PyYAML (config read and JSON parse of the delegate's result), and the sibling
`scripts/reporting/report_item.sh` engine.

## Companion documents

Task-oriented walkthrough: [`../guides/feature_research_engine_guide.md`](../guides/feature_research_engine_guide.md).
Real questions: [`../faq/feature_research_engine_faq.md`](../faq/feature_research_engine_faq.md).
The delegated engine: [`reporting_directives_manual.md`](reporting_directives_manual.md).
Config template: [`../../scripts/feature/feature.example.yaml`](../../scripts/feature/feature.example.yaml).
