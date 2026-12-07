# `scripts/lib/sync_wizard_ui_block.sh` — keep the embedded convention honest

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

# sync_wizard_ui_block.sh

## Overview

`scripts/setup.sh` is documented to be piped straight from curl, so it has no
checkout to source a library from and carries an **inline copy** of the output
convention whose canonical definition lives in `scripts/lib/wizard_ui.sh`. Two
copies of anything drift; this tool removes the drift instead of documenting it.

## Prerequisites
`bash` >= 4.2, `sed`, `awk`, `mktemp`.
## Usage examples
```bash
bash scripts/lib/sync_wizard_ui_block.sh              # sync every target
bash scripts/lib/sync_wizard_ui_block.sh --check      # verify only (exit 1 = stale)
bash scripts/lib/sync_wizard_ui_block.sh --target FILE
bash scripts/lib/sync_wizard_ui_block.sh --list
```
## Edge cases
* An unreadable canonical library is **BLIND** (exit 3), never "in sync".
* An extraction that yields an empty block is **BLIND** (exit 3) — a control needle,
  because an empty result from a broken instrument is not evidence.
* A missing or duplicated marker in a target is a failure (exit 1/2), never a guess.
* The rewritten file is `bash -n` checked **before** it replaces the original.
## Internal behaviour
The marked block is spliced: everything before `BEGIN`, the canonical block, then
everything after `END`. The write is atomic (temp file in the same directory +
rename) with the original mode preserved.
## Related scripts
* `scripts/lib/wizard_ui.sh` — canonical source.
* `scripts/gates/cm_wizard_ui_block_consistent.sh` — runs `--check` pre-build.
## Last verified
2026-12-05 — `--check` PASS; the paired gate mutation test kills 5/5 mutants.
**This is a maintenance tool, not a library. It is executed, never `source`d.**
`scripts/lib/sync_wizard_ui_block.sh` keeps ONE copy of the logging + banner convention that
`scripts/setup.sh` must carry inline.
The canonical convention lives in `scripts/lib/wizard_ui.sh` between two markers:
```text
# >>> WIZARD_UI_SHARED
...
# <<< WIZARD_UI_SHARED <<<
`scripts/setup.sh` cannot `source` that library. It is documented to be piped straight from curl —
`curl -fsSL .../setup.sh | bash` — so on the machine that runs it there is **no checkout on disk**. A
`source` that silently no-ops when the file is missing would leave setup.sh without its logging
convention in exactly the run most operators use. So setup.sh carries an embedded copy, and this tool
is what keeps that copy byte-identical to the canonical block.
Two copies of anything drift. This tool removes the drift instead of documenting it.
- `bash` >= 4.2, `sed`, `awk`, `mktemp`, `chmod`, `mv`.
- `scripts/lib/wizard_ui.sh` must exist, be readable, and contain the marker pair **exactly once**.
- Every target must contain both markers exactly once.
Run from the repository root, or any directory (paths are resolved from the script's own location).
# verify only — this is what the gate runs; writes nothing at all
bash scripts/lib/sync_wizard_ui_block.sh --check
# → "  ok scripts/setup.sh", exit 0
# show the target list (absolute paths)
# repair drift: copy the canonical block into every target
bash scripts/lib/sync_wizard_ui_block.sh
# operate on one target (repeatable), including a scratch file
bash scripts/lib/sync_wizard_ui_block.sh --target /tmp/t.sh
bash scripts/lib/sync_wizard_ui_block.sh --target=a.sh --target=b.sh
# a target that is already correct, checked on its own
bash scripts/lib/sync_wizard_ui_block.sh --check --target scripts/setup.sh
The scratch-target form is the safe way to see the splice work without touching the checkout:
T=$(mktemp -d)
{ echo '#!/bin/bash'; echo 'echo before'
  echo '# >>> WIZARD_UI_SHARED'; echo 'STALE COPY'; echo '# <<< WIZARD_UI_SHARED <<<'
  echo 'echo after'; } > "$T/t.sh"
bash scripts/lib/sync_wizard_ui_block.sh --target "$T/t.sh"   # → ok synced …/t.sh, exit 0
grep -c 'STALE COPY' "$T/t.sh"                                # → 0
bash -n "$T/t.sh" && echo "bash -n OK"                        # → bash -n OK
bash scripts/lib/sync_wizard_ui_block.sh --check --target "$T/t.sh"  # → ok …/t.sh, exit 0
## API surface
### Flags
| Flag | Argument | Meaning |
| --- | --- | --- |
| *(none)* | — | **Sync mode.** Copy the canonical block into every target. **Writes files.** |
| `--check` | — | Verify mode. Compare only; never writes. Exit 1 if any target is stale. |
| `--target FILE` | required | Add `FILE` to the target list (repeatable). Without any `--target`, the built-in list is used. |
| `--target=FILE` | — | Same, `=`-joined form. |
| `--list` | — | Print the built-in target list (absolute paths) and exit 0. Ignores `--check`. |
| `-h`, `--help` | — | Print the in-source header and exit 0. |
An unknown argument prints `unknown argument: <arg>` to stderr and exits **2**.
### Exit codes
| Code | Meaning |
| --- | --- |
| 0 | Synced, or `--check` PASS on every target. |
| 1 | A target is stale (`--check`), or a write / `bash -n` re-check failed. |
| 2 | Usage error, or the canonical library's markers are missing or duplicated. |
| 3 | **BLIND** — the library is unreadable, or extraction yielded an empty block. Never reported as "in sync". |
### Output
Lines follow the `scripts/lib` convention: `  ok <path>` for success, `  xx <path>` plus a `fix:`
hint on stderr for drift. Paths are printed relative to the repository root.
## Sharp edges — these look like bugs and are not
- **The default mode REWRITES `scripts/setup.sh`.** Calling the tool with no arguments is a *write*,
  not a check. A caller who wanted to look before touching should pass `--check`.
- **`--check` writes nothing at all** — it is the only mode safe to run casually, and it is the mode
  the gate uses.
- **BLIND is its own outcome (exit 3), not a pass and not a stale result.** An unreadable library and
  a genuinely in-sync target must never look the same to a gate, so this tool refuses to answer
  rather than answer wrongly (§11.4.201).
- **An empty extraction is also BLIND (exit 3).** This is a control needle (§11.4.273): if the marker
  extraction returns nothing, the *instrument* is broken, so the zero is not evidence that a target
  is wrong. A naive implementation would have reported every target as "different".
- **A write is refused rather than half-done.** The rebuilt file is written to a temp file in the
  *same directory*, `bash -n` checked, and only then `mv`-ed over the original with the original mode
  preserved (`chmod --reference`). If any step fails the original is untouched and the tool exits 1.
- **`--target` on a file with no markers does not rewrite it** — it fails with exit 1.
### Known defects (reported, not worked around)
Two behaviours below are wrong as of this revision. They are recorded here so a caller reading a
confusing failure finds the cause, rather than concluding their own change broke something.
1. **A marker-less target produces a bash error instead of the intended diagnostic.** For a target
   containing zero occurrences of a marker, `grep -c` prints `0` *and* exits 1, so the
   `n_begin=$(grep -c ... || printf '0')` idiom captures `"0\n0"`. The guard then emits
   `[: 0\n0: integer expected` on stderr (twice, once per marker) before failing correctly with
   exit 1. **The exit code is right; the message is wrong** — the intended
   `expected exactly one BEGIN/END marker, found 0/0` never prints.
2. **That same case is then described inaccurately.** The tool prints
   `carries a DIFFERENT copy of the shared block`, but a file with no markers carries *no* copy — it
   is not a target at all. A caller who passes the wrong file gets a message that suggests
   corruption instead of "this file is not a sync target".
3. **`--help` truncates.** It prints a hardcoded `sed -n '2,52p'` line range, while the header now
   runs to line 59, so the entire **Cross-references** section — including this guide's path, the
   gate name and the tests — is cut off. `--help` therefore never tells the reader where the
   documentation is.
- **The splice is textual, not structural.** The tool keeps everything before the `BEGIN` line, emits
  the canonical block, then keeps everything from the `END` line onward. Nothing else in the target
  is parsed, so any code outside the markers is preserved byte-for-byte.
- **The block is compared as a whole string, not file-by-file.** `have` and `CANON` are compared with
  `[ "$have" = "$CANON" ]`; a single byte of whitespace drift anywhere inside the markers fails the
  check. This is stricter than comparing line counts and is what makes the gate meaningful.
- **Marker counting uses `^`-anchored patterns.** `BEGIN` matches by prefix (`^# >>> WIZARD_UI_SHARED`),
  so a future marker such as `# >>> WIZARD_UI_SHARED_V2` would be counted as a `BEGIN` marker and push
  the count to 2, failing with exit 2. `END` is `$`-anchored and must match the whole line.
- **Only directories inside the target's own directory are used for the temp file**, so a rename never
  crosses a filesystem boundary and can never degrade into a copy.
- **A single target failing does not abort the run.** The loop continues, `rc` is set to 1, and every
  bad target is reported — one pass tells you everything that is wrong.
- `scripts/lib/wizard_ui.sh` — the canonical source of the marked block.
- `scripts/gates/cm_wizard_ui_block_consistent.sh` — runs `--check` in the pre-build sweep, so a hand
  edit to either copy cannot land.
- `tests/wizard_ui/test_block_consistency.sh` — the paired tests.
- `scripts/setup.sh` — the target that must carry the embedded copy (curl one-liner constraint).
2026-12-05 — on `fc992286`:
- `--check` → `  ok scripts/setup.sh`, exit 0.
- `--list` → one target, exit 0.
- `--check --target scripts/lib/tmp_run_dir.sh` → exit 1, reproduced defect 1 (the
  `integer expected` error) and defect 2 (the misleading "DIFFERENT copy" message).
- `--help` → printed only as far as the Exit codes section, reproducing defect 3.
- Scratch-target splice → `ok synced`, `STALE COPY` gone, `bash -n` clean, re-check exit 0.
- `--bogus` → exit 2.
