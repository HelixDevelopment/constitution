// pi-msub — Pi extension: named credential slots captured AFTER login, plus a real pool gate.
//
// ── Purpose ──────────────────────────────────────────────────────────────────
// `pi-multi-account` exposes numbered account slots ONLY through Pi's interactive
// `/login` picker. On this host (Pi 1.8.0, multi-account 1.29.0) that picker never
// rendered a numbered slot across three attempts, so each `/login` OVERWROTE the
// previous credential: `auth.json` held one `anthropic` entry where five
// subscriptions were expected, and the identity hash moved instead of the slot
// count (measured; see `docs/multi_subscription/EXTENSION_OWNERSHIP.md`).
//
// pi-msub removes the picker from the decision path. It CAPTURES the credential
// that is already live into a durable named slot file, AFTER the fact. Capture-after
// cannot overwrite a subscription; select-before can. That is the whole design.
//
// `/msub verify` is the gate that makes the pool's integrity a machine verdict:
// N slots, N DISTINCT identity hashes, every slot an `oauth` entry.
//
// ── Usage (inside Pi) ────────────────────────────────────────────────────────
//   /msub capture <slot> [--provider <p>] [--force]   capture the LIVE credential
//   /msub slots                                       list slots + duplicate flags
//   /msub use <slot>                                  place a slot back into auth.json
//   /msub verify                                      the gate (exit semantics below)
//   /msub help
// The same surface is reachable head-lessly through `cli.ts` (see that file), which
// is what the paired mutation test drives.
//
// ── Inputs ───────────────────────────────────────────────────────────────────
//   ~/.pi/agent/auth.json              the LIVE credential store (read; written only by `use`)
//   ~/.pi/agent/msub-slots/<slot>.json one file per captured slot, mode 0600
//   ~/.pi/agent/provider-failover-state.json  OPTIONAL, read-only: a `plan` label for a
//                                     slot, looked up by credential hash. Absent is fine.
//   env PI_MSUB_DIR                    override the slot directory
//   env PI_MSUB_AUTH                   override the auth.json path
//   env PI_MSUB_PROVIDER               default provider for `capture` (else `anthropic`)
//   env PI_MSUB_FAILOVER_STATE         override the failover-state path (else "none")
//
// ── Outputs ──────────────────────────────────────────────────────────────────
//   One line per observation on stdout, then a `VERDICT:` line for the gate.
//   Exit codes: 0 PASS · 1 FAIL · 2 BLIND (unreadable / undeterminable) · 3 SKIP
//   (no slots) · 64 usage error. The gate's four codes are the §11.4.201 contract:
//   a state that cannot be determined is BLIND, never PASS.
//
// ── Never printed ────────────────────────────────────────────────────────────
//   No access token, refresh token or API key is ever printed, logged or written
//   anywhere but the slot file and auth.json itself (§11.4.10). The only value
//   derived from a credential is its identity hash: sha256(secret)[:12], the same
//   function `pi-multi-account` uses for `credentialHash` (index.ts:2373-2377),
//   so the two tools agree about which credential is which.
//
// ── Side-effects ─────────────────────────────────────────────────────────────
//   `capture` creates/updates one slot file (mkdir -p the directory at 0700, file at
//   0600, temp file + fsync + rename). `use` backs up auth.json to
//   auth.json.msub-backup-<epoch> (0600) and rewrites it atomically. `slots` and
//   `verify` are read-only. Nothing touches the network, git or a device.
//
// ── Dependencies ─────────────────────────────────────────────────────────────
//   Node (or Bun) builtins only: node:crypto, node:fs, node:os, node:path. No npm
//   dependency, which is why a single-file symlink install works.
//
// ── Cross-references ─────────────────────────────────────────────────────────
//   docs/scripts/msub.md (§11.4.18 guide), docs/scripts/msub_mutation_test.md (the
//   paired §1.1 proof), docs/multi_subscription/EXTENSION_OWNERSHIP.md (why this
//   exists and who owns it), §11.4.10 (no credential leakage), §11.4.201 (a gate
//   that cannot FAIL / cannot be BLIND is not a gate), §11.4.289 (the slots are the
//   real credential, captured from the real store), §11.4.228 (declaration + wiring).
//
// Classification: universal (§11.4.17) — every path and the default provider are
// consumer DATA (§11.4.35); the mechanism carries no project literal.

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent"
import { createHash } from "node:crypto"
import {
    chmodSync,
    closeSync,
    copyFileSync,
    existsSync,
    fsyncSync,
    mkdirSync,
    openSync,
    readFileSync,
    readdirSync,
    renameSync,
    statSync,
    unlinkSync,
    writeSync,
} from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"

