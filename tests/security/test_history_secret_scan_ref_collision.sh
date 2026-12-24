#!/usr/bin/env bash
# test_history_secret_scan_ref_collision.sh -- hermetic tests for the fetched-ref
# collision refusal of scripts/security/history_secret_scan.sh (CON-436).
#
# Purpose: `git clone --mirror` copies remote #1's refs VERBATIM, so remote #1 can
# already hold a ref under the very namespace the script fetches remote #2 into
# (refs/fetched/r1/...). The fetch is forced (+refs/heads/*), so remote #2's
# branch of the same name OVERWRITES it, and a commit reachable only from the
# overwritten ref is never scanned: measured before the fix, that was findings=0
# with exit 0 (a clean verdict) while a token sat in a commit remote #1 named,
# with every control needle found. Scan remote #1 alone and the same token is
# found (exit 1), which is what proves the overwrite is the cause.
# The script now refuses such a run with exit 7 and names the held ref, and it
# refuses a remote #1 that holds the needle namespace for the same reason.
#
# Gate-logic tests only (section 11.4.289): the scanner is the repository's fake
# gitleaks fixture (tests/security/fixtures/bin), local repositories, real git.
# The token is random per run and built with python3 (no token-shaped literal in
# this file) and is asserted to be REDACTED from every output and report file.
#
# Usage: bash tests/security/test_history_secret_scan_ref_collision.sh
#        HSS_SCRIPT=/path/to/copy bash ...   (run against another copy, e.g. a mutant)
#        SEC_TEST_FAILFAST=1 stops at the first failing case
# Exit: 0 all cases hold; 1 a case failed; 2 environment error.
# shellcheck disable=SC2034  # RC is read inside the eval'd check strings
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
for _gx_v in GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_ATTR_SOURCE; do unset "$_gx_v"; done; unset _gx_v  # extra variables this file clears beyond the canonical list (CON-653)
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
SCRIPT="${HSS_SCRIPT:-$here/scripts/security/history_secret_scan.sh}"
FIX="$here/tests/security/fixtures"
[ -f "$SCRIPT" ] || { echo "env: script not found: $SCRIPT" >&2; exit 2; }
for t in git python3 timeout; do command -v "$t" >/dev/null 2>&1 || { echo "env: $t missing" >&2; exit 2; }; done
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
export SEC_TEST_LOG="$tmp/log"; mkdir -p "$SEC_TEST_LOG"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
n=0; bad=0
ok(){ n=$((n+1)); echo "ok   $n $1"; }
nok(){ n=$((n+1)); bad=$((bad+1)); echo "FAIL $n $1"; sed 's/^/     | /' "$tmp/out" "$tmp/err" | head -20; if [ "${SEC_TEST_FAILFAST:-}" = 1 ]; then echo "RESULT: failfast at $n"; exit 1; fi; }
check(){ if eval "$2"; then ok "$1"; else nok "$1"; fi; }

TK=$(python3 -I -c 'import secrets,string;a=string.ascii_letters+string.digits;print("gh"+"p_"+"".join(secrets.choice(a) for _ in range(36)))')

# Remote #1: an ordinary branch, PLUS a ref it names under refs/fetched/r1/heads/
# that points at a commit holding the token and reachable from nothing else.
A="$tmp/A"; git init -q "$A"; printf 'plain\n' > "$A/a.txt"; git -C "$A" add -A; git -C "$A" commit -qm base
tb=$(printf 'T=%s\n' "$TK" | git -C "$A" hash-object -w --stdin)
tr=$(printf '100644 blob %s\ts.env\n' "$tb" | git -C "$A" mktree)
orphan=$(git -C "$A" commit-tree "$tr" -m orphan)
git -C "$A" update-ref refs/fetched/r1/heads/x "$orphan"
# Remote #2: a branch literally named x, so +refs/heads/* maps it onto the same ref.
B="$tmp/B"; git init -q "$B"; printf 'clean\n' > "$B/a.txt"; git -C "$B" add -A; git -C "$B" commit -qm base; git -C "$B" branch x
# Remote #3: a clean second remote with a branch that collides with nothing.
C="$tmp/C"; git init -q "$C"; printf 'other\n' > "$C/c.txt"; git -C "$C" add -A; git -C "$C" commit -qm base
# Remote #4: holds the needle namespace (a second, independent collision site).
D="$tmp/D"; git init -q "$D"; printf 'plain\n' > "$D/d.txt"; git -C "$D" add -A; git -C "$D" commit -qm base
git -C "$D" update-ref refs/fetched/needle/pos "$(git -C "$D" rev-parse HEAD)"

