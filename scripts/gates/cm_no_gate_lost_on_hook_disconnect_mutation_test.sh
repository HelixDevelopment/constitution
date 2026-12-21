#!/usr/bin/env bash
# cm_no_gate_lost_on_hook_disconnect_mutation_test.sh — §1.1 paired mutation
# test for CM-NO-GATE-LOST-ON-HOOK-DISCONNECT.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1). Every mutation changes the CONDITION —
# WHICH CHECK IDENTITIES the preserved hook invokes and whether each one is
# actually run by the dedicated script or deferred WITH A RECORDED TARGET (D43:
# the property, never an artefact the gate merely reads) — and the control-needle
# cases (an EXTRA check the script runs that the hook never had, a benign
# neighbour file) make it impossible for a gate that rejects everything to score
# here (§11.4.201(1)).
# Disposable `mktemp -d` scratch tree; the real tree is never touched.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_no_gate_lost_on_hook_disconnect_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : one `ok N — …` per case, `FAIL …` per wrong behaviour, final summary
#   exit   : 0 all cases behaved · 1 at least one case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_no_gate_lost_on_hook_disconnect.sh · §1.1 · §11.4.234(C) ·
#   §11.4.201(1)
# Classification: universal (§11.4.17).
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="${CM_NGL_GATE:-$GATE_DIR/cm_no_gate_lost_on_hook_disconnect.sh}"  # CM_NGL_GATE: a mutant copy under test (tests/gates/gate_verdict_mutants.sh)
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok $pass — $1"; }
bad() { fail=$((fail+1)); echo "FAIL — $1"; }
scratch=$(mktemp -d); trap 'rm -rf "$scratch"' EXIT

