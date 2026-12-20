#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_storage_floor_and_scratch_budget.sh — CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET gate (§12.9).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# §12.9 makes DISK the fourth host-exhaustion axis (beside §12.6 memory,
# §12.11 build parallelism, §12.12 threads) and demands a free-space floor
# checked BEFORE a write, a byte budget per scratch area, and no full clone or
# worktree inside a scratch area. This gate proves the mechanism that enforces
# those rules is PRESENT and, crucially, that it actually REFUSES — a library
# that exists but returns 0 for everything would satisfy a presence check and
# enforce nothing (§11.4.108 layer 3: source -> artifact -> runtime).
#
# ── What it checks ──────────────────────────────────────────────────────────
#   1. the normative §12.9 block exists in Constitution.md exactly ONCE
#   2. the sanctioned mechanism scripts/lib/storage_budget.sh exists, is readable
#      and parses
#   3. the mechanism REFUSES an unsatisfiable floor and ACCEPTS a satisfiable one,
#      with the documented violation code (1) and configuration code (2)
#   4. the mechanism REFUSES an over-budget scratch area and ACCEPTS one within
#      budget; the percent floor it derives from the measured total is asserted
#      against an INDEPENDENT df read of that total
#   5. the no-clone rule catches a full clone (.git directory) and a worktree
#      (.git file) at any documented scan depth, in both the root-scan and the
#      explicit-CANDIDATE form
#   6. "cannot determine" (3) is never folded into a pass: a failing df, a failing
#      du and an unreadable subtree each yield 3, never 0
#   7. the PRE-FLIGHT seam storage_preflight — the seam §12.9 calls the pre-write
#      check — itself refuses a violated floor, an over-budget scratch area and a
#      clone in scratch, and accepts a good tree
#   8. the §11.4.18 companion guide exists
#
#   Every behavioural probe runs under a PINNED environment (the documented
#   consumer settings STORAGE_FLOOR_MIN_BYTES / STORAGE_FLOOR_PCT /
#   STORAGE_SCRATCH_SCAN_DEPTH / STORAGE_SCRATCH_MAX_BYTES / STORAGE_VERBOSE are
#   stripped first): they are ambient DATA a caller's shell may carry, and a
#   consumer's STORAGE_SCRATCH_SCAN_DEPTH must not silently re-define the gate's
#   own fixture (§11.4.201(1) — a false refusal is as forbidden as a false pass).
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_storage_floor_and_scratch_budget.sh [--root DIR] [--quiet]
#   exit 0 PASS · 1 FAIL · 2 configuration error (the gate could not run: no
#   readable Constitution.md — including one that exists but cannot be read)
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   None on the repository. Writes only inside a mktemp scratch dir it removes.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, grep, awk, coreutils (df, du, dd, env, mktemp, find). Parses under bash -n.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   Constitution.md §12.9; scripts/lib/storage_budget.sh; docs/scripts/storage_budget.md;
#   scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh (§1.1);
#   §11.4.201 (a guard must assert the REAL condition), §11.4.108, §11.4.227(A).
set -uo pipefail

ROOT="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) shift; ROOT="${1:?--root needs a value}" ;;
        --quiet) QUIET=1 ;;
        -h | --help) sed -n '2,53p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'cm_storage_floor_and_scratch_budget: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
