# Reporting Directives Manual — `scripts/reporting/` (`ISSUE`/`BUG`/`TASK` intake, config schema, exit codes)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:06Z |
| Status | active. Reference manual for the §11.4.202 reporting-directive engine. |

## Table of contents

- [1. What the engine guarantees](#1-what-the-engine-guarantees)
- [2. Pieces](#2-pieces)
- [3. Invocation](#3-invocation)
  - [3.1 `--kind` and Type mapping](#31---kind-and-type-mapping)
  - [3.2 Report text precedence](#32-report-text-precedence)
  - [3.3 Structured sections](#33-structured-sections)
  - [3.4 Behaviour-changing flags](#34-behaviour-changing-flags)
- [4. Configuration (consumer-owned DATA)](#4-configuration-consumer-owned-data)
- [5. Binary resolution](#5-binary-resolution)
- [6. Outputs](#6-outputs)
- [7. Exit codes](#7-exit-codes)
- [8. Verdict vocabulary](#8-verdict-vocabulary)
- [9. The directive grammar this engine is driven by (§11.4.140)](#9-the-directive-grammar-this-engine-is-driven-by-114140)
- [10. What this manual does not cover](#10-what-this-manual-does-not-cover)
- [11. Related documents](#11-related-documents)

Task-shaped: [the reporting guide](../guides/reporting_directives_guide.md). Recurring questions:
[the reporting FAQ](../faq/reporting_directives_faq.md).

Authority: §11.4.202 (reporting directives), §11.4.140 (directive grammar), §11.4.93 / §11.4.95
(DB single source of truth), §11.4.15 / §11.4.16 / §11.4.54 (status / type / id), §11.4.148 /
§11.4.171 (comprehensive description), §11.4.106 / §11.4.12 / §11.4.53 / §11.4.65 (doc sync),
§11.4.10 (credentials), §11.4.28 / §11.4.177 (decoupling).

---

## 1. What the engine guarantees

A report becomes a **real, fully-populated, fully-synced workable item** — or the run fails loudly.
Never a prose acknowledgement.

```
report text
  ├─(1) CREATE → the workable-items SQLite SSoT (§11.4.93/.95)
  │              Type (§11.4.16) + Status=Queued (§11.4.15) + a stable id (§11.4.54)
  │              + a comprehensive structured description (§11.4.148 D2/.171)
  ├─(2) SYNC   → every derived document regenerated FROM the DB
  │              (Issues/Fixed/summaries + their HTML/PDF/DOCX siblings)
  └─(3) PUSH   → every configured external tracker (§11.4.148 D5)
                 absent credentials/client ⇒ honest SKIP, NEVER a faked push
```

The three steps are separately observable in the output and in the evidence directory, which is what
makes "fully synced" checkable instead of asserted.

## 2. Pieces

| Path | Role |
| --- | --- |
| `report_item.sh` | The engine (bash). Parses flags, reads the consumer config, renders the description, calls the DB binary, runs the sync command, pushes trackers, writes evidence. |
| `reporting.example.yaml` | The consumer config template. Copied into a project as `.helix/reporting.yaml` — never edited in place. |
| `scripts/gates/cm_reporting_directives.sh` | The pre-build gate `CM-REPORTING-DIRECTIVES` plus its paired §1.1 mutation test. |
| `tests/reporting/test_report_item_e2e.sh` | The end-to-end suite: a real SQLite DB, real binaries, no mocks. |
| `constitution/actions/registry.yaml` | The `ISSUE` / `BUG` / `TASK` rows and the directive grammar (§11.4.140). |
| `constitution/scripts/action_prefix_lib.sh` | The §11.4.140 parser that expands those rows, including the single-colon `NAME:` form. |

The engine itself carries **zero project literals**. Everything project-specific is consumer data,
and the gate fails if a literal is introduced.

## 3. Invocation

```
report_item.sh --kind <bug|task|issue> [--type <Bug|Feature|Task>]
               [--title <T>] (--report <TEXT> | --report-file <P> | stdin)
               [--severity <S>] [--scope <S>] [--repro <R>] [--acceptance <A>]
               [--reported-by <who>] [--config <P>] [--db <P>]
               [--no-sync] [--no-tracker] [--autonomous] [--dry-run] [--json]
```

`-h` / `--help` prints the script's own contract block and exits 0.

### 3.1 `--kind` and Type mapping

| `--kind` | Resulting Type | Notes |
| --- | --- | --- |
| `bug` | `Bug` | |
| `task` | `Task` | |
| `issue` | from `--type` | `--type` must be one of `Bug`, `Feature`, `Task` (the §11.4.16 closed set) |

`--kind issue` **without** `--type` is refused (exit 64) unless `--autonomous` is given. With
`--autonomous` the §11.4.16 lowest-stakes default `Task` is applied **and recorded verbatim in the
item's description as a defaulted classification** — never a silent assertion.

There is no `--type` value outside `{Bug, Feature, Task}`. `ISSUE` is a reporting channel, never a
fourth type; inventing one is itself a §11.4.16 violation.

### 3.2 Report text precedence

`--report <TEXT>` → `--report-file <PATH>` → stdin, in that order. `--title` is optional; when
omitted the title is derived from the report's first sentence.

### 3.3 Structured sections

`--scope`, `--repro`, `--acceptance` fill the §11.4.148 D2 description template. A section the report
does not state is written as an explicit `UNKNOWN:` gap. The engine never invents a scope, a
reproduction or an acceptance criterion.

### 3.4 Behaviour-changing flags

| Flag | Effect |
| --- | --- |
| `--dry-run` | Build and print everything; write nothing (no DB row, no sync, no tracker). |
| `--json` | Machine-readable result object on stdout instead of the human summary. |
| `--no-sync` | Skip step 2. The item still exists in the DB. |
| `--no-tracker` | Skip step 3. |
| `--autonomous` | Permit the defaulted `Task` classification for `--kind issue` (see 3.1). |
| `--config <P>` / `--db <P>` | Override config discovery / the configured DB path. |

## 4. Configuration (consumer-owned DATA)

Search order, first readable wins:

1. `$HELIX_REPORTING_CONFIG`
2. `<project-root>/.helix/reporting.yaml`
3. `<project-root>/config/reporting/reporting.yaml`

Absent config is **exit 2** with the template path in the message — the engine never guesses a DB
path.

| Key | Required | Meaning |
| --- | --- | --- |
| `schema_version` | yes | `1` |
| `db` | yes | Workable-items SQLite path, relative to the project root or absolute. **Must already exist.** |
| `id_prefix` | no | Ticket-id prefix (§11.4.54). Omit to accept the binary's own default. |
| `default_severity` | no | Used when `--severity` is absent. |
| `default_reported_by` | no | Used when `--reported-by` is absent. |
| `sync_command` | no | The full doc-sync command, run from the project root; `{db}` is substituted. Empty ⇒ honest SKIP. |
| `evidence_dir` | no | Where captured evidence is written. |
| `workable_items_bin` | no | Explicit binary path (else `$WORKABLE_ITEMS_BIN`, the committed binary, then `go build`). |
| `trackers[]` | no | Each: `name`, `command` (with `{db}` / `{id}` substitution), `required_env[]`, `env_passthrough` (values may use `{db}` / `{id}`). |

Tracker semantics that matter: `required_env` is a **presence** test only — the engine never reads,
prints or logs a credential value (§11.4.10). Any missing variable ⇒ honest SKIP naming the
**variables** that are unset. An empty `command` ⇒ honest SKIP `tracker_client_absent` (the correct
state for a tracker whose client is not built yet).

## 5. Binary resolution

`$WORKABLE_ITEMS_BIN` → the config's `workable_items_bin` → the committed constitution binary → a
fresh `go build`. If none of those work: exit 3.

## 6. Outputs

| Path | Content |
| --- | --- |
| stdout | human summary, or one JSON object with `--json` |
| `<evidence_dir>/<id>_<ts>/result.json` | machine-readable outcome of all three steps |
| `<evidence_dir>/<id>_<ts>/create.log` | the DB binary's own output |
| `<evidence_dir>/<id>_<ts>/sync.log` | the sync command's output |
| `<evidence_dir>/<id>_<ts>/tracker_<name>.log` | per-tracker output |

These are the §11.4.5 / §11.4.69 artifacts. A run whose evidence directory is empty is a run whose
result you cannot cite.

## 7. Exit codes

| Code | Meaning | Item created? |
| --- | --- | --- |
| 0 | OK — created; sync and trackers reported honestly (SKIPs included) | yes |
| 2 | config not found or invalid | no |
| 3 | workable-items binary not resolvable | no |
| 4 | item creation failed | no |
| 5 | the sync command failed | **yes** — the DB is the SSoT; re-run the sync |
| 64 | usage error (including `--kind issue` without `--type` and without `--autonomous`) | no |

Exit 5 is the interesting one: creation succeeded and the documents are stale. Fix the sync and
re-run it; do not re-run the whole engine, which would create a second item.

## 8. Verdict vocabulary

Each step reports one of: `PASS`, `FAIL`, `SKIP` (with a reason), `SKIPPED` (with a reason). A tracker
`PASS` is recorded **only** after a real push command exited 0. The honest SKIP reasons are:

| Reason | Meaning |
| --- | --- |
| `credentials_absent: unset env: NAME …` | variable **names** only, never values |
| `tracker_client_absent` | the tracker's command is configured empty (client not built) |

A missing tracker never blocks the item from landing in the DB and the docs: the report is never lost
because a mirror is unreachable.

## 9. The directive grammar this engine is driven by (§11.4.140)

The three registered actions are `ISSUE`, `BUG`, `TASK`. Six forms expand:

```
BUG :: <text>                              BUG ---> <text>
DEFAULT::BUG :: <text>                     BUG: <text>
/DEFAULT::BUG <text>                       /BUG <text>          (per the registered row + conflict list)
```

The single-colon `NAME:` form is **registered-action-only by construction**: an unregistered
single-colon token is an ordinary prompt (a NO-OP), never an ASK — because ordinary prose (`TODO:`,
`WARNING:`) shares that shape. Real host-command collisions (for example a built-in `/bug`) are
handled by the existing `slash_bare` / `slash_conflicts` mechanism: a colliding bare `/NAME` is not
honoured, while `/DEFAULT::NAME` is always unambiguous, and the `NAME:` / `NAME ::` / `NAME --->`
forms are never affected.

## 10. What this manual does not cover

- The directive **parser** itself — see `scripts/action_prefix_lib.sh` and its own companion guide.
- The DB schema and the document generators — see `scripts/workable-items/` and the workable-items
  trio.
- The GitHub Issues **source** direction (importing issues into items) — that is §11.4.296, a
  different engine.
- The **mirror** direction (publishing items to upstream Issues) — §11.4.300, `scripts/issue_sync/`.

## 11. Related documents

| Document | Why |
| --- | --- |
| [Reporting Guide](../guides/reporting_directives_guide.md) | file a report end to end and verify all three steps |
| [Reporting FAQ](../faq/reporting_directives_faq.md) | no config, refused `--kind issue`, SKIP vs FAIL, stale docs |
| [`docs/scripts/report_item.md`](../scripts/report_item.md) | the per-script companion guide (§11.4.18) with the internal step-by-step |
| `scripts/workable-items/` trio | the DB binary and its generators |
| `Constitution.md` §11.4.202 | the mandate |
