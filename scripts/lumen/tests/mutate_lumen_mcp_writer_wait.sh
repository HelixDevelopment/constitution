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
# target still exists; reported N/A where a later round removed that code). RVnn are the reviewer's
# round-2 mutants, RV3-nn its round-3 mutants and RV4-nn its round-4 mutants, copied verbatim (same id,
# description, old and new strings). RV5-nn are the round-5 fixer's mutants of the code added in round 5
# (the shared retrying registry reader and the root enumeration's -I). RV5R-nn are the independent
# reviewer's round-5 mutants, copied verbatim (old and new strings as in its mkmut.py). Mnn are the author's; where a round rewrote the code an Mnn targets, its old/new strings
# were rewritten to keep the same fault and the change is visible in git history.
# Baseline before counting (R3-6): the unmutated wrapper is run TWICE, before and after the mutants;
# both runs must report "failed=0 skipped=0" (a skip is never a pass), otherwise the run is refused
# and no kill is counted. Every KILL is confirmed by a second run of the same mutant that must fail
# on at least one of the same cases; a kill that does not repeat is reported FLAKY (exit non-zero).
#
# ── Usage ───────────────────────────────────────────────────────────────
#   mutate_lumen_mcp_writer_wait.sh            # exit 0 iff control passes and every mutant is KILLED
#   ONLY=M03 mutate_lumen_mcp_writer_wait.sh   # run one mutant
#   ONLY="RV5R-01 RV5R-02" mutate_lumen_mcp_writer_wait.sh   # run several (space-separated ids)
#   KEEP=/some/dir mutate_lumen_mcp_writer_wait.sh   # where the per-mutant logs are kept (default: a new mktemp -d)
# ── Outputs ── the TMPDIR used, the device/filesystem of the scratch dir, and the sha256 of the source
#    wrapper and of the suite; one "<id> KILLED|SURVIVED|FLAKY|NOT-APPLIED|N/A <description>" line per
#    mutant, ending in "sha256=<the mutated copy's sha256>" for every mutant that was run;
#    then "control=PASS|FAIL killed=K survived=S flaky=F not_applied=X na=N logs=<dir>".
# ── Notes ── M16 (decimal instead of hex device numbers) is killed by W40 on its own tmpfs mount
#    (device minor >= 10 inside bwrap), whatever filesystem TMPDIR is on; without bwrap W40 SKIPs
#    and the baseline then refuses the run (skipped>0).
# ── Side-effects ── mutant copies in a mktemp -d work dir (removed on exit); logs in the KEEP dir
#    (kept, its path printed). The suite itself writes only under its own mktemp -d dir.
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
M05	collection lock (lumen clean) never checked	'    if any(os.path.realpath(r) == project for r in registered[d]):\n        targets.append(db + ".lock")\n'	'    if any(os.path.realpath(r) == project for r in registered[d]):\n        pass\n'
M06	collection lock checked for every collection	'    if any(os.path.realpath(r) == project for r in registered[d]):\n        targets.append(db + ".lock")'	'    if True:\n        targets.append(db + ".lock")'
M07	any project's lock in the collection counted	'    targets.extend(db + ".project-" + h + ".lock" for h in sorted(hashes))'	'    targets.extend(glob.glob(db + ".project-*.lock"))'
M08	no TERM trap (sleep child orphaned)	"trap '_on_signal 143' TERM;"	':;'
M09	leading zeros accepted	'case "$1" in 0) ;;'	'case "$1" in 0*) ;;'
M10	no upper cap on WAIT	'_secs "$WAIT_S" 0 3600'	'_secs "$WAIT_S" 0 99999'
M11	bypass ignored	'if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" = "1" ]; then'	'if false; then'
M12	lock file EXISTENCE counted as a writer (stale file)	'found = 0\n'	'found = 0\nfor k, v in keys.items():\n    print("1 exact " + v); found += 1\n'
M13	warning written to stdout instead of stderr	'serving anyway — the index is partial or being rewritten, so a '"'"'not found'"'"' may be false" >&2'	'serving anyway — the index is partial or being rewritten, so a '"'"'not found'"'"' may be false"'
M14	default POLL changed (1 -> 2)	'POLL_S="${LUMEN_MCP_WRITER_POLL:-1}"'	'POLL_S="${LUMEN_MCP_WRITER_POLL:-2}"'
M15	no wait at all (serve on first scan)	'[ $((SECONDS - t0)) -lt "$WAIT_S" ]; do'	'false; do'
M16	decimal device numbers in the /proc/locks key	'keys["%02x:%02x:%d" % ('	'keys["%02d:%02d:%d" % ('
M17	registered symlink spellings not hashed (realpath only)	'names = {project} | {r for rs in registered.values() for r in rs if os.path.realpath(r) == project}'	'names = {project}'
M18	unreadable lock table read as no writer	'    print("%s: %s" % (type(e).__name__, e))\n    sys.exit(3)'	'    sys.exit(0)'
M19	lock table lost during the wait reported as finished	'if [ "$SCAN_RC" -ne 0 ]; then\n            WRITER_STATE="unknown"'	'if false; then\n            WRITER_STATE="unknown"'
M22	inode-only fallback removed (overlayfs/btrfs writer read as none)	'    elif f[3] == "WRITE" and f[5].rsplit(":", 1)[-1] in inodes:'	'    elif False:'
M23	inode-only match not labelled in the notice	'if [ "$kind" = "inode" ]; then'	'if [ "$kind" = "never-matches" ]; then'
M25	crashed scan reported as an unreadable lock table	'    case "$SCAN_RC" in\n        3)'	'    case 3 in\n        3)'
M26	unreadable registry with no writer read as "none"	'if not found and unreadable:\n    registry_unknown()'	'pass'
M27	collection lock of an unreadable registry not checked	'    elif d in unreadable:\n        targets.append(db + ".lock")'	'    elif False:\n        pass'
M28	scan crash prints a multi-line traceback (one-notice contract)	'sys.excepthook = _one_line'	'pass'
M29	--dry-run JSON built by hand (paths not escaped)	'print(json.dumps({"ok": True, "project": a[0], "lumen": a[1], "data_home": a[2], "writer": a[3],\n                  "writer_wait_s": int(a[4]), "writer_poll_s": int(a[5])}))'	'q = chr(34)\nprint("{" + q + "ok" + q + ": true, " + q + "project" + q + ": " + q + a[0] + q + ", " + q + "lumen" + q + ": " + q + a[1] + q + ", " + q + "data_home" + q + ": " + q + a[2] + q + ", " + q + "writer" + q + ": " + q + a[3] + q + ", " + q + "writer_wait_s" + q + ": " + a[4] + ", " + q + "writer_poll_s" + q + ": " + a[5] + "}")'
M30	inode label keyed on the path text, not the match-kind field	'if [ "$kind" = "inode" ]; then'	'if [ "$kind" = "inode" ] || [[ "$_path" == *" inode "* ]]; then'
RV01	INT trap removed (sleep child orphaned on SIGINT)	"trap '_on_signal 130' INT"	':'
RV02	wait-loop bound -lt -> -le (overruns WAIT, sleep 0 busy loop)	'[ $((SECONDS - t0)) -lt "$WAIT_S" ]; do'	'[ $((SECONDS - t0)) -le "$WAIT_S" ]; do'
RV03	TERM trap exits 0 instead of 143	"trap '_on_signal 143' TERM"	"trap '_on_signal 0' TERM"
RV04	WARNING names the first-seen pid, not the current holder	'            WRITER_STATE="alive"\n            wpid="${WRITERS%%[ ]*}"\n'	'            WRITER_STATE="alive"\n'
RV05	only scan exit 3 is "unknown"; a crashed scan (exit 1) reads as "none"	'if [ "$SCAN_RC" -ne 0 ]; then\n    WRITER_STATE="unknown"'	'if [ "$SCAN_RC" -eq 3 ]; then\n    WRITER_STATE="unknown"'
RV06	collection registration by exact string, not realpath	'    if any(os.path.realpath(r) == project for r in registered[d]):\n        targets.append(db + ".lock")'	'    if project in registered[d]:\n        targets.append(db + ".lock")'
RV07	bypass on any value other than "0"	'if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" = "1" ]; then'	'if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" != "0" ]; then'
RV08	scan stderr python crash: a traceback in the scan is silently ignored (rc forced 0)	'scan() { WRITERS="$(find_writers)"; SCAN_RC=$?; }'	'scan() { WRITERS="$(find_writers 2>/dev/null)"; SCAN_RC=0; }'
RV3-01	old seam LUMEN_MCP_PROC_LOCKS silently honoured again	'LOCK_TABLE=/proc/locks\n'	'LOCK_TABLE="${LUMEN_MCP_PROC_LOCKS:-/proc/locks}"\n'
RV3-02	python regular-file (fstat) refusal removed	'        if not stat.S_ISREG(os.fstat(fh.fileno()).st_mode):'	'        if False:'
RV3-03	O_NONBLOCK dropped from the table open	'os.O_RDONLY | os.O_NONBLOCK'	'os.O_RDONLY'
RV3-05	"finished" notice loses the inode-only label	'$PROJECT$(inode_note "$W0"); serving the rewritten index'	'$PROJECT; serving the rewritten index'
RV3-06	bypass notice loses the inode-only label	'$PROJECT$(inode_note "$WRITERS"); results may be partial'	'$PROJECT; results may be partial'
RV3-07	dry-run writer field says none while a writer is alive	'            WRITER_STATE="alive"\n'	'            WRITER_STATE="none"\n'
RV3-08	dry-run writer field says none after the writer finished	'            WRITER_STATE="finished"\n'	'            WRITER_STATE="none"\n'
RV3-09	dry-run writer field says none on bypass	'        WRITER_STATE="bypass"\n'	'        WRITER_STATE="none"\n'
RV3-10	notice reports WAIT instead of the measured wait	'        waited=$((SECONDS - t0))\n'	'        waited=$WAIT_S\n'
RV3-11	inode-only path counts cross-device SHARED (READ) holders as writers	'    elif f[3] == "WRITE" and f[5].rsplit(":", 1)[-1] in inodes:'	'    elif f[3] in ("WRITE", "READ") and f[5] not in keys and f[5].rsplit(":", 1)[-1] in inodes:'
RV3-12	inode-only fallback only for project locks (lumen clean on overlay missed)	'    inodes[str(st.st_ino)] = path\n'	'    if ".project-" in path: inodes[str(st.st_ino)] = path\n'
RV3-13	scan python loses -I (imports from the launch cwd)	'python3 -I - "$DATA" "$PROJECT" "$LOCK_TABLE"'	'python3 - "$DATA" "$PROJECT" "$LOCK_TABLE"'
RV4-01	seam re-added under an unlisted shell name at the scan call site	'python3 -I - "$DATA" "$PROJECT" "$LOCK_TABLE" 2>&1'	'python3 -I - "$DATA" "$PROJECT" "${LUMEN_LOCKS_PATH:-$LOCK_TABLE}" 2>&1'
RV4-02	seam re-added inside the scan python (os.environ)	'data, project, proc_locks = sys.argv[1], sys.argv[2], sys.argv[3]'	'data, project, proc_locks = sys.argv[1], sys.argv[2], os.environ.get("LUMEN_LOCKS", sys.argv[3])'
RV4-03	unreadable registry with NO lock file present reads as none (no-keys path)	'if not keys:\n    if unreadable:\n        registry_unknown()\n    sys.exit(0)'	'if not keys:\n    sys.exit(0)'
RV4-04	dangling-symlink index.db treated as no registry (lexists -> exists)	'    if not os.path.lexists(os.path.join(d, "index.db")):'	'    if not os.path.exists(os.path.join(d, "index.db")):'
RV4-05	inode-only writer not counted, so an unreadable registry turns it into "no writer found"	'print("%s inode %s" % (f[4], inodes[f[5].rsplit(":", 1)[-1]])); found += 1'	'print("%s inode %s" % (f[4], inodes[f[5].rsplit(":", 1)[-1]]))'
RV4-06	dry-run JSON python loses -I (planted json.py in the launch dir runs)	"    python3 -I -c 'import json, sys"	"    python3 -c 'import json, sys"
RV4-07	inode-only label looks at the first holder line only	'            return 0\n        fi\n    done <<<"$1"'	'            return 0\n        fi\n        break\n    done <<<"$1"'
RV4-08	--help truncated again (the R3 fix reverted to a fixed line range)	"-h|--help) awk 'NR > 1 && /^set -uo/ { exit } NR > 1' \"${BASH_SOURCE[0]}\"; exit 0 ;;"	"-h|--help) sed -n '2,40p' \"${BASH_SOURCE[0]}\"; exit 0 ;;"
RV4-09	first-scan failure: dry-run writer field says none	'    WRITER_STATE="unknown"\n    echo "lumen_mcp: writer check unknown:'	'    WRITER_STATE="none"\n    echo "lumen_mcp: writer check unknown:'
RV4-10	scan failure during the wait: dry-run writer field says none	'            WRITER_STATE="unknown"\n            echo "lumen_mcp: waited'	'            WRITER_STATE="none"\n            echo "lumen_mcp: waited'
RV4-11	a failed scan does not end the wait (loop runs to WAIT)	'while [ -n "$WRITERS" ] && [ "$SCAN_RC" -eq 0 ] && '	'while [ -n "$WRITERS" ] && '
RV5-01	registry read not retried (a torn read counts at once)	'    for pause in (0.05, 0.1, 0.2, None):'	'    for pause in (None,):'
RV5-02	registry read that keeps failing reads as an empty registry	'            if pause is None:\n                raise'	'            if pause is None:\n                return []'
RV5-03	root enumeration python loses -I (imports from the launch cwd)	'} | python3 -I - "$DATA" 2>/dev/null'	'} | python3 - "$DATA" 2>/dev/null'
RV5-04	lock scan reads the registry without the retrying reader	'        registered[d] = read_registry(os.path.join(d, "index.db"))'	'        c = _sq.connect("file:%s?mode=ro&immutable=1" % os.path.join(d, "index.db"), uri=True)\n        registered[d] = [r for (r,) in c.execute("select path from projects") if r]'
RV5-05	root enumeration reads the registry without the retrying reader	'        roots = read_registry(p)'	'        c = _sq.connect("file:%s?mode=ro&immutable=1" % p, uri=True)\n        roots = [r for (r,) in c.execute("select path from projects") if r]'
RV5R-01	torn read raises DatabaseError, only OperationalError retried	'        except _sq.DatabaseError:'	'        except _sq.OperationalError:'
RV5R-02	registry read retried once only	'for pause in (0.05, 0.1, 0.2, None):'	'for pause in (0.05, None):'
RV5R-03	retry pauses 1, 2, 4 s (7 s per unreadable registry)	'for pause in (0.05, 0.1, 0.2, None):'	'for pause in (1.0, 2.0, 4.0, None):'
RV5R-04	registry read takes a lock (mode=ro without immutable=1)	'"file:%s?mode=ro&immutable=1" % db'	'"file:%s?mode=ro" % db'
RV5R-05	registry read in default read-write-create mode	'"file:%s?mode=ro&immutable=1" % db'	'"file:%s" % db'
RV5R-06	root enumeration aborts on the first unreadable registry	'        roots = read_registry(p)\n    except Exception:\n        continue'	'        roots = read_registry(p)\n    except Exception:\n        sys.exit(1)'
RV5R-07	extra sleep 2 after the WARNING	'so a \'not found\' may be false" >&2'	'so a \'not found\' may be false" >&2; sleep 2'
RV5R-08	extra sleep 1 after the bypass notice	'results may be partial" >&2'	'results may be partial" >&2; sleep 1'
RV5R-09	root enumeration prints the raw root (no abspath)	'        print(os.path.abspath(root))'	'        print(root)'
RV5R-10	a read that succeeds on a retry returns no roots	'return [r for (r,) in c.execute("select path from projects") if r]'	'return [r for (r,) in c.execute("select path from projects") if r] if pause == 0.05 else []'
RV6-01	root membership through printf | grep -Fxq under pipefail (the round-6 defect)	'in_roots "$PROJECT" || die 3'	'printf "%s\\n" "$ROOTS" | grep -Fxq -- "$PROJECT" || die 3'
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
M20	test seam: non-regular file no longer refused — the seam was removed in round 4 (R3-1); the FIFO class is W35, killed by RV3-02/RV3-03
M21	test seam: no TEST SEAM label on stderr — the seam was removed in round 4 (R3-1); W29 proves no variable redirects the read
M24	dry-run lock_table always reports /proc/locks — the lock_table field was removed with the seam in round 4
RV3-04	bash fence lets a symlink through — the bash fence was removed with the seam in round 4 (R3-1); the target string no longer exists; the FIFO and symlink-to-FIFO class is the python fstat check, mutated by RV3-02
EOF
)

