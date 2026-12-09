#!/usr/bin/env bash
# test_deepwiki_hook_wiring.sh — proves the DeepWiki badge sync is actually WIRED (§11.4.196(F): configured is not
# in use) and that the wiring is safe for a consumer: it runs the REAL scripts/post_update_hook.sh, in a throwaway
# constitution checkout that carries the REAL scripts/deepwiki engine, against a throwaway consumer project, with an
# in-process loopback fake of the DeepWiki MCP contract — no real network call is made anywhere.
#
# ── What it asserts (one line per case) ──────────────────────────────────
#   W1 indexed        · apply + fake INDEXED          -> the badge lands in README.md, hook exit 0, verdict=PASS
#   W2 not-indexed    · apply + fake NOT_INDEXED      -> NO badge, hook exit 0, verdict=SKIP reason=topology_unsupported
#   W3 cannot-determine · apply + unreachable endpoint -> NO badge, hook exit 0 (the outage never fails the hook),
#                                                         verdict=CANNOT-DETERMINE
#   W4 offline        · offline + a connection-counting listener -> ZERO connections, NO badge, hook exit 0
#   W5 offline control · dry-run + the SAME listener              -> >=1 connection (so W4's zero is evidence, not
#                                                                   blindness, §11.4.273/§11.4.201(7)(b))
#   W6 idempotency    · apply twice on an already-correct README -> byte-identical README, second verdict action=noop
#   W7 off mode       · off -> the engine is not run at all: no verdict line, no connection, hook exit 0
#   W8 engine absent  · a constitution copy without scripts/deepwiki -> honest SKIP, hook exit 0
#   W9 not a git repo · consumer root without .git -> CANNOT-DETERMINE, no README change, hook exit 0
#
# ── Usage ────────────────────────────────────────────────────────────────
#   bash tests/deepwiki/test_deepwiki_hook_wiring.sh
#     Exit 0 — every case holds · 1 — a case FAILED · 2 — environment error (not a verdict)
#   Env: DEEPWIKI_WIRING_HOOK_SRC=<path>  test a DIFFERENT post_update_hook.sh (the §1.1 mutation test uses this;
#                                         it is the only seam that lets a mutant reuse these assertions verbatim)
#        DEEPWIKI_WIRING_VERBOSE=1        echo each hook run's full output
#
# ── Inputs ───────────────────────────────────────────────────────────────
#   scripts/post_update_hook.sh (or $DEEPWIKI_WIRING_HOOK_SRC), scripts/deepwiki/ (the engine + its own verified
#   loopback fake `FakeMCP` in scripts/deepwiki/test_deepwiki.py, imported — never copied), git, python3, bash.
#
# ── Outputs ──────────────────────────────────────────────────────────────
#   One `PASS <case>` / `FAIL <case>: <why>` line per case on stdout, a final `RESULT:` line, and the per-case hook
#   logs under the run's temp dir (deleted on exit; set DEEPWIKI_WIRING_KEEP=1 to keep it for forensics).
#
# ── Side-effects ─────────────────────────────────────────────────────────
#   Writes only inside a `mktemp -d` temp dir (deleted on exit). Binds two ephemeral loopback ports for the fakes.
#   Never touches this repository, the real README.md, or the real DeepWiki service.
#
# ── Dependencies ─────────────────────────────────────────────────────────
#   bash 4.4+, git, python3 >= 3.10 (stdlib only), coreutils (sha256sum, timeout — timeout is optional).
#
# ── Cross-references ─────────────────────────────────────────────────────
#   scripts/post_update_hook.sh (STEP 5d), scripts/deepwiki/deepwiki.sh, scripts/deepwiki/deepwiki.py,
#   scripts/deepwiki/test_deepwiki.py (FakeMCP), docs/guides/deepwiki_badge.md, docs/scripts/post_update_hook.md,
#   docs/scripts/test_deepwiki_hook_wiring.md, §11.4.6, §11.4.28, §11.4.177, §11.4.196(F), §11.4.201(7), §11.4.273
# Classification: universal (§11.4.17) — no project literal.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
# git-env-hermetic: a caller's repository-locating git variables would redirect every `git -C` below.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
unset _ge_v

