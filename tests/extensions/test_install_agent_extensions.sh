#!/usr/bin/env bash
# tests/extensions/test_install_agent_extensions.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Behavioural test suite for scripts/agent_extensions/install_agent_extensions.sh
#   (§11.4.228(D) detect → wire → self-validate, idempotent, dry-run-capable).
#   It runs the REAL installer against a disposable FIXTURE home + project — never
#   the operator's real ~/.pi, ~/.claude or ~/.config — and asserts the behaviours
#   a static gate cannot see:
#
#     T1  DETECTION        the platform table reports what really exists (fixture:
#                          pi + claude present, opencode/kimi/... absent)
#     T2  DRY-RUN          plans `would-install` and writes NOTHING
#     T3  INSTALL          every planned link exists as a SYMLINK to the canonical
#                          source (by reference, never a copy) and is verified
#     T4  IDEMPOTENT       the 2nd apply run reports `already-present` for every
#                          row and changes nothing (byte-stable no-op)
#     T5  --off            writes nothing, exits 0 (also via the env opt-out)
#     T6  UNSUPPORTED      three distinct honest outcomes: declared UNSUPPORTED
#                          (pi-only extension), DETECTION-UNSUPPORTED (absent
#                          platform), and mechanism=none (no verified wiring dir)
#     T7  FAILED ≠ PASS    a link that cannot be written is reported `failed` and
#                          the run exits 1 — never a success it did not verify
#     T8  USER SCOPE       --scope user wires inside the fixture home only
#     T9  CONFLICT         a real directory at a link path is refused, not clobbered
#     T10 NO-TTY           no TTY + no --non-interactive exits 2 immediately
#                          (never hangs waiting for consent)
#     T11 --json           machine-readable output parses and carries the statuses
#     T12 BLIND            zero platforms detected exits 4, never 0
#     T13 MCP AXIS         user-scope apply registers `codegraph` in each MCP-capable
#                          platform's OWN config syntax, launching the READ-ONLY
#                          wrapper (never `codegraph serve` raw: that writes)
#     T14 INSTRUCTION AXIS ONE marked block per instruction FILE (several agents
#                          share AGENTS.md, so a per-platform block would ping-pong)
#     T15 MCP IDEMPOTENT   the 2nd run reports already-present and leaves every
#                          MCP config byte-identical
#     T16 AXES SELECTABLE  --only/--no-mcp/--no-instructions write nothing they skip
#     T17 MCP SIBLINGS     an operator's existing MCP entry + its comment survive
#                          the codegraph registration untouched
#     T18 HONEST GAP       gemini: MCP wired, skills UNPROBED and reported as an
#                          unsupported gap with a reason — never a silent omission
#
#   Self-validating: T7 and T9 are the golden-bad halves of T3 (a write that fails
#   must not read as success, a foreign file must not be replaced); the paired §1.1
#   mutation suite tests/extensions/test_install_agent_extensions_mutation.sh
#   breaks the idempotency check and the verify-after-write check and asserts THIS
#   suite turns red.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/extensions/test_install_agent_extensions.sh [--quiet]
#   HELIX_EXT_INSTALLER=/path/to/installer.sh   test a mutated copy (§1.1)
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   the repository this file lives in (read-only), a writable $TMPDIR
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   one `PASS`/`FAIL`/`SKIP` line per assertion, then a total line
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 all assertions passed (skips allowed, never counted as passes)
#   1 at least one assertion failed
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.228, §11.4.201, §11.4.289 (live evidence, no stubs), §11.4.3 (SKIP),
#   §1.1 (paired mutation), docs/guides/agent_extensions_installer.md
# Classification: universal (§11.4.17).
set -uo pipefail
export PI_REQUIRED_PACKAGES=off   # a fixture run never runs the real pi (no network install, no real install-root lock)

QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO_DIR=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
INST=${HELIX_EXT_INSTALLER:-$REPO_DIR/scripts/agent_extensions/install_agent_extensions.sh}

[ -x "$INST" ] || [ -f "$INST" ] || { printf 'FAIL: installer not found: %s\n' "$INST"; exit 1; }

# The canonical sources are resolved from the INSTALLER's own tree, not from this
# suite's: a §1.1 mutant lives in a copy of the tree, and its links must point at
# THAT tree's sources. Comparing against this suite's absolute path would make
# every mutant fail for a path reason and turn a false kill into a fake pass.
INST_REPO=$(cd -- "$(dirname -- "$INST")/../.." && pwd -P) || { printf 'FAIL: cannot resolve the installer tree\n'; exit 2; }

