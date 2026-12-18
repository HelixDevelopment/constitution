#!/usr/bin/env bash
# Behavioural test of scripts/lib/tmp_root_for_tests.sh (review R2-1): the "temp root under home" predicate is the PASSWD
# home (what the pi harness uses), not $HOME; a TMPDIR outside it is kept; otherwise the sanctioned work-data location
# is used, after a free-space floor and byte-budget check. UNIT-CLASS; creates only small directories and removes them.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$HERE/../../scripts/lib/tmp_root_for_tests.sh"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $1"; }
ko()  { fail=$((fail+1)); echo "FAIL $1"; }
PWH="$(getent passwd "$(id -u)" | cut -d: -f6)"; : "${PWH:?}"
BOX="$(mktemp -d /var/tmp/ttr_test.XXXXXX)"; : "${BOX:?}"
cleanup() { case "${BOX:?}" in /var/tmp/ttr_test.*) rm -rf -- "${BOX:?}" ;; esac; [ -n "${PWT:-}" ] && case "$PWT" in "$PWH"/*) rm -rf -- "${PWT:?}" ;; esac; }
trap cleanup EXIT
mkdir -p "$BOX/fakehome/tmp" "$BOX/work"
PWT="$(mktemp -d "$PWH/.cache/ttr_pw.XXXXXX" 2>/dev/null || mktemp -d "$PWH/ttr_pw.XXXXXX")"
[ -f "$LIB" ] || { ko "library missing: $LIB"; echo "pass=$pass fail=$fail"; exit 1; }
run() { env -i PATH="$PATH" "$@" bash "$LIB" tst_ 1048576 2>"$BOX/err"; }
under() { case "$(realpath -m "$1")/" in "$(realpath -m "$2")"/*) return 0;; esac; return 1; }

# 1 operator TMPDIR outside the passwd home is KEPT even when $HOME is fake and TMPDIR is under $HOME (runner shape)
d="$(run HOME="$BOX/fakehome" TMPDIR="$BOX/fakehome/tmp" STORAGE_FLOOR_MIN_BYTES=1024)"; rc=$?
[ $rc = 0 ] && under "$d" "$BOX/fakehome/tmp" && [ -d "$d" ] && ok "kept: TMPDIR=\$HOME/tmp with a fake HOME stays" || ko "kept ($rc,$d)"
# 2 reverse: fake HOME, TMPDIR under the PASSWD home -> redirected (not under passwd home, not /tmp)
d="$(run HOME="$BOX/fakehome" TMPDIR="$PWT" HELIX_WORK_DIR="$BOX/work" STORAGE_FLOOR_MIN_BYTES=1024)"; rc=$?
[ $rc = 0 ] && ! under "$d" "$PWH" && under "$d" "$BOX/work" && [ -d "$d" ] && ok "redirect: TMPDIR under passwd home goes to the work-data dir" || ko "redirect ($rc,$d)"
# 3 TMPDIR=/tmp is redirected (the sandbox puts a tmpfs over /tmp)
d="$(run HOME="$BOX/fakehome" TMPDIR=/tmp HELIX_WORK_DIR="$BOX/work" STORAGE_FLOOR_MIN_BYTES=1024)"; rc=$?
[ $rc = 0 ] && ! under "$d" /tmp && ok "redirect: /tmp" || ko "/tmp ($rc,$d)"
# 4 free-space floor violated -> refused, nothing created
n0="$(ls "$BOX/work" | wc -l)"
d="$(run HOME="$BOX/fakehome" TMPDIR="$PWT" HELIX_WORK_DIR="$BOX/work" STORAGE_FLOOR_MIN_BYTES=999999999999999)"; rc=$?
[ $rc != 0 ] && [ -z "$d" ] && [ "$(ls "$BOX/work" | wc -l)" = "$n0" ] && ok "floor violated: refused, no directory made" || ko "floor ($rc,$d)"
# 5 byte budget larger than free-above-floor -> refused
d="$(env -i PATH="$PATH" HOME="$BOX/fakehome" TMPDIR="$BOX/fakehome/tmp" STORAGE_FLOOR_MIN_BYTES=1024 bash "$LIB" tst_ 999999999999999 2>/dev/null)"; rc=$?
[ $rc != 0 ] && [ -z "$d" ] && ok "budget above free space: refused" || ko "budget ($rc,$d)"
# 6 no floor declared by the caller still has the library's declared default (never unchecked): refused when it cannot be met
d="$(env -i PATH="$PATH" HOME="$BOX/fakehome" TMPDIR="$BOX/fakehome/tmp" TTR_DEFAULT_FLOOR_BYTES=999999999999999 bash "$LIB" tst_ 1024 2>/dev/null)"; rc=$?
[ $rc != 0 ] && [ -z "$d" ] && ok "default floor applies when none is exported" || ko "default floor ($rc,$d)"
# 7 control needle: a directory under the passwd home really is classified as under it
under "$PWT" "$PWH" && ! under "$BOX" "$PWH" && ok "control needle: predicate separates the two" || ko "needle"
echo "pass=$pass fail=$fail"; [ $fail = 0 ]
