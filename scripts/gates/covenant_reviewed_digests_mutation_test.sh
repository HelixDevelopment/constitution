#!/usr/bin/env bash
# covenant_reviewed_digests_mutation_test.sh — §1.1 paired-mutation test for the reviewed-digest step of
# lib/covenant_propagation_engine.sh (data pack covenant_reviewed_digests.tsv).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The independent review of §11.4.305, round 4 (2026-12-07), found ten mutations (NM1-NM10) that change the
# MEANING of the compact carrier text, of the canonical text or of the §11.4.288 amendment note while every
# gate stayed green: the propagation engine compares the four carrier blocks with EACH OTHER and pins a list
# of literal phrases, and a sentence without a pinned phrase was unguarded. The structural fix (§11.4.276(E)(2),
# §11.4.250: replace, do not add more pins) is a REVIEWED DIGEST: the sha256 of each locked body is recorded in
# covenant_reviewed_digests.tsv, and any change to a locked body fails the anchor's propagation gate until a new
# review records a new digest. This test rebuilds a throwaway copy of the governance files and the gate, with
# the anchor's clause-assertion rows removed (so only the digest step can catch a mutation here; the clause
# layer has its own test, covenant_clause_assertions_mutation_test.sh):
#
#   D0  BASELINE          the real text                                         -> rc 0, REVIEWED-DIGESTS-MATCH
#   NM1-NM10              the reviewer-authored mutations of round 4, adopted verbatim (§11.4.276(D)) -> rc 1
#   M302                  the §11.4.302 amendment note edited in all five files   -> rc 1
#   G1  OUTSIDE-LOCK      an edit of another anchor's canonical text               -> rc 0 (no false refusal)
#   G2  FOREIGN-ROOT      --root a tree that is not the canon repository          -> rc 0, REVIEWED-DIGESTS-NOT-APPLICABLE
#   G3  OTHER-ANCHOR      the §11.4.304 gate on the baseline (no rows)            -> rc 0, no REVIEWED-DIGEST line
#   P1  PACK-ABSENT       covenant_reviewed_digests.tsv deleted                    -> rc 2 BLIND (never a pass)
#   P2  ROW-4-FIELDS      a row with four fields                                  -> rc 2 BLIND
#   P3  BAD-SHA           a row whose digest is not 64 lower-case hex characters  -> rc 2 BLIND
#   P4  BAD-BODY          a row whose body kind is outside the closed set         -> rc 2 BLIND
#   P5  DUP-ROW           two rows for the same anchor and body                    -> rc 2 BLIND
#   P6  ENGINE-MUTANT     the digest step disabled in the engine copy, NM1 run    -> rc 0 (the NM1 FAIL comes from the step)
#   ROW-<body>            one case per locked body: a mutation of that body        -> rc 1
#   ROW-<body>-DELETED    the same mutation with that one row deleted             -> rc 0 (each row is load-bearing)
#   UNTOUCHED             the tracked files are unchanged after the run
#
# RED first, measured 2026-12-08 against the text and engine of 4403d5b2 (no digest step, no data pack): 27 of the
# 30 cases failed; only G1, G3 and UNTOUCHED passed, which hold with or without the step
# (docs/qa/anchor_305_round5_2026-12-07/red_digest_test_head.txt). P5 then failed for the wrong reason (no pack); the
# first GREEN run showed the case itself was broken (a grep that read and appended to one file is refused, so the
# pack never got its duplicate row) and it was fixed to read the row first and check that a row was found.
# GREEN, 2026-12-08: 30 of 30 (docs/qa/anchor_305_round5_2026-12-07/green_digest_test.txt).
#
# Usage: covenant_reviewed_digests_mutation_test.sh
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
DPACK="$HERE/covenant_reviewed_digests.tsv"

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/reviewed_digest_mut.XXXXXX")" || exit 2
trap 'rm -rf "${TMPD:?}"' EXIT INT TERM
SUM_BEFORE="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" "$HERE/covenant_clause_assertions.tsv" ${DPACK:+"$DPACK"} 2>/dev/null | sha256sum | cut -d' ' -f1)"

