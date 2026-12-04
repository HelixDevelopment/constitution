#!/usr/bin/env bash
# Black-box test for gen_lumenignore.py, validated through the REAL lumen walker.
# Builds a fixture repo, generates .lumenignore, runs `lumen index` against a
# stub embedder, and asserts the exact set of files lumen indexed.
# Usage: LUMEN_BIN=/path/to/lumen bash test_gen_lumenignore.sh   (exit 0 = PASS)
#        LUMENIGNORE_TEST_TOPO_FORCE=absent   force the absent-topology path (used by the M1 self-check)
#        GEN_OVERRIDE=<file>                  use another generator      (used by the M2 self-check)
# Exit: 0 PASS, 1 FAIL, 77 SKIP carrying a closed section 11.4.69 reason code (last line `SKIP reason=<code>`).
#
# TOPOLOGY: the whole suite asserts gen_lumenignore.py THROUGH the REAL lumen walker, so the real lumen
# binary is its required topology. When it is absent nothing about the generator has been disproved, and a
# FAIL there makes the full suite impossible to green on a clean host (which trains people to ignore red);
# section 11.4.69 therefore requires a visible SKIP with a closed reason code, never a PASS -- and never a
# silent pass. This settles the question the earlier comment recorded as "pending operator decision O3" in
# favour of the section 11.4.69 house rule: an absent external tool is `hardware_not_present`, the same code
# the codegraph suites use for "node is not on PATH" (the CON-636 precedent).
# A SKIP never hides a real failure: M1/M2 below prove both directions (removing the skip logic makes M1
# fail; a broken generator with the topology PRESENT still FAILs), and every real assertion runs whenever
# the topology IS present.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
GEN="${GEN_OVERRIDE:-$HERE/../gen_lumenignore.py}"
LUMEN_BIN=${LUMEN_BIN:-$(ls -d "$HOME"/.claude-shared/plugins/cache/claude-plugins-official/lumen/*/bin/lumen-linux-amd64 2>/dev/null | tail -1)}
# ---- required topology, measured ONCE, independently of the code under test -----------------------
TOPO=ok; TOPO_WHY=""
if [ "${LUMENIGNORE_TEST_TOPO_FORCE:-}" = absent ]; then
    TOPO=hardware_not_present; TOPO_WHY="LUMENIGNORE_TEST_TOPO_FORCE=absent (test hook: exercise the absent-topology path)"
elif [ ! -x "${LUMEN_BIN:-}" ]; then
    TOPO=hardware_not_present; TOPO_WHY="the real lumen binary is not installed (LUMEN_BIN=${LUMEN_BIN:-unset})"
fi
if [ "$TOPO" != ok ]; then
    # Fail-closed on the reason code itself (the scripts/codegraph/tests/lib_test.sh t_skip precedent): a
    # code outside the closed section 11.4.69 set is a HARNESS defect, reported as a FAIL, so no invented
    # reason -- and no blanket skip that keeps the code "ok" -- can ever look legitimate.
    case "$TOPO" in
        geo_restricted|operator_attended|hardware_not_present|topology_unsupported|\
        network_unreachable_external|feature_disabled_by_config|artifact_not_yet_built) ;;
        *) echo "FAIL: SKIP refused: reason '${TOPO}' is outside the closed section 11.4.69 set" >&2; exit 1 ;;
    esac
    # rc 77 is the full-suite runner's SKIP verdict; its last non-empty output line carries the reason.
    echo "SKIP: gen_lumenignore.py cannot be validated end to end: ${TOPO_WHY}; set LUMEN_BIN=/path/to/lumen"
    echo "SKIP reason=${TOPO}"
    exit 77
fi
echo "topology ok LUMEN_BIN=$LUMEN_BIN"
W=$(mktemp -d "${TMPDIR:-/tmp}/lumenignore_test.XXXXXX"); FP=""
# An unchecked mktemp left W empty and the fixture was written under / (review
# finding F089-1, section 11.4.287(C)(3)): stop before anything is written.
[ -n "$W" ] && [ -d "$W" ] || { echo "FAIL: mktemp -d failed under ${TMPDIR:-/tmp}; nothing written" >&2; exit 2; }
cleanup() { [ -n "$FP" ] && kill "$FP" 2>/dev/null; [ -n "${W:-}" ] && rm -rf "${W:?}"; }
trap cleanup EXIT
fail=0; ok() { echo "PASS: $*"; }; bad() { echo "FAIL: $*"; fail=1; }

R=$W/repo; mkdir -p "$R"/{src_first,third,dev/keep/big_data,dev/drop,docs/qa}
echo "# readme" > "$R/README.md"
printf 'package a\nfunc A() int { return 1 }\n' > "$R/src_first/a.go"
printf 'package b\nfunc B() int { return 2 }\n' > "$R/third/b.go"
printf 'def c():\n    return 3\n' > "$R/dev/keep/c.py"
printf 'def d():\n    return 4\n' > "$R/dev/drop/d.py"
echo '{"k": 1}' > "$R/dev/keep/big_data/e.json"
echo 'function f(){return 5}' > "$R/dev/keep/gen.min.js"
echo "# x" > "$R/docs/x.md"; echo '{"r": 1}' > "$R/docs/qa/r.json"; echo "# n" > "$R/docs/qa/n.md"
cat > "$W/scope.json" <<'EOF'
{"allow": ["src_first", "dev/keep", "docs"],
 "deny": ["dev/keep/big_data/", "**/*.min.js", "docs/qa/**/*.json"],
 "root_files": true}
EOF

# 1. generator runs and is deterministic
python3 "$GEN" --repo "$R" --scope "$W/scope.json" --out "$W/a.ignore" || bad "generator exit"
python3 "$GEN" --repo "$R" --scope "$W/scope.json" --out "$W/b.ignore"
cmp -s "$W/a.ignore" "$W/b.ignore" && ok "deterministic output" || bad "non-deterministic output"
cp "$W/a.ignore" "$R/.lumenignore"

# 2. no catch-all pattern (lumen would refuse the root)
grep -qxE '\*|\*\*|\*\*/\*|/\*' "$R/.lumenignore" && bad "catch-all pattern emitted" || ok "no catch-all pattern"

# 3. real lumen walk: exact indexed set
PORT=$((20000 + RANDOM % 20000))
python3 "$HERE/fake_ollama.py" "$PORT" testmodel 8 >/dev/null 2>&1 & FP=$!
for _ in $(seq 50); do curl -s "http://127.0.0.1:$PORT/api/tags" >/dev/null && break; sleep 0.1; done
env XDG_DATA_HOME="$W/xdg" XDG_CONFIG_HOME="$W/cfg" OLLAMA_HOST="http://127.0.0.1:$PORT" \
    LUMEN_EMBED_MODEL=testmodel LUMEN_EMBED_DIMS=8 LUMEN_EMBED_CTX=512 \
    "$LUMEN_BIN" index "$R" > "$W/index.out" 2>&1 || { bad "lumen index failed: $(tail -2 "$W/index.out")"; }
DB=$(find "$W/xdg" -name index.db | head -1)
python3 -c "import sqlite3,sys;[print(r[0]) for r in sqlite3.connect(sys.argv[1]).execute('select relative_path from project_files order by 1')]" "$DB" > "$W/got.txt" 2>/dev/null
printf '%s\n' README.md dev/keep/c.py docs/qa/n.md docs/x.md src_first/a.go | sort > "$W/want.txt"
sort -o "$W/got.txt" "$W/got.txt"
# control needle: the instrument must see a file we know is indexed
grep -qx src_first/a.go "$W/got.txt" && ok "control needle visible" || bad "control needle missing (instrument blind)"
if cmp -s "$W/want.txt" "$W/got.txt"; then ok "lumen indexed exactly the scoped set"; else bad "indexed set differs: $(diff "$W/want.txt" "$W/got.txt" | tr '\n' ' ')"; fi

# ---- 4. paired section 1.1 mutation: the SKIP/FAIL split is load-bearing ---------------------------
# This suite now SKIPs when its topology is absent, so the SKIP must never become a way to hide a real
# failure. Prove BOTH directions by re-running this suite on itself (recursion guarded by
# LUMENIGNORE_TEST_SELFTEST=1):
#   M1  topology forced ABSENT      -> "SKIP reason=hardware_not_present", exit 77, and NEVER a PASS.
#       Reverting the skip logic (the old exit 2, or a bare FAIL) makes M1 fail: that is the mutation.
#   M2  topology PRESENT, generator BROKEN (emits a catch-all) -> "RESULT: FAIL", exit 1, never a SKIP.
if [ "${LUMENIGNORE_TEST_SELFTEST:-0}" = 1 ]; then
    echo "SKIP: M1/M2 self-checks (this run IS the child of a self-check; LUMENIGNORE_TEST_SELFTEST=1)"
else
    SELF="$HERE/$(basename "$0")"
    out1="$(LUMENIGNORE_TEST_SELFTEST=1 LUMENIGNORE_TEST_TOPO_FORCE=absent bash "$SELF" 2>&1)"; r1=$?
    printf '%s\n' "$out1" | grep -q 'SKIP reason=hardware_not_present' && a1=0 || a1=1
    [ "$r1" -eq 77 ] && a2=0 || a2=1
    printf '%s\n' "$out1" | grep -q 'RESULT: PASS' && a3=1 || a3=0     # a SKIP must never read as a PASS
    BROKEN="$W/broken_gen.sh"
    GEN="$GEN" cat > "$BROKEN" <<'EOS'
#!/bin/sh
# broken generator for the M2 self-check: it calls the real one, then appends a catch-all pattern
# that lumen would refuse, so the suite must report FAIL (never SKIP) with the topology PRESENT.
out=""; prev=""
for a in "$@"; do [ "$prev" = "--out" ] && out="$a"; prev="$a"; done
python3 "$GEN" "$@" || exit $?
[ -n "$out" ] && printf '**\n' >> "$out"
exit 0
EOS
    chmod +x "$BROKEN"
    out2="$(LUMENIGNORE_TEST_SELFTEST=1 LUMEN_BIN="$LUMEN_BIN" GEN_OVERRIDE="$BROKEN" bash "$SELF" 2>&1)"; r2=$?
    printf '%s\n' "$out2" | grep -q 'RESULT: FAIL' && b1=0 || b1=1
    [ "$r2" -eq 1 ] && b2=0 || b2=1
    t=$((a1 + a2 + a3 + b1 + b2))
    if [ "$t" -eq 0 ]; then
        ok "absent topology SKIPs with a closed reason (exit 77, never PASS) while a broken generator still FAILs (exit 1)"
    else
        bad "SKIP/FAIL split not load-bearing (skip_line=$a1 exit77=$a2 not_pass=$a3 fail_line=$b1 exit1=$b2) child1=[$(printf '%s\n' "$out1" | grep -E '^SKIP|^RESULT|^SUMMARY' | tr '\n' ';')] child2=[$(printf '%s\n' "$out2" | grep -E '^RESULT|^FAIL' | tr '\n' ';')]"
    fi
fi

[ $fail -eq 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL"
exit $fail
