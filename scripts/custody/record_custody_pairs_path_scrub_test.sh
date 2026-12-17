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
#           Sinks covered: both evidence files, every column of both store
#           tables (.dump), and everything printed. Channels covered: probe
#           command, probe target/fingerprint/guard command/extra output, guard
#           output, artifact path, evidence_dir, config path, argument errors.
#           Encoded spellings of the name (base64, hex, UTF-16) are NOT covered.
# Exit:     0 all checks pass · 1 a check failed · 2 environment error.
# Side effects: writes only inside one mktemp directory, removed on exit.
# Dependencies: bash, python3, sqlite3, git, sha256sum.
set -uo pipefail
# §11.4.201: an ambient repository-locating GIT_* variable must not redirect git
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RECORDER="${CUSTODY_RECORDER:-$HERE/record_custody_pairs.sh}"
# The recorder refuses an evidence_dir under a home directory, so the fixtures
# must not follow a TMPDIR that points into one.
BASE="$(cd -- "${TMPDIR:-/tmp}" && pwd -P)" || exit 2
for h in "${HOME:-}" "$(getent passwd "$(id -u)" | cut -d: -f6)"; do
    [ -n "$h" ] && h="$(cd -- "$h" 2>/dev/null && pwd -P)" || continue
    [ "$h" != / ] && case "$BASE/" in "$h"/*) BASE=/tmp ;; esac
done
TMP="$(mktemp -d "$BASE/custody_scrub.XXXXXX")" || exit 2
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

# the account name in every value the probe supplies: target, fingerprint, command
named_probe() { # $1 = fixture dir
    sed -i -e "s/^printf 'target=RIG-%s\\\\n'/printf 'target=RIG-$FAKE-%s\\\\n'/" \
        -e "s/^printf 'fingerprint=%s\\\\n'/printf 'fingerprint=$FAKE-%s\\\\n'/" "$1/probe.sh" || exit 2
    grep -q "target=RIG-$FAKE" "$1/probe.sh" && grep -q "fingerprint=$FAKE" "$1/probe.sh" || exit 2
}

printed() { # $1 = label, $2 = file holding stdout and stderr of a run
    if [ ! -s "$2" ]; then bad "$1: nothing was printed"; return; fi
    # the first 8 characters too: a truncated value can cut the name in half
    if grep -qi -- "${FAKE:0:8}" "$2"; then bad "$1: the printed output holds the account name"
    else ok "$1: the printed output holds no account name"; fi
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
    printed "$label" "$d/out.log"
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

N="$TMP/named-probe"; fixture "$N"; named_probe "$N"
record "$N" --runtime-probe "env OWNER=/home/$FAKE bash $N/probe.sh" || bad "named probe: recorder exit $?: $(tail -2 "$N/out.log")"
check "$N" "named probe"

# an evidence_dir whose path holds the name cannot be rewritten (the stored path
# would not resolve), so the run is refused with nothing written
D="$TMP/evdir"; fixture "$D"
sed -i "s|^evidence_dir = .*|evidence_dir = $D/home-$FAKE/evidence|" "$D/custody.conf" || exit 2
record "$D" --runtime-probe "bash $D/probe.sh"; rc=$?
[ "$rc" -eq 2 ] && ok "evidence_dir: refused with exit 2" || bad "evidence_dir: exit $rc, want 2"
[ ! -e "$D/home-$FAKE" ] && ok "evidence_dir: no file was written" || bad "evidence_dir: files were written"
rows="$(sqlite3 "$D/custody.db" 'select (select count(*) from verdicts) + (select count(*) from guard_registry)')"
[ "$rows" = 0 ] && ok "evidence_dir: no store row was written" || bad "evidence_dir: $rows store rows were written"
printed "evidence_dir" "$D/out.log"

# argument and configuration errors print what the caller typed
record "$D" "--no-such-$FAKE"; printed "unknown argument" "$D/out.log"
record "$D" --item "$FAKE"; printed "undeclared item" "$D/out.log"
record "$D" --evidence-class "$FAKE"; printed "bad class" "$D/out.log"
record "$D" --artifact "/no/$FAKE/file"; printed "missing artifact" "$D/out.log"
env HELIX_LOCAL_USER="$FAKE" CUSTODY_ROOT="$ROOT" CUSTODY_CONFIG="$D/$FAKE.conf" \
    bash "$RECORDER" --item CON-260 > "$D/out.log" 2>&1; printed "missing config" "$D/out.log"

[ "$fail" -eq 0 ] && echo "RESULT PASS" || echo "RESULT FAIL"
exit "$fail"
