#!/usr/bin/env bash
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
# pre_review_checklist.sh — mechanical pre-review gate over a git range (REVIEW_PROTOCOL v2, A1).
#
# Purpose
#   An author runs this BEFORE requesting any independent review, so the reviewer's round is
#   not spent on mechanics. It proves only the mechanical properties below; it is not a review.
# Usage
#   scripts/review/pre_review_checklist.sh --base REF [--head REF] [--repo DIR] [--key KEY]
#       [--placeholder-re ERE] [--manifest FILE] [--no-needle] [--help]
#   head defaults to HEAD, repo to the current directory, key to CON.
# Checks (ids)
#   a-email      every commit in base..head has a non-empty author email
#   b-trailer    each non-merge commit: the last paragraph is a trailer block preceded by a blank
#                line; exactly one Roadmap-Item whose value matches ^KEY-NNN or the placeholder
#                pattern (the same two regexps as scripts/release/land_vehicle.sh); that line is
#                directly followed by Co-Authored-By (no blank line between)
#   c-unfiled    no upper-case unfiled-placeholder word (spelled in capitals) in added lines or commit messages
#   d-docrev     changed docs/**/*.md: header presence is delegated BY REFERENCE to
#                scripts/testing/doc_header_scaffold.py --check; the Revision at head must be
#                greater than at base when base had one (bold or table form)
#   e-userpath   no /home/<U>, /Users/<U> or HOME value in added lines or messages (U from id -un at
#                run time; findings print <U>/<HOME>, never the value)
#   f-conflict   no merge-conflict markers in added lines
#   g-manifest   with --manifest FILE: changed paths matched by no manifest line (bash glob, '*'
#                crosses '/', trailing '/' = directory prefix, '#' comments) FAIL
# Outputs (stdout, machine-readable)
#   CHECK <id> PASS|FAIL|BLIND ; FAIL <id> <where> <reason> ; BLIND <id> <reason> ; VERDICT: PASS|FAIL|BLIND
# Exit: 0 PASS, 1 FAIL, 2 BLIND (cannot determine; also usage errors). BLIND wins over FAIL.
# Control needle: before the real run a throwaway repo (mktemp -d, removed with safe_rm_rf) gets a
#   known-good commit and one known-bad commit per check; every check must PASS on good and FAIL on
#   bad, otherwise the instrument is blind and the run is BLIND. --no-needle skips it (tests only).
# Side effects: temp dirs only. Dependencies: bash 4, git, awk, python3 (check d only).
# Docs: docs/scripts/pre_review_checklist.md ; tests: tests/review/test_pre_review_checklist.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CONSTITUTION_ROOT="$(cd "$HERE/../.." && pwd -P)"
# shellcheck source=../lib/safe_rm.sh
. "$CONSTITUTION_ROOT/scripts/lib/safe_rm.sh"
SCAFFOLD="$CONSTITUTION_ROOT/scripts/testing/doc_header_scaffold.py"
SCAFFOLD_EX="$CONSTITUTION_ROOT/scripts/testing/doc_header_scaffold_exemptions.tsv"

BASE=""; HEAD_REF=HEAD; REPO=.; KEY=CON; PLACEHOLDER_RE=""; MANIFEST=""; NEEDLE=1
usage() { sed -n '2,40p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE=${2:-}; shift 2 || exit 2;;
    --head) HEAD_REF=${2:-}; shift 2 || exit 2;;
    --repo) REPO=${2:-}; shift 2 || exit 2;;
    --key) KEY=${2:-}; shift 2 || exit 2;;
    --placeholder-re) PLACEHOLDER_RE=${2:-}; shift 2 || exit 2;;
    --manifest) MANIFEST=${2:-}; shift 2 || exit 2;;
    --no-needle) NEEDLE=0; shift;;
    -h|--help) usage; exit 0;;
    *) echo "BLIND usage unknown argument: $1"; echo "VERDICT: BLIND"; exit 2;;
  esac
