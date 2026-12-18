#!/usr/bin/env bash
# tests/lib/test_hermetic_home_mutation.sh -- paired §1.1 mutations of tests/lib/hermetic_home.sh (F-R5-2/-3, class
# inventory in docs/qa/g3_round6/class_inventory.md). Each mutant breaks ONE decision point of the helper; the helper
# self-test (tests/lib/test_hermetic_home.sh, run on a COPY holding the mutant) must FAIL. A mutant that does not apply
# (the pattern is absent) is itself a FAIL: a no-op mutant proves nothing. Control: the unmutated copy PASSES.
# The self-test runs under a sandbox HOME and puts recording decoys for ALL 10 guarded CLIs first on PATH, so a
# mutant cannot reach a real CLI.
set -uo pipefail
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
ROOT=$(cd -- "$HERE/../.." && pwd -P) || exit 2
W=$(mktemp -d "${TMPDIR:-/tmp}/hh-mut.XXXXXX") || exit 2
trap 'rm -rf -- "${W:?}"' EXIT INT TERM
P=0; F=0
ok()  { P=$((P+1)); printf '  ok   %s\n' "$*"; }
nok() { F=$((F+1)); printf '  FAIL %s\n' "$*"; }
mk() { # <dir>: a copy of the helper + its self-test + what the self-test needs
    mkdir -p "$1/tests/lib" "$1/scripts/lib" "$1/home"
    cp "$ROOT/tests/lib/hermetic_home.sh" "$ROOT/tests/lib/test_hermetic_home.sh" "$1/tests/lib/"
    cp "$ROOT/scripts/lib/safe_rm.sh" "$ROOT/scripts/lib/protected_paths.list" "$1/scripts/lib/"
}
selftest() { env HOME="$1/home" TMPDIR="$1" bash "$1/tests/lib/test_hermetic_home.sh" 2>&1; }
mk "$W/ctl"; OUT=$(selftest "$W/ctl"); RC=$?
[ "$RC" -eq 0 ] && ok "control: the unmutated copy passes its self-test" || { nok "control: the unmutated copy FAILS ($RC): $(printf '%s' "$OUT" | grep FAIL | head -3)"; }
n=0
mut() { # <label> <python-literal old> <python-literal new>  (applied once to the helper copy)
    n=$((n+1)); local d="$W/m$n"; mk "$d"
    if ! python3 -I - "$d/tests/lib/hermetic_home.sh" "$2" "$3" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s: sys.exit(3)
open(p, 'w').write(s.replace(old, new, 1))
PY
    then nok "$1: the mutation did not apply (pattern absent)"; return; fi
    cmp -s "$d/tests/lib/hermetic_home.sh" "$ROOT/tests/lib/hermetic_home.sh" && { nok "$1: mutant is identical to the original"; return; }
    local out rc; out=$(selftest "$d"); rc=$?
    if [ "$rc" -ne 0 ]; then ok "$1 killed ($(printf '%s' "$out" | grep -m1 '^  FAIL' | cut -c1-90))"; else nok "$1 SURVIVED the self-test"; fi
}
# N1 family: guard stubs narrowed / one stub not created / stubs not executable / stub exits 0
mut N1-stubs-narrowed-to-3        'HH_GUARDED_CLIS="pi claude kimi opencode codex gemini kilo qwen npm npx"' 'HH_GUARDED_CLIS="pi claude npm"'
mut N1b-drop-codex-stub           'kimi opencode codex gemini' 'kimi opencode gemini'
mut N1c-drop-qwen-stub            'kilo qwen npm npx"' 'kilo npm npx"'
mut N1d-stub-exits-0              'exit 97' 'exit 0'
mut N1e-stub-not-counted          '>> "%s/guardbin.log"' '>> /dev/null'
mut N1f-stubs-never-chmod         'chmod +x "$HH_SB/guardbin/$t" ||' 'true ||'
# N2 family: containment
mut N2-prefix-match               '"$sb"/?*) : ;;' '"$sb"*) : ;;'
mut N2b-equal-sandbox-allowed     '"$sb"/?*) : ;;' '"$sb"|"$sb"/*) : ;;'
# N3 family: unset list
mut N3-unset-narrowed             'HH_UNSET_VARS="PI_CODING_AGENT_DIR CLAUDE_CONFIG_DIR OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME"' 'HH_UNSET_VARS="PI_CODING_AGENT_DIR CLAUDE_CONFIG_DIR"'
for v in OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME PI_CODING_AGENT_DIR CLAUDE_CONFIG_DIR; do
    mut "N3-$v-not-unset" "CLAUDE_CONFIG_DIR OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME\"" "CLAUDE_CONFIG_DIR OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME\"; HH_UNSET_VARS=\${HH_UNSET_VARS/$v/}"
