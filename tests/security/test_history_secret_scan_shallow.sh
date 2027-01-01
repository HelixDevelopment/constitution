#!/usr/bin/env bash
# test_history_secret_scan_shallow.sh -- hermetic tests for the shallow-source
# refusal of scripts/security/history_secret_scan.sh (CON-437).
#
# Purpose: when the scanned remote is itself a shallow clone, `git clone
# --mirror` produces a shallow mirror and `git log --all` stops at the shallow
# commits, so history before the graft is NEVER scanned. The needles are fresh
# root commits, so they are still found and the run looks healthy: before the
# refusal existed the verdict was a silent CLEAN for a repository whose older
# history holds the value the keys file asks about. The script now refuses such
# a run with exit 3 (BLIND) and names the reason; this test drives the real
# script on a throwaway shallow clone built under mktemp, plus the two controls
# that make the case mean something: the same source scanned with its full
# history IS found (so the value really is in the fixture), and a copy of the
# script with the refusal removed reports exit 0 with the value counted 0 times
# (so the case really depends on the refusal).
#
# Gate-logic tests only (section 11.4.289): --exact-only, so no scanner binary
# is needed; local repositories, real git and python3. The value is random per
# run and built with python3 (no value-shaped literal in this file), and it is
# asserted to be REDACTED from every output and report file.
#
# Usage: bash tests/security/test_history_secret_scan_shallow.sh
#        HSS_SCRIPT=/path/to/copy bash ...   (run against another copy, e.g. a mutant)
#        SEC_TEST_FAILFAST=1 stops at the first failing case
# Exit: 0 all cases hold; 1 a case failed; 2 environment error.
# shellcheck disable=SC2034  # RC is read inside the eval'd check strings
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
for _gx_v in GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_ATTR_SOURCE; do unset "$_gx_v"; done; unset _gx_v  # extra variables this file clears beyond the canonical list (CON-653)
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
SCRIPT="${HSS_SCRIPT:-$here/scripts/security/history_secret_scan.sh}"
[ -f "$SCRIPT" ] || { echo "env: script not found: $SCRIPT" >&2; exit 2; }
for t in git python3 timeout; do command -v "$t" >/dev/null 2>&1 || { echo "env: $t missing" >&2; exit 2; }; done
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
n=0; bad=0
ok(){ n=$((n+1)); echo "ok   $n $1"; }
nok(){ n=$((n+1)); bad=$((bad+1)); echo "FAIL $n $1"; sed 's/^/     | /' "$tmp/out" "$tmp/err" | head -20; if [ "${SEC_TEST_FAILFAST:-}" = 1 ]; then echo "RESULT: failfast at $n"; exit 1; fi; }
check(){ if eval "$2"; then ok "$1"; else nok "$1"; fi; }

FV=$(python3 -I -c 'import secrets;print("shal"+secrets.token_hex(12))')

# The source: the value sits in the FIRST commit, then three ordinary commits,
# then the only other change removes it. A depth-1 clone keeps just the newest
# commit, so the value is behind the graft.
SRC="$tmp/src"; git init -q "$SRC"
printf 'MYKEY=%s\n' "$FV" > "$SRC/s.env"; git -C "$SRC" add s.env; git -C "$SRC" commit -qm s
for i in 1 2 3; do printf 'x%s\n' "$i" > "$SRC/f$i.txt"; git -C "$SRC" add "f$i.txt"; git -C "$SRC" commit -qm "c$i"; done
git -C "$SRC" rm -q s.env; git -C "$SRC" commit -qm remove

# The scanned "remote": a shallow clone of the source, and a full clone as the control.
SHALLOW="$tmp/shallow"; git clone -q --depth 1 "file://$SRC" "$SHALLOW"
FULL="$tmp/full"; git clone -q "file://$SRC" "$FULL"
[ -e "$SHALLOW/.git/shallow" ] || { echo "env: the shallow clone is not shallow" >&2; exit 2; }
# Fixture self-check: the value is in the full history and NOT in the shallow one.
[ "$(git -C "$FULL" log -p --all | grep -cF "$FV")" -ge 1 ] || { echo "env: the fixture does not hold the value" >&2; exit 2; }
[ "$(git -C "$SHALLOW" log -p --all | grep -cF "$FV")" -eq 0 ] || { echo "env: the shallow clone still holds the value" >&2; exit 2; }

KF="$tmp/keys.sh"; printf 'export MYKEY=%s\n' "$FV" > "$KF"; chmod 600 "$KF"
SCR="$tmp/scratch"; mkdir -p "$SCR"
run(){ # SCRIPT URL
  local s=$1 url=$2
  rm -f "$SCR"/*.tsv
  env SCRATCH="$SCR" OUT="$SCR/out.tsv" SAFE_RM="$here/scripts/lib/safe_rm.sh" \
    timeout -k 5 120 bash "$s" --exact-only --keys-file "$KF" "$url" > "$tmp/out" 2> "$tmp/err"; RC=$?
}
kcount(){ awk -F'\t' -v k="$1" '$1==k{print $2}' "$SCR/out.tsv.keys.tsv" 2>/dev/null; }
redacted(){ ! grep -rqF -e "$FV" "$tmp/out" "$tmp/err" "$SCR" 2>/dev/null; }

# ---- control: the same source with its full history is scanned and found ---------------
run "$SCRIPT" "file://$FULL"
check "control, full history: exit 1 and MYKEY counted 1 (the value really is in the fixture)" \
  '[ $RC -eq 1 ] && [ "$(kcount MYKEY)" = 1 ]'
check "control: the value is redacted from stdout, stderr and every report file" 'redacted'

# ---- the refusal ----------------------------------------------------------------------
run "$SCRIPT" "file://$SHALLOW"
check "shallow source: exit 3 (BLIND), never a clean verdict" '[ $RC -eq 3 ]'
check "shallow source: the run names the shallow mirror as the reason" \
  'grep -q "shallow-source" "$tmp/out"'
check "shallow source: no key count is reported, so nothing reads as a searched-and-clean value" \
  '[ ! -s "$SCR/out.tsv.keys.tsv" ]'
check "shallow source: the value is redacted from stdout, stderr and every report file" 'redacted'

# ---- paired mutation: without the refusal the case would not exist ---------------------
# The guard is only worth its cost if removing it makes the test fail, so the test
# builds that mutant itself and asserts the silent clean verdict comes back.
MUT="$tmp/mut"; mkdir -p "$MUT"; cp -R "$here/scripts" "$here/config" "$MUT/" 2>/dev/null
python3 -I - "$MUT/scripts/security/lib/scan_engine.py" <<'EOF2' || { echo "env: cannot build the paired mutant" >&2; exit 2; }
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
k = 'o.add("shallow-source", "source repository is shallow")'
if k not in t:
    sys.exit(1)
i = t.index(k, t.index("def _main_h"))
k2 = "\n            keys = None"
assert t[i+len(k):i+len(k)+len(k2)] == k2
open(p, "w", encoding="utf-8").write(t[:i] + "pass" + t[i+len(k)+len(k2):])
EOF2
run "$MUT/scripts/security/history_secret_scan.sh" "file://$SHALLOW"
check "paired mutant (shallow refusal removed): exit 0 with MYKEY counted 0, the silent clean verdict this test guards against" \
  '[ $RC -eq 0 ] && [ "$(kcount MYKEY)" = 0 ]'

echo "RESULT: $((n-bad))/$n passed"
[ "$bad" -eq 0 ]
