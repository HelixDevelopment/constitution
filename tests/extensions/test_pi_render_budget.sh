#!/usr/bin/env bash
# tests/extensions/test_pi_render_budget.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Proof for the Pi render-budget seam (§11.4.304):
#   scripts/agent_extensions/apply_pi_render_budget.sh (the policy) delegating to
#   scripts/agent_extensions/tune_pi_render_budget.sh (the mechanism), and the two
#   call sites that make it AUTOMATIC (scripts/setup.sh §2e, scripts/update.sh
#   step 8). Before this seam existed the tuner existed and NOTHING ran it, so the
#   measured cost (pi CPU 95% -> 38% once applied) returned silently on every host
#   (§11.4.205).
#
#   The invariants under test are exactly the ones the seam claims:
#     T1  apply writes the two keys (hideThinkingBlock=true, compaction.enabled=true)
#     T2  EVERY unrelated key survives, including a nested object, an array and a
#         sibling key inside `compaction` (the tuner adds `enabled`, it does not
#         rebuild `compaction`)
#     T3  a SECOND run is an exit-0 no-op and leaves the file BYTE-IDENTICAL
#         (idempotent — requirement (a))
#     T4  a backup is written ONCE, and it holds the ORIGINAL bytes
#     T5  PI_RENDER_BUDGET=off is a NO-OP: exit 0, nothing written, settings
#         byte-identical (requirement (b))
#     T6  PI_RENDER_BUDGET=false and =0 are the same opt-out
#     T7  an UNRECOGNISED mode is REFUSED: nothing written, exit 3 — a typo must
#         neither disable a measured CPU safeguard silently nor write
#     T8  a MALFORMED settings file is REFUSED, never overwritten (requirement (c)):
#         exit 3, byte-identical, and NO backup is left behind
#     T9  dry-run / check writes NOTHING and reports what it WOULD set
#     T10 NO settings file is an honest SKIP (exit 0) that CREATES nothing — the
#         normal state of a host that does not run Pi, and never a PASS
#     T11 with PI_SETTINGS unset the tuner's default path is used (~/.pi/... under
#         a FIXTURE home — the real home is never read or written)
#     T12 BOTH call sites invoke the policy (the wiring exists at all)
#     T13 at both call sites a failure is CAPTURED (`|| rc=$?`), not propagated, so
#         a settings write can never break setup or an update
#     T14 all four scripts parse (`bash -n`)
#
# ── Method (§11.4.289 evidence class, stated honestly) ──────────────────────
#   The SUBJECT is real: the real policy script and the real tuner run every case,
#   against REAL settings files in an explicit `mktemp -d` sandbox (§11.4.287).
#   HOME is a FIXTURE under that sandbox (created explicitly, asserted non-empty and
#   inside the sandbox before use) and PI_SETTINGS always points inside it, so the
#   operator's ~/.pi is never read for a write and never written.
#
#   T12-T13 are STATIC assertions about the two call sites, and that limit is stated
#   rather than hidden: running scripts/setup.sh or scripts/update.sh end-to-end
#   would rewrite git hooks, wire every detected agent platform and touch the
#   network, which no unit-class test may do. What T13 proves is the SHAPE that
#   makes the call non-fatal (the exit status is captured, and the same block has
#   no `exit`); the runtime behaviour of a failing tuner IS proven live — by T8,
#   which drives the real refusal path through the real policy script.
#
# ── Safety ───────────────────────────────────────────────────────────────────
#   No network, no ~/.pi / ~/.claude / ~/.config write, no repository write. Every
#   destructive path is ${VAR:?}-guarded and confined to $SB.

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
export CONSTITUTION_JEV_HOOK=off

T_NAME=test_pi_render_budget
T_PASS=0
T_FAIL=0
ok()  { T_PASS=$((T_PASS + 1)); printf '  ok   %s\n' "$*"; }
nok() { T_FAIL=$((T_FAIL + 1)); printf '  FAIL %s\n' "$*"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) nok "$1 (missing [$2] in: $(printf '%s' "$3" | head -c 300))" ;; esac; }
finish() { printf '%s: PASS %d FAIL %d\n' "$T_NAME" "$T_PASS" "$T_FAIL"; [ "$T_FAIL" -eq 0 ]; }

