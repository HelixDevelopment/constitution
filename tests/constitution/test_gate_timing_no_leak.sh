#!/usr/bin/env bash
# tests/constitution/test_gate_timing_no_leak.sh — the existing sweep tests must not write fixture
# records into the per-user timing store (Roadmap-Item CON-PENDING-GATE-TIMING-STORE, review GT-B4).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# scripts/verify-all-constitution-rules.sh records every check in a per-user store keyed by --root.
# tests/constitution/test_verify_all_constitution_rules.sh and ..._mutation.sh run the sweep with
# fixture registries against the real checkout, so unless they redirect XDG_STATE_HOME they would
# append fake ids (ZZ-TEST-CHECK ...) to the real store. This test runs both with a FAKE HOME and
# XDG_STATE_HOME unset in the caller, then requires the fake HOME to hold no file at all.
#
# ── Usage / Outputs / Exit codes ─────────────────────────────────────────────
#   bash tests/constitution/test_gate_timing_no_leak.sh   (about 75 s)
#   `[ok]`/`[FAIL]` per case + `RESULT tests=N failures=N`. 0 all passed, 1 a case failed.
#   The two inner tests' own pass/fail is NOT judged here (a pre-existing red there is not a leak).
# ── Side-effects / Dependencies ──────────────────────────────────────────────
#   mktemp fake HOME removed on exit (guarded delete). bash, find, coreutils.
# ── Cross-references ─────────────────────────────────────────────────────────
#   docs/scripts/gate_timing_store.md, §11.4.287 (guarded delete)
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
pass=0; fail=0; total=0
ok()  { pass=$((pass + 1)); total=$((total + 1)); printf '[ok]   %s\n' "$1"; }
bad() { fail=$((fail + 1)); total=$((total + 1)); printf '[FAIL] %s\n' "$1"; }
tmpd="$(mktemp -d)" || { printf '[FAIL] mktemp failed\n'; exit 1; }
[ -n "$tmpd" ] && [ -d "$tmpd" ] || { printf '[FAIL] mktemp gave no dir\n'; exit 1; }
trap 'rm -rf -- "${tmpd:?}"' EXIT
for t in test_verify_all_constitution_rules.sh test_verify_all_constitution_rules_mutation.sh; do
    h="$tmpd/home_${t%.sh}"; mkdir -p "$h"
    env -u XDG_STATE_HOME HOME="$h" bash "$HERE/$t" >"$tmpd/$t.out" 2>&1
    grep -q '^RESULT tests=' "$tmpd/$t.out" && ok "$t ran to its RESULT line" || bad "$t did not reach a RESULT line: $(tail -2 "$tmpd/$t.out" | tr '\n' ' ')"
    n="$(find "$h" -type f | wc -l)"
    if [ "$n" -eq 0 ]; then ok "$t left no file in the default per-user state (fake HOME empty)"; else bad "$t wrote $n file(s) under the fake HOME: $(find "$h" -type f | head -3 | tr '\n' ' ')"; fi
done
# positive control: the same sweep WITHOUT the redirect does write to the fake HOME (the instrument can see)
h="$tmpd/home_ctl"; mkdir -p "$h"
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\nZZ-CTL\t§t\tgate\t%s/ctl.sh\t-\tn\t-\n' "$tmpd" > "$tmpd/ctl.tsv"
printf '#!/usr/bin/env bash\necho "PASS ctl"; exit 0\n' > "$tmpd/ctl.sh"
env -u XDG_STATE_HOME HOME="$h" bash "$HERE/../../scripts/verify-all-constitution-rules.sh" --root "$tmpd" --registry "$tmpd/ctl.tsv" --quiet >/dev/null 2>&1 </dev/null
[ "$(find "$h" -type f | wc -l)" -ge 1 ] && ok "control: an unredirected sweep does write a store file under HOME" || bad "control: the instrument cannot see a store write"
printf '\nRESULT tests=%d failures=%d\n' "$total" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
