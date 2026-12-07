#!/usr/bin/env bash
# msub_mutation_test.sh — the paired §1.1 mutation proof for `pi-msub`'s `verify` gate.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# `/msub verify` claims to gate the credential pool: N slots, N DISTINCT identity
# hashes, every slot an `oauth` entry. A gate nobody has seen FAIL is an unvalidated
# instrument (§11.4.115(F), §11.4.201). This script drives the REAL command surface
# (`cli.ts`, the same `runMsub()` the Pi command calls) against a synthetic pool and
# shows BOTH polarities on the same instrument: a clean pool must PASS, and a pool
# mutated to carry one credential twice must FAIL naming the shared identity and both
# slots. It also pins the two failure shapes a "verify" is worthless without — a
# non-oauth slot, and a slot whose stored identity lies about its credential — plus
# the BLIND and SKIP states, the capture/use lifecycle, and the Pi command wiring.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/agent_extensions/pi-msub/msub_mutation_test.sh [--verbose]
#   No arguments are required. Every case builds its own sandbox under a `mktemp -d`
#   directory; nothing outside it is read except this package's own sources.
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   index.ts / cli.ts  the implementation under test (this directory)
#   node               a Node with native TypeScript type stripping (22+; measured on
#                      26.8.1) — the only external prerequisite
#   PI_MSUB_DIR / PI_MSUB_AUTH are SET BY THIS SCRIPT into the sandbox, so the
#   operator's real ~/.pi/agent is never read or written.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS <case>` / `FAIL <case> | <why>` per assertion, then
#   `VERDICT: PASS cases=<n>` or `VERDICT: FAIL cases=<n> failed=<n>`, plus the
#   clean-pool and duplicated-pool verdict lines quoted verbatim so the polarity is
#   visible in the transcript.
#   Exit: 0 every case passed · 1 a case failed · 2 BLIND (a prerequisite such as
#   node, index.ts or cli.ts is missing, so nothing was proven either way).
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   One mktemp sandbox under $TMPDIR, removed on exit through the sanctioned
#   `safe_rm_rf` (§11.4.287). Fake credentials only ("FAKE-SECRET-…"); no real
#   token is read, written or printed anywhere (§11.4.10).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, node, mktemp, cp, sed, grep, tr; scripts/lib/safe_rm.sh from this repo.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   index.ts (the gate under test), cli.ts (the driven entry point),
#   docs/scripts/msub.md (the extension guide), docs/scripts/msub_mutation_test.md
#   (this script's guide), §1.1 (a gate needs a paired mutation), §11.4.115(F)
#   (observed-before-trusted), §11.4.201 (PASS/FAIL/BLIND are different answers),
#   §11.4.50 (the verdict must be deterministic), §11.4.287 (sanctioned delete).
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
CLI="${HERE}/cli.ts"
INDEX="${HERE}/index.ts"
VERBOSE=0
[ "${1:-}" = "--verbose" ] && VERBOSE=1

REPO="$(cd "$HERE/../../.." && pwd)"
SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }
blind() { printf 'VERDICT: BLIND %s\n' "$1"; exit 2; }

# ── prerequisites (an absent prerequisite is BLIND, never a clean zero) ──────
command -v node >/dev/null 2>&1 || blind "node is not on PATH, so no case could run"
[ -f "$CLI" ] || blind "cli.ts is missing at $CLI"
[ -f "$INDEX" ] || blind "index.ts is missing at $INDEX"
[ -f "$SAFE_RM" ] || blind "the sanctioned delete helper is missing at $SAFE_RM"
# shellcheck source=/dev/null
. "$SAFE_RM" || blind "cannot load safe_rm.sh"

SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/pi-msub-test.XXXXXX")" || blind "cannot create a sandbox"
cleanup() { safe_rm_rf "$SANDBOX" >/dev/null 2>&1 || true; }
trap cleanup EXIT

