#!/usr/bin/env bash
# cm_waiver_rostered_expiry_tracked_mutation_test.sh — §1.1 paired-mutation
# meta-test for CM-WAIVER-ROSTERED-EXPIRY-TRACKED (§11.4.271).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the waiver gate is a genuine two-directional guard and not decoration,
# with the §11.4.107(10) golden-good / golden-bad / negative-control set. Each
# fixture plants ONE missing §11.4.271 condition and asserts the gate FAILs for
# THAT reason (the machine `WAIVER:` line's reason code is compared, never a
# substring of prose — a gate that fails for the wrong reason must not pass):
#
#   BAD  authoriser-absent          a blank authoriser
#   BAD  authoriser-not-rostered    free text ("trust me") that resolves to no
#                                   roster identity — refused exactly as blank
#   BAD  authoriser-is-producer     the authoriser is the recorded producer of
#                                   the waived change (§11.4.240)
#   BAD  expiry-absent              no expiry — NOT "valid forever"
#   BAD  expiry-unparseable         "never", and an out-of-range month/day that
#                                   would otherwise sort as a silent far-future
#   BAD  expiry-elapsed             a past expiry
#   BAD  tracked-item-absent        no debt named
#   BAD  tracked-item-unresolvable  a well-formed id that is not in the store
#   BAD  one-bad-among-two          a single refused row fails the whole pass
#   GOOD a fully valid waiver       MUST PASS — the §11.4.201(1) false-positive
#                                   guard: a gate that refuses every waiver has
#                                   replaced a bypass with a deadlock and is
#                                   equally broken
#   SKIP no binding bound           honest SKIP, exit 4
#   BAD  --require-register + none  the release-seam reading: "I never bound a
#                                   register" MUST NOT read as "nothing to
#                                   check" — exit 1
#   BLIND wrong-shaped register     exit 2 and VERDICT ERROR, never "no rows"
#
# The classifier's own 19-arm corpus is ALSO executed (`--selftest`), so the
# lib-level reasons and the gate-level exit codes are proven together.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_waiver_rostered_expiry_tracked_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes one temp fixture dir (trap-cleaned). No network, no commit,
#   no write to any governed file.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, the sibling gate, and scripts/lib/critical_blocker_gate.sh. bash -n
#   clean.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every arm behaved as required.
#   1 — at least one discriminator arm did not behave as required.
#   2 — environment error (gate or classifier library missing).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.271(B)/(C)/(D), §11.4.240, §11.4.201(1) (false-positive guard),
#   §11.4.107(10) (golden-good / golden-bad / negative control), §11.4.3
#   (SKIP-with-reason), §11.4.115(F) (observation before trust: the gate is not
#   trusted until this harness has been OBSERVED to make it fail).
#
# Classification: universal (§11.4.17).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${SCRIPT_DIR}/cm_waiver_rostered_expiry_tracked.sh"
LIB="${SCRIPT_DIR}/../lib/critical_blocker_gate.sh"

