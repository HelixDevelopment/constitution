#!/usr/bin/env python3
"""Paired §1.1 mutations of tests/agents/pi/pi_live_matrix.py, each run through the hermetic logic suite.

Each mutation is applied to a COPY written next to the harness (same directory depth, so the copy resolves the same repo,
helpers and evidence), the listed suite cases run against the copy, and the copy is removed. The tracked harness is never
edited. A mutation is KILLED when at least one listed case fails, SURVIVED otherwise. UNIT-CLASS: no real pi.
usage: test_pi_live_matrix_mutations.py [--only NAME]   Exit: 0 every mutation killed | 1 a mutation survived | 2 a mutation
did not apply (its anchor text is missing: the mutation list is stale).
"""
import argparse, os, pathlib, secrets, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
H = HERE / "pi_live_matrix.py"
# EQUIVALENT (not run, reported): dropping the explicit "home or an ancestor of it" rule cannot change a verdict,
# because ~/.pi is always in the protected set and home, its parents and / are ancestors of ~/.pi. The rule is kept
# as defense in depth; measured 2026-12-08: the mutant survived SX1a/b/c for exactly that reason.
EQUIVALENT = [("A_out_home_check_dropped", "home and its ancestors are also ancestors of ~/.pi, refused by the protected-dir rule")]
MUTATIONS = [
    ("A_protected_dirs_dropped", "    for p in protected:\n        if _anc_or_eq(out, p) or _anc_or_eq(p, out):\n",
     "    for p in []:\n        if _anc_or_eq(out, p) or _anc_or_eq(p, out):\n", ["SX1g_out_pi_and_config", "SX1i_out_agent_dir"]),
    ("A_repo_root_allowed", "    if _anc_or_eq(out, repo):\n", "    if False:\n", ["SX1h_out_repo_root"]),
    ("B_proof_always_ok", "    probs, home_mount, root_mount = [], None, None\n", "    return {\"ok\": True, \"problems\": []}\n",
     ["SX2_external_sandbox_env_fails_closed", "SX2b_exec_fake_bwrap_fails_closed"]),
    ("B_outer_ignores_missing_proof", "or not proof_ok ", "", ["SX_ok_real_bwrap_proof", "SX2c_forged_summary_without_proof_refused"]),
    ("C_configured_default_as_startup_model", '    prov, model = m["provider"], m["id"]\n', '    prov, model = (m["configured"] or "/").split("/", 1)\n',
     ["NP1_startup_model_not_configured_default_unproven_map", "NP2_fable_startup_model_behind_sonnet_default"]),
    ("C_auth_check_dropped", '    if not m["has_configured_auth"]:\n', "    if False:\n", ["NP1b_startup_model_without_configured_auth"]),
    ("C_model_needles_dropped", "    if not ok:\n        return res(\"BLIND\", \"needles failed on pi's startup-model path\", obs)\n", "",
     ["NP3_model_needles_go_blind_when_scope_ignored"]),
    ("D_P13_load_errors_ignored", "    if errs:\n        return res(\"FAIL\", \"pi failed to load a spinner remedy", "    if False:\n        return res(\"FAIL\", \"pi failed to load a spinner remedy",
     ["NL_P13_loaded_not_resolved"]),
    ("D_P13_filter_needle_dropped", ' or n["exclude_all_loaded"] != 0', "", ["NL_P13_needles_blind_when_filter_ignored"]),
    ("P_P11_presence_as_loaded", "        is_loaded = bool(real) and str(real) in loaded\n", "        is_loaded = bool(real)\n", ["NL_P11_loaded_from_pi_result"]),
    ("D_P12_load_errors_ignored", "    if errs:\n        return res(\"FAIL\", \"pi failed to load %s", "    if False:\n        return res(\"FAIL\", \"pi failed to load %s",
     ["NL_P12_load_error_builtin_only_flag"]),
    ("F_P12_flag_unchecked", "    if not isinstance(flag, bool):\n", "    if False:\n", ["NL_P12_load_error_builtin_only_flag"]),
    ("G_identity_not_on_records", "pi_bin=PI, repo=str(REPO), identity=ident)", "pi_bin=PI, repo=str(REPO))", ["G_identity_on_every_record"]),
    ("G_P01_package_version_unchecked", "    if pv != v:\n", "    if False:\n", ["G_P01_binary_vs_package_mismatch"]),
    ("E_malformed_map_accepted", "    if not isinstance(m, dict) or not all(", "    if m is None or not all(", ["E_provider_map_malformed_is_blind_not_exception"]),
]


def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--only", action="append"); a = ap.parse_args()
    src = H.read_text()
    killed = survived = stale = 0
    for name, old, new, cases in MUTATIONS:
        if a.only and name not in a.only:
            continue
        if src.count(old) != 1:
            stale += 1; print("STALE     %s (anchor found %d times)" % (name, src.count(old))); continue
        if not cases:
            print("NO-CASE   %s (no case targets it; reported as survived)" % name); survived += 1; continue
        m = HERE / (".mut_%s_%s.py" % (name, secrets.token_hex(3)))
        try:
            m.write_text(src.replace(old, new))
            args = [sys.executable, "-I", str(HERE / "test_pi_live_matrix_logic.py"), "--harness", str(m)]
            for c in cases:
                args += ["--only", c]
            r = subprocess.run(args, capture_output=True, text=True, timeout=1800)
            fails = [l for l in r.stdout.splitlines() if l.startswith("FAIL ")]
            if r.returncode == 1 and fails:
                killed += 1; print("KILLED    %s  by %s" % (name, fails[0].split()[1]))
            else:
                survived += 1; print("SURVIVED  %s  rc=%s %s" % (name, r.returncode, r.stdout.strip().splitlines()[-1:] ))
        finally:
            if m.exists() and m.parent == HERE and m.name.startswith(".mut_"):
                m.unlink()
    if H.read_text() != src:
        print("the tracked harness changed during the run"); return 2
    for n_, why in EQUIVALENT:
        print("EQUIVALENT %s  (%s)" % (n_, why))
    print("mutations=%d killed=%d survived=%d stale=%d" % (killed + survived + stale, killed, survived, stale))
    return 2 if stale else (1 if survived else 0)


if __name__ == "__main__":
    sys.exit(main())
