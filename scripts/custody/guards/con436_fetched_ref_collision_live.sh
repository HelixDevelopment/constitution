#!/usr/bin/env bash
# scripts/custody/guards/con436_fetched_ref_collision_live.sh
#
# Purpose : LIVE regression guard for CON-436 — `scripts/security/history_secret_scan.sh`
#           cloned remote #1 with `git clone --mirror` (which copies remote #1's
#           refs VERBATIM) and then FORCE-FETCHED every later remote into
#           `refs/fetched/r<i>/…`. A remote #1 that already held a ref in that
#           very namespace had it overwritten by the forced fetch of remote #2,
#           so a commit reachable only from the overwritten ref was never
#           scanned and the run reported a CLEAN verdict (findings 0) while the
#           token sat in that commit.
#
#           The defect is a property of REAL git processes exchanging REAL refs,
#           not of the source text: the pre-fix script is textually reasonable
#           and only a live two-remote run distinguishes the two artifacts. The
#           guard therefore EXECUTES the deployed artifact as a real bash process
#           against two real repositories and reads what it reports.
#
#           Observation (L2), the load-bearing assertion:
#             with remote #1 holding `refs/fetched/r1/heads/x` (the secret commit)
#             and remote #2 holding a branch `x`, the deployed scan must EITHER
#             REFUSE (exit 7, the fixed behaviour: "a forced fetch into an
#             occupied namespace can only hide history") OR report the value as
#             found. It must never report the value ABSENT — that is the verdict
#             that hides a real secret.
#             Pre-fix the forced fetch silently overwrote the ref and the run
#             ended with the value counted 0 times.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             L0 accept-direction needle: the SAME deployed bytes complete a scan
#                of a plain fixture (rc 0/1), so a later "absent" is a real
#                absence and not a crashed or unloadable script.
#             L1 positive needle: the SAME secret on a NORMAL branch of a plain
#                repository IS found (count >= 1) — so "found" is reachable and
#                L2's defect is about the collision namespace, not about a
#                matcher that cannot see the token at all.
#             L3 determinism: L2 runs twice and must give the same verdict
#                (§11.4.50).
#
# Usage   : con436_fetched_ref_collision_live.sh [--artifact <path>]
#           The custody pair points --artifact at the file the live deployment
#           target installed, so the guard runs the DEPLOYED bytes.
#           No repository path is baked in: the artifact defaults to the one
#           resolved from THIS script's location, and every fixture lives under
#           one mktemp station.
#
# Inputs  : the artifact file; git, python3, sha256sum, timeout, mktemp;
#           scripts/lib/safe_rm.sh (the sanctioned delete helper).
# Outputs : one PASS/FAIL line per assertion plus a VERDICT: line. Every
#           verdict-bearing line carries its own case id.
# Exit    : 0 every live observation passed | 1 an observation failed |
#           2 environment/usage error: the artifact or helper is absent, or a
#           prerequisite binary is missing, in which case a PASS would be a
#           bluff (§11.4.3 — refuse, never fake).
# Side-effects: one mktemp station under $TMPDIR holding the three fixture
#           repositories, the keys file and the run outputs; removed on exit
#           through `safe_rm_rf` (§11.4.287). The artifact is never written.
# Deps    : bash, git, python3, sha256sum, timeout, mktemp.
# Cross-refs: CON-436 (fixed in ff5f6e16, so `ff5f6e16^` is the artifact this
#           guard never passed); CON-425 / CON-437 / CON-438 (the same script's
#           replace-ref, shallow-history and caller-config classes);
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); §11.4.115(F) (machine-written verdicts), §11.4.50
#           (determinism), §11.4.289(D) (live target identity), §11.4.292
#           (reproduce live first), §11.4.273 / §11.4.201(7)(b) (control-needled
#           instruments), §11.4.201(1) (accept direction).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value, and it is a parameter.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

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
ARTIFACT="${REPO}/scripts/security/history_secret_scan.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,78p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for bin in git python3 sha256sum timeout mktemp; do
    command -v "$bin" >/dev/null 2>&1 || {
        echo "VERDICT: FAIL ${bin} is missing, so the scan's prerequisites cannot exist on this host"; exit 2; }