say() { [ "$QUIET" -eq 1 ] || printf '  %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*" >&2; FAILED=1; }
FAILED=0

CANON="$ROOT/Constitution.md"
LIB="$ROOT/scripts/lib/storage_budget.sh"
GUIDE="$ROOT/docs/scripts/storage_budget.md"

# A canon the gate cannot open is not a canon with zero blocks: exit 2 is "the
# gate could not run", and claiming a count or a duplication from an unreadable
# file is a fabricated diagnosis (§11.4.6).
[ -e "$CANON" ] || { printf 'cm_storage_floor_and_scratch_budget: no Constitution.md under %s\n' "$ROOT" >&2; exit 2; }
[ -r "$CANON" ] || { printf 'cm_storage_floor_and_scratch_budget: CONFIGURATION — Constitution.md under %s exists but cannot be read\n' "$ROOT" >&2; exit 2; }

# 1. the normative block, exactly once (§11.4.227(B) block-start, never a bare literal).
#    The block-start pattern accepts any horizontal spacing after the heading marker and does
#    not require a title on the same line; the anchor number is matched WHOLE — the character
#    after it must be a non-ALPHANUMERIC boundary or end-of-line, so `§12.90` and `§12.9zzz`
#    both stop being §12.9 (§11.4.227(B): "a sub-anchor never prefix-matches its parent").
BLOCK_RE='^###[[:space:]]+§12\.9([^[:alnum:]]|$)'
n_block="$(grep -cE -- "$BLOCK_RE" "$CANON" 2>/dev/null)"; grep_rc=$?
case "$grep_rc" in
    0) : ;;
    1) n_block=0 ;;                                      # grep -c: exit 1 == zero matches, a measurement
    *) printf 'cm_storage_floor_and_scratch_budget: CONFIGURATION — grep could not read %s (exit %s): the §12.9 block-start count is UNKNOWN, not zero\n' "$CANON" "$grep_rc" >&2
       exit 2 ;;
esac
case "$n_block" in
    1) say "§12.9 normative block present exactly once" ;;
    0) fail "§12.9 has NO normative block in Constitution.md — a citation of §12.9 resolves to nothing" ;;
    ''|*[!0-9]*) fail "§12.9 block-start count is not a number ([$n_block]) — the count itself is broken" ;;
    *) fail "§12.9 block-start occurs ${n_block}x (expected exactly 1) — duplicated anchor text" ;;
esac

# 2. the mechanism exists, is readable and parses
if [ ! -e "$LIB" ]; then
    fail "the sanctioned mechanism is missing: scripts/lib/storage_budget.sh (§12.9 names no other)"
elif [ ! -r "$LIB" ]; then
    fail "the sanctioned mechanism exists but cannot be read: scripts/lib/storage_budget.sh"
else
    bash -n "$LIB" 2>/dev/null || fail "scripts/lib/storage_budget.sh does not parse (bash -n)"
    say "mechanism present and parsing: scripts/lib/storage_budget.sh"
fi

