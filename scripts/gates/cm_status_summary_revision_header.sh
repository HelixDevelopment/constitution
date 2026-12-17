#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# CM-STATUS-SUMMARY-REVISION-HEADER (§11.4.56 gate contract): every
# docs/**/Status_Summary.md carries the §11.4.44 revision header — a
# `**Revision:** <int>` line AND a `**Last modified:** <ISO-8601 UTC>` line — inside
# its header block (the first 15 non-blank lines, so a doc that merely mentions the
# fields later in its body cannot satisfy the contract).
#
# Why a gate at all: §11.4.56 makes Status_Summary the non-developer entry point for
# a domain's live state. §11.4.44 says an agent MUST read the `**Revision:**` literal
# from the document head and MUST NEVER infer freshness from mtime or the commit log —
# so a Status_Summary without that literal is unreadable by the rule that governs it.
#
# Subject: none (no docs/**/Status_Summary.md in the tree) is reported as an explicit
# `no subject` line and exits 0 — an honest "nothing to check", never a claimed PASS
# of anything checked (§11.4.201(6)). Every run prints the file count it actually
# examined, so a detector that silently saw nothing cannot read as clean.
#
# Exit: 0 PASS (or no subject) · 1 FAIL · 2 BLIND (python3 or docs dir missing).
# Env: PROJECT_ROOT / DOCS_DIR are honoured only under HELIX_TEST_MODE=1 (a fixture
#      tree); otherwise the gate resolves the project root itself and an ambient
#      value is ignored with a warning, so a gate cannot be pointed at a tree that
#      makes it pass (§11.4.201(6)-(8)).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="CM-STATUS-SUMMARY-REVISION-HEADER"

resolve_root() {
  if [ "${HELIX_TEST_MODE:-0}" = "1" ] && [ -n "${PROJECT_ROOT:-}" ]; then printf '%s' "$PROJECT_ROOT"; return; fi
  [ -n "${PROJECT_ROOT:-}" ] && echo "$GATE: ignoring ambient PROJECT_ROOT (set HELIX_TEST_MODE=1 for a fixture tree)" >&2
  git -C "${HERE:?}" rev-parse --show-toplevel 2>/dev/null || (cd "${HERE:?}/../.." && pwd)
}
ROOT="$(resolve_root)"
if [ "${HELIX_TEST_MODE:-0}" = "1" ] && [ -n "${DOCS_DIR:-}" ]; then DOCS="$DOCS_DIR"
else
  [ -n "${DOCS_DIR:-}" ] && echo "$GATE: ignoring ambient DOCS_DIR (set HELIX_TEST_MODE=1 for a fixture tree)" >&2
  DOCS="$ROOT/docs"
fi
[ -d "$DOCS" ] || { echo "$GATE: BLIND (no docs directory: $DOCS)" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "$GATE: BLIND (python3 not found)" >&2; exit 2; }

python3 -I - "$DOCS" "$GATE" <<'PY'
import os, re, sys
docs, gate = sys.argv[1], sys.argv[2]
REV = re.compile(r'^\*\*Revision:\*\*\s*\d+\s*$')
MOD = re.compile(r'^\*\*Last modified:\*\*\s*\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\s*$')
paths = []
for dirpath, _dirnames, filenames in os.walk(docs):
    for name in filenames:
        if name == 'Status_Summary.md':
            paths.append(os.path.join(dirpath, name))
paths.sort()
if not paths:
    print(f'{gate}: no subject (0 Status_Summary.md under {docs}) - nothing checked, not a claimed PASS')
    sys.exit(0)
fail = 0
for p in paths:
    lines = [l.rstrip('\n') for l in open(p, encoding='utf-8', errors='replace')]
    head = [l for l in lines[:20] if l.strip()][:15]
    has_rev = any(REV.match(l) for l in head)
    has_mod = any(MOD.match(l) for l in head)
    if not has_rev:
        print(f'{gate}: FAIL {os.path.relpath(p, docs)}: no "**Revision:** <int>" in the header block', file=sys.stderr); fail = 1
    if not has_mod:
        print(f'{gate}: FAIL {os.path.relpath(p, docs)}: no "**Last modified:** <ISO UTC>" in the header block', file=sys.stderr); fail = 1
    if has_rev and has_mod:
        print(f'{gate}: ok {os.path.relpath(p, docs)} (revision + last-modified present)', file=sys.stderr)
print(f'{gate}: files_examined={len(paths)}', file=sys.stderr)
sys.exit(1 if fail else 0)
PY
rc=$?
if [ "$rc" -eq 0 ]; then echo "$GATE: PASS" >&2; exit 0; fi
echo "$GATE: FAIL" >&2; exit 1
