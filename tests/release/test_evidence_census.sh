#!/usr/bin/env bash
# tests/release/test_evidence_census.sh - the evidence read census and its control needles (pass 1a, design note rev 5 sections 1 and 6.4).
#
# Class (section 11.4.289(C)): unit test of an instrument. Every case drives the real wrapper
# scripts/release/lib/evidence_census.sh through its real invocation path under `env -i` with a scratch HOME.
# Part 1: the control needles (positive, negative, set coverage) pass; a missing needle set or a false expectation makes the
#         census exit 2 (blind) and print no rows.
# Part 2: the census output equals the frozen artefact tests/release/evidence_read_census.tsv; the git-add class counts are
#         release_all.sh 4, land_vehicle.sh 1, every other scanned file 0.
# Part 3: the allowlist checks (vocabulary, duplicate, stale, count, note) each refuse a defective list.
# Part 4: paired mutants of the instrument (EVC_MUTATE, one at a time, sequential, nice 15, stdin /dev/null): each must be
#         caught by the needles or by the allowlist defect checks. Prints "RESULT: pass=N fail=M" and "MUTANTS: killed=K survived=S".
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
CEN="$ROOT/scripts/release/lib/evidence_census.sh"
FROZEN="$HERE/evidence_read_census.tsv"; ALLOW="$HERE/evidence_raw_read_allowlist.tsv"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
W="$(mktemp -d "${TMPDIR:-/tmp}/evc_test.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
mkdir -p "$W/home"
# run the wrapper hermetically: evc [VAR=val ...] -- args...
evc() { local envs=() a; while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do envs+=("$1"); shift; done; shift
        env -i PATH=/usr/bin:/bin HOME="$W/home" "${envs[@]}" nice -n 15 bash "$CEN" "$@" </dev/null; }

# ---- part 1: needles
out="$(evc -- --root "$ROOT" --mode needles 2>"$W/e1")"; rc=$?
[ "$rc" = 0 ] && [ "$out" = "NEEDLES-OK" ] && ok "needles: every control needle behaves as declared (rc 0)" || bad "needles: rc=$rc out='$out' err=$(head -3 "$W/e1")"
mkdir -p "$W/empty"
out="$(evc -- --root "$ROOT" --needles "$W/empty" 2>"$W/e2")"; rc=$?
[ "$rc" = 2 ] && [ -z "$out" ] && grep -q BLIND "$W/e2" && ok "blind: an empty needle directory exits 2 and prints no rows" || bad "blind: rc=$rc out='$out'"
# a needle whose expectation is false (positive needle expecting FAIL on a harmless line) must make the census blind
mkdir -p "$W/falseneedle"; cp "$HERE/fixtures/evidence_census/evidence_census_needle.sh" "$HERE/fixtures/evidence_census/evidence_census_needle.py" "$W/falseneedle/"
printf '#@needle ZZ-false expect=FAIL\necho harmless\n' >>"$W/falseneedle/evidence_census_needle.sh"
out="$(evc -- --root "$ROOT" --needles "$W/falseneedle" 2>"$W/e3")"; rc=$?
[ "$rc" = 2 ] && [ -z "$out" ] && ok "blind: a needle with a false expectation exits 2 and prints no rows" || bad "blind(false needle): rc=$rc"
# a needle set that lacks the positive coverage of one token must be blind (set coverage)
mkdir -p "$W/nocov"; grep -v 'RUN_START_HEAD' "$HERE/fixtures/evidence_census/evidence_census_needle.sh" >"$W/nocov/evidence_census_needle.sh"; cp "$HERE/fixtures/evidence_census/evidence_census_needle.py" "$W/nocov/"
out="$(evc -- --root "$ROOT" --needles "$W/nocov" 2>"$W/e4")"; rc=$?
[ "$rc" = 2 ] && grep -q 'RUN_START_HEAD' "$W/e4" && ok "blind: a needle set without a RUN_START_HEAD positive needle exits 2 naming the token" || bad "blind(set coverage): rc=$rc"
# a fabricated token is not matched, and a fabricated census root has nothing to scan (blind, not clean)
mkdir -p "$W/emptyroot/scripts/release" "$W/emptyroot/tests/release"
out="$(evc -- --root "$W/emptyroot" --needles "$HERE" --allowlist /dev/null 2>"$W/e5")"; rc=$?
[ "$rc" = 2 ] && ok "blind: a root with no scanned files exits 2 (a zero is not read as clean)" || bad "blind(empty root): rc=$rc"