SB=$(mktemp -d "${TMPDIR:-/tmp}/con304-pirender.XXXXXX") || exit 2
export SAFE_RM_ALLOWED_ROOTS="$SB"
cleanup() {
    case "$SB" in
        "${TMPDIR:-/tmp}"/con304-pirender.*) rm -rf -- "${SB:?}" ;;
        *) printf 'refusing to remove unexpected sandbox %s\n' "$SB" >&2 ;;
    esac
}
trap cleanup EXIT INT TERM

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$HERE/../.." && pwd -P) || exit 2
POLICY=${CONSTITUTION_PI_RB_POLICY:-$ROOT/scripts/agent_extensions/apply_pi_render_budget.sh}
TUNER=${CONSTITUTION_PI_RB_TUNER:-$ROOT/scripts/agent_extensions/tune_pi_render_budget.sh}
SETUP=$ROOT/scripts/setup.sh
UPDATE=$ROOT/scripts/update.sh
for f in "$POLICY" "$TUNER" "$SETUP" "$UPDATE"; do
    [ -f "$f" ] || { printf 'missing input: %s\n' "$f" >&2; exit 2; }
done

# ── fixture HOME (§11.4.287(C)(3)): explicit root, asserted non-empty, inside $SB
FAKE_HOME=$SB/home
mkdir -p "$FAKE_HOME" || exit 2
case "$FAKE_HOME" in
    "$SB"/*) : ;;
    *) printf 'refusing a fixture home outside the sandbox: %s\n' "$FAKE_HOME" >&2; exit 2 ;;
esac
[ -n "$FAKE_HOME" ] || { printf 'refusing an empty fixture home\n' >&2; exit 2; }
export HOME=$FAKE_HOME
unset PI_SETTINGS
unset PI_RENDER_BUDGET

sha() { sha256sum "$1" | cut -d' ' -f1; }
jget() { python3 - "$1" "$2" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
cur = doc
for k in sys.argv[2].split("."):
    if not isinstance(cur, dict) or k not in cur:
        print("<absent>"); raise SystemExit(0)
    cur = cur[k]
print(json.dumps(cur, sort_keys=True))
PY
}

# A settings fixture with the shapes a clobber would destroy: unrelated top-level
# keys, an array, a nested object with a nested array and a bool, and a sibling key
# INSIDE the same `compaction` object the tuner edits.
mkfix() {
    cat > "$1" <<'JSON'
{
  "theme": "dark",
  "packages": [
    "npm:@pi-plugins/no-spinner",
    "npm:pi-lens",
    "npm:@pi-plugins/keep-me"
  ],
  "editor": {
    "tabWidth": 4,
    "flags": [true, false],
    "note": "operator-owned"
  },
  "hideThinkingBlock": false,
  "compaction": {
    "enabled": false,
    "keepLines": 200
  }
}
JSON
}

# ── T1 + T2 + T4: apply, preserve every unrelated key, back up the original ──
S1=$SB/settings1.json
mkfix "$S1"
ORIG_SHA=$(sha "$S1")
rc=0; out=$(PI_SETTINGS=$S1 bash "$POLICY" 2>&1) || rc=$?
eq "T1 apply exits 0" 0 "$rc"
has "T1 verdict is APPLIED" "RENDER-BUDGET: VERDICT:APPLIED" "$out"
eq "T1 hideThinkingBlock is now true" "true" "$(jget "$S1" hideThinkingBlock)"
eq "T1 compaction.enabled is now true" "true" "$(jget "$S1" compaction.enabled)"
eq "T2 unrelated string key preserved" '"dark"' "$(jget "$S1" theme)"
eq "T2 unrelated array preserved (order and content)" \
   '["npm:@pi-plugins/no-spinner", "npm:pi-lens", "npm:@pi-plugins/keep-me"]' "$(jget "$S1" packages)"
eq "T2 nested object preserved" '{"flags": [true, false], "note": "operator-owned", "tabWidth": 4}' "$(jget "$S1" editor)"
eq "T2 sibling key inside the EDITED object preserved" "200" "$(jget "$S1" compaction.keepLines)"
eq "T2 the edited object gained only 'enabled'" '{"enabled": true, "keepLines": 200}' "$(jget "$S1" compaction)"
if [ -f "$S1.bak-renderbudget" ]; then
    ok "T4 a backup was written beside the settings file"
    eq "T4 the backup holds the ORIGINAL bytes" "$ORIG_SHA" "$(sha "$S1.bak-renderbudget")"
else
    nok "T4 no backup was written"
fi

# ── T3: the second run is a byte-stable no-op (requirement (a)) ───────────────
AFTER1=$(sha "$S1")
rc=0; out=$(PI_SETTINGS=$S1 bash "$POLICY" 2>&1) || rc=$?
eq "T3 second run exits 0" 0 "$rc"
has "T3 second run says ALREADY-APPLIED" "RENDER-BUDGET: VERDICT:ALREADY-APPLIED" "$out"
eq "T3 second run leaves settings BYTE-IDENTICAL (idempotent)" "$AFTER1" "$(sha "$S1")"

# ── T5 + T6: PI_RENDER_BUDGET=off is a no-op (requirement (b)) ────────────────
S2=$SB/settings2.json
mkfix "$S2"
B2=$(sha "$S2")
rc=0; out=$(PI_SETTINGS=$S2 PI_RENDER_BUDGET=off bash "$POLICY" 2>&1) || rc=$?
eq "T5 off exits 0" 0 "$rc"
has "T5 off reports the opt-out" "RENDER-BUDGET: VERDICT:SKIP(off)" "$out"
eq "T5 off writes NOTHING (byte-identical)" "$B2" "$(sha "$S2")"
hasnt_out=$out
case "$hasnt_out" in
    *"RESULT hideThinkingBlock"*) nok "T5 off did not even call the tuner" ;;
    *) ok "T5 off did not even call the tuner (no RESULT lines)" ;;
esac
if [ -f "$S2.bak-renderbudget" ]; then nok "T5 off left a backup behind"; else ok "T5 off left no backup"; fi

for variant in false 0; do
    Sx=$SB/settings-off-$variant.json
    mkfix "$Sx"
    Bx=$(sha "$Sx")
    rc=0; out=$(PI_SETTINGS=$Sx PI_RENDER_BUDGET=$variant bash "$POLICY" 2>&1) || rc=$?
    eq "T6 PI_RENDER_BUDGET=$variant exits 0" 0 "$rc"
    eq "T6 PI_RENDER_BUDGET=$variant writes nothing" "$Bx" "$(sha "$Sx")"
done

# ── T7: an unrecognised mode is refused, and writes nothing ──────────────────
S3=$SB/settings3.json
mkfix "$S3"
B3=$(sha "$S3")
rc=0; out=$(PI_SETTINGS=$S3 PI_RENDER_BUDGET=yes bash "$POLICY" 2>&1) || rc=$?
eq "T7 unrecognised mode exits 3 (not 0)" 3 "$rc"
has "T7 unrecognised mode names the reason" "VERDICT:FAIL(unrecognised-mode:yes)" "$out"
eq "T7 unrecognised mode writes NOTHING" "$B3" "$(sha "$S3")"

# ── T8: malformed settings are REFUSED, never overwritten (requirement (c)) ───
S4=$SB/settings4.json
printf '{ "hideThinkingBlock": false, "compaction": { "enabled": false },, BROKEN\n' > "$S4"
B4=$(sha "$S4")
rc=0; out=$(PI_SETTINGS=$S4 bash "$POLICY" 2>&1) || rc=$?
eq "T8 malformed settings exit 3" 3 "$rc"
has "T8 the refusal is reported as a failure, never as done" "VERDICT:FAIL(settings-refused)" "$out"
eq "T8 malformed settings are NOT overwritten (byte-identical)" "$B4" "$(sha "$S4")"
if [ -f "$S4.bak-renderbudget" ]; then nok "T8 a backup was written for a refused file"; else ok "T8 no backup was written for a refused file"; fi

# ── T9: dry-run / check writes nothing and reports what it WOULD set ──────────
S5=$SB/settings5.json
mkfix "$S5"
B5=$(sha "$S5")
rc=0; out=$(PI_SETTINGS=$S5 PI_RENDER_BUDGET=dry-run bash "$POLICY" 2>&1) || rc=$?
eq "T9 dry-run exits 0" 0 "$rc"
has "T9 dry-run reports the verdict" "RENDER-BUDGET: VERDICT:CHECKED" "$out"
has "T9 dry-run reports what it WOULD set" "WOULD SET" "$out"
eq "T9 dry-run writes NOTHING (byte-identical)" "$B5" "$(sha "$S5")"
if [ -f "$S5.bak-renderbudget" ]; then nok "T9 dry-run left a backup behind"; else ok "T9 dry-run left no backup"; fi

# ── T10: no settings file is an honest SKIP that creates nothing ──────────────
ABSENT=$SB/nested/absent.json
rc=0; out=$(PI_SETTINGS=$ABSENT bash "$POLICY" 2>&1) || rc=$?
eq "T10 no settings file exits 0 (a SKIP, not a failure)" 0 "$rc"
has "T10 the SKIP is labelled with its reason" "RENDER-BUDGET: VERDICT:SKIP(no-settings-file)" "$out"
if [ -e "$ABSENT" ]; then nok "T10 a settings file was created"; else ok "T10 no settings file was created"; fi
if [ -e "$SB/nested" ]; then nok "T10 a directory was created for an absent settings file"; else ok "T10 no directory was created"; fi

# ── T11: with PI_SETTINGS unset the default path is used, under the fixture HOME
DEF=$HOME/.pi/agent/settings.json
mkdir -p "$HOME/.pi/agent" || exit 2
mkfix "$DEF"
rc=0; out=$(bash "$POLICY" 2>&1) || rc=$?
eq "T11 default path (fixture HOME) exits 0" 0 "$rc"
eq "T11 default path was tuned" "true" "$(jget "$DEF" hideThinkingBlock)"
case "$(jget "$DEF" compaction.enabled)" in
    true) ok "T11 default path: compaction.enabled true" ;;
    *) nok "T11 default path: compaction.enabled not set" ;;
esac
# the fixture HOME is what was written; the real home is never consulted because
# HOME IS the fixture for this process — prove the sandbox owns it.
case "$DEF" in "$SB"/*) ok "T11 the tuned file lives inside the sandbox (real ~/.pi untouched)" ;;
    *) nok "T11 tuned file escaped the sandbox: $DEF" ;;
esac

# ── T12 + T13: both call sites invoke the policy, and capture a failure ───────
if grep -q 'agent_extensions/apply_pi_render_budget.sh' "$SETUP"; then
    ok "T12 setup.sh invokes the render-budget policy"
else
    nok "T12 setup.sh does NOT invoke the render-budget policy"
fi
if grep -q 'agent_extensions/apply_pi_render_budget.sh' "$UPDATE"; then
    ok "T12 update.sh invokes the render-budget policy"
else
    nok "T12 update.sh does NOT invoke the render-budget policy"
fi
if grep -qF '_rb_out=$(bash "$_rb_script" 2>&1) || PI_RB_RC=$?' "$SETUP"; then
    ok "T13 setup.sh captures the policy's exit status (non-fatal)"
else
    nok "T13 setup.sh does not capture the policy's exit status — a settings failure could abort setup"
fi
if grep -qF '_rb_out=$(bash "$cdir/scripts/agent_extensions/apply_pi_render_budget.sh" 2>&1) || _rb_rc=$?' "$UPDATE"; then
    ok "T13 update.sh captures the policy's exit status (non-fatal)"
else
    nok "T13 update.sh does not capture the policy's exit status — a settings failure could fail an update"
fi
# The fatal path in setup.sh is AGENT_EXTENSIONS_STRICT; the render-budget block
# must not be wired into it (a CPU safeguard is not extension wiring).
# The extraction is asserted NON-EMPTY first: an empty range would otherwise grep
# clean and read as a pass (§11.4.273 — an empty result is not evidence).
RB_BLOCK=$(sed -n '/2e\. Pi render budget/,/3\. Install git hooks/p' "$SETUP" 2>/dev/null)
if [ -z "$RB_BLOCK" ]; then
    nok "T13 could not extract setup.sh's render-budget block (the assertion below would be vacuous)"
else
    ok "T13 setup.sh's render-budget block was extracted ($(printf '%s\n' "$RB_BLOCK" | wc -l | tr -d ' ') lines)"
    if printf '%s\n' "$RB_BLOCK" | grep -Eq '^[[:space:]]*exit([[:space:]]|$)'; then
        nok "T13 setup.sh's render-budget block contains an 'exit' statement — a settings write must never break setup"
    else
        ok "T13 setup.sh's render-budget block has no 'exit' statement (never fatal)"
    fi
    # It must still WARN on a failure, or a refusal would pass silently.
    if printf '%s\n' "$RB_BLOCK" | grep -q 'warn "Pi render-budget tuning did NOT apply'; then
        ok "T13 setup.sh warns loudly when the tuning did not apply"
    else
        nok "T13 setup.sh does not warn when the tuning failed — a refusal would be silent"
    fi
fi

# ── T14: every script involved parses ───────────────────────────────────────
for f in "$POLICY" "$TUNER" "$SETUP" "$UPDATE"; do
    if bash -n "$f" 2>/dev/null; then ok "T14 bash -n $(basename "$f")"; else nok "T14 bash -n $(basename "$f")"; fi
done

finish