# Fixture self-check: with the ref honoured the token IS in remote #1's history,
# and remote #2's branch x really maps into the same namespace the script writes.
[ "$(git -C "$A" log -p --all | grep -cF "$TK")" -ge 1 ] || { echo "env: fixture A does not hold the token" >&2; exit 2; }
git -C "$B" check-ref-format refs/heads/x || { echo "env: fixture B has no branch x" >&2; exit 2; }

SCR="$tmp/scratch"; mkdir -p "$SCR"
# Test-only budgets (a copy of the production file with ONE row changed, disk_floor_bytes -> 1 GiB): the production
# floor is 20 GiB free on the scratch volume (section 12.9) and can never hold on a small tmpfs /tmp, where it ended every
# scan as INCONCLUSIVE budget-disk. The production budgets file is not touched.
BUD="$tmp/budgets.tsv"
sed -e $'s/^disk_floor_bytes\t[0-9]*\t/disk_floor_bytes\t1073741824\t/' "$here/config/security/scan_budgets.tsv" > "$BUD"
grep -q $'^disk_floor_bytes\t1073741824\t' "$BUD" || { echo "env: test budgets row not rewritten" >&2; exit 2; }
# The scan cases need a scanner that passes the engine's needle calibration (stdin mode, real rules): only the pinned real
# gitleaks does. No download is attempted. Without it those cases are SKIPPED (exit 77, topology_unsupported), never red.
REAL="${SCAN_ENGINE_GITLEAKS:-$(command -v gitleaks 2>/dev/null || true)}"; REAL_OK=0
if [ -n "$REAL" ] && [ -x "$REAL" ]; then
  want=$(grep -v '^#' "$here/config/security/gitleaks_release.sha256" | awk 'NF{print $1; exit}')
  [ "$(sha256sum "$REAL" | awk '{print $1}')" = "$want" ] && REAL_OK=1
