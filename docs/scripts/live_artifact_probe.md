# live_artifact_probe.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-06 |
| Last modified | 2027-01-01T00:00:00Z |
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

The `--runtime-probe` consumer DATA for the runtime-class custody pairs. It drives
the LIVE deployment target (`live_artifact_target.py`) and reports what the target
says about itself — its identity, the fingerprint of the artifact it currently has
installed, and the command that runs the item's guard against that installed
artifact. The custody harness (`record_custody_pairs.sh`) then runs that command
itself, which is what makes `runtime` a class **derived from a live target's own
report** rather than a flag the caller asserted (§11.4.226(2), §11.4.289(D)).

One probe serves every item. The item-specific facts — subject, guard, the commit
that landed the fix, the deployment root and the support trees that must travel
with the artifact — are DATA in `live_items.tsv`, and the item is named by
`$CUSTODY_LIVE_ITEM`. Copies of this file per item would be a byte-identical fork
(§11.4.251), so the variation lives in the table.

## Prerequisites

- `python3` (3.9+), `git`, `sha256sum`, `grep` on `PATH`.
- `scripts/custody/probes/live_artifact_target.py` (the shared live target) and
  `scripts/custody/probes/live_items.tsv` (the data table) beside this script.
- The item's guard must be executable — it is invoked as
  `<guard> --artifact <installed artifact>` by the target's guard template.
- The repository must contain the pre-fix revision and the current subject: the
  probe reads `git show <prefix_ref>^:<subject>` for the RED phase.

## Usage examples

```bash
# one phase at a time, exactly as the harness calls it
CUSTODY_LIVE_ITEM=CON-128 bash scripts/custody/probes/live_artifact_probe.sh red
CUSTODY_LIVE_ITEM=CON-128 bash scripts/custody/probes/live_artifact_probe.sh ctl
CUSTODY_LIVE_ITEM=CON-128 bash scripts/custody/probes/live_artifact_probe.sh green

# shut this item's target down when finished
CUSTODY_LIVE_ITEM=CON-128 bash scripts/custody/probes/live_artifact_probe.sh --stop

# through the custody harness (writes the pair; --check observes only)
bash scripts/custody/record_custody_pairs.sh --check --item CON-128 \
     --evidence-class runtime \
     --runtime-probe "env CUSTODY_LIVE_ITEM=CON-128 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **No `$CUSTODY_LIVE_ITEM`** — exit 2. The probe never guesses which item it
  drives.
- **Unknown item id** — exit 2, naming the table it searched.
- **A row that is not 5 or 6 tab-separated fields** — exit 2. A malformed table
  is a config error, not a verdict. (The sixth column is OPTIONAL: it carries the
  support trees, and a row with five fields declares none.)
- **A row whose sixth column names a support tree the repository does not have** —
  the target refuses the deployment with `mirror source is not a directory`, so the
  probe exits 2 and the harness refuses the pair. A deployment that cannot carry
  the tree its artifact resolves would observe a different decision than the one
  the artifact makes in place.
- **A target that is ALREADY RUNNING for that root** — the probe reuses it, so the
  trees it was started with are the ones it copies; a changed sixth column takes
  effect only after that target is stopped (`--stop`) and a fresh one starts. A
  stale target is never silently restarted, because its `pid` is part of the
  identity the harness compares across phases.
- **The target refuses the deployment** (`status=` in the answer) — exit 2 with
  the target's own reason; the harness treats a non-zero probe as a refusal.
- **No `target=`/`fingerprint=`/`guard_cmd=` in the answer** — exit 2. A probe that
  reports none of the three cannot support runtime-class evidence.
- **A target that died between phases** — a fresh one is started, so its `pid` (part
  of the identity) changes and the harness REFUSES the pair rather than passing it:
  the safe failure (§11.4.101).
- **`ctl` and `green` deploy identical bytes on purpose**, so the target reports an
  identical `target=` and `fingerprint=` for both; the harness requires exactly
  that, because a control needle that does not cover the GREEN's target certifies
  nothing.

## Internal behaviour

1. Resolve the item's row from the table (id, subject, guard, prefix_ref,
   target_root, and the optional mirrors column); every required field must be
   non-empty.
2. Ensure ONE live target for that root: probe its socket with an `identity`
   request; start a detached target only if nothing answers. The row's mirrors are
   forwarded as one `--mirror` argument each; the target copies them into the
   deployment root on every deploy, so the artifact resolves its library and its
   configuration through its own location exactly as it does in the tree.
3. Ask the target to `deploy` the phase's spec — `git:<prefix_ref>^:<subject>` for
   `red`, `file:<repo>/<subject>` for `ctl`/`green` — and print the three
   `key=value` lines verbatim from the answer. The probe never computes, adjusts or
   defaults any of them.
4. Raw target output is kept at `<target_root>/probe-<phase>.out` for audit.

## Directory subjects and the target seam

A row's subject may be a directory (CON-252 row: `docs/optimization/.mermaid_assets`); the target deploys and fingerprints it as a tree. `CUSTODY_LIVE_TARGET_PY` names a different target script (default: `live_artifact_target.py` beside the probe); it is a test seam so `record_custody_pairs_tree_subject_test.sh` can observe mutated copies.

## Related scripts

- `scripts/custody/probes/live_artifact_target.py` — the live target this drives.
- `scripts/custody/probes/live_items.tsv` — the per-item data table.
- `scripts/custody/probes/con020_pretrap_window_probe.sh` — the CON-020 probe, which
  predates this one and drives its own target; that item is not in this table.
- `scripts/custody/guards/con128_supervisor_watch_orphan_live.sh`,
  `.../con071_sessions_dash_noargs_live.sh`,
  `.../con116_review_record_genuine_dash_live.sh`,
  `.../con147_dash_nproc_live.sh`, `.../con149_dash_echo_live.sh`,
  `.../con513_render_placeholder_live.sh`,
  `.../con514_render_verdict_vocab_live.sh`,
  `.../con515_gitea_token_binding_live.sh` — the guards the rows name.
- `scripts/custody/record_custody_pairs.sh` — the harness that consumes
  `--runtime-probe`.
- `docs/scripts/record_custody_pairs.md` — the harness guide.

## Last verified

2026-12-06 — CON-513, CON-514 and CON-515 were recorded at `runtime` class through
this probe, the first rows to use the sixth column: the target copied
`scripts/full_suite` (CON-513, CON-514) and `scripts/release` + `config/forge`
(CON-515) into the deployment root, and the harness reported `PAIR: <id> OK
class=runtime red_rc=1 ctl_rc=0 green_rc=0x3` for each on distinct fingerprints.
CON-128, CON-071 and CON-116 were recorded the same way before that.
