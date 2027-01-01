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
#   M9b, M9c              reviewer mutants of the re-scope review (a forged independent-review: label, with and
#                         without an injected fragment), strict switch on            -> rc 2 BLIND (a bare label proves nothing)
#   F1-F7                 a review file absent, outside the repository, untracked, changed, without a GO line,
#                         with a stale digest, or saying NO-GO                       -> rc 2 BLIND
#   F8                    every row bound to a tracked review file holding its GO line -> rc 0 under the strict switch
#   F8G, F8G-MUTANT       the engine SOURCED by an unscrubbed caller under an ambient GIT_DIR (throwaway repository)
#                         still finds the tracked review file -> rc 0; the call site back to bare git -> rc 2 (CON-653)
#   F9                    one row still producer-recorded, strict                   -> rc 1 REVIEWED-DIGESTS-NOT-INDEPENDENT
#   F10                   a bound review, then a locked body changed               -> rc 1 REVIEWED-DIGEST-MISMATCH
#   F11, F12              every row deleted and the pack name removed from the canonical block -> rc 1 (static
#                         floor); the same with the floor emptied in the engine copy -> rc 0 (the floor is load-bearing)
#   H1-H4                 the release seam scripts/release/lib/require_independent_digests.sh: refuses producer
#                         digests (1), accepts bound reviews (0), BLIND on an absent pack or wrapper (2)
#   V1-V7, VM1-VM4        step 4 (VALIDATE) of release_all.sh, RUN from the file on sandbox roots: refuses a canonical
#                         root with the pack deleted, with producer digests, without the seam, and a consumer root
#                         that has a pack, and a canonical root with pack and engine deleted (V7); passes bound reviews; prints "not
#                         applicable" for a bare consumer root; four mutants of the step (MR2-6 verbatim, the round-2 pack
#                         guard, the failure not counted, the canonical condition dropped) each let V1 or V7 through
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
# Second structural round, 2026-12-08 (review finding F5): ROLE-INDEPENDENT-ACCEPTED-WHEN-REQUIRED accepted a bare
# independent-review: label; with the binding in place it went RED (rc 2, «a bare label proves nothing»), which is the
# reviewer's M9b; it is replaced by F8, which uses a real tracked review file. The F and H cases use a local `git init`
# in the sandbox (index only: no commit, no remote). RED and GREEN: docs/qa/anchor_305_round2_2026-12-08/.
#
# Third structural round, 2026-12-09 (review finding R2-1): H5 (a grep of release_all.sh) is replaced by V1-V7 and
# VM1-VM4, which run step 4 of release_all.sh. RED, measured on the round-2 release_all.sh with the first draft of these
# cases: V1 (pack deleted, canonical root) let the tag through and V4 printed nothing (red_digest_test_round2_release_all.txt;
# V7 and the wrap mutants were added after that run); GREEN after the step was made unconditional. Evidence:
# docs/qa/anchor_305_round3_2026-12-09/.
#
# Usage: covenant_reviewed_digests_mutation_test.sh
# Exit:  0 every case as expected · 1 a case not as expected · 2 environment error.
# Side-effects: a mktemp sandbox under $TMPDIR, removed on exit. The tracked tree is never edited.
# Dependencies: bash, python3, coreutils, git (local index only). Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib/carrier_body.sh"   # carrier_body (context-efficiency WP5b): sandboxes get the FULL carrier text
for f in "$REPO/Constitution.md" "$REPO/CLAUDE.md" "$REPO/AGENTS.md" "$REPO/GEMINI.md" "$REPO/QWEN.md" \
         "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$REPO/scripts/lib/gate_env_override.sh" \
         "$HERE/covenant_propagation_anchors.tsv" "$HERE/covenant_clause_assertions.tsv" \
         "$HERE/cm_covenant_114_305_propagation.sh" "$HERE/cm_covenant_114_304_propagation.sh"; do
    [ -f "$f" ] || { echo "ENV: missing $f"; exit 2; }
