#!/usr/bin/env bash
# Purpose:  Thin shell front end for the DeepWiki "Ask DeepWiki" badge engine. It exists so callers (hook steps,
#           schedulers, operators) invoke a STABLE shell interface without caring that the implementation is
#           Python; it adds nothing else — no argument re-parsing, no defaults, no error translation. Every
#           decision lives in scripts/deepwiki/deepwiki.py, which carries the measured detection contract.
#
#           Subcommands (see deepwiki.py for the full contract):
#             detect <owner/repo>   ask the DeepWiki oracle; exit 0 INDEXED · 1 NOT_INDEXED ·
#                                   2 CANNOT_DETERMINE · 3 INVALID_IDENTIFIER
#             sync [--root DIR]     write the badge into a README only when the index is VERIFIED; exit 0 on
#                                   EVERY verdict (PASS / SKIP / CANNOT-DETERMINE / DEFERRED), so a third-party
#                                   outage can never fail a build
#             candidates [--root]   print the resolved identity candidates in probe order
#             badge <owner/repo>    print the canonical badge line
#           exit 64 usage error
#
# Usage:    deepwiki.sh <detect|sync|candidates|badge> [arguments...]
#           deepwiki.sh --help
#
# Inputs:   arguments passed straight through; `DEEPWIKI_MCP_URL`, `DEEPWIKI_CONTROL_REPO`, `DEEPWIKI_TIMEOUT`
#           are honoured by the engine as documented fallbacks
# Outputs:  the engine's machine-readable verdict lines on stdout; diagnostics on stderr; the engine's exit code
# Side-effects: none of its own — whatever `sync` does (one README line on a VERIFIED POSITIVE) is the engine's
# Dependencies: bash, python3 >= 3.10 (stdlib only)
# Cross-references: docs/scripts/deepwiki.md, docs/guides/deepwiki_badge.md,
#           scripts/deepwiki/deepwiki.py, §11.4.18, §11.4.28, §11.4.177
# Classification: universal (§11.4.17) — no project literal.
set -uo pipefail

HERE="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON="${PYTHON:-python3}"
# No bytecode cache: this engine is invoked BY REFERENCE inside a consumer checkout, and a stray __pycache__ there
# is a build artefact nobody asked for (§11.4.30).
export PYTHONDONTWRITEBYTECODE=1

if ! command -v "$PYTHON" >/dev/null 2>&1; then
    printf 'deepwiki: %s not found on PATH; the badge engine needs Python 3.10+\n' "$PYTHON" >&2
    # 64 (EX_USAGE) rather than a hard failure: a caller wiring this into a hook must see a usage-class problem,
    # never a crash, and must never be told "not indexed" because the interpreter is missing.
    exit 64
fi

exec "$PYTHON" "$HERE/deepwiki.py" "$@"
