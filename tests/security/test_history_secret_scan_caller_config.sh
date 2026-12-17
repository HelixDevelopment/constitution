#!/usr/bin/env bash
# test_history_secret_scan_caller_config.sh -- hermetic tests for the caller
# git-config isolation of scripts/security/history_secret_scan.sh (CON-438).
#
# Purpose: the script scrubbed the caller's repository-locating git variables
# but left the caller's CONFIG sources in force: GIT_CONFIG_GLOBAL,
# GIT_CONFIG_SYSTEM, GIT_CONFIG_PARAMETERS and GIT_CONFIG_COUNT/KEY_n/VALUE_n
# all reached `git clone`, so a config the caller supplies could point the scan
# at a DIFFERENT repository. The measured effect (before the fix) was a silent
# false-clean verdict: the named remote held a value the keys file asks about,
# the redirect made the mirror hold a clean repository instead, and the run
# exited 0 with that value counted 0 times. A clean verdict that describes
# another repository is the worst shape of this class, so the script now
# neutralises every caller config source and the run reads the repository it
# was given.
#
# Each case drives the REAL script (--exact-only, so no scanner binary is
# needed) against two throwaway repositories built under mktemp: one holding
# the value, one not. The redirect config maps the first to the second.
# Gate-logic tests only (section 11.4.289); fabricated values are random per
# run and built with python3 (no value-shaped literal in this file), and the
# value is asserted to be REDACTED from the run's output and report files.
#
# Usage: bash tests/security/test_history_secret_scan_caller_config.sh
#        HSS_SCRIPT=/path/to/copy bash ...   (run against another copy, e.g. a mutant)
#        SEC_TEST_FAILFAST=1 stops at the first failing case
# Exit: 0 all cases hold; 1 a case failed; 2 environment error.
# shellcheck disable=SC2034  # RC is read inside the eval'd check strings
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
for _gx_v in GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_ATTR_SOURCE; do unset "$_gx_v"; done; unset _gx_v  # extra variables this file clears beyond the canonical list (CON-653)
i=0; while : ; do _k="GIT_CONFIG_KEY_$i"; _v="GIT_CONFIG_VALUE_$i"; [ -n "${!_k+x}${!_v+x}" ] || break; unset "$_k" "$_v"; i=$((i+1)); done; unset i _k _v
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
SCRIPT="${HSS_SCRIPT:-$here/scripts/security/history_secret_scan.sh}"
[ -f "$SCRIPT" ] || { echo "env: script not found: $SCRIPT" >&2; exit 2; }
for t in git python3 timeout; do command -v "$t" >/dev/null 2>&1 || { echo "env: $t missing" >&2; exit 2; }; done
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
# The fixtures and every baseline run below use no caller config at all; a
# case then adds exactly one injection.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
n=0; bad=0
ok(){ n=$((n+1)); echo "ok   $n $1"; }
nok(){ n=$((n+1)); bad=$((bad+1)); echo "FAIL $n $1"; sed 's/^/     | /' "$tmp/out" "$tmp/err" | head -20; if [ "${SEC_TEST_FAILFAST:-}" = 1 ]; then echo "RESULT: failfast at $n"; exit 1; fi; }
check(){ if eval "$2"; then ok "$1"; else nok "$1"; fi; }

# Random per run: the value the keys file asks about.
FV=$(python3 -I -c 'import secrets;print("ccfg"+secrets.token_hex(12))')

# REAL holds the value in a commit the scan must find; DECOY is a clean
# repository with the same file name, so a redirect to it looks plausible.
REAL="$tmp/real"; git init -q "$REAL"; printf 'MYKEY=%s\n' "$FV" > "$REAL/s.env"; git -C "$REAL" add s.env; git -C "$REAL" commit -qm s
DECOY="$tmp/decoy"; git init -q "$DECOY"; printf 'MYKEY=not-the-value\n' > "$DECOY/s.env"; git -C "$DECOY" add s.env; git -C "$DECOY" commit -qm s
# Fixture self-check: the value really is in REAL's history and not in DECOY's.
[ "$(git -C "$REAL" log -p --all | grep -cF "$FV")" -ge 1 ] || { echo "env: fixture does not hold the value" >&2; exit 2; }
[ "$(git -C "$DECOY" log -p --all | grep -cF "$FV")" -eq 0 ] || { echo "env: decoy holds the value" >&2; exit 2; }

