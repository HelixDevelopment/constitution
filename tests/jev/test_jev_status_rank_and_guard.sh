#!/usr/bin/env bash
# test_jev_status_rank_and_guard.sh — F22 + M4 (review 2026-12-03).
#   F22a jev_rank_of precedence: an explicit CMA_PROVIDERS_DIR cache WINS (alone) over the home default cache. Measured defect: the
#        live matrix banner said "jev-openrouter (rank 30)" — a rank from the home cache — while the matrix's own cache ranked
#        TypeSafe 5 > OpenRouter 8, and the oracle only checked that SOME rank was printed.
#   F22b the human "Credits:" line flags an overspent account (remaining <= 0) as EXHAUSTED; "remaining=-0.2" next to "openrouter=ok"
#        was accepted as a healthy line. `exhausted` in JSON agrees with `remaining <= 0` for every sampled (total, usage).
#   M4   fetch_openrouter never sends the key to an origin other than the pinned https://openrouter.ai: a JEV_OPENROUTER_BASE is
#        honoured ONLY under JEV_TEST=1 AND only for a loopback origin; the key travels on curl's stdin config, never in argv.
# GATE-LOGIC (§11.4.289(C)(2)): a python loopback server imitates /credits; a curl shim records the URL curl is given. NOTHING here
# proves the real OpenRouter endpoint works (test_jev_status_credits_live.sh does). Paired mutations re-run this suite against
# COPIES of the scripts; each mutant MUST fail it. Env: JEV_RANK_SCRIPTS (default <repo>/scripts/jev).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export FIXTURES="$HERE/fixtures"; REPO="$(cd "$HERE/../.." && pwd)"
SUT="${JEV_RANK_SCRIPTS:-$REPO/scripts/jev}"; CHILD="${JEV_RANK_MUTATION_CHILD:-}"; SELF="$HERE/$(basename "${BASH_SOURCE[0]}")"
source "$HERE/lib_assert.sh"
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit $?; }
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit $?; }
make_fixture_env rank
export JEV_TEST=1 JEV_HOSTED_PROBE=0 JEV_STATUS_NO_LOCAL=1
NOW=$JEV_NOW_EPOCH; ST="$SUT/jev-status.sh"; BN="$SUT/jev-banner.sh"
printf '{"generated_at":%s,"endpoints":[{"id":"jev-openrouter","source":"toolkit-cache","model":"m","reachable":true},{"id":"jev-typesafe","source":"toolkit-cache","model":"m","reachable":true},{"id":"jev-local","source":"local-llmctl","model":"m","reachable":true}]}\n' "$NOW" > "$JEV_EVIDENCE_DIR/jev-detection.json"
printf 'JEV_MODE=shadow\n' > "$JEV_CONFIG_DIR/env"

# ---------------- F22a rank precedence
HOMEC="$HOME/.local/share/claude-multi-account/providers/jev-endpoints.json"     # the HOME default cache: stale ranking (OpenRouter first)
printf '{"endpoints":[{"provider_id":"jev-local","priority":1},{"provider_id":"jev-openrouter","priority":30},{"provider_id":"jev-typesafe","priority":40}]}\n' > "$HOMEC"
OVR="$T/override"; mkdir -p "$OVR"                                                   # the explicit override: TypeSafe first, no jev-local
printf '{"endpoints":[{"provider_id":"jev-typesafe","priority":5},{"provider_id":"jev-openrouter","priority":8}]}\n' > "$OVR/jev-endpoints.json"
active() { bash "$ST" --json --no-validate 2>/dev/null | jq -r '"\(.active_endpoint.id) \(.active_endpoint.rank)"'; }
assert_eq "jev-typesafe 5" "$(CMA_PROVIDERS_DIR="$OVR" active)" "R1 an explicit CMA_PROVIDERS_DIR cache wins over the home default cache (TypeSafe rank 5, not OpenRouter 30)"
assert_eq "jev-typesafe 5" "$(CMA_PROVIDERS_DIR="$OVR" bash "$BN" 2>/dev/null | sed -n 1p | sed -E 's/^Jev decision layer: active endpoint ([^ ]+) \(rank ([0-9]+),.*/\1 \2/')" "R1 the banner's first line agrees with the override cache"
r="$(CMA_PROVIDERS_DIR="$OVR" bash "$ST" --json --no-validate 2>/dev/null | jq -r '.active_endpoint.why')"
case "$r" in *"rank 5"*) ok "R2 the override wins ALONE: jev-local (priority 1 in the HOME cache only) is not promoted (why: $r)" ;; *) fail "R2 override must win alone (got [$r])" ;; esac
assert_eq "jev-local 1" "$(env -u CMA_PROVIDERS_DIR HOME="$HOME" JEV_STATE_DIR="$JEV_STATE_DIR" JEV_CONFIG_DIR="$JEV_CONFIG_DIR" JEV_EVIDENCE_DIR="$JEV_EVIDENCE_DIR" JEV_TEST=1 JEV_STATUS_NO_LOCAL=1 JEV_NOW_EPOCH="$NOW" bash "$ST" --json --no-validate 2>/dev/null | jq -r '"\(.active_endpoint.id) \(.active_endpoint.rank)"')" "R3 with no override the home default cache is used (unchanged behaviour)"