[ -f "$GATE" ] || { echo "META: gate script missing: $GATE" >&2; exit 2; }
[ -f "$LIB" ]  || { echo "META: classifier library missing: $LIB" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cmwaiver_mut.XXXXXX")"
cleanup() { rm -rf "${TMP:?must be non-empty}"; }
trap cleanup EXIT

AT="2026-06-01T00:00:00Z"
rc=0
note() { echo "$@"; }
pass() { note "✅ META OK:   $1"; }
fail() { note "❌ META FAIL: $1"; rc=1; }

# ── Fixtures ────────────────────────────────────────────────────────────────
mkbase() { # $1 = dir
    local d="$1"; mkdir -p "$d"
    {
        printf 'authoriser_id\tname\trole\n'
        printf 'release-manager\tR. Manager\trelease-authoriser\n'
        printf 'tech-lead\tT. Lead\trelease-authoriser\n'
    } > "$d/roster.tsv"
    { printf 'item_id\ttype\tstatus\n'; printf 'CON-381\tTask\tQueued\n'; } > "$d/items.tsv"
    {
        printf 'waiver_register = waivers.tsv\n'
        printf 'authoriser_roster = roster.tsv\n'
        printf 'tracked_items = items.tsv\n'
    } > "$d/binding.conf"
}

# mkw <dir> <authoriser> <expiry> <tracked_item> <producer> [waiver-id]
mkw() {
    local d="$1" wid="${6:-WV-001}"
    {
        printf 'waiver_id\tgate\tauthoriser\texpiry\ttracked_item\tproducer\treason\n'
        printf '%s\tCM-QA-DEPLOY-READINESS-GATE\t%s\t%s\t%s\t%s\tdeploy blocked on a device under repair\n' \
            "$wid" "${2-}" "${3-}" "${4-}" "${5-}"
    } > "$d/waivers.tsv"
}

# arm <name> <expected-exit> <expected-reason|''> <dir> [extra args...]
arm() {
    local name="$1" want_rc="$2" want_code="$3" dir="$4" out got_rc
    shift 4
    out="$(bash "$GATE" --config "$dir/binding.conf" --at "$AT" "$@" 2>&1)"
    got_rc=$?
    if [ "$got_rc" -ne "$want_rc" ]; then
        fail "$name — expected exit ${want_rc}, got ${got_rc}"
        printf '%s\n' "$out" | sed 's/^/      | /'
        return
    fi
    if [ -n "$want_code" ]; then
        local line seen
        line="$(printf '%s\n' "$out" | grep -E '^WAIVER: ' | sed -n '1p')"
        case "$line" in
            *REFUSED*) seen="$(printf '%s' "$line" | awk '{print $4}')" ;;
            *VALID*)   seen="VALID" ;;
            *)         seen="" ;;
        esac
        if [ "$seen" != "$want_code" ]; then
            fail "$name — expected reason '${want_code}', got '${seen:-<none>}'"
            printf '%s\n' "$out" | sed 's/^/      | /'
            return
        fi
    fi
    # Exactly one VERDICT line, and it is the LAST line (a machine reader must
    # be able to take the tail as the verdict).
    local n verdict last
    n="$(printf '%s\n' "$out" | grep -cE '^VERDICT: ')"
    verdict="$(printf '%s\n' "$out" | grep -E '^VERDICT: ' | sed -n '1p')"
    last="$(printf '%s\n' "$out" | tail -1)"
    if [ "$n" -ne 1 ] || [ "$verdict" != "$last" ]; then
        fail "$name — expected exactly one VERDICT line and it must be last (got ${n}, last='${last}')"
        return
    fi
    pass "$name (exit ${got_rc}, reason ${seen:-n/a}, ${verdict})"
}

# ── Arms ────────────────────────────────────────────────────────────────────
note "META: CM-WAIVER-ROSTERED-EXPIRY-TRACKED — §11.4.271 both directions"

d="$TMP/valid"; mkbase "$d"; mkw "$d" release-manager 2026-12-31 CON-381 agent-producer
arm "valid-waiver-accepted" 0 VALID "$d"

d="$TMP/a-absent"; mkbase "$d"; mkw "$d" "" 2026-12-31 CON-381 agent-producer
arm "authoriser-absent" 1 authoriser-absent "$d"

d="$TMP/a-free"; mkbase "$d"; mkw "$d" "trust me" 2026-12-31 CON-381 agent-producer
arm "authoriser-not-rostered" 1 authoriser-not-rostered "$d"

d="$TMP/a-prod"; mkbase "$d"; mkw "$d" release-manager 2026-12-31 CON-381 release-manager
arm "authoriser-is-producer" 1 authoriser-is-producer "$d"

d="$TMP/e-absent"; mkbase "$d"; mkw "$d" release-manager "" CON-381 agent-producer
arm "expiry-absent" 1 expiry-absent "$d"

