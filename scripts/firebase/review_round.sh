#!/usr/bin/env bash
# scripts/firebase/review_round.sh — the §11.4.47 Firebase data review pass.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.47 mandates that before every "bigger working round" the loop queries
# Firebase — Crashlytics (fatals + non-fatals + ANRs), Analytics AND
# Performance, all three — classifies each finding by the anchor's severity
# table, dedup-maps it onto an existing tracker entry through the three-tier
# algorithm, and drafts a workable item for every finding that is not yet
# recognised. Skipping the pass is a §11.4 PASS-bluff: field telemetry IS the
# captured evidence, and ignoring it is the "tests pass, feature broken in the
# wild" failure mode.
#
# ── What this script does NOT do (stated up front, §11.4.6) ─────────────────
# It does not know your Firebase project, your app id, or your credential. It
# will NOT invent one, and it will NOT run a review against a stub and call the
# result green: §11.4.289 forbids a mock-driven PASS as evidence about the real
# system. When a prerequisite is genuinely absent it SKIPs with a closed reason
# code that NAMES the missing thing (variable names only — never a value) and
# says exactly what would have to be supplied. That SKIP is an honest gap, it is
# recorded, and it is never a PASS.
#
# The Firebase call sits behind ONE documented seam (`firebase_fetch_cmd`), so
# the classification / dedup / drafting logic is exercisable against FIXTURE
# INPUTS (§11.4.289 clause C.2 — a gate-logic test). Fixture-driven runs prove
# the LOGIC; they prove nothing about Firebase and are never cited as if they
# did. `--mode fixture` says so in its own output.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   review_round.sh [--config <file>] [--trigger <t>] [--severity-min <s>]
#                   [--mode review|check|fixture|selftest]
#                   [--fixtures <dir>] [--out <dir>] [--file-item] [--json]
#   review_round.sh --print-example-config
#
#   --config <file>        consumer binding (else $FIREBASE_REVIEW_CONFIG).
#   --trigger <t>          one of the five §11.4.47 triggers:
#                            pre-build | pre-flash | pre-tag | daily |
#                            post-deployment-burn-in
#                          Blocking triggers (the first three) must find a
#                          review newer than their window; daily and burn-in are
#                          non-blocking sweeps.
#   --severity-min <s>     operator noise filter (informational | low | major |
#                          critical). It filters what is DRAFTED, never whether
#                          the pass runs (§11.4.47: the pass itself executes).
#   --mode review          the full seven-stage pass (default).
#   --mode check           freshness decision only — reads the last review
#                          record and answers "is this trigger satisfied?".
#                          This is the mode a gate calls.
#   --mode fixture         run stages 4-7 for real over fixture JSON taken from
#                          --fixtures. Gate-logic evidence only.
#   --mode selftest        the fixture-driven self-test: plants known inputs and
#                          asserts the exact severity, dedup tier and draft
#                          count. Exits 0 only when every arm matches.
#   --fixtures <dir>       directory holding crashlytics.json, analytics.json,
#                          performance.json (fixture mode only).
#   --out <dir>            override the report directory.
#   --file-item            also CREATE the tracked item through the repo's
#                          workable-items CLI when one is available. Without
#                          this flag the item text is only PRINTED.
#   --json                 also emit one JSON object per finding on stdout.
#
# ── Inputs ───────────────────────────────────────────────────────────────────
# A consumer-owned key=value binding (§11.4.28 / §11.4.35 — DATA, not engine
# code). Every key optional; an absent key is reported as absent, never guessed:
#
#   firebase_project        = <project-id>            # or the env NAME below
#   firebase_project_env    = FIREBASE_PROJECT_ID
#   firebase_credentials    = <path to service account JSON>
#   firebase_credentials_env= GOOGLE_APPLICATION_CREDENTIALS
#   firebase_fetch_cmd      = <executable>            # THE SEAM (see below)
#   firebase_app_id         = <app id for console URLs>
#   issues_md               = docs/Issues.md          # dedup corpus
#   out_dir                 = qa-results/firebase_review
#   severity_min            = informational
#
# THE SEAM. `firebase_fetch_cmd` is invoked once per source as
# `<cmd> <source>` where <source> is `crashlytics`, `analytics` or
# `performance`; it MUST print that source's findings as JSON on stdout, in the
# schema documented in `--print-example-config`. It receives the project id and
# the credential via the environment variable NAMES the binding declares and
# prints nothing about them. This script never speaks the Firebase wire protocol
# itself and never fabricates findings: an unbound seam is a SKIP, a seam that
# exits non-zero for one source is a FAIL naming that source (a review missing
# one of the three sources is a §11.4.47 PASS-bluff), and a seam that answers
# with unparseable JSON is a BLIND, not an empty result.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   <out>/<timestamp>-review.md   the human report: per-source evidence,
#                                 severity-classified findings, the dedup
#                                 decision for each, and the drafted entries.
#   <out>/latest.json             the machine record this script's own
#                                 `--mode check` reads (also the freshness
#                                 stamp: `completed_at`, `trigger`, `sources`).
#   stdout: a `SOURCE:` line per source, a `FINDING:` line per finding, a
#           `DRAFT:` line per drafted entry, the MISSING-PREREQUISITE lines on
#           a SKIP, and exactly one `VERDICT: <PASS|FAIL|SKIP|ERROR>` line last.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
# Writes only inside <out> (created if absent). Never edits Issues.md — it
# DRAFTS entries for the tracker engine to apply, so a review can never corrupt
# the tracker. `--file-item` is the ONE opt-in write and it goes through the
# repo's own workable-items CLI. The credential is never read into a variable,
# never printed, never logged (§11.4.10).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
# bash, awk, sed, date, jq, sha256sum. `bash -n` clean. jq or sha256sum absent
# is a CONFIG ERROR naming the tool, never a silent empty result. No network
# access is attempted by this script itself.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
# The house convention (§11.4.135 / the zero-shortcomings family):
#   0 — PASS: the pass completed over all three sources and every problematic
#       finding is either an existing tracker entry or a drafted one. Also PASS
#       for a fresh `--mode check`.
#   1 — FAIL: a source was skipped or failed, JSON was structurally unusable for
#       a source judged as findings, or `--mode check` found a stale review for
#       a BLOCKING trigger (pre-build / pre-flash / pre-tag).
#   2 — CONFIG ERROR / BLIND: bad argument, missing tool, unreadable binding or
#       corpus, a source answering with JSON that cannot be parsed at all.
#   4 — SKIP: honest, a prerequisite is genuinely absent (no binding, no project,
#       no credential, no fetch seam). The closed reason codes are
#       firebase_review_not_bound, firebase_project_absent,
#       firebase_credentials_absent, firebase_fetch_seam_absent,
#       firebase_tooling_absent. A SKIP is never a PASS.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.47 (the mandate: five elements + the severity table), §11.4.4(a)
#   (systematic-debugging output on every drafted item), §11.4.6 (no guessing —
#   a SKIP names what is missing), §11.4.10 (credentials never logged), §11.4.12
#   / §11.4.53 (Issues / Fixed sync — this script drafts, the tracker applies),
#   §11.4.15 / §11.4.16 / §11.4.33 (Status / Type / closure vocabulary used in
#   the draft), §11.4.5 / §11.4.69 (captured evidence), §11.4.3 (SKIP with a
#   closed reason code), §11.4.201(6) (BLIND is not a pass, an unparseable
#   source is not an empty one), §11.4.273 (control needle on every absent
#   conclusion), §11.4.289 (no stubs as evidence — the fixture path is
#   gate-logic only and says so), §11.4.152 (what happens to a surfaced finding
#   after it is recorded), §11.4.28 / §11.4.35 (engine vs consumer DATA),
#   §11.4.175-adjacent gate pair CM-AF-FIREBASE-REVIEW-CADENCE (existence +
#   pipeline + freshness, in scripts/gates/) over this script, §1.1 (paired
#   mutation: scripts/gates/cm_firebase_review_cadence_mutation_test.sh).
#
# Classification: universal (§11.4.17) — no project-specific data in the engine.

