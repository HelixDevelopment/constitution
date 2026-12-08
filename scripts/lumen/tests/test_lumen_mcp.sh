#!/usr/bin/env bash
# test_lumen_mcp.sh — behaviour tests for scripts/lumen/lumen_mcp.sh
#
# ── Purpose ─────────────────────────────────────────────────────────────
# [gate-logic] cases (stub binaries, a fake HOME and a fake index registry; no lumen needed; unit
# class per §11.4.289(C)(2): they prove lumen_mcp.sh's decisions, nothing about lumen):
#   T08 the SERVE path (no --dry-run, LUMEN_BIN unset): lumen_mcp.sh resolves the plugin binary,
#       exports it and execs it THROUGH lumen_stdio_eof_wrapper.sh, in the project dir. A recording
#       stub logs its label, argv, parent command line and cwd and exits 1 with the closing-EOF
#       line: T08a resolved binary ran (not the decoy `lumen` on PATH), T08b argv is `stdio`,
#       T08c its parent is the wrapper, T08d rc 0 (the wrapper mapped it), T08e cwd = the project
#   T09 the plugin binary is chosen by VERSION: .claude-a/.../0.0.50 beats .claude-b/.../0.0.42
#   T10 LUMEN_BIN naming a directory is refused (exit 4)
#   T12 the PATH fallback skips a `lumen` that is not ory/lumen and takes the next one that is
# LIVE cases (real ory/lumen binary + an index built by lumen itself, §11.4.289):
#   T01 refuses a missing --project value, and non-serve arguments (usage, exit 2)
#   T02 resolves the project from $CLAUDE_PROJECT_DIR when it is an indexed root
#   T03 resolves the project from the wrapper's OWN location (client-agnostic: launched from /tmp)
#   T04 REFUSES an unindexed project instead of serving an empty index (exit 3)
#   T05 refuses a project while a live `lumen index` writer targets the same collection — and
#       does NOT refuse without a writer (the §11.4.201(1) false-positive guard)
#   T06 the --dry-run plan names the exec and the resolved project
#   T07 the serve wrapper is probed, not assumed (missing / not executable -> exit 4)
#   T11 request then stdin closed before the answer, through lumen_mcp.sh (the real serve path):
#       rc 0, stdout 0 bytes, the closing-EOF line on stderr (retried until the race fires, max 40)
# Every case runs with an isolated XDG_DATA_HOME built by this test, so it never touches the
# operator's real index; the gate cases also use a fake HOME (never the operator's home).
#
# ── Usage ───────────────────────────────────────────────────────────────
#   test_lumen_mcp.sh   exit 0 iff every case passes; 1 if any case fails; 77 + a last line
#                       "SKIP reason=topology_unsupported" when no ory/lumen binary is available or
#                       the fixture index cannot be built (the gate cases still run; a gate failure
#                       makes it exit 1, never 77).
# ── Env ── MCP_UNDER_TEST  path of the lumen_mcp.sh to test (its sibling wrapper is used too)
#           MCP_GATE_ONLY=1 run only the gate cases (used by the mutation check)
#           LUMEN_BIN       live binary (accepted only if it is ory/lumen; else the first on PATH that is)
# ── Outputs ── one "Tnn PASS|FAIL <detail>" line per case ("Tnn [gate-logic] PASS|FAIL" for gate
#              cases); final "cases=N failed=M".
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed on exit).
# ── Dependencies ── bash, python3 (stdlib sqlite3), timeout; the live part needs ory/lumen.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
WRAP="${MCP_UNDER_TEST:-$HERE/../lumen_mcp.sh}"
WDIR="$(cd -- "$(dirname -- "$WRAP")" && pwd -P)"
SCRATCH="$(mktemp -d)"; trap 'rm -rf "${SCRATCH:?}"' EXIT
export XDG_DATA_HOME="$SCRATCH/data"; mkdir -p "$XDG_DATA_HOME"
FAILED=0; CASES=0; TAG=""
ok()   { CASES=$((CASES + 1)); echo "T$1$TAG PASS ${2:-}"; }
bad()  { CASES=$((CASES + 1)); FAILED=$((FAILED + 1)); echo "T$1$TAG FAIL ${2:-}"; }
ORY_MARK="$(printf 'path\tgithub.com/ory/lumen')"
is_ory_lumen() { [ -n "$1" ] && [ -f "$1" ] && [ -x "$1" ] && LC_ALL=C grep -aqF -- "$ORY_MARK" "$1" && timeout 10 "$1" version >/dev/null 2>&1; }

