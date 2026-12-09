#!/usr/bin/env bash
# upstream_fork_transitions_mutation_test.sh — §1.1 paired-mutation test for upstream_fork_transitions_check.py and its
# data pack upstream_fork_transitions.tsv (§11.4.305, second structural round of 2026-12-08, review finding F4).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The checker holds every row of the rule table to the canonical §11.4.305 text by quotation and checks fixed
# invariants over the rows in force. This test proves each part is load-bearing: every mutation below must make the
# checker refuse with the named check, and the baseline must pass. Copies are made in a mktemp sandbox; the tracked
# tree is never edited (checked by a checksum before and after).
#
#   T0   BASELINE            the real text and table                          -> rc 0
#   T1   RED-ON-45550003     the canonical text of the reviewed tip 45550003  -> rc 1 (TEXT, COVERAGE, NO-SILENT, ...);
#                            the refusal comes from the checker reading that text, not from rules typed into the test
#                            (SKIP, never a pass, when the commit is not in this clone)
#   RM1-RM4                  the reviewer-authored model mutants of the round-1 review of the structural re-scope
#                            (2026-12-08), adopted in meaning: the dossier's mutants were Python edits of pinset_model.py
#                            rules; here each is the same rule change written as a table edit:
#     RM1  a RED re-run of an `operator-workaround` row is ignored (proceeds)          -> rc 1, CONSEQUENCE since
#          round 3 (the quoted words do not state that consequence; was RED-ANY); O26 keeps RED-ANY load-bearing
#     RM2  a RED re-run of an `operator-retained-fork` row asks for a release instead  -> rc 1, RED-ANY
#     RM3  the closed-unmerged trigger of clause (E) is dropped for open rows          -> rc 1, ESCALATE
#     RM4  the branch-only escalation of an `unreadable` contribution of a terminal row is dropped -> rc 1, BRANCH
#   MR2-1, MR2-2, MR2-5      the reviewer-authored text mutants of the round-2 review of the second structural round
#                            (2026-12-09), adopted verbatim: the escalation of clause (E) dropped, the resolution of the
#                            (D)(3) integrity rule dropped, the JUSTIFIED definition broadened -> rc 1 (TEXT, TEXT, BOUND)
#   N1, N2b, N3, N4, N5, N6b, N8  the reviewer-authored text mutants of the round-3 review of the third structural
#                            round (2026-12-09), adopted verbatim (the Constitution.md edits; N6b's second edit is to the
#                            compact-excerpt pack, which this checker does not read): a condition put before a quoted
#                            clause, a new sentence, words inside a quoted sentence. All seven passed the round-3
#                            checker (rc 0); each must now fail SENTENCES (finding R3-1)
#   RV1-RV5, RV-REORDER-IN-D, RV10, RV11  the reviewer mutants of the round-4 review of the fourth structural round
#                            (2026-12-09), adopted verbatim: a sentence moved, duplicated or reordered, a sentence added
#                            before the Terms or after the Honest boundary (all passed the round-4 checker, rc 0;
#                            finding R4-1), a fragment sentence row, and the ANCHORED weakening (killed by O30)
#   O1-O39                   own mutants (one invariant or one text check each; listed in the case table below)
#   TXD, TX2                 the reviewer's text demonstrations of the round-5 review (2026-12-09), adopted verbatim:
#                            a sentence of clause (D) written twice, and an override appended at the end of the block
#                            (the round-5 reviewer mutants RX1 and RX2 of the checker survived the suite without them)
#   UNTOUCHED                the tracked tree is byte-identical after the run
#
# RED first: T1 is the RED. Measured 2026-12-08 on the vehicle: the checker on the text of 45550003 exits 1 with 65
# failures (docs/qa/anchor_305_round2_2026-12-08/red_transitions_45550003.txt).
#
# Third structural round, 2026-12-09 (finding R2-2): the checker gained BOUND (a quotation ends at a clause terminator)
# and CONSEQUENCE (a row's quotation holds the words of its consequence, from a fixed vocabulary in code). RED, measured
# before the change: MR2-1, MR2-2, MR2-5, O23 and O25 rc 0 on the round-2 checker and table, and O24 rc 1 from ESCALATE
# without a CONSEQUENCE line (O26 was added after that run)
# (docs/qa/anchor_305_round3_2026-12-09/red_transitions_round2_checker.txt).
#
# Fourth (structural) round, 2026-12-09 (finding R3-1): the checker gained SENTENCES, SENTENCE-CLASS and ANCHORED
# (every sentence of the Terms paragraph through the Honest boundary paragraph is quoted whole by exactly one
# `sentence` row). RED, measured before the change: N1, N2b, N3, N4, N5, N6b and N8 rc 0 on the round-3 checker and
# table (docs/qa/anchor_305_round4_2026-12-09/red_transitions_round3_checker.txt).
#
# Fifth (structural) round, 2026-12-09 (finding R4-1): SENTENCES compares the ordered, clause-keyed sentence rows with
# every sentence of the WHOLE block. RED, measured before the change: RV1, RV2, RV3, RV4, RV-REORDER-IN-D, O35, O36 and
# O37 rc 0 on the round-4 checker and table (docs/qa/anchor_305_round5_2026-12-09/red_transitions_round4_checker.txt).
#
# Usage: upstream_fork_transitions_mutation_test.sh
# Exit:  0 every case as expected · 1 a case not as expected · 2 environment error, or a case BLIND (its mutation
#        could not be applied, so it tested nothing; reported apart and never counted as a kill).
# Side-effects: a mktemp sandbox under $TMPDIR, removed on exit. Dependencies: bash, python3, git (for T1), coreutils.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
CHK="$HERE/upstream_fork_transitions_check.py"
TAB="$HERE/upstream_fork_transitions.tsv"
for f in "$REPO/Constitution.md" "$CHK" "$TAB"; do [ -f "$f" ] || { echo "ENV: missing $f"; exit 2; }; done
command -v python3 >/dev/null 2>&1 || { echo "ENV: python3 absent"; exit 2; }
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/fork_transitions_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMPD:?}"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
SUM_BEFORE="$(cat "$REPO/Constitution.md" "$CHK" "$TAB" | sha256sum | cut -d' ' -f1)"

