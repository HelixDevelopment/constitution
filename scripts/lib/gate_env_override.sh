# shellcheck shell=bash
# scripts/lib/gate_env_override.sh -- verdict-affecting ambient environment overrides of gates (11.4.201(6)-(8), 11.4.276 round 8 class F1).
#
# A gate verdict (FAIL -> PASS, or what is scanned) must never be changeable by a stray environment variable: a baseline
# that lists every offender, an exclude list that prunes the offenders, a scan root pointing at an empty directory, a fake
# interpreter or tool that exits 0, a lowered threshold. Every such variable a verdict-bearing gate reads goes through
# cm_gate_env_set; every OTHER ambient read must be listed (with a kind and a justification) in config/gate_env_allowlist.tsv,
# which scripts/gates/cm_gate_env_reads_allowlisted.sh checks statically against every gate. An explicit CLI flag is not an
# ambient variable and stays honoured by each gate.
#
#   cm_gate_env_set <outvar> <ENV_NAME> <default> <kind: value|path> [--test-root <dir>]... [--trusted <abs-path>]...
#       Sets <outvar> to the guarded value:
#         * ENV_NAME unset or empty            -> <default> (no note).
#         * kind=path, value resolves (readlink -m: symlinks and '..' resolved) to exactly a --trusted path -> honoured
#           (the production tool the gate may be pointed at; returned as the resolved absolute path).
#         * HELIX_TEST_MODE is exactly "1" AND CM_GATE_TM_SEAMS lists this (gate, ENV_NAME) pair AND (kind=value, OR
#           kind=path and the resolved path lies strictly under the temp root ${TMPDIR:-/tmp} (itself resolved; a temp root
#           of "/" is refused) or under a resolved --test-root) -> honoured,
#           returned as the RESOLVED ABSOLUTE path (a relative path is never returned as typed: the check and the use would
#           then depend on two different working directories).
#         * anything else -> IGNORED with a stderr note, <default> used (fail closed).
#       An honoured override is never invisible: its name is appended to CM_GATE_OVERRIDES_HONOURED (which the gate may print
#       in its verdict line) and a stderr note "gate_env_override: honouring ..." is printed.
#
# BOUNDARY (stated, not hidden; 11.4.6):
#   (a) HELIX_TEST_MODE=1 is no longer a blanket unlock (risk R-06, docs/mission/v76/risk.tsv). It opens a seam ONLY for a
#       (gate, override-name) pair listed in CM_GATE_TM_SEAMS; every other pair is IGNORED with a note naming the gate, even
#       with the switch on. Measured at the time of the change: 71 gates route an override through this helper, 183
#       (gate, variable) pairs; 81 pairs across 48 gates keep a seam a test actually drives, 102 pairs across 23 gates lose
#       the switch entirely (no test turns it on for them), and a gate added later starts with no seam at all. Counted
#       again 2026-12-20 after the row for cm_exported_doc_visually_validated.sh / CMXDVV_HTML_PYTHON was added: 82 pairs
#       across 49 gates (the 81 / 48 above is the measurement at the time of the change, kept as recorded). Counted again 2026-12-27 after the five rows
#       for cm_context_footprint_budget.sh (two), cm_context_layers.sh, cm_skill_surface_budget.sh and cm_live_ab_harness.sh were added: 87 pairs across
#       53 gates. Counted again 2027-01-01 after the four rows for cm_context_delivery.sh (ENGINE, RUNS) and
#       cm_context_router.sh (ENGINE, RUNS) were added: 91 pairs across 55 gates (the earlier counts are kept as recorded). What this
#       does NOT do: HELIX_TEST_MODE is still itself an ambient variable, so an actor who sets the test switch on purpose can
#       re-open the seams that ARE listed. The allowlist bounds the blast radius and makes growth a reviewed edit of this
#       library; it does not make the switch safe against a deliberate actor. The remaining R-06 remedies -- a distinct
#       PASS-UNDER-OVERRIDE verdict word, a release seam that refuses an artefact carrying a honoured override, and a
#       pre-build refusal when the switch is set without an explicit --test-mode flag -- are NOT implemented here.
#       Honoured overrides are always announced (stderr + CM_GATE_OVERRIDES_HONOURED) so a verdict produced under them is
#       visible.
#   (b) The temp-root check is lexical-after-resolution at call time (readlink -m); a path swapped for a symlink after the
#       check is not re-checked (time-of-check/time-of-use is narrowed, not closed).
#   (c) Only variables routed through this helper are guarded; the census gate is what makes "every other read is
#       allowlisted" true, and it is a static, text-level instrument (see scripts/gates/lib/gate_env_census.py).
#   (d) A child process inherits the whole environment. A tool or interpreter the gate RUNS reads its own variables;
#       the census covers the gate and the libraries it sources, not the programs it starts.
#   (e) readlink -m is a GNU coreutils option; on a host without it every path override resolves to "" and is ignored
#       (fail closed), so a path override cannot be honoured there at all.
CM_GATE_OVERRIDES_HONOURED=""   # never inherited from the environment: a leaked value would forge the verdict line

