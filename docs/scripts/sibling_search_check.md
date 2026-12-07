# sibling_search_check.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:18:00Z |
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

`sibling_search_check.sh` is the operator-facing entry point of the DEC-20 sibling-search validator: it
takes **one** `SiblingSearchArtefact` JSON path and validates the record's own self-reported fields against
data-model.md §6.4 and the `closure-refusal.md` CR-004 rules.

It validates a *record*, not a search. It never re-runs `search_method`; the artefact says what was
searched and what came back, and this tool decides whether that record is honest. That is the
§11.4.240 producer ≠ verifier separation applied to a closure artefact: the searcher and the checker are
different programs.

The schema rules themselves live in the Python sibling `lib/sibling_search_validate.py`, which this script
invokes. The two are **one mechanism** documented twice because both are invocable; this file owns argv and
the exit-code table, the Python module owns the rules.

No `contracts/*.md` file names an exact argv shape for this tool — `tests/fixtures/sibling_search_check/README.md`
("Assumed CLI contract") plus this file's own header are the source of truth, and
`tests/test_sibling_search_check_red.sh` (T088) is the guard, driven through the shared
`triple_harness.sh` runner over the five fixtures.

## Prerequisites

- `sh` (the shebang is `#!/bin/sh`, not bash) and `python3`.
- One positional argument: the artefact path.

## Usage examples

```bash
sh scripts/fastcycle/closure/sibling_search_check.sh artefact.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The artefact satisfies the schema and the disposition rules. |
| `1` | A rule violation — one of the golden-bad classes (missing `class_statement`, missing `search_method`, or an empty `instances_found` with no proven control needle). |
| `2` | Usage error: no positional argument, or an unreadable path. |
| `3` | Refusal on an unproven null — reserved; see the honest note below. |
| `4` | `BLIND` — the file exists but cannot be parsed as an artefact. |

**Documented honestly in the script's own header:** none of T088's five fixtures exercises `2`, `3` or `4`.
Only golden-good and the negative control reach `0`, and the three golden-bad classes reach `1`. So `3` and
`4` are contract rows with **no fixture behind them yet** — treat "this exit is proven" as true only for
`0` and `1`, and do not read the absence of a `3`/`4` fixture as evidence those paths work.

## Internal behaviour

- **`sh`, not bash.** It avoids bash-only constructs on purpose; a caller that rewrites the invocation as
  `bash script.sh` gets identical behaviour, but a caller that assumes `[[ ]]` or arrays inside it will not
  find them.
- The control-needle rule is enforced *inside the artefact*, not by re-searching: `control_needle` must be
  non-empty **and** `control_needle_found` must be true before an empty `instances_found` is accepted. An
  artefact claiming "no siblings" without a proven needle is a finding (`1`), never a pass.
- `control_needle` presence alone is not enough — a needle string with the `found` flag false or absent
  still fails, which is the §11.4.273(f) "a null is not evidence" rule.

## Edge cases

- **Two positional arguments** — refused; the contract is exactly one artefact.
- **An artefact with a valid needle but a class outside the closed disposition set** — `1`, even though the
  needle proved the search ran. The two checks are independent.
- **A directory passed instead of a file** — `2` (unreadable path), not `4`.
- **A `tracked-as` line naming a malformed ticket id** — `1`, because the id is checked against the
  tracker's own `^[A-Z]{3,}-[0-9A-Za-z]+$` shape.

## Related scripts

- `lib/sibling_search_validate.py` — the schema rules this script invokes.
- `escape_classify.py` — the sibling DEC-19 validator; same refusal vocabulary, different artefact.
- `scripts/fastcycle/lib/triple_harness.sh` — the golden-good / golden-bad / negative-control runner T088
  uses.
