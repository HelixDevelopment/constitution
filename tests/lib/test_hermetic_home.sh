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
#   H11 hh_assert_sandboxed without hh_init refuses; H12 hh_init refuses /, the account home, an ancestor, a read-only or missing dir
#   H13 every one of the 10 guarded CLIs has a stub (exit 97, counted); H14 the assertion catches a removed stub / guardbin not first
#   H15 every config variable is unset and a re-set one is refused; H16 containment is exact (no string-prefix match)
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
for t in pi claude kimi opencode codex gemini kilo qwen npm npx; do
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
refused "H5 HOME = the account home is refused (by the passwd-home equality, not incidentally by a later check)" "builtin trap - DEBUG; export HOME='$PH'; hh_assert_sandboxed" "is the account home or empty"
refused "H5 HOME=/ is refused by the same rule (not incidentally by the containment check)" "builtin trap - DEBUG; export HOME=/; hh_assert_sandboxed" "is the account home or empty"
refused "H5 an empty HOME is refused" "builtin trap - DEBUG; export HOME=; hh_assert_sandboxed" "is the account home or empty"
refused "H5 HOME outside the sandbox is refused" "builtin trap - DEBUG; export HOME=/tmp; hh_assert_sandboxed"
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


# ── round 6 (structural): the helper FAILS CLOSED, and its proofs name every member (F-R5-2/-3) ──
# H12 refusals of an unsafe sandbox: root, account home, an ancestor of it, an unwritable dir, a missing dir.
# (A decoy-first PATH is in force for every run(), so a regression still cannot reach a real CLI.)
PHP=$(dirname "$PH")
refuse_init() { # <label> <sandbox path expression> <fragment>
    local out rc; out=$(env PATH="$SB/decoybin:$PATH" DECOY_LOG="$DECOY_LOG" bash -c ". '$HERE/hermetic_home.sh'; hh_init $2; echo continued" 2>&1); rc=$?
    if [ "$rc" -eq 2 ] && case "$out" in *"$3"*) true ;; *) false ;; esac && case "$out" in *continued*) false ;; *) true ;; esac; then ok "$1"; else nok "$1 (rc=$rc out=[$out])"; fi
}
refuse_init "H12 hh_init refuses / as the sandbox" "/" "the sandbox is /"
refuse_init "H12 hh_init refuses the account home as the sandbox" "'$PH'" "is the account home"
refuse_init "H12 hh_init refuses an ancestor of the account home ($PHP)" "'$PHP'" "is an ancestor of the account home"
mkdir -p "$SB/ro"; chmod 555 "$SB/ro"
refuse_init "H12 hh_init refuses a read-only directory" "'$SB/ro'" "not writable"
chmod 755 "$SB/ro"
refuse_init "H12 hh_init refuses a missing directory" "'$SB/nope-missing'" "existing sandbox directory"
# H13 every guard stub exists, is executable, exits 97 and is counted — the CLI list is spelled out HERE, not read from the helper.
FULLSET="pi claude kimi opencode codex gemini kilo qwen npm npx"
OUT=$(run 'for t in '"$FULLSET"'; do [ -x "$HH_SB/guardbin/$t" ] || echo "MISSING:$t"; "$t" x >/dev/null 2>&1; echo "rc:$t=$?"; done; hh_guard_calls' "")
miss=$(printf '%s\n' "$OUT" | grep -c '^MISSING:'); bad=$(printf '%s\n' "$OUT" | grep '^rc:' | grep -vc '=97$')
[ "$miss" -eq 0 ] && [ "$bad" -eq 0 ] && eq "H13 all 10 guarded CLIs have a stub that exits 97, and all 10 calls are counted" "10" "$(printf '%s' "$OUT" | tail -n 1)" || nok "H13 missing=$miss not-97=$bad out=[$OUT]"
# H14 the assertion itself catches a removed stub, a guardbin that is not first, and a config variable that is set again
for t in $FULLSET; do
    refused "H14 hh_assert_sandboxed refuses when the guard stub for $t is gone" "rm -f "\$HH_SB/guardbin/$t"; hh_assert_sandboxed" "guard stub $t is missing"
done
refused "H14 hh_assert_sandboxed refuses when guardbin is not first on PATH" 'export PATH="/usr/bin:$PATH"; hh_assert_sandboxed' "guardbin is not first"
# H15 every config variable the sandbox unsets is unset (caller's value never survives) and the assertion refuses a re-set one
for v in PI_CODING_AGENT_DIR CLAUDE_CONFIG_DIR OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME; do
    OUT=$(env "$v=/decoy/$v" PATH="$SB/decoybin:$PATH" DECOY_LOG="$DECOY_LOG" bash -c ". '$HERE/hermetic_home.sh'; hh_init '$(mktemp -d "$SB/u.XXXXXX")'; printf %s \"\${$v-unset}\"" 2>&1)
    eq "H15 a caller's $v does not survive hh_init" "unset" "$OUT"
done
for v in OPENCODE_CONFIG OPENCODE_CONFIG_DIR CODEX_HOME GEMINI_CLI_HOME CLAUDE_CONFIG_DIR; do
    refused "H15 hh_assert_sandboxed refuses a re-set $v" "export $v=/x; hh_assert_sandboxed" "$v is set"
