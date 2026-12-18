#!/usr/bin/env bash
# ============================================================================
# codegraph_mcp.sh — the ONLY sanctioned entry point for a CodeGraph MCP server
# ============================================================================
# Purpose      Start a READ-ONLY CodeGraph MCP server for one project so any agent/subagent can
#              query the index without any chance of mutating it. Stock `codegraph serve --mcp`
#              is NOT read-only (startup catch-up sync, heal-on-open DDL, 2-minute stale-lock
#              theft, detached daemon) — see runner_patches/mcpro1.py. This wrapper therefore:
#                1. serves ONLY via the mcpro1 runner (built/verified from a receipt), never the
#                   `codegraph` found on PATH and never any other runner;
#                2. refuses to start while a LIVE WRITER exists on the project's database — decided
#                   by REAL evidence (a process holding codegraph.db open for writing, or the
#                   lock file's PID alive with a codegraph command line read from /proc), never by
#                   lock-file age (§11.4.201: a lock older than 2 min is not proof of a dead writer);
#                3. pins the environment (no daemon/watcher/update-check/telemetry/prompt-hook, query
#                   pool off, the full 8-tool set exposed) and execs the server (stdout = MCP channel);
#                4. passes `--no-watch` ON THE ARGV it execs (SERVE_FLAGS, one definition shared by the
#                   exec and the --dry-run plan). The env pin alone is not the proof: the argv is what a
#                   /proc/<pid>/cmdline readback can verify, and it is the flag the upstream CLI documents
#                   for exactly this (no file watcher => no auto-sync => no write). A caller that declares
#                   `args=[serve,--mcp,--no-watch]` is accepted too (idempotent, never doubled).
# Usage        codegraph_mcp.sh [--project DIR] [--dry-run] [serve] [--mcp] [--no-watch]
#                --project DIR   project root holding .codegraph/codegraph.db. Omit it and the wrapper
#                                resolves the root CLIENT-AGNOSTICALLY, never guessing from cwd: first of
#                                $CODEGRAPH_MCP_PROJECT, $CLAUDE_PROJECT_DIR, the superproject root, this
#                                wrapper's own git toplevel, its own two-levels-up parent, $PWD that OWNS
#                                a .codegraph/codegraph.db wins; when none does, the refusal lists every
#                                candidate tried (a wrong-cwd launch is diagnosable in one step).
#                --dry-run       do every check, print one JSON verdict line + the ENV/EXEC plan, do NOT exec
#              `serve --mcp` are accepted (so an MCP client may declare  command=codegraph_mcp.sh args=[serve,--mcp]);
#              any other argument (index/sync/init/...) is refused (exit 2).
# Inputs       HELIX_CODEGRAPH_RUNNER_DIR  runner cache (builder default: ~/.cache/helix/codegraph_runner)
#              HELIX_CODEGRAPH_SRC         pristine package to build the runner from (default: the installed one)
#              HELIX_CODEGRAPH_MCP_RUNNER  pin an explicit runner bin (its receipt is STILL verified: must be exactly mcpro1)
# Outputs      stdout: only the MCP JSON-RPC stream (or the --dry-run plan); refusals go to stderr.
#              Exit: 0 ok / 2 usage / 3 no index / 4 live writer / 5 runner missing or not a valid mcpro1 runner
#              The exec'd argv is ALWAYS `<runner> serve --mcp --no-watch` (SERVE_FLAGS) — asserted by
#              tests/test_codegraph_mcp.sh W11 and by the CM-CODEGRAPH-MCP-REGISTRATION-READONLY gate.
# Side effects builds the mcpro1 runner into the runner cache the first time (never touches the project);
#              NEVER writes inside the project's .codegraph/.
# Dependencies bash, python3, a codegraph 1.6.x package (only to BUILD the runner)
# Cross-refs   fk_index_patch.py --patches mcpro1, runner_patches/mcpro1.py, codegraph_mcp_preflight.sh,
#              tests/test_codegraph_mcp.sh, constitution §11.4.201 / §11.4.196(D) / §11.4.273
# ============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
die() { local rc="$1"; shift; echo "codegraph_mcp: $*" >&2; exit "$rc"; }   # never write to stdout: it is the MCP channel

PROJECT="${CODEGRAPH_MCP_PROJECT:-}"; DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --project) [ $# -ge 2 ] || die 2 "--project needs a directory"; PROJECT="$2"; shift 2 ;;
        --project=*) PROJECT="${1#--project=}"; shift ;;
        --dry-run) DRY=1; shift ;;
        serve|--mcp|--no-watch) shift ;;   # a client may forward the read-only flags; they are already always on (SERVE_FLAGS)
        -h|--help) sed -n '2,32p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) die 2 "refusing '$1': this entry point only serves MCP read-only (index/sync/init/uninit belong to the writer runner)" ;;
    esac
