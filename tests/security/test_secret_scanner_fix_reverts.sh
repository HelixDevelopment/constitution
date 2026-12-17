#!/usr/bin/env bash
# test_secret_scanner_fix_reverts.sh -- REVERT-mutation regression test for the
# three history-secret-scanner fixes: CON-423 (exact-match deadlock), CON-425
# (a refs/replace entry hides a secret) and CON-453 (git attributes / textconv
# hide a secret from the scanner).
#
# Purpose: the per-item suites (test_history_secret_scan_deadlock.sh,
# test_history_secret_scan_replace.sh, test_history_read_time_hiding.sh) prove
# the CURRENT script behaves; the mutation suites apply single-line text
# mutants. Neither runs the PRE-FIX revision of the script, so neither can show
# that the fix is what makes the difference. This test does exactly that, and
# is the canonical paired mutation for a landed fix (§1.1 / §11.4.115(F): the
# canonical mutation for a fix is the fix commit's revert). For each item it
# materialises the parent revision of the fix commit with `git show
# <pre-rev>:<path>`, runs the PRE-FIX script and the CURRENT script on the SAME
# fixture with the SAME arguments (the only difference is the script), and
# asserts BOTH halves: the pre-fix script shows the defect, the current script
# does not. A future revert of any of the three fixes (or of its preconditions)
# fails this test by construction.
#
# Usage: bash tests/security/test_secret_scanner_fix_reverts.sh
#          HSS_REV_BLOBS=2500    blobs in the CON-423 fixture (default 2500:
#                                enough to fill both 64 KiB pipes)
#          HSS_REV_TIMEOUT=45    bound for the pre-fix CON-423 run (a deadlock
#                                must fail in this many seconds, not hang)
#          SEC_TEST_FAILFAST=1   stop at the first failing case
# Inputs: the repository's own git history (the pre-fix revisions) and the
#         hermetic fixtures this script builds under a mktemp directory. No
#         network, no real secret, no real gitleaks (§11.4.289: the gitleaks
#         leg uses tests/security/fixtures/bin/gitleaks, i.e. gate-logic class,
#         and proves nothing about the real scanner binary).
# Outputs: one "ok"/"FAIL" line per case and a RESULT line; writes only inside
#          the mktemp directory, which is removed on exit.
# Side-effects: none outside the mktemp directory (safe_rm_rf on exit).
# Dependencies: git, jq, python3, timeout, a non-shallow checkout of the fix
#               commits (a shallow clone is SKIP-with-reason, exit 2, never a
#               PASS).
# Cross-references: scripts/security/history_secret_scan.sh (CON-423, CON-425,
#   CON-453), the per-item suites named above, docs/Issues.md CON-423/CON-425/
#   CON-453, §1.1, §11.4.115(F), §11.4.289.
# Exit: 0 all cases hold; 1 a case failed; 2 environment error or SKIP.
# shellcheck disable=SC2034  # RC and friends are read inside the eval'd checks
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
FIX="$here/tests/security/fixtures"
CUR="$here/scripts/security/history_secret_scan.sh"
NBLOBS="${HSS_REV_BLOBS:-2500}"
TMO="${HSS_REV_TIMEOUT:-45}"
# fix commit -> the item it closes. The PRE-FIX revision is the fix's parent.
FIX_423=5fed41df   # fix(security): history_secret_scan exact-match pass no longer deadlocks
FIX_425=778debdb   # fix(security): history scan reads stored objects, lists replace refs
FIX_453=4989c322   # fix(gitleaks): git attributes, textconv, grafts, shallow ... no longer hide secrets
for t in git jq python3 timeout; do command -v "$t" >/dev/null 2>&1 || { echo "env: $t missing" >&2; exit 2; }; done
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
mkdir -p "$tmp/log"
export SEC_TEST_LOG="$tmp/log"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1