done
# H16 containment is EXACT: a sibling path that merely shares the sandbox as a string prefix is outside it
for v in HOME PI_CODING_AGENT_DIR XDG_CONFIG_HOME npm_config_cache npm_config_prefix; do
    refused "H16 $v at the sibling \${sb}-x (string prefix, not contained) is refused" "builtin trap - DEBUG; export $v=\"\${HH_SB}-x\"; hh_assert_sandboxed" "$v="
done
# H16b containment is judged on the RESOLVED path: a textually-contained symlink or `..` that leaves the sandbox is refused
refused "H16b a symlink inside the sandbox that points outside it is refused (resolved, not textual)" 'ln -s /tmp "$HH_SB/hh_xdg/escape"; export XDG_DATA_HOME="$HH_SB/hh_xdg/escape"; hh_assert_sandboxed' "XDG_DATA_HOME="
refused "H16b a ../ climb out of the sandbox is refused (resolved, not textual)" 'export XDG_CACHE_HOME="$HH_SB/hh_xdg/../../outside-x"; hh_assert_sandboxed' "XDG_CACHE_HOME="
refused "H16 a variable equal to the sandbox itself is refused (a variable must be a CHILD)" 'export XDG_DATA_HOME="$HH_SB"; hh_assert_sandboxed' "XDG_DATA_HOME="

# H11 hh_assert_sandboxed refuses when hh_init was never called (golden-bad), so a test that lost its hh_init fails loudly
OUT=$(env HOME="$SB" bash -c ". '$HERE/hermetic_home.sh'; hh_assert_sandboxed; echo continued" 2>&1); RC=$?
if [ "$RC" -eq 2 ] && case "$OUT" in *"hh_init was not called"*) true ;; *) false ;; esac && case "$OUT" in *continued*) false ;; *) true ;; esac; then ok "H11 hh_assert_sandboxed without hh_init refuses (exit 2) and does not continue"; else nok "H11 got rc=$RC [$OUT]"; fi

# ── round 7 (F-S1-1/-3/-4/-5/-6): the proof is of INHERITED state and the self-test never reaches the real account ──
# F-S1-3 every one of the CLIs this file can call has a decoy first on PATH (above) and the check below fails CLOSED if a REAL one resolves.
for t in $FULLSET; do
    r=$(PATH="$SB/decoybin:$PATH" command -v "$t"); [ "$r" = "$SB/decoybin/$t" ] || { nok "H18 a real $t resolves ahead of the decoy: $r"; }
done
ok "H18 all 10 decoys resolve first on the poisoned PATH (a real CLI resolving would have printed a FAIL above)"
# F-S1-4 a FAKE account home: getent/python3 answer with a throwaway dir, so the escape cases below prove the refusal WITHOUT the caller's real
# account home being the thing exposed. getent is shimmed on PATH; the real binary is never needed.
FAKEACC=$SB/fakeacct; mkdir -p "$FAKEACC" "$SB/shim"
printf '#!/bin/sh\nprintf "%%s:x:%s:%s::%s:/bin/sh\\n" "$2" "$(id -u)" "$(id -g)" "%s"\n' "$(id -un)" "$FAKEACC" > "$SB/shim/getent" 2>/dev/null || true
printf '#!/bin/sh\necho "fake:x:1000:1000::%s:/bin/sh"\n' "$FAKEACC" > "$SB/shim/getent"; chmod +x "$SB/shim/getent"
FAKE_RUN() { # <script> — runs with the shimmed account home and a fresh sandbox
    local d; d=$(mktemp -d "$SB/run.XXXXXX"); RUN_SB=$d
    env PATH="$SB/shim:$SB/decoybin:$PATH" DECOY_LOG="$DECOY_LOG" HH_TEST_SB="$d" HOME="$FAKEACC" bash -c ". '$HERE/hermetic_home.sh'; hh_init \"\$HH_TEST_SB\"; $1" 2>&1
}
# H17 the five escape forms (reviewer fixtures): a change of HOME / a write to the account home after hh_init is caught by the FILESYSTEM RESULT
# (the account-home signature at EXIT) or by the DEBUG trap, whatever the shell form used: subshell, command substitution, pipeline, background, later reassignment.
printf 'keep\n' > "$FAKEACC/.bashrc"
for form in 'export HOME='"$FAKEACC"';: ' '( export HOME='"$FAKEACC"'; : )' 'x=$(export HOME='"$FAKEACC"'; echo y)' ': | export HOME='"$FAKEACC" 'export HOME='"$FAKEACC"' &' 'HOME='"$FAKEACC"' bash -c "echo leak > $HOME/.bashrc"'; do
    OUT=$(FAKE_RUN "$form; wait; echo leak > $FAKEACC/.npmrc; echo continued"); RC=$?
    # the form must never end as a clean pass: the account-home .npmrc is untouched, or the run ended non-zero (refused)
    if [ ! -e "$FAKEACC/.npmrc" ] || [ "$RC" -ne 0 ]; then ok "H17 form [$form]: not a clean pass (rc=$RC)"; else nok "H17 form [$form] wrote the account home and ended rc=0"; fi
    rm -f "$FAKEACC/.npmrc"
