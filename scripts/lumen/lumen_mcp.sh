#!/usr/bin/env bash
# ============================================================================
# lumen_mcp.sh — the ONLY sanctioned entry point for a Lumen semantic-search MCP server
# ============================================================================
# Purpose      Start the Lumen MCP server for ONE resolved project root so any agent/subagent
#              (Claude Code, Pi, OpenCode, Codex) can run semantic queries without depending on
#              the cwd its client happened to launch it from, and without an agent having to know
#              the TUI-only `lumen` command shape.
#              WHY THIS EXISTS (§11.4.6, measured): `lumen stdio` takes NO project argument — it
#              resolves the project from the process cwd. An MCP client may launch a stdio server
#              from any directory (Claude Code sets CLAUDE_PROJECT_DIR, Pi launches from cwd,
#              OpenCode launches from the workspace root, a subagent may run from a subdirectory),
#              so a bare `lumen stdio` registration silently searches the WRONG index — or none —
#              for every client that does not happen to use the project root as cwd. This wrapper
#              makes the project explicit and identical for every client.
# Usage        lumen_mcp.sh [--project DIR] [--dry-run]
#                --project DIR   project root to serve (default: resolved, see Resolution below)
#                --dry-run       print one JSON verdict line and the exec plan, do not serve
#              Any other argument is refused (exit 2): this entry point only serves.
# Resolution   Client-agnostic, first candidate that is an indexed project wins — never a guess
#              from cwd: --project, $LUMEN_MCP_PROJECT, $CLAUDE_PROJECT_DIR, the superproject root
#              of this script's location, this script's git toplevel, its two-levels-up parent,
#              $PWD. "Indexed" = the project appears in `lumen`'s own index registry (queried
#              read-only from the index DBs, never by trusting a directory name).
# Inputs       LUMEN_MCP_PROJECT   project root override
#              LUMEN_BIN           lumen binary (default: newest plugin-cache copy, else `lumen` on PATH)
#              XDG_DATA_HOME       honoured unchanged, so the index used is exactly the caller's
#              LUMEN_MCP_WRITER_WAIT  seconds to wait while Lumen's writer lock for the project is
#                                  held, before serving anyway (0..3600, no leading zero, default 2;
#                                  keep it below every MCP client's start-up timeout)
#              LUMEN_MCP_WRITER_POLL  seconds between lock checks while waiting (1..60, default 1)
#              LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1  do not wait at all (still prints the notice); only
#                                  the exact value 1 bypasses, any other value waits normally
#              No other variable changes the writer check: it always reads the kernel's /proc/locks
#              (the former test switches LUMEN_MCP_PROC_LOCKS and LUMEN_MCP_TEST_LOCK_TABLE were removed;
#              the suite puts fixture tables over /proc/locks with bwrap instead).
# Outputs      stdout: only the MCP JSON-RPC stream (or the --dry-run plan); refusals go to stderr.
#              Exit: 0 ok / 2 usage / 3 project or index not found / 4 lumen binary missing.
#              A held Lumen writer lock (index or clean) on the project never makes it exit: it waits
#              up to LUMEN_MCP_WRITER_WAIT, then serves, with ONE stderr line saying which case happened
#              (the scan's own diagnostics, an unexpected Python error included, are folded into it).
#              --dry-run JSON (built with json.dumps, so any path is escaped) also reports writer
#              (none|alive|finished|bypass|unknown), writer_wait_s and writer_poll_s.
#              --dry-run runs the real wait (bounded by LUMEN_MCP_WRITER_WAIT) so that "writer" is true.
#              (Exit 5, the former refusal, was removed: the MCP client saw CONNECTION_CLOSED.)
# Side effects none — `lumen stdio` only reads (its own EnsureFresh is the query path's behaviour,
#              identical to any `lumen search`; this wrapper never runs `lumen index`).
# Dependencies bash, python3, sqlite3-free (python3 stdlib only), the lumen binary.
# Cross-refs   scripts/lumen/lumen_verify.sh (golden-query verification), scripts/lumen/gen_lumenignore.py
#              (scope generator), Constitution §11.4.275, §11.4.78(7) (one mechanism, by reference).
#
# Classification: universal (§11.4.17). Tests: scripts/lumen/tests/test_lumen_mcp.sh,
#              scripts/lumen/tests/test_lumen_mcp_writer_wait.sh (hermetic writer/wait cases).
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic (§11.4.278 C: caller's repository-locating git vars)
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
die() { local rc="$1"; shift; echo "lumen_mcp: $*" >&2; exit "$rc"; }   # never write to stdout: it is the MCP channel

PROJECT="${LUMEN_MCP_PROJECT:-}"; DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --project) [ $# -ge 2 ] || die 2 "--project needs a directory"; PROJECT="$2"; shift 2 ;;
        --project=*) PROJECT="${1#--project=}"; shift ;;
        --dry-run) DRY=1; shift ;;
        -h|--help) awk 'NR > 1 && /^set -uo/ { exit } NR > 1' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) die 2 "refusing '$1': this entry point only serves MCP (indexing belongs to the operator's `lumen index`)" ;;
    esac
