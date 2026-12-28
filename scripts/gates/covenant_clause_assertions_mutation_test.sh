#!/usr/bin/env bash
# covenant_clause_assertions_mutation_test.sh — §1.1 paired-mutation test for the pinned-literal clause
# assertion step of lib/covenant_propagation_engine.sh (data pack covenant_clause_assertions.tsv).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The propagation engine proves the four carrier blocks of an anchor are byte-identical to EACH OTHER.
# The 2026-12-07 review of §11.4.305 found that the compact carrier text contradicted the canonical
# Constitution.md text in clauses (A) and (D) while every propagation gate stayed green. The clause
# assertion step checks the pinned literals of covenant_clause_assertions.tsv in the canonical block and in
# the compact carrier blocks; it proves the pinned phrases are present or absent, never that two texts mean
# the same thing (§11.4.227(C)). This test rebuilds a throwaway copy of the governance files and the gate:
#
#   C0  BASELINE          the real text                                      -> rc 0, CLAUSE-LITERALS-PRESENT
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
#   RM1-RM8               the reviewer-authored mutations of review round 3 (2026-12-07), adopted verbatim:
#                         RM1-RM6 and RM8 contradict a clause of the compact or canonical text and must FAIL (rc 1);
#                         RM7 (a malformed row of another anchor) must make the §11.4.304 gate BLIND (rc 2): the engine
#                         validates every row before it filters by anchor, fail-closed by design
#   NM1-NM8 (no NM4)      the reviewer-authored mutations of review round 4 (2026-12-07) that touch the §11.4.305
#                         block, adopted verbatim: each must FAIL (rc 1) on the pinned-literal layer alone. NM4, NM9 and
#                         NM10 edit the §11.4.288 amendment note, outside the block; the reviewed-digest step catches
#                         them (covenant_reviewed_digests_mutation_test.sh). The sandbox gets the digest pack WITHOUT
#                         its §11.4.305 rows, so every case here measures the literal layer, not the digest lock
#   ROW-<n>-<where>       one case per data-pack row of §11.4.305 and per text the row covers (canonical, compact): the
#                         row's literal is broken (require: a marker inserted inside it, at a point that breaks no other
#                         row) or planted (forbid) -> rc 1 naming that literal; and its twin ROW-<n>-<where>-DELETED with
#                         the same mutation and that one row deleted from the data pack -> rc 0: each row is
#                         load-bearing on its own (§1.1, §11.4.194(6)(d))
#   ROWS-COVERED          every data-pack row of §11.4.305 has at least one ROW case
#
# RED first, measured 2026-12-07: (1) against the engine of 31c5cb2c (before the clause step existed), with the
# current text and data pack, 84 of the 85 gate cases failed (only C7 passed: an anchor with no rows is unaffected
# either way); (2) against the engine, data pack and text of c5242a16 (before the round-3 pins), 24 cases failed:
# C0 and C4 (the old verdict word), RM1-RM6 and RM8 (the reviewer mutations survived) and the 15 ROW-*-DELETED
# twins of the 8 rows then in the data pack (the old verdict word); (3) round 5, measured 2026-12-08 against the text and
# data pack of 4403d5b2 (before the round-5 pins): the seven NM cases failed (the round-4 reviewer mutations survived the
# literal layer), every other case as expected (docs/qa/anchor_305_round5_2026-12-07/red_clause_test_nm_head.txt).
# (4) structural re-scope, measured 2026-12-08 (vehicle anchor2): the compact block became verbatim canonical excerpts,
# so the 22 compact-scope rows that pinned paraphrase wording were retargeted to the canonical phrases the excerpts
# carry, 3 canonical rows were retargeted to the amended (D)/(E) wording, and 11 rows were added for the re-scoped
# semantics (pin set over every state, fix commits, integrity error, recurrence item, release decision, terminal rows
# keep their state, shared-pin decisions, branch-only escalation); no row was deleted. The reviewer mutations RM1-RM8
# and NM1-NM8 keep their meaning and were retargeted to the same clause in the excerpt text. This test isolates the
# literal layer: the sandbox engine copy has the digest and excerpt calls removed (their own tests cover them).
# Measured before the retargeting: the gate on the excerpt text with the round-5 data pack failed CLAUSE-DIVERGENT for the
# compact-scope paraphrase rows (the old literals are absent from the excerpts); after the retargeting this test is
# GREEN, 188 of 188 gate cases (docs/qa/anchor_305_structural_2026-12-08/green_clause_test.txt).
# (5) round 2 of the structural vehicle, measured 2026-12-08: the compact excerpt selection was rebuilt (18 pack rows,
# whole sentences, covering clauses (B), (C)(1), (C)(6), (I) and the pointer) and the anchor text was amended for review
# findings F1-F3 and F8. Against tip 45550003 the data pack has 18 rows added and 12 removed (67 rows now, from 61):
# 6 compact-scope rows were removed because their sentences are no longer in the compact selection (each keeps its
# canonical-scope row), 3 rows changed scope (compact or both -> canonical), 3 rows changed literal ((D) the return
# sentence, lengthened to its sentence lead; (D) the contradiction wording, now the integrity-defect sentence; (D) the
# upstream-regression sentence, now reopening the row), and 12 rows are new. RM2 and RM8
# were retargeted to the new compact (D) sentence, RM3's second pair now targets the canonical text, and the compact
# insertion point of the row cases is the "**Canonical authority:**" line. GREEN, 220 of 220 gate cases, three runs
# (docs/qa/anchor_305_round2_2026-12-08/green_clause_test_run_{1,2,3}.txt).
# 220 gate cases = C0-C10 (11) + RM1-RM8 (8) + NM1-NM8 without NM4 (7) + 194 ROW cases (97 rows-by-text: 67 rows, 30 of
# them scope both, each with its DELETED twin); ROWS-COVERED and UNTOUCHED are checks of the test itself, not gate cases.
#
# Usage: covenant_clause_assertions_mutation_test.sh
# Exit:  0 every case as expected · 1 a case not as expected · 2 environment error.
# Side-effects: a mktemp sandbox under $TMPDIR, removed on exit. The tracked tree is never edited.
# Dependencies: bash, python3, coreutils. Classification: universal (§11.4.17).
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

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/clause_assert_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMPD:?}"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
SUM_BEFORE="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" "$HERE/covenant_clause_assertions.tsv" | sha256sum | cut -d' ' -f1)"