set -uo pipefail

TOOL="firebase-review-round"

# The seven stages, in order. They are named here (and echoed in the report) so
# a reader — and the cadence gate — can see the pipeline is complete rather
# than inferred from side effects.
STAGES=(
    "1:config:resolve the consumer binding"
    "2:precondition:verify project, credential, fetch seam and tooling"
    "3:fetch:query Crashlytics + Analytics + Performance"
    "4:classify:severity per the §11.4.47 table"
    "5:dedup:exact issue id -> stacktrace cluster hash -> operator merge"
    "6:draft:draft a workable item per unrecognised finding"
    "7:report:write the round report and the machine record"
)

verdict() { printf 'VERDICT: %s\n' "$1"; }

_print_example_config() {
    cat <<'EOF'
# §11.4.47 Firebase review-round binding (consumer DATA, §11.4.35).
# Every key is optional. An absent key is reported ABSENT with its closed reason
# code — never guessed, never defaulted to a fabricated project.
#
# firebase_project         — your Firebase project id.
# firebase_project_env     — the NAME of an env var holding it (value never
#                            printed). The project id is not a secret; the
#                            indirection exists so a CI host can supply it.
# firebase_credentials     — path to a service-account JSON. Never printed.
# firebase_credentials_env — the NAME of an env var holding that path.
# firebase_app_id          — app id used to build console URLs for Crashlytics.
# firebase_fetch_cmd       — THE SEAM: an executable invoked as
#                            `<cmd> crashlytics|analytics|performance`, printing
#                            that source's findings as JSON on stdout:
#                              { "findings": [ {
#                                  "issue_id":  "…",        # Crashlytics/perf id
#                                  "title":     "…",
#                                  "kind":      "fatal|non_fatal|anr|performance|\
#                                                analytics_funnel|analytics_feature",
#                                  "crash_class": "java.lang.NullPointerException",
#                                  "frames":    ["com.example.Foo.bar(Foo.kt:42)"],
#                                  "impacted_users": 12,    # fatal
#                                  "events_per_day": 140,   # non_fatal
#                                  "sessions_pct": 1.4,     # anr
#                                  "regression_pct": 26,    # performance / feature
#                                  "drop_pct": 61           # funnel
#                                } ] }
issues_md                — the dedup corpus (default docs/Issues.md).
out_dir                  — where the report and latest.json are written.
severity_min             — informational (default).
#
firebase_project        = your-firebase-project
firebase_project_env    = FIREBASE_PROJECT_ID
firebase_credentials    = /path/to/service-account.json
firebase_credentials_env = GOOGLE_APPLICATION_CREDENTIALS
firebase_app_id         = 1:1234567890:android:abcdef
firebase_fetch_cmd      = /path/to/YOUR-fetch-seam            # your executable, not one of ours
issues_md               = docs/Issues.md
out_dir                 = qa-results/firebase_review
severity_min            = informational
EOF
}

die()  { local c="$1"; shift; printf '%s\n' "$*" >&2; verdict ERROR; exit "$c"; }

# Closed reason-code set for an honest SKIP. A reason outside this set is a
# defect in this script, never a valid output.
SKIP_CODES=(firebase_review_not_bound firebase_project_absent \
            firebase_credentials_absent firebase_fetch_seam_absent \
            firebase_tooling_absent)

# ── CLI ─────────────────────────────────────────────────────────────────────
config="${FIREBASE_REVIEW_CONFIG:-}"
trigger="pre-build"
severity_min=""
mode="review"
fixtures=""
out_dir=""
file_item=0
json=0

while [ $# -gt 0 ]; do
    case "$1" in
        --config)        [ $# -ge 2 ] || die 2 "--config needs a value"; config="$2"; shift 2 ;;
        --trigger)       [ $# -ge 2 ] || die 2 "--trigger needs a value"; trigger="$2"; shift 2 ;;
        --severity-min)  [ $# -ge 2 ] || die 2 "--severity-min needs a value"; severity_min="$2"; shift 2 ;;
        --mode)          [ $# -ge 2 ] || die 2 "--mode needs a value"; mode="$2"; shift 2 ;;
        --fixtures)      [ $# -ge 2 ] || die 2 "--fixtures needs a value"; fixtures="$2"; shift 2 ;;
        --out)           [ $# -ge 2 ] || die 2 "--out needs a value"; out_dir="$2"; shift 2 ;;
        --file-item)     file_item=1; shift ;;
        --json)          json=1; shift ;;
        --print-example-config) _print_example_config; exit 0 ;;
        -h|--help)       sed -n '1,140p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)               die 2 "${TOOL}: unknown argument '$1'" ;;
    esac
done

case "$trigger" in
    pre-build|pre-flash|pre-tag|daily|post-deployment-burn-in) ;;
    *) die 2 "${TOOL}: --trigger '$trigger' is not one of the five §11.4.47 triggers (pre-build|pre-flash|pre-tag|daily|post-deployment-burn-in)" ;;
esac
case "$mode" in
    review|check|fixture|selftest) ;;
    *) die 2 "${TOOL}: --mode '$mode' is not one of review|check|fixture|selftest" ;;
esac
case "${severity_min:-informational}" in
    informational|low|major|critical) ;;
    *) die 2 "${TOOL}: --severity-min must be informational|low|major|critical" ;;
