# Mechanical Tools Manual — `scripts/mechanical/`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:39:28Z |
| Status | active |
| Status summary | Reference for the six deterministic tools that replace hand-executed mechanical loops: shared exit vocabulary, per-tool synopsis and flags, the control-needle discipline, the shared library, and the honest boundaries each tool refuses to cross. |
| Authority | The scripts govern. §11.4.274 (mechanical work belongs in a script), §11.4.273 (a census must prove it can see), §11.4.201 (a timeout must not read as success), §11.4.227(B) (anchor-block counting), §11.4.84 (mutation residue), §1.1 (paired mutations), §11.4.177 / §11.4.28 (inherited by reference). Where this document and a script disagree, the script is right and this document is wrong. |
| Scope | Universal (§11.4.17). Every tool names its tree explicitly; none hardcodes a project path. |
| Measured | 2026-12-04, read off the six scripts, `lib/mech_common.sh` and the directory README. |
| Twins | `.html` / `.pdf` not produced: the formats-export switch ships `false` (§11.4.106(E)). |

## Table of contents

- [Purpose](#purpose)
- [The six tools](#the-six-tools)
- [Shared exit vocabulary](#shared-exit-vocabulary)
- [Control needles](#control-needles)
- [`await_condition.sh`](#await_conditionsh)
- [`anchor_census.sh`](#anchor_censussh)
- [`census_query.sh`](#census_querysh)
- [`mutation_harness.sh`](#mutation_harnesssh)
- [`residue_scan.sh`](#residue_scansh)
- [`suite_fanout.sh`](#suite_fanoutsh)
- [Tests and cadence](#tests-and-cadence)
- [Companion documents](#companion-documents)


## Purpose

These tools exist because the same deterministic loop was being executed by hand, repeatedly, one
tool call at a time. The loop always had the same shape — copy, edit, run, read, restore, compare —
and every repetition was a fresh chance to get the exit semantics wrong.

None of them decides anything. Each gathers or executes deterministically; the reader decides what
the result means. A tool that rendered a verdict would be the bluff gate this library exists to
prevent (§11.4.274(d)).

## The six tools

| Tool | One line |
| --- | --- |
| `await_condition.sh` | wait until a condition holds, with a hard ceiling, and report WHICH outcome the wait ended on |
| `anchor_census.sh` | count governance anchors across N carriers, verify each heads exactly one block, verify the carriers hold the same set |
| `census_query.sh` | run a counting query that PROVES it can see — a mandatory positive *and* a mandatory negative needle |
| `mutation_harness.sh` | apply one named mutation to a scratch copy, run one suite, report counts, restore, prove byte-identical |
| `residue_scan.sh` | scan a tree for paired-mutation residue without drowning in self-references |
| `suite_fanout.sh` | run N named suites, tabulate exit code and pass/fail counts, report deltas against a baseline |

Supporting files: `lib/mech_common.sh` (shared helpers, including the ANSI-stripping and
escape-handling fixes), `tests/run_all.sh` and one `tests/test_*.sh` per tool.

## Shared exit vocabulary

Deliberately three facts, plus one extra for the tool that waits.

| Code | Meaning |
| --- | --- |
| `0` | the operation **ran** and the outcome matched expectation |
| `1` | the operation **ran** and **found something** — residue, drift, a violated expectation |
| `2` | the operation **could not run** — bad args, missing target, missing dependency, unparseable output, **or an instrument that cannot see** |
| `3` | a bounded wait **expired** with the condition still false (`await_condition.sh` only) |

`0`, `1` and `2` are not interchangeable. "Found nothing", "found something" and "could not look"
are three different claims, and a tool that collapses them turns a broken instrument into a clean
bill of health. `3` exists separately so a timeout can never be mistaken for either success or a
substantive finding.

## Control needles

Every tool that **measures** can prove it is able to measure (§11.4.273):

| Tool | Needle | Behaviour when it fails |
| --- | --- | --- |
| `residue_scan.sh` | `--control-needle STR` — a string that must be findable in the tree | exit 2; also refuses to report `residue=0` when *every* file was excluded (`examined=0`) |
| `anchor_census.sh` | `--control-needle ID` — an anchor that must open a block in every carrier | exit 2; zero anchors in any carrier is exit 2, never "all sets identical" |
| `mutation_harness.sh` | the mutation itself: `--from` text absent from the target | exit 2 rather than reporting a suite result, because a result from an unapplied mutation describes nothing |
| `census_query.sh` | `--positive` **and** `--negative`, both mandatory, both repeatable | a missing positive, or a *found* negative, exits 2 and the count is never printed |

`census_query.sh` is the only one carrying the negative half. The other two prove they can see;
they do not prove they are not over-matching. That distinction is the whole reason the general
census exists.

An empty result from an instrument that cannot see is not a clean result — it is no measurement at
all. Every one of these refusals is that rule applied.

## `await_condition.sh`

```bash
await_condition.sh --until 'SHELL COMMAND' [--timeout SECS] [--interval SECS]
                   [--label NAME] [--quiet]
await_condition.sh --pid-gone PID ...
await_condition.sh --log-contains FILE --pattern ERE ...
```

- `--until CMD` — the condition; exit 0 means satisfied, evaluated with `bash -c`.
- `--pid-gone PID` — the condition is that the PID is no longer running. **Observation only**: this
  tool never signals a process (§11.4.174).
- `--log-contains FILE --pattern ERE` — the condition is that the pattern appears in the file.

The condition is re-evaluated one final time after the ceiling before TIMEOUT is declared, so a
condition that became true at the deadline is reported as satisfied rather than as a timeout.

**It does not decide whether the thing it waited for SUCCEEDED.** A process exiting is not a process
exiting well; a log line appearing is not a log line that says what you hoped. It reports that the
condition became true.

## `anchor_census.sh`

```bash
anchor_census.sh <carrier>... [--opener-re RE] [--control-needle ID]
```

Counts anchors per carrier, checks each id opens exactly one block per carrier, and checks the
carriers hold the same set.

**It counts block-openers, not mentions.** A carrier *cites* far more anchors than it *declares*;
counting bare occurrences conflates "this file defines §11.4.N" with "this file mentions §11.4.N in
passing". Three opener forms are matched by default:

- `^### §11.4.N …` — canonical constitution heading
- `^**§11.4.N …` — consumer-carrier bolded opener
- `^- §11.4.N …` — bullet compact-summary form

`--opener-re` overrides the pattern for a corpus that uses a different shape. Choose it per carrier
class and read the README's guidance before believing a result — a pattern that matches only one
form reports a perfect, meaningless green.

**It does not decide** whether a missing anchor should be cascaded, whether a duplicate is a mistake
or a deliberate re-mint, or what a drift means for a release. It reports set differences.

## `census_query.sh`

```bash
census_query.sh --tree DIR --pattern ERE \
    --positive NEEDLE [--positive NEEDLE]... \
    --negative NEEDLE [--negative NEEDLE]... \
    [--include GLOB]... [--label NAME] [--expect-count N]
```

Both needle kinds are mandatory. A missing positive needle, or a *found* negative needle, exits 2
**and prints no count** — an unproven instrument's zero is not a clean result.

`--expect-count N` turns the census into an assertion: a mismatch is a finding (exit 1), not a
cannot-run.

**It counts.** It does not decide what the count means, whether the pattern was the right pattern,
or whether a zero is good news. And — the honest boundary §11.4.273 itself states — control needles
prove an instrument can tell present from absent; they do **not** prove it measures the right
property. A correctly-needled census of the wrong thing is still the wrong answer.

## `mutation_harness.sh`

```bash
mutation_harness.sh --tree DIR --suite REL [--name NAME]
                    [--file REL --from LITERAL --to LITERAL]
                    [--expect pass|fail] [--env-knob NAME]
                    [--scratch DIR] [--timeout SECS] [--unset VAR]... [--keep]
```

Copies the tree, applies one literal replacement, runs one suite against the copy, reports the
counts, restores, and **asserts the original tree is byte-identical afterwards**.

- Omit `--file`/`--from`/`--to` for a BASELINE run.
- `--expect pass|fail` turns the outcome into an assertion (violation ⇒ exit 1).
- `--env-knob NAME` changes the mechanism; see the warning below.

**`--env-knob` writes into the ORIGINAL tree.** The knob's premise is that the suite stays where it
lives and is *pointed* elsewhere, so the suite process runs inside `--tree`. A suite that writes an
artifact beside itself therefore writes into the original tree, not the copy. This was measured: an
env-knob run rewrote a tracked proof file in a repository under independent review. The harness warns
before the run, detects it after, refuses to report a result, and names the changed paths so they can
be restored. Prefer the default scratch-copy mode; reach for `--env-knob` only when the suite genuinely
cannot run from a copy, and expect to restore afterwards.

Refused rather than papered over: `--from` absent from the file, unparseable suite output, suite
timeout, and a source tree that changed.

**It does not decide** whether a mutation is a *good* mutation, whether a gate is genuine, or
whether coverage is adequate. Reporting that a named edit met a named suite is the whole output;
reading it as evidence for a claim is the reader's job, and this tool must never be cited as a
verdict.

## `residue_scan.sh`

```bash
residue_scan.sh --tree DIR [--marker STR]... [--markers-from FILE]
                [--allow GLOB]... [--allow-from FILE] [--strict-allow]
                [--control-needle STR] [--no-default-markers]
```

Scans for paired-mutation residue (§11.4.84). A file may legitimately contain a marker for exactly
two reasons: it **defines** the marker (a rule, a manual, this scanner) or it **plants** one on
purpose (a mutation test's fixtures). Both are project facts, not universal ones, so they are
supplied as DATA — an allowlist of path globs — rather than hardcoded. Only this tool's own
directory is auto-excluded, because that is a fact about the tool itself.

The allowlist is audited in turn: patterns matching nothing are reported **stale**, so an allowlist
cannot quietly grow into a disabled scanner. `--strict-allow` makes a stale pattern a finding.

**It does not decide** whether a hit is real residue or an intentional fixture. It prints file, line
number and the matching line. A human or agent reads it.

## `suite_fanout.sh`

```bash
suite_fanout.sh --tree DIR [--baseline FILE] [--out FILE]
                [--timeout SECS] [--unset VAR]... SUITE_REL...
suite_fanout.sh --tree DIR --suites-from LIST_FILE ...
```

Runs each suite, tabulates `suite <TAB> rc <TAB> passed <TAB> failed`, and — with `--baseline` —
reports only the rows that moved. The full table is always written to `--out` when given, so the
comparison never loses information.

An unparseable or timed-out suite is an instrument failure and is **never counted as a pass**.

**It does not decide** whether a delta is acceptable, whether a newly-failing suite is a regression
or a corrected expectation, or whether the baseline itself was right. It prints what moved.

## Tests and cadence

`tests/run_all.sh` runs one suite per tool plus the shared library's own tests. The library tests
exist because two real instrument defects were found while building it: GNU sed 4.9 did not
interpret `\x1b`, and under a UTF-8 locale the `[@-~]` bracket range did not match what it appears
to. Either one silently disabled ANSI stripping, so every downstream parse ran against coloured
text.

Re-scan on a cadence (§11.4.274(c)): periodically look for mechanical work still being performed by
hand and extract it. This is a standing obligation, not a one-off cleanup.

## Companion documents

Task-oriented guide: [`../scripts/mechanical_tools.md`](../scripts/mechanical_tools.md) (§11.4.18)
and the directory README [`../../scripts/mechanical/README.md`](../../scripts/mechanical/README.md).
Real questions: [`../faq/mechanical_tools_faq.md`](../faq/mechanical_tools_faq.md).
