# v74 P4 #3 — Danger-Zone Sites: Triage and Remediation

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:53:14Z |
| Status | active |

## Table of contents

- [1. What changed in the instrument, and why the number moved](#1-what-changed-in-the-instrument-and-why-the-number-moved)
- [2. The triage rule — what is actually dangerous](#2-the-triage-rule-what-is-actually-dangerous)
- [3. Fixed — the 40 dangerous sites](#3-fixed-the-40-dangerous-sites)
- [4. Documented allowlist — the 170 benign-by-construction sites](#4-documented-allowlist-the-170-benign-by-construction-sites)
  - [4.1 Per-site table](#41-per-site-table)
- [5. Validation](#5-validation)
- [6. Residual risk and what remains owed](#6-residual-risk-and-what-remains-owed)

Phase: P4 remediation of the `danger_zone` finding class reported by
`scripts/audit/zero_findings_sweep.sh`.

Authoritative rules: §11.4.287 (destructive-path safeguard — the forensic anchor is the
`rm -rf "$HOME"` incident of 2026-10-23), §11.4.261 (zero shortcomings), §11.4.302 (every
spotted issue is fixed), §11.4.201 (a guard must assert the real condition; a
false-positive refusal is a FAIL-bluff exactly as a false-negative pass is a PASS-bluff),
§11.4.199 (reproduce first — do not hand-roll an approximation of the existing sequence).

## 1. What changed in the instrument, and why the number moved

The sweep's class-4 detector previously **skipped a whole file** as soon as it carried any
guard, and accepted a bare `mktemp` call as one — so one unrelated `mktemp` exempted every
unguarded recursive delete in that file. Measured in the detector's own source comment:
673/801 shell files (84 %) exempted and 97 real sites suppressed. The coordinator replaced
it with a **per-site** test (commit `ee17deea`, `fix(audit): make the danger-zone detector
per-SITE — it was blind to 84% of the corpus`): each finding's own line is judged, and only
`safe_rm_rf` or `${VAR:?}` on that line is accepted as a guard.

The immediately-revealed backlog was **210 `danger_zone` findings**, split by top-level
directory as measured in this session — not taken on report: **181 under `scripts/`,
28 under `tests/`, 1 under `docs/qa`**. (The coordinator's brief quoted 102 production /
107 test / 1 docs; that split does not reproduce against the file paths in the ledger
under any definition I tried — by directory it is 181/28/1, and by “`scripts/` minus
`test_*` and `/tests/`” it is 81 production / 128 test / 1 docs. The by-directory figures
above are the ones this report stands behind.)

Reproduced first-hand. The **baseline** run was against `HEAD = ee17deea`; the
**after** run happened after a parallel track had already committed this session's edits
together with its own work, so the corpus *totals* are not comparable across the two runs
(other classes moved independently). The `danger_zone` figures are comparable because the
210-row input set is fixed by file path and line:

| run | command | danger_zone |
| --- | --- | --- |
| baseline (at `ee17deea`) | `bash scripts/audit/zero_findings_sweep.sh` | **210** (corpus total 1952) |
| after remediation | `bash scripts/audit/zero_findings_sweep.sh` | **170** (of the 210-site baseline set; a 171st live row was added afterwards by a concurrent track — see §4.1) |
| instrument self-check | `bash scripts/audit/zero_findings_sweep.sh --selftest` | `golden-good=OK golden-bad=OK negative-control=OK (bad_findings=10, classes_detected=10/10)` |

## 2. The triage rule — what is actually dangerous

This is the load-bearing distinction, applied mechanically to all 210 sites by parsing each
`rm` invocation's **target words** (quote-aware, `trap '…' SIG` recursed into, trailing
comments and redirections excluded):

* **DANGEROUS — a variable followed by literal path text.** `rm -rf "$X/sub"`,
  `rm -rf "$X"/*`, `rm -rf "$X"/.git`, `rm -rf "$(dirname "$h")"`. If `X` is empty or unset
  the word degenerates to an **absolute top-level path** (`/sub`, `/*`, `/.git`) and the
  delete escapes the sandbox entirely. `$(dirname "")` returns `.`, i.e. the current
  directory tree. **This is the §11.4.287 incident shape.**
* **DANGEROUS — a variable that *is* a home/root/ancestor.** `rm -rf "$HOME"`,
  `rm -rf "$REPO_ROOT/"`. Empty is a no-op, but a non-empty wrong value is unbounded.
* **BENIGN-BY-CONSTRUCTION — the target is exactly one bare variable**, with no literal
  text and no glob appended. If it is empty the command degenerates to `rm -rf ""`, which
  GNU and BSD `rm` **refuse** (`cannot remove '': No such file or directory`, exit 1) and
  nothing is deleted. The blast radius is nil regardless of the variable's value origin,
  because the word cannot become absolute.

Nothing else was used as a discriminator. In particular a variable's *origin* (`mktemp`
vs. assignment vs. loop index) is **not** the test: a `mktemp` variable is the *subject* of
the original incident, so “it came from mktemp” was explicitly **rejected** as a
classification criterion. The test is the shape of the shell word after `rm`.

Applying it: **40 dangerous, 170 benign-by-construction.** The 2 sites whose *whole* target
is `$HOME` are both destructive-payload carriers (a guard's own test corpus) and are
documented in §4 rather than edited.

## 3. Fixed — the 40 dangerous sites

Every fix is the §11.4.287(C)(1) mandated form, applied **only** to the delete target's
variables: `"$VAR"` → `"${VAR:?}"`. One line changed per file; nothing else touched.
53 variables guarded across 40 files.

`${VAR:?}` is behaviourally identical to `$VAR` whenever the variable is set (its only
effect is on the empty/unset path, which is precisely the case being refused), so no
success-path semantics change.

Three of the 40 originally failed the sweep's own guard regex, because that regex matches a
**named** variable only (`\$\{[A-Za-z_][A-Za-z0-9_]*:\?`) and `${1:?}` is a positional
parameter. Those three `copy_tree()` helpers were rewritten on the same line to bind a named
local — `local d="${1:?}"` — and to guard the delete with `"${d:?}"/…`, which is both
detector-visible and clearer. `scripts/codegraph/tests/test_codegraph_mcp_mutations.sh`
still reports `mutants=7 killed=7 survivors=0` after that change.

| # | site | guarded variable(s) | new delete target |
| --- | --- | --- | --- |
| 1 | `docs/qa/engine_idgrammar_2026_11_17/r6/mutants/mutrun.sh:12` | `W` | `cp -r "$REPO/scripts/workable-items/." "$W/" && rm -rf "${W:?}/bin"` |
| 2 | `scripts/codegraph/tests/test_codegraph_mcp_mutations.sh:18` | `1`, `1` | `copy_tree() { mkdir -p "$1"; ( cd "$CG_DIR" && cp -a codegraph_mcp.sh fk_index_patch.py runner_patches tests codegraph_mcp_probe.py "$1"/ ); rm -rf "$` |
| 3 | `scripts/codegraph/tests/test_codegraph_mcp_preflight_mutations.sh:18` | `1`, `1`, `1` | `copy_tree() { mkdir -p "$1"; ( cd "$CG_DIR" && cp -a codegraph_mcp_preflight.sh codegraph_launch_class.py codegraph_mcp.sh fk_index_patch.py runner_pa` |
| 4 | `scripts/codegraph/tests/test_mcp_readonly_mutations.sh:22` | `1`, `1` | `copy_tree() { mkdir -p "$1"; ( cd "$CG_DIR" && cp -a fk_index_patch.py runner_patches tests codegraph_mcp_probe.py "$1"/ ); rm -rf "${1:?}"/runner_pat` |
| 5 | `scripts/codegraph/tests/test_resolve1.sh:64` | `fx` | `rm -rf "${fx:?}/.codegraph"` |
| 6 | `scripts/codegraph/tests/test_resolve2.sh:49` | `FX` | `rm -rf "${FX:?}/.codegraph"` |
| 7 | `scripts/codegraph/tests/test_unit_safe.sh:120` | `HERM_DIR` | `cp -r "$CG_DIR"/. "$HERM_DIR/tool/"; rm -rf "${HERM_DIR:?}/tool/__pycache__"` |
| 8 | `scripts/fastcycle/tests/test_baseline_replay_worktree_cleanup.sh:80` | `WORK` | `rm -rf "${WORK:?}/needle_wt" 2>/dev/null` |
| 9 | `scripts/fastcycle/tests/test_canon_root_rename_con097_mutations.sh:10` | `here`, `tmp` | `trap 'rm -f "${here:?}/.con097_mut_$$.sh"; rm -rf "${tmp:?}"' EXIT` |
| 10 | `scripts/fastcycle/tests/test_capture_fc_timer_triplet.sh:279` | `TMP` | `rm -rf "${TMP:?}/race"; mkdir -p "$TMP/race"` |
| 11 | `scripts/fastcycle/tests/test_host_attribute_red.sh:170` | `REPO_ROOT`, `EMPTY_ROOT_REL`, `REPO_ROOT`, `NEEDLE_DIR_REL` | `rm -rf "${REPO_ROOT:?}/${EMPTY_ROOT_REL:?}" "${REPO_ROOT:?}/${NEEDLE_DIR_REL:?}"` |
| 12 | `scripts/fastcycle/tests/test_repo_verify_red.sh:298` | `U` | `rm -rf "${U:?}/parent/subA"` |
| 13 | `scripts/gates/cm_anchor_detects_tail_truncation_mutation_test.sh:188` | `tmp` | `rm -rf "${tmp:?}/engine" && cp -a "${tmp}/pristine" "${tmp}/engine" \|\| refuse "M1 could not be restored"` |
| 14 | `scripts/gates/cm_anchor_record_complete_mutation_test.sh:202` | `tmp` | `rm -rf "${tmp:?}/engine" && cp -a "${tmp}/pristine" "${tmp}/engine" \|\| refuse "M1 could not be restored"` |
| 15 | `scripts/gates/cm_core_scripts_project_literal_free_mutation_test.sh:284` | `T`, `i` | `rm -rf "${T:?}/m${i:?}"; copy_set "$T/m$i"` |
| 16 | `scripts/gates/cm_gate_ledger_ratchet_mutation_test.sh:292` | `scratch` | `rm -rf "${scratch:?}/docs/amendment-log"` |
| 17 | `scripts/gates/cm_gitlink_on_remote_mutation_test.sh:61` | `P`, `P` | `P="$TMP/p2"; build "$P"; "${G[@]}" -C "$P" submodule deinit -q -f submodules/a >/dev/null 2>&1; rm -rf "${P:?}/submodules/a" "${P:?}/.git/modules"` |
| 18 | `scripts/gates/cm_issue_sync_template_default_off_mutation_test.sh:11` | `W` | `fresh() { rm -rf "${W:?}/r"; mkdir -p "$W/r/templates" "$W/r/scripts" "$W/r/config"; cp "$SRC/templates/workable-items-sync.yaml.template" "$W/r/templ` |
| 19 | `scripts/gates/cm_issue_sync_verifier_proof_mutation_test.sh:8` | `W` | `fresh() { rm -rf "${W:?}/r"; mkdir -p "$W/r/scripts/gates" "$W/r/config"; cp -r "$SRC/config/forge" "$W/r/config/"; cp -r "$SRC/scripts/issue_sync" "$` |
| 20 | `scripts/gates/cm_issues_sync_pipeline_proof_mutation_test.sh:9` | `W` | `fresh() { rm -rf "${W:?}/r"; mkdir -p "$W/r/scripts/gates" "$W/r/config" "$W/r/templates"; cp -r "$SRC/config/forge" "$W/r/config/"; cp -r "$SRC/templ` |
| 21 | `scripts/gates/cm_mutation_score_on_diff_mutation_test.sh:57` | `WD` | `rm -rf "${WD:?}/g"` |
| 22 | `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh:413` | `F`, `F` | `rm -rf "${F:?}/g" "${F:?}/root"; mkdir -p "$F/g" "$F/root/seams"` |
| 23 | `scripts/gates/cm_wizard_ui_block_consistent_mutation_test.sh:29` | `work` | `rm -rf -- "${work:?}/r"; mkdir -p "$work/r/scripts/lib" "$work/r/scripts/gates"` |
| 24 | `scripts/gates/lib/gate_mutation_harness.sh:74` | `GM_TMP` | `rm -rf "${GM_TMP:?}/gates"` |
| 25 | `scripts/label-sync/mcp/prove_mcp_mutations.sh:41` | `S` | `cp -a "$MOD" "$S/mod" && rm -rf "${S:?}/mod/.git"` |
| 26 | `scripts/label-sync/prove_adapter_mutations.sh:40` | `S` | `rm -rf "${S:?}/scripts/label-sync/.git"` |
| 27 | `scripts/lib/safe_rm.sh:271` | `phys` | `command rm -rf -- "${phys:?}" \|\| return $?` |
| 28 | `scripts/multitrack/test_gen_agent_label_defs.sh:121` | `W` | `rm -rf "${W:?}/neverwritten"; run --track 1 --branch main --out-dir "$W/neverwritten" --check >/dev/null` |
| 29 | `scripts/multitrack/test_install_agent_label_defs.sh:124` | `W` | `rm -rf "${W:?}/p2"; mkproj "$W/p2"; P="$W/p2"; check "I06a dry-run exit 0" 0 "$(run --dry-run)"` |
| 30 | `scripts/sonarqube/tests/test_registry_login_mutation_test.sh:34` | `W` | `rm -rf "${W:?}/wm"; cp -r "${W}/sqcopy" "${W}/wm"` |
| 31 | `tests/decisions/test_round10.sh:252` | `OUT` | `rm -rf "${OUT:?}/sub/proj/.constitution"; sed -i '$d' "$OUT/sub/proj/CLAUDE.md" 2>/dev/null; printf '# O\n' >"$OUT/sub/proj/CLAUDE.md"` |
| 32 | `tests/extensions/test_agent_extension_surface.sh:79` | `SB`, `D` | `rm -rf "${SB:?}/home" "${D:?}"` |
| 33 | `tests/extensions/test_guard_hooks_registration_mutation.sh:102` | `t` | `rm -rf "${t:?}/skills"` |
| 34 | `tests/gates/test_oracle_ratchet_and_consumer_skips.sh:565` | `sb` | `mkdir -p "$sb/od_hd/styles" "$sb/od_hd/scripts/gates"; printf '.a{color:#112233}\n' > "$sb/od_hd/styles/s.css"; printf '### §11.4.1 — x\n' > "$sb/od_h` |
| 35 | `tests/jev/test_hosted_key_discovery.sh:79` | `JEV_STATE_DIR`, `JEV_CONFIG_DIR` | `rm -rf "${JEV_STATE_DIR:?}"/* "${JEV_CONFIG_DIR:?}"/env; export JEV_BASE_URL=https://127.0.0.1:8095; JEV_NOW_EPOCH="$(date +%s)" run_bs k7 --enforce; ` |
| 36 | `tests/jev/test_jev_status_light.sh:84` | `HOME` | `rm -rf "${HOME:?}"/.claude-prov-x*` |
| 37 | `tests/jev/test_post_update_hook_trigger.sh:24` | `h` | `cleanup() { for h in "${HOSTS[@]:-}"; do [ -n "$h" ] && rm -rf "$(dirname "${h:?}")"; done; }` |
| 38 | `tests/jev/test_s3_bootstrap_honesty.sh:302` | `h` | `for h in "${HOSTS[@]}"; do rm -rf "$(dirname "${h:?}")"; done` |
| 39 | `tests/pr/test_pr_recovery.sh:115` | `PT_JOURNAL_DIR` | `rm -rf "${PT_JOURNAL_DIR:?}/.locks"` |
| 40 | `tests/testing/test_sync_governance_twins.sh:42` | `FIX` | `rm -rf "${FIX:?}/repo"; mkdir -p "$FIX/repo/docs/context"` |

## 4. Documented allowlist — the 170 benign-by-construction sites

These remain visible in the sweep by design: the allowlist records **why each one is not a
blast-radius risk**, per site, rather than suppressing it. The classes are defined in §2;
every row below has a **single-variable, suffix-free delete target**, so an empty value
yields a refused `rm -rf ""`.

| class | count | meaning |
| --- | --- | --- |
| `MKTEMP` | 115 | scratch variable assigned from `mktemp -d` in the same file |
| `ASSIGNED` | 31 | scratch variable assigned in-file to a path under an existing scratch root |
| `GUARDED-INLINE` | 13 | the delete is already gated on non-emptiness on the same line (`[ -n ] &&`, `[ -z ] \|\|`, `case … in /*pattern*)`) |
| `POSITIONAL` | 5 | required helper argument (`$1`) |
| `PAYLOAD` | 5 | the destructive text is the **test subject** — editing it would destroy the test |
| `LOOPVAR` | 1 | `for` loop variable over explicitly appended entries |

The 5 `PAYLOAD` carriers are the only sites where the *strict* `${VAR:?}` form is actively
wrong, and each was read before being excluded:
`scripts/hooks/test_guard_destructive_paths.sh:67` and
`tests/extensions/test_guard_hooks_registration.sh:196` (the §11.4.287 guard's own incident
replay and Write-payload probe — §11.4.287(D) requires that destructive text stay
destructive), `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh:105` (a
`<<'MUTANTS'` mutation list), `scripts/fastcycle/tests/test_io_trace_build_map_device_safety_r2_regression.sh:118`
(a fixture gate that deliberately contains the dangerous shape; the very next heredoc in
that file is the *safe* control), and `scripts/fastcycle/tests/lib/golden_triplet_fixture.sh:73`
(stand-in fixture body).

### 4.1 Per-site table

**One site appeared after this session's baseline and is therefore counted separately.**
A concurrent track landed `scripts/custody/custody_sweep_mutation_test.sh` while the
remediation was in flight; its line 103 `cleanup() { rm -rf "$TMP"; }` is the same
benign-by-construction shape as the 115 `MKTEMP` rows below (`TMP="$(mktemp -d …)"` at
line 101, bare suffix-free target). It is **not** in the 170-row table, which is fixed to
the 210-row baseline set; it is recorded here so the 171st live sweep row is not a
mystery. Final live sweep: `danger_zone` **171** = 170 baseline remainders + this row.

| # | site | target expression | triage class | why it is not dangerous |
| --- | --- | --- | --- | --- |
| 1 | `scripts/badges/compute_badges.sh:257` | `DOCS_EXPORT=1 compute_facts "$tmp/good" >"$tmp/good.facts" 2>/dev/nu` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 2 | `scripts/badges/test_static_badges.sh:17` | `trap 'case "$TMP" in /*/static_badges.*) rm -rf "$TMP" ;; esac' EXIT` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 3 | `scripts/codegraph/codegraph_guard.sh:149` | `rm -rf "$T"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 4 | `scripts/codegraph/tests/lib_test.sh:133` | `*/cg_safe_tests/?*) rm -rf -- "$d" ;;` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 5 | `scripts/codegraph/tests/run_scope_tests.sh:48` | `rm -rf "$W"; mkdir -p "$W"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 6 | `scripts/codegraph/tests/test_bulk_classify_mutations.sh:30` | `rm -rf "$1"; mkdir -p "$1"` | POSITIONAL | required helper argument (`$1`); **bare** target ⇒ empty is `rm -rf ""`, a refused no-op |
| 7 | `scripts/codegraph/tests/test_codegraph_mcp_preflight.sh:161` | `rm -rf "$P"; mkproj "$P" "$(printf '{"mcpServers":{"codegraph":{"com` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 8 | `scripts/codegraph/tests/test_datafrag1_shape.sh:182` | `rm -rf "$fx"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 9 | `scripts/codegraph/tests/test_mcpro1_shape.sh:136` | `CUT="$W/cut"; rm -rf "$CUT"; cp -a "$STOCK_SRC" "$CUT" 2>/dev/null` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 10 | `scripts/codegraph/tests/test_memfloor_mutations.sh:34` | `rm -rf "$1"; mkdir -p "$1"` | POSITIONAL | required helper argument (`$1`); **bare** target ⇒ empty is `rm -rf ""`, a refused no-op |
| 11 | `scripts/codegraph/tests/test_resolve1_mutations.sh:40` | `rm -rf "$1"; mkdir -p "$1"` | POSITIONAL | required helper argument (`$1`); **bare** target ⇒ empty is `rm -rf ""`, a refused no-op |
| 12 | `scripts/codegraph/tests/test_resolve2_mutations.sh:35` | `rm -rf "$1"; mkdir -p "$1"` | POSITIONAL | required helper argument (`$1`); **bare** target ⇒ empty is `rm -rf ""`, a refused no-op |
| 13 | `scripts/extensions/install_speckit_superpowers_bridge_test.sh:132` | `cleanup() { [ -z "$TMP" ] \|\| rm -rf "$TMP"; }` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 14 | `scripts/extensions/validate_bridge_mutation_test.sh:91` | `cleanup() { [ -z "$TMP" ] \|\| rm -rf "$TMP"; }` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 15 | `scripts/fastcycle/consumers/migrate.sh:2586` | `rm -rf "$FC_SUB_FETCH_BARE"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 16 | `scripts/fastcycle/review/precheck_pack_build.sh:292` | `rm -rf "$WT_PATH" "$SCRATCH"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 17 | `scripts/fastcycle/tests/check_deps.sh:58` | `if [ -n "$scratch" ]; then rm -rf "$scratch"; fi` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 18 | `scripts/fastcycle/tests/fixtures/consumer_migrate/build_fixtures.sh:28` | `rm -rf "$MINI_CONST_BARE"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 19 | `scripts/fastcycle/tests/fixtures/triple_harness/sigwin_rig.sh:36` | `fin() { [ -z "$grp" ] \|\| gone "$grp"; [ -z "$sp" ] \|\| gone "$sp"; [ ` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 20 | `scripts/fastcycle/tests/lib/golden_triplet_fixture.sh:73` | `d="${TMPDIR:-/nonexistent}/gt_shared_evid"; rm -rf "$d"; mkdir -p "$` | PAYLOAD | destructive text is the TEST SUBJECT (guard / mutation payload) — editing it would destroy the test |
| 21 | `scripts/fastcycle/tests/test_2nd_display_triage_red.sh:167` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 22 | `scripts/fastcycle/tests/test_anchor_citations_red.sh:137` | `trap 'chmod -R u+rwx "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 23 | `scripts/fastcycle/tests/test_backstop_red.sh:421` | `trap '[ -n "${SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 24 | `scripts/fastcycle/tests/test_baseline_replay_r2_findings.sh:135` | `rm -rf "$WORK"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 25 | `scripts/fastcycle/tests/test_baseline_replay_r4_findings.sh:103` | `rm -rf "$REPO" "$OUT"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 26 | `scripts/fastcycle/tests/test_baseline_replay_r6_findings.sh:68` | `rm -rf "$WORK"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 27 | `scripts/fastcycle/tests/test_baseline_replay_red.sh:161` | `rm -rf "$SREPO"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 28 | `scripts/fastcycle/tests/test_build_deploy_qa_events_red.sh:369` | `rm -rf "$MALDIR"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 29 | `scripts/fastcycle/tests/test_check_deps.sh:65` | `rm -rf "$T"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 30 | `scripts/fastcycle/tests/test_consumer_enumerate_red.sh:355` | `rm -rf "$D_FAKEBIN_404B" 2>/dev/null \|\| true` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 31 | `scripts/fastcycle/tests/test_consumer_migrate_red.sh:635` | `rm -rf "$C4G_SEED"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 32 | `scripts/fastcycle/tests/test_core_ondemand_red.sh:208` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 33 | `scripts/fastcycle/tests/test_escape_classify_red.sh:151` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 34 | `scripts/fastcycle/tests/test_fc_common_red.sh:30` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 35 | `scripts/fastcycle/tests/test_fc_safepath_v4r12.sh:65` | `"${NS[@]}" rm -rf "$WORK" >/dev/null 2>&1` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 36 | `scripts/fastcycle/tests/test_fc_safepath_v4r13.sh:84` | `"${NS[@]}" rm -rf "$WORK" >/dev/null 2>&1` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 37 | `scripts/fastcycle/tests/test_fc_safepath_v4r14.sh:107` | `"${NS[@]}" rm -rf "$WORK" >/dev/null 2>&1` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 38 | `scripts/fastcycle/tests/test_fc_safepath_v4r15.sh:86` | `"${NS[@]}" rm -rf "$WORK" >/dev/null 2>&1` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 39 | `scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh:158` | `rm -rf "$WORK"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 40 | `scripts/fastcycle/tests/test_fc_supervisor_v4r8_stream_matrix.sh:83` | `rm -rf "$WORK"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 41 | `scripts/fastcycle/tests/test_fc_supervisor_v4r9_shutdown_windows.sh:59` | `trap 'chmod -R u+rwx "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 42 | `scripts/fastcycle/tests/test_fc_timer_golden_output.sh:140` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 43 | `scripts/fastcycle/tests/test_fc_timer_prebuild_red.sh:56` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 44 | `scripts/fastcycle/tests/test_flake_ledger_red.sh:210` | `trap '[ -n "${SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 45 | `scripts/fastcycle/tests/test_foundational_mutations.sh:99` | `cleanup() { local p; for p in $(jobs -rp); do kill_tree "$p"; done; ` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 46 | `scripts/fastcycle/tests/test_gate_shard_protected_serial_r5_regression.sh:189` | `rm -rf "$TIMING_DIR"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 47 | `scripts/fastcycle/tests/test_gate_shard_r1_regression.sh:97` | `rm -rf "$out_dir"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 48 | `scripts/fastcycle/tests/test_gate_shard_r3_regression.sh:122` | `rm -rf "$out_dir"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 49 | `scripts/fastcycle/tests/test_heartbeat_liveness_red.sh:150` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 50 | `scripts/fastcycle/tests/test_host_exclusive_bytes_red.sh:61` | `rm -rf "$PROBE_DIR"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 51 | `scripts/fastcycle/tests/test_io_trace_build_map_device_safety_r2_regression.sh:118` | `rm -rf "$TARGET"` | PAYLOAD | destructive text is the TEST SUBJECT (guard / mutation payload) — editing it would destroy the test |
| 52 | `scripts/fastcycle/tests/test_metatest_per_mutant_red.sh:560` | `rm -rf "$DRIVER_EXTRACT_TMP"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 53 | `scripts/fastcycle/tests/test_mutation_reuse_red.sh:346` | `trap '[ -n "${CACHE_ROOT:-}" ] && rm -rf "$CACHE_ROOT"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 54 | `scripts/fastcycle/tests/test_precheck_pack_build_red.sh:88` | `rm -rf "$_wt" 2>/dev/null` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 55 | `scripts/fastcycle/tests/test_precheck_shellcheck_red.sh:63` | `rm -rf "$TMP"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 56 | `scripts/fastcycle/tests/test_precheck_slicer_red.sh:100` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 57 | `scripts/fastcycle/tests/test_render_keys_red.sh:265` | `rm -rf "$_BACKUP_DIR" 2>/dev/null` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 58 | `scripts/fastcycle/tests/test_render_keys_wiring_red.sh:89` | `rm -rf "$1"` | POSITIONAL | required helper argument (`$1`); **bare** target ⇒ empty is `rm -rf ""`, a refused no-op |
| 59 | `scripts/fastcycle/tests/test_review_record_gate_authority_mutations.sh:78` | `trap 'chmod -R u+w "$S" 2>/dev/null; rm -rf "$S"' EXIT INT TERM` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 60 | `scripts/fastcycle/tests/test_review_record_gate_authority_r1_regression.sh:39` | `trap 'chmod -R u+w "$S" 2>/dev/null; rm -rf "$S"' EXIT INT TERM` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 61 | `scripts/fastcycle/tests/test_review_record_gate_authority_r2_regression.sh:63` | `trap 'chmod -R u+w "$S" 2>/dev/null; rm -rf "$S"' EXIT INT TERM` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 62 | `scripts/fastcycle/tests/test_review_record_gate_authority_r3_regression.sh:67` | `trap 'chmod -R u+w "$S" 2>/dev/null; rm -rf "$S"' EXIT INT TERM` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 63 | `scripts/fastcycle/tests/test_review_record_gate_authority_r4_regression.sh:66` | `if [ -n "$CAPROOT" ] && [ -d "$CAPROOT" ]; then podman unshare rm -r` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 64 | `scripts/fastcycle/tests/test_review_record_red.sh:132` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 65 | `scripts/fastcycle/tests/test_review_record_subclause_cases.sh:47` | `trap 'chmod -R u+rwx "$S" 2>/dev/null; rm -rf "$S"' EXIT INT TERM` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 66 | `scripts/fastcycle/tests/test_run_all.sh:195` | `sigclean() { lo_kill "r8ra$$"; lo_kill "r8rb$$"; rm -rf "$tmp"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 67 | `scripts/fastcycle/tests/test_token_attribution_red.sh:1167` | `rm -rf "$CRED_ISOLATED_DIR"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 68 | `scripts/fastcycle/tests/test_token_stability_red.sh:180` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 69 | `scripts/fastcycle/tests/test_tool_deferral_red.sh:109` | `trap 'reap_children; rm -rf "$TMP"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 70 | `scripts/fastcycle/tests/test_triple_harness_red.sh:274` | `r6clean() { for m in r6a r6b r6c r6d; do lo_kill "$m$$"; done; rm -r` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 71 | `scripts/fastcycle/tests/test_verdict_cache_red.sh:295` | `trap '[ -n "${CACHE_ROOT:-}" ] && rm -rf "$CACHE_ROOT"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 72 | `scripts/fastcycle/timing/fc_timer_selftest.sh:41` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 73 | `scripts/fastcycle/tokens/test_dispatch_stamp.sh:574` | `rm -rf "$SHIM_BIN"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 74 | `scripts/fastcycle/tokens/test_dispatch_stamp_r5_regression.sh:330` | `cleanup_standalone_fixture() { rm -rf "$STANDALONE_ROOT"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 75 | `scripts/gates/cm_bridge_layer_presence_mutation_test.sh:71` | `cleanup() { [ -z "$TMP" ] \|\| rm -rf "$TMP"; }` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 76 | `scripts/gates/cm_build_on_source_proven_not_test_side_mutation_test.sh:54` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 77 | `scripts/gates/cm_canonical_root_clarity.sh:194` | `crc_cleanup() { [ -n "$CRC_TMP" ] && rm -rf "$CRC_TMP"; return 0; }` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 78 | `scripts/gates/cm_canonical_root_clarity_mutation_test.sh:79` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 79 | `scripts/gates/cm_cli_agent_plugins_wired.sh:103` | `cleanup() { [ -z "$TMP" ] \|\| rm -rf "$TMP"; }` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 80 | `scripts/gates/cm_cli_agent_plugins_wired_mutation_test.sh:64` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 81 | `scripts/gates/cm_code_retrieval_policy_mutation_test.sh:39` | `SCRATCH="$(mktemp -d)"; trap '[ "$KEEP" = 1 ] && echo "kept: $SCRATC` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 82 | `scripts/gates/cm_codegraph_mcp_health_mutation_test.sh:30` | `PIDS=""; trap 'for p in $PIDS; do kill "$p" 2>/dev/null; done; rm -r` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 83 | `scripts/gates/cm_constitution_index_fresh_mutation_test.sh:46` | `r="$TMP/g1"; rm -rf "$r"; mkroot "$r"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 84 | `scripts/gates/cm_continuum_resume_engine_present_mutation_test.sh:55` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 85 | `scripts/gates/cm_covenant_114_167_propagation_mutation_test.sh:46` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 86 | `scripts/gates/cm_dangerous_combination_fail_closed_mutation_test.sh:385` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 87 | `scripts/gates/cm_diagram_embedded_not_orphan_mutation_test.sh:61` | `cleanup() { rm -rf "$scratch"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 88 | `scripts/gates/cm_doc_reachability_mutation_test.sh:73` | `cleanup() { [ -n "${work:-}" ] && [ -d "$work" ] && rm -rf -- "$work` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 89 | `scripts/gates/cm_faq_from_real_questions_mutation_test.sh:60` | `cleanup() { rm -rf "$scratch"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 90 | `scripts/gates/cm_feature_directive_mutation_test.sh:62` | `cleanup() { rm -rf "$WORK"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 91 | `scripts/gates/cm_firebase_review_cadence_mutation_test.sh:64` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 92 | `scripts/gates/cm_healthcheck_covers_served_ports_mutation_test.sh:90` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 93 | `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh:105` | `rm -f -r "$O_ROOT/$HI_SUB"` | PAYLOAD | destructive text is the TEST SUBJECT (guard / mutation payload) — editing it would destroy the test |
| 94 | `scripts/gates/cm_killpg_pgid_guard_mutation_test.sh:48` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 95 | `scripts/gates/cm_mermaid_renders.sh:128` | `cleanup() { rm -rf "$tmp"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 96 | `scripts/gates/cm_mermaid_renders_mutation_test.sh:87` | `cleanup() { rm -rf "$scratch"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 97 | `scripts/gates/cm_multitrack_engine_in_constitution_mutation_test.sh:84` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 98 | `scripts/gates/cm_mutation_score_on_diff.sh:315` | `rm -rf "$_cwd"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 99 | `scripts/gates/cm_no_nested_markdown_fence_leak_mutation_test.sh:87` | `cleanup() { [ -z "$TMP" ] \|\| rm -rf "$TMP"; }` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 100 | `scripts/gates/cm_opendesign_ui_system_mutation_test.sh:51` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 101 | `scripts/gates/cm_oracle_strategy_named_and_independent_mutation_test.sh:50` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 102 | `scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh:53` | `cleanup() { rm -rf -- "$SAND"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 103 | `scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh:186` | `fresh() { rm -rf "$W"; cp -a "$BASE" "$W" \|\| { say "SETUP FAILURE: s` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 104 | `scripts/gates/cm_readme_badge_row_at_top_mutation_test.sh:47` | `cleanup() { rm -rf "$scratch"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 105 | `scripts/gates/cm_reporting_directives_mutation_test.sh:54` | `cleanup() { rm -rf "$WORK"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 106 | `scripts/gates/cm_rule_binds_to_seam.sh:372` | `r="$TMP/$1"; rm -rf "$r"; mkdir -p "$r"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 107 | `scripts/gates/cm_rule_binds_to_seam_mutation_test.sh:89` | `_r="$TMP/$1"; rm -rf "$_r"; mkdir -p "$_r"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 108 | `scripts/gates/cm_script_docs_ratchet_mutation_test.sh:161` | `rm -rf "$ROOT"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 109 | `scripts/gates/cm_subsystem_shortcuts.sh:148` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 110 | `scripts/gates/cm_subsystem_shortcuts_mutation_test.sh:58` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 111 | `scripts/gates/cm_test_mock_pid_explicit_int_mutation_test.sh:50` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 112 | `scripts/gates/cm_track_branch_label_mutation_test.sh:55` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 113 | `scripts/gates/cm_unreferenced_gate_bound_or_retired_mutation_test.sh:62` | `rm -rf "$F"; mkdir -p "$F/g" "$F/root/seams"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 114 | `scripts/gates/cm_version_increment_on_deploy_mutation_test.sh:86` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 115 | `scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh:71` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 116 | `scripts/gates/covenant_propagation_engine_compact_mutation_test.sh:127` | `rm -rf "$fx"; mkdir -p "$fx/sub/locked"` | LOOPVAR | `for` loop var appended explicitly; never empty; **bare** target ⇒ empty is a refused no-op |
| 117 | `scripts/gates/lib/control_needle.sh:312` | `rm -rf "$_st_d"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 118 | `scripts/gates/lib/dependency_register.sh:325` | `rm -rf "$_st_d"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 119 | `scripts/gates/lib/execution_record.sh:276` | `rm -rf "$_xr_tmp"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 120 | `scripts/gates/lib/independence_tier.sh:223` | `trap 'chmod 0700 "$_itier_ro_dir" 2>/dev/null; rm -rf "$_itier_ro_di` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 121 | `scripts/gates/lib_claim_ledger.sh:188` | `rm -rf "$d"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 122 | `scripts/gates/test_wiring_sweep_precondition.sh:44` | `trap 'chmod -R u+rwX "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT INT TER` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 123 | `scripts/hooks/test_guard_destructive_paths.sh:67` | `rm -rf "$HOME"'` | PAYLOAD | destructive text is the TEST SUBJECT (guard / mutation payload) — editing it would destroy the test |
| 124 | `scripts/hooks/test_guard_evidence_store_write.sh:43` | `cleanup() { [ -n "$SCRATCH" ] && [ -d "$SCRATCH" ] && rm -rf "$SCRAT` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 125 | `scripts/hooks/test_guard_work_track_binding.sh:95` | `trap '[ -z "$TMP" ] \|\| rm -rf "$TMP"; [ -z "$TL_FX" ] \|\| rm -rf "$TL` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 126 | `scripts/hooks/test_label_sync_hooks.sh:264` | `rm -rf "$LABEL_SYNC_DIR"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 127 | `scripts/label-sync/adapters/install_adapters.sh:152` | `rm -rf "$ocT"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 128 | `scripts/label-sync/adapters/tests/test_real_agents.sh:34` | `cleanup() { local p; for p in "${PIDS[@]:-}"; do [ -n "$p" ] && kill` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 129 | `scripts/label-sync/prove_mutations.sh:130` | `rm -rf "$CTL"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 130 | `scripts/label-sync/render/tests/test_render.sh:38` | `rm -rf "$TMPD"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 131 | `scripts/mechanical/mutation_harness.sh:152` | `rm -rf "$SCRATCH"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 132 | `scripts/mechanical/suite_fanout.sh:89` | `trap 'rm -f "$RESULTS"; [ -n "${KEEP_LOGS:-}" ] \|\| rm -rf "$LOGDIR"'` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 133 | `scripts/mechanical/tests/run_all.sh:35` | `rm -rf "$LOGDIR"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 134 | `scripts/multitrack/test_multitrack_bootstrap.sh:162` | `cleanup() { rm -rf "$WORK" 2>/dev/null \|\| true; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 135 | `scripts/multitrack/test_multitrack_conductor_autoarm.sh:61` | `cleanup() { pkill -f "$STUB_TAG" 2>/dev/null \|\| true; rm -rf "$WORK"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 136 | `scripts/multitrack/test_multitrack_cwd_hook_consumer_root.sh:68` | `cleanup() { rm -rf "$TMP" "$WT_A" "$WT_B" 2>/dev/null; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 137 | `scripts/multitrack/test_multitrack_cwd_hook_owner_guard.sh:67` | `[ -n "$TMP" ] && rm -rf "$TMP" 2>/dev/null` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 138 | `scripts/multitrack/test_multitrack_host_budget_jvm_daemons.sh:143` | `cleanup() { rm -rf "$WORK" 2>/dev/null \|\| true; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 139 | `scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh:98` | `rm -rf "$WORK" 2>/dev/null \|\| true` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 140 | `scripts/multitrack/test_multitrack_monday_dryrun.sh:163` | `cleanup() { rm -rf "$WORK" 2>/dev/null \|\| true; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 141 | `scripts/multitrack/test_multitrack_owner_lock_probe_race.sh:55` | `rm -rf "$TMP" 2>/dev/null` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 142 | `scripts/multitrack/test_multitrack_persistent_launch_survives_session_teardown.sh:70` | `rm -rf "$TMP" 2>/dev/null` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 143 | `scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh:103` | `cleanup() { rm -rf "$WORK" 2>/dev/null \|\| true; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 144 | `scripts/multitrack/test_multitrack_supervisor.sh:214` | `rm -rf "$_sess"   # simulate the tmpfs-class registry area getting w` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 145 | `scripts/post_update_hook.sh:1184` | `rm -rf -- "$st"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 146 | `scripts/pr/lib/lock.sh:62` | `rm -rf -- "$p" 2>/dev/null \|\| true` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 147 | `scripts/reporting/report_item.sh:500` | `rm -rf "$TMP_EVID"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 148 | `scripts/skill_activation/skill_activate.sh:97` | `rm -rf "$link" && sa_info "DEACTIVATED: $name (unlinked)"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 149 | `scripts/testing/export_docs_formats.sh:212` | `rm -rf "$tmpd"; return 1` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 150 | `scripts/token_efficiency/scoped_read.sh:122` | `rm -rf "$_SR_CACHE_DIR" 2>/dev/null \|\| true` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 151 | `scripts/token_efficiency/token_efficiency_lib.sh:93` | `rm -rf "$_TE_CACHE_DIR" 2>/dev/null \|\| true` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 152 | `scripts/verify-all-constitution-rules.sh:209` | `[ "$v" = "PASS" ] \|\| { PROBE_FAIL="executor mapped a passing runner ` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 153 | `tests/action_prefix/test_subsystem_shortcuts.sh:75` | `cleanup() { rm -rf "$FIX"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 154 | `tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh:48` | `trap '[ "${DEEPWIKI_WIRING_KEEP:-0}" = 1 ] && echo "keeping $tmp" >&` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 155 | `tests/deepwiki/test_deepwiki_hook_wiring.sh:68` | `if [ "${DEEPWIKI_WIRING_KEEP:-0}" = 1 ]; then echo "keeping $tmp" >&` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 156 | `tests/extensions/test_guard_hooks_registration.sh:196` | `rm -rf "$HOME"` | PAYLOAD | destructive text is the TEST SUBJECT (guard / mutation payload) — editing it would destroy the test |
| 157 | `tests/jev/test_failopen_and_coverage_gaps.sh:63` | `SBX="$(mktemp -d)"; trap 'rm -rf "$SBX"; for h in "${HOSTS[@]:-}"; d` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 158 | `tests/jev/test_fallback_chain_ranking_mutation.sh:33` | `trap 'restore; rm -rf -- "$WORK"' EXIT` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 159 | `tests/jev/test_gate_pairs.sh:117` | `rm -rf "$TMPP"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 160 | `tests/jev/test_mcp_register_hardening.sh:24` | `cleanup() { local r; for r in "${ROOTS[@]:-}"; do [ -n "$r" ] && rm ` | GUARDED-INLINE | delete already gated on non-emptiness on the same line; empty ⇒ the `rm` never runs |
| 161 | `tests/jev/test_token_proof_chaos.sh:27` | `cleanup() { tp_stop; rm -rf "$TP_TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 162 | `tests/jev/test_token_proof_determinism.sh:25` | `cleanup() { tp_stop; rm -rf "$TP_TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 163 | `tests/jev/test_token_proof_mutation.sh:32` | `cleanup() { tp_stop; rm -rf "$TP_TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 164 | `tests/jev/test_token_proof_security.sh:30` | `cleanup() { tp_stop; rm -rf "$TP_TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 165 | `tests/jev/test_token_proof_stub.sh:33` | `cleanup() { tp_stop; rm -rf "$TP_TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 166 | `tests/net/test_capability_matrix.sh:66` | `rm -rf -- "$W"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 167 | `tests/pr/test_pr_mutations.sh:22` | `rm -rf "$root"; mkdir -p "$root/scripts" "$root/config"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 168 | `tests/release/test_release_all.sh:437` | `rm -rf "$d"; mkfix "$d" "$RBTAG"` | ASSIGNED | scratch var assigned in-file under an existing scratch root; **bare** target ⇒ empty is a refused no-op |
| 169 | `tests/test_cli_agent_plugins.sh:96` | `cleanup() { rm -rf "$TMP"; }` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |
| 170 | `tests/wizard_ui/lib.sh:78` | `rm -rf -- "$WORK"` | MKTEMP | scratch var from `mktemp -d`; **bare** target ⇒ empty ⇒ `rm -rf ""` (rm refuses, nothing deleted) |

## 5. Validation

| check | command | result |
| --- | --- | --- |
| instrument still discriminates | `bash scripts/audit/zero_findings_sweep.sh --selftest` | `golden-good=OK golden-bad=OK negative-control=OK (bad_findings=10, classes_detected=10/10)` |
| finding count falls by exactly the fixed set | `bash scripts/audit/zero_findings_sweep.sh` | `danger_zone` 210 → **170**; set-diff shows 40 GONE, **0 NEW** |
| no site fixed twice / none missed | per-site re-grep of the 40 lines for `${VAR:?}` | 40/40 guarded |
| every touched file parses | `bash -n` over all 40 files | 40/40 clean |
| diff is minimal | `git diff --numstat` over the 40 files | exactly **1 added / 1 removed line each**; 40/40 total |
| guard library unchanged in behaviour | `bash scripts/lib/test_safe_rm.sh` | `pass=267 fail=0` |
| touched codegraph mutation helper still kills | `bash scripts/codegraph/tests/test_codegraph_mcp_mutations.sh` | `mutants=7 killed=7 survivors=0` |
| touched multitrack mutator still passes | `bash scripts/multitrack/test_gen_agent_label_defs.sh` | `RESULT: PASS` |
| touched pr-recovery suite still passes | `bash tests/pr/test_pr_recovery.sh` | `45 passed, 0 failed` |
| touched sync-governance suite still passes | `bash tests/testing/test_sync_governance_twins.sh` | `total: PASS=8 FAIL=0` |
| touched issue-sync meta test | `bash scripts/gates/cm_issue_sync_template_default_off_mutation_test.sh` | **rc=1, and rc=1 identically with my edit REVERTED in a same-directory control copy** ⇒ pre-existing, not caused by this change (control needle, §11.4.201(7)(b)). The gate it exercises passes when run directly: `CM-ISSUE-SYNC-TEMPLATE-DEFAULT-OFF: PASS`. |

Set-diff method (§11.4.201(7)(b) control-needled): the before and after snapshots are
keyed by `(file, line)`; a genuine fix must move a row out, and a genuine regression must
add one. The diff printed `GONE: 37 / NEW: 0` after the first 37 edits and the count fell
210 → 170 after the three named-local rewrites — i.e. the instrument reports exactly the
set that was edited, and nothing else moved.

## 6. Residual risk and what remains owed

* **The 170 allowlisted sites are not “fixed”, they are classified.** §11.4.287(C)(1) states
  the strict form for *every* variable naming a delete path, so converting all 170 to
  `${VAR:?}` is still owed as mechanical hygiene. It is deliberately **not** part of this
  change: editing 170 additional lines across ~140 test files, many inside heredoc fixtures
  and `trap` strings, is a materially larger blast radius than the defect it removes, and
  the class-2 argument above shows the risk it would remove is nil for a suffix-free
  target. Recorded here rather than reduced silently.
* **The sweep's guard regex recognises named variables only.** `${1:?}` does not satisfy
  `\$\{[A-Za-z_][A-Za-z0-9_]*:\?`, so a correctly-guarded positional-parameter delete is
  still reported. This is an instrument false-positive (§11.4.201(1)); it was worked
  around at the three affected sites rather than by changing the detector, which is the
  coordinator's commit. Worth widening to `[A-Za-z_0-9]+` in a follow-up.
* **`${VAR:?}` aborts the shell**, so a pathological script whose scratch variable is empty
  will now exit non-zero at the delete instead of printing `rm: cannot remove '': …` and
  continuing. That is the intended refusal, but it is a behaviour change on the failure
  path, and it is why the four suites named in §5 were run.
* **The detector sees only the tracked shell files' own lines.** A delete assembled across
  variables, built by `eval`, or emitted into a generated script is outside its reach —
  the same honest limit §11.4.287(E) already records for the guard.
* **One touched suite is red for a reason unrelated to this change.**
  `scripts/gates/cm_issue_sync_template_default_off_mutation_test.sh` reports
  `META FAIL: CLEAN passes expected rc 0 got 1 … FAILED (errors=5)` while all eight of its
  own mutants report `META OK`. Reproduced identically with this session's edit reverted
  (same-directory control copy), so it is **pre-existing**, and the gate it exercises
  passes when invoked directly. It is another track's file and is left untouched; it is
  named here so it is not mistaken for this remediation's regression.
* **A concurrent track committed this session's edits inside its own commit** (the working
  tree is shared), so the 40 fixed lines are not attributable in `git log` to a
  danger-zone-scoped commit. Nothing was staged or committed by this worker; the only
  staged entry in the tree is that track's `docs/mission/v74/P4_silent_debt_anchors.md`.
