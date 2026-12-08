#!/usr/bin/env bash
# test_lumen_mcp_writer_wait.sh — hermetic tests of the lumen_mcp.sh concurrent-writer handling
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Prove, with no real Lumen index, no embedder and no network, that scripts/lumen/lumen_mcp.sh
# decides "a writer is running" from Lumen's OWN advisory flock (read from /proc/locks), not from
# process argv, and that it never makes an MCP client time out:
#   W01 no writer: serves at once, stderr empty, stdout is exactly the server output  [positive control]
#   W02 a lumen-named process `lumen index <root>` that holds NO lock, and a python carrier quoting
#       the same words, are NOT writers
#   W03 a stale (unlocked) project lock file is NOT a writer
#   W04 an exclusive holder of the project lock that outlives the wait: waits WAIT..WAIT+1 s, serves,
#       ONE warning naming the holder pid, no "matched by inode only" note (exact device:inode match)
#   W05 an exclusive holder that releases inside the wait: serves, ONE "finished" notice
#   W06 LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1 serves at once, ONE notice
#   W07 numeric validation: leading zeros, huge, negative, fractional, padded and out-of-cap values
#       are a usage error (exit 2); 0, empty and the caps themselves are accepted
#   W08 a SHARED holder of the project lock is NOT a writer (Lumen's own IsHeld semantics)
#   W09 an exclusive holder of ANOTHER project's lock in the same collection is NOT a writer
#   W10 an exclusive holder of the collection lock (`lumen clean`) of a collection that registers
#       this project IS a writer
#   W11 an exclusive holder of the collection lock of a collection that does NOT register this
#       project is NOT a writer
#   W12 an exclusive holder of this project's lock in a SECOND collection IS a writer
#   W13 a shared holder plus a BLOCKED exclusive waiter ("->" line in /proc/locks) is NOT a writer
#   W14 with a writer present, stdout is still exactly the server output (MCP channel purity)
#   W15 --dry-run JSON reports the effective wait/poll: defaults 2/1, overrides honoured
#   W16 the last sleep is clamped to the time left (WAIT=2, POLL=5 must not sleep 5)
#   W17 SIGTERM during the wait: exit status 143 and no orphan `sleep` child
#   W18 with the DEFAULT wait and a writer that never ends, a client that gives up after 5 s
#       (OpenCode's documented MCP request timeout) is still served
#   W19 the wrapper never exits 5 (the exit-5 refusal was removed)
#   W20 a lock named after a REGISTERED SYMLINK spelling of the root (Lumen hashes the string it was
#       given; for a non-git root that is filepath.Abs, which keeps symlinks) IS a writer
#   W21 the lock table cannot be read at the first scan: served at once, the TEST SEAM line plus ONE
#       "could not be read" line, --dry-run writer "unknown" (seam points at a missing path)
#   W22 the lock table becomes unreadable DURING the wait (seam is a symlink to /proc/locks that is
#       removed after 1.5 s): served before WAIT ends, ONE "then the writer check failed" line naming
#       the pid
#   W23 SIGINT during the wait (SIGINT at its default disposition, as from a terminal): exit status
#       130 and no orphan `sleep` child
#   W24 WAIT=0 with a live writer: no wait at all, the warning says "after 0s"
#   W25 the holder CHANGES during the wait (a blocked waiter takes the lock when the first holder
#       dies): the warning names the CURRENT holder, not the first one
#   W26 the lock scan CRASHES (an undecodable lock table, not an unreadable one): writer "unknown",
#       the line says "the lock scan itself failed (exit 1)", never "none"
#   W27 a collection that registers the project ONLY under a symlink spelling: its collection lock
#       (`lumen clean`) IS a writer (registration is compared by realpath)
#   W28 LUMEN_MCP_ALLOW_CONCURRENT_INDEX=true (anything but exactly 1) does NOT bypass: it waits
#   W29 the test seam is labelled and fenced: a regular file prints ONE "TEST SEAM" line and
#       --dry-run reports lock_table; the default reports "/proc/locks"; a FIFO and /dev/null are
#       refused with exit 2 at once
#   W30 a lock-table line whose device part differs but whose inode matches (overlayfs, btrfs) IS a
#       writer and the warning says "matched by inode only"
#
# The test seam LUMEN_MCP_TEST_LOCK_TABLE (a regular file read instead of /proc/locks) is used only by
# W21, W22, W26, W29 and W30; every other case reads the real /proc/locks.
#
# ── How the fixtures work ───────────────────────────────────────────────
# Lock holders are python3 processes that call flock(2) on the exact lock file name Lumen v0.0.42
# uses (internal/indexlock/lock.go: <collection>/index.db.project-<sha256(root)[:16]>.lock for the
# project, <collection>/index.db.lock for the collection). Every holder case first checks, as a
# control needle, that /proc/locks shows the fixture's lock with the expected mode and pid, so a
# PASS cannot come from an instrument that sees nothing. These are logic tests of the wrapper with
# fixture processes on the real /proc; they are NOT live evidence about the real lumen indexer
# (§11.4.289(C)).
#
# ── Usage ───────────────────────────────────────────────────────────────
#   test_lumen_mcp_writer_wait.sh             # exit 0 iff every case passes
#   WRAP=<path> test_lumen_mcp_writer_wait.sh # run against another copy (mutation runs)
# ── Outputs ── one "Wnn PASS|FAIL <detail>" line per case; final "cases=N failed=M".
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed on exit). Every fixture
#    process is a direct child started by this script and is killed by its exact pid; holders have
#    no children, and the one fixture that has a child (W02) has that child killed by parent pid.
#    It never sets HOME and never touches a real index.
# ── Dependencies ── bash, python3 (stdlib), coreutils, procps (pkill -P, pgrep -P).
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
WRAP="${WRAP:-$HERE/../lumen_mcp.sh}"
SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/lumen_ww.XXXXXX")"; : "${SCRATCH:?}"
PIDS=()
killpid() { # kill one fixture pid (validated > 1, §11.4.263) and its direct children
    local p="$1"
    case "$p" in ''|*[!0-9]*) return 0 ;; esac
    [ "$p" -gt 1 ] || return 0
    pkill -P "$p" 2>/dev/null
    kill "$p" 2>/dev/null
    wait "$p" 2>/dev/null
    return 0
}
cleanup() {
    local p
    for p in "${PIDS[@]:-}"; do killpid "$p"; done
    rm -rf -- "${SCRATCH:?}"
}
trap cleanup EXIT
FAILED=0; CASES=0
ok()  { CASES=$((CASES + 1)); echo "W$1 PASS ${2:-}"; }
bad() { CASES=$((CASES + 1)); FAILED=$((FAILED + 1)); echo "W$1 FAIL ${2:-}"; }

