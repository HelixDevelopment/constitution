# bincache.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exported surface](#exported-surface)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a `SOURCE`-ONLY library.** It defines functions and one cache-directory rule; running it
directly does nothing useful. It is also the one place that rule is written down.

`bincache.sh` defines **where the compiled label-sync binaries live**, and **when they must be rebuilt**.

Both answers were once wrong in a way worth recording. The binaries were cached in a **single shared
directory**, so checkout A could execute checkout B's binary — a different source tree's behaviour, with
no indication anything was wrong (`review-2` finding 13). The fix is to key the cache by the module path:

```text
${XDG_CACHE_HOME:-$HOME/.cache}/constitution-label-sync/bin-<key>
```

where `<key>` is a **fork-free 32-bit djb2 hash (hex) of the module path**. Fork-free matters because this
runs on hook hot paths. Inside that directory the *source* is keyed separately by the `.source-digest`
stamp the launchers write at build time — a sha256 over the Go build inputs (`ls_src_digest`).

`ls_bin_stale` is the **one** staleness rule, shared by `labelctl.sh`, `mcp/label-mcp.sh` and
`hooks/label-sync-lib.sh`. Three copies of "is it stale" would eventually disagree, and one of them would
be the copy that runs your binary.

## Prerequisites

- `bash`. **Bash builtins only** — `printf -v` and arithmetic. No external commands, so it is safe to
  source on a hook hot path.
- Nothing is created or written.

Environment variables (names only):

| Variable | Meaning |
| --- | --- |
| `LABEL_SYNC_BIN` | Overrides the cache directory outright. |
| `XDG_CACHE_HOME` | Base for the default cache path. |
| `HOME` | Fallback base when `XDG_CACHE_HOME` is unset. |

## Usage examples

```bash
# source it, then ask for the directory (subshell form)
. "$(dirname "$0")/bincache.sh"
dir="$(ls_bincache_dir "$label_sync_module_dir")"

# hot-path form: assign without a subshell
ls_bincache_into BIN_DIR "$label_sync_module_dir"

# the shared staleness rule: exit 0 when BINARY must be rebuilt
if ls_bin_stale "$BIN_DIR/labelctl" "$BIN_DIR/.source-digest" "$module_dir"; then
  rebuild
fi
```

## Exported surface

| Name | Contract |
| --- | --- |
| `ls_bincache_dir <module-dir>` | Prints the cache directory for that module. **Creates nothing.** |
| `ls_bincache_into <VAR> <module-dir>` | Assigns the directory to `<VAR>` **without a subshell** — the hot-path form. |
| `ls_bin_stale <binary> <stamp-file> <module-dir>` | The staleness rule. **Exit `0` when the binary must be rebuilt.** |
| `ls_src_digest <module-dir>` | sha256 over the Go build inputs, used to write the `.source-digest` stamp. |

The naming (`ls_*`, not `fc_*`) is this module's own; do not confuse these with the `fc_timer_*` family.

## Exit codes

As a library it **always returns `0`** — it is explicitly documented as "exit 0 always (library)".

The one exception is the rule function itself: `ls_bin_stale` returns `0` when a rebuild **is** required
and non-zero when the binary is fresh. Note the polarity — `0` here means "stale", not "fine".

## Edge cases

- **`LABEL_SYNC_BIN` set.** Overrides the derived path entirely; the module-path key is not applied. That
  is a deliberate escape (tests and CI use it), and it also means two checkouts sharing one
  `LABEL_SYNC_BIN` lose the per-checkout isolation.
- **Neither `XDG_CACHE_HOME` nor `HOME` set.** The path cannot be derived; a caller that needs the
  directory must treat that as a failure of its own.
- **The cache directory does not exist yet.** These functions never create it — resolution only. The
  builder creates it.
- **A missing `.source-digest` stamp.** The source is unkeyed, so the binary is treated as stale (the safe
  direction).
- **Two different checkouts.** Different module paths → different `<key>` → no cross-checkout execution.
- **A `~/.jq`-style external influence.** Not applicable: this library runs no external commands.

## Internal behaviour

1. On source, defines the four functions above and no global side effects.
2. `ls_bincache_dir` / `ls_bincache_into` compute the djb2 hash of the module path in pure bash arithmetic,
   render it as hex, and join it to `${XDG_CACHE_HOME:-$HOME/.cache}/constitution-label-sync/bin-`.
3. `ls_src_digest` hashes the Go build inputs.
4. `ls_bin_stale` compares the recorded `.source-digest` against the current digest and checks the binary
   exists; `0` means rebuild.

## Related scripts

**Sourced by** `scripts/label-sync/labelctl.sh`, `scripts/label-sync/mcp/label-mcp.sh` and
`scripts/label-sync/hooks/label-sync-lib.sh`. Also cross-referenced by
`scripts/label-sync/adapters/lib/adapter_lib.sh`.

Cross-reference: `docs/label-sync/CONTRACT.md`.

See also `docs/scripts/labelctl.md`, `docs/scripts/label-sync-lib.md` and `docs/scripts/label-mcp.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/bincache.sh` → exit `0`. Sourcing it and calling
`ls_bincache_into D /path/to/module` then `printf '%s\n' "$D"` prints a path under
`${XDG_CACHE_HOME:-$HOME/.cache}/constitution-label-sync/bin-`
(and creates nothing on disk).
