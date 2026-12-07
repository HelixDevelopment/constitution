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
H4=$(mkhome d); cfg "$H4" '{"mcp":{"cloudflare-docs":{"type":"remote","url":"https://nonexistent-host.invalid/sse"}}}'
drive m02c OC-02C OC_HOME="$H4"; ok M3_dns_blind BLIND "$(verd $T/m02c/OC-02C.json)"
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
SK="$T/skills"; mkdir -p "$SK/src/a" "$SK/src/b" "$SK/w"; for n in a b; do printf -- "---\nname: $n\n---\nx\n" >"$SK/src/$n/SKILL.md"; done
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

# =================== ROUND 3 ===================

# stubs for mutants
printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) f="$(dirname "$0")/c5"; n=$(cat "$f" 2>/dev/null||echo 0); echo $((n+1))>"$f"; echo "{\\"jsonrpc\\":\\"2.0\\",\\"id\\":1,\\"result\\":{\\"protocolVersion\\":1,\\"agentInfo\\":{\\"name\\":\\"OpenCode\\",\\"version\\":\\"2.3.2\\"},\\"n\\":$n}}"; sleep 30;; esac\n' >"$T/s5v"; chmod +x "$T/s5v"
printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v9.0.0";; mcp) echo "No MCP servers configured";; esac\n' >"$T/mixed"; chmod +x "$T/mixed"
printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) echo "{\\"jsonrpc\\":\\"2.0\\",\\"id\\":1,\\"result\\":{\\"protocolVersion\\":1,\\"agentInfo\\":{\\"name\\":\\"Other\\",\\"version\\":\\"2.3.2\\"}}}"; sleep 30;; esac\n' >"$T/an"; chmod +x "$T/an"

# ---- (a) OC-02 = binary under test via --standalone; OC-02F = daemon-state observation (labelled), reasons recorded
cat >"$T/sa" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) if [ "${3:-}" = "--standalone" ]; then echo "✓ jev connected"; else echo "✗ jev failed: daemon-only"; fi;; esac
F
chmod +x "$T/sa"; drive r3a OC-02 OC_BIN="$T/sa" OC_HOME="$H1"; ok oc02_uses_standalone PASS "$(verd $T/r3a/OC-02.json)"
S5=$(stub s5 $'✓ jev connected\n✗ alpha failed: Request timed out after 30000ms\n✓ beta connected\n✓ cf connected')
drive r3b OC-02F OC_BIN="$S5" OC_HOME="$H1" OC_DAEMON_GAP=0
ok oc02f_reason_recorded yes "$(grep -c 'Request timed out' $T/r3b/OC-02F.iter1.full.txt >/dev/null 2>&1 && python3 -I -c "import json;d=json.load(open('$T/r3b/OC-02F.json'));print('yes' if 'Request timed out' in json.dumps(d['identity'].get('failure_reasons',{})) and 'daemon' in d['detail'].lower() else 'no')")"
cat >"$T/s7" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) f="$(dirname "$0")/c7"; n=$(cat "$f" 2>/dev/null||echo 0); echo $((n+1))>"$f"; echo "✓ jev connected"; echo "✓ alpha connected"; echo "✓ beta connected"; echo "✓ cf connected"; [ "$n" -ge 1 ] && echo "✗ zeta failed: x";; esac
F
chmod +x "$T/s7"; drive r3c OC-02F OC_BIN="$T/s7" OC_HOME="$H1" OC_DAEMON_GAP=0; ok oc02f_unstable_daemon_blind BLIND "$(verd $T/r3c/OC-02F.json)"
# declared list also from opencode.jsonc (m-4): jsonc-only declared server absent from list => FAIL
printf '{"mcp":{"servers":{"codegraph":{"type":"local"}}}}' >"$H1/.config/opencode/opencode.jsonc"
drive r3d OC-02F OC_BIN="$S1" OC_HOME="$H1" OC_DAEMON_GAP=0; ok oc02f_jsonc_declared_missing FAIL "$(verd $T/r3d/OC-02F.json)"
rm -f "$H1/.config/opencode/opencode.jsonc"
# ---- (b) OC-02C healthy SSE stays open => PASS (gate-logic fixture server, labelled)
cat >"$T/sse.py" <<'F'
import http.server, sys, time
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.send_header("Content-Type", sys.argv[2]); self.end_headers()
        self.wfile.write(b"event: endpoint\ndata: /x\n\n"); self.wfile.flush()
        time.sleep(40)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