done
SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con436-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export HOME="${STATION}/home"
mkdir -p "$HOME" || { echo "VERDICT: FAIL could not build the station"; exit 2; }
# Neutralise the caller's git configuration: this guard is about refs, not about
# a redirect, and CON-438's class must not leak into this instrument.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1

# The token the fixtures carry. Random per run so no committed literal can be
# credited; the keys file is the SAME value, so the exact-match pass is the
# matcher under test.
SECRET="ghp_$(python3 -I -c 'import secrets,string;a=string.ascii_letters+string.digits;print("".join(secrets.choice(a) for _ in range(36)))')"
ABSENT="ghp_$(python3 -I -c 'import secrets,string;a=string.ascii_letters+string.digits;print("".join(secrets.choice(a) for _ in range(36)))')"
KEYS="${STATION}/keys.conf"
printf 'MYKEY=%s\nNOSUCHVAR=%s\n' "$SECRET" "$ABSENT" >"$KEYS"
chmod 600 "$KEYS"

export GIT_AUTHOR_NAME=hss-fix GIT_AUTHOR_EMAIL=fix@invalid
export GIT_COMMITTER_NAME=hss-fix GIT_COMMITTER_EMAIL=fix@invalid
export GIT_AUTHOR_DATE='2001-01-01T00:00:00Z' GIT_COMMITTER_DATE='2001-01-01T00:00:00Z'

# ── fixtures: real bare repositories ────────────────────────────────────────
# make_commit <bare-dir> <file> <content>  -> prints the commit id
make_commit() {
    local bare="$1" file="$2" content="$3" blob tree
    blob="$(printf '%s\n' "$content" | git -C "$bare" hash-object -w --stdin)" || return 1
    tree="$(printf '100644 blob %s\t%s\n' "$blob" "$file" | git -C "$bare" mktree)" || return 1
    git -C "$bare" commit-tree "$tree" -m "fixture $file"
}

build_plain() {  # the positive-control repository: the secret on a NORMAL branch
    local bare="${STATION}/plain"
    git init -q --bare "$bare" || return 1
    local c
    c="$(make_commit "$bare" note.txt "plain fixture, ordinary branch")" || return 1
    git -C "$bare" update-ref refs/heads/main "$c" || return 1
    c="$(make_commit "$bare" leak.env "MYKEY=${SECRET}")" || return 1
    git -C "$bare" update-ref refs/heads/leak "$c" || return 1
}

build_collision_pair() {  # remote #1 OCCUPIES refs/fetched/r1/ ; remote #2 has branch x
    local r1="${STATION}/r1" r2="${STATION}/r2" c
    git init -q --bare "$r1" || return 1
    c="$(make_commit "$r1" note.txt "remote #1, ordinary branch")" || return 1
    git -C "$r1" update-ref refs/heads/main "$c" || return 1
    # The secret commit is reachable ONLY from the ref the forced fetch overwrites.
    c="$(make_commit "$r1" leak.env "MYKEY=${SECRET}")" || return 1
    git -C "$r1" update-ref refs/fetched/r1/heads/x "$c" || return 1

    git init -q --bare "$r2" || return 1
    c="$(make_commit "$r2" note.txt "remote #2, branch x")" || return 1
    git -C "$r2" update-ref refs/heads/x "$c" || return 1
}

for b in build_plain build_collision_pair; do
    if ! "$b"; then
        echo "VERDICT: FAIL could not build the ${b#build_} fixture station"
        exit 2
    fi