# ── helpers ─────────────────────────────────────────────────────────────────
# case_dir <name> — a fresh directory for one case, holding auth.json + slots/
case_dir() {
    local d="${SANDBOX}/$1"
    mkdir -p "$d/slots" || return 1
    printf '%s' "$d"
}

# seed_auth <dir> <provider> <secret> — write a Pi-shaped auth.json with ONE oauth entry.
seed_auth() {
    A="$1/auth.json" PROV="$2" SEC="$3" node -e '
        const fs = require("node:fs");
        const doc = { [process.env.PROV]: {
            type: "oauth",
            access: process.env.SEC,
            refresh: process.env.SEC + "-refresh",
            expires: 1893456000000,
        } };
        fs.writeFileSync(process.env.A, JSON.stringify(doc, null, 2), { mode: 0o600 });
    ' || return 1
}

# run_cli <dir> <argv...> — sets CLI_OUT and CLI_RC; never touches the host config.
run_cli() {
    local dir="$1"
    shift
    CLI_OUT="$(PI_MSUB_DIR="$dir/slots" PI_MSUB_AUTH="$dir/auth.json" \
        PI_MSUB_FAILOVER_STATE=none node "$CLI" "$@" 2>&1)"
    CLI_RC=$?
    [ "$VERBOSE" -eq 1 ] && printf '  [cli %s] rc=%s\n%s\n' "$*" "$CLI_RC" "$CLI_OUT" >&2
    return 0
}

# slot_file <dir> <slot> — the path of a slot file.
slot_file() { printf '%s/slots/%s.json' "$1" "$2"; }

# ---------------------------------------------------------------------------
# C1 — GOLDEN-GOOD: two distinct oauth slots PASS. Without this case every other
#      case could be satisfied by a verify that always FAILs (§11.4.201(1)).
# ---------------------------------------------------------------------------
d="$(case_dir c1)" || blind "cannot create the c1 sandbox"
seed_auth "$d" anthropic "FAKE-SECRET-A-0123456789" || blind "cannot seed auth.json"
run_cli "$d" capture one
[ "$CLI_RC" -eq 0 ] && ok "C1 capture one -> exit 0" || bad "C1 capture one -> exit 0" "rc=$CLI_RC: $CLI_OUT"
seed_auth "$d" anthropic "FAKE-SECRET-B-9876543210"
run_cli "$d" capture two
[ "$CLI_RC" -eq 0 ] && ok "C1 capture two -> exit 0" || bad "C1 capture two -> exit 0" "rc=$CLI_RC: $CLI_OUT"
run_cli "$d" verify
CLEAN_OUT="$CLI_OUT"
[ "$CLI_RC" -eq 0 ] && ok "C1 verify clean pool -> exit 0 PASS" || bad "C1 verify clean pool -> exit 0 PASS" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *"VERDICT: PASS"*) ok "C1 verify prints VERDICT: PASS" ;;
    *) bad "C1 verify prints VERDICT: PASS" "$CLI_OUT" ;;
esac
case "$CLI_OUT" in
    *"n=2 distinct=2"*) ok "C1 verify counts n=2 distinct=2" ;;
    *) bad "C1 verify counts n=2 distinct=2" "$CLI_OUT" ;;
esac

# Determinism (§11.4.50): the same pool twice must give byte-identical output.
run_cli "$d" verify
[ "$CLI_OUT" = "$CLEAN_OUT" ] && ok "C1 verify is deterministic across two runs" \
    || bad "C1 verify is deterministic across two runs" "the two runs differ"

# ---------------------------------------------------------------------------
# C2 — THE PAIRED MUTATION: make slot `two` hold slot `one`'s credential, with the
#      stored identity updated so the file is internally CONSISTENT. Only a
#      cross-slot comparison can catch this; a gate that trusts the stored fields
#      would still say PASS. verify MUST FAIL.
# ---------------------------------------------------------------------------
A="$(slot_file "$d" one)" B="$(slot_file "$d" two)" node -e '
    const fs = require("node:fs");
    const a = JSON.parse(fs.readFileSync(process.env.A, "utf8"));
    const b = JSON.parse(fs.readFileSync(process.env.B, "utf8"));
    b.entry = a.entry;          // the same subscription, captured twice
    b.identity = a.identity;    // internally consistent — no tamper signal
    fs.writeFileSync(process.env.B, JSON.stringify(b, null, 2), { mode: 0o600 });