# ---- fixtures ----------------------------------------------------------------------------------
export XDG_DATA_HOME="$SCRATCH/xdg"
L="$XDG_DATA_HOME/lumen"
mkdir -p "$L/c1" "$L/c2" "$L/c3" "$L/c4" "$SCRATCH/proj" "$SCRATCH/other" "$SCRATCH/bin" "$SCRATCH/wd"
PROJ="$(cd "$SCRATCH/proj" && pwd -P)"; OTHER="$(cd "$SCRATCH/other" && pwd -P)"
mkdb() { # $1 db path, $2.. registered roots
    python3 -I - "$@" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("create table projects(path text)")
for r in sys.argv[2:]:
    c.execute("insert into projects values(?)", (r,))
c.commit()
PY
}
ln -s "$PROJ" "$SCRATCH/plink"; PLINK="$SCRATCH/plink"
mkdb "$L/c1/index.db" "$PROJ" "$OTHER" "$PLINK"   # shared collection: several roots, one a symlink spelling
mkdb "$L/c2/index.db" "$OTHER"           # second collection, PROJ not (yet) registered
mkdb "$L/c3/index.db" "$OTHER"           # unrelated collection
mkdb "$L/c4/index.db" "$PLINK"           # registers this project ONLY under its symlink spelling
h16() { printf '%s' "$1" | sha256sum | cut -c1-16; }
PLOCK1="$L/c1/index.db.project-$(h16 "$PROJ").lock"
PLOCK2="$L/c2/index.db.project-$(h16 "$PROJ").lock"
OLOCK1="$L/c1/index.db.project-$(h16 "$OTHER").lock"
CLOCK1="$L/c1/index.db.lock"
SLOCK1="$L/c1/index.db.project-$(h16 "$PLINK").lock"
CLOCK3="$L/c3/index.db.lock"
CLOCK4="$L/c4/index.db.lock"
BIN="$SCRATCH/bin/lumen"; cp "$(command -v bash)" "$BIN"; chmod +x "$BIN"
export LUMEN_BIN="$BIN"
printf 'sleep 60 & wait\n' > "$SCRATCH/wd/index"
cat > "$PROJ/stdio" <<'SRV'
read -r l
printf '%s\n' '{"jsonrpc":"2.0","id":1,"result":"FAKE-SERVED"}'
exit 0
SRV
EXPECT_OUT='{"jsonrpc":"2.0","id":1,"result":"FAKE-SERVED"}'
unset LUMEN_MCP_ALLOW_CONCURRENT_INDEX LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL LUMEN_MCP_PROJECT LUMEN_MCP_TEST_LOCK_TABLE