export const MSUB_VERSION = "0.1.0"
export const SLOT_SCHEMA = "pi-msub/slot/1"

// The provider whose credential the overwrite defect was measured on. DATA, not
// mechanism: `--provider` and PI_MSUB_PROVIDER override it, and a consumer with a
// different subscription provider never edits this file (§11.4.35).
export const DEFAULT_PROVIDER = "anthropic"

// The §11.4.201 exit contract. 64 is the POSIX usage code so a malformed call can
// never be mistaken for a gate FAIL.
export const EXIT_PASS = 0
export const EXIT_FAIL = 1
export const EXIT_BLIND = 2
export const EXIT_SKIP = 3
export const EXIT_USAGE = 64

const IDENTITY_HEX = 12
const SLOT_NAME_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/

export type Result = { code: number; lines: string[] }
export type MsubEnv = {
    dir: string
    authPath: string
    provider: string
    failoverState: string | null
}
type Json = Record<string, unknown>
type SlotFile = {
    schema: string
    slot: string
    provider: string
    identity: string
    type: string
    expires: number | null
    captured_at: string
    email: string | null
    plan: string | null
    entry: Json
}
type ReadOutcome = { ok: true; value: unknown } | { ok: false; reason: string }

// ── env / paths ──────────────────────────────────────────────────────────────

function envStr(env: Record<string, string | undefined>, name: string): string | null {
    const raw = env[name]
    if (typeof raw !== "string") return null
    const trimmed = raw.trim()
    return trimmed ? trimmed : null
}

export function resolveEnv(env: Record<string, string | undefined> = process.env): MsubEnv {
    const agentHome = join(homedir(), ".pi", "agent")
    const authPath = envStr(env, "PI_MSUB_AUTH") ?? join(agentHome, "auth.json")
    const stateOverride = envStr(env, "PI_MSUB_FAILOVER_STATE")
    return {
        dir: envStr(env, "PI_MSUB_DIR") ?? join(agentHome, "msub-slots"),
        authPath,
        provider: envStr(env, "PI_MSUB_PROVIDER") ?? DEFAULT_PROVIDER,
        // "none" (or absent) means the optional plan label is simply not resolved.
        failoverState:
            stateOverride === "none" ? null : (stateOverride ?? join(agentHome, "provider-failover-state.json")),
    }
}

// ── credential helpers ───────────────────────────────────────────────────────

/** sha256(secret)[:12] — the identity hash `pi-multi-account` also computes. */
export function credentialIdentity(secret: string): string {
    return createHash("sha256").update(secret).digest("hex").slice(0, IDENTITY_HEX)
}

/** The secret a Pi auth entry carries: `access` (oauth) or `key` (api_key). */
export function secretOf(entry: unknown): string | null {
    if (!entry || typeof entry !== "object") return null
    const record = entry as Json
    const access = record["access"]
    if (typeof access === "string" && access.length > 0) return access
    const key = record["key"]
    if (typeof key === "string" && key.length > 0) return key
    return null
}

function entryType(entry: unknown, fallback = "unknown"): string {
    if (entry && typeof entry === "object") {
        const t = (entry as Json)["type"]
        if (typeof t === "string" && t) return t
    }
    return fallback
}

function optionalString(record: Json, names: string[]): string | null {
    for (const name of names) {
        const value = record[name]
        if (typeof value === "string" && value.trim()) return value.trim()
    }
    return null
}

function formatExpiry(expires: number | null | undefined): string {
    if (typeof expires !== "number" || !Number.isFinite(expires)) return "-"
    const iso = new Date(expires).toISOString()
    return expires <= Date.now() ? `${iso} (EXPIRED)` : iso
}

// ── json + files ─────────────────────────────────────────────────────────────

function readJson(path: string): ReadOutcome {
    let raw: string
    try {
        raw = readFileSync(path, "utf8")
    } catch (err) {
        return { ok: false, reason: `cannot read ${path}: ${(err as Error).message}` }
    }
    try {
        return { ok: true, value: JSON.parse(raw) }
    } catch (err) {
        return { ok: false, reason: `${path} is not valid JSON: ${(err as Error).message}` }
    }
}