# mutate.py <in-canon> <in-table> <out-canon> <out-table> <op>...
#   ops: del:<id>  set:<id>:<field>:<value>  add:<id>|<kind>|<from>|<event>|<to>|<quote>  addraw:<line>
#        canon:<old>=><new>  canon1:<old>=><new> (old must occur exactly once)  swap:<line prefix>|<i>|<j>  canondup
#        dupsent:<line prefix>|<i>  split:<line prefix>|<i>  append:<text>
cat > "$TMPD/mutate.py" <<'PY'
import sys
ci, ti, co, to = sys.argv[1:5]
canon = open(ci, encoding="utf-8").read()
lines = open(ti, encoding="utf-8").read().split("\n")
FIELDS = ["id", "kind", "frm", "event", "to", "text"]
for op in sys.argv[5:]:
    kind, _, arg = op.partition(":")
    if kind == "del":
        n = len(lines)
        lines = [l for l in lines if not l.startswith(arg + "\t")]
        assert len(lines) == n - 1, "del: no row " + arg
    elif kind == "set":
        rid, field, value = arg.split(":", 2)
        hit = 0
        for i, l in enumerate(lines):
            if l.startswith(rid + "\t"):
                f = l.split("\t"); f[FIELDS.index(field)] = value; lines[i] = "\t".join(f); hit += 1
        assert hit == 1, "set: no row " + rid
    elif kind == "add":
        f = arg.split("|"); assert len(f) == 6, "add: six fields"
        lines.append("\t".join(f))
    elif kind == "addraw":
        lines.append(arg)
    elif kind == "canon":
        old, new = arg.split("=>", 1)
        assert canon.count(old) >= 1, "canon: text not found: " + old[:60]
        canon = canon.replace(old, new)
    elif kind == "canon1":
        old, new = arg.split("=>", 1)
        assert canon.count(old) == 1, "canon1: text occurs %d times: %s" % (canon.count(old), old[:60])
        canon = canon.replace(old, new)
    elif kind == "swap":
        # swap:<line prefix>|<i>|<j>  swap sentences i and j (0-based, the checker's sentence rule) of the one line of
        # the §11.4.305 block that starts with the prefix (the round-4 reviewer's reorder demonstration, verbatim)
        import importlib.util, os
        spec = importlib.util.spec_from_file_location("chk", os.environ["FT_CHECKER"])
        m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
        pre, i, j = arg.split("|"); i, j = int(i), int(j)
        head = canon.index("### §11.4.305 — ")
        L = [l for l in canon[head:].split("\n") if l.startswith(pre)]
        assert len(L) >= 1, "swap: no line starts with " + pre
        line = L[0]; ss = m.sentences(line)
        a, b = ss[i], ss[j]
        assert line.count(a) == 1 and line.count(b) == 1 and canon.count(line) == 1, "swap: not unique"
        canon = canon.replace(line, line.replace(a, "\x00A").replace(b, a).replace("\x00A", b))
    elif kind == "swaprows":
        x, y = arg.split("|")
        ix = [k for k, l in enumerate(lines) if l.startswith(x + "\t")]
        iy = [k for k, l in enumerate(lines) if l.startswith(y + "\t")]
        assert len(ix) == 1 and len(iy) == 1, "swaprows: rows not found"
        lines[ix[0]], lines[iy[0]] = lines[iy[0]], lines[ix[0]]
    elif kind in ("dupsent", "split"):
        # dupsent:<line prefix>|<i>  sentence i of that line written twice in a row (same paragraph, same key)
        # split:<line prefix>|<i>    the line split into two paragraphs before sentence i
        import importlib.util, os
        spec = importlib.util.spec_from_file_location("chk", os.environ["FT_CHECKER"])
        m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
        pre, i = arg.split("|"); i = int(i)
        head = canon.index("### §11.4.305 — ")
        L = [l for l in canon[head:].split("\n") if l.startswith(pre)]
        assert len(L) == 1 and canon.count(L[0]) == 1, kind + ": the line is not unique"
        line = L[0]; ss = m.sentences(line); s = ss[i]
        assert line.count(s) == 1, kind + ": the sentence is not unique in its line"
        if kind == "dupsent":
            new = line.replace(s, s + " " + s)
        else:
            k = line.index(s)
            new = line[:k].rstrip() + "\n\n" + line[k:]
        canon = canon.replace(line, new)
    elif kind == "append":
        # append:<text>  a new paragraph after the last line of Constitution.md (the §11.4.305 block runs to the end)
        canon = canon.rstrip("\n") + "\n\n" + arg + "\n"
    elif kind == "canondup":
        h = [l for l in canon.split("\n") if l.startswith("### §11.4.305 — ")][0]
        canon = canon + "\n" + h + "\n"
    else:
        raise SystemExit("bad op " + op)
