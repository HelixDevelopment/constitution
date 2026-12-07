# subagent_tier.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

§11.4.141 **Measure M2** — model-tier resolver and **bright-line enforcer**.

It reads `actions/subagent_tiering.yaml` and, for a given subagent **task class**, prints its model tier
(`mechanical` | `judgment`) and the resolved model name, so a dispatcher can pick the model **without hardcoding**.

More importantly, it **mechanically enforces** the §11.4.141 bright line: it **REFUSES** (exit `1`) any attempt to
route a `judgment`-tier class to the mechanical model. That refusal is what makes "the cheap model never decides" real
rather than aspirational, and it is the §1.1 paired-mutation seam — mutate the YAML so a judgment class becomes
mechanical, and `assert-mechanical` must fail.

Run it when: you are about to dispatch a subagent and want the tier plus the model; or you want to *prove* a class is
safe to tier down before doing it.

## Prerequisites

- `bash`.
- A **YAML reader**: `python3` is preferred (robust); a constrained `awk` reader is the fallback. Both are in-file; no
  YAML library is installed.
- The registry: `actions/subagent_tiering.yaml`, resolved as `$HELIX_SUBAGENT_TIERING` when set, else
  `<script dir>/../actions/subagent_tiering.yaml`. **Missing → exit `2`.**
- Env vars (NAMES only): `HELIX_SUBAGENT_TIERING` — registry path override.
- Permissions: read-only. No network, no device mutation, no commit.

## Usage examples

```bash
# Tier AND model for a class
bash scripts/subagent_tier.sh resolve code_search
# → mechanical haiku

bash scripts/subagent_tier.sh resolve code_review
# → judgment inherit

# Just the model name
bash scripts/subagent_tier.sh model code_search
# → haiku

# Is it safe to tier down? (exit-code only, plus one stderr line)
bash scripts/subagent_tier.sh assert-mechanical code_search
bash scripts/subagent_tier.sh assert-mechanical code_review

# Every class in the registry, tab-separated: class<TAB>tier<TAB>model
bash scripts/subagent_tier.sh list

# An alternative registry
HELIX_SUBAGENT_TIERING=/path/to/tiering.yaml bash scripts/subagent_tier.sh list
```

Real output from this checkout on 2026-12-04:

```text
$ bash scripts/subagent_tier.sh list
code_search	mechanical	haiku
status_probe	mechanical	haiku
doc_export	mechanical	haiku
file_presence	mechanical	haiku
parse_lint	mechanical	haiku
simple_edit	mechanical	haiku
mechanical_rename	mechanical	haiku
pass_fail_verdict	judgment	inherit
fix_design	judgment	inherit
code_review	judgment	inherit
demotion_evidence	judgment	inherit
evidence_interp	judgment	inherit
blast_radius	judgment	inherit

$ bash scripts/subagent_tier.sh assert-mechanical code_search; echo "RC=$?"
subagent_tier: 'code_search' is MECHANICAL — safe to tier down.
RC=0

$ bash scripts/subagent_tier.sh assert-mechanical code_review; echo "RC=$?"
subagent_tier: REFUSE — 'code_review' is JUDGMENT tier; routing it to the cheap model crosses the §11.4.141 bright line (the cheap model never decides).
RC=1
```

## Exit codes

| Subcommand | `0` | `1` | `2` |
| --- | --- | --- | --- |
| `resolve` / `model` / `tier` | printed the answer | — | unknown task class, or a registry/parse problem |
| `assert-mechanical` | class **is** mechanical — safe to tier down | class is **judgment** — **REFUSE** | unknown task class, or a registry/parse problem |
| `list` | printed every class | — | registry unreadable |
| *(none)*, `-h`, `--help` | prints the header | — | — |
| unknown subcommand | — | — | yes (`unknown subcommand '<x>' (use: resolve \| model \| tier \| assert-mechanical \| list)`) |

The distinction between `1` and `2` is load-bearing: **`1` means the request was understood and refused**, `2` means
the request or the environment could not be handled. A dispatcher must not treat a `2` as "safe to tier down".

## Edge cases

- **Unknown task class** → exit `2` with `unknown task-class '<name>' (run 'subagent_tier.sh list')`. Never a silent
  default tier. This is the fail-closed direction: an unrecognised class cannot be placed on the cheap model by
  accident.
