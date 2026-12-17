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
#   W04 an exclusive holder of the project lock that outlives WAIT=3: served after 2000..4499 ms on a
#       millisecond clock (the wrapper counts whole bash SECONDS, so its wait is WAIT-1..WAIT s), ONE warning
#       naming the holder pid, no "matched by inode only" note (exact device:inode match); --dry-run
#       reports writer "alive"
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
#       line naming the pid and the MEASURED wait (not WAIT)
#   W23 SIGINT during the wait (SIGINT at its default disposition, as from a terminal): exit status
#       130 and no orphan `sleep` child
#   W24 WAIT=0 with a live writer: no wait at all, the warning says "after 0s"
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
#       file, the holder is still found; static census: the only LUMEN_MCP_* names the wrapper reads
#       are the four documented inputs, and LOCK_TABLE is assigned once, to /proc/locks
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
#   W36 a planted hashlib.py in the client's launch directory is NOT imported by the lock scan (-I)
#   W37 a registry index.db that exists but cannot be read: with no writer, "unknown" (never "none"),
#       ONE line naming the registry; with a writer elsewhere, still a WARNING; an exclusive holder of
#       that collection's lock IS a writer (conservative); a collection without index.db is normal
#   W38 --dry-run JSON is valid JSON when the project path contains '"' and '\', and its project field
#       is that path
#   W39 an exact match whose lock path contains the text " inode " is NOT labelled "matched by inode only"
#   W40 [bwrap tmpfs] an exact match on a device whose numbers print differently in hex and decimal:
#       IS a writer, no "inode only" label (the /proc/locks key is hex)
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
# ── Outputs ── one "Wnn PASS|FAIL|SKIP <detail>" line per case; final "cases=N failed=M skipped=K".
#    Exit 0 = all passed; 1 = a case failed; 4 = none failed but some were skipped (never a pass).
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed on exit). Every fixture
#    process is a direct child of this script (or of its own bwrap child) and is killed by its exact
#    pid; holders have no children, and the one fixture that has a child (W02) has that child killed
#    by parent pid. bwrap runs with --die-with-parent. It never sets HOME and never touches a real index.
# ── Dependencies ── bash, python3 (stdlib), coreutils, procps (pkill -P, pgrep -P), bwrap (optional).
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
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
skip() { CASES=$((CASES + 1)); SKIPPED=$((SKIPPED + 1)); echo "W$1 SKIP ${2:-}"; }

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
    printf 'sleep 60 & wait\n' > "$SCRATCH/wd/index"
    cat > "$PROJ/stdio" <<'SRV'
read -r l
printf '%s\n' '{"jsonrpc":"2.0","id":1,"result":"FAKE-SERVED"}'
exit 0
SRV
fi
EXPECT_OUT='{"jsonrpc":"2.0","id":1,"result":"FAKE-SERVED"}'
unset LUMEN_MCP_ALLOW_CONCURRENT_INDEX LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL LUMEN_MCP_PROJECT \
      LUMEN_MCP_TEST_LOCK_TABLE LUMEN_MCP_PROC_LOCKS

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
run_wrap() { # serve once; sets RC OUT ERR EL (whole seconds) MS (milliseconds). $1 = client timeout s, $2 = launch dir
    local t0=$SECONDS m0; m0="$(now_ms)"
    echo '{"jsonrpc":"2.0","id":1,"method":"ping"}' | (cd "${2:-$SCRATCH}" && timeout "${1:-60}" bash "$WRAP" --project "$PROJ") >"$SCRATCH/out" 2>"$SCRATCH/err"
    RC=$?; EL=$((SECONDS - t0)); MS=$(( $(now_ms) - m0 )); OUT="$(cat "$SCRATCH/out")"; ERR="$(cat "$SCRATCH/err")"
}
served() { [ "$RC" -eq 0 ] && [ "$OUT" = "$EXPECT_OUT" ]; }   # exact: nothing but the server output
lines()  { [ -z "$ERR" ] && echo 0 || printf '%s\n' "$ERR" | wc -l; }
has()    { printf '%s' "$ERR" | grep -Fq -- "$1"; }            # fixed-string search in the notice
waited_s() { printf '%s' "$ERR" | sed -n 's/.*waited \([0-9][0-9]*\)s.*/\1/p' | head -1; }
# Every --dry-run call is bounded: --dry-run runs the real wait (its "writer" field reports the
# outcome), so with a writer present and a large WAIT it would wait that long. DRY_T bounds it.
DRY_T=20
dry() { timeout "$DRY_T" bash "$WRAP" --project "$PROJ" --dry-run "$@"; }
dry_json() { dry 2>/dev/null | head -1; }
dry_writer() { # the "writer" field of --dry-run, parsed as JSON ("<invalid>" when the line is not JSON)
    dry_json | python3 -I -c 'import json, sys
try:
    print(json.loads(sys.stdin.readline())["writer"])
except Exception:
    print("<invalid>")'
}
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