open(co, "w", encoding="utf-8").write(canon)
open(to, "w", encoding="utf-8").write("\n".join(lines))
PY

pass=0; fail=0; skip=0; blind=0
# A case whose mutation could not be applied tested nothing: it is BLIND (counted apart, exit 2 when nothing failed on
# behaviour), never a pass and never a kill. Before the round-5 review it counted as a failure, so a checker mutant that
# merely moved a `sed` target "failed" the suite without changing any verdict (finding R5-3: O32 and O38 under RX2).
blindcase() { echo "⚠️  BLIND $1"; blind=$((blind+1)); }
quote() { python3 -c 'import sys; [print(l.split("\t")[5]) for l in open(sys.argv[1], encoding="utf-8") if l.startswith(sys.argv[2] + "\t")]' "$TAB" "$1"; }
# run_case <name> <expected-rc> <expected-code-or-empty> [--checker FILE] -- <mutate ops...>
run_case() {
    local name="$1" want="$2" code="$3"; shift 3
    local checker="$CHK"
    if [ "${1:-}" = "--checker" ]; then checker="$2"; shift 2; fi
    [ "${1:-}" = "--" ] && shift
    local d="$TMPD/$name"; mkdir -p "$d"
    if ! FT_CHECKER="$CHK" python3 "$TMPD/mutate.py" "$REPO/Constitution.md" "$TAB" "$d/canon.md" "$d/table.tsv" "$@" > "$d/mutate.log" 2>&1; then
        blindcase "$name: mutation could not be applied: $(tail -n1 "$d/mutate.log")"; return
    fi
    python3 "$checker" --canon "$d/canon.md" --table "$d/table.tsv" > "$d/out.txt" 2>&1
    local rc=$?
    if [ "$rc" != "$want" ]; then
        echo "❌ $name: rc $rc, expected $want"; sed 's/^/      /' "$d/out.txt" | head -n 8; fail=$((fail+1)); return
    fi
    if [ -n "$code" ] && ! grep -q "^❌ $code: " "$d/out.txt"; then
        echo "❌ $name: rc $rc as expected, but no $code failure in the output"; head -n 5 "$d/out.txt" | sed 's/^/      /'; fail=$((fail+1)); return
    fi
    if [ "$want" = 2 ] && ! grep -q "^BLIND: " "$d/out.txt"; then
        echo "❌ $name: rc 2 without a BLIND reason"; fail=$((fail+1)); return
    fi
    echo "✅ $name: rc $rc${code:+ ($code)}"; pass=$((pass+1))
}

