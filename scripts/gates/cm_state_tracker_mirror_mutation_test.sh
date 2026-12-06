#!/usr/bin/env bash
# cm_state_tracker_mirror_mutation_test.sh — §1.1 paired mutation test for
# cm_state_tracker_mirror.sh (§11.4.294(I)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the gate is load-bearing (§1.1). The mutations add/remove the REAL engine
# artefacts — a header line the mirror emits, a state tag, the fingerprint's state
# coverage, the UNCONFIRMED offline report — never a comment that names them.
# D43: the condition is mutated, not a description of it.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD: an engine emitting both headers, both tags, both states in
#      its fingerprint and UNCONFIRMED offline -> --strict PASS.
#   T2 mutate CONDITION: the Reproduction header is removed -> FAIL.
#   T3 restore -> PASS.
#   T4 mutate CONDITION: the Investigation header is removed -> FAIL.
#   T5 mutate CONDITION: the state tags disappear -> FAIL.
#   T6 mutate CONDITION: the fingerprint loses the state fields -> FAIL.
#   T7 mutate CONDITION: offline is reported as "synced" instead of UNCONFIRMED
#      -> FAIL (the anchor's own honesty clause).
#   T8 the mirror is ENABLED but no read-back artefact exists -> FAIL (X7).
#   T9 SKIP: no engine directory -> rc 3, never PASS.
#   T10 SKIP: no baseline -> rc 3, never PASS.
#
# ── Usage / Side-effects / Dependencies ─────────────────────────────────────
#   bash cm_state_tracker_mirror_mutation_test.sh
#   Creates and removes one mktemp -d sandbox; the real tree is never mutated.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.294(I), cm_state_tracker_mirror.sh, lib_invariant_ratchet.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case behaved as required. 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_state_tracker_mirror.sh"
[ -x "$gate" ] || { echo "MUTATION-TEST: gate not executable: $gate" >&2; exit 1; }

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }
expect_rc() {
    want="$1"; label="$2"; shift 2
    timeout 120 bash "$gate" "$@" >"${scratch}/out" 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then
        check 0 "${label} (rc=${got})"
    else
        check 1 "${label} — expected rc=${want}, got rc=${got}: $(tr '\n' ' ' < "${scratch}/out" | cut -c1-260)"
    fi
}

mk_fixture() {
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/scripts/issue_sync"
    cat > "${scratch}/proj/scripts/issue_sync/engine.py" <<'EOF'
"""issue mirror engine (fixture)."""

TAGS = ["reproduction-state", "investigation-state"]


def description_headers(item):
    return ["Reproduction: " + str(item.get("reproduction_state")),
            "Investigation: " + str(item.get("investigation_state"))]


def content_hash(item):
    parts = [str(item.get("id")), str(item.get("status")),
             str(item.get("reproduction_state")), str(item.get("investigation_state"))]
    return "|".join(parts)


def offline_status():
    return "UNCONFIRMED"


def run():
    return 0
EOF
    printf 'enabled: false\n' > "${scratch}/proj/.workable-items-sync.yaml"
    printf '0\n' > "${scratch}/base0.txt"
}

# ---- T1 golden-GOOD
mk_fixture
expect_rc 0 "T1 golden-GOOD: both headers, both tags, both states fingerprinted, offline UNCONFIRMED -> --strict PASS" \
    --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T2 Reproduction header removed
mk_fixture
sed -i '/Reproduction: /d' "${scratch}/proj/scripts/issue_sync/engine.py"
expect_rc 1 "T2 mutate CONDITION: the Reproduction description header removed -> FAIL" \
    --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T3 restore
mk_fixture
expect_rc 0 "T3 restore the header -> PASS again" \
    --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T4 Investigation header removed
mk_fixture
sed -i '/Investigation: /d' "${scratch}/proj/scripts/issue_sync/engine.py"
expect_rc 1 "T4 mutate CONDITION: the Investigation description header removed -> FAIL" \
    --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T5 the state tags disappear
mk_fixture
sed -i '/^TAGS = /d' "${scratch}/proj/scripts/issue_sync/engine.py"
expect_rc 1 "T5 mutate CONDITION: both state tags removed -> FAIL" \
    --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T6 the fingerprint loses the state fields
mk_fixture
sed -i 's/str(item.get("reproduction_state")), str(item.get("investigation_state"))/""/' \
    "${scratch}/proj/scripts/issue_sync/engine.py"
expect_rc 1 "T6 mutate CONDITION: the content fingerprint no longer covers the states -> FAIL" \
    --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T7 offline reported as a success
mk_fixture
sed -i 's/return "UNCONFIRMED"/return "synced"/' "${scratch}/proj/scripts/issue_sync/engine.py"
expect_rc 1 "T7 mutate CONDITION: offline reported as 'synced' instead of UNCONFIRMED -> FAIL" \
    --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --strict

# ---- T8 mirror ENABLED but no read-back artefact
mk_fixture
printf 'enabled: true\n' > "${scratch}/proj/.workable-items-sync.yaml"
expect_rc 1 "T8 mutate CONDITION: mirror enabled with no sink read-back -> FAIL (X7)" \
    --root "${scratch}/proj" --baseline "${scratch}/base0.txt" --readback "${scratch}/no-readback.tsv"

# ---- T9 SKIP: no engine directory
rm -rf "${scratch}/empty"; mkdir -p "${scratch}/empty"
expect_rc 3 "T9 SKIP: no mirror engine -> rc 3, never PASS" --root "${scratch}/empty" --baseline "${scratch}/base0.txt"

# ---- T10 SKIP: no baseline
mk_fixture
expect_rc 3 "T10 SKIP: no baseline -> rc 3, never PASS" --root "${scratch}/proj" --baseline "${scratch}/nope.txt"

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
