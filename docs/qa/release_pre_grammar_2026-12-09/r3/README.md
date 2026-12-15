# Round 3 evidence — `<release>-pre-<N>` grammar (CON-2021) and its spotted items

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T00:00:00Z |
| Status | active |

## Table of contents

- [What was run](#what-was-run)
- [Files](#files)
- [Honest boundary](#honest-boundary)

## What was run

All runs are hermetic: `bwrap --dev-bind / / --unshare-net env -i PATH="$PATH" TMPDIR=<SCRATCH> ...`
(no network, no HOME, no ambient credentials), `nice -n 10`, fixture repositories under a `mktemp -d`.
No real release, tag or push was made. The published tags `helixconstitution-v74-pre-1` and
`helixconstitution-v74-pre-2` were read only (the carry gate run against this repository PASSes them).

| Step | Command | Result |
| --- | --- | --- |
| RED, round-3 changes on the round-2 artifact | `SRC_OVERRIDE=<round-2 scripts/release/release_all.sh> bash tests/release/test_release_pre_grammar.sh` | 8 FAIL (B16, G1, G2, G4, N2, C20, E1, E0) |
| RED, B17/B17b on the pre-fix discovery | mutants M32 (dotted-only pattern restored) and M33 (anchor dropped) in `mutants_r3.txt` | B17 / B17b FAIL on each. The first plain run also failed B17/B17b, but its fixture lacked a remote, so that run is not cited as RED |
| RED, O-3 before the changelog fix | `bash tests/release/test_release_changelog.sh` | 4 assertion FAILs, plus 1 FAIL for the M4 anchor that does not exist before the fix |
| RED, O-2 before the carry fix | `bash scripts/gates/cm_release_tag_carry_mutation_test.sh` | 4 META FAIL |
| GREEN x2 | `bash tests/release/test_release_pre_grammar.sh` | 125/0, twice |
| Mutants | `bash tests/release/test_release_pre_grammar_mutants.sh` | 33 killed, 0 survived (M0 control passes) |
| GREEN changelog + M4 | `bash tests/release/test_release_changelog.sh` | 63/0, 4 mutants caught |
| GREEN carry gate + O-2 mutant | `bash scripts/gates/cm_release_tag_carry_mutation_test.sh` | 33 cases, all pass |
| Regression | `bash tests/release/test_release_all.sh` | 138/0 |

## Files

The `.txt` files are the raw outputs, copied by `mask_and_hash.sh` with the scratch root masked as
`<SCRATCH>` and the login name as `<U>`; `SHA256SUMS` covers them, the script and this README.

## Honest boundary

These runs prove the engine and its tools behave as the tests state on fixture repositories. They do
not prove a real release: none was cut. Whether `N` restarts at 1 for each release (CON-2026) and whether
the next id after `REL-pre-N` is `REL` (CON-2027) are operator decisions still owed; the code and the
tests implement the interpretation and say so.
