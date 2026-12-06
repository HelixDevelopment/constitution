#!/usr/bin/env bash
# scripts/custody/guards/con497_selfconsumer_root_config_live.sh
#
# Purpose : LIVE regression guard for CON-497 — scripts/gates/
#           cm_pr_delivery_account_name_free.sh could not serve a repository that
#           is its OWN consumer. Measured on the pre-fix gate (sha256 59f1481…):
#             (1) without --consumer-config it looked only at
#                 <root>/../config/delivery.conf (the submodule layout), so in a
#                 repository whose declaration is <root>/config/delivery.conf the
#                 account scan never ran and the gate reported
#                 "SKIP — no consumer reviewer list was found or given" (exit 3) —
#                 a SKIP is not a PASS, so the gate enforced nothing at all;
#             (2) with --changed-since every changed file entered the corpus,
#                 including the configuration it had just read, and a changed
#                 binary tracker database made the gate BLIND (exit 2).
#
#           The defect is the gate's own DECISION on a real repository layout, so
#           this guard OBSERVES that decision: it builds real delivery stations
#           (a real git repository, a real SQLite database) and reads the verdict
#           the DEPLOYED gate prints. No part of the verdict is inferred from the
#           gate's source text — the pre-fix gate is textually sound; only a real
#           run over a root-level declaration distinguishes the two artifacts.
#
#           Controlled pair (§11.4.201(7)(b), §11.4.273):
#             N0  control needle — the SAME deployed gate, told the configuration
#                 explicitly, DOES flag the account name in the corpus, so N1 is
#                 not a blind scanner;
#             N4  negative control — the same gate over a clean corpus passes, so
#                 it is not blanket-FAIL.
#
# Usage   : con497_selfconsumer_root_config_live.sh [--artifact <path>]
#           --artifact   the gate under test. Default: this repository's copy. The
#                        CON-497 custody row points this at the file the live
#                        deployment target installed, so the verdict is about the
#                        DEPLOYED bytes.
#
# Inputs  : the artifact; bash, git, python3, mktemp, sha256sum; the delivery
#           stations this guard writes into its own station.
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line; every
#           verdict-bearing line carries its own case id so the harness can
#           compare verdict signatures across iterations (§11.4.50).
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error (the artifact is absent or unreadable, a
#           prerequisite is missing, the sanctioned delete helper cannot load).
#           Never 0 on a failure.
# Side-effects: one mktemp station under $TMPDIR holding the fixtures, removed on
#           exit through `safe_rm_rf` (§11.4.287). The artifact is never written
#           and the repository is never touched.
# Deps    : bash, git, python3 (3.9+), mktemp, sha256sum.
# Cross-refs: CON-497 (root cause: the default configuration was only
#           $(dirname ROOT)/config/delivery.conf, and the --changed-since loop
#           added every changed file including the configuration just read and a
#           binary SQLite database; fixed by reading both defaults, excluding a
#           configuration read in this run by its resolved path, and reading a
#           SQLite database through its text cells — landed in 78e3d9fd, so
#           `78e3d9fd^` is the artifact this guard never passed);
#           config/delivery.conf (the declaration format the station copies);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row);
#           docs/scripts/con497_selfconsumer_root_config_live.md (the §11.4.18
#           guide); §11.4.115(F) (machine-written verdicts), §11.4.50
#           (determinism), §11.4.289(D) (live target identity), §11.4.292
#           (reproduce live first), §11.4.273 / §11.4.201(7)(b) (control-needled
#           instruments), §11.4.201(1) (the golden-FALSE-with-carrier guard).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter; every fixture is
#           written by this guard.
set -uo pipefail
# git-env-hermetic: clear the caller's repository-locating git variables first
# (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh) so the station
# repositories below are never created in, or read from, the caller's repository.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Resolved by the ONE shared resolver (§11.4.251), never by a copied
# line: $CUSTODY_GUARD_REPO wins, then `git rev-parse --show-toplevel`
# of this guard, then the guard's own relative fallback (a live-target
# deployment root is not a git work tree). See guard_paths.sh.
# Out of the box for EVERY consumer project: an override names the tree, so
# the resolver is loaded from THERE when this guard is invoked from a copy
# outside the repository; otherwise from beside the guard (§11.4.35).
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/gates/cm_pr_delivery_account_name_free.sh}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,64p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for _t in git python3 mktemp sha256sum; do
    command -v "$_t" >/dev/null 2>&1 || { echo "VERDICT: FAIL prerequisite missing: $_t"; exit 2; }