HOLDER='import fcntl, os, sys, time
p, mode, secs, ready = sys.argv[1:5]
fd = os.open(p, os.O_RDWR | os.O_CREAT, 0o644)
fcntl.flock(fd, fcntl.LOCK_EX if mode == "ex" else fcntl.LOCK_SH)
open(ready, "w").close()
time.sleep(float(secs))'
start_holder() { # $1 lock path, $2 ex|sh, $3 secs -> sets HP (waits until the lock is taken)
    local ready="$SCRATCH/ready.$RANDOM$RANDOM" i
    python3 -I -c "$HOLDER" "$1" "$2" "$3" "$ready" >/dev/null 2>&1 &
    HP=$!; PIDS+=("$HP")
    for i in $(seq 1 50); do [ -e "$ready" ] && return 0; sleep 0.1; done
    return 1
}
start_waiter() { # $1 lock path (blocks on LOCK_EX) -> sets WP
    python3 -I -c "$HOLDER" "$1" ex 60 "$SCRATCH/never" >/dev/null 2>&1 &
    WP=$!; PIDS+=("$WP"); sleep 0.5
}
# control needle: does /proc/locks show <lock file> held by <pid> in <READ|WRITE>, as holder or waiter?
lock_seen() { # $1 path $2 pid $3 READ|WRITE $4 holder|waiter
    python3 -I - "$@" <<'PY'
import os, sys
path, pid, mode, kind = sys.argv[1:5]
st = os.stat(path)
key = "%02x:%02x:%d" % (os.major(st.st_dev), os.minor(st.st_dev), st.st_ino)
for line in open("/proc/locks"):
    f = line.split()
    waiter = len(f) > 1 and f[1] == "->"
    if waiter:
        f = [f[0]] + f[2:]
    if len(f) >= 6 and f[5] == key and f[4] == pid and f[3] == mode and waiter == (kind == "waiter"):
        sys.exit(0)
sys.exit(1)
PY
}
now_ms() { local t="$EPOCHREALTIME"; echo $(( ${t%.*} * 1000 + 10#${t#*.} / 1000 )); }
run_wrap() { # serve once; sets RC OUT ERR EL (whole seconds) MS (milliseconds). $1 = client timeout s
    local t0=$SECONDS m0; m0="$(now_ms)"
    echo '{"jsonrpc":"2.0","id":1,"method":"ping"}' | (cd "$SCRATCH" && timeout "${1:-60}" bash "$WRAP" --project "$PROJ") >"$SCRATCH/out" 2>"$SCRATCH/err"
    RC=$?; EL=$((SECONDS - t0)); MS=$(( $(now_ms) - m0 )); OUT="$(cat "$SCRATCH/out")"; ERR="$(cat "$SCRATCH/err")"
}
served() { [ "$RC" -eq 0 ] && [ "$OUT" = "$EXPECT_OUT" ]; }   # exact: nothing but the server output
lines()  { [ -z "$ERR" ] && echo 0 || printf '%s\n' "$ERR" | wc -l; }
# Every --dry-run call is bounded: --dry-run runs the real wait (its "writer" field reports the
# outcome), so with a writer present and a large WAIT it would wait that long. DRY_T bounds it.
DRY_T=20
dry() { timeout "$DRY_T" bash "$WRAP" --project "$PROJ" --dry-run "$@"; }
dry_json() { dry 2>/dev/null | head -1; }
quiet_case() { # $1 id $2 description: expect served at once with empty stderr
    run_wrap
    if served && [ -z "$ERR" ] && [ "$EL" -lt 2 ]; then ok "$1" "$2"; else bad "$1" "$2: rc=$RC el=$EL out=[$OUT] err=[$ERR]"; fi
}
writer_case() { # $1 id $2 description $3 holder pid: expect ONE warning naming the pid after WAIT=1
    export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'WARNING' && printf '%s' "$ERR" | grep -Fq "pid $3"; then
        ok "$1" "$2"; else bad "$1" "$2: rc=$RC el=$EL out=[$OUT] err=[$ERR]"; fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
}

# ---- W01 positive control: no writer ----------------------------------------------------------
quiet_case 01 "no writer: served at once, stderr empty, stdout exact"

# ---- W02 argv-only processes are not writers -----------------------------------------------------
( cd "$SCRATCH/wd" && exec "$BIN" index "$PROJ" ) >/dev/null 2>&1 &
AP=$!; PIDS+=("$AP")
python3 -I -c 'import time; time.sleep(60)' "$BIN" index "$PROJ" >/dev/null 2>&1 &
CP=$!; PIDS+=("$CP"); sleep 0.5
if [ "$(readlink "/proc/$AP/exe" 2>/dev/null)" != "$BIN" ] || ! tr '\0' ' ' < "/proc/$CP/cmdline" | grep -Fq "$BIN index $PROJ"; then
    bad 02 "control needle: fixture processes are not what they claim"
else
    quiet_case 02 "lumen-exe 'index <root>' without the lock, and a quoting carrier, are not writers"
fi
killpid "$AP"; killpid "$CP"

# ---- W03 stale lock file ----------------------------------------------------------------------------
: > "$PLOCK1"
quiet_case 03 "an unlocked project lock file is not a writer"

# ---- W04 exclusive holder outlives the wait ---------------------------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=3 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'WARNING' && printf '%s' "$ERR" | grep -Fq "pid $HP" \
       && ! printf '%s' "$ERR" | grep -q 'inode only' && [ "$MS" -ge 2000 ] && [ "$MS" -lt 4500 ]; then
        ok 04 "waited ${MS} ms (WAIT=3), served, one warning naming pid $HP, exact match"
    else bad 04 "rc=$RC ms=$MS lines=$(lines) out=[$OUT] err=[$ERR]"; fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else bad 04 "control needle: holder pid ${HP:-?} not seen as WRITE in /proc/locks"; fi
killpid "$HP"

# ---- W05 exclusive holder releases inside the wait --------------------------------------------------
if start_holder "$PLOCK1" ex 2 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=20 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'finished' && ! printf '%s' "$ERR" | grep -q 'WARNING' && [ "$EL" -ge 1 ] && [ "$EL" -lt 10 ]; then
        ok 05 "waited ${EL}s for the holder to release, served, one notice"
    else bad 05 "rc=$RC el=$EL lines=$(lines) out=[$OUT] err=[$ERR]"; fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else bad 05 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W06 bypass ---------------------------------------------------------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1 LUMEN_MCP_WRITER_WAIT=30
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -Fq 'LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1' && [ "$EL" -lt 2 ]; then
        ok 06 "bypass served in ${EL}s with one notice"
    else bad 06 "rc=$RC el=$EL lines=$(lines) err=[$ERR]"; fi
    unset LUMEN_MCP_ALLOW_CONCURRENT_INDEX LUMEN_MCP_WRITER_WAIT
else bad 06 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W07 numeric validation -----------------------------------------------------------------------------
w7=""
for v in abc -1 1.5 " 3" "3 " 08 010 007 00 99999999999999999999 3601; do
    LUMEN_MCP_WRITER_WAIT="$v" dry >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 2 ] || w7="$w7 WAIT='$v'->$rc"
done
for v in 0 abc 01 61 99999999999999999999; do
    LUMEN_MCP_WRITER_POLL="$v" dry >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 2 ] || w7="$w7 POLL='$v'->$rc"
done
for v in 0 "" 3600 10; do
    LUMEN_MCP_WRITER_WAIT="$v" dry >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 0 ] || w7="$w7 WAIT='$v'->$rc(expected 0)"
