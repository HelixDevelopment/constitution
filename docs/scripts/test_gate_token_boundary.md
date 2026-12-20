# test_gate_token_boundary.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
Pins the boundary rule of every `CM-*` tokenizer (R5-08, review of 91356a6a F3): `gate_audit.py`, `plan_struct_check.py`, `generate_status_summary.py`, and the check extractor and name lookup of `cm_no_gate_lost_on_hook_disconnect.sh`. Each case is compared with the library's own `gate_name_ere`, so a copy of the rule that drifts fails. It also holds the `./` fold cases for each root form (`$ROOT/./`, `show-toplevel)/./`, `$(pwd)/./`) and the control that `other/./` is another file (review gm_s4 F34-M).

## Prerequisites
bash, python3, grep. Scratch tree under `mktemp -d`.

## Usage examples
```bash
env HOME="$(mktemp -d)" bash scripts/fastcycle/tests/test_gate_token_boundary.sh
```
Exit 0 when every case behaves; non-zero otherwise.

## Edge cases
Locale variation (`C`, `en_US.UTF-8`) is exercised for the lookup. A tokenizer that joins a wrapped name must not reach into a following `CM-` name.

## Internal behaviour
A Python block checks the three Python tokenizers against the library; a shell block (`nolost`) builds a disposable root holding a hook and a script and runs the real gate with `--root`.

## Related scripts
[`gate_name_boundary`](gate_name_boundary.md) · [`cm_no_gate_lost_on_hook_disconnect_mutation_test`](cm_no_gate_lost_on_hook_disconnect_mutation_test.md)
