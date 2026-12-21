#!/usr/bin/env bash
# gitleaks_run_scan.sh — Helix Universal gitleaks — secrets scan of the invocation project through the scan engine,
#                         with the findings captured as sink-side evidence (§11.4.69).
#
# Purpose      : Thin front end S of scripts/security/lib/scan_engine.py (design rev 3, 4.12). The engine reads the
#                history through a scanner-owned mirror (every ref, orphaned and wrapped objects, commit and tag
#                metadata) or, with --no-git, a staged copy of the working tree, and decides PASS / FAIL / ERROR /
#                INCONCLUSIVE. This script only parses the command line, runs the engine, and writes the evidence.
# Usage        : bash gitleaks_run_scan.sh [project-root] [--no-git] [--gitleaks-ignore FILE] [--object-allow FILE]
#                      [--alternate-findings=report|fail] [-- --log-opts --all | --redact | -v | --no-color]
# Inputs (env) : SCAN_ENGINE_GITLEAKS  scanner binary (default: gitleaks on PATH); its sha256 must be the pinned one.
#                GITLEAKS_CONFIG       a caller config; refused (exit 2) unless it is the vendored trusted config.
# Outputs      : Evidence dir qa-results/gitleaks/<UTC>/ with findings.json (redacted), outcome.txt, GITLEAKS_SCAN_REPORT.md.
# Exit codes   : 0 PASS · 1 FAIL (a finding in a FAIL class) · 2 ERROR (usage, config, scanner, report) ·
#                3 INCONCLUSIVE (a budget, a source that changed or was shallow, an unreadable entry, a missing needle).
# Side-effects : Creates the evidence dir. Read-only against the scanned repo.
# Dependencies : bash, python3, git, the pinned gitleaks, scripts/security/lib/scan_engine.py
# Cross-ref    : §11.4.184(I) · §11.4.5 · §11.4.6 · §11.4.69 · §11.4.177
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=gitleaks_lib.sh
. "${HERE}/gitleaks_lib.sh"
ENGINE="${HERE}/../security/lib/scan_engine.py"

ROOT_ARG=""; MODE=history; PASS_THROUGH=(); EXTRA=0
while [ "$#" -gt 0 ]; do
    a="$1"; shift
    if [ "${EXTRA}" = 1 ]; then
        case "${a}" in
            --redact|--redact=*|-v|--verbose|--no-color) gl_log "note: ${a} is accepted and has no effect (the evidence is always redacted)" ;;
            --no-git) MODE=dir ;;
            --log-opts=--all) gl_log "note: --log-opts --all is the only accepted value and is the default; ignored" ;;
            --log-opts)
                if [ "$#" -ge 1 ] && [ "$1" = "--all" ]; then shift; gl_log "note: --log-opts --all is the default; ignored"
                else gl_err "refused --log-opts value: only --all is accepted"; exit 2; fi ;;
            *) gl_err "refused scanner argument: ${a} (accepted: --log-opts --all, --redact, --verbose, -v, --no-color, --no-git)"; exit 2 ;;
        esac
        continue
    fi
    case "${a}" in
        --) EXTRA=1 ;;
        --no-git) MODE=dir ;;
        --gitleaks-ignore|--object-allow)
            [ "$#" -ge 1 ] || { gl_err "${a} needs a value"; exit 2; }
            PASS_THROUGH+=("${a}" "$1"); shift ;;
        --alternate-findings=*|--gitleaks-ignore=*|--object-allow=*) PASS_THROUGH+=("${a}") ;;
        --alternate-findings)
            [ "$#" -ge 1 ] || { gl_err "${a} needs a value"; exit 2; }
            PASS_THROUGH+=("${a}" "$1"); shift ;;
        -*) gl_err "unknown option: ${a}"; exit 2 ;;
        *) [ -z "${ROOT_ARG}" ] || { gl_err "more than one project root given"; exit 2; }; ROOT_ARG="${a}" ;;
    esac
done

ROOT="$(gl_project_root "${ROOT_ARG}")" || { gl_err "project root not found"; exit 2; }
[ -d "${ROOT}" ] || { gl_err "project root is not a directory: ${ROOT}"; exit 2; }
command -v python3 >/dev/null 2>&1 || { gl_err "python3 not found"; exit 2; }
EVID="$(gl_evidence_dir "${ROOT}")"
mkdir -p "${EVID}" || { gl_err "cannot create the evidence dir"; exit 2; }
chmod 700 "${EVID}" 2>/dev/null || true
gl_log "project root  : ${ROOT}"
gl_log "evidence dir  : ${EVID}"
CFG=()
[ -z "${GITLEAKS_CONFIG:-}" ] || CFG=(--config "${GITLEAKS_CONFIG}")
if ! gl_have_gitleaks && [ -z "${SCAN_ENGINE_GITLEAKS:-}" ]; then
    gl_err "gitleaks not on PATH — run gitleaks_install_check.sh"; exit 2
fi

OUT="$(python3 -I "${ENGINE}" "${MODE}" --front S --evidence "${EVID}" ${CFG[@]+"${CFG[@]}"} ${PASS_THROUGH[@]+"${PASS_THROUGH[@]}"} "${ROOT}")"
RC=$?
printf '%s\n' "${OUT}"
{
    echo "# Gitleaks scan report"
    echo
    echo "- Project root: \`${ROOT}\`"
    echo "- Mode: ${MODE} ($([ "${MODE}" = dir ] && echo 'NO HISTORY READ: staged working tree only' || echo 'full history: every ref, orphaned and wrapped objects, commit and tag metadata'))"
    echo "- Exit code: ${RC}"
    echo
    echo '```'
    printf '%s\n' "${OUT}"
    echo '```'
    echo
    echo "Redacted findings: \`findings.json\` in this directory (§11.4.69 sink-side evidence)."
} > "${EVID}/GITLEAKS_SCAN_REPORT.md"
echo "      [evidence: ${EVID}]"
exit "${RC}"
