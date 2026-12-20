#!/bin/bash
# test_multitrack_default_roster_no_native.sh
#   Operator decision D20 (2026-12-03, CRITICAL): never use or trigger the Claude Toolkit
#   native aliases claude1..claude5 (shared quota with other projects).  The orchestrator's
#   built-in DEFAULT roster must therefore NOT contain claude1..5 unless the operator sets
#   MT_ALLOW_NATIVE_CLAUDE_ALIASES=1 (exactly "1").  An explicit MT_ALIAS_ROSTER / config
#   `aliases:` block is operator-declared data and stays honoured.
#   RED_MODE=1 : run against the PRE-FIX orchestrator (git show of the parent state) -> defect present
#   RED_MODE=0 : run against the working orchestrator -> defect absent, plus paired mutation.
#   Hermetic: isolated MT_ALIAS_DIR, temp tracks-only config; no network, no model calls.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR; do unset "$_v"; done
DIR=$(cd "$(dirname "$0")" && pwd)
ORCH="${ORCH_UNDER_TEST:-$DIR/multitrack_alias_orchestrator.sh}"
RED_MODE=${RED_MODE:-0}
WORK=$(mktemp -d "${TMPDIR:-/tmp}/drn.XXXXXX") || exit 2
trap 'rm -rf "${WORK:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $1"; }
cat > "$WORK/cfg.yaml" <<'Y'
schema_version: 1
host:
  hostname: drn-host
tracks:
  - id: track-1
    role: main
    branch: main
    mount: /tmp/drn/track1
Y
list() {  # $1 orch ; rest = env assignments
    _o=$1; shift
    env -u MT_ALIAS_ROSTER -u MT_ALLOW_NATIVE_CLAUDE_ALIASES "$@" MT_SCRIPTS_DIR="$DIR" MT_CONFIG="${CFG:-$WORK/cfg.yaml}" \
        MT_ALIAS_DIR="$WORK/ad.$$.$RANDOM" bash "$_o" aliases 2>/dev/null | awk 'NR>1{print $1}' | sort | tr '\n' ' '
}
natives_in() { for n in claude1 claude2 claude3 claude4 claude5; do case " $1" in *" $n "*) printf '%s ' "$n";; esac; done; }

for it in 1 2 3; do
  d=$(list "$ORCH")
  nn=$(natives_in "$d")
  # control needle: a provider known to be in the default roster must be visible (instrument can see)
  case " $d" in *" deepseek "*) ok "[it$it] control needle: provider 'deepseek' visible in default roster" ;; *) bad "[it$it] control needle missing: instrument blind: '$d'" ;; esac
  if [ -z "$nn" ]; then ok "[it$it] default roster has no claude1..5"; else
     [ "$RED_MODE" = 1 ] && ok "[it$it] RED reproduced: default roster contains natives: $nn" || bad "[it$it] default roster contains natives: $nn"; fi
done
if [ "$RED_MODE" = 0 ]; then
  d=$(list "$ORCH" MT_ALLOW_NATIVE_CLAUDE_ALIASES=1)
  [ "$(natives_in "$d")" = "claude1 claude2 claude3 claude4 " ] && ok "opt-in =1 re-enables claude1..4 (documented set)" || bad "opt-in =1 gave: $d"
  for v in true TRUE yes 01 2 0 "" " 1" "1 " "1	x" "1 yes" "1x" "11" "1
