# gate_env_census.py — the static census of ambient environment reads in gate scripts

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T14:41:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Forms covered](#forms-covered)
- [Which quoted text counts as jq code (row `jq-env`)](#which-quoted-text-counts-as-jq-code-row-jq-env)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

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

## Which quoted text counts as jq code (row `jq-env`)

A quoted region is jq code when **the simple command that owns it** runs jq/yq/gojq, or it is assigned to a
variable a jq command line expands, or it is written to a file a jq command line names.

Two rules are decided per **simple command**, never per whole line:

- a **double-quoted program operand** is jq code whatever the quoting (`jq -n "env | keys"`, CON-066). The
  options that consume words are skipped, so a data value (`jq -n --arg x "env"`), a program read from a file
  (`jq -f p.jq "env"`) and a region with an **unescaped** dollar (`jq -n "$ENV"` — the shell expands it, so what
  jq receives is not a program) stay quiet;
- **interpreter detection** is judged on the owning simple command (CON-036 cast 3), so
  `awk -f f in; "$J" -n 'env | keys'` is not disowned by the awk on the same line.

A false positive of this row is **never** cured with an allowlist row (one `jq-env` row per file would hide every
later real dump in it): the cure is a code change tracked by CON-047, whose remaining false positives are pinned
as KNOWN-FAIL cases K1–K5 in `tests/gates/test_gate_env_census_jq_regions.sh`.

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

2026-12-06 — rules read directly from `scripts/gates/lib/gate_env_census.py` (`_region_owner`, `is_jq_program`,
`_owning_command`) and exercised by `tests/gates/test_gate_env_census_jq_regions.sh` (62 PASS, 0 FAIL, 5 KNOWN-FAIL
pinned to CON-047) and `tests/gates/test_gate_env_census_shell_child.sh` (11 PASS).