done
for v in 1 60; do
    LUMEN_MCP_WRITER_POLL="$v" dry >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 0 ] || w7="$w7 POLL='$v'->$rc(expected 0)"
done
if [ -z "$w7" ]; then ok 07 "invalid/out-of-cap WAIT and POLL exit 2; 0, empty and caps accepted"; else bad 07 "$w7"; fi

# ---- W08 shared holder of the project lock ---------------------------------------------------------------
if start_holder "$PLOCK1" sh 60 && lock_seen "$PLOCK1" "$HP" READ holder; then
    quiet_case 08 "a shared holder of the project lock is not a writer"
else bad 08 "control needle: shared holder not seen"; fi
killpid "$HP"

# ---- W09 another project's lock in the same collection ---------------------------------------------------
if start_holder "$OLOCK1" ex 60 && lock_seen "$OLOCK1" "$HP" WRITE holder; then
    quiet_case 09 "an exclusive holder of another project's lock is not a writer"
else bad 09 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W10 collection lock of a collection that registers PROJ -------------------------------------------
if start_holder "$CLOCK1" ex 60 && lock_seen "$CLOCK1" "$HP" WRITE holder; then
    writer_case 10 "exclusive collection lock (lumen clean) of this project's collection is a writer" "$HP"
else bad 10 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W11 collection lock of an unrelated collection ------------------------------------------------------
if start_holder "$CLOCK3" ex 60 && lock_seen "$CLOCK3" "$HP" WRITE holder; then
    quiet_case 11 "exclusive collection lock of an unrelated collection is not a writer"
