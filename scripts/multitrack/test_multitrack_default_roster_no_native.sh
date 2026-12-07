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
    env -u MT_ALIAS_ROSTER -u MT_ALLOW_NATIVE_CLAUDE_ALIASES "$@" MT_SCRIPTS_DIR="$DIR" MT_CONFIG="$WORK/cfg.yaml" \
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
  for v in true TRUE yes 01 2 0 "" " 1"; do
    d=$(list "$ORCH" "MT_ALLOW_NATIVE_CLAUDE_ALIASES=$v")
    [ -z "$(natives_in "$d")" ] && ok "opt-in value '$v' does NOT enable natives" || bad "opt-in value '$v' enabled natives"
  done
  d=$(list "$ORCH" "MT_ALIAS_ROSTER=claude2:native,deepseek:provider")
  case " $d" in *" claude2 "*) ok "explicit MT_ALIAS_ROSTER is operator data and honoured" ;; *) bad "explicit roster not honoured: $d" ;; esac
  # paired mutation: put natives back into the default -> test must detect it
  sed 's/ALIASES:-}" = "1" \]; then/ALIASES:-}" != "zzz" ]; then/' "$ORCH" > "$WORK/mut.sh"
  if cmp -s "$ORCH" "$WORK/mut.sh"; then bad "mutation did not apply (blind)"; else
    dm=$(list "$WORK/mut.sh"); [ -n "$(natives_in "$dm")" ] && ok "paired mutation (native re-added to default) is detected by the same probe" || bad "mutation survived"; fi
fi
echo "RESULT: pass=$PASS fail=$FAIL mode=RED_MODE=$RED_MODE"
[ "$FAIL" -eq 0 ]
