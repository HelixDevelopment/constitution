# Agent-stack posture — FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:00:00Z |
| Status | active |

## Table of contents

- [Why does this repository care how MY agent is configured?](#why-does-this-repository-care-how-my-agent-is-configured)
- [Is `enableAllProjectMcpServers: false` going to break my project servers?](#is-enableallprojectmcpservers-false-going-to-break-my-project-servers)
- [The gate says my host has findings. Is my build blocked?](#the-gate-says-my-host-has-findings-is-my-build-blocked)
- [Why is a missing `timeout` on a hook such a big deal?](#why-is-a-missing-timeout-on-a-hook-such-a-big-deal)
- [My installer failed during a pull. Why did the pull exit 3?](#my-installer-failed-during-a-pull-why-did-the-pull-exit-3)
- [Why not make every wiring failure fatal, then?](#why-not-make-every-wiring-failure-fatal-then)
- [The applier moved my `opencode.jsonc`. Where did it go?](#the-applier-moved-my-opencodejsonc-where-did-it-go)
- [Why two config files at all — can't opencode just read both?](#why-two-config-files-at-all-cant-opencode-just-read-both)
- [What if I need a permissive setting for a specific experiment?](#what-if-i-need-a-permissive-setting-for-a-specific-experiment)
- [Does any of this touch my credentials?](#does-any-of-this-touch-my-credentials)
- [How do I know the checker itself is not bluffing?](#how-do-i-know-the-checker-itself-is-not-bluffing)

**Authority:** §11.4.252 · §11.4.201 · §11.4.232 · §11.4.106 · §11.4.287 · CON-656

## Why does this repository care how MY agent is configured?

Because the defaults decide whether cloning a repository is a read or an execution.
`enableAllProjectMcpServers: true` launches the server commands declared in any
cloned repository's `.mcp.json`, with no prompt. That is not a preference; it is the
difference between "I looked at this repo" and "I ran whatever it shipped". This
repository ships the mechanism that writes `.mcp.json` on every pull, so it is part
of the stack that produces the exposure.

## Is `enableAllProjectMcpServers: false` going to break my project servers?

No — it changes *where* the approval comes from. Two supported routes remain:

1. list the server explicitly in `enabledMcpjsonServers` (an allow-list that actually
   governs, instead of one made redundant by the blanket flag), or
2. declare the server in the project's `.mcp.json` and enrol it in that list.

What goes away is the case where a repository you have never read silently launches
a command.

## The gate says my host has findings. Is my build blocked?

Not by default. `CM-AGENT-STACK-NO-FAIL-OPEN` always enforces the **repository's own
declarations** (hermetic: it reads them against an empty temp home, so the verdict is
identical on every machine) and only **reports** your host's posture. Host
enforcement is `HELIX_AGENT_STACK_ENFORCE=1`, which the release/QA path sets.

Why the asymmetry: this repository cannot change your home from a build, and a
pre-build gate that hard-failed on a machine nobody has applied to yet would be a
false refusal (§11.4.201(1)) — the fastest way to teach everyone to bypass a gate.

## Why is a missing `timeout` on a hook such a big deal?

Because a hook runs on the critical path of **every** tool call. Two of the four hooks
the audit measured do network I/O (the decision gate posts to a hosted endpoint; the
prompt hook reads an index). With no timeout, one hung endpoint stops the whole
session with no bound and no error. With a timeout, the same hang costs one bounded
pause and leaves a record.

## My installer failed during a pull. Why did the pull exit 3?

That is the SC-09 fix. Before it, an agent-wiring failure printed a WARNING and the
hook still said "completed successfully" — a guard that could not fail. Now:

* every remaining step still runs (that part was right and is kept);
* the failure lands in the `DEFECTS` block of the summary;
* the hook exits `3`, distinct from `1` (ERRORS), so the two are tellable apart.

An **honest** absence does not do this: no platform installed on the host, the
external `claude` CLI missing, or a checkout that never carried the mechanism are
classified `EXTERNAL` and stay WARNINGs. That distinction is measured, not guessed
(see `scripts/lib/agent_wiring_verdict.sh`).

## Why not make every wiring failure fatal, then?

Because a CI container has no CLI agent installed and a minimal vendored checkout
does not carry every optional mechanism. Failing those would fire a defect on a host
that cannot possibly have the thing — the exact false-positive refusal §11.4.201(1)
forbids as strongly as a false pass. Both directions are asserted in
`tests/lib/test_agent_wiring_verdict.sh`.

## The applier moved my `opencode.jsonc`. Where did it go?

Next to where it was, as `opencode.jsonc.superseded.<UTC>`. The applier never
deletes: it folds any server the twin declared that the survivor did not (so no
capability is lost), then renames the twin. `mv` puts it back.

## Why two config files at all — can't opencode just read both?

It reads one, and the two declared `mcp` with **incompatible child schemas**
(`mcp.<name>` vs `mcp.servers.<name>`). Whichever loses silently drops either 21
servers or codegraph. "Both files exist" is not redundancy; it is a coin flip with a
capability as the stake.

## What if I need a permissive setting for a specific experiment?

Scope it (a project-local file the policy does not govern), declare it (a policy row
with your tolerated value and the reason), or waive it (§11.4.271: rostered
non-producer authoriser, unelapsed expiry, tracked item). What you must not do is
flip the default back silently — that is the fail-open class itself.

## Does any of this touch my credentials?

No. The applier copies whole JSON objects, never prints a value, and writes its
backup `0600` from birth. The verifier reports key *paths* and *values that are
booleans or enums*; a secret is never in its scope.

## How do I know the checker itself is not bluffing?

Three ways, all executed on every gate run:

* `--selftest` builds a golden-bad stack (all 12 targeted rules must FAIL), a
  golden-good stack (nothing may FAIL), a declared-grant negative control, and an
  unparseable-file fixture (must be BLIND, never PASS);
* each rule must FIRE on a synthetic dangerous artifact through the SAME code path
  before it may report PASS on a real file (§11.4.201(7)(b)) — an unvalidated rule
  reports BLIND instead;
* `scripts/gates/cm_agent_stack_no_fail_open_mutation_test.sh` proves each assertion
  is load-bearing by restoring the defect (a neutered detector, a hook emitter with
  no budget, a missing project authority, a deleted analyzer) and requiring the
  named assertion to flip.

Related: [`../manuals/agent_stack_policy_manual.md`](../manuals/agent_stack_policy_manual.md) ·
[`../guides/agent_stack_safe_defaults_guide.md`](../guides/agent_stack_safe_defaults_guide.md)
