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
#   ROW-<body>-DELETED    the same mutation with that one row deleted             -> rc 0 for a note row (each row is
#                         load-bearing); rc 1 from the row floor alone for a block row
#   EM1-EM4, TM1, ROLE-*  see the structural re-scope note below
#   UNTOUCHED             the tracked files are unchanged after the run
#
# RED first, measured 2026-12-08 against the text and engine of 4403d5b2 (no digest step, no data pack): 27 of the
# 30 cases failed; only G1, G3 and UNTOUCHED passed, which hold with or without the step
# (docs/qa/anchor_305_round5_2026-12-07/red_digest_test_head.txt). P5 then failed for the wrong reason (no pack); the
# first GREEN run showed the case itself was broken (a grep that read and appended to one file is refused, so the
# pack never got its duplicate row) and it was fixed to read the row first and check that a row was found.
# GREEN, 2026-12-08: 30 of 30 (docs/qa/anchor_305_round5_2026-12-07/green_digest_test.txt).
# Structural re-scope, 2026-12-08 (vehicle anchor2): cases added — EM1 note in the carriers only, EM2 note duplicated,
# EM3 canonical block duplicated, EM4 root reached through a symlinked parent (coverage the round-5 test lacked; EM1-EM3
# hold on the 4a941797 engine as well, so they close a test gap, not an engine defect), TM1 every row of the anchor
# deleted (row floor), and ROLE-* (recorder role {producer: | independent-review: }, CPE_REQUIRE_INDEPENDENT_DIGESTS=1).
# The ROW-*-DELETED twin of a block row now expects rc 1 from the row floor and no MISMATCH line. The sandbox engine copy
# has the compact-excerpt call removed (that layer has its own test). The NM1-NM3 and NM8 plants were retargeted to the
# same clause in the excerpt text. RED: this test against the engine and pack of 4a941797 failed 12 of 39 cases — the
# floor (ROW-canonical-block-DELETED) and three ROLE cases RED as intended; NM1-NM3, P6, ROW-compact-block, EM4 and TM1
# could not plant on the old text (docs/qa/anchor_305_structural_2026-12-08/red_digest_test_on_4a941797_engine.txt).
# GREEN: 39 of 39 (green_digest_test.txt there). Engine mutants OM1-OM3 (floor off, role check off, strict switch
# ignored) are each killed by this test (own_engine_mutants.txt there).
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
    # This test isolates the reviewed-digest layer: the compact-excerpt call is removed from the sandbox ENGINE COPY
    # (covenant_compact_excerpts_mutation_test.sh tests that layer); a removal that does not apply fails the run.
    plant '_cpe_excerpt_rc=0; _cpe_compact_excerpts || _cpe_excerpt_rc=$?' '_cpe_excerpt_rc=0' \
        "$sb/scripts/gates/lib/covenant_propagation_engine.sh" >/dev/null || { echo "ENV: could not isolate the digest layer"; exit 2; }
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
NM1_OLD='A register row in an open lifecycle state that is past its expiry with no such decision is a defect, never a quiet default.'; NM1_NEW='A register row may stay past its expiry without any decision.'
NM2_OLD='a contributor licence agreement is the operator'"'"'s to sign, never an agent'"'"'s'; NM2_NEW='an agent signs any contributor licence agreement itself'
NM3_OLD='RED for any row means that defect is not gone from mainstream, the return is refused, the pin stays on the fork'; NM3_NEW='RED for any row is recorded, the return proceeds and the fork is dropped'
NM4_OLD='as `stale` with a §11.4.305(E) decision recorded; ';            NM4_NEW=''
NM5_OLD='/ `blocked-cla` / `operator-retained-fork`';                    NM5_NEW='/ `blocked-cla` / `fixed-upstream-differently` / `operator-retained-fork`'
NM7_OLD=', and before a fork is archived or deleted, every fix commit of ours that no other repository of the project holds (the usual case when the upstream fixed the defect differently) is preserved in a `git bundle`, checked with `git bundle verify` and recorded on the item with its sha256'
NM8_OLD='§11.4.302(E) does not bind the fork, which is outside the own-org set'; NM8_NEW='§11.4.302(E) binds the fork as well'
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
        if [ -z "$twin" ]; then expect "ROW-$body" 1 REVIEWED-DIGEST-MISMATCH
        else
            case "$body" in
                # a block row deleted: the row floor (TM1) refuses the pack, and no digest catches the mutation itself
                canonical-block|compact-block)
                    if [ "$RC" -eq 1 ] && grep -qF REVIEWED-DIGESTS-ROWS-MISSING <<<"$OUT" && ! grep -qF REVIEWED-DIGEST-MISMATCH <<<"$OUT"; then
                        pass=$((pass + 1)); echo "PASS ROW-$body$twin (rc 1, row floor only, no digest mismatch)"
                    else fail=$((fail + 1)); echo "FAIL ROW-$body$twin (rc $RC; want rc 1 from the row floor and no digest mismatch)"; fi ;;
                *) expect "ROW-$body$twin" 0 ;;
            esac
        fi
    done
}
row_twin compact-block   $'11.4.305\tcompact-block\t'   "$NM1_OLD" "$NM1_NEW" carr
row_twin canonical-block $'11.4.305\tcanonical-block\t' "$NM5_OLD" "$NM5_NEW" canon
row_twin note-288        $'11.4.305\tnote\t**Amendment note (2026-12-07, §11.4.305 forks' "$NM10_OLD" "$NM10_NEW" canon
row_twin note-302        $'11.4.305\tnote\t**Amendment note (2026-12-07, §11.4.305 upstream' "$M302_OLD" 'Every other clause of §11.4.302 may change.' all5

