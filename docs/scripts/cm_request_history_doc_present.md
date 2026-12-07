# cm_request_history_doc_present.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:21:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview
The `CM-REQUEST-HISTORY-DOC-PRESENT` gate for **§11.4.208**. The anchor mandates a single
project-local, append-only, newest-first **operator request history** document and fixes
exactly what each entry carries: the request content, **Accepted (when)** with the date,
time and **timezone stated explicitly on every entry**, the track that processed it, the
alias, and the model + effort. §11.4.208(A) is the sharp edge: *an unrecoverable field is
recorded literally `UNKNOWN`, never guessed* — a fabricated timestamp, alias or model is a
§11.4.1 bluff at the requirements-record layer, and an entry that quietly implies a zone
instead of stating one is the same bluff one level down.

§11.4.210 promotes the capture mechanism to a wired hook, which is useless if there is no
document to write into: a capture hook with nowhere to land loses every request silently.
This gate is the document side of that pair.

| Id | Class | Asserts |
| --- | --- | --- |
| `C1` | structural | the ledger exists at its declared path (default `docs/requests/history.md`) |
| `C2` | structural | it is tracked in the git index (§11.4.215) |
| `C3` | structural | it carries the §11.4.44 revision header (both accepted spellings, as `doc_header_scaffold.py` defines them) |
| `C4` | structural | its ledger header declares `Request`, `Accepted` (or `When`), `Track`, `Alias`, `Model` |
| `C5` | per-row | **every** ledger data row's Accepted cell states a zone (`UTC`, `GMT`, an offset like `+03:00`, or a zone token such as `MSK`/`CET`/`CEST`) **or** the literal `UNKNOWN` |
| `C0` | instrument | the column-set and timezone instruments are certified in both directions |

## Prerequisites
- `git` (tracked-ness); the caller's repository-locating `GIT_*` variables are scrubbed.
- `awk`, `grep`, `mktemp`.

## Usage examples
```bash
# this repository
scripts/gates/cm_request_history_doc_present.sh

# a consumer whose ledger lives at another declared path (§11.4.35)
scripts/gates/cm_request_history_doc_present.sh --root ../myproject \
    --path docs/requests/history.md --quiet
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `64` usage.

## Edge cases
- **A ledger header with fewer than three of the five fields** is not read as a ledger at
  all (`NOHDR`) — this keeps a two-column `| Field | Value |` metadata table from being
  mistaken for the field set.
- **A row whose Accepted cell is empty** is reported as `(empty)` with its line number.
- **`UNKNOWN` is always accepted.** The anchor's reconstruction boundary (§11.4.208(B))
  makes `UNKNOWN` the honest value for a field that was never recorded; the gate must
  never punish honesty.
- **A zone token of 3–5 capitals** (`MSK`, `CET`, `CEST`, `EET`) counts as a stated zone;
  a bare date or a bare local time does not and is reported with its line number.
- **A ledger present but untracked** ⇒ `C2` FAIL.

## Internal behaviour
1. A synthetic ledger carrying a fully zoned row and an honest `UNKNOWN` row must produce
   no timezone findings; a second synthetic ledger with a fabricated bare local time
   (`2026-01-01 evening`) must produce one. A third, missing the `Alias` column, must be
   reported `MISSING: Alias`. Any needle failing ⇒ `BLIND`, exit 2.
2. The Accepted column index is **taken from the header**, so any column order works.
3. `C5` walks only ledger data rows (the walk resets at the first non-table line), so
   prose elsewhere in the document cannot produce a spurious finding.

**Measured on this tree (2026-12-06):** PASS — the ledger declares all five fields and
every row states a zone or `UNKNOWN`.

## Related scripts
- `CM-REQUEST-CAPTURE-HOOK-WIRED` (registered deferral) — §11.4.210's mechanical capture
  side; this gate is the document side.
- `scripts/hooks/action_prefix_expand.sh`, `scripts/hooks/credscan_hook.py` — the hooks in
  this tree that a `UserPromptSubmit` capture writer would join.
- `scripts/gates/cm_request_history_doc_present_mutation_test.sh` — the paired §1.1
  mutation test (6 cases + 5 mutants).

## Honest boundary
This proves the ledger **exists, is tracked, is header-ed, declares the field set and
keeps the timezone discipline on every row**. It does NOT prove the ledger is **complete**
(that every request the operator ever made is present), that any row's content is true, or
that §11.4.210's capture hook is wired — those are §11.4.208(B)'s reconstruction boundary
and `CM-REQUEST-CAPTURE-HOOK-WIRED`, and none is implied here.

**Last verified:** 2026-12-06 (gate exit 0; mutation pair `pass=11 fail=0`).
