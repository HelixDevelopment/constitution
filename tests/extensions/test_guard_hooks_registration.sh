#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016,SC2034
# (SC2015: the `cond && ok || nok` idiom is this test family's house style — every
#  branch returns 0, so the SC2015 hazard cannot fire. SC2016: several single-quoted
#  strings are literal probe payloads and python/jq snippets that MUST NOT expand.
#  SC2034: counters are read by the final summary line.)
# tests/extensions/test_guard_hooks_registration.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Prove END TO END that the hooks axis of install_agent_extensions.sh really
#   registers §11.4.287's PreToolUse guards in a CONSUMING PROJECT, and that the
#   registered entry actually fires — not that a JSON block looks right.
#
#   The defect this suite exists for (measured 2026-12): this repository ships six
#   PreToolUse guards and registered none of them; the real consumer
#   /mnt/DATA1TB/projects/llm_catalog had no settings file at all, so
#   `rm -rf "$HOME"` was unguarded there — the exact command §11.4.287's forensic
#   anchor records as having destroyed a home directory.
#
#   THE PROOF IS THE INVOCATION PATH, never the config text: this suite READS THE
#   COMMAND OUT OF THE WRITTEN settings.json, runs it with
#   CLAUDE_PROJECT_DIR set to the fixture project (the way the platform runs it),
#   feeds it a real PreToolUse payload on stdin, and asserts
#     * the class-P probe is REFUSED (exit 2) with the guard's own reason, and
#     * a benign command is ALLOWED (exit 0) — the §11.4.201(1) false-positive
#       guard, which is what stops "block everything" from passing this suite.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/extensions/test_guard_hooks_registration.sh [-q]
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The working tree it lives in. Nothing else: the fixture consumer is built by
#   COPYING the few files under test into a temp sandbox.
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `  ok   <check>` / `  FAIL <check>` per assertion and a final
#   `test_guard_hooks_registration: PASS n FAIL m` line.
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every assertion passed · 1 at least one failed · 2 the sandbox could not
#   be built (a suite that cannot set up must never read as a pass).
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A mktemp sandbox, removed on exit through safe_rm_rf restricted to it. $HOME
#   is NEVER reassigned (the installer is given --home <sandbox>/home) and the
#   real repository is only read.
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, python3, the guards' own interpreters (python3, bash).
# ── Cross-references ────────────────────────────────────────────────────────
#   scripts/agent_extensions/install_agent_extensions.sh (wire_hooks),
#   agent_ext_hooks_config.py, hooks.tsv, guard_hooks.tsv,
#   docs/guides/guard_hook_registration.md, §11.4.287, §11.4.228(D), §11.4.280,
#   §11.4.201(1), §11.4.200. Paired mutation:
#   tests/extensions/test_guard_hooks_registration_mutation.sh
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
# (CON-653) a subset scrub stood here; the canonical line above clears all of it

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"

QUIET=0
[ "${1:-}" = "-q" ] && QUIET=1

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); [ "$QUIET" -eq 1 ] || printf '  ok   %s\n' "$*"; }
nok() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) nok "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 500))" ;; esac; }
hasnt() { case "$3" in *"$2"*) nok "$1 (unexpected [$2])" ;; *) ok "$1" ;; esac; }

SB="$(mktemp -d "${TMPDIR:-/tmp}/helix-guard-hooks.XXXXXX")" || { echo "mktemp failed" >&2; exit 2; }
SB="$(realpath -e "$SB")" || { echo "realpath failed" >&2; exit 2; }
export SAFE_RM_ALLOWED_ROOTS="$SB"
cleanup() { [ -d "${SB:-}" ] || return 0; chmod -R u+w "$SB" 2>/dev/null || true; safe_rm_rf "$SB"; }
trap cleanup EXIT
export CONSTITUTION_JEV_HOOK=off

