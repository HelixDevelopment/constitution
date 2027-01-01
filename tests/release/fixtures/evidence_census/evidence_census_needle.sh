# tests/release/fixtures/evidence_census/evidence_census_needle.sh - control needles of the evidence census (design note rev 5, section 1.2; 11.4.273).
# NOT executed and NOT scanned by the census (it lives under tests/). Each block starts with a marker line
#   #@needle <id> expect=<FAIL|call|none> [tokens=<a,b>]
# and the census lexes the block in isolation: FAIL = at least one FAIL row; call = rows exist and none is FAIL;
# none = no row at all. The census refuses to print (exit 2) unless every needle behaves as declared and every declared token is carried by a positive needle.
#@needle alias-assign expect=FAIL tokens=HUGE_BLOCKER_REGISTER
reg="$HUGE_BLOCKER_REGISTER"
#@needle alias-use expect=none
awk 'x' "$reg"
#@needle multiline-awk expect=FAIL tokens=release-evidence,huge_blockers
awk '
  { n++ }
  END { print n }' docs/qa/release-evidence/huge_blockers.tsv
#@needle tail-parity expect=FAIL tokens=parity.log
tail -12 "$RUN_TMP"/parity.log
#@needle head-qa expect=FAIL tokens=QA_EVIDENCE
head -1 "$QA_EVIDENCE"
#@needle subst-read expect=FAIL tokens=RETEST_EVIDENCE
x="$(<"$RETEST_EVIDENCE")"
#@needle git-log-path expect=FAIL tokens=release-evidence,huge_blockers
git log -1 -- docs/qa/release-evidence/huge_blockers.tsv
#@needle test-approval expect=FAIL tokens=ENGINE_QA_APPROVAL
[[ -f $ENGINE_QA_APPROVAL ]]
#@needle mapfile expect=FAIL tokens=QA_EVIDENCE
mapfile -t a < "$QA_EVIDENCE"
#@needle dot-source expect=FAIL tokens=RELEASE_EVIDENCE_DIR
. "$RELEASE_EVIDENCE_DIR/x.sh"
#@needle source-word expect=FAIL tokens=RELEASE_EVIDENCE_DIR
source "$RELEASE_EVIDENCE_DIR/x.sh"
#@needle helper-arg expect=FAIL tokens=QA_EVIDENCE
helper "$QA_EVIDENCE"
#@needle python-argv expect=FAIL tokens=RETEST_EVIDENCE
python3 - "$RETEST_EVIDENCE" <<'PY'
import sys
print(open(sys.argv[1]).read())
PY
#@needle python-open-body expect=FAIL tokens=release-evidence
python3 - <<'PY'
print(open("docs/qa/release-evidence/x").read())
PY
#@needle ev-path-alias expect=FAIL tokens=ev_path
p="$(ev_path qa-approval)"; cat "$p"
#@needle continued-grep expect=FAIL tokens=QA_EVIDENCE
grep -q x \
  "$QA_EVIDENCE"
#@needle heredoc-to-bash expect=FAIL tokens=release-evidence
bash <<EOF
cat docs/qa/release-evidence/x
EOF
#@needle trailing-comment expect=FAIL tokens=manual-qa-,.confirmed
cmd # see manual-qa-x.confirmed
#@needle report-var expect=FAIL tokens=REPORT
cat "$REPORT"
#@needle run-start-head expect=FAIL tokens=RUN_START_HEAD
git show "$RUN_START_HEAD:docs/x"
#@needle engine-written-path expect=FAIL tokens=engine-written
cat docs/x/engine-written-qa-approval.txt
#@needle retest-latest-path expect=FAIL tokens=retest-latest
cat docs/qa/release-evidence/retest-latest.json
#@needle report-dir-path expect=FAIL tokens=docs/qa/releases
cat docs/qa/releases/v1.md
#@needle comment-continuation-line expect=FAIL tokens=release-evidence
x="line one
# docs/qa/release-evidence/y is read here
line three"
#@needle full-line-comment expect=none
# see docs/qa/release-evidence/huge_blockers.tsv and git cat-file -t
#@needle full-line-comment-indented expect=none
    # QA_EVIDENCE refs/tags git show