# ── baseline and RED on the reviewed tip ─────────────────────────────────────
run_case T0-BASELINE 0 "" --
if git -C "$REPO" cat-file -e 45550003:Constitution.md 2>/dev/null; then
    git -C "$REPO" show 45550003:Constitution.md > "$TMPD/canon_45550003.md"
    python3 "$CHK" --canon "$TMPD/canon_45550003.md" --table "$TAB" > "$TMPD/red_tip.txt" 2>&1; rc=$?
    if [ "$rc" = 1 ] && grep -q '^❌ NO-SILENT: ' "$TMPD/red_tip.txt" && grep -q '^❌ CARRIED-OUT: ' "$TMPD/red_tip.txt"; then
        echo "✅ T1-RED-ON-45550003: rc 1, $(grep '^❌ [A-Z-]*: ' "$TMPD/red_tip.txt" | grep -vc '^❌ UPSTREAM-FORK-TRANSITIONS: ') failure(s) incl. NO-SILENT and CARRIED-OUT"; pass=$((pass+1))
    else
        echo "❌ T1-RED-ON-45550003: rc $rc, expected 1 with NO-SILENT and CARRIED-OUT"; fail=$((fail+1))
    fi
else
    echo "⏭  T1-RED-ON-45550003: SKIP (commit 45550003 not in this clone; never counted as a pass)"; skip=$((skip+1))
fi

# ── reviewer mutants (round-1 review of the structural re-scope) ─────────────
# RM1 is refused by CONSEQUENCE since round 3 (its quotation does not say the return proceeds); O26 keeps RED-ANY tested.
run_case RM1-WORKAROUND-RED-IGNORED 1 CONSEQUENCE -- "add:RM1|red|operator-workaround|rerun|proceed|$(quote I1)"
run_case RM2-RETAINED-RED-ASKS 1 RED-ANY -- "add:RM2|red|operator-retained-fork|rerun|ask-release|$(quote G2)"
run_case RM3-NO-CLOSED-UNMERGED-ESCALATION 1 ESCALATE -- del:X2
run_case RM4-NO-UNREADABLE-BRANCH-ESCALATION 1 BRANCH -- del:X9

# ── reviewer mutants of the round-2 review of the second structural round (2026-12-09), adopted verbatim ────
# Each edits only the canonical TEXT (the table is unchanged). In round 2 all three passed the checker (rc 0), because
# the rows they touch quoted their trigger but not their consequence (finding R2-2).
run_case MR2-1-ESCALATION-DROPPED 1 TEXT -- "canon:the item is escalated to a recorded operator decision (§11.4.66, §11.4.267(D)) choosing one of=>the item stays open and is not escalated; a recorded operator decision (§11.4.66, §11.4.267(D)) may later choose one of"
run_case MR2-2-RESOLUTION-DROPPED 1 TEXT -- "canon:, a tracked item names the pin, and the item is resolved by moving the pin to a fork commit that contains a revert commit of the row (one is landed on the fork's \`main\` and recorded on the row when the row records none), after which the return is decided again=>"
run_case MR2-5-J1-BROADENED 1 BOUND -- "canon:or in state \`operator-retained-fork\`; a fork pin that is not justified=>or in state \`operator-retained-fork\`, or while any of its rows has ever been pinned; a fork pin that is not justified"