# ── Structural re-scope (2026-12-08, vehicle anchor-upstream-fork-structural): the round-5 review found four engine
# mutants that this test did not kill (EM1-EM4), an empty pack that read as "no lock" (TM1) and producer-recorded
# digests printed as "reviewed" (dossier DS-5). Each case below fails on the mutant or the old engine and passes on
# the fixed one (RED and GREEN recorded in docs/qa/anchor_305_structural_2026-12-08/).
NOTE288='**Amendment note (2026-12-07, §11.4.305 forks and upstream contribution branches).**'
# EM1: the amendment note edited in the four carriers only (Constitution.md untouched) must FAIL
case_in EM1-NOTE-CARRIERS-ONLY 1 "$NOTE288" "$NOTE288 Carrier-only edit." carr
# EM2: a second, mutated copy of the note line in all five files (the original stays) must FAIL
S="$TMPD/em2"; build "$S"
if python3 -I - "$NOTE288" $(all5 "$S") <<'PY2'
import sys
pre, files = sys.argv[1], sys.argv[2:]
for f in files:
    lines = open(f, encoding="utf-8").read().split("\n")
    hit = [l for l in lines if l.startswith(pre)]
    if len(hit) != 1: print("EM2-PLANT-FAIL", f, len(hit)); sys.exit(3)
    lines.append(hit[0].replace("An `unreadable` state retires nothing.", "An `unreadable` state retires the branch at once."))
    open(f, "w", encoding="utf-8").write("\n".join(lines))
PY2
then run "$S"; expect "EM2-NOTE-DUPLICATED" 1 REVIEWED-DIGEST-MISMATCH
else fail=$((fail + 1)); echo "FAIL EM2-NOTE-DUPLICATED (plant did not apply)"; fi
# EM3: the canonical block duplicated in Constitution.md must be BLIND in the digest step (clause rows are removed here)
S="$TMPD/em3"; build "$S"
if python3 -I - "$S/Constitution.md" <<'PY3'
import re, sys
f = sys.argv[1]; s = open(f, encoding="utf-8").read()
m = re.search(r"(?m)^### §11\.4\.305 — .*?(?=^### §|^## |\Z)", s, re.S)
if not m: print("EM3-PLANT-FAIL"); sys.exit(3)
open(f, "w", encoding="utf-8").write(s + "\n" + m.group(0))
PY3
then run "$S"; expect "EM3-CANONICAL-DUPLICATED" 2 "exactly one needed for the digest"
else fail=$((fail + 1)); echo "FAIL EM3-CANONICAL-DUPLICATED (plant did not apply)"; fi
# EM4: the canon root reached through a symlinked parent directory, a locked body changed: must FAIL, never NOT-APPLICABLE
S="$TMPD/em4real/tree"; mkdir -p "$TMPD/em4real"; build "$S"; ln -s "$TMPD/em4real" "$TMPD/em4link"
if plant "$NM1_OLD" "$NM1_NEW" $(carr "$S"); then
    OUT="$(cd "$TMPD/em4link/tree" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE \
        bash "$TMPD/em4link/tree/scripts/gates/cm_covenant_114_305_propagation.sh" --root "$TMPD/em4link/tree" --quiet 2>&1)"; RC=$?
    expect "EM4-ROOT-VIA-SYMLINKED-PARENT" 1 REVIEWED-DIGEST-MISMATCH