function asRecord(value: unknown): Json | null {
    if (!value || typeof value !== "object" || Array.isArray(value)) return null
    return value as Json
}

/** temp file at `mode` + fsync + rename, so a reader never sees a half-written file. */
function atomicWrite(path: string, data: string, mode: number): void {
    const tmp = `${path}.tmp-${process.pid}-${Date.now()}`
    let fd = -1
    try {
        fd = openSync(tmp, "wx", mode)
        writeSync(fd, data)
        fsyncSync(fd)
        closeSync(fd)
        fd = -1
        chmodSync(tmp, mode)
        renameSync(tmp, path)
    } catch (err) {
        if (fd >= 0) {
            try {
                closeSync(fd)
            } catch {
                /* already closed */
            }
        }
        try {
            unlinkSync(tmp)
        } catch {
            /* nothing to clean */
        }
        throw err
    }
}

function slotPath(env: MsubEnv, slot: string): string {
    return join(env.dir, `${slot}.json`)
}

type DirListing = { ok: true; files: string[] } | { ok: false; reason: string }

function listSlotFiles(env: MsubEnv): DirListing {
    let names: string[]
    try {
        names = readdirSync(env.dir)
    } catch (err) {
        const code = (err as { code?: string }).code
        if (code === "ENOENT") return { ok: true, files: [] }
        return { ok: false, reason: `cannot read the slot directory ${env.dir}: ${(err as Error).message}` }
    }
    return {
        ok: true,
        files: names.filter((name) => name.endsWith(".json") && !name.startsWith(".")).sort(),
    }
}

type LoadedSlot = { file: string; record: SlotFile; identity: string; mode: number | null }

type LoadOutcome =
    | { ok: true; slots: LoadedSlot[] }
    | { ok: false; reason: string; code: number }

function loadSlots(env: MsubEnv): LoadOutcome {
    const listing = listSlotFiles(env)
    if (!listing.ok) return { ok: false, reason: listing.reason, code: EXIT_BLIND }

    const slots: LoadedSlot[] = []
    for (const file of listing.files) {
        const path = join(env.dir, file)
        const parsed = readJson(path)
        if (!parsed.ok) return { ok: false, reason: `unreadable slot ${file}: ${parsed.reason}`, code: EXIT_BLIND }
        const record = asRecord(parsed.value)
        if (!record) return { ok: false, reason: `unreadable slot ${file}: not a JSON object`, code: EXIT_BLIND }
        const entry = record["entry"]
        const secret = secretOf(entry)
        if (secret === null) {
            return {
                ok: false,
                reason: `unreadable slot ${file}: it carries no access/key, so its identity cannot be computed`,
                code: EXIT_BLIND,
            }
        }
        let mode: number | null = null
        try {
            mode = statSync(path).mode & 0o777
        } catch {
            mode = null
        }
        const storedIdentity = record["identity"]
        slots.push({
            file,
            mode,
            identity: credentialIdentity(secret),
            record: {
                schema: typeof record["schema"] === "string" ? record["schema"] : SLOT_SCHEMA,
                slot: typeof record["slot"] === "string" ? record["slot"] : file.replace(/\.json$/, ""),
                provider: typeof record["provider"] === "string" ? record["provider"] : "unknown",
                // The STORED value is kept verbatim so a mismatch against the
                // recomputed identity is detectable rather than silently repaired.
                identity: typeof storedIdentity === "string" ? storedIdentity : "",
                type: entryType(entry),
                expires: typeof record["expires"] === "number" ? record["expires"] : null,
                captured_at: typeof record["captured_at"] === "string" ? record["captured_at"] : "unknown",
                email: optionalString(record, ["email"]),
                plan: optionalString(record, ["plan"]),
                entry: asRecord(entry) ?? {},
            },
        })
    }
    return { ok: true, slots }
}

/** Optional, read-only: `pi-multi-account`'s cached plan label for a credential hash. */
function planFor(env: MsubEnv, provider: string, identity: string): string | null {
    if (!env.failoverState) return null
    const parsed = readJson(env.failoverState)
    if (!parsed.ok) return null
    const root = asRecord(parsed.value)
    const usage = root ? asRecord(root["usageByProvider"]) : null
    const record = usage ? asRecord(usage[provider]) : null
    if (!record) return null
    if (record["credentialHash"] !== identity) return null
    const plan = record["plan"]
    return typeof plan === "string" && plan.trim() ? plan.trim() : null
}

