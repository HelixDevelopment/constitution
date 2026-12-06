#!/usr/bin/env bash
# scripts/custody/guards/con425_replace_ref_hides_secret_live.sh
#
# Purpose : LIVE regression guard for CON-425 — scripts/security/
#           history_secret_scan.sh honoured `refs/replace/*`, so a repository that
#           carried `refs/replace/<secret-blob> -> <clean-blob>` was scanned
#           THROUGH the replacement: the exact-match pass counted the planted
#           value 0 times and the scan reported a CLEAN verdict (exit 0) about a
#           blob that really holds the secret. `git clone --mirror` copies
#           replace refs, so a scanned remote can supply them itself.
#
#           The defect is a property of a REAL git's decision on a REAL
#           repository — not of the script's text — so this guard OBSERVES that
#           decision: it builds two hermetic repositories that differ in ONE
#           thing (a replace ref hiding the secret blob, or its absence), runs
#           the DEPLOYED script over each with --exact-only, and reads the row
#           the deployed script itself wrote. --exact-only needs no gitleaks
#           binary, so no scanner double is involved (§11.4.289): the only
#           program under observation is the deployed script and the real git it
#           drives.
#
#           Controlled pair (§11.4.201(7)(b), §11.4.273):
#             L3  positive control — the SAME secret in a repository WITHOUT the
#                 replace ref IS found, so L1/L2 are not a blind matcher;
#             L4  negative control — a random value that is in neither
#                 repository is counted 0 times, so the matcher is not
#                 blanket-true.
#
# Usage   : con425_replace_ref_hides_secret_live.sh [--artifact <path>]
#           --artifact   the history_secret_scan.sh under test. Default: this
#                        repository's copy. The CON-425 custody row points this
#                        at the file the live deployment target installed, so the
#                        verdict is about the DEPLOYED bytes.
#
# Inputs  : the artifact; git, python3, timeout, mktemp, sha256sum; the two
#           fixture repositories and the keys file this guard writes into its own
#           station; scripts/lib/safe_rm.sh, resolved BY THE ARTIFACT from its own
#           location (the custody row declares `scripts/lib` as a support tree,
#           so the deployed script resolves its own helper exactly as it does in
#           place).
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
# Deps    : bash, git, python3 (3.9+), timeout, mktemp, sha256sum.
# Cross-refs: CON-425 (root cause: GIT_NO_REPLACE_OBJECTS was scrubbed and never
#           set, so cat-file --batch and the scanner's own git read the
#           replacement; fixed by exporting it, landed in 778debdb, so
#           `778debdb^` — sha256 d6bd918e… — is the artifact this guard never
#           passed); the scan's own suite
#           tests/security/test_history_secret_scan_replace.sh;
#           scripts/custody/probes/live_artifact_probe.sh and
#           scripts/custody/probes/live_items.tsv (the live target driver and its
#           per-item DATA row); docs/scripts/con425_replace_ref_hides_secret_live.md
#           (the §11.4.18 guide); §11.4.115(F) (machine-written verdicts),
#           §11.4.50 (determinism), §11.4.289(D) (live target identity), §11.4.292
#           (reproduce live first), §11.4.273 / §11.4.201(7)(b) (control-needled
#           instruments), §11.4.201(1) (the golden-FALSE-with-carrier guard).
# Classification: universal (§11.4.17) — the artifact path is the only
#           repository-specific value and it is a parameter; every fixture is
#           written by this guard.
set -uo pipefail
# git-env-hermetic: clear the caller's repository-locating git variables first
# (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh) so the fixtures
# below are never created in, or read from, the caller's repository.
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
ARTIFACT="${DEFAULT_ARTIFACT:-${REPO}/scripts/security/history_secret_scan.sh}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,66p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent: $ARTIFACT"; exit 2; }
[ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is unreadable: $ARTIFACT"; exit 2; }
for _t in git python3 timeout mktemp sha256sum; do
    command -v "$_t" >/dev/null 2>&1 || { echo "VERDICT: FAIL prerequisite missing: $_t"; exit 2; }
done

SAFE_RM="${REPO}/scripts/lib/safe_rm.sh"
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper: $SAFE_RM"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con425-live.XXXXXX")" || {
    echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1

