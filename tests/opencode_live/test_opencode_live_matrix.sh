#!/usr/bin/env bash
# Paired-mutation + control-needle test for scripts/testing/opencode_live_matrix.py (§1.1/§11.4.201/§11.4.273).
# Real driver, real opencode for the live paths; stub binaries ONLY test the gate's own logic (§11.4.289(C)(2)).
# Zero model calls.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DRV="$ROOT/scripts/testing/opencode_live_matrix.py"
T="$(mktemp -d "${TMPDIR:-/tmp}/ocmt.XXXXXX")"; : "${T:?}"
trap 'case "$T" in */ocmt.*) rm -rf -- "${T:?}";; esac' EXIT
pass=0; fail=0
ok(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1 (got '$3' want '$2')"; fi; }
J(){ python3 -I -c "import json,sys;d=json.load(open(sys.argv[1]));print(d.get(sys.argv[2],'?'))" "$2" "$3" 2>/dev/null < /dev/null || echo NOFILE; }
verd(){ [ -f "$1" ] && J x "$1" verdict || echo NOFILE; }
# drive: drive <name> <ids> [VAR=val ...] ; evidence in $T/<name>, rc in $RC
drive(){ local n="$1" ids="$2"; shift 2; env OC_EVID_DIR="$T/$n" OC_ONLY="$ids" OC_TIMEOUT=8 "$@" python3 -I "$DRV" >"$T/$n.out" 2>&1; RC=$?; }
stub(){ # stub <name> <body-for-mcp-list>
  printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; mcp) cat <<"EOM"\n%s\nEOM\n;; acp) exec sleep 30;; *) exit 0;; esac\n' "$2" >"$T/$1"; chmod +x "$T/$1"; echo "$T/$1"; }

[ -f "$DRV" ] || { echo "FAIL driver missing"; exit 1; }
python3 -I "$DRV" --selftest >"$T/self" 2>&1; ok selftest_rc 0 $?