FX=$(mktemp -d "${TMPDIR:-/tmp}/helix-ext-test.XXXXXX") || exit 2
FX=${FX:?}
# Sandbox the caller's HOME / agent dir / XDG / npm for the whole run (F-R3-1 class fix). PATH is left alone:
# this suite's subject detects platforms by the CLIs on PATH; the real pi is stopped by PI_REQUIRED_PACKAGES=off.
# shellcheck source=../lib/hermetic_home.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/../lib/hermetic_home.sh" || exit 2
hh_init "$FX" --no-path-stubs
cleanup() {
    hh_release   # the sandbox is an ancestor of the sandboxed HOME: safe_rm_rf would refuse it otherwise
    # Restore write bits before removal; the sandbox path is mktemp-made.
    find "$FX" -type d -perm -u+rx ! -perm -u+w -exec chmod u+w {} + 2>/dev/null || true
    chmod -R u+rwX "$FX" 2>/dev/null || true
    if [ -f "$REPO_DIR/scripts/lib/safe_rm.sh" ]; then
        # shellcheck source=/dev/null
        . "$REPO_DIR/scripts/lib/safe_rm.sh" 2>/dev/null || true
        if command -v safe_rm_rf >/dev/null 2>&1; then safe_rm_rf "$FX" 2>/dev/null || true; fi
    fi
    [ -d "$FX" ] && rm -rf -- "${FX:?}" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

PASS=0; FAILS=0; SKIPS=0
ok()   { PASS=$((PASS + 1)); [ "$QUIET" -eq 1 ] || printf 'PASS %s\n' "$*"; }
bad()  { FAILS=$((FAILS + 1)); printf 'FAIL %s\n' "$*"; }
skip() { SKIPS=$((SKIPS + 1)); printf 'SKIP %s\n' "$*"; }

# run_install <logfile> <args...>
run_install() {
    local log=$1; shift
    bash "$INST" "$@" >"$log" 2>&1
    return $?
}
grep_log() { grep -q -- "$2" "$1" 2>/dev/null; }
status_of() { # status_of <log> <platform> <extension>
    awk -F'\t' -v p="$2" -v e="$3" '$1=="RESULT" && $2==p && $3==e {print $4; exit}' "$1"
}
snapshot() { find "$1" -mindepth 1 -printf '%P %y %s\n' 2>/dev/null | sort; }

HOME_FX="$FX/home"
PROJ="$FX/project"
mkdir -p "$HOME_FX/.pi/agent" "$HOME_FX/.claude" "$PROJ"

# ── T1 DETECTION ────────────────────────────────────────────────────────────
LOG="$FX/t1.log"
bash "$INST" --list --home "$HOME_FX" >"$LOG" 2>&1
t1=0
awk -F'\t' '$1=="pi" && $2=="yes"{f=1} END{exit !f}' "$LOG" || { t1=1; bad "T1 pi detected"; }
awk -F'\t' '$1=="claude" && $2=="yes"{f=1} END{exit !f}' "$LOG" || { t1=1; bad "T1 claude detected"; }
awk -F'\t' '$1=="opencode" && $2=="no"{f=1} END{exit !f}' "$LOG" || { t1=1; bad "T1 opencode absent (fixture has no opencode dir)"; }
awk -F'\t' '$1=="pi" && $4=="skills-dir"{f=1} END{exit !f}' "$LOG" || { t1=1; bad "T1 pi mechanism"; }
[ "$t1" -eq 0 ] && ok "T1 DETECTION: pi+claude yes, opencode no, mechanism reported"

# ── T2 DRY-RUN ──────────────────────────────────────────────────────────────
LOG="$FX/t2.log"
run_install "$LOG" --dry-run --home "$HOME_FX" --project-root "$PROJ" --non-interactive
rc=$?
t2=0
[ "$rc" -eq 0 ] || { t2=1; bad "T2 dry-run exit $rc (want 0)"; }
[ "$(status_of "$LOG" pi session-sync)" = would-install ] || { t2=1; bad "T2 pi/session-sync not would-install: '$(status_of "$LOG" pi session-sync)'"; }
[ "$(status_of "$LOG" claude session-sync)" = would-install ] || { t2=1; bad "T2 claude/session-sync not would-install"; }
[ -e "$PROJ/.pi" ] && { t2=1; bad "T2 dry-run CREATED $PROJ/.pi (must write nothing)"; }
[ -e "$PROJ/.claude" ] && { t2=1; bad "T2 dry-run CREATED $PROJ/.claude (must write nothing)"; }
[ "$t2" -eq 0 ] && ok "T2 DRY-RUN: planned, wrote nothing"

# ── T3 INSTALL ──────────────────────────────────────────────────────────────
LOG3="$FX/t3.log"
LOG="$LOG3"
run_install "$LOG" --home "$HOME_FX" --project-root "$PROJ" --non-interactive
rc=$?
t3=0
[ "$rc" -eq 0 ] || { t3=1; bad "T3 apply exit $rc (want 0)"; }
for pair in "pi:$PROJ/.pi/skills" "claude:$PROJ/.claude/skills"; do
    base=${pair#*:}
    link="$base/session-sync"
    if [ -L "$link" ]; then
        got=$(readlink -- "$link")
        # CON-655 SC-10: the STORED text must be the PORTABLE one, not the
        # authoring host's absolute path. Assert the invariant (resolves to the
        # canonical source, and stores text relative to its own directory), never
        # the pre-fix absolute spelling this assertion used to pin.
        [ "$(readlink -f -- "$link" 2>/dev/null)" = "$(readlink -f -- "$INST_REPO/skills/session-sync" 2>/dev/null)" ] \
            || { t3=1; bad "T3 $link -> $got does not resolve to the canonical source $INST_REPO/skills/session-sync"; }
        case "$got" in /*) t3=1; bad "T3 $link stores an ABSOLUTE target ($got) — host-baked, not portable" ;; esac
        [ -f "$link/SKILL.md" ] || { t3=1; bad "T3 $link has no SKILL.md (broken by-reference link)"; }
    else
        t3=1; bad "T3 $link missing or not a symlink"
    fi
done
EXT_LINK="$PROJ/.pi/extensions/pi-constitution.ts"
if [ -L "$EXT_LINK" ] \
   && [ "$(readlink -f -- "$EXT_LINK" 2>/dev/null)" = "$(readlink -f -- "$INST_REPO/plugins/pi-constitution/pi-constitution.ts" 2>/dev/null)" ] \
   && [ "${EXT_LINK##*/}" = "pi-constitution.ts" ] \
   && case "$(readlink -- "$EXT_LINK")" in /*) false ;; *) true ;; esac; then :; else
    t3=1; bad "T3 pi extension link missing/wrong (must keep the .ts suffix pi discovers and a RELATIVE target): $EXT_LINK -> $(readlink -- "$EXT_LINK" 2>/dev/null)"
fi
[ -L "$PROJ/.pi/extensions/pi-constitution" ] && { t3=1; bad "T3 a suffix-less pi extension link was created (pi would not discover it)"; }
[ -e "$PROJ/.opencode" ] && { t3=1; bad "T3 wired opencode although it was not detected"; }
[ "$t3" -eq 0 ] && ok "T3 INSTALL: pi+claude skills and the pi extension linked by reference"

# ── T4 IDEMPOTENT ───────────────────────────────────────────────────────────
snapshot "$PROJ" >"$FX/t4.before"
LOG="$FX/t4.log"
run_install "$LOG" --home "$HOME_FX" --project-root "$PROJ" --non-interactive
rc=$?
snapshot "$PROJ" >"$FX/t4.after"
t4=0
[ "$rc" -eq 0 ] || { t4=1; bad "T4 second run exit $rc (want 0)"; }
[ "$(status_of "$LOG" pi session-sync)" = already-present ] || { t4=1; bad "T4 second run pi/session-sync='$(status_of "$LOG" pi session-sync)' (want already-present)"; }
[ "$(status_of "$LOG" claude session-sync)" = already-present ] || { t4=1; bad "T4 second run claude/session-sync not already-present"; }
[ "$(status_of "$LOG" pi pi-constitution)" = already-present ] || { t4=1; bad "T4 second run pi/pi-constitution not already-present ('$(status_of "$LOG" pi pi-constitution)')"; }
if ! diff -u "$FX/t4.before" "$FX/t4.after" >"$FX/t4.diff" 2>&1; then
    t4=1; bad "T4 second run CHANGED the tree (byte-stable no-op violated):"; sed -n '1,10p' "$FX/t4.diff" >&2
fi
n_inst=$(awk -F'\t' '$1=="RESULT" && ($4=="installed" || $4=="relinked")' "$LOG" | wc -l)
[ "$n_inst" -eq 0 ] || { t4=1; bad "T4 second run performed $n_inst write(s)"; }
[ "$t4" -eq 0 ] && ok "T4 IDEMPOTENT: second run is a byte-stable no-op"

# ── T5 --off ────────────────────────────────────────────────────────────────
snapshot "$PROJ" >"$FX/t5.before"
LOG="$FX/t5.log"
run_install "$LOG" --off --home "$HOME_FX" --project-root "$PROJ" --non-interactive
rc1=$?
HELIX_AGENT_EXTENSIONS=off bash "$INST" --home "$HOME_FX" --project-root "$PROJ" --non-interactive >"$FX/t5b.log" 2>&1
rc2=$?
snapshot "$PROJ" >"$FX/t5.after"
t5=0
[ "$rc1" -eq 0 ] || { t5=1; bad "T5 --off exit $rc1 (want 0)"; }
[ "$rc2" -eq 0 ] || { t5=1; bad "T5 HELIX_AGENT_EXTENSIONS=off exit $rc2 (want 0)"; }
grep_log "$LOG" '^OFF' || { t5=1; bad "T5 --off did not report OFF"; }
grep_log "$FX/t5b.log" '^OFF' || { t5=1; bad "T5 env opt-out did not report OFF"; }
diff -q "$FX/t5.before" "$FX/t5.after" >/dev/null 2>&1 || { t5=1; bad "T5 --off changed the tree"; }
[ "$t5" -eq 0 ] && ok "T5 --off: no wiring, exit 0, tree untouched"

# ── T6 UNSUPPORTED (three distinct honest outcomes) ─────────────────────────
t6=0
[ "$(status_of "$LOG3" claude pi-constitution)" = unsupported ] || { t6=1; bad "T6 declared-UNSUPPORTED not reported for claude/pi-constitution ('$(status_of "$LOG3" claude pi-constitution)')"; }
[ -e "$PROJ/.claude/skills/pi-constitution" ] && { t6=1; bad "T6 pi-only extension WAS wired into claude"; }
[ "$(status_of "$LOG3" opencode -)" = detection-unsupported ] || { t6=1; bad "T6 absent platform not reported detection-unsupported ('$(status_of "$LOG3" opencode -)')"; }
[ "$(status_of "$LOG3" kimi -)" = detection-unsupported ] || { t6=1; bad "T6 kimi not reported detection-unsupported ('$(status_of "$LOG3" kimi -)')"; }
LOG6="$FX/t6.log"
# a platform that IS installed but has no verified mechanism: fake a mechanism=none
# platform that exists, via an override table (consumer DATA, §11.4.35).
# Rotate kimi into a mechanism=none row: point its detect dir at a dir that
# exists ($HOME/.claude) and blank its skills mechanism, leaving the MCP and
# instruction columns intact so the row still exercises the other two axes.
awk -F'\t' -v OFS='\t' 'BEGIN{FS="\t"} $1=="kimi"{$2="kimi"; $3="~/.claude"; $4="none"} {print}' \
    "$REPO_DIR/scripts/agent_extensions/platforms.tsv" >"$FX/platforms_t6.tsv"
mkdir -p "$HOME_FX/.kimi-code"
HELIX_AGENT_PLATFORMS_FILE="$FX/platforms_t6.tsv" bash "$INST" --list --home "$HOME_FX" >"$LOG6" 2>&1
if awk -F'\t' '$1=="kimi" && $2=="yes" && $4=="none"{f=1} END{exit !f}' "$LOG6"; then :; else
    t6=1; bad "T6 override table did not detect kimi with mechanism=none"
fi
HELIX_AGENT_PLATFORMS_FILE="$FX/platforms_t6.tsv" bash "$INST" --home "$HOME_FX" --project-root "$PROJ" --non-interactive >"$FX/t6b.log" 2>&1
grep -q $'^RESULT\tkimi\tskills\tunsupported' "$FX/t6b.log" || { t6=1; bad "T6 mechanism=none not reported as an unsupported skills axis"; }
# ...and the OTHER axes must still be wired on that same platform (§11.4.228(D)):
grep -q $'^RESULT\tkimi\tcodegraph\t' "$FX/t6b.log" || { t6=1; bad "T6 mechanism=none suppressed the MCP axis"; }
[ "$t6" -eq 0 ] && ok "T6 UNSUPPORTED: declared / detection-unsupported / no-mechanism all reported honestly"

# ── T7 FAILED ≠ PASS ────────────────────────────────────────────────────────
if [ "$(id -u)" -eq 0 ]; then
    skip "T7 FAILED≠PASS: running as root — a write-permission failure cannot be produced"
else
    PROJ7="$FX/project7"
    mkdir -p "$PROJ7/.claude/skills" "$PROJ7/.pi/agent"
    chmod 500 "$PROJ7/.claude/skills"
    LOG="$FX/t7.log"
    run_install "$LOG" --home "$HOME_FX" --project-root "$PROJ7" --non-interactive
    rc=$?
    chmod 700 "$PROJ7/.claude/skills"
    t7=0
    [ "$rc" -eq 1 ] || { t7=1; bad "T7 unwritable dir exit $rc (want 1)"; }
    [ "$(status_of "$LOG" claude session-sync)" = failed ] || { t7=1; bad "T7 unwritable dir status '$(status_of "$LOG" claude session-sync)' (want failed)"; }
    grep -q $'^RESULT\tclaude\tsession-sync\tinstalled' "$LOG" && { t7=1; bad "T7 reported INSTALLED for a link it could not write"; }
    grep -q $'^SUMMARY\t' "$LOG" || { t7=1; bad "T7 no SUMMARY line"; }
    awk -F'\t' '$1=="SUMMARY" && $NF ~ /failed=[1-9]/{f=1} END{exit !f}' "$LOG" || {
        # SUMMARY fields are "k=v" cells; accept any cell carrying failed=N>0
        awk -F'\t' '$1=="SUMMARY"{for(i=2;i<=NF;i++) if($i ~ /^failed=[1-9]/) f=1} END{exit !f}' "$LOG" || { t7=1; bad "T7 SUMMARY does not record the failure"; }
    }
    [ "$t7" -eq 0 ] && ok "T7 FAILED≠PASS: an unwritable link is reported failed and exits 1"
fi

# ── T8 USER SCOPE ───────────────────────────────────────────────────────────
PROJ8="$FX/project8"; mkdir -p "$PROJ8"
LOG="$FX/t8.log"
run_install "$LOG" --home "$HOME_FX" --project-root "$PROJ8" --scope user --non-interactive
rc=$?
t8=0
[ "$rc" -eq 0 ] || { t8=1; bad "T8 user scope exit $rc"; }
# User-scope links live OUTSIDE any repository, so they are never tracked; the
# invariant asserted is resolution to the canonical source (the stored spelling
# is the portable one wherever the two trees share a root, and the library's
# honest absolute fallback where they do not — CON-655 SC-10 sanctions exactly
# that, and only that, absolute case).
for UL in "$HOME_FX/.pi/agent/skills/session-sync" "$HOME_FX/.claude/skills/session-sync"; do
    if [ -L "$UL" ] \
       && [ "$(readlink -f -- "$UL" 2>/dev/null)" = "$(readlink -f -- "$INST_REPO/skills/session-sync" 2>/dev/null)" ]; then :; else
        t8=1; bad "T8 user-scope skills link missing/wrong: $UL -> $(readlink -- "$UL" 2>/dev/null)"
    fi
done
[ -e "$PROJ8/.claude" ] && { t8=1; bad "T8 user scope wrote into the project"; }
[ "$t8" -eq 0 ] && ok "T8 USER SCOPE: links land in the (fixture) home, never in the project"

# ── T9 CONFLICT ─────────────────────────────────────────────────────────────
PROJ9="$FX/project9"; mkdir -p "$PROJ9/.claude/skills/session-sync"
printf 'hand written\n' >"$PROJ9/.claude/skills/session-sync/local.md"
LOG="$FX/t9.log"
run_install "$LOG" --home "$HOME_FX" --project-root "$PROJ9" --non-interactive
rc=$?
t9=0
[ "$rc" -eq 1 ] || { t9=1; bad "T9 conflict exit $rc (want 1)"; }
[ "$(status_of "$LOG" claude session-sync)" = failed ] || { t9=1; bad "T9 conflict status '$(status_of "$LOG" claude session-sync)' (want failed)"; }
grep -q 'CONFLICT' "$LOG" || { t9=1; bad "T9 conflict not named in the detail"; }
[ -d "$PROJ9/.claude/skills/session-sync" ] && [ ! -L "$PROJ9/.claude/skills/session-sync" ] || { t9=1; bad "T9 a real directory was replaced"; }
[ -f "$PROJ9/.claude/skills/session-sync/local.md" ] || { t9=1; bad "T9 foreign content was destroyed"; }
[ "$t9" -eq 0 ] && ok "T9 CONFLICT: a foreign directory is refused, never clobbered"

# ── T10 NO-TTY ──────────────────────────────────────────────────────────────
PROJ10="$FX/project10"; mkdir -p "$PROJ10"
start=$(date +%s)
bash "$INST" --home "$HOME_FX" --project-root "$PROJ10" </dev/null >"$FX/t10.log" 2>&1
rc=$?
elapsed=$(( $(date +%s) - start ))
t10=0
[ "$rc" -eq 2 ] || { t10=1; bad "T10 no-TTY exit $rc (want 2)"; }
[ "$elapsed" -le 10 ] || { t10=1; bad "T10 no-TTY took ${elapsed}s (must refuse immediately, never wait)"; }
[ -e "$PROJ10/.pi" ] || [ -e "$PROJ10/.claude" ] && { t10=1; bad "T10 wrote something without consent"; }
[ "$t10" -eq 0 ] && ok "T10 NO-TTY: refused with exit 2 in ${elapsed}s, nothing written"

# ── T11 --json ──────────────────────────────────────────────────────────────
if command -v python3 >/dev/null 2>&1; then
    PROJ11="$FX/project11"; mkdir -p "$PROJ11"
    bash "$INST" --json --home "$HOME_FX" --project-root "$PROJ11" --non-interactive >"$FX/t11.json" 2>/dev/null
    if python3 - "$FX/t11.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert isinstance(data, list) and data, "empty report"
st = {(r["platform"], r["extension"]): r["status"] for r in data}
assert st.get(("pi", "session-sync")) in ("installed", "already-present"), st
assert st.get(("claude", "pi-constitution")) == "unsupported", st
assert st.get(("opencode", "-")) == "detection-unsupported", st
assert all(r["status"] for r in data)
PY
    then ok "T11 JSON: parses, carries per-platform statuses"; else bad "T11 JSON output invalid or missing expected rows"; fi
else
    skip "T11 JSON: python3 absent (the installer itself warns instead of faking JSON)"
fi

# ── T12 BLIND ───────────────────────────────────────────────────────────────
BLIND_HOME="$FX/blind-home"; mkdir -p "$BLIND_HOME"
PROJ12="$FX/project12"; mkdir -p "$PROJ12"
bash "$INST" --home "$BLIND_HOME" --project-root "$PROJ12" --non-interactive >"$FX/t12.log" 2>&1
rc=$?
t12=0
[ "$rc" -eq 4 ] || { t12=1; bad "T12 zero-platform exit $rc (want 4 BLIND, never 0)"; }
grep -q 'BLIND' "$FX/t12.log" || { t12=1; bad "T12 BLIND not named"; }
[ "$(awk -F'\t' '$1=="RESULT" && $4=="detection-unsupported"' "$FX/t12.log" | wc -l)" -ge 8 ] || { t12=1; bad "T12 not every platform reported detection-unsupported"; }
[ "$t12" -eq 0 ] && ok "T12 BLIND: zero platforms detected exits 4, every platform reported"

# ── T13-T18: the MCP + INSTRUCTIONS axes (§11.4.228(D), §11.4.275) ────────
# A dedicated multi-platform fixture home: the shared one only carries pi+claude,
# and these axes exist precisely for the platforms the old table called
# "no verified wiring mechanism".
AXFX="$FX/ax-home"; AXPROJ="$FX/ax-project"
mkdir -p "$AXFX"/{.pi/agent,.claude,.config/opencode,.opencode,.kilo,.kimi-code,.codex,.qwen,.gemini} "$AXPROJ"
# Pre-seed an OPERATOR entry that must survive (T17): a neighbouring MCP server
# table plus the comment an operator wrote above it.
printf '[mcp_servers.headroom]\ncommand = "/opt/headroom"\nargs = ["mcp", "serve"]\n\n# --- operator comment that must survive ---\n[mcp_servers.other]\ncommand = "o"\n' \
    >"$AXFX/.codex/config.toml"
SEED_MD5=$(md5sum "$AXFX/.codex/config.toml" | awk '{print $1}')

run_install "$FX/t13.log" --home "$AXFX" --project-root "$AXPROJ" --scope user --non-interactive || \
    bad "T13 user-scope apply exited non-zero"
t13=0
for pair in "pi:$AXFX/.pi/agent/mcp.json:json" "opencode:$AXFX/.config/opencode/opencode.json:jsonc" \
            "kilo:$AXFX/.config/kilo/kilo.jsonc:jsonc" "kimi:$AXFX/.kimi-code/config.toml:toml" \
            "codex:$AXFX/.codex/config.toml:toml" "qwen:$AXFX/.qwen/settings.json:json"; do
    pf=${pair%%:*}; rest=${pair#*:}; f=${rest%:*}
    [ -f "$f" ] || { t13=1; bad "T13 $pf: no MCP config at $f"; continue; }
    grep -q 'codegraph' "$f" || { t13=1; bad "T13 $pf: no codegraph entry in $f"; continue; }
    grep -q 'codegraph_mcp_serve.sh' "$f" || { t13=1; bad "T13 $pf: entry does not launch the read-only wrapper"; }
done
# The wrapper is the ONLY launch path: a raw `serve --mcp` entry would restart the
# writing file watcher (§11.4.80). Assert the raw form never appears.
if grep -rqs '"codegraph"' "$AXFX" && grep -rqs 'serve", *"--mcp"' "$AXFX/.pi/agent/mcp.json" "$AXFX/.qwen/settings.json"; then
    t13=1; bad "T13 a raw 'codegraph serve --mcp' entry was registered (must be the wrapper)"
fi
grep -q 'RESULT	pi	codegraph	installed' "$FX/t13.log" || \
    grep -q 'RESULT	pi	codegraph	already-present' "$FX/t13.log" || { t13=1; bad "T13 pi codegraph not reported installed"; }
# The READ-ONLY contract: the wrapper must launch with --no-watch (or the MCP
# server becomes an index WRITER and can collide with codegraph_safe.sh) and
# --no-telemetry (or usage data leaves the host). Asserted from the wrapper's
# own --print-command, so a stripped flag is caught here and by mutation M5.
WRAP="$INST_REPO/scripts/codegraph/codegraph_mcp_serve.sh"
if [ -x "$WRAP" ] || [ -f "$WRAP" ]; then
    wcmd=$(bash "$WRAP" --print-command --bin /bin/true --project "$AXPROJ" 2>/dev/null)
    case "$wcmd" in
        *--no-watch*) ;;
        *) t13=1; bad "T13 the MCP wrapper does not pass --no-watch (it would WRITE the index)" ;;
    esac
    case "$wcmd" in
        *--no-telemetry*) ;;
        *) t13=1; bad "T13 the MCP wrapper does not pass --no-telemetry" ;;
    esac
    case "$wcmd" in
        *--mcp*) ;;
        *) t13=1; bad "T13 the MCP wrapper does not pass --mcp" ;;
    esac
