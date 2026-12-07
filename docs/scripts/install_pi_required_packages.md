# install_pi_required_packages.sh — assert the DECLARED Pi package set on a host

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [The declaration (DATA)](#the-declaration-data)
- [Path sources and the in-tree extension](#path-sources-and-the-in-tree-extension)
- [RESTART-REQUIRED](#restart-required)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A Pi package that is missing from the `packages` array in `~/.pi/agent/settings.json`
degrades **silently**: nothing fails, no test reddens, the capability is simply
absent, and the operator rediscovers the defect from its *symptom*. The instance
this script exists for is `pi-spinner-cpu` (§11.4.304): with the working spinner
installed, pi redraws the whole transcript once per animation frame — twelve times
a second, for as long as the agent works — which costs ~40% of a CPU core in
fullscreen mode (~18% in regular mode) instead of 4–6%, and makes a long session
look **STUCK** rather than busy. The remedy is a declared extension; a fresh
install or an update that drops the package brings the stall straight back.

This script reads the declaration, detects what is missing, installs it through the
pi CLI (the documented owner of that array), and **verifies** it landed on both
surfaces. It is the engine of the rule; `scripts/setup.sh` and `scripts/update.sh`
reach it through `install_agent_extensions.sh`, so an install or an update
re-asserts the set on every pass.

## Prerequisites

- `bash` ≥ 4, `python3` (the JSON read), coreutils (`timeout`, `grep`).
- The `pi` CLI on `PATH` **for an install to be possible**. With no `pi` on `PATH`
  the run reports `unsupported` per declared row and exits 5 — the requirement is
  *latent* on that host (§11.4.96), never satisfied.
- Network reachability to npm for a missing package. It is **not** required for a
  check run, and its absence is never fatal (see Edge cases).

## Usage examples

```bash
# Inspect only: report what the declared set is missing. Installs nothing, writes nothing.
bash scripts/agent_extensions/install_pi_required_packages.sh --check

# Install what is missing, then verify both surfaces.
bash scripts/agent_extensions/install_pi_required_packages.sh

# Assert a FIXTURE home (tests and anything that must not touch the operator's ~/.pi).
bash scripts/agent_extensions/install_pi_required_packages.sh --home /tmp/fixture-home --check

# A different declared set, without editing the engine (§11.4.35 DATA).
HELIX_PI_REQUIRED_PACKAGES_FILE=/path/to/my-set.tsv \
  bash scripts/agent_extensions/install_pi_required_packages.sh
```

Exit codes: `0` PASS (every required group satisfied) · `1` FAIL (only when
`PI_REQUIRED_PACKAGES_STRICT=1` and a required group is unsatisfied) · `2` BLIND
(the settings surface could not be read while pi IS present, or a usage error) ·
`3` SKIP (a required group is unsatisfied and nothing could install it in this run
— `--check`, or a failed fetch) · `5` UNSUPPORTED (no `pi` CLI on `PATH`).
`5` is deliberately not `0` so no wrapper can read it as a pass.

## The declaration (DATA)

`scripts/agent_extensions/pi_required_packages.tsv`, five TAB-separated columns:

| # | Column | Meaning |
| --- | --- | --- |
| 1 | `source` | the `packages` entry — `npm:<name>`, or a PATH to a package directory (see below) |
| 2 | `requirement` | `required` (the group **must** be satisfied) · `optional` (declared and installed when absent, but an unsatisfied optional group is **not** counted as missing) · `alternate` (counts only as an alternative satisfier) |
| 3 | `satisfies` | the capability GROUP. A group is satisfied when **at least one** of its rows is installed |
| 4 | `defect_ref` | the defect id the group prevents (`pi-spinner-cpu` for the working indicator, `quota-exhaustion-no-failover` for the multi-account rotation, `credential-overwrite-on-relogin` for the in-tree extension) |
| 5 | `reason` | non-empty, and it cites re-readable evidence |

`optional` exists for exactly one situation: a package that must SHIP with the
constitution while its installable form is still landing. Counting it `required`
before that would make the gate refuse a host for a package nobody can install yet
(§11.4.201(1) false refusal); leaving it undeclared would put the extension outside
the constitution, which is the operator mandate this file serves. The row's `reason`
states the condition on which it flips to `required`.

The **one-satisfier-per-group** rule (§11.4.228 duplicate discipline) is why two
packages that remedy the same defect are never both forced onto a host: the first
unsatisfied member in declaration order is installed, and the remaining members are
reported `skipped` with the group that already satisfied them.

## Path sources and the in-tree extension

The declaration carries this repository's **own** extension as a PATH row
(`scripts/agent_extensions/pi-msub`), because §11.4.28(B) requires it to be installed
FROM its canonical location and never copied into a consumer. Two mechanics follow:

- **The path is resolved at install time.** The declaration is host-independent DATA
  (§11.4.35): a relative `source` is resolved against the constitution root
  (`<script>/../..`) by the engine, so no host's absolute path is ever committed. A
  directory that does not exist yet is a `skipped source-absent(<resolved path>)`
  result — declared, reported, and never a missing-required-group failure.
- **A path is matched by IDENTITY, never by spelling.** The pi CLI stores a path
  exactly as it was handed over, so the same package shows up as an absolute path in
  `settings.json` on one host and as a relative one on another. Comparing the strings
  alone would report the in-tree extension ABSENT where it is registered — a
  false-null that reinstalls on every run. The engine therefore matches a path entry
  by the same resolved directory, or by the same basename, and a registry entry
  verbatim.

The in-tree row is declared `optional` until its source is TRACKED in the repository
(§11.4.215 — a requirement may not bind to a path no clone receives), and flips to
`required` then.

## RESTART-REQUIRED

When a run installs **anything**, it prints:

```text
RESTART-REQUIRED installed=<n> sources=<comma list>
RESTART-REQUIRED a Pi session loads its extensions at session start: start a NEW Pi session before relying on them (they are NOT active in the session that installed them)
```

A Pi session resolves its `packages` array and loads those extension modules into its
process **when it starts**, so a module installed while the session runs is not in that
process's module graph: the capability is absent from THAT session no matter what
`settings.json` now says. Reporting an install as done and saying nothing about the
restart is how a host reads "installed" while the session keeps running without the
extension — the shape recorded in `docs/multi_subscription/EXTENSION_OWNERSHIP.md`,
where the operator believed five subscriptions were pooled and one was. The line is a
machine-greppable instruction, not advice (§11.4.205), and it is printed ONLY when
this run installed something, so an idempotent re-run stays silent.

## Edge cases

- **A failed fetch is a SKIP, never a failure.** A non-zero `pi install` is recorded
  as `skipped install-failed(rc=N) …` with the last line of the CLI's own output, the
  run exits `3`, and the caller's setup/update continues (§11.4.3). Nothing was
  written, so the next run retries.
- **An unparsable `settings.json` is BLIND, never "empty".** A file that exists but
  cannot be parsed exits `2`. Reading a broken instrument as an empty one is the
  §11.4.201(6) FALSE-NULL this seam exists to prevent — the read sets globals in the
  current shell for exactly that reason (a command substitution would swallow the
  failure status; the paired test kills that mutation).
- **A missing `settings.json` on a pi-present host is a legitimate fresh host**: the
  array is treated as empty and the install creates what it needs.
- **Registered but not listed** — a package that is in `settings.json` but absent from
  `pi list` is reported `unverified` and never counted as satisfied: the two surfaces
  disagree, and the disagreement is the finding.
- **An empty declaration is a refusal** (exit 2), never a clean pass.
- **The operator's file is never rewritten by this script.** Installs go through the
  pi CLI, which appends; entries, their order and every unrelated key survive by
  construction (asserted by the test). A second run is a byte-stable no-op.

## Internal behaviour

1. Parse arguments; resolve the home (`--home`, else `$HOME`) and the settings path
   (`--settings`, default `<home>/.pi/agent/settings.json`).
2. Read the declaration into parallel arrays and compute the ordered set of groups.
3. Read the live `packages` array (`python3`, strict JSON) and, once and lazily, the
   `pi list` output (both cached — never re-shelled per row).
4. Per row, in declaration order: if its group is already satisfied → `skipped`;
   if it is registered **and** listed → `present` (a path row matched by identity);
   in check mode → `missing`; otherwise install — a path row whose directory is
   absent is `skipped source-absent(...)` instead — then **re-read both surfaces**
   and demand the package in each
   (`installed` only when both confirm — the install's exit status is not proof).
5. Report the group summary, then the verdict.
6. Never prompts; `--non-interactive` is accepted and inert by design.

## Related scripts

- `scripts/agent_extensions/install_agent_extensions.sh` — the cross-agent wiring
  seam that delegates the Pi package step here.
- `scripts/gates/cm_pi_required_extensions_present.sh` — the read-only gate over the
  same assertion.
- `scripts/agent_extensions/host_pi_packages.tsv` — the whole `packages` surface,
  including the duplicate/`superseded-by` register.
- `tests/extensions/test_pi_required_packages.sh` (+ `_mutation.sh`) — the functional
  and paired-mutation suites (fixture HOME only).

## Last verified date

2026-12-08 — functional suite 64/64 GREEN, paired-mutation suite 9/9 killed, and on
this host: `--check` PASS (`required-groups=2 optional-groups=1 satisfied=2 missing=0`),
an apply run that changed nothing (`settings.json` byte-identical before and after, no
`RESTART-REQUIRED` line, because nothing was installed), and the
`CM-AGENT-EXTENSION-SURFACE-COMPLETE` A4 invariant PASS with all 33 registered
packages declared.

Previous: 2026-12-05 — functional suite 37/37 GREEN, mutation suite 7/7 killed, live
host gate PASS with the authoritative member present on both surfaces.
