# Audit Manual — `scripts/audit/` (zero-findings sweep + sourced-shell-library resolver)

**Revision:** 2
**Last modified:** 2026-12-07T17:42:50Z

## What this component is for

`scripts/audit/` holds the repository's **§11.4.261 mechanical zero-findings audit sweep** and the
one helper it needs to avoid a false positive.

| File | Role |
| --- | --- |
| `zero_findings_sweep.sh` | The sweep. Iterates the **closed ten-class** finding vocabulary over the tracked tree and emits a machine-readable JSONL ledger (§11.4.261(B)) and/or a per-class summary. |
| `sourced_shell_libs.py` | Resolver the `weak_spot` class uses: prints the repository-relative path of every shell file that at least one other shell file **sources**. Without it the `weak_spot` detector reports "shell entrypoint never enables `set -u`" against files that are *sourced*, where `set -u` would mutate the **caller's** shell — a behaviour change, not hardening. |

The distinction the component exists to protect is §11.4.201(7)(a): a **carrier** that merely
*mentions* a shape is not the shape. A `TODO` in prose documentation is not a code finding; a
`guardrails:allow` escape is not a weakness; a `SKIP-OK reason=…` skip is not a skipped test.

## Prerequisites

- `bash`, `git` (optional — there is a `find` fallback when the root is not its own repository)
- `grep`, `awk`, `sed`, `sort`, `cut`, `sha256sum`, `mktemp`
- `python3` — **only** required by the `weak_spot` class, through `sourced_shell_libs.py`
- `docs/findings/zero_findings_class_kinds.tsv` — the code-vs-register class-kind registry. Required
  by `--summary` / `--summary-only`; a missing or malformed registry exits **2** rather than emitting
  one ambiguous total. It is resolved from **the script's own repository**, never from `--root`,
  because the *kind* of a class is a property of the sweep's vocabulary, not of the scanned tree.

## Usage

```
zero_findings_sweep.sh [--root <dir>] [--out <file>] [--summary]
                        [--summary-only] [--class-kinds <f>] [--quiet] [--selftest]
```

| Flag | Effect |
| --- | --- |
| `--root <dir>` | Project root to scan. Default: the repository containing the **script** (resolved from the script's own location, never the caller's cwd). |
| `--out <file>` | Write the JSONL ledger to `<file>` **atomically** (temp file + rename). Default: ledger on stdout. |
| `--summary` | Print the `<class>\t<count>` lines plus the two METRIC lines to **stderr** (informational; does not change the ledger). |
| `--summary-only` | Print **only** the summary to stdout: per-class lines in closed-vocabulary order, then `CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT`. Emits no ledger. **This is the mode the ratchet snapshot is generated from.** |
| `--class-kinds <f>` | Class-kind registry. Required by the two summary modes. |
| `--quiet` | Suppress the informational stderr report. |
| `--selftest` | Run the golden-good / golden-bad / negative-control fixtures and exit 0 only when all three hold. Writes no ledger. |

### Example 1 — prove the detectors are wired (`--selftest`)

Run this first. A sweep that reports the same number on a clean tree and a dirty tree is exactly the
false-negative PASS that §11.4.201 forbids, so the sweep self-validates before you trust any count.

```bash
bash scripts/audit/zero_findings_sweep.sh --selftest
```

Executed on this checkout, exit code **0**, final line:

```
selftest: golden-good=OK golden-bad=OK negative-control=OK (bad_findings=11, classes_detected=10/10)
```

`classes_detected=10/10` is the load-bearing assertion: the golden-bad tree plants one violation per
class, and a class that stops firing fails the selftest. The negative-control tree is the §11.4.201(1)
false-positive guard — look-alikes (a `TODO` in prose, a guarded `rm -rf "${D:?}"`, a `SKIP-OK
reason=…`, a gate that *can* fail) MUST report zero findings.

### Example 2 — the per-class ledger summary (`--summary-only`)

```bash
bash scripts/audit/zero_findings_sweep.sh \
  --summary-only \
  --class-kinds docs/findings/zero_findings_class_kinds.tsv
```

Executed on this checkout, exit code **0**, output:

```
shortcoming	0
gap	451
weak_spot	17
danger_zone	4
todo_fixme_placeholder	0
skipped_test	0
bluff	0
unresolved_item	528
divergent_stale_orphan	0
uncatalogued_antipattern	0
CODE_TOTAL	549
UNIMPLEMENTED_GATE_DEBT	451
```

### Why there are two totals and no single TOTAL

