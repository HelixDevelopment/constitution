#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_status_custody_sweep.sh — CM-STATUS-CUSTODY-SWEEP
# (§11.4.146(D3) Seam B: the full-table status-custody sweep).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Thin gate-site wrapper around the project-agnostic engine
# `scripts/custody/custody_sweep.py` (§11.4.177 inherited-by-reference).
#
# It exists for ONE reason: the §11.4.32 sweep set executes every `gate` row as
# `bash <runner>` — never by trusting a shebang or an exec bit
# (`scripts/verify-all-constitution-rules.sh`: "Both kinds are executed as
# `bash <target> …`"). A `.py` runner would be fed to bash and die on syntax, so
# the row points at THIS file and the Python engine is invoked properly.
#
# The wrapper carries NO logic of its own beyond argument forwarding and an
# honest BLIND when python3 is unavailable: a gate that silently PASSes because
# its interpreter is missing is the §11.4.201(6) FALSE-NULL in gate clothing.
#
# ── What the engine verifies ────────────────────────────────────────────────
# Every item holding a done/ready status must carry the §11.4.146(D3) chain:
#   exact-id guard registry row -> executable guard -> §11.4.115(F) machine-
#   written RED+GREEN verdict pair on distinct fingerprints -> evidence whose
#   CLASS meets the item's defect-layer floor (§11.4.226).
# The pre-existing backlog is covered by a shrink-only ratchet (§11.4.135(5)),
# so this gate is GREEN on day one without any item being falsely claimed
# guarded.
#
# A `Task` that changed NO executable surface (prose, ledger bookkeeping) may
# instead carry an `evidence-only` closure: a closed reason code, a free-text
# justification, a hash-verified evidence artifact and a git commit whose
# changed-path set is re-read and must be entirely non-executable. A `Bug`, a
# `Feature` or any item holding a guard row can NEVER take that path — the
# sweep re-derives the admissible kind and refuses the declaration — so the
# shape cannot be used to dodge a guard.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_status_custody_sweep.sh [--config <path>] [--root <path>] [sweep args…]
#
#   Defaults: --config config/custody.conf, --root <repo root>.
#   Any other argument is forwarded to `custody_sweep.py` unchanged
#   (`--write-baseline`, `--seam a`, `--json`, …), so the gate path and the
#   operator path are the same instrument.
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   config/custody.conf  the consumer DATA (§11.4.35): SSoT path, custody store
#                        path, ratchet files, done/ready status set, evidence
#                        floors.
#   CUSTODY_CONFIG       env override for the config path.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   The engine's machine-readable lines are passed through verbatim:
#     `VERDICT: PASS|FAIL|BLIND|SKIP` and
#     `CUSTODY: done=… complete=… evidence_only=… incomplete=… ratchet=… new=…`
#   `complete` and `evidence_only` are separate on purpose: an evidence-only
#   closure (a `Task` that changed no executable surface, closed on a hashed
#   artifact plus a prose-only commit) is reported as its own count and never
#   inflates `complete`, so it is never silently read as chain-guarded.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Read-only. (`--write-baseline` is the only mutating mode and is never part
#   of the gate path; it is forwarded only when a caller explicitly asks.)
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3. Parses clean under `bash -n` (§11.4.67).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP
#   2 — also returned when python3 is unavailable (never 0).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   `docs/scripts/cm_status_custody_sweep.md` (§11.4.18 guide),
#   `scripts/custody/custody_sweep.py`,
#   `scripts/custody/custody_sweep_mutation_test.sh` (§1.1 pair),
#   `config/constitution_rules_sweep.tsv` (the §11.4.32 declaration),
#   §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.135(5), §11.4.177, §11.4.32.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "${HERE}/../.." && pwd)"
ENGINE="${ROOT}/scripts/custody/custody_sweep.py"

# verdict-affecting ambient override is guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1. An ambient
# CUSTODY_CONFIG naming an empty or truncated store answers a real FAIL as BLIND (measured on this tree: rc 1 -> rc 2),
# so it is a test seam; a caller names its store with --config (the sanctioned channel).
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set CUSTODY_CONFIG CUSTODY_CONFIG "${ROOT}/config/custody.conf" value

if ! command -v python3 >/dev/null 2>&1; then
    echo "VERDICT: BLIND"
    echo "CUSTODY-BLIND: python3 is not available; the custody sweep cannot run (§11.4.201(6): a gate whose interpreter is missing is never a PASS)"
    exit 2
fi

if [ ! -f "$ENGINE" ]; then
    echo "VERDICT: BLIND"
    echo "CUSTODY-BLIND: engine missing: ${ENGINE}"
    exit 2
fi

# Only inject the defaults when the caller did not supply them, so the gate path
# and an explicit operator invocation stay the same instrument.
has_config=0
has_root=0
for arg in "$@"; do
    case "$arg" in
        --config) has_config=1 ;;
        --root)   has_root=1 ;;
        --config=*) has_config=1 ;;
        --root=*)   has_root=1 ;;
    esac
done

set -- "$@" # no-op, keeps `set --` intent explicit
extra=()
[ "$has_root" -eq 1 ]   || extra+=(--root "$ROOT")
[ "$has_config" -eq 1 ] || extra+=(--config "${CUSTODY_CONFIG}")

exec python3 "$ENGINE" "${extra[@]}" "$@"