done
# The fixture must really occupy the namespace, else L2 would test nothing.
occupied="$(git -C "${STATION}/r1" for-each-ref refs/fetched/r1/ | wc -l)"
[ "$occupied" -eq 1 ] || { echo "VERDICT: FAIL remote #1 holds ${occupied} refs under refs/fetched/r1/, not 1"; exit 2; }

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# scan <label> <fixture-dir>…: run the DEPLOYED script in --exact-only mode over
# the named repositories; record its exit status and the report paths.
scan() {
    local label="$1"; shift
    SCAN_RC=0
    SCAN_KEYS=""
    mkdir -p "${STATION}/scratch-${label}" "${STATION}/out-${label}"
    timeout 300 env SCRATCH="${STATION}/scratch-${label}" \
        OUT="${STATION}/out-${label}/report.tsv" \
        bash "$ARTIFACT" --keys-file "$KEYS" --exact-only "$@" \
        >"${STATION}/out-${label}/stdout.txt" 2>"${STATION}/out-${label}/stderr.txt" || SCAN_RC=$?
    if [ -f "${STATION}/out-${label}/report.tsv.keys.tsv" ]; then
        SCAN_KEYS="${STATION}/out-${label}/report.tsv.keys.tsv"
    fi
}
count_of() {  # count_of <var>: the count the deployed script reported for that name
    [ -n "$SCAN_KEYS" ] || { printf 'no-keys-file'; return; }
    awk -F'\t' -v v="$1" '$1 == v { print $2; found = 1 } END { if (!found) printf "absent" }' "$SCAN_KEYS"
}
err_of() { head -c 300 "${STATION}/out-${1}/stderr.txt" 2>/dev/null | tr '\n' ' '; }

# scan_full <label> <fixture-dir>...: run the DEPLOYED script WITHOUT --exact-only
# and WITHOUT a keys file, so the only channel that can report the token is the
# reachable-history scan (gitleaks over `git log --all` of the mirror). The value
# free findings TSV the script writes is left in FULL_OUT for the caller.
scan_full() {
    local label="$1"; shift
    SCAN_RC=0
    FULL_OUT="${STATION}/out-${label}/report.tsv"
    mkdir -p "${STATION}/scratch-${label}" "${STATION}/out-${label}"
    timeout 300 env SCRATCH="${STATION}/scratch-${label}" OUT="$FULL_OUT" \
        bash "$ARTIFACT" "$@" \
        >"${STATION}/out-${label}/stdout.txt" 2>"${STATION}/out-${label}/stderr.txt" || SCAN_RC=$?
}
full_hits() {  # full_hits: number of findings rows naming leak.env in the last scan_full
    [ -f "$FULL_OUT" ] || { printf 'no-report'; return; }
    grep -c 'leak\.env' "$FULL_OUT" 2>/dev/null || true
}

# ── L0: accept-direction needle — the deployed script RUNS at all ────────────
scan plain "${STATION}/plain"
case "$SCAN_RC" in
    0|1) ok "L0: control needle -- the deployed script completes a scan of the plain fixture (rc ${SCAN_RC})" ;;
    *)   bad "L0: the deployed script did not complete a scan of the plain fixture (rc ${SCAN_RC}: $(err_of plain))" \
             "the instrument cannot run, so no later verdict would mean anything" ;;
esac

# ── L1: positive needle — the matcher really finds this token ───────────────
plain_count="$(count_of MYKEY)"
plain_absent="$(count_of NOSUCHVAR)"
if [ "$plain_count" != "no-keys-file" ] && [ "$plain_count" != "absent" ] && [ "$plain_count" -ge 1 ] 2>/dev/null; then
    ok "L1: positive needle -- the same token on a NORMAL branch is found (MYKEY counted ${plain_count}x)"
else
    bad "L1: the matcher did not find the token on a normal branch (MYKEY=${plain_count}, keys file: ${SCAN_KEYS:-absent})" \
        "so L2 could not distinguish a hidden secret from a blind matcher"
fi
if [ "$plain_absent" = "0" ] || [ "$plain_absent" = "absent" ]; then
    ok "L1b: negative needle -- a value that is not in any fixture is counted 0x (${plain_absent})"
else
    bad "L1b: a value that is in no fixture was counted ${plain_absent}x, so the matcher over-matches"
fi

