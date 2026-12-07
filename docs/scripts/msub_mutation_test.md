# msub_mutation_test.sh — the paired mutation proof for `/msub verify`

**Revision:** 2
**Last modified:** 2026-12-07T15:42:46Z

## Overview

`scripts/agent_extensions/pi-msub/msub_mutation_test.sh` drives the real `/msub` command surface
(`cli.ts` — the same `runMsub()` the Pi command handler calls) against synthetic credential pools and shows
every polarity of the gate on that one instrument:

- a **clean pool** of two distinct accounts must **PASS** (otherwise a gate that always FAILs would satisfy
  every other case — the §11.4.201(1) false-positive guard);
- one account captured twice must **FAIL**, naming the account and both slots;
- a pool whose slots carry **no stable account claim** must be **BLIND**, never PASS.

It exists because a gate nobody has watched FAIL is an unvalidated instrument (§11.4.115(F), §11.4.201,
§1.1).

## Prerequisites

- `node` 22+ on `PATH` (native TypeScript type stripping; measured on 26.8.1). Absent ⇒ `VERDICT: BLIND`,
  exit 2, and nothing is proven either way.
- `index.ts` / `cli.ts` beside the script, and `scripts/lib/safe_rm.sh` from the repository root.
- No network, no device, no real credential. Every fake token is a JWT-shaped string built in the sandbox;
  no real token is read, written or printed (§11.4.10).
- No `PI_MSUB_*` variable needs to be set: the script sets them into its own `mktemp -d` sandbox, so the
  operator's real `~/.pi/agent` is never touched.

## Usage examples

```bash
# run the whole suite (exit 0 = every case passed, 1 = a case failed, 2 = BLIND)
scripts/agent_extensions/pi-msub/msub_mutation_test.sh

# show each CLI invocation, its exit code and its full output
scripts/agent_extensions/pi-msub/msub_mutation_test.sh --verbose
```

The transcript ends with the four verdicts quoted verbatim, so the polarity is visible without reading
every case:

```
clean pool   : VERDICT: PASS n=2 determined=2 distinct=2 undetermined=0 oauth=2 failures=0 warnings=0
duplicated   : VERDICT: FAIL n=2 determined=2 distinct=1 undetermined=0 oauth=2 failures=1
re-login     : VERDICT: FAIL n=2 determined=2 distinct=1 undetermined=0 oauth=2 failures=1
undetermined : VERDICT: BLIND n=2 determined=0 distinct=0 undetermined=2 oauth=2 failures=0 warnings=0
```

## Cases

| Case | What it proves |
| --- | --- |
| C1 | a clean pool of two accounts PASSes; the identity is `sha256(claim)`, **not** `sha256(secret)` (both hashes are asserted to differ, so the assertion has teeth); output is deterministic across runs (§11.4.50) |
| C2 | the same credential in two slots FAILs, naming the duplicate identity and both slots |
| **C2b** | **the mutant this fix exists for** — two slots with **different** tokens (asserted different, and asserted to hash differently under the old rule) for the **same** `user_id` must FAIL with `distinct=1`. Under the pre-fix secret-derived identity this case reproduces the false PASS |
| C3 | a non-`oauth` slot FAILs |
| C4 | a slot whose stored identity disagrees with its credential's account claim FAILs (`cannot be trusted`) |
| C5 | zero slots is SKIP, never PASS |
| C6 | an unreadable slot is BLIND |
| C7 | `capture` refuses to overwrite an existing slot, names what it would replace, and replaces it only under `--force` |
| C8 | the slot file is mode 600 and the slot **directory** is mode 700 on every capture |
| C9 | no credential value appears in `capture`/`slots`/`verify` output — with a control needle proving the search can see a present value (§11.4.201(7)(b)) |
| C10 | a path-traversal slot name is refused with the usage code and writes nothing outside the slots directory |
| C11 | `slots` lists every slot and flags the duplicate pair |
| C12 | `use` places a slot back into `auth.json`, backs the previous file up, and reports the **claim's** identity |
| C13 | the Pi command wiring really runs: the default export is loaded, the `msub` command is registered, and the handler publishes the verdict to the notice and the footer |
| C14 | two slots with **no** stable account claim ⇒ UNDETERMINED ⇒ **BLIND**, and explicitly not PASS: undetermined is never counted as distinct |
| C15 | a JWT carrying only per-token claims (`jti`/`iat`/`exp`/`type`) has **no** identity — per-token claims are never identity |
| C16 | the Anthropic shape: two different tokens with the **same** account field are one account ⇒ FAIL, with `basis=entry:email` |

## Edge cases

- **A prerequisite missing** (`node`, `index.ts`, `cli.ts`, `safe_rm.sh`) is `VERDICT: BLIND` and exit 2 —
  never a silent clean zero, because zero cases run is not zero defects.
- **The sandbox is removed through `safe_rm_rf`** (§11.4.287) on `EXIT`, and its root comes from `mktemp -d`.
- **`$HOME` is never reassigned**: the fixtures set the module's own `PI_MSUB_DIR` / `PI_MSUB_AUTH`, which is
  the documented indirection (the incident §11.4.287(D) forbids is a *script* rewriting `HOME`).
- A case that mutates a slot writes it with mode 0600 so the mode assertion in C8 is not disturbed.
- `PROVIDER` is a script-level variable; C16 sets it to `anthropic` for its own section and restores it.

## Internal behaviour

One `mktemp -d` sandbox; one subdirectory per case, each holding its own `auth.json` and `slots/`. Helpers:

| Helper | Purpose |
| --- | --- |
| `fake_jwt <user_id> <token_id>` | a JWT whose `user_id` is the stable claim; `token_id` stands in for everything that re-issues per login (`jti`, `iat`, `exp`, signature) |
| `fake_per_token_jwt <token_id>` | a JWT carrying only per-token claims, so it has no account identity at all |
| `seed_auth <dir> <provider> <secret> [field] [value]` | writes a Pi-shaped `auth.json` with one `oauth` entry, optionally carrying an account field |
| `run_cli <dir> <argv…>` | runs `cli.ts` with `PI_MSUB_*` pointed into the case directory; sets `CLI_OUT` / `CLI_RC` |
| `hash_of <value>` | `sha256(value)[:12]`, the tool's truncation, so expected identities can be computed |

Each assertion prints `PASS <case>` or `FAIL <case> | <why>`; the script exits non-zero if any failed, so it
is usable as a pre-build gate.

## Related scripts

- `scripts/agent_extensions/pi-msub/index.ts` — the implementation under test.
- `scripts/agent_extensions/pi-msub/cli.ts` — the driven entry point.
- [`docs/scripts/msub.md`](msub.md) — the command reference.
- [`docs/findings/msub-identity-defect.md`](../findings/msub-identity-defect.md) — the defect C2b guards.

Constitution anchors: §1.1 (a gate needs a paired mutation), §11.4.115(F) (observed before trusted),
§11.4.201 (PASS / FAIL / BLIND are different answers; a false-positive gate is its own defect), §11.4.50
(deterministic verdicts), §11.4.10 (no credential leakage), §11.4.287 (sanctioned delete).

## Last verified

2026-12-07 — `VERDICT: PASS cases=69 failed=0` on Node 26.8.1, with the four polarity verdicts quoted above.
The same suite run against the pre-fix `index.ts` fails 23 cases, including C2b
(`a false PASS is not reported | the defect reproduced: one account counted as two`).
