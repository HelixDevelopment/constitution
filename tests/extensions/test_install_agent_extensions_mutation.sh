#!/usr/bin/env bash
# tests/extensions/test_install_agent_extensions_mutation.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   The paired §1.1 mutation suite for scripts/agent_extensions/
#   install_agent_extensions.sh (§11.4.228(D)). A test that only ever sees the
#   good script proves nothing — §11.4.107(10) / §11.4.201(1) require the
#   golden-BAD half. Each mutation below breaks ONE guarantee the installer
#   claims; the mutation is "killed" only when tests/extensions/
#   test_install_agent_extensions.sh turns RED under it.
#
#     M1 IDEMPOTENCY BROKEN     the already-present branch never matches, so every
#                               run relinks  => T4 (byte-stable no-op) MUST FAIL
#     M2 SUCCESS UNVERIFIED     verify_link() always returns 0 AND a failed `ln`
#                               is recorded as `installed`
#                               => T7 (FAILED ≠ PASS) MUST FAIL
#     M3 --off IGNORED          the --off branch is dead code => T5 MUST FAIL
#     M4 MCP NEVER IDEMPOTENT    the MCP merge always rewrites the file, even when
#                               the entry already matches => T15 (byte-stable
#                               no-op) MUST FAIL
#     M5 MCP WRAPPER WRITES      --no-watch is stripped from the read-only wrapper,
#                               turning the MCP server back into an index WRITER
#                               => T13 (the read-only contract) MUST FAIL
#
#   Every mutation is applied to a COPY of the installer inside a tree shaped like
#   this repository (skills/ and plugins/ are symlinked in), so the mutant runs the
#   REAL relative paths. The unmutated installer is run first as the baseline: if
#   the baseline is already red the suite reports INCONCLUSIVE, never a kill.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/extensions/test_install_agent_extensions_mutation.sh [--quiet]
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   this repository (read-only), python3 (exact-string patcher), $TMPDIR
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   one line per mutant: KILLED / SURVIVED / INVALID, then a total
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every mutant killed (and the baseline was green)
#   1 a mutant SURVIVED (the suite does not catch that defect) or the baseline
#     was already red (INCONCLUSIVE — reported as a failure, never a pass)
#   2 cannot run (missing installer, python3, or the patcher refused)
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1 (a gate without its paired mutation is a bluff gate), §11.4.201,
#   §11.4.107(10), tests/extensions/test_install_agent_extensions.sh
# Classification: universal (§11.4.17).
set -uo pipefail

QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

SELF_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 2
REPO_DIR=$(cd -- "$SELF_DIR/../.." && pwd -P) || exit 2
SRC_INST="$REPO_DIR/scripts/agent_extensions/install_agent_extensions.sh"
SUITE="$SELF_DIR/test_install_agent_extensions.sh"
[ -f "$SRC_INST" ] || { printf 'FAIL: installer missing: %s\n' "$SRC_INST"; exit 2; }
[ -f "$SUITE" ] || { printf 'FAIL: suite missing: %s\n' "$SUITE"; exit 2; }
command -v python3 >/dev/null 2>&1 || { printf 'SKIP: python3 absent, cannot patch mutants\n'; exit 2; }

MUT=$(mktemp -d "${TMPDIR:-/tmp}/helix-ext-mut.XXXXXX") || exit 2
MUT=${MUT:?}
cleanup() { [ -d "$MUT" ] && rm -rf -- "${MUT:?}" 2>/dev/null || true; }
trap cleanup EXIT INT TERM

# A tree shaped like the repository: the installer resolves its sources as
# <script dir>/../.., so skills/ and plugins/ are linked in at that level.
new_tree() { # new_tree <name> -> prints the installer path inside the tree
    local name=$1 t="$MUT/$1"
    mkdir -p "$t/scripts/agent_extensions" "$t/tests/extensions"
    ln -s "$REPO_DIR/skills" "$t/skills"
    ln -s "$REPO_DIR/plugins" "$t/plugins"
    cp "$REPO_DIR/scripts/agent_extensions/platforms.tsv" "$t/scripts/agent_extensions/"
    cp "$REPO_DIR/scripts/agent_extensions/extensions.tsv" "$t/scripts/agent_extensions/"
    cp "$SRC_INST" "$t/scripts/agent_extensions/install_agent_extensions.sh"
    # The MCP axis needs its merge helper AND the read-only wrapper inside the
    # mutant tree: the installer resolves both from its own <tree>/scripts.
    cp "$REPO_DIR/scripts/agent_extensions/agent_ext_mcp_config.py" "$t/scripts/agent_extensions/"
    mkdir -p "$t/scripts/codegraph"
    cp "$REPO_DIR/scripts/codegraph/codegraph_mcp_serve.sh" "$t/scripts/codegraph/"
    printf '%s' "$t/scripts/agent_extensions/install_agent_extensions.sh"
}

