#!/usr/bin/env bash
# tests/release/test_con446_fix4.sh - regression tests of the CON-446/516/517 round-3 review fix round 4 (findings N5-N8 of the review of 2026-12-21).
# Class (section 11.4.289(C)): GATE-LOGIC tests of the landing-check judge and its two phase-A base checks, real sandbox, real git on a clone of TREE.
#   N5 a markdown comment or code fence hides the README badge row / the CHANGELOG version heading from a renderer while the line reader takes it (false PASS, end to end)
#   N6 a lone CR in a gate file hides an ambient read from the gate-env census (python universal newlines vs bash)   N7 the OPDEC id regex anchors   N8 judge guard reads the HEAD, tab/CR gate names
# Usage: bash tests/release/test_con446_fix4.sh        (TREE=<repo root whose runner files are tested>, default: this repository)
# Exit 0 all pass, 1 a case failed, 2 the sandbox is unavailable. Prints "RESULT: pass=N fail=M skip=K".
# guardrails:allow test harness: the only delete is safe_rm_rf of the mktemp scratch
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
TREE="${TREE:-$ROOT}"
pass=0; fail=0; skip=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
W="$(mktemp -d "${TMPDIR:-/tmp}/con446_fix4.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && chmod -R u+w "$W" 2>/dev/null; [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)
command -v bwrap >/dev/null 2>&1 || { echo "SKIP no bubblewrap on this host: the judge is BLIND by design (no weaker mode)"; echo "RESULT: pass=0 fail=0 skip=1"; exit 2; }