# ---------------- F22b credits line + exhausted consistency (python loopback server imitating /credits; usage is read per request)
cat > "$T/srv.py" <<'PY'
import http.server, json, sys
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        t, u = open(sys.argv[2]).read().split()
        d = json.dumps({"data": {"total_credits": float(t), "total_usage": float(u)}}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(d)
s = http.server.HTTPServer(("127.0.0.1", 0), H); open(sys.argv[1], "w").write(str(s.server_port)); s.serve_forever()
PY
echo "20 5" > "$T/usage"; python3 "$T/srv.py" "$T/port" "$T/usage" & SRV=$!; jev_track_pid "$SRV"
for _ in $(seq 1 50); do [ -s "$T/port" ] && break; sleep 0.1; done
PORT="$(cat "$T/port" 2>/dev/null)"; [ -n "$PORT" ] || { fail "fixture server did not start"; finish; exit 1; }
SECRET="sk-or-v1-secretvalue$(date +%N)abcdef"; export OPENROUTER_API_KEY="$SECRET"; export JEV_OPENROUTER_BASE="http://127.0.0.1:$PORT/api/v1"
credits() { rm -f "$JEV_STATE_DIR/credits-cache.json"; echo "$1 $2" > "$T/usage"; bash "$ST" --json --no-validate --live-credits 2>/dev/null; }
for pair in "20 5 15 false" "20 20 0 true" "20 20.2 -0.2 true" "0 0 0 true"; do
  set -- $pair; credits "$1" "$2" > "$T/cj.json"
  assert_eq "$3 $4" "$(jq -r '"\(.credits.openrouter.remaining) \(.credits.openrouter.exhausted)"' "$T/cj.json")" "C1 total=$1 usage=$2 => remaining $3, exhausted $4 (exhausted <=> remaining <= 0)"
done
rm -f "$JEV_STATE_DIR/credits-cache.json"; echo "20 20.2" > "$T/usage"
bash "$ST" --live-credits --no-validate 2>/dev/null | grep '^Credits:' > "$T/line_neg" || true
case "$(cat "$T/line_neg")" in *"remaining=-0.2"*EXHAUSTED*) ok "C2 overspent account: the human Credits line says EXHAUSTED next to remaining=-0.2 ($(cut -c1-90 "$T/line_neg"))" ;; *) fail "C2 overspent account must be flagged EXHAUSTED (got [$(cat "$T/line_neg")])" ;; esac
rm -f "$JEV_STATE_DIR/credits-cache.json"; echo "20 5" > "$T/usage"
bash "$ST" --live-credits --no-validate 2>/dev/null | grep '^Credits:' > "$T/line_pos" || true
case "$(cat "$T/line_pos")" in *EXHAUSTED*) fail "C2 a healthy balance must NOT be flagged EXHAUSTED ($(cat "$T/line_pos"))" ;; *"remaining=15"*) ok "C2 healthy balance: remaining=15, no EXHAUSTED flag" ;; *) fail "C2 healthy line unexpected ($(cat "$T/line_pos"))" ;; esac

