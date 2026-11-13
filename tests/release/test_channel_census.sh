#!/usr/bin/env bash
# tests/release/test_channel_census.sh — the channel census of the release scripts (round 6, structural).
#
# Class (§11.4.289(C)): unit test. Part 1 checks the static instrument (tests/release/channel_census.py) on a
# fixture with known invocations (control needles, both directions). Part 2 runs the lint on the real scripts
# and on mutated copies (a new command, a changed line, a secret channel on the wrong row, a new reference to
# a secret variable, a value outside the vocabulary): each must be a finding. Part 3 runs the publisher and the
# derive script with a recorder in front of every command of the table (real commands behind the recorders,
# a local stub server for the API): every command seen at run time is in the table, and no argv and no
# environment of any child holds the token. Exit 0 when every case passes; prints "RESULT: pass=N fail=M".
set -u
export RELEASE_ENV_KEEP="CEN_LOG"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
CEN="$HERE/channel_census.py"; TAB="${CHANNELS_TSV:-$HERE/channels.tsv}"
SCRIPTS=("$ROOT/scripts/release/derive_release_facts.sh" "$ROOT/scripts/release/redact_cut.sh" "$ROOT/scripts/release/tag_and_release.sh" "$ROOT/scripts/release_publish_gitea.sh")
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
W="$(mktemp -d "${TMPDIR:-/tmp}/cen_test.XXXXXX")"; : "${W:?}"; SRV=""
cleanup(){ [ -n "$SRV" ] && [ "$SRV" -gt 1 ] && kill "$SRV" 2>/dev/null; [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM   # round 7 (L5): a signal ends the suite (the EXIT trap cleans up); a handler that returns would let the suite run on

# ---- part 1: the instrument on a fixture (every line is a control needle) ----
cat >"$W/fix.sh" <<'FIX'
#!/usr/bin/env bash
nt() { timeout -k 1 3 "$@"; }
net() { nt git -c x=1 "$@"; }
curl -q http://h.invalid/a
x="$(nt gh api repos/x --jq .id)"
printf 'q' | sqlite3 db.sqlite
TAG="$TAG" awk 'BEGIN{print}'
y="$(net fetch -q origin)"
FOO=bar git status
if true; then grep -q a b; fi
echo "curl is not run here"
# curl in a comment
z='multi
curl line
jq'
case "$k" in curl|jq) : ;; esac
u="$(uname)"; v="$(date|tr a b)"
case "$1" in -h|--help) sed -n 1p "$0" ;; *) id -u ;; esac
exec -c -a mark "$BASH" "$0" "$@" 9< <(printf x)
exec 9<&-
{ exec 3>/dev/null; } 2>/dev/null
FIX
got="$(python3 "$CEN" list "$W/fix.sh" | cut -f2,3 | tr '\t' ':' | sort -t: -k1,1n | tr '\n' ' ')"
want="2:timeout 3:git 4:curl 5:gh 6:sqlite3 7:awk 8:git 9:git 10:grep 17:date 17:tr 17:uname 18:id 18:sed 19:bash "
[ "$got" = "$want" ] && ok "instrument: the fixture invocations are found exactly (quotes, comments, case patterns, wrappers, exec of \"$BASH\" and exec with redirections only)" || bad "instrument: got '$got' want '$want'"
printf 'echo "%s"\n' '$_rpg_tok' >"$W/sec.sh"
python3 "$CEN" list "$W/sec.sh" | grep -qP '\t-\t' && ok "instrument: a line naming a secret variable is listed (control needle)" || bad "instrument: secret reference not listed"