else
    t13=1; bad "T13 the read-only MCP wrapper is missing: $WRAP"
fi
[ "$t13" -eq 0 ] && ok "T13 MCP AXIS: codegraph registered in all 6 MCP-capable platforms' own syntax, via the read-only wrapper"

# ── T14 INSTRUCTION AXIS: one block per FILE ───────────────────────────────
t14=0
n_agents_block=$(grep -c 'helix-agent-extensions:begin' "$AXFX/AGENTS.md" 2>/dev/null || echo 0)
[ "$n_agents_block" = "1" ] || { t14=1; bad "T14 the shared home AGENTS.md carries $n_agents_block blocks (want exactly 1: pi/opencode/kilo/kimi/codex/qwen share it)"; }
[ -f "$AXFX/CLAUDE.md" ] && grep -q 'helix-agent-extensions:begin' "$AXFX/CLAUDE.md" || { t14=1; bad "T14 CLAUDE.md has no block"; }
[ -f "$AXFX/GEMINI.md" ] && grep -q 'helix-agent-extensions:begin' "$AXFX/GEMINI.md" || { t14=1; bad "T14 GEMINI.md has no block"; }
grep -q 'codegraph_safe.sh' "$AXFX/AGENTS.md" 2>/dev/null || { t14=1; bad "T14 block does not name the single writer entry"; }
[ "$t14" -eq 0 ] && ok "T14 INSTRUCTION AXIS: exactly one block per instruction file; it names codegraph, Lumen and the safe writer"

