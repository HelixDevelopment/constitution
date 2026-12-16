# Local account name masking: rule, exclusions, what is owed

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-09 |
| Last modified | 2026-12-16T18:00:00Z |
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
| `docs/Issues.{pdf,docx}`, `docs/Fixed.{pdf,docx}` | `file` | exports of the tracker database; goes stale at every re-export |
| `docs/Issues.{md,html}`, `docs/Fixed.{md,html}` | `lines` | exports of the tracker database, which keeps `main`'s values |
| `progressive/evidence/PREFLIGHT_MANIFEST.json`, 5 lines | `lines` | names real files of a submodule whose file names hold the name |
| `docs/custody.db`, `verdicts.target_identity` cells | `cells` | machine-written verdict evidence |
| `docs/workable_items.db` cells | `cells` | `main`'s values, and the correction audit rows that record the old paths |
| `scripts/workable-items/bin/workable-items` | `owed` | Go binary with embedded build paths; pinned by hash |

These exclusions keep the name readable in the repository. Removing it there is an operator
decision, not something this change takes.

A tracker change that alters a pinned cell or line, or re-exports the PDF and DOCX files, makes the
gate fail until the rows are regenerated (`local_user_path_scan.py pins PATH...`). A database update
can also leave old copies of a value in free pages, which the gate reports as a hit until
`VACUUM` is run.

## 3. How things were masked

Text: the name became `USER`; the Java package segment `net.<account>.` became `net.example.`.

Tracker database: cell values are those of `main`. An earlier pass had rewritten them with plain
SQL, without history; that was undone. The three evidence paths of closed items (`item_history` rows
1210 to 1212) were made repository-relative with the engine's `correct-history-evidence`, which
appended audit rows 1359 to 1361. The engine has no verb for the other cells, so they are pinned.
The database was vacuumed, which changes no cell and drops free pages that held further copies.

The `CHANGELOG` and `Constitution` PDF and DOCX siblings were regenerated. New custody records carry
repository-relative paths and no account name (`record_custody_pairs.sh`).

PDF export embeds the absolute path of its temporary directory in relative links, so a `TMPDIR`
that holds the account name puts the name back into a PDF. The gate sees it.

## 4. Owed

- Rebuild the `workable-items` binary with `-trimpath`.
- Operator decision on the tracker cells, custody cells and hash-recorded evidence.
- An engine verb that rewrites the other tracker cells with history.
- Make the exporter emit no host paths in PDF links.

The unfiled requirements are listed in
[the structural replacement](../findings/con584_structural_replacement.md#owed-unfiled-requirements).