else bad 11 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W12 this project's lock in a second collection ------------------------------------------------------
if start_holder "$PLOCK2" ex 60 && lock_seen "$PLOCK2" "$HP" WRITE holder; then
    writer_case 12 "exclusive project lock in a second collection is a writer" "$HP"
else bad 12 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W13 shared holder + blocked exclusive waiter --------------------------------------------------------
if start_holder "$PLOCK1" sh 60 && lock_seen "$PLOCK1" "$HP" READ holder; then
    start_waiter "$PLOCK1"
    if lock_seen "$PLOCK1" "$WP" WRITE waiter; then
        quiet_case 13 "a blocked exclusive waiter is not a writer"
    else bad 13 "control needle: waiter line not seen in /proc/locks"; fi
    killpid "$WP"
else bad 13 "control needle: shared holder not seen"; fi
killpid "$HP"

# ---- W14 stdout purity with a writer present ----------------------------------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if [ "$RC" -eq 0 ] && [ "$OUT" = "$EXPECT_OUT" ] && [ -n "$ERR" ]; then ok 14 "stdout is exactly the server output while the notice goes to stderr"
    else bad 14 "rc=$RC out=[$OUT] err=[$ERR]"; fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else bad 14 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W15 dry-run JSON reports the effective wait/poll ---------------------------------------------------------
j1="$(dry_json)"; j2="$(LUMEN_MCP_WRITER_WAIT=7 LUMEN_MCP_WRITER_POLL=3 dry_json)"
if printf '%s' "$j1" | grep -Fq '"writer_wait_s": 2' && printf '%s' "$j1" | grep -Fq '"writer_poll_s": 1' \
   && printf '%s' "$j2" | grep -Fq '"writer_wait_s": 7' && printf '%s' "$j2" | grep -Fq '"writer_poll_s": 3'; then
    ok 15 "dry-run reports default wait 2 s / poll 1 s and honours overrides"
else bad 15 "default=[$j1] override=[$j2]"; fi