d="$TMP/e-junk"; mkbase "$d"; mkw "$d" release-manager never CON-381 agent-producer
arm "expiry-unparseable" 1 expiry-unparseable "$d"

d="$TMP/e-range"; mkbase "$d"; mkw "$d" release-manager 2026-13-45 CON-381 agent-producer
arm "expiry-out-of-range-is-unparseable" 1 expiry-unparseable "$d"

d="$TMP/e-old"; mkbase "$d"; mkw "$d" release-manager 2026-05-31 CON-381 agent-producer
arm "expiry-elapsed" 1 expiry-elapsed "$d"

d="$TMP/t-absent"; mkbase "$d"; mkw "$d" release-manager 2026-12-31 "" agent-producer
arm "tracked-item-absent" 1 tracked-item-absent "$d"

d="$TMP/t-unknown"; mkbase "$d"; mkw "$d" release-manager 2026-12-31 CON-999 agent-producer
arm "tracked-item-unresolvable" 1 tracked-item-unresolvable "$d"

# One refused row among several fails the whole pass: a waiver register is only
# a guarantee while EVERY row holds.
d="$TMP/one-bad"; mkbase "$d"
{
    printf 'waiver_id\tgate\tauthoriser\texpiry\ttracked_item\tproducer\treason\n'
    printf 'WV-001\tG1\trelease-manager\t2026-12-31\tCON-381\tagent-producer\tok\n'
    printf 'WV-002\tG2\ttrust me\t2026-12-31\tCON-381\tagent-producer\tfree text\n'
} > "$d/waivers.tsv"
out="$(bash "$GATE" --config "$d/binding.conf" --at "$AT" 2>&1)"; got=$?
if [ "$got" -eq 1 ] && printf '%s' "$out" | grep -q '^WAIVER: WV-002 REFUSED authoriser-not-rostered'; then
    pass "one-refused-row-fails-the-pass (exit 1, the bad row named)"
else
    fail "one-refused-row-fails-the-pass — expected exit 1 naming WV-002, got ${got}"
    printf '%s\n' "$out" | sed 's/^/      | /'
fi

# An EMPTY register is a real measurement, certified by its own needle — it is
# a PASS, not a SKIP: the binding is present and says nothing is waived.
d="$TMP/empty"; mkbase "$d"
printf 'waiver_id\tgate\tauthoriser\texpiry\ttracked_item\tproducer\treason\n' > "$d/waivers.tsv"
out="$(bash "$GATE" --config "$d/binding.conf" --at "$AT" 2>&1)"; got=$?
if [ "$got" -eq 0 ] && printf '%s' "$out" | grep -q 'holds zero waiver rows'; then
    pass "empty-register-is-a-measured-pass (exit 0, emptiness stated)"
else
    fail "empty-register-is-a-measured-pass — expected exit 0 with the emptiness stated, got ${got}"
    printf '%s\n' "$out" | sed 's/^/      | /'
fi

# ── SKIP / BLIND ────────────────────────────────────────────────────────────
d="$TMP/unbound"; mkdir -p "$d"
out="$(bash "$GATE" --config "$d/nothing.conf" --at "$AT" 2>&1)"; got=$?
if [ "$got" -eq 4 ] && printf '%s' "$out" | grep -q 'VERDICT: SKIP'; then
    pass "no-binding-is-an-honest-skip (exit 4)"
else
    fail "no-binding-is-an-honest-skip — expected exit 4, got ${got}"
    printf '%s\n' "$out" | sed 's/^/      | /'
fi

d="$TMP/req"; mkdir -p "$d"
printf 'authoriser_roster = roster.tsv\n' > "$d/binding.conf"
out="$(bash "$GATE" --config "$d/binding.conf" --at "$AT" --require-register 2>&1)"; got=$?
if [ "$got" -eq 1 ] && printf '%s' "$out" | grep -q 'VERDICT: FAIL'; then
    pass "require-register-refuses-unbound (exit 1: 'never bound' is not 'nothing to check')"
