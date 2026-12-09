#!/usr/bin/env bash
# test_lumen_mcp_writer_wait.sh — hermetic tests of the lumen_mcp.sh concurrent-writer handling
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Prove, with no real Lumen index, no embedder and no network, that scripts/lumen/lumen_mcp.sh
# decides "a writer is running" from Lumen's OWN advisory flock, read from the kernel's /proc/locks
# (never from process argv and never from a file named by an environment variable), and that it never
# makes an MCP client time out:
#   W01 no writer: serves at once, stderr empty, stdout is exactly the server output  [positive control]
#   W02 a lumen-named process `lumen index <root>` that holds NO lock, and a python carrier quoting
#       the same words, are NOT writers
#   W03 a stale (unlocked) project lock file is NOT a writer
#   W04 an exclusive holder of the project lock that outlives WAIT=3: the wrapper's own measured wait
#       ("after Ns" in the warning) is at least WAIT; the sleep ledger has each sleep <= POLL and sums to
#       at most WAIT (exact); the count and the clock are contrast-bounded (WAIT + 30/2 s); ONE warning
#       naming the holder pid, no "matched by inode only" note (exact
#       device:inode match); --dry-run reports writer "alive"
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
#   W21 [bwrap: mode-0000 file over /proc/locks] the lock table cannot be read at the first scan:
#       served at once, ONE "could not be read (PermissionError ...)" line, --dry-run writer "unknown"
#   W22 [bwrap: the holder's real /proc/locks line over /proc/locks, chmod 000 after 1.5 s] the table
#       becomes unreadable DURING the wait: served before WAIT ends, ONE "then the writer check failed"
#       line naming the pid and the MEASURED wait (not WAIT); the same during --dry-run gives writer
#       "unknown" (never "none")
#   W23 SIGINT during the wait (SIGINT at its default disposition, as from a terminal): exit status
#       130 and no orphan `sleep` child
#   W24 WAIT=0 with a live writer: no wait at all, the warning says "after 0s" (exact, from the wrapper's
#       own count), the sleep ledger is empty, served in under POLL/2 with POLL=30 (contrast)
#   W25 the holder CHANGES during the wait (a blocked waiter takes the lock when the first holder
#       dies): the warning names the CURRENT holder, not the first one
#   W26 [bwrap: undecodable bytes over /proc/locks] the lock scan CRASHES: writer "unknown", exactly
#       ONE stderr line "the lock scan itself failed (exit 1): scan crashed: UnicodeDecodeError ...",
#       no traceback, never "none"
#   W27 a collection that registers the project ONLY under a symlink spelling: its collection lock
#       (`lumen clean`) IS a writer (registration is compared by realpath)
#   W28 LUMEN_MCP_ALLOW_CONCURRENT_INDEX=true (anything but exactly 1) does NOT bypass: it waits
#   W29 no environment variable changes which lock table is read: with a real holder and the former
#       switches (LUMEN_MCP_PROC_LOCKS, LUMEN_MCP_TEST_LOCK_TABLE) and look-alikes pointing at an empty
#       file, the holder is still found. Static census, class-wide (not a name list): EVERY variable the
#       wrapper's code expands ($NAME or ${NAME) is on an allowlist of the documented inputs and the
#       wrapper's own locals; no indirect expansion ${!...}, no printenv; the embedded Python contains
#       no "environ" and no "getenv"; LOCK_TABLE is assigned once, to /proc/locks
#   W30 [bwrap overlay, live] a real holder on an overlayfs data dir (stat() device differs from the
#       /proc/locks device, inode equal): IS a writer, the warning says "matched by inode only",
#       --dry-run writer "alive"
#   W31 [bwrap overlay, live] a holder that releases inside the wait: ONE "finished" notice that says
#       "matched by inode only" and names the MEASURED wait; --dry-run writer "finished"
#   W32 [bwrap overlay, live] bypass: the notice says "matched by inode only"; --dry-run writer "bypass"
#   W33 [bwrap overlay, live] SHARED holders of the collection lock and of the project lock, matched by
#       inode only, are NOT writers
#   W34 [bwrap overlay, live] an exclusive holder of the collection lock (`lumen clean`), matched by
#       inode only, IS a writer
#   W35 [bwrap: a FIFO over /proc/locks] a non-regular lock table: served at once (never blocks), ONE
#       "could not be read (... not a regular file)" line, --dry-run writer "unknown"
#   W36 modules planted in the client's launch directory (hashlib.py, glob.py, sqlite3.py, json.py) are
#       NOT imported by any of the wrapper's three python3 calls (the registry read, the lock scan, the
#       --dry-run JSON line), on a normal start and on --dry-run
#   W37 a registry index.db that exists but cannot be read: with no writer, "unknown" (never "none"),
#       ONE line naming the registry; with a writer elsewhere, still a WARNING; an exclusive holder of
#       that collection's lock IS a writer (conservative); a collection without index.db is normal.
#       Also: the same with NO lock file anywhere under the data dir (the no-keys path) is still
#       "unknown"; an index.db that is a DANGLING symlink is unreadable, not absent ("unknown")
#       The no-writer start runs with WAIT=30 and is "served at once" by contrast (under WAIT/2, no sleep);
#       the retry pauses are checked exactly in the registry log (0.05 0.1 0.2 per read of the bad registry).
#   W38 --dry-run JSON is valid JSON when the project path contains '"' and '\', and its project field
#       is that path
#   W39 an exact match whose lock path contains the text " inode " is NOT labelled "matched by inode only"
#   W40 [bwrap tmpfs] an exact match on a device whose numbers print differently in hex and decimal:
#       IS a writer, no "inode only" label (the /proc/locks key is hex). SKIP (never FAIL) when the tmpfs
#       device prints the same in hex and decimal (the precondition cannot be built, §11.4.3)
#   W41 [bwrap overlay, live] an inode-only WRITE holder TOGETHER with an unreadable registry: still a
#       writer ("alive", labelled inode only), never "unknown" or "none"
#   W42 [bwrap: two fixture lines over /proc/locks] an exact holder line followed by an inode-only
#       holder line: the notice IS labelled "matched by inode only" (every holder line is looked at)
#   W43 --help prints the whole header: from line 2 to the line before `set -uo pipefail`
#   W44 a registry read that fails ONCE (corrupt, replaced by the valid registry as soon as it is opened;
#       inotify fixture, the torn-read class) is retried by the root enumeration: served, not exit 3
#   W45 the same for the lock scan: a registry valid for the root enumeration and torn for the scan's
#       first read is retried: writer "none", no "unknown" line. The precondition (the scan really read
#       the torn file) is proven per attempt from the watcher's inotify event order; up to 3 attempts
#   W46-W53 (round 6; the full list with what each proves is in docs/scripts/test_lumen_mcp_writer_wait.md):
#       W46 a failed root enumeration or an unreadable registry is "cannot tell", never "not indexed";
#       W47/W48 retry count and pause list of a registry torn on consecutive opens; W49 a registry under
#       an exclusive SQLite lock still reads (immutable read); W50 '?', '#' and '%41' in the data path;
#       W51 the timing census; W52 a registered root is normalised; W53 no early-exit reader at the end
#       of a pipeline under pipefail, in the wrapper or in this suite
#
# Cases marked [bwrap] run the UNCHANGED wrapper inside `bwrap --dev-bind / /` with one fixture mounted
# over /proc/locks (or an overlayfs/tmpfs over a data directory). They are fixture INPUTS read through
# the production path (§11.4.289(C)(2)); the wrapper has no test switch. Where bwrap is missing or its
# control needle fails (a fixture bound over /proc/locks must read back), those cases are SKIPPED with
# the reason, never counted as passed, and the suite exits 4.
#
# ── How the fixtures work ───────────────────────────────────────────────
# Lock holders are python3 processes that call flock(2) on the exact lock file name Lumen v0.0.42
# uses (internal/indexlock/lock.go: <collection>/index.db.project-<sha256(root)[:16]>.lock for the
# project, <collection>/index.db.lock for the collection). Every holder case first checks, as a
# control needle, that /proc/locks shows the fixture's lock with the expected mode and pid (exact
# device:inode, or inode with a DIFFERENT device for the overlay cases), so a PASS cannot come from an
# instrument that sees nothing. These are logic tests of the wrapper with fixture processes on the
# real /proc; they are NOT live evidence about the real lumen indexer (§11.4.289(C)).
#
# ── Usage ───────────────────────────────────────────────────────────────
#   test_lumen_mcp_writer_wait.sh             # exit 0 iff every case ran and passed
#   WRAP=<path> test_lumen_mcp_writer_wait.sh # run against another copy (mutation runs)
#   (internal) test_lumen_mcp_writer_wait.sh __inner <case-function>   # one case inside bwrap
# ── Outputs ── one "Wnn PASS|FAIL|SKIP|PRECONDITION-NOT-BUILT <detail>" line per case; final
#    "cases=N failed=M skipped=K pnb=P". Exit 0 = all passed; 1 = a case failed; 5 = none failed but a
#    fixture precondition was not built; 4 = none of those but some were skipped (never a pass).
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed on exit). Every fixture
#    process is a direct child of this script (or of its own bwrap child) and is killed by its exact
#    pid; holders have no children, and the one fixture that has a child (W02) has that child killed
#    by parent pid. bwrap runs with --die-with-parent. It never sets HOME and never touches a real index.
# ── Dependencies ── bash, python3 (stdlib), coreutils, procps (pkill -P, pgrep -P), bwrap (optional).
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
SELF="$HERE/$(basename -- "${BASH_SOURCE[0]:-$0}")"
INNER=""
if [ "${1:-}" = "__inner" ]; then INNER="${2:?__inner needs a case function}"; fi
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
FAILED=0; CASES=0; SKIPPED=0
ok()   { CASES=$((CASES + 1)); echo "W$1 PASS ${2:-}"; }
bad()  { CASES=$((CASES + 1)); FAILED=$((FAILED + 1)); echo "W$1 FAIL ${2:-}"; }
skip() { CASES=$((CASES + 1)); SKIPPED=$((SKIPPED + 1)); NOHIT="$NOHIT $1"; echo "W$1 SKIP ${2:-}"; }
NOHIT=""   # cases that did not run their assertions (SKIP or PRECONDITION-NOT-BUILT): exempt from the W51 hit check

if [ -z "$INNER" ]; then
    WRAP="${WRAP:-$HERE/../lumen_mcp.sh}"
    SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/lumen_ww.XXXXXX")"; : "${SCRATCH:?}"
    cleanup() {
        local p
        for p in "${PIDS[@]:-}"; do killpid "$p"; done
        chmod -R u+rwX -- "${SCRATCH:?}" 2>/dev/null
        rm -rf -- "${SCRATCH:?}"
    }
else
    : "${SCRATCH:?inner mode needs SCRATCH from the outer suite}" "${WRAP:?}"
    cleanup() { local p; for p in "${PIDS[@]:-}"; do killpid "$p"; done; }   # the outer run owns SCRATCH
fi
trap cleanup EXIT

# ---- fixtures (outer run only; inner runs inherit them through the environment) -------------------
h16() { printf '%s' "$1" | sha256sum | cut -c1-16; }
mkdb() { # $1 db path, $2.. registered roots
    python3 -I - "$@" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("create table projects(path text)")
for r in sys.argv[2:]:
    c.execute("insert into projects values(?)", (r,))
c.commit()
PY
}
if [ -z "$INNER" ]; then
    export WRAP SCRATCH XDG_DATA_HOME="$SCRATCH/xdg"
    export L="$XDG_DATA_HOME/lumen"
    mkdir -p "$L/c1" "$L/c2" "$L/c3" "$L/c4" "$L/c5" "$L/c inode 6" "$L/c7-no-registry" "$L/ct" \
             "$SCRATCH/proj" "$SCRATCH/other" "$SCRATCH/bin" "$SCRATCH/wd" "$SCRATCH/q\"uo\\te"
    PROJ="$(cd "$SCRATCH/proj" && pwd -P)"; OTHER="$(cd "$SCRATCH/other" && pwd -P)"
    PROJQ="$(cd "$SCRATCH/q\"uo\\te" && pwd -P)"
    ln -s "$PROJ" "$SCRATCH/plink"; PLINK="$SCRATCH/plink"
    mkdb "$L/c1/index.db" "$PROJ" "$OTHER" "$PLINK"   # shared collection: several roots, one a symlink spelling
    mkdb "$L/c2/index.db" "$OTHER"           # second collection, PROJ not (yet) registered
    mkdb "$L/c3/index.db" "$OTHER"           # unrelated collection
    mkdb "$L/c4/index.db" "$PLINK"           # registers this project ONLY under its symlink spelling
    mkdb "$L/c5/index.db" "$PROJQ"           # a root whose path holds a double quote and a backslash
    mkdb "$L/c inode 6/index.db" "$PROJ"     # a collection whose path contains the text " inode "
    # c7-no-registry: a collection directory with no index.db (normal: not "unknown")
    # ct: an empty mount point; W40 mounts a tmpfs there inside bwrap
    export PROJ OTHER PROJQ PLINK
    export PLOCK1="$L/c1/index.db.project-$(h16 "$PROJ").lock"
    export PLOCK2="$L/c2/index.db.project-$(h16 "$PROJ").lock"
    export OLOCK1="$L/c1/index.db.project-$(h16 "$OTHER").lock"
    export CLOCK1="$L/c1/index.db.lock"
    export SLOCK1="$L/c1/index.db.project-$(h16 "$PLINK").lock"
    export CLOCK3="$L/c3/index.db.lock"
    export CLOCK4="$L/c4/index.db.lock"
    export ILOCK6="$L/c inode 6/index.db.project-$(h16 "$PROJ").lock"
    export BIN="$SCRATCH/bin/lumen"; cp "$(command -v bash)" "$BIN"; chmod +x "$BIN"
    export LUMEN_BIN="$BIN"
    printf 'sleep 60 & wait\n' > "$SCRATCH/wd/index"   # census: fixture (W02's lock-free "indexer" body)
    cat > "$PROJ/stdio" <<'SRV'
