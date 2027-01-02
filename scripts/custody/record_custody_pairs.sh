#!/usr/bin/env bash
# record_custody_pairs.sh — write REAL §11.4.146(D3) custody chains for a small,
# declared set of items: guard-registry row + a harness-written RED+GREEN
# verdict pair on DISTINCT artifact fingerprints.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# `scripts/custody/custody_sweep.py` (Seam B) refuses to call a done-claiming
# item `complete` unless it holds the four-link chain of §11.4.146(D3)(1):
#
#   exact-id guard_registry row -> executable guard -> §11.4.115(F) machine-
#   written RED+GREEN pair on DISTINCT fingerprints -> class-matched evidence
#
# The pre-existing backlog is covered by a shrink-only ratchet, and NO item has
# ever been moved from `ratchet` to `complete` because writing that pair by hand
# is exactly what §11.4.115(F)(1) forbids ("a hand-authored verdict is
# detectable because the fingerprint/target identity must re-verify against the
# artifacts it cites"). This script is the HARNESS that writes them: it RUNS
# both polarities, records the exit codes and fingerprints it observed, and
# refuses to write anything unless the observation has the required polarity.
#
# ── What makes a pair GENUINE here (the anti-bluff core, §11.4.115(F)(3)) ────
# For each declared item the script produces THREE runs, never one:
#
#   RED   the guard run against the PRE-FIX artifact of the item's subject —
#         either the exact git blob before the fix commit, or the catalogued
#         §1.1 mutant the item names. MUST exit != 0.
#   CTL   the SAME guard run in the SAME sandbox shape against the CURRENT
#         (unmutated) subject. MUST exit 0, and its fingerprint MUST equal the
#         GREEN fingerprint. This is the control needle (§11.4.201(7)(b)) for
#         the RED: it proves the RED failure is caused by the ARTIFACT and not
#         by a missing file, a bad path or a broken sandbox. A RED without a
#         passing CTL is refused.
#   GREEN the guard in its real location, run `--iterations` times (§11.4.50).
#         Every iteration MUST exit 0 with an IDENTICAL output hash.
#
# The recorded fingerprint is the sha256 over the declared subject files'
# `<path>\t<sha256>` lines, computed identically for RED and GREEN, so the
# §11.4.115(F)(2) requirement "GREEN's fingerprint != RED's fingerprint" is
# re-verified at write time and a no-op fix is refused rather than recorded.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   bash scripts/custody/record_custody_pairs.sh [--check] [--item <ID>]…
#        [--evidence-class <source|artifact|runtime>]
#        [--artifact <path>]…  [--runtime-probe <command>]
#
#   --check          run everything, print the verdicts, write NOTHING
#                    (neither evidence files nor store rows)
#   --item <ID>      restrict to the declared items named (repeatable);
#                    default: every declared item
#   --evidence-class DECLARE the evidence class the run intends to produce.
#                    This is a DECLARATION OF INTENT ONLY — the class actually
#                    STORED is re-derived from what the run OBSERVED (see
#                    "Evidence classes" below), and a declaration the evidence
#                    does not support is REFUSED, never silently downgraded.
#   --artifact <path>  a built/packaged artifact this run observed (repeatable;
#                    relative paths resolve against the repository root). Each
#                    is hashed AT RUN TIME and folded into the recorded
#                    fingerprint, so the stored class can be derived as
#                    `artifact` instead of `source`.
#   --runtime-probe <command>
#                    a command the harness EXECUTES three times, once per
#                    observation phase, as `<command> red|ctl|green`. It must
#                    exit 0 and print, on stdout, three `key=value` lines:
#                      target=<live target identity, read at run time>
#                      fingerprint=<artifact fingerprint, READ FROM the target>
#                      guard_cmd=<command that runs the guard against it>
#                    The harness then executes `guard_cmd` itself. This is what
#                    makes `runtime` a DERIVED class rather than a label.
#
# ── Evidence classes (§11.4.226(1)/(2), §11.4.289(D)) ───────────────────────
#   The store's `evidence_class` column is a closed set, ranked
#   `source < artifact < runtime`, and the sweep refuses a pair whose class is
#   below its item type's declared floor (`evidence_floor.<Type>` in the
#   consumer config). §11.4.226(2) requires the class to be proven by MACHINE
#   FIELDS, never by a label, so this harness DERIVES it from what it observed:
#
#     source    the guard ran against the working tree only; the fingerprint is
#               the sha256 of the subject files as they sit in the repository,
#               and the target identity is the repo HEAD.
#     artifact  the same, plus one or more real built artifacts that the harness
#               OPENED and content-hashed at run time (`--artifact`); their
#               hashes are folded into the fingerprint.
#     runtime   a LIVE target was observed at run time by `--runtime-probe`, the
#               fingerprint was READ FROM THAT TARGET, and the guard was run
#               through the target-directing command the observation returned.
#
#   Evidence can RAISE the stored class above the declaration (an undeclared
#   run that does supply a live target IS runtime-class). Evidence can never
#   LOWER it: `--evidence-class runtime` without a usable probe is REFUSED with
#   `CUSTODY-PAIR-REFUSED:` and exit 2 — a silent downgrade to `source` would
#   hide exactly the gap the caller needs to see (§11.4.1 FAIL-bluff).
#
#   Honest boundary (§11.4.6): the runtime derivation proves that a live target
#   identity and an on-target artifact fingerprint were READ AT RUN TIME by the
#   harness, that the target reported DIFFERENT fingerprints for the RED and the
#   GREEN, and that the guard failed then passed through commands the live
#   observation supplied. The probe is consumer DATA: like the guard itself, a
#   probe that fabricates its observations is a forged instrument, which no
#   harness can distinguish from a lying guard (§11.4.273, §11.4.201).
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   config/custody.conf            the consumer DATA — `custody_db` (the store
#                                  path) and the optional `evidence_dir` (the
#                                  evidence root, default docs/qa/custody)
#   the declared items below       item id, guard path, subject, pre-fix origin
#   git history / the repository   the pre-fix blobs and catalogued mutants
#   $CUSTODY_ROOT                  optional override of the resolved repository
#                                  root (a test seam; the sweep has --root)
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   docs/qa/custody/<ID>/red.txt   both the RED and its CTL run, with the
#                                  machine fields of §11.4.115(F)(1), the
#                                  derived `evidence_class` and the
#                                  `evidence_class_derivation:` line that shows
#                                  HOW it was derived
#   docs/qa/custody/<ID>/green.txt the iteration-by-iteration GREEN record
#   <custody_db>                   one `guard_registry` row + one RED verdict +
#                                  one GREEN verdict per item (re-running
#                                  replaces, so the script is idempotent)
#   stdout                         one `PAIR: <ID> …` line per item and a final
#                                  `VERDICT: PASS|FAIL|WIRED=0|1|N`
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Writes the two evidence files and the three store rows per item. Builds
#   disposable sandboxes under `mktemp -d` and removes them through
#   `safe_rm_rf` (§11.4.287); it NEVER edits the repository tree, never runs
#   git write commands, and never touches another item's rows.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3 (stdlib sqlite3/hashlib), git (read-only), and the guards and
#   subjects of the declared items. Parses clean under `bash -n` (§11.4.67).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  every declared (or selected) item's pair was observed with the required
#      polarity and written (`--check`: observed only)
#   1  at least one item failed — a wrong polarity, an absent control needle,
#      identical fingerprints, a non-deterministic GREEN, or a store write that
#      did not land. Nothing is written for the failing item.
#   2  the instrument could not run (no python3, no safe_rm helper, unreadable
#      config) OR an `--evidence-class` declaration is not supported by the
#      evidence the invocation can collect (no `--runtime-probe`, no
#      `--artifact`, an out-of-set class) — REFUSED with `CUSTODY-PAIR-REFUSED:`,
#      never 0 and never silently downgraded (§11.4.201(6), §11.4.226(2))
#
# ── Cross-references ────────────────────────────────────────────────────────
#   `docs/scripts/record_custody_pairs.md` (§11.4.18 guide),
#   `scripts/custody/custody_sweep.py` (the sweep these chains satisfy),
#   `scripts/custody/custody_schema.sql` (the schema written),
#   `scripts/gates/cm_status_custody_sweep.sh` (the gate path),
#   `docs/mission/v74/P4_custody_progress.md` (the measured result),
#   §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.50, §11.4.201(7)(b),
#   §11.4.273, §11.4.287, §11.4.18, §11.4.274.
#
# Classification: universal (§11.4.17) — the declared item table below is this
# repository's consumer DATA; the mechanism (three runs, polarity checks,
# fingerprint cross-validation) carries no project literal.

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# §11.4.35: the root is resolved, not hard-coded. $CUSTODY_ROOT exists so a test
# can exercise this harness against a fixture without writing into the real
# tree; production callers never set it.
ROOT="${CUSTODY_ROOT:-$(cd "${HERE}/../.." && pwd)}"

if ! command -v python3 >/dev/null 2>&1; then
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-BLIND: python3 is unavailable; the pair recorder cannot run (§11.4.201(6))"
    exit 2
fi
if [ ! -f "${ROOT}/scripts/lib/safe_rm.sh" ]; then
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-BLIND: scripts/lib/safe_rm.sh is missing (§11.4.287 requires it for scratch cleanup)"
    exit 2
fi
# shellcheck source=/dev/null
. "${ROOT}/scripts/lib/safe_rm.sh" || exit 2

CONF="${CUSTODY_CONFIG:-${ROOT}/config/custody.conf}"
EVID_REL="docs/qa/custody"
ITERATIONS=3
CHECK_ONLY=0
DECLARED_CLASS="source"
RUNTIME_PROBE=""
ARTIFACT_PATHS=()

# The declared items. Every field is DATA for this repository; the mechanism
# below reads only these.
#   prefix_ref  the commit that LANDED the fix: its parent holds the pre-fix
#               artifact, so `prefix_ref^:<subject>` is the artifact the guard
#               never passed (§11.4.115(F)(2))
#   mutant      for an item whose fix added the coverage rather than the
#               behaviour: the catalogued §1.1 mutant the item names, verbatim
#   subject     the file(s) whose sha256 IS the recorded artifact fingerprint; a
#               DIRECTORY subject (CON-252) is fingerprinted by tree_fingerprint.py
#   guard       the executable guard that must fail RED and pass GREEN
#
# CON-020 is the runtime-class member: its defect is a real signal reaching a
# real process, so it can only close on `runtime` evidence (§11.4.226(1): a Bug
# floor is runtime). Its RED artifact is the same `prefix_ref^` blob, but the
# deployment of that blob, the fingerprint and the guard invocation all come from
# the live target the `--runtime-probe` drives — see
# scripts/custody/probes/con020_pretrap_window_probe.sh.
declare -A ITEM_SUBJECT=(
    [CON-020]="scripts/label-sync/adapters/generic/label-agent-run.sh"
    [CON-220]="scripts/validation/enumerate_decision_mutants.py"
    [CON-236]="tests/test_run_full_suite_mutations.sh"
    [CON-256]="scripts/fastcycle/review/review_record.py"
    [CON-260]="scripts/fastcycle/tokens/dispatch_stamp.sh"
    [CON-128]="scripts/multitrack/multitrack_supervisor.sh"
    [CON-071]="scripts/multitrack/multitrack_sessions.sh"
    [CON-116]="scripts/fastcycle/tests/lib/review_record_genuine.sh"
    [CON-147]="scripts/fastcycle/lib/host_guard.sh"
    [CON-149]="scripts/fastcycle/tests/test_fc_common_run_gate_reaped_r6_regression.sh"
    [CON-100]="scripts/fastcycle/tests/test_host_attribute_red.sh"
    [CON-122]="scripts/skill_activation/skill_activation_lib.sh"
    [CON-312]="scripts/install_constitution.sh"
    [CON-437]="scripts/security/history_secret_scan.sh"
    [CON-513]="scripts/release/render_release_entry.py"
    [CON-514]="scripts/release/render_release_entry.py"
    [CON-515]="scripts/release/tag_and_release.sh"
    [CON-488]="scripts/fastcycle/tests/lib/consumer_section.sh"
    [CON-066]="scripts/gates/lib/gate_env_census.py"
    [CON-041]="scripts/constitution_ext/wiring_ledger.py"
    [CON-216]="scripts/fastcycle/host/host_report.py"
    [CON-146]="scripts/fastcycle/orchestration/custody_sweep.py"
    [CON-119]="scripts/fastcycle/tests/test_fc_supervisor_unit.sh"
    [CON-425]="scripts/security/history_secret_scan.sh"
    [CON-497]="scripts/gates/cm_pr_delivery_account_name_free.sh"
    [CON-018]="scripts/codegraph/codegraph_guard.sh"
    [CON-252]="docs/optimization/.mermaid_assets"
    [CON-044]="scripts/gates/cm_oracle_strategy_named_and_independent.sh"
    [CON-118]="scripts/multitrack/test_multitrack_persistent_launch_survives_session_teardown.sh"
    [CON-438]="scripts/security/history_secret_scan.sh"
    [CON-300]="scripts/release/derive_release_facts.sh"
    [CON-120]="scripts/fastcycle/cycle/select_sample.py"
    [CON-170]="scripts/codegraph/runner_patches/fkidx1.py"
    [CON-038]="scripts/constitution_ext/wiring_ledger.py"
    [CON-037]="scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh"
    [CON-436]="scripts/security/history_secret_scan.sh"
    [CON-423]="scripts/security/history_secret_scan.sh"
    [CON-453]="scripts/gitleaks/gitleaks_run_scan.sh"
    [CON-585]="scripts/gitleaks/gitleaks_run_scan.sh"
    [CON-586]="scripts/gitleaks/gitleaks_run_scan.sh"
    [CON-589]="scripts/gitleaks/gitleaks_run_scan.sh"
    [CON-035]="scripts/gates/lib/gate_env_census.py"
    [CON-011]="scripts/fastcycle/tests/check_safepath_census.py"
    [CON-054]="scripts/multitrack/test_multitrack_sessions_argparse.sh"
    [CON-411]="config/full_suite_manifest.tsv"
    [CON-235]="scripts/full_suite/run_full_suite.py"
    [CON-015]="scripts/gates/lib/gate_env_census.py"
    [CON-043]="scripts/gates/cm_oracle_strategy_named_and_independent.sh"
    [CON-272]="README.md"
    [CON-111]="docs/faq/extensions_faq.md"
    [CON-428]="docs/qa/secscan_deadlock_2026_11_16/README.md"
    [CON-078]="scripts/multitrack/test_multitrack_sessions_pid_status.sh"
    [CON-487]="scripts/fastcycle/tests/test_consumer_section_con092_red.sh"
    [CON-212]="scripts/codegraph/tests/test_unit_safe.sh"
    [CON-104]="scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh"
    [CON-269]="docs/scripts/README.md"
    [CON-144]="scripts/gates/cm_release_gate_anchor_wired.sh"
    [CON-450]="scripts/fastcycle/tests/check_safepath_census.py"
    [CON-171]="scripts/codegraph/fk_index_patch.py"
    [CON-176]="scripts/codegraph/fk_index_patch.py"
    [CON-313]="scripts/workable-items/cmd/workable-items/crud.go"
    [CON-647]="scripts/gates/cm_production_readiness_tracker_present.sh"
    [CON-443]="scripts/release/land_vehicle.sh"
    [CON-009]="scripts/fastcycle/cycle/baseline_replay.sh"
    [CON-631]="scripts/gates/cm_issues_sync_pipeline_proof.sh"
    [CON-373]="scripts/hooks/guard-destructive-paths.py"
    [CON-590]="scripts/workable-items/secret_canon.py"
    [CON-591]="scripts/workable-items/secret_canon.py"
    [CON-652]="scripts/full_suite/run_full_suite.py"
    [CON-673]="scripts/gates/cm_closure.sh"
    [CON-674]="scripts/hooks/guard-destructive-paths.py"
    [CON-675]="scripts/hooks/guard-destructive-paths.py"
    [CON-008]="docs/scripts/cm_killpg_pgid_guard.md"
    [CON-271]="docs/guides/pr_delivery_task_guide.md"
    [CON-399]="docs/qa/engine_created_at_2026_11_13/round2/follow_up_register.md"
    [CON-496]="config/delivery.conf"
    [CON-158]="scripts/validation/meta_test_verification.sh"
    [CON-402]="scripts/release_tag.sh"
    [CON-653]="scripts/release/lib/evidence_census.py"
    [CON-446]="scripts/release/lib/landing_drift_checks.sh"
    [CON-516]="scripts/release/tag_and_release.sh"
    [CON-517]="scripts/release/tag_and_release.sh"
)
declare -A ITEM_GUARD=(
    [CON-020]="scripts/label-sync/adapters/tests/test_pretrap_window_live.sh"
    [CON-220]="scripts/validation/test_enumerate_decision_mutants_r2_regression.sh"
    [CON-236]="tests/test_run_full_suite_mutations_table.sh"
    [CON-256]="scripts/fastcycle/tests/test_review_record_store_tier_all_entries_regression.sh"
    [CON-260]="scripts/fastcycle/tokens/test_dispatch_stamp_class.sh"
    [CON-128]="scripts/custody/guards/con128_supervisor_watch_orphan_live.sh"
    [CON-071]="scripts/custody/guards/con071_sessions_dash_noargs_live.sh"
    [CON-116]="scripts/custody/guards/con116_review_record_genuine_dash_live.sh"
    [CON-147]="scripts/custody/guards/con147_dash_nproc_live.sh"
    [CON-149]="scripts/custody/guards/con149_dash_echo_live.sh"
    [CON-100]="scripts/custody/guards/con100_env_gap_skip_not_fail_live.sh"
    [CON-122]="scripts/custody/guards/con122_skill_session_liveness_live.sh"
    [CON-312]="scripts/custody/guards/con312_installer_sigpipe_live.sh"
    [CON-437]="scripts/custody/guards/con437_shallow_history_blind_live.sh"
    [CON-513]="scripts/custody/guards/con513_render_placeholder_live.sh"
    [CON-514]="scripts/custody/guards/con514_render_verdict_vocab_live.sh"
    [CON-515]="scripts/custody/guards/con515_gitea_token_binding_live.sh"
    [CON-488]="scripts/custody/guards/con488_consumer_section_counter_owned_live.sh"
    [CON-066]="scripts/custody/guards/con066_census_jq_env_dump_live.sh"
    [CON-041]="scripts/custody/guards/con041_backup_refusal_leaves_no_state_live.sh"
    [CON-216]="scripts/custody/guards/con216_host_report_ps_failure_live.sh"
    [CON-146]="scripts/custody/guards/con146_stash_patch_canonical_live.sh"
    [CON-119]="scripts/custody/guards/con119_unix_socket_path_live.sh"
    [CON-425]="scripts/custody/guards/con425_replace_ref_hides_secret_live.sh"
    [CON-497]="scripts/custody/guards/con497_selfconsumer_root_config_live.sh"
    [CON-018]="scripts/custody/guards/con018_codegraph_guard_variable_subcommand_live.sh"
    [CON-252]="scripts/custody/guards/con252_mermaid_assets_complete_live.sh"
    [CON-044]="scripts/custody/guards/con044_oracle_basis_line_claim_live.sh"
    [CON-118]="scripts/custody/guards/con118_persistent_launch_user_bus_live.sh"
    [CON-438]="scripts/custody/guards/con438_caller_config_redirect_live.sh"
    [CON-300]="scripts/custody/guards/con300_release_facts_shallow_refusal_live.sh"
    [CON-120]="scripts/custody/guards/con120_select_sample_unparseable_tristate_live.sh"
    [CON-170]="scripts/custody/guards/con170_fkidx1_list_opener_count_live.sh"
    [CON-038]="scripts/custody/guards/con038_wiring_ledger_rollback_dir_preflight_live.sh"
    [CON-037]="scripts/custody/guards/con037_replica_for_symlink_escape_live.sh"
    [CON-436]="scripts/custody/guards/con436_fetched_ref_collision_live.sh"
    [CON-423]="scripts/custody/guards/con423_exact_match_deadlock_live.sh"
    [CON-453]="scripts/custody/guards/con453_scanner_git_read_time_hiding_live.sh"
    [CON-585]="scripts/custody/guards/con585_scanner_noncommit_ref_live.sh"
    [CON-586]="scripts/custody/guards/con586_scanner_logopts_narrowing_live.sh"
    [CON-589]="scripts/custody/guards/con589_scanner_config_single_source_live.sh"
    [CON-035]="scripts/custody/guards/con035_census_shell_child_live.sh"
    [CON-011]="scripts/custody/guards/con011_safepath_census_bash_identity_live.sh"
    [CON-054]="scripts/custody/guards/con054_head_red_builder_live.sh"
    [CON-411]="scripts/custody/guards/con411_manifest_rows_live.sh"
    [CON-235]="scripts/custody/guards/con235_excl_lock_symlink_live.sh"
    [CON-015]="scripts/custody/guards/con015_census_jq_indirection_live.sh"
    [CON-043]="scripts/custody/guards/con043_oracle_exclusions_nonregular_live.sh"
    [CON-272]="scripts/custody/guards/con272_readme_fixed_cell_revisions_live.sh"
    [CON-111]="scripts/custody/guards/con111_faq_item10_states_shipped_live.sh"
    [CON-428]="scripts/custody/guards/con428_secscan_readme_red_note_live.sh"
    [CON-078]="scripts/custody/guards/con078_carrier_immune_block_honest_live.sh"
    [CON-487]="scripts/custody/guards/con487_consumer_section_skip_pair_live.sh"
    [CON-212]="scripts/custody/guards/con212_unit_safe_u59_long_tmpdir_live.sh"
    [CON-104]="scripts/custody/guards/con104_balance_autoselect_mock_override_live.sh"
    [CON-269]="scripts/custody/guards/con269_doc_reachability_index_live.sh"
    [CON-144]="scripts/custody/guards/con144_env_census_blk_read_order_live.sh"
    [CON-450]="scripts/custody/guards/con450_safepath_census_summary_live.sh"
    [CON-171]="scripts/custody/guards/con171_runner_reused_partial_lock_live.sh"
    [CON-176]="scripts/custody/guards/con176_runner_manifest_pins_launcher_live.sh"
    [CON-313]="scripts/custody/guards/con313_engine_created_at_preserved_live.sh"
    [CON-647]="scripts/custody/guards/con647_prtracker_absent_fails_live.sh"
    [CON-443]="scripts/custody/guards/con443_pr_landing_drift_check_live.sh"
    [CON-009]="scripts/custody/guards/con009_replay_stop_mask_rows_live.sh"
    [CON-631]="scripts/custody/guards/con631_env_census_ambient_read_live.sh"
    [CON-373]="scripts/custody/guards/con373_destructive_guard_sh_s_stdin_live.sh"
    [CON-590]="scripts/custody/guards/con590_secret_canon_unlisted_tail_live.sh"
    [CON-591]="scripts/custody/guards/con591_secret_canon_identified_by_leet_heredoc_live.sh"
    [CON-652]="scripts/custody/guards/con652_full_suite_tree_ident_submodule_argv_live.sh"
    [CON-673]="scripts/custody/guards/con673_gate_env_reads_routed_live.sh"
    [CON-674]="scripts/custody/guards/con674_destructive_guard_home_guarded_expansion_live.sh"
    [CON-675]="scripts/custody/guards/con675_destructive_guard_stdin_device_live.sh"
    [CON-008]="scripts/custody/guards/con008_killpg_unrecorded_gitlink_limit_live.sh"
    [CON-271]="scripts/custody/guards/con271_roadmap_item_token_rule_live.sh"
    [CON-399]="scripts/custody/guards/con399_restore_plan_decision_recorded_live.sh"
    [CON-496]="scripts/custody/guards/con496_pr_delivery_declared_live.sh"
    [CON-158]="scripts/custody/guards/con158_meta_test_tree_unchanged_live.sh"
    [CON-402]="scripts/custody/guards/con402_release_tag_git_env_live.sh"
    [CON-653]="scripts/custody/guards/con653_git_env_census_member_live.sh"
    [CON-446]="scripts/custody/guards/con446_drift_checks_trusted_base_live.sh"
    [CON-516]="scripts/custody/guards/con516_pushurl_readback_live.sh"
    [CON-517]="scripts/custody/guards/con517_dryrun_id_dedup_unconfirmed_live.sh"
)
declare -A ITEM_ORIGIN=(
    [CON-020]="prefix_ref:c2f6b3cb"
    [CON-220]="prefix_ref:1c6c4f37"
    [CON-236]="prefix_ref:3eae13fc"
    [CON-256]="mutant:RVM-B-store-tier-ledger-dropped"
    [CON-260]="mutant:DSM-B-policy-precedence-swapped"
    [CON-128]="prefix_ref:9dc91300"
    [CON-071]="prefix_ref:949ea761"
    [CON-116]="prefix_ref:64c338e3"
    [CON-147]="prefix_ref:6e66a766"
    [CON-149]="prefix_ref:af4924e2"
    [CON-100]="prefix_ref:949ea761"
    [CON-118]="prefix_ref:258b2bb3"
    [CON-438]="prefix_ref:ff5f6e16"
    [CON-122]="prefix_ref:3f1c0934"
    [CON-312]="prefix_ref:d0a6832f"
    [CON-437]="prefix_ref:4989c322"
    [CON-513]="prefix_ref:87923dc6"
    [CON-514]="prefix_ref:87d61ba4"
    [CON-515]="prefix_ref:85f4e880"
    [CON-488]="prefix_ref:ff5f6e16"
    [CON-066]="prefix_ref:307e9df7"
    [CON-041]="prefix_ref:eee625ce"
    [CON-216]="prefix_ref:bf15deeb"
    [CON-146]="prefix_ref:94fb517a"
    [CON-119]="prefix_ref:ee2c4261"
    [CON-425]="prefix_ref:778debdb"
    [CON-497]="prefix_ref:78e3d9fd"
    [CON-018]="prefix_ref:ff5f6e16"
    [CON-252]="prefix_ref:85d5e3a0f"
    [CON-044]="prefix_ref:a3f75277"
    [CON-300]="prefix_ref:ff5f6e16"
    [CON-120]="prefix_ref:1113e352"
    [CON-170]="prefix_ref:ff5f6e16"
    [CON-038]="prefix_ref:96574e36"
    [CON-037]="prefix_ref:eee625ce"
    [CON-436]="prefix_ref:ff5f6e16"
    [CON-423]="prefix_ref:5fed41df"
    [CON-453]="prefix_ref:4989c322"
    [CON-585]="prefix_ref:fb57b414"
    [CON-586]="prefix_ref:fb57b414"
    [CON-589]="prefix_ref:fb57b414"
    [CON-035]="prefix_ref:d4e3c783"
    [CON-011]="prefix_ref:d717fc6c"
    [CON-054]="prefix_ref:2ca4d1b4"
    [CON-411]="prefix_ref:0aaf3f95"
    [CON-235]="prefix_ref:480f335c"
    [CON-015]="prefix_ref:e37aa4bd"
    [CON-043]="prefix_ref:f8a45dba"
    [CON-272]="prefix_ref:ff5f6e16"
    [CON-111]="prefix_ref:ff5f6e16"
    [CON-428]="prefix_ref:ff5f6e16"
    [CON-078]="prefix_ref:ff5f6e16"
    [CON-487]="prefix_ref:ff5f6e16"
    [CON-212]="prefix_ref:ff5f6e16"
    [CON-104]="prefix_ref:ff5f6e16"
    [CON-269]="prefix_ref:94770bb6"
    [CON-144]="prefix_ref:77553d02"
    [CON-450]="prefix_ref:7464676bc"
    [CON-171]="prefix_ref:85d5e3a0f"
    [CON-176]="mutant:CON176-RP3"
    [CON-313]="prefix_ref:5da395081"
    [CON-647]="mutant:CON647-GM3"
    [CON-443]="prefix_ref:695de4d91"
    [CON-009]="mutant:CON009-A"
    [CON-631]="prefix_ref:e324a532"
    [CON-373]="prefix_ref:9c78ecab"
    [CON-590]="prefix_ref:a576b2c6"
    [CON-591]="prefix_ref:a576b2c6"
    [CON-652]="prefix_ref:1ea5e59c"
    [CON-673]="prefix_ref:0c27ed16"
    [CON-674]="prefix_ref:1aabae51"
    [CON-675]="prefix_ref:73599eba"
    [CON-008]="prefix_ref:ff5f6e16"
    [CON-271]="prefix_ref:ff5f6e16"
    [CON-399]="prefix_ref:ff5f6e16"
    [CON-496]="mutant:CON496-mode-direct"
    [CON-158]="prefix_ref:5b34751b0"
    [CON-402]="prefix_ref:3281d92ef"
    [CON-653]="prefix_ref:5996ae61e"
    [CON-446]="prefix_ref:49d410e9"
    [CON-516]="prefix_ref:49d410e9"
    [CON-517]="prefix_ref:49d410e9"
)
# CON-020 is the runtime-class member: its defect is a real signal reaching a
# real process, so it can only close on `runtime` evidence (§11.4.226(1): a Bug
# floor is runtime). Its RED artifact is the same `prefix_ref^` blob, but the
# deployment of that blob, the fingerprint and the guard invocation all come from
# the live target the `--runtime-probe` drives — see
# scripts/custody/probes/con020_pretrap_window_probe.sh, and record it with:
#   bash scripts/custody/record_custody_pairs.sh --item CON-020 \
#        --evidence-class runtime \
#        --runtime-probe "bash $PWD/scripts/custody/probes/con020_pretrap_window_probe.sh"
# It is DELIBERATELY absent from DEFAULT_DECLARED below: a source-class default
# run cannot honestly record it (an unsupported `--evidence-class runtime` is
# REFUSED, and a source-class pair would sit below its own floor), so the item is
# never swept into the default batch — it is opted in explicitly, above.
#
# The second runtime batch (CON-128, CON-071, CON-116) is declared the same way
# and for the same reason: each is a Bug whose defect is a real signal or a real
# execution outcome reaching a real process, so each can only close on `runtime`
# evidence (§11.4.226(1)). They share ONE generic live target + probe driven by
# the DATA row in scripts/custody/probes/live_items.tsv (§11.4.251: the variation
# between them is data, never three near-identical copies of the probe), e.g.
#   bash scripts/custody/record_custody_pairs.sh --item CON-128 \
#        --evidence-class runtime \
#        --runtime-probe "env CUSTODY_LIVE_ITEM=CON-128 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
# A fourth runtime batch (CON-513, CON-514, CON-515) is declared the same way, for
# the same reason: each is release tooling whose defect is the live DECISION of a
# real interpreter or a real bash process on a real input, so a source-class pair
# would record evidence that never reaches the defect (§11.4.226(1)). Two of them
# share one subject (render_release_entry.py) but not one defect: CON-513's RED is
# the blob before 87923dc6 and CON-514's is the blob before 87d61ba4, so each item
# is observed against the bytes its own fix replaced.
declare -A ITEM_RUNTIME_ONLY=(
    [CON-020]=1 [CON-128]=1 [CON-071]=1 [CON-116]=1 [CON-147]=1 [CON-149]=1
    [CON-122]=1 [CON-312]=1 [CON-437]=1
    [CON-513]=1 [CON-514]=1 [CON-515]=1
    [CON-488]=1 [CON-066]=1 [CON-041]=1
    [CON-216]=1 [CON-146]=1 [CON-119]=1
    [CON-425]=1
    [CON-497]=1
    [CON-018]=1
    [CON-252]=1
    [CON-044]=1
    [CON-118]=1
    [CON-438]=1
    [CON-100]=1
    [CON-120]=1
    [CON-170]=1
    [CON-038]=1
    [CON-037]=1
    [CON-436]=1
    [CON-423]=1
    [CON-453]=1
    [CON-585]=1
    [CON-586]=1
    [CON-589]=1
    [CON-035]=1
    [CON-011]=1
    [CON-054]=1
    [CON-411]=1
    [CON-235]=1
    [CON-015]=1
    [CON-043]=1
    [CON-144]=1
    [CON-450]=1
    [CON-171]=1
    [CON-313]=1
    [CON-631]=1
    [CON-373]=1 [CON-590]=1 [CON-591]=1 [CON-652]=1 [CON-673]=1 [CON-674]=1 [CON-675]=1
    [CON-158]=1
    [CON-402]=1
    [CON-653]=1
    [CON-446]=1 [CON-516]=1 [CON-517]=1
)
DEFAULT_DECLARED=(CON-220 CON-236 CON-256 CON-260)

selected=()
while [ $# -gt 0 ]; do
    case "$1" in
        --check) CHECK_ONLY=1 ;;
        --item) shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL"; echo "usage: --item needs a value"; exit 2; }; selected+=("$1") ;;
        --item=*) selected+=("${1#--item=}") ;;
        --evidence-class) shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL"; echo "usage: --evidence-class needs a value"; exit 2; }; DECLARED_CLASS="$1" ;;
        --evidence-class=*) DECLARED_CLASS="${1#--evidence-class=}" ;;
        --artifact) shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL"; echo "usage: --artifact needs a value"; exit 2; }; ARTIFACT_PATHS+=("$1") ;;
        --artifact=*) ARTIFACT_PATHS+=("${1#--artifact=}") ;;
        --runtime-probe) shift; [ $# -gt 0 ] || { echo "VERDICT: FAIL"; echo "usage: --runtime-probe needs a value"; exit 2; }; RUNTIME_PROBE="$1" ;;
        --runtime-probe=*) RUNTIME_PROBE="${1#--runtime-probe=}" ;;
        -h|--help)
            # Print the whole leading documentation block, however long it grows.
            awk 'NR > 1 { if (/^#/) { sub(/^# ?/, ""); print; next } exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) echo "VERDICT: FAIL"; echo "unknown argument: $1"; exit 2 ;;
    esac
    shift
