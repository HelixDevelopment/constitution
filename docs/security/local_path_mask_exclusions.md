# Local account name masking: rule, exclusions, what is owed

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-09 |
| Last modified | 2026-12-17T04:30:00Z |
| Status | active |

## Contents

- [1. Rule and gate](#1-rule-and-gate)
- [2. Declared exclusions](#2-declared-exclusions)
- [3. How things were masked](#3-how-things-were-masked)
- [4. Owed](#4-owed)

## 1. Rule and gate

No tracked file or path carries the local operator account name (§11.4.10, §11.4.303, CON-584).
Masking is done by new commits only; history is not rewritten (§11.4.113), so earlier commits still
carry the name. Gate: [cm_no_local_user_paths](../scripts/cm_no_local_user_paths.md). Scanner and
format: [local_user_path_scan](../scripts/local_user_path_scan.md). Rows:
[local_path_mask_exclusions.tsv](local_path_mask_exclusions.tsv).

## 2. Declared exclusions

A row exempts exactly what it pins, never a whole file without a content pin. The exclusions file is
read from the tree being scanned.

| What | Kind | Why not masked |
| --- | --- | --- |
| Evidence whose sha256 another tracked file records (206 files) | `file` | masking would break the recorded hash |
| Custody verdict evidence `docs/qa/custody/*/{red,green}.txt` (16 files) | `file` | `docs/custody.db` records each digest; editing unbinds the evidence (`L5-EVIDENCE-UNBOUND`, §11.4.268); these files are byte-identical to `main` |
| `docs/workable_items.db.bak-con678` | `file` | a pre-operation backup stays byte-identical to what it restores (§9.2) |
| `progressive/evidence/PREFLIGHT_MANIFEST.json`, 5 lines | `lines` | names real files of a submodule whose file names hold the name |
| `docs/custody.db`, `verdicts.target_identity` cells | `cells` | machine-written verdict evidence |

These exclusions keep the name readable in the repository. Removing it there is an operator
decision, not something this change takes. The tracker database, its Issues and Fixed exports and
the engine binaries have no row: they hold no occurrence.

An ordinary tracker add, update and export keeps the gate passing with no tracker row
(`scripts/gates/cm_no_local_user_paths_tracker_test.sh`). A database update can leave old copies of
a value in free pages, which the gate reports as a hit until `VACUUM` is run.

## 3. How things were masked

Text: the name became `USER`; the Java package segment `net.<account>.` became `net.example.`.

Tracker database (operator decision of 2026-12-16): the engine verb
`workable-items mask-account-paths --repo-root <checkout> --apply` rewrote 57 cells of 46 items.
A path under the checkout became repository-relative, every other occurrence `USER`. It appended one
`Updated` history row per item naming the columns and never the old value, then vacuumed the file.
A literal `<U>` was not used because Markdown outside code spans reads it as an HTML tag and drops
it from the rendered document. A copy of the database taken before the run is kept outside the
repository. Issues and Fixed were then re-exported.

The 57 cells of that run (measured by comparing the database before and after commit `fcc9e43a`):

| Table and column | Cells | Rows |
| --- | --- | --- |
| `items.body_md` | 46 | the 46 items |
| `items.reproduction_env` | 2 | rowid 2592, 2624 |
| `operator_block_details.what`, `.unblock_condition` | 4 | rowid 4, 5 |
| `item_history.evidence_path` | 2 | history ids 1275, 1277 |
| `item_history.reason` | 3 | history ids 1359, 1360, 1361 |

That run's 46 audit rows (history ids 1362 to 1407) name the columns but not the rewritten history
ids, and it left `last_modified` and the reproduction stamps unchanged; the run was not repeated.
The verb now writes the rewritten `item_history` ids into the audit reason, moves
`items.last_modified` and `meta.last_modified`, leaves the reproduction and investigation stamps
alone (they are part of the body record lines), rolls back a rewrite after which `validate` would
report something new, and exits 4 when the file may still hold the name.

The engine binaries were rebuilt with `-trimpath` (`GOEXPERIMENT=nodwarf5 go build -trimpath
-buildvcs=false -ldflags=-buildid=`), built twice with identical results.

The `CHANGELOG` and `Constitution` PDF and DOCX siblings were regenerated. New custody records carry
repository-relative paths and no account name (`record_custody_pairs.sh`).

PDF export embeds the absolute path of its temporary directory in relative links, so a `TMPDIR`
that holds the account name puts the name back into a PDF. The gate sees it.

## 4. Owed

- Operator decision on the custody cells, the database backup and hash-recorded evidence.
- Make the exporter emit no host paths in PDF links.
- `export` and `sync db-to-md` do not recognise the table form of the `Revision` row and reset it
  to the database's value; the Issues and Fixed headers were set forward by hand in this change.

The unfiled requirements are listed in
[the structural replacement](../findings/con584_structural_replacement.md#owed-unfiled-requirements).
