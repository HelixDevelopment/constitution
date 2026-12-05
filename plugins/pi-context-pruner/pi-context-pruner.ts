// pi-context-pruner — deterministic, non-destructive context pruning for Pi.
//
// WHY THIS EXISTS
//   The Helix Constitution corpus is large (Constitution.md alone is ~2.28 MB /
//   ~2_971 anchor-bearing lines), so a long working session re-sends a huge
//   context on every request. Most of that growth is OLD TOOL OUTPUT the agent
//   no longer needs: file dumps, greps, test transcripts. Re-sending it costs
//   tokens and wall-clock on every single turn.
//
//   This extension hides that old output, keeping the agent's own reasoning, the
//   user's words, every ERROR, and the most recent turns completely intact. Each
//   hidden result is replaced by ONE line that names the call, so the agent can
//   re-run it if it genuinely still needs the bytes.
//
// WHY OUR OWN EXTENSION AND NOT AN npm PACKAGE (§11.4.177, §11.4.228)
//   The constitution's installer (scripts/agent_extensions/) wires extensions by
//   SYMLINK from this repository's canonical source and never touches the
//   network. A third-party npm package cannot be wired that way without adding a
//   package-manager/network path to the installer — a side-effect contract it
//   does not have. So the capability is implemented here: version-controlled,
//   symlink-managed, tested, and auditable. Evaluated candidates and why each was
//   not adopted: docs/extensions/EXTENSIONS_CATALOG.md.
//
// WHAT IT DELIBERATELY DOES NOT DO
//   No LLM calls. No summarisation. No network. No file writes. No mutation of
//   the on-disk transcript. It does not compact and it does not rewrite history:
//   it only narrows what is SENT on one request, via Pi's documented `context`
//   hook, whose contract is explicitly "modify messages non-destructively".
//
// SAFETY PROPERTIES (each one is a test in prune.test.mjs)
//   * OFF unless a measured context usage crosses the threshold — below it the
//     message list is returned UNCHANGED (an unchanged list also preserves the
//     provider-side cached prefix, per docs/extensions.md).
//   * Never prunes a tool result whose isError is true.
//   * Never prunes anything inside the most recent KEEP_TURNS user turns.
//   * Never prunes a result shorter than MIN_CHARS (not worth the loss).
//   * Never touches user, assistant or system messages.
//   * Unmeasurable usage means DO NOTHING, never a guess (§11.4.6).
//   * Pure and total: the pruning function is deterministic and has no I/O, so
//     the same input always yields the same output (N=3 identical).
//
// The pruning logic lives between explicit markers and is written as plain
// JavaScript (no type syntax) so prune.test.mjs can extract this exact region
// from the shipped file and drive it. The test therefore exercises the SHIPPED
// code, never a re-implementation, so the two cannot silently drift.
//
// Cross-references: §11.4.141 (token efficiency), §11.4.228 (extension
// lifecycle), §11.4.177, §11.4.6, §11.4.201, §11.4.107(10), §1.1.
// Classification: universal (§11.4.17).

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent"

const PLUGIN_NAME = "pi-context-pruner"
const PLUGIN_VERSION = "1.0.0"

// >>> pi-context-pruner:prune BEGIN
// Plain JS on purpose: prune.test.mjs extracts this region verbatim and evaluates
// it, so TypeScript-only syntax here would break that harness.

// Configuration defaults. Consumer-overridable through the environment as DATA
// (§11.4.35); nothing is compiled in that a project cannot change.
var PRUNER_DEFAULTS = {
    // Only act once the context genuinely costs something. Deliberately high: a
    // false prune costs the agent information, so the conservative failure is to
    // do nothing.
    thresholdTokens: 150000,
    // Keep this many most-recent user turns (a turn starts at a user message)
    // completely intact, tool output included.
    keepTurns: 10,
    // A result below this size is not worth hiding; the stub would cost nearly
    // as much as the content.
    minChars: 2000,
    // Truncation applied to the argument preview inside the stub.
    argPreviewChars: 120,
}

