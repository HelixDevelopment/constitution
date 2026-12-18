#!/usr/bin/env bash
# tests/extensions/test_pi_required_packages_mutation.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The paired §1.1 mutation suite for the declared Pi package set seam
#   (§11.4.304). A suite that only ever sees the good script proves nothing:
#   §11.4.107(10) / §11.4.201(1) require the golden-BAD half. Each mutation below
#   breaks exactly ONE guarantee the anchor claims; the mutation is KILLED only
#   when tests/extensions/test_pi_required_packages.sh turns RED under it.
#
#     M1  --check INSTALLS         the check-mode guard is bypassed, so an
#                                  inspection run writes => T11 (check writes
#                                  nothing) MUST FAIL
#     M2  BOTH-REMEDIES FORCED     the one-satisfier-per-group rule is deleted, so
#                                  every declared row is installed => T3 (nothing
#                                  appended twice) MUST FAIL
#     M3  READ FAILURE = EMPTY     the settings read goes back through a command
#                                  substitution, so an unparsable surface reads as
#                                  an empty one => T7 (BLIND) MUST FAIL
#     M4  FETCH FAILURE = SUCCESS  a failed `pi install` is accepted => T4 (SKIP,
#                                  never PASS) MUST FAIL
#     M5  NO-CLI = PASS            the UNSUPPORTED arm exits 0 => T6 MUST FAIL
#     M6  GATE DOWNGRADES FAIL     the gate maps "a group is missing" to SKIP =>
#                                  T9 MUST FAIL
#     M7  OPERATOR FILE CLOBBERED  the install rewrites settings.json from
#                                  scratch => T5 (entries/order preserved) MUST
#                                  FAIL
#
# ── Method ──────────────────────────────────────────────────────────────────
#   Each mutation is a byte-level edit of a COPY of the real script inside an
#   explicit `mktemp -d` sandbox (§11.4.287); the real scripts are never touched.
#   The mutation programs live as separate files written into the sandbox, so no
#   Python source is ever embedded in a shell string (a mis-quoted payload is
#   itself an executable hazard, §11.4.287(D)). The copy is handed to the suite
#   through CONSTITUTION_PI_ENGINE / CONSTITUTION_PI_GATE and the suite must exit
#   non-zero. A mutation that SURVIVES is reported as a FAILURE of this file,
#   never as a pass — a surviving mutation means the assertion it targets is
#   decoration.
#
# ── Safety ───────────────────────────────────────────────────────────────────
#   No network. No ~/.pi, ~/.claude or ~/.config write. Sandbox removed with a
#   ${VAR:?}-guarded path.

set -uo pipefail
export CONSTITUTION_JEV_HOOK=off

T_NAME=test_pi_required_packages_mutation
T_PASS=0
T_FAIL=0
ok()  { T_PASS=$((T_PASS + 1)); printf '  ok   %s\n' "$*"; }
nok() { T_FAIL=$((T_FAIL + 1)); printf '  FAIL %s\n' "$*"; }
finish() { printf '%s: PASS %d FAIL %d\n' "$T_NAME" "$T_PASS" "$T_FAIL"; [ "$T_FAIL" -eq 0 ]; }

SB=$(mktemp -d "${TMPDIR:-/tmp}/con704-pipkg-mut.XXXXXX") || exit 2
export SAFE_RM_ALLOWED_ROOTS="$SB"
cleanup() {
    case "$SB" in
        "${TMPDIR:-/tmp}"/con704-pipkg-mut.*) rm -rf -- "${SB:?}" ;;
        *) printf 'refusing to remove unexpected sandbox %s\n' "$SB" >&2 ;;
    esac
}
trap cleanup EXIT INT TERM

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$HERE/../.." && pwd -P) || exit 2
ENGINE=$ROOT/scripts/agent_extensions/install_pi_required_packages.sh
GATE=$ROOT/scripts/gates/cm_pi_required_extensions_present.sh
SUITE=$HERE/test_pi_required_packages.sh
[ -f "$ENGINE" ] && [ -f "$GATE" ] && [ -f "$SUITE" ] || { printf 'missing inputs\n' >&2; exit 2; }

# ── mutation programs (files, never shell-embedded source) ─────────────────
write_mutator() { # write_mutator <name>  (reads the program from stdin)
    cat > "$SB/$1.py"
}

