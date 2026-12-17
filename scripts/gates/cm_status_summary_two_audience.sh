#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# CM-STATUS-SUMMARY-TWO-AUDIENCE (§11.4.56 gate contract): every
# docs/**/Status_Summary.md contains BOTH audience headings — a `Page 1 … for the
# <team>` heading AND a `Page 2 … for software engineers` heading — and Page 1 comes
# BEFORE Page 2.
#
# Why both and why ordered: §11.4.56's two-page contract is that a non-developer reads
# page 1 and an engineer reads page 2. A document with only one of the two silently
# serves one audience and misleads the other (a stakeholder that finds only the
# engineer page, or an engineer that reads the plain-language page as the whole
# record). Missing EITHER heading FAILs — a gate that checked only one would pass a
# half-converted document.
#
# Case is insensitive: the reference document says "## Page 1 — for the CodeGraph
# team" (lower-case "for"), while the anchor text writes "Page 1 — For the <team>";
# a gate that demanded the anchor's exact capitalisation would refuse a compliant
# document (§11.4.201(1) false-positive refusal).
#
# Subject: none is reported as an explicit `no subject` line, exit 0 — never a
# claimed PASS of anything checked. Every run prints the file count examined.
#
# Exit: 0 PASS (or no subject) · 1 FAIL · 2 BLIND (python3 or docs dir missing).
# Env: PROJECT_ROOT / DOCS_DIR honoured only under HELIX_TEST_MODE=1 (fixture tree).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="CM-STATUS-SUMMARY-TWO-AUDIENCE"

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
# "Page 1 — for the <team>" in any heading level, any dash, any case of "for".
P1 = re.compile(r'^#{1,6}\s*page\s*1\b.*\bfor\b', re.I)
P2 = re.compile(r'^#{1,6}\s*page\s*2\b.*\bfor\s+software\s+engineers\b', re.I)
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
    rel = os.path.relpath(p, docs)
    lines = open(p, encoding='utf-8', errors='replace').read().splitlines()
    i1 = next((i for i, l in enumerate(lines) if P1.match(l)), None)
    i2 = next((i for i, l in enumerate(lines) if P2.match(l)), None)
    if i1 is None:
        print(f'{gate}: FAIL {rel}: no "Page 1 ... for the <team>" heading', file=sys.stderr); fail = 1
    if i2 is None:
        print(f'{gate}: FAIL {rel}: no "Page 2 ... for software engineers" heading', file=sys.stderr); fail = 1
    if i1 is not None and i2 is not None:
        if i1 < i2:
            print(f'{gate}: ok {rel} (page 1 at line {i1 + 1}, page 2 at line {i2 + 1})', file=sys.stderr)
        else:
            print(f'{gate}: FAIL {rel}: page 2 (line {i2 + 1}) precedes page 1 (line {i1 + 1})', file=sys.stderr); fail = 1
print(f'{gate}: files_examined={len(paths)}', file=sys.stderr)
sys.exit(1 if fail else 0)
PY
rc=$?
if [ "$rc" -eq 0 ]; then echo "$GATE: PASS" >&2; exit 0; fi
echo "$GATE: FAIL" >&2; exit 1