F
sse(){ python3 -I "$T/sse.py" "$1" "$2" & SSEPID=$!; sleep 1; }
PORT=$(python3 -I -c "import socket;s=socket.socket();s.bind(('127.0.0.1',0));print(s.getsockname()[1])")
H3=$(mkhome c); cfg "$H3" "{\"mcp\":{\"cloudflare-docs\":{\"type\":\"remote\",\"url\":\"http://127.0.0.1:$PORT/sse\"}}}"
sse "$PORT" "text/event-stream"; SECONDS=0
drive r3e OC-02C OC_HOME="$H3"; kill "$SSEPID" 2>/dev/null; wait "$SSEPID" 2>/dev/null
ok N3s_healthy_sse_pass PASS "$(verd $T/r3e/OC-02C.json)"
sse "$PORT" "text/html"; drive r3f OC-02C OC_HOME="$H3"; kill "$SSEPID" 2>/dev/null; wait "$SSEPID" 2>/dev/null
ok oc02c_wrong_ctype_fail FAIL "$(verd $T/r3f/OC-02C.json)"
ok oc02c_records_endpoint yes "$(python3 -I -c "import json;d=json.load(open('$T/r3e/OC-02C.json'));print('yes' if d['identity'].get('endpoint_host')=='127.0.0.1' and d['identity'].get('endpoint_ip') else 'no')")"
# ---- (c) OC-07 partial line then stall must finish within bound (N11)
PL="$T/partial"; printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) printf "{\\"jsonrpc\\""; sleep 40;; esac\n' >"$PL"; chmod +x "$PL"
SECONDS=0; timeout 90 env OC_EVID_DIR="$T/n11" OC_ONLY=OC-07 OC_TIMEOUT=3 OC_BIN="$PL" python3 -I "$DRV" >/dev/null 2>&1
ok N11_partial_line_fail FAIL "$(verd $T/n11/OC-07.json)"; [ "$SECONDS" -lt 30 ] && b=bounded || b=hung; ok N11_bounded bounded "$b"
# N5: ACP version differs from --version
V9="$T/v9"; printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) echo "{\\"jsonrpc\\":\\"2.0\\",\\"id\\":1,\\"result\\":{\\"protocolVersion\\":1,\\"agentInfo\\":{\\"name\\":\\"OpenCode\\",\\"version\\":\\"9.9.9\\"}}}"; sleep 30;; esac\n' >"$V9"; chmod +x "$V9"
drive n5 OC-07 OC_BIN="$V9"; ok N5_acp_version_mismatch FAIL "$(verd $T/n5/OC-07.json)"
# ---- (d) OC-11 stale copy / plain dir / empty SKILL.md / missing front matter
SK2="$T/sk2"; mkdir -p "$SK2/src/a" "$SK2/stale/a" "$SK2/w"; printf -- '---\nname: a\n---\nx\n' >"$SK2/src/a/SKILL.md"; cp "$SK2/src/a/SKILL.md" "$SK2/stale/a/SKILL.md"
ln -s "$SK2/stale/a" "$SK2/w/a"; drive n1 OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok N1_stale_copy_outside_src FAIL "$(verd $T/n1/OC-11.json)"
rm "$SK2/w/a"; mkdir "$SK2/w/a"; : >"$SK2/w/a/SKILL.md"; drive n1b OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok N1b_plain_dir_empty_skill FAIL "$(verd $T/n1b/OC-11.json)"
rm -rf "${SK2:?}/w/a"; : >"$SK2/src/a/SKILL.md"; ln -s "$SK2/src/a" "$SK2/w/a"; drive n1c OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok oc11_empty_skill_md FAIL "$(verd $T/n1c/OC-11.json)"
printf 'no frontmatter\n' >"$SK2/src/a/SKILL.md"; drive n1d OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok oc11_no_frontmatter FAIL "$(verd $T/n1d/OC-11.json)"
printf -- '---\nname: a\n---\nx\n' >"$SK2/src/a/SKILL.md"; drive n1e OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok oc11_valid_pass PASS "$(verd $T/n1e/OC-11.json)"
# ---- minors
drive e7 OC-01 OC_N_ITER=three; ok nonnumeric_iter_refused 4 "$RC"
drive e8 OC-01 OC_TIMEOUT=abc; ok nonnumeric_timeout_refused 4 "$RC"
drive e9 OC-01,OC-01; ok dup_ids_deduped 1 "$(python3 -I -c "import json;print(len(json.load(open('$T/e9/summary.json'))))")"
drive n6 OC-08 OC_API_PATH=/api/zz-no-such-api; ok oc08_verdict_uses_route_vs_control PASS "$(verd $T/n6/OC-08.json)"
drive n6b OC-08 OC_CTL_PATH=/api/health; ok S8_control_json_blind BLIND "$(verd $T/n6b/OC-08.json)"
drive n10 OC-10 OC_T10_FORCE_NEG_ENABLE=1; ok S3_neg_control_blind BLIND "$(verd $T/n10/OC-10.json)"
drive n7 OC-01 OC_FORCE_NEEDLE_FAIL=OC-01; ok S7_runtime_needle_blind BLIND "$(verd $T/n7/OC-01.json)"
# ok-positive control for the secret grep (m2-5)
mkdir -p "$T/pw"; echo "password abcdefghijklmnopqrstuvwxyz0123" >"$T/pw/x"; ok pwgrep_positive_control 1 "$(grep -rlE 'password [A-Za-z0-9_-]{20,}' "$T/pw" | wc -l)"
# per-iteration pids kept
ok per_iter_pids yes "$(python3 -I -c "import json;d=json.load(open('$T/base/OC-08.json'));print('yes' if all(i.get('extra',{}).get('serve_pid') for i in d['iterations']) and len({i['extra']['serve_pid'] for i in d['iterations']})==3 else 'no')")"

