#!/usr/bin/env bash
# cm_firebase_review_cadence_mutation_test.sh — §1.1 paired-mutation meta-test
# for CM-AF-FIREBASE-REVIEW-CADENCE (§11.4.47).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves every arm of the cadence gate is LOAD-BEARING, in both directions
# (§11.4.201(1)). Each fixture plants exactly one condition and asserts the gate
# fails for THAT reason, so a gate that fires for the wrong reason cannot pass:
#
#   BAD  script absent at the mandated path      -> FAIL (existence)
#   BAD  script present but not executable       -> FAIL (executable)
#   BAD  a pipeline stage literal removed        -> FAIL naming the stage
#   BAD  a dedup tier literal removed            -> FAIL naming the tier
#   BAD  the script's own self-test red          -> FAIL (behaviour)
#   BAD  stale review record for a blocking trigger  -> FAIL (freshness)
#   BAD  --require-binding with no binding       -> FAIL (no evidence blocks)
#   GOOD fresh review record for a blocking trigger  -> PASS
#   GOOD non-blocking trigger with no record at all  -> PASS
#   SKIP no binding, --require-binding not passed    -> SKIP, exit 4
#   BLIND a corrupt (non-JSON) review record        -> ERROR, exit 2
#
# The gate is pointed at each fixture copy through `--script`, so the mutation is
# a real edit to a real file the gate then runs — not a flag that changes the
# answer. The GOOD arms exist to prove the gate is not a refuse-everything
# deadlock, and the SKIP arm exists so this repository's honest "no Firebase
# project here" outcome is asserted rather than assumed.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_firebase_review_cadence_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes one temp fixture tree (trap-cleaned). No network, no
#   commit, no credential, no Firebase project.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, jq, the sibling gate and scripts/firebase/review_round.sh.
#   `bash -n` clean.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every arm behaved as required.
#   1 — at least one arm did not behave as required.
#   2 — environment error (gate or review script missing).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.47, §11.4.201(1)/(5)/(6), §11.4.108 (source and RUN the
#   invariant), §11.4.135 (absence of a verdict blocks), §11.4.289 (the honest
#   SKIP — this harness plants no Firebase project and calls nothing live),
#   §11.4.115(F) (observation before trust).
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${SCRIPT_DIR}/cm_firebase_review_cadence.sh"
REVIEW="${SCRIPT_DIR}/../firebase/review_round.sh"

[ -f "$GATE" ]   || { echo "META: gate script missing: $GATE" >&2; exit 2; }
[ -f "$REVIEW" ] || { echo "META: review script missing: $REVIEW" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cmfbcad_mut.XXXXXX")"
# Invoked by the EXIT trap below; shellcheck cannot see through the trap.
# shellcheck disable=SC2329
cleanup() { rm -rf "${TMP:?must be non-empty}"; }
trap cleanup EXIT

rc=0
note() { echo "$@"; }
pass() { note "✅ META OK:   $1"; }
bad()  { note "❌ META FAIL: $1"; rc=1; }

# arm <name> <expected-exit> <expected-token-in-output|''> <gate args...>
arm() {
    local name="$1" want_rc="$2" want_tok="$3" out got
    shift 3
    out="$(bash "$GATE" "$@" 2>&1)"
    got=$?
    if [ "$got" -ne "$want_rc" ]; then
        bad "${name} — expected exit ${want_rc}, got ${got}"
        printf '%s\n' "$out" | sed 's/^/      | /'
        return
    fi
    if [ -n "$want_tok" ] && ! printf '%s\n' "$out" | grep -qF -- "$want_tok"; then
        bad "${name} — expected output to name '${want_tok}'"
        printf '%s\n' "$out" | sed 's/^/      | /'
        return
    fi
    # Exactly one VERDICT line, and it is the LAST line.
    local n vt last
    n="$(printf '%s\n' "$out" | awk '/^VERDICT: /{n++} END{print n+0}')"
    vt="$(printf '%s\n' "$out" | awk '/^VERDICT: /{v=$0} END{print v}')"
    last="$(printf '%s\n' "$out" | tail -1)"
    if [ "$n" -ne 1 ] || [ "$vt" != "$last" ]; then
        bad "${name} — expected exactly one VERDICT line and it must be last (got ${n}, last='${last}')"
        return
    fi
    pass "${name} (exit ${got}, ${vt})"
}

# ── Fixtures ────────────────────────────────────────────────────────────────
# A working copy of the review script, plus edits that remove exactly one
# mandated element each.
copy_ok() { cp "$REVIEW" "$1"; chmod +x "$1"; }

mk_review_record() { # <dir> <completed_at ISO> [corrupt]
    local d="$1" at="$2" kind="${3:-ok}"
    mkdir -p "$d"
    if [ "$kind" = "corrupt" ]; then
        printf '{not json at all\n' > "$d/latest.json"
    else
        jq -n --arg at "$at" \
            '{completed_at:$at, trigger:"pre-build", mode:"review",
              sources:["crashlytics","analytics","performance"],
              findings:0, already_tracked:0, drafted:0, report:"x"}' > "$d/latest.json"
    fi
}