"; do
    d=$(list "$ORCH" "MT_ALLOW_NATIVE_CLAUDE_ALIASES=$v")
    [ -z "$(natives_in "$d")" ] && ok "opt-in value $(printf %q "$v") does NOT enable natives" || bad "opt-in value $(printf %q "$v") enabled natives"
  done
  # D20 filter (T2, OD-3 conservative reading): an explicit roster naming claude1..5 is filtered unless the opt-in is
  # exactly 1, and the drop is named on stderr.  (Replaces the round-4 assertion "explicit MT_ALIAS_ROSTER is operator data
  # and honoured", which pinned the NEW-3 bypass.)
  d=$(list "$ORCH" "MT_ALIAS_ROSTER=claude2:native,deepseek:provider")
  [ "$d" = "deepseek " ] && ok "explicit MT_ALIAS_ROSTER naming claude2 without the opt-in: claude2 dropped, deepseek kept" || bad "explicit roster without opt-in gave: '$d'"
  e=$(env -u MT_ALLOW_NATIVE_CLAUDE_ALIASES MT_ALIAS_ROSTER=claude2:native,deepseek:provider MT_SCRIPTS_DIR="$DIR" MT_CONFIG="$WORK/cfg.yaml" MT_ALIAS_DIR="$WORK/ad.e" bash "$ORCH" aliases 2>&1 >/dev/null)
  case "$e" in *"D20: alias claude2 dropped"*) ok "the D20 drop is named on stderr" ;; *) bad "D20 drop not named on stderr: '$e'" ;; esac
  d=$(list "$ORCH" "MT_ALIAS_ROSTER=claude2:native,deepseek:provider" MT_ALLOW_NATIVE_CLAUDE_ALIASES=1)
  [ "$d" = "claude2 deepseek " ] && ok "explicit roster with opt-in exactly 1 is honoured" || bad "explicit roster with opt-in gave: '$d'"
  for bad_env in claude2 "claude2:weird" "claude2:native,claude2:provider" " "; do
    env -u MT_ALLOW_NATIVE_CLAUDE_ALIASES MT_ALIAS_ROSTER="$bad_env" MT_SCRIPTS_DIR="$DIR" MT_CONFIG="$WORK/cfg.yaml" MT_ALIAS_DIR="$WORK/ad.b" bash "$ORCH" aliases >"$WORK/o.b" 2>"$WORK/e.b"; rb=$?
    [ "$rb" != 0 ] && [ ! -s "$WORK/o.b" ] && grep -q "MT_ALIAS_ROSTER rejected" "$WORK/e.b" && ok "m5-2: MT_ALIAS_ROSTER=$(printf %q "$bad_env") rejected, nothing listed" || bad "m5-2: MT_ALIAS_ROSTER=$(printf %q "$bad_env") gave rc=$rb out=$(cat "$WORK/o.b")"
  done
  # config `aliases:` forms are honoured (M11: ignoring the block must be detected) - incl. the scalar form the docs show
  { cat "$WORK/cfg.yaml"; printf 'aliases:\n  - claude2:native\n  - zeta:provider\n'; } > "$WORK/cfg_scalar.yaml"
  d=$(CFG="$WORK/cfg_scalar.yaml" list "$ORCH")
  [ "$d" = "zeta " ] && ok "config naming claude2 without the opt-in: D20 drops claude2" || bad "config without opt-in gave: '$d'"
  d=$(CFG="$WORK/cfg_scalar.yaml" list "$ORCH" MT_ALLOW_NATIVE_CLAUDE_ALIASES=1)
  [ "$d" = "claude2 zeta " ] && ok "config scalar form 'aliases: - claude2:native' honoured exactly" || bad "config scalar form gave: '$d'"
  { cat "$WORK/cfg.yaml"; printf 'aliases:\n  - name: claude3\n    kind: native\n  - name: omega\n    kind: provider\n'; } > "$WORK/cfg_nk.yaml"
  d=$(CFG="$WORK/cfg_nk.yaml" list "$ORCH" MT_ALLOW_NATIVE_CLAUDE_ALIASES=1)
  [ "$d" = "claude3 omega " ] && ok "config name/kind form honoured exactly" || bad "config name/kind form gave: '$d'"
  # IR4-2 (round 4): STRICT fail-closed grammar.  Every spelling is either parsed EXACTLY or the orchestrator exits non-zero
  # naming the line ("rejected (line N)"); nothing falls back to the default roster and nothing is dropped silently.
  # Cases P1..P14 are the reviewer's round-4 probes (rv4 parserprobe), kept verbatim in their YAML body.
  run_cfg() {  # $1 orch, $2 cfg -> $WORK/out.txt (roster names), $WORK/err.txt, echo rc
    # opt-in set: this suite checks the GRAMMAR end to end through the orchestrator, not the D20 filter
    env -u MT_ALIAS_ROSTER MT_ALLOW_NATIVE_CLAUDE_ALIASES=1 MT_SCRIPTS_DIR="$DIR" MT_CONFIG="$2" MT_ALIAS_DIR="$WORK/ad.$$.$RANDOM" \
        bash "$1" aliases >"$WORK/raw.txt" 2>"$WORK/err.txt"; _rc=$?
    awk 'NR>1{print $1}' "$WORK/raw.txt" | sort | tr '\n' ' ' > "$WORK/out.txt"; echo "$_rc"
  }
  CASES='scalar|aliases:\n  - claude2:native\n  - zeta:provider|ok:claude2 zeta