read -r l
printf '%s\n' '{"jsonrpc":"2.0","id":1,"result":"FAKE-SERVED"}'
exit 0
SRV
    # ---- hit recorders on the wrapper's PATH (fixtures; they change nothing the wrapper decides) ----
    # sleep: every `sleep` the wrapper runs is appended to $SLEEP_LEDGER, then the real sleep runs. A
    #   wait the wrapper should not make, a sleep longer than POLL or than the time left, or a total
    #   longer than WAIT is then a COUNT, not a wall-clock reading.
    # python3: for `python3 -I -` (the registry read and the lock scan) a fixture prelude is put in front
    #   of the program. It records every registry open and every pause of the retrying reader in
    #   $PYHOOK_DIR/calls.log. When $PYHOOK_DIR/sync exists (first line: a time limit in seconds, second
    #   line: one collection directory), each open of THAT collection's index.db is numbered and first
    #   waits until the swap watcher (W44-W48) has acknowledged every earlier open of it. That orders the
    #   opens against the watcher's renames; what runs and what the wrapper decides are unchanged.
    #   `python3 -c` (the --dry-run JSON line) is passed through.
    export REAL_SLEEP="$(command -v sleep)" REAL_PY="$(command -v python3)"
    mkdir -p "$SCRATCH/shim" "$SCRATCH/pyshim" "$SCRATCH/pyhook"
    # The sleep shim runs the real sleep as its child and records a TERM it receives in
    # $SLEEP_LEDGER.term, so "the wrapper signalled its sleep on exit" (W17, W23) is an EVENT, not a
    # reading of how long a leftover process lived.
    cat > "$SCRATCH/shim/sleep" <<'SH'
#!/bin/sh
[ -n "${SLEEP_LEDGER:-}" ] && printf '%s\n' "$*" >> "$SLEEP_LEDGER"
"$REAL_SLEEP" "$@" &
c=$!
trap '[ -n "${SLEEP_LEDGER:-}" ] && printf "TERM %s\n" "$*" >> "$SLEEP_LEDGER.term"; kill "$c" 2>/dev/null; exit 143' TERM
wait "$c"
SH
    cat > "$SCRATCH/pyshim/python3" <<'SH'
#!/bin/sh
if [ "$1" = "-I" ] && [ "$2" = "-" ]; then
    { cat "$PYHOOK_FILE"; cat; } | "$REAL_PY" "$@"; exit $?
fi
exec "$REAL_PY" "$@"
SH
    chmod 755 "$SCRATCH/shim/sleep" "$SCRATCH/pyshim/python3"
    export PYHOOK_FILE="$SCRATCH/pyhook.py"
    cat > "$PYHOOK_FILE" <<'PY'
import os as _hk_os, time as _hk_t, sqlite3 as _hk_q, urllib.parse as _hk_u
_hk_d = _hk_os.environ.get("PYHOOK_DIR", "")
_hk_sleep, _hk_conn = _hk_t.sleep, _hk_q.connect
def _hk_log(s):
    with open(_hk_os.path.join(_hk_d, "calls.log"), "a") as f:
        f.write(s + "\n")
def _hk_int(n):
    try:
        return int(open(_hk_os.path.join(_hk_d, n)).read() or 0)
    except (OSError, ValueError):
        return 0
def _hk_connect(_hk_db, *a, **k):
    reg = isinstance(_hk_db, str) and "index.db" in _hk_db
    sync = _hk_os.path.join(_hk_d, "sync")
    watched = False
    if reg and _hk_os.path.exists(sync):
        lim, wdir = (open(sync).read().split("\n") + ["", ""])[:2]
        watched = bool(wdir) and (wdir.rstrip("/") + "/index.db") in _hk_u.unquote(_hk_db)
        if watched:
            end = _hk_t.monotonic() + float(lim or 0)
            while _hk_int("ack") < _hk_int("opens") and _hk_t.monotonic() < end:
                _hk_sleep(0.01)
            if _hk_int("ack") < _hk_int("opens"):
                _hk_log("sync-timeout")
    if watched:
        n = _hk_int("opens") + 1
        with open(_hk_os.path.join(_hk_d, "opens"), "w") as f:
            f.write(str(n))
        _hk_log("open %d %s" % (n, _hk_db))
    elif reg:
        _hk_log("open - %s" % _hk_db)
    return _hk_conn(_hk_db, *a, **k)
def _hk_pause(x):
    _hk_log("pause %r" % (x,))
    _hk_sleep(x)
_hk_t.sleep = _hk_pause
_hk_q.connect = _hk_connect
PY
    export SLEEP_LEDGER="$SCRATCH/sleeps" PYHOOK_DIR="$SCRATCH/pyhook" TCHK_LOG="$SCRATCH/tchk.log"
    : > "$TCHK_LOG"
fi
EXPECT_OUT='{"jsonrpc":"2.0","id":1,"result":"FAKE-SERVED"}'
unset LUMEN_MCP_ALLOW_CONCURRENT_INDEX LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL LUMEN_MCP_PROJECT \
      LUMEN_MCP_TEST_LOCK_TABLE LUMEN_MCP_PROC_LOCKS

# ---- timing discipline (round 6, structural): no absolute wall-clock bound is an assertion ----------
# Every timing-dependent assertion goes through tchk, which records it (hit recorder, W51). Kinds:
#   contrast  "served at once": the case runs with WAIT=30, so a wrongful wait costs 30 s; the bound is
#             WAIT/2 and only a real wait can break it (no host-speed constant). W04 and W24 use the same
#             form with their own 30-s interval (W04: (WAIT+1)s + 30/2 s; W24: POLL=30, POLL/2).
#   count     the wrapper's own whole-second count ("after Ns", "waited Ns").
#   ledger    a count from a hit recorder (the sleep ledger, the registry open/pause log).
# Waits for a fixture EVENT (a holder took its lock, the wrapper started waiting) are not assertions:
# they poll for the event and give up after SAFETY seconds, SAFETY = max(30, 60 * B0) with B0 measured at suite start.
# A case whose fixture event never came reports PRECONDITION-NOT-BUILT (never PASS, never FAIL).
tchk() { # $1 case $2 kind $3 lhs $4 op $5 rhs $6 basis: evaluate [ lhs op rhs ] and record it
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "${6:-}" >> "$TCHK_LOG"
    [ "$3" "$4" "$5" ]
}
wait_for() { # poll (census: poll) until "$@" succeeds; 1 after SAFETY seconds
    local end=$((SECONDS + SAFETY))
    until "$@"; do [ "$SECONDS" -lt "$end" ] || return 1; sleep 0.05; done   # census: poll
}
has_lines() { [ "$(wc -l < "$1" 2>/dev/null || echo 0)" -ge "$2" ]; }   # $1 file has >= $2 lines
sleeps_n()   { wc -l < "$SLEEP_LEDGER" | tr -d ' '; }
sleeps_sum() { awk '{s += $1} END {printf "%d", s}' "$SLEEP_LEDGER"; }      # whole seconds (args are whole)
sleeps_max() { awk 'BEGIN {m = 0} {if ($1 > m) m = $1} END {printf "%d", m}' "$SLEEP_LEDGER"; }
pauses() { sed -n 's/^pause //p' "$PYHOOK_DIR/calls.log" 2>/dev/null | tr '\n' ' ' | sed 's/ $//'; }
hook_reset() { rm -f -- "$PYHOOK_DIR/calls.log" "$PYHOOK_DIR/opens" "$PYHOOK_DIR/ack" "$PYHOOK_DIR/sync"; }
pnb() { CASES=$((CASES + 1)); PNB=$((PNB + 1)); NOHIT="$NOHIT $1"; echo "W$1 PRECONDITION-NOT-BUILT ${2:-}"; }
PNB=0
HOLDER='import fcntl, os, sys, time
p, mode, secs, ready = sys.argv[1:5]
fd = os.open(p, os.O_RDWR | os.O_CREAT, 0o644)
fcntl.flock(fd, fcntl.LOCK_EX if mode == "ex" else fcntl.LOCK_SH)
open(ready, "w").close()
if secs.startswith("until:"):   # hold until the release file exists (event-driven release)
    while not os.path.exists(secs[6:]):
        time.sleep(0.02)
else:
    time.sleep(float(secs))'