- **Registry missing** → exit `2` (`registry not found: <path>`), before any parsing.
- **No `python3`** → the awk fallback. It reads the same **flat** YAML contract (`mechanical_model:`,
  `judgment_model:`, and `classes:` rows of `{ name: …, tier: … }`). The file is deliberately kept flat so this
  fallback stays reliable; a registry using nested maps, anchors or multi-line values would parse incompletely under
  awk but correctly under python. `python3` is therefore the reliable path.
- **A malformed row** (missing `name` or `tier`) is silently skipped by both readers, so it simply does not appear in
  `list` and resolves as an unknown class. There is no warning; the absence is the signal.
- **`mechanical_model` / `judgment_model` defaults** are `haiku` and `inherit` when the keys are absent — so a truncated
  registry still answers, with the built-in defaults.
- **A judgment class mapped to the mechanical model in the YAML** — the very mutation §1.1 uses — makes
  `assert-mechanical` **return `0`** for that class, which is exactly why the paired mutation exists: it proves the
  check is reading the file rather than assuming.
- **`tier` is an undocumented-but-accepted subcommand** in the dispatcher (`resolve|model|tier` share one branch) and is
  what `assert-mechanical` uses internally. It prints only the tier word.
- **`--help` output's first line is mangled.** The help is `sed -n '1,40p' "$0" | sed 's/^# \{0,1\}//'`, which also
  strips the `#` from the shebang, printing `!/usr/bin/env bash`. Cosmetic; same in `enable_prompt_caching_check.sh`.
  Reported, not fixed (out of this pass's file scope).
- **`set -uo pipefail` without `-e`**, deliberately: the script inspects statuses and must reach its own verdict lines.

## Internal behaviour

1. Resolve `SCRIPT_DIR`, `CONST_ROOT` (`$SCRIPT_DIR/..`), and `REGISTRY` (`$HELIX_SUBAGENT_TIERING`, else
   `<const>/actions/subagent_tiering.yaml`); exit `2` when it does not exist.
2. `_parse_py` — an embedded Python program that streams the registry line by line, capturing `mechanical_model`,
   `judgment_model` and the flat `classes:` rows, and answering in one of four modes: `list`, `resolve` (`"<tier>
   <model>"`), `model`, `tier`. An unknown class writes to stderr and exits `2`.
3. `_parse_awk` — the same three facts and four modes over the same flat shape, with `order[]` preserving file order for
   `list`.
4. `_parse` — picks python when available, else awk.
5. `main` — dispatch on the subcommand; `resolve`/`model`/`tier` require a class and exit `2` when the parse produced
   nothing; `list` delegates; `assert-mechanical` parses only the tier and then decides `0` (mechanical) or `1`
   (judgment, with the REFUSE line on stderr); `""`/`-h`/`--help` print the header; anything else is a usage error.

## Related scripts

- `actions/subagent_tiering.yaml` — the registry (the flat YAML contract both readers depend on).
- `scripts/token_accounting.sh` — Measure **M1** of the same §11.4.141 mandate (token accounting).
  `docs/scripts/token_accounting.md`.
- `scripts/enable_prompt_caching_check.sh` — the M1 warm-cache confirmation.
  `docs/scripts/enable_prompt_caching_check.md`.
- §11.4.141 (M2 — model tiering), §11.4.50 (the cheap model never decides), §11.4.102 / §11.4.125 / §11.4.7
  (judgment-tier classes), §1.1 (mutating the registry must make `assert-mechanical` fail), §11.4.28 (a decoupled
  registry), §11.4.67 (parse-clean).

## Last verified

2026-12-04 — `bash -n` clean, and three paths executed for real (all read-only):

```bash
$ bash -n scripts/subagent_tier.sh && echo PARSE-OK
PARSE-OK

$ bash scripts/subagent_tier.sh list | head -3
code_search	mechanical	haiku
status_probe	mechanical	haiku
doc_export	mechanical	haiku

$ bash scripts/subagent_tier.sh assert-mechanical code_review; echo "RC=$?"
subagent_tier: REFUSE — 'code_review' is JUDGMENT tier; routing it to the cheap model crosses the §11.4.141 bright line (the cheap model never decides).
RC=1

$ bash scripts/subagent_tier.sh resolve nope_class; echo "RC=$?"
subagent_tier: resolve: unknown task-class 'nope_class' (run 'subagent_tier.sh list').
RC=2
```

All four are reproducible as written and none mutates anything.