# ---- W16 last sleep clamped to the time left ---------------------------------------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=2 LUMEN_MCP_WRITER_POLL=5
    run_wrap
    if served && printf '%s' "$ERR" | grep -q 'WARNING' && [ "$EL" -lt 4 ]; then ok 16 "WAIT=2 POLL=5 served after ${EL}s (clamped)"
    else bad 16 "rc=$RC el=$EL err=[$ERR]"; fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else bad 16 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W17 SIGTERM during the wait leaves no orphan sleep -------------------------------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    LUMEN_MCP_WRITER_WAIT=30 LUMEN_MCP_WRITER_POLL=20 bash "$WRAP" --project "$PROJ" </dev/null >/dev/null 2>&1 &
    XP=$!; PIDS+=("$XP"); sleep 1.5
    kids="$(pgrep -P "$XP" 2>/dev/null | tr '\n' ' ')"
    if [ -z "$kids" ]; then
        bad 17 "control needle: the waiting wrapper has no child to orphan"
    else
        kill -TERM "$XP" 2>/dev/null; wait "$XP" 2>/dev/null; xrc=$?; sleep 0.5
        alive=""
        for k in $kids; do kill -0 "$k" 2>/dev/null && alive="$alive $k"; done
        if [ -z "$alive" ] && [ "$xrc" -eq 143 ]; then ok 17 "SIGTERM: exit 143, no child survives (children were: $kids)"
        else bad 17 "after SIGTERM: exit $xrc (expected 143), orphans:${alive:- none}"; for k in $alive; do killpid "$k"; done; fi
    fi
    killpid "$XP"
else bad 17 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W18 default wait fits inside a 5 s client timeout ----------------------------------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    run_wrap 5
    if served && printf '%s' "$ERR" | grep -q 'WARNING'; then ok 18 "default wait: served in ${EL}s under a 5 s client timeout"
    else bad 18 "rc=$RC el=$EL out=[$OUT] err=[$ERR]"; fi
else bad 18 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W19 no exit 5 anywhere -------------------------------------------------------------------------------------------
if grep -Eq '(^|[^0-9])die 5([^0-9]|$)' "$WRAP"; then bad 19 "the wrapper still has a 'die 5' path"; else ok 19 "no exit-5 refusal path in the wrapper"; fi

# ---- W20 lock named after a registered symlink spelling of the root ------------------------------------------------
if [ "$(h16 "$PLINK")" != "$(h16 "$PROJ")" ] && start_holder "$SLOCK1" ex 60 && lock_seen "$SLOCK1" "$HP" WRITE holder; then
    writer_case 20 "a lock named after a registered symlink spelling of the root is a writer" "$HP"
else bad 20 "control needle: symlink-spelling holder not seen (or hashes equal)"; fi
killpid "$HP"

# ---- W21 lock table unreadable at the first scan --------------------------------------------------------------------
: > "$PLOCK1"   # a lock file must exist, otherwise the table is never read
export LUMEN_MCP_TEST_LOCK_TABLE="$SCRATCH/no-such-locks"
run_wrap
dj="$(dry_json)"
if served && [ "$(lines)" -eq 2 ] && printf '%s' "$ERR" | grep -q 'TEST SEAM' && printf '%s' "$ERR" | grep -q 'could not be read' && [ "$EL" -lt 2 ] \
   && printf '%s' "$dj" | grep -Fq '"writer": "unknown"'; then
    ok 21 "unreadable lock table: served at once, one notice, dry-run writer unknown"
else bad 21 "rc=$RC el=$EL lines=$(lines) out=[$OUT] err=[$ERR] dry=[$dj]"; fi
unset LUMEN_MCP_TEST_LOCK_TABLE