# ---- gate-logic cases ----------------------------------------------------------------------------
TAG=" [gate-logic]"
G="$SCRATCH/gate"; GPROJ="$G/proj"; GDATA="$G/data"; FH="$G/home"; DECOY="$G/decoy"
mkdir -p "$GPROJ" "$GDATA/lumen/c1" "$FH" "$DECOY"
python3 - "$GDATA/lumen/c1/index.db" "$GPROJ" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("create table projects(path text)")
c.execute("insert into projects values (?)", (sys.argv[2],)); c.commit(); c.close()
PY
recstub() { # file label: logs label, argv, parent cmdline, cwd; then the closing-EOF line + exit 1
    printf '#!/bin/sh\n{ echo "label=%s"; echo "argv=$*"; echo "pcmd=$(tr "\\000" " " </proc/$PPID/cmdline)"; echo "cwd=$(pwd -P)"; } >>"$MCP_REC"\necho "Error: server is closing: EOF" >&2\nexit 1\n' "$2" > "$1"
    chmod +x "$1"
}
for v in a:0.0.50 b:0.0.42; do
    d="$FH/.claude-${v%%:*}/plugins/cache/claude-plugins-official/lumen/${v#*:}/bin"; mkdir -p "$d"
    recstub "$d/lumen-linux-amd64" "plugin-${v#*:}"
done
recstub "$DECOY/lumen" decoy
gate_env() { env -u LUMEN_BIN -u LUMEN_MCP_PROJECT -u CLAUDE_PROJECT_DIR HOME="$FH" XDG_DATA_HOME="$GDATA" MCP_REC="$G/rec" "$@"; }

rm -f "$G/rec"
( cd /tmp && gate_env PATH="$DECOY:$PATH" bash "$WRAP" --project "$GPROJ" </dev/null >"$G/8.o" 2>"$G/8.e" ); rc=$?
rec="$(cat "$G/rec" 2>/dev/null)"
printf '%s\n' "$rec" | grep -qx 'label=plugin-0.0.50' && ok 08a "serve path ran the resolved plugin binary" || bad 08a "rec='$(printf '%s' "$rec" | tr '\n' ' ')' stderr=$(head -c 200 "$G/8.e")"
printf '%s\n' "$rec" | grep -qx 'argv=stdio' && ok 08b "binary started as 'stdio'" || bad 08b "rec='$(printf '%s' "$rec" | tr '\n' ' ')'"
printf '%s\n' "$rec" | grep '^pcmd=' | grep -q 'lumen_stdio_eof_wrapper\.sh' && ok 08c "its parent is lumen_stdio_eof_wrapper.sh" || bad 08c "rec='$(printf '%s' "$rec" | tr '\n' ' ')'"
[ "$rc" -eq 0 ] && ok 08d "closing-EOF exit 1 mapped to rc 0 on the serve path" || bad 08d "rc=$rc (want 0)"
printf '%s\n' "$rec" | grep -qx "cwd=$GPROJ" && ok 08e "served from the project directory" || bad 08e "rec='$(printf '%s' "$rec" | tr '\n' ' ')'"

out="$(gate_env PATH="$DECOY:$PATH" bash "$WRAP" --project "$GPROJ" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq '/lumen/0.0.50/bin/lumen-linux-amd64"' && ok 09 "plugin chosen by version (0.0.50 over 0.0.42)" || bad 09 "$(printf '%s' "$out" | head -1)"