fi
skipped=0
skip(){ n=$((n+1)); skipped=$((skipped+1)); echo "SKIP $n $1 [reason=topology_unsupported: pinned real gitleaks not available]"; }
FAKE_ENV="SCAN_ENGINE_TEST_ALLOW_UNPINNED_SCANNER=1"; FAKE_PATH="$FIX/bin:$PATH"
SCANNER_ENV="$FAKE_ENV"; SCAN_PATH="$FAKE_PATH"
use_real(){ SCANNER_ENV="SCAN_ENGINE_GITLEAKS=$REAL"; SCAN_PATH="$PATH"; }
use_fake(){ SCANNER_ENV="$FAKE_ENV"; SCAN_PATH="$FAKE_PATH"; }
run(){ # URL...
  set -- --budgets "$BUD" "$@"
  rm -f "$SCR"/*.tsv
  env $SCANNER_ENV PATH="$SCAN_PATH" SCRATCH="$SCR" OUT="$SCR/out.tsv" \
    timeout -k 5 180 bash "$SCRIPT" "$@" > "$tmp/out" 2> "$tmp/err"; RC=$?
}
run_mutant(){ # SCRIPT URL...
  local s=$1; shift
  set -- --budgets "$BUD" "$@"
  rm -f "$SCR"/*.tsv
  env $SCANNER_ENV PATH="$SCAN_PATH" SCRATCH="$SCR" OUT="$SCR/out.tsv" SAFE_RM="$here/scripts/lib/safe_rm.sh" \
    timeout -k 5 180 bash "$s" "$@" > "$tmp/out" 2> "$tmp/err"; RC=$?
}
fcount(){ { wc -l < "$SCR/out.tsv"; } 2>/dev/null || echo missing; }
redacted(){ ! grep -rqF -e "$TK" "$tmp/out" "$tmp/err" "$SCR" 2>/dev/null; }

# ---- control: remote #1 alone scans its held ref and finds the token ------------------
if [ "$REAL_OK" = 1 ]; then
  use_real; run "file://$A"
  check "control, remote #1 alone: exit 1 with one finding (the token in the held ref is scanned)" \
    '[ $RC -eq 1 ] && [ "$(fcount)" = 1 ]'
  check "control: the token is redacted from stdout, stderr and every report file" 'redacted'
  cp -f "$SCR/out.tsv" "$tmp/control.tsv" 2>/dev/null || true
  use_fake
else
  skip "control, remote #1 alone: exit 1 with one finding"
  skip "control: the token is redacted from stdout, stderr and every report file"
fi

# ---- the refusal: a forced fetch must never overwrite a held ref ---------------------
run "file://$A" "file://$B"
check "colliding second remote: exit 7, never the silent clean verdict" '[ $RC -eq 7 ]'
check "colliding second remote: the refusal names the held ref and the remote that would overwrite it" \
  'grep -q "refs/fetched/r1/heads/x" "$tmp/err" && grep -q "remote #2" "$tmp/err"'
check "colliding second remote: no findings file is written, so nothing reads as a searched-and-clean result" \
  '[ ! -s "$SCR/out.tsv" ]'

run "file://$D" "file://$C"
check "remote #1 holding the needle namespace: exit 7 with the held ref named" \
  '[ $RC -eq 7 ] && grep -q "refs/fetched/needle/pos" "$tmp/err"'

# ---- no over-refusal: an ordinary two-remote scan still runs ------------------------
# A clean pair must reach a clean verdict (exit 0), and a pair whose token is in
# the ordinary history of the first remote must still be found (exit 1).
if [ "$REAL_OK" = 1 ]; then
  use_real
  run "file://$C" "file://$B"
  check "ordinary two-remote scan, clean pair: exit 0 with no findings (the refusal does not fire on a plain pair)" \
    '[ $RC -eq 0 ] && [ "$(fcount)" = 0 ]'
  E="$tmp/E"; git init -q "$E"; printf 'T=%s\n' "$TK" > "$E/s.env"; git -C "$E" add -A; git -C "$E" commit -qm s
  run "file://$E" "file://$C"
  check "ordinary two-remote scan, token in remote #1's history: exit 1 with one finding" \
    '[ $RC -eq 1 ] && [ "$(fcount)" = 1 ]'
  use_fake
else
  skip "ordinary two-remote scan, clean pair: exit 0 with no findings"
  skip "ordinary two-remote scan, token in remote #1's history: exit 1 with one finding"
fi

# ---- paired mutation: without the guard the silent clean verdict returns -------------
# Ported (T21): the guard now lives in the engine (acquire(): `if held:`), so the paired mutant is a COPY of the scripts and config
# tree whose engine has that guard disabled; the script copy resolves its engine and trusted config inside the copy.
MT="$tmp/mut"; mkdir -p "$MT/config"; cp -a "$here/scripts" "$MT/scripts"; cp -a "$here/config/security" "$MT/config/security"
python3 -I - "$MT/scripts/security/lib/scan_engine.py" <<'EOF2' || { echo "env: cannot build the paired mutant" >&2; exit 2; }
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
old = "        if held:\n            raise EngineError(\"internal\", \"git error: the mirror already holds a ref under refs/fetched/r%d/"
if old not in t:
    sys.exit(1)
open(p, "w", encoding="utf-8").write(t.replace(old, "        if False:\n            raise EngineError(\"internal\", \"git error: the mirror already holds a ref under refs/fetched/r%d/", 1))
EOF2
MUT="$MT/scripts/security/history_secret_scan.sh"
if [ "$REAL_OK" = 1 ]; then
  use_real; run_mutant "$MUT" "file://$A" "file://$B"
  # With the guard removed the engine still never reports a clean verdict (it enumerates every object of the mirror);
  # the guard stays as defence in depth (its refusal is asserted above).
  check "paired mutant (collision guard removed): still never a clean verdict (exit 1, the orphaned object is found); the guard is defence in depth" \
    '[ $RC -eq 1 ] && grep -q "^REASON: findings src=0 orphan=1" "$tmp/out"'
else
  skip "paired mutant (collision guard removed): still never a clean verdict"
fi

echo "RESULT: $((n-bad-skipped))/$n passed, $skipped skipped"
[ "$bad" -eq 0 ] || exit 1
[ "$skipped" -eq 0 ] || { echo "SKIP reason=topology_unsupported: $skipped scan case(s) need the pinned real gitleaks (not installed here)"; exit 77; }
exit 0