// ── argument parsing ─────────────────────────────────────────────────────────

type ParsedArgs =
    | { ok: true; positional: string[]; bools: Set<string>; values: Map<string, string> }
    | { ok: false; error: string }

export function parseArgs(argv: string[], valueFlags: string[], boolFlags: string[]): ParsedArgs {
    const positional: string[] = []
    const bools = new Set<string>()
    const values = new Map<string, string>()
    for (let i = 0; i < argv.length; i += 1) {
        const arg = argv[i]
        if (!arg.startsWith("--")) {
            positional.push(arg)
            continue
        }
        const eq = arg.indexOf("=")
        const name = (eq >= 0 ? arg.slice(0, eq) : arg).replace(/^--/, "")
        if (valueFlags.includes(name)) {
            let value: string | undefined
            if (eq >= 0) value = arg.slice(eq + 1)
            else value = argv[++i]
            if (value === undefined) return { ok: false, error: `--${name} needs a value` }
            values.set(name, value)
            continue
        }
        if (boolFlags.includes(name)) {
            bools.add(name)
            continue
        }
        return { ok: false, error: `unknown option --${name}` }
    }
    return { ok: true, positional, bools, values }
}

function usageLines(): string[] {
    return [
        "usage: /msub <command>",
        "  capture <slot> [--provider <p>] [--force]  move the LIVE credential into slot <slot>",
        "  slots                                      list slots, identities and duplicate flags",
        "  use <slot>                                 place a slot back into auth.json",
        "  verify                                     the gate: N slots, N distinct ids, all oauth",
        "  help | version",
        "exit codes: 0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no slots) · 64 usage",
    ]
}

// ── commands ─────────────────────────────────────────────────────────────────

export function commandCapture(argv: string[], env: MsubEnv): Result {
    const parsed = parseArgs(argv, ["provider"], ["force"])
    if (!parsed.ok) return { code: EXIT_USAGE, lines: [`msub capture: ${parsed.error}`, ...usageLines()] }
    if (parsed.positional.length !== 1) {
        return { code: EXIT_USAGE, lines: ["msub capture: exactly one slot name is required", ...usageLines()] }
    }
    const slot = parsed.positional[0]
    if (!SLOT_NAME_RE.test(slot)) {
        return {
            code: EXIT_USAGE,
            lines: [
                `msub capture: '${slot}' is not a valid slot name (${SLOT_NAME_RE.source}) — ` +
                    "a slot name becomes a file name, so path separators and leading dots are refused",
            ],
        }
    }
    const provider = parsed.values.get("provider") ?? env.provider
    const force = parsed.bools.has("force")

    const authParsed = readJson(env.authPath)
    if (!authParsed.ok) {
        return {
            code: EXIT_BLIND,
            lines: [`BLIND ${authParsed.reason}`, "nothing was captured; log in first so a live credential exists"],
        }
    }
    const auth = asRecord(authParsed.value)
    if (!auth) return { code: EXIT_BLIND, lines: [`BLIND ${env.authPath} is not a JSON object`] }

    const live = auth[provider]
    if (live === undefined || live === null) {
        const present = Object.keys(auth).sort().join(", ") || "(none)"
        return {
            code: EXIT_FAIL,
            lines: [
                `FAIL no live credential for provider='${provider}' in ${env.authPath}`,
                `providers present: ${present}`,
                "log in to the provider first, then capture; --provider selects a different one",
            ],
        }
    }
    const secret = secretOf(live)
    if (secret === null) {
        return { code: EXIT_FAIL, lines: [`FAIL the '${provider}' entry carries no access/key, so it cannot be captured`] }
    }
    const entry = asRecord(live) ?? {}
    const identity = credentialIdentity(secret)
    const path = slotPath(env, slot)
    const replacing = existsSync(path)

    const lines: string[] = []
    if (replacing && !force) {
        const existing = readJson(path)
        const old = existing.ok ? asRecord(existing.value) : null
        const oldId = old && typeof old["identity"] === "string" ? old["identity"] : "unknown"
        const oldAt = old && typeof old["captured_at"] === "string" ? old["captured_at"] : "unknown"
        const oldType = old ? entryType(old["entry"]) : "unknown"
        return {
            code: EXIT_FAIL,
            lines: [
                `REFUSED slot '${slot}' already exists — nothing was written`,
                `it holds identity=${oldId} type=${oldType} captured=${oldAt}`,
                `replacing it would discard that credential reference; pass --force to replace it deliberately`,
            ],
        }
    }
    if (replacing) {
        const existing = readJson(path)
        const old = existing.ok ? asRecord(existing.value) : null
        const oldId = old && typeof old["identity"] === "string" ? old["identity"] : "unknown"
        const oldAt = old && typeof old["captured_at"] === "string" ? old["captured_at"] : "unknown"
        lines.push(`REPLACING slot '${slot}' (previous identity=${oldId} captured=${oldAt})`)
    }

    const record: SlotFile = {
        schema: SLOT_SCHEMA,
        slot,
        provider,
        identity,
        type: entryType(entry),
        expires: typeof entry["expires"] === "number" ? (entry["expires"] as number) : null,
        captured_at: new Date().toISOString(),
        email: optionalString(entry, ["email", "account", "accountId"]),
        plan: optionalString(entry, ["plan", "subscription"]),
        entry,
    }
    try {
        mkdirSync(env.dir, { recursive: true, mode: 0o700 })
        atomicWrite(path, `${JSON.stringify(record, null, 2)}\n`, 0o600)
    } catch (err) {
        return { code: EXIT_FAIL, lines: [...lines, `FAIL cannot write ${path}: ${(err as Error).message}`] }
    }

    lines.push(
        `CAPTURED slot=${slot} provider=${provider} type=${record.type} identity=${identity} ` +
            `expires=${formatExpiry(record.expires)} file=${path}`,
        "the credential now survives a later /login overwriting the live entry",
    )
    return { code: EXIT_PASS, lines }
}

