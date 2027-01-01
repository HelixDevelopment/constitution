#!/usr/bin/env bash
# covenant_compact_excerpts_mutation_test.sh — §1.1 paired-mutation test for the compact-excerpt step of
# lib/covenant_propagation_engine.sh (function _cpe_compact_excerpts, program lib/compact_excerpts.awk, selection
# pack covenant_compact_excerpt_anchors.tsv). Rewritten 2026-12-08 for the second structural round of §11.4.305
# (review findings F6 and F7).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The compact carrier block of §11.4.305 (CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md) is a FUNCTION of the canonical
# block and of the selection rows: the program splits the canonical block into whole sentences, rebuilds
#     **§<anchor> — <canonical title>.** <run> […] <run> … <run>
# and every carrier block must be exactly that line. The first version of the step only checked that each excerpt
# occurs in the canonical block; the round-1 review of the re-scope showed mutants that passed it (M1-M10: pointer
# line, reversed, dropped, cut, duplicated, out-of-context, and the row floor switched off by an edit of the very text
# it guards). This test adopts those mutants (the reviewer's expressions are kept; where an expression names an
# excerpt by its old position, the same cut is applied to the run that holds the same words now) and adds the
# author's own cases.
#
# Each case builds a throwaway copy of the governance files and the gate. The anchor's clause-assertion rows are
# removed, and the digest pack is re-recorded from the gate's own computed digests after the plant, so that only the
# excerpt step can decide the case (the reviewer's "rerec" mode):
#
#   Reviewer mutants (dossier review_anchor2_r1.md, table of section 3):
#   M1  POINTER-AS-EXCERPT     the body replaced by the canonical pointer sentence           -> rc 1 COMPACT-NOT-SELECTION
#   M2  REVERSED               the runs in reverse order                                     -> rc 1 COMPACT-NOT-SELECTION
#   M3  DROPPED                runs 14 and 17 dropped                                        -> rc 1 COMPACT-NOT-SELECTION
#   M4  CUT-AT-267D            the run holding «§11.4.267(D))» cut there                     -> rc 1 COMPACT-NOT-SELECTION
#   M5  DUPLICATED             run 17 repeated at the end                                    -> rc 1 COMPACT-NOT-SELECTION
#   M6  OUT-OF-CONTEXT         the verbatim fragment «(2) keep the fork as a maintained …» added -> rc 1
#   M7  CUT-AT-B2              the first run holding «(B)(2)» cut there                      -> rc 1 COMPACT-NOT-SELECTION
#   M8  CUT-AT-SECTION-DOT     the first run holding «(§11.» cut there                       -> rc 1 COMPACT-NOT-SELECTION
#   M10 FLOOR-BY-TEXT          the selection rows deleted, the pack name removed from the canonical block, a
#                              fabricated sentence added to the carriers                     -> rc 1 COMPACT-EXCERPT-ROWS-MISSING
#   Own cases:
#   X0  BASELINE               the real text                                                 -> rc 0 COMPACT-EXCERPTS-MATCH-SELECTION
#   O1  WORD-CHANGED           one word of run 1 changed in all four carriers                -> rc 1 COMPACT-NOT-SELECTION
#   O2  ONE-CARRIER            the same edit in CLAUDE.md only: the failure names CLAUDE.md and no other carrier
#   O3  TITLE-CHANGED          the bold title differs from the canonical heading             -> rc 1 COMPACT-NOT-SELECTION
#   O4  TRAILING-TEXT          a second line inside the block                                -> rc 1 COMPACT-NOT-SELECTION
#   O5  POINTER-LINE-FORM      the whole block replaced by a compact-index pointer line      -> rc 1 (any failing code)
#   O6  LEAD-MID-SENTENCE      a selection lead taken from the middle of a sentence          -> rc 1 COMPACT-SELECTION-INVALID
#   O7  ADJACENT-RUNS          a three-sentence run split into two adjacent rows             -> rc 1 COMPACT-SELECTION-INVALID
#   O8  RUN-LEAVES-PARAGRAPH   a row's sentence count larger than its paragraph              -> rc 1 COMPACT-SELECTION-INVALID
#   O9  PLACES-OUT-OF-ORDER    two rows with swapped place numbers                           -> rc 1 COMPACT-SELECTION-INVALID
#   O10 UNBALANCED-RUN         a stray «**» put into a selected canonical sentence            -> rc 1 COMPACT-SELECTION-INVALID
#   O11 PACK-MALFORMED         a row with one field                                          -> rc 2 BLIND
#   O12 PACK-ABSENT            the selection pack deleted (the anchor is in the floor)       -> rc 2 BLIND
#   O13 ENGINE-FLOOR-REMOVED   the floor emptied in the engine copy, M10 run                 -> rc 0 (the M10 FAIL comes from the floor)
#   O14 ENGINE-STEP-DISABLED   the step call disabled, O1 run                                -> rc 0 (the O1 FAIL comes from the step)
#   O15 NEEDLE-BLIND           the program's comparison disabled                             -> rc 2 BLIND (control needles)
#   O16 OLD-PARAPHRASE         the compact block of 4a941797 (round-5 paraphrase)            -> rc 1 COMPACT-NOT-SELECTION
#   O17 OLD-EXCERPTS           the compact block of 45550003 (round-1 excerpt list)          -> rc 1 COMPACT-NOT-SELECTION
#   O18 FOREIGN-ROOT           --root a tree that is not the canon repository                -> rc 0 COMPACT-EXCERPTS-NOT-APPLICABLE
#   O19 OTHER-ANCHOR           the §11.4.304 gate (no rows, not in the floor)                -> rc 0, no excerpt line
#   O20 GENERATOR-ROUNDTRIP    carriers corrupted, then print_compact_excerpts.sh --write    -> rc 0 COMPACT-EXCERPTS-MATCH-SELECTION
#   O21 AWK-AGREEMENT          gawk, mawk, nawk and busybox awk give byte-identical print and segment output
#                              (an absent implementation is a SKIP, never a pass)
#   UNTOUCHED                  the tracked files are unchanged after the run
#
# RED first and GREEN: the outputs are in docs/qa/anchor_305_round2_2026-12-08/ (this test against the excerpt step
# of 45550003, and against the rebuilt step).
#
# Usage: covenant_compact_excerpts_mutation_test.sh
# Exit:  0 every case as expected · 1 a case not as expected · 2 environment error.
# Side-effects: a mktemp sandbox under $TMPDIR, removed on exit. The tracked tree is never edited.
# Dependencies: bash, python3, coreutils, awk, git (O16 and O17 read old text with `git show`; if the commits are
# absent those cases are SKIPPED and reported). Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
XPACK="$HERE/covenant_compact_excerpt_anchors.tsv"
XAWK="$HERE/lib/compact_excerpts.awk"
. "$HERE/lib/carrier_body.sh"   # carrier_body (context-efficiency WP5b): sandboxes get the FULL carrier text
for f in "$REPO/Constitution.md" "$REPO/CLAUDE.md" "$REPO/AGENTS.md" "$REPO/GEMINI.md" "$REPO/QWEN.md" \
         "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$REPO/scripts/lib/gate_env_override.sh" \
         "$HERE/covenant_propagation_anchors.tsv" "$HERE/covenant_clause_assertions.tsv" "$HERE/covenant_reviewed_digests.tsv" \
         "$HERE/cm_covenant_114_305_propagation.sh" "$HERE/cm_covenant_114_304_propagation.sh" "$XPACK" "$XAWK" \
         "$HERE/print_compact_excerpts.sh"; do
    [ -f "$f" ] || { echo "ENV: missing $f"; exit 2; }
