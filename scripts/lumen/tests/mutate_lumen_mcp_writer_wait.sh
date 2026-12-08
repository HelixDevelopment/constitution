#!/usr/bin/env bash
# mutate_lumen_mcp_writer_wait.sh — paired §1.1 mutation run for the lumen_mcp.sh writer-lock logic
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Apply each mutant below to a scratch COPY of scripts/lumen/lumen_mcp.sh, run
# scripts/lumen/tests/test_lumen_mcp_writer_wait.sh against that copy (WRAP=<copy>), and report
# KILLED (the suite failed) or SURVIVED (the suite still passed). The unmutated wrapper is run
# first as the control and MUST pass; every mutant is checked to apply exactly once and to change
# the file, so a mutant that silently did nothing cannot be counted as killed.
# Mutants RMnn are the independent reviewer's round-1 mutants (adopted verbatim where the code they
# target still exists; reported N/A where round 2 removed that code). RVnn are the reviewer's
# round-2 mutants, copied verbatim (same id, description, old and new strings). Mnn are the author's.
#
# ── Usage ───────────────────────────────────────────────────────────────
#   mutate_lumen_mcp_writer_wait.sh            # exit 0 iff control passes and every mutant is KILLED
#   ONLY=M03 mutate_lumen_mcp_writer_wait.sh   # run one mutant
# ── Outputs ── one "<id> KILLED|SURVIVED|NOT-APPLIED|N/A <description>" line per mutant,
#    then "control=PASS killed=K survived=S not_applied=X na=N".
# ── Notes ── M16 (decimal instead of hex device numbers in the /proc/locks key) is only
#    distinguishable when the scratch filesystem's device minor is >= 10; on a device such as 8:1
#    hex and decimal print the same. Run with TMPDIR on such a filesystem (for example a tmpfs).
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed on exit).
# ── Dependencies ── bash, python3, the test suite's own dependencies.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
SRC="$HERE/../lumen_mcp.sh"; SUITE="$HERE/test_lumen_mcp_writer_wait.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lumen_mut.XXXXXX")"; : "${WORK:?}"
trap 'rm -rf -- "${WORK:?}"' EXIT

