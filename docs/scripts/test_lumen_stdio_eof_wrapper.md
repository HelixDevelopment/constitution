# test_lumen_stdio_eof_wrapper.sh — tests for lumen_stdio_eof_wrapper.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Cases](#cases)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Live cases run the real lumen binary through the wrapper, once for each distinct binary found (the
`PATH` one and the newest plugin-cache one). A `BINARY` line records path, sha256 and version
(§11.4.289(D)). Gate-logic cases use stub binaries and prove only the wrapper's decisions; their
output lines are tagged `[gate-logic]` and the summary reports `live=N gate_logic=M`.

## Cases

| Case | Kind | Asserts |
| --- | --- | --- |
| T05 | live | bare lumen exits 1 with the EOF line on an immediate close (defect reproduced; retried up to 40 times, it is a race) |
| T01 | live | through the wrapper: exit 0, stderr line passed through, stdout 0 bytes |
| T06 | live | answered session: exit 0, stdout has the result, stderr empty |
| T02 | live | `--bogus`: exit 1 preserved, stderr passed through |
| T03 | live | lumen killed by SIGKILL stays non-zero (137) |
| T08 / T09 / T11 | live | SIGTERM / SIGHUP / SIGINT to the wrapper: lumen gone, exit 143 / 129 / 130, scratch removed |
| T12 | live | SIGKILL of the wrapper stops lumen (pdeathsig) and leaves nothing; SKIP without setpriv |
| T04 | gate-logic | missing binary / a directory -> 4 |
| T07 | gate-logic | exit decision table (exact, unexpected EOF, suffix, rc 2, no stderr, two Error lines) |
| T10 | gate-logic | 200 runs on one contended core all exit 0 (tee wait) |
| T13 | gate-logic | forwarded TERM returns the child's own status (7) |
| T14 | gate-logic | two concurrent wrappers both succeed |
| T15 | gate-logic | unusable `$TMPDIR` -> exit 6 |
| T16 | gate-logic | 200 TERMs 5-40 ms after spawn: no hang, rc 143, no leaked process or scratch dir |

## Usage

```bash
bash scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh                  # all cases (about 3 minutes)
bash scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh --mutation-check # 13 mutants, each must be killed
```

No lumen binary: prints `SKIP reason=topology_unsupported` and exits 77.

## Edge cases

* The test starts the wrapper from an async subshell that resets INT/QUIT, which a real client does not need.
* Every process the test starts is tracked and killed on exit; anything still holding a descriptor under the scratch tree is stopped too.

## Related scripts

* `scripts/lumen/lumen_stdio_eof_wrapper.sh` — the script under test.

## Last verified

2026-12-07.
