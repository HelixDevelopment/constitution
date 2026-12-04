#!/usr/bin/env bash
# Purpose:  §1.1 PAIRED MUTATION TEST for scripts/gates/cm_covenant_12_9_propagation.sh
#           (§12.9 / CM-COVENANT-12-9-PROPAGATION).
#
#           Watches the gate fail once per violation class and pass on the golden-good tree, so the gate is
#           proven able to fail (§11.4.227(A): an unpaired gate is a bluff gate).
#
#           The P/G/F/E cases are the mutations an independent adversarial review wrote against the
#           PREVIOUS gate (review 2026-12-04). The two FALSE PASSES and the FALSE REFUSAL all survived it:
#             P1  carrier lists the axes, mentions only "§12.90"          -> must FAIL (was: false PASS)
#             P1b carrier mentions only "§12.9zzz"                         -> must FAIL (was: false PASS)
#             G   non-carrier mentions only §12.61 / §12.111 / §12.121    -> must PASS (was: false REFUSAL)
#             F   canon heading "### §12.9" (no title)                    -> must PASS (was: false REFUSAL)
#             E6  Constitution.md unreadable                              -> must exit 2 (was: 1 + "duplicated")
#           Plus the regressions the fixes could silently reintroduce:
#             M-B5 the whole-token boundary reverted to a bare substring match (P1 must flip to PASS)
#             M-B6 the canon readability guard removed and grep's exit 2 swallowed again (E6 must flip to 1)
#
#           Anchors are matched VERBATIM (no escape interpretation) so a UTF-8 anchor such as "§" or an
#           em dash cannot be silently mangled: use $'...' where the anchor needs a real newline. A
#           missing anchor fails the case, never passes it.
#
# Usage:    bash scripts/gates/cm_covenant_12_9_propagation_mutation_test.sh [--quiet]
# Inputs:   scripts/gates/cm_covenant_12_9_propagation.sh (the gate under test)
# Outputs:  one PASS/FAIL line per case; exit 0 iff every case behaved as required
# Side-effects: fixtures live in a mktemp -d removed by a trap; the repository is never touched
# Dependencies: bash, mktemp, python3 (exact-text mutation of a copied gate)
# Cross-references: docs/scripts/cm_covenant_12_9_propagation.md, §12.9, §1.1, §11.4.201(1), §11.4.227(B)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
GATE="$HERE/cm_covenant_12_9_propagation.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

[ -f "$GATE" ] || { printf 'FATAL: gate not found at %s\n' "$GATE"; exit 1; }
W="$(mktemp -d "${TMPDIR:-/tmp}/cov129-mut.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); [ "$QUIET" -eq 1 ] || printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

CANON_OK='# Constitution

### §12.9 Free-space floor

Body.
'

fixture() { # <name> [carrier-body] [canon-body]
    local d="$W/$1"
    mkdir -p "$d"
    printf '%s' "${3:-$CANON_OK}" >"$d/Constitution.md"
    [ -n "${2:-}" ] && printf '%s' "$2" >"$d/AGENTS.md"
    printf '%s' "$d"
}

# mutate <file> <old> <new> — one exact VERBATIM replacement; a missing anchor fails the case.
mutate() {
    python3 -I - "$1" "$2" "$3" <<'PY'
import sys
path, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(path, encoding='utf-8').read()
n = s.count(old)
if n != 1:
    sys.stderr.write("MUTANT-NOT-APPLIED: anchor found %d times in %s: %r\n" % (n, path, old[:70]))
    sys.exit(3)
open(path, 'w', encoding='utf-8').write(s.replace(old, new, 1))
PY
    local rc=$?
    [ "$rc" -eq 0 ] || bad "mutation could not be applied to $(basename "$1") (see MUTANT-NOT-APPLIED above)"
    return "$rc"
}

expect() { # <want-rc> <label> <root>
    local want="$1" label="$2" root="$3" rc
    bash "$GATE" --root "$root" --quiet >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then ok "$label (exit $rc)"; else bad "$label (expected exit $want, got $rc)"; fi
}

