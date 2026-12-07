# formats_export_lib.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Resolution order (first match wins)](#resolution-order-first-match-wins)
- [Public API](#public-api)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**ONE shared reader of the "formats export" switch** (operator order 2026-10-26).

It decides, for every exporter and every sibling-parity gate in a consuming repository, whether Markdown documents may
be turned into `.html` / `.pdf` / `.docx` siblings.

**The default is owned HERE** — `constitution/config/formats_export.conf`, shipped as `formats_export=false`. With no
environment override and no repository opt-in, **nothing is exported and nothing demands an export**. That is the whole
point: the switch has one owner, so an exporter and a parity gate can never disagree about whether a sibling should
exist.

Callers **source this file and ask**; they never parse the conf, the policy file, or `DOCS_EXPORT` themselves.

**This is a library, not a program.** Sourcing it defines functions and returns; no output, no side effects.

## Prerequisites

- `bash`, `grep`, `sed`. `git` is optional (used only to find the repository root when no root is given).
- Read access to at most two files:
  - `constitution/config/formats_export.conf` (the default; overridable via `FORMATS_EXPORT_CONF`),
  - `<root>/docs/context/doc_export.policy` (the repository opt-in; overridable via `FORMATS_EXPORT_POLICY`).
- Env vars (NAMES only):
  - `DOCS_EXPORT` — the one-run override.
  - `FORMATS_EXPORT_ROOT` — the root used for the policy lookup when no `ROOT` argument is passed.
  - `FORMATS_EXPORT_CONF`, `FORMATS_EXPORT_POLICY` — **test seams** (alternative conf / policy paths), not operator
    knobs.
- Permissions: none. Read-only.

## Resolution order (first match wins)

| # | Source | Takes effect when |
| --- | --- | --- |
| 1 | env `DOCS_EXPORT` | `1\|true\|yes\|on` ⇒ **enabled**; `0\|false\|no\|off` ⇒ **disabled** (any case) |
| 2 | `<root>/docs/context/doc_export.policy` | a line `enabled=1` ⇒ **enabled**. A missing file, no such line, or `enabled=0` falls through — **a repository can only OPT IN**, never opt out |
| 3 | `constitution/config/formats_export.conf` | key `formats_export=true\|false` — the single default, **false** |
| 4 | nothing readable / unparsable | ⇒ **disabled** (fail-closed) |

The source that decided is reportable through `formats_export_resolve`.

## Public API

| Function | Behaviour |
| --- | --- |
| `formats_export_default` | Prints `true` or `false` from the constitution conf (missing/unparsable ⇒ `false`) |
| `formats_export_resolve [ROOT]` | Prints `"<0\|1> <env\|policy\|constitution-default\|fail-closed>"` |
| `formats_export_enabled [ROOT]` | Exit `0` enabled, `1` disabled; **prints nothing** |
| `formats_export_skip_notice SEAM` | One honest `SKIP` line on stdout, naming the seam |
| `formats_export_gate SEAM [ROOT]` | Exit `0` enabled (**silent**); disabled ⇒ notice + exit `1`. Idiom: `gate X \|\| exit 0` |

`ROOT` resolution for the policy file: the `ROOT` argument, else `$FORMATS_EXPORT_ROOT`, else `git rev-parse
--show-toplevel`.

## Usage examples

```bash
# Source it once, then ask
. constitution/scripts/formats_export_lib.sh
if formats_export_enabled; then echo "exporting"; else echo "skipping"; fi

# Which source decided?
formats_export_resolve

# The gate idiom an exporter uses at its entry point
formats_export_gate docs-export || exit 0

# One-run override, without touching any file
DOCS_EXPORT=1 bash scripts/testing/export_docs_formats.sh

# Explicit root
formats_export_resolve /path/to/consumer
```

Real output from this checkout on 2026-12-04:

```text
$ bash -c '. scripts/formats_export_lib.sh; echo "resolve: $(formats_export_resolve)"; formats_export_enabled && echo ENABLED || echo DISABLED'
resolve: 1 policy
ENABLED
```

So this repository is opted in through tier 2: `docs/context/doc_export.policy` carries `enabled=1`. A repository
without that file resolves to `0 constitution-default` and every exporter skips.

The skip notice reads (one line, on stdout):

```text
[formats-export] SKIP (docs-export): Markdown -> .html/.pdf/.docx export is DISABLED (constitution/config/formats_export.conf default false; operator order 2026-10-26) -- no format sibling is produced, demanded or checked; only .md documents are docs. Enable explicitly: DOCS_EXPORT=1 <command>, or 'enabled=1' in docs/context/doc_export.policy.
```

There is **no `--help`** — it is a library.

## Exit codes

No process-level exit (the file never exits). Per function:

| Function | Enabled | Disabled | Notes |
| --- | --- | --- | --- |
| `formats_export_enabled` | `0` | `1` | silent either way |
| `formats_export_gate` | `0` | `1` | prints the notice when disabled |
| `formats_export_resolve` | always `0` | always `0` | the answer is in the output, not the status |
| `formats_export_default` | always `0` | always `0` | prints `true`/`false` |

## Edge cases

- **A repository cannot opt OUT via the policy file.** `enabled=0`, an absent file, or no matching line all simply fall
  through to the constitution default. Opting out is done by *not* opting in (or with `DOCS_EXPORT=0` for one run).
- **Env beats everything.** `DOCS_EXPORT=0` disables even in a repository whose policy says `enabled=1`. That is the
  intended escape valve for a single command.
- **Only the exact spellings count.** `1|true|TRUE|True|yes|YES|Yes|on|ON|On` and the matching falsy set. Anything else
  (e.g. `DOCS_EXPORT=maybe`) is neither, so it is **ignored** and resolution continues to the next tier.
- **The policy line is matched by regex** `^[[:space:]]*enabled=1[[:space:]]*$` — leading/trailing spaces are
  tolerated, anything else on the line is not. `enabled = 1` (spaces around `=`) does **not** match.
- **An unreadable conf** → `0 fail-closed`. The library never assumes enabled when it cannot read the owner of the
  switch.
- **No root and no git** → the policy lookup is skipped (there is no path to check), and resolution falls to the
  constitution default.
- **Test seams are not operator knobs.** `FORMATS_EXPORT_CONF` / `FORMATS_EXPORT_POLICY` exist so paired-mutation tests
  can point at fixture files. Using them in production makes the switch argue with itself.
- **`-u` is not set**, so an unset `DOCS_EXPORT` reads as empty via `${DOCS_EXPORT:-}` and falls through cleanly.

## Internal behaviour

1. `_FE_LIB_DIR` = this file's directory (so the default conf path works when sourced from anywhere).
2. `_fe_truthy` / `_fe_falsy` — the closed accepted spellings.
3. `formats_export_default` — reads `formats_export=<value>` from the conf (last match wins), maps via `_fe_truthy`;
   an unreadable conf prints `false`.
4. `formats_export_resolve` — tier 1 (env truthy → `1 env`; env falsy → `0 env`); resolve `root` (arg, `$FORMATS_EXPORT_ROOT`,
   `git rev-parse --show-toplevel`); tier 2 (policy file readable and matching `enabled=1` → `1 policy`); tier 3
   (unreadable conf → `0 fail-closed`; else `1|0 constitution-default`).
5. `formats_export_enabled` — resolves and tests the first field.
6. `formats_export_skip_notice` — one `printf` of the fixed notice, naming the seam.
7. `formats_export_gate` — enabled ⇒ `return 0` silently; disabled ⇒ notice + `return 1`.

## Related scripts

- `scripts/lib/formats_export.sh` — the consuming repository's thin wrapper around this library.
- `scripts/testing/export_docs_formats.sh` — the exporter that consults it (§11.4.65 / §11.4.73).
- `scripts/testing/sync_governance_twins.sh`, `scripts/testing/sync_readme_export.sh`,
  `scripts/testing/sync_issues_docs.sh` — sibling-parity producers that consult the same switch.
- `config/formats_export.conf` — the single default (`false`).
- `docs/context/doc_export.policy` — the per-repository opt-in.
- `scripts/testing/test_formats_export_flag.sh` — the paired-mutation test.
- §11.4.65 / §11.4.74 / §11.4.141 M7.

## Last verified

2026-12-04 — `bash -n` clean and sourced for real (read-only, writes nothing):

```bash
$ bash -n scripts/formats_export_lib.sh && echo PARSE-OK
PARSE-OK

$ bash -c '. scripts/formats_export_lib.sh; echo "resolve: $(formats_export_resolve)"; formats_export_enabled && echo ENABLED || echo DISABLED'
resolve: 1 policy
ENABLED

$ DOCS_EXPORT=0 bash -c '. scripts/formats_export_lib.sh; echo "resolve: $(formats_export_resolve)"'
resolve: 0 env
```

The last line demonstrates tier 1 overriding the repository's policy — reproducible as written.
