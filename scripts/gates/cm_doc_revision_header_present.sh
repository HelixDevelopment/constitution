#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_doc_revision_header_present.sh — CM-DOC-REVISION-HEADER-PRESENT gate (§11.4.44).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.44 mandates that every IN-scope tracked Markdown document carries a
# `**Revision:** N` and a `**Last modified:** YYYY-MM-DDTHH:MM:SSZ` line directly
# below its H1, and names THIS gate as the pre-build enforcement. Until now the gate
# was a NAME with no code: it sat in the §11.4.227 named-gate ledger as the registered
# deferral OWED-GATE-192 and in no executable seam. A name is not enforcement. MEASURED
# 2026-12-06 on this tree: `git config core.hooksPath` is empty, `.git/hooks` holds zero
# active hooks, there is no `.github/workflows` and no `.gitlab-ci.yml`, the §11.4.32
# sweep registry carried no row for this gate, and the ONLY seam that reached the engine
# was `config/full_suite_manifest.tsv:814` → `scripts/testing/tests/test_doc_header_scaffold.sh`,
# which exercises the TOOL against temporary fixtures (every one of its `--check` runs
# names a fixture `--root`, never this repository). So nothing asserted the §11.4.44
# verdict about the corpus itself. §11.4.205's test applies exactly: "if this were
# documented and nobody implemented the hook, would anything catch it?" — nothing did.
# This file is that hook.
#
# ── What this gate does NOT reimplement (§11.4.28(B) / §11.4.227) ────────────
# The header rules, the IN/OUT scope, the 40-line header window, the accepted
# timestamp shapes and the no-H1 exemption fence are ONE mechanism, already
# implemented and already tested: `scripts/testing/doc_header_scaffold.py`. This gate
# DELEGATES to it and never parses a header itself. A second parser would disagree
# with the first on some document, and neither would then be trustworthy. What this
# gate adds on top is the part a voluntary tool cannot supply: a verdict with a
# contract, a control needle, and the refusal to call an unmeasured tree clean.
#
# ── What it FAILs on (exit 1) ────────────────────────────────────────────────
# The engine's own debt, surfaced unchanged: a document with no complete
# Revision + Last-modified pair, an offset timestamp, a header-less document with no
# H1 to carry one and no exemption row, an unreadable document, and a STALE exemption
# row (a row whose justification no longer holds is owed work, not a pass). Every
# offending path is printed as a machine-readable `FAIL: <path> <reason>` line, because
# §11.4.32(3) requires a FAIL that names the rule AND the offending path.
#
# ── What it reports BLIND (exit 2) on, and why that is not a FAIL ────────────
# The defect class this gate must not reproduce is the FALSE-NULL (§11.4.201(6)): a
# broken instrument and a clean corpus returning the same green. MEASURED 2026-12-06:
# pointed at a tree with no `docs/` at all and an empty exemption list, the engine
# prints `SUMMARY total=0 …` and `VERDICT: PASS (every IN-scope document carries a
# canonical revision header)` and exits **0**. So every one of these is exit 2, never
# exit 0:
#
#   total == 0                an empty enumeration is not a clean corpus.
#   engine absent/unreadable  the gate's own instrument is missing; nothing was measured.
#   python3 absent            the instrument cannot run.
#   no SUMMARY line           the instrument produced no parsable evidence.
#   non-numeric field         the SUMMARY is not the contract it documents.
#   unexpected exit status    neither PASS (0) nor debt (1) nor config error (2).
#   exit/VERDICT disagreement the instrument contradicts itself (e.g. exit 0 while
#                             printing `VERDICT: FAIL`); an incoherent instrument is not
#                             evidence either way.
#   engine exit 2             a configuration error (a malformed exemption row, an
#                             unreadable list): the engine fails closed, and so does this.
#   control needle fails      the engine could NOT report a synthetic header-less
#                             document as debt, so its "no debt" on a real corpus is a
#                             blind instrument talking (§11.4.273 / §11.4.201(7)(b)).
#
# A caller that treats exit 2 as success has reintroduced the silent green this gate
# exists to remove.
#
# ── The control needle (§11.4.273, §11.4.201(6)-(7)) ────────────────────────
# Before a PASS is reported, the SAME engine is pointed at a throwaway fixture holding
# one document with an H1 and no header, and must (a) exit 1 and (b) name that document
# as MISSING. An engine that cannot see a planted missing header cannot be believed when
# it reports a real corpus clean, and a PASS that skipped this step would be exactly the
# forwarded-blind-green this gate exists to prevent. The needle runs only on the PASS
# path: on a FAIL the engine has already demonstrated it can see debt.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_doc_revision_header_present.sh
#   bash scripts/gates/cm_doc_revision_header_present.sh --root /path/to/project
#   bash scripts/gates/cm_doc_revision_header_present.sh --root . --exemptions docs/exemptions.tsv
#   bash scripts/gates/cm_doc_revision_header_present.sh --quiet
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR         the tree to MEASURE (default: the tree that owns this gate)
#   --exemptions FILE  the no-H1 exemption list for the MEASURED tree (default: the
#                      list beside the engine, i.e. this gate repo's own)
#   --quiet            suppress the counts breakdown line; the verdict and the
#                      `FAIL: <path>` lines are NEVER suppressed
#
#   --root NAMES THE TREE TO MEASURE. The INSTRUMENT is never taken from --root: it is
#   always resolved from beside this gate (../../scripts/testing/doc_header_scaffold.py),
#   i.e. from the repo that OWNS the gate. Resolving the instrument under --root was a
#   measured defect in the sibling reachability gate (2026-11-26): consumers ship no
#   `scripts/testing/`, so a consumer measurement either died or silently measured the
#   constitution instead. Both paths are refused here by construction.
#
#   --exemptions IS THE MEASURED TREE'S LIST. When it is not given, the engine falls
#   back to the list beside ITSELF — this repo's — which for a CONSUMER tree means rows
#   that cover no document there. MEASURED 2026-12-06: that produces `stale-exempt=32`,
#   i.e. FAIL. The wrong list therefore errs to REFUSAL, never to a false green; a
#   consumer that wants a clean verdict supplies its own list. An explicitly named list
#   that does not exist is a BLIND: letting it silently mean "zero exempted" would let a
#   caller believe exemptions applied when none did.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout: the measured tree and how it was chosen, the engine's counts, its `FAIL:`
#   lines (on FAIL), the control-needle result (on PASS), a human verdict line and a
#   machine verdict line beginning with `PASS` / `FAIL` / `BLIND` (what
#   scripts/verify-all-constitution-rules.sh reads for its detail column).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  PASS       every IN-scope document satisfies §11.4.44 and the needle proved the
#                 instrument can see a violation
#   1  FAIL       the measured tree carries §11.4.44 debt; each path is named
#   2  BLIND      NOT compliance and NOT a pass (§11.4.201(6)). The bracketed subclass
#                 says which: USAGE (bad argument, unmeasurable --root, missing
#                 engine/python3, absent --exemptions), UNVERIFIED (the engine produced
#                 no parsable/incoherent evidence, or exited 2), BLIND (zero documents
#                 enumerated, or the control needle failed).
#
#   These three are exactly what `--help` prints. No fourth code exists: a caller
#   handling only "0 vs non-zero" can never mistake an unmeasured tree for a clean one.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   READ-ONLY with respect to the measured tree. It runs the engine in `--check` mode,
#   which writes nothing, and it never repairs a document — repairing is an authoring act
#   (`doc_header_scaffold.py --apply`, or the sanctioned `doc_revision_bump.sh`); this
#   gate only refuses to call the debt done. The files it creates are one mktemp'd stderr
#   capture and one mktemp'd needle fixture, both removed on every exit path and both
#   rooted in a directory this run created (§11.4.287(C)(3)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3 (>= 3.11, stdlib only) and the engine shipped beside this gate:
#   <gate-repo>/scripts/testing/doc_header_scaffold.py, together with its exemption list
#   <gate-repo>/scripts/testing/doc_header_scaffold_exemptions.tsv. The measured tree
#   needs NO copy of either: the engine accepts --root and walks any project shape.
#
# ── Honest boundaries (§11.4.6) ──────────────────────────────────────────────
#   * PRESENCE, SHAPE AND EXEMPTION-HYGIENE ONLY. This gate proves a header EXISTS and
#     is well-formed; it does NOT prove the recorded revision and timestamp are TRUE.
#     A header whose `Last modified` predates the commit that last changed the file, and
#     a document carrying two contradictory revision blocks, are both invisible here —
#     they are a staleness/duplication concern, not this gate's mandate, and they need
#     their own detector rather than a wider claim on this one's name.
#   * §11.4.44's text describes the header as "within 15 lines below the H1 title"; the
#     engine's documented window is 40 lines (the same window `doc_revision_bump.sh`
#     uses). The gate inherits the engine's window deliberately — one mechanism beats two
#     disagreeing ones (§11.4.227) — and this difference is recorded rather than hidden.
#   * Markdown only (`.md` under `docs/`), the engine's scope. Rendered HTML/PDF twins and
#     the OUT-scope basenames (§11.4.44) are not measured here.
#   * Being wired into the §11.4.32 sweep makes this gate run on a constitution pull; it
#     is NOT a commit-seam `pre-commit` hook, so a header-less document can still be
#     committed before a sweep notices. Closing that seam is a separate work item.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.44 revision-header mandate (the anchor this gate enforces)
#   §11.4.201(6)-(7) false-null; a null needs a class-matched control needle
#   §11.4.273 measuring-instrument verification
#   §11.4.227(A) a named gate must be implemented or carry a registered deferral
#   §11.4.32 the post-constitution-pull sweep this gate is declared in
#   scripts/testing/doc_header_scaffold.py — the engine (delegated, never reimplemented)
#   docs/scripts/doc_header_scaffold.md  — that engine's companion guide
#   scripts/gates/cm_doc_revision_header_present_mutation_test.sh — the paired §1.1 mutation
#   config/constitution_rules_sweep.tsv — the sweep row that binds this gate to a seam
set -uo pipefail