# CM_GATE_TM_SEAMS -- the explicit allowlist of (gate, override-name) pairs that MAY be honoured under
# HELIX_TEST_MODE=1 (risk R-06, docs/mission/v76/risk.tsv: "one ambient variable unlocks verdict-affecting
# overrides in 103 gates"). DEFAULT-DENY: a pair with no row here is IGNORED even with the switch on.
#
# The list is embedded in this library, not read from config/, on purpose: every test sandbox that copies
# scripts/lib/*.sh then carries its own copy, so the contract cannot differ between the tree and a sandbox,
# and there is no allowlist FILE an actor could delete to fall back open.
#
# A row is added only for a pair a test actually drives under the switch (a seam with no test-mode caller is
# dead surface). Growth is a reviewed edit of this file. The intended checker, scripts/gates/cm_gate_env_test_mode_scoped.sh
# (refuse a stale row, a duplicate row, report the blast radius), does NOT exist in this tree (checked 2026-12-20):
# stale rows, duplicates and the alphabetical order of the rows below are not enforced by any gate yet (owed).
# Format: <gate basename><TAB><ENV_NAME>
CM_GATE_TM_SEAMS='
cm_anchor_block_integrity.sh	CM_ANCHOR_BLOCK_SCAN
cm_canonical_root_clarity.sh	CANONICAL_ROOT_DIR
cm_codegraph_mcp_health.sh	CG_HEALTH_TOOL
cm_context_delivery.sh	CM_CONTEXT_DELIVERY_ENGINE
cm_context_delivery.sh	CM_CONTEXT_DELIVERY_RUNS
cm_context_footprint_budget.sh	CM_CONTEXT_FOOTPRINT_BUILDER
cm_context_footprint_budget.sh	CM_CONTEXT_FOOTPRINT_ENGINE
cm_context_layers.sh	CM_CONTEXT_LAYERS_ENGINE
cm_context_router.sh	CM_CONTEXT_ROUTER_ENGINE
cm_context_router.sh	CM_CONTEXT_ROUTER_RUNS
cm_continuum_resume_engine_present.sh	CONSTITUTION_ROOT
cm_dangerous_combination_fail_closed.sh	DANGEROUS_COMBO_EXCLUDE
cm_dangerous_combination_fail_closed.sh	DANGEROUS_COMBO_EXT
cm_dangerous_combination_fail_closed.sh	DANGEROUS_COMBO_MAX_DEPTH
cm_dangerous_combination_fail_closed.sh	DANGEROUS_COMBO_PYTHON
cm_dangerous_combination_fail_closed.sh	DANGEROUS_COMBO_ROOT
cm_dangerous_combination_fail_closed.sh	DANGEROUS_COMBO_UNANALYSED_EXT
cm_decisions_override_valid.sh	DECISIONS_CLI
cm_decisions_wizard_safety.sh	DECISIONS_CLI
cm_dedicated_hook_validation_script.sh	CM_HOOK_WIRING
cm_device_lock_deadlock_free.sh	MT_DEVICELOCK_BIN
cm_exported_doc_visually_validated.sh	CMXDVV_HTML_PYTHON
cm_first_refusal_observed.sh	CONSTITUTION_ROOT
cm_flaky_test_quarantine_wired.sh	CM_BLOCKING_SUITE_RUNNERS
cm_flaky_test_quarantine_wired.sh	CM_QUARANTINE_DIR
cm_flaky_test_quarantine_wired.sh	CM_TODAY
cm_gate_ledger_ratchet.sh	CONSTITUTION_ROOT
cm_gemini_md_lockstep.sh	CM_ANCHOR_BLOCK_SCAN
cm_generated_artifacts_single_writer.sh	HELIX_GENERATED_ARTIFACT_CLASSIFIER
cm_guard_class_p_not_overridable.sh	GUARD
cm_healthcheck_covers_served_ports.sh	HEALTHCHECK_PORTS_PYTHON
cm_helix_deps_manifest_present.sh	HELIX_DEPS_ENGINE
cm_installer_no_push_no_force.sh	CM_NOPUSH_COLLECT
cm_installer_no_push_no_force.sh	CM_NOPUSH_INVENTORY
cm_installer_no_push_no_force.sh	CM_NOPUSH_SPECS
cm_issues_sync_pipeline_proof.sh	DOCS_CHAIN_BIN
cm_jev_bootstrap_idempotent.sh	JEV_BOOTSTRAP_STUB
cm_jev_bootstrap_idempotent.sh	JEV_FIXTURE_DEPS
cm_jev_bootstrap_idempotent.sh	JEV_HOOK_FILE
cm_jev_detection.sh	JEV_FIXTURE_ROOT
cm_jev_detection.sh	JEV_LLMCTL_BIN
cm_jev_detection.sh	JEV_PROBE_CMD
cm_jev_detection.sh	JEV_TOOL_TIMEOUT
cm_jev_token_reduction.sh	JEV_GATED_CLASSES
cm_jev_token_reduction.sh	JEV_REDUCTION_FLOOR
cm_killpg_pgid_guard.sh	KILLPG_GUARD_ALLOW_PATHS
cm_killpg_pgid_guard.sh	KILLPG_GUARD_EXCLUDE
cm_killpg_pgid_guard.sh	KILLPG_GUARD_EXT
cm_killpg_pgid_guard.sh	KILLPG_GUARD_ROOT
cm_killpg_pgid_guard.sh	KILLPG_GUARD_WINDOW
cm_label_sync_adapters.sh	CONSTITUTION_ROOT
cm_label_sync_core.sh	CONSTITUTION_ROOT
cm_label_sync_hooks.sh	CONSTITUTION_ROOT
cm_label_sync_hooks.sh	LS_TEST_BIN
cm_label_sync_mcp.sh	CONSTITUTION_ROOT
cm_label_sync_render.sh	CONSTITUTION_ROOT
cm_live_ab_harness.sh	CM_LIVE_AB_ENGINE
cm_mandatory_helixtranslate_pipeline.sh	CM_TRANSLATION_DIR
cm_mandatory_translation_review.sh	CM_TRANSLATION_DIR
cm_multitrack_bind_on_start.sh	MULTITRACK_ENGINE_DIR
cm_multitrack_bootstrap_idempotent.sh	MULTITRACK_ENGINE_DIR
cm_multitrack_engine_in_constitution.sh	MULTITRACK_ENGINE_DIR
cm_multitrack_fallback_monitor.sh	MULTITRACK_ENGINE_DIR
cm_multitrack_headless_spawn.sh	MULTITRACK_ENGINE_DIR
cm_multitrack_ruler_supervisor.sh	MULTITRACK_ENGINE_DIR
cm_no_byte_identical_fork.sh	CM_FORK_ALLOWLIST
cm_no_byte_identical_fork.sh	CM_FORK_SCAN_ROOTS
cm_opendesign_ui_system.sh	OD_MANIFEST_GLOBS
cm_opendesign_ui_system.sh	OD_THEME_GLOBS
cm_opendesign_ui_system.sh	OD_TOKEN_GLOBS
cm_opendesign_ui_system.sh	OD_VISREG_GLOBS
cm_oracle_strategy_named_and_independent.sh	ORACLE_GUARD_BASELINE
cm_oracle_strategy_named_and_independent.sh	ORACLE_GUARD_EXCLUDE
cm_oracle_strategy_named_and_independent.sh	ORACLE_GUARD_GLOB
cm_oracle_strategy_named_and_independent.sh	ORACLE_GUARD_ROOT
cm_payg_default_cheap_tier.sh	CMA_PROVIDERS_DIR
cm_production_readiness_gauge.sh	CM_BADGE_CLOSED_COLORS
cm_production_readiness_gauge.sh	CM_READINESS_BADGE_LABEL
cm_production_readiness_gauge.sh	CM_READINESS_WORDS
cm_production_readiness_gauge.sh	CM_README_PATH
cm_protected_regression_spec_gate.sh	CM_PROTECTED_MAX_RATIO
cm_readme_export_sync.sh	CM_README_EXPORT_SYNC_EXPORTS
cm_session_resumption_file_present.sh	CM_RESUMPTION_FILE
cm_session_resumption_file_present.sh	CM_RESUMPTION_MIN_BYTES
cm_setup_prompt_latest_present.sh	SETUP_PROMPT_EXTRACT_LIB
cm_skill_surface_budget.sh	CM_SKILL_SURFACE_ENGINE
cm_test_mock_pid_explicit_int.sh	MOCK_PID_GUARD_EXCLUDE
cm_test_mock_pid_explicit_int.sh	MOCK_PID_GUARD_GLOB
cm_test_mock_pid_explicit_int.sh	MOCK_PID_GUARD_ROOT
cm_work_division_exclusive_claim.sh	MT_CLAIM_BIN
covenant_propagation_suite.sh	COVENANT_PROPAGATION_ANCHORS
'

