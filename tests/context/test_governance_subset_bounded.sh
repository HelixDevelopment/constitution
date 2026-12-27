#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_governance_subset_bounded.sh - suite for `governance_subset.py select --fallback bounded` (context plan WP3).
# Purpose : the default fallback stays the superset; --fallback bounded selects the always_core, the matched rules and the
#           must anchors of the action class table, never the whole corpus; verify re-derives it; unreadable or
#           dangling class tables fail closed (exit 4); a resolved item is unchanged by the flag (golden-FALSE).
# Usage   : bash tests/context/test_governance_subset_bounded.sh      Env GS overrides the tool path (RED run).
# Side-effects: writes only inside a mktemp -d directory it removes.
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REAL="$(cd "$H/../.." && pwd)"
GS="${GS:-$REAL/scripts/fastcycle/context/governance_subset.py}"
FX="$REAL/scripts/fastcycle/tests/fixtures/governance_subset"
IDX="$REAL/constitution_index.yaml"; AC="$REAL/config/context/action_classes.json"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); printf 'ok   %s\n' "$1"; }
bad() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }
chk() { [ "$2" = "$3" ] && ok "$1" || bad "$1 (got '$2' want '$3')"; }
jget() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(eval(sys.argv[2]))' "$1" "$2" 2>/dev/null; }
mkdir -p "$T/repo"; ln -s "$REAL" "$T/repo/constitution"
UN="$FX/gs_negctrl_unmapped_input.json"; GOOD="$FX/gs_good_bug_ui.json"; RT="$FX/rule_table.json"
nice -n 15 python3 -I "$GS" select --config "$RT" --item X --item-record "$UN" --index "$IDX" --repo "$T/repo" --out "$T/def.json" >/dev/null 2>&1
chk "default fallback is still the superset" "$(jget "$T/def.json" 'd["fallback"]')" SUPERSET_FALLBACK
total="$(jget "$T/def.json" 'len(d["selected_anchors"])')"
nice -n 15 python3 -I "$GS" select --config "$RT" --item X --item-record "$UN" --index "$IDX" --repo "$T/repo" --fallback bounded --action-classes "$AC" --out "$T/b.json" >/dev/null 2>"$T/e"; rc=$?
chk "bounded select exits 0" "$rc" 0
chk "bounded fallback is recorded" "$(jget "$T/b.json" 'd["fallback"]')" BOUNDED_FALLBACK
chk "bounded keeps every must anchor of the class table" "$(jget "$T/b.json" 'all(i in d["selected_anchors"] for i in "11.4.287 11.4.113 11.4.299 11.4.297 11.4.40 11.4.151 11.4.236 11.4.298 11.4.10 11.4.303 11.4.35 11.4.157 11.4.227 11.4.122".split())')" True
nb="$(jget "$T/b.json" 'len(d["selected_anchors"])')"
chk "bounded is far smaller than the corpus" "$([ "${nb:-9999}" -lt $((total / 4)) ] && echo True)" True
nice -n 15 python3 -I "$GS" verify --selection "$T/b.json" >/dev/null 2>&1; chk "verify re-derives the bounded selection" "$?" 0
python3 -I - "$T/b.json" "$T/b2.json" <<'PY'
import json,sys;d=json.load(open(sys.argv[1]));d["selected_anchors"]=[i for i in d["selected_anchors"] if i!="11.4.287"];json.dump(d,open(sys.argv[2],"w"))
PY
nice -n 15 python3 -I "$GS" verify --selection "$T/b2.json" >/dev/null 2>&1; chk "verify rejects a bounded selection missing 11.4.287" "$?" 1
nice -n 15 python3 -I "$GS" select --config "$RT" --item X --item-record "$UN" --index "$IDX" --repo "$T/repo" --fallback bounded --action-classes "$T/none.json" --out "$T/n.json" >/dev/null 2>&1; chk "unreadable class table fails closed (4)" "$?" 4
printf '{"classes":[{"name":"x","must":["11.4.99999"]}]}' > "$T/dang.json"
nice -n 15 python3 -I "$GS" select --config "$RT" --item X --item-record "$UN" --index "$IDX" --repo "$T/repo" --fallback bounded --action-classes "$T/dang.json" --out "$T/n.json" >/dev/null 2>&1; chk "class table naming an absent anchor fails closed (4)" "$?" 4
nice -n 15 python3 -I "$GS" select --config "$RT" --item X --item-record "$GOOD" --index "$IDX" --repo "$T/repo" --out "$T/g0.json" >/dev/null 2>&1
nice -n 15 python3 -I "$GS" select --config "$RT" --item X --item-record "$GOOD" --index "$IDX" --repo "$T/repo" --fallback bounded --action-classes "$AC" --out "$T/g1.json" >/dev/null 2>&1
chk "golden-FALSE: a resolved item is unchanged by --fallback bounded" "$(jget "$T/g0.json" 'd["selected_anchors"]')" "$(jget "$T/g1.json" 'd["selected_anchors"]')"
chk "golden-FALSE: a resolved item records no fallback" "$(jget "$T/g1.json" 'd["fallback"]')" None
nice -n 15 python3 -I "$GS" select --config "$RT" --item X --item-record "$UN" --index "$IDX" --repo "$T/repo" --fallback bounded --action-classes "$AC" --out "$T/d.json" --determinism-check >/dev/null 2>&1; chk "determinism-check passes for the bounded select" "$?" 0
printf '\n%s passed, %s failed\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