done

# ---- lumen binary: newest plugin-cache copy (the plugin's own layout), else PATH ------------------
if [ -z "${LUMEN_BIN:-}" ]; then
    LUMEN_BIN="$(ls -1d "$HOME"/.claude*/plugins/cache/claude-plugins-official/lumen/*/bin/lumen-linux-amd64 2>/dev/null | sort -V | tail -1)"
fi
[ -n "${LUMEN_BIN:-}" ] || LUMEN_BIN="$(command -v lumen 2>/dev/null)"
[ -n "${LUMEN_BIN:-}" ] || die 4 "no lumen binary (install the lumen plugin, put it on PATH, or set LUMEN_BIN)"
[ -x "$LUMEN_BIN" ] || die 4 "lumen binary not executable: $LUMEN_BIN"

# ---- which projects are actually indexed (read-only, from lumen's own registry) -------------------
DATA="${XDG_DATA_HOME:-$HOME/.local/share}/lumen"
# One registry reader, shared by indexed_roots and the lock scan (prepended to both Python programs).
# immutable=1 takes no lock, so it can never block or slow a Lumen writer. But Lumen's index.db is in
# WAL mode with SQLite's default auto-checkpoint (lumen v0.0.42 internal/store/shared.go:63-70, PASSIVE
# checkpoint and incremental_vacuum at :968-970), so a read that overlaps a checkpoint can see a torn
# main file and fail ("database disk image is malformed"; the round-4 review measured about 1 to 2 such
# reads per thousand under a synthetic writer). A failed read is therefore retried three times, after
# 0.05, 0.1 and 0.2 s; only then does it count as unreadable (and a registry that is really corrupt or
# unreadable costs 0.35 s per read). Tests W44 to W48 (ordered torn reads), W37 (pauses) and W49 (a locked registry).
REGISTRY_PY="$(cat <<'PY'
import sqlite3 as _sq, time as _t, urllib.parse as _up
def read_registry(db):  # registered root strings of one Lumen registry; raises when it cannot be read
    db = _up.quote(db)  # a file: URI: '?', '#' and '%' in the path must not end or alter it (round 6, F4)
    for pause in (0.05, 0.1, 0.2, None):
        try:
            c = _sq.connect("file:%s?mode=ro&immutable=1" % db, uri=True)
            try:
                return [r for (r,) in c.execute("select path from projects") if r]
            finally:
                c.close()
        except _sq.DatabaseError:
            if pause is None:
                raise
            _t.sleep(pause)