# 3.-7. BEHAVIOURAL — the mechanism must actually refuse (§11.4.108 layer 3).
# A presence-only check would pass on a stub that returns 0 for everything, which is exactly the
# bluff §11.4.201 forbids. Each refusal below has a matching ACCEPT case so the gate cannot be
# satisfied by a library that simply refuses everything either — and each refusal asserts the
# DOCUMENTED code (1 for a violation, 2 for a configuration error, 3 for cannot-determine), so a
# branch that returns the wrong class is caught rather than waved through as "some non-zero".
if [ -r "$LIB" ]; then
    TD="$(mktemp -d)"; trap 'rm -rf "${TD:?}"' EXIT
    # a scratch area with a known, non-trivial size
    dd if=/dev/zero of="$TD/blob" bs=1024 count=64 status=none 2>/dev/null || : >"$TD/blob"

    # Pinned environment: every documented consumer setting is stripped, so the probe asserts
    # against the FIXTURE the gate built and not against a value inherited from the caller.
    probe() { # <label> <expected: accept|refuse|usage|unknown> <script>
        local label="$1" want="$2" script="$3" rc
        env -u STORAGE_FLOOR_MIN_BYTES -u STORAGE_FLOOR_PCT -u STORAGE_SCRATCH_SCAN_DEPTH \
            -u STORAGE_SCRATCH_MAX_BYTES -u STORAGE_VERBOSE \
            bash -c ". '$LIB' >/dev/null 2>&1; $script" >/dev/null 2>&1
        rc=$?
        case "$want" in
            accept) [ "$rc" -eq 0 ] && say "accepts: $label" || fail "wrongly refused: $label (rc=$rc) — a guard that refuses everything is a false positive" ;;
            refuse) [ "$rc" -eq 1 ] && say "refuses: $label (rc=1)" || fail "did NOT refuse with the documented violation code: $label (rc=$rc, expected 1) — the rule is not enforced" ;;
            usage) [ "$rc" -eq 2 ] && say "configuration refusal: $label (rc=2)" || fail "wrong code for a configuration error: $label (rc=$rc, expected 2)" ;;
            unknown) [ "$rc" -eq 3 ] && say "cannot-determine refusal: $label (rc=3)" || fail "cannot-determine folded into a verdict: $label (rc=$rc, expected 3, never 0)" ;;
            *) fail "internal: bad probe expectation '$want'" ;;
        esac
    }

    probe_value() { # <label> <expected integer> <script printing one integer>
        local label="$1" want="$2" script="$3" got
        got="$( env -u STORAGE_FLOOR_MIN_BYTES -u STORAGE_FLOOR_PCT -u STORAGE_SCRATCH_SCAN_DEPTH \
                    -u STORAGE_SCRATCH_MAX_BYTES -u STORAGE_VERBOSE \
                    bash -c ". '$LIB' >/dev/null 2>&1; $script" 2>/dev/null | tr -d '[:space:]' )"
        if [ "$got" = "$want" ]; then say "value: $label = $got"
        else fail "wrong value for $label: got [$got], expected [$want]"; fi
    }

    # 3. free-space floor ----------------------------------------------------
    probe "an unsatisfiable free-space floor" refuse \
        "STORAGE_FLOOR_MIN_BYTES=100000000000000000 storage_check_floor '$TD'"
    probe "a satisfiable free-space floor" accept \
        "STORAGE_FLOOR_MIN_BYTES=1024 storage_check_floor '$TD'"
    probe "a floor with nothing declared" usage \
        "storage_check_floor '$TD'"

    # 4. scratch byte budget -------------------------------------------------
    probe "an over-budget scratch area" refuse \
        "storage_check_budget '$TD' 1024"
    probe "a scratch area within budget" accept \
        "storage_check_budget '$TD' 100000000"
    probe "a non-integer budget" usage \
        "storage_check_budget '$TD' ten"
    # The percent floor must be derived from the MEASURED volume total. The oracle is an
    # independent df read taken here, never the library's own measurement.
    TOTAL_BYTES="$( df -B1 --output=size -- "$TD" 2>/dev/null | awk 'NR==2{print $1}' | tr -d '[:space:]' )"
    case "${TOTAL_BYTES:-}" in
        ''|*[!0-9]*) say "skip (honest, §11.4.3): df could not report the volume total, so the percent-floor value is unassertable on this host" ;;
        *) if [ "${#TOTAL_BYTES}" -gt 18 ] || [ "$(( 10#$TOTAL_BYTES ))" -gt $(( 9223372036854775807 / 5 )) ]; then
               # R3-7 / review hdr_s4 F5: the library refuses a percentage floor whose product total x pct would not fit 2^63, and a longer number
               # does not fit a shell integer at all; the oracle never computes on either (its percentage is 5, so the bound is 2^63/5)
               say "skip (honest, §11.4.3): df reported a volume total above 2^63/5 bytes (or of more than 18 digits), so the percent-floor value is unassertable on this host"
           else
               probe_value "STORAGE_FLOOR_PCT=5 of the measured total ($TOTAL_BYTES)" \
                   "$(( 10#$TOTAL_BYTES * 5 / 100 ))" "STORAGE_FLOOR_PCT=5 storage_floor_bytes '$TD'"
           fi ;;
    esac

    # 5. no clone or worktree in scratch -------------------------------------
    # The fixtures sit at DEPTH 1 under their own scanned root, so the default scan depth (2)
    # and an explicitly shallower depth both reach them: the fixture's meaning does not depend
    # on a depth the caller happens to export.
    SOK="$TD/scratch-ok"; mkdir -p "$SOK/work/tree/sub"
    SCL="$TD/scratch-clone"; mkdir -p "$SCL/.git"                          # a full clone: .git DIRECTORY
    SWT="$TD/scratch-worktree"; mkdir -p "$SWT"; printf 'gitdir: /elsewhere\n' >"$SWT/.git"   # a worktree: .git FILE
    probe "a clean scratch area" accept "STORAGE_SCRATCH_SCAN_DEPTH=2 storage_check_no_clone '$SOK'"
    probe "a full clone (.git directory) in the scratch area" refuse \
        "STORAGE_SCRATCH_SCAN_DEPTH=2 storage_check_no_clone '$SCL'"
    probe "a git worktree (.git file) in the scratch area" refuse \
        "STORAGE_SCRATCH_SCAN_DEPTH=2 storage_check_no_clone '$SWT'"
    probe "a candidate path that is a full clone" refuse \
        "storage_check_no_clone '$SOK' '$SCL'"
    probe "a candidate path that is a worktree" refuse \
        "storage_check_no_clone '$SOK' '$SWT'"
    probe "a candidate path that is not a clone" accept \
        "storage_check_no_clone '$SOK' '$SOK/work/tree'"
    probe "a missing scratch root" accept "storage_check_no_clone '$TD/absent-scratch'"

    # 6. "cannot determine" is never a pass ----------------------------------
    # An unreadable subtree: find cannot prove the absence of a clone there, so the answer is 3.
    SUNREAD="$TD/scratch-unreadable"; mkdir -p "$SUNREAD/repo"
    chmod 000 "$SUNREAD/repo"
    if [ -w "$SUNREAD" ] && [ ! -r "$SUNREAD/repo" ]; then
        probe "an unreadable subtree (the clone scan cannot complete)" unknown \
            "STORAGE_SCRATCH_SCAN_DEPTH=2 storage_check_no_clone '$SUNREAD'"
    else
        say "skip (honest, §11.4.3): permissions are not enforced for this user (euid 0), so the unreadable-subtree case cannot be built"
    fi
    chmod 755 "$SUNREAD/repo" 2>/dev/null || true
    # A failing df and a PARTIAL du must both yield 3, never 0. The fake du reproduces the real B3
    # shape exactly: it prints a plausible integer for the part it could read AND exits non-zero, so a
    # measurement that accepts stdout alone reads the partial total as complete.
    FB_DF="$TD/fakebin-df"; mkdir -p "$FB_DF"
    printf '#!/bin/sh\nexit 1\n' >"$FB_DF/df"; chmod 755 "$FB_DF/df"
    FB_DU="$TD/fakebin-du"; mkdir -p "$FB_DU"
    { printf '#!/bin/sh\n'; printf 'echo 4096\n'; printf 'exit 1\n'; } >"$FB_DU/du"; chmod 755 "$FB_DU/du"
    probe "a failing df (free space cannot be measured)" unknown \
        "PATH='$FB_DF:$PATH' STORAGE_FLOOR_MIN_BYTES=1024 storage_check_floor '$TD'"
    probe "a PARTIAL du (scratch usage cannot be measured in full)" unknown \
        "PATH='$FB_DU:$PATH' storage_check_budget '$TD' 100000000"

    # 7. the PRE-FLIGHT seam itself (§12.9 calls this the pre-write check) ---
    # Each pre-flight probe uses a scratch root that carries EXACTLY ONE violation, so the refusal it
    # asserts is the refusal the probe names (§11.4.6: a test that cannot tell two causes apart claims
    # neither). SBIG is over budget and holds no clone; SCL holds a clone and is within budget.
    SBIG="$TD/scratch-over-budget"; mkdir -p "$SBIG"
    dd if=/dev/zero of="$SBIG/blob" bs=1024 count=64 status=none 2>/dev/null || : >"$SBIG/blob"
    probe "preflight on a good tree" accept \
        "STORAGE_FLOOR_MIN_BYTES=1024 storage_preflight '$TD' '$SOK' 100000000"
    probe "preflight with a violated floor" refuse \
        "STORAGE_FLOOR_MIN_BYTES=100000000000000000 storage_preflight '$TD' '$SOK' 100000000"
    probe "preflight with an over-budget scratch area (no clone present)" refuse \
        "STORAGE_FLOOR_MIN_BYTES=1024 storage_preflight '$TD' '$SBIG' 1024"
    probe "preflight with a clone in the scratch area" refuse \
        "STORAGE_FLOOR_MIN_BYTES=1024 storage_preflight '$TD' '$SCL' 100000000"
    probe "preflight with no floor declared" usage \
        "storage_preflight '$TD' '$SOK' 100000000"
fi

# 8. the companion guide (§11.4.18)
[ -f "$GUIDE" ] && say "companion guide present: docs/scripts/storage_budget.md" \
    || fail "§11.4.18 companion guide missing: docs/scripts/storage_budget.md"

if [ "$FAILED" -ne 0 ]; then
    printf 'CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET: FAIL — see the FAIL lines above.\n'
    exit 1
fi
printf 'CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET: PASS — §12.9 text present, mechanism present and it really refuses.\n'
exit 0
