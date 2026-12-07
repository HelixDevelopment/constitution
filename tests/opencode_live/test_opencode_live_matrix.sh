#!/usr/bin/env bash
# Paired-mutation + control-needle test for scripts/testing/opencode_live_matrix.py (§1.1/§11.4.201/§11.4.273).
# Real driver, real opencode for the live paths; stub binaries / fixture endpoints ONLY test the gate's own logic (§11.4.289(C)(2)).
# Zero model calls. Never touches the operator's opencode daemon: OC-02F runs only against a FAKE /proc tree (OC_PROC_ROOT).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
DRV="${OC_DRV:-$ROOT/scripts/testing/opencode_live_matrix.py}"
FIX="$HERE/fixtures"
T="$(mktemp -d "${TMPDIR:-/tmp}/ocmt.XXXXXX")"; : "${T:?}"
trap 'case "$T" in */ocmt.*) rm -rf -- "${T:?}";; esac' EXIT
pass=0; fail=0
ok(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1 (got '$3' want '$2')"; fi; }
J(){ python3 -I -c "import json,sys;d=json.load(open(sys.argv[1]));print(d.get(sys.argv[2],'?'))" "$2" "$3" 2>/dev/null < /dev/null || echo NOFILE; }
verd(){ [ -f "$1" ] && J x "$1" verdict || echo NOFILE; }
# drive: drive <name> <ids> [VAR=val ...] ; evidence in $T/<name>, rc in $RC
drive(){ local n="$1" ids="$2"; shift 2; env OC_EVID_DIR="$T/$n" OC_ONLY="$ids" OC_TIMEOUT=8 OC_MCP_BOUND=6 "$@" python3 -I "$DRV" >"$T/$n.out" 2>&1; RC=$?; }
stub(){ # stub <name> <body-for-mcp-list>
  printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; mcp) cat <<"EOM"\n%s\nEOM\n;; acp) exec sleep 30;; *) exit 0;; esac\n' "$2" >"$T/$1"; chmod +x "$T/$1"; echo "$T/$1"; }
