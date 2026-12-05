#!/usr/bin/env bash
# CON-650 reproduction script.
#
# Purpose    : re-run every measurement in this evidence pack from scratch, so
#              the verdicts in README.md can be re-derived rather than trusted.
# Usage      : bash commands.sh            (from this directory)
# Inputs     : inputs/P1..P6 (tracked in this directory)
# Outputs    : stdout report; evidence/table_final.json, determinism.json,
#              cache/cache_verdicts.json and outputs/* are regenerated in place
# Side-effect: installs the two proxies into a throwaway --target dir under
#              /tmp (never system-wide); binds ephemeral loopback ports; sends
#              NOTHING to any provider (the cache probe stubs the upstream)
# Dependencies: python3, pip; network only for the initial package download
# Cross-ref  : README.md (verdicts), MANIFEST.md (input provenance),
#              INTEGRATION.md (why nothing is enabled by default)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EVAL_LIB="${EVAL_LIB:-/tmp/pxeval-tlib}"
cd "$HERE"

echo "== 0. install the two proxies into a throwaway target dir (no system install)"
python3 -m pip install --quiet --target "$EVAL_LIB" tiktoken 'llmslim[proxy]' tokan
export PYTHONPATH="$EVAL_LIB${PYTHONPATH:+:$PYTHONPATH}"

echo
echo "== 1. measurement table (real payloads, real tokenizer, tool's own code)"
python3 tools/measure.py --json evidence/table_final.json | tee evidence/measure_run.txt

echo
echo "== 2. exact forwarded bytes + N=3 determinism"
python3 tools/dump_outputs.py | tee evidence/determinism_run.txt

echo
echo "== 3. cache-safety probe (prefix stability, block-cache loss, control needle)"
python3 tools/cache_probe.py | tee evidence/cache_run.txt

echo
echo "== 4. verdict assertions (fails loudly if any recorded verdict stops holding)"
python3 tools/assert_verdicts.py | tee evidence/assert_run.txt

echo
echo "== 5. refresh checksums"
find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
echo "wrote SHA256SUMS ($(wc -l < SHA256SUMS) files)"