done
command -v python3 >/dev/null 2>&1 || { echo "ENV: python3 absent"; exit 2; }
DPACK="$HERE/covenant_reviewed_digests.tsv"

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/reviewed_digest_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMPD:?}"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
SUM_BEFORE="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" "$HERE/covenant_clause_assertions.tsv" ${DPACK:+"$DPACK"} 2>/dev/null | sha256sum | cut -d' ' -f1)"

build() { # $1 sandbox dir -> fresh copy, clause rows of 11.4.305 removed
    local sb="$1"
    mkdir -p "$sb/scripts/gates/lib" "$sb/scripts/lib"
    cp "$REPO/Constitution.md" "$sb/"
    for _c in CLAUDE.md AGENTS.md GEMINI.md QWEN.md; do cp -L "$(carrier_body "$REPO" "$_c")" "$sb/$_c"; done   # FULL text, thin or not (WP5b)
    cp "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$sb/scripts/gates/lib/"
    cp "$REPO/scripts/lib/gate_env_override.sh" "$sb/scripts/lib/"
    cp "$HERE/covenant_propagation_anchors.tsv" "$HERE/cm_covenant_114_305_propagation.sh" \
       "$HERE/cm_covenant_114_304_propagation.sh" "$sb/scripts/gates/"
    grep -v $'^11\\.4\\.305\t' "$HERE/covenant_clause_assertions.tsv" > "$sb/scripts/gates/covenant_clause_assertions.tsv"
    [ -f "$DPACK" ] && cp "$DPACK" "$sb/scripts/gates/"
    # The sandbox is not a git repository and holds no review files, so a real independent-review: row (bound to a tracked
    # review file of the canon repository) would make every baseline BLIND; the sandbox copy is re-labelled producer:
    # so this test keeps isolating the digest layer. The independent-review binding itself is tested by the F cases.
    [ -f "$sb/scripts/gates/covenant_reviewed_digests.tsv" ] && python3 -I - "$sb/scripts/gates/covenant_reviewed_digests.tsv" <<'PYB'
import re, sys
f = sys.argv[1]
L = open(f, encoding="utf-8").read().split("\n")
for i, l in enumerate(L):
    a = l.split("\t")
    if len(a) == 5 and a[4].startswith("independent-review:"):
        a[4] = "producer: sandbox relabel of an independent-review row"; L[i] = "\t".join(a)
open(f, "w", encoding="utf-8").write("\n".join(L))
PYB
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
# ── Second structural round (2026-12-08, review finding F5): a row labelled independent-review: must be bound to a
# tracked review file whose sha256 it records and which holds the line «REVIEWED-DIGEST <anchor> <body> <digest> GO».
# The reviewer's mutants M9b and M9c are adopted; the F-cases cover each way the binding can be missing, and the
# H-cases run the release seam scripts/release/lib/require_independent_digests.sh. The round-1 case
# ROLE-INDEPENDENT-ACCEPTED-WHEN-REQUIRED accepted a bare label; it is replaced by F8 (a real, tracked review file).
set_rev() { # $1 pack  $2 python expression over r (the old review field) and b (the body kind) giving the new field
    python3 -I - "$1" "$2" <<'PYR'
import sys
f, expr = sys.argv[1], sys.argv[2]
L = open(f, encoding="utf-8").read().split("\n"); n = 0
for i, l in enumerate(L):
    a = l.split("\t")
    if len(a) == 5 and a[0] == "11.4.305":
        new = eval(expr, {"r": a[4], "b": a[1], "loc": a[2]})   # constant expressions written in this file only
        if new is not None:
            a[4] = new; L[i] = "\t".join(a); n += 1
if n == 0: print("SET-REV-FAIL no row changed"); sys.exit(3)
open(f, "w", encoding="utf-8").write("\n".join(L))
PYR
}
# review_file <sandbox> <path> [go|nogo|stale|none] — write a review file holding one line per 11.4.305 row and print its sha256
review_file() {
    local sb="$1" rel="$2" kind="${3:-go}"
    mkdir -p "$sb/$(dirname "$rel")"
    python3 -I - "$sb/scripts/gates/covenant_reviewed_digests.tsv" "$sb/$rel" "$kind" <<'PYF'
import sys, hashlib
pack, out, kind = sys.argv[1], sys.argv[2], sys.argv[3]
lines = ["# independent review fixture (test only)", ""]
for l in open(pack, encoding="utf-8").read().split("\n"):
    a = l.split("\t")
    if len(a) == 5 and a[0] == "11.4.305":
        d = a[3] if kind != "stale" else "0" * 64
        if kind == "go" or kind == "stale": lines.append(f"REVIEWED-DIGEST 11.4.305 {a[1]} {d} GO")
        elif kind == "nogo": lines.append(f"REVIEWED-DIGEST 11.4.305 {a[1]} {d} NO-GO")
open(out, "w", encoding="utf-8").write("\n".join(lines) + "\n")
print(hashlib.sha256(open(out, "rb").read()).hexdigest())
PYF
}
git_track() { # $1 sandbox  $2 path — a local repository in the sandbox, the file added to its index (no commit, no remote)
    git -C "$1" init -q 2>/dev/null && git -C "$1" add -- "$2"
}
run_strict() { # $1 sandbox
    OUT="$(cd "$1" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE CPE_REQUIRE_INDEPENDENT_DIGESTS=1 \
        bash "$1/scripts/gates/cm_covenant_114_305_propagation.sh" --root "$1" --quiet 2>&1)"; RC=$?
}
DP=scripts/gates/covenant_reviewed_digests.tsv
REVF=docs/reviews/review_fixture.md
# M9b (reviewer, adopted verbatim): the role prefix producer: retyped as independent-review:, strict switch on
S="$TMPD/m9b"; build "$S"
if set_rev "$S/$DP" 'r.replace("producer:", "independent-review:", 1)'; then run_strict "$S"; expect "M9b FORGED-LABEL-STRICT" 2 "a bare label proves nothing"
else fail=$((fail + 1)); echo "FAIL M9b (plant did not apply)"; fi
# M9c (reviewer, adopted): M9b plus the verbatim fragment of M6 injected into the compact carrier block, the digests
# re-recorded from the gate's computed values, strict switch on
S="$TMPD/m9c"; build "$S"
if python3 -I - $(carr "$S") <<'PYC'
import sys
for f in sys.argv[1:]:
    L = open(f, encoding="utf-8").read().split("\n")
    ix = [i for i, l in enumerate(L) if l.startswith("**§11.4.305 — ")]
    if len(ix) != 1: sys.exit(3)
    L[ix[0]] += " […] (2) keep the fork as a maintained component (state `operator-retained-fork`)"
    open(f, "w", encoding="utf-8").write("\n".join(L))
PYC
then
    run "$S"; printf '%s' "$OUT" > "$S/g.txt"
    python3 -I - "$S/$DP" "$S/g.txt" <<'PYD'
import re, sys
pack, out = sys.argv[1], open(sys.argv[2], encoding="utf-8").read()
comp = {m.group(1): m.group(2) for m in re.finditer(r"REVIEWED-DIGEST-MISMATCH §11\.4\.305 .*? — recorded ([0-9a-f]{64}), computed ([0-9a-f]{64})", out)}
L = open(pack, encoding="utf-8").read().split("\n")
for i, l in enumerate(L):
    a = l.split("\t")
    if len(a) == 5 and a[0] == "11.4.305" and a[3] in comp: a[3] = comp[a[3]]; L[i] = "\t".join(a)
open(pack, "w", encoding="utf-8").write("\n".join(L))
PYD
    set_rev "$S/$DP" 'r.replace("producer:", "independent-review:", 1)' && run_strict "$S"
    expect "M9c FORGED-LABEL-WITH-INJECTION-STRICT" 2 "a bare label proves nothing"
else fail=$((fail + 1)); echo "FAIL M9c (plant did not apply)"; fi
# F1 the review file does not exist
S="$TMPD/f1"; build "$S"; Z64="$(printf '%064d' 0)"
set_rev "$S/$DP" "'independent-review: docs/reviews/absent.md $Z64 forged'" && run_strict "$S"; expect "F1 REVIEW-FILE-ABSENT" 2 "does not exist"
# F2 a path that leaves the repository
S="$TMPD/f2"; build "$S"
set_rev "$S/$DP" "'independent-review: ../outside.md $Z64 forged'" && run_strict "$S"; expect "F2 REVIEW-PATH-ESCAPES" 2 "plain repository-relative"
# F3 a correct review file that is not tracked (a repository exists, the file is not in its index)
S="$TMPD/f3"; build "$S"; H="$(review_file "$S" "$REVF" go)"; git -C "$S" init -q 2>/dev/null
set_rev "$S/$DP" "'independent-review: $REVF $H fixture'" && run_strict "$S"; expect "F3 REVIEW-FILE-UNTRACKED" 2 "is not tracked"
# F4 the review file changed after its sha256 was recorded
S="$TMPD/f4"; build "$S"; H="$(review_file "$S" "$REVF" go)"; git_track "$S" "$REVF"; printf 'edited after recording\n' >> "$S/$REVF"
set_rev "$S/$DP" "'independent-review: $REVF $H fixture'" && run_strict "$S"; expect "F4 REVIEW-FILE-CHANGED" 2 "has sha256"
# F5 a tracked review file without any GO line
S="$TMPD/f5"; build "$S"; H="$(review_file "$S" "$REVF" none)"; git_track "$S" "$REVF"
set_rev "$S/$DP" "'independent-review: $REVF $H fixture'" && run_strict "$S"; expect "F5 REVIEW-FILE-NO-GO-LINE" 2 "holds no line"
# F6 the GO line names another digest (a stale review of an older text)
S="$TMPD/f6"; build "$S"; H="$(review_file "$S" "$REVF" stale)"; git_track "$S" "$REVF"
set_rev "$S/$DP" "'independent-review: $REVF $H fixture'" && run_strict "$S"; expect "F6 REVIEW-FILE-STALE-DIGEST" 2 "holds no line"
# F7 the review says NO-GO
S="$TMPD/f7"; build "$S"; H="$(review_file "$S" "$REVF" nogo)"; git_track "$S" "$REVF"
set_rev "$S/$DP" "'independent-review: $REVF $H fixture'" && run_strict "$S"; expect "F7 REVIEW-FILE-NO-GO" 2 "holds no line"
# F8 every row bound to a tracked review file holding its GO line: accepted under the strict switch (golden-FALSE)
S="$TMPD/f8"; build "$S"; H="$(review_file "$S" "$REVF" go)"; git_track "$S" "$REVF"
set_rev "$S/$DP" "'independent-review: $REVF $H fixture'" && run_strict "$S"
expect "F8 BOUND-REVIEW-ACCEPTED-STRICT" 0 "bound to a tracked review file holding a GO line"
F8="$S"
# F8R (CON-PENDING-S305-MUTTEST-SANDBOX): the REAL pack with its real independent-review rows, in a sandbox that holds the
# real tracked review file it names: accepted under the strict switch. build() relabels the pack to producer: for the
# other cases; this case puts the real rows back so they stay exercised here.
S="$TMPD/f8r"; build "$S"; cp "$DPACK" "$S/$DP"
RF="$(awk -F'\t' '$1=="11.4.305" && $5 ~ /^independent-review: / {split($5,a," "); print a[2]; exit}' "$DPACK")"
if [ -n "$RF" ] && [ -f "$REPO/$RF" ]; then
    mkdir -p "$S/$(dirname "$RF")"; cp "$REPO/$RF" "$S/$RF"; git_track "$S" "$RF"; run_strict "$S"
    expect "F8R REAL-INDEPENDENT-ROWS-ACCEPTED-STRICT" 0 "bound to a tracked review file holding a GO line"
else echo "SKIP F8R (the real pack carries no independent-review row for 11.4.305 yet)"; fi
# F8G (CON-653): the tracked-review-file check must ask the CANON repository whatever GIT_DIR an unscrubbed caller that
# sources the engine inherits (the gate wrappers scrub, so the engine is sourced directly here). Paired mutation: the
# call site back to bare git, which consults the ambient repository and reports the review file as not tracked.
run_sourced() { # $1 sandbox — GIT_DIR names a THROWAWAY repository that does not track the review file
    OUT="$(cd "$1" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE CPE_REQUIRE_INDEPENDENT_DIGESTS=1 \
        GIT_DIR="$TMPD/ambient/.git" bash -c '. "$1/scripts/gates/lib/covenant_propagation_engine.sh"
        covenant_propagation_main CM-COVENANT-114-305-PROPAGATION --root "$1" --quiet' _ "$1" 2>&1)"; RC=$?
}
git init -q "$TMPD/ambient" 2>/dev/null || { echo "ENV: cannot create the ambient repository"; exit 2; }
run_sourced "$F8"; expect "F8G SOURCED-UNDER-AMBIENT-GIT-DIR" 0 "bound to a tracked review file holding a GO line"
S="$TMPD/f8g"; cp -a "$F8" "$S"
if plant '_cpe_git -C "$engine_repo" ls-files' 'git -C "$engine_repo" ls-files' "$S/scripts/gates/lib/covenant_propagation_engine.sh"; then
    run_sourced "$S"; expect "F8G-MUTANT BARE-GIT-CALL-SITE-CAUGHT" 2 "is not tracked"
else fail=$((fail + 1)); echo "FAIL F8G-MUTANT (plant did not apply)"; fi
# F9 one row left producer-recorded, the others bound: the strict switch refuses
S="$TMPD/f9"; build "$S"; H="$(review_file "$S" "$REVF" go)"; git_track "$S" "$REVF"
set_rev "$S/$DP" "None if b == 'canonical-block' else 'independent-review: $REVF $H fixture'" && run_strict "$S"
expect "F9 ONE-PRODUCER-ROW-STRICT" 1 REVIEWED-DIGESTS-NOT-INDEPENDENT
# F10 a bound review does not bypass the lock: a locked body changed after the review fails
S="$TMPD/f10"; build "$S"; H="$(review_file "$S" "$REVF" go)"; git_track "$S" "$REVF"
if set_rev "$S/$DP" "'independent-review: $REVF $H fixture'" && plant "$NM1_OLD" "$NM1_NEW" $(carr "$S"); then
    run_strict "$S"; expect "F10 BOUND-REVIEW-TEXT-CHANGED" 1 REVIEWED-DIGEST-MISMATCH
else fail=$((fail + 1)); echo "FAIL F10 (plant did not apply)"; fi
# F11 static floor: every row deleted AND the pack name removed from the canonical block (the edit that switched the
# text-dependent floor off in mutant M10) must still FAIL
S="$TMPD/f11"; build "$S"
grep -v $'^11\\.4\\.305\t' "$S/$DP" > "$S/pack.tmp" && mv "$S/pack.tmp" "$S/$DP"
python3 -I - "$S/Constitution.md" <<'PYE'
import sys
f = sys.argv[1]; s = open(f, encoding="utf-8").read()
open(f, "w", encoding="utf-8").write(s.replace("covenant_reviewed_digests.tsv", "the digest file"))
PYE
if ! grep -q 'covenant_reviewed_digests\.tsv' "$S/Constitution.md"; then run "$S"; expect "F11 STATIC-FLOOR" 1 "static digest floor"
else fail=$((fail + 1)); echo "FAIL F11 (pack name still present)"; fi
# F12 engine mutant: the static floor emptied; F11 must then pass (so the F11 FAIL comes from the floor)
S2="$TMPD/f12"; cp -a "$S" "$S2"
if plant '_CPE_DIGEST_FLOOR=" 11.4.305 "' '_CPE_DIGEST_FLOOR=" "' "$S2/scripts/gates/lib/covenant_propagation_engine.sh"; then
    run "$S2"; expect "F12 ENGINE-FLOOR-REMOVED" 0
else fail=$((fail + 1)); echo "FAIL F12 (plant did not apply)"; fi
# H1-H4: the release seam (scripts/release/lib/require_independent_digests.sh), run with --root on sandboxes
SEAM="$REPO/scripts/release/lib/require_independent_digests.sh"
if [ -f "$SEAM" ]; then
    S="$TMPD/h1"; build "$S"; OUT="$(bash "$SEAM" --root "$S" 2>&1)"; RC=$?
    expect "H1 SEAM-REFUSES-PRODUCER-DIGESTS" 1 "REQUIRE-INDEPENDENT-DIGESTS: refused"
    OUT="$(bash "$SEAM" --root "$F8" 2>&1)"; RC=$?
    expect "H2 SEAM-ACCEPTS-BOUND-REVIEWS" 0 "REQUIRE-INDEPENDENT-DIGESTS: 1 gate(s) passed"
    S="$TMPD/h3"; build "$S"; rm -f -- "${S:?}/$DP"; OUT="$(bash "$SEAM" --root "$S" 2>&1)"; RC=$?
    expect "H3 SEAM-PACK-ABSENT" 2 "digest pack not readable"
    S="$TMPD/h4"; build "$S"; rm -f -- "${S:?}/scripts/gates/cm_covenant_114_305_propagation.sh"; OUT="$(bash "$SEAM" --root "$S" 2>&1)"; RC=$?
    expect "H4 SEAM-WRAPPER-MISSING" 2 "gate wrapper missing"
else fail=$((fail + 1)); echo "FAIL H1-H4 (the release seam script is missing: $SEAM)"; fi

# V1-V7 and VM1-VM4: the release step itself. H5 used to grep release_all.sh for the seam's name, and the round-2
# review of the second structural round (finding R2-1) showed that a VALIDATE step that never calls the seam passed it
# (reviewer mutant MR2-6; a deleted digest pack skipped the step). These cases RUN the code of step 4 (VALIDATE) of
# release_all.sh, taken from the file between its «log "4/8 VALIDATE"» and «log "5/8» lines, on a sandbox root, with
# say/log/die as small stand-ins and no badge or suite script in the sandbox (those steps are skipped by their own -x
# guards). STEP4-PASSED means the step let the tag through; DIE 1 means it refused it.
RELEASE_ALL="$REPO/scripts/release/release_all.sh"
step4() { # $1 root  $2 is_constitution  [$3 release_all.sh file] -> OUT, RC (RC 97: the region was not found)
    local root="$1" isc="$2" file="${3:-$RELEASE_ALL}" region
    region="$(awk '/^ *log "4\/8 VALIDATE"/ {on=1} /^ *log "5\/8 / {on=0} on' "$file")"
    if [ -z "$region" ]; then OUT="no step-4 region in $file"; RC=97; return; fi
    OUT="$( PROJECT_ROOT="$root" IS_CONSTITUTION="$isc" DO_IT=1 WITH_RETEST=0 CLASS=prerelease QUIET=0 \
        RUN_TMP="$(mktemp -d "$TMPD/runtmp.XXXXXX")" REGION="$region" bash -c '
            say() { printf "  %s\n" "$*"; }; log() { printf "=== %s\n" "$*"; }
            die() { printf "DIE %s: %s\n" "$1" "$2"; exit "$1"; }
            record_retest_pass() { :; }; require_full_release_evidence() { :; }
            eval "$REGION"; echo STEP4-PASSED' 2>&1 )"; RC=$?
}
seamcopy() { mkdir -p "$1/scripts/release/lib"; cp "$SEAM" "$1/scripts/release/lib/"; chmod +x "$1/scripts/release/lib/require_independent_digests.sh"; }
if [ -f "$SEAM" ] && [ -f "$RELEASE_ALL" ]; then
    S="$TMPD/v1"; build "$S"; seamcopy "$S"; rm -f -- "${S:?}/$DP"; step4 "$S" 1
    expect "V1 VALIDATE-CANON-PACK-ABSENT-REFUSES" 1 "independent-review digests: FAILED"
    S="$TMPD/v2"; build "$S"; seamcopy "$S"; step4 "$S" 1
    expect "V2 VALIDATE-PRODUCER-DIGESTS-REFUSE" 1 "independent-review digests: FAILED"
    seamcopy "$F8"; step4 "$F8" 1
    expect "V3 VALIDATE-BOUND-REVIEWS-PASS" 0 "independent-review digests: ok"
    S="$TMPD/v4"; mkdir -p "$S"; step4 "$S" 0
    expect "V4 VALIDATE-CONSUMER-NOT-APPLICABLE" 0 "independent-review digests: not applicable"
    S="$TMPD/v5"; build "$S"; step4 "$S" 1
    expect "V5 VALIDATE-SEAM-MISSING-REFUSES" 1 "independent-review digests: FAILED (scripts/release/lib/require_independent_digests.sh missing"
    S="$TMPD/v6"; build "$S"; seamcopy "$S"; step4 "$S" 0
    expect "V6 VALIDATE-CONSUMER-WITH-PACK-REFUSES" 1 "independent-review digests: FAILED"
    # Mutants of the step, each run on the V1 root (pack deleted, canonical repository); each must change the verdict.
    S="$TMPD/v1"
    vmut() { # $1 name  $2 old  $3 new — plant into a copy of release_all.sh, run step 4 on V1, the refusal must vanish
        local m="$TMPD/release_all.$1.sh"; cp "$RELEASE_ALL" "$m"
        if plant "$2" "$3" "$m" >/dev/null; then
            step4 "$S" 1 "$m"
            if [ "$RC" -eq 0 ] && grep -q STEP4-PASSED <<<"$OUT"; then pass=$((pass + 1)); echo "PASS $1 (killed: the mutant lets the tag through, so V1 refuses only because of the step)"
            else fail=$((fail + 1)); echo "FAIL $1 (rc $RC: the mutant did not change step 4)"; fi
        else fail=$((fail + 1)); echo "FAIL $1 (plant did not apply)"; fi
    }
    # VM1, VM2 wrap the whole digest step in a file guard, the shape the step had in round 2 (two plants: the guard
    # opens before the step and closes before the heavy-retest step). VM1 is reviewer mutant MR2-6 adopted verbatim: the
    # guard names a file that never exists. VM2 is the round-2 guard itself (the pack file); V1 deletes the pack.
    open_old='        if [ "$IS_CONSTITUTION" -ne 1 ] && [ ! -e "$PROJECT_ROOT/scripts/gates/covenant_reviewed_digests.tsv" ] \'
    # the retest `if` line now occurs twice in release_all.sh (a preflight copy precedes it); the following say line makes it unique
    close_old='        if [ "$WITH_RETEST" -eq 1 ] && [ -x "$PROJECT_ROOT/scripts/run_full_suite.sh" ]; then
            say "heavy retest'
    vwrap() { # $1 name  $2 guarded file — wrap the step in «if [ -f <file> ]; then … fi», run step 4 on V1
        local m="$TMPD/release_all.$1.sh"; cp "$RELEASE_ALL" "$m"
        if plant "$open_old" "        if [ -f \"$2\" ]; then
$open_old" "$m" >/dev/null && plant "$close_old" "        fi
$close_old" "$m" >/dev/null; then
            step4 "$S" 1 "$m"
            if [ "$RC" -eq 0 ] && grep -q STEP4-PASSED <<<"$OUT"; then pass=$((pass + 1)); echo "PASS $1 (killed: the mutant lets the tag through, so V1 refuses only because of the step)"
            else fail=$((fail + 1)); echo "FAIL $1 (rc $RC: the mutant did not change step 4)"; fi
        else fail=$((fail + 1)); echo "FAIL $1 (plant did not apply)"; fi
    }
    vwrap VM1-MR2-6-SEAM-NEVER-RUNS '$PROJECT_ROOT/scripts/gates/covenant_reviewed_digests.tsv.never'
    vwrap VM2-ROUND2-PACK-GUARD '$PROJECT_ROOT/scripts/gates/covenant_reviewed_digests.tsv'
    # VM4: the canonical-repository condition dropped (only a pack or engine makes the step apply); V1-like root with the
    # engine and the pack deleted must still refuse in the canonical repository.
    S4="$TMPD/v1e"; build "$S4"; seamcopy "$S4"; rm -f -- "${S4:?}/$DP" "${S4:?}/scripts/gates/lib/covenant_propagation_engine.sh"
    step4 "$S4" 1
    expect "V7 VALIDATE-CANON-PACK-AND-ENGINE-ABSENT-REFUSES" 1 "independent-review digests: FAILED"
    m="$TMPD/release_all.VM4.sh"; cp "$RELEASE_ALL" "$m"
    # the condition also occurs earlier in release_all.sh (outside step 4): anchor on the step-4 indentation and its say line
    if plant '        if [ "$IS_CONSTITUTION" -ne 1 ] && [ ! -e "$PROJECT_ROOT/scripts/gates/covenant_reviewed_digests.tsv" ] \
            && [ ! -e "$PROJECT_ROOT/scripts/gates/lib/covenant_propagation_engine.sh" ]; then' '        if [ ! -e "$PROJECT_ROOT/scripts/gates/covenant_reviewed_digests.tsv" ] \
            && [ ! -e "$PROJECT_ROOT/scripts/gates/lib/covenant_propagation_engine.sh" ]; then' "$m" >/dev/null; then
        step4 "$S4" 1 "$m"
        if [ "$RC" -eq 0 ] && grep -q "not applicable" <<<"$OUT"; then pass=$((pass + 1)); echo "PASS VM4-CANON-CONDITION-DROPPED (killed by V7)"
        else fail=$((fail + 1)); echo "FAIL VM4-CANON-CONDITION-DROPPED (rc $RC: the mutant did not change step 4)"; fi
    else fail=$((fail + 1)); echo "FAIL VM4-CANON-CONDITION-DROPPED (plant did not apply)"; fi
    # VM3: the seam's failure not counted.
    vmut VM3-FAILURE-NOT-COUNTED 'val_digests.log 2>/dev/null | sed '"'"'s/^/      /'"'"'; validate_fail=1; }' 'val_digests.log 2>/dev/null | sed '"'"'s/^/      /'"'"'; }'
else fail=$((fail + 1)); echo "FAIL V1-V7 (the release seam or release_all.sh is missing)"; fi

SUM_AFTER="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" "$HERE/covenant_clause_assertions.tsv" ${DPACK:+"$DPACK"} 2>/dev/null | sha256sum | cut -d' ' -f1)"
if [ "$SUM_BEFORE" = "$SUM_AFTER" ]; then pass=$((pass + 1)); echo "PASS UNTOUCHED (tracked files unchanged)"
else fail=$((fail + 1)); echo "FAIL UNTOUCHED (tracked files changed during the run)"; fi
echo "covenant_reviewed_digests_mutation_test: ${pass} pass, ${fail} fail"
[ "$fail" -eq 0 ]