# ---- W22 lock table becomes unreadable during the wait -----------------------------------------------------------
LINK="$SCRATCH/locks-link"
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    ln -s /proc/locks "$LINK"
    export LUMEN_MCP_TEST_LOCK_TABLE="$LINK" LUMEN_MCP_WRITER_WAIT=6 LUMEN_MCP_WRITER_POLL=1
    ( sleep 1.5; rm -f -- "${LINK:?}" ) &
    RMP=$!; PIDS+=("$RMP")
    run_wrap
    wait "$RMP" 2>/dev/null
    if served && [ "$(lines)" -eq 2 ] && printf '%s' "$ERR" | grep -q 'then the writer check failed: the lock table' \
       && printf '%s' "$ERR" | grep -Fq "pid $HP" && [ "$EL" -lt 6 ]; then
        ok 22 "lock table lost during the wait: served after ${EL}s, one notice naming pid $HP"
    else bad 22 "rc=$RC el=$EL lines=$(lines) out=[$OUT] err=[$ERR]"; fi
    unset LUMEN_MCP_TEST_LOCK_TABLE LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
    rm -f -- "${LINK:?}"
else bad 22 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W23 SIGINT during the wait: exit 130, no orphan sleep -----------------------------------------------------
# A non-interactive shell starts background jobs with SIGINT ignored, and bash cannot trap a signal that
# was ignored on entry, so the wrapper is started with SIGINT reset to its default (env --default-signal).
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    LUMEN_MCP_WRITER_WAIT=30 LUMEN_MCP_WRITER_POLL=20 env --default-signal=INT bash "$WRAP" --project "$PROJ" </dev/null >/dev/null 2>&1 &
    XP=$!; PIDS+=("$XP"); sleep 1.5
    kids="$(pgrep -P "$XP" 2>/dev/null | tr '\n' ' ')"
    if [ -z "$kids" ]; then
        bad 23 "control needle: the waiting wrapper has no child to orphan"
    else
        kill -INT "$XP" 2>/dev/null; wait "$XP" 2>/dev/null; xrc=$?; sleep 0.5
        alive=""
        for k in $kids; do kill -0 "$k" 2>/dev/null && alive="$alive $k"; done
        if [ -z "$alive" ] && [ "$xrc" -eq 130 ]; then ok 23 "SIGINT: exit 130, no child survives (children were: $kids)"
        else bad 23 "after SIGINT: exit $xrc (expected 130), orphans:${alive:- none}"; for k in $alive; do killpid "$k"; done; fi
    fi
    killpid "$XP"
else bad 23 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W24 WAIT=0: no wait at all ---------------------------------------------------------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=0
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'WARNING' && printf '%s' "$ERR" | grep -Fq 'after 0s' && [ "$MS" -lt 1000 ]; then
        ok 24 "WAIT=0 with a writer: served in ${MS} ms, warning says 'after 0s'"
    else bad 24 "rc=$RC ms=$MS lines=$(lines) err=[$ERR]"; fi
    unset LUMEN_MCP_WRITER_WAIT
else bad 24 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W25 the holder changes during the wait: the warning names the CURRENT holder ------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    start_waiter "$PLOCK1"
    if lock_seen "$PLOCK1" "$WP" WRITE waiter; then
        FIRST="$HP"
        ( sleep 1.5; kill "$FIRST" 2>/dev/null ) &
        KP=$!; PIDS+=("$KP")
        export LUMEN_MCP_WRITER_WAIT=4 LUMEN_MCP_WRITER_POLL=1
        run_wrap
        unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
        wait "$KP" 2>/dev/null
        if ! lock_seen "$PLOCK1" "$WP" WRITE holder; then
            bad 25 "control needle: the waiter $WP did not take over the lock"
        elif served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -Fq "WARNING: pid $WP still holds" && ! printf '%s' "$ERR" | grep -Fq "pid $FIRST "; then
            ok 25 "holder changed $FIRST -> $WP during the wait; the warning names $WP"
        else bad 25 "first=$FIRST current=$WP rc=$RC lines=$(lines) err=[$ERR]"; fi
    else bad 25 "control needle: waiter line not seen in /proc/locks"; fi
    killpid "$WP"
else bad 25 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W26 a crashed scan is "unknown", never "none" ----------------------------------------------------------------------
: > "$PLOCK1"   # a lock file must exist, otherwise the table is never read
printf '1: FLOCK  ADVISORY  WRITE 1 \377\376 0 EOF\n' > "$SCRATCH/bad-locks"   # not valid text: decoding raises, not OSError
export LUMEN_MCP_TEST_LOCK_TABLE="$SCRATCH/bad-locks"
run_wrap
dj="$(dry_json)"
if served && printf '%s' "$ERR" | grep -Fq 'writer check unknown: the lock scan itself failed (exit 1)' && [ "$EL" -lt 2 ] \
   && printf '%s' "$dj" | grep -Fq '"writer": "unknown"'; then
    ok 26 "a crashed scan reads as unknown (exit 1 named), served at once"