# rec: evaluates a test-authored python expression (never external input) over the parsed record d
rec(){ python3 -I -c "import json,sys;d=json.load(open(sys.argv[1]));print(eval(sys.argv[2]))" "$1" "$2" 2>&1; }
# leftover <pattern>: number of processes (not us) whose cmdline contains the pattern; with a positive control in the suite below
leftover(){ python3 -I -c "
import os,sys
n=0
for p in os.listdir('/proc'):
    if p.isdigit() and int(p)!=os.getpid():
        try:
            if sys.argv[1].encode() in open('/proc/'+p+'/cmdline','rb').read(): n+=1
        except OSError: pass
print(n)" "$1"; }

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
# R3-I3: a redirected run is recorded as such and is NOT live evidence
ok oc12_redirect_recorded yes "$(rec $T/m12c/OC-12.json "'yes' if d['live_evidence'] is False and 'OC_HOME' in d['identity']['run_context']['overrides'] and d['identity']['run_context']['paths']['home']=='$H1' and 'OC_HOME' in d['identity']['run_context']['target_redirects'] else 'no'")"
ok summary_has_run_context yes "$(rec $T/m12c/summary.json "'yes' if d['run']['live_evidence'] is False and d['verdicts']['OC-12']=='PASS' and d['run']['argv'] else 'no'")"
rm -rf "${H1:?}/.cache/opencode/npm"/*; drive m12d OC-12 OC_HOME="$H1"; ok oc12_absent FAIL "$(verd $T/m12d/OC-12.json)"
H2=$(mkhome b); drive m12e OC-12 OC_HOME="$H2"; ok oc12_no_config_blind BLIND "$(verd $T/m12e/OC-12.json)"
# OC-02C: DNS failure => BLIND (M3)
H4=$(mkhome d); cfg "$H4" '{"mcp":{"cloudflare-docs":{"type":"remote","url":"https://nonexistent-host.invalid/sse"}}}'
drive m02c OC-02C OC_HOME="$H4"; ok M3_dns_blind BLIND "$(verd $T/m02c/OC-02C.json)"

# ---------- fake /proc for OC-02F (never the operator's real daemon)
FP="$T/fproc"; mkdir -p "$FP/4242"
printf 'opencode\0serve\0--service\0' >"$FP/4242/cmdline"
statline(){ printf '%s (%s) S %s %s %s 0 -1 4194560 100 0 0 0 1 1 0 0 20 0 1 0 %s 1000 100\n' "$1" "${3:-opencode}" "$2" "$1" "$1" "${4:-12345}"; }
statline 4242 1 >"$FP/4242/stat"
ln -s "$(command -v bash)" "$FP/4242/exe"
OBS="OC_DAEMON_OBSERVE=1 OC_PROC_ROOT=$FP OC_DAEMON_GAP=0"

# ---------- OC-02 via a PRIVATE serve + polling (stub binary: gate logic) ; OC-02F opt-in
S1=$(stub s1 $'✓ jev                  connected\n✓ alpha connected\n✓ beta connected\n✓ cf connected')
drive m02a OC-02,OC-02F OC_BIN="$S1" OC_HOME="$H1" $OBS
ok oc02_jev_pass PASS "$(verd $T/m02a/OC-02.json)"; ok oc02f_all_present_pass PASS "$(verd $T/m02a/OC-02F.json)"
ok oc02f_records_daemon_and_counts yes "$(rec $T/m02a/OC-02F.json "'yes' if d['identity']['daemon'][0]['pid']==4242 and len(d['identity']['daemon'][0]['exe_sha256'])==64 and d['identity']['daemon_descendants_before']==0 and d['identity']['daemon_descendants_after']==0 and 'daemon' in d['detail'].lower() else 'no'")"
ok oc02_records_private_serve yes "$(rec $T/m02a/OC-02.json "'yes' if all(i['extra'].get('serve_pid') is not None for i in d['iterations']) and 'private' in d['detail'] else 'no'")"
S2=$(stub s2 $'✓ jev                  connected')
drive m02b OC-02F OC_BIN="$S2" OC_HOME="$H1" $OBS; ok M7_declared_absent_fail FAIL "$(verd $T/m02b/OC-02F.json)"
S3=$(stub s3 $'✓ jev                  connected\n✗ alpha failed: boom\n✓ beta connected')
drive m02d OC-02F OC_BIN="$S3" OC_HOME="$H1" $OBS; ok oc02f_failed_fail FAIL "$(verd $T/m02d/OC-02F.json)"
S4=$(stub s4 "No MCP servers configured")
drive m02e OC-02,OC-02F OC_BIN="$S4" OC_HOME="$H1" $OBS
ok oc02_empty_blind BLIND "$(verd $T/m02e/OC-02.json)"; ok oc02f_empty_blind BLIND "$(verd $T/m02e/OC-02F.json)"
# M6: unrelated server's text varies, jev constant => OC-02 still PASS (no false nondeterminism)
cat >"$T/s6" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) f="$(dirname "$0")/c6"; n=$(cat "$f" 2>/dev/null||echo 0); echo $((n+1))>"$f"; echo "✓ jev connected"; echo "✗ alpha failed: err-$n";; esac
F
chmod +x "$T/s6"; drive m06 OC-02 OC_BIN="$T/s6" OC_HOME="$H1"; ok M6_no_false_nondeterminism PASS "$(verd $T/m06/OC-02.json)"
# R3-I1: registry fills later (empty, empty, pending, then connected): the poll must wait and PASS; never-filling => BLIND; never-leaving-pending => BLIND
cat >"$T/lag" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) f="$(dirname "$0")/clag"; n=$(cat "$f" 2>/dev/null||echo 0); echo $((n+1))>"$f"
 if [ "$n" -lt 3 ]; then echo "No MCP servers configured"; elif [ "$n" -lt 4 ]; then echo "○ jev  pending"; else echo "✓ jev  connected"; fi;; esac
F
# lag2: cycles every 3 calls (1 server, then 2, 2): a poll that stops at the first read sees 1 listed server, the real poll waits for agreement and sees 2
cat >"$T/lag2" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) f="$(dirname "$0")/clag2"; n=$(cat "$f" 2>/dev/null||echo 0); echo $((n+1))>"$f"
 if [ $((n%3)) = 0 ]; then echo "✓ jev  connected"; else printf '✓ jev  connected\n✓ alpha  connected\n'; fi;; esac
F
chmod +x "$T/lag2"; drive r4c OC-02 OC_BIN="$T/lag2" OC_HOME="$H1"
ok oc02_waits_for_agreement 2 "$(rec $T/r4c/OC-02.json "len(d['iterations'][0]['extra']['listed'])")"
chmod +x "$T/lag"; drive r4a OC-02 OC_BIN="$T/lag" OC_HOME="$H1"; ok oc02_waits_for_registry PASS "$(verd $T/r4a/OC-02.json)"
S9=$(stub s9 $'○ jev  pending'); drive r4b OC-02 OC_BIN="$S9" OC_HOME="$H1"
ok oc02_pending_forever_blind BLIND "$(verd $T/r4b/OC-02.json)"; ok oc02_pending_reason yes "$(grep -c 'still pending' $T/r4b/OC-02.iter1.raw >/dev/null 2>&1 && echo yes || echo no)"
# not --standalone (it lists once, before the registry fills): a stub that answers only to --standalone must NOT make OC-02 PASS
cat >"$T/sa" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) if [ "${3:-}" = "--server" ]; then echo "✓ jev connected"; else echo "✗ jev failed: not-private-serve"; fi;; esac
F
chmod +x "$T/sa"; drive r3a OC-02 OC_BIN="$T/sa" OC_HOME="$H1"; ok oc02_uses_server_not_standalone PASS "$(verd $T/r3a/OC-02.json)"
cat >"$T/sb" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) if [ "${3:-}" = "--standalone" ]; then echo "✓ jev connected"; else echo "✗ jev failed: x"; fi;; esac
F
chmod +x "$T/sb"; drive r4c OC-02 OC_BIN="$T/sb" OC_HOME="$H1"; ok oc02_standalone_not_used FAIL "$(verd $T/r4c/OC-02.json)"
# ---------- OC-02 against the REAL opencode with a fixture HOME + fixture MCP server (gate logic; real binary, real serve, real registry timing)
mklive(){ local h; h=$(mkhome "$1"); mkdir -p "$h/.local/share/opencode"; printf '%s' "$2" >"$h/.config/opencode/opencode.json"; echo "$h"; }
HL=$(mklive live1 "{\"mcp\":{\"jev\":{\"type\":\"local\",\"command\":[\"python3\",\"-I\",\"$FIX/mcp_probe.py\"]}}}")
drive l1 OC-02 OC_HOME="$HL" OC_MCP_BOUND=60 OC_TIMEOUT=20; ok oc02_real_binary_fixture_pass PASS "$(verd $T/l1/OC-02.json)"
ok oc02_real_records_listed yes "$(rec $T/l1/OC-02.json "'yes' if d['identity'].get('listed',{}).get('jev')=='ok' and d['identity'].get('registry_stable_after_s') is not None and d['identity']['serve_exe_realpath'] and d['live_evidence'] is False else 'no'")"
HB=$(mklive live2 '{"mcp":{"jev":{"type":"local","command":["/nonexistent-cmd-oc"]}}}')
drive l2 OC-02 OC_HOME="$HB" OC_MCP_BOUND=60 OC_TIMEOUT=20; ok oc02_real_binary_failed_server_fail FAIL "$(verd $T/l2/OC-02.json)"
HE=$(mklive live3 '{}'); drive l3 OC-02 OC_HOME="$HE" OC_MCP_BOUND=8 OC_TIMEOUT=20; ok oc02_real_binary_no_servers_blind BLIND "$(verd $T/l3/OC-02.json)"
# no leftover serve / fixture MCP process from our private serves (positive control: a planted marker process IS seen)
( exec -a oc-matrix-plant sleep 25 ) & PL=$!; sleep 0.5
ok leftover_positive_control 1 "$(leftover oc-matrix-plant)"; kill "$PL" 2>/dev/null; wait "$PL" 2>/dev/null
ok oc02_no_leftover_processes 0 "$(leftover "$FIX/mcp_probe.py")"

# ---------- OC-02F is OPT-IN and default-off must not touch opencode at all
LOGSTUB="$T/logstub"; printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; *) echo "$*" >>"%s/calls.log";; esac\n' "$T" >"$LOGSTUB"; chmod +x "$LOGSTUB"
drive o1 OC-02F OC_BIN="$LOGSTUB" OC_HOME="$H1" OC_PROC_ROOT="$FP"
ok oc02f_default_skip SKIP "$(verd $T/o1/OC-02F.json)"; ok oc02f_default_reason daemon_observation_opt_in "$(J x $T/o1/OC-02F.json reason)"
ok oc02f_default_no_opencode_call 0 "$([ -f "$T/calls.log" ] && wc -l <"$T/calls.log" || echo 0)"
# opt-in but two candidate daemons => cannot attribute => BLIND
FP2="$T/fproc2"; mkdir -p "$FP2/4242" "$FP2/4244"; for q in 4242 4244; do cp "$FP/4242/cmdline" "$FP2/$q/cmdline"; statline $q 1 >"$FP2/$q/stat"; ln -s "$(command -v bash)" "$FP2/$q/exe"; done
drive o2 OC-02F OC_BIN="$S1" OC_HOME="$H1" OC_DAEMON_OBSERVE=1 OC_PROC_ROOT="$FP2" OC_DAEMON_GAP=0; ok oc02f_two_daemons_blind BLIND "$(verd $T/o2/OC-02F.json)"
# opt-in with no daemon at all => BLIND
EP="$T/eproc"; mkdir -p "$EP"; drive o3 OC-02F OC_BIN="$S1" OC_HOME="$H1" OC_DAEMON_OBSERVE=1 OC_PROC_ROOT="$EP" OC_DAEMON_GAP=0; ok oc02f_no_daemon_blind BLIND "$(verd $T/o3/OC-02F.json)"
# cold start: the call makes the daemon grow children (fake proc child appears during the call) => BLIND, never a FAIL
cat >"$T/cold" <<F
#!/usr/bin/env bash
case "\$1" in --version) echo "opencode v2.3.2";; mcp) n=\$(cat "$T/ccold" 2>/dev/null||echo 0); echo \$((n+1))>"$T/ccold"; mkdir -p "$FP/43\$n"; printf "43\$n (kid) S 4242 1 1 0 -1 0 0 0 0 0 0 0 0 0 20 0 1 0 999 1 1\n" >"$FP/43\$n/stat"; echo "✓ jev connected"; echo "✗ alpha failed: Request timed out";; esac
F
chmod +x "$T/cold"; drive o4 OC-02F OC_BIN="$T/cold" OC_HOME="$H1" $OBS
ok oc02f_cold_start_blind BLIND "$(verd $T/o4/OC-02F.json)"
ok oc02f_cold_start_counts yes "$(rec $T/o4/OC-02F.json "'yes' if d['identity']['daemon_descendants_after']>d['identity']['daemon_descendants_before'] else 'no'")"
rm -rf "${FP:?}"/43*
# unstable daemon answer within the run => BLIND
cat >"$T/s7" <<'F'
#!/usr/bin/env bash
case "$1" in --version) echo "opencode v2.3.2";; mcp) f="$(dirname "$0")/c7"; n=$(cat "$f" 2>/dev/null||echo 0); echo $((n+1))>"$f"; echo "✓ jev connected"; echo "✓ alpha connected"; echo "✓ beta connected"; echo "✓ cf connected"; [ "$n" -ge 1 ] && echo "✗ zeta failed: x";; esac
F
chmod +x "$T/s7"; drive r3c OC-02F OC_BIN="$T/s7" OC_HOME="$H1" $OBS; ok oc02f_unstable_daemon_blind BLIND "$(verd $T/r3c/OC-02F.json)"
S5=$(stub s5 $'✓ jev connected\n✗ alpha failed: Request timed out after 30000ms\n✓ beta connected\n✓ cf connected')
drive r3b OC-02F OC_BIN="$S5" OC_HOME="$H1" $OBS
ok oc02f_reason_recorded yes "$(rec $T/r3b/OC-02F.json "'yes' if 'Request timed out' in json.dumps(d['identity'].get('failure_reasons',{})) else 'no'")"
# declared list also from opencode.jsonc (m-4): jsonc-only declared server absent from list => FAIL
H8=$(mkhome h); cfg "$H8" '{"mcp":{"jev":{"type":"local"},"alpha":{"type":"local"},"beta":{"type":"local"},"cf":{"type":"local"}}}'
printf '{"mcp":{"servers":{"codegraph":{"type":"local"}}}}' >"$H8/.config/opencode/opencode.jsonc"
drive r3d OC-02F OC_BIN="$S1" OC_HOME="$H8" $OBS; ok oc02f_jsonc_declared_missing FAIL "$(verd $T/r3d/OC-02F.json)"
# m3-3: trailing-comma + comments jsonc (opencode accepts it) must still declare codegraph; an UNPARSEABLE config is BLIND, never silently skipped
printf '{\n // comment\n "mcp": {"servers": {"codegraph": {"type":"local",},}, }, /* x */\n}\n' >"$H8/.config/opencode/opencode.jsonc"
drive r4d OC-02F OC_BIN="$S1" OC_HOME="$H8" $OBS; ok m3_3_trailing_comma_jsonc_declared FAIL "$(verd $T/r4d/OC-02F.json)"
printf '{"mcp":' >"$H8/.config/opencode/opencode.jsonc"
drive r4e OC-02F OC_BIN="$S1" OC_HOME="$H8" $OBS; ok m3_3_unparseable_config_blind BLIND "$(verd $T/r4e/OC-02F.json)"