# ── own mutants ──────────────────────────────────────────────────────────────
run_case O1-NO-JUSTIFY-DEFINITION 1 JUSTIFY -- del:J1
run_case O2-NO-DECISION4-REVERT 1 CARRIED-OUT -- del:C4r
run_case O3-INTEGRITY-WITHOUT-RESOLVE 1 CARRIED-OUT -- set:I1:to:refuse
run_case O4-NO-REOPEN-OF-RETURNED-ROW 1 RE-OPEN -- del:R2
run_case O5-NO-PR-OPEN-TO-MERGED 1 PROGRESS -- del:T7
run_case O6-NO-BLOCKED-CLA-EXIT 1 PROGRESS -- del:T6
run_case O7-UNRECORDED-STATE-SENTENCE 1 COVERAGE -- del:B6
run_case O8-CANON-SENTENCE-REMOVED 1 TEXT -- "canon:(6) UNJUSTIFIED PIN — a fork pin that becomes unjustified=>(6) A fork pin that becomes unjustified"
run_case O9-CANON-WORD-CHANGED 1 TEXT -- "canon:or it carries no row) returns at once=>or it carries no row) returns later"
run_case O10-FABRICATED-QUOTATION 1 TEXT -- "add:O10|pin|unjustified|definition|return|a fork pin may stay on the fork without an expiry"
run_case O11-NEW-STATE-SENTENCE 1 COVERAGE -- "canon:A register row in an open lifecycle state that is past its expiry with no such decision is a defect, never a quiet default.=>A register row in an open lifecycle state that is past its expiry with no such decision is a defect, never a quiet default. A row in state \`forked\` may also stay without an expiry."
run_case O12-MISTRANSCRIBED-STATE 1 TEXT-STATES -- set:T1:to:upstream-merged
run_case O13-OPEN-COUNT-WRONG 1 VOCAB -- "canon:and the other seven are the open lifecycle states=>and the other six are the open lifecycle states" "set:V2:text:the terminal states are \`returned-to-mainstream\` and the three \`operator-*\` states, and the other six are the open lifecycle states"
run_case O14-NO-FIXED-DIFFERENTLY 1 ESCALATE -- del:X7
run_case O15-GREEN-ASKS 1 GREEN -- set:G1:to:ask-release
run_case O16-NO-PIN-RULE 1 NO-SILENT -- del:P1 del:P2 del:P3
run_case O17-NO-DECISION-2 1 DECISIONS -- del:D2
run_case O18-MALFORMED-ROW 2 "" -- "addraw:"$'BAD\trow\tforked\tpin\tfork-pinned'
run_case O19-CANON-DUPLICATED 2 "" -- canondup
sed 's/if para\[i\] in "\.?!":/if para[i] in "?!":/' "$CHK" > "$TMPD/checker_splitter_mutant.py"
if cmp -s "$CHK" "$TMPD/checker_splitter_mutant.py"; then blindcase "O20: splitter mutation did not apply";
else run_case O20-SPLITTER-NEEDLES 2 "" --checker "$TMPD/checker_splitter_mutant.py" --; fi
run_case O21-NO-EXPIRY-TRIGGER 1 ESCALATE -- del:X1
run_case O22-TERMS-HEADING-LOST 1 COVERAGE -- "canon:**Terms (named once).**=>**Terms.**"
run_case O23-QUOTE-WITHOUT-CONSEQUENCE 1 CONSEQUENCE -- "set:X1:text:When the expiry passes"
run_case O24-UNKNOWN-CONSEQUENCE-KIND 1 CONSEQUENCE -- set:X7:to:clause-Z
run_case O26-RED-PROCEEDS 1 RED-ANY -- del:R1 "add:O26|red|*|rerun|proceed|$(quote G1)"
run_case O25-QUOTE-CUT-BEFORE-TERMINATOR 1 BOUND -- "set:D2:text:(2) keep the fork as a maintained component (state \`operator-retained-fork\`)"

