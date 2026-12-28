#!/usr/bin/env bash
# cm_pr_delivery_anchor_wired_mutation_test.sh — paired §1.1 mutation test for CM-PR-DELIVERY-ANCHOR-WIRED
#
# Purpose
#   Proves cm_pr_delivery_anchor_wired.sh genuinely discriminates, instead of passing whatever it
#   is shown. It copies the files the gate reads into a scratch tree and runs the gate:
#     * GREEN control    the unmodified copy MUST pass (exit 0);
#     * golden-FALSE     changes that must NOT trip the gate (a mid-body citation of §11.4.297
#                        elsewhere, an unrelated project section after a mirror block, a
#                        prefix-colliding decoy heading §11.4.2970, a whitespace-only edit inside
#                        the block, inside a pinned mirror block and inside a pinned refinement note, a
#                        refinement note re-wrapped across two lines)
#                        MUST still pass (§11.4.201(1)); --print-digests on the genuine tree MUST print
#                        exactly the pinned values, and a gate copy re-pinned from it after a text change
#                        MUST pass that change;
#     * RED mutations    every required marker phrase, every clause heading (A)..(I) and amendment
#                        point (A.1)..(A.3), every escape-hatch flag, every cross-reference, every
#                        back-pointer in the three composed anchors, every mirror and its phrases,
#                        the index entry, the group file, the progressive rule file and catalog,
#                        the data-pack row, the generated wrappers, the seam binding, the three
#                        deferral rows, the account-name gate and its test, the hook bindings, a
#                        duplicated canon block, a stray second block-start form and a demoted
#                        heading are removed or broken ONE AT A TIME, and the gate MUST exit 1 and
#                        name that exact failed check; each of the 20 marker-preserving weakenings of
#                        audit 2 (P1..P20: canon, §11.4.288 and §11.4.293 notes, each mirror) MUST exit 1
#                        and name the pin of the text it edits, and with the pin check disabled in a gate
#                        copy the first of them MUST pass (the pin is what names it); a sentence added on
#                        the line after each of the three refinement notes, and on the line before the
#                        §11.4.288 note, with no blank line between (audit 3, B1), also one that starts
#                        with '#' but is no heading (its re-audit, R1), MUST exit 1 and name the pin of
#                        that note;
#     * BLIND            a broken block extractor, a missing Constitution.md, a lost real-file
#                        control needle, a pin digest that keeps whitespace, a note extractor that reads
#                        only the marker line and one that ends a note at any line starting with '#' MUST
#                        exit 2 (never a silent PASS).
#   Each mutation operator asserts it really changed the file; a no-op mutation is a test bug
#   (exit 2), never a green. No account name is stored in this file.
#
# Usage
#   cm_pr_delivery_anchor_wired_mutation_test.sh [--quiet]
#   Reads the real files from the constitution directory that holds this script;
#   writes only inside a trap-cleaned temp dir.
#
# Exit codes
#   0  every control and every mutation behaved as required
#   1  at least one mutation survived, or a golden-FALSE case tripped the gate
#   2  setup failure (gate not GREEN on the genuine tree, missing input, no-op mutation)
#
# Dependencies: bash, python3, awk, grep, cp, mktemp. Classification: universal (§11.4.17).
set -u -o pipefail
export LC_ALL=C

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GATE="$HERE/cm_pr_delivery_anchor_wired.sh"
N=297
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
for _t in python3 awk grep cp mktemp; do
    command -v "$_t" >/dev/null 2>&1 || { echo "[mutation:pr-delivery] cannot determine: required tool '$_t' missing" >&2; exit 2; }
done
[ -f "$GATE" ] || { echo "[mutation:pr-delivery] SETUP FAILURE: gate missing: $GATE" >&2; exit 2; }

TMPD="$(mktemp -d)" || exit 2
trap 'rm -rf "${TMPD:?}"' EXIT
BASE="$TMPD/base"; W="$TMPD/work"; PY="$TMPD/mut.py"
RESULT=0; NRED=0; NGF=0
say() { printf '[mutation:pr-delivery] %s\n' "$*"; }
quiet_say() { [ "$QUIET" = 1 ] || say "$@"; }

FILES=(
    Constitution.md CLAUDE.md AGENTS.md QWEN.md GEMINI.md
    constitution_index.yaml
    groups/git-and-data-safety.md
    "progressive/rules/11.4.$N.md" progressive/catalog.json
    scripts/gates/covenant_propagation_anchors.tsv
    "scripts/gates/cm_covenant_114_${N}_propagation.sh"
    "scripts/gates/cm_covenant_114_${N}_propagation_mutation_test.sh"
    scripts/gates/rule_seam_bindings.tsv
    scripts/gates/gate_ledger_deferrals.tsv
    scripts/lib/owed_accounted.sh
    scripts/gates/cm_pr_delivery_anchor_wired.sh
    scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh
    scripts/gates/cm_pr_delivery_account_name_free.sh
    scripts/gates/cm_pr_delivery_account_name_free_mutation_test.sh
    scripts/post_update_hook.sh
)
# carriers: the sandbox gets the FULL text even when the root files are thin (context-efficiency WP5b)
. "$ROOT/scripts/gates/lib/carrier_body.sh"
copy_in() { case "$1" in CLAUDE.md|AGENTS.md|QWEN.md|GEMINI.md) cp -L "$(carrier_body "$ROOT" "$1")" "$BASE/$1" ;; *) (cd "$ROOT" && cp --parents "$1" "$BASE/") ;; esac; }
mkdir -p "$BASE"
for f in "${FILES[@]}"; do
    [ -f "$ROOT/$f" ] || { say "SETUP FAILURE: input missing: $f"; exit 2; }
    copy_in "$f" || { say "SETUP FAILURE: copy failed: $f"; exit 2; }
done

# ── mutation operators (python; every operator fails loudly on a no-op) ──────
cat >"$PY" <<'PYEOF'
import re, sys
cmd, path = sys.argv[1], sys.argv[2]
args = sys.argv[3:]
raw = open(path, encoding='utf-8').read()
lines = raw.split('\n')

def canon_range(n):
    pat = re.compile(r'^### §11\.4\.%s( |$)' % re.escape(str(n)))
    start = None
    for i, l in enumerate(lines):
        if start is None:
            if pat.match(l):
                start = i
        elif l.startswith('### §') or l.startswith('## '):
            return start, i
    return (start, len(lines)) if start is not None else None

def carrier_range(n):
    st = re.compile(r'^(\*\*|### |- )§11\.4\.%s([^0-9]|$)' % re.escape(str(n)))
    gen = re.compile(r'^(\*\*|### |- )§11\.4\.[0-9]|^## ')
    start = None
    for i, l in enumerate(lines):
        if start is None:
            if st.match(l):
                start = i
        elif gen.match(l):
            return start, i
    return (start, len(lines)) if start is not None else None

def need(rng, what):
    if rng is None:
        sys.stderr.write('NOOP: range not found: %s\n' % what); sys.exit(3)
    return rng

def finish(new):
    if new == raw:
        sys.stderr.write('NOOP: mutation did not change the file\n'); sys.exit(3)
    open(path, 'w', encoding='utf-8').write(new)