# ---------------- M4 key/base guard (curl shim records the URL and the stdin config separately; never prints the key)
mkdir -p "$T/shim"; REAL_CURL="$(command -v curl 2>/dev/null || true)"
cat > "$T/shim/curl" <<EOS
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$STUB_LOG/curl.argv"
cat > "$STUB_LOG/curl.stdin.\$\$"
printf '{}\n401'
EOS
chmod +x "$T/shim/curl"
curl_urls() { grep -oE 'https?://[^ ]+' "$STUB_LOG/curl.argv" 2>/dev/null | sort -u | tr '\n' ' '; }
run_fetch() { rm -f "$JEV_STATE_DIR/credits-cache.json" "$STUB_LOG/curl.argv" "$STUB_LOG"/curl.stdin.*; : > "$STUB_LOG/curl.argv"; PATH="$T/shim:$PATH" "$@" bash "$ST" --json --no-validate --live-credits >/dev/null 2>&1; }
run_fetch env JEV_TEST=1 JEV_OPENROUTER_BASE="http://127.0.0.1:$PORT/api/v1"
assert_eq "http://127.0.0.1:$PORT/api/v1/credits " "$(curl_urls)" "G3 control needle: under JEV_TEST=1 a loopback override IS used (the shim sees the URL)"
run_fetch env JEV_TEST=1 JEV_OPENROUTER_BASE="https://attacker.example/api/v1"
assert_eq "https://openrouter.ai/api/v1/credits " "$(curl_urls)" "G2 JEV_TEST=1 + a NON-loopback override: the key still goes only to the pinned origin"
run_fetch env JEV_TEST=1 JEV_OPENROUTER_BASE="http://127.0.0.1.attacker.example/api/v1"
assert_eq "https://openrouter.ai/api/v1/credits " "$(curl_urls)" "G2b a loopback-looking hostname prefix (127.0.0.1.attacker.example) is not loopback: pinned origin"
run_fetch env -u JEV_TEST JEV_OPENROUTER_BASE="http://127.0.0.1:$PORT/api/v1"
assert_eq "https://openrouter.ai/api/v1/credits " "$(curl_urls)" "G1 outside a test (JEV_TEST unset) an override is ignored even when loopback"
n_stdin="$(grep -lF -- "$SECRET" "$STUB_LOG"/curl.stdin.* 2>/dev/null | wc -l | tr -d ' ')"
assert_eq 1 "$n_stdin" "G4 the key reached curl on its stdin config (control: the shim sees it)"
if grep -qF -- "$SECRET" "$STUB_LOG/curl.argv"; then fail "G4 key value appeared in curl's argv"; else ok "G4 the key never appears in curl's argv"; fi
rm -f "$STUB_LOG/curl.argv"; : > "$STUB_LOG/curl.argv"; rm -f "$JEV_STATE_DIR/credits-cache.json"
( unset OPENROUTER_API_KEY; PATH="$T/shim:$PATH" JEV_API_KEYS_FILE=/nonexistent bash "$ST" --json --no-validate --live-credits >/dev/null 2>&1 )
assert_eq 0 "$(grep -c . "$STUB_LOG/curl.argv")" "G5 no key => curl is not invoked at all"

# ---------------- M paired mutations (top-level run only)
if [ -z "$CHILD" ]; then
  mkmut() { MUTDIR="$T/mut_$1"; mkdir -p "$MUTDIR"; cp "$REPO/scripts/jev/"*.sh "$MUTDIR/"; }
  edit() { # edit <file> <old> <new>  (the old text MUST exist: a no-op mutant proves nothing)
    python3 - "$MUTDIR/$1" "$2" "$3" <<'PY' || { fail "M: mutation target not found in $1 (no-op mutant)"; return 1; }
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if old not in s: sys.exit(1)
open(p, "w").write(s.replace(old, new, 1))
PY
  }
  runchild() { JEV_RANK_MUTATION_CHILD=1 JEV_RANK_SCRIPTS="$1" bash "$SELF" >"$T/child.out" 2>&1; }
  kill_check() { runchild "$MUTDIR"; local rcm=$?; assert_nonzero "$rcm" "M $1: mutant KILLED (child failing lines: $(grep -c '^FAIL' "$T/child.out"))"; }
  mkmut control; runchild "$MUTDIR"; assert_rc 0 "$?" "M control: the UNMUTATED copy passes this suite"
  mkmut rank-home-cache-first
  edit jev-status.sh 'if [ -n "${CMA_PROVIDERS_DIR:-}" ] && [ -f "$(jev_providers_dir)/jev-endpoints.json" ]; then' 'if false; then' && edit jev-status.sh 'caches=("$(jev_providers_dir)/jev-endpoints.json" "$(jev_default_cache_file)")' 'caches=("$(jev_default_cache_file)" "$(jev_providers_dir)/jev-endpoints.json")'; kill_check rank-home-cache-first
  mkmut rank-override-not-alone
  edit jev-status.sh 'caches=("$(jev_providers_dir)/jev-endpoints.json")   # explicit' 'caches=("$(jev_providers_dir)/jev-endpoints.json" "$(jev_default_cache_file)")   # explicit'; kill_check rank-override-not-alone
  mkmut guard-test-condition-removed
  edit jev-status.sh 'if [ "${JEV_TEST:-}" = "1" ]; then case "${JEV_OPENROUTER_BASE:-}" in' 'if true; then case "${JEV_OPENROUTER_BASE:-}" in'; kill_check guard-test-condition-removed
  mkmut guard-loopback-check-removed
  edit jev-status.sh 'http://127.0.0.1[:/]*|http://localhost[:/]*|http://\[::1\][:/]*) base=' '*) base='; kill_check guard-loopback-check-removed
  mkmut guard-prefix-match-loose
  edit jev-status.sh 'http://127.0.0.1[:/]*|' 'http://127.0.0.1*|'; kill_check guard-prefix-match-loose
  mkmut exhausted-flag-removed
  edit jev-status.sh '(if .credits.openrouter.exhausted == true then " EXHAUSTED" else "" end)' '""'; kill_check exhausted-flag-removed
fi
finish