here="$(cd -P "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
hook_src="${DEEPWIKI_WIRING_HOOK_SRC:-$here/scripts/post_update_hook.sh}"
engine_dir="$here/scripts/deepwiki"
verbose="${DEEPWIKI_WIRING_VERBOSE:-0}"

[ -r "$hook_src" ] || { echo "env: post_update_hook.sh not readable: $hook_src" >&2; exit 2; }
[ -f "$engine_dir/deepwiki.sh" ] && [ -f "$engine_dir/test_deepwiki.py" ] \
    || { echo "env: scripts/deepwiki/ is incomplete under $here (need deepwiki.sh + test_deepwiki.py)" >&2; exit 2; }
command -v git >/dev/null 2>&1 || { echo "env: git not found" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "env: python3 not found" >&2; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "env: sha256sum not found" >&2; exit 2; }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/deepwiki_wiring.XXXXXX")" || { echo "env: mktemp failed" >&2; exit 2; }
cleanup() {
    [ -n "${SRV_PID:-}" ] && kill "$SRV_PID" 2>/dev/null
    [ -n "${CNT_PID:-}" ] && kill "$CNT_PID" 2>/dev/null
    if [ "${DEEPWIKI_WIRING_KEEP:-0}" = 1 ]; then echo "keeping $tmp" >&2; else rm -rf -- "${tmp:?must be non-empty}"; fi
}
trap cleanup EXIT
SRV_PID=""
CNT_PID=""

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_NOSYSTEM=1 HOME="$tmp/home"
mkdir -p "$HOME"

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$*"; }
# bad <case>: report, and print the RESOLVED EVIDENCE of the run that failed (§11.4.201: every refusal shows what it
# saw). Without it an intermittent failure is a shrug; with it the next occurrence names its own cause.
bad() {
    fail=$((fail + 1)); printf 'FAIL %s\n' "$*"
    if [ -f "$tmp/last.out" ]; then
        printf '     --- last hook run (stdout, tail) ---\n'
        tail -n 8 "$tmp/last.out" | sed 's/^/     /'
    fi
    if [ -s "$tmp/last.err" ]; then
        printf '     --- last hook run (stderr, tail) ---\n'
        tail -n 8 "$tmp/last.err" | sed 's/^/     /'
    fi
}