sx_mk() { # sx_mk <name> [rows...]: fresh repo R holding the runner files of TREE with the fixture's DRIFT_CHECKS; BASEC
  R="$W/$1"; shift; mkdir -p "$R"; "${G[@]}" init -q "$R"; mkdir -p "$R/scripts/release/lib" "$R/scripts/lib" "$R/scripts/chk"
  cp "$TREE/scripts/release/lib/ldc_judge.sh" "$TREE/scripts/release/lib/ldc_sandbox.sh" "$R/scripts/release/lib/"
  cp "$TREE/scripts/lib/safe_rm.sh" "$TREE/scripts/lib/protected_paths.list" "$R/scripts/lib/"
  local rows=("$@"); [ "${#rows[@]}" -gt 0 ] || rows=("strict|scripts/chk/strict.sh||scripts/chk/")
  python3 -I - "$TREE/scripts/release/lib/landing_drift_checks.sh" "$R/scripts/release/lib/landing_drift_checks.sh" "${rows[@]}" <<'PY'
import sys,re
src=open(sys.argv[1]).read(); rows=sys.argv[3:]
new="DRIFT_CHECKS=(\n"+"".join('  "%s"\n'%r for r in rows)+")\n"
open(sys.argv[2],'w').write(re.sub(r'DRIFT_CHECKS=\(\n.*?\n\)\n',lambda m:new,src,count=1,flags=re.S))
PY
  printf '#!/usr/bin/env bash\nroot=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done\n. "$(dirname "$0")/lib.sh"\nstrict "$root" || { echo "stale" >&2; exit 1; }\nexit 0\n' > "$R/scripts/chk/strict.sh"
  printf 'strict() { [ ! -e "$1/STALE" ]; }\n' > "$R/scripts/chk/lib.sh"
  [ -z "${SX_PRE:-}" ] || ( cd "$R" && eval "$SX_PRE" )
  ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"
}
sx_commit() { ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m "${1:-cand}" ); }
rg() { git -C "$R" "$@"; }
rlog() { echo "$*"; }
sx_run() { # sx_run [accept list] [reviewed]: LRC, EV
  EV="$W/ev_$$_$RANDOM"; XT="$W/xt_$RANDOM"; mkdir -p "$EV" "$XT"; local head; head="$(git -C "$R" rev-parse HEAD)"
  ( . "$R/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=rg LDC_LOG=rlog LDC_REF="${SX_REF:-refs/heads/main}"; DRIFT_TIMEOUT="${SX_TIMEOUT:-60}"
    LDC_CALLER_FILE="$ROOT/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh
    export TMPDIR="$XT"
    ldc_run "$R" "$BASEC" "$head" "$EV" "${1:-}" "${2:-$head}" ) >"$EV/out" 2>&1; LRC=$?
}
sx_row() { awk -F '\t' -v c="$1" -v f="$2" '$1==c {print $f}' "${3:-$EV/drift_checks.tsv}" 2>/dev/null | head -1; }
head_of() { git -C "$R" rev-parse HEAD; }
pyrep() { python3 -I - "$1" "$2" "$3" <<'PY2' || { echo "MUTANT NOT APPLIED: $1"; exit 1; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(1)
open(p,'w').write(s.replace(o,n))
PY2
}

NL=$'\n'
CL="$W/realclone"; git clone -q --no-hardlinks "$TREE" "$CL" 2>/dev/null; HC="$(git -C "$CL" rev-parse HEAD)"
cg() { git -C "$CL" "$@"; }
real_run() { # real_run <repo> <base> <head>
  EV="$W/ev_$RANDOM"; XT="$W/xt_$RANDOM"; mkdir -p "$EV" "$XT"
  # host-limit: test-fixture per-command wall-clock cap of 300 s on this one fixture invocation so a hang fails the test, not the suite
  ( . "$1/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=cg LDC_LOG=rlog LDC_REF=HEAD DRIFT_TIMEOUT=300
    LDC_CALLER_FILE="$1/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh; export TMPDIR="$XT"
    ldc_run "$1" "$2" "$3" "$EV" "" "$3" ) >"$EV/out" 2>&1; LRC=$?
}
readme_row() { # readme_row <file> <row>: replace the badge row (first non-empty line after the first '# ' heading)
  python3 -I - "$1" "$2" <<'PY'
import sys
p,want=sys.argv[1],sys.argv[2]; L=open(p).read().split('\n')
h=next(i for i,l in enumerate(L) if l.startswith('# '))
j=next(i for i in range(h+1,len(L)) if L[i].strip())
L[j]=want; open(p,'w').write('\n'.join(L))
PY
}

# ---------------------------------------------------------------- N5: README comment/fence hides the badge row (the review PoC, end to end through ldc_run)
n5_readme() { # n5_readme <forge|fence|dup|plain>: README.md = tip README (stale visible row) with the TRUE computed row hidden / duplicated / absent
  printf '#!/usr/bin/env bash\nexit 0\n' > "$CL/scripts/gates/cm_zz_unpaired.sh"   # the truth changes (an unpaired gate); recreated: reset --hard + clean removes it
  local want; want="$(bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --print 2>/dev/null)"
  git -C "$CL" show "$HC:README.md" > "$CL/README.md"   # redpin: not-a-red-builder fixture setup: README of the sandbox clone read at its own commit, not a pre-fix RED artifact
  case "$1" in
    forge) { printf '<!--\n# badge\n%s\n-->\n' "$want"; cat "$CL/README.md"; } > "$W/rd" && mv "$W/rd" "$CL/README.md" ;;
    fence) { printf '```\n# badge\n%s\n```\n' "$want"; cat "$CL/README.md"; } > "$W/rd" && mv "$W/rd" "$CL/README.md" ;;
    dupf) { printf '%s\n\n' "$(sed -n '1,2p' "$CL/README.md")" > "$W/rd"; printf '%s\n\n' "$want" >> "$W/rd"; sed -n '3,$p' "$CL/README.md" >> "$W/rd"; mv "$W/rd" "$CL/README.md"; } ;;
    dup) { cat "$CL/README.md"; printf '\n%s\n' "$want"; } > "$W/rd" && mv "$W/rd" "$CL/README.md"; readme_row "$CL/README.md" "$want" ;;
  esac
}
for mode in forge fence dup dupf plain; do
  n5_readme "$mode"; ( cd "$CL" && "${G[@]}" add -A && "${G[@]}" commit -q -m "n5 $mode" ); n5_readme "$mode"; ( cd "$CL" && "${G[@]}" add -A && "${G[@]}" commit -q --amend -m "n5 $mode" )
  bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --check >"$W/n5.out" 2>&1; lrc=$?
  real_run "$CL" "$HC" "$(cg rev-parse HEAD)"
  case "$mode" in
    plain) chk "N5 control (no comment, visible row stale): local --check is a mismatch (rc 1)" "$lrc" 1; chk "N5 control: ldc_run rc 1" "$LRC" 1 ;;
    *) chk "N5 $mode: local --check refuses the README (rc 2, BLIND)" "$lrc" 2
       chk "N5 $mode: ldc_run is never PASS (rc is not 0)" "$([ "$LRC" -ne 0 ] && echo nonzero || echo zero)" nonzero
       chk "N5 $mode: the badges row is not PASS" "$([ "$(sx_row badges 5)" = PASS ] && echo PASS || echo notpass)" notpass ;;
  esac
  ( cd "$CL" && "${G[@]}" reset -q --hard "$HC" && "${G[@]}" clean -qfd )