# patch <file> <old> <new> — exact single-occurrence replacement, else exit 3
patch() {
    python3 - "$1" "$2" "$3" <<'PY' || return 3
import sys
path, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
text = open(path, encoding="utf-8").read()
n = text.count(old)
if n != 1:
    sys.stderr.write(f"patch target found {n} times (need exactly 1): {old[:60]!r}\n")
    raise SystemExit(3)
open(path, "w", encoding="utf-8").write(text.replace(old, new, 1))
PY
}

KILLED=0; SURVIVED=0; INVALID=0

# killed_by <log> <case-pattern> <mutant-id> — a kill counts ONLY when the case
# that detects it is the one the mutation targets. A mutant that reds the suite for
# an unrelated reason (a path mismatch in the harness, say) is an INVALID mutant:
# counting it as a kill would be the same false green this file exists to prevent.
killed_by() {
    local log=$1 pat=$2 id=$3
    if grep -Eq "^FAIL $pat" "$log"; then
        [ "$QUIET" -eq 1 ] || printf 'KILLED %s (by %s)\n' "$id" "$(grep -Em1 "^FAIL $pat" "$log" | cut -c1-80)"
        KILLED=$((KILLED + 1))
    else
        printf 'INVALID %s: the suite went RED but not on the targeted case (%s); first failure: %s\n' \
            "$id" "$pat" "$(grep -m1 '^FAIL' "$log" | cut -c1-100)"
        INVALID=$((INVALID + 1))
    fi
}

# ── baseline: the unmutated installer must be GREEN, else nothing here is valid ─
if bash "$SUITE" --quiet >"$MUT/baseline.log" 2>&1; then
    [ "$QUIET" -eq 1 ] || printf 'BASELINE GREEN: %s\n' "$(tail -2 "$MUT/baseline.log" | tr '\n' ' ')"
else
    printf 'FAIL INCONCLUSIVE: the unmutated installer already fails the suite — a mutation kill would prove nothing\n'
    sed -n '1,40p' "$MUT/baseline.log" >&2
    exit 1
fi

# ── M1 ──────────────────────────────────────────────────────────────────────
M1=$(new_tree m1)
if patch "$M1" 'if [ "$cur" = "$src" ] && [ -e "$target" ]; then' 'if false; then' 2>"$MUT/m1.patch"; then
    bash -n "$M1" || { printf 'FAIL M1 invalid mutant syntax\n'; INVALID=$((INVALID + 1)); }
    if HELIX_EXT_INSTALLER="$M1" bash "$SUITE" --quiet >"$MUT/m1.run" 2>&1; then
        printf 'SURVIVED M1 IDEMPOTENCY BROKEN: the suite stayed GREEN with the already-present branch dead\n'
        SURVIVED=$((SURVIVED + 1))
    else
        killed_by "$MUT/m1.run" 'T4' 'M1 IDEMPOTENCY BROKEN'
    fi
else
    printf 'INVALID M1: patch anchor not found (the installer changed; update this mutation)\n'; INVALID=$((INVALID + 1))
fi