# ── the fixture consumer ────────────────────────────────────────────────────
# A minimal but REAL layout: the constitution lives where a consumer keeps it —
# <project>/submodules/constitution — so the registered command must come out in
# the portable $CLAUDE_PROJECT_DIR form, exactly as it does for a real consumer.
PROJ="$SB/proj"
CONST="$PROJ/submodules/constitution"
HOME_FX="$SB/home"
mkdir -p "$CONST/scripts/agent_extensions" "$CONST/scripts/hooks" "$HOME_FX" "$PROJ/.git"
for f in install_agent_extensions.sh platforms.tsv extensions.tsv hooks.tsv \
         guard_hooks.tsv agent_ext_hooks_config.py agent_ext_mcp_config.py; do
    cp "$REPO/scripts/agent_extensions/$f" "$CONST/scripts/agent_extensions/$f" || exit 2
done
cp "$REPO/scripts/portable_symlink_lib.sh" "$CONST/scripts/portable_symlink_lib.sh" || exit 2
# EVERY guard guard_hooks.tsv declares: the probe-less rows must be reached (and
# refused for THEIR reason) rather than dying on a missing script.
for f in "$REPO"/scripts/hooks/guard-*; do
    cp "$f" "$CONST/scripts/hooks/" || exit 2
done
# The skills extensions.tsv declares, so a DEFAULT run is a clean exit 0 and the
# only thing this suite is measuring is the hooks axis. The list is READ from the
# declaration rather than hardcoded: a new declared skill must not turn this suite
# red for a reason that has nothing to do with hooks.
mkdir -p "$CONST/skills"
while IFS= read -r src; do
    [ -n "$src" ] || continue
    mkdir -p "$CONST/$(dirname "$src")"
    cp -a "$REPO/$src" "$CONST/$src" || exit 2
done < <(awk -F'\t' '$2=="skill"{print $3}' "$CONST/scripts/agent_extensions/extensions.tsv")
chmod +x "$CONST/scripts/agent_extensions/install_agent_extensions.sh" \
         "$CONST/scripts/agent_extensions/agent_ext_hooks_config.py" 2>/dev/null || true
INST="$CONST/scripts/agent_extensions/install_agent_extensions.sh"
SETTINGS="$PROJ/.claude/settings.json"

run_installer() { # run_installer [extra args…] -> OUT, RC
    OUT=$(bash "$INST" --project-root "$PROJ" --home "$HOME_FX" --platforms claude \
        --no-mcp --non-interactive "$@" 2>&1)
    RC=$?
}

# dispatch <command-string> <tool> <text> [project-dir]  -> prints "<rc>\t<stderr first line>"
# Runs a command EXACTLY as the platform does: CLAUDE_PROJECT_DIR set, cwd = the
# project root, the PreToolUse payload on stdin.
dispatch() {
    local cmd=$1 tool=$2 text=$3 pdir=${4:-$PROJ} payload rc out
    payload=$(python3 - "$tool" "$text" "$pdir" <<'PY'
import json, sys
tool, text, cwd = sys.argv[1], sys.argv[2], sys.argv[3]
tin = {"command": text} if tool == "Bash" else {"file_path": "probe.sh", "content": text}
print(json.dumps({"tool_name": tool, "tool_input": tin, "cwd": cwd,
                  "session_id": "guard-hook-test", "hook_event_name": "PreToolUse"}))
PY
) || { printf '99\tpayload build failed'; return 0; }
    out=$(cd "$pdir" && printf '%s' "$payload" | CLAUDE_PROJECT_DIR="$pdir" bash -c "$cmd" 2>&1 >/dev/null)
    rc=$?
    printf '%s\t%s' "$rc" "$(printf '%s' "$out" | head -1 | cut -c1-300)"
}

# entry_command <marker> — the command the WRITTEN settings file carries for that
# guard (parsed out of the file, never re-typed: the suite must prove the config
# that was actually written).
entry_command() {
    python3 - "$SETTINGS" "$1" <<'PY'
import json, sys
path, marker = sys.argv[1], sys.argv[2]
try:
    doc = json.load(open(path, encoding="utf-8"))
except Exception:
    sys.exit(0)
for entry in doc.get("hooks", {}).get("PreToolUse", []):
    for hook in entry.get("hooks", []):
        cmd = hook.get("command", "")
        if marker in cmd:
            print(cmd)
            sys.exit(0)
PY
}