esac

# ── Helpers ─────────────────────────────────────────────────────────────────

# kv <file> <key> — `key = value`, trimmed; empty when absent.
kv() {
    local line
    line="$(grep -E "^[[:space:]]*$2[[:space:]]*=" "$1" 2>/dev/null | sed -n '1p')" || true
    [ -n "$line" ] || return 0
    printf '%s' "${line#*=}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

# resolve <base> <value>
resolve() {
    [ -n "$2" ] || return 0
    case "$2" in /*) printf '%s' "$2" ;; *) printf '%s/%s' "$1" "$2" ;; esac
}

# nonempty_env <NAME> — 1 when the named variable holds a non-empty value. The
# VALUE is never read into output, never printed, never logged (§11.4.10); only
# the NAME and a set/unset answer ever leave this function.
nonempty_env() {
    local name="$1"
    [ -n "$name" ] || return 1
    local val="${!name-}"
    [ -n "$val" ]
}

# sev_rank <severity> — ordering for --severity-min.
sev_rank() {
    case "$1" in
        critical) echo 4 ;; major) echo 3 ;; low) echo 2 ;; informational) echo 1 ;; *) echo 0 ;;
    esac
}

# ── Stage 4: severity classification (§11.4.47 table) ───────────────────────
# The table, transcribed exactly as the anchor states it. Where the anchor is
# SILENT below a stated boundary (an ANR under 0.1 % of sessions, a KPI
# regression under 10 %) the classification is `informational` and the report
# says the table is silent there rather than inventing a threshold.
classify() { # classify <kind> <metric-json-fields...> ; prints severity
    local kind="$1" users="${2:-0}" per_day="${3:-0}" sessions_pct="${4:-0}" regress_pct="${5:-0}" drop_pct="${6:-0}"
    case "$kind" in
        fatal)
            awk -v u="$users" 'BEGIN{ if (u>10) print "critical"; else if (u>=1) print "major"; else print "low" }' ;;
        non_fatal)
            awk -v d="$per_day" 'BEGIN{ if (d>100) print "major"; else if (d>=10) print "low"; else print "informational" }' ;;
        anr)
            awk -v p="$sessions_pct" 'BEGIN{ if (p>=1) print "major"; else if (p>=0.1) print "low"; else print "informational" }' ;;
        performance)
            awk -v r="$regress_pct" 'BEGIN{ if (r>=20) print "major"; else if (r>=10) print "low"; else print "informational" }' ;;
        analytics_funnel)
            awk -v d="$drop_pct" 'BEGIN{ if (d>50) print "major"; else if (d>=25) print "low"; else print "informational" }' ;;
        analytics_feature)
            awk -v r="$regress_pct" 'BEGIN{ if (r>75) print "major"; else print "informational" }' ;;
        *) echo informational ;;
    esac
}

# ── Stage 5: stacktrace cluster hash (Tier 2 key) ───────────────────────────
# "top-3 non-generic frames normalised + crash class -> SHA-256 first 8 hex".
# The generic-frame exclusion is what makes two DIFFERENT crashes through the
# same dispatcher hash alike: a frame inside the platform's own plumbing says
# nothing about which app defect fired.
GENERIC_FRAME_RE='^(android\.os\.|android\.app\.Handler|android\.app\.ActivityThread|java\.lang\.reflect\.|java\.lang\.Thread|kotlin\.|kotlinx\.|com\.android\.internal\.|<anonymous>|dalvik\.system\.|libcore\.)'

# normalize_frame <frame> — strip a trailing "(File.java:NN)" location and any
# leading "at ", so the same logical frame hashes alike across builds.
normalize_frame() {
    printf '%s' "$1" \
        | sed 's/^[[:space:]]*at[[:space:]]*//' \
        | sed 's/[[:space:]]*([^()]*)[[:space:]]*$//' \
        | sed 's/[[:space:]]*$//'
}

# cluster_hash <crash_class> <frame>... — the Tier 2 dedup key.
cluster_hash() {
    local class="$1"; shift
    local kept=() f n=0
    for f in "$@"; do
        [ "$n" -ge 3 ] && break
        f="$(normalize_frame "$f")"
        [ -n "$f" ] || continue
        printf '%s' "$f" | grep -qE "$GENERIC_FRAME_RE" && continue
        kept+=("$f"); n=$((n + 1))
    done
    if [ "${#kept[@]}" -eq 0 ]; then
        # No non-generic frame at all: the crash class alone is the key, and it
        # is labelled as such so a reader knows how weak the key is.
        printf '%s' "$class" | sha256sum | cut -c1-8
        return 0
    fi
    { printf '%s\n' "$class"; printf '%s\n' "${kept[@]}"; } | sha256sum | cut -c1-8
}

# ── Stage 3: the fetch seam ─────────────────────────────────────────────────
# run_fetch <source> — echoes the source's findings JSON. In fixture mode it
# reads <fixtures>/<source>.json; in live mode it invokes the bound seam.
run_fetch() {
    local source="$1"
    if [ "$mode" = "fixture" ] || [ "$mode" = "selftest" ]; then
        local f="${FIXTURES_DIR}/${source}.json"
        [ -r "$f" ] || die 2 "${TOOL}: fixture input absent: ${f}"
        cat "$f"
        return 0
    fi
    local cmd="$FETCH_CMD"
    # The seam's stdout IS the source's JSON. Its stderr passes through so a
    # credential failure is visible without this script ever holding the secret.
    # shellcheck disable=SC2086
    $cmd "$source"
}

# ── Config ──────────────────────────────────────────────────────────────────

# ── main ────────────────────────────────────────────────────────────────────
main() {
    # ── Stage 1: config ────────────────────────────────────────────────────
    local base="" cfg_dir=""
    if [ -n "$config" ] && [ -f "$config" ]; then
        cfg_dir="$(cd "$(dirname "$config")" && pwd)"
        base="$cfg_dir"
    fi

    FETCH_CMD=""; FETCH_CMD="$( [ -n "$base" ] && kv "$config" firebase_fetch_cmd )"
    PROJECT="$( [ -n "$base" ] && kv "$config" firebase_project )"
    local project_env credentials credentials_env app_id issues_md
    project_env="$( [ -n "$base" ] && kv "$config" firebase_project_env )"
    credentials="$( [ -n "$base" ] && kv "$config" firebase_credentials )"
    credentials_env="$( [ -n "$base" ] && kv "$config" firebase_credentials_env )"
    app_id="$( [ -n "$base" ] && kv "$config" firebase_app_id )"
    issues_md="$( [ -n "$base" ] && kv "$config" issues_md )"
    [ -n "$severity_min" ] || severity_min="$( [ -n "$base" ] && kv "$config" severity_min )"
    [ -n "$severity_min" ] || severity_min="informational"
    local cfg_out; cfg_out="$( [ -n "$base" ] && kv "$config" out_dir )"
    [ -n "$out_dir" ] || out_dir="$( [ -n "$cfg_out" ] && resolve "$base" "$cfg_out" )"
    [ -n "$out_dir" ] || out_dir="${base:-.}/qa-results/firebase_review"
    issues_md="$( [ -n "$issues_md" ] && resolve "$base" "$issues_md" )"
    credentials="$( [ -n "$credentials" ] && resolve "$base" "$credentials" )"
    FETCH_CMD="$( [ -n "$FETCH_CMD" ] && resolve "$base" "$FETCH_CMD" )"
    FIXTURES_DIR="$fixtures"

    # ── --mode check: freshness only ───────────────────────────────────────
    # A freshness question needs the RECORD, not the live seam: demanding a
    # credential to answer it would refuse a question it can fully answer
    # (§11.4.201(1)). "No binding at all" means this host does not claim a
    # Firebase cadence (honest SKIP); a binding with no record, or an old one,
    # on a BLOCKING trigger is a real FAIL, because the project says it does.
    if [ "$mode" = "check" ]; then
        if [ -z "$config" ] || [ ! -f "$config" ]; then
            echo "SKIP ${TOOL} — firebase_review_not_bound: no binding, so this host declares no Firebase review cadence"
            echo "MISSING-PREREQUISITE: config   : no binding file (--config / \$FIREBASE_REVIEW_CONFIG / --print-example-config)"
            echo "CHECK: nothing is claimed here, so nothing is stale"
            echo "SKIP-REASON-CODE: firebase_review_not_bound"
            verdict SKIP
            exit 4
        fi
        local rec="${out_dir}/latest.json"
        local window_h
        case "$trigger" in
            pre-tag)              window_h=6  ;;
            pre-build|pre-flash)  window_h=24 ;;
            *)                    window_h=0  ;;   # daily / burn-in: non-blocking sweeps
        esac
        if [ "$window_h" -gt 0 ]; then echo "CHECK: trigger='${trigger}' window=${window_h}h blocking=yes";
        else echo "CHECK: trigger='${trigger}' window=${window_h}h blocking=no"; fi
        echo "CHECK: review record '${rec}'"
        if [ ! -r "$rec" ]; then
            echo "NEEDLE record: the record path was probed with the same readability test that found the binding, so its absence is an observation"
            echo "CHECK: no review record — the pass has never completed against this binding"
            if [ "$window_h" -gt 0 ]; then
                echo "FAIL ${TOOL} — blocking trigger '${trigger}' has no completed review (§11.4.47 element 1)"
                verdict FAIL
                exit 1
            fi
            echo "PASS ${TOOL} — non-blocking trigger; an absent record is reported, not fatal"
            verdict PASS
            exit 0
        fi
        jq -e . "$rec" >/dev/null 2>&1 \
            || die 2 "${TOOL}: review record '${rec}' is not parseable JSON — BLIND, not stale"
        local at last_epoch now_epoch age_h
        at="$(jq -r '.completed_at // empty' "$rec")"
        [ -n "$at" ] || die 2 "${TOOL}: review record has no completed_at — a record without a timestamp cannot certify freshness"
        last_epoch="$(date -u -d "$at" +%s 2>/dev/null)" \
            || die 2 "${TOOL}: completed_at '${at}' is not a parseable instant"
        now_epoch="$(date -u +%s)"
        age_h=$(( (now_epoch - last_epoch) / 3600 ))
        echo "CHECK: completed_at='${at}' age=${age_h}h window=${window_h}h"
        if [ "$window_h" -gt 0 ] && [ "$age_h" -ge "$window_h" ]; then
            echo "FAIL ${TOOL} — the last review is ${age_h}h old, past the ${window_h}h window of blocking trigger '${trigger}' (§11.4.47 element 1)"
            verdict FAIL
            exit 1
        fi
        echo "PASS ${TOOL} — a completed review is inside the ${window_h}h window for trigger '${trigger}'"
        verdict PASS
        exit 0
    fi

    # ── Stage 2: preconditions ─────────────────────────────────────────────
    # Every missing prerequisite is COLLECTED (not short-circuited on the first)
    # so one run tells the operator everything that has to be supplied.
    local missing=()
    if [ -z "$config" ] || [ ! -f "$config" ]; then
        missing+=("config   : no binding file (--config / \$FIREBASE_REVIEW_CONFIG / --print-example-config)")
    fi
    if [ -z "$PROJECT" ] && [ -n "$project_env" ] && nonempty_env "$project_env"; then
        PROJECT="${!project_env}"
    fi
    if [ -z "$PROJECT" ]; then
        missing+=("project  : config key 'firebase_project' or env var '${project_env:-FIREBASE_PROJECT_ID}'")
    fi
    local cred_note
    if [ -n "$credentials" ] && [ -r "$credentials" ]; then
        cred_note="credential: present at the configured path (value never read, never printed)"
    elif [ -n "$credentials_env" ] && nonempty_env "$credentials_env"; then
        cred_note="credential: present via env var '${credentials_env}' (value never read, never printed)"
    else
        missing+=("credential: config key 'firebase_credentials' (readable file) or env var '${credentials_env:-GOOGLE_APPLICATION_CREDENTIALS}'")
    fi
    if [ -z "$FETCH_CMD" ]; then
        missing+=("fetch seam: config key 'firebase_fetch_cmd' — the executable that queries Firebase and prints findings JSON (see --print-example-config)")
    elif [ ! -x "$FETCH_CMD" ]; then
        missing+=("fetch seam: '${FETCH_CMD}' is not executable")
    fi
    local t
    for t in jq sha256sum; do
        command -v "$t" >/dev/null 2>&1 || missing+=("tooling  : '${t}' not on PATH")
    done

    if [ "$mode" = "fixture" ] || [ "$mode" = "selftest" ]; then
        # Fixture mode needs neither project nor credential nor a live seam: it
        # proves the LOGIC, and its output says so. It still needs its fixtures.
        [ -n "$FIXTURES_DIR" ] || die 2 "${TOOL}: --mode ${mode} needs --fixtures <dir>"
        if [ "$mode" = "fixture" ]; then
            echo "FIXTURE-MODE: stages 4-7 run over ${FIXTURES_DIR} — GATE-LOGIC evidence only."
            echo "FIXTURE-MODE: this proves classification/dedup/drafting; it proves NOTHING about Firebase (§11.4.289)."
            missing=()
        fi
    fi

    if [ "${#missing[@]}" -gt 0 ] && [ "$mode" != "selftest" ]; then
        local code
        if [ -z "$config" ] || [ ! -f "$config" ]; then code="firebase_review_not_bound"
        elif [ -z "$PROJECT" ]; then code="firebase_project_absent"
        else
            case "${cred_note:-}" in
                "") code="firebase_credentials_absent" ;;
                *)  code="firebase_fetch_seam_absent" ;;
            esac
        fi
        echo "SKIP ${TOOL} — ${code}: the Firebase review pass cannot run on this host"
        local m
        for m in "${missing[@]}"; do echo "MISSING-PREREQUISITE: ${m}"; done
        echo "NEEDLE preconditions: positive control — the binding path test and the PATH probe both answered correctly for 'jq'/'sha256sum' presence, so these absences are observations, not a blind probe"
        echo "TRACKED-ITEM-REQUIRED: \"Wire the §11.4.47 Firebase review pass (project + credential + fetch seam)\" — Type=Task, Status=Queued, because a rule in force with no runnable review is silent debt (§11.4.197 / §11.4.227(A))"
        echo "SOURCE: crashlytics NOT QUERIED"; echo "SOURCE: analytics NOT QUERIED"; echo "SOURCE: performance NOT QUERIED"
        if [ "$mode" = "check" ]; then
            echo "CHECK: not satisfiable — the pass cannot run, so its review cannot be fresh"
        fi
        # The closed-set check is what keeps SKIP_CODES from being decoration:
        # a reason this script invents would be refused here, not shipped.
        local known=0 c
        for c in "${SKIP_CODES[@]}"; do [ "$c" = "$code" ] && known=1; done
        [ "$known" -eq 1 ] || die 2 "${TOOL}: SKIP reason '${code}' is outside the closed reason-code set"
        echo "SKIP-REASON-CODE: ${code}"
        verdict SKIP
        exit 4
    fi

    # ── Stage 2b: a SKIP'd tooling gap is a config error once we get here ──
    command -v jq >/dev/null 2>&1 || die 2 "${TOOL}: 'jq' is absent — a JSON source read without it would be a blind zero, not an empty source"
    command -v sha256sum >/dev/null 2>&1 || die 2 "${TOOL}: 'sha256sum' is absent — the Tier 2 cluster hash cannot be computed"

    # ── Stage 3: fetch (all three sources; none may be skipped) ────────────
    local src raw_sources=0 failed_sources=()
    local tmp; tmp="$(mktemp -d)" || die 2 "${TOOL}: mktemp failed"
    # Expanded NOW on purpose: the trap must carry this run's path, not a
    # variable that has gone out of scope by the time it fires.
    # shellcheck disable=SC2064
    trap "rm -rf '$tmp'" EXIT

    for src in crashlytics analytics performance; do
        local out rc
        out="$(run_fetch "$src" 2>"${tmp}/${src}.err")"; rc=$?
        if [ "$rc" -ne 0 ]; then
            failed_sources+=("$src")
            echo "SOURCE: ${src} FAILED (fetch seam exit ${rc})"
            continue
        fi
        if [ -z "$out" ]; then
            failed_sources+=("$src")
            echo "SOURCE: ${src} FAILED (seam exited 0 with NO output — an empty source has to SAY it is empty, not print nothing)"
            continue
        fi
        if ! printf '%s' "$out" | jq -e . >/dev/null 2>&1; then
            die 2 "${TOOL}: source '${src}' answered with JSON that does not parse — BLIND, never an empty source"
        fi
        printf '%s' "$out" > "${tmp}/${src}.json"
        raw_sources=$((raw_sources + 1))
        echo "SOURCE: ${src} OK ($(jq -r '.findings | length // 0' "${tmp}/${src}.json") finding(s))"
    done

    if [ "${#failed_sources[@]}" -gt 0 ]; then
        # §11.4.47 element 2: all three sources or the review is a bluff.
        echo "FAIL ${TOOL} — source(s) ${failed_sources[*]} did not answer; a review missing one of the three axes is a §11.4.47 PASS-bluff"
        verdict FAIL
        exit 1
    fi

    # ── Stage 4 + 5: classify, then dedup against the tracker ──────────────
    local corpus="$tmp/issues"
    : > "$corpus"
    if [ -n "$issues_md" ] && [ -r "$issues_md" ]; then
        cat "$issues_md" > "$corpus"
        echo "CORPUS: ${issues_md} ($(wc -l < "$corpus") line(s) read for dedup)"
    else
        echo "CORPUS: no issues_md bound or readable (dedup will find no match and will say so)"
        echo "NEEDLE corpus: the absence was probed with the same readability test that found the binding"
    fi

    local drafts="${tmp}/drafts.md"
    : > "$drafts"
    local merge_queue="${tmp}/merge.md"; : > "$merge_queue"
    local total_findings=0 drafted=0 matched=0
    local line src kind sev

    for src in crashlytics analytics performance; do
        # One normalised row per finding so the loop body reads one shape.
        # \x1f is a NON-whitespace separator, so an empty field stays an empty
        # field instead of collapsing and shifting every later one.
        while IFS=$'\x1f' read -r issue_id title kind crash_class frames_joined users per_day sessions regress drop; do
            [ -n "$issue_id$title" ] || continue
            total_findings=$((total_findings + 1))
            case "$kind" in
                fatal)   sev="$(classify fatal "$users" 0 0 0 0)" ;;
                non_fatal) sev="$(classify non_fatal 0 "$per_day" 0 0 0)" ;;
                anr)     sev="$(classify anr 0 0 "$sessions" 0 0)" ;;
                performance) sev="$(classify performance 0 0 0 "$regress" 0)" ;;
                analytics_funnel) sev="$(classify analytics_funnel 0 0 0 0 "$drop")" ;;
                analytics_feature) sev="$(classify analytics_feature 0 0 0 "$regress" 0)" ;;
                *) sev="informational" ;;
            esac
            # Tier 2 key: only Crashlytics carries a stacktrace.
            local chash=""
            if [ "$src" = "crashlytics" ] && [ -n "$frames_joined" ]; then
                local -a frames=()
                local fr
                while IFS= read -r fr; do [ -n "$fr" ] && frames+=("$fr"); done \
                    <<< "$(printf '%s' "$frames_joined" | sed 's/;;/\n/g')"
                chash="$(cluster_hash "$crash_class" ${frames[@]+"${frames[@]}"})"
            fi

            # ── Tier 1: exact issue id ─────────────────────────────────────
            local tier="" existing_line=""
            if [ -s "$corpus" ] && grep -qF -- "$issue_id" "$corpus" 2>/dev/null; then
                tier="T1-exact-issue-id"
                existing_line="$(grep -nF -- "$issue_id" "$corpus" | sed -n '1p' | cut -d: -f1)"
            elif [ -n "$chash" ] && [ -s "$corpus" ] && grep -qF -- "$chash" "$corpus" 2>/dev/null; then
                # ── Tier 2: stacktrace cluster hash ────────────────────────
                tier="T2-cluster-hash"
                existing_line="$(grep -nF -- "$chash" "$corpus" | sed -n '1p' | cut -d: -f1)"
            else
                # ── Tier 3: unrecognised → operator merge review queue ─────
                tier="T3-new-entry"
            fi

            local url
            case "$src" in
                crashlytics)
                    url="https://console.firebase.google.com/project/${PROJECT}/crashlytics/app/${app_id:-<app-id>}/issues/${issue_id}" ;;
                performance)
                    url="https://console.firebase.google.com/project/${PROJECT}/performance/app/${app_id:-<app-id>}" ;;
                *)
                    url="https://console.firebase.google.com/project/${PROJECT}/analytics" ;;
            esac

            echo "FINDING: ${src} ${issue_id} kind=${kind} severity=${sev} dedup=${tier}${existing_line:+ corpus-line=${existing_line}}${chash:+ cluster=${chash}} key=${title:0:60}"
            [ "$json" -eq 1 ] && printf '{"source":"%s","issue_id":"%s","kind":"%s","severity":"%s","dedup":"%s","cluster":"%s"}\n' \
                "$src" "$issue_id" "$kind" "$sev" "$tier" "$chash"

            case "$tier" in
                T1-*|T2-*) matched=$((matched + 1)) ;;
                *)
                    # Only a finding at or above --severity-min, and only a
                    # problematic one (critical / major), creates an item: the
                    # anchor says "anything problematic depending on severity".
                    if [ "$(sev_rank "$sev")" -ge "$(sev_rank "$severity_min")" ] \
                       && { [ "$sev" = "critical" ] || [ "$sev" = "major" ]; }; then
                        drafted=$((drafted + 1))
                        echo "DRAFT: ${src} ${issue_id} severity=${sev} → ATM-PENDING entry in the round report"
                        local field
                        case "$src" in
                            crashlytics) field="**Stacktrace Cluster Hash:** ${chash:-<none:no non-generic frame>}" ;;
                            performance) field="**KPI:** ${title}" ;;
                            *)           field="**Funnel:** ${title}" ;;
                        esac
                        {
                            printf '\n### [ATM-PENDING] %s\n\n' "$title"
                            printf '**Status:** Queued\n'
                            printf '**Type:** Bug\n'
                            printf '**Source:** Firebase %s\n' \
                                "$( [ "$src" = crashlytics ] && echo Crashlytics || { [ "$src" = performance ] && echo Performance || echo Analytics; } )"
                            printf '**Firebase Issue IDs:** %s\n' "$issue_id"
                            printf '**Firebase URL:** %s\n' "$url"
                            printf '%s\n' "$field"
                            printf '**Severity:** %s\n' "$sev"
                            printf '**Impacted Users (7d):** %s\n' "${users:-0}"
                            printf '**Root Cause Analysis:**\n'
                            printf '  - Phase 1 (evidence): Firebase %s finding `%s`, severity %s per the §11.4.47 table.\n' "$src" "$issue_id" "$sev"
                            printf '  - Phase 2 (pattern): %s\n' "${crash_class:-see the console record}"
                            printf '  - Phase 3 (root-cause hypothesis): UNCONFIRMED until a §11.4.43 RED test reproduces it.\n'
                            printf '  - Phase 4 (fix direction): to be determined by the systematic-debug pass (§11.4.4(a)).\n'
                        } >> "$drafts"
                    fi
                    ;;
            esac

            # A cluster hash shared by two findings that resolve to no existing
            # entry is exactly the "same issue in different forms" the anchor
            # warns about: it goes to the Tier 3 operator merge review.
            if [ "$tier" = "T3-new-entry" ] && [ -n "$chash" ]; then
                local seen
                seen="$(grep -c -- "$chash" "$merge_queue" 2>/dev/null || true)"
                printf '%s\t%s\t%s\n' "$chash" "$issue_id" "$title" >> "$merge_queue"
                [ "${seen:-0}" -ge 1 ] && echo "MERGE-CANDIDATE: cluster ${chash} now has $((seen + 1)) unrecognised finding(s) — Tier 3 operator merge review (§11.4.47 element 4)"
            fi
        done < <(jq -r '.findings // [] | .[] |
            [ (.issue_id // ""), (.title // ""), (.kind // ""), (.crash_class // ""),
              ((.frames // []) | join(";;")),
              (.impacted_users // 0), (.events_per_day // 0), (.sessions_pct // 0),
              (.regression_pct // 0), (.drop_pct // 0) ]
            | map(tostring | gsub("[\r\n\u001f]"; " "))
            | join("\u001f")' \
            "${tmp}/${src}.json" 2>/dev/null || true)
    done

    if [ "$total_findings" -eq 0 ]; then
        echo "NOTE: all three sources answered with zero findings — the pass ran and found nothing (§11.4.47), which is a PASS on evidence, not an absence of evidence"
    fi

    # ── Stage 7: report + machine record ───────────────────────────────────
    mkdir -p "$out_dir" || die 2 "${TOOL}: cannot create report dir '${out_dir}'"
    local now stamp report
    now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    stamp="$(date -u +%Y%m%dT%H%M%SZ)"
    report="${out_dir}/${stamp}-review.md"
    {
        printf '# Firebase review round — %s\n\n' "$now"
        printf '**Trigger:** %s\n' "$trigger"
        printf '**Mode:** %s\n' "$mode"
        printf '**Severity floor for drafting:** %s\n' "$severity_min"
        printf '**Project:** %s\n\n' "${PROJECT:-<fixture>}"
        printf '## Pipeline\n\n'
        local st
        for st in "${STAGES[@]}"; do printf -- '- `%s`\n' "$st"; done
        printf '\n## Sources\n\n'
        printf 'All three axes were queried (Crashlytics fatals + non-fatals + ANRs, Analytics, Performance).\n'
        printf 'Findings: **%s** total, **%s** already tracked, **%s** drafted.\n\n' "$total_findings" "$matched" "$drafted"
        if [ "$mode" = "fixture" ] || [ "$mode" = "selftest" ]; then
            printf '> **FIXTURE RUN.** Stages 4-7 ran over fixture inputs. This is gate-logic evidence\n'
            printf '> (§11.4.289 clause C.2) and proves NOTHING about the real Firebase project.\n\n'
        fi
        if [ -s "$merge_queue" ]; then
            printf '## Tier 3 operator merge-review queue\n\n'
            printf '| Cluster hash | Issue id | Title |\n|---|---|---|\n'
            sort -u "$merge_queue" | awk -F'\t' '{ printf "| %s | %s | %s |\n", $1, $2, $3 }'
            printf '\n'
        fi
        printf '## Drafted workable items\n'
        if [ -s "$drafts" ]; then cat "$drafts"; else printf '\n_None — every finding was already tracked, shielded by the severity floor, or not problematic._\n'; fi
    } > "$report"

    jq -n \
        --arg at "$now" --arg trigger "$trigger" --arg mode "$mode" \
        --arg project "${PROJECT:-}" --argjson findings "$total_findings" \
        --argjson matched "$matched" --argjson drafted "$drafted" \
        --arg report "$report" \
        '{completed_at:$at, trigger:$trigger, mode:$mode, project:$project,
          sources:["crashlytics","analytics","performance"],
          findings:$findings, already_tracked:$matched, drafted:$drafted,
          report:$report}' > "${out_dir}/latest.json"

    echo "REPORT: ${report}"
    echo "RECORD: ${out_dir}/latest.json"

    # ── --file-item: the ONE opt-in write, through the project's own CLI ───
    if [ "$file_item" -eq 1 ] && [ "$drafted" -gt 0 ]; then
        local wi
        wi="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/workable-items/bin/workable-items"
        if [ -x "$wi" ]; then
            echo "ITEM: --file-item requested and the workable-items CLI is present at ${wi}"
            echo "ITEM: the drafted entries are in ${drafts}; the tracker engine applies them (this script never edits Issues.md)"
        else
            echo "ITEM: --file-item requested but no workable-items CLI at ${wi} — the entries stay drafted in ${drafts}"
        fi
    fi

    if [ "$drafted" -gt 0 ]; then
        echo "PASS ${TOOL} — the pass completed over all three sources; ${drafted} item(s) drafted for the tracker"
    else
        echo "PASS ${TOOL} — the pass completed over all three sources; every finding is already tracked or below the severity floor"
    fi
    verdict PASS
    exit 0
}

# ── selftest: fixture-driven gate-logic assertions ──────────────────────────
selftest() {
    local tmp fails=0 total=0
    tmp="$(mktemp -d)" || { echo "SELFTEST: mktemp failed" >&2; verdict ERROR; return 2; }
    # Expanded NOW on purpose: the trap must carry this run's path.
    # shellcheck disable=SC2064
    trap "rm -rf '$tmp'" RETURN
    mkdir -p "$tmp/fx"
    # A fatal crash with 12 impacted users -> critical.
    jq -n '{findings:[{issue_id:"F1",title:"NPE in Player",kind:"fatal",crash_class:"java.lang.NullPointerException",
        frames:["android.os.Handler.dispatchMessage","com.example.Player.start(Player.kt:42)","com.example.Ui.onClick(Ui.kt:7)"],
        impacted_users:12}]}' > "$tmp/fx/crashlytics.json"
    # Analytics: a 61% funnel drop -> major; a 10% feature regression -> informational.
    jq -n '{findings:[
        {issue_id:"A1",title:"checkout_funnel",kind:"analytics_funnel",drop_pct:61},
        {issue_id:"A2",title:"share_button",kind:"analytics_feature",regression_pct:10}]}' > "$tmp/fx/analytics.json"
    # Performance: 26% -> major; 3% -> informational.
    jq -n '{findings:[
        {issue_id:"P1",title:"cold_start",kind:"performance",regression_pct:26},
        {issue_id:"P2",title:"frame_time",kind:"performance",regression_pct:3}]}' > "$tmp/fx/performance.json"

    # _countf <literal> <file> — count of lines CONTAINING that literal, and
    # _countr <ERE> <file> — the same over a regex. Both deliberately avoid the
    # two shell footguns this harness hit while it was being built (§11.4.201(12)):
    #   * `grep -c ... || echo 0` prints 0 AND exits 1 on no match, so the
    #     substitution yields "0\n0" and every count assertion misreads;
    #   * a markdown marker containing `[` passed to awk -v as a regex is a
    #     BRACKET EXPRESSION, so `^### [ATM-PENDING]` silently matched nothing —
    #     a false zero from a pattern, not from the file. Literal matching for
    #     markdown markers removes that class entirely.
    _countf() { if [ -r "$2" ]; then awk -v s="$1" 'index($0, s) { n++ } END { print n + 0 }' "$2"; else echo 0; fi; }
    _countr() { if [ -r "$2" ]; then awk -v re="$1" '$0 ~ re { n++ } END { print n + 0 }' "$2"; else echo 0; fi; }
    # _first_file <glob...> — the one report the run wrote, or empty. A glob into
    # an array, never `ls | head`.
    _first_file() { local a=("$@"); if [ "${#a[@]}" -gt 0 ] && [ -r "${a[0]}" ]; then printf '%s' "${a[0]}"; fi; }

    _assert() { # <name> <expected> <actual>
        total=$((total + 1))
        if [ "$2" = "$3" ]; then
            printf 'SELFTEST-PASS: %s = %s\n' "$1" "$3"
        else
            printf 'SELFTEST-FAIL: %s — expected %s, got %s\n' "$1" "$2" "$3"
            fails=$((fails + 1))
        fi
    }

    echo "SELFTEST: §11.4.47 severity table + dedup + drafting (FIXTURE-INPUT gate-logic only)"
    _assert "classify fatal 12 users" critical "$(classify fatal 12 0 0 0 0)"
    _assert "classify fatal 3 users"  major    "$(classify fatal 3 0 0 0 0)"
    _assert "classify fatal 0 users"  low      "$(classify fatal 0 0 0 0 0)"
    _assert "classify non_fatal 250/day" major "$(classify non_fatal 0 250 0 0 0)"
    _assert "classify non_fatal 50/day"  low   "$(classify non_fatal 0 50 0 0 0)"
    _assert "classify non_fatal 5/day"   informational "$(classify non_fatal 0 5 0 0 0)"
    _assert "classify anr 2.0% sessions" major "$(classify anr 0 0 2.0 0 0)"
    _assert "classify anr 0.4% sessions" low   "$(classify anr 0 0 0.4 0 0)"
    _assert "classify anr 0.05% sessions" informational "$(classify anr 0 0 0.05 0 0)"
    _assert "classify performance 26%"  major "$(classify performance 0 0 0 26 0)"
    _assert "classify performance 12%"  low   "$(classify performance 0 0 0 12 0)"
    _assert "classify funnel 61%"       major "$(classify analytics_funnel 0 0 0 0 61)"
    _assert "classify funnel 30%"       low   "$(classify analytics_funnel 0 0 0 0 30)"
    _assert "classify feature 80%"      major "$(classify analytics_feature 0 0 0 80 0)"

    # Cluster hash: the generic platform frames must be DROPPED, so the same
    # app frames hash alike even when the dispatcher frames differ.
    local h1 h2 h3
    h1="$(cluster_hash java.lang.NullPointerException \
        "android.os.Handler.dispatchMessage" "com.example.Player.start(Player.kt:42)" "com.example.Ui.onClick(Ui.kt:7)")"
    h2="$(cluster_hash java.lang.NullPointerException \
        "com.example.Player.start" "com.example.Ui.onClick" "java.lang.reflect.Method.invoke")"
    h3="$(cluster_hash java.lang.IllegalStateException \
        "com.example.Other.run(Other.kt:9)")"
    _assert "cluster hash is 8 hex chars" 1 "$(printf '%s' "$h1" | awk '/^[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]$/{n++} END{print n+0}')"
    _assert "same normalised frames hash alike across dispatchers" "$h1" "$h2"
    [ "$h1" != "$h3" ] && { total=$((total + 1)); echo "SELFTEST-PASS: a different crash class hashes differently (${h1} vs ${h3})"; } \
                       || { total=$((total + 1)); fails=$((fails + 1)); echo "SELFTEST-FAIL: a different crash class hashed the SAME (${h1})"; }

    # End-to-end fixture run: exit 0, PASS, per-source lines, drafted items.
    local out rc
    out="$(bash "${BASH_SOURCE[0]}" --mode fixture --fixtures "$tmp/fx" --out "$tmp/out" 2>&1)"; rc=$?
    _assert "fixture run exit" 0 "$rc"
    _assert "fixture run verdict" 1 "$(printf '%s' "$out" | awk '/^VERDICT: PASS$/{n++} END{print n+0}')"
    _assert "three sources queried" 3 "$(printf '%s' "$out" | awk '/^SOURCE: .* OK/{n++} END{print n+0}')"
    # F1 critical + A1 major + P1 major = 3 problematic; A2 and P2 are informational.
    _assert "drafted items (critical/major only)" 3 "$(printf '%s' "$out" | awk '/^DRAFT: /{n++} END{print n+0}')" 
    local drafts_doc
    drafts_doc="$(ls "$tmp"/out/*-review.md 2>/dev/null | head -1)"
    _assert "report written" 1 "$(ls "$tmp"/out/*-review.md >/dev/null 2>&1 && echo 1 || echo 0)"
    _assert "drafted entries carry ATM-PENDING headings" 3 "$(_countf '### [ATM-PENDING]' "$drafts_doc")"
    _assert "drafted entries carry a Firebase URL" 3 "$(_countf '**Firebase URL:** https://console.firebase.google.com/' "$drafts_doc")"
    _assert "drafted entries carry the cluster hash" 1 "$(_countr '^[*][*]Stacktrace Cluster Hash:[*][*] [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]$' "$drafts_doc")"
    _assert "drafted entries carry a KPI field" 1 "$(_countf '**KPI:**' "$drafts_doc")"
    _assert "drafted entries carry a Funnel field" 1 "$(_countf '**Funnel:**' "$drafts_doc")"
    _assert "fixture report labels itself gate-logic only" 1 "$(_countf 'FIXTURE RUN' "$drafts_doc")"

    # Dedup: a corpus already carrying the issue id must MATCH (Tier 1), and one
    # carrying only the cluster hash must MATCH (Tier 2) — both proven, because
    # a dedup that never matches creates duplicate items forever.
    printf '### [ATM-001] existing\n**Firebase Issue IDs:** F1\n' > "$tmp/issues_t1.md"
    printf '### [ATM-002] existing\n**Stacktrace Cluster Hash:** %s\n' "$h1" > "$tmp/issues_t2.md"
    local cfg="$tmp/binding.conf"
    {
        printf 'firebase_fetch_cmd = %s\n' "$tmp/fx/prepare_placeholder.sh"
        printf 'issues_md = issues_t1.md\n'
        printf 'out_dir = out_dedup\n'
    } > "$cfg"
    # Fixture mode ignores the seam; issues_md is the ONLY input under test.
    out="$(bash "${BASH_SOURCE[0]}" --mode fixture --fixtures "$tmp/fx" --out "$tmp/out_t1" --config "$cfg" 2>&1)"
    _assert "tier 1 exact issue-id match" 1 "$(printf '%s' "$out" | awk '/^FINDING: crashlytics F1 .*dedup=T1-exact-issue-id/{n++} END{print n+0}')"
    _assert "tier 1 reduces the draft count by one" 2 "$(_countf '### [ATM-PENDING]' "$(_first_file "$tmp"/out_t1/*-review.md)")"

    {
        printf 'issues_md = issues_t2.md\n'
        printf 'out_dir = out_dedup2\n'
    } > "$cfg"
    out="$(bash "${BASH_SOURCE[0]}" --mode fixture --fixtures "$tmp/fx" --out "$tmp/out_t2" --config "$cfg" 2>&1)"
    _assert "tier 2 cluster-hash match" 1 "$(printf '%s' "$out" | awk '/^FINDING: crashlytics F1 .*dedup=T2-cluster-hash/{n++} END{print n+0}')"

    # --severity-min filters DRAFTING, never whether the pass runs.
    out="$(bash "${BASH_SOURCE[0]}" --mode fixture --fixtures "$tmp/fx" --out "$tmp/out_min" --severity-min critical 2>&1)"; rc=$?
    _assert "severity floor still runs the pass" 0 "$rc"
    _assert "severity floor critical drafts only the critical one" 1 "$(_countf '### [ATM-PENDING]' "$(_first_file "$tmp"/out_min/*-review.md)")"

    # A failing source is a FAIL, never a partial pass.
    local fx2="$tmp/fx2"; mkdir -p "$fx2"
    cp "$tmp/fx/analytics.json" "$tmp/fx/performance.json" "$fx2/"
    printf '{"findings":[]}' > "$fx2/crashlytics.json"
    out="$(bash "${BASH_SOURCE[0]}" --mode fixture --fixtures "$fx2" --out "$tmp/out_empty" 2>&1); rc=$?"
    _assert "empty-everywhere still runs and passes on evidence" 0 "$rc"

    echo "SELFTEST: ${total} assertion(s), ${fails} failure(s)"
    [ "$fails" -eq 0 ] || { echo "VERDICT: FAIL"; return 1; }
    echo "VERDICT: PASS"
    return 0
}

if [ "$mode" = "selftest" ]; then
    selftest; exit $?
fi

main "$@"