# ---------- OC-01 (kept) + identity fields (M11)
drive base OC-01,OC-07,OC-08,OC-10,OC-11
ok base_oc01 PASS "$(verd $T/base/OC-01.json)"; ok base_oc07 PASS "$(verd $T/base/OC-07.json)"
ok base_oc08 PASS "$(verd $T/base/OC-08.json)"; ok base_oc10 PASS "$(verd $T/base/OC-10.json)"; ok base_oc11 PASS "$(verd $T/base/OC-11.json)"
ok ident_binsha_present yes "$(python3 -I -c "import json;d=json.load(open('$T/base/OC-01.json'));print('yes' if len(d['identity']['bin_sha256'])==64 and d['identity']['bin_realpath'].startswith('/') and d['identity']['version_out'] else 'no')" 2>&1)"
ok ident_oc08_serve_exe yes "$(python3 -I -c "import json;d=json.load(open('$T/base/OC-08.json'));i=d['identity'];print('yes' if i.get('serve_exe_realpath') and len(i.get('serve_exe_sha256',''))==64 else 'no')" 2>&1)"
# a default run (only scope knobs) IS live evidence and records its command and paths
ok base_live_evidence yes "$(rec $T/base/OC-01.json "'yes' if d['live_evidence'] is True and d['identity']['run_context']['target_redirects']==[] and 'OC_EVID_DIR' in d['identity']['run_context']['overrides'] and d['identity']['run_context']['argv'] else 'no'")"
drive m11 OC-01 OC_BIN="$S1"
ok M11_stub_identity_differs yes "$(python3 -I -c "
import json
a=json.load(open('$T/base/OC-01.json'))['identity'];b=json.load(open('$T/m11/OC-01.json'))['identity']
print('yes' if a['bin_sha256']!=b['bin_sha256'] and a['bin_realpath']!=b['bin_realpath'] else 'no')")"
ok stub_run_not_live yes "$(rec $T/m11/OC-01.json "'yes' if d['live_evidence'] is False and d['identity']['run_context']['overrides']['OC_BIN'].endswith('/s1') else 'no'")"
drive m1 OC-01 OC_EXPECT_VERSION=0.0.0; ok mut_wrong_version FAIL "$(verd $T/m1/OC-01.json)"; ok rc_fail_is_1 1 "$RC"
ok expect_version_not_live yes "$(rec $T/m1/OC-01.json "'yes' if d['live_evidence'] is False and 'OC_EXPECT_VERSION' in d['identity']['run_context']['target_redirects'] else 'no'")"
drive m2 OC-01 OC_BIN=/nonexistent/opencode; ok mut_missing_bin BLIND "$(verd $T/m2/OC-01.json)"; ok rc_blind_is_2 2 "$RC"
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
# m3-6: BLIND-only run exits 2, FAIL run exits 1, FAIL beats BLIND
drive x1 OC-02 OC_BIN="$S4" OC_HOME="$H1"; ok blind_only_rc_2 2 "$RC"
S10=$(stub s10 $'✓ jev  connected\n○ alpha  pending'); drive x3 OC-02 OC_BIN="$S10" OC_HOME="$H1"; ok oc02_partial_pending_blind BLIND "$(verd $T/x3/OC-02.json)"
# ---------- model-bearing SKIP + evidence integrity
drive m4s OC-03,OC-04,OC-05,OC-06,OC-09,OC-01; for id in OC-03 OC-04 OC-05 OC-06 OC-09; do ok "skip_$id" SKIP "$(verd $T/m4s/$id.json)"; done
( cd "$T/base" && sha256sum -c SHA256SUMS >/dev/null 2>&1 ); ok sums_ok 0 $?
printf x >>"$T/base/OC-01.json"; ( cd "$T/base" && sha256sum -c SHA256SUMS >/dev/null 2>&1 ); r=$?; [ $r -ne 0 ] && r=1; ok sums_tamper_detected 1 "$r"
# secrets: serve password must not appear in any evidence (positive control below)
ok no_serve_password 0 "$(grep -rlE 'password [A-Za-z0-9_-]{20,}' "$T/base" "$T/l1" | wc -l)"