done
mut N3-assert-skips-OPENCODE_CONFIG   'for v in OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME CLAUDE_CONFIG_DIR; do' 'for v in OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME CLAUDE_CONFIG_DIR; do'
mut N3-assert-skips-CODEX_HOME        'OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME CLAUDE_CONFIG_DIR; do' 'OPENCODE_CONFIG_DIR GEMINI_CLI_HOME CLAUDE_CONFIG_DIR; do'
# the round-4/5 reviewer helper mutants (HM family)
mut HM4-guardbin-appended         'export PATH="$HH_SB/guardbin:$PATH"' 'export PATH="$PATH:$HH_SB/guardbin"'
mut HM7-no-final-assert           '    hh_assert_sandboxed
    HH_SIG0=' '    :
    HH_SIG0='
mut HM9-XDG_CACHE_dropped         'XDG_STATE_HOME \
             npm_config_cache' 'XDG_STATE_HOME_ \
             npm_config_cache'
mut HM11-passwd-home-equality     '[ "$r" = "$phome" ] ||' 'false ||'
mut HM12-root-home-allowed        '|| [ "$r" = / ]' ''
# F-R5-3 family: fail-closed refusals
mut F3-root-sandbox-allowed       '/) printf' '/_never) printf'
mut F3-account-home-sandbox       '"$ph") printf' '"$ph/_never") printf'
mut F3-ancestor-sandbox           'case "$ph/" in "$HH_SB"/*)' 'case "$ph/" in "$HH_SB/_never"/*)'
mut F3-unwritable-not-checked     '[ -w "$HH_SB" ] && [ -x "$HH_SB" ] ||' 'true ||'
mut F3-stub-existence-not-checked '[ -x "$sb/guardbin/$v" ] ||' 'true ||'
mut F3-guardbin-first-not-checked 'case "$PATH" in "$HH_SB/guardbin:"*) : ;; *)' 'case "$PATH" in *) : ;; *)'
mut F3-stubs-flag-never-set       'HH_STUBS=1' 'HH_STUBS=0'
mut F3-var-set-check-dropped      'if [ -n "${!v-}" ]; then printf' 'if false; then printf'
mut F3-containment-by-text        'r=$(hh_resolve "$val")' 'r=$val'
mut F3-pi-dir-resolution-dropped  'r=$(hh_resolve "$HOME/.pi")' 'r="$HH_SB/callerhome/.pi"'
# round 7 (F-S1-1/-5/-6): the inherited-state proof, the no-$HOME-fallback, the DEBUG trap, the exit signature, the probe arming
mut R7-top-level-check-dropped    'if [ "${BASHPID:-x}" != "$$" ]; then' 'if false; then'
mut R7-getent-falls-back-to-HOME  'HH_PASSWD_HOME=$(hh_account_home) ||' 'HH_PASSWD_HOME=$(hh_account_home || printf %s "$HOME") ||'
mut R7-debug-trap-never-armed     'hh_arm_debug() { set -T;' 'hh_arm_debug() { return 0; set -T;'
mut R7-exit-signature-ignored     '[ "$now" != "$HH_SIG0" ]' 'false'
mut R7-sig-drops-npmrc            ' .qwen/settings.json .npmrc"' ' .qwen/settings.json"'
mut R7-probe-arm-file-ignored     ' && [ -f "$HH_CENSUS_PROBE.arm" ] && [ "$(cat "$HH_CENSUS_PROBE.arm" 2>/dev/null)" = "$$" ]' ''
mut R7-exit-check-not-chained     'hh_exit_check" EXIT' ':" EXIT'
printf 'test_hermetic_home_mutation: PASS %d FAIL %d (mutants: %d)\n' "$P" "$F" "$n"
[ "$F" -eq 0 ] && [ "$n" -ge 38 ]
