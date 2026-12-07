#!/usr/bin/env bash
# cm_reproduction_record_before_fix.sh — gate CM-REPRODUCTION-RECORD-BEFORE-FIX
# (§11.4.292(C) reproduction record; §11.4.294(A) state fields; §11.4.227(A) deferral OWED-GATE-174)
#
# Purpose
#   §11.4.292(C) makes every defect item carry a `**Reproduction:**` record — result, surface, RED
#   command, evidence, artifact fingerprint, target identity, symptom signature — and §11.4.294(A)
#   stores the same facts as two CLOSED-vocabulary columns plus their evidence. §11.4.294(C) is
#   explicit that a state above the defaults needs captured evidence written in the same transaction,
#   and §11.4.292(E) that the promoting GREEN must reuse the recorded RED command. The failure this
#   gate detects is an INCOHERENT record: a state outside the vocabulary, a state whose evidence is
#   missing, a GREEN with no RED to pair with — the shapes that make "reproduced live" unfalsifiable.
#
# The condition (all must hold)
#   1 CONTROL NEEDLE — a private COPY of the database is mutated with a planted violation and the
#     same query must see it; a query that cannot see the plant is BLIND (§11.4.273). The live store
#     is opened READ-ONLY and never written.
#   2 SUBJECT — the workable-items store exists and carries the two state columns. Absent store ⇒
#     exit 3 SKIP (latent, §11.4.96); an unreadable store ⇒ exit 2 BLIND. Neither is a PASS.
#   3 CLOSED VOCABULARY — every item's reproduction_state and investigation_state is in the
#     §11.4.294(A) closed set.
#   4 EVIDENCE — a state ABOVE the defaults carries its evidence: a reproduced-* / not-reproducible
#     state needs reproduction_evidence, blocked-no-device-with-recorded-blocker needs
#     reproduction_blocker, root-cause-found-with-evidence needs investigation_evidence.
#   5 RED BEFORE GREEN — no item records a reproduction_green_cmd without a reproduction_red_cmd
#     (§11.4.292(E): the promoting GREEN reuses the recorded RED).
#
# Usage
#   cm_reproduction_record_before_fix.sh [--root DIR] [--db FILE] [--quiet]
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.
#
# Honest boundary (§11.4.6)
#   Proves the RECORD is coherent and complete for the state it claims. It does not prove the
#   reproduction actually ran (that is the §11.4.115(F) verdict pair plus §11.4.292(B)'s live RED),
#   it does not check the recorded command against the one that produced the evidence, and it does not
#   enforce the transition rules (a fix commit lacking a reproducing state is refused by the ENGINE's
#   write seam, §11.4.294(D), not by a read-only gate). Items at UNSET are reported as reproduction
#   DEBT, never counted as verified.
#
# Classification: universal (§11.4.17) — the store path, the closed vocabularies and the evidence-
# required state set are TEST SEAMS (CM_WI_DB / CM_REPRO_STATES / CM_INVESTIGATION_STATES), honoured only under
# HELIX_TEST_MODE=1 (§11.4.201(6)-(8)): shrinking either vocabulary to `UNSET` or pointing the store elsewhere
# would let an ambient value answer a real gap as PASS. A consumer names its store with --db; the
# coherent-record rule is not configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set DB CM_WI_DB docs/workable_items.db value
cm_gate_env_set REPRO_STATES CM_REPRO_STATES 'UNSET UNREPRODUCED reproduced-live reproduced-host-fixture not-reproducible-with-evidence blocked-no-device-with-recorded-blocker' value
cm_gate_env_set INV_STATES CM_INVESTIGATION_STATES 'UNSET not-started in-progress root-cause-found-with-evidence root-cause-unconfirmed closed-no-defect' value
QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --db) DB="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    *) echo "usage: $0 [--root DIR] [--db FILE] [--quiet]" >&2; exit 64 ;;
  esac
done
say(){ [ "$QUIET" -eq 1 ] || echo "$*"; }
fails=0; n=0
ck(){ n=$((n+1)); if [ "$1" = ok ]; then say "CHECK $n ok: $2"; else say "CHECK $n FAIL: $2"; fails=$((fails+1)); fi; }
command -v sqlite3 >/dev/null 2>&1 || { echo "BLIND: sqlite3 required" >&2; exit 2; }

D="$ROOT/$DB"
[ -f "$D" ] || { say "SKIP: no workable-items store at $DB (§11.4.96 latent binding, never a PASS)"; exit 3; }

COLS="$(sqlite3 -readonly "file:$D?mode=ro" "pragma table_info(items);" 2>/dev/null | cut -d'|' -f2)"
if [ -z "$COLS" ]; then echo "BLIND: cannot read the items table of $DB" >&2; exit 2; fi
if ! printf '%s\n' "$COLS" | grep -qx 'reproduction_state' || ! printf '%s\n' "$COLS" | grep -qx 'investigation_state'; then
  say "SKIP: the store carries no reproduction_state/investigation_state columns (§11.4.294 engine work not landed here)"
  exit 3
fi
ck ok "subject: store carries the two §11.4.294 state columns"

