# `test_adapters.py` / `test_adapters.sh` — the adapter test suites (one name, two suites)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The Python suite: `scripts/issue_sync/tests/test_adapters.py`](#the-python-suite-scriptsissue_syncteststest_adapterspy)
- [The shell suite: `scripts/label-sync/adapters/tests/test_adapters.sh`](#the-shell-suite-scriptslabel-syncadaptersteststest_adapterssh)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

Two different suites carry this basename, and the §11.4.18 ratchet matches a script to its guide by
**basename**, so this one guide is credited with both. It documents both:

| Script | Suite |
| --- | --- |
| `scripts/issue_sync/tests/test_adapters.py` | offline provider-adapter request/response tests (Python) |
| `scripts/label-sync/adapters/tests/test_adapters.sh` | hermetic CLI-agent adapter tests (shell) |

The second one is described at the end of this guide; everything before that is the Python suite.

## The Python suite: `scripts/issue_sync/tests/test_adapters.py`

`scripts/issue_sync/tests/test_adapters.py` asserts what each adapter **builds** and how it reads what comes
back, with no network at all: the request path and body per provider, the normalised issue shape, the
refusal of a non-HTTPS URL, the refusal of a redirect, `network_ambiguous_write` on a POST that may have
landed, `Retry-After` handling, and the capability gating that keeps an unproven host read-only.

The fake transports prove only this tool's own logic (§11.4.289); they say nothing about how a real provider
answers.

**Caller contract** for the Python suite:

```
cd scripts && python3 -W ignore -m unittest discover -s issue_sync/tests -p 'test_adapters.py'
```

No options, no arguments, no environment. The suite's own gate (`cm_issues_sync_pipeline_proof.sh`) runs it
as part of the pre-build sweep.

**Exit codes:** `unittest`'s own — `0` when every case passes, `1` otherwise. There is no partial credit and
no skip that counts as a pass.

**Prerequisites:** `python3` only. Every transport is a hand-written fake and every key file is a temporary
file the test creates, so no credential and no network are needed.

**Edge cases it pins:**

- A GitFlic token goes out as `Authorization: token <t>`, not `Bearer` — a scheme swap a real host would
  reject silently.
- `retry_after_seconds` accepts delta-seconds and an HTTP-date, falls back to exponential backoff on anything
  else, and clamps the result to 0..120.
- A capability flag that has not been proven keeps the write verb off even when the provider documents it.

## The shell suite: `scripts/label-sync/adapters/tests/test_adapters.sh`

A HERMETIC suite for the label-sync CLI-agent adapters: no real agent is run, and the payloads are the shapes
captured from / documented by each agent. It covers the shared lib and event CLI, the kimi/crush/aider/codex/
gemini/qwen hooks, the OpenCode plugin module, the generic supervising wrapper and `install_adapters.sh`
(dry-run, idempotency, backups, refusal of invalid or conflicting configs, `--home` isolation, rollback).
Real-agent runs live in `test_real_agents.sh`, not here.

```
test_adapters.sh [--only SECTION]     # SECTION = lib|kimi|crush|aider|codex|gemini|run|opencode|install
```

That is the only option. No other argument is accepted, and with no arguments every section runs.

**Inputs:** none. All state lives in temporary directories, and `HOME` is pointed at a POISONED temp directory
so any stray write to the real home is caught rather than performed. The `labelctl` binary cache is shared
deliberately (`LABEL_SYNC_BIN`), because rebuilding it per test would take minutes.

**Outputs:** `ok`/`FAIL` lines and a summary.

**Exit codes:** `0` all pass; `1` a test failed; `2` an ENVIRONMENT error — `jq`/`python3` missing, or
`labelctl` could not be built. The `2` is deliberately separate: a suite that cannot run has not passed.

**Dependencies:** bash, `jq`, python3 (≥ 3.11 with PyYAML), and node for the `opencode` section.

**Paired mutation:** the tests-first discipline (§11.4.43 / §11.4.224) is completed by
`../prove_adapter_mutations.sh`, which proves these assertions can fail (§1.1).

## BLIND vs PASS

Neither suite can report a clean result while blind. The Python suite reports a skip as a skip, never counted,
and a case that cannot construct its fixture fails rather than passing vacuously. The shell suite exits `2`
when its environment is incomplete, so "could not run" is never mistaken for "passed".

## Related documents

`docs/scripts/base.md`, `docs/scripts/credentials.md`, `docs/label-sync/ADAPTERS.md`,
`Constitution.md` §11.4.289, §11.4.27, §11.4.10, §11.4.43, §11.4.224.
