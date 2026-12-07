# APPLY — the operator actions this change cannot perform itself

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T02:05:00Z |
| Status | active |

## Table of contents

- [1. Claude Code — remove the shadowing user-scope CodeGraph server](#1-claude-code-remove-the-shadowing-user-scope-codegraph-server)
- [2. Pi — trust the project (otherwise `.pi/mcp.json` is ignored)](#2-pi-trust-the-project-otherwise-pimcpjson-is-ignored)
- [3. Lumen scope — regenerate the shared index (bulk write, must be exclusive)](#3-lumen-scope-regenerate-the-shared-index-bulk-write-must-be-exclusive)
- [4. CodeGraph — keep the index current](#4-codegraph-keep-the-index-current)

The repository registers both tiers in its own committed configs. Three things live outside the
repository (§11.4.35 / §11.4.10 host-local state) and must be done by the operator. Nothing here was
run by the agent.

## 1. Claude Code — remove the shadowing user-scope CodeGraph server

Measured before the change:

```text
$ claude mcp get codegraph
codegraph:
  Scope: User config (available in all your projects)
  Status: ✔ Connected
  Type: stdio
  Command: codegraph
  Args: serve --mcp
```text
and Claude itself reports the conflict:

```text
[Conflicting scopes]
  Server "codegraph" is defined in multiple scopes with different endpoints:
  user (codegraph serve --mcp), project (bash scripts/codegraph/codegraph_mcp.sh).
```text
`codegraph serve --mcp` is the **stock, unpatched, write-capable** server: it auto-syncs on file
changes (the vendor's file watcher), which is the exact two-writers-one-database failure that
already corrupted this project's index once (§11.4.78 item 7). The project wrapper runs the patched
read-only runner with `--no-watch`.

```bash
# operator action — removes the shadowing user-scope entry, keeping the project one
claude mcp remove codegraph -s user
claude mcp list            # expect: codegraph -> bash scripts/codegraph/codegraph_mcp.sh
```text
Approve the two project servers once, in an interactive session:

```bash
claude                     # then: /mcp  → approve "codegraph" and "lumen" for this project
```text
## 2. Pi — trust the project (otherwise `.pi/mcp.json` is ignored)

```text
$ pi mcp list
ory-lumen: connected, 3 tools ...
/home/…/constitution/.pi/mcp.json is ignored because the project is not trusted.
Start pi in the project to trust it.
```text
Start `pi` in the project root once and grant project trust; then `pi mcp list` must show
`codegraph` and `lumen`.

Recommended cleanup: the user-scope `ory-lumen` server runs `lumen stdio` **with the client's cwd**
(the failure mode `scripts/lumen/lumen_mcp.sh` exists to remove). Once the project `lumen` server is
trusted, remove the user-level duplicate:

```bash
pi mcp remove ory-lumen      # operator action; keeps the project-scoped, cwd-independent server
```text
## 3. Lumen scope — regenerate the shared index (bulk write, must be exclusive)

`.lumenignore` is now generated from `config/lumen/scope.json` (9 allow-listed roots; 1 456 files
instead of the 32 843 currently indexed, which included `docs/qa/**/*.log` and `*.txt` corpora).
Applying it to the **shared** index deletes ~31 000 entries and re-embeds ~1 456 files.

**Do not start this while anything else touches the same index** (§11.4.80(5)), and do not start it
on a loaded host: measured in this session, one embedding request took 20–30 s at load average 29, so
the re-index is hours, not minutes.

```bash
# operator action, run when the host is idle and no other lumen process is running
pgrep -af 'lumen (index|search)'            # expect: nothing
python3 scripts/lumen/gen_lumenignore.py --repo . --scope config/lumen/scope.json --out .lumenignore
lumen index "$PWD"                           # BULK: hours at the measured embed rate
scripts/lumen/lumen_verify.sh --golden <golden.json> --project "$PWD"   # then verify recall
```text
Until it is applied, Tier 2 searches an unscoped index: it works, but its precision is diluted by QA
logs and text corpora, and its freshness pass is expensive.

## 4. CodeGraph — keep the index current

The index is current as of `c648427f` (`index_state=complete`). Re-sync through the single writer
entry only, never with a bare `codegraph sync`:

```bash
bash scripts/codegraph/codegraph_safe.sh sync .
```text