expect_gate() { # <want-rc> <label> <gate-path> <root>
    local want="$1" label="$2" g="$3" root="$4" rc
    bash "$g" --root "$root" --quiet >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then ok "$label (exit $rc)"; else bad "$label (expected exit $want, got $rc)"; fi
}

gate_copy() { # <name> -> path to a mutable copy of the gate
    local p="$W/gate-$1.sh"
    cp "$GATE" "$p"
    printf '%s' "$p"
}

echo "======================================================================"
echo "§1.1 paired-mutation meta-test for CM-COVENANT-12-9-PROPAGATION"

# 1. golden-GOOD: the real repository passes
bash "$GATE" --quiet >/dev/null 2>&1 && ok "golden-GOOD: the real repository passes" \
    || bad "golden-GOOD: the real repository FAILED"

# 2. a carrier enumerates all three axes but omits §12.9
D="$(fixture carrier-no-129 'See §12.6 memory, §12.11 builds, §12.12 threads.
')"
expect 1 "mutation killed: carrier enumerates §12.6/§12.11/§12.12 but not §12.9" "$D"

# 3. that same carrier, now carrying §12.9, passes (the guard is not a blanket refusal)
D="$(fixture carrier-with-129 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9 disk.
')"
expect 0 "golden-GOOD: the same carrier passes once it mentions §12.9" "$D"

# 4. the canon §12.9 block is removed
D="$(fixture no-canon)"; printf '# Constitution\n\nNo anchor.\n' >"$D/Constitution.md"
expect 1 "mutation killed: canon §12.9 block removed" "$D"

# 5. the canon §12.9 block is duplicated
D="$(fixture dup-canon)"; printf '\n### §12.9 Again\n' >>"$D/Constitution.md"
expect 1 "mutation killed: canon §12.9 block duplicated" "$D"

# 6. a carrier that does NOT enumerate the axes is not reached (no false-positive refusal, §11.4.201(1))
D="$(fixture unrelated-carrier 'This carrier says nothing about the §12 axes.
')"
expect 0 "no false positive: a carrier outside the rule is not refused" "$D"

# ---------------------------------------------------------------- P1 / P1b / G
# 7. P1: the carrier names the axes but the only "§12.9..." is §12.90 — a DIFFERENT anchor.
D="$(fixture p1-sub-anchor 'See §12.6 memory, §12.11 builds, §12.12 threads; the disk rule lives in §12.90.
')"
expect 1 "P1 killed: a carrier whose only mention is §12.90 does NOT propagate §12.9" "$D"

# 8. P1b: the same, with a trailing letter instead of a digit.
D="$(fixture p1b-suffix 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9zzz only.
')"
expect 1 "P1b killed: a carrier whose only mention is §12.9zzz does NOT propagate §12.9" "$D"

# 9. G: §12.61 / §12.111 / §12.121 are NOT §12.6 / §12.11 / §12.12, so this file is not a carrier at all.
D="$(fixture g-longer-numbers '§12.61 capacity, §12.111 builds, §12.121 threads. Nothing about disk.
')"
expect 0 "G killed: §12.61/§12.111/§12.121 does not make a carrier (no false refusal)" "$D"

# 10. a real sub-anchor suffix must still count as §12.9 (§11.4.269(A)-style anchors, §12.9(B) never occur,
#     but a possessive and a parenthesis do, and neither may be refused).
D="$(fixture t-possessive "The §12.9's own text, beside §12.6, §12.11 and §12.12.
")"
expect 0 "no false positive: §12.9's (possessive) still counts as §12.9" "$D"
D="$(fixture t-paren 'See §12.9(B), §12.6, §12.11 and §12.12.
')"
expect 0 "no false positive: §12.9(B) still counts as §12.9" "$D"

# --------------------------------------------------------------------- B6 / B7
# 11. B6: an unreadable canon is a CONFIGURATION error (2), never a fabricated duplication verdict.
D="$(fixture e6-unreadable 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9 disk.
')"; chmod 000 "$D/Constitution.md"
if [ "$(id -u)" -eq 0 ]; then
    printf 'skip E6/E6b/M-B6 (honest, §11.4.3): euid 0 ignores permissions, so an unreadable file cannot be built\n'
