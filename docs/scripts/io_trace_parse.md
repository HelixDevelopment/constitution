# io_trace_parse.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:07:00Z |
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

`io_trace_parse.py` turns a raw `strace -f -e trace=openat,stat,newfstatat,lstat,execve,chdir -o <log>` log
into `{"reads":[...],"writes":[...]}` for one gate. It is the parser behind `gates/io_trace.sh`'s `do_trace()`,
invoked only from there.

Two details make it worth its own guide, both of them round-hardened (T085 Round 1, I5) after live
reproduction:

1. The pre-remediation parser **dropped every syscall with a negative return code**, so a gate branching on an
   *absent* file (`[ -f marker ] && exit 1`) never listed `marker` as an observed input — creating that file
   flipped the gate's outcome with no corresponding change ever detected in its recorded input set. Absent-file
   probes now count as reads.
2. A relative path was recorded **bare**, so after a `cd sub`, `rel.txt` and another gate's `rel.txt` in a
   different directory were indistinguishable. Paths now carry cwd context.

And one measured fact that shapes the syscall list: on this glibc/kernel combination `[ -f "$path" ]` in POSIX
`sh` compiles to **`newfstatat`**, never plain `stat` — confirmed by a real probe before the parser was
written, per §11.4.201(7)(c) ("the path is part of the instrument").

## Prerequisites

- `python3`; one positional argument: the strace log path.

## Usage examples

```bash
python3 scripts/fastcycle/gates/lib/io_trace_parse.py /tmp/trace.log
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A reads/writes document was printed. |
| `2` | Usage error: wrong argument count, or an unreadable log. |

There is no verdict in this tool, so `1` and `4` are unused: it either parses a log or fails to read it.

## Internal behaviour

- **`chdir` is traced on purpose.** Without it there is no way to interpret a relative path, and that is exactly
  the defect class the I5 remediation closed.
- **`execve` is traced** so a gate that shells out to another tool records the tool as an observed dependency —
  otherwise a gate whose behaviour changes with a downstream binary's version looks static.
- **Negative-return syscalls are kept**, which is what turns an absence probe into an input.
- Reads and writes are separated by the syscall's mode, so a gate that opens a file for writing records a
  write, not a read.

## Edge cases

- **A log from a different syscall set** (for example without `newfstatat`) parses, but absence probes vanish
  silently — always trace with the documented `-e trace=` list.
- **A path containing spaces or escaped characters** is handled as raw bytes from the log; strace's own quoting
  rules apply.
- **An empty log** yields empty sets, which downstream reads as "this gate touches nothing" — the riskiest
  possible answer, and the reason `build_map` marks such gates.
- **`chdir` to a directory that no longer exists** still attributes subsequent relative reads to it, because the
  log is replay-only.

## Related scripts

- `scripts/fastcycle/gates/io_trace.sh` — the only caller; `do_trace()` and the map's consumers.
- `io_trace_build_map.py` — persists these sets per gate.
- `gate_runner_shard.py` — uses the resulting `reads`/`writes` for dependency-aware sharding.
