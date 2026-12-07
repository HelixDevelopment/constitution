# cm_extension_declaration_complete.sh — declared, installed and registered must agree, or the gate FAILs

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
- [Output and exit codes](#output-and-exit-codes)
- [What it checks (the invariants)](#what-it-checks-the-invariants)
- [The control needle — why an absence is only reported after a proof](#the-control-needle--why-an-absence-is-only-reported-after-a-proof)
- [Edge cases (each is a case in the mutation suite)](#edge-cases-each-is-a-case-in-the-mutation-suite)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

`CM-EXTENSION-DECLARATION-COMPLETE` makes the extension declaration **enforceable**.
A declaration nobody checks is documentation, not a contract: this gate refuses to report
a clean Pi extension surface while the three sources that decide what a host actually
carries disagree.

| Source | What it is | How the gate reads it |
| --- | --- | --- |
| **DECLARED** | the rows of `scripts/agent_extensions/*.tsv` | `pi_required_packages.tsv` + `host_pi_packages.tsv` |
| **INSTALLED** | what is physically present | `<home>/.pi/agent/npm/node_modules/<name>` |
| **REGISTERED** | what the Pi host loads | `<home>/.pi/agent/settings.json` `packages` |

It asserts three directions. The **second** is the one a prior audit found missing — the
direction an existing check does not read is the direction that stays invisible:

1. **DECLARED → INSTALLED.** A declared *required* package that is not installed is a
   capability the host believes it has.
2. **INSTALLED → DECLARED.** A physically installed package with **no declaration row at
   all**. This is how `lumen-pi-extension` and `@juicesharp/rpiv-todo` stayed invisible:
   installed, loadable, recorded nowhere.
3. **IN-TREE → WIRED.** An in-tree custom extension source (for example
   `scripts/agent_extensions/pi-msub/`) that the Pi host loads from nowhere is
   §11.4.108 source-present-runtime-absent: shipped in the Constitution, absent in use.

**Not a duplicate of the sibling gate** (§11.4.227 extend, never restate).
`CM-AGENT-EXTENSION-SURFACE-COMPLETE` (`cm_agent_extension_surface_complete.sh`) asserts
REGISTERED → DECLARED, the classification of every entry in the Pi *extension directory*,
and the capability matrix. It never reads `node_modules`, so a package that is installed
but registered nowhere is invisible to it. This gate reads the INSTALLED surface and the
IN-TREE sources; neither gate subsumes the other.

## Prerequisites

- `bash` >= 4.2, coreutils (`basename`, `find`, `sort`), and `python3` for the two JSON
  reads. `python3` absent is **BLIND**, never a silently skipped section.
- A Pi install under the home being checked: `~/.pi/agent/settings.json` and/or
  `~/.pi/agent/npm/package.json`. Neither present ⇒ **SKIP** (latent binding, §11.4.96).
- The two declaration files. They are DATA (§11.4.35): a consumer overrides them, it never
  edits the engine.

## Usage examples

```bash
# the ordinary run: the real home and this repository's declarations
bash scripts/gates/cm_extension_declaration_complete.sh

# only the failures
bash scripts/gates/cm_extension_declaration_complete.sh --quiet

# a fixture host (what the mutation suite does — never the operator's real ~/.pi)
bash scripts/gates/cm_extension_declaration_complete.sh \
    --root      /tmp/fx/root \
    --home      /tmp/fx/home \
    --settings  /tmp/fx/home/.pi/agent/settings.json \
    --npm-manifest /tmp/fx/home/.pi/agent/npm/package.json

# a consumer whose required set differs
bash scripts/gates/cm_extension_declaration_complete.sh \
    --required-file /path/to/my_required_packages.tsv \
    --packages-file /path/to/my_packages.tsv
```

## Output and exit codes

| Exit | Verdict | Meaning |
| --- | --- | --- |
| 0 | `VERDICT:PASS` | the three sources agree in every direction, and every in-tree source is wired |
| 1 | `VERDICT:FAIL` | at least one direction is violated (each `FAIL` line names the package/directory and the remediation) |
| 2 | `VERDICT:BLIND` | a source could not be read, **or a control needle did not fire**: nothing was verified, and an un-inspected surface is never reported clean. A usage error also exits 2 |
| 3 | `VERDICT:SKIP` | this host has no Pi install at all — the binding is latent. A SKIP is never a pass |

Line prefixes: `PASS` / `FAIL` / `WARN` (does not fail the gate) / `INFO` (context, never a
verdict) / `NEEDLE` (control-needle proof).

## What it checks (the invariants)

| Tag | Invariant | Verdict |
| --- | --- | --- |
| `B0` | both declaration files parse with 5 TAB-separated fields per row | malformed ⇒ **BLIND** (a mangled row would silently drop a real entry) |
| `B1` | every reader is needle-proven before any absence is reported | needle blind ⇒ **BLIND** |
| `B2` | the installed/registered/settings sources are readable | unreadable ⇒ **BLIND** |
| `I1` | a declared *required* package is installed | **FAIL** `DECLARED-NOT-INSTALLED` |
| `I1` | a declared *group* has at least one installed member | **FAIL** `GROUP-UNSATISFIED` |
| `I2` | a physically installed package has a declaration row | **FAIL** `INSTALLED-NOT-DECLARED` |
| `I3` | an in-tree extension source is wired into the Pi host | **FAIL** `IN-TREE-EXTENSION-NOT-WIRED` |
| `I4` | the declaration carries rows, and every row's class is in the closed set | **FAIL** `DECLARATION-EMPTY` / `UNKNOWN-CLASS` |
| `I5` | an absence is excused **only** by a non-empty reason on the row | **FAIL** `UNEARNED-EXEMPTION` |

**The closed class set** (what a row may say, and what absence means):

| Class | Declared in | Absence is |
| --- | --- | --- |
| `required` | `pi_required_packages.tsv` col 2, or `host_pi_packages.tsv` role `authoritative` | **FAIL** — the host must carry it |
| `optional` | `pi_required_packages.tsv` col 2 | permitted, and its group is not counted missing — the class is the declaration's explicit de-escalation of a package whose *installable form* is still landing. It does **not** excuse a present, un-wired in-tree **source**: there the source IS the form (see I3 below) |
| `alternate` | `pi_required_packages.tsv` col 2 | permitted; its *group* decides (col 3) — two remedies for one defect are never both forced (§11.4.228) |
| `external` | `host_pi_packages.tsv` role `external` | excused **with** a reason — consumer/operator-owned. Without a reason: `UNEARNED-EXEMPTION` |
| `superseded` | `host_pi_packages.tsv` role `superseded-by:<pkg>` | excused **with** a reason — a recorded, tracked replacement in flight |

The **source shape** is orthogonal to the class: an entry written `npm:<name>` names an npm
package; anything else is a package **directory**, written repo-relative and resolved against
the constitution root. A path whose directory is not in this checkout is a SKIP with reason
`source-absent` — the declaration is complete *before* the source lands (§11.4.3), and a
missing-group failure there would block the declaration itself.

When one package is declared in **both** files it is ONE obligation, judged once (judging per
row reported the same drift twice and let one row's class silently override the other's).
Precedence is obligation-carrying: `optional` wins over anything else, because letting another
row's `authoritative` override the explicit de-escalation would re-create the false refusal
the class exists to prevent; among the rest the strongest obligation wins.

**`WARN` lines never fail the gate** and are deliberate (§11.4.201 — do not widen the FAIL
set past the contract): a package registered in `settings.json` but not physically
installed (stale registration), a package declared to npm but absent from the install tree,
an in-tree extension wired from the extensions directory rather than as a `packages` entry,
and an *undeclared* in-tree source directory (no row claims it, so no obligation is
enforceable yet — reported loudly, never silently).

## The control needle — why an absence is only reported before a proof

An instrument that cannot see a value known to be **present** reports every other value as
absent, and the result is bit-for-bit identical to a clean surface (§11.4.273 (7)(b) — a
zero without a needle is a FALSE-NULL). Before reporting any absence the gate proves, with
the *same* reader the query path uses:

1. the **declared** reader finds a key it just read out of the declaration, and refuses a
   fabricated key (over-broad matching);
2. the **discovery** reader recognises a throwaway directory it creates carrying an
   extension marker, and refuses a directory carrying none — so a zero-extension result can
   never be a blind zero;
3. the **registered** reader finds an entry it just read out of `settings.json`, and refuses
   a fabricated entry;
4. the **installed** reader sees a package known to be present in `node_modules`, and
   refuses a fabricated name. With **no** known-present package there is no needle at all,
   and the gate says **BLIND** rather than report a clean zero.

Each proof prints a `NEEDLE ...` line. A needle that does not fire exits 2 — it does not
downgrade to a confident-looking absence.

## Edge cases (each is a case in the mutation suite)

| Situation | Behaviour |
| --- | --- |
| no Pi at all under the home | **SKIP** (exit 3), never a pass |
| `settings.json` present but no npm install tree | **BLIND** — packages may come from a global npm tree, so installation is not determinable here; refusing would be a false refusal (§11.4.201(1)) |
| npm manifest deleted while `node_modules` exists | **BLIND** — the direct-dependency set cannot be enumerated |
| `settings.json` malformed | **BLIND** |
| `node_modules` empty, manifest intact | **BLIND** — no needle, so "nothing installed" and "blind reader" are the same reading |
| a declared required package uninstalled | **FAIL** `DECLARED-NOT-INSTALLED` |
| an installed package with no declaration row | **FAIL** `INSTALLED-NOT-DECLARED` |
| an in-tree source wired nowhere | **FAIL** `IN-TREE-EXTENSION-NOT-WIRED` |
| an in-tree source wired only from the extensions directory | `WARN` — accepted as a genuine load path, with the missing `packages` entry reported |
| an in-tree source directory no row declares | `WARN` — no declaration, no enforceable obligation yet |
| a declared `optional` package absent | `INFO`, no failure — its group is not counted missing either |
| a declared path source whose directory has not landed | `INFO` `source-absent` — §11.4.3 SKIP, not a failure |
| an `external` row absent **with** its reason | `INFO`, no failure — the exemption is real |
| the same row absent **without** a reason | **FAIL** `UNEARNED-EXEMPTION` |
| an `alternate`-only group with no installed member | **FAIL** `GROUP-UNSATISFIED` |
| a row with an unknown class | **FAIL** `UNKNOWN-CLASS` (and the row is treated as `required`, the conservative default) |
| a row with the wrong field count | **BLIND** (fail-closed; a mangled row would drop a real entry) |

## Internal behaviour

1. arguments and paths resolve (`--root`, `--home`, and every override); a missing home or
   an unreadable declaration file is a usage error (exit 2).
2. both TSVs are validated for field count **before** any read loop, so a malformed file
   never half-populates the identity space.
3. the declaration rows are loaded into parallel arrays with one normalised identity
   (`npm:<name>` and `<name>` are one key; a trailing `/` is stripped; case is preserved
   because npm names are case-sensitive — lowercasing would invent an identity).
4. the JSON sources are read by `python3 -I` (isolated), each emitting `DEP`/`PKG` records;
   a parse error is BLIND.
5. the four control needles fire.
6. I1, I2, I3 are evaluated; every `FAIL` names the package or directory and its
   remediation command.
7. one `VERDICT:` line, and the exit code follows from it.

The **installed** set is the direct-dependency set of the npm manifest **plus** the
`npm:` entries of `settings.json` that are physically present — not the flat listing of
`node_modules`. A Pi install tree holds every transitive dependency of every extension
(268 module directories on the reference host against 35 direct dependencies); treating
transitives as extensions would FAIL the gate on packages nobody declared and nobody can
declare. Direct dependencies plus registered entries is the set a Pi host actually loads.

## Related scripts

- `scripts/gates/cm_agent_extension_surface_complete.sh` — REGISTERED → DECLARED, the
  extension-directory classification, and the capability matrix (complementary).
- `scripts/agent_extensions/install_pi_required_packages.sh` — installs the declared
  required set and re-verifies both surfaces.
- `scripts/agent_extensions/pi_required_packages.tsv`, `host_pi_packages.tsv` — the
  declarations this gate reads.
- `scripts/gates/cm_extension_declaration_complete_mutation_test.sh` — the paired §1.1
  mutation suite.
- `docs/multi_subscription/EXTENSION_OWNERSHIP.md` — the ownership mandate.

## Last verified date

2026-12-07 — run against this repository and the reference host, twice in one session, on
two different host states. First: `VERDICT:FAIL` with one real `IN-TREE-EXTENSION-NOT-WIRED`
finding (`pi-msub` — source in the tree and declared as a package source, but the Pi host
loaded it from nowhere). Then, after the host wired it, `VERDICT:PASS` with all four control
needles fired, `I1 39/39`, `I2 35/35`, `I3 2/2`. That sequence is the gate doing its job on a
live change: the same tree gave the drift a FAIL, and the wiring a PASS. The earlier audit's
two `INSTALLED-NOT-DECLARED` findings (`@juicesharp/rpiv-todo`, `lumen-pi-extension`, and
also `pi-multi-account`) were declared between those runs and `I2` reports them clean. The
paired mutation suite reported `killed=16 survived=0` on both runs.
