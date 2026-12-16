#!/usr/bin/env bash
# record_custody_pairs_path_scrub_test.sh — what record_custody_pairs.sh writes
# is tracked evidence: no field of red.txt, green.txt or the store rows may hold
# the repository root's absolute path or the local account name (CON-584).
#
# Purpose:  runs the REAL recorder (runtime class, then artifact class) against
#           a fixture store, with the repository root and a fake account name
#           injected into every channel it records: the probe command, the probe
#           output, both guard invocations, the guard output and the artifact path.
# Usage:    record_custody_pairs_path_scrub_test.sh
#           CUSTODY_RECORDER=<file> names another recorder (to reproduce a RED).
# Exit:     0 all checks pass · 1 a check failed · 2 environment error.
# Side effects: writes only inside one mktemp directory, removed on exit.
# Dependencies: bash, python3, sqlite3, git, sha256sum.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RECORDER="${CUSTODY_RECORDER:-$HERE/record_custody_pairs.sh}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/custody_scrub.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
FAKE=fixtureacct
fail=0
ok() { echo "ok      $*"; }
bad() { echo "NOT ok  $*"; fail=1; }

fixture() { # $1 = directory
    mkdir -p "$1/evidence" "$1/prefix" "$1/fixed" || exit 2
    sqlite3 "$1/custody.db" < "$HERE/custody_schema.sql" || exit 2
    # the real store carries this column (added in place); the schema file does not
    sqlite3 "$1/custody.db" "ALTER TABLE verdicts ADD COLUMN evidence_sha256 TEXT;" || exit 2
    cat > "$1/custody.conf" <<CONF
custody_db = $1/custody.db
evidence_dir = $1/evidence
CONF
    printf 'PRE-FIX\n' > "$1/prefix/deployed-artifact"
    printf 'FIXED\n' > "$1/fixed/deployed-artifact"
    for t in prefix fixed; do
        cat > "$1/$t/guard" <<GUARD
#!/usr/bin/env bash
echo "note: ran \$* from $ROOT/scripts, cache /home/$FAKE/.cache"
if grep -q PRE-FIX "\$(dirname "\$0")/deployed-artifact"; then echo "FAIL [p]: bad"; exit 1; fi
echo "PASS [p]: good"
GUARD
    done
    cat > "$1/probe.sh" <<PROBE
#!/usr/bin/env bash
phase="\${@: -1}"
t="$1/fixed"; [ "\$phase" = red ] && t="$1/prefix"
printf 'target=RIG-%s\n' "\$(basename "\$t")"
printf 'fingerprint=%s\n' "\$(sha256sum "\$t/deployed-artifact" | cut -d' ' -f1)"
printf 'guard_cmd=bash %s/guard $ROOT/scripts /media/$FAKE/disk\n' "\$t"
printf 'log=$ROOT/x.log /home/$FAKE/y.log\n'
PROBE
}

record() { # $1 = fixture dir, rest = recorder arguments
    local d="$1"; shift
    env HELIX_LOCAL_USER="$FAKE" CUSTODY_ROOT="$ROOT" CUSTODY_CONFIG="$d/custody.conf" \
        bash "$RECORDER" --item CON-260 "$@" > "$d/out.log" 2>&1
}

check() { # $1 = fixture dir, $2 = label
    local d="$1" label="$2" f
    sqlite3 "$d/custody.db" .dump > "$d/dump.sql" || exit 2
    for f in "$d/evidence/CON-260/red.txt" "$d/evidence/CON-260/green.txt" "$d/dump.sql"; do
        if [ ! -s "$f" ]; then bad "$label: ${f##*/} was not written"; continue; fi
        # the fixture's own path lies outside the repository root
        if grep -qF -- "$ROOT/" "$f"; then
            bad "$label: ${f##*/} holds the repository root: $(grep -F -- "$ROOT/" "$f" | cut -d: -f1 | head -3 | tr '\n' ' ')"
        else ok "$label: ${f##*/} holds no repository root"; fi
        if grep -qi -- "$FAKE" "$f"; then
            bad "$label: ${f##*/} holds the account name: $(grep -i -- "$FAKE" "$f" | cut -d: -f1 | head -3 | tr '\n' ' ')"
        else ok "$label: ${f##*/} holds no account name"; fi
    done
    while IFS='|' read -r p h; do
        [ "$(sha256sum "$p" 2>/dev/null | cut -d' ' -f1)" = "$h" ] && ok "$label: ${p##*/} matches its stored sha256" \
            || bad "$label: ${p##*/} does not match its stored sha256"
    done < <(sqlite3 "$d/custody.db" "select evidence_path, evidence_sha256 from verdicts")
}

R="$TMP/runtime"; fixture "$R"
record "$R" --runtime-probe "env REPO=$ROOT/scripts OWNER=/home/$FAKE bash $R/probe.sh" || bad "runtime: recorder exit $?: $(tail -2 "$R/out.log")"
check "$R" runtime
for key in guard_invocation ctl_guard_invocation runtime_probe; do
    grep -q "^$key:.*guard\|^$key:.*probe.sh" "$R/evidence/CON-260/red.txt" && ok "runtime: red.txt still records $key" \
        || bad "runtime: red.txt lost $key"
done

A="$TMP/artifact"; fixture "$A"
record "$A" --artifact "$ROOT/scripts/fastcycle/tokens/dispatch_stamp.sh" || bad "artifact: recorder exit $?: $(tail -2 "$A/out.log")"
check "$A" artifact
grep -q "^artifact_identity: *scripts/fastcycle/tokens/dispatch_stamp.sh.sha256:" "$A/evidence/CON-260/red.txt" \
    && ok "artifact: identity is repository-relative and keeps its hash" || bad "artifact: identity is not repository-relative"

[ "$fail" -eq 0 ] && echo "RESULT PASS" || echo "RESULT FAIL"
exit "$fail"
