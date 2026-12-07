# cm_code_index_agent_accessible.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The `CM-CODE-INDEX-AGENT-ACCESSIBLE` gate for **§11.4.275(A)**. That anchor requires every code index the
project maintains to be reachable by **every agent and every dispatched subagent** through a server definition
they can actually resolve. It names one failure shape outright — *"a config that ENABLES a server nothing
DECLARES is a violation"* — and the complementary one is just as fatal: a definition that exists but names a
file a fresh clone does not have.

The gate checks the two shapes that are decidable in a hermetic pre-build, without launching any model session:

| Reason code | Condition |
| --- | --- |
| `DANGLING_DEFINITION` | a declared server's `args` name a script path that does not exist under the project root |
| `EMPTY_TARGET` | the named script exists but is zero-length |
| `UNTRACKED_TARGET` | the named script is not tracked — a fresh clone has no such file, so the server is unresolvable there |
| `ENABLED_BUT_UNDECLARED` | `opencode.json` / `.claude/settings.json` enables or defines a server name the committed `.mcp.json` does not declare |

## Prerequisites
- `bash`, `git`, and `python3` (JSON is parsed with a real parser; a shell regex over JSON is the
  §11.4.201(7)(c) "the path is part of the instrument" footgun this gate refuses).
- The project root must be a git work-tree — only *tracked* files count as resolvable.

## Usage examples
```bash
# default root: the git work-tree enclosing this script; default mcp config: .mcp.json
scripts/gates/cm_code_index_agent_accessible.sh

# explicit root and an extra secondary agent config
scripts/gates/cm_code_index_agent_accessible.sh --root /path/to/project \
    --mcp-config .mcp.json --extra-config .cursor/mcp.json

scripts/gates/cm_code_index_agent_accessible.sh --verbose
```

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | PASS — every declared server resolves to a tracked, non-empty, in-repo target, and no config enables an undeclared name |
| 1 | FAIL — at least one dangling/untracked/empty target, or an enabled-but-undeclared name |
| 2 | BLIND — unusable root, missing `python3`, unparseable JSON, or a failed control needle |
| 3 | SKIP — no committed mcp config and no secondary agent config: nothing was declared to check |

`VERDICT:` is the machine-readable final line; callers parse it (or the exit code) and never the prose.

## Edge cases
- **`${CLAUDE_PROJECT_DIR:-.}/` indirection** — stripped before resolution, because that is the form the agent
  actually resolves; any other arg containing a `/` and ending `.sh`/`.py` is treated as a script path.
- **A server whose command carries no in-repo script path** (for example a published binary) is `OK` with
  `nothing to resolve in-repo` — the gate does not invent a target that the definition does not name.
- **Conditional forms** — `enableAllProjectMcpServers: true` is not expanded into name comparisons; only
  explicitly named servers are cross-checked.
- **Unparseable JSON is BLIND, never an empty read.** A parser that cannot see is not evidence of absence
  (§11.4.201(7)(b)); the same discipline the control needles enforce is repeated for the parser status itself.

## Internal behaviour
1. Two control needles run FIRST: the server-map extractor must see `__needle_server__` in a fixture it is
   known to contain, and the string-list extractor must see the same name in a fixture list. Either failing
   is BLIND — an absence reported by a blind instrument is a FALSE-NULL, not a finding.
2. The committed config's servers are enumerated; each script-ish arg is resolved, checked for existence,
   non-emptiness and tracked-ness.
3. Each secondary agent config's server names (`mcp` map, `mcpServers` map, `enabledMcpjsonServers` list) are
   compared against the declared set; a name only the secondary config knows is `ENABLED_BUT_UNDECLARED`.
4. The summary and verdict are emitted.

## Honest boundary
The gate proves the *definition* resolves and the *name set* is consistent. It does **not** prove a running
agent can call the tool: §11.4.275(A)'s unforgeable challenge — a real tool call returning an index-only fact
from a genuinely dispatched subagent — cannot run in a hermetic pre-build and stays owed to the session-level
harness. A PASS here must never be read as "the index answered".

## Related scripts
- `cm_code_index_agent_accessible_mutation_test.sh` — the paired §1.1 mutation test (8 sub-cases).
- `scripts/gates/cm_covenant_114_275_propagation.sh` — the §11.4.275 propagation gate.
- `scripts/codegraph/codegraph_mcp.sh`, `scripts/lumen/lumen_mcp.sh` — the servers this repository declares.

## Last verified date
2026-12-07 — gate PASS on this repository (2 declared servers, both `present+nonempty+tracked`); mutation test
8/8 sub-cases as required.
