# Decisions Wizard Manual — `scripts/decisions/` (decision-key catalogue, layers, files, locks, exit codes)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:06Z |
| Status | active. Reference manual for `scripts/decisions/constitution_decisions.sh` and its engine |

## Table of contents

- [1. Purpose](#1-purpose)
- [2. Pieces](#2-pieces)
- [3. Invocation](#3-invocation)
- [4. The decision catalogue](#4-the-decision-catalogue)
- [5. Layers and inheritance](#5-layers-and-inheritance)
- [6. Files written](#6-files-written)
- [7. Safety properties](#7-safety-properties)
- [8. `--accept-env`](#8---accept-env)
- [9. Exit codes](#9-exit-codes)
- [10. Environment variables](#10-environment-variables)
- [11. Related documents](#11-related-documents)

`decisions_engine.py`. Task-shaped: [the decisions wizard guide](../guides/decisions_wizard_guide.md).
Recurring questions: [the decisions wizard FAQ](../faq/decisions_wizard_faq.md).

Authority: §11.4.279–§11.4.286 (decision layer), §11.4.277 (STRICT validation), §11.4.282 (endpoint
preference), §11.4.285 (calibration and shadow mode), §11.4.35 (inheritance and consumer data),
§11.4.10 (credentials), §11.4.18 (script documentation).

---

## 1. Purpose

The wizard records **decision-model choices** as local project overrides that inherit from the
constitution. A rule the constitution **locks** can only be kept or tightened; an override that would
weaken it is refused. The output is a small machine-readable file plus a marker-delimited block
mirrored into the project's own agent instruction documents, so a human reading `CLAUDE.md` sees the
same values the engines read.

It is a **configuration** tool. It makes no network call, calls no LLM, never edits `settings.json`
and never runs `scripts/jev/bootstrap.sh` — it prints the bootstrap command instead.

## 2. Pieces

| Path | Role |
| --- | --- |
| `constitution_decisions.sh` | Entry point. Checks `python3` and PyYAML (exit 3 if either is missing), then `exec`s the engine with its own arguments. `--help` prints the header contract without needing python. |
| `decisions_engine.py` | The engine (v1.4.0): catalogue, layering, validation, atomic writes, backups, locking, exports. |
| `registry_rows_proposal.yaml` | A **proposal** for agent-facing registry rows (e.g. a `/jev_decisions` command). |
| `docs/design/decisions_wizard_plan.md` | The plan and design rationale. |

Honest boundary: the registry rows are a proposal. It is **UNCONFIRMED** that any agent command
exists; until a row is registered, the wizard is a shell command only.

## 3. Invocation

```
constitution_decisions.sh [--project-root DIR] [--scope project|user]
    [--show [--json]] [--check] [--plan [--probe]] [--export FILE|-]
    [--set KEY=VALUE]... [--unset KEY]... [--reset] [--answers FILE] [--import FILE]
    [--doc FILE]... [--dry-run] [--non-interactive] [--accept-external-edits]
    [--accept-env] [--force-export] [--inherits PATH] [--version]
```

With **no action flag on a TTY**, it asks every decision interactively, reading answers from
`/dev/tty`. Without a TTY and without `--non-interactive` it exits 2.

## 4. The decision catalogue

Twenty keys plus two dynamic families. Type, default, bounds and the anchor that governs each:

| Key | Type | Default | Bounds / choices | Anchor |
| --- | --- | --- | --- | --- |
| `layer.mode` | enum | `shadow` | `off` \| `shadow` \| `enforce` | §11.4.285 |
| `exclusions.never_enforce` | list | `[]` | — | §11.4.285 |
| `calibration.floor` | float | `0.90` | 0.90–1.0 (may only **rise**) | §11.4.285 |
| `calibration.min_sample` | int | `30` | 30–100 000 | §11.4.285 |
| `calibration.cadence_days` | int | `7` | 1–7 (weekly or more often) | §11.4.285 |
| `endpoints.preference` | ordered list | `local, lan, hosted` | — | §11.4.282 |
| `hosted.allowed` | bool | `true` | — | §11.4.279 |
| `hosted.enforce` | bool | `false` | **locked** | §11.4.279(E) |
| `keys.discovery_consent` | bool | `true` | **locked** | §11.4.279(E) |
| `keys.var_names` | list | from the provider pin | **locked** | §11.4.279(E)(1) |
| `llmctl.clone_consent` | bool | `false` | — | §11.4.281 |
| `llmctl.install_consent` | bool | `false` | — | §11.4.281 |
| `llmctl.validate_strict` | bool | `true` | **locked** | §11.4.277 |
| `llmctl.profiles` | list | `[]` | — | §11.4.282 |
| `llmctl.download_profile` | string | `""` | — | §11.4.281 |
| `agents.settings_json_consent` | bool | `false` | — | §11.4.280 |
| `proof.token_reduction_arm` | enum | `on` | `on` \| `off`; **locked** on | §11.4.283 |
| `proof.max_after_before_ratio` | float | `1.0` | 0.01–1.0 | §11.4.283 |
| `budget.max_usd_per_day` | float? | unset | 0–10 000 | §11.4.35 data |
| `budget.max_hosted_calls_per_hour` | int? | unset | 0–1 000 000 | §11.4.35 data |

Two **dynamic** families, whose keys are built from a name:

- `question_types.<type>.mode` — `<type>` matches `[a-z][a-z0-9_]{0,39}`; values `off` \| `shadow` \|
  `enforce` (§11.4.279(E)(3)). A question type whose name contains an excluded stem (review, merge,
  finding, QA, readiness, evidence, verifier — `EXCLUDED_STEMS` in the engine) is **locked to `off`**:
  those are never served by the decision layer.
- `agents.<agent>.wiring` — `<agent>` must be one of `claude`, `kimi`, `pi`, `opencode`; values `ask`
  \| `consent` \| `declined` (§11.4.280). Any other agent name is **refused**.

Anything else is `unknown decision key` and refuses with exit 4.

## 5. Layers and inheritance

| Layer | File |
| --- | --- |
| project (default) | `<project>/.constitution/decisions.yml` |
| user (`--scope user`) | `$CONSTITUTION_DECISIONS_USER_FILE`, else under `$XDG_CONFIG_HOME` |

An override only needs to state what differs from the constitution; everything else inherits. Both
layers are read when resolving effective values, and a key's provenance is printed by `--show`
(for example `[constitution]` versus `[project]`).

**Cross-layer contradictions** (user layer disagreeing with the project layer) are **reported** by
every read and recovery path and never refuse it. Only a write that would create a **new**
contradiction is refused. That asymmetry is deliberate: refusing to *read* a disagreeing state would
hide it, while refusing to *create* one prevents the wizard from being the source of the conflict.

A project root must hold or name an inherited constitution: `submodules/constitution` or
`./constitution`, or an explicit `--inherits PATH`. The HOME directory as project root requires
`--inherits` explicitly.

## 6. Files written

| Path | Content |
| --- | --- |
| `.constitution/decisions.yml` | The project override file (`schema_version`, `inherits`, and only the overridden keys). |
| `.constitution/decisions.sha256` | **Provenance sidecar**: distinguishes a wizard write from a hand edit. Not a security control — anyone who can edit the file can edit the sidecar. |
| `CLAUDE.md` / `AGENTS.md` / `GEMINI.md` / `QWEN.md` | A marker-delimited block, **only in files that already exist**. Markers are whole lines outside fenced code: `<!-- BEGIN constitution-decisions (…) -->` … `<!-- END constitution-decisions -->`. |
| `.constitution-install-backup/<UTC>-decisions/` | The backup taken before a write. |
| `.decisions-backup/` (user layer) | The user file's own backup directory. |

Backup retention is `CONSTITUTION_DECISIONS_BACKUP_KEEP` (default **20**) per location.

Marker mechanics: a marker is recognised only as a whole line outside a fenced code block, with the
exact token — so `constitution-decisions-legacy` and `<!-- END … --> trailing text` are **not**
markers. Broken markers (two begins, an end before a begin, one alone) are a **refused** (exit 4)
state, not something the wizard repairs by guessing.

## 7. Safety properties

- **No network, no LLM.** The only subprocess is the read-only `jev-status.sh --no-validate`, plus
  `llmctl plan --json` when you pass `--probe`.
- **Never edits `settings.json`**, never writes into `.git/`, and never writes into `.constitution/`
  except its own two files.
- **Write targets inside a git submodule, another repository, or the inherited constitution are
  refused** (exit 3). Editing the shared canon from a consumer is how one project changes another's
  behaviour silently.
- **Symlinked targets are refused** (exit 3): a committed symlink can be pointed anywhere with no
  trace in git history.
- **Every write** happens under an `flock` (opened `O_NOFOLLOW`), after re-reading the current state,
  with a backup first, an intent journal, an atomic replace, and a **re-parse of the dumped file**
  before it is written.
- **Credentials are refused and never echoed.** Secret-shaped runs are replaced with `[redacted]` in
  every printed message, and control/C1/bidi characters are shown as `\uXXXX` escapes so
  user-supplied text cannot reorder or hide terminal output. A key that does not match the catalogue is
  printed as `key#<hash12>` rather than verbatim.
- **`--export`** never writes into `.git/` or `.constitution/` or outside the project; `--force-export`
  allows replacing an existing file (a backup is taken first).

## 8. `--accept-env`

Takes decisions (consents and layer mode) from `JEV_BOOTSTRAP_*` environment variables:
`JEV_BOOTSTRAP_NON_INTERACTIVE`, `JEV_BOOTSTRAP_MODE`, `JEV_BOOTSTRAP_AGENTS`,
`JEV_BOOTSTRAP_CONSENT`, `JEV_BOOTSTRAP_ALLOW_CLONE`, `JEV_BOOTSTRAP_INSTALL_TOOLS`,
`JEV_BOOTSTRAP_DOWNLOAD_PROFILE`. Without `--accept-env` those variables are **ignored, with a note** —
deliberate, so an unrelated bootstrap environment cannot silently change recorded decisions.

## 9. Exit codes

| Code | Meaning |
| --- | --- |
| 0 | done, including "no change" |
| 1 | internal failure |
| 2 | usage, or no TTY without `--non-interactive` |
| 3 | precondition: bad project root, `python3`/PyYAML missing, path outside the project, symlinked target, write target inside a submodule / another repository / the inherited constitution, no inherited constitution |
| 4 | refused: unknown key, weakening of a locked rule, a **new** contradiction, a secret-like value, a tampered file, broken markers |
| 5 | another run holds the lock |

Exit 3 and exit 4 are the two you will meet most. 3 means "the situation is not one this tool may
write into"; 4 means "the value you asked for is not permitted". Neither is retryable by repeating the
same command.

## 10. Environment variables

| Variable | Meaning |
| --- | --- |
| `CONSTITUTION_DECISIONS_NON_INTERACTIVE` | Same effect as `--non-interactive`. |
| `CONSTITUTION_DECISIONS_USER_FILE` | Absolute path for the user-layer file (a relative path is refused). |
| `CONSTITUTION_DECISIONS_BACKUP_KEEP` | Backups kept per location (default 20). |
| `LLMCTL_BIN`, `XDG_CONFIG_HOME` | Locate the llmctl binary and the user config area. |

Variable **names** only are relevant; the wizard never prints a credential **value**.

## 11. Related documents

| Document | Why |
| --- | --- |
| [Decisions Wizard Guide](../guides/decisions_wizard_guide.md) | the operational walkthrough with a recorded sandbox transcript |
| [Decisions Wizard FAQ](../faq/decisions_wizard_faq.md) | exit 3 vs 4, locked keys, why a contradiction is reported not refused |
| `docs/design/decisions_wizard_plan.md` | the plan and the decision catalogue rationale |
| `Constitution.md` §11.4.279–§11.4.286 | the decision-layer mandates |