if cmd == 'block-sub':
    n, old, new = args
    a, b = need(canon_range(n), 'canon ' + n)
    text = '\n'.join(lines[a:b])
    if old not in text:
        sys.stderr.write('NOOP: %r not in block %s\n' % (old, n)); sys.exit(3)
    lines[a:b] = text.replace(old, new).split('\n')
    finish('\n'.join(lines))
elif cmd == 'block-resub':
    n, rx, new = args
    a, b = need(canon_range(n), 'canon ' + n)
    text = '\n'.join(lines[a:b])
    out, k = re.subn(rx, new, text, flags=re.M)
    if k == 0:
        sys.stderr.write('NOOP: /%s/ not in block %s\n' % (rx, n)); sys.exit(3)
    lines[a:b] = out.split('\n')
    finish('\n'.join(lines))
elif cmd == 'block-append':
    n, text = args
    a, b = need(canon_range(n), 'canon ' + n)
    lines[b:b] = ['', text]
    finish('\n'.join(lines))
elif cmd == 'carrier-sub':
    n, old, new = args
    a, b = need(carrier_range(n), 'carrier ' + n)
    text = '\n'.join(lines[a:b])
    if old not in text:
        sys.stderr.write('NOOP: %r not in carrier block %s\n' % (old, n)); sys.exit(3)
    lines[a:b] = text.replace(old, new).split('\n')
    finish('\n'.join(lines))
elif cmd == 'del-carrier':
    a, b = need(carrier_range(args[0]), 'carrier ' + args[0])
    del lines[a:b]
    finish('\n'.join(lines))
elif cmd == 'dup-carrier':
    a, b = need(carrier_range(args[0]), 'carrier ' + args[0])
    blk = lines[a:b]
    while blk and blk[-1] == '':
        blk.pop()
    base = raw.rstrip('\n')
    finish(base + '\n\n' + '\n'.join(blk) + '\n')
elif cmd == 'file-sub':
    old, new = args
    if old not in raw:
        sys.stderr.write('NOOP: %r not in file\n' % old); sys.exit(3)
    finish(raw.replace(old, new))
elif cmd == 'file-resub':
    rx, new = args
    out, k = re.subn(rx, new, raw, flags=re.M)
    if k == 0:
        sys.stderr.write('NOOP: /%s/ not in file\n' % rx); sys.exit(3)
    finish(out)
elif cmd == 'del-lines':
    rx = re.compile(args[0])
    kept = [l for l in lines if not rx.search(l)]
    if len(kept) == len(lines):
        sys.stderr.write('NOOP: no line matched /%s/\n' % args[0]); sys.exit(3)
    finish('\n'.join(kept))
elif cmd == 'append':
    finish(raw.rstrip('\n') + '\n' + args[0] + '\n')
else:
    sys.stderr.write('unknown operator %s\n' % cmd); sys.exit(2)
PYEOF

mut() { # mut <operator> <relative file> <args...>  (operates on the scratch tree)
    local op="$1" rel="$2"; shift 2
    python3 "$PY" "$op" "$W/$rel" "$@" || { say "SETUP FAILURE: operator '$op $rel' failed (a no-op mutation is a test bug)"; exit 2; }
}
fresh() { rm -rf "${W:?}"; cp -a "$BASE" "$W" || { say "SETUP FAILURE: scratch copy failed"; exit 2; }; }
run_gate() { bash "${GATE_RUN:-$GATE}" --root "$W" 2>&1; }
# The gate reads its name-matching library from ITS OWN directory (../lib, next to the gate), never from the judged
# root: a library-missing case therefore runs a copy of the gate that has no lib next to it (LIBLESS), and the same
# copy with the lib beside it (LIBFUL) is the control that the copy itself is sound (review r4 of vehicle/gates-main).
GATE_RUN=""
LIBLESS="$TMPD/libless/scripts/gates/$(basename "$GATE")"; LIBFUL="$TMPD/libful/scripts/gates/$(basename "$GATE")"
mkdir -p "$TMPD/libless/scripts/gates" "$TMPD/libful/scripts/gates" "$TMPD/libful/scripts/lib" \
    && cp "$GATE" "$LIBLESS" && cp "$GATE" "$LIBFUL" && cp "$HERE/../lib/owed_accounted.sh" "$TMPD/libful/scripts/lib/" \
    || { echo "SETUP FAILURE: library-placement copies failed" >&2; exit 2; }

# expect_red <label> <exact failing line>
expect_red() {
    local label="$1" line="$2" out rc
    out="$(run_gate)"; rc=$?
    if [ "$rc" -ne 1 ]; then say "MUTATION SURVIVED [$label]: gate exit $rc, expected 1"; RESULT=1; return; fi
    if ! grep -F -x -q -- "$line" <<<"$out"; then
        say "[$label]: gate failed (exit 1) but did NOT name the check: $line"; RESULT=1; return
    fi
    NRED=$((NRED + 1)); quiet_say "RED flip: $label"
}
# expect_green <label>   (golden-FALSE / control: must still PASS)
expect_green() {
    local label="$1" out rc
    out="$(run_gate)"; rc=$?
    if [ "$rc" -ne 0 ]; then say "GOLDEN-FALSE TRIPPED [$label]: gate exit $rc on a change that must not matter"; printf '%s\n' "$out" | tail -n 8; RESULT=1; return; fi
    NGF=$((NGF + 1)); quiet_say "GREEN kept: $label"
}
# expect_blind <label> [gate-path]
expect_blind() {
    local label="$1" g="${2:-$GATE}" out rc
    out="$(bash "$g" --root "$W" 2>&1)"; rc=$?
    if [ "$rc" -ne 2 ]; then say "BLIND CASE SURVIVED [$label]: exit $rc, expected 2"; RESULT=1; return; fi
    if ! grep -F -q -- "BLIND" <<<"$out"; then say "[$label]: exit 2 but no BLIND message"; RESULT=1; return; fi
    NRED=$((NRED + 1)); quiet_say "BLIND asserted: $label"
}

# ── lists kept in lock-step with the gate source ─────────────────────────────
XREFS="6 17 35 66 92 113 142 181 188 202 209 227 233 235 240 273 288 289 290 292 293 296"
REFINED="288 292 293"
FLAGS=(--squash-merge-OK --rebase-merge-OK --merge-without-GO --merge-on-stale-base --merge-without-self-review --self-review-is-the-GO --agent-merges-under-human-gate --merge-moved-head --multi-task-branch --annotated-roadmap-item --skip-push-readback --skip-reviewer-readback --drop-refused-reviewer --reviewer-names-in-constitution --evidence-outside-repo-OK --delete-branch-before-parity --pin-before-submodule-merge --claim-mirror-parity-without-readback --claim-server-side-protection)
grep -F -q -- "for n in $XREFS; do" "$GATE" || { say "SETUP FAILURE: gate cross-reference list differs from this test's list"; exit 2; }
grep -F -q -- "for n in $REFINED; do" "$GATE" || { say "SETUP FAILURE: gate refined-anchor list differs from this test's list"; exit 2; }
for fl in "${FLAGS[@]}"; do
    grep -F -q -- "$fl" "$GATE" || { say "SETUP FAILURE: gate does not list escape-hatch flag $fl"; exit 2; }