PY
)"
readonly REGISTRY_PY
# indexed_roots: one absolute project root per line (python3 -I: nothing is imported from the cwd).
# It never hides its own failure (round 6, F6): a registry that stays unreadable after the retries is
# reported as a "#UNREADABLE <db>: <error>" line, and an unexpected error as one "#CRASH" line (exit 1);
# roots always start with "/", so the two kinds of line cannot be confused. The caller then says
# "cannot tell" instead of "not indexed" when the project is not among the roots it could read.
indexed_roots() {
    { printf '%s\n' "$REGISTRY_PY"; cat <<'PY'; } | python3 -I - "$DATA" 2>/dev/null
import glob, os, sys
def _crash(kind, value, tb):
    print("#CRASH %s: %s" % (kind.__name__, " ".join(str(value).split())[:200]))
    sys.stdout.flush()
sys.excepthook = _crash
_read_registry = read_registry
def read_registry(db):  # the shared reader, plus a record of a registry that could not be read
    try:
        return _read_registry(db)
    except Exception as e:
        print("#UNREADABLE %s: %s: %s" % (db, type(e).__name__, " ".join(str(e).split())[:200]))
        raise
for p in sorted(glob.glob(os.path.join(sys.argv[1], "*", "index.db"))):
    try:
        roots = read_registry(p)
    except Exception:
        continue
    for root in roots:
        print(os.path.abspath(root))
PY
}
ROOTS_OUT="$(indexed_roots)"; ROOTS_RC=$?
ROOTS="$(printf '%s\n' "$ROOTS_OUT" | grep '^/')"
ROOTS_BAD="$(printf '%s\n' "$ROOTS_OUT" | sed -n 's/^#UNREADABLE \([^:]*\): .*/\1/p' | tr '\n' ' ')"
# in_roots DIR: is DIR one of the roots read? Pure bash, no pipeline: under pipefail,
# `printf ... | grep -q` returns 141 when grep exits before printf has written (measured 3 in 3000),
# which read as "not indexed" on about one start in a thousand (round 6, test W53).
in_roots() { case $'\n'"$ROOTS"$'\n' in *$'\n'"$1"$'\n'*) return 0 ;; esac; return 1; }
roots_unsure() { # why "not among the roots" may be false; empty when every registry was read
    local why
    if [ "$ROOTS_RC" -ne 0 ]; then
        why="$(printf '%s\n' "$ROOTS_OUT" | grep -v '^/' | tail -1)"
        printf 'the registry enumeration failed (exit %s: %s)' "$ROOTS_RC" "${why:-no output}"
    elif [ -n "$ROOTS_BAD" ]; then
        printf 'the Lumen registry %scould not be read (after retries), so it may be registered there' "$ROOTS_BAD"
    fi
}

# ---- project resolution: explicit first, then client declarations, then this script's own location
_root_of() { local d="$1" sp; sp="$(git -C "$d" rev-parse --show-superproject-working-tree 2>/dev/null)"; if [ -n "$sp" ]; then printf '%s' "$sp"; return 0; fi; git -C "$d" rev-parse --show-toplevel 2>/dev/null; }
if [ -z "$PROJECT" ]; then
    cands=()
    [ -n "${CLAUDE_PROJECT_DIR:-}" ] && cands+=("$CLAUDE_PROJECT_DIR")
    sroot="$(_root_of "$HERE")"; [ -n "$sroot" ] && cands+=("$sroot")
    cands+=("$HERE/../.." "$PWD")
    tried=""
    for c in "${cands[@]}"; do
        a="$(cd "$c" 2>/dev/null && pwd -P)" || continue
        tried="$tried $a"
        if in_roots "$a"; then PROJECT="$a"; break; fi
    done
    unset cands c a sroot
    if [ -z "$PROJECT" ]; then
        [ -z "$(roots_unsure)" ] || die 3 "cannot tell which of the candidates$tried is Lumen-indexed: $(roots_unsure) (indexed roots read: $(printf '%s' "$ROOTS" | tr '\n' ' '))"
        die 3 "no Lumen-indexed project among candidates:$tried (run 'lumen index <dir>' for the project, or pass --project DIR; indexed roots: $(printf '%s' "$ROOTS" | tr '\n' ' '))"
    fi
fi
PROJECT="$(cd "$PROJECT" 2>/dev/null && pwd -P)" || die 3 "project directory not found: $PROJECT"
if ! in_roots "$PROJECT" && [ -n "$(roots_unsure)" ]; then
    die 3 "cannot tell whether $PROJECT is indexed by Lumen: $(roots_unsure) (indexed roots read: $(printf '%s' "$ROOTS" | tr '\n' ' '))"
fi
in_roots "$PROJECT" || die 3 "project is not indexed by Lumen: $PROJECT (run 'lumen index $PROJECT'; a server that serves an unindexed root answers every query with nothing, which reads as 'absent' — §11.4.273)"

