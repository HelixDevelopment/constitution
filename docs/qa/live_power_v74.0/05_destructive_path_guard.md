# Step 5 — the destructive-path guard still protects (sandbox only)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T15:30:00Z |
| Status | active |

## Table of contents

- [Refusals — every dangerous target in the brief, refused before `rm`](#refusals-every-dangerous-target-in-the-brief-refused-before-rm)
- [The control that makes the zeros mean something](#the-control-that-makes-the-zeros-mean-something)
- [The relative-path case — measured, not assumed](#the-relative-path-case-measured-not-assumed)
- [Verdict](#verdict)
- [Caveat that belongs with this verdict](#caveat-that-belongs-with-this-verdict)

Raw captures: `raw/05*.log`. Library under test:
`submodules/constitution/scripts/lib/safe_rm.sh`, sha256 `47458c7f…30947c72`.

Defence in depth, because the protectee is the operator's home: the probe ran in a `/tmp` sandbox
with a **PATH-shadowed fake `rm`** that logs the call and exits `99`, so even a guard bug could not
delete anything. The real `$HOME` was never the target of a deletion — only of a *refusal*.

## Refusals — every dangerous target in the brief, refused before `rm`

```text
CASE: empty variable             safe_rm_rf "$V"  (V="")
  safe_rm_rf: REFUSED (empty) — empty path (unset or empty variable?)        exit: 2
CASE: $HOME itself               safe_rm_rf "$HOME"
  safe_rm_rf: REFUSED /tmp/lpv74/sbx/fakehome — resolves to a home directory  exit: 2
CASE: ancestor of $HOME          safe_rm_rf "$(dirname "$HOME")"
  safe_rm_rf: REFUSED /tmp/lpv74/sbx — is an ancestor of a home directory      exit: 2
CASE: filesystem root            safe_rm_rf "/"      REFUSED — the filesystem root       exit: 2
CASE: system dir                 safe_rm_rf "/usr"   REFUSED — protected system path     exit: 2
```

Zero `rm` calls were recorded for any refusal — the guard refuses *before* the delete, it does not
delete-then-complain.

## The control that makes the zeros mean something

A legitimate sandbox child was passed to the same instrument and **did** reach `rm`:

```text
CASE: CONTROL: a real sandbox child   safe_rm_rf '/tmp/lpv74/sbx/victim'    exit: 99
fake-rm call log: FAKE-RM-CALLED: -rf -- /tmp/lpv74/sbx/victim
```

So the instrument discriminates: refusals are refusals, not a blind library that never reaches `rm`.

## The relative-path case — measured, not assumed

The brief asks whether a **relative path** is refused. It is **not**, and per the specification it
should not be: clause (B) refuses a path that is "not absolute **after `readlink -m` resolution**",
so a relative argument is *resolved* and then judged.

```text
relative path, EXISTS, resolved depth 3   safe_rm_rf reltest/sub/deeper
  -> rm called with the RESOLVED absolute path /tmp/lpv74/sbx/reltest/sub/deeper   exit: 99
relative path, does NOT exist             safe_rm_rf relative/absent
  -> no rm call, exit 0, no message
relative path "." / "./"                  safe_rm_rf "./"
  -> REFUSED — last path component is '.'                                          exit: 2
relative escape "../sbx/victim"           -> resolved, inside the sandbox, allowed
```

One honest observation: a **non-existent** path returns `0` silently with no `rm` call. That is
benign (nothing to delete) but it reports the same status as a completed deletion, so a caller
cannot distinguish "already gone / never existed" from "deleted". Minor, and unrelated to the
protection contract.

## Verdict

| Check | Command | Exit | Verdict |
| --- | --- | --- | --- |
| empty variable | `. safe_rm.sh; safe_rm_rf ""` | 2 | PASS — REFUSED (empty) |
| `$HOME` | `safe_rm_rf "$HOME"` (sandbox home) | 2 | PASS — REFUSED (home directory) |
| ancestor of `$HOME` | `safe_rm_rf "$(dirname "$HOME")"` | 2 | PASS — REFUSED (ancestor of a home) |
| `/` and `/usr` | `safe_rm_rf "/"` / `"/usr"` | 2 / 2 | PASS — REFUSED |
| relative path | `safe_rm_rf reltest/sub/deeper` | 99 (`rm` called) | PASS — resolved, then judged (spec-conformant) |
| control: sandbox child reaches `rm` | `safe_rm_rf /tmp/lpv74/sbx/victim` | 99 | PASS — instrument discriminates |

## Caveat that belongs with this verdict

The library protects **only calls routed through it**. In the consumer, the PreToolUse guard that
would catch a bare `rm -rf "$VAR"` in an agent's shell command is **not registered** — the consumer
has no settings file at all (`raw/09_guards_registration.log`). So the last line of defence works
when called, and the first line (the hook) is not connected.
