# INTEGRATION — llmslim, OPTIONAL and OFF by default (CON-650)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:14:24Z |
| Status | active |

## Table of contents

- [Hard rules for any use of this](#hard-rules-for-any-use-of-this)
- [Installing for evaluation (never system-wide)](#installing-for-evaluation-never-system-wide)
- [Per-platform wiring (each opt-in, none default)](#per-platform-wiring-each-opt-in-none-default)
- [Rollback](#rollback)
- [What this repository will NOT do](#what-this-repository-will-not-do)

Status: **not enabled anywhere.** Nothing in this repository routes agent traffic
through llmslim, Tokan, or any other third-party proxy. This document exists so
that an operator who decides to try llmslim can do so deliberately, per
platform, with a rollback that is one command.

Read `README.md` first. The measured position is: llmslim pays on build/test
noise and **loses** on sessions dominated by source reads and CodeGraph/Lumen
retrieval (the two classes that dominate this repository), because the proxy
itself costs ~7,100 tokens per request in re-sent tool definitions.

---

## Hard rules for any use of this

1. **Never `--mcp`.** Enabling MCP compression destroys CodeGraph results:
   measured 7,181 → 2,564 tokens with the blast-radius section and 9 of 11 file
   paths gone.
2. **Never add `Read` to the tool list.** Source files must reach the agent
   byte-exact; measured loss is 96.7% of the file under a truncating compressor.
3. **Keep the block cache persistent.** A wiped/fresh `--db` re-inflates history
   (measured +21,276 tokens on one conversation) and breaks the provider prefix.
4. **Keep `compress_json` off.** The vendor's own benchmark found shortened JSON
   cost *more*, because agents spent extra turns fetching the cut fields.
5. **No silent routing.** Traffic only goes through a proxy the operator started
   in their own session; nothing in this repo's defaults or wrappers does it.

---

## Installing for evaluation (never system-wide)

```bash
python3 -m pip install --target /tmp/pxeval tiktoken 'llmslim[proxy]' tokan
export PYTHONPATH=/tmp/pxeval
```

`--target` keeps it out of the system and project environments. Remove by
deleting the directory; nothing else was touched.

---

## Per-platform wiring (each opt-in, none default)

| Platform | Mechanism | Notes |
| --- | --- | --- |
| **Claude Code** | `llmslim wrap claude -- --continue` | The only platform `wrap` supports (`AGENTS = {"claude": "ANTHROPIC_BASE_URL"}`). Sets `ANTHROPIC_BASE_URL` for that process only. **Costs the ~7,100 t/request tool-definition overhead.** |
| **Pi** | `ANTHROPIC_BASE_URL=http://127.0.0.1:<port> pi …` | Manual env wiring. `llmslim wrap` refuses any agent other than `claude`; start `python3 -m llmslim.proxy` on a fixed port and export the var in that shell only. |
| **OpenCode / Codex** | same idea, if the agent honours `ANTHROPIC_BASE_URL` / `OPENAI_BASE_URL` | **UNVERIFIED** — not tested here, and llmslim's rewrite module implements the Anthropic Messages wire only, so an OpenAI-wire agent is unlikely to be handled. Do not assume it works. |

Recommended command shape if and only if an operator enables it:

```bash
llmslim wrap claude \
  --db "$HOME/.llmslim/proxy.db" \
  --min-tokens 1500 --keep-ratio 0.35 \
  -- --continue
```

(`--db` is shown explicitly because the persistent store is what makes the
rewrite cache-safe. `--mcp`, `--tool`, `--compress-json` are deliberately absent.)

---

## Rollback

```bash
# stop using it: just don't wrap. Then clear the env var if you exported it:
unset ANTHROPIC_BASE_URL
# and remove the evaluation install:
rm -rf /tmp/pxeval
```

Because nothing is wired by default and no file outside `/tmp/pxeval` is
modified, rollback is the absence of the wrapper. There is no state in this
repository to undo.

---

## What this repository will NOT do

* It will not add `llmslim`, `tokan` or any proxy to the project dependencies.
* It will not set `ANTHROPIC_BASE_URL` / `OPENAI_BASE_URL` in any committed
  config, wrapper or hook.
* It will not enable a proxy in CI, in the commit wrapper, or in the pre-build
  sweep.

If adoption is ever wanted as a policy rather than a per-session experiment, the
evidence in `README.md` says the cost model must be re-derived first: our
dominant payload classes are the ones a compressor touches least, and the
per-request overhead is the vendor's own measurement on a smaller tool surface
than ours.
