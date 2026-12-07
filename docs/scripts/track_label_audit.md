# track_label_audit.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.182 / §11.4.178 / §11.4.177 / §11.4.6
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/track_label_audit.sh`

## Overview

Audits a documentation tree for **stale toolkit-alias work-stream labels** of the
form `(T<N>/<branch> - <alias>)`. A label whose `<alias>` field disagrees with the
LIVE alias (the toolkit currently driving this checkout) is stale — a §11.4.182
correctness defect that an alias switch would otherwise leave behind unnoticed.
It reports each `file:line` so a switch never silently leaves wrong labels.

It is the audit companion to the reference labeler
[`track_branch_label.sh`](track_branch_label.md) and derives the live alias the
same deterministic way (`CLAUDE_CONFIG_DIR` basename `.claude-<alias>`).

## Usage

```text
track_label_audit.sh [options] <dir-or-file> [<dir-or-file> ...]

  --live-alias <a>    override the live alias (default: derived; `?` if unknown)
  --allowlist <file>  path substrings, one per line (`#` comments ok); a matching
                      path is treated as a format-doc and skipped
  --ext <ext>         extension to scan without the dot (default: `md`)
  --marker <str>      header marker that marks a file as a format-doc
                      (default: `track-label-audit: format-doc`)
  -h | --help
```

Common invocation: `track_label_audit.sh --allowlist docs/track_label_allowlist.txt docs`.

## Output and exit codes

stdout is one line per stale label —
`MISMATCH <file>:<line>: alias '<found>' != live '<live>'` — then a summary line
(`OK` when clean).

| Code | Meaning |
| --- | --- |
| `0` | no stale labels, **or** the live alias is unknown (`?`) and the audit could not be performed |
| `1` | one or more stale labels found |
| `2` | usage error |

## Edge cases and failure modes

- **Exit 0 with an unknown live alias is not a clean audit.** It is an honest
  "cannot audit" (§11.4.6). A CI job that only checks the exit code will treat an
  unknown alias as PASS — assert on the summary text, or set `--live-alias`.
- **Only `.md` is scanned by default.** Rendered `.html`/`.pdf`/`.docx` siblings
  are derived artefacts; scanning them would flag generated copies.
- **Format-illustration docs must be excluded, or they will be reported.** A guide
  showing the label FORMAT is not a work-stream label; use the in-file marker or
  the allowlist. (This very file is an example: guides that quote the label shape
  belong in the allowlist.)
- The tool is read-only: it never mutates a file and never hangs.

## Related scripts

- [`track_branch_label.sh`](track_branch_label.md) — the reference labeler (same
  alias derivation).
- `docs/guides/TRACK_BRANCH_LABELING.md` — the label convention.

## Last verified

2026-12-04 — options, output shape and the three exit codes re-read from the
working tree.
