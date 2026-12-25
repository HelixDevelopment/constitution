# Progressive disclosure — architecture and migration

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-10-18 |
| Last modified | 2026-10-19T10:41:45Z |
| Status | active |

## Table of contents

- [Three layers](#three-layers)
- [Meta-tools](#meta-tools)
- [Modes](#modes)
- [Consumer migration](#consumer-migration)
- [Double-loading](#double-loading)

## Three layers

1. **Core (`core.md`, generated, about 1,360 tokens by the bytes/4 proxy)** — the
   non-negotiable rules as verbatim canon, a status check, and pointers. This is the only constitution text loaded up front.
2. **Catalog (`catalog.json`)** — one entry per anchor: id, title, one-line
   description, tags, rule path. Never loaded in full by an agent; queried
   through the MCP server. Digests and line ranges live in `rules_manifest.json`,
   read only by `verify_anchor` and the validators.
3. **Rules (`rules/<id>.md`, 289 files)** — the exact clause text, generated from
   `Constitution.md`, loaded by id.

## Meta-tools

`search_constitution`, `load_rule`, `list_anchors`, `verify_anchor` — served by
`progressive/mcp_server.py` over stdio. Local and offline.

## Modes

| `HELIX_CONSTITUTION_MODE` | Behaviour |
| --- | --- |
| `progressive` (default) | core + on-demand rules |
| `dual` | core + full text available |
| `monolith` | exact pre-optimization behaviour (`Constitution.md` only) |

## Consumer migration

Nothing is required: when the submodule is present, the surfaces
(`surfaces/skills`, `surfaces/plugins`, `surfaces/.helix`, `surfaces/mcp.json.template`)
are discoverable and the server runs from the submodule path. A consumer that
wants the old behaviour sets `HELIX_CONSTITUTION_MODE=monolith`.

## Double-loading

The skill and the plugin wrap the same server. `HELIX_CONSTITUTION_PLUGIN=1`
makes the skill defer so the tools are never registered twice.