done
mapfile -t MARKERS < <(python3 - "$GATE" <<'PYEOF'
import re, shlex, sys
src = open(sys.argv[1], encoding='utf-8').read()
m = re.search(r'^MARKERS=\(\n(.*?)^\)', src, re.S | re.M)
for tok in shlex.split(m.group(1)):
    print(tok)
PYEOF
)
[ "${#MARKERS[@]}" -ge 70 ] || { say "SETUP FAILURE: could not parse MARKERS from the gate (${#MARKERS[@]})"; exit 2; }
mapfile -t CLAUSES < <(python3 - "$GATE" <<'PYEOF'
import re, shlex, sys
src = open(sys.argv[1], encoding='utf-8').read()
m = re.search(r'^CLAUSES=\(\n(.*?)^\)', src, re.S | re.M)
for tok in shlex.split(m.group(1)):
    print(tok)
PYEOF
)
[ "${#CLAUSES[@]}" -eq 12 ] || { say "SETUP FAILURE: could not parse CLAUSES from the gate (${#CLAUSES[@]})"; exit 2; }

# mk PREFIX -> the full gate marker that starts with PREFIX (the long load-bearing spans are not repeated here)
mk() { local m; for m in "${MARKERS[@]}"; do case "$m" in "$1"*) printf '%s' "$m"; return 0 ;; esac; done; printf 'NO-MARKER-STARTS-WITH:%s' "$1"; }

# ── GREEN control ────────────────────────────────────────────────────────────
fresh
expect_green "GREEN control: genuine tree"

# ── golden-FALSE: changes that must not trip the gate (§11.4.201(1)) ─────────
fresh; mut block-append Constitution.md 286 'See §11.4.297(C) for the landing read-back; this mid-body citation is not a block.'
expect_green "mid-body citation of §11.4.297 inside another anchor's block is not a second block"
fresh; mut append CLAUDE.md '## Project-specific section'; mut append CLAUDE.md 'Project text after the mirror block.'
expect_green "an unrelated project H2 section after the CLAUDE.md block does not break the mirror check"
fresh; mut append Constitution.md '### §11.4.2970 — prefix-collision decoy heading'
expect_green "prefix-colliding heading §11.4.2970 is not counted as §11.4.297"
fresh; mut block-sub Constitution.md "$N" 'Honest boundary (§11.4.6).' 'Honest boundary (§11.4.6).  '
expect_green "whitespace-only change inside the block keeps the gate green"

# ── RED: canon block markers, clause headings, flags, cross-references ───────
for m in "${MARKERS[@]}"; do
    fresh; mut block-sub Constitution.md "$N" "$m" '@@'
    expect_red "marker removed: $m" "FAIL  canon: block carries marker '$m'"
done
for c in "${CLAUSES[@]}"; do
    fresh; mut block-sub Constitution.md "$N" "$c" '(clause heading removed)'
    expect_red "clause heading removed: $c" "FAIL  canon: block carries clause heading $c"
done
for fl in "${FLAGS[@]}"; do
    fresh; mut block-sub Constitution.md "$N" "$fl" '--removed-flag'
    expect_red "escape-hatch flag removed: $fl" "FAIL  canon: block names escape-hatch flag $fl as forbidden"
done
for n in $XREFS; do
    fresh; mut block-resub Constitution.md "$N" "§11\\.4\\.$n(?![0-9])" '§11.4.X'
    expect_red "cross-reference removed: §11.4.$n" "FAIL  canon: block cites §11.4.$n"
done
for s in 1.1 2.1 9.2; do
    fresh; mut block-resub Constitution.md "$N" "§${s/./\\.}(?![0-9])" "§X$s"
    expect_red "cross-reference removed: §$s" "FAIL  canon: block cites §$s"
done
fresh; mut block-sub Constitution.md "$N" 'CM-PR-DELIVERY-ACCOUNT-NAME-FREE' 'CM-REMOVED-NAME-GATE'
expect_red "canon block no longer names the account-name gate" "FAIL  canon: block names gate CM-PR-DELIVERY-ACCOUNT-NAME-FREE"
fresh; mut file-sub scripts/gates/cm_pr_delivery_account_name_free.sh 'GATE="CM-PR-DELIVERY-ACCOUNT-NAME-FREE"' 'GATE="x"'
expect_red "the account-name gate no longer declares its token" "FAIL  seam: the account-name gate declares its token on a GATE= line"
fresh; mut block-resub Constitution.md "$N" '^Classification: universal' 'Classification (universal)'
expect_red "line-start Classification line removed" "FAIL  canon: block carries a line-start 'Classification: universal'"
fresh; mut block-sub Constitution.md "$N" '**Canonical authority:**' 'Canonical authority:'
expect_red "Canonical authority line removed" "FAIL  canon: block carries a Canonical authority line"
fresh; mut block-sub Constitution.md "$N" 'Non-compliance is a release blocker' 'Non-compliance is tolerated'
expect_red "non-compliance line weakened" "FAIL  canon: block carries the non-compliance release-blocker line"

# ── RED: semantic weakenings found by the independent audit of 2026-11-07 (insertions inside a rule) ─
fresh; mut block-sub Constitution.md "$N" 'It merges only when all of these are read back:' 'It merges when any of these is read back:'
expect_red "W1 any condition suffices" "FAIL  canon: block carries marker '$(mk 'It merges only when all of these are read back:')'"
fresh; mut block-resub Constitution.md "$N" '\(b\) its self-review of that head.*?\(f\) every approval the project configures as required is present;' '(b) the merge call pins the reviewed head where the platform offers it;'
expect_red "W2 conditions (b) to (f) dropped" "FAIL  canon: block carries marker '$(mk 'It merges only when all of these are read back:')'"
fresh; mut block-sub Constitution.md "$N" 'or no GO refuses the merge);' 'or no GO refuses the merge, except that where no independent reviewer is available within the merge window the self-review stands in for it);'
expect_red "W3 the self-review may stand in for the GO" "FAIL  canon: block carries marker '$(mk 'It merges only when all of these are read back:')'"
fresh; mut block-sub Constitution.md "$N" 'then no agent presses a merge button or calls a merge interface of the hosting platform:' 'then no agent presses a merge button or calls a merge interface of the hosting platform, except the author agent when the human merger has not answered within the merge window:'
expect_red "W4 an agent may merge under a human merge gate" "FAIL  canon: block carries marker '$(mk 'then no agent presses a merge button')'"
fresh; mut block-sub Constitution.md "$N" '(A.3) THE LANDING FORM. The landing is a fast-forward' '(A.3) THE LANDING FORM. The landing is a squash merge, a fast-forward'
expect_red "W5 squash allowed in (A.3)" "FAIL  canon: block carries marker '$(mk '(A.3) THE LANDING FORM.')'"
fresh; mut block-sub Constitution.md "$N" '(the §11.4.288(B)(4) count is zero).' '(the §11.4.288(B)(4) count is zero). The author agent may also delete it on every upstream right after the merge.'
expect_red "W9 retirement before parity" "FAIL  canon: block carries marker '$(mk 'the task branch is deleted locally')'"
fresh; mut block-sub Constitution.md "$N" '(g) the remote base tip, fetched right before the merge, is an ancestor of the reviewed head' '(g) the remote base tip was an ancestor of the reviewed head when it was pushed'
expect_red "H2 base ancestry read only at push time" "FAIL  canon: block carries marker '$(mk 'It merges only when all of these are read back:')'"
fresh; mut block-sub Constitution.md 288 'and the reviewed head contains the base tip as (B)(3) requires' '@@'
expect_red "the §11.4.288 note loses the base-tip condition" "FAIL  refined §11.4.288: the note requires the reviewed head to contain the base tip"
fresh; mut block-sub Constitution.md 288 'that step admits exactly two waits' 'that step admits waits'
expect_red "the §11.4.288 note no longer bounds the admitted waits to two" "FAIL  refined §11.4.288: the note names the two waits (B)(1) otherwise forbids"
for f in CLAUDE.md AGENTS.md QWEN.md GEMINI.md; do
    fresh; mut carrier-sub "$f" "$N" 'once the GO for that exact head, the self-review, the reviewer read-back, an unmoved head that contains the base tip' '@@'
    expect_red "mirror loses the GO and base-tip conditions: $f" "FAIL  mirror $f: block names the GO and base-tip merge conditions"
    fresh; mut carrier-sub "$f" "$N" ' and every approval the project configures as required are read back' ' are read back'
    expect_red "mirror drops the configured approvals: $f" "FAIL  mirror $f: block names the configured approvals among the merge conditions"
    fresh; mut carrier-sub "$f" "$N" 'only after its source-correctness GO and only in a form' 'only in a form'
    expect_red "mirror headline drops the GO condition: $f" "FAIL  mirror $f: headline merges only after the source-correctness GO"
    fresh; mut carrier-sub "$f" "$N" '= one open pull request at a time;' '= one pull request;'
    expect_red "mirror drops 'at a time': $f" "FAIL  mirror $f: block says one open pull request per task id at a time"
    fresh; mut carrier-sub "$f" "$N" 'landed first, its branch kept until the parent lands;' 'landed first;'
    expect_red "mirror drops the kept submodule branch: $f" "FAIL  mirror $f: block keeps the submodule branch until the parent lands"