else
    expect 2 "E6 killed (B6): an unreadable canon exits 2, not 1 with a 'duplicated' claim" "$D"
fi
chmod 644 "$D/Constitution.md"

# 12. B6: an unreadable CARRIER is unknown, not a carrier that omits the axis.
D="$(fixture e6b-carrier 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9 disk.
')"; chmod 000 "$D/AGENTS.md"
if [ "$(id -u)" -ne 0 ]; then
    expect 2 "E6b killed (B6): an unreadable carrier exits 2, never 'omits §12.9'" "$D"
fi
chmod 644 "$D/AGENTS.md"

# 13. B7: the canonical block-start does not depend on a title after the anchor number.
D="$(fixture f-bare-heading 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9 disk.
' '# Constitution

### §12.9

Body.
')"
expect 0 "F killed (B7): a '### §12.9' block-start (no title) is not refused" "$D"
D="$(fixture f2-double-space 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9 disk.
' '# Constitution

###  §12.9 Free-space floor

Body.
')"
expect 0 "F2 killed (B7): a '###  §12.9' block-start (two spaces) is not refused" "$D"
# The other direction: a canon whose only near-match is §12.90 has NO §12.9 block.
D="$(fixture f3-sub-anchor 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9 disk.
' '# Constitution

### §12.90 Another anchor

Body.
')"
expect 1 "F3 killed: a canon heading '### §12.90' is NOT a §12.9 block-start" "$D"

# 16. E7: an EMPTY canon has zero block-starts — a measurement, and a FAIL (never a crash).
D="$(fixture e7-empty 'See §12.6 a, §12.11 b, §12.12 c, §12.9 d.
')"; : >"$D/Constitution.md"
expect 1 "E7 killed: an EMPTY canon has no §12.9 block -> FAIL 1" "$D"

# 17. E8: a --root with no Constitution.md at all means 'the gate could not run' -> exit 2.
mkdir -p "$W/e8-noroot"
expect 2 "E8 golden-FALSE: a root with no Constitution.md exits 2 (cannot run, never a FAIL story)" "$W/e8-noroot"

# ------------------------------------------------- regressions of the fixes themselves
# 18. M-B5: revert the whole-token boundary to a bare substring match -> P1's false PASS must reappear.
D="$(fixture m-b5 'See §12.6 memory, §12.11 builds, §12.12 threads; the disk rule lives in §12.90.
')"
G="$(gate_copy b5)"
mutate "$G" $'RE_9=\'§12\\.9([^[:alnum:]]|$)\'' $'RE_9=\'§12\\.9\''
expect_gate 0 "M-B5 killed: with the boundary reverted to a substring, §12.90 reads as propagation (false PASS)" "$G" "$D"

# 19. M-B6: remove the canon readability guard and swallow grep's exit 2 again -> 1 instead of 2.
D="$(fixture m-b6 'See §12.6 memory, §12.11 builds, §12.12 threads, §12.9 disk.
')"; chmod 000 "$D/Constitution.md"
if [ "$(id -u)" -ne 0 ]; then
    G="$(gate_copy b6)"
    mutate "$G" $'[ -r "$CANON" ] || { printf \'cm_covenant_12_9_propagation: CONFIGURATION — Constitution.md under %s exists but cannot be read\\n\' "$ROOT" >&2; exit 2; }' ':'
    mutate "$G" 'n_block="$(grep -cE -- "$BLOCK_RE" "$CANON" 2>/dev/null)"; grep_rc=$?' 'n_block="$(grep -cE -- "$BLOCK_RE" "$CANON" 2>/dev/null || true)"; grep_rc=0'
    expect_gate 1 "M-B6 killed: with the readability guard and grep status handling removed, the canon misreport returns" "$G" "$D"
fi
chmod 644 "$D/Constitution.md"

printf 'total: PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
