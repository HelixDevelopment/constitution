#!/usr/bin/env bash
# pre_review_checklist.sh — mechanical pre-review gate over a git range (REVIEW_PROTOCOL v2, A1).
#
# Purpose
#   An author runs this BEFORE requesting any independent review, so the reviewer's round is
#   not spent on mechanics. It proves only the mechanical properties below; it is not a review.
#   PROVISIONAL: nothing dispatches a review through it yet (dispatch seam owed, see the guide).
# Usage
#   scripts/review/pre_review_checklist.sh --base REF [--head REF] [--repo DIR] [--key KEY]
#       [--placeholder-re ERE] [--manifest FILE] [--strict-unfiled] [--no-needle] [--help]
#   head defaults to HEAD, repo to the current directory, key to CON.
# Checks and rule ids (every rule has its own needle case)
#   a-email      a1 every commit in base..head has a non-empty author email
#   b-trailer    non-merge commits: b1 a blank line precedes the last paragraph; b2 that paragraph is a
#                pure trailer block; b3 exactly one Roadmap-Item (none found); b4 (more than one found);
#                b5 its value matches ^KEY-NNN or the placeholder pattern (the land_vehicle regexps, bash
#                dialect); b6 the next line is Co-Authored-By; b7 Roadmap-Item is not the last line
#   c-unfiled    c1 (added line) c2 (commit message): the upper-case unfiled-placeholder word. ADVISORY:
#                reported as ADVISE and never changes the verdict unless --strict-unfiled is given
#   d-docrev     changed docs/**/*.md: d3 header problems (delegated BY REFERENCE to
#                scripts/testing/doc_header_scaffold.py --check); d1 revision not bumped (bold form);
#                d2 the same in table form; d4 head revision unparseable while base had one
#   e-userpath   e1 /home/<U> e2 /Users/<U> e7 \Users\<U> e6 ~<U> e5 <U>@ e3 the HOME value (only when HOME
#                holds the name as a component) in added lines; e4 any of these forms in a commit message;
#                e8 an OCCURRENCE of the name in a changed path is a finding iff the byte before it and the byte
#                after it are both outside [0-9A-Za-z] (ASCII; path start and path end count as outside; every
#                occurrence is judged, overlapping ones too; adjacent occurrences border each other and are NOT
#                flagged; case-sensitive; non-ASCII and control bytes are outside; TAB, LF and CR in a path become
#                '?' first). Names: id -un, then USER, then LOGNAME, de-duplicated; printed as <U>
#   f-conflict   f1 open marker f2 close marker f3 diff3 base marker (7 or more characters, CRLF ok);
#                f4 a separator line in a file that also has one of those
#   g-manifest   g1 with --manifest FILE: changed paths matched by no manifest line (bash glob, '*'
#                crosses '/', trailing '/' = directory prefix, '#' comments)
# Outputs (stdout, machine-readable)
#   CHECK <id> PASS|FAIL|BLIND|ADVISE|SKIP ; FAIL <id> <where> <rule>: <reason> ; BLIND <id> <reason> ;
#   VERDICT: PASS|FAIL|BLIND
# Exit: 0 PASS, 1 FAIL, 2 BLIND (cannot determine; also usage errors). BLIND wins over FAIL.
# Control needle: before the real run, one throwaway repo per case (mktemp -d, removed with safe_rm_rf)
#   proves every rule: good cases for the boundaries and one known-bad commit per rule, which must FAIL
#   with exactly that rule and leave every other check PASS; otherwise the instrument is blind and the run
#   is BLIND. --no-needle skips it (tests only).
# Side effects: temp dirs only; git runs without user or system config. Dependencies: bash 4, git, awk,
#   python3 (check d only; the test suite also needs python3 for the e8 oracle). Out of scope (A1 member 3): counts quoted in documents match; see the guide.
# Docs: docs/scripts/pre_review_checklist.md ; tests: tests/test_pre_review_checklist.sh (baseline) and tests/test_pre_review_checklist_mutants_1.sh to _5.sh (mutant shards)
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
set -uo pipefail
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 LC_ALL=C
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CONSTITUTION_ROOT="$(cd "$HERE/../.." && pwd -P)"
# shellcheck source=../lib/safe_rm.sh
. "$CONSTITUTION_ROOT/scripts/lib/safe_rm.sh"
SCAFFOLD="$CONSTITUTION_ROOT/scripts/testing/doc_header_scaffold.py"
SCAFFOLD_EX="$CONSTITUTION_ROOT/scripts/testing/doc_header_scaffold_exemptions.tsv"