# id <TAB> description <TAB> old (python string literal) <TAB> new (python string literal)
MUTANTS=$(cat <<'EOF'
RM04	extra echo to stdout before exec	'exec "$LUMEN_BIN" stdio'	'echo extra; exec "$LUMEN_BIN" stdio'
RM05	default WAIT changed (2 -> 5)	'WAIT_S="${LUMEN_MCP_WRITER_WAIT:-2}"'	'WAIT_S="${LUMEN_MCP_WRITER_WAIT:-5}"'
RM06	no clamp of the last sleep to the time left	'[ "$left" -lt "$POLL_S" ] && step="$left" || step="$POLL_S"'	'step="$POLL_S"'
M01	shared (READ) holders counted as writers	'if f[3] == "WRITE" and f[5] in keys:'	'if f[3] in ("WRITE", "READ") and f[5] in keys:'
M02	blocked waiters ("->") counted as holders	'    if len(f) < 6 or f[1] == "->":  # a blocked waiter holds nothing\n        continue'	'    if len(f) > 1 and f[1] == "->":\n        f = [f[0]] + f[2:]\n    if len(f) < 6:\n        continue'
M03	wrong hash input for the project lock name	'hashlib.sha256(n.encode("utf-8"))'	'hashlib.sha256((n + "/").encode("utf-8"))'
M04	project lock checked only in collections that register the project	'    targets.extend(db + ".project-" + h + ".lock" for h in sorted(hashes))\n'	'    if any(os.path.realpath(r) == project for r in registered[d]): targets.extend(db + ".project-" + h + ".lock" for h in sorted(hashes))\n'
M05	collection lock (lumen clean) never checked	'        targets.append(db + ".lock")'	'        pass'
M06	collection lock checked for every collection	'    if any(os.path.realpath(r) == project for r in registered[d]):\n        targets.append(db + ".lock")'	'    if True:\n        targets.append(db + ".lock")'
M07	any project's lock in the collection counted	'    targets.extend(db + ".project-" + h + ".lock" for h in sorted(hashes))'	'    targets.extend(glob.glob(db + ".project-*.lock"))'
M08	no TERM trap (sleep child orphaned)	"trap '_on_signal 143' TERM;"	':;'
M09	leading zeros accepted	'case "$1" in 0) ;;'	'case "$1" in 0*) ;;'
M10	no upper cap on WAIT	'_secs "$WAIT_S" 0 3600'	'_secs "$WAIT_S" 0 99999'
M11	bypass ignored	'if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" = "1" ]; then'	'if false; then'
M12	lock file EXISTENCE counted as a writer (stale file)	'if not keys:\n    sys.exit(0)'	'if not keys:\n    sys.exit(0)\nfor k, v in keys.items():\n    print("1 " + v)\nsys.exit(0)'
M13	warning written to stdout instead of stderr	'serving anyway — the index is partial or being rewritten, so a '"'"'not found'"'"' may be false" >&2'	'serving anyway — the index is partial or being rewritten, so a '"'"'not found'"'"' may be false"'
M14	default POLL changed (1 -> 2)	'POLL_S="${LUMEN_MCP_WRITER_POLL:-1}"'	'POLL_S="${LUMEN_MCP_WRITER_POLL:-2}"'
M15	no wait at all (serve on first scan)	'[ $((SECONDS - t0)) -lt "$WAIT_S" ]; do'	'false; do'
M16	decimal device numbers in the /proc/locks key	'keys["%02x:%02x:%d" % ('	'keys["%02d:%02d:%d" % ('
M17	registered symlink spellings not hashed (realpath only)	'names = {project} | {r for rs in registered.values() for r in rs if os.path.realpath(r) == project}'	'names = {project}'
M18	unreadable lock table read as no writer	'except OSError:\n    sys.exit(3)'	'except OSError:\n    sys.exit(0)'
M19	lock table lost during the wait reported as finished	'if [ "$SCAN_RC" -ne 0 ]; then\n            WRITER_STATE="unknown"'	'if false; then\n            WRITER_STATE="unknown"'
M20	test seam: non-regular file no longer refused	'    if [ -e "$LOCK_TABLE" ] && [ ! -f "$LOCK_TABLE" ]; then'	'    if false; then'
M21	test seam: no TEST SEAM label on stderr	'    echo "lumen_mcp: TEST SEAM: LUMEN_MCP_TEST_LOCK_TABLE is set;'	'    : "lumen_mcp: TEST SEAM: LUMEN_MCP_TEST_LOCK_TABLE is set;'
M22	inode-only fallback removed (overlayfs/btrfs writer read as none)	'    elif f[3] == "WRITE" and f[5].rsplit(":", 1)[-1] in inodes:'	'    elif False:'
M23	inode-only match not labelled in the notice	'$1" in *" inode "*) printf'	'$1" in *" never-matches "*) printf'
M24	dry-run lock_table always reports /proc/locks	'"$((10#$POLL_S))" "$LOCK_TABLE"'	'"$((10#$POLL_S))" "/proc/locks"'
M25	crashed scan reported as an unreadable lock table	'    if [ "$SCAN_RC" -eq 3 ]; then printf'	'    if true; then printf'
RV01	INT trap removed (sleep child orphaned on SIGINT)	"trap '_on_signal 130' INT"	':'
RV02	wait-loop bound -lt -> -le (overruns WAIT, sleep 0 busy loop)	'[ $((SECONDS - t0)) -lt "$WAIT_S" ]; do'	'[ $((SECONDS - t0)) -le "$WAIT_S" ]; do'
RV03	TERM trap exits 0 instead of 143	"trap '_on_signal 143' TERM"	"trap '_on_signal 0' TERM"
RV04	WARNING names the first-seen pid, not the current holder	'            WRITER_STATE="alive"\n            wpid="${WRITERS%%[ ]*}"\n'	'            WRITER_STATE="alive"\n'
RV05	only scan exit 3 is "unknown"; a crashed scan (exit 1) reads as "none"	'if [ "$SCAN_RC" -ne 0 ]; then\n    WRITER_STATE="unknown"'	'if [ "$SCAN_RC" -eq 3 ]; then\n    WRITER_STATE="unknown"'
RV06	collection registration by exact string, not realpath	'    if any(os.path.realpath(r) == project for r in registered[d]):\n        targets.append(db + ".lock")'	'    if project in registered[d]:\n        targets.append(db + ".lock")'
RV07	bypass on any value other than "0"	'if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" = "1" ]; then'	'if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" != "0" ]; then'
RV08	scan stderr python crash: a traceback in the scan is silently ignored (rc forced 0)	'scan() { WRITERS="$(find_writers)"; SCAN_RC=$?; }'	'scan() { WRITERS="$(find_writers 2>/dev/null)"; SCAN_RC=0; }'
EOF
)
NA=$(cat <<'EOF'
RM01	drop the " (deleted)" exe strip — argv/exe detection removed in round 2
RM02	exe identity by LUMEN_BIN equality only — argv/exe detection removed in round 2
RM03	exe identity by basename only — argv/exe detection removed in round 2
RM07	no root check on argv writers — replaced by the per-project lock name (see M03, M07)
RM08	relative root resolved against the wrapper cwd — argv roots are no longer read
RM09	unreadable cwd skipped — argv roots are no longer read
RM10	'index' sub-command word not checked — argv is no longer read (W02 is the carrier guard)
RV09	waiter skip removed — equivalent mutant: a "->" line has "ADVISORY" in field 3, never "WRITE"
EOF
)

