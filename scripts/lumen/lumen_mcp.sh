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
#              LUMEN_MCP_WRITER_WAIT  seconds to wait for a live `lumen index` writer on the same
#                                  project before serving anyway (whole number >= 0, default 120)
#              LUMEN_MCP_WRITER_POLL  seconds between writer checks while waiting (>= 1, default 2)
#              LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1  do not wait at all (still prints the notice)
# Outputs      stdout: only the MCP JSON-RPC stream (or the --dry-run plan); refusals go to stderr.
#              Exit: 0 ok / 2 usage / 3 project or index not found / 4 lumen binary missing.
#              A live `lumen index` writer on the same project never makes it exit: it waits up to
#              LUMEN_MCP_WRITER_WAIT, then serves, with ONE stderr line saying which case happened.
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
        -h|--help) sed -n '2,44p' "${BASH_SOURCE[0]}"; exit 0 ;;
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

# ---- wait (bounded) while a live `lumen index` writer targets the SAME index collection ---------
# MEASURED (§11.4.201(1)): one lumen index.db can hold SEVERAL project roots (a parent, a subdirectory
# and a scratch clone all landed in one collection here), so a prefix match on the path is a
# FALSE-POSITIVE that would block a legitimate serve. The criterion is therefore the shared
# COLLECTION database, resolved from lumen's own registry — never a string prefix of the path.
# A process counts as a writer only when ALL hold (§11.4.201, the REAL condition, not an argv shape):
#   (1) its argv holds a word whose basename starts with `lumen`, followed by `index` and a root that,
#       resolved against the WRITER's own cwd (/proc/<pid>/cwd), is this project (checked only when
#       the project is registered in some collection);
#   (2) /proc/<pid>/exe resolves to a lumen binary: basename starting with `lumen`, or the same file
#       as $LUMEN_BIN. A python/grep/editor process that merely QUOTES `lumen index <root>` has an exe
#       of python/grep/editor and is NOT a writer (measured false positive, the exit-5 race report).
#       An exe or cwd that cannot be read (another user's or a non-dumpable process) is counted as a
#       writer — the conservative default of §11.4.201(4): at worst it costs the bounded wait.
# Prior behaviour was exit 5 (refuse) — an MCP client then saw CONNECTION_CLOSED for as long as any
# indexer ran. Now: wait up to LUMEN_MCP_WRITER_WAIT seconds, then serve, ALWAYS with one stderr line.
find_writers() { # prints "<pid> <argv...>" per writer, nothing when none
    python3 - "$DATA" "$PROJECT" "$LUMEN_BIN" <<'PY'
import errno, glob, os, sqlite3, sys
data, project, lumen_bin = sys.argv[1], sys.argv[2], sys.argv[3]
mine = set()
for p in sorted(glob.glob(os.path.join(data, "*", "index.db"))):
    try:
        c = sqlite3.connect("file:%s?mode=ro&immutable=1" % p, uri=True)
        roots = {os.path.abspath(r) for (r,) in c.execute("select path from projects") if r}
        c.close()
    except Exception:
        continue
    if project in roots:
        mine.add(os.path.realpath(p))
if not mine:
    sys.exit(0)
try:
    lumen_real = os.path.realpath(lumen_bin)
except OSError:
    lumen_real = None
me = {os.getpid(), os.getppid()}

def link(pid, name):
    """('ok', target) | ('gone', None) | ('unreadable', None)"""
    try:
        t = os.readlink("/proc/%s/%s" % (pid, name))
        if t.endswith(" (deleted)"):
            t = t[: -len(" (deleted)")]
        return "ok", t
    except OSError as e:
        if e.errno == errno.ENOENT and not os.path.exists("/proc/%s" % pid):
            return "gone", None
        return "unreadable", None

for pid in os.listdir("/proc"):
    if not pid.isdigit() or int(pid) in me:
        continue
    try:
        raw = open("/proc/%s/cmdline" % pid, "rb").read().split(b"\0")
    except OSError:
        continue
    args = [a.decode("utf-8", "replace") for a in raw if a]
    # Locate the lumen word ANYWHERE in argv: a script-wrapped launcher puts it after the interpreter.
    i = next((k for k, a in enumerate(args) if os.path.basename(a).split("-")[0] == "lumen"), None)
    if i is None or len(args) < i + 3 or args[i + 1] != "index":
        continue
    root = args[i + 2]
    if not os.path.isabs(root):
        st, cwd = link(pid, "cwd")
        if st == "gone":
            continue
        if st == "unreadable":
            cand = None  # cannot resolve: conservative, keep it as a writer below
        else:
            cand = os.path.realpath(os.path.join(cwd, root))
    else:
        cand = os.path.realpath(root)
    if cand is not None and cand != project:
        continue
    st, exe = link(pid, "exe")
    if st == "gone":
        continue
    if st == "ok":
        is_lumen = os.path.basename(exe).split("-")[0] == "lumen" or (
            lumen_real is not None and os.path.realpath(exe) == lumen_real)
        if not is_lumen:
            continue
    print("%s %s" % (pid, " ".join(args)[:150]))
PY
}
_nonneg_int() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }
WAIT_S="${LUMEN_MCP_WRITER_WAIT:-120}"; POLL_S="${LUMEN_MCP_WRITER_POLL:-2}"
_nonneg_int "$WAIT_S" || die 2 "LUMEN_MCP_WRITER_WAIT must be a whole number of seconds >= 0, got '$WAIT_S'"
{ _nonneg_int "$POLL_S" && [ "$POLL_S" -ge 1 ]; } || die 2 "LUMEN_MCP_WRITER_POLL must be a whole number of seconds >= 1, got '$POLL_S'"
WRITERS="$(find_writers | grep -v '^$' || true)"
WRITER_STATE="none"
if [ -n "$WRITERS" ]; then
    first="$(printf '%s' "$WRITERS" | head -1)"; wpid="${first%% *}"
    if [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" = "1" ]; then
        WRITER_STATE="bypass"
        echo "lumen_mcp: LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1: serving now while 'lumen index' writer pid $wpid rewrites the index of $PROJECT; results may be partial" >&2
    else
        t0=$SECONDS
        while [ -n "$WRITERS" ] && [ $((SECONDS - t0)) -lt "$WAIT_S" ]; do
            left=$((WAIT_S - (SECONDS - t0))); [ "$left" -lt "$POLL_S" ] && step="$left" || step="$POLL_S"
            sleep "$step"
            WRITERS="$(find_writers | grep -v '^$' || true)"
        done
        waited=$((SECONDS - t0))
        if [ -n "$WRITERS" ]; then
            WRITER_STATE="alive"
            first="$(printf '%s' "$WRITERS" | head -1)"; wpid="${first%% *}"
            echo "lumen_mcp: WARNING: 'lumen index' writer pid $wpid still running after ${waited}s (LUMEN_MCP_WRITER_WAIT=$WAIT_S); serving $PROJECT anyway — the index is partial or being rewritten, so a 'not found' may be false" >&2
        else
            WRITER_STATE="finished"
            echo "lumen_mcp: waited ${waited}s; the 'lumen index' writer (pid $wpid) on $PROJECT finished; serving the rewritten index" >&2
        fi
    fi
fi

if [ "$DRY" -eq 1 ]; then
    printf '{"ok": true, "project": "%s", "lumen": "%s", "data_home": "%s", "writer": "%s"}\n' "$PROJECT" "$LUMEN_BIN" "$DATA" "$WRITER_STATE"
    echo "EXEC $LUMEN_BIN stdio (cwd $PROJECT)"
    exit 0
fi
cd "$PROJECT" || die 3 "cannot enter $PROJECT"
exec "$LUMEN_BIN" stdio