else
    fail "require-register-refuses-unbound — expected exit 1, got ${got}"
    printf '%s\n' "$out" | sed 's/^/      | /'
fi

d="$TMP/shape"; mkbase "$d"
{
    printf 'waiver_id\tgate\tauthoriser\twhen\ttracked_item\tproducer\treason\n'
    printf 'WV-001\tG\trelease-manager\t2026-12-31\tCON-381\tagent\tr\n'
} > "$d/waivers.tsv"
out="$(bash "$GATE" --config "$d/binding.conf" --at "$AT" 2>&1)"; got=$?
if [ "$got" -eq 2 ] && printf '%s' "$out" | grep -q 'VERDICT: ERROR'; then
    pass "wrong-shaped-register-is-blind-not-empty (exit 2, ERROR)"
else
    fail "wrong-shaped-register-is-blind-not-empty — expected exit 2, got ${got}"
    printf '%s\n' "$out" | sed 's/^/      | /'
fi

# ── Default-binding discovery via --root (the 2027-01-01 fix: a DISCOVERED binding must reach the classifier) ──
# Reverting the gate fix makes the discovered binding be printed and then ignored: the run degrades to exit 4 (SKIP)
# instead of judging the register. Two arms so both directions are measured (a gate that refuses every waiver fails the first).
d="$TMP/rootdefault"; mkdir -p "$d/docs/operator_decisions/waivers"
mkbase "$d/docs/operator_decisions/waivers"
mkw "$d/docs/operator_decisions/waivers" release-manager 2026-12-31 CON-381 agent-producer
out="$(bash "$GATE" --root "$d" --at "$AT" 2>&1)"; got=$?
if [ "$got" -eq 0 ] && printf '%s' "$out" | grep -q '^WAIVER: WV-001 VALID' && printf '%s' "$out" | grep -q 'VERDICT: PASS'; then
    pass "root-default-binding-judges-a-valid-waiver (exit 0, WV-001 VALID)"
else
    fail "root-default-binding-judges-a-valid-waiver — expected exit 0 and WV-001 VALID, got ${got}"
    printf '%s\n' "$out" | sed 's/^/      | /'
fi
mkw "$d/docs/operator_decisions/waivers" "trust me" 2026-12-31 CON-381 agent-producer
out="$(bash "$GATE" --root "$d" --at "$AT" 2>&1)"; got=$?
if [ "$got" -eq 1 ] && printf '%s' "$out" | grep -q '^WAIVER: WV-001 REFUSED'; then
    pass "root-default-binding-refuses-a-bad-waiver (exit 1)"
else
    fail "root-default-binding-refuses-a-bad-waiver — expected exit 1 and REFUSED, got ${got}"
    printf '%s\n' "$out" | sed 's/^/      | /'
fi

# ── The classifier's own 19-arm corpus ─────────────────────────────────────
out="$(bash "$LIB" --selftest 2>&1)"; got=$?
summary="$(printf '%s\n' "$out" | grep -E '^SELFTEST: [0-9]+ arm' | tail -1)"
if [ "$got" -eq 0 ] && printf '%s' "$out" | grep -q '^VERDICT: PASS'; then
    pass "classifier-selftest (${summary:-all arms})"
else
    fail "classifier-selftest — expected exit 0 / VERDICT PASS, got ${got}"
    printf '%s\n' "$out" | grep -E '^SELFTEST-FAIL' | sed 's/^/      | /'
fi

note ""
if [ "$rc" -eq 0 ]; then
    note "META: PASS — the gate refuses every one-condition-missing waiver for its OWN reason, accepts a fully valid one, and skips honestly when unbound"
else
    note "META: FAIL — at least one discriminator arm did not behave as required"
fi
exit "$rc"