# The planted value is random per run and never printed: the guard reads only the
# COUNT the deployed script reports for the variable NAME.
#
#   SECRET  the value planted in app.conf and searched for   (must be found)
#   ABSENT  a value planted nowhere                          (must not be found)
SECRET="$(python3 -I -c 'import secrets;print("kv"+secrets.token_hex(9))')"
ABSENT="$(python3 -I -c 'import secrets;print("av"+secrets.token_hex(9))')"
[ "${#SECRET}" -ge 12 ] || { echo "VERDICT: FAIL the planted value is shorter than the 12-character search floor"; exit 2; }

KEYS="${STATION}/keys.conf"
printf 'MYKEY=%s\nNOSUCHVAR=%s\n' "$SECRET" "$ABSENT" >"$KEYS"
chmod 600 "$KEYS"

# ── fixture repositories: one commit, one secret-bearing blob, and (for the
#    defect fixture only) a refs/replace entry pointing at a clean blob ──────
build_repo() {  # build_repo <dir> <with-replace: 0|1>
    local dir="$1" repl="$2"
    mkdir -p "$dir"
    (
        cd "$dir" || exit 1
        git init -q . || exit 1
        printf 'header\nMYKEY=%s\nfooter\n' "$SECRET" >app.conf || exit 1
        printf 'header\n' >clean.conf || exit 1
        printf 'unrelated\n' >notes.txt || exit 1
        git add -A || exit 1
        git commit -q -m seed || exit 1
        if [ "$repl" = 1 ]; then
            local secret_blob clean_blob
            secret_blob="$(git rev-parse :app.conf)" || exit 1
            clean_blob="$(git rev-parse :clean.conf)" || exit 1
            git replace "$secret_blob" "$clean_blob" || exit 1
        fi
    )
}
build_repo "${STATION}/replaced" 1 || { echo "VERDICT: FAIL could not build the replace-ref fixture"; exit 2; }
build_repo "${STATION}/plain" 0 || { echo "VERDICT: FAIL could not build the plain fixture"; exit 2; }
nrepl="$(git -C "${STATION}/replaced" for-each-ref refs/replace | wc -l)"
[ "$nrepl" -eq 1 ] || { echo "VERDICT: FAIL the replace-ref fixture holds ${nrepl} refs/replace entries, not 1"; exit 2; }
nplain="$(git -C "${STATION}/plain" for-each-ref refs/replace | wc -l)"
[ "$nplain" -eq 0 ] || { echo "VERDICT: FAIL the plain fixture holds ${nplain} refs/replace entries, not 0"; exit 2; }

# scan <fixture-name>: run the DEPLOYED script in --exact-only mode over one
# fixture and record its exit status and the count it wrote for MYKEY.
scan() {
    local name="$1"
    SCAN_RC=0
    SCAN_KEYS=""
    mkdir -p "${STATION}/scratch-${name}" "${STATION}/out-${name}"
    timeout 300 env SCRATCH="${STATION}/scratch-${name}" \
        OUT="${STATION}/out-${name}/report.tsv" \
        bash "$ARTIFACT" --keys-file "$KEYS" --exact-only "${STATION}/${name}" \
        >"${STATION}/out-${name}/stdout.txt" 2>"${STATION}/out-${name}/stderr.txt" || SCAN_RC=$?
    if [ -f "${STATION}/out-${name}/report.tsv.keys.tsv" ]; then
        SCAN_KEYS="${STATION}/out-${name}/report.tsv.keys.tsv"
    fi
}
count_of() {  # count_of <var>: the count the deployed script wrote for that name
    [ -n "$SCAN_KEYS" ] || { printf 'no-keys-file'; return; }
    awk -F'\t' -v v="$1" '$1 == v { print $2; found = 1 } END { if (!found) printf "absent" }' "$SCAN_KEYS"
}
replace_rows() { [ -f "${STATION}/out-${1}/report.tsv.replace.tsv" ] && wc -l <"${STATION}/out-${1}/report.tsv.replace.tsv" || echo absent; }

# The artifact's own content hash is evidence for the record, never for the
# verdict: it differs between RED and GREEN and is identical for CTL and GREEN.
printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── L0: control needle — the deployed script RUNS at all on this fixture ────
# Without this every later "0" could be a crashed or unloadable script rather
# than a finding, so a script that cannot complete a scan here is refused
# instead of passed (§11.4.201(7)(b)).
scan plain
if [ "$SCAN_RC" = 0 ] || [ "$SCAN_RC" = 1 ]; then
    ok "L0: control needle -- the deployed script completes a scan of the plain fixture (rc ${SCAN_RC}), so a 'found nothing' below is a real absence"
