#!/usr/bin/env bash
# UNIT-CLASS test (test doubles: a local Gitea-API stub server and a curl PATH shim, labelled per
# §11.4.289(C)). It proves the script's logic; it is NOT live proof against m3w.org.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
S="${PUBLISH_SCRIPT:-$ROOT/scripts/release_publish_gitea.sh}"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
W="$(mktemp -d)"; : "${W:?}"; SRV=""
cleanup(){ [ -n "$SRV" ] && kill "$SRV" 2>/dev/null; [ -n "${W:-}" ] && [ -d "$W" ] && { . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }; }
trap cleanup EXIT INT TERM
T="SECRET1234567"
cd "$W" && git init -q repo && cd repo && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m c && git tag rel-1 && git tag rel-2
{ printf '# Changelog\n\n## [vNEXT] — unreleased\nUNRELEASED-MARKER\n\n## rel-2 — x\nNOTES-FOR-REL-2\n\n## rel-1 — y\nNOTES-FOR-REL-1\n'; } > CHANGELOG.md
cat > "$W/stub.py" <<'PY'
import http.server,json,sys
rel={}; log=open(sys.argv[2],'a')
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def _s(self,c,b):
        d=json.dumps(b).encode(); self.send_response(c); self.send_header('Content-Length',str(len(d))); self.end_headers(); self.wfile.write(d)
    def _rec(self,body=None):
        log.write(json.dumps({'m':self.command,'p':self.path,'a':self.headers.get('Authorization'),'b':body})+'\n'); log.flush()
    def _auth(self): 
        if self.headers.get('Authorization')!='token '+sys.argv[3]: self._rec(); self._s(401,{}); return False
        return True
    def do_GET(self):
        if not self._auth(): return
        self._rec(); t=self.path.rsplit('/',1)[-1]
        if self.path.endswith('/force302'): self.send_response(302); self.send_header('Location','http://127.0.0.1:1/x'); self.end_headers(); return
        self._s(200,rel[t]) if t in rel else self._s(404,{})
    def do_POST(self):
        if not self._auth(): return
        b=json.loads(self.rfile.read(int(self.headers['Content-Length']))); self._rec(b)
        if b['tag_name'] in rel and rel[b['tag_name']].get('hidden'): self._s(409,{}); return
        b['id']=len(rel)+1; rel[b['tag_name']]=b; self._s(201,b)
    def do_PATCH(self):
        if not self._auth(): return
        b=json.loads(self.rfile.read(int(self.headers['Content-Length']))); self._rec(b)
        rid=int(self.path.rsplit('/',1)[-1]); 
        for k,v in rel.items():
            if v['id']==rid: v.update(b); self._s(200,v); return
        self._s(404,{})