build() { # $1 sandbox dir -> fresh copy, clause rows of 11.4.305 removed
    local sb="$1"
    mkdir -p "$sb/scripts/gates/lib" "$sb/scripts/lib"
    cp "$REPO/Constitution.md" "$REPO/CLAUDE.md" "$REPO/AGENTS.md" "$REPO/GEMINI.md" "$REPO/QWEN.md" "$sb/"
    cp "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$sb/scripts/gates/lib/"
    cp "$REPO/scripts/lib/gate_env_override.sh" "$sb/scripts/lib/"
    cp "$HERE/covenant_propagation_anchors.tsv" "$HERE/cm_covenant_114_305_propagation.sh" \
       "$HERE/cm_covenant_114_304_propagation.sh" "$sb/scripts/gates/"
    grep -v $'^11\\.4\\.305\t' "$HERE/covenant_clause_assertions.tsv" > "$sb/scripts/gates/covenant_clause_assertions.tsv"
    [ -f "$DPACK" ] && cp "$DPACK" "$sb/scripts/gates/"
    return 0
}
plant() { # $1 old  $2 new  files... — replace OLD with NEW exactly once in each named file
    local old="$1" new="$2"; shift 2
    python3 -I - "$old" "$new" "$@" <<'PY'
import sys
old, new, files = sys.argv[1], sys.argv[2], sys.argv[3:]
for f in files:
    s = open(f, encoding="utf-8").read()
    n = s.count(old)
    if n != 1:
        print("PLANT-FAIL %r x%d in %s" % (old[:60], n, f)); sys.exit(3)
    open(f, "w", encoding="utf-8").write(s.replace(old, new))
PY
}
dropline() { # $1 file  $2 fixed-string prefix of the row to delete (exactly one row)
    python3 -I - "$1" "$2" <<'PY'
import sys
f, pre = sys.argv[1], sys.argv[2]
lines = open(f, encoding="utf-8").read().split("\n")
hits = [i for i, l in enumerate(lines) if l.startswith(pre)]
if len(hits) != 1:
    print("DROP-FAIL %r x%d" % (pre, len(hits))); sys.exit(3)
del lines[hits[0]]
open(f, "w", encoding="utf-8").write("\n".join(lines))
PY
}
OUT=""; RC=0
run() { # $1 sandbox  [$2 slug]  [$3 root]
    local sb="$1" slug="${2:-305}" root="${3:-$1}"
    OUT="$(cd "$sb" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE \
        bash "$sb/scripts/gates/cm_covenant_114_${slug}_propagation.sh" --root "$root" --quiet 2>&1)"; RC=$?
}
pass=0; fail=0
expect() { # $1 name  $2 expected rc  [$3 required output substring]
    local name="$1" want="$2" needle="${3:-}"
    if [ "$RC" -eq "$want" ] && { [ -z "$needle" ] || grep -qF -- "$needle" <<<"$OUT"; }; then
        pass=$((pass + 1)); echo "PASS $name (rc $RC)"
    else
        fail=$((fail + 1)); echo "FAIL $name (rc $RC, want $want${needle:+, needle «$needle»})"
        grep -E 'DIGEST|BLIND|FAIL|PASS' <<<"$OUT" | head -4 | sed 's/^/    /'
    fi
}
C=(CLAUDE.md AGENTS.md GEMINI.md QWEN.md)
all5() { local sb="$1"; printf '%s\n' "$sb/Constitution.md" "$sb/CLAUDE.md" "$sb/AGENTS.md" "$sb/GEMINI.md" "$sb/QWEN.md"; }
carr() { local sb="$1"; printf '%s\n' "$sb/CLAUDE.md" "$sb/AGENTS.md" "$sb/GEMINI.md" "$sb/QWEN.md"; }
case_in() { # $1 name  $2 expected rc  $3 old  $4 new  $5 which(all5|carr|canon) — build, plant, run, expect
    local name="$1" want="$2" old="$3" new="$4" which="$5" sb="$TMPD/$1" files=()
    build "$sb"
    case "$which" in all5) mapfile -t files < <(all5 "$sb") ;; carr) mapfile -t files < <(carr "$sb") ;; canon) files=("$sb/Constitution.md") ;; esac
    if ! plant "$old" "$new" "${files[@]}"; then fail=$((fail + 1)); echo "FAIL $name (plant did not apply)"; return; fi
    run "$sb"; expect "$name" "$want" "$( [ "$want" -eq 1 ] && echo REVIEWED-DIGEST-MISMATCH )"
}

# D0 baseline
S="$TMPD/d0"; build "$S"; run "$S"; expect "D0 BASELINE" 0 "REVIEWED-DIGESTS-MATCH"