# ---- wait (bounded) while Lumen's own writer lock on this project is held -----------------------
# The signal is Lumen's OWN advisory flock, read from /proc/locks (reading takes no lock, so it can
# never make a starting indexer's TryAcquire fail). Source: lumen v0.0.42 internal/indexlock/lock.go,
# cmd/index.go runIndexer, cmd/stdio.go (background reindex), cmd/clean.go:
#   <collection>/index.db.project-<sha256(root)[:16]>.lock  EXCLUSIVE for the whole index of <root>,
#       taken by `lumen index` (hook-spawned or manual, any flags, any sub-path that git moves up to
#       the root) AND by the stdio/search background reindex;
#   <collection>/index.db.lock  SHARED by every indexer of the collection, EXCLUSIVE by `lumen clean`.
# A process is a writer when /proc/locks shows a WRITE (exclusive) holder of either:
#   (a) the project lock for THIS root in ANY collection directory under $DATA (several collections
#       exist, one per model/profile; a writer of another profile's collection is counted too —
#       conservative, it costs at most the bounded wait); or
#   (b) the collection lock of a collection whose registry lists THIS root (`lumen clean`).
# Not writers: shared holders, blocked waiters ("->" lines), other projects' locks, unrelated
# collections, and any process that merely names `lumen index` in its argv (no lock = not writing).
# Root hash input: Lumen hashes the root string it was given (the git toplevel, else filepath.Abs).
# The scan hashes the realpath AND every registered spelling that resolves to it (measured on this
# host: the served project's lock file name is sha256 of its `pwd -P` path).
# Matching: a /proc/locks line names the file as "<major>:<minor>:<inode>" (hex device numbers). An
# exact match is the normal case. When only the inode matches (the device part differs), the line is
# still counted as a writer and the stderr line says "matched by inode only": on overlayfs and on
# btrfs subvolumes the device number from stat() is not the one /proc/locks prints, and an exact-only
# match would read a real writer as "none". The cost is a possible false match with a file of the
# same inode number on another device, which costs at most the bounded wait.
# Known misses (stated, not fixed; each one is a silent "none"): (1) when THIS wrapper runs in a child
# pid namespace with its own procfs, the kernel omits from /proc/locks every lock whose owner has no pid
# in that namespace (measured: a host holder gives 0 lines inside, and the wrapper cannot tell that it
# is blind). A wrapper on the host still sees a containerised writer's lock. (2) a lock still held on a
# lock file that was unlinked and re-created (another inode) is not matched; `lumen clean` removes
# collection directories (os.RemoveAll) of empty shared collections and stale indexes while it holds
# <db>.lock. (3) an open-file-description lock (F_OFD_SETLK) shows pid -1, so the notice names pid -1
# (Lumen v0.0.42 uses flock, not OFD locks). (4) seeding a NEW collection from a donor takes
# <db>.seed.lock while the served DB does not exist yet (nothing to serve). (5) another user's lumen
# writes its own XDG directory and is ignored. (6) a writer on ANOTHER host sharing $DATA over a
# network filesystem holds its lock in that host's table, not this one (not measured: no network
# filesystem here). (7) a registry row that exists only in the SQLite WAL is not seen: immutable=1 reads
# the main file only, and Lumen inserts the projects row at index start (shared.go:253) in WAL mode, so
# until the next checkpoint a first-time-indexed root is "not indexed" (exit 3) and its collection lock
# is not counted.
# A registry index.db that EXISTS but cannot be read (corrupt, unreadable) hides which roots it holds:
# its <db>.lock is then checked anyway (conservative), and when no writer is found the state is
# "unknown", never "none", because a lock named after a symlink spelling registered there cannot be
# hashed. A collection without an index.db is normal and is not "unknown".
# If the scan fails, the writer state is "unknown": one stderr line saying WHY (lock table not
# readable = scan exit 3; registry unreadable and no writer found = exit 4; any other non-zero exit =
# the scan itself failed, with the scan's last output line), then serve at once.
# Prior behaviour was exit 5 (refuse) — an MCP client then saw CONNECTION_CLOSED for as long as any
# indexer ran. Now: wait up to LUMEN_MCP_WRITER_WAIT seconds, then serve, ALWAYS with one stderr line.
# The default wait (2 s) is shorter than OpenCode's MCP request timeout (5000 ms, its config schema
# default); the Claude Code and Pi start-up timeouts are UNKNOWN. Agents never see this stderr line;
# what they see is Lumen's own `stale_warning` in tool output while the lock is held.
find_writers() { # stdout: "<pid> exact|inode <lock file>" per exclusive holder; on failure ONE reason line, exit 3|4|1
    { printf '%s\n' "$REGISTRY_PY"; cat <<'PY'; } | python3 -I - "$DATA" "$PROJECT" "$LOCK_TABLE" 2>&1
import sys, warnings
warnings.simplefilter("ignore")
def _one_line(kind, value, tb):  # an unexpected error is ONE line, never a traceback (one-notice contract)
    print("scan crashed: %s: %s" % (kind.__name__, " ".join(str(value).split())[:200]))
    sys.stdout.flush()
sys.excepthook = _one_line  # the interpreter then exits with status 1
import glob, hashlib, os, stat
data, project, proc_locks = sys.argv[1], sys.argv[2], sys.argv[3]
dirs = sorted(glob.glob(os.path.join(data, "*", "")))
registered = {}  # collection dir -> registered root strings
unreadable = []  # collection dirs whose index.db EXISTS but could not be read
for d in dirs:
    registered[d] = []
    if not os.path.lexists(os.path.join(d, "index.db")):
        continue  # no registry (yet): normal, nothing is registered there
    try:
        registered[d] = read_registry(os.path.join(d, "index.db"))
    except Exception:
        unreadable.append(d)
# Lumen hashes the root STRING it was given (git toplevel, else filepath.Abs, which keeps symlinks),
# so hash the realpath AND every registered spelling that resolves to it.
names = {project} | {r for rs in registered.values() for r in rs if os.path.realpath(r) == project}
hashes = {hashlib.sha256(n.encode("utf-8")).hexdigest()[:16] for n in names}
targets = []
for d in dirs:
    db = os.path.join(d, "index.db")
    targets.extend(db + ".project-" + h + ".lock" for h in sorted(hashes))
    if any(os.path.realpath(r) == project for r in registered[d]):
        targets.append(db + ".lock")
    elif d in unreadable:
        targets.append(db + ".lock")  # cannot tell whether it registers this root: count `lumen clean` there
def registry_unknown():
    print("no writer found, but a Lumen registry could not be read: "
          + ", ".join(os.path.join(d, "index.db") for d in unreadable))
    sys.exit(4)
keys = {}
inodes = {}
for path in targets:
    try:
        st = os.stat(path)
    except OSError:
        continue
    keys["%02x:%02x:%d" % (os.major(st.st_dev), os.minor(st.st_dev), st.st_ino)] = path
    inodes[str(st.st_ino)] = path
if not keys:
    if unreadable:
        registry_unknown()
    sys.exit(0)
try:
    fd = os.open(proc_locks, os.O_RDONLY | os.O_NONBLOCK)  # never blocks, even on a FIFO
    with os.fdopen(fd) as fh:
        if not stat.S_ISREG(os.fstat(fh.fileno()).st_mode):
            raise OSError("lock table is not a regular file")
        lines = fh.read().splitlines()
except OSError as e:
    print("%s: %s" % (type(e).__name__, e))
    sys.exit(3)
found = 0
for line in lines:
    f = line.split()
    if len(f) < 6 or f[1] == "->":  # a blocked waiter holds nothing
        continue
    if f[3] == "WRITE" and f[5] in keys:
        print("%s exact %s" % (f[4], keys[f[5]])); found += 1
    elif f[3] == "WRITE" and f[5].rsplit(":", 1)[-1] in inodes:
        print("%s inode %s" % (f[4], inodes[f[5].rsplit(":", 1)[-1]])); found += 1
if not found and unreadable:
    registry_unknown()
PY
}
_secs() { # $1 value, $2 min, $3 max: a plain base-10 whole number (no sign, no leading zero), in range
    case "$1" in 0) ;; [1-9]|[1-9][0-9]|[1-9][0-9][0-9]|[1-9][0-9][0-9][0-9]) ;; *) return 1 ;; esac
    [ $((10#$1)) -ge "$2" ] && [ $((10#$1)) -le "$3" ]
}
WAIT_S="${LUMEN_MCP_WRITER_WAIT:-2}"; POLL_S="${LUMEN_MCP_WRITER_POLL:-1}"
_secs "$WAIT_S" 0 3600 || die 2 "LUMEN_MCP_WRITER_WAIT must be a whole number of seconds 0..3600 without leading zeros, got '$WAIT_S'"
_secs "$POLL_S" 1 60 || die 2 "LUMEN_MCP_WRITER_POLL must be a whole number of seconds 1..60 without leading zeros, got '$POLL_S'"
LOCK_TABLE=/proc/locks
readonly LOCK_TABLE   # always the kernel's table; the suite puts fixtures over it in a bwrap mount namespace
scan_why() { # why the last scan failed, for the one stderr line ($WRITERS then holds the scan's reason line)
    local why="${WRITERS##*$'\n'}"
    why="${why:0:300}"; [ -n "$why" ] || why="no output"
    case "$SCAN_RC" in
        3) printf 'the lock table %s could not be read (%s)' "$LOCK_TABLE" "$why" ;;
        4) printf '%s' "$why" ;;
        *) printf 'the lock scan itself failed (exit %s): %s' "$SCAN_RC" "$why" ;;
    esac
}
inode_note() { # " (matched by inode only ...)" when the match-kind FIELD (2nd) of any holder line is "inode"
    local _pid kind _path
    while read -r _pid kind _path; do
        if [ "$kind" = "inode" ]; then
            printf ' (matched by inode only: the device number in the lock table differs from stat(), as on overlayfs or btrfs; this can be a false match)'
            return 0
        fi
    done <<<"$1"
}
scan() { WRITERS="$(find_writers)"; SCAN_RC=$?; }
SLEEP_PID=""
_on_signal() { [ -n "$SLEEP_PID" ] && kill "$SLEEP_PID" 2>/dev/null; exit "$1"; }
trap '_on_signal 143' TERM; trap '_on_signal 130' INT
scan
WRITER_STATE="none"
if [ "$SCAN_RC" -ne 0 ]; then
    WRITER_STATE="unknown"
    echo "lumen_mcp: writer check unknown: $(scan_why); serving $PROJECT without knowing whether a 'lumen index' writer is running" >&2
