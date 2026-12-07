# decisions_engine.py — the decisions wizard engine

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:24:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The implementation behind `constitution_decisions.sh`. It records decision-model choices (Jev decision
layer, `llmctl`, hosted endpoints, per-agent wiring) as **local project overrides that inherit from the
constitution**. A locked constitutional rule can be **kept or tightened, never weakened** — a weakening
override is refused, which is what stops the wizard from being a way to quietly opt out of a governance
guarantee.

## Prerequisites

Python 3 with `PyYAML` (the shell entry point checks for it and refuses early), a git repository root
that holds or names an inherited constitution, and `/dev/tty` for the interactive paths.

## Usage examples

Driven entirely through `constitution_decisions.sh`; the engine is not a separate CLI. Its actions are
`--show`, `--check`, `--plan [--probe]`, `--export`, `--set`/`--unset`, `--reset`, `--answers`,
`--import`, `--doc`, `--dry-run`.

## Edge cases

**No network, no LLM, and almost no subprocess.** The only subprocess calls are the read-only
`jev-status.sh --no-validate` and, with `--probe`, `llmctl plan --json`. Nothing in this engine calls a
model, so a decision recorded here cannot depend on a model being available.

**Writes are heavily constrained.** It writes only inside the project (plus the user file under
`--scope user`), never edits `settings.json`, never writes into `.git/` or (except its own files)
`.constitution/`, and refuses values or keys that look like credentials, never echoing them.

**Every write is a transaction.** `flock` (opened `O_NOFOLLOW`), a re-read of the current state, a
backup first, an atomic replace, an intent journal, and a re-parse of the dumped file **before** it is
written — so a YAML dump that would not read back is caught before it replaces a good file.

**Write targets in a submodule, another repository, or the inherited constitution are refused (`3`).**
The same code covers a project root that neither holds nor names an inherited constitution.

**Cross-layer contradictions are reported, not enforced.** A user-layer and project-layer disagreement
is reported by every read and recovery path; only a write that would create a **new** contradiction is
refused. Refusing reads would make a contradictory state unreadable and therefore unfixable.

**The `decisions.sha256` sidecar is provenance only.** It distinguishes a wizard write from a hand edit;
it is explicitly not a security control, because anyone who can edit the file can edit the sidecar.

**Exit codes: `0` ok · `1` internal · `2` usage/no TTY · `3` precondition · `4` refused · `5` lock busy.**
An internal error is reported as `internal error (<Type>)` with exit `1`, never as a traceback or an
absolute path; Ctrl-C is `130`; a closed pipe is handled without a traceback.

## Internal behaviour

Typed exceptions (`Refusal` → `4`, `Precondition` → `3`, `Usage` → `2`, and a write-target class → `3`)
carry the exit-code mapping, so a refusal cannot accidentally report a different class. State is loaded,
validated against the inherited constitution's locked rules, merged with the layer rules, and only then
written — under the lock, with the journal and the re-parse gate. `run_cli()` dispatches and silences the
interpreter's exit-time flush so a clean exit cannot print an "Exception ignored" line.

## Related scripts

`constitution_decisions.sh` (the only entry point) · `scripts/jev/jev-status.sh` and `llmctl`
(the two read-only probes) · `docs/design/decisions_wizard_plan.md`.

## Last verified

2026-11-24.