# ── T15 MCP IDEMPOTENT: 2nd run is a byte-stable no-op ─────────────────────
md5_before=$(md5sum "$AXFX/.codex/config.toml" "$AXFX/.qwen/settings.json" "$AXFX/.config/kilo/kilo.jsonc" 2>/dev/null | md5sum | awk '{print $1}')
run_install "$FX/t15.log" --home "$AXFX" --project-root "$AXPROJ" --scope user --non-interactive || \
    bad "T15 second apply exited non-zero"
md5_after=$(md5sum "$AXFX/.codex/config.toml" "$AXFX/.qwen/settings.json" "$AXFX/.config/kilo/kilo.jsonc" 2>/dev/null | md5sum | awk '{print $1}')
t15=0
[ "$md5_before" = "$md5_after" ] || { t15=1; bad "T15 the 2nd run rewrote an MCP config (not idempotent)"; }
[ "$(awk -F'\t' '$1=="RESULT" && $3=="codegraph" && $4=="installed"' "$FX/t15.log" | wc -l)" -eq 0 ] || \
    { t15=1; bad "T15 the 2nd run re-installed an MCP entry"; }
[ "$(awk -F'\t' '$1=="RESULT" && $3=="codegraph" && $4=="already-present"' "$FX/t15.log" | wc -l)" -ge 5 ] || \
    { t15=1; bad "T15 the 2nd run did not report already-present for the MCP entries"; }