# ── fixture helpers ───────────────────────────────────────────────────────────────────────────────────────────────
# mk_const <dir> [--no-engine]: a throwaway CONSTITUTION checkout carrying the hook under test and the REAL engine.
mk_const() {
    local c="$1" skip_engine="${2:-}"
    mkdir -p "$c/scripts"
    cp -- "$hook_src" "$c/scripts/post_update_hook.sh"
    printf '# stub constitution for the deepwiki hook-wiring test\n' >"$c/Constitution.md"
    if [ "$skip_engine" != "--no-engine" ]; then
        mkdir -p "$c/scripts/deepwiki"
        cp -- "$engine_dir"/*.sh "$engine_dir"/*.py "$engine_dir"/*.example "$c/scripts/deepwiki/" 2>/dev/null || :
    fi
    git -C "$c" init -q
    git -C "$c" add -A
    git -C "$c" commit -q -m fixture
    git -C "$c" commit -q --allow-empty -m 'second fixture commit (so HEAD~1 exists)'
    printf '%s\n' "$c"
}

# mk_proj <dir> [--no-git]: a throwaway CONSUMER project with an H1 README and a github origin remote.
mk_proj() {
    local p="$1" no_git="${2:-}"
    mkdir -p "$p"
    printf '# Acme widget\n\nBody text that must survive every run.\n' >"$p/README.md"
    if [ "$no_git" != "--no-git" ]; then
        git -C "$p" init -q
        git -C "$p" remote add origin git@github.com:acme/widget.git
    fi
    printf '%s\n' "$p"
}

# fake_server <mode> [control-mode]: start the engine's OWN verified loopback fake (FakeMCP) and set $FAKE_URL.
fake_server() {
    local mode="$1" control="${2:-}" urlf n=0
    urlf="$tmp/fake.$mode.url"
    : >"$urlf"
    DW_DIR="$engine_dir" FAKE_MODE="$mode" FAKE_CONTROL="$control" python3 - "$urlf" >/dev/null 2>"$tmp/fake.$mode.err" <<'PY' &
import os, sys, time
sys.path.insert(0, os.environ["DW_DIR"])
import test_deepwiki as t
srv = t.FakeMCP()
srv.mode = os.environ["FAKE_MODE"]
if os.environ.get("FAKE_CONTROL"):
    srv.per_repo["facebook/react"] = os.environ["FAKE_CONTROL"]
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    fh.write(srv.url())
    fh.flush()
while True:
    time.sleep(1)
PY
    SRV_PID=$!
    while [ ! -s "$urlf" ] && [ "$n" -lt 200 ]; do n=$((n + 1)); sleep 0.05; done
    [ -s "$urlf" ] || { echo "env: the fake DeepWiki server did not start: $(cat "$tmp/fake.$mode.err")" >&2; exit 2; }
    FAKE_URL="$(cat "$urlf")"
}

# counting_server <count-file>: accept-and-record every connection, answer a well-formed 500; sets $COUNT_URL.
counting_server() {
    local cf="$1" urlf="$tmp/count.url" n=0
    : >"$cf"; : >"$urlf"
    COUNT_FILE="$cf" python3 - "$urlf" >/dev/null 2>"$tmp/count.err" <<'PY' &
import os, sys, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

count_file = os.environ["COUNT_FILE"]

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def do_POST(self):
        with open(count_file, "a", encoding="utf-8") as fh:
            fh.write("conn\n")
        n = int(self.headers.get("Content-Length") or 0)
        self.rfile.read(n)
        body = b'{"jsonrpc":"2.0","id":1,"error":{"code":-32000,"message":"fixture"}}'
        self.send_response(500)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    do_GET = do_POST

httpd = ThreadingHTTPServer(("127.0.0.1", 0), H)
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    fh.write("http://127.0.0.1:%d/mcp" % httpd.server_address[1])
    fh.flush()
threading.Thread(target=httpd.serve_forever, daemon=True).start()
while True:
    threading.Event().wait(1)
PY
    CNT_PID=$!
    while [ ! -s "$urlf" ] && [ "$n" -lt 200 ]; do n=$((n + 1)); sleep 0.05; done
    [ -s "$urlf" ] || { echo "env: the counting server did not start: $(cat "$tmp/count.err")" >&2; exit 2; }
    COUNT_URL="$(cat "$urlf")"
}

# closed_url: a loopback URL on a port that is bound then released, so connecting is REFUSED deterministically.
closed_url() {
    python3 - <<'PY'
import socket, sys
sys.path.insert(0, __import__("os").environ["DW_DIR"])
import test_deepwiki as t
print("http://127.0.0.1:%d/mcp" % t.closed_port())
PY
}

# run_hook <case> <const> <proj> [VAR=VALUE ...]: run the real hook; sets $HOOK_RC and $HOOK_OUT.
run_hook() {
    local case="$1" c="$2" p="$3"; shift 3
    local err="$tmp/$case.err"
    HOOK_OUT="$(cd "$p" && env CONST_DIR="$c" PROJECT_ROOT="$p" DEEPWIKI_TIMEOUT=10 "$@" \
        timeout 120 bash "$c/scripts/post_update_hook.sh" --project-root "$p" 2>"$err")"
    HOOK_RC=$?
    HOOK_ERR="$(cat "$err" 2>/dev/null)"
    printf '%s\n' "$HOOK_OUT" >"$tmp/last.out"
    : >"$tmp/last.err"; [ -f "$err" ] && cat "$err" >"$tmp/last.err"
    [ "$verbose" = 1 ] && { echo "----- $case (rc=$HOOK_RC) -----"; printf '%s\n' "$HOOK_OUT"; printf '%s\n' "$HOOK_ERR" >&2; }
    return 0
}
# has_verdict <literal>: search the last hook run's stdout+stderr (the hook prints diagnostics to stderr).
# It greps a FILE, never a pipe: `producer | grep -q` makes grep exit at the first match, the producer then dies of
# SIGPIPE, and under `set -o pipefail` the pipeline reports 141 — a MATCH read as a MISS, intermittently, depending
# on buffer timing. That is measured (it failed ~1 run in 3 before this was fixed) and it is the shell-instrument
# footgun class of §11.4.201(12), not a defect in the wiring under test.
has_badge() { grep -q 'Ask%20DeepWiki\|Ask-DeepWiki' "$1/README.md"; }
has_verdict() {
    { printf '%s\n' "$HOOK_OUT"; printf '%s\n' "${HOOK_ERR:-}"; } >"$tmp/last.all"
    grep -q -- "$1" "$tmp/last.all"
}

# ── W1: apply + INDEXED writes the badge ────────────────────────────────────────────────────────────────────────
case_w1() {
    local c p; c="$(mk_const "$tmp/w1/const")"; p="$(mk_proj "$tmp/w1/proj")"
    fake_server indexed
    run_hook w1 "$c" "$p" DEEPWIKI_BADGE_SYNC=apply DEEPWIKI_MCP_URL="$FAKE_URL" DEEPWIKI_CONTROL_REPO=facebook/react
    kill "$SRV_PID" 2>/dev/null; SRV_PID=""
    local why=""
    [ "$HOOK_RC" -eq 0 ] || why="hook exit $HOOK_RC, expected 0"
    has_verdict 'DEEPWIKI_SYNC verdict=PASS' || why="${why:+$why; }no 'DEEPWIKI_SYNC verdict=PASS' line"
    has_badge "$p" || why="${why:+$why; }README.md has no DeepWiki badge"
    grep -q 'Body text that must survive' "$p/README.md" || why="${why:+$why; }the README body was damaged"
    if [ -z "$why" ]; then
        ok "W1 indexed: apply wrote the badge (hook exit 0, verdict=PASS)"
    else
        bad "W1 indexed: $why"
    fi
}

# ── W2: apply + NOT_INDEXED withholds the badge ────────────────────────────────────────────────────────────────
case_w2() {
    local c p; c="$(mk_const "$tmp/w2/const")"; p="$(mk_proj "$tmp/w2/proj")"
    local before; before="$(sha256sum "$p/README.md" | cut -d' ' -f1)"
    fake_server notindexed indexed
    run_hook w2 "$c" "$p" DEEPWIKI_BADGE_SYNC=apply DEEPWIKI_MCP_URL="$FAKE_URL" DEEPWIKI_CONTROL_REPO=facebook/react
    kill "$SRV_PID" 2>/dev/null; SRV_PID=""
    local after why=""; after="$(sha256sum "$p/README.md" | cut -d' ' -f1)"
    [ "$HOOK_RC" -eq 0 ] || why="hook exit $HOOK_RC, expected 0"
    has_badge "$p" && why="${why:+$why; }a badge was written for a NOT_INDEXED repository"
    [ "$before" = "$after" ] || why="${why:+$why; }README.md changed although nothing is indexed"
    has_verdict 'DEEPWIKI_SYNC verdict=SKIP reason=topology_unsupported' \
        || why="${why:+$why; }expected verdict=SKIP reason=topology_unsupported (control needle was indexed)"
    if [ -z "$why" ]; then
        ok "W2 not-indexed: the badge is withheld and the README is untouched"
    else
        bad "W2 not-indexed: $why"
    fi
}

# ── W3: CANNOT_DETERMINE never fails the hook ───────────────────────────────────────────────────────────────────
case_w3() {
    local c p; c="$(mk_const "$tmp/w3/const")"; p="$(mk_proj "$tmp/w3/proj")"
    local before; before="$(sha256sum "$p/README.md" | cut -d' ' -f1)"
    local url; url="$(DW_DIR="$engine_dir" closed_url)"
    run_hook w3 "$c" "$p" DEEPWIKI_BADGE_SYNC=apply DEEPWIKI_MCP_URL="$url" DEEPWIKI_CONTROL_REPO=facebook/react
    local after why=""; after="$(sha256sum "$p/README.md" | cut -d' ' -f1)"
    [ "$HOOK_RC" -eq 0 ] || why="hook exit $HOOK_RC, expected 0 — an unreachable service must NOT fail a pull"
    has_verdict 'DEEPWIKI_SYNC verdict=CANNOT-DETERMINE' || why="${why:+$why; }expected verdict=CANNOT-DETERMINE"
    has_badge "$p" && why="${why:+$why; }a badge was written without a verified positive"
    [ "$before" = "$after" ] || why="${why:+$why; }README.md changed on a CANNOT-DETERMINE"
    if [ -z "$why" ]; then
        ok "W3 cannot-determine: hook exit 0, no badge, verdict=CANNOT_DETERMINE"
    else
        bad "W3 cannot-determine: $why"
    fi
}

# ── W4/W5: offline makes NO network call, and the instrument can see one (control needle) ───────────────────────
case_w4() {
    local c p cf; c="$(mk_const "$tmp/w4/const")"; p="$(mk_proj "$tmp/w4/proj")"; cf="$tmp/w4/conns"
    local before; before="$(sha256sum "$p/README.md" | cut -d' ' -f1)"
    counting_server "$cf"
    run_hook w4offline "$c" "$p" DEEPWIKI_BADGE_SYNC=offline DEEPWIKI_MCP_URL="$COUNT_URL" DEEPWIKI_CONTROL_REPO=facebook/react
    local n_off why=""; n_off="$(wc -l <"$cf")"
    [ "$HOOK_RC" -eq 0 ] || why="hook exit $HOOK_RC, expected 0"
    [ "$n_off" -eq 0 ] || why="${why:+$why; }offline mode made $n_off connection(s) to the endpoint (must be 0)"
    has_verdict 'DEEPWIKI_SYNC verdict=SKIP reason=feature_disabled_by_config' \
        || why="${why:+$why; }expected the offline SKIP verdict"
    [ "$before" = "$(sha256sum "$p/README.md" | cut -d' ' -f1)" ] || why="${why:+$why; }README.md changed in offline mode"
    # control needle: the SAME listener + the SAME harness, one mode up, MUST see traffic — otherwise the zero above
    # may be instrument blindness (§11.4.273 / §11.4.201(7)(b)), not an absent network call.
    run_hook w5control "$c" "$p" DEEPWIKI_BADGE_SYNC=dry-run DEEPWIKI_MCP_URL="$COUNT_URL" DEEPWIKI_CONTROL_REPO=facebook/react
    local n_on; n_on="$(wc -l <"$cf")"
    kill "$CNT_PID" 2>/dev/null; CNT_PID=""
    [ "$n_on" -ge 1 ] || why="${why:+$why; }the control-needle run made no connection ($n_on): the offline zero is BLIND, not proven"
    has_badge "$p" && why="${why:+$why; }dry-run wrote a badge"
    if [ -z "$why" ]; then
        ok "W4 offline: 0 network calls (control needle saw $n_on in dry-run), no badge, hook exit 0"
    else
        bad "W4 offline: $why"
    fi
}

# ── W6: a second run on an already-correct README changes nothing ───────────────────────────────────────────────
case_w6() {
    local c p; c="$(mk_const "$tmp/w6/const")"; p="$(mk_proj "$tmp/w6/proj")"
    fake_server indexed
    run_hook w6first "$c" "$p" DEEPWIKI_BADGE_SYNC=apply DEEPWIKI_MCP_URL="$FAKE_URL" DEEPWIKI_CONTROL_REPO=facebook/react
    local first bad1 why=""; first="$(sha256sum "$p/README.md" | cut -d' ' -f1)"; bad1="$(has_badge "$p" && echo y)"
    run_hook w6second "$c" "$p" DEEPWIKI_BADGE_SYNC=apply DEEPWIKI_MCP_URL="$FAKE_URL" DEEPWIKI_CONTROL_REPO=facebook/react
    kill "$SRV_PID" 2>/dev/null; SRV_PID=""
    local second; second="$(sha256sum "$p/README.md" | cut -d' ' -f1)"
    has_verdict 'action=noop' || why="the second run did not report action=noop"
    [ "$bad1" = y ] || why="${why:+$why; }the first run wrote no badge, so idempotency is untested"
    [ "$first" = "$second" ] || why="${why:+$why; }the second run changed README.md ($first -> $second)"
    if [ -z "$why" ]; then
        ok "W6 idempotency: second run is a byte-identical no-op (action=noop)"
    else
        bad "W6 idempotency: $why"
    fi
}

# ── W7: DEEPWIKI_BADGE_SYNC=off runs nothing ───────────────────────────────────────────────────────────────────
case_w7() {
    local c p cf; c="$(mk_const "$tmp/w7/const")"; p="$(mk_proj "$tmp/w7/proj")"; cf="$tmp/w7/conns"
    counting_server "$cf"
    run_hook w7 "$c" "$p" DEEPWIKI_BADGE_SYNC=off DEEPWIKI_MCP_URL="$COUNT_URL" DEEPWIKI_CONTROL_REPO=facebook/react
    local n why=""; n="$(wc -l <"$cf")"
    kill "$CNT_PID" 2>/dev/null; CNT_PID=""
    [ "$HOOK_RC" -eq 0 ] || why="hook exit $HOOK_RC, expected 0"
    [ "$n" -eq 0 ] || why="${why:+$why; }off mode made $n connection(s)"
    has_verdict 'DEEPWIKI_SYNC verdict=' && why="${why:+$why; }off mode still ran the engine (a verdict line appeared)"
    has_verdict 'DEEPWIKI_BADGE_SYNC=off' || why="${why:+$why; }off mode was not reported in the step output"
    if [ -z "$why" ]; then
        ok "W7 off mode: the engine is not run at all (0 connections, no verdict)"
    else
        bad "W7 off mode: $why"
    fi
}

# ── W8: a constitution revision without the engine is an honest SKIP ────────────────────────────────────────────
case_w8() {
    local c p; c="$(mk_const "$tmp/w8/const" --no-engine)"; p="$(mk_proj "$tmp/w8/proj")"
    run_hook w8 "$c" "$p" DEEPWIKI_BADGE_SYNC=apply
    local why=""
    [ "$HOOK_RC" -eq 0 ] || why="hook exit $HOOK_RC, expected 0"
    has_verdict 'deepwiki badge: SKIP (this constitution revision has no scripts/deepwiki/deepwiki.sh)' \
        || why="${why:+$why; }expected the honest engine-absent SKIP line"
    has_badge "$p" && why="${why:+$why; }a badge appeared without an engine"
    if [ -z "$why" ]; then
        ok "W8 engine absent: honest SKIP, hook exit 0"
    else
        bad "W8 engine absent: $why"
    fi
}

# ── W9: a consumer root that is not a git worktree ──────────────────────────────────────────────────────────────
case_w9() {
    local c p; c="$(mk_const "$tmp/w9/const")"; p="$(mk_proj "$tmp/w9/proj" --no-git)"
    local before; before="$(sha256sum "$p/README.md" | cut -d' ' -f1)"
    run_hook w9 "$c" "$p" DEEPWIKI_BADGE_SYNC=apply DEEPWIKI_MCP_URL="http://127.0.0.1:1/mcp"
    local why=""
    [ "$HOOK_RC" -eq 0 ] || why="hook exit $HOOK_RC, expected 0"
    has_verdict 'reason=not-a-git-worktree' || why="${why:+$why; }expected CANNOT-DETERMINE reason=not-a-git-worktree"
    [ "$before" = "$(sha256sum "$p/README.md" | cut -d' ' -f1)" ] || why="${why:+$why; }README.md changed"
    if [ -z "$why" ]; then
        ok "W9 not a git repo: CANNOT-DETERMINE not-a-git-worktree, hook exit 0"
    else
        bad "W9 not a git repo: $why"
    fi
}

for c in case_w1 case_w2 case_w3 case_w4 case_w6 case_w7 case_w8 case_w9; do "$c"; done

echo ""
if [ "$fail" -eq 0 ]; then
    echo "RESULT: PASS ($pass case(s), 0 failed) — post_update_hook.sh STEP 5d is wired and safe"
    exit 0
fi
echo "RESULT: FAIL ($pass passed, $fail failed)"
exit 1