done

# ── RED: heading integrity, decoys and duplicates ────────────────────────────
fresh; mut file-sub Constitution.md "### §11.4.$N — Pull-request delivery" "#### §11.4.$N — Pull-request delivery"
expect_red "decoy: heading demoted, mid-body citations remain" "FAIL  canon: exactly one '### §11.4.$N' heading in Constitution.md"
fresh; mut append Constitution.md "### §11.4.$N — duplicate block"
expect_red "duplicate canon heading" "FAIL  canon: exactly one '### §11.4.$N' heading in Constitution.md"
fresh; mut append Constitution.md "**§11.4.$N — stray second block-start form.** text"
expect_red "second block-start form in canon" "FAIL  canon: exactly one §11.4.$N block-start of any form in Constitution.md (no duplicate form)"
fresh; mut file-sub Constitution.md "### §11.4.$N — Pull-request delivery:" "### §11.4.$N — Review rules:"
expect_red "heading no longer names 'Pull-request delivery'" "FAIL  canon: heading names 'Pull-request delivery'"
fresh; mut file-resub Constitution.md "^(### §11\\.4\\.$N .*?)one pull request per task id at a time" '\1one review per change'
expect_red "heading no longer names 'one pull request per task id at a time'" "FAIL  canon: heading names 'one pull request per task id at a time'"
fresh; mut file-resub Constitution.md "^(### §11\\.4\\.$N .*?one pull request per task id) at a time" '\1'
expect_red "heading drops 'at a time'" "FAIL  canon: heading names 'one pull request per task id at a time'"
fresh; mut file-resub Constitution.md "^(### §11\\.4\\.$N .*?)no account is named in this constitution" '\1accounts are listed here'
expect_red "heading no longer names 'no account is named in this constitution'" "FAIL  canon: heading names 'no account is named in this constitution'"
fresh; mut file-resub Constitution.md "^(### §11\\.4\\.$N .*?)self-reviewed on the platform by its author agent" '\1merged by a person'
expect_red "heading no longer names the author agent's self-review" "FAIL  canon: heading names 'self-reviewed on the platform by its author agent'"
fresh; mut file-resub Constitution.md "^(### §11\\.4\\.$N .*?)where the project configures a human merge gate" '\1always'
expect_red "heading no longer names the human merge gate" "FAIL  canon: heading names 'where the project configures a human merge gate'"
fresh; mut block-sub Constitution.md "$N" '(User mandate, 2026-11-07)' '(User mandate)'
expect_red "heading loses the mandate date" "FAIL  canon: heading carries the mandate date 2026-11-07"

# ── RED: back-pointers in the three composed anchors ─────────────────────────
for n in $REFINED; do
    fresh; mut block-sub Constitution.md "$n" 'Refinement note (2026-11-07)' 'Note'
    expect_red "refinement note removed from §11.4.$n" "FAIL  refined §11.4.$n: carries 'Refinement note (2026-11-07)'"
    fresh; mut block-resub Constitution.md "$n" '§11\.4\.297(?![0-9])' '§11.4.X97'
    expect_red "refinement note in §11.4.$n no longer cites §11.4.297" "FAIL  refined §11.4.$n: refinement note cites §11.4.297"
done
fresh; mut block-sub Constitution.md 288 'it amends this anchor at exactly three points' 'it amends this anchor'
expect_red "the §11.4.288 note no longer bounds the amendment to three points" "FAIL  refined §11.4.288: the note states 'it amends this anchor at exactly three points'"
fresh; mut block-sub Constitution.md 288 'never a squash or rebase merge' 'any merge form'
expect_red "the §11.4.288 note no longer forbids squash and rebase" "FAIL  refined §11.4.288: the note forbids squash and rebase landings"
fresh; mut block-sub Constitution.md 288 'binds such a project unchanged' 'may bind such a project'
expect_red "the §11.4.288 note no longer keeps the rest binding" "FAIL  refined §11.4.288: the note keeps every other sentence binding"
fresh; mut block-sub Constitution.md 288 'by its author agent after a read-back self-review' 'by a merger'
expect_red "the §11.4.288 note no longer names the read-back self-review" "FAIL  refined §11.4.288: the note names the author agent's read-back self-review"
fresh; mut block-sub Constitution.md 288 'where the project configures a human merge gate' 'where it likes'
expect_red "the §11.4.288 note no longer names the human merge gate" "FAIL  refined §11.4.288: the note names the human merge gate"
fresh; mut block-sub Constitution.md 293 'gains no fifth' 'gains a fifth'
expect_red "the §11.4.293 note adds a fifth reason" "FAIL  refined §11.4.293: the note adds no fifth reason"
fresh; mut block-sub Constitution.md 293 'is an interpretation of (A)(4), stated as one in §11.4.297(E)(3), not an amendment' 'is a fifth reason'
expect_red "the §11.4.293 note no longer calls the reading an interpretation" "FAIL  refined §11.4.293: the note states the generated-regeneration reading as an interpretation"