# ── reviewer mutants of the round-3 review of the third structural round (2026-12-09), adopted verbatim ────
run_case N1-P1-PREFIX-CONDITION 1 SENTENCES -- "canon:\`operator-retained-fork\`; a fork pin that is not justified is UNJUSTIFIED=>\`operator-retained-fork\`; where the operator records no objection, a fork pin that is not justified is UNJUSTIFIED"
run_case N2b-F1-RESTORED-NO-START-MOVE 1 SENTENCES -- "canon:\`operator-retained-fork\`; a fork pin that is not justified is UNJUSTIFIED=>\`operator-retained-fork\`; where the operator asks for it, a fork pin that is not justified is UNJUSTIFIED" "canon:with its sha256. (6) UNJUSTIFIED PIN —=>with its sha256. The next step binds only where the operator asks for it. (6) UNJUSTIFIED PIN —" "canon:upstream-merge cadence item instead), and a fork pin with no open row=>upstream-merge cadence item instead), where the operator asks for it, and a fork pin with no open row"
run_case N3-RED-OVERRIDABLE-PREFIX 1 SENTENCES -- "canon:(§11.4.262, §11.4.289). RED for any row means=>(§11.4.262, §11.4.289). Unless the operator overrides it, RED for any row means"
run_case N4-ESCALATION-SCOPED-PREFIX 1 SENTENCES -- "canon:never unbounded. When the expiry passes,=>never unbounded. For a fork the operator marks as urgent only: When the expiry passes,"
run_case N5-GREEN-GATED-PREFIX 1 SENTENCES -- "canon:under clause (B)(8). GREEN for every row, with no row=>under clause (B)(8). After a second operator sign-off, GREEN for every row, with no row"
run_case N6b-NEW-SENTENCE-WAIVES-RED 1 SENTENCES -- "canon:every open row of the pin set stays open. A RED re-run=>every open row of the pin set stays open. The operator may waive that refusal for a release. A RED re-run"
run_case N8-C4R-REVERT-PREFIX 1 SENTENCES -- "canon:land in the project's own code, a revert commit of the row lands=>land in the project's own code, unless the fork is archived, a revert commit of the row lands"

# ── own mutants of the sentence-level binding (fourth round) ─────────────────
run_case O27-SENTENCE-ROW-DELETED 1 SENTENCES -- del:S050
run_case O28-SENTENCE-ROW-DUPLICATED 1 SENTENCES -- "addraw:$(grep -P '^S050\t' "$TAB" | sed 's/^S050/S999/')"
run_case O29-SENTENCE-CLASS-FLIPPED 1 SENTENCE-CLASS -- "set:$(grep -P '^S[0-9]+\tsentence\t[A-Za-z-]+\tmodelled\t' "$TAB" | head -n1 | cut -f1):event:unmodelled"
# O30 (rebuilt in round 5, finding R4-3): the quotation must really occur in the block and really cross a sentence
# boundary, or the case tests nothing. Positive needle: it occurs exactly once in the canonical text.
O30Q='ERROR, never unbounded. When the expiry passes'
if [ "$(grep -cF -- "$O30Q" "$REPO/Constitution.md")" = 1 ]; then
    run_case O30-QUOTE-ACROSS-SENTENCES 1 ANCHORED -- "add:O30|prose|-|x|-|$O30Q"
    if grep -q '^❌ TEXT: row O30 ' "$TMPD/O30-QUOTE-ACROSS-SENTENCES/out.txt"; then
        echo "❌ O30-NEEDLE: the O30 quotation is not in the block, so ANCHORED was not what refused it"; fail=$((fail+1)); fi
