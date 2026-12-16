# Local account name masking: rule, exclusions, what is owed

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-09 |
| Last modified | 2026-12-16T16:00:00Z |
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

| What | Kind | Why not masked |
| --- | --- | --- |
| Evidence whose sha256 another tracked file records (209 files) | `file` | masking would break the recorded hash |
| Custody verdict evidence `docs/qa/custody/*/{red,green}.txt` (16 files) | `file` | `docs/custody.db` records each digest; editing unbinds the evidence (`L5-EVIDENCE-UNBOUND`, §11.4.268); these files are byte-identical to `main` |
| `docs/workable_items.db.bak-con678` | `file` | a backup stays byte-identical |
| `progressive/evidence/PREFLIGHT_MANIFEST.json`, 5 lines | `lines` | names real files of a submodule whose file names hold the name |
| `docs/custody.db`, `verdicts.target_identity` cells | `cells` | machine-written verdict evidence |
| `docs/workable_items.db`, five `item_history` cells | `cells` | append-only history; a raw SQL rewrite needs an operator decision |
| `scripts/workable-items/bin/workable-items` | `owed` | Go binary with embedded build paths |

Evidence exclusions keep the name readable in the repository. Removing it there is an operator
decision, not something this change takes.

## 3. How things were masked

Text: the name became `USER`; the Java package segment `net.<account>.` became `net.example.`.
Tracker database: current-state cells (`items.body_md`, `items.reproduction_env`,
`operator_block_details`) were updated in place, the database vacuumed, and `Issues.md`,
`Fixed.md` regenerated from it. The `Issues`, `Fixed`, `CHANGELOG` and `Constitution` PDF and DOCX
siblings were regenerated. New custody rows record paths relative to the repository root
(`record_custody_pairs.sh`).

PDF export embeds the absolute path of its temporary directory in relative links, so a `TMPDIR`
that holds the account name puts the name back into a PDF. The gate sees it.

## 4. Owed

- Rebuild the `workable-items` binary with `-trimpath`.
- Operator decision on the history cells, custody cells and hash-recorded evidence.
- Make the exporter emit no host paths in PDF links.