' || blind "cannot apply the C2 mutation"
run_cli "$d" verify
DUP_OUT="$CLI_OUT"
[ "$CLI_RC" -eq 1 ] && ok "C2 duplicated pool -> exit 1 FAIL" || bad "C2 duplicated pool -> exit 1 FAIL" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *"VERDICT: FAIL"*) ok "C2 verify prints VERDICT: FAIL" ;;
    *) bad "C2 verify prints VERDICT: FAIL" "$CLI_OUT" ;;
esac
case "$CLI_OUT" in
    *"duplicate identity"*) ok "C2 failure names the duplicate identity" ;;
    *) bad "C2 failure names the duplicate identity" "$CLI_OUT" ;;
esac
case "$CLI_OUT" in
    *one*two*|*two*one*) ok "C2 failure names BOTH slots that share the credential" ;;
    *) bad "C2 failure names BOTH slots that share the credential" "$CLI_OUT" ;;
esac
case "$CLI_OUT" in
    *"distinct=1"*) ok "C2 counts distinct=1 of n=2" ;;
    *) bad "C2 counts distinct=1 of n=2" "$CLI_OUT" ;;
esac

# ---------------------------------------------------------------------------
# C3 — a non-oauth slot is not a subscription credential: FAIL.
# ---------------------------------------------------------------------------
d3="$(case_dir c3)" || blind "cannot create the c3 sandbox"
seed_auth "$d3" anthropic "FAKE-SECRET-C-1111111111"
run_cli "$d3" capture one
A="$(slot_file "$d3" one)" node -e '
    const fs = require("node:fs");
    const s = JSON.parse(fs.readFileSync(process.env.A, "utf8"));
    s.entry = { type: "api_key", key: "FAKE-SECRET-D-2222222222" };
    s.type = "api_key";
    fs.writeFileSync(process.env.A, JSON.stringify(s, null, 2), { mode: 0o600 });
' || blind "cannot apply the C3 mutation"
run_cli "$d3" verify
[ "$CLI_RC" -eq 1 ] && ok "C3 non-oauth slot -> exit 1 FAIL" || bad "C3 non-oauth slot -> exit 1 FAIL" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *"not oauth"*) ok "C3 failure names the non-oauth type" ;;
    *) bad "C3 failure names the non-oauth type" "$CLI_OUT" ;;
esac

# ---------------------------------------------------------------------------
# C4 — a stored identity that disagrees with the credential is a tampered slot: FAIL.
#      This is the case a "compare the stored fields" gate misses entirely.
# ---------------------------------------------------------------------------
d4="$(case_dir c4)" || blind "cannot create the c4 sandbox"
seed_auth "$d4" anthropic "FAKE-SECRET-E-3333333333"
run_cli "$d4" capture one
A="$(slot_file "$d4" one)" node -e '
    const fs = require("node:fs");
    const s = JSON.parse(fs.readFileSync(process.env.A, "utf8"));
    s.identity = "deadbeefcafe"; // a lie about which credential this is
    fs.writeFileSync(process.env.A, JSON.stringify(s, null, 2), { mode: 0o600 });
' || blind "cannot apply the C4 mutation"
run_cli "$d4" verify
[ "$CLI_RC" -eq 1 ] && ok "C4 tampered stored identity -> exit 1 FAIL" || bad "C4 tampered stored identity -> exit 1 FAIL" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *"cannot be trusted"*) ok "C4 failure explains the stored-identity mismatch" ;;
    *) bad "C4 failure explains the stored-identity mismatch" "$CLI_OUT" ;;
