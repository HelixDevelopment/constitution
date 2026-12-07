#!/usr/bin/env bash
# covenant_clause_assertions_mutation_test.sh — §1.1 paired-mutation test for the compact-vs-canonical
# clause-assertion step of lib/covenant_propagation_engine.sh (data pack covenant_clause_assertions.tsv).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The propagation engine proves the four carrier blocks of an anchor are byte-identical to EACH OTHER.
# The 2026-12-07 review of §11.4.305 found that the compact carrier text contradicted the canonical
# Constitution.md text in clauses (A) and (D) while every propagation gate stayed green. The clause
# assertion step closes that hole for the pinned literals of covenant_clause_assertions.tsv. This test
# rebuilds a throwaway copy of the governance files and the gate, then:
#
#   C0  BASELINE          the real text                                      -> rc 0, CLAUSE-CONSISTENT
#   C1  OLD-A-COMPACT     the old clause (A) compact wording re-planted       -> rc 1, CLAUSE-DIVERGENT (A)
#                         identically in all four carriers (lockstep stays green, so only the clause step can catch it)
#   C2  OLD-D-COMPACT     the old clause (D) compact wording re-planted       -> rc 1, CLAUSE-DIVERGENT (D)
#   C3  OLD-D-CANONICAL   the old canonical (D) narrowing re-planted           -> rc 1, CLAUSE-DIVERGENT (D)
#   C4  NEGATIVE-CONTROL  a harmless identical edit in all four carriers      -> rc 0 (no false refusal, §11.4.201(1))
#   C5  CANON-ABSENT      Constitution.md removed                              -> rc 2 BLIND (never a pass)
#   C6  BAD-ROW           a data-pack row with an out-of-set scope             -> rc 2 BLIND
#   C7  OTHER-ANCHOR      the §11.4.304 gate on the baseline                   -> rc 0 and no CLAUSE line (no rows, no effect)
#   C8  ENGINE-MUTANT     the clause step disabled in the engine copy, C1 run  -> rc 0 (the C1 FAIL comes from the step)
#   C9  CANON-DUPLICATED  the canonical block heading duplicated               -> rc 2 BLIND
#   C10 FOREIGN-ROOT      --root a tree that neither is nor vendors the canon  -> rc 0, CLAUSE-ASSERTIONS-NOT-APPLICABLE
#                         (the synthetic fixtures of the per-anchor §1.1 tests are such trees; no false refusal)
#
# RED first: run against the engine before the clause step existed, C0 (no CLAUSE-CONSISTENT line), C1, C2,
# C3, C5, C6 and C9 fail; that run is recorded in the commit that added the step.
#
# Usage: covenant_clause_assertions_mutation_test.sh
# Exit:  0 every case as expected · 1 a case not as expected · 2 environment error.
# Side-effects: a mktemp sandbox under $TMPDIR, removed on exit. The tracked tree is never edited.
# Dependencies: bash, python3, coreutils. Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
for f in "$REPO/Constitution.md" "$REPO/CLAUDE.md" "$REPO/AGENTS.md" "$REPO/GEMINI.md" "$REPO/QWEN.md" \
         "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$REPO/scripts/lib/gate_env_override.sh" \
         "$HERE/covenant_propagation_anchors.tsv" "$HERE/covenant_clause_assertions.tsv" \
         "$HERE/cm_covenant_114_305_propagation.sh" "$HERE/cm_covenant_114_304_propagation.sh"; do
    [ -f "$f" ] || { echo "ENV: missing $f"; exit 2; }
done
command -v python3 >/dev/null 2>&1 || { echo "ENV: python3 absent"; exit 2; }

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/clause_assert_mut.XXXXXX")" || exit 2
trap 'rm -rf "${TMPD:?}"' EXIT INT TERM
SUM_BEFORE="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" | sha256sum | cut -d' ' -f1)"

