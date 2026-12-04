# CON-312 verification — live host-only run, VERIFIED

**Revision:** 1
**Last modified:** 2026-12-04T16:30:25Z

## The item

Installer SIGPIPE behaviour under `set -o pipefail`. Surface: **host-only** (no device required), which is why this
item can reach VERIFIED-DONE on this host — §11.4.292 forbids promoting it without a live run at the matching
evidence class.

## Why this run exists

The item sat at PROVISIONAL (§11.4.290) because an earlier audit could only bound the suite at 60 s and got rc=124
with no verdict. A timeout is not a result. This is the unbounded run the conductor performed instead.

## Captured evidence

`docs/qa/con-312/sigpipe-run.log` holds the verbatim captured run. Summary line:

```
sigpipe: PASS 67 FAIL 0
```

The suite carries its own controls: a Z-pipe and a here-string mutant are each shown to be flagged by its static
scan, and a no-reset mutant is shown to differ from a clean run. A green run here is therefore not a vacuous pass.

## Non-claims

This verifies SIGPIPE/timeout behaviour on THIS host with THIS shell set (GNU and uutils drivers). It does not prove
behaviour on another distribution, another `timeout` implementation, or under a real interactive terminal a CI
runner cannot reproduce.
