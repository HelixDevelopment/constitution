#!/usr/bin/env bash
# cm_qa_build_cadence_declared.sh — gate CM-QA-BUILD-CADENCE-DECLARED
# (§11.4.230(D.3) QA-build cadence; §11.4.227(A) ledger row OWED-GATE-169..171 family)
#
# Purpose
#   §11.4.230(D.3) says every project DECLARES its QA-build trigger as DATA — `per-increment`,
#   `periodic`, or `whichever-first` — and that a project declaring NOTHING resolves to
#   `per-increment`, the safe default, and NEVER to "no cadence". It also says a `periodic` or
#   `whichever-first` interval must be recorded with a written justification, so an interval long
#   enough to defeat clause (D) is visible rather than silent. This gate reads the declaration and
#   resolves it exactly that way, so "we never declared one" cannot silently become "we have none".
#
# The condition (all must hold)
#   1 CONTROL NEEDLE — the declaration parser classifies a synthetic `per-increment` line as valid,
#     a synthetic `periodic` line WITHOUT justification as a defect, and a synthetic `none` line as a
#     defect. A parser that cannot see all three is BLIND.
#   2 RESOLUTION — the effective trigger is always one of the closed set: a present declaration
#     resolves to its own trigger; an ABSENT declaration resolves to `per-increment` and is reported
#     as the default, never as "no cadence".
#   3 CLOSED VOCABULARY — a declared trigger outside the set (including `none`/`never`/`manual`) is a
#     FAIL, not a default.
#   4 INTERVAL — `periodic` and `whichever-first` carry a parseable interval (positive integer + unit
#     from the declared floor set).
#   5 WRITTEN JUSTIFICATION — `periodic` and `whichever-first` carry a non-empty justification line;
#     §11.4.230(D.3) records it so the interval is answerable, and its absence is a FAIL.
#
# Usage
#   cm_qa_build_cadence_declared.sh [--root DIR] [--declaration FILE] [--quiet]
#
# Declaration format (consumer DATA, TAB-separated, `#` comments, blanks ignored):
#   <field>\t<value>     fields: trigger, interval, justification, owner
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage. (SKIP is never emitted: the anchor's default makes
#   an absent declaration a resolvable answer, not a missing subject.)
#
# Honest boundary (§11.4.6)
#   Proves a TRIGGER RESOLVES and that a bounded cadence is answerable. It does NOT prove a build was
#   actually cut on the declared cadence (that is CM-INCREMENT-DELIVERED-NOT-SPEC-WITHHELD over the
#   deploy ledger) and it does not judge whether the chosen interval is short enough — §11.4.230(D.3)
#   sets no numeric maximum, so any such cap is a §11.4.66 operator decision.
#
# Classification: universal (§11.4.17) — declaration path, closed trigger vocabulary and the interval
# floor set are TEST SEAMS (CM_QA_CADENCE_FILE / CM_QA_CADENCE_TRIGGERS / CM_QA_CADENCE_UNITS), honoured only
# under HELIX_TEST_MODE=1 (§11.4.201(6)-(8)): pointing the declaration at an absent file or widening the closed
# vocabularies would let an ambient value answer a FAILing cadence as PASS. A consumer names its declaration with
# --declaration; the resolve-never-to-"none" rule is not configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set DECL CM_QA_CADENCE_FILE config/qa_build_cadence.tsv value
cm_gate_env_set TRIGGERS CM_QA_CADENCE_TRIGGERS 'per-increment periodic whichever-first' value
cm_gate_env_set UNITS CM_QA_CADENCE_UNITS 'hours days builds' value
QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --declaration) DECL="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    *) echo "usage: $0 [--root DIR] [--declaration FILE] [--quiet]" >&2; exit 64 ;;
  esac
done
say(){ [ "$QUIET" -eq 1 ] || echo "$*"; }
fails=0; n=0
ck(){ n=$((n+1)); if [ "$1" = ok ]; then say "CHECK $n ok: $2"; else say "CHECK $n FAIL: $2"; fails=$((fails+1)); fi; }

