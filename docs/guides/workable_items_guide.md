# Workable-Item Tracker — Task Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:56:49Z |
| Status | active |
**Status summary:** Task-oriented walkthroughs for the jobs people actually do against `scripts/workable-items/`: open, close, diagnose a refusal, repair drift, re-import state, and audit.
**Authority:** Constitution §11.4.93 and the composed anchors named in the [manual](../manuals/workable_items_manual.md). The code governs where this guide and it disagree.
**Scope:** Universal (§11.4.17).

Related: [user manual](../manuals/workable_items_manual.md) · [FAQ](../faq/workable_items_faq.md)

## Table of contents

- [Conventions used here](#conventions-used-here)
- [Job 1 — Add an item](#job-1--add-an-item)
- [Job 2 — Close an item with evidence](#job-2--close-an-item-with-evidence)
- [Job 3 — Why did my closure get refused](#job-3--why-did-my-closure-get-refused)
- [Job 4 — Repair drifted markdown](#job-4--repair-drifted-markdown)
- [Job 5 — Re-import state from a TSV](#job-5--re-import-state-from-a-tsv)
- [Job 6 — Read the tracker without changing it](#job-6--read-the-tracker-without-changing-it)
- [Job 7 — Reopen or reassign a closed item](#job-7--reopen-or-reassign-a-closed-item)
- [Job 8 — Audit closures and severity](#job-8--audit-closures-and-severity)

## Conventions used here

```bash
WI=scripts/workable-items/bin/workable-items   # always the binary, never a wrapper
DB=docs/workable_items.db                      # the live tracker in this repository
```

**Practise on a copy first.** Every destructive-looking job below is written so you can run it against `cp $DB /tmp/wi/wi.db` and substitute `--db /tmp/wi/wi.db`. Do that for anything you have not run before; the tool has no undo.

Every command prints why it refused on stderr and exits non-zero. Nothing is written on a refusal. Read the message.

## Job 1 — Add an item

**Goal:** a new `Queued` item in `Issues` with a traceable id.

```bash
$WI add Bug HIGH --db "$DB" \
  --title "§11.4.292 [ATM-NNN] Playback stalls after seek" \
  --description "Seeking within a live HLS stream stalls playback for 11 s then resumes; observed three times on the reference board with the same manifest." \
  --created-by Claude
```

Steps and what to know:

1. Positional arguments are `<type> <severity>`, in that order. Type is closed: `Bug`, `Feature`, `Task`.
2. `--title` is the heading text. If you want a specific ticket id, either put it in the title in the tracker's own convention or pass `--id <id>`; `--prefix <P>` controls the derived prefix when the id is auto-minted.
3. `--description` must clear the §11.4.91 floor: **≥ 6 words or ≥ 40 characters**. A one-liner is refused.
4. `--created-by` / `--assigned-to` take a canonical handle. Empty is legal and means "attribution not recorded" — it is not a user named "".
5. The item is created with `Status = Queued` and `current_location = Issues`. There is no flag to create it anywhere else.

**Verify:**

```bash
sqlite3 "$DB" "select atm_id, type, status, current_location from items \
  where title like '%Playback stalls after seek%';"
$WI validate --db "$DB"        # expect: validate: OK — N items, all invariants satisfied
```

If you also want the markdown to show it, regenerate: `$WI export --db "$DB"`.

## Job 2 — Close an item with evidence

**Goal:** move an item from `Issues` to `Fixed` with the right terminal status and a non-empty evidence record.

**Step 1 — pick the status keyword that matches the Type.**

| Type | Keyword | Resulting status |
| --- | --- | --- |
| `Bug` | `fixed` | `Fixed (→ Fixed.md)` |
| `Feature` | `implemented` | `Implemented (→ Fixed.md)` |
| `Task` | `completed` | `Completed (→ Fixed.md)` |
| any | `obsolete` | `Obsolete (→ Fixed.md)` |

Getting this wrong is refused before any write, and the message prints the correct command for you.

**Step 2 — know whether the item is a defect, and whether the reproduction gate applies.**

```bash
sqlite3 "$DB" "select reproduction_state, reproduction_surface from items \
  where atm_id='ATM-NNN' and current_location='Issues';"
sqlite3 "$DB" "select key,value from meta where key like 'repro_gate%';"
```

If the item is a `Bug` and the gate is armed (it is, in this repository — see the manual §5), a verified closure needs a reproduction record labelled `REPRODUCED`. Record it first:

```bash
$WI update --id ATM-NNN --db "$DB" \
  --reproduction-state reproduced-live \
  --reproduction-surface live-target \
  --reproduction-evidence qa-results/atmNNN/red.log \
  --reproduction-red-cmd "adb shell am start -a android.intent.action.VIEW -d <stream>" \
  --reproduction-env "board=rk3588 fw=1.0.0-dev-0.1.2" \
  --reproduction-signature "seek -> 11 s stall before first frame" \
  --investigation-state root-cause-found-with-evidence \
  --investigation-root-cause "segment index not refreshed on seek" \
  --investigation-evidence qa-results/atmNNN/root-cause.md \
  --states-updated-by Claude
```

**Step 3 — close.**

```bash
$WI close ATM-NNN --db "$DB" --status fixed --evidence qa-results/atmNNN/fixed.log
```

**Verify:**

```bash
sqlite3 "$DB" "select status, current_location from items where atm_id='ATM-NNN';"
# expect: Fixed (→ Fixed.md) | Fixed
sqlite3 "$DB" "select event_type, by, evidence_path from item_history \
  where atm_id='ATM-NNN' order by id desc limit 3;"   # expect a 'Fixed' row
$WI validate --db "$DB"
```

`close` does **not** regenerate the markdown. Run `$WI export --db "$DB"` (or the project's doc-sync wrapper) so `Fixed.md`, its summary and the HTML/PDF siblings follow.

## Job 3 — Why did my closure get refused

Work through this list in order. Every line is a real refusal path.

1. **Type ↔ status mismatch.** You passed `--status fixed` for a `Feature`. The message ends with a `correct command:` line; copy it.
2. **Item not in `Issues`.** Already closed, or the id is wrong. `close` says `item X not found in Issues (nothing to close)` or `already present in Fixed`.
3. **§11.4.292 — the record is not labelled `REPRODUCED`.** The refusal text names the state, the label, and the reasons, for example:
   `status "Fixed (→ Fixed.md)" is a VERIFIED closure but the reproduction record reproduced-live is labelled UNREPRODUCED (missing env; missing signature) — an UNREPRODUCED item may be PROVISIONAL-DONE (Ready for testing / In testing) but never VERIFIED (§11.4.292(B)/(D))`.
   The parenthesised list is the whole diagnosis: a missing field, a field starting with `UNCONFIRMED`, or `reproduced-host-fixture` on a `live-target` surface.
4. **§11.4.292 — `Bug` with `UNSET` and the gate armed.** Message: `Bug closed "…" with reproduction_state UNSET`. Record a record; do not reach for an exemption.
5. **Body ownership / round-trip guard.** `close: refusing (nothing written) — owned lines …`. The item's markdown body disagrees with the columns in a way the single-round-trip writer will not silently overwrite. Concurrent hand edits are the usual cause.
6. **Empty `--evidence`, or a path that does not resolve.** Two distinct checks: `close: --evidence is required (§11.4.5/§11.4.90 captured-evidence mandate)` when it is blank, and then the path must actually exist:
   `evidence "qa-results/x.log" does not resolve (well-formed path, but nothing exists there; resolved to "/abs/path/qa-results/x.log") — a closure's captured proof must be producible on demand (§11.4.5/§11.4.69/§11.4.123/§11.4.226). Capture the artefact first, then record the closure`.
   Both refusals happen before the DB is opened, so a refused closure leaves no trace at all.

Diagnostic sequence that answers most of these in one shot:

```bash
$WI diff --db "$DB" --issues docs/Issues.md --fixed docs/Fixed.md
sqlite3 "$DB" "select status, reproduction_state, investigation_state from items where atm_id='ATM-NNN';"
```

If you believe the refusal is wrong, that is a Bug against this tool — collect the exact stderr text and the three queries above into the report. Do not work around it with a direct `UPDATE`: the DB is the source of truth for everything else, and a hand-written row skips the history row that later audits rely on.

## Job 4 — Repair drifted markdown

**Symptom:** `validate` is fine but `diff` reports divergence, or the rendered documents show a stale `**Status:**` line, or an item's body is empty while its columns are populated.

**Step 1 — find out which direction drifted.**

```bash
$WI diff --db "$DB" --issues docs/Issues.md --fixed docs/Fixed.md   # DB vs markdown
$WI diff --db "$DB" --db-only                                       # DB-internal only
```

`diff` refuses to report without at least one markdown path (exit 1) precisely so you cannot mistake "no markdown read" for "in sync".

**Step 2 — choose the direction deliberately.**

| Situation | Direction | Command |
| --- | --- | --- |
| The markdown is authoritative (someone edited it and it is correct) | md → db | `$WI sync md-to-db --db "$DB" --issues docs/Issues.md --fixed docs/Fixed.md` |
| The DB is authoritative (markdown was hand-damaged) | db → md | `$WI sync db-to-md --db "$DB" --out-issues docs/Issues.md --out-fixed docs/Fixed.md` |
| Bodies are stale but columns are right (the ATM-627 class) | canonicalise bodies | `$WI repair-bodies --db "$DB" --dry-run` then without `--dry-run` |
| You want the whole doc set regenerated | regenerate | `$WI export --db "$DB"` |

**Step 3 — verify the repair.**

```bash
$WI repair-bodies --db "$DB" --dry-run    # expect: nothing to do
$WI diff --db "$DB" --issues docs/Issues.md --fixed docs/Fixed.md
$WI validate --db "$DB"
```

A round trip should be a no-op: running `sync md-to-db` then `sync db-to-md` must reproduce byte-identical markdown modulo whitespace. If it does not, that is the defect to report — do not paper over it with `export`.

## Job 5 — Re-import state from a TSV

**Goal:** apply many reproduction/investigation records in one atomic pass, typically after a batch of device runs.

**Step 1 — write the TSV with the exact header.** Tab-separated, this order:

```text
atm_id	location	reproduction_state	reproduction_surface
ATM-101	Issues	reproduced-live	live-target
ATM-102	Issues	UNREPRODUCED	
ATM-103	Fixed	reproduced-host-fixture	host-only
```

Rules the importer enforces:

- The header must match exactly, tabs not spaces.
- An empty state cell **leaves the block unchanged**; setting a detail cell while the state cell is empty is an error.
- Values outside the closed set are refused with the set printed (the input alias `blocked-no-device` is accepted and normalised).
- The whole file applies in one transaction: all rows or none. Re-running the same file is idempotent.

**Step 2 — dry run, then apply.**

```bash
$WI states import --db "$DB" --tsv states.tsv --by Claude --dry-run
$WI states import --db "$DB" --tsv states.tsv --by Claude
```

**Step 3 — verify.**

```bash
sqlite3 "$DB" "select reproduction_state, count(*) from items group by 1 order by 2 desc;"
$WI validate --db "$DB"
```

**Arming the gate** (a separate, one-time act):

```bash
$WI states freeze --db "$DB" --by Claude --dry-run
$WI states freeze --db "$DB" --by Claude
```

Arming exempts everything already closed and then refuses future verified closures of `Bug`s with `UNSET`. It is not reversible by re-running, so dry-run first and read the count.

## Job 6 — Read the tracker without changing it

All of these are read-only; none writes the DB.

```bash
$WI --help
$WI validate --db "$DB"
$WI diff --db "$DB" --db-only
$WI report --db "$DB" --by-status
$WI report --db "$DB" --by-type
$WI report --db "$DB" --by-severity
$WI report --db "$DB" --by-assigned
$WI report --db "$DB" --by-creator
$WI report --db "$DB" --obsolete-audit
$WI group list --db "$DB"
$WI classify --propose --db "$DB" --out /tmp/classify
```

`classify --propose` writes a review file and never the DB — that is its contract, not an oversight.

## Job 7 — Reopen or reassign a closed item

**Reopen** needs attribution, because a reopen is a demotion from `Fixed` and must say who did it and why:

```bash
$WI reopen --id ATM-NNN --db "$DB" \
  --why "defect reproduced again on 1.0.0-dev-0.1.2 after the fix landed" \
  --who AI --when 2026-12-04T17:00:00Z --incident qa-results/atmNNN/reopen.log
```

**Move** the same item between documents without reopening semantics:

```bash
$WI move --id ATM-NNN --db "$DB" --to Fixed --why "duplicate of ATM-999"
```

`move` sets `Status=Reopened` with §11.4.34 source attribution — it is not a status-preserving relocation.

If the same defect was already fixed once, reopening the original id is required; minting a second id splits one defect into two and silently avoids the reopen counter. Prefer `intake-match` when a report arrives from outside:

```bash
$WI intake-match --config cfg.yaml --report report.json --out decision.json    # dry run
$WI intake-match --config cfg.yaml --report report.json --out decision.json --apply
```

## Job 8 — Audit closures and severity

**Expired or unjustified closures** — the §11.4.90 audit checks that an `Obsolete` item carries a reason and a triple-check evidence path:

```bash
$WI report --db "$DB" --obsolete-audit
```

**Severity distribution** (informational only — severity is not a closed set, so outliers are expected):

```bash
$WI report --db "$DB" --by-severity
```

**A single item's whole story**, which is what you paste into a report:

```bash
sqlite3 -header -column "$DB" "select id, event_type, by, on_date, reason, evidence_path, occurred_at, occurred_at_source
  from item_history where atm_id='ATM-NNN' order by id;"
```

Read `occurred_at_source = 'UNKNOWN'` as *the event time was not knowable*, not as *the event did not happen*. `UNKNOWN` is a recorded answer; an empty column would be a lie.