else bad 26 "rc=$RC el=$EL out=[$OUT] err=[$ERR] dry=[$dj]"; fi
unset LUMEN_MCP_TEST_LOCK_TABLE

# ---- W27 collection lock of a collection that registers ONLY the symlink spelling ---------------------------------------
if start_holder "$CLOCK4" ex 60 && lock_seen "$CLOCK4" "$HP" WRITE holder; then
    writer_case 27 "collection lock of a collection registering only the symlink spelling is a writer" "$HP"
else bad 27 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W28 a bypass value other than exactly 1 does not bypass --------------------------------------------------------------
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_ALLOW_CONCURRENT_INDEX=true LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'WARNING' && ! printf '%s' "$ERR" | grep -q 'LUMEN_MCP_ALLOW_CONCURRENT_INDEX'; then
        ok 28 "LUMEN_MCP_ALLOW_CONCURRENT_INDEX=true waited (no bypass)"
    else bad 28 "rc=$RC el=$EL lines=$(lines) err=[$ERR]"; fi
    unset LUMEN_MCP_ALLOW_CONCURRENT_INDEX LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else bad 28 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W29 the test seam is labelled and fenced ---------------------------------------------------------------------------
w29=""
: > "$SCRATCH/empty-locks"
export LUMEN_MCP_TEST_LOCK_TABLE="$SCRATCH/empty-locks"
run_wrap
served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'TEST SEAM' || w29="$w29 regular:rc=$RC err=[$ERR]"
dj="$(dry_json)"
printf '%s' "$dj" | grep -Fq "\"lock_table\": \"$SCRATCH/empty-locks\"" || w29="$w29 dry=[$dj]"
unset LUMEN_MCP_TEST_LOCK_TABLE
dj="$(dry_json)"
printf '%s' "$dj" | grep -Fq '"lock_table": "/proc/locks"' || w29="$w29 default-dry=[$dj]"
mkfifo "$SCRATCH/fifo-locks"
for seam in "$SCRATCH/fifo-locks" /dev/null; do
    m0="$(now_ms)"
    e="$(LUMEN_MCP_TEST_LOCK_TABLE="$seam" timeout 10 bash "$WRAP" --project "$PROJ" </dev/null 2>&1 >/dev/null)"; rc=$?
    ms=$(( $(now_ms) - m0 ))
    { [ "$rc" -eq 2 ] && printf '%s' "$e" | grep -q 'regular file' && [ "$ms" -lt 3000 ]; } || w29="$w29 seam=$seam:rc=$rc,ms=$ms,err=[$e]"
done
if [ -z "$w29" ]; then ok 29 "seam: one TEST SEAM line, lock_table in dry-run, FIFO and /dev/null refused (exit 2)"; else bad 29 "$w29"; fi

# ---- W30 inode-only match (device part differs, as on overlayfs/btrfs) --------------------------------------------------
: > "$PLOCK1"
ino="$(stat -c %i "$PLOCK1")"
printf '1: FLOCK  ADVISORY  WRITE 424242 ff:ff:%s 0 EOF\n' "$ino" > "$SCRATCH/odd-dev-locks"
export LUMEN_MCP_TEST_LOCK_TABLE="$SCRATCH/odd-dev-locks" LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
run_wrap
if served && [ "$(lines)" -eq 2 ] && printf '%s' "$ERR" | grep -Fq 'WARNING: pid 424242' && printf '%s' "$ERR" | grep -q 'matched by inode only'; then
    ok 30 "device mismatch, inode match: counted as a writer, warning says 'matched by inode only'"
else bad 30 "ino=$ino rc=$RC lines=$(lines) err=[$ERR]"; fi
unset LUMEN_MCP_TEST_LOCK_TABLE LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL

echo "cases=$CASES failed=$FAILED"
[ "$FAILED" -eq 0 ]