done

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con497-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1

# The account name is fabricated per run and never real: the gate only needs a
# login-shaped token that its configuration declares.
LOGIN="zzreviewer-$(python3 -I -c 'import secrets;print(secrets.token_hex(4))')"

# station <dir> <mention: 0|1>: a minimal delivery root the gate accepts —
# a §11.4.297 canon block, its four carriers, and the declaration at
# <root>/config/delivery.conf (the SELF-consumer layout CON-497 is about).
station() {
    local dir="$1" mention="$2" f
    mkdir -p "$dir/config" || return 1
    printf '# Constitution\n\n### §11.4.297 — pull-request delivery\n\nfixture block, no mentions here.\n' >"$dir/Constitution.md"
    for f in CLAUDE.md AGENTS.md QWEN.md GEMINI.md; do
        printf '**§11.4.297 — delivery**\n\nfixture block, no mentions here.\n' >"$dir/$f"
    done
    printf '# readme\nclean corpus text\n' >"$dir/README.md"
    printf '# changelog\nclean\n' >"$dir/CHANGELOG.md"
    printf 'mode=pr\npr_reviewers=%s\n' "$LOGIN" >"$dir/config/delivery.conf"
    if [ "$mention" = 1 ]; then
        printf 'leaked mention of @%s in the readme\n' "$LOGIN" >>"$dir/README.md"
    fi
}

# git_station <dir>: make the station a repository with everything committed, so
# --changed-since has a baseline to compare against.
git_station() {
    ( cd "$1" && git init -q . && git add -A && git commit -q -m seed ) >/dev/null 2>&1
}

# run_gate <label> <args…>: run the DEPLOYED gate and record its status/output.
run_gate() {
    local label="$1"; shift
    GATE_RC=0
    timeout 600 bash "$ARTIFACT" "$@" >"${STATION}/${label}.out" 2>&1 || GATE_RC=$?
}
out_has() { grep -q -F -- "$1" "${STATION}/${2}.out"; }

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── stations ────────────────────────────────────────────────────────────────
station "${STATION}/mention" 1 || { echo "VERDICT: FAIL could not build the mention station"; exit 2; }
station "${STATION}/clean"   0 || { echo "VERDICT: FAIL could not build the clean station"; exit 2; }
station "${STATION}/changed" 0 || { echo "VERDICT: FAIL could not build the changed-since station"; exit 2; }
station "${STATION}/cfgonly" 0 || { echo "VERDICT: FAIL could not build the config-only station"; exit 2; }
git_station "${STATION}/changed"
git_station "${STATION}/cfgonly"

# changed: the declaration is touched AND a binary SQLite tracker appears in the
# change set — the two files the pre-fix gate put in the corpus.
printf 'mode=pr\npr_reviewers=%s\n# touched\n' "$LOGIN" >"${STATION}/changed/config/delivery.conf"
python3 -I - "$STATION/changed/tracker.db" <<'PY' || { echo "VERDICT: FAIL could not create the SQLite fixture"; exit 2; }
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute('create table items(id text, title text)')
c.execute('insert into items values (?,?)', ('CON-1', 'a clean title'))
c.commit()
c.close()
PY
( cd "${STATION}/changed" && git add -A && git reset -q ) >/dev/null 2>&1

# cfgonly: ONLY the declaration changed — the one file that must hold the account
# names, so a corpus that contains it reports the gate's own data as a finding.
printf 'mode=pr\npr_reviewers=%s\n# touched only the config\n' "$LOGIN" >"${STATION}/cfgonly/config/delivery.conf"

# ── N0: control needle — told the configuration explicitly, the gate SEES ────
# Both polarities must pass this: it proves the account scanner works at all,
# so N1's SKIP/absence is a real missing read and not a blind instrument.
run_gate needle --root "${STATION}/mention" --consumer-config "${STATION}/mention/config/delivery.conf"
if [ "$GATE_RC" -ne 0 ] 2>/dev/null && out_has "README.md" needle; then
    ok "N0: control needle -- given the configuration explicitly the deployed gate flags the account name in the corpus (rc ${GATE_RC}), so N1 is not a blind scanner"