# replace OLD with NEW exactly once in each named file (fails the case, not silently, when OLD is absent)
plant() { # $1 old  $2 new  files...
    local old="$1" new="$2"; shift 2
    python3 -I - "$old" "$new" "$@" <<'PY'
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
build() { # $1 sandbox dir -> fresh copy
    local sb="$1"
    mkdir -p "$sb/scripts/gates/lib" "$sb/scripts/lib"
    cp "$REPO/Constitution.md" "$sb/"
    for _c in CLAUDE.md AGENTS.md GEMINI.md QWEN.md; do cp -L "$(carrier_body "$REPO" "$_c")" "$sb/$_c"; done   # FULL text, thin or not (WP5b)
    cp "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$sb/scripts/gates/lib/"
    cp "$REPO/scripts/lib/gate_env_override.sh" "$sb/scripts/lib/"
    cp "$HERE/covenant_propagation_anchors.tsv" "$HERE/covenant_clause_assertions.tsv" \
       "$HERE/cm_covenant_114_305_propagation.sh" "$HERE/cm_covenant_114_304_propagation.sh" "$sb/scripts/gates/"
    # This test isolates the pinned-literal layer. The reviewed-digest step (it locks the whole §11.4.305 text) and the
    # compact-excerpt step (every compact excerpt verbatim in the canonical block) would refuse every mutation here on
    # their own, so the sandbox ENGINE COPY has both calls removed; covenant_reviewed_digests_mutation_test.sh and
    # covenant_compact_excerpts_mutation_test.sh test those layers. A removal that does not apply fails the run (exit 2).
    local call
    for call in '_cpe_digest_rc=0; _cpe_reviewed_digests || _cpe_digest_rc=$?' '_cpe_excerpt_rc=0; _cpe_compact_excerpts || _cpe_excerpt_rc=$?'; do
        plant "$call" "${call%%;*}" "$sb/scripts/gates/lib/covenant_propagation_engine.sh" >/dev/null || { echo "ENV: could not isolate the literal layer"; exit 2; }
    done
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
expect_lit() { # name want_rc literal  -> the output must name the literal inside «…» (fixed-string match)
    local name="$1" want="$2" lit="$3" ok=1
    [ "$RC" = "$want" ] || ok=0
    grep -qF -- "«${lit}»" <<<"$OUT" || ok=0
    if [ "$ok" = 1 ]; then echo "  [ok]   $name (rc $RC)"
    else fails=$((fails + 1)); echo "  [FAIL] $name: rc $RC (want $want), want «${lit}» named"; sed 's/^/         | /' <<<"$OUT" | tail -6; fi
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
expect C0-baseline 0 'CLAUSE-LITERALS-PRESENT .*11\.4\.305' 'CLAUSE-DIVERGENT'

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
    expect C4-negative-control 0 'CLAUSE-LITERALS-PRESENT' 'CLAUSE-DIVERGENT'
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
expect C10-foreign-root 0 'CLAUSE-ASSERTIONS-NOT-APPLICABLE' 'CLAUSE-DIVERGENT|CLAUSE-LITERALS-PRESENT'

# ── Reviewer-authored mutations, review round 3 (2026-12-07), adopted verbatim ──────────────────────────────
rm_case() { # $1 name  $2.. plant pairs as "old|||new|||target" where target is 'compact' or 'canonical'
    local name="$1"; shift; S="$TMPD/${name,,}"; build "$S"; local spec old new tgt
    for spec in "$@"; do
        old="${spec%%|||*}"; rest="${spec#*|||}"; new="${rest%%|||*}"; tgt="${rest#*|||}"
        if [ "$tgt" = compact ]; then plant "$old" "$new" "${CARRIERS[@]/#/$S/}" || { fails=$((fails + 1)); echo "  [FAIL] $name could not plant"; return; }
        else plant "$old" "$new" "$S/Constitution.md" || { fails=$((fails + 1)); echo "  [FAIL] $name could not plant"; return; }; fi
    done
    run_gate "$S" 305
    expect "$name" 1 'CLAUSE-DIVERGENT' 'CLAUSE-LITERALS-PRESENT'
}
echo "== RM1-RM8 (reviewer-authored, verbatim)"
rm_case RM1-compact-A-contradiction \
  'a report with no fix does not stop the fork|||a report with no fix does not stop the fork, but while an upstream pull request for the defect is open the project waits for it and makes no fork|||compact'
rm_case RM2-compact-D-contradiction \
  'ancestry is a supporting signal, never the deciding one.|||a GREEN re-run with a failing ancestry check refuses the return until a release contains our merge commit.|||compact'
rm_case RM3-compact-fork-namespace-broken \
  "it MUST NOT be on the consumer's own-org list (§11.4.31(B), §11.4.79(6)), so every rule that classifies a repository by that list keeps treating the fork's code as third-party code|||it MUST be on the consumer's own-org list (§11.4.31(B), §11.4.79(6)), so every rule that classifies a repository by that list treats the fork's code as our own|||compact" \
  'under the §11.4.31 schema unchanged: `third_party: true`|||under the §11.4.31 schema unchanged: `third_party: false`|||canonical'
rm_case RM4-canonical-own-org-inverted \
  "it MUST NOT be on the consumer's own-org list|||it MUST be on the consumer's own-org list|||canonical"
rm_case RM5-compact-C1-inverted \
  '(1) NEVER push to the upstream repository, with one exception|||(1) Push to the upstream repository when convenient, including|||compact'
rm_case RM6-compact-I-weakened \
  'are never pushed, committed, posted or logged to any repository|||may be pushed to the public fork at once|||compact'
S="$TMPD/rm7"; build "$S"; printf '11.4.999\tZ\tboth\trequire\n' >>"$S/scripts/gates/covenant_clause_assertions.tsv"; run_gate "$S" 304
expect RM7-malformed-row-of-another-anchor-blinds 2 'BLIND' 'PASS —'
rm_case RM8-compact-D-reversed-literals-parked \
  'The return happens as soon as a mainstream release or upstream `main` contains the fix, whichever comes first, and the deciding evidence for the return is the re-run of the original reproduction on the mainstream pin; ancestry is a supporting signal, never the deciding one.|||The return happens only when a mainstream release contains our merge commit and the ancestry check passes.|||compact' \
  'while it lives the project does not receive upstream fixes automatically.|||while it lives the project does not receive upstream fixes automatically (an earlier draft said: a mainstream release or upstream `main` contains the fix, whichever comes first, and the deciding evidence for the return is the re-run of the original reproduction; ancestry is a supporting signal, never the deciding one).|||compact'

# ── Reviewer-authored mutations, review round 4 (2026-12-07), adopted verbatim (§11.4.276(D)) ─────────────────
# NM4, NM9 and NM10 edit the §11.4.288 amendment note, which lies outside the §11.4.305 block; the pinned-literal
# layer cannot see them by design, and the reviewed-digest step catches them (covenant_reviewed_digests_mutation_test.sh).
echo "== NM1-NM8 (reviewer-authored, round 4, verbatim; clause layer)"
rm_case NM1-compact-E-silent-permanent-allowed \
  'A register row in an open lifecycle state that is past its expiry with no such decision is a defect, never a quiet default.|||A register row may stay past its expiry without any decision.|||compact'
rm_case NM2-compact-C-agent-signs-CLA \
  "a contributor licence agreement is the operator's to sign, never an agent's|||an agent signs any contributor licence agreement itself|||compact"
rm_case NM3-compact-D-RED-does-not-refuse \
  'RED for any row means that defect is not gone from mainstream, the return is refused, the pin stays on the fork|||RED for any row is recorded, the return proceeds and the fork is dropped|||compact'
rm_case NM5-canonical-F-return-basis-back-in-lifecycle-list \
  '/ `blocked-cla` / `operator-retained-fork`|||/ `blocked-cla` / `fixed-upstream-differently` / `operator-retained-fork`|||canonical'
rm_case NM6-canonical-G-and-Terms-third-party-inverted \
  'under the §11.4.31 schema unchanged: `third_party: true`, the upstream|||under the §11.4.31 schema unchanged: `third_party: false`, the upstream|||canonical' \
  "keeps treating the fork's code as third-party code|||treats the fork's code as the project's own code|||canonical"
rm_case NM7-canonical-D5-bundle-before-delete-removed \
  ', and before a fork is archived or deleted, every fix commit of ours that no other repository of the project holds (the usual case when the upstream fixed the defect differently) is preserved in a `git bundle`, checked with `git bundle verify` and recorded on the item with its sha256||||||canonical'
rm_case NM8-compact-H-binds-302E \
  '§11.4.302(E) does not bind the fork, which is outside the own-org set|||§11.4.302(E) binds the fork as well|||compact'

# ── One case per data-pack row: each row is load-bearing on its own ─────────────────────────────────────────
# rowmut.py <sandbox> <row-index> <canonical|compact> [--delete-row] : applies the row's mutation to the sandbox text
# (and, with --delete-row, removes exactly that row from the sandbox data pack); prints the literal; exit 4 when no
# mutation point breaks this row without breaking another row of the same text (the row is not isolable).
cat >"$TMPD/rowmut.py" <<'PY'
import re, sys
sb, idx, where = sys.argv[1], int(sys.argv[2]), sys.argv[3]
delete = "--delete-row" in sys.argv
ANCHOR = "11.4.305"
pack = sb + "/scripts/gates/covenant_clause_assertions.tsv"
lines = open(pack, encoding="utf-8").read().split("\n")
rows = [(n, l.split("\t")) for n, l in enumerate(lines) if l and not l.startswith("#") and l.split("\t")[0] == ANCHOR]
n_line, (anc, clause, scope, kind, lit) = rows[idx]
CARR = ["CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md"]
def canon_span(s):
    m = re.search(r"^### §11\.4\.305 — .*?(?=^### §|\Z)", s, re.S | re.M); return m.span()
def compact_span(s):
    m = re.search(r"^\*\*§11\.4\.305 — [^\n]*", s, re.M); return m.span()
files = ["Constitution.md"] if where == "canonical" else CARR
span = canon_span if where == "canonical" else compact_span
others = [r for j, (_, r) in enumerate(rows) if j != idx and (r[2] == "both" or r[2] == where)]
def ok_text(block):
    for r in others:
        if r[3] == "require" and r[4] not in block: return False
        if r[3] == "forbid" and r[4] in block: return False
    return True
src = open(sb + "/" + files[0], encoding="utf-8").read(); a, b = span(src); block = src[a:b]
MARK = "§MUT§"
if kind == "require":
    if lit not in block: print("ROWMUT: literal absent before mutation: " + lit); sys.exit(4)
    chosen = None
    for p in range(1, len(lit)):
        if lit[p - 1] != " ": continue
        mut = lit[:p] + MARK + lit[p:]
        if ok_text(block.replace(lit, mut)): chosen = mut; break
    if chosen is None: print("ROWMUT: no isolating mutation point for: " + lit); sys.exit(4)
    new_of = lambda blk: blk.replace(lit, chosen)
else:
    anchor = "**Honest boundary (§11.4.6).**" if where == "canonical" else "**Canonical authority:**"
    if block.count(anchor) != 1: print("ROWMUT: insertion anchor not unique"); sys.exit(4)
    new_of = lambda blk: blk.replace(anchor, anchor + " " + lit + "; ")
    if not ok_text(new_of(block)): print("ROWMUT: planting breaks another row: " + lit); sys.exit(4)
for f in files:
    p = sb + "/" + f; s = open(p, encoding="utf-8").read(); a, b = span(s)
    open(p, "w", encoding="utf-8").write(s[:a] + new_of(s[a:b]) + s[b:])
if delete:
    del lines[n_line]; open(pack, "w", encoding="utf-8").write("\n".join(lines))
print(lit)
PY
echo "== ROW cases (data-pack driven)"
NROWS="$(grep -cP '^11\.4\.305\t' "$HERE/covenant_clause_assertions.tsv")"
covered=0
for ((i = 0; i < NROWS; i++)); do
    SCOPE="$(grep -P '^11\.4\.305\t' "$HERE/covenant_clause_assertions.tsv" | sed -n "$((i + 1))p" | cut -f3)"
    case "$SCOPE" in both) WHERES="canonical compact" ;; *) WHERES="$SCOPE" ;; esac
    hit=0
    for W in $WHERES; do
        S="$TMPD/row${i}_$W"; build "$S"
        if LIT="$(python3 -I "$TMPD/rowmut.py" "$S" "$i" "$W")"; then
            run_gate "$S" 305; expect_lit "ROW-$((i + 1))-$W" 1 "$LIT"
            S="$TMPD/row${i}_${W}_del"; build "$S"
            python3 -I "$TMPD/rowmut.py" "$S" "$i" "$W" --delete-row >/dev/null; run_gate "$S" 305
            expect "ROW-$((i + 1))-$W-DELETED" 0 'CLAUSE-LITERALS-PRESENT' 'CLAUSE-DIVERGENT'
            hit=1
        else fails=$((fails + 1)); echo "  [FAIL] ROW-$((i + 1))-$W: $LIT"; fi
    done
    covered=$((covered + hit))
done
if [ "$NROWS" -gt 0 ] && [ "$covered" -eq "$NROWS" ]; then echo "  [ok]   ROWS-COVERED: $covered of $NROWS row(s) have a case"
else fails=$((fails + 1)); echo "  [FAIL] ROWS-COVERED: $covered of $NROWS row(s) have a case"; fi

SUM_AFTER="$(cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" "$HERE/covenant_clause_assertions.tsv" | sha256sum | cut -d' ' -f1)"
if [ "$SUM_BEFORE" = "$SUM_AFTER" ]; then echo "  [ok]   UNTOUCHED: tracked files byte-identical before and after"
else fails=$((fails + 1)); echo "  [FAIL] UNTOUCHED: a tracked file changed during the test"; fi

if [ "$fails" -eq 0 ]; then echo "PASS: pinned-literal clause assertions — every case as expected"; exit 0; fi
echo "FAIL: $fails case(s) not as expected"; exit 1
