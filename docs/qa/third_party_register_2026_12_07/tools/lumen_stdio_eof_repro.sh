#!/usr/bin/env bash
# lumen_stdio_eof_repro.sh — live reproduction of TP-03 (ory/lumen `stdio` exits 1 on stdin EOF).
#
# Purpose
#   Re-runs the exact sequence recorded in lumen_stdio_eof_repro.txt: one MCP `initialize` request is
#   written to `lumen stdio` and stdin reaches EOF at once (three runs), then a control run keeps stdin
#   open for 3 seconds after the request. The defect signature is: exit 1, 0 bytes on stdout, stderr
#   "Error: server is closing: EOF". The control must exit 0 with a reply on stdout.
# Usage
#   lumen_stdio_eof_repro.sh [PLUGIN_RUN]
#     PLUGIN_RUN  path of the Lumen plugin launcher; default: the 0.0.42 launcher in the shared
#                 Claude plugin cache (~/.claude-shared/plugins/cache/claude-plugins-official/lumen/0.0.42/scripts/run)
# Outputs
#   one line per run on stdout (exit code, stdout byte count, first 120 stderr characters)
# Side-effects
#   creates a throw-away project directory under ${TMPDIR:-/tmp} (one Go file) and removes it on exit
# Exit
#   0 when the four runs completed (whatever they showed); 2 when the launcher is missing
set -u
RUN="${1:-$HOME/.claude-shared/plugins/cache/claude-plugins-official/lumen/0.0.42/scripts/run}"
if [ ! -x "$RUN" ]; then
  echo "launcher not found or not executable: $RUN" >&2
  exit 2
fi
P=$(mktemp -d "${TMPDIR:-/tmp}/lumen_eof_XXXXXX") || exit 2
trap 'rm -rf -- "${P:?}"' EXIT
printf 'package x\n' > "${P:?}/x.go"
cd "${P:?}" || exit 2
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"tp-r2-probe","version":"0"}}}'
date -u +%Y-%m-%dT%H:%M:%SZ
echo "plugin_run_sha256=$(sha256sum "$RUN" | cut -d' ' -f1)"
for i in 1 2 3; do
  printf '%s\n' "$INIT" | timeout 30 "$RUN" stdio > "out_eof_$i.txt" 2> "err_eof_$i.txt"
  rc=$?
  echo "eof_run_$i exit=$rc stdout_bytes=$(wc -c < "out_eof_$i.txt") stderr=$(tr '\n' ' ' < "err_eof_$i.txt" | cut -c1-120)"
done
( printf '%s\n' "$INIT"; sleep 3 ) | timeout 30 "$RUN" stdio > out_open.txt 2> err_open.txt
rc=$?
echo "open_then_close exit=$rc stdout_bytes=$(wc -c < out_open.txt) stderr=$(tr '\n' ' ' < err_open.txt | cut -c1-120)"
exit 0
