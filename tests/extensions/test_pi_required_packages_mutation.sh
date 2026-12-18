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
#     M8   RESTART line dropped    => T2c/T3        M9   path identity dropped => T15/T16
#     M10..M13  the pi_env pins (HOME, PI_CODING_AGENT_DIR, the caller-HOME predicate)
#     E1..E6    reviewer-authored mutants adopted as tests (§11.4.276(D)): predicate flipped,
#               npm_config case-insensitivity dropped, NODE_DISABLE_COMPILE_CACHE dropped,
#               fixture-mode XDG unset dropped, `pi list` / `pi install` run without pi_env
#     NOOP / MISSING  harness controls: a mutation that changes nothing, or whose anchor text is
#               absent, MUST be refused (a harness that "kills" a no-op mutant is vacuous — the
#               defect of rounds 1-3, F-R3-2)
#
# ── Method (rebuilt in round 4) ─────────────────────────────────────────────
#   Each mutation is applied to a COPY OF THE WHOLE TREE the suite needs (scripts/agent_extensions/,
#   the gate, the suite and the sandbox helper, laid out as in the repository), and the COPIED suite
#   runs against the COPIED engine in place. The earlier harness copied the engine alone, away from its
#   data file, so every copy exited 2 and every mutant was "killed" for that reason (an unmutated copy
#   failed 30 cases; a no-op mutant was reported killed). Now: (1) the CONTROL tree (unmutated, same
#   layout) must pass first; (2) a mutant equal to its original, or whose anchor text is missing, is an
#   ERROR; (3) a mutant is killed only when the suite fails on the case(s) named as its target; (4) every
#   run has a stand-in "caller" HOME and PI_CODING_AGENT_DIR exported, and the tree under them must be
#   byte-identical afterwards (a mutated engine must never reach a caller's pi files, F-R3-1).
#   The real scripts are never touched; the programs are files, never shell-embedded source (§11.4.287(D)).
#   The mutation programs live as separate files written into the sandbox, so no
#   Python source is ever embedded in a shell string (a mis-quoted payload is
#   itself an executable hazard, §11.4.287(D)). A mutation that SURVIVES is
#   reported as a FAILURE of this file, never as a pass — a surviving mutation
#   means the assertion it targets is decoration.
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
# shellcheck source=../lib/hermetic_home.sh
. "$ROOT/tests/lib/hermetic_home.sh" || exit 2
hh_init "$SB"   # this harness is sandboxed too: it never runs with the caller's HOME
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


write_mutator E1 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'if [ "$HOME_DIR" != "$CALLER_HOME" ]; then'
assert s.count(old) == 1, "E1 anchor not found"
open(p, "w").write(s.replace(old, 'if [ "$HOME_DIR" = "$CALLER_HOME" ]; then', 1))
PY

write_mutator E2 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = "grep -i '^npm_config_'"
assert s.count(old) == 1, "E2 anchor not found"
open(p, "w").write(s.replace(old, "grep '^npm_config_'", 1))
PY

write_mutator E3 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = ' NODE_DISABLE_COMPILE_CACHE=1 "$@"'
assert s.count(old) == 1, "E3 anchor not found"
open(p, "w").write(s.replace(old, ' "$@"', 1))
PY

write_mutator E4 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'unsets=(-u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME -u XDG_STATE_HOME)'
assert s.count(old) == 1, "E4 anchor not found"
open(p, "w").write(s.replace(old, 'unsets=()', 1))
PY

write_mutator E5 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'out=$(pi_env timeout "$LIST_TIMEOUT" pi list'
assert s.count(old) == 1, "E5 anchor not found"
open(p, "w").write(s.replace(old, 'out=$(timeout "$LIST_TIMEOUT" pi list', 1))
PY

write_mutator E6 <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'out=$(pi_env timeout "$INSTALL_TIMEOUT" pi install'
assert s.count(old) == 1, "E6 anchor not found"
open(p, "w").write(s.replace(old, 'out=$(timeout "$INSTALL_TIMEOUT" pi install', 1))
PY

write_mutator NOOP <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
open(p, "w").write(s)    # changes nothing, on purpose: the harness must REFUSE it
PY

write_mutator MISSING <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = "THIS TEXT IS NOT IN THE ENGINE"
assert old in s, "MISSING anchor not found (harness control)"
open(p, "w").write(s.replace(old, "x", 1))
PY

