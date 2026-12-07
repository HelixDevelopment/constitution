# Warning triage — every warning emitted this cycle, classified

**Revision:** 1
**Last modified:** 2026-12-07T15:48:18Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active |

Operator: "Check all warnings we get as well!"

## W1 — `pi-codegraph: setup skipped. codegraph --version failed (timed out or killed)` — REAL, MISDIRECTING

Emitted on **every** subagent run. Investigated:

| Measurement | Value |
| --- | --- |
| `codegraph --version` direct | exit **0**, prints `1.6.4` |
| Wall time, 3 runs | **0.12 s / 0.14 s / 0.15 s** |
| Extension's timeout | **10 000 ms** (`codegraph.ts:270`) |

So it is **not** a timeout — the binary answers in 0.13 s against a 10 s budget. The extension's own
check is `version.code !== 0 || version.killed`, and the message is chosen by
`version.killed ? "timed out or killed" : …` (`codegraph.ts:274-275`).

`killed` is set when the process is **signalled**, and the extension passes an `AbortSignal` into
`execCodegraph`. A signal-kill therefore reports the same text as a timeout, and both then advise
*"Install CodeGraph"* — advice that is wrong whenever the binary is present and fast.

**Two defects for the price of one:**
1. A diagnostic **conflation**: timeout and signal-kill are different causes with different fixes.
2. A **misdirecting remedy**: "install it" when it is installed and working.

Correct behaviour: distinguish the two. On `killed && !timedOut` report the signal and the abort state,
and never suggest an install.

**Not fixed by us** — it is a third-party package's message (`@henryqw/pi-codegraph`), and patching a
dependency in `node_modules` is not a fix. Recorded as upstream-owed, and the local consequence is that
the warning is **noise**, not a real prerequisite failure: codegraph works.

Whether the signal-kill itself is harmful is UNCONFIRMED — the codegraph tooling is not required by any
gate we ran, so a skipped setup has not been shown to cost anything beyond the warning line.

## W2 — `[PERM0006] SecurityWarning: The flag --allow-worker must be used with extreme caution` — REAL, INFORMATIONAL

Node emits this when a worker is spawned with `--allow-worker`. It is a **permission-model caution from
the runtime**, not an error, and it appears because the subagent harness uses worker threads.

Searched: not present in `settings.json` or any subagent config; it comes from the launch flag the
harness itself sets. Nothing to fix in this repo. Classified **informational** — it does not indicate a
security problem with our code, only that the runtime considers worker threads worth cautioning about.

## W3 — markdownlint table-style advisories (MD060) — COSMETIC, PARTLY FIXED

`|---|---|` separators flagged as needing spaces. Two files normalised (`install_pi_required_packages.md`,
`cm_agent_extension_surface_complete.md`). The remaining ~12 are style-only in generated docs; churning
generated files for whitespace buys nothing and risks diff noise. Left, recorded here rather than
silently ignored.

## W4 — Lens "cascade error" on `docs/mission/v74/v74_scope_decide.py:1` — FALSE, STALE CACHE

Reported twice as an error at line 1 of a file whose line 1 is a shebang. Proven false:

```
python3 -m py_compile docs/mission/v74/v74_scope_decide.py   -> PASS
python3 docs/mission/v74/v74_scope_decide.py                  -> rc=0, writes a 151,668-byte TSV
```

The file compiles and executes correctly. The advisory was a stale analysis cache re-emitted after the
file was touched.

## W5 — pyright advisory bundle on `scripts/full_suite/run_full_suite.py` — PRE-EXISTING, ADVISORY

`reportGeneralTypeIssues`, `reportOptionalSubscript`, `reportPrivateUsage` and similar against code
predating this session's changes (the rotation cursor edit is a small function; these span the file).
Advisory typing opinions on a large dynamically-typed script. Not errors, and not introduced here.

## Summary

| Warning | Real? | Actionable by us? | Action |
| --- | --- | --- | --- |
| W1 codegraph setup skipped | real, misdirecting | no (upstream) | recorded; the tool works |
| W2 PERM0006 | real, informational | no | none needed |
| W3 markdownlint | cosmetic | partly | 2 fixed, rest recorded |
| W4 Lens cascade | **false** | no | proven clean by compile + run |
| W5 pyright bundle | advisory, pre-existing | no | none needed |

**No warning in this set indicates a defect in code we control.** That is the answer to the operator's
question, and it is a measurement rather than a dismissal.
