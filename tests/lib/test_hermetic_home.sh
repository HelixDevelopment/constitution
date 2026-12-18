#!/usr/bin/env bash
# tests/lib/test_hermetic_home.sh — proves tests/lib/hermetic_home.sh does what every sandboxed test relies on.
# A sandbox helper that cannot refuse is decoration (§1.1): each guarantee has a golden-good and a golden-bad.
#   H1 hh_init puts HOME, the agent dir, XDG and the npm config inside the sandbox
#   H2 a caller's PI_CODING_AGENT_DIR / XDG_* / npm_config_* (both spellings) never survive
#   H3 the guard stubs (pi claude kimi opencode npm npx) are first on PATH, exit 97 and are COUNTED
#   H4 --no-path-stubs leaves PATH alone
#   H5 hh_assert_sandboxed REFUSES (exit 2) when HOME is the account home, empty, or outside the sandbox
#   H6 it REFUSES when PI_CODING_AGENT_DIR / an XDG variable / an npm path points outside the sandbox
#   H7 it REFUSES when ~/.pi is a symlink that resolves outside the sandbox (H7b: by hh_init itself)
#   H9 hh_release lets safe_rm_rf delete the sandbox (no H8: numbering kept stable)
#   H10 no decoy CLI was reached by any case (and a needle proves the decoys log)
set -uo pipefail
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
SB=$(mktemp -d "${TMPDIR:-/tmp}/hh-test.XXXXXX") || exit 2
trap 'rm -rf -- "${SB:?}"' EXIT INT TERM
P=0; F=0
ok()  { P=$((P+1)); printf '  ok   %s\n' "$*"; }
nok() { F=$((F+1)); printf '  FAIL %s\n' "$*"; }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }

# run <script-text> <hh_init flags> [pre-script run BEFORE hh_init]
# F-R4-3: a self-test of a safety helper must not reach the thing the helper exists to block when the helper
# regresses. Recording DECOYS for every guarded CLI sit first on PATH BEFORE hh_init, so a PATH-order regression
# reaches a decoy (logged to $DECOY_LOG, exits 0), never the real pi/claude/npm; the final H10 asserts 0 calls.
DECOY_LOG=$SB/decoy.log; : > "$DECOY_LOG"
mkdir -p "$SB/decoybin"
for t in pi claude kimi opencode npm npx; do
    printf '#!/bin/sh\nprintf "%%s %%s\\n" "%s" "$*" >> "${DECOY_LOG:?}"\nexit 0\n' "$t" > "$SB/decoybin/$t"; chmod +x "$SB/decoybin/$t"
done
run() {
    local d; d=$(mktemp -d "$SB/run.XXXXXX") || return 2   # a fresh sandbox per call: no case sees another's symlinks
    RUN_SB=$d
    env PI_CODING_AGENT_DIR=/decoy/agent XDG_CONFIG_HOME=/decoy/xdg npm_config_cache=/decoy/npm NPM_CONFIG_PREFIX=/decoy/np \
        CLAUDE_CONFIG_DIR=/decoy/claude PATH="$SB/decoybin:$PATH" DECOY_LOG="${DECOY_LOG}" \
        HH_TEST_SB="$d" bash -c "${3:-:}; . '$HERE/hermetic_home.sh'; hh_init \"\$HH_TEST_SB\" $2; $1" 2>&1
}
OUT=$(run 'printf "%s|%s|%s|%s|%s\n" "$HOME" "${PI_CODING_AGENT_DIR-unset}" "$XDG_CONFIG_HOME" "$npm_config_cache" "${NPM_CONFIG_PREFIX-unset}"' "")
eq "H2 a caller's CLAUDE_CONFIG_DIR does not survive" "unset" "$(run 'printf %s "${CLAUDE_CONFIG_DIR-unset}"' "")"
case "$OUT" in "$SB"/run.*/callerhome\|unset\|"$SB"/run.*/hh_xdg/config\|"$SB"/run.*/hh_npm/cache\|unset) ok "H1/H2 HOME and the config trees are in the sandbox; every caller decoy is gone (both npm spellings)" ;; *) nok "H1/H2 got [$OUT]" ;; esac
OUT=$(run 'pi list; echo rc=$?; command -v pi' "")
case "$OUT" in *"rc=97"*"$SB"/run.*/guardbin/pi*) ok "H3 the guard pi is first on PATH and exits 97" ;; *) nok "H3 got [$OUT]" ;; esac
OUT=$(run 'pi a; claude b; npm c >/dev/null; hh_guard_calls' "")
eq "H3 three guard calls are counted" "3" "$(printf '%s' "$OUT" | tail -n 1)"
OUT=$(run 'case "$PATH" in "$HH_SB/guardbin:"*) echo stubs;; *) echo nostubs;; esac' "--no-path-stubs")
eq "H4 --no-path-stubs leaves PATH alone" "nostubs" "$OUT"