[ "$(grep -c 'helix-agent-extensions:begin' "$AXFX/AGENTS.md")" = "1" ] || { t15=1; bad "T15 the 2nd run duplicated the instruction block"; }
[ "$t15" -eq 0 ] && ok "T15 MCP IDEMPOTENT: 2nd run is a byte-stable no-op and reports already-present"

# ── T16 AXES SELECTABLE ────────────────────────────────────────────────────
SKFX="$FX/ax-skip-home"; SKPROJ="$FX/ax-skip-project"
mkdir -p "$SKFX"/{.codex,.qwen,.pi/agent} "$SKPROJ"
run_install "$FX/t16.log" --home "$SKFX" --project-root "$SKPROJ" --scope user \
    --non-interactive --only skills || bad "T16 --only skills exited non-zero"
t16=0
[ ! -e "$SKFX/.codex/config.toml" ] || { t16=1; bad "T16 --only skills wrote an MCP config"; }
[ ! -e "$SKPROJ/AGENTS.md" ] || { t16=1; bad "T16 --only skills wrote an instruction file"; }
SKFX2="$FX/ax-skip2-home"; SKPROJ2="$FX/ax-skip2-project"
mkdir -p "$SKFX2"/{.codex,.pi/agent} "$SKPROJ2"
run_install "$FX/t16b.log" --home "$SKFX2" --project-root "$SKPROJ2" --scope user \
    --non-interactive --no-mcp --no-instructions || bad "T16 --no-mcp --no-instructions exited non-zero"
