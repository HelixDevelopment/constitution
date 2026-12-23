#!/bin/sh
# shellcheck shell=sh
# Purpose : sourced helper for fastcycle tests that READ the tracker database (docs/workable_items.db). The tracker is a WAL-mode
#           database: even `sqlite3 -readonly <file>` on the live file creates <file>-shm and <file>-wal beside it, which dirties the
#           checkout and, worse, lets a test delete or disturb another process's live WAL. A test therefore queries a COPY.
#           fc_db_copy <db>       prints the path of a fresh temp copy of <db> (never touches <db> except to read its bytes); returns 1
#                                 and prints nothing when the copy cannot be made, so the caller must not fall back to the live file.
#           fc_db_copy_rm <path>  removes that copy and the -shm / -wal / -journal files that reading the copy may have created
#                                 beside it. It removes exactly those four paths and nothing else, and refuses an empty argument.
# Limit   : a copy does not contain rows that exist only in a live WAL (a point-in-time view of the main file): fine for a
#           collision check on synthetic ids, wrong for a test that must see the very latest commit.
# Test    : scripts/fastcycle/tests/test_db_scratch_no_sidecars.sh (the helper itself, and every reader that uses it).
# Shell   : plain POSIX sh.
fc_db_copy() {
  [ -n "${1:-}" ] && [ -f "$1" ] || return 1
  _fcdb_dst=$(mktemp "${TMPDIR:-/tmp}/fc_dbcopy.XXXXXX") || return 1
  if cp -- "$1" "$_fcdb_dst"; then printf '%s\n' "$_fcdb_dst"; unset _fcdb_dst; return 0; fi
  rm -f -- "$_fcdb_dst"; unset _fcdb_dst; return 1
}
fc_db_copy_rm() {
  [ -n "${1:-}" ] || return 1
  rm -f -- "$1" "$1-shm" "$1-wal" "$1-journal"
}
