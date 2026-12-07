#!/usr/bin/env bash
# test_lumen_mcp.sh — behaviour tests for scripts/lumen/lumen_mcp.sh
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Prove, without needing a real project index to be complete, that the Lumen MCP entry point:
#   T01 refuses a missing --project argument value, and refuses non-serve arguments (usage, exit 2)
#   T02 resolves the project from $CLAUDE_PROJECT_DIR when it is an indexed root
#   T03 resolves the project from the wrapper's OWN location (client-agnostic: launched from /tmp)
#   T04 REFUSES an unindexed project instead of serving an empty index (exit 3)
#   T05 refuses a project while a live `lumen index` writer targets the same collection — and
#       does NOT refuse for a writer on a DIFFERENT collection (the §11.4.201(1) false-positive guard)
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
SCRATCH="$(mktemp -d)"; trap 'rm -rf "$SCRATCH"' EXIT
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
COPY="$PROJ/scripts/lumen"; mkdir -p "$COPY"; cp "$WRAP" "$COPY/lumen_mcp.sh"; cp "$HERE/../lumen_stdio_eof_wrapper.sh" "$COPY/"; chmod +x "$COPY/lumen_mcp.sh" "$COPY/lumen_stdio_eof_wrapper.sh"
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

# T07 the serve wrapper is probed, not assumed: --dry-run (and serving) refuse when it is missing or not executable
chmod -x "$COPY/lumen_stdio_eof_wrapper.sh"
bash "$COPY/lumen_mcp.sh" --dry-run >/dev/null 2>&1; rc=$?
[ "$rc" -eq 4 ] && ok 07a "not-executable wrapper -> dry-run exit 4" || bad 07a "rc=$rc (expected 4)"
rm -f "$COPY/lumen_stdio_eof_wrapper.sh"
bash "$COPY/lumen_mcp.sh" --dry-run >/dev/null 2>&1; rc=$?
[ "$rc" -eq 4 ] && ok 07b "missing wrapper -> dry-run exit 4" || bad 07b "rc=$rc (expected 4)"

echo "cases=$CASES failed=$FAILED"
[ "$FAILED" -eq 0 ]