BASE=""; HEAD_REF=HEAD; REPO=.; KEY=CON; PLACEHOLDER_RE=""; MANIFEST=""; NEEDLE=1; STRICT_UNF=0
HOME_VAL=${HOME:-}
usage() { awk 'NR==1{next} /^#/{print substr($0,3); next} {exit}' "${BASH_SOURCE[0]}"; }
usage_err() { echo "BLIND usage $1"; echo "VERDICT: BLIND"; exit 2; }
while [ $# -gt 0 ]; do
  case "$1" in
    --base|--head|--repo|--key|--placeholder-re|--manifest)
      [ $# -ge 2 ] || usage_err "option $1 needs a value"
      case "$1" in --base) BASE=$2;; --head) HEAD_REF=$2;; --repo) REPO=$2;; --key) KEY=$2;;
        --placeholder-re) PLACEHOLDER_RE=$2;; --manifest) MANIFEST=$2;; esac
      shift 2;;
    --no-needle) NEEDLE=0; shift;;
    --strict-unfiled) STRICT_UNF=1; shift;;
    -h|--help) usage; exit 0;;
    *) usage_err "unknown argument: $1";;
  esac
done
blind_exit() { echo "BLIND setup $1"; echo "VERDICT: BLIND"; exit 2; }
[ -n "$BASE" ] || blind_exit "--base is required"
[[ "$KEY" =~ ^[A-Z][A-Z0-9]*$ ]] || blind_exit "--key must match ^[A-Z][A-Z0-9]*\$"
# the same two regexps as scripts/release/land_vehicle.sh (ID_RE and the default PLACEHOLDER_RE), bash dialect
ID_RE="^${KEY}-(00[1-9]|0[1-9][0-9]|[1-9][0-9]{2,})\$"
PLACEHOLDER_RE=${PLACEHOLDER_RE:-"^(${KEY}-050|${KEY}-PENDING-[A-Za-z0-9._-]*|<TO-BE-MINTED[^>]*>)\$"}
check_ere() { local rc=0; [[ "" =~ $1 ]] || rc=$?; [ "$rc" != 2 ]; }
check_ere "$PLACEHOLDER_RE" || blind_exit "--placeholder-re is not a valid extended regular expression"

TMPROOT=$(cd "${TMPDIR:-/tmp}" 2>/dev/null && pwd -P) || blind_exit "TMPDIR is not a directory"
export TMPDIR="$TMPROOT"   # safe_rm_rf needs an absolute TMPDIR
TMPBASE=$(mktemp -d "$TMPROOT/prechk.XXXXXX") || blind_exit "mktemp failed"
cleanup() {
  [ -n "${TMPBASE:-}" ] || return 0
  SAFE_RM_ALLOWED_ROOTS="$TMPROOT" safe_rm_rf "$TMPBASE" >/dev/null || echo "WARN could not remove $TMPBASE" >&2
}
trap cleanup EXIT

# marker word assembled so this file and its tests never contain it literally
UNF="UNFI""LED"
CHECKS="a-email b-trailer c-unfiled d-docrev e-userpath f-conflict g-manifest"