start_holder() { # $1 lock path, $2 ex|sh, $3 secs|until:<file> -> sets HP (waits until the lock is taken)
    local ready="$SCRATCH/ready.$RANDOM$RANDOM"
    python3 -I -c "$HOLDER" "$1" "$2" "$3" "$ready" >/dev/null 2>&1 &
    HP=$!; PIDS+=("$HP")
    wait_for test -e "$ready"
}
start_waiter() { # $1 lock path (blocks on LOCK_EX) -> sets WP (waits until the waiter line is in /proc/locks)
    python3 -I -c "$HOLDER" "$1" ex 600 "$SCRATCH/never" >/dev/null 2>&1 &
    WP=$!; PIDS+=("$WP")
    wait_for lock_seen "$1" "$WP" WRITE waiter
}
# control needle: does /proc/locks show <lock file> held by <pid> in <READ|WRITE>, as holder or waiter?
# match: "exact" = same device:inode as stat(); "xdev" = same inode with a DIFFERENT device (overlayfs)
lock_seen() { # $1 path $2 pid $3 READ|WRITE $4 holder|waiter [$5 exact|xdev, default exact]
    python3 -I - "$@" <<'PY'
import os, sys
path, pid, mode, kind = sys.argv[1:5]
match = sys.argv[5] if len(sys.argv) > 5 else "exact"
st = os.stat(path)
key = "%02x:%02x:%d" % (os.major(st.st_dev), os.minor(st.st_dev), st.st_ino)
for line in open("/proc/locks"):
    f = line.split()
    waiter = len(f) > 1 and f[1] == "->"
    if waiter:
        f = [f[0]] + f[2:]
    if len(f) < 6 or f[4] != pid or f[3] != mode or waiter != (kind == "waiter"):
        continue
    if match == "exact" and f[5] == key:
        sys.exit(0)
    if match == "xdev" and f[5] != key and f[5].rsplit(":", 1)[-1] == str(st.st_ino):
        sys.exit(0)
sys.exit(1)
PY
}
now_ms() { local t="$EPOCHREALTIME"; echo $(( ${t%.*} * 1000 + 10#${t#*.} / 1000 )); }
WPATH() { printf '%s' "$SCRATCH/shim:${PYHOOK_ON:+$SCRATCH/pyshim:}$PATH"; }   # the wrapper's PATH
run_wrap() { # serve once; sets RC OUT ERR MS (milliseconds). $1 unused (kept for call shape), $2 = launch dir
    local m0; m0="$(now_ms)"; : > "$SLEEP_LEDGER"
    echo '{"jsonrpc":"2.0","id":1,"method":"ping"}' | (cd "${2:-$SCRATCH}" && PATH="$(WPATH)" timeout "$SAFETY" bash "$WRAP" --project "$PROJ") >"$SCRATCH/out" 2>"$SCRATCH/err"
    RC=$?; MS=$(( $(now_ms) - m0 )); OUT="$(cat "$SCRATCH/out")"; ERR="$(cat "$SCRATCH/err")"
}
served() { [ "$RC" -eq 0 ] && [ "$OUT" = "$EXPECT_OUT" ]; }   # exact: nothing but the server output
lines()  { [ -z "$ERR" ] && echo 0 || printf '%s\n' "$ERR" | wc -l; }
# contains: fixed-string test in pure bash. Never `printf | grep -q` in a condition here: under pipefail
# an early-exiting grep -q can SIGPIPE the printf and turn a match into a miss (or, negated, a miss into
# a match); W53 scans this file too.
contains() { case "$1" in *"$2"*) return 0 ;; esac; return 1; }
has()    { contains "$ERR" "$1"; }            # fixed-string search in the notice
waited_s() { printf '%s' "$ERR" | sed -n 's/.*waited \([0-9][0-9]*\)s.*/\1/p' | sed -n 1p; }
after_s()  { printf '%s' "$ERR" | sed -n 's/.* after \([0-9][0-9]*\)s (LUMEN_MCP_WRITER_WAIT=.*/\1/p' | sed -n 1p; }
# --dry-run runs the real wait (its "writer" field reports the outcome); it is bounded by SAFETY only
# (a hang guard), and it uses the same recorders as run_wrap (its sleeps go to the ledger).
dry() { : > "$SLEEP_LEDGER"; PATH="$(WPATH)" timeout "$SAFETY" bash "$WRAP" --project "$PROJ" --dry-run "$@"; }
dry_json() { dry 2>/dev/null | sed -n 1p; }
dry_writer() { # the "writer" field of --dry-run, parsed as JSON ("<invalid rc=N ...>" when the line is not JSON)
    local o e rc; e="$SCRATCH/dry.err"
    dry >"$SCRATCH/dry.out" 2>"$e"; rc=$?; o="$(head -1 "$SCRATCH/dry.out")"
    printf '%s\n' "$o" | python3 -I -c 'import json, sys
try:
    print(json.loads(sys.stdin.readline())["writer"])
except Exception:
    print("<invalid rc=%s out=[%s] err=[%s]>" % (sys.argv[1], sys.argv[2][:200], sys.argv[3][:300]))' \
        "$rc" "$o" "$(tr '\n' ' ' < "$e" 2>/dev/null)"
}
calib() { # B: median of 3 no-writer --dry-run starts, in ms (no holder may be live when this runs)
    local i a=() m0
    for i in 1 2 3; do m0="$(now_ms)"; dry >/dev/null 2>&1; a+=($(( $(now_ms) - m0 ))); done
    printf '%s\n' "${a[@]}" | sort -n | sed -n 2p
}
arm_on_first_sleep() { # run "$@" in the background once the wrapper's first sleep is in the ledger -> ARM
    : > "$SLEEP_LEDGER"
    ( wait_for has_lines "$SLEEP_LEDGER" 1 && "$@" ) &
    ARM=$!; PIDS+=("$ARM")
}
served_at_once() { # $1 case: the contrast check for a run made with WAIT=30 (see tchk); also no sleep at all
    tchk "$1" contrast "$MS" -lt 15000 "WAIT=30 -> WAIT/2" && tchk "$1" ledger "$(sleeps_n)" -eq 0 "no sleep"
}
quiet_case() { # $1 id $2 description: expect served at once (WAIT=30, no sleep) with empty stderr
    LUMEN_MCP_WRITER_WAIT=30 run_wrap
    if served && [ -z "$ERR" ] && served_at_once "$1"; then ok "$1" "$2"
    else bad "$1" "$2: rc=$RC ms=$MS sleeps=[$(tr '\n' ' ' < "$SLEEP_LEDGER")] out=[$OUT] err=[$ERR]"; fi
}
writer_case() { # $1 id $2 description $3 holder pid: expect ONE warning naming the pid after WAIT=1
    export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && contains "$ERR" 'WARNING' && contains "$ERR" "pid $3"; then
        ok "$1" "$2"; else bad "$1" "$2: rc=$RC ms=$MS out=[$OUT] err=[$ERR]"; fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
}

# ---- bwrap: fixture mounts over /proc/locks or a data directory, the wrapper itself unchanged -----
BW_WHY=""
bw_probe() { # control needle: a file bound over /proc/locks must read back inside bwrap
    command -v bwrap >/dev/null 2>&1 || { BW_WHY="bwrap is not installed"; return 1; }
    local needle="needle-$RANDOM$RANDOM" got
    printf '%s\n' "$needle" > "$SCRATCH/bw-needle"
    got="$(timeout "$SAFETY" bwrap --die-with-parent --dev-bind / / --ro-bind "$SCRATCH/bw-needle" /proc/locks cat /proc/locks 2>&1)" \
        || { BW_WHY="bwrap cannot bind a file over /proc/locks here: ${got:0:200}"; return 1; }
    [ "$got" = "$needle" ] || { BW_WHY="bwrap control needle failed: /proc/locks read '${got:0:80}'"; return 1; }
}
in_bwrap() { # $1 case id, $2 case function, then extra bwrap mount options. Re-emits the inner verdict.
    local id="$1" fn="$2" o rc v n; shift 2
    if [ -n "$BW_WHY" ]; then skip "$id" "bwrap unavailable: $BW_WHY"; return 0; fi
    o="$(timeout "$((SAFETY * 4))" bwrap --die-with-parent --dev-bind / / "$@" -- bash "$SELF" __inner "$fn" 2>"$SCRATCH/bw.err")"; rc=$?
    n="$(printf '%s\n' "$o" | grep -cE "^W$id (PASS|FAIL|SKIP|PRECONDITION-NOT-BUILT) ")"
    v="$(printf '%s\n' "$o" | grep -E "^W$id (PASS|FAIL|SKIP|PRECONDITION-NOT-BUILT) " | sed -n 1p)"
    if [ "$n" -ne 1 ]; then
        bad "$id" "expected one verdict from inside bwrap, got $n (rc=$rc out=[$o] err=[$(head -c 400 "$SCRATCH/bw.err")])"
    elif [ "${v#W$id PASS }" != "$v" ]; then ok "$id" "${v#W$id PASS }"
    elif [ "${v#W$id SKIP }" != "$v" ]; then skip "$id" "${v#W$id SKIP }"
    elif [ "${v#W$id PRECONDITION-NOT-BUILT }" != "$v" ]; then pnb "$id" "${v#W$id PRECONDITION-NOT-BUILT }"
    else bad "$id" "${v#W$id FAIL }"; fi
}

# ---- case bodies that run INSIDE bwrap (called as: SELF __inner <function>) ------------------------
case_w21() { # /proc/locks is a mode-0000 fixture
    [ ! -r /proc/locks ] || { bad 21 "control needle: the bound lock table is readable"; return; }
    LUMEN_MCP_WRITER_WAIT=30 run_wrap; local dw; dw="$(dry_writer)"
    if served && [ "$(lines)" -eq 1 ] && has 'writer check unknown: the lock table /proc/locks could not be read (PermissionError' \
       && served_at_once 21 && [ "$dw" = unknown ]; then
        ok 21 "unreadable lock table: served at once, one notice naming the error, dry-run writer unknown"
    else bad 21 "rc=$RC ms=$MS lines=$(lines) dry=$dw out=[$OUT] err=[$ERR]"; fi
}
case_w22() { # /proc/locks is the holder's real line; the fixture becomes unreadable once the wrapper waits
    [ "$(cat /proc/locks)" = "$(cat "$SCRATCH/locks-live")" ] || { bad 22 "control needle: /proc/locks is not the fixture"; return; }
    # event-driven: the table is made unreadable once the wrapper has started waiting (its first sleep)
    : > "$SLEEP_LEDGER"
    ( wait_for has_lines "$SLEEP_LEDGER" 1 && chmod 000 -- "$SCRATCH/locks-live" ) &
    local cp=$! w; PIDS+=("$cp")
    export LUMEN_MCP_WRITER_WAIT=30 LUMEN_MCP_WRITER_POLL=1
    run_wrap; wait "$cp" 2>/dev/null; local c1=$? c2=0; w="$(waited_s)"
    local dw
    chmod 644 -- "$SCRATCH/locks-live"   # re-arm: the same loss during a --dry-run
    if [ "$(cat /proc/locks 2>/dev/null)" = "$(cat "$SCRATCH/locks-live")" ]; then
        : > "$SLEEP_LEDGER"
        ( wait_for has_lines "$SLEEP_LEDGER" 1 && chmod 000 -- "$SCRATCH/locks-live" ) &
        cp=$!; PIDS+=("$cp")
        dw="$(dry_writer)"; wait "$cp" 2>/dev/null; c2=$?
    else dw="<control needle: the re-armed table does not read back>"; fi
    if [ "$c1" -ne 0 ] || [ "$c2" -ne 0 ]; then
        pnb 22 "the wrapper never started waiting within SAFETY=${SAFETY}s, so the table was not made unreadable during a wait"
    elif served && [ "$(lines)" -eq 1 ] && has 'then the writer check failed: the lock table /proc/locks could not be read (PermissionError' \
       && has "pid $HP" && [ -n "$w" ] && tchk 22 count "$w" -ge 1 "made unreadable after the first sleep" \
       && tchk 22 count "$w" -lt 15 "WAIT=30 -> served before WAIT/2" && [ "$dw" = unknown ]; then
        ok 22 "lock table lost during the wait: served, one notice naming pid $HP and the measured wait ${w}s (< WAIT/2); dry-run writer unknown"
    else bad 22 "rc=$RC ms=$MS waited=[$w] dry=$dw lines=$(lines) out=[$OUT] err=[$ERR]"; fi
}
case_w26() { # /proc/locks holds undecodable bytes
    LC_ALL=C grep -q $'\377' /proc/locks || { bad 26 "control needle: /proc/locks is not the undecodable fixture"; return; }
    LUMEN_MCP_WRITER_WAIT=30 run_wrap; local dw; dw="$(dry_writer)"
    if served && [ "$(lines)" -eq 1 ] && has 'writer check unknown: the lock scan itself failed (exit 1): scan crashed: UnicodeDecodeError' \
       && ! has 'Traceback' && served_at_once 26 && [ "$dw" = unknown ]; then
        ok 26 "a crashed scan reads as unknown: exactly one stderr line, exit 1 and the error named, served at once"
    else bad 26 "rc=$RC ms=$MS lines=$(lines) dry=$dw out=[$OUT] err=[$ERR]"; fi
}
case_w30() { # overlayfs over $L: stat() device differs from the /proc/locks device, inode equal
    if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
        run_wrap; local dw; dw="$(dry_writer)"
        if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && has 'matched by inode only' && [ "$dw" = alive ]; then
            ok 30 "live overlayfs holder (device differs, inode equal): a writer, warning says 'matched by inode only', dry-run alive"
        else bad 30 "rc=$RC lines=$(lines) dry=$dw err=[$ERR]"; fi
    else bad 30 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w31() { # overlay holder releases inside the wait
    local w dw
    local a1 a2=1
    if start_holder "$PLOCK1" ex "until:$SCRATCH/rel31a" && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_WRITER_WAIT=30 LUMEN_MCP_WRITER_POLL=1
        arm_on_first_sleep touch -- "$SCRATCH/rel31a"   # released once the wrapper is waiting
        run_wrap; wait "$ARM"; a1=$?; w="$(waited_s)"
        if start_holder "$PLOCK1" ex "until:$SCRATCH/rel31b" && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then
            arm_on_first_sleep touch -- "$SCRATCH/rel31b"; dw="$(dry_writer)"; wait "$ARM"; a2=$?
        else dw="<no second holder>"; fi
        if [ "$a1" -ne 0 ] || [ "$a2" -ne 0 ]; then pnb 31 "the wrapper never started waiting within SAFETY=${SAFETY}s"
        elif served && [ "$(lines)" -eq 1 ] && has 'finished and released' && has 'matched by inode only' && ! has 'WARNING' \
           && [ -n "$w" ] && tchk 31 count "$w" -ge 1 "released after the first sleep" && tchk 31 count "$w" -lt 15 "WAIT=30 -> WAIT/2" \
           && [ "$dw" = finished ]; then
            ok 31 "overlay holder released while the wrapper waited (${w}s by its own count): one 'finished' notice with the inode-only label, dry-run finished"
        else bad 31 "rc=$RC waited=[$w] lines=$(lines) dry=$dw err=[$ERR]"; fi
    else bad 31 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w32() { # overlay holder, bypass
    if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1 LUMEN_MCP_WRITER_WAIT=30
        run_wrap; local dw; dw="$(dry_writer)"
        if served && [ "$(lines)" -eq 1 ] && has 'LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1' && has "pid $HP" && has 'matched by inode only' \
           && served_at_once 32 && [ "$dw" = bypass ]; then
            ok 32 "overlay bypass: one notice with the inode-only label, dry-run bypass"
        else bad 32 "rc=$RC ms=$MS lines=$(lines) dry=$dw err=[$ERR]"; fi
    else bad 32 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w33() { # overlay SHARED holders (collection lock, then project lock) are not writers
    local r=""
    for lk in "$CLOCK1" "$PLOCK1"; do
        if start_holder "$lk" sh 600 && lock_seen "$lk" "$HP" READ holder xdev; then
            LUMEN_MCP_WRITER_WAIT=30 run_wrap
            { served && [ -z "$ERR" ] && served_at_once 33; } || r="$r [$(basename -- "$lk"): rc=$RC ms=$MS err=$ERR]"
        else r="$r [control needle: no overlay READ holder of $(basename -- "$lk")]"; fi
        killpid "$HP"
    done
    if [ -z "$r" ]; then ok 33 "overlay shared holders of the collection and project locks are not writers"; else bad 33 "$r"; fi
}
case_w34() { # overlay EXCLUSIVE holder of the collection lock (`lumen clean`)
    if start_holder "$CLOCK1" ex 600 && lock_seen "$CLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
        run_wrap
        if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && has 'matched by inode only'; then
            ok 34 "overlay exclusive collection-lock holder (lumen clean): a writer, labelled inode only"
        else bad 34 "rc=$RC lines=$(lines) err=[$ERR]"; fi
    else bad 34 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w35() { # /proc/locks is a FIFO with no writer
    [ -p /proc/locks ] || { bad 35 "control needle: /proc/locks is not a FIFO"; return; }
    LUMEN_MCP_WRITER_WAIT=30 run_wrap; local dw; dw="$(dry_writer)"
    if served && [ "$(lines)" -eq 1 ] && has 'could not be read (OSError: lock table is not a regular file)' && served_at_once 35 && [ "$dw" = unknown ]; then
        ok 35 "FIFO lock table: never blocks, served in ${MS} ms (< WAIT/2 with WAIT=30, no sleep), one notice, dry-run unknown"
    else bad 35 "rc=$RC ms=$MS lines=$(lines) dry=$dw out=[$OUT] err=[$ERR]"; fi
}
case_w40() { # a tmpfs at $L/ct: device numbers print differently in hex and decimal
    mkdb "$L/ct/index.db" "$PROJ"
    local lk="$L/ct/index.db.project-$(h16 "$PROJ").lock"; : > "$lk"
    python3 -I -c 'import os, sys
s = os.stat(sys.argv[1])
sys.exit(0 if "%02x:%02x" % (os.major(s.st_dev), os.minor(s.st_dev)) != "%02d:%02d" % (os.major(s.st_dev), os.minor(s.st_dev)) else 1)' "$lk" \
        || { skip 40 "precondition not buildable here: the tmpfs device prints the same in hex and decimal ($(stat -c %D "$lk"))"; return; }
    if start_holder "$lk" ex 600 && lock_seen "$lk" "$HP" WRITE holder exact; then
        export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
        run_wrap
        if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && ! has 'inode only'; then
            ok 40 "exact match on device $(stat -c %D "$lk") (hex != decimal): a writer, no inode-only label"
        else bad 40 "rc=$RC lines=$(lines) err=[$ERR]"; fi
    else bad 40 "control needle: tmpfs holder not seen with an exact device:inode key"; fi
}
case_w41() { # overlay: inode-only WRITE holder of the project lock + an unreadable registry (c9, lower layer)
    [ -e "$L/c9/index.db" ] || { bad 41 "control needle: the corrupt registry c9 is not in the overlay"; return; }
    if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
        run_wrap; local dw; dw="$(dry_writer)"
        if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && has 'matched by inode only' \
           && ! has 'could not be read' && [ "$dw" = alive ]; then
            ok 41 "inode-only holder plus an unreadable registry: a writer (alive, labelled), not unknown"
        else bad 41 "rc=$RC lines=$(lines) dry=$dw err=[$ERR]"; fi
    else bad 41 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w42() { # /proc/locks = an exact holder line, then an inode-only holder line
    [ "$(cat /proc/locks)" = "$(cat "$SCRATCH/locks-mixed")" ] || { bad 42 "control needle: /proc/locks is not the fixture"; return; }
    export LUMEN_MCP_WRITER_WAIT=0
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid 4242 still holds" && has 'matched by inode only'; then
        ok 42 "exact holder line then inode-only line: the notice is labelled inode only"
    else bad 42 "rc=$RC lines=$(lines) err=[$ERR]"; fi
}
if [ -n "$INNER" ]; then
    case "$INNER" in case_w[0-9][0-9]) ;; *) echo "unknown inner case: $INNER" >&2; exit 2 ;; esac
    "$INNER"
    exit 0
fi
# ---- calibration: B0 (median of 3 no-writer --dry-run starts) and SAFETY = max(30, 60 * B0) seconds
# SAFETY is never an assertion: it only caps waits for fixture events and guards against a hang. The
# floor was 10 s; a run at load 43 -> 68 on 16 CPUs timed out two --dry-run calls (W50, W52, rc 124) under
# it, after B0 had been measured at the lower load (round 6, superseded/green_batch4_run4.txt). B0 is one
# measurement at the start; the floor covers a load that rises after it. A real hang still stops here.
SAFETY=0; export SAFETY   # 0 = no limit (coreutils timeout treats 0 as "never") while B0 is measured
B0="$(calib)"
SAFETY=$(( (60 * B0 + 999) / 1000 )); [ "$SAFETY" -ge 30 ] || SAFETY=30; export SAFETY B0
echo "    calibration: B0=${B0} ms, SAFETY=${SAFETY} s, load=$(cut -d' ' -f1-3 /proc/loadavg)" >&2
bw_probe
# control needle for the registry hook itself (round 6): a connect with the uri= keyword, as the wrapper
# makes it, must be logged and a pause must be logged. Without this needle a hook that crashed inside the
# wrapper's registry reader was invisible (the round-5 wrapper swallows such a crash as "not indexed").
hook_reset
hk_out="$(printf '%s\n' 'import sqlite3, sys, time, urllib.parse' \
  'sqlite3.connect("file:%s?mode=ro&immutable=1" % urllib.parse.quote(sys.argv[1]), uri=True).close()' \
  'time.sleep(0.05)' | PATH="$SCRATCH/pyshim:$PATH" python3 -I - "$L/c1/index.db" 2>&1)"; hk_rc=$?
if [ "$hk_rc" -ne 0 ] || ! grep -q "^open - .*/c1/index.db" "$PYHOOK_DIR/calls.log" 2>/dev/null \
   || ! grep -qx "pause 0.05" "$PYHOOK_DIR/calls.log" 2>/dev/null; then
    echo "HOOK control needle FAILED (rc=$hk_rc out=[$hk_out] log=[$(tr '\n' ' ' < "$PYHOOK_DIR/calls.log" 2>/dev/null)]): every registry-hook case would be meaningless"
    exit 1
fi
hook_reset
# ---- W01 positive control: no writer ----------------------------------------------------------
quiet_case 01 "no writer: served at once, stderr empty, stdout exact"

# ---- W02 argv-only processes are not writers -----------------------------------------------------
( cd "$SCRATCH/wd" && exec "$BIN" index "$PROJ" ) >/dev/null 2>&1 &
AP=$!; PIDS+=("$AP")
python3 -I -c 'import time; time.sleep(600)' "$BIN" index "$PROJ" >/dev/null 2>&1 &
CP=$!; PIDS+=("$CP")
w02_built() { [ "$(readlink "/proc/$AP/exe" 2>/dev/null)" = "$BIN" ] && pgrep -P "$AP" >/dev/null 2>&1 \
              && contains "$(tr '\0' ' ' < "/proc/$CP/cmdline" 2>/dev/null)" "$BIN index $PROJ"; }
if ! wait_for w02_built; then
    bad 02 "control needle: fixture processes are not what they claim"
else
    quiet_case 02 "lumen-exe 'index <root>' without the lock, and a quoting carrier, are not writers"
fi
killpid "$AP"; killpid "$CP"

# ---- W03 stale lock file ----------------------------------------------------------------------------
: > "$PLOCK1"
quiet_case 03 "an unlocked project lock file is not a writer"

# ---- W04 exclusive holder outlives the wait ---------------------------------------------------------
# The wait loop exits only when its whole-second count (SECONDS - t0) reaches WAIT, so the count in
# the warning is at least WAIT; each sleep is at most POLL and the sleeps add up to at most WAIT (the
# ledger); both are exact, from the wrapper's own count and the sleep recorder. The count's upper bound
# and the millisecond bound are `contrast` bounds (half of a 30-s wrongful wait above WAIT+1): no
# host-speed term enters them. Round 6 first used a `baseline` bound (3x a no-writer start measured
# next to the case); at load 54-68 on 16 CPUs one start varied 5x between adjacent samples and the
# unmutated suite failed W24 twice (superseded/control_before_W24_B_dryrun.log, green_batch5_run1.txt),
# so the `baseline` kind was removed.
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=3 LUMEN_MCP_WRITER_POLL=1
    run_wrap; a4="$(after_s)"; n4="$(sleeps_n)"; s4="$(sleeps_sum)"; x4="$(sleeps_max)"; l4="$(tr '\n' ' ' < "$SLEEP_LEDGER")"; dw="$(dry_writer)"
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
    killpid "$HP"
    if served && [ "$(lines)" -eq 1 ] && has 'WARNING' && has "pid $HP" && ! has 'inode only' && [ "$dw" = alive ] && [ -n "$a4" ] \
       && tchk 04 count "$a4" -ge 3 "loop exits at count >= WAIT" \
       && tchk 04 count "$a4" -lt $(( 3 + 15 )) "contrast: WAIT + 30/2 s" \
       && tchk 04 ledger "$n4" -ge 1 "it slept" && tchk 04 ledger "$x4" -le 1 "each sleep <= POLL" \
       && tchk 04 ledger "$s4" -le 3 "sleeps add up to <= WAIT" \
       && tchk 04 contrast "$MS" -lt $(( 4000 + 15000 )) "(WAIT+1)s + 30/2 s"; then
        ok 04 "waited by its own count ${a4}s (WAIT=3), sleeps [$l4], ${MS} ms, one warning naming pid $HP, exact match, dry-run alive"
    else bad 04 "rc=$RC ms=$MS after=[$a4] sleeps=[$l4] dry=$dw lines=$(lines) out=[$OUT] err=[$ERR]"; fi
else bad 04 "control needle: holder pid ${HP:-?} not seen as WRITE in /proc/locks"; killpid "$HP"; fi

# ---- W05 exclusive holder releases inside the wait --------------------------------------------------
if start_holder "$PLOCK1" ex "until:$SCRATCH/rel05" && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=30 LUMEN_MCP_WRITER_POLL=1
    arm_on_first_sleep touch -- "$SCRATCH/rel05"   # released once the wrapper is waiting (an event)
    run_wrap; wait "$ARM"; a5=$?; w5="$(waited_s)"
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
    if [ "$a5" -ne 0 ]; then pnb 05 "the wrapper never started waiting within SAFETY=${SAFETY}s"
    elif served && [ "$(lines)" -eq 1 ] && has 'finished' && ! has 'WARNING' && [ -n "$w5" ] \
       && tchk 05 count "$w5" -ge 1 "released after the first sleep" && tchk 05 count "$w5" -lt 15 "WAIT=30 -> WAIT/2"; then
        ok 05 "the holder released while the wrapper waited (${w5}s by its own count): served, one 'finished' notice"
    else bad 05 "rc=$RC waited=[$w5] lines=$(lines) out=[$OUT] err=[$ERR]"; fi
else bad 05 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W06 bypass ---------------------------------------------------------------------------------------
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1 LUMEN_MCP_WRITER_WAIT=30
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && has 'LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1' && served_at_once 06; then
        ok 06 "bypass with WAIT=30: served in ${MS} ms with no sleep at all, one notice"
    else bad 06 "rc=$RC ms=$MS sleeps=[$(tr '\n' ' ' < "$SLEEP_LEDGER")] lines=$(lines) err=[$ERR]"; fi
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
if start_holder "$PLOCK1" sh 600 && lock_seen "$PLOCK1" "$HP" READ holder; then
    quiet_case 08 "a shared holder of the project lock is not a writer"
else bad 08 "control needle: shared holder not seen"; fi
killpid "$HP"

# ---- W09 another project's lock in the same collection ---------------------------------------------------
if start_holder "$OLOCK1" ex 600 && lock_seen "$OLOCK1" "$HP" WRITE holder; then
    quiet_case 09 "an exclusive holder of another project's lock is not a writer"
else bad 09 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W10 collection lock of a collection that registers PROJ -------------------------------------------
if start_holder "$CLOCK1" ex 600 && lock_seen "$CLOCK1" "$HP" WRITE holder; then
    writer_case 10 "exclusive collection lock (lumen clean) of this project's collection is a writer" "$HP"
else bad 10 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W11 collection lock of an unrelated collection ------------------------------------------------------
if start_holder "$CLOCK3" ex 600 && lock_seen "$CLOCK3" "$HP" WRITE holder; then
    quiet_case 11 "exclusive collection lock of an unrelated collection is not a writer"
else bad 11 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W12 this project's lock in a second collection ------------------------------------------------------
if start_holder "$PLOCK2" ex 600 && lock_seen "$PLOCK2" "$HP" WRITE holder; then
    writer_case 12 "exclusive project lock in a second collection is a writer" "$HP"
else bad 12 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W13 shared holder + blocked exclusive waiter --------------------------------------------------------
if start_holder "$PLOCK1" sh 600 && lock_seen "$PLOCK1" "$HP" READ holder; then
    start_waiter "$PLOCK1"
    if lock_seen "$PLOCK1" "$WP" WRITE waiter; then
        quiet_case 13 "a blocked exclusive waiter is not a writer"
    else bad 13 "control needle: waiter line not seen in /proc/locks"; fi
    killpid "$WP"
else bad 13 "control needle: shared holder not seen"; fi
killpid "$HP"

# ---- W14 stdout purity with a writer present ----------------------------------------------------------------
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if [ "$RC" -eq 0 ] && [ "$OUT" = "$EXPECT_OUT" ] && [ -n "$ERR" ]; then ok 14 "stdout is exactly the server output while the notice goes to stderr"
    else bad 14 "rc=$RC out=[$OUT] err=[$ERR]"; fi
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else bad 14 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W15 dry-run JSON reports the effective wait/poll ---------------------------------------------------------
j1="$(dry_json)"; j2="$(LUMEN_MCP_WRITER_WAIT=7 LUMEN_MCP_WRITER_POLL=3 dry_json)"
if contains "$j1" '"writer_wait_s": 2' && contains "$j1" '"writer_poll_s": 1' \
   && contains "$j2" '"writer_wait_s": 7' && contains "$j2" '"writer_poll_s": 3'; then
    ok 15 "dry-run reports default wait 2 s / poll 1 s and honours overrides"
else bad 15 "default=[$j1] override=[$j2]"; fi

# ---- W16 last sleep clamped to the time left ---------------------------------------------------------------------
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=2 LUMEN_MCP_WRITER_POLL=5
    run_wrap; a16="$(after_s)"
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
    if served && has 'WARNING' && [ -n "$a16" ] && tchk 16 count "$a16" -ge 2 "loop exits at count >= WAIT" \
       && tchk 16 ledger "$(sleeps_max)" -le 2 "no sleep longer than the time left (WAIT=2 < POLL=5)" \
       && tchk 16 ledger "$(sleeps_sum)" -le 2 "sleeps add up to <= WAIT"; then
        ok 16 "WAIT=2 POLL=5: sleeps [$(tr '\n' ' ' < "$SLEEP_LEDGER")] (clamped to the time left), warning after ${a16}s by its own count"
    else bad 16 "rc=$RC after=[$a16] sleeps=[$(tr '\n' ' ' < "$SLEEP_LEDGER")] err=[$ERR]"; fi
else bad 16 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W17 SIGTERM during the wait leaves no orphan sleep -------------------------------------------------------------
# A signal during the wait: the wrapper must signal its own sleep before it exits. The sleep shim logs
# the TERM it receives ($SLEEP_LEDGER.term), so the check is that EVENT, not how long a process lived.
sig_case() { # $1 case id, $2 signal, $3 expected exit status, then the command prefix
    local id="$1" sig="$2" want="$3" kids xrc alive k; shift 3
    : > "$SLEEP_LEDGER"; rm -f -- "$SLEEP_LEDGER.term"
    LUMEN_MCP_WRITER_WAIT=3600 LUMEN_MCP_WRITER_POLL=60 PATH="$(WPATH)" "$@" bash "$WRAP" --project "$PROJ" </dev/null >/dev/null 2>&1 &
    XP=$!; PIDS+=("$XP")
    if ! wait_for has_lines "$SLEEP_LEDGER" 1; then pnb "$id" "the wrapper never started waiting within SAFETY=${SAFETY}s"; killpid "$XP"; return; fi
    kids="$(pgrep -P "$XP" 2>/dev/null | tr '\n' ' ')"
    if [ -z "$kids" ]; then bad "$id" "control needle: the waiting wrapper has no child to orphan"; killpid "$XP"; return; fi
    kill "-$sig" "$XP" 2>/dev/null; wait "$XP" 2>/dev/null; xrc=$?
    if ! wait_for test -s "$SLEEP_LEDGER.term"; then
        alive=""; for k in $kids; do kill -0 "$k" 2>/dev/null && alive="$alive $k"; done
        bad "$id" "after SIG$sig: exit $xrc, the wrapper never signalled its sleep (orphans:${alive:- none})"
        for k in $alive; do killpid "$k"; done
    elif ! wait_for kids_gone $kids; then bad "$id" "after SIG$sig: the sleep was signalled but a child is still alive"
    elif [ "$xrc" -ne "$want" ]; then bad "$id" "after SIG$sig: exit $xrc (expected $want)"
    else ok "$id" "SIG$sig: exit $want, the wrapper signalled its sleep ($(head -1 "$SLEEP_LEDGER.term")), no child survives (children were: $kids)"; fi
    killpid "$XP"
}
kids_gone() { local k; for k in "$@"; do [ -d "/proc/$k" ] && [ "$(cut -d' ' -f3 "/proc/$k/stat" 2>/dev/null)" != Z ] && return 1; done; return 0; }
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    sig_case 17 TERM 143 env
else bad 17 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W18 default wait fits inside a 5 s client timeout ----------------------------------------------------------------
# The default wait (2 s) is what keeps a 5 s client (OpenCode) served. Proven by count, not by a clock:
# the default is WAIT=2 (the warning names it), the wrapper's own count is >= 2, and the sleeps add up
# to <= 2 s, so nothing after the wait (a stray sleep) can spend the client's remaining budget.
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    run_wrap; a18="$(after_s)"
    if served && has 'WARNING' && has '(LUMEN_MCP_WRITER_WAIT=2)' && [ -n "$a18" ] && tchk 18 count "$a18" -ge 2 "count >= default WAIT" \
       && tchk 18 ledger "$(sleeps_sum)" -le 2 "sleeps add up to <= the default WAIT" \
       && tchk 18 ledger "$(sleeps_max)" -le 1 "each sleep <= the default POLL"; then
        ok 18 "default wait: WAIT=2, sleeps [$(tr '\n' ' ' < "$SLEEP_LEDGER")], served after ${a18}s by its own count"
    else bad 18 "rc=$RC after=[$a18] sleeps=[$(tr '\n' ' ' < "$SLEEP_LEDGER")] out=[$OUT] err=[$ERR]"; fi
else bad 18 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W19 no exit 5 anywhere -------------------------------------------------------------------------------------------
if grep -Eq '(^|[^0-9])die 5([^0-9]|$)' "$WRAP"; then bad 19 "the wrapper still has a 'die 5' path"; else ok 19 "no exit-5 refusal path in the wrapper"; fi

# ---- W20 lock named after a registered symlink spelling of the root ------------------------------------------------
if [ "$(h16 "$PLINK")" != "$(h16 "$PROJ")" ] && start_holder "$SLOCK1" ex 600 && lock_seen "$SLOCK1" "$HP" WRITE holder; then
    writer_case 20 "a lock named after a registered symlink spelling of the root is a writer" "$HP"
else bad 20 "control needle: symlink-spelling holder not seen (or hashes equal)"; fi
killpid "$HP"


# ---- W21 lock table unreadable at the first scan (bwrap: a mode-0000 file over /proc/locks) ---------
: >> "$PLOCK1"   # a lock file must exist, otherwise the table is never read
printf 'x\n' > "$SCRATCH/locks-0000"; chmod 000 "$SCRATCH/locks-0000"
in_bwrap 21 case_w21 --ro-bind "$SCRATCH/locks-0000" /proc/locks
chmod 600 "$SCRATCH/locks-0000"

# ---- W22 lock table becomes unreadable during the wait (bwrap: the holder's real line, then chmod 000)
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    grep -E "^[0-9]+: FLOCK +ADVISORY +WRITE +$HP " /proc/locks > "$SCRATCH/locks-live"
    if [ -s "$SCRATCH/locks-live" ]; then
        export HP; in_bwrap 22 case_w22 --ro-bind "$SCRATCH/locks-live" /proc/locks
    else bad 22 "control needle: the holder's /proc/locks line could not be copied"; fi
    chmod 600 "$SCRATCH/locks-live" 2>/dev/null
else bad 22 "control needle: holder not seen"; fi
killpid "$HP"
# ---- W23 SIGINT during the wait: exit 130, no orphan sleep -----------------------------------------------------
# A non-interactive shell starts background jobs with SIGINT ignored, and bash cannot trap a signal that
# was ignored on entry, so the wrapper is started with SIGINT reset to its default (env --default-signal).
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    sig_case 23 INT 130 env --default-signal=INT
else bad 23 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W24 WAIT=0: no wait at all ---------------------------------------------------------------------------------------
# WAIT=0: no sleep at all (ledger), and the wrapper's own count reads 0 (1 only if its second ticked
# between the two reads of SECONDS, which no sleep can cause). Clock: a `contrast` bound with POLL=30, so
# a wrongful pass through the wait loop costs a 30-s sleep and the bound is POLL/2 (see W04 on why the
# `baseline` kind was removed).
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=0 LUMEN_MCP_WRITER_POLL=30
    run_wrap; a24="$(after_s)"; n24="$(sleeps_n)"
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
    killpid "$HP"
    if served && [ "$(lines)" -eq 1 ] && has 'WARNING' && has '(LUMEN_MCP_WRITER_WAIT=0)' && [ -n "$a24" ] \
       && tchk 24 ledger "$n24" -eq 0 "WAIT=0: no sleep" && tchk 24 count "$a24" -le 1 "count 0 (1 on a tick)" \
       && tchk 24 contrast "$MS" -lt 15000 "POLL=30 -> POLL/2"; then
        ok 24 "WAIT=0 with a writer: no sleep, warning says 'after ${a24}s', served in ${MS} ms (< POLL/2 with POLL=30)"
    else bad 24 "rc=$RC ms=$MS after=[$a24] sleeps=$n24 lines=$(lines) err=[$ERR]"; fi
else bad 24 "control needle: holder not seen"; killpid "$HP"; fi

# ---- W25 the holder changes during the wait: the warning names the CURRENT holder ------------------------------------
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    start_waiter "$PLOCK1"
    if lock_seen "$PLOCK1" "$WP" WRITE waiter; then
        FIRST="$HP"
        export LUMEN_MCP_WRITER_WAIT=3 LUMEN_MCP_WRITER_POLL=1
        arm_on_first_sleep kill "$FIRST"   # the first holder dies once the wrapper is waiting (an event)
        run_wrap; wait "$ARM"; a25=$?
        unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
        if [ "$a25" -ne 0 ]; then
            pnb 25 "the wrapper never started waiting within SAFETY=${SAFETY}s"
        elif ! lock_seen "$PLOCK1" "$WP" WRITE holder; then
            bad 25 "control needle: the waiter $WP did not take over the lock"
        elif served && [ "$(lines)" -eq 1 ] && contains "$ERR" "WARNING: pid $WP still holds" && ! contains "$ERR" "pid $FIRST "; then
            ok 25 "holder changed $FIRST -> $WP during the wait; the warning names $WP"
        else bad 25 "first=$FIRST current=$WP rc=$RC lines=$(lines) err=[$ERR]"; fi
    else bad 25 "control needle: waiter line not seen in /proc/locks"; fi
    killpid "$WP"
else bad 25 "control needle: holder not seen"; fi
killpid "$HP"


# ---- W26 a crashed scan is "unknown", never "none" (bwrap: undecodable bytes over /proc/locks) --------
: >> "$PLOCK1"   # a lock file must exist, otherwise the table is never read
printf '1: FLOCK  ADVISORY  WRITE 1 \377\376 0 EOF\n' > "$SCRATCH/bad-locks"   # not valid text: decoding raises, not OSError
in_bwrap 26 case_w26 --ro-bind "$SCRATCH/bad-locks" /proc/locks
# ---- W27 collection lock of a collection that registers ONLY the symlink spelling ---------------------------------------
if start_holder "$CLOCK4" ex 600 && lock_seen "$CLOCK4" "$HP" WRITE holder; then
    writer_case 27 "collection lock of a collection registering only the symlink spelling is a writer" "$HP"
else bad 27 "control needle: holder not seen"; fi
killpid "$HP"

# ---- W28 a bypass value other than exactly 1 does not bypass --------------------------------------------------------------
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_ALLOW_CONCURRENT_INDEX=true LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    run_wrap
    if served && [ "$(lines)" -eq 1 ] && contains "$ERR" 'WARNING' && ! contains "$ERR" 'LUMEN_MCP_ALLOW_CONCURRENT_INDEX'; then
        ok 28 "LUMEN_MCP_ALLOW_CONCURRENT_INDEX=true waited (no bypass)"
    else bad 28 "rc=$RC ms=$MS lines=$(lines) err=[$ERR]"; fi
    unset LUMEN_MCP_ALLOW_CONCURRENT_INDEX LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else bad 28 "control needle: holder not seen"; fi
killpid "$HP"


# ---- W29 no environment variable changes which lock table is read ------------------------------------
w29=""
: > "$SCRATCH/empty-locks"
# the wrapper's own variables (assigned by the wrapper before use; none is an input). Kept in step with
# the census allowlist below; the census FAILs on any name outside INPUTS + SHELL + these.
W29_LOCALS="DATA DRY HERE LOCK_TABLE POLL_S PROJECT REGISTRY_PY ROOTS ROOTS_BAD ROOTS_OUT ROOTS_RC SCAN_RC SLEEP_PID W0 WAIT_S WRITERS WRITER_STATE _ge_v a c cands d kind left rc sp sroot step tried waited why wpid"
export W29_LOCALS
if start_holder "$PLOCK1" ex 600 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    # the former switches, look-alikes, and EVERY name the wrapper's code expands that is not a documented
    # input or a shell/caller variable (so a seam re-added under any of the wrapper's own names, e.g.
    # "${c:-$LOCK_TABLE}", reads this empty table and loses the holder)
    W29_ENV="LUMEN_MCP_PROC_LOCKS LUMEN_MCP_TEST_LOCK_TABLE LUMEN_MCP_LOCK_TABLE LOCK_TABLE PROC_LOCKS LUMEN_PROC_LOCKS LUMEN_LOCKS LUMEN_LOCKS_PATH $W29_LOCALS"
    # in a subshell, so the suite's own variables of the same names are not touched
    w29="$w29$( for v in $W29_ENV; do export "$v=$SCRATCH/empty-locks"; done
        run_wrap; dw="$(dry_writer)"
        { served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && [ "$dw" = alive ]; } \
            || printf ' runtime:rc=%s dry=%s err=[%s]' "$RC" "$dw" "$ERR" )"
    unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else w29="$w29 control-needle:holder-not-seen"; fi
killpid "$HP"
# static census of the wrapper (comment lines excluded), class-wide: every expanded name is allowlisted
census="$(python3 -I - "$WRAP" "$W29_LOCALS" <<'PY'
import re, sys
INPUTS = {"LUMEN_MCP_PROJECT", "LUMEN_MCP_WRITER_WAIT", "LUMEN_MCP_WRITER_POLL", "LUMEN_MCP_ALLOW_CONCURRENT_INDEX",
          "LUMEN_BIN", "XDG_DATA_HOME", "CLAUDE_PROJECT_DIR"}
SHELL = {"HOME", "PWD", "SECONDS", "BASH_SOURCE"}
ALLOWED = INPUTS | SHELL | set(sys.argv[2].split())
FORBIDDEN = ("environ", "getenv", "printenv", "${!")
def census(text):
    code = "\n".join(l for l in text.splitlines() if not l.lstrip().startswith("#"))
    names = set(re.findall(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)", code))
    bad_words = [w for w in FORBIDDEN if w in code]
    assigns = re.findall(r"^[ \t]*(?:readonly[ \t]+|local[ \t]+|export[ \t]+|declare[^\n=]*[ \t]+)?LOCK_TABLE=([^\n]*)$", code, re.M)
    return names, bad_words, assigns
src = open(sys.argv[1]).read()
names, bad_words, assigns = census(src)
# control needles: a known-present name is seen; planted RV4-01/RV4-02 shapes are caught
pos = "WAIT_S" in names and "LUMEN_MCP_WRITER_WAIT" in names
n1, b1, a1 = census(src + '\nX="${LUMEN_LOCKS_PATH:-$LOCK_TABLE}"\nLOCK_TABLE="$X"\n')
n2, b2, _ = census(src + '\nproc_locks = os.environ.get("LUMEN_LOCKS", sys.argv[3])\n')
neg = ("LUMEN_LOCKS_PATH" in n1 - ALLOWED) and len(a1) == len(assigns) + 1 and "environ" in b2
extra = sorted(names - ALLOWED)
if not (pos and neg):
    print("BLIND positive=%s negative=%s" % (pos, neg))
elif extra or bad_words or assigns != ["/proc/locks"]:
    print("BAD unlisted-names=%s forbidden=%s LOCK_TABLE-assignments=%s" % (extra, bad_words, assigns))
else:
    print("OK %d names, all allowlisted" % len(names))
PY
)"
case "$census" in OK*) ;; *) w29="$w29 census:$census" ;; esac
if [ -z "$w29" ]; then ok 29 "former switches and look-alikes ignored (holder still found, dry-run alive); census $census"; else bad 29 "$w29"; fi

# ---- W30-W34 live overlayfs over the Lumen data dir (bwrap): device differs, inode equal -------------
touch -- "$PLOCK1" "$CLOCK1"   # lock files exist in the lower layer, as Lumen leaves them
in_bwrap 30 case_w30 --overlay-src "$L" --tmp-overlay "$L"
in_bwrap 31 case_w31 --overlay-src "$L" --tmp-overlay "$L"
in_bwrap 32 case_w32 --overlay-src "$L" --tmp-overlay "$L"
in_bwrap 33 case_w33 --overlay-src "$L" --tmp-overlay "$L"
in_bwrap 34 case_w34 --overlay-src "$L" --tmp-overlay "$L"

# ---- W35 a FIFO over /proc/locks never blocks the wrapper (bwrap) -----------------------------------
touch -- "$PLOCK1"
mkfifo "$SCRATCH/fifo-locks"
in_bwrap 35 case_w35 --bind "$SCRATCH/fifo-locks" /proc/locks

# ---- W36 no python3 call of the wrapper imports modules from the client's launch directory ------------
# One plant per module the three calls import that a fresh interpreter has not already loaded: the
# registry reader (sqlite3, urllib), the root enumeration (glob), the lock scan (hashlib, glob, sqlite3)
# and the --dry-run line (json).
w36=""; mkdir -p "$SCRATCH/plant"; MARK="$SCRATCH/plant.marker"
for mod in hashlib glob sqlite3 json urllib; do
    python3 -I -c 'import sys; open(sys.argv[1], "w").write("open(%r, \"a\").write(%r)\n" % (sys.argv[2], sys.argv[3] + "\n"))' \
        "$SCRATCH/plant/$mod.py" "$MARK" "$mod"
    ( cd "$SCRATCH/plant" && python3 - <<<"import $mod" ) >/dev/null 2>&1
    grep -qx "$mod" "$MARK" 2>/dev/null || w36="$w36 control-needle:plain-python3-does-not-import-planted-$mod"
    rm -f -- "${MARK:?}"
done
if [ -z "$w36" ]; then
    touch -- "$PLOCK1"
    run_wrap 60 "$SCRATCH/plant"
    { served && [ -z "$ERR" ] && [ ! -e "$MARK" ]; } || w36="$w36 start:rc=$RC marker=[$(tr '\n' ' ' < "$MARK" 2>/dev/null)] err=[$ERR]"
    rm -f -- "${MARK:?}"
    j36="$(cd "$SCRATCH/plant" && dry 2>"$SCRATCH/err36" | sed -n 1p)"
    python3 -I -c 'import json, sys; d = json.loads(sys.argv[1]); sys.exit(0 if d["writer"] == "none" else 1)' "$j36" 2>/dev/null \
        && [ ! -e "$MARK" ] || w36="$w36 dry-run:line=[$j36] marker=[$(tr '\n' ' ' < "$MARK" 2>/dev/null)] err=[$(head -c 300 "$SCRATCH/err36")]"
fi
if [ -z "$w36" ]; then ok 36 "hashlib.py, glob.py, sqlite3.py, json.py and urllib.py planted in the launch directory are imported by no python3 call (start and --dry-run)"
else bad 36 "$w36"; fi
rm -rf -- "${SCRATCH:?}/plant"; rm -f -- "${MARK:?}"

# ---- W37 an existing but unreadable registry index.db ------------------------------------------------
w37=""
mkdir -p "$L/c9"; printf 'this is not a sqlite database, it only looks like a registry\n' > "$L/c9/index.db"
touch -- "$PLOCK1"
if python3 -I -c 'import sqlite3, sys, urllib.parse
c = sqlite3.connect("file:%s?mode=ro&immutable=1" % urllib.parse.quote(sys.argv[1]), uri=True); c.execute("select path from projects")' "$L/c9/index.db" 2>/dev/null; then
    w37="$w37 control-needle:the-corrupt-registry-reads"
else
    # no writer: served at once (WAIT=30, no sleep); the retrying reader read c9 four times per read and
    # paused exactly 0.05, 0.1 and 0.2 s between them, every time (the registry open/pause log)
    hook_reset; PYHOOK_ON=1 LUMEN_MCP_WRITER_WAIT=30 run_wrap
    o37="$(grep -c "open - .*/c9/index.db" "$PYHOOK_DIR/calls.log" 2>/dev/null)"; p37="$(pauses)"
    want37=""; [ "${o37:-0}" -gt 0 ] && [ $((o37 % 4)) -eq 0 ] && for _ in $(seq 1 $((o37 / 4))); do want37="${want37:+$want37 }0.05 0.1 0.2"; done
    dw="$(dry_writer)"
    { served && [ "$(lines)" -eq 1 ] && has "writer check unknown: no writer found, but a Lumen registry could not be read: $L/c9/index.db" \
      && served_at_once 37 && [ -n "$want37" ] && tchk 37 ledger "$p37" = "$want37" "pauses 0.05 0.1 0.2 per read of c9" \
      && [ "$dw" = unknown ]; } || w37="$w37 no-writer:rc=$RC ms=$MS c9-opens=$o37 pauses=[$p37] dry=$dw err=[$ERR]"
    for lk in "$PLOCK1" "$L/c9/index.db.lock"; do
        if start_holder "$lk" ex 600 && lock_seen "$lk" "$HP" WRITE holder; then
            export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
            run_wrap
            { served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds"; } || w37="$w37 holder($(basename -- "$lk")):rc=$RC err=[$ERR]"
            unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
        else w37="$w37 control-needle:holder-of-$(basename -- "$lk")-not-seen"; fi
        killpid "$HP"
    done
fi
# no lock file anywhere under the data dir: the scan has no table key at all (the no-keys path)
find "${L:?}" -name '*.lock' -type f -delete
if [ -n "$(find "$L" -name '*.lock' 2>/dev/null)" ]; then w37="$w37 control-needle:lock-files-remain"
else
    run_wrap; dw="$(dry_writer)"
    { served && [ "$(lines)" -eq 1 ] && has "writer check unknown: no writer found, but a Lumen registry could not be read: $L/c9/index.db" \
      && [ "$dw" = unknown ]; } || w37="$w37 no-lock-file:rc=$RC dry=$dw err=[$ERR]"
fi
rm -rf -- "${L:?}/c9"
# a dangling-symlink index.db is a registry that cannot be read, not "no registry"
mkdir -p "$L/c8"; ln -s "$SCRATCH/no-such-registry.db" "$L/c8/index.db"
if [ -e "$L/c8/index.db" ] || [ ! -L "$L/c8/index.db" ]; then w37="$w37 control-needle:c8-is-not-a-dangling-symlink"
else
    run_wrap; dw="$(dry_writer)"
    { served && [ "$(lines)" -eq 1 ] && has "writer check unknown: no writer found, but a Lumen registry could not be read: $L/c8/index.db" \
      && [ "$dw" = unknown ]; } || w37="$w37 dangling-symlink:rc=$RC dry=$dw err=[$ERR]"
fi
rm -rf -- "${L:?}/c8"
if [ -z "$w37" ]; then ok 37 "unreadable registry: unknown with one notice naming it when no writer (also with no lock file anywhere, and for a dangling-symlink index.db); writers still found; its collection lock counts"
else bad 37 "$w37"; fi

# ---- W38 --dry-run JSON escapes the paths -------------------------------------------------------------
j38="$(PATH="$(WPATH)" timeout "$SAFETY" bash "$WRAP" --project "$PROJQ" --dry-run 2>/dev/null | sed -n 1p)"
if r38="$(python3 -I -c 'import json, sys
d = json.loads(sys.argv[1])
want = {"ok", "project", "lumen", "data_home", "writer", "writer_wait_s", "writer_poll_s"}
assert set(d) == want, sorted(d)
assert d["project"] == sys.argv[2], d["project"]
assert d["ok"] is True and d["writer"] == "none" and d["writer_wait_s"] == 2 and d["writer_poll_s"] == 1, d
print("ok")' "$j38" "$PROJQ" 2>&1)"; then
    ok 38 "dry-run JSON is valid for a project path holding a double quote and a backslash"
else bad 38 "line=[$j38] check=[$(printf '%s' "$r38" | tail -1)]"; fi

# ---- W39 an exact match under a path containing " inode " is not labelled inode-only -----------------
case "$ILOCK6" in *" inode "*) ;; *) bad 39 "control needle: the lock path holds no ' inode ' text" ;; esac
if [ "${ILOCK6#*" inode "}" != "$ILOCK6" ]; then
    if start_holder "$ILOCK6" ex 600 && lock_seen "$ILOCK6" "$HP" WRITE holder; then
        export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
        run_wrap
        if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && ! has 'matched by inode only'; then
            ok 39 "exact match under a path containing ' inode ': no inode-only label"
        else bad 39 "rc=$RC lines=$(lines) err=[$ERR]"; fi
        unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
    else bad 39 "control needle: holder not seen"; fi
    killpid "$HP"
fi

# ---- W40 exact match on a device whose numbers differ in hex and decimal (bwrap tmpfs) -----------------
in_bwrap 40 case_w40 --tmpfs "$L/ct"

# ---- W41 inode-only writer together with an unreadable registry (bwrap overlay) ----------------------
touch -- "$PLOCK1" "$CLOCK1"
mkdir -p "$L/c9"; printf 'not a sqlite database\n' > "$L/c9/index.db"
in_bwrap 41 case_w41 --overlay-src "$L" --tmp-overlay "$L"
rm -rf -- "${L:?}/c9"

# ---- W42 the inode-only label looks at every holder line (bwrap: two fixture lines) ------------------
touch -- "$PLOCK1" "$CLOCK1"
python3 -I - "$PLOCK1" "$CLOCK1" "$SCRATCH/locks-mixed" <<'PY'
import os, sys
p, c, out = sys.argv[1:4]
sp, sc = os.stat(p), os.stat(c)
dev = "%02x:%02x" % (os.major(sp.st_dev), os.minor(sp.st_dev))
fake = "00:99" if dev != "00:99" else "00:98"   # a device that is not the real one: inode-only match
open(out, "w").write("1: FLOCK  ADVISORY  WRITE 4242 %s:%d 0 EOF\n2: FLOCK  ADVISORY  WRITE 4343 %s:%d 0 EOF\n"
                     % (dev, sp.st_ino, fake, sc.st_ino))
PY
in_bwrap 42 case_w42 --ro-bind "$SCRATCH/locks-mixed" /proc/locks

# ---- W43 --help prints the whole header --------------------------------------------------------------
hl="$(grep -n '^set -uo pipefail' "$WRAP" | sed -n 1p | cut -d: -f1)"
if [ -z "$hl" ] || [ "$hl" -lt 3 ]; then bad 43 "control needle: no 'set -uo pipefail' line in the wrapper"
else
    want="$(sed -n "2,$((hl - 1))p" "$WRAP")"; got="$(bash "$WRAP" --help 2>&1)"; hrc=$?
    if [ "$hrc" -eq 0 ] && [ "$got" = "$want" ]; then ok 43 "--help prints header lines 2..$((hl - 1)) exactly"
    else bad 43 "rc=$hrc want $((hl - 2)) lines, got $(printf '%s\n' "$got" | wc -l); last=[$(printf '%s\n' "$got" | tail -1)]"; fi
fi

# ---- W44-W48 a registry read that fails is retried (the torn-read class, S3) -------------------------
# Fixture: an inotify watcher (unprivileged) puts a prepared file over <collection>/index.db the moment
# index.db is OPENED: an already-open descriptor keeps the old file, the next open sees the new one.
# The python3 hook (see "hit recorders") numbers every open of the watched collection's index.db and
# holds open N+1 until the watcher has acknowledged open N (its rename confirmed by its own
# IN_MOVED_TO event). So the n-th read sees exactly the planned content: an ORDER, not a race. The
# watcher logs every open; an open it saw while a rename was still unconfirmed is "raced", and an open
# the hook gave up waiting for is "sync-timeout" in the hook log: the attempt is rebuilt, and after 3
# such attempts the case reports PRECONDITION-NOT-BUILT. Each case checks the watcher log (control
# needle) and the pauses of the retrying reader (the causal check) before it trusts the verdict.
WATCHER='import ctypes, os, select, shutil, struct, sys
d, ready, log, ack = sys.argv[1:5]
plan = dict((int(n), st) for n, st in (x.split(":", 1) for x in sys.argv[5:]))   # open number -> stage file
libc = ctypes.CDLL(None, use_errno=True)
fd = libc.inotify_init1(0)
if fd < 0 or libc.inotify_add_watch(fd, d.encode(), 0x20 | 0x80) < 0:   # IN_OPEN | IN_MOVED_TO
    sys.exit("inotify unavailable: errno %d" % ctypes.get_errno())
def put_ack(n):
    with open(ack + ".tmp", "w") as f:
        f.write(str(n))
    os.replace(ack + ".tmp", ack)
open(ready, "w").close()
out = open(log, "w"); n = 0; pending = 0
while True:   # runs until the case kills it
    if not select.select([fd], [], [], 0.5)[0]:
        continue
    buf = os.read(fd, 65536); off = 0
    while off < len(buf):
        _, mask, _, ln = struct.unpack_from("iIII", buf, off)
        name = buf[off + 16:off + 16 + ln].rstrip(b"\0").decode(); off += 16 + ln
        if name != "index.db":
            continue
        if mask & 0x80:
            if pending:
                out.write("open%d moved\n" % pending); out.flush(); put_ack(pending); pending = 0
            continue
        if not mask & 0x20:
            continue
        n += 1
        if pending:
            out.write("open%d raced\n" % n); out.flush(); continue
        st = plan.get(n)
        if st:
            shutil.copyfile(os.path.join(d, st), os.path.join(d, ".swap.tmp"))
            os.rename(os.path.join(d, ".swap.tmp"), os.path.join(d, "index.db")); pending = n
            out.write("open%d renamed %s\n" % (n, st)); out.flush()
        else:
            out.write("open%d kept\n" % n); out.flush(); put_ack(n)'
start_watcher() { # $1 collection dir, then N:stage items -> sets SWP; arms the hook's ordering for $1
    local d="$1" ready="$SCRATCH/swready.$RANDOM$RANDOM"; shift
    hook_reset; : > "$SCRATCH/swap.log"
    python3 -I -c "$WATCHER" "$d" "$ready" "$SCRATCH/swap.log" "$PYHOOK_DIR/ack" "$@" >"$SCRATCH/swap.err" 2>&1 &
    SWP=$!; PIDS+=("$SWP")
    wait_for test -e "$ready" || return 1
    printf '%s\n%s\n' "$SAFETY" "$d" > "$PYHOOK_DIR/sync"
}
mkreg() { # $1 db path, $2 root: a valid registry
    python3 -I - "$1" "$2" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("create table projects(path text)")
c.execute("insert into projects values(?)", (sys.argv[2],)); c.commit(); c.close()
PY
}
unreadable_db() { python3 -I -c 'import sqlite3, sys, urllib.parse
try:
    c = sqlite3.connect("file:%s?mode=ro&immutable=1" % urllib.parse.quote(sys.argv[1]), uri=True); c.execute("select path from projects"); sys.exit(1)
except sqlite3.DatabaseError:
    sys.exit(0)' "$1"; }
wlog() { tr '\n' ' ' < "$SCRATCH/swap.log" 2>/dev/null; }
torn_case() { # $1 id, $2 collection name, $3 start content (torn|valid), $4 project, $5 expected watcher log,
              # $6 expected pauses, $7 check function (run after the wrapper), then N:stage plan items.
              # The registered root is $REG_ROOT. Up to 3 attempts when the order was not built; then PNB.
    local id="$1" cn="${2:?collection name}" start="$3" prj="$4" wantlog="$5" wantp="$6" chk="$7" att=0 v="" got gp
    shift 7
    local cd="$L/$cn"
    while [ "$att" -lt 3 ] && [ -z "$v" ]; do
        att=$((att + 1))
        rm -rf -- "${cd:?}"; mkdir -p "$cd"
        mkreg "$cd/valid.stage" "$REG_ROOT"; printf 'torn page\n' > "$cd/torn.stage"
        cp -- "$cd/$start.stage" "$cd/index.db"
        if ! unreadable_db "$cd/torn.stage" || unreadable_db "$cd/valid.stage"; then v="bad:control needle: torn.stage reads or valid.stage does not"; break; fi
        if ! start_watcher "$cd" "$@"; then v="bad:control needle: the inotify watcher did not start ($(head -c 200 "$SCRATCH/swap.err"))"; break; fi
        : > "$SLEEP_LEDGER"
        TO="$(cd "$SCRATCH" && PATH="$SCRATCH/pyshim:$(WPATH)" PYHOOK_ON=1 timeout "$SAFETY" bash "$WRAP" --project "$prj" --dry-run 2>"$SCRATCH/torn.err")"; TRC=$?
        TE="$(cat "$SCRATCH/torn.err")"; got="$(wlog)"; gp="$(pauses)"
        killpid "$SWP"
        if grep -q ' raced$' "$SCRATCH/swap.log" || grep -q 'sync-timeout' "$PYHOOK_DIR/calls.log" 2>/dev/null; then
            echo "    W$id attempt $att: precondition not built (watcher log: $got), retrying" >&2; continue
        fi
        if [ "$got" != "$wantlog" ]; then v="bad:control needle: watcher log [$got], expected [$wantlog] (attempt $att)"
        elif tchk "$id" ledger "$gp" = "$wantp" "pauses of the retrying reader" && "$chk"; then
            v="ok:watcher log [$got], pauses [$gp] (attempt $att)"
        else v="bad:rc=$TRC pauses=[$gp] (want [$wantp]) out=[$(printf '%s' "$TO" | sed -n 1p)] err=[$TE] watcher=[$got] (attempt $att)"; fi
    done
    rm -f -- "$PYHOOK_DIR/sync"; rm -rf -- "${cd:?}"
    case "$v" in
        ok:*) ok "$id" "$TORN_DESC; ${v#ok:}" ;;
        bad:*) bad "$id" "$TORN_DESC; ${v#bad:}" ;;
        *) pnb "$id" "$TORN_DESC: the open order could not be built in 3 attempts" ;;
    esac
}
dry_field() { printf '%s\n' "$TO" | sed -n 1p | python3 -I -c 'import json, sys
try:
    print(json.loads(sys.stdin.readline())[sys.argv[1]])
except Exception:
    print("<invalid>")' "$1"; }
chk_served_r() { [ "$TRC" -eq 0 ] && [ -z "$TE" ] && [ "$(dry_field project)" = "$PROJR" ]; }
chk_none()     { [ "$TRC" -eq 0 ] && [ -z "$TE" ] && [ "$(dry_field writer)" = none ]; }
chk_unknown_c11() { [ "$TRC" -eq 0 ] && [ "$(dry_field writer)" = unknown ] && [ "$(printf '%s\n' "$TE" | grep -c .)" -eq 1 ] \
                    && contains "$TE" "a Lumen registry could not be read: $L/c11/index.db"; }
mkdir -p "$SCRATCH/projr"; PROJR="$(cd "$SCRATCH/projr" && pwd -P)"; export PROJR
touch -- "$PLOCK1"
# W44: the ONLY registry of root R is torn on its first read (the root enumeration's), valid on the retry
REG_ROOT="$PROJR"; TORN_DESC="root enumeration: first read torn, retried once (pause 0.05), served"
torn_case 44 c10 torn "$PROJR" "open1 renamed valid.stage open1 moved open2 kept open3 kept " "0.05" chk_served_r 1:valid.stage
# W45: valid for the root enumeration, torn for the lock scan's first read, valid on its retry
REG_ROOT="$OTHER"; TORN_DESC="lock scan: first read torn, retried once (pause 0.05), writer none, no unknown line"
torn_case 45 c11 valid "$PROJ" "open1 renamed torn.stage open1 moved open2 renamed valid.stage open2 moved open3 kept " "0.05" chk_none 1:torn.stage 2:valid.stage
# W47: torn three times, valid on the fourth read: the reader pauses 0.05, 0.1 and 0.2 s and succeeds
REG_ROOT="$PROJR"; TORN_DESC="root enumeration: torn on reads 1-3, valid on read 4: pauses 0.05 0.1 0.2, served"
torn_case 47 c10 torn "$PROJR" "open1 kept open2 kept open3 renamed valid.stage open3 moved open4 kept open5 kept " "0.05 0.1 0.2" chk_served_r 3:valid.stage
# W48: the lock scan's reads stay torn (4 attempts): unknown naming c11, exactly 5 opens in all
REG_ROOT="$OTHER"; TORN_DESC="lock scan: torn on all 4 attempts: unknown naming the registry, 5 opens in all"
torn_case 48 c11 valid "$PROJ" "open1 renamed torn.stage open1 moved open2 kept open3 kept open4 kept open5 kept " "0.05 0.1 0.2" chk_unknown_c11 1:torn.stage

# ---- W46 the root enumeration never hides its own failure as "not indexed" (F6) ---------------------
w46=""
mkdir -p "$SCRATCH/unreg" "$SCRATCH/pyfail"; UNREG="$(cd "$SCRATCH/unreg" && pwd -P)"
cat > "$SCRATCH/pyfail/python3" <<'SH'
#!/bin/sh
# fixture: the ROOT ENUMERATION's interpreter (python3 -I - <data dir>, exactly 3 arguments) fails
if [ "$1" = "-I" ] && [ "$2" = "-" ] && [ $# -eq 3 ]; then cat >/dev/null; exit 1; fi
exec "$REAL_PY" "$@"
SH
chmod 755 "$SCRATCH/pyfail/python3"
# (a) the enumeration itself fails: "cannot tell", never "is not indexed"
o46a="$(PATH="$SCRATCH/pyfail:$(WPATH)" timeout "$SAFETY" bash "$WRAP" --project "$PROJ" --dry-run 2>&1)"; r46a=$?
{ [ "$r46a" -eq 3 ] && contains "$o46a" "the registry enumeration failed (exit 1" \
  && ! contains "$o46a" 'is not indexed'; } || w46="$w46 (a)enumeration-fails:rc=$r46a out=[$o46a]"
# (b) an unregistered project while a registry is unreadable: the message names that registry
mkdir -p "$L/c0"; printf 'not a sqlite database\n' > "$L/c0/index.db"
if ! unreadable_db "$L/c0/index.db"; then w46="$w46 control-needle:c0-reads"
else
    o46b="$(PATH="$(WPATH)" timeout "$SAFETY" bash "$WRAP" --project "$UNREG" --dry-run 2>&1)"; r46b=$?
    { [ "$r46b" -eq 3 ] && contains "$o46b" "$L/c0/index.db could not be read" \
      && contains "$o46b" 'so it may be registered there'; } || w46="$w46 (b)unreadable-registry:rc=$r46b out=[$o46b]"
    # (c) RV5R-06 witness: c0 (unreadable) sorts BEFORE c1 (registers PROJ): PROJ is still found, served
    LUMEN_MCP_WRITER_WAIT=30 run_wrap
    { served && [ "$(lines)" -eq 1 ] && has "a Lumen registry could not be read: $L/c0/index.db" && served_at_once 46; } \
        || w46="$w46 (c)c0-before-c1:rc=$RC ms=$MS err=[$ERR]"
fi
rm -rf -- "${L:?}/c0"
# control: with every registry readable, an unregistered project is still "not indexed"
o46d="$(PATH="$(WPATH)" timeout "$SAFETY" bash "$WRAP" --project "$UNREG" --dry-run 2>&1)"; r46d=$?
{ [ "$r46d" -eq 3 ] && contains "$o46d" 'project is not indexed by Lumen'; } || w46="$w46 (d)control:rc=$r46d out=[$o46d]"
if [ -z "$w46" ]; then ok 46 "enumeration failure -> 'cannot tell' (exit 3); unregistered + unreadable registry -> names it; c0 unreadable before c1 -> still served; all readable -> 'not indexed'"
else bad 46 "$w46"; fi

# ---- W49 the registry is read without taking a lock (immutable=1), even under an exclusive lock ------
# A rollback-journal registry whose writer holds BEGIN EXCLUSIVE: a locking read (mode=ro) fails
# "database is locked" at once (control needle); the wrapper must still read it, with no retry pause.
w49=""; mkdir -p "$L/c12"; mkreg "$L/c12/index.db" "$PROJ"
XLOCK='import sqlite3, sys, os, time
c = sqlite3.connect(sys.argv[1], isolation_level=None); c.execute("pragma journal_mode=delete")
c.execute("begin exclusive"); open(sys.argv[2], "w").close()
while not os.path.exists(sys.argv[3]):
    time.sleep(0.02)'
python3 -I -c "$XLOCK" "$L/c12/index.db" "$SCRATCH/xlock.ready" "$SCRATCH/xlock.rel" >"$SCRATCH/xlock.err" 2>&1 &
XLP=$!; PIDS+=("$XLP")
if ! wait_for test -e "$SCRATCH/xlock.ready"; then pnb 49 "the exclusive-lock holder never took its lock ($(head -c 200 "$SCRATCH/xlock.err"))"
else
    n1="$(python3 -I -c 'import sqlite3, sys
try:
    c = sqlite3.connect("file:%s?mode=ro" % sys.argv[1], uri=True, timeout=0); c.execute("select path from projects"); print("read")
except sqlite3.OperationalError as e:
    print(e)' "$L/c12/index.db")"
    n2="$(python3 -I -c 'import sqlite3, sys
c = sqlite3.connect("file:%s?mode=ro&immutable=1" % sys.argv[1], uri=True); print([r for (r,) in c.execute("select path from projects")])' "$L/c12/index.db" 2>&1)"
    if [ "$n1" != "database is locked" ] || [ "$n2" != "['$PROJ']" ]; then w49="control-needle: locking read=[$n1] immutable read=[$n2]"
    else
        hook_reset; PYHOOK_ON=1 LUMEN_MCP_WRITER_WAIT=30 run_wrap; p49="$(pauses)"; dw="$(dry_writer)"
        { served && [ -z "$ERR" ] && served_at_once 49 && tchk 49 ledger "${p49:-none}" = none "no retry pause" && [ "$dw" = none ]; } \
            || w49="rc=$RC ms=$MS pauses=[$p49] dry=$dw err=[$ERR]"
    fi
    if [ -z "$w49" ]; then ok 49 "registry under BEGIN EXCLUSIVE (a locking read fails 'database is locked'): read without a lock, served at once, no pause, dry-run none"
    else bad 49 "$w49"; fi
fi
touch -- "$SCRATCH/xlock.rel"; killpid "$XLP"; rm -rf -- "${L:?}/c12"

# ---- W50 the registry URI is percent-encoded: '?', '#' and '%' in the data path (F4) -----------------
# Unencoded, "file:<path>?mode=ro&immutable=1" cuts the path at '?' or '#', opens the PREFIX
# read-write-create (a stray empty file outside the data dir) and reads no registry ("not indexed");
# a '%41' is decoded to 'A' and names another path.
w50=""
for sub in 'u?v#w' 'p%41'; do
    xd="$SCRATCH/$sub/xdg"; mkdir -p "$xd/lumen/c1"; mkreg "$xd/lumen/c1/index.db" "$PROJ"
    o50="$(XDG_DATA_HOME="$xd" PATH="$(WPATH)" timeout "$SAFETY" bash "$WRAP" --project "$PROJ" --dry-run 2>&1)"; r50=$?
    w="$(printf '%s\n' "$o50" | sed -n 1p | python3 -I -c 'import json, sys
try:
    print(json.loads(sys.stdin.readline())["writer"])
except Exception:
    print("<invalid>")')"
    { [ "$r50" -eq 0 ] && [ "$w" = none ] && [ ! -e "$SCRATCH/u" ] && [ ! -e "$SCRATCH/pA" ]; } \
        || w50="$w50 [$sub: rc=$r50 writer=$w stray=$(ls -d "$SCRATCH/u" "$SCRATCH/pA" 2>/dev/null | tr '\n' ' ') out=${o50:0:300}]"
    rm -rf -- "${SCRATCH:?}/${sub:?}"
    rm -f -- "$SCRATCH/u"; rm -rf -- "${SCRATCH:?}/pA"   # each data path is judged on its own
done
if [ -z "$w50" ]; then ok 50 "data paths holding '?', '#' and '%41': the registry is read (served, writer none), no stray file is created"
else bad 50 "$w50"; fi

# ---- W52 a registered root is normalised before it is compared (abspath) -----------------------------
mkdir -p "$L/c13" "$SCRATCH/projn"; mkreg "$L/c13/index.db" "$SCRATCH/./projn/../projn"
PROJN="$(cd "$SCRATCH/projn" && pwd -P)"
o52="$(PATH="$(WPATH)" timeout "$SAFETY" bash "$WRAP" --project "$PROJN" --dry-run 2>&1)"; r52=$?
if [ "$r52" -eq 0 ] && contains "${o52%%$'\n'*}" "\"project\": \"$PROJN\""; then
    ok 52 "a root registered as '<dir>/./projn/../projn' is found as $PROJN"
else bad 52 "rc=$r52 out=[${o52:0:300}]"; fi
rm -rf -- "${L:?}/c13" "${SCRATCH:?}/projn"

# ---- W53 no early-exit reader at the end of a pipeline under pipefail (static, class-wide) -----------
# Measured in round 6: under `set -o pipefail`, `printf '%s\n' "$ROOTS" | grep -Fxq -- "$PROJECT"` gave
# status 141 (printf got SIGPIPE when grep -q had already exited) in 3 of 3000 runs; 0 of 3000 without
# pipefail. In the wrapper that is a false "project is not indexed" (exit 3) on about one start in a
# thousand, seen twice in the round-6 GREEN runs (W37, W07). The class: a pipeline in the wrapper's
# shell code whose reader can stop before the writer is done (grep -q/-l/-m, head), while pipefail is
# set. Heredoc bodies (the embedded Python) are not shell code and are skipped. THIS suite is scanned
# too (round 6): it also runs under pipefail, and a SIGPIPE in its own oracle is a false FAIL, or a
# false PASS when the test is negated. A `||` is not a pipe, and an option of a later command (`-eq`
# after `grep -c .)`) is not a grep option: both are negative controls below.
c53="$(python3 -I - "$WRAP" "$SELF" <<'PY'
import re, sys
EARLY = re.compile(r'(?<!\|)\|(?!\|)\s*(head\b|grep\b[^|;&)]*?(\s-[A-Za-z]*[qlm][A-Za-z]*\b|\s--quiet\b|\s--max-count))')
PIPEFAIL = re.compile(r'^\s*set\s+-[A-Za-z]*o\s+pipefail|^\s*set\s+-o\s+pipefail')
def scan(lines):
    hits, pf, end = [], False, None
    for i, l in enumerate(lines, 1):
        if end is not None:
            if l.strip() == end:
                end = None
            continue
        m = re.search(r"<<-?'?([A-Z_]+)'?", l)
        if PIPEFAIL.search(l):
            pf = True
        if not l.lstrip().startswith("#") and EARLY.search(l):
            hits.append(i)
        if m:
            end = m.group(1)
    return hits if pf else []
real = {f.rsplit("/", 1)[-1]: scan(open(f).read().split("\n")) for f in sys.argv[1:]}
real = {f: h for f, h in real.items() if h}
plant = scan(["set -uo pipefail", "printf '%s\\n' \"$R\" | grep -Fxq -- \"$P\" && x", "a | head -1",
              "b | grep '^/' | tail -1", "# c | grep -q d", "cat <<'PY'", "e | grep -q f", "PY",
              "g || grep -q h k", "[ \"$(printf x | grep -c .)\" -eq 1 ]", "! m | grep -Fq n"])
# found: grep -Fxq, head, a negated grep -Fq; not found: a full reader, a comment, a heredoc body,
# `||`, and a later command's `-eq`
neg = plant == [2, 3, 11]
print("OK" if neg and not real else "BAD real=%s plant=%s" % (real, plant))
PY
)"
if [ "$c53" = OK ]; then ok 53 "no pipeline in the wrapper or this suite ends in an early-exit reader under pipefail (control needles: planted grep -q, a negated grep -Fq and head found; a full reader, a comment, a heredoc body, '||' and a later '-eq' not)"
else bad 53 "$c53 (a line of the wrapper or the suite pipes into grep -q/head while pipefail is set: a SIGPIPE in the writer turns a match into a miss)"; fi

# ---- W51 timing census: no absolute wall-clock bound anywhere, and every timing assertion ran ---------
# (1) static scan of THIS file: a raw comparison of a millisecond/second reading ($MS, $EL, msNN), a
#     literal `timeout <number>`, DRY_T, or a `sleep <number>` that is not tagged "# census:" is a
#     finding; (2) hit recorder: every `tchk <case> <kind>` site in this file (and the contrast/ledger
#     pair of every served_at_once / quiet_case call) was evaluated (TCHK_LOG) unless its case was SKIP
#     or PRECONDITION-NOT-BUILT; (3) negative controls: each planted shape is found by the scan and a
#     planted unhit site is reported; positive control: W01's contrast site was hit.
c51="$(python3 -I - "$SELF" "$TCHK_LOG" "$NOHIT" <<'PY'
import re, sys
src_path, log_path, nohit = sys.argv[1], sys.argv[2], set(sys.argv[3].split())
RULES = [
    ("raw-time-compare", re.compile(r'\[\s*"?\$\{?(MS|EL|ms[0-9]+|el[0-9]+)\}?"?\s+-(lt|le|gt|ge|eq|ne)\b')),
    ("literal-timeout",  re.compile(r'\btimeout\s+[0-9]')),
    ("DRY" + "_T",       re.compile(r'\bDRY' r'_T\b')),
    ("fixture-sleep",    re.compile(r'(^|[;&|(\s])sleep\s+[0-9.]+')),
]
def scan(text):
    out = []
    for i, line in enumerate(text.splitlines(), 1):
        if "# census:" in line or line.lstrip().startswith("#"):
            continue
        for name, rx in RULES:
            if rx.search(line):
                out.append("%s@%d" % (name, i))
    return out
src = open(src_path).read()
hits = set()
for line in open(log_path):
    f = line.split("\t")
    if len(f) >= 2:
        hits.add((f[0], f[1]))
found = scan(src)
declared = set(re.findall(r'\btchk\s+"?([0-9][0-9])"?\s+(contrast|count|ledger)\b', src))
for cid in re.findall(r'\b(?:served_at_once|quiet_case)\s+"?([0-9][0-9])"?', src):
    declared |= {(cid, "contrast"), (cid, "ledger")}
declared = sorted(declared)
unhit = ["%s/%s" % s for s in declared if s not in hits and s[0] not in nohit]
# negative controls (built from fragments, so this file itself does not contain the shapes)
plants = ['[ "$' + 'MS" -lt 5500 ]', 'time' + 'out 20 bash x', '( sl' + 'eep 1.5; kill x ) &', 'x="$(DRY' + '_T)"']
neg = [bool(scan(p)) for p in plants]
neg_unhit = ("99", "contrast") not in hits
pos = ("01", "contrast") in hits
if not (all(neg) and neg_unhit and pos):
    print("BLIND negative=%s unhit-control=%s positive(W01 contrast hit)=%s" % (neg, neg_unhit, pos))
elif found or unhit:
    print("BAD findings=%s unhit=%s" % (found, unhit))
else:
    print("OK %d timing sites declared, %d hit, %d exempt (skip/pnb), 0 findings"
          % (len(declared), len([s for s in declared if s in hits]), len([s for s in declared if s[0] in nohit])))
PY
)"
case "$c51" in OK*) ok 51 "census: $c51" ;; *) bad 51 "census: $c51" ;; esac

echo "cases=$CASES failed=$FAILED skipped=$SKIPPED pnb=$PNB"
[ "$FAILED" -eq 0 ] || exit 1
[ "$PNB" -eq 0 ] || exit 5
[ "$SKIPPED" -eq 0 ] || exit 4
exit 0