else
    bad "N0: given the configuration explicitly the deployed gate did not flag the account name (rc ${GATE_RC}: $(tail -n 2 "${STATION}/needle.out" 2>/dev/null | tr '\n' ' '))" \
        "the account scanner does not see a plain @-mention, so no later verdict would mean anything"
fi

# ── N4: negative control — a clean corpus PASSES (not blanket-FAIL) ─────────
run_gate clean --root "${STATION}/clean" --consumer-config "${STATION}/clean/config/delivery.conf"
if [ "$GATE_RC" -eq 0 ]; then
    ok "N4: negative control -- a clean corpus with the same declaration passes (rc 0), so the gate is not blanket-FAIL"
else
    bad "N4: a clean corpus with the same declaration did not pass (rc ${GATE_RC}: $(tail -n 2 "${STATION}/clean.out" 2>/dev/null | tr '\n' ' '))" \
        "the gate fails a clean repository, so N1 would prove nothing"
fi

# ── N1: THE DEFECT (1) — the root-level declaration is read by DEFAULT ─────
# No --consumer-config: a repository that is its own consumer declares at
# <root>/config/delivery.conf, and the gate must find it and scan.
run_gate selfconsumer --root "${STATION}/mention"
if [ "$GATE_RC" -ne 0 ] 2>/dev/null && out_has "README.md" selfconsumer && ! out_has "no consumer reviewer list was found or given" selfconsumer; then
    ok "N1: the deployed gate reads <root>/config/delivery.conf by default and flags the account name (rc ${GATE_RC})"
else
    bad "N1: with the declaration at <root>/config/delivery.conf and no --consumer-config the deployed gate did not flag the account name (rc ${GATE_RC}: $(tail -n 1 "${STATION}/selfconsumer.out" 2>/dev/null | tr '\n' ' '))" \
        "a repository that is its own consumer is not served, so the gate enforces nothing there (the CON-497 defect)"
fi

# ── N2: THE DEFECT (2) — --changed-since + a binary tracker is not BLIND ───
run_gate changed --root "${STATION}/changed" --changed-since HEAD
if [ "$GATE_RC" -ne 2 ] 2>/dev/null && [ "$GATE_RC" -eq 0 ]; then
    ok "N2: with --changed-since over a changed binary SQLite tracker the deployed gate reaches a verdict (rc 0) instead of going BLIND"
else
    bad "N2: with --changed-since over a changed binary SQLite tracker the deployed gate exited ${GATE_RC} (BLIND is 2): $(tail -n 1 "${STATION}/changed.out" 2>/dev/null | tr '\n' ' ')" \
        "a binary tracker file makes the gate blind about the whole change set, so a changed tree is never checked (the CON-497 defect)"
fi

# ── N3: THE DEFECT (2) — the declaration read in this run is not a finding ─
run_gate cfgonly --root "${STATION}/cfgonly" --changed-since HEAD
if [ "$GATE_RC" -eq 0 ]; then
    ok "N3: with --changed-since and only the declaration changed, the deployed gate passes (rc 0) — the file it just read is left out by its resolved path"
else
    bad "N3: with --changed-since and only the declaration changed the deployed gate exited ${GATE_RC}: $(tail -n 1 "${STATION}/cfgonly.out" 2>/dev/null | tr '\n' ' ')" \
        "the configuration read in this run lands in its own corpus, so the one file that must hold account names is reported as a finding (the CON-497 defect)"
fi

# ── N5: determinism — the same live observation twice must agree ───────────
run_gate selfconsumer2 --root "${STATION}/mention"; a="${GATE_RC}:$(grep -c 'appears in' "${STATION}/selfconsumer2.out" 2>/dev/null)"
run_gate selfconsumer3 --root "${STATION}/mention"; b="${GATE_RC}:$(grep -c 'appears in' "${STATION}/selfconsumer3.out" 2>/dev/null)"
if [ "$a" = "$b" ]; then
    ok "N5: the live observation is repeatable (identical rc and finding count on two runs of the same artifact)"
else
    bad "N5: the live observation is not repeatable (${a} then ${b})"
fi

echo
if [ "$fail" -eq 0 ]; then
    printf 'VERDICT: PASS (%d assertions)\n' "$pass"
    exit 0
fi
printf 'VERDICT: FAIL (%d of %d assertions failed)\n' "$fail" "$((pass + fail))"
exit 1
