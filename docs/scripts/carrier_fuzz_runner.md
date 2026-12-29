# tests/context/carrier_fuzz_runner.py (WP5b structural fix)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Driver of the interrupt fuzz. It loads `scripts/context/carrier_generate.py` as a module and wraps the file-system operations (`os.replace`, `os.rename`, `os.unlink`, `os.symlink`, `os.mkdir`, `os.rmdir`, `os.link`, a creating `os.open`, the `renameat2` call, optionally `os.write`). After the K-th counted operation it delivers a real signal to its own process; with `FUZZ_COUNT_FILE` it writes the number of operations instead. `FUZZ_ENOSPC_BYTES` makes every write fail with ENOSPC after that many bytes. `FUZZ_EDIT_AT=K` with `FUZZ_EDIT_FILE=P` appends a marker line to P right after the K-th counted operation (an editor saving at that moment), before any signal of the same operation. `fsync`, `fchmod` and `chmod` are not counted; writes are hit only with `FUZZ_MIDWRITE=1`. The tool's own code runs unmodified.

## Prerequisites

`python3` (run with `-I`), the tool and a throwaway scratch tree.

## Usage examples

```bash
FUZZ_KILL_AT=7 FUZZ_SIGNAL=KILL python3 -I tests/context/carrier_fuzz_runner.py scripts/context/carrier_generate.py --root SCRATCH --form cards --carrier all --write
FUZZ_COUNT_FILE=/path/count python3 -I tests/context/carrier_fuzz_runner.py scripts/context/carrier_generate.py --root SCRATCH --check --form full --carrier all
```

## Exit codes

The tool's exit status; a delivered signal kills the process (128+n from a shell).

## Edge cases

Variables: `FUZZ_KILL_AT`, `FUZZ_SIGNAL` (KILL, TERM, INT, HUP), `FUZZ_MIDWRITE=1`, `FUZZ_COUNT_FILE`, `FUZZ_ENOSPC_BYTES`. Use only on scratch trees.

## Related scripts

`tests/context/test_carrier_generate_interrupt.sh`, `docs/scripts/carrier_generate.md`.

## Last verified

2026-12-27: used by the recorded fuzz run in `docs/qa/ctx_wp5b/`.