# ---- source mutants (reviewer S1-S8,S10 + new): mutate a COPY of the driver, kill = observable differs from pristine
mut(){ # mut NAME OLD NEW EXPECT_PRISTINE IDS [ENV...]   ; kill when mutant verdict/rc != expected
  local name="$1" old="$2" new="$3" exp="$4" ids="$5"; shift 5
  mkdir -p "$T/mut/$name"; python3 -I - "$DRV" "$T/mut/$name/d.py" "$old" "$new" <<'PY'
import sys
s=open(sys.argv[1]).read(); assert s.count(sys.argv[3])==1, ("mutation anchor count", s.count(sys.argv[3]))
open(sys.argv[2],"w").write(s.replace(sys.argv[3],sys.argv[4]))
PY
  [ $? -eq 0 ] || { fail=$((fail+1)); echo "FAIL mutant_$name (anchor)"; return; }
  if [ "$ids" = SELFTEST ]; then OC_ROOT="$ROOT" python3 -I "$T/mut/$name/d.py" --selftest >/dev/null 2>&1; got=$?; exp=0
  else env OC_ROOT="$ROOT" OC_EVID_DIR="$T/mut/$name/ev" OC_ONLY="${ids%%:*}" OC_TIMEOUT=8 "$@" python3 -I "$T/mut/$name/d.py" >/dev/null 2>&1; got=$?
       [ "${ids#*:}" != "$ids" ] && got="$(verd "$T/mut/$name/ev/${ids#*:}.json")"; fi
  if [ "$got" != "$exp" ]; then pass=$((pass+1)); echo "PASS mutant_killed_$name"; else fail=$((fail+1)); echo "FAIL mutant_SURVIVED_$name (got '$got')"; fi
}
mut S1_marker 'and f"OK   {ext}" in verify_out and marker' 'and f"OK   {ext}" in verify_out' 0 SELFTEST
mut S2_skillname 'l.resolve() == (src / l.name).resolve()' 'True' 0 SELFTEST
mut S5_hashhalf ' or len(set(hashes)) > 1' '' FAIL OC-07:OC-07 OC_BIN="$T/s5v"
mut S6_precedence 'return 1 if FAIL in vs else 2 if BLIND in vs' 'return 2 if BLIND in vs else 1 if FAIL in vs' 1 OC-01,OC-02 OC_BIN="$T/mixed"
mut S10_agentname 'j["result"].get("agentInfo", {}).get("name") == "OpenCode"' 'True' FAIL OC-07:OC-07 OC_BIN="$T/an"
mut S3_negctl 'if neg[2]:' 'if False:' BLIND OC-10:OC-10 OC_T10_FORCE_NEG_ENABLE=1
mut S7_needle 'needle_ok = (needle() if needle else True) and FORCE_NEEDLE_FAIL != tid' 'needle_ok = True' BLIND OC-01:OC-01 OC_FORCE_NEEDLE_FAIL=OC-01
mut S8_ctl 'if "json" in ctl[1]:' 'if False:' BLIND OC-08:OC-08 OC_CTL_PATH=/api/health
mut S4_dns 'return BLIND, "no http response (dns/connect/timeout)"' 'return FAIL, "no http response (dns/connect/timeout)"' BLIND OC-02C:OC-02C OC_HOME="$H4"

echo "passed=$pass failed=$fail"; [ "$fail" -eq 0 ]
