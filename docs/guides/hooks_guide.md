# Hooks Guide — getting a guard to allow your work, and knowing which one blocked you

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:51:21Z |
| Status | active |

## Table of contents

- [Task 1 — "I want to register the guards in my project"](#task-1-i-want-to-register-the-guards-in-my-project)
- [Task 2 — "A hook blocked me and I need to know which rule"](#task-2-a-hook-blocked-me-and-i-need-to-know-which-rule)
- [Task 3 — "I need the documented exception, not a workaround"](#task-3-i-need-the-documented-exception-not-a-workaround)
- [Task 4 — "My dispatch has no label and I do not know my alias"](#task-4-my-dispatch-has-no-label-and-i-do-not-know-my-alias)
- [Task 5 — "I want to prove a guard is not a bluff gate"](#task-5-i-want-to-prove-a-guard-is-not-a-bluff-gate)
- [Task 6 — "A guard is failing me on legitimate work"](#task-6-a-guard-is-failing-me-on-legitimate-work)

Task-shaped walkthroughs for `scripts/hooks/`. Reference detail (classes, contracts, exit codes) is in
[`../manuals/hooks_manual.md`](../manuals/hooks_manual.md); recurring confusion is in
[`../faq/hooks_faq.md`](../faq/hooks_faq.md).

**Who this is for:** someone who has never registered a hook, or who just had a tool call refused with exit 2 and
wants to know why and what to do.

---

## Task 1 — "I want to register the guards in my project"

**You want:** the guards to actually fire in this checkout.

A guard file that exists in `scripts/hooks/` protects **nothing** until the harness is told to call it. Registration
is a `settings.json` hooks block naming the script as a `PreToolUse` matcher, and it is an operator decision — no
install step writes it for you.

**Steps**

1. Confirm the guard is present and executable:
   ```bash
   ls -l scripts/hooks/guard-forbidden-commands.sh scripts/hooks/guard-destructive-paths.py
   ```
2. Open the `settings.json` that applies to your scope (project `.claude/settings.json` for a project-wide
   registration, or the user-level equivalent for every project).
3. Add a `PreToolUse` entry that runs the guard for the tool classes it covers — `Bash` for the command guards,
   plus `Write` / `Edit` / `MultiEdit` for `guard-destructive-paths.py`, and `Agent` / `Task` / `TaskCreate` for the
   label and work-binding guards.
4. Start a fresh session — hook registration is read at session start.

**Verify it worked** — a registration you have not exercised is a claim, not a fact. Ask for something the guard
must refuse and confirm exit 2 plus a reason on stderr:

```bash
printf '%s' '{"tool_name":"Bash","tool_input":{"command":"sudo true"}}' | scripts/hooks/guard-forbidden-commands.sh; echo "exit=$?"
```

Expect `exit=2`. An `exit=0` here means the guard does not see that payload shape — do not conclude the rule is
enforced.

---

## Task 2 — "A hook blocked me and I need to know which rule"

**You want:** to identify the guard, the class, and the sanctioned fix.

**Steps**

1. Read the **stderr text**. Every guard prints the refusal reason there; exit 2 is what delivers it back to the
   agent, so the message is the diagnosis, not decoration.
2. Map the message to the guard:

   | Message mentions | Guard | Rule |
   |---|---|---|
   | `--force`, `--no-verify`, `sudo`, `poweroff`, `adb install` | `guard-forbidden-commands.sh` | §6.T.3 / §6.U / §12 |
   | "protected", "class P", recursive delete, `HOME` reassignment | `guard-destructive-paths.py` | §11.4.287 |
   | `feature/<name>` not registered, branch create | `guard-branch-consistency.sh` | §11.4.181 |
   | commit file set, group's canonical branch, unticketed dispatch | `guard-work-track-binding.sh` | §11.4.191 |
   | expected label form `(T<N>/<branch> - <alias> …)` | `guard-track-branch-label.sh` | §11.4.182 |
   | evidence store, producer may not write | `guard-evidence-store-write.sh` | spec 002 FR-031 |

3. Apply the **fix the message names**, not a different one. For a branch guard that means creating the branch with
   its registered name; for a label guard it means prefixing the dispatch `description` with the label.

**Verify it worked:** re-issue the same call and confirm exit 0 with no stderr text.

---

## Task 3 — "I need the documented exception, not a workaround"

**You want:** to proceed on a call a guard classifies as overridable.

The hatch is a **top-level single-line comment** containing `# guardrails:allow <reason>`, with a non-empty reason.

**Steps**

1. Decide whether the class is overridable at all. **Class P** (protected destructive target) and **class X**
   (unparseable / degraded) are never overridable; host-power commands are never overridable. Stop here for those.
2. Add the marker as a real comment at the top level of the command, e.g.
   ```bash
   rm -rf "$WORKTREE_DIR"  # guardrails:allow scratch worktree removed after landing
   ```
3. Expect a **WARNING** on stderr and exit 0 — the exception is auditable in the transcript by design.

**Verify it worked:** exit 0, and your reason string appears in the stderr warning. If it silently passed with no
warning, the marker was not parsed (it was inside quotes, a heredoc, `bash -c`, a trap, or `$(…)` — none of those
count).

**Where this does not apply:** a marker does not downgrade class P, does not override host-power refusal, and does
not make a mis-tracked *dispatch* legal — the dispatch path has no escape, so relabel the dispatch instead.

---

## Task 4 — "My dispatch has no label and I do not know my alias"

**You want:** a label the guard accepts.

**Steps**

1. Derive your live alias from the environment rather than memory:
   ```bash
   basename "${CLAUDE_CONFIG_DIR:-}"
   ```
   `.claude-claude1` → alias `claude1`.
2. Build the label from the track, branch, alias, and — optionally — model and effort:
   `(T1/main - claude1 - opus - high)`.
3. Prefix the dispatch `description` with it, followed by the ticket id.

**Verify it worked:** the dispatch runs. If it is refused, the message names the expected form; if it is refused for
alias correctness, compare your label's alias field against step 1 — a remembered alias is the usual cause.

---

## Task 5 — "I want to prove a guard is not a bluff gate"

**You want:** evidence that the guard actually catches its own negation.

**Steps**

1. Run the guard's own suite:
   ```bash
   bash scripts/hooks/test_guard_forbidden_commands.sh
   bash scripts/hooks/test_guard_branch_consistency.sh
   python3 scripts/hooks/test_guard_bypasses.py
   ```
2. Read the pass/fail counts, not just the exit code.
3. If you are changing a guard, add a payload that would slip through the old version and confirm it is now blocked.

**Verify it worked:** the suites report zero failures **and** the bypass suite still lists the bypasses that are
known to succeed. Those entries are deliberate: a named limit is a measured fact, an implied-away one is a bluff.

---

## Task 6 — "A guard is failing me on legitimate work"

The systematic route, in order:

1. **Reproduce** the exact call and capture the stderr text (§11.4.292 — reproduce before fixing).
2. **Classify:** protected (P/X) or overridable (H/V/U, commit path)? That decides whether a marker is legal at all.
3. **Check the fail-closed paths:** an unreadable workable-items DB or an ambiguous scope blocks by design. A
   non-JSON payload is not the cause (that is allowed with a warning).
4. **Only then** treat it as a guard defect: add a regression payload to the guard's suite that fails on the current
   code, fix the guard, and confirm the new payload passes and every prior payload still behaves.
