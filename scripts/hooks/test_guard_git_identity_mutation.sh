#!/usr/bin/env bash
# test_guard_git_identity_mutation.sh - paired mutation test (section 1.1) for
# guard-git-identity.sh and forbidden_git_identities.list. The mutants and the
# harness live in test_guard_git_identity_mutation.py (payloads are built in
# Python, never in shell heredocs, section 11.4.287(D)); this file only runs it.
# Usage: bash scripts/hooks/test_guard_git_identity_mutation.sh [-j N]
# Exit 0 = the control passes and every mutant outside group E is killed.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
exec python3 -I "$HERE/test_guard_git_identity_mutation.py" "$@"