# ---- part 2: the lint on the real scripts and on mutated copies ----
out="$(python3 "$CEN" lint "$TAB" "${SCRIPTS[@]}")"; rc=$?
[ $rc -eq 0 ] && ok "lint: the table matches the scripts (rc 0)" || bad "lint rc=$rc: $(printf '%s\n' "$out" | head -5)"
n="$(printf '%s\n' "$out" | sed -n 's/^CENSUS invocations=\([0-9]*\).*/\1/p')"
[ "${n:-0}" -ge 100 ] && ok "lint: the census counts $n invocations (positive needle)" || bad "lint: census count ${n:-none}"
mkdir -p "$W/m/release"; mut(){ # NAME SED-ON-PUBLISHER EXPECT [TABLE]
  cp "${SCRIPTS[@]:0:3}" "$W/m/release/"; cp "${SCRIPTS[3]}" "$W/m/"
  sed -i "$2" "$W/m/release_publish_gitea.sh"
  o="$(python3 "$CEN" lint "${4:-$TAB}" "$W/m/release/derive_release_facts.sh" "$W/m/release/redact_cut.sh" "$W/m/release/tag_and_release.sh" "$W/m/release_publish_gitea.sh")"; r=$?
  if [ $r -eq 1 ] && printf '%s\n' "$o" | grep -q "$3"; then ok "lint finds: $1"; else bad "lint misses $1 (rc $r): $(printf '%s\n' "$o" | head -3)"; fi; }
mut "a new command with no row" '$a curl -q http://h.invalid/x' 'no row: release_publish_gitea.sh:.* curl'
mut "a changed line (stale row and no row)" 's/^W="$(mktemp -d /W="$(mktemp -d -q /' 'stale row'
mut "a new reference to the token" '$a echo "$_rpg_tok" >/dev/null' 'secret reference with no secret-ref'
mut "a new command fed the token by a pipe" '$a printf %s "$_rpg_tok" | sha256sum' 'no row: release_publish_gitea.sh:.* sha256sum'
mut "an external command before rc_env_clean" '/^rc_env_clean/i : "$(uname)"' 'external command before rc_env_clean'
mut "rc_env_clean removed from the publisher" 's/^rc_env_clean /: rc_env_clean /' 'never calls rc_env_clean'
awk -F '\t' 'BEGIN{OFS="\t"} $1=="tag_and_release.sh" && $2=="git" && !d {$5="allowlist+token"; d=1} {print}' "$TAB" >"$W/t1.tsv"
mut "a secret channel on a row that may not carry it" 's/^$//' 'secret channel env=allowlist+token' "$W/t1.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="release_publish_gitea.sh" && $2=="jq" && !d {$6="argv-token"; d=1} {print}' "$TAB" >"$W/t2.tsv"
mut "a value outside the vocabulary" 's/^$//' 'is not in the vocabulary' "$W/t2.tsv"
grep -v -P '^release_publish_gitea\.sh\tcurl\t' "$TAB" >"$W/t3.tsv"
mut "the curl row removed (no row, and its token line is unlisted)" 's/^$//' 'no row: release_publish_gitea.sh:.* curl' "$W/t3.tsv"
: >"$W/empty.tsv"; o="$(python3 "$CEN" lint "$W/empty.tsv" "${SCRIPTS[@]}")"; [ $? -eq 2 ] && ok "lint: an empty table is BLIND (rc 2), never clean" || bad "lint: empty table: $o"

# ---- part 3: runtime recorders generated from the table and from the instrument ----
REC="$W/rec"; mkdir -p "$REC"; CEN_LOG="$W/cen.log"; : >"$CEN_LOG"; export CEN_LOG
mapfile -t TCMDS < <(python3 "$CEN" commands "$TAB")
# round 6 (K5 class): a command with no row is recorded too, so the runtime half does not depend on the table being
# complete: the recorders cover every table command and every command the instrument finds in the scripts
mapfile -t CMDS < <({ printf '%s\n' "${TCMDS[@]}"; python3 "$CEN" list "${SCRIPTS[@]}" | awk -F '\t' '$3 != "-" {print $3}'; } | sort -u)
[ "${#TCMDS[@]}" -ge 10 ] && [ "${#CMDS[@]}" -ge "${#TCMDS[@]}" ] && ok "runtime: ${#CMDS[@]} commands (${#TCMDS[@]} from the table) get a recorder (control needle)" || bad "runtime: commands: ${#CMDS[@]} table: ${#TCMDS[@]}"
# the recorders call only absolute paths (a recorder that ran "sed" through PATH would call itself)
ENVB="$(command -v env)"; AWKB="$(command -v awk)"
for c in "${CMDS[@]}"; do
  real="$(command -v "$c" 2>/dev/null)" || continue
  printf '#!/bin/sh\n{ printf "== %%s\\n" "%s"; for a in "$@"; do printf "A %%s\\n" "$a"; done; "%s" | "%s" "{print \\"E \\" \\$0}"; } >>"$CEN_LOG"\nexec "%s" "$@"\n' "$c" "$ENVB" "$AWKB" "$real" >"$REC/$c"; chmod +x "$REC/$c"