else fail=$((fail + 1)); echo "FAIL EM4-ROOT-VIA-SYMLINKED-PARENT (plant did not apply)"; fi
# TM1: every row of the anchor deleted from the pack while the canonical block still names the pack must FAIL
S="$TMPD/tm1"; build "$S"
grep -v $'^11\\.4\\.305\t' "$S/scripts/gates/covenant_reviewed_digests.tsv" > "$S/pack.tmp" && mv "$S/pack.tmp" "$S/scripts/gates/covenant_reviewed_digests.tsv"
if plant "$NM1_OLD" "$NM1_NEW" $(carr "$S"); then run "$S"; expect "TM1-ANCHOR-ROWS-DELETED" 1 REVIEWED-DIGESTS-ROWS-MISSING
else fail=$((fail + 1)); echo "FAIL TM1-ANCHOR-ROWS-DELETED (plant did not apply)"; fi
# ROLE: the review field must name who recorded the digest, from a closed set
S="$TMPD/role-bad"; build "$S"
python3 -I - "$S/scripts/gates/covenant_reviewed_digests.tsv" <<'PY4'
import sys
f = sys.argv[1]; L = open(f, encoding="utf-8").read().split("\n")
for i, l in enumerate(L):
    if l.startswith("11.4.305\t"):
        a = l.split("\t"); a[4] = "someone recorded this"; L[i] = "\t".join(a); break
open(f, "w", encoding="utf-8").write("\n".join(L))
PY4
run "$S"; expect "ROLE-OUTSIDE-CLOSED-SET" 2 "recorder role"
S="$TMPD/role-producer"; build "$S"
OUT="$(cd "$S" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE CPE_REQUIRE_INDEPENDENT_DIGESTS=1 \
    bash "$S/scripts/gates/cm_covenant_114_305_propagation.sh" --root "$S" --quiet 2>&1)"; RC=$?
expect "ROLE-PRODUCER-REFUSED-WHEN-INDEPENDENT-REQUIRED" 1 REVIEWED-DIGESTS-NOT-INDEPENDENT
S="$TMPD/role-producer-default"; build "$S"; run "$S"
expect "ROLE-PRODUCER-NAMED-NOT-REVIEWED" 0 REVIEWED-DIGESTS-MATCH-PRODUCER-RECORDED
S="$TMPD/role-independent"; build "$S"
python3 -I - "$S/scripts/gates/covenant_reviewed_digests.tsv" <<'PY5'
import sys
f = sys.argv[1]; L = open(f, encoding="utf-8").read().split("\n")
for i, l in enumerate(L):
    if l.startswith("11.4.305\t"):
        a = l.split("\t"); a[4] = "independent-review: test fixture"; L[i] = "\t".join(a)
open(f, "w", encoding="utf-8").write("\n".join(L))
PY5
OUT="$(cd "$S" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE CPE_REQUIRE_INDEPENDENT_DIGESTS=1 \
    bash "$S/scripts/gates/cm_covenant_114_305_propagation.sh" --root "$S" --quiet 2>&1)"; RC=$?
expect "ROLE-INDEPENDENT-ACCEPTED-WHEN-REQUIRED" 0 "REVIEWED-DIGESTS-MATCH §11.4.305"

SUM_AFTER="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" "$HERE/covenant_clause_assertions.tsv" ${DPACK:+"$DPACK"} 2>/dev/null | sha256sum | cut -d' ' -f1)"
if [ "$SUM_BEFORE" = "$SUM_AFTER" ]; then pass=$((pass + 1)); echo "PASS UNTOUCHED (tracked files unchanged)"
else fail=$((fail + 1)); echo "FAIL UNTOUCHED (tracked files changed during the run)"; fi
echo "covenant_reviewed_digests_mutation_test: ${pass} pass, ${fail} fail"
[ "$fail" -eq 0 ]
