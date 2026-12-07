# registry.py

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

`registry.py` maps a **host name** to its **adapter** for the Issues mirror.

It reads `config/forge/hosts.tsv` — **the DATA that decides which origin receives which token variable**.
That separation is the point: adding a forge is a data change, not a code change, and the mapping between a
host and the credential it needs is reviewable in one file rather than scattered across conditionals.

Five adapter classes are registered:

| Class key | Adapter |
| --- | --- |
| `github` | `adapters/github.py` (`GitHub`) |
| `gitlab` | `adapters/gitlab.py` (`GitLab`) |
| `gitea` | `adapters/gitea.py` (`Gitea`) |
| `gitverse` | `adapters/gitverse.py` (`GitVerse`) |
| `gitflic` | `adapters/gitflic.py` (`GitFlic`) |

An unknown host yields **no adapter** rather than a default. The caller reports the leg as `unknown-host`;
guessing a forge from a hostname shape would be exactly the kind of inference that silently sends a token
to the wrong origin.

## Prerequisites

- `python3`.
- `config/forge/hosts.tsv` present and readable — the host map.
- The adapter modules under `scripts/issue_sync/adapters/`.
- Credentials are referenced **by variable name**; the registry never reads a token value.

## Usage examples

```python
from issue_sync import registry as reg

# build an adapter for a host; None means "unknown host" (NOT a fallback)
adapter = reg.make(host, transport_factory, hosts, proven)
if adapter is None:
    # report legs.append((target, None, "unknown-host")) -- never guess
    ...
```

`UNCONFIRMED:` the exact `make(...)` signature parameters (`hosts`, `proven`) were inferred from the CLI's
call site rather than read in full; confirm before depending on them:
`python3 -c "import issue_sync.registry as r; print([n for n in dir(r) if not n.startswith('_')])"`.

## Exported surface

| Name | Kind | Contract |
| --- | --- | --- |
| `CLASSES` | dict | Maps a class key (`github`, `gitlab`, `gitea`, `gitverse`, `gitflic`) to its adapter class. |
| `make(...)` | function | Builds an adapter for a host from the host map, or returns `None` for an unknown host. |

## Exit codes

A library, so no exit codes. An `unknown-host` result is surfaced by `cli.py` as a per-leg outcome, and the
run cannot claim that leg synced.

## Edge cases

- **An unknown host.** Returns `None`; the leg is reported `unknown-host`. Never a silent default adapter.
- **`config/forge/hosts.tsv` missing or unreadable.** The host map cannot be consulted, so no adapter can be
  trusted — a cannot-determine outcome, never an assumed mapping.
- **A host listed with an unknown class key.** Not in `CLASSES`; treated as unknown rather than guessed.
- **The same host serving two repos with different tokens.** The map decides which token variable applies;
  the registry does not invent a rule.
- **A host reachable but unauthenticated.** The adapter surfaces the HTTP failure; the registry does not
  translate it into success.
- **A new forge.** Add the adapter class, register it in `CLASSES`, and add the host row as data.

## Internal behaviour

1. Reads the host map (`config/forge/hosts.tsv`).
2. Resolves the requested host to a class key and a token-variable name.
3. Looks the class key up in `CLASSES`; an unknown key or unknown host returns `None`.
4. Constructs the adapter with the supplied transport factory (so tests can inject a transport rather than
   hitting the network).
5. Returns the adapter; all network behaviour then belongs to it.

## Related scripts

**Used by** `cli.py` and `pipeline.py`.

**Constructs adapters from** `adapters/github.py`, `adapters/gitlab.py`, `adapters/gitea.py`,
`adapters/gitverse.py`, `adapters/gitflic.py` — all built on `adapters/base.py` (the `AdapterError` /
`HttpTransport` contract).

**Related**: `visibility.py` (owning-repo routing), `credentials.py` (token by variable name).

See also `docs/scripts/cli.md`, `docs/scripts/visibility.md` and `docs/scripts/pipeline.md`.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/issue_sync/registry.py').read())"` → exit `0`.
`python3 -c "import issue_sync.registry as r; print(sorted(r.CLASSES))"` prints
`['gitea', 'github', 'gitflic', 'gitlab', 'gitverse']`.
