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
        MT_ALIAS_DIR="$WORK/ad.$$.$RANDOM" bash "$_o" aliases 2>&1 | awk 'NR>1{print $1}' | sort | tr '\n' ' '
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
  d=$(list "$ORCH" "MT_ALIAS_ROSTER=claude2:native,deepseek:provider")
  case " $d" in *" claude2 "*) ok "explicit MT_ALIAS_ROSTER is operator data and honoured" ;; *) bad "explicit roster not honoured: $d" ;; esac
  # config `aliases:` forms are honoured (M11: ignoring the block must be detected) - incl. the scalar form the docs show
  { cat "$WORK/cfg.yaml"; printf 'aliases:\n  - claude2:native\n  - zeta:provider\n'; } > "$WORK/cfg_scalar.yaml"
  d=$(CFG="$WORK/cfg_scalar.yaml" list "$ORCH")
  [ "$d" = "claude2 zeta " ] && ok "config scalar form 'aliases: - claude2:native' honoured exactly" || bad "config scalar form gave: '$d'"
  { cat "$WORK/cfg.yaml"; printf 'aliases:\n  - name: claude3\n    kind: native\n  - name: omega\n    kind: provider\n'; } > "$WORK/cfg_nk.yaml"
  d=$(CFG="$WORK/cfg_nk.yaml" list "$ORCH")
  [ "$d" = "claude3 omega " ] && ok "config name/kind form honoured exactly" || bad "config name/kind form gave: '$d'"
  # m-3 (round 2): every accepted spelling parses to the same roster; an unaccepted one is rejected LOUDLY on stderr
  list_err() {  # $1 orch, $2 cfg ; prints roster on stdout, stderr to $WORK/err.txt
    env -u MT_ALIAS_ROSTER -u MT_ALLOW_NATIVE_CLAUDE_ALIASES MT_SCRIPTS_DIR="$DIR" MT_CONFIG="$2" MT_ALIAS_DIR="$WORK/ad.$$.$RANDOM" \
        bash "$1" aliases 2>"$WORK/err.txt" | awk 'NR>1{print $1}' | sort | tr '\n' ' '
  }
  for form in 'yaml mapping|  - claude2: native\n  - zeta: provider' 'quoted|  - "claude2:native"\n  - '"'"'zeta:provider'"'"'' 'upper-case kind|  - claude2:Native\n  - zeta:PROVIDER'; do
    nm=${form%%|*}; { cat "$WORK/cfg.yaml"; printf 'aliases:\n'"${form#*|}"'\n'; } > "$WORK/cfg_form.yaml"
    d=$(list_err "$ORCH" "$WORK/cfg_form.yaml"); [ "$d" = "claude2 zeta " ] && ok "config form '$nm' parsed exactly" || bad "config form '$nm' gave: '$d'"
  done
  { cat "$WORK/cfg.yaml"; printf 'aliases: [claude2:native, zeta:provider]\n'; } > "$WORK/cfg_flow.yaml"
  d=$(list_err "$ORCH" "$WORK/cfg_flow.yaml"); [ "$d" = "claude2 zeta " ] && ok "config flow-list form parsed exactly" || bad "config flow-list gave: '$d'"
  { cat "$WORK/cfg.yaml"; printf 'aliases:\n  - claude2:weird\n  - zeta:provider\n'; } > "$WORK/cfg_weird.yaml"
  d=$(list_err "$ORCH" "$WORK/cfg_weird.yaml")
  [ "$d" = "zeta " ] && grep -q "rejected" "$WORK/err.txt" && ok "OM2: an unknown kind is REJECTED (not coerced) and reported on stderr" || bad "OM2: unknown kind gave '$d' / stderr: $(head -c 200 "$WORK/err.txt")"
  sed 's/ || (k!="native" \&\& k!="provider")//' "$ORCH" > "$WORK/mut_om2.sh"
  cmp -s "$ORCH" "$WORK/mut_om2.sh" && bad "OM2 mutation did not apply (blind)" || { dm=$(list_err "$WORK/mut_om2.sh" "$WORK/cfg_weird.yaml"); [ "$dm" != "zeta " ] && ok "OM2 (any kind accepted) detected" || bad "OM2 survived"; }
  sed 's/^            if (line ~ \/\^\[ \\t\]\*-\[ \\t\]\*\/ \&\& line !~ .*$/            if (0) {/' "$ORCH" > "$WORK/mut_om3.sh"
  cmp -s "$ORCH" "$WORK/mut_om3.sh" && bad "OM3 mutation did not apply (blind)" || { dm=$(list_err "$WORK/mut_om3.sh" "$WORK/cfg_scalar.yaml"); [ "$dm" != "claude2 zeta " ] && ok "OM3 (scalar-entry handler disabled) detected" || bad "OM3 survived"; }
  # M11: ignore the config block
  sed 's/fromcfg=$(_roster_from_config)/fromcfg=""/' "$ORCH" > "$WORK/mut_cfg.sh"
  cmp -s "$ORCH" "$WORK/mut_cfg.sh" && bad "M11 mutation did not apply (blind)" || { dm=$(CFG="$WORK/cfg_scalar.yaml" list "$WORK/mut_cfg.sh"); [ "$dm" != "claude2 zeta " ] && ok "M11 (config aliases ignored) detected" || bad "M11 survived"; }
  # M10b: accept trailing whitespace in the opt-in value
  sed 's/\${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-}" = "1"/${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-x}" = "1"/;s/"\${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-x}" = "1"/"${MT_ALLOW_NATIVE_CLAUDE_ALIASES%% *}" = "1"/' "$ORCH" > "$WORK/mut_ws.sh"
  cmp -s "$ORCH" "$WORK/mut_ws.sh" && bad "M10b mutation did not apply (blind)" || { dm=$(list "$WORK/mut_ws.sh" "MT_ALLOW_NATIVE_CLAUDE_ALIASES=1 yes"); [ -n "$(natives_in "$dm")" ] && ok "M10b (whitespace-tolerant opt-in) detected by spelling probe" || bad "M10b survived: '$dm'"; }
  # paired mutation: put natives back into the default -> test must detect it
  sed 's/ALIASES:-}" = "1" \]; then/ALIASES:-}" != "zzz" ]; then/' "$ORCH" > "$WORK/mut.sh"
  if cmp -s "$ORCH" "$WORK/mut.sh"; then bad "mutation did not apply (blind)"; else
    dm=$(list "$WORK/mut.sh"); [ -n "$(natives_in "$dm")" ] && ok "paired mutation (native re-added to default) is detected by the same probe" || bad "mutation survived"; fi
fi
echo "RESULT: pass=$PASS fail=$FAIL mode=RED_MODE=$RED_MODE"
[ "$FAIL" -eq 0 ]