# prepare <repo> <base> <head> <workdir>: G (git prefix), MB, files commits/added/msgs/names/paths in workdir.
# added = path TAB line TAB text. Added lines are read per path after the first hunk header only.
prepare() {
  local repo=$1 base=$2 head=$3 w=$4 c st p d
  G=(git -C "$repo" -c core.quotepath=off -c color.ui=never -c core.hooksPath=/dev/null)
  "${G[@]}" rev-parse --git-dir >/dev/null 2>&1 || { PREP_ERR="not a git repository: $repo"; return 1; }
  "${G[@]}" rev-parse --verify -q "$base^{commit}" >/dev/null || { PREP_ERR="cannot resolve base ref"; return 1; }
  "${G[@]}" rev-parse --verify -q "$head^{commit}" >/dev/null || { PREP_ERR="cannot resolve head ref"; return 1; }
  MB=$("${G[@]}" merge-base "$base" "$head" 2>/dev/null) || { PREP_ERR="no merge base for the range"; return 1; }
  "${G[@]}" rev-list --reverse "$base..$head" >"$w/commits" 2>/dev/null || { PREP_ERR="rev-list failed"; return 1; }
  [ -s "$w/commits" ] || { PREP_ERR="empty range base..head: nothing measured"; return 1; }
  "${G[@]}" diff --no-ext-diff --no-renames --name-status -z "$MB" "$head" >"$w/names" 2>/dev/null || { PREP_ERR="git diff --name-status failed"; return 1; }
  : >"$w/added"; : >"$w/paths"
  while IFS= read -r -d '' st && IFS= read -r -d '' p; do
    case "$st" in D*) continue;; esac
    d=${p//[$'\t\n\r']/?}
    printf '%s\n' "$d" >>"$w/paths"
    "${G[@]}" diff --no-color --no-ext-diff --no-renames -U0 "$MB" "$head" -- ":(literal)$p" \
      | PD="$d" awk 'BEGIN{p=ENVIRON["PD"]}
          /^@@/{ seen=1; if(match($0,/\+[0-9]+/)){ ln=substr($0,RSTART+1,RLENGTH-1)+0 } next }
          seen && /^\+/{ printf "%s\t%d\t%s\n", p, ln, substr($0,2); ln++ }' >>"$w/added" \
      || { PREP_ERR="git diff failed for a changed path"; return 1; }
  done <"$w/names"
  : >"$w/msgs"
  while read -r c; do
    "${G[@]}" log -1 --format=%B "$c" | awk -v c="$c" '{printf "%s\t%d\t%s\n", c, NR, $0}' >>"$w/msgs" \
      || { PREP_ERR="git log failed"; return 1; }
  done <"$w/commits"
  return 0
}

# ---- checks: each prints "where<TAB>rule<TAB>reason" lines; "blind: reason" and return 2 when unmeasurable ----
chk_a() { local w=$1 c e
  while read -r c; do
    e=$("${G[@]}" log -1 --format=%ae "$c") || { echo "blind: git log failed"; return 2; }
    [ -n "$e" ] || printf '%s\ta1\tauthor email is empty\n' "${c:0:12}"
  done <"$w/commits"; return 0; }

chk_b() { local w=$1 c np msg l i n s ri ridx v nxt
  local -a L
  while read -r c; do
    np=$("${G[@]}" log -1 --format=%P "$c") || { echo "blind: git log failed"; return 2; }
    case "$np" in *" "*) continue;; esac   # merge commits carry no trailer block
    msg=$("${G[@]}" log -1 --format=%B "$c") || { echo "blind: git log failed"; return 2; }
    mapfile -t L <<<"$msg"
    for i in "${!L[@]}"; do l=${L[$i]}; L[$i]=${l%"${l##*[![:space:]]}"}; done
    n=${#L[@]}; while [ "$n" -gt 0 ] && [ -z "${L[$((n-1))]}" ]; do n=$((n-1)); done
    s=$((n-1)); while [ "$s" -gt 0 ] && [ -n "${L[$((s-1))]}" ]; do s=$((s-1)); done
    if [ "$n" -eq 0 ] || [ "$s" -eq 0 ]; then printf '%s\tb1\tno blank line before the trailer block (or empty message)\n' "${c:0:12}"; continue; fi
    ri=0; ridx=-1; v=""
    for ((i=s; i<n; i++)); do
      l=${L[$i]}
      if ! [[ $l =~ ^[A-Za-z][A-Za-z0-9-]*[[:space:]]*: ]]; then printf '%s\tb2\tlast paragraph is not a pure trailer block (line: %s)\n' "${c:0:12}" "$l"; continue 2; fi
      l=${l,,}
      if [[ $l =~ ^roadmap-item[[:space:]]*: ]]; then ri=$((ri+1)); ridx=$i; fi
    done
    if [ "$ri" -eq 0 ]; then printf '%s\tb3\tno Roadmap-Item trailer in the last paragraph\n' "${c:0:12}"; continue; fi
    if [ "$ri" -gt 1 ]; then printf '%s\tb4\t%d Roadmap-Item trailers in the last paragraph, expected exactly one\n' "${c:0:12}" "$ri"; continue; fi
    v=${L[$ridx]#*:}; v=${v#"${v%%[![:space:]]*}"}
    if ! { [[ $v =~ $ID_RE ]] || [[ $v =~ $PLACEHOLDER_RE ]]; }; then printf '%s\tb5\tRoadmap-Item value %s matches neither the id nor the placeholder pattern\n' "${c:0:12}" "$v"; continue; fi
    if [ "$ridx" -eq $((n-1)) ]; then printf '%s\tb7\tRoadmap-Item is the last line, Co-Authored-By must follow it\n' "${c:0:12}"; continue; fi
    nxt=${L[$((ridx+1))]}; nxt=${nxt,,}
    [[ $nxt =~ ^co-authored-by[[:space:]]*: ]] || printf '%s\tb6\tRoadmap-Item is not directly followed by Co-Authored-By\n' "${c:0:12}"
  done <"$w/commits"; return 0; }

chk_c() { local w=$1 out
  out=$(awk -F'\t' -v u="$UNF" 'FILENAME ~ /added$/{r="c1"} FILENAME ~ /msgs$/{r="c2"}
    { t=$0; sub(/^[^\t]*\t[^\t]*\t/,"",t); w=$1; if(r=="c2") w=substr($1,1,12); if(index(t,u)) printf "%s:%s\t%s\tunfiled placeholder word\n",w,$2,r }' "$w/added" "$w/msgs") \
    || { echo "blind: awk failed"; return 2; }
  [ -z "$out" ] || printf '%s\n' "$out"; return 0; }

user_names() { # distinct, non-empty local names: id -un first, then USER and LOGNAME
  local x list=""
  for x in "$(id -un 2>/dev/null)" "${USER:-}" "${LOGNAME:-}"; do
    [ -n "$x" ] || continue
    case " $list " in *" $x "*) ;; *) list="$list $x";; esac
  done
  printf '%s\n' "${list# }"; }
