#!/usr/bin/env bash
# Regression for §11.4.287 in tests/jev/lib_assert.sh: _jev_cleanup_fixtures used an unguarded
#   rm -rf -- "$d"        (d from the _JEV_FIXTURE_DIRS array)
# so a stray "/" , a relative path, a home directory (or its ancestor) or any directory outside the temp roots
# reaching the array was deleted. The cleanup must skip those with a warning, still remove a real fixture dir,
# and always return 0.
#
# Refusal cases run with a RECORDING `rm` function (never deletes) so this test can never hurt the host even
# against the old, unguarded code (RED). The removal cases use the real rm on a directory made here.
# The library under test is $JEV_LIB_UNDER_TEST (the paired mutation points it at a sabotaged copy).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# read the override BEFORE sourcing: lib_assert.sh scrubs every JEV_* variable from the environment when sourced
LIB="${JEV_LIB_UNDER_TEST:-$HERE/lib_assert.sh}"
# shellcheck source=lib_assert.sh
. "$HERE/lib_assert.sh"
SB="$(mktemp -d)"; : "${SB:?}"; trap 'rm -rf -- "${SB:?}"' EXIT
ROOT="$SB/root"; FAKEHOME="$ROOT/fakehome"; mkdir -p "$ROOT" "$FAKEHOME"

# run_cleanup <rmlog|-> <entry>... : source the lib under test with HOME=$FAKEHOME and TMPDIR=$ROOT, load the entries
# into _JEV_FIXTURE_DIRS, run the cleanup, print its rc on the last line. rmlog: file receiving every rm argv ("-" = real rm).
run_cleanup() {
  local rmlog="$1"; shift
  (
    export HOME="$FAKEHOME" TMPDIR="$ROOT"
    # shellcheck disable=SC1090
    . "$LIB"
    [ "$rmlog" = "-" ] || rm() { printf '%s\n' "$*" >> "$rmlog"; }
    _JEV_FIXTURE_DIRS=("$@")
    _jev_cleanup_fixtures 2>"$SB/stderr"; echo "rc=$?"
  ) | tail -n1
}

# 1. empty entry: nothing removed, rc 0
: > "$SB/rm1.log"; out="$(run_cleanup "$SB/rm1.log" "")"
assert_eq "rc=0" "$out" "empty entry: cleanup returns 0"
assert_eq "0" "$(wc -l < "$SB/rm1.log" | tr -d ' ')" "empty entry: rm never called"

# 2. relative path (a real directory in the cwd is NOT removed, rm not called)
mkdir -p "$SB/cwd/rel"; : > "$SB/rm2.log"
out="$(cd "$SB/cwd" && run_cleanup "$SB/rm2.log" "rel")"
assert_eq "rc=0" "$out" "relative path: cleanup returns 0"
assert_eq "0" "$(wc -l < "$SB/rm2.log" | tr -d ' ')" "relative path: rm never called"

# 3. the filesystem root is refused
: > "$SB/rm3.log"; out="$(run_cleanup "$SB/rm3.log" "/")"
assert_eq "rc=0" "$out" "root: cleanup returns 0"
assert_eq "0" "$(wc -l < "$SB/rm3.log" | tr -d ' ')" "root '/': rm never called"

# 4. the (sandbox) home and its ancestor are refused although they sit under the temp root
: > "$SB/rm4.log"; out="$(run_cleanup "$SB/rm4.log" "$FAKEHOME" "$ROOT")"
assert_eq "rc=0" "$out" "home + ancestor of home: cleanup returns 0"
assert_eq "0" "$(wc -l < "$SB/rm4.log" | tr -d ' ')" "home dir and its ancestor: rm never called"

# 5. an existing directory outside every temp root is refused
: > "$SB/rm5.log"; out="$(run_cleanup "$SB/rm5.log" "/usr")"
assert_eq "rc=0" "$out" "outside temp roots: cleanup returns 0"
assert_eq "0" "$(wc -l < "$SB/rm5.log" | tr -d ' ')" "dir outside the temp roots (/usr): rm never called"

# 6. a path with '..' that escapes the temp root is refused
: > "$SB/rm6.log"; out="$(run_cleanup "$SB/rm6.log" "$ROOT/../..")"
assert_eq "0" "$(wc -l < "$SB/rm6.log" | tr -d ' ')" "dotdot escape of the temp root: rm never called"

# 7. a normal fixture dir under the temp root IS removed (real rm), siblings untouched, rc 0
mkdir -p "$ROOT/fx1/home/.cfg" "$ROOT/keep"; : > "$ROOT/fx1/home/.cfg/f"; : > "$ROOT/keep/f"
out="$(run_cleanup - "$ROOT/fx1")"
assert_eq "rc=0" "$out" "normal fixture dir: cleanup returns 0"
assert_file_absent "$ROOT/fx1" "normal fixture dir under the temp root is removed"
assert_file_exists "$ROOT/keep/f" "a sibling directory is untouched"

# 8. a mixed list: refusals do not stop the valid entry from being removed
mkdir -p "$ROOT/fx2"
out="$(run_cleanup - "" "/" "relative" "$ROOT/fx2")"
assert_eq "rc=0" "$out" "mixed list: cleanup returns 0"
assert_file_absent "$ROOT/fx2" "mixed list: the valid entry is still removed"

# 9. a refusal says so on stderr (not silent)
: > "$SB/rm9.log"; run_cleanup "$SB/rm9.log" "/" >/dev/null
assert_contains "$SB/stderr" "refus" "a refused entry is reported on stderr"

finish
