#!/usr/bin/env bash
#
# Purpose
#   §11.4.44 names this exact path: "Agents writing to an IN-scope doc MUST invoke
#   `scripts/doc_revision_bump.sh <file>` as the final step before staging". The implementation
#   lives in `scripts/testing/` beside the other document-testing tooling
#   (`update_readme_doc_links.sh`, `sync_issues_docs.sh`, `generate_summaries.py`), because that
#   is where this repository keeps the tooling that reads and writes document headers.
#   This file keeps the canon's literal path true without duplicating ~400 lines: it `exec`s the
#   real script, so behaviour, exit codes and output are identical BY CONSTRUCTION and the two
#   can never drift (the same forwarder pattern the multitrack label wrapper uses).
#
# Usage
#   scripts/doc_revision_bump.sh [--force] [--dry-run] [--quiet] [--window N] <file>...
#   Identical to scripts/testing/doc_revision_bump.sh — run either with --help for the contract.
#
# Inputs
#   Whatever the caller passes; forwarded verbatim (never re-parsed here).
#
# Outputs
#   The real script's stdout/stderr, unchanged.
#
# Side-effects
#   None of its own. The real script rewrites revision headers of the files it is given.
#
# Dependencies
#   bash; scripts/testing/doc_revision_bump.sh must exist beside this file's parent directory.
#
# Cross-references
#   scripts/testing/doc_revision_bump.sh (the implementation and the full contract),
#   docs/scripts/doc_revision_bump.md (external user guide, §11.4.18), §11.4.44,
#   tests/testing/test_doc_revision_bump.sh (which exercises BOTH paths, so the forwarder
#   cannot rot silently).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
IMPL="${HERE}/testing/doc_revision_bump.sh"

if [ ! -f "$IMPL" ]; then
    printf 'doc_revision_bump: FATAL: implementation missing at %s (§11.4.44)\n' "$IMPL" >&2
    exit 2
fi

exec bash "$IMPL" "$@"