export function commandSlots(env: MsubEnv): Result {
    const loaded = loadSlots(env)
    if (!loaded.ok) return { code: loaded.code, lines: [`BLIND ${loaded.reason}`] }
    if (loaded.slots.length === 0) {
        return { code: EXIT_PASS, lines: [`no slots in ${env.dir}`, "capture one after logging in: /msub capture <slot>"] }
    }

    const counts = new Map<string, string[]>()
    for (const slot of loaded.slots) {
        const list = counts.get(slot.identity) ?? []
        list.push(slot.record.slot)
        counts.set(slot.identity, list)
    }

    const lines: string[] = []
    for (const slot of loaded.slots) {
        const plan = planFor(env, slot.record.provider, slot.identity) ?? slot.record.plan ?? "-"
        const perm = slot.mode === null ? "mode=?" : slot.mode === 0o600 ? "mode=600" : `mode=${slot.mode.toString(8)}`
        lines.push(
            `SLOT ${slot.record.slot} provider=${slot.record.provider} type=${slot.record.type} ` +
                `identity=${slot.identity} expires=${formatExpiry(slot.record.expires)} ` +
                `email=${slot.record.email ?? "-"} plan=${plan} captured=${slot.record.captured_at} ${perm}`,
        )
        if (slot.record.identity !== slot.identity) {
            lines.push(
                `  STALE stored identity=${slot.record.identity || "(absent)"} but the credential hashes to ` +
                    `${slot.identity} — the slot file was edited; 'verify' FAILs on this`,
            )
        }
        if (slot.mode !== null && slot.mode !== 0o600) {
            lines.push(`  WARN slot file mode is ${slot.mode.toString(8)}, not 600 — the credential is readable by others (§11.4.10)`)
        }
        const shared = counts.get(slot.identity) ?? []
        if (shared.length > 1) lines.push(`  DUPLICATE identity ${slot.identity} is shared by slots: ${shared.join(", ")}`)
    }
    lines.push(`SLOTS n=${loaded.slots.length} distinct=${counts.size} dir=${env.dir}`)
    return { code: EXIT_PASS, lines }
}

