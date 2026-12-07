# _layout.py (fastcycle consumers)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:24:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`scripts/fastcycle/consumers/_layout.py` is a **library, not a command**: it is the one place the Python
consumer tools (`_enumerate_impl.py`, `audit.py`) learn two things — where a consumer keeps its constitution
checkout, and which ambient git variables must be cleared before any git call.

It exists so those two facts cannot drift. The path list is **read from** `scripts/lib/constitution_layout.sh`
(`CONSTITUTION_LAYOUT_RELS`) — the single shell-side resolver — rather than being restated in Python. The git
scrub list is read from the same file (`CL_GIT_SCRUB_VARS`). If the Python copy had its own literal list, the
two would eventually disagree, and the disagreement would show up as a probe that silently looks in the wrong
directory.

Guard: `tests/layout/test_fastcycle_layout.sh`.

## Prerequisites

- `python3`. Imported, not executed:
  `from _layout import LAYOUT_RELS, local_gitlink, scrub_git_env`.
- `scripts/lib/constitution_layout.sh` must be readable — if it is not, the module fails loudly.

## Usage examples

```python
from _layout import LAYOUT_RELS, local_gitlink, scrub_git_env

scrub_git_env()               # FIRST, before any git call
for rel in LAYOUT_RELS:       # submodules/constitution, then legacy constitution
    kind = local_gitlink("/path/to/consumer", rel)
```

## Exit codes

None of its own — it is imported. But it **does** exit the importing process:

| Code | Situation |
| --- | --- |
| `2` | `scripts/lib/constitution_layout.sh` was unreadable or did not yield the expected list. |

That is a deliberate fail-closed choice (§11.4.201(6)): a resolver that cannot read its source list must not
fall back to a **narrowed** probe set, because a narrower set of paths looks exactly like "the consumer does
not embed the constitution". The importer dies at import time instead.

## Internal behaviour

- **The git scrub happens at import**, in module scope, not when a function is called: `GIT_DIR`,
  `GIT_WORK_TREE`, `GIT_INDEX_FILE` and the rest of the list are popped from `os.environ` the moment the
  module is loaded. This matters because `GIT_DIR` **beats** `git -C <path>` — an inherited `GIT_DIR` from a
  hook or a nested invocation makes `git -C <consumer>` answer about the *wrong* repository, and every path
  probe then reports on a tree nobody asked about. The scrub is idempotent and harmless when nothing is set.
- **The scrub list is read from the shell library**, not hardcoded, so the shell and Python halves of the
  repository always clear exactly the same variables. The same list is audited by
  `scripts/validation/git_env_class_census.py`.
- **Layout order is significant**: the standard `submodules/constitution` is probed first, the legacy
  `constitution` second. A consumer that has migrated is not re-probed through the legacy path.
- `local_gitlink(repo, rel)` answers whether `rel` is a **gitlink at HEAD** (a real submodule), which is what
  distinguishes a submodule consumer from a text-only-inheritance consumer.

## Edge cases

- **Called from a hook or a nested git invocation** — the scrub is why this is safe; without it the answer
  would describe the outer repository.
- **A consumer with both layouts on disk** — the standard path wins, and the legacy path is never consulted,
  so a half-migrated tree resolves deterministically.
- **The shell library present but restructured** so the expected token no longer appears — exit `2`, never a
  partial list.
- **Symlinked checkout** — resolution is textual over the declared relative paths; the module does not
  normalise symlinks, so a symlinked `submodules/constitution` is judged by the declared path.

## Related scripts

- `scripts/lib/constitution_layout.sh` — the single source of both resolver facts.
- `_enumerate_impl.py`, `audit.py` — the two Python consumers.
- `scripts/validation/git_env_class_census.py` — the audit that the scrub list stays complete.