# F-R4-4 controls. WTARGET reuses M5 (kills T6) but CLAIMS T11 as its target: a harness whose target filter
# accepts any FAIL (reviewer mutant HX1) would count it killed. CALLERW writes into the stand-in caller through
# HH_CALLER_CANARY: a harness whose caller-unchanged check is forced to yes (HX2) would not flag it.
write_mutator CALLERW <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = 'set -uo pipefail\n'
assert old in s, "CALLERW anchor not found"
open(p, "w").write(s.replace(old, old + 'printf leak > "${HH_CALLER_CANARY:?}/.pi/agent/canary-written-by-mutant"\n', 1))
PY

# ── the mutation tree ──────────────────────────────────────────────────────
# mk_tree <label> — a copy of everything the suite needs, laid out as in the repository, so the COPIED
# suite resolves the COPIED engine, gate and declaration exactly as it does in place.
mk_tree() {
    local t=$SB/tree-$1
    mkdir -p "$t/scripts/gates" "$t/tests/extensions" "$t/tests/lib" || return 1
    cp -a "$ROOT/scripts/agent_extensions" "$t/scripts/" || return 1
    cp -a "$GATE" "$t/scripts/gates/" || return 1
    cp -a "$SUITE" "$t/tests/extensions/" || return 1
    cp -a "$ROOT/tests/lib/hermetic_home.sh" "$t/tests/lib/" || return 1
    printf '%s' "$t"
}
# A stand-in for the account whose pi files a regressed engine would write. The mutated suite runs with
# these EXPORTED as its caller; the suite's own sandbox replaces them, and the tree below must come out
# byte-identical — a mutant that reaches it was NOT contained (F-R3-1).
mk_caller() {
    local c=$SB/caller-$1
    mkdir -p "$c/.pi/agent" || return 1
    printf '{"packages": ["caller-owned"]}\n' > "$c/.pi/agent/settings.json"
    printf '%s' "$c"
}
# F-R4-4: the signature covers type, mode, link target and every entry (empty dirs, dangling symlinks) plus the
# content hash of every regular file; contents-only hashing was blind to a new empty dir, a dangling link, a chmod.
tree_sig() { ( cd "$1" && { find . -printf '%y %m %p -> %l\n' | LC_ALL=C sort; find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum 2>/dev/null; } | sha256sum | cut -d' ' -f1 ); }

# run_suite <tree> <label> -> sets SUITE_RC, CALLER_SAME (yes|no); log in $SB/<label>.log
run_suite() {
    local t=$1 label=$2 c sig0
    c=$(mk_caller "$label") || return 1
    sig0=$(tree_sig "$c")
    env HOME="$c" PI_CODING_AGENT_DIR="$c/.pi/agent" HH_CALLER_CANARY="$c" TMPDIR="$SB/tmp" \
        timeout 900 bash "$t/tests/extensions/test_pi_required_packages.sh" >"$SB/$label.log" 2>&1
    SUITE_RC=$?
    [ "$(tree_sig "$c")" = "$sig0" ] && CALLER_SAME=yes || CALLER_SAME=no
}
mkdir -p "$SB/tmp"

KILLED=0
# Control: the unmutated copy, placed like a mutant, must be GREEN and must leave the caller tree alone —
# or every "killed" verdict below is meaningless (the vacuous-harness defect, F-R3-2).
CTL=$(mk_tree CTL) || { printf 'cannot build the control tree\n' >&2; exit 2; }
run_suite "$CTL" CTL
if [ "$SUITE_RC" -eq 0 ] && [ "$CALLER_SAME" = yes ]; then
    ok "M0 CONTROL: the unmutated copy, laid out like a mutant, is GREEN and leaves the caller's pi files untouched"
else
    nok "M0 CONTROL: unmutated copy rc=$SUITE_RC caller-untouched=$CALLER_SAME — every mutation verdict below would be meaningless"
    grep -E '^  FAIL' "$SB/CTL.log" | head -n 5
fi

