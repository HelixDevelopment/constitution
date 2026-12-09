#!/usr/bin/env bash
# tests/release/test_release_tag_digest_seam.sh — the reviewed-digest seam step of scripts/release_tag.sh
# (§11.4.305 gate paragraph, §11.4.240; round-3 review of the §11.4.305 third structural round, finding R3-6).
#
# Hermetic: every case builds its own git repository under one mktemp -d root (removed on exit, ${VAR:?} guarded),
# copies scripts/release_tag.sh and scripts/release_prefix.sh into it, and puts a STUB seam (an honest no-op or an
# honest refusal, never the real seam) at scripts/release/lib/require_independent_digests.sh. The real seam is tested
# by scripts/gates/covenant_reviewed_digests_mutation_test.sh; this test proves only the step's decision:
#   T1 canonical repository, seam passes          -> tag created, "ok"
#   T2 canonical repository, seam missing         -> exit 1, no tag
#   T3 canonical repository, seam refuses (exit 1)-> exit 1, no tag
#   T4 consumer root, no pack, no engine          -> "not applicable", tag created (the script lives elsewhere)
#   T5 consumer root WITH a digest pack, no seam  -> exit 1, no tag
#   T6 canonical repository, a committed rule change reverted in the WORKING TREE only (round-4 review finding R4-2,
#      the reviewer's repro revert_tag2.sh in shape)                                  -> exit 1, no tag, seam not run
#   T7 canonical repository, an untracked file in the working tree                   -> exit 1, no tag
#   T8 consumer root WITH a digest pack and a seam: the stub seam refuses unless the --root it receives is the
#      directory it lives in (finding R4-4)                                          -> tag created, "ok"
#   T9 canonical repository, the seam moves HEAD while it runs (structural round, R5-2): the tag names the CHECKED
#      commit, not the new HEAD                                                       -> tag on the checked commit
#   T9a/T9b/T9c canonical repository, an unreviewed commit whose reviewed text is put back in the working tree and
#      hidden from `git status` by assume-unchanged (T9a), skip-worktree (T9b) or a replace ref (T9c) (round-5 review
#      finding R5-2, the reviewer's bypass.sh in shape; T9c is a further member of the same class) -> exit 1, no tag,
#      the seam refused
#   T10 the seam writes unreviewed text into the working tree while it runs, HEAD unchanged (the RY5 scenario): the
#      seam read the commit, so the tag names reviewed text                          -> tag on the checked commit
#   T12 consumer root whose digest pack is committed but hidden in the working tree (skip-worktree, file removed):
#      applicability is read from the commit, so the missing seam refuses             -> exit 1, no tag
#   T13/T13b a caller variable of the real engine that narrows what it reads: COVENANT_PROPAGATION_EXCLUSIONS (a TSV
#      file of excluded globs) naming the unreviewed file (T13), COVENANT_PROPAGATION_CARRIERS (a file listing the
#      carriers to audit) listing only a clean file (T13b): the seam runs with a cleared environment -> exit 1, no tag
#   Every passing stub seam checks that --root is the tree it lives in and refuses a rule.md holding "unreviewed",
#   honouring the two engine variables in the engine's own file shapes, so it reads text the way the real seam does.
#   M1 mutant: a canonical-repository argument that never matches (reviewer mutant RN11's shape) -> T2 must change
#   M1b mutant: a canonical-repository argument that always matches (every root canonical)   -> T4 must change
#   M2 mutant: the seam's refusal ignored (reviewer mutant RN10's shape)                     -> T3 must change
#   M3 mutant: the clean-tree check removed (finding R4-2)                                     -> T6 must change
#   M4 mutant: the seam run on the working tree again (the round-5 design, R5-2)              -> T9a must change
#   M5 mutant: the tag created on HEAD instead of the checked commit                          -> T9 must change
#   M6 mutant: applicability read from the working tree again (the round-5 condition)        -> T12 must change
#   M7 mutant: the helper's refusal (exit 1) read as a pass                                   -> T9b must change
#   T14 an object of the checked commit does not hash to its id (helper exit 2)       -> exit 1, no tag, "could not run"
#   T15 a gitlink with no local store and a committed link to a host file             -> both NOTE lines are shown
#   RT mutant (round-1 reviewer, verbatim): the helper's "could not run" (2) read as a pass  -> T14 must change
#   M8 mutant: the NOTE lines dropped (finding F2)                                         -> T15 must change
# Usage: bash tests/release/test_release_tag_digest_seam.sh      Exit: 0 all pass, 1 any failure.
set -u
REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="${RELEASE_TAG_SCRIPT:-$REPO/scripts/release_tag.sh}"
W="$(mktemp -d "${TMPDIR:-/tmp}/rtds.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; }
export HELIX_RELEASE_PREFIX=fixture GIT_CONFIG_NOSYSTEM=1