#@needle R4-1-a expect=FAIL tokens=QA_EVIDENCE
echo "$QA_EVIDENCE" | xargs cat
#@needle R4-1-b expect=FAIL tokens=HUGE_BLOCKER_REGISTER
x=$(printf '%s' "$HUGE_BLOCKER_REGISTER"); awk '{print}' "$x"
#@needle R4-1-c expect=FAIL tokens=RETEST_EVIDENCE
printf -v p '%s' "$RETEST_EVIDENCE"; cat "$p"
#@needle R4-1-d expect=FAIL tokens=huge_blockers,release-evidence
echo "docs/qa/release-evidence/huge_blockers.tsv" | xargs grep -c open
#@needle R4-1-e expect=FAIL tokens=QA_EVIDENCE
x=$(cat <<EOF
$QA_EVIDENCE
EOF
)
#@needle R4-1-f expect=FAIL tokens=release-evidence,huge_blockers
cat >&2 <<EOF
$(tail -3 docs/qa/release-evidence/huge_blockers.tsv)
EOF
#@needle R4-1-g expect=FAIL tokens=QA_EVIDENCE
say "$QA_EVIDENCE" > f
#@needle R4-1-twin-say expect=none
say "re-run: git show $TAG"
#@needle R4-1-twin-echo expect=none
echo "see refs/tags/ output" >&2
#@needle tag-bare-list expect=FAIL tokens=tag-opt,%(contents
git tag -l --format='%(contents)' "$TAG"
#@needle tag-cat-file expect=FAIL tokens=cat-file
git cat-file -t "$TAG"
#@needle tag-peel expect=FAIL tokens=^{commit}
git rev-parse "$TAG^{commit}"
#@needle tag-show expect=FAIL tokens=show
git show "$TAG"
#@needle tag-for-each-ref expect=FAIL tokens=for-each-ref,refs/tags,%(objecttype
git for-each-ref refs/tags --format='%(objecttype)'
#@needle tag-ls-remote expect=FAIL tokens=ls-remote,refs/tags
git ls-remote origin "refs/tags/$TAG"
#@needle wrapper-rc-net-verify expect=FAIL tokens=refs/tags
rc_net git rev-parse -q --verify "refs/tags/$TAG"
#@needle wrapper-rc-net-cat-file expect=FAIL tokens=cat-file
rc_net git cat-file -t "$TAG"
#@needle wrapper-rc-net-peel expect=FAIL tokens=refs/tags,^{commit}
rc_net git rev-parse "refs/tags/$TAG^{commit}"
#@needle wrapper-net expect=FAIL tokens=ls-remote
net ls-remote origin "refs/tags/$TAG"
#@needle wrapper-nt expect=FAIL tokens=ls-remote
nt git ls-remote --tags origin
#@needle wrapper-g expect=FAIL tokens=cat-file
g cat-file -t "$TAG"
#@needle wrapper-rgit expect=FAIL tokens=show
rgit show "$TAG"
#@needle git-dash-C expect=FAIL tokens=tag-opt
git -C "$dir" tag -l "$TAG"
#@needle git-dash-c expect=FAIL tokens=describe
git -c core.x=1 describe --tags "$TAG"
#@needle tag-n1 expect=FAIL tokens=tag-opt
git tag -n1 "$TAG"
#@needle verify-tag expect=FAIL tokens=verify-tag
git verify-tag "$TAG"
#@needle describe expect=FAIL tokens=describe
git describe --tags --abbrev=0
#@needle timeout-ls-remote expect=FAIL tokens=ls-remote
# host-limit: test-fixture per-command wall-clock cap of 5 s on this one fixture invocation so a hang fails the test, not the suite
timeout 5 git ls-remote origin "$TAG"
#@needle git-in-variable expect=FAIL tokens=cat-file
X=git; "$X" cat-file -t "$TAG"
#@needle string-nonmessage expect=FAIL tokens=show
x="git show $TAG"
#@needle log-refs-tags expect=FAIL tokens=refs/tags
git log -1 --format=%H "refs/tags/$TAG"
#@needle tag-sort expect=FAIL tokens=tag-opt
git tag --sort=-v:refname
#@needle name-rev-tags expect=FAIL tokens=name-rev
git name-rev --tags --name-only HEAD
#@needle show-ref expect=FAIL tokens=show-ref
git show-ref --verify "$r"
#@needle peel-tag-fragment expect=FAIL tokens=^{tag}
git rev-parse "$TAG^{tag}"
#@needle peel-empty-fragment expect=FAIL tokens=^{}
git rev-parse "$TAG^{}"
#@needle format-subject expect=FAIL tokens=%(subject,%(taggername,%(refname
git for-each-ref --format='%(subject) %(taggername) %(refname)'
#@needle ev-rel-assign-awk expect=FAIL tokens=ev_rel
x="$(ev_rel huge-register)"; awk '{print}' "$x"
#@needle ev-rel-dirname expect=FAIL tokens=ev_rel
d="$(dirname "$(ev_rel retest)")"; for f in "$d"/*; do cat "$f"; done
#@needle ev-rel-cat expect=FAIL tokens=ev_rel
cat "$(ev_rel retest)"
#@needle ev-rel-local expect=FAIL tokens=ev_rel
local p; p=$(ev_rel qa-approval)
#@needle ev-rel-printf-v expect=FAIL tokens=ev_rel
printf -v x '%s' "$(ev_rel k)"
#@needle ev-rel-pipe-xargs expect=FAIL tokens=ev_rel
echo "$(ev_rel k)" | xargs cat
#@needle ev-rel-die-head expect=FAIL tokens=ev_rel
die 1 "$(head -1 "$(ev_rel k)")"
#@needle ev-rel-procsub expect=FAIL tokens=ev_rel
read x < <(echo "$(ev_rel k)")
#@needle ev-rel-tee expect=FAIL tokens=ev_rel
say "$(ev_rel k)" | tee f
#@needle ev-rel-redirect expect=FAIL tokens=ev_rel
say "$(ev_rel k)" > f
#@needle ev-rel-captured-say expect=FAIL tokens=ev_rel
x=$(say "$(ev_rel k)")
#@needle ev-rel-second-subst expect=FAIL tokens=ev_rel
say "$(ev_rel k)$(cat f)"
#@needle ev-rel-if-test expect=FAIL tokens=ev_rel
if [ -z "$(ev_rel k)" ]; then :; fi
#@needle ev-rel-test-f expect=FAIL tokens=ev_rel
[ -f "$(ev_rel k)" ]
#@needle ev-rel-for expect=FAIL tokens=ev_rel
for f in "$(ev_rel k)"; do :; done
#@needle ev-rel-in-heredoc expect=FAIL tokens=ev_rel
cat >&2 <<EOF
see $(ev_rel k)
EOF
#@needle ev-rel-assign-prefix expect=FAIL tokens=ev_rel
x=1 say "$(ev_rel k)"
#@needle show-tail-capture expect=FAIL tokens=ev_show_tail
x=$(ev_show_tail parity-log 12)
#@needle show-tail-pipe expect=FAIL tokens=ev_show_tail
ev_show_tail parity-log 12 | cat
#@needle init-capture expect=FAIL tokens=ev_init
x=$(ev_init)
#@needle classify-capture-pipe expect=FAIL tokens=ev_classify_dirty
ev_classify_dirty "$p" "$TAG" | cat
#@needle classify-top-level expect=call tokens=ev_classify_dirty
ev_classify_dirty "$p" "$TAG"
#@needle call-require expect=ok
ev_require retest
#@needle call-probe expect=ok
ev_probe tag-state "$TAG"
#@needle call-write expect=ok
ev_write retest "$(head_commit)"
#@needle call-list expect=ok
ev_list owed-items
#@needle ev-rel-say-ok expect=call
say "expected $(ev_rel retest)"
#@needle ev-rel-die-ok expect=call
die 1 "see $(ev_rel huge-register)"
#@needle ev-rel-echo-ok expect=call
echo "see $(ev_rel retest)" >&2
#@needle ev-rel-warn-two-ok expect=call
warn "x $(ev_rel retest) y $(ev_rel qa-approval)"
#@needle show-tail-ok expect=call tokens=ev_show_tail
ev_show_tail parity-log 12
#@needle init-ok expect=call tokens=ev_init
ev_init
#@needle msg-real-tokens-say expect=none
say "re-run: git show $TAG; see refs/tags/ in git ls-remote output"
#@needle msg-real-tokens-die expect=none
die 1 "tag read with git cat-file -t failed"
#@needle msg-real-tokens-printf expect=none
printf '%s\n' "run git tag -l to list"
#@needle msg-heredoc-tags expect=none
cat >&2 <<EOF
run: git for-each-ref refs/tags and git describe
EOF
#@needle twin-heredoc-bash expect=FAIL tokens=cat-file
bash <<EOF
git cat-file -t $TAG
EOF
#@needle tag-delete expect=none
git tag -d "$TAG"
#@needle tag-create expect=none
git tag -a "$TAG" -m x HEAD
#@needle git-add-named expect=none
git add "$X"
#@needle show-toplevel-not-word expect=none
git rev-parse --show-toplevel
#@needle verify-tag-option-not-word expect=none
git foo --verify-tag
#@needle fabricated-token expect=none
cat "$NOT_AN_EVIDENCE_TOKEN_x9"
#@needle call-with-variable-token expect=call tokens=RETEST_EVIDENCE
ev_require retest "$RETEST_EVIDENCE"
#@needle ev-rel-message-with-heredoc expect=FAIL tokens=ev_rel
say "$(ev_rel k)" <<EOT
x
EOT
#@needle ev-rel-say-then-heredoc-statement expect=FAIL tokens=ev_rel
say "see $(ev_rel k)"; cat <<EOT
x
EOT
# ---- the git add -A class (design 3.1): positive needles per form, negatives per look-alike. expect=add:N counts N statements.
#@needle add-plain expect=add:1 tokens=add-all
git add -A
#@needle add-all-long expect=add:1 tokens=add-all
git add --all
#@needle add-update expect=add:1 tokens=add-all
git add -u
#@needle add-dot expect=add:1 tokens=add-all
git add .
#@needle add-dot-quoted expect=add:1 tokens=add-all
git add "."
#@needle add-dot-single-quoted expect=add:1 tokens=add-all
git add '.'
#@needle add-stage-alias expect=add:1 tokens=add-all
git stage -A
#@needle add-cluster-Af expect=add:1 tokens=add-all
git add -Af
#@needle add-cluster-fA expect=add:1 tokens=add-all
git add -fA
#@needle add-git-in-quoted-variable expect=add:1 tokens=add-all
"$GIT" add -A
#@needle add-git-in-braced-variable expect=add:1 tokens=add-all
"${LDC_GIT}" add -A
#@needle add-git-in-bare-variable expect=add:1 tokens=add-all
$GIT add -A
#@needle add-dash-C expect=add:1 tokens=add-all
git -C "$ROOT" add -A
#@needle add-dash-c expect=add:1 tokens=add-all
git -c user.name=x add -A
#@needle add-wrapper expect=add:1 tokens=add-all
rc_net git add -A
#@needle add-wrapper-g expect=add:1 tokens=add-all
g add -A
#@needle add-top-pathspec expect=add:1 tokens=add-all
git add ':/'
#@needle add-after-and expect=add:1 tokens=add-all
make && git add -A && git commit -m x
#@needle add-in-bash-heredoc expect=add:1 tokens=add-all
bash <<EOT
git add -A
EOT
#@needle add-in-sh-heredoc-quoted expect=add:1 tokens=add-all
sh <<'EOT'
git add -A
EOT
#@needle add-in-env-bash-heredoc expect=add:1 tokens=add-all
env bash <<EOT
git add -A
EOT
#@needle add-heredoc-piped-to-bash expect=add:1 tokens=add-all
cat <<EOT | bash
git add -A
EOT
#@needle commit-a-flag expect=add:1 tokens=commit-a
git commit -a -m x
#@needle commit-am expect=add:1 tokens=commit-a
git commit -am x
#@needle commit-qam expect=add:1 tokens=commit-a
git commit -qam "x"
#@needle commit-q-then-a expect=add:1 tokens=commit-a
git commit -q -a -m x
#@needle commit-q-then-a-no-message expect=add:1 tokens=commit-a
git commit -q -a
#@needle commit-aq expect=add:1 tokens=commit-a
git commit -aq -m x
#@needle commit-all-long expect=add:1 tokens=commit-a
git commit --all -m x
#@needle commit-a-in-variable-git expect=add:1 tokens=commit-a
"$GIT" commit -am x
#@needle rm-r expect=add:1 tokens=rm-r
git rm -r docs
#@needle rm-rf expect=add:1 tokens=rm-r
git rm -rf docs
#@needle rm-fr expect=add:1 tokens=rm-r
git rm -fr docs
#@needle rm-cached-r expect=add:1 tokens=rm-r
git rm --cached -r docs
#@needle rm-R-capital expect=add:1 tokens=rm-r
git rm -R docs
#@needle add-dir-variable expect=add:1 tokens=add-dir
git add "$EVIDENCE_DIR"
#@needle add-dir-slash expect=add:1 tokens=add-dir
git add docs/qa/
#@needle add-named-file expect=add:0
git add docs/qa/x.md
#@needle add-named-variable expect=add:0
git add "$FILE"
#@needle add-dash-dash-named expect=add:0
git add -- "$FILE"
#@needle add-intent-to-add expect=add:0
git add -N "$FILE"
#@needle commit-plain expect=add:0
git commit -m "x"
#@needle commit-amend expect=add:0
git commit --amend --no-edit
#@needle commit-author expect=add:0
git commit --author="A <a@b.c>" -m x
#@needle commit-message-with-dash-a expect=add:0
git commit -m "fix -a handling"
#@needle commit-reuse-message expect=add:0
git commit -C HEAD
#@needle rm-named expect=add:0
git rm docs/x.md
#@needle rm-cached-named expect=add:0
git rm --cached "$FILE"
#@needle trap-rm-rf-not-git expect=add:0
trap 'rm -rf "${W:?}"' EXIT
#@needle plain-rm-rf-not-git expect=add:0
rm -rf "${W:?}"
#@needle add-in-comment expect=add:0
# git add -A is only a comment here
#@needle add-in-cat-instruction-heredoc expect=add:0
cat <<EOT
run: git add -A
EOT
#@needle add-in-message expect=add:0
say "run git add -A first"
#@needle add-in-quoted-heredoc-of-cat-to-file expect=add:0
cat >"$OUT" <<'EOT'
git add -A
EOT
#@needle add-fabricated-word expect=add:0
gitx add -A
#@needle add-path-named-git-dir expect=add:0
./git-wrapper add -A
# ---- structural rules (design 1.5, 1.6, 3.1): expect=rows:N tokens=<rule> -> the rule reports exactly N violations on the block.
# guard: every git add -A class statement is immediately preceded (same list) by guard_release_evidence_paths
#@needle rule-guard-golden-false-previous-statement expect=rows:0 tokens=guard
guard_release_evidence_paths phase2
git add -A || die 1 "x"
#@needle rule-guard-golden-false-in-block expect=rows:0 tokens=guard
if [ -n "$X" ]; then
    guard_release_evidence_paths release
    git add -A && git commit -q -m x
fi
#@needle rule-guard-golden-false-same-chain expect=rows:0 tokens=guard
guard_release_evidence_paths release && git add -A
#@needle rule-guard-golden-true-unguarded expect=rows:1 tokens=guard
git add -A || die 1 "x"
#@needle rule-guard-golden-true-other-call-between expect=rows:1 tokens=guard
guard_release_evidence_paths phase2
say "now"
git add -A
#@needle rule-guard-golden-true-fallback-add-all expect=rows:1 tokens=guard
git add "$CHANGELOG" "$REPORT" 2>/dev/null || git add -A 2>/dev/null || true
#@needle rule-guard-golden-true-guard-or-true expect=rows:1 tokens=guard
guard_release_evidence_paths phase2 || true
git add -A
#@needle rule-guard-golden-true-guard-or-colon-same-chain expect=rows:1 tokens=guard
guard_release_evidence_paths phase2 || : && git add -A
#@needle rule-guard-golden-false-guard-dies-explicitly expect=rows:0 tokens=guard
guard_release_evidence_paths phase2 || die 2 "refused"
git add -A
#@needle rule-guard-golden-true-commit-a expect=rows:1 tokens=guard
git commit -qam "x"
#@needle rule-guard-golden-false-named-add expect=rows:0 tokens=guard
git add "$CHANGELOG"
# arms: every ev_probe is followed by case "$EV_OUTCOME" with the four literal arms; an extra *) arm only if it dies
#@needle rule-arms-golden-false-four-arms expect=rows:0 tokens=arms
ev_probe retest "" "" no-stale
case "$EV_OUTCOME" in
    VALID) say ok ;;
    INVALID) die 1 "bad: $EV_REASON" ;;
    ABSENT) say absent ;;
    UNREADABLE) die 1 "unreadable: $EV_REASON" ;;
esac
#@needle rule-arms-golden-false-joined-and-die-star expect=rows:0 tokens=arms
ev_probe qa-approval x
case "$EV_OUTCOME" in
    VALID) say ok ;;
    INVALID|ABSENT) die 1 "bad" ;;
    UNREADABLE) die 1 "unreadable" ;;
    *) die 1 "unknown outcome $EV_OUTCOME" ;;
esac
#@needle rule-arms-golden-true-missing-arm expect=rows:1 tokens=arms
ev_probe retest "" "" no-stale
case "$EV_OUTCOME" in
    VALID) say ok ;;
    INVALID) die 1 "bad" ;;
    ABSENT) say absent ;;
esac
#@needle rule-arms-golden-true-star-without-die expect=rows:1 tokens=arms
ev_probe retest
case "$EV_OUTCOME" in
    VALID) say ok ;;
    INVALID) die 1 "bad" ;;
    ABSENT) say absent ;;
    UNREADABLE) die 1 "u" ;;
    *) say "whatever" ;;
esac
#@needle rule-arms-golden-true-no-case expect=rows:1 tokens=arms
ev_probe retest
say "done"
#@needle rule-arms-golden-true-extra-arm expect=rows:1 tokens=arms
ev_probe retest
case "$EV_OUTCOME" in
    VALID) say ok ;;
    INVALID) die 1 "b" ;;
    ABSENT) say a ;;
    UNREADABLE) die 1 "u" ;;
    MAYBE) say m ;;
esac
# placement: ev_write only inside the functions design 2.6 names; the *-written kinds are the module's own
#@needle rule-placement-golden-false-allowed-functions expect=rows:0 tokens=placement
confirm_manual_qa() {
    ev_write qa-record "$TAG" "$SHA" "$REV" "$WHAT" "$FND" || die 1 "x"
}
require_qa_after_tag_seams() {
    ev_write owed "$TAG" "$ITEM" || die 1 "x"
}
record_retest_pass() {
    ev_write retest "$HEAD" "$LOG" || die 1 "x"
}
#@needle rule-placement-golden-true-wrong-function expect=rows:1 tokens=placement
publish_only() {
    ev_write qa-record "$TAG" "$SHA" "$REV" "$WHAT" "$FND"
}
#@needle rule-placement-golden-true-written-kind-named expect=rows:1 tokens=placement
ev_require qa-record-written "$TAG" "$SHA"
#@needle rule-placement-golden-true-owed-written-named expect=rows:1 tokens=placement
ev_probe owed-written "$TAG"
#@needle rule-placement-golden-true-unknown-kind expect=rows:1 tokens=placement
confirm_manual_qa() {
    ev_write approval "$TAG"
}
# module self-scan: _ev_k_* readers are called only by the dispatcher ev_probe and always set an outcome
#@needle rule-module-golden-false-dispatcher-only expect=rows:0 tokens=module
_ev_k_retest() { _ev_set VALID ok; }
_ev_k_tag() { _ev_helper_sets; }
_ev_helper_sets() { _ev_set INVALID no; }
ev_probe() {
    case "$1" in
        retest) _ev_k_retest ;;
        tag) _ev_k_tag ;;
    esac
}
#@needle rule-module-golden-true-called-elsewhere expect=rows:1 tokens=module
_ev_k_retest() { _ev_set VALID ok; }
ev_list() { _ev_k_retest; }
ev_probe() {
    case "$1" in
        retest) _ev_k_retest ;;
    esac
}
#@needle rule-module-golden-true-never-dispatched expect=rows:1 tokens=module
_ev_k_retest() { _ev_set VALID ok; }
_ev_k_orphan() { _ev_set VALID ok; }
ev_probe() {
    case "$1" in
        retest) _ev_k_retest ;;
    esac
}
#@needle rule-module-golden-true-never-sets-outcome expect=rows:1 tokens=module
_ev_k_retest() { return 0; }
ev_probe() {
    case "$1" in
        retest) _ev_k_retest ;;
    esac
}
# ---- a redirection of a module call is not an argument of that call (F6): a raw write of an evidence file is a FAIL row
#@needle call-redirect-spaced-write expect=FAIL tokens=QA_EVIDENCE
ev_write retest "$HEAD" > "$QA_EVIDENCE"
#@needle call-redirect-attached-write expect=FAIL tokens=QA_EVIDENCE
ev_write retest "$HEAD" >"$QA_EVIDENCE"
#@needle call-redirect-append-write expect=FAIL tokens=RETEST_EVIDENCE
ev_write retest "$HEAD" >> "$RETEST_EVIDENCE"
#@needle call-redirect-fd-write expect=FAIL tokens=QA_EVIDENCE
ev_require retest "$X" 2>"$QA_EVIDENCE"
#@needle call-redirect-devnull-stays-call expect=call tokens=RETEST_EVIDENCE
ev_require retest "$RETEST_EVIDENCE" 2>/dev/null
# ---- tag listing forms (F9): a listing option anywhere in the option run after `tag`, and a bare `git tag`
#@needle tag-list-ignore-case-n5 expect=FAIL tokens=tag-opt
git tag --ignore-case -n5 "$TAG"
#@needle tag-list-column-never-list expect=FAIL tokens=tag-opt
git tag --column=never --list
#@needle tag-list-no-contains expect=FAIL tokens=tag-opt
git tag --no-contains "$X"
#@needle tag-list-bare-in-substitution expect=FAIL tokens=tag-opt
labels=$(git tag)
#@needle tag-list-bare-piped expect=FAIL tokens=tag-opt
git tag | sort
#@needle tag-list-i-then-l expect=FAIL tokens=tag-opt
git tag -i -l "v*"
#@needle tag-force-create-not-listing expect=none
git tag -f "$TAG" HEAD
#@needle tag-sign-create-not-listing expect=none
git tag -s -m x "$TAG"
#@needle tag-delete-long-not-listing expect=none
git tag --delete "$TAG"
#@needle tag-create-message-with-list-word expect=none
git tag -a "$TAG" -m "see -l and --list"
