# mechanical/residue_scan.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Default markers](#default-markers)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Scans a tree for paired-mutation residue (§11.4.84) without drowning in the self-references that make a naive scan
useless. It prints `file:line:content` for each hit and a one-line machine-readable summary.

The problem it solves is a specific one: "grep the working tree for mutation markers before committing" is a fixed
recipe run before every commit, and every hand-run produces the same two false positives — the governance document
that **defines** the marker strings, and the **scanner itself**, which must contain them in order to search for them.
A scan whose output is permanently noisy gets ignored, then disabled, and then the one real residue lands in a
commit.

The fix is an **allowlist supplied as data**, not hardcoded here: a file can legitimately contain a marker for
exactly two reasons — it defines the marker (a rule, a manual, this scanner) or it plants one on purpose (a mutation
test's fixtures) — and both are **project** facts, not universal ones (§11.4.35 / §11.4.177). Only this tool's own
directory is auto-excluded, because that is a fact about the tool itself.

## Prerequisites
- `bash`, `grep`, `find`, `file` (binary detection).
- A tree to scan.

## Usage examples
```bash
# the pre-commit shape: scan the docs tree, prove the scan can see
bash scripts/mechanical/residue_scan.sh --tree docs/scripts --control-needle 'Exit codes'

# a project allowlist carried as data, plus one extra marker
bash scripts/mechanical/residue_scan.sh --tree . \
  --marker 'MUTATED for paired' --allow 'Constitution.md' --allow 'docs/research/**' \
  --control-needle '## Overview'

# mark a never-matching allow glob as a finding (an allowlist must not rot into a disabled scanner)
bash scripts/mechanical/residue_scan.sh --tree scripts --strict-allow
```

Flags: `--tree DIR`, `--marker STR`… (repeatable), `--markers-from FILE`, `--allow GLOB`… (repeatable, relative to
`--tree`), `--allow-from FILE`, `--strict-allow`, `--control-needle STR`, `--no-default-markers`.

`<tree>/.mech-residue-allow` is read automatically when it exists, so a project can carry its exemption list beside
its sources instead of on every command line.

## Default markers
`MUTATED for paired` · `// always pass` · `# always pass` · `MUTATION-MARKER` · `_mutated_` · `XXX-MUTATION`

`--no-default-markers` restricts the scan to the markers given on the command line.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | the scan **ran** and found no residue outside the allowlist |
| `1` | residue found (or, with `--strict-allow`, a stale allow pattern) |
| `2` | the scan **could not run** — missing tree, unreadable list file, no markers, or a `--control-needle` the scan failed to find |

## Edge cases
- **Scanning the tool's own directory reports nothing and exits 2.** Measured 2026-12-05:
  `--tree scripts/mechanical --control-needle 'mech_die'` → exit `2`,
  `scanned=17 examined=0 self_excluded=17 markers=6 allow_patterns=0 residue=0 stale_allow=0 control=found` followed by
  `ERROR: every file was excluded (self=17, allow patterns=0) — the scan examined nothing, so its empty result is not
  a clean result`. This is the guard working: a scan whose every file was excluded cannot report `residue=0`.
  The control needle was **found**, which proves the instrument can see — and the examined=0 check still refuses,
  because seeing a needle in an excluded file proves nothing about the residue question.
- **The same tool on a real tree exits 0.** Measured 2026-12-05:
  `--tree docs/scripts --control-needle 'Exit codes'` → exit `0`,
  `scanned=381 examined=381 self_excluded=0 markers=6 allow_patterns=0 residue=0 stale_allow=0 control=found`.
- **`--control-needle` is mandatory in spirit, not in syntax.** Omit it and the tool cannot prove it is able to see;
  omitting it on a tree where the pattern has drifted is how "no residue" becomes a guess (§11.4.273).
- **A stale allow pattern is a warning by default and a finding under `--strict-allow`.** The allowlist is audited in
  turn precisely so it cannot quietly grow until it disables the scanner.
- **Binary files are skipped** (`examined` counts them out) — a marker inside a compiled artefact is not source
  residue.
- **The tool prints hits; it does not classify them.** Whether a hit is real residue or an intentional fixture is
  the reader's call (§11.4.274(d)).

## Internal behaviour
- Enumerates files under `--tree`, skipping binaries and everything matching `--allow` / `.mech-residue-allow`, and
  always skipping this tool's own directory.
- Runs one `grep -F` pass per marker over the examined set, emitting `file:line:content`.
- Evaluates the control needle with the **same** grep invocation as the markers, so the control exercises the real
  path.
- Prints a single summary line with `scanned=`, `examined=`, `self_excluded=`, `markers=`, `allow_patterns=`,
  `residue=`, `stale_allow=`, `control=` — every field a reader needs to audit the zero.
- Refuses (`mech_die` → exit 2) when `examined=0`, when no markers remain, or when the control needle is absent.

## Related scripts
- `scripts/mechanical/census_query.sh` — the general census; carries the **negative** needle this tool lacks.
- `scripts/mechanical/anchor_census.sh` — positive needle only.
- `scripts/mechanical/lib/mech_common.sh` — `mech_die`, `read_list_into`, the exit vocabulary.
- `scripts/mechanical/tests/test_residue_scan.sh` — 39 assertions; the self-reference case is exercised against the
  **real** tool directory rather than a fixture.
- `Constitution.md` §11.4.84, §11.4.201, §11.4.273, §11.4.274.

## Last verified
2026-12-05T09:00:00Z — both directions live: `scripts/mechanical` → exit `2` (every file self-excluded, control
found); `docs/scripts` → exit `0`, `scanned=381 examined=381 residue=0 stale_allow=0 control=found`.
`test_residue_scan.sh` → `39 passed 0 failed`.
