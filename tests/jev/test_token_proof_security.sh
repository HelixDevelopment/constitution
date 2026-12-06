#!/usr/bin/env bash
# test_token_proof_security.sh — SECURITY: no credential is printed, logged, stored, or sent to an unpinned host (§11.4.10).
#
# The harness reads a key by VARIABLE NAME and pipes it to curl on stdin. This suite proves that property from the
# outside, and proves the two refusals that make it hold:
#   1. the key VALUE appears in no artifact, no stdout and no stderr of a real (stubbed) run;
#   2. no credential-shaped material reaches the evidence dir (independent shape check, §11.4.10);
#   3. a plain-http loopback target is REFUSED unless the documented test seam is on — proven by the stub's own request
#      counter staying at zero;
#   4. an unpinned non-loopback https host is refused the same way (no bytes leave the process);
#   5. the harness's own leak guard refuses to call a run clean when an artifact holds key material (exit 3);
#   6. the keys file itself is never copied into the evidence dir.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"

# Scratch root. $TMPDIR may be a VOLATILE agent scratch directory (this environment sets it to ~/.cache/claude-tmp),
# where a sibling sweep can delete our fixture directory mid-run — measured 2026-12-04: one chaos run lost its mktemp
# dir between two cases and reported a false failure with "No such file or directory". A stable temp root is part of
# the fixture, not an accident of the environment.
TMPDIR="${TP_TMPDIR:-/tmp}"; export TMPDIR
# shellcheck source=lib_assert.sh
. "$HERE/lib_assert.sh"
TP_TMP="$(mktemp -d)"
# shellcheck source=lib_token_proof.sh
. "$HERE/lib_token_proof.sh"
SCRIPT="${TP_SCRIPT_UNDER_TEST:-$REPO/scripts/jev/jev-token-proof.sh}"
GATE_LIB="$REPO/scripts/jev/lib_decide.sh"
[ -f "$SCRIPT" ] || { echo "missing harness: $SCRIPT" >&2; exit 1; }
cleanup() { tp_stop; rm -rf "${TP_TMP:?must be non-empty}"; }
trap cleanup EXIT
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit 0; }
command -v jq      >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit 0; }
command -v curl    >/dev/null 2>&1 || { assert_skip "curl absent"; finish; exit 0; }

# ---------------------------------------------------------------- 1. a real (stubbed) run leaks nothing
tp_start_stub after-cheap || { echo "stub did not start" >&2; exit 1; }
P="$TP_PORT"
tp_fixture_env "$P"
OUT="$TP_TMP/run"
bash "$SCRIPT" --out "$OUT" --budget-calls 60 > "$TP_TMP/stdout.txt" 2> "$TP_TMP/stderr.txt"
assert_rc 0 "$?" "the stubbed run completes (so the leak check has something to inspect)"
leaks=0
for f in "$OUT"/*.jsonl "$OUT"/*.config "$OUT"/summary.json "$TP_TMP/stdout.txt" "$TP_TMP/stderr.txt"; do
  [ -f "$f" ] || continue
  grep -qF -- "$TP_FAKE_JEV" "$f"  && { leaks=$((leaks+1)); echo "     leak: JEV key value in $f"; }
  grep -qF -- "$TP_FAKE_CHAT" "$f" && { leaks=$((leaks+1)); echo "     leak: CHAT key value in $f"; }
done
assert_eq "0" "$leaks" "no key VALUE appears in any artifact, on stdout, or on stderr"

# ---------------------------------------------------------------- 2. no credential-shaped material either
shapes=0
# shellcheck source=/dev/null
. "$GATE_LIB"
for f in "$OUT"/*.jsonl "$OUT"/summary.json; do
  [ -f "$f" ] || continue
  jev_file_has_key_material "$f" && { shapes=$((shapes+1)); echo "     credential-shaped material in $f"; }
done
assert_eq "0" "$shapes" "the evidence dir holds no credential-shaped material (independent §11.4.10 shape check)"
assert_eq "1" "$(jq -r 'if ((.arms.before.key_var // "") | length) > 0 then 1 else 0 end' "$OUT/summary.json")" \
  "the evidence names the key VARIABLE (not its value) so the run is reproducible"

# ---------------------------------------------------------------- 3. a plain-http target is refused without the seam
tp_start_stub ok || { echo "second stub did not start" >&2; exit 1; }
P2="$TP_PORT"
tp_fixture_env "$P2"
unset JEV_PROOF_ALLOW_INSECURE_LOOPBACK                     # the seam is OFF: the production rule applies
OUT2="$TP_TMP/noseam"
bash "$SCRIPT" --out "$OUT2" --max-items 1 --budget-calls 8 > "$TP_TMP/noseam.txt" 2>&1
assert_nonzero "$?" "without the loopback seam the plain-http target is refused (rc != 0)"
assert_eq "UNMEASURED" "$(jq -r '.verdict' "$OUT2/summary.json" 2>/dev/null)" "the refusal is UNMEASURED, not a silent pass"
cnt="$(tp_stub_count "$P2")"
assert_eq "0" "$(jq -r '.chat // 0' <<< "$cnt")" "no chat request reached the plain-http host (the key was never sent)"
assert_eq "0" "$(jq -r '.systemone // 0' <<< "$cnt")" "no decision request reached the plain-http host"

# ---------------------------------------------------------------- 4. an unpinned non-loopback host is refused
export JEV_PROOF_CHAT_CHAIN="FIXTURE_CHAT_KEY|https://unpinned.invalid/chat|chat-stub"
export JEV_DETECTION_FILE="$TP_TMP/none.json"                # no detection record: the builtin pin is used
jq -n '{endpoints:[]}' > "$TP_TMP/none.json"
OUT3="$TP_TMP/unpinned"
bash "$SCRIPT" --out "$OUT3" --max-items 1 --budget-calls 8 --timeout 1 > "$TP_TMP/unpinned.txt" 2>&1
assert_nonzero "$?" "an unpinned host with no resolvable arm is refused (never a silent skip to a fake number)"
assert_eq "UNMEASURED" "$(jq -r '.verdict' "$OUT3/summary.json" 2>/dev/null)" "the unpinned case is UNMEASURED"

# ---------------------------------------------------------------- 5. the harness refuses a dirty evidence dir
DIRTY="$TP_TMP/dirty"; mkdir -p "$DIRTY"
jq -cn --arg k "$TP_FAKE_JEV" '{item_id:"x",arm:"before",class:"gate",answer:"deny",expect:"deny",
  model:"m",endpoint:"e",http_status:200,api_key:$k,
  usage:{input_tokens:10,output_tokens:1,total_tokens:11}}' > "$DIRTY/before.jsonl"
jq -cn '{item_id:"x",arm:"after",class:"gate",answer:"deny",expect:"deny",
  model:"m",endpoint:"e",http_status:200,usage:{input_tokens:5,output_tokens:1,total_tokens:6}}' > "$DIRTY/after.jsonl"
bash "$SCRIPT" --recompute "$DIRTY" > "$TP_TMP/dirty.txt" 2>&1
assert_rc 3 "$?" "an artifact holding credential-shaped material makes the harness REFUSE to call the run clean (rc 3)"
assert_contains "$TP_TMP/dirty.txt" "credential-shaped material" "the refusal names the reason"

# ---------------------------------------------------------------- 6. the keys file is never copied
assert_eq "0" "$(find "$TP_TMP" -name "api_keys.sh" -not -path "$TP_TMP/api_keys.sh" 2>/dev/null | wc -l | tr -d ' ')" \
  "the keys file was never copied elsewhere under the run tree"

finish