esac

# ---------------------------------------------------------------------------
# C5 — zero slots is SKIP (exit 3), never PASS: an empty pool proves nothing.
# ---------------------------------------------------------------------------
d5="$(case_dir c5)" || blind "cannot create the c5 sandbox"
run_cli "$d5" verify
[ "$CLI_RC" -eq 3 ] && ok "C5 zero slots -> exit 3 SKIP" || bad "C5 zero slots -> exit 3 SKIP" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *"VERDICT: SKIP"*) ok "C5 prints VERDICT: SKIP" ;;
    *) bad "C5 prints VERDICT: SKIP" "$CLI_OUT" ;;
esac

# ---------------------------------------------------------------------------
# C6 — an unreadable slot is BLIND (exit 2): "cannot determine" is not PASS and
#      not FAIL (§11.4.201(4)).
# ---------------------------------------------------------------------------
d6="$(case_dir c6)" || blind "cannot create the c6 sandbox"
seed_auth "$d6" anthropic "FAKE-SECRET-F-4444444444"
run_cli "$d6" capture one
printf '{ this is not json' >"$(slot_file "$d6" one)"
run_cli "$d6" verify
[ "$CLI_RC" -eq 2 ] && ok "C6 corrupt slot -> exit 2 BLIND" || bad "C6 corrupt slot -> exit 2 BLIND" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *"VERDICT: BLIND"*) ok "C6 prints VERDICT: BLIND" ;;
    *) bad "C6 prints VERDICT: BLIND" "$CLI_OUT" ;;
esac

# ---------------------------------------------------------------------------
# C7 — capture REFUSES to overwrite an existing slot, names what it would replace,
#      and replaces it only under --force.
# ---------------------------------------------------------------------------
d7="$(case_dir c7)" || blind "cannot create the c7 sandbox"
seed_auth "$d7" anthropic "FAKE-SECRET-G-5555555555"
run_cli "$d7" capture keep
BEFORE="$(cat "$(slot_file "$d7" keep)")"
seed_auth "$d7" anthropic "FAKE-SECRET-H-6666666666"
run_cli "$d7" capture keep
[ "$CLI_RC" -eq 1 ] && ok "C7 capture over an existing slot -> exit 1 REFUSED" || bad "C7 capture over an existing slot -> exit 1 REFUSED" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *REFUSED*) ok "C7 refusal is explicit" ;;
    *) bad "C7 refusal is explicit" "$CLI_OUT" ;;
esac
case "$CLI_OUT" in
    *"it holds identity="*) ok "C7 refusal names what it would have replaced" ;;
    *) bad "C7 refusal names what it would have replaced" "$CLI_OUT" ;;
esac
[ "$(cat "$(slot_file "$d7" keep)")" = "$BEFORE" ] && ok "C7 refused capture left the slot byte-identical" \
    || bad "C7 refused capture left the slot byte-identical" "the file changed"
run_cli "$d7" capture keep --force
[ "$CLI_RC" -eq 0 ] && ok "C7 --force replaces the slot -> exit 0" || bad "C7 --force replaces the slot -> exit 0" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *REPLACING*) ok "C7 --force announces the replacement" ;;
    *) bad "C7 --force announces the replacement" "$CLI_OUT" ;;
esac

# ---------------------------------------------------------------------------
# C8 — a slot file is mode 0600 and its directory 0700 (§11.4.10).
# ---------------------------------------------------------------------------
mode="$(stat -c '%a' "$(slot_file "$d7" keep)" 2>/dev/null)"
[ "$mode" = "600" ] && ok "C8 slot file mode is 600" || bad "C8 slot file mode is 600" "measured '$mode'"
dmode="$(stat -c '%a' "$d7/slots" 2>/dev/null)"
[ "$dmode" = "700" ] && ok "C8 slot directory mode is 700" || bad "C8 slot directory mode is 700" "measured '$dmode'"

