# Guard-hook registration — how the PreToolUse guards actually get wired into a project

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T17:35:00Z |
| Status | active |
| Status summary | How `scripts/setup.sh` and every constitution pull register the PreToolUse guards (§11.4.287) into the agents detected in a consuming project, what is verified before anything is reported as protected, which platforms are honestly unsupported, and how to check it yourself. |
| Authority | Constitution §11.4.287, §11.4.228(D), §11.4.280, §11.4.200, §11.4.201. The canonical text in `Constitution.md` wins over this guide. |
| Scope | Universal (§11.4.17). Paths are examples; a consumer supplies its own protected children and allowed roots. |
| Issues | none |
| Issues summary | — |
| Fixed | — |
| Fixed summary | — |
| Continuation | — |

Related: [destructive-path safeguard](destructive_path_safeguard.md) (what the guard blocks) · [agent-extension installer](agent_extensions_installer.md) (the other wiring axes) · [script companion](../scripts/agent_ext_hooks_config.md) (the merge tool) · [FAQ](../faq/guard_hook_registration_faq.md) · [extensions catalogue](../extensions/EXTENSIONS_CATALOG.md)

## Table of contents

1. [The defect this closes](#1-the-defect-this-closes)
2. [What registers the guards](#2-what-registers-the-guards)
3. [What "registered" is allowed to mean](#3-what-registered-is-allowed-to-mean)
4. [Per-platform support, stated honestly](#4-per-platform-support-stated-honestly)
5. [Which guards are registered](#5-which-guards-are-registered)
6. [Checking it yourself](#6-checking-it-yourself)
7. [Changing or turning it off](#7-changing-or-turning-it-off)

## 1. The defect this closes

This repository shipped six PreToolUse guards and registered **none** of them.
§11.4.287 named the failure in its own text — *"The hook is shipped, not
registered: it protects nothing until the operator registers it"* — and the
consequence was measured on a real consumer: `/mnt/DATA1TB/projects/llm_catalog`
had **no `.claude/settings.json` at all**, so the guard whose forensic anchor is
a real `rm -rf "$HOME"` that destroyed a home directory was inert there.

A guard that is never invoked is the worst of both worlds: the project believes
it is protected, and nothing checks. Registration is therefore a *seam*, not a
paragraph — it is performed by the installer, and the installer proves it.

## 2. What registers the guards

Nothing new to remember: the existing wiring seam does it.

| Trigger | What runs | Effect |
| --- | --- | --- |
| `scripts/setup.sh` (project scope) | `scripts/agent_extensions/install_agent_extensions.sh` | registers the guards for every detected agent |
| `scripts/post_update_hook.sh` STEP 4g (every constitution pull) | same installer (`AGENT_EXTENSIONS=apply` default) | re-asserts the registration; a second run is a byte-identical no-op |
| by hand | `bash <constitution>/scripts/agent_extensions/install_agent_extensions.sh --project-root . --non-interactive` | same |

Project scope writes `<project>/.claude/settings.json` (committable, shared with
the team). `--scope user` writes `~/.claude/settings.json` for one operator. The
constitution never writes into a home directory unless user scope is asked for.

## 3. What "registered" is allowed to mean

Writing a block is a **claim**; the installer only reports `installed` after it
has observed the claim:

1. the merge helper writes the entry (idempotently, preserving every other hook);
2. the installer **runs the registered command exactly as written**, with
   `CLAUDE_PROJECT_DIR` set, the project as cwd, and a real PreToolUse payload on
   stdin, carrying a probe the guard must refuse;
3. it requires exit **2**, and it requires the guard's own reason on stderr — a
   bare exit 2 is not accepted (a `python3: can't open file` also exits 2);
4. it then requires a **benign** command to exit **0**, the §11.4.201(1)
   false-positive guard: a "guard" that blocks everything would refuse real work
   and must not be reported as protection.

Anything that fails one of those steps is reported `failed` with the reason, and
nothing is claimed. A guard whose refusal the installer cannot observe is not
registered at all (`guard_hooks.tsv` rows without a probe).

**Honest boundary on the evidence level (§11.4.6/§11.4.289).** The suite drives
the registered command through the platform's documented PreToolUse contract:
the exact command line parsed out of the written settings file, `CLAUDE_PROJECT_DIR`
set, the project as cwd, the hook JSON on stdin, the refusal read from exit status
AND stderr. What has NOT been exercised here is dispatch by the live `claude`
binary: the attempt on the build host failed at authentication
(`Failed to authenticate: this login reached its time limit`), so it is an
**owed operator-attended verification**, tracked, and no live-dispatch claim is
made. If the platform ever stops honouring project-scope hooks, the symptom is
exactly this gap, so the live run is worth doing on a host with a working login.

## 4. Per-platform support, stated honestly

`scripts/agent_extensions/hooks.tsv` is the data table; the installer reads it and
never guesses a format.

| Platform | Mechanism | Verdict | Why |
| --- | --- | --- | --- |
| Claude Code | JSON settings, `hooks.PreToolUse` | **SUPPORTED** | Verified here: `scripts/label-sync/install_label_sync.sh` ships the same file shape, and our suites drive the registered command end to end. |
| Pi | TypeScript extension (`pi.on("tool_call")`) | UNSUPPORTED | A settings file cannot register a hook; `docs/settings.md` has no hooks key. Needs an extension module (tracked work). |
| OpenCode / Kilo | JavaScript plugin (`tool.execute.before`) | UNSUPPORTED | A plugin *module* in `opencode.json`'s `plugin` array — not a hook entry. |
| Gemini / Qwen | JSON settings (`BeforeTool`) | **UNVERIFIED** | Documented by the vendor, marked `UNCONFIRMED` in this repository, never exercised end to end. Not wired: writing a plausible block we cannot prove fires would report protection that does not exist. One verified probe away — tracked work. |
| Codex / Crush / Aider / Cursor | none | UNSUPPORTED | No pre-tool-call interception point. |

Every one of these verdicts is printed verbatim by the installer, so the gap is
visible instead of silent (§11.4.280).

## 5. Which guards are registered

`scripts/agent_extensions/guard_hooks.tsv` declares each guard, its matcher and
the probe it must refuse. By default (`--guards default`):

| Guard | Matcher | Probe it must refuse |
| --- | --- | --- |
| `guard-destructive-paths.py` | `Bash\|Write\|Edit\|MultiEdit` | `rm -rf "$HOME"` (the §11.4.287 incident, as a string — the guard only scans text) |
| `guard-forbidden-commands.sh` | `Bash` | `git push --force origin main` |

`--guards all` also offers the four guards whose correctness depends on a
consumer registry (work-track binding, branch consistency, evidence-store write,
label). They carry **no probe** in the table, so they are refused with that
reason: a guard we cannot prove fires is config that looks like protection and
provides none. Adding a probe row makes one registerable.

## 6. Checking it yourself

```bash
# 1. is the entry there?
python3 -c 'import json;print(json.dumps(json.load(open(".claude/settings.json"))["hooks"]["PreToolUse"],indent=2))'

# 2. does it actually fire? (exit 2 + a reason = blocked; exit 0 = not wired)
printf '%s' '{"tool_name":"Bash","tool_input":{"command":"rm -rf \"$HOME\""},"cwd":"'"$PWD"'"}' \
  | CLAUDE_PROJECT_DIR="$PWD" bash -c "$(python3 - <<'PY'
import json
for e in json.load(open(".claude/settings.json"))["hooks"]["PreToolUse"]:
    for h in e["hooks"]:
        if "guard-destructive-paths.py" in h["command"]:
            print(h["command"]); raise SystemExit
PY
)"
echo "exit=$?   # expect 2"

# 3. is a benign command still allowed? (exit 0 — the false-positive guard)
printf '%s' '{"tool_name":"Bash","tool_input":{"command":"ls -la"},"cwd":"'"$PWD"'"}' | CLAUDE_PROJECT_DIR="$PWD" bash -c "$(…same extraction…)"
echo "exit=$?   # expect 0"
```

The suites do exactly this and assert the pair:
`tests/extensions/test_guard_hooks_registration.sh` (40 assertions) and its
paired mutation suite (7 mutants, all killed).

## 7. Changing or turning it off

| Want | Do |
| --- | --- |
| no guards at all | `install_agent_extensions.sh --no-hooks`, or `--only skills,mcp,instructions` |
| only some guards | `--guards destructive-paths,forbidden-commands` (or a single id) |
| also the registry-dependent guards | `--guards all` — still refused if a row has no probe |
| remove our entries | `agent_ext_hooks_config.py --file <settings> --marker <guard>.py --remove` (leaves every other hook intact) |
| no wiring on a pull | `AGENT_EXTENSIONS=off` |

A guard is never weakened to make registration easier: the registration adapts to
the guard, not the other way round.
