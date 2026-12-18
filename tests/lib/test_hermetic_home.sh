#!/usr/bin/env bash
# tests/lib/test_hermetic_home.sh — proves tests/lib/hermetic_home.sh does what every sandboxed test relies on.
# A sandbox helper that cannot refuse is decoration (§1.1): each guarantee has a golden-good and a golden-bad.
#   H1 hh_init puts HOME, the agent dir, XDG and the npm config inside the sandbox
#   H2 a caller's PI_CODING_AGENT_DIR / XDG_* / npm_config_* (both spellings) never survive
#   H3 the guard stubs (pi claude kimi opencode npm npx) are first on PATH, exit 97 and are COUNTED
#   H4 --no-path-stubs leaves PATH alone
#   H5 hh_assert_sandboxed REFUSES (exit 2) when HOME is the account home, empty, or outside the sandbox
#   H6 it REFUSES when PI_CODING_AGENT_DIR / an XDG variable / an npm path points outside the sandbox
#   H7 it REFUSES when ~/.pi is a symlink that resolves outside the sandbox
set -uo pipefail
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
SB=$(mktemp -d "${TMPDIR:-/tmp}/hh-test.XXXXXX") || exit 2
trap 'rm -rf -- "${SB:?}"' EXIT INT TERM
P=0; F=0
ok()  { P=$((P+1)); printf '  ok   %s\n' "$*"; }
nok() { F=$((F+1)); printf '  FAIL %s\n' "$*"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }

# run <script-text> — a fresh bash with decoys exported, the helper sourced and hh_init called
run() {
    local d; d=$(mktemp -d "$SB/run.XXXXXX") || return 2   # a fresh sandbox per call: no case sees another's symlinks
    RUN_SB=$d
    env PI_CODING_AGENT_DIR=/decoy/agent XDG_CONFIG_HOME=/decoy/xdg npm_config_cache=/decoy/npm NPM_CONFIG_PREFIX=/decoy/np \
        HH_TEST_SB="$d" bash -c ". '$HERE/hermetic_home.sh'; hh_init \"\$HH_TEST_SB\" $2; $1" 2>&1
}
OUT=$(run 'printf "%s|%s|%s|%s|%s\n" "$HOME" "${PI_CODING_AGENT_DIR-unset}" "$XDG_CONFIG_HOME" "$npm_config_cache" "${NPM_CONFIG_PREFIX-unset}"' "")
case "$OUT" in "$SB"/run.*/callerhome\|unset\|"$SB"/run.*/hh_xdg/config\|"$SB"/run.*/hh_npm/cache\|unset) ok "H1/H2 HOME and the config trees are in the sandbox; every caller decoy is gone (both npm spellings)" ;; *) nok "H1/H2 got [$OUT]" ;; esac
OUT=$(run 'pi list; echo rc=$?; command -v pi' "")
case "$OUT" in *"rc=97"*"$SB"/run.*/guardbin/pi*) ok "H3 the guard pi is first on PATH and exits 97" ;; *) nok "H3 got [$OUT]" ;; esac
OUT=$(run 'pi a; claude b; npm c >/dev/null; hh_guard_calls' "")
eq "H3 three guard calls are counted" "3" "$(printf '%s' "$OUT" | tail -n 1)"
OUT=$(run 'case "$PATH" in "$HH_SB/guardbin:"*) echo stubs;; *) echo nostubs;; esac' "--no-path-stubs")
eq "H4 --no-path-stubs leaves PATH alone" "nostubs" "$OUT"

PH=$(getent passwd "$(id -u)" | cut -d: -f6)
refused() { # <label> <script> — must exit 2 with REFUSING
    local out rc
    out=$(run "$2" ""); rc=$?
    if [ "$rc" -eq 2 ] && case "$out" in *REFUSING*) true ;; *) false ;; esac; then ok "$1"; else nok "$1 (rc=$rc out=[$out])"; fi
}
refused "H5 HOME = the account home is refused" "export HOME='$PH'; hh_assert_sandboxed"
refused "H5 an empty HOME is refused" "export HOME=; hh_assert_sandboxed"
refused "H5 HOME outside the sandbox is refused" "export HOME=/tmp; hh_assert_sandboxed"
refused "H6 a PI_CODING_AGENT_DIR outside the sandbox is refused" "export PI_CODING_AGENT_DIR='$PH/.pi/agent'; hh_assert_sandboxed"
refused "H6 an XDG variable outside the sandbox is refused" "export XDG_DATA_HOME='$PH/.local/share'; hh_assert_sandboxed"
refused "H6 an npm path outside the sandbox is refused" "export npm_config_userconfig='$PH/.npmrc'; hh_assert_sandboxed"
mkdir -p "$SB/outside"
refused "H7 ~/.pi that resolves outside the sandbox is refused" "ln -s '$SB/outside' \"\$HOME/.pi\"; hh_assert_sandboxed"
# golden-good: the assertion passes on an untouched sandbox
OUT=$(run 'hh_assert_sandboxed; echo fine' ""); eq "H5 golden-good: an untouched sandbox passes the assertion" "fine" "$OUT"

# H9 the sandbox can be deleted: safe_rm_rf refuses an ancestor of $HOME, so hh_release must lift that (golden-bad: without it, refused)
SAFE_RM_SRC=$HERE/../../scripts/lib/safe_rm.sh
OUT=$(run ". '$SAFE_RM_SRC'; export SAFE_RM_ALLOWED_ROOTS=\"\$HH_SB\"; safe_rm_rf \"\$HH_SB\" >/dev/null 2>&1; echo rc=\$? exists=\$([ -d \"\$HH_SB\" ] && echo yes || echo no)" "")
eq "H9 golden-bad: WITHOUT hh_release safe_rm_rf refuses to delete the sandbox (the leak the helper must prevent)" "rc=2 exists=yes" "$OUT"
OUT=$(run ". '$SAFE_RM_SRC'; export SAFE_RM_ALLOWED_ROOTS=\"\$HH_SB\"; hh_release; safe_rm_rf \"\$HH_SB\" >/dev/null 2>&1; echo rc=\$? exists=\$([ -d \"\$HH_SB\" ] && echo yes || echo no)" "")
eq "H9 golden-good: after hh_release safe_rm_rf deletes the sandbox" "rc=0 exists=no" "$OUT"

printf 'test_hermetic_home: PASS %d FAIL %d\n' "$P" "$F"
[ "$F" -eq 0 ]
