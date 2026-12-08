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
#              LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1  do not wait at all (still prints the notice)
#              LUMEN_MCP_PROC_LOCKS  TEST SEAM: path read instead of /proc/locks (default /proc/locks);
#                                  used only by the hermetic suite to exercise the unreadable branch
# Outputs      stdout: only the MCP JSON-RPC stream (or the --dry-run plan); refusals go to stderr.
#              Exit: 0 ok / 2 usage / 3 project or index not found / 4 lumen binary missing.
#              A held Lumen writer lock (index or clean) on the project never makes it exit: it waits
#              up to LUMEN_MCP_WRITER_WAIT, then serves, with ONE stderr line saying which case happened.
#              --dry-run JSON also reports writer, writer_wait_s and writer_poll_s.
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
        -h|--help) sed -n '2,48p' "${BASH_SOURCE[0]}"; exit 0 ;;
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
indexed_roots() { # prints one absolute project root per line
    python3 - "$DATA" <<'PY' 2>/dev/null
import glob, os, sqlite3, sys
for p in sorted(glob.glob(os.path.join(sys.argv[1], "*", "index.db"))):
    try:
        c = sqlite3.connect("file:%s?mode=ro&immutable=1" % p, uri=True)
        for (root,) in c.execute("select path from projects"):
            if root:
                print(os.path.abspath(root))
        c.close()
    except Exception:
        continue
PY
}
ROOTS="$(indexed_roots)"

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
        if printf '%s\n' "$ROOTS" | grep -Fxq -- "$a"; then PROJECT="$a"; break; fi
    done
    unset cands c a sroot
    if [ -z "$PROJECT" ]; then
        die 3 "no Lumen-indexed project among candidates:$tried (run 'lumen index <dir>' for the project, or pass --project DIR; indexed roots: $(printf '%s' "$ROOTS" | tr '\n' ' '))"
    fi