GATE="CM-DOC-REVISION-HEADER-PRESENT"
ANCHOR="11.4.44"
ENGINE_REL="scripts/testing/doc_header_scaffold.py"

# ── the three verdict helpers: exactly one of them ends every run ────────────
# The second line of each is the machine line `scripts/verify-all-constitution-rules.sh`
# greps for its detail column; it is printed LAST so it wins the grep's `tail -1`.
blind() {  # blind <SUBCLASS> <message...>
    local sub="$1"; shift
    echo "⚠ $GATE: BLIND (exit 2, $sub) — $*"
    echo "BLIND $GATE $sub — $*"
    exit 2
}
failed() {  # failed <message...>
    echo "❌ $GATE: FAIL — $*"
    echo "FAIL $GATE — $*"
    exit 1
}
passed() {  # passed <message...>
    echo "✅ $GATE: PASS — $*"
    echo "PASS $GATE — $*"
    exit 0
}

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# `gate_repo` owns the INSTRUMENT. `root` is the tree to MEASURE. They are different
# things, and conflating them is the defect this file refuses by construction.
gate_repo="$(cd "$here/../.." && pwd)"
root="$gate_repo"
root_given=0
exemptions=""
exemptions_given=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)        root="${2:-}"; root_given=1; shift 2 ;;
        --exemptions)  exemptions="${2:-}"; exemptions_given=1; shift 2 ;;
        --quiet)       quiet=1; shift ;;
        -h|--help)
            # Print the WHOLE documentation block, never a fixed line range: a truncated
            # help is a lie about the exit codes.
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { if (seen) exit; next }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) echo "usage: $(basename "$0") [--root DIR] [--exemptions FILE] [--quiet]" >&2
           blind USAGE "unknown argument '$1'; nothing was measured." ;;
    esac
