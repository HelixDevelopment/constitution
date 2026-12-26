# tests/context/test_operator_trims.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-25 |
| Last modified | 2026-12-26T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Cases it asserts](#cases-it-asserts)
- [Related scripts](#related-scripts)

## Overview
Suite for `scripts/context/operator_trims.sh`, written before the tool (RED run: `docs/qa/ctx_wp11/red_run.txt`). It builds fixture HOMEs
under `mktemp -d`, runs the tool with `env -i`, and never reads or writes the real HOME or the real operator files.
Run: `bash tests/context/test_operator_trims.sh` (about two minutes). `OPERATOR_TRIMS_PY` points it at a mutated engine copy.

## Cases it asserts
- plan: exit 0, the fixture tree is byte-identical afterwards, no backup directory, measured bytes match an independent count,
  aliases listed through links, no file content and no setting value in any output, plugin surface counts, kept plugins,
  hook command length, already-trimmed saves zero, a missing heading is not applicable, a broken settings file is flagged, no HOME exits 2.
- apply: refuses without a target, with `--hooks`, after a change since the plan, for a file not in the plan, on an odd line in the
  anchor fence, with an unusable backup root, on a corrupt backup, on a corrupt write (target untouched, no temp left), on a plugin
  that is unknown, not enabled, kept by the project, or without alias scope; rolls back on a failure after the first write;
  keeps links and modes; writes a 0700/0600 backup with a verifying manifest; prints the undo command; is idempotent; edits only
  the one settings line; never touches an unlisted file.
- undo: exact bytes and mode, a second undo is a no-op, refuses when changed after apply (and says which line), when a backup file
  or the manifest was tampered with, for a path-like or unknown id, and without `--backup`.
- review round 3: two or three termination signals delivered together (all roll back), a signal during rollback, an interrupt right after a rename, an edit by someone else kept and reported as left as is, a failed rollback of one target not stopping the others, an error inside the rollback loop, a failed applied marker (targets changed, undo named), text between the intro and the fence refused, and the project-name guard failing closed for unreadable, too large, FIFO and unreadable-directory cases while following linked directories (with a loop guard) and matching dotted names.

## Related scripts
[operator_trims.md](operator_trims.md), [test_operator_trims_mutation.md](test_operator_trims_mutation.md).
