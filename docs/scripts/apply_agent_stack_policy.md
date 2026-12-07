# apply_agent_stack_policy.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.252 / §11.4.101 / §11.4.10 / §11.4.106 / §11.4.232
**Scope:** §11.4.18 companion doc for `constitution/scripts/agent_stack/apply_agent_stack_policy.py`

## Overview

The corrective half of the verifier: brings an agent stack to the posture
`policy.tsv` declares. Dry-run by default; `--apply` is the operator's explicit act.
It fixes fail-open keys, adds missing hook timeouts, folds a duplicate config's
entries into the survivor and retires the twin, creates the project-scope MCP
authority when absent, and (only on an explicit flag) prunes dangling MCP grants.

## Prerequisites

`python3 >= 3.8`. The target files must be parseable JSON/JSONC — an unparseable file
is REFUSED and left byte-identical (§11.4.252 fail closed).

## Usage examples

```bash
# look only (default)
python3 scripts/agent_stack/apply_agent_stack_policy.py --home "$HOME" --root "$PWD" \
        --trust-root "$PWD"

# write
python3 scripts/agent_stack/apply_agent_stack_policy.py --home "$HOME" --root "$PWD" \
        --trust-root "$PWD" --apply

# keep duplicate configs in place (report only)
python3 scripts/agent_stack/apply_agent_stack_policy.py --home "$HOME" --root . --no-fold-twins --apply

# also remove permission grants that name no declared MCP server
python3 scripts/agent_stack/apply_agent_stack_policy.py --home "$HOME" --root . \
        --prune-dangling-grants --apply
```

Exit: `0` ok (including `UNCHANGED`) · `1` at least one file REFUSED · `2` cannot
determine (no `--home`, policy error) · `4` usage.

## Edge cases

* Second `--apply`: `UNCHANGED`, no write, no new backup.
* `--apply` on a file whose content would not change: no write (byte-identical check).
* A duplicate config is MOVED to `<file>.superseded.<UTC>` and a duplicate plugin
  directory to `<dir>.superseded.<UTC>` — never deleted, so `mv` restores it.
* `--trust-root` absent: the `--project` roots are used; an empty result writes an
  empty trust list (trusts nothing) rather than a home root.
* A dangling grant is reported always, pruned only with `--prune-dangling-grants`.

## Internal behaviour

Re-derives the changes from `agent_stack_lib.analyze()` (never a second detector),
groups them per file, applies the in-memory edits to a deep copy, compares the
rendered result with the bytes on disk, then (with `--apply`) writes a `0600`
`<file>.agent-stack.bak.<UTC>` and replaces the file atomically (temp file in the same
directory + fsync + `os.replace`). A symlinked config is edited at its target; the file
mode is preserved.

## Related scripts

`verify_agent_stack_policy.py` · `agent_stack_lib.py` ·
`../guides/agent_stack_safe_defaults_guide.md`

## Last verified

2026-12-05 — `tests/agent_stack/test_agent_stack_policy.sh` GREEN (30 assertions,
including dry-run-writes-nothing, idempotency, 0600 backups, refusal of an unparseable
file, and N=3 determinism).
