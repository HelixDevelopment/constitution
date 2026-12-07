#!/usr/bin/env bash
# cm_firebase_review_cadence.sh — CM-AF-FIREBASE-REVIEW-CADENCE gate (§11.4.47).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.47 element 1 mandates the review cadence: the Firebase pass
# (`scripts/firebase/review_round.sh`) runs before every "bigger working round",
# and the three BLOCKING triggers carry freshness windows — pre-build < 24 h,
# pre-flash < 24 h, pre-tag < 6 h. Daily 09:00 and post-deployment burn-in are
# non-blocking sweeps. This gate is the enforcement point, in three parts:
#
#   (1) EXISTENCE      the mandated script is present at its mandated path and
#                      is executable — a rule in force over a script that is not
#                      there is the silent-gap class §11.4.227(A) names.
#   (2) COMPLETENESS   the script really carries the seven §11.4.47 pipeline
#                      stages and the three-tier dedup vocabulary. This is a
#                      STRUCTURE check on the mechanism, deliberately NOT the
#                      only check: a script can carry every literal and still be
#                      broken, so (2) is never reported as evidence of behaviour.
#   (3) BEHAVIOUR      the script is EXECUTED in `--mode check` for the trigger
#                      under test, and its verdict is this gate's verdict. That
#                      makes the freshness question answerable mechanically
#                      instead of by an operator remembering to look.
#
# On top of those three, the script's own 34-assertion fixture self-test is run
# (unless `--skip-selftest`), because §11.4.108's rule is that a functional
# invariant SOURCES and RUNS the mechanism rather than grepping it. A skipped
# self-test is reported as narrowed evidence in the output — never silently.
#
# ── Why SKIP is a real outcome here ─────────────────────────────────────────
# This repository is the constitution HUB. It has no Firebase project, no
# credential and no fetch seam, and §11.4.289 forbids inventing one or running a
# review against a stub and calling it green. So when the review pass reports
# `firebase_review_not_bound`, this gate SKIPs with that same closed reason code
# and says what would have to exist. The SKIP is honest and it is NOT a PASS:
# a release seam consuming this gate MUST treat exit 4 as "no evidence" rather
# than as clearance (§11.4.135 — absence of a verdict blocks exactly as a FAIL),
# and `--require-binding` turns the SKIP into a FAIL for exactly that seam.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_firebase_review_cadence.sh [--root <dir>] [--trigger <t>]
#                                 [--config <file>] [--out <dir>] [--script <path>]
#                                 [--skip-selftest] [--require-binding]
#   cm_firebase_review_cadence.sh --print-example-config
#
#   --trigger <t>       pre-build (default) | pre-flash | pre-tag | daily |
#                       post-deployment-burn-in.
#   --root <dir>        the PROJECT whose binding and reports are being checked
#                       (default: this gate's own repo root). The script under
#                       test is NOT taken from --root: the hub always tests its
#                       own review pass while asking the consumer's cadence
#                       question.
#   --config <file>     the review pass's consumer binding (else
#                       $FIREBASE_REVIEW_CONFIG, else <root>/config/firebase.conf
#                       when present).
#   --out <dir>         the report directory holding latest.json.
#   --script <path>     override the script under test. Exists so the paired
#                       mutation test can point the gate at a deliberately
#                       broken copy and prove each arm is load-bearing.
#   --skip-selftest     skip part (2)'s functional run. Reported as narrowed
#                       evidence; never silent.
#   --require-binding   a SKIP becomes a FAIL (use this at a release seam).
#
# ── Inputs ───────────────────────────────────────────────────────────────────
# `scripts/firebase/review_round.sh` at the project root, the consumer binding it
# reads (see that script's `--print-example-config`), and its report directory.
# No project literal is carried in this engine (§11.4.28 / §11.4.35).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
# One `PART:` line per gate part with its resolved evidence, the review pass's
# own output, and exactly one `VERDICT: <PASS|FAIL|SKIP|ERROR>` line last.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
# None beyond what the review pass itself does. `--mode check` is read-only; the
# self-test writes only inside one mktemp directory the script removes.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
# bash, awk, the review script. `bash -n` clean.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — PASS: the script exists, is executable, carries the pipeline and dedup
#       vocabulary, passes its self-test, AND the freshness check answers fresh
#       (or the trigger is non-blocking).
#   1 — FAIL: the script is missing/not executable, is missing a pipeline stage
#       or a dedup tier, fails its own self-test, or the freshness check finds a
#       stale/absent review for a blocking trigger (or `--require-binding` found
#       no binding).
#   2 — CONFIG ERROR / BLIND: bad argument, or the review pass reported a BLIND
#       (unparseable record, missing tool).
#   4 — SKIP: the review pass is not bound on this host — feature_disabled_by
#       config, carrying the pass's own closed reason code.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.47 (the mandate and its five elements), §11.4.108 (source and RUN the
#   invariant), §11.4.135 (absence of a verdict blocks like a FAIL), §11.4.201
#   (1)/(5)/(6) (both directions, resolved evidence, BLIND refusals), §11.4.289
#   (no stub as evidence — the honest SKIP), §11.4.227(A) (an artefact a rule
#   mandates must exist or be registered as owed), §11.4.3 (SKIP-with-reason),
#   §11.4.197 (the tracked item a never-runnable pass owes), §11.4.28/§11.4.35
#   (engine vs consumer DATA), §1.1 (paired mutation:
#   cm_firebase_review_cadence_mutation_test.sh).
#
# Classification: universal (§11.4.17) — no project-specific data in the engine.

