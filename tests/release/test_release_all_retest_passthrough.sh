#!/usr/bin/env bash
# tests/release/test_release_all_retest_passthrough.sh -- HELIX_RETEST_ENV_PASSTHROUGH in scripts/release/release_all.sh
# (CON-PENDING-OPERATOR-DECISIONS-1223, review N4): unset or empty => the retest launch carries exactly `--include-heavy`; set =>
# exactly one more pair `--env-passthrough <path>` with the path as ONE argument (also with blanks in it); the retest evidence
# record names the out-of-tree file (base name + sha256) and never its contents, and keeps its old shape when the variable is unset.
# Oracle: SPECIFIED (the variable contract in docs/scripts/release_all.md) + DERIVED (a recorder script that prints its argv).
# The functions and the launch line are EXTRACTED from the real script text (RELEASE_ALL_SRC overrides it for the paired mutants,
# tests/release/test_release_all_retest_passthrough_mutations.sh). head_commit, say and die are the only stand-ins (unit class, section 11.4.289).
# Every failing check prints a line that starts with `FAIL `. Exit 0 iff all pass.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
SRC=${RELEASE_ALL_SRC:-$HERE/scripts/release/release_all.sh}
[ -f "$SRC" ] || { echo "FAIL setup: $SRC missing"; exit 2; }
T=$(mktemp -d "${TMPDIR:-/tmp}/ra_retest_pt.XXXXXX") || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
trap 'TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1' EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (want '$3' got '$2')"; fi; }
fn(){ sed -n "/^$1() {/,/^}/p" "$SRC"; }
[ -n "$(fn retest_pt_args)" ] && [ -n "$(fn record_retest_pass)" ] || { echo "FAIL setup: functions not found in $SRC"; exit 2; }
LAUNCH=$(grep -m1 -F 'scripts/run_full_suite.sh" --include-heavy' "$SRC" | sed -e 's/^[[:space:]]*if //' -e 's/ >"\$RUN_TMP".*$//')
[ -n "$LAUNCH" ] || { echo "FAIL setup: launch line not found"; exit 2; }
# the real CALL SITE: the non-comment lines between the `say "heavy retest` line and the launch line of the script (a removed call fails here)
CALLSITE=$(sed -n '/say "heavy retest/,/scripts\/run_full_suite.sh" --include-heavy/p' "$SRC" | sed -e '1d;$d' | grep -vE '^[[:space:]]*#')
{ fn retest_pt_args; fn record_retest_pass; } > "$T/fns.sh"
mkdir -p "$T/proj/scripts"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "$RECORD"\n' > "$T/proj/scripts/run_full_suite.sh"
launch(){ # launch <pt-or-UNSET> : the argv the runner receives, one per line, in $T/argv
  : > "$T/argv"
  ( set -u; PROJECT_ROOT="$T/proj"; RECORD="$T/argv"; export RECORD
    if [ "$1" = UNSET ]; then unset HELIX_RETEST_ENV_PASSTHROUGH; else HELIX_RETEST_ENV_PASSTHROUGH=$1; fi
    . "$T/fns.sh"; eval "$CALLSITE"; eval "$LAUNCH" ) ; }
launch UNSET; chk "unset: the runner gets exactly --include-heavy" "$(tr '\n' '|' < "$T/argv")" "--include-heavy|"
launch "";    chk "empty: the runner gets exactly --include-heavy" "$(tr '\n' '|' < "$T/argv")" "--include-heavy|"
launch "/out/of tree/pt.tsv"; chk "set: one --env-passthrough pair, the path stays ONE argument (blanks included)" "$(tr '\n' '|' < "$T/argv")" "--include-heavy|--env-passthrough|/out/of tree/pt.tsv|"
evid(){ # evid <pt-or-UNSET> [after-hook] -> evidence JSON in $T/ev.json. The call site runs BEFORE the (simulated) hours-long run,
        # <after-hook> (a command string) runs between the call site and record_retest_pass, like an edit during the run.
  rm -f "$T/ev.json"
  ( head_commit(){ echo abc1234; }; say(){ :; }; die(){ echo "die $*" >&2; exit 1; }
    PROJECT_ROOT="$T/proj"; RELEASE_EVIDENCE_DIR="$T"; RETEST_EVIDENCE="$T/ev.json"
    if [ "$1" = UNSET ]; then unset HELIX_RETEST_ENV_PASSTHROUGH; else HELIX_RETEST_ENV_PASSTHROUGH=$1; fi
    . "$T/fns.sh"; eval "$CALLSITE"; [ -z "${2:-}" ] || eval "$2"; record_retest_pass ); }
