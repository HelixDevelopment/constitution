# catalog-engine/lib/parse_shell.py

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
- [Derived fields](#derived-fields)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Parses a shell test script into a structured catalog record: `name`, `description`, `step_by_step`, source markers
(`RED_MODE`, `ab_pass_with_evidence`, `pc_assert`, the `FEATURE` annotation, `ATM-NNN`, `version`), and the section
banners that drive `step_by_step`.

The contract is §11.4.18-driven: **every field is DERIVED from the source text, never authored.** That is the
anti-bluff property the catalog depends on — a catalog of what a test *claims* to do would be worthless; a catalog of
what its source *declares* is auditable.

It is a **library**, not a CLI: it exposes `parse_shell_file(path, type_root)`.

It is also the module exercised by `validators/validate_catalog.py` against the good/bad fixture pair, which makes it
the one catalog-engine parser with a **self-validated oracle**.

## Prerequisites
- `python3` (stdlib only: `re`, `os`).
- An absolute path to a `*.sh` test file and the type-root tag to stamp onto the record.

## Usage examples
```python
from lib.parse_shell import parse_shell_file

rec = parse_shell_file("/abs/path/tests/test_stream_playback.sh", "shell-test")
```

## Derived fields
| Field | Source |
| --- | --- |
| `name` | the script identity as declared in its header |
| `description` | the header's description line |
| `step_by_step` | the section banners in the body, in order |
| `RED_MODE`, `ab_pass_with_evidence`, `pc_assert` | literal markers present in the source |
| `FEATURE` annotation | the feature annotation line, when present |
| `ATM-NNN` | the ticket id, when present |
| `version` | the declared version, when present |

## Exit codes
None — it returns a record dict. The `--selftest`/validator choreography belongs to
`validators/validate_catalog.py`, which owns the `0`/non-zero verdict vocabulary.

## Edge cases
- **Absent markers are absent, not false-by-default.** A record for a script with no `RED_MODE` marker carries no
  `RED_MODE`; reading "the field is missing" as "the test is not RED-capable" is an inference this module does not
  make.
- **`step_by_step` comes from banners, so a script with no banners has an empty step list** even if it performs
  several actions. That is a script-authoring finding, not a parser bug: the parser can only report structure the
  source declares.
- **The oracle for this module is a fixture pair, not a spec.** `golden_good_test.sh` must derive
  `bluff_proofed=True` / `physical_evidence=True` / `feature_class == audio_output`, and `golden_bad_test.sh` must
  derive `False` / `False` / `None`. Changing either fixture changes the oracle; changing the parser without re-running
  `validate_catalog.py` leaves the oracle unverified.
- **It reads only; it never executes the script it parses.** A test script that would be destructive to run is still
  safe to catalog.
- **A raw marker count is not a test count.** The same §11.4.201(7) discipline the other parsers carry: a count of
  `ATM-` tokens across a corpus is a lead; the per-file records are the finding.

## Internal behaviour
1. Read the file once, keeping line structure.
2. Parse the §11.4.18 in-source header block for `name`/`description` and the annotation/marker lines.
3. Scan the body for section banners, in file order, to build `step_by_step`.
4. Emit one dict in the §2 schema, stamped with the supplied `type_root`.

## Related scripts
- `scripts/catalog-engine/validators/validate_catalog.py` — the self-validating oracle for this module; run it after
  any change here.
- `scripts/catalog-engine/fixtures/golden_good_test.sh`, `fixtures/golden_bad_test.sh` — the fixture pair.
- `scripts/catalog-engine/lib/scan.py` — the caller.
- `Constitution.md` §11.4.18, §11.4.107(10), §11.4.201(7).

## Last verified
2026-12-05T09:00:00Z — verified through its oracle: `python3 scripts/catalog-engine/validators/validate_catalog.py` →
exit `0`, `VERDICT: GREEN — deriver is not bluffing`, asserting both the good and the bad fixture in both directions.
A direct `parse_shell_file` call was not made in this pass.