n=0; bad=0
ok(){ n=$((n+1)); echo "ok   $n $1"; }
nok(){ n=$((n+1)); bad=$((bad+1)); echo "FAIL $n $1"; if [ "${SEC_TEST_FAILFAST:-}" = 1 ]; then echo "RESULT: failfast at $n"; exit 1; fi; }
check(){ if eval "$2"; then ok "$1"; else nok "$1"; fi; }
rv(){ python3 -I -c 'import secrets,sys;print(sys.argv[1]+secrets.token_hex(int(sys.argv[2])))' "$1" "$2"; }

# ---- materialise a pre-fix revision -----------------------------------------------------------------
# pre_copy FIX_REV LABEL -> echoes the path of the pre-fix copy, or empty when the
# revision is not in this checkout (shallow clone). The copy sits at the same
# scripts/security depth as the real script so its "$(dirname $0)/../lib"
# resolution reaches the real scripts/lib through a symlink.
mkdir -p "$tmp/tree/scripts/security" "$tmp/tree/scripts/gitleaks"
ln -s "$here/scripts/lib" "$tmp/tree/scripts/lib"
pre_copy(){
  local rev=$1 label=$2 dst="$tmp/tree/scripts/security/pre_$2.sh"
  git -C "${here:?}" cat-file -e "$rev:scripts/security/history_secret_scan.sh" 2>/dev/null || return 1
  git -C "${here:?}" show "$rev:scripts/security/history_secret_scan.sh" > "$dst" || return 1
  printf '%s' "$dst"
}
PRE=(); for m in "423 $FIX_423" "425 $FIX_425" "453 $FIX_453"; do
  set -- $m; item=$1; fixrev=$2
  prerev=$(git -C "${here:?}" rev-parse "$fixrev^" 2>/dev/null) || { echo "SKIP: $fixrev is not in this checkout (shallow clone); the revert halves cannot be run" >&2; exit 2; }
  p=$(pre_copy "$prerev" "$item") || { echo "SKIP: cannot read $prerev:scripts/security/history_secret_scan.sh" >&2; exit 2; }
  PRE[$item]=$p
  fixsha=$(git -C "${here:?}" rev-parse --short "$fixrev")
  printf '%s\n' "$fixsha" > "$tmp/fixsha_$item"
  # the two revisions MUST differ, or the "revert" proves nothing
  cmp -s "$p" "$CUR" && { echo "FAIL pre-fix copy for CON-$item is byte-identical to the current script; nothing to revert" >&2; exit 1; }
done
echo "pre-fix revisions: CON-423 $(git -C "${here:?}" rev-parse --short "$FIX_423^") · CON-425 $(git -C "${here:?}" rev-parse --short "$FIX_425^") · CON-453 $(git -C "${here:?}" rev-parse --short "$FIX_453^")"

# run VERSION OUTDIR [args...] -- VERSION is a script path; every run gets its own
# output directory and its own scanner argv log, everything else is identical.
run(){ local scr=$1 out=$2; shift 2; mkdir -p "$out"; : > "$SEC_TEST_LOG/gitleaks_argv.log"
  env ${EXTRA_ENV[@]+"${EXTRA_ENV[@]}"} PATH="$FIX/bin:$PATH" SCRATCH="$out" OUT="$out/out.tsv" \
    timeout -k 5 "$TMO" bash "$scr" "$@" > "$out/stdout" 2> "$out/stderr"; RC=$?; }
kcount(){ awk -F'\t' -v k="$1" '$1==k{print $2}' "$2/out.tsv.keys.tsv" 2>/dev/null; }
EXTRA_ENV=()

# ---- CON-423: the exact-match pass deadlocks on a repository with many blobs ------------------------
# Defect (pre-fix): every blob id is written into `git cat-file --batch` stdin
# before any reply is read; with NBLOBS ids both pipes fill and the run never
# returns (measured: it is still writing after the bound). Current: the pass
# ends and counts the value in exactly the blobs that hold it.
K423=$(rv kv 12); B423="$tmp/big"; git init -q "$B423"
python3 -I - "$NBLOBS" "$K423" <<'PY' | git -C "$tmp/big" fast-import --quiet
import sys
n, kv = int(sys.argv[1]), sys.argv[2]
out = sys.stdout.buffer
out.write(b"commit refs/heads/main\ncommitter t <t@t> 946684800 +0000\ndata 3\nbig\n")
for i in range(n):
    body = ("file %06d distinct filler line for the revert test %d\n" % (i, i * 7919)).encode()
    if i == 0 or i == n - 1:
        body += ("cfg=%s\n" % kv).encode()
    out.write(("M 100644 inline f/%06d.txt\ndata %d\n" % (i, len(body))).encode()); out.write(body); out.write(b"\n")
