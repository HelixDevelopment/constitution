# validate_bridge.sh — HXC-159 Bridge self-validation (7 evaluable checks, honest score)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:09:59Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Re-derives, from the Bridge design corpus, the eight-check self-validation suite the corpus
advertises, and reports honestly against the **measured** layer state. The corpus ships an
aspirational "ALL 8/8 CHECKS PASSED — bridge ready" transcript; this script refuses to reproduce a
number it cannot support.

Two deliberate departures from the corpus list, both printed rather than silently applied:

- **Check 1 (SuperBridge MCP health-check) is DROPPED, not failed.** L5 was established as
  nonexistent software by two independent derivations, so a check that can never pass on any host,
  forever, is noise rather than signal. It is reported as `DROPPED` with its citation, and the
  summary line is honestly "N/7 evaluable checks", never "N/8".
- **Checks 5 and 6 are scope-narrowed.** Their oracles (`superspec status`, `superb check`) are
  Markdown slash-command prompts consumed by an LLM turn, not executables a shell validator can run
  and parse. Requiring this script to drive an LLM turn would make the check human-in-the-loop, which
  is what the fully-self-driving requirement forbids as *primary* validation. So the script verifies
  the **shell-verifiable preconditions** — command file present and well-formed, plus (check 5) the
  extension registered and enabled — and states that narrowing in its own output.

## Prerequisites

`bash`, `python3`, the `specify` CLI (or `$SPECIFY_BIN`), and `curl` for check 7 only —
opportunistically, so its absence degrades that check honestly. The consumer skill directories
(`.claude/skills`, `.kimi-code/skills`) are the same per-consumer set the probe inspects.

## Usage examples

```bash
bash scripts/extensions/validate_bridge.sh                      # fresh probe + full check run
bash scripts/extensions/validate_bridge.sh --report-file /tmp/report.json   # reuse a report
bash scripts/extensions/validate_bridge.sh --quiet               # evidence only, no narration
```

Exit `0` only when **every evaluable check** (2–8) reports PASS. Exit `1` when one fails, **and also
when a check could not run at all** — an unresolvable check is a FAIL, never a silent skip that reads
like a PASS.

## Edge cases

**The default root is a PROJECT, never a guess at the layout.** With no `--root`, the root comes from
`scripts/lib/default_scan_root.sh`: the consumer superproject when this canon is checked out as a
submodule, otherwise this canon repository itself. The previous literal "three levels above
`scripts/extensions`" assumed the submodule layout unconditionally, so a standalone canon checkout
resolved to the **workspace directory holding the repository** — no `.git`, no `.specify`, no
`.claude`, no skills — and reported a confident `0/7` against a directory containing no project
(measured 2026-12-05; the identical validator against the real consumer root reported `4/7`). A root
carrying no VCS and no project scaffolding is now also announced on stderr, so a null can never be
presented as a finding.

**A check that cannot run is a FAIL.** This is the conservative default, and it is why the exit code
alone is not a sufficient report: the per-check JSON distinguishes `FAIL` from `DROPPED` from
`PASS`, and a consumer that only reads the exit code loses that distinction.

**Check 8 searches deep enough to see the binary it is about.** The llama.cpp this repo vendors
lives at `submodules/llmctl/submodules/llama.cpp`, whose binary lands at `build/bin/rpc-server` —
seven components below the repo root. The search depth is 10 for that reason: at the original depth
of 6 the check could not reach the real path and reported "not running" for a binary that was
present and running, which is a false null rather than a finding.

**Per-check records are appended as JSONL, one object per line.** The record list is not assembled by
string-gluing bash arrays into a JSON array: multi-line command-substitution output concatenates
rather than comma-joins, which silently produced invalid JSON during this script's own integration
run and was fixed rather than papered over.

**The probe path is read from the probe's stdout** (`report written: <path>`), not from the newest
directory under `bridge_layers/`, because concurrent tracks share this checkout and a lexicographic
"latest" can pick up a sibling's in-flight directory.

## Internal behaviour

1. Resolves `--root` / `--report-file` / `$SPECIFY_BIN`; a relative `SPECIFY_BIN` is resolved against
   the caller's cwd before any step changes directory.
2. Creates `qa-results/hxc159/bridge_validate/<UTC run-id>/`, `validate.log` and `.records.jsonl`.
3. Runs the probe when no report was injected; a probe failure is fatal.
4. Emits check 1 as `DROPPED` with its citation, then checks 2–8 through `skill_loads`, the extension
   listing, the command-file precondition checks and the two host probes.
5. Assembles `validate_report.json` from the JSONL records and prints the honest N/7 summary.

## Related scripts

`probe_bridge_layers.sh` (measured layer state) · `validate_bridge_mutation_test.sh` (paired §1.1
mutation proving check 6 can fail) · `install_speckit_superpowers_bridge.sh` (the installer this
validator is the self-validation for).

## Last verified

2026-12-05.
