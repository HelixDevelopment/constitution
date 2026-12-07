# test_render_keys_wiring_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T081 (SpecKit-004, plan.md T-C12 "the wiring half") is the test that closes the gap `tasks.md`'s own
HONEST DEFER note named on T081: *"no dedicated RED test gating the wiring itself."* The sibling suite
`test_render_keys_red.sh` (T062) exercises `constitution/scripts/fastcycle/docs/render_keys.py`'s own
`compute` / `check` / `store` subcommands **directly** and says so in its own module docstring; it never
wires the tool into `scripts/testing/sync_all_markdown_exports.sh`. This suite is that separate test: it
drives the **real, tracked** exporter end to end and asserts that the key it computes actually decides
whether a sibling export is regenerated.

Every scenario runs real `pandoc` and `weasyprint`, with real mtimes and real sha256 content hashes —
nothing is mocked (§11.4.27) — inside an isolated `mktemp -d` sandbox that mirrors just enough repo
layout (`scripts/testing/`, `constitution/scripts/fastcycle/docs/`, `docs/`) for the exporter's own
`REPO_ROOT` auto-detection to resolve. The tracked tree is never written to and never mtime-bumped
(§11.4.84).

## Prerequisites

- `sh` plus the real `scripts/testing/sync_all_markdown_exports.sh`,
  `constitution/scripts/fastcycle/docs/render_keys.py`, `pandoc` and `weasyprint`.
- The suite sources `tests/lib/consumer_required.sh` and calls
  `fc_require_consumer scripts/testing/sync_all_markdown_exports.sh`, so on a tree without that exporter
  it exits `77` rather than pretending to pass.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_render_keys_wiring_red.sh
```

```bash
# inside run_all.sh, which treats 77 as SKIP rather than PASS
sh scripts/fastcycle/tests/run_all.sh
```

There are no flags; the sandbox root is created per run and removed on exit.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every section (A)–(D) held — the wiring is live and load-bearing. |
| `1` | At least one section FAILed; the `== Summary: N ok / M bad ==` line names the count. |
| `77` | SKIP from `fc_require_consumer` — the consumer exporter is absent, so no verdict is possible. |

Note the asymmetry with the house C-001 table: this suite never emits `2`, `3` or `4`. `77` is the
SKIP convention shared by the whole `tests/` directory (and is why `run_all.sh` propagates `77`), not a
C-001 code.

## Internal behaviour

- **(A) control needle.** A source file is `touch`ed but left byte-identical (sha256 verified unchanged
  before and after). On the second run the exporter **skips** it, and the html/pdf/docx siblings' mtimes
  do not advance — even though mtime alone says the `.md` looks newer. This is T-C12's whole point, and
  it is the direct contrast to `test_render_keys_red.sh`'s `rk_unchanged_today/` fixture, which proves
  the same no-op is *wasteful* without the wiring.
- **(B) golden.** A real content edit (V1 → V2, sha256 provably different) still forces a genuine
  re-render of every enabled format: mtime advances and the new content is present in the regenerated
  `.html` (FR-022 — lose nothing).
- **(C) fail-safe.** With `render_keys.py` made temporarily unreachable, scenario (A) now *does*
  re-render. The gate degrades to today's mtime-only behaviour, never to a missed render, the instant
  any precondition (`python3`, `render_keys.py`, `pandoc`) is missing (§11.4.6).
- **(D) mutation sensitivity.** A mutated copy of the exporter with `render_key_is_fresh()` patched to
  unconditionally `return 0` (always "fresh", never consulting the tool) is run against scenario (B)'s
  real content change. The mutant wrongly skips the re-render, proving (B)'s assertion is genuinely
  load-bearing and not merely tolerated (§1.1).

## Edge cases

- The sandbox mirrors only the directories the exporter's `REPO_ROOT` detection walks; a real tree with
  additional export formats configured is only exercised for the three formats the sandbox enables.
- Scenario (D)'s mutant is a copy, never an edit of the tracked script; a run that leaves the mutant
  sandbox behind indicates the `rm -rf "$MUTANT_SANDBOX"` cleanup did not execute.
- `weasyprint` availability is not separately probed — its absence surfaces as scenario (B) failing to
  regenerate a PDF, which reads as a wiring failure rather than a missing tool. UNCONFIRMED: whether the
  suite distinguishes the two.

## Related scripts

- `test_render_keys_red.sh` — the direct, un-wired tests of `render_keys.py` itself; the counterpart whose
  documented gap this suite fills.
- `run_all.sh` — the runner that executes this suite and treats `77` as SKIP.
- `tests/lib/consumer_required.sh` — the `fc_require_consumer` gate that produces the `77`.
