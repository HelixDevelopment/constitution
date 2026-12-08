# `pi_frontmatter.py` — user guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T10:35:51Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [The rule](#the-rule)
- [Who uses it](#who-uses-it)
- [Usage examples](#usage-examples)
- [Failure behaviour](#failure-behaviour)
- [What it does not do](#what-it-does-not-do)
- [Tests](#tests)
- [Related scripts](#related-scripts)

## Overview

`scripts/testing/pi_frontmatter.py` is the one Python implementation of "where does pi's YAML
frontmatter start and end". The documentation tools that insert or read a §11.4.44 / §11.4.61
header must never put it inside a document's frontmatter, because pi's `parseFrontmatter` then
fails and pi drops the skill at load time (commit 318e1ec5 broke 7 skills that way). Before this
module, each tool kept its own copy of the boundary rule, and the copies drifted apart.

## Prerequisites

- `python3` (standard library only).
- No installation step: the tools load the file from the directory of their own real path.

## The rule

Read from pi 1.8.0 `dist/utils/frontmatter.js` (`extractFrontmatter`):

1. strip ONE leading BOM (U+FEFF); a second BOM stays, and the text then has no frontmatter;
2. turn `\r\n` and a bare `\r` into `\n`;
3. the text has frontmatter when it STARTS WITH `---` (so `----` and `--- x` open it);
4. it closes at the first later line that STARTS WITH `---` (`--- # end` and `----` close it);
   a line that starts with a BOM followed by `---` does not close it;
5. no closing line means no frontmatter at all.

Lines are split on `\n` only. Python's `str.splitlines()` also splits on U+2028, U+2029, U+0085,
form feed, vertical tab and FS/GS/RS; pi does not, so the module does not either.

The module does not perform step 2 itself. The two Python tools read files with universal
newlines (`open(path)` without `newline=`), which performs step 2, and pass that text in.

The header window (`HEADER_WINDOW = 40`) is counted from the first line after the frontmatter.

## Who uses it

| Tool | How |
| --- | --- |
| `scripts/testing/backfill_md_metadata.py` | loads the module by path; reads files with universal newlines |
| `scripts/testing/doc_header_scaffold.py` | loads the module by path; reads files with universal newlines |
| `scripts/testing/doc_revision_bump.sh` | cannot import Python; carries steps 1, 3, 4 and 5 in its marked `PI_FM_AWK` block and refuses any file with a CR not followed by a LF (`pi_bare_cr`) instead of implementing step 2 |

Functions:

- `split_lines(text)`, `frontmatter_end(lines)` (0-based closing line, 0 when none),
  `body_start(lines)`, `header_window(lines, window=HEADER_WINDOW)`: the boundary rule;
- `corrupt_frontmatter(lines)`: a reason string when a `| Field | Value |` row, a
  `## Table of contents` heading (any case, any indentation), or a bold `**Revision:**` /
  `**Last modified:**` line or a `| Revision |` / `| Last modified |` row at column 0 already sits
  inside the frontmatter, including on the rest of the opener line after its first four characters
  (pi's frontmatter text starts there); `None` otherwise. Both Python tools refuse such a file
  (exit 3, `SKIP-CORRUPT-FRONTMATTER`) instead of adding a second header under the H1;
- `write_guarded(path, old_text, new_text)`: the one write path of both Python tools. It raises
  `GuardError` and writes nothing when the new text would change the frontmatter lines (opener to
  closer, BOM included) or the frontmatter boundary, or when the target is not writable; otherwise
  it replaces the file's real path atomically (temporary file in the same directory, mode bits
  copied, one rename).

## Usage examples

Diagnostic command line (prints the 0-based closing-line index, 0 when there is no frontmatter):

```bash
python3 scripts/testing/pi_frontmatter.py skills/constitution/SKILL.md
```

As a library, the tools load it by path so it also works under `python3 -I`:

```python
spec = importlib.util.spec_from_file_location("pi_frontmatter", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
```

## Failure behaviour

Both Python tools stop with exit 2 and an `ERROR: shared frontmatter rule not loadable` line
when the file is missing, does not load (for example a `SyntaxError` or `NameError`), or lacks
the interface (`split_lines`, `frontmatter_end`, `body_start`, `header_window`,
`corrupt_frontmatter`, `write_guarded`, the `GuardError` class, and a positive integer
`HEADER_WINDOW`, never `0`, a negative number or `True`). There is no fallback copy. The tools set
`sys.dont_write_bytecode` before loading it, so no `__pycache__` appears beside the source. A file of the same name planted beside a symlink to
a tool is not loaded: the tools use the directory of their real path.

## What it does not do

- It reads no file except in the diagnostic command line; it writes only through
  `write_guarded`, and only the file a tool asks it to write.
- It does not parse YAML; it only finds the block boundary.
- It does not normalise line ends (see step 2 above).

## Tests

`tests/testing/test_backfill_frontmatter.sh`:

- F30: a seeded corpus (hand cases plus 1200 generated inputs) against the module, the tools'
  functions and the bump's awk block, with a text-level oracle that is itself checked against
  pi's real parser (F30pi);
- F32: the same corpus through each tool's real read, write and command line, then the oracle
  and pi's real parser compare every file before and after;
- F27, F28, F33: the header-window boundary in the bump, the backfill and the scaffold;
- F31, F31b: no tool keeps a copy of the rule; the bump's one `"$PI_FM_AWK"` call site; every
  tool's `HEADER_WINDOW` equals the module's;
- F25k to F25n, F26g to F26n, F27i to F27m: corrupt frontmatter in both Python tools, the
  `--limit` and read-only cases, `--normalize` on the header line only, and the bump's bare CR at
  any line, CR LF, indentation, trailing text and read-only cases;
- F31c: a static check (Python AST) that the two Python tools write only through
  `write_guarded` and never edit by a search of the whole text;
- F34, F34b, F34c, F34d: the symlink-plant and broken-module loader cases, each module name the
  tools use removed in turn, bad `HEADER_WINDOW` values, and no `__pycache__` beside the source;
- F35: `write_guarded` itself (frontmatter change refused, read-only refused, atomic replace);
- F9: paired mutations, including the independent reviewers' mutants.

## Related scripts

- [backfill_md_metadata](backfill_md_metadata.md)
- [doc_header_scaffold](doc_header_scaffold.md)
- [doc_revision_bump](doc_revision_bump.md)