done
if [ "${#selected[@]}" -eq 0 ]; then selected=("${DEFAULT_DECLARED[@]}"); fi

for it in "${selected[@]}"; do
    if [ -z "${ITEM_GUARD[$it]:-}" ]; then
        echo "VERDICT: FAIL"
        echo "CUSTODY-PAIR-UNDECLARED: $it is not a declared item (declared: ${!ITEM_GUARD[*]})"
        exit 2
    fi
done

# The consumer config keys this mechanism consumes — never hard-coded.
# `custody_db` is required; `evidence_dir` is optional (default docs/qa/custody).
TAB=$'\t'
CONF_OUT="$(python3 -I - "$CONF" <<'PY'
import sys
path = sys.argv[1]
want = ("custody_db", "evidence_dir")
try:
    with open(path, encoding="utf-8") as fh:
        for raw in fh:
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, _, v = line.partition("=")
            k = k.strip()
            if k in want:
                print("%s\t%s" % (k, v.strip()))
except OSError as exc:
    sys.exit("CUSTODY-PAIR-BLIND: cannot read %s: %s" % (path, exc))
PY
)" || exit 2
CUSTODY_DB=""
while IFS="$TAB" read -r conf_key conf_val; do
    [ -n "${conf_key:-}" ] || continue
    case "$conf_key" in
        custody_db) CUSTODY_DB="$conf_val" ;;
        evidence_dir) [ -z "$conf_val" ] || EVID_REL="$conf_val" ;;
    esac