PY
nb=$(git -C "$B423" cat-file --batch-all-objects --batch-check='%(objecttype)' | grep -c '^blob$')
[ "$nb" -ge "$NBLOBS" ] || { echo "env: fixture has $nb blobs, wanted $NBLOBS" >&2; exit 2; }
KF="$tmp/keys.sh"; printf 'export KEY_A=%s\n' "$K423" > "$KF"; chmod 600 "$KF"
EXTRA_ENV=(); run "${PRE[423]}" "$tmp/r423b" --keys-file "$KF" "$B423"; rc423b=$RC
EXTRA_ENV=(); run "$CUR"       "$tmp/r423a" --keys-file "$KF" "$B423"; rc423a=$RC
check "CON-423 control: the fixture carries the value in 2 of $nb blobs (git grep -c over --no-replace-objects)" \
      '[ "$(git -C "$B423" --no-replace-objects grep -c -F -e "$K423" refs/heads/main -- | awk -F: "{s+=\$3} END{print s+0}")" = 2 ]'
check "CON-423 PRE-FIX $FIX_423^: the exact-match pass never returns (rc 124, the deadlock)" '[ "$rc423b" = 124 ] && [ ! -s "$tmp/r423b/out.tsv.keys.tsv" ]'
check "CON-423 CURRENT: the same input ends with rc 1 and KEY_A counted in exactly 2 blobs" '[ "$rc423a" = 1 ] && [ "$(kcount KEY_A "$tmp/r423a")" = 2 ]'
check "CON-423 the fix is what differs: the two runs did NOT reach the same verdict" '[ "$rc423b" != "$rc423a" ]'

# ---- CON-425: a refs/replace entry hides a secret blob ----------------------------------------------
# Defect (pre-fix): clone --mirror copies refs/replace/*, and the script never
# set GIT_NO_REPLACE_OBJECTS, so cat-file --batch answered with the clean blob
# and the run reported a CLEAN verdict about a blob that holds the value.
R425="$tmp/repo425"; git init -q "$R425"
K425=$(rv mykey 12); NR425=$(rv mykey 12)
printf 'AKIA=%s\n' "$K425" > "$R425/s.env"; printf 'clean filler line for the replacement blob body\n' > "$R425/clean.txt"
git -C "$R425" add -A; git -C "$R425" commit -qm 'add s.env with the value'
SB=$(git -C "$R425" --no-replace-objects rev-parse HEAD:s.env); CB=$(git -C "$R425" --no-replace-objects rev-parse HEAD:clean.txt)
git -C "$R425" replace "$SB" "$CB"
KF425="$tmp/keys425.sh"; printf 'export MYKEY=%s\nexport OTHER=%s\n' "$K425" "$NR425" > "$KF425"; chmod 600 "$KF425"
EXTRA_ENV=(); run "${PRE[425]}" "$tmp/r425b" --exact-only --keys-file "$KF425" "$R425"; rc425b=$RC
EXTRA_ENV=(); run "$CUR"       "$tmp/r425a" --exact-only --keys-file "$KF425" "$R425"; rc425a=$RC
check "CON-425 control: the replacement is real (cat-file follows it, --no-replace-objects shows the value)" \
      '[ "$(git -C "$R425" cat-file blob "$SB" | grep -c -F -e "$K425")" = 0 ] && [ "$(git -C "$R425" --no-replace-objects cat-file blob "$SB" | grep -c -F -e "$K425")" = 1 ]'
