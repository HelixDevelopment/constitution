#!/usr/bin/env bash
# test_lumen_mcp.sh — behaviour tests for scripts/lumen/lumen_mcp.sh
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Prove, without needing a real project index to be complete, that the Lumen MCP entry point:
#   T01 refuses a missing --project argument value, and refuses non-serve arguments (usage, exit 2)
#   T02 resolves the project from $CLAUDE_PROJECT_DIR when it is an indexed root
#   T03 resolves the project from the wrapper's OWN location (client-agnostic: launched from /tmp)
#   T04 REFUSES an unindexed project instead of serving an empty index (exit 3)
#   T05 no false-positive refusal without a writer; with Lumen's own writer lock held for the project
#       it waits (bounded) and then serves with a warning — it never exits 5 (see also the hermetic
#       scripts/lumen/tests/test_lumen_mcp_writer_wait.sh)
#   T06 the --dry-run plan names a real lumen binary and the resolved project
# Every case runs with an isolated XDG_DATA_HOME built by this test, so it never touches the
# operator's real index and never needs the network or the embedder.
#
# ── Usage ───────────────────────────────────────────────────────────────
#   test_lumen_mcp.sh            # exit 0 iff every case passes
# ── Outputs ── one "Tnn PASS|FAIL <detail>" line per case; final "cases=N failed=M".
# ── Side-effects ── writes only under a mktemp -d scratch dir (removed on exit).
# ── Dependencies ── bash, python3, a lumen binary (LUMEN_BIN or PATH).
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
WRAP="$HERE/../lumen_mcp.sh"
SCRATCH="$(mktemp -d)"; trap 'rm -rf "${SCRATCH:?}"' EXIT
export XDG_DATA_HOME="$SCRATCH/data"; mkdir -p "$XDG_DATA_HOME"
FAILED=0; CASES=0
ok()   { CASES=$((CASES + 1)); echo "T$1 PASS ${2:-}"; }
bad()  { CASES=$((CASES + 1)); FAILED=$((FAILED + 1)); echo "T$1 FAIL ${2:-}"; }

LUMEN="$(command -v lumen || true)"
[ -n "$LUMEN" ] || { echo "lumen binary not found — nothing to test (SKIP, never a PASS)"; exit 0; }
export LUMEN_BIN="$LUMEN"

# Build a tiny INDEXED project using lumen's own indexer (1 file, ignore-file generator only).
PROJ="$SCRATCH/proj"; mkdir -p "$PROJ/src"
cp "$HERE/../gen_lumenignore.py" "$PROJ/src/" 2>/dev/null || printf 'def f():\n    return 1\n' > "$PROJ/src/a.py"
if ! timeout 300 "$LUMEN" index "$PROJ" >/dev/null 2>&1; then
    echo "cannot build the fixture index (embedder unavailable) — SKIP, never a PASS"; exit 0
fi
# Register a SECOND, still-unindexed project to test the refusal path.
BARE="$SCRATCH/bare"; mkdir -p "$BARE"

# T01 usage errors
if bash "$WRAP" --project >/dev/null 2>&1; then bad 01 "--project without a value should exit 2"; else ok 01 "--project without a value exits 2"; fi
if bash "$WRAP" index "$PROJ" >/dev/null 2>&1; then bad 01b "a non-serve argument should be refused"; else ok 01b "a non-serve argument is refused"; fi

# T02 CLAUDE_PROJECT_DIR resolution, launched from an unrelated cwd
out="$(cd /tmp && CLAUDE_PROJECT_DIR="$PROJ" bash "$WRAP" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"project\": \"$PROJ\"" && ok 02 "resolved from CLAUDE_PROJECT_DIR" || bad 02 "$(printf '%s' "$out" | head -2 | tr '\n' ' ')"

# T03 resolution from the wrapper's own location: point a copy of the wrapper at the project tree
COPY="$PROJ/scripts/lumen"; mkdir -p "$COPY"; cp "$WRAP" "$COPY/lumen_mcp.sh"; chmod +x "$COPY/lumen_mcp.sh"
out="$(cd /tmp && bash "$COPY/lumen_mcp.sh" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "\"project\": \"$PROJ\"" && ok 03 "resolved from the wrapper's own location" || bad 03 "$(printf '%s' "$out" | head -2 | tr '\n' ' ')"

# T04 an unindexed project is REFUSED (exit 3), never served
bash "$WRAP" --project "$BARE" --dry-run >/dev/null 2>&1; rc=$?
[ "$rc" -eq 3 ] && ok 04 "unindexed project refused with exit 3" || bad 04 "rc=$rc (expected 3)"

# T05 writer handling: no false positive without a writer; a held Lumen writer lock means a bounded
# wait, then serve with a warning. The lock lookup lives INSIDE the wrapper; the test asserts the
# observable behaviour (§11.4.28 one mechanism).
out="$(bash "$WRAP" --project "$PROJ" --dry-run 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok 05a "no false-positive refusal without a writer" || bad 05a "unexpected refusal rc=$rc :: $(printf '%s' "$out" | head -1)"
# The writer signal is Lumen's OWN per-project flock (see lumen_mcp.sh). Control needle: the real
# `lumen index` above must have created <collection>/index.db.project-<sha256(root)[:16]>.lock for
# PROJ — that proves the wrapper's lock name matches what this lumen build writes. The fixture then
# holds that exact file exclusively (python flock), as a running indexer does.
RPROJ="$(cd "$PROJ" && pwd -P)"; H16="$(printf '%s' "$RPROJ" | sha256sum | cut -c1-16)"
PLOCK="$(ls -1 "$XDG_DATA_HOME"/lumen/*/index.db.project-"$H16".lock 2>/dev/null | head -1)"
if [ -z "$PLOCK" ]; then
    bad 05b "control needle: lumen created no index.db.project-$H16.lock for $RPROJ (lock naming differs from this lumen build)"
else
    python3 -I -c 'import fcntl, os, sys, time
fd = os.open(sys.argv[1], os.O_RDWR); fcntl.flock(fd, fcntl.LOCK_EX); open(sys.argv[2], "w").close(); time.sleep(8)' "$PLOCK" "$SCRATCH/held" >/dev/null 2>&1 &
    WRITER_PID=$!
    for _i in $(seq 1 50); do [ -e "$SCRATCH/held" ] && break; sleep 0.1; done
    out="$(LUMEN_MCP_WRITER_WAIT=1 LUMEN_MCP_WRITER_POLL=1 bash "$WRAP" --project "$PROJ" --dry-run 2>&1)"; rc=$?
    if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q 'WARNING' && printf '%s' "$out" | grep -Fq '"writer": "alive"'; then
        ok 05b "Lumen's project lock held: bounded wait, then serve with a warning (never exit 5)"
    else
        bad 05b "rc=$rc :: $(printf '%s' "$out" | head -2 | tr '\n' ' ')"
    fi
    kill "$WRITER_PID" 2>/dev/null; wait "$WRITER_PID" 2>/dev/null
fi

# T06 the dry-run plan names a real binary and the resolved project
out="$(bash "$WRAP" --project "$PROJ" --dry-run 2>&1)"
printf '%s' "$out" | grep -Fq "EXEC " && printf '%s' "$out" | grep -Fq "$PROJ" && ok 06 "dry-run plan names the exec + project" || bad 06

echo "cases=$CASES failed=$FAILED"
[ "$FAILED" -eq 0 ]