evid UNSET
chk "unset: the evidence record keeps its old shape (no passthrough fields)" "$(grep -c passthrough "$T/ev.json")" "0"
printf 'var\tFSR_SECRETLOOKING_CONTENT_77\n' > "$T/my pt.tsv"
evid "$T/my pt.tsv"
chk "set: the evidence record names the file (base name, sanitised)" "$(grep -c '"passthrough_file":"mypt.tsv"' "$T/ev.json")" "1"
chk "set: the evidence record carries the file sha256" "$(grep -c "\"passthrough_sha256\":\"$(sha256sum "$T/my pt.tsv" | cut -d' ' -f1)\"" "$T/ev.json")" "1"
chk "set: the file CONTENTS are never recorded" "$(grep -c FSR_SECRETLOOKING_CONTENT_77 "$T/ev.json")" "0"
chk "set: the evidence record is still one JSON object (python parses it)" "$(python3 -I -c 'import json,sys; print(sorted(json.load(open(sys.argv[1]))))' "$T/ev.json")" "['at', 'commit', 'passthrough_file', 'passthrough_sha256', 'rc', 'suite']"
evid "$T/absent.tsv"
chk "set to a missing file: no passthrough fields (nothing to hash)" "$(grep -c passthrough "$T/ev.json")" "0"
# R5: a path with a backslash or a quote gives valid JSON, the right hash and a sanitised name; the hash is taken BEFORE the run
printf 'var\tFSR_B\n' > "$T/a\\b\"q.tsv"
evid "$T/a\\b\"q.tsv"
chk "backslash and quote in the path: the record parses as JSON with the five fields" "$(python3 -I -c 'import json,sys; print(sorted(json.load(open(sys.argv[1]))))' "$T/ev.json" 2>&1)" "['at', 'commit', 'passthrough_file', 'passthrough_sha256', 'rc', 'suite']"
chk "backslash in the path: the sha256 is the hash of the bytes (no backslash prefix)" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["passthrough_sha256"])' "$T/ev.json" 2>&1)" "$(sha256sum < "$T/a\\b\"q.tsv" | cut -d' ' -f1)"
chk "backslash and quote in the path: the file name is sanitised" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["passthrough_file"])' "$T/ev.json" 2>&1)" "abq.tsv"
printf 'var\tFSR_ORIG\n' > "$T/run.tsv"; want=$(sha256sum < "$T/run.tsv" | cut -d' ' -f1)
evid "$T/run.tsv" "printf 'var\\tFSR_EDITED\\n' > '$T/run.tsv'"
chk "the file edited during the run: the record keeps the hash from BEFORE the run" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["passthrough_sha256"])' "$T/ev.json" 2>&1)" "$want"
printf 'var\tFSR_ORIG\n' > "$T/run.tsv"
evid "$T/run.tsv" "rm -f '$T/run.tsv'"
chk "the file removed during the run: the record still names it and keeps the hash" "$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["passthrough_file"], d["passthrough_sha256"]==sys.argv[2])' "$T/ev.json" "$want" 2>&1)" "run.tsv True"
# F6 (review of PR 118): an inherited note is reset, and a path that is not a regular file leaves no note
RETEST_PT_NOTE=',"stale":"x"' evid UNSET
chk "an inherited RETEST_PT_NOTE does not leak into the record when the variable is unset" "$(grep -c stale "$T/ev.json")" "0"
mkdir -p "$T/adir"
evid "$T/adir"
chk "a passthrough path that is a directory: no file or hash fields in the record" "$(grep -c passthrough_ "$T/ev.json")" "0"
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