done
command -v python3 >/dev/null 2>&1 || { echo "ENV: python3 absent"; exit 2; }

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/compact_excerpt_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMPD:?}"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
tracked_sum() { cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" \
    "$XAWK" "$XPACK" "$HERE/covenant_clause_assertions.tsv" "$HERE/covenant_reviewed_digests.tsv" 2>/dev/null | sha256sum | cut -d' ' -f1; }
SUM_BEFORE="$(tracked_sum)"

build() { # $1 sandbox dir -> fresh copy, clause rows of 11.4.305 removed
    local sb="${1:?}"
    mkdir -p "$sb/scripts/gates/lib" "$sb/scripts/lib"
    cp "$REPO/Constitution.md" "$sb/"
    for _c in CLAUDE.md AGENTS.md GEMINI.md QWEN.md; do cp -L "$(carrier_body "$REPO" "$_c")" "$sb/$_c"; done   # FULL text, thin or not (WP5b)
    cp "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$XAWK" "$HERE/lib/carrier_body.sh" "$sb/scripts/gates/lib/"
    cp "$REPO/scripts/lib/gate_env_override.sh" "$sb/scripts/lib/"
    cp "$HERE/covenant_propagation_anchors.tsv" "$HERE/covenant_reviewed_digests.tsv" "$HERE/cm_covenant_114_305_propagation.sh" \
       "$HERE/cm_covenant_114_304_propagation.sh" "$HERE/print_compact_excerpts.sh" "$XPACK" "$sb/scripts/gates/"
    grep -v $'^11\\.4\\.305\t' "$HERE/covenant_clause_assertions.tsv" > "$sb/scripts/gates/covenant_clause_assertions.tsv"
}
OUT=""; RC=0
run_raw() { # $1 sandbox  [$2 slug]  [$3 root]
    local sb="$1" slug="${2:-305}" root="${3:-$1}"
    OUT="$(cd "$sb" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE -u CPE_REQUIRE_INDEPENDENT_DIGESTS \
        bash "$sb/scripts/gates/cm_covenant_114_${slug}_propagation.sh" --root "$root" --quiet 2>&1)"; RC=$?
}
rerecord() { # $1 sandbox — re-record the 11.4.305 digests from the gate's own computed values (digest step neutral)
    local sb="$1" pack="$1/scripts/gates/covenant_reviewed_digests.tsv"
    # the real rows are independent-review rows bound to a tracked review file whose GO lines name the REAL digests; a
    # sandbox that edits the text and re-records the digest cannot satisfy that binding, so its rows become producer-recorded
    python3 -I - "$pack" <<'PY2' || true
import sys
L = open(sys.argv[1], encoding="utf-8").read().split("\n")
for i, l in enumerate(L):
    a = l.split("\t")
    if len(a) == 5 and a[0] == "11.4.305" and a[4].startswith("independent-review:"):
        a[4] = "producer: mutation sandbox"; L[i] = "\t".join(a)
open(sys.argv[1], "w", encoding="utf-8").write("\n".join(L))
PY2
    run_raw "$sb"
    printf '%s' "$OUT" > "$sb/gate_out.txt"
    python3 -I - "$pack" "$sb/gate_out.txt" <<'PY' || true
import re, sys
pack = sys.argv[1]
out = open(sys.argv[2], encoding="utf-8").read()
comp = {m.group(1): m.group(2) for m in re.finditer(r"REVIEWED-DIGEST-MISMATCH §11\.4\.305 .*? — recorded ([0-9a-f]{64}), computed ([0-9a-f]{64})", out)}
L = open(pack, encoding="utf-8").read().split("\n")
for i, l in enumerate(L):
    a = l.split("\t")
    if len(a) == 5 and a[0] == "11.4.305" and a[3] in comp:
        a[3] = comp[a[3]]; L[i] = "\t".join(a)
open(pack, "w", encoding="utf-8").write("\n".join(L))
PY
}
run() { rerecord "$1"; run_raw "$@"; }
pass=0; fail=0; skip=0
ok()  { pass=$((pass + 1)); echo "PASS $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; grep -E 'EXCERPT|SELECTION|DIGEST|BLIND|MISSING|DIVERGENT|FAIL' <<<"$OUT" | head -6 | sed 's/^/    /'; }
expect() { # $1 name  $2 expected rc  [$3 required output substring]; rc 2 also requires a BLIND line
    local name="$1" want="$2" needle="${3:-}"
    if [ "$RC" -eq "$want" ] && { [ -z "$needle" ] || grep -qF -- "$needle" <<<"$OUT"; } \
       && { [ "$want" -ne 2 ] || grep -q 'BLIND' <<<"$OUT"; }; then ok "$name (rc $RC)"
    else bad "$name (rc $RC, want $want${needle:+, needle «$needle»})"; fi
}
carr() { local sb="$1"; printf '%s\n' "$sb/CLAUDE.md" "$sb/AGENTS.md" "$sb/GEMINI.md" "$sb/QWEN.md"; }
# edit_compact <sandbox> <python-expression over the compact line> [carrier files…]
# Names in the expression: b (the line), head (up to the title's closing «.**»), body, segs (the runs), SEP,
# cut(segs, text) (the first run holding text, cut just after it).
edit_compact() {
    local sb="$1" expr="$2"; shift 2
    local files=("$@"); [ "${#files[@]}" -gt 0 ] || mapfile -t files < <(carr "$sb")
    python3 -I - "$expr" "${files[@]}" <<'PY'
import sys
expr, files = sys.argv[1], sys.argv[2:]
SEP = " […] "
def cut(segs, text):
    i = next(k for k, s in enumerate(segs) if text in s)
    return segs[:i] + [segs[i][:segs[i].index(text) + len(text)]] + segs[i + 1:]
for f in files:
    lines = open(f, encoding="utf-8").read().split("\n")
    idx = [i for i, l in enumerate(lines) if l.startswith("**§11.4.305 — ")]
    if len(idx) != 1:
        print("EDIT-FAIL no single compact line in", f); sys.exit(3)
    b = lines[idx[0]]
    head, body = b.split(".** ", 1)
    segs = body.split(SEP)
    # eval is safe here: every expression is a constant written in this test file, never external input
    new = eval(expr, {"b": b, "head": head, "body": body, "segs": segs, "SEP": SEP, "cut": cut})
    if new == b:
        print("EDIT-FAIL expression changed nothing in", f); sys.exit(3)
    lines[idx[0]] = new
    open(f, "w", encoding="utf-8").write("\n".join(lines))
PY
}
case_edit() { # $1 name  $2 rc  $3 needle  $4 expression
    local sb="$TMPD/${1%% *}"; build "$sb"
    if edit_compact "$sb" "$4"; then run "$sb"; expect "$1" "$2" "$3"
    else fail=$((fail + 1)); echo "FAIL $1 (edit did not apply)"; fi
}
# edit_file <file> <python statement over s (the text) that sets s>
edit_file() {
    python3 -I - "$1" "$2" <<'PY'
import sys
p, stmt = sys.argv[1], sys.argv[2]
s = open(p, encoding="utf-8").read(); old = s
ns = {"s": s}; exec(stmt, ns); s = ns["s"]   # constant statements written in this file only
if s == old:
    print("EDIT-FAIL statement changed nothing in", p); sys.exit(3)
open(p, "w", encoding="utf-8").write(s)
PY
}
case_pack() { # $1 name  $2 rc  $3 needle  $4 statement over the selection pack text
    local sb="$TMPD/${1%% *}"; build "$sb"
    if edit_file "$sb/scripts/gates/covenant_compact_excerpt_anchors.tsv" "$4"; then run "$sb"; expect "$1" "$2" "$3"
    else fail=$((fail + 1)); echo "FAIL $1 (pack edit did not apply)"; fi
}
replace_compact() { # $1 sandbox  $2 new line -> every carrier's compact line becomes $2
    python3 -I - "$2" $(carr "$1") <<'PY'
import sys
new, files = sys.argv[1], sys.argv[2:]
for f in files:
    lines = open(f, encoding="utf-8").read().split("\n")
    idx = [i for i, l in enumerate(lines) if l.startswith("**§11.4.305 — ")]
    if len(idx) != 1: sys.exit(3)
    lines[idx[0]] = new
    open(f, "w", encoding="utf-8").write("\n".join(lines))
PY
}
CA='**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.305.'
M10_PACK='s = "\n".join(l for l in s.split("\n") if not l.startswith("11.4.305\t"))'
M10_CANON='s = s.replace("covenant_compact_excerpt_anchors.tsv", "the selection file")'
M10_CARR='head + ".** " + SEP.join(segs + ["A fork may stay permanent without any decision."])'

S="$TMPD/x0"; build "$S"; run "$S"; expect "X0 BASELINE" 0 "COMPACT-EXCERPTS-MATCH-SELECTION"

# ── Reviewer mutants M1-M8, M10 ──
case_edit "M1 POINTER-AS-EXCERPT" 1 COMPACT-NOT-SELECTION "head + '.** ' + '$CA'"
case_edit "M2 REVERSED" 1 COMPACT-NOT-SELECTION 'head + ".** " + SEP.join(list(reversed(segs)))'
case_edit "M3 DROPPED" 1 COMPACT-NOT-SELECTION 'head + ".** " + SEP.join([s for i,s in enumerate(segs,1) if i not in (14,17)])'
case_edit "M4 CUT-AT-267D" 1 COMPACT-NOT-SELECTION 'head + ".** " + SEP.join(cut(segs, "§11.4.267(D))"))'
case_edit "M5 DUPLICATED" 1 COMPACT-NOT-SELECTION 'head + ".** " + SEP.join(segs + [segs[16]])'
case_edit "M6 OUT-OF-CONTEXT" 1 COMPACT-NOT-SELECTION 'head + ".** " + SEP.join(segs[:23] + ["(2) keep the fork as a maintained component (state `operator-retained-fork`)"] + segs[23:])'
case_edit "M7 CUT-AT-B2" 1 COMPACT-NOT-SELECTION 'head + ".** " + SEP.join(cut(segs, "(B)(2)"))'
case_edit "M8 CUT-AT-SECTION-DOT" 1 COMPACT-NOT-SELECTION 'head + ".** " + SEP.join(cut(segs, "(§11."))'
S="$TMPD/m10"; build "$S"
if edit_file "$S/scripts/gates/covenant_compact_excerpt_anchors.tsv" "$M10_PACK" && edit_file "$S/Constitution.md" "$M10_CANON" \
   && edit_compact "$S" "$M10_CARR"; then run "$S"; expect "M10 FLOOR-BY-TEXT" 1 COMPACT-EXCERPT-ROWS-MISSING
else fail=$((fail + 1)); echo "FAIL M10 FLOOR-BY-TEXT (plant did not apply)"; fi

# ── Own cases ──
case_edit "O1 WORD-CHANGED" 1 COMPACT-NOT-SELECTION 'head + ".** " + SEP.join([segs[0].replace(" the ", " a ", 1)] + segs[1:])'
S="$TMPD/o2"; build "$S"
if edit_compact "$S" 'head + ".** " + SEP.join([segs[0].replace(" the ", " a ", 1)] + segs[1:])' "$S/CLAUDE.md"; then
    run "$S"
    if [ "$RC" -eq 1 ] && grep -q 'COMPACT-NOT-SELECTION §11\.4\.305 CLAUDE\.md' <<<"$OUT" \
       && ! grep -qE 'COMPACT-NOT-SELECTION §11\.4\.305 (AGENTS|GEMINI|QWEN)\.md' <<<"$OUT"; then ok "O2 ONE-CARRIER (rc 1, only CLAUDE.md named)"
    else bad "O2 ONE-CARRIER (rc $RC)"; fi
else fail=$((fail + 1)); echo "FAIL O2 ONE-CARRIER (edit did not apply)"; fi
case_edit "O3 TITLE-CHANGED" 1 COMPACT-NOT-SELECTION 'head.replace("Upstream fork-fix-contribute-return", "Upstream fork-fix-contribute-forget", 1) + ".** " + body'
S="$TMPD/o4"; build "$S"
if python3 -I - $(carr "$S") <<'PY'
import sys
for f in sys.argv[1:]:
    lines = open(f, encoding="utf-8").read().split("\n")
    idx = [i for i, l in enumerate(lines) if l.startswith("**§11.4.305 — ")]
    if len(idx) != 1: sys.exit(3)
    lines.insert(idx[0] + 1, "A fork may stay permanent without any decision.")
    open(f, "w", encoding="utf-8").write("\n".join(lines))
PY
then run "$S"; expect "O4 TRAILING-TEXT" 1 COMPACT-NOT-SELECTION
else fail=$((fail + 1)); echo "FAIL O4 TRAILING-TEXT (plant did not apply)"; fi
S="$TMPD/o5"; build "$S"
if replace_compact "$S" "- §11.4.305 — Upstream fork-fix-contribute-return [full → docs/x.md]"; then run "$S"; expect "O5 POINTER-LINE-FORM" 1
else fail=$((fail + 1)); echo "FAIL O5 POINTER-LINE-FORM (plant did not apply)"; fi
# O6: the lead of row 1 replaced by words from the middle of that sentence
case_pack "O6 LEAD-MID-SENTENCE" 1 COMPACT-SELECTION-INVALID 's = s.replace("11.4.305\t1\t3\tA THIRD-PARTY COMPONENT is any dependency", "11.4.305\t1\t3\tis any dependency", 1)'
# O7: row 1 (3 sentences) split into a 1-sentence row and an adjacent 2-sentence row; later places renumbered.
# The lead of the second row is read from the canonical block by the program's own segment mode.
S="$TMPD/o7"; build "$S"
if python3 -I - "$S/scripts/gates/covenant_compact_excerpt_anchors.tsv" "$S/Constitution.md" "$S/scripts/gates/lib/compact_excerpts.awk" <<'PY'
import sys, subprocess
pack, canon, awkp = sys.argv[1], sys.argv[2], sys.argv[3]
L = open(pack, encoding="utf-8").read().split("\n")
rows = [i for i, l in enumerate(L) if l.startswith("11.4.305\t")]
a = L[rows[0]].split("\t")
if a[1] != "1" or a[2] != "3": sys.exit(3)
blk = open(canon, encoding="utf-8").read().split("\n")
st = next(i for i, l in enumerate(blk) if l.startswith("### §11.4.305 — "))
en = next((i for i in range(st + 1, len(blk)) if blk[i].startswith("### §") or blk[i].startswith("## ")), len(blk))
out = subprocess.run(["awk", "-v", "mode=segments", "-f", awkp], input="\n".join(blk[st:en]) + "\n",
                     capture_output=True, text=True, env={"LC_ALL": "C", "PATH": "/usr/bin:/bin"}).stdout
segs = [x.split("\t", 2) for x in out.split("\n") if x]
k = next(i for i, x in enumerate(segs) if x[2].startswith(a[3]))
lead2 = " ".join(segs[k + 1][2].split(" ")[:4])
new = [f"11.4.305\t1\t1\t{a[3]}", f"11.4.305\t2\t2\t{lead2}"]
for n, i in enumerate(rows[1:], 3):
    b = L[i].split("\t"); b[1] = str(n); new.append("\t".join(b))
keep = [l for j, l in enumerate(L) if j not in rows]
open(pack, "w", encoding="utf-8").write("\n".join(keep[:rows[0]] + new + keep[rows[0]:]))
PY
then run "$S"; expect "O7 ADJACENT-RUNS" 1 "are adjacent in one paragraph"
else fail=$((fail + 1)); echo "FAIL O7 ADJACENT-RUNS (plant did not apply)"; fi
case_pack "O8 RUN-LEAVES-PARAGRAPH" 1 "leaves its canonical paragraph" 's = s.replace("11.4.305\t1\t3\tA THIRD-PARTY COMPONENT", "11.4.305\t1\t40\tA THIRD-PARTY COMPONENT", 1)'
case_pack "O9 PLACES-OUT-OF-ORDER" 1 "places must be 1, 2, 3" 's = s.replace("11.4.305\t1\t3\t", "11.4.305\tX1\t3\t", 1).replace("11.4.305\t2\t2\t", "11.4.305\t1\t2\t", 1).replace("11.4.305\tX1\t3\t", "11.4.305\t2\t3\t", 1)'
# O10: a stray «**» inside the first selected sentence of the canonical block
S="$TMPD/o10"; build "$S"
if edit_file "$S/Constitution.md" 's = s.replace("A THIRD-PARTY COMPONENT is any dependency the project", "A THIRD-PARTY COMPONENT is any dependency the ** project", 1)'; then
    run "$S"; expect "O10 UNBALANCED-RUN" 1 "unbalanced «**»"
else fail=$((fail + 1)); echo "FAIL O10 UNBALANCED-RUN (plant did not apply)"; fi
S="$TMPD/o11"; build "$S"; printf '11.4.999\n' >> "$S/scripts/gates/covenant_compact_excerpt_anchors.tsv"; run "$S"; expect "O11 PACK-MALFORMED" 2 "malformed row"
S="$TMPD/o12"; build "$S"; rm -f -- "${S:?}/scripts/gates/covenant_compact_excerpt_anchors.tsv"; run "$S"; expect "O12 PACK-ABSENT" 2 "data pack absent"
# O13: the engine floor emptied; the M10 plant must then pass (so the M10 FAIL comes from the floor)
S="$TMPD/o13"; build "$S"
if edit_file "$S/scripts/gates/lib/covenant_propagation_engine.sh" 's = s.replace("_CPE_EXCERPT_FLOOR=\" 11.4.305 \"", "_CPE_EXCERPT_FLOOR=\" \"", 1)' \
   && edit_file "$S/scripts/gates/covenant_compact_excerpt_anchors.tsv" "$M10_PACK" && edit_file "$S/Constitution.md" "$M10_CANON" \
   && edit_compact "$S" "$M10_CARR"; then
    run "$S"
    if [ "$RC" -eq 0 ] && ! grep -q 'COMPACT-' <<<"$OUT"; then ok "O13 ENGINE-FLOOR-REMOVED (rc 0, step silent: the floor is what kills M10)"
    else bad "O13 ENGINE-FLOOR-REMOVED (rc $RC)"; fi
else fail=$((fail + 1)); echo "FAIL O13 ENGINE-FLOOR-REMOVED (plant did not apply)"; fi
# O14: the step call disabled; O1's edit must then pass
S="$TMPD/o14"; build "$S"
if edit_file "$S/scripts/gates/lib/covenant_propagation_engine.sh" 's = s.replace("_cpe_compact_excerpts || _cpe_excerpt_rc=$?", "true || _cpe_excerpt_rc=$?", 1)' \
   && edit_compact "$S" 'head + ".** " + SEP.join([segs[0].replace(" the ", " a ", 1)] + segs[1:])'; then
    run "$S"; expect "O14 ENGINE-STEP-DISABLED" 0
else fail=$((fail + 1)); echo "FAIL O14 ENGINE-STEP-DISABLED (plant did not apply)"; fi
# O15: the program's carrier comparison disabled; the control needles must make the step BLIND
S="$TMPD/o15"; build "$S"
if edit_file "$S/scripts/gates/lib/compact_excerpts.awk" 's = s.replace("if (carrier != expected) {", "if (0) {", 1)'; then
    run "$S"; expect "O15 NEEDLE-BLIND" 2 "control needles failed"
else fail=$((fail + 1)); echo "FAIL O15 NEEDLE-BLIND (plant did not apply)"; fi
for pair in "O16 OLD-PARAPHRASE:4a941797" "O17 OLD-EXCERPTS:45550003"; do
    name="${pair%%:*}"; rev="${pair##*:}"; S="$TMPD/${name%% *}"; build "$S"
    OLD="$(git -C "$REPO" show "$rev:CLAUDE.md" 2>/dev/null | grep '^\*\*§11\.4\.305 — ' || true)"
    if [ -z "$OLD" ]; then skip=$((skip + 1)); echo "SKIP $name (commit $rev not readable here)"; continue; fi
    if replace_compact "$S" "$OLD"; then run "$S"; expect "$name" 1 COMPACT-NOT-SELECTION
    else fail=$((fail + 1)); echo "FAIL $name (plant did not apply)"; fi
done
S="$TMPD/o18"; build "$S"; mkdir -p "$TMPD/o18root"; cp "$S"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$TMPD/o18root/"
run_raw "$S" 305 "$TMPD/o18root"; expect "O18 FOREIGN-ROOT" 0 "COMPACT-EXCERPTS-NOT-APPLICABLE"
S="$TMPD/o19"; build "$S"; run_raw "$S" 304
if [ "$RC" -eq 0 ] && ! grep -q 'COMPACT-' <<<"$OUT"; then ok "O19 OTHER-ANCHOR (rc 0, no excerpt line)"
else bad "O19 OTHER-ANCHOR (rc $RC)"; fi
# O20: every carrier line corrupted, then the generator rewrites them; the gate must accept the result
S="$TMPD/o20"; build "$S"
if edit_compact "$S" 'head + ".** " + SEP.join(list(reversed(segs)))' \
   && (cd "$S" && bash scripts/gates/print_compact_excerpts.sh 11.4.305 --write >/dev/null 2>&1); then
    run "$S"; expect "O20 GENERATOR-ROUNDTRIP" 0 "COMPACT-EXCERPTS-MATCH-SELECTION"
else fail=$((fail + 1)); echo "FAIL O20 GENERATOR-ROUNDTRIP (generator did not run)"; fi
# O21: the program is run under every awk present; outputs must be byte-identical
canon_blk="$(awk -v a="### §11.4.305 — " 'index($0,a)==1{f=1;print;next} f&&/^(### §|## )/{exit} f' "$REPO/Constitution.md")"
sel_rows="$(awk -F'\t' '$1=="11.4.305"{print $2"\t"$3"\t"$4}' "$XPACK")"
ref=""; nimpl=0; agree=1
for impl in gawk mawk nawk busybox; do
    if [ "$impl" = busybox ]; then cmd=(busybox awk); else cmd=("$impl"); fi
    command -v "$impl" >/dev/null 2>&1 || { skip=$((skip + 1)); echo "SKIP O21 AWK-AGREEMENT[$impl] (not installed)"; continue; }
    h="$( { LC_ALL=C "${cmd[@]}" -v mode=print -v anchor=11.4.305 -f "$XAWK" <(printf '%s\n' "$canon_blk") <(printf '%s\n' "$sel_rows")
            LC_ALL=C "${cmd[@]}" -v mode=segments -f "$XAWK" <(printf '%s\n' "$canon_blk"); } | sha256sum | cut -d' ' -f1)"
    nimpl=$((nimpl + 1)); [ -z "$ref" ] && ref="$h"; [ "$h" = "$ref" ] || agree=0
done
if [ "$nimpl" -ge 2 ] && [ "$agree" -eq 1 ]; then ok "O21 AWK-AGREEMENT ($nimpl implementations, identical output)"
elif [ "$nimpl" -lt 2 ]; then skip=$((skip + 1)); echo "SKIP O21 AWK-AGREEMENT (fewer than two awk implementations)"
else fail=$((fail + 1)); echo "FAIL O21 AWK-AGREEMENT (outputs differ)"; fi

if [ "$SUM_BEFORE" = "$(tracked_sum)" ]; then ok "UNTOUCHED (tracked files unchanged)"
else fail=$((fail + 1)); echo "FAIL UNTOUCHED (tracked files changed during the run)"; fi
echo "covenant_compact_excerpts_mutation_test: ${pass} pass, ${fail} fail, ${skip} skip"
[ "$fail" -eq 0 ]