done

# ── the tree to measure must be a real, enterable directory ──────────────────
if [ -z "$root" ] || [ ! -d "$root" ]; then
    blind USAGE "the tree to measure '$root' is not a directory; nothing was measured."
fi
root="$(cd "$root" && pwd)" || blind USAGE "the tree to measure was given but cannot be entered; nothing was measured."

# ── the instrument comes from the repo that OWNS this gate ───────────────────
engine="$gate_repo/$ENGINE_REL"
if [ ! -f "$engine" ] || [ ! -r "$engine" ]; then
    blind USAGE "this gate's own engine is missing or unreadable: $engine (the gate consumes it by reference and does not re-implement header parsing). The measured tree was NOT examined."
fi
command -v python3 >/dev/null 2>&1 \
    || blind USAGE "python3 is required to run the engine; nothing was measured."

if [ "$exemptions_given" -eq 1 ]; then
    if [ -z "$exemptions" ] || [ ! -f "$exemptions" ] || [ ! -r "$exemptions" ]; then
        blind USAGE "the exemption list named by --exemptions ('$exemptions') is absent or unreadable. An absent list would silently mean 'zero exempted', so this gate refuses instead of letting the caller believe exemptions applied."
    fi
fi

# ── the anti-silent-substitution statement ───────────────────────────────────
# Say, unconditionally and before any verdict, WHICH tree is measured and how it was
# chosen. The normal consumer shape is this gate installed as a submodule of a parent
# project, where a bare run measures the CONSTITUTION — say that out loud rather than
# letting a green look like the consumer had passed.
if [ "$root_given" -eq 1 ]; then
    echo "$GATE: measuring root=$root (selected by --root)"
