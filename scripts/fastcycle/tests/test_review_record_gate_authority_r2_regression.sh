#!/bin/bash
# test_review_record_gate_authority_r2_regression.sh
#
# T048 restart, independent review ROUND 2, area V3
# (docs/qa/t048_restart_round2_20261008/V3_review_record_gate_authority.md):
# regression suite for the defect CLASS "the gate lets a producer obtain
# COVERED for its own work at ordinary seams" in review/review_record.py.
#
# Class members enumerated (constitution 11.4.276(C)), each with a case below:
#   P1  replay of a genuine reviewer GO onto a different batch/change set
#       (reviewer evidence not bound to what it covers)            -> F1, m1
#   P1x the binding fields themselves: batch_id, change_ids, round (mandatory,
#       integer, non-bool), review_base/review_head (commit-shaped, equal to
#       the record's copies and to the batch's own declaration)     -> F1, N8
#   P2  an invented / unfinished dispatch authenticating through the ledger:
#       only dispatched->complete rows authenticate; crashed/failed/
#       in-flight-latest never do; exactly one 11.4.182 label per row, and
#       every row of the dispatch names the same designated model/effort -> m4
#   P3  a reviewer NO-GO bypassed by another batch listing the same change:
#       coverage is a function of EVERY batch that lists the change   -> F2
#   T   the independence tier: neither the PRODUCER uid nor the uid running
#       gate may own/write/replace the evidence (revised V3 round 3, R3-F1:
#       the round-2 version trusted the declared producer uid alone, so a
#       single-uid producer passing a foreign uid got capability) -> F3, N1, N2
#   S   remaining single-condition guards without an isolating case:
#       precheck batch binding (N4), gate-side producer==reviewer (N11),
#       record-vs-evidence consistency for layers/model/effort (m3: N6, N12).
#
# Every case drives the REAL `review_record.py record` / `gate` CLI. The tier
# cases call the real module's own tier function (round 4: _path_tier) in-process on REAL
# files with real modes and real owners -- no os.geteuid substitution, no
# re-implemented logic (constitution 11.4.276(D)). The forged-record cases
# edit the real artifacts `record` wrote (re-hashing them exactly as an
# attacker would) and then run the real gate.
#
# Usage : bash test_review_record_gate_authority_r2_regression.sh
# Exit  : 0 all checks pass; 1 any check failed; 2 scratch dir unusable.
#         77 every check that ran passed, but >= 1 proof leg was SKIPPED (named on
#            its SKIP: line): SKIP, never PASS (CON-033 round 3, review R2-F3).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
FC=$(cd "$HERE/.." && pwd)
# shellcheck disable=SC2034 # RR_TOOL is consumed by the sourced lib/review_record_genuine.sh
RR_TOOL="$FC/review/review_record.py"
# shellcheck source=lib/review_record_genuine.sh
# shellcheck disable=SC1091 # sourced helper is linted on its own; the precheck pack runs shellcheck without -x
. "$HERE/lib/review_record_genuine.sh"

