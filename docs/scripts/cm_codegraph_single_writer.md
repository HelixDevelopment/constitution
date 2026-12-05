# cm_codegraph_single_writer.sh
**Revision:** 2
**Last modified:** 2026-12-05T00:45:14Z

## Overview
The mechanical gate `CM-CODEGRAPH-SINGLE-WRITER` + `CM-CODEGRAPH-MCP-REGISTRATION-READONLY`. It asserts one
invariant with two faces: the CodeGraph index has **exactly one writer**, and **no MCP registration can start a
second one**.

* **CHECK A — writer closed set.** Every tracked script is censused for a CodeGraph WRITE invocation
  (`init` / `index` / `sync` / `reindex` / `uninit`) in every shape that has actually appeared in this tree:
  literal (`codegraph sync .`), `npx -y @colbymchenry/codegraph index`, **indirect**
  (`CG=codegraph` … `${CG} sync .`), and the python/js argv-list form (`["codegraph","index"]`).
* **CHECK B — registration read-only.** Every declared MCP surface in scope is parsed and every `codegraph`
  server entry must resolve to the read-only wrapper `scripts/codegraph/codegraph_mcp.sh`. The launch-target
  decision is delegated to `scripts/codegraph/codegraph_launch_class.py`, which resolves the real target
  (`node …/codegraph.js`, `bash -c`, npx, `env` wrappers, shell shims) rather than trusting a basename.

## Why it exists
Two recorded incidents, both measured on this repository:

* **The watcher is a writer.** Stock `codegraph serve --mcp` writes the index from a file watcher and daemonizes
  past its parent. Registered that way, it collided with an in-flight bulk `sync` — `database is locked` — and
  destroyed roughly 85 minutes of indexing progress (2026-09-25). The live host still carried that registration
  on four platforms (Claude Code, Gemini CLI, opencode, Codex CLI) until this gate was added.
* **A second writer survived a literal-only scanner.** `scripts/codegraph_sync.sh` ran `${CG} sync .` against the
  live database with no writer lock, no patched runner, no watchdog and no scope guard. Because the subcommand
  was reached through a variable, `CM-CODEGRAPH-SAFE-INDEX-PATH` (which matches a literal `codegraph init|index`)
  never saw it. The INDIRECT rule above exists because of that exact miss (§11.4.201(7): match the STRUCTURE,
  not a substring). The script is now deleted; its remaining job is `codegraph_safe.sh`.

## Prerequisites
`bash`, `python3` (stdlib only). Nothing else. No server is started and the database is never opened.

## Usage
```bash
bash scripts/gates/cm_codegraph_single_writer.sh                  # this repository
bash scripts/gates/cm_codegraph_single_writer.sh --root PATH      # another tree (repeatable)
bash scripts/gates/cm_codegraph_single_writer.sh --host-configs   # ALSO audit the LIVE agent configs
bash scripts/gates/cm_codegraph_single_writer.sh --json           # machine-readable summary
bash scripts/gates/cm_codegraph_single_writer.sh --allow PATH     # add a writer to the closed set (a recorded decision)
```

`--host-configs` never modifies anything: it reads `~/.claude.json`, `~/.claude/.mcp.json`,
`~/.pi/agent/mcp.json`, `~/.config/opencode/opencode.json[c]`, `~/.gemini/settings.json`,
`~/.codex/config.toml` and `~/.qwen/settings.json`, and names the exact edit each offending entry needs.
Changing a live host config is the operator's act, not a gate's.

## Exit codes and verdict line
`0` PASS · `1` FAIL · `2` BLIND or config error · `4` SKIP (no CodeGraph surface in scope).

The machine-readable line is always printed:

```text
CGW-VERDICT<TAB>PASS|FAIL|BLIND|SKIP<TAB>files=<n> writers_observed=<n> writers_allowed=<n>
             registration_surfaces=<n> registration_offenders=<n> registration_classifier=<launch_class|inline>
             test_class=<n> needle=<n>
```

`writers_observed=1` with `writers_allowed=1` is the closed-set proof: exactly one writer, and it is the
sanctioned one. `registration_classifier=inline` means the strong classifier was unavailable and the gate
degraded — the verdict says so rather than hiding it.

## Edge cases
* **Test fixtures are TEST-CLASS.** A write invocation under a `tests/`, `test_*` or `*_test.*` path is
  **counted and named** but does not fail the gate: fixtures are legal only in tests (§11.4.27) and they run
  against fixture copies, never a live index. The names are printed so the exemption can never hide a writer.
* **Carriers.** A line carrying `codegraph-guard: allow <reason>` (non-empty reason) is a carrier — a command
  quoted in a comment, a doc, a fixture or an assertion string — and is skipped.
* **The gate never scans itself.** Its own source contains the patterns and needle strings it looks for;
  censusing itself would let the instrument certify itself (§12.12 self-match).
* **A blind scan never reports clean.** A POSITIVE needle (a token known present) must be found and a
  NEGATIVE needle (a fabricated token) must not be; either failing gives BLIND (exit 2), never PASS.
* **`--no-watch` alone is not compliance.** A registration that runs the stock binary with `--no-watch` is
  still `stock-binary-not-wrapper`: it gets none of the wrapper's live-writer refusal, receipt-pinned runner
  verification or environment pinning.

## Internal behaviour
The census is one python pass per root. Line comments (`#`, `//`) are carriers. The writer allow-list is a set
of **realpaths**, so a symlinked or copied wrapper path cannot widen it silently. CHECK B parses JSON (with
full-line `//` comments stripped), `.toml` `[mcp_servers.*]` blocks, and both `mcp.<name>` and
`mcp.servers.<name>` JSON shapes.

## Related scripts
* `scripts/codegraph/codegraph_safe.sh` — the ONE sanctioned writer (the allow-listed entry).
* `scripts/codegraph/codegraph_mcp.sh` — the ONE sanctioned read-only MCP route.
* `scripts/codegraph/codegraph_launch_class.py` — the launch-target classifier CHECK B reuses.
* `scripts/codegraph/codegraph_guard.sh` — the lint-level twin (`CM-CODEGRAPH-SAFE-INDEX-PATH`).
* `scripts/gates/cm_codegraph_single_writer_mutation_test.sh` — the paired §1.1 mutation (12 checks).
* `scripts/codegraph/tests/test_mcp_serve_readonly_argv.sh` — the wrapper's `--no-watch` argv invariant.

## Last verified date
2026-12-05 — PASS on this repository (`writers_observed=1`, 3 registration surfaces, 0 offenders) and
FAIL as designed with `--host-configs` against the four live stock registrations; the paired mutation test
reports 12/12.
