# Hooks FAQ — real questions about the PreToolUse guards

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-18T19:18:03Z |
| Status | active |
Questions users actually ask about `scripts/hooks/`. Reference detail is in
[`../manuals/hooks_manual.md`](../manuals/hooks_manual.md); walkthroughs in [`../guides/hooks_guide.md`](../guides/hooks_guide.md).

---

**I added the guard file. Why is nothing blocked?**

Because a shipped hook protects nothing until it is registered. Guards are invoked by the harness through a
`PreToolUse` entry in `settings.json`; an unregistered file is inert. `guard-destructive-paths.py` is deliberately
not self-registered, because registration needs the operator's consent (§11.4.287). Registration also takes effect
at session start — a hook added mid-session may not fire until you restart.

---

**Why exit 2 and not a normal error code?**

Exit 2 is the Claude Code PreToolUse contract for BLOCK, and it is what feeds the stderr text back to the agent as
the refusal reason. Any other non-zero code would be a non-blocking error — the call would proceed. The guards
therefore never use other codes; `2` means stopped, `0` means allowed, and there is no third outcome.

---

**Why did the guard block a command that certainly cannot delete `/home`?**

Because the guard is a **text scan**, not an evaluator. If it cannot resolve a value that flows into a recursive
delete, it fails closed rather than assuming the value is harmless. The stated cost is exactly this: a guard defect
can block harmless commands until it is fixed, and that cost is preferred over allowing an uninspected destructive
command (§11.4.201(4)).

---

**Why is class P not overridable when the other classes are?**

Class P means the target **is** a protected location — the filesystem root, a system directory, `/home`, `$HOME`, an
ancestor of `$HOME`, or a glob that can match one. Allowing an in-band reason to unlock that would make the
safeguard a suggestion. Class X is likewise non-overridable: an unparseable payload is not evidence that the command
is safe. Everything else (H, V, U, and the commit-path blocks) is overridable with an audited marker.

---

**I wrote a `# guardrails:allow` marker and it was still blocked. Why?**

Three likely causes: (1) the class was P, X, or a host-power command, which the marker never unlocks; (2) the marker
was not at the **top level** of the command — text inside quotes, a heredoc body, `bash -c`, a trap, or `$(…)` does
not count; (3) you hit a guard that has no escape path for that operation at all — the dispatch path of
`guard-work-track-binding.sh` has no escape, so the fix is to relabel the dispatch.

---

**Why does the branch guard not block the branch I created with a variable?**

Because a static text scan cannot resolve a cross-segment variable (`b=feature/x; git checkout -b $b`), `eval`, or
encoded indirection. That is stated as a limit, not hidden: the detective pre-build gate
`CM-BRANCH-NAME-CONSISTENCY` inspects real `refs/heads/feature/*` state no matter how a branch was created, and it is
the actual enforcement boundary. The hook is defence in depth.

---

**A delete/rename is allowed by the hook. Why does it still say the rule is enforced?**

Because the guarantee for the evidence store lives in the **reader**, not the hook.
`guard-evidence-store-write.sh` only raises the cost of the most direct path; one level of indirection (`printf … >>
store`, a helper script, a symlink) presents no `Write` tool call and is not blocked. The
`critical_blocker_gate.sh` reader checks authorship on every read, so a forged row is caught regardless of how it was
written. The test suite asserts the bypass still succeeds — an explicit measured fact rather than an implied-away one.

---

**My dispatch was refused for "alias correctness" even though the label format looks right.**

A format-valid label is not enough: the `<alias>` field must match the live alias derived from
`CLAUDE_CONFIG_DIR` (basename `.claude-<alias>`). A remembered or hand-typed alias fails. Check it with
`basename "$CLAUDE_CONFIG_DIR"`.

---

**Can I put the model or effort field as `?`?**

Yes. An honest `?` model, an honest `?` effort, or a label with no model/effort field at all is a valid label and is
never a block-cause — all of the 3-, 4- and 5-field forms are accepted so a dispatcher mid-migration is not blocked.
Fabricating a value to satisfy the guard is the actual violation (§11.4.6).

---

**A guard blocked my commit and I cannot read the workable-items DB. Is that a bug?**

No — the fail-closed behaviour is by design. An unreadable registry or an ambiguous scope blocks with a clear reason,
because a binding decision that cannot be verified must not be assumed correct. Restore registry readability; do not
look for a flag that turns the check off. On the commit path only, the audited `# guardrails:allow <reason>` marker
downgrades the block to a WARN.

---

**Is a hook a security boundary?**

No, and the code says so in its own header. Every guard is best-effort prevention at the tool-call boundary;
`NotebookEdit` and MCP shell/file tools bypass the PreToolUse matchers entirely, and text the guard cannot resolve
fails closed rather than being proven safe. The detective gates and the reader-side authorship check are the
boundaries.

---

**How do I know a guard is not a bluff gate?**

Run its suite: `test_guard_forbidden_commands.sh`, `test_guard_destructive_paths.sh`, `test_guard_bypasses.py`, and
the per-guard `test_guard_*.sh` files. A guard is validated only when it has been **observed failing** on the broken
artifact (§11.4.115(F)); the bypass suite's still-succeeding entries are intentional, because a named limit is a
measured fact.

---

**The pull / `setup.sh` stopped with "pdftotext (poppler) is a setup dependency". What do I do?**

Install poppler (Debian/Ubuntu `sudo apt-get install poppler-utils`, Fedora/RHEL `sudo dnf install poppler-utils`, Arch `sudo pacman -S poppler`, openSUSE `sudo zypper install poppler-tools`, Alpine `sudo apk add poppler-utils`, macOS (Homebrew) `brew install poppler`) and re-run. The check runs first on the install paths (the curl installer `install_constitution.sh`, exit 3, `--dry-run` included; `install.sh`, `setup.sh`, the post-update hook, exit 1) and they write nothing, so a stopped run leaves the project unchanged; `update_constitution.sh` has already updated the constitution when the hook stops (exit 1, update kept), and `update.sh` only warns. A `pdftotext` that cannot extract a test PDF counts as missing; `setup.sh --check-only` runs its drift check first and exits 4 (not 1) when only the tool is missing. It applies to the default full mode only; `CONSTITUTION_RULES_SWEEP=rules-only|off` are the declared partial / opt-out modes, where the tool is not checked and its absence is not reported. See [`../guides/setup_script.md`](../guides/setup_script.md).