elif [ -n "$WRITERS" ]; then
    wpid="${WRITERS%%[ ]*}"
    if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" = "1" ]; then
        WRITER_STATE="bypass"
        echo "lumen_mcp: LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1: serving now while pid $wpid holds Lumen's writer lock for $PROJECT$(inode_note "$WRITERS"); results may be partial" >&2
    else
        W0="$WRITERS"; t0=$SECONDS
        while [ -n "$WRITERS" ] && [ "$SCAN_RC" -eq 0 ] && [ $((SECONDS - t0)) -lt "$WAIT_S" ]; do
            left=$((WAIT_S - (SECONDS - t0))); [ "$left" -lt "$POLL_S" ] && step="$left" || step="$POLL_S"
            sleep "$step" & SLEEP_PID=$!; wait "$SLEEP_PID"; SLEEP_PID=""
            scan
        done
        waited=$((SECONDS - t0))
        if [ "$SCAN_RC" -ne 0 ]; then
            WRITER_STATE="unknown"
            echo "lumen_mcp: waited ${waited}s for pid $wpid, then the writer check failed: $(scan_why); serving $PROJECT anyway — the index may be partial" >&2
        elif [ -n "$WRITERS" ]; then
            WRITER_STATE="alive"
            wpid="${WRITERS%%[ ]*}"
            echo "lumen_mcp: WARNING: pid $wpid still holds Lumen's writer lock for $PROJECT$(inode_note "$WRITERS") after ${waited}s (LUMEN_MCP_WRITER_WAIT=$WAIT_S); serving anyway — the index is partial or being rewritten, so a 'not found' may be false" >&2
        else
            WRITER_STATE="finished"
            echo "lumen_mcp: waited ${waited}s; the writer (pid $wpid) finished and released Lumen's writer lock for $PROJECT$(inode_note "$W0"); serving the rewritten index" >&2
        fi
    fi
fi
trap - TERM INT

if [ "$DRY" -eq 1 ]; then
    python3 -I -c 'import json, sys
a = sys.argv[1:]
print(json.dumps({"ok": True, "project": a[0], "lumen": a[1], "data_home": a[2], "writer": a[3],
                  "writer_wait_s": int(a[4]), "writer_poll_s": int(a[5])}))' \
        "$PROJECT" "$LUMEN_BIN" "$DATA" "$WRITER_STATE" "$((10#$WAIT_S))" "$((10#$POLL_S))" \
        || die 1 "cannot print the --dry-run JSON line"
    echo "EXEC $LUMEN_BIN stdio (cwd $PROJECT)"
    exit 0
fi
cd "$PROJECT" || die 3 "cannot enter $PROJECT"
exec "$LUMEN_BIN" stdio
