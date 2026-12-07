# prove_mcp_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:42:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/mcp/prove_mcp_mutations.sh` (105 lines).
Tests under test: the label-sync MCP server (`mcp/label-mcp/server.go`).

## Overview

The §1.1 / §11.4.115 paired-mutation proof for the label-sync **MCP server**. It copies the Go module
to a scratch dir, applies one deliberate defect at a time to `mcp/label-mcp/server.go`, and requires
the server's own tests to FAIL for each mutant.

## Prerequisites

- `bash`, `go`.
- A buildable module (the copy must include `go.mod` / `go.sum` siblings).

## Usage

```sh
bash scripts/label-sync/mcp/prove_mcp_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| `1` | at least one mutant survived |

"A mutant that the tests do not kill means a [gap]" — the header states the conclusion for you, so a
survivor is a finding, not a flake.

## Edge cases

- **A Go build failure is not a kill.** If a mutant makes the code not compile, the test binary never
  runs, and a naive runner scores that as "tests failed ⇒ killed". That is a false kill: it proves the
  compiler caught the defect, not the tests. The runner must distinguish a build error from a test
  failure.
- **The copy must include the module context.** A `server.go` copied without `go.mod` fails to build
  for every mutant, which reads as 100 % kills.
- Network access is not needed and must not be used: `go test` over a copied module resolves from the
  module cache. A mutant that changes an import would trigger a fetch — treat that as an environment
  problem, not a kill.
- Long-running: Go builds are slow relative to the shell suites; the runner applies one mutant per
  copy so the cache can be reused where possible.

## Internal behaviour

Create a scratch module copy → for each mutant: apply the literal change, `go test` the server
package, classify the outcome (build error / test failure / pass), record, restore → summarise.

## Related scripts

- [`prove_hook_mutations`](prove_hook_mutations.md) — the shell-stream proof.
- [`prove_adapter_mutations`](prove_adapter_mutations.md) — the adapters' proof.
- [`hook_mutants`](hook_mutants.md) — the literal-mutant design this family follows.

## Last verified date

2026-12-05 — header purpose, the copy rule and the build-vs-test-failure distinction read at this
revision. Not executed.