gate_env LUMEN_BIN="$G" bash "$WRAP" --project "$GPROJ" --dry-run >/dev/null 2>&1; rc=$?
[ "$rc" -eq 4 ] && ok 10 "LUMEN_BIN naming a directory -> exit 4" || bad 10 "rc=$rc (want 4)"

P1="$G/p1"; P2="$G/p2"; mkdir -p "$P1" "$P2"; recstub "$P1/lumen" notory
printf '#!/bin/sh\n[ "$1" = version ] && { echo fake; exit 0; }\nexit 3\n: <<X\n%s\nX\n' "$ORY_MARK" > "$P2/lumen"; chmod +x "$P2/lumen"
out="$(gate_env HOME="$G/emptyhome" PATH="$P1:$P2:$PATH" bash "$WRAP" --project "$GPROJ" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"lumen\": \"$P2/lumen\"" && ok 12 "PATH fallback skipped a non-ory 'lumen' and took the ory one" || bad 12 "$(printf '%s' "$out" | head -1)"
TAG=""

if [ "${MCP_GATE_ONLY:-0}" = 1 ]; then echo "cases=$CASES failed=$FAILED"; [ "$FAILED" -eq 0 ]; exit $?; fi
skip_out() { echo "cases=$CASES failed=$FAILED"; [ "$FAILED" -eq 0 ] || exit 1; echo "SKIP reason=topology_unsupported ($1)"; exit 77; }

# ---- live cases ------------------------------------------------------------------------------------
LUMEN=""
if [ -n "${LUMEN_BIN:-}" ]; then is_ory_lumen "$LUMEN_BIN" && LUMEN="$LUMEN_BIN"
else while IFS= read -r c; do is_ory_lumen "$c" && { LUMEN="$c"; break; }; done < <(type -ap lumen 2>/dev/null); fi
[ -n "$LUMEN" ] || skip_out "no ory/lumen binary (LUMEN_BIN='${LUMEN_BIN:-}' or PATH)"
export LUMEN_BIN="$LUMEN"
echo "BINARY path=$(readlink -f "$LUMEN") sha256=$(sha256sum <"$LUMEN" | cut -d' ' -f1)"

# Build a tiny INDEXED project using lumen's own indexer (1 file, ignore-file generator only).
PROJ="$SCRATCH/proj"; mkdir -p "$PROJ/src"
cp "$HERE/../gen_lumenignore.py" "$PROJ/src/" 2>/dev/null || printf 'def f():\n    return 1\n' > "$PROJ/src/a.py"
timeout 300 "$LUMEN" index "$PROJ" >/dev/null 2>&1 || skip_out "cannot build the fixture index (embedder unavailable)"
# Register a SECOND, still-unindexed project to test the refusal path.
BARE="$SCRATCH/bare"; mkdir -p "$BARE"

# T01 usage errors
if bash "$WRAP" --project >/dev/null 2>&1; then bad 01 "--project without a value should exit 2"; else ok 01 "--project without a value exits 2"; fi
if bash "$WRAP" index "$PROJ" >/dev/null 2>&1; then bad 01b "a non-serve argument should be refused"; else ok 01b "a non-serve argument is refused"; fi

# T02 CLAUDE_PROJECT_DIR resolution, launched from an unrelated cwd
out="$(cd /tmp && CLAUDE_PROJECT_DIR="$PROJ" bash "$WRAP" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"project\": \"$PROJ\"" && ok 02 "resolved from CLAUDE_PROJECT_DIR" || bad 02 "$(printf '%s' "$out" | head -2 | tr '\n' ' ')"

# T03 resolution from the wrapper's own location: point a copy of the wrapper at the project tree
COPY="$PROJ/scripts/lumen"; mkdir -p "$COPY"; cp "$WRAP" "$COPY/lumen_mcp.sh"; cp "$WDIR/lumen_stdio_eof_wrapper.sh" "$COPY/"; chmod +x "$COPY/lumen_mcp.sh" "$COPY/lumen_stdio_eof_wrapper.sh"
out="$(cd /tmp && bash "$COPY/lumen_mcp.sh" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"project\": \"$PROJ\"" && ok 03 "resolved from the wrapper's own location" || bad 03 "$(printf '%s' "$out" | head -2 | tr '\n' ' ')"

