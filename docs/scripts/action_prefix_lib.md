# action_prefix_lib.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Public API](#public-api)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **shared library** for the universal `ACTION_NAME ::` prompt-prefix system (§11.4.140) — the pure,
agent-agnostic engine reused by three consumers:

- `scripts/hooks/action_prefix_expand.sh` — the Claude Code `UserPromptSubmit` hook;
- the §11.4.140 test harnesses — unit and integration tests;
- `scripts/generate_agent_prefix_commands.sh` — the per-agent slash-command generator.

It parses a **first-line** `ACTION_NAME ::` prefix, looks the token up in the action registry
(`actions/registry.yaml` or `$HELIX_ACTION_REGISTRY`), and expands the prompt by replacing the prefix with the
action's registered expansion text.

**This is a library, not a program.** Sourcing it defines functions and returns; it prints nothing, writes nothing, and
has no side effects. It is therefore never "run" — it is sourced, or its consumers are run.

## Prerequisites

- `bash` or POSIX `sh` — the file parses clean under both `bash -n` and `sh -n` (§11.4.67).
- **`python3` + PyYAML** preferred for robust YAML parsing. **Falls back** to a documented awk/sed reader for the
  narrow registry shape this project emits (block-scalar `expansion:` + simple `name:` keys). The fallback is honest
  about its narrower coverage.
- A registry at `<lib dir>/../actions/registry.yaml`, or `$HELIX_ACTION_REGISTRY`.
- For sub-system token resolution: `git` and a project with `.gitmodules` (see `apx_lookup_subsystem`).
- Permissions: none. Read-only.

## Public API

| Function | Behaviour |
| --- | --- |
| `apx_registry_path` | Echoes the resolved registry path |
| `apx_validate_registry` | Exit `0` when the registry parses, has a schema and at least one action; non-zero otherwise |
| `apx_lookup_expansion NAME` | Echoes the action's expansion text; exit `0` if found, `1` if not |
| `apx_lookup_subsystem TOKEN` | Echoes a sub-system context expansion for a **unique, non-action, uppercase-exact** sub-system/submodule token; exit `0` if resolved, `1` if not. Two sources: the registry's `subsystems:` catalogue, and recursive `.gitmodules` discovery from the invoking project root |
| `apx_list_actions` | Echoes one action name per line |
| `apx_parse_prefix PROMPT` | Echoes the first-line action token if the prompt matches the grammar; exit `0` if a grammar-shaped token is present, `1` if not. **Presence of the token, not registry membership** — membership is a later step |
| `apx_expand_prompt PROMPT` | Echoes a JSON object describing the result: `{matched, verdict, action, namespace, form, expansion, residual, emitted, closest, kind}`. `kind ∈ {action, subsystem}` distinguishes a behavioural action from a sub-system reference. **The single source of truth** for both layers and the tests |

## Usage examples

```bash
# Source it, then call the API
. scripts/action_prefix_lib.sh
apx_registry_path
apx_validate_registry && echo "validate: OK"

# Enumerate the actions
apx_list_actions

# Expand a prompt
apx_expand_prompt 'CRITICAL :: the build is broken, investigate'
```

Real output from this checkout on 2026-12-04:

```text
$ bash -c '. scripts/action_prefix_lib.sh; echo "registry: $(apx_registry_path)"; apx_validate_registry && echo "validate: OK"; echo "--- first 3 actions ---"; apx_list_actions | head -3'
registry: /…/scripts/../actions/registry.yaml
validate: OK
--- first 3 actions ---
BACKGROUND
REMINDER
CRITICAL
$ echo $?
0
```

A registry elsewhere:

```bash
HELIX_ACTION_REGISTRY=/path/to/registry.yaml bash -c '. scripts/action_prefix_lib.sh; apx_list_actions'
```

There is **no `--help`** and no `main` — sourcing defines functions and nothing else.

## Exit codes

There is no process-level exit contract, because the file never exits. The per-function contract is:

| Function | Success | Failure |
| --- | --- | --- |
| `apx_validate_registry` | `0` | non-zero (`3` from the python reader on a parse/schema error: registry root not a mapping, missing `schema_version`, missing `grammar.prefix_regex`, no actions, an action missing `name` or `expansion`) |
| `apx_lookup_expansion` | `0` | `1` when not found |
| `apx_lookup_subsystem` | `0` | `1` when unresolved |
| `apx_parse_prefix` | `0` (grammar-shaped token present) | `1` (absent) |
| `apx_expand_prompt` | `0` | echoes a JSON object with `matched: false` rather than failing the caller |