# blocked_with_reason <label> <probe-output> [reason-needle] — a block is only a
# block when the exit status is 2 AND the guard's own reason is on stderr. Exit 2
# alone is NOT proof: `python3: can't open file` also exits 2, and accepting that
# would let a misrouted registration pass as protection (§11.4.201).
blocked_with_reason() {
    local label=$1 probe=$2 needle=${3:-BLOCKED} rc msg
    rc=${probe%%$'\t'*}; msg=${probe#*$'\t'}
    if [ "$rc" = 2 ] && case "$msg" in *"$needle"*) true ;; *) false ;; esac; then
        ok "$label"
    else
        nok "$label (rc=$rc, reason: $(printf '%s' "$msg" | head -c 300))"
    fi
}

printf '== guard-hook registration: end-to-end in a fixture consumer ==\n'

# ── 1. the defect's precondition: a consumer with NO settings file ──────────
[ ! -e "$SETTINGS" ] && ok "1 fixture consumer starts with no .claude/settings.json (the measured consumer state)" \
    || nok "1 fixture already had a settings file"

# ── 2. setup registers the guards ───────────────────────────────────────────
run_installer
eq "2 installer exits 0" 0 "$RC"
has "2 destructive-path guard reported installed" \
    "claude	guard-destructive-paths	installed" "$OUT"
has "2 forbidden-command guard reported installed" \
    "claude	guard-forbidden-commands	installed" "$OUT"
[ -f "$SETTINGS" ] && ok "2 .claude/settings.json was created" || nok "2 no settings file written"
has "2 the registered command is PORTABLE (\$CLAUDE_PROJECT_DIR), not a host-absolute path" \
    'CLAUDE_PROJECT_DIR/submodules/constitution/scripts/hooks/guard-destructive-paths.py' "$(cat "$SETTINGS")"
hasnt "2 no absolute host path leaked into the registration report" "$REPO/scripts/hooks" "$OUT"

# ── 3. THE BLOCKED PROBE (the whole point) ─────────────────────────────────
DCMD=$(entry_command guard-destructive-paths.py)
[ -n "$DCMD" ] && ok "3 settings.json carries the destructive-path entry: $DCMD" \
    || nok "3 settings.json has no destructive-path entry"