set -uo pipefail

GATE="CM-AF-FIREBASE-REVIEW-CADENCE"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# verdict-affecting ambient override is guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ a temp path);
# anything else is IGNORED and the real default used (fail closed). The binding file decides whether the review pass can run
# and which prerequisites it reports, so a stray value could point it at a hand-written binding that satisfies the trigger.
_ge_lib="$HERE/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
ROOT="$(cd "${HERE}/../.." && pwd)"

trigger="pre-build"
cm_gate_env_set config FIREBASE_REVIEW_CONFIG "" path
# The review pass is a CHILD process and reads this variable itself: an override the guard ignored must not reach it through
# the inherited environment (the gate would pass no --config and the child would silently use the stray value).
unset FIREBASE_REVIEW_CONFIG
out_dir=""
REPO_ROOT="$(cd "${HERE}/../.." && pwd)"
script="${REPO_ROOT}/scripts/firebase/review_round.sh"
skip_selftest=0
require_binding=0

verdict() { printf 'VERDICT: %s\n' "$1"; }
die2() { printf '%s\n' "$*" >&2; verdict ERROR; exit 2; }

# The seven §11.4.47 pipeline stages and the three dedup tiers. These are the
# STRUCTURE literals the anchor names; they are checked here and nowhere else.
PIPELINE_STAGES=(
    "config:"
    "precondition:"
    "fetch:"
    "classify:"
    "dedup:"
    "draft:"
    "report:"
)
DEDUP_TIERS=(
    "T1-exact-issue-id"
    "T2-cluster-hash"
    "T3-new-entry"
)

_print_example_config() {
    cat <<'EOF'
# The review pass owns the binding; this gate only reads it. Run:
#   scripts/firebase/review_round.sh --print-example-config
# for the full schema (firebase_project, firebase_credentials,
# firebase_fetch_cmd — the documented seam — issues_md, out_dir, severity_min).
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --root)            [ $# -ge 2 ] || die2 "${GATE}: --root needs a value"
                           ROOT="$(cd "$2" 2>/dev/null && pwd)" || die2 "${GATE}: --root '$2' is not a directory"; shift 2 ;;
        --trigger)         [ $# -ge 2 ] || die2 "${GATE}: --trigger needs a value"; trigger="$2"; shift 2 ;;
        --config)          [ $# -ge 2 ] || die2 "${GATE}: --config needs a value"; config="$2"; shift 2 ;;
        --out)             [ $# -ge 2 ] || die2 "${GATE}: --out needs a value"; out_dir="$2"; shift 2 ;;
        --script)          [ $# -ge 2 ] || die2 "${GATE}: --script needs a value"; script="$2"; shift 2 ;;
        --skip-selftest)   skip_selftest=1; shift ;;
        --require-binding) require_binding=1; shift ;;
        --print-example-config) _print_example_config; exit 0 ;;
        -h|--help)         sed -n '1,95p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)                 die2 "${GATE}: unknown argument '$1'" ;;
    esac
done

# A consumer binding at the project default is picked up without a flag; an
# explicitly passed --config always wins.
if [ -z "$config" ] && [ -f "${ROOT}/config/firebase.conf" ]; then
    config="${ROOT}/config/firebase.conf"
fi

case "$trigger" in
    pre-build|pre-flash|pre-tag|daily|post-deployment-burn-in) ;;
    *) die2 "${GATE}: --trigger '$trigger' is not one of the five §11.4.47 triggers" ;;
esac

