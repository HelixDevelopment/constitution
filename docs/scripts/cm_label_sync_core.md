# cm_label_sync_core.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:50:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts the **§11.4.182** label + real-time-sync **CORE** (`scripts/label-sync/`) is present, documented and
genuinely working — structurally always, and behaviourally unless `--structural-only` is given.

**Structural checks (always; fixture-mutation-tested):**
- `scripts/label-sync/go.mod` declares a module;
- `cmd/labelctl/main.go` and `cmd/label-busd/main.go` exist;
- `internal/{state,bus,label,model}` each carry a `*.go` file;
- `scripts/label-sync/labelctl.sh` exists, is executable, and carries a §11.4.18 header (Purpose / Usage / Exit);
- `docs/label-sync/CONTRACT.md` + `README.md` exist, and CONTRACT names the load-bearing tokens
  `events.jsonl snapshot.json active.json seq follow_active alias_switch 11.4.182`;
- `scripts/label-sync/prove_mutations.sh` exists.

**Runtime checks (skipped ONLY with an explicit `--structural-only`):**
- `go test -race ./...` inside `scripts/label-sync` exits 0;
- an end-to-end smoke in a **temp state dir**: register a follower, switch the alias, and the entity's label must show
  the **new** alias; a child of a **pinned** session (`claude3`) must keep `claude3` across the switch (derived
  binding, CONTRACT §4); an ESC/OSC-laden branch must print with **no control byte**; `verify` must exit 0.

Anchor: §11.4.182 (the label must be always up to date, in real time and in sync).

## Prerequisites
- `bash`, `grep`, `mktemp`, and **`go`** for the runtime checks.
- A constitution root (default: two directories above this script).
- The temp state dir used by the smoke is created and removed by the gate; no repository file is written.

## Usage examples
```bash
# full check (structural + runtime)
bash scripts/gates/cm_label_sync_core.sh

# structural only, when `go` is unavailable or the runtime leg is out of scope
bash scripts/gates/cm_label_sync_core.sh --structural-only
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every applicable check holds. |
| `1` | FAIL — a structural or runtime check failed. |
| `2` | Cannot determine — with `go` absent the runtime leg cannot run; the gate exits `2`, **never** a PASS. |

## Edge cases
- **`go` absent** → exit `2`, never a PASS. An unexecuted runtime leg has demonstrated nothing; use
  `--structural-only` if you explicitly want the structural verdict alone.
- **`--structural-only` skips the runtime leg only.** The structural checks always run — the flag is not a skip-everything
  switch.
- **The pinned-session clause is the interesting one.** A child of a pinned session (`claude3`) must keep `claude3`
  across an alias switch; a label that simply mirrors the global alias would fail here, which is what makes the
  derived-binding contract (§4) testable.
- **Control-byte hygiene** is asserted by the ESC/OSC branch: a branch name carrying terminal control bytes must print
  with no control byte, so a label cannot smuggle escape sequences into a terminal.
- **Honest boundary (§11.4.6):** the smoke proves the core's own documented behaviour end-to-end in a temp state dir;
  it does not prove every downstream consumer renders the label correctly.

## Internal behaviour
1. Resolves the root; runs the structural file/executable/header/contract-token checks.
2. Unless `--structural-only`, requires `go`; absent ⇒ exit `2`.
3. Runs `go test -race ./...` inside `scripts/label-sync`.
4. Creates a temp state dir, registers a follower, switches the alias and asserts the label shows the new alias.
5. Asserts the pinned-session child keeps its pin; asserts ESC/OSC branches print control-byte-free; runs `verify`.
6. Prints the verdict.

## Paired mutation
`scripts/gates/cm_label_sync_core_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. It removes a structural element (a `cmd/*/main.go`, a CONTRACT token, the `labelctl.sh` header) and breaks
the derived-binding behaviour, requiring each to flip the gate — proving the structural checks are not a directory
listing and the runtime checklist is load-bearing.

## Related scripts
- `scripts/label-sync/` — the core under test (`labelctl.sh`, Go module, `prove_mutations.sh`).
- `docs/label-sync/CONTRACT.md`, `docs/label-sync/README.md` — the contract whose tokens are asserted.
- `cm_label_sync_adapters.sh`, `cm_label_sync_hooks.sh`, `cm_label_sync_mcp.sh`, `cm_label_sync_render.sh`,
  `cm_track_branch_label.sh` — the sibling §11.4.182 gates.
- `Constitution.md` §11.4.182, §11.4.18, §11.4.229 — the anchors.

## Last verified
2026-12-04T19:50:30Z — `bash scripts/gates/cm_label_sync_core.sh` → exit `0`:

```text
✅ CM-LABEL-SYNC-CORE: PASS — label-sync CORE present, documented and working
```