done
OUT=$(FAKE_RUN 'echo leak > "'"$FAKEACC"'/.npmrc"; echo continued'); RC=$?
if [ "$RC" -eq 99 ]; then ok "H17 a direct write to the account home (path saved before hh_init) is caught at EXIT (rc=99)"; else nok "H17 direct write rc=$RC out=[$OUT]"; fi
rm -f "$FAKEACC/.npmrc"
OUT=$(FAKE_RUN 'x=$(hh_init "$HH_SB" 2>&1; echo after)'); RC=$?
[ "$RC" -ne 0 ] && ok "H17 a nested hh_init in a command substitution is refused (rc=$RC)" || nok "H17 nested hh_init rc=0"
OUT=$(env PATH="$SB/shim:$SB/decoybin:$PATH" DECOY_LOG="$DECOY_LOG" HOME="$FAKEACC" bash -c ". '$HERE/hermetic_home.sh'; x=\$(hh_init '$(mktemp -d "$SB/n.XXXXXX")' 2>&1); echo body-ran" 2>&1); RC=$?
case "$OUT" in *body-ran*) nok "H17 hh_init inside a command substitution let the body continue [$OUT]" ;; *) ok "H17 hh_init inside a command substitution stops the top-level shell (rc=$RC)" ;; esac
# H17b a bare change of HOME (no write at all) is stopped by the DEBUG trap at once; H5f the account-home rule with the FAKE account home
OUT=$(FAKE_RUN 'export HOME=/elsewhere; echo continued'); RC=$?
if [ "$RC" -eq 99 ] && case "$OUT" in *continued*) false ;; *) true ;; esac; then ok "H17b a bare HOME change stops the shell (rc=99, body did not continue)"; else nok "H17b rc=$RC out=[$OUT]"; fi
OUT=$(FAKE_RUN 'builtin trap - DEBUG; export HOME='"$FAKEACC"'; hh_assert_sandboxed'); RC=$?
if [ "$RC" -eq 2 ] && case "$OUT" in *"is the account home or empty"*) true ;; *) false ;; esac; then ok "H5f HOME = the FAKE account home is refused by the passwd-home equality"; else nok "H5f rc=$RC out=[$OUT]"; fi
# H19 getent unanswered ⇒ refuse (exit 2) instead of falling back to \$HOME (F-S1-5): an empty-answer shim on PATH, python also blocked via -I-free env
printf '#!/bin/sh\nexit 2\n' > "$SB/shim/getent_none"; mkdir -p "$SB/shimnone"; cp "$SB/shim/getent_none" "$SB/shimnone/getent"; cp "$SB/shim/getent_none" "$SB/shimnone/python3"; chmod +x "$SB/shimnone/getent" "$SB/shimnone/python3"
OUT=$(env PATH="$SB/shimnone:$SB/decoybin:$PATH" HH_NO_PY=1 DECOY_LOG="$DECOY_LOG" HOME="$FAKEACC" bash -c ". '$HERE/hermetic_home.sh'; hh_init '$(mktemp -d "$SB/g.XXXXXX")'; echo continued" 2>&1); RC=$?
case "$OUT" in *continued*) nok "H19 hh_init continued although the account home could not be determined [$OUT]" ;; *) ok "H19 hh_init does not continue when the account home is unknown (rc=$RC)" ;; esac
# H20 a stray HH_CENSUS_PROBE in the caller's environment is ignored (no unarmed exit 87) — F-S1-6
OUT=$(env HH_CENSUS_PROBE="$SB/stray" PATH="$SB/shim:$SB/decoybin:$PATH" HOME="$FAKEACC" bash -c ". '$HERE/hermetic_home.sh'; hh_init '$(mktemp -d "$SB/s.XXXXXX")'; echo continued" 2>&1); RC=$?
if [ "$RC" -eq 0 ] && case "$OUT" in *continued*) true ;; *) false ;; esac; then ok "H20 a stray HH_CENSUS_PROBE does not stop or fake-pass the suite (rc=0, body ran)"; else nok "H20 stray probe rc=$RC out=[$OUT]"; fi

# H10 the decoys: none of the guarded CLIs was reached by any case above (a PATH-order regression would reach one,
# harmlessly), and a needle proves the decoys DO log, so the 0 is an observation (§11.4.273).
eq "H10 no case above reached a CLI decoy (guardbin held first on PATH every time)" "0" "$(wc -l < "$DECOY_LOG" | tr -d ' ')"
OUT=$(DECOY_LOG="$SB/decoy-needle.log" run 'pi needle; npm needle' "--no-path-stubs" >/dev/null; wc -l < "$SB/decoy-needle.log" | tr -d ' ')
eq "H10 needle: with --no-path-stubs the decoys ARE reached and logged (2 calls)" "2" "$OUT"

printf 'test_hermetic_home: PASS %d FAIL %d\n' "$P" "$F"
[ "$F" -eq 0 ]
