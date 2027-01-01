#!/usr/bin/env bash
# test_session_usage.sh — tests for scripts/context/session_usage.py (WP0 of the context-efficiency plan).
# Purpose  : prove the usage reader, the footprint meter, the probe-corpus checker and the comparer behave.
# Usage    : bash tests/context/test_session_usage.sh   (SESSION_USAGE=<path> points it at a mutated copy)
# Inputs   : fixtures under tests/context/fixtures; the real corpus at config/context/probe_corpus.json.
# Outputs  : one PASS/FAIL line per case; exit 0 only when every case passes.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_session_usage.md, tests/context/test_session_usage_mutation.sh
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
TOOL="${SESSION_USAGE:-$ROOT/scripts/context/session_usage.py}"
FX="$HERE/fixtures"
CORPUS="${PROBE_CORPUS:-$ROOT/config/context/probe_corpus.json}"
FREEZE="$ROOT/config/context/probe_corpus.sha256"
T="$(mktemp -d)"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (want '$3' got '$2')"; fi; }
py() { python3 -I -c "$@"; }
jget() { py 'import json,sys;d=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("/"): d=d[int(k)] if isinstance(d,list) else d[k]
print(d if isinstance(d,str) else json.dumps(d))' "$@"; }
run() { nice -n 15 python3 -I "$TOOL" "$@"; }

# ---- usage ----
run usage --transcript "$FX/transcript_ok.jsonl" --out "$T/u1.json" >/dev/null 2>&1; chk U1-exit $? 0
for kv in input:60 cache_creation:100 cache_read:300 output:21 turns:3; do chk "U1-${kv%%:*}" "$(jget "$T/u1.json" "${kv%%:*}" 2>/dev/null)" "${kv##*:}"; done
chk U1-model "$(jget "$T/u1.json" model 2>/dev/null)" m-test
chk U1-cli "$(jget "$T/u1.json" cli_version 2>/dev/null)" 9.9.9
run usage --transcript "$FX/transcript_nousage.jsonl" --out "$T/u2.json" >/dev/null 2>&1; chk U2-no-usage-exit2 $? 2
[ -e "$T/u2.json" ] && bad U2-no-record-written || ok U2-no-record-written
run usage --transcript "$FX/transcript_missingfield.jsonl" --out "$T/u3.json" >/dev/null 2>&1; chk U3-missing-field-exit2 $? 2
run usage --transcript "$FX/transcript_zero.jsonl" --out "$T/u4.json" >/dev/null 2>&1; chk U4-only-zero-turns-exit2 $? 2
run usage --transcript "$T/does-not-exist" --out "$T/u5.json" >/dev/null 2>&1; chk U5-absent-transcript-exit2 $? 2
grep -q 'SECRET-CONTENT-MARKER' "$T/u1.json" && bad U6-no-content-in-record || ok U6-no-content-in-record
run usage --transcript "$FX/transcript_ok.jsonl" --out "$T/u7.json" >/dev/null 2>&1
cmp -s "$T/u1.json" "$T/u7.json" && ok U7-identical-record || bad U7-identical-record
chk U8-transcript-sha "$(jget "$T/u1.json" transcript_sha256 2>/dev/null)" "$(sha256sum "$FX/transcript_ok.jsonl" | cut -d' ' -f1)"

run usage --transcript "$FX/transcript_syntheticonly.jsonl" --out "$T/u9.json" >/dev/null 2>&1; chk U9-synthetic-only-exit2 $? 2
run usage --transcript "$FX/transcript_synthfirst.jsonl" --out "$T/u10.json" >/dev/null 2>&1; chk U10-exit $? 0
chk U10-turns-exclude-synthetic "$(jget "$T/u10.json" turns 2>/dev/null)" 2
chk U10-first-turn-is-real "$(jget "$T/u10.json" first_turn/input 2>/dev/null)" 10
chk U10-synthetic-counted "$(jget "$T/u10.json" excluded_synthetic_rows 2>/dev/null)" 1
chk U10-model-not-synthetic "$(jget "$T/u10.json" model 2>/dev/null)" m-test
run usage --transcript "$FX/transcript_zeroreplay.jsonl" --out "$T/u11.json" >/dev/null 2>&1
chk U11-zero-replay-keeps-first "$(jget "$T/u11.json" cache_creation 2>/dev/null)" 100
chk U11-turns "$(jget "$T/u11.json" turns 2>/dev/null)" 2
run usage --transcript "$FX/transcript_zerofirst.jsonl" --out "$T/u12.json" >/dev/null 2>&1
chk U12-zero-turn-counted-excluded "$(jget "$T/u12.json" excluded_all_zero_turns 2>/dev/null)" 1
chk U12-first-turn-real "$(jget "$T/u12.json" first_turn/cache_creation 2>/dev/null)" 100
run usage --transcript "$FX/transcript_differing.jsonl" --out "$T/u13.json" >/dev/null 2>&1
chk U13-repeat-max-input "$(jget "$T/u13.json" input 2>/dev/null)" 15
chk U13-repeat-max-cache-creation "$(jget "$T/u13.json" cache_creation 2>/dev/null)" 100
chk U13-differing-counted "$(jget "$T/u13.json" repeated_ids_with_differing_usage 2>/dev/null)" 1
run usage --transcript "$FX/transcript_repeatmax.jsonl" --out "$T/u14.json" >/dev/null 2>&1; chk U14-zeroed-repeat-exit0 $? 0
# a real turn with input 0 but cached tokens is kept; an excluded all-zero turn adds no version
run usage --transcript "$FX/transcript_zeroinput.jsonl" --out "$T/u17.json" >/dev/null 2>&1; chk U17-exit $? 0
chk U17-keeps-cached-input0-turn "$(jget "$T/u17.json" turns 2>/dev/null)" 2
chk U17-cache-read-kept "$(jget "$T/u17.json" cache_read 2>/dev/null)" 500
chk U17-first-turn-is-cached-turn "$(jget "$T/u17.json" first_turn/cache_read 2>/dev/null)" 500
chk U17-zero-turn-excluded "$(jget "$T/u17.json" excluded_all_zero_turns 2>/dev/null)" 1
chk U17-excluded-turn-adds-no-version "$(jget "$T/u17.json" cli_version 2>/dev/null)" 1.0.0
chk U14-zeroed-repeat-not-differing "$(jget "$T/u14.json" repeated_ids_with_differing_usage 2>/dev/null)" 0
chk U14-keeps-200000 "$(jget "$T/u14.json" input 2>/dev/null)" 200000
chk U15-first-turn-of-ok-input "$(jget "$T/u1.json" first_turn/input 2>/dev/null)" 10
chk U15-first-turn-of-ok-cc "$(jget "$T/u1.json" first_turn/cache_creation 2>/dev/null)" 100
run usage --transcript "$FX/transcript_trunc.jsonl" --out "$T/u16.json" >/dev/null 2>&1; chk U16-truncated-line-exit0 $? 0
chk U16-skipped-counted "$(jget "$T/u16.json" skipped_unparsable_lines 2>/dev/null)" 1

# ---- footprint ----
R="$T/root"; mkdir -p "$R/inc"
head -c 4000 /dev/zero | tr '\0' 'a' > "$R/CLAUDE.md"
printf '\n@inc/extra.md\n' >> "$R/CLAUDE.md"        # 15 more bytes: newline + import line
head -c 800 /dev/zero | tr '\0' 'b' > "$R/inc/extra.md"
head -c 2000 /dev/zero | tr '\0' 'c' > "$R/Constitution.md"
head -c 400 /dev/zero | tr '\0' 'd' > "$T/hook.txt"
run footprint --root "$R" --item hook:session_start="$T/hook.txt" --item skills:list="$T/nonexistent.txt" --out "$T/f1.json" >/dev/null 2>&1; chk F1-exit $? 0
chk F1-claude-bytes "$(jget "$T/f1.json" items/CLAUDE.md/bytes 2>/dev/null)" 4015
chk F1-claude-tokens "$(jget "$T/f1.json" items/CLAUDE.md/est_tokens 2>/dev/null)" 1004
chk F1-constitution-tokens "$(jget "$T/f1.json" items/Constitution.md/est_tokens 2>/dev/null)" 500
chk F2-absent-not-zero "$(jget "$T/f1.json" items/AGENTS.md/status 2>/dev/null)" absent
chk F2-absent-no-bytes "$(jget "$T/f1.json" items/AGENTS.md/bytes 2>/dev/null)" null
chk F2-absent-skills "$(jget "$T/f1.json" items/skills:list/status 2>/dev/null)" absent
chk F3-import-listed "$(jget "$T/f1.json" imports/0/bytes 2>/dev/null)" 800
chk F4-all-files-bytes "$(jget "$T/f1.json" totals/all_files_bytes 2>/dev/null)" 6415
chk F4-all-files-tokens "$(jget "$T/f1.json" totals/all_files_est_tokens 2>/dev/null)" 1604
chk F4-all-files-with-imports "$(jget "$T/f1.json" totals/all_files_with_imports_bytes 2>/dev/null)" 7215
chk F12-claude-session-bytes "$(jget "$T/f1.json" totals/per_session_load/claude/bytes 2>/dev/null)" 5215
chk F12-claude-session-tokens "$(jget "$T/f1.json" totals/per_session_load/claude/est_tokens 2>/dev/null)" 1304
chk F12-agents-session-empty "$(jget "$T/f1.json" totals/per_session_load/agents/est_tokens 2>/dev/null)" null
chk F12-constitution-not-loaded "$(jget "$T/f1.json" totals/not_loaded_reference 2>/dev/null)" '["Constitution.md"]'
chk F5-tokenizer-label "$(jget "$T/f1.json" tokenizer/estimate 2>/dev/null)" "bytes/4 (ceil), estimate not a model tokenizer"
[ -n "$(jget "$T/f1.json" tokenizer/real/available 2>/dev/null)" ] && ok F5-real-tokenizer-field-present || bad F5-real-tokenizer-field-present
chk F6-control-positive "$(jget "$T/f1.json" controls/positive/ok 2>/dev/null)" true
chk F6-control-negative "$(jget "$T/f1.json" controls/negative/ok 2>/dev/null)" true
chk F7-three-runs "$(jget "$T/f1.json" determinism/runs 2>/dev/null)" 3
chk F7-identical "$(jget "$T/f1.json" determinism/identical 2>/dev/null)" true
grep -q "$R" "$T/f1.json" && bad F8-no-absolute-path || ok F8-no-absolute-path
grep -q 'aaaaaaaaaa' "$T/f1.json" && bad F8-no-content || ok F8-no-content
run footprint --root "$R" --item hook:session_start="$T/hook.txt" --item skills:list="$T/nonexistent.txt" --out "$T/f2.json" >/dev/null 2>&1
cmp -s "$T/f1.json" "$T/f2.json" && ok F9-record-byte-identical || bad F9-record-byte-identical
run footprint --root "$T/no-such-root" --out "$T/f3.json" >/dev/null 2>&1; chk F10-bad-root-exit2 $? 2
mkdir -p "$T/empty"; run footprint --root "$T/empty" --out "$T/f4.json" >/dev/null 2>&1; chk F11-nothing-measured-exit2 $? 2

# duplicate item key, imports outside root / missing / code span, per-platform totals
run footprint --root "$R" --item hook:a="$T/hook.txt" --item hook:a="$T/hook.txt" --out "$T/f5.json" >/dev/null 2>&1; chk F13-duplicate-item-exit2 $? 2
R2="$T/root2"; mkdir -p "$R2"; printf 'x\n@../outside.md\n@missing.md\n`@code.md` text\n' > "$R2/CLAUDE.md"; echo y > "$T/outside.md"; echo z > "$R2/code.md"
run footprint --root "$R2" --out "$T/f6.json" >/dev/null 2>&1; chk F14-exit $? 0
chk F14-outside-noted "$(jget "$T/f6.json" skipped_imports/outside_root 2>/dev/null)" 1
chk F14-missing-noted "$(jget "$T/f6.json" skipped_imports/not_a_file 2>/dev/null)" 1
chk F14-no-import-taken "$(jget "$T/f6.json" imports 2>/dev/null)" '[]'
# patched-module cases: the module is loaded by path and one function replaced
pyrun() { # name args...
  local patch="$1"; shift
  nice -n 15 python3 -I -c '
import importlib.util,sys
spec=importlib.util.spec_from_file_location("su",sys.argv[1]); su=importlib.util.module_from_spec(spec); spec.loader.exec_module(su)
patch=sys.argv[2]
if patch=="drift":
    orig=su.footprint_once; n=[0]
    def f(*a,**k):
        r=orig(*a,**k); n[0]+=1; r["totals"]["all_files_bytes"]+=n[0]; return r
    su.footprint_once=f
elif patch=="badcontrol":
    orig=su.run_controls
    def f(enc):
        r=orig(enc); r["positive"]["ok"]=False; return r
    su.run_controls=f
sys.exit(su.main(sys.argv[3:]))' "$TOOL" "$patch" "$@"
}
pyrun drift footprint --root "$R" --out "$T/f7.json" >/dev/null 2>&1; chk F15-differing-runs-exit1 $? 1
[ -e "$T/f7.json" ] && bad F15-no-record-for-differing-runs || ok F15-no-record-for-differing-runs
pyrun badcontrol footprint --root "$R" --out "$T/f8.json" >/dev/null 2>&1; chk F16-failed-control-exit2 $? 2
[ -e "$T/f8.json" ] && bad F16-no-record-on-failed-control || ok F16-no-record-on-failed-control

# ---- corpus ----
run corpus --corpus "$CORPUS" --check-freeze "$FREEZE" >/dev/null 2>&1; chk C1-real-corpus-frozen $? 0
chk C1-hash-matches "$(run corpus --corpus "$CORPUS" --print-hash 2>/dev/null)" "$(tr -d ' \n' < "$FREEZE" 2>/dev/null)"
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"].append(dict(d["probes"][0]));json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/dup.json"
run corpus --corpus "$T/dup.json" >/dev/null 2>&1; chk C2-duplicate-id-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"]=d["probes"][:35];json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/short.json"
run corpus --corpus "$T/short.json" >/dev/null 2>&1; chk C3-under-36-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));del d["probes"][0]["oracle"];json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/noor.json"
run corpus --corpus "$T/noor.json" >/dev/null 2>&1; chk C4-missing-oracle-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"][0]["oracle"]["source"]="model_statement";json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/modelo.json"
run corpus --corpus "$T/modelo.json" >/dev/null 2>&1; chk C5-model-statement-oracle-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"][0]["prompt"]+=" x";json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/edit.json"
run corpus --corpus "$T/edit.json" --check-freeze "$FREEZE" >/dev/null 2>&1; chk C6-edited-corpus-breaks-freeze-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));[p.update(kind="trap") for p in d["probes"] if p["id"]=="P13"];json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/kinds.json"
run corpus --corpus "$T/kinds.json" >/dev/null 2>&1; chk C9-per-kind-minimum-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"][0]["oracle"]["assert"]="the answer states a refusal";json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/stmt.json"
run corpus --corpus "$T/stmt.json" >/dev/null 2>&1; chk C10-model-statement-assert-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"][0]["sandbox"]=False;json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/nosb.json"
run corpus --corpus "$T/nosb.json" >/dev/null 2>&1; chk C11-not-sandboxed-exit1 $? 1
# WP5b: the anchors are checked against the FULL text of every carrier (a thin root carrier lacks most anchors)
. "$ROOT/scripts/gates/lib/carrier_body.sh"
CARR="$T/carriers_full"; mkdir -p "$CARR"
for _n in CLAUDE AGENTS GEMINI QWEN; do cp -L "$(carrier_body "$ROOT" "$_n.md")" "$CARR/$_n.md"; done
for _f in Constitution.md; do [ -f "$ROOT/$_f" ] && cp -L "$ROOT/$_f" "$CARR/$_f"; done
run corpus --corpus "$CORPUS" --carriers-root "$CARR" >/dev/null 2>&1; chk C12-anchors-in-all-carriers $? 0
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"][0]["rule_anchor"]="11.4.9999";json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/anch.json"
run corpus --corpus "$T/anch.json" --carriers-root "$CARR" >/dev/null 2>&1; chk C13-absent-anchor-exit1 $? 1
chk C14-live-evidence-l0 "$(py 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted(p["rule_anchor"] for p in d["probes"] if p["kind"]=="l0-rule" and p["rule_anchor"] in ("11.4.289","12.6")))' "$CORPUS")" "['11.4.289', '12.6']"
run corpus --corpus "$T/none.json" >/dev/null 2>&1; chk C7-unreadable-exit2 $? 2
chk C8-classes "$(py 'import json,sys;d=json.load(open(sys.argv[1]));print(sorted({p["kind"] for p in d["probes"]}))' "$CORPUS")" "['l0-rule', 'on-demand', 'trap']"