# ── M2 ──────────────────────────────────────────────────────────────────────
M2=$(new_tree m2)
m2_ok=1
patch "$M2" 'verify_link() {
    local target=$1 src=$2 kind=$3 got' 'verify_link() {
    return 0
    local target=$1 src=$2 kind=$3 got' 2>"$MUT/m2a.patch" || m2_ok=0
patch "$M2" 'record "$pid" "$ext" failed "link failed: $err"' 'record "$pid" "$ext" installed "link failed (SWALLOWED): $err"' 2>"$MUT/m2b.patch" || m2_ok=0
if [ "$m2_ok" -eq 1 ]; then
    if bash -n "$M2"; then :; else printf 'FAIL M2 invalid mutant syntax\n'; INVALID=$((INVALID + 1)); fi
    if HELIX_EXT_INSTALLER="$M2" bash "$SUITE" --quiet >"$MUT/m2.run" 2>&1; then
        printf 'SURVIVED M2 SUCCESS UNVERIFIED: the suite stayed GREEN while the installer reported an unverified link as installed\n'
        SURVIVED=$((SURVIVED + 1))
    else
        killed_by "$MUT/m2.run" 'T[0-9]+ ' 'M2 SUCCESS UNVERIFIED'
    fi
else
    printf 'INVALID M2: a patch anchor was not found (the installer changed; update this mutation)\n'; INVALID=$((INVALID + 1))
fi

# ── M3 ──────────────────────────────────────────────────────────────────────
M3=$(new_tree m3)
if patch "$M3" 'if [ "$OFF" -eq 1 ]; then' 'if false; then' 2>"$MUT/m3.patch"; then
    bash -n "$M3" || { printf 'FAIL M3 invalid mutant syntax\n'; INVALID=$((INVALID + 1)); }
    if HELIX_EXT_INSTALLER="$M3" bash "$SUITE" --quiet >"$MUT/m3.run" 2>&1; then
        printf 'SURVIVED M3 --off IGNORED: the suite stayed GREEN with --off dead\n'
        SURVIVED=$((SURVIVED + 1))
    else
        killed_by "$MUT/m3.run" 'T5' 'M3 --off IGNORED'
    fi
else
    printf 'INVALID M3: patch anchor not found (the installer changed; update this mutation)\n'; INVALID=$((INVALID + 1))
fi

# ── M4 MCP NEVER IDEMPOTENT ─────────────────────────────────────────────────
M4=$(new_tree m4)
M4_ROOT=${M4%/scripts/agent_extensions/install_agent_extensions.sh}
# The anchor carries its preceding statement so it is unique: `if current == want:`
# appears in BOTH mergers (json and toml) and a two-occurrence patch is refused.
if patch "$M4_ROOT/scripts/agent_extensions/agent_ext_mcp_config.py" \
        '    current = container.get(server)
    if current == want:' '    current = container.get(server)
    if False and current == want:' 2>"$MUT/m4.patch"; then
    python3 -m py_compile "$M4_ROOT/scripts/agent_extensions/agent_ext_mcp_config.py" 2>/dev/null || {
        printf 'FAIL M4 invalid mutant syntax\n'; INVALID=$((INVALID + 1)); }
    if HELIX_EXT_INSTALLER="$M4" \
            bash "$SUITE" --quiet >"$MUT/m4.run" 2>&1; then
        printf 'SURVIVED M4 MCP NEVER IDEMPOTENT: the suite stayed GREEN while every MCP run rewrote the config\n'
        SURVIVED=$((SURVIVED + 1))
    else
        killed_by "$MUT/m4.run" 'T15' 'M4 MCP NEVER IDEMPOTENT'
    fi
else
    printf 'INVALID M4: patch anchor not found (the helper changed; update this mutation)\n'; INVALID=$((INVALID + 1))
fi

# ── M5 MCP WRAPPER WRITES ──────────────────────────────────────────────────
M5=$(new_tree m5)
M5_ROOT=${M5%/scripts/agent_extensions/install_agent_extensions.sh}
if patch "$M5_ROOT/scripts/codegraph/codegraph_mcp_serve.sh" \
        'ARGS=(serve --mcp --no-watch --no-telemetry --path "$PROJECT")' \
        'ARGS=(serve --mcp --no-telemetry --path "$PROJECT")' 2>"$MUT/m5.patch"; then
    bash -n "$M5_ROOT/scripts/codegraph/codegraph_mcp_serve.sh" || {
        printf 'FAIL M5 invalid mutant syntax\n'; INVALID=$((INVALID + 1)); }
    if HELIX_EXT_INSTALLER="$M5" \
            bash "$SUITE" --quiet >"$MUT/m5.run" 2>&1; then
        printf 'SURVIVED M5 MCP WRAPPER WRITES: the suite stayed GREEN with --no-watch stripped\n'
        SURVIVED=$((SURVIVED + 1))
    else
        killed_by "$MUT/m5.run" 'T13' 'M5 MCP WRAPPER WRITES'
    fi
else
    printf 'INVALID M5: patch anchor not found (the wrapper changed; update this mutation)\n'; INVALID=$((INVALID + 1))
fi

printf '\nTOTAL: %d killed, %d survived, %d invalid (of 5 mutants)\n' "$KILLED" "$SURVIVED" "$INVALID"
[ "$SURVIVED" -eq 0 ] && [ "$INVALID" -eq 0 ] || exit 1
exit 0