// parsePrunerConfig env -> config. Total: every unreadable value falls back to
// its default rather than throwing, and an explicit kill switch wins over all of
// them. Returns { enabled, thresholdTokens, keepTurns, minChars, argPreviewChars }.
function parsePrunerConfig(env) {
    var e = env || {}
    var out = {
        enabled: true,
        thresholdTokens: PRUNER_DEFAULTS.thresholdTokens,
        keepTurns: PRUNER_DEFAULTS.keepTurns,
        minChars: PRUNER_DEFAULTS.minChars,
        argPreviewChars: PRUNER_DEFAULTS.argPreviewChars,
    }

    // Kill switch. Accepts the same vocabularies the rest of this repository
    // uses, so an operator who knows one seam knows them all.
    var sw = e.PI_CONTEXT_PRUNER
    if (typeof sw === "string") {
        var s = sw.trim().toLowerCase()
        if (s === "off" || s === "0" || s === "false" || s === "no" || s === "disable" || s === "disabled") {
            out.enabled = false
        }
    }

    // Integer knobs. Accept only a clean non-negative decimal: "10abc", "1e3",
    // "-1" and "" are all rejected in favour of the default rather than being
    // coerced into a surprising value.
    function intOr(name, fallback, min) {
        var raw = e[name]
        if (typeof raw !== "string") return fallback
        var t = raw.trim()
        if (!/^[0-9]+$/.test(t)) return fallback
        var n = Number(t)
        if (!isFinite(n) || n < min) return fallback
        return n
    }

    out.thresholdTokens = intOr("PI_CONTEXT_PRUNER_THRESHOLD", PRUNER_DEFAULTS.thresholdTokens, 0)
    out.keepTurns = intOr("PI_CONTEXT_PRUNER_KEEP_TURNS", PRUNER_DEFAULTS.keepTurns, 0)
    out.minChars = intOr("PI_CONTEXT_PRUNER_MIN_CHARS", PRUNER_DEFAULTS.minChars, 0)
    out.argPreviewChars = intOr("PI_CONTEXT_PRUNER_ARG_PREVIEW", PRUNER_DEFAULTS.argPreviewChars, 0)

    return out
}

// textOfContent content -> string. Concatenates the text parts of a
// ToolResultMessage content array. Non-text parts (images) contribute a marker so
// their presence is still visible in the stub.
function textOfContent(content) {
    if (typeof content === "string") return content
    if (!Array.isArray(content)) return ""
    var parts = []
    for (var i = 0; i < content.length; i++) {
        var p = content[i]
        if (p == null) continue
        if (typeof p === "string") { parts.push(p); continue }
        if (p.type === "text" && typeof p.text === "string") { parts.push(p.text); continue }
        if (p.type === "image") { parts.push("[image]"); continue }
    }
    return parts.join("\n")
}

// findProtectedFrom messages keepTurns -> index. Everything at or after the
// returned index is inside the most recent keepTurns user turns and is therefore
// PROTECTED. A user message opens a turn; when fewer than keepTurns user messages
// exist, the whole list is protected (index 0) — the conservative direction.
function findProtectedFrom(messages, keepTurns) {
    if (keepTurns <= 0) return messages.length
    var seen = 0
    for (var i = messages.length - 1; i >= 0; i--) {
        var m = messages[i]
        if (m != null && m.role === "user") {
            seen++
            if (seen >= keepTurns) return i
        }
    }
    return 0
}

// oldToolResultIds messages -> { id -> {toolName, arguments} } for every assistant
// tool_use call in the list, so a stub can name the call it replaced and, where a
// preview is configured, quote its arguments. Deterministic: last definition wins,
// which is fine because a toolCallId is unique per call.
function indexCallMetadata(messages) {
    var byId = {}
    for (var i = 0; i < messages.length; i++) {
        var m = messages[i]
        if (m == null || !Array.isArray(m.content)) continue
        for (var j = 0; j < m.content.length; j++) {
            var b = m.content[j]
            if (b == null) continue
            if (b.type !== "tool_use" && b.type !== "toolCall") continue
            var id = b.id
            if (typeof id !== "string" || id === "") continue
            byId[id] = { toolName: b.name, args: b.input != null ? b.input : b.arguments }
        }
    }
    return byId
}

// summariseArgs args maxChars -> short single-line preview, or "".
function summariseArgs(args, maxChars) {
    if (maxChars <= 0 || args == null) return ""
    var s
    try {
        s = typeof args === "string" ? args : JSON.stringify(args)
    } catch {
        // Circular or otherwise unserialisable arguments: omit the preview rather
        // than fail the prune. The stub still names the tool.
        return ""
    }
    if (typeof s !== "string" || s === "") return ""
    s = s.replace(/\s+/g, " ").trim()
    if (s.length > maxChars) s = s.slice(0, maxChars) + "…"
    return s
}

// buildStub toolName argsPreview approxTokens -> the one-line replacement text.
function buildStub(toolName, argsPreview, approxTokens) {
    var name = typeof toolName === "string" && toolName !== "" ? toolName : "a tool"
    var tail = "Run it again if you need the bytes."
    var head = "Output hidden to save context"
    if (typeof approxTokens === "number" && approxTokens > 0) {
        head += ", about " + approxTokens + " tokens"
    }
    var s = head + ". It came from: " + name
    if (argsPreview) s += " " + argsPreview
    return s + ". " + tail
}