else echo "❌ O30-NEEDLE: the O30 quotation does not occur exactly once in Constitution.md"; fail=$((fail+1)); fi
run_case O31-SENTENCE-ROW-PARTIAL 1 SENTENCES -- "set:S050:text:$(grep -P '^S050\t' "$TAB" | cut -f6 | cut -c1-40)"
run_case O33-HONEST-BOUNDARY-SENTENCE-ADDED 1 SENTENCES -- "canon:**Honest boundary (§11.4.6).** The project=>**Honest boundary (§11.4.6).** A RED re-run never refuses a return. The project"
# ── reviewer mutants of the round-4 review of the fourth structural round (2026-12-09), adopted verbatim ────
# RV1-RV4 edit only Constitution.md (RV1's and RV2's edits of the compact-excerpt pack are not read by this checker).
# All four passed the round-4 checker (rc 0) because it compared the SET of sentences of the Terms-to-Honest-boundary
# scope (finding R4-1); the ordered, clause-keyed sentence record of the whole block must refuse each.
run_case RV1-MOVE-RED-INTO-SECURITY 1 SENTENCES -- "canon1: RED for any row means that defect is not gone from mainstream, the return is refused, the pin stays on the fork and every open row of the pin set stays open.=>" "canon1: (5) After the disclosure point the normal lifecycle resumes from clause (B)(6).=> RED for any row means that defect is not gone from mainstream, the return is refused, the pin stays on the fork and every open row of the pin set stays open. (5) After the disclosure point the normal lifecycle resumes from clause (B)(6)."
run_case RV2-DUPLICATE-RETURN-INTO-SECURITY 1 SENTENCES -- "canon1: (2) Until the disclosure point the upstream agrees=> (10) RETURN — clause (D). (2) Until the disclosure point the upstream agrees"
run_case RV3-OVERRIDE-AFTER-HONEST-BOUNDARY 1 SENTENCES -- "canon1:"$'\n'"Composes §1.1 / §9.2 / §11.4.6 / §11.4.10=>"$'\n'"**(J) RELEASE OVERRIDE.** The operator may waive a RED refusal of clause (D)(3) for a release; the return then proceeds."$'\n\n'"Composes §1.1 / §9.2 / §11.4.6 / §11.4.10"
run_case RV4-OVERRIDE-IN-GAP-PARAGRAPH 1 SENTENCES -- "canon1:or never removed (a silent permanent fork that drifts away from upstream security and bug fixes).=>or never removed (a silent permanent fork that drifts away from upstream security and bug fixes). Where a clause below and this paragraph differ, this paragraph governs: a RED re-run of clause (D)(3) refuses the return only for a row in an open lifecycle state."
run_case RV5-EARLY-HONEST-BOUNDARY 1 SENTENCES -- "canon1:"$'\n'"**(D) RETURN TO MAINSTREAM.**=>"$'\n'"**Honest boundary (interim).** The checks of the clauses below are advisory."$'\n\n'"**(D) RETURN TO MAINSTREAM.**"
# the reviewer's reorder demonstration (demo/reorder/mk.py): sentences 2 and 3 of clause (D) swapped
run_case RV-REORDER-IN-D 1 SENTENCES -- "swap:**(D) RETURN TO MAINSTREAM.**|1|2"
# RV10's fixture: an extra sentence row quoting an in-block FRAGMENT of a sentence
run_case RV10-FRAGMENT-SENTENCE-ROW 1 SENTENCES -- "addraw:S999"$'\t'"sentence"$'\t'"Terms"$'\t'"unmodelled"$'\t'"-"$'\t'"A THIRD-PARTY COMPONENT is any dependency the project does not own"
# RV11 verbatim: ANCHORED weakened to "anywhere in the block"; with it the rebuilt O30 passes (rc 0), so O30 kills it.
sed 's/if q\["kind"\] != "sentence" and not any(q\["text"\] in s for s in sset):/if q["kind"] != "sentence" and q["text"] not in block:/' "$CHK" > "$TMPD/checker_rv11.py"
if cmp -s "$CHK" "$TMPD/checker_rv11.py"; then blindcase "RV11: mutation did not apply";
else run_case RV11-ANCHORED-IN-BLOCK-MUTANT 0 "" --checker "$TMPD/checker_rv11.py" -- "add:O30|prose|-|x|-|$O30Q"; fi

