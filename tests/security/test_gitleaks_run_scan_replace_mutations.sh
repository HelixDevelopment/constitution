#!/usr/bin/env bash
# test_gitleaks_run_scan_replace_mutations.sh -- paired §1.1 mutations, REALIGNED to the scan engine (rev3 scanner redesign).
# The previous version of this suite edited the text of the removed shell internals of the old
# scanners; those internals no longer exist, so each mutant is re-expressed as one defect put back
# into a COPY of the engine tree (scripts/security/lib/scan_engine.py, scan_runner.py). The driver
# tests/security/lib/engine_mutants.sh builds the copy, checks the unmutated copy passes (control),
# applies each row and runs test_gitleaks_run_scan_replace.sh against it: K rows must make it FAIL, E rows (recorded
# behaviour-equivalent) must leave it passing. The wider engine mutation suite is T22
# (tests/security/test_scan_engine_mutations.sh).
# Subject: replace-ref handling of the S front end (CON-435)
# Needs the real scanner (SCAN_ENGINE_GITLEAKS); otherwise it prints SKIP and exits 0.
# Usage: bash tests/security/test_gitleaks_run_scan_replace_mutations.sh [ID ...]
# Reclassified K->E (realign, T21): this mutant removes the replace-ref neutralisation of the git calls (core.useReplaceRefs=false and
# GIT_NO_REPLACE_OBJECTS) of the scan_runner. It survives by design: the engine fetches only its own namespaces into a fresh scanner-owned
# mirror (no refs/replace/ is ever copied), reads every object through `cat-file --batch-all-objects`, and checks object types, so the
# replace-ref outcomes are pinned by the engine, not by this switch (design rev 3, section 7.4 last row: OV/useReplaceRefs has no killer;
# defence in depth). Observed: survives in all four suites that carry it.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
cat > "$tmp/mutants.tsv" <<'EOF'
GM1	E	scripts/security/lib/scan_runner.py	'"-c", "core.useReplaceRefs=false"'	'"-c", "core.useReplaceRefs=true"'	scripts/security/lib/scan_runner.py	'"GIT_NO_REPLACE_OBJECTS": "1",\n        "GIT_ATTR_NOSYSTEM"'	'"GIT_ATTR_NOSYSTEM"'
GM2	K	scripts/security/lib/scan_engine.py	'    if refs:\n        _call_in(ctx, m, ["update-ref", "--stdin"], "".join("create %s %s\\n" % (r, c) for r, c in refs).encode())\n    return {"wrapped_blobs"'	'    return {"wrapped_blobs"'
GE1	E	scripts/security/lib/scan_runner.py	'"-c", "core.useReplaceRefs=false"'	'"-c", "core.useReplaceRefs=true"'
GE2	E	scripts/security/lib/scan_runner.py	'"GIT_NO_REPLACE_OBJECTS": "1",\n        "GIT_ATTR_NOSYSTEM"'	'"GIT_ATTR_NOSYSTEM"'
EOF
exec bash "$here/tests/security/lib/engine_mutants.sh" "$here/tests/security/test_gitleaks_run_scan_replace.sh" GLRS_SCRIPT scripts/gitleaks/gitleaks_run_scan.sh "$tmp/mutants.tsv" "$@"