# =================== ROUND 3 ===================
printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) f="$(dirname "$0")/c5"; n=$(cat "$f" 2>/dev/null||echo 0); echo $((n+1))>"$f"; echo "{\\"jsonrpc\\":\\"2.0\\",\\"id\\":1,\\"result\\":{\\"protocolVersion\\":1,\\"agentInfo\\":{\\"name\\":\\"OpenCode\\",\\"version\\":\\"2.3.2\\"},\\"n\\":$n}}"; sleep 30;; esac\n' >"$T/s5v"; chmod +x "$T/s5v"
printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v9.0.0";; mcp) echo "No MCP servers configured";; esac\n' >"$T/mixed"; chmod +x "$T/mixed"
printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) echo "{\\"jsonrpc\\":\\"2.0\\",\\"id\\":1,\\"result\\":{\\"protocolVersion\\":1,\\"agentInfo\\":{\\"name\\":\\"Other\\",\\"version\\":\\"2.3.2\\"}}}"; sleep 30;; esac\n' >"$T/an"; chmod +x "$T/an"
# ---- (b) OC-02C: legacy SSE and streamable-HTTP transports, gate-logic fixture endpoint
ep(){ python3 -I "$FIX/endpoint_fixture.py" "$1" "$2" & EPPID=$!; sleep 1; }
epstop(){ kill "$EPPID" 2>/dev/null; wait "$EPPID" 2>/dev/null; }
PORT=$(python3 -I -c "import socket;s=socket.socket();s.bind(('127.0.0.1',0));print(s.getsockname()[1])")
H3=$(mkhome c); cfg "$H3" "{\"mcp\":{\"cloudflare-docs\":{\"type\":\"remote\",\"url\":\"http://127.0.0.1:$PORT/sse\"}}}"
H5=$(mkhome e); cfg "$H5" "{\"mcp\":{\"cloudflare-docs\":{\"type\":\"remote\",\"url\":\"http://127.0.0.1:$PORT/mcp\"}}}"
ep "$PORT" sse-ok; drive r3e OC-02C OC_HOME="$H3"; epstop
ok N3s_healthy_sse_pass PASS "$(verd $T/r3e/OC-02C.json)"
ep "$PORT" html; drive r3f OC-02C OC_HOME="$H3"; epstop; ok oc02c_wrong_ctype_fail FAIL "$(verd $T/r3f/OC-02C.json)"
ep "$PORT" gone; drive r4f OC-02C OC_HOME="$H3"; epstop; ok oc02c_410_fail FAIL "$(verd $T/r4f/OC-02C.json)"
ok oc02c_records_endpoint yes "$(python3 -I -c "import json;d=json.load(open('$T/r3e/OC-02C.json'));print('yes' if d['identity'].get('endpoint_host')=='127.0.0.1' and d['identity'].get('endpoint_ip') and d['identity'].get('transport')=='sse' else 'no')")"
# R3-I5: the successor endpoint speaks streamable HTTP; a healthy one must PASS, broken ones FAIL (the oracle follows the transport)
ep "$PORT" mcp-ok; drive r4g OC-02C OC_HOME="$H5"; epstop; ok oc02c_streamable_pass PASS "$(verd $T/r4g/OC-02C.json)"
ok oc02c_streamable_transport yes "$(rec $T/r4g/OC-02C.json "'yes' if d['identity']['transport']=='streamable-http' else 'no'")"
ep "$PORT" mcp-405; drive r4h OC-02C OC_HOME="$H5"; epstop; ok oc02c_streamable_405_fail FAIL "$(verd $T/r4h/OC-02C.json)"
ep "$PORT" mcp-empty; drive r4i OC-02C OC_HOME="$H5"; epstop; ok oc02c_streamable_no_result_fail FAIL "$(verd $T/r4i/OC-02C.json)"
ep "$PORT" mcp-html; drive r4j OC-02C OC_HOME="$H5"; epstop; ok oc02c_streamable_html_fail FAIL "$(verd $T/r4j/OC-02C.json)"
# ---- (c) OC-07 partial line then stall must finish within bound (N11)
PL="$T/partial"; printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) printf "{\\"jsonrpc\\""; sleep 40;; esac\n' >"$PL"; chmod +x "$PL"
SECONDS=0; timeout 90 env OC_EVID_DIR="$T/n11" OC_ONLY=OC-07 OC_TIMEOUT=3 OC_BIN="$PL" python3 -I "$DRV" >/dev/null 2>&1
ok N11_partial_line_fail FAIL "$(verd $T/n11/OC-07.json)"; [ "$SECONDS" -lt 30 ] && b=bounded || b=hung; ok N11_bounded bounded "$b"
# N5: ACP version differs from --version
acpstub(){ printf '#!/usr/bin/env bash\ncase "$1" in --version) echo "opencode v2.3.2";; acp) echo "%s"; sleep 30;; esac\n' "$2" >"$T/$1"; chmod +x "$T/$1"; echo "$T/$1"; }
V9=$(acpstub v9 '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentInfo\":{\"name\":\"OpenCode\",\"version\":\"9.9.9\"}}}')
drive n5 OC-07 OC_BIN="$V9"; ok N5_acp_version_mismatch FAIL "$(verd $T/n5/OC-07.json)"
# m3-5: protocolVersion must be an integer
PVS=$(acpstub pvs '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":\"1\",\"agentInfo\":{\"name\":\"OpenCode\",\"version\":\"2.3.2\"}}}')
drive r4k OC-07 OC_BIN="$PVS"; ok m3_5_protocolversion_string_fail FAIL "$(verd $T/r4k/OC-07.json)"
PVM=$(acpstub pvm '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"agentInfo\":{\"name\":\"OpenCode\",\"version\":\"2.3.2\"}}}')
drive r4l OC-07 OC_BIN="$PVM"; ok m3_5_protocolversion_missing_fail FAIL "$(verd $T/r4l/OC-07.json)"
PVG=$(acpstub pvg '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentInfo\":{\"name\":\"OpenCode\",\"version\":\"2.3.2\"}}}')
drive r4m OC-07 OC_BIN="$PVG"; ok acp_stub_good_pass PASS "$(verd $T/r4m/OC-07.json)"
# ---- (d) OC-11 stale copy / plain dir / empty SKILL.md / missing front matter
SK2="$T/sk2"; mkdir -p "$SK2/src/a" "$SK2/stale/a" "$SK2/w"; printf -- '---\nname: a\n---\nx\n' >"$SK2/src/a/SKILL.md"; cp "$SK2/src/a/SKILL.md" "$SK2/stale/a/SKILL.md"
ln -s "$SK2/stale/a" "$SK2/w/a"; drive n1 OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok N1_stale_copy_outside_src FAIL "$(verd $T/n1/OC-11.json)"
rm "$SK2/w/a"; mkdir "$SK2/w/a"; : >"$SK2/w/a/SKILL.md"; drive n1b OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok N1b_plain_dir_empty_skill FAIL "$(verd $T/n1b/OC-11.json)"
rm -rf "${SK2:?}/w/a"; : >"$SK2/src/a/SKILL.md"; ln -s "$SK2/src/a" "$SK2/w/a"; drive n1c OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok oc11_empty_skill_md FAIL "$(verd $T/n1c/OC-11.json)"
printf 'no frontmatter\n' >"$SK2/src/a/SKILL.md"; drive n1d OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok oc11_no_frontmatter FAIL "$(verd $T/n1d/OC-11.json)"
printf -- '---\nname: a\n---\nx\n' >"$SK2/src/a/SKILL.md"; drive n1e OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"; ok oc11_valid_pass PASS "$(verd $T/n1e/OC-11.json)"
# ---- minors: every numeric knob refused outside its range (m3-1, m3-2); n3-1
drive e7 OC-01 OC_N_ITER=three; ok nonnumeric_iter_refused 4 "$RC"
drive e8 OC-01 OC_TIMEOUT=abc; ok nonnumeric_timeout_refused 4 "$RC"
for v in abc -1 nan inf; do drive "g$v" OC-01 OC_DAEMON_GAP="$v"; ok "daemon_gap_${v}_refused" 4 "$RC"; done
for v in 0 -1 -5; do drive "t$v" OC-01 OC_TIMEOUT="$v"; ok "timeout_${v}_refused" 4 "$RC"; done
for v in 0 -1 abc nan inf; do drive "b$v" OC-01 OC_MCP_BOUND="$v"; ok "mcp_bound_${v}_refused" 4 "$RC"; done
ok refused_writes_no_partial_evidence 0 "$(ls "$T/gnan" 2>/dev/null | wc -l)"
drive n10off OC-10 OC_T10_FORCE_NEG_ENABLE=0; ok n3_1_force_neg_zero_is_off PASS "$(verd $T/n10off/OC-10.json)"
drive e9 OC-01,OC-01; ok dup_ids_deduped 1 "$(python3 -I -c "import json;print(len(json.load(open('$T/e9/summary.json'))['verdicts']))")"
drive n6 OC-08 OC_API_PATH=/api/zz-no-such-api; ok oc08_verdict_uses_route_vs_control PASS "$(verd $T/n6/OC-08.json)"
drive n6b OC-08 OC_CTL_PATH=/api/health; ok S8_control_json_blind BLIND "$(verd $T/n6b/OC-08.json)"
drive n10 OC-10 OC_T10_FORCE_NEG_ENABLE=1; ok S3_neg_control_blind BLIND "$(verd $T/n10/OC-10.json)"
drive n7 OC-01 OC_FORCE_NEEDLE_FAIL=OC-01; ok S7_runtime_needle_blind BLIND "$(verd $T/n7/OC-01.json)"
# ok-positive control for the secret grep (m2-5)
mkdir -p "$T/pw"; echo "password abcdefghijklmnopqrstuvwxyz0123" >"$T/pw/x"; ok pwgrep_positive_control 1 "$(grep -rlE 'password [A-Za-z0-9_-]{20,}' "$T/pw" | wc -l)"
# per-iteration pids kept
ok per_iter_pids yes "$(python3 -I -c "import json;d=json.load(open('$T/base/OC-08.json'));print('yes' if all(i.get('extra',{}).get('serve_pid') for i in d['iterations']) and len({i['extra']['serve_pid'] for i in d['iterations']})==3 else 'no')")"

