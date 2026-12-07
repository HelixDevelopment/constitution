# con078_carrier_immune_block_honest_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T22:51:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The LIVE regression guard for CON-078. The `CARRIER_IMMUNE` block in
`scripts/multitrack/test_multitrack_sessions_pid_status.sh` OVERCLAIMED: it
listed `claude ... --output-format stream-json` among the "build word" carriers
and implied both patterns were load-bearing, while the WORKER half was measured
to be an EQUIVALENT MUTANT on the path that test drives — deleting only the
worker pattern left every leg GREEN (review R2-8, nit).

Layer (§11.4.226(1)): a process-doc Task whose whole acceptance criterion is the
accuracy of one comment block, floor `source`. The guard reads the block out of
the deployed artifact and grades exactly the claims the item names — including
that the block keeps NAMING the mutation leg that justifies it, because with one
half an equivalent mutant a mutation nobody can find is only a claim (§11.4.6).

## Prerequisites

- `bash`, `python3` (3.9+). Read-only; no temporary directory (§11.4.287).

## Usage examples

```bash
# the working-tree test script (manual look, and the GREEN/control polarity)
bash scripts/custody/guards/con078_carrier_immune_block_honest_live.sh

# the pre-fix blob the custody sandbox materialises for the RED polarity
git show 'ff5f6e16^:scripts/multitrack/test_multitrack_sessions_pid_status.sh' > /tmp/pre_pidst.sh
bash scripts/custody/guards/con078_carrier_immune_block_honest_live.sh \
     --artifact /tmp/pre_pidst.sh   # FAIL L2/L3/L4/L5

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-078
```

## Edge cases

- **Exactly one block.** The block is delimited by `# >>CARRIER_IMMUNE` /
  `# <<CARRIER_IMMUNE`, the same markers the `carrier-mut` leg keys on. Zero or
  two blocks is exit 2 — there is nothing to grade and a PASS there would be a
  bluff.
- **Comment markers are stripped before matching.** Without that, a clause that
  wraps across two comment lines (`The build half IS` / `# load-bearing`) is
  split by a `#` character and a present fact reads as absent — the
  §11.4.201(7)(c) instrument-path failure. That exact false FAIL was hit and
  fixed while writing this guard.
- **`pgrep -f` is the needle**, present in both polarities; a run that cannot see
  it exits 2 rather than reporting the honesty clauses as missing.
- **Exit 2** when the artifact is absent, unreadable, undecodable, or holds no
  single CARRIER_IMMUNE block.

## Internal behaviour

One `python3` read; the block body is de-commented and flattened, then matched
against four clauses. `N1` is the needle. `L2` (the stream-json overclaim is
gone), `L3` (the worker half is labelled an equivalent mutant on this path),
`L4` (the build half is stated as load-bearing) and `L5` (the `carrier-mut` leg
is named) are discriminating and all four fail on `ff5f6e16^`. Output is case
ids plus a `VERDICT:` line only, so the verdict signature is deterministic
across the harness's three GREEN iterations (§11.4.50).

## Related scripts

- `scripts/multitrack/test_multitrack_sessions_pid_status.sh` — the subject.
- `scripts/multitrack/test_multitrack_redpin_mutations.sh` — the `carrier-mut`
  leg the block must keep naming (it deletes the whole block and requires the RED
  leg to go red).
- `scripts/custody/record_custody_pairs.sh` — the harness that writes the pair.
- Sibling documentation guards from the same batch:
  `con272_readme_fixed_cell_revisions_live.sh`,
  `con111_faq_item10_states_shipped_live.sh`,
  `con428_secscan_readme_red_note_live.sh`.

## Last verified

2026-12-06 — RED on `ff5f6e16^:…test_multitrack_sessions_pid_status.sh`
(`FAIL L2`, `FAIL L3`, `FAIL L4`, `FAIL L5`, exit 1), control and GREEN on the
working tree (`VERDICT: PASS`, exit 0); the pair was recorded and the sweep
counts the item `complete`.