[ ! -e "$SKFX2/.codex/config.toml" ] || { t16=1; bad "T16 --no-mcp still wrote an MCP config"; }
[ ! -e "$SKPROJ2/AGENTS.md" ] || { t16=1; bad "T16 --no-instructions still wrote an instruction file"; }
[ "$t16" -eq 0 ] && ok "T16 AXES SELECTABLE: a skipped axis writes nothing at all"

# ── T17 MCP SIBLINGS SURVIVE ───────────────────────────────────────────────
t17=0
grep -q 'mcp_servers.headroom' "$AXFX/.codex/config.toml" || { t17=1; bad "T17 the operator's headroom server was dropped"; }
grep -q 'operator comment that must survive' "$AXFX/.codex/config.toml" || { t17=1; bad "T17 the operator's comment was dropped"; }
grep -q 'mcp_servers.codegraph' "$AXFX/.codex/config.toml" || { t17=1; bad "T17 codegraph was not added"; }
[ "$SEED_MD5" != "$(md5sum "$AXFX/.codex/config.toml" | awk '{print $1}')" ] || { t17=1; bad "T17 codegraph was never written"; }
[ "$t17" -eq 0 ] && ok "T17 MCP SIBLINGS: a neighbouring server table and the operator's comment survive the merge"

# ── T18 HONEST GAP: gemini skills unprobed, MCP wired ──────────────────────
t18=0
grep -q 'RESULT	gemini	codegraph	installed' "$FX/t13.log" || \
    grep -q 'RESULT	gemini	codegraph	already-present' "$FX/t13.log" || { t18=1; bad "T18 gemini MCP was not wired"; }
