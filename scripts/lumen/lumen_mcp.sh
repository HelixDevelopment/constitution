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
#              LUMEN_BIN           lumen binary (default: the plugin-cache copy with the highest VERSION,
#                                  compared on the version directory name, never on the whole path;
#                                  else the first `lumen` on PATH that carries ory/lumen's Go build
#                                  info, because a different program named `lumen` exists on real hosts)
#              XDG_DATA_HOME       honoured unchanged, so the index used is exactly the caller's
# Outputs      stdout: only the MCP JSON-RPC stream (or the --dry-run plan); refusals go to stderr.
#              Exit: 0 ok / 2 usage / 3 project or index not found / 4 lumen binary OR the sibling
#              lumen_stdio_eof_wrapper.sh missing or not executable (checked by --dry-run too) / 5 a
#              live `lumen index` writer is running on the same index (refused, §11.4.80(5) spirit).
#              Serving is delegated by `exec` to lumen_stdio_eof_wrapper.sh, so after the exec the
#              exit status is the wrapper's (lumen's own status; 0 for the mapped "request accepted,
#              response dropped, then EOF" shutdown; 4 binary problem; 6 wrapper scratch failure).
#              NOTE exit 5 here means a live-writer refusal ONLY; the wrapper never exits 5.
# Side effects while serving, the wrapper briefly creates a 0700 scratch dir under $TMPDIR
#              (capture file + fifo, unlinked and removed within milliseconds) and runs a `tee`
#              helper next to lumen. `lumen stdio` only reads (its own EnsureFresh is the query
#              path's behaviour, identical to any `lumen search`); this script never runs `lumen index`.
# Dependencies bash, python3, sqlite3-free (python3 stdlib only), the lumen binary.
# Cross-refs   scripts/lumen/lumen_verify.sh (golden-query verification), scripts/lumen/gen_lumenignore.py
#              (scope generator), Constitution §11.4.275, §11.4.78(7) (one mechanism, by reference).
#
# Classification: universal (§11.4.17). Tests: scripts/lumen/tests/test_lumen_mcp.sh.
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
        -h|--help) sed -n '2,39p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) die 2 "refusing '$1': this entry point only serves MCP (indexing belongs to the operator's `lumen index`)" ;;
    esac
done

# ---- lumen binary: plugin-cache copy with the highest version, else an ory/lumen on PATH ----------
newest_plugin_bin() { # sort on the VERSION directory name: sorting whole paths ranks .claude-b/0.0.42 over .claude-a/0.0.50
    local p v
    for p in "$HOME"/.claude*/plugins/cache/claude-plugins-official/lumen/*/bin/lumen-linux-amd64; do
        [ -e "$p" ] || continue; v="${p%/bin/lumen-linux-amd64}"; printf '%s\t%s\n' "${v##*/}" "$p"
    done | sort -t$'\t' -k1,1V | tail -1 | cut -f2-   # PLUGIN-PICK
}
path_ory_lumen() { # first `lumen` on PATH that carries ory/lumen's Go build info (module path line)
    local c mark; mark="$(printf 'path\tgithub.com/ory/lumen')"
    while IFS= read -r c; do
        [ -f "$c" ] && LC_ALL=C grep -aqF -- "$mark" "$c" 2>/dev/null && { printf '%s\n' "$c"; return 0; }
    done < <(type -ap lumen 2>/dev/null)
    return 1
}
[ -n "${LUMEN_BIN:-}" ] || LUMEN_BIN="$(newest_plugin_bin)"
[ -n "${LUMEN_BIN:-}" ] || LUMEN_BIN="$(path_ory_lumen)"
[ -n "${LUMEN_BIN:-}" ] || die 4 "no lumen binary (install the lumen plugin, put ory/lumen on PATH, or set LUMEN_BIN)"
[ -f "$LUMEN_BIN" ] && [ -x "$LUMEN_BIN" ] || die 4 "lumen binary is not an executable regular file: $LUMEN_BIN"
[ -f "$HERE/lumen_stdio_eof_wrapper.sh" ] && [ -x "$HERE/lumen_stdio_eof_wrapper.sh" ] || die 4 "serve wrapper missing or not executable: $HERE/lumen_stdio_eof_wrapper.sh"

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

# ---- refuse while a live `lumen index` writer targets the SAME index collection (§11.4.80(5) spirit)
# MEASURED (§11.4.201(1)): one lumen index.db can hold SEVERAL project roots (a parent, a subdirectory
# and a scratch clone all landed in one collection here), so a prefix match on the path is a
# FALSE-POSITIVE refusal that would block a legitimate serve. The criterion is therefore the shared
# COLLECTION database, resolved from lumen's own registry — never a string prefix of the path.
WRITERS="$(python3 - "$DATA" "$PROJECT" <<'PY'
import glob, os, sqlite3, sys
data, project = sys.argv[1], sys.argv[2]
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
for pid in os.listdir("/proc"):
    if not pid.isdigit():
        continue
    try:
        raw = open("/proc/%s/cmdline" % pid, "rb").read().split(b"\0")
    except OSError:
        continue
    args = [a.decode("utf-8", "replace") for a in raw if a]
    # Locate the lumen word ANYWHERE in argv: a real lumen is argv[0], but a script-wrapped launcher
    # (`#!/usr/bin/env bash` -> cmdline becomes "env bash <path>/lumen index <dir>") puts it later, and
    # a detector that only reads argv[0] would miss those writers entirely (§11.4.273: the instrument
    # must see the shape it claims to see).
    i = next((k for k, a in enumerate(args) if os.path.basename(a).split("-")[0] == "lumen"), None)
    if i is None or len(args) < i + 3 or args[i + 1] != "index":
        continue
    if os.path.realpath(os.path.abspath(args[i + 2])) != project:
        continue
    print("%s %s" % (pid, " ".join(args)[:150]))
PY
)"
WRITERS="$(printf '%s' "$WRITERS" | grep -v "^$" || true)"
if [ -n "$WRITERS" ] && [ "${LUMEN_MCP_ALLOW_CONCURRENT_INDEX:-0}" != "1" ]; then
    die 5 "REFUSING to serve while a live 'lumen index' writer targets the same collection as $PROJECT (queries during a bulk index see a partial corpus): $(printf '%s' "$WRITERS" | head -1 | cut -c1-160)"
fi

if [ "$DRY" -eq 1 ]; then
    printf '{"ok": true, "project": "%s", "lumen": "%s", "data_home": "%s"}\n' "$PROJECT" "$LUMEN_BIN" "$DATA"
    echo "EXEC $HERE/lumen_stdio_eof_wrapper.sh -> $LUMEN_BIN stdio (cwd $PROJECT)"
    exit 0
fi
cd "$PROJECT" || die 3 "cannot enter $PROJECT"
# the wrapper maps lumen v0.0.42's "request accepted, response dropped, then EOF" exit 1 to 0 and
# forwards signals; it must use the SAME binary resolved above, so LUMEN_BIN is exported.
export LUMEN_BIN
exec "$HERE/lumen_stdio_eof_wrapper.sh"