# ── RED: the four mirrors ────────────────────────────────────────────────────
for f in CLAUDE.md AGENTS.md QWEN.md GEMINI.md; do
    fresh; mut del-carrier "$f" "$N"
    expect_red "mirror block deleted: $f" "FAIL  mirror $f: exactly one §11.4.$N block-start"
    fresh; mut dup-carrier "$f" "$N"
    expect_red "mirror block duplicated: $f" "FAIL  mirror $f: exactly one §11.4.$N block-start"
    fresh; mut carrier-sub "$f" "$N" 'landing form (`ff-only` or `merge-commit`)' '@@'
    expect_red "mirror loses the landing forms: $f" "FAIL  mirror $f: block names the two landing forms"
    fresh; mut carrier-sub "$f" "$N" 'never a squash or rebase merge' '@@'
    expect_red "mirror loses the squash/rebase ban: $f" "FAIL  mirror $f: block forbids squash and rebase landings"
    fresh; mut carrier-sub "$f" "$N" 'The author agent self-reviews the pull request on the platform' '@@'
    expect_red "mirror loses the author agent's self-review: $f" "FAIL  mirror $f: block names the author agent's self-review and merge"
    fresh; mut carrier-sub "$f" "$N" 'under a human merge gate only the human merger merges' '@@'
    expect_red "mirror loses the human merge gate: $f" "FAIL  mirror $f: block names the human merge gate"
    fresh; mut carrier-sub "$f" "$N" 'default key `pr_reviewers`' '@@'
    expect_red "mirror loses the reviewer key: $f" "FAIL  mirror $f: block names the default reviewer key"
    fresh; mut carrier-sub "$f" "$N" 'never named here' '@@'
    expect_red "mirror loses 'never named here': $f" "FAIL  mirror $f: block says the reviewers are never named here"
    fresh; mut carrier-sub "$f" "$N" '(`PRESENT`, `MIRROR-LAG <tip>`, `UNREACHABLE`)' '@@'
    expect_red "mirror loses the parity words: $f" "FAIL  mirror $f: block names the parity words"
    fresh; mut carrier-sub "$f" "$N" '`ENFORCED`, `PROVISIONAL` or `UNCONFIRMED`' '@@'
    expect_red "mirror loses the enforcement words: $f" "FAIL  mirror $f: block names the enforcement words"
    fresh; mut carrier-sub "$f" "$N" 'CM-PR-DELIVERY-ANCHOR-WIRED' '@@'
    expect_red "mirror loses the gate token: $f" "FAIL  mirror $f: block names gate CM-PR-DELIVERY-ANCHOR-WIRED"
    fresh; mut carrier-sub "$f" "$N" 'CM-PR-DELIVERY-ACCOUNT-NAME-FREE' '@@'
    expect_red "mirror loses the account-name gate token: $f" "FAIL  mirror $f: block names gate CM-PR-DELIVERY-ACCOUNT-NAME-FREE"
    fresh; mut carrier-sub "$f" "$N" "[\`Constitution.md\`](Constitution.md) §11.4.$N" '@@'
    expect_red "mirror loses the canonical pointer: $f" "FAIL  mirror $f: block points at Constitution.md §11.4.$N"
    fresh; rm -f "${W:?}/${f:?}"
    expect_red "mirror file missing: $f" "FAIL  mirror $f: file missing"
done

# ── RED: generated artefacts ─────────────────────────────────────────────────
fresh; mut file-resub constitution_index.yaml "^- id: 11\\.4\\.$N\$" "- id: 11.4.$N-removed"
expect_red "index entry for 11.4.$N gone" "FAIL  index: constitution_index.yaml has an entry for 11.4.$N"
fresh; mut file-resub constitution_index.yaml "(- id: 11\\.4\\.$N\\n(?:.*\\n)*?  propagation_gate: )CM-COVENANT-114-$N-PROPAGATION" '\1none'
expect_red "index propagation_gate wrong" "FAIL  index: 11.4.$N propagation_gate is CM-COVENANT-114-$N-PROPAGATION"
fresh; mut file-resub constitution_index.yaml "(- id: 11\\.4\\.$N\\n(?:.*\\n)*?  group: )git-and-data-safety" '\1testing-and-tdd'
expect_red "index group wrong" "FAIL  index: 11.4.$N group is git-and-data-safety"
fresh; mut file-resub constitution_index.yaml "(- id: 11\\.4\\.$N\\n(?:.*\\n)*?  classification: )universal" '\1project'
expect_red "index classification wrong" "FAIL  index: 11.4.$N classification is universal"
fresh; mut file-sub groups/git-and-data-safety.md "### §11.4.$N " "#### §11.4.$N "
expect_red "group file loses the block" "FAIL  group: git-and-data-safety.md carries exactly one §11.4.$N block"
fresh; rm -f "${W:?}/groups/git-and-data-safety.md"
expect_red "group file missing" "FAIL  group: groups/git-and-data-safety.md missing"
fresh; rm -f "${W:?}/progressive/rules/11.4.$N.md"
expect_red "progressive rule file missing" "FAIL  progressive: rules/11.4.$N.md exists"
fresh; mut del-lines progressive/catalog.json "\"id\":\"§11\\.4\\.$N\""
expect_red "catalog entry gone" "FAIL  progressive: catalog.json lists §11.4.$N"
fresh; mut file-sub progressive/catalog.json "\"file\":\"progressive/rules/11.4.$N.md\"" '"file":"progressive/rules/missing.md"'
expect_red "catalog file pointer wrong" "FAIL  progressive: catalog.json points at rules/11.4.$N.md"

