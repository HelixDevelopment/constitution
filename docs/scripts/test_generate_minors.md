# `test_generate_minors.py` — regression pins for N-1, N-2, N-5

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [How it works](#how-it-works)
- [Inputs](#inputs)
- [Side-effects](#side-effects)
- [Exit codes](#exit-codes)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/tests/test_generate_minors.py` keeps three deferred MINOR generator findings closed. They
were minor enough to defer and real enough to need a pin: a deferred finding with no test is a finding that
comes back.

## Caller contract

```
python3 scripts/anchors/tests/test_generate_minors.py      # no arguments, no options
```

## How it works

Each case runs the REAL `constitution_generate.py` into a hermetic temporary directory and asserts the
behaviour the finding was about. Running the real generator (rather than calling a helper) is what makes the
pin survive an internal refactor.

## Inputs

The canonical `Constitution.md`, the real generator script, and PyYAML.

## Side-effects

Temporary directories only; the real `constitution/groups/` directory and `constitution_index.yaml` are never
touched.

## Exit codes

`0` every pin held, `1` one did not.

## BLIND vs PASS

A case that cannot construct its fixture fails rather than passing vacuously, and `run_all.sh` turns any
non-zero exit into a visible failure.

## Related documents

`docs/scripts/constitution_generate.md`, `docs/scripts/test_generate_us3.md`,
`docs/scripts/run_all.md`.