# ---------------------------------------------------------------------------
# C9 — no credential value is ever printed. The fake secrets are distinctive
#      strings, so their absence is meaningful; the presence check below is the
#      control needle proving the search can see them at all.
# ---------------------------------------------------------------------------
ALL_OUT="$CLEAN_OUT$DUP_OUT"
seed_auth "$d7" anthropic "FAKE-SECRET-I-7777777777"
run_cli "$d7" capture leakcheck
run_cli "$d7" slots
run_cli "$d7" verify
ALL_OUT="$ALL_OUT$CLI_OUT"
leaked=0
for needle in FAKE-SECRET-A-0123456789 FAKE-SECRET-B-9876543210 FAKE-SECRET-I-7777777777; do
    case "$ALL_OUT" in *"$needle"*) leaked=1 ;; esac
done
[ "$leaked" -eq 0 ] && ok "C9 no credential value appears in capture/slots/verify output" \
    || bad "C9 no credential value appears in capture/slots/verify output" "a fake secret was echoed"
# Control needle: the same search over text that DOES contain the value must hit,
# otherwise the zero above is a blind instrument (§11.4.201(7)(b)).
case "prefix FAKE-SECRET-A-0123456789 suffix" in
    *FAKE-SECRET-A-0123456789*) ok "C9 control needle: the leak search can see a present value" ;;
    *) bad "C9 control needle: the leak search can see a present value" "the needle was missed" ;;
esac

# ---------------------------------------------------------------------------
# C10 — a slot name is a file name: path traversal is refused with the usage code
#       and writes nothing outside the slot directory.
# ---------------------------------------------------------------------------
d10="$(case_dir c10)" || blind "cannot create the c10 sandbox"
seed_auth "$d10" anthropic "FAKE-SECRET-J-8888888888"
run_cli "$d10" capture '../escaped'
[ "$CLI_RC" -eq 64 ] && ok "C10 path-traversal slot name -> exit 64" || bad "C10 path-traversal slot name -> exit 64" "rc=$CLI_RC: $CLI_OUT"
[ ! -e "$d10/escaped.json" ] && [ ! -e "${SANDBOX}/escaped.json" ] \
    && ok "C10 traversal wrote nothing outside the slot directory" \
    || bad "C10 traversal wrote nothing outside the slot directory" "a file appeared outside slots/"

# ---------------------------------------------------------------------------
# C11 — `slots` lists both slots and flags the duplicate pair.
# ---------------------------------------------------------------------------
run_cli "$d" slots
[ "$CLI_RC" -eq 0 ] && ok "C11 slots -> exit 0" || bad "C11 slots -> exit 0" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *"SLOT one"*"SLOT two"*) ok "C11 slots lists both slots" ;;
    *) bad "C11 slots lists both slots" "$CLI_OUT" ;;
esac
case "$CLI_OUT" in
    *DUPLICATE*) ok "C11 slots flags the duplicate identity" ;;
    *) bad "C11 slots flags the duplicate identity" "$CLI_OUT" ;;
esac

# ---------------------------------------------------------------------------
# C12 — `use` places a slot back into auth.json, backs the previous file up, and
#       installs the slot's credential (identified by hash, not by trust).
# ---------------------------------------------------------------------------
d12="$(case_dir c12)" || blind "cannot create the c12 sandbox"
seed_auth "$d12" anthropic "FAKE-SECRET-K-9999999999"
run_cli "$d12" capture parked
PARKED_ID="$(node -e 'process.stdout.write(require("node:crypto").createHash("sha256").update("FAKE-SECRET-K-9999999999").digest("hex").slice(0,12))')"
seed_auth "$d12" anthropic "FAKE-SECRET-L-0000000000"
run_cli "$d12" use parked
[ "$CLI_RC" -eq 0 ] && ok "C12 use parked -> exit 0" || bad "C12 use parked -> exit 0" "rc=$CLI_RC: $CLI_OUT"
case "$CLI_OUT" in
    *"identity=${PARKED_ID}"*) ok "C12 use reports the placed credential's identity" ;;
    *) bad "C12 use reports the placed credential's identity" "$CLI_OUT" ;;