# ---- bwrap: fixture mounts over /proc/locks or a data directory, the wrapper itself unchanged -----
BW_WHY=""
bw_probe() { # control needle: a file bound over /proc/locks must read back inside bwrap
    command -v bwrap >/dev/null 2>&1 || { BW_WHY="bwrap is not installed"; return 1; }
    local needle="needle-$RANDOM$RANDOM" got
    printf '%s\n' "$needle" > "$SCRATCH/bw-needle"
    got="$(timeout 20 bwrap --die-with-parent --dev-bind / / --ro-bind "$SCRATCH/bw-needle" /proc/locks cat /proc/locks 2>&1)" \
        || { BW_WHY="bwrap cannot bind a file over /proc/locks here: ${got:0:200}"; return 1; }
    [ "$got" = "$needle" ] || { BW_WHY="bwrap control needle failed: /proc/locks read '${got:0:80}'"; return 1; }
}
in_bwrap() { # $1 case id, $2 case function, then extra bwrap mount options. Re-emits the inner verdict.
    local id="$1" fn="$2" o rc v n; shift 2
    if [ -n "$BW_WHY" ]; then skip "$id" "bwrap unavailable: $BW_WHY"; return 0; fi
    o="$(timeout 180 bwrap --die-with-parent --dev-bind / / "$@" -- bash "$SELF" __inner "$fn" 2>"$SCRATCH/bw.err")"; rc=$?
    n="$(printf '%s\n' "$o" | grep -cE "^W$id (PASS|FAIL) ")"
    v="$(printf '%s\n' "$o" | grep -E "^W$id (PASS|FAIL) " | head -1)"
    if [ "$n" -ne 1 ]; then
        bad "$id" "expected one verdict from inside bwrap, got $n (rc=$rc out=[$o] err=[$(head -c 400 "$SCRATCH/bw.err")])"
    elif [ "${v#W$id PASS }" != "$v" ]; then ok "$id" "${v#W$id PASS }"
    else bad "$id" "${v#W$id FAIL }"; fi
}