done <<<"$CONF_OUT"
if [ -z "${CUSTODY_DB}" ]; then
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-BLIND: ${CONF} declares no custody_db"
    exit 2
fi
case "${CUSTODY_DB}" in /*) ;; *) CUSTODY_DB="${ROOT}/${CUSTODY_DB}" ;; esac
if [ ! -f "${CUSTODY_DB}" ]; then
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-BLIND: custody store absent: ${CUSTODY_DB} (run scripts/custody/apply_custody_schema.sh)"
    exit 2
fi

# ── evidence-class derivation (§11.4.226(1)/(2), §11.4.289(D)) ─────────────
# A closed, RANKED set: `source < artifact < runtime`. §11.4.226(2) requires the
# class to be proven by MACHINE FIELDS, never a label, so the class this run may
# write is DERIVED from what the run OBSERVED. The `--evidence-class` flag only
# declares intent; evidence can RAISE the stored class and can never LOWER it.
class_rank() { case "$1" in source) printf 0 ;; artifact) printf 1 ;; runtime) printf 2 ;; *) printf -- -1 ;; esac; }

# A declaration the evidence does not support is REFUSED, never silently
# downgraded: `--evidence-class runtime` that quietly recorded `source` would
# hide the exact gap the caller needs to see (§11.4.1 FAIL-bluff).
refuse() {
    echo "VERDICT: FAIL"
    echo "CUSTODY-PAIR-REFUSED: $*"
    exit 2
}

ARTIFACT_SALT=""
ARTIFACT_IDENTITY=""
# observe_artifacts: OPEN each declared artifact and content-hash it AT RUN TIME.
# The manifest hash becomes a salt folded into every fingerprint below, so an
# `artifact`-class record names the real bytes the run was handed.
ARTIFACT_ERR=""
observe_artifacts() {
    [ "${#ARTIFACT_PATHS[@]}" -gt 0 ] || return 0
    ARTIFACT_ERR=""
    local manifest
    manifest="$(python3 -I - "$ROOT" "${ARTIFACT_PATHS[@]}" <<'PY'
import hashlib, os, sys
root = sys.argv[1]
lines = []
for raw in sys.argv[2:]:
    ap = raw if os.path.isabs(raw) else os.path.join(root, raw)
    if not os.path.isfile(ap):
        print("error\t--artifact is not a readable regular file: %s" % raw)
        sys.exit(0)
    h = hashlib.sha256()
    with open(ap, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    lines.append("%s\tsha256:%s" % (raw, h.hexdigest()))
lines.sort()
blob = ("\n".join(lines) + "\n").encode()
print("salt\t%s" % hashlib.sha256(blob).hexdigest())
for line in lines:
    print("artifact\t%s" % line)
PY
)" || { ARTIFACT_ERR="the artifact hashing instrument could not run"; return 1; }
    ARTIFACT_SALT=""
    ARTIFACT_IDENTITY=""
    local kind val
    while IFS="$TAB" read -r kind val; do
        [ -n "$kind" ] || continue
        case "$kind" in
            salt) ARTIFACT_SALT="$val" ;;
            artifact) ARTIFACT_IDENTITY="${ARTIFACT_IDENTITY}${ARTIFACT_IDENTITY:+; }${val}" ;;
            error) ARTIFACT_ERR="$val" ;;
        esac
    done <<<"$manifest"
    [ -z "$ARTIFACT_ERR" ] || return 1
    [ -n "$ARTIFACT_SALT" ] || { ARTIFACT_ERR="--artifact produced no manifest hash"; return 1; }
    return 0
}

# runtime_observe <phase>: EXECUTE the probe and read the live target's own
# report. Sets RT_TARGET / RT_FP / RT_GUARD / RT_RAW; RT_ERR explains a refusal.
# The three fields are what make `runtime` a derived class rather than a label:
# the target identity and the artifact fingerprint are read FROM the target at
# run time (§11.4.226(2), §11.4.289(D)).
runtime_observe() {
    local phase="$1" raw rc=0 line
    RT_TARGET=""; RT_FP=""; RT_GUARD=""; RT_RAW=""; RT_ERR=""
    raw="$(bash -c "${RUNTIME_PROBE} ${phase}" 2>&1)" || rc=$?
    RT_RAW="$raw"
    if [ "$rc" -ne 0 ]; then
        RT_ERR="the runtime probe exited ${rc} for phase ${phase} (want 0): ${RUNTIME_PROBE} ${phase}"
        return 1
    fi
    while IFS= read -r line; do
        case "$line" in
            target=*)      [ -n "$RT_TARGET" ] || RT_TARGET="${line#target=}" ;;
            fingerprint=*) [ -n "$RT_FP" ] || RT_FP="${line#fingerprint=}" ;;
            guard_cmd=*)   [ -n "$RT_GUARD" ] || RT_GUARD="${line#guard_cmd=}" ;;
        esac
    done <<<"$raw"
    local missing=""
    [ -n "$RT_TARGET" ] || missing="${missing} target="
    [ -n "$RT_FP" ]     || missing="${missing} fingerprint="
    [ -n "$RT_GUARD" ]  || missing="${missing} guard_cmd="
    if [ -n "$missing" ]; then
        RT_ERR="the runtime probe printed no${missing} for phase ${phase} — the evidence class is DERIVED from a live target identity plus the artifact fingerprint READ FROM that target, so a probe that reports neither cannot support runtime-class evidence (§11.4.226(2), §11.4.289(D))"
        return 1
    fi
    case "$(printf '%s' "$RT_TARGET" | tr '[:upper:]' '[:lower:]')" in
        none|unknown|null|n/a|tbd|undefined|'-'|'?')
            RT_ERR="the runtime probe reported target='${RT_TARGET}', which is a placeholder, not a live target identity (§11.4.6)"
            return 1
            ;;
    esac
    return 0
}

# ── fingerprint: sha256 over `<logical subject path>\t<sha256 of its bytes>` ─
# `$1` is the file to hash (wherever the artifact physically lives — the tree or
# a sandbox) and `$2` its repo-relative identity, so the SAME function
# fingerprints the pre-fix artifact and the current one and the two are
# comparable: they differ only if the CONTENT differs. `$3` is an optional
# artifact salt: empty for `source` class (byte-identical to the pre-existing
# derivation), the artifact manifest hash for `artifact` class.
# A DIRECTORY subject (CON-252's image directory) is fingerprinted by
# scripts/custody/tree_fingerprint.py — sorted paths + file contents, never
# mtimes — and folded in as `<rel>\ttree:<hex>` instead of `sha256:<hex>`; a
# directory that cannot honestly be fingerprinted (empty, a symlink inside)
# yields NO fingerprint, so the caller refuses rather than recording one.
fingerprint() { # $1 = actual file or directory, $2 = repo-relative subject path, [$3 = salt]
    local kind="sha256" tree_hex=""
    if [ -d "$1" ]; then
        kind="tree"
        tree_hex="$(python3 -I "${HERE}/tree_fingerprint.py" "$1" 2>/dev/null)" || return 1
        [ -n "$tree_hex" ] || return 1
    fi
    python3 -I - "$1" "$2" "${3:-}" "$kind" "$tree_hex" <<'PY'
import hashlib, sys
path, rel, salt, kind, tree_hex = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]
if kind == "tree":
    digest = tree_hex
else:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    digest = h.hexdigest()
prefix = ("artifact:%s\n" % salt) if salt else ""
blob = (prefix + "%s\t%s:%s\n" % (rel, kind, digest)).encode()
print(hashlib.sha256(blob).hexdigest())
PY
}

# ── the verdict signature: what determinism means for a suite's output ──────
# §11.4.50 asks for an IDENTICAL PASS in every iteration. A guard that prints
# the mktemp directory it created (or the evidence path it named) cannot be
# byte-identical across runs, so the compared signal is the VERDICT: the exit
# code plus, for every verdict-bearing line, its verdict token and its case id —
# never the free text after them. Raw-output hashes are still recorded per
# iteration so the claim is auditable.
verdict_signature() { # $1 = exit code, stdin = output
    local rc="$1"
    python3 -I - "$rc" <<'PY'
import hashlib, re, sys
rc = sys.argv[1]
verdicts = ("PASS", "FAIL", "NOT ok", "ok", "XPASS", "KNOWN-FAIL", "BLIND", "SKIP")
pattern = re.compile(r"^(%s)\b(.*)$" % "|".join(re.escape(v) for v in verdicts))
ident = re.compile(r"\[[^\]]{1,60}\]|:?\s*([A-Za-z][A-Za-z0-9_.-]{0,24})")
rows = []
for line in sys.stdin.read().splitlines():
    m = pattern.match(line)
    if not m:
        continue
    rest = ident.search(m.group(2))
    case_id = rest.group(0).strip(": ") if rest else ""
    rows.append("%s %s" % (m.group(1), case_id))
sig = "exit_code=%s\n%s" % (rc, "\n".join(sorted(rows)))
print(hashlib.sha256(sig.encode()).hexdigest())
PY
}

# ── sandbox construction, one case per declared item ────────────────────────
# `$2` selects the artifact: `red` materialises the PRE-fix artifact, `ctl` the
# CURRENT one in the identical layout (the control needle).
prepare() { # $1 item, $2 red|ctl, $3 sandbox dir
    local item="$1" mode="$2" sb="$3"
    case "$item" in
        CON-220)
            # The guard resolves its subject as `$HERE/enumerate_decision_mutants.py`.
            if [ "$mode" = red ]; then
                git -C "$ROOT" show "1c6c4f37^:scripts/validation/enumerate_decision_mutants.py" > "${sb}/enumerate_decision_mutants.py" || return 1
            else
                cp "${ROOT}/scripts/validation/enumerate_decision_mutants.py" "${sb}/enumerate_decision_mutants.py" || return 1
            fi
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/" || return 1
            ;;
        CON-236)
            # The guard resolves `$HERE` as the repository root of the harness.
            mkdir -p "${sb}/tests" "${sb}/scripts/full_suite" "${sb}/scripts/lib" || return 1
            if [ "$mode" = red ]; then
                git -C "$ROOT" show "3eae13fc^:tests/test_run_full_suite_mutations.sh" > "${sb}/tests/test_run_full_suite_mutations.sh" || return 1
            else
                cp "${ROOT}/tests/test_run_full_suite_mutations.sh" "${sb}/tests/test_run_full_suite_mutations.sh" || return 1
            fi
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/tests/" || return 1
            cp "${ROOT}/scripts/run_full_suite.sh" "${sb}/scripts/" || return 1
            cp "${ROOT}/scripts/full_suite/run_full_suite.py" "${sb}/scripts/full_suite/" || return 1
            cp "${ROOT}/scripts/lib/safe_rm.sh" "${ROOT}/scripts/lib/protected_paths.list" "${sb}/scripts/lib/" || return 1
            ;;
        CON-260)
            # The artifact is the catalogued reviewer mutant the item names
            # (DSM-B, R2-F6), applied verbatim to a copy: the guard resolves
            # `$HERE/dispatch_stamp.sh` and pins the item grammar itself.
            mkdir -p "${sb}/scripts/fastcycle/tokens" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/scripts/fastcycle/tokens/" || return 1
            if [ "$mode" = red ]; then
                python3 -I - "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" <<'PY' || return 1
import sys
# The catalogued reviewer mutant, verbatim from the guard's own case M8
# (scripts/fastcycle/tokens/test_dispatch_stamp_class.sh:150-161): the policy
# precedence swapped so the project file wins over FC_DISPATCH_TIER_POLICY.
OLD = ('  if [ -n "${FC_DISPATCH_TIER_POLICY:-}" ]; then\n'
       '    pol="$FC_DISPATCH_TIER_POLICY"\n'
       '  elif [ -n "${CLAUDE_PROJECT_DIR:-}" ] && [ -f "$CLAUDE_PROJECT_DIR/docs/context/dispatch_tier_policy.tsv" ]; then\n'
       '    pol="$CLAUDE_PROJECT_DIR/docs/context/dispatch_tier_policy.tsv"\n'
       '  fi\n')
NEW = ('  if [ -n "${CLAUDE_PROJECT_DIR:-}" ] && [ -f "$CLAUDE_PROJECT_DIR/docs/context/dispatch_tier_policy.tsv" ]; then\n'
       '    pol="$CLAUDE_PROJECT_DIR/docs/context/dispatch_tier_policy.tsv"\n'
       '  elif [ -n "${FC_DISPATCH_TIER_POLICY:-}" ]; then\n'
       '    pol="$FC_DISPATCH_TIER_POLICY"\n'
       '  fi\n')
src = open(sys.argv[1], encoding="utf-8").read()
if src.count(OLD) != 1:
    sys.exit("mutant anchor count %d (want 1): the catalogued mutant no longer applies" % src.count(OLD))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(OLD, NEW, 1))
PY
            else
                cp "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" || return 1
            fi
            ;;
        CON-176)
            # The artifact is the catalogued §1.1 mutant RP3 (manifest excludes
            # the launcher as well as the receipt), applied verbatim to a copy;
            # the guard resolves runner_patches from the real tree.
            mkdir -p "${sb}/$(dirname "${ITEM_SUBJECT[$item]}")" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/guard.sh" || return 1
            if [ "$mode" = red ]; then
                python3 -I - "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" <<'PY2' || return 1
import sys
src = open(sys.argv[1], encoding="utf-8").read()
old = "            if rel == RECEIPT_NAME:"
new = '            if rel in (RECEIPT_NAME, "bin/codegraph"):'
if src.count(old) != 1:
    sys.exit("mutant anchor count %d (want 1): RP3 no longer applies" % src.count(old))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, new, 1))
PY2
            else
                cp "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" || return 1
            fi
            ;;
        CON-647)
            # The artifact is the catalogued §1.1 mutant GM3 (an absent tracker is
            # reported as a pass), applied verbatim to a copy; the guard resolves
            # its repository from $CUSTODY_GUARD_REPO.
            mkdir -p "${sb}/$(dirname "${ITEM_SUBJECT[$item]}")" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/guard.sh" || return 1
            if [ "$mode" = red ]; then
                python3 -I - "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" <<'PY3' || return 1
import sys
# verbatim from scripts/gates/cm_production_readiness_tracker_present_mutation_test.sh: GM3_C1_absence_returns_pass
old = '    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"\n    exit 1\nfi\npass "C1 tracker present at ${RELPATH}"'
new = '    echo "✅ ${GATE}: PASS -- (mutant: an absent tracker is reported as a pass)"\n    exit 0\nfi\npass "C1 tracker present at ${RELPATH}"'
src = open(sys.argv[1], encoding="utf-8").read()
if src.count(old) != 1:
    sys.exit("mutant anchor count %d (want 1): GM3 no longer applies" % src.count(old))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, new, 1))
PY3
            else
                cp "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" || return 1
            fi
            ;;
        CON-009)
            # The artifact is reviewer mutant A of the ATM-1220 r4 review (the
            # stop-signal test mask drops QUIT: 0x4007 -> 0x4003), applied verbatim
            # to a copy; the guard deploys it into a copy of the real fastcycle tree.
            mkdir -p "${sb}/$(dirname "${ITEM_SUBJECT[$item]}")" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/guard.sh" || return 1
            if [ "$mode" = red ]; then
                python3 -I - "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" <<'PY4' || return 1
import sys
src = open(sys.argv[1], encoding="utf-8").read()
old = "if [ $((16#$_fc_blk & 16#4007)) -ne $((16#4007)) ]; then"
new = "if [ $((16#$_fc_blk & 16#4003)) -ne $((16#4003)) ]; then"
if src.count(old) != 1:
    sys.exit("mutant anchor count %d (want 1): reviewer mutant A no longer applies" % src.count(old))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, new, 1))
PY4
            else
                cp "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" || return 1
            fi
            ;;
        CON-443)
            # The artifact is the release-tooling directory: the pre-fix tree of
            # `scripts/release` (no PR-side landing check) against the current one.
            mkdir -p "${sb}/scripts" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/guard.sh" || return 1
            if [ "$mode" = red ]; then
                git -C "$ROOT" archive "695de4d91^" scripts/release 2>/dev/null | tar -x -C "$sb" || return 1
            else
                cp -R "${ROOT}/scripts/release" "${sb}/scripts/release" || return 1
            fi
            ;;
        CON-256)
            # The artifact is the catalogued §1.1 mutant the item names, applied
            # verbatim to a copy: the guard resolves `$HERE/../review/…`.
            mkdir -p "${sb}/scripts/fastcycle/tests" "${sb}/scripts/fastcycle/review" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/scripts/fastcycle/tests/" || return 1
            if [ "$mode" = red ]; then
                python3 -I - "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" <<'PY' || return 1
import sys
# The catalogued mutant, verbatim from
# scripts/fastcycle/tests/test_review_record_gate_authority_mutations.sh:151
#   RVM-B-store-tier-ledger-dropped  '    paths = [records_dir, ledger_path]'  '    paths = [records_dir]'
src = open(sys.argv[1], encoding="utf-8").read()
old = "    paths = [records_dir, ledger_path]"
new = "    paths = [records_dir]"
if src.count(old) != 1:
    sys.exit("mutant anchor count %d (want 1): the catalogued mutant no longer applies" % src.count(old))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, new, 1))
PY
            else
                cp "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" || return 1
            fi
            ;;
        CON-487)
            # The artifact is the RED SUITE whose coverage gap the item names, so
            # the guard needs the three real files the suite grades: the helper it
            # sources and the canonical mutant table it reads the RV4/RV7 mutants
            # out of. All three are copied beside the artifact at their repository
            # paths, so the guard resolves them from `dirname(<artifact>)` exactly
            # as it does in place.
            local subj487="${ITEM_SUBJECT[$item]}"
            mkdir -p "${sb}/$(dirname "$subj487")/lib" || return 1
            if [ "$mode" = red ]; then
                git -C "$ROOT" show "ff5f6e16^:${subj487}" > "${sb}/${subj487}" 2>/dev/null || return 1
            else
                cp "${ROOT}/${subj487}" "${sb}/${subj487}" || return 1
            fi
            cp "${ROOT}/scripts/fastcycle/tests/lib/consumer_section.sh" "$(dirname "${sb}/${subj487}")/lib/" || return 1
            cp "${ROOT}/scripts/fastcycle/tests/test_consumer_section_con092_mutations.sh" "$(dirname "${sb}/${subj487}")/" || return 1
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/guard.sh" || return 1
            ;;
        CON-496)
            # The fix LANDED the declaration file itself (5e7046823 added
            # config/delivery.conf; its parent has none), so there is no pre-fix
            # blob to read. The artifact is the catalogued §1.1 mutant
            # CON496-mode-direct: the declaration with `mode=pr` put back to the
            # §11.4.297(A) default `direct`, i.e. exactly what "not declared"
            # means to every consumer of the file. Applied verbatim to a copy.
            mkdir -p "${sb}/$(dirname "${ITEM_SUBJECT[$item]}")" || return 1
            if [ "$mode" = red ]; then
                python3 -I - "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" <<'PY' || return 1
import sys
src = open(sys.argv[1], encoding="utf-8").read()
old, new = "\nmode=pr\n", "\nmode=direct\n"
if src.count(old) != 1:
    sys.exit("mutant anchor count %d (want 1): the catalogued mutant no longer applies" % src.count(old))
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, new, 1))
PY
            else
                cp "${ROOT}/${ITEM_SUBJECT[$item]}" "${sb}/${ITEM_SUBJECT[$item]}" || return 1
            fi
            cp "${ROOT}/${ITEM_GUARD[$item]}" "${sb}/guard.sh" || return 1
            ;;
        *)
            # GENERIC source/artifact-class sandbox. A declared item needs no
            # bespoke case here when its guard observes nothing but the subject
            # it is handed: the pre-fix blob (RED) or the working-tree bytes
            # (CTL) is materialised at the item's repo-relative path, the guard is
            # dropped beside it, and `sandbox_run` invokes it as
            # `bash guard.sh --artifact <subject>`. The per-item variation is
            # DATA in the three maps above (§11.4.251: one mechanism, never a
            # near-identical case per item). An item declared in none of them
            # still falls through to a refusal.
            local subj="${ITEM_SUBJECT[$item]:-}" guard_rel="${ITEM_GUARD[$item]:-}" rev=""
            [ -n "$subj" ] && [ -n "$guard_rel" ] || return 1
            case "${ITEM_ORIGIN[$item]:-}" in
                prefix_ref:*) rev="${ITEM_ORIGIN[$item]#prefix_ref:}" ;;
                *) return 1 ;;
            esac
            [ -n "$rev" ] || return 1
            mkdir -p "${sb}/$(dirname "$subj")" || return 1
            if [ "$mode" = red ]; then
                git -C "$ROOT" show "${rev}^:${subj}" > "${sb}/${subj}" 2>/dev/null || return 1
            else
                cp "${ROOT}/${subj}" "${sb}/${subj}" || return 1
            fi
            cp "${ROOT}/${guard_rel}" "${sb}/guard.sh" || return 1
            ;;
    esac
}

# the command that RUNS the guard inside a sandbox
sandbox_run() { # $1 item, $2 sandbox
    local item="$1" sb="$2"
    case "$item" in
        CON-220) bash "${sb}/test_enumerate_decision_mutants_r2_regression.sh" 2>&1 ;;
        CON-236) bash "${sb}/tests/test_run_full_suite_mutations_table.sh" 2>&1 ;;
        CON-256) bash "${sb}/scripts/fastcycle/tests/test_review_record_store_tier_all_entries_regression.sh" 2>&1 ;;
        CON-260) bash "${sb}/scripts/fastcycle/tokens/test_dispatch_stamp_class.sh" 2>&1 ;;
        CON-176|CON-647|CON-443|CON-009) CUSTODY_GUARD_REPO="$ROOT" bash "${sb}/guard.sh" --artifact "${sb}/${ITEM_SUBJECT[$item]}" 2>&1 ;;
        CON-487|CON-008|CON-271|CON-399)
            # The guard resolves its own repository (guard_paths.sh, safe_rm) from
            # $CUSTODY_GUARD_REPO: the sandbox holds only the artifact and its
            # fixture inputs, so the resolver is pointed at the real tree and the
            # guard never has to guess one (§11.4.6).
            CUSTODY_GUARD_REPO="$ROOT" bash "${sb}/guard.sh" --artifact "${sb}/${ITEM_SUBJECT[$item]}" 2>&1 ;;
        CON-212)
            # The guard builds its own station from the repository's codegraph
            # support tree (`lib_test.sh`, `fixtures/`, `codegraph_safe.sh`), so
            # it resolves that tree through $CUSTODY_GUARD_REPO rather than
            # guessing one from the sandbox (§11.4.6).
            CUSTODY_GUARD_REPO="$ROOT" bash "${sb}/guard.sh" --artifact "${sb}/${ITEM_SUBJECT[$item]}" 2>&1 ;;
        CON-104)
            # The guard builds its own station from the repository's multitrack
            # tree (the primitives the suite drives), so it resolves that tree
            # through $CUSTODY_GUARD_REPO rather than guessing one from the
            # sandbox (§11.4.6).
            CUSTODY_GUARD_REPO="$ROOT" bash "${sb}/guard.sh" --artifact "${sb}/${ITEM_SUBJECT[$item]}" 2>&1 ;;
        *)
            # The generic sandbox: the guard grades the file it is handed.
            [ -f "${sb}/guard.sh" ] && [ -f "${sb}/${ITEM_SUBJECT[$item]}" ] || return 1
            bash "${sb}/guard.sh" --artifact "${sb}/${ITEM_SUBJECT[$item]}" 2>&1
            ;;
    esac
}

# where the observed subject lives inside a sandbox (for the fingerprint)
sandbox_subject() { # $1 item, $2 sandbox -> prints the path of the subject file
    local item="$1" sb="$2"
    case "$item" in
        CON-220) printf '%s\n' "${sb}/enumerate_decision_mutants.py" ;;
        CON-236) printf '%s\n' "${sb}/tests/test_run_full_suite_mutations.sh" ;;
        CON-256) printf '%s\n' "${sb}/scripts/fastcycle/review/review_record.py" ;;
        CON-260) printf '%s\n' "${sb}/scripts/fastcycle/tokens/dispatch_stamp.sh" ;;
        *)
            [ -f "${sb}/${ITEM_SUBJECT[$item]}" ] || return 1
            printf '%s\n' "${sb}/${ITEM_SUBJECT[$item]}"
            ;;
    esac
}

# ── the three observation phases: ONE contract, two evidence sources ──────
# source/artifact: the guard runs against a mktemp sandbox holding the PRE-fix
# artifact (RED), the CURRENT artifact (CTL) and in its real location (GREEN).
# runtime: the LIVE target is observed by --runtime-probe, which reports the
# target identity, the artifact fingerprint READ FROM THE TARGET and the command
# that runs the guard against it; the harness then executes that command.
# Each phase function sets its outputs on success and PHASE_ERR on failure.
phase_red() { # $1 item -> red_out red_rc red_fp
    local item="$1" sb
    if [ "$DERIVED_CLASS" = runtime ]; then
        if ! runtime_observe red; then PHASE_ERR="$RT_ERR"; return 1; fi
        RT_TARGET_RED="$RT_TARGET"; RT_FP_RED="$RT_FP"; RT_GUARD_RED="$RT_GUARD"; RT_RAW_RED="$RT_RAW"
        red_out="$(bash -c "$RT_GUARD" 2>&1)"; red_rc=$?
        red_fp="runtime:${RT_FP}"
        return 0
    fi
    sb="$(mktemp -d "${TMPDIR:-/tmp}/rcp_red.XXXXXX")" || { PHASE_ERR="could not create the RED sandbox"; return 1; }
    if ! prepare "$item" red "$sb"; then
        safe_rm_rf "${sb:?}" >/dev/null 2>&1
        PHASE_ERR="could not materialise the pre-fix artifact (${ITEM_ORIGIN[$item]})"
        return 1
    fi
    red_out="$(sandbox_run "$item" "$sb")"; red_rc=$?
    red_fp="$(fingerprint "$(sandbox_subject "$item" "$sb")" "${ITEM_SUBJECT[$item]}" "$ARTIFACT_SALT")" || red_fp=""
    safe_rm_rf "${sb:?}" >/dev/null 2>&1
    if [ -z "$red_fp" ]; then PHASE_ERR="could not fingerprint the pre-fix artifact"; return 1; fi
    return 0
}

phase_ctl() { # $1 item -> ctl_out ctl_rc ctl_fp
    local item="$1" sb
    if [ "$DERIVED_CLASS" = runtime ]; then
        if ! runtime_observe ctl; then PHASE_ERR="$RT_ERR"; return 1; fi
        RT_TARGET_CTL="$RT_TARGET"; RT_GUARD_CTL="$RT_GUARD"
        ctl_out="$(bash -c "$RT_GUARD" 2>&1)"; ctl_rc=$?
        ctl_fp="runtime:${RT_FP}"
        return 0
    fi
    sb="$(mktemp -d "${TMPDIR:-/tmp}/rcp_ctl.XXXXXX")" || { PHASE_ERR="could not create the CTL sandbox"; return 1; }
    if ! prepare "$item" ctl "$sb"; then
        safe_rm_rf "${sb:?}" >/dev/null 2>&1
        PHASE_ERR="could not materialise the control sandbox"
        return 1
    fi
    ctl_out="$(sandbox_run "$item" "$sb")"; ctl_rc=$?
    ctl_fp="$(fingerprint "$(sandbox_subject "$item" "$sb")" "${ITEM_SUBJECT[$item]}" "$ARTIFACT_SALT")" || ctl_fp=""
    safe_rm_rf "${sb:?}" >/dev/null 2>&1
    if [ -z "$ctl_fp" ]; then PHASE_ERR="could not fingerprint the control artifact"; return 1; fi
    return 0
}

phase_green() { # $1 item, $2 guard -> green_rcs green_hashes green_sigs green_outs green_fp
    local item="$1" guard="$2" i out rc
    green_rcs=(); green_hashes=(); green_sigs=(); green_outs=()
    if [ "$DERIVED_CLASS" = runtime ]; then
        if ! runtime_observe green; then PHASE_ERR="$RT_ERR"; return 1; fi
        RT_TARGET_GREEN="$RT_TARGET"; RT_FP_GREEN="$RT_FP"; RT_GUARD_GREEN="$RT_GUARD"
        green_fp="runtime:${RT_FP}"
        for i in $(seq 1 "$ITERATIONS"); do
            out="$(bash -c "$RT_GUARD" 2>&1)"; rc=$?
            green_rcs+=("$rc")
            green_hashes+=("$(printf '%s' "$out" | sha256sum | cut -d' ' -f1)")
            green_sigs+=("$(printf '%s' "$out" | verdict_signature "$rc")")
            green_outs+=("$out")
        done
        return 0
    fi
    green_fp="$(fingerprint "${ROOT}/${ITEM_SUBJECT[$item]}" "${ITEM_SUBJECT[$item]}" "$ARTIFACT_SALT")" || green_fp=""
    if [ -z "$green_fp" ]; then PHASE_ERR="could not fingerprint the current artifact"; return 1; fi
    for i in $(seq 1 "$ITERATIONS"); do
        out="$(bash "${ROOT}/${guard}" 2>&1)"; rc=$?
        green_rcs+=("$rc")
        green_hashes+=("$(printf '%s' "$out" | sha256sum | cut -d' ' -f1)")
        green_sigs+=("$(printf '%s' "$out" | verdict_signature "$rc")")
        green_outs+=("$out")
    done
    return 0
}

now_utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }
head_sha() { git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown; }

recorder_sha() { sha256sum "${BASH_SOURCE[0]}" | cut -d' ' -f1; }

# ── derive the evidence class BEFORE any run (§11.4.226(2)) ────────────────
# Observed evidence decides; the flag only declares intent. An unsupported
# declaration is REFUSED — never downgraded to a cheaper class in silence.
case "$DECLARED_CLASS" in
    source|artifact|runtime) ;;
    *) refuse "--evidence-class '${DECLARED_CLASS}' is not in the closed set {source|artifact|runtime} (§11.4.226(1))" ;;
esac
if [ "${#ARTIFACT_PATHS[@]}" -gt 0 ]; then
    observe_artifacts || refuse "${ARTIFACT_ERR:-the --artifact observation failed}; the artifact-class fingerprint requires the real bytes, content-hashed at run time (§11.4.226(2))"
fi
OBSERVED_CLASS="source"
if [ "${#ARTIFACT_PATHS[@]}" -gt 0 ]; then OBSERVED_CLASS="artifact"; fi
if [ -n "$RUNTIME_PROBE" ]; then OBSERVED_CLASS="runtime"; fi
if [ "$(class_rank "$OBSERVED_CLASS")" -lt "$(class_rank "$DECLARED_CLASS")" ]; then
    case "$DECLARED_CLASS" in
        runtime)
            refuse "--evidence-class runtime requires --runtime-probe: the class is DERIVED from a live target identity plus the artifact fingerprint READ FROM that target at run time, never from a label (§11.4.226(2), §11.4.289(D)). Refusing rather than silently recording the cheaper '${OBSERVED_CLASS}' class, because a silent downgrade hides the gap."
            ;;
        artifact)
            refuse "--evidence-class artifact requires --artifact <path>: the class is DERIVED from the content hash of a real built artifact OPENED at run time, never from a label (§11.4.226(2)). Refusing rather than silently recording the cheaper '${OBSERVED_CLASS}' class."
            ;;
    esac
fi
DERIVED_CLASS="$OBSERVED_CLASS"
DERIVE_WHY="declared=${DECLARED_CLASS} observed="
case "$DERIVED_CLASS" in
    runtime) DERIVE_WHY="${DERIVE_WHY}live-target-identity+on-target-artifact-fingerprint (--runtime-probe executed by the harness)" ;;
    artifact) DERIVE_WHY="${DERIVE_WHY}built-artifact-content-hash+sandbox-subject (--artifact opened and hashed at run time)" ;;
    *) DERIVE_WHY="${DERIVE_WHY}working-tree-only (no live target and no built artifact observed)" ;;
esac
DERIVE_WHY="${DERIVE_WHY} stored=${DERIVED_CLASS}"

fail=0
written=0
results=()

for item in "${selected[@]}"; do
    guard="${ITEM_GUARD[$item]}"
    subject="${ITEM_SUBJECT[$item]}"
    origin="${ITEM_ORIGIN[$item]}"
    guard_id="CG-${item}-1"

    # L3 precondition: the registered guard must exist and be executable.
    if [ ! -x "${ROOT}/${guard}" ]; then
        echo "PAIR: ${item} FAIL guard is not an executable file: ${guard} (§11.4.146(D3) L3)"
        fail=$((fail + 1)); results+=("${item}:FAIL-L3")
        continue
    fi

    # A runtime-only item cannot honestly be recorded below its own floor: its
    # defect exists only when a real signal / a real execution outcome reaches a
    # real process, so a source or artifact run would record evidence that does
    # not reach the defect at all (§11.4.226(1), §11.4.289). Refuse with the
    # reason instead of failing later on a sandbox it cannot build.
    if [ -n "${ITEM_RUNTIME_ONLY[$item]:-}" ] && [ "$DERIVED_CLASS" != runtime ]; then
        echo "PAIR: ${item} FAIL REFUSED: this item is runtime-only (a Bug whose defect needs a live target) and this run observed the '${DERIVED_CLASS}' class; pass --evidence-class runtime with --runtime-probe (§11.4.226(1))"
        fail=$((fail + 1)); results+=("${item}:REFUSED-CLASS")
        continue
    fi

    # ── RED: the pre-fix artifact ──────────────────────────────────────────
    PHASE_ERR=""
    if ! phase_red "$item"; then
        echo "PAIR: ${item} FAIL ${PHASE_ERR}"
        fail=$((fail + 1)); results+=("${item}:FAIL-RED")
        continue
    fi

    # ── CTL: the same observation, the CURRENT artifact (control needle) ──
    if ! phase_ctl "$item"; then
        echo "PAIR: ${item} FAIL ${PHASE_ERR}"
        fail=$((fail + 1)); results+=("${item}:FAIL-CTL")
        continue
    fi

    # ── GREEN: the fixed artifact, N times ────────────────────────────────
    if ! phase_green "$item" "$guard"; then
        echo "PAIR: ${item} FAIL ${PHASE_ERR}"
        fail=$((fail + 1)); results+=("${item}:FAIL-GREEN")
        continue
    fi

    # ── the write-time refusals ────────────────────────────────────────────
    problem=""
    [ "$red_rc" -ne 0 ]            || problem="RED exited 0 (the guard does not fail on the pre-fix artifact)"
    [ -z "$problem" ] && { [ "$ctl_rc" -eq 0 ] || problem="CTL exited ${ctl_rc} (the control fails on the CURRENT artifact: the RED is an artefact of the observation, not the artifact's)"
    }
    # §11.4.226(2): in runtime class the control must observe the SAME live target
    # the GREEN observed, or it is not a needle for that GREEN.
    [ -z "$problem" ] && [ "$DERIVED_CLASS" = runtime ] && { [ "$RT_TARGET_CTL" = "$RT_TARGET_GREEN" ] || problem="the control needle observed live target '${RT_TARGET_CTL}' but the GREEN observed '${RT_TARGET_GREEN}': the needle does not cover the target the GREEN stands on"
    }
    [ -z "$problem" ] && { [ "$ctl_fp" = "$green_fp" ] || problem="CTL fingerprint ${ctl_fp} != GREEN fingerprint ${green_fp} (the control does not run the artifact the GREEN runs)"
    }
    # The distinct-fingerprint rule (§11.4.115(F)(2)), with the class-aware
    # reading: in runtime class both fingerprints were READ FROM the target, so
    # equality means the fixed build was never DEPLOYED on it.
    if [ -z "$problem" ]; then
        if [ "$DERIVED_CLASS" = runtime ]; then
            [ "$RT_FP_RED" != "$RT_FP_GREEN" ] || problem="the live target reported the SAME artifact fingerprint for RED and GREEN (${RT_FP_RED}): the fixed build was never deployed on it (§11.4.115(F)(2))"
        else
            [ "$red_fp" != "$green_fp" ] || problem="RED and GREEN fingerprints are identical (${red_fp}): the fix was never in the artifact (§11.4.115(F)(2))"
        fi
    fi
    if [ -z "$problem" ]; then
        for i in "${green_rcs[@]}"; do
            [ "$i" -eq 0 ] || { problem="GREEN iteration exited ${i} (want 0)"; break; }
        done
    fi
    if [ -z "$problem" ]; then
        for s in "${green_sigs[@]}"; do
            [ "$s" = "${green_sigs[0]}" ] || { problem="GREEN verdict signature differs between iterations (not deterministic, §11.4.50)"; break; }
        done
    fi
    [ -z "$problem" ] && { [ -n "$green_fp" ] || problem="could not fingerprint the current artifact"; }

    # The audit-only working-tree fingerprint of a runtime-class subject: computed
    # HERE (also under --check) so a subject that cannot honestly be fingerprinted
    # (an empty or symlinked directory) REFUSES the pair instead of leaving an
    # empty audit field in the evidence file.
    swt_fp=""
    if [ -z "$problem" ] && [ "$DERIVED_CLASS" = runtime ]; then
        swt_fp="$(fingerprint "${ROOT}/${ITEM_SUBJECT[$item]}" "${ITEM_SUBJECT[$item]}" "")" \
            || problem="could not fingerprint the working-tree subject ${ITEM_SUBJECT[$item]} (an empty directory, a symlink or an unreadable entry inside it)"
    fi

    if [ -n "$problem" ]; then
        echo "PAIR: ${item} FAIL ${problem}"
        fail=$((fail + 1)); results+=("${item}:FAIL")
        continue
    fi

    at="$(now_utc)"
    head="$(head_sha)"
    rec="$(recorder_sha)"
    # `evidence_dir` may be absolute (a consumer pointing outside the tree, or a
    # test fixture) or relative to the repository root; either way the value
    # stored in the DB is the one the sweep will resolve.
    case "$EVID_REL" in
        /*) evid_dir="${EVID_REL}/${item}" ;;
        *)  evid_dir="${ROOT}/${EVID_REL}/${item}" ;;
    esac
    red_rel="${EVID_REL}/${item}/red.txt"
    green_rel="${EVID_REL}/${item}/green.txt"

    if [ "$CHECK_ONLY" -eq 1 ]; then
        echo "PAIR: ${item} OK class=${DERIVED_CLASS} red_rc=${red_rc} ctl_rc=${ctl_rc} green_rc=${green_rcs[0]}x${ITERATIONS} red_fp=${red_fp:0:16} green_fp=${green_fp:0:16}${swt_fp:+ subject_fp=${swt_fp}} (check only, nothing written)"
        results+=("${item}:CHECK-OK")
        continue
    fi

    mkdir -p "$evid_dir" || { echo "VERDICT: FAIL"; exit 2; }

    # The class the record NAMES and the class the store HOLDS are the same
    # derived value; the derivation itself is written into both files so the
    # claim is auditable rather than asserted (§11.4.226(2), §11.4.273).
    if [ "$DERIVED_CLASS" = runtime ]; then
        red_target_identity="live:${RT_TARGET_RED} (identity read at run time by: ${RUNTIME_PROBE} red)"
        green_target_identity="live:${RT_TARGET_GREEN} (identity read at run time by: ${RUNTIME_PROBE} green)"
        red_command="${RT_GUARD_RED} (the command the live RED observation returned)"
        green_command="${RT_GUARD_GREEN} (the command the live GREEN observation returned)"
    elif [ "$DERIVED_CLASS" = artifact ]; then
        red_target_identity="${origin}; artifact ${ARTIFACT_IDENTITY}"
        green_target_identity="git:${head} + clean working tree; artifact ${ARTIFACT_IDENTITY}"
        red_command="guard executed against the PRE-fix subject (prepare mode \"red\") in a mktemp sandbox, salted with the artifact manifest"
        green_command="bash ${guard} (salted with the artifact manifest)"
    else
        red_target_identity="${origin} (read from git/the catalogued mutant at run time; source-class artefact, §11.4.226(2))"
        green_target_identity="git:${head} + clean working tree of the subject (source-class artefact, §11.4.226(2))"
        red_command="guard executed against the PRE-fix artifact (prepare mode \"red\") in a mktemp sandbox"
        green_command="bash ${guard}"
    fi

    cat > "${evid_dir}/red.txt" <<EOF
# §11.4.115(F) RED verdict — harness-written, never hand-authored.
# Written by: scripts/custody/record_custody_pairs.sh (sha256 ${rec})
item_id:               ${item}
guard_id:              ${guard_id}
guard_path:            ${guard}
polarity:              RED
exit_code:             ${red_rc}
artifact_fingerprint:  ${red_fp}
subject:               ${subject}
pre-fix origin:        ${origin}
target_identity:       ${red_target_identity}
iterations:            1
evidence_class:        ${DERIVED_CLASS}
evidence_class_derivation: ${DERIVE_WHY}
precondition_provenance: observed
written_by:            harness
at:                    ${at}
repo_head:             ${head}
command:               ${red_command}
EOF
    if [ "$DERIVED_CLASS" = runtime ]; then
        cat >> "${evid_dir}/red.txt" <<EOF
target_fingerprint:    runtime:${RT_FP_RED}
runtime_probe:         ${RUNTIME_PROBE}
runtime_probe_phase:   red
guard_invocation:      ${RT_GUARD_RED}
## audit only: the working-tree hash of the subject. It is NOT the recorded
## fingerprint in runtime class — that one was read from the target above.
subject_working_tree_fingerprint: ${swt_fp}
## probe output (verbatim, phase red)
${RT_RAW_RED}
EOF
    elif [ "$DERIVED_CLASS" = artifact ]; then
        cat >> "${evid_dir}/red.txt" <<EOF
artifact_identity:     ${ARTIFACT_IDENTITY}
artifact_manifest_salt: ${ARTIFACT_SALT}
EOF
    fi
    cat >> "${evid_dir}/red.txt" <<EOF

## control needle (§11.4.201(7)(b)): the SAME guard, the SAME observation shape,
## against the CURRENT artifact — it must pass, proving the RED failure comes
## from the artifact and not from the environment.
ctl_exit_code:         ${ctl_rc}
ctl_fingerprint:       ${ctl_fp}
ctl_equals_green_fp:   yes
EOF
    if [ "$DERIVED_CLASS" = runtime ]; then
        printf 'ctl_target_identity:   live:%s (the same target the GREEN stood on)\nctl_guard_invocation:  %s\n' "$RT_TARGET_CTL" "$RT_GUARD_CTL" >> "${evid_dir}/red.txt"
    fi
    printf '\n## RED output\n%s\n\n## control output\n%s\n' "$red_out" "$ctl_out" >> "${evid_dir}/red.txt"
    if [ ! -s "${evid_dir}/red.txt" ]; then
        echo "PAIR: ${item} FAIL could not write ${red_rel}"
        fail=$((fail + 1)); results+=("${item}:FAIL-EVIDENCE"); continue
    fi

    {
        cat <<EOF
# §11.4.115(F) GREEN verdict — harness-written, never hand-authored.
# Written by: scripts/custody/record_custody_pairs.sh (sha256 ${rec})
item_id:               ${item}
guard_id:              ${guard_id}
guard_path:            ${guard}
polarity:              GREEN
exit_code:             ${green_rcs[0]}
artifact_fingerprint:  ${green_fp}
subject:               ${subject}
target_identity:       ${green_target_identity}
iterations:            ${ITERATIONS}
evidence_class:        ${DERIVED_CLASS}
evidence_class_derivation: ${DERIVE_WHY}
precondition_provenance: observed
written_by:            harness
at:                    ${at}
repo_head:             ${head}
command:               ${green_command}
EOF
        if [ "$DERIVED_CLASS" = runtime ]; then
            cat <<EOF
target_fingerprint:    runtime:${RT_FP_GREEN}
runtime_probe:         ${RUNTIME_PROBE}
runtime_probe_phase:   green
guard_invocation:      ${RT_GUARD_GREEN}
redeployed_from:       runtime:${RT_FP_RED} (the fingerprint the live target reported for the RED)
EOF
        elif [ "$DERIVED_CLASS" = artifact ]; then
            cat <<EOF
artifact_identity:     ${ARTIFACT_IDENTITY}
artifact_manifest_salt: ${ARTIFACT_SALT}
EOF
        fi
        cat <<EOF

## iteration records (§11.4.50: N runs with an IDENTICAL verdict, never one
## sample). \`verdict_signature\` hashes the exit code plus every verdict-bearing
## line; \`output_sha256\` is the raw output and may differ between iterations
## when the guard prints the mktemp directory it created.
verdict_signature:     ${green_sigs[0]}
EOF
        for i in "${!green_rcs[@]}"; do
            printf 'iteration_%d: exit_code=%s verdict_signature=%s output_sha256=%s\n' \
                "$((i + 1))" "${green_rcs[$i]}" "${green_sigs[$i]}" "${green_hashes[$i]}"
        done
        printf '\n## GREEN output (iteration 1)\n%s\n' "${green_outs[0]}"
    } > "${evid_dir}/green.txt"
    if [ ! -s "${evid_dir}/green.txt" ]; then
        echo "PAIR: ${item} FAIL could not write ${green_rel}"
        fail=$((fail + 1)); results+=("${item}:FAIL-EVIDENCE"); continue
    fi

    # ── the store rows (idempotent: replace this item's own chain) ─────────
    # The stored `evidence_class` is the DERIVED value, never the declared one,
    # and `target_identity` records what the class was derived FROM.
    if ! python3 -I - "$ROOT" "$CUSTODY_DB" "$guard_id" "$item" "$guard" "$DERIVED_CLASS" \
            "$red_rc" "$red_fp" "$red_rel" "$green_fp" "$green_rel" "$ITERATIONS" \
            "$red_target_identity" "$green_target_identity" <<'PY'
import sqlite3, sys
# `root` is the repository the evidence paths are relative to; it is passed
# explicitly because the module-level loop that used to define it does not
# exist in this heredoc (the NameError that made every store write fail).
(root, db, guard_id, item_id, guard_path, evidence_class,
 red_rc, red_fp, red_rel, green_fp, green_rel, iters,
 red_target, green_target) = sys.argv[1:15]
conn = sqlite3.connect(db)
try:
    conn.execute("DELETE FROM verdicts WHERE guard_id = ?", (guard_id,))
    conn.execute("DELETE FROM guard_registry WHERE guard_id = ?", (guard_id,))
    conn.execute(
        "INSERT INTO guard_registry (guard_id, item_id, guard_path, feature_class, registered_by)"
        " VALUES (?,?,?,?,?)",
        (guard_id, item_id, guard_path, evidence_class,
         "scripts/custody/record_custody_pairs.sh"),
    )
    # ── §11.4.268 EVIDENCE BINDING (added 2026-12-07) ─────────────────────────
    #
    # ROOT CAUSE this closes: `written_by` is a STRING the schema requires to be
    # the literal 'harness'. It is not a proof — any forger writing the same SQL
    # passes identically. Measured: 18 forgeries were accepted before hardening,
    # and a consistent hand-forgery still passed.
    #
    # We cannot turn a self-run recorder into a trusted third party. What we CAN
    # do is bind each verdict to the EVIDENCE BYTES it rests on, so that editing
    # the evidence after the fact is detected rather than invisible. The recorder
    # hashes the evidence file it is about to cite, AT WRITE TIME, and stores the
    # digest alongside the row; the sweep re-hashes and compares.
    #
    # HONEST BOUNDARY (§11.4.6): this makes POST-RECORDING tampering detectable.
    # It does NOT make a forged pair impossible — a forger who runs this recorder
    # on a hand-written file still produces a self-consistent digest. Closing
    # THAT needs a key the recorder does not hold, which is a separate item.
    def _evidence_sha256(rel_path):
        """sha256 of the evidence bytes this verdict cites, or '' when the
        evidence file cannot be read (an unreadable citation must not be
        silently treated as bound)."""
        try:
            import hashlib as _h, os as _o
            p = rel_path if _o.path.isabs(rel_path) else _o.path.join(root, rel_path)
            with open(p, "rb") as fh:
                return _h.sha256(fh.read()).hexdigest()
        except OSError:
            return ""

    conn.execute(
        "INSERT INTO verdicts (guard_id, item_id, polarity, exit_code, artifact_fingerprint,"
        " evidence_class, evidence_path, iterations, precondition_provenance, target_identity,"
        " evidence_sha256)"
        " VALUES (?,?,?,?,?,?,?,?,?,?,?)",
        (guard_id, item_id, "RED", int(red_rc), red_fp, evidence_class, red_rel, 1,
         "observed", red_target, _evidence_sha256(red_rel)),
    )
    conn.execute(
        "INSERT INTO verdicts (guard_id, item_id, polarity, exit_code, artifact_fingerprint,"
        " evidence_class, evidence_path, iterations, precondition_provenance, target_identity,"
        " evidence_sha256)"
        " VALUES (?,?,?,?,?,?,?,?,?,?,?)",
        (guard_id, item_id, "GREEN", 0, green_fp, evidence_class, green_rel, int(iters),
         "observed", green_target, _evidence_sha256(green_rel)),
    )
    conn.commit()
    pair = conn.execute(
        "SELECT * FROM v_custody_verdict_pair WHERE guard_id = ?", (guard_id,)
    ).fetchall()
    if len(pair) != 1:
        sys.exit("the written rows do not form exactly one valid pair (rows=%d)" % len(pair))
finally:
    conn.close()
PY
    then
        echo "PAIR: ${item} FAIL the store write did not land a valid pair"
        fail=$((fail + 1)); results+=("${item}:FAIL-STORE")
        continue
    fi

    written=$((written + 1))
    echo "PAIR: ${item} OK class=${DERIVED_CLASS} red_rc=${red_rc} (exit!=0) ctl_rc=${ctl_rc} green_rc=${green_rcs[0]}x${ITERATIONS} red_fp=${red_fp:0:16} green_fp=${green_fp:0:16}"
    results+=("${item}:OK")
done

if [ "$fail" -ne 0 ]; then
    echo "VERDICT: FAIL ${fail} of ${#selected[@]} item(s) did not produce a genuine pair (written: ${written})"
    exit 1
fi
if [ "$CHECK_ONLY" -eq 1 ]; then
    echo "VERDICT: PASS ${#selected[@]} item(s) observed with genuine polarity (nothing written, --check)"
else
    echo "VERDICT: PASS ${written} item(s) now hold a complete custody chain"
fi
exit 0