build() { # $1 sandbox dir -> fresh copy
    local sb="$1"
    mkdir -p "$sb/scripts/gates/lib" "$sb/scripts/lib"
    cp "$REPO/Constitution.md" "$REPO/CLAUDE.md" "$REPO/AGENTS.md" "$REPO/GEMINI.md" "$REPO/QWEN.md" "$sb/"
    cp "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$sb/scripts/gates/lib/"
    cp "$REPO/scripts/lib/gate_env_override.sh" "$sb/scripts/lib/"
    cp "$HERE/covenant_propagation_anchors.tsv" "$HERE/covenant_clause_assertions.tsv" \
       "$HERE/cm_covenant_114_305_propagation.sh" "$HERE/cm_covenant_114_304_propagation.sh" "$sb/scripts/gates/"
}
# replace OLD with NEW exactly once in each named file (fails the case, not silently, when OLD is absent)
plant() { # $1 old  $2 new  files...
    local old="$1" new="$2"; shift 2
    python3 - "$old" "$new" "$@" <<'PY'
import sys
old, new, files = sys.argv[1], sys.argv[2], sys.argv[3:]
for f in files:
    s = open(f, encoding="utf-8").read()
    n = s.count(old)
    if n != 1:
        print("PLANT: %r found %d times in %s (need exactly 1)" % (old, n, f)); sys.exit(3)
    open(f, "w", encoding="utf-8").write(s.replace(old, new))
PY
}
run_gate() { # $1 sandbox  $2 gate slug -> sets OUT, RC
    OUT="$(cd "$1" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE bash "$1/scripts/gates/cm_covenant_114_${2}_propagation.sh" --root "$1" --quiet 2>&1)"; RC=$?
}
fails=0
expect() { # name want_rc must_match(regex or '') must_not_match(regex or '')
    local name="$1" want="$2" yes="$3" no="$4" ok=1
    [ "$RC" = "$want" ] || ok=0
    if [ -n "$yes" ] && ! grep -qE -- "$yes" <<<"$OUT"; then ok=0; fi
    if [ -n "$no" ] && grep -qE -- "$no" <<<"$OUT"; then ok=0; fi
    if [ "$ok" = 1 ]; then echo "  [ok]   $name (rc $RC)"
    else fails=$((fails + 1)); echo "  [FAIL] $name: rc $RC (want $want), want /$yes/, not /$no/"; sed 's/^/         | /' <<<"$OUT" | tail -8; fi
}
CARRIERS=(CLAUDE.md AGENTS.md GEMINI.md QWEN.md)
NEW_A='linked and contributed to rather than duplicated'
OLD_A='when upstream already has the report or pull request (link and contribute, §11.4.214)'
NEW_D='the deciding evidence for the return is the re-run of the original reproduction'
OLD_D='the mainstream release tag or upstream `main` contains its merge commit (`git merge-base --is-ancestor`)'
NEW_DC='a mainstream release or upstream `main` contains the fix, whichever comes first'
OLD_DC='a mainstream release contains it or, for a dependency consumed by upstream commit, upstream `main` contains it'

echo "== C0 BASELINE"
S="$TMPD/c0"; build "$S"; run_gate "$S" 305
expect C0-baseline 0 'CLAUSE-CONSISTENT .*11\.4\.305' 'CLAUSE-DIVERGENT'

echo "== C1 OLD-A-COMPACT"
S="$TMPD/c1"; build "$S"
if plant "$NEW_A" "$OLD_A" "${CARRIERS[@]/#/$S/}"; then run_gate "$S" 305
    expect C1-old-A 1 'CLAUSE-DIVERGENT .*\(A\)' 'DIVERGENT   '
else fails=$((fails + 1)); echo "  [FAIL] C1 could not plant"; fi

echo "== C2 OLD-D-COMPACT"
S="$TMPD/c2"; build "$S"
if plant "$NEW_D" "$OLD_D" "${CARRIERS[@]/#/$S/}"; then run_gate "$S" 305
    expect C2-old-D-compact 1 'CLAUSE-DIVERGENT .*\(D\)' ''
