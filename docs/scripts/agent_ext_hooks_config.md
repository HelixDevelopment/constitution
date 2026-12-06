# `agent_ext_hooks_config.py` — the PreToolUse hook-entry merge tool

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T17:30:00Z |
| Status | active |
| Authority | §11.4.287, §11.4.228(D), §11.4.280, §11.4.200, §11.4.177, §11.4.18 |
| Script | `scripts/agent_extensions/agent_ext_hooks_config.py` |
| Docs | this file, [`../guides/guard_hook_registration.md`](../guides/guard_hook_registration.md), [`../extensions/EXTENSIONS_CATALOG.md`](../extensions/EXTENSIONS_CATALOG.md) |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs and exit codes](#outputs-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

One tool that adds, refreshes or removes **exactly one** `hooks.<event>[]` entry
in a CLI agent's JSON settings file. It is the config-file seam behind the
`hooks` axis of `scripts/agent_extensions/install_agent_extensions.sh`
(`wire_hooks`), and it is the **single owner** of the entries it writes: an entry
is "ours" only when its `hooks[].command` contains the `--marker` token, so a
second tool writing its own hooks into the same file is never disturbed.

It exists because of a measured defect: this repository shipped six PreToolUse
guards and registered none of them, and the real consumer
`/mnt/DATA1TB/projects/llm_catalog` had **no settings file at all** — so
`rm -rf "$HOME"` (the command §11.4.287's forensic anchor records as having
destroyed a home directory) was unguarded there. §11.4.287 says it itself: *"The
hook is shipped, not registered: it protects nothing until the operator registers
it."*

## Prerequisites

- `python3` (stdlib only).
- The settings file's syntax must be **JSON**. This tool refuses any other
  syntax rather than guessing a serialiser (§11.4.6). A symlinked settings file
  is edited at its target; the link survives.

## Usage examples

Add (or refresh) a guard entry:

```bash
python3 scripts/agent_extensions/agent_ext_hooks_config.py \
  --file .claude/settings.json \
  --event PreToolUse \
  --matcher 'Bash|Write|Edit|MultiEdit' \
  --command 'python3 "$CLAUDE_PROJECT_DIR/submodules/constitution/scripts/hooks/guard-destructive-paths.py"' \
  --marker guard-destructive-paths.py
# STATUS	created	added a PreToolUse entry for guard-destructive-paths.py (matcher Bash|Write|Edit|MultiEdit) (verified by re-reading .../.claude/settings.json)
```

Re-run it — it is idempotent (byte-identical file, no new backup):

```bash
# STATUS	unchanged	/home/me/proj/.claude/settings.json already carries the requested entry
```

Plan without writing:

```bash
python3 … --dry-run      # STATUS	would-created	…
```

Roll back:

```bash
python3 … --marker guard-destructive-paths.py --remove
# STATUS	removed	removed 1 entry(ies) owned by guard-destructive-paths.py (verified by re-reading …)
```

Machine-readable:

```bash
python3 … --json | jq -r .status
```

## Outputs and exit codes

| stdout | meaning |
| --- | --- |
| `STATUS<TAB>created` | the entry was added |
| `STATUS<TAB>updated` | an existing entry of ours was refreshed in place |
| `STATUS<TAB>unchanged` | already exactly right; the file was **not** rewritten |
| `STATUS<TAB>would-created` / `would-updated` | `--dry-run` plan |
| `STATUS<TAB>removed` / `absent` | rollback done / nothing of ours to remove |
| `STATUS<TAB>invalid` | the file is not valid JSON — **nothing written** |
| `STATUS<TAB>conflict` | `hooks` / `hooks.<event>` has the wrong shape, the path is not a regular file, or the write failed |
| `STATUS<TAB>failed` | verify-after-write failed (a foreign entry changed, our entry is wrong, or a top-level key vanished) |
| `STATUS<TAB>skip` | usage refused (e.g. the marker does not occur in the command) |

Exit `0` when the requested state holds, `1` on any refusal (`invalid`,
`conflict`, `failed`), `2` on a usage error.

## Edge cases

- **Empty file** → treated as `{}` and created.
- **Marker absent from `--command`** → refused (`skip`): ownership is read back
  from the command text, so such an entry would never be recognised on a re-run
  and would duplicate on every run. Fail closed.
- **Two entries of ours** → they collapse into one refreshed entry.
- **A foreign entry with a different command** → never touched, never reordered.
  After the write the file is re-read and every foreign entry is compared
  item-by-item with what was there before; a mismatch is `failed`.
- **A second change inside the same second** → the backup name is
  disambiguated (`….bak.<stamp>.1`), so a rollback never silently fails.
- **`hooks` is an object we did not create but is empty after a removal** → the
  key we created is deleted; a key that existed before is left in place.

## Internal behaviour

1. Read the file (or start from `{}`), parse JSON, refuse anything else.
2. Find entries whose `hooks[].command` contains `--marker` (ownership).
3. If the single owned entry already equals the request → `unchanged`, no write.
4. Otherwise deep-copy the document, replace or append our entry, keep key order,
   keep the detected indentation width, keep the trailing-newline convention.
5. Back up once per distinct content (`<file>.helix-hooks.bak.<UTC>`, `0600`
   from birth via `O_EXCL`), then write atomically (temp file in the same
   directory, `fsync`, `rename`, directory `fsync`). A created file is `0600`;
   an existing file keeps its mode.
6. Re-read and assert: every foreign entry unchanged, exactly one entry of ours
   equal to the request, no unrelated top-level key lost (§11.4.200).

## Related scripts

- `scripts/agent_extensions/install_agent_extensions.sh` — the caller
  (`wire_hooks`), which additionally **runs** the registered command with a
  probe payload and only reports `installed` when the refusal is observed.
- `scripts/agent_extensions/hooks.tsv` — per-platform hook mechanism +
  verification verdict.
- `scripts/agent_extensions/guard_hooks.tsv` — which guards are registered, with
  the probe each one must refuse.
- `scripts/agent_extensions/agent_ext_mcp_config.py` — the sibling merge tool for
  MCP server entries (same discipline, different file shape).
- `scripts/label-sync/install_label_sync.sh` — the older jq-based merge for the
  same Claude settings file; it owns ITS entries by script name, this tool owns
  its own by marker, and neither disturbs the other.

## Last verified

2026-12-05 — `tests/extensions/test_guard_hooks_registration.sh` (40 assertions,
end-to-end: created → blocked probe → benign allowed → idempotent byte-identical
→ operator-merge preserved → invalid refused → rollback) and
`tests/extensions/test_guard_hooks_registration_mutation.sh` (7 mutants, 7
killed).

Classification: universal (§11.4.17).