check "CON-425 PRE-FIX $FIX_425^: rc 0 and MYKEY=0 -- a CLEAN verdict about a blob that holds the value (false PASS)" \
      '[ "$rc425b" = 0 ] && [ "$(kcount MYKEY "$tmp/r425b")" = 0 ]'
check "CON-425 CURRENT: rc 1, MYKEY=1 and the replace ref listed (nothing hidden)" \
      '[ "$rc425a" = 1 ] && [ "$(kcount MYKEY "$tmp/r425a")" = 1 ] && [ "$(wc -l < "$tmp/r425a/out.tsv.replace.tsv")" = 1 ]'
check "CON-425 the fix is what differs: the two runs did NOT reach the same verdict" '[ "$rc425b" != "$rc425a" ]'

# ---- CON-453: a caller attribute source hides a secret from the scanner ------------------------------
# Defect (pre-fix): the scanner passed `--log-opts="--all -m"` and did not clear
# GIT_ATTR_SOURCE / the global attribute files, so `git log -p` honoured
# `s.env -diff` from the caller's $XDG_CONFIG_HOME/git/attributes and the added
# line never reached the scanner: findings=0, exit 0 (false PASS).
R453="$tmp/repo453"; git init -q "$R453"
TOK=$(python3 -I -c 'import secrets,string;a=string.ascii_letters+string.digits;print("ghp_"+"".join(secrets.choice(a) for _ in range(36)))')
printf 'API_TOKEN=%s\n' "$TOK" > "$R453/s.env"
git -C "$R453" add -A; git -C "$R453" commit -qm 'add s.env with a token (history only)'
rm "$R453/s.env"; git -C "$R453" add -A; git -C "$R453" commit -qm 'remove s.env'
mkdir -p "$tmp/xdg/git"; printf 's.env -diff\n' > "$tmp/xdg/git/attributes"
EXTRA_ENV=(XDG_CONFIG_HOME="$tmp/xdg"); run "${PRE[453]}" "$tmp/r453b" "$R453"; rc453b=$RC; argv453b=$(cat "$SEC_TEST_LOG/gitleaks_argv.log")
EXTRA_ENV=(XDG_CONFIG_HOME="$tmp/xdg"); run "$CUR"       "$tmp/r453a" "$R453"; rc453a=$RC; argv453a=$(cat "$SEC_TEST_LOG/gitleaks_argv.log")
findings(){ awk -F'\t' 'NR>0 && $0 !~ /^$/ {c++} END{print c+0}' "$1/out.tsv" 2>/dev/null; }
check "CON-453 control: the value IS in the history (git log -p --all -m --text shows it)" \
      '[ "$(git -C "$R453" log -p -U0 --all -m --text | grep -c -F -e "$TOK")" -ge 1 ]'
check "CON-453 control: the caller attribute source really hides it (git log -p --all -m without --text shows nothing)" \
      '[ "$(XDG_CONFIG_HOME="$tmp/xdg" git -C "$R453" log -p -U0 --all -m | grep -c -F -e "$TOK")" = 0 ]'
check "CON-453 PRE-FIX $FIX_453^: findings=0, rc 0 -- a CLEAN verdict while the token is in history (false PASS)" \
      '[ "$rc453b" = 0 ] && [ "$(findings "$tmp/r453b")" = 0 ] && case "$argv453b" in *--text*) false;; *) true;; esac'
check "CON-453 CURRENT: the same input finds it (rc 1, the token in one finding) with --text --no-textconv in the log options" \
      '[ "$rc453a" = 1 ] && [ "$(findings "$tmp/r453a")" -ge 1 ] && case "$argv453a" in *"--text --no-textconv"*) true;; *) false;; esac'
check "CON-453 the fix is what differs: the two runs did NOT reach the same verdict" '[ "$rc453b" != "$rc453a" ]'

echo "RESULT: $((n-bad))/$n passed (pre-fix revisions reverted in place; scanner: fake, gate-logic class §11.4.289)"
[ "$bad" = 0 ]
