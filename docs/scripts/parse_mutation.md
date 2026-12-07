# catalog-engine/lib/parse_mutation.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T14:55:29Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Derivation rules it applies](#derivation-rules-it-applies)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Parses the §1.1 paired-mutation file into **one catalog record per mutation block**. The canonical mutation-block
idiom is `— CM-<ID> mutation: <what-the-mutation-does> —`, the banner the meta-test prints before mutating a source
file, asserting the paired gate FAILs, then restoring.

Each block becomes one record (`type=meta-test-mutation`) carrying a `pairs_gate` field: the `CM-<ID>` that the
mutation breaks. **The gate↔mutation pair is the catalog relationship that proves a gate is not a bluff gate**
(§11.4.107(10) / §11.4.120).

This module is a **library**, not a CLI: it exposes a parse function. All behaviour below is read from its source and
its companion test.

## Prerequisites
- `python3` (stdlib only: `re`, `os`).
- An absolute path to the meta-test file (`meta_test_false_positive_proof.sh`) and a type-root tag.

## Usage examples
```python
from lib.parse_mutation import parse_mutation_file

records = parse_mutation_file("/abs/path/meta_test_false_positive_proof.sh", "meta-test-mutation")
for r in records:
    print(r["id"], "pairs with", r["pairs_gate"])
```

## Derivation rules it applies
Measured from the module's header and its companion test:

- **One record per distinct gate**: a gate appearing in several mutation blocks yields one record, and the **first
  block wins**.
- **`expect_prebuild_fail` window of 12 lines**: the `expect_prebuild_fail` marker is associated with a mutation block
  only within a 12-line window, so a distant `expect_prebuild_fail` does not attach to the wrong block.
- **ATM id extraction**: an `ATM-NNN` ticket id present in the block is carried onto the record.
- **Gate-header description inheritance**: when the block does not restate a description, it inherits the paired
  gate header's description.
- **The shell quote that closes the banner is not description text (CON-085).** The banner lives inside a shell
  string (`echo "— CM-X mutation: …"`), so the character after the description is the string terminator. When the
  banner carries its closing em-dash the description is bounded before that quote; when it does **not**, the
  end-of-line branch is the only bound and the closing quote would be captured (`remove the guard"`). The module
  strips a trailing quote only when it leaves its own kind **unbalanced** in the captured text, so a description
  that legitimately ends with a balanced pair (`rename "guard" to "check"`) is kept intact.
- **An unreadable path is refused**, not silently treated as zero mutations.

## Exit codes
None — the module returns records (or raises/returns an empty set for an unreadable path as its caller expects). The
companion test script owns the `0` / `1` / `2` vocabulary
(`0` every check passed and every mutant killed, `1` a check failed or a mutant survived, `2` environment error).

## Edge cases
- **This module was untested until CON-083, and the manifest row that claimed it was tested was wrong.** Measured
  fact from the test's own header: the full-suite manifest row said
  `"imported by parse_gate.py; tested by scripts/catalog-engine/tests"`, but `parse_gate.py` only mentions this module
  in a **comment**, the real importer is `scan.py`, and the only test in that directory covers `parse_gate.py`. A
  manifest row is a claim, not evidence (§11.4.262) — this is the class of defect the companion test exists to close.
- **The 12-line window is a heuristic boundary, and it is the one most likely to be got wrong by a reader.** A
  mutation block whose `expect_prebuild_fail` sits 13 lines away will parse **without** that association, and the
  record will look healthy. If you extend a mutation block, keep the marker inside the window.
- **First-block-wins means a duplicated gate id is silent in the record set.** Two blocks for one gate produce one
  record; the duplicate is visible in the source, not in the catalog. Do not read the record count as the block
  count.
- **A raw `CM-*` token count is not a mutation count.** Measured at design time: 649 raw `CM-*` tokens in the mutation
  file but only 570 mutation **definitions** via the em-dash banner idiom; the remainder are cross-reference
  mentions. §11.4.201(7): a count is a lead, the lines are the finding.
- **The parser derives; it does not judge.** Whether the mutation genuinely proves the gate non-bluff is the
  meta-test's job and the reviewer's call.

## Internal behaviour
1. Read the file once, keeping line numbers.
2. Locate em-dash mutation banners `— CM-<ID> mutation: … —` and open a block at each.
3. Within each block, look ahead at most 12 lines for `expect_prebuild_fail`; extract an `ATM-NNN` id if present;
   inherit the gate header's description when the block carries none.
4. Emit one record per **distinct** gate id (first block wins), in the §2 schema plus `pairs_gate`.

## Related scripts
- `scripts/catalog-engine/lib/parse_gate.py` — the gate side of the same relationship; shares the `CM-<ID>` id space.
- `scripts/catalog-engine/lib/scan.py` — the caller.
- `scripts/catalog-engine/tests/test_parse_mutation.sh` — the behaviour + paired-mutation suite built for this module
  under CON-083 (10 checks; every mutant must be killed).
- `docs/scripts/audit_gate_mutation_pairing.md` — the audit that consumes the same pairing.
- `Constitution.md` §1.1, §11.4.107(10), §11.4.120, §11.4.201(7), §11.4.262.

## Last verified
2026-12-05T09:00:00Z — `bash scripts/catalog-engine/tests/test_parse_mutation.sh` → exit `0`,
`RESULT: passed=10 failed=0`, with all four shown mutants killed
(`no_count_form`, `gap_flip`, `crash_missing`, `line0`).
