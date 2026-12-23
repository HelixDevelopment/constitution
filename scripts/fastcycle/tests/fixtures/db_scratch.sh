#!/bin/sh
# shellcheck shell=sh
# Purpose : sourced helper for fastcycle tests that READ the tracker database (docs/workable_items.db). The tracker is a WAL-mode
#           database: even `sqlite3 -readonly <file>` on the live file creates <file>-shm and <file>-wal beside it, which dirties the
#           checkout and, worse, lets a test delete or disturb another process's live WAL. A test therefore queries a COPY.
#           fc_db_copy <db>       prints the path of a fresh temp copy of <db> (never touches <db> except to read its bytes); returns 1
#                                 and prints nothing when the copy cannot be made, so the caller must not fall back to the live file.
#           fc_db_copy_rm <path>  removes that copy and the -shm / -wal / -journal files that reading the copy may have created
#                                 beside it. It removes exactly those four paths and nothing else; it refuses an empty argument and any name whose
#                                 last component does not match fc_dbcopy.?????? (what fc_db_copy creates), so a live DB path is never deleted.
# Limit   : a copy is NOT a guaranteed consistent snapshot of a database that another process is writing: `cp` of the main file
#           alone misses rows that exist only in a live WAL and can capture a torn page. fc_db_copy therefore runs
#           PRAGMA integrity_check on each copy (the check itself only touches the copy) and retries up to 5 times; when no copy passes,
#           it returns 1 and the caller reports BLIND. A passing copy is a consistent view of the main file at some moment, not the
#           very latest commit: fine for a collision check on synthetic ids, wrong for a test that must see the latest row.
#           (A sqlite `.backup` would open the live file and create the sidecars this helper exists to avoid.)
# Test    : scripts/fastcycle/tests/test_db_scratch_no_sidecars.sh (the helper itself, and every reader that uses it).
# Shell   : plain POSIX sh.
fc_db_copy() {
  [ -n "${1:-}" ] && [ -f "$1" ] || return 1
  command -v sqlite3 >/dev/null 2>&1 || return 1
  _fcdb_try=0
  while [ "$_fcdb_try" -lt 5 ]; do
    _fcdb_try=$((_fcdb_try + 1))
    _fcdb_dst=$(mktemp "${TMPDIR:-/tmp}/fc_dbcopy.XXXXXX") || return 1
    if cp -- "$1" "$_fcdb_dst" && [ "$(sqlite3 -readonly "$_fcdb_dst" 'PRAGMA integrity_check;' 2>/dev/null)" = "ok" ]; then
      rm -f -- "$_fcdb_dst-shm" "$_fcdb_dst-wal" "$_fcdb_dst-journal"
      printf '%s\n' "$_fcdb_dst"; unset _fcdb_dst _fcdb_try; return 0
    fi
    fc_db_copy_rm "$_fcdb_dst"
  done
  unset _fcdb_dst _fcdb_try; return 1
}
fc_db_copy_rm() {
  [ -n "${1:-}" ] || return 1
  case "${1##*/}" in
    fc_dbcopy.??????) rm -f -- "$1" "$1-shm" "$1-wal" "$1-journal" ;;
    *) return 1 ;;
  esac
}