# ---- part 2: the frozen census and the git-add counts
evc -- --root "$ROOT" >"$W/census.tsv" 2>"$W/e6"; rc=$?
[ "$rc" = 0 ] && cmp -s "$W/census.tsv" "$FROZEN" && ok "census: the output equals the frozen tests/release/evidence_read_census.tsv ($(wc -l <"$FROZEN") rows)" || bad "census: rc=$rc diff=$(diff "$W/census.tsv" "$FROZEN" | head -4)"
nfail=$(awk -F'\t' '$3=="FAIL"' "$FROZEN" | wc -l); nallow=$(awk -F'\t' '$3=="allow"' "$FROZEN" | wc -l)
[ "$nfail" = 83 ] && [ "$nallow" = 67 ] && ok "census: 67 allow rows and 83 FAIL rows (69 on base + 14 from the PR 133 topology-gaps functions, owed to the pass-1b rewire) (the FAIL rows are all release_all.sh, frozen as the expected red of pass 1b)" || bad "census: fail=$nfail allow=$nallow"
[ "$(awk -F'\t' '$3=="FAIL" && $1!="scripts/release/release_all.sh"' "$FROZEN" | wc -l)" = 0 ] && ok "census: no FAIL row outside release_all.sh" || bad "census: FAIL row outside release_all.sh"
evc -- --root "$ROOT" --mode counts >"$W/counts" 2>&1; rc=$?
ra=$(awk -F'\t' '$1=="scripts/release/release_all.sh"{print $2}' "$W/counts"); lv=$(awk -F'\t' '$1=="scripts/release/land_vehicle.sh"{print $2}' "$W/counts")
other=$(awk -F'\t' '$1!="scripts/release/release_all.sh" && $1!="scripts/release/land_vehicle.sh"{s+=$2}END{print s+0}' "$W/counts")
[ "$rc" = 0 ] && [ "$ra" = 4 ] && [ "$lv" = 1 ] && [ "$other" = 0 ] && ok "counts: git add -A class statements release_all.sh=4 land_vehicle.sh=1 others=0" || bad "counts: rc=$rc ra=$ra lv=$lv other=$other"
npy=$(awk -F'\t' '$1 ~ /\.py$/' "$W/counts" | wc -l)
[ "$npy" -ge 1 ] && ok "counts: Python files are counted too (not skipped): $npy .py files listed" || bad "counts: no .py file listed (Python files skipped)"
# only TRACKED files are scanned (git ls-files), never whatever a directory walk finds
untracked_ok() { # prints 0 when the scratch census ignores the untracked file and reads the tracked one
    local r="$W/tr"; rm -rf "${r:?}" 2>/dev/null; mkdir -p "$r/scripts/release/lib" "$r/tests/release"
    ( cd "$r" && git init -q . && for f in scripts/release/lib/evidence.sh scripts/release/lib/evidence_census.sh scripts/release/lib/evidence_census.py; do : >"$f"; done
      printf 'x="$RETEST_EVIDENCE"\n' >scripts/release/a.sh; printf 'y="$QA_EVIDENCE"\n' >scripts/release/b_untracked.sh
      git add scripts/release/a.sh scripts/release/lib >/dev/null 2>&1 )
    local o; o="$(evc ${1:+EVC_MUTATE="$1"} -- --root "$r" --needles "$HERE/fixtures/evidence_census" --allowlist /dev/null 2>/dev/null)"
    if printf '%s\n' "$o" | grep -q 'a.sh' && ! printf '%s\n' "$o" | grep -q 'b_untracked'; then echo 0; else echo 1; fi
}
r="$(untracked_ok)"; [ "$r" = 0 ] && ok "census: an untracked file under scripts/release is not scanned, a tracked one is" || bad "census: tracked-only rule rc=$r"
# the allowlist is consistent with the census
evc -- --root "$ROOT" --mode check >/dev/null 2>"$W/e7"; rc=$?
[ "$rc" = 0 ] && ok "allowlist: consistent with the census (check mode rc 0)" || bad "allowlist check rc=$rc $(head -3 "$W/e7")"

