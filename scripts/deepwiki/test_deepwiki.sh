#!/usr/bin/env bash
# Purpose:  Entry point for the DeepWiki badge engine's deterministic, HERMETIC test suite. It is the command a
#           gate, a reviewer or an operator runs to prove the engine still decides correctly after a change, and
#           it is the command the paired mutation test drives.
#
#           It does two things and only two things: (1) `bash -n` every shell file in the engine directory, so a
#           syntax error can never reach a consumer; (2) run the Python suite, which replaces the live DeepWiki
#           MCP endpoint with an in-process loopback responder (indexed / not-indexed / malformed / empty /
#           JSON-RPC error / 406 / 500 / no-structuredContent / wrong-repo / plain-JSON / slow) and, for
#           "unreachable", a port that is bound and released. NO external network is used; loopback only.
#
#           HONEST BOUNDARY (§11.4.289): these cases prove the CLASSIFIER and the README WRITER against a given
#           response. They do NOT prove DeepWiki is reachable or that a named repository is indexed — that is a
#           live claim and needs `deepwiki.sh detect <owner/repo>` against the real service.
#
# Usage:    test_deepwiki.sh [--only REGEX] [--list] [--verbose]
#             --only REGEX   run only the cases whose name matches REGEX
#             --list         list every case name and exit 0
#             --verbose      print each case result, not only failures
#           exit 0 every selected case passed · 1 at least one case FAILED · 64 usage error
#
# Inputs:   scripts/deepwiki/*.sh, scripts/deepwiki/*.py, scripts/testing/verify_readme_badge_images.sh
#           (invoked read-only by the one cross-check case that proves the emitted badge shape is legal)
# Outputs:  `test_deepwiki: PASS <n>/<n> cases 0 failed` (or the FAIL form) as the last line; failures above it
# Side-effects: a private temporary directory per run, removed on exit; no network egress beyond 127.0.0.1
# Dependencies: bash, python3 >= 3.10
# Cross-references: docs/scripts/test_deepwiki.md, docs/guides/deepwiki_badge.md, scripts/deepwiki/deepwiki.py,
#           scripts/deepwiki/mutation_test_deepwiki.sh, §11.4.4(b), §11.4.18, §11.4.50, §11.4.224, §1.1
# Classification: universal (§11.4.17) — no project literal.
set -uo pipefail

HERE="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON="${PYTHON:-python3}"
# No bytecode cache: a test run must not leave __pycache__ inside a consumer checkout (§11.4.30).
export PYTHONDONTWRITEBYTECODE=1

if ! command -v "$PYTHON" >/dev/null 2>&1; then
    printf 'test_deepwiki: %s not found on PATH; the suite needs Python 3.10+\n' "$PYTHON" >&2
    exit 64
fi

# 1. Every shell file in this directory must parse. A syntax error here would reach a consumer as a broken hook.
shell_fail=0
for script in "$HERE"/*.sh; do
    [ -f "$script" ] || continue
    if ! bash -n "$script" 2>/dev/null; then
        printf 'test_deepwiki: bash -n FAILED: %s\n' "$(basename "$script")" >&2
        bash -n "$script" || true
        shell_fail=1
    fi
done
if [ "$shell_fail" -ne 0 ]; then
    printf 'test_deepwiki: FAIL 0/0 cases shell-parse failed\n'
    exit 1
fi

# 2. The suite.
exec "$PYTHON" "$HERE/test_deepwiki.py" "$@"
