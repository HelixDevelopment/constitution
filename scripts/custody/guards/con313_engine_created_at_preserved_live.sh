#!/usr/bin/env bash
# scripts/custody/guards/con313_engine_created_at_preserved_live.sh
#
# Purpose : LIVE regression guard for CON-313 (engine defect CON-339) -- the workable-items
#           engine's `close` (DELETE from Issues, INSERT into Fixed) and `sync md-to-db`
#           (delete-and-reinsert of a document) re-created an `items` row without naming
#           `created_at`, so the column DEFAULT datetime('now') stamped the command time
#           over the item's creation time. The fix (5da395081) reads `created_at` before
#           the delete and carries it into the insert (`crud.go` closeCmd) and keeps it
#           across md-to-db.
#
#           The defect is the real engine binary's effect on a real SQLite database, so the
#           guard BUILDS the engine package around the artifact (`crud.go`) and drives the
#           binary: it adds two items, sets a known creation time, closes one and runs a
#           db-to-md / md-to-db round trip, then reads `created_at` back with python3's
#           sqlite3. The package is the working tree's when the artifact IS the tree's
#           crud.go; for any other artifact (the pre-fix blob does not compile against
#           today's siblings) it is the newest repository commit whose tree holds exactly
#           that blob, extracted with `git archive`. Never a grep of the source.
#
#           Controls (§11.4.273 / §11.4.201(7)(b)):
#             N0  positive needle: the scratch database really holds the known creation
#                 time (2020-01-01 01:01:01) for both items before any command, and an
#                 id that cannot exist yields no row.
#             C0  in-place control: `update --title` keeps the row AND its created_at, so
#                 "unchanged" is visible as unchanged.
#             N1  determinism: the whole observation runs twice in fresh databases and must
#                 agree (§11.4.50).
#
# Usage   : con313_engine_created_at_preserved_live.sh [--artifact <crud.go>]
# Inputs  : the artifact; the repository (working tree, or its git history for a non-tree
#           artifact); go, git, python3 (sqlite3), tar, sha256sum; scripts/lib/safe_rm.sh.
# Outputs : PASS/FAIL line per assertion, ARTIFACT_SHA256 line, final VERDICT: line.
# Exit    : 0 every observation passed | 1 an observation failed | 2 the artifact or a
#           prerequisite is unusable (including an engine that cannot be built).
# Side-effects: one mktemp station (package copy, binary, scratch databases) removed on
#           exit through `safe_rm_rf` (§11.4.287). The tracked database is never read.
# Deps    : bash, go, git, tar, python3, mktemp, sha256sum.
# Cross-refs: CON-313 (the item), CON-339 (the engine-side id), `docs/qa/con313_engine_created_at_2026_12_06/`,
#           `docs/qa/engine_created_at_2026_11_13/repro_con339.sh` (the reproduction this guard is
#           a hermetic form of), `scripts/workable-items/cmd/workable-items/created_at_*_test.go`
#           (the item's own tests), `scripts/custody/probes/live_artifact_probe.sh` / `live_items.tsv`,
#           `docs/scripts/con313_engine_created_at_preserved_live.md`; §11.4.115(F), §11.4.50,
#           §11.4.226(1), §11.4.289(D), §11.4.292, §11.4.273, §11.4.287.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GUARD_PATHS_LIB="${CUSTODY_GUARD_REPO:+${CUSTODY_GUARD_REPO}/scripts/custody/guards/lib/guard_paths.sh}"
[ -n "$GUARD_PATHS_LIB" ] && [ -f "$GUARD_PATHS_LIB" ] || GUARD_PATHS_LIB="${HERE}/lib/guard_paths.sh"
# shellcheck disable=SC1090 # the resolver path is $CUSTODY_GUARD_REPO-aware at run time
. "$GUARD_PATHS_LIB" || { echo "VERDICT: FAIL cannot load the shared repository resolver (guard_paths.sh): tried ${GUARD_PATHS_LIB}"; exit 2; }
REPO="$(guard_repo_root "$HERE" "$HERE/../../..")" || { echo "VERDICT: FAIL no repository could be resolved (§11.4.6: the guard does not guess one)"; exit 2; }
PKG_REL="scripts/workable-items"
SUBJECT_REL="${PKG_REL}/cmd/workable-items/crud.go"
ARTIFACT="${REPO}/${SUBJECT_REL}"