# ---- part 3: allowlist defects (each must be refused: check mode rc 1)
defect_rc() { # name -> writes $W/al.tsv from the real list with one defect, prints the check rc
    local mode="$1" mut="${2:-}"
    case "$mode" in
        dup)    { cat "$ALLOW"; grep -v '^#' "$ALLOW" | head -1; } >"$W/al.tsv" ;;
        reason) awk -F'\t' -v OFS='\t' '!/^#/ && !d {$6="made-up-reason"; d=1} {print}' "$ALLOW" >"$W/al.tsv" ;;
        kind)   awk -F'\t' -v OFS='\t' '!/^#/ && !d {$5="call"; d=1} {print}' "$ALLOW" >"$W/al.tsv" ;;
        count)  awk -F'\t' -v OFS='\t' '!/^#/ && !d {$4=$4+1; d=1} {print}' "$ALLOW" >"$W/al.tsv" ;;
        stale)  { cat "$ALLOW"; printf 'scripts/release/derive_release_facts.sh\t<main>\t%064d\t1\tread\tdisplay-only\t\n' 0; } >"$W/al.tsv" ;;
        note)   awk -F'\t' -v OFS='\t' '!/^#/ && $5=="not-evidence" && !d {$7=""; d=1} {print}' "$ALLOW" >"$W/al.tsv" ;;
    esac
    evc ${mut:+EVC_MUTATE="$mut"} -- --root "$ROOT" --allowlist "$W/al.tsv" --mode check >/dev/null 2>&1; echo $?
}
for d in dup reason kind count stale note; do
    r="$(defect_rc $d)"; [ "$r" = 1 ] && ok "allowlist defect '$d' is refused (check rc 1)" || bad "allowlist defect '$d' rc=$r (want 1)"
done

# ---- part 4: paired mutants of the instrument (sharded sequential runner)
killed=0; survived=0; slist=""
needle_mutants="comment-anywhere message-any-context msg-all-tokens call-anywhere-off rel-allow-heredoc rel-allow-nested showtail-allow-pipe drop-tagopt heredoc-all-excluded-off py-no-brace-normalise drop-cat-file drop-verify-tag drop-describe drop-show drop-for-each-ref drop-ls-remote drop-show-ref drop-refs/tags drop-^{commit} add-drop-add-all add-drop-commit-a add-drop-rm-r add-drop-add-dir add-keep-message-values add-heredoc-off add-py-skip guard-any-previous arms-allow-missing arms-star-without-die placement-any-function module-allow-any-caller module-no-outcome-check call-redirect-allowed drop-tagbare drop-name-rev guard-allow-or"
for m in $needle_mutants; do
    evc EVC_MUTATE="$m" -- --root "$ROOT" --mode needles >/dev/null 2>&1; rc=$?
    if [ "$rc" = 2 ]; then killed=$((killed+1)); ok "mutant $m killed by the control needles (rc 2)"; else survived=$((survived+1)); slist="$slist $m"; bad "mutant $m SURVIVED the needles (rc $rc)"; fi
done
r="$(untracked_ok find-instead-of-git)"
if [ "$r" != 0 ]; then killed=$((killed+1)); ok "mutant find-instead-of-git killed by the tracked-only check"; else survived=$((survived+1)); slist="$slist find-instead-of-git"; bad "mutant find-instead-of-git SURVIVED the tracked-only check"; fi
for pair in "allow-no-dup-check:dup" "allow-any-reason:reason" "allow-no-count-check:count"; do
    m="${pair%%:*}"; d="${pair##*:}"; r="$(defect_rc "$d" "$m")"
    if [ "$r" != 1 ]; then killed=$((killed+1)); ok "mutant $m killed by the '$d' allowlist defect check (rc $r, want != 1)"; else survived=$((survived+1)); slist="$slist $m"; bad "mutant $m SURVIVED the '$d' defect check"; fi
done
echo "MUTANTS: killed=$killed survived=$survived${slist:+ survivors:$slist}"
echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