# mutant <label> <relative-file-in-tree> <target-case-regex>
#   killed = the suite FAILS and at least one failing case matches the target regex (killed for the
#   reason claimed, not incidentally); an unapplied / no-op / missing-anchor mutation is an ERROR.
mutant() {
    local label=$1 rel=$2 target=$3 prog=${4:-$1}
    local mut=$SB/$prog.py t f orig
    [ -f "$mut" ] || { nok "$label has no mutation program"; return; }
    t=$(mk_tree "$label") || { nok "$label tree copy failed"; return; }
    f=$t/$rel
    orig=$SB/orig-$label; cp -- "$f" "$orig" || { nok "$label cannot snapshot the original"; return; }
    if ! python3 -I "$mut" "$f" >"$SB/$label.mut.out" 2>&1; then
        nok "$label mutation could not be applied (an unapplied mutation proves nothing): $(tail -n 1 "$SB/$label.mut.out")"
        return
    fi
    if cmp -s "$orig" "$f"; then
        nok "$label mutant is IDENTICAL to the original (a no-op mutation proves nothing)"
        return
    fi
    bash -n "$f" 2>/dev/null || { nok "$label mutated copy does not parse"; return; }
    run_suite "$t" "$label"
    if [ "$CALLER_SAME" != yes ]; then
        nok "$label REACHED the stand-in caller's pi files — the sandbox did not contain it"
    elif [ "$SUITE_RC" -eq 0 ]; then
        nok "$label SURVIVED — the assertion it targets is decoration"
    elif grep -Eq "^  FAIL ($target)([^0-9A-Za-z]|\$)" "$SB/$label.log"; then
        KILLED=$((KILLED + 1)); ok "$label killed on its target ($target)"
    else
        nok "$label failed the suite, but NOT on its target ($target): $(grep -E '^  FAIL' "$SB/$label.log" | head -n 2 | tr '\n' '|')"
    fi
}

# harness controls: both must be REFUSED by the harness itself
ctl_refused() { # <label> <rel> <expected message fragment> [target regex] [program]
    local label=$1 rel=$2 frag=$3 tgt=${4:-T0} prog=${5:-$1} out
    out=$( { mutant "$label" "$rel" "$tgt" "$prog"; } 2>&1 )   # a subshell: its FAIL line does not count against this file
    case "$out" in
        *"$frag"*) ok "harness control $label: refused as required ($frag)" ;;
        *) nok "harness control $label: NOT refused ($out)" ;;
    esac
}

printf '%s\n' "== §11.4.304 paired mutations (whole-tree copies, in place) =="
ENG=scripts/agent_extensions/install_pi_required_packages.sh
GT=scripts/gates/cm_pi_required_extensions_present.sh
mutant M1  $ENG 'T11'
mutant M2  $ENG 'T2b|T3'
mutant M3  $ENG 'T7'
mutant M4  $ENG 'T4'
mutant M5  $ENG 'T6'
mutant M6  $GT  'T9'
mutant M7  $ENG 'T5'
mutant M8  $ENG 'T2c|T3'
mutant M9  $ENG 'T15|T16'
mutant M10 $ENG 'T18'
mutant M11 $ENG 'T19|T20'
mutant M12 $ENG 'T20'
mutant M13 $ENG 'T19|T21'
mutant E1  $ENG 'T19|T21'
mutant E2  $ENG 'T19'
mutant E3  $ENG 'T19'
mutant E4  $ENG 'T19'
mutant E5  $ENG 'T18|T19|T20'
mutant E6  $ENG 'T18|T19|T20'

# The two harness controls run LAST and are counted separately from the kills.
ctl_refused NOOP    $ENG 'IDENTICAL to the original'
ctl_refused MISSING $ENG 'could not be applied'
ctl_refused WTARGET $ENG 'NOT on its target' 'T11' M5
ctl_refused CALLERW $ENG 'REACHED the stand-in' 'T0' CALLERW

# tree_sig self-test: every kind of caller-tree change it must see, with a golden-good (unchanged -> same).
sigcase() { # <label> <command run inside the tree>
    local d=$SB/sig-$1; rm -rf -- "${d:?}"; mkdir -p "$d/.pi/agent"; printf '{}\n' > "$d/.pi/agent/settings.json"
    ln -s /target-a "$d/.pi/exlink"   # F-R5-6: a link that EXISTS before the case, so a retarget is observable
    local s0 s1; s0=$(tree_sig "$d"); ( cd "$d" && eval "$2" ); s1=$(tree_sig "$d")
    if [ "$1" = same ]; then [ "$s0" = "$s1" ] && ok "tree_sig golden-good: an untouched tree has the same signature" || nok "tree_sig changed without a change"
    else [ "$s0" != "$s1" ] && ok "tree_sig sees: $1" || nok "tree_sig is BLIND to: $1"; fi
}
sigcase same ':'
sigcase "a new empty directory" 'mkdir .pi/newdir'
sigcase "a dangling symlink" 'ln -s /nonexistent-target .pi/dangling'
sigcase "a chmod" 'chmod 600 .pi/agent/settings.json'
sigcase "a new symlink" 'ln -s /a .pi/l'
sigcase "a retargeted existing symlink (same name, same mode, new target)" 'ln -sfn /target-b .pi/exlink'
sigcase "a changed file" 'printf x >> .pi/agent/settings.json'

printf '%s\n' "$KILLED mutants killed on their target (19 expected), control tree green, 4 harness controls refused"
[ "$KILLED" -eq 19 ] || nok "expected 19 mutants killed, got $KILLED"

finish