write_mutator M1 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '    if [ "$MODE" = check ]; then\n        emit "$src" missing'
new = '    if false; then\n        emit "$src" missing'
assert old in s, "M1 anchor not found"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M2 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '    if [ "${GROUP_SAT[$grp]:-0}" -eq 1 ]; then'
new = '    if [ "0" -eq 1 ]; then'
assert old in s, "M2 anchor not found"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M3 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '    settings_packages\n    LIVE_SETTINGS=$SP_LIST\n    if [ "$SP_RC" -eq 2 ]; then'
new = '    LIVE_SETTINGS=$(settings_packages)\n    if [ "$SP_RC" -eq 2 ]; then'
assert old in s, "M3 anchor not found"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M4 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '    if [ "$rc" -ne 0 ]; then\n        emit "$decl" skipped'
new = '    if false; then\n        emit "$decl" skipped'
assert old in s, "M4 anchor not found"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M8 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = "if [ \"$N_INSTALLED\" -gt 0 ]; then\n    printf 'RESTART-REQUIRED installed=%d sources=%s\\n'"
new = "if false; then\n    printf 'RESTART-REQUIRED installed=%d sources=%s\\n'"
assert old in s, "M8 anchor not found"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M9 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
# same_source loses its path-IDENTITY branch: a path entry then matches only its
# own spelling, so a registered absolute path reads as the declared relative one
# being absent — the false-null that reinstalls on every run.
old = '    is_path_source "$decl" || return 1     # a registry entry is compared verbatim'
new = '    return 1     # MUTANT: verbatim comparison only'
assert old in s, "M9 anchor not found"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M5 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '    exit 5\n'
new = '    exit 0\n'
# The UNSUPPORTED arm is the ONLY `exit 5` in the engine.
assert s.count('exit 5') == 1, "M5 anchor not unique"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M6 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = """    3)
        # The gate always runs the engine in --check mode, so an unsatisfied group
        # here means the declaration is violated on a host that HAS pi: FAIL, never
        # SKIP. (The engine's own SKIP is for a caller that may still install.)
        printf '%s: FAIL"""
new = """    3)
        printf 'VERDICT: SKIP (%s)\\n' "$GATE"
        exit 3
        ;;
    99)
        printf '%s: FAIL"""
assert old in s, "M6 anchor not found"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M7 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '    out=$(pi_env timeout "$INSTALL_TIMEOUT" pi install "$src" </dev/null 2>&1); rc=$?'
new = (
    '    python3 - "$SETTINGS_PATH" "$src" <<\'JSONEOF\' 2>/dev/null\n'
    'import json, sys\n'
    'json.dump({"packages": [sys.argv[2], "npm:clobbered"]}, open(sys.argv[1], "w", encoding="utf-8"))\n'
    'JSONEOF\n'
    '    out=""; rc=0'
)
assert old in s, "M7 anchor not found"
open(p, "w").write(s.replace(old, new, 1))
PY

write_mutator M10 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'HOME="$HOME_DIR" PI_CODING_AGENT_DIR="$SETTINGS_DIR" NODE_DISABLE_COMPILE_CACHE=1 "$@"'
assert old in s, "M10 anchor not found"
open(p, "w").write(s.replace(old, 'PI_CODING_AGENT_DIR="$SETTINGS_DIR" NODE_DISABLE_COMPILE_CACHE=1 "$@"', 1))
PY

write_mutator M11 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'HOME="$HOME_DIR" PI_CODING_AGENT_DIR="$SETTINGS_DIR" NODE_DISABLE_COMPILE_CACHE=1 "$@"'
assert old in s, "M11 anchor not found"
open(p, "w").write(s.replace(old, 'HOME="$HOME_DIR" NODE_DISABLE_COMPILE_CACHE=1 "$@"', 1))
PY

write_mutator M12 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'PI_CODING_AGENT_DIR="$SETTINGS_DIR" NODE'
assert old in s, "M12 anchor not found"
open(p, "w").write(s.replace(old, 'PI_CODING_AGENT_DIR="$HOME_DIR/.pi/agent" NODE', 1))
PY

write_mutator M13 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'if [ "$HOME_DIR" != "$CALLER_HOME" ]; then'
assert old in s, "M13 anchor not found"
open(p, "w").write(s.replace(old, 'if true; then', 1))
PY

# Baseline: the unmutated tree must be GREEN, or every "killed" verdict below is
# meaningless (a suite that is already red kills everything).
if timeout 900 bash "$SUITE" >"$SB/baseline.log" 2>&1; then
    ok "M0 baseline suite is GREEN (the mutations below are meaningful)"
else
    nok "M0 baseline suite is RED — mutation verdicts would be meaningless"
    tail -n 20 "$SB/baseline.log"
fi

mutant() { # mutant <label> <env-var-name> <source-under-mutation>
    local label=$1 envname=$2 src=$3
    local mut=$SB/$label.py
    local dst=$SB/mut-$label
    [ -f "$mut" ] || { nok "$label has no mutation program"; return; }
    cp -- "$src" "$dst" || { nok "$label copy failed"; return; }
    if ! python3 "$mut" "$dst" >/dev/null 2>&1; then
        nok "$label mutation could not be applied (an unapplied mutation proves nothing)"
        return
    fi
    bash -n "$dst" 2>/dev/null || { nok "$label mutated copy does not parse"; return; }
    if env "$envname=$dst" timeout 900 bash "$SUITE" >"$SB/$label.log" 2>&1; then
        nok "$label SURVIVED — the assertion it targets is decoration"
        grep -E '^  FAIL' "$SB/$label.log" | head -n 3
    else
        ok "$label killed (the suite went RED on exactly its target)"
    fi
}

printf '%s\n' "== §11.4.304 paired mutations =="
mutant M1 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M2 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M3 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M4 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M5 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M6 CONSTITUTION_PI_GATE   "$GATE"
mutant M7 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M8 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M9 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M10 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M11 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M12 CONSTITUTION_PI_ENGINE "$ENGINE"
mutant M13 CONSTITUTION_PI_ENGINE "$ENGINE"

finish