binding() { # <dir> -> echoes the binding path
    local d="$1"
    mkdir -p "$d"
    printf 'out_dir = reports\n' > "$d/binding.conf"
    printf '%s' "$d/binding.conf"
}

note "META: CM-AF-FIREBASE-REVIEW-CADENCE — §11.4.47 both directions"

# ── Part 1: existence ───────────────────────────────────────────────────────
arm "script-absent-is-a-fail" 1 "silent gap" --script "$TMP/does-not-exist.sh"

g="$TMP/notexec.sh"; copy_ok "$g"; chmod -x "$g"
arm "script-not-executable-is-a-fail" 1 "not executable" --script "$g"

# ── Part 2a: structure ──────────────────────────────────────────────────────
g="$TMP/no-stage.sh"; copy_ok "$g"
# Remove ONE stage literal: the gate must name it. `dedup:` occurs exactly once
# in the review script — in its STAGES table — so deleting that line removes the
# literal and nothing else (a token that appears in three places would make this
# mutation non-load-bearing, which is why the single-occurrence stage is chosen).
sed -i 's/^    "5:dedup:.*$//' "$g"
arm "missing-pipeline-stage-is-a-fail" 1 "stage dedup:" --script "$g" --skip-selftest

g="$TMP/no-tier.sh"; copy_ok "$g"
sed -i 's/T2-cluster-hash/T2-somethingelse/' "$g"
arm "missing-dedup-tier-is-a-fail" 1 "dedup tier T2-cluster-hash" --script "$g" --skip-selftest

# ── Part 2b: behaviour (the mechanism's own assertions) ─────────────────────
g="$TMP/red-selftest.sh"; copy_ok "$g"
# Plant a failing self-test assertion: the gate must NOT accept the structure
# literals as proof of behaviour (the §11.4.108 discrimination).
sed -i 's/^    echo "SELFTEST: .*assertion(s).*$/    echo "SELFTEST: 1 assertion(s), 1 failure(s)"; echo "VERDICT: FAIL"; return 1/' "$g"
arm "red-selftest-is-a-fail" 1 "own fixture self-test did not pass" --script "$g"

# ── Part 3: freshness ───────────────────────────────────────────────────────
now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
old="$(date -u -d '2020-01-01T00:00:00Z' +%Y-%m-%dT%H:%M:%SZ)"

d="$TMP/fresh"; mk_review_record "$d/reports" "$now"; b="$(binding "$d")"
arm "fresh-record-passes" 0 "trigger 'pre-build' is satisfied" --config "$b"

d="$TMP/stale"; mk_review_record "$d/reports" "$old"; b="$(binding "$d")"
arm "stale-record-fails-a-blocking-trigger" 1 "stale or absent" --config "$b"

d="$TMP/norec"; b="$(binding "$d")"
arm "no-record-fails-a-blocking-trigger" 1 "stale or absent" --config "$b"

# A non-blocking trigger is a sweep, not a gate: an absent record must not fail.
arm "no-record-passes-a-non-blocking-trigger" 0 "satisfied" --config "$b" --trigger daily

# ── SKIP vs --require-binding ──────────────────────────────────────────────
arm "unbound-is-an-honest-skip" 4 "firebase_review_not_bound"
arm "require-binding-refuses-the-skip" 1 "--require-binding" --require-binding

# ── BLIND ──────────────────────────────────────────────────────────────────
d="$TMP/corrupt"; mk_review_record "$d/reports" "$now" corrupt; b="$(binding "$d")"
arm "corrupt-record-is-blind-not-stale" 2 "BLIND" --config "$b"

# ── The live script itself (not a copy) ────────────────────────────────────
arm "the-real-script-is-not-bound-here" 4 "firebase_review_not_bound"

note ""
if [ "$rc" -eq 0 ]; then
    note "META: PASS — every arm is load-bearing: each planted defect fails the gate for its own reason, a fresh record passes, and the unbound host SKIPs honestly rather than claiming a review ran"
else
    note "META: FAIL — at least one arm did not behave as required"
fi
exit "$rc"
