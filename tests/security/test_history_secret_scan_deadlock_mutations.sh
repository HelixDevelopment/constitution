#!/usr/bin/env bash
# test_history_secret_scan_deadlock_mutations.sh -- paired §1.1 mutations, REALIGNED to the scan engine (rev3 scanner redesign).
# The previous version of this suite edited the text of the removed shell internals of the old
# scanners; those internals no longer exist, so each mutant is re-expressed as one defect put back
# into a COPY of the engine tree (scripts/security/lib/scan_engine.py, scan_runner.py). The driver
# tests/security/lib/engine_mutants.sh builds the copy, checks the unmutated copy passes (control),
# applies each row and runs test_history_secret_scan_deadlock.sh against it: K rows must make it FAIL, E rows (recorded
# behaviour-equivalent) must leave it passing. The wider engine mutation suite is T22
# (tests/security/test_scan_engine_mutations.sh).
# Subject: exact-match pass of the H front end: batch protocol checks and blob coverage (CON-423, CON-430)
# Needs the real scanner (SCAN_ENGINE_GITLEAKS); otherwise it prints SKIP and exits 0.
# Usage: bash tests/security/test_history_secret_scan_deadlock_mutations.sh [ID ...]
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
cat > "$tmp/mutants.tsv" <<'EOF'
DM15	K	scripts/security/lib/scan_engine.py	'if p.stdout.read(1) != b"" or p.wait() != 0:'	'if p.stdout.read(1) != b"" or False:'
DM16	K	scripts/security/lib/scan_engine.py	'                if v in data:\n'	'                if v in data[:-1]:\n'
RV2	K	scripts/security/lib/scan_engine.py	'hdr[0] != b or '	''
RV3	K	scripts/security/lib/scan_engine.py	'blobs = [l.split()[0] for l in ids if l.endswith(b" blob")]'	'blobs = [l.split()[0] for l in ids if l.endswith(b" blob")][:1]'
EOF
exec bash "$here/tests/security/lib/engine_mutants.sh" "$here/tests/security/test_history_secret_scan_deadlock.sh" HSS_SCRIPT scripts/security/history_secret_scan.sh "$tmp/mutants.tsv" "$@"