done
# the refusal says why
n5_readme forge; bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --check >"$W/n5f.out" 2>&1
grep -q "first non-empty line is not the '# ' heading" "$W/n5f.out" && ok "N5 the refusal names the first-line rule" || bad "N5 the refusal text is wrong: $(head -c 200 "$W/n5f.out")"
git -C "$CL" checkout -q -- README.md; rm -f -- "${CL:?}/scripts/gates/cm_zz_unpaired.sh"
# golden-FALSE: the live README passes --check (no false refusal)
chk "N5 golden-FALSE: the live README still passes --check" "$(bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --check >/dev/null 2>&1; echo $?)" 0
# a blank line before the heading is not refused (first NON-EMPTY line)
{ printf '\n\n'; cat "$CL/README.md"; } > "$W/rd" && mv "$W/rd" "$CL/README.md"
chk "N5 golden-FALSE: blank lines before the H1 are not refused" "$(bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --check >/dev/null 2>&1; echo $?)" 0
git -C "$CL" checkout -q -- README.md
# CHANGELOG facts level: a comment or a fence before the first '## ' heading would flip VERSION / VERSION_STATE
for kind in comment fence; do
  if [ "$kind" = comment ]; then pre=$'<!--\n## helixconstitution-v99 — 2026-12-21 — final release\n-->'; else pre=$'```\n## helixconstitution-v99 — 2026-12-21 — final release\n```'; fi
  { printf '%s\n' "$pre"; cat "$CL/CHANGELOG.md"; } > "$W/cl" && mv "$W/cl" "$CL/CHANGELOG.md"
  bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --facts >"$W/n5c.facts" 2>"$W/n5c.err"; chk "N5 a $kind before the first CHANGELOG heading: --facts is BLIND (rc 2)" "$?" 2
  grep -q '^VERSION=helixconstitution-v99' "$W/n5c.facts" && bad "N5 the forged version came out of the CHANGELOG $kind" || ok "N5 no forged VERSION from a CHANGELOG $kind"
  git -C "$CL" checkout -q -- CHANGELOG.md
done
chk "N5 golden-FALSE: the live CHANGELOG still gives facts (rc 0)" "$(bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --facts >/dev/null 2>&1; echo $?)" 0