while [ $# -gt 0 ]; do
    case "$1" in
        --artifact)   shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL usage: --artifact needs a value"; exit 2; }; ARTIFACT="$1" ;;
        --artifact=*) ARTIFACT="${1#--artifact=}" ;;
        -h|--help)    sed -n '2,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "VERDICT: FAIL unknown argument: $1"; exit 2 ;;
    esac
    shift
done

[ -f "$ARTIFACT" ] && [ -r "$ARTIFACT" ] || { echo "VERDICT: FAIL the artifact under test is absent or unreadable: $ARTIFACT"; exit 2; }
for bin in go git tar python3 sha256sum; do
    command -v "$bin" >/dev/null 2>&1 || { echo "VERDICT: FAIL ${bin} is missing"; exit 2; }
done
# shellcheck source=/dev/null
. "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; exit 2; }

STATION="$(mktemp -d "${TMPDIR:-/tmp}/con313-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; exit 2; }
cleanup() { safe_rm_rf "${STATION:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"

# ── the engine package around the artifact ──────────────────────────────────
blob="$(git -C "$REPO" hash-object "$ARTIFACT" 2>/dev/null)" || { echo "VERDICT: FAIL cannot hash the artifact"; exit 2; }
tree_blob="$(git -C "$REPO" hash-object "${REPO}/${SUBJECT_REL}" 2>/dev/null)" || tree_blob=""
mkdir -p "${STATION}/pkg" || exit 2
if [ "$blob" = "$tree_blob" ]; then
    cp -R "${REPO}/${PKG_REL}/." "${STATION}/pkg/" || { echo "VERDICT: FAIL could not copy the working-tree package"; exit 2; }
    printf 'PACKAGE: working tree\n'
else
    commit=""
    while read -r c; do
        [ -n "$c" ] || continue
        for cand in "$c" "${c}^"; do
            if [ "$(git -C "$REPO" rev-parse "${cand}:${SUBJECT_REL}" 2>/dev/null)" = "$blob" ]; then commit="$cand"; break 2; fi
        done
    done < <(git -C "$REPO" log --format=%H "--find-object=${blob}" -- "$SUBJECT_REL" 2>/dev/null)
    [ -n "$commit" ] || { echo "VERDICT: FAIL no repository commit holds the artifact blob ${blob}; cannot rebuild the engine it belongs to"; exit 2; }
    git -C "$REPO" archive "$commit" "$PKG_REL" | tar -x -C "${STATION}/pkg" --strip-components=2 \
        || { echo "VERDICT: FAIL could not extract the package at ${commit}"; exit 2; }
    printf 'PACKAGE: commit %s\n' "$(git -C "$REPO" rev-parse --short "$commit")"
fi
cp -f "$ARTIFACT" "${STATION}/pkg/cmd/workable-items/crud.go" || { echo "VERDICT: FAIL could not install the artifact"; exit 2; }
WI="${STATION}/wi"
( cd "${STATION}/pkg" && go build -o "$WI" ./cmd/workable-items ) >"${STATION}/build.log" 2>&1 \
    || { echo "VERDICT: FAIL the engine does not build around the artifact: $(head -3 "${STATION}/build.log" | tr '\n' ' ')"; exit 2; }

pass=0 fail=0
ok()  { pass=$((pass + 1)); printf 'PASS %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

q() { # $1 db, $2 sql, rest bind values
    local db="$1" sql="$2"; shift 2
    python3 -I -c 'import sqlite3,sys
r=sqlite3.connect(sys.argv[1]).execute(sys.argv[2],sys.argv[3:]).fetchall()
print("\n".join("|".join(str(x) for x in row) for row in r))' "$db" "$sql" "$@"
}

KNOWN="2020-01-01 01:01:01"
DESC="a scratch item for the created at guard observation"

observe() { # $1 = tag; prints verdict tokens, one per line: N0 C0 C1 S1
    local tag="$1" db="${STATION}/${1}.db" ev="${STATION}/${1}.ev" out
    echo "guard evidence" >"$ev"
    "$WI" add Task Low --db "$db" --title "one ${tag}" --description "$DESC" --id WIT-001 >/dev/null 2>&1 || { echo "BLIND add"; return; }
    "$WI" add Task Low --db "$db" --title "two ${tag}" --description "$DESC" --id WIT-002 >/dev/null 2>&1 || { echo "BLIND add"; return; }
    python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute("update items set created_at=?",(sys.argv[2],)); c.commit()' "$db" "$KNOWN"
    local pos neg
    pos="$(q "$db" "select count(*) from items where created_at=?" "$KNOWN")"
    neg="$(q "$db" "select created_at from items where atm_id=?" "NOSUCH-999999999")"
    if [ "$pos" = "2" ] && [ -z "$neg" ]; then echo "N0 ok"; else echo "N0 blind pos=${pos} neg=${neg}"; return; fi
    "$WI" update --db "$db" --id WIT-002 --title "two ${tag} edited" >/dev/null 2>&1
    out="$(q "$db" "select created_at from items where atm_id='WIT-002'")"
    if [ "$out" = "$KNOWN" ]; then echo "C0 ok"; else echo "C0 blind created_at=${out}"; return; fi
    "$WI" close WIT-001 --db "$db" --status obsolete --evidence "$ev" >/dev/null 2>&1
    out="$(q "$db" "select current_location||'@'||created_at from items where atm_id='WIT-001'")"
    if [ "$out" = "Fixed@${KNOWN}" ]; then echo "C1 preserved"; else echo "C1 REWRITTEN ${out}"; fi
    "$WI" sync db-to-md --db "$db" --out-issues "${STATION}/${tag}.Issues.md" --out-fixed "${STATION}/${tag}.Fixed.md" >/dev/null 2>&1
    "$WI" sync md-to-db --db "$db" --issues "${STATION}/${tag}.Issues.md" --fixed "${STATION}/${tag}.Fixed.md" >/dev/null 2>&1
    out="$(q "$db" "select atm_id||'@'||created_at from items order by 1" | tr '\n' ' ')"
    if [ "$out" = "WIT-001@${KNOWN} WIT-002@${KNOWN} " ]; then echo "S1 preserved"; else echo "S1 REWRITTEN ${out}"; fi
}

run1="$(observe a)"; run2="$(observe b)"
for leg in N0 C0; do
    if printf '%s\n' "$run1" | grep -q "^${leg} ok$"; then ok "${leg}: control -- $( [ "$leg" = N0 ] && echo 'the instrument reads the known creation time and finds no row for an id that cannot exist' || echo 'an in-place update keeps the row and its created_at')"; else bad "${leg}: control failed" "$(printf '%s\n' "$run1" | grep "^${leg} " | head -1)"; fi
done
if printf '%s\n' "$run1" | grep -q '^C1 preserved$'; then ok "A0: close keeps items.created_at (the closed row still carries the known creation time)"; else bad "A0: close did not keep items.created_at" "$(printf '%s\n' "$run1" | grep '^C1 ' | head -1)"; fi
if printf '%s\n' "$run1" | grep -q '^S1 preserved$'; then ok "A1: a db-to-md / md-to-db round trip keeps every items.created_at"; else bad "A1: the sync round trip rewrote items.created_at" "$(printf '%s\n' "$run1" | grep '^S1 ' | head -1)"; fi
if [ "$(printf '%s\n' "$run1" | sed 's/ .*//')" = "$(printf '%s\n' "$run2" | sed 's/ .*//')" ] && [ "$(printf '%s\n' "$run1" | cut -d' ' -f2)" = "$(printf '%s\n' "$run2" | cut -d' ' -f2)" ]; then ok "N1: the observation is repeatable in a second fresh database"; else bad "N1: the observation is not repeatable" "first=[$(printf '%s' "$run1" | tr '\n' ';')] second=[$(printf '%s' "$run2" | tr '\n' ';')]"; fi

echo ""
if [ "$fail" -eq 0 ]; then
    echo "VERDICT: PASS (${pass} assertions; the built engine binary was driven against real SQLite databases)"
    exit 0
fi
echo "VERDICT: FAIL (${fail} of $((pass + fail)) assertions failed)"
exit 1