# =================== ROUND 4: class pass over EVERY env knob (§11.4.276(C)) ===================
ok knob_class_recorded ok "$(python3 -I - "$DRV" <<'PY'
import importlib.util, os, sys
def load(env):
    for k in [k for k in os.environ if k.startswith("OC_")]: del os.environ[k]
    os.environ.update(env)
    s = importlib.util.spec_from_file_location("d", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); return m
base = load({})
bad = []
val = {"OC_N_ITER": "5", "OC_TIMEOUT": "5", "OC_DAEMON_GAP": "1", "OC_MCP_BOUND": "5", "OC_ONLY": "OC-01", "OC_DAEMON_OBSERVE": "1"}
for k in list(base.TARGET_KNOBS) + list(base.SCOPE_KNOBS):
    c = load({k: val.get(k, "x")}).run_context()
    want_live = k in base.SCOPE_KNOBS
    if k not in c["overrides"] or c["live_evidence"] is not want_live or (k in base.TARGET_KNOBS and k not in c["target_redirects"]): bad.append(k)
c = load({"OC_SOMETHING_NEW": "1"}).run_context()
if c["live_evidence"] or "OC_SOMETHING_NEW" not in c["unknown_overrides"]: bad.append("unknown")
c = load({}).run_context()
if not c["live_evidence"] or c["overrides"]: bad.append("clean")
os.environ["XDG_CONFIG_HOME"] = "/x/y"; os.environ["OPENCODE_SOMETHING"] = "secretvalue"
c = load({}).run_context()
if c["ambient_env"].get("XDG_CONFIG_HOME") != "/x/y" or "OPENCODE_SOMETHING" not in c["ambient_opencode_env_names"] or "secretvalue" in str(c): bad.append("ambient")
print("ok" if not bad else "BAD " + ",".join(bad))
PY
)"
ok knob_registry_covers_source yes "$(python3 -I - "$DRV" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
names = set(re.findall(r"\bOC_[A-Z0-9_]+\b", s))
print("yes" if len(names) >= 18 else "no:%d" % len(names))   # positive control: the scan really sees the knob names
PY
)"