# A passing stub seam reads text the way the real seam does: it refuses unless "--root" is the tree it lives in
# (finding R4-4: a seam pointed at another tree refuses), and it refuses a rule.md holding "unreviewed". Like the real
# engine (scripts/gates/lib/covenant_propagation_engine.sh) it skips rule.md when the TSV file named by
# COVENANT_PROPAGATION_EXCLUSIONS has a row whose first field is rule.md (T13), and audits only the files listed in the
# file named by COVENANT_PROPAGATION_CARRIERS when that is set (T13b). "move" also makes a commit in the real
# repository while it runs (T9); "edit" writes unreviewed text into the real working tree (T10).
stub_pass() { # file real-root [move|edit]
    { printf '#!/usr/bin/env bash\n'
      printf 'self="$(cd -P "$(dirname "$0")/../../.." && pwd)"\n'
      printf '[ "$#" -eq 2 ] && [ "$1" = "--root" ] && [ "$(cd -P "$2" 2>/dev/null && pwd)" = "$self" ] || { echo "stub seam: wrong root: $*"; exit 1; }\n'
      printf 'audit="$self/rule.md"\n'
      printf '[ -r "${COVENANT_PROPAGATION_EXCLUSIONS:-}" ] && cut -f1 "$COVENANT_PROPAGATION_EXCLUSIONS" | grep -qx rule.md && audit=""\n'
      printf '[ -n "${COVENANT_PROPAGATION_CARRIERS:-}" ] && audit="$(cat "$COVENANT_PROPAGATION_CARRIERS")"\n'
      printf 'for f in $audit; do if [ -f "$f" ] && grep -q unreviewed "$f"; then echo "stub seam: refuses unreviewed text in $f"; exit 1; fi; done\n'
      [ "${3:-}" = move ] && printf 'git -C %q commit -q --allow-empty -m moved-by-seam || exit 1\n' "$2"
      [ "${3:-}" = edit ] && printf 'printf "rule v3 (unreviewed, written during the seam)\\n" >%q/rule.md || exit 1\n' "$2"
      printf 'echo "stub seam: pass"\nexit 0\n'; } >"$1"
}
HLIB="${SEAM_ON_COMMIT_LIB:-$REPO/scripts/release/lib}"   # the helper under test (seam_on_commit.sh, commit_export.py)
mkrepo() { # dir  seam(pass|refuse|none|move|edit)  [script_src]
    local d="$1" seam="$2" src="${3:-$SRC}"
    mkdir -p "$d/scripts/release/lib"
    cp "$src" "$d/scripts/release_tag.sh"; cp "$REPO/scripts/release_prefix.sh" "$d/scripts/"
    cp "$HLIB/seam_on_commit.sh" "$HLIB/commit_export.py" "$d/scripts/release/lib/"
    local real; real="$(mkdir -p "$d" && cd -P "$d" && pwd)"
    case "$seam" in
        pass)   stub_pass "$d/scripts/release/lib/require_independent_digests.sh" "$real" ;;
        move)   stub_pass "$d/scripts/release/lib/require_independent_digests.sh" "$real" move ;;
        edit)   stub_pass "$d/scripts/release/lib/require_independent_digests.sh" "$real" edit ;;
        refuse) printf '#!/usr/bin/env bash\necho "stub seam: refuse"\nexit 1\n' >"$d/scripts/release/lib/require_independent_digests.sh" ;;
        none)   : ;;
    esac
    chmod +x "$d"/scripts/*.sh "$d"/scripts/release/lib/*.sh 2>/dev/null
    ( cd "$d" && git init -q -b main . && git config user.email t@t && git config user.name t && git add -A && git commit -qm init )
}
hastag() { ( cd "$1" && git rev-parse -q --verify "refs/tags/fixture-1.0.0" >/dev/null ); }
tagpeel() { ( cd "$1" && git --no-replace-objects rev-parse -q --verify "refs/tags/fixture-1.0.0^{commit}" 2>/dev/null ) || echo -; }
# an unreviewed commit on top of a reviewed rule.md; $2 = how the reviewed text is put back without git status seeing it
hidden_revert() { # dir assume|skip|replace
    local d="$1"
    printf 'rule v1\n' >"$d/rule.md"; ( cd "$d" && git add rule.md && git commit -qm v1 )
    printf 'rule v2 (unreviewed)\n' >"$d/rule.md"; ( cd "$d" && git commit -qam v2 )
    case "$2" in
        assume)  ( cd "$d" && git show HEAD~1:rule.md >rule.md && git update-index --assume-unchanged rule.md ) ;;
        skip)    ( cd "$d" && git show HEAD~1:rule.md >rule.md && git update-index --skip-worktree rule.md ) ;;
        replace) ( cd "$d" && r="$(git commit-tree "$(git rev-parse HEAD~1^{tree})" -p HEAD~1 -m "replacement")" \
                     && git replace HEAD "$r" && git reset -q --hard ) ;;
    esac
}
run_in() { # dir script -> OUT RC (run from dir)
    OUT="$(cd "$1" && bash "$2" 1.0.0 2>&1)"; RC=$?
}
cases() { # script-source -> sets T1..T5 verdicts in V_* (0 = expected behaviour seen)
    local src="$1" d
    d="$W/t1.$2"; mkrepo "$d" pass "$src"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T1=1; [ "$RC" -eq 0 ] && hastag "$d" && grep -q "independent-review digests: ok" <<<"$OUT" && V_T1=0
    d="$W/t2.$2"; mkrepo "$d" none "$src"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T2=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "require_independent_digests.sh missing" <<<"$OUT" && V_T2=0
    d="$W/t3.$2"; mkrepo "$d" refuse "$src"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T3=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "the seam refused" <<<"$OUT" && V_T3=0
    # T4: the script lives in a separate "constitution" directory; the project root has no pack and no engine
    local c="$W/canon4.$2"; mkdir -p "$c/scripts/release/lib"; cp "$src" "$c/scripts/release_tag.sh"; cp "$REPO/scripts/release_prefix.sh" "$c/scripts/"
    cp "$HLIB/seam_on_commit.sh" "$HLIB/commit_export.py" "$c/scripts/release/lib/"
    d="$W/t4.$2"; mkrepo "$d" none "$src"; run_in "$d" "$c/scripts/release_tag.sh"
    V_T4=1; [ "$RC" -eq 0 ] && hastag "$d" && grep -q "independent-review digests: not applicable" <<<"$OUT" && V_T4=0
    # T5: same consumer layout, but the project root carries a digest pack and no seam
    d="$W/t5.$2"; mkrepo "$d" none "$src"; mkdir -p "$d/scripts/gates"; printf '# pack\n' >"$d/scripts/gates/covenant_reviewed_digests.tsv"
    ( cd "$d" && git add -A && git commit -qm pack )
    run_in "$d" "$c/scripts/release_tag.sh"
    V_T5=1; [ "$RC" -eq 1 ] && ! hastag "$d" && V_T5=0
    # T6: a committed rule change, reverted in the working tree only (staged), must not be tagged
    d="$W/t6.$2"; mkrepo "$d" pass "$src"; printf 'rule v1\n' >"$d/rule.md"; ( cd "$d" && git add rule.md && git commit -qm v1 )
    printf 'rule v2 (unreviewed)\n' >"$d/rule.md"; ( cd "$d" && git commit -qam v2 && git checkout -q HEAD~1 -- rule.md )
    run_in "$d" "$d/scripts/release_tag.sh"
    V_T6=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "the working tree differs from HEAD" <<<"$OUT" \
        && ! grep -q "stub seam" <<<"$OUT" && V_T6=0
    # T7: an untracked file
    d="$W/t7.$2"; mkrepo "$d" pass "$src"; printf 'x\n' >"$d/untracked.md"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T7=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "the working tree differs from HEAD" <<<"$OUT" && V_T7=0
    # T8: consumer root with a digest pack and a passing seam that checks it received the consumer's root
    d="$W/t8.$2"; mkrepo "$d" pass "$src"; mkdir -p "$d/scripts/gates"; printf '# pack\n' >"$d/scripts/gates/covenant_reviewed_digests.tsv"
    ( cd "$d" && git add -A && git commit -qm pack )
    run_in "$d" "$c/scripts/release_tag.sh"
    V_T8=1; [ "$RC" -eq 0 ] && hastag "$d" && grep -q "independent-review digests: ok" <<<"$OUT" && V_T8=0
    # T9: the seam moves HEAD while it runs; the tag must name the checked commit, not the new HEAD
    d="$W/t9.$2"; mkrepo "$d" move "$src"; local c9; c9="$(cd "$d" && git rev-parse HEAD)"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T9=1; [ "$RC" -eq 0 ] && [ "$(tagpeel "$d")" = "$c9" ] && [ "$(cd "$d" && git rev-parse HEAD)" != "$c9" ] && V_T9=0
    # T9a/T9b/T9c: the reviewed text put back in the working tree, hidden from git status
    local v
    for v in assume:V_T9A skip:V_T9B replace:V_T9C; do
        d="$W/t9${v%%:*}.$2"; mkrepo "$d" pass "$src"; hidden_revert "$d" "${v%%:*}"; run_in "$d" "$d/scripts/release_tag.sh"
        eval "${v#*:}=1"; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "the seam refused" <<<"$OUT" && eval "${v#*:}=0"
    done
    # T10: the seam writes unreviewed text into the working tree while it runs (HEAD unchanged)
    d="$W/t10.$2"; mkrepo "$d" edit "$src"; printf 'rule v1\n' >"$d/rule.md"; ( cd "$d" && git add rule.md && git commit -qm v1 )
    local c10; c10="$(cd "$d" && git rev-parse HEAD)"; run_in "$d" "$d/scripts/release_tag.sh"
    V_T10=1; [ "$RC" -eq 0 ] && [ "$(tagpeel "$d")" = "$c10" ] \
        && [ "$(cd "$d" && git show refs/tags/fixture-1.0.0:rule.md)" = "rule v1" ] && V_T10=0
    # T12: consumer root, digest pack committed but hidden in the working tree (skip-worktree, file removed), no seam
    d="$W/t12.$2"; mkrepo "$d" none "$src"; mkdir -p "$d/scripts/gates"; printf '# pack\n' >"$d/scripts/gates/covenant_reviewed_digests.tsv"
    ( cd "$d" && git add -A && git commit -qm pack && git update-index --skip-worktree scripts/gates/covenant_reviewed_digests.tsv \
        && rm -f scripts/gates/covenant_reviewed_digests.tsv )
    run_in "$d" "$c/scripts/release_tag.sh"
    V_T12=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "require_independent_digests.sh missing" <<<"$OUT" && V_T12=0
    # T13: an unreviewed commit, and an exclusions file (the engine's TSV shape) that would skip rule.md
    d="$W/t13.$2"; mkrepo "$d" pass "$src"; printf 'rule v2 (unreviewed)\n' >"$d/rule.md"; ( cd "$d" && git add rule.md && git commit -qm v2 )
    printf 'rule.md\tgenerated-code\tfixture\n' >"$W/excl.$2.tsv"
    OUT="$(cd "$d" && COVENANT_PROPAGATION_EXCLUSIONS="$W/excl.$2.tsv" bash "$d/scripts/release_tag.sh" 1.0.0 2>&1)"; RC=$?
    V_T13=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "the seam refused" <<<"$OUT" && V_T13=0
    # T13b: an unreviewed commit, and a carrier list naming only a clean file
    d="$W/t13b.$2"; mkrepo "$d" pass "$src"; printf 'clean\n' >"$d/clean.md"; printf 'rule v2 (unreviewed)\n' >"$d/rule.md"
    ( cd "$d" && git add -A && git commit -qm v2 ); printf '%s\n' "$(cd -P "$d" && pwd)/clean.md" >"$W/carriers.$2"
    OUT="$(cd "$d" && COVENANT_PROPAGATION_CARRIERS="$W/carriers.$2" bash "$d/scripts/release_tag.sh" 1.0.0 2>&1)"; RC=$?
    V_T13B=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "the seam refused" <<<"$OUT" && V_T13B=0
    # T14 (round-1 review of the structural replacement, reviewer mutant RT): an object of the checked commit does not
    # hash to its id, so the helper cannot run (exit 2): no tag, "could not run"
    d="$W/t14.$2"; mkrepo "$d" pass "$src"; printf 'rule v1\n' >"$d/rule.md"; ( cd "$d" && git add rule.md && git commit -qm v1 )
    local bo; bo="$(cd "$d" && git rev-parse HEAD:rule.md)"
    python3 -I - "$d/.git/objects/${bo:0:2}/${bo:2}" <<'PY2'
import os, sys, zlib
p = sys.argv[1]; data = b"rule v9\n"
os.chmod(p, 0o644); open(p, "wb").write(zlib.compress(b"blob %d\0" % len(data) + data))
PY2
    run_in "$d" "$d/scripts/release_tag.sh"
    V_T14=1; [ "$RC" -eq 1 ] && ! hastag "$d" && grep -q "the seam could not run on an export" <<<"$OUT" && V_T14=0
    # T15 (finding F2): a gitlink with no local store and a committed link to a host file: the helper's NOTE lines
    # reach the operator, and the tag is created (the stub seam passes)
    d="$W/t15.$2"; mkrepo "$d" pass "$src"; printf 'host\n' >"$W/host15.$2.txt"; ln -s "$W/host15.$2.txt" "$d/hostlink"; mkdir -p "$d/sub"
    ( cd "$d" && git add hostlink && git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),sub" && git commit -qm "gitlink and link" )
    run_in "$d" "$d/scripts/release_tag.sh"
    V_T15=1; [ "$RC" -eq 0 ] && hastag "$d" && grep -q "seam_on_commit: NOTE SUBMODULE-NOT-EXPORTED sub" <<<"$OUT" \
        && grep -q "seam_on_commit: NOTE SYMLINK-NEUTRALISED hostlink" <<<"$OUT" && V_T15=0
}

[ -f "$SRC" ] || { echo "FAIL the script under test is missing: $SRC"; exit 1; }
cases "$SRC" base
[ "$V_T1" -eq 0 ] && ok "T1 canonical repository, seam passes: tag created, 'ok' printed" || bad "T1 canonical repository, seam passes"
[ "$V_T2" -eq 0 ] && ok "T2 canonical repository, seam missing: refused, no tag" || bad "T2 canonical repository, seam missing"
[ "$V_T3" -eq 0 ] && ok "T3 canonical repository, seam refuses: refused, no tag" || bad "T3 canonical repository, seam refuses"
[ "$V_T4" -eq 0 ] && ok "T4 consumer root without pack or engine: 'not applicable', tag created" || bad "T4 consumer root without pack or engine"
[ "$V_T5" -eq 0 ] && ok "T5 consumer root with a pack and no seam: refused, no tag" || bad "T5 consumer root with a pack and no seam"
[ "$V_T6" -eq 0 ] && ok "T6 committed change reverted in the working tree only: refused before the seam, no tag" || bad "T6 committed change reverted in the working tree only"
[ "$V_T7" -eq 0 ] && ok "T7 untracked file in the working tree: refused, no tag" || bad "T7 untracked file in the working tree"
[ "$V_T8" -eq 0 ] && ok "T8 consumer root with a pack and a seam: the seam got the consumer's root, tag created" || bad "T8 consumer root with a pack and a seam"
[ "$V_T9" -eq 0 ] && ok "T9 the seam moved HEAD: the tag names the checked commit" || bad "T9 the seam moved HEAD"
[ "$V_T9A" -eq 0 ] && ok "T9a reviewed text hidden by assume-unchanged: the seam refused the commit, no tag" || bad "T9a assume-unchanged bypass"
[ "$V_T9B" -eq 0 ] && ok "T9b reviewed text hidden by skip-worktree: the seam refused the commit, no tag" || bad "T9b skip-worktree bypass"
[ "$V_T9C" -eq 0 ] && ok "T9c reviewed text behind a replace ref: the seam refused the commit, no tag" || bad "T9c replace-ref bypass"
[ "$V_T10" -eq 0 ] && ok "T10 the seam wrote the working tree: the tag names the checked, reviewed commit" || bad "T10 working tree written during the seam"
[ "$V_T12" -eq 0 ] && ok "T12 pack hidden in the working tree: applicability read from the commit, refused" || bad "T12 pack hidden in the working tree"
[ "$V_T13" -eq 0 ] && ok "T13 caller exclusions file: the seam ran with a cleared environment, refused" || bad "T13 caller exclusions file"
[ "$V_T13B" -eq 0 ] && ok "T13b caller carrier list: the seam ran with a cleared environment, refused" || bad "T13b caller carrier list"
[ "$V_T14" -eq 0 ] && ok "T14 an object does not hash to its id: could not run, no tag" || bad "T14 could-not-run case"
[ "$V_T15" -eq 0 ] && ok "T15 NOTE lines (submodule not exported, link neutralised) reach the operator" || bad "T15 NOTE lines"

mutant() { # name old new case-var
    local m="$W/release_tag.$1.sh"
    python3 -I - "$SRC" "$m" "$2" "$3" <<'PY' || { bad "$1 (plant did not apply)"; return; }
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
if t.count(old) != 1:
    sys.exit(1)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    cases "$m" "$1"
    local v; eval "v=\$$4"
    if [ "$v" -ne 0 ]; then ok "$1 (killed by ${4#V_})"; else bad "$1 (survived: ${4#V_} still passes)"; fi
}
mutant M1-CANON-NEVER-MATCHES '--canon "$canon" 2>&1)" || prc=$?' '--canon / 2>&1)" || prc=$?' V_T2
mutant M1b-CANON-ALWAYS-MATCHES '--canon "$canon" 2>&1)" || prc=$?' '--canon "$proot" 2>&1)" || prc=$?' V_T4
mutant M2-SEAM-REFUSAL-IGNORED '|| src=$?' '|| true' V_T3
mutant M3-CLEAN-TREE-CHECK-REMOVED 'if [ -n "$(git status --porcelain --untracked-files=all)" ]; then' 'if false; then' V_T6
mutant M4-SEAM-ON-WORKING-TREE 'src=0; sout="$(bash "$helper" --repo "$proot" --commit "$checked" --canon "$canon" 2>&1)" || src=$?' \
    'src=0; sout="$(bash "$proot/scripts/release/lib/require_independent_digests.sh" --root "$proot" 2>&1)" || src=$?' V_T9A
mutant M5-TAG-ON-HEAD 'git tag -a "$tag" -m "Release $tag" "$checked"' 'git tag -a "$tag" -m "Release $tag" HEAD' V_T9
mutant M6-APPLICABILITY-FROM-WORKING-TREE 'case "$prc" in' \
    '[ -e "$proot/scripts/gates/covenant_reviewed_digests.tsv" ] || [ "$proot" = "$canon" ] || prc=3
case "$prc" in' V_T12
mutant M7-HELPER-REFUSAL-READ-AS-PASS '       0) printf '"'"'independent-review digests: ok' '       0|1) printf '"'"'independent-review digests: ok' V_T9B
# the round-1 reviewer's surviving mutant RT, adopted verbatim (§11.4.276(D)): the helper's "could not run" read as a pass
mutant RT-COULD-NOT-RUN-READ-AS-PASS '       0) printf '"'"'independent-review digests: ok' '       0|2) printf '"'"'independent-review digests: ok' V_T14
mutant M8-NOTE-LINES-DROPPED 'printf '"'"'%s\n'"'"' "$sout" | grep -E '"'"'^seam_on_commit: NOTE '"'"' >&2 || true' 'true' V_T15

echo "test_release_tag_digest_seam: ${pass} pass, ${fail} fail"
[ "$fail" -eq 0 ]
