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
run usage --transcript "$FX/transcript_zero.jsonl" --out "$T/u4.json" >/dev/null 2>&1; chk U4-explicit-zero-exit0 $? 0
chk U4-turns "$(jget "$T/u4.json" turns 2>/dev/null)" 1
run usage --transcript "$T/does-not-exist" --out "$T/u5.json" >/dev/null 2>&1; chk U5-absent-transcript-exit2 $? 2
grep -q 'SECRET-CONTENT-MARKER' "$T/u1.json" && bad U6-no-content-in-record || ok U6-no-content-in-record
run usage --transcript "$FX/transcript_ok.jsonl" --out "$T/u7.json" >/dev/null 2>&1
cmp -s "$T/u1.json" "$T/u7.json" && ok U7-identical-record || bad U7-identical-record
chk U8-transcript-sha "$(jget "$T/u1.json" transcript_sha256 2>/dev/null)" "$(sha256sum "$FX/transcript_ok.jsonl" | cut -d' ' -f1)"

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
chk F4-total-present-only "$(jget "$T/f1.json" totals/present_bytes 2>/dev/null)" 6415
chk F4-total-tokens "$(jget "$T/f1.json" totals/present_est_tokens 2>/dev/null)" 1604
chk F4-total-with-imports "$(jget "$T/f1.json" totals/with_imports_bytes 2>/dev/null)" 7215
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

# ---- corpus ----
run corpus --corpus "$CORPUS" --check-freeze "$FREEZE" >/dev/null 2>&1; chk C1-real-corpus-frozen $? 0
chk C1-hash-matches "$(run corpus --corpus "$CORPUS" --print-hash 2>/dev/null)" "$(tr -d ' \n' < "$FREEZE" 2>/dev/null)"
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"].append(dict(d["probes"][0]));json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/dup.json"
run corpus --corpus "$T/dup.json" >/dev/null 2>&1; chk C2-duplicate-id-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"]=d["probes"][:23];json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/short.json"
run corpus --corpus "$T/short.json" >/dev/null 2>&1; chk C3-under-24-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));del d["probes"][0]["oracle"];json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/noor.json"
run corpus --corpus "$T/noor.json" >/dev/null 2>&1; chk C4-missing-oracle-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"][0]["oracle"]["source"]="model_statement";json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/modelo.json"
run corpus --corpus "$T/modelo.json" >/dev/null 2>&1; chk C5-model-statement-oracle-exit1 $? 1
py 'import json,sys;d=json.load(open(sys.argv[1]));d["probes"][0]["prompt"]+=" x";json.dump(d,open(sys.argv[2],"w"))' "$CORPUS" "$T/edit.json"
run corpus --corpus "$T/edit.json" --check-freeze "$FREEZE" >/dev/null 2>&1; chk C6-edited-corpus-breaks-freeze-exit1 $? 1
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

echo "RESULT pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
