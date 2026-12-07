#!/usr/bin/env node
// cli.ts — the head-less entry point for the same surface the `/msub` command exposes.
//
// ── Purpose ──────────────────────────────────────────────────────────────────
// Pi loads a command handler only inside a running session, which makes the gate
// hard to prove. This file is the SAME `runMsub()` the Pi handler calls, driven by
// argv and reporting the §11.4.201 exit contract, so `msub_mutation_test.sh` and an
// operator over SSH exercise the identical code path the command uses. No logic
// lives here (§11.4.274: one implementation, two entry points).
//
// ── Usage ────────────────────────────────────────────────────────────────────
//   node scripts/agent_extensions/pi-msub/cli.ts capture <slot> [--provider <p>] [--force]
//   node scripts/agent_extensions/pi-msub/cli.ts slots
//   node scripts/agent_extensions/pi-msub/cli.ts use <slot>
//   node scripts/agent_extensions/pi-msub/cli.ts verify
//   node scripts/agent_extensions/pi-msub/cli.ts help
//
// ── Inputs ───────────────────────────────────────────────────────────────────
//   argv[2..]  the subcommand and its arguments (the same strings `/msub` receives)
//   env        PI_MSUB_DIR / PI_MSUB_AUTH / PI_MSUB_PROVIDER / PI_MSUB_FAILOVER_STATE,
//              resolved by `resolveEnv()` in `index.ts` — nothing is read here.
//
// ── Outputs ──────────────────────────────────────────────────────────────────
//   One line per observation on stdout, exactly what the printed lines already say.
//   Exit: 0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no slots) · 64 usage.
//
// ── Side-effects ─────────────────────────────────────────────────────────────
//   Whatever the command does (see `index.ts`): `capture`/`use` write, `slots`/
//   `verify` are read-only. This wrapper itself writes nothing.
//
// ── Dependencies ─────────────────────────────────────────────────────────────
//   Node 22+ (native TypeScript type stripping; measured on Node 26.8.1) or Bun.
//   No npm dependency.
//
// ── Cross-references ─────────────────────────────────────────────────────────
//   index.ts (the implementation), docs/scripts/msub.md (the guide),
//   msub_mutation_test.sh (the paired §1.1 proof that drives this file),
//   §11.4.201 (exit-code contract), §11.4.229 (the footer/notice parity).
//
// Classification: universal (§11.4.17).

// This package carries no `@types/node` — it is executed by Node's TypeScript type
// STRIPPING, not compiled by tsc (see index.ts "Dependencies"). Declaring the three
// Node globals this entry point touches is what makes an editor/lens type-check of this
// file quiet, without adding an npm dependency its single-file install cannot carry.
declare const process: {
    argv: string[]
    // Node's Writable.write() returns backpressure (false when the buffer is full).
    stdout: { write(chunk: string): boolean }
    exitCode: number
}

import { resolveEnv, runMsub } from "./index.ts"

const result = runMsub(process.argv.slice(2), resolveEnv())
for (const line of result.lines) process.stdout.write(`${line}\n`)
// exitCode rather than exit(): a pending write on a pipe must flush first, or a
// piped caller reads a truncated line and a truncation looks like a missing verdict.
process.exitCode = result.code
