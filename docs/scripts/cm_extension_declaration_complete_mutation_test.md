# scripts/gates/cm_extension_declaration_complete_mutation_test.sh — §1.1 paired mutation suite for CM-EXTENSION-DECLARATION-COMPLETE

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T14:58:09Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [The mutations it plants](#the-mutations-it-plants)
- [How a survivor is reported](#how-a-survivor-is-reported)
- [The fixture host](#the-fixture-host)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

`CM-EXTENSION-DECLARATION-COMPLETE` claims three drift directions and one control-needle
rule. A gate that makes those claims but whose mutants all survive is decoration, not
enforcement (§1.1). This suite destroys each claim in turn and requires the gate to notice.

It also asserts the **opposite** direction: a host that is genuinely consistent, or that
legitimately carries none of the thing a check is about, must **PASS**. A guard that fails
everything is the §11.4.201(1) false-positive FAIL-bluff — it blocks real work and teaches
everyone to route around it.

## Prerequisites

- `bash` >= 4.2, coreutils, `python3` (the fixture `settings.json` mutations are JSON
  edits, not `sed`, so a mutant can never silently no-op).
- `scripts/gates/cm_extension_declaration_complete.sh` beside this suite.

## Usage examples

```bash
bash scripts/gates/cm_extension_declaration_complete_mutation_test.sh
```

Every case runs in a disposable `mktemp -d`; the scratch tree is removed on exit.

## Exit-code contract

| Exit | Meaning |
| --- | --- |
| 0 | every case behaved as required — every mutant killed, no false refusal |
| 1 | at least one case did NOT behave as required: a mutant survived, or the gate refused a clean host |
| 2 | the gate under test is missing, or `python3` is unavailable — a paired suite with no gate proves nothing |

## The mutations it plants

| Case | Mutation | Required verdict |
| --- | --- | --- |
| T1 | none — golden good | **PASS** (0) |
| T2 | a required package is physically uninstalled | FAIL citing `DECLARED-NOT-INSTALLED` |
| T3 | an installed package's declaration row is removed | FAIL citing `INSTALLED-NOT-DECLARED` |
| T4 | the in-tree extension is un-wired from `settings.json` | FAIL citing `IN-TREE-EXTENSION-NOT-WIRED` |
| T5 | an exemption's reason is stripped | FAIL citing `UNEARNED-EXEMPTION` |
| T6 | a group whose only member is an uninstalled `alternate` | FAIL citing `GROUP-UNSATISFIED` |
| T7 | the npm manifest is deleted, `node_modules` kept | **BLIND** (2), never 0 |
| T8 | `settings.json` is malformed | **BLIND** (2), never 0 |
| T9 | no in-tree extension source at all | **PASS** (0) — nothing is owed |
| T10 | no Pi install under the fixture home | **SKIP** (3), never 0 |
| T11 | restore the golden fixture | **PASS** (0) — the gate re-reads live state |
| T12 | an `external` package absent **with** its reason | **PASS** (0) |
| T13 | nothing installed at all, so no needle exists | **BLIND** (2) citing `B1 NEEDLE-OR-SOURCE-BLIND` |
| T14 | a declared `optional` package is absent | **PASS** (0) — the class tolerates a form that is still landing |
| T15 | a declared path source whose directory has not landed | **PASS** (0) citing `source-absent` |
| T16 | a declared path source that is present but un-wired | FAIL citing `IN-TREE-EXTENSION-NOT-WIRED` |

T9, T12, T14, T15 and every `PASS` case are the false-positive guards: they exist so that a
later "tightening" of the gate that refuses an honest host is caught by this suite rather
than by an operator whose build stopped for no reason. T13 is the control-needle guard: it
fails the moment the needle stops being what proves an absence. T16 is the pi-msub shape — a
source in the tree that the host loads from nowhere — and it is deliberately NOT excused by
the `optional` class, because `optional` covers a package whose *installable form* is still
landing, and for a present source the source IS the form.

## How a survivor is reported

A case is **killed** only when the gate returns the exact expected exit code **and**, where
one is named, cites the expected reason. Both halves matter:

- green when a mutant was planted ⇒ the invariant is decoration;
- red for the wrong reason ⇒ the gate is firing at something else, and the invariant is
  still unproven.

A survivor prints the gate's full output indented under the case, so the reason is visible
without re-running anything. The summary line is `MUTATION-TEST: RESULT killed=K survived=S`,
and the suite fails if anything survived **or** if fewer than 16 cases ran (an incomplete
suite is not a passing one).

## The fixture host

```text
<scratch>/home/.pi/agent/settings.json          packages: npm:@pi-plugins/no-spinner, npm:pi-msub-fixture
<scratch>/home/.pi/agent/npm/package.json       dependencies: @pi-plugins/no-spinner
<scratch>/home/.pi/agent/npm/node_modules/…     two module directories, both present
<scratch>/root/scripts/agent_extensions/
    pi_required_packages.tsv                    one required row (no-spinner)
    host_pi_packages.tsv                        pi-msub-fixture (authoritative) + absent-external (external, reasoned)
    pi-msub-fixture/package.json                the in-tree extension SOURCE
```

The gate is pointed at it with `--root/--home/--settings/--npm-manifest/--node-modules/
--extensions-dir/--required-file/--packages-file/--in-tree-dir`, which is exactly how a
consumer overrides DATA (§11.4.35). Nothing here is a stub of the system under test: the gate
reads real files, a real directory tree and real JSON (§11.4.289). The operator's real
`~/.pi` is never touched — mutating it is forbidden (§11.4.287), and a suite that mutated the
real declaration would be a second, drifting source of truth.

`pi-msub-fixture` is named after the real in-tree extension (`scripts/agent_extensions/pi-msub/`)
because the invariant is the same one; the real repository path is deliberately not used so
the suite keeps working before and after that source lands.

## Internal behaviour

1. `build_fixture` recreates the golden tree from scratch (also the restore step — there is
   no partial-state mutation anywhere in the suite).
2. one mutation per case is applied to a real file, real directory or real JSON document.
3. `run_gate` runs the gate with the fixture overrides and captures its output.
4. `expect_exit` compares the exit code and cites the expected reason.
5. the summary decides 0 or 1.

## Related scripts

- `scripts/gates/cm_extension_declaration_complete.sh` — the gate under test.
- `docs/scripts/cm_extension_declaration_complete.md` — the gate's own guide.
- `scripts/gates/cm_pi_required_extensions_present_mutation_test.sh` — the sibling paired
  suite for the Pi required-set gate.

## Last verified date

2026-12-07 — `MUTATION-TEST: RESULT killed=16 survived=0`, exit 0. Three meta-mutants of the
gate itself were also run by hand and each turned this suite red (I2 neutered ⇒ T3 survived;
the wiring check neutered ⇒ T4 and T16 survived; the installed-reader needle block removed ⇒
T13 survived), which is the evidence that the suite is itself load-bearing. Two of the cases
(T4, T15) were added AFTER the gate was first green and both caught a real gate defect: T4
survived until a discovered npm-declared source was counted as declared, and T15 survived
until a `source-absent` SKIP stopped counting its group as missing.