export function commandUse(argv: string[], env: MsubEnv): Result {
    const parsed = parseArgs(argv, [], [])
    if (!parsed.ok) return { code: EXIT_USAGE, lines: [`msub use: ${parsed.error}`, ...usageLines()] }
    if (parsed.positional.length !== 1) {
        return { code: EXIT_USAGE, lines: ["msub use: exactly one slot name is required", ...usageLines()] }
    }
    const slot = parsed.positional[0]
    if (!SLOT_NAME_RE.test(slot)) return { code: EXIT_USAGE, lines: [`msub use: '${slot}' is not a valid slot name`] }

    const path = slotPath(env, slot)
    if (!existsSync(path)) {
        return { code: EXIT_FAIL, lines: [`FAIL no such slot '${slot}' (looked for ${path})`] }
    }
    const parsedSlot = readJson(path)
    if (!parsedSlot.ok) return { code: EXIT_BLIND, lines: [`BLIND unreadable slot '${slot}': ${parsedSlot.reason}`] }
    const record = asRecord(parsedSlot.value)
    const entry = record ? asRecord(record["entry"]) : null
    if (!record || !entry) return { code: EXIT_BLIND, lines: [`BLIND slot '${slot}' carries no entry object`] }
    const secret = secretOf(entry)
    if (secret === null) return { code: EXIT_BLIND, lines: [`BLIND slot '${slot}' carries no access/key`] }
    const identity = credentialIdentity(secret)
    const provider = typeof record["provider"] === "string" && record["provider"] ? record["provider"] : env.provider

    let auth: Json = {}
    let backup: string | null = null
    if (existsSync(env.authPath)) {
        const parsedAuth = readJson(env.authPath)
        if (!parsedAuth.ok) return { code: EXIT_BLIND, lines: [`BLIND ${parsedAuth.reason}`] }
        const existing = asRecord(parsedAuth.value)
        if (!existing) return { code: EXIT_BLIND, lines: [`BLIND ${env.authPath} is not a JSON object`] }
        auth = existing
        backup = `${env.authPath}.msub-backup-${Math.floor(Date.now() / 1000)}`
        try {
            copyFileSync(env.authPath, backup)
            chmodSync(backup, 0o600)
        } catch (err) {
            return { code: EXIT_FAIL, lines: [`FAIL cannot back up ${env.authPath}: ${(err as Error).message}`] }
        }
    }

    const replaced = auth[provider]
    const replacedIdentity = secretOf(replaced)
    auth[provider] = entry
    try {
        atomicWrite(env.authPath, `${JSON.stringify(auth, null, 2)}\n`, 0o600)
    } catch (err) {
        return { code: EXIT_FAIL, lines: [`FAIL cannot write ${env.authPath}: ${(err as Error).message}`] }
    }

    const lines = [
        `PLACED slot=${slot} provider=${provider} identity=${identity} auth=${env.authPath}`,
        replacedIdentity === null
            ? "the live entry for this provider was absent and is now present"
            : `it replaced live identity=${credentialIdentity(replacedIdentity)}` +
              (credentialIdentity(replacedIdentity) === identity ? " (the same credential)" : ""),
    ]
    if (backup) lines.push(`backup=${backup}`)
    lines.push(
        "NOTE a running Pi keeps its own in-memory copy of the credentials, so the placed entry is read",
        "     by the NEXT Pi process: restart Pi (or run /login) before relying on it.",
    )
    return { code: EXIT_PASS, lines }
}

