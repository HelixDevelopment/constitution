# `doc_revision_bump.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 12 |
| Created | 2026-12-03 |
| Last modified | 2027-01-01T18:38:31Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [The header forms it recognises](#the-header-forms-it-recognises)
- [Usage examples](#usage-examples)
- [Edge cases and the decisions behind them](#edge-cases-and-the-decisions-behind-them)
- [Internal behaviour](#internal-behaviour)
- [Tests](#tests)
- [Related scripts](#related-scripts)


## Overview

`scripts/testing/doc_revision_bump.sh` (reached at the canon's literal path through the thin
forwarder `scripts/doc_revision_bump.sh`) is the **only** authorised way to change a document's
§11.4.44 revision header. Constitution §11.4.44 says so directly:

> Agents writing to an IN-scope doc MUST invoke `scripts/doc_revision_bump.sh <file>` as the final
> step before staging, OR rely on the pre-commit hook. Agents MUST NOT manually edit the revision
> number — only the bump script is authoritative.

The script reads the header that is already in the file, increments `Revision` by exactly 1, and
sets the last-modified value to the current UTC time. It changes **nothing else** — not the
prose, not the table padding, not the label, not a trailing annotation, not the presence or
absence of a final newline.

It exists because the rule was enforced by nothing: before it was written, an agent asked to
follow §11.4.44 had to edit the number by hand, which the same rule forbids. A rule that names a
tool that does not exist is a rule that cannot be obeyed.

## Prerequisites

- `bash` 4 or newer, `awk`, `sed`, GNU `date` (the no-op window uses `date -d`), `mktemp`,
  `readlink`, `cat`, and `python3` with `scripts/testing/pi_frontmatter.py` beside the script
  (the byte writer; a missing writer is an `ERROR`, never a fallback).
- The document must be a **tracked Markdown** file carrying a §11.4.44 header. The script never
  creates a header: authoring one is a separate, deliberate act (a freshly created IN-scope
  document starts at Revision 1).

## The header forms it recognises

All three forms exist in this repository today (measured 2026-12-03 over `docs/**/*.md`: 277
documents carry a Revision header — 73 bold, 204 table; 177 table rows label the timestamp
`Last modified`, 1 labels it `Written`).

| form | revision line | last-modified line |
| --- | --- | --- |
| bold | `**Revision:** 2` | `**Last modified:** 2026-12-03T19:17:41Z` |
| table | `\| Revision \| 3 \|` | `\| Last modified \| 2026-10-05T09:59:56Z \|` |
| table + alias | `\| Revision \| 6 \|` | `\| Written \| 2026-12-03 17:15 UTC \|` |

`Last updated:` is also accepted as a table label because §11.4.44's own composition clause names
it as CONTINUATION.md's last-modified line. `Created` and `Date` are **not** accepted: they are
different facts, and bumping `Created` would write a falsehood into the document.

The header must be within the first 40 lines. That bound is generous on purpose — the first
Revision line sits at line 6 at worst across all 277 documents — and it stops the script from
bumping a `**Revision:**` line that a report quotes in its body.

## Usage examples

```bash
# the normal case: one document, just edited
bash scripts/doc_revision_bump.sh docs/Issues.md

# several documents at once
bash scripts/testing/doc_revision_bump.sh docs/Issues.md docs/Fixed.md docs/CONTINUATION.md

# a dry run: parse and report, write nothing
bash scripts/doc_revision_bump.sh --dry-run docs/Issues.md

# bump exactly once per call, even if the header was written seconds ago
bash scripts/doc_revision_bump.sh --force docs/Issues.md

# widen the no-op window deterministically (e.g. in a script that runs every minute)
bash scripts/doc_revision_bump.sh --window 60 docs/Issues.md
```

Exit codes — the numeric contract is the interface; the wording of the messages is not:

| code | meaning |
| --- | --- |
| 0 | every given path was bumped, or was a no-op inside the window |
| 1 | at least one path was **refused** (out of §11.4.44 scope) or **failed** (no header, unparseable revision, no last-modified line, unreadable, absent, unwritable). The other paths were still processed |
| 2 | usage error: no paths, an unknown flag, or a bad `--window`. Nothing was read or written |

## Edge cases and the decisions behind them

| situation | behaviour | why |
| --- | --- | --- |
| `CLAUDE.md`, `AGENTS.md` (every layer) | **REFUSED**, the message names §11.4.44 | the canon puts them out of scope at every layer; they are version-tracked elsewhere |
| `README.md`, `CONTRIBUTING.md`, `LICENSE`, `NOTICE`, `VERSION`, `OWNERS` **outside** a `docs/` tree | **REFUSED** as standard metadata | these are the root-level project-metadata class the canon names |
| the same names **under** `docs/` | **bumped** like any other work document | §11.4.44's IN-scope clause is "every other tracked Markdown under `docs/`". Measured 2026-12-03: 47 documents under `docs/` are named `README.md` and already carry a real header, so a blanket basename rule would be a §11.4.201(1) false-positive refusal that leaves 47 headers permanently stale |
| `.html`, `.htm`, `.pdf` | **REFUSED** as rendered artifacts | they inherit the revision of their source Markdown |
| any non-Markdown file (`.sh`, `.yaml`, …) | **REFUSED** as a file class | no §11.4.44 header applies |
| a Markdown file with **no** header | **ERROR**, file untouched, no header created | creating a header is a different operation; guessing "revision 1" would invent a fact |
| `Revision` but no last-modified row (26 real documents are in this state, most carrying `\| Created \|`) | **ERROR**, file untouched | §11.4.44 requires both fields; one field cannot be bumped from nothing |
| `Revision` not a positive integer (`0`, `two`, empty) | **ERROR**, file untouched | §11.4.44: monotonic **positive** integer |
| last-modified value with no leading timestamp (`soon`) | **ERROR**, file untouched | the shape cannot be guessed |
| a value with a trailing annotation, e.g. `2026-11-18 (revision 2: …)` | timestamp replaced, **annotation preserved verbatim** | four real documents annotate the value; the annotation is history |
| `\| Written \| 2026-12-03 17:15 UTC \|` | updated **in its own style** (minute precision, ` UTC`), label kept | converting it to ISO would be an unrequested reformat of a document's header |
| `\| Last modified \| 2026-11-25 \|` (date only) | stays date-only | the value's shape is preserved |
| second invocation within 5 s | **NOOP**, exit 0 | §11.4.44 specifies exactly this: "idempotent (no-op if Last-modified within 5 s of `date -u`)" — so the pre-commit hook plus a manual run cannot double-bump one document. `--force` bypasses it |
| minute-precision or date-only value | always bumps | "within 5 s" is unanswerable at that precision, and a skipped bump leaves a stale header, while a redundant bump only over-counts a monotonic counter |
| a stored timestamp in the future | rewritten to now | a skewed clock is not "within the window"; the alternative is a header that never updates |
| one in-scope file plus one out-of-scope file in one call | the in-scope file **is** bumped, exit 1 | all-or-nothing would let a stray `README.md` in a `docs/**` glob leave every real document's header stale — the lie §11.4.44 exists to prevent |
| a symlink | classified by its target, and the **file** is rewritten, never the link | nothing is written through a guess (§11.4.287) |
| a file whose last line has no newline | stays without a final newline | the rewrite must not silently normalise anything outside the two values |

## Internal behaviour

**README row refresh.** After a real (non dry-run) bump of a document under this repository's `docs/`, the script runs `update_readme_doc_links.sh` so the README doc-link row (§11.4.57) quotes the new revision; a document outside the repository, or `--dry-run`, never touches the README. The generator locks the README's directory (flock, bounded wait `README_LOCK_WAIT`, default 60 s), writes a same-directory temp file and renames it over the README, and exits non-zero (so the bump exits 1 with a WARN) on a lock timeout, an unwritable README or a failed write. It does NOT re-render `README.html`/`README.pdf`: run `DOCS=README bash scripts/render/render-governance-twins.sh` afterwards, never the plain-template exporter (it drops the governance theme and the PDF seal). Known follow-up CON-PENDING-V74-README-ROW-F5: a no-op-window retry never refreshes the row, and a run from another clone leaves that clone's row stale. This closes the drift where a direct bump of `docs/CONTINUATION.md` left the row stale and `cm_readme_doc_link_freshness` FAILed.

1. **Locate.** One `awk` pass over the first 40 lines finds the Revision line and the
   last-modified line and records which shape each uses. A table row counts only when it has
   exactly two pipes, so a wider table whose first cell reads `Revision` is not mistaken for the
   header.
2. **Parse and refuse.** The revision must be a positive integer; the last-modified value must
   begin with `YYYY-MM-DDTHH:MM:SSZ`, `YYYY-MM-DD HH:MM UTC` or `YYYY-MM-DD`. Anything else is an
   error and the file is never opened for write.
3. **Decide.** The no-op window is evaluated only for a second-precision value.
4. **Rewrite through the byte writer.** The document is first copied to a snapshot in
   `$TMPDIR`; every read above uses the snapshot. A replacement buffer holds the two new lines; a
   second `awk` pass substitutes exactly those two line numbers into a new file in `$TMPDIR`, and
   the line count is compared with the snapshot. Then
   `python3 pi_frontmatter.py --commit TARGET SNAPSHOT NEW` writes it: it refuses when the
   document on disk no longer equals the snapshot (a concurrent edit is never reverted) or when
   the frontmatter bytes would change, and keeps the mode, group, extended attributes and hard
   links. A single-link file is replaced atomically (a reader never sees a half-written document,
   a crash leaves the original intact); a hard-linked file is written in place, which is not
   atomic against a crash. See
   [What the writer guarantees](pi_frontmatter.md#what-the-writer-guarantees).
5. **Report.** One line per path (`BUMP` / `NOOP` / `REFUSE` / `ERROR`) and a summary; refusals
   and errors also go to stderr so `--quiet` cannot hide them.

## Tests

`tests/testing/test_doc_revision_bump.sh` runs the real script against a temporary fixture tree
(no mocks, §11.4.289) and covers: bold-form bump, table-form bump, the `Written` alias, the
trailing annotation, the date-only shape, a missing final newline, every out-of-scope class, the
fail-closed headers, the per-file mixed batch, repeated invocation both with `--force` and inside
the window, `--dry-run`, a header-shaped line quoted in the body, the three usage errors, both
paths (`scripts/testing/…` and the `scripts/doc_revision_bump.sh` forwarder), and two paired
§1.1 mutations — a broken increment and a removed `README` scope check — each of which the suite
must catch. The expected bytes are printed by the test itself from the same templates, so the
comparison is an independent oracle rather than an echo of the script's output.

Last verified: 2026-12-03 — `bash tests/testing/test_doc_revision_bump.sh` → `total: PASS=111
FAIL=0`, `RESULT: PASS`.

Paired-mutation proof, run against the real script on the same date: with the increment broken
(`new_rev=$((rev_val + 0))`) the suite goes RED — `total: PASS=90 FAIL=21`, exit 1 — and after a
sha256-verified restore it is GREEN again at `PASS=111 FAIL=0`. The suite also carries its own two
in-run mutations (a broken increment and a removed `README` scope check), each of which must be
killed for the run to pass.

Corpus survey on the same date, `--dry-run` over the 278 documents under `docs/` that already
carry a Revision header: **252 would bump, 26 fail closed** (a `Revision` but no
`Last modified` / `Last updated` / `Written` row — they carry `| Created |` instead, a real
pre-existing §11.4.44 defect this script refuses to invent a value for), **0 false refusals**.
`git status` was unchanged by the survey, which is the evidence that `--dry-run` writes nothing.

## Related scripts

- `scripts/testing/update_readme_doc_links.sh` — the sibling parser for the same three header
  forms; it reads revisions, never writes them.
- `scripts/testing/sync_issues_docs.sh` — the document-sync wrapper; §11.4.44 composes this bump
  after regeneration.
- `scripts/lib/helix_work_dir.sh` — where large disposable work data belongs (operator decision
  D17), used by tests that need scratch space.
- `docs/scripts/update_readme_doc_links.md` — the user guide for that sibling.