FAIL=0; PASS=0
ok()  { PASS=$((PASS+1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $1"; }
# Skipped proof legs (CON-033 round 3, review R2-F3; constitution 11.4.3,
# 11.4.289(E)): a leg that cannot run on this host is counted, named on a
# "SKIP: <leg> -- <why>" line, and makes the suite exit 77 (SKIP), never 0:
# a suite whose proof legs did not run is not a PASS.
SKIPPED=0; SKIPPED_LEGS=""
skip() { # skip "LEG [LEG...]" WHY
  local leg
  for leg in $1; do SKIPPED=$((SKIPPED+1)); SKIPPED_LEGS="$SKIPPED_LEGS $leg"; echo "SKIP: $leg -- $2"; done
}

S=$(mktemp -d) || { echo "cannot create temp dir" >&2; exit 2; }
trap 'chmod -R u+w "$S" 2>/dev/null; rm -rf "${S:?must be non-empty}"' EXIT INT TERM
RR_WORK="$S/work"; mkdir -p "$RR_WORK"
NONE='[]'
SD='[{"id":"F1","severity":"BLOCKING","finding_layer":"source-defect"}]'

fresh_case() {
  CASE="$S/$1"; mkdir -p "$CASE/records"
  RR_LEDGER="$CASE/ledger.jsonl"; : > "$RR_LEDGER"
  REC="$CASE/records"
}
gate() { # gate CHANGE [extra args] -> sets G_RC, G_OUT
  G_OUT=$(python3 "$RR_TOOL" gate --change "$1" --records "$REC" --dispatch-ledger "$RR_LEDGER" "${@:2}" 2>&1)
  G_RC=$?
}
covered()   { [ "$G_RC" -eq 0 ] && printf '%s\n' "$G_OUT" | grep -q "^COVERED $1 "; }
uncovered() { [ "$G_RC" -eq 1 ] && printf '%s\n' "$G_OUT" | grep -q "^UNCOVERED $1"; }
has()       { printf '%s\n' "$G_OUT" | grep -q -- "$1"; }
# V3 round 3 (record as pointer): a record whose copies disagree with the
# reviewer's archived evidence is INADMISSIBLE -- the whole run exits 4 naming
# it (never a quiet UNCOVERED that a later selection change could flip).
inadmissible() { [ "$G_RC" -eq 4 ] && has "inadmissible record" && has "$1"; }

# rehash REC_JSON PY_STMT: edit a record the way an attacker would (apply the
# statement to dict `d`, then recompute body_hash so the integrity check
# passes) -- the gate must still refuse from the reviewer's evidence.
rehash() {
  python3 - "$1" "$2" <<'PY'
import hashlib, json, sys
p, stmt = sys.argv[1], sys.argv[2]
d = json.load(open(p))
exec(stmt)
body = {k: v for k, v in d.items() if k not in ("run_meta", "body_hash")}
d["body_hash"] = hashlib.sha256(json.dumps(body, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()
json.dump(d, open(p, "w"))
PY
}
# reforge REC_JSON PY_STMT: rewrite the ARCHIVED reviewer evidence (apply the
# statement to dict `v`), re-archive it content-addressed, and re-point +
# re-hash the record -- a complete single-uid forgery of the evidence chain.
reforge() {
  python3 - "$1" "$2" <<'PY'
import hashlib, json, os, sys
p, stmt = sys.argv[1], sys.argv[2]
d = json.load(open(p)); base = os.path.dirname(p)
old = os.path.join(base, d["verdict_evidence"])
v = json.load(open(old))
exec(stmt)
os.remove(old)  # a real forger leaves no orphaned original behind
raw = json.dumps(v).encode()
sha = hashlib.sha256(raw).hexdigest()
open(os.path.join(base, sha + ".verdict-evidence"), "wb").write(raw)
d["verdict_evidence"] = sha + ".verdict-evidence"; d["verdict_evidence_sha256"] = sha
body = {k: x for k, x in d.items() if k not in ("run_meta", "body_hash")}
d["body_hash"] = hashlib.sha256(json.dumps(body, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()
json.dump(d, open(p, "w"))
PY
}

echo "== V3 round-2 regression: no producer self-coverage at ordinary seams =="

# --- control: a genuine bound reviewer GO is COVERED -------------------------
fresh_case ctl
rr_genuine "$REC/r1.json" B2 c2 1 GO "$NONE" D-CTL
gate c2
if [ "$RR_RC" -eq 0 ] && covered c2; then ok "CTL: genuine, bound reviewer GO for (B2,[c2]) is COVERED"
else bad "CTL: rc_record=$RR_RC err=$(cat "$RR_WORK/r1/record.err") rc=$G_RC out=$G_OUT"; fi
CTL_VERDICT="$RR_WORK/r1/verdict.json"

# --- P1: replay B2's genuine verdict onto the producer's own batch -----------
fresh_case p1
RR_SKIP_LEDGER=1 RR_VERDICT_FROM="$CTL_VERDICT" rr_genuine "$REC/rx.json" BX cX 1 GO "$NONE" D-CTL
cp "$S/ctl/ledger.jsonl" "$RR_LEDGER"
if [ "$RR_RC" -eq 1 ] && [ ! -f "$REC/rx.json" ] && grep -q "bound to" "$RR_WORK/rx/record.err"; then
  ok "P1: record refuses (rc 1, nothing written) to attach a verdict bound to (B2,[c2]) to batch BX/[cX]"
else bad "P1: rc=$RR_RC exists=$([ -f "$REC/rx.json" ] && echo y || echo n) err=$(cat "$RR_WORK/rx/record.err")"; fi
gate cX
if uncovered cX; then ok "P1b: gate cX after the replay attempt is UNCOVERED"
else bad "P1b: rc=$G_RC out=$G_OUT"; fi

# P1c: bypass `record` -- hand-edit a genuine record to claim BX/[cX] and re-hash it.
fresh_case p1c
rr_genuine "$REC/r1.json" B2 c2 1 GO "$NONE" D-P1C
rehash "$REC/r1.json" 'd["batch_id"]="BX"; d["change_ids"]=["cX"]; d["review_id"]="REV-BX-1"'
gate cX
if inadmissible "binding"; then ok "P1c: a re-hashed record re-pointed at BX/[cX] is inadmissible from the reviewer's own binding (exit 4)"
else bad "P1c: rc=$G_RC out=$G_OUT"; fi
# P1d: widen the change set instead (B2 kept, cX added).
fresh_case p1d
rr_genuine "$REC/r1.json" B2 c2 1 GO "$NONE" D-P1D
rehash "$REC/r1.json" 'd["change_ids"]=["c2","cX"]'
gate cX
if inadmissible "binding"; then ok "P1d: adding cX to a genuine record's change_ids is inadmissible (bound set is {c2})"
else bad "P1d: rc=$G_RC out=$G_OUT"; fi

# P1h: re-point ONLY the batch id (change set kept) -- the binding, not just
# the precheck, must refuse it (reason names the binding).
fresh_case p1h
rr_genuine "$REC/r1.json" B2 c2 1 GO "$NONE" D-P1H
rehash "$REC/r1.json" 'd["batch_id"]="BX"; d["review_id"]="REV-BX-1"'
gate c2
if inadmissible "binding"; then ok "P1h: a record re-pointed at another batch id (same changes) is inadmissible from the reviewer's binding"
else bad "P1h: rc=$G_RC out=$G_OUT"; fi

# P1i: replay onto a batch with the SAME change set but another batch id.
fresh_case p1i
RR_SKIP_LEDGER=1 RR_VERDICT_FROM="$CTL_VERDICT" rr_genuine "$REC/r1.json" B-OTHER c2 1 GO "$NONE" D-CTL
if [ "$RR_RC" -eq 1 ] && [ ! -f "$REC/r1.json" ] && grep -q "bound to" "$RR_WORK/r1/record.err"; then
  ok "P1i: record refuses a (B2,[c2]) verdict attached to batch B-OTHER with the same change set"
else bad "P1i: rc=$RR_RC err=$(cat "$RR_WORK/r1/record.err")"; fi

# P1e: a reviewer-identified verdict with no binding at all is refused at record time.
fresh_case p1e
RR_NO_BINDING=1 rr_genuine "$REC/r1.json" B-P1E c-p1e 1 GO "$NONE" D-P1E
if [ "$RR_RC" -eq 2 ] && [ ! -f "$REC/r1.json" ] && grep -q "binding" "$RR_WORK/r1/record.err"; then
  ok "P1e: record refuses (rc 2) a reviewer verdict carrying no review binding"
else bad "P1e: rc=$RR_RC err=$(cat "$RR_WORK/r1/record.err")"; fi

# P1f: change-set mismatch at record time (batch {a,b}, verdict bound to {a}).
fresh_case p1f
RR_CHANGES='["c-a","c-b"]' RR_V_CHANGES='["c-a"]' rr_genuine "$REC/r1.json" B-P1F c-a 1 GO "$NONE" D-P1F
if [ "$RR_RC" -eq 1 ] && [ ! -f "$REC/r1.json" ]; then ok "P1f: record refuses a batch whose change set differs from the reviewed set"
else bad "P1f: rc=$RR_RC err=$(cat "$RR_WORK/r1/record.err")"; fi
RR_CHANGES='["c-a","c-b"]' rr_genuine "$REC/r2.json" B-P1F2 c-a 1 GO "$NONE" D-P1F2
gate c-b
if [ "$RR_RC" -eq 0 ] && covered c-b; then ok "P1f (negative control): a two-change batch reviewed as exactly that set is COVERED for c-b"
else bad "P1f-n: rc_record=$RR_RC rc=$G_RC out=$G_OUT"; fi

# P1g: commit binding -- batch declares review_head X, verdict reviewed Y.
fresh_case p1g
RR_BATCH_HEAD=3333333333333333333333333333333333333333 rr_genuine "$REC/r1.json" B-P1G c-p1g 1 GO "$NONE" D-P1G
if [ "$RR_RC" -eq 1 ] && [ ! -f "$REC/r1.json" ] && grep -q "review_head" "$RR_WORK/r1/record.err"; then
  ok "P1g: record refuses a verdict whose review_head differs from the batch's declared head"
else bad "P1g: rc=$RR_RC err=$(cat "$RR_WORK/r1/record.err")"; fi
RR_V_HEAD=not-a-commit rr_genuine "$REC/r2.json" B-P1G2 c-p1g2 1 GO "$NONE" D-P1G2
if [ "$RR_RC" -eq 2 ]; then ok "P1g2: a non-commit-shaped review_head is a usage error (2)"
else bad "P1g2: rc=$RR_RC"; fi
# record copies diverging from the (re-forged) evidence head
fresh_case p1g3
rr_genuine "$REC/r1.json" B-P1G3 c-p1g3 1 GO "$NONE" D-P1G3
reforge "$REC/r1.json" 'v["review_head"]="4444444444444444444444444444444444444444"'
gate c-p1g3
if inadmissible "binding"; then ok "P1g3: evidence head differing from the record's review_head is inadmissible"
else bad "P1g3: rc=$G_RC out=$G_OUT"; fi

fresh_case p1g4
rr_genuine "$REC/r1.json" B-P1G4 c-p1g4 1 GO "$NONE" D-P1G4
reforge "$REC/r1.json" 'v["review_base"]="5555555555555555555555555555555555555555"'
gate c-p1g4
if inadmissible "binding"; then ok "P1g4: evidence base differing from the record's review_base is inadmissible"
else bad "P1g4: rc=$G_RC out=$G_OUT"; fi

# --- round mandatory (m1) and integer-only at gate time (N8) -----------------
fresh_case rnd
RR_V_NO_ROUND=1 rr_genuine "$REC/r1.json" B-RND c-rnd 1 GO "$NONE" D-RND
if [ "$RR_RC" -eq 2 ] && [ ! -f "$REC/r1.json" ] && grep -q "round" "$RR_WORK/r1/record.err"; then
  ok "m1: record refuses (rc 2) a verdict file with no 'round'"
else bad "m1: rc=$RR_RC err=$(cat "$RR_WORK/r1/record.err")"; fi
fresh_case rnd2
rr_genuine "$REC/r1.json" B-RND2 c-rnd2 1 GO "$NONE" D-RND2
reforge "$REC/r1.json" 'del v["round"]'
gate c-rnd2
if inadmissible "round"; then ok "m1b: archived evidence with no 'round' is inadmissible at gate time"
else bad "m1b: rc=$G_RC out=$G_OUT"; fi
fresh_case rnd3
rr_genuine "$REC/r1.json" B-RND3 c-rnd3 1 GO "$NONE" D-RND3
reforge "$REC/r1.json" 'v["round"]=True'
gate c-rnd3
if inadmissible "round must be an integer"; then ok "N8: archived evidence with round=true (bool) is inadmissible at gate time"
else bad "N8: rc=$G_RC out=$G_OUT"; fi

# --- P3: a NO-GO in one batch is not overridden by another batch (F2) -------
fresh_case p3
rr_genuine "$REC/b1r1.json" B1 cY 1 GO "$NONE" D-P3A
rr_genuine "$REC/b1r2.json" B1 cY 2 NO-GO "$SD" D-P3B
gate cY; RC_A=$G_RC
rr_genuine "$REC/b9r1.json" B9 cY 1 GO "$NONE" D-P3C
gate cY
if [ "$RC_A" -eq 1 ] && uncovered cY && has "B1"; then ok "P3: B1's latest NO-GO on cY still blocks after a genuine GO in another batch B9 (named in the reason)"
else bad "P3: rcA=$RC_A rc=$G_RC out=$G_OUT"; fi
fresh_case p3n
rr_genuine "$REC/b1r1.json" B1 cY 1 NO-GO "$SD" D-P3NA
rr_genuine "$REC/b1r2.json" B1 cY 2 GO "$NONE" D-P3NB
rr_genuine "$REC/b9r1.json" B9 cY 1 GO "$NONE" D-P3NC
gate cY
if covered cY; then ok "P3n (negative control): every batch listing cY has a qualifying latest GO -> COVERED"
else bad "P3n: rc=$G_RC out=$G_OUT"; fi
# a change dropped from batch A after an unresolved NO-GO keeps blocking ...
fresh_case p3d
rr_genuine "$REC/a1.json" BA cZ 1 NO-GO "$SD" D-P3DA
rr_genuine "$REC/a2.json" BA cW 2 GO "$NONE" D-P3DB
rr_genuine "$REC/b1.json" BB cZ 1 GO "$NONE" D-P3DC
gate cZ
if uncovered cZ && has "BA" && has "later round dropped it"; then ok "P3d: cZ dropped from batch BA after BA's NO-GO on it is still blocked by BA"
else bad "P3d: rc=$G_RC out=$G_OUT"; fi
# ... but a change dropped after a GO on it does not (11.4.201(1) false-refusal guard).
fresh_case p3e
rr_genuine "$REC/a1.json" BA cZ 1 GO "$NONE" D-P3EA
rr_genuine "$REC/a2.json" BA cW 2 GO "$NONE" D-P3EB
rr_genuine "$REC/b1.json" BB cZ 1 GO "$NONE" D-P3EC
gate cZ
if covered cZ; then ok "P3e (negative control): cZ dropped from BA after a qualifying GO on it does not block BB's coverage"
else bad "P3e: rc=$G_RC out=$G_OUT"; fi

# ... and a change whose only batch dropped it after a GO is not covered.
fresh_case p3f
rr_genuine "$REC/a1.json" BA cZ 1 GO "$NONE" D-P3FA
rr_genuine "$REC/a2.json" BA cW 2 GO "$NONE" D-P3FB
gate cZ
if uncovered cZ && has "dropped"; then ok "P3f: a change dropped from its only batch's latest round is UNCOVERED (the latest round no longer covers it)"
else bad "P3f: rc=$G_RC out=$G_OUT"; fi
# a backfilled historical NO-GO on the change blocks a live GO elsewhere.
fresh_case p3g
echo "# genuine historical notes" > "$REC/notes.md"
printf '%s\n' '{"review_id":"R-BFQ","batch_id":"B-HIST","round":1,"verdict":"NO-GO","source_evidence":"notes.md","model_tier":"opus","effort":"xhigh","change_ids":["cQ"],"findings":[{"id":"H1","severity":"BLOCKING"}]}' > "$CASE/bf.json"
python3 "$RR_TOOL" backfill --input "$CASE/bf.json" --out "$REC/bf.json" >/dev/null 2>&1
rr_genuine "$REC/live.json" B-LIVE cQ 1 GO "$NONE" D-P3G
gate cQ
if uncovered cQ && has "B-HIST"; then ok "P3g: a backfilled historical NO-GO on cQ blocks a live GO in another batch"
else bad "P3g: rc=$G_RC out=$G_OUT"; fi

# a backfilled historical zero-finding GO is neutral: it neither covers nor
# blocks a live GO elsewhere (11.4.201(1) false-refusal guard).
fresh_case p3h
echo "# genuine historical notes" > "$REC/notes.md"
printf '%s\n' '{"review_id":"R-BFH","batch_id":"B-HIST","round":1,"verdict":"GO","source_evidence":"notes.md","model_tier":"opus","effort":"xhigh","change_ids":["cH"],"findings":[]}' > "$CASE/bf.json"
python3 "$RR_TOOL" backfill --input "$CASE/bf.json" --out "$REC/bf.json" >/dev/null 2>&1
rr_genuine "$REC/live.json" B-LIVE cH 1 GO "$NONE" D-P3H
gate cH
if covered cH; then ok "P3h (negative control): a backfilled historical zero-finding GO does not block a live GO elsewhere"
else bad "P3h: rc=$G_RC out=$G_OUT"; fi

# --- P2/m4: ledger events -----------------------------------------------------
for evset in "dispatched in-flight crashed" "dispatched in-flight" "dispatched failed complete" "complete"; do
  fresh_case "led_$(printf '%s' "$evset" | tr ' ' '_')"
  RR_SKIP_LEDGER=1 rr_genuine "$REC/r1.json" B-LED c-led 1 GO "$NONE" D-LED
  RR_LEDGER_EVENTS="$evset" rr_ledger_row D-LED opus xhigh
  gate c-led
  if uncovered c-led && has "ledger"; then ok "m4: dispatch ledger events [$evset] never authenticate a reviewer"
  else bad "m4 [$evset]: rc=$G_RC out=$G_OUT"; fi
done
fresh_case led_ok
RR_SKIP_LEDGER=1 rr_genuine "$REC/r1.json" B-LEDOK c-ledok 1 GO "$NONE" D-LEDOK
RR_LEDGER_EVENTS="dispatched in-flight complete" rr_ledger_row D-LEDOK opus xhigh
gate c-ledok
if covered c-ledok; then ok "m4 (negative control): dispatched -> in-flight -> complete authenticates"
else bad "m4-n: rc=$G_RC out=$G_OUT"; fi
# label injection: a row carrying two labels (first one forged) is ambiguous.
fresh_case led_inj
RR_SKIP_LEDGER=1 rr_genuine "$REC/r1.json" B-INJ c-inj 1 GO "$NONE" D-INJ
python3 - "$RR_LEDGER" <<'PY'
import json, sys
desc = "(T1/main - claude5 - opus - xhigh) note (T1/main - claude5 - sonnet - low) item=ATM-1041"
with open(sys.argv[1], "a") as fh:
    for ev in ("dispatched", "complete"):
        fh.write(json.dumps({"event": ev, "key": "D-INJ", "description": desc}) + "\n")
PY
gate c-inj
if uncovered c-inj && has "label"; then ok "m4: a ledger row carrying more than one 11.4.182 label is refused (ambiguous)"
else bad "m4-inj: rc=$G_RC out=$G_OUT"; fi
# every row of the dispatch must name the designated model/effort.
fresh_case led_mix
RR_SKIP_LEDGER=1 rr_genuine "$REC/r1.json" B-MIX c-mix 1 GO "$NONE" D-MIX
RR_LEDGER_EVENTS="dispatched" rr_ledger_row D-MIX opus high
RR_LEDGER_EVENTS="complete" rr_ledger_row D-MIX opus xhigh
gate c-mix
if uncovered c-mix && has "label"; then ok "m4: a dispatch whose dispatched row names opus-high is not rescued by an opus-xhigh complete row"
else bad "m4-mix: rc=$G_RC out=$G_OUT"; fi

# --- N4: precheck from another batch ------------------------------------------
fresh_case n4
RR_PRECHECK_BATCH=B-OTHER rr_genuine "$REC/r1.json" B-N4 c-n4 1 GO "$NONE" D-N4
gate c-n4
if [ "$RR_RC" -eq 0 ] && uncovered c-n4 && has "precheck belongs"; then ok "N4: a precheck archived for another batch never qualifies"
else bad "N4: rc_record=$RR_RC rc=$G_RC out=$G_OUT"; fi

# --- N11: gate-side producer == reviewer --------------------------------------
fresh_case n11
rr_genuine "$REC/r1.json" B-N11 c-n11 1 GO "$NONE" D-N11
rehash "$REC/r1.json" 'd["producer_id"]="D-N11"'
gate c-n11
if uncovered c-n11 && has "self-certification"; then ok "N11: a record whose producer identity equals the reviewer dispatch is refused by gate"
else bad "N11: rc=$G_RC out=$G_OUT"; fi

# --- m3: record copies must equal the reviewer evidence (N6, N12) ------------
fresh_case n6
rr_genuine "$REC/r1.json" B-N6 c-n6 1 GO "$NONE" D-N6
rehash "$REC/r1.json" 'd["findings"]=[{"id":"FX","severity":"NIT","class":"judgment","finding_layer":"process-doc"}]'
gate c-n6
if inadmissible "disagree"; then ok "N6: a record whose findings/layers differ from the reviewer evidence is inadmissible"
else bad "N6: rc=$G_RC out=$G_OUT"; fi
fresh_case n12
rr_genuine "$REC/r1.json" B-N12 c-n12 1 GO "$NONE" D-N12
rehash "$REC/r1.json" 'd["effort"]="?"; d["effort_capability_gap"]=True'
gate c-n12
if inadmissible "disagree"; then ok "N12: a record whose effort differs from the reviewer evidence is inadmissible"
else bad "N12: rc=$G_RC out=$G_OUT"; fi

# --- T: independence tier (F3, N1, N2; revised V3 round 3, R3-F1) ----------
# The tier needs THREE principals: neither the declared producer NOR the uid
# running gate may own/write/replace the evidence. These in-process cases pass
# an explicit runner uid (daemon) so the producer-side guards are isolated on
# real files with real owners (this uid, $ME, is the THIRD principal here).
if [ "$(id -u)" -eq 0 ]; then
  skip r2-tier-cases "running as root (os modes cannot bound root)"
elif ! NOBODY=$(python3 -c 'import pwd; print(pwd.getpwnam("nobody").pw_uid)' 2>/dev/null) \
     || ! DAEMON=$(python3 -c 'import pwd; print(pwd.getpwnam("daemon").pw_uid)' 2>/dev/null); then
  skip r2-tier-cases "no 'nobody'/'daemon' account on this host (need two non-runner uids)"
else
  ME=$(id -u)
  T="$S/tier"; mkdir -p "$T/ro" "$T/open"; chmod 755 "$S" "$T" "$T/ro"
  # The capability tier needs an owner-only ancestor chain above the scratch dir (a group/other-writable ancestor makes
  # the tier honestly "instance"). Checked independently of the tool under test, like the store-tier suite's CHAIN_OK:
  # on such a host the tier legs T and T-ACL are an honest SKIP (topology_unsupported), not a FAIL.
  CHAIN_OK=$(python3 - "$S" <<'PY2'
import os, stat, sys
me = os.geteuid(); p = os.path.realpath(sys.argv[1]); ok = 1
while True:
    st = os.stat(p)
    if st.st_uid not in (me, 0) or (st.st_mode & (stat.S_IWGRP | stat.S_IWOTH) and not st.st_mode & stat.S_ISVTX):
        ok = 0
    if p == "/": break
    p = os.path.dirname(p)
print(ok)
PY2
)
  echo x > "$T/ro/f"; chmod 644 "$T/ro/f"
  echo x > "$T/ro/w"; chmod 666 "$T/ro/w"
  echo x > "$T/open/f"; chmod 644 "$T/open/f"; chmod 777 "$T/open"
  TIER=$(python3 - "$RR_TOOL" "$T" "$NOBODY" "$ME" "$DAEMON" <<'PY'
import importlib.util, sys
tool, t, nobody, me, daemon = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
spec = importlib.util.spec_from_file_location("rr", tool)
rr = importlib.util.module_from_spec(spec); spec.loader.exec_module(rr)
# V3 round 4: the positive-allowlist tier -- this uid ($ME) is the declared
# evidence owner, a real third principal relative to producer nobody / runner daemon.
tier = lambda paths, producer, runner_uid=None: rr._path_tier(paths, producer, me, runner_uid=runner_uid)[0]
print(" ".join([
    tier([t + "/ro/f"], nobody, runner_uid=daemon),    # third-party owned, unwritable, parents safe
    tier([t + "/ro/w"], nobody, runner_uid=daemon),    # mode 666: writable by the producer (N2)
    tier([t + "/open/f"], nobody, runner_uid=daemon),  # parent dir 777: producer can replace it (N1)
    tier([t + "/ro/f"], me, runner_uid=daemon),        # producer OWNS the evidence
    tier([t + "/ro/f"], None, runner_uid=daemon),      # producer undeclared
    tier([t + "/ro/f"], 0, runner_uid=daemon),         # producer is root
    tier(["/proc/self/cmdline"], me, runner_uid=daemon),  # producer-OWNED read-only file in a producer-owned read-only dir
    tier([t + "/ro/f"], nobody),                       # default runner = this uid, which OWNS the evidence
]))
PY
)
  chmod 700 "$T/open"
  ALL_INST="instance instance instance instance instance instance instance instance"
  if [ "$CHAIN_OK" != 0 ] && [ "$CHAIN_OK" != 1 ]; then
    bad "T: the chain checker gave '$CHAIN_OK' (want exactly 0 or 1) -- the instrument is broken, so neither the tier nor a skip can be trusted"
  elif [ "$CHAIN_OK" = 0 ]; then
    # non-owner-only chain: every row must be exactly instance (a fail-open tier result is still a FAIL); only the
    # capability control cannot hold here and is the honest SKIP
    if [ "$TIER" = "$ALL_INST" ]; then
      skip T "the chain above $S is not owner-only on this host (an ancestor is group/other-writable), so the capability control cannot hold; the tier is instance in every row as required (topology_unsupported)"
    else bad "T: chain not owner-only, so every row must be instance; got '$TIER'"; fi
  elif [ "$TIER" = "capability instance instance instance instance instance instance instance" ]; then
    ok "T: tier -- capability only for evidence owned by the declared owner ($ME) and replaceable by nothing else; producer-owned/undeclared/root producer, runner == owner, writable file or non-sticky 777 parent -> instance ($TIER)"
  else bad "T: got '$TIER' want 'capability instance instance instance instance instance instance instance'"; fi
  # control needle for the /proc case: the node really is producer-owned and
  # carries no write bit, as does its directory (so only ownership decides).
  PM=$(python3 -c 'import os; p=os.path.realpath("/proc/self/cmdline"); s=os.stat(p); d=os.stat(os.path.dirname(p)); print(s.st_uid, oct(s.st_mode & 0o222), d.st_uid, oct(d.st_mode & 0o222))')
  if [ "$PM" = "$ME 0o0 $ME 0o0" ]; then ok "T-needle: /proc/<pid>/cmdline and its dir are producer-owned with no write bit ($PM)"
  else bad "T-needle: /proc ownership/mode premise does not hold on this host: $PM"; fi
  # ACL: a POSIX ACL granting the producer write access must defeat capability.
  echo x > "$T/ro/acl"; chmod 644 "$T/ro/acl"
  if [ "$CHAIN_OK" != 0 ] && [ "$CHAIN_OK" != 1 ]; then bad "T-ACL: the chain checker gave '$CHAIN_OK' (want exactly 0 or 1)"
  elif [ "$CHAIN_OK" = 0 ]; then skip T-ACL "the chain above $S is not owner-only on this host (topology_unsupported)"
  elif command -v setfacl >/dev/null 2>&1 && setfacl -m "u:$NOBODY:rw" "$T/ro/acl" 2>/dev/null; then
    ACLT=$(python3 -c 'import importlib.util,sys; sp=importlib.util.spec_from_file_location("rr",sys.argv[1]); rr=importlib.util.module_from_spec(sp); sp.loader.exec_module(rr); print(rr._path_tier([sys.argv[2]], int(sys.argv[3]), int(sys.argv[5]), runner_uid=int(sys.argv[4]))[0])' "$RR_TOOL" "$T/ro/acl" "$NOBODY" "$DAEMON" "$ME")
    ACLC=$(python3 -c 'import importlib.util,sys; sp=importlib.util.spec_from_file_location("rr",sys.argv[1]); rr=importlib.util.module_from_spec(sp); sp.loader.exec_module(rr); print(rr._path_tier([sys.argv[2]], int(sys.argv[3]), int(sys.argv[5]), runner_uid=int(sys.argv[4]))[0])' "$RR_TOOL" "$T/ro/f" "$NOBODY" "$DAEMON" "$ME")
    if [ "$ACLT" = "instance" ] && [ "$ACLC" = "capability" ]; then ok "T-ACL: an ACL granting the producer write access defeats capability (control without ACL: capability)"
    else bad "T-ACL: acl=$ACLT control=$ACLC"; fi
  else skip T-ACL "setfacl absent or refused by this filesystem"; fi
  # CLI (REVERSED in V3 round 3, R3-F1): on this single-uid host the uid running
  # gate owns every evidence file, so NO declared --producer-uid -- a real
  # foreign one, an unknown one, none, or its own -- may reach capability.
  fresh_case tcli
  chmod 755 "$CASE"
  rr_genuine "$REC/r1.json" B-T c-t 1 GO "$NONE" D-T
  chmod -R a-w "$REC" "$RR_LEDGER"; chmod 555 "$CASE"
  gate c-t --seam release-tag; RC_A=$G_RC; OUT_A=$G_OUT
  gate c-t --seam release-tag --producer-uid "$NOBODY"; RC_B=$G_RC; OUT_B=$G_OUT
  gate c-t --seam release-tag --producer-uid "$ME"
  chmod 755 "$CASE"; chmod -R u+w "$REC" "$RR_LEDGER"
  if [ "$RC_A" -eq 1 ] && printf '%s\n' "$OUT_A" | grep -q "achieved instance" \
     && [ "$RC_B" -eq 1 ] && printf '%s\n' "$OUT_B" | grep -q "achieved instance" \
     && uncovered c-t && has "achieved instance"; then
    ok "T-CLI: single-uid host -- release-tag refuses with no --producer-uid, with a foreign --producer-uid, and with its own uid (no evidence owner is declared, round-4 allowlist)"
  else bad "T-CLI: A rc=$RC_A $OUT_A | B rc=$RC_B $OUT_B | C rc=$G_RC $G_OUT"; fi
fi

echo ""
[ "$SKIPPED" -gt 0 ] && echo "== Skipped proof legs: $SKIPPED ($SKIPPED_LEGS ) =="
echo "== Summary: ok $PASS / NOT ok $FAIL =="
[ "$FAIL" -eq 0 ] || exit 1
if [ "$SKIPPED" -gt 0 ]; then echo "SKIP reason=proof_legs_skipped"; exit 77; fi
exit 0
