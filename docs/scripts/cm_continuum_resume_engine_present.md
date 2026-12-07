# cm_continuum_resume_engine_present.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-CONTINUUM-RESUME-ENGINE-PRESENT` for **§11.4.207** — the instant multi-stream resume engine.

§11.4.207 requires the continuum engine to be present as a **depth-1 reusable-engine submodule** under
`constitution/submodules/continuum/`, per the §11.4.28(C) carve-out, carrying **zero project literals** and
declaring **zero own-org dependencies**. This gate asserts that against a given constitution-submodule root,
split deliberately into a structural half and a best-effort runtime half.

**Structural (always enforced, fixture-mutation-tested):**

| Id | Asserts |
| --- | --- |
| (a) | The engine directory exists at `<root>/submodules/continuum`. |
| (b) | It carries a real `go.mod` with a `module ` declaration. |
| (c) | It carries `helix-deps.yaml` declaring `deps: []` — zero own-org dependencies (§11.4.31 / §11.4.28(C)). |
| (d) | It carries **zero project-specific literals** — a closed denylist of project names, hardware vendor names and absolute project mount paths — across its tracked `*.go` / `*.md` / `*.yaml` files (§11.4.6 / §11.4.177). |

**Runtime (best-effort, honest SKIP when infeasible, §11.4.3):**

| Id | Asserts |
| --- | --- |
| (e) | If there is at least one `*_test.go` **and** `go` is on `PATH`: `go test -race ./...` inside the engine exits 0 — the race-clean claim. |
| (f) | If `cmd/continuum` exists **and** `go` is on `PATH`: `go run ./cmd/continuum selfcheck` prints all three of `good=PASS`, `bad=FAIL`, `negctrl=PASS` — the self-validating-oracle proof (§11.4.107(10)). |

## Prerequisites
- `bash`, `grep`, `find`.
- A constitution root containing `submodules/continuum/`.
- For (e)/(f) only: the Go toolchain on `PATH`. Absent, those checks SKIP honestly rather than failing.

## Usage examples
```bash
# the pre-build invocation; root = two levels above the gate
bash scripts/gates/cm_continuum_resume_engine_present.sh

# explicit constitution root (how the mutation test points at a fixture)
bash scripts/gates/cm_continuum_resume_engine_present.sh --root /path/to/constitution

# PASS lines only
bash scripts/gates/cm_continuum_resume_engine_present.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `-h|--help`. No other flags; there is no way to skip a structural check.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every structural check passes (runtime checks PASS **or** honestly SKIP). |
| `1` | A structural check FAILed, **or** a runtime check actually ran and FAILed. |
| `2` | Environment error — the constitution root was not found. |

There is no dedicated BLIND code, and the reason is worth stating: the structural preconditions *are* the
assertion. A missing `submodules/continuum/` directory is the defect §11.4.207 names, so it FAILs (1) rather
than reporting BLIND. **Exit 2 means you pointed the gate at a path that is not a constitution checkout** —
a usage-class error, not an unreadable instrument. The BLIND-like case here is a **SKIP** of (e)/(f), which is
reported on the `⚠️  SKIP` line and never fails the gate by itself — a SKIP is not a PASS.

## Edge cases
- **SKIP of (e)/(f) is honest, not benign.** "go toolchain absent or no `*_test.go` files found" and "no
  `cmd/continuum/main.go`" both mean the race-clean and self-validating-oracle claims are **unproven on this
  host**. Read the SKIP line, not the exit 0.
- **The mutation test only exercises the structural half (1).** That is deliberate: structural invariants are
  the ones a throwaway fixture can prove or disprove hermetically. The runtime half needs a real Go toolchain,
  so a mutation test over it would test the host, not the gate.
- **Literal denylist is closed, not exhaustive.** It names obviously project-particular tokens — project
  names, hardware vendor names, absolute mount paths. A project literal outside that list escapes detection;
  the gate's honest boundary says so, and §11.4.177 review remains the broader net.
- **`deps: []` is asserted literally.** A dependency entry that happens to be third-party still fails the
  carve-out as written; the carve-out permits third-party nesting only where the constitution's own text
  allows it.
- **Read-only.** The gate inspects tracked files and may run `go test` / `go run`, which write only into Go's
  own cache.

## Internal behaviour
Argument parse → resolve `root` → guard `-d "$root"` (exit 2) → structural checks (a)–(d), each printing a
PASS or FAIL line → runtime checks (e)–(f), each printing PASS, FAIL or an honest `⚠️  SKIP ...` → final
summary. `warn()` is used for SKIPs so they are visible even under `--quiet`, while PASS lines are suppressed.

## Related scripts
- `constitution/submodules/continuum/` — the engine the gate audits.
- `scripts/gates/cm_continuum_resume_engine_present_mutation_test.sh` — the paired §1.1 mutation test over the
  structural invariants; it builds a fixture constitution root, deletes each structural element in turn, and
  proves the gate refuses.

## Last verified
2026-12-04 — the structural/runtime split, honest-SKIP behaviour, flags and exit contract read from
`scripts/gates/cm_continuum_resume_engine_present.sh` (194 lines) in this worktree.