parse(){ # parse <file> → prints "VERDICT|detail"
  python3 - "$1" "$TRIGGERS" "$UNITS" <<'PY'
import sys, re
path, triggers, units = sys.argv[1], sys.argv[2].split(), sys.argv[3].split()
fields = {}
try:
    for ln in open(path, encoding="utf-8"):
        ln = ln.rstrip("\n")
        if not ln.strip() or ln.lstrip().startswith("#"):
            continue
        parts = ln.split("\t")
        if len(parts) < 2:
            print("FAIL|malformed declaration line: %r" % ln); raise SystemExit(0)
        fields[parts[0].strip()] = "\t".join(parts[1:]).strip()
except FileNotFoundError:
    print("DEFAULT|per-increment"); raise SystemExit(0)
trig = fields.get("trigger", "")
if not trig:
    print("DEFAULT|per-increment"); raise SystemExit(0)
if trig not in triggers:
    print("FAIL|declared trigger %r is outside the closed set %s" % (trig, triggers)); raise SystemExit(0)
if trig == "per-increment":
    print("OK|per-increment"); raise SystemExit(0)
iv, just = fields.get("interval", ""), fields.get("justification", "")
m = re.match(r"^([1-9][0-9]*)\s*([A-Za-z]+)$", iv)
if not m:
    print("FAIL|%s declaration needs a positive interval like '24 hours' (got %r)" % (trig, iv)); raise SystemExit(0)
if m.group(2).lower() not in units:
    print("FAIL|interval unit %r is outside the closed set %s" % (m.group(2), units)); raise SystemExit(0)
if not just:
    print("FAIL|%s declaration carries no written justification (§11.4.230(D.3))" % trig); raise SystemExit(0)
print("OK|%s (%s)" % (trig, iv))
PY
}

# ---- C1 control needle ------------------------------------------------------------------------
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/cm_cadence.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMPD:?}"' EXIT
printf 'trigger\tper-increment\n' > "$TMPD/good.tsv"
printf 'trigger\tperiodic\ninterval\t24 hours\n' > "$TMPD/nojust.tsv"
printf 'trigger\tnone\n' > "$TMPD/none.tsv"
a="$(parse "$TMPD/good.tsv")"; b="$(parse "$TMPD/nojust.tsv")"; c="$(parse "$TMPD/none.tsv")"
case "$a" in OK\|*) : ;; *) echo "BLIND: parser rejects a valid per-increment declaration ($a)" >&2; exit 2 ;; esac
case "$b" in FAIL\|*) : ;; *) echo "BLIND: parser accepts a periodic declaration with no justification ($b)" >&2; exit 2 ;; esac
case "$c" in FAIL\|*) : ;; *) echo "BLIND: parser accepts the out-of-vocabulary trigger 'none' ($c)" >&2; exit 2 ;; esac
ck ok "control needle: valid default accepted, unjustified periodic refused, 'none' refused"

# ---- C2..C5 the live declaration --------------------------------------------------------------
R="$(parse "$ROOT/$DECL")"
case "$R" in
  DEFAULT\|*)
    ck ok "no declaration at $DECL ⇒ resolves to the §11.4.230(D.3) default ${R#DEFAULT|}, never to 'no cadence'"
    ck ok "closed vocabulary not applicable (no declaration to violate it)"
    ck ok "interval not applicable (per-increment)"
    ck ok "justification not applicable (per-increment)"
    ;;
  OK\|*)
    trig="${R#OK|}"
    ck ok "declaration resolves to a trigger in the closed set: $trig"
    case "$trig" in
      per-increment*)
        ck ok "closed vocabulary satisfied"
        ck ok "interval not applicable (per-increment)"
        ck ok "justification not applicable (per-increment)" ;;
      *)
        ck ok "closed vocabulary satisfied"
        ck ok "interval parses against the declared unit set"
        ck ok "written justification present (§11.4.230(D.3))" ;;
    esac
    ;;
  FAIL\|*)
    ck FAIL "${R#FAIL|}"
    ck FAIL "declaration did not resolve to a valid bounded cadence"
    ck FAIL "see the first failure"
    ck FAIL "see the first failure"
    ;;
  *) echo "BLIND: cadence parser produced no verdict" >&2; exit 2 ;;
esac

say "declaration=$DECL checks=$n failures=$fails"
if [ "$fails" -eq 0 ]; then echo "VERDICT: PASS ($n checks)"; exit 0; fi
echo "VERDICT: FAIL ($fails of $n checks)"; exit 1