fi
PROJECT="$(cd "$PROJECT" 2>/dev/null && pwd -P)" || die 3 "project directory not found: $PROJECT"
printf '%s\n' "$ROOTS" | grep -Fxq -- "$PROJECT" || die 3 "project is not indexed by Lumen: $PROJECT (run 'lumen index $PROJECT'; a server that serves an unindexed root answers every query with nothing, which reads as 'absent' — §11.4.273)"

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
# Root hash input: Lumen hashes the root string it was given (the git toplevel, else filepath.Abs,
# which keeps symlinks). The scan hashes the realpath AND every registered spelling that resolves
# to it (measured on this host: the served project's lock file name is sha256 of its `pwd -P` path).
# Known misses (source-derived, not measured): seeding a NEW collection from a donor takes
# <db>.seed.lock while the served DB does not exist yet (nothing to serve); another user's lumen
# writes its own XDG directory and is correctly ignored.
# If /proc/locks cannot be read, the writer state is "unknown": one stderr line, serve at once.
# Prior behaviour was exit 5 (refuse) — an MCP client then saw CONNECTION_CLOSED for as long as any
# indexer ran. Now: wait up to LUMEN_MCP_WRITER_WAIT seconds, then serve, ALWAYS with one stderr line.
# The default wait (2 s) is shorter than OpenCode's MCP request timeout (5000 ms, its config schema
# default); the Claude Code and Pi start-up timeouts are UNKNOWN. Agents never see this stderr line;
# what they see is Lumen's own `stale_warning` in tool output while the lock is held.
find_writers() { # prints "<pid> <lock file>" per exclusive holder; exit 3 when /proc/locks is unreadable
    python3 -I - "$DATA" "$PROJECT" "${LUMEN_MCP_PROC_LOCKS:-/proc/locks}" <<'PY'
import glob, hashlib, os, sqlite3, sys
data, project, proc_locks = sys.argv[1], sys.argv[2], sys.argv[3]
dirs = sorted(glob.glob(os.path.join(data, "*", "")))
registered = {}  # collection dir -> registered root strings
for d in dirs:
    try:
        c = sqlite3.connect("file:%s?mode=ro&immutable=1" % os.path.join(d, "index.db"), uri=True)
        registered[d] = [r for (r,) in c.execute("select path from projects") if r]
        c.close()
    except Exception:
        registered[d] = []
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
keys = {}
for path in targets:
    try:
        st = os.stat(path)
    except OSError:
        continue
    keys["%02x:%02x:%d" % (os.major(st.st_dev), os.minor(st.st_dev), st.st_ino)] = path
if not keys:
    sys.exit(0)
try:
    with open(proc_locks) as fh:
        lines = fh.read().splitlines()
except OSError:
    sys.exit(3)
for line in lines:
    f = line.split()
    if len(f) < 6 or f[1] == "->":  # a blocked waiter holds nothing
        continue
    if f[3] == "WRITE" and f[5] in keys:
        print("%s %s" % (f[4], keys[f[5]]))
PY
}
_secs() { # $1 value, $2 min, $3 max: a plain base-10 whole number (no sign, no leading zero), in range
    case "$1" in 0) ;; [1-9]|[1-9][0-9]|[1-9][0-9][0-9]|[1-9][0-9][0-9][0-9]) ;; *) return 1 ;; esac
    [ $((10#$1)) -ge "$2" ] && [ $((10#$1)) -le "$3" ]
}
WAIT_S="${LUMEN_MCP_WRITER_WAIT:-2}"; POLL_S="${LUMEN_MCP_WRITER_POLL:-1}"
_secs "$WAIT_S" 0 3600 || die 2 "LUMEN_MCP_WRITER_WAIT must be a whole number of seconds 0..3600 without leading zeros, got '$WAIT_S'"
_secs "$POLL_S" 1 60 || die 2 "LUMEN_MCP_WRITER_POLL must be a whole number of seconds 1..60 without leading zeros, got '$POLL_S'"
scan() { WRITERS="$(find_writers)"; SCAN_RC=$?; }
SLEEP_PID=""
_on_signal() { [ -n "$SLEEP_PID" ] && kill "$SLEEP_PID" 2>/dev/null; exit "$1"; }
trap '_on_signal 143' TERM; trap '_on_signal 130' INT
scan
WRITER_STATE="none"
if [ "$SCAN_RC" -ne 0 ]; then
    WRITER_STATE="unknown"
    echo "lumen_mcp: cannot read /proc/locks (scan exit $SCAN_RC); serving $PROJECT without checking for a running 'lumen index' writer" >&2
elif [ -n "$WRITERS" ]; then
    wpid="${WRITERS%%[ ]*}"
    if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" = "1" ]; then
        WRITER_STATE="bypass"
        echo "lumen_mcp: LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1: serving now while pid $wpid holds Lumen's writer lock for $PROJECT; results may be partial" >&2
    else
        t0=$SECONDS
        while [ -n "$WRITERS" ] && [ "$SCAN_RC" -eq 0 ] && [ $((SECONDS - t0)) -lt "$WAIT_S" ]; do
            left=$((WAIT_S - (SECONDS - t0))); [ "$left" -lt "$POLL_S" ] && step="$left" || step="$POLL_S"
            sleep "$step" & SLEEP_PID=$!; wait "$SLEEP_PID"; SLEEP_PID=""
            scan
        done
        waited=$((SECONDS - t0))
        if [ "$SCAN_RC" -ne 0 ]; then
            WRITER_STATE="unknown"
            echo "lumen_mcp: waited ${waited}s for pid $wpid, then could not read /proc/locks (scan exit $SCAN_RC); serving $PROJECT anyway — the index may be partial" >&2
        elif [ -n "$WRITERS" ]; then
            WRITER_STATE="alive"
            wpid="${WRITERS%%[ ]*}"
            echo "lumen_mcp: WARNING: pid $wpid still holds Lumen's writer lock for $PROJECT after ${waited}s (LUMEN_MCP_WRITER_WAIT=$WAIT_S); serving anyway — the index is partial or being rewritten, so a 'not found' may be false" >&2
        else
            WRITER_STATE="finished"
            echo "lumen_mcp: waited ${waited}s; the writer (pid $wpid) finished and released Lumen's writer lock for $PROJECT; serving the rewritten index" >&2
        fi
    fi
fi
trap - TERM INT

if [ "$DRY" -eq 1 ]; then
    printf '{"ok": true, "project": "%s", "lumen": "%s", "data_home": "%s", "writer": "%s", "writer_wait_s": %d, "writer_poll_s": %d}\n' "$PROJECT" "$LUMEN_BIN" "$DATA" "$WRITER_STATE" "$((10#$WAIT_S))" "$((10#$POLL_S))"
    echo "EXEC $LUMEN_BIN stdio (cwd $PROJECT)"
    exit 0
fi
cd "$PROJECT" || die 3 "cannot enter $PROJECT"
exec "$LUMEN_BIN" stdio
