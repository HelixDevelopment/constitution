# `tests/deepwiki/test_deepwiki_hook_wiring.sh`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:18:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [The eight cases](#the-eight-cases)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

**Authority:** §11.4.196(F) (configured is not in use) · §11.4.164 (post-update auto-propagation) · §11.4.273 (control needles)

## Overview

Proves that the DeepWiki badge sync is **actually wired** into the constitution-pull seam — not merely present as an
engine nobody invokes — and that the wiring is safe for a consumer project.

It runs the **real** `scripts/post_update_hook.sh` (in a throwaway constitution checkout that carries the **real**
`scripts/deepwiki/` engine) against a throwaway consumer project, with an in-process loopback fake of the DeepWiki
MCP contract. **No real network call is made anywhere**, and this repository is never touched.

## Prerequisites

- `bash` 4.4+, `git`, `python3` ≥ 3.10 (stdlib only), `sha256sum`, `timeout` (coreutils).
- Run from anywhere; the script resolves the repository from its own location.

## Usage examples

```bash
bash tests/deepwiki/test_deepwiki_hook_wiring.sh          # normal run; exit 0 = every case holds
DEEPWIKI_WIRING_VERBOSE=1 bash tests/deepwiki/test_deepwiki_hook_wiring.sh   # echo each hook run's output
DEEPWIKI_WIRING_KEEP=1 bash tests/deepwiki/test_deepwiki_hook_wiring.sh      # keep the temp fixtures for forensics
```

Exit codes: `0` every case holds · `1` a case FAILED · `2` environment error (not a verdict — e.g. the engine
directory is incomplete, or a fake server could not bind).

## The eight cases

| Case | Setup | Asserted |
| --- | --- | --- |
| **W1** indexed | `DEEPWIKI_BADGE_SYNC=apply`, fake says INDEXED | hook exit 0, `verdict=PASS`, badge in `README.md`, body intact |
| **W2** not-indexed | `apply`, fake says NOT_INDEXED for the project while the control needle `facebook/react` is INDEXED | badge absent, README byte-identical, `verdict=SKIP reason=topology_unsupported`, hook exit 0 |
| **W3** cannot-determine | `apply`, endpoint on a closed loopback port | hook exit **0**, `verdict=CANNOT-DETERMINE`, no badge, README byte-identical |
| **W4** offline | `offline`, a connection-counting listener as the endpoint | **0 connections**, `verdict=SKIP reason=feature_disabled_by_config`, no badge, hook exit 0 |
| W4 control | `dry-run`, the **same** listener | ≥ 1 connection — so W4's zero is evidence, not instrument blindness (§11.4.273 / §11.4.201(7)(b)) |
| **W6** idempotency | `apply` twice on an already-correct README | README sha256 identical; second run reports `action=noop` |
| **W7** off mode | `DEEPWIKI_BADGE_SYNC=off` | engine not run at all: no verdict line, 0 connections |
| **W8** engine absent | constitution copy without `scripts/deepwiki/` | honest SKIP line naming the cause, hook exit 0 |
| **W9** not a git repo | consumer root without `.git` | `CANNOT-DETERMINE reason=not-a-git-worktree`, README unchanged, hook exit 0 |

## Edge cases

- **No real service.** The INDEXED/NOT_INDEXED responder is the engine's own verified loopback fake
  (`FakeMCP` in `scripts/deepwiki/test_deepwiki.py`), imported rather than copied, so the fixture cannot drift from
  the engine's measured contract.
- **No clock or network dependence.** The unreachable-endpoint case uses a port that is bound and released, so the
  refusal is deterministic rather than a guessed-closed port.
- **Fixture isolation.** Each case gets its own constitution checkout and consumer project under one `mktemp -d`;
  `git` author/committer identity, `HOME` and `GIT_CONFIG_NOSYSTEM` are set so the run is hermetic.
- **Not a proof about the real index.** A green run proves the *wiring* decides and writes correctly; it says
  nothing about whether any repository is indexed on the real DeepWiki (§11.4.289) — only a live
  `deepwiki.sh detect <owner/repo>` does.

## Internal behaviour

1. Builds a fixture constitution (`mk_const`) containing the hook under test and a copy of `scripts/deepwiki/`, and a
   fixture consumer (`mk_proj`) with an H1 README and a `github.com` origin remote.
2. Starts the fake responder (`fake_server`) or the counting listener (`counting_server`) on an ephemeral loopback
   port and reads its URL from a file.
3. Runs `post_update_hook.sh --project-root <consumer>` with `CONST_DIR`/`PROJECT_ROOT` explicitly set and the mode in
   `DEEPWIKI_BADGE_SYNC`, capturing stdout+stderr (`run_hook`).
4. Asserts per case on: hook exit status, the engine's verdict line, the presence/absence of the badge in
   `README.md`, the README's sha256, and the listener's connection count.

Named helper override: `DEEPWIKI_WIRING_HOOK_SRC=<path>` makes the suite test a **different** `post_update_hook.sh`.
That is the single seam the paired mutation test uses to re-run these exact assertions against a mutant.

## Related scripts

- `tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh` — the paired §1.1 mutations that prove these cases bite.
- `scripts/post_update_hook.sh` — STEP 5d, the code under test.
- `scripts/deepwiki/deepwiki.sh` · `scripts/deepwiki/deepwiki.py` — the engine.
- `scripts/deepwiki/test_deepwiki.sh` · `scripts/deepwiki/mutation_test_deepwiki.sh` — the engine's own suite.

**Last verified:** 2026-12-04 — `PASS` (8 cases, 0 failed), ~12 s wall clock, no network.