KF="$tmp/keys.sh"; printf 'export MYKEY=%s\n' "$FV" > "$KF"; chmod 600 "$KF"
EVIL="$tmp/evil.gitconfig"
printf '[url "file://%s"]\n\tinsteadOf = file://%s\n' "$DECOY" "$REAL" > "$EVIL"
SCR="$tmp/scratch"; mkdir -p "$SCR"
run(){ # URL, then the env assignments of the case
  local url=$1; shift
  rm -f "$SCR"/*.tsv
  env SCRATCH="$SCR" OUT="$SCR/out.tsv" "$@" timeout -k 5 120 bash "$SCRIPT" --exact-only --keys-file "$KF" "$url" > "$tmp/out" 2> "$tmp/err"; RC=$?
}
kcount(){ awk -F'\t' -v k="$1" '$1==k{print $2}' "$SCR/out.tsv.keys.tsv" 2>/dev/null; }
# The value must never be printed, in any case: detection must not become a leak.
redacted(){ ! grep -rqF -e "$FV" "$tmp/out" "$tmp/err" "$SCR" 2>/dev/null; }

# ---- the given repository is the one scanned --------------------------------------------------------
run "file://$REAL"
check "baseline, no caller config: exit 1 and MYKEY counted 1 (the fixture is found)" \
  '[ $RC -eq 1 ] && [ "$(kcount MYKEY)" = 1 ]'
check "baseline: the value is redacted from stdout, stderr and every report file" 'redacted'

# Negative control: the decoy scanned as itself is clean, so a clean verdict in
# the cases below is a FALSE clean produced by the redirect, not a real one.
run "file://$DECOY"
check "negative control: the decoy repository scanned as itself is exit 0 with MYKEY counted 0" \
  '[ $RC -eq 0 ] && [ "$(kcount MYKEY)" = 0 ]'

# ---- one caller config source at a time -------------------------------------------------------------
# A redirect declared at any config level the caller controls must not move the
# scan to another repository: the run reads the repository it was given.
run "file://$REAL" GIT_CONFIG_GLOBAL="$EVIL"
check "GIT_CONFIG_GLOBAL redirect: exit 1 and MYKEY counted 1 (the caller config did not move the scan)" \
  '[ $RC -eq 1 ] && [ "$(kcount MYKEY)" = 1 ]'
# GIT_CONFIG_NOSYSTEM is emptied for this case: this test runs with it set,
# which would neutralise the system level before the script ever sees it.
run "file://$REAL" GIT_CONFIG_NOSYSTEM= GIT_CONFIG_SYSTEM="$EVIL"
check "GIT_CONFIG_SYSTEM redirect: exit 1 and MYKEY counted 1" \
  '[ $RC -eq 1 ] && [ "$(kcount MYKEY)" = 1 ]'
run "file://$REAL" GIT_CONFIG_PARAMETERS="'url.file://$DECOY.insteadOf'='file://$REAL'"
check "GIT_CONFIG_PARAMETERS redirect: exit 1 and MYKEY counted 1" \
  '[ $RC -eq 1 ] && [ "$(kcount MYKEY)" = 1 ]'
run "file://$REAL" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.file://$DECOY.insteadOf" GIT_CONFIG_VALUE_0="file://$REAL"
check "GIT_CONFIG_COUNT/KEY_0/VALUE_0 redirect: exit 1 and MYKEY counted 1" \
  '[ $RC -eq 1 ] && [ "$(kcount MYKEY)" = 1 ]'
check "no case printed the value" 'redacted'

# ---- a caller core.attributesFile cannot hide the content either ------------------------------------
# The attributes class is the scanner leg (git log -p), so it needs a scanner.
# A stub scanner is enough to prove the SCRIPT neutralises the caller's
# attributes source for the process it starts: the stub reports the
# GIT_ATTR_SOURCE and GIT_CONFIG_GLOBAL it inherited, and the case asserts the
# scan passed it a neutralised environment.
STUB="$tmp/stub"; mkdir -p "$STUB"
cat > "$STUB/gitleaks" <<EOF
#!/usr/bin/env bash
rep=""; prev=""
for a in "\$@"; do [ "\$prev" = "-r" ] && rep="\$a"; prev="\$a"; done
printf '%s|%s\\n' "\${GIT_ATTR_SOURCE:-}" "\${GIT_CONFIG_GLOBAL:-}" > "$tmp/stub_env"
[ -n "\$rep" ] && printf '[]\\n' > "\$rep"
exit 0
EOF
chmod +x "$STUB/gitleaks"
# GIT_ATTR_SOURCE takes a tree-ish (a path is refused by git itself), so the
# case sets it to HEAD: valid everywhere, and still a caller attribute source
# the scan must not pass on.
ATTR_SOURCE=HEAD
rm -f "$tmp/stub_env"
env SCRATCH="$SCR" OUT="$SCR/out.tsv" GIT_ATTR_SOURCE="$ATTR_SOURCE" GIT_CONFIG_GLOBAL="$EVIL" PATH="$STUB:$PATH" \
  timeout -k 5 120 bash "$SCRIPT" --keys-file "$KF" "file://$REAL" > "$tmp/out" 2> "$tmp/err"; RC=$?
inherited=""
[ -s "$tmp/stub_env" ] && inherited=$(cat "$tmp/stub_env")
inherited_attr=${inherited%%|*}
inherited_cfg=${inherited##*|}
if [ -z "$inherited" ]; then
  bad=$((bad+1)); n=$((n+1)); echo "FAIL $n the stub scanner did not record its environment (rc=$RC)"
elif [ -z "$inherited_attr" ] && { [ -z "$inherited_cfg" ] || [ "$inherited_cfg" = /dev/null ]; }; then
  ok "the scanner process inherits no caller attributes source and no caller global config (GIT_ATTR_SOURCE empty, GIT_CONFIG_GLOBAL ${inherited_cfg:-empty})"
else
  bad=$((bad+1)); n=$((n+1)); echo "FAIL $n the scanner process inherits no caller attributes source and no caller global config (GIT_ATTR_SOURCE=${inherited_attr} GIT_CONFIG_GLOBAL=${inherited_cfg})"
fi

echo "RESULT: $((n-bad))/$n passed"
[ "$bad" -eq 0 ]