red() { # red TEXT: TEXT with every local account name replaced by <U> (output never carries the name)
  local s=$1 n; for n in $(user_names); do s=${s//"$n"/<U>}; done; printf '%s' "$s"; }

chk_e() { local w=$1 names u out all=""
  names=$(user_names)
  [ -n "$names" ] || { echo "blind: cannot determine local username"; return 2; }
  for u in $names; do
    out=$(PRC_U="$u" PRC_H="$HOME_VAL" awk -F'\t' '
      function bc(ch,ex){ return ch=="" || ch !~ ex }
      function occ(t,p,lb,rb,  pos,off,pre,post){ off=0
        while((pos=index(substr(t,off+1),p))>0){ pos+=off
          pre=(pos>1)?substr(t,pos-1,1):""; post=substr(t,pos+length(p),1)
          if((!lb||bc(pre,"[A-Za-z0-9_.-]")) && (!rb||bc(post,"[A-Za-z0-9_-]"))) return 1
          off=pos }
        return 0 }
      function form(t){
        if(occ(t,"/home/" u,0,1)) return "e1"
        if(occ(t,"/Users/" u,0,1)) return "e2"
        if(occ(t,"\\Users\\" u,0,1)) return "e7"
        if(occ(t,"~" u,0,1)) return "e6"
        if(index(t,u "@") && occ(t,u "@",1,0)) return "e5"
        return "" }
      function occ_path(p,  pos,off,pre,post){ off=0
        while((pos=index(substr(p,off+1),u))>0){ pos+=off
          pre=(pos>1)?substr(p,pos-1,1):""; post=substr(p,pos+length(u),1)
          if(bc(pre,"[A-Za-z0-9]") && bc(post,"[A-Za-z0-9]")) return 1
          off=pos }
        return 0 }
      BEGIN{ u=ENVIRON["PRC_U"]; h=ENVIRON["PRC_H"]; useh = (length(h)>=2 && occ(h,u,1,1)) }
      FILENAME ~ /paths$/ { if(occ_path($0)) printf "%s\te8\tlocal username as a path component (<U>)\n",$0; next }
      { t=$0; sub(/^[^\t]*\t[^\t]*\t/,"",t); r=form(t); lab="<U>"
        if(r=="" && useh && occ(t,h,0,1)){ r="e3"; lab="<HOME>" }
        if(r!=""){ if(FILENAME ~ /msgs$/){ r="e4"; w=substr($1,1,12) } else w=$1
          printf "%s:%s\t%s\tlocal path containing %s\n",w,$2,r,lab } }' "$w/added" "$w/msgs" "$w/paths") || { echo "blind: awk failed"; return 2; }
    [ -z "$out" ] || all="$all$out"$'\n'
  done
  [ -z "$all" ] || printf '%s' "$all" | sort -u; return 0; }

chk_f() { local w=$1 out
  out=$(awk -F'\t' '
    function run(t,ch,  i,n){ n=length(t); i=1; while(i<=n && substr(t,i,1)==ch) i++; return i-1 }
    function mk(t,ch,  r){ r=run(t,ch); return r>=7 && (r==length(t) || substr(t,r+1,1)==" ") }
    { t=$0; sub(/^[^\t]*\t[^\t]*\t/,"",t); sub(/\r$/,"",t); f=$1
      if(mk(t,"<")){ if(!((f,"f1") in L)) L[f,"f1"]=$2; any[f]=1 }
      else if(mk(t,">")){ if(!((f,"f2") in L)) L[f,"f2"]=$2; any[f]=1 }
      else if(mk(t,"|")){ if(!((f,"f3") in L)) L[f,"f3"]=$2; any[f]=1 }
      else if(run(t,"=")>=7 && run(t,"=")==length(t)){ if(!(f in sep)) sep[f]=$2 } }
    END{ for(k in L){ split(k,a,SUBSEP); printf "%s:%s\t%s\tconflict marker\n",a[1],L[k],a[2] }
         for(f in sep) if(f in any) printf "%s:%s\tf4\tconflict separator\n",f,sep[f] }' "$w/added") \
    || { echo "blind: awk failed"; return 2; }
  [ -z "$out" ] || printf '%s\n' "$out" | sort; return 0; }

# the revision parse is the header engine's own (REV_BOLD / REV_TABLE / _field), not a second copy
REVPY='import importlib.util, sys
spec = importlib.util.spec_from_file_location("dhs", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
def rev(p):
    try:
        t = open(p, encoding="utf-8", errors="replace").read()
    except OSError:
        return ("", "")
    mm = m._field(m._lines(t), m.REV_BOLD, m.REV_TABLE)[1]
    if not mm:
        return ("", "")
    return (mm.group(1), "table" if mm.re is m.REV_TABLE else "bold")
b, h = rev(sys.argv[2]), rev(sys.argv[3])
print(b[0] or "-", h[0] or "-", h[1] or "-")'

chk_d() { local w=$1 head=$2 st path n=0 root="$w/docroot" rv br hr hf
  mkdir -p "$root/docs" || { echo "blind: mkdir failed"; return 2; }
  : >"$w/exempt.tsv"
  while IFS= read -r -d '' st && IFS= read -r -d '' path; do
    case "$st" in D*) continue;; esac
    case "$path" in docs/*.md) ;; *) continue;; esac
    mkdir -p "$root/$(dirname "$path")" && "${G[@]}" show "$head:$path" >"$root/$path" 2>/dev/null || { echo "blind: cannot read $path at head"; return 2; }
    n=$((n+1))
    [ -f "$SCAFFOLD_EX" ] && awk -F'\t' -v p="$path" '$1==p' "$SCAFFOLD_EX" >>"$w/exempt.tsv"
    case "$st" in M*|T*)
      if "${G[@]}" show "$MB:$path" >"$w/base.md" 2>/dev/null; then
        command -v python3 >/dev/null 2>&1 && [ -f "$SCAFFOLD" ] || { echo "blind: python3 or doc_header_scaffold.py missing, changed docs unchecked"; return 2; }
        rv=$(python3 -I -c "$REVPY" "$SCAFFOLD" "$w/base.md" "$root/$path" 2>/dev/null) || { echo "blind: revision helper failed for $path"; return 2; }
        read -r br hr hf <<<"$rv"
        if [ "$br" != "-" ]; then
          if [ "$hr" = "-" ]; then printf '%s\td4\thead revision unparseable (base %s)\n' "$path" "$br"
          elif [ "$hr" -le "$br" ]; then
            printf '%s\t%s\trevision not bumped (base %s, head %s)\n' "$path" "$([ "$hf" = table ] && echo d2 || echo d1)" "$br" "$hr"
          fi
        fi
      fi;;
    esac
  done <"$w/names"
  [ "$n" -gt 0 ] || return 0
  command -v python3 >/dev/null 2>&1 && [ -f "$SCAFFOLD" ] || { echo "blind: python3 or doc_header_scaffold.py missing, changed docs unchecked"; return 2; }
  local out rc=0
  out=$(python3 -I "$SCAFFOLD" --check --root "$root" --exemptions "$w/exempt.tsv" 2>&1) || rc=$?
  case $rc in
    0) ;;
    1|3) printf '%s\n' "$out" | awk -F'\t' '$2 ~ /^docs\// && $1 !~ /^(OK|SUMMARY|VERDICT)/ {printf "%s\td3\theader: %s\n",$2,$1}' ;;
    *) echo "blind: doc_header_scaffold exit $rc"; return 2;;
  esac
  [ "$rc" -eq 0 ] || [ -n "$(printf '%s\n' "$out" | awk -F'\t' '$2 ~ /^docs\//{print 1; exit}')" ] || printf '%s\td3\theader engine reported debt (exit %s)\n' "docs" "$rc"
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
    [ $ok -eq 1 ] || printf '%s\tg1\toutside the scope manifest\n' "${path//[$'\t\n\r']/?}"
  done <"$w/names"; return 0; }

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
    out=$("$fn" "$w" "$head") || rc=$?
    if [ "$rc" -ne 0 ] && [ "$rc" -ne 1 ]; then RES[$id]=BLIND; DETAIL[$id]=${out:-"check exited $rc"}
    elif [[ "$out" == blind:* ]]; then RES[$id]=BLIND; DETAIL[$id]=${out#blind: }
    elif [ -n "$out" ]; then RES[$id]=FAIL; DETAIL[$id]=$out
    else RES[$id]=PASS; DETAIL[$id]=""; fi
  done
}

# ---- control needle: one fresh throwaway repo per case ------------------------------------------------------
NGIT=(git -c user.name=needle -c user.email=n@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null)
nc() { # nc <msg> [extra commit args]: commit all in $r
  git -C "$r" add -A; "${NGIT[@]}" -C "$r" commit -q --allow-empty-message -m "$1" "${@:2}" 2>/dev/null; }
NU=""; NTR=""
nrepo() { # nrepo <name>: fresh repo $r holding two docs at revision 3 (bold and table), tag nb
  r="$TMPBASE/needle/$1"; [ ! -e "$r" ] || { echo "needle repo reused: $1"; return 1; }
  mkdir -p "$r/docs" || return 1; git -C "$r" init -q 2>/dev/null || return 1
  printf '# T\n\n**Revision:** 3\n**Last modified:** 2026-01-01T00:00:00Z\n' >"$r/docs/old.md"
  printf '# T\n\n| Field | Value |\n| --- | --- |\n| Revision | 3 |\n| Last modified | 2026-01-01T00:00:00Z |\n' >"$r/docs/oldt.md"
  nc "seed" || return 1; git -C "$r" tag nb; }
ndoc_b() { printf '# T\n\n**Revision:** %s\n**Last modified:** 2026-02-01T00:00:00Z\n\nchanged\n' "$1" >"$r/docs/old.md"; }
ndoc_t() { printf '# T\n\n| Field | Value |\n| --- | --- |\n| Revision | %s |\n| Last modified | 2026-02-01T00:00:00Z |\n\nchanged\n' "$1" >"$r/docs/oldt.md"; }
# case bodies (the repo is $r, trailers $NTR, the username $NU)
n_good_basic() { echo ok >"$r/ok.txt"; nc "chore: x$NTR"; }
n_good_merge() { git -C "$r" checkout -q -b feat; echo ok >"$r/ok.txt"; nc "chore: x$NTR"; git -C "$r" checkout -q -; echo m >"$r/m.txt"; nc "chore: y$NTR"
  "${NGIT[@]}" -C "$r" merge -q --no-ff -m "merge feat" feat 2>/dev/null; }
n_good_lower() { echo ok >"$r/ok.txt"; nc "chore: x"$'\n\nroadmap-item:'"$KEY-PENDING-NEEDLE"$'\nco-authored-by: N <n@example.invalid>'; }
n_good_boundary() { echo "/home/${NU}2/x" >"$r/ok.txt"; nc "chore: x$NTR"; }
n_good_setext() { printf 'Title\n=======\n' >"$r/ok.md"; nc "chore: x$NTR"; }
n_good_spaced() { echo ok >"$r/my notes.txt"; mkdir -p "$r/b"; echo ok >"$r/b/x.txt"; echo ok >"$r/x.txt"; nc "chore: x$NTR"; }
n_good_bumped() { ndoc_b 4; ndoc_t 4; nc "chore: x$NTR"; }
n_good_tmphome() { echo "files go to /tmp/scratch" >"$r/ok.txt"; HOME_VAL=/tmp; nc "chore: x$NTR"; }
n_a1() { echo 1 >"$r/a.txt"; git -C "$r" add -A; "${NGIT[@]}" -c user.email= -C "$r" commit -q -m "x$NTR" 2>/dev/null; }
n_b1() { echo 1 >"$r/b.txt"; nc "x"$'\nRoadmap-Item: '"$KEY-PENDING-N"$'\nCo-Authored-By: N <n@example.invalid>'; }
n_b2() { echo 1 >"$r/b.txt"; nc "x$NTR"$'\nfree text line'; }
n_b3() { echo 1 >"$r/b.txt"; nc "x"$'\n\nCo-Authored-By: N <n@example.invalid>'; }
n_b4() { echo 1 >"$r/b.txt"; nc "x"$'\n\nRoadmap-Item: '"$KEY-PENDING-N"$'\nRoadmap-Item: '"$KEY-PENDING-M"$'\nCo-Authored-By: N <n@example.invalid>'; }
n_b5() { echo 1 >"$r/b.txt"; nc "x"$'\n\nRoadmap-Item: nonsense\nCo-Authored-By: N <n@example.invalid>'; }
n_b6() { echo 1 >"$r/b.txt"; nc "x"$'\n\nRoadmap-Item: '"$KEY-PENDING-N"$'\nSigned-off-by: N <n@example.invalid>\nCo-Authored-By: N <n@example.invalid>'; }
n_b7() { echo 1 >"$r/b.txt"; nc "x"$'\n\nCo-Authored-By: N <n@example.invalid>\nRoadmap-Item: '"$KEY-PENDING-N"; }
n_c1() { echo "$UNF" >"$r/c.txt"; nc "x$NTR"; }
n_c2() { echo 1 >"$r/c.txt"; nc "x $UNF$NTR"; }
n_d1() { ndoc_b 3; nc "x$NTR"; }
n_d2() { ndoc_t 3; nc "x$NTR"; }
n_d3() { printf '# New\n\nno header\n' >"$r/docs/new.md"; nc "x$NTR"; }
n_d4() { printf '# T\n\nbody only\n' >"$r/docs/old.md"; nc "x$NTR"; }
n_e1() { echo "/home/$NU/x" >"$r/e.txt"; nc "x$NTR"; }
n_e2() { echo "/Users/$NU/x" >"$r/e.txt"; nc "x$NTR"; }
n_e3() { echo "/srv/h/$NU/x" >"$r/e.txt"; HOME_VAL="/srv/h/$NU"; nc "x$NTR"; }
n_e4() { echo 1 >"$r/e.txt"; nc "x see /home/$NU/p$NTR"; }
n_e5() { echo "mail $NU@example.invalid" >"$r/e.txt"; nc "x$NTR"; }
n_e6() { echo "see ~$NU/x" >"$r/e.txt"; nc "x$NTR"; }
n_e7() { printf 'see C:\\Users\\%s\\x\n' "$NU" >"$r/e.txt"; nc "x$NTR"; }
n_e8() { echo ok >"$r/x_${NU}_y.txt"; nc "x$NTR"; }
n_e8_dot() { echo ok >"$r/${NU}.pub"; nc "x$NTR"; }
n_e8_dash() { echo ok >"$r/${NU}-notes.txt"; nc "x$NTR"; }
n_e8_dir() { mkdir -p "$r/home/${NU}"; echo ok >"$r/home/${NU}/notes.txt"; nc "x$NTR"; }
n_good_e8path() { echo ok >"$r/a${NU}b.txt"; nc "x$NTR"; }
n_f1() { printf '%s a\n' "$(printf '<%.0s' 1 2 3 4 5 6 7)" >"$r/f.txt"; nc "x$NTR"; }
n_f2() { printf '%s b\n' "$(printf '>%.0s' 1 2 3 4 5 6 7)" >"$r/f.txt"; nc "x$NTR"; }
n_f3() { printf '%s\n' "$(printf '|%.0s' 1 2 3 4 5 6 7)" >"$r/f.txt"; nc "x$NTR"; }
n_f4() { printf '%s a\n%s\n' "$(printf '<%.0s' 1 2 3 4 5 6 7)" "$(printf '=%.0s' 1 2 3 4 5 6 7)" >"$r/f.txt"; nc "x$NTR"; }
n_g1() { echo 1 >"$r/g.txt"; nc "x$NTR"; printf 'docs/\n' >"$TMPBASE/needle/man"; MANIFEST="$TMPBASE/needle/man"; }
n_g_in() { mkdir -p "$r/sub"; echo 1 >"$r/sub/g.txt"; nc "x$NTR"; printf 'sub/\n' >"$TMPBASE/needle/man2"; MANIFEST="$TMPBASE/needle/man2"; }
# needle_case <check> <expected: PASS | comma-separated rule ids> <fn>: the case is the only defect
needle_case() {
  local chk=$1 want=$2 fn=$3 save_m=$MANIFEST save_h=$HOME_VAL id got
  nrepo "$fn" || { echo "BLIND needle $fn setup failed"; NBAD=1; return; }
  MANIFEST=""; "$fn" >/dev/null 2>&1 || true
  run_all "$r" nb HEAD "$TMPBASE/needle/w_$fn"
  for id in $CHECKS; do
    [ "$id" = g-manifest ] && [ "$chk" != g-manifest ] && [ -z "$MANIFEST" ] && continue
    if [ "$id" = "$chk" ] && [ "$want" != PASS ]; then
      got=$(printf '%s\n' "${DETAIL[$id]}" | awk -F'\t' 'NF>=2{print $2}' | sort -u | paste -sd, -)
      [ "${RES[$id]}" = FAIL ] && [ "$got" = "$want" ] || { echo "BLIND needle $chk rule $want ($fn): got ${RES[$id]} rules '${got}'"; NBAD=1; }
    else
      [ "${RES[$id]}" = PASS ] || { echo "BLIND needle $fn: check $id expected PASS, got ${RES[$id]}: $(red "${DETAIL[$id]:0:90}")"; NBAD=1; }
    fi
  done
  MANIFEST=$save_m; HOME_VAL=$save_h
}
needle() {
  NBAD=0; NU=$(id -un 2>/dev/null); [ -n "$NU" ] || { echo "BLIND needle cannot determine the username"; return 2; }
  NTR=$'\n\nRoadmap-Item: '"$KEY"$'-PENDING-NEEDLE\nCo-Authored-By: Needle <n@example.invalid>'
  mkdir -p "$TMPBASE/needle" || return 2
  local save_h=$HOME_VAL c; HOME_VAL=""
  for c in n_good_basic n_good_merge n_good_lower n_good_boundary n_good_setext n_good_spaced n_good_bumped n_good_tmphome n_good_e8path; do needle_case none PASS $c; done
  needle_case a-email a1 n_a1
  for c in b1 b2 b3 b4 b5 b6 b7; do needle_case b-trailer $c n_$c; done
  for c in c1 c2; do needle_case c-unfiled $c n_$c; done
  for c in d1 d2 d3; do needle_case d-docrev $c n_$c; done
  needle_case d-docrev d3,d4 n_d4
  for c in e1 e2 e3 e4 e5 e6 e7 e8; do needle_case e-userpath $c n_$c; done
  needle_case e-userpath e8 n_e8_dot; needle_case e-userpath e8 n_e8_dash; needle_case e-userpath e8 n_e8_dir
  for c in f1 f2 f3; do needle_case f-conflict $c n_$c; done
  needle_case f-conflict f1,f4 n_f4
  needle_case g-manifest g1 n_g1
  needle_case none PASS n_g_in
  HOME_VAL=$save_h
  return $NBAD
}

if [ "$NEEDLE" -eq 1 ]; then
  nout=$(needle) && nrc=0 || nrc=$?
  if [ "$nrc" -ne 0 ]; then printf '%s\n' "$nout"; echo "VERDICT: BLIND"; exit 2; fi
  echo "NEEDLE all rules discriminate (good PASS, one bad commit per rule FAIL)"
fi
run_all "$REPO" "$BASE" "$HEAD_REF" "$TMPBASE/work"
verdict=PASS
for id in $CHECKS; do
  [ "$id" = g-manifest ] && [ -z "$MANIFEST" ] && { echo "CHECK $id SKIP (no --manifest)"; continue; }
  st=${RES[$id]}
  if [ "$id" = c-unfiled ] && [ "$st" = FAIL ] && [ "$STRICT_UNF" -eq 0 ]; then
    echo "CHECK $id ADVISE"
    while IFS=$'\t' read -r where rule why; do [ -n "$where$why" ] && echo "ADVISE $id $(red "$where") $rule: $(red "$why")"; done <<<"${DETAIL[$id]}"
    continue
  fi
  echo "CHECK $id $st"
  case $st in
    FAIL) [ "$verdict" = BLIND ] || verdict=FAIL
          while IFS=$'\t' read -r where rule why; do [ -n "$where$why" ] && echo "FAIL $id $(red "$where") $rule: $(red "$why")"; done <<<"${DETAIL[$id]}";;
    BLIND) verdict=BLIND; echo "BLIND $id $(red "${DETAIL[$id]%%$'\n'*}")";;
  esac
done
echo "VERDICT: $verdict"
case $verdict in PASS) exit 0;; FAIL) exit 1;; *) exit 2;; esac