# ── Part 1: existence ──────────────────────────────────────────────────────
if [ ! -f "$script" ]; then
    echo "PART: existence FAIL — '${script}' is absent"
    # §11.4.273 control needle: prove the probe can see a file that IS there,
    # so "absent" is an observation and not a blind instrument.
    if [ -r "${BASH_SOURCE[0]}" ]; then
        echo "NEEDLE existence: positive control — this gate's own file is readable through the same test, so the absence is real"
    else
        echo "NEEDLE existence: positive control FAILED — the probe cannot see even this gate's own file: INSTRUMENT BLIND"
        verdict ERROR
        exit 2
    fi
    echo "FAIL ${GATE} — the §11.4.47 review pass does not exist at its mandated path (silent gap, §11.4.227(A))"
    verdict FAIL
    exit 1
fi
echo "PART: existence OK — ${script}"

if [ ! -x "$script" ]; then
    echo "PART: executable FAIL — '${script}' is present but not executable"
    echo "FAIL ${GATE} — a mandated script nothing can run is the same fiction in a new file"
    verdict FAIL
    exit 1
fi
echo "PART: executable OK"

# ── Part 2a: structure (the pipeline + dedup vocabulary) ───────────────────
missing=()
for s in "${PIPELINE_STAGES[@]}"; do
    grep -qF -- "$s" "$script" || missing+=("stage ${s}")
done
for d in "${DEDUP_TIERS[@]}"; do
    grep -qF -- "$d" "$script" || missing+=("dedup tier ${d}")
done
if [ "${#missing[@]}" -gt 0 ]; then
    echo "PART: structure FAIL — ${#missing[@]} mandated element(s) absent"
    for m in "${missing[@]}"; do echo "MISSING-ELEMENT: ${m}"; done
    echo "FAIL ${GATE} — the review pass does not carry the full §11.4.47 pipeline/dedup vocabulary"
    verdict FAIL
    exit 1
fi
echo "PART: structure OK — 7 pipeline stages + 3 dedup tiers present"

# ── Part 2b: behaviour (run the mechanism, do not grep it) ─────────────────
if [ "$skip_selftest" -eq 1 ]; then
    echo "PART: behaviour SKIPPED (--skip-selftest) — EVIDENCE NARROWED: the mechanism's own assertions did not run"
else
    if ! selftest_out="$(bash "$script" --mode selftest 2>&1)"; then
        echo "PART: behaviour FAIL — the review pass's own fixture self-test did not pass"
        printf '%s\n' "$selftest_out" | grep -E '^SELFTEST-FAIL|^VERDICT' | sed 's/^/   /'
        echo "FAIL ${GATE} — the classification/dedup/drafting logic is not proven by its own assertions"
        verdict FAIL
        exit 1
    fi
    summary="$(printf '%s\n' "$selftest_out" | grep -E '^SELFTEST: [0-9]+ assertion' | tail -1)"
    echo "PART: behaviour OK — ${summary:-self-test passed}"
fi

# ── Part 3: the live freshness decision ────────────────────────────────────
args=(--mode check --trigger "$trigger")
[ -n "$config" ] && args+=(--config "$config")
[ -n "$out_dir" ] && args+=(--out "$out_dir")
check_out="$(bash "$script" ${args[@]+"${args[@]}"} 2>&1)"
check_rc=$?
printf '%s\n' "$check_out" | sed 's/^/   /'

case "$check_rc" in
    0)
        echo "PART: freshness OK — trigger '${trigger}' is satisfied"
        echo "PASS ${GATE} — the §11.4.47 review pass exists, is complete, is behaviourally proven, and satisfies trigger '${trigger}'"
        verdict PASS
        exit 0
        ;;
    4)
        code="$(printf '%s\n' "$check_out" | sed -n 's/^SKIP-REASON-CODE: //p' | tail -1)"
        echo "PART: freshness SKIP — the review pass is not bound (reason code: ${code:-<none reported>})"
        echo "NEEDLE freshness: the pass reported its own missing prerequisites by NAME; this gate does not invent a project to fill them"
        if [ "$require_binding" -eq 1 ]; then
            echo "FAIL ${GATE} — --require-binding: a release seam treats 'no evidence' as blocking, and no Firebase review can run here"
            verdict FAIL
            exit 1
        fi
        echo "SKIP ${GATE} — feature_disabled_by_config: ${code:-firebase_review_not_bound} (this is NOT a pass; a release seam must treat it as no evidence)"
        echo "SKIP-REASON-CODE: ${code:-firebase_review_not_bound}"
        verdict SKIP
        exit 4
        ;;
    1)
        echo "FAIL ${GATE} — trigger '${trigger}' is not satisfied: the last review is stale or absent (§11.4.47 element 1)"
        verdict FAIL
        exit 1
        ;;
    *)
        echo "ERROR ${GATE} — the review pass reported a config error or a BLIND instrument (exit ${check_rc})"
        verdict ERROR
        exit 2
        ;;
esac