done
# ---- project resolution: CLIENT-AGNOSTIC, NEVER A GUESS FROM CWD (§11.4.6) -----------------------
# An MCP client may launch a stdio server from ANY cwd (Claude Code, Pi, OpenCode and Codex each differ,
# and a subagent may run from a subdirectory). Resolution order, first candidate that OWNS an index wins:
#   1. --project DIR / $CODEGRAPH_MCP_PROJECT (explicit always wins)
#   2. $CLAUDE_PROJECT_DIR (Claude Code's own declaration)
#   3. the superproject root (this wrapper is inherited inside <project>/constitution/)
#   4. the git toplevel of this wrapper's own location
#   5. this wrapper's own two-levels-up parent (no git available)
#   6. $PWD (last resort, same meaning as before)
# A candidate is only accepted when it holds .codegraph/codegraph.db; when NO candidate does, the
# refusal names every candidate it tried, so a wrong-cwd launch is diagnosable in one step.
if [ -z "$PROJECT" ]; then
    _root_of() { # toplevel-or-superproject of a directory, empty when git cannot say
        local d="$1" sp tl
        sp="$(git -C "$d" rev-parse --show-superproject-working-tree 2>/dev/null)"
        if [ -n "$sp" ]; then printf '%s' "$sp"; return 0; fi
        tl="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null)"
        printf '%s' "$tl"
    }
    _cands=()
    [ -n "${CLAUDE_PROJECT_DIR:-}" ] && _cands+=("$CLAUDE_PROJECT_DIR")
    _sroot="$(_root_of "$HERE")"; [ -n "$_sroot" ] && _cands+=("$_sroot")
    _cands+=("$HERE/../.." "$PWD")
    _tried=""
    for _c in "${_cands[@]}"; do
        _abs="$(cd "$_c" 2>/dev/null && pwd -P)" || continue
        _tried="$_tried $_abs"
        if [ -f "$_abs/.codegraph/codegraph.db" ]; then PROJECT="$_abs"; break; fi
    done
    unset _cands _c _abs _sroot
    [ -n "$PROJECT" ] || die 3 "no CodeGraph index found in any candidate root:$_tried (pass --project DIR; the read-only server never creates an index)"
fi
PROJECT="$(cd "$PROJECT" 2>/dev/null && pwd -P)" || die 3 "project directory not found"
DB="$PROJECT/.codegraph/codegraph.db"
[ -f "$DB" ] || die 3 "no CodeGraph index at $DB (the read-only server never creates one)"

# ---- runner: mcpro1 only, receipt-verified, never the PATH stock binary --------------------------
ERRF="$(mktemp "${TMPDIR:-/tmp}/cg_mcp_err.XXXXXX")"; trap 'rm -f "$ERRF"' EXIT
if [ -n "${HELIX_CODEGRAPH_MCP_RUNNER:-}" ]; then
    RUNNER="$HELIX_CODEGRAPH_MCP_RUNNER"
else
    BARGS=(--patches mcpro1 --print-bin); [ -n "${HELIX_CODEGRAPH_SRC:-}" ] && BARGS+=(--src "$HELIX_CODEGRAPH_SRC")
    RUNNER="$(python3 "$HERE/fk_index_patch.py" "${BARGS[@]}" 2>"$ERRF")" || die 5 "cannot provide the read-only runner (no fallback to the PATH codegraph): $(head -c 300 "$ERRF" | tr '\n' ' ')"
fi
[ -x "$RUNNER" ] || die 5 "runner not executable: $RUNNER"
RDIR="$(cd "$(dirname "$RUNNER")/.." 2>/dev/null && pwd -P)" || die 5 "runner directory unresolvable: $RUNNER"
RKEY="$(python3 - "$RDIR" 2>"$ERRF" <<'PY'
import hashlib, json, os, sys
d = sys.argv[1]
rc = json.load(open(os.path.join(d, "RUNNER_RECEIPT.json")))
assert rc.get("patch_set") == ["mcpro1"], "patch_set is %r, not exactly ['mcpro1']" % (rc.get("patch_set"),)
assert str(rc.get("runner_key", "")).endswith("-mcpro1"), "runner_key %r" % (rc.get("runner_key"),)
for rel in ("lib/dist/db/index.js", "lib/dist/utils.js", "lib/dist/mcp/engine.js", "lib/dist/mcp/index.js", "lib/dist/bin/codegraph.js"):
    assert "helix-mcpro1" in open(os.path.join(d, rel), encoding="utf-8").read(), "%s lacks the mcpro1 marker" % rel
sha = hashlib.sha256(open(os.path.join(d, "lib/dist/db/index.js"), "rb").read()).hexdigest()
assert sha == rc.get("patched_dbjs_sha256"), "db/index.js changed since the receipt was written"
print(rc["runner_key"])
PY
)" || die 5 "runner $RDIR is not a valid mcpro1 (read-only) runner: $(head -c 300 "$ERRF" | tr '\n' ' ')"