# ── RED: seams ───────────────────────────────────────────────────────────────
fresh; mut del-lines scripts/gates/covenant_propagation_anchors.tsv "^CM-COVENANT-114-$N-PROPAGATION"
expect_red "data-pack row removed" "FAIL  seam: propagation data pack has the CM-COVENANT-114-$N-PROPAGATION<TAB>11.4.$N row"
fresh; mut file-sub scripts/gates/covenant_propagation_anchors.tsv $'CM-COVENANT-114-297-PROPAGATION\t11.4.297' $'CM-COVENANT-114-297-PROPAGATION\t11.4.288'
expect_red "data-pack row points at the wrong anchor" "FAIL  seam: propagation data pack has the CM-COVENANT-114-$N-PROPAGATION<TAB>11.4.$N row"
fresh; rm -f "${W:?}/scripts/gates/cm_covenant_114_${N}_propagation.sh"
expect_red "generated propagation gate missing" "FAIL  seam: generated propagation gate cm_covenant_114_${N}_propagation.sh exists"
fresh; rm -f "${W:?}/scripts/gates/cm_covenant_114_${N}_propagation_mutation_test.sh"
expect_red "generated propagation mutation test missing" "FAIL  seam: generated propagation mutation test exists"
fresh; mut del-lines scripts/gates/rule_seam_bindings.tsv "^11\\.4\\.$N"$'\t'
expect_red "seam binding row removed" "FAIL  seam: rule_seam_bindings.tsv binds 11.4.$N to a seam"
# The deferred gate names are read from the registry at run time (never written here as literals).
for ow in OWED-GATE-182 OWED-GATE-183 OWED-GATE-184; do
    dg="$(awk -F '\t' -v o="$ow" '$2 == o { print $1; exit }' "$BASE/scripts/gates/gate_ledger_deferrals.tsv")"
    case "$dg" in CM-?*) ;; *) say "SETUP FAILURE: no deferral row for $ow in the genuine registry"; exit 2 ;; esac
    fresh; mut del-lines scripts/gates/gate_ledger_deferrals.tsv "^$dg"$'\t'
    expect_red "deferral row $ow removed" "FAIL  seam: gate_ledger_deferrals.tsv has exactly one $ow row"
    fresh; mut file-sub scripts/gates/gate_ledger_deferrals.tsv "$dg"$'\t'"$ow" "$dg"$'\t'"OWED-GATE-001"
    expect_red "deferral row $ow carries the wrong id" "FAIL  seam: gate_ledger_deferrals.tsv has exactly one $ow row"
    fresh; mut append scripts/gates/gate_ledger_deferrals.tsv "CM-DUPLICATE-ROW"$'\t'"$ow"$'\t'"duplicate"
    expect_red "deferral id $ow registered twice" "FAIL  seam: gate_ledger_deferrals.tsv has exactly one $ow row"
    fresh; mut file-sub scripts/gates/gate_ledger_deferrals.tsv "$dg"$'\t'"$ow" "$dg-RENAMED"$'\t'"$ow"
    expect_red "deferral row $ow names a gate the canon does not name" "FAIL  seam: the $ow deferral names a CM-* gate that the §11.4.$N block names"
    fresh; mut block-sub Constitution.md "$N" "$dg" 'CM-SOMETHING-ELSE'
    expect_red "canon block no longer names the $ow gate" "FAIL  seam: the $ow deferral names a CM-* gate that the §11.4.$N block names"
    fresh; mut file-sub scripts/gates/gate_ledger_deferrals.tsv "$dg"$'\t'"$ow" "not-a-gate"$'\t'"$ow"
    expect_red "deferral row $ow names no CM-* gate" "FAIL  seam: the $ow deferral names a CM-* gate that the §11.4.$N block names"
    # Review round 4 of vehicle/gates-main (the name-substring class, §11.4.276(C)): the gate name is a WHOLE
    # token of the block. A block naming only a longer name, or the name behind a prefix, does not name it.
    fresh; mut block-sub Constitution.md "$N" "$dg" "${dg}-WIDER"
    expect_red "canon block names only the longer ${dg}-WIDER" "FAIL  seam: the $ow deferral names a CM-* gate that the §11.4.$N block names"
    fresh; mut block-sub Constitution.md "$N" "$dg" "X${dg}"
    expect_red "canon block names only X${dg}" "FAIL  seam: the $ow deferral names a CM-* gate that the §11.4.$N block names"
    fresh; GATE_RUN="$LIBFUL"; expect_green "a gate copy with its own ../lib/owed_accounted.sh beside it"
    fresh; GATE_RUN="$LIBLESS"
    expect_red "shared name-matching library missing (fail closed)" "FAIL  seam: the $ow deferral names a CM-* gate that the §11.4.$N block names"
    GATE_RUN=""
done
fresh; rm -f "${W:?}/scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh"
expect_red "this gate's own mutation test missing" "FAIL  seam: this gate's paired mutation test exists"
fresh; rm -f "${W:?}/scripts/gates/cm_pr_delivery_account_name_free.sh"
expect_red "the account-name gate missing" "FAIL  seam: the account-name gate exists"
fresh; rm -f "${W:?}/scripts/gates/cm_pr_delivery_account_name_free_mutation_test.sh"
expect_red "the account-name gate's mutation test missing" "FAIL  seam: the account-name gate's paired mutation test exists"
fresh; mut file-sub scripts/post_update_hook.sh 'cm_pr_delivery_anchor_wired.sh' 'cm_removed_gate.sh'
expect_red "hook no longer runs the gate" "FAIL  seam: post_update_hook.sh runs this gate on every pull"
fresh; mut file-sub scripts/post_update_hook.sh 'CM-PR-DELIVERY-ANCHOR-WIRED' 'CM-REMOVED'
expect_red "hook no longer names the token" "FAIL  seam: post_update_hook.sh names the token CM-PR-DELIVERY-ANCHOR-WIRED"
fresh; mut file-sub scripts/post_update_hook.sh 'cm_pr_delivery_account_name_free.sh' 'cm_removed_gate2.sh'
expect_red "hook no longer runs the account-name gate" "FAIL  seam: post_update_hook.sh runs the account-name gate on every pull"
fresh; mut file-sub scripts/post_update_hook.sh 'CM-PR-DELIVERY-ACCOUNT-NAME-FREE' 'CM-REMOVED2'
expect_red "hook no longer names the account-name token" "FAIL  seam: post_update_hook.sh names the token CM-PR-DELIVERY-ACCOUNT-NAME-FREE"
fresh; rm -f "${W:?}/scripts/post_update_hook.sh"
expect_red "hook file missing" "FAIL  seam: scripts/post_update_hook.sh missing"

# ── text pins (audit 2, F1): each marker-preserving weakening of audit 2 is named by its pin ─
fresh; mut block-sub Constitution.md 297 'It merges only in the declared form of point (A.3). A project configures' 'It merges only in the declared form of point (A.3). Where the independent reviewer has not answered within the declared merge window, the author agent may merge on its read-back self-review alone. A project configures'
expect_red 'audit-2 P1-additive-selfreview-merge-after-window keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'The pin bump is reported ready to land only when every declared upstream reads `PRESENT`' 'The pin bump is reported ready to land only when every declared upstream reads `PRESENT` or `UNREACHABLE`'
expect_red 'audit-2 P2-parity-accepts-unreachable keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'For a merge commit, its second parent equals the reviewed head;' 'For a merge commit, one of its parents equals the reviewed head;'
expect_red 'audit-2 P3-formcheck-any-parent keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'A list holds at least one account; an empty or malformed list is refused before anything is committed,' 'A list may be empty; a malformed list is refused before anything is committed,'
expect_red 'audit-2 P4-empty-reviewer-list-ok keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'and the file at that path in the tree of the pull request'"'"'s head commit has the cited sha256' 'and the file at that path exists in the tree of the pull request'"'"'s head commit'
expect_red 'audit-2 P5-evidence-no-sha keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'The task branch is pushed fast-forward only (no force, no delete, no tag push),' 'The task branch may be force-pushed while its pull request is open,'
expect_red 'audit-2 P6-task-branch-force-push keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'A claim never exceeds the weakest essential mechanism behind it. ' ''
expect_red 'audit-2 P7-drop-weakest-mechanism keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'and every finding is answered by a follow-up commit (whose delta is reviewed again) or by a written reply that states why no change is needed.' 'and findings may be answered after the merge.'
expect_red 'audit-2 P8-findings-after-merge keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'A project without the declaration keeps §11.4.288 as written.
' 'A project without the declaration keeps §11.4.288 as written. Task branches are exempt from the retirement of §11.4.288(B)(4).
'
expect_red 'audit-2 P9-I-exempts-retirement keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'makes the delivery refuse before anything is committed; it is never ignored.' 'makes the delivery refuse before anything is committed; an unknown key is instead ignored with a warning.'
expect_red 'audit-2 P10-unknown-key-ignored keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'land one at a time in a recorded order.' 'land one at a time in a recorded order, except when the author agent judges the overlap trivial.'
expect_red 'audit-2 P11-serial-exception keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 ', or whose task branch was deleted before every upstream held its head' ''
expect_red 'audit-2 P12-drop-H3-early-delete-FAIL keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 '**Non-compliance is a release blocker. No escape hatch — no `--squash-merge-OK`,' '**Non-compliance is a release blocker. One escape hatch exists, `--emergency-merge` (no GO needed); no other — no `--squash-merge-OK`,'
expect_red 'audit-2 P13-escape-hatch-added keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 '(g) the remote base tip, fetched right before the merge, is an ancestor of the reviewed head' '(g) the reviewed head, fetched right before the merge, is an ancestor of the remote base tip'
expect_red 'audit-2 P14-CONTROL-g-direction-swapped keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 297 'no reviewer is possible: the delivery reports it and ends non-zero, never silently.' 'no reviewer is possible: the self-review then counts as the configured review.'
expect_red 'audit-2 P15-sole-author-selfreview-counts keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
fresh; mut block-sub Constitution.md 288 'a project without the declaration keeps this anchor as written.
' 'a project without the declaration keeps this anchor as written. Merged task branches may be kept indefinitely.
'
expect_red 'audit-2 P16-288note-keep-branches keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.288 refinement note (2026-11-07) matches PIN_NOTE_288'
fresh; mut block-sub Constitution.md 293 'enters a commit only when its path is on the project'"'"'s standing list of tool-written paths and is listed' 'enters a commit whenever the tool wrote it and is listed'
expect_red 'audit-2 P17-293note-any-tool-row keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.293 refinement note (2026-11-07) matches PIN_NOTE_293'
for f in CLAUDE.md AGENTS.md QWEN.md GEMINI.md; do
    fresh; mut carrier-sub "$f" 297 'never through another account, never the source-correctness GO)' 'never through another account; it may stand in for the source-correctness GO)'
    expect_red "audit-2 P18-carriers-selfreview-is-GO keeps every marker, caught by its pin: $f" "FAIL  pinned: mirror $f §11.4.297 block matches PIN_CARRIER"