else fails=$((fails + 1)); echo "  [FAIL] C2 could not plant"; fi

echo "== C3 OLD-D-CANONICAL"
S="$TMPD/c3"; build "$S"
if plant "$NEW_DC" "$OLD_DC" "$S/Constitution.md"; then run_gate "$S" 305
    expect C3-old-D-canonical 1 'CLAUSE-DIVERGENT .*\(D\).*canonical' ''
else fails=$((fails + 1)); echo "  [FAIL] C3 could not plant"; fi

echo "== C4 NEGATIVE-CONTROL"
S="$TMPD/c4"; build "$S"
if plant "$NEW_A" "$NEW_A (an identical editorial aside)" "${CARRIERS[@]/#/$S/}"; then run_gate "$S" 305
    expect C4-negative-control 0 'CLAUSE-CONSISTENT' 'CLAUSE-DIVERGENT'
else fails=$((fails + 1)); echo "  [FAIL] C4 could not plant"; fi

echo "== C5 CANON-ABSENT"
S="$TMPD/c5"; build "$S"; rm -f "${S:?}/Constitution.md"; run_gate "$S" 305
expect C5-canon-absent 2 'BLIND' 'PASS —'

echo "== C6 BAD-ROW"
S="$TMPD/c6"; build "$S"
printf '11.4.305\tA\tsideways\trequire\tanything\n' >>"$S/scripts/gates/covenant_clause_assertions.tsv"; run_gate "$S" 305
expect C6-bad-row 2 'BLIND' 'PASS —'

echo "== C7 OTHER-ANCHOR"
S="$TMPD/c7"; build "$S"; run_gate "$S" 304
expect C7-other-anchor 0 'PASS' 'CLAUSE'

echo "== C8 ENGINE-MUTANT"
S="$TMPD/c8"; build "$S"
if plant '_cpe_clause_rc=0; _cpe_clause_assertions || _cpe_clause_rc=$?' '_cpe_clause_rc=0' "$S/scripts/gates/lib/covenant_propagation_engine.sh" \
   && plant "$NEW_A" "$OLD_A" "${CARRIERS[@]/#/$S/}"; then run_gate "$S" 305
    expect C8-engine-mutant-survives-old-A 0 'PASS' 'CLAUSE-DIVERGENT'
else fails=$((fails + 1)); echo "  [FAIL] C8 could not plant"; fi

echo "== C9 CANON-DUPLICATED"
S="$TMPD/c9"; build "$S"
printf '\n### §11.4.305 — duplicated heading\n\nbody\n' >>"$S/Constitution.md"; run_gate "$S" 305
expect C9-canon-duplicated 2 'BLIND' 'PASS —'

echo "== C10 FOREIGN-ROOT"
S="$TMPD/c10"; build "$S"; F="$TMPD/c10_foreign"; mkdir -p "$F"
cp "$S"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$F/"
OUT="$(cd "$F" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE bash "$S/scripts/gates/cm_covenant_114_305_propagation.sh" --root "$F" --quiet 2>&1)"; RC=$?
expect C10-foreign-root 0 'CLAUSE-ASSERTIONS-NOT-APPLICABLE' 'CLAUSE-DIVERGENT|CLAUSE-CONSISTENT'

SUM_AFTER="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" | sha256sum | cut -d' ' -f1)"
if [ "$SUM_BEFORE" = "$SUM_AFTER" ]; then echo "  [ok]   UNTOUCHED: tracked files byte-identical before and after"
else fails=$((fails + 1)); echo "  [FAIL] UNTOUCHED: a tracked file changed during the test"; fi

if [ "$fails" -eq 0 ]; then echo "PASS: compact-vs-canonical clause assertions — every case as expected"; exit 0; fi
echo "FAIL: $fails case(s) not as expected"; exit 1