# ── own mutants of the ordered sentence record (fifth round) ──────────────────
run_case O34-SENTENCE-ROW-WRONG-CLAUSE 1 SENTENCES -- "set:S050:frm:Terms"
run_case O35-SENTENCE-ADDED-TO-GATE-PARAGRAPH 1 SENTENCES -- "canon1:Paired §1.1 mutations: delete a register field=>A RED re-run may be waived. Paired §1.1 mutations: delete a register field"
run_case O36-SENTENCE-ADDED-TO-HEADING 1 SENTENCES -- "canon1:### §11.4.305 — =>### §11.4.305 — Waivable. "
run_case O37-SENTENCE-ROWS-REORDERED 1 SENTENCES -- "swaprows:S050|S051"
# O32 (rebuilt): the ORDER of the comparison is load-bearing: with the ordered list compared as a set (the round-4
# shape) the checker lets the reviewer's reorder through, rc 0. The mutant must apply and must pass.
sed 's/    if recorded != expected:/    if set(recorded) != set(expected):/' "$CHK" > "$TMPD/checker_set_mutant.py"
if cmp -s "$CHK" "$TMPD/checker_set_mutant.py"; then blindcase "O32: set-comparison mutation did not apply";
else run_case O32-CHECKER-ORDER-IGNORED 0 "" --checker "$TMPD/checker_set_mutant.py" -- "swap:**(D) RETURN TO MAINSTREAM.**|1|2"; fi
# O38: the comparison itself is load-bearing: with it disabled (the round-5 analogue of the reviewer's RV10, whose
# target line no longer exists) the RV10 fixture passes, rc 0.
sed 's/    if recorded != expected:/    if False:/' "$CHK" > "$TMPD/checker_nocmp_mutant.py"
if cmp -s "$CHK" "$TMPD/checker_nocmp_mutant.py"; then blindcase "O38: comparison mutation did not apply";
else run_case O38-CHECKER-NO-SENTENCE-COMPARISON 0 "" --checker "$TMPD/checker_nocmp_mutant.py" -- "addraw:S999"$'\t'"sentence"$'\t'"Terms"$'\t'"unmodelled"$'\t'"-"$'\t'"A THIRD-PARTY COMPONENT is any dependency the project does not own"; fi

# ── reviewer text demonstrations of the round-5 review (2026-12-09), adopted verbatim (finding R5-3) ──────────
# TXD: the checker compares the sentences WITH multiplicity (killed by it: the reviewer's RX1, which de-duplicated the
# expected list). TX2: a sentence after the last recorded one is a difference (killed by it: RX2, which compared only a
# prefix of the expected list). The §11.4.305 block runs to the end of Constitution.md, so TX2 appends there.
run_case TXD-DUPLICATE-SENTENCE-SAME-PARAGRAPH 1 SENTENCES -- "dupsent:**(D) RETURN TO MAINSTREAM.**|0"
run_case TX2-OVERRIDE-APPENDED-AT-BLOCK-END 1 SENTENCES -- "append:**(J) RELEASE OVERRIDE.** The operator may waive a RED refusal of clause (D)(3) for a release; the return then proceeds."
# O39 (round-5 nit R5-5): clause (A) split before "A defect whose fix closes a security vulnerability"; the new
# paragraph's first word is one letter, so it is keyed `word-A`, not the clause letter `A`, and the split is seen.
run_case O39-CLAUSE-A-SPLIT-ON-ONE-LETTER-WORD 1 SENTENCES -- "split:**(A) |$(python3 -I -c '
import importlib.util, sys
s = importlib.util.spec_from_file_location("c", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
b = m.canonical_block(open(sys.argv[2], encoding="utf-8").read())
l = [x for x in b.split("\n") if x.startswith("**(A) ")][0]
print([i for i, x in enumerate(m.sentences(l)) if x.startswith("A defect whose fix closes a security vulnerability")][0])
' "$CHK" "$REPO/Constitution.md" 2>/dev/null || echo 999)"

SUM_AFTER="$(cat "$REPO/Constitution.md" "$CHK" "$TAB" | sha256sum | cut -d' ' -f1)"
if [ "$SUM_BEFORE" = "$SUM_AFTER" ]; then echo "✅ UNTOUCHED: tracked inputs byte-identical"; pass=$((pass+1));
else echo "❌ UNTOUCHED: tracked inputs changed during the run"; fail=$((fail+1)); fi
echo "── upstream_fork_transitions_mutation_test: $pass passed, $fail failed, $skip skipped, $blind blind"
[ "$fail" -eq 0 ] || exit 1
[ "$blind" -eq 0 ] || exit 2
exit 0