That last row is the important one: callers should read the JSON, not the exit status, to decide what happened.

## Edge cases

- **No `python3` or no PyYAML** → the awk/sed fallback. It handles the narrow registry shape this project emits and is
  documented as narrower; a registry using YAML features outside that shape may parse incompletely. `python3 -c
  'import yaml'` is probed before choosing.
- **A registry that does not parse** → the python reader writes `apx: registry parse error: <e>` to stderr and exits
  `3`; `apx_validate_registry` propagates non-zero. It never invents actions.
- **An unknown token** → `apx_lookup_expansion` exits `1` and the expansion layer emits `matched: false`. Per §11.4.6
  an unknown token means **ASK**, never invent — `apx_expand_prompt` reports a `closest` candidate so the caller can
  offer a clarification rather than guess.
- **Sub-system tokens must be UNIQUE, non-action, and uppercase-exact.** A token that is also an action name, or that
  matches more than one submodule, does not resolve. That uniqueness rule is what keeps `kind: action` and
  `kind: subsystem` unambiguous.
- **`.gitmodules` discovery walks from the invoking project root.** Run it from a directory with no `.gitmodules`
  ancestry and only the registry's own `subsystems:` catalogue is available.
- **`apx__json_get` has a sed fallback** for environments without a JSON tool: it extracts `"field":"…"` and
  unescapes `\n \t \r \" \\`. That fallback is intentionally naive — it is a last resort, not a parser.
- **The `apx__`-prefixed functions are private.** They are implementation (`apx__py`, `apx__awk_*`, `apx__closest_action`,
  `apx__project_root`, `apx__json_escape`, `apx__replace_first_nonblank`, `apx__emit_json`, `apx__emit_expand`,
  `apx__json_get`) and are not part of the contract.

## Internal behaviour

1. `apx__lib_dir` resolves the library's own directory from `BASH_SOURCE`/`$0` — works when sourced.
2. `apx_registry_path` returns `$HELIX_ACTION_REGISTRY` when set, else `<libdir>/../actions/registry.yaml`.
3. `apx__have_python_yaml` probes `python3` **and** `import yaml`.
4. `apx__py` (python path) prints a tab-separated `name<TAB>expansion` stream, collapsing expansion newlines to single
   spaces exactly as a YAML folded scalar resolves, or a control token for validation.
5. `apx__awk_*` (fallback) mirror the same three modes over the narrow registry shape.
6. `apx_parse_prefix` tries the python parser, falling back to the awk parser, and returns the first-line token when
   the grammar matches.
7. `apx_expand_prompt` composes parse → lookup → subsystem lookup (when applicable) → `apx__closest_action` for a
   near-miss → `apx__emit_json`, producing the one JSON contract.

## Related scripts

- `scripts/hooks/action_prefix_expand.sh` — consumer (a): the Claude Code `UserPromptSubmit` hook.
- `scripts/generate_agent_prefix_commands.sh` — consumer (c): the per-agent slash-command generator.
- `scripts/install_action_prefix.sh` — installs consumer (a) into a project.
  `docs/scripts/install_action_prefix.md`.
- `actions/registry.yaml` — the registry (schema, grammar, actions, subsystems).
- The §11.4.140 test harnesses — consumer (b).
- §11.4.140 (mandate), §11.4.28 (decoupling — no project data in this library), §11.4.6 (unknown token ⇒ ASK),
  §11.4.66 / §11.4.105 (clarify on unknown), §11.4.67 (`sh -n` + `bash -n` clean).

## Last verified

2026-12-04 — `bash -n` and `sh -n` clean, sourced for real (read-only; it writes nothing), with the output above.

```bash
$ bash -n scripts/action_prefix_lib.sh && echo BASH-OK
BASH-OK
$ sh  -n scripts/action_prefix_lib.sh && echo SH-OK
SH-OK

$ bash -c '. scripts/action_prefix_lib.sh; apx_validate_registry && echo "validate: OK"; apx_list_actions | head -3'
validate: OK
BACKGROUND
REMINDER
CRITICAL
```

A reader can reproduce all three commands above; none of them mutates anything.