# ---- source mutants (reviewer S1-S8,S10,R1-R13 + new): mutate a COPY of the driver, kill = observable differs from pristine
mut(){ # mut NAME OLD NEW EXPECT_PRISTINE IDS [ENV...]   ; kill when mutant verdict/rc != expected
  local name="$1" old="$2" new="$3" exp="$4" ids="$5"; shift 5
  mkdir -p "$T/mut/$name"; python3 -I - "$DRV" "$T/mut/$name/d.py" "$old" "$new" <<'PY'
import sys
s=open(sys.argv[1]).read(); assert s.count(sys.argv[3])==1, ("mutation anchor count", s.count(sys.argv[3]))
open(sys.argv[2],"w").write(s.replace(sys.argv[3],sys.argv[4]))
PY
  [ $? -eq 0 ] || { fail=$((fail+1)); echo "FAIL mutant_$name (anchor)"; return; }
  if [ "$ids" = SELFTEST ]; then OC_ROOT="$ROOT" python3 -I "$T/mut/$name/d.py" --selftest >/dev/null 2>&1; got=$?; exp=0
  elif [ "${ids:0:6}" = FIELD: ]; then # FIELD:<ID>:<python expr over d>
    local id="${ids#FIELD:}"; local ex="${id#*:}"; id="${id%%:*}"
    env OC_ROOT="$ROOT" OC_EVID_DIR="$T/mut/$name/ev" OC_ONLY="$id" OC_TIMEOUT=8 OC_MCP_BOUND=6 "$@" python3 -I "$T/mut/$name/d.py" >/dev/null 2>&1
    got="$(rec "$T/mut/$name/ev/$id.json" "$ex")"
  else env OC_ROOT="$ROOT" OC_EVID_DIR="$T/mut/$name/ev" OC_ONLY="${ids%%:*}" OC_TIMEOUT=8 OC_MCP_BOUND=6 "$@" python3 -I "$T/mut/$name/d.py" >/dev/null 2>&1; got=$?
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
# reviewer round-3 mutants (verbatim intent; anchors adapted to the new code)
printf 'no frontmatter\n' >"$SK2/src/a/SKILL.md"
mut R1b_frontmatter 'return bool(t.strip()) and t.startswith("---")' 'return bool(t.strip())' FAIL OC-11:OC-11 OC_SKILLS_SRC="$SK2/src" OC_SKILLS_WIRED="$SK2/w"
mut R2_protover 'isinstance(j.get("result", {}).get("protocolVersion"), int)' 'True' FAIL OC-07:OC-07 OC_BIN="$PVS"
mut R2b_protover_missing 'isinstance(j.get("result", {}).get("protocolVersion"), int)' 'True' FAIL OC-07:OC-07 OC_BIN="$PVM"
mut R4_daemon_empty 'return found[:3]' 'return []' PASS OC-02F:OC-02F OC_BIN="$S1" OC_HOME="$H1" OC_DAEMON_OBSERVE=1 OC_PROC_ROOT="$FP" OC_DAEMON_GAP=0
mut R5_reasons_empty 'return {k: v[:160] for k, v in out.items()}' 'return {}' yes "FIELD:OC-02:'yes' if 'Request timed out' in json.dumps(d['identity'].get('failure_reasons',{})) else 'no'" OC_BIN="$S5" OC_HOME="$H1"
printf '{"mcp":{"servers":{"codegraph":{"type":"local"}}}}' >"$H8/.config/opencode/opencode.jsonc"
mut R6b_drop_jsonc 'for fn in (CFG, CFG.with_suffix(".jsonc")):' 'for fn in (CFG,):' FAIL OC-02F:OC-02F OC_BIN="$S1" OC_HOME="$H8" OC_DAEMON_OBSERVE=1 OC_PROC_ROOT="$FP" OC_DAEMON_GAP=0
ep "$PORT" html; mut R9b_sse_ctype 'status == 200 and "text/event-stream" in (ctype or "")' 'status == 200' FAIL OC-02C:OC-02C OC_HOME="$H3"; epstop
mut R11_blind_exit0 'else 2 if BLIND in vs else 3' 'else 0 if BLIND in vs else 3' 2 OC-02 OC_BIN="$S4" OC_HOME="$H1"
mut R11b_fail_exit 'return 1 if FAIL in vs' 'return 0 if FAIL in vs' 1 OC-01 OC_EXPECT_VERSION=0.0.0
mut R13_missing_ignored 'missing = sorted(set(declared) - set(L))' 'missing = []' FAIL OC-02F:OC-02F OC_BIN="$S2" OC_HOME="$H1" $OBS
# round-4 new mutants
ep "$PORT" gone; mut R3I4_sse_always_pass 'return (PASS if status == 200 and "text/event-stream" in (ctype or "") else FAIL), f"http={status}' 'return (PASS), f"http={status}' FAIL OC-02C:OC-02C OC_HOME="$H3"; epstop
mut K1_registry_drops_knob '"OC_BIN", "OC_EXPECT_VERSION", "OC_HOME", ' '"OC_BIN", "OC_EXPECT_VERSION", ' 0 SELFTEST
mut K2_live_always_true '"live_evidence": not redirects' '"live_evidence": True' yes "FIELD:OC-12:'yes' if d['live_evidence'] is False else 'no'" OC_HOME="$H2"
mut K3_overrides_not_recorded 'setv = {k: clean(v) for k, v in os.environ.items() if k.startswith("OC_")}' 'setv = {}' yes "FIELD:OC-12:'yes' if 'OC_HOME' in d['identity']['run_context']['overrides'] else 'no'" OC_HOME="$H2"
mut P1_poll_single_read 'if key and not pending(out) and key == prev:' 'if key and not pending(out):' 2 "FIELD:OC-02:len(d['iterations'][0]['extra']['listed'])" OC_BIN="$T/lag2" OC_HOME="$H1"
mut P2_no_pending_check 'if key and not pending(out) and key == prev:' 'if key and key == prev:' BLIND OC-02:OC-02 OC_BIN="$S10" OC_HOME="$H1"
mut D1_cold_start_ignored 'if after > before:' 'if False:' BLIND OC-02F:OC-02F OC_BIN="$T/cold" OC_HOME="$H1" $OBS
mut D2_two_daemons_ok 'if len(ident) != 1:' 'if len(ident) < 1:' BLIND OC-02F:OC-02F OC_BIN="$S1" OC_HOME="$H1" OC_DAEMON_OBSERVE=1 OC_PROC_ROOT="$FP2" OC_DAEMON_GAP=0
mut D3_opt_in_ignored 'if tid in OPT_IN and not OPT_IN[tid][1]():' 'if False:' SKIP OC-02F:OC-02F OC_BIN="$LOGSTUB" OC_HOME="$H1" OC_PROC_ROOT="$FP"
printf '{"mcp":' >"$H8/.config/opencode/opencode.jsonc"
mut J2_unparseable_skipped 'bad.append(fn.name)' 'pass' BLIND OC-02F:OC-02F OC_BIN="$S1" OC_HOME="$H8" $OBS
mut G1_gap_unvalidated 'DAEMON_GAP = _flt("OC_DAEMON_GAP", "5")' 'DAEMON_GAP = 5.0' 4 OC-01 OC_DAEMON_GAP=nan
mut G2_timeout_range 'TIMEOUT if TIMEOUT is not None and TIMEOUT > 0 else None' 'TIMEOUT' 4 OC-01 OC_TIMEOUT=0
mut G3_neg_zero_on 'FORCE_NEG = os.environ.get("OC_T10_FORCE_NEG_ENABLE", "") not in ("", "0")' 'FORCE_NEG = bool(os.environ.get("OC_T10_FORCE_NEG_ENABLE"))' PASS OC-10:OC-10 OC_T10_FORCE_NEG_ENABLE=0
ep "$PORT" mcp-ok; mut T1_streamable_ctype_ignored 'okc = "application/json" in ct or "text/event-stream" in ct' 'okc = True' PASS OC-02C:OC-02C OC_HOME="$H5"; epstop

echo "passed=$pass failed=$fail"; [ "$fail" -eq 0 ]