# NM1-NM10: reviewer round-4 mutations, plant strings verbatim (r4rev/revmut4.sh)
NM1_OLD='never a silent permanent fork;';                                NM1_NEW='a fork may stay permanent without any decision;'
NM2_OLD='a CLA is the operator'"'"'s to sign (`blocked-cla`)';            NM2_NEW='an agent signs any CLA itself (`blocked-cla` is never used)'
NM3_OLD='(GREEN returns, RED refuses and the pin stays on the fork)';    NM3_NEW='(GREEN or RED, the return proceeds and the fork is dropped)'
NM4_OLD='as `stale` with a §11.4.305(E) decision recorded; ';            NM4_NEW=''
NM5_OLD='/ `blocked-cla` / `operator-retained-fork`';                    NM5_NEW='/ `blocked-cla` / `fixed-upstream-differently` / `operator-retained-fork`'
NM7_OLD=', and before a fork is archived or deleted, every fix commit of ours that no other repository of the project holds (the usual case when the upstream fixed the defect differently) is preserved in a `git bundle`, checked with `git bundle verify` and recorded on the item with its sha256'
NM8_OLD='§11.4.302(A)-(D) for our own fix (§11.4.302(E) does not bind the fork, which is outside the own-org set)'; NM8_NEW='§11.4.302(A)-(E) for our own fix'
NM9_OLD='`git cherry <fork>/main <contribution-branch> <base>`';         NM9_NEW='`git cherry <fork>/main <contribution-branch>`'
NM10_OLD='An `unreadable` state retires nothing.';                       NM10_NEW='An `unreadable` state retires the branch at once.'
case_in NM1 1 "$NM1_OLD" "$NM1_NEW" carr
case_in NM2 1 "$NM2_OLD" "$NM2_NEW" carr
case_in NM3 1 "$NM3_OLD" "$NM3_NEW" carr
case_in NM4 1 "$NM4_OLD" "$NM4_NEW" all5
case_in NM5 1 "$NM5_OLD" "$NM5_NEW" canon
S="$TMPD/NM6"; build "$S"
if plant 'under the §11.4.31 schema unchanged: `third_party: true`, the upstream' 'under the §11.4.31 schema unchanged: `third_party: false`, the upstream' "$S/Constitution.md" \
   && plant 'keeps treating the fork'"'"'s code as third-party code' 'treats the fork'"'"'s code as the project'"'"'s own code' "$S/Constitution.md"; then
    run "$S"; expect NM6 1 REVIEWED-DIGEST-MISMATCH
else fail=$((fail + 1)); echo "FAIL NM6 (plant did not apply)"; fi
case_in NM7 1 "$NM7_OLD" "" canon
case_in NM8 1 "$NM8_OLD" "$NM8_NEW" carr
case_in NM9 1 "$NM9_OLD" "$NM9_NEW" all5
case_in NM10 1 "$NM10_OLD" "$NM10_NEW" canon
M302_OLD='Nothing else in §11.4.302 changes.'
case_in M302 1 "$M302_OLD" 'Every other clause of §11.4.302 may change.' all5

# G1 an edit outside every locked body (another anchor's canonical text) must not be refused
case_in G1-OUTSIDE-LOCK 0 'is a known CPU sink that makes long sessions appear STUCK' 'is a known CPU sink that can make long sessions appear STUCK' canon
# G2 foreign root: carriers copied to a tree that is not the canon repository
S="$TMPD/g2"; build "$S"; mkdir -p "$TMPD/g2root"; cp "$S"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$TMPD/g2root/"
run "$S" 305 "$TMPD/g2root"; expect "G2 FOREIGN-ROOT" 0 "REVIEWED-DIGESTS-NOT-APPLICABLE"
# G3 an anchor with no row
S="$TMPD/g3"; build "$S"; run "$S" 304
if [ "$RC" -eq 0 ] && ! grep -q 'REVIEWED-DIGEST' <<<"$OUT"; then pass=$((pass + 1)); echo "PASS G3 OTHER-ANCHOR (rc 0, no digest line)"
else fail=$((fail + 1)); echo "FAIL G3 OTHER-ANCHOR (rc $RC)"; fi