# ---- live-writer detection: REAL evidence, not lock age ------------------------------------------
WRITERS="$(python3 - "$DB" "$PROJECT/.codegraph/codegraph.lock" 2>"$ERRF" <<'PY'
import json, os, sys
db, lock = sys.argv[1], sys.argv[2]
rdb = os.path.realpath(db)
targets = {rdb}                        # ONLY the main file: SQLite opens -wal/-shm O_RDWR even for a read-only connection (MEASURED: a live RO MCP session showed rw fds on them), so those are NOT writer signals
me = {os.getpid(), os.getppid()}
def cmd(pid):
    try:
        return open("/proc/%d/cmdline" % pid, "rb").read().replace(b"\0", b" ").decode("utf-8", "replace").strip()
    except OSError:
        return None
out = []
for name in os.listdir("/proc"):
    if not name.isdigit() or int(name) in me:
        continue
    pid = int(name); fddir = "/proc/%d/fd" % pid
    try:
        fds = os.listdir(fddir)
    except OSError:
        continue
    for fd in fds:
        try:
            tgt = os.readlink("%s/%s" % (fddir, fd))
        except OSError:
            continue
        if tgt not in targets:
            continue
        try:
            flags = int(open("/proc/%d/fdinfo/%s" % (pid, fd)).read().split("flags:")[1].split()[0], 8)
        except Exception:
            flags = None                # unreadable => conservative: treat as writable (§11.4.201(4))
        if flags is None or (flags & 3) != 0:
            out.append({"pid": pid, "why": "rw-fd" if flags is not None else "fd-flags-unreadable", "path": tgt, "cmd": (cmd(pid) or "")[:160]})
try:
    lp = int(open(lock).read().split()[0])
except Exception:
    lp = None
if lp and lp not in me and os.path.isdir("/proc/%d" % lp):
    c = cmd(lp)
    if c is None or "codegraph" in c.lower():   # alive AND (codegraph-ish OR unreadable => conservative); a recycled non-codegraph PID is not a writer
        out.append({"pid": lp, "why": "lock-holder-alive", "path": lock, "cmd": (c or "<unreadable>")[:160]})
print(json.dumps(out))
PY
)" || die 4 "cannot determine whether a writer is live (refusing conservatively): $(head -c 300 "$ERRF" | tr '\n' ' ')"
if [ "$WRITERS" != "[]" ]; then
    die 4 "REFUSING to start: live writer on $DB — $(printf '%s' "$WRITERS" | head -c 400)  (retry after it finishes; a lock's age is never treated as proof it is dead)"
fi

# ---- pinned environment + exec -------------------------------------------------------------------
# The ONE definition of the server argv. Both the --dry-run plan (so a test/operator can read the exact
# argv without starting a server) and the exec below consume this array, so "the argv contains --no-watch"
# is true by construction and cannot drift between what is printed and what is run.
SERVE_FLAGS=(serve --mcp --no-watch)
declare -a PINNED=(
    CODEGRAPH_NO_DAEMON=1 CODEGRAPH_NO_WATCH=1 CODEGRAPH_NO_UPDATE_CHECK=1 DO_NOT_TRACK=1 CODEGRAPH_TELEMETRY=0
    CODEGRAPH_NO_PROMPT_HOOK=1 CODEGRAPH_QUERY_POOL_SIZE=0
    CODEGRAPH_MCP_TOOLS=explore,node,search,callers,callees,impact,files,status
    # The vendor's own self-kill watchdog ("Main thread unresponsive for ~60s — killing the wedged
    # process") fires on an IDLE server whenever the HOST is loaded, SIGKILLing a perfectly healthy
    # permanently-registered MCP server (measured 2026-12-05 on a load-29 host: exit 137 mid-session,
    # opencode reported "Connection closed"). A registration that outlives the session must never be
    # killed by our own tooling for being idle, so the watchdog is pinned OFF here — the same
    # discipline that already pins the watcher, the daemon and the update check.
    CODEGRAPH_NO_WATCHDOG=1
)
if [ "$DRY" -eq 1 ]; then
    printf '{"ok": true, "project": "%s", "runner": "%s", "runner_key": "%s", "writers": []}\n' "$PROJECT" "$RUNNER" "$RKEY"
    for kv in "${PINNED[@]}"; do echo "ENV $kv"; done
    echo "EXEC $RUNNER ${SERVE_FLAGS[*]} (cwd $PROJECT)"
    exit 0
fi
for kv in "${PINNED[@]}"; do export "$kv"; done
cd "$PROJECT" || die 3 "cannot enter $PROJECT"
exec "$RUNNER" "${SERVE_FLAGS[@]}"