done
blind_exit() { echo "BLIND setup $1"; echo "VERDICT: BLIND"; exit 2; }
[ -n "$BASE" ] || blind_exit "--base is required"
[[ "$KEY" =~ ^[A-Z][A-Z0-9]*$ ]] || blind_exit "--key must match ^[A-Z][A-Z0-9]*\$"
# the same two regexps as scripts/release/land_vehicle.sh (ID_RE and the default PLACEHOLDER_RE)
ID_RE="^${KEY}-(00[1-9]|0[1-9][0-9]|[1-9][0-9]{2,})\$"
PLACEHOLDER_RE=${PLACEHOLDER_RE:-"^(${KEY}-050|${KEY}-PENDING-[A-Za-z0-9._-]*|<TO-BE-MINTED[^>]*>)\$"}

TMPBASE=$(mktemp -d "${TMPDIR:-/tmp}/prechk.XXXXXX") || blind_exit "mktemp failed"
cleanup() { [ -n "${TMPBASE:-}" ] && SAFE_RM_ALLOWED_ROOTS="${TMPDIR:-/tmp}" safe_rm_rf "$TMPBASE" >/dev/null 2>&1; }
trap cleanup EXIT

# marker words are assembled so this file and its tests never contain them literally
UNF="UNFI""LED"
M_OPEN="<<<""<<<<"; M_CLOSE=">>>"">>>>"; M_MID="==""====="
RCS=""   # per-check detail lines of the check in progress

# prepare <repo> <base> <head>: sets G (git cmd prefix), MB, COMMITS file, ADDED file (file\tline\ttext)
prepare() {
  local repo=$1 base=$2 head=$3 w=$4
  G=(git -C "$repo" -c core.quotepath=off)
  "${G[@]}" rev-parse --git-dir >/dev/null 2>&1 || { PREP_ERR="not a git repository: $repo"; return 1; }
  "${G[@]}" rev-parse --verify -q "$base^{commit}" >/dev/null || { PREP_ERR="cannot resolve base ref"; return 1; }
  "${G[@]}" rev-parse --verify -q "$head^{commit}" >/dev/null || { PREP_ERR="cannot resolve head ref"; return 1; }
  MB=$("${G[@]}" merge-base "$base" "$head" 2>/dev/null) || { PREP_ERR="no merge base for the range"; return 1; }
  "${G[@]}" rev-list --reverse "$base..$head" >"$w/commits" 2>/dev/null || { PREP_ERR="rev-list failed"; return 1; }
  [ -s "$w/commits" ] || { PREP_ERR="empty range base..head: nothing measured"; return 1; }
  "${G[@]}" diff --no-ext-diff --no-renames -U0 "$MB" "$head" >"$w/diff" 2>/dev/null || { PREP_ERR="git diff failed"; return 1; }
  "${G[@]}" diff --no-ext-diff --no-renames --name-status -z "$MB" "$head" >"$w/names" 2>/dev/null || { PREP_ERR="git diff --name-status failed"; return 1; }
  awk '/^\+\+\+ /{f=substr($0,7); if($0=="+++ /dev/null")f=""; next}
       /^--- /{next}
       /^@@/{ if(match($0,/\+[0-9]+/)){ln=substr($0,RSTART+1,RLENGTH-1)+0} next}
       /^\+/{ if(f!=""){ printf "%s\t%d\t%s\n", f, ln, substr($0,2) } ln++ }' "$w/diff" >"$w/added"
  # +++ lines carry "b/<path>" — strip the prefix
  sed -i 's#^b/##' "$w/added"
  : >"$w/msgs"
  local c
  while read -r c; do
    "${G[@]}" log -1 --format=%B "$c" | awk -v c="$c" '{printf "%s\t%d\t%s\n", c, NR, $0}' >>"$w/msgs"
  done <"$w/commits"
  return 0
}

# ---- checks: each prints detail lines "where<TAB>reason" to stdout; returns 0 ok, 2 blind -----
chk_a() { local w=$1 c e
  while read -r c; do
    e=$("${G[@]}" log -1 --format=%ae "$c") || { echo "blind: git log failed"; return 2; }
    [ -n "$e" ] || printf '%s\t%s\n' "${c:0:12}" "author email is empty"
  done <"$w/commits"; return 0; }