# ---- case bodies that run INSIDE bwrap (called as: SELF __inner <function>) ------------------------
case_w21() { # /proc/locks is a mode-0000 fixture
    [ ! -r /proc/locks ] || { bad 21 "control needle: the bound lock table is readable"; return; }
    run_wrap; local dw; dw="$(dry_writer)"
    if served && [ "$(lines)" -eq 1 ] && has 'writer check unknown: the lock table /proc/locks could not be read (PermissionError' \
       && [ "$EL" -lt 2 ] && [ "$dw" = unknown ]; then
        ok 21 "unreadable lock table: served at once, one notice naming the error, dry-run writer unknown"
    else bad 21 "rc=$RC el=$EL lines=$(lines) dry=$dw out=[$OUT] err=[$ERR]"; fi
}
case_w22() { # /proc/locks is the holder's real line; the fixture becomes unreadable after 1.5 s
    [ "$(cat /proc/locks)" = "$(cat "$SCRATCH/locks-live")" ] || { bad 22 "control needle: /proc/locks is not the fixture"; return; }
    ( sleep 1.5; chmod 000 -- "$SCRATCH/locks-live" ) &
    local cp=$! w; PIDS+=("$cp")
    export LUMEN_MCP_WRITER_WAIT=6 LUMEN_MCP_WRITER_POLL=1
    run_wrap; wait "$cp" 2>/dev/null; w="$(waited_s)"
    if served && [ "$(lines)" -eq 1 ] && has 'then the writer check failed: the lock table /proc/locks could not be read (PermissionError' \
       && has "pid $HP" && [ "$EL" -lt 6 ] && [ -n "$w" ] && [ "$w" -ge 1 ] && [ "$w" -le 4 ]; then
        ok 22 "lock table lost during the wait: served after ${EL}s, one notice naming pid $HP and the measured wait ${w}s"
    else bad 22 "rc=$RC el=$EL waited=[$w] lines=$(lines) out=[$OUT] err=[$ERR]"; fi
}
case_w26() { # /proc/locks holds undecodable bytes
    LC_ALL=C grep -q $'\377' /proc/locks || { bad 26 "control needle: /proc/locks is not the undecodable fixture"; return; }
    run_wrap; local dw; dw="$(dry_writer)"
    if served && [ "$(lines)" -eq 1 ] && has 'writer check unknown: the lock scan itself failed (exit 1): scan crashed: UnicodeDecodeError' \
       && ! has 'Traceback' && [ "$EL" -lt 2 ] && [ "$dw" = unknown ]; then
        ok 26 "a crashed scan reads as unknown: exactly one stderr line, exit 1 and the error named, served at once"
    else bad 26 "rc=$RC el=$EL lines=$(lines) dry=$dw out=[$OUT] err=[$ERR]"; fi
}
case_w30() { # overlayfs over $L: stat() device differs from the /proc/locks device, inode equal
    if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
        run_wrap; local dw; dw="$(dry_writer)"
        if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && has 'matched by inode only' && [ "$dw" = alive ]; then
            ok 30 "live overlayfs holder (device differs, inode equal): a writer, warning says 'matched by inode only', dry-run alive"
        else bad 30 "rc=$RC lines=$(lines) dry=$dw err=[$ERR]"; fi
    else bad 30 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w31() { # overlay holder releases inside the wait
    local w dw
    if start_holder "$PLOCK1" ex 2 && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_WRITER_WAIT=20 LUMEN_MCP_WRITER_POLL=1
        run_wrap; w="$(waited_s)"
        if start_holder "$PLOCK1" ex 2 && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then dw="$(dry_writer)"; else dw="<no second holder>"; fi
        if served && [ "$(lines)" -eq 1 ] && has 'finished and released' && has 'matched by inode only' && ! has 'WARNING' \
           && [ -n "$w" ] && [ "$w" -ge 1 ] && [ "$w" -le 5 ] && [ "$dw" = finished ]; then
            ok 31 "overlay holder released after ${w}s: one 'finished' notice with the inode-only label and the measured wait, dry-run finished"
        else bad 31 "rc=$RC waited=[$w] lines=$(lines) dry=$dw err=[$ERR]"; fi
    else bad 31 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w32() { # overlay holder, bypass
    if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1 LUMEN_MCP_WRITER_WAIT=30
        run_wrap; local dw; dw="$(dry_writer)"
        if served && [ "$(lines)" -eq 1 ] && has 'LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1' && has "pid $HP" && has 'matched by inode only' \
           && [ "$EL" -lt 2 ] && [ "$dw" = bypass ]; then
            ok 32 "overlay bypass: one notice with the inode-only label, dry-run bypass"
        else bad 32 "rc=$RC el=$EL lines=$(lines) dry=$dw err=[$ERR]"; fi
    else bad 32 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w33() { # overlay SHARED holders (collection lock, then project lock) are not writers
    local r=""
    for lk in "$CLOCK1" "$PLOCK1"; do
        if start_holder "$lk" sh 60 && lock_seen "$lk" "$HP" READ holder xdev; then
            run_wrap
            { served && [ -z "$ERR" ] && [ "$EL" -lt 2 ]; } || r="$r [$(basename -- "$lk"): rc=$RC el=$EL err=$ERR]"
        else r="$r [control needle: no overlay READ holder of $(basename -- "$lk")]"; fi
        killpid "$HP"
    done
    if [ -z "$r" ]; then ok 33 "overlay shared holders of the collection and project locks are not writers"; else bad 33 "$r"; fi
}
case_w34() { # overlay EXCLUSIVE holder of the collection lock (`lumen clean`)
    if start_holder "$CLOCK1" ex 60 && lock_seen "$CLOCK1" "$HP" WRITE holder xdev; then
        export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
        run_wrap
        if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && has 'matched by inode only'; then
            ok 34 "overlay exclusive collection-lock holder (lumen clean): a writer, labelled inode only"
        else bad 34 "rc=$RC lines=$(lines) err=[$ERR]"; fi
    else bad 34 "control needle: no overlay holder seen with the same inode and a different device"; fi
}
case_w35() { # /proc/locks is a FIFO with no writer
    [ -p /proc/locks ] || { bad 35 "control needle: /proc/locks is not a FIFO"; return; }
    run_wrap 10; local dw; dw="$(dry_writer)"
    if served && [ "$(lines)" -eq 1 ] && has 'could not be read (OSError: lock table is not a regular file)' && [ "$EL" -lt 3 ] && [ "$dw" = unknown ]; then
        ok 35 "FIFO lock table: never blocks, served in ${EL}s, one notice, dry-run unknown"
    else bad 35 "rc=$RC el=$EL lines=$(lines) dry=$dw out=[$OUT] err=[$ERR]"; fi
}
case_w40() { # a tmpfs at $L/ct: device numbers print differently in hex and decimal
    mkdb "$L/ct/index.db" "$PROJ"
    local lk="$L/ct/index.db.project-$(h16 "$PROJ").lock"; : > "$lk"
    python3 -I -c 'import os, sys
s = os.stat(sys.argv[1])
sys.exit(0 if "%02x:%02x" % (os.major(s.st_dev), os.minor(s.st_dev)) != "%02d:%02d" % (os.major(s.st_dev), os.minor(s.st_dev)) else 1)' "$lk" \
        || { bad 40 "control needle: the tmpfs device prints the same in hex and decimal ($(stat -c %D "$lk"))"; return; }
    if start_holder "$lk" ex 60 && lock_seen "$lk" "$HP" WRITE holder exact; then
        export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
        run_wrap
        if served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && ! has 'inode only'; then
            ok 40 "exact match on device $(stat -c %D "$lk") (hex != decimal): a writer, no inode-only label"
        else bad 40 "rc=$RC lines=$(lines) err=[$ERR]"; fi
    else bad 40 "control needle: tmpfs holder not seen with an exact device:inode key"; fi
}
if [ -n "$INNER" ]; then
    case "$INNER" in case_w[0-9][0-9]) ;; *) echo "unknown inner case: $INNER" >&2; exit 2 ;; esac
    "$INNER"
    exit 0
fi
bw_probe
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
    run_wrap; dw="$(dry_writer)"
    if served && [ "$(lines)" -eq 1 ] && printf '%s' "$ERR" | grep -q 'WARNING' && printf '%s' "$ERR" | grep -Fq "pid $HP" \
       && ! printf '%s' "$ERR" | grep -q 'inode only' && [ "$MS" -ge 2000 ] && [ "$MS" -lt 4500 ] && [ "$dw" = alive ]; then
        ok 04 "waited ${MS} ms (WAIT=3), served, one warning naming pid $HP, exact match, dry-run writer=alive"
    else bad 04 "rc=$RC ms=$MS dry=$dw lines=$(lines) out=[$OUT] err=[$ERR]"; fi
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


# ---- W21 lock table unreadable at the first scan (bwrap: a mode-0000 file over /proc/locks) ---------
: >> "$PLOCK1"   # a lock file must exist, otherwise the table is never read
printf 'x\n' > "$SCRATCH/locks-0000"; chmod 000 "$SCRATCH/locks-0000"
in_bwrap 21 case_w21 --ro-bind "$SCRATCH/locks-0000" /proc/locks
chmod 600 "$SCRATCH/locks-0000"

# ---- W22 lock table becomes unreadable during the wait (bwrap: the holder's real line, then chmod 000)
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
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


# ---- W26 a crashed scan is "unknown", never "none" (bwrap: undecodable bytes over /proc/locks) --------
: >> "$PLOCK1"   # a lock file must exist, otherwise the table is never read
printf '1: FLOCK  ADVISORY  WRITE 1 \377\376 0 EOF\n' > "$SCRATCH/bad-locks"   # not valid text: decoding raises, not OSError
in_bwrap 26 case_w26 --ro-bind "$SCRATCH/bad-locks" /proc/locks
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


# ---- W29 no environment variable changes which lock table is read ------------------------------------
w29=""
: > "$SCRATCH/empty-locks"
if start_holder "$PLOCK1" ex 60 && lock_seen "$PLOCK1" "$HP" WRITE holder; then
    export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
    for v in LUMEN_MCP_PROC_LOCKS LUMEN_MCP_TEST_LOCK_TABLE LUMEN_MCP_LOCK_TABLE LOCK_TABLE PROC_LOCKS LUMEN_PROC_LOCKS; do export "$v=$SCRATCH/empty-locks"; done
    run_wrap; dw="$(dry_writer)"
    { served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds" && [ "$dw" = alive ]; } || w29="$w29 runtime:rc=$RC dry=$dw err=[$ERR]"
    unset LUMEN_MCP_PROC_LOCKS LUMEN_MCP_TEST_LOCK_TABLE LUMEN_MCP_LOCK_TABLE LOCK_TABLE PROC_LOCKS LUMEN_PROC_LOCKS LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
else w29="$w29 control-needle:holder-not-seen"; fi
killpid "$HP"
# static census of the wrapper (comment lines excluded): LUMEN_MCP_* names read, and LOCK_TABLE assignments
census="$(python3 -I - "$WRAP" <<'PY'
import re, sys
ALLOWED = {"LUMEN_MCP_PROJECT", "LUMEN_MCP_WRITER_WAIT", "LUMEN_MCP_WRITER_POLL", "LUMEN_MCP_ALLOW_CONCURRENT_INDEX"}
def census(text):
    code = "\n".join(l for l in text.splitlines() if not l.lstrip().startswith("#"))
    names = set(re.findall(r"\$\{?(LUMEN_MCP_[A-Z0-9_]+)", code))
    assigns = re.findall(r"^[ \t]*(?:readonly[ \t]+|local[ \t]+|export[ \t]+|declare[^\n=]*[ \t]+)?LOCK_TABLE=([^\n]*)$", code, re.M)
    return names, assigns
src = open(sys.argv[1]).read()
names, assigns = census(src)
# control needles: the instrument must see a known-present name and catch a planted extra one
pos = "LUMEN_MCP_WRITER_WAIT" in names
neg_names, neg_assigns = census(src + '\nX="${LUMEN_MCP_NO_SUCH_NAME:-}"\nLOCK_TABLE="$X"\n')
neg = "LUMEN_MCP_NO_SUCH_NAME" in neg_names and len(neg_assigns) == len(assigns) + 1
extra = sorted(names - ALLOWED)
if not (pos and neg):
    print("BLIND positive=%s negative=%s" % (pos, neg))
elif extra or assigns != ["/proc/locks"]:
    print("BAD extra=%s LOCK_TABLE-assignments=%s" % (extra, assigns))
else:
    print("OK names=%s" % sorted(names))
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

# ---- W36 the lock scan does not import modules from the client's launch directory --------------------
mkdir -p "$SCRATCH/plant"; MARK="$SCRATCH/plant.marker"
python3 -I -c 'import sys; open(sys.argv[1], "w").write("open(%r, \"w\").close()\n" % sys.argv[2])' "$SCRATCH/plant/hashlib.py" "$MARK"
( cd "$SCRATCH/plant" && python3 - <<<'import hashlib' ) >/dev/null 2>&1
if [ -e "$MARK" ]; then   # control needle: a plain `python3 -` in that directory does import the plant
    rm -f -- "${MARK:?}"; touch -- "$PLOCK1"
    run_wrap 60 "$SCRATCH/plant"
    if served && [ -z "$ERR" ] && [ ! -e "$MARK" ]; then ok 36 "a hashlib.py planted in the launch directory is not imported by the scan"
    else bad 36 "rc=$RC marker=$([ -e "$MARK" ] && echo imported || echo absent) err=[$ERR]"; fi
else bad 36 "control needle: the planted module is not imported even by a plain python3 -"; fi
rm -rf -- "${SCRATCH:?}/plant"; rm -f -- "${MARK:?}"

# ---- W37 an existing but unreadable registry index.db ------------------------------------------------
w37=""
mkdir -p "$L/c9"; printf 'this is not a sqlite database, it only looks like a registry\n' > "$L/c9/index.db"
touch -- "$PLOCK1"
if python3 -I -c 'import sqlite3, sys
c = sqlite3.connect("file:%s?mode=ro&immutable=1" % sys.argv[1], uri=True); c.execute("select path from projects")' "$L/c9/index.db" 2>/dev/null; then
    w37="$w37 control-needle:the-corrupt-registry-reads"
else
    run_wrap; dw="$(dry_writer)"
    { served && [ "$(lines)" -eq 1 ] && has "writer check unknown: no writer found, but a Lumen registry could not be read: $L/c9/index.db" \
      && [ "$EL" -lt 2 ] && [ "$dw" = unknown ]; } || w37="$w37 no-writer:rc=$RC el=$EL dry=$dw err=[$ERR]"
    for lk in "$PLOCK1" "$L/c9/index.db.lock"; do
        if start_holder "$lk" ex 60 && lock_seen "$lk" "$HP" WRITE holder; then
            export LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1
            run_wrap
            { served && [ "$(lines)" -eq 1 ] && has "WARNING: pid $HP still holds"; } || w37="$w37 holder($(basename -- "$lk")):rc=$RC err=[$ERR]"
            unset LUMEN_MCP_WRITER_WAIT LUMEN_MCP_WRITER_POLL
        else w37="$w37 control-needle:holder-of-$(basename -- "$lk")-not-seen"; fi
        killpid "$HP"
    done
fi
rm -rf -- "${L:?}/c9"
if [ -z "$w37" ]; then ok 37 "unreadable registry: unknown with one notice naming it when no writer; writers still found; its collection lock counts"
else bad 37 "$w37"; fi

# ---- W38 --dry-run JSON escapes the paths -------------------------------------------------------------
j38="$(timeout "$DRY_T" bash "$WRAP" --project "$PROJQ" --dry-run 2>/dev/null | head -1)"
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
    if start_holder "$ILOCK6" ex 60 && lock_seen "$ILOCK6" "$HP" WRITE holder; then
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

echo "cases=$CASES failed=$FAILED skipped=$SKIPPED"
[ "$FAILED" -eq 0 ] || exit 1
[ "$SKIPPED" -eq 0 ] || exit 4
exit 0