# T04 an unindexed project is REFUSED (exit 3), never served
bash "$WRAP" --project "$BARE" --dry-run >/dev/null 2>&1; rc=$?
[ "$rc" -eq 3 ] && ok 04 "unindexed project refused with exit 3" || bad 04 "rc=$rc (expected 3)"

# T05 live-writer refusal: no false positive without a writer, refusal WITH a same-collection writer.
# The collection lookup that gates this lives INSIDE the wrapper (lumen's own registry), so the test
# asserts the observable behaviour rather than re-implementing the lookup (§11.4.28 one mechanism).
out="$(bash "$WRAP" --project "$PROJ" --dry-run 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok 05a "no false-positive refusal without a writer" || bad 05a "unexpected refusal rc=$rc :: $(printf '%s' "$out" | head -1)"
FAKE="$SCRATCH/lumen"; printf '#!/usr/bin/env bash\nsleep 8\n' > "$FAKE"; chmod +x "$FAKE"
( "$FAKE" index "$PROJ" >/dev/null 2>&1 & echo $! > "$SCRATCH/writer.pid" )
sleep 1
out="$(bash "$WRAP" --project "$PROJ" --dry-run 2>&1)"; rc=$?
[ "$rc" -eq 5 ] && ok 05b "a live same-collection writer causes a refusal (exit 5)" || bad 05b "rc=$rc :: $(printf '%s' "$out" | head -1)"
kill "$(cat "$SCRATCH/writer.pid")" 2>/dev/null || true

# T06 the dry-run plan names a real binary and the resolved project
out="$(bash "$WRAP" --project "$PROJ" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "EXEC " && printf '%s' "$out" | grep -Fq "$PROJ" && ok 06 "dry-run plan names the exec + project" || bad 06

# T11 the defect shape through the real serve path (lumen_mcp.sh -> wrapper -> lumen)
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}'
fired=0; for i in $(seq 1 40); do
    printf '%s\n' "$INIT" | timeout 20 bash "$WRAP" --project "$PROJ" >"$SCRATCH/11.o" 2>"$SCRATCH/11.e"; rc=$?
    grep -qx 'Error: server is closing: EOF' "$SCRATCH/11.e" && { fired=1; break; }
done
if [ "$fired" -eq 1 ] && [ "$rc" -eq 0 ] && [ ! -s "$SCRATCH/11.o" ]; then ok 11 "stdin closed mid-request through lumen_mcp.sh: rc 0, stdout 0 bytes"
elif [ "$fired" -eq 1 ]; then bad 11 "rc=$rc stdout_bytes=$(wc -c <"$SCRATCH/11.o") (want 0 / 0)"
else bad 11 "race never fired in 40 tries - inconclusive (last rc=$rc)"; fi

# T07 the serve wrapper is probed, not assumed: --dry-run (and serving) refuse when it is missing or not executable
chmod -x "$COPY/lumen_stdio_eof_wrapper.sh"
bash "$COPY/lumen_mcp.sh" --dry-run >/dev/null 2>&1; rc=$?
[ "$rc" -eq 4 ] && ok 07a "not-executable wrapper -> dry-run exit 4" || bad 07a "rc=$rc (expected 4)"
rm -f "$COPY/lumen_stdio_eof_wrapper.sh"
bash "$COPY/lumen_mcp.sh" --dry-run >/dev/null 2>&1; rc=$?
[ "$rc" -eq 4 ] && ok 07b "missing wrapper -> dry-run exit 4" || bad 07b "rc=$rc (expected 4)"

echo "cases=$CASES failed=$FAILED"
[ "$FAILED" -eq 0 ]
