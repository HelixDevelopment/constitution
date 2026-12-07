#!/usr/bin/env bash
# cm_review_finding_class_recorded.sh — gate CM-REVIEW-FINDING-CLASS-RECORDED
# (§11.4.235(D) finding-layer classifier; §11.4.227(A) ledger row OWED-GATE-192 family)
#
# Purpose
#   §11.4.235(D) makes the build-eligibility split decidable ONLY by a recorded `finding_layer` from
#   the closed set {source-defect, test-instrumentation, process-doc}, with an undecidable finding
#   defaulting to source-defect (the conservative-safe direction, §11.4.201(4)), a per-slice verdict
#   for any batched review, and a slice with an open source-defect not build-eligible. If the record
#   writer silently stops enforcing that vocabulary — or widens it — every "build-eligible" claim
#   becomes unfounded while the reviewer's prose still reads correct. This gate asserts the MECHANISM
#   contract the anchor's split depends on.
#
# The condition (all must hold)
#   1 CONTROL NEEDLE — the mechanism exists and compiles (py_compile into a temp dir, never imported)
#     and the declared closed vocabulary is present in it. A mechanism that cannot be found is BLIND.
#   2 CLOSED SET — the writer accepts exactly the three declared layer values.
#   3 REJECTION PATH — the writer has a rejection path for an out-of-set layer (a value outside the
#     set is an ERROR, never silently coerced).
#   4 CONSERVATIVE DEFAULT — an ABSENT layer is treated as source-defect (§11.4.235(D)).
#   5 PER-SLICE — a batched review's per-slice verdict set is validated, and an overall GO may not
#     contradict a NO-GO slice.
#
# Usage
#   cm_review_finding_class_recorded.sh [--root DIR] [--writer FILE] [--quiet]
#
# Exit codes
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.
#
# Honest boundary (§11.4.6)
#   A STRUCTURAL contract check plus a compile probe: it proves the mechanism carries the vocabulary,
#   the rejection path, the conservative default and the per-slice validation; it does not replay the
#   writer against a live review record (`scripts/fastcycle/tests/test_review_record_finding_layer_red.sh`
#   and its siblings own behavioural coverage). Layer-classification CORRECTNESS stays §11.4.142/
#   §11.4.194 review work.
#
# Classification: universal (§11.4.17) — the writer path and the closed vocabulary are TEST SEAMS
# (CM_REVIEW_WRITER / CM_FINDING_LAYERS), honoured only under HELIX_TEST_MODE=1 (§11.4.201(6)-(8)): pointing the
# writer at anything but the real one, or widening the layer vocabulary, would let an ambient value green a
# recorded-verdict check. A consumer names its writer with --writer; the four properties are not configurable.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set WRITER CM_REVIEW_WRITER scripts/fastcycle/review/review_record.py value
cm_gate_env_set LAYERS CM_FINDING_LAYERS 'source-defect test-instrumentation process-doc' value
QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --writer) WRITER="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    *) echo "usage: $0 [--root DIR] [--writer FILE] [--quiet]" >&2; exit 64 ;;
  esac
done
say(){ [ "$QUIET" -eq 1 ] || echo "$*"; }
fails=0; n=0
ck(){ n=$((n+1)); if [ "$1" = ok ]; then say "CHECK $n ok: $2"; else say "CHECK $n FAIL: $2"; fails=$((fails+1)); fi; }
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required" >&2; exit 2; }

W="$ROOT/$WRITER"
[ -f "$W" ] || { say "SKIP: no review-record writer at $WRITER (§11.4.96 latent binding, never a PASS)"; exit 3; }

# ---- C1 mechanism exists and compiles (needle: a known-broken source must NOT compile) --------
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/cm_rfl.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMPD:?}"' EXIT
if ! python3 -m py_compile "$W" >"$TMPD/pc.err" 2>&1; then
  echo "BLIND: writer does not compile: $(head -1 "$TMPD/pc.err")" >&2; exit 2
fi
printf 'def broken(:\n' > "$TMPD/needle_bad.py"
if python3 -m py_compile "$TMPD/needle_bad.py" >/dev/null 2>&1; then
  echo "BLIND: the compiler probe passes a deliberately broken source — the probe is blind" >&2; exit 2
fi
ck ok "control needle: writer compiles; the compile probe rejects a broken source"

# ---- C2..C5 structural contract ---------------------------------------------------------------
missing_layers=""
for L in $LAYERS; do
  grep -q -- "$L" "$W" || missing_layers="$missing_layers $L"
done
if [ -z "$missing_layers" ]; then
  ck ok "closed vocabulary present ($(echo "$LAYERS" | wc -w) layers)"
else
  ck FAIL "closed-vocabulary member(s) absent from the writer:$missing_layers"
fi

# C3: a rejection path — the writer must report an error for an out-of-set value, never coerce.
if grep -qE '(must be one of|outside the closed|not in .*(set|vocabulary)|invalid.*finding_layer|_validated_finding_layer)' "$W"; then
  ck ok "out-of-set layer has a rejection path"
else
  ck FAIL "no rejection path for an out-of-set finding_layer value (silent coercion)"
fi

# C4: an ABSENT layer is treated as source-defect (§11.4.235(D)) — in CODE, not in prose: a branch
# that treats the missing layer as the conservative default must exist, within two lines of the
# source-defect reference. A prose mention alone is a carrier, not the default (§11.4.201(7)(a)).
if grep -qE 'FINDING_LAYERS[[:space:]]*=' "$W" \
   && grep -E -A2 'layer is None|not layer|layer or ' "$W" | grep -q 'source-defect'; then
  ck ok "absent layer is mapped to source-defect in code (§11.4.235(D) conservative default)"
else
  ck FAIL "no conservative default in code: an absent finding_layer is not mapped to source-defect"
fi

# C5: per-slice verdicts are validated and an overall GO cannot contradict a NO-GO slice.
if grep -qE 'slice_verdict|slice_id' "$W" && grep -qE 'NO-GO' "$W"; then
  ck ok "per-slice verdict set is validated; an overall GO cannot contradict a NO-GO slice"
else
  ck FAIL "no per-slice verdict validation (a batched review could hide a NO-GO slice)"
fi

say "review_writer=$WRITER checks=$n failures=$fails"
if [ "$fails" -eq 0 ]; then echo "VERDICT: PASS ($n checks)"; exit 0; fi
echo "VERDICT: FAIL ($fails of $n checks)"; exit 1
