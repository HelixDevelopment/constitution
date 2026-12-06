# live_artifact_probe.sh
**Revision:** 1
**Last modified:** 2026-12-06T19:20:00Z

## Overview

The `--runtime-probe` consumer DATA for the runtime-class custody pairs. It drives
the LIVE deployment target (`live_artifact_target.py`) and reports what the target
says about itself — its identity, the fingerprint of the artifact it currently has
installed, and the command that runs the item's guard against that installed
artifact. The custody harness (`record_custody_pairs.sh`) then runs that command
itself, which is what makes `runtime` a class **derived from a live target's own
report** rather than a flag the caller asserted (§11.4.226(2), §11.4.289(D)).

One probe serves every item. The item-specific facts — subject, guard, the commit
that landed the fix, and the deployment root — are DATA in `live_items.tsv`, and
the item is named by `$CUSTODY_LIVE_ITEM`. Copies of this file per item would be a
byte-identical fork (§11.4.251), so the variation lives in the table.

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
- **A row that is not exactly 5 tab-separated fields** — exit 2. A malformed table
  is a config error, not a verdict.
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
   target_root); every field must be non-empty.
2. Ensure ONE live target for that root: probe its socket with an `identity`
   request; start a detached target only if nothing answers.
3. Ask the target to `deploy` the phase's spec — `git:<prefix_ref>^:<subject>` for
   `red`, `file:<repo>/<subject>` for `ctl`/`green` — and print the three
   `key=value` lines verbatim from the answer. The probe never computes, adjusts or
   defaults any of them.
4. Raw target output is kept at `<target_root>/probe-<phase>.out` for audit.

## Related scripts

- `scripts/custody/probes/live_artifact_target.py` — the live target this drives.
- `scripts/custody/probes/live_items.tsv` — the per-item data table.
- `scripts/custody/probes/con020_pretrap_window_probe.sh` — the CON-020 probe, which
  predates this one and drives its own target; that item is not in this table.
- `scripts/custody/guards/con128_supervisor_watch_orphan_live.sh`,
  `.../con071_sessions_dash_noargs_live.sh`,
  `.../con116_review_record_genuine_dash_live.sh` — the guards the rows name.
- `scripts/custody/record_custody_pairs.sh` — the harness that consumes
  `--runtime-probe`.
- `docs/scripts/record_custody_pairs.md` — the harness guide.

## Last verified

2026-12-06 — CON-128, CON-071 and CON-116 were recorded at `runtime` class through
this probe; the harness reported `PAIR: <id> OK class=runtime red_rc=1 ctl_rc=0
green_rc=0x3` for each, on distinct fingerprints.
