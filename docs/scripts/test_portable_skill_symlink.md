# test_portable_skill_symlink.sh — polarity guard for the skill-registration symlink portability invariant

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:54:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Proves that every symlink the skill-registration generators create inside a consuming project stores a
target that is **portable** — the link keeps resolving when the checkout lives at a different absolute
path than the one it was generated at.

The defect this guards is forensic, not hypothetical: a `register.sh` computed an absolute
`$SCRIPT_DIR` and did `ln -sf "$SCRIPT_DIR"`, baking the *authoring host's* path into a tracked link. A
link generated on a macOS host with an external volume had never once resolved in a Linux checkout of
the same repository. A link that merely works in place proves nothing — the invariant is only
meaningful under relocation.

## Prerequisites

`bash`, `git`, `grep`. The test moves a whole scratch tree, so it needs a filesystem where a rename
within the same temp root is cheap. It reads the real generators, so it must run inside a constitution
checkout.

## Usage examples

```bash
RED_MODE=1 bash scripts/test_portable_skill_symlink.sh   # default: reproduce the defect class
RED_MODE=0 bash scripts/test_portable_skill_symlink.sh   # GREEN: exercise the real generators
```

## Edge cases

**One test source, two roles, and the RED half is the load-bearing one.** In `RED_MODE=1` a strawman
generator emits the exact pre-fix construct (`ln -sf "$abs_dir"`), and RED passes **only when
relocation genuinely breaks the strawman's link** — i.e. when the harness demonstrably has the power to
detect the defect. A RED run that reports the strawman as fine means the test is BLIND and must be
fixed before its GREEN verdict may be believed.

**The strawman is cross-checked against the real generators by grep.** Otherwise the simulation can
silently diverge from what actually shipped, and the test would guard a defect nobody has.

**GREEN exercises the real generators**, not a copy: `constitution/skills/*/register.sh` and the shared
`scripts/install_cli_agent_plugins.sh --skill` path. Every link they create must store a **relative**
target and must still resolve **inside the tree** after the whole tree is moved.

**Movement is of the entire tree, not the link.** Relocating only the link would pass a link that is
still absolute inside the moved tree.

## Internal behaviour

The script builds a scratch consumer project, runs the generator under test (strawman or real) to
produce the links, records each link's target text, moves the whole scratch tree to a second absolute
path, and then re-resolves every link from the new location. Assertions are made on the link **text**
(kind: relative, no leading `/`, no authoring-host prefix) and on resolution **after the move**. The
RED pass additionally asserts the strawman link no longer resolves, which is the proof of power.

## Related scripts

`constitution/skills/skill-catalog/register.sh` and the other `skills/*/register.sh` generators ·
`scripts/install_cli_agent_plugins.sh` (the shared `--skill` path) · the codegraph
`test_watch_startup_race*` suites (the same polarity-guard shape applied to a different invariant).

## Last verified

2026-11-04.