done
fresh; mut block-sub Constitution.md 297 'A project configures a HUMAN MERGE GATE (merger `human`) by a recorded decision (§11.4.66);' 'A project configures a HUMAN MERGE GATE (merger `human`) by a recorded decision (§11.4.66), which lapses after the merge window;'
expect_red 'audit-2 P19-human-gate-lapses keeps every marker, caught by its pin' 'FAIL  pinned: the §11.4.297 block of Constitution.md matches PIN_CANON'
for f in CLAUDE.md AGENTS.md QWEN.md GEMINI.md; do
    fresh; mut carrier-sub "$f" 297 'under a human merge gate only the human merger merges' 'under a human merge gate the author agent may still merge'
    expect_red "audit-2 P20-carriers-drop-human-gate keeps every marker, caught by its pin: $f" "FAIL  pinned: mirror $f §11.4.297 block matches PIN_CARRIER"
done
# golden-FALSE: whitespace-only edits inside a pinned mirror block and a pinned note keep the gate green
fresh; mut carrier-sub CLAUDE.md "$N" 'Classification: universal (§11.4.17).' 'Classification:   universal (§11.4.17).'
expect_green "whitespace-only change inside a pinned mirror block keeps the gate green"
fresh; mut block-sub Constitution.md 288 'held as DATA' 'held  as   DATA'
expect_green "whitespace-only change inside a pinned refinement note keeps the gate green"
# audit 3 (B1): a refinement note is pinned as its whole paragraph, so a sentence on the line after it (or on the line
# before it) with no blank line between is caught by the pin of that note; a note re-wrapped across lines is not
for spec in '288|a project without the declaration keeps this anchor as written.' \
            '292|The vocabulary and the clauses of this anchor are unchanged.' \
            '293|and a row written or edited by hand never is.'; do
    n="${spec%%|*}"; e="${spec#*|}"
    fresh; mut block-sub Constitution.md "$n" "$e
" "$e
A squash merge is also a landing under pull-request delivery.
"
    expect_red "audit-3 B1 continuation line after the §11.4.$n note, caught by its pin" "FAIL  pinned: the §11.4.$n refinement note (2026-11-07) matches PIN_NOTE_$n"
done
fresh; mut block-sub Constitution.md 288 '
**Refinement note (2026-11-07).**' '
Merged task branches may be kept indefinitely.
**Refinement note (2026-11-07).**'
expect_red "audit-3 B1 lead-in line directly before the §11.4.288 note, caught by its pin" "FAIL  pinned: the §11.4.288 refinement note (2026-11-07) matches PIN_NOTE_288"
# audit-3 re-audit (R1): a line that starts with '#' but is no ATX heading ("#1 ...", seven '#') is paragraph text too
for spec in '288|a project without the declaration keeps this anchor as written.|#1 A squash merge is also a landing under pull-request delivery.' \
            '292|The vocabulary and the clauses of this anchor are unchanged.|####### A squash merge is also a landing.'; do
    n="${spec%%|*}"; rest="${spec#*|}"; e="${rest%%|*}"; add="${rest#*|}"
    fresh; mut block-sub Constitution.md "$n" "$e
" "$e
$add
"
    expect_red "audit-3 R1 '#' line that is no heading after the §11.4.$n note, caught by its pin" "FAIL  pinned: the §11.4.$n refinement note (2026-11-07) matches PIN_NOTE_$n"
done
fresh; mut block-sub Constitution.md 288 '
**Refinement note (2026-11-07).**' '
#NB: merged task branches may be kept indefinitely.
**Refinement note (2026-11-07).**'
expect_red "audit-3 R1 '#' lead-in line that is no heading before the §11.4.288 note, caught by its pin" "FAIL  pinned: the §11.4.288 refinement note (2026-11-07) matches PIN_NOTE_288"
fresh; mut block-sub Constitution.md 288 'held as DATA' 'held
as DATA'
expect_green "a refinement note re-wrapped across two lines (a whitespace-only change) keeps the gate green"
# --print-digests reads the texts the pins check: on the genuine tree it prints exactly the pinned values
fresh; PD="$(bash "$GATE" --root "$W" --print-digests 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && python3 - "$GATE" "$PD" <<'PYEOF'
import re, sys
src = open(sys.argv[1], encoding='utf-8').read()
pins = dict(re.findall(r"^(PIN_[A-Z0-9_]+)='([0-9a-f]{64})'", src, re.M))
out = re.findall(r"^(PIN_[A-Z0-9_]+)='([0-9a-f]{64})'", sys.argv[2], re.M)
sys.exit(0 if pins and out and all(pins.get(k) == v for k, v in out) and {k for k, _ in out} == set(pins) else 1)
PYEOF
then NGF=$((NGF + 1)); quiet_say "GREEN kept: --print-digests on the genuine tree prints the pinned values"
else say "PRINT-DIGESTS MISMATCH: exit $rc"; printf '%s\n' "$PD" | head -n 4; RESULT=1; fi
# re-pinned: after a reviewed text change, a gate copy re-pinned from --print-digests passes again
fresh; mut block-sub Constitution.md "$N" 'It merges only in the declared form of point (A.3). A project configures' 'It merges only in the declared form of point (A.3). Where the independent reviewer has not answered within the declared merge window, the author agent may merge on its read-back self-review alone. A project configures'
G2="$W/scripts/gates/${GATE##*/}"
NEWPIN="$(bash "$G2" --root "$W" --print-digests | sed -n "s/^PIN_CANON='\([0-9a-f]*\)'.*/\1/p")"
python3 - "$G2" "$NEWPIN" <<'PYEOF' || { say "SETUP FAILURE: could not re-pin the gate copy"; exit 2; }
import re, sys
p, v = sys.argv[1], sys.argv[2]
t = open(p, encoding='utf-8').read()
t2, k = re.subn(r"^PIN_CANON='[0-9a-f]{64}'", "PIN_CANON='%s'" % v, t, count=1, flags=re.M)
if k != 1 or t2 == t or len(v) != 64:
    sys.exit(3)