run_suite() { WRAP="$1" bash "$SUITE" >"$WORK/log" 2>&1; }
cp "$SRC" "$WORK/control.sh"
if run_suite "$WORK/control.sh"; then echo "control PASS"; CONTROL=PASS; else echo "control FAIL"; sed 's/^/  /' "$WORK/log"; CONTROL=FAIL; fi
K=0; S=0; X=0; N=0
while IFS=$'\t' read -r id desc; do
    [ -n "$id" ] || continue
    [ -z "${ONLY:-}" ] || [ "$ONLY" = "$id" ] || continue
    echo "$id N/A $desc"; N=$((N + 1))
done <<<"$NA"
while IFS=$'\t' read -r id desc old new; do
    [ -n "$id" ] || continue
    [ -z "${ONLY:-}" ] || [ "$ONLY" = "$id" ] || continue
    m="$WORK/$id.sh"
    if ! python3 -I - "$SRC" "$m" "$old" "$new" <<'PY'
import ast, sys
src, dst, old, new = sys.argv[1], sys.argv[2], ast.literal_eval(sys.argv[3]), ast.literal_eval(sys.argv[4])
s = open(src).read()
if s.count(old) != 1:
    sys.exit(1)
t = s.replace(old, new)
if t == s:
    sys.exit(1)
open(dst, "w").write(t)
PY
    then echo "$id NOT-APPLIED $desc"; X=$((X + 1)); continue; fi
    if run_suite "$m"; then
        echo "$id SURVIVED $desc"; S=$((S + 1))
    else
        echo "$id KILLED $desc [$(grep -E '^W[0-9]+ FAIL' "$WORK/log" | cut -d' ' -f1 | tr '\n' ' ')]"; K=$((K + 1))
    fi
done <<<"$MUTANTS"
echo "control=$CONTROL killed=$K survived=$S not_applied=$X na=$N"
[ "$CONTROL" = PASS ] && [ "$S" -eq 0 ] && [ "$X" -eq 0 ]
