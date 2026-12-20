#!/usr/bin/env bash
# Test suite for scripts/review/pre_review_checklist.sh: real git repos, no git mocks, no reuse.
# Part 1: scenarios (good PASS, bad FAIL with the exact rule id, BLIND). Every run of the scenarios gets a FRESH
#   temp tree and every scenario a fresh repo (mk refuses an existing directory).
# Part 2: replayable mutants tests/review/mutants/*.sed applied to a copy of the script. M* (own) and R* (review
#   round 1), N* (round 2) and X* (round 3) must be KILLED by a scenario. scen_needle GENERATES one needle-neutering
#   scenario per rule id of the script header and one extra-rule/isolation scenario per check. A layered edit that
#   does not apply is not-applicable in mutant mode (never a kill) and a failure on the real script.
#   E* are equivalent (comment-only) mutants that MUST SURVIVE: a control proving the kill accounting can fail.
#   A per-mutant kill table is printed.
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_v"; done; unset _v  # git-env-hermetic
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd "$HERE/.." && pwd -P)"
SUT="$ROOT/scripts/review/pre_review_checklist.sh"
. "$ROOT/scripts/lib/safe_rm.sh"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 LC_ALL=C
TB=$(mktemp -d "${TMPDIR:-/tmp}/prechk-test.XXXXXX") || exit 2
TBROOT=$(cd "$(dirname "$TB")" && pwd -P)
trap 'SAFE_RM_ALLOWED_ROOTS="$TBROOT" safe_rm_rf "$TB"' EXIT
U=$(id -un)
UNF="UNFI""LED"
seven() { printf "$1%.0s" 1 2 3 4 5 6 7; }
MO=$(seven '<'); MC=$(seven '>'); MD=$(seven '|'); MM=$(seven '=')
TR=$'\n\nRoadmap-Item: CON-PENDING-REVIEW-CHECKLIST\nCo-Authored-By: T <t@example.invalid>'
FASTFAIL=0; XENV=(); XUNSET=()
ok() { echo OK; }
ko() { echo "TEST-FAIL: $*"; if [ "$FASTFAIL" = 1 ]; then exit 1; fi; return 0; }
G() { git -C "$R" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
mk() { # mk <name>: a FRESH repo $R (never reused) with docs/old.md (bold rev 3), docs/oldt.md (table rev 3), tag base
  R="$T/$1"; [ ! -e "$R" ] || { ko "scenario repo reused: $1"; return 1; }
  mkdir -p "$R/docs"; git -C "$R" init -q
  printf '# O\n\n**Revision:** 3\n**Last modified:** 2026-01-01T00:00:00Z\n' >"$R/docs/old.md"
  printf '# O\n\n| Field | Value |\n| --- | --- |\n| Revision | 3 |\n| Last modified | 2026-01-01T00:00:00Z |\n' >"$R/docs/oldt.md"
  echo x >"$R/f.txt"; G add -A; G commit -q -m base; G tag base; }
cm() { G add -A; G commit -q --allow-empty-message -m "$1" "${@:2}"; }
run() { OUT=$(env "${XUNSET[@]}" HOME="$T/home" "${XENV[@]}" bash "${S:-$SUT}" --repo "$R" --base base --no-needle "$@" 2>&1); RC=$?; XENV=(); XUNSET=(); }
layer_na() { # a layered edit that did not apply: a failure on the real script, NOT-APPLICABLE (never a kill) in mutant mode
  if [ "$FASTFAIL" = 1 ]; then echo "LAYER-NA: $*"; else ko "$*"; fi; }
want() { # want <label> <rc> <check> <status> [rule]: after run
  local label=$1 rc=$2 chk=$3 st=$4 rule=${5:-}
  [ "$RC" -eq "$rc" ] || { ko "$label: rc=$RC want $rc"; return; }
  grep -qx "CHECK $chk $st" <<<"$OUT" || { ko "$label: no line 'CHECK $chk $st'"; return; }
  if [ -n "$rule" ]; then
    grep -Eq "^(FAIL|ADVISE) $chk .* $rule: " <<<"$OUT" || { ko "$label: no finding with rule $rule"; return; }
    [ "$(grep -Ec "^(FAIL|ADVISE) $chk " <<<"$OUT")" -eq 1 ] || { ko "$label: more than one finding line"; return; }
  fi
  ok; }
E8DIR="$ROOT/tests/review"
e8_table() { # GENERATED e8 boundary tables checked against the independent oracle (rule text: script header, e-userpath e8)
  local fn=prcvx mode run lst names exp got other nexp nc sk
  command -v python3 >/dev/null 2>&1 || { ko "e8-table: python3 missing (BLIND, test dependency)"; return; }
  python3 -I "$E8DIR/e8_golden.py" >"$T/e8-golden.log" 2>&1 && ok || ko "e8-golden: $(tail -n 2 "$T/e8-golden.log" | tr '\n' ' ')"
  for mode in main ext mixed; do
    local d="$T/e8gen-$mode" n1=$fn n2=$fn args=()
    [ "$mode" = mixed ] && { fn=Qxv7; n1=$fn; n2=$fn; }  # upper case AND digit in the name (R6-02): a name-side case fold is no identity here
    args=(gen "$d" "$fn")
    [ "$mode" = ext ] && { args+=(--ext ab-ab); n2=ab-ab; }
    [ "$mode" = mixed ] && args+=(--base)  # the mixed-case name needs the case dimension only: the deep dimensions run once, in main
    mkdir -p "$d"
    GEN_AVOID="$U" GEN_MAXLEN=4060 python3 -I "$E8DIR/e8_gen.py" "${args[@]}" >"$d/gen.log" 2>&1 || { ko "e8-$mode: generator failed: $(tail -n 1 "$d/gen.log")"; continue; }
    for run in A B; do
      mk "e8-$mode-$run"; lst="$d/run_$run.nul"
      python3 -I "$E8DIR/e8_gen.py" mk "$R" "$lst" "$d/created_$run.nul" >"$d/mk_$run.log" 2>&1 || { ko "e8-$mode-$run: file creation failed"; continue; }
      # R6-06: a cell the filesystem refused shrinks the table silently; the count is a test line and any skip FAILS unless allowed
      sk=$(sed -n 's/.*skipped=\([0-9]*\).*/\1/p' "$d/mk_$run.log")
      echo "e8-$mode-$run: cells created: $(sed -n 's/.*created=\([0-9]*\).*/\1/p' "$d/mk_$run.log") skipped: ${sk:-?}"
      if [ "${sk:-x}" != 0 ] && [ "${PRC_E8_ALLOW_SKIP:-0}" != 1 ]; then ko "e8-$mode-$run: skipped cells=${sk:-unreadable} (the filesystem refused some paths; the table shrank: set PRC_E8_ALLOW_SKIP=1 only on a host known to refuse them)"; continue; fi
      cm "x$TR"; XENV=(USER="$n1" LOGNAME="$n2"); run
      names=$(printf '%s\n%s\n%s\n' "$U" "$n1" "$n2" | awk '!s[$0]++')
      exp=$(ORACLE_NAMES="$names" python3 -I "$E8DIR/e8_oracle.py" "$d/created_$run.nul" 2>/dev/null | sort)
      nexp=$(grep -c . <<<"$exp"); nc=$(tr -cd '\0' <"$d/created_$run.nul" | wc -c)
      got=$(grep '^FAIL e-userpath ' <<<"$OUT" | sed -E 's/^(FAIL e-userpath .*) (e[0-9]+): .*/\1 \2/' | sort); exp=$(sed 's/^/FAIL e-userpath /; s/$/ e8/' <<<"$exp")
      [ "$nexp" -gt 0 ] || exp=""
      other=$(grep -E '^(FAIL|BLIND|ADVISE) ' <<<"$OUT" | grep -vc '^FAIL e-userpath ')
      if [ "$nc" -lt "$([ "$mode" = ext ] && echo 1 || echo 50)" ] || [ "$nexp" -eq 0 ]; then ko "e8-$mode-$run: BLIND (cells=$nc, expected findings=$nexp: an empty table or oracle proves nothing)"
      elif [ "$got" = "$exp" ] && [ "$other" -eq 0 ] && [ "$RC" -eq 1 ]; then ok
      else ko "e8-$mode-$run: finding set differs from the oracle (rc=$RC other=$other expected=$nexp got=$(grep -c . <<<"$got")): $(diff <(printf '%s\n' "$exp") <(printf '%s\n' "$got") | head -n 3 | tr '\n' ' ')"; fi
    done
  done
}
needle_e8_cross() { # N3 (R6-03): the e8 cases of the script's own needle checked against the oracle: bad ones flagged, the good one has the name and is NOT flagged
  local pair nm want d line n names; names=$U
  for pair in n_e8:1 n_e8_dot:1 n_e8_dash:1 n_e8_dir:1 n_good_e8path:0; do
    nm=${pair%:*}; want=${pair#*:}; d="$T/n3-$nm"; mkdir -p "$d/r"
    line=$(grep -m1 "^$nm() " "${S:-$SUT}")
    [ -n "$line" ] || { ko "needle-e8-cross: $nm not found in the script"; continue; }
    ( r="$d/r"; NU=$U; NTR=; nc() { :; }; eval "$line"; "$nm" ) >/dev/null 2>&1
    ( cd "$d/r" && find . -type f -printf '%P\0' ) >"$d/list.nul"
    n=$(ORACLE_NAMES="$names" python3 -I "$E8DIR/e8_oracle.py" "$d/list.nul" 2>/dev/null | grep -c .)
    if [ "$want" = 1 ]; then [ "$n" -ge 1 ] && ok || ko "needle-e8-cross: $nm is not flagged by the oracle"
    else { [ "$n" -eq 0 ] && grep -qaF "$U" "$d/list.nul"; } && ok || ko "needle-e8-cross: $nm must contain the name and not be flagged by the oracle"; fi
  done
}
scen() {
  mkdir -p "$T/home"
  mk good; echo y >"$R/n.txt"; cm "chore: ok$TR"; run; want good-all 0 b-trailer PASS
  grep -qx "VERDICT: PASS" <<<"$OUT" && ok || ko "good verdict"
  mk a1; echo y >"$R/n.txt"; G add -A; GIT_COMMITTER_EMAIL=c@example.invalid G -c user.email= commit -q -m "x$TR" 2>/dev/null; run; want a1 1 a-email FAIL a1
  mk b1; echo y >"$R/n.txt"; cm "x"$'\nRoadmap-Item: CON-PENDING-X\nCo-Authored-By: T <t@example.invalid>'; run; want b1 1 b-trailer FAIL b1
  mk b2; echo y >"$R/n.txt"; cm "x$TR"$'\nfree text'; run; want b2 1 b-trailer FAIL b2
  mk b3; echo y >"$R/n.txt"; cm "x"$'\n\nCo-Authored-By: T <t@example.invalid>'; run; want b3 1 b-trailer FAIL b3
  mk b4; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: CON-PENDING-X\nRoadmap-Item: CON-PENDING-Y\nCo-Authored-By: T <t@example.invalid>'; run; want b4 1 b-trailer FAIL b4
  mk b5; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: nonsense\nCo-Authored-By: T <t@example.invalid>'; run; want b5 1 b-trailer FAIL b5
  mk b6; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: CON-PENDING-X\nSigned-off-by: T <t@example.invalid>\nCo-Authored-By: T <t@example.invalid>'; run; want b6 1 b-trailer FAIL b6
  mk b7; echo y >"$R/n.txt"; cm "x"$'\n\nCo-Authored-By: T <t@example.invalid>\nRoadmap-Item: CON-PENDING-X'; run; want b7 1 b-trailer FAIL b7
  mk b-realid; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: CON-123\nCo-Authored-By: T <t@example.invalid>'; run; want b-realid 0 b-trailer PASS
  mk b-lower; echo y >"$R/n.txt"; cm "x"$'\n\nroadmap-item:CON-123\nco-authored-by: T <t@example.invalid>'; run; want b-lower 0 b-trailer PASS
  mk b-merge; G checkout -q -b feat; echo y >"$R/n.txt"; cm "x$TR"; G checkout -q -; echo z >"$R/m.txt"; cm "y$TR"
  G merge -q --no-ff -m "merge feat" feat 2>/dev/null; run; want b-merge 0 b-trailer PASS
  mk c-advisory; echo "$UNF" >"$R/n.txt"; cm "x$TR"; run; want c-advisory 0 c-unfiled ADVISE c1
  mk c1; echo "$UNF" >"$R/n.txt"; cm "x$TR"; run --strict-unfiled; want c1 1 c-unfiled FAIL c1
  mk c2; echo y >"$R/n.txt"; cm "x $UNF$TR"; run --strict-unfiled; want c2 1 c-unfiled FAIL c2
  mk d1; printf '# O\n\n**Revision:** 3\n**Last modified:** 2026-02-01T00:00:00Z\n\nz\n' >"$R/docs/old.md"; cm "x$TR"; run; want d1 1 d-docrev FAIL d1
  mk d2; printf '# O\n\n| Field | Value |\n| --- | --- |\n| Revision | 3 |\n| Last modified | 2026-02-01T00:00:00Z |\n\nz\n' >"$R/docs/oldt.md"; cm "x$TR"; run; want d2 1 d-docrev FAIL d2
  mk d3; printf '# New\n\nno header\n' >"$R/docs/new.md"; cm "x$TR"; run; want d3 1 d-docrev FAIL d3
  mk d4; printf '# O\n\nbody only\n' >"$R/docs/old.md"; cm "x$TR"; run
  { [ "$RC" -eq 1 ] && grep -Eq '^FAIL d-docrev .* d3: ' <<<"$OUT" && grep -Eq '^FAIL d-docrev .* d4: ' <<<"$OUT"; } && ok || ko "d4: want d3 and d4 findings (rc=$RC)"
  mk d-bumped-bold; printf '# O\n\n**Revision:** 4\n**Last modified:** 2026-02-01T00:00:00Z\n\nz\n' >"$R/docs/old.md"; cm "x$TR"; run; want d-bumped-bold 0 d-docrev PASS
  mk d-bumped-table; printf '# O\n\n| Field | Value |\n| --- | --- |\n| Revision | 4 |\n| Last modified | 2026-02-01T00:00:00Z |\n\nz\n' >"$R/docs/oldt.md"; cm "x$TR"; run; want d-bumped-table 0 d-docrev PASS
  mk rename; G mv docs/old.md docs/renamed.md; printf '# O\n\n**Revision:** 4\n**Last modified:** 2026-02-01T00:00:00Z\n\nz\n' >"$R/docs/renamed.md"; cm "x$TR"; run; want rename 0 d-docrev PASS
  mk rename-pure; echo "same content" >"$R/old name.txt"; cm "x1$TR"; G tag -f base >/dev/null; G mv "old name.txt" "new name.txt"; cm "x2$TR"; printf 'old name.txt\n' >"$T/manr"; run --manifest "$T/manr"; want rename-pure 1 g-manifest FAIL g1
  mk blind-wins; echo "<<<<<<< x" >"$R/c.txt"; printf '# D\n\nbody\n' >"$R/docs/nohdr.md"; cm "x$TR"
  S0="${S:-$SUT}"; BS="$T/blindscript"; mkdir -p "$BS/scripts/review"; ln -s "$ROOT/scripts/lib" "$BS/scripts/lib"; ln -s "$ROOT/scripts/testing" "$BS/scripts/testing"
  sed 's#^SCAFFOLD=.*#SCAFFOLD=/nonexistent/scaffold.py#' "$S0" >"$BS/scripts/review/pre_review_checklist.sh"
  S="$BS/scripts/review/pre_review_checklist.sh"; run
  { [ "$RC" -eq 2 ] && grep -q '^VERDICT: BLIND' <<<"$OUT" && grep -q '^FAIL f-conflict' <<<"$OUT"; } && ok || ko "blind-wins: want rc 2, VERDICT BLIND and the f-conflict finding still shown (rc=$RC)"
  S="$S0"
  mk e1; echo "/home/$U/p" >"$R/n.txt"; cm "x$TR"; run; want e1 1 e-userpath FAIL e1
  grep -q "$U" <<<"$OUT" && ko "e1 leaked the username in the output" || ok
  mk e2; echo "/Users/$U/p" >"$R/n.txt"; cm "x$TR"; run; want e2 1 e-userpath FAIL e2
  mk e3; echo "/srv/h/$U/p" >"$R/n.txt"; cm "x$TR"; XENV=(HOME="/srv/h/$U"); run; want e3 1 e-userpath FAIL e3
  mk e4; echo y >"$R/n.txt"; cm "x see /home/$U/p$TR"; run; want e4 1 e-userpath FAIL e4
  mk e5; echo "mail $U@example.invalid" >"$R/n.txt"; cm "x$TR"; run; want e5 1 e-userpath FAIL e5
  mk e6; echo "see ~$U/x" >"$R/n.txt"; cm "x$TR"; run; want e6 1 e-userpath FAIL e6
  mk e7; printf 'see C:\\Users\\%s\\x\n' "$U" >"$R/n.txt"; cm "x$TR"; run; want e7 1 e-userpath FAIL e7
  mk e8; echo ok >"$R/x_${U}_y.txt"; cm "x$TR"; run; want e8 1 e-userpath FAIL e8
  mk e-boundary; echo "/home/${U}2/p" >"$R/n.txt"; cm "x$TR"; run; want e-boundary 0 e-userpath PASS
  mk e5-left-boundary; echo "mail x${U}@example.invalid" >"$R/n.txt"; cm "x$TR"; run; want e5-left-boundary 0 e-userpath PASS
  mk e8-boundary; echo ok >"$R/x${U}y.txt"; cm "x$TR"; run; want e8-boundary 0 e-userpath PASS
  e8_table
  needle_e8_cross
  mk e8-bare; echo ok >"$R/$U"; cm "x$TR"; run; want e8-bare 1 e-userpath FAIL e8
  mk e8-start; echo ok >"$R/$U.pub"; cm "x$TR"; run; want e8-start 1 e-userpath FAIL e8
  mk e8-dash; echo ok >"$R/$U-notes.txt"; cm "x$TR"; run; want e8-dash 1 e-userpath FAIL e8
  mk b-coauth-mixed; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: CON-PENDING-X\nCo-Authored-by: T <t@example.invalid>'; run; want b-coauth-mixed 0 b-trailer PASS
  mk b-coauth-upper; echo y >"$R/n.txt"; cm "x"$'\n\nRoadmap-Item: CON-PENDING-X\nCO-AUTHORED-BY: T <t@example.invalid>'; run; want b-coauth-upper 0 b-trailer PASS
  mk b-merge-subject; echo y >"$R/n.txt"; cm "Merge branch 'x' of nowhere"; run; want b-merge-subject 1 b-trailer FAIL b1
  mk f-tabname; printf '%s a\n' "$MO" >"$R/a"$'\t'"b.txt"; cm "x$TR"; run; want f-tabname 1 f-conflict FAIL f1
  mk f-lfname; printf '%s a\n' "$MO" >"$R/a"$'\n'"b.txt"; cm "x$TR"; run; want f-lfname 1 f-conflict FAIL f1
  mk e-user-override; echo "/home/$U/p" >"$R/n.txt"; cm "x$TR"; XENV=(USER=someoneelse LOGNAME=someoneelse); run; want e-user-override 1 e-userpath FAIL e1
  mk e-user-unset; echo "/home/$U/p" >"$R/n.txt"; cm "x$TR"; XUNSET=(-u USER -u LOGNAME); run; want e-user-unset 1 e-userpath FAIL e1
  mk e-tmp-home; echo "files go to /tmp/scratch" >"$R/n.txt"; cm "x$TR"; XENV=(HOME=/tmp); run; want e-tmp-home 0 e-userpath PASS
  mk f1; printf '%s a\n' "$MO" >"$R/n.txt"; cm "x$TR"; run; want f1 1 f-conflict FAIL f1
  mk f2; printf '%s b\n' "$MC" >"$R/n.txt"; cm "x$TR"; run; want f2 1 f-conflict FAIL f2
  mk f3; printf '%s\n' "$MD" >"$R/n.txt"; cm "x$TR"; run; want f3 1 f-conflict FAIL f3
  mk f4; printf '%s a\n%s\n' "$MO" "$MM" >"$R/n.txt"; cm "x$TR"; run
  { [ "$RC" -eq 1 ] && grep -Eq '^FAIL f-conflict .* f1: ' <<<"$OUT" && grep -Eq '^FAIL f-conflict .* f4: ' <<<"$OUT"; } && ok || ko "f4: want f1 and f4 findings (rc=$RC)"
  mk f-setext; printf 'Title\n%s\n' "$MM" >"$R/n.md"; cm "x$TR"; run; want f-setext 0 f-conflict PASS
  mk f-eight; printf '<%s a\n' "$MO" >"$R/n.txt"; cm "x$TR"; run; want f-eight 1 f-conflict FAIL f1
  mk f-crlf; printf '%s\r\n' "$MO" >"$R/n.txt"; cm "x$TR"; run; want f-crlf 1 f-conflict FAIL f1
  mk f-spaced; mkdir -p "$R/my dir"; printf '%s a\n' "$MO" >"$R/my dir/my notes.txt"; cm "x$TR"; run; want f-spaced 1 f-conflict FAIL f1
  grep -q 'my dir/my notes.txt:1 ' <<<"$OUT" && ok || ko "f-spaced: path or line number missing in the finding"
  mk f-bpath; mkdir -p "$R/b"; printf '%s\n' "$MM" >"$R/b/x.txt"; printf '%s a\n' "$MO" >"$R/x.txt"; cm "x$TR"; run; want f-bpath 1 f-conflict FAIL f1
  if grep -q ' f4: ' <<<"$OUT"; then ko "f-bpath: b/x.txt was merged into x.txt (double prefix strip)"; else ok; fi
  mk g1; echo y >"$R/n.txt"; cm "x$TR"; printf 'docs/\n' >"$T/man1"; run --manifest "$T/man1"; want g1 1 g-manifest FAIL g1
  mk g-inside; echo y >"$R/n.txt"; cm "x$TR"; printf 'n.txt\n# c\n' >"$T/man2"; run --manifest "$T/man2"; want g-inside 0 g-manifest PASS
  mk g-dirprefix; mkdir -p "$R/sub"; echo y >"$R/sub/a.txt"; cm "x$TR"; printf 'sub/\n' >"$T/man3"; run --manifest "$T/man3"; want g-dirprefix 0 g-manifest PASS
  mk g-unreadable; echo y >"$R/n.txt"; cm "x$TR"; run --manifest "$T/nope"; want g-unreadable 2 g-manifest BLIND
  mk blind-over-fail; echo y >"$R/n.txt"; G add -A; GIT_COMMITTER_EMAIL=c@example.invalid G -c user.email= commit -q -m "x$TR" 2>/dev/null
  run --manifest "$T/nope"; want blind-over-fail 2 a-email FAIL a1
  grep -qx "VERDICT: BLIND" <<<"$OUT" && ok || ko "blind-over-fail: verdict is not BLIND"
  mk empty; run; want empty-range 2 a-email BLIND
  mk badhead; run --head nonexistent; [ "$RC" -eq 2 ] && ok || ko "bad head ref must be BLIND (rc=$RC)"
  R="$T/notrepo"; mkdir -p "$R"; run; [ "$RC" -eq 2 ] && ok || ko "non repo must be BLIND (rc=$RC)"
  OUT=$(bash "${S:-$SUT}" --base 2>&1); RC=$?; { [ "$RC" -eq 2 ] && grep -qx "VERDICT: BLIND" <<<"$OUT"; } && ok || ko "usage error must print a BLIND verdict (rc=$RC)"
  OUT=$(bash "${S:-$SUT}" --help 2>&1); RC=$?
  { [ "$RC" -eq 0 ] && grep -q 'Checks and rule ids' <<<"$OUT" && ! grep -q 'git-env-hermetic' <<<"$OUT"; } && ok || ko "--help must print the header and no code"
  mk tmprel; echo y >"$R/n.txt"; cm "x$TR"; mkdir -p "$T/reltmp"
  OUT=$(cd "$T" && env HOME="$T/home" TMPDIR=reltmp bash "${S:-$SUT}" --repo "$R" --base base --no-needle 2>&1); RC=$?
  { [ "$RC" -eq 0 ] && [ -z "$(ls "$T/reltmp")" ]; } && ok || ko "relative TMPDIR: rc=$RC or a temp dir leaked"
  # the needle on a FRESH known-good repo must pass; a script with one broken rule must turn BLIND (kills a dead needle)
  mk needle-good; echo y >"$R/n.txt"; cm "x$TR"
  OUT=$(env HOME="$T/home" bash "${S:-$SUT}" --repo "$R" --base base 2>&1); RC=$?
  { [ "$RC" -eq 0 ] && grep -q '^NEEDLE all rules discriminate' <<<"$OUT"; } && ok || ko "needle on a good repo (rc=$RC)"
  printf 'n.txt\n' >"$T/manneedle"; OUT=$(env HOME="$T/home" bash "${S:-$SUT}" --repo "$R" --base base --manifest "$T/manneedle" 2>&1); RC=$?
  { [ "$RC" -eq 0 ] && grep -q '^NEEDLE all rules discriminate' <<<"$OUT" && grep -q '^CHECK g-manifest PASS' <<<"$OUT"; } && ok || ko "needle with a user --manifest must not go BLIND (rc=$RC)"
  # needle internals (layered mutations of the script copy): a failing good case, a wrong rule, a failed case setup
  nlay() { # nlay <name> <sed expr...>: layered copy of the script, then the needle run on a good repo
    local nm=$1; shift; local d="$T/lay_$nm"; mkdir -p "$d/scripts/review"; ln -s "$ROOT/scripts/lib" "$d/scripts/lib"; ln -s "$ROOT/scripts/testing" "$d/scripts/testing"
    local e; local args=(); for e in "$@"; do args+=(-e "$e"); done
    sed "${args[@]}" "${S:-$SUT}" >"$d/scripts/review/pre_review_checklist.sh"
    if cmp -s "${S:-$SUT}" "$d/scripts/review/pre_review_checklist.sh"; then layer_na "needle-$nm: layered sed did not apply"; return 1; fi
    OUT=$(env HOME="$T/home" bash "$d/scripts/review/pre_review_checklist.sh" --repo "$R" --base base 2>&1); RC=$?; return 0; }
  mk nl-good; echo y >"$R/n.txt"; cm "x$TR"
  if nlay goodfail 's/(!rb||bc(post,"\[A-Za-z0-9_-\]"))/1/'; then
    { [ "$RC" -eq 2 ] && grep -q '^BLIND needle n_good_boundary' <<<"$OUT"; } && ok || ko "needle-goodfail: a broken rule must give BLIND rc 2 (rc=$RC)"; fi
  if nlay setupfail 's#git -C "\$r" init -q 2>/dev/null || return 1#git -C "$r" init --no-such-flag-x 2>/dev/null || return 1#'; then
    { [ "$RC" -eq 2 ] && grep -q '^BLIND needle .* setup failed' <<<"$OUT"; } && ok || ko "needle-setupfail: a failed case setup must give BLIND rc 2 (rc=$RC)"; fi
  if nlay wrongrule 's/if \[ "\$n" -eq 0 \] || \[ "\$s" -eq 0 \]; then printf/if [ "$n" -eq 0 ]; then printf/'; then
    { [ "$RC" -eq 2 ] && grep -q '^BLIND needle b-trailer rule b1' <<<"$OUT"; } && ok || ko "needle-wrongrule: a wrong rule id must give BLIND rc 2 (rc=$RC)"; fi
  mk redact; echo ok >"$R/x_${U}_y.txt"; cm "x$TR"; printf 'other\n' >"$T/manred"; run --manifest "$T/manred"
  grep -q "$U" <<<"$OUT" && ko "a changed path carrying the account name was printed unredacted" || ok
  nfp="$T/nfp"; mkdir -p "$nfp/scripts/review"; ln -s "$ROOT/scripts/lib" "$nfp/scripts/lib"; ln -s "$ROOT/scripts/testing" "$nfp/scripts/testing"
  sed 's/\[ -n "\$e" \] || printf/true || printf/' "${S:-$SUT}" >"$nfp/scripts/review/pre_review_checklist.sh"
  if cmp -s "${S:-$SUT}" "$nfp/scripts/review/pre_review_checklist.sh"; then layer_na "needle-failure-path: layered rule break did not apply"
  else OUT=$(env HOME="$T/home" bash "$nfp/scripts/review/pre_review_checklist.sh" --repo "$R" --base base 2>&1); RC=$?
    { [ "$RC" -eq 2 ] && grep -q '^BLIND needle a-email rule a1' <<<"$OUT" && grep -qx 'VERDICT: BLIND' <<<"$OUT"; } && ok || ko "needle-failure-path: a broken rule must give BLIND rc 2 (rc=$RC)"; fi
}
# generated from the script's own rule list (header block "Checks and rule ids"): the class is closed, not per mutant
rule_ids() { sed -n '/^# Checks and rule ids/,/^# Outputs/p' "$SUT" | grep -oE '\b[a-g][0-9]\b' | sort -u; }
inj_expr() { # inj_expr <check id>: the check also reports an extra rule (zz) on every bad needle case
  local e; e=$(cat <<'EOF'
s#else RES\[\$id\]=PASS; DETAIL\[\$id\]=""; fi#&; [ "$id" = CHK ] \&\& [[ "$w" == */needle/w_n_[a-g][0-9] ]] \&\& { RES[$id]=FAIL; DETAIL[$id]="${DETAIL[$id]}"$'\\n'"$(printf "inj\\tzz\\tinjected")"; }#
EOF
); printf '%s' "${e//CHK/$1}"; }
scen_needle() {
  mkdir -p "$T/home"; local rules rid c sx
  rules=$(rule_ids)
  [ "$(printf '%s\n' "$rules" | wc -l)" -ge 27 ] && ok || ko "rule list derived from the script header is too short"
  for rid in $(grep -oE '^n_[a-g][0-9]\(\)' "$SUT" | sed 's/^n_//; s/()//'); do
    grep -qx "$rid" <<<"$rules" && ok || ko "needle case n_$rid has no rule $rid in the header list"; done
  mk nl-gen; echo y >"$R/n.txt"; cm "x$TR"
  # ONE layered copy neuters every bad needle case (header rule ids plus the extra e8 cases); needle() does not stop at
  # the first failure, so ONE needle run must report BLIND for every one of them
  local ids="$rules e8_dot e8_dash e8_dir" exprs=() lf
  for rid in $ids; do
    if ! grep -q "^n_$rid() " "$SUT"; then ko "rule $rid has no needle case function n_$rid"; continue; fi
    exprs+=("$(printf 's#^n_%s() {.*$#n_%s() { echo ok >"$r/ok.txt"; nc "chore: x$NTR"; }#' "$rid" "$rid")")
  done
  if nlay neut-all "${exprs[@]}"; then
    lf="$T/lay_neut-all/scripts/review/pre_review_checklist.sh"
    [ "$RC" -eq 2 ] && grep -qx 'VERDICT: BLIND' <<<"$OUT" && ok || ko "needle-neut-all: neutered needle cases must give BLIND rc 2 (rc=$RC)"
    for rid in $ids; do
      grep -qxF "n_$rid() { echo ok >\"\$r/ok.txt\"; nc \"chore: x\$NTR\"; }" "$lf" || { layer_na "needle-neut-$rid: layered edit did not apply"; continue; }
      grep -qF "(n_$rid):" <<<"$OUT" && ok || ko "needle-neut-$rid: a needle case that no longer fails must give BLIND naming n_$rid"
    done
  fi
  # ONE layered copy injects an extra rule id (zz) for every check on every bad needle case
  exprs=(); for c in a-email b-trailer c-unfiled d-docrev e-userpath f-conflict g-manifest; do exprs+=("$(inj_expr "$c")"); done
  if nlay inj-all "${exprs[@]}"; then
    for c in a-email b-trailer c-unfiled d-docrev e-userpath f-conflict g-manifest; do
      grep -Eq "^BLIND needle $c rule .*: got FAIL rules '[^']*zz'" <<<"$OUT" && ok || ko "needle-inj-$c: an extra rule id on a bad case must give BLIND (exact rule set)"
      if [ "$c" != g-manifest ]; then grep -q "check $c expected PASS" <<<"$OUT" && ok || ko "needle-inj-$c: another check firing on a bad case must give BLIND (isolation)"; fi
    done
  fi
}
new_tree() { T=$(mktemp -d "$TB/run.XXXXXX"); }
# PRC_MODE: baseline (default: what the full-suite runner runs as this unit) | mutants | all.
# PRC_SHARD=i/n (mutants only): replay the i-th of n shards of the mutant list (name order, round robin); n must not exceed the
#   number of E* controls (6), so every shard holds at least one equivalent control, which the kill accounting needs.
# PRC_MUT_FILTER='GLOB GLOB ..' (diagnostics): replay only mutants whose name starts with one of the globs; the result line then says FILTERED.
# PRC_JOBS: parallel mutant replays, default and maximum 2 (host load, 12.6 and 12.12).
# PRC_BUDGET: wall-clock seconds this run may take (default 780, below the 900 s unit cap): over it the run FAILS with a
#   TIMING message and the mutants not replayed are listed, so the unit cap is never the first signal (R5-03).
MODE=${PRC_MODE:-baseline}; JOBS=${PRC_JOBS:-2}; SHARD=${PRC_SHARD:-1/1}; MFILTER=${PRC_MUT_FILTER:-}; BUDGET=${PRC_BUDGET:-780}
case "$MODE" in all|baseline|mutants) ;; *) echo "TEST-FAIL: PRC_MODE must be all, baseline or mutants"; exit 2;; esac
case "$JOBS" in 1|2) ;; *) JOBS=2;; esac
case "$SHARD" in [1-9]/[1-9]) SH_I=${SHARD%/*}; SH_N=${SHARD#*/}; [ "$SH_I" -le "$SH_N" ] || { echo "TEST-FAIL: PRC_SHARD $SHARD"; exit 2; };; *) echo "TEST-FAIL: PRC_SHARD must be i/n"; exit 2;; esac
case "$BUDGET" in ''|*[!0-9]*) echo "TEST-FAIL: PRC_BUDGET must be seconds"; exit 2;; esac
T0=$SECONDS
FAILN=0
# ---- part 1: baseline ----
if [ "$MODE" != mutants ]; then
new_tree; FASTFAIL=0; S="$SUT"
( scen; scen_needle ) >"$TB/baseline.log" 2>&1
BASE_OK=$(grep -c '^OK$' "$TB/baseline.log"); BASE_FAIL=$(grep -c '^TEST-FAIL' "$TB/baseline.log")
grep '^TEST-FAIL' "$TB/baseline.log" || true
grep '^e8-.*cells created' "$TB/baseline.log" || true  # R6-06: the created/skipped count of every e8 table is a visible line
echo "baseline scenarios passed: $BASE_OK ; failed: $BASE_FAIL ; wall time $((SECONDS-T0)) s"
FAILN=$BASE_FAIL
fi
# ---- part 2: mutants (replayed JOBS at a time, each in its own tree; results collected per mutant) ----
if [ "$MODE" != baseline ]; then
mkdir -p "$TB/res"
mut_one() { # mut_one <file>: writes $TB/res/<name> = status|expected|result|by ; runs in a background subshell
  local m=$1 name exp MT by res; name=$(basename "$m" .sed)
  case "$name" in E*) exp=survive;; *) exp=kill;; esac
  MT="$TB/mut_$name"; mkdir -p "$MT/scripts/review"; ln -s "$ROOT/scripts/lib" "$MT/scripts/lib"; ln -s "$ROOT/scripts/testing" "$MT/scripts/testing"
  sed -f "$m" "$SUT" >"$MT/scripts/review/pre_review_checklist.sh"
  if cmp -s "$SUT" "$MT/scripts/review/pre_review_checklist.sh"; then echo "bad|$exp|-|mutant $name does not change the script" >"$TB/res/$name"; return; fi
  bash -n "$MT/scripts/review/pre_review_checklist.sh" 2>/dev/null || { echo "bad|$exp|-|mutant $name is not valid bash" >"$TB/res/$name"; return; }
  new_tree; FASTFAIL=1; S="$MT/scripts/review/pre_review_checklist.sh"
  ( scen; scen_needle ) >"$TB/mut_$name.log" 2>&1
  by=$(grep -m1 '^TEST-FAIL' "$TB/mut_$name.log" | cut -c1-70)
  if [ -n "$by" ]; then res=KILLED; by="scenario: ${by#TEST-FAIL: }"; else res=SURVIVED; by="-"; fi
  echo "ok|$exp|$res|$by" >"$TB/res/$name"
}
# the mutants of this run: the filter, then the shard (round robin in name order)
MUTS=(); k=0  # E* controls are shared out like the others: with 6 E* files every shard of 6 has at least one
for m in "$ROOT/tests/review/mutants"/*.sed; do
  [ -e "$m" ] || continue; name=$(basename "$m" .sed)
  if [ -n "$MFILTER" ]; then hit=0; for g in $MFILTER; do case "$name" in $g*) hit=1;; esac; done; [ "$hit" = 1 ] || continue; fi
  k=$((k+1)); [ $(( (k-1) % SH_N + 1 )) -eq "$SH_I" ] && MUTS+=("$m")
done
NOTRUN=()
nrun=0
for m in "${MUTS[@]}"; do
  if [ $((SECONDS-T0)) -ge "$BUDGET" ]; then NOTRUN+=("$(basename "$m" .sed)"); continue; fi
  ( mut_one "$m" ) &
  nrun=$((nrun+1)); if [ "$nrun" -ge "$JOBS" ]; then wait -n; nrun=$((nrun-1)); fi
done
wait
if [ "${#NOTRUN[@]}" -gt 0 ]; then echo "TEST-FAIL: TIMING budget of $BUDGET s exceeded after $((SECONDS-T0)) s; not replayed: ${NOTRUN[*]}"; FAILN=$((FAILN+1)); fi
KILLED=0; TOTAL=0; SURV_OK=0; SURV_TOTAL=0
echo "mutant kill table (name | expected | result | killed by)"
for m in "${MUTS[@]}"; do
  name=$(basename "$m" .sed); case " ${NOTRUN[*]} " in *" $name "*) continue;; esac
  IFS='|' read -r st exp res by <"$TB/res/$name" || { echo "TEST-FAIL: mutant $name left no result"; FAILN=$((FAILN+1)); continue; }
  if [ "$st" = bad ]; then echo "TEST-FAIL: $by"; FAILN=$((FAILN+1)); continue; fi
  if [ "$exp" = kill ]; then
    TOTAL=$((TOTAL+1))
    if [ "$res" = KILLED ]; then KILLED=$((KILLED+1)); else echo "TEST-FAIL: mutant $name SURVIVED"; FAILN=$((FAILN+1)); fi
  else
    SURV_TOTAL=$((SURV_TOTAL+1))
    if [ "$res" = SURVIVED ]; then SURV_OK=$((SURV_OK+1)); else echo "TEST-FAIL: equivalent mutant $name was reported KILLED"; FAILN=$((FAILN+1)); fi
  fi
  echo "  $name | $exp | $res | $by"
done
echo "real mutants killed: $KILLED/$TOTAL ; equivalent controls surviving: $SURV_OK/$SURV_TOTAL ; shard $SHARD ; wall time $((SECONDS-T0)) s"
{ [ "$TOTAL" -gt 0 ] && [ "$SURV_TOTAL" -gt 0 ]; } || { [ -n "$MFILTER" ] && [ $((TOTAL+SURV_TOTAL)) -gt 0 ]; } || { echo "TEST-FAIL: no mutants or no equivalent control found"; FAILN=$((FAILN+1)); }
fi
PART="part run: $MODE"; [ "$MODE" != mutants ] || PART="$PART, shard $SHARD"; [ -z "$MFILTER" ] || PART="$PART, FILTERED to $MFILTER"
[ "$MODE" = all ] || PART="$PART (the whole verdict needs the baseline unit and every mutant shard: tests/test_pre_review_checklist.sh and tests/test_pre_review_checklist_mutants_1.sh to _6.sh)"
[ "$FAILN" -eq 0 ] && { echo "RESULT: PASS ($PART)"; exit 0; } || { echo "RESULT: FAIL ($PART)"; exit 1; }
