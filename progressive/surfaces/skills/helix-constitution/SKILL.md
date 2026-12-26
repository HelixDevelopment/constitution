---
name: helix-constitution
description: Load any Helix Constitution rule on demand (progressive disclosure). Use when a task touches governance, anti-bluff evidence, review rules, host safety, credentials, or token efficiency, or when an anchor id (§11.4.N) is mentioned.
---

# Helix Constitution (3-level progressive disclosure)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-10-18 |
| Last modified | 2026-10-18T02:42:48Z |
| Status | active |

## Table of contents

- [Level 1 — metadata (always loaded)](#level-1-metadata-always-loaded)
- [Level 2 — body (loaded on invocation)](#level-2-body-loaded-on-invocation)
- [Level 3 — just-in-time files](#level-3-just-in-time-files)
- [Double-load guard](#double-load-guard)

## Level 1 — metadata (always loaded)

| Need | Tool |
| --- | --- |
| find a rule by topic | `search_constitution(query)` |
| read one rule verbatim | `load_rule(anchor_id)` |
| enumerate anchors | `list_anchors(tag?)` |
| prove a rule file is untampered | `verify_anchor(anchor_id)` |

## Level 2 — body (loaded on invocation)

1. Search first: `search_constitution("<topic>")` → anchor ids.
2. Load only the hit you need: `load_rule("§11.4.141")`.
3. Quote the anchor id and the file path `constitution/progressive/rules/<id>.md`.
4. Never read `Constitution.md` in full when an anchor id is known.

## Level 3 — just-in-time files

- `constitution/progressive/core.md` — lean core (L0, generated). It is meant to be always loaded only once a router prints a `HELIX-CTX ACTIVE` or `HELIX-CTX MONOLITH` line (not built yet); until then a skill user reads it on request and its status check cannot be satisfied.
- `constitution/progressive/catalog.json` — searchable index.
- `constitution/progressive/rules/<id>.md` — one file per anchor.
- `constitution/Constitution.md` — canonical full text (fallback, unmodified).

## Double-load guard

If the plugin `helix-constitution` is active (`HELIX_CONSTITUTION_PLUGIN=1`), this
skill defers: it makes no tool calls of its own, because the plugin wraps the same
server.
