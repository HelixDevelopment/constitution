# limit_class.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:13:00Z |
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

`limit_class.py` classifies a **limit-caused agent kill** from the verbatim raw signal text, into a closed
four-member class set (research.md DEC-14 + AR-005).

It receives only the raw signal string via `--signal` — no structured `http_status`, `retry_after_seconds` or
`reset_named` fields — because the contract's fixed invocation carries none. Every classification decision is
therefore made by parsing that text alone, exactly as a real `crashed`-kill note in
`docs/requests/agent_registry.jsonl` would be parsed downstream.

Plan task T-B06 (T135); FR-016. Contract: `agent-registry-and-handoff.md` AR-005. RED test: T127, whose
`fixtures/limit_class/README.md` restates the rule with provenance discipline. Unlike the context-layer tools,
this one has a real contract file — but that file also lives in the spec-004 project, not here.

## Prerequisites

- `python3`; one `--signal` string.

## Usage examples

```bash
python3 scripts/fastcycle/orchestration/limit_class.py \
  --signal "429 rate_limit_error: retry-after: 42" --out class.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Classified into one of the three named classes. |
| `1` | The signal did not structurally match any named class — class `other` is emitted **with the raw signal**. |

Exit `1` is a signal about **parseability, not failure**: the tool never refuses to classify. It always emits a
class; `1` says the class is `other` because the text did not match a known shape. A caller that treats `1` as
"kill reason unknown, retry" is doing the right thing; a caller that treats it as "tool broken" will page
someone for a log line that simply had unfamiliar wording.

## Internal behaviour

- **`cap` wins over `rate-limited`.** A signal carrying both cap wording and a retry-after value is classified
  `cap`, not `rate-limited` — a deliberate precedence, because acting on a cap as if it were a transient rate
  limit produces exactly the retry-into-the-cap loop the classification exists to prevent.
- **"Prompt too long" wording is kept out of every 429 class**, so a context-length error is never mistaken for
  a quota and vice versa.
- The raw signal is emitted with the class, so a downstream consumer can audit the wording that produced the
  class rather than trusting the label.

## Edge cases

- **An empty `--signal`** is unparseable → `other` with exit `1`.
- **A signal containing a retry-after but no limit wording** is `other`; the value alone does not imply a class.
- **Two class wordings in one string** resolve by the documented precedence, deterministically.
- **Case differs from the fixtures** — the rule is structural matching, so casing variants that the fixtures do
  not exercise may land in `other`. That is honest (`1`), and the fix is to widen the fixture set, not to guess.

## Related scripts

- `scripts/fastcycle/orchestration/heartbeat.sh` — the hung-versus-progressing question; this tool answers the
  *why* of a kill, that one answers *is it alive*.
- `scripts/hooks/agent_registry_writer.sh` — the registry whose `crashed` notes carry these signals.
- `custody_sweep.py` — the sibling orchestration tool for status custody.
