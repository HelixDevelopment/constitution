# Guard-hook registration FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T17:40:00Z |
| Status | active |
| Authority | §11.4.287, §11.4.228(D), §11.4.280, §11.4.200, §11.4.201 |

## Table of contents

- [Why did my project suddenly get a `.claude/settings.json`?](#why-did-my-project-suddenly-get-a-claudesettingsjson)
- [Will it overwrite my existing hooks, env block or permissions?](#will-it-overwrite-my-existing-hooks-env-block-or-permissions)
- [How do I know it is actually protecting anything?](#how-do-i-know-it-is-actually-protecting-anything)
- [I use Pi / OpenCode / Gemini / Qwen. Why does it say `unsupported`?](#i-use-pi-opencode-gemini-qwen-why-does-it-say-unsupported)
- [Something refused a command I know is safe. What now?](#something-refused-a-command-i-know-is-safe-what-now)
- [Can I get just one guard?](#can-i-get-just-one-guard)
- [How do I remove the registration?](#how-do-i-remove-the-registration)
- [Does a second pull re-write the file and create diff noise?](#does-a-second-pull-re-write-the-file-and-create-diff-noise)


Questions operators ask after a project pulls the constitution and sees guard
wiring in the setup output. Guide:
[guard-hook registration](../guides/guard_hook_registration.md).

## Why did my project suddenly get a `.claude/settings.json`?

Because it had none, and that is exactly the measured defect: §11.4.287's
destructive-path guard was shipped but registered nowhere, so a consumer with no
settings file had zero protection against the `rm -rf "$HOME"` shape that
destroyed a home directory. Setup (and every pull) now registers it. The file is
project-scoped and committable, so your team gets the same protection.

## Will it overwrite my existing hooks, env block or permissions?

No. The merge is keyed: an entry is "ours" only when its command contains the
guard's filename. Everything else — other `PreToolUse` entries, `PostToolUse`,
`env`, `permissions`, `model` — is preserved and verified by re-reading the file
after the write. A change is byte-identical on the second run, and only one
backup is ever kept per distinct content.

## How do I know it is actually protecting anything?

Because the installer refuses to say so without evidence. After writing the
entry it runs that exact command with a real payload carrying `rm -rf "$HOME"`,
requires exit 2 **with the guard's reason on stderr**, then requires a benign
command to exit 0. Anything else is reported `failed`, never `installed`. Check
by hand any time — [guide §6](../guides/guard_hook_registration.md#6-checking-it-yourself).

## I use Pi / OpenCode / Gemini / Qwen. Why does it say `unsupported`?

Because a settings entry would not fire there, and config that looks like
protection is worse than none:

- **Pi** — hooks are a TypeScript extension (`pi.on("tool_call")`); there is no
  settings key to register.
- **OpenCode / Kilo** — hooks are JavaScript plugin modules in `opencode.json`.
- **Gemini / Qwen** — a settings hook is documented but this repository has never
  exercised it end to end, so the verdict is `UNVERIFIED` and nothing is written.

Wiring those is tracked work; each becomes registerable the moment a probe proves
the invocation path.

## Something refused a command I know is safe. What now?

Read the reason on stderr. Class P (a recursive delete aimed at a protected path)
has no override by design. Classes H, V and U accept a real top-level comment
`# guardrails:allow <reason>`. If you believe the refusal is wrong, that is a
false-positive refusal — report it, because §11.4.201(1) treats a guard that
refuses correct work as a defect of the guard, not of your command.

## Can I get just one guard?

Yes: `install_agent_extensions.sh --guards destructive-paths` (or a comma list).
`--guards all` adds the four registry-dependent guards, and those are still
refused if their row has no verification probe.

## How do I remove the registration?

`python3 scripts/agent_extensions/agent_ext_hooks_config.py --file <settings> --marker guard-destructive-paths.py --remove`.
It removes only our entry, leaves the operator's hooks alone, and deletes only the
keys it created. `AGENT_EXTENSIONS=off` skips the whole wiring step on a pull.

## Does a second pull re-write the file and create diff noise?

No. The second run reports `already-present` and the file stays byte-identical —
asserted by `tests/extensions/test_guard_hooks_registration.sh`.