chk_b() { local w=$1 c msg np last
  while read -r c; do
    np=$("${G[@]}" log -1 --format=%P "$c") || { echo "blind: git log failed"; return 2; }
    case "$np" in *" "*) continue;; esac   # merge commits carry no trailer block
    msg=$("${G[@]}" log -1 --format=%B "$c") || { echo "blind: git log failed"; return 2; }
    printf '%s\n' "$msg" | awk -v c="${c:0:12}" -v idre="$ID_RE" -v phre="$PLACEHOLDER_RE" '
      { sub(/[ \t\r]+$/,""); L[NR]=$0 }
      END{ n=NR; while(n>0 && L[n]=="") n--
        if(n==0){ printf "%s\tempty commit message\n",c; exit }
        s=n; while(s>1 && L[s-1]!="") s--
        if(s==1){ printf "%s\tno blank line before the trailer block (message is one paragraph)\n",c; exit }
        ri=0; ridx=0
        for(i=s;i<=n;i++){ if(L[i] !~ /^[A-Za-z][A-Za-z0-9-]*: /){ printf "%s\tlast paragraph is not a pure trailer block (line: %s)\n",c,L[i]; exit }
          if(tolower(L[i]) ~ /^roadmap-item:/){ ri++; ridx=i } }
        if(ri!=1){ printf "%s\texpected exactly one Roadmap-Item trailer in the last paragraph, found %d\n",c,ri; exit }
        v=L[ridx]; sub(/^[^:]*:[ ]*/,"",v)
        if(v !~ idre && v !~ phre){ printf "%s\tRoadmap-Item value %s matches neither the id nor the placeholder pattern\n",c,v; exit }
        if(ridx==n || L[ridx+1] !~ /^Co-Authored-By: /){ printf "%s\tRoadmap-Item is not directly followed by Co-Authored-By\n",c; exit } }'
  done <"$w/commits"; return 0; }

chk_c() { local w=$1
  awk -F'\t' -v u="$UNF" '{ t=$0; sub(/^[^\t]*\t[^\t]*\t/,"",t); if(index(t,u)) printf "%s:%s\tunfiled placeholder word\n",substr($1,1,40),$2 }' "$w/added" "$w/msgs"; return 0; }