KEEP="${KEEP:-$(mktemp -d "${TMPDIR:-/tmp}/lumen_mut_logs.XXXXXX")}"; : "${KEEP:?}"; mkdir -p -- "$KEEP"
echo "TMPDIR=${TMPDIR:-<unset, /tmp>} work=$WORK device:fs=$(stat -f -c '%T' -- "$WORK") dev=$(stat -c '%D' -- "$WORK") logs=$KEEP"
echo "wrapper sha256=$(sha256sum -- "$SRC" | cut -c1-64) suite sha256=$(sha256sum -- "$SUITE" | cut -c1-64)"
run_suite() { WRAP="$1" bash "$SUITE" >"$2" 2>&1; }   # $1 wrapper copy, $2 log file
baseline() { # $1 label: the unmutated wrapper must pass with nothing skipped
    cp "$SRC" "$WORK/control.sh"
    run_suite "$WORK/control.sh" "$KEEP/control-$1.log"; local rc=$?
    if [ "$rc" -eq 0 ] && grep -Eq '^cases=[0-9]+ failed=0 skipped=0 pnb=0$' "$KEEP/control-$1.log"; then
        echo "control-$1 PASS ($(tail -1 "$KEEP/control-$1.log"))"; return 0
    fi
    echo "control-$1 FAIL rc=$rc ($(tail -1 "$KEEP/control-$1.log")) — see $KEEP/control-$1.log"; return 1
}
failset() { grep -E '^W[0-9]+ FAIL' "$1" | cut -d' ' -f1 | sort -u | tr '\n' ' '; }
CONTROL=PASS
if ! baseline before; then
    echo "control=FAIL killed=0 survived=0 flaky=0 not_applied=0 na=0 logs=$KEEP"
    echo "refused: no kill is counted without a passing, skip-free baseline"; exit 1