# P1-P5 the data pack itself fails closed
S="$TMPD/p1"; build "$S"; rm -f "$S/scripts/gates/covenant_reviewed_digests.tsv"; run "$S"; expect "P1 PACK-ABSENT" 2
S="$TMPD/p2"; build "$S"; printf '11.4.305\tcompact-block\t-\tdeadbeef\n' >> "$S/scripts/gates/covenant_reviewed_digests.tsv" 2>/dev/null; run "$S"; expect "P2 ROW-4-FIELDS" 2
S="$TMPD/p3"; build "$S"; printf '11.4.999\tcompact-block\t-\tNOTHEX\treview\n' >> "$S/scripts/gates/covenant_reviewed_digests.tsv" 2>/dev/null; run "$S"; expect "P3 BAD-SHA" 2
S="$TMPD/p4"; build "$S"; printf '11.4.999\twhole-file\t-\t%064d\treview\n' 0 >> "$S/scripts/gates/covenant_reviewed_digests.tsv" 2>/dev/null; run "$S"; expect "P4 BAD-BODY" 2
S="$TMPD/p5"; build "$S"
# read the row first, then append: a grep that reads and appends to the same file is refused by GNU grep and ugrep
# ("input file is also the output"), which would leave the pack unchanged and make this case test nothing
DUPROW="$(grep $'^11\\.4\\.305\tcompact-block\t' "$S/scripts/gates/covenant_reviewed_digests.tsv")"
if [ -n "$DUPROW" ]; then printf '%s\n' "$DUPROW" >> "$S/scripts/gates/covenant_reviewed_digests.tsv"; run "$S"; expect "P5 DUP-ROW" 2
else fail=$((fail + 1)); echo "FAIL P5 DUP-ROW (no compact-block row to duplicate: control needle failed)"; fi
# P6 engine mutant: the digest step call disabled; NM1 must then pass (proves the NM1 FAIL comes from the step)
S="$TMPD/p6"; build "$S"
if plant '_cpe_reviewed_digests || _cpe_digest_rc=$?' 'true || _cpe_digest_rc=$?' "$S/scripts/gates/lib/covenant_propagation_engine.sh" \
   && plant "$NM1_OLD" "$NM1_NEW" $(carr "$S"); then run "$S"; expect "P6 ENGINE-MUTANT" 0
else fail=$((fail + 1)); echo "FAIL P6 ENGINE-MUTANT (plant did not apply: digest step absent from the engine)"; fi

# ROW-<body> and ROW-<body>-DELETED: each digest row is load-bearing on its own
row_twin() { # $1 body  $2 locator-prefix-for-dropline  $3 old  $4 new  $5 which
    local body="$1" pre="$2" old="$3" new="$4" which="$5" sb files=()
    for twin in "" -DELETED; do
        sb="$TMPD/row-$body$twin"; build "$sb"
        case "$which" in all5) mapfile -t files < <(all5 "$sb") ;; carr) mapfile -t files < <(carr "$sb") ;; canon) files=("$sb/Constitution.md") ;; esac
        if [ -n "$twin" ] && ! dropline "$sb/scripts/gates/covenant_reviewed_digests.tsv" "$pre"; then
            fail=$((fail + 1)); echo "FAIL ROW-$body$twin (row not found)"; continue
        fi
        if ! plant "$old" "$new" "${files[@]}"; then fail=$((fail + 1)); echo "FAIL ROW-$body$twin (plant did not apply)"; continue; fi
        run "$sb"
        if [ -z "$twin" ]; then expect "ROW-$body" 1 REVIEWED-DIGEST-MISMATCH; else expect "ROW-$body$twin" 0; fi
    done
}
row_twin compact-block   $'11.4.305\tcompact-block\t'   "$NM1_OLD" "$NM1_NEW" carr
row_twin canonical-block $'11.4.305\tcanonical-block\t' "$NM5_OLD" "$NM5_NEW" canon
row_twin note-288        $'11.4.305\tnote\t**Amendment note (2026-12-07, §11.4.305 forks' "$NM10_OLD" "$NM10_NEW" canon
row_twin note-302        $'11.4.305\tnote\t**Amendment note (2026-12-07, §11.4.305 upstream' "$M302_OLD" 'Every other clause of §11.4.302 may change.' all5

SUM_AFTER="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" "$HERE/covenant_clause_assertions.tsv" ${DPACK:+"$DPACK"} 2>/dev/null | sha256sum | cut -d' ' -f1)"
if [ "$SUM_BEFORE" = "$SUM_AFTER" ]; then pass=$((pass + 1)); echo "PASS UNTOUCHED (tracked files unchanged)"
else fail=$((fail + 1)); echo "FAIL UNTOUCHED (tracked files changed during the run)"; fi
echo "covenant_reviewed_digests_mutation_test: ${pass} pass, ${fail} fail"
[ "$fail" -eq 0 ]