export function commandVerify(env: MsubEnv): Result {
    const loaded = loadSlots(env)
    if (!loaded.ok) return { code: EXIT_BLIND, lines: [`BLIND ${loaded.reason}`, "VERDICT: BLIND the pool cannot be read"] }
    if (loaded.slots.length === 0) {
        return {
            code: EXIT_SKIP,
            lines: [
                `VERDICT: SKIP no slots in ${env.dir} — a pool of zero credentials proves nothing`,
                "capture each subscription after logging in: /msub capture <slot>",
            ],
        }
    }

    const lines: string[] = []
    const failures: string[] = []
    const warnings: string[] = []
    const counts = new Map<string, string[]>()

    for (const slot of loaded.slots) {
        const name = slot.record.slot
        lines.push(
            `slot=${name} provider=${slot.record.provider} type=${slot.record.type} identity=${slot.identity} ` +
                `expires=${formatExpiry(slot.record.expires)}`,
        )
        if (slot.record.type !== "oauth") {
            failures.push(`slot '${name}' is type=${slot.record.type}, not oauth — it is not a subscription credential`)
        }
        if (slot.record.identity !== slot.identity) {
            failures.push(
                `slot '${name}' stores identity=${slot.record.identity || "(absent)"} but its credential hashes to ` +
                    `${slot.identity} — the slot file was edited or corrupted, so its recorded identity cannot be trusted`,
            )
        }
        if (slot.mode !== null && slot.mode !== 0o600) {
            warnings.push(`slot '${name}' file mode is ${slot.mode.toString(8)}, not 600 (§11.4.10)`)
        }
        const list = counts.get(slot.identity) ?? []
        list.push(name)
        counts.set(slot.identity, list)
    }

    for (const [identity, slots] of counts) {
        if (slots.length > 1) {
            failures.push(`duplicate identity ${identity} is shared by slots: ${slots.join(", ")} — they are ONE credential, not ${slots.length}`)
        }
    }

    // Informational only (§11.4.6): the most likely next loss is forgetting to capture
    // a fresh login, so say so — but this is not one of the three gate conditions.
    const liveAuth = readJson(env.authPath)
    if (liveAuth.ok) {
        const auth = asRecord(liveAuth.value)
        const liveSecret = auth ? secretOf(auth[env.provider]) : null
        if (liveSecret === null) {
            lines.push(`live ${env.provider}: no credential present`)
        } else {
            const liveIdentity = credentialIdentity(liveSecret)
            const owner = counts.get(liveIdentity)
            lines.push(
                owner
                    ? `live ${env.provider} identity=${liveIdentity} matches slot '${owner[0]}'`
                    : `live ${env.provider} identity=${liveIdentity} is NOT captured in any slot — capture it now, ` +
                          "because the next /login would overwrite it",
            )
        }
    }

    for (const warning of warnings) lines.push(`WARN ${warning}`)
    for (const failure of failures) lines.push(`FAIL ${failure}`)

    const total = loaded.slots.length
    const summary = `n=${total} distinct=${counts.size} oauth=${loaded.slots.filter((s) => s.record.type === "oauth").length}`
    if (failures.length > 0) {
        lines.push(`VERDICT: FAIL ${summary} failures=${failures.length}`)
        return { code: EXIT_FAIL, lines }
    }
    lines.push(`VERDICT: PASS ${summary} failures=0 warnings=${warnings.length}`)
    return { code: EXIT_PASS, lines }
}

/** The whole command surface, shared by the Pi command handler and `cli.ts`. */
export function runMsub(argv: string[], env: MsubEnv = resolveEnv()): Result {
    const command = argv[0]
    const rest = argv.slice(1)
    switch (command) {
        case "capture":
            return commandCapture(rest, env)
        case "slots":
        case "list":
            return commandSlots(env)
        case "use":
            return commandUse(rest, env)
        case "verify":
            return commandVerify(env)
        case "version":
        case "--version":
            return { code: EXIT_PASS, lines: [`pi-msub ${MSUB_VERSION}`] }
        case undefined:
        case "help":
        case "--help":
        case "-h":
            return { code: EXIT_PASS, lines: usageLines() }
        default:
            return { code: EXIT_USAGE, lines: [`msub: unknown command '${command}'`, ...usageLines()] }
    }
}

// ── Pi extension wiring ──────────────────────────────────────────────────────

/** Split the raw command-argument string Pi hands the handler. */
export function splitCommandArgs(raw: string | undefined): string[] {
    if (!raw) return []
    return raw
        .trim()
        .split(/\s+/)
        .filter((part) => part.length > 0)
}

const STATUS_KEY = "msub"

export default function piMsub(pi: ExtensionAPI): void {
    pi.registerCommand("msub", {
        description:
            "Multi-subscription slots + pool gate: capture the LIVE credential into a named slot AFTER login, list slots, place one back, and verify N slots / N distinct ids / all oauth",
        handler: async (args, ctx) => {
            const result = runMsub(splitCommandArgs(args))
            const text = result.lines.join("\n")
            const level = result.code === EXIT_PASS ? "info" : result.code === EXIT_SKIP ? "warning" : "error"
            try {
                ctx.ui.notify(text, level)
            } catch {
                /* a UI-less mode must still not break the agent's work (§11.4.201) */
            }
            // The gate verdict is what an operator looks for, so it also lives in the
            // footer where it is visible without scrolling (§11.4.229).
            try {
                const verdict = result.lines.find((line) => line.startsWith("VERDICT: "))
                if (verdict) ctx.ui.setStatus(STATUS_KEY, verdict.replace(/^VERDICT: /, "msub: "))
                else if (result.code !== EXIT_PASS) ctx.ui.setStatus(STATUS_KEY, `msub: exit ${result.code}`)
            } catch {
                /* footer is best-effort */
            }
        },
    })
}
