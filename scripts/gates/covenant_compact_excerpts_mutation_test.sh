#!/usr/bin/env bash
# covenant_compact_excerpts_mutation_test.sh — §1.1 paired-mutation test for the compact-excerpt step of
# lib/covenant_propagation_engine.sh (function _cpe_compact_excerpts, data pack covenant_compact_excerpt_anchors.tsv).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Five rounds of independent review of §11.4.305 found the compact carrier text (CLAUDE.md, AGENTS.md, GEMINI.md,
# QWEN.md) saying something different from the canonical Constitution.md text, while every gate stayed green.
# The measured root cause (re-analysis dossier, experiment E1): the compact block was an independent paraphrase,
# with only 4 of 55 fragments of six or more words found verbatim in the canonical block, so every fix round had to
# edit two texts by hand and their meaning drifted apart. Pinned phrases and a digest lock were layered on top and
# each layer had survivors (§11.4.250). The structural fix removes the paraphrase: for an anchor listed in the data
# pack, the compact block is the canonical title plus VERBATIM excerpts of the canonical block, joined by " […] ",
# and the engine checks every excerpt byte-for-byte against the canonical block. This test proves that check.
#
# Each case builds a throwaway copy of the governance files and the gate. The anchor's clause-assertion rows are
# removed, and the digest pack is re-recorded from the gate's own computed digests after the plant, so that only the
# excerpt step can decide the case:
#
#   X0  BASELINE               the real text                                        -> rc 0, COMPACT-EXCERPTS-VERBATIM
#   X1  WORD-CHANGED           one word of one excerpt changed in all four carriers -> rc 1, COMPACT-NOT-EXCERPT
#   X2  SHORT-EXCERPT          an excerpt under 40 characters                       -> rc 1
#   X3  ENDS-MID-SENTENCE      an excerpt that stops inside a sentence              -> rc 1
#   X4  STARTS-MID-SENTENCE    an excerpt that starts inside a canonical sentence   -> rc 1
#   X5  TITLE-CHANGED          the bold title differs from the canonical heading    -> rc 1
#   X6  POINTER-FORM           the carrier block replaced by a `- §… [full → …]` line -> rc 1
#   X7  ROWS-MISSING           the anchor's row deleted while the canonical names the pack -> rc 1
#   X8  PACK-MALFORMED         a row with one field                                 -> rc 2 BLIND
#   X9  FOREIGN-ROOT           --root a tree that is not the canon repository       -> rc 0, COMPACT-EXCERPTS-NOT-APPLICABLE
#   X10 ENGINE-MUTANT          the excerpt step disabled, X1 run                    -> rc 0 (the X1 FAIL comes from the step)
#   X11 OLD-PARAPHRASE         the compact block of 4a941797 (the round-5 paraphrase) -> rc 1
#   X12 OTHER-ANCHOR           the §11.4.304 gate (not listed)                      -> rc 0, no excerpt line
#   X13 TRAILING-TEXT          a second, unchecked line added inside the block      -> rc 1
#   UNTOUCHED                  the tracked files are unchanged after the run
#
# RED first, measured 2026-12-08: (1) the first draft of this test, run against the engine before the excerpt step
# existed, gave 2 pass / 13 fail; part of that run was a defect of the test itself (a sandbox path with a space was
# word-split, so several edits never applied), fixed before any GREEN was taken; (2) the fixed test, the new engine and
# the round-5 text of 4a941797 (paraphrase compact block): 9 pass / 6 fail, X0 BASELINE failing with COMPACT-NOT-EXCERPT
# (docs/qa/anchor_305_structural_2026-12-08/red_excerpt_test_on_4a941797_text.txt); (3) GREEN on the excerpt text:
# 15 pass / 0 fail (green_excerpt_test.txt in the same directory). Engine mutants OM4-OM9 (start, end, length, title,
# trailing-text and row-floor checks removed) are each killed by this test (own_engine_mutants.txt there).
#
# Usage: covenant_compact_excerpts_mutation_test.sh
# Exit:  0 every case as expected · 1 a case not as expected · 2 environment error.
# Side-effects: a mktemp sandbox under $TMPDIR, removed on exit. The tracked tree is never edited.
# Dependencies: bash, python3, coreutils, git (X11 reads the old text with `git show`). Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
for f in "$REPO/Constitution.md" "$REPO/CLAUDE.md" "$REPO/AGENTS.md" "$REPO/GEMINI.md" "$REPO/QWEN.md" \
         "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$REPO/scripts/lib/gate_env_override.sh" \
         "$HERE/covenant_propagation_anchors.tsv" "$HERE/covenant_clause_assertions.tsv" "$HERE/covenant_reviewed_digests.tsv" \
         "$HERE/cm_covenant_114_305_propagation.sh" "$HERE/cm_covenant_114_304_propagation.sh"; do
    [ -f "$f" ] || { echo "ENV: missing $f"; exit 2; }