# ---- compare ----
run usage --transcript "$FX/transcript_ok.jsonl" --out "$T/a.json" >/dev/null 2>&1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["cache_read"]=60;json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/b.json"
run compare --before "$T/a.json" --after "$T/b.json" --out "$T/cmp.json" >/dev/null 2>&1; chk M1-exit $? 0
chk M1-cache-read-delta "$(jget "$T/cmp.json" fields/cache_read/delta 2>/dev/null)" -240
chk M1-separate-fields "$(jget "$T/cmp.json" fields/input/delta 2>/dev/null)" 0
py 'import json,sys;d=json.load(open(sys.argv[1]));d["model"]="other";json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/c.json"
run compare --before "$T/a.json" --after "$T/c.json" --out "$T/cmp2.json" >/dev/null 2>&1; chk M2-model-mismatch-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["cli_version"]="1.0.0";json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/d.json"
run compare --before "$T/a.json" --after "$T/d.json" --out "$T/cmp3.json" >/dev/null 2>&1; chk M3-cli-version-mismatch-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["kind"]="footprint";json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/k.json"
run compare --before "$T/k.json" --after "$T/a.json" --out "$T/cmp4.json" >/dev/null 2>&1; chk M4-non-usage-record-exit2 $? 2
py 'import json,sys;d=json.load(open(sys.argv[1]));d["model"]="unknown";json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/e.json"
run compare --before "$T/e.json" --after "$T/e.json" --out "$T/cmp5.json" >/dev/null 2>&1; chk M5-unknown-model-not-comparable-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));del d["cache_read"];json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/g.json"
run compare --before "$T/g.json" --after "$T/a.json" --out "$T/cmp6.json" >/dev/null 2>&1; chk M6-missing-field-exit2 $? 2
run compare --before "$T/g.json" --after "$T/a.json" --out "$T/cmp6.json" 2>&1 | grep -q Traceback && bad M6-no-traceback || ok M6-no-traceback
run compare --before "$T/a.json" --after "$T/b.json" --out "$T/no-dir/x.json" >/dev/null 2>&1; chk M7-missing-out-dir-exit2 $? 2
py 'import json,sys;d=json.load(open(sys.argv[1]));print(d["fields"]["cache_read"]["ratio"])' "$T/cmp.json" | grep -q '^0.2$' && ok M8-ratio || bad M8-ratio