http.server.HTTPServer(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
PY
LOG="$W/req.log"; : > "$LOG"
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
python3 "$W/stub.py" "$PORT" "$LOG" "$T" & SRV=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do (exec 3<>/dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 0.3; done
URL="http://127.0.0.1:$PORT"
run(){ timeout 30 env M3W_GITEA_TOKEN="${TOK:-$T}" bash "$S" "$@" </dev/null 2>&1; }
# 1 token handling
out=$(env -u M3W_GITEA_TOKEN timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null 2>&1); rc=$?
[ $rc -eq 3 ] && echo "$out" | grep -q SKIPPED-NO-TOKEN && ok "missing token -> SKIPPED-NO-TOKEN rc=3" || bad "missing token rc=$rc"
# 2 create with correct section, flags, exact body
out=$(run --tag rel-1 --base-url "$URL" --prerelease --draft); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q '^CREATED' && ok "create" || bad "create rc=$rc $out"
post=$(grep '"m": "POST"' "$LOG" | tail -1)
echo "$post" | jq -e '.b.body|contains("NOTES-FOR-REL-1") and (contains("NOTES-FOR-REL-2")|not) and (contains("UNRELEASED-MARKER")|not)' >/dev/null && ok "notes = exactly the tag's section (no vNEXT, no other tag)" || bad "wrong notes section: $post"
echo "$post" | jq -e '.b.prerelease==true and .b.draft==true and .b.tag_name=="rel-1"' >/dev/null && ok "flags and tag sent" || bad "flags/tag wrong"
# 3 idempotent update -> PATCH to /releases/<id>, flags cleared (documented last-write-wins), body updated
out=$(run --tag rel-1 --base-url "$URL"); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q '^UPDATED' && ok "re-run updates" || bad "update rc=$rc $out"
grep '"m": "PATCH"' "$LOG" | tail -1 | jq -e '.p|endswith("/releases/1")' >/dev/null && ok "PATCH goes to /releases/<id>" || bad "PATCH path wrong"
grep '"m": "PATCH"' "$LOG" | tail -1 | jq -e '.b.prerelease==false and .b.draft==false' >/dev/null && ok "flags last-write-wins" || bad "flags not updated"
# 4 auth + leaks
out=$(TOK=WRONGTOKEN123 run --tag rel-1 --base-url "$URL"); rc=$?
[ $rc -eq 4 ] && ok "bad token -> rc=4" || bad "bad token rc=$rc"
echo "$out" | grep -q WRONGTOKEN123 && bad "token leaked in output" || ok "token not echoed (control: server rejected with 401 above)"
# 5 input refusal
bash "$S" --tag 'a;b' </dev/null >/dev/null 2>&1; [ $? -eq 2 ] && ok "unsafe tag refused" || bad "unsafe tag"
bash "$S" --tag nosuchtag --base-url "$URL" </dev/null >/dev/null 2>&1; [ $? -eq 3 ] && ok "missing tag refused" || bad "missing tag"
for u in http://evil.example http://localhost:@example.invalid http://127.0.0.1:1@example.invalid http://127.0.0.1:80/x https://user@host.example; do
  M3W_GITEA_TOKEN=$T bash "$S" --tag rel-1 --base-url "$u" --dry-run </dev/null >/dev/null 2>&1; [ $? -eq 2 ] && ok "base URL refused: $u" || bad "base URL accepted: $u"
done
timeout 5 bash "$S" --tag </dev/null >/dev/null 2>&1; [ $? -eq 2 ] && ok "trailing --tag does not hang (rc 2)" || bad "trailing --tag hang/rc"
timeout 5 bash "$S" --repo </dev/null >/dev/null 2>&1; [ $? -eq 2 ] && ok "trailing --repo does not hang (rc 2)" || bad "trailing --repo hang/rc"
M3W_GITEA_TOKEN=$T bash "$S" --tag rel-1 --repo '../..' --base-url "$URL" --dry-run </dev/null >/dev/null 2>&1; [ $? -eq 2 ] && ok "repo dot segments refused" || bad "repo dot segments"
# 6 hostile token (curl-config injection)
for t in $'abc"\nurl = "http://127.0.0.1:1/INJECTED' 'ab\cd"ef12345' 'short'; do
  (TOK="$t"; run --tag rel-1 --base-url "$URL" >/dev/null; exit $?); [ $? -eq 3 ] && ok "hostile/short token refused" || bad "hostile token accepted"
done
# 7 changelog rules
rm -f CHANGELOG.md; M3W_GITEA_TOKEN=$T bash "$S" --tag rel-1 --base-url "$URL" </dev/null >/dev/null 2>&1; [ $? -eq 3 ] && ok "no changelog -> refused" || bad "no changelog"
printf '## [Unreleased]\nx\n' > CHANGELOG.md
M3W_GITEA_TOKEN=$T bash "$S" --tag rel-1 --base-url "$URL" </dev/null >/dev/null 2>&1; [ $? -eq 3 ] && ok "no matching section -> refused (never publishes Unreleased)" || bad "unreleased published"
out=$(run --tag rel-2 --base-url "$URL" --generic-notes); [ $? -eq 0 ] && grep '"p": "/api/v1/repos/Helix/constitution/releases"' "$LOG" | tail -1 | jq -e '.b.body=="Release rel-2\n"' >/dev/null && ok "--generic-notes" || bad "generic notes"
# 8 large body (argv limit regression: > 128 KiB)
python3 -c 'print("## rel-2 — big"); print("x"*200000)' > CHANGELOG.md
out=$(run --tag rel-2 --base-url "$URL"); [ $? -eq 0 ] && ok "200 KB notes publish (no argv limit)" || bad "big body failed: $out"
grep '"m": "PATCH"' "$LOG" | tail -1 | jq -e '.b.body|length>199000' >/dev/null && ok "big body delivered intact" || bad "big body truncated"
# 9 dry-run
out=$(M3W_GITEA_TOKEN=$T bash "$S" --tag rel-2 --base-url "$URL" --dry-run </dev/null 2>&1); echo "$out" | grep -q "DRY-RUN: would publish rel-2 on $URL/Helix/constitution" && ok "dry-run names the target" || bad "dry-run: $out"
# 10 argv leak + redirect hardening (curl shim = unit-class double; control needle: URL must be recorded)
SH="$W/shim"; mkdir -p "$SH"; cat > "$SH/curl" <<'SHIM'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ARGV_LOG"
printf '404'
SHIM
chmod +x "$SH/curl"; ARGV_LOG="$W/argv.log"; : > "$ARGV_LOG"
printf '## rel-1 — y\nz\n' > CHANGELOG.md
ARGV_LOG="$ARGV_LOG" PATH="$SH:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null >/dev/null 2>&1
grep -q '/api/v1/repos/' "$ARGV_LOG" && ok "argv instrument sees the request (control needle found)" || bad "argv instrument blind"
grep -q "$T" "$ARGV_LOG" && bad "token in curl argv" || ok "token absent from curl argv"
grep -q -- '^-q ' "$ARGV_LOG" && ok "curl runs with -q (no curlrc)" || bad "curl without -q"
grep -q -- '--max-redirs 0' "$ARGV_LOG" && grep -q -- '--proto =http' "$ARGV_LOG" && ok "no redirects, protocol allow-list" || bad "redirect/proto flags missing"
# 11 (round 5, CON-234 class) curl's stderr is never printed: a curl double that fails with an unredacted URL
# (raw @ in the password) and a second one; the output holds neither secret nor any other byte of curl's message
SH2="$W/shim2"; mkdir -p "$SH2"; cat > "$SH2/curl" <<'SHIM'
#!/usr/bin/env bash
echo "curl: (7) Failed to connect to 'http://u:ZZCURLSECRET@ZZRAWAT@127.0.0.1:1/x' and 'https://v:ZZCURLTWO@h2/y'" >&2
exit 7
SHIM
chmod +x "$SH2/curl"
out=$(PATH="$SH2:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null 2>&1); rc=$?
[ $rc -eq 4 ] && echo "$out" | grep -q 'network/request failure' && ok "curl failure reported (control, rc 4)" || bad "curl failure rc=$rc $out"
echo "$out" | grep -q 'ZZCURLSECRET\|ZZRAWAT\|ZZCURLTWO' && bad "curl stderr: no secret printed" || ok "curl stderr: no secret printed"
echo "$out" | grep -q "network/request failure (curl exit 7, reason class: network-unreachable; curl's own message is withheld" && ok "curl failure: exit status and reason class printed (positive needle)" || bad "curl failure: exit status and class: $out"
echo "$out" | grep -q 'Failed to connect\|h2/y' && bad "curl stderr: no byte of curl's message printed" || ok "curl stderr: no byte of curl's message printed"
# 12 (round 3 G1 class) stderr of other external commands the publisher runs (git here) is redacted when flushed at exit
SH3="$W/shim3"; mkdir -p "$SH3"; REALGIT="$(command -v git)"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = rev-list ] && { echo "warning: https://u:ZZGITSECRET@ZZRAWAT@h.invalid/x" >&2; break; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$SH3/git"; chmod +x "$SH3/git"
out=$(PATH="$SH3:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" --dry-run </dev/null 2>&1); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q '^DRY-RUN' && ok "git warning does not fail the run (control)" || bad "git warning run rc=$rc $out"
echo "$out" | grep -q 'https://<redacted>@h.invalid' && ok "git stderr flushed redacted (positive needle)" || bad "git stderr flushed redacted"
echo "$out" | grep -q 'ZZGITSECRET\|ZZRAWAT' && bad "git stderr: no secret printed" || ok "git stderr: no secret printed"
# 13 (round 4, H2/H3, Q10) the private run directory is removed after a success, a curl failure and a refusal;
# control needle: a curl double records what TMPDIR holds while the publisher runs
PT="$W/ptmp"; mkdir -p "$PT"; SH4="$W/shim4"; mkdir -p "$SH4"; REALCURL="$(command -v curl)"
cat > "$SH4/curl" <<SHIM
#!/usr/bin/env bash
ls -A "\$TMPDIR" >> "\$SEEN"
exec "$REALCURL" "\$@"
SHIM
chmod +x "$SH4/curl"; SEEN="$W/seen"; : > "$SEEN"
printf '## rel-1 — y\nz\n' > CHANGELOG.md
pleft() { find "$PT" -mindepth 1 | wc -l | tr -d ' '; }
TMPDIR="$PT" SEEN="$SEEN" PATH="$SH4:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null >/dev/null 2>&1; rc=$?
[ $rc -eq 0 ] && ok "run dir census: success run (control rc 0)" || bad "run dir census: success rc=$rc"
grep -q '^rpg\.' "$SEEN" && ok "run dir is created under TMPDIR (control needle)" || bad "run dir not seen under TMPDIR (census blind)"
[ "$(pleft)" = 0 ] && ok "nothing left in TMPDIR after a success" || bad "left in TMPDIR after a success: $(pleft)"
TMPDIR="$PT" PATH="$SH2:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null >/dev/null 2>&1
[ "$(pleft)" = 0 ] && ok "nothing left in TMPDIR after a curl failure (err.out removed)" || bad "left in TMPDIR after a curl failure: $(pleft)"
TMPDIR="$PT" M3W_GITEA_TOKEN='bad token!' timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null >/dev/null 2>&1
[ "$(pleft)" = 0 ] && ok "nothing left in TMPDIR after a refusal" || bad "left in TMPDIR after a refusal: $(pleft)"
# 14 (round 4, H2, Q12; round 5 J6) SIGTERM and SIGHUP while curl writes a credential to stderr: nothing left,
# nothing leaked, and the run ends through the script's own trap with exit status 143 / 129 (python reads the
# exact status; without the trap bash is killed by the signal, which bash's own wait reports the same way)
SH5="$W/shim5"; mkdir -p "$SH5"; cat > "$SH5/curl" <<'SHIM'
#!/usr/bin/env bash
cat >/dev/null; echo "curl: (7) 'https://u:ZZSIGCURL@h/x'" >&2; : >"${READY:-/dev/null}"; sleep 3; exit 7
SHIM
chmod +x "$SH5/curl"
for sg in TERM:143 HUP:129; do
  rm -f -- "$W/ready"
  src="$(python3 -I - "${sg%%:*}" "$S" "$SH5" "$PT" "$W/ready" "$URL" "$T" "$W/sig.out" <<'PYS'
import os, signal, subprocess, sys, time
sig, s, sh, pt, ready, url, tok, outf = sys.argv[1:9]
env = dict(os.environ, PATH=sh + ":" + os.environ["PATH"], TMPDIR=pt, READY=ready, M3W_GITEA_TOKEN=tok)
with open(outf, "wb") as o:
    p = subprocess.Popen(["bash", s, "--tag", "rel-1", "--base-url", url], env=env, stdin=subprocess.DEVNULL, stdout=o, stderr=o)
    for _ in range(200):
        if os.path.exists(ready): break
        time.sleep(0.1)
    p.send_signal(getattr(signal, "SIG" + sig))
    print(p.wait(timeout=60))
PYS
)"
  [ "$src" = "${sg#*:}" ] && ok "${sg%%:*}: the publisher ends through its trap (rc $src)" || bad "${sg%%:*}: the publisher rc $src, want ${sg#*:}"
  [ "$(pleft)" = 0 ] && ok "${sg%%:*}: nothing left in TMPDIR" || bad "${sg%%:*}: left in TMPDIR: $(pleft)"
  grep -q ZZSIGCURL "$W/sig.out" && bad "${sg%%:*}: secret printed" || ok "${sg%%:*}: no secret printed"
done
# 15 (round 4, I-4) a non-numeric release id returned by the server is refused, never printed
SH6="$W/shim6"; mkdir -p "$SH6"; cat > "$SH6/curl" <<'SHIM'
#!/usr/bin/env bash
o=""; m=GET; p=""; for a in "$@"; do [ "$p" = -o ] && o="$a"; [ "$p" = -X ] && m="$a"; p="$a"; done
if [ "$m" = POST ]; then printf '{"id":"ZZEVILID\u001b[2J"}' >"$o"; printf 201; else printf '{}' >"$o"; printf 404; fi
SHIM
chmod +x "$SH6/curl"
out=$(PATH="$SH6:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null 2>&1); rc=$?
[ $rc -eq 4 ] && ok "non-numeric created id refused (rc 4)" || bad "non-numeric created id rc=$rc $out"
echo "$out" | grep -q ZZEVILID && bad "server-controlled id printed" || ok "server-controlled id not printed"
# 16 (round 4, I-2) an Authorization header line in curl's stderr is redacted
SH7="$W/shim7"; mkdir -p "$SH7"; cat > "$SH7/curl" <<'SHIM'
#!/usr/bin/env bash
echo "> Authorization: token ZZHDRSECRET" >&2; exit 7
SHIM
chmod +x "$SH7/curl"
out=$(PATH="$SH7:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null 2>&1)
echo "$out" | grep -q ZZHDRSECRET && bad "Authorization header value printed" || ok "Authorization header value not printed"
echo "$out" | grep -q 'network/request failure (curl exit 7, reason class: ' && ok "the failure is reported by exit status and class (positive needle)" || bad "curl failure not reported: $out"
echo "$out" | grep -q 'Authorization' && bad "no byte of the header line is printed" || ok "no byte of the header line is printed"

# ---- round 5 (structural, CON-234 class) ----
# 17 (J4) the token reaches curl on its standard input (-K -), never in a file: the curl double records its argv and
# its stdin, and lists every file under TMPDIR while it runs. Control needles: the token IS in the recorded stdin.
SH8="$W/shim8"; mkdir -p "$SH8"; PT8="$W/ptmp8"; mkdir -p "$PT8"; REC="$W/rec8"; mkdir -p "$REC"
cat > "$SH8/curl" <<'SHIM'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$REC/argv"; cat >>"$REC/stdin"; find "$TMPDIR" -type f -exec cat {} + >>"$REC/tmpfiles" 2>/dev/null
for d in "$TMPDIR"/rpg.*; do [ -d "$d" ] && stat -c %a "$d" >>"$REC/mode"; done
env >>"$REC/env"
o=""; p=""; for a in "$@"; do [ "$p" = -o ] && o="$a"; p="$a"; done; printf '{}' >"$o"; printf 404
SHIM
chmod +x "$SH8/curl"; : >"$REC/tmpfiles"
printf '## rel-1 — y\nz\n' > CHANGELOG.md
REC="$REC" TMPDIR="$PT8" PATH="$SH8:$PATH" TOKEN=unrelated-caller-value M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null >/dev/null 2>&1
grep -q -- ' -K - ' "$REC/argv" && ok "curl reads its config from stdin (-K -)" || bad "curl does not read -K -: $(head -1 "$REC/argv")"
grep -q "Authorization: token $T" "$REC/stdin" && ok "the token reaches curl on stdin (control needle)" || bad "the token is not on curl's stdin (instrument blind)"
[ -s "$REC/tmpfiles" ] && ok "the TMPDIR census read files during the run (control needle)" || bad "the TMPDIR census is blind"
grep -q "$T" "$REC/tmpfiles" && bad "the token is in a file under TMPDIR while curl runs" || ok "no file under TMPDIR holds the token while curl runs"
grep -q '^PATH=' "$REC/env" && ok "the environment census of curl works (control needle)" || bad "the environment census is blind"
grep -q "$T" "$REC/env" && bad "the token is in curl's environment (a caller's exported TOKEN must not carry it)" || ok "the token is not in curl's environment, even with a caller TOKEN exported"
[ -s "$REC/mode" ] && ok "the run directory mode is read during the run (control needle)" || bad "the run directory mode census is blind"
grep -vqx 700 "$REC/mode" && bad "the run directory is mode 700 (V13): $(sort -u "$REC/mode" | tr '\n' ' ')" || ok "the run directory is mode 700 (V13)"
grep -q -- '--connect-timeout ' "$REC/argv" && grep -q -- ' -m 60 ' "$REC/argv" && ok "curl runs with a connect timeout and a total timeout (J5)" || bad "curl timeouts missing"
# 18 (J4) SIGKILL of the publisher while curl runs leaves no file that holds the token
SH9="$W/shim9"; mkdir -p "$SH9"; PT9="$W/ptmp9"; mkdir -p "$PT9"
cat > "$SH9/curl" <<'SHIM'
#!/usr/bin/env bash
cat >/dev/null; printf '%s' "$$" >"$PIDF"; : >"$READY"; exec sleep 20   # the recorded pid is the sleep itself
SHIM
chmod +x "$SH9/curl"; rm -f -- "$W/ready9" "$W/pid9"
( READY="$W/ready9" PIDF="$W/pid9" TMPDIR="$PT9" PATH="$SH9:$PATH" M3W_GITEA_TOKEN=$T exec bash "$S" --tag rel-1 --base-url "$URL" </dev/null ) >/dev/null 2>&1 &
kp=$!; i=0; while [ ! -e "$W/ready9" ] && [ $i -lt 200 ]; do sleep 0.1; i=$((i+1)); done
[ "$kp" -gt 1 ] && kill -s KILL "$kp"; wait "$kp" 2>/dev/null
cp9="$(cat "$W/pid9" 2>/dev/null)"; case "$cp9" in ''|*[!0-9]*) cp9=0 ;; esac
[ "$cp9" -gt 1 ] && kill "$cp9" 2>/dev/null   # the curl double this test started (its own recorded pid)
[ -n "$(find "$PT9" -mindepth 1 -maxdepth 1 -name 'rpg.*')" ] && ok "SIGKILL leaves the run directory behind (control needle)" || bad "SIGKILL: no run directory seen (census blind)"
grep -rq "$T" "$PT9" && bad "SIGKILL: a file under TMPDIR holds the token" || ok "SIGKILL: no file under TMPDIR holds the token"
# 19 (V12) the publisher's git runs with GIT_TRACE_REDACT=1 and GIT_TERMINAL_PROMPT=0 whatever the caller set, and
# with no GIT_TRACE* variable of the caller
SH10="$W/shim10"; mkdir -p "$SH10"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = rev-list ] && { echo "redact=$GIT_TRACE_REDACT prompt=$GIT_TERMINAL_PROMPT trace=${GIT_TRACE:-unset}" >>"$GSEEN"; env >>"$GENV"; break; }; done\nexec "%s" "$@"\n' "$REALGIT" >"$SH10/git"; chmod +x "$SH10/git"
GSEEN="$W/gseen"; : >"$GSEEN"; GENV="$W/genv"; : >"$GENV"
GSEEN="$GSEEN" GENV="$GENV" TOKEN=unrelated-caller-value GIT_TRACE_REDACT=0 GIT_TERMINAL_PROMPT=1 GIT_TRACE=1 PATH="$SH10:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" --dry-run </dev/null >/dev/null 2>&1
grep -q '^PATH=' "$GENV" && ok "the environment census of git works (control needle)" || bad "the git environment census is blind"
grep -q "$T" "$GENV" && bad "the token is in git's environment (a caller's exported TOKEN must not carry it)" || ok "the token is not in git's environment, even with a caller TOKEN exported"
grep -q '^redact=' "$GSEEN" && ok "the git environment census saw rev-list (control needle)" || bad "the git environment census is blind"
grep -qx 'redact=1 prompt=0 trace=unset' "$GSEEN" && ok "git runs with GIT_TRACE_REDACT=1, GIT_TERMINAL_PROMPT=0 and no GIT_TRACE" || bad "git environment: $(cat "$GSEEN")"
# 20 caller values that can hold a credential are not echoed
out=$(run --tag rel-1 '--https://u:ZZPARG@h/x'); rc=$?
[ $rc -eq 2 ] && ok "credential-shaped unknown argument: usage (rc 2)" || bad "unknown argument rc=$rc"
echo "$out" | grep -q ZZPARG && bad "the unknown argument is echoed" || ok "the unknown argument is not echoed"
out=$(run --tag rel-1 --frobnicate); echo "$out" | grep -q 'unknown argument: --frobnicate' && ok "an option-shaped unknown argument is named (control)" || bad "option-shaped argument not named: $out"
out=$(run --tag rel-1 --base-url "$URL" --notes-file '/nonexistent/https://u:ZZPNOTE@h'); rc=$?
[ $rc -eq 3 ] && echo "$out" | grep -q 'notes file is not readable' && ok "unreadable notes file refused (control, rc 3)" || bad "notes file rc=$rc $out"
echo "$out" | grep -q ZZPNOTE && bad "the notes path is echoed" || ok "the notes path is not echoed"
out=$(run --tag rel-1 --base-url 'https://u:ZZPURL@h'); rc=$?
[ $rc -eq 2 ] && ok "a base URL with userinfo is refused (rc 2)" || bad "userinfo base URL rc=$rc"
echo "$out" | grep -q ZZPURL && bad "the bad base URL is echoed" || ok "the bad base URL is not echoed"
# 21 (J5) a curl timeout is reported as the class "timeout"
SH11="$W/shim11"; mkdir -p "$SH11"; printf '#!/bin/sh\ncat >/dev/null; echo "curl: (28) Operation timed out https://u:ZZTO@h" >&2; exit 28\n' >"$SH11/curl"; chmod +x "$SH11/curl"
out=$(PATH="$SH11:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null 2>&1); rc=$?
[ $rc -eq 4 ] && echo "$out" | grep -q 'curl exit 28, reason class: timeout' && ok "curl timeout reported with the class timeout (rc 4)" || bad "curl timeout: rc=$rc $out"
echo "$out" | grep -q ZZTO && bad "curl timeout: message printed" || ok "curl timeout: message not printed"
# 22 a non-numeric HTTP status from curl's -w is refused, never printed
# (the double writes the response body file, so the run reaches the status check and not an earlier failure)
SH12="$W/shim12"; mkdir -p "$SH12"; cat > "$SH12/curl" <<'SHIM'
#!/usr/bin/env bash
cat >/dev/null; o=""; p=""; for a in "$@"; do [ "$p" = -o ] && o="$a"; p="$a"; done; printf '{}' >"$o"; printf 'ZZCODE'
SHIM
chmod +x "$SH12/curl"
out=$(PATH="$SH12:$PATH" M3W_GITEA_TOKEN=$T timeout 30 bash "$S" --tag rel-1 --base-url "$URL" </dev/null 2>&1); rc=$?
[ $rc -eq 4 ] && ok "a non-numeric HTTP status is a failure (rc 4)" || bad "non-numeric status rc=$rc $out"
echo "$out" | grep -q ZZCODE && bad "the non-numeric status is printed" || ok "the non-numeric status is not printed"
echo "RESULT pass=$pass fail=$fail"; [ $fail -eq 0 ]