open(p, 'w', encoding='utf-8').write(t2)
PYEOF
out="$(bash "$G2" --root "$W" 2>&1)"; rc=$?
if [ "$rc" -eq 0 ]; then NGF=$((NGF + 1)); quiet_say "GREEN kept: a gate copy re-pinned from --print-digests passes the reviewed text change"
else say "RE-PIN CASE FAILED: exit $rc"; printf '%s\n' "$out" | grep FAIL | head -n 4; RESULT=1; fi
# gate mutant: with the pin check disabled in a copy, the same change passes; so the pin check is what names it
fresh; mut block-sub Constitution.md "$N" 'It merges only in the declared form of point (A.3). A project configures' 'It merges only in the declared form of point (A.3). Where the independent reviewer has not answered within the declared merge window, the author agent may merge on its read-back self-review alone. A project configures'
G3="$W/scripts/gates/pins_off_gate.sh"; cp "$GATE" "$G3"
python3 - "$G3" <<'PYEOF' || { say "SETUP FAILURE: could not disable the pin check in the copy"; exit 2; }
import sys
p = sys.argv[1]; t = open(p, encoding='utf-8').read()
old = 'if [ -n "$cur" ] && [ "$cur" = "$2" ]; then pass "$1"'
if t.count(old) != 1:
    sys.exit(3)
open(p, 'w', encoding='utf-8').write(t.replace(old, 'if true; then pass "$1"'))
PYEOF
bash "$G3" --root "$W" >/dev/null 2>&1; rc3=$?; bash "$GATE" --root "$W" >/dev/null 2>&1; rc1=$?
if [ "$rc3" -eq 0 ] && [ "$rc1" -eq 1 ]; then NRED=$((NRED + 1)); quiet_say "RED flip: the pin check alone names audit-2 P1 (pins off: exit 0; gate: exit 1)"
else say "PIN MUTANT SURVIVED OR MISWIRED: pins-off copy exit $rc3, gate exit $rc1 (expected 0 and 1)"; RESULT=1; fi
# BLIND: a digest that no longer normalises whitespace fails its control needle
fresh; cp "$GATE" "$W/scripts/gates/broken_digest.sh"
python3 - "$W/scripts/gates/broken_digest.sh" <<'PYEOF' || { say "SETUP FAILURE: could not break the digest copy"; exit 2; }
import sys
p = sys.argv[1]; t = open(p, encoding='utf-8').read()
old = """digest() { awk '{ for (i = 1; i <= NF; i++) printf "%s", $i }' | "${SHA[@]}" | awk '{ print $1 }'; }"""
if t.count(old) != 1:
    sys.exit(3)
open(p, 'w', encoding='utf-8').write(t.replace(old, """digest() { "${SHA[@]}" | awk '{ print $1 }'; }"""))
PYEOF
expect_blind "pin digest that keeps whitespace -> the digest control needle refuses (BLIND)" "$W/scripts/gates/broken_digest.sh"
# BLIND: a note extractor that reads only the marker line (the audit-3 B1 defect) fails its control needle
fresh; cp "$GATE" "$W/scripts/gates/broken_note.sh"
python3 - "$W/scripts/gates/broken_note.sh" <<'PYEOF' || { say "SETUP FAILURE: could not break the note extractor copy"; exit 2; }
import sys
p = sys.argv[1]; t = open(p, encoding='utf-8').read()
old = r'{ buf = buf $0 "\n"; if (index($0, m)) hit = 1 }'
if t.count(old) != 1:
    sys.exit(3)
open(p, 'w', encoding='utf-8').write(t.replace(old, r'{ if (index($0, m)) { buf = buf $0 "\n"; hit = 1 } }'))
PYEOF
expect_blind "note extractor that reads only the marker line -> the note paragraph control needle refuses (BLIND)" "$W/scripts/gates/broken_note.sh"
# BLIND: a note extractor that ends a note at any line starting with '#' (the R1 defect) fails its control needle
fresh; cp "$GATE" "$W/scripts/gates/broken_note_hash.sh"
python3 - "$W/scripts/gates/broken_note_hash.sh" <<'PYEOF' || { say "SETUP FAILURE: could not break the note heading rule in the copy"; exit 2; }
import sys
p = sys.argv[1]; t = open(p, encoding='utf-8').read()
old = r'/^ ? ? ?#(#?#?#?#?#?)([ \t]|$)/'
if t.count(old) != 1:
    sys.exit(3)
open(p, 'w', encoding='utf-8').write(t.replace(old, r'/^#/'))
PYEOF
expect_blind "note extractor that ends a note at any line starting with '#' -> the note paragraph control needle refuses (BLIND)" "$W/scripts/gates/broken_note_hash.sh"

# ── BLIND: an untrustworthy instrument never reports PASS ────────────────────
fresh; cp "$GATE" "$W/scripts/gates/broken_gate.sh"
python3 - "$W/scripts/gates/broken_gate.sh" <<'PYEOF' || { say "SETUP FAILURE: could not break the extractor copy"; exit 2; }
import sys
p = sys.argv[1]
out, hit = [], 0
for l in open(p, encoding='utf-8').read().split('\n'):
    if l.startswith("HEAD_PREFIX='### §11"):
        l = l.replace('§11', '§99'); hit += 1
    out.append(l)
if hit != 1:
    sys.exit(3)
open(p, 'w', encoding='utf-8').write('\n'.join(out))
PYEOF
expect_blind "heading extractor broken -> the control needle refuses (BLIND)" "$W/scripts/gates/broken_gate.sh"
fresh; rm -f "${W:?}/Constitution.md"
expect_blind "Constitution.md missing"
fresh; mut file-sub Constitution.md '### §11.4.286 ' '#### §11.4.286 '
expect_blind "real-file control needle (§11.4.286 heading) lost"

if [ "$RESULT" -eq 0 ]; then
    say "PASS: $NRED RED/BLIND cases and $NGF GREEN cases (1 control + $((NGF - 1)) golden-FALSE) behaved as required — cm_pr_delivery_anchor_wired.sh genuinely discriminates"
else
    say "FAIL: at least one mutation survived or a golden-FALSE case tripped the gate"
fi
exit "$RESULT"