chk_e() { local w=$1 u h
  u=${USER:-}; [ -n "$u" ] || u=$(id -un 2>/dev/null) || { echo "blind: cannot determine local username"; return 2; }
  [ -n "$u" ] || { echo "blind: empty local username"; return 2; }
  h=${HOME:-}
  awk -F'\t' -v u="$u" -v h="$h" '
    function hit(t,  p,rest,ch,i){ for(i=1;i<=3;i++){ p = (i==1?"/home/":(i==2?"/Users/":"")) u; if(i==3){ if(length(h)<2) continue; p=h }
        pos=index(t,p); while(pos>0){ rest=substr(t,pos+length(p),1); if(rest=="" || rest !~ /[A-Za-z0-9_.-]/) return (i==3?"<HOME>":"<U>"); t=substr(t,pos+1); pos=index(t,p) } } return "" }
    { t=$0; sub(/^[^\t]*\t[^\t]*\t/,"",t); r=hit(t); if(r!="") printf "%s:%s\tlocal path containing %s\n",substr($1,1,40),$2,r }' "$w/added" "$w/msgs"; return 0; }

chk_f() { local w=$1
  awk -F'\t' -v o="$M_OPEN" -v c="$M_CLOSE" -v m="$M_MID" '
    { t=$0; sub(/^[^\t]*\t[^\t]*\t/,"",t); f=$1
      if(substr(t,1,7)==o && (length(t)==7||substr(t,8,1)==" ")){ ang[f]=1; if(!(f in a1)) a1[f]=$2 }
      else if(substr(t,1,7)==c && (length(t)==7||substr(t,8,1)==" ")){ ang[f]=1; if(!(f in a1)) a1[f]=$2 }
      else if(t==m){ mid[f]=$2 } }
    END{ for(f in ang) printf "%s:%s\tconflict marker\n",f,a1[f]; for(f in mid) if(f in ang) printf "%s:%s\tconflict separator\n",f,mid[f] }' "$w/added"; return 0; }

rev_of() { # rev_of <text on stdin>: first Revision value in bold or table form
  awk '/^\*\*Revision:\*\*[ ]*[0-9]+/{ s=$0; sub(/^\*\*Revision:\*\*[ ]*/,"",s); sub(/[^0-9].*/,"",s); print s; exit }
       /^\|[ ]*Revision[ ]*\|[ ]*[0-9]+/{ s=$0; sub(/^\|[ ]*Revision[ ]*\|[ ]*/,"",s); sub(/[^0-9].*/,"",s); print s; exit }'; }

chk_d() { local w=$1 head=$2 st path n=0 root="$w/docroot" br hr
  mkdir -p "$root/docs" || { echo "blind: mkdir failed"; return 2; }
  : >"$w/exempt.tsv"
  while IFS= read -r -d '' st && IFS= read -r -d '' path; do
    case "$st" in D*) continue;; esac
    case "$path" in docs/*.md) ;; *) continue;; esac
    mkdir -p "$root/$(dirname "$path")" && "${G[@]}" show "$head:$path" >"$root/$path" 2>/dev/null || { echo "blind: cannot read $path at head"; return 2; }
    n=$((n+1))
    [ -f "$SCAFFOLD_EX" ] && awk -F'\t' -v p="$path" '$1==p' "$SCAFFOLD_EX" >>"$w/exempt.tsv"
    case "$st" in M*)
      br=$("${G[@]}" show "$MB:$path" 2>/dev/null | rev_of); hr=$(rev_of <"$root/$path")
      if [ -n "$br" ] && [ -n "$hr" ] && [ "$hr" -le "$br" ]; then printf '%s\trevision not bumped (base %s, head %s)\n' "$path" "$br" "$hr"; fi;;
    esac
  done <"$w/names"
  [ "$n" -gt 0 ] || return 0
  command -v python3 >/dev/null 2>&1 && [ -f "$SCAFFOLD" ] || { echo "blind: python3 or doc_header_scaffold.py missing, changed docs unchecked"; return 2; }
  local out rc=0
  out=$(python3 -I "$SCAFFOLD" --check --root "$root" --exemptions "$w/exempt.tsv" 2>&1) || rc=$?
  case $rc in
    0) ;;
    1|3) printf '%s\n' "$out" | awk -F'\t' '$2 ~ /^docs\// && $1 !~ /^(OK|SUMMARY|VERDICT)/ {printf "%s\theader: %s\n",$2,$1}' ;;
    *) echo "blind: doc_header_scaffold exit $rc"; return 2;;
  esac
  [ "$rc" -eq 0 ] || [ -n "$(printf '%s\n' "$out" | awk -F'\t' '$2 ~ /^docs\//{print 1; exit}')" ] || printf '%s\t%s\n' "docs" "header engine reported debt (exit $rc)"
  return 0; }

chk_g() { local w=$1 st path pat ok
  [ -n "$MANIFEST" ] || return 0
  [ -r "$MANIFEST" ] || { echo "blind: manifest unreadable"; return 2; }
  while IFS= read -r -d '' st && IFS= read -r -d '' path; do
    ok=0
    while IFS= read -r pat || [ -n "$pat" ]; do
      pat=${pat%%#*}; pat=${pat//[$'\r']/}; pat=${pat#"${pat%%[![:space:]]*}"}; pat=${pat%"${pat##*[![:space:]]}"}
      [ -n "$pat" ] || continue
      case "$pat" in */) [[ "$path" == "$pat"* ]] && ok=1;; *) [[ "$path" == $pat ]] && ok=1;; esac
      [ $ok -eq 1 ] && break
    done <"$MANIFEST"
    [ $ok -eq 1 ] || printf '%s\toutside the scope manifest\n' "$path"
  done <"$w/names"; return 0; }

