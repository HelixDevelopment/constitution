# Agent Extensions Manual — installed Pi extensions, their management class, and the surfaces around them

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:08:35Z |
| Status | active |
| Status summary | Reference for the exhaustive Pi-extension inventory this repository now maintains: the two host surfaces (extension directory, registered packages), the three management classes, the capability × platform reachability matrix, the gate that enforces them, and the operator apply commands for the debts they expose. |
| Authority | §11.4.228(A)(4)/(D) (per-platform compatibility declaration + catalogue + auto-wiring), §11.4.280 (honest per-platform gaps), §11.4.201 (a guard asserts the real condition), §11.4.289 (live, no stubs). The constitution wins where this manual and it disagree. |
| Scope | Universal (§11.4.17). Every path below is consumer-owned DATA (§11.4.35). |
| Issues | none |
| Issues summary | — |
| Fixed | SC-08 dead `relinked=` counter (now increments; paired mutation kills the pre-fix mapping) |
| Fixed summary | — |
| Continuation | — |

## Table of contents

- [Why an inventory at all](#why-an-inventory-at-all)
- [Surface 1 — the Pi extension directory](#surface-1--the-pi-extension-directory)
- [Surface 2 — the registered packages](#surface-2--the-registered-packages)
- [Surface 3 — capability × platform reachability](#surface-3--capability--platform-reachability)
- [The gate](#the-gate)
- [Operator apply commands (the outstanding debts)](#operator-apply-commands-the-outstanding-debts)
- [Troubleshooting](#troubleshooting)

## Why an inventory at all

Three measured failures motivated it, all of the same shape: **a surface nobody
inventoried is a surface that drifts**.

| Was | Measured on 2026-12-05 | Now |
| --- | --- | --- |
| `~/.pi/agent/extensions/` held 4 entries; 2 were ours | `rtk.ts` (a real file written by the `rtk` CLI) and `pi-model-customize.json` (config data for a registered package) had no declaration anywhere | declared `external-file` / `external-config-data` with owner + reason; an undeclared entry FAILs the gate |
| two delegation implementations loaded at once | `pi-subagents` 0.90.0 **and** `@tintinweb/pi-subagents` 0.26.3 both registered and loaded (audit SC-11) | one `authoritative`, one `superseded-by:` with a ticket; the gate reports PENDING (never PASS) until the removal lands |
| the Lumen/CodeGraph/Jev matrix was prose | no seam re-verified it (audit SC-07) | a DATA matrix with a machine-checkable mechanism per `REACHABLE` cell |

## Surface 1 — the Pi extension directory

Path: `~/.pi/agent/extensions/`. Pi loads `*.ts` / `*.js` files there, plus an
`index.ts` directory. Every entry carries exactly one class, declared in
`scripts/agent_extensions/host_pi_extensions.tsv`:

| Class | Meaning | What the gate requires |
| --- | --- | --- |
| `managed-symlink` | OUR extension: the installer owns this entry | a symlink resolving to the canonical source named by its `extensions.tsv` row; the entry name must equal `basename(source)` |
| `external-file` | a third-party extension MODULE installed by another tool | a regular file (not a symlink) with `ref` = owner and a non-empty reason |
| `external-config-data` | a data/config file a registered package reads; **not** an extension module | a regular file with owner + reason |

Anything else in that directory is unexplained, and unexplained is a FAIL. That
is the whole point: silence about an entry is how an installer ends up either
refusing to manage it or clobbering it.

Naming: the installer links `pi-extension` rows under
`basename(<canonical source>)` (`pi-constitution.ts`), never under the extension
id — Pi only discovers `*.ts` / `*.js` names.

## Surface 2 — the registered packages

Path: `~/.pi/agent/settings.json`, key `packages`. This is the surface the `pi`
CLI owns (`pi install` / `pi remove`); it is NOT a symlink surface and this
repository must never edit it. Every registered source is declared in
`scripts/agent_extensions/host_pi_packages.tsv` with:

| Column | Values |
| --- | --- |
| `source` | the `packages` entry verbatim (`npm:<name>` or a path) |
| `capability` | a capability name when EVIDENCED, else `-` (**not assessed**, never "none") |
| `role` | `external` \| `authoritative` \| `superseded-by:<source>` |
| `removal_ticket` | the tracked item for an owed removal, else `-` |
| `reason` | why it is here / why it is superseded |

A capability may have at most ONE live `authoritative` implementation. A second
live implementation is a duplicate: with a recorded decision + ticket it is
PENDING (exit 5), without one it is FAIL (exit 1). A `-` capability is not
guessed — `-` means nobody has evidenced what that package provides, so it cannot
participate in duplicate detection, and the manual says so rather than implying
the surface is fully classified.

## Surface 3 — capability × platform reachability

Path: `scripts/agent_extensions/capabilities.tsv`, one row per
`capability × platform`. Status is a closed set:

- `REACHABLE` — every declared check must resolve on the live host, else the cell
  is an over-claim and the gate FAILs. Check kinds: `json-key:<file>:<dotted>`,
  `json-arr:<file>:<dotted>=<value>`, `pkg:<packages entry>`, `ext:<entry>`,
  `file:<path>`.
- `UNREACHABLE` — measured absent; the evidence column says what was read.
- `UNKNOWN` — honestly undetermined; never read as reachable.

Non-`REACHABLE` rows are printed as `GAP` lines in every run. That is the
§11.4.280 discipline: a capability a platform cannot deliver is reported, not
papered over.

## The gate

`bash scripts/gates/cm_agent_extension_surface_complete.sh` — exit `0` PASS,
`1` FAIL, `2` config error, `5` PENDING, `4` BLIND. Full contract in
[`docs/scripts/cm_agent_extension_surface_complete.md`](../scripts/cm_agent_extension_surface_complete.md).
It runs from `scripts/post_update_hook.sh` on every constitution pull.

Tests: `tests/extensions/test_agent_extension_surface.sh` (42 assertions) and its
paired §1.1 mutation `scripts/gates/cm_agent_extension_surface_complete_mutation_test.sh`
(7 mutants, one per invariant).

## Operator apply commands (the outstanding debts)

These are LIVE-host actions. They are recorded, not performed by the repository's
automation, and the gate keeps reporting PENDING/`GAP` until each is done.

```bash
# SC-11: keep exactly one delegation implementation (the declared authoritative one)
pi remove npm:@tintinweb/pi-subagents
# then: the A5 PENDING turns into PASS. Re-run the gate to confirm.
bash scripts/gates/cm_agent_extension_surface_complete.sh

# SC-07 residual gaps (each cell is UNREACHABLE today; add the mechanism the
# platform actually loads, then re-run the gate so the cell can be re-graded):
claude mcp add lumen -- <lumen-mcp-command>     # Lumen is unreachable from Claude Code
# opencode: add a `codegraph` and a `lumen` entry to the mcp map of
#   ~/.config/opencode/opencode.json (the file its loader reads), then re-run.
# Gemini / Qwen: only add a cell once a verified mechanism exists for that platform;
#   an invented mechanism is a §11.4.280 violation.
```

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `FAIL A1 unexplained entry 'x'` | a tool installed an extension this repository does not know | declare it in `host_pi_extensions.tsv` with its class, owner and a reason |
| `FAIL A2 copy-vs-symlink DRIFT` | a managed entry is a real file (someone copied it) | delete it, re-run `install_agent_extensions.sh --scope user --non-interactive` |
| `FAIL A2 … resolves to 'x' but the canonical source is 'y'` | the link points at another checkout, or at the wrong extension | re-run the installer; if you are running the gate from a worktree, pass `--root` = the checkout the links point at |
| `WARN A2 … declared managed-symlink but absent` | the installer has not run on this host yet | run it (see the guide) |
| `FAIL A4 undeclared package 'npm:x'` | a new package was installed | add its row (the FAIL line shows the exact column shape) |
| `FAIL A6 … claims REACHABLE but: …(absent)` | the matrix claims a mechanism that is no longer there | restore the mechanism, or re-grade the cell with evidence |
| `exit 4 BLIND` | no Pi on this host | nothing to check; the gate refuses to call that clean |
| `python3 absent` WARN | the JSON sections cannot run | install `python3`; the gate will not call them clean in the meantime |
