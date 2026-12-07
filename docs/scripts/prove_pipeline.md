# `prove_pipeline.py` — the §1.1 mutation proof of the facade and inbound code

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [Exit codes](#exit-codes)
- [What the checks pin](#what-the-checks-pin)
- [Edge cases](#edge-cases)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/issue_sync/prove_pipeline.py` holds CHECKS — assertions over the **real** `pipeline`/`inbound` code
driven through an in-memory tracker double — and MUTATIONS, each of which re-implements one defect by
patching the real module. The proof passes only when the control run satisfies every check **and** each
mutation makes its named check fail. Without the mutation arm the checks would be decoration (§1.1).

Mutations named in the file: an outbound leak, an inbound instruction-following render, a silently applied
conflict, a printed token.

## Caller contract

```
python3 -m issue_sync.prove_pipeline
scripts/issues_sync_pipeline.sh --prove-failure
```

No arguments, no options. It builds its own throwaway DB, config and tracker double; it sets
`GITHUB_TOKEN` only inside the token test, and removes it in a `finally`.

## Exit codes

- `0` — control green and every mutation caught.
- `1` — a check failed or a mutation survived.

## What the checks pin

Outbound never leaks DB text (a marker planted in `forensic_anchor` and `body_md` must not reach the
tracker); inbound text is inert data (it must appear **only** inside a fence long enough to contain it, and
`subprocess.run` / `os.system` must never be called); a conflict is never silently applied (the human title
survives and no proposal is written); a captured conflict then lets the DB win (the title resets and exactly
one `--conflict--` proposal holding the human text exists); no token is ever printed while
`GITHUB_TOKEN: found` still appears; a secret in inbound text is withheld from the proposal; an engine-owned
issue is not re-imported.

## Edge cases

- The fence assertion is structural, not textual: it walks the proposal line by line and only considers text
  **outside** the fence, so a needle inside a correctly-escaped fence passes.
- The token check sums the output of four subcommands plus `token_status`, because a secret could leak from
  any of them.

## BLIND vs PASS

A surviving mutation is a FAIL, never a skip and never a pass. A check that cannot run (an exception) fails
the run rather than being counted as satisfied.

## Related documents

`docs/scripts/tests_support_inbound.md`, `docs/scripts/pipeline.md`, `docs/scripts/inbound.md`,
`Constitution.md` §1.1, §11.4.289, §11.4.10.