done
command -v python3 >/dev/null 2>&1 || { echo "ENV: python3 absent"; exit 2; }
XPACK="$HERE/covenant_compact_excerpt_anchors.tsv"

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/compact_excerpt_mut.XXXXXX")" || exit 2
trap 'rm -rf "${TMPD:?}"' EXIT INT TERM
tracked_sum() { cat "$REPO/Constitution.md" "$REPO"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$HERE/lib/covenant_propagation_engine.sh" \
    "$HERE/covenant_clause_assertions.tsv" "$HERE/covenant_reviewed_digests.tsv" ${XPACK:+"$XPACK"} 2>/dev/null | sha256sum | cut -d' ' -f1; }
SUM_BEFORE="$(tracked_sum)"

build() { # $1 sandbox dir -> fresh copy, clause rows of 11.4.305 removed
    local sb="$1"
    mkdir -p "$sb/scripts/gates/lib" "$sb/scripts/lib"
    cp "$REPO/Constitution.md" "$REPO/CLAUDE.md" "$REPO/AGENTS.md" "$REPO/GEMINI.md" "$REPO/QWEN.md" "$sb/"
    cp "$HERE/lib/covenant_propagation_engine.sh" "$HERE/lib/pointer_carrier.sh" "$sb/scripts/gates/lib/"
    cp "$REPO/scripts/lib/gate_env_override.sh" "$sb/scripts/lib/"
    cp "$HERE/covenant_propagation_anchors.tsv" "$HERE/covenant_reviewed_digests.tsv" "$HERE/cm_covenant_114_305_propagation.sh" \
       "$HERE/cm_covenant_114_304_propagation.sh" "$sb/scripts/gates/"
    grep -v $'^11\\.4\\.305\t' "$HERE/covenant_clause_assertions.tsv" > "$sb/scripts/gates/covenant_clause_assertions.tsv"
    [ -f "$XPACK" ] && cp "$XPACK" "$sb/scripts/gates/"
    return 0
}
OUT=""; RC=0
run_raw() { # $1 sandbox  [$2 slug]  [$3 root]
    local sb="$1" slug="${2:-305}" root="${3:-$1}"
    OUT="$(cd "$sb" && env -u COVENANT_PROPAGATION_ANCHORS -u HELIX_TEST_MODE -u CPE_REQUIRE_INDEPENDENT_DIGESTS \
        bash "$sb/scripts/gates/cm_covenant_114_${slug}_propagation.sh" --root "$root" --quiet 2>&1)"; RC=$?
}
rerecord() { # $1 sandbox — re-record the 11.4.305 digests from the gate's own computed values (digest step neutral)
    local sb="$1" line pack="$1/scripts/gates/covenant_reviewed_digests.tsv"
    run_raw "$sb"
    printf '%s' "$OUT" > "$sb/gate_out.txt"
    python3 -I - "$pack" "$sb/gate_out.txt" <<'PY' || true
import re, sys
pack = sys.argv[1]
out = open(sys.argv[2], encoding="utf-8").read()
comp = {}
for m in re.finditer(r"REVIEWED-DIGEST-MISMATCH §11\.4\.305 (canonical-block|compact-block|note) (\S+)(?: «(.*?)»)? — recorded ([0-9a-f]{64}), computed ([0-9a-f]{64})", out):
    body, _file, loc, old, new = m.groups()
    comp[old] = new
L = open(pack, encoding="utf-8").read().split("\n")
for i, l in enumerate(L):
    a = l.split("\t")
    if len(a) == 5 and a[0] == "11.4.305" and a[3] in comp:
        a[3] = comp[a[3]]; L[i] = "\t".join(a)
open(pack, "w", encoding="utf-8").write("\n".join(L))
PY
}
run() { rerecord "$1"; run_raw "$@"; }
pass=0; fail=0
expect() { # $1 name  $2 expected rc  [$3 required output substring]
    local name="$1" want="$2" needle="${3:-}"
    if [ "$RC" -eq "$want" ] && { [ -z "$needle" ] || grep -qF -- "$needle" <<<"$OUT"; }; then
        pass=$((pass + 1)); echo "PASS $name (rc $RC)"
    else
        fail=$((fail + 1)); echo "FAIL $name (rc $RC, want $want${needle:+, needle «$needle»})"
        grep -E 'EXCERPT|DIGEST|BLIND|FAIL|PASS' <<<"$OUT" | head -5 | sed 's/^/    /'
    fi
}
carr() { local sb="$1"; printf '%s\n' "$sb/CLAUDE.md" "$sb/AGENTS.md" "$sb/GEMINI.md" "$sb/QWEN.md"; }
# edit_compact <sandbox> <python-expression over `b` (the compact block line) returning the new line>
edit_compact() {
    local sb="$1" expr="$2"
    python3 -I - "$expr" $(carr "$sb") <<'PY'
import sys
expr, files = sys.argv[1], sys.argv[2:]
SEP = " […] "
for f in files:
    lines = open(f, encoding="utf-8").read().split("\n")
    idx = [i for i, l in enumerate(lines) if l.startswith("**§11.4.305 — ")]
    if len(idx) != 1:
        print("EDIT-FAIL no single compact line in", f); sys.exit(3)
    b = lines[idx[0]]
    head, body = b.split(".** ", 1)
    segs = body.split(SEP)
    # eval is safe here: every expression is a constant written in this test file, never external input
    new = eval(expr, {"b": b, "head": head, "body": body, "segs": segs, "SEP": SEP})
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

S="$TMPD/x0"; build "$S"; run "$S"; expect "X0 BASELINE" 0 "COMPACT-EXCERPTS-VERBATIM"
# X1 one word of the first excerpt changed (first " the " -> " a ")
case_edit "X1 WORD-CHANGED" 1 COMPACT-NOT-EXCERPT 'head + ".** " + SEP.join([segs[0].replace(" the ", " a ", 1)] + segs[1:])'
# X2 an excerpt shorter than 40 characters (a real canonical sentence-end fragment kept verbatim)
case_edit "X2 SHORT-EXCERPT" 1 COMPACT-NOT-EXCERPT 'head + ".** " + SEP.join(segs + ["§11.4.305."])'
# X3 the last excerpt cut inside a sentence (drop its final character and the word before it)
case_edit "X3 ENDS-MID-SENTENCE" 1 COMPACT-NOT-EXCERPT 'head + ".** " + SEP.join(segs[:1] + [segs[1].rsplit(" ", 1)[0]] + segs[2:])'
# X4 an excerpt that starts after the first word of a canonical sentence
case_edit "X4 STARTS-MID-SENTENCE" 1 COMPACT-NOT-EXCERPT 'head + ".** " + SEP.join(segs[:1] + [segs[1].split(" ", 1)[1][0].upper() + segs[1].split(" ", 1)[1][1:]] + segs[2:])'
# X5 the bold title differs from the canonical heading
case_edit "X5 TITLE-CHANGED" 1 COMPACT-NOT-EXCERPT 'head.replace("Upstream fork-fix-contribute-return", "Upstream fork-fix-contribute-forget", 1) + ".** " + body'
# X6 the carrier block replaced by a compact-index pointer line
case_edit "X6 POINTER-FORM" 1 COMPACT-NOT-EXCERPT '"- §11.4.305 — Upstream fork-fix-contribute-return [full → docs/x.md]"'
# X13 a second line inside the block that no excerpt check reads
S="$TMPD/x13"; build "$S"
if python3 -I - $(carr "$S") <<'PY'
import sys
for f in sys.argv[1:]:
    lines = open(f, encoding="utf-8").read().split("\n")
    idx = [i for i, l in enumerate(lines) if l.startswith("**§11.4.305 — ")]
    if len(idx) != 1: sys.exit(3)
    lines.insert(idx[0] + 1, "A fork may stay permanent without any decision.")
    open(f, "w", encoding="utf-8").write("\n".join(lines))
PY
then run "$S"; expect "X13 TRAILING-TEXT" 1 COMPACT-NOT-EXCERPT
else fail=$((fail + 1)); echo "FAIL X13 TRAILING-TEXT (plant did not apply)"; fi
# X7 the anchor's pack row deleted while the canonical block names the pack
S="$TMPD/x7"; build "$S"
if [ -f "$S/scripts/gates/covenant_compact_excerpt_anchors.tsv" ]; then
    grep -v $'^11\\.4\\.305\t' "$S/scripts/gates/covenant_compact_excerpt_anchors.tsv" > "$S/x.tmp" && mv "$S/x.tmp" "$S/scripts/gates/covenant_compact_excerpt_anchors.tsv"
fi
run "$S"; expect "X7 ROWS-MISSING" 1 COMPACT-EXCERPT-ROWS-MISSING
# X8 a malformed row
S="$TMPD/x8"; build "$S"; printf '11.4.999\n' >> "$S/scripts/gates/covenant_compact_excerpt_anchors.tsv"; run_raw "$S"; expect "X8 PACK-MALFORMED" 2
# X9 foreign root
S="$TMPD/x9"; build "$S"; mkdir -p "$TMPD/x9root"; cp "$S"/{CLAUDE,AGENTS,GEMINI,QWEN}.md "$TMPD/x9root/"
run_raw "$S" 305 "$TMPD/x9root"; expect "X9 FOREIGN-ROOT" 0 "COMPACT-EXCERPTS-NOT-APPLICABLE"
# X10 engine mutant: the step call disabled; X1's edit must then pass
S="$TMPD/x10"; build "$S"
if python3 -I - "$S/scripts/gates/lib/covenant_propagation_engine.sh" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
o = "_cpe_compact_excerpts || _cpe_excerpt_rc=$?"
if s.count(o) != 1: sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(o, "true || _cpe_excerpt_rc=$?"))
PY
then
    if edit_compact "$S" 'head + ".** " + SEP.join([segs[0].replace(" the ", " a ", 1)] + segs[1:])'; then run "$S"; expect "X10 ENGINE-MUTANT" 0
    else fail=$((fail + 1)); echo "FAIL X10 ENGINE-MUTANT (edit did not apply)"; fi
else fail=$((fail + 1)); echo "FAIL X10 ENGINE-MUTANT (excerpt step absent from the engine)"; fi
# X11 the round-5 paraphrase (4a941797) put back in all four carriers
S="$TMPD/x11"; build "$S"
OLD="$(git -C "$REPO" show 4a941797:CLAUDE.md 2>/dev/null | grep '^\*\*§11\.4\.305 — ' || true)"
if [ -n "$OLD" ] && python3 -I - "$OLD" $(carr "$S") <<'PY'
import sys
old, files = sys.argv[1], sys.argv[2:]
for f in files:
    lines = open(f, encoding="utf-8").read().split("\n")
    idx = [i for i, l in enumerate(lines) if l.startswith("**§11.4.305 — ")]
    if len(idx) != 1: sys.exit(3)
    lines[idx[0]] = old
    open(f, "w", encoding="utf-8").write("\n".join(lines))
PY
then run "$S"; expect "X11 OLD-PARAPHRASE" 1 COMPACT-NOT-EXCERPT
else fail=$((fail + 1)); echo "FAIL X11 OLD-PARAPHRASE (old text not readable from git: control needle failed)"; fi
# X12 an anchor with no row
S="$TMPD/x12"; build "$S"; run_raw "$S" 304
if [ "$RC" -eq 0 ] && ! grep -q 'COMPACT-EXCERPT' <<<"$OUT"; then pass=$((pass + 1)); echo "PASS X12 OTHER-ANCHOR (rc 0, no excerpt line)"
else fail=$((fail + 1)); echo "FAIL X12 OTHER-ANCHOR (rc $RC)"; fi

if [ "$SUM_BEFORE" = "$(tracked_sum)" ]; then pass=$((pass + 1)); echo "PASS UNTOUCHED (tracked files unchanged)"
else fail=$((fail + 1)); echo "FAIL UNTOUCHED (tracked files changed during the run)"; fi
echo "covenant_compact_excerpts_mutation_test: ${pass} pass, ${fail} fail"
[ "$fail" -eq 0 ]