The closed vocabulary mixes two **incompatible measurements**. Summing them made the total meaningless
as a code-debt number — measured 2026-12-06, 585 of 1885 rows were registry rows, i.e. 31 % of the
"code findings" were not code at all. So the summary reports them apart:

- **`CODE_TOTAL`** — the 9 of 10 classes that are findings an auditor found **in the tree**.
- **`UNIMPLEMENTED_GATE_DEBT`** — the `gap` class: `CM-*` gate names promised in
  `scripts/gates/gate_ledger_deferrals.tsv` with **no implementation**. Real debt, ratcheted, but
  never called a code finding.

Which classes are register-kind is **data** (`zero_findings_class_kinds.tsv`, one
`<class>\t<kind>` row per class, kind ∈ `{code, register}`). An unlisted class counts as **CODE** —
the conservative direction, so a newly added class inflates the visible code number instead of hiding
inside a register bucket. Each metric carries its **own** ceiling in the ratchet snapshot; neither can
borrow the other's headroom.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Sweep completed. **Findings may still exist** — the *ratchet* decides tolerance, not this exit code. |
| `1` | `--selftest` contract violated: a detector is dead, or a fixture bled. |
| `2` | Environment/usage error: bad argument, unreadable root, unwritable `--out`, or a missing/malformed/unknown class-kind registry. |

Note the trap: exit `0` does **not** mean clean. Read `CODE_TOTAL` and compare it with the ratchet
ceiling. `--selftest` is the only mode whose exit `0` means "the instrument works".

## Failure modes

1. **`sourced-shell-library resolver exited 2` — observed, and benign by design.**
   Running `--selftest` prints this warning three times:

   ```
   warning: sourced-shell-library resolver exited 2; no library exclusion applied (weak_spot counts every candidate)
   python3: can't open file '.../golden_good/scripts/audit/sourced_shell_libs.py': [Errno 2] No such file or directory
   ```

   The resolver is invoked relative to the tree being scanned, and the disposable `mktemp -d` fixture
   trees do not contain it. The sweep **degrades loudly and honestly**: `weak_spot` then counts every
   candidate, so the golden-bad fixture can only over-report, never under-report. This is a fixture
   artefact, not a defect in the real run — a real `--root` that *does* contain `scripts/audit/`
   resolves normally. Same warning shape appears if you point `--root` at a project that has no
   `scripts/audit/sourced_shell_libs.py` of its own:

   ```bash
   bash scripts/audit/zero_findings_sweep.sh --root /some/other/project --quiet
   ```

2. **Exit 2 from a missing class-kind registry.** `--summary` and `--summary-only` **require**
   `--class-kinds`. Omit it and the sweep refuses with exit 2 rather than emitting an ambiguous single
   total (§11.4.6). Supply the default path explicitly:
   `--class-kinds docs/findings/zero_findings_class_kinds.tsv`.

3. **`--root` is not the caller's cwd.** The default root is the repository holding **the script**, not
   the shell's working directory. Running the sweep from a subdirectory scans the same tree either way;
   passing a wrong `--root` silently scans the wrong tree and reports a clean result for it. Pass
   `--root .` only when `.` really is the tree you mean.

4. **Zero rows read as clean.** If the sweep cannot read the tree it may emit no findings. Before
   trusting a zero, confirm with a control needle (§11.4.201(7)(b), §11.4.273): plant a known marker
   and confirm `shortcoming` or `todo_fixme_placeholder` moves off zero, then remove it.

## What this manual does not cover

- The **ratchet** itself (`CM-ZERO-FINDINGS-MONOTONE-RATCHET`) and its snapshot file — see
  `scripts/gates/` and the §11.4.261 ratchet documentation.
- The **ten detector implementations** in detail. The authoritative description of each class is the
  in-source block of `zero_findings_sweep.sh` (`--help` prints it).
- `sourced_shell_libs.py` as a standalone tool. Its own docstring defines the exact sourcing
  grammar; it is documented here only as the `weak_spot` dependency.

## Related

- `scripts/audit/zero_findings_sweep.sh` — the sweep (`--help` prints the full in-source contract)
- `scripts/audit/sourced_shell_libs.py` — the sourced-library resolver
- `docs/findings/zero_findings_class_kinds.tsv` — the code-vs-register registry
- `scripts/gates/gate_ledger_deferrals.tsv` — the source of the `gap` class
- `tests/audit/test_zero_findings_sweep.sh` — the paired §1.1 mutation suite
- `docs/manuals/gate_system_manual.md` — how the gate family consumes a sweep verdict