# ---- C1 control needle on a PRIVATE COPY (the live store is never written) ---------------------
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/cm_repro.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMPD:?}"' EXIT
cp -- "$D" "$TMPD/probe.db" || { echo "BLIND: cannot copy the store for the needle" >&2; exit 2; }
RIN_NEEDLE="$(printf '%s' "$REPRO_STATES" | awk '{for(i=1;i<=NF;i++){printf "%s'\''%s'\''", (i>1?",":""), $i}}')"
# Two planted probes on the private copy. P1 attempts an OUT-OF-VOCABULARY state: this store enforces
# the §11.4.294(A) vocabulary with a DB CHECK constraint, so refusal is the calibration that the
# vocabulary is genuinely the database's. P2 plants a state ABOVE the defaults with NO evidence — the
# incoherent shape this gate exists to find — and the evidence query MUST see that plant, otherwise
# the instrument is blind to the very thing it reports on.
PROBE_ID="$(sqlite3 -readonly "file:$TMPD/probe.db?mode=ro" "select atm_id from items limit 1;" 2>/dev/null)"
if [ -z "$PROBE_ID" ]; then
  say "SKIP: the store holds no items to audit (§11.4.96 latent binding, never a PASS)"; exit 3
fi
sqlite3 "$TMPD/probe.db" "update items set reproduction_state='reproduced-live', reproduction_evidence=''
  where atm_id='$PROBE_ID';" >/dev/null 2>&1 || { echo "BLIND: needle plant failed — the items table is not writable on the private copy" >&2; exit 2; }
SEEN="$(sqlite3 -readonly "file:$TMPD/probe.db?mode=ro" "select count(*) from items where atm_id='$PROBE_ID'
   and reproduction_state like 'reproduced-%' and coalesce(trim(reproduction_evidence),'')='';" 2>/dev/null)"
[ "$SEEN" = "1" ] || { echo "BLIND: the evidence query cannot see a planted evidence-less state" >&2; exit 2; }
# Second needle for the closed-vocabulary leg: a consumer schema may or may not carry a CHECK constraint,
# so the calibration plants an out-of-vocabulary state in a synthetic store of the same shape and requires
# the closed-set query to REPORT it. A query that cannot see the plant is blind to what it reports on.
sqlite3 "$TMPD/vocab.db" "create table items (atm_id text primary key, reproduction_state text, investigation_state text);
  insert into items values ('CON-NEEDLE-2','bogus-state','UNSET');" >/dev/null 2>&1 || { echo "BLIND: cannot build the vocabulary needle store" >&2; exit 2; }
VSEEN="$(sqlite3 -readonly "file:$TMPD/vocab.db?mode=ro" "select count(*) from items where coalesce(reproduction_state,'') not in ($RIN_NEEDLE);" 2>/dev/null)"
[ "$VSEEN" = "1" ] || { echo "BLIND: the closed-set query cannot see a planted out-of-vocabulary state" >&2; exit 2; }
ck ok "control needle: a planted evidence-less state is seen; the closed-set query reports a planted out-of-vocabulary state"

# ---- C3..C5 live conditions -------------------------------------------------------------------
q(){ sqlite3 -readonly "file:$D?mode=ro" "$1" 2>/dev/null; }
inlist(){ printf '%s' "$1" | awk '{for(i=1;i<=NF;i++){printf "%s'\''%s'\''", (i>1?",":""), $i}}'; }
RIN="$(inlist "$REPRO_STATES")"; IIN="$(inlist "$INV_STATES")"

BAD_R="$(q "select group_concat(atm_id||'='||coalesce(reproduction_state,'<null>'),', ') from items where coalesce(reproduction_state,'') not in ($RIN);")"
if [ -z "$BAD_R" ]; then ck ok "every reproduction_state is in the §11.4.294(A) closed set"
else ck FAIL "reproduction_state outside the closed set: $BAD_R"; fi

BAD_I="$(q "select group_concat(atm_id||'='||coalesce(investigation_state,'<null>'),', ') from items where coalesce(investigation_state,'') not in ($IIN);")"
if [ -z "$BAD_I" ]; then ck ok "every investigation_state is in the §11.4.294(A) closed set"
else ck FAIL "investigation_state outside the closed set: $BAD_I"; fi

NO_EV="$(q "select group_concat(atm_id,', ') from items where
   (reproduction_state like 'reproduced-%' or reproduction_state='not-reproducible-with-evidence')
   and coalesce(trim(reproduction_evidence),'')='';")"
NO_BLK="$(q "select group_concat(atm_id,', ') from items where
   reproduction_state='blocked-no-device-with-recorded-blocker' and coalesce(trim(reproduction_blocker),'')='';")"
NO_INV="$(q "select group_concat(atm_id,', ') from items where
   investigation_state='root-cause-found-with-evidence' and coalesce(trim(investigation_evidence),'')='';")"
if [ -z "$NO_EV$NO_BLK$NO_INV" ]; then
  ck ok "every state above the defaults carries its captured evidence (§11.4.294(C))"
else
  ck FAIL "state claimed without evidence — evidence-less:$NO_EV blocker-less:$NO_BLK investigation-evidence-less:$NO_INV"
fi

GREEN_NO_RED="$(q "select group_concat(atm_id,', ') from items where
   coalesce(trim(reproduction_green_cmd),'')<>'' and coalesce(trim(reproduction_red_cmd),'')='';")"
if [ -z "$GREEN_NO_RED" ]; then ck ok "no GREEN without a recorded RED (§11.4.292(E))"
else ck FAIL "GREEN recorded with no RED to pair with: $GREEN_NO_RED"; fi

DEBT="$(q "select count(*) from items where reproduction_state='UNSET';")"
say "reproduction debt (UNSET, NOT verified): ${DEBT:-unknown} item(s) — reported, never counted as evidence (§11.4.292(D))"
say "store=$DB checks=$n failures=$fails"
if [ "$fails" -eq 0 ]; then echo "VERDICT: PASS ($n checks)"; exit 0; fi
echo "VERDICT: FAIL ($fails of $n checks)"; exit 1