esac
LIVE_ID="$(node -e 'const a=require(process.env.A);process.stdout.write(require("node:crypto").createHash("sha256").update(a.anthropic.access).digest("hex").slice(0,12))' \
    A="$d12/auth.json" 2>/dev/null || true)"
if [ "$LIVE_ID" = "$PARKED_ID" ]; then ok "C12 auth.json now carries the parked credential"; else
    bad "C12 auth.json now carries the parked credential" "live='$LIVE_ID' parked='$PARKED_ID'"
fi
set -- "$d12"/auth.json.msub-backup-*
[ -f "$1" ] && ok "C12 use backed the previous auth.json up" || bad "C12 use backed the previous auth.json up" "no backup file"

# ---------------------------------------------------------------------------
# C13 — the PI COMMAND WIRING: load index.ts, call its default export with a stub
#       `pi`, and invoke the registered handler for real. A package whose gate only
#       works from the CLI but not from `/msub` is the defect this case exists for.
# ---------------------------------------------------------------------------
WIRE_OUT="$(D="$d" I="$INDEX" node --input-type=module -e '
    const { default: piMsub } = await import(process.env.I);
    const registered = new Map();
    const pi = { registerCommand: (name, opts) => registered.set(name, opts) };
    piMsub(pi);
    const cmd = registered.get("msub");
    if (!cmd) { console.log("WIRE-FAIL no command registered"); process.exit(0); }
    if (typeof cmd.handler !== "function") { console.log("WIRE-FAIL the registered command has no handler"); process.exit(0); }
    const seen = [];
    const ctx = { ui: {
        notify: (text, level) => seen.push({ kind: "notify", text, level }),
        setStatus: (key, value) => seen.push({ kind: "status", key, value }),
    } };
    process.env.PI_MSUB_DIR = process.env.D + "/slots";
    process.env.PI_MSUB_AUTH = process.env.D + "/auth.json";
    process.env.PI_MSUB_FAILOVER_STATE = "none";
    await cmd.handler("verify", ctx);
    console.log("WIRE-NAME " + [...registered.keys()].join(","));
    for (const s of seen) console.log("WIRE-" + s.kind.toUpperCase() + " " + (s.level ?? s.key) + " " + (s.text ?? s.value).split("\n").find((l) => l.startsWith("VERDICT: ")) );
' 2>&1)"
case "$WIRE_OUT" in
    *"WIRE-NAME msub"*) ok "C13 the extension registers the 'msub' command" ;;
    *) bad "C13 the extension registers the 'msub' command" "$WIRE_OUT" ;;
esac
case "$WIRE_OUT" in
    *"WIRE-NOTIFY error VERDICT: FAIL"*) ok "C13 the handler reports the duplicated pool as an error-level FAIL" ;;
    *) bad "C13 the handler reports the duplicated pool as an error-level FAIL" "$WIRE_OUT" ;;
esac
case "$WIRE_OUT" in
    *"WIRE-STATUS msub msub: VERDICT: FAIL"*) ok "C13 the handler publishes the verdict in the footer" ;;
    *) bad "C13 the handler publishes the verdict in the footer" "$WIRE_OUT" ;;
esac

# ── verdict ─────────────────────────────────────────────────────────────────
printf '\nclean pool   : %s\n' "$(printf '%s' "$CLEAN_OUT" | grep -m1 '^VERDICT: ')"
printf 'duplicated   : %s\n' "$(printf '%s' "$DUP_OUT" | grep -m1 '^VERDICT: ')"
if [ "$fail" -gt 0 ]; then
    printf 'VERDICT: FAIL cases=%d failed=%d\n' "$pass" "$fail"
    exit 1
fi
printf 'VERDICT: PASS cases=%d failed=0\n' "$pass"
exit 0