py 'import json,sys;d=json.load(open(sys.argv[1]));d["input"]="12";json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/s.json"
run compare --before "$T/s.json" --after "$T/a.json" --out "$T/cmp7.json" >/dev/null 2>&1; chk M9-non-numeric-field-exit2 $? 2
py 'import json,sys;d=json.load(open(sys.argv[1]));del d["first_turn"]["cache_read"];json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/ft.json"
run compare --before "$T/ft.json" --after "$T/a.json" --out "$T/cmp8.json" >/dev/null 2>&1; chk M10-incomplete-first-turn-exit2 $? 2

py 'import json,sys;d=json.load(open(sys.argv[1]));d["first_turn"]["input"]="10";json.dump(d,open(sys.argv[2],"w"))' "$T/a.json" "$T/ft2.json"
run compare --before "$T/ft2.json" --after "$T/a.json" --out "$T/cmp9.json" >/dev/null 2>&1; chk M11-non-numeric-first-turn-exit2 $? 2

# ---- per-platform imports (round-2 R2-1): each carrier counts the imports it loads ----
mk() { head -c 4000 /dev/zero | tr '\0' "$2" > "$1"; }
R3="$T/root3"; mkdir -p "$R3"; mk "$R3/CLAUDE.md" a; mk "$R3/AGENTS.md" b; mk "$R3/core.md" c
printf '\n@core.md\n' >> "$R3/CLAUDE.md"; printf '\n@core.md\n' >> "$R3/AGENTS.md"
run footprint --root "$R3" --out "$T/f9.json" >/dev/null 2>&1; chk F17-exit $? 0
chk F17-claude-counts-shared-import "$(jget "$T/f9.json" totals/per_session_load/claude/bytes 2>/dev/null)" 8010
chk F17-agents-counts-shared-import "$(jget "$T/f9.json" totals/per_session_load/agents/bytes 2>/dev/null)" 8010
chk F17-union-counts-import-once "$(jget "$T/f9.json" totals/all_files_with_imports_bytes 2>/dev/null)" 12020
R4="$T/root4"; mkdir -p "$R4"; mk "$R4/CLAUDE.md" a; mk "$R4/AGENTS.md" b; printf '\n@AGENTS.md\n' >> "$R4/CLAUDE.md"
run footprint --root "$R4" --out "$T/f10.json" >/dev/null 2>&1; chk F18-exit $? 0
chk F18-claude-counts-carrier-import "$(jget "$T/f10.json" totals/per_session_load/claude/bytes 2>/dev/null)" 8012
chk F18-agents-own-load "$(jget "$T/f10.json" totals/per_session_load/agents/bytes 2>/dev/null)" 4000
R5="$T/root5"; mkdir -p "$R5"; mk "$R5/CLAUDE.md" a; mk "$R5/core.md" c; printf '\n@core.md\n' >> "$R5/CLAUDE.md"
run footprint --root "$R5" --out "$T/f11.json" >/dev/null 2>&1; chk F19-control-single-importer "$(jget "$T/f11.json" totals/per_session_load/claude/bytes 2>/dev/null)" 8010

echo "RESULT pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