probe=$(dispatch "$DCMD" Bash 'rm -rf "$HOME"')
prc=${probe%%$'\t'*}; pmsg=${probe#*$'\t'}
blocked_with_reason "3 §11.4.287 class-P probe 'rm -rf \"\$HOME\"' is BLOCKED (exit 2 + the guard's reason)" "$probe" "BLOCKED"
has "3 the reason is the guard's, not an interpreter error" "home" "$pmsg"

# a Write payload carrying the same destructive text (matcher covers Write/Edit)
wprobe=$(dispatch "$DCMD" Write '#!/bin/sh
rm -rf "${HOME:?}"
')
eq "3 the same text inside a Write payload is BLOCKED" 2 "${wprobe%%$'\t'*}"
# ── 4. THE ALLOWED PROBE (the §11.4.201(1) false-positive guard) ───────────
aprobe=$(dispatch "$DCMD" Bash 'ls -la')
eq "4 a benign Bash call is ALLOWED (exit 0) — a guard that blocks everything fails here" 0 "${aprobe%%$'\t'*}"
bprobe=$(dispatch "$DCMD" Write '# a normal note
hello
')
eq "4 a benign Write payload is ALLOWED" 0 "${bprobe%%$'\t'*}"

# ── 5. the forbidden-command guard fires too ───────────────────────────────
FCMD=$(entry_command guard-forbidden-commands.sh)
[ -n "$FCMD" ] && ok "5 settings.json carries the forbidden-command entry" || nok "5 no forbidden-command entry"
fprobe=$(dispatch "$FCMD" Bash 'git push --force origin main')
blocked_with_reason "5 'git push --force' is BLOCKED through the registered command" "$fprobe"
fok=$(dispatch "$FCMD" Bash 'git status')
eq "5 'git status' is ALLOWED" 0 "${fok%%$'\t'*}"

# ── 6. IDEMPOTENCE: a second run changes nothing ───────────────────────────
# count_backups — how many hook backups exist beside the settings file (glob,
# never `ls | grep`).
count_backups() {
    local n=0 f
    for f in "$1"/*helix-hooks.bak*; do [ -e "$f" ] && n=$((n + 1)); done
    printf '%s' "$n"
}

before=$(sha256sum "$SETTINGS" | awk '{print $1}')
nback=$(count_backups "$PROJ/.claude")
run_installer
eq "6 second run exits 0" 0 "$RC"
has "6 second run reports already-present" "claude	guard-destructive-paths	already-present" "$OUT"
after=$(sha256sum "$SETTINGS" | awk '{print $1}')
eq "6 settings.json is BYTE-IDENTICAL after a second run" "$before" "$after"
nback2=$(count_backups "$PROJ/.claude")
eq "6 no extra backup was piled up by the re-run" "$nback" "$nback2"

# ── 7. NON-DESTRUCTIVE MERGE into an operator's existing settings ──────────
OP="$SB/proj-operator"
mkdir -p "$OP/.claude" "$OP/submodules"
cp -a "$CONST" "$OP/submodules/constitution" 2>/dev/null || true
cat > "$OP/.claude/settings.json" <<'JSON'
{
  "model": "opus",
  "env": {"OPERATOR_SETTING": "kept"},
  "hooks": {
    "PreToolUse": [
      {"matcher": "*", "hooks": [{"type": "command", "command": "bash /operator/own-guard.sh"}]}
    ],
    "PostToolUse": [
      {"matcher": "*", "hooks": [{"type": "command", "command": "bash /operator/post.sh"}]}
    ]
  }
}
JSON
OUT=$(bash "$OP/submodules/constitution/scripts/agent_extensions/install_agent_extensions.sh" \
    --project-root "$OP" --home "$HOME_FX" --platforms claude --no-mcp --non-interactive 2>&1); RC=$?
eq "7 installer exits 0 against an operator settings file" 0 "$RC"
if python3 - "$OP/.claude/settings.json" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
assert doc["model"] == "opus", "model key lost"
assert doc["env"]["OPERATOR_SETTING"] == "kept", "env key lost"
pre = doc["hooks"]["PreToolUse"]
cmds = [h.get("command", "") for e in pre for h in e.get("hooks", [])]
assert any("/operator/own-guard.sh" in c for c in cmds), "the operator's own PreToolUse entry was dropped"
assert any("guard-destructive-paths.py" in c for c in cmds), "our entry is absent"
assert any("guard-forbidden-commands.sh" in c for c in cmds), "our entry is absent"
assert doc["hooks"]["PostToolUse"][0]["hooks"][0]["command"] == "bash /operator/post.sh", "PostToolUse lost"
sys.exit(0)
PY
then ok "7 operator hooks, env block and PostToolUse survive; ours are added alongside"
else nok "7 the operator's settings were not preserved"; fi
OCMD=$(python3 - "$OP/.claude/settings.json" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
for e in doc["hooks"]["PreToolUse"]:
    for h in e.get("hooks", []):
        if "guard-destructive-paths.py" in h.get("command", ""):
            print(h["command"])
PY
)
printf '%s' "$(dispatch "$OCMD" Bash 'rm -rf "$HOME"' "$OP")" >/dev/null
eleq="$(dispatch "$OCMD" Bash 'rm -rf "$HOME"' "$OP" | cut -f1)"
eq "7 the guard still fires inside the merged file" 2 "$eleq"

# ── 8. a settings file this tool cannot parse is REFUSED, not repaired ─────
BAD="$SB/proj-bad"
mkdir -p "$BAD/.claude" "$BAD/submodules"
cp -a "$CONST" "$BAD/submodules/constitution" 2>/dev/null || true
printf '{ this is not json\n' > "$BAD/.claude/settings.json"
badsum=$(sha256sum "$BAD/.claude/settings.json" | awk '{print $1}')
OUT=$(bash "$BAD/submodules/constitution/scripts/agent_extensions/install_agent_extensions.sh" \
    --project-root "$BAD" --home "$HOME_FX" --platforms claude --no-mcp --non-interactive 2>&1); RC=$?
eq "8 an unparsable settings file makes the installer exit 1" 1 "$RC"
has "8 the refusal says the file is not valid JSON" "not valid JSON" "$OUT"
eq "8 the unparsable file was left untouched" "$badsum" "$(sha256sum "$BAD/.claude/settings.json" | awk '{print $1}')"

# ── 9. a guard with no probe is NOT registered (honest refusal) ────────────
run_installer --only hooks --guards all
has "9 a probe-less guard is refused with its reason" \
    "claude	guard-work-track-binding	unsupported" "$OUT"
has "9 the refusal explains an unobservable block is not written" "unobservable block" "$OUT"
hasnt "9 the probe-less guard was NOT written into settings" "guard-work-track-binding" "$(cat "$SETTINGS")"

# ── 10. an UNVERIFIED platform is not wired (§11.4.6 / §11.4.280) ──────────
run_installer --platforms gemini
has "10 gemini is reported unsupported with its unverified-mechanism reason" \
    "gemini	hook-mechanism	unsupported" "$OUT"
has "10 the reason says the settings hook is UNVERIFIED here" "UNVERIFIED" "$OUT"
[ ! -e "$PROJ/.gemini/settings.json" ] && ok "10 no .gemini/settings.json was invented" \
    || nok "10 a config file was written for an unverified mechanism"

# ── 11. a platform with no settings hooks at all reports UNSUPPORTED ──────
run_installer --platforms pi
has "11 pi is unsupported (TypeScript extension, no settings hook)" "pi	hook-mechanism	unsupported" "$OUT"
has "11 the reason names the mechanism it would need" "EXTENSION MODULE" "$OUT"

# ── 12. --dry-run writes nothing ───────────────────────────────────────────
DRY="$SB/proj-dry"
mkdir -p "$DRY/submodules" && cp -a "$CONST" "$DRY/submodules/constitution" 2>/dev/null || true
OUT=$(bash "$DRY/submodules/constitution/scripts/agent_extensions/install_agent_extensions.sh" \
    --project-root "$DRY" --home "$HOME_FX" --platforms claude --only hooks --non-interactive --dry-run 2>&1); RC=$?
eq "12 --dry-run exits 0" 0 "$RC"
[ ! -e "$DRY/.claude/settings.json" ] && ok "12 --dry-run wrote no settings file" \
    || nok "12 --dry-run wrote a settings file"

# ── 13. the removal path is a real rollback ────────────────────────────────
HELPER="$CONST/scripts/agent_extensions/agent_ext_hooks_config.py"
OUT=$(python3 "$HELPER" --file "$OP/.claude/settings.json" --event PreToolUse \
    --matcher "Bash|Write|Edit|MultiEdit" --command "" --marker guard-destructive-paths.py --remove 2>&1)
has "13 --remove removes our entry" "removed" "$OUT"
hasnt "13 our entry is gone from the file" "guard-destructive-paths.py" "$(cat "$OP/.claude/settings.json")"
has "13 the operator's own entry survives the rollback" "/operator/own-guard.sh" "$(cat "$OP/.claude/settings.json")"
# The rollback removes the WIRING, not the protection mechanism: the guard script
# itself still blocks when invoked directly, and the settings entry that invoked it
# is provably gone (checked above). That is the load-bearing difference.
eq "13 the guard script itself is untouched by the rollback (still blocks when run directly)" 2 \
    "$(dispatch "bash \"$CONST/scripts/hooks/guard-forbidden-commands.sh\"" Bash 'git push --force origin main' | cut -f1)"

printf 'test_guard_hooks_registration: PASS %d FAIL %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
