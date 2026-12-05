# gate_env_census.py — the static census of ambient environment reads in gate scripts

**Revision:** 1
**Last modified:** 2026-12-05T05:49:00Z

## Overview

A Python instrument (`scripts/gates/lib/gate_env_census.py`) that performs a **static census of ambient
environment reads** in gate scripts (§11.4.201(6)–(8)).

The invariant: **a gate verdict must not be changeable by a stray environment variable.** The census lists,
per gate file, every variable the file **READS but never ASSIGNS** — an "ambient read", whose value can only
come from the environment — plus every explicit environment read.

## Forms covered

**Shell text outside single quotes and outside quoted heredoc bodies:**

```text
$NAME  ${NAME}  ${NAME:-x}  ${NAME-x}  ${NAME:=x}  ${NAME=x}  ${NAME:+x}  ${NAME:?x}
${#NAME}  ${NAME[..]}  [ -n "$NAME" ]  printenv NAME  [[ -v NAME ]]  declare -p NAME
```

`${!NAME}` is reported as **INDIRECT** — the census cannot resolve it, and that is a finding, not a skip.

**Everywhere, including inside embedded programs:**

```text
os.environ["N"]  os.environ.get("N")  os.getenv("N")  environ["N"]  ENVIRON["N"]
$ENV{N}  env.N  $ENV.N  process.env.N  process.env["N"]
```

A python alias (`from os import environ as E`, `E = os.environ`, `import os as o`) is followed, so aliasing
does not escape the census.

## Consumed by

`cm_gate_env_reads_allowlisted.sh` (`CM-GATE-ENV-READS-ALLOWLISTED`), and its mutation test — which mutates
**this instrument** as well as the gate, because a census that has gone blind reports "clean". That mutation
test's `M7`–`M12` mutants exist specifically to make the instrument's blindness observable:

- `M7` census stops reporting plain ambient reads (the **needle** must catch it);
- `M8` unresolved source statements ignored;
- `M9` bare `export`/`declare -x`/`readonly` treated as an assignment;
- `M10` source closure not followed;
- `M11` python `os.environ` **INDIRECT** reads dropped;
- `M12` jq `env` **INDIRECT** reads dropped.

## What a wrong result means

1. **A census that reports zero reads** — a gate tree with no ambient reads and a blind census look identical.
  The consumer gate reports `BLIND 2` for a zero-read tree precisely for this reason.
2. **`${!NAME}` silently skipped** — an indirect read is exactly how an ambient variable escapes a static
   census, so it must surface as a finding.
3. **Aliased python imports missed** — `from os import environ as E` is the cheapest evasion, and the census
   follows it deliberately.

## Related scripts

- `scripts/gates/cm_gate_env_reads_allowlisted.sh`, `cm_gate_env_reads_allowlisted_mutation_test.sh` — the gate and its §1.1 proof (which mutates this file).
- `config/gate_env_allowlist.tsv` — the allowlist of accepted ambient reads.
- `scripts/lib/gate_env_override.sh` — the guarded-read mechanism the gate recognises.
- `Constitution.md` §11.4.201(6)(7)(8), §11.4.273.

## Last verified

2026-12-05T05:49:00Z — read directly from `scripts/gates/lib/gate_env_census.py` (module docstring, lines 1–18).
Not executed here.
