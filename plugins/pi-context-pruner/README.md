# pi-context-pruner

Deterministic, non-destructive context pruning for Pi.

A long session re-sends its whole context on every request, and most of that growth is
old tool output the agent no longer needs. This extension hides that output, keeps the
agent's reasoning, the user's words, every **error**, and the most recent turns intact,
and replaces each hidden result with **one line that names the call** so the agent can
re-run it if it genuinely still needs the bytes.

## Why this is ours and not an npm package

The constitution's installer ([`scripts/agent_extensions/`](../../scripts/agent_extensions/))
wires extensions by **symlink from this repository** and never touches the network. An
npm package cannot be wired through that seam without adding a package-manager and
network path to an installer that deliberately has neither. The evaluated candidates and
why each was not adopted are recorded in
[`docs/extensions/EXTENSIONS_CATALOG.md`](../../docs/extensions/EXTENSIONS_CATALOG.md)
("Evaluated third-party Pi extensions").

## What it does not do

No LLM calls. No summarisation. No network. No file writes. **No mutation of the on-disk
transcript** — it narrows what is *sent* on one request, through Pi's documented
`context` hook, whose contract is "modify messages non-destructively".

## Configuration (environment is DATA, §11.4.35)

| Variable | Default | Meaning |
| --- | --- | --- |
| `PI_CONTEXT_PRUNER` | *(armed)* | `off` / `0` / `false` / `no` / `disabled` disables the extension |
| `PI_CONTEXT_PRUNER_THRESHOLD` | `150000` | token count at which pruning arms |
| `PI_CONTEXT_PRUNER_KEEP_TURNS` | `10` | most-recent user turns kept pristine |
| `PI_CONTEXT_PRUNER_MIN_CHARS` | `2000` | minimum result size worth hiding |
| `PI_CONTEXT_PRUNER_ARG_PREVIEW` | `120` | argument preview length inside the stub |

A knob that is not a clean non-negative integer falls back to its default rather than
being coerced, and an unmeasurable context usage means **do nothing** — never a guess.

## Safety properties (each one is an executed test)

- OFF until a **measured** context usage crosses the threshold; an unchanged message
  list also preserves the provider's cached prefix.

- A tool result with `isError` is **never** hidden.
- Nothing inside the most recent `KEEP_TURNS` user turns is touched.
- Nothing shorter than `MIN_CHARS` is touched.
- User, assistant and system messages are never modified.
- `pruneMessages` is pure and total: it does not mutate its input, and the same input
  always yields the same output (determinism N=3).

## Tests

```bash
node plugins/pi-context-pruner/prune.test.mjs                       # 14 assertions
bash tests/extensions/test_pi_context_pruner_mutation.sh            # 4 paired §1.1 mutants
```text

`prune.test.mjs` extracts the pruning logic from the **shipped** `.ts` between explicit
markers and drives it, so the tests exercise the shipped code rather than a
re-implementation. A control needle asserts the extraction actually found the region, so
a zero-case run can never read as a pass.

## Install

Wired by the one idempotent seam — nothing is installed by hand:

```bash
bash scripts/agent_extensions/install_agent_extensions.sh --dry-run --non-interactive
bash scripts/agent_extensions/install_agent_extensions.sh --non-interactive
```text

`scripts/setup.sh` (step 2d) and `scripts/update.sh` (step 8) run that seam for you.

**Activation:** a Pi extension is discovered at session start, so a newly wired link is
active in the **next** Pi session — not the one that ran the installer.

Classification: universal (§11.4.17). Cross-references: §11.4.141, §11.4.228, §11.4.177,
§11.4.6, §11.4.201, §11.4.50, §1.1.