# ---------- fake HOMEs (config + plugin cache) for oracle mutations
mkhome(){ local h="$T/home.$1"; mkdir -p "$h/.config/opencode" "$h/.cache/opencode/npm"; echo "$h"; }
cfg(){ printf '%s' "$2" >"$1/.config/opencode/opencode.json"; }
H1=$(mkhome a); cfg "$H1" '{"plugin":["opencode-agent-skills@0.6.5"],"mcp":{"jev":{"type":"local"},"alpha":{"type":"local"},"beta":{"type":"local"},"cf":{"type":"remote","url":"https://nonexistent-host.invalid/sse"}}}'
PK="$H1/.cache/opencode/npm/opencode-agent-skills@0.6.5/1/node_modules/opencode-agent-skills"; mkdir -p "$PK"
# OC-12
printf '' >"$PK/package.json"
drive m12a OC-12 OC_HOME="$H1"; ok M2_zero_byte_pkg FAIL "$(verd $T/m12a/OC-12.json)"
printf '{"name":"opencode-agent-skills","version":"0.6.4"}' >"$PK/package.json"
drive m12b OC-12 OC_HOME="$H1"; ok oc12_version_mismatch FAIL "$(verd $T/m12b/OC-12.json)"
printf '{"name":"opencode-agent-skills","version":"0.6.5"}' >"$PK/package.json"
drive m12c OC-12 OC_HOME="$H1"; ok oc12_valid_pass PASS "$(verd $T/m12c/OC-12.json)"
rm -rf "${H1:?}/.cache/opencode/npm"/*; drive m12d OC-12 OC_HOME="$H1"; ok oc12_absent FAIL "$(verd $T/m12d/OC-12.json)"
H2=$(mkhome b); drive m12e OC-12 OC_HOME="$H2"; ok oc12_no_config_blind BLIND "$(verd $T/m12e/OC-12.json)"
# OC-02C: DNS failure => BLIND (M3)
drive m02c OC-02C OC_HOME="$H1"; ok M3_dns_blind BLIND "$(verd $T/m02c/OC-02C.json)"
# OC-02 / 02F via stub mcp list
S1=$(stub s1 $'✓ jev                  connected\n✓ alpha connected\n✓ beta connected\n✓ cf connected')
drive m02a OC-02,OC-02F OC_BIN="$S1" OC_HOME="$H1"
ok oc02_jev_pass PASS "$(verd $T/m02a/OC-02.json)"; ok oc02f_all_present_pass PASS "$(verd $T/m02a/OC-02F.json)"
S2=$(stub s2 $'✓ jev                  connected')
drive m02b OC-02F OC_BIN="$S2" OC_HOME="$H1"; ok M7_declared_absent_fail FAIL "$(verd $T/m02b/OC-02F.json)"
S3=$(stub s3 $'✓ jev                  connected\n✗ alpha failed: boom\n✓ beta connected')
drive m02d OC-02F OC_BIN="$S3" OC_HOME="$H1"; ok oc02f_failed_fail FAIL "$(verd $T/m02d/OC-02F.json)"
S4=$(stub s4 "No MCP servers configured")
drive m02e OC-02,OC-02F OC_BIN="$S4" OC_HOME="$H1"
ok oc02_empty_blind BLIND "$(verd $T/m02e/OC-02.json)"; ok oc02f_empty_blind BLIND "$(verd $T/m02e/OC-02F.json)"
# M6: unrelated server's text varies, jev constant => OC-02 still PASS (no false nondeterminism)
cat >"$T/s6" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) f="$(dirname "$0")/c6"; n=$(cat "$f" 2>/dev/null||echo 0); echo $((n+1))>"$f"; echo "✓ jev connected"; echo "✗ alpha failed: err-$n";; esac
F
chmod +x "$T/s6"; drive m06 OC-02 OC_BIN="$T/s6" OC_HOME="$H1"; ok M6_no_false_nondeterminism PASS "$(verd $T/m06/OC-02.json)"
# ---------- OC-01 (kept) + identity fields (M11)
drive base OC-01,OC-07,OC-08,OC-10,OC-11
ok base_oc01 PASS "$(verd $T/base/OC-01.json)"; ok base_oc07 PASS "$(verd $T/base/OC-07.json)"
ok base_oc08 PASS "$(verd $T/base/OC-08.json)"; ok base_oc10 PASS "$(verd $T/base/OC-10.json)"; ok base_oc11 PASS "$(verd $T/base/OC-11.json)"
ok ident_binsha_present yes "$(python3 -I -c "import json;d=json.load(open('$T/base/OC-01.json'));print('yes' if len(d['identity']['bin_sha256'])==64 and d['identity']['bin_realpath'].startswith('/') and d['identity']['version_out'] else 'no')" 2>&1)"
ok ident_oc08_serve_exe yes "$(python3 -I -c "import json;d=json.load(open('$T/base/OC-08.json'));i=d['identity'];print('yes' if i.get('serve_exe_realpath') and len(i.get('serve_exe_sha256',''))==64 else 'no')" 2>&1)"
drive m11 OC-01 OC_BIN="$S1"
ok M11_stub_identity_differs yes "$(python3 -I -c "
import json
a=json.load(open('$T/base/OC-01.json'))['identity'];b=json.load(open('$T/m11/OC-01.json'))['identity']
print('yes' if a['bin_sha256']!=b['bin_sha256'] and a['bin_realpath']!=b['bin_realpath'] else 'no')")"
drive m1 OC-01 OC_EXPECT_VERSION=0.0.0; ok mut_wrong_version FAIL "$(verd $T/m1/OC-01.json)"
drive m2 OC-01 OC_BIN=/nonexistent/opencode; ok mut_missing_bin BLIND "$(verd $T/m2/OC-01.json)"
cat >"$T/flaky" <<'F'
#!/usr/bin/env bash
f="$(dirname "$0")/cnt"; n=$(cat "$f" 2>/dev/null || echo 0); echo $((n+1))>"$f"
if [ "$n" -eq 0 ]; then echo "opencode v2.3.2"; else echo "opencode v2.3.2 build-$n"; fi
F
chmod +x "$T/flaky"; drive m3 OC-01 OC_BIN="$T/flaky"; ok mut_nondeterministic FAIL "$(verd $T/m3/OC-01.json)"
# ---------- OC-07 silent agent (M5): must finish, write evidence, FAIL
SL="$T/silent"; printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) exec sleep 30;; esac\n' >"$SL"; chmod +x "$SL"
timeout 60 env OC_EVID_DIR="$T/m5" OC_ONLY=OC-07 OC_TIMEOUT=3 OC_BIN="$SL" python3 -I "$DRV" >/dev/null 2>&1; ok M5_silent_acp_fail FAIL "$(verd $T/m5/OC-07.json)"
# ---------- OC-08 probe mutation (M4): HTML shell route must NOT pass; obs hash must change
drive m4 OC-08 OC_API_PATH=/zz-no-such-route; ok M4_html_shell_not_pass FAIL "$(verd $T/m4/OC-08.json)"
ok M4_hash_changes yes "$(python3 -I -c "
import json
a=json.load(open('$T/base/OC-08.json'))['iterations'][0]['obs_sha256'];b=json.load(open('$T/m4/OC-08.json'))['iterations'][0]['obs_sha256'];print('yes' if a!=b else 'no')")"
# ---------- OC-11 set compare (M1 reviewer): rename keeps count equal
SK="$T/skills"; mkdir -p "$SK/src/a" "$SK/src/b" "$SK/w"; touch "$SK/src/a/SKILL.md" "$SK/src/b/SKILL.md"
ln -s "$SK/src/a" "$SK/w/a"; ln -s "$SK/src/b" "$SK/w/b"
drive m11a OC-11 OC_SKILLS_SRC="$SK/src" OC_SKILLS_WIRED="$SK/w"; ok oc11_sets_equal PASS "$(verd $T/m11a/OC-11.json)"
rm "$SK/w/b"; ln -s "$SK/src/b" "$SK/w/b-renamed"
drive m11b OC-11 OC_SKILLS_SRC="$SK/src" OC_SKILLS_WIRED="$SK/w"; ok M1_renamed_same_count FAIL "$(verd $T/m11b/OC-11.json)"
# ---------- OC-10 fixture missing => BLIND
drive m10 OC-10 OC_EXT_FIXTURE="$T/nope"; ok oc10_fixture_missing_blind BLIND "$(verd $T/m10/OC-10.json)"
# ---------- exit-code policy (I-8, M8, M10)
drive e1 OC-1; ok M10_typo_id_rc 4 "$RC"
drive e2 OC-01,OC-13; ok M10_unknown_mixed_rc 4 "$RC"
drive e3 OC-03,OC-04; ok M10_all_skip_rc 3 "$RC"
drive e4 OC-01 OC_N_ITER=1; ok M8_iter1_refused 4 "$RC"
drive e5 OC-01 OC_N_ITER=0; ok M8_iter0_refused 4 "$RC"
drive e6 OC-01; ok oc01_ok_rc 0 "$RC"
# ---------- model-bearing SKIP + evidence integrity
drive m4s OC-03,OC-04,OC-05,OC-06,OC-09,OC-01; for id in OC-03 OC-04 OC-05 OC-06 OC-09; do ok "skip_$id" SKIP "$(verd $T/m4s/$id.json)"; done
( cd "$T/base" && sha256sum -c SHA256SUMS >/dev/null 2>&1 ); ok sums_ok 0 $?
printf x >>"$T/base/OC-01.json"; ( cd "$T/base" && sha256sum -c SHA256SUMS >/dev/null 2>&1 ); r=$?; [ $r -ne 0 ] && r=1; ok sums_tamper_detected 1 "$r"
# secrets: serve password must not appear in any evidence
ok no_serve_password 0 "$(grep -rlE 'password [A-Za-z0-9_-]{20,}' "$T/base" | wc -l)"
echo "passed=$pass failed=$fail"; [ "$fail" -eq 0 ]