yaml mapping item|aliases:\n  - claude2: native\n  - zeta: provider|ok:claude2 zeta
quoted|aliases:\n  - "claude2:native"\n  - '"'"'zeta:provider'"'"'|ok:claude2 zeta
upper-case kind|aliases:\n  - claude2:Native\n  - zeta:PROVIDER|ok:claude2 zeta
flow list|aliases: [claude2:native, zeta:provider]|ok:claude2 zeta
P2 flow list without a space|aliases:[claude2:native, zeta:provider]|ok:claude2 zeta
column-0 sequence|aliases:\n- claude2:native\n- zeta:provider|ok:claude2 zeta
P5 kind before name|aliases:\n  - kind: native\n    name: claude3\n  - kind: provider\n    name: zeta|ok:claude3 zeta
P6 flow mapping|aliases:\n  - {name: claude3, kind: native}\n  - zeta:provider|ok:claude3 zeta
P7 hyphenated key ends the block|aliases:\n  - zeta:provider\nexcluded-list:\n  - claude2:native|ok:zeta
P9 CRLF line ends|aliases:\r\n  - claude2:native\r\n  - zeta:provider\r|ok:claude2 zeta
P10 inline name, kind|aliases:\n  - name: claude3, kind: native\n  - zeta:provider|ok:claude3 zeta
P14 quoted kind|aliases:\n  - name: "claude3"\n    kind: "Native"|ok:claude3
comments and blank lines|aliases:\n  # note\n\n  - claude2:native  # x\n  - zeta:provider|ok:claude2 zeta
P1 mapping without a list|aliases:\n  claude2: native\n  zeta: provider|rej:10:not a sequence item
P3 flow list over two lines|aliases: [claude2:native,\n  zeta:provider]|rej:9:flow list must open
P4 block entry without kind|aliases:\n  - name: claude3\n  - name: zeta\n    kind: provider|rej:10:without kind
P8 empty flow list|aliases: []|rej:9:empty aliases list
P11 duplicate alias|aliases:\n  - claude2:native\n  - claude2:provider|rej:11:duplicate
P12 tab indentation|aliases:\n\t- claude2:native\n\t- zeta:provider|rej:10:tab
P13 aliases nested under another key|multitrack:\n  aliases:\n    - claude2:native|rej:10:top-level
unknown kind|aliases:\n  - claude2:weird\n  - zeta:provider|rej:10:kind must be
scalar without kind|aliases:\n  - zeta:provider\n  - claude2|rej:11:
scalar value|aliases: foo|rej:9:must be followed
second aliases key|aliases:\n  - zeta:provider\naliases:\n  - claude2:native|rej:11:second
empty block|aliases:\nexcluded_aliases: []|rej:9:no entries
unterminated flow mapping|aliases:\n  - {name: claude3, kind: native|rej:10:flow mapping
unknown mapping key|aliases:\n  - name: claude3\n    kinds: native|rej:11:unknown key
mapping without name|aliases:\n  - kind: native|rej:10:without name'
  grammar_suite() {  # $1 orch ; echoes "<good> <badcase-names...>" via globals GOOD/BADS
    GOOD=0; BADS=""
    while IFS= read -r c; do
      nm=${c%%|*}; rest=${c#*|}; body=${rest%|*}; want=${rest##*|}
      { cat "$WORK/cfg.yaml"; printf "$body"'\n'; } > "$WORK/cfg_case.yaml"
      rc=$(run_cfg "$1" "$WORK/cfg_case.yaml"); got=$(cat "$WORK/out.txt")
      case "$want" in
        ok:*) if [ "$rc" = 0 ] && [ "$got" = "${want#ok:} " ] && ! grep -q rejected "$WORK/err.txt"; then GOOD=$((GOOD+1)); else BADS="$BADS [$nm rc=$rc got='$got']"; fi ;;
        rej:*) w=${want#rej:}; wl=${w%%:*}; wm=${w#*:}; [ "$wm" = "$w" ] && wm=""
               if [ "$rc" != 0 ] && [ -z "$got" ] && grep -q "rejected (line $wl): .*$wm" "$WORK/err.txt"; then GOOD=$((GOOD+1)); else BADS="$BADS [$nm rc=$rc got='$got' err=$(head -c 120 "$WORK/err.txt" | tr '\n' ' ')]"; fi ;;
      esac
    done <<EOF
$CASES
EOF
  }
  NCASES=$(printf '%s\n' "$CASES" | wc -l)
  grammar_suite "$ORCH"
  [ -z "$BADS" ] && ok "IR4-2: all $NCASES config spellings parsed exactly or rejected with their line number ($GOOD/$NCASES)" || bad "IR4-2 grammar: $GOOD/$NCASES; wrong:$BADS"
  # paired mutations of the grammar: each MUST break at least one case (exact fixed-string replacement, count==1 enforced)
  mutate() {  # $1 old $2 new $3 out -> 0 applied once
    python3 -I -c 'import sys,pathlib; s=pathlib.Path(sys.argv[1]).read_text(); o,n=sys.argv[2],sys.argv[3]
if s.count(o)!=1: sys.exit(3)
pathlib.Path(sys.argv[4]).write_text(s.replace(o,n))' "$ORCH" "$1" "$2" "$3"
  }
  # The awk-grammar mutants OM2, OM4, OM5, OM6, OM7, OM9, OM10 moved WITH the grammar to
  # scripts/multitrack/test_multitrack_roster_module.sh (T1), where each must die by its named pinning case.
  # OM8 stays here: it targets the orchestrator's own handling of a rejected block.
  for mu in 'OM8 a rejected block falls back silently|            3) echo "FATAL: the aliases: block of|            3) recs=$(printf "%s\\n" $DEFAULT_ROSTER | tr ":" "\\t") ;; 33) echo "FATAL: the aliases: block of'; do
    mn=${mu%%|*}; r=${mu#*|}; mo=${r%%|*}; mw=${r#*|}
    mo=$(printf '%s' "$mo" | sed 's/\\|/|/g'); mw=$(printf '%s' "$mw" | sed 's/\\|/|/g')
    if mutate "$mo" "$mw" "$WORK/mut_g.sh"; then
      case "$mn" in
        OM8*) grammar_suite "$WORK/mut_g.sh"; [ -n "$BADS" ] && ok "$mn: detected by the grammar cases" || bad "$mn: SURVIVED" ;;
      esac
    else bad "$mn: mutation did not apply (blind)"; fi
  done
  # M11: ignore the config block
  sed 's/recs=$(mt_roster_from_config "$ORCH_CFG"); _rc=$?/recs=""; _rc=4/' "$ORCH" > "$WORK/mut_cfg.sh"
  cmp -s "$ORCH" "$WORK/mut_cfg.sh" && bad "M11 mutation did not apply (blind)" || { dm=$(CFG="$WORK/cfg_scalar.yaml" list "$WORK/mut_cfg.sh" MT_ALLOW_NATIVE_CLAUDE_ALIASES=1); [ "$dm" != "claude2 zeta " ] && ok "M11 (config aliases ignored) detected" || bad "M11 survived"; }
  # OD20: the D20 filter removed from the orchestrator -> an explicit claude2 is listed without the opt-in
  if mutate ' | mt_roster_d20_filter | ' ' | ' "$WORK/mut_d20.sh"; then
    dm=$(list "$WORK/mut_d20.sh" "MT_ALIAS_ROSTER=claude2:native,deepseek:provider")
    [ -n "$(natives_in "$dm")" ] && ok "OD20 D20 filter removed: detected (claude2 listed without the opt-in)" || bad "OD20 SURVIVED: '$dm'"
  else bad "OD20 mutation did not apply (blind)"; fi
  # Two layers keep natives out of the default: the DEFAULT_ROSTER opt-in and the D20 filter (T2).  A mutant of one layer
  # is masked by the other, so the default-layer mutants below run on a copy WITHOUT the filter ($WORK/nof.sh); the
  # control proves that copy alone still lists no natives (the default layer holds by itself).
  sed 's/ | mt_roster_d20_filter | / | /' "$ORCH" > "$WORK/nof.sh"
  cmp -s "$ORCH" "$WORK/nof.sh" && bad "filter-strip did not apply (blind)" || { dn=$(list "$WORK/nof.sh"); [ -z "$(natives_in "$dn")" ] && ok "control: without the D20 filter the default layer alone lists no natives" || bad "control: default layer alone lists natives: $dn"; }
  ORCH_NOF="$WORK/nof.sh"
  # M10b: accept trailing whitespace in the opt-in value
  sed 's/\${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-}" = "1"/${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-x}" = "1"/;s/"\${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-x}" = "1"/"${MT_ALLOW_NATIVE_CLAUDE_ALIASES%% *}" = "1"/' "$ORCH_NOF" > "$WORK/mut_ws.sh"
  cmp -s "$ORCH_NOF" "$WORK/mut_ws.sh" && bad "M10b mutation did not apply (blind)" || { dm=$(list "$WORK/mut_ws.sh" "MT_ALLOW_NATIVE_CLAUDE_ALIASES=1 yes"); [ -n "$(natives_in "$dm")" ] && ok "M10b (whitespace-tolerant opt-in) detected by spelling probe" || bad "M10b survived: '$dm'"; }
  # paired mutation: put natives back into the default -> test must detect it
  sed 's/ALIASES:-}" = "1" \]; then/ALIASES:-}" != "zzz" ]; then/' "$ORCH_NOF" > "$WORK/mut.sh"
  if cmp -s "$ORCH_NOF" "$WORK/mut.sh"; then bad "mutation did not apply (blind)"; else
    dm=$(list "$WORK/mut.sh"); [ -n "$(natives_in "$dm")" ] && ok "paired mutation (native re-added to default) is detected by the same probe" || bad "mutation survived"; fi
fi
echo "RESULT: pass=$PASS fail=$FAIL mode=RED_MODE=$RED_MODE"
[ "$FAIL" -eq 0 ]