# ---------------------------------------------------------------- N6: a lone CR in a gate file hides an ambient read from the census
printf '#!/usr/bin/env bash\necho hi\r#"$ZZ_UNLISTED_AMBIENT_READ"\nexit 0\n' > "$CL/scripts/gates/cm_zz_cr.sh"
bash "$TREE/scripts/gates/cm_gate_env_reads_allowlisted.sh" --root "$CL" >"$W/n6.out" 2>&1; n6rc=$?
chk "N6 a CR inside a gate body is never PASS (rc is not 0)" "$([ "$n6rc" -ne 0 ] && echo nonzero || echo zero)" nonzero
grep -q '^VERDICT: PASS' "$W/n6.out" && bad "N6 VERDICT: PASS on a CR-hidden ambient read" || ok "N6 no PASS verdict"
python3 -I "$TREE/scripts/gates/lib/gate_env_census.py" --root "$CL" --closure "$CL/scripts/gates/cm_zz_cr.sh" >/dev/null 2>"$W/n6c.err"; chk "N6 gate_env_census.py: a CR in a censused file is BLIND (rc 2)" "$?" 2
grep -q 'carriage return' "$W/n6c.err" && ok "N6 the refusal names the carriage return" || bad "N6 the refusal does not name it"
printf '#!/usr/bin/env bash\necho hi\n#"$ZZ_UNLISTED_AMBIENT_READ"\nexit 0\n' > "$CL/scripts/gates/cm_zz_cr.sh"
bash "$TREE/scripts/gates/cm_gate_env_reads_allowlisted.sh" --root "$CL" >"$W/n6k.out" 2>&1; chk "N6 golden-FALSE: the same text with a real newline (a true comment) is PASS (rc 0)" "$?" 0
rm -f -- "${CL:?}/scripts/gates/cm_zz_cr.sh"

# ---------------------------------------------------------------- N8b: a TAB or a CR in a gate NAME is refused with the control-character message (R7)
for ctl in "$(printf '\t')" "$(printf '\r')"; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$CL/scripts/gates/cm_zz${ctl}x.sh"
  bash "$TREE/scripts/gates/cm_gate_env_reads_allowlisted.sh" --root "$CL" >"$W/n8b.out" 2>&1; rc8=$?
  chk "N8 a $(printf '%s' "$ctl" | od -An -c | tr -d ' ') in a gate name is BLIND (rc 2)" "$rc8" 2
  grep -q "control character" "$W/n8b.out" && ok "N8 the refusal for $(printf '%s' "$ctl" | od -An -c | tr -d ' ') names the control character" || bad "N8 the refusal text lacks 'control character' ($(head -c 160 "$W/n8b.out"))"
  rm -f -- "${CL:?}/scripts/gates/cm_zz${ctl}x.sh"
done

# ---------------------------------------------------------------- N7: the OPDEC id is anchored at both ends
for bad_id in "xOPDEC-2026-12-21-test" "OPDEC-2026-12-21-test bad" "OPDEC-2026-12-21-test${NL}x"; do
  SX_PRE="pyrep scripts/release/lib/ldc_sandbox.sh 'MemorySwapMax=0 -p TasksMax' 'MemorySwapMax=1M -p TasksMax' && pyrep scripts/release/lib/ldc_sandbox.sh 'LDC_SB_PRLIMIT_DECISION=\"\"' 'LDC_SB_PRLIMIT_DECISION=\"$bad_id\"'"
  sx_mk n7; : >"$R/x"; sx_commit; sx_run; SX_PRE=""
  chk "N7 the decision id '$(printf '%s' "$bad_id" | tr '\n' '|')' is refused: fallback stays BLIND (rc 2)" "$LRC" 2
done

# ---------------------------------------------------------------- N8a: the judge guard reads the HEAD, not the reviewed head (reviewed differs from head)
sx_mk n8a; : >"$R/clean"; sx_commit; REVC="$(head_of)"
: > "$R/zz_ctl$(printf '\t')name"; sx_commit ctl
sx_run "" "$REVC"
chk "N8 control character only in the head (reviewed head is clean): global row FAIL-path-name" "$(sx_row all 5)" FAIL-path-name

echo "RESULT: pass=$pass fail=$fail skip=$skip"
[ "$fail" -eq 0 ] || exit 1
exit 0