else
    echo "$GATE: measuring root=$root (default: the tree that owns this gate)"
    probe="$root"
    hops=0
    while [ "$hops" -lt 5 ]; do
        probe="$(cd "$probe/.." 2>/dev/null && pwd || true)"
        [ -n "$probe" ] || break
        if [ -e "$probe/.git" ]; then
            echo "⚠ $GATE: WARNING — this gate is installed inside the project at $probe, and the tree measured above is NOT that project."
            echo "   To measure $probe instead: bash $gate_repo/scripts/gates/$(basename "${BASH_SOURCE[0]}") --root $probe"
            break
        fi
        hops=$((hops + 1))
    done
fi
if [ "$exemptions_given" -eq 1 ]; then
    echo "$GATE: exemptions list=$exemptions (selected by --exemptions)"
else
    echo "$GATE: exemptions list=beside the engine (this gate repo's own); a consumer tree must pass --exemptions with ITS list — the inherited rows report STALE-EXEMPT, i.e. FAIL, never a false pass"
fi

# ── one mktemp'd stderr capture so the engine's OWN diagnosis reaches the caller ──
errlog="$(mktemp "${TMPDIR:-/tmp}/cmdrhp_err.XXXXXX")" \
    || blind USAGE "mktemp failed, so the engine's diagnosis cannot be captured; nothing was measured."
needle_dir=""
cleanup() {
    [ -n "${errlog:-}" ] && rm -f -- "$errlog"
    [ -n "${needle_dir:-}" ] && [ -d "$needle_dir" ] && rm -rf -- "${needle_dir:?}"
}
trap cleanup EXIT

# ── run the engine (the ONE header implementation) ──────────────────────────
if [ "$exemptions_given" -eq 1 ]; then
    engine_out="$(python3 "$engine" --check --root "$root" --exemptions "$exemptions" 2>"$errlog")"
else
    engine_out="$(python3 "$engine" --check --root "$root" 2>"$errlog")"
fi
engine_rc=$?

cause="$(tr '\n' ' ' < "$errlog" 2>/dev/null | sed 's/[[:space:]]\+/ /g; s/^ //; s/ $//' | cut -c1-500)"
if [ -z "$engine_out" ]; then
    echo "   engine said: ${cause:-<nothing>}"
    blind UNVERIFIED "the engine produced no output for root=$root (it exited $engine_rc); nothing was measured, so nothing is claimed about that tree."
fi

# ── field extraction through the engine's OWN summary, never a regex over prose ──
sum_line="$(printf '%s\n' "$engine_out" | grep -m1 '^SUMMARY ')"
if [ -z "$sum_line" ]; then
    blind UNVERIFIED "the engine's output for root=$root carries no SUMMARY line; that tree was not measured by a parsable instrument."
fi
field() { printf '%s\n' "$sum_line" | tr ' ' '\n' | sed -n "s/^$1=//p" | head -1; }
total="$(field total)"
compliant="$(field compliant)"
missing="$(field missing)"
offset_n="$(field offset)"
refused="$(field refused-noh1)"
exempted="$(field exempt-noh1)"
stale="$(field stale-exempt)"
unreadable="$(field unreadable)"
generated="$(field generated-exempt)"
for pair in "total:$total" "compliant:$compliant" "missing:$missing" "offset:$offset_n" \
            "refused-noh1:$refused" "exempt-noh1:$exempted" "stale-exempt:$stale" \
            "unreadable:$unreadable" "generated-exempt:$generated"; do
    case "${pair#*:}" in
        ''|*[!0-9]*) blind UNVERIFIED "the engine's SUMMARY carries a non-numeric '${pair%%:*}' field ('${pair#*:}'); its output is not the contract it documents, so no verdict is claimed." ;;
    esac
done

# ── THE FALSE-NULL GUARD: an empty enumeration is not a clean corpus ─────────
# Measured 2026-12-06: with zero documents the engine prints `VERDICT: PASS` and exits 0.
# A broken walk and a compliant corpus are indistinguishable there; only this guard
# separates them, and the paired mutation M4 deletes exactly this line to prove it.
if [ "$total" -eq 0 ]; then
    blind BLIND "root=$root enumerated ZERO documents under docs/ (a wrong --root, a missing docs/ and a fully-compliant corpus all produce 'no debt'), so nothing is claimed about that tree. An empty corpus and a clean corpus MUST NOT look identical (§11.4.201(6))."
fi

