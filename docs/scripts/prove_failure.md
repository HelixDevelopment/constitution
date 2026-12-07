# `prove_failure.py` — the §1.1 mutation proof of the verifier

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
- [The cases it pins](#the-cases-it-pins)
- [Edge cases](#edge-cases)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/issue_sync/prove_failure.py` builds an in-sync mirror over an in-memory GitHub-shaped tracker,
asserts the control verdict is `0`, then applies one mutation per case and asserts the verdict flips to its
expected non-zero code. It exists so that "the verifier catches a defect" is a measured fact instead of a
claim (§1.1).

It drives the **real** `cli.run` against a test double. It proves this package's own logic and is **not**
evidence about any real host (§11.4.289).

## Caller contract

```
python3 -m issue_sync.prove_failure            # run from scripts/ (package on sys.path)
```

No arguments, no options, nothing read from the environment. Everything it needs — the fixed item rows, a
throwaway DB, a throwaway git-backed `apply` config, the fake transports — it builds itself.

Reached from the operator surface as `scripts/verify_issues_sync.sh --prove-failure`.

## Exit codes

- `0` — the control verdict was `0` **and** every mutation was caught.
- `1` — at least one case did not behave as declared; the failing line is printed.

## The cases it pins

Mutation → expected verdict: tracker issue deleted `1`; title edited `1`; open item's issue closed `1`;
closed item's issue reopened `1`; duplicate key `1`; hidden footer stripped `1`; footer hash corrupted `1`;
DB status changed without a sync `1`; keyed issue with no item `1`; labels stripped `1`; a redaction canary
in the title `2` (a hard stop, never a pass).

Plus the two-host visibility cases, which pass only when the verdict is `2`, **no** double saw a write, and
the report names the expected reason: private owner mirrored to a public tracker (`private-to-public`), owner
mirrored to a different repo (`not-owning-repo`), target visibility undetermined
(`visibility-undetermined`), GitLab `internal` treated as undetermined, write verbs unproven
(`capability-unverified`), `apply_decision` naming no tracked file, routing data missing with several
prefixes, a host answering 429 to everything, a token that makes a private repo answer 404, and a
private-prefix item that must not reach the owner's public tracker.

A separate case plants a marker in both the DB `description` and the body and asserts neither is ever sent:
the mirror ships a GENERATED summary, not the DB's prose.

## Edge cases

- Each scenario re-creates its own double and DB, so one mutation cannot leak into the next.
- The visibility cases assert **no write happened** as well as the verdict: a `2` that still wrote would be
  the very leak the case exists to catch.

## BLIND vs PASS

A mutation that survives prints `FAIL` and exits `1`. A run where the control itself is not `0` cannot be
interpreted and also fails. There is no "skipped" state.

## Related documents

`docs/scripts/tests_support.md`, `docs/scripts/issue_sync.md`, `Constitution.md` §1.1, §11.4.289, §11.4.115.