else
    bad "L0: the deployed script did not complete a scan of the plain fixture (rc ${SCAN_RC}: $(head -c 300 "${STATION}/out-plain/stderr.txt" 2>/dev/null | tr '\n' ' '))" \
        "the instrument cannot run, so no later verdict would mean anything"
fi
plain_count="$(count_of MYKEY)"
plain_absent="$(count_of NOSUCHVAR)"

# ── L3: POSITIVE CONTROL — the same secret, NO replace ref, IS found ────────
# Placed before the defect cases on purpose: if the matcher cannot find the
# secret in the plain repository, L1 proves nothing about replace refs.
if [ "$plain_count" = 1 ]; then
    ok "L3: positive control -- the deployed script counts MYKEY 1 time in the fixture WITHOUT a replace ref (rc ${SCAN_RC}), so L1 is not a blind matcher"
else
    bad "L3: the deployed script counted MYKEY ${plain_count} times in the fixture WITHOUT a replace ref (rc ${SCAN_RC}, keys file: $( [ -n "$SCAN_KEYS" ] && tr '\n' ' ' <"$SCAN_KEYS" || printf absent ))" \
        "the matcher cannot find the secret even with no replace ref, so L1 would prove nothing here"
fi

# ── L4: NEGATIVE CONTROL — a value that is in neither fixture is 0 ──────────
if [ "$plain_absent" = 0 ]; then
    ok "L4: negative control -- a random value that is in neither fixture is counted 0 times, so the matcher is not blanket-true"
else
    bad "L4: a value that is in neither fixture was counted ${plain_absent} times" \
        "the matcher reports values it never found, so L1/L3 would prove nothing"
fi

# ── L1: THE DEFECT — the secret is hidden behind a refs/replace entry ──────
# The secret blob is really in the object store; only a replace ref maps it to a
# clean blob. The deployed script must read the STORED objects and count it.
scan replaced
repl_count="$(count_of MYKEY)"
if [ "$repl_count" = 1 ]; then
    ok "L1: the deployed script reads the STORED objects -- MYKEY is counted 1 time even though refs/replace maps its blob to a clean one (rc ${SCAN_RC})"
else
    bad "L1: the deployed script counted MYKEY ${repl_count} times when refs/replace maps its blob to a clean one (rc ${SCAN_RC}); a secret that really is in the object store was invisible (the CON-425 defect)" \
        "the scan read the replacement instead of the stored object, so it reports a clean verdict about a secret it never saw"
fi

# ── L2: THE DEFECT, second half — the replace ref is REPORTED, not silent ──
# CON-425's fix lists every replace ref in <out>.replace.tsv and counts it as a
# finding (exit 1): a replace ref in a scanned history is something to classify
# by hand. A clean exit leaves it unreported.
repl_rows="$(replace_rows replaced)"
if [ "$SCAN_RC" = 1 ] && [ "$repl_rows" != absent ] && [ "$repl_rows" -ge 1 ]; then
    ok "L2: the deployed script reports the replace ref in its report and exits 1 (findings), ${repl_rows} row(s)"
else
    bad "L2: the deployed script left the replace ref unreported (rc ${SCAN_RC}, replace rows: ${repl_rows})" \
        "a replace ref in a scanned history is a finding to classify by hand, never a silent clean exit (the CON-425 defect)"
fi

# ── L5: determinism — the same live observation twice must agree ───────────
scan replaced; a="${SCAN_RC}:$(count_of MYKEY):$(replace_rows replaced)"
scan replaced; b="${SCAN_RC}:$(count_of MYKEY):$(replace_rows replaced)"
if [ "$a" = "$b" ]; then
    ok "L5: the live observation is repeatable (identical rc, count and replace rows on two runs of the same artifact)"
else
    bad "L5: the live observation is not repeatable (${a} then ${b})"
fi

echo
if [ "$fail" -eq 0 ]; then
    printf 'VERDICT: PASS (%d assertions)\n' "$pass"
    exit 0
fi
printf 'VERDICT: FAIL (%d of %d assertions failed)\n' "$fail" "$((pass + fail))"
exit 1