PH=$(getent passwd "$(id -u)" | cut -d: -f6)
refused() { # <label> <script> [message fragment, default REFUSING] [pre-script] — must exit 2 with that message
    local out rc frag=${3:-REFUSING}
    out=$(run "$2" "" "${4:-:}"); rc=$?
    if [ "$rc" -eq 2 ] && case "$out" in *"$frag"*) true ;; *) false ;; esac; then ok "$1"; else nok "$1 (rc=$rc out=[$out])"; fi
}
refused "H5 HOME = the account home is refused (by the passwd-home equality, not incidentally by a later check)" "export HOME='$PH'; hh_assert_sandboxed" "is the account home or empty"
refused "H5 an empty HOME is refused" "export HOME=; hh_assert_sandboxed" "is the account home or empty"
refused "H5 HOME outside the sandbox is refused" "export HOME=/tmp; hh_assert_sandboxed"
refused "H6 a PI_CODING_AGENT_DIR outside the sandbox is refused" "export PI_CODING_AGENT_DIR='$PH/.pi/agent'; hh_assert_sandboxed"
refused "H6 an XDG variable outside the sandbox is refused" "export XDG_DATA_HOME='$PH/.local/share'; hh_assert_sandboxed"
refused "H6 an npm path outside the sandbox is refused" "export npm_config_userconfig='$PH/.npmrc'; hh_assert_sandboxed"
for v in XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME npm_config_cache npm_config_userconfig npm_config_globalconfig npm_config_prefix; do
    refused "H6 every guarded variable is asserted: $v outside the sandbox is refused (named in the message)" "export $v='/outside-$v'; hh_assert_sandboxed" "$v="
done
mkdir -p "$SB/outside"
# H7b: hh_init ITSELF ends with the assertion (reviewer mutant HM7: hh_init without it). A symlinked ~/.pi that
# resolves outside the sandbox exists BEFORE hh_init runs; hh_init must refuse on its own, with no explicit call.
refused "H7b hh_init refuses by itself (its own final assertion) when ~/.pi was pre-linked outside the sandbox" ":" "~/.pi resolves to" \
        "mkdir -p \"\$HH_TEST_SB/callerhome\" && ln -s '$SB/outside' \"\$HH_TEST_SB/callerhome/.pi\""
refused "H7 ~/.pi that resolves outside the sandbox is refused" "ln -s '$SB/outside' \"\$HOME/.pi\"; hh_assert_sandboxed"
# golden-good: the assertion passes on an untouched sandbox
OUT=$(run 'hh_assert_sandboxed; echo fine' ""); eq "H5 golden-good: an untouched sandbox passes the assertion" "fine" "$OUT"

# H9 the sandbox can be deleted: safe_rm_rf refuses an ancestor of $HOME, so hh_release must lift that (golden-bad: without it, refused)
SAFE_RM_SRC=$HERE/../../scripts/lib/safe_rm.sh
OUT=$(run ". '$SAFE_RM_SRC'; export SAFE_RM_ALLOWED_ROOTS=\"\$HH_SB\"; safe_rm_rf \"\$HH_SB\" >/dev/null 2>&1; echo rc=\$? exists=\$([ -d \"\$HH_SB\" ] && echo yes || echo no)" "")
eq "H9 golden-bad: WITHOUT hh_release safe_rm_rf refuses to delete the sandbox (the leak the helper must prevent)" "rc=2 exists=yes" "$OUT"
OUT=$(run ". '$SAFE_RM_SRC'; export SAFE_RM_ALLOWED_ROOTS=\"\$HH_SB\"; hh_release; safe_rm_rf \"\$HH_SB\" >/dev/null 2>&1; echo rc=\$? exists=\$([ -d \"\$HH_SB\" ] && echo yes || echo no)" "")
eq "H9 golden-good: after hh_release safe_rm_rf deletes the sandbox" "rc=0 exists=no" "$OUT"

# H11 hh_assert_sandboxed refuses when hh_init was never called (golden-bad), so a test that lost its hh_init fails loudly
OUT=$(env HOME="$SB" bash -c ". '$HERE/hermetic_home.sh'; hh_assert_sandboxed; echo continued" 2>&1); RC=$?
if [ "$RC" -eq 2 ] && case "$OUT" in *"hh_init was not called"*) true ;; *) false ;; esac && case "$OUT" in *continued*) false ;; *) true ;; esac; then ok "H11 hh_assert_sandboxed without hh_init refuses (exit 2) and does not continue"; else nok "H11 got rc=$RC [$OUT]"; fi

# H10 the decoys: none of the guarded CLIs was reached by any case above (a PATH-order regression would reach one,
# harmlessly), and a needle proves the decoys DO log, so the 0 is an observation (§11.4.273).
eq "H10 no case above reached a CLI decoy (guardbin held first on PATH every time)" "0" "$(wc -l < "$DECOY_LOG" | tr -d ' ')"
OUT=$(DECOY_LOG="$SB/decoy-needle.log" run 'pi needle; npm needle' "--no-path-stubs" >/dev/null; wc -l < "$SB/decoy-needle.log" | tr -d ' ')
eq "H10 needle: with --no-path-stubs the decoys ARE reached and logged (2 calls)" "2" "$OUT"

printf 'test_hermetic_home: PASS %d FAIL %d\n' "$P" "$F"
[ "$F" -eq 0 ]