done
# an unknown command the scripts must not run is caught: every recorded name is in the table
T="CENSUSTOKEN123456"
P="$W/pub"; mkdir -p "$P"; ( cd "$P" && git init -q . && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m c && git tag rel-1 )
printf '## rel-1 — y\nnotes\n' >"$P/CHANGELOG.md"
cat >"$W/stub.py" <<'PY'
import http.server, json, sys
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _s(self, c, b):
        d = json.dumps(b).encode(); self.send_response(c); self.send_header('Content-Length', str(len(d))); self.end_headers(); self.wfile.write(d)
    def do_GET(self): self._s(404, {})
    def do_POST(self):
        self.rfile.read(int(self.headers['Content-Length'])); self._s(201, {"id": 1})
http.server.HTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
PY
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
python3 "$W/stub.py" "$PORT" & SRV=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do (exec 3<>/dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 0.3; done
BASH_BIN="$(command -v bash)"; TO_BIN="$(command -v timeout)"
out="$(cd "$P" && PATH="$REC:$PATH" M3W_GITEA_TOKEN=$T XYZ_TOKEN=ZZCENXYZ "$TO_BIN" 60 "$BASH_BIN" "${SCRIPTS[3]}" --tag rel-1 --base-url "http://127.0.0.1:$PORT" </dev/null 2>&1)"; rc=$?
[ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q '^CREATED' && ok "runtime: the publisher run completes (control, rc 0)" || bad "runtime: publisher rc=$rc $out"
grep -qx '== curl' "$CEN_LOG" && ok "runtime: the curl call is recorded (control needle)" || bad "runtime: curl not recorded (recorders blind)"
grep -q '^A .*/api/v1/repos/' "$CEN_LOG" && ok "runtime: the request URL is in the recorded argv (positive needle)" || bad "runtime: argv census blind"
unk=""; while IFS= read -r c; do printf '%s\n' "${TCMDS[@]}" | grep -qx -- "$c" || unk="$unk $c"; done < <(sed -n 's/^== //p' "$CEN_LOG" | sort -u)
[ -z "$unk" ] && ok "runtime: every command the publisher ran is in the table" || bad "runtime: commands not in the table:$unk"
grep -q -- "$T" "$CEN_LOG" && { awk -v t="$T" '/^== /{c=$0} index($0,t){print c": "$0}' "$CEN_LOG" | head -5; bad "runtime: the token is in the argv or environment of a child"; } || ok "runtime: no argv and no environment of any child holds the token"
grep -q 'ZZCENXYZ' "$CEN_LOG" && bad "runtime: a caller *TOKEN* variable reaches a child" || ok "runtime: no caller *TOKEN* variable reaches a child"
grep -q '^E PATH=' "$CEN_LOG" && ok "runtime: the environment census reads PATH (control needle)" || bad "runtime: env census blind"
# ---- part 4 (round 7, L5): a SIGTERM ends the mutation harness and the suite it is running ----
# The harness runs with --only control (it starts the control suites); TERM is sent 4 s later. It must exit with
# status 143 through its own handler (python reads the exact status: a process killed by the signal reads -15)
# within 30 s, leave no work directory in its TMPDIR and no suite process behind. RED on the round-6 harness: its
# trap handler returned and bash runs a trap only after the FOREGROUND suite ends, so the run went on for minutes.
H4="$W/h4"; mkdir -p "$H4"
r4="$(python3 -I - "$HERE/test_release_tooling_mutations.sh" "$H4" <<'PYS'
import os, signal, subprocess, sys, time
h, tmp = sys.argv[1:3]
p = subprocess.Popen(["bash", h, "--only", "control"], env=dict(os.environ, TMPDIR=tmp), stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
time.sleep(4)
t0 = time.time(); p.send_signal(signal.SIGTERM)
try:
    rc = p.wait(timeout=30)
except subprocess.TimeoutExpired:
    rc = "timeout"
el = int(time.time() - t0)
time.sleep(1)
left = 0
for q in os.listdir("/proc"):
    if q.isdigit() and int(q) > 1:
        try:
            if tmp.encode() in open("/proc/%s/environ" % q, "rb").read():
                left += 1
        except Exception:
            pass
if rc == "timeout" and p.pid > 1:
    os.killpg(p.pid, signal.SIGKILL)   # own session leader started above (pgid == its pid > 1)
print(rc, el, left, len([d for d in os.listdir(tmp) if d.startswith("rtm_test.")]))
PYS
)"
read -r h4rc h4el h4left h4dirs <<<"$r4"
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
chk "L5 the harness ends on SIGTERM through its handler: exit 143 (${h4el:-?} s after the signal)" "${h4rc:-none}" 143
chk "L5 no process of the harness run is left" "${h4left:-none}" 0
chk "L5 the harness removed its work directory" "${h4dirs:-none}" 0
# ---- round 8 (N5, N6) ----
# N5: --only with a name that is no mutant exits 2 (it ran nothing); control needle: --only with a real name under
# STALE_ONLY=1 (applies the mutant, runs no suite) exits 0 and reports it applies
o5="$(bash "$HERE/test_release_tooling_mutations.sh" --only ZZNOSUCH8 2>&1)"; r5=$?
chk "N5 --only an unknown name: exit 2" "$r5" 2
case "$o5" in *"FAIL --only ZZNOSUCH8: no mutant"*) ok "N5 --only an unknown name: says so" ;; *) bad "N5 --only an unknown name: $o5" ;; esac
o5="$(STALE_ONLY=1 bash "$HERE/test_release_tooling_mutations.sh" --only Z1 2>&1)"; r5=$?
case "$r5:$o5" in 0:*"PASS Z1 applies"*) ok "N5 --only a real name: exit 0 (control needle)" ;; *) bad "N5 --only Z1: rc $r5 $(printf '%s\n' "$o5" | tail -n 2 | tr '\n' ' ')" ;; esac
# N6: suite_exit (tests/release/env_allow.sh): a SKIPPED case is not a PASS unless the caller expects skips
# shellcheck source=tests/release/env_allow.sh
. "${ENV_ALLOW_LIB:-$HERE/env_allow.sh}"   # round 9: ENV_ALLOW_LIB lets the mutation harness test a mutated copy
for c in "0 0 0" "1 0 1" "0 1 77" "1 1 1"; do set -- $c; RELEASE_TESTS_ALLOW_SKIP="" suite_exit "$1" "$2"; chk "N6 suite_exit fail=$1 skipped=$2" "$?" "$3"; done
RELEASE_TESTS_ALLOW_SKIP=1 suite_exit 0 1; chk "N6 suite_exit with RELEASE_TESTS_ALLOW_SKIP=1: a skip is not a failure" "$?" 0
# round 9 (F9, the reviewer's E1): only the exact value 1 allows skips; 0, an empty value and any other word do not
for v in 0 "" yes true 11; do RELEASE_TESTS_ALLOW_SKIP="$v" suite_exit 0 1; chk "N6 suite_exit with RELEASE_TESTS_ALLOW_SKIP='$v': a skip exits 77" "$?" 77; done
RELEASE_TESTS_ALLOW_SKIP=1 suite_exit 1 1; chk "N6 suite_exit with RELEASE_TESTS_ALLOW_SKIP=1: a failure still exits 1" "$?" 1
set --
echo "RESULT: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