# CM_GATE_SELF -- basename of the gate that sourced this library, resolved ONCE at source time.
# Source time is the only point at which the gate is unambiguously on the call stack: a later call from
# inside cm_gate_env_set sees this library's own frames first, and a command substitution adds a frame of
# its own. Resolving here keeps ONE answer for the seam check and for the notes.
# Empty (a non-gate caller such as a release or hook script) means NO seam: the allowlist opens nothing.
CM_GATE_SELF=""
_cm_gate_self_resolve() {
    local i f
    for ((i = 0; i < ${#BASH_SOURCE[@]}; i++)); do
        f="${BASH_SOURCE[i]}"
        # A caller may compute this library's path as "<gatedir>/../lib/...", so the SKIP must be decided
        # on the '/lib/' SEGMENT and on this library's own basename, never on the literal 'gates/lib'
        # spelling: the '..' form matches '*/scripts/gates/*' and would otherwise be taken for the gate
        # (measured: it resolved to gate_env_override.sh, so every seam was denied for the right reason
        # but named the wrong gate).
        case "$f" in
            */lib/*|*gate_env_override.sh) continue ;;
            */scripts/gates/*) printf '%s' "${f##*/}"; return 0 ;;
        esac
    done
    return 1
}
CM_GATE_SELF="$(_cm_gate_self_resolve)" || CM_GATE_SELF=""

# cm_gate_test_mode_seam_allowed <ENV_NAME> -- 0 only when CM_GATE_TM_SEAMS lists (CM_GATE_SELF, ENV_NAME).
# An unresolvable gate identity is a denial: the switch opens nothing the allowlist does not name.
cm_gate_test_mode_seam_allowed() {
    local __n="$1" __g __v
    [ -n "$CM_GATE_SELF" ] || return 1
    while IFS=$'\t' read -r __g __v; do
        [ -n "$__g" ] || continue
        case "$__g" in '#'*) continue ;; esac
        if [ "$__g" = "$CM_GATE_SELF" ] && [ "$__v" = "$__n" ]; then return 0; fi
    done <<< "$CM_GATE_TM_SEAMS"
    return 1
}
cm_gate_env_set() {
    local __out="$1" __name="$2" __def="$3" __kind="${4:-value}" __val __root __real __ok=0 __why="" __r __seam=0
    local -a __troots=() __trusted=()
    shift 4 2>/dev/null || shift $#
    while [ $# -gt 0 ]; do
        case "$1" in
            --test-root) if [ $# -ge 2 ]; then __troots+=("$2"); shift 2; else shift; fi ;;
            --trusted)   if [ $# -ge 2 ]; then __trusted+=("$2"); shift 2; else shift; fi ;;
            *) shift ;;
        esac
    done
    __val="${!__name:-}"
    if [ -z "$__val" ]; then printf -v "$__out" '%s' "$__def"; return 0; fi
    if [ "$__kind" = path ]; then
        __real="$(readlink -m -- "$__val" 2>/dev/null)" || __real=""
        if [ -n "$__real" ] && [ ${#__trusted[@]} -gt 0 ]; then
            for __r in "${__trusted[@]}"; do
                [ -n "$__r" ] || continue
                if [ "$__real" = "$(readlink -m -- "$__r" 2>/dev/null)" ]; then __ok=2; break; fi
            done
        fi
    fi
    __seam=0
    if [ "$__ok" = 0 ] && [ "${HELIX_TEST_MODE:-}" = "1" ]; then
        # R-06: the switch alone opens nothing; this exact (gate, name) pair must be allowlisted
        if cm_gate_test_mode_seam_allowed "$__name"; then __seam=1; fi
    fi
    if [ "$__ok" = 0 ] && [ "$__seam" = 1 ]; then
        if [ "$__kind" = path ]; then
            __root="$(readlink -m -- "${TMPDIR:-/tmp}" 2>/dev/null)"
            if [ -n "$__root" ] && [ -n "$__real" ] && [ "$__root" != "/" ] && [ "${__real#"$__root"/}" != "$__real" ]; then
                __ok=1
            else
                for __r in ${__troots[@]+"${__troots[@]}"}; do
                    __r="$(readlink -m -- "$__r" 2>/dev/null)" || continue
                    if [ -n "$__r" ] && [ "$__r" != "/" ] && [ -n "$__real" ] && [ "${__real#"$__r"/}" != "$__real" ]; then __ok=1; break; fi
                done
            fi
            [ "$__ok" = 1 ] || __why=" and a path under the temp root"
        else
            __ok=1
        fi
    elif [ "$__ok" = 0 ]; then
        # an if, not "$([ .. ] && echo ..)": that substitution returns 1 for kind=value and a set -e caller would exit
        if [ "$__kind" = path ]; then __why=' and a path under the temp root'; fi
    fi
    if [ "$__ok" != 0 ]; then
        CM_GATE_OVERRIDES_HONOURED="${CM_GATE_OVERRIDES_HONOURED:+$CM_GATE_OVERRIDES_HONOURED,}${__name}"
        if [ "$__kind" = path ]; then printf -v "$__out" '%s' "$__real"; else printf -v "$__out" '%s' "$__val"; fi
        echo "gate_env_override: honouring ${__name}$([ "$__ok" = 2 ] && echo ' (trusted production path)' || echo ' (HELIX_TEST_MODE=1)')" >&2
    else
        if [ "${HELIX_TEST_MODE:-}" = "1" ]; then
            echo "gate_env_override: ignoring ${__name} (HELIX_TEST_MODE=1 does not open this seam: ${CM_GATE_SELF:-${0##*/}} has no CM_GATE_TM_SEAMS row for ${__name}); using the real default" >&2
        else
            echo "gate_env_override: ignoring ${__name} (a verdict-affecting override needs HELIX_TEST_MODE=1${__why}); using the real default" >&2
        fi
        printf -v "$__out" '%s' "$__def"
    fi
}