# ── L2: the defect — a secret reachable only from the overwritten namespace ──
# MEASURED INSTRUMENT LIMIT (2026-12-06, this host): the defect is a LOSS OF
# REACHABILITY, and the only channel that observes reachability is the reachable-
# history scan (gitleaks over `git log --all`). The exact-match pass is NOT that
# channel: it enumerates `git cat-file --batch-all-objects`, i.e. EVERY object in
# the mirror reachable or not, so it finds the overwritten ref's blob regardless
# and is structurally blind here (the pre-fix artifact reported the value FOUND in
# this very fixture). The observation below therefore runs the FULL scan (no
# --exact-only, no keys file) with a real pinned gitleaks and reads the channel
# that can see reachability: the findings report of the reachable history.
if [ -z "${GITLEAKS:-$(command -v gitleaks 2>/dev/null || true)}" ]; then
    bad "L2: SKIPPED-INSTRUMENT-BLIND -- no gitleaks channel is available on this host, and the --exact-only pass enumerates ALL objects so it cannot observe a lost reachability" \
        "the guard refuses rather than report 'found' for both artifacts; install a pinned gitleaks v8 to observe this item (§11.4.3 SKIP-with-reason, §11.4.201(6))"
    printf 'CASES: pass=%s fail=%s\n' "$pass" "$fail"
    echo "VERDICT: FAIL INSTRUMENT-BLIND (not a polarity verdict)"
    exit 2
fi

# L1c: positive needle of the FULL channel -- the same token on a NORMAL branch is
# reported by the reachable-history scan, so "absent" in L2 is not a blind scanner.
scan_full plainfull "${STATION}/plain"
plain_hits="$(full_hits)"
if [ "$plain_hits" != "no-report" ] && [ "$plain_hits" -ge 1 ] 2>/dev/null; then
    ok "L1c: positive needle -- the full scan reports the token on a NORMAL branch (${plain_hits} finding row(s) naming leak.env)"
else
    bad "L1c: the full scan did not report the token on a normal branch (rc ${SCAN_RC}, hits ${plain_hits}: $(err_of plainfull))" \
        "so L2 could not distinguish a hidden secret from a blind scanner"
fi

# verdict_of_collision <label> : prints `<verdict>\t<rc>\t<stderr>` on ONE line.
verdict_of_collision() {
    local label="$1" h v
    scan_full "$label" "${STATION}/r1" "${STATION}/r2"
    h="$(full_hits)"
    if [ "$SCAN_RC" = 7 ]; then
        v=refused
    elif [ "$h" = "no-report" ]; then
        v=no-report
    elif [ "$h" = "0" ]; then
        v=hidden
    else
        v=found
    fi
    printf '%s\t%s\t%s\n' "$v" "$SCAN_RC" "$(err_of "$label")"
}
coll1_out="$(verdict_of_collision coll1)"
v1="${coll1_out%%$'\t'*}"
coll1_rc="$(printf '%s' "$coll1_out" | cut -f2)"
coll1_msg="$(printf '%s' "$coll1_out" | cut -f3-)"
case "$v1" in
    refused) ok "L2: the deployed scan REFUSED the occupied namespace (rc ${coll1_rc}: ${coll1_msg})" ;;
    found)   ok "L2: the deployed scan reported the value reachable only from refs/fetched/r1/ (not hidden by the forced fetch)" ;;
    hidden)  bad "L2: the deployed full scan reported NO finding for the token (rc ${coll1_rc}) while it sat in a commit reachable ONLY from refs/fetched/r1/, which the forced fetch of remote #2 overwrote" \
                 "a hidden secret reported as a clean verdict is the CON-436 defect: ${coll1_msg}" ;;
    *)       bad "L2: the deployed scan produced no usable verdict (rc ${coll1_rc}: ${coll1_msg})" \
                 "an unreadable instrument is not a pass (§11.4.201(6))" ;;
esac

# ── L3: determinism of the L2 verdict (§11.4.50) ─────────────────────────────
coll2_out="$(verdict_of_collision coll2)"
v2="${coll2_out%%$'\t'*}"
if [ "$v1" = "$v2" ]; then
    ok "L3: determinism -- the collision verdict is identical on a second run (${v1})"
else
    bad "L3: the collision verdict changed between two runs (${v1} then ${v2}), so neither is evidence"
fi

printf 'CASES: pass=%s fail=%s\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS"
    exit 0
fi
echo "VERDICT: FAIL"
exit 1