fi
K=0; S=0; F=0; X=0; N=0
while IFS=$'\t' read -r id desc; do
    [ -n "$id" ] || continue
    [ -z "${ONLY:-}" ] || case " $ONLY " in *" $id "*) ;; *) continue ;; esac
    echo "$id N/A $desc"; N=$((N + 1))
done <<<"$NA"
while IFS=$'\t' read -r id desc old new; do
    [ -n "$id" ] || continue
    [ -z "${ONLY:-}" ] || case " $ONLY " in *" $id "*) ;; *) continue ;; esac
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
    msha="sha256=$(sha256sum -- "$m" | cut -c1-64)"
    if run_suite "$m" "$KEEP/$id.1.log"; then
        echo "$id SURVIVED $desc $msha"; S=$((S + 1)); continue
    fi
    f1="$(failset "$KEEP/$id.1.log")"
    if [ -z "$f1" ]; then echo "$id INCONCLUSIVE $desc [no case FAILED: $(tail -1 "$KEEP/$id.1.log")] $msha"; F=$((F + 1)); continue; fi
    run_suite "$m" "$KEEP/$id.2.log"; f2="$(failset "$KEEP/$id.2.log")"
    common=""; for c in $f1; do case " $f2 " in *" $c "*) common="$common$c " ;; esac; done
    if [ -n "$common" ]; then echo "$id KILLED $desc [$common] $msha"; K=$((K + 1))
    else echo "$id FLAKY $desc [run1: $f1| run2: $f2] $msha"; F=$((F + 1)); fi
done <<<"$MUTANTS"
baseline after || CONTROL=FAIL
echo "control=$CONTROL killed=$K survived=$S flaky=$F not_applied=$X na=$N logs=$KEEP"
[ "$CONTROL" = PASS ] && [ "$S" -eq 0 ] && [ "$F" -eq 0 ] && [ "$X" -eq 0 ]