# ── the engine's exit status and its own VERDICT line must AGREE ────────────
# Two independent signals; trusting one while the other contradicts it would be adopting
# whichever answer is convenient. Disagreement is incoherent evidence, never a verdict.
verdict_line="$(printf '%s\n' "$engine_out" | grep -m1 '^VERDICT: ')"
case "$engine_rc" in
    0) expected="PASS" ;;
    1) expected="FAIL" ;;
    2) echo "   engine said: ${cause:-<nothing>}"
       blind UNVERIFIED "the engine refused the run as a CONFIGURATION error (exit 2) for root=$root — most often a malformed exemption row. It fails closed, and so does this gate: nothing is exempted and no verdict is claimed." ;;
    *) blind UNVERIFIED "the engine exited $engine_rc, which is neither PASS (0) nor debt (1) nor config error (2); root=$root was not measured by a recognised path." ;;
esac
case "$verdict_line" in
    "VERDICT: $expected"*) : ;;
    *) blind UNVERIFIED "the engine contradicts itself on root=$root: exit $engine_rc implies '$expected' but it printed '${verdict_line:-<no VERDICT line>}'. An incoherent instrument is not evidence either way." ;;
esac

# ── FAIL: name every offending path (§11.4.32(3)) ───────────────────────────
if [ "$engine_rc" -eq 1 ]; then
    echo "   engine counts: $sum_line"
    detail_lines="$(printf '%s\n' "$engine_out" | awk -F'\t' '
        $1=="MISSING"      { printf "FAIL: %s no complete **Revision:** + **Last modified:** pair under the H1 (§11.4.44)\n", $2; n++ }
        $1=="OFFSET"       { printf "FAIL: %s Last modified carries a numeric UTC offset (%s); normalise it to Z\n", $2, $3; n++ }
        $1=="REFUSE-noh1"  { printf "FAIL: %s no H1 to carry the header and no exemption row (§11.4.44)\n", $2; n++ }
        $1=="UNREADABLE"   { printf "FAIL: %s unreadable (%s), so its header is UNCONFIRMED\n", $2, $3; n++ }
        $1=="STALE-EXEMPT" { printf "FAIL: %s exemption row covers no refused document; remove or correct the row\n", $2; n++ }
    ')"
    if [ -n "$detail_lines" ]; then
        printf '%s\n' "$detail_lines" | head -20
        n_detail="$(printf '%s\n' "$detail_lines" | wc -l | tr -d ' ')"
        [ "$n_detail" -gt 20 ] && echo "   ... and $((n_detail - 20)) more (python3 $ENGINE_REL --check --root $root)"
    fi
    failed "§$ANCHOR debt remains in root=$root — $missing missing, $offset_n offset, $refused refused-no-H1, $stale stale-exempt, $unreadable unreadable (of $total in scope, $compliant compliant). Repair with the engine's --apply (or scripts/testing/doc_revision_bump.sh for a revision bump), then re-run this gate."
fi

# ── PASS: prove the instrument can SEE before believing its clean result ─────
# §11.4.273 / §11.4.201(7)(b): a null is not evidence until a control needle proves the
# instrument can report the condition being absent. The needle is a synthetic document
# with an H1 and no header, measured with an ABSENT exemption list (zero exemptions, the
# engine's documented default) so nothing can excuse it; the engine must exit 1 and name
# it MISSING. An always-PASS engine passes this tree only by failing the needle.
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cmdrhp_needle.XXXXXX")" \
    || blind USAGE "mktemp failed, so the control needle cannot be built; a PASS cannot be justified without it."
mkdir -p "$needle_dir/docs"
printf '# Control needle\n\nThis document deliberately carries no revision header.\n' \
    > "$needle_dir/docs/needle.md"
needle_out="$(python3 "$engine" --check --root "$needle_dir" \
              --exemptions "$needle_dir/no-such-exemptions.tsv" 2>>"$errlog")"
needle_rc=$?
needle_named="$(printf '%s\n' "$needle_out" | awk -F'\t' '$1=="MISSING" && $2=="docs/needle.md" {n++} END {print n+0}')"
if [ "$needle_rc" -ne 1 ] || [ "$needle_named" -eq 0 ]; then
    echo "   needle: planted a header-less document, engine exited $needle_rc and named it $needle_named time(s) as MISSING"
    blind BLIND "the control needle FAILED: this engine could not report a synthetic header-less document as debt (exit $needle_rc, named $needle_named time(s)), so its 'no debt' verdict on root=$root is a blind instrument talking, not a measurement (§11.4.273 / §11.4.201(6))."
fi

if [ "$quiet" -eq 0 ]; then
    echo "   engine counts: $sum_line"
fi
passed "§$ANCHOR is satisfied across root=$root — $compliant/$total compliant, $exempted exempt-no-H1, $generated generated-exempt; 0 missing, 0 offset, 0 refused-no-H1, 0 stale-exempt, 0 unreadable. Control needle: a planted header-less document was reported as debt (exit 1, named MISSING), so this clean result is a measurement and not a blind instrument."