// pruneMessages messages config -> { messages, pruned, savedChars }.
//
// PURE: no clock, no randomness, no I/O, no mutation of the input (a new array and
// new message objects are produced for pruned entries only). This is the function
// the test extracts and drives.
function pruneMessages(messages, cfg) {
    var conf = cfg || PRUNER_DEFAULTS
    var keepTurns = typeof conf.keepTurns === "number" ? conf.keepTurns : PRUNER_DEFAULTS.keepTurns
    var minChars = typeof conf.minChars === "number" ? conf.minChars : PRUNER_DEFAULTS.minChars
    var argPreviewChars =
        typeof conf.argPreviewChars === "number" ? conf.argPreviewChars : PRUNER_DEFAULTS.argPreviewChars

    if (!Array.isArray(messages)) return { messages: messages, pruned: 0, savedChars: 0 }

    var protectedFrom = findProtectedFrom(messages, keepTurns)
    var meta = indexCallMetadata(messages)

    var out = []
    var pruned = 0
    var savedChars = 0

    for (var i = 0; i < messages.length; i++) {
        var m = messages[i]

        // Only tool results are candidates. Everything else is copied by reference
        // so the caller's objects are never rebuilt needlessly.
        if (m == null || m.role !== "toolResult") { out.push(m); continue }

        // Inside the recent window: pristine.
        if (i >= protectedFrom) { out.push(m); continue }

        // An error is never hidden: failures are the highest-value content in a
        // transcript and the agent must keep seeing them.
        if (m.isError === true) { out.push(m); continue }

        var text = textOfContent(m.content)
        if (text.length < minChars) { out.push(m); continue }

        var call = meta[m.toolCallId]
        var toolName = (call && call.toolName) || m.toolName
        var preview = call ? summariseArgs(call.args, argPreviewChars) : ""
        // A deliberately rough 4-chars-per-token estimate, labelled as such. It is
        // used only to make the stub informative, never to decide anything.
        var approxTokens = Math.round(text.length / 4)

        var replacement = Object.assign({}, m)
        replacement.content = [{ type: "text", text: buildStub(toolName, preview, approxTokens) }]

        out.push(replacement)
        pruned++
        savedChars += text.length - replacement.content[0].text.length
    }

    return { messages: out, pruned: pruned, savedChars: savedChars }
}

// shouldPrune usage config -> boolean. Unmeasurable usage is NOT permission to
// act (§11.4.6): an absent or non-numeric token count returns false.
function shouldPrune(usage, cfg) {
    if (!cfg || cfg.enabled === false) return false
    if (usage == null) return false
    var t = usage.tokens
    if (typeof t !== "number" || !isFinite(t)) return false
    return t >= cfg.thresholdTokens
}

// >>> pi-context-pruner:prune END

export default async function (pi: ExtensionAPI): Promise<void> {
    const cfg = parsePrunerConfig(process.env)

    // Status is surfaced once per session so the operator can see whether pruning
    // is armed, and at what threshold, without reading code.
    pi.on("session_start", async (_event, ctx) => {
        try {
            if (typeof ctx.ui?.setStatus === "function") {
                const label = cfg.enabled
                    ? `${PLUGIN_NAME} v${PLUGIN_VERSION}: armed @${cfg.thresholdTokens} tok`
                    : `${PLUGIN_NAME} v${PLUGIN_VERSION}: off`
                ctx.ui.setStatus(label)
            }
        } catch {
            // A status surface is a convenience; never let it break a session.
        }
    })

    // The non-destructive seam. Returning nothing (or leaving the list unchanged)
    // tells Pi to send the transcript as-is, which also preserves the provider's
    // cached prefix.
    pi.on("context", async (event, ctx) => {
        if (!cfg.enabled) return

        let usage
        try {
            usage = typeof ctx.getContextUsage === "function" ? ctx.getContextUsage() : undefined
        } catch {
            return // unmeasurable -> do nothing
        }
        if (!shouldPrune(usage, cfg)) return

        const result = pruneMessages(event.messages, cfg)
        if (result.pruned === 0) return

        try {
            ctx.ui?.setStatus?.(
                `${PLUGIN_NAME}: hid ${result.pruned} old tool result(s), ~${result.savedChars} chars saved`,
            )
        } catch {
            /* status only */
        }
        return { messages: result.messages }
    })
}
