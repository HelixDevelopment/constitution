#!/usr/bin/env bash
# Purpose:  The recorded masking step for the round-5 landing evidence of the -pre-N grammar item (CON-2021): copy the
#           raw run outputs into this directory with the scratch root and the local user name masked, then
#           write SHA256SUMS over the masked files. Masking by hand inside a machine-produced file is what
#           review round 2 flagged (R2-8); this script is the only writer of the files it lists.
# Usage:    bash mask_and_hash.sh RAW_DIR SCRATCH_ROOT FILE...
#           RAW_DIR      directory holding the raw outputs (written by the run commands in README.md)
#           SCRATCH_ROOT the scratch path to mask as <SCRATCH>
#           FILE...      the raw file names to publish here
# Outputs:  FILE... (masked) and SHA256SUMS in this script's directory; exit 0 on success, 2 on usage errors
# Side-effects: overwrites the listed files and SHA256SUMS in this directory only
# Masks:    SCRATCH_ROOT -> <SCRATCH>; the user's home directory -> /home/<U>; the login name -> <U>
#           (both read at run time from `id -un`, never written into this script)
# Dependencies: bash, sed, sha256sum, id
# Cross-references: §11.4.262, §11.4.6, docs/qa/release_pre_grammar_2026-12-09/r5/README.md
set -euo pipefail
RAW="${1:?raw dir}"; SCR="${2:?scratch root}"; shift 2
[ "$#" -gt 0 ] || { echo "usage: mask_and_hash.sh RAW_DIR SCRATCH_ROOT FILE..." >&2; exit 2; }
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
U="$(id -un)"; [ -n "$U" ] || { echo "cannot read the login name" >&2; exit 2; }
esc() { printf '%s' "$1" | sed 's/[][\.*^$/|]/\\&/g'; }
for f in "$@"; do
    [ -f "$RAW/$f" ] || { echo "missing raw file: $RAW/$f" >&2; exit 2; }
    sed -e "s|$(esc "$SCR")|<SCRATCH>|g" -e "s|/home/$(esc "$U")|/home/<U>|g" -e "s|$(esc "$U")|<U>|g" \
        "$RAW/$f" >"$HERE/$f"
done
( cd "$HERE" && sha256sum -- "$@" mask_and_hash.sh README.md >SHA256SUMS )
echo "masked ${#} file(s); SHA256SUMS written"