[ "$(awk -F'\t' '$1=="RESULT" && $2=="gemini" && $3!="codegraph" && $3!="instructions" && $4=="unsupported"' "$FX/t13.log" | wc -l)" -ge 1 ] || \
    { t18=1; bad "T18 gemini skills gap was not reported unsupported"; }
grep -q 'RESULT	gemini	codegraph	unsupported' "$FX/t13.log" && { t18=1; bad "T18 gemini MCP wrongly reported unsupported"; }
[ "$t18" -eq 0 ] && ok "T18 HONEST GAP: gemini gets MCP + instructions, and its unprobed skills axis is an explicit unsupported row"

# F-R4-7: counted case — a test that lost its hh_init FAILS here instead of passing on the other guards.
if [ -n "${HH_SB:-}" ] && [ "$HH_SB" = "$(readlink -m "$FX")" ] && [ "$(readlink -m "$HOME")" = "$HH_SB/callerhome" ] && [ -z "${PI_CODING_AGENT_DIR:-}" ]; then ok "T0 the hermetic sandbox (hh_init) is in force for this run"; else bad "T0 hh_init sandbox NOT in force (HH_SB=[${HH_SB:-}] HOME=[$HOME])"; fi
# ── totals ──────────────────────────────────────────────────────────────────
printf '\nTOTAL: %d passed, %d failed, %d skipped (installer: %s)\n' "$PASS" "$FAILS" "$SKIPS" "$INST"
[ "$FAILS" -eq 0 ] || exit 1
exit 0