run() { # run <want_rc> <label> <root>
    local want="$1" label="$2" root="$3" out rc
    out=$("$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
}

mk_hook() { # mk_hook <root> [extra lines…] — a preserved pre-push naming two checks
    mkdir -p "$1/scripts/hooks"
    { printf '#!/bin/sh\n'; printf 'bash scripts/gates/cm_alpha.sh || exit 1\n';
      printf 'bash scripts/gates/cm_beta.sh || exit 1\n'; } > "$1/scripts/hooks/pre-push"
}
mk_script() { # mk_script <root> [body lines…]
    mkdir -p "$1/scripts"
    cat > "$1/scripts/commit-push-all.sh" <<'EOS'
#!/usr/bin/env bash
echo "== stage 3/n: validate =="
EOS
}

# 0. SKIP, never a PASS: no preserved hook in this tree.
t0="$scratch/t0"; mkdir -p "$t0"
run 3 "SKIP — no preserved hook (nothing was disconnected here)" "$t0"

# 1. golden-good: both hook checks survive in the script.
t1="$scratch/t1"; mk_hook "$t1"; mk_script "$t1"
printf 'bash scripts/gates/cm_alpha.sh\nbash scripts/gates/cm_beta.sh\n' >> "$t1/scripts/commit-push-all.sh"
run 0 "golden-good — both hook checks are run by the script" "$t1"

# 2. CONTROL NEEDLE: an EXTRA check the hook never had must not fire.
printf 'bash scripts/gates/cm_gamma.sh\n' >> "$t1/scripts/commit-push-all.sh"
printf 'unrelated\n' > "$t1/scripts/NOTES.md"
run 0 "control needle — extra script-run check and a benign neighbour do not fire" "$t1"

# 3. MUTATION — condition: one hook check is dropped from the stage list and
#    deferred nowhere.
t3="$scratch/t3"; mk_hook "$t3"; mk_script "$t3"
printf 'bash scripts/gates/cm_alpha.sh\n' >> "$t3/scripts/commit-push-all.sh"
run 1 "mutation lost — cm_beta.sh survives in neither stage list nor deferral" "$t3"

# 4. MUTATION — condition: a deferral record exists but names NO TARGET, so the
#    debt is untraceable (§11.4.234(C) "with the deferral target recorded").
printf 'bash scripts/gates/cm_alpha.sh\n# DEFERRED: scripts/gates/cm_beta.sh\necho done\n' >> "$t3/scripts/commit-push-all.sh"
run 1 "mutation target — deferral record with no recorded target" "$t3"

# 5. golden-good: the SAME deferral WITH a target is lawful.
printf 'bash scripts/gates/cm_alpha.sh\n# DEFERRED: scripts/gates/cm_beta.sh -> tag gate on release\n' > "$t3/scripts/commit-push-all.sh"
run 0 "golden-good — deferred check naming its target" "$t3"

# 6. MUTATION — condition: the destination for relocated checks is absent.
t6="$scratch/t6"; mk_hook "$t6"; mkdir -p "$t6/scripts"
run 1 "mutation absent — preserved hook, no dedicated script to relocate into" "$t6"

# 7. MUTATION — condition: a hook check expressed as a CM- gate ID is lost too.
t7="$scratch/t7"; mk_script "$t7"; mkdir -p "$t7/scripts/hooks"
printf '#!/bin/sh\nCM-DEMO-GATE\n' > "$t7/scripts/hooks/pre-push"
run 1 "mutation id — a CM- gate id invoked only by the hook is lost" "$t7"
printf 'CM-DEMO-GATE\n' >> "$t7/scripts/commit-push-all.sh"
run 0 "restore — the CM- gate id now runs in the script" "$t7"

# 8. F3/F4 (review gm_s3): `./` after a root form is folded; `other/./` is another file;
#    `..` is a declared boundary (LOST); an echo carrier counts as kept (declared boundary).
mk_h1() { mkdir -p "$1/scripts/hooks"; printf '#!/bin/sh\nbash scripts/gates/cm_alpha.sh\n' > "$1/scripts/hooks/pre-push"; }
t8="$scratch/t8"; mk_h1 "$t8"; mkdir -p "$t8/scripts"
printf '#!/usr/bin/env bash\nbash "$ROOT"/./scripts/gates/cm_alpha.sh\n' > "$t8/scripts/commit-push-all.sh"
run 0 "L27 — \"\$ROOT\"/./scripts/gates/x.sh is the same file: kept" "$t8"
# review gm_s4 F34-M: one case per root form that the `./` fold covers (names() mutants N2 = `$VAR/`, N3 = `show-toplevel)/`,
# N4 = `$(pwd)/` each drop that fold), with the `./` written after the root form
printf '#!/usr/bin/env bash\nbash $ROOT/./scripts/gates/cm_alpha.sh\n' > "$t8/scripts/commit-push-all.sh"
run 0 "N2 — \$ROOT/./scripts/gates/x.sh (unquoted variable root, then ./): kept" "$t8"
printf '#!/usr/bin/env bash\nbash "$(git rev-parse --show-toplevel)/./scripts/gates/cm_alpha.sh"\n' > "$t8/scripts/commit-push-all.sh"
run 0 "N3 — \"\$(git rev-parse --show-toplevel)/./scripts/gates/x.sh\" (then ./): kept" "$t8"
printf '#!/usr/bin/env bash\nbash $(pwd)/./scripts/gates/cm_alpha.sh\n' > "$t8/scripts/commit-push-all.sh"
run 0 "N4 — \$(pwd)/./scripts/gates/x.sh (then ./): kept" "$t8"
printf '#!/usr/bin/env bash\nbash $(pwd)/other/./scripts/gates/cm_alpha.sh\n' > "$t8/scripts/commit-push-all.sh"
run 1 "N4c — \$(pwd)/other/./scripts/gates/x.sh is another file: LOST" "$t8"
printf '#!/usr/bin/env bash\nbash "$ROOT"/other/./scripts/gates/cm_alpha.sh\n' > "$t8/scripts/commit-push-all.sh"
run 1 "X2 — other/./scripts/gates/x.sh is another file: LOST" "$t8"
printf '#!/usr/bin/env bash\nbash "$ROOT"/other/../scripts/gates/cm_alpha.sh\n' > "$t8/scripts/commit-push-all.sh"
run 1 "L29 — declared boundary: .. is not folded, reported LOST" "$t8"
printf '#!/usr/bin/env bash\necho "skipping scripts/gates/cm_alpha.sh"\n' > "$t8/scripts/commit-push-all.sh"
run 0 "L31 — declared boundary: an echo carrier counts as kept" "$t8"

# 9. Review gm_s5 N7 (the class: every root form of names() x every REPETITION of `./`, derived mechanically below).
#    Forms: the six written out in names() ([}"'] closers, $VAR, show-toplevel, $(pwd)); reps 1, 2 and 3 of `./` after the root form
#    keep the check; a literal directory (`other/`) between the root form and the path never does.
t9="$scratch/t9"; mk_h1 "$t9"; mkdir -p "$t9/scripts"
i9=0
for form in '"$ROOT"/' '${ROOT}/' "'\$ROOT'/" '$ROOT/' '"$(git rev-parse --show-toplevel)"/' '$(git rev-parse --show-toplevel)/' '$(pwd)/' '"$(pwd)"/'; do
    for reps in "" "./" "././" "./././"; do
        i9=$((i9+1))
        printf '#!/usr/bin/env bash\nbash %s%sscripts/gates/cm_alpha.sh\n' "$form" "$reps" > "$t9/scripts/commit-push-all.sh"
        run 0 "M9.$i9 — root form $form then '${reps:-}' scripts/gates/x.sh: kept" "$t9"
    done
    printf '#!/usr/bin/env bash\nbash %s././other/scripts/gates/cm_alpha.sh\n' "$form" > "$t9/scripts/commit-push-all.sh"
    run 1 "M9n — root form $form then ././other/ then the path is another file: LOST" "$t9"
done
# the hook side folds `./` too (extract(): `(\./)+`): a hook that names the check behind one, two or three `./` names the same check
for reps in "./" "././" "./././"; do
    printf '#!/bin/sh\nbash %sscripts/gates/cm_alpha.sh\n' "$reps" > "$t9/scripts/hooks/pre-push"
    printf '#!/usr/bin/env bash\nbash scripts/gates/cm_alpha.sh\n' > "$t9/scripts/commit-push-all.sh"
    run 0 "M9h — the hook writes ${reps}scripts/gates/x.sh, the script scripts/gates/x.sh: the same check, kept" "$t9"
done

# 10. Review gm_s5 class: EVERY verdict-bearing branch has a rc+text case (the branches are derived mechanically by
#     tests/gates/gate_verdict_mutants.sh; these kill the exit-status mutants of the usage, BLIND and no-check-PASS branches).
rc_text() { # rc_text <want_rc> <regex> <label> <cmd...>
    local want="$1" re="$2" label="$3" out rc; shift 3
    out=$("$@" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ] && printf '%s\n' "$out" | grep -qE -- "$re"; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want /$re/, got rc=$rc"; printf '%s\n' "$out" | head -5 | sed 's/^/    /'; fi
}
t10="$scratch/t10"; mk_h1 "$t10"; mkdir -p "$t10/scripts"
printf '#!/usr/bin/env bash\nbash scripts/gates/cm_alpha.sh\n' > "$t10/scripts/commit-push-all.sh"
rc_text 64 'needs a value' "U10a — --root without a value is a usage error" "$GATE" --root
rc_text 64 "unknown arg" "U10b — an unknown argument is a usage error" "$GATE" --bogus
rc_text 0 'Usage|usage|CM-NO-GATE-LOST' "U10c — --help prints the header and exits 0" "$GATE" --help
rc_text 2 'BLIND -- root not found' "B10a — a missing root is BLIND, never a verdict" "$GATE" --root "$scratch/no/such/root"
rc_text 0 'ignoring CM_DEFERRAL_MARKER' "B10b — the marker override is NOT an open seam (no CM_GATE_TM_SEAMS row): a set one is ignored with a note, so the empty-marker BLIND branch is unreachable from the environment" env HELIX_TEST_MODE=1 CM_DEFERRAL_MARKER=X "$GATE" --root "$t10"
stub10="$scratch/stub10"; mkdir -p "$stub10"; printf '#!/bin/sh\nexit 1\n' > "$stub10/grep"; chmod +x "$stub10/grep"
rc_text 2 'control needle not seen' "B10c — an extractor that cannot see its needle is BLIND (a gate-logic double of a broken grep)" env PATH="$stub10:$PATH" "$GATE" --root "$t10"
mkdir -p "$scratch/t10b/scripts/hooks"; printf '#!/bin/sh\necho nothing named here\n' > "$scratch/t10b/scripts/hooks/pre-push"; cp "$t10/scripts/commit-push-all.sh" "$scratch/t10b/scripts/"
rc_text 0 'names no check identity' "P10 — a hook that names no check identity: PASS (needle-certified extractor)" "$GATE" --root "$scratch/t10b"

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