CHECKS="a-email b-trailer c-unfiled d-docrev e-userpath f-conflict g-manifest"
fn_of() { case $1 in a-email) echo chk_a;; b-trailer) echo chk_b;; c-unfiled) echo chk_c;; d-docrev) echo chk_d;; e-userpath) echo chk_e;; f-conflict) echo chk_f;; g-manifest) echo chk_g;; esac; }

# run_all <repo> <base> <head> <workdir>: fills RES[id]=PASS|FAIL|BLIND and DETAIL[id]
declare -A RES DETAIL
run_all() {
  local repo=$1 base=$2 head=$3 w=$4 id fn out rc
  RES=(); DETAIL=()
  mkdir -p "$w"
  if ! prepare "$repo" "$base" "$head" "$w"; then
    for id in $CHECKS; do RES[$id]=BLIND; DETAIL[$id]="$PREP_ERR"; done; return; fi
  for id in $CHECKS; do
    fn=$(fn_of "$id"); rc=0
    out=$(mktmp_run "$fn" "$w" "$head") || rc=$?
    if [ "$rc" -eq 2 ] || { [ "$rc" -ne 0 ] && [ "$rc" -ne 1 ]; }; then RES[$id]=BLIND; DETAIL[$id]=${out:-"check exited $rc"}
    elif [[ "$out" == blind:* ]]; then RES[$id]=BLIND; DETAIL[$id]=${out#blind: }
    elif [ -n "$out" ]; then RES[$id]=FAIL; DETAIL[$id]=$out
    else RES[$id]=PASS; DETAIL[$id]=""; fi
  done
}
mktmp_run() { local fn=$1 w=$2 head=$3 o rc=0; o=$("$fn" "$w" "$head") || rc=$?; printf '%s' "$o"; return $rc; }

# ---- control needle ---------------------------------------------------------------------------------
needle_commit() { # needle_commit <repo> <msg> [email]
  git -C "$1" -c user.name=needle -c "user.email=${3-n@example.invalid}" -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -q --allow-empty-message -m "$2" "${@:4}" 2>/dev/null; }
needle() {
  local n="$TMPBASE/needle" r id bad=0 good_msg tr
  tr=$'\n\nRoadmap-Item: '"$KEY"$'-PENDING-NEEDLE\nCo-Authored-By: Needle <n@example.invalid>'
  good_msg="chore: needle good${tr}"
  mkdir -p "$n/good" "$n/bad" || return 2
  # known-good repo: one commit passing every check
  r="$n/good"; git -C "$r" init -q 2>/dev/null; git -C "$r" -c user.name=n -c user.email=n@example.invalid -c commit.gpgsign=false commit -q --allow-empty -m "base" 2>/dev/null
  git -C "$r" tag nb; mkdir -p "$r/docs"; printf '# T\n\n**Revision:** 1\n**Last modified:** 2026-01-01T00:00:00Z\n\nbody\n' >"$r/docs/n.md"; echo ok >"$r/ok.txt"
  git -C "$r" add -A; needle_commit "$r" "$good_msg"
  # bump pass needs a modified doc; keep the good repo to additions (header present)
  run_all "$r" nb HEAD "$n/wgood"
  for id in $CHECKS; do
    [ "$id" = g-manifest ] && continue
    [ "${RES[$id]}" = PASS ] || { echo "BLIND needle $id known-good commit did not PASS (${RES[$id]}): ${DETAIL[$id]:0:100}"; bad=1; }
  done
  # known-bad: one commit per check, run each against its own base
  local bn=0 msgbad
  r="$n/bad"; git -C "$r" init -q 2>/dev/null; git -C "$r" -c user.name=n -c user.email=n@example.invalid -c commit.gpgsign=false commit -q --allow-empty -m base 2>/dev/null
  mkdir -p "$r/docs"; printf '# T\n\n**Revision:** 3\n**Last modified:** 2026-01-01T00:00:00Z\n' >"$r/docs/old.md"; git -C "$r" add -A
  git -C "$r" -c user.name=n -c user.email=n@example.invalid -c commit.gpgsign=false commit -q -m "seed" 2>/dev/null
  needle_case() { # needle_case <id> <setup-fn>: apply bad commit, expect FAIL for <id>
    local id=$1 base; base=$(git -C "$r" rev-parse HEAD); "$2"; run_all "$r" "$base" HEAD "$n/wbad$id"
    [ "${RES[$id]}" = FAIL ] || { echo "BLIND needle $id known-bad commit did not FAIL (${RES[$id]})"; bad=1; }; }
  nb_a() { echo 1 >"$r/a.txt"; git -C "$r" add -A; needle_commit "$r" "x${tr}" ""; }
  nb_b() { echo 1 >"$r/b.txt"; git -C "$r" add -A; needle_commit "$r" "x"$'\n\n'"Roadmap-Item: nonsense"; }
  nb_c() { echo "$UNF" >"$r/c.txt"; git -C "$r" add -A; needle_commit "$r" "x${tr}"; }
  nb_d() { printf '# T\n\n**Revision:** 3\n**Last modified:** 2026-02-01T00:00:00Z\n\nchanged\n' >"$r/docs/old.md"; git -C "$r" add -A; needle_commit "$r" "x${tr}"; }
  nb_e() { local u=${USER:-$(id -un)}; echo "/home/$u/x" >"$r/e.txt"; git -C "$r" add -A; needle_commit "$r" "x${tr}"; }
  nb_f() { printf '%s a\nx\n%s\ny\n%s b\n' "$M_OPEN" "$M_MID" "$M_CLOSE" >"$r/f.txt"; git -C "$r" add -A; needle_commit "$r" "x${tr}"; }
  needle_case a-email nb_a; needle_case b-trailer nb_b; needle_case c-unfiled nb_c
  needle_case d-docrev nb_d; needle_case e-userpath nb_e; needle_case f-conflict nb_f
  # g needle: a manifest that excludes the changed path
  local base; base=$(git -C "$r" rev-parse HEAD); echo 1 >"$r/g.txt"; git -C "$r" add -A; needle_commit "$r" "x${tr}"
  printf 'docs/\n' >"$n/man"; local save=$MANIFEST; MANIFEST="$n/man"; run_all "$r" "$base" HEAD "$n/wbadg"
  [ "${RES[g-manifest]}" = FAIL ] || { echo "BLIND needle g-manifest known-bad did not FAIL (${RES[g-manifest]})"; bad=1; }
  printf 'g.txt\n' >"$n/man"; run_all "$r" "$base" HEAD "$n/wgoodg"
  [ "${RES[g-manifest]}" = PASS ] || { echo "BLIND needle g-manifest known-good did not PASS (${RES[g-manifest]})"; bad=1; }
  MANIFEST=$save
  return $bad
}

if [ "$NEEDLE" -eq 1 ]; then
  nout=$(needle) && nrc=0 || nrc=$?
  if [ "$nrc" -ne 0 ]; then printf '%s\n' "$nout"; echo "VERDICT: BLIND"; exit 2; fi
  echo "NEEDLE all checks discriminate (good PASS, bad FAIL)"
fi
run_all "$REPO" "$BASE" "$HEAD_REF" "$TMPBASE/work"
verdict=PASS
for id in $CHECKS; do
  [ "$id" = g-manifest ] && [ -z "$MANIFEST" ] && { echo "CHECK $id SKIP (no --manifest)"; continue; }
  echo "CHECK $id ${RES[$id]}"
  case ${RES[$id]} in
    FAIL) [ "$verdict" = BLIND ] || verdict=FAIL
          while IFS=$'\t' read -r where why; do [ -n "$where$why" ] && echo "FAIL $id $where $why"; done <<<"${DETAIL[$id]}";;
    BLIND) verdict=BLIND; echo "BLIND $id ${DETAIL[$id]%%$'\n'*}";;
  esac
done
echo "VERDICT: $verdict"
case $verdict in PASS) exit 0;; FAIL) exit 1;; *) exit 2;; esac
